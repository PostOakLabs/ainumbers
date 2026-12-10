/**
 * art-71-cbam-certificate-cost-engine.kernel.mjs
 * CBAM Certificate Cost & Free-Allocation Engine.
 * Converts embedded emissions (from ART-69) into CBAM certificate liability:
 * screens the mass-based de minimis exemption, selects the pricing rule for the
 * vintage year, deducts the free allocation adjustment (CBAM factor x CSCF x
 * caller-supplied benchmark x imported mass), deducts origin carbon price, and
 * projects the purchase/surrender schedule.
 * Pure decision kernel — no DOM, no window, no Date.now().
 *
 * Provenance for every threshold, date and rule below lives in node metadata
 * (standards_basis / cited_clause_digest / description) and in the payload
 * `reference` block, never in this source. Values are carried from the pinned
 * correction spec; none is derived here.
 *
 * EDUCATIONAL: outputs are decision-support drafts, not official declarations.
 */
import { executionHash } from './_hash.mjs';

const TOOL_ID      = 'art-71-cbam-certificate-cost-engine';
const TOOL_VERSION = '1.1.0';

export const meta = {
  tool_id:      TOOL_ID,
  tool_version: TOOL_VERSION,
  mcp_name:     'model_cbam_certificate_cost',
  mandate_type: 'compliance_mandate',
  gpu:          false,
};

// ─── CBAM factor schedule ───────────────────────────────────────────────────
// Factor = share of costs not covered by free EU-ETS allowances.
// UNCHANGED by the 2025 amending regulation as of 2026-08-31 (it moves no factor-schedule
// text; the clause locators live in the cbam_factor_source payload field below, never here);
// carried forward byte-identically.
const CBAM_FACTOR = {
  2026: 0.025,
  2027: 0.050,
  2028: 0.100,
  2029: 0.225,
  2030: 0.485,
  2031: 0.610,
  2032: 0.735,
  2033: 0.860,
  2034: 1.000,
};

// Years outside the declared table fall back to the full (unabated) factor.
// Conservative by construction: it never under-states liability. Emitted as
// `cbam_factor_source_year: null` plus the CBAM_FACTOR_YEAR_OUT_OF_TABLE flag
// so the fallback is visible rather than silent.
const CBAM_FACTOR_FALLBACK = 1.000;
const getCbamFactor = (year) => CBAM_FACTOR[+year] ?? CBAM_FACTOR_FALLBACK;
const isTabledYear  = (year) => Object.prototype.hasOwnProperty.call(CBAM_FACTOR, String(+year));

// ─── Free allocation adjustment (CIR (EU) 2025/2620) ────────────────────────
// FAA_g = SEFA_g x M_g (Eq 1). Actual data: SEFA = CBAM_y x CSCF_y x BM*_g (Eq 2/3);
// complex goods add the precursor term (Eq 4/5); default values: CBAM_y x CSCF_y x BM_g (Eq 6).
// CBAM_y is the legal CBAM factor = 1 minus the unabated share held in CBAM_FACTOR above.
// The benchmark is a caller-supplied value from Annex pt 5.3 of that regulation and is
// never embedded here. CSCF defaults to 100% for 2026-2030 only (the 2026 uniform-factor Implementing Decision).
const CSCF_DEFAULT_FROM_YEAR = 2026;
const CSCF_DEFAULT_TO_YEAR   = 2030;
const CSCF_DEFAULT_VALUE     = 1.0;
const ELECTRICITY_CN_CODE    = '27160000';
const isFiniteNum   = (v) => typeof v === 'number' && Number.isFinite(v);
const normCn        = (c) => (typeof c === 'string' ? c.replace(/\s+/g, '') : '');

// ─── Quarterly minimum holding ──────────────────────────────────────────────
const QUARTERLY_HOLDING_MINIMUM_SHARE = 0.50;
const HOLDING_RULE_APPLIES_FROM_YEAR  = 2027;
const HOLDING_RULE_APPLIES_FROM       = '2027-01-01';

// ─── Certificate sales ──────────────────────────────────────────────────────
const CERTIFICATE_SALES_START = '2027-02-01';

// ─── Mass-based de minimis ──────────────────────────────────────────────────
const DE_MINIMIS_THRESHOLD_T      = 50;
const DE_MINIMIS_EXCLUDED_SECTORS = ['electricity', 'hydrogen'];

