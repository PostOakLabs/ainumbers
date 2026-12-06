import { executionHash } from './_hash.mjs';

const TOOL_ID = 'art-397-lint-trace-cat-reports';
const TOOL_VERSION = '1.0.0';
const RULES_VERSION = 'trace-6730-cat-lint-2026.1';

export const meta = {
  tool_id: TOOL_ID, tool_version: TOOL_VERSION,
  mcp_name: 'lint_trace_cat_reports',
  mandate_type: 'compliance_mandate', gpu: false,
};

// TRACE (FINRA Rule 6730) trade-report timeliness lint plus a CAT (Consolidated Audit
// Trail) equity/option event structural format-lint. TRACE timeliness is computed against
// a CALLER-DECLARED trading calendar (weekend days + explicit holiday list) and trading
// hours window, per the band-wide versioned-constants rule -- there is no built-in market
// calendar. The CAT lint checks a representative subset of required event fields for
// equity and option order-lifecycle events; it is honestly scoped as a format/structure
// check against that subset, NOT a full implementation of the CAT Reporting Technical
// Specification, and does not validate against FINRA's CAT NMS Plan schema in full.
//
// Pure ECMA-262 arithmetic only -- no Date.now/argless new Date(), no Math.random. All
// dates/times are derived from caller-supplied ISO-8601 timestamp strings via Date.parse,
// which is a pure function of its input, never wall-clock time. Finite gate: a timestamp
// that fails to parse resolves to a null deadline/verdict rather than NaN, and every
// bounded search loop below has an explicit iteration cap so it can never hang.

const MS_DAY = 86400000;
const CALENDAR_SEARCH_CAP_DAYS = 30; // finite-gate bound on the next-trading-day search

function safeNum(v, def) { const n = Number(v); return Number.isFinite(n) ? n : def; }
function arr(v) { return Array.isArray(v) ? v : []; }
function str(v) { return typeof v === 'string' ? v : ''; }

function parseCalendar(cal) {
  cal = cal || {};
  const weekendDays = new Set(Array.isArray(cal.weekend_days) ? cal.weekend_days.map((d) => Math.trunc(safeNum(d, -1))) : [0, 6]);
  const holidays = new Set(Array.isArray(cal.holidays) ? cal.holidays.filter((h) => typeof h === 'string') : []);
  return { weekendDays, holidays, calendar_version: str(cal.calendar_version) || 'unspecified' };
}

// FINRA Rule 6730(a)(1) fixes every band in Eastern Time ("12:00:00 a.m. Eastern Time through
// 7:59:59 a.m.", "8:00:00 a.m. ... through 6:29:59 p.m.", "determined using Eastern Time" for
// weekend/holiday days), so the day, weekday, holiday date and hours window below are all
// computed on the US Eastern wall clock, never on the UTC day. Eastern offset: UTC-5 (EST),
// UTC-4 (EDT) from 02:00 local on the second Sunday of March (07:00 UTC) to 02:00 local on the
// first Sunday of November (06:00 UTC), per the US statutory DST rule (15 U.S.C. 260a). That
// DST rule is not in the FINRA text; the calendar of business days still is (caller-declared).
const ET_STD_OFFSET_MS = -5 * 3600000;
const ET_DST_OFFSET_MS = -4 * 3600000;

function etOffsetMs(utcMs) {
  const y = new Date(utcMs).getUTCFullYear();
  const marFirstDow = new Date(Date.UTC(y, 2, 1)).getUTCDay();
  const dstStart = Date.UTC(y, 2, 1 + ((7 - marFirstDow) % 7) + 7, 7); // 2nd Sunday of March, 02:00 EST
  const novFirstDow = new Date(Date.UTC(y, 10, 1)).getUTCDay();
  const dstEnd = Date.UTC(y, 10, 1 + ((7 - novFirstDow) % 7), 6); // 1st Sunday of November, 02:00 EDT
  return utcMs >= dstStart && utcMs < dstEnd ? ET_DST_OFFSET_MS : ET_STD_OFFSET_MS;
}

// A "local day" value is the Eastern calendar date's midnight expressed as if it were UTC
// (so getUTCDay/toISOString read the Eastern weekday and date). localToUtc maps an Eastern
// wall-clock value back to a true UTC instant.
function etLocalDayStart(utcMs) { return Math.floor((utcMs + etOffsetMs(utcMs)) / MS_DAY) * MS_DAY; }
function localToUtc(localMs) { return localMs - etOffsetMs(localMs - ET_STD_OFFSET_MS); }

