import { executionHash } from './_hash.mjs';

const TOOL_ID = 'art-350-fedwire-address-sweep';
const TOOL_VERSION = '1.0.1';

export const meta = {
  tool_id: TOOL_ID, tool_version: TOOL_VERSION,
  mcp_name: 'sweep_fedwire_addresses',
  mandate_type: 'compliance_mandate', gpu: false,
};

// Payment-file pre-migration sweep for the Fedwire/CHIPS structured-address rule state
// (FRFS 27 August 2026 reschedule; November 2027 Release FAQ, updated 2026-11-17, Q1:
// "The release will now occur on Nov. 22, 2027."). Batches a payment file's address records through the same per-message lint
// as art-349 (lint_fedwire_structured_address) and rolls the results into a
// rejection-risk report: violation-code frequency, worst offenders, and an aggregate
// risk score, plus a remediation-worksheet receipt (file digest + per-record findings
// digest + risk score).
//
// NOTE ON DUPLICATION: this kernel inlines a copy of art-349's lint rules rather than
// importing art-349's compute() -- the §24 VM↔worker parity harness (chaingraph/vm/
// kernel-vm.mjs) strips ALL `import` lines from a kernel source and re-supplies only
// `executionHash` as a global; a cross-kernel import silently resolves to `undefined`
// inside the VM. Kernels must be single-file, importing only from `_hash.mjs`. Keep the
// rule logic below in sync with art-349-fedwire-structured-address-linter.kernel.mjs
// if the structured-address rule state changes.
// FEDWIRE-ADDR-BUILD-SPEC.md §FA-3.

const FEDWIRE_ADDRESS_RULE_STATUS = "Fedwire's 22 November 2027 release adds hybrid postal addresses for the newly covered parties and agents. Fully structured addresses remain supported. The release does not remove the fully unstructured format where permitted; FRFS has not announced a retirement date.";
const CHIPS_NOTE = 'CHIPS introduced hybrid postal addresses in its 2025 message usage guidelines for applicable parties and agents. The revised industry cycle retains fully unstructured addresses temporarily where permitted. Do not use Fedwire\'s 22 November 2027 release date as a CHIPS postal-address deadline. Check the applicable CHIPS message usage guideline.';
const FEDWIRE_HYBRID_RELEASE_DATE = '2027-11-22'; // FRFS November 2027 Release FAQ Q1: "The release will now occur on Nov. 22, 2027." Hybrid-availability gate only.
const TABLE_VERSION_FEDWIRE = 'FEDWIRE-FRFS-NOV2027-SCOPE-V1';
const TABLE_VERSION_CHIPS = 'CHIPS-MUG-2025';
const TABLE_SOURCE = 'Federal Reserve Financial Services November 2027 Release FAQ (updated 2026-11-17), Q1 and Q8; Fedwire Funds Service ISO 20022 November 2027 Release Scope and Impact Assessment, 6 November 2026, pages 6 and 8-9; The Clearing House October 2026 CHIPS Public Disclosure, section II; applicable network message usage guidelines';
const DAYS_IN_MONTH = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];

// Real Gregorian calendar date check for a YYYY-MM-DD string (2027-11-31 is not a date).
// Mirror of art-349 (single-file kernel; no cross-kernel import).
function isRealIsoDate(s) {
  const m = /^([0-9]{4})-([0-9]{2})-([0-9]{2})$/.exec(s);
  if (!m) return false;
  const y = Number(m[1]), mo = Number(m[2]), d = Number(m[3]);
  if (mo < 1 || mo > 12 || d < 1) return false;
  const leap = (y % 4 === 0 && y % 100 !== 0) || y % 400 === 0;
  const dim = (mo === 2 && leap) ? 29 : DAYS_IN_MONTH[mo - 1];
  return d <= dim;
}
const WORST_OFFENDERS_CAP = 50;
const NETWORKS = ['fedwire', 'chips'];

function safeStr(v) { return typeof v === 'string' ? v.trim() : ''; }
function safeArr(v) { return Array.isArray(v) ? v : (v && typeof v === 'string' ? [v] : []); }

