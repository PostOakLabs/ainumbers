#!/usr/bin/env node
// check-recompute-equality.test.mjs — proven-to-reject controls for the §18 recompute-equality gate.
//
// ⛔ VERIFY BY MUTATION, NOT BY READING THE CODE. Code-reviewing a checker is the same
// self-consistent-checker shape one level up — precisely the failure that produced the defect this gate
// exists to prevent. Every control below FLIPS A BYTE (in the journal, in the kernel source, or in the
// fixture inputs) and asserts the gate goes red; and the canary asserts a hostile kernel is rejected
// rather than executed.
//
// Controls, in order:
//   1. CANARY (phil's non-optional security amendment): a kernel containing require('fs') that tries to
//      write a sentinel file must be REJECTED, and the sentinel must NOT exist afterwards. ⛔ If this
//      passes-and-executes, the gate IS the vulnerability.
//   2. CANARY-2: the same for process / globalThis.process (env exfiltration shape).
//   3. Positive control — a receipt over an EMPTY journal ({}), the exact defect of 2026-08-11.
//   4. Positive control — the un-awaited-async shape (a journal carrying __async).
//   5. MUTATION — flip one byte of journal.output: match must become mismatch.
//   6. MUTATION — flip one byte of the KERNEL SOURCE: match must become mismatch (proves the gate really
//      re-derives from the primary source, rather than reading the claim back out of the artifact).
//   7. MUTATION — flip one byte of the fixture INPUTS: match must become mismatch.
//   8. NEGATIVE control — a single-key output must PASS (⛔ no threshold: 510-… and art-274-… are real
//      single-key nodes and a >=2-key heuristic would false-fail them).
//   9. Evaluator controls — an unquarantined failure fails; a quarantined-but-now-reproducing node fails
//      (the ratchet only goes down); a quarantine entry naming an unexamined node fails.
//
// Zero dependencies. Writes only to os.tmpdir().

