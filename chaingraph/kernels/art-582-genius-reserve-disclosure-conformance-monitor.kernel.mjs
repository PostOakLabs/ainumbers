// art-582 — GENIUS Act Reserve-Disclosure Conformance Monitor: pure decision kernel.
// Faithful port of compute() in
//   repo/chaingraph/art-582-genius-reserve-disclosure-conformance-monitor.html
// Pure: no DOM, no window, no network.
//
// SCOPE (narrowed 2026-08-07, updated 2026-12-11): the OCC GENIUS Act final rule now exists:
// OCC, Implementing the GENIUS Act final rule, 91 FR 67000 (FR Doc. 2026-21706), published 2026-10-23,
// effective 2027-01-18, https://www.federalregister.gov/documents/2026/10/23/2026-21706/implementing-the-guiding-and-establishing-national-innovation-for-us-stablecoins-act-for-the,
// sha256 3ac37341e003fb21c3382ab577c4172ecd076dca93dc9bd7aafe2a4fa242b147.
// Only the OCC rule is evaluated; other regulators' rules are not evaluated here. This kernel checks 1:1
// reserve coverage arithmetic and attestation presence/timeliness for every issuer. For
// issuer_regulator = 'OCC' it applies the rule's monthly-report deadline (last day of the month
// following period_end_date; date-only, the rule's noon cut-off is not evaluated) and, when
// reserve_lines are supplied, the reserve composition checks of the rule's reserve-asset section.
// With issuer_regulator absent the legacy 30-day window is kept so old inputs keep their result;
// an explicit non-OCC regulator reads INDETERMINATE for timeliness and composition.
// Re-verify this scope decision at any future build touching this file.
//
// Verdict per requirement: MET | NOT_MET | INDETERMINATE (never a monolithic PASS/FAIL —
// row EDGE-GENIUS-1's explicit contract).

import { executionHash } from './_hash.mjs';

const TOOL_ID = 'art-582-genius-reserve-disclosure-conformance-monitor';
const TOOL_VERSION = '1.0.0';

export const meta = {
  tool_id: TOOL_ID,
  tool_version: TOOL_VERSION,
  mcp_name: 'check_genius_reserve_disclosure_conformance',
  mandate_type: 'compliance_mandate',
  gpu: false,
};

// Statutory monthly cadence — GENIUS Act, Pub. L. 119-27 (S.1582), Section 4(a)(3) requires a monthly reserve-composition
// report with independent examination. Legacy path (issuer_regulator absent): a 30-day monthly-cadence
// window as the statute-derived interpretation. OCC path: the final rule's monthly-report deadline, the last day of the month
// following the period end (a calendar-month deadline, not a fixed day count, so
// statutory_attestation_window_days is null on that path and attestation_deadline_date carries the value).
const STATUTORY_ATTESTATION_WINDOW_DAYS = 30;
const OCC = 'OCC';
const ATTESTATION_REF_OCC = 'OCC GENIUS Act final rule, 12 CFR 15.11(e)(1) and (f)(1), 91 FR 67179-67180 - monthly report by the last day of the following month, independent examination by a registered public accounting firm';
const COMPOSITION_REFS = {
  eligible: '12 CFR 15.11(b), 91 FR 67179 - reserves must comprise exclusively the listed assets',
  maturity: '12 CFR 15.11(b)(3) and (b)(4), 91 FR 67179 - remaining maturity of 93 days or less; repo overnight',
  cash: '12 CFR 15.11(c)(2)(i), 91 FR 67179 - at least 5 percent in demand deposits, share accounts payable on demand, or Federal Reserve Bank balances',
  counterparty: '12 CFR 15.11(c)(2)(ii), 91 FR 67179 - exposure to one counterparty at most 40 percent, with the (B) exemptions',
};
const DEMAND_CATEGORIES = ['insured_deposits', 'uninsured_deposits', 'fed_reserve_balance'];
const TREASURY_CATEGORIES = ['treasury_bill', 'treasury_note', 'treasury_bond'];
const ELIGIBLE_CATEGORIES = ['coins_currency', 'fed_reserve_balance', 'insured_deposits', 'uninsured_deposits',
  'treasury_bill', 'treasury_note', 'treasury_bond', 'repo_money', 'reverse_repo', 'mmf_securities', 'tokenized_eligible'];
