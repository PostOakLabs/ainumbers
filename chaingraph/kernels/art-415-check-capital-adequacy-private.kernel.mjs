/**
 * art-415-check-capital-adequacy-private.kernel.mjs
 * Private-input US capital adequacy check under OCG Standard §25 ocg-private-input@1.
 * Eligible capital (CET1, tier 1, total), risk-weighted assets and average total assets are the
 * PRIVATE witness: never present in policy_parameters, output_payload, or the execution_hash
 * preimage. Only a sha256-salted@1 hiding commitment sits at
 * policy_parameters.capital_inputs_commitment. Proves "we are above the minimum, and this is the
 * payout band and PCA category" without disclosing capital or RWA.
 *
 * Rule text implemented (12 CFR, eCFR as of 2026-12-09):
 *  - Minimum risk-based ratios (12 CFR 217.10 / 3.10 / 324.10): CET1 4.5, tier 1 6.0, total 8.0 (percent of RWA).
 *  - Capital conservation buffer (12 CFR 217.11(a)(3), 3.11, 324.11): the LOWEST of (CET1 ratio minus 4.5),
 *    (tier 1 ratio minus 6.0), (total capital ratio minus 8.0); zero if any ratio is at or below its minimum.
 *  - Maximum payout ratio (Table 1, 217.11(a)(4)): buffer greater than 2.5 + 100% of the countercyclical
 *    capital buffer (CCyB) amount = no limitation; less than or equal to that and greater than 1.875 + 75% of
 *    CCyB = 60%; then 1.25 + 50% = 40%; then 0.625 + 25% = 20%; at or below 0.625 + 25% of CCyB = 0%.
 *    Every boundary is inclusive at its top and exclusive at its bottom.
 *  - Institutions subject to 12 CFR 225.8 or 238.170 (217.11(c)): the standardized-approach buffer requirement is
 *    the stress capital buffer (SCB) requirement + CCyB + GSIB surcharge, and Table 2 bands are fractions of that
 *    requirement (100/75/50/25%). Only the standardized leg is evaluated here; see scope_note.
 *  - Prompt corrective action, well capitalized (12 CFR 6.4(b)(1), 208.43(b)(1), 324.403(b)(1)): CET1 6.5 or
 *    greater AND tier 1 8.0 or greater AND total 10.0 or greater AND leverage 5.0 or greater AND not subject to
 *    a written agreement, order, capital directive or prompt corrective action directive. Adequately capitalized:
 *    CET1 4.5, tier 1 6.0, total 8.0, leverage 4.0 (all "or greater") and not well capitalized.
 *
 * A CET1-only input can never return well_capitalized: missing inputs are a named refusal, and there is no
 * default minimum. Solvency II and any regime other than us_capital_rules are named refusals.
 *
 * Pure decision kernel - no DOM, no window, no Date.now(), no Math.random().
 */
import { executionHash, cgCanon } from './_hash.mjs';

const TOOL_ID      = 'art-415-check-capital-adequacy-private';
const TOOL_VERSION = '1.0.0';

export const meta = {
  tool_id:      TOOL_ID,
  tool_version: TOOL_VERSION,
  mcp_name:     'check_capital_adequacy_private',
  mandate_type: 'analytics_mandate',
  gpu:          false,
  // §25 profile marker — see art-413's identical note. buildArtifact's first argument is the
  // PRIVATE WITNESS (capital_inputs/salt), not policy_parameters (commitment only).
  private_input_profile: 'ocg-private-input@1',
};

const REGULATORY_CITATION = 'US capital rules: 12 CFR 217.11 (Board), 3.11 (OCC), 324.11 (FDIC) capital conservation buffer and payout bands; 12 CFR 6.4, 208.43, 324.403 prompt corrective action; 12 CFR 225.8 and 238.170 stress capital buffer (eCFR as of 2026-12-09).';

const REGIME = 'us_capital_rules';
const ENTITY_STANDARD = 'standard';
const ENTITY_SCB = 'scb_holding_company';

