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
// SCOPE. Two kinds of shard change are in scope, both only when the node's kernel file is unchanged by this diff
// (a kernel change re-proves through the kernel lane and SO #36 check-sealed-kernel-receipt):
//   RE-SEAL     the shard carries a compute_proof at BOTH base and head and the two differ under JCS
//               (classes same-bytes / catch-up, rules S1-S5 / C1-C5 below).
//   FIRST PROOF the base shard exists with NO compute_proof and the head shard carries one (class first-proof,
//               rules F1-F5 below; RISC0-310-R5-FIRSTPROOF-GATE-1). Before this, a first-proof receipt was
//               skipped, and no other PR-time gate verifies its seal (the monolith gates see it only after regen).
// A brand-new node (no base shard) is still out of scope: its kernel is new in the diff (kernel lane).
// Base = merge-base of origin/main and HEAD (or --base). No base resolves => FAIL CLOSED.
//
// FIRST PROOF (base shard has no compute_proof, head has one, kernel unchanged):
//   F1 head.journal.kernel_digest === sourceDigest(kernel text), and head carries EXACTLY ONE sha256-source
//      compute_images record and it equals that digest.
//   F2 head.imageId is in the risc0 3.1.0 CURRENT set; head compute_images carries EXACTLY ONE risc0 entry and it
//      names head.imageId.
//   F3 verifySealReport(head.compute_proof) === 'current'.
//   F4 C4's recompute: for SOME vector in chaingraph/kernels/fixtures/<id>.fixtures.json, jcs(recompute) ===
//      jcs(head.journal.output); the node is not quarantined. §25 private-input kernels: seal + image id only.
//   F5 nothing else in the shard changes except adding compute_proof and the risc0 compute_images entry (the
//      non-risc0 compute_images entries are byte-identical under JCS). The bookkeeping a first proof carries is
//      allowed and nothing more: compute_proof_ready 'deferred' at base may become 'ready' or be dropped,
//      deferred_reason may be dropped (never edited), and cycle_preflight (the prover's measurement note) may be
//      added or rewritten as a string. Every proven shard on main reads 'ready' or has no compute_proof_ready and
//      none carries 'deferred', and the last real first proof (#3127, art-769) made exactly these three moves, so
//      refusing them would red every legitimate first proof.
//      A standalone fixture, if present at head, equals head.compute_proof under JCS; one present at base must
//      still exist at head.
//   F6 the base-tree fixture-sync rule below (S6/C6): a standalone fixture present at base is, on a
//      never-proved shard, out of sync with the (absent) base receipt by construction; the first proof must not
//      carry its rewrite (RISC0-310-R5-FIXTURE-SYNC-LEG-1).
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
//   S6 the base tree itself must not already carry a fixture-sync (RISC0-310-R5-FIXTURE-SYNC-LEG-1, the hidden
//      #3398 class): a standalone fixture present at BASE whose JCS differs from the BASE shard's compute_proof
//      means this batch rewrites the fixture's published id (journal kernel_digest / imageId) unannounced —
//      batch 05 rode exactly such a change as [same-bytes]. The fixture change belongs in its own PR
//      (#3395/#3398 pattern), never in the batch. A node whose base fixture is absent is unaffected.
//   C1 head.journal.kernel_digest === sourceDigest(kernel text).
//   C2 C1's value equals head's sha256-source compute_images record (art-02, art-08, art-99, qfa-02 carry a stale
//      record today and fail here by design: they go through the ordinary kernel lane, never a batch).
//   C3 journal.chaingraph_version unchanged.
//   C4 for SOME vector in chaingraph/kernels/fixtures/<id>.fixtures.json, jcs(recompute in the QuickJS sandbox,
//      scripts/recompute-lib.mjs) === jcs(head.journal.output); and the node is not in
//      scripts/recompute-equality-quarantine.json. §25 private-input kernels: recompute is unavailable by
//      construction, so the verdict is SEAL + IMAGE ID ONLY and the verdict line says so.
//   C5 S3, S4 and S5.
//   C6 S6 on a catch-up node (the base-tree fixture-sync rule above).
//
// BATCH PURITY. When any node is in scope, the diff must not touch the recompute quarantine, the §18 baselines (scripts/compute-proof-baseline.json, scripts/s18-digest-freshness-baseline.json)
// or a LEGACY_CEILING pin. Those move only in a SEPARATE later PR after the batch's rollback window (a same-bytes
// revert restores legacy receipts, so the legacy ceiling must not have been lowered past the batch; a catch-up
// batch has no clean revert, "forward re-seal, not revert"), never inside a batch and never by main's regen.
// The monolith and the receipt bundles are refused on every PR already by scripts/check-main-only-paths.mjs, so
// they are not repeated here (this gate reads shards only and names no derived file).
//
// FIXTURE-ONLY CHANGE. A changed compute-proof fixture whose shard receipt did not change must equal that shard's
// compute_proof (proof-links shows the fixture's id before the shard's, so a divergent fixture publishes a wrong id),
// and a fixture present at base must not be deleted (the same S5 deletion rule the in-scope branch applies).
//
// Usage:
//   node scripts/check-reseal-batch.mjs                 gate (exit 1 on any failed rule)
//   node scripts/check-reseal-batch.mjs --base <ref>    explicit base
//   node scripts/check-reseal-batch.mjs --json          machine-readable report
//   import { censusReceipts } from this module          read-only whole-tree receipt census
//                                                       ({ id, imageId, class } per shard; no CLI)

