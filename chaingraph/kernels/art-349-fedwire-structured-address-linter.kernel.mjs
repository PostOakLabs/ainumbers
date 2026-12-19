import { executionHash } from './_hash.mjs';

const TOOL_ID = 'art-349-fedwire-structured-address-linter';
const TOOL_VERSION = '1.0.1';

export const meta = {
  tool_id: TOOL_ID, tool_version: TOOL_VERSION,
  mcp_name: 'lint_fedwire_structured_address',
  mandate_type: 'compliance_mandate', gpu: false,
};

// Fedwire/CHIPS ISO 20022 structured-address lint (per-message rule check), status-bearing form.
// FRFS announced on 27 August 2026 that the Fedwire November 2026 release moves to the
// November 2027 release; its November 2027 Release FAQ (page updated 2026-11-17), Q1, states:
// "The release will now occur on Nov. 22, 2027." That release ADDS hybrid postal addresses for
// the newly covered Fedwire parties and agents; it does NOT remove the fully unstructured
// format (FRFS scope and impact assessment, 6 November 2026: "The unstructured postal address
// option will NOT be removed as part of the November 2027 release"; no retirement date set).
//   - Fully structured: Town Name + Country, no AdrLine; street, building, post code and
//     subdivision are optional and never forced.
//   - Hybrid: Town Name + Country + up to 2 AdrLine each <=70 chars, no duplication of
//     structured text. Fedwire only: HYBRID_NOT_YET_SUPPORTED (WARN) before 2027-11-22, none on
//     or after. The gate needs a REAL Gregorian as_of_date; an absent or invalid date cannot
//     confirm either side, so it takes the existing INDETERMINATE path (as_of_date listed in
//     missing_required_fields, compliant null, INPUT_MISSING_INDETERMINATE).
//   - Unstructured: AdrLine only, no structured field and no Country; UNSTRUCTURED_ADDRESS is a
//     WARN on every date, never an error. Country + AdrLine is NOT unstructured.
// CHIPS has its own message usage guidelines (hybrid introduced 2025); the Fedwire release date
// is never applied to CHIPS.
// table_version: "FEDWIRE-FRFS-NOV2027-SCOPE-V1" (fedwire) / "CHIPS-MUG-2025" (chips)
// Source: Federal Reserve Financial Services "November 2027 Release Frequently Asked
//         Questions" (Q1 date, Q8 hybrid; dateModified 2026-11-17), the Fedwire Funds Service
//         November 2027 Release Scope and Impact Assessment (6 November 2026, pp. 6 and 8-9)
//         and the announcement of 27 August 2026 (release rescheduled); The Clearing House
//         CHIPS public disclosure (October 2026, section II) for CHIPS.
// FA-2 is folded into this kernel as the `network` param instead of a separate WU.
// Disambiguates from: lint_cbpr_structured_address (art-241), the SWIFT CBPR+ equivalent for
// pacs.008 cross-border messages -- this kernel covers the US domestic Fedwire/CHIPS rules.
// Fail-closed (missing-input cure): the nine manifest-required fields must be present and
// non-blank. A required field that is absent, null, an empty string or whitespace-only yields
// output_payload.verdict 'INDETERMINATE', compliant null and missing_required_fields, with the
// INPUT_MISSING_INDETERMINATE compliance flag. That refusal applies only when no ERROR was
// found, so an already-rejected address keeps its existing non-positive verdict; a reduced
// field set is never reported as fully-structured/compliant.
// buildArtifact never throws: an unhashable input (non-finite number, unsafe integer, depth or
// size past the hash limits) returns a refusal artifact with execution_hash null and
// hash_refusal. The shared _hash.mjs is never edited and execution_hash uses executionHash()
// from that module only.

