import { executionHash } from './_hash.mjs';

const TOOL_ID = 'art-230-compute-hmda-rate-spread';
const TOOL_VERSION = '1.0.0';

export const meta = {
  tool_id: TOOL_ID, tool_version: TOOL_VERSION,
  mcp_name: 'compute_hmda_rate_spread',
  mandate_type: 'compliance_mandate', gpu: false,
};

// ─── HMDA Rate Spread Calculator ─────────────────────────────────────────────
// Computes the HMDA rate spread (APR minus APOR) and says whether the rate-spread
//   field applies to the loan, per the Regulation C rate-spread paragraph named in
//   the table_source output field.
// table_version: "HMDA-FFIEC-RATE-SPREAD-2026-12CFR1003"
//
// Rule text (eCFR as of 2026-12-03): for covered loans
//   and applications that are approved but not accepted, and that are subject to
//   Regulation Z, other than assumptions, purchased covered
//   loans, and reverse mortgages, report the difference between the covered
//   loan's annual percentage rate and the average prime offer rate for a
//   comparable transaction as of the date the interest rate is set. The rule
//   sets no threshold: every such loan is reported, negative spreads included.
//
// FFIEC Filing Instructions Guide (2026), entry 4(a)(12): enter the difference as
//   a percentage to at least three decimal places; if the APR is less than the
//   APOR, enter a negative number; enter "NA" if the requirement to report rate
//   spread does not apply to the covered loan.
//
// Reportability here therefore has one test: the loan is subject to Regulation Z
//   and is not an assumption, a purchased covered loan or a reverse mortgage.
//   Lien type and product type do not change it.
//
// Inputs: apr_pct and apor_pct from the date the rate is set. The user must supply
//   the APOR from the FFIEC weekly table (https://www.ffiec.gov/ratespread/apors.aspx).
//   This kernel validates the arithmetic; it does not fetch the live APOR table
//   (zero-network design). The four flags is_assumption, is_purchased_covered_loan,
//   is_reverse_mortgage and subject_to_reg_z are optional in the schema but required to
//   decide reportability: when any is absent the tool refuses, naming the field, and never
//   infers a value. Applicability is decided before the rates: when the field is known NA
//   (an exclusion flag or action codes 3-7) no APR or APOR is needed. Otherwise a missing, blank,
//   non-numeric or negative apr_pct or apor_pct is refused, and so is a both-zero pair. A
//   nonzero negative spread keeps its sign: three decimals, or more places when three would show 0.000. Optional action_taken (HMDA codes 1-8): the spread is reported
//   only for 1, 2 and 8 and is NA for 3-7; absent assumes an originated loan.
//
// Disambiguation: compute_hmda_rate_spread calculates the HMDA reporting rate
//   spread (APR minus APOR). This is distinct from classify_qm_apr_apor_spread which
//   tests QM safe-harbor thresholds (+2.25/3.5/6.5pp ATR/QM rule) -- those thresholds
//   serve a different legal function.

function safeStr(v) { return typeof v === 'string' ? v.trim() : ''; }
function r3(v) { return Number.isFinite(v) ? Math.round(v * 1e3) / 1e3 : 0; }

const TABLE_SOURCE = '12 CFR §1003.4(a)(12)(i) (eCFR as of 2026-12-03); FFIEC HMDA Filing Instructions Guide 2026, entry 4(a)(12) (rate spread); FFIEC Rate Spread Calculator (ffiec.gov/ratespread)';

// Strict readers for the refuse-when-absent contract. Absent means undefined, null or a blank string.
function isAbsent(v) { return v === undefined || v === null || (typeof v === 'string' && v.trim() === ''); }
function strictBool(v) {
  if (v === true || v === 'true' || v === 1 || v === '1') return true;
  if (v === false || v === 'false' || v === 0 || v === '0') return false;
  return null;
}
// A rate must be a finite, non-negative number (or a numeric string); anything else is invalid.
function strictRate(v) {
  if (typeof v === 'number') return Number.isFinite(v) && v >= 0 ? v : null;
  if (typeof v === 'string') { const n = Number(v.trim()); return Number.isFinite(n) && n >= 0 ? n : null; }
  return null;
}
// HMDA action taken: integer code 1-8 (number or numeric string).
function strictActionTaken(v) {
  const n = typeof v === 'number' ? v : (typeof v === 'string' ? Number(v.trim()) : NaN);
  return Number.isInteger(n) && n >= 1 && n <= 8 ? n : null;
}

