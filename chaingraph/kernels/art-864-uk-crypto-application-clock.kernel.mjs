import { executionHash } from './_hash.mjs';

// art-864-uk-crypto-application-clock: where a firm's declared dates sit against the UK
// cryptoasset application window and the saving and transitional paths that follow.
//
// compute() is a pure function of pp. No clock, no network, no storage. Timestamps are parsed
// by hand into integer epoch milliseconds (days-from-civil arithmetic); the built-in Date
// object is never used on the computation path. The regime constants below are behaviour only;
// their provenance lives in the node metadata and the pinned clause snapshot.
//
// This is a fit read for the firm's own review. It is not an authorisation opinion, not legal
// advice and not a prediction of any regulator's decision. It reads only what the caller
// declares and never infers whether an activity is in scope.

const TOOL_ID = 'art-864-uk-crypto-application-clock';
const TOOL_VERSION = '1.0.0';

export const meta = {
  tool_id: TOOL_ID, tool_version: TOOL_VERSION,
  mcp_name: 'compute_uk_crypto_app_clock',
  mandate_type: 'compliance_control', gpu: false,
};

const SNAPSHOT_ID = 'uk-crypto-2026-11-29';
const PURPOSES = ['own_fit_review', 'authorisation_opinion', 'legal_advice', 'outcome_prediction'];
const REGISTRATIONS = ['mlr_cryptoasset', 'fsma_part4a', 'psr', 'emr', 's21_approver'];
const KNOWN_KEYS = ['purpose', 'regime_snapshot', 'as_of', 'currently_carrying_on_uk_activity',
  'application_submitted_at', 'existing_registrations', 'due_soon_days'];
const DEFAULT_DUE_SOON_DAYS = 14;

const DAY_MS = 86400000;
const HOUR_MS = 3600000;

const TS_RE = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(?:\.(\d{1,9}))?(Z|[+-]\d{2}:\d{2})$/;

// Days counted from 1970-01-01 for a proleptic Gregorian civil date (integer arithmetic only).
function daysFromCivil(y, m, d) {
  const yy = m <= 2 ? y - 1 : y;
  const era = Math.floor(yy / 400);
  const yoe = yy - era * 400;
  const mp = (m + 9) % 12;
  const doy = Math.floor((153 * mp + 2) / 5) + d - 1;
  const doe = yoe * 365 + Math.floor(yoe / 4) - Math.floor(yoe / 100) + doy;
  return era * 146097 + doe - 719468;
}

function isLeap(y) {
  return (y % 4 === 0 && y % 100 !== 0) || y % 400 === 0;
}

function daysInMonth(y, m) {
  if (m === 2) return isLeap(y) ? 29 : 28;
  return (m === 4 || m === 6 || m === 9 || m === 11) ? 30 : 31;
}

// Strict ISO-8601 date-time with a mandatory offset. Returns { ms } or { err }.
function parseInstant(s) {
  const m = TS_RE.exec(s);
  if (m === null) return { err: 'FORMAT' };
  const y = Number(m[1]); const mo = Number(m[2]); const d = Number(m[3]);
  const hh = Number(m[4]); const mi = Number(m[5]); const ss = Number(m[6]);
  if (y < 1970 || y > 2999 || mo < 1 || mo > 12) return { err: 'INVALID' };
  if (d < 1 || d > daysInMonth(y, mo)) return { err: 'INVALID' };
  if (hh > 23 || mi > 59 || ss > 59) return { err: 'INVALID' };
  const ms = m[7] === undefined ? 0 : Number((m[7] + '00').slice(0, 3));
  let off = 0;
  if (m[8] !== 'Z') {
    const oh = Number(m[8].slice(1, 3)); const om = Number(m[8].slice(4, 6));
    if (oh > 23 || om > 59) return { err: 'INVALID' };
    off = (m[8][0] === '-' ? -1 : 1) * (oh * 60 + om) * 60000;
  }
  const epoch = daysFromCivil(y, mo, d) * DAY_MS + ((hh * 60 + mi) * 60 + ss) * 1000 + ms - off;
  return { ms: epoch };
}

