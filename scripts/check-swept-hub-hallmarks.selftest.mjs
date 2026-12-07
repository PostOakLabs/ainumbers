// check-swept-hub-hallmarks.selftest.mjs: RED+GREEN controls (scratch only).
//   GREEN: the real tree sweeps clean (no mutation), sweep verdict sound.
//   RED:   an em-dash added to the display_name of every hub-swept node in the
//          SCRATCH monolith must make the post-sweep hallmarks run fail, naming
//          a guides/*-hub.html file. The tracked tree is never written.
//   D1 RED: zero hubs / empty assembled graph must fail closed.
//   D2 RED: a sweep with dead hrefs or a skipped page must fail.
//   D3 RED: a build code planted in a live node description that the
//          re-derived sitemap.html carries must fail, naming sitemap.html.
import { rmSync, readFileSync, readdirSync, existsSync, rmSync as rm, mkdtempSync, mkdirSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { spawnSync } from 'node:child_process';
import { resolve, dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { buildSweptTree, runHallmarks, sweepProblems, copyScriptsTree } from './check-swept-hub-hallmarks.mjs';
import { resolveNodeHubs } from './_hub-categories.mjs';

const REPO = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const fail = (m) => { console.error(`✗ selftest: ${m}`); process.exit(1); };
const probe = resolve(REPO, 'guides', readdirSync(resolve(REPO, 'guides')).find((f) => /-hub\.html$/.test(f)));
const before = readFileSync(probe, 'utf8').length;
let controls = 0;

const g = await buildSweptTree(REPO);
try {
  const r = runHallmarks(g.tmp);
  if (r.status !== 0) fail(`GREEN control: clean tree reported red:\n${(r.stderr || '').slice(0, 800)}`);
  const pr = sweepProblems(g);
  if (pr.length) fail(`GREEN control: clean tree has sweep problems: ${pr.join(' | ')}`);
  if (g.sitemap.status !== 0) fail(`GREEN control: sitemap scratch re-derive failed: ${g.sitemap.out.slice(0, 600)}`);
  console.log(`✓ selftest GREEN: clean tree sweeps clean (${g.hubs} hubs, ${g.nodeCount} nodes, sitemap re-derived)`);
  controls++;
} finally { rmSync(g.tmp, { recursive: true, force: true }); }

const hubbed = new Set([...resolveNodeHubs(REPO)].filter(([, v]) => v.hubs.length).map(([k]) => k));
const red = await buildSweptTree(REPO, {
  withSitemap: false,
  mutateGraph: (graph) => { for (const n of graph.nodes) if (hubbed.has(n.tool_id)) n.display_name = `${n.display_name} — test`; },
});
try {
  const r = runHallmarks(red.tmp);
  const out = `${r.stderr}${r.stdout}`;
  if (r.status === 0) fail('RED control: em-dash in swept display_name passed');
  if (!/guides\/[a-z0-9-]+-hub\.html: \d+ em-dash/.test(out)) fail(`RED control: wrong failure message:\n${out.slice(0, 800)}`);
  console.log('✓ selftest RED: em-dash swept into a hub page fails with the regen message');
  controls++;
} finally { rmSync(red.tmp, { recursive: true, force: true }); }

// D1: zero hubs and an empty assembled graph fail closed (pure verdict + a real empty-graph build).
if (!sweepProblems({ hubs: 0, targets: 0, nodeCount: 5, dead: [], skipped: [] }).some((p) => /no hub pages/.test(p))) fail('D1 RED control: hubs=0 passed');
const empty = await buildSweptTree(REPO, { withSitemap: false, mutateGraph: (graph) => { graph.nodes = []; } });
try {
  const pr = sweepProblems(empty);
  if (!pr.some((p) => /assembled graph is empty/.test(p))) fail(`D1 RED control: empty graph passed: ${pr.join(' | ')}`);
  console.log('✓ selftest D1 RED: zero hubs and an empty assembled graph fail closed');
  controls++;
} finally { rmSync(empty.tmp, { recursive: true, force: true }); }

// D2: dead emitted href and a skipped page both fail; a member note alone does not.
if (!sweepProblems({ hubs: 3, targets: 3, nodeCount: 5, dead: ['x-hub: dead href tools/x.html'], skipped: [] }).length) fail('D2 RED control: dead href passed');
const skip = await buildSweptTree(REPO, { withSitemap: false, beforeSweep: (tmp) => { rm(join(tmp, 'guides', readdirSync(join(tmp, 'guides')).find((f) => /-hub\.html$/.test(f))), { force: true }); } });
try {
  const pr = sweepProblems(skip);
  if (!pr.some((p) => /page\(s\) skipped/.test(p))) fail(`D2 RED control: a skipped hub page passed: ${pr.join(' | ')}`);
  if (sweepProblems({ hubs: 3, targets: 3, nodeCount: 5, dead: [], skipped: ['slug: art-1: node is not live; skipped'] }).length) fail('D2 control: a member note alone must stay informational');
  console.log('✓ selftest D2 RED: dead href and skipped hub page fail; member notes stay informational');
  controls++;
} finally { rmSync(skip.tmp, { recursive: true, force: true }); }

// D3: a build code in a (non-hubbed) live node description reaches only the re-derived sitemap.html.
const d3 = await buildSweptTree(REPO, {
  mutateGraph: (graph) => {
    const n = graph.nodes.find((x) => x.status === 'live' && !hubbed.has(x.tool_id) && x.description && /^https:\/\/ainumbers\.co\//.test(x.url || ''));
    n.description = `Wave 7 ${n.description}`;
  },
});
try {
  const r = runHallmarks(d3.tmp);
  const out = `${r.stderr}${r.stdout}`;
  if (r.status === 0) fail('D3 RED control: a hallmark planted in a sitemap.html description passed');
  if (!/sitemap\.html/.test(out)) fail(`D3 RED control: failure did not name sitemap.html:\n${out.slice(0, 800)}`);
  console.log('✓ selftest D3 RED: hallmark in a sitemap.html description fails, naming sitemap.html');
  controls++;
} finally { rmSync(d3.tmp, { recursive: true, force: true }); }

// D4: a dot-dir under scripts/ (the parity test's old scratch dir) is never copied, so a dir that
// is created and deleted mid-copy cannot ENOENT the copy; real files and lib/ still copy.
const d4 = mkdtempSync(join(tmpdir(), 'copy-race-'));
try {
  const src = join(d4, 'scripts');
  mkdirSync(join(src, '.parity-selftest-fixtures', 'run-x'), { recursive: true });
  mkdirSync(join(src, 'lib'), { recursive: true });
  writeFileSync(join(src, 'a.mjs'), 'x');
  writeFileSync(join(src, 'lib', 'b.mjs'), 'y');
  writeFileSync(join(src, '.parity-selftest-fixtures', 'run-x', 'f.mjs'), 'z');
  const dest = join(d4, 'out');
  copyScriptsTree(src, dest);
  if (existsSync(join(dest, '.parity-selftest-fixtures'))) fail('D4 control: dot-dir was copied');
  if (!existsSync(join(dest, 'a.mjs')) || !existsSync(join(dest, 'lib', 'b.mjs'))) fail('D4 control: regular files/lib not copied');
  // vanishing dot-dir: remove it between the listing and the copy (simulated by deleting it before the copy)
  rmSync(join(src, '.parity-selftest-fixtures'), { recursive: true, force: true });
  copyScriptsTree(src, join(d4, 'out2'));
  if (!existsSync(join(d4, 'out2', 'lib', 'b.mjs'))) fail('D4 control: copy after dot-dir vanished lost files');
  console.log('✓ selftest D4: scripts/ copy skips dot-dirs and survives a vanished scratch dir');
  controls++;
} finally { rmSync(d4, { recursive: true, force: true }); }

if (readFileSync(probe, 'utf8').length !== before) fail('tracked hub page changed');

// TEMP-DIR-LEAK-CLEANUP-1: no scratch dir survives (a) a normal build+dispose, (b) a build that throws
// mid-way, (c) a process that calls process.exit() while the dir is still tracked (the gate's red path).
const scratchDirs = [g.tmp, red.tmp, empty.tmp, skip.tmp, d3.tmp];
if (scratchDirs.some((d) => existsSync(d))) fail(`LEAK (a): a scratch dir survived the normal build+cleanup: ${scratchDirs.filter((d) => existsSync(d)).join(', ')}`);
let thrown = null;
try { await buildSweptTree(REPO, { withSitemap: false, beforeSweep: (tmp) => { thrown = tmp; throw new Error('selftest boom'); } }); } catch (e) { if (e.message !== 'selftest boom') throw e; }
if (!thrown) fail('LEAK (b) control: the throwing hook never ran');
if (existsSync(thrown)) fail(`LEAK (b): a build that threw left ${thrown} behind`);
const childCode = `import { mkdtempSync, writeFileSync } from 'node:fs'; import { tmpdir } from 'node:os'; import { join } from 'node:path';
import { trackScratch } from ${JSON.stringify(pathToFileURL(join(REPO, 'scripts', 'check-swept-hub-hallmarks.mjs')).href)};
const d = trackScratch(mkdtempSync(join(tmpdir(), 'swept-hubs-selftest-'))); writeFileSync(join(d, 'x'), '1'); console.log(d); process.exit(1);`;
const child = spawnSync(process.execPath, ['--input-type=module', '-e', childCode], { encoding: 'utf8' });
const exitDir = (child.stdout || '').trim();
if (child.status !== 1 || !exitDir) fail(`LEAK (c) control: child did not exit 1 with a dir: status=${child.status} ${child.stderr}`);
if (existsSync(exitDir)) { rmSync(exitDir, { recursive: true, force: true }); fail(`LEAK (c): process.exit() left ${exitDir} behind`); }
controls += 3;
console.log('✓ selftest LEAK: no scratch dir left after a normal run, a thrown build, or process.exit()');
console.log(`✓ check-swept-hub-hallmarks selftest passed: ${controls} controls (GREEN, em-dash RED, D1, D2, D3, D4, 3 leak), tracked tree untouched`);
