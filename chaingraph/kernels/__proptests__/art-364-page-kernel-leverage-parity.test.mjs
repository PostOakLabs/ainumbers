// Page/kernel parity for the art-364 G-SIB leverage buffer (LEV40: buffer = 50% of the bucket HLA
// requirement). The page inlines computeLeverage(); the kernel is the SSOT. This test extracts
// the page's inline function and the kernel's output for the same inputs and requires equality,
// so a page that reverts to bucket * 0.5 (or drops the fail-closed bucket check) fails here.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, resolve } from 'node:path';
import vm from 'node:vm';
import { compute } from '../art-364-compute-lcr-nsfr-leverage.kernel.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const page = readFileSync(resolve(HERE, '../../art-364-compute-lcr-nsfr-leverage.html'), 'utf8');

const start = page.indexOf('var HLA_RATE_PCT');
const oldStart = page.indexOf('function computeLeverage(');
const from = start >= 0 ? start : oldStart;
const end = page.indexOf('function runCombined', from);
if (from < 0 || end < 0) { console.error('FAIL: cannot locate page computeLeverage'); process.exit(1); }
const ctx = { };
vm.createContext(ctx);
vm.runInContext('function r2(x){return x===null?null:Math.round(x*100)/100;}\n' + page.slice(from, end) + '\nthis.computeLeverage = computeLeverage;', ctx);

const BASE = { cet1_musd: 395, at1_musd: 0, onbs_exposure_musd: 10000, derivative_exposure_musd: 0, sft_exposure_musd: 0, offbs_exposure_musd: 0, other_exposure_musd: 0 };
const sec = { hqla_positions: [{ level: 'l1', amount_musd: 100 }], outflows: [{ balance_musd: 100, rate_pct: 10 }], inflows: [], asf_items: [{ amount_musd: 100, factor_pct: 100 }], rsf_items: [{ amount_musd: 50, factor_pct: 100 }] };
let bad = 0;
for (const b of [0, 1, 2, 3, 4, 5, 6, -1, 2.5]) {
  const lev = { ...BASE, gsib_bucket: b };
  const k = compute({ lcr: { hqla_positions: sec.hqla_positions, outflows: sec.outflows, inflows: sec.inflows }, nsfr: { asf_items: sec.asf_items, rsf_items: sec.rsf_items }, leverage: lev });
  const p = ctx.computeLeverage(lev);
  const kl = k.output_payload.leverage;
  const same = p.gsib_leverage_buffer_pct === kl.gsib_leverage_buffer_pct && p.min_leverage_ratio_pct === kl.min_leverage_ratio_pct && p.leverage_ratio_compliant === kl.leverage_ratio_compliant;
  const flagOk = (p._bucket_invalid === true) === k.compliance_flags.includes('GSIB_BUCKET_INVALID_INDETERMINATE');
  if (!same || !flagOk) { bad++; console.error(`FAIL bucket ${b}: page ${JSON.stringify(p)} kernel ${JSON.stringify(kl)}`); }
}
if (ctx.computeLeverage({ ...BASE, gsib_bucket: 2 }).gsib_leverage_buffer_pct !== 0.75) { bad++; console.error('FAIL: bucket 2 buffer must be 0.75'); }
// Fixture oracle: every vector's compliance_flags must equal what the kernel emits (an empty
// [] on a vector the kernel flags is a stale oracle that hides a flag regression).
const fx = JSON.parse(readFileSync(resolve(HERE, '../fixtures/art-364-compute-lcr-nsfr-leverage.fixtures.json'), 'utf8'));
for (const v of fx.vectors) {
  const got = compute(v.policy_parameters).compliance_flags;
  if (JSON.stringify(got) !== JSON.stringify(v.compliance_flags)) { bad++; console.error(`FAIL fixture ${v.name}: flags ${JSON.stringify(v.compliance_flags)} kernel ${JSON.stringify(got)}`); }
}

