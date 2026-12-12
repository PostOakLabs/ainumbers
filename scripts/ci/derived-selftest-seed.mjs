#!/usr/bin/env node
// MQ-DERIVED-SELFTEST-VERDICT-SEED-1: merge_group reuse of the PR run's green derived-set
// selftest verdict, only when the derived-inputs hash of the queue tree equals the hash the
// green PR run recorded. Anything else runs the full selftest as before (fail closed).
//
// DERIVED-INPUTS HASH (derived from the selftest's own input list, never by hand): the files
// scripts/check-derived-regen-live.mjs's own entry-scoping treats as inputs of a covered
// entry, i.e. coveredDiffKeyUnion (every regen/gate script, chained sub-commands included, plus
// the transitive static import closure), every declared artifacts[] path of every covered entry
// (directories expand to their tracked files), the declaration scripts/derived-artifacts.mjs,
// the gate's own script and test, and this helper. Each path contributes its git blob ids at
// HEAD; a path with no tracked file contributes a MISSING marker. An undeterminable closure
// yields no hash, which can never equal a recorded one. PR-3565-CURE-1 adds the generators' data
// roots (DATA_INPUT_ROOTS) and a COVERAGE rule: the record (schema 2) lists the entry ids the PR
// run executed (the PR run is --changed-scoped); merge_group reuses it only if every regen entry
// it would run is in that list, else it runs the full selftest.
//
// MODES
//   record  (pull_request, after the selftest step succeeded): writes derived-inputs.json into
//           $RECORD_DIR; the workflow uploads it as an artifact of the PR run.
//   seed    (merge_group): finds the newest completed pull_request run for the PR head, requires
//           its "Derived-set live regen selftest" job to have concluded success, downloads that
//           run's record artifact, and requires record.runId == that run id, record.headSha ==
//           the PR head, and record.hash == the hash recomputed here. Prints
//           `seeded from PR run <id> (derived-inputs hash equal)` and sets output seeded=true;
//           every other outcome sets seeded=false and the workflow runs the full selftest.
// The record is never a file the PR commits: it is an artifact of a workflow run, addressed by a
// run id the API returned, and cross-checked against that run id and the PR head.
import { execFileSync } from 'node:child_process';
import { appendFileSync, existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { gitEnv } from '../_git-env-lib.mjs';

export const WORKFLOW_FILE = 'scripts-verify.yml';
export const JOB_NAME = 'Derived-set live regen selftest';
export const ARTIFACT_NAME = 'derived-inputs-hash';
export const RECORD_FILE = 'derived-inputs.json';
const EXTRA_INPUTS = [
  'scripts/derived-artifacts.mjs',
  'scripts/check-derived-regen-live.mjs',
  'scripts/check-derived-regen-live.test.mjs',
  'scripts/ci/derived-selftest-seed.mjs',
  // Reached by dynamic import() or spawn, which the static closure does not follow:
  // counts.mjs:462-463 and check-zk-trust-page.mjs:190 import the two chain-contract checkers;
  // gen-trust-signals.mjs:232 spawns the determinism lint and exits 1 when it is red.
  'scripts/check-chain-edge-contracts.mjs',
  'scripts/check-chain-l2-contracts.mjs',
  'scripts/check-kernel-determinism.mjs',
  // D3: fixture JSONs gen-trust-signals.mjs reads by readFileSync (collectSignals, ~L246-254); each
  // signal function throws on a shape-broken file, so an edit can flip the regen verdict.
  'scripts/kernel-determinism-allowlist.json',
  'scripts/register-rekor.fixtures.json',
  'scripts/citation-drift-baseline.json',
  'ocg-conformance/vectors/manifest.json',
  // D4: the harness that defines what the selftest runs and how; a change must force a full run.
  'scripts/run-gate.mjs',
  'scripts/ci/run-gate.mjs',
  'scripts/preflight.mjs',
  '.github/workflows/scripts-verify.yml',
];
// PR-3565-CURE-1 (data files): the generators read inputs beyond their import closure. Traced from
// the closure's own read calls (readFileSync/readdirSync/existsSync), e.g.
//   scripts/derived-artifacts.mjs:132 data/bank-fact-freshness.json; scripts/counts.mjs:294-360
//   readdir of guides/ tools/ manifests/, :408 manifests/*, :449-451 chaingraph/graph/nodes/*, :526
//   mcp/showcase-prompts.json, :542 data/vintages.json; scripts/gen-wellknown-catalogs.mjs:49-66
//   .well-known/*, data/suite-map.json; scripts/lib/infra-map.mjs:250 data/infra-registry.json;
//   scripts/gen-trust-signals.mjs:250 registry/lineage/*; scripts/append-absence-lineage-record.mjs:243
//   registry/absence/tree.json; chaingraph/_page-chrome.mjs:13,1123 chaingraph.json, agent-kit/kit.json;
//   scripts/gen-webmcp-registrations.mjs:2149,2463 chaingraph/*.html, chaingraph/runners/*;
//   scripts/gen-prompts-page.mjs:92 mcp.html; scripts/gen-sitemap-html.mjs:103 tools.html;
//   scripts/gen-llms-full.mjs:55-86 guides/*, manifests/*.
// Static tracing cannot prove completeness, so these are whole ROOTS (directory prefixes hashed by
// git blob id): a new, edited or deleted data file under a root changes the hash (a new file adds
// a line to the sorted list), never needing a per-file entry.
export const DATA_INPUT_ROOTS = [
  'data', 'registry', 'mcp', 'agent-kit', '.well-known', 'chaingraph', 'manifests', 'guides', 'tools',
  'tools.html', 'mcp.html',
];

export function prNumberFromQueueRef(ref) {
  const m = /gh-readonly-queue\/[^/]+\/pr-(\d+)-[0-9a-f]+$/.exec(String(ref || ''));
  return m ? Number(m[1]) : null;
}

export function defaultGh(args) {
  return execFileSync('gh', args, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], maxBuffer: 64 * 1024 * 1024 });
}

