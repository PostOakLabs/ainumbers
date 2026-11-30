#!/usr/bin/env node
/**
 * scripts/ci/pr-sync-main.test.mjs — fixture proof for the decision half of
 * scripts/ci/pr-sync-main.mjs (PR-AUTOFIX-MAIN-MOVED-1).
 *
 * What it proves:
 *   1. decide(): every row class the brief names — behind/clean, dirty in
 *      main-owned paths only, dirty-real, fork, draft, `no-bot-sync` label —
 *      plus the loop/race guards: merge queue, fresh head, attempt cap, and
 *      one real-conflict comment per head.
 *   2. mainOwnedPaths() over a synthetic COVERED: whole-file artifacts in,
 *      per-PR page patchers out, broad report prefixes out, narrow report
 *      prefixes in as prefixes, counts .html pages out (sentinel class).
 *   3. The live SSOT: RESERVATIONS.json, kernels, node shards, node pages and
 *      manifests are never main-owned; mcp/catalog.json, chaingraph.json,
 *      sitemap.xml and .well-known/trust-signals.json are.
 *   4. isSentinelOnlyDiff(): a count-value-only diff is true; any prose change,
 *      an added line, or an empty diff is false.
 *   5. parseMergeTree() against REAL `git merge-tree --write-tree` output from a
 *      throwaway repo (clean merge and a two-path conflict).
 *   6. syncOne() end to end against a local bare remote: a derived-only
 *      conflict is merged (main's side of the derived path, the PR's own
 *      files kept) and pushed; a real conflict pushes nothing; a branch that
 *      moved mid-run rejects the plain push and is flagged as a race. The
 *      legacy id registry: a PR that only added ids gets main's frozen
 *      RESERVATIONS.json plus one shard per added id (one id, two ids); a
 *      same-id shard on main with other content is refused; main's own
 *      check-id-collision --seed-check runs on the merged tree and a failing
 *      seed-check pushes nothing.
 *   7. planReservations() + decide(): adds, collisions (shard and legacy),
 *      removed/re-pointed ids refused; registry + a real conflict stays real.
 *   8. regenGate(): a push:main run waits for the regen on its sha and still
 *      syncs when that regen committed nothing (the run on the regen bot's
 *      own commit); hands off when the regen committed; a timeout or a regen
 *      that never registers still syncs, so the job cannot strand itself.
 *   9. the red-head skip exceptions: every failing step on the head's latest
 *      required run a main-owned freshness step (MAIN_OWNED_FRESHNESS_STEPS,
 *      exact names) or the head's run started before main's latest recovery
 *      from a Scripts Verify red episode, and the skip lifts; a PR-owned
 *      failing step, one unlisted step among listed ones, a run newer than
 *      the recovery, or missing CI facts keep the skip.
 *  10. REGISTRY-KEEP-1: a conflict under the registry/kernel prefix cures the
 *      merged tree in place — the sync runs MAIN's copy of
 *      scripts/gen-registry-kernel-resolve.mjs --write over it, stages the
 *      subdir, and pushes only when --check is clean (the PR's new kernel
 *      record survives, the old digest's orphan is pruned, the commit body
 *      says so, and no gate-file copy leaks into the merge commit); a sync
 *      with no registry paths is unchanged; a forced --check failure (a file
 *      the generator never owns survives --write) refuses with
 *      'registry resolve not clean after sync' and pushes nothing.
 * Run: node scripts/ci/pr-sync-main.test.mjs   (exit 0 = all green)
 */

import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import {
  decide, mainOwnedPaths, sentinelOwnedPaths, isSentinelOnlyDiff, parseMergeTree, syncOne,
  waitForRegen, regenGate, planReservations, shardBytes, RESERVATIONS_LEGACY, SKIP_LABEL, MAX_ATTEMPTS_PER_HEAD, SYNC_ANYWAY_LABEL,
  MAIN_OWNED_FRESHNESS_STEPS, recoveryFromRuns, EJECTED_LABEL, ejectFromMainMove, ejectHoldFor,
} from './pr-sync-main.mjs';
import { holdComment, clearVerdict } from '../mq-eject-hold.mjs';
import { canonicalRecordBytes, NEVER_LIVE_DEPENDENCY_NOTE } from '../gen-registry-kernel-resolve.mjs';
import { sourceDigest } from '../../chaingraph/kernels/_buildid.mjs';
import { gitEnv } from '../_git-env-lib.mjs';

// Every git spawn scrubs the ambient GIT_* env (GIT-ENV-LEAK-SWEEP-1): under
// the pre-push hook those would point at the outer repository, not the fixture.
const G = (args, opts = {}) => execFileSync('git', args, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], env: gitEnv(), ...opts });

let pass = 0, fail = 0;
function t(name, fn) {
  try { fn(); pass++; console.log(`  ✓ ${name}`); } catch (e) { fail++; console.log(`  ✗ ${name}\n    ${e.message.split('\n').join('\n    ')}`); }
}

const NOW = Date.parse('2026-11-03T12:00:00Z');
const OLD = '2026-11-03T10:00:00Z';
const RECOVERED = Date.parse('2026-11-03T11:00:00Z');
// A main-owned freshness step (listed) and a PR-owned one (never listed):
// the exact workflow step names the I/O half would report.
const FRESH_STEP = 'Derived-freshness, index-sync, sitemap (HARD on merge_group)';
const FRESH_STEP_2 = 'chaingraph.json shard freshness (CGSHARD-1 CS-1)';
const PR_STEP = 'Node page accessibility tree (HARD on pull_request — per-PR derivables promotion)';
const pr = (over = {}) => ({
  number: 1, isDraft: false, isCrossRepository: false, baseRefName: 'main', headRefName: 'feat-x',
  labels: [], inMergeQueue: false, headCommittedAt: OLD, ...over,
});
const OWNED = new Set(['mcp/catalog.json', 'sitemap.xml']);
const run = (over) => decide({ behind: true, conflicts: [], mainOwned: OWNED, now: NOW, ...over, pr: pr(over.pr) });

