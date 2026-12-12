import { executionHash } from './_hash.mjs';

const TOOL_ID = 'art-357-basel-2023-vs-2026-capital-delta-comparator';
const TOOL_VERSION = '1.0.0';

export const meta = {
  tool_id: TOOL_ID, tool_version: TOOL_VERSION,
  mcp_name: 'compare_basel_2023_vs_2026',
  mandate_type: 'compliance_mandate', gpu: false,
};

// Capital-delta comparator: runs the SAME portfolio through the 2023 Basel III Endgame
// NPR risk-weight framework and the 2026 reproposal (2026-03-19, three NPRs) framework,
// then reports the RWA/capital delta on the caller's own book. Representative
// asset-class risk-weight buckets, NOT an exhaustive regulatory table --
// rule_status:"proposed" until finalization (re-pin WU pre-authorized then). Reuses BT-1
// (compute_rwa_erba_2026, art-355) / BT-2 (compute_oprisk_sma_2026, art-356) by tool_id
// reference for future chain wiring; the constants below are pinned here and agree with
// art-355 wherever the two kernels share a bucket.
// Constants are transcribed from the cited Federal Register proposals (see SOURCE for the
// FR page of each value). The output is not benchmarked against any aggregate relief
// figure. BASEL-TAKE2-BUILD-SPEC.md §BT-3.

const CONSTANTS_VERSION = 'BASEL-ART357-FR-REPIN-2026-12-12-V2';
const SOURCE = '2023: 88 FR 64028 (https://www.govinfo.gov/link/fr/88/64028) -- RRE Table 2 (not cash-flow dependent) p 64048 (LTV <=50 40%, 90-100 70%); retail transactor 55 / not-transactor 85 / other retail 110 p 64052; IG corporate 65 only with a publicly traded security (not modelled: 65 applied to every IG exposure) pp 64053-64054; commitment CCF 40 p 64056; business indicator component marginal 12/15/18 percent at $1bn and $30bn p 64085, internal loss multiplier included (floored at 1) but not an input here, so ILM = 1 and 2023 operational capital is a lower bound. 2026: 91 FR 14952 (https://www.govinfo.gov/link/fr/91/14952) -- RRE Table 2 p 14971 (LTV <=50 20%, 90-100 50%); retail transactor 45 / not-transactor 75 / other retail 100 p 14974; IG corporate 65 on internal ratings, no publicly traded gate, pp 14974-14975; commitment CCF 40 p 14978; business indicator component marginal 12/15/18 percent p 15013 (regs p 15188), no internal loss multiplier (fn 216 p 15009, equivalent to ILM = 1). Output floor is not computed. Both texts are proposals: verify against the final rule. rule_status: proposed.';

// asset_class -> { rw_2023, rw_2026 } representative standardized risk weights.
//  - residential_mortgage_low_ltv: Table 2 band LTV <= 50% (not cash-flow dependent).
//  - residential_mortgage_high_ltv: Table 2 band 90% < LTV <= 100% (70% / 50%).
//  - retail_revolving: regulatory retail exposure that is not a transactor (85% / 75%).
//  - off_balance_sheet_commitment: CCF 40% x 100% risk weight (obligor treated as unrated
//    corporate), commitment not unconditionally cancelable; same in both years.
const CREDIT_RW_TABLE = {
  residential_mortgage_low_ltv:  { rw_2023: 0.40, rw_2026: 0.20 },
  residential_mortgage_high_ltv: { rw_2023: 0.70, rw_2026: 0.50 },
  corporate_investment_grade:    { rw_2023: 0.65, rw_2026: 0.65 },
  corporate_unrated:             { rw_2023: 1.00, rw_2026: 1.00 },
  retail_revolving:              { rw_2023: 0.85, rw_2026: 0.75 },
  retail_other:                  { rw_2023: 1.10, rw_2026: 1.00 },
  off_balance_sheet_commitment:  { rw_2023: 0.40, rw_2026: 0.40 },
};
const DEFAULT_RW = { rw_2023: 1.00, rw_2026: 1.00 };

// Business indicator component: marginal schedule, identical in both proposals
// (88 FR p 64085; 91 FR p 15013 and regs p 15188): 12% up to $1bn, 15% from $1bn to
// $30bn, 18% above $30bn. Anchors $120m and $4.47bn are the cumulative amounts at the
// breakpoints. business_indicator is in the same currency units as exposure amounts.
const OPRISK_BI_BREAK_1 = 1e9;
const OPRISK_BI_BREAK_2 = 30e9;
const OPRISK_BIC_AT_BREAK_1 = 120e6;
const OPRISK_BIC_AT_BREAK_2 = 4.47e9;
function businessIndicatorComponent(bi) {
  if (bi <= OPRISK_BI_BREAK_1) return bi * 0.12;
  if (bi <= OPRISK_BI_BREAK_2) return OPRISK_BIC_AT_BREAK_1 + (bi - OPRISK_BI_BREAK_1) * 0.15;
  return OPRISK_BIC_AT_BREAK_2 + (bi - OPRISK_BI_BREAK_2) * 0.18;
}
const RWA_CAPITAL_MULTIPLIER = 12.5; // RWA = capital / 8%
const MIN_CAPITAL_RATIO = 0.08;