import { readFileSync, existsSync, readdirSync } from 'node:fs';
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

// One-time exception for seven re-proved receipts; removed by the next PR. Full tool ids, no pattern.
export const SEVEN_REPROVED_IDS = Object.freeze([
  'art-05-eu-ai-act-credit-scoring-conformity',
  'art-48-treasury-clearing-fit-diagnostic',
  'art-49-clearing-access-model-selector',
  'art-51-cross-margining-benefit-estimator',
  'art-378-quarterly-test-evidence-composer',
  'art-380-build-ai-workpaper-record',
  'art-408-evidence-bundle-tier-labeler',
]);

/**
 * True only when the head quarantine is the base minus exactly the seven named entries: every other entry
 * is byte-identical (JSON) and in the same order, nothing is added, no other top-level field changes, and
 * `_comment` is the base array plus at most one appended string. Anything else, or unparseable text: false.
 */
export function sevenDeletionsOnly(baseText, headText) {
  let b, h;
  try { b = JSON.parse(baseText); h = JSON.parse(headText); } catch { return false; }
  const ok = (d) => d && typeof d === 'object' && !Array.isArray(d) && Array.isArray(d.nodes)
    && d.nodes.every((n) => n && typeof n === 'object' && typeof n.tool_id === 'string' && n.tool_id);
  if (!ok(b) || !ok(h)) return false;
  const { nodes: bn, _comment: bc, ...bMeta } = b;
  const { nodes: hn, _comment: hc, ...hMeta } = h;
  if (JSON.stringify(bMeta) !== JSON.stringify(hMeta)) return false;
  if ((bc === undefined) !== (hc === undefined)) return false;
  if (bc !== undefined) {
    if (!Array.isArray(bc) || !Array.isArray(hc) || hc.length < bc.length || hc.length > bc.length + 1) return false;
    for (let i = 0; i < bc.length; i++) if (JSON.stringify(hc[i]) !== JSON.stringify(bc[i])) return false;
    if (hc.length === bc.length + 1 && typeof hc[bc.length] !== 'string') return false;
  }
  const seven = new Set(SEVEN_REPROVED_IDS);
  const bIds = bn.map((n) => n.tool_id);
  if (new Set(bIds).size !== bIds.length) return false;
  if (!SEVEN_REPROVED_IDS.every((id) => bIds.includes(id))) return false;
  const expected = bn.filter((n) => !seven.has(n.tool_id));
  return JSON.stringify(hn) === JSON.stringify(expected);
}
export const LEGACY_CEILING_FILES =['scripts/check-compute-proof-coverage.mjs', 'scripts/check-ledger-proof-parity.mjs'];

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

/** First-proof scope: the base shard exists without a compute_proof, the head shard has one, kernel unchanged. Pure. */
export function firstProofScope({ base, head, kernelChanged }) {
  if (!base || typeof base !== 'object') return false; // brand-new node: kernel lane
  if (cpOf(base) || !cpOf(head)) return false;
  return !kernelChanged;
}

/**
 * The CLASS rule (header above: base journal names today's kernel digest => SAME-BYTES, else CATCH-UP) in ONE
 * place, shared by evaluateNode and censusReceipts. No kernel source (digest null) is never same-bytes. Pure.
 */
export function classifyReceipt(journalKernelDigest, kernelDigest) {
  const sameBytes = kernelDigest != null && journalKernelDigest === kernelDigest;
  return { sameBytes, klass: sameBytes ? 'same-bytes' : 'catch-up' };
}

