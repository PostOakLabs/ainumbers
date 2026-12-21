#!/usr/bin/env node
// check-workflow-gate-parity.mjs — CI ↔ preflight gate parity, on THREE axes.
//
//   AXIS 1 — PRESENCE (2026-07-24, original).  Fail if a BLOCKING CI workflow
//   runs a `node <script>` gate that scripts/preflight.mjs does NOT run locally.
//
//   AXIS 2 — STATUS (WORKFLOW-GATE-PARITY-ASSERT-1, 2026-08-23).  Fail if the
//   SAME gate command is ADVISORY at one call site and BLOCKING at another, in a
//   context both call sites can reach, WITHOUT that divergence being declared.
//
//   AXIS 3 — REVERSE PRESENCE (CONTRACT-CLAIM-COVERAGE-1, 2026-08-30).  Fail if
//   scripts/preflight.mjs runs a `node <script>` gate that NO blocking workflow
//   runs, unless that gate is allowlisted in PREFLIGHT_ONLY with a reason.
//
// WHY AXIS 3: axis 1 is an IMPLICATION, and it only ever ran in one direction —
// workflow ⊆ preflight. The converse hole is the one doctrine sits over. The
// 2026-08-23 doctrine-execution audit (0xAlpha/audits/, finding F3) measured it:
//
//     scripts/check_tools.js
//        · CONTRACT.md §6.2 calls it "the BLOCKING first gate"
//        · appears in ZERO workflow files; deploy-to-dreamhost.yml's hand-written
//          gate list omits it; it is reached in CI only via scripts-verify.yml's
//          PATH-SCOPED `node scripts/preflight.mjs` invocation
//
// A gate whose only CI route is another workflow's paths filter is not "blocking"
// in the sense doctrine claims — change a `paths:` glob and the gate silently
// stops running, with nothing red anywhere. Axis 1 could never see this: it asks
// only whether CI's gates are in preflight, never whether preflight's gates are
// in CI. That one-directional implication prints green over the whole hole, and
// it manufactures `--no-verify` bypasses (a gate red locally and absent from CI
// reads to a session as "local-only noise").
//
// ⛔ AXIS 3 CHANGES NO GATE'S WIRING, exactly as axis 2 changes no gate's status.
// It requires each preflight-only gate to be DECLARED — wiring one into a
// workflow is a separate decision and a separate row.
//
// WHY AXIS 1: preflight.mjs is the pre-push hook and claims "green preflight ⇒
// green CI". That held only by hand — an audit (2026-07-24) found two node gates
// in CI that preflight never ran (verify-proposals.mjs, the Node leg of
// check-engine-parity.mjs), the same drift class that let the worker repo's §23
// gate reach a red master. The existing check-generator-coverage.mjs guard only
// covers `--check` generators, so test/verify-shaped gates slipped past it.
//
// WHY AXIS 2: presence parity is not enough, because RUNNING a gate and BLOCKING
// on it are different things and they are decided SEPARATELY at every call site.
// MERGEQUEUE-GATE-PARITY-1 (PR #1488) proved the mechanism at file and line:
// "is this gate blocking?" is a property of the CALL SITE, not of the gate. It
// fixed variant 1 (merge_group advisory vs push blocking on an identical SHA).
// This is variant 4 — advisory in preflight, hard in CI:
//
//     scripts/gen-registry-kernel-resolve.mjs --check
//        · derived-artifacts.mjs COVERED id 'registry-kernel-resolve'
//          ⇒ in advisoryGates() ⇒ preflight.mjs DOWNGRADES it on a branch
//        · land-verify.yml invokes it RAW ⇒ hard-red on the same PR
//
// ASSEMBLE-LAND-ART231-1 deferred a missing registry record to main's writer on
// the (locally correct) reading that the gate was advisory, and
// `land-verify / required` stayed red until the record was written in-PR. That
// incident is SO #54; this axis is its mechanical enforcement.
//
// THE REMEDY WAS ALREADY SPECIFIED AND NEVER IMPLEMENTED. run-gate.mjs's own
// header says, of itself: "This wrapper is the ONE place the split lives for CI
// workflow steps, so check-workflow-gate-parity.mjs can assert every derived
// gate in every workflow goes through it instead of re-deriving the logic per
// file." Axis 2 is that assertion, plus the declaration escape hatch the row
// requires, because DIVERGENCE IS NOT AUTOMATICALLY A DEFECT — a gate genuinely
// advisory locally and blocking in CI can be a deliberate choice. What is a
// defect is UNDECLARED divergence.
//
// ⛔ THIS FILE CHANGES NO GATE'S STATUS. It only asserts that each status is
// stated once and agrees with itself. Promoting a gate from advisory to blocking
// is a hard-gate decision (L2-HARDLEG-BLOCKING-1), not this checker's.
//
// ── THE STATUS MODEL ──────────────────────────────────────────────────────────
// Two statuses, and exactly two mechanisms produce them:
//   'blocking'        — a raw invocation. Non-zero exit fails the run, always.
//   'advisory-on-pr'  — the SPLIT: warn+exit 0 in a PR/merge_group context,
//                       block on main. Produced by exactly one mechanism per
//                       call site — `node scripts/run-gate.mjs <cmd>` in a
//                       workflow, or membership in advisoryGates() for
//                       preflight.mjs (which applies the same split inline).
//
// CONTEXT REACHABILITY IS PART OF THE COMPARISON, not an afterthought. A
// workflow with no `pull_request` / `merge_group` trigger only ever evaluates in
// a MAIN context, where 'advisory-on-pr' and 'blocking' are behaviourally
// IDENTICAL. A raw invocation there is therefore consistent BY CONSTRUCTION and
// is not a divergence — deploy-to-dreamhost.yml (push-to-main only) invokes 11
// advisory gates raw and not one of them is a defect. Only call sites that share
// a PR-reachable context can disagree.
//
// A THIRD MECHANISM EXISTS AND IS DELIBERATELY NOT MODELLED AS A DIVERGENCE:
// some gates carry the split INSIDE the script (check-compute-proof-coverage.mjs
// and check-kernel-coverage.mjs call isMainContext() themselves). Those are
// invoked raw at every call site, so every call site agrees; the script is the
// single writer of its own status and there is nothing here to drift.
//
// ── NO SILENT GREEN (SO #34c: absence is a distinct state, never a pass) ──────
// Every way this checker could quietly conclude "consistent" without measuring
// anything is closed by an explicit assertion:
//   (a) UNCLASSIFIED WORKFLOW — every file under .github/workflows must appear
//       in BLOCKING_WORKFLOWS or NOT_A_GATE. A new workflow cannot arrive
//       unmeasured. (The 2026-08-16 prose sweep in this file's comments had
//       already rotted: 5 of 22 workflows were absent from it.)
//   (b) STALE CLASSIFICATION / DECLARATION — every workflow name and every
//       declaration key must resolve to something that actually exists, so an
//       exemption cannot outlive the call site it excused.
//   (c) UNCALLED ADVISORY GATE — an entry in advisoryGates() invoked at ZERO
//       call sites is not "consistent", it is a gate that never runs. It must
//       be declared in NO_CALL_SITE with a reason.
//   (d) ARGUMENT DRIFT — a call site invoking an advisory gate's SCRIPT with a
//       different argument string is NOT silently "some other command". Exact
//       string grouping would make `foo.mjs --check --strict` invisible to a
//       comparison against `foo.mjs --check`. Every such sibling must be
//       declared in DISTINCT_LEGS as a deliberately separate gate leg.
//   (e) AN UNMODELLED SOFTENER — `continue-on-error:`, `|| true`, `set +e` on a
//       gate step in a blocking workflow is a THIRD way to make a gate advisory
//       that this model does not know about. Any occurrence must be declared.
//   (f) ACCOUNTING — every advisory gate lands in exactly one census bucket and
//       the buckets must sum to the total, or the run fails as `uncategorised`.
//   (g) EMPTY REVERSE SET (axis 3) — if the preflight gate-script set comes back
//       empty, axis 3 has compared nothing and must fail closed rather than
//       report "every preflight gate is wired".
//   (h) NON-BLOCKING WIRING (axis 3) — a gate present only in a workflow that
//       gates no merge is NOT wired. Being named in a scheduled or post-merge
//       workflow is not CI enforcement, and must not read as one.
//
// SCOPE: node-invoked script gates only (`node <path>.mjs|.js`) — the drift
// class that has actually bitten us. Python/shell gates and non-node engine legs
// (Bun, QuickJS via `bun run`/`qjs`) are out of scope by construction: they
// don't match the `node ` prefix, so they're never demanded of preflight.
// Zero-dep, text-based.
//
// USAGE
//   node scripts/check-workflow-gate-parity.mjs                 — check (exit 1 on drift)
//   node scripts/check-workflow-gate-parity.mjs --census        — print the full call-site census
//   node scripts/check-workflow-gate-parity.mjs --no-declarations
//        — ignore DECLARED_DIVERGENCES. The SO #40(b) RED lever: proves the
//          assertion still SEES the declared cases instead of having been
//          quietly narrowed until nothing matches.
//   node scripts/check-workflow-gate-parity.mjs --no-allowlist
//        — ignore PREFLIGHT_ONLY. The same lever for axis 3: proves the reverse
//          assertion still sees every preflight-only gate, check_tools.js
//          included, rather than having been narrowed until nothing matches.
import { readFileSync } from "node:fs";
import { execFileSync } from "node:child_process";
import { gitEnv } from "./_git-env-lib.mjs";
import { resolve, dirname, basename } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const WF = resolve(ROOT, ".github/workflows");
const PREFLIGHT = resolve(ROOT, "scripts/preflight.mjs");

export const HARD = "blocking";
export const SPLIT = "advisory-on-pr";
const PREFLIGHT_SITE = "scripts/preflight.mjs";

// Workflows that gate a merge or deploy (push/PR). Scheduled/mirror/publish/SAST
// workflows are not merge gates and are excluded — but they are no longer
// excluded by SILENCE: see NOT_A_GATE below, which must cover every remaining
// file so the two lists together account for .github/workflows exhaustively.
//
// JSDOC-CHECKJS-PREFLIGHT-1 SWEEP (2026-08-16) — original classification of
// every workflow, kept for its reasoning. Two classes only:
// `pr-gate-not-covered` (runs on pull_request and/or a push that can red a PR or
// main — belongs in BLOCKING_WORKFLOWS, or in CI_ONLY below with a NAMED
// physical reason if its node gate genuinely cannot run pre-push) vs
// `not-a-gate` (schedule/dispatch/deploy/sync — never blocks a merge, so parity
// has nothing to check).
//
//   pr-gate-not-covered, ADDED to BLOCKING_WORKFLOWS this sweep:
//     - jsdoc-checkjs.yml     — the incident this row exists to fix (see gate
//                               above); node scripts/jsdoc-checkjs-gate.mjs,
//                               now also in preflight.mjs.
//     - c2patool-oracle.yml   — pull_request (paths-filtered) + push main;
//                               node scripts/c2patool-oracle-compare.mjs, but
//                               that gate needs a downloaded+sha256-verified
//                               c2patool RUST BINARY, not npx-fetchable — see
//                               CI_ONLY below.
//     - ci-anchor.yml         — pull_request, no paths filter, is itself the
//                               required-status-check anchor (SO #22); zero
//                               `node` gates in its body (one `echo`), so
//                               listing it here documents the classification
//                               with no parity delta.
//     - zizmor.yml            — pull_request + push main (paths-filtered);
//                               runs a fetched Rust binary via a pinned
//                               Action, zero `node` gates in its body, so
//                               listing it here documents the classification
//                               with no parity delta.
//   pre-existing, already covered:
//     - deploy-to-dreamhost.yml, html-verify.yml, land-verify.yml,
//       scripts-verify.yml, cross-engine-parity.yml, proposals-verify.yml
const BLOCKING_WORKFLOWS = [
  "deploy-to-dreamhost.yml",
  "html-verify.yml",
  "land-verify.yml",
  "scripts-verify.yml",
  "cross-engine-parity.yml",
  "proposals-verify.yml",
  "jsdoc-checkjs.yml",
  "c2patool-oracle.yml",
  "ci-anchor.yml",
  "zizmor.yml",
  "unwired-gates.yml",
];

// Every OTHER workflow, with the reason it gates no merge. BLOCKING_WORKFLOWS ∪
// NOT_A_GATE must equal the tracked contents of .github/workflows EXACTLY, both
// directions — an unclassified new workflow is a hard failure, and a stale entry
// for a deleted workflow is too. Before WORKFLOW-GATE-PARITY-ASSERT-1 this
// classification existed only as prose in the comment above, and had already
// rotted: automerge-label.yml, fullsuite-schedule.yml, mutation-full-scheduled.yml,
// ruleset-apply.yml and ruleset-drift-gate.yml were all absent from it.
const NOT_A_GATE = new Map([
  ["dafny-verify.yml",
    "the published-Dafny-proof quarantine: re-runs `dafny verify` on chaingraph/fv/dafny/*/model.dfy " +
    "with the pinned toolchain and recomputes the recorded digests. A red on an UNCHANGED proof is a " +
    "non-blocking quarantine annotation surfaced for review, never a merge blocker - it is deliberately " +
    "NOT in branch protection's required checks, runs no estate gate, and kernel-edit staleness is " +
    "enforced by the badge gate (scripts/check-fv-pilot-badge.mjs), not by this workflow."],
  ["replay-result-matrix.yml",
    "workflow_dispatch only; replays the fixture corpus on three OSes and uploads the result files. " +
    "No pull_request, push or merge_group trigger, never a required check, attests nothing."],
  ["replay-house-attest.yml",
    "workflow_dispatch + daily schedule only, guarded to the upstream repository; replays the fixture corpus " +
    "and attests the result. No pull_request, push or merge_group trigger, never a required check."],
  ["replay-witness.yml",
    "workflow_dispatch only, guarded to forks; replays the fixture corpus on three hosted operating systems " +
    "and attests the beacon and the result with the fork's own identity. No pull_request, push or merge_group " +
    "trigger, never a required check. A job-level guard skips it on upstream and a source-commit guard refuses " +
    "any fork whose checked-out commit does not exist in the upstream repository."],
  ["replay-witness-collect.yml",
    "workflow_dispatch + daily schedule only, guarded to the upstream repository; lists forks, verifies witness " +
    "attestations and uploads the measured roll as an artifact, opening one issue per corpus digest that has a " +
    "disagreement. Every step is non-fatal. No pull_request, push or merge_group trigger, never a required check, " +
    "commits nothing (the roll is written on main by derived-artifacts.mjs id 'replay-witness-roll')."],
  ["swh-save.yml",
    "workflow_dispatch + push tags only, continue-on-error; no pull_request or merge_group trigger, so it gates no merge."],
  ["automerge-label.yml",
    "pull_request: [labeled] automation that PERFORMS the merge (SO #37's label path); " +
    "it is not a required status check and blocks nothing."],
  ["deploy-docs.yml",
    "push main only — deploys the docs subdomain post-merge."],
  ["deploy-drift-check.yml",
    "schedule + workflow_dispatch only."],
  ["derived-artifacts-regen.yml",
    "push main only — the SO #35 single-writer regen, post-merge."],
  ["derived-regen-deadman.yml",
    "workflow_run listener on derived-artifacts-regen.yml (main-only, completed) — the " +
    "failure alarm: retry-once (10 min backoff) plus ONE tracking issue via the shared " +
    "scheduled-red-issue tracker, plus (REGEN-RED-STOPS-THE-LINE-1) an advisory " +
    "derived-regen/main commit status on the failing/healed SHA — a status is not a check " +
    "run and can never be required. It has no pull_request, merge_group or push trigger of " +
    "its own, runs no estate gate, and blocks no merge — it reports a main-side red after " +
    "the fact."],
  ["dispatch-heartbeat.yml",
    "push main only — post-merge report that the queue drain workflows were dispatched within the " +
    "hour, via ONE tracking issue on the shared scheduled-red-issue tracker. No pull_request or " +
    "merge_group trigger, runs no estate gate, never a required check, blocks no merge."],
  ["fullsuite-schedule.yml",
    "schedule (weekly) + workflow_dispatch only; steps are continue-on-error by design " +
    "so the whole suite reports rather than stopping at the first red."],
  ["gitlab-backup.yml",
    "schedule (monthly) + workflow_dispatch only — the off-GitHub backup push of main and tags " +
    "to GitLab, post-merge. It has no pull_request, merge_group or push trigger, runs no node " +
    "gate, and blocks no merge."],
  ["helm-guide-freshness-schedule.yml",
    "schedule only."],
  ["mutation-full-scheduled.yml",
    "schedule (nightly) + workflow_dispatch only — full-estate mutation scan, reports."],
  ["vintage-horizon-schedule.yml",
    "schedule (weekly) + workflow_dispatch only (VINTAGE-HORIZON-1) — reads data/vintages.json and " +
    "the clock, no network; it has no pull_request, merge_group or push trigger, so it can never " +
    "be required and blocks no merge. Its red opens one tracking issue through the shared tracker."],
  ["prepush-attestation.yml",
    "push main + workflow_dispatch only, so it never gates a merge. Its node gate " +
    "(check-prepush-attestation.mjs) is main-side BY CONSTRUCTION: it verifies git notes " +
    "on commits that exist only after a merge, and the note it reads is written by the very " +
    "hook that would invoke it. Pre-push there is nothing to check, so parity has nothing to " +
    "demand (PREPUSH-ATTEST-CHECK-1)."],
  ["pr-autofix.yml",
    "pull_request only (PR-AUTOFIX-DERIVABLES-1) — the autofix.ci-pattern WRITER workflow: " +
    "it runs the per-PR derivable writers (SO #59 §18 baseline bump via the ephemeral " +
    "scratch assembly, gen-manifest-examples --write --only, check-ask-agent-block --write, " +
    "check-a11y-tree --write) on the PR head branch and pushes the diff back as the " +
    "spec-sync App. It gates no merge: the pushing run ends green with an 'autofix pushed' " +
    "notice (exit 1 by design until 2026-10-29) and is not a required status " +
    "check; the required set is unchanged. " +
    "Its writer invocations are the --write/--update-baseline legs of gate scripts, not " +
    "gate verdicts — the HARD-on-pull_request verdicts live in scripts-verify.yml's and " +
    "land-verify.yml's promoted gate steps, which are classified here as usual."],
  ["scheduled-red-issue.yml",
    "workflow_call only (NIGHTLY-RED-ISSUE-OPENER-1) — the shared reusable tracker the three " +
    "report-only surfaces call as a final job to open/update/close ONE tracking issue per " +
    "surface. It gates nothing: it has no pull_request, merge_group or push trigger of its own, " +
    "and its callers (mutation-full-scheduled.yml, fullsuite-schedule.yml, prepush-attestation.yml) " +
    "are each NOT_A_GATE here for their own reasons. Its node invocations are the tracker script " +
    "and its own control suite, neither of which is an estate gate preflight could usefully run."],
  ["ruleset-apply.yml",
    "push main (.github/rulesets/** only) + workflow_dispatch — applies a ruleset after merge."],
  ["ruleset-drift-gate.yml",
    "schedule (weekly) + workflow_dispatch only — reports ruleset drift, blocks no merge."],
  ["standards-watch.yml",
    "schedule + workflow_dispatch only."],
  ["sync-chaingraph-spec.yml",
    "push main only — post-merge mirror sync."],
]);

// node gates that legitimately run ONLY in CI, each with the reason it cannot run
// pre-push. Keep tight — every entry is a hole in "green preflight ⇒ green CI".
const CI_ONLY = new Map([
  ["check-slow-gates.mjs",
    "advisory job-summary step in scripts-verify.yml's shard-0 leg: it compares the recorded " +
    "per-gate wall times against that job's timeout-minutes and prints WARN lines. It always " +
    "exits 0 (never a pass/fail gate) and reads a timings file refreshed from CI runs, so " +
    "there is nothing preflight.mjs could usefully assert. Own selftest: scripts/check-slow-gates.test.mjs."],
  ["mutation-verdict-from-pr.mjs",
    "merge_group-only seeding step in scripts-verify.yml's tier shard: it reads the PR head's green " +
    "run and downloads its verdict artifact through the GitHub API with the job's GITHUB_TOKEN, so " +
    "there is nothing to run pre-push. It is fail-open to running (any error leaves the verdict " +
    "directory empty) and has its own selftest, scripts/ci/mutation-verdict-from-pr.test.mjs."],
  ["derived-selftest-seed.mjs",
    "merge_group seeding step (and pull_request record step) in scripts-verify.yml's derived-selftest " +
    "job: it reads the PR head's green run and downloads its hash-record artifact through the GitHub " +
    "API with the job's GITHUB_TOKEN, so there is nothing to run pre-push. It fails closed to the full " +
    "selftest (any mismatch or error leaves seeded=false) and has its own selftest, " +
    "scripts/ci/derived-selftest-seed.test.mjs, registered in preflight.mjs."],
  ["check-node-surface-parity.mjs",
    "runs in unwired-gates.yml in REPORT MODE ONLY (continue-on-error + summary artifact): " +
    "it is red on main today (171/624 compared page<->kernel pairs divergent), so adding it " +
    "to preflight.mjs's blocking GATES would red every pre-push. It surfaces page<->kernel " +
    "output_payload drift per CI run; promotion to blocking is a separate later decision " +
    "after the drift sweep lands. Not a softener of any existing gate — it is a new, " +
    "always-report surface."],
  ["c2patool-oracle-compare.mjs",
    "needs a downloaded + sha256-verified c2patool RUST BINARY (c2patool-oracle.yml) — " +
    "not npx-fetchable like TypeScript, and this repo installs no CI-only binaries pre-push."],
  ["check-ci-relevant.mjs",
    "always-report CI shape's `relevant` job helper — decides whether a path-filtered " +
    "pull_request should run its substantive job. Reads github.event.pull_request base/head " +
    "SHAs from env:, meaningless outside an actual PR event; always exits 0 (never a pass/fail " +
    "gate, so it has nothing preflight.mjs could usefully assert)."],
  ["check-deploy-superseded.mjs",
    "DEPLOY-REGEN-RACE-1's classifier for deploy-to-dreamhost.yml's `supersede` job. MAIN-ONLY BY " +
    "CONSTRUCTION, which is the named physical reason: it answers \"is this push-to-main Deploy run " +
    "superseded by the commit derived-artifacts-regen.yml is about to push?\", and on a branch there is no " +
    "regen bot to race — nothing exists for it to measure. It is also not a gate: it always exits 0 and its " +
    "only output is a job-level `superseded` flag (standing down is the privilege, so every unknown resolves " +
    "to \"do not stand down\" = today's behaviour). Its pre-push coverage is its paired control, " +
    "scripts/check-deploy-superseded.test.mjs, which IS in preflight.mjs's GATES and whose last block " +
    "re-derives the gate set from the real workflow text, so this entry is not a measurement hole."],
  ["check-served-egress.mjs",
    "SERVED-EGRESS-CHECK-1's post-deploy smoke step in deploy-to-dreamhost.yml. MAIN-ONLY BY " +
    "CONSTRUCTION, same named-physical-reason shape as check-deploy-superseded.mjs above: it fetches " +
    "the LIVE site (fixed sample pages + the /.well-known/deploy-checksums.txt byte-integrity sample) " +
    "and diffs the SERVED bytes against repo source — on a branch push there is no deployment of that " +
    "branch anywhere to fetch, so pre-push there is nothing to compare against. Its pre-push coverage " +
    "is its paired fixture control scripts/check-served-egress.test.mjs, which IS in preflight.mjs's " +
    "GATES and proves the detector fires on the exact art-129 beacon shape, a served-but-not-source " +
    "external ref, and a sha256 mismatch vs the deployed manifest — so this entry is not a measurement hole."],
  ["run-gate.mjs",
    "LAND-VERIFY-ADVISORY-SPLIT-1 dispatcher, not a gate itself — it wraps the SAME command " +
    "strings this regex already extracts from the workflow text (e.g. verify-counts.mjs, " +
    "check-nav-reachability.mjs), which land on preflight.mjs's own parity requirement via " +
    "their own basenames. preflight.mjs applies the identical PR-advisory/main-blocking split " +
    "inline via derived-artifacts.mjs's isMainContext()/advisoryGates() (no separate CLI " +
    "invocation needed locally), so run-gate.mjs itself has nothing for preflight to run."],
]);

