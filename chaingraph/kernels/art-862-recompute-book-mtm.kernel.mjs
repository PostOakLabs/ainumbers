import { executionHash } from './_hash.mjs';

// art-862-recompute-book-mtm: trading-book market value and unrealised P&L recomputed from
// caller-declared marks. Pure integer arithmetic (BigInt inside, safe integers at the
// boundary). Marks, timestamps, source labels and levels are asserted by the caller and are
// never fetched, checked, repriced or classified here.
//
// DETERMINISM: compute() is a pure function of pp. No clock, no randomness, no network, no
// TextEncoder/atob/btoa/URL (the zkVM guest is a strict subset of a browser global scope).

const TOOL_ID = 'art-862-recompute-book-mtm';
const TOOL_VERSION = '1.0.0';

export const meta = {
  tool_id: TOOL_ID, tool_version: TOOL_VERSION,
  mcp_name: 'recompute_book_mtm',
  mandate_type: 'attestation_mandate', gpu: false,
};

const MAX_POSITIONS = 1000;
const LEVELS = ['L1', 'L2', 'L3', 'not_declared'];
const FORBIDDEN_KEYS = ['__proto__', 'constructor', 'prototype'];
const SCOPE_KEYS = ['fetch_mark', 'valuation_model', 'nav_per_share', 'shares_outstanding'];
const MAX_SAFE = BigInt(Number.MAX_SAFE_INTEGER);

const FENCE = 'Marks, timestamps, source labels and levels are declared by the caller and asserted; this node never fetches or checks them. It recomputes arithmetic over declared inputs only. It is not a fair-value measurement, not a valuation-model choice, not a level classification, not fund NAV, not P&L attribution, not a financial-reporting disclosure, and not advice. A declared L1 is the caller\'s claim.';

const NOT_PROVEN = [
  'Marks, timestamps, source labels and levels are caller-declared and asserted; this node does not fetch, check or classify them.',
  'Mark accuracy is not proven.',
  'Level correctness is not proven: a declared L1 is the caller\'s claim, never verified here.',
  'Source independence is not proven.',
  'Completeness of the position list is not proven.',
  'Cost-basis correctness is not proven (no lot or FIFO logic).',
  'FX is not handled: a mark in any currency other than the book currency is refused.',
  'Accruals are not included.',
  'The level 3 sensitivity disclosure a reporting entity may owe is not produced.',
  'The staleness window is the caller\'s declared policy, not a rule of any standard.',
];

const REGULATORY_FRAMEWORK = 'None implemented. Citations are informative metadata on the node; the node carries a declared level and recomputes arithmetic only.';

// ---------- refusal plumbing ----------
class Refuse extends Error {
  constructor(code, detail, position_id) {
    super(code);
    this.code = code; this.detail = detail; this.position_id = position_id;
  }
}

function isPlainObject(v) {
  return v !== null && typeof v === 'object' && !Array.isArray(v);
}

// Integer in [lo, hi]. Non-number, non-finite, non-integer or out of range: INPUT_TYPE.
// Integer-valued but beyond 2^53-1: UNSAFE_INTEGER.
function readInt(v, path, lo, hi) {
  if (typeof v !== 'number' || !Number.isFinite(v)) throw new Refuse('INPUT_TYPE', path + ': integer required');
  if (!Number.isInteger(v)) throw new Refuse('INPUT_TYPE', path + ': integer required');
  if (!Number.isSafeInteger(v)) throw new Refuse('UNSAFE_INTEGER', path + ': beyond 2^53-1');
  if (v < lo || v > hi) throw new Refuse('INPUT_TYPE', path + ': out of range');
  return v;
}

function readString(v, path, maxLen) {
  if (typeof v !== 'string') throw new Refuse('INPUT_TYPE', path + ': string required');
  if (v.length < 1 || v.length > maxLen) throw new Refuse('INPUT_TYPE', path + ': length out of range');
  return v;
}

function daysInMonth(y, m) {
  if (m === 2) return (y % 4 === 0 && (y % 100 !== 0 || y % 400 === 0)) ? 29 : 28;
  return (m === 4 || m === 6 || m === 9 || m === 11) ? 30 : 31;
}