// Verbatim copy of art-349's per-record lint (see NOTE ON DUPLICATION above).
function lintFedwireRecord(pp) {
  pp = pp || {};
  const network  = NETWORKS.includes(safeStr(pp.network).toLowerCase()) ? safeStr(pp.network).toLowerCase() : 'fedwire';
  const asOfDate = safeStr(pp.as_of_date);
  const strtNm   = safeStr(pp.street_name);
  const bldgNb   = safeStr(pp.building_number);
  const pstCd    = safeStr(pp.post_code);
  const twnNm    = safeStr(pp.town_name);
  const ctry     = safeStr(pp.country).toUpperCase();
  const ctrySubD = safeStr(pp.country_subdivision);
  const adrLines = safeArr(pp.address_lines);

  const hasStrtNm   = strtNm.length > 0;
  const hasBldgNb   = bldgNb.length > 0;
  const hasPstCd    = pstCd.length > 0;
  const hasTwnNm    = twnNm.length > 0;
  const hasCtry     = ctry.length === 2 && /^[A-Z]{2}$/.test(ctry);
  const hasCtrySubD = ctrySubD.length > 0;
  const hasAdrLine  = adrLines.length > 0;

  const violations = [];
  const structured_field_count = (hasStrtNm ? 1 : 0) + (hasBldgNb ? 1 : 0) + (hasPstCd ? 1 : 0) + (hasCtrySubD ? 1 : 0);
  // Caller-supplied as-of hybrid-availability gate (pure function of inputs, never wall-clock),
  // mirroring art-349: 2027-11-22 is the Fedwire release that ADDS hybrid, never an
  // unstructured-rejection date. A real Gregorian date is required; an absent or invalid one
  // establishes neither side, and CHIPS hybrid is never date-gated.
  const date_known = isRealIsoDate(asOfDate);
  const release_reached = date_known && asOfDate >= FEDWIRE_HYBRID_RELEASE_DATE;
  const hybrid_date_gated = network === 'fedwire';
  const hybrid_supported = !hybrid_date_gated || release_reached;
  const hasCtryText = ctry.length > 0;

  let structure_type;
  if (!hasAdrLine && hasTwnNm && hasCtry) {
    structure_type = 'FULLY_STRUCTURED';
  } else if (hasAdrLine && hasTwnNm && hasCtry && adrLines.length <= 2) {
    structure_type = 'HYBRID';
  } else if (hasAdrLine && structured_field_count === 0 && !hasTwnNm && !hasCtryText) {
    structure_type = 'UNSTRUCTURED';
  } else if (!hasAdrLine && !hasCtry && structured_field_count === 0 && !hasTwnNm) {
    structure_type = 'EMPTY';
  } else {
    structure_type = 'MIXED_INVALID';
  }

  if (structure_type === 'UNSTRUCTURED') {
    violations.push({ code: 'UNSTRUCTURED_ADDRESS', severity: 'WARN' });
  }
  if (structure_type === 'MIXED_INVALID') {
    violations.push({ code: 'INVALID_MIX', severity: 'ERROR' });
  }
  if (structure_type === 'EMPTY') {
    violations.push({ code: 'EMPTY_ADDRESS', severity: 'ERROR' });
  }
  if (structure_type === 'HYBRID') {
    // Hybrid is warned only on a CONFIRMED pre-release Fedwire date (mirror of art-349).
    if (hybrid_date_gated && date_known && !release_reached) violations.push({ code: 'HYBRID_NOT_YET_SUPPORTED', severity: 'WARN' });
    if (!hasTwnNm) violations.push({ code: 'MISSING_TOWN_NAME', severity: 'ERROR' });
    if (adrLines.length > 2) violations.push({ code: 'EXCESS_ADR_LINES', severity: 'ERROR' });
    adrLines.forEach(function(line, i) {
      const l = safeStr(line);
      if (l.length > 70) violations.push({ code: 'ADR_LINE_TOO_LONG', severity: 'ERROR', field: 'AdrLine[' + i + ']' });
    });
  }
  if (hasAdrLine && (hasStrtNm || hasBldgNb || hasTwnNm || hasPstCd)) {
    const structuredValues = [strtNm, bldgNb, twnNm, pstCd].filter(function(v) { return v.length >= 3; });
    adrLines.forEach(function(line, i) {
      const lLower = safeStr(line).toLowerCase();
      structuredValues.forEach(function(sv) {
        if (lLower.includes(sv.toLowerCase())) violations.push({ code: 'SILENT_FAIL_DUPLICATION', severity: 'ERROR', field: 'AdrLine[' + i + ']' });
      });
    });
  }
  if (ctry.length > 0 && !/^[A-Z]{2}$/.test(ctry)) {
    violations.push({ code: 'INVALID_COUNTRY', severity: 'ERROR' });
  }

  const error_count = violations.filter(function(v) { return v.severity === 'ERROR'; }).length;
  // Mirror of art-349's formula: fully structured is compliant on every date; hybrid counts
  // only where supported (Fedwire: a real date on/after the release; CHIPS: always). A Fedwire
  // hybrid record with an absent or invalid date is not confirmed compliant, so it stays false
  // with no pre-release warning (the sweep has no null verdict; art-349 reports it INDETERMINATE).
  const compliant = error_count === 0 && (structure_type === 'FULLY_STRUCTURED' || (structure_type === 'HYBRID' && hybrid_supported));
  return { network, structure_type, compliant, error_count, violations };
}