const WINDOW_OPEN_MS = parseInstant('2026-09-30T08:00:00Z').ms;
const CLOSE_MINUTE_START_MS = parseInstant('2027-02-28T23:59:00Z').ms;
const AFTER_WINDOW_MS = parseInstant('2027-03-01T00:00:00Z').ms;
const COMMENCEMENT_START_MS = parseInstant('2027-10-24T23:00:00Z').ms;
const SNAPSHOT_EXPIRES_FROM_MS = parseInstant('2027-02-01T00:00:00Z').ms;

const RELIANCE_NOTICE = 'Fit read for the firm\'s own review. This is not an authorisation opinion, not legal advice and not a prediction of the regulator\'s decision. It is arithmetic over the dates and facts the firm declared, against a pinned snapshot of the regime. It says nothing about whether the firm is within scope, and it attests to nothing about the firm.';
const ADVICE_REFUSAL_REASON = 'This node gives a fit read for the firm\'s own review. It does not give an authorisation opinion or legal advice, and it does not predict the FCA\'s decision.';

const CAVEATS = [
  'The saving provision applies only where its conditions are met.',
  'The FCA may extend the application window by amending its direction; the constants here would then be out of date.',
];

const REGIME_WATCH = [
  'perimeter_guidance_final_pending',
  'defi_guidance_final_pending',
  'amending_regulations_partly_in_force_2027',
  'window_may_be_extended_by_direction',
];

const FLAGS_FIXED = {
  fit_read_only: true,
  not_legal_advice: true,
  not_an_authorisation_opinion: true,
  does_not_predict_fca_outcome: true,
};

function isPlainObject(v) {
  if (v === null || typeof v !== 'object' || Array.isArray(v)) return false;
  const proto = Object.getPrototypeOf(v);
  return proto === Object.prototype || proto === null;
}

function refusal(code, field, detail, extra) {
  const compliance_flags = [code];
  const output_payload = {
    refused: true,
    refusal_code: code,
    field: field,
    detail: detail,
    reason: code === 'REFUSED_ADVICE_SCOPE' ? ADVICE_REFUSAL_REASON : null,
    expected_regime_snapshot: code === 'REFUSED_REGIME_SNAPSHOT_MISMATCH' ? SNAPSHOT_ID : null,
    gate_policy: 'did_not_run',
    ...FLAGS_FIXED,
    reliance_notice: RELIANCE_NOTICE,
    warnings: compliance_flags.slice(),
    ...(extra || {}),
  };
  return { output_payload, compliance_flags };
}

// Classify a value already read from an own property. An explicit null reads exactly like an absent
// field (the R4 relation). Returns { state: 'absent' | 'value', v }.
function readv(v) {
  if (v === undefined || v === null) return { state: 'absent', v: undefined };
  return { state: 'value', v };
}

function safeKeyName(k) {
  return /^[a-z0-9_]{1,40}$/.test(k) ? k : '(unrepresentable key name)';
}

