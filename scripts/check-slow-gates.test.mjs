// Selftest for check-slow-gates.mjs. Run: node scripts/check-slow-gates.test.mjs
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { jobTimeoutMinutes, slowGates, formatWarn } from './check-slow-gates.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const script = path.join(here, 'check-slow-gates.mjs');
const wf = path.join(here, '..', '.github', 'workflows', 'scripts-verify.yml');

// 1. The derived timeout still matches the workflow (60 min on the scripts-verify shard job).
assert.equal(jobTimeoutMinutes(fs.readFileSync(wf, 'utf8')), 60, 'scripts-verify timeout-minutes drifted from 60');

// 2. Fixture: 55% of 60 min -> WARN, 40% -> none; exit 0 both ways.
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'slowgate-'));
const mk = (ms) => {
  const f = path.join(dir, `t-${ms}.json`);
  fs.writeFileSync(f, JSON.stringify({ source_run: 1, ms: { 'fixture gate': ms } }));
  return f;
};
const run = (f, extra = []) => spawnSync(process.execPath, [script, '--timings', f, ...extra], { encoding: 'utf8' });

const hot = run(mk(33 * 60000)); // 33 min = 55%
assert.equal(hot.status, 0);
assert.match(hot.stdout, /^WARN slow-gate: fixture gate 33 min = 55% of preflight shard timeout 60 min$/m);

const cool = run(mk(24 * 60000)); // 24 min = 40%
assert.equal(cool.status, 0);
assert.doesNotMatch(cool.stdout, /WARN/);

const j = JSON.parse(run(mk(33 * 60000), ['--json']).stdout);
assert.equal(j.warnings.length, 1);

// 3. Pure helpers: exactly 50% does not warn.
assert.equal(slowGates({ ms: { a: 30 * 60000 } }, 60).length, 0);
assert.equal(formatWarn({ label: 'x', min: 31, pct: 52 }, 60), 'WARN slow-gate: x 31 min = 52% of preflight shard timeout 60 min');

// 4. Missing timings file is still exit 0.
assert.equal(run(path.join(dir, 'nope.json')).status, 0);

fs.rmSync(dir, { recursive: true, force: true });
console.log('check-slow-gates selftest: PASS');
