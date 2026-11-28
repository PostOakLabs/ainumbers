#!/usr/bin/env node
// check-reseal-batch.mjs — §18 RE-SEAL BATCH ACCEPTANCE GATE (RISC0-310-R5-BATCH-ROUTE-1).
//
// WHY THIS EXISTS. Every seal or recompute gate before this one reads the committed monolith,
// and only main's regen rewrites that. So a PR that re-seals receipts in the
// node SHARDS was never seen by verifySeal or a recompute before merge: a catch-up receipt that does not
// reproduce passed PR and queue and turned main red after regen (the 11-24 non-fixpoint class), and nothing
// stopped a forged one. This gate reads the HEAD SHARDS (chaingraph/graph/nodes/<id>.json, the working
// tree) against the MERGE-BASE shards (git show), and runs on pull_request and merge_group through preflight.
//
// SCOPE. A node is in scope when its shard carries a compute_proof at BOTH base and head, the two differ
// under JCS, and its kernel file is unchanged by this diff. (A kernel change re-proves through the kernel lane
// and SO #36 check-sealed-kernel-receipt; a brand-new node has no base receipt.) Base = merge-base of
// origin/main and HEAD (or --base). No base resolves => FAIL CLOSED.
//
// CLASS. base.journal.kernel_digest === sourceDigest(kernel text) (the kernel has not moved since proving)
// => SAME-BYTES, else CATCH-UP. Not by journal equality: that would let a same-bytes receipt with one changed
// journal byte pass as "catch-up" instead of failing S2.
//   S1 kernel unchanged, and base.journal.kernel_digest === sourceDigest(kernel text) (_buildid.mjs).
//   S2 jcs(head.journal) === jcs(base.journal).
//   S3 head.imageId !== base.imageId; head.imageId is in the risc0 3.1.0 CURRENT set; head compute_images
//      carries EXACTLY ONE risc0 entry and it names head.imageId (REPLACED, never appended: a second, older
//      entry would let an old id pass membership); the sha256-source entry is byte-identical to base.
//   S4 verifySealReport(head.compute_proof) === 'current' (a legacy verdict is "not yet re-sealed", never evidence).
//   S5 nothing else in the shard differs except compute_proof.{imageId,seal} (+ journal for catch-up) and the
//      risc0 compute_images entry; a standalone fixture chaingraph/kernels/fixtures/compute-proof/<id>.receipt.json
//      that exists at base must exist at head and equal head.compute_proof under JCS.
//   C1 head.journal.kernel_digest === sourceDigest(kernel text).
//   C2 C1's value equals head's sha256-source compute_images record (art-02, art-08, art-99, qfa-02 carry a stale
//      record today and fail here by design: they go through the ordinary kernel lane, never a batch).
//   C3 journal.chaingraph_version unchanged.
//   C4 for SOME vector in chaingraph/kernels/fixtures/<id>.fixtures.json, jcs(recompute in the QuickJS sandbox,
//      scripts/recompute-lib.mjs) === jcs(head.journal.output); and the node is not in
//      scripts/recompute-equality-quarantine.json. §25 private-input kernels: recompute is unavailable by
//      construction, so the verdict is SEAL + IMAGE ID ONLY and the verdict line says so.
//   C5 S3, S4 and S5.
//
// BATCH PURITY. When any node is in scope, the diff must not touch the recompute quarantine, the §18 baselines (scripts/compute-proof-baseline.json, scripts/s18-digest-freshness-baseline.json)
// or a LEGACY_CEILING pin. Those move only in a SEPARATE later PR after the batch's rollback window (a same-bytes
// revert restores legacy receipts, so the legacy ceiling must not have been lowered past the batch; a catch-up
// batch has no clean revert, "forward re-seal, not revert"), never inside a batch and never by main's regen.
// The monolith and the receipt bundles are refused on every PR already by scripts/check-main-only-paths.mjs, so
// they are not repeated here (this gate reads shards only and names no derived file).
//
// FIXTURE-ONLY CHANGE. A changed compute-proof fixture whose shard receipt did not change must equal that shard's
// compute_proof (proof-links shows the fixture's id before the shard's, so a divergent fixture publishes a wrong id).
//
// Usage:
//   node scripts/check-reseal-batch.mjs                 gate (exit 1 on any failed rule)
//   node scripts/check-reseal-batch.mjs --base <ref>    explicit base
//   node scripts/check-reseal-batch.mjs --json          machine-readable report