const MAX_ADR_LINE_LEN = 70;
const MAX_ADR_LINES = 2;
const TABLE_VERSION_FEDWIRE = 'FEDWIRE-FRFS-NOV2027-SCOPE-V1';
const TABLE_VERSION_CHIPS = 'CHIPS-MUG-2025';
const TABLE_SOURCE = 'Federal Reserve Financial Services November 2027 Release FAQ (updated 2026-11-17), Q1 and Q8; Fedwire Funds Service ISO 20022 November 2027 Release Scope and Impact Assessment, 6 November 2026, pages 6 and 8-9; The Clearing House October 2026 CHIPS Public Disclosure, section II; applicable network message usage guidelines';
const FEDWIRE_ADDRESS_RULE_STATUS = "Fedwire's 22 November 2027 release adds hybrid postal addresses for the newly covered parties and agents. Fully structured addresses remain supported. The release does not remove the fully unstructured format where permitted; FRFS has not announced a retirement date.";
const CHIPS_NOTE = 'CHIPS introduced hybrid postal addresses in its 2025 message usage guidelines for applicable parties and agents. The revised industry cycle retains fully unstructured addresses temporarily where permitted. Do not use Fedwire\'s 22 November 2027 release date as a CHIPS postal-address deadline. Check the applicable CHIPS message usage guideline.';
const FEDWIRE_HYBRID_RELEASE_DATE = '2027-11-22'; // FRFS November 2027 Release FAQ Q1: "The release will now occur on Nov. 22, 2027." Hybrid-availability gate only.
const DAYS_IN_MONTH = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];

// Real Gregorian calendar date check for a YYYY-MM-DD string (2027-11-31 is not a date).
function isRealIsoDate(s) {
  const m = /^([0-9]{4})-([0-9]{2})-([0-9]{2})$/.exec(s);
  if (!m) return false;
  const y = Number(m[1]), mo = Number(m[2]), d = Number(m[3]);
  if (mo < 1 || mo > 12 || d < 1) return false;
  const leap = (y % 4 === 0 && y % 100 !== 0) || y % 400 === 0;
  const dim = (mo === 2 && leap) ? 29 : DAYS_IN_MONTH[mo - 1];
  return d <= dim;
}
const NETWORKS = ['fedwire', 'chips'];

// Required inputs per the manifest inputSchema.required (all nine) are read below with LITERAL
// property reads; a missing, null, empty or whitespace-only one yields INDETERMINATE (compliant:
// null), never compliant: true. An absent optional field (none here) would behave as before.

function safeStr(v) { return typeof v === 'string' ? v.trim() : ''; }
function safeArr(v) { return Array.isArray(v) ? v : (v && typeof v === 'string' ? [v] : []); }
function isFilled(v) { return v != null && !(typeof v === 'string' && v.trim() === ''); }