// Exercise the page's real button handlers through to the JSON artifact. The DOM shim
// models what a number input exposes: both malformed 'e' and blank have value '', but
// only the former sets badInput. Numeric range/step violations keep their raw values.
const script = page.match(/<script>([\s\S]*?)<\/script>/)[1];
const controls = new Map();
const stub = () => ({ style: {}, classList: { add() {} } });
for (const [, id, value] of page.matchAll(/<input\b[^>]*\bid="([^"]+)"[^>]*\bvalue="([^"]*)"/g)) {
  controls.set(id, { ...stub(), value });
}
for (const [, id, options] of page.matchAll(/<select\b[^>]*\bid="([^"]+)"[^>]*>([\s\S]*?)<\/select>/g)) {
  controls.set(id, { ...stub(), value: options.match(/<option value="([^"]+)" selected>/)[1] });
}
const browser = vm.createContext({
  document: {
    getElementById(id) {
      if (!controls.has(id)) controls.set(id, stub());
      return controls.get(id);
    },
    createElement() { return { click() {} }; },
  },
  crypto: { subtle: { async digest() { return new ArrayBuffer(32); } } },
  TextEncoder, URL, Blob,
});
vm.runInContext(script, browser);
const computeClick = page.match(/<button onclick="([^"]+)">[^<]*Compute LCR/)[1];
const exportClick = page.match(/<button onclick="([^"]+)">Export/)[1];
const formCases = [
  ['-1', '-1', { rangeUnderflow: true }, null],
  ['e', '', { badInput: true }, null],
  ['unknown', 'unknown', {}, null],
  ['2.5', '2.5', { stepMismatch: true }, null],
  ['6', '6', { rangeOverflow: true }, null],
  ['2.0000000000000001', '2.0000000000000001', {}, null],
  ['1e-324', '1e-324', {}, null],
  ['02', '02', {}, null],
  ['0', '0', {}, 0],
  ['1', '1', {}, 1],
  ['2', '2', {}, 2],
  ['3', '3', {}, 3],
  ['4', '4', {}, 4],
  ['5', '5', {}, 5],
];
// Fresh page, bucket control never touched: the selector starts on "Unknown / not selected",
// so Compute/Export must be INDETERMINATE (never a green non-G-SIB pass with bucket 0).
{
  const g = controls.get('gsib');
  if (g.value !== 'unknown') { bad++; console.error('FAIL untouched selector default must be unknown, got ' + g.value); }
  vm.runInContext(computeClick, browser);
  vm.runInContext(exportClick, browser);
  const a = JSON.parse(controls.get('artifactPre').textContent);
  const ok = a.output_payload.verdict === 'INDETERMINATE' && a.policy_parameters.leverage.gsib_bucket === null
    && a.compliance_flags.includes('GSIB_BUCKET_INVALID_INDETERMINATE') && !a.compliance_flags.includes('ALL_THREE_RATIOS_COMPLIANT')
    && controls.get('verdictBox').textContent === 'INDETERMINATE: select 0 for a known non-G-SIB or select an applicable Basel G-SIB bucket (1–5).';
  if (!ok) { bad++; console.error('FAIL untouched fresh page: ' + JSON.stringify(a.compliance_flags) + ' verdict ' + a.output_payload.verdict); }
}
for (const [label, value, violations, expectedBucket] of formCases) {
  Object.assign(controls.get('gsib'), { value, validity: { valid: !Object.keys(violations).length, .../** @type {object} */ (violations) } });
  vm.runInContext(computeClick, browser);
  vm.runInContext(exportClick, browser);
  const artifact = JSON.parse(controls.get('artifactPre').textContent);
  const expectedInput = { ...artifact.policy_parameters.leverage };
  if (expectedBucket === undefined) delete expectedInput.gsib_bucket;
  else expectedInput.gsib_bucket = expectedBucket;
  const expected = compute({ ...artifact.policy_parameters, leverage: expectedInput });
  const matches = JSON.stringify(artifact.compliance_flags) === JSON.stringify(expected.compliance_flags)
    && JSON.stringify(artifact.output_payload.leverage) === JSON.stringify(expected.output_payload.leverage)
    && artifact.output_payload.verdict === expected.output_payload.verdict
    && JSON.stringify(artifact.output_payload.missing_required_fields) === JSON.stringify(expected.output_payload.missing_required_fields)
    && (expectedBucket !== undefined || !Object.hasOwn(artifact.policy_parameters.leverage, 'gsib_bucket'))
    && (expectedBucket === undefined || artifact.policy_parameters.leverage.gsib_bucket === expectedBucket)
    && (expectedBucket !== null || artifact.output_payload.verdict === 'INDETERMINATE');
  if (!matches) {
    bad++;
    console.error(`FAIL form ${label}: flags ${JSON.stringify(artifact.compliance_flags)}, expected ${JSON.stringify(expected.compliance_flags)}; leverage_compliant ${artifact.output_payload.leverage.leverage_ratio_compliant}, expected ${expected.output_payload.leverage.leverage_ratio_compliant}`);
  }
}
// Zero leverage exposure must not earn a compliant verdict: INDETERMINATE through the existing
// INPUT_MISSING_INDETERMINATE path, in the kernel and in the page's Compute/Export.
const EXPO = ['onbs', 'deriv', 'sft', 'offbs', 'other'];
const savedExpo = EXPO.map((id) => controls.get(id).value);
for (const id of EXPO) controls.get(id).value = '0';
Object.assign(controls.get('gsib'), { value: '2', validity: { valid: true } });
vm.runInContext(computeClick, browser);
vm.runInContext(exportClick, browser);
{
  const a = JSON.parse(controls.get('artifactPre').textContent);
  const k = compute(a.policy_parameters);
  const ok = a.output_payload.verdict === 'INDETERMINATE' && a.output_payload.leverage.leverage_ratio_compliant === null
    && a.compliance_flags.includes('INPUT_MISSING_INDETERMINATE') && !a.compliance_flags.includes('ALL_THREE_RATIOS_COMPLIANT')
    && JSON.stringify(a.compliance_flags) === JSON.stringify(k.compliance_flags)
    && JSON.stringify(a.output_payload.missing_required_fields) === JSON.stringify(k.output_payload.missing_required_fields)
    && k.output_payload.verdict === 'INDETERMINATE' && k.output_payload.leverage.leverage_ratio_compliant === null;
  if (!ok) { bad++; console.error('FAIL zero exposure: page ' + JSON.stringify(a.compliance_flags) + ' kernel ' + JSON.stringify(k.compliance_flags)); }
}
EXPO.forEach((id, i) => { controls.get(id).value = savedExpo[i]; });
// Threshold boundary: 3.7499% at bucket 2 (threshold 3.75) fails on the unrounded ratio; 3.75% passes.
for (const [t1, want] of [[374.99, false], [375, true]]) {
  const lev = { ...BASE, cet1_musd: t1, gsib_bucket: 2 };
  const kk = compute({ lcr: { hqla_positions: sec.hqla_positions, outflows: sec.outflows, inflows: sec.inflows }, nsfr: { asf_items: sec.asf_items, rsf_items: sec.rsf_items }, leverage: lev });
  if (kk.output_payload.leverage.leverage_ratio_compliant !== want || ctx.computeLeverage(lev).leverage_ratio_compliant !== want) { bad++; console.error('FAIL threshold boundary tier1 ' + t1); }
}
if (bad) process.exit(1);
console.log(`PASS art-364 page/kernel leverage parity (9 direct buckets, 1 explicit buffer check, ${fx.vectors.length} fixture flag oracles, ${formCases.length} Compute/Export form cases, zero exposure, threshold boundary)`);