// Strict CSV parser (ISO20022-WB-1 not landed -- see spec note). Deterministic,
// no locale-dependent parsing. Header: network,street_name,building_number,
// post_code,town_name,country,country_subdivision,address_lines (address_lines
// is pipe-separated for multiple AdrLine entries within one CSV cell).
const CSV_HEADER = ['network', 'street_name', 'building_number', 'post_code', 'town_name', 'country', 'country_subdivision', 'address_lines'];

function parseCsvLine(line) {
  const out = [];
  let cur = '';
  let inQ = false;
  for (let i = 0; i < line.length; i++) {
    const c = line[i];
    if (c === '"') { inQ = !inQ; continue; }
    if (c === ',' && !inQ) { out.push(cur); cur = ''; continue; }
    cur += c;
  }
  out.push(cur);
  return out.map((s) => s.replace(/\r$/, ''));
}

export function parseCsv(fileContent) {
  const lines = safeStr(fileContent).split('\n').filter((l) => l.trim().length > 0);
  if (lines.length === 0) return { records: [], parse_errors: [] };
  const header = parseCsvLine(lines[0]).map((h) => safeStr(h).toLowerCase());
  const hasHeader = CSV_HEADER.some((h) => header.includes(h));
  const startIdx = hasHeader ? 1 : 0;
  const cols = hasHeader ? header : CSV_HEADER;
  const records = [];
  const parse_errors = [];
  for (let i = startIdx; i < lines.length; i++) {
    const parts = parseCsvLine(lines[i]);
    if (parts.length === 1 && parts[0].trim() === '') continue;
    const rec = {};
    cols.forEach((col, idx) => {
      const val = safeStr(parts[idx]);
      if (!val) return;
      if (col === 'address_lines') rec.address_lines = val.split('|').map(safeStr).filter(Boolean);
      else if (CSV_HEADER.includes(col)) rec[col] = val;
    });
    if (Object.keys(rec).length === 0) {
      parse_errors.push({ row: i + 1, message: 'No recognised fields on this row.' });
      continue;
    }
    records.push(rec);
  }
  return { records, parse_errors };
}

