#!/usr/bin/env node
// check-swept-hub-hallmarks.mjs (HUB-COPY-HALLMARKS-PR-PARITY-1, 2026-12-01)
//
// PR-side copy of what main's derived regen does to the hub pages, then the
// same copy-hallmarks gate on the result.
//
// THE HOLE THIS CLOSES. scripts/gen-guides-hub-nodes.mjs (the ONE main-side
// writer) sweeps every live node's display_name plus the first sentence of its
// description into the guides/*-hub.html cards. On a pull request nobody runs
// it (the regen workflow owns it, SO #35), so the PR's committed hub pages never
// carry the new node copy, and `check-copy-hallmarks.mjs` judges bytes that
// lack it. After merge main's regen sweeps the copy in, runs the same gate
// (derived-artifacts-regen.yml "Validate the regenerated reader-facing copy")
// and goes red. #3478: green PR checks, then 3 hubs red on main.
//
// WHAT THIS DOES, READ-ONLY ON THE TRACKED TREE:
//   1. assemble the monolith from the PR's shards into a scratch dir
//      (assemble-chaingraph.mjs --out, the merge_group job's own mechanism);
//   2. sweep EVERY guides/*-hub.html into scratch, with the sweep's graph read
//      overlaid through DERIVED_ROOT (the writer's inputsFor honours it);
//   3. run the scratch copy of check-copy-hallmarks.mjs over the scratch tree:
//      same rules, same baselines, whole-scan (regen) mode, never --update.
// Nothing under the working tree is written. The scratch dir is removed on exit.
//
//   node scripts/check-swept-hub-hallmarks.mjs            # gate; exit 1 on a hallmark hit
//   node scripts/check-swept-hub-hallmarks.mjs --selftest # RED+GREEN controls in scratch