// ─── Pricing rules ──────────────────────────────────────────────────────────
const QUARTERLY_PRICING_VINTAGE_YEAR = 2026;

const QUARTERS = ['Q1', 'Q2', 'Q3', 'Q4'];

// Provisions of the amending regulation this tool deliberately does not model.
// Named so a reader never mistakes silence for ignorance.
const OMNIBUS_OUT_OF_SCOPE = [
  'Repurchase limit rewrite (Reg. (EU) 2023/956 Art 23(2) as replaced by Reg. (EU) 2025/2083 Art 1(19)): not modelled by this tool',
  'Repurchase window for 2026-vintage certificates (Art 23(2a)): not modelled by this tool',
  'Cancellation regime (Art 24 as replaced, annual cancellation on 1 November, and the 1 November 2027 derogation for 2026-vintage certificates): not modelled by this tool',
];

// Reader-facing rendering of each conditional flag. `caveats` mirrors the raised
// flag set into output_payload so a consumer reading only the payload can still
// see that this result carries a qualification.
const CAVEAT_TEXT = {
  CBAM_FACTOR_YEAR_OUT_OF_TABLE:        'Requested year is outside the published factor table; the full unabated factor was applied as a conservative fallback.',
  DE_MINIMIS_INPUT_MISSING:             'No annual imported net mass was declared, so the mass-based de minimis exemption could not be screened and was not applied.',
  DE_MINIMIS_SECTOR_EXCLUDED:           'The de minimis exemption does not reach electricity or hydrogen, so no exemption was applied despite the declared mass.',
  DE_MINIMIS_EXEMPT:                    'Declared annual net mass does not exceed the threshold, so every obligation is exempted and all liability figures are zero.',
  DE_MINIMIS_THRESHOLD_EXCEEDED_ALL_GOODS: 'Declared annual net mass exceeds the threshold, which pulls all goods imported that calendar year into scope.',
  QUARTER_PRICE_FALLBACK:               'At least one quarter had no caller-supplied quarterly average; the single reference price was used for that quarter.',
  HOLDING_RULE_PRE_2027:                'A quarterly holding schedule was requested for a vintage the minimum-holding obligation does not yet bind; no holding requirement was asserted.',
  HOLDING_GRACE_QUARTER_APPLIED:        'A threshold-exceedance quarter was supplied, so the holding obligation is first enforced at the end of the following quarter.',
  HOLDING_REQUIREMENT_SHORTFALL:        'The projected holdings fall short of the quarterly minimum in at least one quarter.',
  ORIGIN_PRICE_CREDIT_APPLIED:          'An origin carbon price was supplied and credited; it must be verified against the origin scheme before relying on it.',
  ORIGIN_PRICE_UNVERIFIED:              'No origin carbon price was supplied, so no credit was deducted.',
  HIGH_CBAM_FACTOR_YEAR:                'The vintage falls in the steep part of the free-allocation phase-out; liability rises sharply year on year.',
  FREE_ALLOCATION_BENCHMARK_MISSING:    'No benchmark value was supplied, so the free allocation adjustment could not be computed and every liability figure is withheld (null). Supply the Annex pt 5.3 benchmark for the CN code and year band.',
  FREE_ALLOCATION_IMPORT_MASS_MISSING:  'No imported mass for the good was supplied, so the free allocation adjustment could not be computed and every liability figure is withheld (null).',
  FREE_ALLOCATION_CSCF_UNAVAILABLE:     'No cross-sectoral correction factor was supplied and none is published for this year, so the free allocation adjustment could not be computed and every liability figure is withheld (null).',
  FREE_ALLOCATION_ZERO_ELECTRICITY:     'Electricity (CN 2716 00 00) takes a free allocation adjustment of zero, so no deduction was made.',
  FREE_ALLOCATION_EXCEEDS_EMBEDDED:     'The free allocation adjustment exceeds the embedded emissions, so the signed liability is negative. The captured implementing regulation sets no floor or cap; the certificate count is not reduced below zero.',
  FREE_ALLOCATION_DEFAULT_VALUES_BASIS: 'Default values are declared, so the default benchmark (Annex pt 5.3 column B) applies and precursor terms are not added.',
};