function g(v) { return Number.isFinite(Number(v)) ? Number(v) : 0; }
function safeStr(v) { return typeof v === 'string' ? v.trim() : ''; }

export function compute(pp) {
  pp = pp || {};
  const exposures = Array.isArray(pp.exposures) ? pp.exposures : [];
  const business_indicator = g(pp.business_indicator);

  const by_class = {};
  let credit_rwa_2023 = 0;
  let credit_rwa_2026 = 0;
  let unrecognized_asset_class = false;

  for (const exp of exposures) {
    const asset_class = safeStr(exp && exp.asset_class);
    const amount = g(exp && exp.amount);
    const table_entry = CREDIT_RW_TABLE[asset_class];
    if (!table_entry) unrecognized_asset_class = true;
    const { rw_2023, rw_2026 } = table_entry || DEFAULT_RW;

    const rwa_2023 = amount * rw_2023;
    const rwa_2026 = amount * rw_2026;
    credit_rwa_2023 += rwa_2023;
    credit_rwa_2026 += rwa_2026;

    const key = asset_class || 'unclassified';
    if (!by_class[key]) {
      by_class[key] = { asset_class: key, amount: 0, rw_2023, rw_2026, rwa_2023: 0, rwa_2026: 0 };
    }
    by_class[key].amount += amount;
    by_class[key].rwa_2023 += rwa_2023;
    by_class[key].rwa_2026 += rwa_2026;
  }

  const op_capital_2023 = businessIndicatorComponent(business_indicator);
  const op_capital_2026 = businessIndicatorComponent(business_indicator);
  const op_rwa_2023 = op_capital_2023 * RWA_CAPITAL_MULTIPLIER;
  const op_rwa_2026 = op_capital_2026 * RWA_CAPITAL_MULTIPLIER;

  const total_rwa_2023 = credit_rwa_2023 + op_rwa_2023;
  const total_rwa_2026 = credit_rwa_2026 + op_rwa_2026;
  const total_capital_2023 = total_rwa_2023 * MIN_CAPITAL_RATIO;
  const total_capital_2026 = total_rwa_2026 * MIN_CAPITAL_RATIO;

  const delta_rwa = total_rwa_2026 - total_rwa_2023;
  const delta_capital = total_capital_2026 - total_capital_2023;
  const delta_capital_pct = total_capital_2023 > 0 ? delta_capital / total_capital_2023 : 0;

  const direction = delta_capital < 0 ? 'NET_RELIEF_2026_VS_2023'
    : delta_capital > 0 ? 'NET_INCREASE_2026_VS_2023'
    : 'NO_CHANGE';

  const output_payload = {
    portfolio_summary: Object.values(by_class),
    credit_rwa_2023, credit_rwa_2026,
    business_indicator, op_capital_2023, op_capital_2026, op_rwa_2023, op_rwa_2026,
    total_rwa_2023, total_rwa_2026, total_capital_2023, total_capital_2026,
    delta_rwa, delta_capital, delta_capital_pct, direction,
    unrecognized_asset_class,
    rule_status: 'proposed',
    constants_version: CONSTANTS_VERSION,
    source: SOURCE,
    referenced_tool_ids: { erba_2026: 'compute_rwa_erba_2026', oprisk_sma_2026: 'compute_oprisk_sma_2026' },
    disambiguation: 'compare_basel_2023_vs_2026 is a representative-bucket credit + operational-risk capital-delta comparator, NOT an exhaustive regulatory RWA engine. rule_status:"proposed" -- final rule expected ~Q4 2026; this tool will be re-pinned at finalization. It does NOT replace compute_rwa_erba_2026 (art-355, exposure-level ERBA) or compute_oprisk_sma_2026 (art-356, full SMA) for production-grade single-rule-set computation.',
  };

  const compliance_flags = ['BASEL_2023_VS_2026_DELTA_COMPUTED', direction, 'BASEL_2026_REPROPOSAL_RULE_STATUS_PROPOSED'];
  if (unrecognized_asset_class) compliance_flags.push('BASEL_DELTA_UNRECOGNIZED_ASSET_CLASS_DEFAULTED');

  return { output_payload, compliance_flags };
}

export async function buildArtifact(pp, { now, parent_hashes = [], parent_tool_ids = [], chain_depth = 0 } = {}) {
  const { output_payload, compliance_flags } = compute(pp);
  const hash = await executionHash(pp, output_payload);
  return {
    '@context': 'https://ainumbers.co/chaingraph/context/v0.3/context.jsonld',
    chaingraph_version: '0.4.0',
    mandate_type: meta.mandate_type,
    tool_id: TOOL_ID,
    tool_version: TOOL_VERSION,
    generated_at: now ?? null,
    execution_hash: hash,
    chain: { parent_hashes, parent_tool_ids, chain_depth },
    policy_parameters: pp,
    output_payload,
    compliance_flags,
    compute_mode: 'server',
    compute_proof_ready: 'deferred',
    audit_signature: { payloadType: 'application/vnd.openchain.graph+json;version=0.4', payload: '', signatures: [] },
  };
}