export function compute(pp) {
  if (!isPlainObject(pp)) return refusal('REFUSED_INPUT_WRONG_TYPE', 'policy_parameters', 'must be an object');

  // R4: closed schema. Only the key NAME is reported; no value is ever pp.
  for (const k of Object.keys(pp)) {
    if (!KNOWN_KEYS.includes(k)) return refusal('REFUSED_UNKNOWN_FIELD', safeKeyName(k), 'unknown input field');
  }

  // purpose, then R1.
  const purpose = readv(Object.hasOwn(pp, 'purpose') ? pp['purpose'] : undefined);
  if (purpose.state === 'absent') return refusal('REFUSED_INPUT_MISSING', 'purpose', 'required');
  if (typeof purpose.v !== 'string') return refusal('REFUSED_INPUT_WRONG_TYPE', 'purpose', 'must be a string');
  if (!PURPOSES.includes(purpose.v)) return refusal('REFUSED_INPUT_ENUM', 'purpose', 'not in the allowed list');
  if (purpose.v !== 'own_fit_review') return refusal('REFUSED_ADVICE_SCOPE', 'purpose', 'only own_fit_review computes');

  // R2: pinned snapshot id.
  const snap = readv(Object.hasOwn(pp, 'regime_snapshot') ? pp['regime_snapshot'] : undefined);
  if (snap.state === 'absent') return refusal('REFUSED_INPUT_MISSING', 'regime_snapshot', 'required');
  if (typeof snap.v !== 'string') return refusal('REFUSED_INPUT_WRONG_TYPE', 'regime_snapshot', 'must be a string');
  if (snap.v !== SNAPSHOT_ID) return refusal('REFUSED_REGIME_SNAPSHOT_MISMATCH', 'regime_snapshot', 'does not match the pinned snapshot');

  // as_of: never defaulted.
  const asOfIn = readv(Object.hasOwn(pp, 'as_of') ? pp['as_of'] : undefined);
  if (asOfIn.state === 'absent') return refusal('REFUSED_INPUT_MISSING', 'as_of', 'required');
  if (typeof asOfIn.v !== 'string') return refusal('REFUSED_INPUT_WRONG_TYPE', 'as_of', 'must be a string');
  const asOf = parseInstant(asOfIn.v);
  if (asOf.err === 'FORMAT') return refusal('REFUSED_INPUT_DATE_FORMAT', 'as_of', 'ISO-8601 date-time with an offset is required');
  if (asOf.err === 'INVALID') return refusal('REFUSED_INPUT_DATE_INVALID', 'as_of', 'not a real date and time');

  const carrying = readv(Object.hasOwn(pp, 'currently_carrying_on_uk_activity') ? pp['currently_carrying_on_uk_activity'] : undefined);
  if (carrying.state === 'absent') return refusal('REFUSED_INPUT_MISSING', 'currently_carrying_on_uk_activity', 'required');
  if (typeof carrying.v !== 'boolean') return refusal('REFUSED_INPUT_WRONG_TYPE', 'currently_carrying_on_uk_activity', 'must be a boolean');

  // application_submitted_at: optional.
  const subIn = readv(Object.hasOwn(pp, 'application_submitted_at') ? pp['application_submitted_at'] : undefined);
  let sub = null;
  if (subIn.state === 'value') {
    if (typeof subIn.v !== 'string') return refusal('REFUSED_INPUT_WRONG_TYPE', 'application_submitted_at', 'must be a string');
    sub = parseInstant(subIn.v);
    if (sub.err === 'FORMAT') return refusal('REFUSED_INPUT_DATE_FORMAT', 'application_submitted_at', 'ISO-8601 date-time with an offset is required');
    if (sub.err === 'INVALID') return refusal('REFUSED_INPUT_DATE_INVALID', 'application_submitted_at', 'not a real date and time');
  }

  // existing_registrations: optional array of allowlisted strings, no duplicates.
  const regIn = readv(Object.hasOwn(pp, 'existing_registrations') ? pp['existing_registrations'] : undefined);
  const registrations = [];
  if (regIn.state === 'value') {
    if (!Array.isArray(regIn.v)) return refusal('REFUSED_INPUT_WRONG_TYPE', 'existing_registrations', 'must be an array');
    for (let i = 0; i < regIn.v.length; i++) {
      const r = regIn.v[i];
      if (typeof r !== 'string') return refusal('REFUSED_INPUT_WRONG_TYPE', 'existing_registrations[' + i + ']', 'must be a string');
      if (!REGISTRATIONS.includes(r)) return refusal('REFUSED_INPUT_ENUM', 'existing_registrations[' + i + ']', 'not in the allowed list');
      if (registrations.includes(r)) return refusal('REFUSED_INPUT_DUPLICATE', 'existing_registrations[' + i + ']', 'duplicate entry');
      registrations.push(r);
    }
  }

  // due_soon_days: optional integer 1 to 90, labelled default 14.
  const dueIn = readv(Object.hasOwn(pp, 'due_soon_days') ? pp['due_soon_days'] : undefined);
  let dueSoon = DEFAULT_DUE_SOON_DAYS;
  let dueIsDefault = true;
  if (dueIn.state === 'value') {
    const d = dueIn.v;
    if (typeof d !== 'number') return refusal('REFUSED_INPUT_WRONG_TYPE', 'due_soon_days', 'must be a number');
    if (!Number.isFinite(d)) return refusal('REFUSED_INPUT_UNSAFE_NUMBER', 'due_soon_days', 'must be finite');
    if (!Number.isInteger(d)) return refusal('REFUSED_INPUT_NOT_INTEGER', 'due_soon_days', 'must be a whole number');
    if (!Number.isSafeInteger(d)) return refusal('REFUSED_INPUT_UNSAFE_INTEGER', 'due_soon_days', 'outside the safe integer range');
    if (d < 1 || d > 90) return refusal('REFUSED_INPUT_OUT_OF_RANGE', 'due_soon_days', 'must be 1 to 90');
    dueSoon = d;
    dueIsDefault = false;
  }

  // R6: temporal order.
  if (sub !== null && sub.ms > asOf.ms) return refusal('REFUSED_SUBMISSION_AFTER_AS_OF', 'application_submitted_at', 'is later than as_of');

  // Window status at as_of.
  let window_status;
  if (asOf.ms < WINDOW_OPEN_MS) window_status = 'BEFORE_WINDOW';
  else if (asOf.ms < CLOSE_MINUTE_START_MS) window_status = 'WINDOW_OPEN';
  else if (asOf.ms < AFTER_WINDOW_MS) window_status = 'WINDOW_BOUNDARY_INDETERMINATE';
  else window_status = 'WINDOW_CLOSED';

  let time_to_close = null;
  if (window_status === 'WINDOW_OPEN') {
    const left = CLOSE_MINUTE_START_MS - asOf.ms;
    time_to_close = { days: Math.floor(left / DAY_MS), hours: Math.floor((left % DAY_MS) / HOUR_MS) };
  }

  // Submission position.
  let submission_position = null;
  if (sub !== null) {
    if (sub.ms < WINDOW_OPEN_MS) submission_position = 'BEFORE_WINDOW_OPENED';
    else if (sub.ms < CLOSE_MINUTE_START_MS) submission_position = 'IN_WINDOW';
    else if (sub.ms < AFTER_WINDOW_MS) submission_position = 'BOUNDARY_INDETERMINATE';
    else submission_position = 'AFTER_WINDOW';
  }
  const submittedAtOrAfterCommencement = sub !== null && sub.ms >= COMMENCEMENT_START_MS;
  const asOfAfterCommencement = asOf.ms >= COMMENCEMENT_START_MS;

  // Provision path.
  let provision_path;
  let restrictions = null;
  let expedition = null;
  const caveats = CAVEATS.slice();
  if (!carrying.v) {
    provision_path = 'NEW_ENTRANT_NO_SAVING_PATH';
  } else if (sub !== null) {
    if (submission_position === 'IN_WINDOW') provision_path = 'SAVING_PROVISION_IF_CONDITIONS_MET';
    else if (submission_position === 'BEFORE_WINDOW_OPENED') provision_path = 'PRE_WINDOW_SUBMISSION_TREATMENT_NOT_DETERMINED';
    else if (submission_position === 'BOUNDARY_INDETERMINATE') provision_path = 'INDETERMINATE_AT_WINDOW_BOUNDARY';
    else if (submittedAtOrAfterCommencement) provision_path = 'SUBMITTED_AT_OR_AFTER_COMMENCEMENT_NOT_COVERED';
    else {
      provision_path = 'TRANSITIONAL_IF_UNDETERMINED_AT_COMMENCEMENT';
      restrictions = ['no_new_uk_customers', 'performance_of_pre_existing_contracts_only'];
      expedition = 'not_expected';
      caveats.push('The transitional position applies only where its own conditions are met and may be varied or cancelled by the FCA.');
    }
  } else if (window_status === 'BEFORE_WINDOW' || window_status === 'WINDOW_OPEN') {
    provision_path = 'APPLY_IN_WINDOW_TO_PRESERVE_SAVING_PATH';
  } else if (window_status === 'WINDOW_BOUNDARY_INDETERMINATE') {
    provision_path = 'INDETERMINATE_AT_WINDOW_BOUNDARY';
  } else {
    provision_path = 'RUN_OFF_BEFORE_COMMENCEMENT';
    caveats.push('An application can still be made outside the window but before the full commencement day; it would fall under the transitional path, not the saving path, only where it has not been determined, or has been refused or withdrawn.');
  }

  const registration_notes = registrations.map((r) => ({
    registration: r,
    converts: 'not_determined',
    note: 'Declared and pp only. This node makes no statement about whether it carries over to the new regime.',
  }));

  const docket_records = [
    { date: '2026-09-30', action: 'application window opens', type: 'milestone', source: 'fca-direction-rap', done: asOf.ms >= WINDOW_OPEN_MS },
    { date: '2027-02-28', action: 'application window closes (last minute 23:59 GMT)', type: 'deadline', source: 'fca-direction-rap', done: asOf.ms >= AFTER_WINDOW_MS },
    { date: '2027-10-25', action: 'full commencement day', type: 'milestone', source: 'uksi-2026-102', done: asOf.ms >= COMMENCEMENT_START_MS },
  ];

  const snapshot_expired = asOf.ms >= SNAPSHOT_EXPIRES_FROM_MS;
  const needsReview = snapshot_expired
    || submission_position === 'BOUNDARY_INDETERMINATE'
    || window_status === 'WINDOW_BOUNDARY_INDETERMINATE'
    || asOfAfterCommencement
    || provision_path === 'TRANSITIONAL_IF_UNDETERMINED_AT_COMMENCEMENT'
    || provision_path === 'RUN_OFF_BEFORE_COMMENCEMENT'
    || provision_path === 'PRE_WINDOW_SUBMISSION_TREATMENT_NOT_DETERMINED'
    || provision_path === 'SUBMITTED_AT_OR_AFTER_COMMENCEMENT_NOT_COVERED'
    || provision_path === 'INDETERMINATE_AT_WINDOW_BOUNDARY';

  const compliance_flags = [];
  if (needsReview) compliance_flags.push('REVIEW_REQUIRED');
  if (snapshot_expired) compliance_flags.push('SNAPSHOT_EXPIRED');
  if (submission_position === 'BOUNDARY_INDETERMINATE' || window_status === 'WINDOW_BOUNDARY_INDETERMINATE') compliance_flags.push('WINDOW_BOUNDARY_INDETERMINATE');
  if (asOfAfterCommencement) compliance_flags.push('AS_OF_AFTER_COMMENCEMENT');
  if (snapshot_expired) caveats.unshift('The regime snapshot is past its review-by date; re-check the window and the perimeter guidance before relying on this read.');

  const output_payload = {
    refused: false,
    regime_snapshot: SNAPSHOT_ID,
    window_status,
    time_to_close,
    submission_position,
    provision_path,
    restrictions,
    expedition,
    registration_notes,
    docket_records,
    due_soon_days: dueSoon,
    due_soon_days_is_default: dueIsDefault,
    regime_watch: REGIME_WATCH.slice(),
    snapshot_expired,
    as_of_after_commencement: asOfAfterCommencement,
    gate_policy: needsReview ? 'review_required' : 'auto_pass',
    ...FLAGS_FIXED,
    reliance_notice: RELIANCE_NOTICE,
    caveats,
    warnings: compliance_flags.slice(),
  };
  return { output_payload, compliance_flags };
}

