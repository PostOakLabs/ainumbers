#!/usr/bin/env node
/**
 * run-mutation-tier-shards.test.mjs — MUTATION-SHARD-BINPACK-1 control for the full-estate
 * scan's shard assignment (binPackShards in run-mutation-tier.mjs).
 *
 * WHAT THIS PROVES. The nightly scan used to give shard i the kernels at sorted positions
 * `p % N === i`, which ignores per-kernel weight: the heavy kernels (timeout bounds up to
 * 500 min) landed together and shards died at the 330-min job timeout. The assignment is now a
 * deterministic longest-first bin-pack on the per-kernel timeout bound. Asserted for two sets:
 *   - the LIVE set: this checkout's kernels + loadConfig() bounds;
 *   - the RAISED set: the live set with the bounds raised by the open PR #3627 (head 227a826553,
 *     read via `git show` of its `kernels/*.mutation.json`; only the bounds are snapshotted
 *     below, never the files).
 * For each: the assignment is a disjoint complete cover, two runs are identical, every shard's
 * summed bound is <= 330 min, with ONE named exception class: a kernel whose OWN bound exceeds
 * 330 min cannot fit any shard, so it must sit alone on its shard. The workflow's matrix,
 * "/N" names, `--shard i N` and `--shard-count N` must all agree with SHARD_COUNT.
 *
 * Run: node scripts/run-mutation-tier-shards.test.mjs
 */
import { readFileSync, readdirSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { binPackShards, SOLO_OVERLIMIT, loadConfig, kernelTimeoutSecondsForKernel } from './run-mutation-tier.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const SHARD_COUNT = 35; // must equal the workflow's matrix length
const LIMIT_S = 330 * 60;

// Snapshot of the bounds PR #3627 (head 227a826553) sets, seconds.
const RAISED = {
  'art-189-markdown-document-converter': 3000, 'art-201-iscc-content-code-generator': 9000,
  'art-279-state-proof-verifier': 3000, 'art-280-reserve-proof-verifier': 3000, 'art-330-tvm-dv01': 3000,
  'art-362-compute-raroc-loan-price': 1500, 'art-583-beacon-seeded-fair-sampling-deriver': 6000,
  'art-653-pta-verifier': 3000, 'ml-01-isolation-forest': 1500, 'ml-03-timeseries-anomaly-detector': 12000,
  'qfa-01-options-greeks': 1500, 'qfa-02-portfolio-var-engine': 12000, 'qfa-04-xva-cva-calculator': 3000,
};

let passed = 0;
let failed = 0;
function test(name, fn) {
  try { fn(); passed++; console.log(`  ✓ ${name}`); } catch (e) { failed++; console.error(`  ✗ ${name}\n      ${e.message}`); }
}
function assert(c, m) { if (!c) throw new Error(m); }

const config = loadConfig(ROOT);
const excluded = config.excludedKernels || {};
const ids = readdirSync(path.join(ROOT, 'chaingraph', 'kernels')).filter((f) => f.endsWith('.kernel.mjs')).map((f) => f.replace(/\.kernel\.mjs$/, '')).sort();
const live = {};
for (const id of ids) live[id] = Object.prototype.hasOwnProperty.call(excluded, id) ? 0 : kernelTimeoutSecondsForKernel(id, {}, config);
const raised = { ...live };
for (const [id, s] of Object.entries(RAISED)) if (id in raised && raised[id] !== 0) raised[id] = Math.max(raised[id], s);

// The solo over-330 kernels are excluded from the bin-pack (the same
// filter run-mutation-tier.mjs applies) and run in their own job.
const packIds = ids.filter((id) => !SOLO_OVERLIMIT.includes(id));
const SOLO_MIN = Math.min(Math.ceil((live['art-703-mandate-authorization-gate'] / 60) * 1.1), 360);

test('SOLO_OVERLIMIT is exactly art-703 (sim-01 parked: 500 min > 360 hosted ceiling)', () => {
  assert(JSON.stringify(SOLO_OVERLIMIT) === JSON.stringify(['art-703-mandate-authorization-gate']), JSON.stringify(SOLO_OVERLIMIT));
  assert(ids.includes('art-703-mandate-authorization-gate'), 'art-703 kernel missing from the estate');
  assert(live['art-703-mandate-authorization-gate'] > LIMIT_S, 'art-703 bound no longer exceeds 330 min; the solo job is unneeded');
});

for (const [label, weights] of [['live set', live], ['raised set (#3627)', raised]]) {
  const a = binPackShards(packIds, weights, SHARD_COUNT);
  const loads = a.map((l) => l.reduce((s, id) => s + weights[id], 0));
  console.log(`  ${label}: per-shard kernels=[${a.map((l) => l.length).join(' ')}] loadMin=[${loads.map((s) => Math.round(s / 60)).join(' ')}]`);
  test(`${label}: art-703 never in a normal shard`, () => {
    for (const id of SOLO_OVERLIMIT) assert(!a.flat().includes(id), `${id} is in a normal shard`);
  });
  test(`${label}: every kernel (sim-01 included) covered exactly once, shards + solo`, () => {
    const flat = [...a.flat(), ...SOLO_OVERLIMIT];
    assert(flat.length === ids.length, `assigned ${flat.length} of ${ids.length}`);
    assert(new Set(flat).size === flat.length, 'a kernel is assigned twice');
    assert([...flat].sort().join() === ids.join(), 'assigned set differs from the kernel set');
    assert(a.flat().includes('sim-01-lcr-nsfr-liquidity-stress-test'), 'sim-01 lost its normal-shard assignment');
  });
  test(`${label}: deterministic`, () => {
    assert(JSON.stringify(a) === JSON.stringify(binPackShards([...packIds].reverse(), weights, SHARD_COUNT)), 'assignment depends on input order');
    assert(JSON.stringify(a) === JSON.stringify(binPackShards(packIds, weights, SHARD_COUNT)), 'two runs differ');
  });
  test(`${label}: every shard fits under 330 min (oversized singletons alone)`, () => {
    a.forEach((list, i) => {
      if (loads[i] <= LIMIT_S) return;
      assert(list.length === 1 && weights[list[0]] > LIMIT_S, `shard ${i} load ${Math.round(loads[i] / 60)} min over 330 with ${list.length} kernel(s)`);
    });
    for (const id of packIds) if (weights[id] > LIMIT_S) assert(a.some((l) => l.length === 1 && l[0] === id), `${id} bound over 330 min must be alone on its shard`);
  });
}

test('binPackShards tie-break: equal weights go lowest shard index, id ascending', () => {
  const r = binPackShards(['b', 'a', 'c', 'd'], { a: 5, b: 5, c: 5, d: 5 }, 2);
  assert(JSON.stringify(r) === JSON.stringify([['a', 'c'], ['b', 'd']]), JSON.stringify(r));
});
test('binPackShards rejects a bad shard count', () => {
  let threw = false;
  try { binPackShards(['a'], { a: 1 }, 0); } catch { threw = true; }
  assert(threw, 'shardCount 0 accepted');
});

test('workflow matrix, names, --shard N and --shard-count N agree with SHARD_COUNT', () => {
  const y = readFileSync(path.join(ROOT, '.github', 'workflows', 'mutation-full-scheduled.yml'), 'utf8');
  const m = /shard: \[([0-9, ]+)\]/.exec(y);
  assert(m, 'matrix shard list not found');
  const list = m[1].split(',').map((s) => Number(s.trim()));
  assert(list.length === SHARD_COUNT && list.every((v, i) => v === i), `matrix lists ${list.length} shards`);
  const ns = [...y.matchAll(/matrix\.shard \}\}\/(\d+)/g)].map((x) => Number(x[1]));
  assert(ns.length >= 2 && ns.every((n) => n === SHARD_COUNT), `"/N" names: ${ns.join(',')}`);
  assert(new RegExp(`--shard \\$\\{\\{ matrix\\.shard \\}\\} ${SHARD_COUNT} `).test(y), '--shard i N mismatch');
  assert(new RegExp(`--shard-count ${SHARD_COUNT + SOLO_OVERLIMIT.length}(\\s|$)`).test(y), '--shard-count mismatch (shards + solo jobs)');
  assert(/timeout-minutes: 330/.test(y), 'timeout-minutes 330 missing');
});