function isoDate(localDayMs) { return new Date(localDayMs).toISOString().slice(0, 10); }
function isTradingDay(localDayMs, cal) {
  const dow = new Date(localDayMs).getUTCDay();
  if (cal.weekendDays.has(dow)) return false;
  if (cal.holidays.has(isoDate(localDayMs))) return false;
  return true;
}

// Rule 6730(a)(1)(C)/(D): the next business day (T+1), skipping Saturday, Sunday and the
// caller-declared holidays; the TRACE system opens at the Eastern start-of-hours.
function nextTradingDayOpen(localDayMs, cal, hours) {
  let day = localDayMs + MS_DAY;
  for (let i = 0; i < CALENDAR_SEARCH_CAP_DAYS; i++) {
    if (isTradingDay(day, cal)) return localToUtc(day + hours.startMin * 60000);
    day += MS_DAY;
  }
  return null; // calendar exhausted (pathological all-holiday input) -- finite gate: null, never NaN
}

function parseHours(h) {
  h = h || {};
  return { startMin: Math.trunc(safeNum(h.start_minutes_et, 480)), endMin: Math.trunc(safeNum(h.end_minutes_et, 1110)) };
}

function computeTraceDeadline(executionMs, cal, hours, windowMin) {
  const day = etLocalDayStart(executionMs);
  const open = localToUtc(day + hours.startMin * 60000);
  const close = localToUtc(day + hours.endMin * 60000);
  const bizDay = isTradingDay(day, cal);
  const winMs = windowMin * 60000;

  if (bizDay && executionMs < open) return open + winMs; // (a)(1)(A): same day, 15 min after open
  if (bizDay && executionMs < close) {
    const candidate = executionMs + winMs; // (a)(1)(B): 15 min from Time of Execution
    if (candidate <= close) return candidate;
    // (a)(1)(C): fewer than 15 min before close -> 15 min after the next business day opens
  }
  // (a)(1)(C)/(D): after hours, or a non-business day -> 15 min after the next business day opens
  const nextOpen = nextTradingDayOpen(day, cal, hours);
  return nextOpen === null ? null : nextOpen + winMs;
}

// The hours window is Eastern-clock minutes. The retired *_minutes_utc names are REFUSED, never
// aliased and never silently defaulted: a caller still sending them gets a null verdict and an
// error naming the replacement field.
const LEGACY_HOUR_KEYS = [['start_minutes_utc', 'start_minutes_et'], ['end_minutes_utc', 'end_minutes_et']];
function refusedLegacyHourKeys(h) {
  if (h === null || typeof h !== 'object') return [];
  return LEGACY_HOUR_KEYS.filter(([old]) => Object.prototype.hasOwnProperty.call(h, old));
}

function lintTrace(pp) {
  const refused = refusedLegacyHourKeys(pp.trading_hours);
  if (refused.length > 0) {
    return {
      valid_timestamps: false, refused: true, deadline_utc: null, timely: null, late_by_minutes: null,
      error: refused.map(([old, now]) => `${old} is refused: use ${now} (Eastern-clock minutes since midnight)`).join('; '),
      execution_timestamp: str(pp.execution_timestamp) || null, report_timestamp: str(pp.report_timestamp) || null,
      calendar_version: parseCalendar(pp.calendar).calendar_version,
      report_window_minutes: Math.max(0, safeNum(pp.report_window_minutes, 15)),
    };
  }
  const cal = parseCalendar(pp.calendar);
  const hours = parseHours(pp.trading_hours);
  const windowMin = Math.max(0, safeNum(pp.report_window_minutes, 15));

  const execStr = str(pp.execution_timestamp);
  const repStr = str(pp.report_timestamp);
  const executionMs = Date.parse(execStr);
  const reportMs = Date.parse(repStr);

  if (!Number.isFinite(executionMs) || !Number.isFinite(reportMs)) {
    return {
      valid_timestamps: false, deadline_utc: null, timely: null, late_by_minutes: null,
      execution_timestamp: execStr || null, report_timestamp: repStr || null,
      calendar_version: cal.calendar_version, report_window_minutes: windowMin,
    };
  }

  const deadline = computeTraceDeadline(executionMs, cal, hours, windowMin);
  const timely = deadline === null ? null : reportMs <= deadline;
  const lateByMinutes = deadline === null ? null : Math.max(0, Math.round((reportMs - deadline) / 60000));

  return {
    valid_timestamps: true,
    execution_timestamp: new Date(executionMs).toISOString(),
    report_timestamp: new Date(reportMs).toISOString(),
    deadline_utc: deadline === null ? null : new Date(deadline).toISOString(),
    timely,
    late_by_minutes: lateByMinutes,
    calendar_version: cal.calendar_version,
    report_window_minutes: windowMin,
  };
}

