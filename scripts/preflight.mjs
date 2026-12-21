#!/usr/bin/env node
/**
 * scripts/preflight.mjs — run EVERY hard CI gate locally, in CI order.
 *
 * Purpose: kill the push → CI-fail → fix → re-push churn. Green here ⇒ green in
 * the "Deploy to DreamHost" pre-flight job. Run before EVERY push:
 *   node scripts/preflight.mjs
 *
 * Mirrors .github/workflows/deploy-to-dreamhost.yml (the hard, blocking gates).
 * Soft/warn-only CI steps (line-ending guard, manifest-parity, count summaries)
 * are intentionally omitted — they don't fail the build. Stops on first failure.
 *
 * Worker repo (mcp-apps-poc) has its OWN CI gates — this is the SITE preflight.
 *
 * ── MODES ───────────────────────────────────────────────────────────────────
 *   node scripts/preflight.mjs
 *       Fail-fast, CONCURRENT (PREFLIGHT-PARALLEL-FAILFAST-1). Gates start in
 *       list order up to the RAM-bound concurrency cap; on the first FAIL no
 *       new gate starts, in-flight gates finish, and the run then names and
 *       prints exactly what the old serial loop did — the FIRST failing gate
 *       in LIST order, its full output, exit 1, nothing about the gates behind
 *       it. This is what CI (scripts-verify.yml), the pre-push hook and
 *       assemble-land.mjs run. Gates in SERIAL_GATES never share the pool.
 *
 *   node scripts/preflight.mjs --quiet
 *       Output-only: same gates/order/exit code; suppresses per-gate progress lines and
 *       prints only failures/advisories (with label + captured output), DID-NOT-RUN,
 *       TOTAL and the summary blocks. ~10 lines on a green run instead of ~180.
 *       Combine with --keep-going for the cheapest full report a session can read.
 *   node scripts/preflight.mjs --keep-going
 *       Runs EVERY gate, collects every result, prints a per-gate
 *       PASS / FAIL / ADVISORY / UNAVAILABLE / DID-NOT-RUN list with totals derived
 *       from the gate list at runtime, and exits 1 if any unwaived gate failed.
 *       EXPECTRED-ENVPREFIX-GAP-1 (2026-08-29): this mode runs the gate list with
 *       bounded CONCURRENCY — min(env override, 8, floor(free RAM GB / 1.5)),
 *       never below 1 — not serially; every gate here is a read-only
 *       checker/lint/test, so this changes wall-clock only, never which gates
 *       run, their order in the final ledger, or their pass/fail verdict.
 *       PREFLIGHT-PARALLEL-FAILFAST-1 (2026-11-01): fail-fast mode reuses this
 *       SAME pool with a stop-on-first-FAIL rule instead of a second serial
 *       loop.
 *
 *   node scripts/preflight.mjs --self-test
 *       ...proves the machinery above is real. Also HOOK-TOUCHED-SET-REBASE-1's
 *       control: a fixture repo rebased onto a main that added kernel X proves
 *       the touched set comes from the PR base (X excluded, the branch's own
 *       kernel included), the OLD @{u} computation over the same commits
 *       reproduces the defect as the negative control, and the @{u} fallback
 *       (origin/main absent) sets the note the gate lines print.
 *       ADVISORY-CRASH-DISTINCT-1's own control. Exits immediately after the
 *       reporting machinery is defined — no gate runs, no git diff, no estate
 *       scan — and proves, with REAL subprocesses and the REAL classifier, that
 *       a checker which could not run reports `✗ UNAVAILABLE`, that a checker
 *       which ran and warned still reports `⚠ ADVISORY`, and that the result
 *       accounting detects an unrecorded gate instead of absorbing it.
 *       Also L2-HARDLEG-BLOCKING-1's control: the L2 hard leg BLOCKS when its
 *       checker produced no verdict and this diff touches a chain shard, does
 *       NOT block when nothing is touched, and still leaves every untouched
 *       L2-fail chain advisory. Wired into GATES below, so it actually runs.
 *
 *   node scripts/preflight.mjs --expect-red <gate-id>
 *       Declares a gate expected to be red on THIS invocation. Matched
 *       case-insensitively as a substring of the gate label; repeatable; implies
 *       --keep-going. The declaration is named in the output and lives only in
 *       this argv — there is deliberately NO waiver file, because a persisted
 *       waiver accumulates silently, which is the defect this flag answers
 *       rather than a second copy of it. An id matching no gate is a hard error.
 *
 * WHY --keep-going EXISTS (PREFLIGHT-KEEPGOING-1). On a shard branch a
 * hash-moving CGSHARD-1 red is expected BY CONSTRUCTION, and that gate sits
 * early in the list, so a fail-fast run proves nothing at all about the gates
 * behind it — while still LOOKING like preflight ran. STABLECOIN-3SRC-D-1 hit
 * exactly that and had to extract the gate list and run every gate by hand to
 * get real coverage. A command that stops proves nothing about what it never
 * reached, so under --keep-going "did not run" is reported as its own category
 * and is NEVER folded into "passed" (SO #34c: absence of a red is not a pass).
 *
 * WHY `✗ UNAVAILABLE` EXISTS (ADVISORY-CRASH-DISTINCT-1). The same order, one
 * level down. Every advisory surface here used to sit in a bare try/catch, so a
 * checker that CRASHED, a checker that was MISSING, and a checker that ran fine
 * and had something mild to say all printed the same reassuring line. Absence of
 * a result is a distinct state, never a soft pass — so a checker that could not
 * run is now its own category, `✗ UNAVAILABLE`, counted in the --keep-going
 * totals and named in the final summary line. It is LOUD, not BLOCKING: no
 * advisory was promoted to a hard gate, and the exit code is untouched.
 *
 * THE ONE EXCEPTION (L2-HARDLEG-BLOCKING-1). Exactly one leg inside an otherwise
 * advisory block is HARD: a chain shard added or edited in this diff must not
 * enter with an `L2-fail` edge (spec §6.1). Being loud about that leg not firing
 * was not enough — so when, and ONLY when, this diff adds/edits at least one chain
 * shard AND the L2 checker produced no verdict, preflight now exits 1 instead of
 * printing `✗ UNAVAILABLE` and passing. Every other advisory, and the rest of the
 * L2 block, is untouched and still never affects the exit code. See the block
 * comment above `decideL2HardLeg()` for the shape and its measured blast radius.
 */
import { execSync, exec, spawnSync } from 'node:child_process';
import { gitEnv } from './_git-env-lib.mjs';
import { checkPreflightCap, refusalMessage } from './lib/preflight-cap.mjs';
import { affectedPlan, missingHygiene, AFFECTED_HYGIENE_CMDS } from './lib/affected-gates.mjs';
import { parseShardSpec, planShards, loadTimings } from './lib/preflight-shard.mjs';
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, renameSync, rmSync, unlinkSync, writeFileSync } from 'node:fs';
import { join, resolve, dirname } from 'node:path';
import { tmpdir, freemem } from 'node:os';
import { fileURLToPath } from 'node:url';

// PREFLIGHT-STALE-REFUSE-1: resolve the site-repo path LOUDLY, then validate it
// before any gate runs — never silently trust it. DEFAULT resolution (no --repo=)
// is UNCHANGED: the script's own on-disk location, which is always wherever the
// invoker is actually sitting and running it from. A dirty tree there is the
// invoker's own in-progress work — exactly what "run before every push" means,
// and exactly what the git-diff-vs-HEAD scoping throughout this file (helmPathsTouched,
// touchedFloorFiles, --changed, etc.) already assumes is normal — so default mode
// never refuses on it. An explicit --repo=<path> (WITH THE EQUALS — the documented
// silent-no-op trap, see memory feedback-generate-mjs-repo-flag-needs-equals) points
// at a checkout the invoker does NOT necessarily own — the shared repo/ tree, a
// leftover worktree, anything — so THAT path is refused if dirty or not a descendant
// of origin/main, closing the "silently resolves to a stale clone" hazard (P13,
// board/done/PREFLIGHT-STALE-REFUSE-1.md) without touching the pre-push gate every
// session already depends on.
function resolveRepoPath() {
  const flag = process.argv.find((a) => a.startsWith('--repo='));
  if (flag) return { path: resolve(flag.slice('--repo='.length)), via: '--repo= flag', strict: true };
  return { path: resolve(dirname(fileURLToPath(import.meta.url)), '..'), via: 'script location (default)', strict: false };
}

// Refuses (exit 1, plain diagnosis) when `strict` is true and repoPath is either
// dirty (`git status --porcelain` non-empty) or not a descendant of origin/main
// (`git merge-base --is-ancestor origin/main HEAD`). Always prints the resolved
// path + how it was reached; always prints why it was accepted when it is.
//
// GIT-ENV-LEAK-SWEEP-1 (2026-08-23): every git call here passes env: gitEnv(). This is SO #48's
// own instrument, so it is the worst possible place to answer about the wrong tree. `repoPath` can
// legitimately be a DIFFERENT repository from the ambient one (--repo=<path>), and under the
// pre-push hook an inherited GIT_DIR beats `cwd` outright. Measured on this branch before the fix:
// with GIT_DIR pointed at a second repo, this function printed "REFUSING: <repoPath> ... is not a
// descendant of origin/main" — a verdict computed from the OTHER repo, attributed by name to
// repoPath — while the real defect in repoPath (1 dirty path) went entirely unseen.
function assertRepoFresh(repoPath, via, strict) {
  console.log(`[repo-resolve] site-repo: ${repoPath} (via ${via})`);
  const fixMsg = '   Fix: pass --repo=<path> WITH THE EQUALS (--repo=<path>, not --repo <path>) at a clean, up-to-date checkout, or run from a clean worktree (git fetch + branch off current origin/main).';
  let isGitRepo = true;
  try {
    execSync('git rev-parse --is-inside-work-tree', { cwd: repoPath, env: gitEnv(), stdio: ['ignore', 'ignore', 'ignore'] });
  } catch { isGitRepo = false; }
  if (!isGitRepo) {
    console.error(`❌ REFUSING: ${repoPath} is not a git repository (or does not exist).`);
    console.error(fixMsg);
    process.exit(1);
  }
  let porcelain = '';
  try {
    porcelain = execSync('git status --porcelain', { cwd: repoPath, env: gitEnv(), stdio: ['ignore', 'pipe', 'ignore'] }).toString().trim();
  } catch { porcelain = ''; }
  if (strict && porcelain) {
    const lines = porcelain.split('\n');
    console.error(`❌ REFUSING: ${repoPath} is dirty (${lines.length} changed path(s)) — resolved via ${via}, not necessarily the invoker's own worktree, so it cannot be trusted as a clean source.`);
    for (const l of lines.slice(0, 10)) console.error(`     ${l}`);
    if (lines.length > 10) console.error(`     … and ${lines.length - 10} more`);
    console.error(fixMsg);
    process.exit(1);
  }
  let isDescendant = true;
  if (strict) {
    try {
      execSync('git rev-parse --verify origin/main', { cwd: repoPath, env: gitEnv(), stdio: 'ignore' });
      execSync('git merge-base --is-ancestor origin/main HEAD', { cwd: repoPath, env: gitEnv(), stdio: 'ignore' });
    } catch { isDescendant = false; }
    if (!isDescendant) {
      console.error(`❌ REFUSING: HEAD in ${repoPath} is not a descendant of origin/main (git merge-base --is-ancestor) — stale checkout.`);
      console.error(fixMsg);
      process.exit(1);
    }
  }
  console.log(strict
    ? `[repo-resolve] accepted: clean and descends from origin/main.`
    : `[repo-resolve] accepted: default resolution = invoker's own worktree, dirty/staleness check not applicable.`);
}

const { path: REPO, via: REPO_VIA, strict: REPO_STRICT } = resolveRepoPath();
// W10: any invocation at this tree voids an older verdict BEFORE it can refuse, self-test, plan
// shards or run a subset: a verdict on disk is only ever one written by a run that reached its own
// exit (installVerdictWriter below writes it). So the comment there ("a refused run leaves none")
// holds for every early-exit path, not only the full-run path.
// PREFLIGHT-VERDICT-PUSH-SAFETY-KEEP-1: --push-safety and --self-test never write a full verdict, so
// they must not destroy one either (a resume after a failed push needs it). The reader refuses a kept
// verdict whose head/tree differs, so keeping it cannot mislead.
if (!process.argv.includes('--push-safety') && !process.argv.includes('--self-test')) {
  try { unlinkSync(join(REPO, '.tmp', 'preflight-verdict.json')); } catch { /* none there */ }
}
assertRepoFresh(REPO, REPO_VIA, REPO_STRICT);
// PREFLIGHT-HARD-CAP-1: three runs per builder worktree (.wt/<ROW>), counted in .tmp/preflight-count;
// the fourth refuses before any gate starts. CI, the pre-push hook's own run, --self-test and
// PREFLIGHT_BUDGET_OVERRIDE=1 are never counted (scripts/lib/preflight-cap.mjs).
{
  const cap = checkPreflightCap({ repo: REPO, env: process.env, argv: process.argv, fs: { readFileSync, writeFileSync, mkdirSync } });
  if (cap.refused) { console.error(refusalMessage(cap)); process.exit(1); }
  if (cap.counted) console.log(`preflight budget: ${cap.reason} (PREFLIGHT-HARD-CAP-1)`);
}
// GIT-ENV-LEAK-SWEEP-1 (2026-08-23): was `{ ...process.env, ... }`. This object is the environment
// EVERY gate subprocess below inherits, so scrubbing GIT_* once here protects the whole suite, not
// just preflight's own git calls — a gate that shells to git can no longer be redirected at the
// outer repository by the pre-push hook that invoked it.
//
// ⚠ This is a no-op OUTSIDE a hook, by construction: with no GIT_* set, gitEnv() returns exactly
// what `{ ...process.env }` returned. Verdicts and numbers are therefore provably unchanged in CI
// and in a plain terminal run, and only differ where they were previously WRONG — under a hook.
const env = gitEnv({ PYTHONIOENCODING: 'utf-8' }); // Windows: python gates print ✓/✗

// MERGEGROUP-HARD-GATES-1: on a merge_group run the workflow exports
// DERIVED_ROOT (the ephemeral assembled tree). Preflight strips it from its own
// process and from the shared child `env` so the SUITE-WIDE isMainContext()
// stays PR-advisory — most advisory gates read in-tree artifacts that the
// scratch tree does NOT cover. The captured value is re-injected, per
// subprocess, ONLY for the DERIVED_ROOT_GATES commands (which know how to
// overlay-read the scratch tree), and those gates are classified HARD below
// via gateBlocks().
const MERGE_GROUP_DERIVED_ROOT =
  process.env.GITHUB_EVENT_NAME === 'merge_group' && process.env.DERIVED_ROOT && process.env.DERIVED_ROOT.trim()
    ? process.env.DERIVED_ROOT.trim() : '';
if (MERGE_GROUP_DERIVED_ROOT) {
  delete process.env.DERIVED_ROOT;
  if (env.DERIVED_ROOT) delete env.DERIVED_ROOT;
}

// --changed <ref>: incremental mode for local/pre-push runs only (PREFLIGHT-BUDGET-1 §1).
// Scopes verify_repo.py to files touched vs <ref>. CI never passes this — the
// land-verify.yml / deploy-to-dreamhost.yml workflows call the gates directly with a
// full-estate scan, so nothing here weakens what CI checks.
const changedIdx = process.argv.indexOf('--changed');
const changedRef = changedIdx !== -1 ? process.argv[changedIdx + 1] : null;
// DERIVED-SET-SELFTEST-1 context switch (DERIVED-SET-SELFTEST-PR-SCOPE-1,
// RULINGS DERIVED-SET-SCOPE-PR-1129 + DERIVED-SET-SCOPE-PR-MQ-FULL-CONFIRM-1129;
// reverses DERIVED-SELFTEST-SPEED-1, which had scoped merge_group and left
// pull_request full). Which `--changed` ref the live regen gate gets, by context:
//   · local / pre-push (`--changed <ref>` on preflight's own argv): that ref,
//     unchanged.
//   · pull_request CI (GITHUB_EVENT_NAME=pull_request, no --changed): SCOPED,
//     `--changed origin/<GITHUB_BASE_REF>` (default origin/main). scripts-verify.yml
//     checks out with fetch-depth 0 and its "Assert base ref resolvable" step reds
//     the job if that exact ref does not resolve. The gate diffs `<ref>...HEAD`
//     (merge-base), so only the PR's own paths count.
//   · merge_group, push/workflow_run on main, dispatch, schedule: FULL scan (no
//     --changed). This is the backstop that makes the pull_request scoping safe,
//     so nothing lands without the full live scan. A push:main run with the
//     scratch tree mounted is presented to preflight as merge_group by
//     scripts/ci/run-gate.mjs, and it lands here too: full.
//   · DERIVED_REGEN_LIVE_FULL=1 forces the full scan in every context (applied
//     where the command is built).
// Fail closed: a base ref that is not a plain branch name gives null (full
// scan). A ref that does not resolve, or a diff git cannot compute, already
// fails open to ALL entries inside the gate (selectCoveredByDiff).
// Whether the live gate runs at all is still decided separately, in every
// context, by derivedRegenLiveScopeTouched() below; this switch does not change it.
function derivedRegenLiveChangedRef(changedRefArg, e) {
  if (changedRefArg) return changedRefArg;
  if (e.GITHUB_EVENT_NAME !== 'pull_request') return null;
  const base = (e.GITHUB_BASE_REF || '').trim() || 'main';
  return /^[A-Za-z0-9._/-]+$/.test(base) && !base.startsWith('-') ? `origin/${base}` : null;
}
// The ` --changed <ref>` suffix appended to the gate's literal command in the GATES list (the
// literal stays at the call site: check-workflow-gate-parity.mjs reads gate commands lexically).
function derivedRegenLiveChangedSuffix(ref, e) {
  return (ref && e.DERIVED_REGEN_LIVE_FULL !== '1') ? ' --changed ' + ref : '';
}
const regenLiveChangedRef = derivedRegenLiveChangedRef(changedRef, process.env);
const BUDGET_MS = 60_000;

// The two §18 freshness commands (ratchet + fixture proof) that read the PR-only scratch assembly.
// The calibration-artifact --check leg is deliberately NOT here: it compares main's committed
// monolith against main's committed calibration and is consistent in every context (leave it).
// S18-FIXTURE-PR-DERIVED-ROOT-1: local/pre-push preflight runs in a PR context (no DERIVED_ROOT,
// no S18_DERIVED_ROOT) with no assembled tree — which is why every re-prove PR needed the in-branch
// `assemble-chaingraph.mjs --enroll` cure to pass the §18 freshness fixture. Assemble an EPHEMERAL
// monolith once (lazily, only when one of the two §18 freshness gates is about to run) and inject
// S18_DERIVED_ROOT for exactly those two commands; the scratch dir is removed on exit. Nothing
// changes on the main-side CI leg (MAIN_CONTEXT skips the assembly) or on merge_group
// (DERIVED_ROOT is mounted, and both gates give it precedence over S18_DERIVED_ROOT), and a caller
// that already exported S18_DERIVED_ROOT (the s18tree step in scripts-verify/land-verify) wins as-is.
// ⚠ DECLARED EARLY — BEFORE the reporting self-test's `process.exit(runSelfTest())` further down:
// gateEnvFor() is called by that self-test's runAdvisoryChecker() BEFORE MAIN_CONTEXT (far below) is
// initialized, and a TDZ ReferenceError here would be swallowed by its catch and misreport every
// synthetic checker as UNAVAILABLE (measured 2026-10-27). The context flip is applied where
// MAIN_CONTEXT is computed; until then this is false, which is exactly main's behavior.
const S18_FRESHNESS_PR_GATES = new Set([
  'node scripts/check-s18-digest-freshness.mjs',
  'node scripts/check-s18-digest-freshness.test.mjs',
]);
const S18_PR_DERIVED_ROOT_EXTERNAL =
  process.env.S18_DERIVED_ROOT && process.env.S18_DERIVED_ROOT.trim() ? process.env.S18_DERIVED_ROOT.trim() : '';
let s18PrDerivedRoot = null;
let s18PrContextEnabled = false; // flipped true after MAIN_CONTEXT is computed, PR contexts only
function ensureS18PrDerivedRoot() {
  if (S18_PR_DERIVED_ROOT_EXTERNAL) return S18_PR_DERIVED_ROOT_EXTERNAL;
  if (s18PrDerivedRoot) return s18PrDerivedRoot;
  const dir = resolve(tmpdir(), `s18-derived-${process.pid}`);
  mkdirSync(resolve(dir, 'chaingraph'), { recursive: true });
  const out = resolve(dir, 'chaingraph', 'chaingraph.json');
  execSync(`node scripts/assemble-chaingraph.mjs --out "${out}"`, { cwd: REPO, env, stdio: ['ignore', 'pipe', 'pipe'] });
  s18PrDerivedRoot = dir;
  process.on('exit', () => { try { rmSync(dir, { recursive: true, force: true }); } catch { /* best effort */ } });
  return dir;
}

// Child env for a gate subprocess: re-inject the ephemeral tree ONLY for the
// gates that read it (they were stripped above so nothing else inherits it).
function gateEnvFor(cmd) {
  if (MERGE_GROUP_DERIVED_ROOT && DERIVED_ROOT_GATES.has(cmd)) {
    return { ...env, DERIVED_ROOT: MERGE_GROUP_DERIVED_ROOT };
  }
  if (s18PrContextEnabled && S18_FRESHNESS_PR_GATES.has(cmd)) {
    return { ...env, S18_DERIVED_ROOT: ensureS18PrDerivedRoot() };
  }
  return env;
}

// PREFLIGHT-KEEPGOING-1 — run-all / report-all mode. STRICTLY ADDITIVE: with
// neither flag present KEEP_GOING is false, and every branch below that reads it
// collapses to exactly the code that was there before. Same gate list, same order,
// same fail-fast point, same exit code, same stdout on the default path.
const KEEP_GOING_FLAG = process.argv.includes('--keep-going');
// --quiet (2026-08-17, Tim: token optimizations with little downside). OUTPUT-ONLY: same gates,
// same order, same exit code, same fail-fast point. Suppresses the per-gate "▶ label … ✓ (ms)"
// progress lines (~180 lines on a green run) and prints only: failures/advisories WITH the gate
// label and their captured output, DID-NOT-RUN lines, the TOTAL, the budget advisory, and the
// summary blocks. A green run under --quiet is therefore ~10 lines. Sessions that must READ
// preflight output should use it; humans watching a terminal probably want the default.
const QUIET = process.argv.includes('--quiet');
// PREFLIGHT-QUICK-1: --quick — the fixed ≤90 s subset every builder runs before
// push. The full suite measures ≈660 s on this machine, past the 600 s tool-call
// cap, so dispatch guidance told builders to skip preflight and push — and the
// cheapest gates (a baseline bump, a tool-number check, copy hallmarks) were
// exactly the ones being skipped. --quick fixes the economics instead of the
// guidance: a FIXED subset, in a FIXED order (QUICK_GATES below), finishing well
// inside 90 s, printing its wall time AND the list of gates it did NOT run (a
// green --quick must never read as "preflight ran" — SO #34c). `--quick
// --self-test` asserts the subset ordering and the 90 s budget on a clean tree.
// ⛔ It removes NO gate from the full suite below — the fence of its row.
const QUICK = process.argv.includes('--quick');
// PREPUSH-SAFETY-LEG-1: --push-safety — the pre-push hook's leg when the diff
// touches gate machinery. Composition: the ENTIRE quick set (QUICK_GATES), plus
// a changed-file secret scan, plus the per-kernel preflight of every touched
// kernel, plus the self-test / node --test of every changed gate script. It
// removes NO gate from the full suite (which still runs in CI on the PR head
// and the merge_group tree); it replaces only the hook's LOCAL full run, whose
// measured ≈660 s on the shared host capped push throughput for every builder.
const PUSH_SAFETY = process.argv.includes('--push-safety');
let _pendingLabel = null; // under --quiet we defer printing "▶ label" until we know it failed
function gateStart(label) { if (QUIET) { _pendingLabel = label; return; } process.stdout.write(`▶ ${label} … `); }
function gatePass(msg)    { if (QUIET) { _pendingLabel = null; return; } console.log(msg); }
function gateFail(msg)    { if (QUIET && _pendingLabel !== null) { process.stdout.write(`▶ ${_pendingLabel} … `); _pendingLabel = null; } console.log(msg); }
// --expect-red <gate-id>, repeatable. PER-INVOCATION ONLY — resolved against the
// gate labels at startup, named in the output, and gone when the process exits.
// No file is read or written; nothing carries into the next run.
const EXPECT_RED = process.argv.reduce((acc, a, i) => {
  if (a === '--expect-red' && process.argv[i + 1]) acc.push(process.argv[i + 1]);
  return acc;
}, []);
// `let`, not `const`: a CI run on main promotes this to true below, once
// isMainContext() is available (see the MAIN_CONTEXT assignment). Every branch
// that reads KEEP_GOING is far below that point — first use is the gate loop.
let KEEP_GOING = KEEP_GOING_FLAG || EXPECT_RED.length > 0;
const expectedRedFor = (label) =>
  EXPECT_RED.find((id) => label.toLowerCase().includes(id.toLowerCase())) || null;

// ── ADVISORY-CRASH-DISTINCT-1: A CHECKER THAT COULD NOT RUN IS NOT AN ADVISORY ──
// SO #34c ("a missing gate result is a DISTINCT state, never a green one"), applied
// to the advisory surfaces. Before this, every advisory in this file sat in a bare
// `try { … } catch { … }`, so THREE different outcomes printed the same line:
//   · the checker ran and had something mild to say   → a real, readable result
//   · the checker was missing / could not be spawned  → NO RESULT AT ALL
//   · the checker crashed (syntax error, throw, kill) → NO RESULT AT ALL
// The last two now print `✗ UNAVAILABLE` — their own category, counted in the
// --keep-going totals and named in the final summary line — because "we learned
// nothing" must never read like "we learned something mild".
//
// ⛔ WHAT THIS DELIBERATELY DOES NOT DO. It does not promote any advisory to a
// hard gate: UNAVAILABLE is LOUD, not BLOCKING, and no exit code changes. That
// promotion is a separate decision and is explicitly out of this row's fence.
//
// CLASSIFICATION IS EVIDENCE-BASED AND DELIBERATELY NARROW. The DEFAULT is "it
// ran" — a failure is only called UNAVAILABLE on positive evidence that no verdict
// was produced:
//   (1) a spawn-class errno on the child (ENOENT/EACCES/…) — it never started;
//   (2) killed by a signal — it died before reaching a verdict;
//   (3) no exit status at all;
//   (4) the shell could not execute it ("is not recognized…", "command not found")
//       — the Windows path, where a missing binary surfaces as exit 1, not ENOENT;
//   (5) a module-resolution failure — node never reached the checker's own code;
//   (6) an UNCAUGHT throw: an error-name line AND a stack frame in stderr.
// ⚠ (6) requires BOTH halves on purpose, and the whole rule set was VERIFIED BY
// MEASUREMENT (2026-08-23) against the real red output of the four gates this row
// names — CGSHARD-1, REGISTRY-RESOLVE-STATIC-1, EUC-SITE-1 (both legs) and the
// kernel-VM explainer freshness gate. Every one exits 1 with a plain diagnostic
// line, no stack frame, no error-name line ⇒ every one still classifies as RAN and
// still prints `⚠ ADVISORY`. A checker that deliberately exits non-zero to report
// a finding IS a result, and stays one. Two of those measured stderr bodies are
// pinned as fixtures in the self-test below so that guarantee cannot silently rot.
const SPAWN_ERRNOS = new Set([
  'ENOENT', 'EACCES', 'EPERM', 'ENOEXEC', 'EISDIR', 'ELOOP',
  'E2BIG', 'EMFILE', 'ENFILE', 'ENOMEM', 'EAGAIN', 'ETXTBSY',
]);
// ⚠ Both of these are matched against STDERR ONLY, and both are anchored to the
// SHELL's own phrasing rather than to loose words like "not found". A gate that
// prints `✗ registry/kernel/abc.json: not found` as part of a legitimate finding
// must stay a RESULT — so a bare `: not found` is deliberately NOT a signal here.
const SHELL_CANNOT_EXEC = /is not recognized as an internal or external command|: command not found|^(?:sh|bash|dash|zsh|\/bin\/\w+)(?::\s*\d+)?:[^\n]*: not found$|The system cannot find the path specified/m;
const MODULE_LOAD_FAILURE = /ERR_MODULE_NOT_FOUND|ERR_UNKNOWN_FILE_EXTENSION|Cannot find module|Cannot find package/;
const UNCAUGHT_ERROR_NAME = /^(?:\w*Error|\w*Exception)\b|^\s*throw \w+;\s*$/m;
const STACK_FRAME = /^\s+at\s+\S+/m;

// Every state a run-list result may carry. The --keep-going tally is derived from
// THIS list, so a new state that nobody wired into the summary shows up as
// `uncategorised` instead of quietly vanishing out of the accounting.
const RESULT_STATES = ['PASS', 'FAIL', 'EXPECTED-RED', 'DID-NOT-RUN', 'ADVISORY', 'UNAVAILABLE'];

// Advisory checkers whose result never arrived. Filled from BOTH the main gate loop
// (a shared-derived-artifact gate that is advisory on a PR) and the trailing advisory
// block at the bottom of this file, then surfaced in the FINAL summary line — the one
// line every invocation prints, including a plain fail-fast run that never reaches the
// --keep-going summary block.
const unavailableAdvisories = []; // [{ label, reason }]

// Node leads a crash with a LOCATION header (`C:\…\x.mjs:12`, `[eval]:1`) and a
// caret line before the sentence that says what actually happened, so "first
// non-empty line" reports the least useful part. Prefer the first line that names
// a cause; fall back to the first non-empty line only if none does.
const CAUSE_LINE = /^(?:\w*Error|\w*Exception)\b|Cannot find (?:module|package)|is not recognized as an internal or external command|: command not found|: not found\b|The system cannot find the path specified/;
function firstDiagnosticLine(text) {
  const lines = (text || '').split('\n').map((l) => l.trim()).filter(Boolean);
  const line = lines.find((l) => CAUSE_LINE.test(l)) || lines[0];
  if (!line) return '(no output)';
  return line.length > 160 ? `${line.slice(0, 157)}…` : line;
}

/**
 * Did the checker actually produce a verdict, or did it never get that far?
 * @param {any} e the error `execSync` threw
 * @returns {{ ran: boolean, reason: string }}
 */
function classifyExecFailure(e) {
  const stderr = e?.stderr?.toString() || '';
  if (e?.code && SPAWN_ERRNOS.has(e.code)) {
    return { ran: false, reason: `the checker could not be started (${e.code}) — missing, unreadable or not executable` };
  }
  if (e?.signal) {
    return { ran: false, reason: `the checker was killed by ${e.signal} before producing a verdict` };
  }
  if (e?.status === null || e?.status === undefined) {
    return { ran: false, reason: 'the checker produced no exit status, so it produced no verdict' };
  }
  // ⚠ stderr ONLY, on purpose. A checker's own findings go to stdout as often as
  // not, and matching them here would reclassify a real result as "no result" —
  // the exact inversion this row exists to prevent. The shell and node both write
  // these two classes of failure to stderr.
  if (SHELL_CANNOT_EXEC.test(stderr)) {
    return { ran: false, reason: `the checker could not be executed: ${firstDiagnosticLine(stderr)}` };
  }
  if (MODULE_LOAD_FAILURE.test(stderr)) {
    return { ran: false, reason: `the checker never loaded: ${firstDiagnosticLine(stderr)}` };
  }
  if (UNCAUGHT_ERROR_NAME.test(stderr) && STACK_FRAME.test(stderr)) {
    return { ran: false, reason: `the checker crashed before reporting: ${firstDiagnosticLine(stderr)}` };
  }
  return { ran: true, reason: `the checker ran and exited ${e?.status}` };
}

/**
 * Execute an advisory checker and return exactly ONE of three outcomes. ⛔ Never
 * throws — an advisory must not be able to abort preflight, which is precisely why
 * these lived in a swallowing try/catch in the first place. The swallowing is kept;
 * the CONFLATION is what this removes.
 *   { state: 'RAN',         out }          executed, exited 0
 *   { state: 'WARNED',      out, reason }  executed, exited non-zero — a real result
 *   { state: 'UNAVAILABLE', out, reason }  never produced a verdict
 */
function runAdvisoryChecker(cmd) {
  try {
    return { state: 'RAN', out: execSync(cmd, { cwd: REPO, env: gateEnvFor(cmd), stdio: ['ignore', 'pipe', 'pipe'] }).toString(), reason: '' };
  } catch (e) {
    const c = classifyExecFailure(e);
    const out = (e?.stdout?.toString() || '') + (e?.stderr?.toString() || '');
    return { state: c.ran ? 'WARNED' : 'UNAVAILABLE', out, reason: c.reason };
  }
}

/** Print the `✗ UNAVAILABLE` line for an advisory and record it for the summary. */
function gateUnavailable(label, reason, out) {
  gateFail(`✗ UNAVAILABLE — ${reason}`);
  const detail = (out || '').trim();
  if (detail) console.log('\n' + detail + '\n');
  unavailableAdvisories.push({ label, reason });
}

/**
 * Tally a result ledger by state. `uncategorised` is the load-bearing field: a
 * result whose state is not in RESULT_STATES is COUNTED AS MISSING rather than
 * silently dropped, so `accounted` can never be talked up to match `length`.
 */
function tallyResults(rs) {
  const counts = Object.fromEntries(RESULT_STATES.map((s) => [s, 0]));
  let uncategorised = 0;
  for (const r of rs) {
    if (Object.prototype.hasOwnProperty.call(counts, r.state)) counts[r.state] += 1;
    else uncategorised += 1;
  }
  return { counts, accounted: RESULT_STATES.reduce((n, s) => n + counts[s], 0), uncategorised };
}

/** The clause appended to the FINAL summary line when an advisory produced no result. */
function unavailableClause(n) {
  return n ? `  ⚠ ${n} advisory checker(s) ✗ UNAVAILABLE — they could not run, so they reported NOTHING.` : '';
}

/**
 * The UNAVAILABLE roll-up, printed immediately above the verdict so it cannot be
 * scrolled past. An UNAVAILABLE is not a failure and not an advisory — it is the
 * absence of either, which is exactly why it needs a name (SO #34c). ⛔ It does
 * NOT block: no advisory was promoted to a hard gate by this row.
 */
function printUnavailableBlock() {
  if (!unavailableAdvisories.length) return;
  console.log(`\n✗ ${unavailableAdvisories.length} ADVISORY CHECKER(S) UNAVAILABLE — they could not run, so they reported NOTHING:`);
  for (const u of unavailableAdvisories) console.log(`    ✗ ${u.label}\n        ↳ ${u.reason}`);
  console.log('    ⛔ This is NOT "advisory" and NOT a pass — nothing was measured here (SO #34c).');
  console.log('    Nothing in THIS roll-up blocks. The one promoted hard leg (L2-HARDLEG-BLOCKING-1,');
  console.log('    below) exits before this list is ever printed, so it can never appear here.');
}

// ── L2-HARDLEG-BLOCKING-1: THE ONE HARD LEG INSIDE THE ADVISORY L2 BLOCK ─────
// The L2 block at the bottom of this file is ADVISORY overall — L2-indeterminate
// is coverage, not wrongness, L2-G is mid-authoring and L3 is parked — but it
// carries ONE genuinely hard leg (spec §6.1): a chain shard ADDED or EDITED in
// this diff must not enter with an `L2-fail` edge.
//
// ⛔ THE DEFECT THIS CLOSES. A hard leg living inside an advisory block inherits
// the block's failure mode: when the checker could not run, the leg did not fire,
// and NOTHING said the hard leg had been skipped — the surrounding advisory still
// printed and preflight still said PASSED. ADVISORY-CRASH-DISTINCT-1 made the
// non-firing VISIBLE (the UNAVAILABLE reason names this leg) and deliberately left
// it non-blocking, because promoting a hard gate was outside that row's fence.
//
// ✅ THE SHAPE, and why it is conditioned rather than absolute. Blocking on EVERY
// could-not-run would red every push the moment the checker breaks, including the
// overwhelming majority that touch no chain at all and therefore lose nothing hard.
// The leg's SUBJECT SET is exactly the touched chain shards, so:
//   · touched chains ≥ 1 and no verdict  ⇒ BLOCK. The hard leg had real subjects
//     and did not run over them; an unrun hard leg is an absent result, never a
//     pass (SO #34c).
//   · touched chains = 0 and no verdict   ⇒ report `✗ UNAVAILABLE`, do not block.
//     Nothing hard was lost; the advisory surface is still reported as missing.
// Measured blast radius (2026-08-23, origin/main 538c41ed): 5 of the last 200
// commits on main touched a chain shard, so the blocking condition is reachable on
// ~2.5% of pushes AND only when the checker is simultaneously broken.
//
// ⛔ WHY NO CI-ONLY VARIANT. `check-chain-l2-contracts.mjs` is pure Node — no
// execSync, no network, no external binary, no WSL — so "could not run" here is
// exceptional (missing file / crash / OOM), NOT the environment-dependent absence
// SO #53 describes. CI therefore has no extra knowledge to condition on, a broken
// checker is ALREADY hard-caught there by the `Chain L2 contract-composition
// selftest` gate that imports it, and an env-conditional gate is precisely the
// local-vs-CI divergence SO #54 warns about. One rule, both environments.
//
// PURE by design: no I/O, no process.exit, no printing. That is what lets the
// self-test drive the REAL decision instead of a paraphrase of it (SO #34).
const L2_LEG_STATES = [
  'BLOCKED-COULD-NOT-RUN', // no verdict AND ≥1 touched chain — the leg did not fire over real subjects
  'BLOCKED-L2-FAIL',       // verdict says a touched chain carries an L2-fail edge
  'NO-VERDICT-NO-SUBJECT', // no verdict, but nothing touched — advisory loss only
  'CHECKED-CLEAN',         // every touched chain was assessed and none is L2-fail
  'CHECKED-INCOMPLETE',    // ≥1 touched chain absent from the report — assessed NOTHING about it
  'NO-SUBJECT',            // verdict present, this diff touches no chain shard
];

/**
 * Decide the L2 hard leg. ⛔ The ONLY place the blocking question is answered.
 * @param {null|{chains?: Array<{name:string,verdict:string,findings?:Array<{code:string}>}>}} rep
 *        the checker's parsed --json report, or null when it produced none
 * @param {Set<string>} touchedChainNames chain shard names added/edited in this diff
 * @returns {{state:string, block:boolean, subjects:string[],
 *            fails:Array<{name:string,findings:Array<{code:string}>}>, unassessed:string[]}}
 */
function decideL2HardLeg(rep, touchedChainNames) {
  const subjects = [...(touchedChainNames || [])].sort();
  if (!rep) {
    return subjects.length
      ? { state: 'BLOCKED-COULD-NOT-RUN', block: true, subjects, fails: [], unassessed: subjects }
      : { state: 'NO-VERDICT-NO-SUBJECT', block: false, subjects, fails: [], unassessed: [] };
  }
  const assessed = new Map((rep.chains || []).map((c) => [c.name, c]));
  // ⚠ Order matters: a diff touching BOTH a failing chain and an unassessed one
  // must still block on the failure rather than downgrade to "incomplete".
  const fails = subjects.map((n) => assessed.get(n)).filter((c) => c && c.verdict === 'L2-fail')
    .map((c) => ({ name: c.name, findings: c.findings || [] }));
  const unassessed = subjects.filter((n) => !assessed.has(n));
  if (fails.length) return { state: 'BLOCKED-L2-FAIL', block: true, subjects, fails, unassessed };
  if (!subjects.length) return { state: 'NO-SUBJECT', block: false, subjects, fails, unassessed };
  if (unassessed.length) return { state: 'CHECKED-INCOMPLETE', block: false, subjects, fails, unassessed };
  return { state: 'CHECKED-CLEAN', block: false, subjects, fails, unassessed };
}

/**
 * ADVISORY-CRASH-DISTINCT-1's control (SO #40b: prove RED before GREEN). Runs the
 * REAL classifier over REAL failed subprocesses and the REAL tally over a synthetic
 * ledger — it does not re-implement any of it. Hermetic: no network, no estate scan,
 * no filesystem writes, ~1s.
 */
// WHY THIS LIVES HERE AND NOT BESIDE THE HELPER: the --self-test dispatch below
// invokes runSelfTest(), which both MUTATES this note (by driving the real
// touchedKernelFilesForJsdoc() over fixture repos) and READS it (to assert the
// @{u}-fallback note the gate lines print). Declared before that dispatch, so
// the `let` is initialized whenever the helper or the self-test touches it
// (HOOK-TOUCHED-SET-REBASE-1). The helper and the gate-line tag live further
// down, next to the gates that consume them.
let TOUCHED_SET_BASE_NOTE = '';
function runSelfTest() {
  const failures = [];
  const check = (name, ok, detail) => {
    console.log(`  ${ok ? '✓' : '✗'} ${name}${detail ? ` — ${detail}` : ''}`);
    if (!ok) failures.push(name);
  };
  console.log('▶ preflight --self-test (ADVISORY-CRASH-DISTINCT-1: could-not-run is its own state'
    + ' · L2-HARDLEG-BLOCKING-1: could-not-run must not skip the hard leg'
    + ' · HOOK-TOUCHED-SET-REBASE-1: the touched kernel set is computed against the PR base)\n');

  console.log('RED — a checker that CANNOT RUN must classify as UNAVAILABLE:');
  for (const [name, cmd] of [
    ['missing script (module resolution)', 'node scripts/__advisory_crash_distinct_1_absent__.mjs'],
    ['missing binary (shell cannot execute)', '__advisory_crash_distinct_1_no_such_binary__ --check'],
    ['syntax error in the checker', 'node -e "const = ;"'],
    ['uncaught throw in the checker', 'node -e "throw new Error(\'acd1 self-test crash\')"'],
  ]) {
    const r = runAdvisoryChecker(cmd);
    check(name, r.state === 'UNAVAILABLE', `state=${r.state}${r.reason ? ` · ${r.reason}` : ''}`);
  }

  console.log('\nWARN — a checker that RAN and warned must stay a result, never UNAVAILABLE:');
  const warnCmd = 'node -e "console.error(\'gen-x --check: artifact is stale, re-run the generator\'); process.exit(1)"';
  const warned = runAdvisoryChecker(warnCmd);
  check('non-zero exit with a plain diagnostic', warned.state === 'WARNED', `state=${warned.state} · ${warned.reason}`);
  const fatal = runAdvisoryChecker('node -e "console.error(\'FATAL: 3 surface(s) out of sync\'); process.exit(2)"');
  check('deliberate FATAL diagnosis (exit 2)', fatal.state === 'WARNED', `state=${fatal.state} · ${fatal.reason}`);
  // FALSE-POSITIVE GUARDS. A finding that merely CONTAINS the words a shell uses
  // when it cannot execute something is still a finding — on stdout or stderr.
  const notFoundStdout = runAdvisoryChecker('node -e "console.log(\'registry/kernel/abc.json: not found\'); process.exit(1)"');
  check('a finding that says "not found" on stdout stays a result',
    notFoundStdout.state === 'WARNED', `state=${notFoundStdout.state} · ${notFoundStdout.reason}`);
  const notFoundStderr = runAdvisoryChecker('node -e "console.error(\'  x 3 declared artifact(s): not found\'); process.exit(1)"');
  check('a finding that says "not found" on stderr stays a result',
    notFoundStderr.state === 'WARNED', `state=${notFoundStderr.state} · ${notFoundStderr.reason}`);

  // Pinned fixtures: the VERBATIM stderr measured 2026-08-23 from two of the four
  // advisory-on-PR gates this row names. If a future widening of the crash rules
  // would reclassify a genuine single-writer staleness warning as "could not run",
  // it reds here instead of on somebody's push.
  const MEASURED = [
    ['CGSHARD-1 (assemble-chaingraph --check)',
      'DRIFT  chaingraph.json does NOT match assembled output from shards.\n'
      + '  committed length: 3432250, assembled length: 3432095\n'
      + '  first diff at byte 2855:\n'
      + '  HASH-NEUTRAL DRIFT — no hash can move here. The main-side derived-artifacts regen assembles and commits chaingraph.json after merge (SO #35 single writer).\n'
      + '  ASSEMBLY VERDICT: AUTO-LAND — node-modified 503-canton-tokenization-readiness-diagnostic\n'],
    ['REGISTRY-RESOLVE-STATIC-1 (gen-registry-kernel-resolve --check)',
      '✗ REGISTRY-RESOLVE-STATIC-1 kernel-resolve coverage FAILED — 1 problem(s):\n'
      + '  • stale 00bf25e2ac76c12d2bc9de448a1c9d767c67581310b599637d193d2f949b708a.json (on-disk content does not match recomputed record)\n\n'
      + 'Missing/stale (1) — regenerate: node scripts/gen-registry-kernel-resolve.mjs --write\n'],
    ['EUC-SITE-1 (gen-euc-register --check)',
      'gen-euc-register --check: 1 entries drifted from chaingraph.json, e.g. 503-canton-tokenization-readiness-diagnostic.register.json -- re-run `node scripts/gen-euc-register.mjs`\n'],
    ['kernel-VM explainer freshness (gen-kernel-vm-explainer --check)',
      'gen-kernel-vm-explainer --check: chaingraph/kernel-vm-explainer.html is out of sync with the generator.\nRun `node chaingraph/vm/scripts/gen-kernel-vm-explainer.mjs` to regenerate.\n'],
  ];
  for (const [name, stderr] of MEASURED) {
    const c = classifyExecFailure({ status: 1, signal: null, stdout: Buffer.from(''), stderr: Buffer.from(stderr) });
    check(`measured red stays advisory: ${name}`, c.ran === true, `ran=${c.ran} · ${c.reason}`);
  }

  // ── L2-HARDLEG-BLOCKING-1 controls ────────────────────────────────────────
  // Drives the REAL decideL2HardLeg() — the same function the live L2 block calls
  // — over synthetic reports. Hermetic: no checker is spawned, no estate is read.
  // ⚠⚠ THE FIRST CONTROL IS THE ROW. On origin/main (538c41ed) this function does
  // not exist and the equivalent path printed `✗ UNAVAILABLE` and let the push
  // through; here it must BLOCK.
  console.log('\nL2 HARD LEG — a checker that could not run must not let a touched chain through (L2-HARDLEG-BLOCKING-1):');
  const repClean = { chains: [{ name: 'alpha-chain', verdict: 'L2-pass', findings: [] }] };
  const repFail = {
    chains: [
      { name: 'alpha-chain', verdict: 'L2-pass', findings: [] },
      { name: 'rtp-participation', verdict: 'L2-fail', findings: [{ code: 'shared-input-domain-disjoint' }] },
    ],
  };
  const dNoRunTouched = decideL2HardLeg(null, new Set(['alpha-chain']));
  check('RED — no verdict + a touched chain shard ⇒ BLOCKS',
    dNoRunTouched.block === true && dNoRunTouched.state === 'BLOCKED-COULD-NOT-RUN',
    `state=${dNoRunTouched.state} block=${dNoRunTouched.block} unassessed=${dNoRunTouched.unassessed.join(',')}`);
  const dNoRunUntouched = decideL2HardLeg(null, new Set());
  check('GREEN — no verdict + NO touched chain ⇒ does NOT block (a broken checker must not red every push)',
    dNoRunUntouched.block === false && dNoRunUntouched.state === 'NO-VERDICT-NO-SUBJECT',
    `state=${dNoRunUntouched.state} block=${dNoRunUntouched.block}`);
  const dFail = decideL2HardLeg(repFail, new Set(['rtp-participation']));
  check('RED — checker ran, a TOUCHED chain carries an L2-fail edge ⇒ BLOCKS',
    dFail.block === true && dFail.state === 'BLOCKED-L2-FAIL' && dFail.fails[0].name === 'rtp-participation',
    `state=${dFail.state} fails=${dFail.fails.map((f) => f.name).join(',')}`);
  const dFailUntouched = decideL2HardLeg(repFail, new Set());
  check('ADVISORY PRESERVED — the same L2-fail chain UNTOUCHED ⇒ does NOT block (rest of L2 stays advisory)',
    dFailUntouched.block === false && dFailUntouched.state === 'NO-SUBJECT',
    `state=${dFailUntouched.state} block=${dFailUntouched.block}`);
  const dBoth = decideL2HardLeg(repFail, new Set(['rtp-participation', 'not-in-report']));
  check('RED wins — a touched failure plus a touched unassessed chain still blocks on the failure',
    dBoth.block === true && dBoth.state === 'BLOCKED-L2-FAIL' && dBoth.unassessed.includes('not-in-report'),
    `state=${dBoth.state} unassessed=${dBoth.unassessed.join(',')}`);
  const dClean = decideL2HardLeg(repClean, new Set(['alpha-chain']));
  check('GREEN — a touched chain assessed L2-pass ⇒ does NOT block',
    dClean.block === false && dClean.state === 'CHECKED-CLEAN' && dClean.unassessed.length === 0,
    `state=${dClean.state} block=${dClean.block}`);
  const dIncomplete = decideL2HardLeg(repClean, new Set(['brand-new-chain']));
  check('NOT SILENT — a touched chain absent from the report reports CHECKED-INCOMPLETE, never "checked, none L2-fail"',
    dIncomplete.block === false && dIncomplete.state === 'CHECKED-INCOMPLETE'
      && dIncomplete.unassessed.join(',') === 'brand-new-chain',
    `state=${dIncomplete.state} unassessed=${dIncomplete.unassessed.join(',')}`);
  const legStates = [dNoRunTouched, dNoRunUntouched, dFail, dFailUntouched, dBoth, dClean, dIncomplete]
    .map((d) => d.state);
  check('every leg outcome is a DECLARED state — no unnamed path where the leg neither fires nor reports',
    legStates.every((s) => L2_LEG_STATES.includes(s))
      && new Set(legStates).size === L2_LEG_STATES.length,
    `${new Set(legStates).size}/${L2_LEG_STATES.length} declared states exercised`);

  console.log('\nACCOUNTING — every state is categorised, and an unknown state is DETECTED:');
  const ledger = RESULT_STATES.map((s) => ({ label: `synthetic ${s}`, state: s, ms: 0 }));
  const full = tallyResults(ledger);
  check('one of every state is fully accounted for',
    full.accounted === ledger.length && full.uncategorised === 0,
    `accounted=${full.accounted}/${ledger.length} uncategorised=${full.uncategorised}`);
  check('ADVISORY and UNAVAILABLE are counted, not dropped',
    full.counts.ADVISORY === 1 && full.counts.UNAVAILABLE === 1,
    `ADVISORY=${full.counts.ADVISORY} UNAVAILABLE=${full.counts.UNAVAILABLE}`);
  const rogueLedger = [...ledger, { label: 'synthetic rogue', state: 'SOMETHING-NEW', ms: 0 }];
  const rogue = tallyResults(rogueLedger);
  check('an unknown state fails the reconciliation instead of being absorbed (RED control)',
    rogue.uncategorised === 1 && rogue.accounted !== rogueLedger.length,
    `uncategorised=${rogue.uncategorised} accounted=${rogue.accounted} of ${rogueLedger.length}`);

  console.log('\nSUMMARY — the UNAVAILABLE count reaches the final summary line:');
  check('clause present when an advisory could not run', /UNAVAILABLE/.test(unavailableClause(2)), unavailableClause(2).trim());
  check('clause absent when every advisory reported', unavailableClause(0) === '', '(empty)');

  // HOOK-TOUCHED-SET-REBASE-1 — the touched-set base control. Fixture: a repo
  // whose branch carries its own kernel, was PUSHED (so @{u} exists), then was
  // rebased onto a main that ADDED kernel X — @{u} left pointing at the
  // PRE-rebase tip, exactly the #1862 shape. Drives the REAL
  // touchedKernelFilesForJsdoc() against the fixture (the self-test runs the
  // real decision, never a paraphrase of it — SO #34), and reproduces the OLD
  // @{u}-based computation over the SAME commits as the negative control.
  // Hermetic: a local bare remote only — no network, no estate files touched,
  // temp dir removed before returning.
  console.log('\nHOOK-TOUCHED-SET-REBASE-1 — the touched kernel set is computed against the PR base');
  console.log('  (merge-base origin/main HEAD), never the stale post-rebase @{u}:');
  const g = (cmd, cwd) => execSync(cmd, { cwd, env, stdio: ['ignore', 'pipe', 'ignore'] }).toString().trim();
  const mkKernelDir = (dir) => { const d = join(dir, 'chaingraph', 'kernels'); mkdirSync(d, { recursive: true }); return d; };
  const tmpRoot = mkdtempSync(join(tmpdir(), 'ainum-touched-set-'));
  try {
    // Fixture 1 — origin/main present (the normal rebase case).
    const rem = join(tmpRoot, 'origin.git');
    const wrk = join(tmpRoot, 'work');
    g(`git init -q --bare "${rem}"`, tmpRoot);
    g(`git init -q -b main "${wrk}"`, tmpRoot);
    g('git config user.email fixture@example.test', wrk);
    g('git config user.name fixture', wrk);
    writeFileSync(join(wrk, 'README.md'), 'base\n');
    g('git add README.md', wrk);
    g('git commit -q -m base', wrk);
    g(`git remote add origin "${rem}"`, wrk);
    g('git push -q -u origin main', wrk);
    g('git checkout -q -b feature', wrk);                    // the branch's own kernel
    writeFileSync(join(mkKernelDir(wrk), 'feat.kernel.mjs'), 'export const feat = 1;\n');
    g('git add -A', wrk);
    g('git commit -q -m "feature kernel"', wrk);
    g('git push -q -u origin feature', wrk);                 // @{u} now exists — the PRE-rebase tip
    g('git checkout -q main', wrk);                          // main lands kernel X and pushes it
    writeFileSync(join(mkKernelDir(wrk), 'x.kernel.mjs'), 'export const x = 1;\n');
    g('git add -A', wrk);
    g('git commit -q -m "main kernel X"', wrk);
    g('git push -q origin main', wrk);
    g('git checkout -q feature', wrk);
    g('git rebase -q main', wrk);                            // rebased; @{u} stays at the pre-rebase tip
    const fixedSet = touchedKernelFilesForJsdoc(wrk).sort();
    check("PR base (with the fix): main's kernel X NOT in the touched set, the branch's own kernel IS",
      JSON.stringify(fixedSet) === JSON.stringify(['chaingraph/kernels/feat.kernel.mjs']),
      `touched=[${fixedSet.join(', ')}]`);
    // NEGATIVE control: the OLD base resolution (@{u}) over the SAME commits —
    // the exact command sequence the pre-row helper ran.
    const oldUpstream = g('git rev-parse --abbrev-ref --symbolic-full-name @{u}', wrk);
    const oldBase = g(`git merge-base ${oldUpstream} HEAD`, wrk);
    const oldSet = g(`git diff --name-only --diff-filter=ACM ${oldBase} HEAD`, wrk)
      .split('\n').filter((f) => f.startsWith('chaingraph/kernels/') && f.endsWith('.mjs')).sort();
    check("NEGATIVE (old @{u} base, same commits): main's kernel X IS swept in — the #1862 defect reproduced",
      JSON.stringify(oldSet) === JSON.stringify(['chaingraph/kernels/feat.kernel.mjs', 'chaingraph/kernels/x.kernel.mjs']),
      `touched=[${oldSet.join(', ')}]`);

    // Fixture 2 — origin/main ABSENT: the @{u} fallback must fire AND say so
    // (TOUCHED_SET_BASE_NOTE is what the consuming gate lines append).
    const wrk2 = join(tmpRoot, 'work2');
    g(`git init -q -b main "${wrk2}"`, tmpRoot);
    g('git config user.email fixture@example.test', wrk2);
    g('git config user.name fixture', wrk2);
    writeFileSync(join(wrk2, 'README.md'), 'base\n');
    g('git add README.md', wrk2);
    g('git commit -q -m base', wrk2);
    g('git checkout -q -b feature', wrk2);
    writeFileSync(join(mkKernelDir(wrk2), 'feat.kernel.mjs'), 'export const feat = 1;\n');
    g('git add -A', wrk2);
    g('git commit -q -m "feature kernel"', wrk2);
    g('git branch --set-upstream-to=main feature', wrk2);    // @{u} = local main; no origin exists
    g('git checkout -q main', wrk2);
    writeFileSync(join(mkKernelDir(wrk2), 'x.kernel.mjs'), 'export const x = 1;\n');
    g('git add -A', wrk2);
    g('git commit -q -m "main kernel X"', wrk2);
    g('git checkout -q feature', wrk2);
    const fallbackSet = touchedKernelFilesForJsdoc(wrk2).sort();
    check('fallback (@{u}, origin/main absent) computes AND the note names it — the gate lines can say so',
      TOUCHED_SET_BASE_NOTE.includes('@{u}') && TOUCHED_SET_BASE_NOTE.includes('origin/main absent')
        && JSON.stringify(fallbackSet) === JSON.stringify(['chaingraph/kernels/feat.kernel.mjs']),
      `note="${TOUCHED_SET_BASE_NOTE}" touched=[${fallbackSet.join(', ')}]`);
  } finally {
    rmSync(tmpRoot, { recursive: true, force: true });
  }

  // PREPUSH-HYGIENE-ALWAYS-1 — --affected never selects 0 gates. Drives the REAL
  // affectedPlan() over synthetic gate lists: RED = an empty or undeterminable touched
  // set must still pick the hygiene set AND say so loudly; GREEN = a normal diff is quiet.
  console.log('\nPREPUSH-HYGIENE-ALWAYS-1 —--affected falls back to the hygiene set, loudly, never to zero gates:');
  const hygGates = AFFECTED_HYGIENE_CMDS.map((c) => ['hygiene ' + c, c]);
  const emptyPlan = affectedPlan(hygGates, []);
  check('empty touched set: all hygiene gates picked, loud notice', emptyPlan.picked.length === hygGates.length && emptyPlan.loud === true, emptyPlan.note);
  const fullGates = [...hygGates, ['some other gate', 'node scripts/other.mjs']];
  const nullFull = affectedPlan(fullGates, null);
  check('undeterminable touched set: fails closed to the FULL list (hygiene included), loud notice', nullFull.picked.length === fullGates.length && nullFull.loud === true, nullFull.note);
  const quietPlan = affectedPlan(hygGates, ['README.md']);
  check('a determinable diff keeps the hygiene gates and stays quiet', quietPlan.picked.length === hygGates.length && quietPlan.loud === false, quietPlan.note);
  check('a hygiene command missing from the gate list is reported, not skipped silently', missingHygiene(hygGates.slice(1)).length === 1, missingHygiene(hygGates.slice(1)).join(', '));

  // DERIVED-SET-SELFTEST-PR-SCOPE-1: the live regen gate's context switch. Drives the
  // REAL derivedRegenLiveChangedRef()/derivedRegenLiveChangedSuffix() the gate list uses.
  console.log('\nDERIVED-SET-SELFTEST-1 context — pull_request scoped, merge_group/main full, pre-push unchanged:');
  const LIVE = 'node scripts/check-derived-regen-live.mjs --check';
  const liveCmd = (argRef, e) => LIVE + derivedRegenLiveChangedSuffix(derivedRegenLiveChangedRef(argRef, e), e);
  for (const [name, argRef, e, want] of [
    ['pull_request, base main: scoped to origin/main', null, { GITHUB_EVENT_NAME: 'pull_request', GITHUB_BASE_REF: 'main' }, `${LIVE} --changed origin/main`],
    ['pull_request, base unset: scoped to origin/main', null, { GITHUB_EVENT_NAME: 'pull_request' }, `${LIVE} --changed origin/main`],
    ['pull_request, other base branch: scoped to that base', null, { GITHUB_EVENT_NAME: 'pull_request', GITHUB_BASE_REF: 'release/v2' }, `${LIVE} --changed origin/release/v2`],
    ['pull_request, unsafe base ref: fails closed to FULL', null, { GITHUB_EVENT_NAME: 'pull_request', GITHUB_BASE_REF: 'main;rm -rf x' }, LIVE],
    ['pull_request, option-shaped base ref: fails closed to FULL', null, { GITHUB_EVENT_NAME: 'pull_request', GITHUB_BASE_REF: '--output=x' }, LIVE],
    ['pull_request + DERIVED_REGEN_LIVE_FULL=1: FULL', null, { GITHUB_EVENT_NAME: 'pull_request', GITHUB_BASE_REF: 'main', DERIVED_REGEN_LIVE_FULL: '1' }, LIVE],
    ['merge_group: FULL (DERIVED-SELFTEST-SPEED-1 scoping removed)', null, { GITHUB_EVENT_NAME: 'merge_group' }, LIVE],
    ['push to main: FULL', null, { GITHUB_EVENT_NAME: 'push' }, LIVE],
    ['workflow_run on main: FULL', null, { GITHUB_EVENT_NAME: 'workflow_run' }, LIVE],
    ['workflow_dispatch: FULL', null, { GITHUB_EVENT_NAME: 'workflow_dispatch' }, LIVE],
    ['local pre-push (--changed origin/main, no event): unchanged', 'origin/main', {}, `${LIVE} --changed origin/main`],
    ['local pre-push + DERIVED_REGEN_LIVE_FULL=1: FULL', 'origin/main', { DERIVED_REGEN_LIVE_FULL: '1' }, LIVE],
    ['bare local run (no --changed, no event): FULL', null, {}, LIVE],
  ]) {
    const got = liveCmd(argRef, e);
    check(name, got === want, got);
  }

  // END-TO-END RENDERER PROOF. Drives the REAL reporting path — the same
  // gateUnavailable() and printUnavailableBlock() the live advisories call — over a
  // REAL failed subprocess, so what a session would actually see is printed here
  // verbatim rather than described.
  console.log('\nRENDERER — a live could-not-run advisory, rendered through the production path:');
  const rendered = runAdvisoryChecker('node scripts/__advisory_crash_distinct_1_absent__.mjs');
  gateStart('synthetic advisory checker (self-test)');
  gateUnavailable('synthetic advisory checker (self-test)', rendered.reason, '');
  printUnavailableBlock();
  console.log(`\n  the final summary line then reads:\n  ✅ preflight PASSED — all hard CI gates green. Safe to push.${unavailableClause(unavailableAdvisories.length)}`);
  check('the unavailable advisory reached the summary roll-up', unavailableAdvisories.length === 1,
    `${unavailableAdvisories.length} recorded`);
  unavailableAdvisories.length = 0; // self-test only — never leaks into a real run

  // PREFLIGHT-VERDICT-FILE-1: drive the REAL verdict writer (extracted between its markers)
  // in a child process: pass -> exit 0, fail -> exit 1, SIGTERM kill -> nothing written.
  console.log('\nPREFLIGHT-VERDICT-FILE-1 — verdict file written at exit, never on a kill:');
  {
    const vRoot = mkdtempSync(join(tmpdir(), 'pf-verdict-'));
    try {
      const src = readFileSync(fileURLToPath(import.meta.url), 'utf8');
      // markers are built by concatenation so this line never matches itself
      const vBegin = src.indexOf('// VERDICT' + '-BEGIN\n');
      const block = src.slice(vBegin, src.indexOf('// VERDICT' + '-END\n', vBegin));
      const gitEnvUrl = new URL('./_git-env-lib.mjs', import.meta.url).href;
      const repoDir = join(vRoot, 'repo');
      mkdirSync(repoDir);
      const g = (a) => spawnSync('git', ['-c', 'user.name=t', '-c', 'user.email=t@t', ...a], { cwd: repoDir, env: gitEnv() });
      g(['init', '-q']);
      g(['commit', '-q', '--allow-empty', '-m', 'x']);
      const wantHead = g(['rev-parse', 'HEAD']).stdout.toString().trim();
      const childFile = join(vRoot, 'child.mjs');
      writeFileSync(childFile, [
        `import { execSync } from 'node:child_process';`,
        `import { mkdirSync, writeFileSync, renameSync, unlinkSync } from 'node:fs';`,
        `import { join } from 'node:path';`,
        `import { gitEnv } from '${gitEnvUrl}';`,
        block,
        `installVerdictWriter(${JSON.stringify(repoDir)}, { started: 'S', mode: 'affected', leg: 'all', shard: process.env.VT_SHARD || null, tierLeg: process.env.VT_TIER || undefined, expectRed: process.argv[3] ? [process.argv[3]] : [], runListSize: 9, fullListSha: 'abc123', derivedScope: process.env.VT_SCOPE || undefined, mainContext: process.env.VT_MAIN === '1', derivedRoot: process.env.VT_DROOT === '1', keepGoing: process.env.VT_KG === '1', baseRef: process.env.VT_BASE || undefined, results: () => [{ state: 'PASS' }, { state: 'PASS' }, { state: 'FAIL' }, { state: 'ADVISORY' }, { state: 'UNAVAILABLE' }, { state: 'DID-NOT-RUN' }, { state: 'EXPECTED-RED' }] });`,
        `if (process.env.VT_DIRTY_AT_EXIT) process.prependListener('exit', () => writeFileSync(${JSON.stringify(join(repoDir, 'late.txt'))}, 'x'));`,
        `const m = process.argv[2];`,
        `if (m === 'kill') process.kill(process.pid, 'SIGTERM'); else process.exitCode = m === 'fail' ? 1 : 0;`,
        `setTimeout(() => {}, 5000);`,
        `if (m !== 'kill') process.exit(process.exitCode);`,
        ''].join('\n'));
      const vf = join(repoDir, '.tmp', 'preflight-verdict.json');
      const readV = () => (existsSync(vf) ? JSON.parse(readFileSync(vf, 'utf8')) : null);
      spawnSync(process.execPath, [childFile, 'pass']);
      let v = readV();
      check('a passing run writes exit 0 with the head, mode, leg and gate counts',
        !!v && v.exit === 0 && v.head === wantHead && v.mode === 'affected' && v.leg === 'all' && v.gates_passed === 2 && v.gates_failed === 1 && !!v.ended && v.started === 'S',
        JSON.stringify(v));
      check('a clean tree at start records tree_clean true and expect_red false',
        !!v && v.tree_clean === true && v.expect_red === false && Array.isArray(v.expect_red_ids) && v.expect_red_ids.length === 0, JSON.stringify(v));
      check('an unsharded all-legs run records shard null, tier_leg all and head_start equal to head',
        !!v && v.shard === null && v.tier_leg === 'all' && v.head_start === wantHead && v.head_start === v.head, JSON.stringify(v));
      rmSync(vf, { force: true });
      spawnSync(process.execPath, [childFile, 'pass'], { env: { ...process.env, VT_SHARD: '1/4' } });
      v = readV();
      check('a sharded run records the shard spec', !!v && v.shard === '1/4', JSON.stringify(v));
      rmSync(vf, { force: true });
      spawnSync(process.execPath, [childFile, 'pass'], { env: { ...process.env, VT_TIER: 'skip' } });
      v = readV();
      check('a tier-leg skip run records tier_leg skip', !!v && v.tier_leg === 'skip', JSON.stringify(v));
      rmSync(vf, { force: true });
      spawnSync(process.execPath, [childFile, 'pass', 'GATE-X']);
      v = readV();
      check('an --expect-red run records expect_red true with the waived id', !!v && v.expect_red === true && v.expect_red_ids[0] === 'GATE-X', JSON.stringify(v));
      rmSync(vf, { force: true });
      writeFileSync(join(repoDir, 'dirty.txt'), 'x');
      spawnSync(process.execPath, [childFile, 'pass']);
      v = readV();
      check('a dirty tree at start records tree_clean false', !!v && v.tree_clean === false, JSON.stringify(v));
      rmSync(join(repoDir, 'dirty.txt'), { force: true });
      rmSync(vf, { force: true });
      spawnSync(process.execPath, [childFile, 'fail']);
      v = readV();
      check('a failing run writes exit 1', !!v && v.exit === 1, JSON.stringify(v));
      rmSync(vf, { force: true });
      spawnSync(process.execPath, [childFile, 'kill']);
      check('a SIGTERM kill before exit writes nothing', readV() === null, existsSync(vf) ? 'file exists' : 'no file');

      // D1: --quick never installs the writer.
      const installLine = src.slice(src.indexOf('// VERDICT' + '-END\n')).split('\n').find((l) => l.startsWith('if (!PUSH_SAFETY'));
      check('D1: the verdict writer is not installed under --quick', !!installLine && /!QUICK/.test(installLine), String(installLine));
      // D2: denominator, list identity and all six states.
      spawnSync(process.execPath, [childFile, 'pass']);
      v = readV();
      check('D2: records gates_total, full_list_sha and counts for all six states',
        !!v && v.gates_total === 9 && v.full_list_sha === 'abc123' && v.gates_passed === 2 && v.gates_failed === 1 && v.gates_expected_red === 1 && v.gates_did_not_run === 1 && v.gates_advisory === 1 && v.gates_unavailable === 1, JSON.stringify(v));
      // D3: a stale pass is removed at install; a killed run leaves no file.
      mkdirSync(join(repoDir, '.tmp'), { recursive: true });
      writeFileSync(vf, JSON.stringify({ exit: 0, stale: true }));
      spawnSync(process.execPath, [childFile, 'kill']);
      check('D3: a killed run removes the stale verdict and leaves none', readV() === null, existsSync(vf) ? 'stale file survived' : 'no file');
      // D4: run id present, no temp leftovers.
      spawnSync(process.execPath, [childFile, 'pass']);
      v = readV();
      check('D4: records a run_id and leaves no temp file beside the verdict', !!v && typeof v.run_id === 'string' && v.run_id.length > 3 && readdirSync(join(repoDir, '.tmp')).every((f) => f === 'preflight-verdict.json'), JSON.stringify(v) + ' ' + readdirSync(join(repoDir, '.tmp')).join(','));
      // D5: tree dirtied after start is caught at exit.
      rmSync(vf, { force: true });
      spawnSync(process.execPath, [childFile, 'pass'], { env: { ...process.env, VT_DIRTY_AT_EXIT: '1' } });
      v = readV();
      check('D5: a tree dirtied during the run records tree_clean_start true, tree_clean_exit false, tree_clean false',
        !!v && v.tree_clean_start === true && v.tree_clean_exit === false && v.tree_clean === false, JSON.stringify(v));
      rmSync(join(repoDir, 'late.txt'), { force: true });
      // D6a: derived-selftest scope recorded.
      spawnSync(process.execPath, [childFile, 'pass'], { env: { ...process.env, VT_SCOPE: 'origin/main' } });
      v = readV();
      check('D6a: records the derived-selftest scope', !!v && v.derived_selftest_scope === 'origin/main', JSON.stringify(v));
      // D6b/c: main context, derived root presence and keep-going.
      spawnSync(process.execPath, [childFile, 'pass']);
      v = readV();
      check('D6b/c: defaults record main_context false, derived_root false, keep_going false',
        !!v && v.main_context === false && v.derived_root === false && v.keep_going === false, JSON.stringify(v));
      spawnSync(process.execPath, [childFile, 'pass'], { env: { ...process.env, VT_MAIN: '1', VT_DROOT: '1', VT_KG: '1' } });
      v = readV();
      check('D6b/c: records main_context, derived_root and keep_going when set',
        !!v && v.main_context === true && v.derived_root === true && v.keep_going === true, JSON.stringify(v));
      // D7: only the exact scratch paths are ignored; lookalikes are dirt.
      for (const [rel, want, what] of [['foo.tmp', false, 'a lookalike foo.tmp'], ['sub/preflight-verdict.json', false, 'a nested sub/preflight-verdict.json'], ['.tmp-x/preflight-verdict.json', false, 'a .tmp-x/ lookalike dir']]) {
        mkdirSync(dirname(join(repoDir, rel)), { recursive: true });
        writeFileSync(join(repoDir, rel), 'x');
        spawnSync(process.execPath, [childFile, 'pass']);
        v = readV();
        check(`D7: ${what} records tree_clean false`, !!v && v.tree_clean === (want), JSON.stringify(v));
        rmSync(join(repoDir, rel.split('/')[0]), { recursive: true, force: true });
      }
      spawnSync(process.execPath, [childFile, 'pass']);
      spawnSync(process.execPath, [childFile, 'pass']);
      v = readV();
      check('D7 control: the untracked .tmp/ scratch dir and its verdict file stay ignored (tree_clean true)', !!v && v.tree_clean === true, JSON.stringify(v));
      // W5: base ref and sha; W12: schema.
      spawnSync(process.execPath, [childFile, 'pass'], { env: { ...process.env, VT_BASE: 'HEAD' } });
      v = readV();
      check('W5: records base_ref and its resolved base_sha', !!v && v.base_ref === 'HEAD' && v.base_sha === wantHead, JSON.stringify(v));
      spawnSync(process.execPath, [childFile, 'pass'], { env: { ...process.env, VT_BASE: 'no-such-ref' } });
      v = readV();
      check('W5: an unresolvable base ref records base_sha null', !!v && v.base_ref === 'no-such-ref' && v.base_sha === null, JSON.stringify(v));
      spawnSync(process.execPath, [childFile, 'pass']);
      v = readV();
      check('W5: no base ref records base_ref null and base_sha null', !!v && v.base_ref === null && v.base_sha === null, JSON.stringify(v));
      check('W12: records schema 1', !!v && v.schema === 1, JSON.stringify(v));
      // W10: drive the REAL script into a pre-install refusal (--repo= at a non-git dir) holding a stale verdict.
      const w10Dir = join(vRoot, 'notgit');
      mkdirSync(join(w10Dir, '.tmp'), { recursive: true });
      const w10File = join(w10Dir, '.tmp', 'preflight-verdict.json');
      writeFileSync(w10File, JSON.stringify({ exit: 0, stale: true }));
      const w10 = spawnSync(process.execPath, [fileURLToPath(import.meta.url), `--repo=${w10Dir}`], { env: { ...process.env, PREFLIGHT_BUDGET_OVERRIDE: '1' } });
      check('W10: a refused run (non-git --repo=) removes a stale verdict it did not write',
        w10.status === 1 && !existsSync(w10File), `status=${w10.status} stale=${existsSync(w10File)}`);
      // PREFLIGHT-VERDICT-PUSH-SAFETY-KEEP-1: the same refusal under --push-safety / --self-test keeps the file.
      for (const flag of ['--push-safety', '--self-test']) {
        writeFileSync(w10File, JSON.stringify({ exit: 0, kept: true }));
        spawnSync(process.execPath, [fileURLToPath(import.meta.url), `--repo=${w10Dir}`, flag], { env: { ...process.env, PREFLIGHT_BUDGET_OVERRIDE: '1' } });
        check(`W10b: a ${flag} run keeps a full verdict it did not write`, existsSync(w10File), `kept=${existsSync(w10File)}`);
      }
      writeFileSync(w10File, JSON.stringify({ exit: 0, stale: true }));
      spawnSync(process.execPath, [fileURLToPath(import.meta.url), `--repo=${w10Dir}`, '--quick'], { env: { ...process.env, PREFLIGHT_BUDGET_OVERRIDE: '1' } });
      check('W10b: a refused --quick (partial) run still removes the verdict', !existsSync(w10File), `kept=${existsSync(w10File)}`);
    } finally {
      rmSync(vRoot, { recursive: true, force: true });
    }
  }

  console.log('');
  if (failures.length) {
    console.error(`❌ preflight --self-test FAILED: ${failures.length} control(s) red:`);
    for (const f of failures) console.error(`   ✗ ${f}`);
    return 1;
  }
  console.log('✅ preflight --self-test PASSED — could-not-run, ran-and-warned and the result accounting are all');
  console.log('   distinguishable, the L2 hard leg blocks rather than silently skipping when its checker cannot run,');
  console.log('   and the touched kernel set is computed against the PR base, not a stale post-rebase @{u}.');
  return 0;
}

// PREFLIGHT-QUICK-1: `--quick --self-test` is the QUICK suite's own control and
// runs further down (after GATES/QUICK_GATES exist); the generic --self-test
// above stays the reporting machinery's control and keeps exiting here.
if (!QUICK && !PUSH_SAFETY && process.argv.includes('--self-test')) process.exit(runSelfTest());

// PREPUSH-MERGE-HANG-1 (2026-10-16): the committed-vs-base leg of EVERY
// touched-set computation below diffs against the PR base — `git merge-base
// origin/main HEAD` — with `@{u}` only as the fallback where origin/main does
// not resolve. HOOK-TOUCHED-SET-REBASE-1 fixed this for the kernel set only;
// the helm / FV-floor / derived-regen-live / vendor-land / L2 sets still used
// merge-base(@{u}, HEAD). After `git merge origin/main` (or a rebase) on an
// already-pushed branch, @{u} is the PRE-merge tip, so that diff swept in
// every file main landed since the last push. Measured on RESPA-732-D2
// (fb11ef0b, 2026-10-16): @{u}-base diff = 772 files vs 16 branch-own files;
// main's scripts/gen-hub-scenes.mjs tripped derivedRegenLiveScopeTouched(),
// which ran the full live derived-set regen (check-derived-regen-live.mjs
// --check) inside the hook — the pre-push ran >60 min twice with no output.
// Throws when neither base resolves; callers keep their own fail-open/closed.
function touchedSetBase(repoPath = REPO) {
  try {
    return execSync('git merge-base origin/main HEAD', { cwd: repoPath, env, stdio: ['ignore', 'pipe', 'ignore'] }).toString().trim();
  } catch {
    const upstream = execSync('git rev-parse --abbrev-ref --symbolic-full-name @{u}', { cwd: repoPath, env, stdio: ['ignore', 'pipe', 'ignore'] }).toString().trim();
    return execSync(`git merge-base ${upstream} HEAD`, { cwd: repoPath, env, stdio: ['ignore', 'pipe', 'ignore'] }).toString().trim();
  }
}

// HELMGATE-DECOUPLE-1 (2026-07-31): the 4 helm drift/freshness gates below
// assert helm.html against helm/version.json + helm/guide-freshness.json —
// state that goes stale on a schedule set by a SEPARATE repo's release job,
// not by anything in a given site push. Blocking every unrelated site push
// on that staleness caused --no-verify once already (board/done/AVAX-PERM-1.md)
// and blocked PR #766. Scope them to pushes that actually touch helm-relevant
// paths — the release job's own push to helm/version.json IS such a push, so
// the gate still fires exactly where drift can originate; a PR touching only
// tools/guides/kernels never trips it. Undeterminable (e.g. no git history to
// diff) fails OPEN (gates still run) — this narrows blast radius, it never
// weakens what the gate itself checks.
function helmPathsTouched() {
  const isHelmPath = (f) => f === 'helm.html' || f.startsWith('helm/') ||
    f === 'scripts/check-helm-version-drift.mjs' || f === 'scripts/gen-helm-guide-freshness.mjs';
  try {
    const touched = new Set();
    execSync('git diff --name-only HEAD', { cwd: REPO, env, stdio: ['ignore', 'pipe', 'ignore'] })
      .toString().split('\n').forEach(f => f && touched.add(f));
    execSync('git diff --name-only --cached', { cwd: REPO, env, stdio: ['ignore', 'pipe', 'ignore'] })
      .toString().split('\n').forEach(f => f && touched.add(f));
    try {
      const base = touchedSetBase(); // PREPUSH-MERGE-HANG-1: PR base, not a stale @{u}
      execSync(`git diff --name-only ${base} HEAD`, { cwd: REPO, env, stdio: ['ignore', 'pipe', 'ignore'] })
        .toString().split('\n').forEach(f => f && touched.add(f));
    } catch { /* no upstream configured — local/staged diff above is what we have */ }
    return [...touched].some(isHelmPath);
  } catch {
    return true; // can't determine — fail open, run the gates
  }
}
const HELM_SCOPE_TOUCHED = helmPathsTouched();

// FV-FLOOR-DIGEST-GATE-1: which __proptests__/*.proptest.mjs floor files this push touches, for the
// --verify-authoring scoped check below. Same union-of-diffs shape as helmPathsTouched() above (working
// tree + staged + committed-vs-upstream, deduped via a Set) — reused, not reinvented. UNLIKE
// helmPathsTouched(), an undeterminable diff fails CLOSED (empty list, gate no-ops) rather than open: this
// check's entire design is "scoped to the diff, never the full estate" (a floor file legitimately goes
// stale later when its kernel moves — see check-fv-floor-coverage.mjs's header comment), so falling back to
// "examine everything" on an undeterminable diff would be exactly the widening that design forbids.
function touchedFloorFiles() {
  const isFloorFile = (f) => /^chaingraph\/kernels\/__proptests__\/[^/]+\.proptest\.mjs$/.test(f);
  try {
    const touched = new Set();
    execSync('git diff --name-only --diff-filter=ACM HEAD', { cwd: REPO, env, stdio: ['ignore', 'pipe', 'ignore'] })
      .toString().split('\n').forEach(f => f && touched.add(f));
    execSync('git diff --name-only --diff-filter=ACM --cached', { cwd: REPO, env, stdio: ['ignore', 'pipe', 'ignore'] })
      .toString().split('\n').forEach(f => f && touched.add(f));
    try {
      const base = touchedSetBase(); // PREPUSH-MERGE-HANG-1: PR base, not a stale @{u}
      execSync(`git diff --name-only --diff-filter=ACM ${base} HEAD`, { cwd: REPO, env, stdio: ['ignore', 'pipe', 'ignore'] })
        .toString().split('\n').forEach(f => f && touched.add(f));
    } catch { /* no upstream configured — working tree/staged diff above is what we have */ }
    return [...touched].filter(isFloorFile);
  } catch {
    return []; // undeterminable — fail CLOSED (empty, not a full-estate fallback); see comment above
  }
}
const TOUCHED_FLOOR_FILES = touchedFloorFiles();

// JSDOC-CHECKJS-PREFLIGHT-1: which chaingraph/kernels/**/*.mjs files this push
// touches, for the JSDoc CheckJS gate below. Same selection rule as
// .github/workflows/jsdoc-checkjs.yml's "List new/touched kernel files" step
// (diff-filter ACM against a base), and the same union-of-diffs shape as
// touchedFloorFiles() above (working tree + staged + committed-vs-base,
// deduped via a Set) — reused, not reinvented. Undeterminable fails CLOSED
// (empty list, gate no-ops), same reasoning as touchedFloorFiles(): a diff
// this can't compute is not license to sweep the whole kernel estate.
//
// THE BASE (HOOK-TOUCHED-SET-REBASE-1, 2026-09-12): the committed-vs-base leg
// diffs against the PR BASE — `git merge-base origin/main HEAD` — NEVER the
// upstream tip. `@{u}` (= origin/<branch>) still points at the PRE-rebase tip
// after a local `git rebase origin/main`, so merge-base(@{u}, HEAD) is the
// branch's OLD base and the diff sweeps in every kernel that landed on main
// since the last push. Measured on PR #1862: the touched set came out as
// art-220 + art-234 (the branch's own) PLUS art-02, art-08, art-437, mms-03
// (main's), and the Mutation tier floor gate ran 6,295 s over kernels the
// pusher never modified, then FAILED on one of main's — the exact shape that
// manufactures `--no-verify` (one was in fact used for #1862). The merge-base
// with origin/main IS the integration point: only the branch's own commits sit
// between it and HEAD, wherever main has moved. `@{u}` is the fallback ONLY
// where origin/main does not resolve (standalone/fork clone with no main
// remote ref), and when that fallback fires the consuming gate lines say so
// via TOUCHED_SET_BASE_NOTE / TOUCHED_SET_BASE_TAG below (declared above
// runSelfTest — see the comment there for why it is not declared here). The
// optional repoPath argument exists so the --self-test control can drive THIS
// function against a fixture repository instead of a paraphrase of it (SO #34).
function touchedKernelFilesForJsdoc(repoPath = REPO) {
  const isKernelMjs = (f) => f.startsWith('chaingraph/kernels/') && f.endsWith('.mjs');
  try {
    const touched = new Set();
    execSync('git diff --name-only --diff-filter=ACM HEAD', { cwd: repoPath, env, stdio: ['ignore', 'pipe', 'ignore'] })
      .toString().split('\n').forEach(f => f && touched.add(f));
    execSync('git diff --name-only --diff-filter=ACM --cached', { cwd: repoPath, env, stdio: ['ignore', 'pipe', 'ignore'] })
      .toString().split('\n').forEach(f => f && touched.add(f));
    try {
      // PR base first (HOOK-TOUCHED-SET-REBASE-1); @{u} ONLY if origin/main is
      // absent — and then the note is set so the gate lines can say so.
      let base = '';
      try {
        base = execSync('git merge-base origin/main HEAD', { cwd: repoPath, env, stdio: ['ignore', 'pipe', 'ignore'] }).toString().trim();
        TOUCHED_SET_BASE_NOTE = '';
      } catch {
        const upstream = execSync('git rev-parse --abbrev-ref --symbolic-full-name @{u}', { cwd: repoPath, env, stdio: ['ignore', 'pipe', 'ignore'] }).toString().trim();
        base = execSync(`git merge-base ${upstream} HEAD`, { cwd: repoPath, env, stdio: ['ignore', 'pipe', 'ignore'] }).toString().trim();
        TOUCHED_SET_BASE_NOTE = `base @{u} (${upstream}) — origin/main absent`;
      }
      execSync(`git diff --name-only --diff-filter=ACM ${base} HEAD`, { cwd: repoPath, env, stdio: ['ignore', 'pipe', 'ignore'] })
        .toString().split('\n').forEach(f => f && touched.add(f));
    } catch { /* no base resolvable — working tree/staged diff above is what we have */ }
    return [...touched].filter(isKernelMjs);
  } catch {
    return []; // undeterminable — fail CLOSED (empty, not a full-estate fallback)
  }
}
const TOUCHED_KERNEL_FILES_JSDOC = touchedKernelFilesForJsdoc();
// HOOK-TOUCHED-SET-REBASE-1: appended to every gate line that consumes the
// touched set when the @{u} fallback fired — the gate line must state which
// base its set was computed against, never silently. Empty string in the
// normal origin/main case, so gate labels stay byte-identical to the pre-row
// labels everywhere origin/main resolves (CI, every normal clone).
const TOUCHED_SET_BASE_TAG = TOUCHED_SET_BASE_NOTE ? `; ${TOUCHED_SET_BASE_NOTE}` : '';

// KERNEL-PREFLIGHT-1: kernel ids touched by this push, derived from the SAME
// TOUCHED_KERNEL_FILES_JSDOC set above (reused, not recomputed — one git-diff pass,
// not two) — one kernel-preflight.mjs run per id, so push-time gets the SAME
// per-kernel check a K session already ran while authoring (no drift between
// author-time and push-time, per the row's own wiring requirement).
function touchedKernelIdsFromJsdocSet(files) {
  const KERNEL_RE = /^chaingraph\/kernels\/([^/]+)\.kernel\.mjs$/;
  const PROPTEST_RE = /^chaingraph\/kernels\/__proptests__\/([^/]+)\.proptest\.mjs$/;
  const ids = new Set();
  for (const f of files) {
    const k = f.match(KERNEL_RE);
    if (k) ids.add(k[1]);
    const p = f.match(PROPTEST_RE);
    if (p) ids.add(p[1]);
  }
  return [...ids].sort();
}
const TOUCHED_KERNEL_IDS = touchedKernelIdsFromJsdocSet(TOUCHED_KERNEL_FILES_JSDOC);

// SITEMAP-MAIN-REGEN-1 (SO #28 / SO #35): freshness gates for SHARED DERIVED
// ARTIFACTS are ADVISORY in a PR context and BLOCKING in a main context.
//
// WHY THE SPLIT: SO #35 makes those artifacts single-writer — a shard row is now
// FORBIDDEN to regenerate them, because every shard rewriting the same files
// pushed its still-open siblings into conflict, which destroyed their merge ref
// and SILENTLY REMOVED THEIR CI (SO #34c; PR #1199 lived its whole life ungated).
// A gate a branch is forbidden to satisfy must not block that branch. Ownership
// moves to main: derived-artifacts-regen.yml regenerates and commits any drift
// there, and these gates stay hard on main so drift can never survive.
//
// ⛔ NO CHECK IS DELETED, AND NONE IS SKIPPED. Every gate below still RUNS in
// both contexts and still prints its full failure output; only the exit-code
// handling differs. A session that forgot regen entirely still sees the warning.
//
// isMainContext() FAILS CLOSED — anything undeterminable blocks. The downgrade
// has to be affirmatively earned, never inherited from a failed lookup.
const { advisoryGates, isMainContext, COVERED, DERIVED_ROOT_GATES } = await import('./derived-artifacts.mjs');

// DERIVED-SET-SELFTEST-1: which files this push touches, for the live regen
// self-test's scoping below. It ACTUALLY EXECUTES every declared regen command
// in a scratch worktree (2-3 minutes over the full COVERED list) — too slow to
// run on every push, so it is scoped to pushes that could plausibly move the
// answer: an edit to derived-artifacts.mjs itself, or to any generator/gate
// script a COVERED entry names. `primaryScriptPath` is the SAME lexical
// extractor check-derived-declare-parity.mjs's static analysis already uses
// (reused, not reimplemented) — it returns the first non-interpreter token of
// a regen/gate command, e.g. 'scripts/gen-x.mjs' out of 'node scripts/gen-x.mjs
// --write'. Same union-of-diffs shape as helmPathsTouched() above (working
// tree + staged + committed-vs-upstream, deduped via a Set); undeterminable
// fails OPEN (gate runs) — the live scan is read/write-scoped to a throwaway
// worktree, never the shared tree, so running it unnecessarily costs time, not
// correctness, which is the same tradeoff helmPathsTouched() already makes.
//
// DERIVED-SELFTEST-SCOPE-CLOSURE-1: primary regen/gate scripts alone
// under-trigger the same way they under-selected. Measured 2026-11-22: a
// rename inside scripts/counts.mjs — imported by gen-evidence-register.mjs /
// gen-guides-index.mjs / gen-debt-ledger.mjs and others, and the SECOND
// script of a chained (`&&`) regen command is equally invisible — matched no
// primary script, so this trigger skipped the live gate entirely while
// verify-counts --check exited 1. The relevant set is therefore widened with
// the SAME per-entry key set the gate's own --changed selection uses (one
// implementation, exported from check-derived-regen-live.mjs — the chained
// sub-command scripts plus the transitive static import closure of every
// regen/gate script; the lexical extractor discipline is
// check-derived-declare-parity.mjs's, not a second parser). A closure build
// failure fails OPEN (gate runs), the same direction as the catch below.
const { primaryScriptPath } = await import('./check-derived-declare-parity.mjs');
const { coveredDiffKeyUnion } = await import('./check-derived-regen-live.mjs');
function derivedRegenLiveScopeTouched() {
  // DERIVED-SET-SELFTEST-TRIGGER-1: this gate's own script and its test were
  // absent from this set — site PR #2104 changed check-derived-regen-live.mjs
  // (+246/−16) and preflight answered "no derived-artifacts/generator path
  // touched, skipped": changing the gate did not exercise the gate. The gate's
  // script, its test, and this wiring file itself now trigger it.
  const relevant = new Set([
    'scripts/derived-artifacts.mjs',
    'scripts/check-derived-regen-live.mjs', // DERIVED-SET-SELFTEST-TRIGGER-1: the gate's own script
    'scripts/check-derived-regen-live.test.mjs', // DERIVED-SET-SELFTEST-TRIGGER-1: the gate's test
    'scripts/preflight.mjs', // DERIVED-SET-SELFTEST-TRIGGER-1: the gate's wiring file
  ]);
  for (const c of COVERED) {
    const rp = primaryScriptPath(c.regen);
    if (rp) relevant.add(rp);
    if (c.gate) { const gp = primaryScriptPath(c.gate); if (gp) relevant.add(gp); }
  }
  // DERIVED-SELFTEST-SCOPE-CLOSURE-1: widen with chained-command scripts and
  // the transitive static import closure (see the block comment above).
  const closureUnion = coveredDiffKeyUnion({ covered: COVERED, repoPath: REPO });
  if (!closureUnion.ok) return true; // closure build failed — fail OPEN, run the gate
  for (const k of closureUnion.keys) relevant.add(k);
  try {
    const touched = new Set();
    execSync('git diff --name-only HEAD', { cwd: REPO, env, stdio: ['ignore', 'pipe', 'ignore'] })
      .toString().split('\n').forEach(f => f && touched.add(f));
    execSync('git diff --name-only --cached', { cwd: REPO, env, stdio: ['ignore', 'pipe', 'ignore'] })
      .toString().split('\n').forEach(f => f && touched.add(f));
    try {
      const base = touchedSetBase(); // PREPUSH-MERGE-HANG-1: PR base, not a stale @{u}
      execSync(`git diff --name-only ${base} HEAD`, { cwd: REPO, env, stdio: ['ignore', 'pipe', 'ignore'] })
        .toString().split('\n').forEach(f => f && touched.add(f));
    } catch { /* no upstream configured — working tree/staged diff above is what we have */ }
    return [...touched].some((f) => relevant.has(f));
  } catch {
    return true; // undeterminable — fail open, run the gate
  }
}
const DERIVED_REGEN_LIVE_SCOPE_TOUCHED = derivedRegenLiveScopeTouched();
const MAIN_CONTEXT = isMainContext();
// S18-FIXTURE-PR-DERIVED-ROOT-1: enable the S18_DERIVED_ROOT injection (declared early, above) now
// that MAIN_CONTEXT exists — PR contexts only; main and merge_group keep reading committed artifacts.
s18PrContextEnabled = !MAIN_CONTEXT && !MERGE_GROUP_DERIVED_ROOT;
const ADVISORY_ON_PR = advisoryGates();

// MERGEGROUP-HARD-GATES-1: per-gate HARD classification. An advisory gate is
// blocking iff it is a main context (unchanged), OR we are on merge_group with
// the ephemeral derived tree mounted AND this exact command is one of the
// DERIVED_ROOT_GATES that overlay-reads that tree. Every other advisory gate
// keeps its PR-advisory downgrade even on merge_group — its inputs are still
// the stale in-tree artifacts, so HARD there would be a false red.
function gateBlocks(cmd) {
  return MAIN_CONTEXT || (Boolean(MERGE_GROUP_DERIVED_ROOT) && DERIVED_ROOT_GATES.has(cmd));
}
// MERGEQUEUE-GATE-PARITY-1: a CI run in a MAIN context (push to main, schedule)
// runs the suite to COMPLETION, not fail-fast.
//
// WHY: preflight's default is fail-fast, so a red main reports exactly ONE gate
// and conceals every gate after it. Measured on the 2026-08-22/23 red main — the
// EUC register freshness gate was first-failure and masked the debt-ledger
// freshness gate entirely; clearing the first one in PR #1486 did not turn main
// green, it merely promoted the next red into view. "main is red" was never a
// count of one, and the log said it was, so a fix-forward was aimed at a
// one-item list that was not the real list.
//
// ⛔ NOT A WAIVER, and no gate's semantics move: every gate runs with the
// identical predicate either way, EXPECTED-RED requires an explicit
// --expect-red (never passed by CI, so nothing is waived), any unwaived red
// still exits 1, and the run-list accounting reconciliation FAILS CLOSED if a
// gate produced no result at all. Cost is identical on a green run — the same
// gates execute; it costs more only when main is ALREADY red, which is exactly
// when the complete inventory is worth paying for.
//
// ⚖ Scoped to CI: a local pre-push run is untouched and stays fail-fast (fast
// feedback while iterating). PR and merge_group runs are untouched too — a red
// there blocks the branch anyway and the author iterates, so first-red is the
// cheaper signal. This lives here rather than as a `--keep-going` argument in
// scripts-verify.yml on purpose: the merge App has no `workflows` permission, so
// a PR touching .github/workflows/** cannot be merged by the automerge label at
// all (measured 2026-08-23, run 32647684237: "refusing to allow a GitHub App to
// create or update workflow ... without `workflows` permission"). Keeping the
// decision beside the logic it governs also means the local and CI meanings of
// "run to completion" can never drift apart in two files.
if (!KEEP_GOING && MAIN_CONTEXT && process.env.GITHUB_ACTIONS === 'true') {
  KEEP_GOING = true;
  console.log('▶ CI main context — running the full suite to completion (a red main is never a count of one).');
}

// ── SCRIPTS-VERIFY-TIER-SHARD-1: mutation-tier LEG SCOPING (CI shard wiring) ──
// A scoping mechanism for exactly ONE gate — the `Mutation tier floor
// (MUTATION-TIERED-ROLLOUT-1)` entry below — so scripts-verify.yml can split
// that leg across matrix jobs instead of running it as one unshardable
// multi-hour block that can exceed the 360-min hosted-runner ceiling (measured
// on PR #1908: the tier leg ran 24,030 s = 400.5 min and was cancelled at
// exactly 360 m 21 s; RULINGS.md:227). Two env vars, read at startup:
//
//   PREFLIGHT_TIER_LEG  (default 'all', i.e. UNSET = the pre-row behaviour)
//     'all'  — the gate runs exactly as before. Every default path in this
//              file (pre-push hook, every other workflow, local runs) is
//              byte-identical: same label, same command over ALL of
//              TOUCHED_KERNEL_IDS, same exit semantics.
//     'skip' — the suite runs EVERY gate EXCEPT the tier leg, which is swapped
//              for its no-op `{ notRun: … }` shape (the exact machinery the
//              zero-touched-kernels case already uses) naming the shard job
//              that carries the leg instead. Used by the workflow's main
//              "Full preflight gate suite" job.
//     'only' — the RUN LIST below is scoped to the tier gate alone. Used by
//              the workflow's `scripts-verify-tier-shard` matrix job, so a
//              shard runs no other gate and the union of
//              {main job} ∪ {shard jobs} runs every gate exactly once —
//              byte-equivalent coverage to the single-job suite this row
//              replaced (see `git log -1 --format=%B` on SCRIPTS-VERIFY-
//              TIER-SHARD-1 for the union argument, RULINGS.md:227 ruling (a),
//              2026-09-16).
//   PREFLIGHT_TIER_SHARD=i/N  (only valid with 'only')
//     Deterministically slices TOUCHED_KERNEL_IDS round-robin
//     (idx % N === i) into the disjoint subset this invocation scores. The
//     set is the SAME touched-kernel computation every path already uses
//     (touchedKernelIdsFromJsdocSet, merge-base origin/main per
//     HOOK-TOUCHED-SET-REBASE-1), so across i=0..N-1 the shards cover exactly
//     the kernels the unsharded leg covered — no kernel twice, none lost.
//
// ⛔ TIER-SCOPING ONLY: no gate is added, removed, reordered or re-scoped in
// the default suite; no gate's blocking status moves; the tier gate's command
// and verdict semantics (run-mutation-tier.mjs's exit code) are untouched. An
// unknown scope value, or a shard spec that is malformed/out of range, is a
// hard error BEFORE any gate runs — scoping fails closed, never into
// "silently ran nothing".
const TIER_GATE_LABEL_PREFIX = 'Mutation tier floor (MUTATION-TIERED-ROLLOUT-1';
const TIER_LEG = process.env.PREFLIGHT_TIER_LEG || 'all'; // 'all' | 'skip' | 'only'
if (!['all', 'skip', 'only'].includes(TIER_LEG)) {
  console.error(`❌ PREFLIGHT_TIER_LEG="${process.env.PREFLIGHT_TIER_LEG}" is not one of all|skip|only — refusing to guess (SCRIPTS-VERIFY-TIER-SHARD-1 scoping fails closed).`);
  process.exit(2);
}
let TIER_SHARD = null; // { index, count } — set only for the 'only' scope
if (process.env.PREFLIGHT_TIER_SHARD) {
  if (TIER_LEG !== 'only') {
    console.error('❌ PREFLIGHT_TIER_SHARD is only valid with PREFLIGHT_TIER_LEG=only — refusing to guess.');
    process.exit(2);
  }
  const m = process.env.PREFLIGHT_TIER_SHARD.match(/^(\d+)\/(\d+)$/);
  if (!m || Number(m[2]) < 1 || Number(m[1]) >= Number(m[2])) {
    console.error(`❌ PREFLIGHT_TIER_SHARD="${process.env.PREFLIGHT_TIER_SHARD}" is not i/N with 0 <= i < N — refusing to guess.`);
    process.exit(2);
  }
  TIER_SHARD = { index: Number(m[1]), count: Number(m[2]) };
}
// The disjoint slice this invocation scores. Round-robin over the sorted id
// list: adjacent (same-module, similar-weight) ids land on different shards,
// which balances per-shard wall-clock better than contiguous blocks.
const TIER_KERNEL_SUBSET = TIER_SHARD
  ? TOUCHED_KERNEL_IDS.filter((_, i) => i % TIER_SHARD.count === TIER_SHARD.index)
  : TOUCHED_KERNEL_IDS;
const TIER_SHARD_TAG = TIER_SHARD ? ` [tier shard ${TIER_SHARD.index}/${TIER_SHARD.count}]` : '';
if (TIER_LEG !== 'all') {
  console.log(TIER_LEG === 'skip'
    ? `▶ tier-leg scoping (SCRIPTS-VERIFY-TIER-SHARD-1): PREFLIGHT_TIER_LEG=skip — the Mutation tier floor gate is carried by the scripts-verify-tier-shard matrix job; every OTHER gate runs here exactly once.`
    : `▶ tier-leg scoping (SCRIPTS-VERIFY-TIER-SHARD-1): PREFLIGHT_TIER_LEG=only PREFLIGHT_TIER_SHARD=${TIER_SHARD.index}/${TIER_SHARD.count} — running ONLY the Mutation tier floor gate, on ${TIER_KERNEL_SUBSET.length} of ${TOUCHED_KERNEL_IDS.length} touched kernel id(s); every other gate is carried by the main suite job.`);
}

// ── QUEUE-SELFTEST-OWN-JOB-1: DERIVED-SET-SELFTEST-1 LEG SCOPING (CI job wiring) ──
// RULINGS QUEUE-SELFTEST-OWN-JOB-1130 (Tim, 2026-11-30, "own job, 90-min cap"):
// in merge_group the live regen selftest runs the FULL scan (about 49 min, measured
// 2,945,705 ms on one shard 3/4 leg), which overran the 60-min preflight shard
// timeout and cancelled 4 of 8 queue runs. scripts-verify.yml now runs it in its
// own `scripts-verify-derived-selftest` job (timeout 90) on merge_group and
// workflow_dispatch only. Same shape as PREFLIGHT_TIER_LEG, for exactly ONE gate:
//
//   PREFLIGHT_DERIVED_SELFTEST_LEG  (default 'all', i.e. UNSET = unchanged)
//     'all'  — the entry is built exactly as before. pull_request (scoped),
//              push/workflow_run on main (full), the pre-push hook and every local
//              run are byte-identical.
//     'skip' — the entry keeps its label but becomes a notRun naming the job that
//              carries it, never a silent drop. Set by the shard legs on
//              merge_group/workflow_dispatch only.
//     'only' — the run list is that one entry (real or its own no-path-touched
//              notRun, decided by the SAME DERIVED_REGEN_LIVE_SCOPE_TOUCHED), with no
//              inline/post-loop work. Set by the new job.
// `--shard-plan N` under 'skip' asserts the union: shards (notRun copy) + the 'only'
// entry = the 'all' list, each gate executed exactly once.
// Unknown values, or combining 'only' with a shard / --affected / the tier 'only'
// scope, fail closed before any gate runs.
const DSELF_GATE_LABEL_PREFIX = 'Derived-set live regen selftest (DERIVED-SET-SELFTEST-1';
const DSELF_JOB = 'scripts-verify-derived-selftest';
const DSELF_LEG = process.env.PREFLIGHT_DERIVED_SELFTEST_LEG || 'all'; // 'all' | 'skip' | 'only'
if (!['all', 'skip', 'only'].includes(DSELF_LEG)) {
  console.error(`❌ PREFLIGHT_DERIVED_SELFTEST_LEG="${process.env.PREFLIGHT_DERIVED_SELFTEST_LEG}" is not one of all|skip|only — refusing to guess (QUEUE-SELFTEST-OWN-JOB-1 scoping fails closed).`);
  process.exit(2);
}
if (DSELF_LEG === 'only' && TIER_LEG === 'only') {
  console.error('❌ PREFLIGHT_DERIVED_SELFTEST_LEG=only cannot combine with PREFLIGHT_TIER_LEG=only — each scopes the run list to a different single gate.');
  process.exit(2);
}
if (DSELF_LEG !== 'all') {
  console.log(DSELF_LEG === 'skip'
    ? `▶ derived-selftest-leg scoping (QUEUE-SELFTEST-OWN-JOB-1): PREFLIGHT_DERIVED_SELFTEST_LEG=skip — the DERIVED-SET-SELFTEST-1 live regen selftest is carried by the ${DSELF_JOB} job; every OTHER gate runs here.`
    : `▶ derived-selftest-leg scoping (QUEUE-SELFTEST-OWN-JOB-1): PREFLIGHT_DERIVED_SELFTEST_LEG=only — running ONLY the DERIVED-SET-SELFTEST-1 live regen selftest; every other gate is carried by the preflight shard jobs.`);
}

// ── PROPTEST-FLOOR-SHARD-1: the "Property-testing floor" gate is REPLICATED ────
// One gate cannot be split across the CI-PREFLIGHT-SHARD-1 shards by the balancer
// (planShards owns whole gates), and this one gate measured 515 s of a ~10 min
// shard 1 — the Scripts Verify critical path. So when THIS preflight run is itself
// a shard (--shard i/N or PREFLIGHT_SHARD=i/N), the gate's command carries
// --shard i/N down to scripts/run-proptests.mjs, which executes only this shard's
// deterministic slice of the floor estate; the shard plan below then KEEPS the gate
// on every shard (planShards' replicated marker). The spec is parsed once here from
// the same argv/env source the shard block reads, through the same parseShardSpec,
// so the command suffix and SHARD can never disagree; an unsharded run (every local
// run and the pre-push hook) builds the byte-identical command it always did.
const PROPFLOOR_GATE_LABEL = 'Property-testing floor';
const PROPFLOOR_ARG_IDX = process.argv.indexOf('--shard');
const PROPFLOOR_SHARD_SPEC = PROPFLOOR_ARG_IDX !== -1
  ? (process.argv[PROPFLOOR_ARG_IDX + 1] || '')
  : (process.env.PREFLIGHT_SHARD || '');
const PROPFLOOR_SHARD = PROPFLOOR_SHARD_SPEC ? parseShardSpec(PROPFLOOR_SHARD_SPEC) : null;
if (PROPFLOOR_SHARD_SPEC && !PROPFLOOR_SHARD) {
  console.error(`❌ --shard / PREFLIGHT_SHARD="${PROPFLOOR_SHARD_SPEC}" is not i/N with 0 <= i < N — refusing to guess (PROPTEST-FLOOR-SHARD-1).`);
  process.exit(2);
}
const PROPFLOOR_SHARD_SUFFIX = PROPFLOOR_SHARD ? ` --shard ${PROPFLOOR_SHARD.index}/${PROPFLOOR_SHARD.count}` : '';

// [label, command] — exact CI hard gates, in CI order, + the hub-freshness gate.
const GATES = [
  // L2-HARDLEG-BLOCKING-1: preflight's OWN reporting controls, run as a gate so they
  // cannot rot unrun. `--self-test` exits before this array is even built, so there is
  // no recursion and no gate runs twice — it costs ~1s, spawns only synthetic
  // subprocesses, reads no estate file and writes nothing. It proves the classifier
  // (ADVISORY-CRASH-DISTINCT-1) still tells could-not-run from ran-and-warned, and that
  // the L2 hard leg blocks instead of silently skipping when its checker cannot run.
  ['Preflight reporting self-test (ADVISORY-CRASH-DISTINCT-1 + L2-HARDLEG-BLOCKING-1'
      + ' + HOOK-TOUCHED-SET-REBASE-1 touched-set base)',
    'node scripts/preflight.mjs --self-test'],
  // EXPECTRED-ENVPREFIX-GAP-1: the pre-push hook's own RED/GREEN/STILL-BLOCKS/
  // NO-PERSISTENCE controls (env route AND the file route this row added),
  // against a mocked preflight — never the real gate suite, never a real push.
  // Was authored (PREREQ-EXPECTRED-FLAG-1) but never wired into GATES, so it
  // could rot unrun exactly like the reporting self-test above warns against.
  // PREPUSH-HYGIENE-ALWAYS-1: the always-on hygiene set and the never-zero --affected
  // plan, RED (empty / undeterminable / dropped command) and GREEN, over in-memory gate lists.
  ['Affected-gates selection + hygiene fallback fixture proof (PREPUSH-HYGIENE-ALWAYS-1)',
    'node scripts/lib/affected-gates.test.mjs'],
  ['Pre-push expect-red fixture proof (env + file routes, EXPECTRED-ENVPREFIX-GAP-1)',
    'node .githooks/pre-push.test.mjs'],
  ['Pre-commit hygiene hook fixture proof (staged scoping, red blocks with gate and fix, green passes)',
    'node .githooks/pre-commit.test.mjs'],
  // MQ-EJECT-CANCELLED-RUN-1: the merge-queue eject hold's run picker and comment
  // helpers (automerge-label.yml dequeued path). Was authored with #2918 but never run.
  ['Merge-queue eject hold fixture proof (cancelled ejecting run, MQ-EJECT-CANCELLED-RUN-1)',
    'node --test scripts/mq-eject-hold.test.mjs'],
  // automerge-label.yml puts scripts/ci/gh-retry.sh in front of gh: transient
  // GitHub API errors retry with backoff, anything else returns at once.
  ['gh retry wrapper fixture proof (transient API errors retry, others pass through)',
    'node --test scripts/ci/gh-retry.test.mjs'],
  // The regen deadman retries a failed main regen only for a transient step,
  // never for a deterministic gate red.
  ['Regen deadman retry decision fixture proof (gate red skips the retry)',
    'node --test scripts/ci/regen-retry-decide.test.mjs'],
  // MQ-DERIVED-SELFTEST-VERDICT-SEED-1: merge_group reuses the PR run's green derived selftest
  // verdict only on an equal derived-inputs hash; every other shape runs the full selftest.
  ['Derived selftest verdict seed fixture proof (equal hash seeds; differs/red/missing/tampered run full)',
    'node scripts/ci/derived-selftest-seed.test.mjs'],
  // PREPUSH-NARROW-1: red/green controls for the hook's full-suite trigger
  // (which diff paths owe the FULL leg; docs-only scripts/ edits no longer do).
  ['Pre-push full-suite trigger controls (RED/GREEN path classes, PREPUSH-NARROW-1)',
    'node scripts/prepush-full-trigger.mjs --self-test'],
  // The push:main queue drain heartbeat (dispatch-heartbeat.yml): red when no
  // schedule or dispatch run of the drain workflows came within the hour.
  ['Queue drain heartbeat fixture proof (quiet over an hour is red)',
    'node --test scripts/ci/dispatch-heartbeat.test.mjs'],
  // PREPUSH-PRID-ENV-1: red/green controls for the hook's PR_ID_COLLISION_PR export
  // (open PR on the pushed branch only; every error path exports nothing).
  ['Pre-push PR-id env export controls (RED/GREEN, PREPUSH-PRID-ENV-1)',
    'node scripts/prepush-pr-id-env.mjs --self-test'],
  // BINARY-BYTE-GATE-1 runs FIRST, ahead of the JS syntax gate, on purpose.
  // The syntax gate is structurally BLIND to this class: DISE-SEG-T-2 shipped a
  // raw NUL inside a JS string delimiter in tools/582 and check_tools.js was
  // green both before and after the fix, because a NUL in a string literal is
  // valid JavaScript. Worse, that NUL makes the file read as BINARY to grep and
  // ripgrep, so every grep-based gate below silently stops matching it. A file
  // that has gone invisible to the instruments must be caught before anything
  // downstream reports a green it cannot actually see.
  ['Binary/control bytes (BINARY-BYTE-GATE-1)', 'node scripts/check-binary-bytes.mjs'],
  ['Binary-byte gate fixture proof', 'node scripts/check-binary-bytes.test.mjs'],
  ['JS syntax (tool HTML)',        'node scripts/check_tools.js'],
  ['Kernel JS syntax',             'node chaingraph/kernels/syntax-check.mjs'],
  // JSDOC-CHECKJS-PREFLIGHT-1: runs the SAME script + SAME npx-fetched tsc pin as
  // .github/workflows/jsdoc-checkjs.yml (jsdoc-checkjs-gate.mjs hardcodes the pin —
  // one SSOT, nothing duplicated here), scoped to the same touched-kernel-file
  // selection rule (TOUCHED_KERNEL_FILES_JSDOC above). Zero touched files ⇒
  // explicit "0 touched, skipped" line, never silence. npx unavailable/offline ⇒
  // jsdoc-checkjs-gate.mjs itself fails loudly (tsc exits non-zero with no
  // parseable diagnostics is treated as a hard failure, not a silent pass).
  // TOUCHED_SET_BASE_TAG (HOOK-TOUCHED-SET-REBASE-1): names the @{u} fallback on
  // this gate line when origin/main was absent — the label carries the base its
  // touched set was computed against. Empty in the normal case.
  ['JSDoc CheckJS (touched kernels, JSDOC-CHECKJS-PREFLIGHT-1)' + TOUCHED_SET_BASE_TAG,
    TOUCHED_KERNEL_FILES_JSDOC.length
      ? `node scripts/jsdoc-checkjs-gate.mjs ${TOUCHED_KERNEL_FILES_JSDOC.map((f) => `"${f}"`).join(' ')}`
      : 'node -e "console.log(\'0 touched, skipped\')"',
    TOUCHED_KERNEL_FILES_JSDOC.length
      ? null
      : { notRun: 'this push touches no chaingraph/kernels/**/*.mjs file, so the JSDoc CheckJS gate had nothing to examine' }],
  ['JSDoc CheckJS fixture proof (classifyDiagnostics, TOUCHTAX-DIFFSCOPE-1)', 'node scripts/jsdoc-checkjs-gate.test.mjs'],
  // The DRIFT report below is advisory; the generator's own safety asserts are
  // not. This runs the region finder and the byte-reversibility proof over the
  // three live page shapes, so a rewriter that could corrupt a page reds here
  // long before anyone points it at one.
  ['AIN Bridge region finder + byte-safety asserts (BRIDGE-SNIPPET-SYNC-GEN-1)', 'node scripts/sync-ain-bridge.test.mjs'],
  // BRIDGE-MCP-APPS-ALIGN-1. Blocking from the first push, no baseline: the
  // snippet's MCP Apps layer is brand new, so there is no legacy debt for a
  // ratchet to shield — the only way this gate can be red is a change made after
  // it landed. The lint reads the master snippet's bytes (method allowlists vs the
  // MCP Apps 2026-01-26 primary text, wildcard postMessage targets); the unit
  // suite evaluates the snippet's MCP-APPS-JSONRPC region and exercises the
  // handshake, origin pinning, the alias table and -32601; the .test.mjs pair is
  // the gate's own SO #40b RED/GREEN proof.
  ['AIN Bridge MCP Apps ui/ dialect lint (BRIDGE-MCP-APPS-ALIGN-1)', 'node scripts/check-bridge-jsonrpc.mjs'],
  ['AIN Bridge MCP Apps lint controls (RED x9 + GREEN, GATE-SELFTEST-META-1 pair)', 'node scripts/check-bridge-jsonrpc.test.mjs'],
  ['AIN Bridge MCP Apps View behaviour (handshake, origin pinning, alias, -32601)', 'node scripts/ain-bridge-jsonrpc.test.mjs'],
  ['Kernel exports (meta+compute)','node scripts/check-kernel-exports.mjs'],
  ['Forbidden-hash lint',          'node chaingraph/kernels/lint-forbidden-hash.mjs'],
  ['cgCanon twin-parity lint (AUD-CGCANON-TWIN-GATE-1)', 'node chaingraph/kernels/lint-cgcanon-twin.mjs'],
  ['cgCanon twin-parity red-proof (SO #34c, AUD-CGCANON-TWIN-GATE-1)', 'node chaingraph/kernels/lint-cgcanon-twin.mjs --self-test'],
  // KERNEL-CALLER-KEY-LOOKUP-LINT-1: existing kernels are advisory against the baseline; a kernel with no baseline entry is blocking.
  ['Caller-key lookup lint (KERNEL-CALLER-KEY-LOOKUP-LINT-1)', 'node chaingraph/kernels/lint-caller-key-lookup.mjs'],
  ['Caller-key lookup lint red/green controls (GATE-SELFTEST-META-1 pair)', 'node chaingraph/kernels/lint-caller-key-lookup.mjs --self-test'],
  ['Caller-key probe generator controls (KERNEL-CALLER-KEY-LOOKUP-LINT-1)', 'node chaingraph/kernels/__proptests__/_caller-key-probes.mjs --self-test'],
  ['Hash golden-parity',           'node chaingraph/kernels/golden-parity.test.mjs'],
  ['Hash RFC 8785 vectors (JCS-RFC8785-VECTORS-1)', 'node chaingraph/standard/jcs-rfc8785-vectors.test.mjs'],
  // Paired red-proof (SO #40b / GATE-SELFTEST-META-1): the self-test entry below.
  ['Hash RFC 8785 vectors red-proof (GATE-SELFTEST-META-1 pair)', 'node chaingraph/standard/jcs-rfc8785-vectors.test.mjs --self-test'],
  ['Canonicalizer limits + __proto__ (HASH-PROTO-DEPTH-GUARD-1)', 'node chaingraph/kernels/_hash.test.mjs'],
  ['Kernel typed-input helper selftest (KERNEL-INPUT-HELPER-1, zero adopters)', 'node chaingraph/kernels/_input.selftest.mjs'],
  ['Kernel-identity monolith upsert controls (GENKERNELID-UPSERT-FIX-1)', 'node chaingraph/kernels/gen-kernel-identity.test.mjs'],
  // RENUMBER-RESTAMP-1: renumber tool + its RED/GREEN self-test (SO #40b pair; the gate-side pair is T4-T6 in the test above).
  ['Renumber-node tool self-test (RENUMBER-RESTAMP-1)', 'node scripts/renumber-node.mjs --self-test'],
  ['Determinism replay (N=3 + JCS)', 'node chaingraph/kernels/determinism-replay.test.mjs'],
  ['VM↔worker parity (§24)',       'node chaingraph/kernels/vm-parity-gate.mjs --strict'],
  ['Guest builtin safety (GUEST-BUILTIN-GATE-1)', 'node chaingraph/kernels/check-guest-builtin-safety.mjs'],
  ['Guest builtin safety controls (canary + mutation)', 'node chaingraph/kernels/check-guest-builtin-safety.test.mjs'],
  ['Kernel empty-input finite',    'node chaingraph/kernels/empty-input-finite.test.mjs'],
  ['Kernel/fixture shape reader (KERNEL-OUTPUT-READER-1)', 'node scripts/shape-reader.test.mjs'],
  ['Quantization parity (§24.6)',  'node chaingraph/kernels/quantization-parity.test.mjs'],
  ['Seed replay (§24.6.2)',        'node chaingraph/kernels/seed-replay.test.mjs'],
  ['Kernel determinism lint',      'node scripts/check-kernel-determinism.mjs'],
  ['Kernel determinism import-specifier controls (KERNEL-IMPORT-SPECIFIER-LINT-1)', 'node scripts/check-kernel-determinism.test.mjs'],
  // GPU-FLAG-PARITY-GATE-1 (ART124-POLICY-CORE-PROVE-1): kernel meta.gpu and the shard
  // gpu flag had no gate watching the pair; art-124 was the only live contradiction
  // (kernel false vs shard true, measured 2026-09-17 over all 661 live nodes) and the
  // same PR fixes it, so the gate is born green at 0. Scope: live nodes with kernel
  // files; contradictions only (undeclared sides are completeness, not parity).
  // Paired red-proof (SO #40b / GATE-SELFTEST-META-1): the fixture proof entry below.
  ['GPU flag parity (kernel meta.gpu == shard gpu)', 'node scripts/check-gpu-flag-parity.mjs'],
  ['GPU flag parity fixture proof (SO #40b pairing)', 'node scripts/check-gpu-flag-parity.test.mjs'],
  // MR-R4-NULL-REGRESSION-GATE-1: down-only ratchet for the R4 null class (absent equals
  // explicit null). The caller-side normalizers (worker PR #383, site PR #1978) closed the
  // LIVE exposure but deliberately did not touch a kernel byte, so the raw-kernel debt —
  // 172 violated records re-derived fresh at 0c8fcaee (98 ABSENT_NULL_DIVERGE +
  // 74 ONE_SIDE_THREW; per-record "ok":false match, never a bare-token grep) — can grow
  // back one new `= {}` kernel at a time. This gate re-measures the estate in-repo with a
  // replication of the instrument's R4 cell (mr-runner.mjs itself stays report-only, its
  // polarity unchanged by design) and fails if any kernel worsens, a new kernel violates,
  // or the total rises above scripts/mr-r4-null-baseline.json. The ceiling only falls:
  // --update-baseline is the sole writer and refuses any raise. Baseline loaded through
  // ratchet-baseline.mjs (RATCHET-BASELINE-LOADER-1) so a deleted baseline is a hard RED,
  // never a silent pass.
  // Paired red-proof (SO #40b / GATE-SELFTEST-META-1): the fixture proof entry below.
  ['R4 null-class ratchet (MR-R4-NULL-REGRESSION-GATE-1)', 'node scripts/check-mr-r4-null-ratchet.mjs'],
  ['R4 null-class ratchet controls (planted RED/GREEN + execution_hash twins, GATE-SELFTEST-META-1 pair)', 'node scripts/check-mr-r4-null-ratchet.test.mjs'],
  // FAIL-CLOSED-PARITY-LINT-1 (J24 L1 lint-family batch): a year-keyed pinned-table lookup
  // that silently falls back onto a default row answers a 2019 question with 2026 numbers
  // and 2026 citations -- worse than an error: a wrong answer that looks retrieved, and
  // reproduces. Detects the same-table default-row fallback shape in
  // chaingraph/kernels/*.kernel.mjs and ratchets it to zero via
  // scripts/year-fallback-parity-baseline.json (art-218:115, art-234:85 and art-365:68
  // pinned; their fix belongs to REGZ-CORRECTION-APPLY-1, PR #1502). Vocabulary:
  // LOOKUP_YEAR_UNAVAILABLE (registered NOT_EVALUABLE alias, subcode NOT_EVALUABLE-LOOKUP).
  // Paired red-proof (SO #40b / GATE-SELFTEST-META-1): the fixture proof entry below.
  ["Year-fallback parity lint (FAIL-CLOSED-PARITY-LINT-1)", "node scripts/check-year-fallback-parity.mjs"],
  ["Year-fallback parity lint fixture proof (SO #40b pairing)", "node scripts/check-year-fallback-parity.test.mjs"],
  ["Floor label strength lint (FLOOR-LABEL-LINT-1)", "node scripts/check-floor-label-strength.mjs"],
  ["Floor label strength lint fixture proof (SO #40b pairing)", "node scripts/check-floor-label-strength.test.mjs"],
  ["Narrative vocab lint (NARRATIVE-VOCAB-LINT-1)", "node scripts/check-narrative-vocab.mjs"],
  ["Narrative vocab lint fixture proof (SO #40b pairing)", "node scripts/check-narrative-vocab.test.mjs"],
  // FLAGS-COMPUTED-LINT-1 (Tim popup GO 2026-08-30): compliance_flags values emitted
  // UNCONDITIONALLY -- literal constant arrays, always-on object entries, bare pushes with no
  // enclosing conditional -- the unearned-green attestation class (qfa-04 L1652 FRTB_CVA_DESK_COMPUTED
  // on zero-input runs; qfa-03 L1706; rca-01 L1673 'PLA_TEST_' + plaStatus). sim-03/rca-02 are
  // the live-byte GREEN controls in the paired proof. Ratcheted baseline
  // (scripts/flags-computed-baseline.json, counts only go DOWN); the three named engines are
  // baselined hits -- the batch-3 rows fix them and the baseline shrinks.
  ["Flags-computed lint (FLAGS-COMPUTED-LINT-1)", "node scripts/check-flags-computed.mjs"],
  ["Flags-computed lint fixture proof (SO #40b pairing)", "node scripts/check-flags-computed.test.mjs"],
  ["Vow-vs-code lint (VOW-VS-CODE-LINT-1)", "node scripts/check-vow-vs-code.mjs"],
  ["Vow-vs-code lint fixture proof (SO #40b pairing)", "node scripts/check-vow-vs-code.test.mjs"],
  ["Frozen clock lint (NO-CLOCK-LINT-1)", "node scripts/lint-frozen-clock.mjs"],
  ["Frozen clock lint fixture proof (SO #40b pairing)", "node scripts/lint-frozen-clock.test.mjs"],
  // COMPARATOR-EPSILON-LINT-1 (boundary-semantics program 2026-09-01): the art-234 L106
  // inversion (`> X - 1e-5` fires AT x where the regulation is strict) is a MECHANICALLY
  // DETECTABLE shape -- an epsilon whose sign widens a strict comparator across the
  // boundary. Scans chaingraph/kernels/*.kernel.mjs for comparator+epsilon shapes;
  // widening-strict (`> X - eps` / `< X + eps`) is the flagged ratchet class behind
  // scripts/comparator-epsilon-baseline.json (counts only go DOWN; art-234 L93+L106
  // pinned at ship time -- their fix row owns the fix); tightening is informational;
  // widening-inclusive is census-only; plain comparators stay audit-lane. ⛔ Never grow
  // the baseline to make the gate pass. Paired red-proof (SO #40b / GATE-SELFTEST-META-1):
  // the fixture proof entry below.
  ["Comparator epsilon lint (COMPARATOR-EPSILON-LINT-1)", "node scripts/lint-comparator-epsilon.mjs"],
  ["Comparator epsilon lint fixture proof (SO #40b pairing)", "node scripts/lint-comparator-epsilon.test.mjs"],
  // KERNEL-PREFLIGHT-1: one entry per kernel id touched by this push (TOUCHED_KERNEL_IDS
  // above) — the FULL per-kernel composite (syntax/exports/hash-lint/guest-builtin/VM-
  // parity/tsc/proptest-floor/registration/hub-categories/node-page/clause-digest), not
  // just the tsc leg the JSDoc CheckJS gate above already covers. No-ops (DID-NOT-RUN
  // under --keep-going) when this push touches no kernel/floor file.
  ...(TOUCHED_KERNEL_IDS.length
    ? TOUCHED_KERNEL_IDS.map((id) => [`Kernel preflight (${id})` + TOUCHED_SET_BASE_TAG, `node scripts/kernel-preflight.mjs ${id}`])
    : [['Kernel preflight (KERNEL-PREFLIGHT-1: no kernel/floor file touched, skipped)', 'node -e "1"',
        { notRun: 'KERNEL-PREFLIGHT-1 scoping — this push touches no chaingraph/kernels/*.kernel.mjs or __proptests__/*.proptest.mjs, so no per-kernel check was run' }]]),
  // NODE-COMPLETENESS-GATE-1: is a node WHOLE, not just individually-fenced-clean —
  // identity freshness, registration, url resolution, node-page-or-pageless, fixtures+
  // proptest, all recomputed from primary sources (SO #34). --all-changed does its OWN
  // git-diff-vs-origin/main scoping to chaingraph/graph/nodes/*.json and
  // chaingraph/kernels/*.kernel.mjs internally (see scripts/check-node-complete.mjs), so
  // this single entry self-scopes — no touched-file plumbing needed here.
  ['Node completeness (NODE-COMPLETENESS-GATE-1)', 'node scripts/check-node-complete.mjs --all-changed'],
  // OCG §NODEPAGE-1 (SCHEMA-PAGELESS-FIELD-1): `pageless` is a WAIVER, so its truth is
  // RECOMPUTED from the filesystem, never trusted (SO #34). Sweeps every shard AND the
  // assembled catalog rather than only touched files — art-662's false declaration was
  // invisible to every shard-level check and only surfaced at assembly, as an INVALID
  // chaingraph.json. Whole-estate is affordable: the sweep costs one stat per declaration
  // and the estate normally carries zero.
  ['§NODEPAGE-1 pageless consistency', 'node chaingraph/standard/check-pageless-consistency.mjs --quiet'],
  ['§NODEPAGE-1 pageless controls (RED+GREEN)', 'node chaingraph/standard/pageless-consistency.test.mjs'],
  // WARN-ONLY BY DESIGN (PAGEDET-GATE-1): 28 pre-existing page defects are
  // baselined, and the flag makes even a NEW one report rather than block. A gate
  // that reds main on a pre-existing condition gets switched off; this one is here
  // to be read. Drop --warn-only once the baseline is worked down.
  ['Page determinism (preimage-reachable, warn-only)', 'node scripts/check-page-determinism.mjs --warn-only',
    { note: 'runs with --warn-only, which exits 0 even on a new defect — a green here reports, it does not verdict' }],
  ['Page determinism gate controls', 'node scripts/check-page-determinism.test.mjs'],
  // TOOLPAGE-DEEPLINK-1: fragment-only prefill-and-run deep links on every
  // registered WebMCP page — dynamic vm harness asserting fixture-0
  // execution_hash reproduction + the fragment-only grep gate. Pre-existing
  // fixture/manifest/page divergences are baselined WARN (downward ratchet).
  ['Deep-link contract (fragment-only prefill+run)', 'node scripts/check-deeplink-contract.mjs'],
  ['Deep-link contract gate controls', 'node scripts/check-deeplink-contract.test.mjs'],
  // QUERYSTRING-PRIVACY-1: the deep-link gate above covers only the WebMCP-
  // REGISTERED pages, so the fragment-only rule held over a subset of the
  // estate and nowhere else — tool 08 shipped `?s=<base64 merchant config>`
  // under copy promising nothing reached a server. This gate carries the same
  // rule across every published .html: no `location.search` read, no
  // `URLSearchParams(` over the query, no history call writing a literal `?`,
  // beyond two structurally-recognised benign shapes (the `embed=1` display
  // flag, the fragment strip) and a shrink-only baseline holding exactly the
  // two legacy `?` -> `#` converters on tools 08 and 13.
  ['Query-string privacy (no user state in `?`)', 'node scripts/check-query-string-privacy.mjs'],
  ['Query-string privacy gate controls (RED/GREEN, SO #34c pairing)', 'node scripts/check-query-string-privacy.mjs --self-test'],
  // WEBMCP-WRAPPER-OBJECT-PARAMS-1: the wrapper-execute vm gate. The deep-link
  // gate above never calls the REGISTERED tool's execute() body — the door the
  // art-118 String(object) wedge shipped through (a real host's execute()
  // promise never settles). This gate drives fixture-0 policy_parameters
  // through every registered execute() in the same vm execution model and
  // asserts it settles with the fixture execution_hash. Pre-existing
  // wrapper-path divergences are baselined WARN (downward ratchet).
  ['WebMCP wrapper-execute (fixture-0 params through every registered execute body)', 'node scripts/check-webmcp-wrapper-execute.mjs'],
  ['WebMCP wrapper-execute gate controls (art-118 wedge-class RED + live golden GREEN)', 'node scripts/check-webmcp-wrapper-execute.test.mjs'],
  // WEBMCP-DIRECT-EXECUTE-VM-GATE-1: the direct-mode sibling of the wrapper-
  // execute gate above. The wrapper gate iterates only the PREFILL set (direct-
  // mode pages fail adjudicateTool by construction), so no gate ever executed a
  // direct page's registered execute() body or its human run path. This gate
  // derives the direct-mode set live (directAdjudication, fallback-only, the
  // generator's own probe — never hand-listed) and runs BOTH legs per page:
  // execute(fixture-0 policy_parameters) settling with the fixture
  // execution_hash, and the page's own no-arg run wrapper on the same fixture
  // re-hashing to the same golden. Pre-existing direct-path divergences are
  // baselined WARN with a downward ratchet
  // (scripts/webmcp-direct-execute-baseline.json).
  ['WebMCP direct-execute (fixture-0 through every direct-mode execute body + the page run path)', 'node scripts/check-webmcp-direct-execute.mjs'],
  ['WebMCP direct-execute gate controls (leg-1/leg-2 RED + GREEN, GATE-SELFTEST-META-1 pair)', 'node scripts/check-webmcp-direct-execute.mjs --self-test'],
  // WEBMCP-CHAIN-EXEC-GATE-1: the chain-execution vm gate CONTRACT A15.2 names
  // for parts 2 and 3. Calls every composer page's registered plan_chain in two
  // fresh vm contexts, recomputes its execution_hash through _hash.mjs, asserts
  // it is stable, and resolves every chain step against the generator's
  // registered node set. Part 4 and run_chain presence are report columns.
  // Same verdict on every event: a step present in the overlay monolith's
  // mcp_name registry is registered, an absent one blocks on pull_request and
  // merge_group alike; pre-existing failures are baselined WARN with a downward ratchet
  // (scripts/webmcp-chain-execute-baseline.json). About 30 s, so not in the
  // quick subset.
  ['WebMCP chain-execute (plan_chain stable hash + registered step nodes per chain)', 'node scripts/check-webmcp-chain-execute.mjs'],
  ['WebMCP chain-execute gate controls (RED/GREEN, SO #34c pairing)', 'node scripts/check-webmcp-chain-execute.test.mjs'],
  ['Kernel index current',         'node chaingraph/kernels/gen-index.mjs --check'],
  // REGISTRY-RESOLVE-STATIC-1: positive-half kernel_digest -> spec_digest resolution
  // records (registry/kernel/<hex>.json). NODE-FANOUT-REGEN-CLOSE-1 (2026-08-21)
  // moved this INTO the SO #28/#35 shared derived set (derived-artifacts.mjs COVERED
  // id 'registry-kernel-resolve'), so the generic ADVISORY_ON_PR categorisation now
  // downgrades it on a PR and keeps it blocking on main, exactly like every other
  // shared artifact. It is no longer "sole writer, always blocking": a node
  // registration drifted it on all three of 2026-08-21's registrations, and SO #35
  // forbids the PR that caused the drift from repairing it.
  ['Registry kernel-resolve current (REGISTRY-RESOLVE-STATIC-1)', 'node scripts/gen-registry-kernel-resolve.mjs --check'],
  // GENERATOR-PRUNES-ORPHANS-1: --write now PRUNES the orphans it owns, so the
  // six prune controls (PRUNE GREEN / CAP RED / real-event pass / NOT-MINE /
  // idempotent / unchanged) need a runner or they are a gate that never fires.
  // Hard here, and therefore hard in scripts-verify / required, which runs this
  // whole suite (SO #54: advisory locally is not evidence of advisory in CI —
  // here the reverse, and it is the reason this line is not enough on its own
  // to be called "covered" without saying which context runs it).
  ['Kernel-resolve prune controls (GENERATOR-PRUNES-ORPHANS-1)', 'node scripts/gen-registry-kernel-resolve.test.mjs'],
  // FV-AGENTSURFACE-BUILD-1: unified FV-status artifact per spec_digest. Also moved
  // into the shared derived set by NODE-FANOUT-REGEN-CLOSE-1 (COVERED id 'fv-status'),
  // same advisory-on-PR / blocking-on-main split as the gate above.
  ['FV-status artifact current (FV-AGENTSURFACE-BUILD-1)', 'node scripts/gen-fv-status.mjs --check'],
  ['Kernel coverage (node↔index)', 'node scripts/check-kernel-coverage.mjs'],
  ['Hash art-01 parity',           'node chaingraph/kernels/parity-art-01.test.mjs'],
  ['Inline hash equality (AUD-C3)', 'node chaingraph/kernels/inline-hash-equality.test.mjs'],
  ['Ed25519 noble↔WebCrypto equivalence (FV-ED25519-NOBLE-1)', 'node chaingraph/kernels/ed25519-webcrypto-equivalence.test.mjs'],
  ['Canon block ordering (CANON-ORDER-1)', 'node scripts/check-canon-order.mjs'],
  // CHAIN-PAGES-CANON-ORDER-FIX-1: paired control for the gate above, on the
  // generator side. build-chain-pages.mjs emitted the OCG-CANON block AFTER the
  // main chain script, so every page it generated was born violating the
  // predicate the gate above enforces on committed pages (measured on
  // DEPOSIT-INSURANCE-CHAIN-2; SO #44 premise). The selftest generates a page
  // from a live chain definition into a TEMP dir outside the repo, proves the
  // fixed emission GREEN and the pre-fix emission (canon after main script) RED
  // through the committed gate itself — RED before GREEN, SO #34c pairing.
  ['Chain-page generator canon emission controls (RED/GREEN, SO #34c pairing)', 'node scripts/check-chain-pages-canon-order.selftest.mjs'],
  // INLINE-SSOT-PORTS-GATE-1: the self-test runs FIRST and is not optional. It
  // asserts, with negative controls, that the codeOnly normalizer still fails on
  // a changed operator/constant/identifier/string — a normalizer that quietly
  // widened would turn the sync check below green over a real divergence, so a
  // green sync check means nothing unless the normalizer itself is proven narrow.
  ['Inline SSOT normalizer self-test (INLINE-SSOT-PORTS-GATE-1)', 'node scripts/check-inline-ssot-sync.mjs --self-test'],
  ['Inline SSOT sync (INLINESYNC-1)', 'node scripts/check-inline-ssot-sync.mjs --check'],
  ['DAG helper resolvability (ESCDAG-FIX-1)', 'node scripts/check-dag-idents.mjs'],
  ['Index sync (tools↔homepage)',  'python scripts/check_index_sync.py --strict --no-color'],
  // SSOTPREFLIGHT-WIRE-1 (2026-07-27): registry of the 6 SSOT-writing producers
  // this gate defends against (SSOTGUARD-VERIFY-1). None of the 6 has a --check
  // flag or idempotency guard of its own — this gate is the only thing standing
  // between them and a malformed chaingraph.json/chaingraph.meta.json landing on
  // main, so their names are recorded here for traceability even though the gate
  // command below doesn't take arguments naming them.
  //   scripts/patch-wave38.mjs              — direct chaingraph.json writeFileSync
  //   scripts/add-wave43-nodes.mjs          — direct chaingraph.json writeFileSync
  //   scripts/add-cc-g-tvm-nodes.mjs        — direct chaingraph.json writeFileSync
  //   scripts/add-rhc-wave-a-nodes.mjs      — direct chaingraph.json writeFileSync
  //   scripts/add-rhc-wave-b-node.mjs       — direct chaingraph.json writeFileSync
  //   scripts/migrate-chaingraph-shards.mjs — writes chaingraph.meta.json + shards,
  //     NOT chaingraph.json directly. Same gate still covers it: assemble-chaingraph.mjs
  //     reads chaingraph.meta.json (META_PATH) as its input and diffs the assembled
  //     result against the committed chaingraph.json (CG_PATH) — a meta.json/shard
  //     corruption from this script surfaces as an assemble --check mismatch exactly
  //     like a direct-appender divergence would. One gate, two write targets, reasoned
  //     not assumed (assemble-chaingraph.mjs META_PATH read + CG_PATH diff).
  // ⚠ This registry is documentation, not enforcement, and does NOT close the
  // `--no-verify` bypass — the pre-push hook (and this gate) simply doesn't run
  // if a push skips hooks.
  // ASSEMBLE-MAINSIDE-1 (SO #35 extended, 2026-08-20): chaingraph.json is now a
  // SHARED DERIVED ARTIFACT (derived-artifacts.mjs COVERED id 'chaingraph-assemble')
  // — the main-side regen workflow assembles + commits it after a single-node/
  // small-additive merge, same writer pattern as catalogs/sitemap. This exact
  // command string is also that entry's `gate`, so the generic ADVISORY_ON_PR
  // categorisation above downgrades it to advisory-on-PR automatically — no PR
  // ever regenerates chaingraph.json again. It stays BLOCKING on main. Node
  // removals/renames and any graph/chains/ change are OUT of the auto-writer's
  // scope (the assembler itself refuses those, no-write/no-commit) and still
  // land via an explicit ASSEMBLE/LAND row.
  // ⚖ AMENDED by ASSEMBLE-CHAIN-CLASSIFY-1 (2026-08-22): the all-or-nothing
  // chain refusal is now three verdicts — copy-only chain edits (description/
  // title only) and purely additive new chains AUTO-LAND; structural chain
  // edits, chain removals/renames and node removals/renames are still REFUSED
  // to a human ASSEMBLE/LAND row, and a refusal is no longer a silent exit 0
  // (assemble-chaingraph.mjs --refusal-status, run last by the regen workflow).
  ['chaingraph.json shard freshness (CGSHARD-1)', 'node scripts/assemble-chaingraph.mjs --check'],
  ['Assembly classifier verdict proof (ASSEMBLE-CHAIN-CLASSIFY-1)', 'node scripts/assemble-chaingraph.selftest.mjs'],
  ['Structural carrier gate controls (RED+GREEN, MQ-STRUCTURAL-CHAIN-REFUSAL-GATE-1)', 'node scripts/check-structural-carrier.selftest.mjs'],
  // Advisory locally and on pull_request (a PR cannot carry the monolith); merge_group runs it --mode block in scripts-verify.yml.
  ['Structural carrier gate (advisory; merge_group HARD in CI)', 'node scripts/check-structural-carrier.mjs --mode advisory'],
  ['Node/chain shard registration (NODE-REGISTRATION-GAP-1, node case blocking)', 'node scripts/check-shard-assembly.mjs'],
  ['Branch-aware shard-registration proof (SHARD-GATE-PRE-ASSEMBLE-1)', 'node scripts/check-shard-assembly.test.mjs'],
  ['Unassembled-shard diff fixture proof (CHAINORDER-GATE-1)', 'node scripts/lib-shard-order.test.mjs'],
  // SANDBOX-FILELIST-GATE-1: check-shard-assembly.test.mjs (above) and
  // check-nav-reachability.test.mjs (below) copy real modules into throwaway fixture
  // repos. That copy list used to be hand-maintained with nothing behind it, and one
  // added import took the whole suite out twice in two days (PR #1492: 13 of 18 red;
  // PR #1498: all 18 ERR_MODULE_NOT_FOUND) — each time reading as "my change broke
  // everything" rather than as lost coverage, and each caught by a before/after diff
  // rather than by the change itself. The list is now DERIVED from the real import
  // graph by scripts/lib-sandbox-deps.mjs; this gate is the RED half that keeps the
  // derivation and its named diagnosis honest, and it carries the parity check that
  // the derived set still equals the pre-conversion hand list for both harnesses.
  ['Derived sandbox file set (SANDBOX-FILELIST-GATE-1)', 'node scripts/lib-sandbox-deps.test.mjs'],
  // RECONCILE-PUSH-QUARANTINE-1: the pre-push guard that quarantines reconcile-class
  // ref creation to refs/heads/wip/, plus the supersession classifier that replaces
  // `git cherry`. The guard itself runs from .githooks/pre-push, which is per-clone
  // config and therefore invisible to CI — this gate is what keeps its decision
  // logic from silently rotting. Hermetic: pure functions driven by fixtures
  // recorded from the 2026-08-22 incident, no network and no `gh`.
  ['Reconcile push-quarantine controls (RED/GREEN/UNCHANGED/CLASSIFIER)', 'node scripts/reconcile-guard.test.mjs'],
  // XSURF-CHECKER-1: five-leg cross-surface fact-consistency detector. The only
  // two surface pairs in the estate that never drift are the two with a single
  // mechanical writer; every hand-maintained pair drifts, and until this gate
  // nothing watched. Legs (a) page<->kernel payload strings, (c) flag-ghost,
  // (d) kernel-meta<->shard mcp_name are BLOCKING against a down-only baseline.
  // Leg (b) (register digest) is REPORT-ONLY by ruling — it prints its count and
  // contributes nothing to the exit code. Also wired into land-verify.yml
  // (kernel/shard paths) and html-verify.yml (page paths), so the gate cannot
  // become preflight-only: that divergence class has bitten this estate twice.
  ['Cross-surface fact consistency (XSURF-CHECKER-1)', 'node scripts/check-cross-surface.mjs'],
  ['Cross-surface detector self-tests (SO #34 mutation control)', 'node scripts/check-cross-surface.test.mjs'],
  // Rule-registry: the assembled table is an SO #35 single-writer derived artifact (ASSEMBLE-LAND
  // only). --check recomputes every entry's source digest from the pinned snapshot bytes, so a
  // shard row's entry file is verified here even while the table itself is still PENDING-ASSEMBLE.
  ['Rule-registry table freshness (ACCT-RULEREG-K-1)', 'node scripts/gen-rule-registry.mjs --check'],
  ['Rule-registry generator mutation control (SO #34)', 'node scripts/gen-rule-registry.test.mjs'],
  ['Dead-link gate',               'node scripts/dead-link-check.mjs'],
  ['Install-link anchors embed the canonical MCP endpoint (MCP-INSTALL-LINKS-1)', 'node scripts/check-install-links.mjs'],
  ['Install-link gate mutation controls (RED+GREEN, GATE-SELFTEST-META-1 pair)', 'node scripts/check-install-links.test.mjs'],
  // CATALOG-DEADURL-GATE-1 (audit XSRF-4): dead-link-check.mjs skips every
  // absolute URL, so it never saw the public MCP catalog's own dead links.
  // This gate independently recomputes each catalog url's existence on disk
  // (SO #34 — never re-reads the generator's own missing_html bookkeeping).
  ['Catalog url liveness (CATALOG-DEADURL-GATE-1)', 'node scripts/check-catalog-urls.mjs'],
  ['Catalog url liveness fixture proof (SO #34c pairing)', 'node scripts/check-catalog-urls.test.mjs'],
  // Two nav gates, deliberately: the plain one is a CONTENT gate (a new page no
  // nav reaches) and is hard in every context; --baseline-check is the
  // derived-artifact freshness gate (advisory on PR, repaired on main). Folding
  // them into one command let PR #1309 ship an unlinked page green.
  ['Nav reachability — new islands (NAV-ISLAND-1)', 'node scripts/check-nav-reachability.mjs'],
  ['Nav-island baseline fresh (derived)', 'node scripts/check-nav-reachability.mjs --baseline-check'],
  ['Branch-aware PENDING-ASSEMBLE nav proof (NAV-ISLAND-PENDING-ASSEMBLE-1)', 'node scripts/check-nav-reachability.test.mjs'],
  ['Count-drift gate',             'node scripts/verify-counts.mjs --check'],
  // DEBT-LEDGER-1: fv-explainer.html's generated ratchet-baseline ledger (a
  // SEPARATE region from the count sentinels the gate above covers — see
  // derived-artifacts.mjs COVERED id 'debt-ledger'). ADVISORY_ON_PR/blocking-
  // on-main via the generic string-match categorisation, same as every other
  // shared-derived-artifact gate below.
  ['Debt ledger freshness (DEBT-LEDGER-1)', 'node scripts/gen-debt-ledger.mjs --check'],
  // KERNEL-INPUT-USAGE-CHECK-1: declared-input-usage ratchet (baseline
  // scripts/kernel-input-usage-baseline.json, single-writer on main). BLOCKING in
  // every context, pull_request included (MAIN-ONLY-PATHS-GATE-1) — see its header;
  // --init ran exactly once, healing is --prune.
  ['Kernel input-usage ratchet (KERNEL-INPUT-USAGE-CHECK-1)', 'node scripts/check-kernel-input-usage.mjs'],
  // Paired red-proof (SO #40b / GATE-SELFTEST-META-1): the fixture proof entry below — the
  // pairing meta-gate requires it beside every new blocking gate.
  ['Kernel input-usage ratchet controls (fixtures x4 codes + ratchet mechanics + real art-224 shape, GATE-SELFTEST-META-1 pair)', 'node scripts/check-kernel-input-usage.selftest.mjs'],
  ['MCP protocol-version drift', 'node scripts/verify-mcp-protocol-version.mjs'],
  ['Deadline-wall freshness (SI-DEADLINE-FRESH-1)', 'node scripts/check-deadline-freshness.mjs'],
  ['Bank-fact freshness (REVERIFY-BANK-1)', 'node scripts/check-bank-fact-freshness.mjs'],
  // AI-PRICE-REFRESH-1: the art-704 snapshot's own verified_on dates (the page is the snapshot's
  // home; the manifest input_example is regen-owned derived bytes since 9fd3e4c5). Wired advisory
  // on 2026-10-05: this entry runs `--summary` (counts, exit 0). Re-check staleness any time with
  // `node scripts/check-ai-price-freshness.mjs` (strict default: exit 1 past 30 days); promote
  // this entry to the strict default once the weekly capture step (ai-price-capture.mjs in
  // PostOakLabs/ainumbers-internal) has landed a real refresh PR. The paired controls entry is
  // the RED/GREEN fixture proof (SO #40b) even while the gate ships advisory.
  ['AI price snapshot freshness (AI-PRICE-REFRESH-1) — advisory first', 'node scripts/check-ai-price-freshness.mjs --summary'],
  ['AI price snapshot freshness controls (RED/GREEN fixtures)', 'node scripts/check-ai-price-freshness.mjs --self-test'],
  // FACT-STAMPS-PILOT-1: the visible "Verified YYYY-MM-DD against …" stamps are a
  // pure function of data/bank-fact-freshness.json (the same sidecar the bank-fact
  // gate above watches). A drifted region means the page no longer shows what the
  // freshest re-verification says. Fix: run the generator in write mode, commit.
  ['Fact-stamp regions (FACT-STAMPS-PILOT-1)', 'node scripts/gen-fact-stamps.mjs --check'],
  ['Tool-number uniqueness',       'node scripts/check-tool-number-unique.mjs'],
  // PR-ID-COLLISION-GATE-1 (2026-09-06): art-685/art-686 each collided twice in one
  // evening across OPEN PRs, which no in-tree uniqueness gate can ever see. This gate
  // scopes NEW node/manifest/tool ids in the PR diff against (a) origin/main,
  // (b) chaingraph/graph/reservations/art-<n>.json, one file per id (the lock — a
  // same-id add/add conflict in the merge queue is the mechanical backstop; the legacy
  // RESERVATIONS.json is read as a union while it exists, RESERVATIONS-SHARD-1),
  // (c) other open PRs (gh, token-free;
  // skipped on merge_group — serial queue — and NAMED when unavailable, never silent).
  ['ID-collision gate (PR-ID-COLLISION-GATE-1)', 'node scripts/check-id-collision.mjs'],
  ['ID-collision gate controls (RED/GREEN fixtures, SO #34c pairing)', 'node scripts/check-id-collision.mjs --self-test'],
  ['Tool-node pairing registry',   'node scripts/check-tool-node-pairings.mjs'],
  ['Topic cross-link registry (TOOLS-GRAPH-BRIDGE-1)', 'node scripts/check-topic-links.mjs'],
  ['Topic cross-link block freshness (TOOLS-GRAPH-BRIDGE-1)', 'node scripts/apply-topic-links.mjs --check'],
  ['Shipped-prose (no build jargon)', 'node scripts/check-shipped-prose.mjs'],
  ['Copy hallmarks (§1.4)',           'node scripts/check-copy-hallmarks.mjs'],
  // WEBMCP-META-LINT-CEILING-1 (2026-10-01, Tim's "Advisory + count ceiling"):
  // the two report-only WebMCP metadata lints become DOWN-ONLY count ratchets
  // beside this gate — the pinned baselines hold the counts measured on the PR
  // base (origin/main 50f3bd35: 654 budget violations / 26 near-duplicate
  // pairs), a new violation fails unless an old one is fixed first, and the
  // baselines load through the hard-failing ratchet-baseline loader.
  ['WebMCP meta budgets ceiling (WEBMCP-META-LINT-CEILING-1)', 'node scripts/check-webmcp-meta-budgets.mjs --ceiling'],
  ['WebMCP meta budgets ceiling controls (RED breach / GREEN real tree / RED deleted baseline, SO #40b pairing)', 'node scripts/check-webmcp-meta-budgets.test.mjs'],
  // MANIFEST-NAME-LEN-PR-GATE-1 (2026-10-16): NEW manifests are name-strict
  // even when the count stays at or below the ceiling (count-neutral swap is
  // legal by design for OLD manifests only).
  ['WebMCP name length, NEW manifests (MANIFEST-NAME-LEN-PR-GATE-1)', 'node scripts/check-webmcp-meta-budgets.mjs --new-strict --base origin/main'],
  ['WebMCP meta neardupes ceiling (WEBMCP-META-LINT-CEILING-1)', 'node scripts/check-webmcp-meta-neardupes.mjs --ceiling'],
  ['WebMCP meta neardupes ceiling controls (RED breach / GREEN real tree / RED deleted baseline, SO #40b pairing)', 'node scripts/check-webmcp-meta-neardupes.test.mjs'],
  // Interpolated-markup ratchet over tools/*.html inline scripts: HTML-sink
  // statements (innerHTML/outerHTML/srcdoc assignment, insertAdjacentHTML,
  // document.write, setHTMLUnsafe, parseFromString, createContextualFragment)
  // whose payload interpolates a value that is not provably numeric or wrapped
  // in a page escaper this gate has VERIFIED to escape & < > ", plus
  // attribute-context holes (on*, style, href/src/srcdoc/action/formaction,
  // unquoted) where escaping cannot make the value safe, plus a separate
  // indirect bucket for non-literal payloads. Statement-level extraction
  // (multi-line templates are the common shape), baseline keyed by file +
  // statement hash so one-removed-plus-one-added still fails, counts only go
  // down. Ships ADVISORY for its first cycle — this entry wires --advisory
  // (counts, exit 0) so the estate's NEW-site rate is read before the ratchet
  // bites; the blocking flip is dropping that one flag here. The paired
  // controls entry is the RED/GREEN fixture proof even while advisory: it
  // drives the blocking default on tamper fixtures, so the flip changes
  // policy, not machinery.
  ['Interpolated-markup ratchet (advisory first cycle)', 'node scripts/check-innerhtml-ratchet.mjs --advisory'],
  ['Interpolated-markup ratchet controls (RED/GREEN fixture proof)', 'node scripts/check-innerhtml-ratchet.selftest.mjs'],
  // ZK-PAGES-SVG-PILOT-1 (2026-09-27): SCENE-KIT v1 lives in
  // scripts/lib/scene-kit.mjs; generated pages import it and hand-authored
  // explainers carry an inline copy, which is exactly the shape that drifts.
  // This gate rewrites-and-compares both marker regions from the lib, and
  // holds every page carrying <svg class="sk-scene"> to WCAG 2.2.2 (Pause,
  // Stop, Hide, Level A) by computing each scene's last animation end from
  // durations PARSED OUT OF the kit CSS, never hardcoded.
  ['SCENE-KIT inline copies + motion timing (ZK-PAGES-SVG-PILOT-1)', 'node scripts/sync-scene-kit.mjs --check'],
  ['SCENE-KIT gate controls (RED/GREEN mutations, SO #34c pairing)', 'node scripts/sync-scene-kit.mjs --selftest'],
  // EXPLAINER-KIT-1 (2026-09-28): EXPLAINER-KIT v1 lives in
  // scripts/lib/explainer-kit.mjs and carries the shared explainer design plus
  // its presenter script. Same inline-copy shape as the scene kit, same drift.
  // This gate rewrites-and-compares both marker regions from the lib, and
  // enforces the composition rule that keeps ONE animation system in the
  // estate: a marked page must also carry the SCENE-KIT regions and may
  // declare no @keyframes and no animation property of its own.
  ['EXPLAINER-KIT inline copies + one animation system (EXPLAINER-KIT-1)', 'node scripts/sync-explainer-kit.mjs --check'],
  ['EXPLAINER-KIT gate controls (RED/GREEN mutations, SO #34c pairing)', 'node scripts/sync-explainer-kit.mjs --selftest'],
  // ZK-TRUST-STAGES-GATE-1 (2026-11-03): the trust-model page's stage counts are
  // derived, never typed — this gate recomputes the estate inventory
  // (scripts/zk-trust-inventory.mjs, same ladder + classifier as the §18 estate
  // gates) and fails on any trust.* sentinel drift on
  // chaingraph/zk-trust-stages.html, plus bans the trust-model wording class
  // there (trustless, tamper-proof, immutable, "one imageId covers all" outside
  // a negated disclaimer sentence). The count source (chaingraph.json) is SO #35
  // main-regenerated, so the generic ADVISORY_ON_PR categorisation downgrades it
  // on a PR via the COVERED entry ('zk-trust-page', whose --fix heals the
  // sentinels main-side after merge); it stays blocking on main and —
  // DERIVED_ROOT-aware — in the merge queue.
  ['ZK trust page counts + wording (ZK-TRUST-STAGES-GATE-1)', 'node scripts/check-zk-trust-page.mjs'],
  ['ZK trust page gate controls (RED/GREEN fixtures, GATE-SELFTEST-META-1 pair)', 'node scripts/check-zk-trust-page.selftest.mjs'],
  // HUBSCENE-BUILD-1 (2026-10-07): the generated chain-flow scene region on
  // every hub guide page. ONE main-side writer (scripts/gen-hub-scenes.mjs,
  // derived-artifacts COVERED id 'hub-scenes'); this --check entry's command
  // string is byte-identical to that COVERED gate, so the generic
  // ADVISORY_ON_PR categorisation downgrades it on a PR (the regions are
  // written on main after merge, SO #35) and it stays blocking on main.
  ['Hub scene regions fresh (HUBSCENE-BUILD-1)', 'node scripts/gen-hub-scenes.mjs --check'],
  ['Hub scene generator controls (RED/GREEN mutations, SO #34c pairing)', 'node scripts/gen-hub-scenes.mjs --selftest'],
  // The scene requirement, BLOCKING for guide-class pages since HUBSCENE-
  // BUILD-1 (Tim 2026-10-06 ruling, spec §5/D4): a new or crossing guide-class
  // page over the threshold must carry a kit scene; generator-scope pages are
  // accepted (their region is main-side-owned). The QUICK entry above keeps
  // its --changed scoping; this full-suite run walks every eligible page.
  ['Scene-required, blocking for guide class (SCENE-REQUIRED-GATE-1 flip)', 'node scripts/sync-scene-kit.mjs --scene-required'],
  ['Homepage MCP-ACTIVITY sentinel matches data/mcp-activity.json (generator --check)', 'node scripts/mcp-activity-embed.mjs --check'],
  // AIN-AGENT-KIT-1: agent-kit artifacts are generator-emitted (gen-agent-kit.mjs from
  // agent-kit/kit.json); this gate regenerates twice into temp, byte-compares determinism
  // and freshness, and validates SKILL.md frontmatter + plugin.json against the vendored schema.
  ['Agent kit freshness + schema (AIN-AGENT-KIT-1)', 'node scripts/check-agent-kit.mjs'],
  ['Agent kit gate controls (GREEN + RED mutations + zip known-answer)', 'node scripts/check-agent-kit.mjs --self-test'],
  ['Showcase prompts SSOT (EXAMPLE-PROMPTS-JSON-1)', 'node scripts/check-showcase-prompts.mjs'],
  ['Showcase prompts gate self-test (RED mutations, GATE-SELFTEST-META-1 pair)', 'node scripts/check-showcase-prompts.mjs --self-test'],
  ['Prompt library page freshness (PROMPT-LIBRARY-PAGE-2)', 'node scripts/gen-prompts-page.mjs --check'],
  ['Prompt library page generator selftest (RED mutations + GREEN controls, SO #34c pair)', 'node scripts/gen-prompts-page.mjs --selftest'], // PROMPTS-BORROW-LABELS-1
  // AGENT-SKILLS-EXPORT-1: skills/ freshness. Gate string is byte-identical to
  // derived-artifacts.mjs COVERED id 'agent-skills', so the generic
  // ADVISORY_ON_PR categorisation downgrades it on a PR (the tree is written on
  // main after merge, SO #35) and keeps it blocking on main.
  ['Agent Skills export freshness (AGENT-SKILLS-EXPORT-1)', 'node scripts/gen-agent-skills.mjs --check'],
  ['Agent Skills discovery index selftest (RED mutations + GREEN control)', 'node scripts/gen-agent-skills.mjs --selftest'],
  // CHANGELOG-1 (CONTRACT Amendment A12): the public changelog is generated
  // from LOCAL git history + the committed seed, fail-closed forward, with an
  // in-generator internal-language leak gate (check-copy-hallmarks scans .html
  // only — this gate is the only leak net CHANGELOG.md has). Gate string is
  // byte-identical to derived-artifacts.mjs COVERED id 'changelog', so the
  // generic ADVISORY_ON_PR categorisation downgrades it on a PR while it stays
  // blocking on main. Declared PREFLIGHT_ONLY in check-workflow-gate-parity.mjs.
  ['Public changelog freshness + leak gate (CHANGELOG-1)', 'node scripts/gen-changelog.mjs --check'],
  ['Public changelog generator controls (fail-closed + leak-gate RED/GREEN, GATE-SELFTEST-META-1 pair)', 'node scripts/gen-changelog.selftest.mjs'],
  ['Showcase call shape: policy_parameters wrapper + GPU in-page route (SHOWCASE-CALLSHAPE-1)', 'node scripts/check-showcase-callshape.mjs'],
  ['Helm-OpenClaw page markers + structure (HELM-OPENCLAW-PAGE-1)', 'node scripts/check-helm-openclaw-page.mjs'],
  ['Helm-OpenClaw page gate controls (RED/GREEN mutations, GATE-SELFTEST-META-1 pair)', 'node scripts/check-helm-openclaw-page.test.mjs'],
  ['Helm-OpenClaw snippet freshness (generator --check, required by the Generator coverage meta-gate)', 'node scripts/gen-helm-openclaw-snippets.mjs --check'],
  ['Stamp-writers freshness (STALE-STAMP-WRITERS-1, generator --check)', 'node scripts/stamp-writers.mjs --check'],
  ['Stamp-writers controls (RED/GREEN/proptest-fail, GATE-SELFTEST-META-1 pair)', 'node scripts/stamp-writers.test.mjs'],
  ['Showcase call-shape gate self-test (RED mutations, GATE-SELFTEST-META-1 pair)', 'node scripts/check-showcase-callshape.mjs --self-test'],
  ['Showcase call shape: policy_parameters wrapper + GPU in-page route (SHOWCASE-CALLSHAPE-1)', 'node scripts/check-showcase-callshape.mjs'],
  ['Showcase call-shape gate self-test (RED mutations, GATE-SELFTEST-META-1 pair)', 'node scripts/check-showcase-callshape.mjs --self-test'],
  ['PII banner exact text (CONTRACT §1.3, PIIBANNER-GATE-SWEEP-1)', 'node scripts/check-pii-banner.mjs'],
  ['PII banner gate controls (RED+GREEN mutation)', 'node scripts/check-pii-banner.test.mjs'],
  // STALE-PHASING-NOTE-SWEEP-1 (2026-08-23). The documentation twin of the silent-green gate: a comment
  // that states a temporary condition and names its own exit ("only 5 of ~79 kernels ship fixtures
  // today ... Flip to --strict once every kernel has a fixture") is read as permanent fact forever,
  // because nobody re-reads a comment to check whether it expired. That one kept a coverage gate
  // lenient long after its stated reason had evaporated (629 of 629 by the time anyone looked —
  // KERNEL-CONTRACT-STRICT-1, PR #1493). This gate does not forbid phasing; it requires the note to
  // carry a DATE or a COMMAND so the next reader can re-evaluate instead of inheriting. Ratchet
  // baseline, hard-failing loader, counts only go down.
  ['Phasing-note ratchet (STALE-PHASING-NOTE-SWEEP-1)', 'node scripts/check-phasing-notes.mjs'],
  // Runs beside the gate, never after a failure would hide it. Layer 3 pins nine verbatim
  // legitimate uses of the same vocabulary ("currently throws later", "once every step above has
  // succeeded", "pending" as domain vocabulary) so a future loosening of the patterns reds HERE
  // instead of quietly turning the lint into noise that gets baselined away. Layer 4 is the row's
  // own known-answer check against the real kernel-contract comment. Run
  // `node scripts/check-phasing-notes.test.mjs` to see the whole layer list.
  ['Phasing-note gate controls (RED + GREEN + false-positive + known-answer)', 'node scripts/check-phasing-notes.test.mjs'],
  ['SSOT no dead npm commands (CONTRACT-DEADCMD-FIX-1)', 'node scripts/check-ssot-no-npm.mjs'],
  ['Retired mcp-toggle tombstone (§1.2, RETIREMENT-TOMBSTONE-GATES-1)', 'node scripts/check-retired-mcp-toggle.mjs'],
  ['Retired mcp-toggle tombstone controls (RED+GREEN mutation)', 'node scripts/check-retired-mcp-toggle.test.mjs'],
  // KERNEL-MISSING-INPUT-FAILCLOSED-GATE-1 (stage 1): ADVISORY by construction, the checker always exits 0.
  ['Kernel missing-input fail-closed sweep (stage 1 advisory, always exits 0)', 'node scripts/check-kernel-missing-input-failclosed.mjs'],
  // KERNEL-MISSING-INPUT-FAILCLOSED-GATE-2 (stage 2): BLOCKING. A fail-open pair outside the shrink-only baseline
  // (and every pair of a kernel absent from it) exits 1. Label says "Kernel" so --affected picks it for kernel diffs.
  ['Kernel missing-input fail-closed enforce (stage 2, blocking, shrink-only baseline)', 'node scripts/check-kernel-missing-input-failclosed.mjs --enforce scripts/kernel-missing-input-failclosed.baseline.json'],
  ['Kernel missing-input fail-closed controls (RED+GREEN planted kernels)', 'node scripts/check-kernel-missing-input-failclosed.selftest.mjs'],
  // OC-FAILOPEN-WU1: material-diff sweep, REPORT ONLY. Always exits 0, no baseline, never blocks.
  ['Kernel missing-input material-diff sweep (advisory, report only, always exits 0, no baseline)', 'node scripts/check-kernel-missing-input-failclosed.mjs --material'],
  // HEADROOM-LIB-1: distance to the nearest verdict change found on a declared grid. ADVISORY by construction:
  // the runner prints the base-point report, gates H1/H2/H3/H5/H6 and their planted controls, and always exits 0.
  ['Kernel headroom search (advisory, always exits 0)', 'node chaingraph/kernels/__headroom__/run-headroom.mjs --advisory'],
  // KERNEL-ERRATA-SCHEMA-1: kernel erratum source records. K1 witness holds, K3 predicate purity,
  // K5 append-only; the selftest plants a red and a green for each.
  ['Kernel errata K1/K3/K5 (witness, predicate purity, append-only)', 'node scripts/check-kernel-errata.mjs'],
  ['Kernel errata controls (RED+GREEN per gate)', 'node scripts/check-kernel-errata.selftest.mjs'],
  // KERNEL-ERRATA-GATE-1-RESUME-1: K2 no silent fix and K4 predicate width. Both checkers
  // are ADVISORY on PRs (always exit 0; making K2 blocking is a later row's flip).
  ['Kernel errata K2 no-silent-fix sweep (advisory, always exits 0)', 'node scripts/check-kernel-errata-k2.mjs'],
  ['Kernel errata K2 controls (RED+GREEN on real fix pairs)', 'node scripts/check-kernel-errata-k2.selftest.mjs'],
  ['Kernel errata K4 predicate-width property test (advisory, always exits 0)', 'node scripts/check-kernel-errata-k4.mjs'],
  ['Kernel errata K4 controls (too-narrow RED, too-wide counted)', 'node scripts/check-kernel-errata-k4.selftest.mjs'],
  // PAGE-KERNEL-PARITY-GATE-1 (stage 1): ADVISORY by construction, the checker always exits 0 (full estate about 50 s).
  ['Page-versus-kernel parity sweep (stage 1 advisory, always exits 0)', 'node scripts/check-page-kernel-parity.mjs'],
  ['Page-versus-kernel parity controls (RED+GREEN synthetic pages)', 'node scripts/check-page-kernel-parity.selftest.mjs'],
  // PAGE-BUILDARTIFACT-HASH-REFUSAL-1 (stage 1 advisory): the node-page artifact-build step
  // never throws on unhashable input. Throws and hashed-unhashable results are FINDINGS
  // (reported, exit 0); the ONLY hard red is the baseline ratchet - a page pinned in
  // scripts/page-hash-refusal-baseline.json carrying MORE findings than its pinned count.
  // --changed scopes the vm probe to node pages added or modified vs origin/main and falls
  // back to the full estate when the ref does not resolve; the estate baseline is written
  // by --write-baseline runs, deliberately, not by the gate.
  ['Node page hash-refusal probe (stage 1 advisory, PAGE-BUILDARTIFACT-HASH-REFUSAL-1)', 'node scripts/check-page-hash-refusal.mjs --changed origin/main'],
  ['Node page hash-refusal probe self-test controls (RED+GREEN planted pages, ratchet red)', 'node scripts/check-page-hash-refusal.mjs --self-test'],
  ['Retired ap2_version tombstone (§3.1/A3.2, RETIREMENT-TOMBSTONE-GATES-1)','node scripts/check-retired-ap2-version.mjs'],
  ['Retired ap2_version tombstone controls (RED+GREEN mutation)', 'node scripts/check-retired-ap2-version.test.mjs'],
  ['Credits registry coverage (vendored-code license gate)', 'node scripts/check-credits-coverage.mjs repo'],
  ['Credits page freshness (generated from registry)', 'node scripts/gen-credits.mjs repo --check'],
  // WAVE22-SCAFFOLD-MIRROR-FIX-1: the wave-22 page writer is now a gated writer.
  // RED unless every art-112..122 page either carries the estate registration
  // region (byte freshness = gen-webmcp-registrations.mjs --check) or is refused
  // LIVE by that writer with its reason on record; a page the writer would emit
  // post-alignment but that carries no region is the silent-stale class and REDs.
  ['Wave-22 page registration freshness (WAVE22-SCAFFOLD-MIRROR-FIX-1)', 'node scripts/gen-wave22-tools.mjs repo --check'],
  // VENDOR-DIGEST-GATE-1 (ESTATE-ATTACK-SURFACE SC-3, top-5 #5): the vendored crypto bytes that
  // decide whether forged proofs/cosignatures/seals VERIFY (the noble bn254/ed25519/secp256k1
  // bundles + the inlined noble ML-DSA/SLH-DSA blocks in _proof.mjs) had provenance comments but
  // NO digest gate — a skimmed green PR swapping curve code would slide through and generate.mjs
  // would propagate the swap to the live worker. The worker's check-vendor-fresh.mjs asserts
  // worker==SITE equality, so it ASSUMES this side; this gate is the site-side anchor: site bytes
  // ≡ sha256 pins in chaingraph/kernels/VENDORED.md (the anchor-suite VENDORED.md pattern,
  // replicated). Scope enumerates _noble-*.bundle.mjs LIVE, so a new noble bundle with no pin row
  // is itself red. Upgrade protocol in the table's header: same-PR pin edit, visible, never
  // impossible.
  ['Vendored crypto digest pins (VENDOR-DIGEST-GATE-1)', 'node scripts/check-vendored-digests.mjs'],
  ['Vendored crypto digest fixture proof (1-byte perturbation RED, SO #34c)', 'node scripts/check-vendored-digests.test.mjs'],
  ['MANIFEST name parity',         'node scripts/check-manifest-parity.mjs'],
  ['Manifest example/output-schema parity controls (advisory class, RED/GREEN pair, GATE-SELFTEST-META-1)', 'node scripts/check-manifest-parity.selftest.mjs'],
  ['Manifest schema (SSOT-SCHEMA-1)', 'node scripts/check-manifest-schema.mjs'],
  // OUTPUTSCHEMA-GAP-1: every live-node manifest either declares output_schema or sits under the
  // down-only baseline ceiling (scripts/output-schema-baseline.json); every declared output_schema
  // is re-validated against its node's fixture output_payloads on every run.
  ['MCP output-schema coverage (OUTPUTSCHEMA-GAP-1)', 'node scripts/check-output-schema-coverage.mjs'],
  ['MCP output-schema coverage controls (RED/GREEN fixtures, GATE-SELFTEST-META-1 pair)', 'node scripts/check-output-schema-coverage.test.mjs'],
  // MCP-INPUTSCHEMA-DESC-TRIM-1: served inputSchema property descriptions stay one sentence
  // (≤160 chars) and value lists live in `enum`, not prose — the MCP tool-bloat thread (#2036)
  // finds most tools/list token bloat originates in inputSchema. Down-only ratchet against
  // scripts/inputschema-desc-length-baseline.json; wired here so the gate actually runs.
  ['MCP inputSchema description length (MCP-INPUTSCHEMA-DESC-TRIM-1)', 'node scripts/check-inputschema-desc-length.mjs'],
  ['MCP inputSchema description length controls (synthetic RED/GREEN, GATE-SELFTEST-META-1 pair)', 'node scripts/check-inputschema-desc-length.test.mjs'],
  ['Node-manifest generator dry-run (MFSTGEN-1)', 'node scripts/generate-node-manifest.mjs --all --check'],
  // MANIFEST-OUTPUTSCHEMA-ALL-FIXTURES-1: the generator's output_schema derivation
  // self-test (RED proof: the single-sample schema rejects a null refusal fixture —
  // the #2964/#2974 merge-queue ejection class; GREEN: the all-fixture schema
  // validates every payload it derived from).
  ['Node-manifest generator output_schema self-test (RED/GREEN fixtures, GATE-SELFTEST-META-1 pair)', 'node scripts/generate-node-manifest.test.mjs'],
  // MANIFEST-SCHEMA-BACKFILL-1: derived input schemas carry
  // x_schema_provenance derived-from-kernel-reads <date>; any hand-edit to a
  // provenance-marked block drifts from a fresh derivation of the kernel's
  // measured reads and reds here (regenerate with gen-input-schemas.mjs --write).
  ['Input-schema backfill freshness (MANIFEST-SCHEMA-BACKFILL-1)', 'node scripts/gen-input-schemas.mjs --check'],
  ['Input-schema backfill controls (enum/unknown/defaults + mutation red, MANIFEST-SCHEMA-BACKFILL-1)', 'node scripts/gen-input-schemas.selftest.mjs'],
  // MANIFEST-EXAMPLES-ANNOTATIONS-1: the five self-description keys every neighbouring standard
  // requires (input_example / output_example / example_execution_hash / author / license) plus the
  // MCP 2026-07-28 tool annotations. Examples are VERBATIM fixture vector[0] copies pinned to that
  // vector's golden_hash — a manifest with no fixture carries no example at all, and a manifest
  // carrying one with no fixture behind it is HARD red here (⛔ never an invented example). The
  // corpus lands at ≤125 manifests per PR, so the coverage half is a down-only ratchet against
  // scripts/manifest-examples-baseline.json; drift is hard in every context, baseline or not.
  ['Manifest examples/annotations freshness (MANIFEST-EXAMPLES-ANNOTATIONS-1)', 'node scripts/gen-manifest-examples.mjs --check'],
  ['Manifest examples/annotations controls (fixture-copy/mutation RED + GREEN, SO #40b)', 'node scripts/gen-manifest-examples.mjs --self-test'],
  // MANIFEST-APPLY-1: desired-state --check over manifests/ (SPEC-MANIFEST-APPLY.md).
  ['Manifest desired-state drift (MANIFEST-APPLY-GATE-1)', 'node scripts/apply-manifests.mjs --check'],
  // FEED-TWINS-1 (2026-09-22): the RSS 2.0 change feed, rendered from PUBLIC
  // LOCAL SIGNALS ONLY (the merged tool manifest's last_updated + release-shaped
  // `v<digit>*` git tags; never scraped from HTML, never from the node graph,
  // never from board/). rss.xml escapes copy-hallmarks and the egress scans
  // (both HTML-only) — THIS gate is the only net over that surface, and the
  // self-test below is what proves the net can close (staleness RED/GREEN,
  // XML escaping, tag-glob filter). Shared derived artifact: COVERED id `rss`
  // in derived-artifacts.mjs, so freshness is advisory-on-PR / blocking-on-main
  // via the generic downgrade (the gate string above is that entry's `gate`
  // field verbatim) and the write half runs main-side in
  // derived-artifacts-regen.yml. No wall clock in the output — lastBuildDate is
  // the newest item date, so the generator is a byte-fixpoint of the committed
  // tree (the property the main-side auto-commit chain needs to converge).
  ['RSS change feed freshness (FEED-TWINS-1)', 'node scripts/gen-rss.mjs --check'],
  // RECEIPT-BUNDLE-PUBLISH-1: published receipt bundles. Command string matches
  // derived-artifacts.mjs COVERED id 'receipt-bundles' gate, so it is advisory on a
  // PR (the tree is written main-side, SO #35) and blocking on main.
  ['Receipt bundles freshness (RECEIPT-BUNDLE-PUBLISH-1)', 'node scripts/gen-receipt-bundles.mjs --check'],
  ['Receipt bundle attest subjects (SIGSTORE-BUNDLE-V03-EXPORT-6)', 'node scripts/receipt-bundle-attest-subjects.mjs'],
  ['RSS change feed controls (staleness RED/GREEN + tag-filter, SO #40b)', 'node scripts/gen-rss.mjs --self-test'],
  ['Evidence-profile manifest (EF-2)', 'node scripts/validate-evidence-profiles.mjs'],
  ['Chain domain taxonomy',        'node scripts/check-chain-domain.mjs'],
  // TOUCHTAX-DIFFSCOPE-1 (J19 §3.3): the shared line-level diff-scoping helper — one module,
  // wired into check-clause-digest.mjs, KERNEL-CITATION-CLASS-1 and jsdoc-checkjs alike (see
  // scripts/diff-scope.mjs's own header). Proven here once so the three consumers below don't
  // each need their own copy of the mutation-provable primitive proof.
  ['Diff-scope helper fixture proof (TOUCHTAX-DIFFSCOPE-1)', 'node scripts/diff-scope.test.mjs'],
  ['Cited clause digest (CLAUSE-DIGEST-GATE-1, SPEC.md §30)', 'node scripts/check-clause-digest.mjs'],
  ['Cited clause digest fixture proof', 'node scripts/check-clause-digest.test.mjs'],
  ['Kernel citation comments fixture proof (KERNEL-CITATION-CLASS-1, TOUCHTAX-DIFFSCOPE-1)', 'node chaingraph/kernels/lint-kernel-citation-comments.test.mjs'],
  ['Branch inventory reachability (AUTHORING-STANDARD §1)', 'node scripts/check-branch-inventory.mjs'],
  ['Branch inventory fixture proof (SO #40b pairing)', 'node scripts/check-branch-inventory.test.mjs'],
  // CONSUMES-EDGE-CHECK-1: the checker itself runs as the ADVISORY report-only
  // entry near the end of this file; its controls (scanner, equivalence classes,
  // mutation-adequacy RED fixture, both-direction declared-expectation surprises)
  // run here so they cannot rot unrun.
  ['Declared consumes-edge checker controls (RED fixture + expectations, CONSUMES-EDGE-CHECK-1)', 'node scripts/check-consumes-edges.test.mjs'],
  ['Flag-mirror doctrine (AUTHORING-STANDARD §2)', 'node scripts/check-flag-mirror.mjs'],
  ['Flag-mirror doctrine fixture proof (SO #40b pairing)', 'node scripts/check-flag-mirror.test.mjs'],
  ['Chain composer-url existence (CHAINURL-GATE-1)', 'node scripts/check-chain-composer-urls.mjs'],
  ['Chain handoff-register regression (CHAINNARRATIVE-CLARIFY-1)', 'node scripts/check-chain-handoff-register.mjs'],
  // CHAIN-CITATION-PROCESS-ORDER-1 (Tim directive 2026-08-22): check-chain-citation.mjs was
  // previously UNWIRED; this row wires the gate (citation half, CB-2) AND its process-order
  // extension (a chain whose title/description names a statutory process must declare a pinned
  // process_order or sequence_not_statutory:true; baseline-shielded legacy, counts only down).
  // Paired self-test wired as its own entry per GATE-SELFTEST-META-1/SO #40b.
  ['Chain citation + process-order declaration (CB-2, CHAIN-CITATION-PROCESS-ORDER-1)', 'node scripts/check-chain-citation.mjs'],
  ['Chain citation + process-order controls (RED+GREEN)', 'node scripts/check-chain-citation.test.mjs'],
  // GENERATOR-STATUS-FILTER-1: a chain step that resolves to a NON-LIVE node is a
  // LIVE INTEROP DEFECT — find_chain advertises the departed entry tool as callable
  // while the worker registers node tools live-only, so an agent following the
  // estate's own recipe gets -32602 Tool not found. Nothing checked this before:
  // a status flip never touches graph/chains/*.json (assembler blind), validate-chains
  // only checks that a step RESOLVES, and L1 is advisory-and-always-exits-0.
  // HARD here, and therefore hard in scripts-verify / required, which runs this whole
  // suite (SO #54 — naming the context rather than assuming "advisory locally").
  ['Chain step-status (GENERATOR-STATUS-FILTER-1)', 'node scripts/check-chain-step-status.mjs'],
  ['Chain step-status controls (RED+GREEN)', 'node scripts/check-chain-step-status.test.mjs'],
  ['Node status lens controls (GENERATOR-STATUS-FILTER-1)', 'node scripts/_node-status.test.mjs'],
  ['Hub freshness (chains↔hub)',   'node scripts/gen-chain-index.mjs --check'],
  // WEBMCP-GEN-FROM-MANIFEST-1: the WebMCP registration is a derived artifact.
  // --check rebuilds every marker-delimited block from its manifest and reds any
  // hand-edit (byte drift) or coverage regression (emittable page with no block).
  // The emitted shape re-verifies the schema-read sweep gate LIVE per candidate,
  // so a schema that drifts after landing turns the freshness gate red too.
  ['WebMCP registration freshness (WEBMCP-GEN-FROM-MANIFEST-1)', 'node scripts/gen-webmcp-registrations.mjs --check'],
  ['WebMCP registration generator controls (RED+GREEN)', 'node scripts/gen-webmcp-registrations.mjs --self-test'],
  // WEBMCP-MANIFEST-1: /.well-known/webmcp.json directory manifest. The gate
  // string is derived-artifacts.mjs COVERED id 'webmcp-manifest''s own `gate`,
  // so the generic ADVISORY_ON_PR categorisation downgrades it on a PR (the
  // file is a SO #35 single-writer artifact written main-side) while it stays
  // BLOCKING on main.
  ['WebMCP directory manifest freshness (WEBMCP-MANIFEST-1)', 'node scripts/gen-webmcp-registrations.mjs --manifest --check'],
  // Same gate family as the worker's check-tool-names (CONTRACT §A4.1): 600+
  // registration names in one browser namespace must never collide with each
  // other or with the worker's live mcp_names.
  ['WebMCP name uniqueness (check-tool-names family)', 'node scripts/check-webmcp-name-uniqueness.mjs'],
  ['WebMCP name uniqueness controls (RED+GREEN)', 'node scripts/check-webmcp-name-uniqueness.mjs --self-test'],
  // WEBMCP-DOCCONTEXT-REGEN-1: the WebMCP API-surface ratchet. The spec draft of
  // 2026-07-21 moved the getter to document.modelContext and Chrome 150
  // deprecates the navigator alias, so the ONLY sanctioned navigator.modelContext
  // occurrence in live script is the generator-emitted feature-detect fallback
  // arm. This sweep reds any other use in tools/, guides/, chaingraph/,
  // index.html and ledger/ (comments, string literals and displayed teaching
  // snippets are prose naming the API, not API usage).
  ['WebMCP API surface (bare navigator.modelContext sweep, WEBMCP-DOCCONTEXT-REGEN-1)', 'node scripts/check-webmcp-snippet.mjs --api-surface'],
  ['WebMCP snippet gate controls (RED+GREEN)', 'node scripts/check-webmcp-snippet.mjs --self-test'],
  // WEBMCP-SPEC-ALIGN-1: the 13 Nov 2026 WebMCP CG draft alignment gate. Over
  // every tracked HTML page: no navigator.modelContext, every registerTool call
  // promise-handled, name <=128 chars in ^[A-Za-z0-9_.-]+$, and only the four
  // spec annotation booleans. Generator-owned regions are always hard gated;
  // hand-registered pages are tolerated only inside the shrink-only baseline
  // scripts/webmcp-spec-baseline.json (7 hand pages plus one chain page whose
  // shard is outside the generator's live population, all measured at this base).
  ['WebMCP registration spec alignment (WEBMCP-SPEC-ALIGN-1)', 'node scripts/check-webmcp-spec.mjs'],
  ['WebMCP spec gate controls (RED A/B/C/D + GREEN, SO #34c pairing)', 'node scripts/check-webmcp-spec.mjs --self-test'],
  // TOOLPAGE-ASK-AGENT-1 (AGENT-REACH-BUILD-SPEC 3.6): the ask-your-agent block
  // is a derived artifact. --check rebuilds every marker-delimited block from
  // its manifest and reds any hand-edit (byte drift), duplication, tool-name
  // mismatch vs the node's mcp_name, or coverage regression.
  ['Ask-agent block freshness (TOOLPAGE-ASK-AGENT-1)', 'node scripts/check-ask-agent-block.mjs'],
  ['Ask-agent block controls (RED+GREEN)', 'node scripts/check-ask-agent-block.mjs --self-test'],
  // TOOLPAGE-A11Y-1 (AGENT-REACH-BUILD-SPEC §2 wave 2): every generated node page's
  // accessibility tree is manifest-derived — aria-label === inputSchema property on
  // every static form control, exactly one role="status" live region announcing
  // execution_hash + verdict, no duplicate accessible names, byte-fresh region,
  // <meta name="ai-tool">, role="main" landmark; down-only baseline ratchet.
  ['Node page accessibility tree (TOOLPAGE-A11Y-1)', 'node scripts/check-a11y-tree.mjs'],
  ['Node page accessibility tree controls (RED+GREEN)', 'node scripts/check-a11y-tree.mjs --self-test'],
  // MAIN-ONLY-PATHS-GATE-1: a PR may not carry a file only main's derived regen writes (SSOT
  // scripts/derived-artifacts.mjs COVERED; derived-artifacts-regen.yml is the single writer, SO #35).
  // HARD on pull_request and locally; not run on merge_group / push:main, which carry the regen's commits.
  ['Main-only derived paths (MAIN-ONLY-PATHS-GATE-1)', 'node scripts/check-main-only-paths.mjs'],
  ['Main-only derived paths controls (RED+GREEN, GATE-SELFTEST-META-1 pair)', 'node scripts/check-main-only-paths.mjs --self-test'],
  // COVERED-DELTA-IMPACT-1: fixtures for the advisory COVERED-delta impact report (#3208 / #3282 shapes).
  ['COVERED delta impact controls (RED+GREEN, COVERED-DELTA-IMPACT-1)', 'node scripts/check-covered-delta-impact.mjs --self-test'],
  // VINTAGE-TABLE-1: gates V1 (declared literal equals the dated table), V2 (kernels sharing a
  // fact and vintage agree) and V4 (every source digest resolves in the clause snapshot registry).
  ['Vintage table V1/V2/V4 (VINTAGE-TABLE-1)', 'node chaingraph/kernels/__vintages__/check-vintages.mjs'],
  ['Vintage table controls (RED+GREEN, GATE-SELFTEST-META-1 pair)', 'node chaingraph/kernels/__vintages__/check-vintages.mjs --self-test'],
  // VINTAGE-CALENDAR-1: the public calendar page renders from the table through its
  // writer; --check byte-compares the page against a fresh render (pure function, no
  // wall clock), so a table edit without a page regen reds here and on main. The
  // page itself is PR-carried: it is deliberately NOT a derived-artifacts COVERED
  // artifact (a whole-file COVERED page is main-only and its birth PR could not
  // carry it), and its count sentinels are registered in counts.mjs but the page is
  // not in verify-counts.mjs's scan list (a counts-declared page classifies
  // count-sentinel in check-main-only-paths.mjs, which refuses adding one in a PR).
  ['Vintage calendar page freshness (VINTAGE-CALENDAR-1)', 'node scripts/gen-vintage-calendar.mjs --check'],
  ['Vintage calendar page controls (RED+GREEN, GATE-SELFTEST-META-1 pair)', 'node scripts/gen-vintage-calendar.mjs --self-test'],
  // ADVISORY hostile-input census of kernels this diff adds or changes (always exits 0).
  ['Kernel hostile-input census (ADVISORY)', 'node scripts/check-kernel-hostile-census.mjs'],
  ['Kernel hostile-input census controls (RED+GREEN)', 'node scripts/check-kernel-hostile-census.mjs --self-test'],
  // BigInt never-throw probe; BLOCKING for new-node kernels, edited kernels no worse than main.
  ['Kernel BigInt never-throw (new node blocking)', 'node scripts/check-kernel-bigint-newnode.mjs'],
  ['Kernel BigInt never-throw controls (RED+GREEN)', 'node scripts/check-kernel-bigint-newnode.mjs --self-test'],
  // COMPOSER-PLAN-AND-ROOT-WEBMCP-1: parity gate A (in-repo SSOT recompute of every
  // chain plan hash vs the committed derived set + page-literal sample) and parity
  // gate B fixtures (session-receipt Merkle; the site-side routine test is
  // session-root-parity.test.mjs, the worker side runs in the worker repo's tests).
  ['Chain plan parity (COMPOSER-PLAN-AND-ROOT-WEBMCP-1)', 'node scripts/check-chain-plan-parity.mjs'],
  ['Chain plan parity fixture proof (COMPOSER-PLAN-AND-ROOT-WEBMCP-1)', 'node scripts/check-chain-plan-parity.test.mjs'],
  ['Session-root fixture freshness (COMPOSER-PLAN-AND-ROOT-WEBMCP-1)', 'node scripts/gen-session-root-fixtures.mjs --check'],
  ['Session-root parity controls, site side (COMPOSER-PLAN-AND-ROOT-WEBMCP-1)', 'node scripts/session-root-parity.test.mjs'],
  ['OCG conformance roster self-claim (OCG-CONFROSTER-BUILD-1)', 'node scripts/gen-ocg-conformance-roster.mjs --check'],
  // CONFCORPUS-GATE-1: the public receipt-conformance corpus went red on main for three
  // weeks (#1598 updated the art-09 vector input without regenerating the manifest) because
  // nothing read vectors/manifest.json. This gate makes that state unshippable: all four
  // declared checks per vector, via the one canonicalizer. Provenance (kernel still
  // produces the committed output) is ocg-conformance/derive-vector.mjs <id> --check.
  ['OCG receipt-conformance corpus hashes (CONFCORPUS-GATE-1)', 'node scripts/check-conformance-vectors.mjs --quiet'],
  ['OCG receipt-conformance corpus gate self-test (CONFCORPUS-GATE-1 RED+GREEN)', 'node scripts/check-conformance-vectors.test.mjs'],
  // SCITT-SELFTEST-WIRE-1 (2026-09-28): scripts/export-scitt.mjs ships its own
  // RED+GREEN suite — COSE_Sign1 round-trips (ES256, Ed25519), the RFC 9162
  // inclusion-proof walk and RFC 9942 vds/vdp header parsing, each paired with a
  // tampered-input rejection — and until this row nothing ran it. Hard in every
  // context: the subcommand reads nothing outside the exporter's own in-memory
  // fixtures, writes no files, and finishes in about 0.4 s. It is also a named
  // step in deploy-to-dreamhost.yml (push-to-main only), so axis 3 of
  // check-workflow-gate-parity.mjs is satisfied by wiring, not by a declaration.
  ['SCITT exporter selftest (RED+GREEN built in)', 'node scripts/export-scitt.mjs selftest'],
  // TRUST-SIGNALS-WELLKNOWN-1 (2026-09-28): the /.well-known/trust-signals.json
  // digest. The freshness half's command string is byte-identical to
  // derived-artifacts.mjs COVERED id 'trust-signals', so the generic
  // ADVISORY_ON_PR categorisation downgrades it on a PR (the file is
  // single-writer on main, SO #35) and it stays blocking on main. The schema +
  // commit-anchor check is a separate HARD gate in every context: a PR ships
  // the digest and can always satisfy schema validation; only its commit-anchor
  // leg self-downgrades on a PR (the split lives inside the checker).
  ['Trust-signals digest freshness (single-writer main regen, TRUST-SIGNALS-WELLKNOWN-1)', 'node scripts/gen-trust-signals.mjs --check'],
  ['Trust-signals digest schema + commit anchor (TRUST-SIGNALS-WELLKNOWN-1)', 'node scripts/check-trust-signals.mjs'],
  ['Trust-signals gate controls (validator RED/GREEN + anchor quadrants, GATE-SELFTEST-META-1 pair)', 'node scripts/check-trust-signals.test.mjs'],
  // VERIFYBINDING-DIGEST-DEFAULT-1 (2026-11-12): the PUBLISHED KERNEL-DIGEST LIST freshness
  // gate, same single-writer shape as trust-signals above: derived-artifacts.mjs COVERED id
  // 'kernel-digests' puts it in advisoryGates(), so the ADVISORY_ON_PR categorisation
  // downgrades it on a PR checkout (the file is absent there until main's regen writes it,
  // prAbsentOk) and it stays blocking on main. This GATES row is also what the generator
  // coverage meta-gate (SSOT-GATES-1 §G2.5) requires: a --check generator must be wired here.
  ['Published kernel-digest list freshness (single-writer main regen, VERIFYBINDING-DIGEST-DEFAULT-1)', 'node scripts/gen-kernel-digests.mjs --check'],
  ['Tie-out kernel-digest snapshots freshness (single-writer main regen, WAVE0-I60-GEN-TIEOUT-1)', 'node scripts/gen-tieout-digests.mjs --check'],
  ['Replay house line freshness (single-writer main regen, REPLAY-HOUSE-SIGN-1)', 'node scripts/gen-replay-house-line.mjs --check'],
  ['Replay house line controls (REPLAY-HOUSE-SIGN-1)', 'node scripts/replay-house-line.selftest.mjs'],
  ['Replay witness roll freshness (single-writer main regen, REPLAY-COLLECT-1)', 'node scripts/collect-replay-witnesses.mjs --check'],
  ['Replay witness collector controls (REPLAY-COLLECT-1)', 'node scripts/collect-replay-witnesses.selftest.mjs'],
  // REPLAY-ROLL-SURFACE-1: the generated witness-roll section on the determinism
  // explainer. COVERED id 'replay-roll-surface' (advisory-on-PR, blocking-on-main via
  // the exact-string downgrade); the command string must stay byte-identical to the
  // COVERED gate or the downgrade misses it. The wiring is also the generator
  // coverage meta-gate's requirement (SSOT-GATES-1 §G2.5): a --check generator must
  // be wired here.
  ['Replay roll surface freshness (single-writer main regen, REPLAY-ROLL-SURFACE-1)', 'node scripts/gen-replay-roll-surface.mjs --check'],
  ['Replay roll surface controls (REPLAY-ROLL-SURFACE-1)', 'node scripts/gen-replay-roll-surface.selftest.mjs'],
  ['OCG integrator profile freshness (OCG-INTEGRATOR-PROFILE-1)', 'node scripts/gen-integrator-profile.mjs --check'],
  ['Chain-builder catalog freshness (CHAINBUILDER-CATALOG-GEN-1)', 'node scripts/gen-chainbuilder-catalog.mjs --check'],
  ['Hub node-card coverage (HUB-GEN-1)', 'node scripts/gen-chaingraph-hub.mjs --check'],
  ['Guides index coverage (GUIDES-INDEX-GEN-1)', 'node scripts/gen-guides-index.mjs --check'],
  // INFRA-PAGE-1: the page registry is derived, so a built surface cannot drift
  // off the map again. The registry gate is PR-side HARD (a missing/out-of-enum
  // category meta is a content defect the PR must fix, like a new island); its
  // --selftest is the GATE-SELFTEST-META-1 paired red-proof. infrastructure.html
  // freshness rides the COVERED 'infrastructure-page' entry (advisory on PR,
  // blocking on main) via the gen-infrastructure-page --check string below.
  ['Infrastructure registry freshness (INFRA-PAGE-1)', 'node scripts/gen-infra-registry.mjs --check'],
  ['Infrastructure registry gate (INFRA-PAGE-1)', 'node scripts/check-infra-registry.mjs'],
  ['Infrastructure registry gate controls (RED-then-GREEN, INFRA-PAGE-1)', 'node scripts/check-infra-registry.selftest.mjs'],
  // REGEN-WT-SCOPE-POISON-1 (2026-09-19): a regen inside the shared clone (which
  // hosts repo/.wt/ with 195 worktrees) walked the scaffolding as published pages
  // — infra-registry 203 → 17258 rows, +240K lines. Cold scratch-tree fixtures
  // pin the .wt//.git exclusion on every repo-root tree-walking generator; the
  // --self-test entry is the GATE-SELFTEST-META-1 paired red-proof (replays the
  // pre-fix discovery and asserts the probes trip there).
  ['Generator walker scope fixtures (REGEN-WT-SCOPE-POISON-1)', 'node scripts/check-gen-walker-scope.mjs'],
  ['Generator walker scope checker controls (RED/GREEN, GATE-SELFTEST-META-1 pair)', 'node scripts/check-gen-walker-scope.mjs --self-test'],
  ['Infrastructure page freshness (INFRA-PAGE-1)', 'node scripts/gen-infrastructure-page.mjs --check'],
  // HUB-FOR-HUBS-1: the guide-cluster catalog split out of infrastructure.html.
  // Freshness rides the COVERED 'hub-for-hubs-page' entry like its sibling above.
  ['Hubs-for-hubs page freshness (HUB-FOR-HUBS-1)', 'node scripts/gen-hub-for-hubs-page.mjs --check'],
  ['llms-full.txt freshness (§M2.3)', 'node scripts/gen-llms-full.mjs --check'],
  // PAGE-MD-TWINS-1 (AGENT-REACH-BUILD-SPEC §2): markdown twin freshness. The
  // gate string is derived-artifacts.mjs COVERED id 'page-md-twins' own `gate`,
  // so the generic ADVISORY_ON_PR categorisation downgrades it on a PR (the
  // twins and their <link rel=alternate> head tags are SO #35 single-writer
  // artifacts written main-side) while it stays BLOCKING on main.
  ['Markdown twin freshness (PAGE-MD-TWINS-1)', 'node scripts/gen-page-md-twins.mjs --check'],
  // OBLIGATION-PAGE-1: obligation map gate O6 — the generated md twin's Not
  // covered block equals the coverage file's out_of_scope list. In-gate
  // isMainContext() split (the MAINONLY-REMOVAL-ADVISORY-ON-PR-1 pattern):
  // twin-staleness findings are advisory on a PR (the twin is SO #35
  // single-writer output a PR must not commit) and HARD on main and on
  // merge_group, where the gate overlay-reads the assembled tree's fresh twins
  // (a DERIVED_ROOT_GATES member in derived-artifacts.mjs).
  ['Obligation page agreement (O6, OBLIGATION-PAGE-1)', 'node scripts/check-obligation-page.mjs'],
  ['Obligation page gate controls (RED/GREEN, GATE-SELFTEST-META-1 pair)', 'node scripts/check-obligation-page.selftest.mjs'],
  // OBLIGATION-BACKFILL-1 (PR #3142): obligation map gates O1 (well-formed
  // lists), O2 (coverage vectors are real), O3 (nothing outside the shrinking
  // gap baseline) and O4 (cited digests are listed or baselined). Reads only
  // tracked repo sidecars and fixtures; no network, no CI-only input. Its
  // inputs chaingraph/obligations/** are in the scripts-verify relevance list
  // (scripts/ci-paths.json), so a coverage-only PR still runs the full
  // preflight that carries this gate.
  ['Obligation coverage O1/O2/O3/O4 (OBLIGATION-BACKFILL-1)', 'node scripts/check-obligation-coverage.mjs'],
  ['Obligation coverage gate controls (RED/GREEN, GATE-SELFTEST-META-1 pair)', 'node scripts/check-obligation-coverage.selftest.mjs'],
  // AI-CATALOG-1 (AGENT-REACH-BUILD-SPEC §3.2): both well-known catalogs from one
  // generator. Freshness is advisory on a PR via the generic ADVISORY_ON_PR
  // categorisation (derived-artifacts.mjs COVERED ids ai-catalog + api-catalog):
  // the artifacts are single-writer (SO #35), written by derived-artifacts-regen.yml
  // on main, so absence on a fresh PR checkout is expected and REDs only the
  // advisory gate. Schema/linkset validation of the files themselves rides the
  // existing 'SSOT schema-validate' gate above (blocking, both contexts).
  ['Well-known catalog freshness (AI-CATALOG-1)', 'node scripts/gen-wellknown-catalogs.mjs --check'],
  ['Well-known catalog refuses a broken skills index (RED + GREEN)', 'node scripts/gen-wellknown-skills-index.test.mjs'],
  // A2A-CARD-SIGN-1 (AGENT-REACH-BUILD-SPEC §3.8): the committed A2A Signed Agent
  // Card verifies with WebCrypto against the published /.well-known/jwks.json.
  // BLOCKING in both contexts (unlike the generator freshness gates above): the
  // card is committed, not regen-on-main (private-key EXCLUDED entry in
  // derived-artifacts.mjs), so this gate is the drift guard — any card edit
  // without a local re-sign (scripts/sign-agent-card.mjs) must RED the push.
  ['Agent card signature (A2A-CARD-SIGN-1)', 'node scripts/check-agent-card-sig.mjs'],
  // Paired red-proof (SO #40b / GATE-SELFTEST-META-1): the --self-test mode flips
  // one real card byte and asserts the WebCrypto verify FAILS, then re-verifies the
  // untampered card — the gate is proven to read the bytes, not rubber-stamp.
  ['Agent card signature fixture proof (RED+GREEN, GATE-SELFTEST-META-1 pair)', 'node scripts/check-agent-card-sig.mjs --self-test'],
  // WEBMCP-SIGNED-SNAPSHOT-1: the locally signed, dated WebMCP tool-surface snapshot
  // (.well-known/webmcp-signed.json, typ webmcp-snapshot+jws). RED only on integrity
  // (bad signature / wrong typ / malformed); absence, age and drift are advisory.
  ['WebMCP signed snapshot (WEBMCP-SIGNED-SNAPSHOT-1)', 'node scripts/check-webmcp-signed-snapshot.mjs'],
  ['WebMCP signed snapshot fixture proof (RED+GREEN, GATE-SELFTEST-META-1 pair)', 'node scripts/check-webmcp-signed-snapshot.mjs --self-test'],
  // WEBMCP-SIGNED-EXPIRY-1: the snapshot now carries expires (generated_at + 30d) and a
  // monotonic version. Hard on main/merge_group when the published snapshot sits inside
  // the 7-day renewal window (or is expired), so the expiry cannot lapse silently;
  // advisory on PRs — the branch cannot re-sign (the key never leaves the key-holding
  // desk; derived-artifacts.mjs EXCLUDED entry). The split lives INSIDE the gate
  // (isMainContext()), mirroring check-kernel-coverage.mjs. A snapshot with no expires
  // (pre-EXPIRY legacy) has nothing to lapse: reported, never failing, everywhere.
  ['WebMCP snapshot expiry freshness (WEBMCP-SIGNED-EXPIRY-1, hard on main)', 'node scripts/check-webmcp-snapshot-fresh.mjs'],
  ['WebMCP snapshot expiry fixture proof (RED/GREEN, WEBMCP-SIGNED-EXPIRY-1)', 'node scripts/check-webmcp-snapshot-fresh.mjs --self-test'],
  // MCPCARD-SCHEMA-1: the hand-maintained MCP server card conforms to the
  // authored schema (chaingraph/standard/mcp-server-card.schema.json), its
  // tool_count equals the counts-engine mcp.live value, and the served schema
  // twin is byte-identical. Blocking — the card is hand-maintained, so this
  // gate is its only drift guard (same shape as the agent-card gate above).
  ['Server card schema conformance (MCPCARD-SCHEMA-1)', 'node scripts/check-server-card-schema.mjs'],
  // Paired red-proof (SO #40b / GATE-SELFTEST-META-1): mutates card copies in
  // a temp dir and asserts every tamper class REDS, then re-verifies the real
  // card GREEN — the gate is proven to read the bytes, not rubber-stamp.
  ['Server card conformance fixture proof (RED+GREEN, GATE-SELFTEST-META-1 pair)', 'node scripts/check-server-card-schema.mjs --self-test'],
  // WEBMCP-FEEDBACK-SCHEMA-1: the agent-feedback v0 schema twin
  // (.well-known/agent-feedback.schema.json) is structurally validated
  // always; the descriptor (.well-known/agent-feedback.json) validates
  // against the twin when present (it lands with WEBMCP-FEEDBACK-DESCRIPTOR-1
  // after the worker route). The gate folds copy-hallmark enforcement for
  // this .well-known JSON prose INTO itself (AF-8: check-copy-hallmarks
  // scans HTML + chaingraph.json only). Blocking — hand-authored surface,
  // this gate is its only drift guard.
  ['Agent feedback twin + descriptor gate (WEBMCP-FEEDBACK-SCHEMA-1)', 'node scripts/check-agent-feedback-descriptor.mjs'],
  // Paired mutation control (GATE-SELFTEST-META-1, AF-12): mutates twin
  // copies in a temp dir and asserts every tamper class REDS, plus the
  // descriptor GREEN/RED classes and the pre-stable unknown-member
  // MUST-ignore positive control.
  ['Agent feedback gate controls (RED mutations, GATE-SELFTEST-META-1 pair)', 'node scripts/check-agent-feedback-descriptor.mjs --self-test'],
  ['llms.txt estate map freshness', 'node scripts/gen-estate-map.mjs --check'],
  ['start.html search index freshness', 'node scripts/gen-start-index.mjs --check'],
  ['sitemap.xml freshness (DISCOVER-1)', 'node scripts/regen-sitemap.mjs --check'],
  ['sitemap.html freshness (SITEMAP-1)', 'node scripts/gen-sitemap-html.mjs --check'],
  // REGISTRY-LINEAGE-TILES-BUILD-1 hit a persistent HTTP 429 from seasalp.glasklar.is
  // (2026-08-18, unrecognized-domain shared bucket — see SIGSUM-BUDGET-COUNTER-1) and
  // checked off BLOCKED with nothing published. REGISTRY-LINEAGE-RETRY-1 (2026-08-20)
  // wired the domain-bound Sigsum submit token into the register-sigsum.mjs invocation,
  // fixed a WORKSPACE_ROOT bug that broke the research/ key paths from a worktree, added
  // a skip-if-unchanged guard, and re-ran successfully (HTTP 202, leaf_index 61275).
  // registry/lineage/** is NOT registered in scripts/derived-artifacts.mjs — see EXCLUDED
  // there: the C2SP tlog-tiles layout writes a new filename on every record append (old
  // partial tiles are left in place by design), which is incompatible with that file's
  // fixed literal `artifacts` list and the regen workflow's whole-tree anti-escape guard.
  // This --check gate (read-only recompute-and-verify) is the safe, standing freshness
  // check; publishing new records stays a manual/generated run, same as this one.
  // LINEAGE-PR-SIDE-RETIRE-1 (2026-10-22): publishing is now MAIN's regen's job —
  // derived-artifacts-regen.yml has been the LIVE writer of registry/lineage/** since
  // 2026-10-14 (ainumbers-spec-sync[bot] commits d876fe52, 00a596ba, 4be6747a,
  // 9746b4e9, 6070463a, 543db5b2), and a node PR's own append is what made every node
  // PR serial (median 4.6h vs 1.2h, 2026-10-22 measurement). The PR-side advisory split
  // lives IN THE SCRIPT (the PROVE-BASELINE-SINGLE-WRITER-1 disposition pattern, copied
  // not reinvented): on a pull_request whose diff touches nothing under
  // registry/lineage/, registry/absence/ or chaingraph/kernels/registry-lineage-records.json,
  // a --check failure prints its full output plus one advisory line and exits 0 — reported,
  // never red; on main, on merge_group with the assembled DERIVED_ROOT, on any
  // undeterminable context, and on any diff that DOES touch those files, it stays BLOCKING
  // exactly as before. The command string is unchanged (gate id stable, parity green);
  // preflight therefore still shows this gate HARD — the advisory exit happens in-script.
  // Self-test: gen-registry-lineage.test.mjs section 6 (five scenarios, RED control).
  ['F3 registry lineage log freshness (REGISTRY-LINEAGE-RETRY-1; advisory in-script on a lineage-clean PR — LINEAGE-PR-SIDE-RETIRE-1)', 'node scripts/gen-registry-lineage.mjs --check'],
  // REGISTRY-ERRATA-TILES-BUILD-1: wired here (satisfies check-generator-coverage.mjs's
  // hard "every --check generator must be invoked by preflight.mjs" rule) but the row
  // itself checked off BLOCKED — the F1 errata log's Sigsum anchoring step (mandatory per
  // BUILD-SPEC §2.1) hit the SAME persistent HTTP 429 from seasalp.glasklar.is that
  // blocked REGISTRY-LINEAGE-TILES-BUILD-1 on 2026-08-18, so NOTHING was ever written to
  // registry/errata/ (§2.1: publish nothing if that step did not complete).
  // REGISTRY-ERRATA-RETRY-1 (2026-08-21) re-ran the generator once the domain-bound
  // Sigsum submit token + SIGSUM-BUDGET-COUNTER-1 landed. See derived-artifacts.mjs
  // registration status alongside this gate for whether output now exists on disk.
  ['F1 registry errata log freshness (REGISTRY-ERRATA-RETRY-1)', 'node scripts/gen-registry-errata.mjs --check'],
  // KERNEL-ERRATA-READER-1 (2026-11-16): the page-load errata snapshot the verify pages
  // arm (chaingraph/errata/errata-snapshot.mjs + the generated regions on errata.html and
  // chaingraph/receipt-bundle-verify.html). Wired here per the house pattern for --check
  // generators (satisfies check-generator-coverage.mjs); its CI route is the workflows
  // that run the full preflight, and its COVERED entry in derived-artifacts.mjs makes the
  // main-side regen the single writer of those three surfaces after merge.
  ['Kernel errata snapshot freshness (KERNEL-ERRATA-READER-1)', 'node scripts/gen-errata-snapshot.mjs --check'],
  // REGISTRY-ABSENCE-TREE-BUILD-1: the F2 absence lane. --check = tree.json freshness
  // (recomputed from registry/kernel/*, SO #34) PLUS the lineage binding (the lineage log's
  // ainumbers-absence-tree-v1 entry must equal the recomputed root + key count, BUILD-SPEC
  // §4.4). The binding half goes red BY DESIGN when a node registration grows the key set
  // without a lineage append — the two-command remedy is printed with the failure (same
  // red-until-anchored philosophy as the node-registration gap gate; the lineage publish is
  // manual/generated by design, see the EXCLUDED entry in derived-artifacts.mjs).
  // LINEAGE-PR-SIDE-RETIRE-1 (2026-10-22): the binding red no longer rides a node PR —
  // main's regen (derived-artifacts-regen.yml, live since 2026-10-14) appends the record
  // and publishes after merge, so a lineage-clean pull_request is no longer required to
  // satisfy this gate in-branch. preflight's own classification is unchanged (this command
  // is COVERED id 'registry-absence-tree', advisory on a PR via the generic
  // ADVISORY_ON_PR rule, blocking on main and on merge_group with DERIVED_ROOT); the
  // PR-side BLOCKING half moved to unwired-gates.yml, which now runs this check through
  // the sanctioned run-gate.mjs wrapper (advisory only on a pull_request whose diff
  // touches no lineage file, and only when check-regen-repairable proves main's regen
  // erases the drift) — its raw blocking invocation and its DECLARED_DIVERGENCES entry
  // stay live for main and for lineage-touching PRs. Gate id and command unchanged.
  ['F2 absence-tree freshness + lineage binding (REGISTRY-ABSENCE-TREE-BUILD-1; unwired-gates leg advisory on a lineage-clean PR — LINEAGE-PR-SIDE-RETIRE-1)', 'node scripts/gen-registry-absence-tree.mjs --check'],
  // The proof pipeline itself: every existence + every gap non-existence proof over the real
  // F2 key set verified against ics23-verify.mjs's pinned AINUMBERS_SIMPLE_SPEC, plus the
  // caller-supplied-spec rejection (BUILD-SPEC §4.3 pinning rule), the adjacency mutation
  // (valid but non-adjacent proofs rejected as non-existence) and the empty/single-leaf
  // failing states (SO #34c). Controls need a runner or they are a control that never fires.
  ['Absence-tree proof pipeline controls (REGISTRY-ABSENCE-TREE-BUILD-1)', 'node scripts/gen-registry-absence-tree.test.mjs'],
  ['EUC register entries freshness (EUC-SITE-1)', 'node scripts/gen-euc-register.mjs --check'],
  // GENERATOR-STATUS-FILTER-1: the write path now PRUNES the stale entries it owns,
  // so the drift the gate above reports is finally repairable by main's writer —
  // the premise scripts/check-regen-repairable.mjs tests. Six prune controls
  // (real event / idempotent / CAP RED / confirm-prune / NOT-MINE / unchanged)
  // need a runner or they are a control that never fires.
  ['EUC register prune controls (GENERATOR-STATUS-FILTER-1)', 'node scripts/gen-euc-register.test.mjs'],
  ['EUC register page freshness (EUC-SITE-1)', 'node scripts/gen-euc-register-page.mjs --check'],
  // EVREG-1: the claim-level evidence register. This command string is the COVERED
  // id 'evidence-register' gate in derived-artifacts.mjs — the generic
  // ADVISORY_ON_PR categorisation downgrades it to advisory on a PR and it stays
  // blocking on main, like every shared derived artifact. Policy legs (field
  // completeness, as_of/review_by sanity, snapshot hash, reviews-only-forward
  // ratchet) ride the same entry — a stale review is main-blocking by design.
  ['Evidence register (EVREG-1)', 'node scripts/check-evidence-register.mjs'],
  // GATE-SELFTEST-META-1 pairing: the register gate's own mutation controls
  // (every verdict class driven RED in memory, plus the ratchet-baseline
  // hard-fail states). Wired live so the pairing actually runs every push.
  ['Evidence register controls (EVREG-1 pairing)', 'node scripts/check-evidence-register.test.mjs'],
  ['Clause edge report freshness (CLAUSE-EDGE-TYPES-1)', 'node scripts/gen-clause-edge-report.mjs --check'],
  ['Clause edge report page freshness (CLAUSE-EDGE-TYPES-1)', 'node scripts/gen-clause-edge-report-page.mjs --check'],
  ['Agentic payments map freshness (AGENTIC-PAY-COOKBOOK-EXPLAINER-1)', 'node scripts/gen-agentic-payments-map.mjs --check'],
  ['OKF bundle freshness (chaingraph/okf)', 'node chaingraph/generate-okf.mjs --check'],
  ['Kernel VM page freshness',      'node chaingraph/vm/scripts/gen-kernel-vm-html.mjs --check'],
  ['Kernel VM widget freshness',    'node chaingraph/vm/scripts/gen-kernel-vm-widget.mjs --check'],
  ['Kernel VM explainer freshness', 'node chaingraph/vm/scripts/gen-kernel-vm-explainer.mjs --check'],
  ['OpenAPI freshness',             'node scripts/gen-openapi.mjs --check'],
  ['SSOT schema-validate',         'node chaingraph/standard/schema-validate.mjs'],
  ['SSOT version-consistency',     'node chaingraph/standard/spec-version-consistency.mjs'],
  ['SSOT gate-coverage',           'node chaingraph/standard/spec-gate-coverage.mjs'],
  ['SSOT catalog-parity (no orphans)', 'node scripts/check-catalog-parity.mjs'],
  ['SSOT spec-page parity',        'node chaingraph/standard/spec-page-parity.mjs'],
  ['SSOT spec-page subsections',   'node chaingraph/standard/spec-page-subsection-parity.mjs'],
  // TIEOUT-SPAN-SCHEMA-1: the ocg-document-span@1 sidecar profile (document-span records outside the
  // envelope; the section 23 type list stays closed at four). Schema + fixtures + reference checker
  // in one selftest: schema accept/reject per fixture, checker verdicts per fixture, two mutation
  // red controls (row-key uniqueness guard, external-on-incomplete), CLI exit contract. Blocking in
  // both contexts - hand-authored surface, this gate is its only drift guard; nothing here is a
  // main-side derived artifact, so no ADVISORY_ON_PR entry applies.
  ['Document-span profile fixtures + reference checker (TIEOUT-SPAN-SCHEMA-1)', 'node scripts/check-document-span.selftest.mjs'],
  ['verify_repo (PII/sitemap/AP2)', changedRef ? `python scripts/verify_repo.py --changed ${changedRef}` : 'python scripts/verify_repo.py'],
  ['verify_repo sitemap context controls (PR advisory / merge_group overlay / main hard, SITEMAP-DEPLOY-SPLIT-1)', 'node scripts/verify_repo_sitemap_context.test.mjs'],
  ['AP2 bulk contract-gap ratchet (AP2-DEBT-BASELINE-1)', 'node scripts/check-ap2-contract.mjs'],
  ['AP2 contract-gap gate controls (SO #40b pairing)', 'node scripts/check-ap2-contract.test.mjs'],
  ['Policy Mandate v1.1 additivity (§3.1.1 A10.5, MANDATE-V11-CAVEATS-1)', 'node scripts/validate-policy-mandate.test.mjs'],
  // AP2VERSION-RETIREMENT-SWEEP-1: the in-payload ap2_version field is RETIRED
  // (CONTRACT §3.1/§A3.2). Emission-shape-only ratchet — a bare ap2_version:
  // payload literal in live JS of any tracked .html is RED; validator/quoted-key
  // back-compat paths never fire it. Baseline grandfathers the 41 files whose
  // kept in-file validator hard-requires the field on their own export path.
  ['AP2 version-field emission ratchet (AP2VERSION-RETIREMENT-SWEEP-1)', 'node scripts/check-ap2version-emission.mjs'],
  ['AP2 version-field emission ratchet fixture proof (SO #40b pairing)', 'node scripts/check-ap2version-emission.test.mjs'],
  ['§16 proof surface (chains)',   'node scripts/verify-proof-surface.mjs --chains-only'],
  ['§16 proof binding (unit)',     'node chaingraph/kernels/proof-binding.test.mjs'],
  ['§PPH-1 policy_parameters_hash', 'node chaingraph/kernels/policy-params-hash.test.mjs'],
  ['ocg-clause-binding@1 profile',  'node chaingraph/kernels/clause-binding.test.mjs'],
  ['§27 human-accountability records', 'node chaingraph/kernels/validate-ha-records.test.mjs'],
  ['§27.11 evidence verification',  'node chaingraph/kernels/hagate-evidence-verification.test.mjs'],
  ['Checklist/SOP runner (CHECKRUN-1)', 'node chaingraph/kernels/checklist-selftest.test.mjs'],
  ['§17 kernel identity (unit)',   'node chaingraph/kernels/kernel-identity.test.mjs'],
  ['§17 kernel-identity coverage', 'node chaingraph/kernels/gen-kernel-identity.mjs --check'],
  ['§17 kernel-identity coverage (shard, KERNELID-GATE-1)', 'node chaingraph/kernels/gen-kernel-identity.mjs --check --shard'],
  ['Property-testing floor',       `node scripts/run-proptests.mjs${changedRef ? ` --base ${changedRef}` : ''}${PROPFLOOR_SHARD_SUFFIX}`],
  ['Property-vacuity backlog ratchet (PROPTEST-KILL-ATTRIBUTION-1)', 'node scripts/gen-property-vacuity-backlog.mjs --check'],
  // MUTATION-TIERED-ROLLOUT-1: pure classifier self-test, always runs (milliseconds, no Stryker
  // invocation) — proves chaingraph/kernels/mutation-tier-split.mjs still correctly separates
  // money-math (compute() + its module-scope helpers) from peripheral (buildArtifact()/meta)
  // BEFORE the mutation gate below trusts it to score anything.
  ['Mutation tier classifier self-test (MUTATION-TIERED-ROLLOUT-1)', 'node chaingraph/kernels/mutation-tier-split.test.mjs'],
  // SANDBOX-FILELIST-SWEEP-2: pure fixture-repo self-test, always runs (milliseconds, no Stryker
  // invocation) — proves the scratch sandbox is DERIVED from the real import graph rather than a
  // `_`-prefix filename convention, and reproduces the near-miss the convention shape could not
  // catch before trusting the mutation gate below to build a complete sandbox.
  ['Mutation tier sandbox dependency self-test (SANDBOX-FILELIST-SWEEP-2)', 'node scripts/run-mutation-tier.test.mjs'],
  // MUTATION-SHARD-BINPACK-1: the full-estate scan's bin-packed shard assignment fits 330 min.
  ['Mutation tier shard bin-pack self-test (MUTATION-SHARD-BINPACK-1)', 'node scripts/run-mutation-tier-shards.test.mjs'],
  // MUTATION-TIERED-ROLLOUT-1: PR-incremental mutation gate, generalized from FV-STRYKER-PILOT-1
  // (board/done/FV-STRYKER-PILOT-1.md). Scoped to TOUCHED_KERNEL_IDS — the SAME touched-kernel-id
  // set the per-kernel `Kernel preflight (${id})` gates above already use — so a push touching
  // zero kernels costs nothing, and a push touching one kernel pays only that kernel's mutation
  // run (seconds to low minutes; art-508's 1,154-mutant floor was the pilot's slowest at ~4min).
  // The full-estate scan (`--all`) is deliberately NOT run here — it runs on its own nightly
  // schedule (.github/workflows/mutation-full-scheduled.yml) per the row's "PR-side incremental
  // gate only; full runs go to a scheduled workflow" instruction (SO #40).
  // SCRIPTS-VERIFY-TIER-SHARD-1: this entry is the suite's mutation-tier LEG,
  // scoped by the TIER_LEG/TIER_SHARD block above. UNSET env (default 'all')
  // resolves to EXACTLY the pre-row two-way spread below — same labels, same
  // command over all of TOUCHED_KERNEL_IDS, same zero-touched notRun shape.
  // 'skip' swaps the leg for its no-op notRun shape (the job running this scope
  // runs every OTHER gate); 'only' keeps the leg (optionally sliced to this
  // invocation's round-robin shard of TOUCHED_KERNEL_IDS) and the run list is
  // filtered to this entry alone below. Across the workflow's main job + shard
  // matrix the union is byte-equivalent to this single entry over the full
  // touched set: every kernel scored exactly once, same command, same verdict.
  ...(TIER_LEG === 'skip'
    ? [['Mutation tier floor (MUTATION-TIERED-ROLLOUT-1: tier leg carried by the scripts-verify-tier-shard matrix job, skipped here)', 'node -e "1"',
        { notRun: 'PREFLIGHT_TIER_LEG=skip: the mutation-tier leg runs in .github/workflows/scripts-verify.yml\u2019s scripts-verify-tier-shard matrix job (its verdict feeds scripts-verify / required); this job runs every other gate exactly once' }]]
    : TIER_LEG === 'only' && !TIER_KERNEL_SUBSET.length
      ? [['Mutation tier floor (MUTATION-TIERED-ROLLOUT-1' + TIER_SHARD_TAG + ': this tier shard selected 0 kernels, skipped)', 'node -e "1"',
          { notRun: `PREFLIGHT_TIER_LEG=only PREFLIGHT_TIER_SHARD=${TIER_SHARD ? `${TIER_SHARD.index}/${TIER_SHARD.count}` : '?'}: this push touches ${TOUCHED_KERNEL_IDS.length} kernel id(s) and the round-robin slice for this shard is empty — nothing to examine; the other shard(s) (or the touched set being empty altogether) carry the leg` }]]
      : TOUCHED_KERNEL_IDS.length
        ? [['Mutation tier floor (MUTATION-TIERED-ROLLOUT-1, touched kernels)' + TIER_SHARD_TAG + TOUCHED_SET_BASE_TAG,
            `node scripts/run-mutation-tier.mjs --kernel ${TIER_KERNEL_SUBSET.join(' ')}`]]
        : [['Mutation tier floor (MUTATION-TIERED-ROLLOUT-1: no kernel/floor file touched, skipped)', 'node -e "1"',
            { notRun: 'this push touches no chaingraph/kernels/*.kernel.mjs or __proptests__/*.proptest.mjs, so the incremental mutation gate had nothing to examine' }]]),
  // ART27-HARNESS-INREPO-1: art-27's FV pilot record cites a full 3^12=531,441-state exhaustive
  // enumeration; this re-runs it in-repo every push (~3.4s measured — cheap enough for the normal
  // cadence, no scheduled-workflow home needed). Independent oracle, not run-proptests.mjs's floor
  // (see the file's own header for why it is deliberately not a *.proptest.mjs).
  ['art-27 exhaustive enumeration (ART27-HARNESS-INREPO-1)',
    'node chaingraph/kernels/__proptests__/art-27-agentic-readiness-diagnostic.exhaustive.mjs'],
  // FVLEG-DIGEST-CONSUMER-1: research/FV-TRIPLEBIND-MUTATE-1-2026-08-11.md named toolchain_digest.fv_leg
  // (the 8 Dafny/Z3 toolchain sub-digests on a class-C FV artifact) as recorded but never consumed by any
  // checker anywhere — a mutation to any of the 8 fields went undetected. This closes that: recomputes and
  // compares the 3 in-repo fields (model/compiled_js/harness digests), NOT_EVALUABLE (never a pass, SO
  // #34c) for the 5 that need an out-of-repo Dafny/Z3 toolchain or a network fetch. Selftest first —
  // demonstrates the RED catch on the exact mutation shape the named defect called uncatchable.
  ['FV toolchain-digest (fv_leg) selftest (FVLEG-DIGEST-CONSUMER-1)', 'node scripts/check-fv-toolchain-digest.selftest.mjs'],
  ['FV toolchain-digest (fv_leg) consumer (FVLEG-DIGEST-CONSUMER-1)', 'node scripts/check-fv-toolchain-digest.mjs --check'],
  // RATCHET-BASELINE-LOADER-1 (gate-integrity F-11). Runs BEFORE the three ratchet gates it protects:
  // if a baseline file has been deleted, corrupted, key-stripped or given a non-finite ceiling, this
  // names the state directly instead of a gate downstream printing a green line over a ratchet that has
  // silently stopped existing. Layer 3 of the test is the anti-drift control — it reds if any of the
  // three call sites reintroduces a `?? Infinity` ceiling or a warn-only existsSync branch.
  ['Ratchet baseline loader controls (RED x4 + conversion)', 'node scripts/ratchet-baseline.test.mjs'],
  // DENOMINATOR-SENTINEL-1 (gate-integrity F-01…F-06, F-08). Sibling control to the loader above: that
  // one asks "does this ratchet still have a valid CEILING?", this one asks "did that gate actually
  // examine anything?". Six gates used to print a green line over an empty scope — 0 floors, 0 emitters,
  // 0 ledger entries, an absent chaingraph.json, 0 vectors — and "0 of 0 passed" is indistinguishable
  // from full coverage in a CI log. Layer 3 of this test is the anti-drift control: it reds if any of the
  // six reintroduces its silent default, OR if a denominator assert migrates out of a gate and into THIS
  // file, which is the wrapper shape the row bans.
  ['Denominator sentinel controls (RED x6 + boundary + not-a-wrapper)', 'node scripts/denominator-sentinel.test.mjs'],
  // GIT-ENV-LEAK-SWEEP-1. Third sibling of the two controls above, and the one that answers "was
  // this gate even looking at the right REPOSITORY?". Git exports GIT_DIR/GIT_WORK_TREE to every
  // hook it runs and they beat `cwd`, so a gate that shells to git from inside .githooks/pre-push
  // can return a well-formed verdict about the OUTER repo. Three modules learned that
  // independently and fixed it privately (DENOMINATOR-SENTINEL-1, SHARD-HARNESS-ENV-LEAK-1,
  // check-clause-digest.mjs) and nothing made it general — by the sweep the estate held six copies
  // of the scrub and 33 unprotected spawn sites. These two entries keep a seventh copy, and any
  // new unhelpered spawn, from landing. NOTE this pair must run under the HOOK to be meaningful,
  // which is exactly what preflight gives it — CI alone would never have caught the original.
  ['git-env scrub coverage (GIT-ENV-LEAK-SWEEP-1)', 'node scripts/check-git-env-scrub.mjs'],
  ['git-env scrub controls (RED x6 + wrong-tree contrast)', 'node scripts/check-git-env-scrub.test.mjs'],
  ['FV floor coverage ratchet (FV-COVERAGE-GATE-1)', 'node scripts/check-fv-floor-coverage.mjs'],
  ['FV floor coverage fixture proof', 'node scripts/check-fv-floor-coverage.test.mjs'],
  // FV-KEYLESS-SIGN-LANE-1: the keyless signing lane's refusal fixtures (wrong artifact, wrong
  // workflow identity, wrong OIDC issuer, no log entry, unpinned verify) plus the explicit-only
  // witness deferral. All synthetic and offline — the live-run legs are quoted in the PR body.
  ['Keyless signing lane controls (RED x11 + calibration, FV-KEYLESS-SIGN-LANE-1)', 'node scripts/fv-keyless-sign-lane.test.mjs'],
  // FV-FLOOR-DIGEST-GATE-1: enforces the executed-digest authoring rule (FV-PBT-FLOOR-BUILD-SPEC.md §4,
  // amended by PR #1176) on ONLY the floor files THIS push touches (TOUCHED_FLOOR_FILES above) — never the
  // full floor estate, which would false-fail on legitimate later staleness. No-ops when nothing touched.
  ['FV floor digest authoring — touched files only (FV-FLOOR-DIGEST-GATE-1)',
    TOUCHED_FLOOR_FILES.length
      ? `node scripts/check-fv-floor-coverage.mjs --verify-authoring ${TOUCHED_FLOOR_FILES.map((f) => `"${f}"`).join(' ')}`
      : 'node -e "1"',
    TOUCHED_FLOOR_FILES.length
      ? null
      : { notRun: 'this push touches no __proptests__ floor file, so the authoring check had nothing to examine' }],
  ['§18 compute-integrity (unit)', 'node chaingraph/kernels/compute-proof.test.mjs'],
  ['§18 vector-match (fixture-free unit)', 'node chaingraph/kernels/compute-proof-vector-match.test.mjs'],
  // ADVISORY-ON-PR / HARD-ON-MAIN since PROVE-COVERAGE-GATE-SPLIT-1 (2026-08-22) — the split lives INSIDE
  // the gate (isMainContext() + disposition(), mirroring check-kernel-coverage.mjs), not in the
  // ADVISORY_ON_PR categorisation below: chaingraph.json's single-writer status is a property of the
  // artifact, so the same downgrade has to hold in preflight AND in both CI workflows that invoke it.
  ['§18 compute-proof coverage',   'node scripts/check-compute-proof-coverage.mjs'],
  // Two gates, deliberately (as with the nav pair): the plain one is the ratchet (RED = a known node regressed,
  // hard in every context); --check-baseline is the derived-artifact freshness gate for
  // scripts/compute-proof-baseline.json (advisory on a PR, repaired by main's regen).
  ['§18 compute-proof baseline fresh (derived)', 'node scripts/check-compute-proof-coverage.mjs --check-baseline'],
  ['§18 coverage split controls (RED/GREEN-on-PR/HARD-on-main)', 'node scripts/check-compute-proof-coverage.test.mjs'],
  // PREPUSH-DERIVED-ADVISORY-1: the context oracle's local arm (detached HEAD ahead of origin/main = PR proof; main/behind/undeterminable stay HARD).
  ['Derived-gate context controls, detached HEAD (RED/GREEN, PREPUSH-DERIVED-ADVISORY-1)', 'node scripts/derived-context-detached.test.mjs'],
  ['§18 digest-freshness ratchet (S18-DIGEST-GATE-1)', 'node scripts/check-s18-digest-freshness.mjs'],
  ['§18 digest-freshness fixture proof', 'node scripts/check-s18-digest-freshness.test.mjs'],
  ['§18 freshness PR derived-root e2e (S18-FIXTURE-PR-DERIVED-ROOT-1)', 'node scripts/check-s18-freshness-fixture-derived-root.test.mjs'],
  // SEALED-KERNEL-RECEIPT-PUSH-GATE-1 (SO #36): the ratchet above can be raised by one --update-baseline,
  // so it never refused the "fixed, unproven" push shape (PR #2175 art-467). This leg can't be raised:
  // every kernel changed vs merge-base(origin/main, HEAD) whose old bytes the base receipt sealed must
  // carry a head receipt that binds the new sourceDigest AND passes verifySeal, or the push is red.
  ['SO #36 sealed-kernel receipt push gate (SEALED-KERNEL-RECEIPT-PUSH-GATE-1)', 'node scripts/check-sealed-kernel-receipt.mjs'],
  ['SO #36 sealed-kernel receipt controls (SO #40b pairing)', 'node scripts/check-sealed-kernel-receipt.test.mjs'],
  // Proven-digest freeze: a change may not move the sourceDigest() of a proven node unless a commit
  // message cites an audit finding (REPROVE-AUTHORIZED: art-<n> <path>#<id>) and the same change carries
  // a fresh receipt. Blocking everywhere since MAIN-ONLY-PATHS-GATE-1 (#2842).
  ['Proven-digest freeze (audit-cited re-prove only)', 'node scripts/check-proven-digest-freeze.mjs'],
  ['Proven-digest freeze fixture proof (RED/GREEN)', 'node scripts/check-proven-digest-freeze.test.mjs'],
  // S18-FRESHNESS-DURABLE-FIX-1: the regen-owned calibration artifact's own freshness — a COVERED
  // shared-derived-artifact gate of scripts/derived-artifacts.mjs (id 's18-freshness-calibration'),
  // so like every covered entry it is advisory on a PR (the regen bot on main is the single writer)
  // and blocking on main. The self-test leg above carries the hard equality control in both contexts.
  ['§18 freshness calibration artifact (S18-FRESHNESS-DURABLE-FIX-1)', 'node scripts/gen-s18-freshness-calibration.mjs --check'],
  // PAGE-KERNEL-DIGEST-SENTINEL-1: the OTHER end of the same digest. S18-DIGEST-GATE-1 compares a
  // zkVM RECEIPT against the deployed kernel; this compares the PUBLIC PAGE's inline compute() copy
  // against it. Both call the same canonical sourceDigest() from _buildid.mjs. The page axis had no
  // gate at all until now: art-231 shipped a corrected kernel while its page kept serving the old
  // proxy JS, and nothing in the estate could see it. Ratchet, not a switch: 0 of 595 pages carried
  // a sentinel on adoption, so scripts/page-kernel-digest-baseline.json shields the legacy set,
  // shields ABSENCE only (a wrong sentinel on a baselined page still fails), and only ever shrinks.
  ['Page-kernel digest sentinel ratchet (PAGE-KERNEL-DIGEST-SENTINEL-1)', 'node scripts/check-page-kernel-digest.mjs'],
  ['Page-kernel digest fixture proof (SO #40b pairing)', 'node scripts/check-page-kernel-digest.test.mjs'],
  ['art-220 page/kernel TABLES single-writer parity (ART220-TABLE-SINGLE-WRITER-1)', 'node scripts/check-art220-table-parity.mjs'],
  ['art-220 TABLES parity mutation controls (SO #40b pairing)', 'node scripts/check-art220-table-parity.test.mjs'],
  // REGZ-TABLE-SINGLE-WRITER-3: the art-218/art-234 node pages' year tables are GENERATED from the
  // kernels' THRESHOLD_TABLES exports; a hand edit or a kernel change without --write reds these.
  // Same mechanism as ART220-TABLE-SINGLE-WRITER-1's check-art220-table-parity.mjs (PR #1679).
  ['art-218 page/kernel QM_TABLES single-writer parity (REGZ-TABLE-SINGLE-WRITER-3)', 'node scripts/check-art218-table-parity.mjs'],
  ['art-218 QM_TABLES parity mutation controls (SO #40b pairing)', 'node scripts/check-art218-table-parity.test.mjs'],
  ['art-234 page/kernel HOEPA_PF single-writer parity (REGZ-TABLE-SINGLE-WRITER-3)', 'node scripts/check-art234-table-parity.mjs'],
  ['art-234 HOEPA_PF parity mutation controls (SO #40b pairing)', 'node scripts/check-art234-table-parity.test.mjs'],
  // §18 RECOMPUTE-EQUALITY (SO #34, ASYNC-VACUOUS-GATE-1). Re-executes every proven node's kernel in the
  // QuickJS sandbox and requires the receipt's journal.output to reproduce. ~8s over the full estate.
  ['§18 recompute-equality (SO #34)', 'node scripts/check-recompute-equality.mjs'],
  ['§18 recompute-equality controls (canary + mutation)', 'node scripts/check-recompute-equality.test.mjs'],
  // §18 RE-SEAL BATCH ACCEPTANCE (RISC0-310-R5-BATCH-ROUTE-1). Reads the HEAD SHARDS (not the monolith) and
  // applies S1-S5 (same-bytes) / C1-C5 (catch-up) plus the single-risc0-entry rule to every shard receipt that
  // differs from the merge-base, on pull_request and merge_group (scripts-verify runs this suite on both).
  ['§18 re-seal batch acceptance (RISC0-310-R5)', 'node scripts/check-reseal-batch.mjs'],
  ['§18 re-seal batch controls (S2/C4/two-risc0/purity negatives)', 'node scripts/check-reseal-batch.test.mjs'],
  // §18 QUARANTINE PRUNE (REGEN-QUARANTINE-PRUNE-1): the freshness half of the COVERED entry
  // 'recompute-quarantine-prune' (derived-artifacts.mjs, LAST in COVERED — the main-side regen
  // deletes reproducing quarantine entries in the same bot commit as the re-splice). The command
  // string is deliberately identical to that entry's `gate:` so the generic ADVISORY_ON_PR
  // categorisation downgrades it on PRs (a PR cannot satisfy it: the committed tree still carries
  // the stale entry by SO #35's single-writer law) while it stays BLOCKING on main. Advisory only
  // ever reads; it writes nothing in this mode. The paired controls file proves every wrong-stub
  // shape the helper must reject.
  ['§18 quarantine prune freshness (REGEN-QUARANTINE-PRUNE-1)', 'node scripts/prune-recompute-quarantine.mjs --check'],
  ['§18 quarantine prune controls (SO #40b pairing)', 'node scripts/prune-recompute-quarantine.test.mjs'],
  ['Proof-badge freshness',        'node scripts/check-proof-badge.mjs'],
  ['Kernel as-of staleness ratchet (ASOF-GATE-1)', 'node scripts/check-kernel-asof-staleness.mjs'],
  ['Kernel as-of staleness fixture proof', 'node scripts/check-kernel-asof-staleness.test.mjs'],
  // Deliberately NOT inside the HELM_SCOPE_TOUCHED block below. That scoping exists
  // because the version-drift gate asserts against state the SEPARATE helm repo's
  // release job sets, so it goes stale on a cadence no site push controls. This gate
  // has no such dependency: it compares the vendored markdown against its own pinned
  // digest and the page against that markdown, both in this repo, both deterministic.
  // Scoping it would also silently ungate it, since isHelmPath() above does not match
  // helm-technical-design.html.
  ['Helm technical design page parity', 'node scripts/check-helm-techdoc-parity.mjs'],
  ['Helm technical design parity fixture proof', 'node scripts/check-helm-techdoc-parity.test.mjs'],
  // HELMGATE-DECOUPLE-1: scoped — only run when this push touches a helm-relevant
  // path (see helmPathsTouched() above). Undeterminable fails open (gates run).
  // HELMGATE-DECOUPLE-2: guide-freshness (the byte-identical-walkthrough check)
  // moved OFF this blocking path entirely — it now runs report-only on a schedule
  // (.github/workflows/helm-guide-freshness-schedule.yml), same shape as the
  // worker's Vendor Freshness. version-drift stays here unchanged: it's
  // machine-satisfiable and has never blocked on a human duty.
  ...(HELM_SCOPE_TOUCHED ? [
    ['Helm release/version drift (HELM-RELEASE-DRIFT-GATES-1)', 'node scripts/check-helm-version-drift.mjs'],
    ['Helm release/version drift fixture proof', 'node scripts/check-helm-version-drift.test.mjs'],
  ] : [
    ['Helm gates (HELMGATE-DECOUPLE-1: no helm-path changes, skipped)', 'node -e "1"',
      { notRun: 'HELMGATE-DECOUPLE-1 scoping — this push touches no helm path, so the drift gates were not executed' }],
  ]),
  ['§20 anchor binding (unit)',    'node chaingraph/kernels/anchor-binding.test.mjs'],
  ['§13.12 SD-JWT round-trip',     'node chaingraph/exporters/sd-export-roundtrip.test.mjs'],
  // PAGE-TEST-CI-STEP-1 (TIM-APPROVE-11I-1220): the 14 kernel/page tests deploy-to-dreamhost.yml now runs.
  ['Kernel test: amortization-apr-chain',        'node chaingraph/kernels/amortization-apr-chain.test.mjs'],
  ['Kernel test: art-376 diacritic equivalence', 'node chaingraph/kernels/art-376-diacritic-equivalence.test.mjs'],
  ['Kernel test: art-705 bond-ladder parity',    'node chaingraph/kernels/art-705-bond-ladder-builder.parity.test.mjs'],
  ['Kernel test: c2sp-tlog-verify',              'node chaingraph/kernels/c2sp-tlog-verify.test.mjs'],
  ['Kernel test: escrow-analysis-hpml-chain',    'node chaingraph/kernels/escrow-analysis-hpml-chain.test.mjs'],
  ['Kernel test: ics23-verify',                  'node chaingraph/kernels/ics23-verify.test.mjs'],
  ['Kernel test: input-attestation-freshness',   'node chaingraph/kernels/input-attestation-freshness.test.mjs'],
  ['Kernel test: lint-cgcanon-twin',             'node chaingraph/kernels/lint-cgcanon-twin.test.mjs'],
  ['Kernel test: parity-art-07 form',            'node chaingraph/kernels/parity-art-07-form.test.mjs'],
  ['Kernel test: parity-art-07 page',            'node chaingraph/kernels/parity-art-07-page.test.mjs'],
  ['Kernel test: vpsf-claim-algebra',            'node chaingraph/kernels/vpsf-claim-algebra.test.mjs'],
  ['Kernel test: wave11-smoke',                  'node chaingraph/kernels/wave11-smoke.test.mjs'],
  ['Kernel test: chainlink report-response-decode', 'node chaingraph/kernels/vendor/chainlink-protos-cre/report-response-decode.test.mjs'],
  ['Kernel test: art-364 page-kernel leverage parity', 'node chaingraph/kernels/__proptests__/art-364-page-kernel-leverage-parity.test.mjs'],
  ['Chain runners up-to-date',    'node scripts/gen-chain-runners.mjs --check'],
  ['Workbench up-to-date',        'node scripts/gen-workbench.mjs --check'],
  ['Canvas up-to-date',           'node scripts/gen-canvas.mjs --check'],
  ['Wayfinder freshness',         'node scripts/gen-wayfinder.mjs --check'],
  ['Node-page chrome (nav/footer)', 'node scripts/check-node-page-chrome.mjs'],
  // SITE-CHROME-GAPS-1: the published-page folders no other chrome gate covers.
  // Universe is read from published-dirs.json so the gate cannot scope-drift
  // from the sitemap publisher; the self-test is the RED+GREEN control pair.
  ['Site chrome on published pages (SITE-CHROME-GAPS-1)', 'node scripts/check-site-chrome.mjs'],
  ['Site chrome gate controls (RED+GREEN, SITE-CHROME-GAPS-1)', 'node scripts/check-site-chrome.selftest.mjs'],
  // FOOTER-INFRA-COLUMN-1 (footer plan v2 D1(b)): node-page footers are the derived
  // artifact 'node-page-footers' in derived-artifacts.mjs. The command string is
  // identical to that entry's `gate`, so the generic ADVISORY_ON_PR rule classifies
  // it: on a PR a template edit leaves every page stale by construction (main's regen
  // writes them after merge), on main it blocks. The self-test is its RED+GREEN pair
  // (GATE-SELFTEST-META-1).
  ['Node-page footer freshness (FOOTER-INFRA-COLUMN-1)', 'node scripts/gen-node-footers.mjs --check'],
  ['Node-page footer writer self-test (RED+GREEN)', 'node scripts/gen-node-footers.mjs --selftest'],
  // PROOFLINKS-GEN-1 (PR #3208 cure): the node-page proof-links region, COVERED id
  // 'node-page-proof-links' in derived-artifacts.mjs — a <details> inventory of the
  // node's verification artifacts between <!--PROOF-LINKS--> sentinels. The command
  // string is byte-identical to that entry's `gate`, so the generic ADVISORY_ON_PR
  // rule classifies it: a PR authors the page, main's regen writes the block after
  // merge; blocking on main. --check is the alarm (exit 1 on drift or a dead
  // relative href). Wiring here is also the generator coverage meta-gate's
  // requirement (SSOT-GATES-1 §G2.5): a --check generator must be wired here.
  ['Node-page proof-links freshness (PROOFLINKS-GEN-1)', 'node scripts/gen-proof-links.mjs --check'],
  // HUB-AUTOSWEEP-GEN-1: the guides-hub swept-member region, COVERED id
  // 'guides-hub-nodes' in derived-artifacts.mjs — one .tool-card card per live
  // node the hub-categories resolver maps to the hub's slug, between
  // <!--GEN:HUB-NODES:START-->..<!--GEN:HUB-NODES:END--> on every
  // guides/*-hub.html. The command string is byte-identical to that entry's
  // `gate`, so the generic ADVISORY_ON_PR rule classifies it: a PR authors the
  // hub page, main's regen sweeps the cards after merge; blocking on main.
  // --check is the alarm (exit 1 on drift or a dead emitted href). Wiring here
  // is also the generator coverage meta-gate's requirement (SSOT-GATES-1
  // §G2.5): a --check generator must be wired here. The self-test is the
  // RED+GREEN pair (GATE-SELFTEST-META-1).
  ['Guides hub node-sweep freshness (HUB-AUTOSWEEP-GEN-1)', 'node scripts/gen-guides-hub-nodes.mjs --check'],
  ['Guides hub node-sweep writer self-test (RED+GREEN)', 'node scripts/gen-guides-hub-nodes.selftest.mjs'],
  // HUB-AUTOSWEEP-GATE-1: the "2+ workflows => hub, every node swept into its
  // hub" gate. Hard in PR mode and on main's preflight: it reads the authored
  // topic mapping, the guides directory and the assembled graph (read-only),
  // none of which a regen writes. (b) is satisfied on a PR when the hub exists
  // (the regen above sweeps the card in); the main-side workflow re-runs it as
  // `--main` AFTER that regen, reading the real hrefs. Failures present at
  // landing are frozen in scripts/hub-autosweep-grandfather.json. The
  // self-test is the RED+GREEN pair (GATE-SELFTEST-META-1).
  ['Hub autosweep: 2+ nodes need a hub, every node swept in (HUB-AUTOSWEEP-GATE-1)', 'node scripts/check-hub-autosweep.mjs'],
  ['Hub autosweep self-test (RED+GREEN)', 'node scripts/check-hub-autosweep.selftest.mjs'],
  // HUB-COPY-HALLMARKS-PR-PARITY-1: main's regen sweeps node copy into the hub
  // cards and THEN runs copy-hallmarks; a PR never sweeps, so the plain gate
  // above judges hub bytes without the new copy (#3478). This sweeps all hubs
  // into a scratch tree from a scratch assembly and runs the same gate there.
  // Read-only on the checkout.
  ['Post-sweep hub copy-hallmarks (HUB-COPY-HALLMARKS-PR-PARITY-1)', 'node scripts/check-swept-hub-hallmarks.mjs'],
  ['Post-sweep hub copy-hallmarks self-test (RED+GREEN)', 'node scripts/check-swept-hub-hallmarks.selftest.mjs'],
  // CHAIN-PROMPT-INFRA-1: the chain example prompt is mandatory for every chain
  // (CONTRACT §A3.1). The gate below is hard in both contexts — it reads the
  // authored SSOT and the assembled graph, neither of which a main-side regen
  // owns. Its region writer is the derived artifact 'chain-ask-agent' in
  // derived-artifacts.mjs, and that command string is identical to the entry's
  // `gate`, so the generic ADVISORY_ON_PR rule classifies it: advisory on a PR
  // (main's regen writes the pages after merge), blocking on main. Both
  // self-tests are the RED+GREEN pairs (GATE-SELFTEST-META-1).
  ['Chain example prompts (CHAIN-PROMPT-INFRA-1)', 'node scripts/check-chain-prompts.mjs'],
  ['Chain example prompt controls (RED+GREEN)', 'node scripts/check-chain-prompts.mjs --self-test'],
  ['Chain ask-agent region freshness (CHAIN-PROMPT-INFRA-1)', 'node scripts/gen-chain-ask-agent.mjs --check'],
  ['Chain ask-agent writer self-test (RED+GREEN)', 'node scripts/gen-chain-ask-agent.mjs --selftest'],
  // HUB-CHROME-GATE-1: same shape as the node-page chrome gate above, for the
  // OTHER ungated chrome surface the 2026-08-21 0xAlpha audit found (Findings
  // A/B). Logo check is baseline-ratcheted (45 known text-only hubs,
  // HUB-LOGO-NORMALIZE-1's job to fix); footer check is zero-tolerance —
  // see scripts/check-hub-chrome.mjs's header for why "canonical footer" is
  // a content invariant here, not one shared template.
  ['Hub-guide chrome (logo/footer, HUB-CHROME-GATE-1)', 'node scripts/check-hub-chrome.mjs'],
  ['Hub-guide chrome self-test (GATE-SELFTEST-META-1 pairing)', 'node scripts/check-hub-chrome.test.mjs'],
  ['FV pilot badge freshness (FV-BADGE-1)', 'node scripts/inject-fv-pilot-badges.mjs --check'],
  ['FV pilot evidence-vector shape (FV-EVIDENCE-VECTOR-1)', 'node scripts/check-fv-pilot-badge.mjs --check'],
  ['Root-page chrome freshness (INDEX-SIMPLIFY-1)', 'node scripts/gen-root-chrome.mjs --check'],
  ['No copyright-year splash (INDEX-SIMPLIFY-1)', 'node scripts/check-no-copyright-year.mjs'],
  ['CSP consistency (FOOTER-1)',   'node scripts/check-csp-consistency.mjs'],
  ['Internal-lang leak (INTERNAL-LANG-LEAK-1)', 'node scripts/check-internal-lang-leak.mjs'],
  ['No new internal research/ paths (PUBLIC-RESEARCH-PATH-GUARD-1)', 'node scripts/check-no-internal-research-paths.mjs'],
  ['No new internal research/ paths self-test (RED+GREEN)', 'node scripts/check-no-internal-research-paths.selftest.mjs'],
  ['Verify-path no-egress (AV-NOEGRESS-1)', 'node scripts/check-verify-no-egress.mjs'],
  ['Site static egress scan (EGRESS-SITE-1)', 'node scripts/check-site-egress.mjs'],
  ['Ledger hermetic',              'node scripts/check-ledger-hermetic.mjs'],
  ['Ledger §18 Groth16 seal parity (LEDGER-GROTH16-VERIFY-1)', 'node scripts/check-ledger-proof-parity.mjs'],
  ['Ledger §18 Groth16 seal parity red-proof (GATE-SELFTEST-META-1 pair)', 'node scripts/check-ledger-proof-parity.mjs --self-test'],
  ['Playground hermetic (A8)',     'node scripts/check-playground-hermetic.mjs'],
  ['Ledger codec round-trip',      'node scripts/codec-roundtrip.test.mjs'],
  // VERIFY-FRAGMENT-INTAKE-1: chaingraph/verify.html carries a VERBATIM COPY of the
  // ledger's fragment codec (pages are self-contained, CONTRACT §1 — there is no
  // module to import). A copy with no gate is a copy that drifts, and the drift is
  // invisible: a ledger-side codec fix would leave the verifier decoding by the old
  // rules and the same receipt link would open on one page and fail on the other
  // with nothing red anywhere. This asserts the two copies are identical.
  ['Verify/ledger fragment codec parity (VERIFY-FRAGMENT-INTAKE-1)', 'node scripts/verify-fragment-parity.test.mjs'],
  ['Ledger gate-replay tamper (shipped source)', 'node scripts/gate-replay-tamper.test.mjs'],
  ['Ledger escalation-closure tamper (shipped source)', 'node scripts/escalation-closure-tamper.test.mjs'],
  ['Ledger legacy-order verdict (shipped source)', 'node scripts/ledger-legacy-order.test.mjs'],
  // LEDGER-BRIDGE-LIVE-1: the ledger live channel (B3/B4/B5). Anchored to BOTH
  // shipped sources — ledger/index.html and the master bridge snippet — so the
  // de-dup rule, the path-form origin guard and the JSON-RPC 2.0 envelope cannot
  // drift apart between the page that sends and the page that records.
  ['Ledger live channel de-dup + envelope (LEDGER-BRIDGE-LIVE-1, shipped source)', 'node scripts/ledger-dedup.test.mjs'],
  ['OCG verify.html proven-to-reject (AV-REJECT-FIX-1)', 'node scripts/ocg-verify-hash-tamper.test.mjs'],
  ['tools/568 receipt verifier proven-to-reject (AV-REJECT-FIX-1, shipped source)', 'node scripts/ocg-receipt-verifier-568-tamper.test.mjs'],
  ['tools/624 VCJCS envelope verifier proven-to-reject + frozen-fixture regression (TSURF-VC-INSPECTOR-1, shipped source)', 'node scripts/vcjcs-envelope-verifier-624-tamper.test.mjs'],
  // TAMPER-GATE-SHIPPED-SOURCE-1: retitled off "proven-to-reject". That label claimed a
  // witness-signature rejection this gate never performs — it exercises the shipped
  // checkpoint-note parser and the root/origin cross-check only; the Ed25519 / ML-DSA-44
  // legs of art-424's computeVerifier are NOT run here. Restore a "proven-to-reject"
  // label only when a gate actually exercises signature verification.
  ['art-424 checkpoint root/origin tamper (signature legs NOT exercised) (AV-REJECT-FIX-1)', 'node scripts/witness-checkpoint-424-tamper.test.mjs'],
  ['Generator coverage (meta-gate)', 'node scripts/check-generator-coverage.mjs'],
  // FLAGS-ORACLE-1: enforce the declared compliance-flag oracle ratchet.
  ['Compliance flags oracle ratchet (FLAGS-ORACLE-1)', 'node scripts/check-flags-oracle.mjs --baseline scripts/flags-oracle-baseline.json'],
  ['Compliance flags oracle selftest (FLAGS-ORACLE-GATE-1)', 'node scripts/check-flags-oracle.selftest.mjs'],
  // PREFLIGHT-QUICK-1: setup-hooks.mjs grew a `--check` wiring verifier, and the
  // generator-coverage meta-gate above demands every --check-capable script be
  // called from preflight — so the hook wiring itself is now a gate. Verifies
  // core.hooksPath = .githooks (the pre-push gate is actually enabled on this
  // clone) without writing anything.
  ['Pre-push hook wiring (setup-hooks --check, PREFLIGHT-QUICK-1)', 'node scripts/setup-hooks.mjs --check'],
  // GATE-SELFTEST-META-1 (0xAlpha 2026-08-21 audit, Tier B Rec 1 / SO #40b): natural
  // home alongside the generator-coverage meta-gate above — same shape, different
  // question ("does every NEW blocking check-X.mjs gate carry a paired red-proof
  // self-test" vs "does every --check generator get invoked").
  ['Gate self-test pairing (meta-gate, GATE-SELFTEST-META-1)', 'node scripts/check-gate-selftest-pairing.mjs'],
  ['Gate self-test pairing fixture proof', 'node scripts/check-gate-selftest-pairing.test.mjs'],
  // ADVISORY-CRASH-DISTINCT-1: preflight's OWN reporting control, in the meta-gate
  // cluster because that is what it is — a check on this repo's instruments, not on
  // its content. `--self-test` exits before any gate, git diff or estate scan runs,
  // so this costs ~1s and cannot recurse. It proves, with real subprocesses and the
  // real classifier, that could-not-run and ran-and-warned stay distinguishable and
  // that the result accounting still detects an unrecorded gate. Without it the
  // classifier is exactly the kind of checker that rots green.
  ['Preflight advisory-state controls (ADVISORY-CRASH-DISTINCT-1)', 'node scripts/preflight.mjs --self-test'],
  ['Standards vectors (IBAN/LEI/BIC/UETR/ABA)', 'node scripts/standards-vectors.test.mjs'],
  ['Authority contradiction gate (CB4-CONTRADICTION-GATE-1)', 'node scripts/check-authority-contradiction.mjs'],
  ['Authority contradiction gate fixture proof', 'node scripts/check-authority-contradiction.test.mjs'],
  ['Amendment detection gate (CB7-AMENDMENT-DETECT-1)', 'node scripts/check-amendment-detection.mjs'],
  ['Amendment detection gate fixture proof', 'node scripts/check-amendment-detection.test.mjs'],
  // SOURCE-CURRENCY-FEED-1: the first gate that asks THE SOURCE whether a pinned
  // section changed. Reads the committed eCFR map (scripts/source-currency.json,
  // written by the workspace-root network instrument AINumbers/scripts/
  // source-currency-refresh.mjs — this gate is offline) and flags a kernel whose
  // pin predates its section's last amendment. Exit semantics: pull_request runs
  // are always advisory; a main run is blocking exactly when SOURCE_CURRENCY_ENFORCE=1
  // is set, which CI flips once the initial FLAGGED set is triaged into rows.
  // Measured 2026-09-28 (first refresh): 6 FLAGGED, 1 UNMAPPED_SECTION, 28 NO-PIN —
  // run `node scripts/check-source-currency.mjs` to see where the estate stands
  // right now. No typed baseline — the JSON itself is the record.
  ['Source-currency feed gate (SOURCE-CURRENCY-FEED-1)', 'node scripts/check-source-currency.mjs'],
  ['Source-currency feed gate fixture proof', 'node scripts/check-source-currency.test.mjs'],
  ['JSON-LD structural validity (JSONLD-1)', 'node scripts/check-jsonld.mjs'],
  ['Citation drift -- pinned numbers vs clause snapshot (CITATION-DRIFT-GATE-1)', 'node scripts/check-citation-drift.mjs'],
  ['Citation drift gate fixture proof', 'node scripts/check-citation-drift.test.mjs'],
  ['Template integrity (advisory, TPL-GATE-1)', 'node scripts/check-template-integrity.mjs'],
  ['CSV-injection sanitization (WB-5)', 'node scripts/check-csv-injection.mjs'],
  ['Workbook unit fixtures (WB-1)',     'node chaingraph/workbook/workbook.test.mjs'],
  ['Workbook determinism fixture (WB-5)', 'node chaingraph/workbook/check-determinism-fixture.mjs'],
  ['Round-trip comparator unit fixtures (XLR-2)', 'node chaingraph/workbook/roundtrip-verify.test.mjs'],
  ['Round-trip golden-fixture determinism (XLR-5)', 'node chaingraph/workbook/check-roundtrip-determinism.mjs'],
  ['Proposals schema/slug/copy (AGENTPR-1)', 'node scripts/verify-proposals.mjs'],
  // Node leg of cross-engine parity: catches a kernel edit that makes the Node
  // parity-manifest generation itself crash/error. The cross-engine byte diff
  // (Bun + QuickJS legs) genuinely needs those runtimes and stays CI-only.
  ['Engine-parity node-leg (crash guard)', 'node scripts/check-engine-parity.mjs'],
  // ENGINE-BUNDLE-ESM-LINT-1: pins the --bundle ESM stripping so a PR kernel
  // cannot reach QuickJS with a raw top-level export (CI runs 38264357350 et al.).
  ['Engine-parity bundler ESM lint selftest', 'node scripts/check-engine-parity.bundle.test.mjs'],
  // Every workflow file must PARSE. An invalid one makes GitHub emit a zero-job failure run on
  // every push to every branch (its branch filter is never evaluated) — measured 2026-08-16,
  // derived-artifacts-regen.yml, eleven red runs in three hours. Parity below reads gate names
  // out of these files, so it silently sees nothing when the YAML is broken.
  ['Workflow YAML parses (on + jobs)', 'python scripts/check-workflow-yaml.py'],
  // A reusable workflow (a path under .github/workflows/ ending .yml/.yaml) may be
  // called ONLY from a job (jobs.<id>.uses). A step-level call still parses fine, so
  // the gate above passes it, and the run then dies at execution time with
  // "Can't find 'action.yml', 'action.yaml' or 'Dockerfile'" (measured 2026-10-15:
  // derived-regen-deadman.yml:164, 6 of the last 20 deadman runs red). Placement is
  // decided by structural indentation, no YAML dependency. The single existing call
  // is baselined (workflow-step-uses-baseline.json through the shared hard-failing
  // loader) pending DEADMAN-REUSABLE-CALL-HEAL-1, which removes the entry.
  ['Workflow step-uses placement (no step-level reusable call)', 'node scripts/check-workflow-step-uses.mjs'],
  // WORKFLOW-STEP-USES-LINT-1 pairing: RED/GREEN over temp-tree workflows (step-level
  // local and owner/repo shapes RED, job-level and normal actions GREEN) plus the
  // ratchet states (missing baseline RED, ceiling never raised).
  ['Workflow step-uses controls (RED/GREEN + ratchet states)', 'node scripts/check-workflow-step-uses.test.mjs'],
  // DEADMAN-RERUN-STALE-SHA-1: the deadman's retry-once re-runs a failed regen only while its
  // commit is still main's head. A late re-run of an old commit takes the regen concurrency
  // group's single pending slot and cancels the newest commit's regen (2026-11-25, 018b75f8).
  ['Deadman retry skips a superseded commit (GREEN re-run / SKIP when main moved)', 'node scripts/derived-regen-deadman-retry.test.mjs'],
  // JSON-parse + no-read-only-fields check for .github/rulesets/*.json (RULESET-AS-CODE-1).
  // Purely local — the "does it match live" half needs an App token and stays CI-only
  // (ruleset-apply.yml / ruleset-drift-gate.yml).
  ['Ruleset files parse (no read-only API fields)', 'node scripts/check-ruleset-json.mjs'],
  // Every artifact the main-side regen declares must exist on disk — the workflow stages by
  // that exact list and a phantom entry aborts `git add` (measured 2026-08-16: two phantom
  // catalog paths zeroed the stage and misreported every real artifact as escaped).
  ['Derived-artifact SSOT paths exist', 'node scripts/derived-artifacts.mjs --check-paths'],
  // NODE-FANOUT-REGEN-CLOSE-1: every generator that reads the node graph AND
  // publishes a freshness gate must be CLASSIFIED in derived-artifacts.mjs —
  // COVERED (main regenerates it) or EXCLUDED (a decision with a measured
  // reason). Unclassified is the failure, because that is precisely the state
  // that redded main three times on 2026-08-21 and silently ejected every PR
  // from the merge queue each time. Hard in every context: this is a
  // declaration check on the repo's own wiring, not an artifact freshness gate,
  // so nothing about it is a branch's fault or a branch's to repair.
  ['Derived fan-out classification (NODE-FANOUT-REGEN-CLOSE-1)', 'node scripts/check-derived-fanout-coverage.mjs'],
  ['Derived fan-out classification control (mutation)', 'node scripts/check-derived-fanout-coverage.test.mjs'],
  // DERIVED-DECLARE-PARITY-1: statically parses what each COVERED regen
  // command actually writes and asserts it is a subset of the entry's
  // declared artifacts[] — the mechanical kill for the 2026-08-20 enrolment
  // incident (undeclared chaingraph.meta.json write → regen dead → count
  // drift → Land Verify/Deploy red → merge-queue lock, SO #47). Prevention,
  // not diagnosis: reds locally, before push.
  //
  // Complementary to the fan-out classification gate directly above, not a
  // duplicate of it: that one asks "is every node-sensitive generator
  // CLASSIFIED at all", this one asks "does a COVERED entry DECLARE everything
  // it actually writes". Both landed 2026-08-21 for the same incident family,
  // and each catches cases the other passes.
  ['Derived-artifact declare parity (DERIVED-DECLARE-PARITY-1)', 'node scripts/check-derived-declare-parity.mjs --check'],
  ['Derived-artifact declare parity self-test (SO #40b pairing)', 'node scripts/check-derived-declare-parity.test.mjs'],
  ['regen_catalog contactPoint self-test (ORA-INDEX-CONTACTPOINT-GEN-1)', 'node scripts/regen-catalog-contactpoint.test.mjs'],
  // DERIVED-SET-SELFTEST-1: the DYNAMIC complement to DERIVED-DECLARE-PARITY-1's
  // static analysis — actually RUNS every COVERED regen command in a scratch
  // worktree and watches the filesystem + `git status`, catching what static
  // source parsing structurally cannot see (a python generator, a write gated
  // behind logic the parser can't resolve, a write that only fails at runtime).
  // The fixture self-test (SO #40b pairing) is fast (synthetic git repos, no
  // real generator involved) and runs unconditionally; the live scan against
  // the REAL COVERED list is slow (2-3 minutes) and scoped to pushes that
  // touch derived-artifacts.mjs or a generator/gate script it names.
  ['Derived-set regen selftest fixture proof (SO #40b pairing)', 'node scripts/check-derived-regen-live.test.mjs'],
  // QUEUE-SELFTEST-OWN-JOB-1: PREFLIGHT_DERIVED_SELFTEST_LEG is applied right after this
  // list (DSELF_REAL_ENTRY), so this entry's text is unchanged.
  ...(DERIVED_REGEN_LIVE_SCOPE_TOUCHED
    ? [['Derived-set live regen selftest (DERIVED-SET-SELFTEST-1)', 'node scripts/check-derived-regen-live.mjs --check' + derivedRegenLiveChangedSuffix(regenLiveChangedRef, process.env)]]
    : [['Derived-set live regen selftest (DERIVED-SET-SELFTEST-1: no derived-artifacts/generator path touched, skipped)', 'node -e "1"',
        { notRun: 'DERIVED-SET-SELFTEST-1 scoping — this push touches no scripts/derived-artifacts.mjs or generator/gate script it names, so the live regen self-test (which actually executes every regen command) was not run' }]]),
  // MERGEQUEUE-GATE-PARITY-1: the control for the merge-queue repairability probe
  // that runs at the end of this file. Fixture-driven (a scripted command table,
  // no git, no generators), so it is milliseconds and cannot be perturbed by the
  // estate's real freshness state. Its load-bearing case replays the exact
  // command behaviour measured on the PR #1477 fixture — a --check that detects
  // drift its own --write cannot repair — and requires the verdict to be
  // UNREPAIRABLE. A red here means the probe itself stopped working, which is
  // how the 15-hour red main happened in the first place.
  ['Merge-queue repairability probe control (mutation)', 'node scripts/check-regen-repairable.test.mjs'],
  // DEPLOY-REGEN-RACE-1: the control for scripts/check-deploy-superseded.mjs, the
  // classifier deploy-to-dreamhost.yml's `supersede` job runs on main. That script
  // is main-only by construction (there is no regen bot to race on a branch), so
  // it is CI_ONLY in check-workflow-gate-parity.mjs and THIS is where it gets its
  // pre-push coverage. Polarity is inverted from a normal gate: the outcome it can
  // grant is a STAND-DOWN, so the load-bearing case is that a genuinely stale
  // artifact the regen cannot repair yields superseded=FALSE — i.e. Deploy still
  // reds. A green here is what keeps this from being a disabled deploy gate. Its
  // last block also re-derives the gate set from the real workflow, so removing
  // those steps (or breaking the parse) goes red here rather than on main.
  ['Deploy supersede classifier control (mutation + live derivation)', 'node scripts/check-deploy-superseded.test.mjs'],
  // SERVED-EGRESS-CHECK-1: the control for scripts/check-served-egress.mjs, the
  // post-deploy smoke step deploy-to-dreamhost.yml runs against the LIVE site.
  // That script is main-only by construction (a branch push has no deployment
  // of itself to compare served bytes against), so it is CI_ONLY in
  // check-workflow-gate-parity.mjs and THIS fixture proof is where it gets its
  // pre-push coverage — same shape as the deploy-supersede control above. RED
  // controls: the exact art-129 incident shape (Cloudflare Web Analytics
  // beacon in served bytes), a served-but-not-source external ref, a sha256
  // mismatch vs deploy-checksums.txt, all 10 row patterns, and the stale-cache
  // downgrade (beacon on a HIT-class copy + clean unique-key refetch is a WARN,
  // not a red). No network: every control runs the real exported detectors
  // against synthetic bodies.
  ['Served-egress detector control (RED/GREEN fixtures, SERVED-EGRESS-CHECK-1)', 'node scripts/check-served-egress.test.mjs'],
  // DUP-TABLE-HASH-GATE-1: a regulatory schedule vendored into more than one
  // kernel (the 2026-08-21 time-decaying-constants audit's phantom 2025 QM/HOEPA
  // row shipped identically fabricated into art-218/art-220/art-234) can pass a
  // per-kernel SIDEBYSIDE check against a pinned source text and still diverge
  // from its own sibling copy — SIDEBYSIDE never puts the two copies next to
  // each other. This gate does: scripts/shared-tables.json declares closed sets
  // of "this schedule lives in these kernels' named consts, compare these cells
  // across these years", and the checker statically extracts each kernel's
  // module-private const (no import/eval/Function — SO #34's security rider)
  // and byte-compares the declared cells. Scope is DECLARED sets only.
  ['Shared vendored-table convergence (DUP-TABLE-HASH-GATE-1)', 'node scripts/check-shared-tables.mjs --check'],
  ['Shared vendored-table convergence control (mutation)', 'node scripts/check-shared-tables.test.mjs'],
  // TWO AXES since WORKFLOW-GATE-PARITY-ASSERT-1 (2026-08-23): PRESENCE (does CI
  // run a node gate preflight doesn't?) and STATUS (is the same gate advisory at
  // one call site and blocking at another, in a context both can reach?). Variant
  // 4 of the family MERGEQUEUE-GATE-PARITY-1 proved: "is this gate blocking?" is
  // decided per call site, not as a property of the gate. Divergence is allowed —
  // it just has to be DECLARED, so a session reading a local ⚠ ADVISORY can find
  // out that a required CI context runs the same gate hard (SO #54).
  ['Workflow gate parity (no CI↔preflight drift)', 'node scripts/check-workflow-gate-parity.mjs'],
  // The CONTROL for the status axis (SO #40b / GATE-SELFTEST-META-1): a comparison
  // over two text extractions can quietly compare NOTHING and report "consistent",
  // which reads exactly like a clean repo. Every case is a mutation control; the
  // ABSENCE cases (stale declaration, argument drift, uncalled gate, unparseable
  // `on:` block, an unmodelled softener) are the ones this family is made of.
  ['Workflow gate parity controls (status + reverse-presence axes, mutation)', 'node scripts/check-workflow-gate-parity.test.mjs'],
  // CONTRACT-CLAIM-COVERAGE-1: the mirror of RULINGS 2026-08-22's "no gate without a
  // normative source" — no normative source without an enforcement disposition. Asserts
  // every CONTRACT.md §15 claim row names a gate that EXISTS, or the honest values
  // DISCIPLINE / UNTESTABLE. It is not a coverage mandate: both honest values pass, and
  // the defect is a claim with no disposition (or one naming a gate that isn't there,
  // which reads as enforcement and enforces nothing — the audit's F2 "gate-name theater").
  ['CONTRACT §15 claim coverage (every claim disposed)', 'node scripts/check-contract-claim-coverage.mjs'],
  // The paired controls (GATE-SELFTEST-META-1 form (b)). Two parser bugs inherited from
  // spec-gate-coverage.mjs are proven fixed against the LEGACY parser on every run —
  // an empty Gate cell (which the legacy `.filter(Boolean)` deletes, shifting the verdict
  // into the gate column, so the exact defect this gate exists to catch was the one input
  // that silently passed) and an escaped `\|` inside a cell.
  ['CONTRACT §15 claim-coverage controls (parser fixes, RED+GREEN)', 'node scripts/check-contract-claim-coverage.mjs --self-test'],
  // The CONTROL for the L1 chain edge-contract checker — not a check on the estate. In-memory
  // fixture chains (right kernels / wrong edge must fail, known-good must pass) plus mutation
  // controls that flip each fact and require the verdict to move. Hard here because a red
  // selftest means the tool itself is broken — same shape as the "FV floor coverage fixture
  // proof" entry above. The checker's own chain verdicts stay ADVISORY (block below).
  ['Chain L1 edge-contract selftest (CHAIN-FV-L1-1)', 'node scripts/check-chain-edge-contracts.selftest.mjs'],
  // The CONTROL for the L2 chain contract-composition checker (CHAIN-FV-L2-1) — same shape as the
  // L1 selftest above: in-memory fixtures (§5.1's re-expressed L1 cases + the four synthetic
  // controls) plus mutation controls that flip a bound/enum/unit/x-source digest and require the
  // verdict to move. Hard here because a red selftest means the tool itself is broken. The
  // checker's own chain verdicts stay ADVISORY-on-existing / HARD-on-new-changed (block below).
  ['Chain L2 contract-composition selftest (CHAIN-FV-L2-1)', 'node scripts/check-chain-l2-contracts.selftest.mjs'],
  // CHAIN-FV-L2-G-RESCOPE-3: the derived output-contract sidecars must stay in sync with the fixtures
  // they are derived from. --check re-derives and diffs; a red means a fixture changed without the
  // sidecar being regenerated (`node scripts/gen-output-schema.mjs`). Hard because a stale sidecar is
  // a stale witness domain the L2-G checker would silently trust.
  ['Output-contract sidecars in sync with fixtures (CHAIN-FV-L2-G-RESCOPE-3)', 'node scripts/gen-output-schema.mjs --check --quiet'],
  // Standalone fixture checks; keep these out of QUICK_GATES.
  ['WebMCP optional-null handling', 'node --test scripts/gen-webmcp-registrations.null-normalize.test.mjs'],
  ['WebMCP manifest-backed inputs', 'node --test scripts/gen-webmcp-registrations.manifest-fallback.test.mjs'],
  ['Receipt bundle generation fixtures', 'node --test scripts/gen-receipt-bundles.test.mjs'],
  ['Receipt bundle subject inventory', 'node --test scripts/receipt-bundle-attest-subjects.test.mjs'],
  ['Infrastructure registry inclusion', 'node scripts/gen-infra-registry.test.mjs'],
  ['Hub category resolution', 'node --test scripts/_hub-categories.selftest.mjs'],
  ['Chain page markdown twins', 'node --test scripts/gen-page-md-twins.test.mjs'],
  ['Obligation span comparison', 'node scripts/compare-obligation-spans.selftest.mjs'],
  ['Estate map privacy wording', 'node scripts/gen-estate-map.privacy-stance.test.mjs'],
  ['Count prose detection', 'node scripts/check-count-prose.test.mjs'],
  ['Hub card count phrases', 'node scripts/counts-hub-phrase.test.mjs'],
  ['Preflight slow-gate thresholds', 'node scripts/check-slow-gates.test.mjs'],
];

// QUEUE-SELFTEST-OWN-JOB-1: apply PREFLIGHT_DERIVED_SELFTEST_LEG to the one
// DERIVED-SET-SELFTEST-1 entry. DSELF_REAL_ENTRY is that entry as the default ('all')
// list builds it: the real command when DERIVED_REGEN_LIVE_SCOPE_TOUCHED, else its own
// no-path-touched notRun. Under 'skip' a real entry is swapped, in place and under the
// same label, for a notRun naming the job that runs it; an already-notRun entry stays
// as it is. 'only' leaves GATES alone and narrows the run list below.
const DSELF_IDXS = GATES.map(([l], i) => (l.startsWith(DSELF_GATE_LABEL_PREFIX) ? i : -1)).filter((i) => i !== -1);
if (DSELF_IDXS.length !== 1) {
  console.error(`❌ derived-selftest-leg scoping: ${DSELF_IDXS.length} GATES entries match label prefix "${DSELF_GATE_LABEL_PREFIX}" (expected exactly 1) — refusing to scope a list this file cannot account for.`);
  process.exit(2);
}
const DSELF_IDX = DSELF_IDXS[0];
const DSELF_REAL_ENTRY = GATES[DSELF_IDX];
const DSELF_SKIP_ENTRY = [DSELF_REAL_ENTRY[0], 'node -e "1"',
  { notRun: `PREFLIGHT_DERIVED_SELFTEST_LEG=skip: the live regen selftest runs in .github/workflows/scripts-verify.yml’s ${DSELF_JOB} job (timeout 90; scripts-verify / required needs it to be exactly success on merge_group/workflow_dispatch); this leg runs every other gate` }];
if (DSELF_LEG === 'skip' && !DSELF_REAL_ENTRY[2]?.notRun) GATES[DSELF_IDX] = DSELF_SKIP_ENTRY;

// The one inline gate that lives below the loop rather than in GATES. Named once
// here so the totals can be derived from the real run list instead of a literal.
const MFSTSEC_LABEL = 'mfstSec presence (every tool)';
// SCRIPTS-VERIFY-TIER-SHARD-1: the RUN LIST. Identical to GATES (same array —
// the loops below cannot tell the difference) unless PREFLIGHT_TIER_LEG=only
// scoped this invocation to the tier leg alone, in which case exactly that one
// entry runs (and the inline mfstSec check below sits out with it). Default
// and 'skip' scopes run the whole list — unchanged.
// AFFECTED-GATES-PREPUSH-1 (2026-11-05, Tim: "build it correct the first time"):
// `--affected` narrows the run list to the full-suite gates that judge the
// path classes this branch touches (vs merge-base origin/main). It exists
// because builders ran only `--quick` before pushing, and measured 2026-11-05,
// ~30 of 52 red PRs first-failed on a gate --quick does not contain but that
// runs in seconds to a minute on the PR's own files (flags-computed, R4
// null-class, flag-mirror, clause digest, kernel preflight, server card,
// WebMCP freshness). research/HEAL-ROWS-VS-FIRST-TIME-RIGHT-2026-11-05.md.
// The pre-push hook runs it after --quick for content diffs. It removes NO
// gate from the full suite, which still runs in CI on the PR head and the
// merge_group tree. Gate-machinery controls (selftests, fixture proofs,
// mutation controls) are skipped here: a diff that touches gate machinery
// already gets the push-safety leg instead (prepush-full-trigger.mjs).
// Selection logic + tests: scripts/lib/affected-gates.mjs (+ .test.mjs).
// PREPUSH-HYGIENE-ALWAYS-1: `--affected` never selects 0 gates. The whole-repo
// hygiene set (AFFECTED_HYGIENE_CMDS in scripts/lib/affected-gates.mjs) always runs;
// an empty or undeterminable touched set falls back to it with a loud notice.
// `--hygiene` runs that set alone (the hook uses it on the push-safety leg, which
// does not already contain it). Both share the --affected reporting path.
const HYGIENE_ONLY = process.argv.includes('--hygiene');
const AFFECTED = process.argv.includes('--affected') || HYGIENE_ONLY;
// The touched set: committed work vs merge-base(origin/main, HEAD), plus, when NOT
// running inside the pre-push hook, staged + unstaged + untracked files. A hook run
// judges the commits being pushed; a hand run (a builder checking before commit)
// must see work that is not committed yet. null = could not be determined.
const IN_PUSH_HOOK = process.env.MUTATION_TIER_IN_HOOK === '1';
function affectedChangedFiles() {
  const lines = (out) => out.split('\n').map((l) => l.trim()).filter(Boolean);
  try {
    const base = execSync('git merge-base origin/main HEAD', { cwd: REPO, env, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }).trim();
    const files = new Set(lines(execSync(`git diff --name-only --diff-filter=d ${base} HEAD`, { cwd: REPO, env, encoding: 'utf8' })));
    if (!IN_PUSH_HOOK) {
      for (const cmd of ['git diff --name-only --diff-filter=d HEAD', 'git diff --name-only --diff-filter=d --cached', 'git ls-files --others --exclude-standard']) {
        for (const f of lines(execSync(cmd, { cwd: REPO, env, encoding: 'utf8' }))) files.add(f);
      }
    }
    return [...files];
  } catch {
    return null; // undeterminable: affectedPlan falls back to the hygiene set, loudly
  }
}
let AFFECTED_NOTE = '';
let AFFECTED_LOUD = false;
function affectedRunList(gates) {
  // A renamed or removed hygiene command would silently shrink the always-on set.
  const missing = missingHygiene(gates);
  if (missing.length) {
    console.error(`❌ --affected: always-on hygiene command(s) no longer in GATES: ${missing.join(', ')}. Update AFFECTED_HYGIENE_CMDS in scripts/lib/affected-gates.mjs.`);
    process.exit(2);
  }
  if (HYGIENE_ONLY) {
    const picked = affectedPlan(gates, []).picked;
    AFFECTED_NOTE = `--hygiene: only the ${picked.length} always-on whole-repo hygiene gates`;
    return picked;
  }
  const plan = affectedPlan(gates, affectedChangedFiles());
  AFFECTED_NOTE = plan.note;
  AFFECTED_LOUD = plan.loud && !HYGIENE_ONLY;
  return plan.picked;
}
// QUEUE-SELFTEST-OWN-JOB-1: PREFLIGHT_DERIVED_SELFTEST_LEG=only narrows the same way,
// to the one DERIVED-SET-SELFTEST-1 entry (checked against --affected / --shard below).
if (DSELF_LEG === 'only' && AFFECTED) {
  console.error('❌ PREFLIGHT_DERIVED_SELFTEST_LEG=only cannot combine with --affected / --hygiene — refusing to guess.');
  process.exit(2);
}
const FULL_RUN_GATES = TIER_LEG === 'only'
  ? GATES.filter(([l]) => l.startsWith(TIER_GATE_LABEL_PREFIX))
  : DSELF_LEG === 'only' ? [DSELF_REAL_ENTRY]
  : AFFECTED ? affectedRunList(GATES) : GATES;
if (AFFECTED) {
  console.log(`▶ ${HYGIENE_ONLY ? '--hygiene' : '--affected'} (PREPUSH-HYGIENE-ALWAYS-1): ${AFFECTED_NOTE}. The full suite still runs in CI.`);
  if (AFFECTED_LOUD) console.log('⚠⚠⚠ --affected could not scope this diff. It did NOT select 0 gates; it fell back to the hygiene set. Do not read this as a diff-scoped green.');
}

// SERIAL_GATES (PREFLIGHT-PARALLEL-FAILFAST-1, see the pool comment further down):
// labels matching a prefix are pulled out of the pool and run one at a time, in
// list order, ahead of it. Declared here because the shard plan below pins them.
const SERIAL_GATES_PREFIXES = [
  // 'Mutation tier floor' — run-mutation-tier.mjs is the ONLY gate in GATES
  // whose contract is "mutate a kernel copy, run the suite, revert": it never
  // shares the machine with a peer gate. Every other entry is a read-only
  // checker over the working tree or a self-test that mutates only its own
  // mkdtemp()/tmpdir() fixture (shared scratch candidates were audited:
  // ensureS18PrDerivedRoot() and MERGE_GROUP_DERIVED_ROOT both assemble their
  // ephemeral tree synchronously and memoize it before any subprocess spawns,
  // so two gates can never race its build) — and PREFLIGHT-KEEPGOING-1 has
  // run the whole list concurrently at cap 8 since 2026-08 with zero
  // shared-scratch collisions. The set starts at exactly one entry: the one
  // deliberate mutator.
  'Mutation tier floor',
];

// ── CI-PREFLIGHT-SHARD-1: `--shard i/N` (or PREFLIGHT_SHARD=i/N) ─────────────
// The FULL run list above is computed exactly as an unsharded run computes it,
// then partitioned by scripts/lib/preflight-shard.mjs and this invocation keeps
// only shard i's entries, in declaration order. Every shard derives the same plan
// from the same tree, so across i = 0..N-1 every gate runs exactly once.
// Balance comes from scripts/ci/preflight-gate-timings.json when present
// (round-robin by label otherwise); weights never select, skip or reorder a gate.
// Ordering-dependent work stays together on shard 0:
//   • SERIAL_GATES_PREFIXES (the mutation-tier floor, the one gate that mutates a
//     kernel copy and must never share the machine with a peer gate);
//   • the inline mfstSec check and every post-loop block (L1/L2 chain contracts,
//     the AIN Bridge drift BLOCKING check, the advisory reports), which read the
//     tree once after the loop and are not GATES entries.
// The regen-repairable probe and the covered-red classification run on EVERY
// shard over that shard's own advisory/covered reds, because they consume
// results only the shard that ran the gate holds.
// Unset (every local run and the pre-push hook) = byte-identical behaviour.
// `--shard-plan N` prints the whole list, the N shard lists and both union checks —
// the once-only gate union and, since PROPTEST-FLOOR-SHARD-1, the parity of the
// replicated floor gate's N slices against the unsharded test list (diff must be
// empty) — then exits without running a gate.
const SHARD_ARG_IDX = process.argv.indexOf('--shard');
const SHARD_SPEC = SHARD_ARG_IDX !== -1 ? (process.argv[SHARD_ARG_IDX + 1] || '') : (process.env.PREFLIGHT_SHARD || '');
const SHARD_PLAN_IDX = process.argv.indexOf('--shard-plan');
const SHARD_PLAN_COUNT = SHARD_PLAN_IDX !== -1 ? Number(process.argv[SHARD_PLAN_IDX + 1]) : null;
const SHARD = SHARD_SPEC ? parseShardSpec(SHARD_SPEC) : null;
if (SHARD_SPEC && !SHARD) {
  console.error(`❌ --shard / PREFLIGHT_SHARD="${SHARD_SPEC}" is not i/N with 0 <= i < N — refusing to guess (CI-PREFLIGHT-SHARD-1).`);
  process.exit(2);
}
if (SHARD_PLAN_IDX !== -1 && !(Number.isInteger(SHARD_PLAN_COUNT) && SHARD_PLAN_COUNT >= 1)) {
  console.error('❌ --shard-plan needs a shard count N >= 1 (e.g. --shard-plan 4).');
  process.exit(2);
}
if ((SHARD || SHARD_PLAN_IDX !== -1) && (QUICK || PUSH_SAFETY || AFFECTED || TIER_LEG === 'only' || DSELF_LEG === 'only')) {
  console.error('❌ --shard / --shard-plan partitions the FULL suite only; it cannot combine with --quick, --push-safety, --affected, PREFLIGHT_TIER_LEG=only or PREFLIGHT_DERIVED_SELFTEST_LEG=only.');
  process.exit(2);
}
const SHARD_TIMINGS_PATH = resolve(REPO, 'scripts', 'ci', 'preflight-gate-timings.json');
const shardPinned = (label) => SERIAL_GATES_PREFIXES.some((p) => label.startsWith(p));
// PROPTEST-FLOOR-SHARD-1: the floor gate is REPLICATED — planShards marks it -1
// (every shard keeps it; each executes its own slice of the estate) and charges its
// recorded weight to every shard's load up front, so the other gates still balance
// against what each shard really carries.
const shardReplicated = (label) => label === PROPFLOOR_GATE_LABEL;
function shardPlanFor(count) {
  const timings = loadTimings(SHARD_TIMINGS_PATH);
  return { timings, owner: planShards(FULL_RUN_GATES.map(([l]) => l), count, { timings, pinned: shardPinned, replicated: shardReplicated }) };
}
// PROPTEST-FLOOR-SHARD-1: the replicated gate's command carries this shard's own i/N
// suffix, so the digest (equal on every shard of one run) hashes the command with the
// suffix stripped — the partition identity, not the per-shard command, must agree.
const SHARD_INVARIANT_COMMAND = (c) => c.replace(/ --shard \d+\/\d+$/, '');
// The digest every shard prints: equal digests = the shards partitioned the same list.
const FULL_LIST_SHA = createHash('sha256').update(FULL_RUN_GATES.map(([l, c]) => `${l}\t${SHARD_INVARIANT_COMMAND(c)}`).join('\n')).digest('hex').slice(0, 16);
// PROPTEST-FLOOR-SHARD-1: the slice listing the parity gate diffs. Runs the runner's
// own deterministic selection (--print-slice never executes a floor file), so the
// union proof below is computed from exactly what a shard would keep, not from a
// re-derived copy of the partition.
function propFloorSliceList(spec) {
  const args = ['scripts/run-proptests.mjs', '--print-slice'];
  if (spec) args.push('--shard', spec);
  const r = spawnSync(process.execPath, args, { cwd: REPO, encoding: 'utf8' });
  if (r.status !== 0 || r.error) {
    console.error(`❌ --shard-plan: run-proptests.mjs --print-slice${spec ? ` --shard ${spec}` : ''} did not answer cleanly (exit ${r.status ?? '?'}) — refusing to assert slice parity blind.\n${r.stderr || r.stdout || ''}`);
    process.exit(1);
  }
  return (r.stdout || '').split('\n').map((s) => s.trim()).filter((s) => s.endsWith('.proptest.mjs')).sort();
}
if (SHARD_PLAN_IDX !== -1) {
  const { timings, owner } = shardPlanFor(SHARD_PLAN_COUNT);
  const whole = [...FULL_RUN_GATES.map(([l]) => l), MFSTSEC_LABEL];
  const union = [];
  console.log(`SHARD-PLAN N=${SHARD_PLAN_COUNT} balance=${timings ? 'timings' : 'round-robin'} full-list-sha=${FULL_LIST_SHA} event=${process.env.GITHUB_EVENT_NAME || '<local>'} merge_group_derived_root=${MERGE_GROUP_DERIVED_ROOT ? 'set' : 'unset'} main_context=${MAIN_CONTEXT}`);
  console.log(`WHOLE ${whole.length}`);
  for (const l of whole) console.log(`  W\t${l}`);
  for (let s = 0; s < SHARD_PLAN_COUNT; s++) {
    const mine = FULL_RUN_GATES.filter((_, i) => owner[i] === s || owner[i] === -1).map(([l]) => l);
    if (s === 0) mine.push(MFSTSEC_LABEL);
    const est = mine.reduce((a, l) => a + (timings && Number.isFinite(timings[l]) ? timings[l] : 0), 0);
    console.log(`SHARD ${s}/${SHARD_PLAN_COUNT} ${mine.length} gate(s), recorded ${(est / 1000).toFixed(1)} s${s === 0 ? ' (+ the post-loop checks)' : ''}`);
    for (const l of mine) console.log(`  S${s}\t${l}`);
    union.push(...mine);
  }
  // PROPTEST-FLOOR-SHARD-1: the replicated floor gate appears in the union once per
  // shard BY CONSTRUCTION (it is kept everywhere on purpose), so the once-only union
  // check runs over the non-replicated labels, and the replicated gate's own parity —
  // the union of the N slices equals the unsharded test list exactly, each floor file
  // once — is asserted as a gate right below (SO #41: a gate, not prose in a row).
  const onceOnly = (labels) => [...new Set(labels.filter((l) => l !== PROPFLOOR_GATE_LABEL))].sort();
  const floorOwners = FULL_RUN_GATES.map(([l], i) => (l === PROPFLOOR_GATE_LABEL ? owner[i] : null)).filter((v) => v !== null);
  const replicatedEverywhere = floorOwners.length > 0 && floorOwners.every((o) => o === -1);
  const onceOk = JSON.stringify(onceOnly(union)) === JSON.stringify(onceOnly(whole)) && replicatedEverywhere;
  console.log(`UNION ${onceOnly(union).length} vs WHOLE ${onceOnly(whole).length} once-only labels: ${JSON.stringify(onceOnly(union)) === JSON.stringify(onceOnly(whole)) ? 'EQUAL (every once-only gate in exactly one shard)' : 'MISMATCH'}; replicated "${PROPFLOOR_GATE_LABEL}" kept by every shard: ${replicatedEverywhere ? 'YES' : 'NO'}`);
  // Slice parity (PROPTEST-FLOOR-SHARD-1): what the N shards would keep vs what an
  // unsharded run executes, from the runner's own --print-slice selection.
  const sliceFull = propFloorSliceList(null);
  const perSlice = [];
  const sliceUnion = [];
  for (let s = 0; s < SHARD_PLAN_COUNT; s++) {
    const list = propFloorSliceList(`${s}/${SHARD_PLAN_COUNT}`);
    perSlice.push(list.length);
    sliceUnion.push(...list);
  }
  const setFull = new Set(sliceFull);
  const setUnion = new Set(sliceUnion);
  const diff = [...sliceFull.filter((f) => !setUnion.has(f)), ...sliceUnion.filter((f) => !setFull.has(f))];
  const slicesOk = diff.length === 0;
  console.log(`PROPTEST-SLICE-UNION unsharded=${sliceFull.length} slices=${JSON.stringify(perSlice)} union=${sliceUnion.length}: ${slicesOk ? 'EQUAL (diff empty — every floor file in exactly one slice)' : 'MISMATCH'}`);
  if (!slicesOk) for (const f of diff.slice(0, 20)) console.log(`  SLICE-DIFF\t${f}`);
  // QUEUE-SELFTEST-OWN-JOB-1 union invariant: what EXECUTES across the shards (entries
  // without notRun, by label + command) plus, under 'skip', the
  // scripts-verify-derived-selftest job's 'only' entry, must equal what executes in the
  // default ('all') list, each gate exactly once. The label sets are already equal (the
  // skip entry keeps its label), so this checks the commands: a skip that dropped the
  // selftest without the job carrying it, or ran it in both places, is a MISMATCH.
  const execKey = ([l, c, o]) => (o && o.notRun ? null : `${l}\t${SHARD_INVARIANT_COMMAND(c)}`);
  const allList = FULL_RUN_GATES.map((g, i) => (i === DSELF_IDX ? DSELF_REAL_ENTRY : g));
  const expectExec = allList.map(execKey).filter(Boolean).sort();
  const gotExec = [];
  for (let s = 0; s < SHARD_PLAN_COUNT; s++) {
    FULL_RUN_GATES.forEach((g, i) => {
      if ((owner[i] === s || (owner[i] === -1 && s === 0)) && execKey(g)) gotExec.push(execKey(g));
    });
  }
  const onlyLeg = DSELF_LEG === 'skip' ? [DSELF_REAL_ENTRY] : [];
  for (const g of onlyLeg) if (execKey(g)) gotExec.push(execKey(g));
  gotExec.sort();
  const dselfOk = JSON.stringify(gotExec) === JSON.stringify(expectExec);
  const shardDself = FULL_RUN_GATES[DSELF_IDX];
  console.log(`DERIVED-SELFTEST-LEG leg=${DSELF_LEG} selftest-in-shards=${shardDself[2]?.notRun ? 'notRun' : 'runs'} (${shardDself[1]}) only-job=${onlyLeg.length ? `${DSELF_JOB} runs (${DSELF_REAL_ENTRY[2]?.notRun ? 'notRun: no path touched' : DSELF_REAL_ENTRY[1]})` : 'not used'} executed shards+job=${gotExec.length} vs all=${expectExec.length}: ${dselfOk ? 'EQUAL (every executed gate exactly once)' : 'MISMATCH'}`);
  if (!dselfOk) {
    const ge = new Set(gotExec), ex = new Set(expectExec);
    for (const k of expectExec.filter((k) => !ge.has(k)).slice(0, 10)) console.log(`  DSELF-MISSING\t${k}`);
    for (const k of gotExec.filter((k) => !ex.has(k)).slice(0, 10)) console.log(`  DSELF-EXTRA\t${k}`);
    // Same keys, different multiplicity (a gate run in both a shard and the job).
    if (!expectExec.some((k) => !ge.has(k)) && !gotExec.some((k) => !ex.has(k))) console.log(`  DSELF-COUNT\tsame gates, ${gotExec.length} executions vs ${expectExec.length}: something runs twice`);
  }
  // QUEUE-SELFTEST-OWN-JOB-2 event shape: on pull_request the derived-selftest job (not
  // a shard) now runs the selftest, and it must run the SCOPED command
  // (DERIVED-SET-SCOPE-PR-1129), never the full scan. With GITHUB_EVENT_NAME=pull_request,
  // a safe base ref and no DERIVED_REGEN_LIVE_FULL=1, the job's real entry must carry
  // ` --changed origin/<base>`; a full-scan entry there is a SCOPE-MISMATCH. Off
  // pull_request (or when the entry is its own no-path-touched notRun) this prints n/a.
  const evName = process.env.GITHUB_EVENT_NAME || '';
  const dselfReal = !DSELF_REAL_ENTRY[2]?.notRun;
  const wantScope = evName === 'pull_request' && dselfReal && process.env.DERIVED_REGEN_LIVE_FULL !== '1'
    ? derivedRegenLiveChangedRef(null, process.env) : null;
  const scopeOk = !wantScope || DSELF_REAL_ENTRY[1].endsWith(` --changed ${wantScope}`);
  console.log(`DERIVED-SELFTEST-SCOPE event=${evName || '<none>'} entry=${dselfReal ? DSELF_REAL_ENTRY[1] : 'notRun (no derived path touched)'}: ${wantScope ? (scopeOk ? `SCOPED (--changed ${wantScope})` : `SCOPE-MISMATCH (pull_request must pass --changed ${wantScope})`) : 'n/a (scoping asserted on pull_request only)'}`);
  process.exit(onceOk && slicesOk && dselfOk && scopeOk ? 0 : 1);
}
const SHARD_OWNER = SHARD ? shardPlanFor(SHARD.count).owner : null;
// PROPTEST-FLOOR-SHARD-1: owner -1 is the replicated marker — every shard keeps that
// gate (and it self-scopes to this shard's slice via the command suffix above).
const RUN_GATES = SHARD ? FULL_RUN_GATES.filter((_, i) => SHARD_OWNER[i] === SHARD.index || SHARD_OWNER[i] === -1) : FULL_RUN_GATES;
// Shard 0 (or an unsharded run) carries the inline mfstSec check and the post-loop blocks.
const SHARD_OWNS_POSTLOOP = !SHARD || SHARD.index === 0;
if (SHARD) {
  console.log(`▶ preflight shard ${SHARD.index}/${SHARD.count} (CI-PREFLIGHT-SHARD-1): ${RUN_GATES.length} of ${FULL_RUN_GATES.length} gates${SHARD_OWNS_POSTLOOP ? ' + the inline and post-loop checks' : ''}; full-list sha ${FULL_LIST_SHA} (equal on every shard of one run); balance ${loadTimings(SHARD_TIMINGS_PATH) ? 'by recorded timings' : 'round-robin'}.`);
}
if (TIER_LEG === 'only' && RUN_GATES.length !== 1) {
  console.error(`❌ tier-leg scoping: PREFLIGHT_TIER_LEG=only matched ${RUN_GATES.length} GATES entries by label prefix "${TIER_GATE_LABEL_PREFIX}" (expected exactly 1) — refusing to run a scope this file cannot account for.`);
  process.exit(2);
}
// QUEUE-SELFTEST-OWN-JOB-1: PREFLIGHT_DERIVED_SELFTEST_LEG=only is the same kind of
// single-gate scope, so it shares the guard (no inline mfstSec, no post-loop reports).
const DSELF_ONLY_SCOPE = DSELF_LEG === 'only';
if (DSELF_ONLY_SCOPE && RUN_GATES.length !== 1) {
  console.error(`❌ derived-selftest-leg scoping: PREFLIGHT_DERIVED_SELFTEST_LEG=only built ${RUN_GATES.length} run-list entries (expected exactly 1) — refusing to run a scope this file cannot account for.`);
  process.exit(2);
}
const TIER_ONLY_SCOPE = TIER_LEG === 'only' || DSELF_ONLY_SCOPE; // read by the inline mfstSec guard below
// PREFLIGHT-KEEPGOING-1: the run list is GATES plus that inline check. DERIVED at
// runtime — a gate added to GATES raises this by itself, and nothing anywhere
// hardcodes how many gates preflight runs.
const RUN_LIST_SIZE = RUN_GATES.length + (TIER_ONLY_SCOPE || !SHARD_OWNS_POSTLOOP ? 0 : 1);

// PREFLIGHT-VERDICT-FILE-1: at a real run's exit (pass or fail, --keep-going included)
// write <repo>/.tmp/preflight-verdict.json so a resume can skip a preflight that already
// passed at this head. A SIGTERM/SIGKILL does not fire the 'exit' event, so a killed run
// writes nothing: a missing or older file means "no verdict". .tmp/ is gitignored.
// Informational only; it changes no gate and no exit code. (The self-test extracts this
// block between its markers to drive the real code in a child process.)
// VERDICT-BEGIN
function writeVerdictFile(root, v) {
  mkdirSync(join(root, '.tmp'), { recursive: true });
  // D4: temp file in the same directory, then rename into place: a reader sees the old
  // file or the new one, never a torn write.
  const finalPath = join(root, '.tmp', 'preflight-verdict.json');
  const tmpPath = `${finalPath}.${process.pid}.tmp`;
  writeFileSync(tmpPath, JSON.stringify(v, null, 2) + '\n');
  renameSync(tmpPath, finalPath);
}
function installVerdictWriter(root, ctx) {
  // D3: a verdict is only ever left by a run that reached its own exit. Remove any stale
  // file now, so a killed or refused run leaves none behind (never an old pass).
  try { unlinkSync(join(root, '.tmp', 'preflight-verdict.json')); } catch { /* none there */ }
  // D4: identity of this run, matched by a reader against what it launched.
  const runId = `${process.pid}-${Date.now()}`;
  // PREFLIGHT-VERDICT-READER-1: tree cleanliness is measured at preflight start AND again
  // at exit (D5). null = could not be measured (the reader treats it as not clean).
  const measureTree = () => {
    try {
      const por = execSync('git status --porcelain', { cwd: root, env: gitEnv(), stdio: ['ignore', 'pipe', 'ignore'] }).toString();
      // D7: ignore only the untracked scratch dir itself (`?? .tmp/`) or the verdict file at exactly
      // `.tmp/preflight-verdict.json`; a lookalike (`foo.tmp`, `sub/preflight-verdict.json`) counts as dirt.
      return por.split('\n').filter((l) => l.trim() && !/^\?\? \.tmp\/(?:preflight-verdict\.json)?$/.test(l.trimEnd())).length === 0;
    } catch { return null; }
  };
  const treeCleanStart = measureTree();
  // PREFLIGHT-VERDICT-READER-1-RESUME-1: HEAD at preflight start (null = unmeasurable), so a
  // commit made mid-run shows as head_start !== head.
  let headStart = null;
  try { headStart = execSync('git rev-parse HEAD', { cwd: root, env: gitEnv(), stdio: ['ignore', 'pipe', 'ignore'] }).toString().trim(); } catch { /* no head */ }
  // W5: the base the affected/changed scope was cut against, and the sha it resolved to at start.
  let baseSha = null;
  // (plain ref names only: the string goes through the shell, and cmd.exe treats ^ as an escape)
  if (ctx.baseRef && /^[\w./-]+$/.test(ctx.baseRef)) {
    try { baseSha = execSync(`git rev-parse --verify --quiet ${ctx.baseRef}`, { cwd: root, env: gitEnv(), stdio: ['ignore', 'pipe', 'ignore'] }).toString().trim() || null; } catch { /* unresolvable */ }
  }
  process.on('exit', (code) => {
    try {
      let head = null;
      try { head = execSync('git rev-parse HEAD', { cwd: root, env: gitEnv(), stdio: ['ignore', 'pipe', 'ignore'] }).toString().trim(); } catch { /* no head */ }
      let rs = [];
      try { rs = ctx.results() || []; } catch { /* ledger not yet initialised */ }
      const treeCleanExit = measureTree();
      const count = (s) => rs.filter((r) => r.state === s).length;
      writeVerdictFile(root, {
        schema: 1, // W12: bump on any field change so a reader can refuse a shape it does not know
        run_id: runId,
        head,
        head_start: headStart,
        shard: ctx.shard || null,
        tier_leg: ctx.tierLeg || 'all',
        exit: code,
        started: ctx.started,
        ended: new Date().toISOString(),
        mode: ctx.mode,
        leg: ctx.leg,
        // D5: clean means clean at start AND at exit (null if either was unmeasurable).
        tree_clean: treeCleanStart === true && treeCleanExit === true ? true : (treeCleanStart === null || treeCleanExit === null ? null : false),
        tree_clean_start: treeCleanStart,
        tree_clean_exit: treeCleanExit,
        expect_red: (ctx.expectRed || []).length > 0,
        expect_red_ids: ctx.expectRed || [],
        // D2: the denominator, the list identity, and all six ledger states.
        gates_total: ctx.runListSize ?? null,
        full_list_sha: ctx.fullListSha || null,
        gates_passed: count('PASS'),
        gates_failed: count('FAIL'),
        gates_expected_red: count('EXPECTED-RED'),
        gates_did_not_run: count('DID-NOT-RUN'),
        gates_advisory: count('ADVISORY'),
        gates_unavailable: count('UNAVAILABLE'),
        // D6a: what scope the derived-selftest gate ran at (the --changed ref, 'full', or 'full-forced').
        derived_selftest_scope: ctx.derivedScope || null,
        // D6b/c: env-driven context that changes classification or accounting at the same HEAD.
        main_context: ctx.mainContext === true,
        derived_root: ctx.derivedRoot === true, // merge_group DERIVED_ROOT present (presence only, never the path)
        keep_going: ctx.keepGoing === true,
        // W5: the resolved --changed ref (or origin/main for a bare --affected) and its sha.
        base_ref: ctx.baseRef || null,
        base_sha: baseSha,
      });
    } catch { /* best effort: never change the exit path */ }
  });
}
// VERDICT-END
// D1: --quick runs a ~13-gate subset, so it never writes (nor removes) a verdict.
if (!PUSH_SAFETY && !QUICK) {
  installVerdictWriter(REPO, {
    runListSize: RUN_LIST_SIZE,
    fullListSha: FULL_LIST_SHA,
    derivedScope: process.env.DERIVED_REGEN_LIVE_FULL === '1' ? 'full-forced' : (regenLiveChangedRef || 'full'),
    started: new Date().toISOString(),
    mode: AFFECTED ? 'affected' : (changedRef ? 'changed' : 'full'),
    leg: DSELF_LEG,
    mainContext: MAIN_CONTEXT,
    derivedRoot: Boolean(MERGE_GROUP_DERIVED_ROOT),
    keepGoing: KEEP_GOING,
    baseRef: changedRef || (AFFECTED ? 'origin/main' : null),
    shard: SHARD_SPEC || null,
    tierLeg: TIER_LEG,
    expectRed: EXPECT_RED,
    results: () => results,
  });
}

// PREFLIGHT-KEEPGOING-1: an --expect-red id that matches no gate would waive
// nothing while reading as diligence, so it is a hard error before any gate runs.
if (EXPECT_RED.length) {
  // AFFECTED-GATES-PREPUSH-1: the hook hands --quick and --affected the same
  // --expect-red ids, so under --affected an id is valid if it names ANY gate.
  // CI-PREFLIGHT-SHARD-1: same under --shard — the id may name a gate another shard owns.
  const labels = [...(AFFECTED || SHARD ? GATES : RUN_GATES).map(([l]) => l), ...(TIER_ONLY_SCOPE ? [] : [MFSTSEC_LABEL])];
  const unmatched = EXPECT_RED.filter((id) => !labels.some((l) => l.toLowerCase().includes(id.toLowerCase())));
  if (unmatched.length) {
    console.error(`❌ --expect-red: no gate label matches ${unmatched.map((u) => `"${u}"`).join(', ')}.`);
    console.error('   Match is a case-insensitive SUBSTRING of the gate label (e.g. "CGSHARD-1").');
    console.error('   Fix the id or drop the flag — a declaration that waives nothing is worse than none.');
    process.exit(2);
  }
}

let failed = null;
const timings = []; // [label, ms]
// ── PREFLIGHT-QUICK-1: the ≤90 s subset every builder runs before push ──────
// Fixed subset, fixed order (row PREFLIGHT-QUICK-1). This is a PRE-FLIGHT, not
// a replacement: it removes NO gate from the full suite and never affects any
// path above or below — when QUICK is unset, every line here is dead code.
const QUICK_REF = 'origin/main';
const QUICK_BUDGET_MS = 90_000;
const QUICK_GATES = [
  // 1. JS syntax gate on CHANGED files only (`git diff --name-only origin/main`,
  //    via the shared _changed-files-lib.js scoping: committed diff ∪ uncommitted
  //    diff ∪ working-tree status, fail-closed).
  ['JS syntax (CHANGED files, quick)', `node scripts/check_tools.js --changed ${QUICK_REF}`],
  // 2. The §18 ratchet — RED means "run --update-baseline and commit it".
  ['§18 compute-proof coverage (ratchet; new nodes exempt, main regen pins the baseline; RED = a known node regressed)', 'node scripts/check-compute-proof-coverage.mjs'],
  // 3. Tool-number uniqueness.
  ['Tool-number uniqueness (quick)', 'node scripts/check-tool-number-unique.mjs'],
  // 4. ID-collision gate, if present (PR-ID-COLLISION-GATE-1).
  ...(existsSync(resolve(REPO, 'scripts/check-id-collision.mjs'))
    ? [['ID-collision gate (quick, PR-ID-COLLISION-GATE-1)', 'node scripts/check-id-collision.mjs']]
    : []),
  // 5. Copy hallmarks, CHANGED scope.
  ['Copy hallmarks (§1.4, CHANGED scope, quick)', `node scripts/check-copy-hallmarks.mjs --changed ${QUICK_REF}`],
  // 5b. REGEN-VALIDATORS-IN-QUEUE-1 (mechanism B): source-shard description
  //     lint, CHANGED scope (pre-push/PR context). Catches a bad top-level
  //     `description` in a node/chain shard at push time — the exact edit that
  //     passed PR + queue and then killed main's derived regen 14 merges in a
  //     row on 2026-10-23 (PR #2349). CI full mode (all shards) runs in
  //     land-verify.yml's merge_group "Post-regen copy validators" step.
  [`Source-shard description lint (REGEN-VALIDATORS-IN-QUEUE-1, quick)`, `node scripts/check-copy-hallmarks.mjs --source-shards --changed ${QUICK_REF}`],
  // 6. PII banner. The script has no --changed scoping of its own, and a FULL
  //    scan measures ≈0.1 s — the full scan is a strict superset of "on changed
  //    tool HTML" and cheaper than porting a second diff-scope into it.
  ['PII banner exact text (full scan ≈0.1 s; supersedes CHANGED scope, quick)', 'node scripts/check-pii-banner.mjs'],
  // 7. chaingraph.json shard freshness. `--check` validates the assembled
  //    monolith against ALL shards — the changed-shard subset is implied by it,
  //    at the same ≈0.1 s cost.
  ['chaingraph.json shard freshness (CGSHARD-1, quick)', 'node scripts/assemble-chaingraph.mjs --check'],
  ['Scene-required, blocking for guide class (CHANGED scope, SCENE-REQUIRED-GATE-1)', `node scripts/sync-scene-kit.mjs --scene-required --changed ${QUICK_REF}`],
  // MANIFEST-NAME-LEN-PR-GATE-1 (2026-10-16): close the count-neutral hole in
  // the ceiling — a NEW manifest with an over-30 tool name passes --ceiling
  // whenever an old violation is removed in the same PR. --new-strict fails on
  // any manifest ADDED vs origin/main whose mcp_tool_definition.name exceeds
  // 30 chars; the 30 threshold, the 656 ceiling and the baseline are untouched.
  ['WebMCP name length, NEW manifests (quick)', `node scripts/check-webmcp-meta-budgets.mjs --new-strict --base ${QUICK_REF}`],
  ['WebMCP meta budgets ceiling (quick, WEBMCP-META-LINT-CEILING-1)', 'node scripts/check-webmcp-meta-budgets.mjs --ceiling'],
  // Proven-digest freeze: measured about 0.4 s (one git diff plus one cat-file batch over changed
  // node files only), well inside the 10 s bar for the quick subset.
  ['Proven-digest freeze (quick)', 'node scripts/check-proven-digest-freeze.mjs'],
  // MAIN-ONLY-PATHS-GATE-1: one git diff against merge-base(origin/main, HEAD); well under 1 s.
  ['Main-only derived paths (quick)', 'node scripts/check-main-only-paths.mjs'],
];

async function runQuickSuite(selfTest) {
  const t0 = Date.now();
  const red = [];
  const green = [];
  const waived = [];
  for (const [label, cmd] of QUICK_GATES) {
    process.stdout.write(`▶ ${label} … `);
    const g0 = Date.now();
    try {
      execSync(cmd, { cwd: REPO, env, stdio: ['ignore', 'pipe', 'pipe'] });
      console.log(`✓ (${Date.now() - g0}ms)`);
      green.push(label);
    } catch (e) {
      console.log(`✗ (${Date.now() - g0}ms)`);
      console.log('\n' + ((e.stdout?.toString() || '') + (e.stderr?.toString() || '')).trim() + '\n');
      // EXPECTRED-QUICK-GAP-1: --expect-red must bind the quick subset exactly as
      // it binds the full suite — a by-construction CGSHARD-1 red on a shard
      // branch is declared via the documented AINUM_EXPECT_RED hook route, and a
      // declaration the quick leg ignores is a waiver that waives nothing.
      // Measured live 2026-09-06: the hook ACK'd the declaration and still
      // blocked, because this exit path counted any red. Declared reds are
      // EXPECTED-RED (waived, named) and never stop the subset; undeclared reds
      // keep the fail-fast stop.
      const declared = expectedRedFor(label);
      if (declared) {
        console.log(`   [EXPECTED-RED via --expect-red ${declared}] — waived for this invocation only`);
        waived.push(label);
        continue;
      }
      red.push(label);
      break; // fail-fast, like the default full run
    }
  }
  const wallMs = Date.now() - t0;
  // The gates --quick did NOT run: every GATES entry whose command is not one of
  // the quick subset's, plus the inline mfstSec check. NAMED, never absorbed
  // (SO #34c) — a green --quick is a pre-flight verdict, never "preflight ran".
  const quickCmds = new Set(QUICK_GATES.map(([, c]) => c));
  const notRun = GATES.filter(([, c]) => !quickCmds.has(c)).map(([l]) => l);
  console.log('');
  console.log(`--quick: ${green.length}/${QUICK_GATES.length} quick gates green, ${waived.length} EXPECTED-RED (declared), wall time ${(wallMs / 1000).toFixed(1)} s (budget ${QUICK_BUDGET_MS / 1000} s).`);
  if (waived.length) console.log(`⚠ EXPECTED-RED (waived, this invocation only): ${waived.join(', ')}`);
  if (red.length) {
    console.log(`⛔ RED: ${red[0]}`);
    console.log('   Fix it and re-run. (A ceiling ratchet is fixed in your code, never by raising the pin: BUILD-RIGHT-FIRST-1.)');
  }
  console.log(`Gates NOT run by --quick (${notRun.length} of the full ${RUN_LIST_SIZE}-gate suite — run \`node scripts/preflight.mjs\` for all of them):`);
  let wrap = '';
  for (const l of notRun) {
    if (wrap.length && wrap.length + l.length + 2 > 100) { console.log('  ' + wrap); wrap = ''; }
    wrap += (wrap ? ', ' : '') + l;
  }
  if (wrap) console.log('  ' + wrap);
  if (selfTest) {
    const failures = [];
    // (a) SUBSET ORDER — the mandated fixed order, asserted structurally.
    const orderMarkers = ['JS syntax', 'compute-proof coverage', 'Tool-number uniqueness', 'ID-collision gate', 'Copy hallmarks', 'PII banner', 'shard freshness'];
    const quickLabels = QUICK_GATES.map(([l]) => l);
    let searchFrom = 0;
    let orderOk = true;
    for (const m of orderMarkers) {
      const idx = quickLabels.findIndex((l, i) => i >= searchFrom && l.includes(m));
      if (idx === -1) { orderOk = false; failures.push(`ordering: no gate matching "${m}" found at or after position ${searchFrom}`); break; }
      searchFrom = idx + 1;
    }
    if (orderOk) console.log('✓ --quick --self-test: subset ordering matches the mandated fixed order');
    // (b) BUDGET — the ≤90 s premise, measured on this very run.
    if (wallMs > QUICK_BUDGET_MS) failures.push(`budget: wall time ${(wallMs / 1000).toFixed(1)} s exceeds the ${QUICK_BUDGET_MS / 1000} s budget`);
    else console.log(`✓ --quick --self-test: wall time ${(wallMs / 1000).toFixed(1)} s is within the ${QUICK_BUDGET_MS / 1000} s budget`);
    // (c) CLEAN TREE — the documented control: with no UNCOMMITTED changes
    //     (git status --porcelain empty) every quick gate is green. Branch-vs-
    //     main drift is not dirt — a committed branch is exactly the state a
    //     builder self-tests in.
    let porcelain = 'undeterminable';
    try { porcelain = execSync('git status --porcelain', { cwd: REPO, env, encoding: 'utf8' }); } catch { /* leave sentinel */ }
    const dirtyCount = porcelain === 'undeterminable' ? -1 : porcelain.split('\n').filter(Boolean).length;
    if (dirtyCount === 0) {
      if (red.length || green.length !== QUICK_GATES.length) failures.push('clean tree: not every quick gate ran green');
      else console.log(`✓ --quick --self-test: clean tree (${green.length}/${QUICK_GATES.length} quick gates green)`);
    } else if (dirtyCount < 0) {
      console.log('(clean-tree assertion skipped — git status undeterminable)');
    } else {
      console.log(`(clean-tree assertion skipped — ${dirtyCount} uncommitted path(s) in the tree)`);
    }
    // (d) PRESENCE-CONDITIONAL GATE — check-id-collision.mjs included iff it exists.
    const idcPresent = existsSync(resolve(REPO, 'scripts/check-id-collision.mjs'));
    const idcIncluded = quickLabels.some((l) => l.includes('ID-collision gate'));
    if (idcPresent !== idcIncluded) failures.push('ID-collision gate presence mismatch (exists but omitted, or included but missing)');
    else console.log(`✓ --quick --self-test: ID-collision gate ${idcPresent ? 'present and included' : 'absent and correctly omitted'}`);
    // (e) PREPUSH-NARROW-1 — FULL ⊇ QUICK. The hook skips the quick leg when it runs
    //     the full suite; that is sound only while every quick gate has a same-or-wider
    //     GATES entry. A CHANGED-scoped quick command maps to its un-scoped base.
    const fullCmds = new Set(GATES.map(([, c]) => c));
    const uncovered = QUICK_GATES.filter(([, c]) => !fullCmds.has(c) && !fullCmds.has(c.replace(` --changed ${QUICK_REF}`, ''))).map(([l]) => l);
    if (uncovered.length) failures.push(`full ⊉ quick: no GATES entry covers: ${uncovered.join('; ')}`);
    else console.log(`✓ --quick --self-test: every quick gate is covered by a same-or-wider full-suite gate (hook may skip quick before full)`);
    if (failures.length) {
      for (const f of failures) console.error(`   ✗ ${f}`);
      console.error(`❌ --quick --self-test FAILED: ${failures.length} assertion(s) red.`);
      process.exit(1);
    }
    console.log('✅ --quick --self-test PASSED — ordering, ≤90 s budget, clean-tree and presence controls all green.');
  }
  // STALE-STAMP-QUICK-WIRE-1: report-only SHADOW leg (not a gate, never in QUICK_GATES, sunset 2026-12-06).
  // It cannot change the exit code below: the module never throws and this call is wrapped too.
  if (!red.length) {
    try { await (await import('./lib/stale-stamp-shadow.mjs')).runShadow({ repo: REPO, ref: QUICK_REF }); } catch { /* shadow never blocks */ }
  }
  process.exit(red.length ? 1 : 0);
}
if (QUICK) await runQuickSuite(process.argv.includes('--self-test'));

// ── PREPUSH-SAFETY-LEG-1: the --push-safety leg ─────────────────────────────
// The pre-push hook runs this instead of the LOCAL full suite whenever the diff
// touches gate machinery (scripts/**, .github/**, chaingraph/kernels/_*.mjs per
// scripts/prepush-full-trigger.mjs) — the very case where the ~660 s full run
// capped every builder's push on the one shared host. What this leg runs:
//   1. the ENTIRE quick set (QUICK_GATES, unchanged);
//   2. a secret scan over the changed files (private keys, cloud/API tokens,
//      committed .env content) — safety gates must run on EVERY push;
//   3. scripts/kernel-preflight.mjs --fast --keep-going for every kernel whose
//      chaingraph/kernels/<id>.kernel.mjs the diff touches;
//   4. the --self-test (where the script supports one) and node --test (where a
//      sibling <name>.test.mjs exists) of every changed scripts/*.mjs gate.
// Everything else waits for CI, which still runs the full suite on the PR head
// and the merge_group tree. PREFLIGHT_FULL=1 keeps forcing the full suite.
const PS_REF = 'origin/main';

function psChangedFiles() {
  try {
    // Merge-base, not PS_REF directly: origin/main can move between branch cut
    // and push, and files DELETED on main must never be scanned as if this
    // branch still carried them (--diff-filter=d drops deletions either side).
    const base = execSync(`git merge-base ${PS_REF} HEAD`, { cwd: REPO, env, encoding: 'utf8' }).trim();
    const out = execSync(`git diff --name-only --diff-filter=d ${base} HEAD`, { cwd: REPO, env, encoding: 'utf8' });
    return out.split('\n').map((l) => l.trim()).filter(Boolean);
  } catch {
    return [];
  }
}

const SECRET_PATTERNS = [
  [/-----BEGIN [A-Z ]*PRIVATE KEY-----/, 'private key block'],
  [/AKIA[0-9A-Z]{16}/, 'AWS access key id'],
  [/gh[pousr]_[A-Za-z0-9]{20,}/, 'GitHub token'],
  [/github_pat_[A-Za-z0-9_]{20,}/, 'GitHub fine-grained PAT'],
  [/xox[baprs]-[A-Za-z0-9-]{10,}/, 'Slack token'],
  [/(?<![A-Za-z0-9_-])sk-(ant-)?[A-Za-z0-9_-]{20,}/, 'LLM API key'],
];

const ENV_OK = /\.(example|sample|template|dist)$/;
function psIsEnvFile(p) {
  const base = p.split('/').pop();
  return base === '.env' || (base.startsWith('.env.') && !ENV_OK.test(base));
}

// Scan the COMMITTED bytes of each changed file (git show HEAD:<path>), the
// content a push would actually publish. Binary/large files are skipped by a
// NUL probe and a 1 MB cap; deleted paths resolve to nothing and are skipped.
function psSecretScan(files) {
  const hits = [];
  for (const f of files) {
    let content = '';
    try {
      content = execSync(`git show "HEAD:${f}"`, { cwd: REPO, env, encoding: 'utf8', maxBuffer: 4 << 20 });
    } catch { continue; } // deleted, binary-unsafe as text, or unreadable — not scan content
    if (content.includes('\u0000') || content.length > 1 << 20) continue;
    if (psIsEnvFile(f)) { hits.push([f, 'committed .env content']); continue; }
    for (const [re, what] of SECRET_PATTERNS) {
      if (re.test(content)) { hits.push([f, what]); break; }
    }
  }
  return hits;
}

function psTouchedKernelIds(files) {
  const ids = new Set();
  for (const f of files) {
    const m = f.match(/^chaingraph\/kernels\/([^/]+)\.kernel\.mjs$/);
    if (m) ids.add(m[1]);
  }
  return [...ids];
}

const PS_SELFTEST_CAP = 12;
function psChangedGateChecks(files) {
  const checks = [];
  // BUILD-RIGHT-FIRST-1 (2026-11-05, measured on PR #2901's own first push): a change to the hook itself
  // went red in CI on its fixture test, which this leg did not run. Run the hook's test when the hook moves.
  if (files.some((f) => f === '.githooks/pre-push' || f === '.githooks/pre-push.test.mjs')
      && existsSync(resolve(REPO, '.githooks/pre-push.test.mjs'))) {
    checks.push(['Pre-push hook fixture test (changed hook)', 'node .githooks/pre-push.test.mjs']);
  }
  if (files.some((f) => f === '.githooks/pre-commit' || f === '.githooks/pre-commit.test.mjs' || f === 'scripts/precommit-hygiene.mjs' || f === 'scripts/_changed-files-lib.js')
      && existsSync(resolve(REPO, '.githooks/pre-commit.test.mjs'))) {
    checks.push(['Pre-commit hook fixture test (changed hook)', 'node .githooks/pre-commit.test.mjs']);
  }
  for (const f of files) {
    const m = f.match(/^scripts\/([a-z0-9][a-z0-9._-]*\.mjs)$/);
    if (!m) continue;
    const name = m[1];
    if (name.endsWith('.test.mjs')) continue;
    let src = '';
    try { src = readFileSync(resolve(REPO, 'scripts', name), 'utf8'); } catch { continue; }
    if (src.includes("'--self-test'") || src.includes('"--self-test"')) {
      checks.push([`Self-test of changed gate script scripts/${name}`, `node scripts/${name} --self-test`]);
    }
    const testFile = name.replace(/\.mjs$/, '.test.mjs');
    if (existsSync(resolve(REPO, 'scripts', testFile))) {
      checks.push([`node --test scripts/${testFile} (changed gate script)`, `node --test --test-reporter=dot scripts/${testFile}`]);
    }
    if (checks.length >= PS_SELFTEST_CAP * 2) break;
  }
  return checks;
}

// PREFLIGHT-AFFECTED-GATE-PARITY-1 (2026-11-14): the workflow gate parity gate
// is the one full-suite gate a gate-machinery diff can actually move (it compares
// this file's GATES against .github/workflows), yet it rode neither local leg:
// PRs 3107/3117/3052/3099 ran their pre-push legs clean and first-failed in CI on
// it (reverse-presence, unwired-preflight-gate). Scoped, not always-on: the
// verdict can only change when one of its three inputs changes, so the gate
// joins the leg exactly when the diff touches preflight.mjs, the parity checker
// itself, or a workflow file. Measured about 1 s when it does run.
const PS_PARITY_TRIGGER = /^(scripts\/preflight\.mjs|scripts\/check-workflow-gate-parity\.mjs|\.github\/workflows\/[^/]+\.ya?ml)$/;
function psParityGateChecks(files) {
  if (!files.some((f) => PS_PARITY_TRIGGER.test(f))) return [];
  return [['Workflow gate parity (no CI↔preflight drift)', 'node scripts/check-workflow-gate-parity.mjs']];
}

// KERNEL-SURFACE-STATIC-GATES-1 (2026-11-25, PR #2763 lesson): a kernel-surface diff
// (chaingraph/kernels/, manifests/, registry/kernel/) is judged in CI by two static
// registry/schema checks this leg otherwise never runs. #2763 passed every local gate
// but first-failed CI on both: REGISTRY-RESOLVE-STATIC-1 (land-verify.yml runs
// `gen-registry-kernel-resolve.mjs --check` HARD on the kernels/** path filter; an
// in-place kernel edit strands a stale registry/kernel/<hex>.json record) and
// OUTPUTSCHEMA-GAP-1 (scripts-verify.yml's full preflight; a manifest's declared
// output_schema must keep validating against the node fixture output_payloads the
// kernel edit may have moved). The leg caught the parity-gate class the same way
// (PREPUSH-SAFETY-LEG-1's psParityGateChecks); this is the same shape for the
// kernel-surface pair. Both are ~1.5 s static scans of tracked files only, and both
// are repairable in-branch (--write / --update-baseline per their own output), so
// running them here blocks a push only when a one-command fix exists.
const PS_KERNEL_SURFACE = /^(chaingraph\/kernels\/|manifests\/|registry\/kernel\/)/;
function psKernelSurfaceChecks(files) {
  if (!files.some((f) => PS_KERNEL_SURFACE.test(f))) return [];
  return [
    ['Registry kernel-resolve current (REGISTRY-RESOLVE-STATIC-1)', 'node scripts/gen-registry-kernel-resolve.mjs --check'],
    ['MCP output-schema coverage (OUTPUTSCHEMA-GAP-1)', 'node scripts/check-output-schema-coverage.mjs'],
  ];
}

async function runPushSafetySuite(selfTest) {
  const files = psChangedFiles();
  const kernelIds = psTouchedKernelIds(files);
  const gates = [
    ...QUICK_GATES,
    ['Changed-file secret scan (PREPUSH-SAFETY-LEG-1)', '__SECRET_SCAN__'],
    ...kernelIds.map((id) => [`Kernel gates (touched kernel ${id}, --fast --keep-going)`, `node scripts/kernel-preflight.mjs ${id} --fast --keep-going`]),
    ...psKernelSurfaceChecks(files),
    ...psParityGateChecks(files),
    ...psChangedGateChecks(files),
  ];
  if (selfTest) {
    // Structural assertions only — never executes the gates.
    const failures = [];
    const labels = gates.map(([l]) => l);
    if (!QUICK_GATES.every(([l]) => labels.includes(l))) failures.push('push-safety does not contain the entire quick set');
    if (!labels.some((l) => l.includes('secret scan'))) failures.push('push-safety is missing the changed-file secret scan');
    const kId = psTouchedKernelIds(['chaingraph/kernels/999-example.kernel.mjs']);
    if (JSON.stringify(kId) !== JSON.stringify(['999-example'])) failures.push(`kernel id mapping broken (got ${JSON.stringify(kId)})`);
    if (psIsEnvFile('.env') === false || psIsEnvFile('.env.example') === true || psIsEnvFile('config/.env.production') === false) {
      failures.push('.env classification broken');
    }
    const probe = psSecretScan(['nonexistent-file-xyz']); // deleted/absent path must not crash the scan
    if (!Array.isArray(probe)) failures.push('secret scan not resilient to absent paths');
    // PREFLIGHT-AFFECTED-GATE-PARITY-1: a gate-machinery diff can move CI<->preflight
    // parity only through preflight.mjs, the parity checker itself, or a workflow file;
    // when one of those is in the changed set the leg must carry the parity gate.
    // The probes are diff-independent (structural, like the kernel/env probes above);
    // the last assertion judges this tree's real changed set.
    const parityProbe = psParityGateChecks(['scripts/preflight.mjs']);
    if (parityProbe.length !== 1 || parityProbe[0][1] !== 'node scripts/check-workflow-gate-parity.mjs') {
      failures.push('push-safety parity probe broken for a preflight.mjs diff');
    }
    if (psParityGateChecks(['.github/workflows/ci.yml']).length !== 1) {
      failures.push('push-safety parity probe broken for a workflow diff');
    }
    if (psParityGateChecks(['README.md', 'scripts/check-copy-hallmarks.mjs']).length !== 0) {
      failures.push('push-safety parity gate must not ride a non-gate-machinery diff');
    }
    if (files.some((f) => PS_PARITY_TRIGGER.test(f)) && !labels.some((l) => l.includes('Workflow gate parity'))) {
      failures.push('push-safety is missing the workflow gate parity gate for a gate-machinery diff');
    }
    // KERNEL-SURFACE-STATIC-GATES-1: same probe shape as the parity block above —
    // structural for each of the three kernel-surface path classes, plus the
    // real-changed-set assertion that the leg actually carries both gates when the
    // tree's own diff touches any of them.
    const ksProbe = psKernelSurfaceChecks(['chaingraph/kernels/999-example.kernel.mjs']);
    if (ksProbe.length !== 2
        || !ksProbe.some(([l]) => l.includes('REGISTRY-RESOLVE-STATIC-1'))
        || !ksProbe.some(([l]) => l.includes('OUTPUTSCHEMA-GAP-1'))) {
      failures.push('push-safety kernel-surface probe broken for a kernel diff');
    }
    for (const f of ['manifests/999-example.manifest.json', 'registry/kernel/999f00d.json']) {
      if (psKernelSurfaceChecks([f]).length !== 2) failures.push(`push-safety kernel-surface probe broken for ${f}`);
    }
    if (psKernelSurfaceChecks(['tools/1-example.html', 'README.md']).length !== 0) {
      failures.push('push-safety kernel-surface gates must not ride an unrelated diff');
    }
    if (files.some((f) => PS_KERNEL_SURFACE.test(f))
        && !labels.some((l) => l.includes('REGISTRY-RESOLVE-STATIC-1'))
        && !labels.some((l) => l.includes('OUTPUTSCHEMA-GAP-1'))) {
      failures.push('push-safety is missing the kernel-surface static gates for a kernel-surface diff');
    }
    if (failures.length) {
      for (const f of failures) console.error(`   ✗ ${f}`);
      console.error('❌ --push-safety --self-test FAILED.');
      process.exit(1);
    }
    console.log(`✅ --push-safety --self-test PASSED — quick set included, secret scan present, parity gate wired for gate-machinery diffs, kernel/env classification and scan resilience green (${gates.length} gates in the leg for this tree).`);
    process.exit(0);
  }
  const t0 = Date.now();
  const red = [];
  const green = [];
  const waived = [];
  for (const [label, cmd] of gates) {
    process.stdout.write(`▶ ${label} … `);
    if (cmd === '__SECRET_SCAN__') {
      const hits = psSecretScan(files);
      if (!hits.length) { console.log('✓ (0 hits)'); green.push(label); continue; }
      console.log('✗');
      for (const [f, what] of hits) console.log(`   ⛔ ${f}: ${what}`);
      red.push(label);
      break;
    }
    const g0 = Date.now();
    try {
      execSync(cmd, { cwd: REPO, env, stdio: ['ignore', 'pipe', 'pipe'] });
      console.log(`✓ (${Date.now() - g0}ms)`);
      green.push(label);
    } catch (e) {
      console.log(`✗ (${Date.now() - g0}ms)`);
      console.log('\n' + ((e.stdout?.toString() || '') + (e.stderr?.toString() || '')).slice(0, 8000).trim() + '\n');
      const declared = expectedRedFor(label);
      if (declared) {
        console.log(`   [EXPECTED-RED via --expect-red ${declared}] — waived for this invocation only`);
        waived.push(label);
        continue;
      }
      red.push(label);
      break; // fail-fast, like --quick and the default full run
    }
  }
  const wallMs = Date.now() - t0;
  console.log('');
  console.log(`--push-safety: ${green.length}/${gates.length} leg gates green, ${waived.length} EXPECTED-RED (declared), wall time ${(wallMs / 1000).toFixed(1)} s.`);
  console.log('This is the push-safety leg (PREPUSH-SAFETY-LEG-1), NOT the full suite — the full suite runs in CI on the PR head and the merge_group tree.');
  if (waived.length) console.log(`⚠ EXPECTED-RED (waived, this invocation only): ${waived.join(', ')}`);
  if (red.length) {
    console.log(`⛔ RED: ${red[0]}`);
    console.log('   Fix it and re-run. (A ceiling ratchet is fixed in your code, never by raising the pin: BUILD-RIGHT-FIRST-1.)');
    process.exit(1);
  }
  process.exit(0);
}
if (PUSH_SAFETY) await runPushSafetySuite(process.argv.includes('--self-test'));
// PREFLIGHT-KEEPGOING-1: per-gate outcome ledger — { label, state, ms, note }.
// state ∈ PASS | FAIL | EXPECTED-RED | DID-NOT-RUN. Written on every path, read
// ONLY by the --keep-going summary, so it cannot affect default behaviour.
const results = [];
let waivedCount = 0;
const advisoryFailures = []; // [label, cmd] — covered-artifact staleness on a PR
const coveredFailures = []; // [label, cmd] — covered-artifact staleness on MAIN (hard red, classified below)
const suiteStart = Date.now();

// ── PREFLIGHT-PARALLEL-FAILFAST-1 (2026-11-01): ONE pool for BOTH modes ─────
// Fail-fast no longer runs its own serial execSync loop; it reuses the EXACT
// pool --keep-going uses (same pMapLimit, same worker, same classification —
// no second pool), with two fail-fast-only rules added:
//   1. STOP rule: the first hard FAIL (any FAIL verdict, completion order)
//      sets a stop flag; no gate that has not already STARTED is started, and
//      in-flight gates are allowed to finish. Printing then walks the list in
//      GATES declaration order and stops at the FIRST failing gate in LIST
//      order — the named gate, the printed output and the exit code are
//      exactly what the old serial loop produced; the gates behind it still
//      report nothing, exactly as before.
//   2. SERIAL_GATES: labels matching a prefix in SERIAL_GATES_PREFIXES
//      (declared with the run list above, where the shard plan pins them) are
//      pulled out of the pool entirely and run one at a time, in list order,
//      ahead of the pool.

// RAM-bound cap (PREFLIGHT-PARALLEL-FAILFAST-1): min(env override, 8,
// floor(free RAM GB / 1.5)), never below 1. Free RAM is sampled once, here,
// and the chosen cap is printed on the FIRST line of every gate-running
// invocation.
const CONCURRENCY_ENV_RAW = process.env.AINUM_PREFLIGHT_CONCURRENCY;
const CONCURRENCY_ENV = Number(CONCURRENCY_ENV_RAW);
const FREE_RAM_GB = freemem() / 2 ** 30;
const CONCURRENCY = Math.max(1, Math.min(
  Number.isFinite(CONCURRENCY_ENV) && CONCURRENCY_ENV > 0 ? CONCURRENCY_ENV : 8,
  8,
  Math.floor(FREE_RAM_GB / 1.5),
));
console.log(`▶ preflight: concurrency cap ${CONCURRENCY} (env ${CONCURRENCY_ENV_RAW || 'unset'}, free RAM ${FREE_RAM_GB.toFixed(1)} GB) — PREFLIGHT-PARALLEL-FAILFAST-1`);

if (KEEP_GOING) {
  console.log('▶ preflight --keep-going: running EVERY gate and collecting every result.');
  console.log('  (the default no-flag run still stops at the first red — now on this same pool, PREFLIGHT-PARALLEL-FAILFAST-1)');
  if (EXPECT_RED.length) {
    console.log(`  --expect-red declared for THIS invocation only: ${EXPECT_RED.join(', ')}`);
  }
  console.log('');
}

// EXPECTRED-ENVPREFIX-GAP-1 (defect 2, 2026-08-29): --expect-red implies
// KEEP_GOING, which MUST run the full gate list to prove no OTHER gate is red
// — never a partial scan, that would turn --expect-red into the blanket pass
// it must never be. Running ~215 gates one at a time, each paying its own
// Node/Python startup cost, is what pushed a real --expect-red push past the
// 600s tool ceiling (measured on ML03-HANG-FIX-1: killed at exit 143 ~90
// gates in) and denied the run its own final summary line — exactly the
// evidence a session needs to certify "the declared gate was the only red"
// (SO #34c / SO #56). Every GATES entry is a read-only checker/lint/test
// (`--check`, `--quiet`, `--self-test`, `*.test.mjs` — none writes shared
// state; several already run their own isolated scratch-worktree internally),
// so running them CONCURRENTLY changes wall-clock only: same commands, same
// classification, same full-breadth guarantee, same final ledger — just not
// one at a time.
const slots = new Array(RUN_GATES.length);
const runnableIdx = [];
const serialRunIdx = [];
RUN_GATES.forEach(([label, , meta], i) => {
  if (meta?.notRun && KEEP_GOING) {
    // keep-going keeps its DID-NOT-RUN ledger entry. Fail-fast instead runs
    // the gate's own command exactly as the old serial loop did — every
    // notRun shape is a `node -e "1"` no-op that PASSes and prints as a PASS —
    // so the fail-fast printed ledger is unchanged.
    slots[i] = { label, state: 'DID-NOT-RUN', ms: 0, note: meta.notRun };
    return;
  }
  if (SERIAL_GATES_PREFIXES.some((p) => label.startsWith(p))) serialRunIdx.push(i);
  else runnableIdx.push(i);
});

async function pMapLimit(items, limit, worker) {
  let cursor = 0;
  async function run() {
    while (cursor < items.length) {
      const i = cursor++;
      await worker(items[i]);
    }
  }
  await Promise.all(Array.from({ length: Math.max(1, Math.min(limit, items.length)) }, run));
}

// PREFLIGHT-HEARTBEAT-1: progress goes to STDERR only (a per-gate done line and a
// periodic heartbeat) so a long pool is visibly alive. stdout, its declaration
// order, the summary and every verdict are untouched.
const progress = { done: 0, total: 0, running: new Set(), t0: Date.now(), timer: null };
function progressDone(label, ms, ok) {
  progress.running.delete(label);
  progress.done++;
  process.stderr.write(`· done ${label} (${ms}ms) ${ok ? 'PASS' : 'FAIL'} [${progress.done}/${progress.total}]\n`);
}
function startHeartbeat(total) {
  progress.total = total;
  progress.done = 0;
  progress.t0 = Date.now();
  const every = Number(process.env.PREFLIGHT_HEARTBEAT_MS) || 30000;
  progress.timer = setInterval(() => {
    const el = Math.round((Date.now() - progress.t0) / 1000);
    const names = [...progress.running].slice(0, 4).join(' | ');
    process.stderr.write(`· heartbeat ${el}s: ${progress.done}/${progress.total} done, running: ${names}\n`);
  }, every);
}
function stopHeartbeat() {
  if (progress.timer) { clearInterval(progress.timer); progress.timer = null; }
}

async function runGateAt(i, ffStop) {
  if (ffStop && ffStop.stop) return; // fail-fast: no NEW gate starts after the first FAIL
  const [label, cmd, meta] = RUN_GATES[i];
  const t0 = Date.now();
  progress.running.add(label);
  const { err, stdout, stderr } = await new Promise((res) => {
    exec(cmd, { cwd: REPO, env: gateEnvFor(cmd) }, (err, stdout, stderr) => res({ err, stdout, stderr }));
  });
  const ms = Date.now() - t0;
  progressDone(label, ms, !err);
  if (!err) {
    const declared = expectedRedFor(label);
    slots[i] = {
      label, state: 'PASS', ms,
      note: declared ? `declared --expect-red ${declared} but PASSED — the declaration was unnecessary` : meta?.note,
    };
    return;
  }
  // exec()'s callback error uses `.code` for BOTH the numeric exit code and a
  // spawn-errno string, depending on failure class; execSync (what
  // classifyExecFailure was written against) splits those into `.status`
  // (exit code) and `.code` (spawn errno). Normalize here, once, so the SAME
  // classifier reused below sees the shape it expects either way.
  if (typeof err.code === 'number') { err.status = err.code; err.code = undefined; }
  err.stdout = stdout;
  err.stderr = stderr;
  const out = (stdout?.toString() || '') + (stderr?.toString() || '');
  if (!gateBlocks(cmd) && ADVISORY_ON_PR.has(cmd)) {
    const c = classifyExecFailure(err);
    if (c.ran) {
      advisoryFailures.push([label, cmd]);
      slots[i] = { label, state: 'ADVISORY', ms, note: meta?.note, out, tag: 'ADVISORY' };
    } else {
      unavailableAdvisories.push({ label, reason: c.reason });
      slots[i] = {
        label, state: 'UNAVAILABLE', ms,
        note: `${c.reason} — this gate reported NOTHING; ⛔ absence of a result is not a pass (SO #34c)`,
        out, tag: 'UNAVAILABLE', reason: c.reason,
      };
    }
    return;
  }
  if (gateBlocks(cmd) && ADVISORY_ON_PR.has(cmd)) coveredFailures.push([label, cmd]);
  const declared = expectedRedFor(label);
  if (KEEP_GOING && failed === null) failed = label; // truthiness only under --keep-going; see PROBE_LABEL below
  slots[i] = {
    label, state: declared ? 'EXPECTED-RED' : 'FAIL', ms,
    note: declared ? `red, waived for this invocation only by --expect-red ${declared}` : meta?.note,
    out, tag: declared ? 'EXPECTED-RED' : 'FAIL', declared,
  };
  if (ffStop && !declared) ffStop.stop = true; // fail-fast: let in-flight gates finish, start no new ones
}

startHeartbeat(runnableIdx.length + (KEEP_GOING ? 0 : serialRunIdx.length));
try {
  if (KEEP_GOING) {
    await pMapLimit(runnableIdx, CONCURRENCY, (i) => runGateAt(i, null));
  } else {
    const ffStop = { stop: false };
    for (const i of serialRunIdx) {
      if (ffStop.stop) break;
      await runGateAt(i, ffStop);
    }
    await pMapLimit(runnableIdx, CONCURRENCY, (i) => runGateAt(i, ffStop));
  }
} finally {
  stopHeartbeat();
}

// Print and record in GATES DECLARATION ORDER (never completion order), so the
// KEEP-GOING SUMMARY, the "would have stopped at" index, and the run-list
// reconciliation below are identical to what a serial run would have produced.
function printSlot(slot) {
  if (!slot) return; // never started (fail-fast stop reached first)
  if (slot.state === 'DID-NOT-RUN') {
    console.log(`⊘ ${slot.label} … DID NOT RUN`);
    results.push(slot);
    return;
  }
  gateStart(slot.label);
  timings.push([slot.label, slot.ms]);
  if (slot.state === 'PASS') {
    gatePass(`✓ (${slot.ms}ms)`);
    results.push({ label: slot.label, state: slot.state, ms: slot.ms, note: slot.note });
    return;
  }
  if (slot.tag === 'ADVISORY') gateFail(`⚠ (${slot.ms}ms) ADVISORY`);
  else if (slot.tag === 'UNAVAILABLE') gateFail(`✗ (${slot.ms}ms) UNAVAILABLE — ${slot.reason}`);
  else gateFail(slot.declared ? `✗ (${slot.ms}ms) [EXPECTED-RED via --expect-red ${slot.declared}]` : `✗ (${slot.ms}ms)`);
  console.log('\n' + slot.out.trim() + '\n');
  results.push({ label: slot.label, state: slot.state, ms: slot.ms, note: slot.note });
}

if (KEEP_GOING) {
  for (const slot of slots) printSlot(slot);
} else {
  // Fail-fast: name the FIRST failing gate in LIST order, then print exactly
  // the gates the old serial loop would have printed — everything up to and
  // including that gate, nothing behind it.
  let stopIdx = -1;
  for (let i = 0; i < slots.length; i++) {
    if (slots[i] && slots[i].tag === 'FAIL') { stopIdx = i; break; }
  }
  if (stopIdx >= 0) failed = slots[stopIdx].label;
  const lastPrinted = stopIdx >= 0 ? stopIdx : slots.length - 1;
  for (let i = 0; i <= lastPrinted; i++) printSlot(slots[i]);
}

// mfstSec presence — every tool HTML must carry the manifest panel (CI hard gate).
// `!failed` keeps the default fail-fast path identical; `|| KEEP_GOING` is what
// makes the run-all mode actually run all. `!TIER_ONLY_SCOPE` sits it out when
// PREFLIGHT_TIER_LEG=only scoped the run list to the tier leg alone
// (SCRIPTS-VERIFY-TIER-SHARD-1): the shard job carrying that scope runs no
// other gate, and RUN_LIST_SIZE above already reflects the same thing.
// `SHARD_OWNS_POSTLOOP` sits it out on shards 1..N-1 (CI-PREFLIGHT-SHARD-1):
// shard 0 runs it, once.
if (!TIER_ONLY_SCOPE && SHARD_OWNS_POSTLOOP && (!failed || KEEP_GOING)) {
  gateStart('mfstSec presence (every tool)');
  const t0 = Date.now();
  const missing = readdirSync(resolve(REPO, 'tools'))
    .filter(f => f.endsWith('.html'))
    .filter(f => !readFileSync(resolve(REPO, 'tools', f), 'utf8').includes('mfstSec'));
  const ms = Date.now() - t0;
  timings.push(['mfstSec presence (every tool)', ms]);
  if (missing.length) {
    const declared = KEEP_GOING ? expectedRedFor(MFSTSEC_LABEL) : null;
    gateFail(declared ? `✗ (${ms}ms) [EXPECTED-RED via --expect-red ${declared}]` : `✗ (${ms}ms)`);
    console.log('\nTools missing the mfstSec manifest panel:\n  ' + missing.join('\n  ') + '\n');
    results.push({
      label: MFSTSEC_LABEL,
      state: declared ? 'EXPECTED-RED' : 'FAIL',
      ms,
      note: declared ? `red, waived for this invocation only by --expect-red ${declared}` : undefined,
    });
    if (failed === null) failed = 'mfstSec presence';
  } else {
    gatePass(`✓ (${ms}ms)`);
    results.push({ label: MFSTSEC_LABEL, state: 'PASS', ms });
  }
}

// ── MERGEQUEUE-GATE-PARITY-1: classify a MAIN-context freshness red ─────────
// Print-only. The gate already failed on its own merits and this NEVER softens
// that — check-regen-repairable.mjs --diagnose always exits 0 and its output is
// not consulted for the verdict. What it adds is the one distinction the log
// cannot make today: is this red REGEN LAG (the single writer is repairing it on
// this same push; expected, self-clearing) or PERMANENT (nothing will ever clear
// it; it needs a human PR)? Both printed identically before, and a permanent one
// sat unnoticed among transient ones for 15 hours.
if (MAIN_CONTEXT && coveredFailures.length) {
  const idsFor = new Map(COVERED.filter((c) => c.gate).map((c) => [c.gate, c.id]));
  const ids = [...new Set(coveredFailures.map(([, cmd]) => idsFor.get(cmd)).filter(Boolean))];
  if (ids.length) {
    console.log('');
    try {
      const o = execSync(`node scripts/check-regen-repairable.mjs --diagnose --ids ${ids.join(',')}`, {
        cwd: REPO, env, stdio: ['ignore', 'pipe', 'pipe'],
      });
      console.log(o.toString().trim());
    } catch (e) {
      // Classification is a convenience, never a gate. If it cannot run, say so
      // plainly and move on — it must not add a way for preflight to fail, and it
      // must not add a way for preflight to pass either (it touches no verdict).
      console.log(`ℹ regen-repairability diagnosis unavailable: ${((e.stdout?.toString() || '') + (e.stderr?.toString() || '')).trim().split('\n')[0]}`);
    }
  }
}

const totalMs = Date.now() - suiteStart;
console.log(`\nTOTAL ${(totalMs / 1000).toFixed(1)}s`);

// WT-IGNORE-GATES-1 (d): per-gate wall-clock timing, every run — with 187 gates
// the slow ones were invisible unless the whole suite blew its budget. Always
// printed (a summary block, like TOTAL above — not gated behind --quiet).
const topTimings = [...timings].sort((a, b) => b[1] - a[1]).slice(0, 10);
if (topTimings.length) {
  console.log(`\nSLOWEST ${topTimings.length} GATE(S) (of ${timings.length} timed):`);
  for (const [label, ms] of topTimings) console.log(`    ${String(ms).padStart(6)}ms — ${label}`);
}

if (totalMs > BUDGET_MS) {
  console.log(`\n⚠️  BUDGET ADVISORY: preflight took ${(totalMs / 1000).toFixed(1)}s, over the ${(BUDGET_MS / 1000).toFixed(0)}s budget (see slowest gates above).`);
  console.log('    (advisory only — not a hard fail; wall-clock budgets are machine-dependent)');
}

// ── PREFLIGHT-KEEPGOING-1: run-all summary ──────────────────────────────────
// Only reached with --keep-going / --expect-red. The default path skips this
// entire block and falls straight through to the unchanged fail-fast exit below.
if (KEEP_GOING) {
  const of = (state) => results.filter((r) => r.state === state);
  const passed = of('PASS');
  const hardFails = of('FAIL');
  const waived = of('EXPECTED-RED');
  const didNotRun = of('DID-NOT-RUN');
  const advisory = of('ADVISORY');
  const unavailable = of('UNAVAILABLE');
  waivedCount = waived.length;
  const tally = tallyResults(results);

  const pad = (s, n) => (s + ' '.repeat(n)).slice(0, n);
  const rule = '─'.repeat(78);
  console.log(`\n${rule}`);
  console.log('KEEP-GOING SUMMARY — every gate reached, nothing masked by an earlier red');
  console.log(rule);
  for (const r of results) {
    console.log(`  ${pad(r.state, 13)}${String(r.ms).padStart(7)}ms  ${r.label}`);
    if (r.note) console.log(`                             ↳ ${r.note}`);
  }
  console.log(rule);
  console.log('TOTALS — derived from the gate list at runtime, never hardcoded');
  console.log(`  gates in the run list ...... ${RUN_LIST_SIZE}  (GATES array + the inline ${MFSTSEC_LABEL} check)`);
  console.log(`  results recorded ........... ${results.length}`);
  console.log(`  PASS ....................... ${passed.length}`);
  console.log(`  FAIL (unwaived) ............ ${hardFails.length}`);
  console.log(`  EXPECTED-RED (waived) ...... ${waived.length}${waived.length ? `   [declared this run: ${EXPECT_RED.join(', ')}]` : ''}`);
  console.log(`  ADVISORY (ran, warned) ..... ${advisory.length}   ⚠ the checker RAN — shared derived artifact stale on a PR (SO #35)`);
  console.log(`  UNAVAILABLE (could not run)  ${unavailable.length}   ⛔ its own category — the checker produced NO result (SO #34c)`);
  console.log(`  DID NOT RUN ................ ${didNotRun.length}   ⛔ its own category — never counted as a pass`);
  // Derived from RESULT_STATES, not from a hand-written sum: a state added to the
  // ledger without being wired in here lands in `uncategorised` and reds the
  // reconciliation below, instead of quietly shrinking `accounted`.
  const accounted = tally.accounted;
  console.log(`  accounted for .............. ${accounted}${tally.uncategorised ? `   ⛔ plus ${tally.uncategorised} result(s) in an UNRECOGNISED state` : ''}`);
  console.log(rule);

  if (failed) {
    const firstRed = results.findIndex((r) => r.state === 'FAIL' || r.state === 'EXPECTED-RED');
    console.log(`  A bare fail-fast run would have STOPPED at: ${results[firstRed].label}`);
    console.log(`  and would have reported nothing about the ${results.length - firstRed - 1} gate(s) after it.`);
    console.log(rule);
  }

  // FAIL CLOSED (SO #34c): a result count that does not reconcile with the run
  // list means gates went unrecorded, and an unrecorded gate is not a green one.
  if (results.length !== RUN_LIST_SIZE || accounted !== results.length) {
    console.error(`\n❌ preflight --keep-going: RESULT ACCOUNTING MISMATCH — ${RUN_LIST_SIZE} gate(s) in the run list, ${results.length} result(s) recorded, ${accounted} categorised.`);
    console.error('   Some gate produced no result, so this run proves nothing. Treat it as unverified.');
    process.exit(1);
  }

  if (hardFails.length) {
    console.error(`\n❌ preflight --keep-going FAILED: ${hardFails.length} unwaived gate(s) red (of ${RUN_LIST_SIZE} in the run list).`);
    for (const r of hardFails) console.error(`   ✗ ${r.label}`);
    console.error('   Fix these before pushing (each would have failed CI).');
    process.exit(1);
  }
}

// ── MERGEQUEUE-GATE-PARITY-1: was that advisory downgrade EARNED? ───────────
// The downgrade above (line ~864) rests on ONE premise: main's regen workflow
// repairs this artifact after merge. That premise was never tested, and PR #1477
// falsified it — gen-euc-register.mjs --check detects a STALE entry (a node that
// went non-live) but its write path only writes entries for live nodes and has
// no code path that deletes one. So the queue downgraded drift the main-side
// writer could not erase, `merge_group` reported success, and the `push: main`
// run on the IDENTICAL SHA reported failure eight minutes later. Five SHAs in
// one morning; main red for 15 hours (see check-regen-repairable.mjs's header
// for the measured evidence).
//
// This block tests the premise instead of assuming it, in a throwaway worktree
// off HEAD. Drift the regen erases stays advisory — unchanged behaviour. Drift
// it CANNOT erase blocks here, because it will red main.
//
// ⚠ NOT in GATES/RUN_LIST_SIZE on purpose: it is conditional on a result only
// known AFTER the gate loop (which gates were downgraded), so folding it into
// the run list would break --keep-going's fail-closed accounting reconciliation
// every time no gate was downgraded. It prints unconditionally instead — when it
// does not run, it says why, so it is never a silent hiding place (SO #34c).
const PROBE_LABEL = 'Advisory downgrade is regen-repairable (MERGEQUEUE-GATE-PARITY-1)';
let probeFailed = false;
if (!MAIN_CONTEXT && !advisoryFailures.length) {
  console.log(`\n▶ ${PROBE_LABEL} … not needed (no shared derived artifact was downgraded this run).`);
} else if (!MAIN_CONTEXT && failed) {
  console.log(`\n▶ ${PROBE_LABEL} … DID NOT RUN (an earlier gate is already red; fix that first). ⛔ Not a pass.`);
} else if (!failed && !MAIN_CONTEXT && advisoryFailures.length) {
  const idsFor = new Map(COVERED.filter((c) => c.gate).map((c) => [c.gate, c.id]));
  const ids = [...new Set(advisoryFailures.map(([, cmd]) => idsFor.get(cmd)).filter(Boolean))];
  if (!ids.length) {
    // Every advisory command is an advisoryGates() member, and that Set is built
    // from COVERED[].gate — so an unmappable command means the two have drifted.
    // SO #34c: that is its own state, never a pass.
    console.error(`\n❌ ${PROBE_LABEL}: ${advisoryFailures.length} gate(s) were downgraded but none maps to a COVERED entry id — advisoryGates() and COVERED have drifted. Cannot establish repairability.`);
    probeFailed = true;
  } else {
    gateStart(PROBE_LABEL);
    const t0 = Date.now();
    try {
      const o = execSync(`node scripts/check-regen-repairable.mjs --ids ${ids.join(',')}`, {
        cwd: REPO, env, stdio: ['ignore', 'pipe', 'pipe'],
      });
      const ms = Date.now() - t0;
      timings.push([PROBE_LABEL, ms]);
      gatePass(`✓ (${ms}ms)`);
      console.log('\n' + o.toString().trim() + '\n');
    } catch (e) {
      const ms = Date.now() - t0;
      timings.push([PROBE_LABEL, ms]);
      gateFail(`✗ (${ms}ms)`);
      console.log('\n' + ((e.stdout?.toString() || '') + (e.stderr?.toString() || '')).trim() + '\n');
      probeFailed = true;
    }
  }
}

// The probe blocks in EVERY mode, --keep-going included: an unrepairable stale
// artifact is a red main, and --keep-going exists to see every result, not to
// waive one. (`--expect-red` deliberately does not reach it — it waives named
// GATES entries, and this is not one.)
if (probeFailed) {
  console.error(`\n❌ preflight FAILED at: ${PROBE_LABEL}. Fix it before pushing (this would have failed CI on main).`);
  process.exit(1);
}

if (failed && !KEEP_GOING) {
  console.error(`\n❌ preflight FAILED at: ${failed}. Fix it before pushing (this would have failed CI).`);
  process.exit(1);
}

// SCRIPTS-VERIFY-TIER-SHARD-1: an `only`-scoped run's whole verdict is the tier
// gate's — both exits above (and the --keep-going reconciliation above them)
// already carry it. Everything below this point is estate-wide ADVISORY REPORT
// (derived-artifacts staleness, L1/L2 chain contracts, schema-read divergence,
// llms.txt audit, …): none of it is a gate, none of it is in RUN_LIST_SIZE, and
// the main suite job runs all of it — so a tier-shard job exits here instead of
// re-running those reports N shards times.
if (DSELF_ONLY_SCOPE) {
  console.log(`\n✅ derived-selftest leg run complete (PREFLIGHT_DERIVED_SELFTEST_LEG=only: ${DSELF_REAL_ENTRY[2]?.notRun ? 'no derived-artifacts/generator path touched, the selftest was notRun' : 'the live regen selftest ran'}) — every other gate and the estate-wide advisory report blocks are carried by the preflight shard jobs.`);
  process.exit(0);
}
if (TIER_ONLY_SCOPE) {
  console.log(`\n✅ tier-leg shard run complete (PREFLIGHT_TIER_LEG=only${TIER_SHARD ? `, PREFLIGHT_TIER_SHARD=${TIER_SHARD.index}/${TIER_SHARD.count}` : ''}, ${TIER_KERNEL_SUBSET.length} kernel id(s)) — the estate-wide advisory report blocks are carried by the full-suite job and were not re-run here.`);
  process.exit(0);
}

// ── Advisory summary: shared derived artifacts stale on a PR ────────────────
// Printed AFTER the pass/fail verdict so it can never be scrolled past unseen.
// This is a notice, not a failure: SO #35 forbids a shard from regenerating
// these, and derived-artifacts-regen.yml repairs them on main.
if (advisoryFailures.length) {
  console.log(`\n⚠️  ${advisoryFailures.length} SHARED DERIVED ARTIFACT(S) STALE — advisory in this PR context, BLOCKING on main:`);
  for (const [label] of advisoryFailures) console.log(`    ⚠ ${label}`);
  console.log('    These are single-writer artifacts (SO #35). ⛔ Do NOT regenerate them in a shard PR —');
  console.log('    that is the merge-ref conflict that silently removed CI from PR #1199 (SO #34c).');
  console.log("    main's Derived Artifacts Regen workflow owns them and will commit the fix after merge.");
}

// CI-PREFLIGHT-SHARD-1: shards 1..N-1 end here. Their gates' verdict is fully
// carried by the exits above; everything below is the post-loop work shard 0
// runs once for the whole suite (see the shard block at the run list).
if (!SHARD_OWNS_POSTLOOP) {
  printUnavailableBlock();
  console.log(`\n✅ preflight shard ${SHARD.index}/${SHARD.count} PASSED — ${RUN_GATES.length} of ${FULL_RUN_GATES.length} gates green (full-list sha ${FULL_LIST_SHA}). NOT the full suite: the other shards carry the rest, and scripts-verify / required fails if any shard fails or does not run.${unavailableClause(unavailableAdvisories.length)}`);
  process.exit(0);
}

// ── Advisory (non-blocking): worker vendor owed ─────────────────────────────
// VENDOR-OWED-ADVISORY-1: an assembled chaingraph.json change means the worker
// repo's freshness gate (check-vendor-fresh.mjs) will read RED until the batched
// vendor land runs — an expected window, not breakage. De-noise it here so a
// diagnosis isn't burned re-discovering that every time (see board/done/CW-1B.md).
// Exit 0 always — this NEVER blocks, NEVER fails, NEVER becomes a gate.
try {
  const touched = new Set();
  execSync('git diff --name-only HEAD', { cwd: REPO, env, stdio: ['ignore', 'pipe', 'ignore'] })
    .toString().split('\n').forEach(f => f && touched.add(f));
  execSync('git diff --name-only --cached', { cwd: REPO, env, stdio: ['ignore', 'pipe', 'ignore'] })
    .toString().split('\n').forEach(f => f && touched.add(f));
  try {
    const base = touchedSetBase(); // PREPUSH-MERGE-HANG-1: PR base, not a stale @{u}
    execSync(`git diff --name-only ${base} HEAD`, { cwd: REPO, env, stdio: ['ignore', 'pipe', 'ignore'] })
      .toString().split('\n').forEach(f => f && touched.add(f));
  } catch { /* no upstream configured — uncommitted/staged diff already covers local work */ }

  if (touched.has('chaingraph/chaingraph.json')) {
    console.log('\n📦 ADVISORY: assembled chaingraph.json changed — a worker vendor land is now OWED.');
    console.log('   Expect the worker freshness gate (check-vendor-fresh.mjs) to read RED until the');
    console.log('   batched ASSEMBLE+LAND vendor run lands. That window is expected, not breakage.');
  }
} catch { /* advisory best-effort only — never let it affect preflight's exit code */ }

// ── Advisory (non-blocking): L1 chain edge contracts ────────────────────────
// CHAIN-FV-L1-1. Ladder level L1 = "edge contracts machine-checked" — ⛔ NOT
// "formally verified" (L2 contract composition and L3 end-to-end properties are
// separate, unbuilt levels). Reports the per-chain verdict spread so a new or
// re-ordered chain that contradicts the node consumes/feeds map is visible
// pre-push. ADVISORY BY DESIGN, exit 0 always: the live baseline carries known
// L1-fail chains, and promotion to a hard gate is a SEPARATE later decision to
// be taken once that baseline is triaged — never a side effect of this line.
// ADVISORY-CRASH-DISTINCT-1: `(advisory check unavailable — skipped)` used to be
// printed for BOTH a crashed checker and a checker that ran — and it was printed
// through gatePass(), so under --quiet it was suppressed entirely. A checker that
// could not run now says so, in its own category.
const L1_LABEL = 'L1 chain edge contracts (advisory)';
gateStart(L1_LABEL);
{
  const r = runAdvisoryChecker('node scripts/check-chain-edge-contracts.mjs --quiet --json');
  let s = null;
  if (r.state !== 'UNAVAILABLE') { try { s = JSON.parse(r.out).summary; } catch { s = null; } }
  if (!s) {
    // A parseable --json report IS this checker's result. No report ⇒ no verdict,
    // whether the process died or exited 0 having printed something unreadable.
    gateUnavailable(L1_LABEL, r.state === 'UNAVAILABLE'
      ? r.reason
      : 'the checker exited but produced no parseable --json report, so there is no L1 verdict to read', r.out);
  } else {
    gatePass(`${s['L1-pass']} pass / ${s['L1-fail']} fail / ${s['L1-indeterminate']} indeterminate across ${s.chains_walked} chains (${s.edges_decided}/${s.edges_total} edges decided)`);
    if (r.state === 'WARNED') gatePass(`   ⚠ note: ${r.reason} (its documented contract is exit 0 always)`);
  }
}

// ── L2 chain contract composition: ADVISORY on existing chains, HARD on new/
//    changed ones ───────────────────────────────────────────────────────────
// CHAIN-FV-L2-1, spec §6.1. Ladder level L2 = "edge contracts composed and
// machine-checked (L2: contract composition)" — ⛔ NOT "formally verified".
// A chain whose shard file (chaingraph/graph/chains/<name>.json) was ADDED or
// EDITED in this diff must not enter/remain in the estate with an L2-fail edge
// — same split LAND-VERIFY-ADVISORY-SPLIT-1 already ships for count-drift.
// Existing, untouched chains stay advisory: L2-indeterminate never fails a
// gate at any tier (it is coverage, not wrongness), and the estate's own
// day-one measurement is that the honest surface today is mostly
// indeterminate (spec §0(c)/§5.2) — promoting that estate-wide would red
// every chain the day this ships, which spec §6.1 explicitly forbids.
// ⛔ L2-HARDLEG-BLOCKING-1 (2026-08-23) DID NOT WIDEN THAT. It closed the one way
// the HARD leg could fail to fire at all: a checker that produced no verdict while
// this diff touches a chain shard is now a hard failure instead of a printed note.
// Nothing else here changed tier — the estate's three standing L2-fail chains
// (dora-operational-resilience, rtp-participation, sme-credit-intelligence, measured
// 2026-08-23) stay exactly as advisory as they were, because they are untouched.
const L2_LABEL = 'L2 chain contract composition (advisory on existing / hard on new-changed)';
gateStart(L2_LABEL);
{
  const touchedChainFiles = new Set();
  const collectDiff = (args) => {
    try {
      execSync(`git diff --name-only ${args}`, { cwd: REPO, env, stdio: ['ignore', 'pipe', 'ignore'] })
        .toString().split('\n').forEach((f) => f && touchedChainFiles.add(f));
    } catch { /* best-effort */ }
  };
  collectDiff('HEAD');
  collectDiff('--cached');
  try {
    const base = touchedSetBase(); // PREPUSH-MERGE-HANG-1: PR base, not a stale @{u}
    collectDiff(`${base} HEAD`);
  } catch { /* no upstream — local diff already covers it */ }

  const touchedChainNames = new Set(
    [...touchedChainFiles]
      .filter((f) => f.startsWith('chaingraph/graph/chains/') && f.endsWith('.json') && !f.includes('/_fixtures/'))
      .map((f) => f.slice('chaingraph/graph/chains/'.length, -'.json'.length)),
  );

  const r = runAdvisoryChecker('node scripts/check-chain-l2-contracts.mjs --quiet --json');
  let rep = null;
  if (r.state !== 'UNAVAILABLE') { try { rep = JSON.parse(r.out); } catch { rep = null; } }

  // L2-HARDLEG-BLOCKING-1: ONE decision function answers the blocking question, and
  // the self-test above drives that same function. ⛔ Never re-derive it inline here.
  const leg = decideL2HardLeg(rep, touchedChainNames);
  const noVerdictReason = r.state === 'UNAVAILABLE'
    ? r.reason
    : 'the checker exited but produced no parseable --json report, so there is no L2 verdict to read';

  if (!rep) {
    // ADVISORY-CRASH-DISTINCT-1. ⚠ NAME WHAT IS LOST, not just that something is:
    // this block carries a HARD leg (touched chains must not enter with an L2-fail
    // edge), and a checker that cannot run silently takes that leg down with it.
    // ⛔ L2-HARDLEG-BLOCKING-1 CLOSED THAT: when the leg HAS subjects, a checker that
    // produced no verdict is now a hard failure, not a note. When it has none, the
    // loss is advisory-only and the exit code is still unchanged.
    if (leg.block) {
      gateFail(`❌ BLOCKED — ${noVerdictReason}`);
      console.error(`\n❌ L2 HARD GATE (no verdict): this diff adds/edits ${leg.subjects.length} chain shard(s) and the L2`);
      console.error('   checker produced no report, so the "a new/changed chain must not enter with an L2-fail');
      console.error('   edge" leg (spec §6.1) did NOT run over them. An unrun hard leg is an ABSENT result,');
      console.error('   never a pass (SO #34c):');
      for (const n of leg.subjects) console.error(`   ? ${n}: UNCHECKED — no L2 verdict exists for this chain`);
      console.error(`   ↳ ${noVerdictReason}`);
      const detail = (r.out || '').trim();
      if (detail) console.error('\n' + detail + '\n');
      console.error('   Fix: repair the checker, then re-run —');
      console.error('        node scripts/check-chain-l2-contracts.mjs --quiet --json');
      console.error('   ⛔ Not waivable by --keep-going: this is discovered after the gate loop, exactly like');
      console.error('      the L2-fail leg below, and for the same reason.');
      process.exit(1);
    }
    gateUnavailable(L2_LABEL, `${noVerdictReason} — the new/changed-chain HARD leg had no subject either (this diff adds/edits no chain shard), so nothing HARD was lost here; only the advisory estate-wide picture`, r.out);
  } else {
    const s = rep.summary;
    gatePass(`L2-G: ${s['L2-pass']} pass / ${s['L2-fail']} fail / ${s['L2-indeterminate']} indeterminate / ${s['L2-not-applicable']} not-applicable across ${rep.target_set_size} target chains (${s.edges_pass}/${s.edges_in_scope} in-scope edges pass, ${s.edges_not_applicable} n/a)`);
    // ⛔ Print L2-S and the authoring worklist too. A summary showing only L2-G would silently hide the
    // coupling that actually decides on this estate — and its fails, which are advisory on existing
    // chains but hard the moment a touched chain carries one (they land in chains[].findings, below).
    if (rep.l2s) gatePass(`   L2-S: ${rep.l2s['L2S-pass']} pass / ${rep.l2s['L2S-fail']} fail / ${rep.l2s['L2S-indeterminate']} indeterminate over ${rep.l2s.shared_fields_examined} shared input fields, estate-wide`);
    if (rep.l2g_authoring) gatePass(`   L2-G authoring worklist: ${rep.l2g_authoring.open_gate_edges} open gate rules over ${rep.l2g_authoring.distinct_producers} producers ⇒ ${rep.l2g_authoring.batches_required} batches`);

    if (leg.block) {
      console.error(`\n❌ L2 HARD GATE: ${leg.fails.length} new/changed chain(s) carry an L2-fail edge (spec §6.1 — new chains must not enter with a failing composition):`);
      for (const c of leg.fails) console.error(`   ✗ ${c.name}: ${c.findings.map((f) => f.code).join(', ')}`);
      // Unconditional exit, independent of --keep-going: this is discovered AFTER the main gate loop
      // (and its own keep-going accounting) has already run, so there is no later checkpoint that
      // would otherwise turn a recorded `failed` value into a non-zero exit code.
      process.exit(1);
    } else if (leg.unassessed.length) {
      // L2-HARDLEG-BLOCKING-1. ⚠ The pre-existing silent green inside this leg: the checker reads
      // the ASSEMBLED chaingraph/chaingraph.json, and a PR never regenerates it (SO #35 single
      // writer), so a brand-new chain shard is absent from the report — and the old line below
      // still said "checked, none L2-fail" about a chain nothing had assessed. It now SAYS SO.
      // ⛔ Deliberately NOT blocking: that would red every additive chain PR by construction, for
      // a shard the main-side assembler has not reached yet. Reported, never claimed as checked.
      gateFail(`   ⚠ ${leg.unassessed.length} of ${leg.subjects.length} touched chain shard(s) NOT CHECKED — absent from the assembled chaingraph.json this checker reads:`);
      for (const n of leg.unassessed) console.log(`       ? ${n} (shard not yet assembled — SO #35 single writer; no L2 verdict exists for it)`);
      if (leg.subjects.length > leg.unassessed.length) {
        console.log(`       ✓ the other ${leg.subjects.length - leg.unassessed.length} touched chain shard(s) were checked, none L2-fail.`);
      }
    } else if (leg.subjects.length) {
      gatePass(`   ✓ ${leg.subjects.length} touched chain shard(s) checked, none L2-fail.`);
    }
  }
}

// ── Advisory (non-blocking): version-prose drift ────────────────────────────
// The version-of-record gate (spec-version-consistency) enforces the <meta>
// marker. This --remnants pass surfaces stray vX.Y strings in PROSE so a spec
// bump doesn't leave the hub/spec pages describing an old version. It is NOISY
// (legitimately flags the AP2 *protocol* version + OCG layer versions), so it's
// ADVISORY, not a gate — eyeball it after a spec bump.
// ADVISORY-CRASH-DISTINCT-1: this one was the sharpest case of the defect. The
// script exits 1 when surfaces are genuinely out of sync and 2 on its own FATAL
// diagnosis — both REAL results — yet every one of those, plus a crash and a
// missing file, printed the same "(advisory check unavailable — skipped)". The
// findings the checker did produce were thrown away with the ones it could not.
const VERSION_PROSE_LABEL = 'version-prose drift (advisory)';
gateStart(VERSION_PROSE_LABEL);
{
  const r = runAdvisoryChecker('node chaingraph/standard/spec-version-consistency.mjs --remnants');
  if (r.state === 'UNAVAILABLE') {
    gateUnavailable(VERSION_PROSE_LABEL, r.reason, r.out);
  } else if (r.state === 'WARNED') {
    // Ran and reported. Advisory, exactly as before — this NEVER blocks.
    gateFail(`⚠ ADVISORY — ${r.reason}`);
    console.log('\n' + r.out.trim() + '\n');
  } else {
    gatePass('see `node chaingraph/standard/spec-version-consistency.mjs --remnants` after any spec-version bump');
  }
}

// ── Advisory (non-blocking): kernel schema-read divergence report ───────────
// SCHEMA-READ-DIVERGENCE-SWEEP-1 (2026-08-30). Mechanical both-directions sweep: every live
// kernel's input-field READS vs its DECLARED input schema (manifests/*.manifest.json primary,
// page-embedded manifest cross-check), verdict per kernel CLEARED / DIVERGES / UNPARSEABLE.
// Per-kernel lines: chaingraph/reports/schema-read-divergence-2026-08-30.tsv (regenerate with
// `node scripts/check-schema-read-divergence.mjs --tsv <path>`).
// ADVISORY BY DESIGN, exit 0 always: the day-one estate measurement carries a large known
// divergence baseline (art-09-class name mismatches — 6 kernels — plus 537 kernels with NO
// declared schema anywhere), and promoting this to a hard gate is a SEPARATE follow-on row to
// be taken once the confirmed hits are fixed or baselined — never a side effect of this line.
const SCHEMA_DIV_LABEL = 'kernel schema-read divergence (advisory report)';
gateStart(SCHEMA_DIV_LABEL);
{
  const r = runAdvisoryChecker('node scripts/check-schema-read-divergence.mjs --summary');
  if (r.state === 'UNAVAILABLE') {
    gateUnavailable(SCHEMA_DIV_LABEL, r.reason, r.out);
  } else {
    const line = (r.out || '').trim().split('\n').filter(Boolean).pop() || 'no summary line printed — see node scripts/check-schema-read-divergence.mjs';
    gatePass(line);
    if (r.state === 'WARNED') gateFail(`   ⚠ note: ${r.reason} (its documented contract is exit 0 always)`);
  }
}

// ── Advisory (non-blocking): declared consumes: edges vs suppliers ──────────
// CONSUMES-EDGE-CHECK-1 (2026-09-05). Every kernel that declares `consumes:`
// (a supplier threshold table pinned locally for deterministic compute) is
// probed through its own compute() per year and compared with the supplier's
// published table — equivalence classes BYTE-EQUAL / SUBSET-BY-YEAR / MISMATCH,
// declared expectations per edge (art-234's known silent year-fallback is
// DECLARED MISMATCH while CCPP-FIX-ART234-1 is open; observed-vs-declared
// disagreement in either direction is a reported SURPRISE). RED control:
// scripts/check-consumes-edges.test.mjs (mutation-adequacy fixture, in GATES).
// ADVISORY BY DESIGN, exit 0 always: report-only first; blocking promotion is a
// SEPARATE decision with measured cost — never a side effect of this line.
const CONSUMES_EDGE_LABEL = 'declared consumes: edges vs suppliers (advisory report, CONSUMES-EDGE-CHECK-1)';
gateStart(CONSUMES_EDGE_LABEL);
{
  const r = runAdvisoryChecker('node scripts/check-consumes-edges.mjs --summary');
  if (r.state === 'UNAVAILABLE') {
    gateUnavailable(CONSUMES_EDGE_LABEL, r.reason, r.out);
  } else {
    const line = (r.out || '').trim().split('\n').filter(Boolean).pop() || 'no output — see node scripts/check-consumes-edges.mjs';
    gatePass(line);
    if (r.state === 'WARNED') gateFail(`   ⚠ note: ${r.reason} (its documented contract is exit 0 always)`);
  }
}

// ── Advisory (non-blocking): cross-kernel consistency surprises ─────────────
// CCPP-GATE-WIRE-1 (7F gate-lift ruling 2026-09-07T11:17Z). The cross-kernel
// consistency property harness (chaingraph/kernels/__consistency__/, pilot
// PR #1649) wired in per the pilot report §8.2: the runner's exit code already
// implements the declared-expectation invariant (exit 1 on any observed-vs-
// declared mismatch, either direction — NEVER a property-count or must-be-green
// gate), and "the wiring is a preflight entry and nothing else". Deliberately
// ADVISORY here, same shape as CONSUMES-EDGE-CHECK-1 above: three properties
// declare VIOLATION today (open findings whose fix rows CCPP-FIX-ART06-1 /
// ART234-1 / ART236-1 are serialized on this row), so a blocking gate would
// red main on the very defects those rows exist to fix. A surprise prints a
// loud SURPRISES block and never fails preflight; the blocking flip is
// CCPP-GATE-BLOCK-1 (the wrapper scripts/run-consistency.mjs already carries
// the --enforce disposition for it). Wall-seconds are printed on every run.
const CCPP_CONSISTENCY_LABEL = 'cross-kernel consistency surprises (advisory report, CCPP-GATE-WIRE-1)';
gateStart(CCPP_CONSISTENCY_LABEL);
{
  const r = runAdvisoryChecker('node scripts/run-consistency.mjs');
  if (r.state === 'UNAVAILABLE') {
    gateUnavailable(CCPP_CONSISTENCY_LABEL, r.reason, r.out);
  } else {
    const line = (r.out || '').trim().split('\n').filter(Boolean).find((l) => l.startsWith('run-consistency:'))
      || 'no summary line printed — see node scripts/run-consistency.mjs';
    gatePass(line);
    if (r.state === 'WARNED') {
      gateFail('   ⚠ SURPRISES — an observed-vs-declared mismatch fired in the consistency harness (ADVISORY: printed, NOT blocking; blocking flip is CCPP-GATE-BLOCK-1)');
      console.log('\n' + r.out.trim() + '\n');
    }
  }
}

// ── BLOCKING: AIN Bridge block drift (BRIDGE-SNIPPET-SYNC-GEN-1, promoted by
// BRIDGE-SNIPPET-ROLL-1 batch 6) ──
// scripts/sync-ain-bridge.mjs --check re-derives every page's bridge region
// from the master snippet (scripts/ain-bridge-v1.snippet.html) and reports the
// pages whose bytes differ. Was ADVISORY while the ROLL backlog existed (2026-09-28
// measured: 600 pages scanned, 595 drifted, 5 SKIP) — a blocking gate on that
// backlog would have reded main on the exact debt row BRIDGE-SNIPPET-ROLL-1
// existed to clear. That row's batches 1–6 (PRs #2142 #2147 #2149 #2150 #2151 +
// this one) rolled every reachable page; 2026-09-30 measured: 93 → 0 DRIFTED,
// 5 SKIP. With the backlog at zero the promotion this block always anticipated is
// this row's own last batch: DRIFT (a non-zero --check exit) now BLOCKS, shaped
// like L2-HARDLEG-BLOCKING-1 — after the gate loop, --keep-going cannot waive it.
// Run `node scripts/sync-ain-bridge.mjs --check --summary` to see where the
// count stands now. The SKIP list is the load-bearing half of the output:
// those pages are shapes the generator deliberately will not rewrite (a bridge
// that is not in its own script element, a page carrying two CFG lines), and
// they are the pages the ROLL row did NOT reach — they stay visible here, not
// gate-red, because the generator's own shape contract refuses them by design.
const BRIDGE_SYNC_LABEL = 'AIN Bridge block drift vs the master snippet (BLOCKING, BRIDGE-SNIPPET-SYNC-GEN-1 promoted by BRIDGE-SNIPPET-ROLL-1 batch 6)';
gateStart(BRIDGE_SYNC_LABEL);
{
  const r = runAdvisoryChecker('node scripts/sync-ain-bridge.mjs --check --summary');
  if (r.state === 'UNAVAILABLE') {
    gateUnavailable(BRIDGE_SYNC_LABEL, r.reason, r.out);
  } else {
    const lines = (r.out || '').trim().split('\n').filter(Boolean);
    const driftLine = lines.find((l) => l.startsWith('sync-ain-bridge:'));
    gatePass(driftLine || 'no summary line printed — see node scripts/sync-ain-bridge.mjs --check');
    for (const l of lines.filter((l) => l.trim().startsWith('SKIP'))) console.log(l);
    if (r.state === 'WARNED') {
      gateFail(`✗ DRIFT — ${driftLine || r.reason} · fix: node scripts/sync-ain-bridge.mjs <drifted pages> (SKIP pages are out of scope by the generator's own shape contract)`);
      console.log('\n' + r.out.trim() + '\n');
      process.exit(1); // BLOCKING (was advisory): discovered after the gate loop, like L2-HARDLEG-BLOCKING-1 — no later checkpoint would otherwise make a recorded failure exit non-zero.
    }
  }
}

// ── Advisory (non-blocking): COVERED delta impact (COVERED-DELTA-IMPACT-1) ──
// When this diff changes scripts/derived-artifacts.mjs COVERED, reports the knock-on effects the
// entry's own vet missed on 2026-11-24 (#3208 PER_PR_PAGE_PATCHERS, #3282 regen order / main-only
// path): main-only delta, pr-sync delta, order / fixpoint, PR-side readers. Silent when COVERED is
// unchanged. ADVISORY BY DESIGN, exit 0 always (--strict is for manual use only).
const COVERED_DELTA_LABEL = 'COVERED delta impact (advisory, COVERED-DELTA-IMPACT-1)';
gateStart(COVERED_DELTA_LABEL);
{
  const r = runAdvisoryChecker('node scripts/check-covered-delta-impact.mjs');
  if (r.state === 'UNAVAILABLE') {
    gateUnavailable(COVERED_DELTA_LABEL, r.reason, r.out);
  } else {
    const flags = (r.out.match(/^\s*FLAG\b/gm) || []).length;
    gatePass(flags ? `${flags} FLAG(s), advisory: run node scripts/check-covered-delta-impact.mjs` : 'COVERED unchanged or no flags');
    if (flags) console.log('\n' + r.out.trim() + '\n');
    if (r.state === 'WARNED') gateFail(`   ⚠ note: ${r.reason} (its documented contract is exit 0 always)`);
  }
}

// ── Advisory (non-blocking): Lighthouse llms.txt audit (LLMS-TXT-AGENTIC-1) ──
// Runs Chrome Lighthouse's llms.txt audit (agentic-browsing) against the local
// llms.txt IF a lighthouse binary is already on PATH; otherwise prints SKIP.
// Advisory by design, exit 0 always, never installs anything (SO #10). The
// mechanical gate for the llms.txt agent-tasks block remains the derived-
// artifact freshness gate (gen-estate-map.mjs --check, COVERED id estate-map).
// Last preflight line per the row's fence.
const LH_LLMS_LABEL = 'llms.txt Lighthouse audit (advisory, LLMS-TXT-AGENTIC-1)';
gateStart(LH_LLMS_LABEL);
{
  const r = runAdvisoryChecker('node scripts/check-llms-lighthouse.mjs');
  if (r.state === 'UNAVAILABLE') {
    gateUnavailable(LH_LLMS_LABEL, r.reason, r.out);
  } else {
    const line = (r.out || '').trim().split('\n').filter(Boolean).pop() || 'no output — see node scripts/check-llms-lighthouse.mjs';
    gatePass(line);
    if (r.state === 'WARNED') gateFail(`   ⚠ note: ${r.reason} (its documented contract is exit 0 always)`);
  }
}

// ── ADVISORY-CRASH-DISTINCT-1: checkers that produced NO result ─────────────
printUnavailableBlock();

const UNAVAILABLE_CLAUSE = unavailableClause(unavailableAdvisories.length);
if (KEEP_GOING && waivedCount) {
  // Reached only via --expect-red: every gate ran, the declared one(s) are still
  // red, and saying "PASSED" here would be the exact overclaim this mode removes.
  console.log(`\n⚠️  preflight COMPLETE — every gate reached; ${waivedCount} DECLARED-RED gate(s) waived (${EXPECT_RED.join(', ')}), every other gate green.${UNAVAILABLE_CLAUSE}`);
  console.log('   This is NOT an unqualified pass. The waived gate(s) above are still red.');
} else if (AFFECTED) {
  // AFFECTED-GATES-PREPUSH-1: a subset verdict must never read as the full suite (SO #34c).
  console.log(`\n✅ preflight --affected PASSED — the ${RUN_GATES.length} gate(s) (always-on hygiene set plus this diff's path classes) are green. NOT the full suite: CI still runs every gate on the PR head and the merge_group tree.${UNAVAILABLE_CLAUSE}`);
} else if (SHARD) {
  console.log(`\n✅ preflight shard ${SHARD.index}/${SHARD.count} PASSED — ${RUN_GATES.length} of ${FULL_RUN_GATES.length} gates + the inline and post-loop checks green (full-list sha ${FULL_LIST_SHA}). NOT the full suite: the other shards carry the rest, and scripts-verify / required fails if any shard fails or does not run.${UNAVAILABLE_CLAUSE}`);
} else {
  console.log(`\n✅ preflight PASSED — all hard CI gates green. Safe to push.${UNAVAILABLE_CLAUSE}`);
}