// ── AXIS 3 ALLOWLIST: node gates preflight runs that NO blocking workflow runs ─
// Keyed by script BASENAME (axis 3 asks "does CI run this gate at all?", which is
// a question about the script, not about one argument string). Every entry is a
// hole in the converse of "green preflight ⇒ green CI": it is a gate a session
// must pass locally that CI would not independently catch.
//
// ⛔ AN ENTRY IS A DECLARATION, NOT A FIX. Wiring a gate into a workflow is a
// separate decision (CI minutes, path filters, required-check surface) and a
// separate row — CONTRACT-CLAIM-COVERAGE-1 declares this set, it does not change
// it. A reason that amounts to "we did not get to it" is a legitimate reason; a
// reason that is silence is not.
//
// ⚠ THE ENUMERATION IS EXPLICIT ON PURPOSE, and that is the expensive-looking
// part of this list. A rule like "anything matching *.test.mjs is fine" would be
// three lines instead of 141 — and a NEW unwired estate gate would then be born
// green, which is the precise failure this axis exists to stop. Every gate is
// named; a gate that is not named is RED until somebody decides about it. The
// REASONS may be shared constants (they are genuinely the same reason); the
// MEMBERSHIP may not be inferred.
//
// Measured 2026-08-30 at origin/main 89d66655: 232 distinct node gate scripts in
// preflight.mjs's GATES, 90 also run by a blocking workflow, 142 preflight-only
// (141 node + 1 python, the latter out of scope and named in the census).

// The dominant honest reason, stated once rather than repeated 73 times. Note it
// asserts only what was MEASURED — that no blocking workflow names the gate —
// and then names the non-gating routes that do exist, without claiming which one
// carries any particular gate. That distinction matters: "it runs somewhere" is
// how an unenforced gate reads as enforced, and it is the F3 finding itself.
const VIA_PREFLIGHT =
  "No blocking workflow step names this gate. Its CI routes are non-gating ones: scripts-verify.yml's " +
  "PATH-SCOPED `node scripts/preflight.mjs` invocation, and — for SO #35 derived artifacts — " +
  "derived-artifacts-regen.yml's post-merge single-writer run, which is NOT_A_GATE by classification. " +
  "Both are real and neither is a merge gate for this script by name: the first disappears silently if " +
  "that workflow's `paths:` filter stops matching, and the second only ever runs after the merge it " +
  "would have needed to block (doctrine-execution audit 2026-08-23, F3).";

// Paired self-tests and mutation controls (`*.test.mjs`, `*.selftest.mjs`,
// `*.exhaustive.mjs`). These differ from the estate gates in one way that
// matters: they cannot go red from a content PR at all, only from a change to
// the gate they are paired with — so the path-scoped preflight route lands on
// exactly the PRs that can break them. `check-gate-selftest-pairing.mjs` already
// asserts the pairing exists, which is the property CI would otherwise lose.
const SELF_TEST =
  "Paired self-test / mutation control, not an estate gate: it exercises a checker's own logic against " +
  "in-memory fixtures and can only be reddened by a change to that checker, which is precisely the PR " +
  "shape scripts-verify.yml's path filter catches. Pairing itself is asserted by " +
  "check-gate-selftest-pairing.mjs. Preflight-only is a deliberate CI-minutes trade, not an oversight.";

