// art-757 vintage-label / copy pin (PR-3598 audit cure). Fails on the pre-cure head:
// stale 2024 banner notes, CES not expanded, proof text contradicting the receipt.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import assert from 'node:assert/strict';

const here = dirname(fileURLToPath(import.meta.url));
const ID = 'art-757-dual-career-household-optimizer';
const EXPECTED = 'BLS CES 2025 · ChildCare Aware of America 2025';

const kernel = await import(`../chaingraph/kernels/${ID}.kernel.mjs`);
assert.equal(kernel.DATA_VINTAGE_LABEL, EXPECTED, 'kernel DATA_VINTAGE_LABEL pinned');

const html = readFileSync(join(here, '..', 'chaingraph', `${ID}.html`), 'utf8');
const m = html.match(/const DATA_VINTAGE_LABEL = "([^"]*)"/);
assert.ok(m, 'page declares DATA_VINTAGE_LABEL');
assert.equal(m[1], EXPECTED, 'page DATA_VINTAGE_LABEL matches kernel');

assert.ok(html.includes('Current Employment Statistics'), 'CES is expanded on the page');
assert.ok(!/Data: BLS CES 2024/.test(html), 'stale 2024 banner note removed');
assert.ok(!/price-landscape24/.test(html), 'stale CCA-2024 note removed');

const hasReceipt = html.includes('Proof status: verified');
if (hasReceipt) {
  assert.ok(!/No formal correctness proof has been produced/.test(html),
    'proof-status text must not contradict the attached zk receipt');
  assert.ok(/zk receipt bound to this kernel/.test(html), 'proof-status text names the receipt');
}
console.log('art-757 vintage-label test: PASS');