// Strict UTC timestamp -> integer epoch seconds (no Date object, no locale path).
function readTimestamp(v, path) {
  if (typeof v !== 'string') throw new Refuse('INPUT_TYPE', path + ': string required');
  const m = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})Z$/.exec(v);
  if (m === null) throw new Refuse('DATE_INVALID', path + ': not YYYY-MM-DDTHH:MM:SSZ');
  const y = Number(m[1]), mo = Number(m[2]), d = Number(m[3]);
  const hh = Number(m[4]), mi = Number(m[5]), ss = Number(m[6]);
  if (y < 1 || mo < 1 || mo > 12 || d < 1 || d > daysInMonth(y, mo) || hh > 23 || mi > 59 || ss > 59) {
    throw new Refuse('DATE_INVALID', path + ': impossible calendar date or time');
  }
  // days from civil (proleptic Gregorian)
  const yy = mo <= 2 ? y - 1 : y;
  const era = Math.floor(yy / 400);
  const yoe = yy - era * 400;
  const doy = Math.floor((153 * (mo + (mo > 2 ? -3 : 9)) + 2) / 5) + d - 1;
  const doe = yoe * 365 + Math.floor(yoe / 4) - Math.floor(yoe / 100) + doy;
  const days = era * 146097 + doe - 719468;
  return days * 86400 + hh * 3600 + mi * 60 + ss;
}

function scanKeys(obj, path, scopeAllowed) {
  const ks = Object.keys(obj);
  for (let i = 0; i < ks.length; i++) {
    if (FORBIDDEN_KEYS.includes(ks[i])) throw new Refuse('KEY_FORBIDDEN', path + ': reserved key name');
    if (scopeAllowed && SCOPE_KEYS.includes(ks[i])) throw new Refuse('SCOPE_REQUEST', path + ': fetch, model and NAV requests are out of scope');
  }
}

function safeBig(b, path, position_id) {
  if (b > MAX_SAFE || b < -MAX_SAFE) throw new Refuse('UNSAFE_INTEGER', path + ': beyond 2^53-1', position_id);
  return Number(b);
}