const PREFLIGHT_ONLY = new Map([
  // ── WAVE0-I57-PREFLIGHT-12TESTS-1 (2026-12-18) ─────────────────────────────
  // COORD-1219-I57-PARITY-6: four further preflight-only test controls of the 12 wired by WAVE0-I57.
  ["compare-obligation-spans.selftest.mjs", SELF_TEST],
  ["gen-estate-map.privacy-stance.test.mjs", SELF_TEST],
  ["check-count-prose.test.mjs", SELF_TEST],
  ["counts-hub-phrase.test.mjs", SELF_TEST],
  ["gen-infra-registry.test.mjs", SELF_TEST],
  ["check-slow-gates.test.mjs", SELF_TEST],
  // ── FLAGS-ORACLE-GATE-1 (2026-12-18) ───────────────────────────────────────
  ["check-flags-oracle.mjs",
    "FLAGS-ORACLE-1 compliance_flags oracle ratchet gate. TIM-GUARD1-PREFLIGHT-ONLY-1218: " +
    "preflight-only by Tim's grant; blocking-workflow wiring is a later row."],
  ["check-flags-oracle.selftest.mjs", SELF_TEST],
  // ── AGENT-SKILLS-DISCOVERY-INDEX-1 cure (2026-12-17) ───────────────────────
  ["gen-wellknown-skills-index.test.mjs", SELF_TEST],
  // ── MQ-DERIVED-SELFTEST-VERDICT-SEED-1 (2026-12-05) ────────────────────────
  ["derived-selftest-seed.test.mjs", SELF_TEST],
  // ── ORA-INDEX-CONTACTPOINT-GEN-1 (2026-12-04) ──────────────────────────────
  ["regen-catalog-contactpoint.test.mjs", SELF_TEST],
  // ── WEBMCP-SPEC-ALIGN-1 (2026-11-19) ───────────────────────────────────────
  ["check-webmcp-spec.mjs",
    "WebMCP registration conformance gate (13 Nov 2026 draft shape) plus its RED/GREEN " +
    "self-test. Preflight-only because scripts-verify.yml's path-scoped full preflight already " +
    "runs this gate on every PR that can change its inputs (scripts/** for the gate and its " +
    "generator, and the tracked *.html pages it scans), so a separate workflow step would " +
    "only duplicate that call. The gate is BLOCKING in preflight, not advisory."],
  // ── PAGE-BUILDARTIFACT-HASH-REFUSAL-1 (2026-11-21) ─────────────────────────
  ["check-page-hash-refusal.mjs",
    "Stage 1 advisory node-page hash-refusal probe (both GATES entries share this basename: the " +
    "estate/changed probe and the in-file --self-test mutation controls). Advisory by construction: " +
    "throws and hashed-unhashable drives are findings reported with exit 0; the only hard red is the " +
    "baseline ratchet in scripts/page-hash-refusal-baseline.json, which a content PR can only trip by " +
    "regressing a pinned page. Making the findings themselves blocking is a later row's flip per the " +
    "row text, and that flip lands together with the CI routing. scripts-verify.yml's path-scoped full " +
    "preflight runs both entries on every PR touching scripts/** or chaingraph/**, and the probe itself " +
    "meets every page-diff PR through preflight's page path class, so a separate workflow step would " +
    "only duplicate the run."],
  // ── SITE-CHROME-GAPS-1 (2026-11-19) ────────────────────────────────────────
  ["check-site-chrome.mjs",
    "Published-page nav/footer gate, wired into preflight.mjs only by this row's fence " +
    "(chrome pages, generator scope, the gate and preflight wiring; no CI workflow is in scope). " +
    "It reads tracked repo files and the shared published-dirs.json manifest only. " +
    "scripts-verify.yml's path-scoped full preflight runs it on every PR touching scripts/**, " +
    "which includes the gate, its exemption map and baseline, so a change that can red this " +
    "gate by editing the checker is independently caught in CI; html-verify.yml's full " +
    "preflight covers the tools/, guides/, chaingraph/ and root pages the gate scans. " +
    "Preflight-only here is a row-scope decision, not an unreachability claim."],
  ["check-site-chrome.selftest.mjs", SELF_TEST],
  // ── TIEOUT-SPAN-SCHEMA-1 (2026-11-17) ───────────────────────────────────────
  ["check-document-span.selftest.mjs", SELF_TEST],
  // ── STALE-STAMP-WRITERS-1 (2026-11-14) ──────────────────────────────────────
  ["stamp-writers.mjs",
    "Repo-only stamp-writer classification check, run as `stamp-writers.mjs --check` in preflight. " +
    "scripts-verify.yml runs the full preflight on every PR that touches scripts/, so a separate " +
    "workflow step would only duplicate that call."],
  ["stamp-writers.test.mjs",
    "Self-test for stamp-writers.mjs over in-memory fixtures; it can only be reddened by a change " +
    "to that checker, which scripts-verify.yml's path-scoped full preflight already runs, so a " +
    "separate workflow step would only duplicate it."],
  // ── HEADROOM-LIB-1 (2026-11-14) ─────────────────────────────────────────────
  ["run-headroom.mjs",
    "Advisory-first headroom search: preflight wires --advisory, which prints the base-point report, " +
    "gates H1/H2/H3/H5/H6 and their planted red-and-green controls, and always exits 0, so a blocking " +
    "CI step would re-run a gate that cannot fail yet. Spec section 6 makes it blocking only after one " +
    "clean week, by Tim's call; the flip and the CI routing land together. It reads checked-in " +
    "declarations, fixtures and kernels only (no network, no CI-only input), and the PRs that can change " +
    "its verdict are kernel and scripts/ edits, which scripts-verify.yml's path-scoped full preflight already runs."],
  // ── KERNEL-ERRATA-SCHEMA-1 (2026-11-14) ────────────────────────────────────
  ["check-kernel-errata.mjs",
    "Kernel erratum schema and registry gate: preflight-only because scripts-verify.yml's " +
    "path-scoped full preflight already runs it on every PR that can change its inputs " +
    "(chaingraph/errata/** is in scripts-verify's relevance list in scripts/ci-paths.json, " +
    "and the gate code sits under scripts/**), so a separate workflow step would only " +
    "duplicate that run."],
  ["check-kernel-errata.selftest.mjs", SELF_TEST],
  // ── KERNEL-ERRATA-GATE-1-RESUME-1 (2026-11-15) ─────────────────────────────
  ["check-kernel-errata-k2.mjs",
    "K2 no-silent-fix sweep: advisory on PRs by design (always exits 0; making it blocking " +
    "is a later row's flip), so a blocking CI step would re-run a gate that cannot fail yet. " +
    "Preflight-only like check-kernel-errata.mjs: scripts-verify.yml's path-scoped full " +
    "preflight already runs it on every PR that can change its inputs (scripts/**, " +
    "chaingraph/errata/** and chaingraph/kernels/fixtures/** are all in scripts-verify's " +
    "relevance list in scripts/ci-paths.json), and a kernel-module-only edit meets the gate " +
    "at the hooked push exactly as it meets check-kernel-errata.mjs."],
  ["check-kernel-errata-k2.selftest.mjs", SELF_TEST],
  ["check-kernel-errata-k4.mjs",
    "K4 predicate-width property test: advisory on PRs by design (always exits 0; a too-wide " +
    "predicate is a count, not a red), so a blocking CI step would re-run a gate that cannot " +
    "fail yet. Preflight-only like check-kernel-errata.mjs: scripts-verify.yml's path-scoped " +
    "full preflight already runs it on every PR that can change its inputs (scripts/**, " +
    "chaingraph/errata/** and chaingraph/kernels/fixtures/** are all in scripts-verify's " +
    "relevance list in scripts/ci-paths.json), and a kernel-module-only edit meets the gate " +
    "at the hooked push exactly as it meets check-kernel-errata.mjs."],
  ["check-kernel-errata-k4.selftest.mjs", SELF_TEST],
  // ── Interpolated-markup ratchet (2026-11-07) ───────────────────────────────
  ["check-innerhtml-ratchet.mjs",
    "Advisory-first interpolated-markup ratchet over tools/*.html: preflight wires " +
    "--advisory (counts, exit 0) for its first cycle, so a blocking CI step would " +
    "re-run a gate that cannot fail yet. The flip (drop --advisory in preflight) and " +
    "the CI routing decision land together, with the NEW-site rate the advisory cycle " +
    "measures; until then this entry declares that plan. scripts/-only estate scan of " +
    "tracked files — no network, no CI-only input — and the only PRs that can change " +
    "its verdict shape are tools/*.html edits and scripts/ edits, both of which " +
    "scripts-verify.yml's path-scoped full preflight already runs."],
  ["check-innerhtml-ratchet.selftest.mjs", SELF_TEST],
  // ── ZK-TRUST-STAGES-GATE-1 / PR-2888-SELFTEST-PAIR-1 (2026-11-05) ───────────
  ["check-zk-trust-page.mjs",
    "Advisory-on-PR COVERED freshness gate (derived-artifacts.mjs id 'zk-trust-page': its regen is " +
    "--fix, its gate is this check). CI enforces it HARD through `derived-artifacts.mjs --verify`, not " +
    "as a standalone step: scripts-verify.yml's merge-group-shadow and merge_group runs under " +
    "DERIVED_ROOT (it is a DERIVED_ROOT_GATES member), land-verify.yml, and derived-artifacts-regen.yml " +
    "on main. A direct blocking-workflow wire would only duplicate that call site."],
  ["check-zk-trust-page.selftest.mjs", SELF_TEST],
  // ── SIGSTORE-BUNDLE-V03-EXPORT-7 (2026-10-26) ───────────────────────────────
  ["receipt-bundle-attest-subjects.mjs",
    "Network-free receipt-bundle attest-subjects lister, run pre-push in preflight; its " +
    "deploy-to-dreamhost.yml step is continue-on-error by design (advisory-first attestation), so " +
    "that step can never be the blocking wire."],
  // ── AI-PRICE-REFRESH-1 (2026-10-05) ─────────────────────────────────────────
  ["check-ai-price-freshness.mjs",
    "Art-704 snapshot freshness gate (AI-PRICE-REFRESH-1): reads ONE tracked page " +
    "(chaingraph/art-704-ai-token-spend.html), derives staleness from the snapshot entries' own " +
    "verified_on stamps, and ships advisory-first (preflight wires --summary) beside its RED/GREEN " +
    "self-test. No network, no CI-only input, no estate enumeration; the weekly capture step " +
    "(ai-price-capture.mjs in PostOakLabs/ainumbers-internal) is its refresh route, and promotion " +
    "to strict plus a named CI step is the deliberate follow-up once that step lands a real " +
    "refresh PR. scripts/-only, so scripts-verify.yml's path filter already routes any change to " +
    "the gate or the page through a full preflight."],
  // ── ENGINE-BUNDLE-ESM-LINT-1 (2026-10-15) ───────────────────────────────────
  ["check-engine-parity.bundle.test.mjs", SELF_TEST],
  // ── PREPUSH-HYGIENE-ALWAYS-1 (2026-11-06) ──────────────────────────────────
  ["affected-gates.test.mjs", SELF_TEST],
  // ── CHAIN-PAGES-CANON-ORDER-FIX-1 (2026-10-24) ──────────────────────────────
  ["check-chain-pages-canon-order.selftest.mjs", SELF_TEST],
  // ── WEBMCP-META-LINT-CEILING-1 (2026-10-01) ─────────────────────────────────
  ["check-webmcp-meta-budgets.test.mjs", SELF_TEST],
  ["check-webmcp-meta-neardupes.test.mjs", SELF_TEST],
  // ── KERNEL-IMPORT-SPECIFIER-LINT-1 (2026-10-01) ───────────────────────────
  ["check-kernel-determinism.test.mjs", SELF_TEST],
  // ── BRIDGE-MCP-APPS-ALIGN-1 (2026-09-28) ────────────────────────────────────
  ["check-bridge-jsonrpc.mjs",
    "AIN Bridge MCP Apps ui/ dialect lint: reads ONE tracked file's bytes " +
    "(scripts/ain-bridge-v1.snippet.html) and holds its two method allowlists to the MCP Apps " +
    "specification 2026-01-26 plus the origin-pinning rule. No network, no CI-only input, no " +
    "enumeration — the only PR that can redden it is one that edits the master snippet or this " +
    "gate, and both live under scripts/, which is exactly scripts-verify.yml's path filter, so its " +
    "CI route is that workflow's full `node scripts/preflight.mjs` run. A named workflow step would " +
    "re-read the same single file. It moves to a named step if BRIDGE-SNIPPET-ROLL-1 widens its " +
    "scope to the ~600 published pages, where a content PR could redden it too."],
  ["check-bridge-jsonrpc.test.mjs", SELF_TEST],
  ["ain-bridge-jsonrpc.test.mjs",
    "Unit suite for the master snippet's MCP-APPS-JSONRPC region (BRIDGE-MCP-APPS-ALIGN-1): it cuts " +
    "the region out of scripts/ain-bridge-v1.snippet.html and evaluates it, so like a paired " +
    "self-test it can only be reddened by a change to that snippet or to itself — both under " +
    "scripts/, both caught by scripts-verify.yml's path-scoped full preflight. No network, no " +
    "CI-only input, no estate enumeration."],
  // ── SOURCE-CURRENCY-FEED-1 (2026-09-28) ─────────────────────────────────────
  ["check-source-currency.mjs",
    "Offline source-currency gate (SOURCE-CURRENCY-FEED-1): reads the committed eCFR map " +
    "scripts/source-currency.json and flags a kernel whose pin predates its section's last " +
    "amendment. Reads only tracked repo files (no network — the fetch half is the workspace-root " +
    "instrument AINumbers/scripts/source-currency-refresh.mjs, outside this repo) and enumerates " +
    "via readdirSync, so its CI route is scripts-verify.yml's full preflight; a named workflow " +
    "step would re-run byte-for-byte the same scan. Advisory on pull_request by the gate's OWN " +
    "exit semantics (GITHUB_EVENT_NAME), blocking on main only when SOURCE_CURRENCY_ENFORCE=1 — " +
    "when that flip lands (post-triage of the initial FLAGGED set, 6 rows measured 2026-09-28) " +
    "the gate moves out of this list into a named main-workflow step."],
  ["check-source-currency.test.mjs",
    "Paired RED/GREEN fixture proof of check-source-currency.mjs (GATE-SELFTEST-META-1 / SO #34c) " +
    "— same preflight-only route and post-triage CI plan as its gate above."],
  // ── CHAIN-PROMPT-INFRA-1 (2026-09-27) ───────────────────────────────────────
  ["check-chain-prompts.mjs",
    "Chain example prompt gate (CHAIN-PROMPT-INFRA-1, CONTRACT §A3.1): validates every " +
    "chaingraph/chain-prompts/<chain>.json against the assembler's chain set (meta order.chains intersected with chain shards) and the step manifests, holds the " +
    "rendered prompt to 110 words and the copy-hallmark battery, and asserts completeness against " +
    "scripts/chain-prompts-baseline.json. Hard in preflight, both contexts. It reads only tracked repo " +
    "files plus `git show origin/main` for the shrink-only leg (no network, no CI-only input), so its CI " +
    "route is scripts-verify.yml's full preflight — a named workflow step would re-run the same scan " +
    "byte-for-byte. Self-test: --self-test, its paired RED/GREEN battery (SO #34c)."],
  ["gen-chain-ask-agent.mjs",
    "Chain ask-agent region freshness (CHAIN-PROMPT-INFRA-1): re-renders each chain page's region from " +
    "its prompt file in memory and compares. Hard in preflight; its CI route is scripts-verify.yml's " +
    "full preflight (the workflow runs `node scripts/preflight.mjs`), so a named workflow step would only " +
    "duplicate the same suite. It is also the COVERED gate of derived-artifacts.mjs id 'chain-ask-agent' " +
    "(advisory on a PR, blocking on main via the generic downgrade; main-side freshness is owned by " +
    "derived-artifacts-regen.yml). The write half is the regen command, never a PR step. Reads only " +
    "tracked repo files, no CI-only input. Self-test: --selftest."],
  // ── HUBSCENE-BUILD-1 (2026-10-07) ───────────────────────────────────────────
  ["gen-hub-scenes.mjs",
    "Hub scene region freshness (HUBSCENE-BUILD-1): re-renders each hub guide page's <!-- HUB-SCENE --> " +
    "region (plus the first-insert SCENE-KIT inline copies, byte-identical to sync-scene-kit's own " +
    "builders) from the assembled catalog in memory and compares. Hard in preflight; its CI route is " +
    "scripts-verify.yml's full preflight (the workflow runs `node scripts/preflight.mjs`), so a named " +
    "workflow step would only duplicate the same suite. It is also the COVERED gate of " +
    "derived-artifacts.mjs id 'hub-scenes' (advisory on a PR, blocking on main via the generic " +
    "downgrade; main-side freshness is owned by derived-artifacts-regen.yml). The write half is the " +
    "regen command, never a PR step (SO #35). Reads only tracked repo files + chaingraph.json " +
    "(loaded lazily inside the render path), no CI-only input. Self-test: --selftest."],
  // ── FOOTER-INFRA-COLUMN-1 (2026-09-27) ──────────────────────────────────────
  ["gen-node-footers.mjs",
    "Node-page footer freshness (FOOTER-INFRA-COLUMN-1, footer plan v2 D1(b)): re-renders the " +
    "footer region of every top-level chaingraph/*.html page from chaingraph/_page-chrome.mjs " +
    "buildFooter() in memory and compares. Hard in preflight; its CI route is scripts-verify.yml's " +
    "full preflight (the workflow runs `node scripts/preflight.mjs`), so a named workflow step " +
    "would only duplicate the same suite. It is also the COVERED gate of derived-artifacts.mjs id " +
    "'node-page-footers' (advisory on a PR, blocking on main via the generic downgrade; main-side " +
    "freshness is owned by derived-artifacts-regen.yml). The write half is the regen command, " +
    "never a PR step. Reads only tracked repo files, no CI-only input. Self-test: --selftest."],
  // ── PROOFLINKS-GEN-1 (PR #3208 cure, 2026-11-23) ───────────────────────────
  ["gen-proof-links.mjs",
    "Node-page proof-links region freshness (PROOFLINKS-GEN-1): re-renders each node page's " +
    "<!--PROOF-LINKS--> <details> block (kernel-digest + fv-explainer/verify artifact inventory) " +
    "from the committed tree in memory and compares; --check exits 1 on drift or a dead relative " +
    "href. Hard in preflight; its CI route is scripts-verify.yml's full preflight (the workflow " +
    "runs `node scripts/preflight.mjs`), so a named workflow step would only duplicate the same " +
    "suite. It is also the COVERED gate of derived-artifacts.mjs id 'node-page-proof-links' " +
    "(advisory on a PR, blocking on main via the generic downgrade; main-side freshness is owned " +
    "by derived-artifacts-regen.yml). The write half is the regen command, never a PR step. Reads " +
    "only tracked repo files, no CI-only input. Self-test: --selftest."],
  // ── HUB-AUTOSWEEP-GEN-1 (2026-11-29) ────────────────────────────────────────
  ["gen-guides-hub-nodes.mjs",
    "Guides-hub swept-member region freshness (HUB-AUTOSWEEP-GEN-1): re-renders each " +
    "guides/*-hub.html's <!--GEN:HUB-NODES--> block (one .tool-card per live node the " +
    "_hub-categories.mjs resolver maps to the hub's slug) from the committed tree in memory and " +
    "compares; --check exits 1 on drift or a dead emitted href. Hard in preflight; its CI route is " +
    "scripts-verify.yml's full preflight (the workflow runs `node scripts/preflight.mjs`), so a " +
    "named workflow step would only duplicate the same suite. It is also the COVERED gate of " +
    "derived-artifacts.mjs id 'guides-hub-nodes' (advisory on a PR, blocking on main via the " +
    "generic downgrade; main-side freshness is owned by derived-artifacts-regen.yml). The write " +
    "half is the regen command, never a PR step. Reads only tracked repo files, no CI-only input. " +
    "Self-test: scripts/gen-guides-hub-nodes.selftest.mjs."],
  ["gen-guides-hub-nodes.selftest.mjs",
    "Paired self-test / mutation control, not an estate gate: it exercises the hub-node-sweep " +
    "writer's own logic against a scratch fixture repo plus one real-tree GREEN control and can " +
    "only be reddened by a change to that writer, which is precisely the PR shape scripts-verify" +
    ".yml's path filter catches. Pairing itself is asserted by check-gate-selftest-pairing.mjs. " +
    "Preflight-only is a deliberate CI-minutes trade, not an oversight."],
  // ── ZK-PAGES-SVG-PILOT-1 (2026-09-27) ───────────────────────────────────────
  ["sync-scene-kit.mjs",
    "SCENE-KIT inline-copy sync + WCAG 2.2.2 motion-timing scan (ZK-PAGES-SVG-PILOT-1). Hard in " +
    "preflight, both modes. It reads only tracked HTML plus scripts/lib/scene-kit.mjs (no network, " +
    "no CI-only input) and enumerates via `git ls-files`, so its CI route is scripts-verify.yml's " +
    "full preflight — a named workflow step would re-run byte-for-byte the same scan. The page list " +
    "is derived from the markers, never a registry, so nothing here goes stale when a page adopts " +
    "the kit. The --selftest entry is its paired RED/GREEN mutation control (SO #34c)."],
  // ── EXPLAINER-KIT-1 (2026-09-28) ────────────────────────────────────────────
  ["sync-explainer-kit.mjs",
    "EXPLAINER-KIT inline-copy sync plus the one-animation-system composition rule " +
    "(EXPLAINER-KIT-1). Hard in preflight, both modes. Same shape as sync-scene-kit.mjs above: it " +
    "reads only tracked HTML plus scripts/lib/explainer-kit.mjs and scripts/lib/scene-kit.mjs (no " +
    "network, no CI-only input) and enumerates via `git ls-files`, so its CI route is " +
    "scripts-verify.yml's full preflight and a named workflow step would re-run byte-for-byte the " +
    "same scan. The page list is derived from the markers, never a registry, so nothing goes stale " +
    "when a page adopts the kit. The --selftest entry is its paired RED/GREEN mutation control " +
    "(SO #34c). Motion timing is NOT restated here: an explainer carries its scenes as " +
    "<svg class=\"sk-scene\">, so sync-scene-kit.mjs --check already holds it to WCAG 2.2.2."],
  // ── KERNEL-INPUT-USAGE-CHECK-1 (2026-09-26) ─────────────────────────────────
  ["check-kernel-input-usage.mjs",
    "Declared-input-usage ratchet (KERNEL-INPUT-USAGE-CHECK-1): regex scan of the top-level " +
    "art-*.kernel.mjs set + manifests + registers against scripts/kernel-input-usage-baseline.json. " +
    "Hard in preflight (advisory on pull_request, blocking on main/merge_group — the context split " +
    "lives in the checker via GITHUB_EVENT_NAME). Its CI route is scripts-verify.yml's full " +
    "preflight: it reads only tracked repo files (no network, no CI-only input), so a named " +
    "workflow step would only re-run the same scan preflight already runs in CI. Baseline is " +
    "single-writer on main (--init ran exactly once; --prune removes healed entries)."],
  ["check-kernel-input-usage.selftest.mjs", SELF_TEST],
  // ── SITEMAP-DEPLOY-SPLIT-1 (2026-09-23) ─────────────────────────────────────
  ["verify_repo_sitemap_context.test.mjs",
    "Three-state wiring control for the verify_repo sitemap leg's PR-advisory / merge_group-" +
    "DERIVED_ROOT / main-hard split (modeled on check-compute-proof-coverage.test.mjs, which is " +
    "wired into land-verify.yml directly because ITS gate is merge_group-blocking there). This " +
    "control's subject runs in CI inside scripts-verify.yml's full preflight and inside " +
    "land-verify's own verify contexts; the control itself drives the REAL script against a " +
    "scratch skeleton repo in three env configurations — a workflow step would only re-run the " +
    "same assertions preflight already runs in CI. The paired gate is COVERED id " +
    "'sitemap-deploy-coverage' in derived-artifacts.mjs."],
  // ── FEED-TWINS-1 (2026-09-22) ───────────────────────────────────────────────
  ["gen-rss.mjs",
    "RSS change feed --check + its paired --self-test (FEED-TWINS-1): renders rss.xml from " +
    "PUBLIC LOCAL SIGNALS ONLY (the merged tool manifest's last_updated date + release-shaped " +
    "`v<digit>*` git tags; never scraped from HTML, never from the node graph) and byte-compares. " +
    "Hard in preflight; its CI route is scripts-verify.yml full preflight (the workflow runs " +
    "`node scripts/preflight.mjs`), so a named workflow step would only duplicate the same suite. " +
    "It is the COVERED gate of derived-artifacts.mjs id 'rss' (advisory-on-PR / blocking-on-main " +
    "via the generic downgrade), and the single writer is derived-artifacts-regen.yml, which " +
    "recommits rss.xml in the SAME bot commit as the rest of the shared derived set and proves it " +
    "fresh via `derived-artifacts.mjs --verify` BEFORE committing. The --check --write halves: " +
    "write is a builder/main-side-regen command, never a workflow step by name. Reads only " +
    "tracked repo files plus local git tags (spawned through gitEnv()) — no network, no CI-only " +
    "input. The --self-test leg is the SELF_TEST shape: in-memory fixtures, reddened only by a " +
    "change to the generator itself. rss.xml escapes copy-hallmarks and the egress scans " +
    "(HTML-only) — this gate is the only net over that surface."],
  // ── CHANGELOG-1 (2026-09-21, CONTRACT Amendment A12) ────────────────────────
  ["gen-changelog.mjs",
    "Public changelog freshness --check + its paired --self-test (CHANGELOG-1): re-renders " +
    "CHANGELOG.md from LOCAL git history (first-parent merges + reachable tags) plus the " +
    "committed classification scripts/changelog-seed.json, byte-compares, and runs the " +
    "internal-language leak gate. Hard in preflight; its CI route is scripts-verify.yml full " +
    "preflight (the workflow runs `node scripts/preflight.mjs`), so a named workflow step would " +
    "only duplicate the same suite. It is ALSO the COVERED gate of derived-artifacts.mjs id " +
    "'changelog' (advisory-on-PR / blocking-on-main via the generic downgrade), and the single " +
    "writer is derived-artifacts-regen.yml, which regenerates it post-merge exactly like the " +
    "sitemap and catalogs — a raw invocation anywhere PR-reachable would duplicate that writer. " +
    "Deliberately fail-closed forward: a merge commit missing from the seed reds main-side until " +
    "that PR's one-line seed classification lands (the designed Amendment A12 prompt; direct " +
    "pushes, the common landing shape, never trigger it). Reads only tracked repo inputs (local " +
    "git, committed seed) — no CI-only input, no network. The --write half is a builder command, " +
    "never a workflow. In-memory mutation self-test: gen-changelog.selftest.mjs (its own GATES " +
    "entry)."],
  ["gen-changelog.selftest.mjs", SELF_TEST],
  // ── REGEN-QUARANTINE-PRUNE-1 (2026-11-23) ──────────────────────────────────
  ["prune-recompute-quarantine.mjs",
    "§18 quarantine prune (REGEN-QUARANTINE-PRUNE-1): the main-side derived regen deletes " +
    "recompute-equality quarantine entries whose receipts reproduce on the regenerated tree, in the " +
    "same bot commit as the re-splice. Hard in preflight; its CI route is scripts-verify.yml full " +
    "preflight (the workflow runs `node scripts/preflight.mjs`), so a named workflow step would only " +
    "duplicate the same suite. It is ALSO the COVERED gate of derived-artifacts.mjs id " +
    "'recompute-quarantine-prune' (advisory-on-PR / blocking-on-main via the generic downgrade — a " +
    "PR cannot satisfy it: the committed tree still carries the stale entry by SO #35's single-writer " +
    "law, and the prune that removes it is main's writer), and the single writer is " +
    "derived-artifacts-regen.yml, which prunes post-merge exactly like the sitemap. The prune half is " +
    "a regen command, never a workflow step by name. Its --check mode is read-only and fail-closed; " +
    "the write path (delete-only, never adds, never edits a cause) is pinned by " +
    "prune-recompute-quarantine.test.mjs."],
  ["prune-recompute-quarantine.test.mjs", SELF_TEST],
  // ── TRUST-SIGNALS-WELLKNOWN-1 (2026-09-28) ──────────────────────────────────
  ["gen-trust-signals.mjs",
    "Trust-signals digest freshness --check (TRUST-SIGNALS-WELLKNOWN-1): re-derives " +
    ".well-known/trust-signals.json from the public gates' own machine-readable surfaces (the " +
    "§18 coverage/freshness classifiers, the kernel-determinism gate's exit, the published " +
    "Sigsum lineage record, the Rekor record fixture, the citation-drift baseline, the " +
    "conformance manifest) and byte-compares. Hard in preflight; its CI route is " +
    "scripts-verify.yml full preflight (the workflow runs `node scripts/preflight.mjs`), so a " +
    "named workflow step would only duplicate the same suite. It is the COVERED gate of " +
    "derived-artifacts.mjs id 'trust-signals' (advisory-on-PR / blocking-on-main via the " +
    "generic downgrade), and the single writer is derived-artifacts-regen.yml, which " +
    "regenerates it post-merge exactly like the sitemap — a raw invocation anywhere " +
    "PR-reachable would duplicate that writer. Reads only tracked repo files plus local git " +
    "(through gitEnv()) — no network, no CI-only input. The write half is a builder/main-side " +
    "regen command, never a workflow step by name."],
  ["check-trust-signals.mjs",
    "Trust-signals digest schema + commit-anchor gate (TRUST-SIGNALS-WELLKNOWN-1): validates the " +
    "published .well-known/trust-signals.json against its schema (hard in every context) and " +
    "asserts the digest's commit anchor equals the current fact-commit on main (advisory on a " +
    "PR — the digest is single-writer on main, SO #35, so a PR cannot refresh it; the split " +
    "lives inside the checker, matching the house derived-artifact shape). Hard in preflight; " +
    "its CI route is scripts-verify.yml full preflight — it reads only tracked repo files plus " +
    "local git, so a named workflow step would re-run byte-for-byte the same check. Its paired " +
    "mutation control is check-trust-signals.test.mjs (its own GATES entry)."],
  ["check-trust-signals.test.mjs", SELF_TEST],
  // ── VERIFYBINDING-DIGEST-DEFAULT-1 (2026-11-12) ─────────────────────────────
  ["gen-kernel-digests.mjs",
    "Published kernel-digest list freshness --check (VERIFYBINDING-DIGEST-DEFAULT-1): re-derives " +
    "chaingraph/kernel-digests.json from the node shards' sha256-source compute_images entries " +
    "and byte-compares. Hard in preflight; its CI route is scripts-verify.yml full preflight (the " +
    "workflow runs `node scripts/preflight.mjs`), so a named workflow step would only duplicate " +
    "the same suite. It is the COVERED gate of derived-artifacts.mjs id 'kernel-digests' " +
    "(prAbsentOk advisory-on-PR, blocking-on-main via the generic downgrade), and the single " +
    "writer is derived-artifacts-regen.yml, which regenerates it post-merge exactly like the " +
    "trust-signals digest — a raw invocation anywhere PR-reachable would duplicate that writer. " +
    "Reads only tracked repo files — no network, no CI-only input. The write half is a " +
    "builder/main-side regen command, never a workflow step by name."],
  ["gen-tieout-digests.mjs",
    "Tie-out kernel-digest snapshot freshness --check (WAVE0-I60-GEN-TIEOUT-1): re-derives the " +
    "KERNEL_DIGEST_LIST_STAMP and KERNEL_DIGEST_HEXES regions of " +
    "chaingraph/kernel-digests-snapshot.mjs and tools/848-tieout-workbench.html from " +
    "registry/kernel and byte-compares. Hard in preflight; its CI route is scripts-verify.yml " +
    "full preflight (the workflow runs `node scripts/preflight.mjs`), so a named workflow step " +
    "would only duplicate the same suite. It is the COVERED gate of derived-artifacts.mjs id " +
    "'tieout-digests' (advisory on a PR, blocking on main), and the single writer is " +
    "derived-artifacts-regen.yml, which regenerates it post-merge. Reads only tracked repo " +
    "files plus local git. The write half is a builder/main-side regen command, never a " +
    "workflow step by name."],
  ["gen-replay-house-line.mjs",
    "Replay house line freshness --check (REPLAY-HOUSE-SIGN-1): replays the fixture corpus and " +
    "byte-compares data/replay-house-line.json. Hard in preflight; its CI route is " +
    "scripts-verify.yml full preflight, so a named workflow step would only duplicate the same " +
    "suite. It is the COVERED gate of derived-artifacts.mjs id 'replay-house-line' (prAbsentOk " +
    "advisory-on-PR, blocking-on-main), and the single writer is derived-artifacts-regen.yml. " +
    "Reads only tracked repo files, no network. The write half is a main-side regen command."],
  ["replay-house-line.selftest.mjs", SELF_TEST],
  ["collect-replay-witnesses.selftest.mjs", SELF_TEST],
  ["collect-replay-witnesses.mjs",
    "Witness roll freshness --check (REPLAY-COLLECT-1): the COVERED gate of derived-artifacts.mjs id " +
    "'replay-witness-roll' (prAbsentOk advisory-on-PR, blocking-on-main). Hermetic without GH_TOKEN: it holds " +
    "the witnesses already in data/replay-witness-roll.json and rebuilds the module table from the tracked " +
    "corpus. Its live --collect mode runs in replay-witness-collect.yml. The single writer is " +
    "derived-artifacts-regen.yml; the write half is a main-side regen command."],
  ["gen-replay-roll-surface.mjs",
    "Witness-roll section freshness --check (REPLAY-ROLL-SURFACE-1): the COVERED gate of " +
    "derived-artifacts.mjs id 'replay-roll-surface' (advisory-on-PR, blocking-on-main via the generic " +
    "downgrade). It re-renders the generated section of " +
    "chaingraph/determinism-attestation-explainer.html from data/replay-witness-roll.json and " +
    "byte-compares the region; the write half is a main-side regen command of derived-artifacts-regen.yml, " +
    "never a workflow step. Reads only tracked repo files, no network. Its CI route is scripts-verify.yml " +
    "full preflight, so a named workflow step would only duplicate the same suite."],
  ["gen-replay-roll-surface.selftest.mjs", SELF_TEST],
  ["derived-context-detached.test.mjs", SELF_TEST],
  // ── EVREG-1 (2026-09-22) ────────────────────────────────────────────────────
  ["check-evidence-register.mjs",
    "Claim-level evidence register gate (EVREG-1): verifies the generated register " +
    "(evidence/claims.json) against its hand-authored source (evidence/claims.src.json) and the " +
    "committed source surfaces — field completeness, as_of <= today, review_by sanity, snapshot " +
    "sha256, page-vs-snapshot drift, and the reviews-only-forward overdue ratchet " +
    "(scripts/evidence-register-baseline.json via ratchet-baseline.mjs). It is the COVERED gate of " +
    "derived-artifacts.mjs id 'evidence-register' (advisory-on-PR / blocking-on-main via the " +
    "generic downgrade). Hard in preflight; its CI route is scripts-verify.yml full preflight (the " +
    "workflow runs `node scripts/preflight.mjs`), so a named workflow step would only duplicate the " +
    "same suite, and a RAW invocation in land-verify is exactly what the s18-freshness-calibration " +
    "precedent warns against. Deliberately NOT healable by derived-artifacts-regen.yml: the " +
    "generator's default write is additive (snapshots are point-in-time evidence, never rewritten " +
    "without the builder-only --revalidate), so a claim page that drifts stays red on main until a " +
    "human re-reviews — that red is the register working. Reads only tracked repo files — no " +
    "CI-only input."],
  ["check-evidence-register.test.mjs", SELF_TEST],
  // ── ART220-TABLE-SINGLE-WRITER-1 (2026-09-20) ───────────────────────────────
  ["check-art220-table-parity.mjs",
    "art-220 page/kernel TABLES single-writer parity + its paired mutation controls " +
    "(ART220-TABLE-SINGLE-WRITER-1): re-derives the node page's generated TABLES block from the " +
    "kernel's THRESHOLD_TABLES export and byte-compares, so the page can never hand-maintain a " +
    "second copy of the Reg Z constants. Hard in preflight; its CI route is scripts-verify.yml " +
    "full preflight (the workflow runs `node scripts/preflight.mjs`), so a named workflow step " +
    "would only duplicate the same suite. NOT a derived artifact: both sides are hand-authored " +
    "source (chaingraph/kernels/*.kernel.mjs and chaingraph/art-220-*.html), never written " +
    "main-side by derived-artifacts-regen.yml, so there is no writer to race and no landing " +
    "window in which a PR-reachable raw invocation would red every open PR. Reads only tracked " +
    "repo files — no CI-only input. The paired .test.mjs leg is the SELF_TEST shape: it drives " +
    "the checker's own logic against in-memory fixtures and can only be reddened by a change to " +
    "that checker, which is exactly the PR shape scripts-verify.yml's path filter catches."],
  ["check-art220-table-parity.test.mjs", SELF_TEST],
  // REGZ-TABLE-SINGLE-WRITER-3: the art-218/art-234 page/kernel table-parity gates and their
  // SO #40b mutation controls run in preflight, whose CI route is scripts-verify.yml's preflight
  // invocation. The checkers read only tracked repo files (kernel export + page region), so no
  // CI-only input exists and a named workflow step would duplicate the same suite.
  ["check-art218-table-parity.mjs", VIA_PREFLIGHT],
  ["check-art218-table-parity.test.mjs", SELF_TEST],
  ["check-art234-table-parity.mjs", VIA_PREFLIGHT],
  ["check-art234-table-parity.test.mjs", SELF_TEST],
  // ── SEALED-KERNEL-RECEIPT-PUSH-GATE-1 (2026-10-19) ─────────────────────────────
  ["check-sealed-kernel-receipt.mjs",
    "SO #36 sealed-kernel receipt push gate (SEALED-KERNEL-RECEIPT-PUSH-GATE-1): for every kernel " +
    "changed between merge-base(origin/main, HEAD) and HEAD whose old bytes the base shard's receipt " +
    "sealed, requires a head receipt binding the new sourceDigest that also passes verifySeal. Its " +
    "job is the pre-push hook (the push itself is what SO #36 forbids); its CI route is " +
    "scripts-verify.yml full preflight, whose checkout is fetch-depth 0 with a base-ref tripwire, so " +
    "origin/main resolves there and a named workflow step would only duplicate the same suite. Reads " +
    "only git objects of tracked files (no working tree, no CI-only input); fails CLOSED when no base " +
    "resolves. NOT a derived artifact and not a ratchet: no baseline file, nothing main-side writes."],
  ["check-sealed-kernel-receipt.test.mjs", SELF_TEST],
  // ── RISC0-310-R5-BATCH-ROUTE-1 (2026-11-28) ─────────────────────────────────────
  ["check-reseal-batch.mjs",
    "§18 re-seal batch acceptance gate (RISC0-310-R5-BATCH-ROUTE-1): for every node shard whose " +
    "compute_proof differs from merge-base(origin/main, HEAD) with its kernel unchanged, applies S1-S5 " +
    "(same-bytes) / C1-C5 (catch-up) to the HEAD shard. Its CI route is scripts-verify.yml full " +
    "preflight on pull_request and merge_group (chaingraph/graph/nodes/** is in its ci-paths relevance " +
    "list; fetch-depth 0 with a base-ref tripwire, so origin/main resolves), and a named workflow step " +
    "would only duplicate the same suite. Reads shards, kernels and fixtures (no derived file, no " +
    "CI-only input); fails CLOSED when no base resolves. Not a ratchet: no baseline file."],
  ["check-reseal-batch.test.mjs", SELF_TEST],
  // PR-AUTOFIX-DERIVABLES-1 removed the PREFLIGHT_ONLY entry for
  // gen-manifest-examples.mjs: scripts-verify.yml now runs the --check gate as a
  // NAMED, HARD-on-pull_request step (divergence from preflight's advisory
  // classification DECLARED in DECLARED_DIVERGENCES below), so the old reason —
  // "its CI route is the full preflight suite; a named workflow step would only
  // duplicate the same suite" — no longer holds. The --write/--update-baseline
  // halves run in pr-autofix.yml (NOT_A_GATE above).
  // ── MANIFEST-APPLY-1 (2026-09-22) ───────────────────────────────────────────
  ["apply-manifests.mjs",
    "Manifest desired-state drift --check + its paired --self-test (MANIFEST-APPLY-GATE-1): " +
    "RED on hand-drift over manifests/*.manifest.json beyond the down-only baseline " +
    "scripts/manifest-apply-baseline.json — drift classes are non-canonical bytes (the whole-file-rewrite " +
    "class apply refuses) and overlay-rule drift against scripts/manifests.desired.json (SPEC-MANIFEST-APPLY.md). " +
    "Hard in preflight; its CI route is scripts-verify.yml full preflight (the workflow runs " +
    "`node scripts/preflight.mjs`), so a named workflow step would only duplicate the same suite. " +
    "NOT a derived artifact: it reads the node graph in NO way (manifests/ + overlay only), so it is " +
    "outside the derived-fanout classification, and manifests are hand-and-generator-authored source, " +
    "never written main-side by derived-artifacts-regen.yml — no writer to race. Reads only tracked " +
    "repo files — no CI-only input. The --apply and --update-baseline halves are builder commands, " +
    "never workflow steps (the baseline ratchet only goes down; additions are refused)."],
  // ── S18-FRESHNESS-DURABLE-FIX-1 (2026-09-17) ────────────────────────────────
  ["gen-s18-freshness-calibration.mjs",
    "§18 freshness calibration artifact --check (S18-FRESHNESS-DURABLE-FIX-1): recomputes " +
    "the descriptive {total, fresh, stale} counts check-s18-digest-freshness.test.mjs asserts " +
    "against (via the production gate's own computeStaleness()) and byte-compares " +
    "scripts/s18-freshness-calibration.json. Hard in preflight; its CI route is " +
    "scripts-verify.yml full preflight (the workflow runs `node scripts/preflight.mjs`), so a " +
    "named workflow step would only duplicate the same suite. It is the COVERED gate of " +
    "derived-artifacts.mjs id 's18-freshness-calibration' (advisory-on-PR / blocking-on-main " +
    "via the generic downgrade), and the single writer is derived-artifacts-regen.yml, which " +
    "recommits it in the SAME bot commit as chaingraph.json and proves it fresh via " +
    "`derived-artifacts.mjs --verify` BEFORE committing — a raw invocation in a PR-reachable " +
    "workflow (land-verify) would hard-red every open PR across a receipt splice, the exact " +
    "per-landing red cycle this row ends. ⚠ Deliberately NOT raw in land-verify for that " +
    "reason; the hard equality control in every context is the self-test leg, which reads the " +
    "committed pair (monolith + artifact) that is self-consistent at every commit. The --write " +
    "half is a builder command, never a workflow. Reads only tracked repo files — no CI-only " +
    "input."],
  // ── MCP-ACTIVITY-PANEL-1 (2026-09-17) ───────────────────────────────────────
  ["mcp-activity-embed.mjs",
    "Homepage MCP-ACTIVITY sentinel --check (MCP-ACTIVITY-PANEL-1): re-renders the " +
    "sentinel block in index.html from data/mcp-activity.json and byte-compares. Hard in " +
    "preflight; its CI route is scripts-verify.yml full preflight (the workflow runs " +
    "`node scripts/preflight.mjs`), so a named workflow step would only duplicate the same " +
    "suite. Not a derived artifact yet: nothing writes either file main-side until the " +
    "sync pipeline lands (its own PR, declared in derived-artifacts.mjs per SO #47). " +
    "Reads only tracked repo files — no CI-only input. In-memory self-test: --self-test."],
  // ── PROMPT-LIBRARY-PAGE-2 (2026-09-11) ──────────────────────────────────────
  ["gen-prompts-page.mjs",
    "Prompt library page generator --check (PROMPT-LIBRARY-PAGE-2): re-renders " +
    "prompts.html from mcp/showcase-prompts.json + the mcp.html #workflows table + " +
    "chaingraph.json and byte-compares. Hard in preflight; its CI route is " +
    "scripts-verify.yml full preflight (the workflow runs `node scripts/preflight.mjs`), " +
    "so a named workflow step would only duplicate the same suite. It is also the COVERED " +
    "gate of derived-artifacts.mjs id 'prompts-page' (advisory-on-PR / blocking-on-main " +
    "via the generic downgrade; main-side freshness is owned by derived-artifacts-regen.yml). " +
    "The --write half is a builder command, never a workflow. Reads only tracked repo " +
    "files — no CI-only input. In-memory mutation self-test: --selftest."],
  // ── AGENT-SKILLS-EXPORT-1 (2026-09-26) ──────────────────────────────────────
  ["gen-agent-skills.mjs",
    "Agent Skills export freshness --check (AGENT-SKILLS-EXPORT-1): regenerates the skills/ " +
    "tree (one SKILL.md per mcp/showcase-prompts.json entry, plus the generator-emitted " +
    "skills/README.md) and byte-compares every file, reporting stale, missing and unowned " +
    "paths. Same shape and same CI route as its sibling gen-prompts-page.mjs above: " +
    "scripts-verify.yml full preflight (the workflow runs `node scripts/preflight.mjs`), so a " +
    "named workflow step would only duplicate the same suite. It is also the COVERED gate of " +
    "derived-artifacts.mjs id 'agent-skills' (advisory-on-PR / blocking-on-main via the " +
    "generic downgrade; main-side freshness is owned by derived-artifacts-regen.yml, and a PR " +
    "is forbidden to commit the tree). The bare write half and the --validate / --selftest " +
    "legs are builder commands, never workflow steps. Reads only tracked repo files — no " +
    "network, no CI-only input."],
  // ── WAVE22-SCAFFOLD-MIRROR-FIX-1 (2026-09-12) ──────────────────────────────
  ["gen-wave22-tools.mjs",
    "Wave-22 page registration freshness (WAVE22-SCAFFOLD-MIRROR-FIX-1): RED unless " +
    "every art-112..122 page carries the estate registration region or is refused LIVE " +
    "by gen-webmcp-registrations.mjs with its reason on record (a page is " +
    "WebMCP-addressable or preflight says it is not). Hard in preflight; its CI route " +
    "is scripts-verify.yml full preflight (the workflow runs `node scripts/preflight.mjs`), " +
    "so a named workflow step would only duplicate the same suite. Reads only tracked " +
    "repo files and probes the estate writer per tool — no CI-only input."],
  // ── INFRA-PAGE-1 (2026-09-08) ───────────────────────────────────────────────
  ["gen-infra-registry.mjs",
    "Infrastructure registry generator --check (INFRA-PAGE-1): re-derives " +
    "data/infra-registry.json from the ain:category metas and byte-compares. Hard in " +
    "preflight; its CI route is scripts-verify.yml full preflight (the workflow runs " +
    "`node scripts/preflight.mjs`), so a named workflow step would only duplicate the same " +
    "suite. The --write half is a builder command, never a workflow. Reads only tracked " +
    "repo files — no CI-only input."],
  ["check-infra-registry.mjs",
    "Infrastructure registry gate (INFRA-PAGE-1): every in-scope page carries an " +
    "ain:category meta inside the enum, every registry entry resolves to a live file. Hard " +
    "in preflight; its CI route is scripts-verify.yml full preflight, so a named workflow " +
    "step would only duplicate the same suite. Paired self-test: " +
    "check-infra-registry.selftest.mjs (GATE-SELFTEST-META-1)."],
  ["gen-infrastructure-page.mjs",
    "Infrastructure page generator --check (INFRA-PAGE-1): re-renders infrastructure.html " +
    "from the registry and byte-compares (card set 1:1, JSON-LD ItemList). Hard in " +
    "preflight; its CI route is scripts-verify.yml full preflight, so a named workflow step " +
    "would only duplicate the same suite. Reads only tracked repo files — no CI-only input."],
  // ── HUB-FOR-HUBS-1 (2026-09-21) ─────────────────────────────────────────────
  ["gen-hub-for-hubs-page.mjs",
    "Guide-cluster catalog generator --check (HUB-FOR-HUBS-1): re-renders " +
    "hub-for-hubs.html from the registry (the guide-category split of " +
    "infrastructure.html) and byte-compares (cluster coverage 1:1, JSON-LD ItemList). " +
    "Hard in preflight; its CI route is scripts-verify.yml full preflight, so a named " +
    "workflow step would only duplicate the same suite. Reads only tracked repo files " +
    "(registry + overrides + start.html chrome) — no CI-only input."],
  // ── HELM-OPENCLAW-PAGE-1 (2026-09-08) ───────────────────────────────────────
  ["check-helm-openclaw-page.mjs",
    "Helm-OpenClaw page gate (HELM-OPENCLAW-PAGE-1): asserts helm-openclaw.html's six " +
    "HELMKIT marker regions are byte-fresh against data/helm-kit/ and the spec's eight " +
    "sections + head metas + JSON-LD TechArticle are present. Hard in preflight; its CI " +
    "route is scripts-verify.yml's full preflight (the workflow literally runs " +
    "`node scripts/preflight.mjs`), so a named workflow step would only duplicate the " +
    "same suite. Reads only tracked repo files — no CI-only input. Paired self-test: " +
    "check-helm-openclaw-page.test.mjs (GATE-SELFTEST-META-1)."],
  ["check-helm-openclaw-page.test.mjs", SELF_TEST],
  ["gen-helm-openclaw-snippets.mjs",
    "Helm-OpenClaw snippet generator --check (HELM-OPENCLAW-PAGE-1): re-renders the six " +
    "marker regions from data/helm-kit/ and byte-compares. Hard in preflight; its CI route " +
    "is scripts-verify.yml's full preflight, so a named workflow step would only duplicate " +
    "the same suite. Reads only tracked repo files — no CI-only input. The --write half is " +
    "a builder command, never a workflow (no derived-artifacts writer)."],
  // ── SHOWCASE-CALLSHAPE-1 (2026-09-08) ──────────────────────────────────────
  ["check-showcase-callshape.mjs",
    "Showcase prompt call-shape gate: every node-calling showcase entry must show " +
    "the policy_parameters wrapper, gpu-touching entries must route verification " +
    "in-page, and verify sentences must name claimed_hash. Preflight-only BY " +
    "SUBJECT MATTER: it validates prompt PROSE of a hand-authored SSOT data file " +
    "(mcp/showcase-prompts.json) whose projections (agent-kit command pages) are " +
    "already freshness-gated in CI by check-agent-kit; the prose rules themselves " +
    "have no workflow-side observable to drift against. Paired self-test: " +
    "check-showcase-callshape.mjs --self-test (GATE-SELFTEST-META-1)."],
  ["check-infra-registry.selftest.mjs", SELF_TEST],
  // ── REGEN-WT-SCOPE-POISON-1 (2026-09-19) ───────────────────────────────────
  ["check-gen-walker-scope.mjs",
    "Generator walker scope fixtures (REGEN-WT-SCOPE-POISON-1): replays the .wt//.git " +
    "scaffolding poison (infra-registry 203 → 17258 rows inside the shared clone) against " +
    "cold scratch trees in the OS temp dir — reads NO estate bytes, so there is no " +
    "workflow-side observable to drift against. Hard in preflight; its CI route is " +
    "scripts-verify.yml full preflight (the workflow runs `node scripts/preflight.mjs`), " +
    "so a named workflow step would only duplicate the same suite. Paired self-test: " +
    "check-gen-walker-scope.mjs --self-test (GATE-SELFTEST-META-1)."],
  // ── PREFLIGHT-QUICK-1 (2026-09-06) ─────────────────────────────────────────
  ["setup-hooks.mjs",
    "Pre-push hook wiring verifier (the `--check` leg): asserts core.hooksPath = .githooks so " +
    "the local pre-shift gate is actually enabled on THIS clone. It is preflight-only BY " +
    "SUBJECT MATTER — it checks a property of the local machine's clone config that no remote " +
    "workflow can observe (CI always runs with hooksPath unset by construction), so wiring it " +
    "into a blocking workflow would assert nothing. The thing CI DOES backstop — that the " +
    "hook file exists and invokes preflight — is covered by pre-push.test.mjs and the " +
    "scripts-verify.yml full-preflight run."],
  // ── PREPUSH-NARROW-1 (2026-10-17) ──────────────────────────────────────────
  ["prepush-full-trigger.mjs",
    "Pre-push full-suite trigger classifier (the `--self-test` leg): which changed paths owe " +
    "the FULL preflight leg inside .githooks/pre-push. Preflight-only BY SUBJECT MATTER: it " +
    "decides a LOCAL hook's cost (CI's scripts-verify.yml runs the full suite unconditionally " +
    "on every scripts/** change, so there is no CI trigger decision to mirror). CI still runs " +
    "the self-test as one GATES entry inside that full-preflight run."],
  ["prepush-pr-id-env.mjs",
    "Pre-push PR-number resolver for check-id-collision (the `--self-test` leg): decides whether " +
    ".githooks/pre-push exports PR_ID_COLLISION_PR from `gh pr view`. Preflight-only BY SUBJECT " +
    "MATTER: it exists for a LOCAL push (CI derives the PR number from the ref name), and the " +
    "full-preflight run in scripts-verify.yml executes the self-test as one GATES entry."],
  // ── COMPOSER-PLAN-AND-ROOT-WEBMCP-1 (2026-09-05) ───────────────────────────
  ["check-chain-plan-parity.mjs",
    "Chain plan parity (parity gate A): recomputes every chain's section 4 plan hash from " +
    "chaingraph.json with kernels/_hash.mjs (cgCanon + SHA-256), pins all 369 against the committed " +
    "derived set data/chain-plan-hashes.json, and samples >= 10 composer pages for step-plan parity " +
    "against their own CHAIN_MANIFEST literals (ratchet shield: " +
    "scripts/chain-plan-parity-baseline.json). Hard in preflight; its CI route is scripts-verify" +
    ".yml's full preflight (the workflow literally runs `node scripts/preflight.mjs`), so a named " +
    "workflow step would only duplicate the same suite. Reads only tracked repo files — no CI-only " +
    "input. The --write half is declared in derived-artifacts.mjs COVERED id 'chain-plan-hashes' " +
    "(main-side regen)."],
  ["check-chain-plan-parity.test.mjs", SELF_TEST],
  ["gen-session-root-fixtures.mjs",
    "Session-receipt Merkle fixture source (parity gate B): regenerates the byte-stable committed " +
    "set data/session-root-fixtures.json (>= 5 ordered hash lists with expected roots) asserted by " +
    "BOTH runtimes — the site routine (session-root-parity.test.mjs) and the worker's real " +
    "build_session_receipt (mcp-apps-poc tests, vendored via generate.mjs). The --check form is " +
    "hard in preflight; its CI route is scripts-verify.yml's full preflight, so a named workflow " +
    "step would only duplicate the same suite. Reads only tracked repo files — no CI-only input. " +
    "Declared in derived-artifacts.mjs COVERED id 'session-root-fixtures' (main-side regen)."],
  ["session-root-parity.test.mjs", SELF_TEST],
  // ── CONSUMES-EDGE-CHECK-1 (2026-09-05) ─────────────────────────────────────
  // The checker itself (check-consumes-edges.mjs) runs as an ADVISORY report-only
  // entry in preflight's advisory block (exit 0 always; blocking promotion is a
  // separate decision) — advisory-block checkers are not hard gates, so they are
  // not censused here. Its RED control IS a GATES entry and therefore censused:
  ["check-consumes-edges.test.mjs", SELF_TEST],

  // ── FV-KEYLESS-SIGN-LANE-1 (2026-09-10) ────────────────────────────────────
  // The keyless signing lane's refusal fixtures. Same shape as every SELF_TEST
  // above: it exercises fv-sigsum-upgrade-flip.mjs's own binding/stamping logic
  // against synthetic in-memory bundles, so it can only go red from a change to
  // that script — a scripts/ PR, exactly what scripts-verify.yml's path filter
  // catches via the full preflight run. ⚠ It is NOT a substitute for the live
  // keyless leg (real cosign/gh verify against a real Fulcio cert + Rekor
  // entry), which needs an OIDC token and therefore cannot run pre-push at all;
  // that leg is quoted from a live run, never inferred from this fixture.
  ["fv-keyless-sign-lane.test.mjs", SELF_TEST],

  // ── PROPTEST-KILL-ATTRIBUTION-1 (2026-09-06) ────────────────────────────────
  ["gen-property-vacuity-backlog.mjs",
    "Property-vacuity backlog ratchet: regenerates scripts/property-vacuity-backlog.json " +
    "(the kernels whose property killed no valid mutant, per the corpus-wide vacuity screen) " +
    "and fails if a kernel is ADDED vs the committed file; removals require a cited " +
    "property-attributed kill. Preflight-only BY NECESSITY, not by duplication: its --check " +
    "regenerates from a screen report that lives OUTSIDE this repo " +
    "(research/step-out/, workspace root), so a CI checkout cannot run the regeneration leg — " +
    "the check degrades to a noted structural-only pass when the report is absent. CI wiring " +
    "would be a vacuous green; the full regeneration ratchet runs on the dev/pre-push side " +
    "where the workspace (and the report) is present."],

  // ── OUTPUTSCHEMA-GAP-1 (2026-09-05) ────────────────────────────────────────
  ["check-output-schema-coverage.mjs",
    "MCP output-schema coverage: every live-node manifest either declares output_schema or sits " +
    "under the down-only ratchet baseline (scripts/output-schema-baseline.json), and every declared " +
    "output_schema is re-validated against its node's fixture output_payloads. Hard in preflight; " +
    "its CI route is scripts-verify.yml's full preflight (the workflow literally runs " +
    "`node scripts/preflight.mjs`), so a named workflow step would only duplicate the same suite. " +
    "Reads tracked repo files only, but on merge_group it overlay-reads the registry and the manifests " +
    "from the assembled derived tree (QUEUE-ASSEMBLED-NEWNODE-GATES-1, 2026-11-09: it is a " +
    "DERIVED_ROOT_GATES member, so preflight hands it DERIVED_ROOT in the queue and the verdict is " +
    "on the tree that will be main); every other context reads the checkout, byte-for-byte as before."],
  ["check-output-schema-coverage.test.mjs", SELF_TEST],

  // ── MCP-INPUTSCHEMA-DESC-TRIM-1 (2026-09-18) ───────────────────────────────
  ["check-inputschema-desc-length.mjs",
    "MCP inputSchema description length: a down-only ratchet on the count of served " +
    "mcp_tool_definition.inputSchema property descriptions over 160 chars " +
    "(scripts/inputschema-desc-length-baseline.json). Same shape and same CI route as " +
    "check-output-schema-coverage above — hard in preflight, reached in CI by " +
    "scripts-verify.yml's full-preflight step, so a named workflow step would only run the " +
    "same suite twice. Reads only tracked manifests/*.manifest.json — no CI-only input."],
  ["check-inputschema-desc-length.test.mjs", SELF_TEST],

  // ── LEDGER-GROTH16-VERIFY-1 (2026-09-05) ────────────────────────────────────
  ["check-ledger-proof-parity.mjs",
    "§18.1 Groth16 (BN254) seal parity: extracts the ledger page's SHIPPED in-browser verifier " +
    "live from ledger/index.html and asserts identical verdicts with kernels/_computeproof.mjs " +
    "verifySeal over every published receipt in chaingraph.json + a tampered-seal red fixture " +
    "(--self-test = GATE-SELFTEST-META-1 red-proof). Hard in preflight; its CI route is " +
    "scripts-verify.yml's full preflight (the workflow runs node scripts/preflight.mjs, so a named " +
    "workflow step would only duplicate the same suite). Reads only tracked repo files — no CI-only " +
    "input; the full-corpus pairing run costs ~2 min, the same CI-minutes trade as the other " +
    "VIA_PREFLIGHT verify-path gates."],
  // ── TOOLPAGE-ASK-AGENT-1 (2026-09-05) ────────────────────────────────────
  // PR-AUTOFIX-DERIVABLES-1 removed the PREFLIGHT_ONLY entry for
  // check-ask-agent-block.mjs: scripts-verify.yml now runs the freshness gate
  // as a NAMED, HARD-on-pull_request step (it was never advisory anywhere —
  // preflight ran it blocking in every context — so there is no divergence to
  // declare; the named step surfaces the stamp class under its own name). The
  // --write half runs in pr-autofix.yml (NOT_A_GATE above).
  // QUEUE-ASSEMBLED-NEWNODE-GATES-1 (2026-11-09): the named step now also carries
  // `DERIVED_ROOT: ${{ github.event_name == 'merge_group' && steps.derived.outputs.root || '' }}`
  // (the accessibility step's shape) and the command is a DERIVED_ROOT_GATES member, so on
  // merge_group the gate overlay-reads the registry, pages and manifests from the assembled
  // tree and a new node's findings are HARD there; pull_request and push:main read the
  // checkout unchanged. The only declared behaviour change is merge_group's: a new node
  // that was live-pending (advisory) is now an ordinary live node.

  // ── TOOLPAGE-A11Y-1 (2026-09-09) ─────────────────────────────────────────
  // PR-AUTOFIX-DERIVABLES-1 removed the PREFLIGHT_ONLY entry for
  // check-a11y-tree.mjs: scripts-verify.yml now runs the gate as a NAMED,
  // HARD-on-pull_request step (never advisory anywhere — no divergence to
  // declare; the named step surfaces the stamp class under its own name). The
  // --write half runs in pr-autofix.yml (NOT_A_GATE above). Paired self-test
  // unchanged: the same script's --self-test mode as its own GATES entry
  // (GATE-SELFTEST-META-1).

  // ── TOOLPAGE-DEEPLINK-1 (2026-09-05) ─────────────────────────────────────
  ["check-deeplink-contract.mjs",
    "Fragment-only prefill-and-run deep links on every registered WebMCP page (dynamic vm " +
    "harness: fixture-0 fragment decode, prefill, run, execution_hash reproduction + the " +
    "location.search grep gate). Hard in preflight; its CI route is scripts-verify.yml's full " +
    "preflight, so a named workflow step would only duplicate the same suite. Reads only tracked " +
    "repo files — no CI-only input; pre-existing divergences are baselined WARN with a downward ratchet."],
  ["check-deeplink-contract.test.mjs", SELF_TEST],

  // ── WEBMCP-WRAPPER-OBJECT-PARAMS-1 (2026-09-23) ──────────────────────────
  ["check-webmcp-wrapper-execute.mjs",
    "Wrapper-execute vm gate on every registered WebMCP page (WEBMCP-WRAPPER-OBJECT-PARAMS-1): " +
    "drives fixture-0 policy_parameters through the registered tool's execute() body in the same " +
    "node:vm execution model as the deep-link gate and asserts the call settles with the fixture " +
    "execution_hash — the door the art-118 String(object) wedge shipped through (the deep-link " +
    "readers never call execute()). Hard in preflight; its CI route is scripts-verify.yml's full " +
    "preflight, so a named workflow step would only duplicate the same suite. Reads only tracked " +
    "repo files — no CI-only input; pre-existing wrapper-path divergences are baselined WARN with " +
    "a downward ratchet (scripts/webmcp-wrapper-execute-baseline.json)."],
  ["check-webmcp-wrapper-execute.test.mjs", SELF_TEST],

  // ── WEBMCP-DIRECT-EXECUTE-VM-GATE-1 (2026-10-13) ──────────────────────────
  ["check-webmcp-direct-execute.mjs",
    "Direct-execute vm gate on the DIRECT-mode registration set (WEBMCP-DIRECT-EXECUTE-VM-GATE-1): " +
    "the wrapper-execute gate above covers only the PREFILL set (direct pages refuse adjudicateTool by " +
    "construction), so this sibling derives the direct-mode set live — the generator's own " +
    "directAdjudication, fallback-only, never hand-listed — and per page runs BOTH legs: the registered " +
    "tool's execute(fixture-0 policy_parameters) settling with the fixture execution_hash, and the page's " +
    "own no-arg run wrapper on the same fixture re-hashing to the same golden. Hard in preflight; its CI " +
    "route is scripts-verify.yml's full preflight, so a named workflow step would only duplicate the same " +
    "suite. Reads only tracked repo files — no CI-only input; pre-existing direct-path divergences are " +
    "baselined WARN with a downward ratchet (scripts/webmcp-direct-execute-baseline.json)."],

  // ── WEBMCP-CHAIN-EXEC-GATE-1 (2026-10-18) ─────────────────────────────────
  ["check-webmcp-chain-execute.mjs",
    "Chain-execution vm gate for CONTRACT A15.2 parts 2 and 3 (WEBMCP-CHAIN-EXEC-GATE-1): calls every " +
    "composer page's registered plan_chain in two fresh node:vm contexts with the wrapper-execute harness, " +
    "recomputes the execution_hash through chaingraph/kernels/_hash.mjs, asserts it is stable, and resolves " +
    "every chain step against the generator's registered node set. Advisory on pull_request, blocking on " +
    "merge_group and main; its CI route is scripts-verify.yml's full preflight, so a named workflow step " +
    "would only duplicate the same suite. Reads only tracked repo files, no CI-only input; pre-existing " +
    "failures are baselined WARN with a downward ratchet (scripts/webmcp-chain-execute-baseline.json)."],
  ["check-webmcp-chain-execute.test.mjs", SELF_TEST],

  // ── EXAMPLE-PROMPTS-JSON-1 (2026-09-05) ──────────────────────────────────
  ["check-showcase-prompts.mjs",
    "Showcase-prompts SSOT gate (tools[] liveness, body/tool consistency, enums, " +
    "down-only count baseline, scoped copy-hallmarks) + its --self-test RED battery. " +
    "Hard in preflight; CI route is the full-preflight workflow that runs " +
    "`node scripts/preflight.mjs` on push/PR, so a named workflow step would duplicate " +
    "the same suite. Reads tracked files only (chaingraph.json + pinned snapshots) — " +
    "no CI-only input."],
  // ── PIIBANNER-GATE-SWEEP-1 (2026-09-02) ──────────────────────────────────
  ["check-pii-banner.mjs", VIA_PREFLIGHT],
  ["check-pii-banner.test.mjs", SELF_TEST],

  // ── COMPARATOR-EPSILON-LINT-1 (2026-09-02) ──────────────────────────────────
  ["lint-comparator-epsilon.mjs", VIA_PREFLIGHT],
  ["lint-comparator-epsilon.test.mjs", SELF_TEST],

  // ── CATALOG-DEADURL-GATE-1 (2026-09-02) ─────────────────────────────────────
  ["check-catalog-urls.mjs", VIA_PREFLIGHT],
  ["check-catalog-urls.test.mjs", SELF_TEST],

  // ── WEBMCP-GEN-FROM-MANIFEST-1 (2026-09-01) ─────────────────────────────────
  ["gen-webmcp-registrations.mjs",
    "WebMCP registration freshness (--check): rebuilds every marker-delimited registration " +
    "block from its manifest and reds hand-edits or coverage regressions. Hard in preflight; " +
    "its CI route is scripts-verify.yml's full preflight (the workflow literally runs " +
    "`node scripts/preflight.mjs`), so a named workflow step would only duplicate the same " +
    "suite. Reads only tracked repo files — no CI-only input."],
  ["check-webmcp-name-uniqueness.mjs",
    "WebMCP registration-name uniqueness (the check-tool-names gate family extended " +
    "browser-side). Hard in preflight; same CI route as above via scripts-verify.yml's full " +
    "preflight. Reads tracked pages + chaingraph.json only — no CI-only input."],

  // ── PAGE-MD-TWINS-1 (2026-09-08) ──────────────────────────────────────────
  ["gen-page-md-twins.mjs",
    "Markdown twin freshness (<page>.md + <link rel=alternate type=text/markdown> for every " +
    "generated node/chain page, AGENT-REACH-BUILD-SPEC section 2 wave 2). Hard in preflight. " +
    "DELIBERATELY not wired as a named CI step: the twins, their head links and the llms-full.txt " +
    "'Markdown twins' section are SO #35 single-writer output (derived-artifacts.mjs COVERED id " +
    "'page-md-twins', writes declared as the tools/ + chaingraph/ trees) that do not exist on a PR " +
    "checkout until main's derived-artifacts-regen.yml writes them, so a hard CI --check would red " +
    "every PR for an absence the PR is forbidden to fix. Blocking routes: derived-artifacts-regen.yml " +
    "runs the regen + fixpoint verification on main, scripts-verify.yml runs the full preflight " +
    "(this gate's own diff shape) on scripts/** changes, and the main push runs preflight too. " +
    "Advisory on a PR by the generic ADVISORY_ON_PR categorisation, same class as gen-wellknown-catalogs."],
  // ── AI-CATALOG-1 (2026-09-05) ──────────────────────────────────────────────
  ["gen-wellknown-catalogs.mjs",
    "Well-known catalogs freshness (ai-catalog.json + RFC 9727 api-catalog, one generator). " +
    "Hard in preflight. DELIBERATELY not wired as a named CI step: both artifacts are SO #35 " +
    "single-writer files (derived-artifacts.mjs COVERED ids 'ai-catalog' + 'api-catalog') that " +
    "DO NOT EXIST on a PR checkout until main's derived-artifacts-regen.yml writes them, so a " +
    "hard CI --check would red every PR for an absence the PR is forbidden to fix. Blocking " +
    "routes: derived-artifacts-regen.yml runs the regen + verification on main, " +
    "scripts-verify.yml runs the full preflight (this gate's own diff shape) on scripts/** " +
    "changes, and the main push runs preflight too. Advisory on a PR by the generic " +
    "ADVISORY_ON_PR categorisation, same class as gen-llms-full."],
  // ── AIN-AGENT-KIT-1 (2026-09-05) ──────────────────────────────────────────
  ["check-agent-kit.mjs",
    "Agent-kit freshness + schema gate: regenerates every agent-kit artifact from " +
    "agent-kit/kit.json twice into temp, byte-compares determinism and freshness, and " +
    "validates SKILL.md frontmatter + plugin.json against the vendored claude-plugin " +
    "schema. Hard in preflight; its CI route is scripts-verify.yml's full preflight (the " +
    "workflow literally runs `node scripts/preflight.mjs` on every scripts/ change — this " +
    "gate's own diff shape), so a named workflow step would only duplicate the same suite. " +
    "Reads only tracked repo files and writes to an OS temp dir — no CI-only input."],

  // ── A2A-CARD-SIGN-1 (2026-09-05) ───────────────────────────────────────────
  ["check-agent-card-sig.mjs",
    "A2A Signed Agent Card drift guard (AGENT-REACH-BUILD-SPEC 3.8): WebCrypto-verifies the " +
    "COMMITTED signatures[] on .well-known/agent-card.json against /.well-known/jwks.json. Hard " +
    "in preflight (blocking in both contexts — unlike the catalog freshness gates above, the card " +
    "is committed, not regen-on-main, since signing needs the 16 private key that never touches a " +
    "runner). DELIBERATELY not wired as a named CI step: it reads only tracked repo files, so its " +
    "CI route is scripts-verify.yml's full preflight (which runs `node scripts/preflight.mjs` on " +
    "scripts/** changes — this gate's own diff shape, since the gate lives at " +
    "scripts/check-agent-card-sig.mjs), and every push to main runs preflight too. A card edit " +
    "without a local re-sign therefore REDs the push before it can land. (The paired red-proof is " +
    "the same script's --self-test mode, wired as its own GATES entry — no separate .test.mjs file, " +
    "so nothing further to declare here.)"],

  // ── WEBMCP-SIGNED-SNAPSHOT-1 (2026-10-09) ──────────────────────────────────
  ["check-webmcp-signed-snapshot.mjs",
    "WebMCP signed tool-surface snapshot drift guard: verifies the COMMITTED " +
    ".well-known/webmcp-signed.json (typ webmcp-snapshot+jws) against /.well-known/jwks.json. " +
    "Hard in preflight; same shape as check-agent-card-sig.mjs above: the snapshot is signed on " +
    "the key-holding desk (the private key never touches a runner), the gate reads only tracked " +
    "repo files, and its CI route is scripts-verify.yml's full preflight (runs " +
    "`node scripts/preflight.mjs` on scripts/** changes, this gate's own diff shape) plus every " +
    "push to main. DELIBERATELY not a named CI step. The paired red-proof is the same script's " +
    "--self-test mode, wired as its own GATES entry."],

  // ── WEBMCP-SIGNED-EXPIRY-1 (2026-11-12) ────────────────────────────────────
  ["check-webmcp-snapshot-fresh.mjs",
    "WebMCP signed snapshot expiry freshness: fails when the published " +
    ".well-known/webmcp-signed.json sits inside the 7-day renewal window or is expired. The " +
    "PR/main split lives INSIDE the gate (isMainContext(): advisory on a pull_request, HARD on " +
    "push:main and merge_group), because the branch cannot re-sign (the key never leaves the " +
    "key-holding desk). It reads the snapshot through derivedResolve and is a DERIVED_ROOT_GATES " +
    "member (classification only: the snapshot is hand-signed, EXCLUDED from regen, so the gate is " +
    "not COVERED). Its CI route is scripts-verify.yml's full preflight (runs " +
    "`node scripts/preflight.mjs` on scripts/** changes, this gate's own diff shape) plus every " +
    "push to main and every merge_group run; same shape as check-webmcp-signed-snapshot.mjs above. " +
    "DELIBERATELY not a named CI step. The paired red-proof is the same script's --self-test " +
    "mode, wired as its own GATES entry."],

  // ── VENDOR-DIGEST-GATE-1 (2026-09-03) ──────────────────────────────────────
  ["check-vendored-digests.mjs",
    "Vendored-crypto sha256 pin gate: recomputes the digest of the noble bn254/ed25519/secp256k1 " +
    "bundles + the whole-file _proof.mjs (inlined ML-DSA/SLH-DSA noble blocks) against the " +
    "chaingraph/kernels/VENDORED.md pin table, so a swapped-curve-code green PR cannot slide " +
    "through and generate.mjs cannot propagate it to the live worker. Hard in preflight; its CI " +
    "route is scripts-verify.yml's full preflight (the workflow literally runs " +
    "`node scripts/preflight.mjs` on every scripts/ change — this gate's own diff shape), so a " +
    "named workflow step would only duplicate the same suite. Reads only tracked repo files — " +
    "no CI-only input."],
  ["check-vendored-digests.test.mjs", SELF_TEST],

  // ── the two instances doctrine NAMES, each with its own reason ──────────────
  ["check_tools.js",
    "⚑ THE ROW'S KNOWN INSTANCE (doctrine-execution audit 2026-08-23, register row 32). CONTRACT.md " +
    "§6.2 calls this \"the BLOCKING first gate\" and step 0 of the wave checklist; it appears in ZERO " +
    "workflow files, and deploy-to-dreamhost.yml's hand-written gate list omits it. Its only CI route " +
    "is scripts-verify.yml's path-scoped preflight — so the gate CONTRACT describes as first and " +
    "blocking is, in CI, conditional on a paths glob. DECLARED, NOT FIXED: wiring it is a hard-gate " +
    "decision outside CONTRACT-CLAIM-COVERAGE-1's fence, and CONTRACT.md §15 carries the same verdict " +
    "as that row's `Gate:` disposition so the two surfaces cannot drift apart silently."],
  ["check-jsonld.mjs",
    "⚑ Doctrine-execution audit register row 34 (§6.3 JSON-LD block on hub pages): preflight-only, no " +
    "workflow invokes it. Same shape as check_tools.js and same disposition — declared here and in " +
    "CONTRACT.md §15, not wired by this row."],
  ["check-contract-claim-coverage.mjs",
    "The CONTRACT.md §15 meta-gate, landed by CONTRACT-CLAIM-COVERAGE-1 in this same diff. Preflight-only " +
    "for the same reason as its SPEC-side twin chaingraph/standard/spec-gate-coverage.mjs: it reads one " +
    "tracked markdown file and needs no CI-only input, so scripts-verify.yml's path-scoped preflight is a " +
    "sufficient route. ⚠ Declared, not hidden — it inherits exactly the fragility this axis exists to name, " +
    "and if the §15 matrix is ever to be a required check it needs its own workflow step."],

  // ── MCP-INSTALL-LINKS-1 (2026-09-05) ──────────────────────────────────────
  ["check-install-links.mjs", VIA_PREFLIGHT],
  ["check-install-links.test.mjs", SELF_TEST],

  // ── paired self-tests / mutation controls (66) ──────────────────────────────
  ["pre-push.test.mjs", SELF_TEST],
  ["pre-commit.test.mjs", SELF_TEST],
  ["check-binary-bytes.test.mjs", SELF_TEST],
  ["jsdoc-checkjs-gate.test.mjs", SELF_TEST],
  ["gen-kernel-identity.test.mjs", SELF_TEST],
  ["renumber-node.mjs", SELF_TEST],
  ["check-guest-builtin-safety.test.mjs", SELF_TEST],
  ["quantization-parity.test.mjs", SELF_TEST],
  ["seed-replay.test.mjs", SELF_TEST],
  ["check-year-fallback-parity.test.mjs", SELF_TEST],
  ["pageless-consistency.test.mjs", SELF_TEST],
  ["check-page-determinism.test.mjs", SELF_TEST],
  ["gen-registry-kernel-resolve.test.mjs", SELF_TEST],
  ["ed25519-webcrypto-equivalence.test.mjs", SELF_TEST],
  ["assemble-chaingraph.selftest.mjs", SELF_TEST],
  ["check-shard-assembly.test.mjs", SELF_TEST],
  ["lib-shard-order.test.mjs", SELF_TEST],
  ["lib-sandbox-deps.test.mjs", SELF_TEST],
  ["reconcile-guard.test.mjs", SELF_TEST],
  ["gen-rule-registry.test.mjs", SELF_TEST],
  ["check-nav-reachability.test.mjs", SELF_TEST],
  ["check-retired-mcp-toggle.test.mjs", SELF_TEST],
  ["check-kernel-missing-input-failclosed.selftest.mjs", SELF_TEST],
  ["check-page-kernel-parity.selftest.mjs", SELF_TEST],
  ["check-retired-ap2-version.test.mjs", SELF_TEST],
  ["diff-scope.test.mjs", SELF_TEST],
  ["check-clause-digest.test.mjs", SELF_TEST],
  ["lint-kernel-citation-comments.test.mjs", SELF_TEST],
  ["lint-caller-key-lookup.mjs", "advisory for existing kernels (baseline ratchet), blocking only for a kernel with no baseline entry; runs in preflight and kernel-preflight (KERNEL-CALLER-KEY-LOOKUP-LINT-1)"],
  ["_caller-key-probes.mjs", SELF_TEST],
  ["check-branch-inventory.test.mjs", SELF_TEST],
  ["check-flag-mirror.test.mjs", SELF_TEST],
  ["check-chain-citation.test.mjs", SELF_TEST],
  ["check-chain-step-status.test.mjs", SELF_TEST],
  ["_node-status.test.mjs", SELF_TEST],
  ["gen-euc-register.test.mjs", SELF_TEST],
  ["check-ap2-contract.test.mjs", SELF_TEST],
  ["check-ap2version-emission.test.mjs", SELF_TEST],
  ["validate-policy-mandate.test.mjs", SELF_TEST],
  ["clause-binding.test.mjs", SELF_TEST],
  ["validate-ha-records.test.mjs", SELF_TEST],
  ["hagate-evidence-verification.test.mjs", SELF_TEST],
  ["checklist-selftest.test.mjs", SELF_TEST],
  ["mutation-tier-split.test.mjs", SELF_TEST],
  ["run-mutation-tier.test.mjs", SELF_TEST],
  ["run-mutation-tier-shards.test.mjs", SELF_TEST],
  ["art-27-agentic-readiness-diagnostic.exhaustive.mjs", SELF_TEST],
  ["ratchet-baseline.test.mjs", SELF_TEST],
  ["denominator-sentinel.test.mjs", SELF_TEST],
  ["check-git-env-scrub.test.mjs", SELF_TEST],
  ["check-page-kernel-digest.test.mjs", SELF_TEST],
  ["check-kernel-asof-staleness.test.mjs", SELF_TEST],
  ["check-hub-chrome.test.mjs", SELF_TEST],
  ["check-hub-autosweep.selftest.mjs", SELF_TEST],
  ["check-swept-hub-hallmarks.selftest.mjs", SELF_TEST],
  ["codec-roundtrip.test.mjs", SELF_TEST],
  ["verify-fragment-parity.test.mjs", SELF_TEST],
  ["gate-replay-tamper.test.mjs", SELF_TEST],
  ["escalation-closure-tamper.test.mjs", SELF_TEST],
  ["ledger-legacy-order.test.mjs",
    "Ledger §4 legacy-order verdict gate (JCS-PREFIX-ARTIFACT-NOTE-2), same shape as the ledger " +
    "shipped-source gates around it: it brace-extracts the shipped §4 verifier out of " +
    "ledger/index.html through lib-extract-shipped.mjs and self-proves by dropping the legacy retry " +
    "in memory (SO #34c), so it can only be reddened by a change to the shipped page or to itself. " +
    "Reads only tracked repo files, no network and no CI-only input, so its CI route is " +
    "scripts-verify.yml's full preflight (`node scripts/preflight.mjs`) and a named workflow step " +
    "would re-run the same assertions. That route does NOT cover a PR that touches ledger/index.html " +
    "alone: ledger/** is in no workflow path filter and in scripts/ci-paths.json, the same PRE-EXISTING " +
    "hole recorded for verify-fragment-parity, gate-replay-tamper and escalation-closure-tamper above; " +
    "closing it for all of them is one later row, not the row that added this gate."],
  ["ledger-dedup.test.mjs",
    "Ledger live-channel de-dup + envelope gate (LEDGER-BRIDGE-LIVE-1). NOT classified SELF_TEST, " +
    "because that reason claims a gate can only be reddened by a change to its own checker and this " +
    "one carries no checker: it brace-extracts the shipped routines out of ledger/index.html and " +
    "scripts/ain-bridge-v1.snippet.html through lib-extract-shipped.mjs, so a regression in either " +
    "SHIPPED file reds it. Reads only tracked repo files, no network and no CI-only input, so its CI " +
    "route is scripts-verify.yml's full preflight (`node scripts/preflight.mjs`) and a named workflow " +
    "step would re-run the same assertions. That route covers the snippet half, which lives under " +
    "scripts/**. It does NOT cover a PR that touches ledger/index.html alone: ledger/** is in no " +
    "workflow path filter and in scripts/ci-paths.json. That is a PRE-EXISTING hole shared with " +
    "verify-fragment-parity, gate-replay-tamper and escalation-closure-tamper above, all four of " +
    "which read the same shipped page; closing it means adding ledger/** to the scripts-verify " +
    "filter, which covers four gates at once and belongs to its own row, not to the row that merely " +
    "added the fourth."],
  ["ocg-verify-hash-tamper.test.mjs", SELF_TEST],
  ["ocg-receipt-verifier-568-tamper.test.mjs", SELF_TEST],
  ["vcjcs-envelope-verifier-624-tamper.test.mjs",
    "Estate tamper gate (TSURF-VC-INSPECTOR-1, T568 pattern): brace-extracts the SHIPPED " +
    "tools/624-vcjcs-envelope-verifier.html verifier and its own fixtures, proves it rejects " +
    "(Ed25519 and P-256 negative cases, unsupported-cryptosuite / unsupported-key-type declared " +
    "FAIL branches), asserts zero change against the frozen pre-upgrade fixture outputs, and " +
    "self-proves by in-memory verdict tampering. Preflight-only is the same deliberate CI-minutes " +
    "trade as its T568 sibling: the shipped source it reads is tools/**, and a change to the gate " +
    "itself is scripts/**, which scripts-verify.yml's path filter routes through a full preflight."],
  ["witness-checkpoint-424-tamper.test.mjs", SELF_TEST],
  ["check-gate-selftest-pairing.test.mjs", SELF_TEST],
  ["standards-vectors.test.mjs", SELF_TEST],
  ["check-authority-contradiction.test.mjs", SELF_TEST],
  ["check-amendment-detection.test.mjs", SELF_TEST],
  ["check-citation-drift.test.mjs", SELF_TEST],
  ["workbook.test.mjs", SELF_TEST],
  ["roundtrip-verify.test.mjs", SELF_TEST],
  ["check-derived-fanout-coverage.test.mjs", SELF_TEST],
  // COVERED-DELTA-IMPACT-1: the report itself is an ADVISORY preflight block (not a gate); only its
  // `--self-test` leg (in-memory #3208 / #3282 fixtures) is a GATES entry.
  ["check-covered-delta-impact.mjs", SELF_TEST],
  ["check-derived-declare-parity.test.mjs", SELF_TEST],
  ["check-derived-regen-live.test.mjs", SELF_TEST],
  ["check-regen-repairable.test.mjs", SELF_TEST],
  ["check-deploy-superseded.test.mjs", SELF_TEST],
  ["check-served-egress.test.mjs", SELF_TEST],
  ["check-workflow-gate-parity.test.mjs", SELF_TEST],
  // ── WORKFLOW-STEP-USES-LINT-1 (2026-10-15) ─────────────────────────────────
  ["check-workflow-step-uses.mjs",
    "Step-level reusable-workflow-call lint (WORKFLOW-STEP-USES-LINT-1): flags a " +
    "`uses:` of a .github/workflows/*.yml path inside a job's steps list (GitHub " +
    "Actions only calls reusable workflows from a job; the step form parses but dies " +
    "at run time). Declared here because the parity extractor credits literal " +
    "`node <script>` invocations only, and the CI route is the gates array loop in " +
    ".github/workflows/unwired-gates.yml (Run the 19 measured-green gates), which " +
    "invokes via `node \"$g\"`. The array entry is real blocking CI enforcement; " +
    "this declaration records the shape, it does not excuse an unwired gate."],
  ["check-workflow-step-uses.test.mjs", SELF_TEST],
  ["derived-regen-deadman-retry.test.mjs",
    "Control for derived-regen-deadman.yml's retry step (DEADMAN-RERUN-STALE-SHA-1): it executes that " +
    "step's own shell against a stub gh and can only be reddened by a change to that workflow, a PR shape " +
    "the preflight route already lands on. Preflight-only is the same CI-minutes trade as the self-tests."],
  ["sync-ain-bridge.test.mjs", SELF_TEST],
  ["check-chain-edge-contracts.selftest.mjs", SELF_TEST],
  ["check-chain-l2-contracts.selftest.mjs", SELF_TEST],
  // Landed on main after this row branched, and caught by axis 3 on the rebase
  // rather than by anyone remembering to look — which is the behaviour the
  // explicit enumeration buys. A `*.test.mjs`/`*.selftest.mjs` pattern rule
  // would have admitted all of these silently; three separate catches in one
  // afternoon is the argument for enumerating membership.
  ["check-shared-tables.test.mjs", SELF_TEST],
  ["check-fv-toolchain-digest.selftest.mjs", SELF_TEST],

  // ── estate gates and generators, no blocking-workflow step names them (73) ──
  ["check-kernel-exports.mjs", VIA_PREFLIGHT],
  ["check-guest-builtin-safety.mjs", VIA_PREFLIGHT],
  ["check-year-fallback-parity.mjs", VIA_PREFLIGHT],
  ["kernel-preflight.mjs", VIA_PREFLIGHT],
  ["check-node-complete.mjs", VIA_PREFLIGHT],
  ["check-pageless-consistency.mjs", VIA_PREFLIGHT],
  ["check-page-determinism.mjs", VIA_PREFLIGHT],
  ["gen-fv-status.mjs", VIA_PREFLIGHT],
  ["check-inline-ssot-sync.mjs", VIA_PREFLIGHT],
  ["check-shard-assembly.mjs", VIA_PREFLIGHT],
  ["gen-rule-registry.mjs", VIA_PREFLIGHT],
  ["gen-debt-ledger.mjs", VIA_PREFLIGHT],
  ["check-tool-node-pairings.mjs", VIA_PREFLIGHT],
  ["check-topic-links.mjs", VIA_PREFLIGHT],
  ["apply-topic-links.mjs", VIA_PREFLIGHT],
  ["check-ssot-no-npm.mjs", VIA_PREFLIGHT],
  ["check-retired-mcp-toggle.mjs", VIA_PREFLIGHT],
  ["check-kernel-missing-input-failclosed.mjs", VIA_PREFLIGHT],
  ["check-page-kernel-parity.mjs", VIA_PREFLIGHT],
  ["check-retired-ap2-version.mjs", VIA_PREFLIGHT],
  ["generate-node-manifest.mjs", VIA_PREFLIGHT],
  ["generate-node-manifest.test.mjs", SELF_TEST],
  ["gen-input-schemas.mjs", VIA_PREFLIGHT],
  ["gen-input-schemas.selftest.mjs", VIA_PREFLIGHT],
  ["validate-evidence-profiles.mjs", VIA_PREFLIGHT],
  ["check-chain-domain.mjs", VIA_PREFLIGHT],
  ["check-clause-digest.mjs", VIA_PREFLIGHT],
  ["check-branch-inventory.mjs", VIA_PREFLIGHT],
  ["check-flag-mirror.mjs", VIA_PREFLIGHT],
  ["check-chain-composer-urls.mjs", VIA_PREFLIGHT],
  ["check-chain-handoff-register.mjs", VIA_PREFLIGHT],
  ["check-chain-citation.mjs", VIA_PREFLIGHT],
  ["check-chain-step-status.mjs", VIA_PREFLIGHT],
  ["gen-ocg-conformance-roster.mjs", VIA_PREFLIGHT],
  ["gen-integrator-profile.mjs", VIA_PREFLIGHT],
  ["gen-chainbuilder-catalog.mjs", VIA_PREFLIGHT],
  ["gen-chaingraph-hub.mjs", VIA_PREFLIGHT],
  ["gen-guides-index.mjs", VIA_PREFLIGHT],
  ["regen-sitemap.mjs", VIA_PREFLIGHT],
  ["gen-registry-lineage.mjs", VIA_PREFLIGHT],
  ["gen-registry-errata.mjs", VIA_PREFLIGHT],
  ["gen-errata-snapshot.mjs", VIA_PREFLIGHT],
  ["gen-euc-register.mjs", VIA_PREFLIGHT],
  ["gen-euc-register-page.mjs", VIA_PREFLIGHT],
  ["gen-clause-edge-report.mjs", VIA_PREFLIGHT],
  ["gen-clause-edge-report-page.mjs", VIA_PREFLIGHT],
  ["gen-agentic-payments-map.mjs", VIA_PREFLIGHT],
  ["generate-okf.mjs", VIA_PREFLIGHT],
  ["gen-kernel-vm-html.mjs", VIA_PREFLIGHT],
  ["gen-kernel-vm-widget.mjs", VIA_PREFLIGHT],
  ["gen-kernel-vm-explainer.mjs", VIA_PREFLIGHT],
  ["check-ap2-contract.mjs", VIA_PREFLIGHT],
  ["check-ap2version-emission.mjs", VIA_PREFLIGHT],
  ["verify-proof-surface.mjs", VIA_PREFLIGHT],
  ["run-mutation-tier.mjs", VIA_PREFLIGHT],
  ["check-git-env-scrub.mjs", VIA_PREFLIGHT],
  ["check-page-kernel-digest.mjs", VIA_PREFLIGHT],
  ["check-kernel-asof-staleness.mjs", VIA_PREFLIGHT],
  ["gen-chain-runners.mjs", VIA_PREFLIGHT],
  ["gen-wayfinder.mjs", VIA_PREFLIGHT],
  ["check-hub-chrome.mjs", VIA_PREFLIGHT],
  ["check-hub-autosweep.mjs", VIA_PREFLIGHT],
  ["check-swept-hub-hallmarks.mjs", VIA_PREFLIGHT],
  ["inject-fv-pilot-badges.mjs", VIA_PREFLIGHT],
  ["check-fv-pilot-badge.mjs", VIA_PREFLIGHT],
  ["check-no-copyright-year.mjs", VIA_PREFLIGHT],
  ["check-no-internal-research-paths.mjs", VIA_PREFLIGHT],
  ["check-no-internal-research-paths.selftest.mjs", VIA_PREFLIGHT],
  ["check-ledger-hermetic.mjs", VIA_PREFLIGHT],
  ["check-playground-hermetic.mjs", VIA_PREFLIGHT],
  ["check-generator-coverage.mjs", VIA_PREFLIGHT],
  ["check-gate-selftest-pairing.mjs", VIA_PREFLIGHT],
  ["check-authority-contradiction.mjs", VIA_PREFLIGHT],
  ["check-amendment-detection.mjs", VIA_PREFLIGHT],
  ["check-csv-injection.mjs", VIA_PREFLIGHT],
  ["check-determinism-fixture.mjs", VIA_PREFLIGHT],
  ["check-roundtrip-determinism.mjs", VIA_PREFLIGHT],
  ["check-ruleset-json.mjs", VIA_PREFLIGHT],
  // ["derived-artifacts.mjs", VIA_PREFLIGHT] REMOVED 2026-09-06 (merge-group
  // hard-gates row): derived-artifacts.mjs is now named in a PR-reachable
  // blocking workflow — land-verify.yml's merge_group-only "Ephemeral derived
  // tree" (--out) and "Derived-freshness, index-sync, sitemap" (--verify)
  // steps — so the preflight-only exemption no longer has a subject. The
  // --verify leg is a HARD merge_group gate by design; --out is a scratch
  // assembly, not a gate (see DISTINCT_LEGS for the assembler's --out leg).
  ["check-derived-fanout-coverage.mjs", VIA_PREFLIGHT],
  ["check-derived-declare-parity.mjs", VIA_PREFLIGHT],
  ["check-derived-regen-live.mjs", VIA_PREFLIGHT],
  ["check-workflow-gate-parity.mjs", VIA_PREFLIGHT],
  ["gen-output-schema.mjs", VIA_PREFLIGHT],
  ["check-shared-tables.mjs", VIA_PREFLIGHT],
  ["check-fv-toolchain-digest.mjs", VIA_PREFLIGHT],

  // ID-COLLISION GATE (2026-09-06): the diff-scoped gate runs in preflight, whose CI
  // route is scripts-verify.yml's full-preflight step (same reasoning as
  // check-output-schema-coverage above) — scripts-verify's pull_request + merge_group
  // triggers are exactly the events that must catch an id collision, so a named
  // duplicate step would run the same suite twice.
  ["check-id-collision.mjs", VIA_PREFLIGHT],

  // ── GPU-FLAG-PARITY-GATE-1 (2026-09-17, ART124-POLICY-CORE-PROVE-1) ─────────
  ["check-gpu-flag-parity.mjs",
    "Kernel meta.gpu vs shard gpu parity (GPU-FLAG-PARITY-GATE-1): every live node " +
    "with a kernel file must not contradict its shard gpu flag (the measured " +
    "baseline was exactly one contradiction, art-124, fixed in the landing PR, so " +
    "the gate is born green at 0). Hard in preflight; its CI route is " +
    "scripts-verify.yml full preflight (the workflow runs `node scripts/preflight.mjs`), " +
    "so a named workflow step would only duplicate the same suite. Reads only " +
    "tracked repo files — no CI-only input. Paired self-test: " +
    "check-gpu-flag-parity.test.mjs (GATE-SELFTEST-META-1)."],
  ["check-gpu-flag-parity.test.mjs", SELF_TEST],

  // ── MR-R4-NULL-REGRESSION-GATE-1 (2026-09-21) ───────────────────────────────
  ["check-mr-r4-null-ratchet.mjs",
    "R4 null-class down-only ratchet (MR-R4-NULL-REGRESSION-GATE-1): re-measures the " +
    "estate's R4 (absent equals explicit null) violated-record count in-tree — a " +
    "replication of the workspace instrument's R4 cell, whose own report-only polarity " +
    "is unchanged — and fails if any kernel worsens, a new kernel violates, or the total " +
    "rises above scripts/mr-r4-null-baseline.json (172 pinned @ 0c8fcaee; the ceiling " +
    "only falls, --update-baseline is the sole writer and refuses any raise). Hard in " +
    "preflight; its CI route is scripts-verify.yml full preflight (the workflow runs " +
    "`node scripts/preflight.mjs`), so a named workflow step would only duplicate the " +
    "same suite. Reads only tracked repo files (chaingraph/kernels/, its fixtures, " +
    "manifests/) — no CI-only input, no network. Paired self-test: " +
    "check-mr-r4-null-ratchet.test.mjs (GATE-SELFTEST-META-1)."],
  ["check-mr-r4-null-ratchet.test.mjs", SELF_TEST],
  // ── CONFCORPUS-GATE-1 (2026-09-21) ──────────────────────────────────────────
  ["check-conformance-vectors.mjs",
    "House OCG receipt-conformance corpus hash gate (CONFCORPUS-GATE-1): re-derives all " +
    "four declared checks per vector in ocg-conformance/vectors/manifest.json (input/output " +
    "byte sha256, canonicalized JSON sha256 per side, executionHash preimage) via the one " +
    "canonicalizer chaingraph/kernels/_hash.mjs. Hard in preflight; its CI route is " +
    "scripts-verify.yml full preflight (the workflow runs `node scripts/preflight.mjs`), so " +
    "a named workflow step would only duplicate the same suite. Exists because the corpus " +
    "went red on main 2026-09-01..2026-09-21 unnoticed (#1598 updated the art-09 vector " +
    "input without regenerating the manifest; nothing read vectors/manifest.json). Reads " +
    "only tracked repo files — no CI-only input, no network. The language-agnostic witness " +
    "for outside verifiers remains ocg-conformance/verify.py (pure Python stdlib), which " +
    "runs the same four checks; kernel-side provenance is the complementary " +
    "ocg-conformance/derive-vector.mjs <id> --check."],
  ["check-conformance-vectors.test.mjs", SELF_TEST],
  // ── RECEIPT-BUNDLE-PUBLISH-1 (2026-10-23) ───────────────────────────────────
  ["gen-receipt-bundles.mjs",
    "Receipt-bundle freshness --check (RECEIPT-BUNDLE-PUBLISH-1): re-derives the per-node " +
    "RECEIPT-BUNDLE v0.1 files under chaingraph/receipt-bundles from the same tracked repo " +
    "inputs the writer consumes and byte-compares. Hard in preflight; its CI route is " +
    "scripts-verify.yml full preflight (the workflow runs `node scripts/preflight.mjs`), so a " +
    "named workflow step would only duplicate the same suite. It is the COVERED gate of " +
    "derived-artifacts.mjs id 'receipt-bundles' (advisory-on-PR / blocking-on-main via the " +
    "generic downgrade), and the single writer is derived-artifacts-regen.yml, which " +
    "regenerates it post-merge exactly like the sitemap and the trust-signals digest — a raw " +
    "invocation anywhere PR-reachable would duplicate that writer. Reads only tracked repo " +
    "files plus local git (through gitEnv()) — no network, no CI-only input. The write half " +
    "is a builder/main-side regen command, never a workflow step by name."],
  // ── VINTAGE-TABLE-1 (PR-3107-WORKFLOW-PARITY-CURE-1, 2026-11-14) ────────────
  ["check-vintages.mjs",
    "Vintage-table gate (V1, V2, V4) and its --self-test. Hard in preflight; its CI route is " +
    "scripts-verify.yml full preflight (the workflow runs `node scripts/preflight.mjs`), so a " +
    "named workflow step would only duplicate the same suite. Reads only tracked repo files " +
    "(chaingraph/kernels/__vintages__, data/vintages.json, " +
    "chaingraph/standard/clause-snapshot-registry.json) - no network, no CI-only input. " +
    "Those input paths are in the scripts-verify relevance list (scripts/ci-paths.json), so a " +
    "PR that changes only a vintage table still runs the full preflight."],
  // ── PAGE-MANIFEST-PARITY-GATE-1 (2026-11-16) ────────────────────────────────
  ["check-manifest-parity.selftest.mjs", SELF_TEST],
  // ── VINTAGE-CALENDAR-1 (2026-11-16) ─────────────────────────────────────────
  ["gen-vintage-calendar.mjs",
    "Vintage-calendar page writer and its --check / --self-test. Hard in preflight; its CI " +
    "route is scripts-verify.yml full preflight (the workflow runs `node scripts/preflight.mjs`), " +
    "so a named workflow step would only duplicate the same suite. Reads only tracked repo files " +
    "(data/vintages.json, chaingraph/standard/clause-snapshot-registry.json) - no network, no " +
    "CI-only input. data/vintages.json is in the scripts-verify relevance list " +
    "(scripts/ci-paths.json), so a PR that changes only a vintage table still runs the full " +
    "preflight and the stale page is caught. The page is PR-carried on purpose: declaring it a " +
    "derived-artifacts COVERED artifact would make it main-only and refuse its own birth PR."],
  // ── OBLIGATION-PAGE-1 (2026-11-17) ──────────────────────────────────────────
  ["check-obligation-page.mjs",
    "Obligation map gate O6: the generated md twin's Not covered block equals the coverage " +
    "file's out_of_scope list. Hard in preflight; its CI route is scripts-verify.yml full " +
    "preflight (the workflow runs `node scripts/preflight.mjs`), and its INPUT " +
    "chaingraph/obligations/** is in the scripts-verify relevance list (scripts/ci-paths.json, " +
    "the errata precedent), so a coverage-only PR still runs it. Reads only tracked repo files " +
    "(chaingraph.json, coverage sidecars, the generated twins) - no network, no CI-only input. " +
    "Twin-staleness findings split INSIDE the gate on isMainContext(): advisory on a PR (the " +
    "twin is SO #35 single-writer output a PR must not commit), HARD on main; on merge_group " +
    "the gate overlay-reads the assembled tree (a DERIVED_ROOT_GATES member in " +
    "derived-artifacts.mjs), so the queue judges the freshly regenerated twins."],
  ["check-obligation-page.selftest.mjs",
    "Gate O6's paired red/green controls (GATE-SELFTEST-META-1). Hermetic fixture legs plus a " +
    "renderer/parser round-trip over the real coverage files; the real-tree CLI leg tolerates " +
    "only the by-construction twin-staleness red (SO #35 window between a coverage-affecting " +
    "merge and main's regen). Same CI route as the gate itself: scripts-verify.yml full " +
    "preflight."],
  // ── OBLIGATION-BACKFILL-1 (PR #3142, 2026-11-23) ────────────────────────────
  ["check-obligation-coverage.mjs",
    "Obligation map gates O1 (well-formed lists), O2 (coverage vectors are real), O3 (nothing " +
    "outside the shrinking gap baseline) and O4 (cited digests are listed or baselined). Hard in " +
    "preflight; its CI route is scripts-verify.yml full preflight (the workflow runs " +
    "`node scripts/preflight.mjs`), and its INPUT chaingraph/obligations/** is in the " +
    "scripts-verify relevance list (scripts/ci-paths.json), so a coverage-only PR still runs it. " +
    "Reads only tracked repo sidecars and fixtures - no network, no CI-only input."],
  ["check-obligation-coverage.selftest.mjs",
    "Gate O1/O2/O3/O4 paired red/green controls (GATE-SELFTEST-META-1). Hermetic fixture legs " +
    "plant each defect and assert the specific red, plus a real-tree CLI leg that requires the " +
    "coverage gate GREEN. Same CI route as the gate itself: scripts-verify.yml full preflight."],
]);

