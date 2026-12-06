import { executionHash } from './_hash.mjs';

// INPUT CHECK (K-FULL input contract, RIDER-KERNEL.md): the shared _input helpers below are
// pasted VERBATIM from chaingraph/kernels/_input.mjs because the RISC0 guest resolves only
// ./_hash.mjs, so a kernel can never import _input.mjs. Do not edit the pasted body:
// scripts/check-inline-ssot-sync.mjs (pairs "input" and "inputTemplate") fails on any drift.
// Delete helpers you do not call from the destructure, never from the pasted body.
/* ===== inlined _input (RISC0 guest provides only _hash; bundle import is unavailable in-guest) ===== */
// _input.mjs -- shared typed input readers for OpenChainGraph kernels, plus an I-JSON
// refusal for compute() entry. KERNEL-INPUT-HELPER-1.
//
// PURPOSE: most audited kernel defects are input-validation classes: unsafe integers accepted
// and then buildArtifact throws; a present null or wrong type read as absent; numeric strings
// and booleans coerced; impossible calendar dates accepted; plain-object lookups and
// accumulators hit by prototype names; free text under unknown keys. Each reader here returns
// either { ok: true, value } or { ok: false, code, detail } and NEVER coerces. A kernel turns a
// refusal into its stated refusal output; it never substitutes a default.
//
// PRESENCE: absent means `=== undefined` (see isAbsent). A present null or wrong type is a
// refusal, not "missing". A reader handed undefined refuses with REFUSED_INPUT_MISSING; a
// caller with an optional field tests isAbsent(v) first.
//
// EXPORTS: readSafeInt, readFiniteNumber, readEnum, readCalendarDate, readString, ownKey,
// makeAccumulator, refuseIJson, isAbsent, REFUSAL.
//
// COMPOSITION CONTRACT: a kernel that runs in the RISC0 guest cannot import this module (the
// guest resolves only ./_hash.mjs). Consumers paste the body of this file VERBATIM between the
// sentinel comment
//   /* ===== inlined _input (RISC0 guest provides only _hash; bundle import is unavailable in-guest) ===== */
// and a destructure of what they need, exactly as the _detmath and _sha256 bundles do.
// scripts/check-inline-ssot-sync.mjs (manifest pair "input") keeps every pasted copy
// byte-identical to this file up to the ES export tail. NEVER import this module at runtime
// from a kernel. This file is `_`-prefixed and exports NO `meta`/`compute`.
//
// Zero-import, zero-network, zero-dependency. Pure JS only. No BigInt, no Date parsing.