console.log('1. decide()');
t('behind, merges clean → merge-clean', () => {
  const d = run({ behind: true, conflicts: [] });
  assert.equal(d.action, 'merge-clean');
});
t('dirty only in main-owned derived paths → merge-derived with those paths', () => {
  const d = run({ conflicts: ['mcp/catalog.json', 'sitemap.xml'] });
  assert.equal(d.action, 'merge-derived');
  assert.deepEqual(d.paths, ['mcp/catalog.json', 'sitemap.xml']);
});
t('dirty in a real path (even alongside derived ones) → conflict-real naming only the real paths, notify', () => {
  const d = run({ conflicts: ['mcp/catalog.json', 'chaingraph/graph/RESERVATIONS.json'] });
  assert.equal(d.action, 'conflict-real');
  assert.deepEqual(d.paths, ['chaingraph/graph/RESERVATIONS.json']);
  assert.equal(d.notify, true);
});
t('real conflict already commented for this head → still conflict-real, notify false', () => {
  const d = run({ conflicts: ['scripts/x.mjs'], notified: true });
  assert.equal(d.action, 'conflict-real');
  assert.equal(d.notify, false);
});
t('sentinel-eligible page counts as resolvable only when listed in sentinelOk', () => {
  assert.equal(run({ conflicts: ['about.html'] }).action, 'conflict-real');
  assert.equal(run({ conflicts: ['about.html'], sentinelOk: new Set(['about.html']) }).action, 'merge-derived');
});
t('fork → skip fork (even when dirty)', () => {
  assert.deepEqual(run({ pr: { isCrossRepository: true }, conflicts: ['x'] }), { action: 'skip', reason: 'fork', paths: [] });
});
t('draft → skip draft', () => {
  assert.equal(run({ pr: { isDraft: true } }).reason, 'draft');
});
t(`labelled ${SKIP_LABEL} → skip label`, () => {
  assert.equal(run({ pr: { labels: ['automerge', SKIP_LABEL] } }).reason, `label:${SKIP_LABEL}`);
});
// BOT-SYNC-OPTOUT-DERIVED-CONFLICT-1: the opt-out yields only to a conflict
// that sits entirely in main-owned derived paths (or sentinel-only pages).
t(`${SKIP_LABEL} + conflict only in main-owned derived paths → merge-derived (armed too)`, () => {
  for (const labels of [[SKIP_LABEL], ['automerge', SKIP_LABEL]]) {
    const d = run({ pr: { labels }, conflicts: ['mcp/catalog.json', 'sitemap.xml'] });
    assert.equal(d.action, 'merge-derived');
    assert.deepEqual(d.paths, ['mcp/catalog.json', 'sitemap.xml']);
  }
});
t(`${SKIP_LABEL} + conflict only in a sentinel-only page → merge-derived`, () => {
  const d = run({ pr: { labels: [SKIP_LABEL] }, conflicts: ['tools/x.html'], sentinelOk: new Set(['tools/x.html']) });
  assert.equal(d.action, 'merge-derived');
});
t(`${SKIP_LABEL} + a real conflict beside derived ones → still skip label (no comment)`, () => {
  assert.equal(run({ pr: { labels: [SKIP_LABEL] }, conflicts: ['mcp/catalog.json', 'chaingraph/kernels/a.kernel.mjs'] }).reason, `label:${SKIP_LABEL}`);
});
t(`${SKIP_LABEL} + the legacy id registry conflict → still skip label`, () => {
  assert.equal(run({ pr: { labels: [SKIP_LABEL] }, conflicts: [RESERVATIONS_LEGACY] }).reason, `label:${SKIP_LABEL}`);
});
t(`${SKIP_LABEL} + clean BEHIND or unknown merge → still skip label`, () => {
  assert.equal(run({ pr: { labels: [SKIP_LABEL] }, conflicts: [] }).reason, `label:${SKIP_LABEL}`);
  assert.equal(run({ pr: { labels: [SKIP_LABEL] }, conflicts: null }).reason, `label:${SKIP_LABEL}`);
});
t(`${SKIP_LABEL} + derived-only conflict still honours queue, fresh-head and attempt guards`, () => {
  const c = ['mcp/catalog.json'];
  assert.equal(run({ pr: { labels: [SKIP_LABEL], inMergeQueue: true }, conflicts: c }).reason, 'in-merge-queue');
  assert.equal(run({ pr: { labels: [SKIP_LABEL] }, conflicts: c, attempts: MAX_ATTEMPTS_PER_HEAD }).reason, `attempts:${MAX_ATTEMPTS_PER_HEAD}`);
  assert.equal(run({ pr: { labels: [SKIP_LABEL], headCommittedAt: new Date(NOW - 60_000).toISOString() }, conflicts: c }).reason, 'fresh-head');
});
t('in the merge queue → skip (a push would eject it)', () => {
  assert.equal(run({ pr: { inMergeQueue: true } }).reason, 'in-merge-queue');
});
t('head already contains main → skip current', () => {
  assert.equal(run({ behind: false, conflicts: [] }).reason, 'current');
});
t('merge prediction failed (null) → skip merge-unknown, never acts blind', () => {
  assert.equal(run({ conflicts: null }).reason, 'merge-unknown');
});
t('base not main → skip', () => {
  assert.equal(run({ pr: { baseRefName: 'release' } }).reason, 'base-not-main');
});
t(`attempt cap: ${MAX_ATTEMPTS_PER_HEAD} failed attempts on this head → skip; one fewer → acts`, () => {
  assert.equal(run({ attempts: MAX_ATTEMPTS_PER_HEAD }).reason, `attempts:${MAX_ATTEMPTS_PER_HEAD}`);
  assert.equal(run({ attempts: MAX_ATTEMPTS_PER_HEAD - 1 }).action, 'merge-clean');
});
t('fresh head (builder may still be pushing) → skip; same head past the window → acts', () => {
  assert.equal(run({ pr: { headCommittedAt: '2026-11-03T11:55:00Z' } }).reason, 'fresh-head');
  assert.equal(run({ pr: { headCommittedAt: '2026-11-03T11:55:00Z' }, minHeadAgeMs: 60_000 }).action, 'merge-clean');
});
t('CI pending on a recent head → skip checks-running; pending past the window → acts', () => {
  assert.equal(run({ pr: { checksState: 'PENDING', headCommittedAt: '2026-11-03T11:30:00Z' } }).reason, 'checks-running');
  assert.equal(run({ pr: { checksState: 'PENDING', headCommittedAt: OLD } }).action, 'merge-clean');
});
t('armed + BEHIND clean → skip (queue rebuilds); armed + derived-DIRTY still acts (queue cannot take a conflict)', () => {
  assert.equal(run({ pr: { labels: ['automerge'] } }).reason, 'armed-queue-rebuilds');
  assert.equal(run({ pr: { labels: ['automerge'] }, conflicts: ['mcp/catalog.json'] }).action, 'merge-derived');
});
t('red head, clean BEHIND, main touched nothing the PR touches → skip red-head-no-shared-files', () => {
  for (const checksState of ['FAILURE', 'ERROR']) {
    assert.equal(run({ pr: { checksState }, sharedFiles: [] }).reason, 'red-head-no-shared-files');
  }
});
t('red + CONFLICTING (derived-dirty or real) → still syncs / reports as before', () => {
  assert.equal(run({ pr: { checksState: 'FAILURE' }, conflicts: ['mcp/catalog.json'], sharedFiles: [] }).action, 'merge-derived');
  assert.equal(run({ pr: { checksState: 'FAILURE' }, conflicts: ['scripts/x.mjs'], sharedFiles: [] }).action, 'conflict-real');
});
t('red + main touched a file the PR also touches → syncs', () => {
  assert.equal(run({ pr: { checksState: 'FAILURE' }, sharedFiles: ['scripts/x.mjs'] }).action, 'merge-clean');
});
t(`red + ${SYNC_ANYWAY_LABEL} label → syncs`, () => {
  assert.equal(run({ pr: { checksState: 'FAILURE', labels: [SYNC_ANYWAY_LABEL] }, sharedFiles: [] }).action, 'merge-clean');
});
t('red + overlap unknown (null/undefined) → syncs, never skips blind', () => {
  assert.equal(run({ pr: { checksState: 'FAILURE' }, sharedFiles: null }).action, 'merge-clean');
  assert.equal(run({ pr: { checksState: 'FAILURE' } }).action, 'merge-clean');
});
t('pending-past-window / no rollup → unchanged behaviour even with no shared files', () => {
  for (const checksState of ['PENDING', null]) {
    assert.equal(run({ pr: { checksState }, sharedFiles: [] }).action, 'merge-clean');
  }
});
// BOT-SYNC-GREEN-SKIP-1: a clean merge of main into an unarmed GREEN head
// only restarts CI (strict up-to-date is off; the queue tests on main).
t('green + clean BEHIND, main touched none of the PR files → skip green-queue-rebuilds', () => {
  assert.deepEqual(run({ pr: { checksState: 'SUCCESS' }, sharedFiles: [] }), { action: 'skip', reason: 'green-queue-rebuilds', paths: [] });
  assert.equal(run({ pr: { checksState: 'SUCCESS', headCommittedAt: OLD }, sharedFiles: [] }).reason, 'green-queue-rebuilds');
});
t('green + main changed a file the PR also changes → syncs (its green may not hold on main)', () => {
  assert.equal(run({ pr: { checksState: 'SUCCESS' }, sharedFiles: ['scripts/x.mjs'] }).action, 'merge-clean');
});
t('green + overlap unknown (null/undefined) → syncs, never skips blind', () => {
  assert.equal(run({ pr: { checksState: 'SUCCESS' }, sharedFiles: null }).action, 'merge-clean');
  assert.equal(run({ pr: { checksState: 'SUCCESS' } }).action, 'merge-clean');
});
// LINEAGE-SYNC-REFRESH-1129 (staged 2026-11-29): the green skip parks a green
// conflict-free lineage-class PR forever once main moves — lineage-arm keeps
// the fresh-ref rule (MERGE-LANE-STALE-REF-1) and refuses to arm a stale
// merge ref, so the PR waits for a hand label (#3404 sat 05:00-05:38Z in
// exactly this state; #3372 stalled 2h45m the same way). For that one class
// pr-sync acts as the update-branch: the existing clean-sync action, reason
// lineage-stale-merge-ref; every other green PR keeps the skip. The
// RED control replays #3404: green SUCCESS, no conflicts, sharedFiles [],
// lineage-class files, merge-ref first parent 2552ba3090… != main e9be3a9ac2….
const LIN = [
  'chaingraph/kernels/art-215-reg-z-appendix-j-apr.kernel.mjs',
  'chaingraph/receipt-bundles/art-215-reg-z-appendix-j-apr.bundle.json',
  'chaingraph/graph/nodes/art-215-reg-z-appendix-j-apr.json',
  'chaingraph/art-215-reg-z-appendix-j-apr.html',
];
const SHA_STALE = '2552ba3090aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const SHA_MAIN = 'e9be3a9ac2bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
// #3404's own classification path: 104 files, none under chaingraph/kernels/
// or registry/, lineage-class via auto-arm's file-cap rule alone (>= 100).
const CAP104 = Array.from({ length: 104 }, (_, i) => `chaingraph/fv/dafny/n${i}/model.dfy`);
t('RED control (#3404 05:00-05:38Z state): green lineage PR, merge-ref first parent not main tip → merge-clean lineage-stale-merge-ref', () => {
  assert.deepEqual(
    run({ pr: { checksState: 'SUCCESS' }, sharedFiles: [], files: LIN, mergeRefFirstParent: SHA_STALE, mainTip: SHA_MAIN }),
    { action: 'merge-clean', reason: 'lineage-stale-merge-ref', paths: [] },
  );
});
t('RED control variant: lineage-class via the file cap (104 files, no kernels/registry path) → same refresh', () => {
  assert.equal(
    run({ pr: { checksState: 'SUCCESS' }, sharedFiles: [], files: CAP104, mergeRefFirstParent: SHA_STALE, mainTip: SHA_MAIN }).reason,
    'lineage-stale-merge-ref',
  );
});
t('a non-lineage green PR still skips, byte-identical to today (a stale merge ref alone is not enough)', () => {
  assert.deepEqual(
    run({ pr: { checksState: 'SUCCESS' }, sharedFiles: [], files: ['tools/1-x.html', 'oss/fv-dafny/model.dfy'], mergeRefFirstParent: SHA_STALE, mainTip: SHA_MAIN }),
    { action: 'skip', reason: 'green-queue-rebuilds', paths: [] },
  );
});
t('a lineage green PR with a FRESH merge ref (first parent == main tip) still skips', () => {
  assert.deepEqual(
    run({ pr: { checksState: 'SUCCESS' }, sharedFiles: [], files: LIN, mergeRefFirstParent: SHA_MAIN, mainTip: SHA_MAIN }),
    { action: 'skip', reason: 'green-queue-rebuilds', paths: [] },
  );
});
t('an unreadable merge ref still skips, naming why (fail to the cheaper path, never a blind sync storm)', () => {
  assert.deepEqual(
    run({ pr: { checksState: 'SUCCESS' }, sharedFiles: [], files: LIN, mergeRefFirstParent: null, mergeRefReadError: 'no refs/pull/3404/merge ref' }),
    { action: 'skip', reason: 'green-queue-rebuilds (merge-ref unreadable: no refs/pull/3404/merge ref)', paths: [] },
  );
});
t('an armed green lineage PR with a stale merge ref still skips (the queue rebuilds it; the refresh is for unarmed PRs)', () => {
  assert.equal(
    run({ pr: { checksState: 'SUCCESS', labels: ['automerge'] }, sharedFiles: [], files: LIN, mergeRefFirstParent: SHA_STALE, mainTip: SHA_MAIN }).reason,
    'armed-queue-rebuilds',
  );
});
// Eject hold: force a sync only when the hold says main moving on caused the
// eject (the shared rule that also lifts the hold), and before the armed skip,
// since a real ejected PR keeps `automerge`. Fixtures come from
// mq-eject-hold.mjs's own writer.
const EJ_HEAD = 'cf945547ba9de296aa36c600052a42b8249edbc0';
const hold = (kind, step = 'scripts-verify / Full preflight') => holdComment({ workflow: 'Scripts Verify', step, runId: '45585938105', sha: EJ_HEAD, kind });
const DERIVED = hold('derived-gate');
const OWN = hold('other', 'scripts-verify / MCP output-schema coverage');
// A dead-link eject is classed `other`, but main owns the step.
const DEAD_LINK = hold('other', 'CSP + copy-hallmarks + dead-link + chrome gates / Dead-link gate');
// #3278's real comment, written before the class field existed.
const HOLD_3278 = 'merge-queue: ejected for a failed check (workflow HTML Verify, step CSP + copy-hallmarks + dead-link + chrome gates / Dead-link gate, run 45585938105), head cf945547ba9de296aa36c600052a42b8249edbc0. Not re-armed at this head: push a new commit to clear the `mq-ejected` label.';
t('ejectHoldFor returns the newest hold comment at this head only', () => {
  assert.equal(ejectHoldFor([DERIVED], EJ_HEAD), DERIVED);
  assert.equal(ejectHoldFor(['other', OWN, DEAD_LINK], EJ_HEAD), DEAD_LINK);
  assert.equal(ejectHoldFor([DERIVED], 'aaaaaaa'), null);
  assert.equal(ejectHoldFor(['bot-sync: real conflict'], EJ_HEAD), null);
  assert.equal(ejectHoldFor(null, EJ_HEAD), null);
});
t('ejectFromMainMove: derived-gate class or a main-owned step (dead-link included) yes, PR-owned no', () => {
  assert.equal(ejectFromMainMove(DERIVED), true);
  assert.equal(ejectFromMainMove(DEAD_LINK), true);
  assert.equal(ejectFromMainMove(HOLD_3278), true);
  assert.equal(ejectFromMainMove(hold('other', `scripts-verify / ${FRESH_STEP}`)), true);
  assert.equal(ejectFromMainMove(OWN), false);
  assert.equal(ejectFromMainMove(hold(undefined)), false);
  assert.equal(ejectFromMainMove(null), false);
});
t(`armed + ${EJECTED_LABEL} + main-moved cause → syncs (eject check runs before the armed skip)`, () => {
  assert.equal(run({ pr: { checksState: 'SUCCESS', labels: ['automerge', EJECTED_LABEL] }, sharedFiles: [], ejectHold: DERIVED }).action, 'merge-clean');
});
t(`armed + ${EJECTED_LABEL} + dead-link eject (class other) → syncs, and the hold lifts on that sync`, () => {
  assert.equal(run({ pr: { checksState: 'SUCCESS', labels: ['automerge', EJECTED_LABEL] }, sharedFiles: [], ejectHold: DEAD_LINK }).action, 'merge-clean');
  const same = { files: [{ filename: 'tools/700-x.html', status: 'modified', sha: 'b1' }], complete: true };
  assert.equal(clearVerdict({ holdBody: DEAD_LINK, before: same, after: same }).clear, true);
});
t(`armed + ${EJECTED_LABEL} + PR-owned cause or no hold → still skip armed (the hold would stay)`, () => {
  assert.equal(run({ pr: { checksState: 'SUCCESS', labels: ['automerge', EJECTED_LABEL] }, sharedFiles: [], ejectHold: OWN }).reason, 'armed-queue-rebuilds');
  assert.equal(run({ pr: { checksState: 'SUCCESS', labels: ['automerge', EJECTED_LABEL] }, sharedFiles: [] }).reason, 'armed-queue-rebuilds');
});
t(`green unarmed + ${EJECTED_LABEL}: main-moved cause syncs, PR-owned cause takes the green skip`, () => {
  assert.equal(run({ pr: { checksState: 'SUCCESS', labels: [EJECTED_LABEL] }, sharedFiles: [], ejectHold: DEAD_LINK }).action, 'merge-clean');
  assert.equal(run({ pr: { checksState: 'SUCCESS', labels: [EJECTED_LABEL] }, sharedFiles: [], ejectHold: OWN }).reason, 'green-queue-rebuilds');
});
t('an eject hold without the label forces nothing', () => {
  assert.equal(run({ pr: { checksState: 'SUCCESS', labels: ['automerge'] }, sharedFiles: [], ejectHold: DERIVED }).reason, 'armed-queue-rebuilds');
});
t('green + CONFLICTING → still resolves / reports (the queue cannot take a conflict)', () => {
  assert.equal(run({ pr: { checksState: 'SUCCESS' }, conflicts: ['mcp/catalog.json'], sharedFiles: [] }).action, 'merge-derived');
  assert.equal(run({ pr: { checksState: 'SUCCESS' }, conflicts: ['scripts/x.mjs'], sharedFiles: [] }).action, 'conflict-real');
});
t(`green + ${SYNC_ANYWAY_LABEL} label → syncs (opt-in still forces a merge of main)`, () => {
  assert.equal(run({ pr: { checksState: 'SUCCESS', labels: [SYNC_ANYWAY_LABEL] }, sharedFiles: [] }).action, 'merge-clean');
});
t('red head that main can repair still syncs alongside the green skip', () => {
  assert.equal(run({ pr: { checksState: 'FAILURE' }, sharedFiles: [], failingSteps: [FRESH_STEP] }).action, 'merge-clean');
});
t('red + only a main-owned freshness step failing → syncs (a merge of main repairs it)', () => {
  for (const step of MAIN_OWNED_FRESHNESS_STEPS) {
    assert.equal(run({ pr: { checksState: 'FAILURE' }, sharedFiles: [], failingSteps: [step] }).action, 'merge-clean');
  }
  assert.equal(run({ pr: { checksState: 'FAILURE' }, sharedFiles: [], failingSteps: [FRESH_STEP, FRESH_STEP_2] }).action, 'merge-clean');
});
t('red + freshness steps with no recovery data → still syncs on the freshness exception alone', () => {
  assert.equal(run({ pr: { checksState: 'FAILURE' }, sharedFiles: [], failingSteps: [FRESH_STEP], mainRecoveredAt: null, headRunStartedAt: null }).action, 'merge-clean');
});
t('red + a PR-owned failing step → still skip required-failed-on-head', () => {
  assert.equal(run({ pr: { checksState: 'FAILURE' }, sharedFiles: [], failingSteps: [PR_STEP] }).reason, 'required-failed-on-head');
});
t('red + PR-owned failing step + main touched a shared file → skip required-failed-on-head (D1: until the head changes)', () => {
  assert.equal(run({ pr: { checksState: 'FAILURE' }, sharedFiles: ['scripts/x.mjs'], failingSteps: [PR_STEP] }).reason, 'required-failed-on-head');
  assert.equal(run({ pr: { checksState: 'ERROR' }, sharedFiles: null, failingSteps: [PR_STEP] }).reason, 'required-failed-on-head');
});
t(`red + PR-owned failing step + ${SYNC_ANYWAY_LABEL} label → syncs`, () => {
  assert.equal(run({ pr: { checksState: 'FAILURE', labels: [SYNC_ANYWAY_LABEL] }, sharedFiles: ['a'], failingSteps: [PR_STEP] }).action, 'merge-clean');
});
t('red + PR-owned failing step + CONFLICTING → still syncs / reports (D1 does not touch conflicted PRs)', () => {
  assert.equal(run({ pr: { checksState: 'FAILURE' }, conflicts: ['mcp/catalog.json'], sharedFiles: [], failingSteps: [PR_STEP] }).action, 'merge-derived');
});
t('green + failing steps array left over (stale facts) → green rule decides, skip', () => {
  assert.equal(run({ pr: { checksState: 'SUCCESS' }, sharedFiles: [], failingSteps: [PR_STEP] }).reason, 'green-queue-rebuilds');
});
t('red + mixed failing steps (one unlisted) → still skip (exact names only, no prefix match)', () => {
  assert.equal(run({ pr: { checksState: 'FAILURE' }, sharedFiles: [], failingSteps: [FRESH_STEP, PR_STEP] }).reason, 'required-failed-on-head');
});
t('red + no failing steps read (runs green elsewhere) → still skip', () => {
  assert.equal(run({ pr: { checksState: 'FAILURE' }, sharedFiles: [], failingSteps: [] }).reason, 'red-head-no-shared-files');
});
t('red + head run started after (or exactly at) main recovery → still skip (the red is not stale)', () => {
  assert.equal(run({ pr: { checksState: 'FAILURE' }, sharedFiles: [], failingSteps: [PR_STEP], mainRecoveredAt: RECOVERED, headRunStartedAt: RECOVERED + 1 }).reason, 'required-failed-on-head');
  assert.equal(run({ pr: { checksState: 'FAILURE' }, sharedFiles: [], failingSteps: [PR_STEP], mainRecoveredAt: RECOVERED, headRunStartedAt: RECOVERED }).reason, 'required-failed-on-head');
});
t('red + missing CI facts (null/undefined) → still skip, never acts blind', () => {
  assert.equal(run({ pr: { checksState: 'FAILURE' }, sharedFiles: [], failingSteps: null }).reason, 'red-head-no-shared-files');
  assert.equal(run({ pr: { checksState: 'FAILURE' }, sharedFiles: [], failingSteps: undefined, mainRecoveredAt: null, headRunStartedAt: null }).reason, 'red-head-no-shared-files');
  assert.equal(run({ pr: { checksState: 'FAILURE' }, sharedFiles: [], failingSteps: null, mainRecoveredAt: RECOVERED }).reason, 'red-head-no-shared-files');
});
t('red + head run started before main recovery → syncs (stale red, main has moved on)', () => {
  assert.equal(run({ pr: { checksState: 'FAILURE' }, sharedFiles: [], failingSteps: [PR_STEP], mainRecoveredAt: RECOVERED, headRunStartedAt: RECOVERED - 1 }).action, 'merge-clean');
});
t('red draft is never synced', () => {
  assert.equal(run({ pr: { isDraft: true, checksState: 'FAILURE' }, sharedFiles: ['a'] }).reason, 'draft');
});
t('guard order: a draft fork is reported as fork (the cheapest, unconditional skip first)', () => {
  assert.equal(run({ pr: { isDraft: true, isCrossRepository: true } }).reason, 'fork');
});