// ── DECLARATION SYNTAX (axis 2) ───────────────────────────────────────────────
// A divergence is DECLARED by an entry keyed `"<workflow file> :: <command>"`,
// where <command> is the whitespace-normalised command as it appears in the
// workflow. Every declaration MUST resolve to a live call site whose status
// genuinely differs from preflight.mjs's — a declaration for a call site that no
// longer diverges is STALE and fails, so an exemption cannot outlive its reason.
//
// ⛔ A declaration RECORDS a decision. It does not MAKE one, and adding one is
// not a way to silence a gate you have just broken. `ci` and `preflight` state
// the two observed statuses and are themselves asserted against what is measured.
const DECLARED_DIVERGENCES = new Map([
  ["land-verify.yml :: node scripts/gen-registry-kernel-resolve.mjs --check", {
    ci: HARD,
    preflight: SPLIT,
    decided: "2026-08-23",
    by: "WORKFLOW-GATE-PARITY-ASSERT-1 — recording, not deciding.",
    why:
      "land-verify.yml states the CI side's reason inline: unlike counts, registry/kernel/<hex>.json " +
      "IS repairable inside the branch (--write for a missing/stale record, git rm for an orphan), so " +
      "no PR is structurally unable to satisfy it and SO #35's hand-off to the main-side writer does " +
      "not apply. preflight.mjs downgrades it because the same command is derived-artifacts.mjs " +
      "COVERED id 'registry-kernel-resolve', which exists for the REGEN path. The two sides are " +
      "answering different questions and the local one under-reports. ⚠ CONSEQUENCE FOR A SESSION: " +
      "a local ⚠ ADVISORY on this gate does NOT mean it is safe to defer — land-verify/required will " +
      "stay red (SO #54, ASSEMBLE-LAND-ART231-1). Aligning the two is a hard-gate decision and belongs " +
      "to L2-HARDLEG-BLOCKING-1, not here.",
  }],
  ["unwired-gates.yml :: node scripts/gen-registry-absence-tree.mjs --check", {
    ci: HARD,
    preflight: SPLIT,
    decided: "2026-09-07",
    by: "REGISTRY-ABSENCE-TREE-BUILD-1 heal — recording the wiring decision, not deciding coverage.",
    why:
      "unwired-gates.yml's job is BLOCKING BY PURPOSE: it exists so standalone preflight gates are " +
      "independently enforced in CI ('green preflight ⇒ green CI' says nothing about the converse). " +
      "The absence-tree --check gate is repairable inside the branch (node scripts/" +
      "gen-registry-absence-tree.mjs --write, then the lineage append/publish remedy the gate itself " +
      "prints), so no PR is structurally unable to satisfy it. preflight.mjs classifies it " +
      "advisory-on-PR (derived-artifacts.mjs advisoryGates()); CI staying HARD is the whole point of " +
      "the heal — downgrading CI to match the local advisory would re-create the unwired-gate hole " +
      "this wiring closes. Same shape as the two land-verify.yml entries above: the local surface " +
      "under-reports; aligning the two is a hard-gate decision for L2-HARDLEG-BLOCKING-1.",
  }],
  ["land-verify.yml :: node scripts/assemble-chaingraph.mjs --check", {
    ci: HARD,
    preflight: SPLIT,
    decided: "2026-08-23",
    by: "WORKFLOW-GATE-PARITY-ASSERT-1 — recording, not deciding.",
    why:
      "The hard red is the DESIGNED signal, stated in land-verify.yml's own header (KERNELCI-1): " +
      "'an EDITED-EXISTING-kernel PR will now go RED on its own PR, because the committed " +
      "chaingraph.json still holds the old digest until the next assemble-and-land step regenerates " +
      "it from shards. That red is the correct signal — edited-existing-shard PRs never self-merge.' " +
      "Downgrading it to advisory on a PR would re-open exactly the self-merge path RIDER-KERNEL's " +
      "DRAFT-PR rule exists to keep visible. preflight.mjs downgrades it via COVERED id 'chaingraph' " +
      "because SO #35 forbids a shard PR from running the --enroll regen locally. Same shape as the " +
      "entry above: the local surface under-reports.",
  }],
  ["scripts-verify.yml :: node scripts/gen-manifest-examples.mjs --check", {
    ci: HARD,
    preflight: SPLIT,
    decided: "2026-10-08",
    by: "PR-AUTOFIX-DERIVABLES-1 — recording the promotion this row wires, not deciding it here.",
    why:
      "PR-AUTOFIX-DERIVABLES-1 promotes the manifest-example drift gate to HARD on pull_request " +
      "(scripts-verify.yml's named step), because the premise of the advisory downgrade is gone on " +
      "this surface: the manifest examples ARE repairable inside the branch — the writer " +
      "(gen-manifest-examples --write --only <id>) is deterministic from the PR's own manifests and " +
      "now runs in-PR via pr-autofix.yml, and builders run the same command by hand — so no PR is " +
      "structurally unable to satisfy the gate and SO #35's hand-off to the main-side regen does not " +
      "apply to the PR-side verdict. preflight.mjs keeps the downgrade because the same command is " +
      "derived-artifacts.mjs COVERED id 'manifest-examples', which exists for the REGEN path (the " +
      "main-side --landed-only writer). The red census (RED-PATTERNS-4WK-2026-10-08 §1) measured ~8 " +
      "merge_group ejects on exactly this drift, every one of which passed an advisory PR-side check " +
      "first. Same shape as the land-verify.yml registry-kernel-resolve entry: the local surface " +
      "under-reports.",
  }],
]);

