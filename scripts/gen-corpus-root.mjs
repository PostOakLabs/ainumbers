#!/usr/bin/env node
// gen-corpus-root.mjs - periodic corpus timestamp: one Merkle root over the published proof corpus.
//
// A pure function of committed bytes at a given commit: no network, no clock in the root.
// It lists the blobs of <commit> with `git ls-tree`, reads their bytes with `git cat-file --batch`,
// and folds one leaf per file into an RFC 6962 Merkle root. The root is what an operator stamps
// later (OpenTimestamps / RFC 3161); this script never stamps and never touches the network.
//
// Leaf rule (one leaf per file, paths repo-relative with forward slashes, sorted bytewise):
//   file_digest = sha256(file bytes)
//   leaf_input  = sha256( utf8(path) || 0x00 || file_digest )          (32 bytes)
//   tree leaf   = sha256( 0x00 || leaf_input )                          (RFC 6962 leaf hash)
//   node        = sha256( 0x01 || left || right )                       (RFC 6962 node hash)
//   odd rule    = RFC 6962 split: k = largest power of two < n, MTH(D[0:k]) and MTH(D[k:n]).
//
// Provenance of the Merkle functions below (leafHash, nodeHash, mth): ported byte-for-byte in
// behaviour from the anchor-suite repo, file public/lib/merkle.mjs, last commit
// 44b546483165d1cb1b68bf35b8352169ae0d0f02 (WebCrypto async there, node:crypto sync here; the
// hashing rules and the tree shape are identical). The site repo is zero-dependency and must not
// import from that path. Equivalence vectors (1, 2 and 7 leaves) are pinned in the selftest.
//
// Input classes, in order (disjoint by path prefix):
//   receipt-bundles          chaingraph/receipt-bundles/*.json (includes index.json)
//   graph-shards             chaingraph/graph/** except chaingraph/graph/nodes/**
//   node-artifacts           chaingraph/graph/nodes/*.json (one shard per published node)
//   compute-proof-receipts   chaingraph/kernels/fixtures/compute-proof/*.receipt.json
//   lineage-checkpoint       registry/lineage/** (checkpoint, sigsum record, tiles)
//
// Usage: node scripts/gen-corpus-root.mjs [--commit <rev>] [--out-dir <dir>] [--stdout]
//   default out-dir: registry/corpus-root, file <commit-date>-<shortsha>.json, never overwritten.