const OCC_APPROVAL_CATEGORIES = ['other_occ_approved', 'agency_security'];
const MATURITY_LIMIT_DAYS = 93;
const SCOPE_NOTE = 'NARROWED 2026-08-07, UPDATED 2026-12-11: checks 1:1 coverage arithmetic and attestation presence/timeliness; for issuer_regulator OCC it also applies the 12 CFR 15.11(f)(1) month-end deadline and, when reserve_lines are supplied, the reserve composition checks of 12 CFR 15.11(b) and (c)(2) (eligible categories, 93-day maturity, 5% demand-deposit floor, 40% per-counterparty limit), as adopted in OCC, Implementing the GENIUS Act final rule, 91 FR 67000 (FR Doc. 2026-21706), published 2026-10-23, effective 2027-01-18, https://www.federalregister.gov/documents/2026/10/23/2026-21706/implementing-the-guiding-and-establishing-national-innovation-for-us-stablecoins-act-for-the, sha256 3ac37341e003fb21c3382ab577c4172ecd076dca93dc9bd7aafe2a4fa242b147. Only the OCC rule is evaluated; issuers of other regulators (FDIC, NCUA, FinCEN, Treasury) are not evaluated here, and this note makes no claim about the status of their rules. Never treated as compliance certification.';

function parseIsoDate(s) {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(s));
  if (!m) return null;
  const y = Number(m[1]), mo = Number(m[2]), d = Number(m[3]);
  const dt = new Date(Date.UTC(y, mo - 1, d));
  if (dt.getUTCFullYear() !== y || dt.getUTCMonth() !== mo - 1 || dt.getUTCDate() !== d) return null;
  return { y, mo, d };
}
function lastDayOfFollowingMonth(p) {
  return new Date(Date.UTC(p.y, p.mo + 1, 0)).toISOString().slice(0, 10);
}
function worst(vs) {
  if (vs.includes('NOT_MET')) return 'NOT_MET';
  if (vs.includes('INDETERMINATE')) return 'INDETERMINATE';
  return 'MET';
}