import { mkdtempSync, mkdirSync, cpSync, rmSync, existsSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { resolve, join, dirname, relative } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { spawnSync } from 'node:child_process';
import { gitEnv } from './_git-env-lib.mjs';

const REPO = resolve(dirname(fileURLToPath(import.meta.url)), '..');

// TEMP-DIR-LEAK-CLEANUP-1: every scratch dir this module makes is tracked and removed on ANY
// exit path. main()'s process.exit(1) inside its try skipped the finally block, so a red run
// left the whole mirrored tree behind (218 dirs / 4.5 GB measured 2026-12-02). One exit/signal
// listener sweeps whatever is still tracked; disposeSweptTree() removes one and untracks it.
const LIVE_SCRATCH = new Set();
let scratchHooksInstalled = false;
function sweepLiveScratch() {
  for (const d of LIVE_SCRATCH) { try { rmSync(d, { recursive: true, force: true }); } catch { /* best effort */ } }
  LIVE_SCRATCH.clear();
}
export function trackScratch(dir) {
  LIVE_SCRATCH.add(dir);
  if (!scratchHooksInstalled) {
    scratchHooksInstalled = true;
    process.on('exit', sweepLiveScratch);
    for (const sig of ['SIGINT', 'SIGTERM']) process.on(sig, () => { sweepLiveScratch(); process.exit(sig === 'SIGINT' ? 130 : 143); });
  }
  return dir;
}
export function disposeSweptTree(dir) {
  try { rmSync(dir, { recursive: true, force: true }); } catch { /* the exit listener retries */ }
  if (!existsSync(dir)) LIVE_SCRATCH.delete(dir);
}

/** Build the scratch tree for `repo`. Returns { tmp, swept, hubs }. The caller owns disposeSweptTree(tmp); a throw here removes it. */
export async function buildSweptTree(repo = REPO, opts = {}) {
  const tmp = trackScratch(mkdtempSync(join(tmpdir(), 'swept-hubs-')));
  try {
    return await buildSweptTreeIn(tmp, repo, opts);
  } catch (e) {
    disposeSweptTree(tmp);
    throw e;
  }
}

/**
 * cpSync filter for the scripts/ tree: refuse any path segment starting with "."
 * below the source root. Parallel gates (check-derived-declare-parity.test) may
 * create and delete dot-dir scratch under scripts/ mid-copy (ENOENT race).
 */
export function scriptsCopyFilter(srcRoot) {
  const root = resolve(srcRoot);
  return (src) => {
    const rel = relative(root, resolve(src));
    return !rel.split(/[\\/]/).some((seg) => seg.startsWith('.') && seg !== '.' && seg !== '..');
  };
}

/** cpSync of scripts/ that skips dot-dirs and tolerates an entry vanishing mid-copy (one retry). */
export function copyScriptsTree(srcDir, destDir, opts = {}) {
  const run = () => cpSync(srcDir, destDir, { recursive: true, filter: scriptsCopyFilter(srcDir), ...opts });
  try { run(); } catch (e) {
    if (e && e.code === 'ENOENT') run(); else throw e;
  }
}

async function buildSweptTreeIn(tmp, repo, { mutateGraph, beforeSweep, withSitemap = true } = {}) {
  // 1. assembled monolith from the shards, scratch only.
  mkdirSync(join(tmp, 'chaingraph', 'graph'), { recursive: true });
  const asm = spawnSync(process.execPath, ['scripts/assemble-chaingraph.mjs', '--out', join(tmp, 'chaingraph', 'chaingraph.json')], {
    cwd: repo, encoding: 'utf8', env: { ...process.env, DERIVED_ROOT: '' },
  });
  if (asm.status !== 0) throw new Error(`assemble-chaingraph --out failed (exit ${asm.status}): ${(asm.stderr || asm.stdout || '').slice(0, 600)}`);
  if (mutateGraph) { // selftest hook: scratch monolith only, never a tracked file
    const p = join(tmp, 'chaingraph', 'chaingraph.json');
    const g = JSON.parse(readFileSync(p, 'utf8'));
    mutateGraph(g);
    writeFileSync(p, JSON.stringify(g));
  }
  // 2. the files the scratch copy of the hallmarks gate reads.
  cpSync(join(repo, 'chaingraph', 'graph', 'nodes'), join(tmp, 'chaingraph', 'graph', 'nodes'), { recursive: true });
  mkdirSync(join(tmp, 'scripts'), { recursive: true });
  // whole scripts/ tree (lib/ included): the sitemap writer's import graph reaches scripts/lib
  copyScriptsTree(join(repo, 'scripts'), join(tmp, 'scripts'));
  if (existsSync(join(repo, 'mcp', 'showcase-prompts.json'))) {
    mkdirSync(join(tmp, 'mcp'), { recursive: true });
    cpSync(join(repo, 'mcp', 'showcase-prompts.json'), join(tmp, 'mcp', 'showcase-prompts.json'));
  }
  // 3. sweep. The writer reads the graph through DERIVED_ROOT (scratch) and the
  // pages/shards from the real repo; it writes only into <tmp>/guides.
  mkdirSync(join(tmp, 'guides'), { recursive: true });
  const hubs = readdirSync(join(repo, 'guides')).filter((f) => /-hub\.html$/.test(f)).sort();
  for (const h of hubs) cpSync(join(repo, 'guides', h), join(tmp, 'guides', h));
  if (beforeSweep) beforeSweep(tmp); // selftest hook: scratch only
  process.env.DERIVED_ROOT = tmp;
  const gen = await import(pathToFileURL(join(repo, 'scripts', 'gen-guides-hub-nodes.mjs')).href + `?scratch=${Date.now()}-${Math.random()}`); // fresh module: its input cache is keyed by repo only
  const res = gen.run({ apply: true, dir: join(tmp, 'guides'), targets: gen.hubNodePages(repo), repo });
  const graphNodes = JSON.parse(readFileSync(join(tmp, 'chaingraph', 'chaingraph.json'), 'utf8')).nodes;
  // 4. D3: main's regen also re-derives sitemap.html from the node copy
  // (gen-sitemap-html, 160-char descriptions). Run a scratch copy of the writer
  // over a scratch mini-repo so the hallmarks gate judges it too.
  const sitemap = withSitemap ? deriveSitemap(repo, tmp) : undefined; // selftest D1/D2 builds judge the sweep verdict only
  return { tmp, swept: res.changed, hubs: hubs.length, dead: res.dead, skipped: res.skipped, targets: res.targets, nodeCount: Array.isArray(graphNodes) ? graphNodes.length : 0, sitemap };
}

/** Scratch-only re-derive of sitemap.html. Returns { status, out }. */
function deriveSitemap(repo, tmp) {
  for (const f of readdirSync(repo, { withFileTypes: true })) {
    if (f.isFile() && f.name.endsWith('.html')) cpSync(join(repo, f.name), join(tmp, f.name)); // tools.html, sitemap.html, root pages
  }
  // The writer's import graph reaches many top-level dirs (agent-kit/, chaingraph/_page-chrome.mjs, ...):
  // mirror every top-level dir except VCS/worktree/scratch ones. force:false keeps what is already in
  // scratch (the assembled chaingraph.json, the swept guides/), so nothing swept is clobbered.
  const SKIP = new Set(['.git', '.wt', '.claude', '.worktrees', 'node_modules', '.tmp', 'logs']);
  for (const d of readdirSync(repo, { withFileTypes: true })) {
    if (d.isDirectory() && d.name === 'scripts') copyScriptsTree(join(repo, d.name), join(tmp, d.name), { force: false, errorOnExist: false });
    else if (d.isDirectory() && !SKIP.has(d.name)) cpSync(join(repo, d.name), join(tmp, d.name), { recursive: true, force: false, errorOnExist: false });
  }
  // Parts of the import graph (gen-hub-scenes hubScenePages) enumerate pages with `git ls-files`: give the scratch
  // mirror its own throwaway index (inside <tmp>/.git, removed with the dir; never the checkout's).
  for (const args of [['init', '-q'], ['add', '--', '*.html']]) {
    const g = spawnSync('git', ['-c', 'core.autocrlf=false', '-c', 'core.safecrlf=false', ...args], { cwd: tmp, encoding: 'utf8', maxBuffer: 1 << 28, env: gitEnv() });
    if (g.status !== 0) return { status: g.status ?? 1, out: `git ${args[0]} in scratch failed: ${(g.stderr || g.stdout || '').split('\n').filter((l) => !/^warning:/.test(l)).slice(0, 8).join(' | ')}` };
  }
  const r = spawnSync(process.execPath, [join(tmp, 'scripts', 'gen-sitemap-html.mjs')], { cwd: tmp, encoding: 'utf8', env: { ...process.env, DERIVED_ROOT: tmp } });
  return { status: r.status, out: `${r.stderr || ''}${r.stdout || ''}` };
}

/** Fail-closed verdict on a sweep. Returns an array of problem strings (empty = sound). */
export function sweepProblems({ hubs, targets, nodeCount, dead = [], skipped = [], sitemap }) {
  const p = [];
  if (!(hubs > 0)) p.push(`no hub pages found (hubs=${hubs}): the gate would pass vacuously`);
  if (!(targets > 0)) p.push(`the sweep writer owns 0 hub targets: nothing was swept`);
  if (!(nodeCount > 0)) p.push(`the assembled graph is empty (${nodeCount} nodes): nothing was swept`);
  if (dead.length) p.push(`${dead.length} dead emitted href(s): ${dead.slice(0, 12).join('; ')}`);
  // page-level skips mean the writer could not do its job; member notes are data facts (same split as main's --check)
  const pageSkipped = skipped.filter((s) => s.startsWith('guides/'));
  if (pageSkipped.length) p.push(`${pageSkipped.length} page(s) skipped: ${pageSkipped.slice(0, 12).join('; ')}`);
  if (sitemap && sitemap.status !== 0) p.push(`sitemap.html scratch re-derive failed (exit ${sitemap.status}): ${sitemap.out.slice(0, 400)}`);
  return p;
}

export function runHallmarks(tmp) {
  return spawnSync(process.execPath, [join(tmp, 'scripts', 'check-copy-hallmarks.mjs')], {
    cwd: tmp, encoding: 'utf8', env: { ...process.env, DERIVED_ROOT: '' },
  });
}

async function main() {
  const t0 = Date.now();
  const built = await buildSweptTree();
  const { tmp, swept, hubs } = built;
  try {
    const problems = sweepProblems(built);
    if (problems.length) {
      console.error('✗ swept-hub gate cannot vouch for the sweep (fails closed):');
      problems.forEach((p) => console.error('    ' + p));
      process.exit(1);
    }
    const r = runHallmarks(tmp);
    const secs = ((Date.now() - t0) / 1000).toFixed(1);
    if (r.status !== 0) {
      const body = `${r.stderr || ''}${r.stdout || ''}`;
      console.error(`✗ copy-hallmarks FAILED on the post-sweep hub pages (what main's regen would judge). ${swept.length} of ${hubs} hub(s) differ from committed after the sweep; ${secs}s.`);
      console.error(body.split('\n').filter((l) => /FAILURE|^\s+guides\/|^\s+chaingraph\//.test(l) || /\.html:/.test(l)).slice(0, 40).join('\n') || body.slice(0, 2000));
      console.error('Fix the SOURCE copy (the node shard display_name / description that the sweep carries into the hub card), not the generated card.');
      process.exit(1);
    }
    console.log(`✓ post-sweep hub copy-hallmarks clean: ${hubs} hub page(s) swept into scratch (${swept.length} differ from committed), ${secs}s.`);
  } finally {
    disposeSweptTree(tmp);
  }
}

const IS_CLI = process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href;
if (IS_CLI) {
  if (process.argv.includes('--selftest')) {
    // child process: the selftest imports this module, so an in-process import would be a TLA cycle
    const s = spawnSync(process.execPath, [join(REPO, 'scripts', 'check-swept-hub-hallmarks.selftest.mjs')], { stdio: 'inherit' });
    process.exit(s.status ?? 1);
  } else {
    main().catch((e) => { console.error(`check-swept-hub-hallmarks: ${e.stack || e.message}`); process.exit(1); });
  }
}
