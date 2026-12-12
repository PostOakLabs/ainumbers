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
//   (zero-network design). Optional booleans: is_assumption, is_purchased_covered_loan,
//   is_reverse_mortgage (each default false) and subject_to_reg_z (default true).
//
// Disambiguation: compute_hmda_rate_spread calculates the HMDA reporting rate
//   spread (APR minus APOR). This is distinct from classify_qm_apr_apor_spread which
//   tests QM safe-harbor thresholds (+2.25/3.5/6.5pp ATR/QM rule) -- those thresholds
//   serve a different legal function.

function safeNum(v, def) { const n = Number(v); return Number.isFinite(n) ? n : def; }
function safeStr(v) { return typeof v === 'string' ? v.trim() : ''; }
function r3(v) { return Number.isFinite(v) ? Math.round(v * 1e3) / 1e3 : 0; }
function safeBool(v, def) {
  if (v === true || v === 'true' || v === 1 || v === '1') return true;
  if (v === false || v === 'false' || v === 0 || v === '0') return false;
  return def;
}

const TABLE_SOURCE = '12 CFR §1003.4(a)(12)(i) (eCFR as of 2026-12-03); FFIEC HMDA Filing Instructions Guide 2026, entry 4(a)(12) (rate spread); FFIEC Rate Spread Calculator (ffiec.gov/ratespread)';

export function compute(pp) {
  pp = pp || {};

  const apr_pct = safeNum(pp.apr_pct, 0);
  const apor_pct = safeNum(pp.apor_pct, 0);
  const lien_type = safeStr(pp.lien_type || 'first'); // 'first' | 'subordinate'
  const product_type = safeStr(pp.product_type || 'closed_end'); // 'closed_end' | 'heloc'
  const lock_date = safeStr(pp.lock_date || '');
  const is_assumption = safeBool(pp.is_assumption, false);
  const is_purchased_covered_loan = safeBool(pp.is_purchased_covered_loan, false);
  const is_reverse_mortgage = safeBool(pp.is_reverse_mortgage, false);
  const subject_to_reg_z = safeBool(pp.subject_to_reg_z, true);

  // Guard: empty inputs return finite zero-state
  if (apr_pct === 0 && apor_pct === 0) {
    return {
      output_payload: {
        rate_spread_pct: 0,
        apr_pct: 0,
        apor_pct: 0,
        lien_type: lien_type || 'first',
        product_type: product_type || 'closed_end',
        is_assumption,
        is_purchased_covered_loan,
        is_reverse_mortgage,
        subject_to_reg_z,
        is_reportable: false,
        hmda_report_code: 'NA',
        lock_date,
        regulatory_basis: '12 CFR §1003.4(a)(12)(i); HMDA 12 USC §2801; FFIEC Rate Spread methodology',
        table_version: 'HMDA-FFIEC-RATE-SPREAD-2026-12CFR1003',
        table_source: TABLE_SOURCE,
        pii_note: 'All inputs are processed locally in your browser. No data is transmitted.',
      },
      compliance_flags: [],
    };
  }

  const rate_spread_pct = r3(apr_pct - apor_pct);

  // The rate-spread field applies to every loan subject to Regulation Z other than
  // assumptions, purchased covered loans and reverse mortgages. No threshold.
  const is_reportable = subject_to_reg_z && !is_assumption && !is_purchased_covered_loan && !is_reverse_mortgage;

  // HMDA LAR field value: the spread to 3 decimal places (negatives included), or NA
  const hmda_report_code = is_reportable ? String(rate_spread_pct.toFixed(3)) : 'NA';

  const compliance_flags = [];
  if (is_reportable) compliance_flags.push('HMDA_RATE_SPREAD_REPORTABLE');
  if (rate_spread_pct < 0) compliance_flags.push('NEGATIVE_RATE_SPREAD_VERIFY');
  if (apr_pct > 36) compliance_flags.push('APR_EXCEEDS_36PCT_VERIFY');

  const output_payload = {
    rate_spread_pct,
    apr_pct,
    apor_pct,
    lien_type,
    product_type,
    is_assumption,
    is_purchased_covered_loan,
    is_reverse_mortgage,
    subject_to_reg_z,
    is_reportable,
    hmda_report_code,
    lock_date,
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
