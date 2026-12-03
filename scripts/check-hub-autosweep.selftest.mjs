#!/usr/bin/env node
/**
 * scripts/check-hub-autosweep.selftest.mjs — RED+GREEN pair for
 * scripts/check-hub-autosweep.mjs (HUB-AUTOSWEEP-GATE-1; GATE-SELFTEST-META-1).
 * Scratch fixture repos prove each check goes RED on its own mutation and
 * GREEN on the control; a real-tree control proves the committed grandfather
 * file covers today's failures.
 */
import assert from 'node:assert/strict';
import { mkdtempSync, mkdirSync, writeFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { evaluate, judge, hubLinkedBasenames, loadGrandfather } from './check-hub-autosweep.mjs';

let failed = 0;
function test(name, fn) {
  try { fn(); console.log(`  ok  ${name}`); } catch (e) { failed++; console.error(`  FAIL ${name}\n       ${e.message}`); }
}

/** nodes: [{id, status?, hub?: [..]|'exempt'|undefined, cluster?}] ; hubs: {slug: html} */
function fixture({ nodes, hubs = {}, clusterHub = {} }) {
  const root = mkdtempSync(join(tmpdir(), 'hub-autosweep-'));
  for (const d of ['chaingraph/hub-categories', 'guides']) mkdirSync(join(root, d), { recursive: true });
  const graph = { nodes: nodes.map((n) => ({ tool_id: n.id, status: n.status ?? 'live', url: `https://ainumbers.co/chaingraph/${n.id}.html` })) };
  writeFileSync(join(root, 'chaingraph/chaingraph.json'), JSON.stringify(graph));
  writeFileSync(join(root, 'chaingraph/hub-categories.json'), JSON.stringify({ C: { order: 1, blurb: 'x', ...clusterHub } }));
  for (const n of nodes) {
    writeFileSync(join(root, `chaingraph/${n.id}.html`), '<html></html>');
    const doc = { category: 'C' };
    if (n.hub === 'exempt') { doc.hubs = []; doc.hub_exempt = 'demonstrator'; }
    else if (n.hub) doc.hubs = n.hub;
    writeFileSync(join(root, `chaingraph/hub-categories/${n.id}.json`), JSON.stringify(doc));
  }
  for (const [slug, html] of Object.entries(hubs)) writeFileSync(join(root, `guides/${slug}-hub.html`), html);
  return root;
}
const withRepo = (spec, fn) => { const r = fixture(spec); try { return fn(r); } finally { rmSync(r, { recursive: true, force: true }); } };

test('GREEN: nodes with a hub page, PR mode', () => withRepo({
  nodes: [{ id: 'art-1', hub: ['topic'] }, { id: 'art-2', hub: ['topic'] }], hubs: { topic: '<a href="x">x</a>' },
}, (repo) => assert.deepEqual(evaluate({ repo }).failures, [])));

test('(d) RED: a live node resolving to no slug', () => withRepo({
  nodes: [{ id: 'art-1' }],
}, (repo) => assert.deepEqual(evaluate({ repo }).failures, ['d:art-1'])));

test('(d) GREEN: hub_exempt node and a non-live node are not failures', () => withRepo({
  nodes: [{ id: 'art-1', hub: 'exempt' }, { id: 'art-2', status: 'deprecated' }],
}, (repo) => assert.deepEqual(evaluate({ repo }).failures, [])));

test('(a) RED: two live nodes on a slug with no hub page', () => withRepo({
  nodes: [{ id: 'art-1', hub: ['topic'] }, { id: 'art-2', hub: ['topic'] }],
}, (repo) => assert.deepEqual(evaluate({ repo }).failures, ['a:topic'])));

test('(a) RED via the cluster default', () => withRepo({
  nodes: [{ id: 'art-1' }, { id: 'art-2' }], clusterHub: { hub: 'topic' },
}, (repo) => assert.deepEqual(evaluate({ repo }).failures, ['a:topic'])));

test('(a) advisory: exactly one node and no hub is PENDING-HUB, not a failure', () => withRepo({
  nodes: [{ id: 'art-1', hub: ['topic'] }],
}, (repo) => { const r = evaluate({ repo }); assert.deepEqual(r.failures, []); assert.equal(r.pending.length, 1); assert.match(r.pending[0], /^PENDING-HUB topic/); }));

test('(b) PR mode: hub exists without an href is satisfied (regen sweeps it)', () => withRepo({
  nodes: [{ id: 'art-1', hub: ['topic'] }, { id: 'art-2', hub: ['topic'] }], hubs: { topic: '<p>none</p>' },
}, (repo) => assert.deepEqual(evaluate({ repo, main: false }).failures, [])));

test('(b) RED in --main: hub without an href to the node page', () => withRepo({
  nodes: [{ id: 'art-1', hub: ['topic'] }, { id: 'art-2', hub: ['topic'] }], hubs: { topic: '<a href="../chaingraph/art-1.html">one</a>' },
}, (repo) => assert.deepEqual(evaluate({ repo, main: true }).failures, ['b:art-2:topic'])));

test('(b) GREEN in --main: every node linked', () => withRepo({
  nodes: [{ id: 'art-1', hub: ['topic'] }, { id: 'art-2', hub: ['topic'] }],
  hubs: { topic: '<a href="../chaingraph/art-1.html">1</a><a href="../chaingraph/art-2.html#x">2</a>' },
}, (repo) => assert.deepEqual(evaluate({ repo, main: true }).failures, [])));

test('hubLinkedBasenames strips hash and query', () => {
  assert.deepEqual([...hubLinkedBasenames('<a href="../tools/a.html?x=1#y">')], ['a.html']);
});

test('grandfather: frozen key is not new; fixed key is STALE; unfrozen key is new', () => {
  const j = judge(['d:art-1', 'a:topic'], new Set(['d:art-1', 'd:gone']));
  assert.deepEqual(j.fresh, ['a:topic']);
  assert.deepEqual(j.stale, ['d:gone']);
  assert.equal(j.grandfathered, 1);
});

test('real tree GREEN control: every PR-mode failure is grandfathered', () => {
  const { failures } = evaluate({});
  assert.deepEqual(judge(failures, loadGrandfather()).fresh, []);
});

if (failed) { console.error(`\n✗ check-hub-autosweep.selftest: ${failed} failure(s).`); process.exit(1); }
console.log('\n✓ check-hub-autosweep.selftest: RED and GREEN both proven.');