const _input = (function () {
'use strict';

const REFUSAL = Object.freeze({
  MISSING: 'REFUSED_INPUT_MISSING',
  NULL: 'REFUSED_INPUT_NULL',
  WRONG_TYPE: 'REFUSED_INPUT_WRONG_TYPE',
  NOT_SAFE_INTEGER: 'REFUSED_INPUT_NOT_SAFE_INTEGER',
  NOT_FINITE: 'REFUSED_INPUT_NOT_FINITE',
  UNSAFE_MAGNITUDE: 'REFUSED_INPUT_UNSAFE_MAGNITUDE',
  OUT_OF_RANGE: 'REFUSED_INPUT_OUT_OF_RANGE',
  NOT_IN_ENUM: 'REFUSED_INPUT_NOT_IN_ENUM',
  BAD_DATE: 'REFUSED_INPUT_BAD_DATE',
  STRING_TOO_LONG: 'REFUSED_INPUT_STRING_TOO_LONG',
  IJSON_UNSAFE_INTEGER: 'REFUSED_IJSON_UNSAFE_INTEGER',
  IJSON_NON_FINITE: 'REFUSED_IJSON_NON_FINITE',
  IJSON_UNSUPPORTED_TYPE: 'REFUSED_IJSON_UNSUPPORTED_TYPE',
  IJSON_CYCLE: 'REFUSED_IJSON_CYCLE',
  IJSON_TOO_DEEP: 'REFUSED_IJSON_TOO_DEEP',
  IJSON_TOO_MANY_VALUES: 'REFUSED_IJSON_TOO_MANY_VALUES',
});

const IJSON_MAX_DEPTH = 512;
// Mirror of the structural value-count limit _hash.mjs enforces (its MAX_ELEMENTS export).
// This module is zero-import and is pasted verbatim into RISC0 guests that resolve only
// _hash.mjs, so the constant is mirrored here rather than imported; _input.selftest.mjs
// pins the two to the same number, and a build where they diverge fails that selftest.
const IJSON_MAX_ELEMENTS = 1000000;

function ok(value) { return { ok: true, value }; }
function refuse(code, detail) { return { ok: false, code, detail: detail === undefined ? '' : String(detail) }; }

// Shared presence gate: undefined and null never reach a typed check as a value.
function gate(v) {
  if (v === undefined) return refuse(REFUSAL.MISSING, 'value is absent');
  if (v === null) return refuse(REFUSAL.NULL, 'value is null');
  return null;
}

function isAbsent(v) { return v === undefined; }

function boundsRefusal(n, opts) {
  if (opts && opts.min !== undefined && n < opts.min) return refuse(REFUSAL.OUT_OF_RANGE, 'below minimum ' + opts.min);
  if (opts && opts.max !== undefined && n > opts.max) return refuse(REFUSAL.OUT_OF_RANGE, 'above maximum ' + opts.max);
  return null;
}

function readSafeInt(v, opts) {
  const g = gate(v); if (g) return g;
  if (typeof v !== 'number') return refuse(REFUSAL.WRONG_TYPE, 'expected a number, got ' + typeof v);
  if (!Number.isFinite(v)) return refuse(REFUSAL.NOT_FINITE, 'not a finite number');
  if (!Number.isSafeInteger(v)) return refuse(REFUSAL.NOT_SAFE_INTEGER, 'not a safe integer');
  const b = boundsRefusal(v, opts); if (b) return b;
  return ok(v);
}

function readFiniteNumber(v, opts) {
  const g = gate(v); if (g) return g;
  if (typeof v !== 'number') return refuse(REFUSAL.WRONG_TYPE, 'expected a number, got ' + typeof v);
  if (!Number.isFinite(v)) return refuse(REFUSAL.NOT_FINITE, 'not a finite number');
  // An integer-valued number beyond 2^53 would make buildArtifact throw, so compute refuses it.
  if (Number.isInteger(v) && !Number.isSafeInteger(v)) return refuse(REFUSAL.UNSAFE_MAGNITUDE, 'integer magnitude beyond 2^53');
  const b = boundsRefusal(v, opts); if (b) return b;
  return ok(v);
}

// Exact membership on the raw string: no trim, no case-fold, no default.
function readEnum(v, allowed) {
  const g = gate(v); if (g) return g;
  if (typeof v !== 'string') return refuse(REFUSAL.WRONG_TYPE, 'expected a string, got ' + typeof v);
  if (!Array.isArray(allowed) || allowed.indexOf(v) === -1) return refuse(REFUSAL.NOT_IN_ENUM, 'not an allowed value');
  return ok(v);
}

function daysInMonth(y, m) {
  if (m === 2) return (y % 4 === 0 && (y % 100 !== 0 || y % 400 === 0)) ? 29 : 28;
  return (m === 4 || m === 6 || m === 9 || m === 11) ? 30 : 31;
}

// Strict YYYY-MM-DD plus the days-in-month and leap rule. 2026-02-31 refuses.
function readCalendarDate(v) {
  const g = gate(v); if (g) return g;
  if (typeof v !== 'string') return refuse(REFUSAL.WRONG_TYPE, 'expected a string, got ' + typeof v);
  const m = /^([0-9]{4})-([0-9]{2})-([0-9]{2})$/.exec(v);
  if (!m) return refuse(REFUSAL.BAD_DATE, 'not YYYY-MM-DD');
  const y = Number(m[1]), mo = Number(m[2]), d = Number(m[3]);
  if (y < 1 || mo < 1 || mo > 12 || d < 1 || d > daysInMonth(y, mo)) return refuse(REFUSAL.BAD_DATE, 'not a calendar date');
  return ok(v);
}

function readString(v, opts) {
  const g = gate(v); if (g) return g;
  if (typeof v !== 'string') return refuse(REFUSAL.WRONG_TYPE, 'expected a string, got ' + typeof v);
  if (opts && opts.maxLen !== undefined && v.length > opts.maxLen) return refuse(REFUSAL.STRING_TOO_LONG, 'longer than ' + opts.maxLen);
  return ok(v);
}

// Own-property lookup only: a prototype name returns undefined, never an inherited value.
function ownKey(obj, k) {
  if (obj === null || (typeof obj !== 'object' && typeof obj !== 'function')) return undefined;
  return Object.prototype.hasOwnProperty.call(obj, k) ? obj[k] : undefined;
}

// Map-backed accumulator: caller-chosen keys such as __proto__, constructor and toString are
// ordinary keys. entries() preserves first-seen order.
function makeAccumulator() {
  const m = new Map();
  return {
    add(k, n) { m.set(k, (m.has(k) ? m.get(k) : 0) + n); },
    set(k, v) { m.set(k, v); },
    get(k) { return m.has(k) ? m.get(k) : undefined; },
    has(k) { return m.has(k); },
    size() { return m.size; },
    entries() { return Array.from(m.entries()); },
  };
}

// refuseIJson covers policy_parameters only, and the output_payload remainder of the hashed
// preimage is covered by the D6 never-throw buildArtifact walk. Returns null when clean,
// else { ok:false, code, detail, path }.
function refuseIJson(value) {
  const stack = [];
  const counter = { n: 0 };
  function walk(v, depth, path) {
    if (depth > IJSON_MAX_DEPTH) return { ok: false, code: REFUSAL.IJSON_TOO_DEEP, detail: 'nesting beyond ' + IJSON_MAX_DEPTH, path };
    if (++counter.n > IJSON_MAX_ELEMENTS) return { ok: false, code: REFUSAL.IJSON_TOO_MANY_VALUES, detail: 'more than ' + IJSON_MAX_ELEMENTS + ' values', path };
    const t = typeof v;
    if (v === null || t === 'string' || t === 'boolean') return null;
    if (t === 'number') {
      if (!Number.isFinite(v)) return { ok: false, code: REFUSAL.IJSON_NON_FINITE, detail: 'non-finite number', path };
      if (Number.isInteger(v) && !Number.isSafeInteger(v)) return { ok: false, code: REFUSAL.IJSON_UNSAFE_INTEGER, detail: 'integer beyond 2^53', path };
      return null;
    }
    if (t !== 'object') return { ok: false, code: REFUSAL.IJSON_UNSUPPORTED_TYPE, detail: t, path };
    if (stack.indexOf(v) !== -1) return { ok: false, code: REFUSAL.IJSON_CYCLE, detail: 'cyclic reference', path };
    stack.push(v);
    let r = null;
    if (Array.isArray(v)) {
      for (let i = 0; i < v.length && !r; i++) r = walk(v[i], depth + 1, path + '[' + i + ']');
    } else {
      const keys = Object.keys(v);
      for (let i = 0; i < keys.length && !r; i++) r = walk(v[keys[i]], depth + 1, path + '.' + keys[i]);
    }
    stack.pop();
    return r;
  }
  return walk(value, 1, '$');
}

return {
  REFUSAL, isAbsent, readSafeInt, readFiniteNumber, readEnum, readCalendarDate, readString,
  ownKey, makeAccumulator, refuseIJson,
};
})();
const { REFUSAL, refuseIJson, readString } = _input;
/* ===== end inlined _input ===== */