import { createHash } from 'node:crypto';
import { execFileSync, spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { gitEnv } from './_git-env-lib.mjs';

const sha256 = (...parts) => {
  const h = createHash('sha256');
  for (const p of parts) h.update(p);
  return h.digest();
};

export const leafHash = (data) => sha256(Buffer.from([0x00]), data);
export const nodeHash = (l, r) => sha256(Buffer.from([0x01]), l, r);

// RFC 6962 MTH over pre-computed leaf hashes.
export function mth(leafHashes) {
  const n = leafHashes.length;
  if (n === 0) throw new Error('mth: empty tree');
  if (n === 1) return leafHashes[0];
  let k = 1;
  while (k * 2 < n) k *= 2;
  return nodeHash(mth(leafHashes.slice(0, k)), mth(leafHashes.slice(k)));
}

// Root over raw 32-byte digests (same input shape as anchor-suite buildMerkleBatch).
export const merkleRootOfDigests = (digests) => mth(digests.map(leafHash));

export const CLASSES = [
  ['receipt-bundles', (p) => /^chaingraph\/receipt-bundles\/[^/]+\.json$/.test(p)],
  ['node-artifacts', (p) => /^chaingraph\/graph\/nodes\/[^/]+\.json$/.test(p)],
  ['graph-shards', (p) => p.startsWith('chaingraph/graph/') && !p.startsWith('chaingraph/graph/nodes/')],
  ['compute-proof-receipts', (p) => /^chaingraph\/kernels\/fixtures\/compute-proof\/[^/]+\.receipt\.json$/.test(p)],
  ['lineage-checkpoint', (p) => p.startsWith('registry/lineage/')],
];
const CLASS_ORDER = ['receipt-bundles', 'graph-shards', 'node-artifacts', 'compute-proof-receipts', 'lineage-checkpoint'];

export const classOf = (path) => { for (const [name, test] of CLASSES) if (test(path)) return name; return null; };

export const LEAF_RULE = 'leaf_input=sha256(utf8(path)||0x00||sha256(bytes)); tree=RFC6962 (leaf=sha256(0x00||leaf_input), node=sha256(0x01||l||r)); leaves sorted by path bytewise';

// Pure core: entries = [{ path, bytes }] in any order. Returns { count, root, classes, leaves }.
export function computeCorpusRoot(entries) {
  const picked = entries.filter((e) => classOf(e.path));
  const seen = new Set();
  for (const e of picked) {
    if (seen.has(e.path)) throw new Error(`duplicate path ${e.path}`);
    seen.add(e.path);
  }
  const sorted = [...picked].sort((a, b) => Buffer.compare(Buffer.from(a.path, 'utf8'), Buffer.from(b.path, 'utf8')));
  if (!sorted.length) throw new Error('no corpus files matched');
  const classes = Object.fromEntries(CLASS_ORDER.map((c) => [c, 0]));
  const leaves = sorted.map((e) => {
    classes[classOf(e.path)]++;
    return { path: e.path, sha256: sha256(Buffer.from(e.bytes)).toString('hex') };
  });
  const leafInputs = leaves.map((l) => sha256(Buffer.from(l.path, 'utf8'), Buffer.from([0x00]), Buffer.from(l.sha256, 'hex')));
  return { count: leaves.length, root: merkleRootOfDigests(leafInputs).toString('hex'), classes, leaves };
}

// Read every blob of <commit> that falls in a corpus class: raw committed bytes via git.
export function readCommittedEntries(repo, commit) {
  const git = (args, input) => spawnSync('git', ['-C', repo, ...args], { input, maxBuffer: 1 << 30, env: gitEnv() });
  const ls = git(['ls-tree', '-r', '-z', '--full-tree', commit]);
  if (ls.status !== 0) throw new Error(`git ls-tree failed: ${ls.stderr}`);
  const rows = [];
  for (const rec of ls.stdout.toString('utf8').split('\0')) {
    if (!rec) continue;
    const tab = rec.indexOf('\t');
    const [mode, type, sha] = rec.slice(0, tab).split(' ');
    const path = rec.slice(tab + 1);
    if (type === 'blob' && mode !== '120000' && classOf(path)) rows.push({ path, sha });
  }
  const cat = git(['cat-file', '--batch'], rows.map((r) => r.sha).join('\n') + '\n');
  if (cat.status !== 0) throw new Error(`git cat-file failed: ${cat.stderr}`);
  const buf = cat.stdout;
  let off = 0;
  return rows.map((r) => {
    const nl = buf.indexOf(0x0a, off);
    const [, , size] = buf.slice(off, nl).toString('utf8').split(' ');
    const start = nl + 1;
    const bytes = buf.subarray(start, start + Number(size));
    off = start + Number(size) + 1;
    return { path: r.path, bytes };
  });
}

export function buildManifest(repo, commitRev) {
  const commit = execFileSync('git', ['-C', repo, 'rev-parse', `${commitRev}^{commit}`], { encoding: 'utf8', env: gitEnv() }).trim();
  const r = computeCorpusRoot(readCommittedEntries(repo, commit));
  return { kind: 'corpus-root', commit, leaf_rule: LEAF_RULE, count: r.count, root: r.root, classes: r.classes, leaves: r.leaves };
}

const isMain = process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (isMain) {
  const argv = process.argv.slice(2);
  const opt = (name, def) => { const i = argv.indexOf(name); return i >= 0 ? argv[i + 1] : def; };
  const repo = resolve(dirname(fileURLToPath(import.meta.url)), '..');
  const manifest = buildManifest(repo, opt('--commit', 'HEAD'));
  const text = JSON.stringify(manifest, null, 2) + '\n';
  if (argv.includes('--stdout')) {
    process.stdout.write(text);
  } else {
    const date = execFileSync('git', ['-C', repo, 'show', '-s', '--format=%cs', manifest.commit], { encoding: 'utf8', env: gitEnv() }).trim();
    const dir = resolve(repo, opt('--out-dir', 'registry/corpus-root'));
    const out = join(dir, `${date}-${manifest.commit.slice(0, 10)}.json`);
    if (existsSync(out)) { console.error(`REFUSED: ${out} exists; snapshots are never overwritten`); process.exit(2); }
    mkdirSync(dir, { recursive: true });
    writeFileSync(out, text);
    console.log(`corpus-root ${manifest.root} count=${manifest.count} commit=${manifest.commit}\nwrote ${out}`);
  }
}