// Fields a first proof may move besides compute_proof/compute_images (F5), and how.
const FIRST_PROOF_BOOKKEEPING = ['compute_proof_ready', 'deferred_reason', 'cycle_preflight'];
function firstProofBookkeeping(base, head) {
  const out = [];
  const bReady = base.compute_proof_ready; const hReady = head.compute_proof_ready;
  if (jcs(bReady ?? null) !== jcs(hReady ?? null)) {
    const ok = bReady === 'deferred' && (hReady === 'ready' || hReady === undefined);
    if (!ok) out.push(`compute_proof_ready ${JSON.stringify(bReady)} -> ${JSON.stringify(hReady)} (a first proof may only move 'deferred' to 'ready' or drop it)`);
  }
  if ('deferred_reason' in head && jcs(head.deferred_reason) !== jcs(base.deferred_reason)) out.push('deferred_reason was added or edited (a first proof may only drop it)');
  // cycle_preflight is the prover's measurement note (prose, gates nothing): a first proof may add or rewrite it,
  // never drop it or turn it into a non-string
  if (jcs(base.cycle_preflight ?? null) !== jcs(head.cycle_preflight ?? null) && typeof head.cycle_preflight !== 'string') out.push('cycle_preflight was dropped or is not a string');
  return out;
}

/** Pure evaluator for one first-proof node (F1-F5). Same input/deps shape as evaluateNode. */
export async function evaluateFirstProof(input, deps) {
  const { id, base, head, kernelSrc, fixtureBase, fixtureHead, quarantined, privateInput } = input;
  const h = cpOf(head);
  const failures = [];
  const fail = (rule, msg) => failures.push({ rule, msg });
  const digest = kernelSrc == null ? null : await deps.sourceDigest(kernelSrc);
  if (digest == null) fail('F1', `no kernel source at ${KERNELS_DIR}/${id}.kernel.mjs`);

  // F1 kernel digest: journal and the sha256-source record both name today's kernel
  if (digest != null && h.journal?.kernel_digest !== digest) fail('F1', `head journal kernel_digest ${String(h.journal?.kernel_digest).slice(0, 15)}… != sourceDigest(kernel) ${digest.slice(0, 15)}…`);
  const rec = srcEntries(head);
  if (digest != null && (rec.length !== 1 || normId(String(rec[0].image_id)) !== digest)) fail('F1', `head sha256-source record ${rec.map((e) => String(e.image_id).slice(0, 15)).join(',') || 'absent'} != sourceDigest(kernel) ${digest.slice(0, 15)}… (exactly one record naming today's kernel is required)`);

  // F2 image id
  const hId = typeof h.imageId === 'string' ? normId(h.imageId) : null;
  if (!hId) fail('F2', 'head compute_proof has no imageId');
  else if (!deps.currentIds.includes(hId)) fail('F2', `head imageId ${hId.slice(0, 15)}… is not in the risc0 3.1.0 CURRENT set`);
  const r0 = risc0Entries(head);
  if (r0.length !== 1) fail('F2', `head compute_images carries ${r0.length} risc0 entries; exactly one is required`);
  else if (!hId || normId(String(r0[0].image_id)) !== hId) fail('F2', `head risc0 compute_images entry ${String(r0[0].image_id).slice(0, 15)}… does not name head.imageId`);

  // F3 seal
  let seal;
  try { seal = deps.verifySealReport(h); } catch (e) { seal = `error: ${e.message}`; }
  if (seal !== 'current') fail('F3', `verifySealReport(head) = ${seal}; only 'current' (risc0 3.1.0) is accepted`);

  // F5 shape (checked before the recompute so a malformed shard reports every defect)
  const skip = ['compute_proof', 'compute_images', ...FIRST_PROOF_BOOKKEEPING];
  const restB = omit(base, skip); const restH = omit(head, skip);
  if (jcs(restB) !== jcs(restH)) {
    const keys = [...new Set([...Object.keys(restB), ...Object.keys(restH)])].filter((k) => jcs(restB[k]) !== jcs(restH[k]));
    fail('F5', `shard fields outside compute_proof/compute_images changed: ${keys.slice(0, 5).join(', ')}`);
  }
  for (const m of firstProofBookkeeping(base, head)) fail('F5', m);
  const nonR0 = (s) => imgs(s).filter((e) => !e || e.system !== 'risc0');
  if (jcs(nonR0(base)) !== jcs(nonR0(head))) fail('F5', 'non-risc0 compute_images entries changed (a first proof only adds the risc0 entry)');
  if (fixtureBase != null && fixtureHead == null) fail('F5', `standalone fixture ${RECEIPT_FIXTURE_DIR}/${id}.receipt.json was deleted`);
  if (fixtureHead != null && jcs(fixtureHead) !== jcs(h)) fail('F5', `standalone fixture ${RECEIPT_FIXTURE_DIR}/${id}.receipt.json does not equal head.compute_proof under JCS (proof-links would publish the fixture's id)`);
  // F6 base-tree fixture-sync (RISC0-310-R5-FIXTURE-SYNC-LEG-1): a fixture present at base on a never-proved
  // shard is out of sync with the (absent) base receipt by construction — the first proof must not carry its
  // rewrite either.
  if (fixtureBase != null) fail('F6', `base standalone fixture ${RECEIPT_FIXTURE_DIR}/${id}.receipt.json (journal kernel_digest ${String(fixtureBase?.journal?.kernel_digest).slice(0, 15)}…) already differs from the base shard compute_proof (the base shard carries no compute_proof); fixture-sync: land it in its own PR (#3395/#3398 pattern)`);

  // F4 recompute
  let recomputeNote = '';
  if (quarantined) fail('F4', 'node is in scripts/recompute-equality-quarantine.json; quarantined nodes are never batched');
  if (privateInput) recomputeNote = '§25 private input: seal + image id only (recompute unavailable by construction)';
  else {
    const r = await deps.recompute(id, h);
    if (r.state !== 'match') fail('F4', `recompute ${r.state}: ${r.detail}`);
    else recomputeNote = `recompute matches vector ${r.vectorName ?? r.vectorIndex}`;
  }
  const verdict = `${failures.length ? 'FAIL' : 'PASS'} ${id} [first-proof] seal=${seal}${recomputeNote ? ` · ${recomputeNote}` : ''}`;
  return { id, klass: 'first-proof', failures, verdict };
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
  if (base && !b && h) return evaluateFirstProof(input, deps);
  const failures = [];
  const fail = (rule, msg) => failures.push({ rule, msg });
  const digest = kernelSrc == null ? null : await deps.sourceDigest(kernelSrc);
  // CLASS by the kernel, not by the journal: the base receipt names today's kernel digest => the kernel has not
  // moved since proving => same-bytes, and the journal MUST be byte-identical (S2). Otherwise catch-up. (Classing
  // by journal equality would turn a same-bytes receipt with one changed journal byte into a "catch-up".)
  const { sameBytes, klass } = classifyReceipt(b?.journal?.kernel_digest, digest);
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
  // S6/C6 base-tree fixture-sync (RISC0-310-R5-FIXTURE-SYNC-LEG-1, the hidden #3398 class): the base tree must
  // not already carry the divergence. A fixture present at BASE that differs from the BASE shard's compute_proof
  // means this batch rewrites the fixture's published id unannounced (batch 05 rode exactly such a change as
  // [same-bytes]); the fixture change belongs in its own PR, never in the batch. Base fixture absent => unaffected.
  const s6 = sameBytes ? 'S6' : 'C6';
  if (fixtureBase != null && jcs(fixtureBase) !== jcs(b)) fail(s6, `base standalone fixture ${RECEIPT_FIXTURE_DIR}/${id}.receipt.json (journal kernel_digest ${String(fixtureBase?.journal?.kernel_digest).slice(0, 15)}…) already differs from the base shard compute_proof (journal kernel_digest ${String(b?.journal?.kernel_digest).slice(0, 15)}…); fixture-sync: land it in its own PR (#3395/#3398 pattern)`);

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

/**
 * A changed standalone fixture whose shard is unchanged. Pure. A fixture present at base must still exist (D2:
 * the same S5 deletion rule the in-scope branch applies; this branch used to pass a deletion silently), and a
 * present fixture must equal the (unchanged) shard receipt.
 */
export function fixtureOnlyCheck({ id, fixtureBase, fixtureHead, headShard }) {
  const fixRel = `${RECEIPT_FIXTURE_DIR}/${id}.receipt.json`;
  if (fixtureBase != null && fixtureHead == null) return [{ rule: 'S5', msg: `standalone fixture ${fixRel} was deleted` }];
  if (headShard && cpOf(headShard) && fixtureHead != null && jcs(fixtureHead) !== jcs(cpOf(headShard))) {
    return [{ rule: 'S5', msg: `${fixRel} changed and no longer equals ${NODES_DIR}/${id}.json compute_proof under JCS` }];
  }
  return [];
}

/** Batch purity over the changed file list. legacyCeilingMoved: files whose LEGACY_CEILING line changed. Pure. */
export function batchPurity(changedFiles, legacyCeilingMoved = [], exception = null) {
  const out = [];
  // One-time exception for seven re-proved receipts; removed by the next PR. It lifts ONLY the quarantine
  // refusal, and only when the caller supplies both quarantine texts and the ids examined in this run.
  const exceptionHolds = exception != null && sevenDeletionsOnly(exception.baseText, exception.headText)
    && SEVEN_REPROVED_IDS.every((id) => (exception.examinedIds ?? []).includes(id));
  for (const f of changedFiles) for (const r of BATCH_FORBIDDEN) {
    if (!r.test(f)) continue;
    if (f === QUARANTINE_REL && exceptionHolds) continue;
    out.push({ rule: 'PURITY', msg: `${f}: ${r.why}` });
  }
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
      if (changedSet.has(fixRel)) fixtureOnly.push(...fixtureOnlyCheck({ id, fixtureBase, fixtureHead, headShard }));
      continue;
    }
    if (!inScope({ base: baseShard, head: headShard, kernelChanged }) && !firstProofScope({ base: baseShard, head: headShard, kernelChanged })) {
      const why = !baseShard ? 'no base shard (new node; kernel lane)' : !cpOf(headShard) ? 'head has no compute_proof' : kernelChanged ? 'kernel changed in this diff (kernel lane, SO #36)' : 'compute_proof unchanged';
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
    const baseQ = show(root, baseSha, QUARANTINE_REL);
    const headQ = readOrNull(resolve(root, QUARANTINE_REL));
    const exception = baseQ != null && headQ != null && changedSet.has(QUARANTINE_REL)
      ? { baseText: baseQ, headText: headQ, examinedIds: examined.map((r) => r.id) } : null;
    purity = batchPurity(changed, moved, exception);
  }
  const ok = examined.every((r) => !r.failures.length) && !purity.length && !fixtureOnly.length;
  return { base: baseSha, examined, skipped, purity, fixtureOnly, ok };
}