// {{TOOL_ID}} — scaffolded by scripts/new-kernel.mjs (KERNEL-SCAFFOLD-1). Fill in:
//   1. compute(pp) below — replace the NOT_IMPLEMENTED throw with real logic.
//   2. chaingraph/kernels/fixtures/{{TOOL_ID}}.fixtures.json — replace the placeholder
//      vector with real golden vectors (name, policy_parameters, output_payload).
//   3. chaingraph/kernels/__proptests__/{{TOOL_ID}}.proptest.mjs — replace the
//      placeholder property with real class-A/B/K properties per FV-PBT-FLOOR-BUILD-SPEC.md.
//   4. chaingraph/graph/nodes/{{TOOL_ID}}.json — replace TODO-CITE / standards_basis and
//      the description once compute() is real.
// Run `node scripts/kernel-preflight.mjs {{TOOL_ID}}` repeatedly while doing all of the
// above — RIDER-KERNEL.md explains why each check exists.
//
// DETERMINISM: compute() must be a PURE function of pp — no Date.now()/Math.random(), no
// network, no filesystem. It runs unmodified inside the QuickJS-ng zkVM guest, which is a
// STRICT SUBSET of a browser/Node global environment: TextEncoder/atob/btoa/URL are ALL
// ABSENT (chaingraph/kernels/check-guest-builtin-safety.mjs enforces this per kernel, over
// every fixture vector, in milliseconds — never discover this after a multi-hour GPU
// prove). If compute() needs UTF-8 bytes, call the pure-JS encoder below instead of
// `new TextEncoder()` — validated byte-identical to TextEncoder.encode() across
// ASCII/2-3-4-byte sequences/surrogate pairs/lone surrogates (22 named + 20,000 fuzz
// cases, 0 mismatches, ART595-ART590-UTF8-FIX-1). Delete this helper if compute() never
// needs it — an unused function is dead weight, not a safety net.
function utf8ToBytes(str) {
  const bytes = [];
  for (let i = 0; i < str.length; i++) {
    let code = str.charCodeAt(i);
    if (code >= 0xd800 && code <= 0xdbff) {
      const next = i + 1 < str.length ? str.charCodeAt(i + 1) : 0;
      if (next >= 0xdc00 && next <= 0xdfff) {
        code = (code - 0xd800) * 0x400 + (next - 0xdc00) + 0x10000;
        i++;
      } else {
        code = 0xfffd; // unpaired high surrogate
      }
    } else if (code >= 0xdc00 && code <= 0xdfff) {
      code = 0xfffd; // lone low surrogate
    }
    if (code < 0x80) {
      bytes.push(code);
    } else if (code < 0x800) {
      bytes.push(0xc0 | (code >> 6), 0x80 | (code & 0x3f));
    } else if (code < 0x10000) {
      bytes.push(0xe0 | (code >> 12), 0x80 | ((code >> 6) & 0x3f), 0x80 | (code & 0x3f));
    } else {
      bytes.push(0xf0 | (code >> 18), 0x80 | ((code >> 12) & 0x3f), 0x80 | ((code >> 6) & 0x3f), 0x80 | (code & 0x3f));
    }
  }
  return Uint8Array.from(bytes);
}
void utf8ToBytes; // keep the helper available without tripping an unused-var lint before compute() calls it

