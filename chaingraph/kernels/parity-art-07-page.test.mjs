// @ts-nocheck
// parity-art-07-page.test.mjs
// Page vs kernel parity for art-07 (Basel 3.1 reporting delta). The page core between the
// PARITY-CORE markers is evaluated here without a DOM and checked against:
//   1. the kernel's dated output-floor factor + source for every (schedule, year) cell,
//   2. the kernel's floor flag for the same inputs,
//   3. the single-floor-on-total rule: final = max(U, x * S), never a per-class floor,
//   4. pinned numbers for the default retail case (U 15.138, S 21.95).
// Run: node chaingraph/kernels/parity-art-07-page.test.mjs
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';
import { compute } from './art-07-basel31-reporting-delta-calculator.kernel.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const html = readFileSync(path.join(here, '..', 'art-07-basel31-reporting-delta-calculator.html'), 'utf8');
const a = html.indexOf('/* PARITY-CORE:BEGIN */');
const b = html.indexOf('/* PARITY-CORE:END */');
if (a < 0 || b < a) { console.error('FAIL: PARITY-CORE markers not found in the page'); process.exit(1); }
const { baselCore, resolveOutputFloor, PRESETS } = new Function(
  html.slice(a, b) + '\nreturn { baselCore, resolveOutputFloor, PRESETS };'
)();

let failures = 0;
const fail = (m) => { failures++; console.error('FAIL: ' + m); };
const near = (x, y, tol = 0.0005) => Math.abs(x - y) <= tol;

// 1 + 2: factor/source/flag parity with the kernel across the dated schedules.
const SCHEDULES = ['eu_crr3', 'bcbs', 'uk_pra'];
let cells = 0;
for (const j of SCHEDULES) {
  for (let year = 2022; year <= 2032; year++) {
    cells++;
    const pageFl = resolveOutputFloor(null, j, year);
    const k = compute({ preset: 'wholesale_bank', output_floor_jurisdiction: j, reporting_year: year });
    if (pageFl.factor !== k.output_floor_factor || pageFl.source !== k.output_floor_source) {
      fail(`${j} ${year}: page ${pageFl.factor}/${pageFl.source} vs kernel ${k.output_floor_factor}/${k.output_floor_source}`);
    }
  }
}
for (const declared of [0.5, 0.725, 1, 0, 1.5, -1, NaN]) {
  cells++;
  const pageFl = resolveOutputFloor(declared, 'uk_pra', 2027);
  const k = compute({ preset: 'wholesale_bank', output_floor_factor: declared, output_floor_jurisdiction: 'uk_pra', reporting_year: 2027 });
  if (pageFl.factor !== k.output_floor_factor || pageFl.source !== k.output_floor_source) {
    fail(`declared ${declared}: page ${pageFl.factor}/${pageFl.source} vs kernel ${k.output_floor_factor}/${k.output_floor_source}`);
  }
}

// 3 + 4: default retail case plus five vectors.
const base = { weights: PRESETS.retail_bank, totalExposureBn: 50, tier1CapPct: 0.045, irbCovPct: 0.65, irbDensity: 0.22,
  floorFactor: null, floorJurisdiction: null, reportingYear: null };
const vectors = [
  ['default retail, no factor', {}, 15.138, false, 'OUTPUT_FLOOR_FACTOR_NOT_DECLARED'],
  ['default retail, factor 0.725', { floorFactor: 0.725 }, 15.914, true, 'OUTPUT_FLOOR_BINDING'],
  ['uk_pra 2027 (x 0.60): floor below U, not binding', { floorJurisdiction: 'uk_pra', reportingYear: 2027 }, 15.138, false, 'OUTPUT_FLOOR_NOT_BINDING'],
  ['eu_crr3 2030 (x 0.725)', { floorJurisdiction: 'eu_crr3', reportingYear: 2030 }, 15.914, true, 'OUTPUT_FLOOR_BINDING'],
  ['uk_pra 2026: pre-start year, no factor, not floored', { floorJurisdiction: 'uk_pra', reportingYear: 2026 }, 15.138, false, 'OUTPUT_FLOOR_FACTOR_NOT_DECLARED'],
  ['pure SA (irb 0), factor 0.725: no floor flag path', { irbCovPct: 0, floorFactor: 0.725 }, 50 * (0.70 * 0.30 + 0.15 * 0.85 + 0.03 * 0.85 + 0.10 * 0.75 + 0.02 * 0.05), false, 'OUTPUT_FLOOR_NOT_BINDING'],
];
for (const [name, over, wantFinal, wantBind, wantFlag] of vectors) {
  const r = baselCore({ ...base, ...over });
  if (!near(r.finalRWA, wantFinal)) fail(`${name}: final RWA ${r.finalRWA.toFixed(4)} != ${wantFinal}`);
  if (r.floorBinds !== wantBind) fail(`${name}: binding ${r.floorBinds} != ${wantBind}`);
  if (r.floorFlag !== wantFlag) fail(`${name}: flag ${r.floorFlag} != ${wantFlag}`);
  // single floor on the total: final is exactly max(U, x*S) when floored, else U
  const expect = r.floorBinds ? r.standardised * r.floorFactor : r.unfloored;
  if (!near(r.finalRWA, expect, 1e-9)) fail(`${name}: final != single floor on total`);
  // never summing class maxima: final cannot exceed max(U, x*S)
  if (r.floorFactor !== null && r.finalRWA > Math.max(r.unfloored, r.standardised * r.floorFactor) + 1e-9) fail(`${name}: exceeds single floor`);
}
const d = baselCore(base);
if (!near(d.unfloored, 15.138, 0.0005) || !near(d.standardised, 21.95, 0.0005)) {
  fail(`default retail U/S ${d.unfloored.toFixed(4)}/${d.standardised.toFixed(4)} != 15.138/21.95`);
}

if (failures) { console.error(`parity-art-07-page: ${failures} failure(s)`); process.exit(1); }
console.log(`parity-art-07-page: OK (${cells} schedule cells, ${vectors.length} vectors)`);
