#!/usr/bin/env node
// check-retired-ap2-version.test.mjs — paired fixture proof for
// check-retired-ap2-version.mjs (GATE-SELFTEST-META-1 / SO #34 mutation discipline).
//
// Drives the exported lineHits() on in-memory fixtures — never touches the real
// kernels/manifests/exporters trees — proving the checker CAN go red on an
// ap2_version EMIT shape, stays green on the sanctioned shapes (property reads,
// field lists, descriptors, prose), and that `chaingraph_version` (the sole legal
// envelope version) never trips it. The emit-shape-vs-mention distinction is the
// gate's load-bearing premise (art-17's validator is lawful tolerance code).
//
// Usage: node scripts/check-retired-ap2-version.test.mjs
// Exit 0 = every assertion passed. Exit 1 = a fixture assertion failed.

import { lineHits, fileHits, EMIT_SHAPE } from './check-retired-ap2-version.mjs';

let failures = 0;
function assert(cond, msg) {
  if (!cond) { failures++; console.log(`✗ ${msg}`); }
  else console.log(`✓ ${msg}`);
}

// ── RED: an ap2_version emit-shape trips the gate ────────────────────────
assert(lineHits(`const m={ap2_version:"1.0",mandate_id:"x"};`), 'RED: bare-JS object-key emit (ap2_version:"1.0") trips the gate');
assert(lineHits(`ap2_version:'1.0',`), 'RED: single-quoted JS object-key emit trips the gate');
assert(lineHits(`"ap2_version": "1.0"`), 'RED: JSON quoted-key emit trips the gate');
console.log('  [quotable] RED   — lineHits(`const m={ap2_version:"1.0",...}`) => true (an envelope emit)');

// ── GREEN: sanctioned shapes pass — mention is not emission ─────────────
assert(!lineHits(`if (obj.ap2_version === '1.0.0') {`), 'GREEN: a validator PROPERTY READ (art-17 tolerance code) passes');
assert(!lineHits(`required_fields: ['ap2_version', 'mandate_id', 'issued_at'],`), 'GREEN: a required-fields LIST MEMBER passes (comma, not colon)');
assert(!lineHits(`{field:'ap2_version',required:false, type:'string'},`), 'GREEN: a field DESCRIPTOR passes');
assert(!lineHits(`versionRow.detail = 'ap2_version must be "1.0" (string), not "1.0.0".';`), 'GREEN: a validator MESSAGE STRING passes');
assert(!lineHits(`chaingraph_version:'0.4.0',`), 'GREEN: chaingraph_version — the sole legal envelope version — passes');
console.log('  [quotable] GREEN — lineHits(`if (obj.ap2_version === ...`) => false (mention/tolerance, not emission)');

// ── CONTROLS ─────────────────────────────────────────────────────────────
assert(EMIT_SHAPE.source === "['\"]?ap2_version['\"]?\\s*:", 'CONTROL: the emit-shape regex is exactly the quoted-or-bare object-key form');
assert(lineHits(`const row={ 'ap2_version' : "1.0" }`), 'CONTROL: spaced JSON spelling also trips (whitespace tolerance)');

// ── input_example scope (AP2-TOMBSTONE-GATE-SCOPE-FIX-1) ─────────────────
// Fixture: art-17's manifest shape (input_example = a Policy Mandate under validation).
const art17Example = {
  payload: {
    ap2_version: '1.0', mandate_id: 'google-ap2-mandate-builder-2026-07-31T00-00-00',
    issued_at: '2026-07-31T00:00:00Z', jurisdiction: ['BR', 'US'],
    payload: { vdc_type: 'CheckoutMandate' }, audit_metadata: { deterministic_run: true },
  },
};
const mk = (extra) => JSON.stringify({
  tool_id: 'art-17-ap2-mcp-policy-validator', version: '1.0.0',
  input_schema: { type: 'object' },
  input_example: art17Example,
  output_example: { compliance_score: 93, field_results: [{ field: 'ap2_version', status: 'PASS' }] },
  example_execution_hash: 'c71da85a',
  ...extra,
}, null, 2);

const base = mk({});
assert(base.split('\n').some(lineHits), 'CONTROL: unpatched per-line scan DOES flag the input_example ap2_version line (the original red)');
assert(fileHits(base, true).length === 0, '(i) GREEN: manifest input_example payload carrying ap2_version passes');
assert(fileHits(base, false).length > 0, 'CONTROL: same text in a non-manifest surface (kernel/exporter) still fails');
assert(fileHits(mk({ ap2_version: '1.0' }), true).length === 1, '(iii) RED: top-level ap2_version key in a manifest still fails');
assert(fileHits(mk({ output_example: { ap2_version: '1.0', compliance_score: 1 } }), true).length === 1, '(iii) RED: ap2_version in output_example envelope still fails');
assert(fileHits(mk({ input_schema: { properties: { ap2_version: { type: 'string' } } } }), true).length === 1, '(iii) RED: ap2_version key in input_schema (outside input_example) still fails');
assert(fileHits(mk({ input_example: { payload: { x: 1 } }, output_example: { a: 1 }, zz: { "ap2_version": "1.0" } }), true).length === 1, '(iii) RED: key AFTER a clean input_example still fails (range ends at the value close)');
assert(fileHits(`const env={ap2_version:'1.0'};`, false).length === 1, '(ii) RED: emitted envelope literal in a kernel/exporter still fails');
assert(fileHits(`{ "ap2_version": "1.0"`, true).length === 1, 'CONTROL: unparseable manifest gets no exemption');
assert(fileHits(mk({ input_example: { note: 'brace } " in string', payload: { ap2_version: '1.0' } } }), true).length === 0, 'GREEN: braces/quotes inside strings do not confuse the range walk');

// ── shared-line / minified fixtures (AUDIT-CURE: line-granular exemption was fail-open) ──
const minIn = { payload: { ap2_version: '1.0' } };
assert(fileHits(JSON.stringify({ input_example: minIn }), true).length === 0, 'GREEN: minified manifest, ap2_version only inside input_example, passes');
assert(fileHits(JSON.stringify({ input_example: minIn, output_example: { ap2_version: '1.0' } }), true).length === 1, 'RED: minified single-line manifest, emit in output_example on the SAME line as input_example, fails');
assert(fileHits(JSON.stringify({ output_example: { ap2_version: '1.0' }, input_example: minIn }), true).length === 1, 'RED: minified, emit BEFORE input_example on the same line, fails');
assert(fileHits('{"input_example":{"a":1},\n"x":{"ap2_version":"1.0"}}', true).length === 1, 'RED: emit on the line where input_example closes (shared closing line) fails');
assert(fileHits('{"input_example":{\n"ap2_version":"1.0"},"output_example":{"ap2_version":"1.0"}}', true).length === 1, 'RED: emit on the shared closing line after input_example fails; the inside one is exempt');

if (failures) {
  console.error(`\n✗ check-retired-ap2-version.test.mjs: ${failures} assertion(s) failed.`);
  process.exit(1);
}
console.log('\n✓ check-retired-ap2-version.test.mjs: all fixture assertions passed (RED and GREEN both proven).');
