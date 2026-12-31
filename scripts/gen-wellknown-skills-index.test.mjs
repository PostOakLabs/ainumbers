#!/usr/bin/env node
/**
 * scripts/gen-wellknown-skills-index.test.mjs (AGENT-SKILLS-DISCOVERY-INDEX-1 cure)
 *
 * gen-wellknown-catalogs.mjs must refuse to link a present-but-broken
 * skills/index.json. Runs the real generator copied into a scratch tree, so
 * nothing in the repo is written. RED cases: not JSON, empty skills[], bad
 * digest, wrong url. GREEN controls: a valid index links; no index = no link.
 */
import { mkdtempSync, mkdirSync, copyFileSync, writeFileSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';

const REPO = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const tmp = mkdtempSync(join(tmpdir(), 'wk-skills-'));
const misses = [];
try {
  mkdirSync(join(tmp, 'scripts'));
  mkdirSync(join(tmp, '.well-known'));
  mkdirSync(join(tmp, 'data'));
  mkdirSync(join(tmp, 'skills'));
  copyFileSync(join(REPO, 'scripts', 'gen-wellknown-catalogs.mjs'), join(tmp, 'scripts', 'gen-wellknown-catalogs.mjs'));
  for (const f of ['mcp.json', 'webmcp-signed.json']) copyFileSync(join(REPO, '.well-known', f), join(tmp, '.well-known', f));
  copyFileSync(join(REPO, 'data', 'suite-map.json'), join(tmp, 'data', 'suite-map.json'));

  const entry = (over = {}) => ({
    name: 'demo', type: 'skill-md', description: 'd',
    url: 'https://ainumbers.co/skills/demo/SKILL.md', digest: 'sha256:' + 'a'.repeat(64), ...over,
  });
  const run = (indexText) => {
    const p = join(tmp, 'skills', 'index.json');
    if (indexText === null) rmSync(p, { force: true }); else writeFileSync(p, indexText);
    const r = spawnSync(process.execPath, [join(tmp, 'scripts', 'gen-wellknown-catalogs.mjs')], { encoding: 'utf8' });
    return { code: r.status, out: r.stdout + r.stderr };
  };
  const linked = () => readFileSync(join(tmp, '.well-known', 'ai-catalog.json'), 'utf8').includes('skills:catalog');

  const red = (label, text) => {
    const r = run(text);
    if (r.code === 0 || !/skills\/index\.json is present but invalid/.test(r.out)) misses.push(`RED "${label}" did not fail closed (exit ${r.code}): ${r.out.slice(0, 120)}`);
    else console.log(`  RED ok: ${label}`);
  };
  red('not JSON', '{nope');
  red('empty skills[]', JSON.stringify({ skills: [] }));
  red('bad digest', JSON.stringify({ skills: [entry({ digest: 'sha256:xyz' })] }));
  red('wrong url', JSON.stringify({ skills: [entry({ url: 'https://example.com/x' })] }));

  const g = run(JSON.stringify({ skills: [entry()] }));
  if (g.code !== 0 || !linked()) misses.push(`GREEN valid index did not link (exit ${g.code}): ${g.out.slice(0, 120)}`);
  else console.log('  GREEN ok: valid index is linked');
  const n = run(null);
  if (n.code !== 0) misses.push(`GREEN absent index failed (exit ${n.code}): ${n.out.slice(0, 120)}`);
  else console.log('  GREEN ok: absent index is not linked, no failure');
} finally {
  rmSync(tmp, { recursive: true, force: true });
}
if (misses.length) {
  console.error('gen-wellknown-skills-index.test FAILED:');
  for (const m of misses) console.error('  ' + m);
  process.exit(1);
}
console.log('gen-wellknown-skills-index.test: every RED went red, every GREEN stayed green.');