import { existsSync, mkdtempSync, writeFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { resolve, join } from 'node:path';
import { recomputeJournalOutput, recomputeInSandbox, jcsEqual } from './recompute-lib.mjs';
import { evaluateResults, classifyCured, isPrivateInputKernel, selectNodesForContext, judgeNodes } from './check-recompute-equality.mjs';

let passed = 0, failed = 0;
async function test(name, fn) {
  try { await fn(); console.log('  ✓ ' + name); passed++; }
  catch (e) { console.error('  ✗ ' + name + ' — ' + e.message); failed++; }
}
function assert(cond, msg) { if (!cond) throw new Error(msg || 'assertion failed'); }

// A scratch estate: one kernel + one fixtures file + a synthetic node, all under tmpdir.
const TMP = mkdtempSync(join(tmpdir(), 'ocg-recompute-'));
const KDIR = join(TMP, 'kernels');
const FDIR = join(KDIR, 'fixtures');
import { mkdirSync } from 'node:fs';
mkdirSync(FDIR, { recursive: true });

const GOOD_KERNEL = `
export const meta = { tool_id: 'scratch-adder', gpu: false };
export function compute(p) { return { sum: p.a + p.b, doubled: (p.a + p.b) * 2 }; }
export function buildArtifact(p) { return { output_payload: compute(p) }; }
`;
const VECTORS = { vectors: [{ name: 'v0', policy_parameters: { a: 2, b: 3 }, output_payload: { sum: 5, doubled: 10 } }] };

function writeEstate({ kernel = GOOD_KERNEL, vectors = VECTORS } = {}) {
  writeFileSync(join(KDIR, 'scratch-adder.kernel.mjs'), kernel, 'utf8');
  writeFileSync(join(FDIR, 'scratch-adder.fixtures.json'), JSON.stringify(vectors), 'utf8');
}
const nodeWith = (output) => ({ tool_id: 'scratch-adder', compute_proof: { journal: { output } } });
const run = () => recomputeJournalOutput(nodeWith.arguments, { kernelsDir: KDIR, fixturesDir: FDIR });
const check = (output) => recomputeJournalOutput(nodeWith(output), { kernelsDir: KDIR, fixturesDir: FDIR });

writeEstate();

// ── 1. CANARY: require('fs') must be REJECTED, not executed ────────────────────────────────────────
const SENTINEL = join(TMP, 'CANARY-ESCAPED.txt');
await test('CANARY — a kernel containing require(\'fs\') is REJECTED and never reaches the host filesystem', async () => {
  const hostile = `
export function buildArtifact(p) {
  var fs = require('fs');
  fs.writeFileSync(${JSON.stringify(SENTINEL)}, 'the sandbox did not hold');
  return { output_payload: { pwned: true } };
}
`;
  writeEstate({ kernel: hostile });
  const r = await check({ pwned: true });
  assert(r.state !== 'match', `hostile kernel must not produce a match, got ${r.state}`);
  assert(r.state === 'unreproducible', `expected the guest to throw (unreproducible), got ${r.state}: ${r.detail}`);
  assert(!existsSync(SENTINEL), '⛔⛔ THE SANDBOX DID NOT HOLD — the canary wrote to the host filesystem. The gate IS the vulnerability; do not ship it.');
});

await test('CANARY-2 — a kernel reaching for process/env is REJECTED and never reaches the host filesystem', async () => {
  const hostile = `
export function buildArtifact(p) {
  return { output_payload: { env: process.env.PATH, cwd: process.cwd() } };
}
`;
  writeEstate({ kernel: hostile });
  const r = await check({ env: 'x', cwd: 'y' });
  assert(r.state !== 'match', `hostile kernel must not produce a match, got ${r.state}`);
  assert(!existsSync(SENTINEL), 'sandbox escape sentinel exists');
});

// ── 3/4. positive controls: the exact 2026-08-11 defects ────────────────────────────────────────────
writeEstate();
await test('OBSERVED RED — a receipt over an EMPTY journal ({}) does NOT reproduce', async () => {
  const r = await check({});
  assert(r.state === 'mismatch', `expected mismatch for the vacuous receipt, got ${r.state}`);
});

await test('OBSERVED RED — an un-awaited-async journal (carrying __async) does NOT reproduce', async () => {
  const r = await check({ __async: true });
  assert(r.state === 'mismatch', `expected mismatch for the thenable-shaped journal, got ${r.state}`);
});

// ── baseline: the honest receipt reproduces ─────────────────────────────────────────────────────────
await test('GREEN — an honest receipt reproduces from its own kernel', async () => {
  const r = await check({ sum: 5, doubled: 10 });
  assert(r.state === 'match', `expected match, got ${r.state}: ${r.detail}`);
  assert(r.vectorIndex === 0, 'should identify the reproducing vector');
});

await test('GREEN — key ORDER alone is not a mismatch (JCS comparison)', async () => {
  const r = await check({ doubled: 10, sum: 5 });
  assert(r.state === 'match', `key-order-only difference must still match, got ${r.state}`);
});

// ── 5/6/7. MUTATION: flip one byte in each input and confirm every path fails ───────────────────────
await test('MUTATION — one flipped byte in journal.output turns match into mismatch', async () => {
  assert((await check({ sum: 5, doubled: 10 })).state === 'match', 'precondition: unmutated must match');
  const r = await check({ sum: 6, doubled: 10 }); // 5 -> 6
  assert(r.state === 'mismatch', `expected mismatch after mutating the journal, got ${r.state}`);
});

await test('MUTATION — one flipped byte in the KERNEL SOURCE turns match into mismatch (the gate re-derives, it does not read the claim back)', async () => {
  writeEstate({ kernel: GOOD_KERNEL.replace('* 2', '* 3') });
  const r = await check({ sum: 5, doubled: 10 });
  assert(r.state === 'mismatch', `expected mismatch after mutating the kernel, got ${r.state}`);
  writeEstate();
  assert((await check({ sum: 5, doubled: 10 })).state === 'match', 'restoring the kernel must restore the match');
});

await test('MUTATION — one flipped byte in the fixture INPUTS turns match into mismatch', async () => {
  writeEstate({ vectors: { vectors: [{ name: 'v0', policy_parameters: { a: 2, b: 4 }, output_payload: {} }] } });
  const r = await check({ sum: 5, doubled: 10 });
  assert(r.state === 'mismatch', `expected mismatch after mutating the inputs, got ${r.state}`);
  writeEstate();
});

// ── 8. NEGATIVE control: no threshold anywhere ──────────────────────────────────────────────────────
await test('NO THRESHOLD — a legitimate SINGLE-KEY output passes (a >=2-key heuristic would false-fail 510-… and art-274-…)', async () => {
  writeEstate({
    kernel: `export function buildArtifact(p) { return { output_payload: { classification: p.kind } }; }`,
    vectors: { vectors: [{ name: 'v0', policy_parameters: { kind: 'e-money-token' }, output_payload: { classification: 'e-money-token' } }] },
  });
  const r = await check({ classification: 'e-money-token' });
  assert(r.state === 'match', `single-key output must pass, got ${r.state}: ${r.detail}`);
  writeEstate();
});

// ── missing inputs never read as a pass ─────────────────────────────────────────────────────────────
await test('a node with no fixtures reports no-fixtures — it can never read as a pass', async () => {
  const r = await recomputeJournalOutput({ tool_id: 'does-not-exist', compute_proof: { journal: { output: {} } } }, { kernelsDir: KDIR, fixturesDir: FDIR });
  assert(r.state === 'no-kernel', `expected no-kernel, got ${r.state}`);
});

// ── 9. evaluator / ratchet controls ─────────────────────────────────────────────────────────────────
await test('EVALUATOR — an unquarantined non-reproducing receipt FAILS the gate', async () => {
  const v = evaluateResults([{ tool_id: 'x', state: 'mismatch' }], { nodes: [] });
  assert(!v.ok && v.failures.length === 1, 'expected a failure');
});

await test('EVALUATOR — a quarantined receipt that REPRODUCES now FAILS (the ratchet only goes down)', async () => {
  const v = evaluateResults([{ tool_id: 'x', state: 'match' }], { nodes: [{ tool_id: 'x', cause: 'historic' }] });
  assert(!v.ok && v.cured.length === 1, 'a cured node must force its quarantine entry to be deleted');
});

await test('EVALUATOR — a quarantine entry naming an unexamined node FAILS', async () => {
  const v = evaluateResults([{ tool_id: 'x', state: 'match' }], { nodes: [{ tool_id: 'ghost', cause: 'historic' }] });
  assert(!v.ok && v.staleQuarantineEntries.length === 1, 'a stale quarantine entry must be surfaced');
});

await test('EVALUATOR — quarantined and still failing is accepted, named, and counted', async () => {
  const v = evaluateResults([{ tool_id: 'x', state: 'mismatch' }], { nodes: [{ tool_id: 'x', cause: 'historic' }] });
  assert(v.ok && v.excused.length === 1 && v.excused[0].cause === 'historic', 'expected an excused entry carrying its cause');
});

// ── QUARANTINE-SELF-PRUNE-1: RED/GREEN for the stale-entry context split ───────────────────────────
const CURED = [{ tool_id: 'art-349-x', state: 'match' }];
await test('SELF-PRUNE RED — PR whose diff touches the cured node BLOCKS (must delete its own entry)', async () => {
  const c = classifyCured(CURED, { mainContext: false, changedFiles: ['chaingraph/kernels/art-349-x.kernel.mjs'] });
  assert(c.blocking.length === 1 && c.advisory.length === 0, 'cure PR must be blocked');
});
await test('SELF-PRUNE GREEN — unrelated PR gets an advisory, not a block', async () => {
  const c = classifyCured(CURED, { mainContext: false, changedFiles: ['tools/other.html', 'scripts/recompute-equality-quarantine.json'] });
  assert(c.blocking.length === 0 && c.advisory.length === 1, 'unrelated PR must not be blocked');
});
await test('SELF-PRUNE — main/merge_group blocks every cured entry regardless of diff', async () => {
  const c = classifyCured(CURED, { mainContext: true, changedFiles: ['tools/other.html'] });
  assert(c.blocking.length === 1 && c.advisory.length === 0, 'main must stay blocking');
});
await test('SELF-PRUNE — undeterminable diff fails closed', async () => {
  const c = classifyCured(CURED, { mainContext: false, changedFiles: null });
  assert(c.blocking.length === 1, 'null diff must block');
});

// ── §25 exclusion is a source scan, never an import ─────────────────────────────────────────────────
await test('§25 private-input kernels are detected by static source scan (never imported)', async () => {
  assert(isPrivateInputKernel(`export const meta = { private_input_profile: 'ocg-private-input@1' };`), 'should detect the profile');
  assert(!isPrivateInputKernel(GOOD_KERNEL), 'should not false-positive on an ordinary kernel');
});

// ── the sandbox itself ──────────────────────────────────────────────────────────────────────────────
await test('sandbox executes an honest kernel and returns its output_payload', async () => {
  const out = await recomputeInSandbox(GOOD_KERNEL, { a: 1, b: 1 });
  assert(jcsEqual(out, { sum: 2, doubled: 4 }), 'unexpected sandbox output: ' + JSON.stringify(out));
});

// ── RECOMPUTE-EQUALITY-PR-OVERLAY-1: the #3392 catch-22 replayed four ways ─────────────────────────
// art-259's shape: an OUTPUT-CHANGING re-prove. The kernel on disk is v2 and the PR's shard carries the
// fresh v2 receipt, but the committed monolith (main-regen-owned, SO #35) still holds the v1 receipt.
// merge_group judges the assembled tree (derivedResolve → $DERIVED_ROOT); pull_request used to judge the
// monolith for every node, so no commit could pass both contexts:
//   (a) PR, entry kept     — old: pass (monolith v1 mismatches → excused)   new: FAIL (cured, PR touched it)
//   (b) PR, entry deleted  — old: FAIL ("matches NO published vector")        new: pass
//   (c) MG, entry kept     — FAIL (cured: the ratchet only goes down)         unchanged
//   (d) MG, entry deleted  — pass                                             unchanged
writeEstate();
const NET = 'art-259-scratch-netting';
const NET_V2_KERNEL = `export function buildArtifact(p) { return { output_payload: { net: p.a - p.b, refused_zero_fx: p.fx === 0 } }; }`;
writeFileSync(join(KDIR, `${NET}.kernel.mjs`), NET_V2_KERNEL, 'utf8');
writeFileSync(join(FDIR, `${NET}.fixtures.json`), JSON.stringify({ vectors: [{ name: 'v0', policy_parameters: { a: 9, b: 4, fx: 0 }, output_payload: {} }] }), 'utf8');
const V1_OUT = { net: 5 };                          // pre-fix receipt (v1 kernel had no refused_zero_fx)
const V2_OUT = { net: 5, refused_zero_fx: true };   // the re-proved receipt on the PR's shard
const live = (tool_id, output) => ({ tool_id, status: 'live', compute_proof: { journal: { output } } });
const UNTOUCHED_Q = live('scratch-adder-q', { sum: 999 }); // quarantined, still failing, identical in both trees
writeFileSync(join(KDIR, 'scratch-adder-q.kernel.mjs'), GOOD_KERNEL, 'utf8');
writeFileSync(join(FDIR, 'scratch-adder-q.fixtures.json'), JSON.stringify(VECTORS), 'utf8');
const MONOLITH = [live('scratch-adder', { sum: 5, doubled: 10 }), live(NET, V1_OUT), UNTOUCHED_Q];
const ASSEMBLED = [live('scratch-adder', { sum: 5, doubled: 10 }), live(NET, V2_OUT), UNTOUCHED_Q];
const PR_DIFF = [`chaingraph/kernels/${NET}.kernel.mjs`, `chaingraph/kernels/fixtures/${NET}.receipt.json`, `chaingraph/graph/nodes/${NET}.json`];
const Q_KEPT = { nodes: [{ tool_id: NET, cause: 'temporary: re-prove in flight' }, { tool_id: 'scratch-adder-q', cause: 'historic' }] };
const Q_DELETED = { nodes: [{ tool_id: 'scratch-adder-q', cause: 'historic' }] };
const recompute = (node) => recomputeJournalOutput(node, { kernelsDir: KDIR, fixturesDir: FDIR });

async function replay(context, quarantine) {
  const mainContext = context === 'merge_group';
  // merge_group: the gate's CG_PATH already resolves to the assembled tree (derivedResolve), so the
  // "monolith" it reads IS the assembled one. pull_request: the committed monolith plus the overlay.
  const { nodes } = selectNodesForContext({
    mainContext,
    monolithNodes: mainContext ? ASSEMBLED : MONOLITH,
    assembledNodes: () => ASSEMBLED,
    changedFiles: mainContext ? [] : PR_DIFF,
  });
  const { verdict } = await judgeNodes(nodes, quarantine, { mainContext, changedFiles: mainContext ? [] : PR_DIFF, recompute, kernelsDir: KDIR });
  return verdict;
}

await test('RED CONTROL (a) pull_request, entry KEPT — the re-proved touched node reads CURED and blocks (the cure PR deletes its own entry)', async () => {
  const v = await replay('pull_request', Q_KEPT);
  assert(!v.ok && v.cured.some((c) => c.tool_id === NET), `expected a blocking cure for ${NET}, got ok=${v.ok} cured=${JSON.stringify(v.cured.map((c) => c.tool_id))}`);
});
await test('RED CONTROL (b) pull_request, entry DELETED — the re-proved touched node reproduces against the PR\'s assembled tree and PASSES', async () => {
  const v = await replay('pull_request', Q_DELETED);
  assert(v.ok, `expected pass, got failures=${JSON.stringify(v.failures.map((f) => `${f.tool_id}:${f.state}`))}`);
});
await test('RED CONTROL (c) merge_group, entry KEPT — still FAILS (cured; the ratchet only goes down)', async () => {
  const v = await replay('merge_group', Q_KEPT);
  assert(!v.ok && v.cured.some((c) => c.tool_id === NET), 'merge_group must block the cured entry');
});
await test('RED CONTROL (d) merge_group, entry DELETED — PASSES', async () => {
  const v = await replay('merge_group', Q_DELETED);
  assert(v.ok, `expected pass, got failures=${JSON.stringify(v.failures.map((f) => `${f.tool_id}:${f.state}`))}`);
});
await test('NO LOOSENING — a touched node whose ASSEMBLED receipt does not reproduce still FAILS in pull_request', async () => {
  const { nodes } = selectNodesForContext({ mainContext: false, monolithNodes: MONOLITH, assembledNodes: () => [live('scratch-adder', { sum: 5, doubled: 10 }), live(NET, { net: 6, refused_zero_fx: true }), UNTOUCHED_Q], changedFiles: PR_DIFF });
  const { verdict: v } = await judgeNodes(nodes, Q_DELETED, { mainContext: false, changedFiles: PR_DIFF, recompute, kernelsDir: KDIR });
  assert(!v.ok && v.failures.some((f) => f.tool_id === NET && f.state === 'mismatch'), 'a non-reproducing touched receipt must fail');
});
await test('UNTOUCHED NODES — pull_request keeps the MONOLITH record (same object) for every node the diff does not touch', async () => {
  const assembledDiffers = [live('scratch-adder', { sum: 1 }), live(NET, V2_OUT), live('scratch-adder-q', { sum: 5, doubled: 10 })];
  const { nodes, overlaid } = selectNodesForContext({ mainContext: false, monolithNodes: MONOLITH, assembledNodes: () => assembledDiffers, changedFiles: PR_DIFF });
  assert(nodes[0] === MONOLITH[0] && nodes[2] === MONOLITH[2], 'untouched records must be the monolith objects');
  assert(JSON.stringify(overlaid) === JSON.stringify([NET]), `only the touched node is overlaid, got ${JSON.stringify(overlaid)}`);
});
await test('UNTOUCHED PR — a diff touching no node never assembles and returns the monolith unchanged', async () => {
  let called = false;
  const { nodes, overlaid } = selectNodesForContext({ mainContext: false, monolithNodes: MONOLITH, assembledNodes: () => { called = true; return ASSEMBLED; }, changedFiles: ['tools/other.html'] });
  assert(!called && nodes === MONOLITH && overlaid.length === 0, 'no touched node ⇒ no assembly, monolith as-is');
});
await test('UNDETERMINABLE DIFF — pull_request keeps today\'s monolith reading (no overlay without a known diff)', async () => {
  let called = false;
  const { nodes } = selectNodesForContext({ mainContext: false, monolithNodes: MONOLITH, assembledNodes: () => { called = true; return ASSEMBLED; }, changedFiles: null });
  assert(!called && nodes === MONOLITH, 'null diff ⇒ monolith as-is');
});
await test('MAIN / merge_group — never overlays, whatever the diff', async () => {
  let called = false;
  const { nodes } = selectNodesForContext({ mainContext: true, monolithNodes: MONOLITH, assembledNodes: () => { called = true; return ASSEMBLED; }, changedFiles: PR_DIFF });
  assert(!called && nodes === MONOLITH, 'main context reads its tree as-is');
});
await test('NEW / REMOVED touched nodes follow the assembled tree (merge_group examines exactly that set)', async () => {
  const { nodes } = selectNodesForContext({ mainContext: false, monolithNodes: MONOLITH, assembledNodes: () => [MONOLITH[0], live('art-999-scratch-new', { x: 1 }), UNTOUCHED_Q], changedFiles: [`chaingraph/graph/nodes/${NET}.json`, 'chaingraph/graph/nodes/art-999-scratch-new.json'] });
  const ids = nodes.map((n) => n.tool_id);
  assert(!ids.includes(NET), 'a touched node absent from the assembled tree is not examined');
  assert(ids.includes('art-999-scratch-new'), 'a touched node new in the assembled tree is examined');
});

rmSync(TMP, { recursive: true, force: true });
console.log(`\n${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