import { readFileSync, existsSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { execFileSync } from 'node:child_process';
import { gitEnv } from './_git-env-lib.mjs';
import { derivedResolve } from './_derived-resolve-lib.mjs';
import { jcsStringify } from '../chaingraph/kernels/_hash.mjs';
import { sourceDigest } from '../chaingraph/kernels/_buildid.mjs';
import { verifySealReport, CURRENT_IMAGE_IDS, normId } from '../chaingraph/kernels/_computeproof.mjs';
import { recomputeJournalOutput } from './recompute-lib.mjs';
import { isPrivateInputKernel } from './check-recompute-equality.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = resolve(HERE, '..');
export const NODES_DIR = 'chaingraph/graph/nodes';
export const KERNELS_DIR = 'chaingraph/kernels';
export const RECEIPT_FIXTURE_DIR = 'chaingraph/kernels/fixtures/compute-proof';
export const QUARANTINE_REL = 'scripts/recompute-equality-quarantine.json';

// Paths a batch PR must never carry (see BATCH PURITY above).
export const BATCH_FORBIDDEN = [
  { test: (f) => f === QUARANTINE_REL, why: 'a batch never carries quarantine entries (leave non-reproducing nodes out)' },
  { test: (f) => f === 'scripts/compute-proof-baseline.json', why: 'the §18 baseline is main-regen only' },
  { test: (f) => f === 'scripts/s18-digest-freshness-baseline.json', why: 'the s18 freshness baseline is lowered by a separate PR after the batch settles' },
];
export const LEGACY_CEILING_FILES = ['scripts/check-compute-proof-coverage.mjs', 'scripts/check-ledger-proof-parity.mjs'];

export const jcs = (v) => jcsStringify(v);
const cpOf = (shard) => shard?.compute_proof ?? null;
const imgs = (shard) => (Array.isArray(shard?.compute_images) ? shard.compute_images : []);
const risc0Entries = (shard) => imgs(shard).filter((e) => e && e.system === 'risc0');
const srcEntries = (shard) => imgs(shard).filter((e) => e && e.system === 'sha256-source');
const omit = (o, keys) => { const c = { ...o }; for (const k of keys) delete c[k]; return c; };

/** Is this shard pair in the gate's scope? Pure. */
export function inScope({ base, head, kernelChanged }) {
  const b = cpOf(base); const h = cpOf(head);
  if (!b || !h) return false;
  if (kernelChanged) return false;
  return jcs(b) !== jcs(h);
}

/**
 * Pure evaluator for one in-scope node. deps are injected so the selftest can drive every rule:
 *   deps.sourceDigest(text) -> Promise<'sha256:..'>, deps.verifySealReport(cp) -> 'current'|'legacy'|'invalid',
 *   deps.recompute(id, cp) -> Promise<{state, detail}>, deps.currentIds: string[].
 * input: { id, base, head, kernelSrc, fixtureBase, fixtureHead (parsed or null), quarantined, privateInput }.
 * Returns { id, klass, failures: [{rule, msg}], verdict }.
 */
export async function evaluateNode(input, deps) {
  const { id, base, head, kernelSrc, fixtureBase, fixtureHead, quarantined, privateInput } = input;
  const b = cpOf(base); const h = cpOf(head);
  const failures = [];
  const fail = (rule, msg) => failures.push({ rule, msg });
  const digest = kernelSrc == null ? null : await deps.sourceDigest(kernelSrc);
  // CLASS by the kernel, not by the journal: the base receipt names today's kernel digest => the kernel has not
  // moved since proving => same-bytes, and the journal MUST be byte-identical (S2). Otherwise catch-up. (Classing
  // by journal equality would turn a same-bytes receipt with one changed journal byte into a "catch-up".)
  const sameBytes = digest != null && b?.journal?.kernel_digest === digest;
  const klass = sameBytes ? 'same-bytes' : 'catch-up';
  if (digest == null) fail('S1/C1', `no kernel source at ${KERNELS_DIR}/${id}.kernel.mjs`);

  // S3 (both classes; C5 for catch-up)
  const s3 = sameBytes ? 'S3' : 'C5/S3';
  const hId = typeof h.imageId === 'string' ? normId(h.imageId) : null;
  if (!hId) fail(s3, 'head compute_proof has no imageId');
  else {
    if (typeof b.imageId === 'string' && normId(b.imageId) === hId) fail(s3, `head imageId equals base imageId ${hId.slice(0, 15)}… (nothing was re-sealed)`);
    if (!deps.currentIds.includes(hId)) fail(s3, `head imageId ${hId.slice(0, 15)}… is not in the risc0 3.1.0 CURRENT set`);
  }
  const r0 = risc0Entries(head);
  if (r0.length !== 1) fail(s3, `head compute_images carries ${r0.length} risc0 entries; exactly one is required (REPLACE the old entry, never append)`);
  else if (!hId || normId(String(r0[0].image_id)) !== hId) fail(s3, `head risc0 compute_images entry ${String(r0[0].image_id).slice(0, 15)}… does not name head.imageId`);
  if (jcs(srcEntries(base)) !== jcs(srcEntries(head))) fail(s3, 'the sha256-source compute_images entry changed (a batch never touches the kernel digest record)');

  // S4
  let seal;
  try { seal = deps.verifySealReport(h); } catch (e) { seal = `error: ${e.message}`; }
  if (seal !== 'current') fail(sameBytes ? 'S4' : 'C5/S4', `verifySealReport(head) = ${seal}; only 'current' (risc0 3.1.0) is accepted`);

  // S5
  const s5 = sameBytes ? 'S5' : 'C5/S5';
  const restB = omit(base, ['compute_proof', 'compute_images']);
  const restH = omit(head, ['compute_proof', 'compute_images']);
  if (jcs(restB) !== jcs(restH)) {
    const keys = [...new Set([...Object.keys(restB), ...Object.keys(restH)])].filter((k) => jcs(restB[k]) !== jcs(restH[k]));
    fail(s5, `shard fields outside compute_proof/compute_images changed: ${keys.slice(0, 5).join(', ')}`);
  }
  const cpKeys = sameBytes ? ['imageId', 'seal'] : ['imageId', 'seal', 'journal'];
  if (jcs(omit(b, cpKeys)) !== jcs(omit(h, cpKeys))) fail(s5, `compute_proof fields other than ${cpKeys.join('/')} changed`);
  const nonR0 = (s) => imgs(s).filter((e) => !e || e.system !== 'risc0');
  if (jcs(nonR0(base)) !== jcs(nonR0(head))) fail(s5, 'non-risc0 compute_images entries changed');
  if (fixtureBase != null && fixtureHead == null) fail(s5, `standalone fixture ${RECEIPT_FIXTURE_DIR}/${id}.receipt.json was deleted`);
  if (fixtureHead != null && jcs(fixtureHead) !== jcs(h)) fail(s5, `standalone fixture ${RECEIPT_FIXTURE_DIR}/${id}.receipt.json does not equal head.compute_proof under JCS (proof-links would publish the fixture's id)`);

  let recomputeNote = '';
  if (sameBytes) {
    // S1 holds by the class definition (kernel unchanged in this diff = scope; base digest === sourceDigest = class).
    if (jcs(h.journal) !== jcs(b.journal)) fail('S2', 'same-bytes receipt: jcs(head.journal) !== jcs(base.journal) (the kernel did not move, so the proved journal must be byte-identical)');
  } else {
    if (digest != null && h.journal?.kernel_digest !== digest) fail('C1', `head journal kernel_digest ${String(h.journal?.kernel_digest).slice(0, 15)}… != sourceDigest(kernel) ${digest.slice(0, 15)}…`);
    const rec = srcEntries(head);
    if (digest != null && (rec.length !== 1 || normId(String(rec[0].image_id)) !== digest)) fail('C2', `head sha256-source record ${rec.map((e) => String(e.image_id).slice(0, 15)).join(',') || 'absent'} != sourceDigest(kernel) ${digest.slice(0, 15)}… (stale-record node: route it through the kernel lane, never a batch)`);
    if (h.journal?.chaingraph_version !== b.journal?.chaingraph_version) fail('C3', `journal.chaingraph_version moved ${b.journal?.chaingraph_version} -> ${h.journal?.chaingraph_version}`);
    if (quarantined) fail('C4', 'node is in scripts/recompute-equality-quarantine.json; quarantined nodes are never batched');
    if (privateInput) recomputeNote = '§25 private input: seal + image id only (recompute unavailable by construction)';
    else {
      const r = await deps.recompute(id, h);
      if (r.state !== 'match') fail('C4', `recompute ${r.state}: ${r.detail}`);
      else recomputeNote = `recompute matches vector ${r.vectorName ?? r.vectorIndex}`;
    }
  }
  if (privateInput && sameBytes) recomputeNote = '§25 private input: seal + image id only';
  const verdict = `${failures.length ? 'FAIL' : 'PASS'} ${id} [${klass}] seal=${seal}${recomputeNote ? ` · ${recomputeNote}` : ''}`;
  return { id, klass, failures, verdict };
}

/** Batch purity over the changed file list. legacyCeilingMoved: files whose LEGACY_CEILING line changed. Pure. */
export function batchPurity(changedFiles, legacyCeilingMoved = []) {
  const out = [];
  for (const f of changedFiles) for (const r of BATCH_FORBIDDEN) if (r.test(f)) out.push({ rule: 'PURITY', msg: `${f}: ${r.why}` });
  for (const f of legacyCeilingMoved) out.push({ rule: 'PURITY', msg: `${f}: LEGACY_CEILING moved inside a batch (lower it in a separate PR after the rollback window)` });
  return out;
}

// ── I/O ───────────────────────────────────────────────────────────────────────────────────────────────
function git(args, root) {
  return execFileSync('git', args, { cwd: root, env: gitEnv(), maxBuffer: 1 << 28, stdio: ['ignore', 'pipe', 'ignore'] }).toString();
}
function show(root, ref, path) { try { return git(['show', `${ref}:${path}`], root); } catch { return null; } }
const parseOrNull = (t) => { if (t == null) return null; try { return JSON.parse(t); } catch { return null; } };
const readOrNull = (p) => (existsSync(p) ? readFileSync(p, 'utf8') : null);

export function resolveBase(root) {
  try { return git(['merge-base', 'origin/main', 'HEAD'], root).trim(); } catch { /* fall through */ }
  try {
    const up = git(['rev-parse', '--abbrev-ref', '--symbolic-full-name', '@{u}'], root).trim();
    return git(['merge-base', up, 'HEAD'], root).trim();
  } catch { return null; }
}

/** Run the gate over a tree. Returns { base, examined:[results], skipped:[...], purity:[...], fixtureOnly:[...], ok }. */
export async function runGate({ root = REPO, base } = {}) {
  const baseSha = git(['rev-parse', base], root).trim();
  // working tree vs base: committed + uncommitted head changes (CI's tree is the committed head)
  const changed = git(['diff', '--no-renames', '--name-only', baseSha, '--'], root).split('\n').map((s) => s.trim()).filter(Boolean);
  const changedSet = new Set(changed);
  // The quarantine is pruned by main's regen. DERIVED_ROOT-aware (DERIVED_ROOT_GATES): in the merge_group
  // queue it is read from the assembled tree, so the queue judges the post-regen quarantine, not a stale copy.
  const qPath = root === REPO ? derivedResolve(...QUARANTINE_REL.split('/')) : resolve(root, QUARANTINE_REL);
  const quarantine = parseOrNull(readOrNull(qPath)) ?? { nodes: [] };
  const qset = new Set((quarantine.nodes ?? []).map((q) => q.tool_id));
  const deps = {
    sourceDigest, verifySealReport, currentIds: CURRENT_IMAGE_IDS,
    recompute: (id, cp) => recomputeJournalOutput({ tool_id: id, compute_proof: cp }, { kernelsDir: resolve(root, KERNELS_DIR), fixturesDir: resolve(root, KERNELS_DIR, 'fixtures') }),
  };
  const shardRe = new RegExp(`^${NODES_DIR}/([^/]+)\\.json$`);
  const fixRe = new RegExp(`^${RECEIPT_FIXTURE_DIR}/([^/]+)\\.receipt\\.json$`);
  const examined = []; const skipped = []; const fixtureOnly = [];
  const touchedIds = new Set();
  for (const f of changed) { const m = shardRe.exec(f) || fixRe.exec(f); if (m) touchedIds.add(m[1]); }
  for (const id of [...touchedIds].sort()) {
    const shardRel = `${NODES_DIR}/${id}.json`;
    const kernelRel = `${KERNELS_DIR}/${id}.kernel.mjs`;
    const fixRel = `${RECEIPT_FIXTURE_DIR}/${id}.receipt.json`;
    const baseShard = parseOrNull(show(root, baseSha, shardRel));
    const headText = readOrNull(resolve(root, shardRel));
    const headShard = parseOrNull(headText);
    if (headText != null && headShard == null) { examined.push({ id, klass: '?', failures: [{ rule: 'PARSE', msg: `${shardRel} is not valid JSON` }], verdict: `FAIL ${id} unparseable shard` }); continue; }
    const fixtureHead = parseOrNull(readOrNull(resolve(root, fixRel)));
    const fixtureBase = parseOrNull(show(root, baseSha, fixRel));
    const kernelChanged = changedSet.has(kernelRel);
    if (!changedSet.has(shardRel)) {
      // fixture-only change: it must equal the (unchanged) shard receipt
      if (changedSet.has(fixRel) && headShard && cpOf(headShard) && fixtureHead != null && jcs(fixtureHead) !== jcs(cpOf(headShard))) {
        fixtureOnly.push({ rule: 'S5', msg: `${fixRel} changed and no longer equals ${shardRel} compute_proof under JCS` });
      }
      continue;
    }
    if (!inScope({ base: baseShard, head: headShard, kernelChanged })) {
      const why = !cpOf(baseShard) ? 'no base receipt (new node or first proof)' : !cpOf(headShard) ? 'head has no compute_proof' : kernelChanged ? 'kernel changed in this diff (kernel lane, SO #36)' : 'compute_proof unchanged';
      skipped.push({ id, why });
      continue;
    }
    const kernelSrc = readOrNull(resolve(root, kernelRel));
    const r = await evaluateNode({
      id, base: baseShard, head: headShard, kernelSrc, fixtureBase, fixtureHead,
      quarantined: qset.has(id), privateInput: kernelSrc != null && isPrivateInputKernel(kernelSrc),
    }, deps);
    examined.push(r);
  }
  let purity = [];
  if (examined.length) {
    const moved = LEGACY_CEILING_FILES.filter((f) => changedSet.has(f)).filter((f) => {
      const d = git(['diff', baseSha, '--', f], root);
      return /^[+-](?![+-]).*LEGACY_CEILING\s*=/m.test(d);
    });
    purity = batchPurity(changed, moved);
  }
  const ok = examined.every((r) => !r.failures.length) && !purity.length && !fixtureOnly.length;
  return { base: baseSha, examined, skipped, purity, fixtureOnly, ok };
}

const IS_MAIN = process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (IS_MAIN) {
  const argv = process.argv.slice(2);
  const arg = (k) => { const i = argv.indexOf(k); return i >= 0 ? argv[i + 1] : undefined; };
  const base = arg('--base') ?? resolveBase(REPO);
  if (!base) {
    console.error('✗ re-seal batch gate: no base ref resolves (origin/main and @{u} both absent).');
    console.error('  Failing CLOSED: without a base the changed-shard set would be empty, a false green. Fetch origin/main.');
    process.exit(1);
  }
  const res = await runGate({ base });
  if (argv.includes('--json')) { console.log(JSON.stringify(res, null, 2)); process.exit(res.ok ? 0 : 1); }
  // DENOMINATOR FIRST: a gate that examined zero receipts must say so.
  const same = res.examined.filter((r) => r.klass === 'same-bytes').length;
  console.log(`§18 re-seal batch gate — base ${res.base.slice(0, 10)} · EXAMINED ${res.examined.length} re-sealed shard receipt(s) (same-bytes ${same}, catch-up ${res.examined.length - same}) · skipped ${res.skipped.length}`);
  for (const s of res.skipped) console.log(`  skip ${s.id}: ${s.why}`);
  for (const r of res.examined) {
    console.log(`  ${r.verdict}`);
    for (const f of r.failures) console.error(`    ✗ ${f.rule}: ${f.msg}`);
  }
  for (const f of [...res.purity, ...res.fixtureOnly]) console.error(`  ✗ ${f.rule}: ${f.msg}`);
  if (!res.ok) {
    console.error('\n§18 re-seal batch gate FAILED. A re-sealed receipt must pass S1-S5 (same-bytes) or C1-C5 (catch-up) on the head shard before it can land; see the header of scripts/check-reseal-batch.mjs.');
    process.exit(1);
  }
  console.log(res.examined.length ? '✓ every re-sealed receipt passes its acceptance rules.' : '✓ no re-sealed shard receipt in this diff (nothing to examine).');
}