export function compute(pp) {
  pp = pp || {};
  const fileContent = typeof pp.file_content === 'string' ? pp.file_content : '';
  const inlineRecords = Array.isArray(pp.records) ? pp.records : null;
  const asOfDate = safeStr(pp.as_of_date);

  let records, parse_errors;
  if (inlineRecords) {
    records = inlineRecords;
    parse_errors = [];
  } else {
    const parsed = parseCsv(fileContent);
    records = parsed.records;
    parse_errors = parsed.parse_errors;
  }

  const total = records.length;
  const by_rule = {};
  const per_record = [];
  let compliant_count = 0;

  for (let i = 0; i < total; i++) {
    const record = (asOfDate !== '' && !(records[i] && typeof records[i] === 'object' && 'as_of_date' in records[i]))
      ? Object.assign({}, records[i], { as_of_date: asOfDate })
      : records[i];
    const r = lintFedwireRecord(record);
    if (r.compliant) compliant_count++;
    r.violations.forEach((v) => {
      by_rule[v.code] = (by_rule[v.code] || 0) + 1;
    });
    per_record.push({
      index: i,
      network: r.network,
      structure_type: r.structure_type,
      compliant: r.compliant,
      error_count: r.error_count,
      violation_codes: r.violations.map((v) => v.code),
    });
  }

  const worst_offenders = per_record
    .filter((r) => !r.compliant)
    .slice()
    .sort((a, b) => (b.error_count - a.error_count) || (a.index - b.index))
    .slice(0, WORST_OFFENDERS_CAP);

  const by_rule_sorted = Object.keys(by_rule).sort().reduce((o, k) => (o[k] = by_rule[k], o), {});

  const compliant_pct = total > 0 ? +((compliant_count / total) * 100).toFixed(2) : 100;
  // risk_score: 0 (no risk) to 100 (max risk) -- inverse of compliant_pct, weighted by parse errors.
  const risk_score = total > 0
    ? Math.min(100, +((100 - compliant_pct) + Math.min(10, parse_errors.length)).toFixed(2))
    : (parse_errors.length > 0 ? 100 : 0);

  const rejection_risk_report = {
    total_records: total,
    compliant_count,
    non_compliant_count: total - compliant_count,
    compliant_pct,
    by_rule: by_rule_sorted,
    worst_offenders,
    worst_offenders_truncated: per_record.filter((r) => !r.compliant).length > WORST_OFFENDERS_CAP,
    parse_errors,
  };

  // A sweep whose records all name CHIPS carries the CHIPS note; any other mix carries Fedwire's.
  const all_chips = per_record.length > 0 && per_record.every((r) => r.network === 'chips');

  const output_payload = {
    fedwire_chips_deadline: FEDWIRE_HYBRID_RELEASE_DATE,
    fedwire_chips_deadline_status: all_chips ? CHIPS_NOTE : FEDWIRE_ADDRESS_RULE_STATUS,
    rejection_risk_report,
    risk_score,
    disambiguation: 'sweep_fedwire_addresses batch-sweeps a payment file (CSV or pre-parsed records) through the same rules as lint_fedwire_structured_address (art-349), per record, and rolls the results into an address-format screening report with a heuristic score, not a prediction of payment rejection. The legacy field fedwire_chips_deadline carries the 22 November 2027 Fedwire release date, the date hybrid addresses become available for the newly covered Fedwire parties and agents; it is not an unstructured-address retirement date and not a CHIPS date. For a single-message lint use lint_fedwire_structured_address (art-349) directly.',
    pii_note: 'All fields operate on STRUCTURAL address components only. No real party PII enters this kernel -- use synthetic or anonymised payment-file data.',
    table_version: all_chips ? TABLE_VERSION_CHIPS : TABLE_VERSION_FEDWIRE,
    table_source: TABLE_SOURCE,
    regulatory_basis: 'Federal Reserve Financial Services November 2027 Release FAQ (updated 2026-11-17; release on 22 November 2027) and Fedwire Funds Service ISO 20022 November 2027 Release Scope and Impact Assessment (6 November 2026): the release adds hybrid addresses and does not remove the fully unstructured format; The Clearing House October 2026 CHIPS Public Disclosure, section II, and the applicable CHIPS message usage guidelines for CHIPS',
  };

  const compliance_flags = [];
  if (risk_score === 0) compliance_flags.push('FEDWIRE_SWEEP_ALL_COMPLIANT');
  else if (risk_score < 20) compliance_flags.push('FEDWIRE_SWEEP_LOW_RISK');
  else if (risk_score < 60) compliance_flags.push('FEDWIRE_SWEEP_MODERATE_RISK');
  else compliance_flags.push('FEDWIRE_SWEEP_HIGH_RISK');
  if (parse_errors.length > 0) compliance_flags.push('FEDWIRE_SWEEP_PARSE_ERRORS_PRESENT');

  return { output_payload, compliance_flags, records, per_record };
}