/** Pure: sha256 over the sorted input lines; `lsTree` is `git ls-tree -r HEAD -- <paths>` text. */
export function hashInputs(paths, lsTree) {
  const tracked = [];
  for (const line of String(lsTree).split('\n')) {
    const m = /^\d+ blob ([0-9a-f]{40,64})\t(.+)$/.exec(line);
    if (m) tracked.push([m[2], m[1]]);
  }
  const lines = [];
  for (const p of [...new Set(paths)].sort()) {
    const hits = tracked.filter(([f]) => f === p || f.startsWith(`${p}/`));
    if (!hits.length) lines.push(`${p}\0MISSING`);
    for (const [f, id] of hits.sort((a, b) => (a[0] < b[0] ? -1 : 1))) lines.push(`${f}\0${id}`);
  }
  return createHash('sha256').update(lines.join('\n')).digest('hex');
}

/** The input path list, derived from the selftest's own exports. Returns null when undeterminable. */
export async function inputPaths(repoRoot) {
  const gate = await import('../check-derived-regen-live.mjs');
  const { COVERED } = await import('../derived-artifacts.mjs');
  const covered = COVERED.filter((c) => c.regen);
  // An unreadable import target (one measured on main: chaingraph/vm/_hash.mjs, named by a
  // lexical false positive in an imported script) must not void the hash: the gate's own
  // scoping fails open there, but for a hash the path itself is the input. It stays in the key
  // set, hashes as MISSING, and would change the hash the moment a file appeared there.
  const readFile = (p) => { try { return readFileSync(p, 'utf8'); } catch { return ''; } };
  const u = gate.coveredDiffKeyUnion({ covered, repoPath: repoRoot, readFile });
  if (!u.ok) return null;
  const paths = new Set([...u.keys, ...EXTRA_INPUTS, ...DATA_INPUT_ROOTS]);
  for (const c of COVERED) for (const a of c.artifacts || []) paths.add(String(a).replace(/\/+$/, ''));
  return [...paths];
}

/** Ids of every regen-bearing covered entry: what the merge_group full selftest executes. */
export async function requiredEntryIds() {
  const { COVERED } = await import('../derived-artifacts.mjs');
  return COVERED.filter((c) => c.regen).map((c) => c.id);
}

/**
 * Ids the PR run's selftest executed, from the SAME function and base ref the gate used
 * (selectCoveredByDiff against origin/<base>, as preflight's derivedRegenLiveChangedRef builds it
 * on pull_request; DERIVED_REGEN_LIVE_FULL=1 means every entry). Returns null when undeterminable.
 */
export async function executedEntryIds(repoRoot, env = process.env) {
  const gate = await import('../check-derived-regen-live.mjs');
  const { COVERED } = await import('../derived-artifacts.mjs');
  if (env.DERIVED_REGEN_LIVE_FULL === '1') return COVERED.filter((c) => c.regen).map((c) => c.id);
  const base = (env.GITHUB_BASE_REF || '').trim() || 'main';
  if (!/^[A-Za-z0-9._/-]+$/.test(base) || base.startsWith('-')) return null;
  const sel = gate.selectCoveredByDiff({ repoPath: repoRoot, baseRef: `origin/${base}`, covered: COVERED });
  return sel.selected.map((e) => e.id);
}

export async function derivedInputsHash(repoRoot) {
  const paths = await inputPaths(repoRoot);
  if (!paths) return null;
  const out = execFileSync('git', ['-C', repoRoot, 'ls-tree', '-r', 'HEAD'], { encoding: 'utf8', maxBuffer: 256 * 1024 * 1024, env: gitEnv() });
  return { hash: hashInputs(paths, out), count: paths.length };
}

/**
 * Decide the seed. `ours` is the recomputed hash (or null). Returns { seeded, runId?, reason }.
 * `download(runId, dir)` places the artifact's files in dir.
 */