// All comparisons run on integers: percent x 1e9. This keeps every band edge exact
// (a buffer of exactly 2.5 is never nudged across the edge by binary floating point).
const U = 1e9;
const toU = (pct) => Math.round(pct * U);
const ratioU = (num, den) => Math.round((num / den) * 100 * U);

const MIN_CET1_U  = toU(4.5);
const MIN_T1_U    = toU(6.0);
const MIN_TOTAL_U = toU(8.0);
const MIN_LEV_U   = toU(4.0);
const WELL_CET1_U  = toU(6.5);
const WELL_T1_U    = toU(8.0);
const WELL_TOTAL_U = toU(10.0);
const WELL_LEV_U   = toU(5.0);
const SCB_FLOOR_U  = toU(2.5);

const REFUSAL_DETAIL = new Map(Object.entries({
  SOLVENCY2_NOT_MODELLED: 'Solvency II SCR coverage is not modelled by this check; use calculate_solvency2_scr_ratio (art-180).',
  REGIME_REQUIRED: 'regime is required and must be us_capital_rules; there is no default regime.',
  REGIME_NOT_MODELLED: 'Only regime us_capital_rules is modelled; no other regime is evaluated.',
  ENTITY_CLASS_REQUIRED: 'entity_class is required: standard (not subject to 12 CFR 225.8 or 238.170) or scb_holding_company. A fixed 2.5 percent buffer is never assumed.',
  ENTITY_CLASS_NOT_MODELLED: 'entity_class must be standard or scb_holding_company.',
  SCB_INPUT_REQUIRED: 'An scb_holding_company needs explicit scb_pct and gsib_surcharge_pct inputs (0 is a valid GSIB surcharge); the stress capital buffer requirement is never defaulted.',
  SCB_BELOW_FLOOR: 'scb_pct is below the 2.5 percent floor in 12 CFR 225.8 and 238.170.',
  SCB_NOT_ALLOWED_FOR_STANDARD: 'scb_pct and gsib_surcharge_pct apply only to entity_class scb_holding_company.',
  INSUFFICIENT_INPUTS: 'cet1_capital, tier1_capital, total_capital, risk_weighted_assets and average_total_assets are all required; a CET1-only or single-ratio input cannot establish the buffer or a prompt corrective action category.',
  INVALID_INPUT: 'Capital figures must be finite non-negative numbers; risk_weighted_assets and average_total_assets must be greater than zero.',
  INCONSISTENT_CAPITAL_TIERS: 'cet1_capital cannot exceed tier1_capital, and tier1_capital cannot exceed total_capital.',
  INVALID_CCYB: 'ccyb_pct must be a finite number from 0 to 2.5.',
  INVALID_DIRECTIVE_FLAG: 'capital_directive must be true or false.',
}));

const refusal = (code) => ({ refused: true, refusal_code: code, refusal_detail: REFUSAL_DETAIL.get(code) });

const isNum = (v) => typeof v === 'number' && Number.isFinite(v);

// Validate the public configuration (regime, entity class, CCyB, SCB inputs, directive flag).
function checkConfig(cfg) {
  if (typeof cfg.regime !== 'string' || cfg.regime === '') return refusal('REGIME_REQUIRED');
  if (/solvency/i.test(cfg.regime)) return refusal('SOLVENCY2_NOT_MODELLED');
  if (cfg.regime !== REGIME) return refusal('REGIME_NOT_MODELLED');
  if (cfg.entity_class === undefined || cfg.entity_class === null) return refusal('ENTITY_CLASS_REQUIRED');
  if (cfg.entity_class !== ENTITY_STANDARD && cfg.entity_class !== ENTITY_SCB) return refusal('ENTITY_CLASS_NOT_MODELLED');
  if (!isNum(cfg.ccyb_pct) || cfg.ccyb_pct < 0 || cfg.ccyb_pct > 2.5) return refusal('INVALID_CCYB');
  if (typeof cfg.capital_directive !== 'boolean') return refusal('INVALID_DIRECTIVE_FLAG');
  if (cfg.entity_class === ENTITY_SCB) {
    if (!isNum(cfg.scb_pct) || !isNum(cfg.gsib_surcharge_pct) || cfg.gsib_surcharge_pct < 0) return refusal('SCB_INPUT_REQUIRED');
    if (toU(cfg.scb_pct) < SCB_FLOOR_U) return refusal('SCB_BELOW_FLOOR');
  } else if (cfg.scb_pct !== null || cfg.gsib_surcharge_pct !== null) {
    return refusal('SCB_NOT_ALLOWED_FOR_STANDARD');
  }
  return null;
}