// Reserve composition for an OCC issuer (the final rule's eligible-asset and concentration limits). Pure; returns four verdicts.
function composition(regulator, lines) {
  const names = ['composition_eligible_categories_15_11_b', 'composition_maturity_93d_15_11_b3_b4',
    'composition_cash_floor_5pct_15_11_c2i', 'composition_counterparty_40pct_15_11_c2ii'];
  const refs = [COMPOSITION_REFS.eligible, COMPOSITION_REFS.maturity, COMPOSITION_REFS.cash, COMPOSITION_REFS.counterparty];
  const allIndet = (why) => ({ inOverall: false, total: null, verdicts: names.map((n, i) => ({ requirement: n, verdict: 'INDETERMINATE', detail: why, ref: refs[i] })) });
  if (regulator !== null && regulator !== OCC) {
    return allIndet('issuer_regulator is ' + regulator + ', not OCC: only the OCC rule (12 CFR 15.11) is evaluated here, so reserve composition is not evaluated.');
  }
  if (regulator === null) {
    return allIndet('issuer_regulator is not supplied: reserve composition is evaluated only for issuer_regulator OCC.');
  }
  if (!Array.isArray(lines) || lines.length === 0) {
    return allIndet('reserve_lines is not supplied: reserve composition cannot be evaluated.');
  }
  const bad = lines.some(l => l === null || typeof l !== 'object' || typeof l.amount_usd !== 'number' || !Number.isFinite(l.amount_usd) || l.amount_usd < 0);
  if (bad) return allIndet('A reserve line has a missing or invalid amount_usd: reserve composition cannot be evaluated.');
  const total = lines.reduce((s, l) => s + l.amount_usd, 0);

  // 1 - eligible categories
  const elig = lines.map(l => {
    if (ELIGIBLE_CATEGORIES.includes(l.category)) {
      if (l.category === 'mmf_securities') return l.mmf_invests_solely_eligible === true ? 'MET' : (l.mmf_invests_solely_eligible === false ? 'NOT_MET' : 'INDETERMINATE');
      return 'MET';
    }
    if (OCC_APPROVAL_CATEGORIES.includes(l.category)) return l.occ_approved === true ? 'MET' : (l.occ_approved === false ? 'NOT_MET' : 'INDETERMINATE');
    return 'INDETERMINATE';
  });
  const v1 = worst(elig);
  const d1 = v1 === 'MET' ? 'All ' + lines.length + ' reserve line(s) fall in a category listed in 12 CFR 15.11(b).'
    : (v1 === 'NOT_MET' ? 'At least one reserve line is a money market fund not declared to invest solely in eligible assets, or an approval-dependent category declared not OCC-approved.'
      : 'At least one reserve line has an unknown category, an unconfirmed OCC approval under (b)(7), or an undeclared money market fund holding basis; eligibility is not determinable.');

  // 2 - maturity / overnight
  const mat = [];
  for (const l of lines) {
    if (TREASURY_CATEGORIES.includes(l.category)) {
      if (typeof l.remaining_maturity_days !== 'number' || !Number.isFinite(l.remaining_maturity_days)) mat.push('INDETERMINATE');
      else mat.push(l.remaining_maturity_days <= MATURITY_LIMIT_DAYS ? 'MET' : 'NOT_MET');
    } else if (l.category === 'repo_money' || l.category === 'reverse_repo') {
      if (l.overnight === true) mat.push('MET');
      else if (l.overnight === false) mat.push('NOT_MET');
      else mat.push('INDETERMINATE');
    }
  }
  const v2 = worst(mat);
  const d2 = mat.length === 0 ? 'No Treasury or repo lines are subject to the 93-day or overnight limits.'
    : (v2 === 'MET' ? 'Every Treasury line has a remaining maturity of ' + MATURITY_LIMIT_DAYS + ' days or less and every repo line is overnight.'
      : (v2 === 'NOT_MET' ? 'At least one Treasury line has a remaining maturity over ' + MATURITY_LIMIT_DAYS + ' days, or a repo line is not overnight.'
        : 'At least one Treasury line lacks remaining_maturity_days, or a repo line lacks the overnight flag.'));

  // 3 - 5 percent demand-deposit floor (coins and currency are not counted)
  let v3, d3;
  const demand = lines.filter(l => DEMAND_CATEGORIES.includes(l.category)).reduce((s, l) => s + l.amount_usd, 0);
  if (total <= 0) { v3 = 'INDETERMINATE'; d3 = 'Reserve lines total zero: the 5 percent floor cannot be computed.'; }
  else {
    const pct = parseFloat(((demand / total) * 100).toFixed(4));
    v3 = demand * 20 >= total ? 'MET' : 'NOT_MET';
    d3 = 'Demand deposits, share accounts and Federal Reserve balances are ' + pct.toFixed(2) + '% of reserve lines (' + demand.toFixed(2) + ' of ' + total.toFixed(2) + '); coins and currency are not counted; floor is 5%.';
  }

  // 4 - 40 percent per counterparty, after the (c)(2)(ii)(B) exemptions
  const groups = new Map();
  let unidentified = false;
  for (const l of lines) {
    const exempt = TREASURY_CATEGORIES.includes(l.category) || l.category === 'coins_currency' || l.custodian_held === true
      || ((l.category === 'repo_money' || l.category === 'reverse_repo') && l.counterparty_type === 'centrally_cleared');
    if (exempt) continue;
    if (typeof l.counterparty_id !== 'string' || l.counterparty_id === '') { unidentified = true; continue; }
    groups.set(l.counterparty_id, (groups.get(l.counterparty_id) || 0) + l.amount_usd);
  }
  let v4, d4;
  if (total <= 0) { v4 = 'INDETERMINATE'; d4 = 'Reserve lines total zero: the 40 percent limit cannot be computed.'; }
  else {
    let maxId = null, maxAmt = 0;
    for (const [id, amt] of groups) if (amt > maxAmt) { maxAmt = amt; maxId = id; }
    const maxPct = parseFloat(((maxAmt / total) * 100).toFixed(4));
    if (maxAmt * 5 > total * 2) { v4 = 'NOT_MET'; d4 = 'Counterparty ' + maxId + ' holds ' + maxPct.toFixed(2) + '% of reserve lines, over the 40% limit.'; }
    else if (unidentified) { v4 = 'INDETERMINATE'; d4 = 'A non-exempt reserve line has no counterparty_id: the 40 percent limit cannot be fully evaluated.'; }
    else { v4 = 'MET'; d4 = 'Largest non-exempt counterparty exposure is ' + maxPct.toFixed(2) + '% of reserve lines, within the 40% limit.'; }
  }
  const out = [[v1, d1], [v2, d2], [v3, d3], [v4, d4]];
  return { inOverall: true, total, verdicts: out.map(([verdict, detail], i) => ({ requirement: names[i], verdict, detail, ref: refs[i] })) };
}
const COVERAGE_REF = 'GENIUS Act, Pub. L. 119-27 (S.1582) §4(a) — 1:1 reserve coverage requirement';
const ATTESTATION_REF = 'GENIUS Act, Pub. L. 119-27 (S.1582) §4(a)(3) — monthly reserve report, independent examination by a registered public accounting firm';

