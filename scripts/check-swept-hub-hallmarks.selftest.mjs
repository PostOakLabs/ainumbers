// check-swept-hub-hallmarks.selftest.mjs: RED+GREEN controls (scratch only).
//   GREEN: the real tree sweeps clean (no mutation).
//   RED:   an em-dash added to the display_name of every hub-swept node in the
//          SCRATCH monolith must make the post-sweep hallmarks run fail, naming
//          a guides/*-hub.html file. The tracked tree is never written.
import { rmSync, readFileSync, readdirSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { buildSweptTree, runHallmarks } from './check-swept-hub-hallmarks.mjs';
import { resolveNodeHubs } from './_hub-categories.mjs';

const REPO = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const fail = (m) => { console.error(`✗ selftest: ${m}`); process.exit(1); };
const probe = resolve(REPO, 'guides', readdirSync(resolve(REPO, 'guides')).find((f) => /-hub\.html$/.test(f)));
const before = readFileSync(probe, 'utf8').length;

const g = await buildSweptTree(REPO);
try {
  const r = runHallmarks(g.tmp);
  if (r.status !== 0) fail(`GREEN control: clean tree reported red:\n${(r.stderr || '').slice(0, 800)}`);
  console.log('✓ selftest GREEN: clean tree sweeps clean');
} finally { rmSync(g.tmp, { recursive: true, force: true }); }

const hubbed = new Set([...resolveNodeHubs(REPO)].filter(([, v]) => v.hubs.length).map(([k]) => k));
const red = await buildSweptTree(REPO, {
  mutateGraph: (graph) => { for (const n of graph.nodes) if (hubbed.has(n.tool_id)) n.display_name = `${n.display_name} — test`; },
});
try {
  const r = runHallmarks(red.tmp);
  const out = `${r.stderr}${r.stdout}`;
  if (r.status === 0) fail('RED control: em-dash in swept display_name passed');
  if (!/guides\/[a-z0-9-]+-hub\.html: \d+ em-dash/.test(out)) fail(`RED control: wrong failure message:\n${out.slice(0, 800)}`);
  console.log('✓ selftest RED: em-dash swept into a hub page fails with the regen message');
} finally { rmSync(red.tmp, { recursive: true, force: true }); }
if (readFileSync(probe, 'utf8').length !== before) fail('tracked hub page changed');
console.log('✓ check-swept-hub-hallmarks selftest passed (tracked tree untouched)');