console.log('2. mainOwnedPaths() over a synthetic COVERED');
const SYN = [
  { id: 'catalog', artifacts: ['mcp/catalog.json', 'index.html'] },
  { id: 'node-page-footers', artifacts: ['chaingraph/art-1-x.html', 'index.html'] },
  { id: 'hub-scenes', artifacts: ['guides/a-hub.html'] },
  { id: 'counts', artifacts: ['about.html', '.well-known/mcp/server-card.json', 'guides/a-hub.html', 'index.html'] },
  { id: 'page-md-twins', artifacts: ['tools', 'chaingraph'], writesReport: 'r1' },
  { id: 'manifest-examples', artifacts: ['manifests/'], writesReport: 'r2' },
  { id: 'receipt-bundles', artifacts: ['chaingraph/receipt-bundles'], writesReport: 'r3' },
];
const syn = mainOwnedPaths(SYN);
t('whole-file artifact in; also declared by a patcher still in', () => {
  assert.ok(syn.has('mcp/catalog.json'));
  assert.ok(syn.has('index.html'));
});
t('per-PR page patcher pages out', () => {
  assert.ok(!syn.has('chaingraph/art-1-x.html'));
  assert.ok(!syn.has('guides/a-hub.html'));
});
t('broad report prefixes (tools, chaingraph, manifests/) never swallow PR files', () => {
  assert.ok(!syn.has('tools/1-x.html'));
  assert.ok(!syn.has('chaingraph/graph/nodes/art-1.json'));
  assert.ok(!syn.has('manifests/art-1.manifest.json'));
});
t('narrow report prefix in, as a prefix (not a substring)', () => {
  assert.ok(syn.has('chaingraph/receipt-bundles/art-1.bundle.json'));
  assert.ok(syn.has('chaingraph/receipt-bundles'));
  assert.ok(!syn.has('chaingraph/receipt-bundles-extra.json'));
});
t('counts: .html pages out of the outright set, machine files in', () => {
  assert.ok(!syn.has('about.html'));
  assert.ok(syn.has('.well-known/mcp/server-card.json'));
});
t('sentinelOwnedPaths: counts .html pages not otherwise owned (hub pages included)', () => {
  assert.deepEqual([...sentinelOwnedPaths(SYN)].sort(), ['about.html', 'guides/a-hub.html']);
});

