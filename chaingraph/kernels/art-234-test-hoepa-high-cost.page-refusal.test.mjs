// @ts-nocheck — plain CLI test; lives under chaingraph/kernels/ like golden-parity.test.mjs.
//
// art-234 PAGE REFUSAL ORACLE. Runs the page's own runHoepa() in a stubbed DOM for every
// year_not_in_table fixture vector and asserts, against the kernel fixture:
//   1. compliance_flags equals the fixture's flags exactly (['LOOKUP_YEAR_UNAVAILABLE']);
//   2. the refusal payload equals the fixture's output_payload, string for string;
//   3. pp.year records the caller's raw year (a non-numeric "abc" stays "abc", not 2026/NaN/null).
// Reverting the page refusal fix (flags dropped, payload drifted, or pp.year coerced) fails here.
//
// Run: node chaingraph/kernels/art-234-test-hoepa-high-cost.page-refusal.test.mjs

import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';
import vm from 'node:vm';

const here = path.dirname(fileURLToPath(import.meta.url));
const pagePath = path.join(here, '..', 'art-234-test-hoepa-high-cost.html');
const fixturePath = path.join(here, 'fixtures', 'art-234-test-hoepa-high-cost.fixtures.json');

const html = readFileSync(pagePath, 'utf8');
const scripts = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map((m) => m[1]);
if (scripts.length === 0) { console.error('✗ art-234 page-refusal: no inline <script> found'); process.exit(1); }
const code = scripts[scripts.length - 1];

const fixtures = JSON.parse(readFileSync(fixturePath, 'utf8'));
const refusals = fixtures.vectors.filter((v) => v.output_payload && v.output_payload.error === 'year_not_in_table');

// Raw year string as a user would type it; "abc" is the non-numeric case the fixture pins.
function rawYear(vec) { return vec.policy_parameters.year === undefined ? '' : String(vec.policy_parameters.year); }

function runPage(vec) {
  const pp = vec.policy_parameters;
  const values = {
    aprPct: pp.apr_pct, aporPct: pp.apor_pct, lienType: pp.lien_type, loanAmount: pp.loan_amount,
    pointsFees: pp.points_and_fees, year: rawYear(vec), ppMonths: pp.prepayment_penalty_period_months,
    ppPct: pp.prepayment_penalty_pct,
  };
  const checks = { isSmallDwelling: pp.is_small_dwelling, hasPpPenalty: pp.has_prepayment_penalty };
  const els = {};
  const el = (id) => els[id] || (els[id] = {
    value: values[id] !== undefined ? String(values[id]) : '',
    checked: !!checks[id],
    style: {}, textContent: '', innerHTML: '', className: '',
    classList: { add() {}, remove() {}, toggle() {}, contains() { return false; } },
    addEventListener() {}, removeEventListener() {}, setAttribute() {}, appendChild() {},
    querySelector() { return el('_q'); }, querySelectorAll() { return []; },
  });
  const ctx = vm.createContext({
    document: { getElementById: el, querySelector: () => el('_q'), querySelectorAll: () => [], addEventListener() {}, createElement: () => el('_c'), body: el('_body') },
    window: {}, console, Math, Number, Object, Array, JSON, String, Date,
    crypto: { subtle: { digest: async () => new ArrayBuffer(32) } }, TextEncoder, Uint8Array,
    navigator: {}, setTimeout, clearTimeout,
  });
  ctx.window = ctx;
  vm.runInContext(code, ctx, { filename: 'art-234 page script' });
  vm.runInContext('runHoepa()', ctx);
  return vm.runInContext('_lastResult', ctx);
}

const failures = [];
for (const vec of refusals) {
  let res;
  try { res = runPage(vec); } catch (e) { failures.push(`${vec.name}: page threw ${e.message}`); continue; }
  if (!res) { failures.push(`${vec.name}: page produced no _lastResult`); continue; }
  const wantFlags = JSON.stringify(vec.compliance_flags);
  if (JSON.stringify(res.compliance_flags) !== wantFlags) failures.push(`${vec.name}: compliance_flags ${JSON.stringify(res.compliance_flags)} != ${wantFlags}`);
  const wantPayload = JSON.stringify(vec.output_payload);
  const gotPayload = JSON.stringify(res.output_payload);
  if (gotPayload !== wantPayload) failures.push(`${vec.name}: output_payload ${gotPayload} != ${wantPayload}`);
  const wantYear = vec.policy_parameters.year;
  if (res.pp.year !== wantYear) failures.push(`${vec.name}: pp.year ${JSON.stringify(res.pp.year)} != caller's raw year ${JSON.stringify(wantYear)}`);
}
if (!refusals.some((v) => v.policy_parameters.year === 'abc')) failures.push('no "abc" refusal fixture vector present');
if (refusals.length < 4) failures.push(`expected at least 4 refusal vectors (2027, 2019, 2031, abc), found ${refusals.length}`);

if (failures.length) {
  console.error(`✗ art-234 page refusal oracle FAIL (${failures.length}):`);
  for (const f of failures) console.error('  - ' + f);
  process.exit(1);
}
console.log(`✓ art-234 page refusal oracle clean — ${refusals.length} refusal vector(s): flags, payload and raw pp.year match the kernel fixture.`);
process.exit(0);
