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
const rec = (o = {}) => JSON.stringify({ schema: 1, hash: H, runId: '111', headSha: HEAD, ...o });
const dl = (body) => (id, dir) => { if (body !== null) writeFileSync(join(dir, RECORD_FILE), body); };
const run = (o) => decideSeed({ ours, gh: fakeGh(), repo: 'o/r', queueRef: QUEUE, download: dl(rec()), log: () => {}, ...o });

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
  assert(!run({ download: dl(rec({ schema: 2 })) }).seeded, 'schema');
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

console.log(`derived-selftest-seed: ${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