// Validate the PRIVATE witness.
function checkInputs(ci) {
  const keys = ['cet1_capital', 'tier1_capital', 'total_capital', 'risk_weighted_assets', 'average_total_assets'];
  for (const k of keys) if (ci[k] === undefined || ci[k] === null) return refusal('INSUFFICIENT_INPUTS');
  for (const k of keys) if (!isNum(ci[k]) || ci[k] < 0) return refusal('INVALID_INPUT');
  if (!(ci.risk_weighted_assets > 0) || !(ci.average_total_assets > 0)) return refusal('INVALID_INPUT');
  if (ci.cet1_capital > ci.tier1_capital || ci.tier1_capital > ci.total_capital) return refusal('INCONSISTENT_CAPITAL_TIERS');
  return null;
}

// Max payout ratio from the buffer and the four band edges (top-inclusive, bottom-exclusive).
function payoutBand(bufferU, e100, e75, e50, e25) {
  if (bufferU > e100) return { band: 'no_limit', max_payout_ratio_pct: null };
  if (bufferU > e75)  return { band: 'limit_60pct', max_payout_ratio_pct: 60 };
  if (bufferU > e50)  return { band: 'limit_40pct', max_payout_ratio_pct: 40 };
  if (bufferU > e25)  return { band: 'limit_20pct', max_payout_ratio_pct: 20 };
  return { band: 'limit_0pct', max_payout_ratio_pct: 0 };
}

// ---- pure, deterministic verdict math over the PRIVATE capital figures ----
// Called only with the plaintext witness, held in the prover's memory - never with committed pp.
function capitalAdequacyPrivate(ci, cfg) {
  const cet1U = ratioU(ci.cet1_capital, ci.risk_weighted_assets);
  const t1U   = ratioU(ci.tier1_capital, ci.risk_weighted_assets);
  const totU  = ratioU(ci.total_capital, ci.risk_weighted_assets);
  const levU  = ratioU(ci.tier1_capital, ci.average_total_assets);

  const above_minimum = cet1U >= MIN_CET1_U && t1U >= MIN_T1_U && totU >= MIN_TOTAL_U;

  // Capital conservation buffer: lowest of the three excesses; zero if any ratio is at or below its minimum.
  const bufferU = Math.max(0, Math.min(cet1U - MIN_CET1_U, t1U - MIN_T1_U, totU - MIN_TOTAL_U));
  const ccybU = toU(cfg.ccyb_pct);

  let band; let buffer_requirement_pct; let payout_table;
  if (cfg.entity_class === ENTITY_SCB) {
    const reqU = toU(cfg.scb_pct) + ccybU + toU(cfg.gsib_surcharge_pct);
    buffer_requirement_pct = reqU / U;
    payout_table = 'table_2_standardized_leg';
    band = payoutBand(bufferU, reqU, Math.round(reqU * 0.75), Math.round(reqU * 0.5), Math.round(reqU * 0.25));
  } else {
    buffer_requirement_pct = (SCB_FLOOR_U + ccybU) / U;
    payout_table = 'table_1';
    band = payoutBand(
      bufferU,
      SCB_FLOOR_U + ccybU,
      toU(1.875) + Math.round(ccybU * 0.75),
      toU(1.25) + Math.round(ccybU * 0.5),
      toU(0.625) + Math.round(ccybU * 0.25),
    );
  }

  const well = cet1U >= WELL_CET1_U && t1U >= WELL_T1_U && totU >= WELL_TOTAL_U && levU >= WELL_LEV_U && cfg.capital_directive === false;
  const adequate = cet1U >= MIN_CET1_U && t1U >= MIN_T1_U && totU >= MIN_TOTAL_U && levU >= MIN_LEV_U;
  const pca_category = well ? 'well_capitalized' : (adequate ? 'adequately_capitalized' : 'below_adequately_capitalized');

  return {
    above_minimum, pca_category, band: band.band, max_payout_ratio_pct: band.max_payout_ratio_pct,
    buffer_requirement_pct, payout_table,
  };
}