// Remediation-worksheet receipt: file digest + per-record findings digest + risk score,
// alongside the standard OCG artifact envelope. Both auxiliary digests reuse the vetted
// executionHash canonicalizer (rather than a hand-rolled one) by pairing the value with a
// fixed marker instead of a real output_payload -- avoids importing cgCanon separately,
// which (like any non-_hash.mjs import) the §24 VM harness would strip to `undefined`.
async function auxDigest(value) {
  return executionHash(value, { digest_marker: TOOL_ID });
}

// ── never-throw guard (D6): mirrors the _hash.mjs limits so an unhashable input is
// refused with a null hash and a named reason, never thrown out of buildArtifact.
const HASH_MAX_DEPTH = 512;
const HASH_MAX_ELEMENTS = 1000000;

function findHashRefusal(v, path, depth, budget) {
  if (depth > budget.maxDepth) return { reason: 'REFUSED_INPUT_HASH_LIMIT', detail: path + ': too_deep' };
  if (++budget.n > budget.maxElements) return { reason: 'REFUSED_INPUT_HASH_LIMIT', detail: path + ': too_many_values' };
  if (typeof v === 'number') {
    if (!Number.isFinite(v)) return { reason: 'REFUSED_INPUT_UNSAFE_NUMBER', detail: path + ': non_finite' };
    if (Number.isInteger(v) && !Number.isSafeInteger(v)) return { reason: 'REFUSED_INPUT_UNSAFE_NUMBER', detail: path + ': unsafe_integer' };
    return null;
  }
  if (typeof v === 'bigint') return { reason: 'REFUSED_INPUT_UNSAFE_NUMBER', detail: path + ': bigint' };
  if (Array.isArray(v)) {
    for (let i = 0; i < v.length; i++) {
      const r = findHashRefusal(v[i], path + '[' + i + ']', depth + 1, budget);
      if (r !== null) return r;
    }
    return null;
  }
  if (v !== null && typeof v === 'object') {
    const ks = Object.keys(v).sort();
    for (let i = 0; i < ks.length; i++) {
      const r = findHashRefusal(v[ks[i]], path + '.' + ks[i], depth + 1, budget);
      if (r !== null) return r;
    }
  }
  return null;
}

export async function buildArtifact(pp, { now, parent_hashes = [], parent_tool_ids = [], chain_depth = 0 } = {}) {
  const { output_payload, compliance_flags, records, per_record } = compute(pp);
  const auxFileInput = typeof (pp && pp.file_content) === 'string' ? pp.file_content : records;
  // Guard every hash input (the two aux digests AND the final executionHash(pp) preimage)
  // before calling the canonicalizer, so a BigInt or other unhashable value is refused
  // with a null hash and a named reason instead of throwing out of buildArtifact (D6).
  let refusal = null;
  for (const [label, value] of [
    ['artifact', { policy_parameters: pp, output_payload }],
    ['file_digest', auxFileInput],
    ['per_record_findings_digest', per_record],
  ]) {
    refusal = findHashRefusal(value, label, 1, { maxDepth: HASH_MAX_DEPTH, maxElements: HASH_MAX_ELEMENTS, n: 0 });
    if (refusal !== null) break;
  }
  let file_digest = null, per_record_findings_digest = null, refusedAux = null;
  if (refusal === null) {
    file_digest = await auxDigest(auxFileInput);
    per_record_findings_digest = await auxDigest(per_record);
    // A null aux digest means the shared canonicalizer refused the value. Never write the literal
    // 'sha256:null': refuse the whole artifact (null execution_hash + hash_refusal) instead.
    refusedAux = file_digest === null || file_digest === undefined ? 'file_digest'
      : per_record_findings_digest === null || per_record_findings_digest === undefined ? 'per_record_findings_digest' : null;
    if (refusedAux === null) {
      output_payload.file_digest = 'sha256:' + file_digest;
      output_payload.per_record_findings_digest = 'sha256:' + per_record_findings_digest;
    }
  } else {
    refusedAux = refusal.detail;
  }

  const hash = refusedAux === null ? await executionHash(pp, output_payload) : null;
  const artifact = {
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
  if (refusedAux !== null) artifact.hash_refusal = refusal !== null ? refusal : { reason: 'REFUSED_INPUT_UNSAFE_NUMBER', detail: refusedAux };
  return artifact;
}
