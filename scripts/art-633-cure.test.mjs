// PR-3637 audit cure test (art-633 ASC 280 reportable segment tester).
// RED on the old head: manifest carried internal pointers, and the page form passed the
// strings 'true'/'false'/'null' to a kernel that only accepts booleans, so every answered
// aggregation criterion was silently read as unanswered.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const rd = (p) => fs.readFileSync(path.join(root, p), 'utf8');
let failed = 0;
function check(name, ok, detail) {
  if (!ok) { failed++; console.error('FAIL ' + name + (detail ? ': ' + detail : '')); }
  else console.log('ok   ' + name);
}

const ID = 'art-633-asc280-reportable-segment-tester';

// 1. no internal research/ or board/ pointer in the published manifest, graph node or page
for (const p of [`manifests/${ID}.manifest.json`, `chaingraph/graph/nodes/${ID}.json`, `chaingraph/${ID}.html`]) {
  check('no internal path in ' + p, !/(^|[^a-z])(research|board)\//.test(rd(p)));
}

// 2. page links the Update publicly
check('page links ASU 2023-07', rd(`chaingraph/${ID}.html`).includes('https://storage.fasb.org/ASU%202023-07.pdf'));

// 3. page getAgg converts select strings to booleans/null before the kernel sees them
const html = rd(`chaingraph/${ID}.html`);
const m = html.match(/function getAgg\(\)\{[^\n]*\}/);
check('getAgg found', !!m);
const AGG_KEYS = ['aggregation_similar_products_services', 'aggregation_similar_production_processes',
  'aggregation_similar_customer_type', 'aggregation_similar_distribution_methods', 'aggregation_similar_regulatory_environment'];
if (m) {
  for (const [sel, want] of [['true', true], ['false', false], ['null', null]]) {
    const document = { getElementById: () => ({ value: sel }) };
    const AGG_KEYS_ARR = AGG_KEYS.map((k) => [k]);
    const getAgg = new Function('document', 'AGG_KEYS', m[0] + '; return getAgg();');
    const out = getAgg(document, AGG_KEYS_ARR);
    check(`getAgg maps select '${sel}'`, AGG_KEYS.every((k) => out[k] === want), JSON.stringify(out));
  }
}

// 4. fixture flags: every vector's kernel flags are non-empty and agree with its payload
const k = await import(pathToFileURL(path.join(root, `chaingraph/kernels/${ID}.kernel.mjs`)).href);
const fx = JSON.parse(rd(`chaingraph/kernels/fixtures/${ID}.fixtures.json`));
for (const v of fx.vectors) {
  const r = k.compute(v.policy_parameters);
  const flags = r.compliance_flags;
  const rep = v.output_payload.is_reportable_by_quantitative_threshold;
  check('flags ' + v.name,
    Array.isArray(flags) &&
      flags.includes('SEGMENT_REPORTABLE_BY_QUANTITATIVE_THRESHOLD') === rep &&
      JSON.stringify(r.output_payload) === JSON.stringify(v.output_payload),
    JSON.stringify(flags));
}

process.exit(failed ? 1 : 0);
