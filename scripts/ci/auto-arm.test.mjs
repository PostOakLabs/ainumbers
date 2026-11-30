// Fixture tests for auto-arm.mjs decide(): one GREEN case plus a RED case for
// each of conditions (a)-(f), and the serial baton order.
import test from 'node:test';
import assert from 'node:assert/strict';
import { decide, isLineageClass, lineageKind, sharedFiles, parallelSlotBlocker, SHARED_RESIDUAL,
  decideLabeled, pickLineageHead, ELIGIBLE_LABEL, EMPTY_CHECKS_STALE_MS } from './auto-arm.mjs';

const TIP = 'aaaa';
const green = [{ name: 'ci', bucket: 'pass' }, { name: 'lint', bucket: 'skipping' }];
const mkPr = (o = {}) => ({ number: 1, branch: 'b1', isDraft: false, labels: [], files: ['tools/x.html'], ...o });
const mkCtx = (o = {}) => ({
  allow: { prs: { b1: 'ROW-1', k1: 'ROW-K1', k2: 'ROW-K2' }, lineage: ['k1', 'k2'] },
  mainTip: TIP, mergeFirstParent: TIP, openBranches: ['b1', 'k1', 'k2'], otherLineageArmed: false, ...o,
});

test('GREEN: allowlisted, green, fresh -> arm', () => {
  assert.equal(decide(mkPr(), green, mkCtx()).action, 'arm');
});
test('(a) RED: a required check failing/pending -> wait', () => {
  const r = decide(mkPr(), [{ name: 'ci', bucket: 'fail' }], mkCtx());
  assert.equal(r.action, 'wait'); assert.match(r.reason, /ci=fail/);
  assert.match(decide(mkPr(), [{ name: 'ci', bucket: 'pending' }], mkCtx()).reason, /ci=pending/);
  assert.equal(decide(mkPr(), [], mkCtx()).reason, 'no-required-checks-reported');
});
test('(b) RED: stale merge ref -> update-branch; missing ref -> update-branch', () => {
  assert.equal(decide(mkPr(), green, mkCtx({ mergeFirstParent: 'bbbb' })).action, 'update-branch');
  assert.equal(decide(mkPr(), green, mkCtx({ mergeFirstParent: null })).action, 'update-branch');
});
test('(b) not-green stale PR waits, does not update', () => {
  assert.equal(decide(mkPr(), [{ name: 'ci', bucket: 'fail' }], mkCtx({ mergeFirstParent: 'bbbb' })).action, 'wait');
});
test('(c) RED: branch not in allowlist -> skip, never touched', () => {
  assert.equal(decide(mkPr({ branch: 'rogue' }), green, mkCtx()).action, 'skip');
});
test('(d) RED: touches .github/workflows -> wait', () => {
  const r = decide(mkPr({ files: ['.github/workflows/x.yml'] }), green, mkCtx());
  assert.equal(r.action, 'wait'); assert.match(r.reason, /workflows/);
});
test('(e) RED: lineage PR with another lineage PR armed/queued -> wait', () => {
  const pr = mkPr({ branch: 'k1', files: ['chaingraph/kernels/a.mjs'] });
  assert.equal(decide(pr, green, mkCtx()).action, 'arm');
  assert.equal(decide(pr, green, mkCtx({ otherLineageArmed: true })).action, 'wait');
  assert.equal(decide(mkPr({ branch: 'k1', files: ['registry/r.json'] }), green, mkCtx({ otherLineageArmed: true })).action, 'wait');
});
test('(e) non-lineage PR is not blocked by an armed lineage PR', () => {
  assert.equal(decide(mkPr(), green, mkCtx({ otherLineageArmed: true })).action, 'arm');
});
test('(f) RED: draft, hold label -> wait', () => {
  assert.equal(decide(mkPr({ isDraft: true }), green, mkCtx()).reason, 'draft');
  assert.equal(decide(mkPr({ labels: ['hold'] }), green, mkCtx()).reason, 'hold-label');
});
test('already labelled -> wait, labels never removed', () => {
  assert.equal(decide(mkPr({ labels: ['automerge'] }), green, mkCtx()).reason, 'already-labelled');
});
test('BATON: only first open lineage branch arms; next arms after first leaves', () => {
  const k1 = mkPr({ number: 11, branch: 'k1', files: ['chaingraph/kernels/a.mjs'] });
  const k2 = mkPr({ number: 12, branch: 'k2', files: ['registry/b.json'] });
  assert.equal(decide(k2, green, mkCtx()).action, 'wait');
  assert.match(decide(k2, green, mkCtx()).reason, /baton-held-by:k1/);
  assert.equal(decide(k1, green, mkCtx()).action, 'arm');
  // k1 merged: no longer open -> k2 is first
  assert.equal(decide(k2, green, mkCtx({ openBranches: ['b1', 'k2'] })).action, 'arm');
});
test('isLineageClass', () => {
  assert.equal(isLineageClass(['chaingraph/kernels/x.mjs']), true);
  assert.equal(isLineageClass(['registry/x']), true);
  assert.equal(isLineageClass(['tools/x.html']), false);
});