export function compute(pp) {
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
  // Caller-supplied as-of hybrid-availability gate (pure function of inputs, never wall-clock).
  // 2027-11-22 is the Fedwire release that ADDS hybrid; it is never an unstructured-rejection
  // date. The gate needs a REAL Gregorian date: a non-date string ("N/A") or an impossible one
  // (2027-11-31) establishes neither "before" nor "on/after" the release.
  const date_known = isRealIsoDate(asOfDate);
  const release_reached = date_known && asOfDate >= FEDWIRE_HYBRID_RELEASE_DATE;
  // The release date is a Fedwire fact; CHIPS has its own guidelines, so CHIPS hybrid is never date-gated.
  const hybrid_date_gated = network === 'fedwire';
  const hybrid_supported = !hybrid_date_gated || release_reached;
  const hasCtryText = ctry.length > 0;

  // Classification (format by what is present, per the 2027 postal address rules):
  // Town Name + Country with no AdrLine is fully structured; Town Name + Country with AdrLine
  // is hybrid; unstructured is AdrLine only (no structured element at all, Country included).
  let structure_type;
  if (!hasAdrLine && hasTwnNm && hasCtry) {
    structure_type = 'FULLY_STRUCTURED';
  } else if (hasAdrLine && hasTwnNm && hasCtry && adrLines.length <= MAX_ADR_LINES) {
    structure_type = 'HYBRID';
  } else if (hasAdrLine && structured_field_count === 0 && !hasTwnNm && !hasCtryText) {
    structure_type = 'UNSTRUCTURED';
  } else if (!hasAdrLine && !hasCtry && structured_field_count === 0 && !hasTwnNm) {
    structure_type = 'EMPTY';
  } else {
    structure_type = 'MIXED_INVALID';
  }

  if (structure_type === 'UNSTRUCTURED') {
    violations.push({ code: 'UNSTRUCTURED_ADDRESS', severity: 'WARN', field: 'AdrLine', message: 'Fully unstructured postal address. The 22 November 2027 Fedwire release does not remove this format where permitted. FRFS prefers structured or hybrid formats and reserves this option in its guidance for forwarding unstructured information received in incoming cross-border payments.' });
  }
  if (structure_type === 'MIXED_INVALID') {
    violations.push({ code: 'INVALID_MIX', severity: 'ERROR', field: 'PostalAddress24', message: 'Fully structured and hybrid addresses require Town Name and Country under the November 2027 rules. A fully structured address has no AdrLine. A hybrid address has up to two AdrLine entries, each at most 70 characters. A fully unstructured address uses at most three AdrLine entries, each at most 35 characters, and no structured elements. Use the applicable message and party or agent rules.' });
  }
  if (structure_type === 'EMPTY') {
    violations.push({ code: 'EMPTY_ADDRESS', severity: 'ERROR', field: 'PostalAddress24', message: 'No address fields populated. ' + network.toUpperCase() + ' ISO 20022 messages require a populated PostalAddress24 block.' });
  }

  if (structure_type === 'HYBRID') {
    // Hybrid is supported for the newly covered Fedwire parties and agents only from the 22
    // November 2027 release. The warning needs a CONFIRMED pre-release date; an absent or
    // invalid date takes the INDETERMINATE path below instead.
    if (hybrid_date_gated && date_known && !release_reached) {
      violations.push({ code: 'HYBRID_NOT_YET_SUPPORTED', severity: 'WARN', field: 'PostalAddress24', message: 'Hybrid postal addresses are not supported before the 22 November 2027 release for the Fedwire parties and agents covered by that release. Some other components already use the hybrid/end-state format.' });
    }
    if (!hasTwnNm) {
      violations.push({ code: 'MISSING_TOWN_NAME', severity: 'ERROR', field: 'TwnNm', message: 'Town Name is always required for a hybrid postal address on ' + network.toUpperCase() + '.' });
    }
    if (adrLines.length > MAX_ADR_LINES) {
      violations.push({ code: 'EXCESS_ADR_LINES', severity: 'ERROR', field: 'AdrLine', message: 'Hybrid format allows at most ' + MAX_ADR_LINES + ' AdrLine elements; found ' + adrLines.length + '.' });
    }
    adrLines.forEach(function(line, i) {
      const l = safeStr(line);
      if (l.length > MAX_ADR_LINE_LEN) {
        violations.push({ code: 'ADR_LINE_TOO_LONG', severity: 'ERROR', field: 'AdrLine[' + i + ']', message: 'AdrLine[' + i + '] is ' + l.length + ' chars; maximum is ' + MAX_ADR_LINE_LEN + '.' });
      }
    });
  }

  // Silent-fail: AdrLine must NOT contain structured field values verbatim
  if (hasAdrLine && (hasStrtNm || hasBldgNb || hasTwnNm || hasPstCd)) {
    const structuredValues = [strtNm, bldgNb, twnNm, pstCd].filter(function(v) { return v.length >= 3; });
    adrLines.forEach(function(line, i) {
      const lLower = safeStr(line).toLowerCase();
      structuredValues.forEach(function(sv) {
        if (lLower.includes(sv.toLowerCase())) {
          violations.push({ code: 'SILENT_FAIL_DUPLICATION', severity: 'ERROR', field: 'AdrLine[' + i + ']', message: 'Potential duplication: an address line repeats text from a structured field. Review for duplicate address data. This check does not predict processing or rejection by the payment network.' });
        }
      });
    });
  }

  if (ctry.length > 0 && !/^[A-Z]{2}$/.test(ctry)) {
    violations.push({ code: 'INVALID_COUNTRY', severity: 'ERROR', field: 'Ctry', message: 'Country code "' + ctry + '" is not a valid ISO 3166-1 alpha-2 code.' });
  }

  const error_count = violations.filter(function(v) { return v.severity === 'ERROR'; }).length;
  // Fail-closed on missing input: a required field that is absent, null, empty or whitespace-only
  // is not evidence of compliance. With no ERROR already found the verdict is INDETERMINATE
  // (compliant: null); an already-rejected address keeps the same non-positive verdict.
  // Presence depends on the format: street, building, post code and subdivision are never
  // forced; Town Name + Country are what make a structured or hybrid address (classification
  // already proves them); AdrLine is what makes a hybrid or unstructured one; network is always
  // needed; a Fedwire hybrid address needs a real as_of_date to be placed before or on/after the
  // release (an invalid date there cannot confirm either side, so it counts as missing).
  const is_structured = structure_type === 'FULLY_STRUCTURED' || structure_type === 'HYBRID';
  const is_adrline_format = structure_type === 'HYBRID' || structure_type === 'UNSTRUCTURED';
  const needs_date = structure_type === 'HYBRID' && hybrid_date_gated;
  const required_presence = [
    { field: 'address_lines', needed: is_adrline_format, present: isFilled(pp.address_lines) },
    { field: 'as_of_date', needed: needs_date, present: isFilled(pp.as_of_date) && date_known },
    { field: 'building_number', needed: false, present: isFilled(pp.building_number) },
    { field: 'country', needed: is_structured, present: isFilled(pp.country) },
    { field: 'country_subdivision', needed: false, present: isFilled(pp.country_subdivision) },
    { field: 'network', needed: true, present: isFilled(pp.network) },
    { field: 'post_code', needed: false, present: isFilled(pp.post_code) },
    { field: 'street_name', needed: false, present: isFilled(pp.street_name) },
    { field: 'town_name', needed: is_structured, present: isFilled(pp.town_name) },
  ];
  const missing_required_fields = required_presence.filter(function(e) { return e.needed && !e.present; }).map(function(e) { return e.field; });
  const indeterminate = missing_required_fields.length > 0 && error_count === 0;
  // Fully structured is compliant on every date; hybrid is compliant only where it is supported
  // (Fedwire: the caller's real as_of_date on/after the 22 November 2027 release; CHIPS: always).
  // Unstructured stays admissible with a WARN but is not scored compliant.
  const compliant = indeterminate ? null : (error_count === 0 && (structure_type === 'FULLY_STRUCTURED' || (structure_type === 'HYBRID' && hybrid_supported)));
  const readiness_pct = compliant ? 100 : Math.max(0, 100 - error_count * 20);

  const output_payload = {
    network,
    structure_type,
    compliant,
    readiness_pct,
    error_count,
    violations,
    fedwire_chips_deadline: FEDWIRE_HYBRID_RELEASE_DATE,
    fedwire_chips_deadline_status: network === 'chips' ? CHIPS_NOTE : FEDWIRE_ADDRESS_RULE_STATUS,
    disambiguation: 'lint_fedwire_structured_address screens a Fedwire or CHIPS ISO 20022 postal address against the applicable network, format and date rules. The legacy field fedwire_chips_deadline carries the 22 November 2027 Fedwire release date, the date hybrid addresses become available for the newly covered Fedwire parties and agents; it is not an unstructured-address retirement date and not a CHIPS date. The status string carries the rule state for the selected network. For the SWIFT CBPR+ cross-border equivalent use lint_cbpr_structured_address (art-241).',
    pii_note: 'All fields operate on STRUCTURAL address components only. No real party PII enters this kernel -- use synthetic or anonymised address data.',
    table_version: network === 'chips' ? TABLE_VERSION_CHIPS : TABLE_VERSION_FEDWIRE,
    table_source: TABLE_SOURCE,
    regulatory_basis: 'Federal Reserve Financial Services November 2027 Release FAQ (updated 2026-11-17; release on 22 November 2027) and Fedwire Funds Service ISO 20022 November 2027 Release Scope and Impact Assessment (6 November 2026): the release adds hybrid addresses and does not remove the fully unstructured format; The Clearing House October 2026 CHIPS Public Disclosure, section II, and the applicable CHIPS message usage guidelines for CHIPS',
  };

  if (indeterminate) {
    output_payload.missing_required_fields = missing_required_fields;
    output_payload.verdict = 'INDETERMINATE';
  }

  const compliance_flags = [];
  if (indeterminate) compliance_flags.push('INPUT_MISSING_INDETERMINATE');
  else if (!compliant) compliance_flags.push('FEDWIRE_ADDRESS_NON_COMPLIANT');
  if (violations.some(function(v) { return v.code === 'SILENT_FAIL_DUPLICATION'; })) compliance_flags.push('SILENT_FAIL_DUPLICATION_DETECTED');
  if (violations.some(function(v) { return v.code === 'UNSTRUCTURED_ADDRESS'; })) compliance_flags.push('UNSTRUCTURED_ADDRESS_FLAGGED');

  return { output_payload, compliance_flags };
}