const REQUIRED_FLAGS = ['is_assumption', 'is_purchased_covered_loan', 'is_reverse_mortgage', 'subject_to_reg_z'];
const FLAG_REASON = 'reportability cannot be decided without it (12 CFR 1003.3(c) / 1003.4(a)(12))';
const SCOPE_ASSUMPTION = 'Assumes a covered loan per 12 CFR 1003.3(c); the partial-exemption Exempt value is not modelled.';

function refusal(missing, invalid) {
  const compliance_flags = [];
  if (missing.length || invalid.length) compliance_flags.push('HMDA_RATE_SPREAD_INPUT_REFUSED');
  const parts = [];
  if (missing.length) parts.push('missing: ' + missing.join(', '));
  if (invalid.length) parts.push('invalid: ' + invalid.map((x) => x.field).join(', '));
  return {
    output_payload: {
      refused: true,
      error: missing.length ? 'missing_required_input' : 'invalid_input',
      missing,
      invalid,
      reason: 'The tool refuses; it never infers a value. ' + parts.join('; ') + '. The four flags (' + REQUIRED_FLAGS.join(', ') + ') are optional in the schema but each is required to decide reportability: ' + FLAG_REASON + '.',
      regulatory_basis: '12 CFR §1003.4(a)(12)(i); HMDA 12 USC §2801; FFIEC Rate Spread methodology',
      table_version: 'HMDA-FFIEC-RATE-SPREAD-2026-12CFR1003',
      table_source: TABLE_SOURCE,
      pii_note: 'All inputs are processed locally in your browser. No data is transmitted.',
    },
    compliance_flags,
  };
}