// Commands that invoke an advisory gate's SCRIPT but are a DIFFERENT gate leg,
// deliberately hard at every call site. Without this list, exact-string grouping
// would treat them as unrelated commands and an argument-drift typo on an
// advisory gate would read as "consistent" because it matched nothing (hole (d)).
const DISTINCT_LEGS = new Map([
  ["node scripts/check-compute-proof-coverage.mjs", {
    sibling: "node scripts/check-compute-proof-coverage.mjs --check-baseline",
    decided: "2026-10-20 (PROVE-BASELINE-SINGLE-WRITER-1)",
    why:
      "The bare command is the section 18 ratchet: it reds when a node already known to be proven " +
      "regresses, and it carries its own advisory-on-PR / hard-on-main split inside the script " +
      "(isMainContext + disposition). The --check-baseline sibling is the COVERED id " +
      "'compute-proof-baseline' freshness gate for scripts/compute-proof-baseline.json, advisory on a " +
      "PR (main's regen is the single writer) and blocking on main. Two legs of one script with " +
      "different jobs, the same pairing as the nav-reachability content gate and its --baseline-check, " +
      "not argument drift.",
  }],
  ["node scripts/gen-agent-skills.mjs --selftest", {
    sibling: "node scripts/gen-agent-skills.mjs --check",
    decided: "2026-12-10 (AGENT-SKILLS-DISCOVERY-INDEX-1)",
    why:
      "The --selftest leg is in-memory RED mutations plus GREEN controls over validateSkill, the " +
      "illegal-id HALT rail and validateIndex (tampered digest, wrong url, missing entry, orphan " +
      "entry); a content PR cannot redden it, so it is the SELF_TEST shape, preflight-only by " +
      "design. The --check sibling is the COVERED id 'agent-skills' freshness gate, advisory on a " +
      "PR and blocking on main. Separate legs of one script with different jobs, not argument drift.",
  }],
  ["node scripts/gen-hub-scenes.mjs --selftest", {
    sibling: "node scripts/gen-hub-scenes.mjs --check",
    decided: "2026-10-07 (HUBSCENE-BUILD-1)",
    why:
      "The --selftest leg proves the writer over in-memory fixtures plus the real tree: the first " +
      "insert lays the region and byte-identical kit copies, a second pass is byte-identical, a " +
      "hand-edited region byte is RED, an anchorless page is a reported SKIP, half a marker pair is " +
      "RED, the no-fork guard throws, the real min/median/max scenes plus a 1,000-station clamp proof " +
      "stay within the WCAG 2.2.2 budget, and all 93 in-scope pages have exactly one insertion point. " +
      "It can only be reddened by a change to the writer or the kit it renders, never by a content PR, " +
      "so it is the SELF_TEST shape, preflight-only by design. The --check sibling is the COVERED id " +
      "'hub-scenes' freshness gate, advisory on a PR and blocking on main. Separate legs of one " +
      "script, not argument drift.",
  }],
  ["node scripts/gen-chain-ask-agent.mjs --selftest", {
    sibling: "node scripts/gen-chain-ask-agent.mjs --check",
    decided: "2026-09-27 (CHAIN-PROMPT-INFRA-1)",
    why:
      "The --selftest leg copies one real chain page into a scratch directory and proves the writer " +
      "inserts its region and nothing else, that a freshly written page reads GREEN, that a hand-edited " +
      "region reads RED, that a page with no anchor is reported as a skip rather than a pass, and that a " +
      "second write is byte-identical: it can only be reddened by a change to the writer or the template " +
      "it renders, never by a content PR, so it is the SELF_TEST shape, preflight-only by design. The " +
      "--check sibling is the COVERED id 'chain-ask-agent' freshness gate, advisory on a PR and blocking " +
      "on main. Separate legs of one script, not argument drift.",
  }],
  ["node scripts/gen-node-footers.mjs --selftest", {
    sibling: "node scripts/gen-node-footers.mjs --check",
    decided: "2026-09-27 (FOOTER-INFRA-COLUMN-1)",
    why:
      "The --selftest leg copies one real node page into a scratch directory and proves the writer " +
      "rewrites only the footer region, that a fresh copy reads GREEN, that one mutated footer link " +
      "reads RED, and that a second write is byte-identical: it can only be reddened by a change to the " +
      "writer or the normalizer it wraps, never by a content PR, so it is the SELF_TEST shape, " +
      "preflight-only by design. The --check sibling is the COVERED id 'node-page-footers' freshness " +
      "gate, advisory on a PR and blocking on main. Separate legs of one script, not argument drift.",
  }],
  ["node scripts/gen-prompts-page.mjs --selftest", {
    sibling: "node scripts/gen-prompts-page.mjs --check",
    decided: "2026-09-24 (PROMPTS-BORROW-LABELS-1)",
    why:
      "The --selftest leg is the generator's in-memory RED-mutation + GREEN-control battery over its " +
      "own validate() (the --check assertions, the one-state-per-chain-row checks, and the " +
      "rendered-copy hallmark battery): it can only be reddened by a change to the generator itself, " +
      "never by a content PR, so it is the SELF_TEST shape — preflight-only by design. The --check " +
      "sibling is unchanged: the COVERED id 'prompts-page' freshness gate, advisory on a PR and " +
      "blocking on main. Deliberately separate legs of one script, not argument drift.",
  }],
  ["python scripts/verify_repo.py --changed ${changedRef}", {
    sibling: "python scripts/verify_repo.py",
    decided: "2026-09-23 (SITEMAP-DEPLOY-SPLIT-1)",
    why:
      "The --changed form is preflight's LOCAL incremental scope of the SAME deploy gate (CI never " +
      "passes --changed; preflight.mjs:201). Locally GITHUB_EVENT_NAME is absent, so the sitemap leg " +
      "is HARD there by the whitelist-of-PR-proofs — the expected-red attestation path covers a " +
      "deliberate local push of a page-adding branch. Same script, same leg, scope argument only — " +
      "not argument drift.",
  }],
  ["node scripts/assemble-chaingraph.mjs --out \"${SCRATCH}/chaingraph/chaingraph.json\"", {
    sibling: "node scripts/assemble-chaingraph.mjs --check",
    decided: "2026-09-06 (merge-group hard-gates row)",
    why:
      "The --out invocation in land-verify.yml / scripts-verify.yml / html-verify.yml's merge_group-only " +
      "'Ephemeral derived tree' step is a SCRATCH ASSEMBLY, not a gate: it writes the assembled monolith " +
      "unconditionally into $RUNNER_TEMP (never the checkout) so the shared-derived-artifact gates can be " +
      "HARD on the speculative merge result. The gate leg (--check, advisory via advisoryGates()) is " +
      "unchanged and keeps its own call sites. Deliberately separate legs of one script, not argument drift.",
  }],
  ["node scripts/check-nav-reachability.mjs", {
    sibling: "node scripts/check-nav-reachability.mjs --baseline-check",
    decided: "2026-08-16 (NAV-ISLAND-1), recorded here 2026-08-23",
    why:
      "Two legs of one script, opposite statuses ON PURPOSE. The bare invocation is the NEW-ISLAND " +
      "check: hard in every context, because an unlinked page is a CONTENT defect the PR itself must " +
      "fix and the main-side regen cannot repair it (PR #1309 shipped integrator-profile.html unlinked " +
      "and green while this leg was advisory). --baseline-check is the SHARED-DERIVED-ARTIFACT " +
      "freshness leg over nav-island-baseline.json, which a PR branch must NOT regenerate (SO #35), so " +
      "that one is split via run-gate.mjs. Both legs are invoked identically in preflight.mjs and " +
      "html-verify.yml, so neither leg diverges — this entry exists to prove the pairing was examined.",
  }],
  ["node scripts/gen-webmcp-registrations.mjs --check", {
    sibling: "node scripts/gen-webmcp-registrations.mjs --manifest --check",
    decided: "2026-09-05 (WEBMCP-MANIFEST-1)",
    why:
      "WEBMCP-MANIFEST-1 added a SECOND advisory gate leg to this script (the /.well-known/webmcp.json " +
      "directory-manifest freshness check, derived-artifacts.mjs COVERED id 'webmcp-manifest'). The page-" +
      "registration freshness leg (--check) predates it and is a HARD content gate at every call site: " +
      "a hand-edited generated registration block is a defect the PR itself must fix, the main-side regen " +
      "cannot repair it. Deliberately separate legs of one script, not argument drift.",
  }],
  ["node scripts/gen-webmcp-registrations.mjs --self-test", {
    sibling: "node scripts/gen-webmcp-registrations.mjs --manifest --check",
    decided: "2026-09-05 (WEBMCP-MANIFEST-1)",
    why:
      "Same script as the advisory 'webmcp-manifest' COVERED gate, different leg entirely: the " +
      "generator-controls self-test (fixture repo, RED+GREEN mutation proofs) is hard at every call " +
      "site per GATE-SELFTEST-META-1/SO #40b. Not an argument drift of the manifest freshness gate.",
  }],
  ["node scripts/gen-manifest-examples.mjs --self-test", {
    sibling: "node scripts/gen-manifest-examples.mjs --check",
    decided: "2026-09-19 (MANIFEST-EXAMPLES-ANNOTATIONS-1)",
    why:
      "Same script as the advisory 'manifest-examples' COVERED gate, different leg entirely: the " +
      "generator-controls self-test (fixture-copy/mutation RED+GREEN proofs) is hard at every call " +
      "site per GATE-SELFTEST-META-1/SO #40b. Not an argument drift of the freshness gate.",
  }],
  ["node scripts/gen-rss.mjs --self-test", {
    sibling: "node scripts/gen-rss.mjs --check",
    decided: "2026-09-22 (FEED-TWINS-1)",
    why:
      "Same script as the advisory 'rss' COVERED gate, different leg entirely: the feed " +
      "generator-controls self-test (staleness RED/GREEN, XML-escaping, RFC 822 table, tag-glob " +
      "filter) is hard at every call site per GATE-SELFTEST-META-1/SO #40b. Not an argument drift " +
      "of the rss.xml freshness gate.",
  }],
]);

