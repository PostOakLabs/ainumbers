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
// "The release will now occur on Nov. 22, 2027." Until that release Fedwire accepts BOTH
// unstructured and fully-structured postal addresses (FAQ Q8); the former 2026-11-16 cutover
// is superseded. Hybrid is NOT supported until the 22 November 2027 release.
//   - Fully-structured: all ISO fields populated, no AdrLine -- accepted today, STP-safe.
//   - Hybrid: TwnNm + Ctry structured (always required), max 2 AdrLine each <=70 chars,
//     no silent-fail duplication -- becomes supported WITH the 22 November 2027 release.
//   - Unstructured: AdrLine-only -- accepted before the release (WARN); the release removes
//     the unstructured format, so ERROR when the caller asserts an ISO as_of_date (YYYY-MM-DD)
//     on/after FEDWIRE_ENFORCEMENT_DATE (2027-11-22). A non-ISO as_of_date never arms it.
// table_version: "FEDWIRE-CHIPS-STRUCTURED-ADDRESS-FRFS-2026-11-17-V3"
// Source: Federal Reserve Financial Services "November 2027 Release Frequently Asked
//         Questions" (Q1 date, Q8 hybrid; dateModified 2026-11-17) and the announcement of
//         27 August 2026 (Fedwire Funds Service release rescheduled; removal of the
//         unstructured postal address format); The Clearing House CHIPS ISO 20022
//         implementation, which aligns its address rules to Fedwire's (CHIPS cycle undated,
//         TBC, aligned-to-Fedwire).
// CHIPS decision (verified at build, FA-2 scope question): Fedwire and CHIPS structured-address
// rules are aligned -- byte-identical for this kernel's scope.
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
const TABLE_VERSION = 'FEDWIRE-CHIPS-STRUCTURED-ADDRESS-FRFS-2026-11-17-V3';
const TABLE_SOURCE = 'Federal Reserve Financial Services November 2027 Release FAQ (updated 2026-11-17), Q1: the release will now occur on Nov. 22, 2027, and the 27 August 2026 announcement (Fedwire Funds Service release rescheduled; unstructured and fully-structured addresses accepted until the release, hybrid from it); The Clearing House CHIPS ISO 20022 address rules (aligned to Fedwire; CHIPS cycle undated, TBC)';
const FEDWIRE_ADDRESS_RULE_STATUS = 'Fedwire accepts unstructured and fully-structured addresses until the 22 November 2027 release; hybrid becomes supported with that release and the unstructured format is removed (FRFS November 2027 Release FAQ, 2026-11-17); CHIPS undated (aligned-to-Fedwire cycle, TBC)';
const FEDWIRE_ENFORCEMENT_DATE = '2027-11-22'; // FRFS November 2027 Release FAQ Q1: "The release will now occur on Nov. 22, 2027."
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
  // Caller-supplied as-of severity gate (pure function of inputs, never wall-clock):
  // UNSTRUCTURED_ADDRESS is a WARN before the release; ERROR once the caller asserts an ISO
  // as_of_date on/after the enforcement date. The ISO shape check keeps a non-date string
  // ("N/A") from sorting after '2027-11-22' and arming the gate by accident.
  const asOfIsIso = /^[0-9]{4}-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])$/.test(asOfDate);
  const enforcement_in_force = FEDWIRE_ENFORCEMENT_DATE !== null && asOfIsIso && asOfDate >= FEDWIRE_ENFORCEMENT_DATE;

  let structure_type;
  if (!hasAdrLine && structured_field_count >= 1 && hasCtry) {
    structure_type = 'FULLY_STRUCTURED';
  } else if (hasTwnNm && hasCtry && adrLines.length <= MAX_ADR_LINES) {
    structure_type = 'HYBRID';
  } else if (hasAdrLine && structured_field_count === 0 && !hasTwnNm) {
    structure_type = 'UNSTRUCTURED';
  } else if (!hasAdrLine && !hasCtry && structured_field_count === 0 && !hasTwnNm) {
    structure_type = 'EMPTY';
  } else {
    structure_type = 'MIXED_INVALID';
  }

  if (structure_type === 'UNSTRUCTURED') {
    violations.push({ code: 'UNSTRUCTURED_ADDRESS', severity: enforcement_in_force ? 'ERROR' : 'WARN', field: 'AdrLine', message: 'Unstructured AdrLine-only addresses are accepted by ' + network.toUpperCase() + ' only until the 22 November 2027 release, which removes the unstructured postal address format (FRFS November 2027 Release FAQ, 2026-11-17). Migrate to fully-structured -- the only STP-safe format pre-release; hybrid becomes supported with the 22 November 2027 release.' });
  }
  if (structure_type === 'MIXED_INVALID') {
    violations.push({ code: 'INVALID_MIX', severity: 'ERROR', field: 'PostalAddress24', message: 'Address mixes structured and unstructured fields in an invalid combination. Apply either fully-structured (no AdrLine, all ISO fields) or hybrid (TwnNm+Ctry+max 2 AdrLine) format.' });
  }
  if (structure_type === 'EMPTY') {
    violations.push({ code: 'EMPTY_ADDRESS', severity: 'ERROR', field: 'PostalAddress24', message: 'No address fields populated. ' + network.toUpperCase() + ' ISO 20022 messages require a populated PostalAddress24 block.' });
  }

  if (structure_type === 'HYBRID') {
    // FAQ Q8: hybrid is supported only once the 22 November 2027 release is implemented, so
    // the not-yet-supported warning applies only before the as_of_date reaches that day.
    if (!enforcement_in_force) {
      violations.push({ code: 'HYBRID_NOT_YET_SUPPORTED', severity: 'WARN', field: 'PostalAddress24', message: 'Hybrid postal addresses are accepted by ' + network.toUpperCase() + ' only from the 22 November 2027 release (FRFS November 2027 Release FAQ, 2026-11-17); before it only unstructured and fully-structured formats are accepted. Fully-structured is the STP-safe form pre-release.' });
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
          violations.push({ code: 'SILENT_FAIL_DUPLICATION', severity: 'ERROR', field: 'AdrLine[' + i + ']', message: 'AdrLine[' + i + '] duplicates structured field value "' + sv + '" -- this silent-fail causes STP rejection without a visible error code. Remove the duplicated component from AdrLine.' });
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
  const required_presence = [
    { field: 'address_lines', present: isFilled(pp.address_lines) },
    { field: 'as_of_date', present: isFilled(pp.as_of_date) },
    { field: 'building_number', present: isFilled(pp.building_number) },
    { field: 'country', present: isFilled(pp.country) },
    { field: 'country_subdivision', present: isFilled(pp.country_subdivision) },
    { field: 'network', present: isFilled(pp.network) },
    { field: 'post_code', present: isFilled(pp.post_code) },
    { field: 'street_name', present: isFilled(pp.street_name) },
    { field: 'town_name', present: isFilled(pp.town_name) },
  ];
  const missing_required_fields = required_presence.filter(function(e) { return !e.present; }).map(function(e) { return e.field; });
  const indeterminate = missing_required_fields.length > 0 && error_count === 0;
  // Fully-structured is the only default-compliant state today; hybrid counts as compliant
  // only once enforcement is in force (November 2027 release) per the caller's as_of_date.
  const compliant = indeterminate ? null : (error_count === 0 && (structure_type === 'FULLY_STRUCTURED' || (structure_type === 'HYBRID' && enforcement_in_force)));
  const readiness_pct = compliant ? 100 : Math.max(0, 100 - error_count * 20);

  const output_payload = {
    network,
    structure_type,
    compliant,
    readiness_pct,
    error_count,
    violations,
    fedwire_chips_deadline: FEDWIRE_ENFORCEMENT_DATE,
    fedwire_chips_deadline_status: FEDWIRE_ADDRESS_RULE_STATUS,
    disambiguation: 'lint_fedwire_structured_address checks per-message Fedwire/CHIPS structured-address rule lint against the FRFS November 2027 release date of 22 November 2027 (FAQ updated 2026-11-17; fedwire_chips_deadline carries that Fedwire date and the status string carries the rule state, CHIPS aligned-to-Fedwire and undated; network param selects fedwire or chips; rules are byte-identical on both as of build-time verification, so one kernel covers both networks). For the SWIFT CBPR+ cross-border equivalent use lint_cbpr_structured_address (art-241).',
    pii_note: 'All fields operate on STRUCTURAL address components only. No real party PII enters this kernel -- use synthetic or anonymised address data.',
    table_version: TABLE_VERSION,
    table_source: TABLE_SOURCE,
    regulatory_basis: 'Federal Reserve Financial Services November 2027 Release FAQ (updated 2026-11-17; release on 22 November 2027) and announcement of 27 August 2026 (Fedwire Funds Service release rescheduled; unstructured and fully-structured addresses accepted until the release, hybrid from it); The Clearing House CHIPS ISO 20022 implementation (aligned to Fedwire address rules; CHIPS cycle undated, TBC)',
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