test('workflow carries ONE solo over-330 job for art-703 with timeout min(ceil(bound*1.1),360); sim-01 has none', () => {
  const y = readFileSync(path.join(ROOT, '.github', 'workflows', 'mutation-full-scheduled.yml'), 'utf8');
  const jobs = [...y.matchAll(/^  ([a-z0-9-]*over-330[a-z0-9-]*):\n([\s\S]*?)(?=^  [a-z0-9-]+:\n)/gm)];
  assert(jobs.length === SOLO_OVERLIMIT.length, `over-330 jobs: ${jobs.length}`);
  const [, , body] = [null, jobs[0][1], jobs[0][2]];
  assert(/name: .*over-330/.test(body), 'job display name lacks "over-330"');
  assert(body.includes('--kernel art-703-mandate-authorization-gate'), 'solo job does not run art-703');
  assert(!/sim-01/.test(body), 'sim-01 must not have a solo job');
  const t = /timeout-minutes: (\d+)/.exec(body);
  assert(t && Number(t[1]) === SOLO_MIN && SOLO_MIN <= 360, `solo timeout ${t && t[1]} != ${SOLO_MIN}`);
  assert(/needs: \[mutation-shard, mutation-solo-over-330\]/.test(y), 'summarize must need the solo job');
});

// The CLI is only driven with INVALID shard values here (refused before any Stryker work), so
// this never starts a scan; the old `--shard <i> <n>` two-argument form must still parse.
test('old CLI form `--all --shard i n` still parses (invalid values refused, naming both args)', () => {
  for (const [i, n] of [['35', '35'], ['0', '0'], ['7', '3']]) {
    const r = spawnSync(process.execPath, [path.join(ROOT, 'scripts', 'run-mutation-tier.mjs'), '--all', '--shard', i, n], { encoding: 'utf8', timeout: 60000 });
    assert(r.status === 1 && (r.stderr || '').includes(`invalid --shard ${i} ${n}`), `--shard ${i} ${n}: status=${r.status} ${(r.stderr || '').slice(0, 200)}`);
  }
});

console.log(`\nrun-mutation-tier-shards: ${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
