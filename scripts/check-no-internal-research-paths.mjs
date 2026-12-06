#!/usr/bin/env node
// scripts/check-no-internal-research-paths.mjs — PUBLIC-RESEARCH-PATH-GUARD-1.
// This is a PUBLIC repo. A `research/<path>` string in a published file that
// does not resolve to a tracked file in this repo points at a private
// workspace document and leaks its name. This gate refuses NEW such strings.
//
// Ratchet (same down-only shape as check-copy-hallmarks / internal-lang-leak):
//   scripts/research-path-baseline.json holds per-file hit counts. A file whose
//   count rises, or a file absent from the baseline with any hit, FAILS. A
//   fall passes and prints the new lower count. The baseline is never
//   rewritten automatically on a rise; --update only ever writes the current
//   state and refuses to write if it would raise any entry.
//
// Not counted: files under this repo's own research/ tree; research/clause-snapshots/
// (ruled "Keep as convention"); any research/<path> that resolves to a tracked file or
// directory of this repo.
//
// Flags: --update (lower/refresh baseline; refuses a rise), --init (first write).
import { readFileSync, writeFileSync, existsSync } from 'node:fs';
import { join, dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { execFileSync } from 'node:child_process';
import { gitEnv } from './_git-env-lib.mjs';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const BASELINE = join(ROOT, 'scripts', 'research-path-baseline.json');
const SELF = new Set([
  'scripts/check-no-internal-research-paths.mjs',
  'scripts/check-no-internal-research-paths.selftest.mjs',
  'scripts/research-path-baseline.json',
]);
const ALLOW_PREFIXES = ['clause-snapshots/'];

// Spellings of the same path are normalised before matching: backslash -> '/',
// a leading run of ./ and ../ is stripped, then a leading drive letter (X:/).
// The optional prefix group below consumes those leading pieces so a match
// starts at the spelling's first character.
const RE = /(?<![A-Za-z0-9_.\-/])(?:[A-Za-z]:[\\/])?(?:\.{1,2}[\\/])*research[\\/]([A-Za-z0-9_.\-/\\]+)/g;

/** Count research/<path> strings in text that are neither allowlisted nor tracked. */
export function countHits(text, tracked) {
  let n = 0;
  for (const m of text.matchAll(RE)) {
    const sub = m[1].replace(/\\/g, '/').replace(/[.\-/]+$/, '');
    if (!sub) continue;
    if (ALLOW_PREFIXES.some(p => (sub + '/').startsWith(p))) continue;
    const full = 'research/' + sub;
    if (tracked.has(full) || tracked.has(full + '/')) continue;
    if (tracked.dirs.has(full)) continue;
    n++;
  }
  return n;
}

/** Build the tracked-path lookup (files plus every parent directory). */
export function trackedSet(files) {
  const s = new Set(files);
  s.dirs = new Set();
  for (const f of files) {
    let d = f;
    while (d.includes('/')) { d = d.slice(0, d.lastIndexOf('/')); s.dirs.add(d); }
  }
  return s;
}

/** Compare current per-file counts with the baseline. */
export function evaluate(counts, baseline) {
  const regressions = [];
  const reductions = [];
  for (const [f, c] of Object.entries(counts)) {
    const b = baseline[f] || 0;
    if (c > b) regressions.push({ file: f, count: c, baseline: b });
  }
  for (const [f, b] of Object.entries(baseline)) {
    const c = counts[f] || 0;
    if (c < b) reductions.push({ file: f, count: c, baseline: b });
  }
  return { regressions, reductions };
}

function scan() {
  const out = execFileSync('git', ['-C', ROOT, 'ls-files', '-z'], { maxBuffer: 1 << 28, env: gitEnv() }).toString('utf8');
  const files = out.split('\0').filter(Boolean);
  const tracked = trackedSet(files);
  const counts = {};
  // Prefilter with git grep (native, fast): only files containing "research/" or "research\" are read.
  let cand;
  try {
    cand = execFileSync('git', ['-C', ROOT, 'grep', '-l', '-I', '-z', '-E', 'research[/\\\\]'], { maxBuffer: 1 << 28, env: gitEnv() }).toString('utf8').split('\0').filter(Boolean);
  } catch (e) {
    if (e.status === 1) cand = [];
    else throw e;
  }
  for (const f of cand) {
    if (f.startsWith('research/') || SELF.has(f)) continue;
    const abs = join(ROOT, f);
    if (!existsSync(abs)) continue;
    const buf = readFileSync(abs);
    if (buf.includes(0)) continue; // binary
    const n = countHits(buf.toString('utf8'), tracked);
    if (n > 0) counts[f] = n;
  }
  return counts;
}

function main() {
  const update = process.argv.includes('--update') || process.argv.includes('--init');
  const counts = scan();
  const total = Object.values(counts).reduce((a, b) => a + b, 0);
  const baseline = existsSync(BASELINE) ? JSON.parse(readFileSync(BASELINE, 'utf8')).counts || {} : {};
  const { regressions, reductions } = evaluate(counts, baseline);
  if (update) {
    if (regressions.length && existsSync(BASELINE)) {
      console.error('check-no-internal-research-paths: refusing --update, it would raise ' + regressions.length + ' entr(ies).');
      process.exit(1);
    }
    writeFileSync(BASELINE, JSON.stringify({ generated: 'check-no-internal-research-paths.mjs --update', counts }, null, 2) + '\n');
    console.log(`check-no-internal-research-paths: baseline written, ${total} hit(s) across ${Object.keys(counts).length} file(s).`);
    return;
  }
  if (regressions.length) {
    console.error(`check-no-internal-research-paths: ${regressions.length} file(s) with NEW research/ path string(s):`);
    for (const r of regressions.slice(0, 30)) console.error(`  ${r.file}: ${r.count} (baseline ${r.baseline})`);
    console.error('A research/<path> that is not a tracked file of this repo names a private document. Remove the path string; baselines never go up.');
    process.exit(1);
  }
  if (reductions.length) {
    console.warn(`check-no-internal-research-paths: ${reductions.length} file(s) below baseline; new lower total ${total} (run --update to lower the baseline).`);
  }
  console.log(`check-no-internal-research-paths: 0 new hits (${total} baselined across ${Object.keys(counts).length} file(s)).`);
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) main();