// Never-throw hash guard: mirrors the _hash.mjs canonicalizer limits (depth 512, 1e6
// values, finite safe numbers, no BigInt) so an unhashable input is refused with a null
// execution_hash and a named hash_refusal, never thrown out of buildArtifact.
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
    return null;
  }
  return null;
}

export async function buildArtifact(pp, { now = null, parent_hashes = [], parent_tool_ids = [], chain_depth = 0 } = {}) {
  let unhashable = findHashRefusal(pp, 'policy_parameters', 2, { maxDepth: HASH_MAX_DEPTH, maxElements: HASH_MAX_ELEMENTS, n: 0 });
  const result = unhashable === null ? compute(pp) : null;
  const output_payload = result === null ? null : result.output_payload;
  const compliance_flags = result === null ? ['INPUT_UNHASHABLE_REFUSED'] : result.compliance_flags;
  if (unhashable === null) {
    unhashable = findHashRefusal({ policy_parameters: pp, output_payload }, 'artifact', 1, { maxDepth: HASH_MAX_DEPTH, maxElements: HASH_MAX_ELEMENTS, n: 0 });
  }
  const hash = unhashable === null ? await executionHash(pp, output_payload) : null;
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
  if (unhashable !== null) artifact.hash_refusal = { reason: unhashable.reason, detail: unhashable.detail };
  return artifact;
}
