// MQ-DERIVED-SELFTEST-VERDICT-SEED-1 — selftests for scripts/ci/derived-selftest-seed.mjs.
// Seed only on (equal hash + green PR selftest job + record bound to that run and head);
// every other shape must NOT seed so the full selftest runs.
import { writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { hashInputs, decideSeed, prNumberFromQueueRef, derivedInputsHash, JOB_NAME, RECORD_FILE } from './derived-selftest-seed.mjs';

let passed = 0;
let failed = 0;
async function test(name, fn) {
  try { await fn(); passed++; console.log(`  ok ${name}`); }
  catch (e) { failed++; console.error(`  FAIL ${name}\n      ${e.message}`); }
}
function assert(c, m) { if (!c) throw new Error(m); }

const HEAD = 'f'.repeat(40);
const QUEUE = `refs/heads/gh-readonly-queue/main/pr-3550-${'a'.repeat(40)}`;
const H = 'a'.repeat(64);
const ours = { hash: H, count: 3 };

function fakeGh({ conclusion = 'success', runs = [{ id: 111, created_at: '2026-12-05T01:00:00Z' }] } = {}) {
  return (args) => {
    const p = args[1];
    if (p.includes('/pulls/')) return HEAD;
    if (p.includes('/workflows/')) return JSON.stringify({ workflow_runs: runs });
    if (p.includes('/jobs')) return JSON.stringify({ jobs: [{ name: JOB_NAME, conclusion }] });
    throw new Error(`unrouted ${args.join(' ')}`);
  };
}
const REQUIRED = ['e1', 'e2', 'e3'];
const rec = (o = {}) => JSON.stringify({ schema: 2, hash: H, entries: ['e1', 'e2', 'e3'], runId: '111', headSha: HEAD, ...o });
const dl = (body) => (id, dir) => { if (body !== null) writeFileSync(join(dir, RECORD_FILE), body); };
const run = (o) => decideSeed({ ours, gh: fakeGh(), repo: 'o/r', queueRef: QUEUE, download: dl(rec()), required: REQUIRED, log: () => {}, ...o });

await test('queue ref parses', () => {
  assert(prNumberFromQueueRef(QUEUE) === 3550, 'pr number');
  assert(prNumberFromQueueRef('refs/heads/main') === null, 'non queue ref');
});
await test('hashInputs: equal inputs equal hash; one blob change differs; MISSING marker differs', () => {
  const ls = `100644 blob ${'1'.repeat(40)}\tscripts/a.mjs\n100644 blob ${'2'.repeat(40)}\tdir/x.json\n100644 blob ${'3'.repeat(40)}\tdir/y.json`;
  const paths = ['scripts/a.mjs', 'dir'];
  const h1 = hashInputs(paths, ls);
  assert(h1 === hashInputs([...paths].reverse(), ls), 'order independent');
  assert(h1 !== hashInputs(paths, ls.replace('2'.repeat(40), '9'.repeat(40))), 'blob change must change the hash');
  assert(h1 !== hashInputs([...paths, 'gone.mjs'], ls), 'missing path must change the hash');
});
await test('the real input set hashes and is stable', async () => {
  const root = new URL('../..', import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1');
  const a = await derivedInputsHash(root);
  const b = await derivedInputsHash(root);
  assert(a && /^[0-9a-f]{64}$/.test(a.hash) && a.count > 10, 'hash shape');
  assert(a.hash === b.hash, 'stable');
});
await test('equal hash + green PR verdict -> seeded', () => {
  const r = run({});
  assert(r.seeded === true && r.runId === 111, JSON.stringify(r));
});
await test('different hash -> full run', () => {
  const r = run({ download: dl(rec({ hash: 'b'.repeat(64) })) });
  assert(!r.seeded && r.reason === 'hash-differs', JSON.stringify(r));
});
await test('PR verdict red -> full run', () => {
  const r = run({ gh: fakeGh({ conclusion: 'failure' }) });
  assert(!r.seeded && r.reason === 'pr-verdict-failure', JSON.stringify(r));
});
await test('PR verdict skipped -> full run', () => {
  assert(!run({ gh: fakeGh({ conclusion: 'skipped' }) }).seeded, 'skipped must not seed');
});
await test('no PR run -> full run', () => {
  assert(!run({ gh: fakeGh({ runs: [] }) }).seeded, 'no run');
});
await test('record missing -> full run', () => {
  const r = run({ download: dl(null) });
  assert(!r.seeded && r.reason === 'no-record', JSON.stringify(r));
});
await test('tampered record (wrong run id / head / malformed / not JSON) -> full run', () => {
  assert(!run({ download: dl(rec({ runId: '999' })) }).seeded, 'run id');
  assert(!run({ download: dl(rec({ headSha: 'e'.repeat(40) })) }).seeded, 'head');
  assert(!run({ download: dl(rec({ hash: 'zz' })) }).seeded, 'hash shape');
  assert(!run({ download: dl(rec({ schema: 1 })) }).seeded, 'old schema');
  assert(!run({ download: dl(rec({ entries: undefined })) }).seeded, 'no entries');
  assert(!run({ download: dl('{not json') }).seeded, 'not json');
});
await test('download or API error -> full run', () => {
  assert(!run({ download: () => { throw new Error('boom'); } }).seeded, 'download error');
  assert(!run({ gh: () => { throw new Error('api down'); } }).seeded, 'api error');
});
await test('no local hash / not a queue ref -> full run', () => {
  assert(!run({ ours: null }).seeded, 'no hash');
  assert(!run({ queueRef: 'refs/heads/main' }).seeded, 'not queue');
});

// PR-3565-CURE-1 (b): the PR run is entry-scoped; a recorded set that misses an entry merge_group selects
await test('(b) entry-scoped PR run missing an entry merge_group selects -> full run', () => {
  const r = run({ download: dl(rec({ entries: ['e1'] })) });
  assert(!r.seeded && /^coverage-gap: 2 of 3/.test(r.reason), JSON.stringify(r));
  assert(!run({ download: dl(rec({ entries: [] })) }).seeded, 'empty set');
  assert(!run({ required: [] }).seeded && !run({ required: undefined }).seeded, 'no required set');
});
// (c) full coverage (superset ok) + equal hash + green -> reuse
await test('(c) full coverage + equal hash + green -> reuse', () => {
  const r = run({ download: dl(rec({ entries: ['e3', 'e2', 'e1', 'extra'] })) });
  assert(r.seeded === true && r.reason === 'hash-equal-full-coverage', JSON.stringify(r));
});
// (a) data-only change: a generator input file changes with no script change
await test('(a) data-only change under a data root changes the hash; a new data file is caught', async () => {
  const { DATA_INPUT_ROOTS, inputPaths } = await import('./derived-selftest-seed.mjs');
  const root = new URL('../..', import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1');
  const paths = await inputPaths(root);
  for (const d of ['data', 'registry', 'mcp', 'manifests', 'guides', 'chaingraph', '.well-known']) {
    assert(DATA_INPUT_ROOTS.includes(d) && paths.includes(d), `root ${d} must be a hashed input`);
  }
  const ls = `100644 blob ${'1'.repeat(40)}\tscripts/a.mjs\n100644 blob ${'2'.repeat(40)}\tdata/vintages.json`;
  const base = hashInputs(['scripts/a.mjs', 'data'], ls);
  assert(base !== hashInputs(['scripts/a.mjs', 'data'], ls.replace('2'.repeat(40), '8'.repeat(40))), 'edited data file must differ');
  assert(base !== hashInputs(['scripts/a.mjs', 'data'], `${ls}\n100644 blob ${'4'.repeat(40)}\tdata/new.json`), 'new data file must differ');
  assert(base !== hashInputs(['scripts/a.mjs', 'data'], ls.split('\n')[0]), 'deleted data file must differ');
  assert(hashInputs(['scripts/a.mjs'], ls) === hashInputs(['scripts/a.mjs'], ls.replace('2'.repeat(40), '8'.repeat(40))), 'control: without the root a data edit is invisible (the old bug)');
});

// (D1/D2) gate scripts reached only by dynamic import() or spawn sit outside the static closure,
// so each is a named hashed input: membership, and a change to only that script changes the hash.
const DYNAMIC_GATE_SCRIPTS = [
  'scripts/check-chain-edge-contracts.mjs',
  'scripts/check-chain-l2-contracts.mjs',
  'scripts/check-kernel-determinism.mjs',
];
for (const script of DYNAMIC_GATE_SCRIPTS) {
  await test(`(D1/D2) ${script} is in inputPaths()`, async () => {
    const { inputPaths } = await import('./derived-selftest-seed.mjs');
    const root = new URL('../..', import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1');
    const paths = await inputPaths(root);
    assert(paths.includes(script), `${script} must be a hashed input`);
  });
  await test(`(D1/D2) changing only ${script} changes the hash`, async () => {
    const { inputPaths } = await import('./derived-selftest-seed.mjs');
    const root = new URL('../..', import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1');
    const paths = await inputPaths(root);
    const ls = paths.map((p, i) => `100644 blob ${String(i % 10).repeat(40)}\t${p}`).join('\n');
    const base = hashInputs(paths, ls);
    const mutated = ls.split('\n').map((l) => (l.endsWith(`\t${script}`) ? l.replace(/blob \d+/, `blob ${'e'.repeat(40)}`) : l)).join('\n');
    assert(mutated !== ls, 'mutation applied');
    assert(base !== hashInputs(paths, mutated), `edit of ${script} must change the hash`);
  });
}

// (D3/D4) trust-signal fixtures read by readFileSync and the harness that invokes the selftest.
const D3_D4_INPUTS = [
  'scripts/kernel-determinism-allowlist.json',
  'scripts/register-rekor.fixtures.json',
  'scripts/citation-drift-baseline.json',
  'ocg-conformance/vectors/manifest.json',
  'scripts/run-gate.mjs',
  'scripts/ci/run-gate.mjs',
  'scripts/preflight.mjs',
  '.github/workflows/scripts-verify.yml',
];
for (const input of D3_D4_INPUTS) {
  await test(`(D3/D4) ${input} is in inputPaths() and an edit changes the hash`, async () => {
    const { inputPaths } = await import('./derived-selftest-seed.mjs');
    const root = new URL('../..', import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1');
    const paths = await inputPaths(root);
    assert(paths.includes(input), `${input} must be a hashed input`);
    const ls = paths.map((p, i) => `100644 blob ${String(i % 10).repeat(40)}\t${p}`).join('\n');
    const mutated = ls.split('\n').map((l) => (l.endsWith(`\t${input}`) ? l.replace(/blob \d+/, `blob ${'e'.repeat(40)}`) : l)).join('\n');
    assert(mutated !== ls, 'mutation applied');
    assert(hashInputs(paths, ls) !== hashInputs(paths, mutated), `edit of ${input} must change the hash`);
  });
}

// (D5) a re-run: the job with the greatest run_attempt decides, whatever order the API returns.
function ghWithJobs(jobs) {
  return (args) => {
    const p = args[1];
    if (p.includes('/pulls/')) return HEAD;
    if (p.includes('/workflows/')) return JSON.stringify({ workflow_runs: [{ id: 111, created_at: '2026-12-05T01:00:00Z' }] });
    if (p.includes('/jobs')) return JSON.stringify({ jobs });
    throw new Error(`unrouted ${args.join(' ')}`);
  };
}
await test('(D5) green attempt 1 + red attempt 2 -> full run (either order)', () => {
  const g = { name: JOB_NAME, conclusion: 'success', run_attempt: 1 };
  const r2 = { name: JOB_NAME, conclusion: 'failure', run_attempt: 2 };
  for (const jobs of [[g, r2], [r2, g]]) {
    const r = run({ gh: ghWithJobs(jobs) });
    assert(!r.seeded && r.reason === 'pr-verdict-failure', JSON.stringify(r));
  }
});
await test('(D5) red attempt 1 + green attempt 2 -> seeded (latest attempt wins)', () => {
  const r1 = { name: JOB_NAME, conclusion: 'failure', run_attempt: 1 };
  const g = { name: JOB_NAME, conclusion: 'success', run_attempt: 2 };
  for (const jobs of [[r1, g], [g, r1]]) {
    const r = run({ gh: ghWithJobs(jobs) });
    assert(r.seeded === true, JSON.stringify(r));
  }
});

console.log(`derived-selftest-seed: ${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