// ---------- validation + arithmetic ----------
function recompute(pp) {
  if (!isPlainObject(pp)) throw new Refuse('INPUT_TYPE', 'policy_parameters: object required');
  scanKeys(pp, 'policy_parameters', true);

  let book_id = null;
  if (pp.book_id !== undefined) book_id = readString(pp.book_id, 'book_id', 64);

  if (pp.book_currency === undefined) throw new Refuse('INPUT_MISSING', 'book_currency');
  if (typeof pp.book_currency !== 'string' || !/^[A-Z]{3}$/.test(pp.book_currency)) throw new Refuse('INPUT_TYPE', 'book_currency: three uppercase letters required');
  const book_currency = pp.book_currency;

  if (pp.minor_unit_exponent === undefined) throw new Refuse('INPUT_MISSING', 'minor_unit_exponent');
  const minor_unit_exponent = readInt(pp.minor_unit_exponent, 'minor_unit_exponent', 0, 6);

  if (pp.as_of === undefined) throw new Refuse('INPUT_MISSING', 'as_of');
  const asOfEpoch = readTimestamp(pp.as_of, 'as_of');
  const as_of = pp.as_of;

  if (pp.staleness_window_seconds === undefined) throw new Refuse('INPUT_MISSING', 'staleness_window_seconds');
  const staleness_window_seconds = readInt(pp.staleness_window_seconds, 'staleness_window_seconds', 0, Number.MAX_SAFE_INTEGER);

  if (pp.positions === undefined) throw new Refuse('INPUT_MISSING', 'positions');
  if (!Array.isArray(pp.positions)) throw new Refuse('INPUT_TYPE', 'positions: array required');
  if (pp.positions.length < 1 || pp.positions.length > MAX_POSITIONS) throw new Refuse('POSITION_COUNT', 'positions: 1 to ' + MAX_POSITIONS + ' required');

  const seen = new Set();
  const rows = [];
  let totMV = 0n, totCost = 0n, longMV = 0n, shortMV = 0n, staleMV = 0n;
  let staleCount = 0;
  const bucketCount = new Map(LEVELS.map((l) => [l, 0]));
  const bucketMV = new Map(LEVELS.map((l) => [l, 0n]));
  const stale_positions = [];

  for (let i = 0; i < pp.positions.length; i++) {
    const p = pp.positions[i];
    const at = 'positions[' + i + ']';
    if (!isPlainObject(p)) throw new Refuse('INPUT_TYPE', at + ': object required');
    scanKeys(p, at, true);

    if (p.position_id === undefined) throw new Refuse('INPUT_MISSING', at + '.position_id');
    const position_id = readString(p.position_id, at + '.position_id', 64);
    if (FORBIDDEN_KEYS.includes(position_id)) throw new Refuse('KEY_FORBIDDEN', at + '.position_id: reserved name');
    if (seen.has(position_id)) throw new Refuse('DUPLICATE_POSITION_ID', at + '.position_id: repeated', position_id);
    seen.add(position_id);

    let instrument_ref = null;
    if (p.instrument_ref !== undefined) instrument_ref = readString(p.instrument_ref, at + '.instrument_ref', 128);

    if (p.quantity === undefined) throw new Refuse('INPUT_MISSING', at + '.quantity', position_id);
    const quantity = readInt(p.quantity, at + '.quantity', -Number.MAX_SAFE_INTEGER, Number.MAX_SAFE_INTEGER);
    if (p.quantity_scale === undefined) throw new Refuse('INPUT_MISSING', at + '.quantity_scale', position_id);
    const quantity_scale = readInt(p.quantity_scale, at + '.quantity_scale', 0, 9);
    if (p.cost_basis_minor === undefined) throw new Refuse('INPUT_MISSING', at + '.cost_basis_minor', position_id);
    const cost_basis_minor = readInt(p.cost_basis_minor, at + '.cost_basis_minor', -Number.MAX_SAFE_INTEGER, Number.MAX_SAFE_INTEGER);

    if (p.mark === undefined) throw new Refuse('INPUT_MISSING', at + '.mark', position_id);
    const mk = p.mark;
    if (!isPlainObject(mk)) throw new Refuse('INPUT_TYPE', at + '.mark: object required', position_id);
    scanKeys(mk, at + '.mark', true);

    if (mk.price_minor === undefined) throw new Refuse('INPUT_MISSING', at + '.mark.price_minor', position_id);
    const price_minor = readInt(mk.price_minor, at + '.mark.price_minor', 0, Number.MAX_SAFE_INTEGER);
    if (mk.price_scale === undefined) throw new Refuse('INPUT_MISSING', at + '.mark.price_scale', position_id);
    const price_scale = readInt(mk.price_scale, at + '.mark.price_scale', 0, 9);
    if (mk.currency === undefined) throw new Refuse('INPUT_MISSING', at + '.mark.currency', position_id);
    if (typeof mk.currency !== 'string') throw new Refuse('INPUT_TYPE', at + '.mark.currency: string required', position_id);
    if (mk.currency !== book_currency) throw new Refuse('CURRENCY_MIX', at + '.mark.currency differs from book_currency', position_id);
    if (mk.as_of === undefined) throw new Refuse('INPUT_MISSING', at + '.mark.as_of', position_id);
    const markEpoch = readTimestamp(mk.as_of, at + '.mark.as_of');
    if (markEpoch > asOfEpoch) throw new Refuse('MARK_AFTER_AS_OF', at + '.mark.as_of is later than as_of', position_id);
    if (mk.source_label === undefined) throw new Refuse('INPUT_MISSING', at + '.mark.source_label', position_id);
    const source_label = readString(mk.source_label, at + '.mark.source_label', 128);
    if (mk.level === undefined || mk.level === null) throw new Refuse('LEVEL_UNDECLARED', at + '.mark.level', position_id);
    if (typeof mk.level !== 'string' || !LEVELS.includes(mk.level)) throw new Refuse('INPUT_TYPE', at + '.mark.level: not one of the allowed levels', position_id);
    const level = mk.level;
    let source_artifact_hash = null;
    if (mk.source_artifact_hash !== undefined) {
      if (typeof mk.source_artifact_hash !== 'string' || !/^sha256:[0-9a-f]{64}$/.test(mk.source_artifact_hash)) {
        throw new Refuse('INPUT_TYPE', at + '.mark.source_artifact_hash: sha256:<64 hex> required', position_id);
      }
      source_artifact_hash = mk.source_artifact_hash;
    }

    // exact integer arithmetic
    const numer = BigInt(quantity) * BigInt(price_minor);
    const denom = 10n ** BigInt(quantity_scale + price_scale);
    if (numer % denom !== 0n) throw new Refuse('ROUNDING_REQUIRED', at + ': quantity times price is not a whole number of minor units', position_id);
    const mvBig = numer / denom;
    const market_value_minor = safeBig(mvBig, at + '.market_value_minor', position_id);
    const pnlBig = mvBig - BigInt(cost_basis_minor);
    const unrealised_pnl_minor = safeBig(pnlBig, at + '.unrealised_pnl_minor', position_id);

    const mark_age_seconds = asOfEpoch - markEpoch;
    const stale = mark_age_seconds > staleness_window_seconds;

    totMV += mvBig; totCost += BigInt(cost_basis_minor);
    if (quantity > 0) longMV += mvBig;
    if (quantity < 0) shortMV += mvBig;
    if (stale) { staleMV += mvBig; staleCount++; stale_positions.push(position_id); }
    bucketCount.set(level, bucketCount.get(level) + 1);
    bucketMV.set(level, bucketMV.get(level) + mvBig);

    rows.push({
      position_id, instrument_ref, quantity, quantity_scale, cost_basis_minor,
      mark: { price_minor, price_scale, currency: mk.currency, as_of: mk.as_of, source_label, level, source_artifact_hash },
      market_value_minor, unrealised_pnl_minor, mark_age_seconds, stale, level,
    });
  }

  const bucket = (l) => ({ position_count: bucketCount.get(l), market_value_minor: safeBig(bucketMV.get(l), 'aggregates.by_level.' + l) });
  const aggregates = {
    position_count: rows.length,
    total_market_value_minor: safeBig(totMV, 'aggregates.total_market_value_minor'),
    total_cost_basis_minor: safeBig(totCost, 'aggregates.total_cost_basis_minor'),
    total_unrealised_pnl_minor: safeBig(totMV - totCost, 'aggregates.total_unrealised_pnl_minor'),
    long_market_value_minor: safeBig(longMV, 'aggregates.long_market_value_minor'),
    short_market_value_minor: safeBig(shortMV, 'aggregates.short_market_value_minor'),
    stale_market_value_minor: safeBig(staleMV, 'aggregates.stale_market_value_minor'),
    stale_position_count: staleCount,
    by_level: { L1: bucket('L1'), L2: bucket('L2'), L3: bucket('L3'), not_declared: bucket('not_declared') },
  };

  return {
    book_id, book_currency, minor_unit_exponent, as_of, staleness_window_seconds,
    positions: rows, aggregates, stale_positions,
    level3: bucketCount.get('L3'), notDeclared: bucketCount.get('not_declared'),
  };
}

