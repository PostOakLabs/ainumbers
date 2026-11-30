#!/usr/bin/env node
/**
 * scripts/ci/scripts-verify-required.test.mjs — QUEUE-SELFTEST-OWN-JOB-1 (2026-11-30).
 *
 * Truth table for the `scripts-verify / required` reporter in
 * .github/workflows/scripts-verify.yml. It does not re-implement the rule: it
 * extracts the reporter job's `Report` step `run:` block from the workflow text and
 * executes it under bash with the env the job sets (EVENT_NAME, HIT, RESULT,
 * TIER_RESULT, DSELF_RESULT), across event x result combinations, and asserts the
 * exit code. A workflow edit that loosens the rule (for example lets merge_group pass
 * with the derived-selftest job `skipped`) fails here.
 *
 * The silent-pass trap this guards: the reporter treats `skipped` as a pass for the
 * shard legs. The derived-selftest job is the one leg the shards stop running on
 * merge_group / workflow_dispatch, so there a `skipped` (or failure, cancelled, empty)
 * selftest must red the required context.
 *
 * Usage: node scripts/ci/scripts-verify-required.test.mjs
 * Exit 0 = every row matched; 1 = a row mismatched or the block could not be found.
 */
import { readFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const WF = join(ROOT, '.github', 'workflows', 'scripts-verify.yml');

/** The reporter's `run: |` body, dedented. Throws when the shape is not found. */
export function extractReporterScript(text) {
  const lines = text.split(/\r?\n/);
  const job = lines.findIndex((l) => /^ {2}scripts-verify-required:\s*$/.test(l));
  if (job === -1) throw new Error('job scripts-verify-required not found');
  let end = lines.length;
  for (let i = job + 1; i < lines.length; i++) if (/^ {2}\S/.test(lines[i])) { end = i; break; }
  const step = lines.slice(job, end).findIndex((l) => /^ {6}- name: Report\s*$/.test(l));
  if (step === -1) throw new Error('Report step not found in scripts-verify-required');
  const from = job + step;
  const run = lines.slice(from, end).findIndex((l) => /^ {8}run: \|\s*$/.test(l));
  if (run === -1) throw new Error('Report step has no `run: |` block');
  const body = [];
  for (let i = from + run + 1; i < end; i++) {
    const l = lines[i];
    if (l.trim() === '') { body.push(''); continue; }
    if (!l.startsWith(' '.repeat(10))) break;
    body.push(l.slice(10));
  }
  if (!body.length) throw new Error('empty reporter body');
  return body.join('\n') + '\n';
}

function runReporter(script, env) {
  const r = spawnSync('bash', ['-c', script], {
    env: { PATH: process.env.PATH, ...env },
    encoding: 'utf8',
  });
  if (r.error) throw new Error(`bash not runnable: ${r.error.message}`);
  return r.status;
}

// [event, hit, scripts-verify, tier-shard, derived-selftest, expected exit, why]
const S = 'success', K = 'skipped', F = 'failure', C = 'cancelled', E = '';
export const TABLE = [
  // merge_group, relevant diff: the selftest job must be exactly success.
  ['merge_group', 'true', S, S, S, 0, 'all legs green'],
  ['merge_group', 'true', S, K, S, 0, 'tier shards skipped (no kernels), selftest green'],
  ['merge_group', 'true', S, S, K, 1, 'selftest SKIPPED while shards ran: the silent-pass trap'],
  ['merge_group', 'true', S, S, F, 1, 'selftest failed'],
  ['merge_group', 'true', S, S, C, 1, 'selftest cancelled (90-min timeout or fail-fast)'],
  ['merge_group', 'true', S, S, E, 1, 'selftest result empty (never reported)'],
  ['merge_group', 'true', F, S, S, 1, 'a preflight shard failed'],
  ['merge_group', 'true', S, C, S, 1, 'a tier shard cancelled'],
  // merge_group, irrelevant diff or dead group: every substantive leg skips together.
  ['merge_group', 'false', K, K, K, 0, 'irrelevant diff, all skipped'],
  ['merge_group', '', K, K, K, 0, 'dead queue group (relevant skipped), all skipped'],
  ['merge_group', 'false', K, K, S, 1, 'selftest ran on an irrelevant diff: if: drifted'],
  // workflow_dispatch takes the merge_group path (the RED control rides it).
  ['workflow_dispatch', 'true', S, S, S, 0, 'dispatch, all green'],
  ['workflow_dispatch', 'true', S, S, F, 1, 'dispatch, planted selftest failure'],
  ['workflow_dispatch', 'true', S, S, K, 1, 'dispatch, selftest skipped'],
  // pull_request and workflow_run: the shards carry the selftest; the job must skip.
  ['pull_request', 'true', S, S, K, 0, 'PR, selftest inside the shards, job skipped'],
  ['pull_request', 'false', K, K, K, 0, 'irrelevant PR / draft, all skipped'],
  ['pull_request', 'true', S, S, S, 1, 'PR, job ran: if: drifted'],
  ['pull_request', 'true', F, S, K, 1, 'PR, a shard failed'],
  ['workflow_run', 'true', S, S, K, 0, 'main regen completion, selftest inside the shards'],
  ['workflow_run', 'true', K, K, K, 0, 'superseded first completion, all skipped'],
  ['workflow_run', 'true', S, S, F, 1, 'main, job ran and failed: if: drifted'],
];

function main() {
  let script;
  try {
    script = extractReporterScript(readFileSync(WF, 'utf8'));
  } catch (e) {
    console.error(`✗ could not extract the reporter block: ${e.message}`);
    process.exit(1);
  }
  let bad = 0;
  console.log('event             | hit   | shards    | tier      | selftest  | exit (want) | case');
  for (const [ev, hit, r, t, d, want, why] of TABLE) {
    const got = runReporter(script, { EVENT_NAME: ev, HIT: hit, RESULT: r, TIER_RESULT: t, DSELF_RESULT: d });
    const ok = got === want;
    if (!ok) bad++;
    const p = (s, n) => String(s === '' ? '<empty>' : s).padEnd(n);
    console.log(`${p(ev, 17)} | ${p(hit, 5)} | ${p(r, 9)} | ${p(t, 9)} | ${p(d, 9)} | ${got} (${want}) ${ok ? '✓' : '✗'} | ${why}`);
  }
  console.log(`scripts-verify-required truth table: ${TABLE.length - bad}/${TABLE.length} rows match`);
  process.exit(bad ? 1 : 0);
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) main();