console.log('3. live SSOT (scripts/derived-artifacts.mjs)');
const live = mainOwnedPaths();
for (const p of ['mcp/catalog.json', 'chaingraph/chaingraph.json', 'sitemap.xml', '.well-known/trust-signals.json', 'chaingraph/data/chain-builder-catalog.gen.js', 'scripts/compute-proof-baseline.json']) {
  t(`main-owned: ${p}`, () => assert.ok(live.has(p)));
}
for (const p of ['chaingraph/graph/RESERVATIONS.json', 'chaingraph/kernels/art-01.mjs', 'chaingraph/graph/nodes/art-01-ap2-mandate-chain-validator.json', 'chaingraph/art-01-ap2-mandate-chain-validator.html', 'manifests/art-01-ap2-mandate-chain-validator.manifest.json', 'chaingraph/chains/2052a-classify-daily.html', 'tools/152-baas-provider-comparator.html', 'scripts/a11y-baseline.json', '.github/workflows/pr-autofix.yml']) {
  t(`never main-owned: ${p}`, () => assert.ok(!live.has(p)));
}

console.log('4. isSentinelOnlyDiff()');
const hdr = 'diff --git a/x.html b/x.html\n--- a/x.html\n+++ b/x.html\n@@ -3 +3 @@\n';
t('count values only → true', () => {
  assert.equal(isSentinelOnlyDiff(hdr + '-Of <!--COUNT:zk.total-->684<!--/COUNT--> nodes, <span data-count="tools">12</span>\n+Of <!--COUNT:zk.total-->685<!--/COUNT--> nodes, <span data-count="tools">13</span>\n'), true);
});
t('a prose word changed on the same line → false', () => {
  assert.equal(isSentinelOnlyDiff(hdr + '-Of <!--COUNT:zk.total-->684<!--/COUNT--> nodes\n+Of <!--COUNT:zk.total-->685<!--/COUNT--> live nodes\n'), false);
});
t('a sentinel KEY changed → false (only values are main\'s)', () => {
  assert.equal(isSentinelOnlyDiff(hdr + '-<!--COUNT:a-->1<!--/COUNT-->\n+<!--COUNT:b-->1<!--/COUNT-->\n'), false);
});
t('an added line → false', () => {
  assert.equal(isSentinelOnlyDiff(hdr + '+<p>new paragraph</p>\n'), false);
});
t('empty diff → false', () => {
  assert.equal(isSentinelOnlyDiff(''), false);
});