const CAT_REQUIRED_EQUITY = ['event_type', 'event_timestamp', 'firm_designated_id', 'order_id', 'symbol', 'side', 'quantity'];
const CAT_REQUIRED_OPTION = ['event_type', 'event_timestamp', 'firm_designated_id', 'order_id', 'symbol', 'side', 'quantity', 'option_type', 'strike_price', 'expiration_date'];

function lintCatEvent(ev, idx) {
  ev = ev || {};
  const category = ev.event_category === 'option' ? 'option' : 'equity';
  const required = category === 'option' ? CAT_REQUIRED_OPTION : CAT_REQUIRED_EQUITY;
  const missing_fields = required.filter((f) => ev[f] === undefined || ev[f] === null || ev[f] === '');
  const type_errors = [];

  if (ev.quantity !== undefined && !(Number.isFinite(Number(ev.quantity)) && Number(ev.quantity) > 0)) {
    type_errors.push('quantity must be a positive number');
  }
  if (ev.event_timestamp !== undefined && !Number.isFinite(Date.parse(str(ev.event_timestamp)))) {
    type_errors.push('event_timestamp must be a parseable ISO-8601 string');
  }
  if (category === 'option' && ev.strike_price !== undefined && !(Number.isFinite(Number(ev.strike_price)) && Number(ev.strike_price) > 0)) {
    type_errors.push('strike_price must be a positive number');
  }

  return {
    index: idx, event_category: category,
    structurally_valid: missing_fields.length === 0 && type_errors.length === 0,
    missing_fields, type_errors,
  };
}

export function compute(pp) {
  pp = pp || {};
  const trace_result = lintTrace(pp);
  const cat_results = arr(pp.cat_events).map(lintCatEvent);
  const cat_valid_count = cat_results.filter((r) => r.structurally_valid).length;
  const cat_invalid = cat_results.filter((r) => !r.structurally_valid);

  const compliance_flags = [];
  if (trace_result.refused === true) compliance_flags.push('TRACE_INPUT_REFUSED_LEGACY_MINUTES_UTC');
  else if (trace_result.valid_timestamps === false) compliance_flags.push('TRACE_TIMESTAMPS_UNPARSEABLE');
  else if (trace_result.timely === null) compliance_flags.push('TRACE_DEADLINE_CALENDAR_EXHAUSTED');
  else compliance_flags.push(trace_result.timely ? 'TRACE_REPORT_TIMELY' : 'TRACE_REPORT_LATE');

  if (cat_results.length === 0) compliance_flags.push('CAT_NO_EVENTS_SUPPLIED');
  else compliance_flags.push(cat_invalid.length === 0 ? 'CAT_ALL_EVENTS_STRUCTURALLY_VALID' : 'CAT_STRUCTURAL_VIOLATIONS_FOUND');

  const output_payload = {
    trace_result,
    cat_events_checked: cat_results.length,
    cat_events_valid: cat_valid_count,
    cat_violations: cat_invalid,
    rules_version: RULES_VERSION,
    regulatory_basis: 'FINRA Rule 6730 (TRACE trade-reporting timeliness); CAT NMS Plan equity/option order-event structure (representative field subset, not the full CAT Reporting Technical Specification).',
    note: 'TRACE deadline computed on the US Eastern Time clock (Rule 6730(a)(1)) against the caller-declared business-day calendar and Eastern hours window -- there is no built-in market calendar. CAT check covers a representative subset of required event fields and is not a full CAT schema conformance check.',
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
    compute_proof_ready: 'deferred',
    audit_signature: { payloadType: 'application/vnd.openchain.graph+json;version=0.4', payload: '', signatures: [] },
  };
}
