/**
 * art-69-cbam-embedded-emissions-calculator.kernel.mjs
 * Wave 16 — CBAM Embedded-Emissions Calculator (W-A flagship importer tool).
 * Computes embedded emissions (direct + indirect, tCO₂e) for a consignment of
 * CBAM goods from actual installation data or resolved default values (from ART-70).
 * Applies the system boundaries of CBAM Reg. 2023/956 Annexes III/IV.
 * Pure decision kernel — no DOM, no window, no Date.now().
 *
 * Citations (verify before citing on any page):
 *   CBAM Reg. (EU) 2023/956 Annexes III/IV — embedded-emissions methodology,
 *     system boundaries, monitoring rules. Verify current edition.
 *   CBAM Reg. (EU) 2023/956 Art 7(1) and Annex II — goods listed in Annex II take
 *     direct emissions only (CELEX 32023R0956); electricity 2716 00 00 added to
 *     Annex II by Reg. (EU) 2025/2083 Art 1(29) (CELEX 32025R2083).
 *   Implementing Reg. (EU) 2025/2547 Art 3(2) — system boundaries cover direct
 *     emissions, indirect emissions for goods not listed in Annex II, and
 *     precursor emissions (CELEX 32025R2547).
 *   CBAM Implementing Regulation — default values + system boundaries. Verify.
 *   EDUCATIONAL: outputs are decision-support drafts, not filed CBAM declarations.
 */
import { executionHash } from './_hash.mjs';

const TOOL_ID      = 'art-69-cbam-embedded-emissions-calculator';
const TOOL_VERSION = '1.0.0';

export const meta = {
  tool_id:      TOOL_ID,
  tool_version: TOOL_VERSION,
  mcp_name:     'calculate_cbam_embedded_emissions',
  mandate_type: 'compliance_mandate',
  gpu:          false,
};

// ─── Reference data (CBAM Annex I goods + indirect-emission eligibility) ─────
// Source: CBAM Reg. 2023/956 Annex I. Verify current edition.
// Indirect eligibility follows the Annex II rule cited in the header: goods
// listed in Annex II take direct emissions only. Iron and steel (CN 72),
// aluminium, hydrogen (2804 10 00) and electricity (2716 00 00) are on
// Annex II; cement and fertilisers are not.
const CBAM_GOODS_CATEGORIES = {
  cement:      { indirect_eligible: true,  default_see_direct: 0.766, unit: 'tCO2e/t' },
  iron_steel:  { indirect_eligible: false, default_see_direct: 1.894, unit: 'tCO2e/t' },
  aluminium:   { indirect_eligible: false, default_see_direct: 1.503, unit: 'tCO2e/t' },
  fertiliser:  { indirect_eligible: true,  default_see_direct: 2.340, unit: 'tCO2e/t' },
  hydrogen:    { indirect_eligible: false, default_see_direct: 10.90, unit: 'tCO2e/t' },
  electricity: { indirect_eligible: false, default_see_direct: 0.000, unit: 'tCO2e/MWh' },
};

// Annex II carves these out of CN 72, so indirect emissions DO count for them:
// 7202 2 (ferro-silicon), 7202 30 00, 7202 50 00, 7202 70 00, 7202 80 00,
// 7202 91 00, 7202 92 00, 7202 93 00, 7202 99 (ferro-alloys), and 7204
// (ferrous waste and scrap). Matched as digit prefixes of the CN code.
const IRON_STEEL_ANNEX_II_EXCEPTIONS = [
  '72022', '720230', '720250', '720270', '720280',
  '720291', '720292', '720293', '720299', '7204',
];

// A cn_code that does not parse (no digits, not a string) never matches, so
// iron_steel stays direct-only. Never throws.
function isAnnexIIException(cn_code) {
  if (typeof cn_code !== 'string' && typeof cn_code !== 'number') return false;
  const digits = String(cn_code).replace(/\D/g, '');
  return IRON_STEEL_ANNEX_II_EXCEPTIONS.some((p) => digits.startsWith(p));
}

// Default indirect emission factor (EU grid average proxy — verify against Implementing Reg.)
const DEFAULT_INDIRECT_EF = 0.376; // tCO2e/MWh (EU-28 grid proxy — verify current edition)

