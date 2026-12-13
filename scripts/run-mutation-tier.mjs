#!/usr/bin/env node
/**
 * scripts/run-mutation-tier.mjs — MUTATION-TIERED-ROLLOUT-1.
 *
 * Generalizes FV-STRYKER-PILOT-1 (board/done/FV-STRYKER-PILOT-1.md,
 * research/FV-STRYKER-PILOT-1-REPORT.md) from a 10-kernel one-off pilot into
 * risk-tiered, config-driven, repeatable mutation testing over the kernel
 * estate. SAME command-runner-mode Stryker shape the pilot proved out
 * (mutate: [one kernel file], testRunner: 'command', one proptest process
 * invocation per mutant, scratch copy OUTSIDE repo/, shared `_*.mjs` helpers
 * copied for import resolution but NEVER mutated) — extended, never
 * restarted from scratch, with three things the pilot didn't have:
 *
 *   1. StrykerJS is fetched EPHEMERALLY via `npx --yes --package=...`, the
 *      same shape scripts/jsdoc-checkjs-gate.mjs already uses for tsc — no
 *      npm install, no package.json/node_modules committed anywhere in
 *      repo/ (SO #10 untouched; CI-only tooling that never lands in the
 *      committed tree is not a runtime dependency, per zizmor.yml's own
 *      header comment making the identical argument for its Rust binary).
 *   2. Each kernel's mutants are split money-math vs peripheral
 *      (chaingraph/kernels/mutation-tier-split.mjs) instead of one blended
 *      score — the pilot's own report identified the blended number as
 *      confounded by structurally-uncoverable buildArtifact()/meta code.
 *      MUTATION-ARTIFACT-CONST-TIER-1 (SO #41, declared metric change) adds
 *      a THIRD tier on top of that split: mutants inside a top-level const
 *      PROVEN never reachable from compute() (every reference sits in
 *      artifact-building code — buildArtifact/meta only) report in the
 *      `artifact` tier, counted and printed but never scored against any
 *      floor (see artifactConstRanges/tierOfMutantWithArtifact below; the
 *      money-math floor measures what compute() actually does).
 *   3. Break floors are read from chaingraph/kernels/mutation-tiers.config.json
 *      (SO #41 — thresholds live in config, not a hardcoded number here),
 *      with TWO distinct non-blocking categories, both config-declared, never
 *      inferred: `excludedKernels` (the classifier cannot split this file at
 *      all — e.g. art-594's non-canonical export shape — so it is never run)
 *      and `namedLeads` (the kernel WAS run and scored, sits genuinely below
 *      its tier floor, and is documented rather than silently lowering the
 *      floor to fit it — SO #36's "kernel whose floor is unreachable in this
 *      row = named lead", never a silent threshold change).
 *
 *   4. RCA01-MUTATION-TIER-COST-1: a third config-declared category,
 *      `mutateSurfaceSplits` — a NAMED detmath-aware mutate-surface split.
 *      For a kernel that carries the GENERATED fdlibm detmath block behind
 *      explicit BEGIN/END deterministic-transcendental-math markers, the
 *      config may name the block's line range; the tier then disables
 *      mutation across that range on the SANDBOX COPY ONLY (Stryker's own
 *      `Stryker disable all` / `Stryker restore` directive comments, appended
 *      to the marker lines — zero tracked kernel bytes change, zero line
 *      shift), scoring the kernel's own authored logic instead of a
 *      detmath-dominated population that cannot finish inside the default
 *      bound. The config entry is re-verified against the kernel's markers on
 *      every run and fails loudly on drift; see resolveSurfaceSplit().
 *
 * Local run (MUTATION-TIER-LOCAL-STRYKER-1): set MUTATION_TIER_STRYKER_BIN to a
 * provisioned out-of-repo Stryker entry file (WSL: /root/.ain-tools/stryker-8.7.1/
 * node_modules/@stryker-mutator/core/bin/stryker.js) and the tier spawns
 * `node <bin> run <config>` instead of npx. Unset = CI path, unchanged. A
 * missing file warns and falls back to npx.
 *
 * Usage:
 *   node scripts/run-mutation-tier.mjs --kernel <id> [<id> ...]
 *       Scoped run over the given kernel id(s) — this is the PR-incremental
 *       gate's mode (preflight.mjs passes it exactly the touched kernel ids,
 *       same TOUCHED_KERNEL_IDS scoping every other per-kernel gate already
 *       uses). Zero ids given after filtering out excluded ones is a
 *       same-process no-op, exit 0.
 *
 *   node scripts/run-mutation-tier.mjs --all
 *       Full-estate scan: every chaingraph/kernels/*.kernel.mjs id, minus
 *       mutation-tiers.config.json's excludedKernels. This is the scheduled
 *       nightly workflow's mode — NOT run on every PR (too slow; see the
 *       row's own "PR-side incremental gate only" instruction).
 *
 *   Common flags:
 *     --json <path>       also write the full structured summary as JSON
 *                          (never inside repo/ — the caller is responsible
 *                          for pointing this at a scratch/CI path)
 *     --concurrency <n>    Stryker concurrency (default 2, matches pilot)
 *     --timeout-ms <n>     per-mutant command timeout (default 15000, matches pilot)
 *     --decomposed         MUTATION-DECOMPOSED-SCORE-1: after each kernel's
 *                          as-shipped run, run the SAME floor a second time
 *                          with the fixture oracle short-circuited (audit
 *                          EXP-D shape: proptest-oracle-vacuity audit
 *                          §3 EXP-D — run 2 identical except runFixtureOracle()
 *                          short-circuited), and report the money-math tier's
 *                          `fixtureKills` (killed as-shipped only) vs
 *                          `propertyKills` (killed in BOTH runs — the kills
 *                          that survive fixture-leg neutralization)
 *                          separately. Gating reads ONLY propertyKills (the
 *                          blended sum is what let 0/110 property-content
 *                          kills read as 53.64%); whether that decomposed gate
 *                          blocks is `mutation-tiers.config.json`'s
 *                          `decomposedGateMode`, and its floor is
 *                          `propertyKillsBreakFloor`. Doubles per-kernel
 *                          runtime — the scheduled nightly does NOT pass this
 *                          flag (the full-estate scan already overruns the
 *                          6-hour hosted-runner ceiling; a doubled ceiling-blowout
 *                          is not a measurement, see the workflow's own header).
 *     --survivors          MUTATION-SURVIVORS-JSON-1: with --json, each
 *                          examined kernel's result gains an ADDITIVE
 *                          `survivors` array — one
 *                          { id, mutatorName, tier, location, status } entry
 *                          per mutant Stryker marked `Survived` or
 *                          `NoCoverage`, in the tier the harness already
 *                          assigned (tierOfMutant), sorted by line then
 *                          column — plus `killed_money_math_ids`. Opt-in:
 *                          WITHOUT this flag the --json output is
 *                          byte-identical to the pre-row shape (the nightly
 *                          workflow and the ratchet are unchanged), and NO
 *                          count, tier assignment, floor or percentage
 *                          changes either way — survivor detail only, so
 *                          review no longer needs Stryker's temp
 *                          mutation-report.json.
 *     --shard <i> <n>      with --all only: process the kernel ids that
 *                          binPackShards() (longest timeout bound first, into the
 *                          least-loaded shard; MUTATION-SHARD-BINPACK-1) assigns
 *                          to shard index i of n. Used by
 *                          .github/workflows/mutation-full-scheduled.yml to
 *                          fan the ~633-kernel full-estate scan out across N
 *                          parallel matrix jobs — a single-job serial run
 *                          extrapolates to ~11-12 hours (pilot measured
 *                          ~67s/kernel average), past GitHub Actions' 6-hour
 *                          hosted-runner ceiling.
 *     --shadow-budget      PR-3308-BEST-PRACTICE-CURE-1: REPORT-ONLY mode.
 *                          Measures, per kernel, the trial count the
 *                          autoTrialBudget block WOULD suggest from a
 *                          measurement (force-enabling the block for the
 *                          measurement only — the config ships it disabled)
 *                          and PRINTS it. No mutant phase runs, no verdict is
 *                          produced, nothing any gate reads is written
 *                          (--json is refused).
 *
 * Per-kernel wall-clock bound (MUTATION-TIER-HANG-MMS03-PNR01-1):
 *     Every kernel's Stryker run(s) share one deadline, default 600 s (10 min)
 *     per kernel. MUTATION-TIER-CONFIG-BOUND-1 made the bound config-declared
 *     (SO #41 — thresholds live in config): per kernel it resolves as
 *     env `MUTATION_TIER_KERNEL_TIMEOUT_S=<positive integer seconds>` (global
 *     override, invalid values fail the run loudly, never silently unbounded)
 *     > `mutation-tiers.config.json` `kernelTimeoutSeconds[<kernel id>]` (a
 *     positive integer; anything else fails loudly naming the kernel and the
 *     bad value; first entry: pnr-01 = 9000 s per the PNR01 row's stated
 *     bound) > the 600 s default (unchanged for every kernel config does not
 *     name). On expiry the Stryker process TREE is killed (Windows:
 *     `taskkill /PID <npx> /T /F`; POSIX: SIGKILL the detached process group)
 *     and the kernel is a HARD FAIL printing
 *       `MUTATION-TIER INCONCLUSIVE (timeout) <kernel> after <s>s — treat as
 *        FAIL, never a pass at a reduced count (PR-3308-BEST-PRACTICE-CURE-1;
 *        see MUTATION-TIER-HANG-MMS03-PNR01-1)`
 *     — a hang must become a red gate with a name, never a silent multi-hour
 *     wait (measured: mms-03 = 564 mutants × ~26 s/mutant ≈ 2 h; pnr-01 =
 *     1,668 mutants × ~5 min/mutant ≈ days; both silent, since the json
 *     reporter prints nothing during the mutant phase). PR-3308-BEST-
 *     PRACTICE-CURE-1 pins the verdict shape: INCONCLUSIVE, non-zero exit,
 *     and NEVER a pass at a reduced trial count.
 *
 * Exit 0 — every examined kernel's money-math tier meets its break floor (and
 *          peripheral tier too, if mutation-tiers.config.json's
 *          peripheralGateMode is "enforced"), or is a named exception.
 * Exit 1 — any examined kernel is below a floor it is not excepted from, OR
 *          any kernel's Stryker run did not produce a parseable report (SO
 *          #34c: absence of a result is never treated as a pass), OR any
 *          kernel hit its per-kernel wall-clock bound.
 */

import { spawn, spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, rmSync, cpSync, readFileSync, writeFileSync, readdirSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { classifyKernelSource, tierReport, tierOfMutant, scanBalanced, scoreOf } from '../chaingraph/kernels/mutation-tier-split.mjs';
import { checkSandboxComplete, deriveSandboxFiles } from './lib-sandbox-deps.mjs';
import { mergeMutationSiblings } from './lib-per-kernel-config.mjs';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO = path.resolve(HERE, '..');

// PER-KERNEL-CONFIG-SHARD-1: the config keeps thresholds/defaults; per-kernel entries live in
// chaingraph/kernels/<id>.mutation.json siblings, merged here so every consumer sees one object.
export function loadConfig(repoRoot = REPO) {
  const kernelsDir = path.join(repoRoot, 'chaingraph', 'kernels');
  const base = JSON.parse(readFileSync(path.join(kernelsDir, 'mutation-tiers.config.json'), 'utf8'));
  return mergeMutationSiblings(base, kernelsDir);
}

// ── CLI parsing ───────────────────────────────────────────────────────────
function parseArgv(argv) {
  const opts = { kernels: null, all: false, jsonOut: null, concurrency: 2, timeoutMs: 15000, shardIndex: null, shardCount: null, decomposed: false, survivors: false };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--all') opts.all = true;
    else if (a === '--kernel') {
      opts.kernels = opts.kernels || [];
      while (argv[i + 1] && !argv[i + 1].startsWith('--')) { opts.kernels.push(argv[++i]); }
    } else if (a === '--json') opts.jsonOut = argv[++i];
    else if (a === '--concurrency') opts.concurrency = Number(argv[++i]);
    else if (a === '--shard') { opts.shardIndex = Number(argv[++i]); opts.shardCount = Number(argv[++i]); }
    else if (a === '--timeout-ms') opts.timeoutMs = Number(argv[++i]);
    else if (a === '--decomposed') opts.decomposed = true;
    else if (a === '--survivors') opts.survivors = true;
    else if (a === '--shadow-budget') opts.shadowBudget = true;
  }
  return opts;
}

function allKernelIds(repoRoot = REPO) {
  const kernelsDir = path.join(repoRoot, 'chaingraph', 'kernels');
  return readdirSync(kernelsDir)
    .filter((f) => f.endsWith('.kernel.mjs'))
    .map((f) => f.replace(/\.kernel\.mjs$/, ''))
    .sort();
}

// ── ephemeral Stryker invocation — SAME win32 npx-cli.js-direct fix
//    scripts/jsdoc-checkjs-gate.mjs already carries (npx.cmd + shell:true on
//    win32 reopens a shell-metacharacter class; running npx's own npx-cli.js
//    through `node` directly is a normal execve, no shell, on every platform)
function resolveWindowsNpxInvocation() {
  const npxCliJs = path.resolve(path.dirname(process.execPath), 'node_modules', 'npm', 'bin', 'npx-cli.js');
  if (existsSync(npxCliJs)) return { cmd: process.execPath, prefixArgs: [npxCliJs] };
  return { cmd: 'npx.cmd', prefixArgs: [] };
}

// ── per-kernel wall-clock bound (MUTATION-TIER-HANG-MMS03-PNR01-1) ────────
// Default 600 s (10 min) per kernel, env-overridable. Rationale lives in the
// file header. Parse failure is a LOUD config error, never a silently
// unbounded run (SO #34c — "no bound" must be a decision someone typed, not a
// typo's side effect).
const DEFAULT_KERNEL_TIMEOUT_S = 600;
export function kernelTimeoutSecondsFromEnv(env = process.env) {
  const raw = env.MUTATION_TIER_KERNEL_TIMEOUT_S;
  if (raw === undefined || raw === '') return DEFAULT_KERNEL_TIMEOUT_S;
  const n = Number(raw);
  if (!Number.isInteger(n) || n <= 0) {
    throw new Error(`MUTATION_TIER_KERNEL_TIMEOUT_S must be a positive integer number of seconds, got "${raw}"`);
  }
  return n;
}

// MUTATION-TIER-CONFIG-BOUND-1: the bound is now CONFIG-DECLARED per kernel
// (SO #41 — thresholds live in mutation-tiers.config.json's
// `kernelTimeoutSeconds` section) and resolved, per kernel, as:
//   1. env MUTATION_TIER_KERNEL_TIMEOUT_S — global override, semantics
//      unchanged (kernelTimeoutSecondsFromEnv verbatim: positive integer or
//      LOUD failure);
//   2. config kernelTimeoutSeconds[id] — must be a positive integer number of
//      seconds; anything else fails LOUDLY naming the kernel, the config
//      section and the bad value, never a silent fallback to the default;
//   3. DEFAULT_KERNEL_TIMEOUT_S (600 s) — unchanged for every kernel config
//      does not name (mms-03 and others keep the default until their own rows
//      state otherwise).
// The env path delegates to kernelTimeoutSecondsFromEnv so the override's
// parse/accept/reject semantics cannot drift between the two entry points.
export function kernelTimeoutSecondsForKernel(id, env = process.env, config = null) {
  const raw = env.MUTATION_TIER_KERNEL_TIMEOUT_S;
  if (raw !== undefined && raw !== '') return kernelTimeoutSecondsFromEnv(env);
  const bounds = (config && config.kernelTimeoutSeconds) || {};
  if (Object.prototype.hasOwnProperty.call(bounds, id)) {
    const v = bounds[id];
    if (!Number.isInteger(v) || v <= 0) {
      throw new Error(`mutation-tiers.config.json kernelTimeoutSeconds["${id}"] must be a positive integer number of seconds, got ${JSON.stringify(v)}`);
    }
    return v;
  }
  return DEFAULT_KERNEL_TIMEOUT_S;
}

// MUTATION-SHARD-BINPACK-1: deterministic longest-first bin-packing of kernel ids
// into `shardCount` shards by weight (the per-kernel timeout bound, seconds).
// Heaviest first (tie: id ascending), each into the currently least-loaded shard
// (tie: lowest shard index). Pure: no clock, no randomness, so every shard job
// derives the identical, disjoint, complete assignment. Returns shardCount arrays
// of ids; each shard's ids are returned in ascending id order.
// Kernels whose timeout bound exceeds the 330-min shard job
// timeout. They are excluded from binPackShards' normal assignment and each runs in its
// own named "over-330" job in mutation-full-scheduled.yml (timeout-minutes =
// min(ceil(bound * 1.1), 360), the hosted per-job ceiling). Owner decision: run the
// over-limit kernels solo. sim-01-lcr-nsfr-liquidity-stress-test (500 min) is deliberately NOT
// listed: it exceeds the 360-min hosted ceiling, so it is parked and keeps its #3642 handling.
export const SOLO_OVERLIMIT = ['art-703-mandate-authorization-gate'];