console.log('5. parseMergeTree() on real git output');
const dir = mkdtempSync(join(tmpdir(), 'pr-sync-main-test-'));
const g = (...a) => G(['-c', 'user.name=t', '-c', 'user.email=t@t', '-c', 'init.defaultBranch=main', '-c', 'core.autocrlf=false', ...a], { cwd: dir });
const mergeTree = (a, b) => { try { return { status: 0, out: g('merge-tree', '--write-tree', '--name-only', '--no-messages', a, b) }; } catch (e) { return { status: e.status, out: String(e.stdout) }; } };
try {
  g('init', '-q');
  writeFileSync(join(dir, 'a.json'), '1\n'); writeFileSync(join(dir, 'b.txt'), 'x\n'); writeFileSync(join(dir, 'c.txt'), 'c\n');
  g('add', '.'); g('commit', '-qm', 'base');
  g('checkout', '-qb', 'pr');
  writeFileSync(join(dir, 'a.json'), '2\n'); writeFileSync(join(dir, 'b.txt'), 'pr\n'); g('commit', '-qam', 'pr');
  g('checkout', '-qb', 'pr-clean', 'main');
  writeFileSync(join(dir, 'c.txt'), 'pr-clean\n'); g('commit', '-qam', 'pr-clean');
  g('checkout', '-q', 'main');
  writeFileSync(join(dir, 'a.json'), '3\n'); writeFileSync(join(dir, 'b.txt'), 'main\n'); g('commit', '-qam', 'main');
  t('clean merge exits 0 with a tree oid and no conflicts', () => {
    const r = mergeTree('pr-clean', 'main');
    assert.equal(r.status, 0);
    const p = parseMergeTree(r.out);
    assert.match(p.tree, /^[0-9a-f]{40,64}$/);
    assert.deepEqual(p.conflicts, []);
  });
  t('two-path conflict exits 1 and lists both paths once, sorted', () => {
    const r = mergeTree('pr', 'main');
    assert.equal(r.status, 1);
    assert.deepEqual(parseMergeTree(r.out).conflicts, ['a.json', 'b.txt']);
  });
} finally {
  rmSync(dir, { recursive: true, force: true });
}

