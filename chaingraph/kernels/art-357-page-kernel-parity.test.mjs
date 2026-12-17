// @ts-nocheck — plain CLI gate script, only swept into tsc --checkJs because it lives under chaingraph/kernels/.
// art-357 page <-> kernel parity + flag assertions (PR #3690 audit cure).
// RED on the pre-cure head: the page's inline compute() still carried the superseded
// risk-weight table and a flat 12% / 9% operational-risk coefficient while only its
// kernel-digest stamp had been restamped. GREEN once the inline compute matches the kernel.
// Run: node chaingraph/kernels/art-357-page-kernel-parity.test.mjs
import fs from 'node:fs';
import vm from 'node:vm';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { compute } from './art-357-basel-2023-vs-2026-capital-delta-comparator.kernel.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const ID = 'art-357-basel-2023-vs-2026-capital-delta-comparator';
const html = fs.readFileSync(process.argv[2] || path.join(here, '..', ID + '.html'), 'utf8');
const fixtures = JSON.parse(fs.readFileSync(path.join(here, 'fixtures', ID + '.fixtures.json'), 'utf8'));
const manifest = JSON.parse(fs.readFileSync(path.join(here, '..', '..', 'manifests', ID + '.manifest.json'), 'utf8'));

// Inline script text from the constants block through the end of complianceFlags().
const start = html.indexOf('var CONSTANTS_VERSION');
const end = html.indexOf('function cgCanon');
if (start < 0 || end < 0) { console.error('FAIL: cannot locate page compute block'); process.exit(1); }
const ctx = vm.createContext({});
vm.runInContext(html.slice(start, end) + '\nthis.compute = compute; this.complianceFlags = typeof complianceFlags === "function" ? complianceFlags : function () { return ["PAGE_HAS_NO_COMPLIANCE_FLAGS"]; };', ctx);

let failures = 0;
const fail = (m) => { failures++; console.error('FAIL: ' + m); };

for (const v of fixtures.vectors) {
  const k = compute(v.policy_parameters);
  const pageOut = ctx.compute(JSON.parse(JSON.stringify(v.policy_parameters)));
  if (JSON.stringify(pageOut) !== JSON.stringify(k.output_payload)) fail(v.name + ': page output_payload != kernel output_payload');
  const pageFlags = ctx.complianceFlags(pageOut);
  if (JSON.stringify(pageFlags) !== JSON.stringify(k.compliance_flags)) fail(v.name + ': page flags != kernel flags');
  if (v.expected_compliance_flags && JSON.stringify(k.compliance_flags) !== JSON.stringify(v.expected_compliance_flags)) fail(v.name + ': kernel flags != expected_compliance_flags');
}

const need = ['high_ltv_mortgage_band_90_100', 'business_indicator_above_30bn_top_tier'];
for (const n of need) if (!fixtures.vectors.some((v) => v.name === n && Array.isArray(v.expected_compliance_flags))) fail('missing flag-asserting vector ' + n);

// Manifest types: numeric money fields are numbers, not integers; business_indicator is typed.
const bi = manifest.input_schema.properties.business_indicator;
if (!bi || bi.type !== 'number') fail('manifest input_schema.business_indicator.type must be number');
const mbi = manifest.mcp_tool_definition.inputSchema.properties.business_indicator;
if (!mbi || mbi.type !== 'number') fail('manifest mcp_tool_definition business_indicator.type must be number');
const outp = manifest.output_schema.properties;
for (const f of ['business_indicator', 'credit_rwa_2023', 'credit_rwa_2026', 'op_capital_2023', 'op_capital_2026', 'op_rwa_2023', 'op_rwa_2026', 'total_rwa_2023', 'total_rwa_2026', 'total_capital_2023', 'total_capital_2026', 'delta_rwa', 'delta_capital']) {
  if (!outp[f] || outp[f].type !== 'number') fail('manifest output_schema.' + f + '.type must be number (kernel emits non-integers)');
}
const items = outp.portfolio_summary.items.properties;
for (const f of ['amount', 'rwa_2023', 'rwa_2026']) if (items[f].type !== 'number') fail('manifest portfolio_summary.' + f + ' must be number');

if (failures) { console.error(failures + ' failure(s)'); process.exit(1); }
console.log('art-357 page/kernel parity + flags + manifest types: PASS (' + fixtures.vectors.length + ' vectors)');