const TOOL_ID = '{{TOOL_ID}}';
const TOOL_VERSION = '1.0.0';

export const meta = {
  tool_id: TOOL_ID, tool_version: TOOL_VERSION,
  mcp_name: '{{MCP_NAME}}',
  mandate_type: '{{MANDATE_TYPE}}', gpu: false,
};

/**
 * compute(pp) — pure decision kernel. Fill this in; delete the NOT_IMPLEMENTED throw.
 * @param {object} pp policy_parameters
 * @returns {{ output_payload: object, compliance_flags: string[] }}
 */
export function compute(pp) {
  // ENTRY CHECK (never coerce, never default): refuse a non-object policy_parameters and any
  // value outside I-JSON with a stated code from _input's REFUSAL table.
  if (pp === undefined) return refused(REFUSAL.MISSING, 'policy_parameters is absent');
  if (pp === null) return refused(REFUSAL.NULL, 'policy_parameters is null');
  if (typeof pp !== 'object' || Array.isArray(pp)) return refused(REFUSAL.WRONG_TYPE, 'policy_parameters must be an object');
  const ij = refuseIJson(pp);
  if (ij) return refused(ij.code, ij.detail + ' at ' + ij.path);
  // SCAFFOLD-STUB (NEW-NODE-SCAFFOLD-FULL-1): a deterministic placeholder shaped to pass the
  // recurring new-node gates from the first commit. Replace the body with real logic and keep
  // the habits it demonstrates:
  //   - typed read: an absent field (=== undefined or null) is the optional case; a present
  //     value of the wrong type is REFUSED by a read* helper, never coerced with String().
  //   - conditional flags: pushed only when a condition holds (check-flags-computed).
  //   - flag mirror: `warnings` is truthy exactly when a conditional flag is present
  //     (AUTHORING-STANDARD.md, flag-mirror doctrine; gate check-flag-mirror).
  let subject = null;
  if (pp.subject != null) {
    const r = readString(pp.subject, { maxLen: 256 });
    if (!r.ok) return refused(r.code, 'subject: ' + r.detail);
    subject = r.value;
  }
  const compliance_flags = [];
  if (subject === null) compliance_flags.push('SUBJECT_ABSENT');
  const warnings = compliance_flags.slice();
  return { output_payload: { subject, warnings }, compliance_flags };
}

// A refusal is a stated output, never a thrown error and never a substituted default.
function refused(code, detail) {
  return { output_payload: { refused: true, refusal_code: code, refusal_detail: detail, warnings: [code] }, compliance_flags: [code] };
}

// Never-throw hash guard: mirrors the _hash.mjs canonicalizer limits (depth 512, 1e6
// values, finite safe numbers, no BigInt) so an unhashable input is refused with a null
// execution_hash and a named hash_refusal, never thrown out of buildArtifact ('Do not
// know how to serialize a BigInt'). Keep the walk in the kernel file, wired through
// buildArtifact exactly as below.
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