function daysBetween(isoA, isoB) {
  const a = Date.parse(isoA);
  const b = Date.parse(isoB);
  if (Number.isNaN(a) || Number.isNaN(b)) return null;
  return Math.round((b - a) / 86400000);
}

/**
 * compute(pp) — pure GENIUS Act, Pub. L. 119-27 (S.1582) §4 narrowed conformance monitor.
 * pp: {
 *   report_period?:               string,        // e.g. '2027-02'
 *   period_end_date?:             string,        // ISO date, e.g. '2027-02-28'
 *   outstanding_tokens_reported?: number,
 *   token_price?:                 number,        // USD par value, default 1.00
 *   total_reserves_usd?:          number,        // pasted/summed reserve total
 *   attestation_present?:         boolean,       // monthly report was published
 *   attestation_date?:            string|null,   // ISO date the report/examination was published
 *   examiner_registered?:         boolean,       // registered public accounting firm named
 *   examiner_name?:               string|null,
 *   onchain_supply_check?:        number|null,   // DECLARED input, informational only — not a verdict
 * }
 */
export function compute(pp) {
  const reportPeriod   = pp.report_period ?? '';
  const periodEndDate  = pp.period_end_date ?? null;
  const tokens         = Number(pp.outstanding_tokens_reported ?? 0);
  const price          = Number(pp.token_price ?? 1);
  const totalReserves  = Number(pp.total_reserves_usd ?? 0);
  const attestationPresent    = pp.attestation_present === true;
  const attestationDate       = pp.attestation_date ?? null;
  const examinerRegistered    = pp.examiner_registered === true;
  const examinerName          = pp.examiner_name ?? null;
  const onchainSupply         = pp.onchain_supply_check ?? null;
  const issuerRegulator       = (typeof pp.issuer_regulator === 'string' && pp.issuer_regulator !== '') ? pp.issuer_regulator : null;
  const reserveLines          = pp.reserve_lines ?? null;

  const totalLiabilities = tokens * price;

  // Requirement 1 — 1:1 coverage arithmetic.
  let coverageVerdict, coverageDetail, coverageRatioPct = null, shortfallUsd = null;
  if (tokens <= 0) {
    coverageVerdict = 'INDETERMINATE';
    coverageDetail = 'outstanding_tokens_reported is missing or non-positive — coverage ratio cannot be computed.';
  } else {
    const coverageRatio = totalReserves / totalLiabilities;
    coverageRatioPct = parseFloat((coverageRatio * 100).toFixed(4));
    shortfallUsd = parseFloat(Math.max(0, totalLiabilities - totalReserves).toFixed(2));
    if (coverageRatio >= 1) {
      coverageVerdict = 'MET';
      coverageDetail = `Reserves (${totalReserves.toFixed(2)}) cover ${coverageRatioPct.toFixed(2)}% of outstanding liabilities (${totalLiabilities.toFixed(2)}).`;
    } else {
      coverageVerdict = 'NOT_MET';
      coverageDetail = `Reserves (${totalReserves.toFixed(2)}) cover only ${coverageRatioPct.toFixed(2)}% of outstanding liabilities (${totalLiabilities.toFixed(2)}). Shortfall: ${shortfallUsd.toFixed(2)}.`;
    }
  }

  // Requirement 2 — attestation presence/timeliness.
  let attestationVerdict, attestationDetail, daysAfterPeriodEnd = null;
  let attestationDeadlineDate = null, attestationDeadlineSpanDays = null;
  if (!attestationPresent) {
    attestationVerdict = 'NOT_MET';
    attestationDetail = 'No monthly reserve report/attestation has been published for this period.';
  } else if (!periodEndDate || !attestationDate) {
    attestationVerdict = 'INDETERMINATE';
    attestationDetail = 'Attestation is marked present but period_end_date or attestation_date is missing — timeliness cannot be evaluated.';
  } else {
    daysAfterPeriodEnd = daysBetween(periodEndDate, attestationDate);
    if (daysAfterPeriodEnd === null) {
      attestationVerdict = 'INDETERMINATE';
      attestationDetail = 'period_end_date or attestation_date could not be parsed as a date.';
    } else if (daysAfterPeriodEnd < 0) {
      attestationVerdict = 'INDETERMINATE';
      attestationDetail = `attestation_date (${attestationDate}) is before period_end_date (${periodEndDate}) — check input data.`;
    } else if (!examinerRegistered) {
      attestationVerdict = 'NOT_MET';
      attestationDetail = `Attestation published ${daysAfterPeriodEnd} day(s) after period end, but no registered public accounting firm is named as examiner.`;
    } else if (issuerRegulator !== null && issuerRegulator !== OCC) {
      attestationVerdict = 'INDETERMINATE';
      attestationDetail = `issuer_regulator is ${issuerRegulator}, not OCC: only the OCC rule is evaluated here, so the filing deadline is not evaluated.`;
    } else if (issuerRegulator === OCC) {
      const pe = parseIsoDate(periodEndDate);
      if (pe === null) {
        attestationVerdict = 'INDETERMINATE';
        attestationDetail = 'period_end_date is not a valid YYYY-MM-DD date: the OCC month-end deadline cannot be computed.';
      } else {
        attestationDeadlineDate = lastDayOfFollowingMonth(pe);
        attestationDeadlineSpanDays = daysBetween(periodEndDate, attestationDeadlineDate);
        const daysToDeadline = daysBetween(attestationDate, attestationDeadlineDate);
        if (daysToDeadline !== null && daysToDeadline >= 0) {
          attestationVerdict = 'MET';
          attestationDetail = `Attestation published ${daysAfterPeriodEnd} day(s) after period end by registered examiner${examinerName ? ' (' + examinerName + ')' : ''}, on or before the OCC deadline of ${attestationDeadlineDate} (last day of the month following period end, date-only: the rule's noon cut-off is not evaluated).`;
        } else {
          attestationVerdict = 'NOT_MET';
          attestationDetail = `Attestation published ${daysAfterPeriodEnd} day(s) after period end, after the OCC deadline of ${attestationDeadlineDate} (last day of the month following period end, date-only: the rule's noon cut-off is not evaluated).`;
        }
      }
    } else if (daysAfterPeriodEnd > STATUTORY_ATTESTATION_WINDOW_DAYS) {
      attestationVerdict = 'NOT_MET';
      attestationDetail = `Attestation published ${daysAfterPeriodEnd} day(s) after period end, exceeding the ${STATUTORY_ATTESTATION_WINDOW_DAYS}-day statute-derived monthly window.`;
    } else {
      attestationVerdict = 'MET';
      attestationDetail = `Attestation published ${daysAfterPeriodEnd} day(s) after period end by registered examiner${examinerName ? ' (' + examinerName + ')' : ''}, within the ${STATUTORY_ATTESTATION_WINDOW_DAYS}-day statute-derived monthly window.`;
    }
  }

  const comp = composition(issuerRegulator, reserveLines);
  const requirement_verdicts = [
    { requirement: 'coverage_arithmetic_1to1', verdict: coverageVerdict, detail: coverageDetail, ref: COVERAGE_REF },
    { requirement: 'attestation_presence_timeliness', verdict: attestationVerdict, detail: attestationDetail, ref: issuerRegulator === OCC ? ATTESTATION_REF_OCC : ATTESTATION_REF },
    ...comp.verdicts,
  ];

  // Composition counts toward overall only for an OCC issuer that supplied reserve_lines.
  const verdicts = [coverageVerdict, attestationVerdict, ...(comp.inOverall ? comp.verdicts.map(r => r.verdict) : [])];
  let overall_determination;
  if (verdicts.includes('NOT_MET')) overall_determination = 'NOT_MET';
  else if (verdicts.includes('INDETERMINATE')) overall_determination = 'INDETERMINATE';
  else overall_determination = 'MET';

  // On-chain supply cross-check — DECLARED input, informational only. No verdict.
  const onchain_supply_check = {
    provided: onchainSupply !== null,
    onchain_supply: onchainSupply,
    reported_outstanding_tokens: tokens,
    match: onchainSupply === null ? null : Math.abs(onchainSupply - tokens) < 0.01,
    delta: onchainSupply === null ? null : parseFloat((onchainSupply - tokens).toFixed(2)),
    note: 'User-pasted on-chain supply figure compared numerically against the reported outstanding-tokens field. Informational only, does not feed a requirement verdict. Never performs a network fetch, zero-fetch and zero-PII.',
  };

  const compliance_flags = [];
  if (overall_determination === 'NOT_MET') compliance_flags.push('GENIUS_CONFORMANCE_NOT_MET');
  if (overall_determination === 'INDETERMINATE') compliance_flags.push('GENIUS_CONFORMANCE_INDETERMINATE');
  if (coverageVerdict === 'NOT_MET') compliance_flags.push('RESERVE_DEFICIENCY');
  if (attestationVerdict === 'NOT_MET' && !attestationPresent) compliance_flags.push('ATTESTATION_MISSING');
  if (attestationVerdict === 'NOT_MET' && attestationPresent) compliance_flags.push('ATTESTATION_LATE_OR_UNEXAMINED');
  if (comp.inOverall && comp.verdicts.some(r => r.verdict === 'NOT_MET')) compliance_flags.push('RESERVE_COMPOSITION_NOT_MET');
  if (onchain_supply_check.provided && onchain_supply_check.match === false) compliance_flags.push('ONCHAIN_SUPPLY_MISMATCH');
  if (overall_determination === 'MET') compliance_flags.push('GENIUS_CONFORMANCE_CLEAN');

  const output_payload = {
    overall_determination,
    requirement_verdicts,
    report_period: reportPeriod,
    period_end_date: periodEndDate,
    coverage_ratio_pct: coverageRatioPct,
    total_reserves_usd: totalReserves,
    total_liabilities_usd: totalLiabilities,
    reserve_shortfall_usd: shortfallUsd,
    attestation_present: attestationPresent,
    attestation_date: attestationDate,
    examiner_registered: examinerRegistered,
    examiner_name: examinerName,
    days_after_period_end: daysAfterPeriodEnd,
    statutory_attestation_window_days: issuerRegulator === null ? STATUTORY_ATTESTATION_WINDOW_DAYS : null,
    issuer_regulator: issuerRegulator,
    attestation_deadline_date: attestationDeadlineDate,
    attestation_deadline_span_days: attestationDeadlineSpanDays,
    composition_in_overall: comp.inOverall,
    reserve_lines_total_usd: comp.total,
    onchain_supply_check,
    scope_note: SCOPE_NOTE,
  };

  return { output_payload, compliance_flags };
}

export async function buildArtifact(pp, { now, parent_hashes = [], parent_tool_ids = [], chain_depth = 0 } = {}) {
  const { output_payload, compliance_flags } = compute(pp);
  const hash = await executionHash(pp, output_payload);
  return {
    '@context':         'https://ainumbers.co/chaingraph/context/v0.3/context.jsonld',
    chaingraph_version: '0.4.0',
    mandate_type:       meta.mandate_type,
    tool_id:             TOOL_ID,
    tool_version:        TOOL_VERSION,
    generated_at:        now ?? null,
    execution_hash:      hash,
    chain:               { parent_hashes, parent_tool_ids, chain_depth },
    policy_parameters:   pp,
    output_payload,
    compliance_flags,
    compute_mode:        'server',
    audit_signature:     { payloadType: 'application/vnd.openchain.graph+json;version=0.4', payload: '', signatures: [] },
  };
}