// §25.1 commitment = sha256(salt ‖ cgCanon(input_value)), hex-encoded, "sha256:"-prefixed.
async function commitPrivateInput(saltHex, inputValue) {
  if (typeof saltHex !== 'string' || saltHex.length < 64 || !/^[0-9a-f]+$/i.test(saltHex)) {
    throw new Error('salt must be a hex string of at least 256 bits (64 hex chars)');
  }
  const saltBytes = new Uint8Array(saltHex.length / 2);
  for (let i = 0; i < saltBytes.length; i++) saltBytes[i] = parseInt(saltHex.slice(i * 2, i * 2 + 2), 16);
  const inputBytes = new TextEncoder().encode(JSON.stringify(cgCanon(inputValue)));
  const combined = new Uint8Array(saltBytes.length + inputBytes.length);
  combined.set(saltBytes, 0);
  combined.set(inputBytes, saltBytes.length);
  const digest = await globalThis.crypto.subtle.digest('SHA-256', combined);
  return 'sha256:' + Array.from(new Uint8Array(digest)).map((b) => b.toString(16).padStart(2, '0')).join('');
}

// See art-413's identical note: satisfies gate harnesses expecting a `compute` export without
// ever recomputing the verdict from policy_parameters alone (SPEC.md §18.3). Defined BEFORE
// buildArtifact so check-engine-parity.mjs's bundler (which extracts everything textually
// preceding `export async function buildArtifact`) captures it.
export function compute(pp) {
  const p = pp || {};
  return {
    above_minimum: null,
    tier: null,
    regime: p.regime ?? null,
    entity_class: p.entity_class ?? null,
    note: 'Private-input node: verdict is not recomputable from policy_parameters alone (SPEC.md §18.3). Call buildArtifact with the private witness, or verify the existing artifact via validate_private_inputs.',
  };
}

const num = (v) => (v === undefined || v === null || v === '' ? v : Number(v));

/**
 * buildArtifact - the wire input `raw` is the caller's PRIVATE witness plus public config:
 *   { capital_inputs: {cet1_capital, tier1_capital, total_capital, risk_weighted_assets, average_total_assets},
 *     salt, regime, entity_class, ccyb_pct?, scb_pct?, gsib_surcharge_pct?, capital_directive? }
 * The returned artifact's policy_parameters carries ONLY the commitment + public fields -
 * `capital_inputs` and `salt` never enter policy_parameters, output_payload, or the §4 preimage.
 */