/**
 * compute(pp): pure decision kernel. Returns { output_payload, compliance_flags }.
 * Never throws on caller input; a refusal returns null numerics plus a refusal object.
 */
export function compute(pp) {
  let r = null;
  let refusal = null;
  try {
    r = recompute(pp);
  } catch (e) {
    if (!(e instanceof Refuse)) throw e;
    /** @type {{code: string, detail: string, position_id?: string}} */
    const ref = { code: e.code, detail: e.detail };
    if (e.position_id !== undefined) ref.position_id = e.position_id;
    refusal = ref;
  }
  const compliance_flags = [];
  if (refusal !== null) {
    compliance_flags.push('BMTM_REFUSED');
  } else {
    compliance_flags.push('BMTM_RECOMPUTED');
    if (r.aggregates.stale_position_count > 0) compliance_flags.push('BMTM_STALE_MARKS_PRESENT');
    if (r.level3 > 0) compliance_flags.push('BMTM_LEVEL3_PRESENT');
    if (r.notDeclared > 0) compliance_flags.push('BMTM_LEVEL_NOT_DECLARED_PRESENT');
  }
  const warnings = compliance_flags.filter((f) => f !== 'BMTM_RECOMPUTED');
  const output_payload = {
    book_id: r === null ? null : r.book_id,
    book_currency: r === null ? null : r.book_currency,
    minor_unit_exponent: r === null ? null : r.minor_unit_exponent,
    as_of: r === null ? null : r.as_of,
    staleness_window_seconds: r === null ? null : r.staleness_window_seconds,
    positions: r === null ? null : r.positions,
    aggregates: r === null ? null : r.aggregates,
    stale_positions: r === null ? null : r.stale_positions,
    refusal,
    errors: refusal === null ? [] : [refusal.code],
    warnings,
    not_proven: NOT_PROVEN.slice(),
    fence: FENCE,
    regulatory_framework: REGULATORY_FRAMEWORK,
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
  // Walk the caller input first so compute() never sees an unhashable value, then walk
  // the {policy_parameters, output_payload} pair that executionHash() will canonicalize.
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