console.log('6. syncOne() end to end against a throwaway bare remote (no GitHub)');
const root = mkdtempSync(join(tmpdir(), 'pr-sync-main-e2e-'));
const origin = join(root, 'origin.git'), work = join(root, 'work');
const gw = (cwd, ...a) => G(['-c', 'user.name=t', '-c', 'user.email=t@t', '-c', 'init.defaultBranch=main', '-c', 'core.autocrlf=false', ...a], { cwd }).trim();
try {
  G(['init', '-q', '--bare', '-b', 'main', origin]);
  G(['clone', '-q', origin, work]);
  mkdirSync(join(work, 'mcp'));
  writeFileSync(join(work, 'mcp', 'catalog.json'), '{"n":1}\n'); writeFileSync(join(work, 'src.txt'), 'base\n'); writeFileSync(join(work, 'real.txt'), 'base\n');
  gw(work, 'add', '.'); gw(work, 'commit', '-qm', 'base'); gw(work, 'push', '-q', 'origin', 'HEAD:main');
  // pr-derived: edits its own src.txt and (against policy) the derived catalog.
  gw(work, 'checkout', '-qb', 'pr-derived');
  writeFileSync(join(work, 'mcp', 'catalog.json'), '{"n":2}\n'); writeFileSync(join(work, 'src.txt'), 'pr\n'); gw(work, 'commit', '-qam', 'pr');
  gw(work, 'push', '-q', 'origin', 'pr-derived');
  const prHead = gw(work, 'rev-parse', 'HEAD');
  // pr-real: conflicts with main in real.txt.
  gw(work, 'checkout', '-qb', 'pr-real', 'main');
  writeFileSync(join(work, 'real.txt'), 'pr\n'); gw(work, 'commit', '-qam', 'pr-real'); gw(work, 'push', '-q', 'origin', 'pr-real');
  const realHead = gw(work, 'rev-parse', 'HEAD');
  gw(work, 'checkout', '-q', 'main');
  writeFileSync(join(work, 'mcp', 'catalog.json'), '{"n":3}\n'); writeFileSync(join(work, 'real.txt'), 'main\n'); gw(work, 'commit', '-qam', 'main moves');
  gw(work, 'push', '-q', 'origin', 'main');
  const mainSha = gw(work, 'rev-parse', 'HEAD');

  t('dirty-derived-only: merge commit pushed, main\'s catalog, the PR\'s own file kept, bot-sync subject', () => {
    const r = syncOne({ number: 7, headRefName: 'pr-derived', headRefOid: prHead }, mainSha, new Set(['mcp/catalog.json']), work);
    assert.equal(r.ok, true, r.why);
    const tip = G(['--git-dir', origin,'rev-parse', 'refs/heads/pr-derived']).trim();
    assert.equal(tip, r.sha);
    assert.equal(G(['--git-dir', origin,'rev-parse', `${tip}^1`, `${tip}^2`]).trim(), `${prHead}\n${mainSha}`);
    assert.equal(G(['--git-dir', origin,'show', `${tip}:mcp/catalog.json`]), '{"n":3}\n');
    assert.equal(G(['--git-dir', origin,'show', `${tip}:src.txt`]), 'pr\n');
    assert.match(G(['--git-dir', origin,'log', '-1', '--format=%s%n%b', tip]), /^chore\(bot-sync\): merge main into pr-derived \(#7\)[\s\S]*mcp\/catalog\.json/);
  });
  t('a conflict outside the allowed set: nothing pushed, branch untouched', () => {
    const r = syncOne({ number: 8, headRefName: 'pr-real', headRefOid: realHead }, mainSha, new Set(['mcp/catalog.json']), work);
    assert.equal(r.ok, false);
    assert.match(r.why, /real\.txt/);
    assert.equal(G(['--git-dir', origin,'rev-parse', 'refs/heads/pr-real']).trim(), realHead);
  });
  t('race: the branch moved since the decision → plain push rejected, flagged race, never forced', () => {
    gw(work, 'checkout', '-q', 'pr-real'); writeFileSync(join(work, 'other.txt'), 'x\n'); gw(work, 'add', 'other.txt'); gw(work, 'commit', '-qm', 'builder push'); gw(work, 'push', '-q', 'origin', 'pr-real');
    const moved = gw(work, 'rev-parse', 'HEAD');
    const r = syncOne({ number: 8, headRefName: 'pr-real', headRefOid: realHead }, realHead, new Set(), work);
    assert.equal(r.ok, false);
    assert.equal(r.race, true);
    assert.equal(G(['--git-dir', origin,'rev-parse', 'refs/heads/pr-real']).trim(), moved);
  });
  // Legacy registry fixture: base has art-1; main froze the legacy file with
  // one last entry (art-899) and already sharded art-898; PRs opened before
  // the split appended their own id to the legacy file, next to art-899.
  const LEG = (o) => `${JSON.stringify(o, null, 2)}\n`;
  const e = (row, pr) => ({ row, pr, reserved: '2026-11-01T00:00:00Z' });
  gw(work, 'checkout', '-q', 'main');
  mkdirSync(join(work, 'chaingraph', 'graph'), { recursive: true });
  writeFileSync(join(work, RESERVATIONS_LEGACY), LEG({ 'art-1': e('SEED', null) }));
  gw(work, 'add', '.'); gw(work, 'commit', '-qm', 'registry'); gw(work, 'push', '-q', 'origin', 'HEAD:main');
  const regBranch = (name, ids) => {
    gw(work, 'checkout', '-qb', name, 'main');
    writeFileSync(join(work, RESERVATIONS_LEGACY), LEG({ 'art-1': e('SEED', null), ...ids }));
    gw(work, 'commit', '-qam', name); gw(work, 'push', '-q', 'origin', name);
    return gw(work, 'rev-parse', 'HEAD');
  };
  const addOne = regBranch('pr-res-one', { 'art-900': e('ROW-900', 90) });
  const addTwo = regBranch('pr-res-two', { 'art-901': e('ROW-901', 91), 'art-902': e('ROW-902', 92) });
  const clash = regBranch('pr-res-clash', { 'art-898': e('OTHER-ROW', 93) });
  gw(work, 'checkout', '-q', 'main');
  writeFileSync(join(work, RESERVATIONS_LEGACY), LEG({ 'art-1': e('SEED', null), 'art-899': e('ROW-899', 89) }));
  mkdirSync(join(work, 'chaingraph', 'graph', 'reservations'));
  writeFileSync(join(work, 'chaingraph', 'graph', 'reservations', 'art-898.json'), shardBytes(e('ROW-898', 88)));
  gw(work, 'add', '.'); gw(work, 'commit', '-qm', 'freeze legacy, shard art-898'); gw(work, 'push', '-q', 'origin', 'HEAD:main');
  const resMain = gw(work, 'rev-parse', 'HEAD');
  const RES = new Set([RESERVATIONS_LEGACY]);

  t('merge-reservations: one added id → main\'s legacy kept, art-900 shard written, seed-check passed, pushed', () => {
    const r = syncOne({ number: 90, headRefName: 'pr-res-one', headRefOid: addOne }, resMain, RES, work);
    assert.equal(r.ok, true, r.why);
    assert.equal(G(['--git-dir', origin, 'show', `${r.sha}:${RESERVATIONS_LEGACY}`]), G(['--git-dir', origin, 'show', `${resMain}:${RESERVATIONS_LEGACY}`]));
    assert.deepEqual(JSON.parse(G(['--git-dir', origin, 'show', `${r.sha}:chaingraph/graph/reservations/art-900.json`])), e('ROW-900', 90));
    assert.match(G(['--git-dir', origin, 'log', '-1', '--format=%b', r.sha]), /seed-check passed[\s\S]*art-900\.json/);
    // The gate files were laid over and restored: the merge commit carries neither.
    assert.equal(G(['--git-dir', origin, 'ls-tree', '--name-only', r.sha, 'scripts/']).trim(), '');
  });
  t('merge-reservations: two added ids → two shards', () => {
    const r = syncOne({ number: 91, headRefName: 'pr-res-two', headRefOid: addTwo }, resMain, RES, work);
    assert.equal(r.ok, true, r.why);
    const files = G(['--git-dir', origin, 'ls-tree', '--name-only', r.sha, 'chaingraph/graph/reservations/']).trim().split('\n');
    assert.deepEqual(files, ['art-898', 'art-901', 'art-902'].map((id) => `chaingraph/graph/reservations/${id}.json`));
  });
  t('same-id collision with a different shard on main → refused, nothing pushed', () => {
    const r = syncOne({ number: 93, headRefName: 'pr-res-clash', headRefOid: clash }, resMain, RES, work);
    assert.equal(r.ok, false);
    assert.match(r.why, /art-898 already reserved on main for a different row/);
    assert.equal(G(['--git-dir', origin, 'rev-parse', 'refs/heads/pr-res-clash']).trim(), clash);
  });
  t('seed-check really runs: a main node shard with no reservation fails it → nothing pushed', () => {
    gw(work, 'checkout', '-qb', 'pr-res-seed', `${addOne}^`);
    writeFileSync(join(work, RESERVATIONS_LEGACY), LEG({ 'art-1': e('SEED', null), 'art-904': e('ROW-904', 94) }));
    gw(work, 'commit', '-qam', 'pr-res-seed'); gw(work, 'push', '-q', 'origin', 'pr-res-seed');
    const seedHead = gw(work, 'rev-parse', 'HEAD');
    gw(work, 'checkout', '-q', 'main');
    mkdirSync(join(work, 'chaingraph', 'graph', 'nodes'));
    writeFileSync(join(work, 'chaingraph', 'graph', 'nodes', 'art-950-unreserved.json'), '{}\n');
    gw(work, 'add', '.'); gw(work, 'commit', '-qm', 'unreserved node'); gw(work, 'push', '-q', 'origin', 'HEAD:main');
    const r = syncOne({ number: 94, headRefName: 'pr-res-seed', headRefOid: seedHead }, gw(work, 'rev-parse', 'HEAD'), RES, work);
    assert.equal(r.ok, false);
    assert.match(r.why, /seed-check failed[\s\S]*art-950/);
    assert.equal(G(['--git-dir', origin, 'rev-parse', 'refs/heads/pr-res-seed']).trim(), seedHead);
  });
  // REGISTRY-KEEP-1 fixture: the claim registry's kernel-record subdir. The
  // base record predates the shared note text (short, legacy 3-field shape),
  // which keeps git's rename detection under threshold — the merge is the
  // plain modify/delete shape the four 2026-11-22 PRs hit: main restamps the
  // old record in place after a SPEC edit, while the PR's kernel moved to new
  // bytes, so the PR's head deleted the old digest's record and carries the
  // new digest's own record (what the PR's own regen left there).
  const KDIRF = join(work, 'chaingraph', 'kernels');
  const SPECDIR = join(work, 'chaingraph', 'standard');
  const FIXV = '9.9.9-fixture';
  const K1 = '// fixture kernel v1\nexport const art9901 = () => 1; // v1\n';
  const K2 = '// fixture kernel v2\nexport const art9901 = () => 2; // v2\n';
  const K3 = '// fixture kernel v3\nexport const art9901 = () => 3; // v3\n';
  const SPEC1 = '# fixture spec\n\nscope: one fixture kernel.\n';
  const SPEC2 = '# fixture spec\n\nscope: one fixture kernel.\n\nrestamped on main (2).\n';
  const SPEC3 = '# fixture spec\n\nscope: one fixture kernel.\n\nrestamped on main (3).\n';
  const [specD1, specD2, specD3, k1d, k2d, k3d] = await Promise.all([SPEC1, SPEC2, SPEC3, K1, K2, K3].map((s) => sourceDigest(s)));
  const hex1 = k1d.slice('sha256:'.length), hex2 = k2d.slice('sha256:'.length), hex3 = k3d.slice('sha256:'.length);
  // Legacy-shape record (pre-note era): unlike anything --write produces,
  // which is what keeps rename detection off and the conflict deterministic.
  const legacy = (kd, sd) => `${JSON.stringify({ kernel_digest: kd, spec_version: FIXV, spec_digest: sd }, null, 2)}\n`;
  // What the PR's own regen leaves on its head: canonical record bytes.
  const canon = (kd, sd) => canonicalRecordBytes({ kernel_digest: kd, spec_version: FIXV, spec_digest: sd, note: NEVER_LIVE_DEPENDENCY_NOTE });
  const fixtureBase = (specText, kernelText) => {
    mkdirSync(SPECDIR, { recursive: true });
    mkdirSync(KDIRF, { recursive: true });
    mkdirSync(join(work, 'registry', 'kernel'), { recursive: true });
    writeFileSync(join(SPECDIR, 'SPEC.md'), specText);
    writeFileSync(join(work, 'chaingraph', 'chaingraph.json'), `${JSON.stringify({ spec_version: FIXV, nodes: [{ tool_id: 'art-9901-x', status: 'live', gpu: false }] }, null, 2)}\n`);
    writeFileSync(join(KDIRF, 'index.mjs'), 'export const KERNELS = {\n  \'art-9901-x\': {},\n};\n');
    writeFileSync(join(KDIRF, 'art-9901-x.kernel.mjs'), kernelText);
  };
  gw(work, 'checkout', '-q', 'main');
  fixtureBase(SPEC1, K1);
  writeFileSync(join(work, 'registry', 'kernel', `${hex1}.json`), legacy(k1d, specD1));
  gw(work, 'add', '.'); gw(work, 'commit', '-qm', 'registry fixture base'); gw(work, 'push', '-q', 'origin', 'HEAD:main');
  gw(work, 'checkout', '-qb', 'pr-reg-keep', 'main');
  fixtureBase(SPEC1, K2);
  rmSync(join(work, 'registry', 'kernel', `${hex1}.json`));
  writeFileSync(join(work, 'registry', 'kernel', `${hex2}.json`), canon(k2d, specD1));
  gw(work, 'add', '.'); gw(work, 'commit', '-qam', 'pr-reg-keep'); gw(work, 'push', '-q', 'origin', 'pr-reg-keep');
  const regKeepHead = gw(work, 'rev-parse', 'HEAD');
  gw(work, 'checkout', '-q', 'main');
  fixtureBase(SPEC2, K1);
  writeFileSync(join(work, 'registry', 'kernel', `${hex1}.json`), legacy(k1d, specD2));
  gw(work, 'commit', '-qam', 'main restamps the record after a SPEC edit'); gw(work, 'push', '-q', 'origin', 'HEAD:main');
  const regMain2 = gw(work, 'rev-parse', 'HEAD');

  t("REGISTRY-KEEP: conflict on the old record + the PR's new record → cured in place, --check clean, pushed", () => {
    const r = syncOne({ number: 95, headRefName: 'pr-reg-keep', headRefOid: regKeepHead }, regMain2, new Set([`registry/kernel/${hex1}.json`]), work);
    assert.equal(r.ok, true, r.why);
    // The PR's own new record survives, re-stamped to the merged SPEC bytes;
    // the old digest's orphan is pruned. Exactly one record remains.
    assert.deepEqual(
      G(['--git-dir', origin, 'ls-tree', '--name-only', r.sha, 'registry/kernel/']).trim().split('\n').sort(),
      [`registry/kernel/${hex2}.json`],
    );
    assert.equal(G(['--git-dir', origin, 'show', `${r.sha}:registry/kernel/${hex2}.json`]), canon(k2d, specD2));
    const regBody = G(['--git-dir', origin, 'log', '-1', '--format=%b', r.sha]);
    assert.match(regBody, /Re-derived registry\/kernel on the merged tree in this commit/);
    // Muse #111 C1: a re-derived record is never listed under "main's regen re-derives them after merge".
    const regenBlock = (regBody.split(/Re-derived registry\/kernel/)[0].split(/main's regen re-derives them after merge:/)[1]) || '';
    assert.doesNotMatch(regenBlock, /registry\/kernel\//);
    assert.match(regBody, new RegExp(`Re-derived registry/kernel[\\s\\S]*registry/kernel/${hex1}\\.json`));
    // Main's gate copies were laid over the merged tree and restored: the
    // merge commit carries neither the scripts copy nor the kernel-shim copy.
    assert.equal(G(['--git-dir', origin, 'ls-tree', '--name-only', r.sha, 'scripts/']).trim(), '');
    assert.deepEqual(
      G(['--git-dir', origin, 'ls-tree', '--name-only', r.sha, 'chaingraph/kernels/']).trim().split('\n').sort(),
      ['chaingraph/kernels/art-9901-x.kernel.mjs', 'chaingraph/kernels/index.mjs'],
    );
  });
  t('REGISTRY-KEEP: a sync with no registry paths is unchanged (no resolve run, records untouched)', () => {
    gw(work, 'checkout', '-q', 'main');
    writeFileSync(join(work, 'mcp', 'catalog.json'), '{"n":4}\n');
    gw(work, 'commit', '-qam', 'main catalog n=4'); gw(work, 'push', '-q', 'origin', 'HEAD:main');
    gw(work, 'checkout', '-qb', 'pr-reg-off');
    writeFileSync(join(work, 'mcp', 'catalog.json'), '{"n":5}\n'); writeFileSync(join(work, 'src.txt'), 'pr-reg-off\n');
    gw(work, 'commit', '-qam', 'pr-reg-off'); gw(work, 'push', '-q', 'origin', 'pr-reg-off');
    const offHead = gw(work, 'rev-parse', 'HEAD');
    gw(work, 'checkout', '-q', 'main');
    writeFileSync(join(work, 'mcp', 'catalog.json'), '{"n":6}\n');
    gw(work, 'commit', '-qam', 'main moves the catalog'); gw(work, 'push', '-q', 'origin', 'HEAD:main');
    const catMain = gw(work, 'rev-parse', 'HEAD');
    const recordsBefore = G(['--git-dir', origin, 'ls-tree', '-r', '--name-only', catMain, 'registry/kernel/']).trim();
    const r = syncOne({ number: 96, headRefName: 'pr-reg-off', headRefOid: offHead }, catMain, new Set(['mcp/catalog.json']), work);
    assert.equal(r.ok, true, r.why);
    assert.equal(G(['--git-dir', origin, 'ls-tree', '-r', '--name-only', r.sha, 'registry/kernel/']).trim(), recordsBefore);
    assert.equal(G(['--git-dir', origin, 'show', `${r.sha}:mcp/catalog.json`]), '{"n":6}\n');
    assert.doesNotMatch(G(['--git-dir', origin, 'log', '-1', '--format=%b', r.sha]), /Re-derived registry\/kernel on the merged tree/);
  });
  // Forced --check failure: a file under registry/kernel/ the generator never
  // owns (not a <64hex>.json record) survives --write untouched, so the
  // mandatory --check leg reports it and the sync must refuse.
  gw(work, 'checkout', '-q', 'main');
  writeFileSync(join(work, 'registry', 'kernel', 'notes-from-a-human.json'), '{}\n');
  gw(work, 'add', '.'); gw(work, 'commit', '-qm', 'main adds a non-record json under registry/kernel'); gw(work, 'push', '-q', 'origin', 'HEAD:main');
  const notesBase = gw(work, 'rev-parse', 'HEAD');
  gw(work, 'checkout', '-qb', 'pr-reg-checkfail', notesBase);
  fixtureBase(SPEC2, K3);
  rmSync(join(work, 'registry', 'kernel', `${hex1}.json`));
  writeFileSync(join(work, 'registry', 'kernel', `${hex3}.json`), canon(k3d, specD2));
  gw(work, 'add', '.'); gw(work, 'commit', '-qam', 'pr-reg-checkfail'); gw(work, 'push', '-q', 'origin', 'pr-reg-checkfail');
  const checkfailHead = gw(work, 'rev-parse', 'HEAD');
  gw(work, 'checkout', '-q', 'main');
  fixtureBase(SPEC3, K1);
  writeFileSync(join(work, 'registry', 'kernel', `${hex1}.json`), legacy(k1d, specD3));
  gw(work, 'commit', '-qam', 'main restamps again'); gw(work, 'push', '-q', 'origin', 'HEAD:main');
  const regMain3 = gw(work, 'rev-parse', 'HEAD');
  t("REGISTRY-KEEP: a forced --check failure refuses the sync with the row's why, nothing pushed", () => {
    const r = syncOne({ number: 97, headRefName: 'pr-reg-checkfail', headRefOid: checkfailHead }, regMain3, new Set([`registry/kernel/${hex1}.json`]), work);
    assert.equal(r.ok, false);
    assert.equal(r.why, 'registry resolve not clean after sync');
    assert.equal(G(['--git-dir', origin, 'rev-parse', 'refs/heads/pr-reg-checkfail']).trim(), checkfailHead);
  });
  t('no throwaway worktree left registered', () => {
    assert.equal(gw(work, 'worktree', 'list', '--porcelain').split('\n').filter((l) => l.startsWith('worktree ')).length, 1);
  });
} finally {
  rmSync(root, { recursive: true, force: true });
}

console.log('7. planReservations() + decide(): legacy id registry conflicts');
{
  const e = (row, pr) => ({ row, pr, reserved: '2026-11-01T00:00:00Z' });
  const base = { 'art-1': e('SEED', null) };
  const theirs = { ...base, 'art-899': e('ROW-899', 89) };
  const none = () => null;
  t('adds one id → one shard', () => {
    const p = planReservations({ base, ours: { ...base, 'art-900': e('A', 1) }, theirs, existingShard: none });
    assert.equal(p.ok, true);
    assert.deepEqual(p.shards, { 'chaingraph/graph/reservations/art-900.json': e('A', 1) });
  });
  t('adds two ids → two shards', () => {
    const p = planReservations({ base, ours: { ...base, 'art-900': e('A', 1), 'art-901': e('B', 2) }, theirs, existingShard: none });
    assert.deepEqual(Object.keys(p.shards).sort(), ['chaingraph/graph/reservations/art-900.json', 'chaingraph/graph/reservations/art-901.json']);
  });
  t('same-id collision: a different shard already on main → refused', () => {
    const p = planReservations({ base, ours: { ...base, 'art-900': e('A', 1) }, theirs, existingShard: (id) => (id === 'art-900' ? e('OTHER', 7) : null) });
    assert.equal(p.ok, false);
    assert.match(p.why, /art-900 already reserved on main for a different row/);
  });
  t('same-id collision: main\'s legacy carries the id for a different row → refused', () => {
    const p = planReservations({ base, ours: { ...base, 'art-899': e('MINE', 5) }, theirs, existingShard: none });
    assert.equal(p.ok, false);
  });
  t('identical shard already on main → nothing to write, still ok', () => {
    const p = planReservations({ base, ours: { ...base, 'art-900': e('A', 1) }, theirs, existingShard: () => e('A', 1) });
    assert.equal(p.ok, true);
    assert.deepEqual(p.shards, {});
  });
  t('PR removed or re-pointed an existing id → refused', () => {
    assert.equal(planReservations({ base, ours: {}, theirs, existingShard: none }).ok, false);
    assert.equal(planReservations({ base, ours: { 'art-1': e('HIJACK', 9) }, theirs, existingShard: none }).ok, false);
  });
  const ok = { ok: true, shards: { 'chaingraph/graph/reservations/art-900.json': e('A', 1) } };
  t('decide: registry alone + clean plan → merge-reservations', () => {
    const d = run({ conflicts: [RESERVATIONS_LEGACY], reservations: ok });
    assert.equal(d.action, 'merge-reservations');
    assert.deepEqual(d.paths, [RESERVATIONS_LEGACY]);
  });
  t('decide: registry + main-owned paths + clean plan → merge-reservations', () => {
    assert.equal(run({ conflicts: [RESERVATIONS_LEGACY, 'sitemap.xml'], reservations: ok }).action, 'merge-reservations');
  });
  t('decide: registry + a real conflict → stays conflict-real', () => {
    const d = run({ conflicts: [RESERVATIONS_LEGACY, 'src/thing.mjs'], reservations: ok });
    assert.equal(d.action, 'conflict-real');
    assert.deepEqual(d.paths, [RESERVATIONS_LEGACY, 'src/thing.mjs']);
  });
  t('decide: registry with a collision plan → conflict-real, reason names it', () => {
    const d = run({ conflicts: [RESERVATIONS_LEGACY], reservations: { ok: false, why: 'art-900 already reserved on main for a different row (x)' } });
    assert.equal(d.action, 'conflict-real');
    assert.match(d.reason, /^reservation-collision: art-900/);
  });
}

console.log('8. regenGate() / waitForRegen(): push:main never strands itself');
{
  // A fake clock: sleep() advances it, probe() replays a scripted run list.
  const clock = (states) => {
    let t0 = 0, i = 0, sleeps = 0;
    return {
      probe: () => states[Math.min(i++, states.length - 1)],
      sleep: (ms) => { t0 += ms; sleeps++; },
      now: () => t0,
      get sleeps() { return sleeps; },
    };
  };
  const T = { timeoutMs: 15 * 60_000, appearMs: 90_000, intervalMs: 20_000 };
  const RUNNING = { total: 1, pending: 1 }, DONE = { total: 1, pending: 0 }, NONE = { total: 0, pending: 0 };
  const A = 'a'.repeat(40), B = 'b'.repeat(40);

  t('regen finished with no commit (main unchanged) ⇒ sync still runs', () => {
    // The deadlock case: the regen run on the regen bot's own commit commits
    // nothing, so no later push would ever re-run the sync.
    const c = clock([RUNNING, RUNNING, DONE]);
    const g = regenGate({ eventSha: A, mainSha: A, probe: c.probe, fetchMain: () => A, ...T, sleep: c.sleep, now: c.now });
    assert.equal(g.proceed, true);
    assert.equal(g.wait.outcome, 'finished');
    assert.equal(c.sleeps, 2);
  });
  t('regen finished and committed (main moved) ⇒ hand off, no sync', () => {
    const c = clock([RUNNING, DONE]);
    const g = regenGate({ eventSha: A, mainSha: A, probe: c.probe, fetchMain: () => B, ...T, sleep: c.sleep, now: c.now });
    assert.equal(g.proceed, false);
    assert.equal(g.title, 'bot-sync superseded');
  });
  t('event sha already behind main ⇒ superseded without polling', () => {
    let probed = false;
    const g = regenGate({ eventSha: A, mainSha: B, probe: () => { probed = true; return DONE; }, fetchMain: () => B, ...T, sleep: () => {}, now: () => 0 });
    assert.equal(g.proceed, false);
    assert.equal(probed, false);
  });
  t('regen still running at the bound ⇒ warn and sync anyway (bounded, never strands)', () => {
    const c = clock([RUNNING]);
    const g = regenGate({ eventSha: A, mainSha: A, probe: c.probe, fetchMain: () => A, ...T, sleep: c.sleep, now: c.now });
    assert.equal(g.proceed, true);
    assert.equal(g.level, 'warning');
    assert.equal(g.wait.outcome, 'timeout');
    assert.ok(c.now() <= T.timeoutMs + T.intervalMs);
  });
  t('no regen run registers ⇒ syncs after the appear window, not the full bound', () => {
    const c = clock([NONE]);
    const w = waitForRegen(c.probe, { ...T, sleep: c.sleep, now: c.now });
    assert.equal(w.outcome, 'absent');
    assert.ok(w.waitedMs >= T.appearMs && w.waitedMs < T.timeoutMs);
  });
  t('a run that registers late is still waited for', () => {
    const c = clock([NONE, NONE, RUNNING, DONE]);
    assert.equal(waitForRegen(c.probe, { ...T, sleep: c.sleep, now: c.now }).outcome, 'finished');
  });
}

// BOT-SYNC-RECOVERY-CLOCK-1: main's recovery time is the first green run after
// the newest red, not the newest green run. Fixture: main's newest 20 Scripts
// Verify runs as the 2026-11-25T01:21Z sync-main run saw them (one failure,
// 2026-11-24 16:07Z, recovered by the 16:33Z run).
{
  const R = (created, updated, conclusion) => ({ conclusion, started: created, updated });
  const main0121 = [
    R('2026-11-25T00:18:55Z', '2026-11-25T00:39:39Z', 'success'), R('2026-11-25T00:12:07Z', '2026-11-25T00:15:04Z', 'success'),
    R('2026-11-25T00:04:18Z', '2026-11-25T00:11:49Z', 'success'), R('2026-11-24T23:57:56Z', '2026-11-25T00:03:43Z', 'success'),
    R('2026-11-24T23:57:21Z', '2026-11-24T23:57:57Z', 'cancelled'), R('2026-11-24T23:19:43Z', '2026-11-25T00:00:19Z', 'cancelled'),
    R('2026-11-24T23:13:53Z', '2026-11-24T23:22:14Z', 'cancelled'), R('2026-11-24T20:27:56Z', '2026-11-24T21:07:36Z', 'success'),
    R('2026-11-24T20:21:11Z', '2026-11-24T20:22:03Z', 'success'), R('2026-11-24T19:04:31Z', '2026-11-24T19:05:33Z', 'success'),
    R('2026-11-24T18:47:01Z', '2026-11-24T18:47:51Z', 'success'), R('2026-11-24T18:40:07Z', '2026-11-24T18:42:44Z', 'success'),
    R('2026-11-24T18:23:10Z', '2026-11-24T18:24:02Z', 'success'), R('2026-11-24T18:16:03Z', '2026-11-24T18:16:47Z', 'success'),
    R('2026-11-24T17:58:48Z', '2026-11-24T17:59:44Z', 'success'), R('2026-11-24T16:50:02Z', '2026-11-24T16:50:56Z', 'success'),
    R('2026-11-24T16:33:01Z', '2026-11-24T16:33:45Z', 'success'), R('2026-11-24T16:07:48Z', '2026-11-24T16:16:09Z', 'failure'),
    R('2026-11-24T16:01:30Z', '2026-11-24T16:02:25Z', 'success'), R('2026-11-24T13:14:44Z', '2026-11-24T13:22:28Z', 'success'),
  ];
  t('recovery = first green after the newest red (16:33Z), not the newest green (00:39Z)', () => {
    assert.equal(recoveryFromRuns(main0121), Date.parse('2026-11-24T16:33:45Z'));
  });
  t('#2763 replay: red head run from 00:20Z is not stale, so the skip holds', () => {
    // Its Land Verify red (Registry kernel-resolve coverage) began 2026-11-25T00:20Z;
    // the 01:21Z run bot-synced it anyway (pushed 0626c2a) under the old clock.
    const r = decide({
      pr: { number: 2763, isDraft: false, isCrossRepository: false, baseRefName: 'main', headRefName: 'predmkt-fee-inplace-fix-1',
        labels: [], inMergeQueue: false, headCommittedAt: '2026-11-25T00:19:57Z', checksState: 'FAILURE' },
      behind: true, conflicts: [], mainOwned: new Set(), now: Date.parse('2026-11-25T01:28:00Z'),
      sharedFiles: ['chaingraph.json'], failingSteps: ['Registry kernel-resolve coverage', 'Report'],
      headRunStartedAt: Date.parse('2026-11-25T00:20:00Z'), mainRecoveredAt: recoveryFromRuns(main0121),
    });
    assert.equal(r.action, 'skip');
    assert.equal(r.reason, 'required-failed-on-head');
  });
  t('no failure in the window, or main red now → null (keeps the skip)', () => {
    assert.equal(recoveryFromRuns(main0121.slice(0, 17)), null);
    assert.equal(recoveryFromRuns([R('2026-11-24T16:07:48Z', '2026-11-24T16:16:09Z', 'failure'), ...main0121]), null);
    assert.equal(recoveryFromRuns([]), null);
    assert.equal(recoveryFromRuns(null), null);
  });
  t('cancelled runs between the red and the next green are not the recovery', () => {
    const runs = [R('2026-11-24T03:15:57Z', '2026-11-24T03:29:39Z', 'success'), R('2026-11-24T03:09:30Z', '2026-11-24T03:16:07Z', 'cancelled'),
      R('2026-11-24T03:03:20Z', '2026-11-24T03:12:21Z', 'failure')];
    assert.equal(recoveryFromRuns(runs), Date.parse('2026-11-24T03:29:39Z'));
  });
  t('in-progress runs (no conclusion) are ignored', () => {
    const runs = [{ conclusion: null, started: '2026-11-25T02:00:00Z', updated: '2026-11-25T02:01:00Z' }, ...main0121];
    assert.equal(recoveryFromRuns(runs), Date.parse('2026-11-24T16:33:45Z'));
  });
}

console.log(`\n${fail ? '✗' : '✓'} pr-sync-main decision tests: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