export function binPackShards(ids, weights, shardCount) {
  if (!Number.isInteger(shardCount) || shardCount <= 0) throw new Error(`binPackShards: shardCount must be a positive integer, got ${shardCount}`);
  const w = (id) => Number(weights[id]) || 0;
  const order = [...ids].sort((a, b) => w(b) - w(a) || (a < b ? -1 : a > b ? 1 : 0));
  const load = new Array(shardCount).fill(0);
  const shards = Array.from({ length: shardCount }, () => []);
  for (const id of order) {
    let best = 0;
    for (let s = 1; s < shardCount; s++) if (load[s] < load[best]) best = s;
    load[best] += w(id);
    shards[best].push(id);
  }
  return shards.map((list) => list.sort((a, b) => (a < b ? -1 : a > b ? 1 : 0)));
}

// MUTATION-TRIALS-BUDGET-458-1: the opt-in per-kernel trial budget. Unlike the
// wall-clock bound there is deliberately NO global env override — the ONLY
// source is `<id>.mutation.json`'s `mutationTrials` key (merged into the config
// by PER-KERNEL-CONFIG-SHARD-1). A present value must be a positive safe integer
// or the run fails LOUDLY naming the kernel and the bad value, in the same
// shape as kernelTimeoutSecondsForKernel above. Absent = no budget at all.
export function mutationTrialsForKernel(id, config = null) {
  const trials = (config && config.mutationTrials) || {};
  if (!Object.prototype.hasOwnProperty.call(trials, id)) return null;
  const v = trials[id];
  if (!Number.isSafeInteger(v) || v <= 0) {
    throw new Error(`mutationTrials["${id}"] (per-kernel sibling) must be a positive safe integer, got ${JSON.stringify(v)}`);
  }
  return v;
}

// The child-only env fragment. The caller merges it into the Stryker child's
// env; it is NEVER written to the global process.env, so a multi-kernel run
// cannot leak one kernel's budget into another's mutants.
export function mutationEnvForKernel(id, config = null) {
  const n = mutationTrialsForKernel(id, config);
  return n === null ? {} : { MUTATION_TIER_NUM_RUNS: String(n) };
}

// ── PR-3308-BEST-PRACTICE-CURE-1: config-only trial counts ────────────────
// Tim 2026-11-27 ("Cure to best practice (Recommended)"): a kernel's trial
// count n is CONFIG-ONLY. It comes from mutation-tiers.config.json's
// per-kernel `trials` map, else its PER-KERNEL-CONFIG-SHARD-1 `mutationTrials`
// sibling, else no budget at all (the floor runs its full shipped trial
// count). NO run-time wall-clock input ever decides n: the same config gives
// the same n on every host and every run, so verdicts near a floor cannot
// flip. A kernel that misses its deadline at the configured count reports
// INCONCLUSIVE (timeout) — never a pass at a reduced count. Naming a kernel
// in BOTH maps is refused loudly, never a silent precedence (the
// PER-KERNEL-CONFIG-SHARD-1 doctrine lib-per-kernel-config.mjs already
// applies to its own maps).
export function configuredTrialsForKernel(id, config = null) {
  const trials = (config && config.trials) || {};
  if (Object.prototype.hasOwnProperty.call(trials, id)) {
    const v = trials[id];
    if (!Number.isSafeInteger(v) || v <= 0) {
      throw new Error(`mutation-tiers.config.json trials["${id}"] must be a positive safe integer, got ${JSON.stringify(v)}`);
    }
    const siblings = (config && config.mutationTrials) || {};
    if (Object.prototype.hasOwnProperty.call(siblings, id)) {
      throw new Error(`kernel "${id}" is named in BOTH mutation-tiers.config.json trials and a per-kernel mutationTrials sibling — an entry in both places is refused (never a silent precedence, PER-KERNEL-CONFIG-SHARD-1 doctrine); keep one`);
    }
    return v;
  }
  return mutationTrialsForKernel(id, config);
}

/**
 * The verdict-run trial resolver (PR-3308-BEST-PRACTICE-CURE-1). Config-only:
 * applies the configured count — if any — through the sandbox trial hook (the
 * SAME application mechanism MUTATION-TRIALS-AUTO-BUDGET-1 shipped, now fed
 * by config alone) and never measures. Empty object = no budget = the floor
 * runs as shipped, byte-for-byte the pre-hook behaviour for a kernel nothing
 * budgets. The measured resolver below (resolveTrialsEnv) survives for the
 * --shadow-budget report mode only and is never consulted on a verdict run.
 */
export function resolveConfiguredTrialsEnv({ id, scratchRoot, proptestRelPath, tierConfig, log = console.log }) {
  const n = configuredTrialsForKernel(id, tierConfig);
  if (n === null) return {};
  const sandboxProptest = path.join(scratchRoot, proptestRelPath);
  const hook = sandboxTrialsHook(readFileSync(sandboxProptest, 'utf8'));
  if (hook.status === 'patched') {
    writeFileSync(sandboxProptest, hook.source);
    log(`  mutation trials budget: ${n} (config-declared; sandbox trial hook applied to const TRIALS = ${hook.fullTrials})`);
  } else {
    log(`  mutation trials budget: ${n} (config-declared; proptest ${hook.status === 'native' ? 'reads MUTATION_TIER_NUM_RUNS itself' : `not hooked: ${hook.status}`})`);
  }
  return { MUTATION_TIER_NUM_RUNS: String(n) };
}

// ── MUTATION-TRIALS-AUTO-BUDGET-1: sandbox trial hook + measured auto budget ──
// Seven P3 kernel PRs in two days (#3277 #3289 #3290 #3293 #3301 #3305 + floor
// class) each hit the 600 s bound and each needed the same two-file cure: a
// `mutationTrials` sibling AND a hand edit to the proptest so its trial count
// reads MUTATION_TIER_NUM_RUNS. Only 2 of 778 proptests read that env; 565
// declare a plain `const TRIALS = <int>;`. Two pieces remove the per-kernel cure:
//
//  1. sandboxTrialsHook: on the SANDBOX copy only (never a tracked byte, same
//     shape as the surface split and the fixture-leg neutralization), rewrite
//     the single top-level `const TRIALS = <int>;` so it reads
//     MUTATION_TIER_NUM_RUNS and falls back to the same literal. With the env
//     unset the floor runs exactly the trials it ships with. A proptest that
//     already reads the env or carries its own mutation-mode cap
//     (MUTATION_MODE / PROPFLOOR_TRIAL_CAP) is left alone. This alone makes a
//     `mutationTrials` sibling work without touching the proptest.
//  2. chooseAutoTrials: when a kernel has NO explicit `mutationTrials` sibling,
//     time the unmutated floor raw at 1 trial and at its full count. A cheap
//     pessimistic SCREEN (raw full time x screenFactor x max(1.5 x baseline
//     mutants, screenMutants) / concurrency) lets the typical kernel skip
//     everything else. Only a kernel the screen cannot clear pays for Stryker's
//     own `dryRunOnly` pass, which reports the real mutant count and the
//     INSTRUMENTED per-run time (measured 11-25 on art-584: raw floor 0.45 s,
//     instrumented dry run 4.2 s, and 607 mutants at the PR head against 429 in
//     the baseline, so raw timings and baseline counts alone under-estimate by
//     an order of magnitude). Estimate = mutants x instrumented time /
//     concurrency; only when it exceeds the kernel's own bound pick the largest
//     trial count fitting `targetFraction` of the bound (never below
//     `minTrials`). A kernel whose estimate fits keeps full trials, so nothing
//     changes for a kernel that finishes today. A failed dry run means no
//     budget. The chosen count is re-run once on the unmutated floor and must
//     exit 0, or the count doubles until it does.
//
// Config-declared (SO #41): mutation-tiers.config.json `autoTrialBudget`.
// PR-3308-BEST-PRACTICE-CURE-1 (Tim 2026-11-27, "Cure to best practice
// (Recommended)") re-scoped this machinery: it NO LONGER decides anything on
// a verdict run. The config ships `enabled: false`; a kernel's trial count is
// config-only (resolveConfiguredTrialsEnv above), a deadline is INCONCLUSIVE
// (timeout) and never a pass at a reduced count, and this measured resolver is
// invoked ONLY by the --shadow-budget report mode, which force-enables the
// block for the measurement, prints the count it would apply, and writes
// nothing any gate reads. Absent or `enabled: false` = verdict-run behaviour
// byte-for-byte origin/main. Env MUTATION_TIER_AUTO_BUDGET=0 suppresses the
// shadow measurement too. Applying a measured count on a verdict run — and
// what arming that would mean for the inconclusive-timeout rule — is a later
// decision (Tim: "Turning it on is a later call") and needs its own row.

const TRIALS_DECL_RE = /^const TRIALS = (\d+);/gm;

/**
 * @param {string} source proptest source
 * @returns {{ status: string, source: string | null, fullTrials: number | null }}
 *   status 'patched' (source = sandbox text) | 'native' | 'own-cap' | 'no-single-decl'
 */
export function sandboxTrialsHook(source) {
  if (source.includes('MUTATION_TIER_NUM_RUNS')) return { status: 'native', source: null, fullTrials: null };
  if (/\bMUTATION_MODE\b|PROPFLOOR_TRIAL_CAP/.test(source)) return { status: 'own-cap', source: null, fullTrials: null };
  const matches = [...source.matchAll(TRIALS_DECL_RE)];
  if (matches.length !== 1) return { status: 'no-single-decl', source: null, fullTrials: null };
  const full = Number(matches[0][1]);
  if (!Number.isSafeInteger(full) || full <= 0) return { status: 'no-single-decl', source: null, fullTrials: null };
  const repl = `const TRIALS = Number.isSafeInteger(Number(process.env.MUTATION_TIER_NUM_RUNS)) && Number(process.env.MUTATION_TIER_NUM_RUNS) > 0 ? Math.min(Number(process.env.MUTATION_TIER_NUM_RUNS), ${full}) : ${full}; /* MUTATION-TRIALS-AUTO-BUDGET-1 sandbox-only hook; tracked file declares ${full} */`;
  const idx = matches[0].index;
  return { status: 'patched', source: source.slice(0, idx) + repl + source.slice(idx + matches[0][0].length), fullTrials: full };
}

/**
 * Resolve the config block. Returns null when the auto budget is off; a
 * malformed block fails loudly (same shape as the other per-kernel keys).
 * @returns {{ minTrials: number, targetFraction: number, screenFactor: number, screenMutants: number } | null}
 */
export function autoTrialBudgetConfig(config = null, env = process.env) {
  const c = config && config.autoTrialBudget;
  if (!c || c.enabled !== true) return null;
  if (env.MUTATION_TIER_AUTO_BUDGET === '0') return null;
  const { minTrials, targetFraction, screenFactor, screenMutants } = c;
  const posInt = (v) => Number.isSafeInteger(v) && v > 0;
  if (!posInt(minTrials)) throw new Error(`autoTrialBudget.minTrials must be a positive safe integer, got ${JSON.stringify(minTrials)}`);
  if (typeof targetFraction !== 'number' || !(targetFraction > 0 && targetFraction <= 1)) throw new Error(`autoTrialBudget.targetFraction must be in (0, 1], got ${JSON.stringify(targetFraction)}`);
  if (typeof screenFactor !== 'number' || !(screenFactor >= 1)) throw new Error(`autoTrialBudget.screenFactor must be a number >= 1, got ${JSON.stringify(screenFactor)}`);
  if (!posInt(screenMutants)) throw new Error(`autoTrialBudget.screenMutants must be a positive safe integer, got ${JSON.stringify(screenMutants)}`);
  return { minTrials, targetFraction, screenFactor, screenMutants };
}

