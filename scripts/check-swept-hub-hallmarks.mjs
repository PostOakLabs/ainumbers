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
import { resolve, join, dirname } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { spawnSync } from 'node:child_process';

const REPO = resolve(dirname(fileURLToPath(import.meta.url)), '..');

/** Build the scratch tree for `repo`. Returns { tmp, swept, hubs }. */
export async function buildSweptTree(repo = REPO, { mutateGraph } = {}) {
  const tmp = mkdtempSync(join(tmpdir(), 'swept-hubs-'));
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
  for (const f of readdirSync(join(repo, 'scripts'), { withFileTypes: true })) {
    if (f.isFile()) cpSync(join(repo, 'scripts', f.name), join(tmp, 'scripts', f.name));
  }
  if (existsSync(join(repo, 'mcp', 'showcase-prompts.json'))) {
    mkdirSync(join(tmp, 'mcp'), { recursive: true });
    cpSync(join(repo, 'mcp', 'showcase-prompts.json'), join(tmp, 'mcp', 'showcase-prompts.json'));
  }
  // 3. sweep. The writer reads the graph through DERIVED_ROOT (scratch) and the
  // pages/shards from the real repo; it writes only into <tmp>/guides.
  mkdirSync(join(tmp, 'guides'), { recursive: true });
  const hubs = readdirSync(join(repo, 'guides')).filter((f) => /-hub\.html$/.test(f)).sort();
  for (const h of hubs) cpSync(join(repo, 'guides', h), join(tmp, 'guides', h));
  process.env.DERIVED_ROOT = tmp;
  const gen = await import(pathToFileURL(join(repo, 'scripts', 'gen-guides-hub-nodes.mjs')).href + `?scratch=${Date.now()}-${Math.random()}`); // fresh module: its input cache is keyed by repo only
  const res = gen.run({ apply: true, dir: join(tmp, 'guides'), targets: gen.hubNodePages(repo), repo });
  return { tmp, swept: res.changed, hubs: hubs.length, dead: res.dead };
}

export function runHallmarks(tmp) {
  return spawnSync(process.execPath, [join(tmp, 'scripts', 'check-copy-hallmarks.mjs')], {
    cwd: tmp, encoding: 'utf8', env: { ...process.env, DERIVED_ROOT: '' },
  });
}

async function main() {
  const t0 = Date.now();
  const { tmp, swept, hubs } = await buildSweptTree();
  try {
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
    try { rmSync(tmp, { recursive: true, force: true }); } catch { /* best effort */ }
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