// advisoryGates() entries invoked at ZERO call sites. An uncalled gate is not
// consistent, it is absent (SO #34c) — so it must be named here, never inferred.
const NO_CALL_SITE = new Map([
  ["node scripts/sync-stats.mjs", {
    found: "2026-08-23 by WORKFLOW-GATE-PARITY-ASSERT-1's census.",
    why:
      "REPORTED, NOT RESOLVED — wiring it would be adding a gate, which is outside this row's fence. " +
      "derived-artifacts.mjs COVERED id 'stats' declares this command as its `gate:`, and " +
      "repo/CLAUDE.md's Wave Completion Checklist item 7 tells a session to run it before commit, but " +
      "NO call site invokes it: not scripts/preflight.mjs's GATES array, not any workflow. Its regen " +
      "half (`node scripts/sync-stats.mjs --fix`) IS wired into derived-artifacts-regen.yml, so on " +
      "main the drift is repaired silently and unmeasured, and nothing anywhere reports it. Wiring it " +
      "into preflight is a hard-gate decision (L2-HARDLEG-BLOCKING-1's scope), so this row declares it " +
      "and states it rather than changing coverage.",
  }],
]);

// Softening mechanisms other than run-gate.mjs, inside a BLOCKING workflow.
// Currently empty and that is a measured fact, not an assumption: no blocking
// workflow carries continue-on-error / `|| true` / `set +e` on a gate step
// today. A new one must be declared here or this gate goes red — otherwise a
// third status mechanism could appear that the model above cannot see (hole (e)).
const DECLARED_SOFTENERS = new Map([
  // deploy-to-dreamhost.yml's "Attest deploy provenance" step is advisory BY
  // DESIGN: the deploy is load-bearing, and a fresh Sigstore/attestations-API
  // integration must never block shipping while it accrues a green history.
  // continue-on-error is the only soft-fail mechanism a `uses:` action step
  // has; it is not a node gate, so run-gate.mjs cannot express it. Promotion
  // criterion (stated on the step itself): after 10 consecutive post-merge
  // deploy runs with the step succeeding, remove this entry together with the
  // step's continue-on-error. The key carries a LINE NUMBER: any edit above
  // that line must refresh the key (a stale key fails this checker by design
  // and points here).
  // KERNEL-OUTPUT-READER-1 moved this from :762 to :763 — the shape-reader gate added one line
  // to the kernel-gates `run:` block above it. DEPLOY-AFTER-REGEN-1 moved it from :763 to :888 —
  // the workflow_run trigger block, the supersede entry `if:`, the DEPLOY_SHA checkout refs and
  // the SSH/rsync retry steps all sit above the attest step. COMPUTE-PROOF-ANY-PUBLISHED-VECTOR-1
  // moved it from :888 to :889 — one new `node compute-proof-vector-match.test.mjs` line landed in
  // the kernel-gates `run:` block above it. The declaration is line-pinned by design.
  // MCPCARD-SCHEMA-1 (2026-09-21) moved it :889 → :890 — one new
  // `node scripts/check-server-card-schema.mjs` line in the gate `run:` block above it; same pin-move.
  // The WebMCP api-surface sweep row (2026-09-24) moved it :890 → :895 — the
  // bare-alias gate + its self-test (two `node` lines and three `#` comment
  // lines) landed in the same gate `run:` block above the attest step; same pin-move.
  // WEBMCP-FEEDBACK-SCHEMA-1 (2026-09-24) moved it :895 → :901 — the
  // agent-feedback twin/descriptor gate + its self-test (two `node` lines and
  // four `#` comment lines) landed in the same gate `run:` block above the
  // attest step; same pin-move.
  // HASH-PROTO-DEPTH-GUARD-1 (2026-09-25) moved it :901 → :902 — one new
  // `node chaingraph/kernels/_hash.test.mjs` line in the same gate `run:` block
  // above the attest step; same pin-move.
  // JCS-RFC8785-VECTORS-1 (2026-09-28) moved it :902 → :904 — the RFC 8785
  // vectors gate + its red-proof self-test (two `node` lines) landed in the
  // same gate `run:` block above the attest step; same pin-move.
  // SCITT-SELFTEST-WIRE-1 (2026-09-28) + QUERYSTRING-PRIVACY-1 (2026-09-28)
  // combined pin-move :904 → :914 — the SCITT exporter selftest (one `node`
  // line + four `#` comment lines) and the query-string privacy gate + its
  // --self-test (two `node` lines + three `#` comment lines) landed in the SAME
  // `run:` block above the attest step; each row alone measured :909, the two
  // together shift it to :914.
  // FACT-STAMPS-PILOT-1 (2026-09-29) moved it :914 → :922 — the fact-stamp
  // sentinel-region gate (one step: a `#`-commented `node
  // scripts/gen-fact-stamps.mjs --check`) landed as a new step in the preflight
  // job above the attest step; same pin-move.
  // MAIN-REGEN-SERVED-EGRESS-MANIFESTFIX-1 (2026-10-04) moved it :922 → :923 —
  // the deploy manifest find gained a `! -path '*/scripts/*'` exclusion line
  // above the attest step; same pin-move.
  // AUD-CGCANON-TWIN-GATE-1 (2026-10-10) moved it :923 → :925 — the hash
  // hard-gate job gained the cgCanon twin-parity lint + its --self-test
  // (two lines) above the attest step; same pin-move.
  // SIGSTORE-BUNDLE-V03-EXPORT-4 (2026-10-24) moved it :925 → :964 — the new
  // "Attest receipt-bundle index" Sigstore step (one `uses:` step with its
  // comment block) landed between the deploy-manifest build and the dry-run
  // rsync, ABOVE the attest step; same pin-move. That same edit added the
  // second continue-on-error entry below.
  // SIGSTORE-BUNDLE-V03-EXPORT-5 (2026-10-25) moved it :964 → :1018 — the
  // subjects-derivation and bundle-copy steps (RULINGS ⚖ 2026-10-24T23:0xZ
  // fix) landed between the receipt attest step and the dry-run rsync, ABOVE
  // this attest step; same pin-move.
  // SIGSTORE-BUNDLE-V03-EXPORT-8 (2026-10-26) moved it :1018 → :1024 — six
  // ordering-comment lines added inside the receipt block above; same pin-move.
  // CHANGELOG-DEPLOY-INCLUDE-1 (2026-10-31) moved it :1024 → :1026 — two
  // --include lines added to the dry-run rsync above; same pin-move.
  ["deploy-to-dreamhost.yml:continue-on-error:1045",
   "attest step is advisory-first by design; promotion criterion on the step"],
  // SIGSTORE-BUNDLE-V03-EXPORT-4 (2026-10-24): the receipt-bundle index
  // attest step (continue-on-error at :829) is advisory-first for the SAME
  // reason as the deploy-provenance attest step: the deploy is load-bearing,
  // and a Sigstore/API outage must not red the deploy or skip the Cloudflare
  // purge + smoke steps that follow rsync. One keyless v0.3 bundle over the
  // published receipt bundles is written to
  // chaingraph/receipt-bundles/index.sigstore.json and shipped by the single
  // rsync. Same promotion criterion: after 10 consecutive post-merge deploy
  // runs with the step succeeding, remove this entry together with the
  // step's continue-on-error.
  // SIGSTORE-BUNDLE-V03-EXPORT-5 (2026-10-25) moved it :829 → :857 — the
  // subjects-derivation step (id: attest_subjects) landed between the deploy
  // manifest build and this step; same pin-move.
  // SIGSTORE-BUNDLE-V03-EXPORT-8 (2026-10-26) moved it :857 → :781 — the
  // three receipt steps moved as one block to sit immediately above the
  // deploy-manifest build, so index.sigstore.json ships LISTED in
  // deploy-checksums.txt; same pin-move.
  ["deploy-to-dreamhost.yml:continue-on-error:798",
   "receipt-bundle index attest step is advisory-first by design; a Sigstore outage must not red the deploy or skip CF purge + smoke; promotion criterion on the step"],
  // SIGSTORE-BUNDLE-V03-EXPORT-5 (2026-10-25): the receipt-bundle subjects
  // step (id: attest_subjects, continue-on-error at :812) is advisory-first
  // for the same reason as the attest step it feeds: the deploy is
  // load-bearing, and a red derivation (index shape drift) must not red the
  // deploy — the attest step then reads an empty subject-path and also
  // soft-fails, and the copy step warns. Pure node, no network. Same
  // promotion criterion: after 10 consecutive post-merge deploy runs with
  // the step succeeding, remove this entry together with the step's
  // continue-on-error.
  // SIGSTORE-BUNDLE-V03-EXPORT-8 (2026-10-26) moved it :812 → :736 — the
  // three receipt steps moved as one block to sit immediately above the
  // deploy-manifest build; same pin-move.
  ["deploy-to-dreamhost.yml:continue-on-error:753",
   "receipt-bundle subjects step is advisory-first by design; a red index-shape derivation must not red the deploy; promotion criterion on the step"],
  // SIGSTORE-BUNDLE-V03-EXPORT-5 (2026-10-25): the receipt-bundle copy step
  // (id: copy_sigstore_bundle, continue-on-error at :876) is advisory-first
  // for the same reason: it only SHIPS the advisory bundle
  // (chaingraph/receipt-bundles/index.sigstore.json, from the attest step's
  // bundle-path output — the pinned action v4.2.2 exposes no bundle
  // destination input), and a copy failure must not red the deploy or skip
  // the CF purge + smoke steps. Same promotion criterion: after 10
  // consecutive post-merge deploy runs with the step succeeding, remove this
  // entry together with the step's continue-on-error.
  // SIGSTORE-BUNDLE-V03-EXPORT-8 (2026-10-26) moved it :876 → :806 — the
  // three receipt steps moved as one block to sit immediately above the
  // deploy-manifest build; same pin-move.
  ["deploy-to-dreamhost.yml:continue-on-error:823",
   "receipt-bundle copy step is advisory-first by design; a copy failure must not red the deploy; promotion criterion on the step"],

  // MAIN-GATES-AFTER-REGEN-1 (2026-10-08) moved it :109 → :146 — the
  // unwired-gates.yml `on:` block swapped `push: main` for `workflow_run`
  // (trigger comment), the workflow gained a workflow-level GATE_SHA env
  // block plus the gates job's success/currency `if:` above the step, and
  // the trigger comment was reflowed to keep the public file free of
  // internal-governance row ids (check-internal-lang-leak's bare-wu-id
  // class); same pin-move, no gate step below the trigger changed.
  // WORKFLOW-STEP-USES-LINT-1 (2026-10-15) moved it :146 -> :147 — the
  // step-uses lint gate landed as one array line in the measured-green
  // gates loop above the surface-parity step; same pin-move.
  // 2026-10-28 moved it :147 -> :153 — fetch-depth: 0 added to the checkout
  // step above the surface-parity step (the changelog gate fail-closes on
  // shallow PR merge-ref checkouts); same pin-move.
  // OCG-S29-GATE-ROW-1 (2026-11-28) moved it :153 -> :154 — one array line
  // (chaingraph/standard/twin-execution.test.mjs) in the measured-green gates
  // loop above the surface-parity step; same pin-move.
  ["unwired-gates.yml:continue-on-error:154",
   "surface-parity step is REPORT MODE by design — red on main (171/624 divergent); " +
   "continue-on-error is deliberate so the job surfaces drift without blocking. " +
   "Promotion to blocking removes this entry together with the continue-on-error."],
]);

