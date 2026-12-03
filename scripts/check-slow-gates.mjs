#!/usr/bin/env node
// check-slow-gates.mjs: ADVISORY. WARN when any preflight gate's
// wall time exceeds 50% of its CI shard's timeout. Never fails (exit 0 always),
// never selects, skips or reorders a gate.
//
// Inputs:
//   scripts/ci/preflight-gate-timings.json  { source_run, ms: { <label>: <wall ms> } }
//   .github/workflows/scripts-verify.yml    the `scripts-verify:` job's timeout-minutes
//                                           (the preflight shard matrix job)
// Flags: --json  machine output; --timings <file>; --workflow <file>; --threshold <pct>
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const JOB = 'scripts-verify';
const SHARD_LABEL = 'preflight shard';

// Pure: find `timeout-minutes: N` inside the named top-level job of a workflow text.
export function jobTimeoutMinutes(workflowText, job = JOB) {
  const lines = workflowText.split(/\r?\n/);
  const start = lines.findIndex((l) => l === `  ${job}:`);
  if (start < 0) return null;
  for (let i = start + 1; i < lines.length; i++) {
    if (/^  [A-Za-z0-9_-]+:\s*$/.test(lines[i])) return null; // next job began
    const m = /^    timeout-minutes:\s*(\d+)/.exec(lines[i]);
    if (m) return Number(m[1]);
  }
  return null;
}

// Pure: gates over `thresholdPct` of the timeout, slowest first.
export function slowGates(timings, timeoutMin, thresholdPct = 50) {
  const out = [];
  for (const [label, ms] of Object.entries(timings.ms || {})) {
    const min = ms / 60000;
    const pct = (min / timeoutMin) * 100;
    if (pct > thresholdPct) out.push({ label, min: Math.round(min * 10) / 10, pct: Math.round(pct), ms });
  }
  return out.sort((a, b) => b.ms - a.ms);
}

export function formatWarn(g, timeoutMin, shard = SHARD_LABEL) {
  return `WARN slow-gate: ${g.label} ${g.min} min = ${g.pct}% of ${shard} timeout ${timeoutMin} min`;
}

function arg(name) {
  const i = process.argv.indexOf(name);
  return i >= 0 ? process.argv[i + 1] : null;
}

function main() {
  const json = process.argv.includes('--json');
  const timingsPath = arg('--timings') || path.join(ROOT, 'scripts/ci/preflight-gate-timings.json');
  const workflowPath = arg('--workflow') || path.join(ROOT, '.github/workflows/scripts-verify.yml');
  const threshold = Number(arg('--threshold') || 50);
  let warns = [];
  let timeoutMin = null;
  let note = null;
  try {
    const timings = JSON.parse(fs.readFileSync(timingsPath, 'utf8'));
    timeoutMin = jobTimeoutMinutes(fs.readFileSync(workflowPath, 'utf8'));
    if (!timeoutMin) note = `could not derive ${JOB} timeout-minutes from ${workflowPath}`;
    else warns = slowGates(timings, timeoutMin, threshold);
  } catch (e) {
    note = `check-slow-gates skipped: ${e.message}`;
  }
  if (json) {
    console.log(JSON.stringify({ shard: SHARD_LABEL, timeout_min: timeoutMin, threshold_pct: threshold, warnings: warns, note }));
  } else {
    if (note) console.log(`NOTE ${note}`);
    for (const g of warns) console.log(formatWarn(g, timeoutMin));
    if (!note && !warns.length) console.log(`ok: no gate over ${threshold}% of ${SHARD_LABEL} timeout ${timeoutMin} min`);
  }
  process.exit(0); // WARN-only, always
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) main();