export async function buildArtifact(raw, { now, parent_hashes = [], parent_tool_ids = [], chain_depth = 0 } = {}) {
  const r = raw || {};
  const capital_inputs = (r.capital_inputs && typeof r.capital_inputs === 'object') ? r.capital_inputs : {};
  const salt = r.salt;

  const cfg = {
    regime: typeof r.regime === 'string' ? r.regime : null,
    entity_class: typeof r.entity_class === 'string' ? r.entity_class : null,
    ccyb_pct: r.ccyb_pct === undefined || r.ccyb_pct === null ? 0 : num(r.ccyb_pct),
    capital_directive: r.capital_directive === undefined || r.capital_directive === null ? false : r.capital_directive,
    scb_pct: r.scb_pct === undefined || r.scb_pct === null ? null : num(r.scb_pct),
    gsib_surcharge_pct: r.gsib_surcharge_pct === undefined || r.gsib_surcharge_pct === null ? null : num(r.gsib_surcharge_pct),
  };

  const refused = checkConfig(cfg) || checkInputs(capital_inputs);
  const verdict = refused ? null : capitalAdequacyPrivate(capital_inputs, cfg);
  const capital_inputs_commitment = await commitPrivateInput(salt, capital_inputs);

  const policy_parameters = {
    capital_inputs_commitment,
    regulatory_citation: REGULATORY_CITATION,
    regime: cfg.regime,
    entity_class: cfg.entity_class,
    ccyb_pct: cfg.ccyb_pct,
    scb_pct: cfg.scb_pct,
    gsib_surcharge_pct: cfg.gsib_surcharge_pct,
    capital_directive: cfg.capital_directive,
  };
  const output_payload = {
    verdict: refused ? 'refused' : 'evaluated',
    refusal_code: refused ? refused.refusal_code : null,
    refusal_detail: refused ? refused.refusal_detail : null,
    above_minimum: verdict ? verdict.above_minimum : null,
    tier: verdict ? verdict.pca_category : null,
    pca_category: verdict ? verdict.pca_category : null,
    payout_band: verdict ? verdict.band : null,
    max_payout_ratio_pct: verdict ? verdict.max_payout_ratio_pct : null,
    payout_table: verdict ? verdict.payout_table : null,
    buffer_requirement_pct: verdict ? verdict.buffer_requirement_pct : null,
    minimum_cet1_pct: 4.5,
    minimum_tier1_pct: 6.0,
    minimum_total_pct: 8.0,
    regulatory_basis: REGULATORY_CITATION + ' Verdict proves the committed capital and RWA figures meet the stated minimum, payout band and prompt corrective action category - the underlying figures are never disclosed (OCG Standard §25 ocg-private-input@1).',
    scope_note: 'Evaluates the capital conservation buffer payout table for the stated entity class (Table 1, or the standardized-approach leg of Table 2 for 12 CFR 225.8 / 238.170 institutions). Not evaluated: the advanced-approaches leg, the leverage buffer and the GSIB-subsidiary leverage tables, the community bank leverage ratio election, and capital categories below adequately capitalized.',
    pii_note: 'ZERO PII disclosed: capital, risk-weighted assets and average total assets are a private witness, never present in policy_parameters or output_payload. Only the verdict, payout band and PCA category are public.',
    not_legal_advice: 'Not legal or regulatory advice. Capital adequacy determinations require review by a qualified capital/treasury officer and the applicable prudential regulator.',
  };

  const hash = await executionHash(policy_parameters, output_payload);

  const flags = refused ? ['CAPITAL_ADEQUACY_REFUSED']
    : [verdict.above_minimum ? 'CAPITAL_ABOVE_MINIMUM' : 'CAPITAL_BELOW_MINIMUM'];
  if (verdict && verdict.band !== 'no_limit') flags.push('PAYOUT_RESTRICTED');

  return {
    '@context': 'https://ainumbers.co/chaingraph/context/v0.3/context.jsonld',
    chaingraph_version: '0.4.0',
    mandate_type: meta.mandate_type,
    tool_id: TOOL_ID,
    tool_version: TOOL_VERSION,
    generated_at: now ?? null,
    execution_hash: hash,
    chain: { parent_hashes, parent_tool_ids, chain_depth },
    policy_parameters,
    output_payload,
    private_inputs: [
      { pointer: '/capital_inputs_commitment', commitment: capital_inputs_commitment, commitment_scheme: 'sha256-salted@1' },
    ],
    compliance_flags: flags,
    compute_mode: 'server',
    audit_signature: { payloadType: 'application/vnd.openchain.graph+json;version=0.4', payload: '', signatures: [] },
  };
}