// ── extraction helpers (pure; the .test.mjs drives these directly) ────────────

/** Whitespace-normalise a shell command and canonicalise path separators. */
export function normalizeCmd(s) {
  return String(s).trim().replace(/\s+/g, " ").replace(/\\/g, "/");
}

/** The script path a `node …` / `python …` command invokes, or null. */
export function scriptOf(cmd) {
  const m = normalizeCmd(cmd).match(/^(?:node|python)\s+(\S+\.(?:mjs|js|py))(?:\s|$)/);
  return m ? m[1] : null;
}

/** Peel a `node scripts/run-gate.mjs <cmd>` wrapper. */
export function unwrapRunGate(cmd) {
  const n = normalizeCmd(cmd);
  const m = n.match(/^node\s+(?:\.\/)?scripts\/run-gate\.mjs\s+(.+)$/);
  return m ? { wrapped: true, inner: normalizeCmd(m[1]) } : { wrapped: false, inner: n };
}

/**
 * Can this workflow ever run in a PR / merge-queue context?
 * ⚠ FAILS CLOSED, mirroring derived-artifacts.mjs's isMainContext(): an `on:`
 * block we cannot parse returns true, so an unreadable workflow is COMPARED
 * rather than skipped. Being excused from the comparison is the privilege here,
 * and it has to be affirmatively earned.
 */
export function prReachable(text) {
  const lines = String(text).split(/\r?\n/);
  const start = lines.findIndex((l) => /^on:/.test(l));
  if (start === -1) return { value: true, reason: "no `on:` block found — failing closed" };
  const keys = [];
  for (let i = start + 1; i < lines.length; i++) {
    const line = lines[i];
    if (!line.trim() || /^\s*#/.test(line)) continue;
    if (/^\S/.test(line)) break;                       // dedent to column 0 → out of `on:`
    const m = line.match(/^ {2}([a-z_]+):/);           // a top-level trigger key
    if (m) keys.push(m[1]);
  }
  if (!keys.length) return { value: true, reason: "`on:` block parsed to zero triggers — failing closed" };
  const pr = keys.filter((k) => ["pull_request", "pull_request_target", "merge_group", "workflow_call"].includes(k));
  return pr.length
    ? { value: true, reason: `triggers: ${pr.join(", ")}` }
    : { value: false, reason: `main-only triggers: ${keys.join(", ")}` };
}

/**
 * Every shell command line inside a `run:` step, with its 1-based line number.
 * ⚠ Deliberately NOT a whole-file regex: the file is full of `# Fix: node
 * scripts/gen-chain-index.mjs` remediation hints inside comments, and counting
 * those as invocations would invent call sites that do not exist.
 */
export function workflowCommands(text) {
  const lines = String(text).split(/\r?\n/);
  const out = [];
  let inBlock = false;
  let blockIndent = 0;
  const push = (raw, lineNo) => {
    for (const piece of String(raw).split("&&")) {
      const c = normalizeCmd(piece);
      if (c) out.push({ line: lineNo, command: c });
    }
  };
  lines.forEach((ln, idx) => {
    const inline = ln.match(/^(\s*)(?:-\s+)?run:\s*(\|[-+]?|>[-+]?)?\s*(.*)$/);
    if (inline) {
      inBlock = Boolean(inline[2]);
      blockIndent = inline[1].length;
      if (inline[3]) push(inline[3], idx + 1);
      return;
    }
    if (!inBlock) return;
    if (!ln.trim()) return;
    if (ln.match(/^(\s*)/)[1].length <= blockIndent) { inBlock = false; return; }
    if (/^\s*#/.test(ln)) return;
    push(ln, idx + 1);
  });
  return out;
}

/**
 * Command strings from preflight.mjs's GATES array literal, with line numbers.
 * Same extraction technique as check-generator-coverage.mjs — comment lines are
 * BLANKED (not removed) so line numbers survive, then every fully-quoted string
 * inside `const GATES = [ … ];` that starts `node `/`python ` is a command. A
 * commented-out GATES row is not an execution and must not count.
 */
export function preflightCommands(src) {
  const blanked = String(src).split("\n").map((l) => (/^\s*\/\//.test(l) ? "" : l)).join("\n");
  const m = blanked.match(/const GATES = \[([\s\S]*?)\n\];/);
  if (!m) return { commands: new Map(), found: false };
  const offset = m.index + m[0].indexOf(m[1]);
  const commands = new Map();
  const quoted = /'([^']*)'|"([^"]*)"|`([^`]*)`/g;
  let q;
  while ((q = quoted.exec(m[1]))) {
    const content = q[1] ?? q[2] ?? q[3] ?? "";
    if (!/^(node|python)\s+/.test(content)) continue;
    const cmd = normalizeCmd(content);
    const line = blanked.slice(0, offset + q.index).split("\n").length;
    if (!commands.has(cmd)) commands.set(cmd, []);
    commands.get(cmd).push(line);
  }
  return { commands, found: true };
}

/** `continue-on-error` / `|| true` / `set +e` on a gate step — the unmodelled softeners. */
export function softeners(text) {
  const out = [];
  String(text).split(/\r?\n/).forEach((ln, idx) => {
    if (/^\s*#/.test(ln)) return;
    if (/^\s*continue-on-error:\s*true\s*$/.test(ln)) {
      out.push({ line: idx + 1, kind: "continue-on-error", text: ln.trim() });
      return;
    }
    if (!/\b(node|python)\s+\S+\.(mjs|js|py)\b/.test(ln)) return;
    if (/\|\|\s*(true|:)\s*$/.test(ln)) out.push({ line: idx + 1, kind: "|| true", text: ln.trim() });
    else if (/(^|\s)set\s+\+e(\s|$)/.test(ln)) out.push({ line: idx + 1, kind: "set +e", text: ln.trim() });
  });
  return out;
}

// ── the axis-2 assertion ──────────────────────────────────────────────────────

/**
 * Build every call site's status for every command, then compare.
 *
 * @param {object} input
 * @param {Set<string>} input.advisory  advisoryGates() — the SSOT preflight uses
 * @param {Map<string,string[]>} input.preflight  command -> line numbers
 * @param {Array<{file:string,text:string,blocking:boolean}>} input.workflows
 * @param {object} [opts]
 * @param {boolean} [opts.useDeclarations=true]
 */
export function statusParity(input, opts = {}) {
  const useDeclarations = opts.useDeclarations !== false;
  const declared = useDeclarations ? (opts.declarations ?? DECLARED_DIVERGENCES) : new Map();
  const distinctLegs = opts.distinctLegs ?? DISTINCT_LEGS;
  const noCallSite = opts.noCallSite ?? NO_CALL_SITE;
  const declaredSofteners = opts.softeners ?? DECLARED_SOFTENERS;

  const advisory = input.advisory;
  const advisoryScripts = new Set([...advisory].map((c) => basename(scriptOf(c) || "")).filter(Boolean));

  /** command -> [{site, file, line, status, prContext}] */
  const sites = new Map();
  const add = (cmd, rec) => {
    if (!sites.has(cmd)) sites.set(cmd, []);
    sites.get(cmd).push(rec);
  };

  for (const [cmd, lineNos] of input.preflight) {
    for (const line of lineNos) {
      add(cmd, {
        site: PREFLIGHT_SITE, file: PREFLIGHT_SITE, line,
        status: advisory.has(cmd) ? SPLIT : HARD,
        prContext: true,   // the pre-push hook runs on a feature branch, and scripts-verify.yml runs it on PRs
        prReason: "pre-push hook on a feature branch + scripts-verify.yml on pull_request",
      });
    }
  }

  const problems = [];
  const usedDeclarations = new Set();
  const usedSofteners = new Set();
  const softenerFindings = [];

  for (const wf of input.workflows) {
    if (!wf.blocking) continue;
    const reach = prReachable(wf.text);
    for (const { line, command } of workflowCommands(wf.text)) {
      const { wrapped, inner } = unwrapRunGate(command);
      if (!scriptOf(inner)) continue;
      if (wrapped && !advisory.has(inner)) {
        problems.push({
          kind: "wrapped-not-advisory",
          detail: `${wf.file}:${line} wraps \`${inner}\` in run-gate.mjs, but that command is NOT in ` +
                  `advisoryGates(). run-gate.mjs's advisory branch can therefore never fire: the step ` +
                  `READS as a split and BEHAVES as blocking.`,
        });
      }
      add(inner, {
        site: wf.file, file: `.github/workflows/${wf.file}`, line,
        status: wrapped ? SPLIT : HARD,
        prContext: reach.value,
        prReason: reach.reason,
      });
    }
    for (const s of softeners(wf.text)) {
      const key = `${wf.file}:${s.kind}:${s.line}`;
      softenerFindings.push({ ...s, file: wf.file, key });
      if (declaredSofteners.has(key)) usedSofteners.add(key);
      else problems.push({
        kind: "undeclared-softener",
        detail: `${wf.file}:${s.line} softens a gate step by \`${s.kind}\` — a status mechanism outside ` +
                `run-gate.mjs. Declare it in DECLARED_SOFTENERS (key \`${key}\`) or remove it.`,
      });
    }
  }

  // ── divergence: two PR-reachable call sites of the SAME command disagreeing ──
  const census = { consistent: [], mainOnly: [], declared: [], undeclared: [], preflightOnly: [], uncalled: [] };
  for (const [cmd, recs] of sites) {
    const prRecs = recs.filter((r) => r.prContext);
    const statuses = new Set(prRecs.map((r) => r.status));
    if (statuses.size <= 1) continue;
    // Every PR-reachable site that disagrees with preflight (or, if preflight has
    // no entry, with the first site) needs its own declaration.
    const baseline = prRecs.find((r) => r.site === PREFLIGHT_SITE) ?? prRecs[0];
    for (const r of prRecs) {
      if (r.site === baseline.site && r.line === baseline.line) continue;
      if (r.status === baseline.status) continue;
      const key = `${r.site} :: ${cmd}`;
      const d = declared.get(key);
      if (d) {
        usedDeclarations.add(key);
        if (d.ci !== r.status || (baseline.site === PREFLIGHT_SITE && d.preflight !== baseline.status)) {
          problems.push({
            kind: "declaration-mismatch",
            detail: `declaration \`${key}\` records ci=${d.ci}/preflight=${d.preflight}, but the tree ` +
                    `measures ${r.site}=${r.status} / ${baseline.site}=${baseline.status}. The statuses ` +
                    `moved under the declaration — re-decide, don't re-word.`,
          });
        }
      } else {
        problems.push({
          kind: "undeclared-divergence",
          detail: `\`${cmd}\`\n      ${baseline.file}:${baseline.line} → ${baseline.status}\n` +
                  `      ${r.file}:${r.line} → ${r.status}\n` +
                  `      Both reachable in a PR/merge_group context, so the SAME commit gets two ` +
                  `verdicts. Wrap it in \`node scripts/run-gate.mjs\` to align, or DECLARE the ` +
                  `divergence with key:\n        "${key}"`,
        });
      }
    }
  }

  // ── stale declarations ──────────────────────────────────────────────────────
  for (const key of declared.keys()) {
    if (!usedDeclarations.has(key)) {
      problems.push({
        kind: "stale-declaration",
        detail: `declaration \`${key}\` matched no live divergence. Either the call site changed or the ` +
                `statuses now agree — delete the declaration. An exemption may not outlive its reason.`,
      });
    }
  }
  for (const key of declaredSofteners.keys()) {
    if (!usedSofteners.has(key)) {
      problems.push({ kind: "stale-declaration", detail: `DECLARED_SOFTENERS key \`${key}\` matched nothing — delete it.` });
    }
  }

  // ── hole (d): argument drift on an advisory gate's script ───────────────────
  const usedLegs = new Set();
  for (const [cmd] of sites) {
    const s = scriptOf(cmd);
    if (!s) continue;
    if (!advisoryScripts.has(basename(s))) continue;
    if (advisory.has(cmd)) continue;
    if (distinctLegs.has(cmd)) { usedLegs.add(cmd); continue; }
    const siblings = [...advisory].filter((a) => basename(scriptOf(a) || "") === basename(s));
    problems.push({
      kind: "argument-drift",
      detail: `\`${cmd}\` invokes an advisory gate's script but is not itself an advisory gate command ` +
              `(advisoryGates() has: ${siblings.map((x) => `\`${x}\``).join(", ")}). Exact-string ` +
              `comparison would treat it as an unrelated command and measure NOTHING. If it is a ` +
              `deliberately separate leg, declare it in DISTINCT_LEGS; if it is argument drift, fix it.`,
    });
  }
  for (const cmd of distinctLegs.keys()) {
    if (!usedLegs.has(cmd)) {
      problems.push({ kind: "stale-declaration", detail: `DISTINCT_LEGS entry \`${cmd}\` matched no call site — delete it.` });
    }
  }

  // ── hole (c) + (f): census + accounting over EVERY advisory gate ────────────
  const usedNoCallSite = new Set();
  for (const cmd of advisory) {
    const recs = sites.get(cmd) ?? [];
    if (!recs.length) {
      census.uncalled.push({ cmd });
      if (noCallSite.has(cmd)) usedNoCallSite.add(cmd);
      else problems.push({
        kind: "uncalled-advisory-gate",
        detail: `\`${cmd}\` is declared advisory in derived-artifacts.mjs but is invoked at NO call ` +
                `site — not preflight.mjs's GATES, not any blocking workflow. An uncalled gate is ` +
                `ABSENT, not consistent (SO #34c). Wire it, or declare it in NO_CALL_SITE.`,
      });
      continue;
    }
    const wfRecs = recs.filter((r) => r.site !== PREFLIGHT_SITE);
    const prWf = wfRecs.filter((r) => r.prContext);
    if (!wfRecs.length) { census.preflightOnly.push({ cmd, recs }); continue; }
    if (!prWf.length) { census.mainOnly.push({ cmd, recs }); continue; }
    const anyDeclared = prWf.some((r) => declared.has(`${r.site} :: ${cmd}`));
    const anyUndeclared = problems.some((p) => p.kind === "undeclared-divergence" && p.detail.includes(`\`${cmd}\``));
    if (anyUndeclared) census.undeclared.push({ cmd, recs });
    else if (anyDeclared) census.declared.push({ cmd, recs });
    else census.consistent.push({ cmd, recs });
  }
  for (const cmd of noCallSite.keys()) {
    if (!usedNoCallSite.has(cmd)) {
      problems.push({ kind: "stale-declaration", detail: `NO_CALL_SITE entry \`${cmd}\` now has a call site — delete it.` });
    }
  }

  const bucketed = census.consistent.length + census.mainOnly.length + census.declared.length
    + census.undeclared.length + census.preflightOnly.length + census.uncalled.length;
  if (bucketed !== advisory.size) {
    problems.push({
      kind: "accounting",
      detail: `census accounting FAILED CLOSED: ${bucketed} bucketed vs ${advisory.size} advisory gates. ` +
              `An uncategorised gate means this checker measured something it cannot describe.`,
    });
  }

  return { problems, census, sites, softenerFindings, bucketed, total: advisory.size };
}