export function compute(pp) {
  const {
    embedded_emissions_tco2e      = 0,
    cbam_factor_year              = 2026,
    origin_carbon_price_eur_per_t = 0,
    eua_reference_price           = 65,   // EUR/tCO₂e — synthetic default; use actual EUA
    import_schedule               = [],   // [{ quarter: 'Q1', emissions: number }]
    annual_imported_net_mass_t    = null, // tonnes net mass, all CN codes, per importer per year
    cbam_sector                   = null, // 'iron_steel'|'aluminium'|'fertilisers'|'cement'|'electricity'|'hydrogen'
    threshold_exceeded_quarter    = null, // 'Q1'..'Q4' — quarter the mass threshold was exceeded in
    eua_quarter_avg_prices        = null, // { Q1?, Q2?, Q3?, Q4? } EUR/tCO₂e quarterly averages
    cn_code                       = null, // CN code of the good, e.g. '2523 10 00'; electricity (2716 00 00) takes FAA = 0
    import_mass_t                 = null, // M_g: tonnes of this good imported in the declaration year
    benchmark_tco2e_per_t         = null, // BM* (actual data) or BM (default values), Annex pt 5.3, caller-supplied
    use_default_values            = false,// true: default values declared, benchmark is the column B value
    cscf                          = null, // CSCF_y; null means 1.0 for 2026-2030 and unavailable otherwise
    precursor_sefa_sum_tco2e_per_t = 0,   // complex goods: SUM of m_i x SEFA_i (Eq 4/5), caller-supplied
  } = pp;

  const compliance_flags = [];
  const year = +cbam_factor_year;

  const cbam_factor = getCbamFactor(year);
  if (!isTabledYear(year)) compliance_flags.push('CBAM_FACTOR_YEAR_OUT_OF_TABLE');

  // ── 1. De minimis screen (evaluated first: it can extinguish every obligation) ──
  const sector_excluded_from_de_minimis = DE_MINIMIS_EXCLUDED_SECTORS.includes(cbam_sector);
  const mass_declared = typeof annual_imported_net_mass_t === 'number' && Number.isFinite(annual_imported_net_mass_t);

  let de_minimis_exemption = false;
  if (!mass_declared) {
    // Absence is not a pass: an undeclared mass never zeroes liability.
    compliance_flags.push('DE_MINIMIS_INPUT_MISSING');
  } else if (sector_excluded_from_de_minimis) {
    compliance_flags.push('DE_MINIMIS_SECTOR_EXCLUDED');
  } else if (annual_imported_net_mass_t <= DE_MINIMIS_THRESHOLD_T) {
    de_minimis_exemption = true;
    compliance_flags.push('DE_MINIMIS_EXEMPT');
  } else {
    // Exceeding the threshold pulls ALL goods imported that year into scope.
    compliance_flags.push('DE_MINIMIS_THRESHOLD_EXCEEDED_ALL_GOODS');
  }

  // ── 2. Pricing rule selection ──
  const quarterly_pricing = year === QUARTERLY_PRICING_VINTAGE_YEAR;
  const pricing_rule = quarterly_pricing
    ? 'quarterly-average-of-quarter-of-importation'
    : 'weekly-closing-average';

  const quarterPrice = (quarter) => {
    if (!quarterly_pricing) return eua_reference_price;
    const q = eua_quarter_avg_prices && typeof eua_quarter_avg_prices === 'object'
      ? eua_quarter_avg_prices[quarter]
      : undefined;
    if (typeof q === 'number' && Number.isFinite(q)) return q;
    return null; // caller supplied no average for this quarter
  };

  // ── 3. Free allocation adjustment (CIR (EU) 2025/2620 Eq 1/2/4/6) ──
  const legal_cbam_factor = +(1 - cbam_factor).toFixed(3);
  const is_electricity = cbam_sector === 'electricity' || normCn(cn_code) === ELECTRICITY_CN_CODE;
  const cscf_in_default_range = year >= CSCF_DEFAULT_FROM_YEAR && year <= CSCF_DEFAULT_TO_YEAR;
  const cscf_applied = isFiniteNum(cscf) ? cscf : (cscf_in_default_range ? CSCF_DEFAULT_VALUE : null);
  const precursor_term = (!use_default_values && isFiniteNum(precursor_sefa_sum_tco2e_per_t))
    ? precursor_sefa_sum_tco2e_per_t : 0;

  let free_allocation_adjustment_tco2e = 0;
  let free_allocation_refusal = null;
  let free_allocation_status = 'COMPUTED';
  if (de_minimis_exemption) {
    free_allocation_status = 'NOT_APPLICABLE_DE_MINIMIS';
  } else if (is_electricity) {
    // The adjustment for electricity (CN 2716 00 00) is zero by rule.
    free_allocation_status = 'ZERO_ELECTRICITY';
    compliance_flags.push('FREE_ALLOCATION_ZERO_ELECTRICITY');
  } else if (!isFiniteNum(benchmark_tco2e_per_t) || benchmark_tco2e_per_t < 0) {
    free_allocation_refusal = 'FREE_ALLOCATION_BENCHMARK_MISSING';
  } else if (!isFiniteNum(import_mass_t) || import_mass_t < 0) {
    free_allocation_refusal = 'FREE_ALLOCATION_IMPORT_MASS_MISSING';
  } else if (cscf_applied === null) {
    free_allocation_refusal = 'FREE_ALLOCATION_CSCF_UNAVAILABLE';
  } else {
    const sefa = legal_cbam_factor * cscf_applied * benchmark_tco2e_per_t + precursor_term;
    free_allocation_adjustment_tco2e = +(sefa * import_mass_t).toFixed(3);
    if (use_default_values) compliance_flags.push('FREE_ALLOCATION_DEFAULT_VALUES_BASIS');
  }
  if (free_allocation_refusal) {
    free_allocation_status = 'REFUSED';
    compliance_flags.push(free_allocation_refusal);
  }
  const refused = free_allocation_refusal !== null;

  // ── 4. Net CBAM liability: embedded emissions minus the free allocation adjustment ──
  // No floor or cap is applied to the signed figure: neither the CBAM Regulation's free
  // allocation article nor the implementing regulation states one. A surplus is reported by flag; the certificate count
  // itself never goes below zero.
  const signed_liability_tco2e = de_minimis_exemption
    ? 0
    : +(embedded_emissions_tco2e - free_allocation_adjustment_tco2e).toFixed(3);
  if (!refused && !de_minimis_exemption && free_allocation_adjustment_tco2e > embedded_emissions_tco2e) {
    compliance_flags.push('FREE_ALLOCATION_EXCEEDS_EMBEDDED');
  }
  const gross_liability_tco2e = refused ? null : signed_liability_tco2e;
  const origin_price_credit = refused ? null : (de_minimis_exemption
    ? 0
    : Math.min(
        +(origin_carbon_price_eur_per_t * embedded_emissions_tco2e).toFixed(2),
        +(Math.max(0, signed_liability_tco2e) * eua_reference_price).toFixed(2)
      ));
  const net_liability_eur = refused ? null : (de_minimis_exemption
    ? 0
    : Math.max(0, +(signed_liability_tco2e * eua_reference_price - origin_price_credit).toFixed(2)));
  const certificates_required = refused ? null : ((!de_minimis_exemption && eua_reference_price > 0)
    ? +Math.ceil(net_liability_eur / eua_reference_price)
    : 0);
  const certificate_liability_eur = net_liability_eur;

  // ── 4. Free-allocation phase-out context ──
  const free_allocation_phaseout_pct = +((1 - cbam_factor) * 100).toFixed(1);

  // ── 5. Quarterly schedule: per-quarter cost always, holding obligation only
  // for vintages it is in force for. The two are gated separately on purpose:
  // the quarter-of-importation pricing rule governs the 2026 vintage, which is
  // precisely a vintage the minimum-holding obligation does NOT yet bind. For
  // those vintages `holding_required` is null (no entitlement asserted either
  // way), never a number a caller could read as a 50% allowance.
  const holding_rule_applies = year >= HOLDING_RULE_APPLIES_FROM_YEAR;
  const grace_index = QUARTERS.indexOf(threshold_exceeded_quarter);
  if (grace_index >= 0) compliance_flags.push('HOLDING_GRACE_QUARTER_APPLIED');

  const quarterly_holding_schedule = [];
  if (import_schedule.length > 0 && !holding_rule_applies) {
    compliance_flags.push('HOLDING_RULE_PRE_2027');
  }
  if (import_schedule.length > 0 && !de_minimis_exemption && !refused) {
    let cumulative_certs = 0;
    const schedule_total = import_schedule.reduce((s, e) => s + (isFiniteNum(e.emissions) ? e.emissions : 0), 0);
    for (const entry of import_schedule) {
      const q_price_applied = quarterPrice(entry.quarter);
      const price = q_price_applied === null ? eua_reference_price : q_price_applied;
      if (quarterly_pricing && q_price_applied === null && !compliance_flags.includes('QUARTER_PRICE_FALLBACK')) {
        compliance_flags.push('QUARTER_PRICE_FALLBACK');
      }
      // The quarter carries its emissions share of the free allocation adjustment.
      const q_faa = schedule_total > 0 ? free_allocation_adjustment_tco2e * entry.emissions / schedule_total : 0;
      const q_liability = +((entry.emissions - q_faa) * price - origin_price_credit / import_schedule.length).toFixed(2);
      cumulative_certs += price > 0 ? Math.ceil(Math.max(0, q_liability) / price) : 0;
      // Grace: enforcement starts at the END of the quarter FOLLOWING the one
      // in which the mass threshold was exceeded.
      const holding_enforced = holding_rule_applies
        && (grace_index < 0 ? true : QUARTERS.indexOf(entry.quarter) > grace_index);
      quarterly_holding_schedule.push({
        quarter:          entry.quarter,
        q_price_applied,
        q_liability_eur:  +Math.max(0, q_liability).toFixed(2),
        cumulative_certs_required: cumulative_certs,
        holding_applies:  holding_rule_applies,
        holding_enforced,
        holding_required: holding_rule_applies
          ? (holding_enforced ? +Math.ceil(cumulative_certs * QUARTERLY_HOLDING_MINIMUM_SHARE) : 0)
          : null,
      });
    }
  }

  const surrender_deadline = `30 Sep ${year + 1}`;
  const purchase_window = quarterly_pricing ? `from ${CERTIFICATE_SALES_START}` : 'weekly sales';

  // ── 6. Remaining compliance flags ──
  if (quarterly_holding_schedule.some(q => q.holding_required > 0 && q.cumulative_certs_required * QUARTERLY_HOLDING_MINIMUM_SHARE > q.holding_required)) {
    compliance_flags.push('HOLDING_REQUIREMENT_SHORTFALL');
  }
  if (origin_carbon_price_eur_per_t > 0) compliance_flags.push('ORIGIN_PRICE_CREDIT_APPLIED');
  if (!origin_carbon_price_eur_per_t)     compliance_flags.push('ORIGIN_PRICE_UNVERIFIED');
  if (cbam_factor >= 0.485)               compliance_flags.push('HIGH_CBAM_FACTOR_YEAR');

  const caveats = compliance_flags.filter((f) => f in CAVEAT_TEXT).map((f) => CAVEAT_TEXT[f]);

  const output_payload = {
    certificate_liability_eur,
    certificates_required,
    cbam_factor:                cbam_factor,
    cbam_factor_applied:        cbam_factor,
    cbam_factor_year_tabled:    isTabledYear(year),
    free_allocation_phaseout_pct,
    free_allocation_status,
    free_allocation_adjustment_tco2e: refused ? null : free_allocation_adjustment_tco2e,
    free_allocation_legal_cbam_factor: legal_cbam_factor,
    free_allocation_cscf_applied: cscf_applied,
    free_allocation_benchmark_basis: use_default_values
      ? 'default benchmark BM (Annex pt 5.3 column B), caller-supplied'
      : 'actual-data benchmark BM* (Annex pt 5.3 column A), caller-supplied',
    free_allocation_benchmark_tco2e_per_t: isFiniteNum(benchmark_tco2e_per_t) ? benchmark_tco2e_per_t : null,
    free_allocation_import_mass_t: isFiniteNum(import_mass_t) ? import_mass_t : null,
    free_allocation_source: 'Implementing Regulation (EU) 2025/2620 Annex pt 2 Eq 1, pt 3 Eq 2-5 (actual data), pt 4 Eq 6 (default values), Art 1(2) (electricity zero), Art 3; Reg. (EU) 2023/956 Art 31; Directive 2003/87/EC Art 10a(1a) as inserted by Directive (EU) 2023/959; Implementing Decision (EU) 2026/1862 Art 1 (CSCF 100% for 2026-2030). The benchmark is the caller\'s Annex pt 5.3 value and is not embedded; the 2026 benchmarks are due an update for goods imported from 1 Jan 2027. No floor or cap is applied beyond the text of those acts.',
    origin_price_credit,
    gross_liability_tco2e,
    net_liability_eur,
    eua_reference_price,
    cbam_factor_year: year,
    de_minimis_exemption,
    de_minimis_threshold_t: DE_MINIMIS_THRESHOLD_T,
    de_minimis_threshold_source: 'Reg. (EU) 2025/2083, Annex VII pt 1 (single mass-based threshold); movable by delegated act under Art 2a(3) where the recomputed value deviates by more than 15 tonnes',
    pricing_rule,
    pricing_rule_source: 'Art 21(1a) (2026 vintage, quarterly average of the quarter of importation) / Art 21(1) (weekly closing average), Reg. (EU) 2023/956 as amended by Reg. (EU) 2025/2083 Art 1(17)',
    certificate_sales_start: CERTIFICATE_SALES_START,
    purchase_window,
    quarterly_holding_minimum_share: QUARTERLY_HOLDING_MINIMUM_SHARE,
    holding_rule_applies_from: HOLDING_RULE_APPLIES_FROM,
    holding_rule_applies,
    holding_basis: 'at least 50% of embedded emissions imported since start of calendar year (Annex IV default values without the point-4.1 mark-up, or the prior-year surrendered count for the same CN codes and countries of origin); the free-allocation adjustment under Art 31 is taken into account',
    quarterly_holding_schedule,
    surrender_deadline,
    caveats,
    omnibus_out_of_scope: OMNIBUS_OUT_OF_SCOPE,
    reference: {
      cbam_factor_source:   'CBAM factor schedule: Directive 2003/87/EC Art 10a(1a), applied through the Art 31 free-allocation adjustment (LOCATOR-UNRETRIEVED: the directive text itself was not retrieved; values carried forward unchanged). Confirmed untouched by Reg. (EU) 2025/2083, whose Art 1 amendment list contains no Art 31 and no directive amendment.',
      reference_version:    'EU-2025-2083-OJ-2025-10-17',
      superseded_reference: 'CBAM-IR-v1.0-2024-Q4 (superseded: the 80% quarterly minimum holding it carried was replaced by 50% from 1 Jan 2027)',
      holding_rule_source:  'Reg. (EU) 2023/956 Art 22(2) and Art 22(2a) as replaced/inserted by Reg. (EU) 2025/2083 Art 1(18)(b)-(c); applicable from 1 Jan 2027 per Art 36(2) point (c) as added by Art 1(27)(a)',
      surrender_rule_source: 'Reg. (EU) 2023/956 Art 22(1) as replaced by Reg. (EU) 2025/2083 Art 1(18)(a): by 30 September of each year, and for the first time in 2027 for the year 2026',
      sales_start_source:   'Reg. (EU) 2023/956 Art 20(1) as replaced by Reg. (EU) 2025/2083 Art 1(16)(a); applicable from 1 Feb 2027 per Art 36(2) point (d)',
      eua_price_note:       'EUA reference price is a user-supplied input. No certificate sales occur before 2027-02-01; 2026-vintage certificates are purchased from 2027-02-01 at the quarterly average of the quarter of importation, and weekly closing-average pricing applies from 2027 onward.',
    },
    note: 'DECISION-SUPPORT DRAFT, not an official CBAM declaration. Certificate liability depends on actual EUA auction prices and origin carbon-price verification. Quarterly minimum holding is 50% of embedded emissions imported since the start of the calendar year, applying from 1 Jan 2027; surrender is due 30 Sep each year, first in 2027 for the 2026 year. Provisions listed in omnibus_out_of_scope are not modelled.',
  };

  return { output_payload, compliance_flags };
}

export async function buildArtifact(pp, { now = null, parent_hashes = [], parent_tool_ids = [], chain_depth = 0 } = {}) {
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
