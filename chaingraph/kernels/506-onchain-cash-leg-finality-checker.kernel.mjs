import { executionHash } from './_hash.mjs';

const TOOL_ID = '506-onchain-cash-leg-finality-checker';
const TOOL_VERSION = '1.0.0';

export const meta = {
  tool_id: TOOL_ID,
  tool_version: TOOL_VERSION,
  mcp_name: 'check_cash_leg_finality',
  mandate_type: 'attestation_mandate',
  gpu: false,
};

// Pub. L. 119-27 (GENIUS Act) sec. 4(a)(1)(A): reserves held on an at least 1 to 1 basis against
// outstanding payment stablecoins, comprising only the asset classes in clauses (i)-(viii).
// Enacted 2025-07-18; effective on the earlier of 18 months after enactment (2027-01-18) or
// 120 days after final implementing regulations. Enacted, not yet effective until 2027-01-18.
const TBILL_MAX_DAYS = 93;
const num = (v) => (typeof v === 'number' && Number.isFinite(v) && v > 0 ? v : 0);
const r2 = (v) => Math.round(v * 100) / 100;

// Each class: [clause, amount field, eligibility test over the per-class conditions]
function reserveClasses(pp) {
  const days = (v) => typeof v === 'number' && Number.isFinite(v) && v >= 0 && v <= TBILL_MAX_DAYS;
  return [
    { id: 'CLAUSE_I_CASH', amount: num(pp.reserve_cash_usd), eligible: true },
    { id: 'CLAUSE_II_DEPOSITS', amount: num(pp.reserve_deposits_usd), eligible: pp.deposits_at_insured_institution === true },
    { id: 'CLAUSE_III_TREASURIES', amount: num(pp.reserve_treasuries_usd), eligible: days(pp.treasuries_max_maturity_days) },
    {
      id: 'CLAUSE_IV_REPO',
      amount: num(pp.reserve_repo_usd),
      eligible: pp.repo_overnight === true && days(pp.repo_collateral_max_maturity_days),
    },
    {
      id: 'CLAUSE_V_REVERSE_REPO',
      amount: num(pp.reserve_reverse_repo_usd),
      eligible:
        pp.reverse_repo_overnight === true &&
        pp.reverse_repo_overcollateralized === true &&
        ['tri_party', 'centrally_cleared', 'bilateral_creditworthy'].includes(pp.reverse_repo_structure),
    },
    { id: 'CLAUSE_VI_MMF', amount: num(pp.reserve_mmf_usd), eligible: pp.mmf_invested_solely_in_clauses_i_to_v === true },
    { id: 'CLAUSE_VII_OTHER_FEDERAL', amount: num(pp.reserve_other_federal_usd), eligible: pp.other_federal_regulator_approved === true },
    {
      id: 'CLAUSE_VIII_TOKENIZED',
      amount: num(pp.reserve_tokenized_usd),
      eligible:
        pp.tokenized_complies_with_law === true &&
        ['clause_i', 'clause_ii', 'clause_iii', 'clause_vi', 'clause_vii'].includes(pp.tokenized_underlying_clause),
    },
    // Anything outside clauses (i)-(viii) is never eligible.
    { id: 'NOT_A_PERMITTED_CLASS', amount: num(pp.reserve_other_usd), eligible: false },
  ];
}

export function compute(pp) {
  const {
    finality_model,
    jurisdiction,
    reserve_attestation_available,
    outstanding_tokens,
    depeg_bps = 0,
    redemption_window,
  } = pp;

  // Finality model flags
  const FINALITY_MAP = {
    atomic_dvp_bound:       { flag: 'FINALITY_ATOMIC',          pass: true },
    conditional_irrevocable:{ flag: 'FINALITY_CONDITIONAL',     pass: true },
    standard_blockchain:    { flag: 'FINALITY_BLOCKCHAIN',       pass: true },
    traditional_wire:       { flag: 'FINALITY_TRADITIONAL_WIRE', pass: false },
  };

  const fm = FINALITY_MAP[finality_model] ?? { flag: 'FINALITY_BLOCKCHAIN', pass: true };
  const finality_flag = fm.flag;
  const finality_pass = fm.pass;

  // GENIUS reserve check
  // Pass = eligible reserves >= outstanding tokens (at least 1 to 1) AND no holding in an ineligible class.
  // No attestation bypass: reserve_attestation_available is reported, never relaxes the test.
  const outstanding = num(outstanding_tokens);
  const classes = reserveClasses(pp);
  const eligible_total = classes.filter((c) => c.eligible).reduce((s, c) => s + c.amount, 0);
  const ineligible = classes.filter((c) => !c.eligible && c.amount > 0).map((c) => c.id);
  const is_us = jurisdiction === 'us';
  const coverage_fail = is_us && !(outstanding > 0 && eligible_total >= outstanding);
  const ineligible_fail = is_us && ineligible.length > 0;
  const genius_fail = coverage_fail || ineligible_fail;
  const reserve_shortfall = is_us ? r2(Math.max(0, outstanding - eligible_total)) : 0;

  // Depeg
  const depeg_wide = (depeg_bps / 100) > 1.0;

  // MiCA gap
  const mica_gap = redemption_window === 't2_plus';

  // Verdict
  const has_critical = finality_model === 'traditional_wire' || genius_fail;
  const has_gaps = depeg_wide || mica_gap;

  let verdict;
  if (has_critical) {
    verdict = 'FAIL';
  } else if (has_gaps) {
    verdict = 'CONDITIONAL';
  } else {
    verdict = 'PASS';
  }

  const compliance_flags = [];
  compliance_flags.push(finality_flag);

  if (coverage_fail) compliance_flags.push('GENIUS_RESERVE_FAIL');
  if (ineligible_fail) compliance_flags.push('GENIUS_RESERVE_INELIGIBLE_ASSET');
  if (depeg_wide) compliance_flags.push('DEPEG_RISK_WIDE');
  if (mica_gap) compliance_flags.push('MICA_REDEMPTION_LAG');
  if (verdict === 'PASS') compliance_flags.push('CASH_LEG_PASS');
  if (verdict === 'FAIL') compliance_flags.push('CASH_LEG_FAIL');
  if (verdict === 'CONDITIONAL') compliance_flags.push('CASH_LEG_CONDITIONAL');

  const output_payload = { verdict, finality_flag, finality_pass, has_critical, has_gaps, eligible_reserves_usd: r2(eligible_total), outstanding_tokens: r2(outstanding), reserve_shortfall_usd: reserve_shortfall, ineligible_classes: ineligible, genius_fail, attestation_available: reserve_attestation_available === true, depeg_wide, mica_gap };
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
    audit_signature: { payloadType: 'application/vnd.openchain.graph+json;version=0.4', payload: '', signatures: [] },
  };
}
