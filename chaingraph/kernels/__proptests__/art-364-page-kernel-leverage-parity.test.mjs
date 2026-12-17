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
if (bad) process.exit(1);
console.log('PASS art-364 page/kernel leverage parity (buckets 0-5, 6, -1, 2.5)');