// ── the axis-3 assertion (REVERSE PRESENCE) ───────────────────────────────────

/**
 * Every `node <script>` gate preflight.mjs runs that NO blocking workflow runs.
 *
 * Deliberately keyed on script BASENAME, not on the full command string: axis 3
 * asks whether CI runs this gate AT ALL. `foo.mjs --check` in preflight and
 * `foo.mjs --check --strict` in a workflow means CI does run foo.mjs, and the
 * argument-drift question between them is axis 2's (DISTINCT_LEGS), not this
 * one's. Keying on the command string here would report a gate as UNWIRED
 * because an argument differed — a false positive that would train sessions to
 * allowlist their way out of a real signal.
 *
 * @param {object} input
 * @param {Map<string,string[]>} input.preflight  command -> line numbers (preflightCommands)
 * @param {Array<{file:string,text:string,blocking:boolean}>} input.workflows  ALL tracked workflows
 * @param {object} [opts]
 * @param {boolean} [opts.useAllowlist=true]
 * @param {Map<string,string>} [opts.allowlist]
 */
export function reversePresence(input, opts = {}) {
  const useAllowlist = opts.useAllowlist !== false;
  const allowlist = useAllowlist ? (opts.allowlist ?? PREFLIGHT_ONLY) : new Map();

  const problems = [];
  const census = { wired: [], allowlisted: [], undeclared: [], outOfScope: [] };

  // preflight's gate scripts, basename -> the command strings that invoke them.
  //
  // SCOPE, and it is NARROWER than what preflight runs: node gates only, matching
  // this file's stated scope for axes 1–2. Non-node preflight gates (today:
  // `python scripts/check-workflow-yaml.py`) are the SAME hole in principle —
  // preflight runs them, no workflow does — but widening axis 3's scope past the
  // file's declared one is a decision, not a side effect. They are COUNTED and
  // NAMED in the census instead of dropped, so the exclusion is visible rather
  // than silent (SO #34c: a skipped case must not look like a clean one).
  const pfScripts = new Map();
  for (const [cmd] of input.preflight) {
    const s = scriptOf(cmd);
    if (!s) continue;
    if (!/^node\s/.test(cmd)) { census.outOfScope.push({ cmd, script: basename(s) }); continue; }
    const b = basename(s);
    if (!pfScripts.has(b)) pfScripts.set(b, []);
    pfScripts.get(b).push(cmd);
  }

  // hole (g): an empty reverse set means axis 3 compared NOTHING. Fail closed —
  // "every preflight gate is wired" and "we found no preflight gates" print the
  // same green, and only one of them is true.
  if (pfScripts.size === 0) {
    problems.push({
      kind: "reverse-empty",
      detail: "axis 3 extracted ZERO node gate scripts from scripts/preflight.mjs's GATES array. " +
              "That is indistinguishable from a clean result and must not read as one (SO #34c). " +
              "Failing closed rather than asserting reverse parity over an empty set.",
    });
    return { problems, census, pfScripts };
  }

  // where each script is invoked, split by whether the workflow gates a merge
  const inBlocking = new Map();   // basename -> [{file, line}]
  const inNonBlocking = new Map();
  for (const wf of input.workflows) {
    const target = wf.blocking ? inBlocking : inNonBlocking;
    for (const { line, command } of workflowCommands(wf.text)) {
      const { inner } = unwrapRunGate(command);
      const s = scriptOf(inner);
      if (!s) continue;
      const b = basename(s);
      if (!target.has(b)) target.set(b, []);
      target.get(b).push({ file: wf.file, line });
    }
  }

  const usedAllowlist = new Set();
  for (const [script, cmds] of pfScripts) {
    if (inBlocking.has(script)) { census.wired.push({ script, sites: inBlocking.get(script) }); continue; }

    // hole (h): named ONLY in a scheduled/post-merge workflow is NOT wired.
    const nb = inNonBlocking.get(script) ?? null;
    const entry = { script, cmds, nonBlocking: nb };

    if (allowlist.has(script)) {
      usedAllowlist.add(script);
      census.allowlisted.push({ ...entry, reason: allowlist.get(script) });
      continue;
    }
    census.undeclared.push(entry);
    problems.push({
      kind: "unwired-preflight-gate",
      detail: `\`${script}\` runs in scripts/preflight.mjs (${cmds.map((c) => `\`${c}\``).join(", ")}) but in NO ` +
              `blocking workflow` +
              (nb ? `. It appears in ${nb.map((r) => `${r.file}:${r.line}`).join(", ")}, which gates no merge — ` +
                    `being named in a scheduled or post-merge workflow is not CI enforcement` : "") +
              `. "Green preflight ⇒ green CI" says nothing about the converse: CI would not independently ` +
              `catch this. Wire it into a blocking workflow, or declare it in PREFLIGHT_ONLY with the reason ` +
              `it is preflight-only.`,
    });
  }

  for (const script of allowlist.keys()) {
    if (usedAllowlist.has(script)) continue;
    problems.push({
      kind: "stale-declaration",
      detail: `PREFLIGHT_ONLY entry \`${script}\` matched nothing — it is either now wired into a blocking ` +
              `workflow, or no longer a preflight gate. Delete it. An exemption may not outlive its reason.`,
    });
  }

  return { problems, census, pfScripts };
}

// ── AXIS 4 — PUSH-ONLY LINTS (MQ-MAIN-LINT-PARITY-1, 2026-11-30) ──────────────
// merge_group runs the FULL sharded `node scripts/preflight.mjs`, and a PR-reachable
// workflow runs in the queue too. A node/python command that a main-side workflow
// (push / workflow_run, no pull_request or merge_group trigger) runs, and that
// neither preflight's GATES nor any PR-reachable workflow runs under the same command,
// is a check that can only first fail AFTER the merge: #2980 merged green, then
// `lint-forbidden-hash` went red on main. Such a command must be listed in PUSH_ONLY
// with the reason it is main-side only (the expensive or live-site ones). A cheap lint
// that is not listed fails here, which forces the choice: add it to preflight GATES
// (merge_group inherits it) or declare it with a reason. Keyed by script basename.
// ⛔ AN ENTRY IS A DECLARATION, NOT A FIX; it changes no gate's wiring.
const MAIN_WRITER = "Main-side single writer or post-merge regen step: it writes or republishes derived artifacts after the merge, so there is no PR-side verdict to mirror. Its freshness verdict reaches the queue through derived-artifacts.mjs --verify under DERIVED_ROOT.";
const PUSH_ONLY = new Map([
  ["gen-openapi.mjs", "deploy-docs.yml's WRITE step (no --check), post-merge docs deploy. Its --check leg is in preflight and deploy-to-dreamhost.yml."],
  ["check-deploy-superseded.mjs", "Classifier for the deploy `supersede` job; always exits 0 (see CI_ONLY)."],
  ["run-proptests.mjs", "deploy-to-dreamhost.yml runs the --base/--head scoped form; preflight's 'Property-testing floor' gate runs the same script in merge_group (full scan, shard suffix), so the lint is not push-only."],
  ["check-served-egress.mjs", "Post-deploy smoke against the LIVE site (see CI_ONLY): nothing to fetch before the deploy exists."],
  ["derived-artifacts.mjs", MAIN_WRITER],
  ["gen-registry-lineage.mjs", MAIN_WRITER],
  ["gen-receipt-bundles.mjs", MAIN_WRITER],
  ["regen-reader-leg.mjs", MAIN_WRITER],
  ["assemble-chaingraph.mjs", "regen workflow's --refusal-status report leg after the writer ran; the --check freshness leg is in preflight."],
  ["scheduled-red-issue.mjs", "Tracking-issue reporter for main-side reds; opens issues, gates nothing."],
  ["check-prepush-attestation.mjs", "Main-side by construction (see NOT_A_GATE prepush-attestation.yml): reads git notes that exist only after a merge."],
  ["ruleset-diff.mjs", "ruleset-apply.yml's post-merge apply step; diffs a live ruleset, nothing exists pre-merge."],
  ["check-hub-autosweep.mjs", "derived-artifacts-regen.yml runs the --main form on the regenerated tree: it reads the hub cards gen-guides-hub-nodes.mjs writes after the merge, so nothing exists pre-merge. The PR-mode form is in preflight GATES (merge_group inherits it)."],
]);

/** Trigger keys under the workflow's top-level `on:` block. */
export function triggerKeys(text) {
  const lines = String(text).split(/\r?\n/);
  const start = lines.findIndex((l) => /^on:/.test(l));
  const keys = [];
  if (start === -1) return keys;
  for (let i = start + 1; i < lines.length; i++) {
    const line = lines[i];
    if (!line.trim() || /^\s*#/.test(line)) continue;
    if (/^\S/.test(line)) break;
    const m = line.match(/^ {2}([a-z_]+):/);
    if (m) keys.push(m[1]);
  }
  return keys;
}

const stripSuffix = (c) => normalizeCmd(c).replace(/ --changed \S+/, "").replace(/ \/$/, "");

/**
 * @param {object} input
 * @param {Map<string,number[]>} input.preflight  command -> line numbers
 * @param {Array<{file:string,text:string}>} input.workflows  every tracked workflow
 * @param {object} [opts]
 * @param {Map<string,string>} [opts.allowlist]
 * @param {boolean} [opts.useAllowlist=true]
 */
export function pushOnlyParity(input, opts = {}) {
  const allowlist = opts.useAllowlist === false ? new Map() : (opts.allowlist ?? PUSH_ONLY);
  const problems = [];
  const census = { covered: [], allowlisted: [], undeclared: [], inline: 0 };
  if (!input.preflight || input.preflight.size === 0) {
    problems.push({ kind: "pushonly-empty", detail: "axis 4 found ZERO preflight gate commands; failing closed rather than asserting parity over an empty set." });
    return { problems, census };
  }
  const covered = new Set([...input.preflight.keys()].map(stripSuffix));
  const mainSide = [];
  for (const wf of input.workflows) {
    if (prReachable(wf.text).value) {
      for (const { command } of workflowCommands(wf.text)) covered.add(stripSuffix(unwrapRunGate(command).inner));
    } else if (triggerKeys(wf.text).some((k) => k === "push" || k === "workflow_run")) {
      mainSide.push(wf);
    }
  }
  const used = new Set();
  for (const wf of mainSide) {
    for (const { line, command } of workflowCommands(wf.text)) {
      const inner = stripSuffix(unwrapRunGate(command).inner);
      const s = scriptOf(inner);
      if (!s) { if (/^node\s+(-e|--input-type)/.test(inner)) census.inline++; continue; }
      const b = basename(s);
      if (covered.has(inner)) { census.covered.push({ cmd: inner, site: `${wf.file}:${line}` }); continue; }
      if (allowlist.has(b)) { used.add(b); census.allowlisted.push({ cmd: inner, site: `${wf.file}:${line}`, reason: allowlist.get(b) }); continue; }
      census.undeclared.push({ cmd: inner, site: `${wf.file}:${line}` });
      problems.push({
        kind: "push-only-gate",
        detail: `\`${inner}\` runs in ${wf.file}:${line} (main-side: push/workflow_run only) but in NEITHER preflight's GATES NOR a PR-reachable workflow, so merge_group never runs it and its first red is on main. ` +
                `Cheap lint: add it to preflight's GATES (merge_group runs the full suite). Expensive, live or writer: declare \`${b}\` in PUSH_ONLY with the reason.`,
      });
    }
  }
  for (const b of allowlist.keys()) {
    if (!used.has(b)) problems.push({ kind: "stale-declaration", detail: `PUSH_ONLY entry \`${b}\` matched no main-side command: delete it, an exemption may not outlive its reason.` });
  }
  return { problems, census };
}

// ── axis 1 (presence), unchanged ──────────────────────────────────────────────

function nodeGates(text) {
  const out = new Set();
  // `node path/to/script.mjs` or `.js`, ignoring flags/args after it.
  const re = /\bnode\s+([\w./\\-]+\.(?:mjs|js))\b/g;
  let m;
  while ((m = re.exec(text))) out.add(basename(m[1]));
  return out;
}

/**
 * Tracked workflow files. `git ls-files`, never a directory walk (SO #52).
 *
 * env: gitEnv() (GIT-ENV-LEAK-SWEEP-1) — this gate runs from preflight, which .githooks/pre-push
 * invokes from inside `git push`, and git exports GIT_DIR to a hook whenever the push comes from a
 * linked worktree (every build session here works in .wt/<row>). GIT_DIR beats `cwd`, so without
 * the scrub this would enumerate the OUTER repository's workflows and check parity against a set
 * of files belonging to a different tree.
 */
function trackedWorkflows() {
  const out = execFileSync("git", ["ls-files", "--", ".github/workflows"], { cwd: ROOT, env: gitEnv(), encoding: "utf8" });
  return out.split("\n").map((l) => l.trim()).filter(Boolean).map((p) => basename(p));
}

async function main() {
  const argv = process.argv.slice(2);
  const showCensus = argv.includes("--census");
  const useDeclarations = !argv.includes("--no-declarations");
  const useAllowlist = !argv.includes("--no-allowlist");

  const problems = [];

  // ── (a)/(b) classification completeness ─────────────────────────────────────
  let tracked;
  try {
    tracked = trackedWorkflows();
  } catch (e) {
    console.error(`✗ workflow gate parity: could not enumerate .github/workflows via git ls-files: ${e.message}`);
    console.error("  Failing closed — an unenumerable workflow set cannot be asserted consistent.");
    process.exit(1);
  }
  const classified = new Set([...BLOCKING_WORKFLOWS, ...NOT_A_GATE.keys()]);
  for (const f of tracked) {
    if (!classified.has(f)) {
      problems.push(`  - UNCLASSIFIED WORKFLOW: ${f}\n      Add it to BLOCKING_WORKFLOWS (it can red a PR or main) or to\n      NOT_A_GATE with the reason it gates no merge. Silence is not a classification.`);
    }
  }
  const trackedSet = new Set(tracked);
  for (const f of classified) {
    if (!trackedSet.has(f)) problems.push(`  - STALE CLASSIFICATION: ${f} is listed here but not tracked under .github/workflows.`);
  }

  // ── axis 1: presence ────────────────────────────────────────────────────────
  const preflightSrc = readFileSync(PREFLIGHT, "utf8");
  const preflight = nodeGates(preflightSrc);
  const workflows = [];
  let totalCi = 0;
  for (const wf of BLOCKING_WORKFLOWS) {
    let text;
    try {
      text = readFileSync(resolve(WF, wf), "utf8");
    } catch {
      problems.push(`  ! workflow not found: ${wf} (update BLOCKING_WORKFLOWS)`);
      continue;
    }
    workflows.push({ file: wf, text, blocking: true });
    for (const g of nodeGates(text)) {
      totalCi++;
      if (!preflight.has(g) && !CI_ONLY.has(g)) {
        problems.push(`  - ${g}  (in ${wf}, not in preflight)`);
      }
    }
  }
  // Axis 3 needs the NON-blocking workflows too — not to credit them as wiring
  // (hole (h) forbids that) but to say so explicitly when a gate is named only
  // there. Silence about a scheduled-workflow mention is how "it runs somewhere"
  // becomes "it is enforced".
  const allWorkflows = [...workflows];
  for (const wf of NOT_A_GATE.keys()) {
    let text;
    try {
      text = readFileSync(resolve(WF, wf), "utf8");
    } catch {
      continue; // a stale NOT_A_GATE entry is already reported by the classification check above
    }
    allWorkflows.push({ file: wf, text, blocking: false });
  }
  const presenceProblems = problems.length;

  // ── axis 2: status ──────────────────────────────────────────────────────────
  const { advisoryGates } = await import("./derived-artifacts.mjs");
  const advisory = new Set([...advisoryGates()].map(normalizeCmd));
  const pf = preflightCommands(preflightSrc);
  if (!pf.found) {
    problems.push("  - could not locate `const GATES = [ … ];` in scripts/preflight.mjs — failing closed rather than reporting parity over an empty local gate set.");
  }
  const r = statusParity(
    { advisory, preflight: pf.commands, workflows },
    { useDeclarations },
  );
  for (const p of r.problems) problems.push(`  - [${p.kind}] ${p.detail}`);
  const statusProblems = problems.length - presenceProblems;

  // ── axis 3: reverse presence ────────────────────────────────────────────────
  const rev = reversePresence(
    { preflight: pf.commands, workflows: allWorkflows },
    { useAllowlist },
  );
  for (const p of rev.problems) problems.push(`  - [${p.kind}] ${p.detail}`);

  // ── axis 4: push-only lints (MQ-MAIN-LINT-PARITY-1) ─────────────────────────
  const po = pushOnlyParity({ preflight: pf.commands, workflows: allWorkflows }, { useAllowlist });
  for (const p of po.problems) problems.push(`  - [${p.kind}] ${p.detail}`);

  // ── census ──────────────────────────────────────────────────────────────────
  const line = (b, label) => `    ${String(b.length).padStart(3)}  ${label}`;
  const censusLines = [
    `  CALL-SITE CENSUS — ${r.total} advisory-on-PR gate commands (derived-artifacts.mjs advisoryGates()):`,
    line(r.census.consistent, "same status at every PR-reachable call site"),
    line(r.census.mainOnly, "raw only in main-only workflows — consistent BY CONSTRUCTION (no shared PR context)"),
    line(r.census.preflightOnly, "invoked by preflight.mjs only — no second call site to disagree"),
    line(r.census.declared, "DIVERGENT, declared"),
    line(r.census.undeclared, "DIVERGENT, UNDECLARED"),
    line(r.census.uncalled, "invoked at NO call site (absent, not consistent)"),
    "",
    `  REVERSE-PRESENCE CENSUS (axis 3) — ${rev.pfScripts.size} distinct node gate scripts in preflight.mjs's GATES:`,
    line(rev.census.wired, "also run by a blocking workflow"),
    line(rev.census.allowlisted, "preflight-only, DECLARED in PREFLIGHT_ONLY"),
    line(rev.census.undeclared, "preflight-only, UNDECLARED"),
    `    ${String(rev.census.outOfScope.length).padStart(3)}  non-node preflight gates, OUT OF SCOPE for axis 3 (named, not dropped): `
      + (rev.census.outOfScope.map((x) => x.script).join(", ") || "none"),
  ];
  if (showCensus) {
    for (const bucket of ["allowlisted", "undeclared"]) {
      const items = rev.census[bucket];
      if (!items.length) continue;
      censusLines.push(`\n  ── axis 3 / ${bucket} (${items.length}) ──`);
      for (const it of items) {
        censusLines.push(`    ${it.script}${it.nonBlocking ? `   [named only in non-blocking: ${it.nonBlocking.map((x) => x.file).join(", ")}]` : ""}`);
      }
    }
  }
  if (showCensus) {
    for (const bucket of ["consistent", "mainOnly", "preflightOnly", "declared", "undeclared", "uncalled"]) {
      const items = r.census[bucket];
      if (!items.length) continue;
      censusLines.push(`\n  ── ${bucket} (${items.length}) ──`);
      for (const it of items) {
        censusLines.push(`    ${it.cmd}`);
        for (const rec of it.recs ?? []) {
          censusLines.push(`        ${rec.status.padEnd(16)} ${rec.file}:${rec.line}   [${rec.prContext ? "PR-reachable" : "main-only"}]`);
        }
      }
    }
    censusLines.push(`\n  ── softening mechanisms outside run-gate.mjs in blocking workflows: ${r.softenerFindings.length} ──`);
  }

  if (problems.length) {
    console.error(`✗ workflow gate parity: ${problems.length} problem(s) — ${presenceProblems} presence, ${statusProblems} status/classification, ${rev.problems.length} reverse-presence:`);
    for (const p of problems) console.error(p);
    console.error("");
    for (const l of censusLines) console.error(l);
    console.error("");
    console.error("  PRESENCE drift → add the gate to the GATES array in scripts/preflight.mjs (or, if it");
    console.error("  truly cannot run pre-push, allowlist it in CI_ONLY here with a reason).");
    console.error("  STATUS drift → wrap the CI step in `node scripts/run-gate.mjs <cmd>` to align it, or");
    console.error("  DECLARE the divergence in DECLARED_DIVERGENCES with the reason it is deliberate.");
    console.error("  REVERSE-PRESENCE drift → wire the gate into a blocking workflow, or declare it in");
    console.error("  PREFLIGHT_ONLY here with the reason it runs pre-push only.");
    console.error("  ⛔ Do NOT change a gate's status or wiring to silence this — both are separate decisions.");
    process.exit(1);
  }

  console.log(`✓ workflow gate parity — presence: every blocking-workflow node gate runs in preflight (${totalCi} CI gate invocations, ${CI_ONLY.size} CI-only allowlisted).`);
  console.log(`✓ workflow gate parity — status: no undeclared advisory/blocking split across call sites (${DECLARED_DIVERGENCES.size} declared, ${DISTINCT_LEGS.size} distinct leg(s), ${NO_CALL_SITE.size} uncalled).`);
  console.log(`✓ workflow gate parity — reverse presence: every preflight node gate is workflow-wired or declared (${rev.census.wired.length} wired, ${rev.census.allowlisted.length} declared preflight-only, of ${rev.pfScripts.size} distinct).`);
  console.log(`✓ workflow gate parity — push-only: every main-side node/python command runs in merge_group (preflight or a PR-reachable workflow) or is declared (${po.census.covered.length} covered, ${po.census.allowlisted.length} declared push-only, ${po.census.inline} inline node -e out of scope).`);
  console.log(`✓ workflow classification: ${tracked.length} tracked workflows, ${BLOCKING_WORKFLOWS.length} blocking + ${NOT_A_GATE.size} not-a-gate, none unclassified.`);
  for (const l of censusLines) console.log(l);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  await main();
}
