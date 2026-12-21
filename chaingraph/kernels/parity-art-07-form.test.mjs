// @ts-nocheck
// parity-art-07-form.test.mjs
// Paired form test for art-07: runs the page's REAL computeBaselDelta() (control reads included)
// against a stub DOM whose controls expose value + valueAsNumber like <input type=number|range>.
// Cases: blank, valid override, pre-start year, 0% IRB, fractional year, exponent-form year.
// Run: node chaingraph/kernels/parity-art-07-form.test.mjs [--rev <git-sha>]  (--rev reads the page from that commit)
import { readFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const here = path.dirname(fileURLToPath(import.meta.url));
const pageRel = 'chaingraph/art-07-basel31-reporting-delta-calculator.html';
const revIdx = process.argv.indexOf('--rev');
// GIT-ENV-EXEMPT: read-only git show of an explicit -C path in a manual red-check, never run under a hook
const html = revIdx > 0
  ? execFileSync('git', ['-C', path.join(here, '..', '..'), 'show', `${process.argv[revIdx + 1]}:${pageRel}`], { encoding: 'utf8', maxBuffer: 1 << 26 })
  : readFileSync(path.join(here, '..', 'art-07-basel31-reporting-delta-calculator.html'), 'utf8');

const a = html.indexOf('/* PARITY-CORE:BEGIN */');
const b = html.indexOf('/* PARITY-CORE:END */');
const f0 = html.indexOf('async function computeBaselDelta()');
const f1 = html.indexOf('/* ─', f0);
if (a < 0 || b < a || f0 < 0 || f1 < f0) { console.error('FAIL: page markers not found'); process.exit(1); }
const coreSrc = html.slice(a, b);
const fnSrc = html.slice(f0, f1);

let failures = 0;
const fail = (m) => { failures++; console.error('FAIL: ' + m); };

// A control as the browser exposes it: type=number/range valueAsNumber is NaN when blank.
const ctl = (value) => ({
  value: String(value),
  get valueAsNumber() { return String(value).trim() === '' ? NaN : Number(value); },
  style: {}, textContent: '', disabled: false, classList: { add() {}, remove() {} },
});

async function run(over) {
  const vals = {
    portfolioPreset: 'retail_bank', totalExposure: '50', tier1CapPct: '4.5', irbCoverage: '65', irbDensity: '0.22',
    floorFactor: '', floorJurisdiction: '', reportingYear: '', ...over,
  };
  const els = {};
  const doc = { getElementById: (id) => (els[id] ??= ctl(id in vals ? vals[id] : '')) };
  const factory = new Function('document', 'sha256', 'renderResults', 'round2', coreSrc + `
    let _calcResult = null, _artifact = null;
    ${fnSrc}
    return { run: computeBaselDelta, get calc() { return _calcResult; }, get artifact() { return _artifact; } };`);
  const h = factory(doc, async () => 'hash', () => {}, (x) => Math.round(x * 100) / 100);
  await h.run();
  return { calc: h.calc, input: h.artifact.policy_parameters.input_parameters };
}

const cases = [
  ['blank', {}, (r) => !('output_floor_factor' in r.input) && !('output_floor_jurisdiction' in r.input) && !('reporting_year' in r.input) && r.calc.floorFactor === null && r.calc.floorBinds === false],
  ['valid override .725', { floorFactor: '0.725' }, (r) => r.input.output_floor_factor === 0.725 && r.calc.floorBinds === true],
  ['pre-start year (uk_pra 2026)', { floorJurisdiction: 'uk_pra', reportingYear: '2026' }, (r) => r.input.reporting_year === 2026 && r.calc.floorFactor === null && r.calc.floorBinds === false],
  ['0% IRB (override .725)', { irbCoverage: '0', floorFactor: '0.725' }, (r) => r.input.irb_coverage_pct === 0 && r.calc.floorBinds === false && Math.abs(r.calc.totalBasel31SA_RWA - 21.95) < 0.0005],
  ['fractional year 2027.5 (uk_pra)', { floorJurisdiction: 'uk_pra', reportingYear: '2027.5' }, (r) => !('reporting_year' in r.input) && r.calc.floorFactor === null],
  ['invalid factor 1.25 (uk_pra 2027)', { floorFactor: '1.25', floorJurisdiction: 'uk_pra', reportingYear: '2027' }, (r) => !('output_floor_factor' in r.input) && r.input.output_floor_jurisdiction === 'uk_pra' && r.input.reporting_year === 2027 && r.calc.floorFactor === 0.6],
  ['exponent-form year 2.030e3 (eu_crr3)', { floorJurisdiction: 'eu_crr3', reportingYear: '2.030e3' }, (r) => r.input.reporting_year === 2030 && r.calc.floorFactor === 0.725 && r.calc.floorBinds === true],
];
for (const [name, over, ok] of cases) {
  const r = await run(over);
  if (!ok(r)) fail(`${name}: input ${JSON.stringify(r.input)} factor ${r.calc.floorFactor} binds ${r.calc.floorBinds} rwa ${r.calc.totalBasel31SA_RWA}`);
}

if (failures) { console.error(`parity-art-07-form: ${failures} failure(s)`); process.exit(1); }
console.log(`parity-art-07-form: OK (${cases.length} form cases)`);