export function decideSeed({ ours, gh, repo, queueRef, download, required, log = console.log }) {
  if (!ours) return { seeded: false, reason: 'no-local-hash' };
  if (!Array.isArray(required) || !required.length) return { seeded: false, reason: 'no-required-set' };
  const pr = prNumberFromQueueRef(queueRef);
  if (!pr) return { seeded: false, reason: 'not-queue-ref' };
  try {
    const headSha = String(gh(['api', `repos/${repo}/pulls/${pr}`, '--jq', '.head.sha'])).trim();
    if (!/^[0-9a-f]{40}$/.test(headSha)) return { seeded: false, reason: 'no-head' };
    const runs = JSON.parse(gh(['api', `repos/${repo}/actions/workflows/${WORKFLOW_FILE}/runs?event=pull_request&status=completed&head_sha=${headSha}&per_page=20`])).workflow_runs || [];
    runs.sort((a, b) => String(b.created_at).localeCompare(String(a.created_at)));
    const run = runs[0]; // newest completed run only: an older green never outvotes a newer red
    if (!run) return { seeded: false, reason: 'no-pr-run' };
    const jobs = JSON.parse(gh(['api', `repos/${repo}/actions/runs/${run.id}/jobs?per_page=100`])).jobs || [];
    // D5: a re-run adds a job per attempt; the greatest run_attempt is the verdict, never the first match.
    const job = jobs.filter((j) => j.name === JOB_NAME).sort((a, b) => (Number(b.run_attempt) || 0) - (Number(a.run_attempt) || 0))[0];
    if (!job || job.conclusion !== 'success') return { seeded: false, reason: `pr-verdict-${job ? job.conclusion : 'missing'}`, runId: run.id };
    const dir = mkdtempSync(path.join(os.tmpdir(), 'derived-seed-'));
    download(run.id, dir);
    const file = path.join(dir, RECORD_FILE);
    if (!existsSync(file)) return { seeded: false, reason: 'no-record', runId: run.id };
    const rec = JSON.parse(readFileSync(file, 'utf8'));
    if (!rec || rec.schema !== 2 || !/^[0-9a-f]{64}$/.test(String(rec.hash)) || !Array.isArray(rec.entries)) return { seeded: false, reason: 'malformed-record', runId: run.id };
    if (String(rec.runId) !== String(run.id) || rec.headSha !== headSha) return { seeded: false, reason: 'record-not-bound-to-run', runId: run.id };
    if (rec.hash !== ours.hash) return { seeded: false, reason: 'hash-differs', runId: run.id };
    // Coverage: the PR run is entry-scoped (--changed), merge_group runs every regen entry. Reuse
    // only when each entry merge_group would select is in the set the PR run executed.
    const have = new Set(rec.entries);
    const missing = required.filter((id) => !have.has(id));
    if (missing.length) return { seeded: false, reason: `coverage-gap: ${missing.length} of ${required.length} entries not executed by the PR run (${missing.slice(0, 5).join(', ')})`, runId: run.id };
    return { seeded: true, runId: run.id, reason: 'hash-equal-full-coverage' };
  } catch (e) {
    return { seeded: false, reason: `error: ${String(e && e.message ? e.message : e).split('\n')[0]}` };
  }
}

function setOutput(name, value) {
  if (process.env.GITHUB_OUTPUT) appendFileSync(process.env.GITHUB_OUTPUT, `${name}=${value}\n`);
}

const IS_MAIN = process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (IS_MAIN) {
  const repoRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
  const mode = process.argv[2];
  let ours = null;
  try { ours = await derivedInputsHash(repoRoot); } catch (e) { console.log(`derived-selftest-seed: hash undeterminable (${String(e.message).split('\n')[0]})`); }
  if (mode === 'record') {
    let entries = null;
    try { entries = await executedEntryIds(repoRoot); } catch (e) { console.log(`derived-selftest-seed: executed set undeterminable (${String(e.message).split('\n')[0]})`); }
    if (!ours || !entries) { console.log('derived-selftest-seed: no hash or no executed set, no record written'); process.exit(0); }
    const dir = process.env.RECORD_DIR;
    mkdirSync(dir, { recursive: true });
    writeFileSync(path.join(dir, RECORD_FILE), JSON.stringify({ schema: 2, hash: ours.hash, inputs: ours.count, entries, runId: process.env.GITHUB_RUN_ID, headSha: process.env.PR_HEAD_SHA }) + '\n');
    console.log(`derived-selftest-seed: recorded derived-inputs-sha256 ${ours.hash} (${ours.count} input paths, ${entries.length} executed entries)`);
  } else if (mode === 'seed') {
    const repo = process.env.REPO;
    let required = null;
    try { required = await requiredEntryIds(); } catch { /* null => no-required-set => full run */ }
    const r = decideSeed({
      ours, gh: defaultGh, repo, queueRef: process.env.QUEUE_REF, required,
      download: (id, dir) => defaultGh(['run', 'download', String(id), '--repo', repo, '--name', ARTIFACT_NAME, '--dir', dir]),
    });
    if (r.seeded) console.log(`seeded from PR run ${r.runId} (derived-inputs hash equal, every merge_group entry executed by the PR run)`);
    else console.log(`derived-selftest-seed: not seeded (${r.reason}); running the full selftest`);
    setOutput('seeded', r.seeded ? 'true' : 'false');
  } else {
    console.log('usage: derived-selftest-seed.mjs record|seed');
  }
  process.exit(0);
}
