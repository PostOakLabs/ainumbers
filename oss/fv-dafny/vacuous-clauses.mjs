#!/usr/bin/env node
// vacuous-clauses.mjs -- R7 tautology probe for Dafny models of ChainGraph kernels.
// A TwinCompute ensures clause is VACUOUS when it still verifies after TwinCompute's outputs are
// replaced by arbitrary values (body `o := *;`) and every {:opaque} helper is made transparent.
// Such a clause says nothing about what the kernel computes (for example
// `ensures Sym0(o.x, 2.0) == Sym0(2.0, o.x)` for a symmetric helper), so mutants on it are
// excluded from the kill rate (R7). The requires clauses of TwinCompute are kept in the probe,
// so a clause that follows from the preconditions alone is also vacuous.
// Conservative: a probe that fails to parse, resolve or verify marks the clause NOT vacuous.
// v2 (2026-11-28): a probe with one or more time outs is likewise NOT vacuous (inconclusive).
// Usage: DAFNY=/path/to/dafny node vacuous-clauses.mjs <model.dfy>
import { spawnSync } from 'node:child_process';
import { mkdtempSync, writeFileSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

const DAFNY = process.env.DAFNY || 'dafny';
const SPEC_START = /^\s*(requires|ensures|modifies|reads|decreases)\b|^\s*\{/;

// Returns { header, requires: [text], ensures: [{ line, text }], outs: [name] } or null.
export function parseTwinCompute(lines) {
  const start = lines.findIndex((l) => /^\s*method\s+(\{:[^}]*\}\s*)*TwinCompute\b/.test(l));
  if (start < 0) return null;
  let i = start;
  const head = [];
  while (i < lines.length && !(i > start && SPEC_START.test(lines[i]))) { head.push(lines[i].replace(/\/\/.*$/, '')); i++; }
  const header = head.join('\n');
  const rm = header.match(/returns\s*\(([^)]*)\)/);
  if (!rm) return null;
  const outs = rm[1].split(',').map((s) => s.split(':')[0].trim()).filter(Boolean);
  const requires = [], ensures = [];
  for (; i < lines.length; i++) {
    const t = lines[i];
    if (/^\s*\{/.test(t)) break;
    if (/^\s*requires\b/.test(t)) requires.push(t.replace(/\/\/.*$/, ''));
    // Only single-line clauses: the clause must close on this line (balanced parens, not ending
    // in an operator), since the mutation scorer only mutates single lines.
    if (/^\s*ensures\b/.test(t)) {
      const code = t.replace(/\/\/.*$/, '').trimEnd();
      const bal = (code.match(/\(/g) || []).length === (code.match(/\)/g) || []).length;
      const next = (lines[i + 1] || '').trim();
      const continues = /(==>|<==>|&&|\|\||[+\-*/<>=!]|\()$/.test(code) || (next && !SPEC_START.test(next) && !next.startsWith('//'));
      if (bal && !continues) ensures.push({ line: i, text: code });
    }
  }
  return { header, requires, ensures, outs };
}

function probeSource(src, tc, clause) {
  const stripped = src
    .replace(/\{:opaque\}\s*/g, '')
    .replace(/\breveal\s+[^;]+;/g, '')
    .replace(/\breveal_\w+\s*\(\s*\)\s*;/g, '');
  const header = tc.header.replace(/\bTwinCompute\b/, 'R7ProbeX');
  const body = tc.outs.map((o) => `${o} := *;`).join(' ');
  return `${stripped}\n\n// R7 probe\n${header}\n${tc.requires.join('\n')}\n${clause}\n{ ${body} }\n`;
}

// v2 (2026-11-28): a probe that reports one or more time outs -- or whose spawn hit the
// 90 s timeout / was signalled -- proves nothing, so it is NOT vacuous and is reported
// as inconclusive, matching the tool's own rule that a probe failure means NOT vacuous
// (a real case: a lemma line was flagged vacuous only because its probe printed
// "1 verified, 0 errors, 1 time out"; a probe failure is never evidence of vacuity).
// Pure classification of one probe run (no Dafny). verdict: 'vacuous' | 'inconclusive' | 'not-vacuous'.
export function classifyProbe(txt, r = {}) {
  const m = txt.match(/(\d+) verified, (\d+) errors?/);
  const tm = txt.match(/(\d+) time ?outs?/);
  const timedOut = (tm ? Number(tm[1]) > 0 : false)
    || (r.error && r.error.code === 'ETIMEDOUT')
    || r.signal != null;
  const verified = m ? Number(m[1]) : 0;
  const errors = m ? Number(m[2]) : (/\berror\b/i.test(txt) || r.status !== 0 ? 1 : 0);
  const vacuous = !!m && verified >= 1 && errors === 0 && !timedOut;
  return { verified, errors, timedOut, vacuous, verdict: vacuous ? 'vacuous' : (timedOut ? 'inconclusive' : 'not-vacuous') };
}

// Returns a Set of 0-based line indexes of vacuous TwinCompute ensures clauses.
// Pass `inconclusive` (an array) to receive the 0-based line indexes whose probe
// timed out -- inconclusive probes are NOT vacuous and are not in the returned Set.
export function vacuousLines(src, { workDir = null, dafny = DAFNY, inconclusive = null } = {}) {
  const lines = src.split(/\r?\n/);
  const tc = parseTwinCompute(lines);
  const out = new Set();
  if (!tc) return out;
  const dir = workDir || mkdtempSync(path.join(tmpdir(), 'r7-'));
  for (const e of tc.ensures) {
    const p = path.join(dir, `r7-probe-${e.line + 1}.dfy`);
    writeFileSync(p, probeSource(src, tc, e.text));
    const r = spawnSync(dafny, ['verify', p, '--filter-symbol', 'R7ProbeX'], { encoding: 'utf8', timeout: 90000 });
    const txt = String((r.stdout || '') + (r.stderr || ''));
    const c = classifyProbe(txt, r);
    if (c.vacuous) out.add(e.line);
    else if (c.verdict === 'inconclusive' && inconclusive) inconclusive.push(e.line);
  }
  if (!workDir) rmSync(dir, { recursive: true, force: true });
  return out;
}

const isMain = process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href;
if (isMain) {
  const f = process.argv[2];
  const src = readFileSync(f, 'utf8');
  const lines = src.split(/\r?\n/);
  const inconclusive = [];
  const v = vacuousLines(src, { inconclusive });
  const tc = parseTwinCompute(lines);
  console.log(JSON.stringify({
    file: f, ensuresChecked: tc ? tc.ensures.length : 0,
    vacuous: [...v].map((i) => ({ line: i + 1, text: lines[i].trim() })),
    inconclusive: inconclusive.map((i) => ({ line: i + 1, text: lines[i].trim() })),
  }));
}
