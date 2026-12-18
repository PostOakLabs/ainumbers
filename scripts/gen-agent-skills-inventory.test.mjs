#!/usr/bin/env node
/**
 * scripts/gen-agent-skills-inventory.test.mjs (AGENT-SKILLS-DISCOVERY-INDEX-1 remainder cure)
 *
 * gen-agent-skills.mjs --validate must check the tree against the FULL prompt
 * inventory (mcp/showcase-prompts.json), not only against what is on disk.
 * Runs the real generator in a scratch copy; nothing in the repo is written.
 * GREEN: a freshly generated tree validates. RED: a skill dir deleted together
 * with its index entry (consistent on disk, absent from the inventory) fails.
 */
import { mkdtempSync, mkdirSync, copyFileSync, writeFileSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';

const REPO = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const tmp = mkdtempSync(join(tmpdir(), 'skills-inv-'));
const misses = [];
try {
  mkdirSync(join(tmp, 'scripts'));
  mkdirSync(join(tmp, 'mcp'));
  mkdirSync(join(tmp, 'chaingraph', 'exporters'), { recursive: true });
  copyFileSync(join(REPO, 'chaingraph', 'exporters', '_meta.mjs'), join(tmp, 'chaingraph', 'exporters', '_meta.mjs'));
  for (const f of ['gen-agent-skills.mjs', 'gen-install-links.mjs', '_gen-writes-reports.mjs']) {
    copyFileSync(join(REPO, 'scripts', f), join(tmp, 'scripts', f));
  }
  copyFileSync(join(REPO, 'mcp', 'showcase-prompts.json'), join(tmp, 'mcp', 'showcase-prompts.json'));
  const gen = (...args) => {
    const r = spawnSync(process.execPath, [join(tmp, 'scripts', 'gen-agent-skills.mjs'), ...args], { encoding: 'utf8' });
    return { code: r.status, out: r.stdout + r.stderr };
  };

  const w = gen();
  if (w.code !== 0) misses.push(`setup: generation failed (exit ${w.code}): ${w.out.slice(0, 160)}`);
  const g = gen('--validate');
  if (g.code !== 0) misses.push(`GREEN full tree did not validate (exit ${g.code}): ${g.out.slice(0, 160)}`);
  else console.log('  GREEN ok: full tree validates');

  // Drop one skill from disk AND from index.json: the disk is self-consistent,
  // only the prompt inventory knows the skill is missing.
  const idxPath = join(tmp, 'skills', 'index.json');
  const idx = JSON.parse(readFileSync(idxPath, 'utf8'));
  const gone = idx.skills.pop().name;
  writeFileSync(idxPath, JSON.stringify(idx, null, 2) + '\n');
  rmSync(join(tmp, 'skills', gone), { recursive: true, force: true });
  const r = gen('--validate');
  if (r.code === 0 || !r.out.includes(`prompt "${gone}" has no ${gone}/SKILL.md`)) {
    misses.push(`RED skill missing on disk and in index was not reported (exit ${r.code}): ${r.out.slice(0, 160)}`);
  } else console.log(`  RED ok: missing skill "${gone}" reported against the inventory`);
} finally {
  rmSync(tmp, { recursive: true, force: true });
}
if (misses.length) {
  console.error('gen-agent-skills-inventory.test FAILED:');
  for (const m of misses) console.error('  ' + m);
  process.exit(1);
}
console.log('gen-agent-skills-inventory.test: RED went red, GREEN stayed green.');
