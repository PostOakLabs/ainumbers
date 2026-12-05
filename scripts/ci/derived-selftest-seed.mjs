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
// yields no hash, which can never equal a recorded one.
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
  const paths = new Set([...u.keys, ...EXTRA_INPUTS]);
  for (const c of COVERED) for (const a of c.artifacts || []) paths.add(String(a).replace(/\/+$/, ''));
  return [...paths];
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
export function decideSeed({ ours, gh, repo, queueRef, download, log = console.log }) {
  if (!ours) return { seeded: false, reason: 'no-local-hash' };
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
    const job = jobs.find((j) => j.name === JOB_NAME);
    if (!job || job.conclusion !== 'success') return { seeded: false, reason: `pr-verdict-${job ? job.conclusion : 'missing'}`, runId: run.id };
    const dir = mkdtempSync(path.join(os.tmpdir(), 'derived-seed-'));
    download(run.id, dir);
    const file = path.join(dir, RECORD_FILE);
    if (!existsSync(file)) return { seeded: false, reason: 'no-record', runId: run.id };
    const rec = JSON.parse(readFileSync(file, 'utf8'));
    if (!rec || rec.schema !== 1 || !/^[0-9a-f]{64}$/.test(String(rec.hash))) return { seeded: false, reason: 'malformed-record', runId: run.id };
    if (String(rec.runId) !== String(run.id) || rec.headSha !== headSha) return { seeded: false, reason: 'record-not-bound-to-run', runId: run.id };
    if (rec.hash !== ours.hash) return { seeded: false, reason: 'hash-differs', runId: run.id };
    return { seeded: true, runId: run.id, reason: 'hash-equal' };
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
    if (!ours) { console.log('derived-selftest-seed: no hash, no record written'); process.exit(0); }
    const dir = process.env.RECORD_DIR;
    mkdirSync(dir, { recursive: true });
    writeFileSync(path.join(dir, RECORD_FILE), JSON.stringify({ schema: 1, hash: ours.hash, inputs: ours.count, runId: process.env.GITHUB_RUN_ID, headSha: process.env.PR_HEAD_SHA }) + '\n');
    console.log(`derived-selftest-seed: recorded derived-inputs-sha256 ${ours.hash} (${ours.count} input paths)`);
  } else if (mode === 'seed') {
    const repo = process.env.REPO;
    const r = decideSeed({
      ours, gh: defaultGh, repo, queueRef: process.env.QUEUE_REF,
      download: (id, dir) => defaultGh(['run', 'download', String(id), '--repo', repo, '--name', ARTIFACT_NAME, '--dir', dir]),
    });
    if (r.seeded) console.log(`seeded from PR run ${r.runId} (derived-inputs hash equal)`);
    else console.log(`derived-selftest-seed: not seeded (${r.reason}); running the full selftest`);
    setOutput('seeded', r.seeded ? 'true' : 'false');
  } else {
    console.log('usage: derived-selftest-seed.mjs record|seed');
  }
  process.exit(0);
}
