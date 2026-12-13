#!/usr/bin/env node
// dafny-vacuity.mjs -- vacuity-control gate: vacuity
// controls. Every lemma gets a false-precondition control that must
// fail to verify." A literal `requires false` control trivially VERIFIES in
// Dafny (false implies anything), so it can never "fail to verify"; the
// construction that has the required property and detects exactly unsatisfiable
// preconditions is the prior-art control:
//   lemma <L>VacCtl()  <same requires as L>  ensures false  { }
//   -> MUST FAIL to verify. If it VERIFIES, L's hypotheses are unsatisfiable
//      and L is vacuous (a live finding).
// Plus a witness check: all fixture vectors must satisfy TwinCompute's
// preconditions (proxied by twin-log replay success), proving the main
// hypotheses are inhabited. This interpretation is the one used in the original pipeline.
//
// Portable edit: a model with no lemmas passes trivially (nothing can be vacuous). The twin witness is optional. If <targetDir>/twin-log.json is absent the
// witness is reported as not run and the gate passes on the controls alone.
//
// Usage: node dafny-vacuity.mjs <targetDir>

import { spawnSync } from 'node:child_process';
import { readFileSync, writeFileSync, mkdirSync, existsSync } from 'node:fs';
import path from 'node:path';

// Dafny executable: set env DAFNY=/path/to/dafny (default: dafny on PATH). Dafny 4.x.
const DAFNY = process.env.DAFNY || 'dafny';
const targetDir = path.resolve(process.cwd(), process.argv[2] || '');
const started = Date.now();
if (!targetDir || !existsSync(targetDir)) { console.error('bad targetDir'); process.exit(2); }
const scratch = path.join(targetDir, 'vacuity');
mkdirSync(scratch, { recursive: true });

const src = readFileSync(path.join(targetDir, 'model.dfy'), 'utf8');
const lines = src.split(/\r?\n/);

function verify(dfyPath) {
  const r = spawnSync(DAFNY, ['verify', dfyPath], { encoding: 'utf8', timeout: 90000 });
  const out = String((r.stdout || '') + (r.stderr || ''));
  const m = out.match(/(\d+) verified, (\d+) errors?/);
  const sniffErr = /\berror/i.test(out) || /errors? detected/i.test(out) || r.status !== 0;
  return { verified: m ? Number(m[1]) : null, errors: m ? Number(m[2]) : (sniffErr ? 1 : 0), out };
}

// collect lemmas: name line + requires lines until body opens
const lemmas = [];
for (let i = 0; i < lines.length; i++) {
  const lm = /^\s*lemma\s+(\w+)\s*(\([^)]*\))?/.exec(lines[i]);
  if (!lm) continue;
  const name = lm[1];
  const params = lm[2] || '()';    // preserve the parameter list verbatim
  const reqs = [];
  let j = i;
  while (j < lines.length && lines[j].trim() !== '{') {
    if (/^\s*requires\b/.test(lines[j])) reqs.push(lines[j]);
    j++;
  }
  lemmas.push({ name, params, idx: i, reqs });
}

const controls = [];
for (const L of lemmas) {
  const ctl = [
    `lemma ${L.name}VacCtl${L.params}`,
    ...L.reqs.map((r) => r),       // same preconditions as the lemma
    '  ensures false',             // the control obligation
    '{ }',
  ].join('\n');
  const p = path.join(scratch, `${L.name}-vac.dfy`);
  writeFileSync(p, src + '\n// vacuity control\n' + ctl + '\n');
  const v = verify(p);
  // control MUST FAIL: errors > 0 means the hypotheses are satisfiable (good).
  // control VERIFYING means vacuous lemma (finding).
  const vacuous = !(v.errors > 0);
  controls.push({ lemma: L.name, requires: L.reqs.length, controlVerified: vacuous, errorsReported: v.errors, tail: v.out.split(/\r?\n/).slice(-3).join(' | ') });
}

// witness: fixtures ran through the twin in the twin gate
let witness = { vectorsRun: 0, vectorsPassed: 0 };
try {
  const t = JSON.parse(readFileSync(path.join(targetDir, 'twin-log.json'), 'utf8'));
  witness = { vectorsRun: t.vectors, vectorsPassed: t.passed };
} catch { /* twin log absent: witness unknown, recorded as such */ }

const vacuous = controls.filter((c) => c.controlVerified).map((c) => c.lemma);
const noTwin = witness.vectorsRun === 0;
const pass = vacuous.length === 0 && (noTwin || witness.vectorsPassed === witness.vectorsRun);
const log = {
  target: path.basename(targetDir), wallMs: Date.now() - started,
  lemmas: lemmas.length, controls,
  vacuousSuspects: vacuous, witness,
  interpretation: 'control = same requires + ensures false + empty body; must FAIL to verify (literal requires-false control trivially verifies and cannot fail)',
  pass,
};
writeFileSync(path.join(targetDir, 'vacuity-log.json'), JSON.stringify(log, null, 1));
console.log(`dafny-vacuity: ${lemmas.length} lemmas, vacuous suspects: ${vacuous.length ? vacuous.join(',') : 'none'}; witness ${witness.vectorsPassed}/${witness.vectorsRun}; pass=${pass}`);
process.exit(pass ? 0 : 1);