export function compute(pp) {
  pp = pp || {};

  const missing = [];
  const invalid = [];

  // Destructured reads (no defaults): these inputs are optional in the schema; absence is refused below, not defaulted.
  const { is_assumption: r_assumption, is_purchased_covered_loan: r_purchased, is_reverse_mortgage: r_reverse,
    subject_to_reg_z: r_reg_z, apr_pct: r_apr, apor_pct: r_apor, action_taken: r_action } = pp;
  /** @type {Record<string, any>} */
  const raw = {
    is_assumption: r_assumption,
    is_purchased_covered_loan: r_purchased,
    is_reverse_mortgage: r_reverse,
    subject_to_reg_z: r_reg_z,
    apr_pct: r_apr,
    apor_pct: r_apor,
    action_taken: r_action,
  };

  // The four reportability flags: optional in the schema, refused when absent or malformed.
  /** @type {Record<string, boolean>} */
  const flags = {};
  for (const f of REQUIRED_FLAGS) {
    if (isAbsent(raw[f])) { missing.push(f); continue; }
    const b = strictBool(raw[f]);
    if (b === null) invalid.push({ field: f, reason: 'must be true or false; ' + FLAG_REASON });
    else flags[f] = b;
  }

  // Action taken (optional, HMDA codes 1-8). Absent: an originated loan is assumed.
  let action_taken = null;
  if (!isAbsent(raw.action_taken)) {
    action_taken = strictActionTaken(raw.action_taken);
    if (action_taken === null) invalid.push({ field: 'action_taken', reason: 'must be an HMDA action taken code from 1 to 8' });
  }

  // Applicability is decided BEFORE the rates are checked: a known-NA application needs no APR or APOR.
  // Known NA = the four exclusions or action taken 3-7, decided only when all four flags and the action code are valid.
  const flagsOk = missing.length === 0 && invalid.length === 0;
  const action_applies = action_taken === null || action_taken === 1 || action_taken === 2 || action_taken === 8;
  const knownNA = flagsOk && !(action_applies && flags.subject_to_reg_z && !flags.is_assumption && !flags.is_purchased_covered_loan && !flags.is_reverse_mortgage);

  // Rates: a missing, blank, non-numeric or negative APR or APOR is refused, never read as zero.
  // When the field is known NA, absent rates are allowed; a supplied but malformed rate is still refused.
  /** @type {Record<string, number>} */
  const rates = {};
  for (const f of ['apr_pct', 'apor_pct']) {
    if (isAbsent(raw[f])) { if (!knownNA) missing.push(f); continue; }
    const n = strictRate(raw[f]);
    if (n === null) invalid.push({ field: f, reason: 'must be a finite number of zero or more' });
    else rates[f] = n;
  }
  if (rates.apr_pct === 0 && rates.apor_pct === 0) {
    invalid.push({ field: 'apr_pct,apor_pct', reason: 'both zero is not a rate pair; the spread is not computed and NA is not returned' });
  }

  if (missing.length || invalid.length) return refusal(missing, invalid);

  const hasRates = rates.apr_pct !== undefined && rates.apor_pct !== undefined;
  const apr_pct = rates.apr_pct;
  const apor_pct = rates.apor_pct;
  const lien_type = safeStr(pp.lien_type || 'first'); // 'first' | 'subordinate'
  const product_type = safeStr(pp.product_type || 'closed_end'); // 'closed_end' | 'heloc'
  const lock_date = safeStr(pp.lock_date || '');
  const { is_assumption, is_purchased_covered_loan, is_reverse_mortgage, subject_to_reg_z } = flags;

  // Signed spread: 3 decimals, but a nonzero negative spread keeps its sign (Reg C FIG allows up to 15 places).
  let rate_spread_pct;
  let spread_text;
  if (hasRates) {
    const exact = Math.round((apr_pct - apor_pct) * 1e12) / 1e12;
    rate_spread_pct = r3(exact);
    spread_text = rate_spread_pct.toFixed(3);
    if (exact < 0 && rate_spread_pct === 0) {
      rate_spread_pct = exact;
      spread_text = exact.toFixed(15).replace(/0+$/, '');
    }
  }

  const assumptions = [];
  if (action_taken === null) assumptions.push('action_taken not supplied: assumes an originated loan (HMDA action taken code 1).');
  assumptions.push(SCOPE_ASSUMPTION);

  // The rate-spread field applies to every loan subject to Regulation Z other than
  // assumptions, purchased covered loans and reverse mortgages. No threshold.
  const is_reportable = !knownNA;

  // HMDA LAR field value: the signed spread (3 decimals, more when needed to keep a negative sign), or NA
  const hmda_report_code = is_reportable ? spread_text : 'NA';

  const compliance_flags = [];
  if (is_reportable) compliance_flags.push('HMDA_RATE_SPREAD_REPORTABLE');
  if (hasRates && rate_spread_pct < 0) compliance_flags.push('NEGATIVE_RATE_SPREAD_VERIFY');
  if (hasRates && apr_pct > 36) compliance_flags.push('APR_EXCEEDS_36PCT_VERIFY');

  const output_payload = {
    ...(hasRates ? { rate_spread_pct, apr_pct, apor_pct } : {}),
    lien_type,
    product_type,
    is_assumption,
    is_purchased_covered_loan,
    is_reverse_mortgage,
    subject_to_reg_z,
    action_taken,
    is_reportable,
    hmda_report_code,
    lock_date,
    assumptions,
    apor_source_note: 'APOR must be sourced from FFIEC weekly table at ffiec.gov/ratespread for the date the rate is set and the comparable transaction term.',
    regulatory_basis: '12 CFR §1003.4(a)(12)(i); HMDA 12 USC §2801; FFIEC Rate Spread methodology',
    table_version: 'HMDA-FFIEC-RATE-SPREAD-2026-12CFR1003',
    table_source: TABLE_SOURCE,
    pii_note: 'All inputs are processed locally in your browser. No data is transmitted.',
  };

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