export function compute(pp) {
  // An explicit null answers exactly like an absent input (nullish coalescing, not
  // destructuring defaults, which only fire on undefined).
  const src = pp ?? {};
  const cn_code            = src.cn_code ?? '';
  const good_category      = src.good_category ?? 'iron_steel';
  const country_of_origin  = src.country_of_origin ?? '';
  const quantity_tonnes    = src.quantity_tonnes ?? 0;
  const emissions_basis    = src.emissions_basis ?? 'default';   // 'actual' | 'default'
  // Actual data path
  const direct_emissions_factor   = src.direct_emissions_factor ?? null;  // tCO2e/t
  const indirect_emissions_factor = src.indirect_emissions_factor ?? null;  // tCO2e/MWh (electricity consumption per tonne)
  // Precursor emissions (from ART-72 handoff)
  const precursor_emissions       = src.precursor_emissions ?? null;  // { cumulative_see_tco2e: number }
  // Monitoring method
  const monitoring_method  = src.monitoring_method ?? 'calculation-based';
  const electricity_source = src.electricity_source ?? 'grid';

  const base_cat = CBAM_GOODS_CATEGORIES[good_category] ?? CBAM_GOODS_CATEGORIES.iron_steel;
  const resolved_category = CBAM_GOODS_CATEGORIES[good_category] ? good_category : 'iron_steel';
  const cat = resolved_category === 'iron_steel' && isAnnexIIException(cn_code)
    ? { ...base_cat, indirect_eligible: true }
    : base_cat;

  // ── Specific embedded emissions (SEE) ──
  let see_direct, see_indirect, default_markup_applied;

  if (emissions_basis === 'actual' && direct_emissions_factor !== null) {
    see_direct          = +direct_emissions_factor;
    see_indirect        = cat.indirect_eligible && indirect_emissions_factor !== null
      ? +(indirect_emissions_factor * DEFAULT_INDIRECT_EF).toFixed(4)
      : 0;
    default_markup_applied = false;
  } else {
    // Default values path — defaults are priced at base value (markup applied by ART-70)
    see_direct          = cat.default_see_direct;
    see_indirect        = cat.indirect_eligible ? +(DEFAULT_INDIRECT_EF * 0.5).toFixed(4) : 0;
    default_markup_applied = true;
  }

  const see_total = +(see_direct + see_indirect).toFixed(4);

  // ── Precursor contribution ──
  const precursor_contribution = precursor_emissions?.cumulative_see_tco2e ?? 0;

  // ── Total embedded emissions ──
  const total_from_see = +(see_total * quantity_tonnes).toFixed(3);
  const total_embedded_emissions_tco2e = +(total_from_see + precursor_contribution).toFixed(3);

  // ── Data quality flag ──
  const data_quality_flag = emissions_basis === 'actual' ? 'HIGH' : 'DEFAULT_VALUES';

  // ── Compliance flags ──
  const compliance_flags = [];
  if (default_markup_applied)              compliance_flags.push('DEFAULT_VALUES_USED');
  if (cat.indirect_eligible && see_indirect > 0) compliance_flags.push('INDIRECT_EMISSIONS_INCLUDED');
  if (!precursor_emissions && ['iron_steel', 'aluminium'].includes(good_category)) {
    compliance_flags.push('PRECURSOR_DATA_MISSING');
  }
  if (quantity_tonnes <= 0) compliance_flags.push('ZERO_QUANTITY');

  const output_payload = {
    total_embedded_emissions_tco2e,
    see_direct,
    see_indirect,
    see_total,
    basis:                 emissions_basis,
    default_markup_applied,
    precursor_contribution,
    monitoring_method,
    data_quality_flag,
    caveats: [...compliance_flags],
    quantity_tonnes,
    good_category,
    cn_code,
    country_of_origin,
    reference: {
      methodology:  'CBAM Reg. 2023/956 Annexes III/IV (embedded-emissions methodology)',
      default_data: 'CBAM Implementing Regulation default values — verify current edition',
      note:         'DECISION-SUPPORT DRAFT — not a filed CBAM declaration. Verify all emission factors and methodology rules against the current CBAM Implementing Regulation before use in any official declaration.',
    },
  };

  return { output_payload, compliance_flags };
}

export async function buildArtifact(pp, { now, parent_hashes = [], parent_tool_ids = [], chain_depth = 0 } = {}) {
  const { output_payload, compliance_flags } = compute(pp);
  const hash = await executionHash(pp, output_payload);
  return {
    '@context':         'https://ainumbers.co/chaingraph/context/v0.3/context.jsonld',
    chaingraph_version: '0.4.0',
    compute_mode:       'server',
    mandate_type:       meta.mandate_type,
    tool_id:            TOOL_ID,
    tool_version:       TOOL_VERSION,
    generated_at:       now ?? null,
    execution_hash:     hash,
    chain:              { parent_hashes, parent_tool_ids, chain_depth },
    policy_parameters:  pp,
    output_payload,
    compliance_flags,
    audit_signature:    { payloadType: 'application/vnd.openchain.graph+json;version=0.4', payload: '', signatures: [] },
  };
}