// Mirrors _hash.mjs limits so buildArtifact never throws: non-finite number, unsafe integer,
// nesting past MAX_DEPTH, more values than MAX_ELEMENTS. Reports path and kind only, never the
// value. The shared _hash.mjs stays untouched.
const HASH_MAX_DEPTH = 512;        // _hash.mjs MAX_DEPTH
const HASH_MAX_ELEMENTS = 1000000; // _hash.mjs MAX_ELEMENTS

function findHashRefusal(v, path, depth, budget) {
  if (depth > budget.maxDepth) return { reason: 'REFUSED_INPUT_HASH_LIMIT', detail: path + ': too_deep' };
  if (++budget.n > budget.maxElements) return { reason: 'REFUSED_INPUT_HASH_LIMIT', detail: path + ': too_many_values' };
  if (typeof v === 'number') {
    if (!Number.isFinite(v)) return { reason: 'REFUSED_INPUT_UNSAFE_NUMBER', detail: path + ': non_finite' };
    if (Number.isInteger(v) && !Number.isSafeInteger(v)) return { reason: 'REFUSED_INPUT_UNSAFE_NUMBER', detail: path + ': unsafe_integer' };
    return null;
  }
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
    return null;
  }
  return null;
}

export async function buildArtifact(pp, { now, parent_hashes = [], parent_tool_ids = [], chain_depth = 0 } = {}) {
  const { output_payload, compliance_flags } = compute(pp);
  // Walk the exact execution_hash preimage. When the shared canonicalizer would refuse it, mint
  // the artifact with a null execution_hash and hash_refusal beside it instead of throwing (D6).
  const unhashable = findHashRefusal({ policy_parameters: pp, output_payload }, 'preimage', 1, { maxDepth: HASH_MAX_DEPTH, maxElements: HASH_MAX_ELEMENTS, n: 0 });
  const artifact = {
    '@context': 'https://ainumbers.co/chaingraph/context/v0.3/context.jsonld',
    chaingraph_version: '0.4.0',
    mandate_type: meta.mandate_type,
    tool_id: TOOL_ID,
    tool_version: TOOL_VERSION,
    generated_at: now ?? null,
    execution_hash: unhashable === null ? await executionHash(pp, output_payload) : null,
    chain: { parent_hashes, parent_tool_ids, chain_depth },
    policy_parameters: pp,
    output_payload,
    compliance_flags,
    compute_mode: 'server',
    audit_signature: { payloadType: 'application/vnd.openchain.graph+json;version=0.4', payload: '', signatures: [] },
  };
  if (unhashable !== null) artifact.hash_refusal = { reason: unhashable.reason, detail: unhashable.detail };
  return artifact;
}