/**
 * Read-only whole-tree receipt census (RISC0-310-R5-CENSUS-EXPORT-1): one entry per shard under NODES_DIR,
 * sorted by id — { id, imageId, class } where class is the gate's own CLASS rule (classifyReceipt over
 * sourceDigest of the kernel file). A shard with no compute_proof, an unparseable shard, or a missing kernel
 * file gets class 'none' plus a reason (fail closed: unclassable is reported, never guessed). Reads the tree;
 * never writes, never gates.
 */
export async function censusReceipts({ root = REPO } = {}) {
  const nodesDir = resolve(root, NODES_DIR);
  const files = readdirSync(nodesDir).filter((n) => n.endsWith('.json')).sort();
  const out = [];
  for (const f of files) {
    const id = f.slice(0, -'.json'.length);
    const shard = parseOrNull(readOrNull(resolve(nodesDir, f)));
    const cp = cpOf(shard);
    if (!cp) {
      out.push({ id, imageId: null, class: 'none', reason: shard == null ? `${NODES_DIR}/${f} is not valid JSON` : 'no compute_proof (no risc0 receipt)' });
      continue;
    }
    const imageId = typeof cp.imageId === 'string' ? cp.imageId : null;
    const kernelSrc = readOrNull(resolve(root, KERNELS_DIR, `${id}.kernel.mjs`));
    if (kernelSrc == null) {
      out.push({ id, imageId, class: 'none', reason: `no kernel source at ${KERNELS_DIR}/${id}.kernel.mjs` });
      continue;
    }
    const { klass } = classifyReceipt(cp.journal?.kernel_digest, await sourceDigest(kernelSrc));
    out.push({ id, imageId, class: klass });
  }
  return out;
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
  const nOf = (k) => res.examined.filter((r) => r.klass === k).length;
  const same = nOf('same-bytes'); const first = nOf('first-proof');
  console.log(`§18 re-seal batch gate — base ${res.base.slice(0, 10)} · EXAMINED ${res.examined.length} shard receipt(s) (same-bytes ${same}, catch-up ${res.examined.length - same - first}, first-proof ${first}) · skipped ${res.skipped.length}`);
  for (const s of res.skipped) console.log(`  skip ${s.id}: ${s.why}`);
  for (const r of res.examined) {
    console.log(`  ${r.verdict}`);
    for (const f of r.failures) console.error(`    ✗ ${f.rule}: ${f.msg}`);
  }
  for (const f of [...res.purity, ...res.fixtureOnly]) console.error(`  ✗ ${f.rule}: ${f.msg}`);
  if (!res.ok) {
    console.error('\n§18 re-seal batch gate FAILED. A re-sealed receipt must pass S1-S6 (same-bytes) or C1-C6 (catch-up), and a first-proof receipt F1-F6, on the head shard before it can land; see the header of scripts/check-reseal-batch.mjs.');
    process.exit(1);
  }
  console.log(res.examined.length ? '✓ every re-sealed receipt passes its acceptance rules.' : '✓ no re-sealed shard receipt in this diff (nothing to examine).');
}