// ---- parallel mainside slots (opt-in via ctx.lineageParallel) ----
const K = (n) => `chaingraph/kernels/art-${n}.mjs`;
const par = { max: 2 };
const armed = (...nums) => nums.map((n) => ({ number: 100 + n, files: [K(n)] }));
const mk = (n, extra = []) => mkPr({ number: n, branch: n === 1 ? 'k1' : 'k2', files: [K(n), ...extra] });

test('lineageKind: mainside, serial, none', () => {
  assert.equal(lineageKind([K(1), 'tools/1.html']), 'mainside');
  assert.equal(lineageKind([K(1), 'registry/kernel/a.json']), 'serial');
  assert.equal(lineageKind([K(1), 'chaingraph/kernels/registry-lineage-records.json']), 'serial');
  assert.equal(lineageKind([K(1), 'chaingraph/receipt-bundles/1-x.bundle.json']), 'serial');
  assert.equal(lineageKind([K(1), ...Array.from({ length: 99 }, (_, i) => `tools/${i}.html`)]), 'serial');
  assert.equal(lineageKind(['tools/1.html']), 'none');
  assert.equal(lineageKind(['chaingraph/receipt-bundles/1-x.bundle.json']), 'none');
});
test('sharedFiles counts the residual files whenever either PR touches them', () => {
  assert.deepEqual(sharedFiles([K(1)], [K(2)]), []);
  assert.deepEqual(sharedFiles([K(1), 'x'], [K(2), 'x']), ['x']);
  for (const r of SHARED_RESIDUAL) {
    assert.deepEqual(sharedFiles([K(1), r], [K(2)]), [r]);
    assert.deepEqual(sharedFiles([K(1)], [K(2), r]), [r]);
  }
});
test('parallel OFF (default): a second mainside lineage PR still waits behind the baton and an armed PR', () => {
  const k2 = mk(2);
  assert.match(decide(k2, green, mkCtx({ armedLineage: armed(1), otherLineageArmed: true })).reason, /baton-held-by:k1/);
  const k1 = mk(1);
  assert.equal(decide(k1, green, mkCtx({ armedLineage: armed(9), otherLineageArmed: true })).action, 'wait');
});
test('parallel ON: mainside PR skips the baton and arms beside one other mainside PR', () => {
  const k2 = mk(2);
  const r = decide(k2, green, mkCtx({ lineageParallel: par, armedLineage: armed(1), otherLineageArmed: true }));
  assert.equal(r.action, 'arm'); assert.match(r.reason, /lineage-parallel/);
  assert.equal(decide(k2, green, mkCtx({ lineageParallel: par, armedLineage: [], otherLineageArmed: false })).action, 'arm');
});
test('parallel ON: max armed reached, serial armed, residual overlap and file overlap all wait', () => {
  const k2 = mk(2);
  const full = decide(k2, green, mkCtx({ lineageParallel: par, armedLineage: armed(1, 3), otherLineageArmed: true }));
  assert.match(full.reason, /^lineage-parallel-full:2[/]2$/);
  const ser = [{ number: 150, files: [K(7), 'registry/kernel/z.json'] }];
  assert.match(decide(k2, green, mkCtx({ lineageParallel: par, armedLineage: ser, otherLineageArmed: true })).reason, /^another-lineage-pr-armed-or-queued:#150/);
  const resid = decide(mk(2, [SHARED_RESIDUAL[0]]), green, mkCtx({ lineageParallel: par, armedLineage: armed(1), otherLineageArmed: true }));
  assert.match(resid.reason, /^lineage-overlap-with:#101:/);
  const theirs = [{ number: 160, files: [K(8), SHARED_RESIDUAL[2]] }];
  assert.match(decide(k2, green, mkCtx({ lineageParallel: par, armedLineage: theirs, otherLineageArmed: true })).reason, /^lineage-overlap-with:#160:/);
  const same = [{ number: 170, files: [K(8), 'tools/shared.html'] }];
  assert.match(decide(mk(2, ['tools/shared.html']), green, mkCtx({ lineageParallel: par, armedLineage: same, otherLineageArmed: true })).reason, /^lineage-overlap-with:#170:tools[/]shared.html/);
});
test('parallel ON: a serial-class PR keeps the baton and needs zero other lineage PRs armed', () => {
  const k1 = mkPr({ number: 1, branch: 'k1', files: [K(1), 'registry/kernel/a.json'] });
  assert.equal(decide(k1, green, mkCtx({ lineageParallel: par, armedLineage: [], otherLineageArmed: false })).action, 'arm');
  assert.equal(decide(k1, green, mkCtx({ lineageParallel: par, armedLineage: armed(5), otherLineageArmed: true })).action, 'wait');
  const k2 = mkPr({ number: 2, branch: 'k2', files: [K(2), 'registry/kernel/b.json'] });
  assert.match(decide(k2, green, mkCtx({ lineageParallel: par })).reason, /baton-held-by:k1/);
});
test('parallel ON without an armed list fails closed', () => {
  assert.equal(decide(mk(2), green, mkCtx({ lineageParallel: par, otherLineageArmed: true })).action, 'wait');
});
test('parallel ON: the other gates (checks, stale ref, draft) still apply to a mainside PR', () => {
  const k2 = mk(2);
  assert.equal(decide(k2, [{ name: 'ci', bucket: 'fail' }], mkCtx({ lineageParallel: par })).action, 'wait');
  assert.equal(decide(k2, green, mkCtx({ lineageParallel: par, mergeFirstParent: 'bbbb' })).action, 'update-branch');
  assert.equal(decide(mk(2), green, mkCtx({ lineageParallel: par })).action, 'arm');
});
test('parallelSlotBlocker ignores the PR itself', () => {
  assert.equal(parallelSlotBlocker({ number: 101, files: [K(1)] }, armed(1)), null);
});
test('isLineageClass: tooling-only kernels/ files are exempt', () => {
  const K = 'chaingraph/kernels/';
  // tooling-only change set is not lineage
  assert.equal(isLineageClass([
    K + 'gen-foo.mjs', K + 'lint-bar.mjs', K + 'fix-baz.mjs', K + 'check-q.mjs',
    K + 'x.test.mjs', K + 'y.selftest.mjs', 'scripts/preflight.mjs',
  ]), false);
  // shared hash helper alone is exempt, but with registry/ it is lineage
  assert.equal(isLineageClass([K + '_hash.mjs']), false);
  assert.equal(isLineageClass([K + '_hash.mjs', 'registry/a.json']), true);
  // gen-index.mjs is not exempt
  assert.equal(isLineageClass([K + 'gen-index.mjs']), true);
  // kernel plus lint stays lineage
  assert.equal(isLineageClass([K + 'art-1.kernel.mjs', K + 'lint-x.mjs']), true);
  // other lineage paths stay lineage
  assert.equal(isLineageClass([K + 'index.mjs']), true);
  assert.equal(isLineageClass([K + '_other.mjs']), true);
  assert.equal(isLineageClass([K + 'fixtures/a.json']), true);
  assert.equal(isLineageClass([K + 'sub/lint-x.mjs']), true);
});

// --- Label eligibility (AUTO-ARM-LABEL-ELIGIBILITY-1) ---------------------
const L = ELIGIBLE_LABEL;
const red = [{ name: 'ci', bucket: 'fail' }];
const pending = [{ name: 'ci', bucket: 'pending' }];
const lctx = (o = {}) => ({ mainTip: TIP, mergeFirstParent: TIP, lineageHead: null, armedLineage: [], ...o });
const kpr = (n, files = ['chaingraph/kernels/a.mjs'], o = {}) => mkPr({ number: n, branch: `k${n}`, labels: [L], files, ...o });

test('LABEL: no auto-arm label -> skip, even if green and fresh', () => {
  assert.equal(decideLabeled(mkPr(), green, lctx()).action, 'skip');
});
test('LABEL: labelled non-lineage PR, green + fresh -> arm; gates still apply', () => {
  const pr = mkPr({ labels: [L] });
  assert.equal(decideLabeled(pr, green, lctx()).action, 'arm');
  assert.equal(decideLabeled(pr, red, lctx()).action, 'wait');
  assert.equal(decideLabeled(pr, [], lctx()).reason, 'no-required-checks-reported');
  assert.equal(decideLabeled(pr, green, lctx({ mergeFirstParent: 'bbbb' })).action, 'update-branch');
  assert.equal(decideLabeled(mkPr({ labels: [L, 'hold'] }), green, lctx()).reason, 'hold-label');
  assert.equal(decideLabeled(mkPr({ labels: [L], isDraft: true }), green, lctx()).reason, 'draft');
  assert.equal(decideLabeled(mkPr({ labels: [L, 'automerge'] }), green, lctx()).reason, 'already-labelled');
  assert.match(decideLabeled(mkPr({ labels: [L], files: ['.github/workflows/x.yml'] }), green, lctx()).reason, /workflows/);
});
test('HEAD: oldest non-red eligible lineage PR is the head; pending head keeps it', () => {
  const prs = [kpr(30), kpr(10), kpr(20)];
  const checks = { 10: pending, 20: green, 30: green };
  assert.equal(pickLineageHead(prs, (n) => checks[n]), 10);
  // younger green PR waits behind the pending head
  assert.match(decideLabeled(kpr(20), green, lctx({ lineageHead: 10 })).reason, /lineage-head-is:#10/);
});
test('HEAD: a red head loses the head to the next oldest', () => {
  const prs = [kpr(10), kpr(20)];
  assert.equal(pickLineageHead(prs, (n) => (n === 10 ? red : green)), 20);
});
test('HEAD: an armed or queued head hands the head on', () => {
  assert.equal(pickLineageHead([kpr(10, undefined, { labels: [L, 'automerge'] }), kpr(20)], () => green), 20);
  assert.equal(pickLineageHead([kpr(10), kpr(20)], () => green, new Set([10])), 20);
});
test('HEAD: unlabelled, draft and held lineage PRs are never the head', () => {
  const prs = [mkPr({ number: 5, files: ['chaingraph/kernels/a.mjs'] }), kpr(6, undefined, { isDraft: true }),
    kpr(7, undefined, { labels: [L, 'hold'] }), kpr(8)];
  assert.equal(pickLineageHead(prs, () => green), 8);
  assert.equal(pickLineageHead([mkPr({ labels: [L] })], () => green), null);
});
test('OVERLAP: lineage head waits while an armed lineage PR shares a file; disjoint arms', () => {
  const pr = kpr(10, ['chaingraph/kernels/a.mjs']);
  assert.match(decideLabeled(pr, green, lctx({ lineageHead: 10, armedLineage: [{ number: 9, files: ['chaingraph/kernels/a.mjs'] }] })).reason,
    /lineage-overlap-with:#9/);
  assert.match(decideLabeled(pr, green, lctx({ lineageHead: 10, armedLineage: [{ number: 9, files: [SHARED_RESIDUAL[0]] }] })).reason,
    /lineage-overlap-with:#9/);
  assert.equal(decideLabeled(pr, green, lctx({ lineageHead: 10, armedLineage: [{ number: 9, files: ['chaingraph/kernels/b.mjs'] }], lineageParallel: par })).action,
    'arm');
});
test('OVERLAP: non-lineage PRs ignore the head and the overlap rule', () => {
  assert.equal(decideLabeled(mkPr({ labels: [L] }), green, lctx({ lineageHead: 99, armedLineage: [{ number: 9, files: ['tools/x.html'] }] })).action,
    'arm');
});
// --- PR-3323-DECIDE-LABELED-CURE-1: restored legacy safeguards ---
test('CURE: a fork or foreign head waits; the repo owner head arms', () => {
  const pr = mkPr({ labels: [L], headOwner: 'someone-else' });
  assert.equal(decideLabeled(pr, green, lctx({ repoOwner: 'PostOakLabs' })).reason, 'fork-or-foreign-head');
  assert.equal(decideLabeled({ ...pr, headOwner: undefined }, green, lctx({ repoOwner: 'PostOakLabs' })).reason, 'fork-or-foreign-head');
  assert.equal(decideLabeled({ ...pr, headOwner: 'PostOakLabs' }, green, lctx({ repoOwner: 'PostOakLabs' })).action, 'arm');
});
test('CURE: a third lineage PR waits on the parallel cap', () => {
  const two = [{ number: 8, files: ['chaingraph/kernels/x.mjs'] }, { number: 9, files: ['chaingraph/kernels/y.mjs'] }];
  const pr = kpr(10, ['chaingraph/kernels/z.mjs']);
  assert.match(decideLabeled(pr, green, lctx({ lineageHead: 10, armedLineage: two, lineageParallel: par })).reason, /lineage-parallel-full:2\/2/);
  assert.equal(decideLabeled(pr, green, lctx({ lineageHead: 10, armedLineage: two.slice(0, 1), lineageParallel: par })).action, 'arm');
});
test('CURE: a 100-file PR waits at the file cap', () => {
  const files = ['chaingraph/kernels/a.mjs', ...Array.from({ length: 99 }, (_, i) => `docs/f${i}.md`)];
  const pr = kpr(10, files);
  const other = [{ number: 9, files: ['chaingraph/kernels/b.mjs'] }];
  // R5 (RISC0-310-R5-BATCH-ROUTE-1: FILE_CAP fails closed for every class) beats the label; seat ruling 2026-11-30.
  assert.match(decideLabeled(pr, green, lctx({ lineageHead: 10, armedLineage: [] })).reason, /file-list-at-cap:100>=100/);
  assert.equal(decideLabeled(pr, green, lctx({ lineageHead: 10, armedLineage: [] })).action, 'wait');
});
const capFiles = () => ['chaingraph/kernels/a.mjs', ...Array.from({ length: 99 }, (_, i) => `docs/f${i}.md`)];
test('CAP-SKIP: an at-cap head is skipped and logged, so the next lineage PR becomes head', () => {
  const lines = [];
  assert.equal(pickLineageHead([kpr(10, capFiles()), kpr(20)], () => green, new Set(), (l) => lines.push(l)), 20);
  assert.equal(lines.length, 1);
  assert.match(lines[0], /#10.*file-list-at-cap:100>=100/);
});
test('CAP-SKIP: the skipped at-cap PR itself still waits and never arms', () => {
  const pr = kpr(10, capFiles());
  const d = decideLabeled(pr, green, lctx({ lineageHead: 10, armedLineage: [] }));
  assert.equal(d.action, 'wait');
  assert.match(d.reason, /^file-list-at-cap:100>=100/);
});
test('CURE: a workflow-touching head is skipped, so the next PR becomes head', () => {
  const lines = [];
  const prs = [kpr(10, ['chaingraph/kernels/a.mjs', '.github/workflows/x.yml']), kpr(20)];
  assert.equal(pickLineageHead(prs, () => green, new Set(), (l) => lines.push(l)), 20);
  assert.equal(lines.length, 1);
  assert.match(lines[0], /#10.*workflows/);
});
test('CURE: a no-checks head is skipped, so the next PR becomes head', () => {
  const lines = [];
  const checks = { 10: [], 20: green };
  const old = { headCommittedAt: Date.now() - 2 * EMPTY_CHECKS_STALE_MS };
  assert.equal(pickLineageHead([kpr(10, undefined, old), kpr(20)], (n) => checks[n], new Set(), (l) => lines.push(l)), 20);
  assert.match(lines[0], /#10.*no-required-checks/);
  assert.equal(pickLineageHead([kpr(10, undefined, old)], () => undefined), null);
});
const NOW = 1_000_000_000_000;
test('EMPTY-CHECKS: a fresh empty-checks head holds the head', () => {
  const prs = [kpr(10, undefined, { headCommittedAt: NOW - 60_000 }), kpr(20)];
  const checks = { 10: [], 20: green };
  assert.equal(pickLineageHead(prs, (n) => checks[n], new Set(), () => {}, NOW), 10);
  assert.equal(decideLabeled(kpr(20), green, lctx({ lineageHead: 10 })).action, 'wait');
});
test('EMPTY-CHECKS: a stale empty-checks head is passed over', () => {
  const prs = [kpr(10, undefined, { headCommittedAt: NOW - EMPTY_CHECKS_STALE_MS - 1 }), kpr(20)];
  const checks = { 10: [], 20: green };
  assert.equal(pickLineageHead(prs, (n) => checks[n], new Set(), () => {}, NOW), 20);
});
test('EMPTY-CHECKS: a missing head time holds the head', () => {
  const checks = { 10: [], 20: green };
  assert.equal(pickLineageHead([kpr(10), kpr(20)], (n) => checks[n], new Set(), () => {}, NOW), 10);
  assert.equal(pickLineageHead([kpr(10, undefined, { headCommittedAt: NaN }), kpr(20)], (n) => checks[n], new Set(), () => {}, NOW), 10);
});
test('PARALLEL: without the opt-in a second mainside PR waits', () => {
  const pr = kpr(10, ['chaingraph/kernels/z.mjs']);
  const one = [{ number: 9, files: ['chaingraph/kernels/y.mjs'] }];
  assert.match(decideLabeled(pr, green, lctx({ lineageHead: 10, armedLineage: one })).reason, /another-lineage-pr-armed-or-queued:#9/);
});
test('PARALLEL: with the opt-in two mainside PRs may arm', () => {
  const pr = kpr(10, ['chaingraph/kernels/z.mjs']);
  const one = [{ number: 9, files: ['chaingraph/kernels/y.mjs'] }];
  assert.equal(decideLabeled(pr, green, lctx({ lineageHead: 10, armedLineage: one, lineageParallel: par })).action, 'arm');
});
test('RISC0-310-R5: compute-proof fixtures are exempt, nothing else under fixtures/ is', () => {
  const K = 'chaingraph/kernels/';
  const batch = ['chaingraph/graph/nodes/art-313-x.json', K + 'fixtures/compute-proof/art-313-x.receipt.json', 'chaingraph/art-313-x.html'];
  assert.equal(isLineageClass(batch), false);
  assert.equal(lineageKind(batch), 'none');
  assert.equal(isLineageClass([K + 'fixtures/art-313-x.fixtures.json']), true);
  assert.equal(isLineageClass([K + 'fixtures/compute-proof-310/a.receipt.json']), true);
  assert.equal(isLineageClass([K + 'fixtures/compute-proof/sub/a.receipt.json']), true);
  assert.equal(isLineageClass([K + 'fixtures/compute-proof/a.receipt.json', K + 'art-1.kernel.mjs']), true);
});
test('RISC0-310-R5: FILE_CAP fails closed for every class (negative control: a 100-file PR)', () => {
  const hundred = Array.from({ length: 100 }, (_, i) => `tools/${i}.html`);
  assert.equal(isLineageClass(hundred), true);
  assert.equal(lineageKind(hundred), 'serial');
  const r = decide(mkPr({ files: hundred }), green, mkCtx());
  assert.equal(r.action, 'wait'); assert.match(r.reason, /^file-list-at-cap:100>=100$/);
  const fixtures = Array.from({ length: 100 }, (_, i) => `chaingraph/kernels/fixtures/compute-proof/n${i}.receipt.json`);
  assert.equal(lineageKind(fixtures), 'serial');
  assert.equal(decide(mkPr({ files: fixtures }), green, mkCtx()).action, 'wait');
  // 99 files is under the cap and classes by content
  assert.equal(lineageKind(hundred.slice(1)), 'none');
  assert.equal(decide(mkPr({ files: hundred.slice(1) }), green, mkCtx()).action, 'arm');
});
// --- PR-3323-MAIN-REFRESH-1-RESUME-1: R5 beats the label ---
test('LABEL x R5: an at-cap labelled PR still waits (FILE_CAP beats the auto-arm label)', () => {
  const hundred = Array.from({ length: 100 }, (_, i) => `tools/${i}.html`);
  const r = decideLabeled(mkPr({ labels: [L], files: hundred }), green, lctx());
  assert.equal(r.action, 'wait'); assert.match(r.reason, /^file-list-at-cap:100>=100$/);
});
test('LABEL x R5: a fixture-only re-seal PR is exempt with or without the label', () => {
  const K = 'chaingraph/kernels/';
  const files = [K + 'fixtures/compute-proof/art-313-x.receipt.json'];
  assert.equal(isLineageClass(files), false);
  assert.equal(decideLabeled(mkPr({ labels: [L], files }), green, lctx()).action, 'arm');
  assert.equal(decide(mkPr({ files }), green, mkCtx()).action, 'arm');
});