/** Parse Stryker's dryRunOnly log: mutant count and the dry run's net ms. */
export function parseDryRunLog(text) {
  const plain = String(text || '').replace(/\x1b\[[0-9;]*m/g, '');
  const m = /Instrumented \d+ source file\(s\) with (\d+) mutant/.exec(plain);
  const t = /Initial test run succeeded\. Ran \d+ tests? in [^(]*\(net (\d+) ms/.exec(plain);
  if (!m || !t) return { ok: false, mutants: null, netMs: null };
  return { ok: true, mutants: Number(m[1]), netMs: Number(t[1]) };
}

/**
 * Pure decision. Per-run time model: t(n) = t1 + (n - 1) * perTrial, with
 * perTrial = (tFull - t1) / (full - 1). Stryker wall ~= mutants * t(n) / concurrency
 * (an over-estimate: killed mutants usually exit early, which is why the
 * trigger is the whole bound and the target only a fraction of it).
 *
 * @returns {{ trials: number | null, estimateS: number, reason: string }}
 */
export function chooseAutoTrials({ fullTrials, t1Ms, tFullMs, mutants, boundS, concurrency, minTrials, targetFraction }) {
  const conc = Math.max(1, concurrency || 1);
  const t1 = Math.max(0, t1Ms) / 1000;
  const tFull = Math.max(t1, tFullMs / 1000);
  const estimateS = (mutants * tFull) / conc;
  if (!(boundS > 0)) return { trials: null, estimateS, reason: 'unbounded run' };
  if (estimateS <= boundS) return { trials: null, estimateS, reason: `estimate ${Math.round(estimateS)}s fits the ${boundS}s bound` };
  if (fullTrials <= minTrials) return { trials: null, estimateS, reason: `floor ships ${fullTrials} trials, at or below minTrials ${minTrials}` };
  const perTrial = fullTrials > 1 ? (tFull - t1) / (fullTrials - 1) : 0;
  const targetPerRun = (targetFraction * boundS * conc) / mutants;
  let n = perTrial <= 0 ? minTrials : Math.floor((targetPerRun - t1) / perTrial) + 1;
  n = Math.max(minTrials, Math.min(n, fullTrials - 1));
  return { trials: n, estimateS, reason: `estimate ${Math.round(estimateS)}s exceeds the ${boundS}s bound (${mutants} mutants, ${tFull.toFixed(2)}s per full run, concurrency ${conc})` };
}

/** Baseline mutant total (money-math + peripheral) for a kernel, or null. */
export function baselineMutants(id, repoRoot = REPO) {
  try {
    const b = JSON.parse(readFileSync(path.join(repoRoot, 'scripts', 'mutation-tier-baseline.json'), 'utf8'));
    const k = (b.kernels || {})[id];
    if (!k) return null;
    const n = (Array.isArray(k.mm) ? k.mm[1] : 0) + (Array.isArray(k.pe) ? k.pe[1] : 0);
    return n > 0 ? n : null;
  } catch { return null; }
}

/** Time one unmutated floor run in the sandbox (trials null = env unset). */
function timeFloorRun(scratchRoot, proptestRel, trials, budgetMs) {
  const env = { ...process.env };
  if (trials == null) delete env.MUTATION_TIER_NUM_RUNS; else env.MUTATION_TIER_NUM_RUNS = String(trials);
  const t0 = Date.now();
  const r = spawnSync(process.execPath, [proptestRel], { cwd: scratchRoot, env, stdio: 'ignore', timeout: Math.max(1000, budgetMs) });
  const timedOut = !!(r.error && r.error.code === 'ETIMEDOUT');
  return { ok: r.status === 0 && !r.error, timedOut, ms: Date.now() - t0 };
}

/**
 * Resolve this kernel's trial budget and prepare the sandbox floor. Returns the
 * child-env fragment for Stryker (empty object = run the floor as shipped).
 * Never throws for a measurement problem: any failure falls back to no budget
 * and says why.
 */
export function resolveTrialsEnv({ id, scratchRoot, proptestRelPath, tierConfig, repoRoot, boundS, concurrency, remainingS, log = console.log, timeRun = timeFloorRun, dryRun = null }) {
  const explicit = mutationTrialsForKernel(id, tierConfig);
  const auto = autoTrialBudgetConfig(tierConfig);
  if (explicit === null && auto === null) return {};
  const sandboxProptest = path.join(scratchRoot, proptestRelPath);
  const hook = sandboxTrialsHook(readFileSync(sandboxProptest, 'utf8'));
  if (explicit !== null) {
    if (hook.status === 'patched') {
      writeFileSync(sandboxProptest, hook.source);
      log(`  mutation trials budget: ${explicit} (per-kernel sibling; sandbox trial hook applied to const TRIALS = ${hook.fullTrials})`);
    } else {
      log(`  mutation trials budget: ${explicit} (per-kernel sibling; proptest ${hook.status === 'native' ? 'reads MUTATION_TIER_NUM_RUNS itself' : `not hooked: ${hook.status}`})`);
    }
    return { MUTATION_TIER_NUM_RUNS: String(explicit) };
  }
  if (hook.status !== 'patched') {
    log(`  auto trial budget: not applicable (${hook.status}); floor runs as shipped`);
    return {};
  }
  writeFileSync(sandboxProptest, hook.source);
  const measureMs = Math.max(5000, Math.min(120000, Math.floor((remainingS * 1000) / 4)));
  const one = timeRun(scratchRoot, proptestRelPath, 1, measureMs);
  const full = timeRun(scratchRoot, proptestRelPath, null, measureMs);
  if (!full.ok && !full.timedOut) {
    log(`  auto trial budget: unmutated floor did not exit 0 at full trials; floor runs as shipped (Stryker's dry run will report it)`);
    return {};
  }
  // Screen: pessimistic on both axes, so a kernel it clears cannot need a budget.
  const conc = Math.max(1, concurrency || 1);
  const base = baselineMutants(id, repoRoot);
  // Node start-up (~the 1-trial run) is not slowed by instrumentation; only the
  // per-trial work is scaled. Mutants: 1.5 x the kernel's own baseline count,
  // or screenMutants (about the estate p90) for a kernel with no baseline.
  const t1s = (one.ok ? Math.min(one.ms, full.ms) : 0) / 1000;
  const screenMutants = base ? Math.ceil(base * 1.5) : auto.screenMutants;
  const screenS = ((t1s + auto.screenFactor * Math.max(0, full.ms / 1000 - t1s)) * screenMutants) / conc;
  if (!full.timedOut && boundS > 0 && screenS <= boundS) {
    log(`  auto trial budget: none (screen ${Math.round(screenS)}s fits the ${boundS}s bound: raw 1-trial ${t1s.toFixed(2)}s, full ${(full.ms / 1000).toFixed(2)}s, work x${auto.screenFactor}, ${screenMutants} mutants / ${conc})`);
    return {};
  }
  // Stryker's own dry run: real mutant count + instrumented per-run time.
  const dr = dryRun ? dryRun() : { ok: false };
  if (!dr || !dr.ok) {
    log(`  auto trial budget: none (screen ${Math.round(screenS)}s did not clear the bound, but Stryker's dryRunOnly measurement was unavailable; floor runs as shipped)`);
    return {};
  }
  // t(n) = start-up + (n - 1) x instrumented per-trial work, anchored on the
  // dry run's full-trial time (chooseAutoTrials' model with t1 = raw start-up).
  const d = chooseAutoTrials({ fullTrials: hook.fullTrials, t1Ms: t1s * 1000, tFullMs: dr.netMs, mutants: dr.mutants, boundS, concurrency, minTrials: auto.minTrials, targetFraction: auto.targetFraction });
  if (d.trials === null) {
    log(`  auto trial budget: none (${d.reason}; Stryker dry run: ${dr.mutants} mutants, ${dr.netMs} ms instrumented)`);
    return {};
  }
  // Verify the pick on the real floor. A floor's time does not always scale
  // with TRIALS alone (art-584 has fixed-count loops beside it), so predict the
  // instrumented time at n from the MEASURED raw time at n x the dry run's
  // instrumented/raw ratio, and halve n while that still misses the target.
  // The unmutated floor must also pass at n; a failing count doubles, and after
  // a halving it returns to the last passing count.
  const ratio = dr.netMs / Math.max(1, full.ms);
  const targetS = auto.targetFraction * boundS;
  const predictS = (rawMs) => (dr.mutants * ratio * (rawMs / 1000)) / conc;
  let n = d.trials;
  let lastPass = null;
  let lastPred = null;
  for (let i = 0; i < 12 && n < hook.fullTrials; i++) {
    const chk = timeRun(scratchRoot, proptestRelPath, n, measureMs);
    if (!chk.ok) {
      if (lastPass !== null) { n = lastPass; break; }
      n = Math.min(hook.fullTrials, n * 2);
      continue;
    }
    lastPass = n;
    lastPred = predictS(chk.ms);
    if (lastPred <= targetS || n <= auto.minTrials) break;
    n = Math.max(auto.minTrials, Math.floor(n / 2));
  }
  if (lastPass === null || n >= hook.fullTrials) {
    log(`  auto trial budget: none (the unmutated floor needs its full ${hook.fullTrials} trials to pass)`);
    return {};
  }
  n = lastPass;
  const over = lastPred !== null && lastPred > boundS ? `; WARNING: still predicted ${Math.round(lastPred)}s at ${n} trials, the floor has fixed costs the trial count does not reach` : '';
  log(`  auto trial budget: ${n} of ${hook.fullTrials} trials (${d.reason}; Stryker dry run: ${dr.mutants} mutants, ${dr.netMs} ms instrumented; predicted ${lastPred === null ? '?' : Math.round(lastPred)}s at ${n}${over}; MUTATION-TRIALS-AUTO-BUDGET-1)`);
  return { MUTATION_TIER_NUM_RUNS: String(n) };
}

export function timeoutMessage(id, elapsedS) {
  return `MUTATION-TIER INCONCLUSIVE (timeout) ${id} after ${elapsedS}s — treat as FAIL, never a pass at a reduced count (PR-3308-BEST-PRACTICE-CURE-1; see MUTATION-TIER-HANG-MMS03-PNR01-1)`;
}

/**
 * PR-3308-BEST-PRACTICE-CURE-1 — the --shadow-budget report leg for ONE
 * kernel. Measures, exactly as the auto budget would have, the trial count it
 * would apply (raw 1-trial and full-trial timings, screen, Stryker dryRunOnly,
 * chooseAutoTrials, the unmutated-floor verification), force-enabling the
 * config's autoTrialBudget parameters for the MEASUREMENT only — the config
 * ships it disabled, and this mode exists to show what enabling it would do —
 * and RETURNS the suggestion for the caller to PRINT. It never runs Stryker's
 * mutant phase, never produces a verdict, and writes nothing any gate reads:
 * everything it touches lives in the session-private scratch, which dies with
 * the process. Report-only by construction — the caller does not even hold a
 * Stryker env to apply.
 *
 * @returns {{ skip: string } | { applied: { id: string, trials: number | null, logs: string[] } }}
 */
export function shadowBudgetForKernel({ id, scratchRoot, tierConfig, repoRoot, boundS, concurrency, strykerVersion, timeoutMs, log = console.log, timeRun = timeFloorRun, dryRun = null }) {
  const kernelRelPath = `chaingraph/kernels/${id}.kernel.mjs`;
  const proptestRelPath = `chaingraph/kernels/__proptests__/${id}.proptest.mjs`;
  const fixturesRelPath = `chaingraph/kernels/fixtures/${id}.fixtures.json`;
  for (const rel of [kernelRelPath, proptestRelPath, fixturesRelPath]) {
    if (!existsSync(path.join(repoRoot, rel))) return { skip: `no ${rel}` };
  }
  const source = readFileSync(path.join(repoRoot, kernelRelPath), 'utf8');
  const { hasCanonicalShape } = classifyKernelSource(source);
  if (!hasCanonicalShape) return { skip: 'non-canonical kernel shape (the tier would never run it)' };
  let surfaceSplit = null;
  try { surfaceSplit = resolveSurfaceSplit(id, tierConfig, source); } catch (e) { return { skip: e.message }; }
  try {
    copySandboxDeps(kernelRelPath, proptestRelPath, fixturesRelPath, scratchRoot, repoRoot);
  } catch (e) { return { skip: e.message }; }
  // The split's directives land on the sandbox copy FIRST, so the dry-run
  // measurement sees the same instrumented surface a verdict run would.
  if (surfaceSplit) {
    const vendoredLabel = 'named vendored-code surface split (mutation-tiers.config.json mutateSurfaceSplits kind "vendored"; ART699-MUTATION-SURFACE-SPLIT-1)';
    writeFileSync(path.join(scratchRoot, kernelRelPath), surfaceSplitPatch(readFileSync(path.join(scratchRoot, kernelRelPath), 'utf8'), surfaceSplit.excludedRanges, surfaceSplit.kind === 'vendored' ? vendoredLabel : undefined));
  }
  const logs = [];
  // Force-enable the block for the measurement only (validation happened at
  // the caller); MUTATION_TIER_AUTO_BUDGET=0 is honoured inside
  // resolveTrialsEnv and reads back as no suggestion at all.
  const shadowConfig = { ...tierConfig, autoTrialBudget: { ...((tierConfig && tierConfig.autoTrialBudget) || {}), enabled: true } };
  const dr = dryRun || (() => {
    const dryConfigPath = path.join(scratchRoot, `stryker.${id}.dryrun.json`);
    writeFileSync(dryConfigPath, JSON.stringify({ mutate: [kernelRelPath], testRunner: 'command', commandRunner: { command: `node chaingraph/kernels/__proptests__/${id}.proptest.mjs` }, reporters: [], dryRunOnly: true, timeoutMS: timeoutMs, concurrency, tempDirName: path.join(scratchRoot, '.stryker-tmp', `${id}-dryrun`) }, null, 2));
    const inv = resolveStrykerInvocation({ strykerVersion, configPath: dryConfigPath });
    const childEnv = { ...process.env }; delete childEnv.MUTATION_TIER_NUM_RUNS;
    const r = spawnSync(inv.cmd, inv.args, { cwd: scratchRoot, env: childEnv, encoding: 'utf8', timeout: Math.max(30000, Math.min(240000, Math.floor((boundS || 600) * 1000 / 3))), maxBuffer: 1 << 26 });
    return parseDryRunLog(`${r.stdout || ''}\n${r.stderr || ''}`);
  });
  const env = resolveTrialsEnv({ id, scratchRoot, proptestRelPath, tierConfig: shadowConfig, repoRoot, boundS, concurrency, remainingS: boundS || 600, log: (l) => logs.push(l), timeRun, dryRun: dr });
  return { applied: { id, trials: env.MUTATION_TIER_NUM_RUNS !== undefined ? Number(env.MUTATION_TIER_NUM_RUNS) : null, logs } };
}

// Kill the whole process tree rooted at pid. On Windows `taskkill /T /F` walks
// the parent-child tree (tier -> npx node -> stryker -> test-runner nodes).
// On POSIX the child was spawned detached (its own process group), so a single
// negative-pid SIGKILL reaches every descendant.
function killProcessTree(pid) {
  if (process.platform === 'win32') {
    try { spawnSync('taskkill', ['/PID', String(pid), '/T', '/F'], { stdio: 'ignore' }); }
    catch { /* fall through to the direct-child kill below */ }
  } else {
    try { process.kill(-pid, 'SIGKILL'); } catch { /* not a group leader any more */ }
  }
}

// KILL_GRACE_MS: if the tree kill somehow does not produce a `close` event
// (a stuck grandchild holding the direct child's handle), fail LOUD anyway
// after this grace instead of hanging again — the bound must never be able to
// become the same silent wait it exists to prevent.
const KILL_GRACE_MS = 15000;

/**
 * runProcessBounded — spawn `cmd args` (stdio inherited), enforce a wall-clock
 * budget, and on expiry kill the whole process tree. Separated from runStryker
 * so the bound's semantics are unit-drivable without fetching Stryker (the
 * sleeping-child control in run-mutation-tier.test.mjs).
 *
 * `crashed` keeps the exact pre-bound semantics callers rely on: true ONLY for
 * a spawn-level failure (npx unreachable, bad flags). Stryker's own non-zero
 * exit is NOT a crash — it reflects Stryker's default threshold, and the tier
 * computes pass/fail from the report itself.
 *
 * @returns {Promise<{ crashed: boolean, error: string | null, timedOut: boolean,
 *                     killConfirmed: boolean, elapsedS: number }>}
 */
export function runProcessBounded({ cmd, args, cwd, budgetS, env }) {
  return new Promise((resolve) => {
    const t0 = Date.now();
    let settled = false;
    let timedOut = false;
    let killConfirmed = true;
    let spawnError = null;
    const spawnOpts = { cwd, stdio: 'inherit', detached: process.platform !== 'win32' };
    // No env fragment = inherit process.env exactly as before (byte-identical
    // behaviour for kernels with no trial budget). A fragment is a per-child
    // override only — process.env itself is never mutated.
    if (env) spawnOpts.env = env;
    const child = spawn(cmd, args, spawnOpts);
    const killGrace = setTimeout(() => {
      // The tree kill did not close the child within grace — stop waiting (the
      // direct child may leak; the verdict is still the loud FAIL).
      killConfirmed = false;
      finish();
    }, budgetS > 0 ? budgetS * 1000 + KILL_GRACE_MS : KILL_GRACE_MS);
    let budgetTimer = null;
    if (budgetS > 0 && Number.isFinite(budgetS)) {
      budgetTimer = setTimeout(() => { timedOut = true; killProcessTree(child.pid); try { child.kill('SIGKILL'); } catch { /* already gone */ } }, budgetS * 1000);
    }
    child.on('error', (e) => { spawnError = e; });
    child.on('close', finish);
    function finish() {
      if (settled) return;
      settled = true;
      // Both timers MUST die with the child: an armed budget timer would keep
      // the tier's event loop (and the pre-push hook) alive for up to the full
      // budget after the last kernel finished — the same silent-wait defect in
      // a smaller dress.
      if (budgetTimer) clearTimeout(budgetTimer);
      clearTimeout(killGrace);
      resolve({ crashed: spawnError !== null, error: spawnError ? String(spawnError.message || spawnError) : null, timedOut, killConfirmed, elapsedS: Math.round((Date.now() - t0) / 1000) });
    }
  });
}

/**
 * MUTATION-TIER-LOCAL-STRYKER-1: pick the Stryker invocation. When
 * MUTATION_TIER_STRYKER_BIN names an EXISTING file, run that provisioned,
 * out-of-repo Stryker via `node <file> run <config>`. Unset (CI) or pointing at
 * a missing file: the npx argv, byte-for-byte as before (missing file also
 * returns a warning string for the caller to print).
 */
export function resolveStrykerInvocation({ env = process.env, platform = process.platform, strykerVersion, configPath, fileExists = existsSync }) {
  const bin = env.MUTATION_TIER_STRYKER_BIN;
  let warning = null;
  if (bin !== undefined && bin !== '') {
    if (fileExists(bin)) {
      return { cmd: process.execPath, args: [bin, 'run', configPath], mode: 'local-bin', warning };
    }
    warning = `MUTATION_TIER_STRYKER_BIN="${bin}" does not exist; falling back to npx`;
  }
  const { cmd, prefixArgs } = platform === 'win32'
    ? resolveWindowsNpxInvocation()
    : { cmd: 'npx', prefixArgs: [] };
  return {
    cmd,
    args: [...prefixArgs, '--yes', `--package=@stryker-mutator/core@${strykerVersion}`, 'stryker', 'run', configPath],
    mode: 'npx',
    warning,
  };
}

function runStryker(configPath, cwd, strykerVersion, budgetS, extraEnv = {}) {
  const inv = resolveStrykerInvocation({ strykerVersion, configPath });
  if (inv.warning) console.warn(`[mutation-tier] WARNING: ${inv.warning}`);
  console.log(`[mutation-tier] stryker path: ${inv.mode === 'local-bin' ? `local provisioned bin (${process.env.MUTATION_TIER_STRYKER_BIN})` : 'npx ephemeral'}, version ${strykerVersion}`);
  const { cmd, args } = inv;
  return runProcessBounded({
    cmd,
    args,
    cwd,
    budgetS,
    // Copy process.env into a NEW object so the override reaches this Stryker
    // child (and every per-mutant command it spawns) without ever touching the
    // run-wide global env. Undefined when empty = inherit as before.
    env: Object.keys(extraEnv).length ? { ...process.env, ...extraEnv } : undefined,
  });
}

// ── decomposed scoring (MUTATION-DECOMPOSED-SCORE-1) ─────────────────────
// The audit's EXP-D control (0xAlpha/audits/2026-08-23-proptest-oracle-vacuity-audit.md)
// ran one kernel's floor twice through the SAME Stryker invocation this script
// uses: run 1 floor as-shipped; run 2 identical except `runFixtureOracle()`
// short-circuited. Per-mutant diff of the two reports separates kill-power into
// the fixture leg (killed as-shipped only) and the property layer (killed in
// BOTH runs). This section reuses that EXACT shape — one insertion into the
// SANDBOX copy of the floor's fixture-oracle entry point, never a tracked byte,
// never a second neutralization mechanism.

const ORACLE_OBJECT_SHORT_CIRCUIT =
  'return { total: 0, failures: [] }; /* MUTATION-DECOMPOSED-SCORE-1 fixture-leg neutralization (audit EXP-D shape; _pbt-common runFixtureOracle call contract is { total, failures }) */';

const RUN_FIXTURE_ORACLE_DECL_RE =
  /(?:^|\n)[ \t]*(?:export\s+)?(?:async\s+)?function\s+runFixtureOracle\s*\(/;
const PBT_COMMON_IMPORT_RE =
  /import\s*\{[^}]*\brunFixtureOracle\b[^}]*\}\s*from\s*['"]\.\/_pbt-common\.mjs['"]/;

/**
 * shortCircuitFixtureOracle — neutralize the fixture leg of a floor's
 * `runFixtureOracle` in a SANDBOX copy of its source.
 *
 * variant 'object' (the shared _pbt-common.mjs helper; callers read
 * `{ total, failures }`): insert an always-pass empty-oracle return of that
 * SAME shape as the first body statement — the helper has no side effects to
 * preserve.
 *
 * variant 'boolean' (per-proptest local declarations, callers read a truthy
 * `oracleOk`): a naive first-statement `return true` was measured BROKEN on
 * 2026-08-29 (5/5 live floors): the estate's generated floors populate
 * `results.fixture_oracle` INSIDE runFixtureOracle and their final summary
 * reads it back (`fixture_oracle_total: results.fixture_oracle.total`), so
 * skipping the body crashes the neutralized floor before any mutant runs.
 * The neutralization therefore WRAPS the declaration instead: the original
 * body runs VERBATIM (side effects intact, real diff still computed and
 * reported by the floor's own summary) and only the VERDICT is neutralized —
 * an object-shaped result reports zero failures, anything else reports true.
 * The wrapper mirrors the declaration's async-ness so awaited and plain calls
 * keep their contracts. THE ESTATE ASSUMPTION this relies on: floors exit at
 * top level, never from inside the oracle body (the generator shape, measured
 * across the live floors above) — a floor that exited inside its oracle body
 * would report fixtureKills=0 falsely and must be fixed at the floor.
 *
 * Returns the patched source, or null when no declaration is found (the
 * caller must surface that as a NAMED condition — never a silently guessed 0).
 *
 * @param {string} source
 * @param {'boolean'|'object'} [variant]
 * @returns {string | null}
 */
export function shortCircuitFixtureOracle(source, variant = 'boolean') {
  const m = RUN_FIXTURE_ORACLE_DECL_RE.exec(source);
  if (!m) return null;
  const parenIdx = m.index + m[0].length - 1; // index of the '(' just matched
  const parenEnd = scanBalanced(source, parenIdx); // survives param defaults containing parens (e.g. wrapPP = (pp) => pp)
  if (parenEnd === -1) return null;
  const brace = source.indexOf('{', parenEnd + 1);
  if (brace === -1) return null;
  const bodyEnd = scanBalanced(source, brace);
  if (bodyEnd === -1) return null;
  if (variant === 'object') {
    return source.slice(0, brace + 1) + '\n  ' + ORACLE_OBJECT_SHORT_CIRCUIT + source.slice(brace + 1);
  }

  // boolean variant — verdict-neutralizing wrapper (see JSDoc above).
  const declStart = m.index + (m[0][0] === '\n' ? 1 : 0);
  const indent = /^[ \t]*/.exec(m[0].slice(m[0][0] === '\n' ? 1 : 0))[0];
  const isAsync = /\basync\b/.test(m[0]);
  const RENAMED = '__mtds1_orig_runFixtureOracle';
  const FUNC_DECL = 'function runFixtureOracle';
  const renameIdx = source.indexOf(FUNC_DECL, declStart);
  if (renameIdx === -1 || renameIdx > parenIdx) return null;
  let out = source.slice(0, renameIdx) + `function ${RENAMED}` + source.slice(renameIdx + FUNC_DECL.length);
  const shiftedBodyEnd = bodyEnd + (RENAMED.length + 'function '.length - FUNC_DECL.length);
  const aw = isAsync ? 'await ' : '';
  const wrapper =
    `\n${indent}${isAsync ? 'async ' : ''}function runFixtureOracle(...__mtds1_args) { /* MUTATION-DECOMPOSED-SCORE-1 fixture-leg neutralization (EXP-D verdict short-circuit; original body runs verbatim below, only the verdict is neutralized) */` +
    `\n${indent}  const __mtds1_result = ${aw}${RENAMED}(...__mtds1_args);` +
    `\n${indent}  if (__mtds1_result && typeof __mtds1_result === 'object') return { ...__mtds1_result, failures: [] };` +
    `\n${indent}  return true;` +
    `\n${indent}}`;
  return out.slice(0, shiftedBodyEnd + 1) + wrapper + out.slice(shiftedBodyEnd + 1);
}

/**
 * neutralizationTargets — given a proptest's source, decide WHAT gets the
 * short-circuit: its own local `runFixtureOracle` declaration ('boolean'
 * variant), or the shared `_pbt-common.mjs` helper it imports ('object'
 * variant). Returns null when the floor exposes neither — the caller must
 * treat that as a NAMED hard failure for the kernel, never a guessed score.
 *
 * @param {string} proptestSource
 * @returns {{ patchProptest: boolean, patchCommon: boolean } | null}
 */
export function neutralizationTargets(proptestSource) {
  if (RUN_FIXTURE_ORACLE_DECL_RE.test(proptestSource)) return { patchProptest: true, patchCommon: false };
  if (PBT_COMMON_IMPORT_RE.test(proptestSource)) return { patchProptest: false, patchCommon: true };
  return null;
}

// ── artifact-only const tier (MUTATION-ARTIFACT-CONST-TIER-1, SO #41) ─────
//
// A DECLARED metric-definition change (SO #41, memorial D8): a mutant inside a
// top-level const whose every reference sits in artifact-building code — the
// `buildArtifact` envelope or the `meta` export, never anything reachable from
// `compute()` — is NOT money-math. The floors import ONLY `compute`
// (run-proptests.mjs's soundness comment), so such a const is structurally
// never executed by the measured surface; counting its unkillable mutants
// (art-348's QUANT_META carried 9 of 46 "money-math" mutants) understates the
// real killable score. Those mutants now report in a THIRD tier, `artifact`:
// counted and printed, never scored against the money-math (or any) floor —
// and deliberately NOT folded into `peripheral`, which names the
// envelope-BUILDER code itself (meta/buildArtifact/TOOL_ID/TOOL_VERSION
// ranges), not data only the envelope reads.
//
// SOUNDNESS DIRECTION — proof-only, never a guess: a const is claimed
// `artifact` ONLY when the static text analysis PROVES it. Every analysis
// shortcut below errs toward the PRE-change classification (money-math):
//   * references are scanned as word matches over the RAW source, comments
//     and string literals included — a spurious hit (the name in a comment, a
//     like-named object property) can only BLOCK an artifact claim, never
//     create one. Local shadowing is safe for the same reason: a real
//     reference from compute() IS a textual hit inside compute()'s range.
//   * a reference inside a top-level helper function, an import/export
//     statement, or any statement line outside the artifact roots blocks the
//     claim — reaching compute() through a helper is not excluded here, so
//     any such const stays money-math (under-claiming is the safe direction:
//     the artifact tier can only ever be granted on proof).
//   * const-to-const chains resolve by fixpoint from below: C is artifact
//     only when every reference sits in an artifact root OR inside another
//     PROVEN-artifact const's declaration. A reference cycle never proves
//     itself (least fixpoint), so cyclic data stays money-math.
//   * a const with ZERO references outside its own declaration is artifact
//     (vacuously "every reference sits in artifact code", and provably
//     unreachable from compute()). The one boundary every static analyzer
//     shares applies: reflective access (eval/Function with a computed name)
//     is invisible to text — the kernels are pure compute modules (zero
//     eval/Function hits across the estate, same measured basis as the
//     no-shell-out note above).
//   * a declaration whose extent cannot be located EXACTLY (scanBalanced
//     fails, or the value is not a bracketed literal — scalars, identifier
//     aliases, template literals) is skipped outright and keeps its current
//     tier. Skipping only under-claims.
//   * an `export const` is NEVER granted artifact: exports are module-public
//     surface a proptest may import cross-file (art-376's `export const
//     __test__`, measured while building this tier), and single-file analysis
//     cannot decide cross-file reachability. Excluded categorically — the
//     same no-guessing rule.
//
// This tier is a metric-definition change, not a silent baseline move: the
// scores it changes re-pin at the next nightly proposal, and kills never move
// (artifact code is never executed by the floors, so its mutants are
// Survived/NoCoverage, never Killed — the step-1 table in the row's PR
// verifies that per kernel, and a kernel whose score would DROP is a hard
// STOP).

const TOPLEVEL_CONST_DECL_RE = /^(?:export\s+)?const\s+([A-Za-z_$][\w$]*)\s*=/;
const EXPORTED_TOPLEVEL_CONST_DECL_RE = /^export\s+const\s+/;
const BRACKET_VALUE_START_RE = /^[([{]/;

function lineNumberOfCharIndex(source, charIdx) {
  // 1-indexed line containing charIdx (same helper mutation-tier-split.mjs keeps private).
  let line = 1;
  for (let i = 0; i < charIdx && i < source.length; i++) if (source[i] === '\n') line++;
  return line;
}

/**
 * findExportedFunctionRange — locate `export (async )?function <name>(...) { ... }`
 * as a 1-indexed inclusive [startLine, endLine], or null when absent/malformed.
 * Same bracket-stack algorithm as mutation-tier-split.mjs's private helper
 * (which classifyKernelSource does not re-expose per-range, and this tier
 * needs compute()'s and buildArtifact's ranges as DISTINCT regions).
 * @param {string} source
 * @param {string} name
 * @returns {[number, number] | null}
 */
function findExportedFunctionRange(source, name) {
  const re = new RegExp(`^export\\s+(async\\s+)?function\\s+${name}\\s*\\(`, 'm');
  const m = re.exec(source);
  if (!m) return null;
  const parenEnd = scanBalanced(source, m.index + m[0].length - 1);
  if (parenEnd === -1) return null;
  const brace = source.indexOf('{', parenEnd + 1);
  if (brace === -1) return null;
  const bodyEnd = scanBalanced(source, brace);
  if (bodyEnd === -1) return null;
  return [lineNumberOfCharIndex(source, m.index), lineNumberOfCharIndex(source, bodyEnd)];
}

/**
 * findExportedMetaRange — locate `export const meta = { ... };` as a
 * 1-indexed inclusive [startLine, endLine], or null. meta is an artifact root
 * (the envelope's own export), so consts feeding only meta are artifact-only
 * even though meta's OWN mutants stay in the peripheral tier.
 * @param {string} source
 * @returns {[number, number] | null}
 */
function findExportedMetaRange(source) {
  const re = /^export\s+const\s+meta\s*=/m;
  const m = re.exec(source);
  if (!m) return null;
  const eqIdx = m.index + m[0].length;
  const brace = source.indexOf('{', eqIdx);
  if (brace === -1 || source.slice(eqIdx, brace).trim() !== '') return null;
  const endIdx = scanBalanced(source, brace);
  if (endIdx === -1) return null;
  return [lineNumberOfCharIndex(source, m.index), lineNumberOfCharIndex(source, endIdx)];
}

/**
 * topLevelConstDeclarationRange — one top-level `const NAME =` declaration's
 * full 1-indexed inclusive line range, or null when the extent cannot be
 * located EXACTLY (the caller skips the const — never guesses). Only
 * bracketed literal values (`{`, `[`, `(` as the first non-space text after
 * `=`) are analyzable; the matching close bracket is found with scanBalanced
 * (string/comment safe), so multi-line object/array/group literals resolve
 * exactly and anything else stays in its current tier.
 * @param {string} source
 * @param {string[]} lines
 * @param {number} declLineIdx — 0-indexed line carrying `const NAME =`
 * @returns {[number, number] | null}
 */
function topLevelConstDeclarationRange(source, lines, declLineIdx) {
  const declLine = lines[declLineIdx];
  const eqIdx = declLine.indexOf('=');
  let probe = declLine.slice(eqIdx + 1);
  let probeLineIdx = declLineIdx;
  while (probe.trim() === '') { // value starts on a later line
    probeLineIdx += 1;
    if (probeLineIdx >= lines.length) return null;
    probe = lines[probeLineIdx];
  }
  if (!BRACKET_VALUE_START_RE.test(probe.trimStart())) return null; // scalar/identifier/template value — not analyzable, skip
  // Absolute char offset of the value's opening bracket: start of the probe
  // line (sum of prior line lengths, +1 per elided newline), plus the probe
  // line's total length minus the bracket's distance from its line END (this
  // holds whether the value shares the declaration line or starts a later
  // one — index math only, never content search).
  let probeLineStart = 0;
  for (let i = 0; i < probeLineIdx; i++) probeLineStart += lines[i].length + 1;
  const bracketCharIdx = probeLineStart + lines[probeLineIdx].length - probe.trimStart().length;
  if (!'([{'.includes(source[bracketCharIdx])) return null;
  const endIdx = scanBalanced(source, bracketCharIdx);
  if (endIdx === -1) return null;
  return [declLineIdx + 1, lineNumberOfCharIndex(source, endIdx)];
}

const TOPLEVEL_FUNCTION_DECL_RE = /^(?:export\s+)?(?:async\s+)?function\s+[A-Za-z_$][\w$]*\s*\(/;

/**
 * topLevelFunctionRanges — ranges of every top-level (column-0) function
 * declaration, compute()/buildArtifact()/helpers alike. A const declared
 * INSIDE any of them is a local, not a top-level const, and can never be an
 * artifact-only const candidate (a compute() local with no other reference
 * would otherwise be vacuously "unreferenced" — hiding real money-math).
 * @param {string} source
 * @returns {Array<[number, number]>}
 */
function topLevelFunctionRanges(source) {
  const lines = source.split(/\r?\n/);
  const ranges = [];
  for (let i = 0; i < lines.length; i++) {
    if (!TOPLEVEL_FUNCTION_DECL_RE.test(lines[i])) continue;
    const parenIdx = lines[i].indexOf('(');
    let lineStart = 0;
    for (let k = 0; k < i; k++) lineStart += lines[k].length + 1;
    const parenEnd = scanBalanced(source, lineStart + parenIdx);
    if (parenEnd === -1) continue;
    const brace = source.indexOf('{', parenEnd + 1);
    if (brace === -1) continue;
    const bodyEnd = scanBalanced(source, brace);
    if (bodyEnd === -1) continue;
    ranges.push([i + 1, lineNumberOfCharIndex(source, bodyEnd)]);
  }
  return ranges;
}

/**
 * artifactConstRanges — the reachability decision (MUTATION-ARTIFACT-CONST-
 * TIER-1). Finds every top-level const declaration whose references provably
 * never leave artifact-building code, and returns their line ranges. PROOF
 * ONLY, never a guess — see the section comment for the soundness direction
 * (every shortcut keeps the pre-change money-math classification). An arrow
 * const (`const f = (x) => ...`) resolves to its parameter span only; its
 * body lines sit outside the range and any reference from them blocks other
 * consts, so arrows can only ever under-claim.
 *
 * @param {string} source — the kernel's source text
 * @param {Array<[number,number]>} peripheralRanges — from classifyKernelSource (consts overlapping these are already peripheral and are skipped)
 * @returns {{ artifactRanges: Array<[number,number]>, artifactConsts: Array<{ name: string, range: [number, number] }> }}
 */
export function artifactConstRanges(source, peripheralRanges) {
  const computeRange = findExportedFunctionRange(source, 'compute');
  const buildRange = findExportedFunctionRange(source, 'buildArtifact');
  if (!computeRange || !buildRange) return { artifactRanges: [], artifactConsts: [] };
  const artifactRoots = [buildRange];
  const metaRange = findExportedMetaRange(source);
  if (metaRange) artifactRoots.push(metaRange);

  const lines = source.split(/\r?\n/);
  const funcRanges = topLevelFunctionRanges(source);
  const consts = [];
  for (let i = 0; i < lines.length; i++) {
    const m = TOPLEVEL_CONST_DECL_RE.exec(lines[i]);
    if (!m) continue;
    if (EXPORTED_TOPLEVEL_CONST_DECL_RE.test(lines[i])) continue; // an `export const` is module-public surface a proptest may import cross-file — single-file analysis cannot decide its reachability, so it is NEVER granted artifact (art-376's `export const __test__` is the measured case: floor-importable, killable, not artifact)
    if (funcRanges.some(([s, e]) => i + 1 >= s && i + 1 <= e)) continue; // declared inside a function body — a local, never an artifact-only const candidate
    const range = topLevelConstDeclarationRange(source, lines, i);
    if (!range) continue; // not exactly locatable — keeps its current tier
    if (peripheralRanges.some(([s, e]) => range[0] <= e && s <= range[1])) continue; // already peripheral (meta/TOOL_ID/TOOL_VERSION overlap)
    consts.push({ name: m[1], range });
  }

  // Word-boundary reference scan over the RAW source (comments/strings
  // included — spurious hits only ever BLOCK an artifact claim). Occurrences
  // inside the const's own declaration are not references.
  for (const c of consts) {
    const re = new RegExp(`(?<![\\w$])${c.name}(?![\\w$])`, 'g');
    c.refLines = [];
    let hit;
    while ((hit = re.exec(source)) !== null) {
      const line = lineNumberOfCharIndex(source, hit.index);
      if (line >= c.range[0] && line <= c.range[1]) continue;
      c.refLines.push(line);
    }
  }

  // Fixpoint from below: artifact(c) holds only when EVERY reference line
  // sits in an artifact root (buildArtifact/meta) or inside another
  // PROVEN-artifact const's declaration. Monotone; a cycle never self-proves.
  const artifact = new Set();
  let changed = true;
  while (changed) {
    changed = false;
    for (const c of consts) {
      if (artifact.has(c)) continue;
      const proven = c.refLines.every((line) =>
        artifactRoots.some(([s, e]) => line >= s && line <= e)
        || consts.some((c2) => artifact.has(c2) && line >= c2.range[0] && line <= c2.range[1]));
      if (proven) { artifact.add(c); changed = true; }
    }
  }

  const artifactConsts = consts.filter((c) => artifact.has(c)).map((c) => ({ name: c.name, range: c.range }));
  return { artifactRanges: artifactConsts.map((c) => c.range), artifactConsts };
}

/**
 * tierOfMutantWithArtifact — the three-way tier decision this harness scores
 * with (mutation-tier-split.mjs's two-way tierOfMutant, plus the artifact
 * tier). Delegates first: a mutant already classified peripheral/other keeps
 * that tier (the artifact tier never steals from peripheral), and only a
 * money-math mutant inside a PROVEN artifact-only const's range moves. Shared
 * `_*.mjs` libs carry no artifact consts of their own and stay money-math.
 *
 * @param {{location?: {start?: {line?: number}}}} mutant
 * @param {string} mutantFileRelPath
 * @param {string} kernelFileRelPath
 * @param {Array<[number,number]>} peripheralRanges
 * @param {Array<[number,number]>} [artifactRanges] — from artifactConstRanges; default [] keeps the pre-change classification exactly
 * @returns {'moneyMath'|'peripheral'|'artifact'|'other'}
 */
export function tierOfMutantWithArtifact(mutant, mutantFileRelPath, kernelFileRelPath, peripheralRanges, artifactRanges = []) {
  const base = tierOfMutant(mutant, mutantFileRelPath, kernelFileRelPath, peripheralRanges);
  if (base !== 'moneyMath') return base;
  if (mutantFileRelPath.replace(/\\/g, '/') !== kernelFileRelPath.replace(/\\/g, '/')) return base;
  const line = mutant?.location?.start?.line;
  if (typeof line !== 'number') return base;
  if (artifactRanges.some(([s, e]) => line >= s && line <= e)) return 'artifact';
  return base;
}

/**
 * tierReportWithArtifact — tierReport's three-way form: every mutant in the
 * report bucketed into { moneyMath, peripheral, artifact, other }. The
 * artifact bucket is scored for REPORTING only (counts, same scoreOf formula)
 * — no floor ever reads it; the money-math and peripheral buckets carry
 * exactly the pre-change classification for every mutant outside the proven
 * artifact ranges.
 *
 * @param {object} report — parsed Stryker mutation-report.json
 * @param {string} kernelFileRelPath
 * @param {Array<[number,number]>} peripheralRanges
 * @param {Array<[number,number]>} [artifactRanges]
 */
export function tierReportWithArtifact(report, kernelFileRelPath, peripheralRanges, artifactRanges = []) {
  const buckets = { moneyMath: [], peripheral: [], artifact: [], other: [] };
  for (const [filePath, data] of Object.entries(report?.files || {})) {
    for (const m of data.mutants || []) {
      buckets[tierOfMutantWithArtifact(m, filePath, kernelFileRelPath, peripheralRanges, artifactRanges)].push(m);
    }
  }
  return {
    moneyMath: scoreOf(buckets.moneyMath),
    peripheral: scoreOf(buckets.peripheral),
    artifact: scoreOf(buckets.artifact), // reported, never floored (MUTATION-ARTIFACT-CONST-TIER-1)
    other: scoreOf(buckets.other), // expected empty; a non-empty bucket stays the caller's hard failure, exactly as tierReport's
  };
}


/**
 * killedMoneyMathIds — the Set of mutant ids Stryker marked `Killed` that
 * belong to the money-math tier (tierOfMutant, same classification tierReport
 * uses). Status `Killed` ONLY — the same definition scoreOf()'s `killed` count
 * uses, so fixtureKills + propertyKills always sum to the as-shipped killed
 * count exactly.
 *
 * @param {object} report — parsed Stryker mutation-report.json
 * @param {string} kernelFileRelPath
 * @param {Array<[number,number]>} peripheralRanges
 * @param {Array<[number,number]>} [artifactRanges] — MUTATION-ARTIFACT-CONST-TIER-1: artifact-tier mutants are not money-math kills
 * @returns {Set<string>}
 */
function killedMoneyMathIds(report, kernelFileRelPath, peripheralRanges, artifactRanges = []) {
  const ids = new Set();
  const files = report?.files || {};
  for (const [filePath, data] of Object.entries(files)) {
    for (const m of data.mutants || []) {
      if (tierOfMutantWithArtifact(m, filePath, kernelFileRelPath, peripheralRanges, artifactRanges) !== 'moneyMath') continue;
      if (m.status === 'Killed' && typeof m.id === 'string') ids.add(m.id);
    }
  }
  return ids;
}

/**
 * survivorLocations — MUTATION-SURVIVORS-JSON-1. Per-mutant survivor detail
 * straight from the Stryker mutation report the harness ALREADY read, so
 * review no longer needs the ephemeral `%TEMP%/ain-mutation-tier-<pid>`
 * scratch to outlive the run. ADDITIVE ONLY: one entry per mutant whose
 * status is `Survived` or `NoCoverage` (the two non-executed-verdict
 * statuses), carrying the tier the harness already assigned (tierOfMutant —
 * the SAME classification tierReport scores with, never a re-classification)
 * and Stryker's own location. NO count, tier assignment, floor or percentage
 * is derived from or changed by this function — it is a projection of the
 * report, not a score. Sorted by line, then column.
 *
 * @param {object} report — parsed Stryker mutation-report.json
 * @param {string} kernelFileRelPath
 * @param {Array<[number,number]>} peripheralRanges
 * @param {Array<[number,number]>} [artifactRanges] — MUTATION-ARTIFACT-CONST-TIER-1: artifact-tier survivors report tier 'artifact'
 * @returns {Array<{ id: string, mutatorName: string, tier: string, location: object, status: string }>}
 */
export function survivorLocations(report, kernelFileRelPath, peripheralRanges, artifactRanges = []) {
  const survivors = [];
  for (const [filePath, data] of Object.entries(report?.files || {})) {
    for (const m of data.mutants || []) {
      if (m.status !== 'Survived' && m.status !== 'NoCoverage') continue;
      survivors.push({
        id: m.id,
        mutatorName: m.mutatorName,
        tier: tierOfMutantWithArtifact(m, filePath, kernelFileRelPath, peripheralRanges, artifactRanges),
        location: {
          start: { line: m.location?.start?.line, column: m.location?.start?.column },
          end: { line: m.location?.end?.line, column: m.location?.end?.column },
        },
        status: m.status,
      });
    }
  }
  survivors.sort((a, b) =>
    (a.location.start.line - b.location.start.line)
    || (a.location.start.column - b.location.start.column));
  return survivors;
}

/**
 * assertSurvivorsComplete — the RED case made structural: every Survived /
 * NoCoverage mutant in the report must appear in the serialized survivors
 * array. A survivor silently dropped from the reviewable output is the exact
 * defect this row exists to close (survivor detail that needs the temp
 * report), so the run fails loudly naming the missing mutant id rather than
 * writing a survivors array that under-reports.
 *
 * @param {object} report — parsed Stryker mutation-report.json
 * @param {Array<{ id: string }>} survivors — the array survivorLocations produced
 * @param {string} kernelFileRelPath
 * @param {Array<[number,number]>} peripheralRanges
 */
export function assertSurvivorsComplete(report, survivors, kernelFileRelPath, peripheralRanges) {
  const present = new Set(survivors.map((s) => s.id));
  for (const [filePath, data] of Object.entries(report?.files || {})) {
    for (const m of data.mutants || []) {
      if (m.status !== 'Survived' && m.status !== 'NoCoverage') continue;
      if (!present.has(m.id)) {
        throw new Error(`survivors array is missing mutant ${m.id} (status ${m.status}, ${filePath.replace(/\\/g, '/')}:${m.location?.start?.line}) — a survivor silently dropped from the reviewable output (MUTATION-SURVIVORS-JSON-1)`);
      }
    }
  }
}

/**
 * buildJsonResult — MUTATION-SURVIVORS-JSON-1: assembles one kernel's result
 * entry. WITHOUT --survivors the shape is EXACTLY the pre-row
 * `{ id, runtimeMs, tiers, decomposed }` (byte-identical default --json
 * output); with it, `survivors` and `killed_money_math_ids` are additive
 * keys only.
 *
 * @param {string} id
 * @param {number} runtimeMs
 * @param {object} tiers
 * @param {object | null} decomposed
 * @param {{ survivors: boolean }} opts
 * @param {{ survivors: Array, killed_money_math_ids: string[] } | null} bundle
 */
export function buildJsonResult(id, runtimeMs, tiers, decomposed, opts, bundle) {
  const base = { id, runtimeMs, tiers, decomposed };
  if (!opts?.survivors || !bundle) return base;
  return { ...base, survivors: bundle.survivors, killed_money_math_ids: bundle.killed_money_math_ids };
}

/**
 * decomposeMoneyMath — the EXP-D per-mutant diff over TWO Stryker reports of
 * the SAME kernel (same sandbox mutant set; only the fixture-oracle entry
 * point differs). Definitions (audit EXP-D verbatim):
 *   propertyKills = killed in BOTH runs (survive fixture-leg neutralization)
 *   fixtureKills  = killed as-shipped ONLY (the fixture leg's contribution)
 *   run2OnlyKills = killed neutralized-only — should be 0; a non-zero count
 *                   means the two runs are not clean subsets of each other
 *                   (determinism noise) and is REPORTED, never silently
 *                   summed into either leg.
 * propertyRatio expresses propertyKills over the tier's TOTAL mutants (the
 * same denominator as the blended score), so the two numbers are comparable.
 *
 * @param {object} reportAsShipped
 * @param {object} reportNeutralized
 * @param {string} kernelFileRelPath
 * @param {Array<[number,number]>} peripheralRanges
 * @param {Array<[number,number]>} [artifactRanges] — MUTATION-ARTIFACT-CONST-TIER-1: the decomposed legs decompose the SAME money-math tier tierReportWithArtifact scores (artifact mutants are neither leg's denominator)
 */
export function decomposeMoneyMath(reportAsShipped, reportNeutralized, kernelFileRelPath, peripheralRanges, artifactRanges = []) {
  const asShipped = tierReportWithArtifact(reportAsShipped, kernelFileRelPath, peripheralRanges, artifactRanges).moneyMath;
  const killed1 = killedMoneyMathIds(reportAsShipped, kernelFileRelPath, peripheralRanges, artifactRanges);
  const killed2 = killedMoneyMathIds(reportNeutralized, kernelFileRelPath, peripheralRanges, artifactRanges);
  let fixtureKills = 0;
  for (const id of killed1) if (!killed2.has(id)) fixtureKills++;
  let run2OnlyKills = 0;
  for (const id of killed2) if (!killed1.has(id)) run2OnlyKills++;
  let propertyKills = 0;
  for (const id of killed2) if (killed1.has(id)) propertyKills++;
  const total = asShipped.total;
  const propertyRatio = total > 0 ? Number(((100 * propertyKills) / total).toFixed(1)) : null;
  return { total, killedAsShipped: asShipped.killed, propertyKills, fixtureKills, run2OnlyKills, propertyRatio };
}

/**
 * decomposedGateDecision — THE gate verdict over a decomposed result. Reads
 * ONLY the property leg; the blended as-shipped score is never consulted
 * here (that blend is what let 0/110 property-content kills read as 53.64%).
 * A decomposed result that could not be produced (neutralized run crashed, no
 * report, unparseable) is the distinct non-pass NULL — never a pass (SO #34c),
 * mirroring the peripheral null fix in this row.
 *
 * @param {{ error?: string, propertyRatio: number | null } | null} dec
 * @param {{ propertyKillsBreakFloor: number }} config
 * @returns {'PASS'|'FAIL'|'NULL'}
 */
export function decomposedGateDecision(dec, config) {
  if (!dec || dec.error || dec.propertyRatio === null || dec.propertyRatio === undefined) return 'NULL';
  return dec.propertyRatio >= config.propertyKillsBreakFloor ? 'PASS' : 'FAIL';
}

// ── named mutate-surface split (RCA01-MUTATION-TIER-COST-1) ──────────────
// The DETMATH-SWAP batch-B kernels (see mutation-tiers.config.json namedLeads:
// ml-02, qfa-02, rca-02, qfa-01, pnr-01, sim-01) inline the GENERATED fdlibm
// detmath block behind explicit BEGIN/END marker comments, and that block's
// algorithm-internal coefficient/guard-branch mutants are structurally
// unreachable from compute()-level behavioral floors while dominating the
// instrumented population — for rca-01 the 1,401-mutant population made the
// tier unable to finish inside the default 600 s bound at all (measured
// MUTATION-TIER TIMEOUT on origin/main AND the PR branch). A config-declared
// split (`mutateSurfaceSplits`) lets the tier score a NAMED kernel's own
// authored logic by disabling mutation across the marker-delimited block in
// the SANDBOX COPY ONLY:
//   * zero tracked kernel bytes change — the directives are appended to the
//     sandbox copy after copySandboxDeps; the real kernel file is never
//     written (a kernel edit would force a re-prove);
//   * the exclusion is NAMED in mutation-tiers.config.json — kernel id, the
//     exact BEGIN/END line range and the reason — never a silent ignore;
//   * the config's recorded range is re-resolved from the kernel's own
//     markers on EVERY run and must match, or the run fails LOUDLY naming
//     both numbers (stale config rots loudly; it never silently widens or
//     shrinks the excluded surface — SO #34c);
//   * behavior is unchanged — the directives are comments. The unmutated
//     sandbox kernel the floor executes is byte-identical except for them,
//     and Stryker's instrumented dry run proves that on every run.

const DETMATH_BEGIN_RE = /^\s*\/\*\s*===== BEGIN deterministic transcendental math\b/;
const DETMATH_END_RE = /^\s*\/\*\s*===== END deterministic transcendental math\b/;

/**
 * findDetmathMarkerRange — resolve the kernel's BEGIN/END
 * deterministic-transcendental-math marker pair as a 1-indexed inclusive
 * [startLine, endLine], or null when either marker is absent (the caller must
 * fail loudly, never guess a range).
 * @param {string} source
 * @returns {[number, number] | null}
 */
export function findDetmathMarkerRange(source) {
  const lines = source.split(/\r?\n/);
  let start = -1;
  for (let i = 0; i < lines.length; i++) {
    if (start === -1) {
      if (DETMATH_BEGIN_RE.test(lines[i])) start = i + 1;
    } else if (DETMATH_END_RE.test(lines[i])) {
      return [start, i + 1];
    }
  }
  return null;
}

/**
 * surfaceSplitPatch — insert StrykerJS's own documented disable/restore
 * directive pair (`// Stryker disable all[: reason]` … `// Stryker restore all`,
 * stryker-mutator.io "Ignore mutations") as STANDALONE comment lines: the
 * disable immediately before the given 1-indexed inclusive range's first line,
 * the restore immediately after its last line. (MUTATION-SPLIT-DIRECTIVE-PLACEMENT-1:
 * the old code appended each directive to the boundary line, so when that line
 * was already a `//` comment or inside a block comment the directive became
 * comment text and Stryker never parsed it — 0 Ignored.) A boundary inside a
 * multi-line block comment is moved outside the block (disable before its
 * opening line, restore after its closing line) and the adjusted range is
 * logged to stderr.
 * LINE SHIFT: the inserted lines shift the SANDBOX copy's line numbers after
 * each insertion; the vendored sha256 pin is computed on the TRACKED source's
 * lines (resolveSurfaceSplit) before this patch runs, and tracked kernel bytes
 * are unchanged. Callers that map mutant lines back must use the patched text.
 * The original file's EOL convention is preserved.
 * @param {string} source
 * @param {Array<[number, number]>} excludedRanges
 * @returns {string}
 */
export function surfaceSplitPatch(source, excludedRanges, label) {
  return surfaceSplitPatchMapped(source, excludedRanges, label).text;
}

/**
 * surfaceSplitPatchMapped — surfaceSplitPatch plus `lineMap`: lineMap[i] is the
 * ORIGINAL 1-indexed line of patched line i+1 (0 for an inserted directive
 * line). The runner uses it to translate Stryker's report lines (patched
 * coordinates) back to tracked-source lines before tier/range classification.
 * @returns {{text: string, lineMap: number[]}}
 */
export function surfaceSplitPatchMapped(source, excludedRanges, label = 'named detmath surface split (mutation-tiers.config.json mutateSurfaceSplits; RCA01-MUTATION-TIER-COST-1)') {
  const lines = source.split(/\r?\n/);
  const spans = multiLineBlockCommentSpans(lines);
  const before = new Map(); // original 0-indexed line -> directive lines inserted BEFORE it
  const after = new Map();  // original 0-indexed line -> directive lines inserted AFTER it
  const push = (m, i, text) => { if (!m.has(i)) m.set(i, []); m.get(i).push(text); };
  for (const [start, end] of excludedRanges) {
    if (!(start >= 1 && end >= start && end <= lines.length)) {
      throw new Error(`surfaceSplitPatch: excluded range [${start}, ${end}] is outside the ${lines.length}-line source`);
    }
    let s = start - 1;
    let e = end - 1;
    // A directive must be a standalone comment. If the range starts inside a
    // multi-line block comment, hoist the disable to before the block's opening
    // line; if it ends inside (or opens) one, push the restore to after the
    // block's closing line. Only comment lines are absorbed, so no mutant moves.
    const sIn = spans.find((sp) => sp.open < s && s <= sp.close);
    if (sIn) s = sIn.open;
    const eIn = spans.find((sp) => sp.open <= e && e < sp.close);
    if (eIn) e = eIn.close;
    if (s !== start - 1 || e !== end - 1) {
      process.stderr.write(`surfaceSplitPatch: range [${start}, ${end}] adjusted to [${s + 1}, ${e + 1}] (boundary inside a block comment)\n`);
    }
    push(before, s, `// Stryker disable all: ${label} — sandbox copy only, tracked kernel bytes unchanged`);
    // Stryker 8.7.1's directive grammar REQUIRES the mutator list on restore too
    // (instrumenter's strykerCommentDirectiveRegex: `Stryker (disable|restore)( (next-line))? ([a-zA-Z, ]+)[:reason]`)
    // — a bare `// Stryker restore` never matches and leaves every later mutant
    // ignored (measured: the first split run came back 1401/1401 Ignored).
    push(after, e, '// Stryker restore all');
  }
  const out = [];
  const lineMap = [];
  const emit = (text, orig) => { out.push(text); lineMap.push(orig); };
  lines.forEach((line, i) => {
    if (before.has(i)) for (const d of before.get(i)) emit(d, 0);
    emit(line, i + 1);
    if (after.has(i)) for (const d of after.get(i)) emit(d, 0);
  });
  return { text: out.join(source.includes('\r\n') ? '\r\n' : '\n'), lineMap };
}

/**
 * remapReportLines — rewrite a Stryker report's location lines for the kernel
 * file from patched-sandbox coordinates back to tracked-source coordinates
 * (surfaceSplitPatchMapped's lineMap), so every range check (excluded ranges,
 * peripheral/artifact tiers) keeps using the tracked file's line numbers.
 * No-op when lineMap is null (no split).
 */
export function remapReportLines(report, kernelRelPath, lineMap) {
  if (!lineMap) return report;
  const norm = kernelRelPath.replace(/\\/g, '/');
  for (const [filePath, data] of Object.entries(report.files || {})) {
    if (filePath.replace(/\\/g, '/') !== norm) continue;
    for (const m of data.mutants || []) {
      for (const k of ['start', 'end']) {
        const p = m.location?.[k];
        if (p && typeof p.line === 'number' && lineMap[p.line - 1]) p.line = lineMap[p.line - 1];
      }
    }
  }
  return report;
}

/**
 * multiLineBlockCommentSpans — minimal scanner returning 0-indexed
 * {open, close} line pairs for every block comment that spans more than one
 * line. Tracks quote and template strings and `//` comments so comment
 * openers inside them are ignored; regex literals are not modelled.
 */
export function multiLineBlockCommentSpans(lines) {
  const spans = [];
  let inBlock = false, openLine = -1, quote = null;
  for (let i = 0; i < lines.length; i++) {
    const l = lines[i];
    for (let j = 0; j < l.length; j++) {
      const c = l[j], n = l[j + 1];
      if (inBlock) {
        if (c === '*' && n === '/') { inBlock = false; j++; if (openLine !== i) spans.push({ open: openLine, close: i }); }
      } else if (quote) {
        if (c === '\\') j++;
        else if (c === quote) quote = null;
      } else if (c === '/' && n === '/') {
        break;
      } else if (c === '/' && n === '*') {
        inBlock = true; openLine = i; j++;
      } else if (c === '"' || c === "'" || c === '`') {
        quote = c;
      }
    }
    if (quote && quote !== '`') quote = null; // unterminated single-line string: reset at EOL
  }
  return spans;
}

/**
 * splitInertFailure — MUTATION-SPLIT-IGNORED-ASSERT-1. Returns the SPLIT-INERT
 * hard-fail message when `surfaceSplit` declares excluded ranges but the report
 * carries 0 Ignored mutants (the directive did not take effect), else null.
 * Reports the number of mutants sitting inside the excluded ranges as the
 * expected order of magnitude. `report` must already be line-remapped.
 */
export function splitInertFailure(id, surfaceSplit, report, kernelRelPath, ignoredCount) {
  if (!surfaceSplit || !Array.isArray(surfaceSplit.excludedRanges) || surfaceSplit.excludedRanges.length === 0) return null;
  if (ignoredCount > 0) return null;
  let inRange = 0;
  for (const [filePath, data] of Object.entries(report?.files || {})) {
    if (filePath.replace(/\\/g, '/') !== kernelRelPath) continue;
    for (const m of data.mutants || []) {
      const line = m.location?.start?.line;
      if (typeof line === 'number' && surfaceSplit.excludedRanges.some(([s, e]) => line >= s && line <= e)) inRange += 1;
    }
  }
  const ranges = surfaceSplit.excludedRanges.map(([s, e]) => `${s}-${e}`).join(', ');
  return `SPLIT-INERT: ${id} declares excluded range(s) ${ranges} but Stryker ignored 0 mutants — the disable directive did not take effect (${inRange} mutant(s) in the report fall inside the excluded range(s); expect about that many Ignored)`;
}

/**
 * resolveSurfaceSplit — read mutation-tiers.config.json's `mutateSurfaceSplits`
 * entry for one kernel and verify it against the kernel's own markers.
 * Returns null when the config names no split for the kernel (the default for
 * every kernel — the tier behaves exactly as before this section). Throws
 * LOUDLY when an entry is malformed, names a kernel that carries no markers
 * at all (a named exclusion that names nothing is a config error, not a
 * no-op), or whose recorded ranges do not EXACTLY match the marker-resolved
 * range (stale config; update the config to the marker-resolved numbers).
 *
 * ART699-MUTATION-SURFACE-SPLIT-1 adds a second entry kind for kernels that
 * inline VENDORED third-party code but carry no detmath markers (art-699's
 * inlined @noble/hashes keccak block). A `{ kind: "vendored", excludedRanges,
 * sha256 }` entry pins the excluded lines by content: sha256 (hex) of the
 * 1-indexed inclusive line range, lines joined with LF. The range is NOT
 * re-resolved from markers (a vendored block has none) — instead the recorded
 * sha256 must match the live source bytes EXACTLY on every run, so a drifted
 * or shifted block fails loudly, same contract as the detmath stale-range
 * check. No kernel bytes are ever written; the directives still go on the
 * sandbox copy only.
 *
 * @param {string} kernelId
 * @param {object | null} tierConfig — parsed mutation-tiers.config.json
 * @param {string} source — the kernel's source text
 * @returns {{ excludedRanges: Array<[number, number]>, reason: string } | null}
 */
export function resolveSurfaceSplit(kernelId, tierConfig, source) {
  const splits = (tierConfig && tierConfig.mutateSurfaceSplits) || {};
  if (!Object.prototype.hasOwnProperty.call(splits, kernelId)) return null;
  const entry = splits[kernelId];
  const configured = entry && entry.excludedRanges;
  const rangeOk = (r) => Array.isArray(r) && r.length === 2 && Number.isInteger(r[0]) && Number.isInteger(r[1]) && r[0] >= 1 && r[1] >= r[0];
  if (!Array.isArray(configured) || configured.length === 0 || !configured.every(rangeOk)) {
    throw new Error(`mutation-tiers.config.json mutateSurfaceSplits["${kernelId}"] must carry a non-empty excludedRanges array of [startLine, endLine] integer pairs, got ${JSON.stringify(configured)}`);
  }
  if (entry.kind === 'vendored') {
    const pinned = entry.sha256;
    if (typeof pinned !== 'string' || !/^[0-9a-f]{64}$/.test(pinned)) {
      throw new Error(`mutation-tiers.config.json mutateSurfaceSplits["${kernelId}"] kind "vendored" must carry a 64-hex-char sha256 pin of the excluded lines, got ${JSON.stringify(pinned)}`);
    }
    const lines = source.split(/\r?\n/);
    for (const [s, e] of configured) {
      if (e > lines.length) {
        throw new Error(`mutation-tiers.config.json mutateSurfaceSplits["${kernelId}"] vendored excludedRange [${s}, ${e}] is outside the ${lines.length}-line source — stale config; re-pin the range and sha256`);
      }
      const live = createHash('sha256').update(lines.slice(s - 1, e).join('\n')).digest('hex');
      if (live !== pinned) {
        throw new Error(`mutation-tiers.config.json mutateSurfaceSplits["${kernelId}"] vendored excludedRange [${s}, ${e}] sha256 ${live} does not match the pinned ${pinned} — the vendored block drifted; re-pin the range and sha256 from the current kernel source (never guess)`);
      }
    }
    return { excludedRanges: configured.map((r) => [r[0], r[1]]), reason: typeof entry.reason === 'string' ? entry.reason : '', kind: 'vendored' };
  }
  const markers = findDetmathMarkerRange(source);
  if (!markers) {
    throw new Error(`mutation-tiers.config.json mutateSurfaceSplits names kernel "${kernelId}" but its source carries no BEGIN/END deterministic-transcendental-math markers — the named exclusion names nothing (stale config; fix the config or the kernel, never guess)`);
  }
  for (const [s, e] of configured) {
    if (s !== markers[0] || e !== markers[1]) {
      throw new Error(`mutation-tiers.config.json mutateSurfaceSplits["${kernelId}"] excludedRanges ${JSON.stringify(configured)} do not match the kernel's own BEGIN/END deterministic-transcendental-math markers at lines ${markers[0]}-${markers[1]} — stale config; update the config to the marker-resolved range`);
    }
  }
  return { excludedRanges: configured.map((r) => [r[0], r[1]]), reason: typeof entry.reason === 'string' ? entry.reason : '' };
}

// ── per-kernel scratch build + run ───────────────────────────────────────
// MUTATION-TIER-PBTCOMMON-FIX-1 fixed a scratch wiring gap (chaingraph/kernels/__proptests__/
// _pbt-common.mjs, imported by 50+ proptest floors, never got copied — only the top-level
// chaingraph/kernels/_*.mjs helpers did) by adding a SECOND glob scoped to __proptests__/. That
// is the same shape as the bug it fixed, not a different one: both scope by filename CONVENTION
// (starts with `_`) rather than by what the copied kernel/proptest pair actually imports. It
// looks derived and is not — a shared helper introduced without the `_` prefix, or a proptest
// that starts importing a non-underscore sibling, breaks the same way the pilot's ERR_MODULE_NOT_FOUND
// did (see run-mutation-tier.test.mjs for the reproduced break, SANDBOX-FILELIST-SWEEP-2).
//
// deriveSandboxFiles() (scripts/lib-sandbox-deps.mjs, SANDBOX-FILELIST-GATE-1) walks the REAL
// relative-import closure of the kernel + proptest pair instead, so the copied set is correct by
// construction rather than by naming convention, and throws a NAMED error — never a bare
// ERR_MODULE_NOT_FOUND — for anything it cannot resolve. checkSandboxComplete() then verifies the
// tree actually written to scratch, independent of the derivation that built it (STANDING-ORDERS
// #34 — a gate may not read the value it validates from the artifact under test).
//
// Both kernels and proptests are pure compute + property-test modules with no `node <script>`
// shell-out anywhere in their closure (measured: zero execFileSync/execSync/spawnSync hits across
// chaingraph/kernels/*.{kernel,proptest}.mjs and chaingraph/kernels/_*.mjs, chaingraph/kernels/
// __proptests__/_*.mjs) — so there is no second edge for this harness to miss.
export function copySandboxDeps(kernelRelPath, proptestRelPath, fixturesRelPath, scratchRoot, repoRoot = REPO) {
  const files = deriveKernelSandboxFiles(kernelRelPath, proptestRelPath, fixturesRelPath, repoRoot);
  for (const rel of files) {
    const dest = path.join(scratchRoot, rel);
    if (existsSync(dest)) continue; // already primed by an earlier kernel this process
    mkdirSync(path.dirname(dest), { recursive: true });
    cpSync(path.join(repoRoot, rel), dest);
  }
  const problem = checkSandboxComplete(scratchRoot, files);
  if (problem) throw new Error(problem);
  return files;
}

// MUTATION-TIER-VERDICT-REUSE-1: the ONE derivation of the file set a kernel's stryker run
// reads. copySandboxDeps copies exactly this list; verdictKey hashes exactly this list.
export function deriveKernelSandboxFiles(kernelRelPath, proptestRelPath, fixturesRelPath, repoRoot = REPO) {
  // MUTATION-TIER-SANDBOX-FIXTURES-1: deriveSandboxFiles() walks the static IMPORT graph by
  // construction, so a proptest that runtime-reads a fixtures sibling via fs.readFileSync
  // (`<id>.reachability.json` — the estate template, art-663-apy-earned-recompute.proptest.mjs:29)
  // is invisible to it. The caller-side cure: readdir-match every EXISTING `<id>.*` fixtures
  // sibling beyond `<id>.fixtures.json` into the extras list — future-proof for ANY runtime-read
  // sibling, not just reachability, and still scoped to this kernel only (no other kernel's
  // fixtures get swept in). deriveSandboxFiles/lib-sandbox-deps.mjs semantics untouched.
  const fixturesDir = path.join(repoRoot, 'chaingraph', 'kernels', 'fixtures');
  const fixturesFile = path.basename(fixturesRelPath);
  const kernelId = fixturesFile.slice(0, -'.fixtures.json'.length);
  const runtimeReadSiblings = existsSync(fixturesDir)
    ? readdirSync(fixturesDir)
        .filter((f) => f.startsWith(`${kernelId}.`) && f !== fixturesFile)
        .map((f) => `chaingraph/kernels/fixtures/${f}`)
    : [];
  // MUTATION-TIER-SANDBOX-VENDOR-FIXTURES-1: a proptest that runtime-reads a VENDORED
  // fixture under fixtures/vendor/ (art-831-receipt-export-envelopes.proptest.mjs:33 reads
  // openlineage-1.55.0/OpenLineage.json to validate the exported RunEvent against the pinned
  // upstream schema) is invisible to BOTH the import-graph derivation and the `<id>.*`
  // sibling sweep above. The cure stays caller-side and scoped: when the proptest source
  // names `vendor` at all, sweep every file under fixtures/vendor/ into the sandbox (the
  // whole tree, not a guessed literal path — the same future-proofing stance as the sibling
  // sweep; the tree is small, upstream release-pinned, and shared, so no per-kernel filter).
  const vendorDir = path.join(fixturesDir, 'vendor');
  const vendorFiles = [];
  const walkVendor = (dir, relBase) => {
    for (const e of readdirSync(dir, { withFileTypes: true })) {
      if (e.isDirectory()) walkVendor(path.join(dir, e.name), `${relBase}/${e.name}`);
      else vendorFiles.push(`chaingraph/kernels/fixtures/${relBase}/${e.name}`);
    }
  };
  if (existsSync(vendorDir) && /vendor/.test(readFileSync(path.join(repoRoot, proptestRelPath), 'utf8'))) {
    walkVendor(vendorDir, 'vendor');
  }
  return deriveSandboxFiles({ roots: [kernelRelPath, proptestRelPath], extras: [fixturesRelPath, ...runtimeReadSiblings, ...vendorFiles], repoRoot });
}

// ── verdict reuse (MUTATION-TIER-VERDICT-REUSE-1) ────────────────────────
// Key = sha256 over sorted `path NUL sha256(bytes)` of every sandbox file plus the
// runner/config/split/deps-lib files and the stryker version. CRLF is normalised to LF
// before hashing so a checkout's autocrlf never moves the key.
const VERDICT_EXTRA_INPUTS = [
  'chaingraph/kernels/mutation-tiers.config.json',
  'scripts/run-mutation-tier.mjs',
  'chaingraph/kernels/mutation-tier-split.mjs',
  'scripts/lib-sandbox-deps.mjs',
];
function sha256Normalised(abs) {
  const buf = readFileSync(abs);
  const text = buf.toString('latin1').replace(/\r\n/g, '\n');
  return createHash('sha256').update(Buffer.from(text, 'latin1')).digest('hex');
}
export function verdictKey(kernelId, files, repoRoot = REPO, extra = '') {
  const rels = [...new Set([...files, ...VERDICT_EXTRA_INPUTS])].sort();
  const h = createHash('sha256');
  h.update(`kernel:${kernelId}\0`);
  for (const rel of rels) {
    const abs = path.join(repoRoot, rel);
    h.update(`${rel}\0${existsSync(abs) ? sha256Normalised(abs) : 'MISSING'}\n`);
  }
  let strykerVersion = '';
  try { strykerVersion = String(loadConfig(repoRoot).strykerVersion ?? ''); } catch { /* key still deterministic */ }
  h.update(`stryker:${strykerVersion}\0${extra}\n`);
  return h.digest('hex');
}
// The key the tier loop uses for a kernel; null when the inputs cannot be derived.
export function kernelVerdictKey(id, repoRoot = REPO, decomposed = false) {
  try {
    const files = deriveKernelSandboxFiles(`chaingraph/kernels/${id}.kernel.mjs`, `chaingraph/kernels/__proptests__/${id}.proptest.mjs`, `chaingraph/kernels/fixtures/${id}.fixtures.json`, repoRoot);
    return verdictKey(id, files, repoRoot, `decomposed=${decomposed ? 1 : 0}`);
  } catch { return null; }
}
// Feature is off unless MUTATION_VERDICT_DIR is set.
export function readPassedVerdict(dir, kernelId, key) {
  if (!dir) return null;
  try {
    const rec = JSON.parse(readFileSync(path.join(dir, `${kernelId}.${key}.json`), 'utf8'));
    if (rec && rec.kernel === kernelId && rec.key === key && rec.verdict === 'PASS') return rec;
  } catch { /* missing or unreadable: run the kernel */ }
  return null;
}
export function writePassedVerdict(dir, kernelId, key, scores) {
  if (!dir) return false;
  mkdirSync(dir, { recursive: true });
  const rec = { kernel: kernelId, key, verdict: 'PASS', scores, run_id: process.env.GITHUB_RUN_ID || 'local', at: new Date().toISOString() };
  writeFileSync(path.join(dir, `${kernelId}.${key}.json`), JSON.stringify(rec, null, 2) + '\n');
  return true;
}

// `repoRoot` defaults to the real repository and is overridable only so
// run-mutation-tier.test.mjs and the row controls can drive this against a
// throwaway fixture repo instead of writing synthetic kernels into the real
// chaingraph/kernels/. `opts.kernelTimeoutS` (MUTATION-TIER-HANG-MMS03-PNR01-1)
// is the kernel's WHOLE wall-clock budget: both the as-shipped run and the
// decomposed second run draw down one deadline set when the kernel starts, so
// a decomposed run can never double the wall clock past the bound.
export async function runOneKernel(id, scratchRoot, opts, strykerVersion, repoRoot = REPO, tierConfig = null) {
  const kernelsDir = path.join(repoRoot, 'chaingraph', 'kernels');
  const proptestsDir = path.join(kernelsDir, '__proptests__');
  const fixturesDir = path.join(kernelsDir, 'fixtures');
  const kernelFile = `${id}.kernel.mjs`;
  const proptestFile = `${id}.proptest.mjs`;
  const fixturesFile = `${id}.fixtures.json`;
  const kernelPath = path.join(kernelsDir, kernelFile);
  const proptestPath = path.join(proptestsDir, proptestFile);
  const fixturesPath = path.join(fixturesDir, fixturesFile);

  if (!existsSync(kernelPath)) return { id, hardFail: `no such kernel file: ${kernelFile}` };
  if (!existsSync(proptestPath)) return { id, hardFail: `no proptest floor: __proptests__/${proptestFile}` };
  if (!existsSync(fixturesPath)) return { id, hardFail: `no fixtures file: fixtures/${fixturesFile}` };

  const source = readFileSync(kernelPath, 'utf8');
  const { hasCanonicalShape, peripheralRanges } = classifyKernelSource(source);
  if (!hasCanonicalShape) {
    return { id, hardFail: 'non-canonical kernel shape (no `export function buildArtifact` found) — add it to excludedKernels in mutation-tiers.config.json instead of running it unsplit' };
  }

  // MUTATION-ARTIFACT-CONST-TIER-1 (SO #41 declared metric change): consts
  // proven never reachable from compute() report their mutants in the
  // artifact tier (never scored). Loud by construction — the granted consts
  // are named on every run, so a kernel's tier change is never silent.
  const { artifactRanges, artifactConsts } = artifactConstRanges(source, peripheralRanges);
  if (artifactConsts.length > 0) {
    console.log(`  artifact-only consts: ${artifactConsts.map((c) => `${c.name} (lines ${c.range[0]}-${c.range[1]})`).join(', ')} — mutants report in the artifact tier, never scored (MUTATION-ARTIFACT-CONST-TIER-1)`);
  }

  // RCA01-MUTATION-TIER-COST-1: a config-named mutate-surface split (verified
  // against the kernel's own BEGIN/END markers) shrinks the instrumented
  // population to the kernel's own authored logic. A malformed or stale entry
  // is a hard fail HERE, before any sandbox work.
  let surfaceSplit = null;
  try {
    surfaceSplit = resolveSurfaceSplit(id, tierConfig, source);
  } catch (e) {
    return { id, hardFail: e.message };
  }

  const kernelRelPath = `chaingraph/kernels/${kernelFile}`;
  const proptestRelPath = `chaingraph/kernels/__proptests__/${proptestFile}`;
  const fixturesRelPath = `chaingraph/kernels/fixtures/${fixturesFile}`;
  try {
    copySandboxDeps(kernelRelPath, proptestRelPath, fixturesRelPath, scratchRoot, repoRoot);
  } catch (e) {
    return { id, hardFail: e.message };
  }

  // The split's directives land ONLY on the sandbox copy (see the section
  // comment above): the real kernel file is never written, and the patch
  // persists for the kernel's whole budget so a decomposed second run sees
  // the same instrumented surface as the as-shipped first run.
  let splitLineMap = null; // patched-line -> tracked-line map (directive lines are inserted, not appended)
  if (surfaceSplit) {
    const sandboxKernelPath = path.join(scratchRoot, kernelRelPath);
    const vendoredLabel = 'named vendored-code surface split (mutation-tiers.config.json mutateSurfaceSplits kind "vendored"; ART699-MUTATION-SURFACE-SPLIT-1)';
    const patchedSplit = surfaceSplitPatchMapped(readFileSync(sandboxKernelPath, 'utf8'), surfaceSplit.excludedRanges, surfaceSplit.kind === 'vendored' ? vendoredLabel : undefined);
    splitLineMap = patchedSplit.lineMap;
    writeFileSync(sandboxKernelPath, patchedSplit.text);
    const rangeText = surfaceSplit.excludedRanges.map(([s, e]) => `${s}-${e}`).join(', ');
    if (surfaceSplit.kind === 'vendored') {
      console.log(`  mutate-surface split (vendored, named in mutation-tiers.config.json mutateSurfaceSplits): sandbox copy only — mutation disabled across the sha256-pinned vendored block, lines ${rangeText}; tracked kernel bytes untouched`);
    } else {
      console.log(`  mutate-surface split (named in mutation-tiers.config.json mutateSurfaceSplits): sandbox copy only — mutation disabled across the deterministic-transcendental-math block, lines ${rangeText}; tracked kernel bytes untouched`);
    }
  }

  // MUTATION-TIER-HANG-MMS03-PNR01-1: one wall-clock deadline for the WHOLE
  // kernel (as-shipped run + decomposed second run draws it down together).
  const deadlineMs = opts.kernelTimeoutS > 0 ? Date.now() + opts.kernelTimeoutS * 1000 : null;
  const budgetS = () => deadlineMs ? Math.max(1, Math.ceil((deadlineMs - Date.now()) / 1000)) : 0;

  const reportPath = path.join(scratchRoot, 'reports', id, 'mutation-report.json');
  const config = {
    mutate: [kernelRelPath],
    testRunner: 'command',
    commandRunner: { command: `node chaingraph/kernels/__proptests__/${proptestFile}` },
    reporters: ['json'],
    jsonReporter: { fileName: reportPath },
    timeoutMS: opts.timeoutMs,
    concurrency: opts.concurrency,
    tempDirName: path.join(scratchRoot, '.stryker-tmp', id),
  };
  const configPath = path.join(scratchRoot, `stryker.${id}.json`);
  writeFileSync(configPath, JSON.stringify(config, null, 2));

  // MUTATION-TRIALS-BUDGET-458-1: the budget travels ONLY into this kernel's
  // Stryker child env. The per-mutant command is
  // `node chaingraph/kernels/__proptests__/<proptest>`, so the override reaches
  // every mutant without touching global process.env.
  // PR-3308-BEST-PRACTICE-CURE-1: the count is CONFIG-ONLY
  // (resolveConfiguredTrialsEnv). The measured auto budget never decides n on
  // a verdict run — a kernel that hits its deadline reports INCONCLUSIVE
  // (timeout) and never a pass at a reduced count — so the dryRunOnly
  // measurement closure is gone from this path entirely; resolveTrialsEnv
  // survives for --shadow-budget only.
  let mutationEnv;
  try {
    mutationEnv = resolveConfiguredTrialsEnv({ id, scratchRoot, proptestRelPath, tierConfig, log: console.log });
  } catch (e) {
    return { id, hardFail: e.message };
  }

  const t0 = Date.now();
  const { crashed, error, timedOut, elapsedS } = await runStryker(configPath, scratchRoot, strykerVersion, budgetS(), mutationEnv);
  if (timedOut) {
    const msg = timeoutMessage(id, elapsedS);
    console.error(`  ${msg}`);
    return { id, hardFail: msg, timedOut: true, runtimeMs: elapsedS * 1000 };
  }
  if (crashed) return { id, hardFail: `stryker did not run to completion: ${error}` };
  const runtimeMs = Date.now() - t0;

  if (!existsSync(reportPath)) return { id, hardFail: 'stryker produced no report.json — SO #34c: absence is not a pass' };
  let report;
  try { report = JSON.parse(readFileSync(reportPath, 'utf8')); remapReportLines(report, kernelRelPath, splitLineMap); }
  catch (e) { return { id, hardFail: `report.json unparseable: ${e.message}` }; }

  // RCA01-MUTATION-TIER-COST-1: status `Ignored` is Stryker's marker for a
  // mutant disabled by a directive comment. Those mutants were NOT executed —
  // they are not part of the measured surface and must not sit in the score's
  // denominator — but an exclusion is only ever legal when THIS kernel's
  // config entry names it. So: Ignored mutants inside the named excluded
  // ranges are counted, printed, and dropped from the measured surface;
  // Ignored mutants anywhere else — or any Ignored mutant at all on a kernel
  // no mutateSurfaceSplits entry names — are a HARD FAIL (a silent exclusion
  // is never a pass, SO #34c). Kernels without any directive comment are
  // unaffected: no Ignored mutants, no change to any denominator.
  const ignored = [];
  for (const [filePath, data] of Object.entries(report.files || {})) {
    for (const m of data.mutants || []) {
      if (m.status === 'Ignored' && typeof m.location?.start?.line === 'number') ignored.push([filePath, m]);
    }
  }
  // MUTATION-SPLIT-IGNORED-ASSERT-1: a declared split with 0 Ignored means the
  // disable directive never took effect (art-821 ran 13330 s that way).
  const inert = splitInertFailure(id, surfaceSplit, report, kernelRelPath, ignored.length);
  if (inert) return { id, hardFail: inert };
  if (ignored.length > 0) {
    const outside = ignored.filter(([filePath, m]) => {
      if (!surfaceSplit) return true;
      if (filePath.replace(/\\/g, '/') !== kernelRelPath) return true;
      const line = m.location.start.line;
      return !surfaceSplit.excludedRanges.some(([s, e]) => line >= s && line <= e);
    });
    if (outside.length > 0) {
      return { id, hardFail: `${outside.length} report mutant(s) carry status Ignored outside the named excluded surface${surfaceSplit ? ` (mutateSurfaceSplits lines ${surfaceSplit.excludedRanges.map(([s, e]) => `${s}-${e}`).join(', ')})` : ' — no mutateSurfaceSplits entry names this kernel'} — a silent exclusion is never a pass (SO #34c); name the surface in mutation-tiers.config.json or remove the Stryker directive comment` };
    }
    for (const data of Object.values(report.files || {})) {
      data.mutants = (data.mutants || []).filter((m) => m.status !== 'Ignored');
    }
    console.log(`  mutation-surface: ${ignored.length} mutant(s) inside the named excluded range(s) are Ignored — excluded from the measured denominator (named in mutation-tiers.config.json mutateSurfaceSplits, never silent)`);
  }

  const tiers = tierReportWithArtifact(report, kernelRelPath, peripheralRanges, artifactRanges);

  // ── decomposed (fixture-leg-neutralized) second run — MUTATION-DECOMPOSED-SCORE-1 ──
  // The patch lands ONLY on scratch copies (the proptest, or the shared
  // _pbt-common.mjs helper it imports runFixtureOracle from) and is RESTORED in
  // the finally block below — the shared scratchRoot primes _pbt-common.mjs once
  // per process ("already primed by an earlier kernel"), so a patch left behind
  // would silently fixture-neutralize every LATER kernel's as-shipped run too.
  let decomposed = null;
  if (opts.decomposed) {
    const proptestScratchPath = path.join(scratchRoot, proptestRelPath);
    const commonScratchRelPath = 'chaingraph/kernels/__proptests__/_pbt-common.mjs';
    const commonScratchPath = path.join(scratchRoot, commonScratchRelPath);
    const targets = neutralizationTargets(readFileSync(proptestScratchPath, 'utf8'));
    if (!targets) {
      // Audit §2 (proptest-oracle-vacuity): a minority of floors carry NO fixture leg at
      // all — there is nothing to neutralize and a second run would be byte-identical to
      // the first. Report the trivial decomposition honestly (fixtureKills = 0 BY
      // CONSTRUCTION, propertyRatio = the as-shipped score) instead of a named hard fail
      // or a wasted duplicate Stryker run.
      decomposed = { fixtureLegAbsent: true, ...decomposeMoneyMath(report, report, kernelRelPath, peripheralRanges, artifactRanges), runtimeMs: 0 };
    } else {
      const patched = [];
    try {
      if (targets.patchCommon) {
        const commonOriginal = readFileSync(commonScratchPath, 'utf8');
        const commonPatched = shortCircuitFixtureOracle(commonOriginal, 'object');
        if (commonPatched === null) {
          return { id, hardFail: 'decomposed: runFixtureOracle declaration not found in the sandbox copy of _pbt-common.mjs (unexpected — the proptest imports it from there)' };
        }
        writeFileSync(commonScratchPath, commonPatched);
        patched.push([commonScratchPath, commonOriginal]);
      } else {
        const proptestOriginal = readFileSync(proptestScratchPath, 'utf8');
        const proptestPatched = shortCircuitFixtureOracle(proptestOriginal, 'boolean');
        if (proptestPatched === null) {
          return { id, hardFail: 'decomposed: runFixtureOracle declaration not found in the sandbox copy of __proptests__/' + proptestFile + ' (unexpected — neutralizationTargets just matched it)' };
        }
        writeFileSync(proptestScratchPath, proptestPatched);
        patched.push([proptestScratchPath, proptestOriginal]);
      }

      const report2Path = path.join(scratchRoot, 'reports', id, 'mutation-report.nofixture.json');
      const config2 = {
        mutate: [kernelRelPath],
        testRunner: 'command',
        commandRunner: { command: `node chaingraph/kernels/__proptests__/${proptestFile}` },
        reporters: ['json'],
        jsonReporter: { fileName: report2Path },
        timeoutMS: opts.timeoutMs,
        concurrency: opts.concurrency,
        tempDirName: path.join(scratchRoot, '.stryker-tmp', `${id}-nofixture`),
      };
      const config2Path = path.join(scratchRoot, `stryker.${id}.nofixture.json`);
      writeFileSync(config2Path, JSON.stringify(config2, null, 2));

      const t1 = Date.now();
      // PR-3308-DECOMPOSED-PARITY-CURE-1: with the auto budget off, the
      // decomposed second run runs exactly as origin/main's second run runs —
      // no extra env, full shipped trials. The budget env travels to run 2
      // ONLY when a central `trials` entry names this kernel (the documented
      // same-budget-as-run-1 behaviour); a mutationTrials sibling budgets run
      // 1 only, never run 2.
      const run2Env = Object.prototype.hasOwnProperty.call((tierConfig && tierConfig.trials) || {}, id) ? mutationEnv : undefined;
      const run2 = await runStryker(config2Path, scratchRoot, strykerVersion, budgetS(), run2Env);
      const runtime2Ms = Date.now() - t1;
      if (run2.timedOut) {
        // Same loud bound as the as-shipped run, but a decomposed second-run
        // timeout is a decomposed NULL (the tier's score stands; the split
        // could not be measured) — never a silent overrun of the deadline.
        const msg = timeoutMessage(id, run2.elapsedS);
        console.error(`  ${msg}`);
        decomposed = { error: `fixture-neutralized run hit the per-kernel wall-clock bound — ${msg}`, runtimeMs: runtime2Ms };
      } else if (run2.crashed) {
        decomposed = { error: `fixture-neutralized stryker run did not run to completion: ${run2.error}`, runtimeMs: runtime2Ms };
      } else if (!existsSync(report2Path)) {
        decomposed = { error: 'fixture-neutralized stryker run produced no report.json — SO #34c: absence is not a pass', runtimeMs: runtime2Ms };
      } else {
        let report2;
        try { report2 = JSON.parse(readFileSync(report2Path, 'utf8')); remapReportLines(report2, kernelRelPath, splitLineMap); }
        catch (e) {
          decomposed = { error: `fixture-neutralized report.json unparseable: ${e.message}`, runtimeMs: runtime2Ms };
        }
        if (!decomposed) {
          decomposed = { ...decomposeMoneyMath(report, report2, kernelRelPath, peripheralRanges, artifactRanges), runtimeMs: runtime2Ms };
        }
      }
    } finally {
      for (const [p, original] of patched) writeFileSync(p, original);
    }
    }
  }

  // MUTATION-SURVIVORS-JSON-1: additive survivor detail, opt-in via --survivors.
  // Both reads are free projections of the report already parsed above; no
  // count, tier assignment or floor is touched. The completeness self-check
  // runs only on the flagged path (the default output is byte-identical).
  let survivorBundle = null;
  if (opts.survivors) {
    const survivors = survivorLocations(report, kernelRelPath, peripheralRanges, artifactRanges);
    assertSurvivorsComplete(report, survivors, kernelRelPath, peripheralRanges);
    survivorBundle = {
      survivors,
      killed_money_math_ids: [...killedMoneyMathIds(report, kernelRelPath, peripheralRanges, artifactRanges)].sort(),
    };
  }
  return buildJsonResult(id, runtimeMs, tiers, decomposed, opts, survivorBundle);
}

// ── main ──────────────────────────────────────────────────────────────────
// `repoRoot` defaults to the real repository; overridable only so the
// MUTATION-TIER-HANG-MMS03-PNR01-1 controls can drive the whole tier against
// a throwaway fixture repo (sleeping-floor kernel) without touching the real
// chaingraph/kernels/.
export async function runTier(argv, repoRoot = REPO) {
  const opts = parseArgv(argv);
  try {
    opts.kernelTimeoutS = kernelTimeoutSecondsFromEnv();
  } catch (e) {
    console.error(`run-mutation-tier: ${e.message}`);
    process.exit(1);
  }
  const config = loadConfig(repoRoot);
  const excluded = config.excludedKernels || {};
  // ART699-PROPTEST-STRENGTHEN-1 / 7F-V425(1); scoped by HOOKSKIP-SHARD-FLOOR-GAP-1:
  // a kernel listed in hookSkipKernels is ADVISORY-deferred ONLY on the in-hook leg —
  // the ONLY caller that sets the MUTATION_TIER_IN_HOOK=1 marker is .githooks/pre-push
  // (its preflight run inherits it, and this script is that run's tier leg). Every other
  // automated context — the six PR CI tier shards (PREFLIGHT_TIER_LEG=only) and the
  // nightly --all sweep — runs the kernel and floors it. Not excludedKernels — the
  // kernel is not exempt from the floor, only from the in-hook leg whose wall-clock
  // bound it provably cannot fit (cause string in the config).
  const hookSkip = config.hookSkipKernels || {};
  const inHookLeg = process.env.MUTATION_TIER_IN_HOOK === '1';

  let ids;
  if (opts.all) {
    ids = allKernelIds(repoRoot);
    if (opts.shardCount != null) {
      if (!(opts.shardCount > 0) || !(opts.shardIndex >= 0 && opts.shardIndex < opts.shardCount)) {
        console.error(`run-mutation-tier: invalid --shard ${opts.shardIndex} ${opts.shardCount} (index must be 0 <= index < count).`);
        process.exit(1);
      }
      // MUTATION-SHARD-BINPACK-1: bin-pack by config timeout bound (env override
      // deliberately ignored so every shard job derives the same assignment).
      const bounds = {};
      for (const id of ids) bounds[id] = Object.prototype.hasOwnProperty.call(excluded, id) ? 0 : kernelTimeoutSecondsForKernel(id, {}, config);
      ids = binPackShards(ids.filter((id) => !SOLO_OVERLIMIT.includes(id)), bounds, opts.shardCount)[opts.shardIndex];
      console.log(`run-mutation-tier: --all --shard ${opts.shardIndex} ${opts.shardCount} selects ${ids.length} of ${allKernelIds(repoRoot).length} kernel id(s).`);
    }
  }
  else if (opts.kernels && opts.kernels.length) ids = opts.kernels;
  else { console.log('run-mutation-tier: no --kernel id(s) and no --all given — nothing to do (exit 0).'); process.exit(0); }

  const toRun = [];
  const skipped = [];
  for (const id of ids) {
    if (Object.prototype.hasOwnProperty.call(excluded, id)) skipped.push({ id, reason: excluded[id] });
    else if (inHookLeg && Object.prototype.hasOwnProperty.call(hookSkip, id)) skipped.push({ id, reason: hookSkip[id], advisory: true });
    else toRun.push(id);
  }

  if (toRun.length === 0) {
    console.log(`run-mutation-tier: ${skipped.length} id(s) given, all are named exceptions — nothing to run (exit 0).`);
    for (const s of skipped) console.log(`  SKIP (named exception) ${s.id}: ${s.reason}`);
    for (const s of skipped) if (s.advisory) console.log(`  ADVISORY (hookSkipKernels) deferred to CI shards ${s.id}`);
    process.exit(0);
  }

  // MUTATION-TIER-CONFIG-BOUND-1: validate every examined kernel's bound
  // up-front (env > config > default) — an invalid config value fails the run
  // LOUDLY here, naming the kernel and the bad value, BEFORE any Stryker work
  // (same loud-failure shape as the env check above).
  try {
    for (const id of toRun) kernelTimeoutSecondsForKernel(id, process.env, config);
  } catch (e) {
    console.error(`run-mutation-tier: ${e.message}`);
    process.exit(1);
  }

  // MUTATION-TRIALS-BUDGET-458-1: validate every examined kernel's opt-in trial
  // budget up-front too — a bad sibling value fails LOUDLY here, before any
  // Stryker work, naming the kernel and the bad value.
  try {
    for (const id of toRun) mutationTrialsForKernel(id, config);
    // PR-3308-BEST-PRACTICE-CURE-1: the config-only resolution validates here
    // too — a bad trials[] value, or a kernel named in both the central map
    // and a sibling, fails LOUDLY before any Stryker work.
    for (const id of toRun) configuredTrialsForKernel(id, config);
    // MUTATION-TRIALS-AUTO-BUDGET-1: a malformed autoTrialBudget block fails here too.
    const auto = autoTrialBudgetConfig(config);
    console.log(`run-mutation-tier: auto trial budget ${auto ? `ON (minTrials ${auto.minTrials}, targetFraction ${auto.targetFraction}, screen x${auto.screenFactor} / ${auto.screenMutants} mutants)` : 'off — counts are config-only (trials map / mutationTrials sibling); --shadow-budget reports what this block would suggest (PR-3308-BEST-PRACTICE-CURE-1)'}`);
  } catch (e) {
    console.error(`run-mutation-tier: ${e.message}`);
    process.exit(1);
  }

  // SO #55: session-private scratch — a fixed shared root rmSync EPERM'd against an
  // orphaned peer-session run (ASSEMBLE-LAND-WITHHELD-0829-1 BLOCKED diagnosis).
  const scratchRoot = path.join(os.tmpdir(), `ain-mutation-tier-${process.pid}`);
  rmSync(scratchRoot, { recursive: true, force: true });
  mkdirSync(scratchRoot, { recursive: true });
  // TEMP-DIR-LEAK-CLEANUP-1: remove the scratch on every exit path (the many process.exit() calls
  // below skip any finally block, so an exit listener plus SIGINT/SIGTERM handlers carry it).
  installScratchCleanup(scratchRoot);

  // ── PR-3308-BEST-PRACTICE-CURE-1: --shadow-budget report mode ───────────
  // Prints, per kernel, the trial count the autoTrialBudget block WOULD apply
  // from a measurement. Applies nothing: no mutant phase runs, no verdict is
  // produced, and nothing any gate reads is written (--json is refused). The
  // verdict path stays config-only whether or not this mode is used.
  if (opts.shadowBudget) {
    if (opts.jsonOut) {
      console.error('run-mutation-tier: --shadow-budget is report-only and writes nothing any gate reads — refusing --json.');
      process.exit(1);
    }
    if (!config.autoTrialBudget || typeof config.autoTrialBudget !== 'object') {
      console.error('run-mutation-tier: no autoTrialBudget block in mutation-tiers.config.json — the shadow has nothing to evaluate.');
      process.exit(1);
    }
    try { autoTrialBudgetConfig({ ...config, autoTrialBudget: { ...config.autoTrialBudget, enabled: true } }, {}); }
    catch (e) { console.error(`run-mutation-tier: ${e.message}`); process.exit(1); }
    const shadowSuppressed = process.env.MUTATION_TIER_AUTO_BUDGET === '0';
    console.log(`run-mutation-tier: SHADOW-BUDGET report mode (PR-3308-BEST-PRACTICE-CURE-1) — measuring, per kernel, the trial count the auto budget would suggest${shadowSuppressed ? ' (SUPPRESSED: env MUTATION_TIER_AUTO_BUDGET=0)' : ''}; no mutant phase runs, no verdict is produced, nothing any gate reads is written. The config ships autoTrialBudget enabled:false; counts stay config-only.`);
    for (const id of toRun) {
      console.log(`\n=== ${id} (shadow-budget) ===`);
      const boundS = kernelTimeoutSecondsForKernel(id, process.env, config);
      console.log(`  per-kernel wall-clock bound: ${boundS}s`);
      const r = shadowBudgetForKernel({ id, scratchRoot, tierConfig: config, repoRoot, boundS, concurrency: opts.concurrency, strykerVersion: config.strykerVersion, timeoutMs: opts.timeoutMs });
      if (r.skip) { console.log(`  shadow budget: skipped — ${r.skip}`); continue; }
      if (shadowSuppressed) { console.log(`  shadow budget: none (env MUTATION_TIER_AUTO_BUDGET=0 suppresses the measurement); verdicts unchanged.`); continue; }
      for (const l of r.applied.logs) console.log(l.replace(/^  auto trial budget: /, '  shadow: the budget would say: '));
      console.log(`  shadow budget: WOULD APPLY ${r.applied.trials === null ? 'no cap (full shipped trials)' : `${r.applied.trials} of the shipped trials`} — printed only; nothing was applied, every verdict a real run would produce is unchanged.`);
    }
    console.log(`\n=== SHADOW SUMMARY === examined ${toRun.length} kernel(s) — report-only mode; the applied budget stays config-only (trials map / mutationTrials sibling) and a deadline stays INCONCLUSIVE (timeout), never a pass.`);
    return;
  }

  console.log(`run-mutation-tier: running ${toRun.length} kernel(s) (${skipped.length} named exception(s) skipped), scratch=${scratchRoot}`);
  console.log(`run-mutation-tier: per-kernel wall-clock bound resolution: env MUTATION_TIER_KERNEL_TIMEOUT_S > config kernelTimeoutSeconds > default ${DEFAULT_KERNEL_TIMEOUT_S}s (on expiry the stryker tree is killed and the kernel reports MUTATION-TIER INCONCLUSIVE (timeout) — a hard fail, never a pass at a reduced count; MUTATION-TIER-HANG-MMS03-PNR01-1, PR-3308-BEST-PRACTICE-CURE-1)`);

  const results = [];
  let hardFailCount = 0;
  let floorFailCount = 0;
  let decomposedNullCount = 0;
  let reusedCount = 0;
  const verdictDir = process.env.MUTATION_VERDICT_DIR || '';
  for (const id of toRun) {
    console.log(`\n=== ${id} ===`);
    // MUTATION-TIER-CONFIG-BOUND-1: resolve THIS kernel's bound (already
    // validated up-front) and run it under that budget, not a process-wide one.
    const kernelOpts = { ...opts, kernelTimeoutS: kernelTimeoutSecondsForKernel(id, process.env, config) };
    console.log(`  per-kernel wall-clock bound: ${kernelOpts.kernelTimeoutS}s`);
    // MUTATION-TIER-VERDICT-REUSE-1: opt-in (MUTATION_VERDICT_DIR). Only a recorded PASS with a
    // byte-identical key is skipped; any derivation error just runs the kernel.
    let vKey = null;
    if (verdictDir) {
      vKey = kernelVerdictKey(id, repoRoot, opts.decomposed);
      const hit = vKey ? readPassedVerdict(verdictDir, id, vKey) : null;
      if (hit) {
        console.log(`REUSED ${id} key=${vKey.slice(0, 12)} from run ${hit.run_id}`);
        console.log(`  stored scores: ${JSON.stringify(hit.scores)}`);
        results.push({ id, reused: true, reusedFromRun: hit.run_id, scores: hit.scores });
        reusedCount++;
        continue;
      }
    }
    const r = await runOneKernel(id, scratchRoot, kernelOpts, config.strykerVersion, repoRoot, config);
    results.push(r);
    if (r.hardFail) {
      hardFailCount++;
      console.error(`  ✗ HARD FAIL: ${r.hardFail}`);
      continue;
    }
    const mm = r.tiers.moneyMath;
    const pe = r.tiers.peripheral;
    const mmPass = mm.score !== null && mm.score >= config.moneyMathBreakFloor;
    // MUTATION-DECOMPOSED-SCORE-1 — NULL ≠ PASS (SO #34c). The pre-fix logic OR-ed the
    // peripheral score against the floor in a way that treated a NULL score as PASS.
    // A null score is "the checker could not run", never "the checker passed";
    // it is a distinct non-pass state that gates in enforced mode.
    const pePass = pe.score !== null && pe.score >= config.peripheralBreakFloor;
    const peEnforced = config.peripheralGateMode === 'enforced';
    const namedLead = (config.namedLeads || {})[id];
    console.log(`  money-math:  ${mm.score ?? 'N/A'}% (killed ${mm.killed}/${mm.total})  floor=${config.moneyMathBreakFloor}%  ${mmPass ? 'PASS' : 'FAIL'}`);
    if (pe.score === null) {
      console.log(`  peripheral:  NULL — the checker could not produce a score (SO #34c) — non-pass${peEnforced ? '' : ' (advisory — not gating)'}`);
    } else {
      console.log(`  peripheral:  ${pe.score}% (killed ${pe.killed}/${pe.total})  floor=${config.peripheralBreakFloor}%  ${pePass ? 'PASS' : `FAIL${peEnforced ? '' : ' (advisory — not gating)'}`}`);
    }
    // MUTATION-ARTIFACT-CONST-TIER-1: the artifact tier is REPORTED on every
    // run it touches, never scored — no floor reads it, and the money-math
    // line above is the only money-math verdict.
    if (r.tiers.artifact && r.tiers.artifact.total > 0) {
      console.log(`  artifact:    ${r.tiers.artifact.total} mutant(s) inside artifact-only consts (killed ${r.tiers.artifact.killed}) — reported, never scored against any floor (MUTATION-ARTIFACT-CONST-TIER-1)`);
    }
    if (r.tiers.other.total > 0) console.log(`  ⚠ ${r.tiers.other.total} mutant(s) in an unrecognised location — treated as a hard fail`);
    console.log(`  runtime: ${(r.runtimeMs / 1000).toFixed(1)}s`);
    // ── decomposed reporting + gate (MUTATION-DECOMPOSED-SCORE-1, shipped 2026-08-29) ──
    // The decomposed gate decision reads ONLY propertyKills (via decomposedGateDecision);
    // the blended as-shipped score is never consulted for it. As of 2026-08-29 the config
    // (chaingraph/kernels/mutation-tiers.config.json) ships decomposedGateMode='advisory'
    // with propertyKillsBreakFloor=0 (measured 6-kernel basis recorded in that config), so
    // the verdict printed below never gates and the as-shipped blended floors keep gating
    // unchanged. Wherever this stands today, read that config's decomposedGateMode key:
    // once a future row sets it to 'enforced' there, the branch below ADDS the propertyKills
    // gate on top of the existing floors (floors only tighten — SO #41 ratchet).
    let decGateFail = false;
    if (r.decomposed) {
      const dec = r.decomposed;
      const decEnforced = config.decomposedGateMode === 'enforced';
      const decState = decomposedGateDecision(dec, config);
      if (decState === 'NULL') {
        decomposedNullCount++;
        console.log(`  decomposed:  NULL — ${dec.error || 'no decomposed result'} — non-pass${decEnforced ? '' : ' (advisory — not gating)'}`);
        decGateFail = true;
      } else {
        const fixtureShare = dec.killedAsShipped > 0 ? Number(((100 * dec.fixtureKills) / dec.killedAsShipped).toFixed(1)) : 0;
        const absentNote = dec.fixtureLegAbsent ? '  [no fixture leg — property-only floor, fixtureKills=0 by construction]' : '';
        console.log(`  decomposed:  property ${dec.propertyRatio}% (killed ${dec.propertyKills}/${dec.total})  fixture-leg ${dec.fixtureKills} kill(s) (${fixtureShare}% of as-shipped kills)  floor=${config.propertyKillsBreakFloor}%  ${decState === 'PASS' ? 'PASS' : `FAIL${decEnforced ? '' : ' (advisory — not gating)'}`}${absentNote}`);
        if (dec.run2OnlyKills > 0) {
          console.log(`  ⚠ ${dec.run2OnlyKills} mutant(s) killed ONLY in the fixture-neutralized run — the two runs are not clean subsets (determinism noise); the decomposition is reported, never summed into either leg`);
        }
        decGateFail = decState !== 'PASS';
      }
      console.log(`  decomposed-runtime: ${((dec.runtimeMs || 0) / 1000).toFixed(1)}s`);
    }
    const belowFloor = !mmPass || (peEnforced && !pePass) || (config.decomposedGateMode === 'enforced' && decGateFail);
    if (belowFloor && namedLead) {
      console.log(`  ⚠ NAMED LEAD (SO #36) — below floor but documented, NOT gating: ${namedLead}`);
    } else if (belowFloor || r.tiers.other.total > 0) {
      floorFailCount++;
    } else if (verdictDir && vKey) {
      // Passed every gating floor in this run: the only state that is ever recorded.
      writePassedVerdict(verdictDir, id, vKey, { moneyMath: mm.score, peripheral: pe.score });
    }
  }

  console.log(`\n=== SUMMARY ===`);
  console.log(`examined: ${toRun.length}  hard-fail: ${hardFailCount}  floor-fail: ${floorFailCount}  named-exceptions: ${skipped.length}${opts.decomposed ? `  decomposed-null: ${decomposedNullCount}` : ''}`);
  for (const s of skipped) console.log(`  SKIP (named exception) ${s.id}: ${s.reason}`);
  for (const s of skipped) if (s.advisory) console.log(`  ADVISORY (hookSkipKernels) deferred to CI shards ${s.id}`);
  if (verdictDir) console.log(`verdict-reuse: ${reusedCount} of ${toRun.length} kernel(s) REUSED a prior PASS (MUTATION_VERDICT_DIR set)`);

  if (opts.jsonOut) {
    writeFileSync(opts.jsonOut, JSON.stringify({ config, results, skipped }, null, 2) + '\n');
    console.log(`wrote JSON summary to ${opts.jsonOut}`);
  }

  if (hardFailCount > 0 || floorFailCount > 0) {
    console.error(`\n✗ run-mutation-tier FAILED — ${hardFailCount} hard failure(s), ${floorFailCount} floor failure(s) of ${toRun.length} examined.`);
    process.exit(1);
  }
  console.log('\n✓ run-mutation-tier PASSED — every examined kernel met its tier floor(s) or is a named exception.');
}

/**
 * installScratchCleanup — TEMP-DIR-LEAK-CLEANUP-1. Removes `dir` when the process exits for any
 * reason (normal end, process.exit, uncaught throw) and on SIGINT/SIGTERM. Returns a function
 * that runs the removal now and unregisters the listeners (used by the selftest).
 */
export function installScratchCleanup(dir) {
  const remove = () => { try { rmSync(dir, { recursive: true, force: true }); } catch { /* best effort */ } };
  const onSignal = (sig) => { remove(); process.exit(sig === 'SIGINT' ? 130 : 143); };
  const onSigint = () => onSignal('SIGINT');
  const onSigterm = () => onSignal('SIGTERM');
  process.on('exit', remove);
  process.on('SIGINT', onSigint);
  process.on('SIGTERM', onSigterm);
  return () => {
    remove();
    process.removeListener('exit', remove);
    process.removeListener('SIGINT', onSigint);
    process.removeListener('SIGTERM', onSigterm);
  };
}

const IS_MAIN = process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (IS_MAIN) await runTier(process.argv.slice(2));
