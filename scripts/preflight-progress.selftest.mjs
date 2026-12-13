#!/usr/bin/env node
// PREFLIGHT-HEARTBEAT-1 selftest: preflight's gate pool writes `· done` and
// `· heartbeat` progress lines to STDERR while it runs, and none to stdout.
// preflight has no stub run-list hook, so this drives the real --affected set
// against HEAD (the small hygiene set) with a short heartbeat interval.
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const child = spawn(process.execPath,
  ['scripts/preflight.mjs', '--affected', '--changed', 'HEAD', '--keep-going'],
  { cwd: root, env: { ...process.env, PREFLIGHT_HEARTBEAT_MS: '300', PREFLIGHT_DERIVED_SELFTEST_LEG: 'skip' } });

let out = '', err = '';
const stamps = [];
child.stdout.on('data', (d) => { out += d; });
child.stderr.on('data', (d) => { err += d; stamps.push(Date.now()); });
const t0 = Date.now();
const code = await new Promise((r) => child.on('close', r));
const wall = Date.now() - t0;

const fails = [];
const heartbeats = err.split('\n').filter((l) => l.startsWith('· heartbeat '));
const dones = err.split('\n').filter((l) => l.startsWith('· done '));
if (heartbeats.length < 1) fails.push(`expected >=1 heartbeat line on stderr, got ${heartbeats.length} (wall ${wall}ms)`);
if (dones.length < 1) fails.push('expected >=1 done line on stderr');
if (/^· (done|heartbeat) /m.test(out)) fails.push('progress lines leaked into stdout');
if (stamps.length && stamps[0] - t0 >= wall) fails.push('first stderr byte arrived only at exit');
console.log(`preflight-progress selftest: ${heartbeats.length} heartbeat line(s), ${dones.length} done line(s), exit ${code}, wall ${wall}ms`);
if (fails.length) { for (const f of fails) console.error('FAIL: ' + f); process.exit(1); }
console.log('PASS');
