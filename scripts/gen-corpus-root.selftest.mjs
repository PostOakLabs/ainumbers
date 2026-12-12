#!/usr/bin/env node
// Selftest for gen-corpus-root.mjs: determinism, one-byte sensitivity, order independence,
// class selection, and equivalence with the anchor-suite RFC 6962 implementation (pinned roots).
import { createHash } from 'node:crypto';
import assert from 'node:assert/strict';
import { computeCorpusRoot, merkleRootOfDigests, classOf } from './gen-corpus-root.mjs';

// Roots produced by anchor-suite public/lib/merkle.mjs (commit 44b546483165d1cb1b68bf35b8352169ae0d0f02):
// n=1 mth([leafHash(d0)]); n=2 and n=7 buildMerkleBatch(digests).rootHex. digest i = sha256('corpus-root-vector-' + i).
const VECTORS = {
  1: 'ae4f2352bf03719051bb4675bfcc71b940a0c380ea441207fdac8897a61032a1',
  2: 'd80e150135c0ca1353f4e29b75ba90cdbf8d3dc4a3550493588a94cc75566dd8',
  7: 'cd84fcd1ef9d72d594a239e6ebd8f0128ef383156a462d706cb24f2f69a39a08',
};
for (const [n, want] of Object.entries(VECTORS)) {
  const ds = Array.from({ length: Number(n) }, (_, i) => createHash('sha256').update('corpus-root-vector-' + i).digest());
  assert.equal(merkleRootOfDigests(ds).toString('hex'), want, `equivalence vector n=${n}`);
}

const entries = [
  { path: 'chaingraph/receipt-bundles/index.json', bytes: Buffer.from('{"a":1}') },
  { path: 'chaingraph/receipt-bundles/art-1.json', bytes: Buffer.from('{"b":2}') },
  { path: 'chaingraph/graph/nodes/1-x.json', bytes: Buffer.from('{"n":1}') },
  { path: 'chaingraph/graph/chains/c.json', bytes: Buffer.from('{"c":1}') },
  { path: 'chaingraph/kernels/fixtures/compute-proof/art-1.receipt.json', bytes: Buffer.from('{"r":1}') },
  { path: 'registry/lineage/checkpoint', bytes: Buffer.from('cp') },
  { path: 'registry/lineage/tile/0/000', bytes: Buffer.from('t') },
  { path: 'README.md', bytes: Buffer.from('ignored') },
];

const r1 = computeCorpusRoot(entries);
const r2 = computeCorpusRoot(entries);
assert.deepEqual(r1, r2, 'determinism');
assert.equal(r1.count, 7, 'only corpus classes are leaves');
assert.deepEqual(r1.classes, { 'receipt-bundles': 2, 'graph-shards': 1, 'node-artifacts': 1, 'compute-proof-receipts': 1, 'lineage-checkpoint': 2 });
assert.deepEqual(r1.leaves.map((l) => l.path), [...r1.leaves.map((l) => l.path)].sort(), 'leaves sorted');

assert.equal(computeCorpusRoot([...entries].reverse()).root, r1.root, 'order independence');

const flipped = entries.map((e) => ({ ...e }));
flipped[2].bytes = Buffer.from('{"n":2}');
assert.notEqual(computeCorpusRoot(flipped).root, r1.root, 'one-byte change moves the root');

const renamed = entries.map((e) => ({ ...e }));
renamed[2].path = 'chaingraph/graph/nodes/1-y.json';
assert.notEqual(computeCorpusRoot(renamed).root, r1.root, 'path is part of the leaf');

assert.equal(classOf('chaingraph/receipt-bundles/sub/x.json'), null, 'no nested bundle paths');
assert.throws(() => computeCorpusRoot([entries[0], entries[0]]), /duplicate path/);
assert.throws(() => computeCorpusRoot([{ path: 'README.md', bytes: Buffer.from('x') }]), /no corpus files/);

console.log('gen-corpus-root selftest: PASS (equivalence n=1,2,7; determinism; byte change; order independence)');
