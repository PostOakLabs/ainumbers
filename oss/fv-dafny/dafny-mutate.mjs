#!/usr/bin/env node
// dafny-mutate.mjs -- mutation scorer (v2) for Dafny models of ChainGraph kernels.
// Derived from an earlier pipeline scorer.
// Unchanged: mutant families S1/S2/S3/B, Dafny verify kill rule, B replay
//   divergence rule, 0.80 gate.
// V2 changes: --out <dir> (default <target>/mutation-log.v2.json), no writes
//   into target folders when --out is supplied, and three pre-verification
//   denominator rules: R1 identity, R2 duplicate, R3 redundant S1 drop.
//
// Portable edit: B-family replay divergence is only used when the target ships a
// twin-driver.js + twin-compare.json + src/fixtures.json (the original pipeline
// compiles the model to JS and replays golden vectors). Without a driver the B
// mutants are judged by Dafny verify errors alone (kill rule: verify error).
//
// Usage: node dafny-mutate.mjs <targetDir> [--out <dir>] [maxWallMinutes=18]

import { spawnSync } from 'node:child_process';
import { readFileSync, writeFileSync, mkdirSync, copyFileSync, existsSync, readdirSync } from 'node:fs';
import { createRequire } from 'node:module';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { vacuousLines } from './vacuous-clauses.mjs';

// Dafny executable: set env DAFNY=/path/to/dafny (default: dafny on PATH). Dafny 4.x.
const DAFNY = process.env.DAFNY || 'dafny';
const ENS = /^(\s*)ensures\b/;
const opsWeak = { '==': '<=', '<': '<=', '>': '>=' };
const opsTight = { '<=': '<', '>=': '>' };

export function normalizeText(s) { return String(s).replace(/\s+/g, ''); }

function firstOp(s, table) {
  for (const [from, to] of Object.entries(table)) {
    const i = s.indexOf(from);
    if (i >= 0 && from !== to) return { i, from, to };
  }
  return null;
}
function firstNumLit(s) {
  const m = /\b(\d+(?:\.\d+)?)\b/.exec(s);
  return m ? { i: m.index, lit: m[1] } : null;
}
function applyAt(s, i, from, to) { return s.slice(0, i) + to + s.slice(i + from.length); }
function doubleLit(s) { const f = firstNumLit(s); return f ? applyAt(s, f.i, f.lit, String(Number(f.lit) * 2)) : null; }
function halveLit(s) { const f = firstNumLit(s); if (!f) return null; const n = Number(f.lit); if (!Number.isInteger(n) || n % 2 !== 0 || n <= 0) return null; return applyAt(s, f.i, f.lit, String(n / 2)); }

// R5: the gate scores TwinCompute's own clauses and lemma clauses. A mutant on a line inside
// any other `method` (a pin or consumer wrapper that just calls TwinCompute) is excluded, so
// adding wrappers with trivially caught clauses cannot raise the kill rate.
// R6: lemma clauses are excluded too, so the gate measures only the published contract
// (TwinCompute's ensures and body) and the model's function bodies.
// Returns a Map of 0-based line index -> exclusion reason ('R5-wrapper' or 'R6-lemma').
export function wrapperLineSet(lines) {
  const DECL = /^\s*(?:ghost\s+|static\s+)*(method|lemma|function|predicate|datatype|const|type|module|class|iterator|constructor|twostate)\b(?:\s*\{:[^}]*\})*\s*([A-Za-z_][\w']*)?/;
  const out = new Map();
  let why = null;
  lines.forEach((ln, i) => {
    const d = ln.match(DECL);
    if (d) why = (d[1] === 'method' && d[2] !== 'TwinCompute') ? 'R5-wrapper' : (d[1] === 'lemma' ? 'R6-lemma' : null);
    if (why) out.set(i, why);
  });
  return out;
}

// v4 (2026-11-28): a verifier time-out is not evidence of a kill. parseVerifyResult
// also reads the summary's "N time out" figure and whether the spawn itself hit the
// 90 s timeout or was signalled, and exposes `timedOut`. scoreVerify classifies:
// errors>0 together with a time out (or a spawn timeout) is INCONCLUSIVE -- counted
// in the denominator, never a kill (scorer notes addendum).
// Both are pure (no Dafny) so the timeout unit cases run without a Dafny install.
export function parseVerifyResult(r, out) {
  const m = out.match(/(\d+) verified, (\d+) errors?/);
  const errors = m ? Number(m[2]) : (/\berror\b/i.test(out) || r.status !== 0 ? 1 : 0);
  // v3: a mutant that fails to parse or type-check was never a valid program,
  // so it is excluded from the denominator (R4) instead of counted as killed.
  const malformed = !m && /parse errors? detected|resolution\/type errors? detected/i.test(out);
  const tm = out.match(/(\d+) time ?outs?/);
  const timedOut = (tm ? Number(tm[1]) > 0 : false)
    || (r.error && r.error.code === 'ETIMEDOUT')
    || r.signal != null;
  return { errors, malformed, timedOut };
}

// Pure classification of one verify result. killer: 'verify' | 'inconclusive' | null.
export function scoreVerify(v) {
  const inconclusive = v.errors > 0 && v.timedOut === true;
  const killed = v.errors > 0 && !inconclusive;
  return { killed, killer: killed ? 'verify' : (inconclusive ? 'inconclusive' : null), inconclusive };
}

export function verify(dfyPath) {
  const r = spawnSync(DAFNY, ['verify', dfyPath], { encoding: 'utf8', timeout: 90000 });
  const out = String((r.stdout || '') + (r.stderr || ''));
  return { ...parseVerifyResult(r, out), out: out.split(/\r?\n/).slice(-4).join(' | ') };
}

export function generateMutants(src) {
  const lines = src.split(/\r?\n/);
  const mutants = [];
  lines.forEach((line, idx) => {
    if (!ENS.test(line)) return;
    mutants.push({ id: `S1-drop-${idx + 1}`, family: 'S1', line: idx, text: line.replace('\r', ''), make: (ls) => { const c = [...ls]; c[idx] = ''; return c; } });
    mutants.push({ id: `S2-weak-${idx + 1}`, family: 'S2', line: idx, text: line, make: (ls) => { const c = [...ls]; const o = firstOp(c[idx], opsWeak); c[idx] = o ? applyAt(c[idx], o.i, o.from, o.to) : (doubleLit(c[idx]) || c[idx].replace(/ensures\b.*;/, (m) => m.replace(/;.*/, ';').replace(/ensures\b.*?/, 'ensures true '))); return c; } });
    mutants.push({ id: `S3-tight-${idx + 1}`, family: 'S3', line: idx, text: line, make: (ls) => { const c = [...ls]; const o = firstOp(c[idx], opsTight); const h = o ? null : halveLit(c[idx]); c[idx] = o ? applyAt(c[idx], o.i, o.from, o.to) : (h || c[idx]); return c; } });
  });

  function bodyRange(startRe) {
    let s = lines.findIndex((l) => startRe.test(l));
    if (s < 0) return null;
    let depth = 0, started = false;
    for (let k = s; k < lines.length; k++) {
      for (const ch of lines[k]) {
        if (ch === '{') { depth++; started = true; }
        else if (ch === '}') { depth--; }
      }
      if (started && depth <= 0) return [s, k];
    }
    return null;
  }
  const inBody = new Set();
  for (const rg of [bodyRange(/^\s*(?:\w+\s+)*method\s+TwinCompute/)]) {
    if (rg) for (let i = rg[0]; i <= rg[1]; i++) inBody.add(i);
  }
  lines.forEach((line, idx) => {
    if (!/^\s*lemma\b/.test(line)) return;
    let depth = 0, started = false;
    for (let k = idx; k < lines.length; k++) {
      for (const ch of lines[k]) {
        if (ch === '{') { depth++; started = true; }
        else if (ch === '}') { depth--; }
      }
      if (started && depth <= 0) { for (let i = idx; i <= k; i++) inBody.add(i); return; }
    }
  });
  const BODY_OPS = [['+', '-'], ['-', '+'], ['*', '+'], ['<=', '<'], ['<', '<='], ['>=', '>'], ['&&', '||']];
  let bCount = 0;
  for (const idx of [...inBody].sort((a, b) => a - b)) {
    const line = lines[idx];
    if (!line || /^\s*\/\//.test(line) || ENS.test(line) || /^\s*requires\b/.test(line)) continue;
    for (const [from, to] of BODY_OPS) {
      let i = line.indexOf(from);
      while (i >= 0 && bCount < 16) {
        mutants.push({ id: `B-${idx + 1}-${from.replace(/\W/g, '')}-${i}`, family: 'B', line: idx, text: line, make: (ls) => { const c = [...ls]; c[idx] = applyAt(c[idx], i, from, to); return c; } });
        bCount++;
        i = line.indexOf(from, i + from.length);
      }
    }
    if (bCount >= 16) break;
  }
  return { lines, mutants };
}

function stripComment(s) {
  let inStr = false;
  for (let i = 0; i < s.length; i++) {
    if (s[i] === '"' && s[i - 1] !== '\\') inStr = !inStr;
    if (!inStr && s[i] === '/' && s[i + 1] === '/') return s.slice(0, i);
  }
  return s;
}
function splitTop(s) {
  let d = 0, cur = '', out = [];
  for (const ch of s) {
    if ('<(['.includes(ch)) d++;
    else if ('>)]'.includes(ch)) d--;
    if (ch === ',' && d === 0) { out.push(cur); cur = ''; } else cur += ch;
  }
  out.push(cur);
  return out.map((x) => x.trim()).filter(Boolean);
}
function parseDecls(s) {
  const out = [];
  let lastType = '';
  for (const piece of splitTop(s)) {
    const m = /^(.+?)\s*:\s*(.+)$/.exec(piece);
    if (m) {
      const name = m[1].trim().split(/\s+/).pop();
      lastType = m[2].trim();
      out.push({ name, type: lastType });
    } else if (lastType) {
      out.push({ name: piece, type: lastType });
    }
  }
  return out;
}

export function parseTwinSignature(lines) {
  const start = lines.findIndex((l) => /^\s*(?:\w+\s+)*method\s+TwinCompute\b/.test(l));
  if (start < 0) return null;
  let end = -1;
  for (let k = start; k < lines.length; k++) {
    if (/^\s*\{\s*$/.test(String(lines[k]).replace(/\r$/, ''))) { end = k; break; }
  }
  if (end < 0) return null;
  const sig = lines.slice(start, end).map((l) => String(l).replace(/\r$/, ''));
  const sigText = sig.join('\n');
  const pm = /\bmethod\s+TwinCompute\s*\(([\s\S]*?)\)/.exec(sigText);
  if (!pm) return null;
  const params = parseDecls(pm[1]);
  const rm = /\breturns\s*\(([\s\S]*?)\)/.exec(sigText);
  const returns = rm ? parseDecls(rm[1]) : [];
  const requires = [], ensures = [];
  sig.forEach((l, rel) => {
    const q = /^\s*requires\b(.*)$/.exec(l);
    if (q) { const t = stripComment(q[1]).trim(); if (t) requires.push(t); return; }
    const e = /^\s*ensures\b(.*)$/.exec(l);
    if (!e) return;
    const text = stripComment(e[1]).trim();
    let continuation = '';
    for (let j = rel + 1; j < sig.length; j++) {
      const nx = sig[j];
      if (/^\s*(ensures|requires|decreases|modifies|reads)\b/.test(nx) || /^\s*\{\s*$/.test(nx)) break;
      if (/^\s*\/\//.test(nx)) continue;
      continuation += '\n' + stripComment(nx).trim();
    }
    ensures.push({ line: start + rel, text: (text + continuation).trim(), singleLine: continuation === '' });
  });
  return { start, end, params, returns, requires, ensures };
}

export function buildProbe(sig, droppedLine) {
  const clause = sig.ensures.find((e) => e.line === droppedLine);
  if (!clause || !clause.singleLine) return null;
  const params = sig.params.map((p) => `${p.name}: ${p.type}`).join(', ');
  const requires = sig.requires.map((r) => `  requires ${r}`).join('\n');
  const args = sig.params.map((p) => p.name).join(', ');
  const rets = sig.returns.map((r) => r.name).join(', ');
  const call = rets ? `  var ${rets} := TwinCompute(${args});` : `  TwinCompute(${args});`;
  return `\nmethod RedundancyProbe_${droppedLine + 1}(${params})\n${requires}\n{\n${call}\n  assert ${clause.text};\n}\n`;
}

export function planExclusions({ src, lines, mutants, workDir, verifyFn = verify, runR3 = true }) {
  const excludedById = new Map();
  const duplicateOf = new Map();
  const seen = new Map();
  for (const mu of mutants) {
    const whole = normalizeText(mu.make(lines).join('\n'));
    if (whole === normalizeText(src)) { excludedById.set(mu.id, 'R1-identity'); continue; }
    if (seen.has(whole)) { excludedById.set(mu.id, 'R2-duplicate'); duplicateOf.set(mu.id, seen.get(whole)); continue; }
    seen.set(whole, mu.id);
  }

  const redundantSpec = [];
  const dropVerifyCache = new Map();
  const sig = runR3 ? parseTwinSignature(lines) : null;
  if (sig) {
    const probeDir = path.join(workDir, 'probes');
    mkdirSync(probeDir, { recursive: true });
    for (const mu of mutants) {
      if (excludedById.has(mu.id) || mu.family !== 'S1') continue;
      const clause = sig.ensures.find((e) => e.line === mu.line);
      if (!clause || !clause.singleLine) continue;
      const probe = buildProbe(sig, mu.line);
      if (!probe) continue;
      const dropText = mu.make(lines).join('\n');
      const dropPath = path.join(probeDir, `drop-${mu.id}.dfy`);
      writeFileSync(dropPath, dropText);
      const dv = verifyFn(dropPath);
      dropVerifyCache.set(mu.id, dv);
      if (dv.errors !== 0) continue;
      const probePath = path.join(probeDir, `probe-${mu.id}.dfy`);
      writeFileSync(probePath, dropText + probe);
      const pv = verifyFn(probePath);
      if (pv.errors === 0) {
        excludedById.set(mu.id, 'R3-redundant-spec');
        redundantSpec.push({ id: mu.id, line: mu.line + 1, clause: clause.text });
      }
    }
  }
  return { excludedById, duplicateOf, redundantSpec, dropVerifyCache };
}

function copyTree(from, to) {
  if (!existsSync(from)) return;
  mkdirSync(to, { recursive: true });
  for (const e of readdirSync(from, { withFileTypes: true })) {
    const a = path.join(from, e.name), b = path.join(to, e.name);
    if (e.isDirectory()) copyTree(a, b);
    else if (e.isFile()) copyFileSync(a, b);
  }
}

function setupReplayScratch(targetDir, outDir) {
  const jobs = [
    [path.join(targetDir, 'twin-js'), path.join(outDir, 'twin-js')],
    [path.join(targetDir, 'src'), path.join(outDir, 'src')],
  ];
  for (const [a, b] of jobs) copyTree(a, b);
  for (const f of ['twin-driver.js', 'twin-driver-core.js', 'twin-compare.json']) {
    const a = path.join(targetDir, f);
    if (existsSync(a)) copyFileSync(a, path.join(outDir, f));
  }
}

const requireAbs = createRequire(import.meta.url);
function replay(outDir, dfyText) {
  if (!existsSync(path.join(outDir, 'twin-driver.js'))) return { diverged: false, why: 'no-driver' };
  const twinJsDir = path.join(outDir, 'twin-js');
  writeFileSync(path.join(twinJsDir, 'model.dfy'), dfyText.join('\n'));
  const tr = spawnSync(DAFNY, ['translate', 'js', '--no-verify', '--include-runtime', 'model.dfy'], { cwd: twinJsDir, encoding: 'utf8', timeout: 180000 });
  if (tr.status !== 0) return { diverged: true, why: 'translate-failed' };
  const mjp = path.join(twinJsDir, 'model.js');
  const mj = readFileSync(mjp, 'utf8');
  if (!/module\.exports\s*=/.test(mj)) writeFileSync(mjp, mj + '\nmodule.exports = { _module, _dafny, BigNumber };\n');
  delete requireAbs.cache[requireAbs.resolve(mjp)];
  let driver;
  try { driver = requireAbs(path.join(outDir, 'twin-driver.js')); } catch { return { diverged: true, why: 'driver-load' }; }
  const fix = JSON.parse(readFileSync(path.join(outDir, 'src', 'fixtures.json'), 'utf8'));
  const cmp = JSON.parse(readFileSync(path.join(outDir, 'twin-compare.json'), 'utf8'));
  function getByPath(obj, p) { let cur = obj; for (const part of p.split('.')) { if (cur == null) return undefined; if (part === 'length') { cur = Array.isArray(cur) ? cur.length : String(cur).length; continue; } cur = cur[part]; } return cur; }
  const num = (v) => (v == null ? NaN : typeof v === 'number' ? v : typeof v === 'object' && typeof v.toNumber === 'function' ? v.toNumber() : Number(String(v)));
  for (const v of fix.vectors || []) {
    let out; try { out = driver.run(v.policy_parameters); } catch { return { diverged: true, why: 'vector ' + v.name }; }
    for (const s of cmp.numeric || []) { const d = Math.abs(num(getByPath(v.output_payload, s.path)) - num(getByPath(out, s.path))); if (!(d <= s.tol)) return { diverged: true, why: `${v.name}.${s.path}` }; }
    for (const p of cmp.exact || []) { if (String(getByPath(v.output_payload, p)) !== String(getByPath(out, p))) return { diverged: true, why: `${v.name}.${p}` }; }
  }
  return { diverged: false, why: '' };
}

function parseArgs(argv) {
  let targetArg = null, outArg = null, maxWallMin = 18;
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--out') { outArg = argv[++i]; if (!outArg) throw new Error('--out requires a directory'); }
    else if (a.startsWith('--out=')) outArg = a.slice(6);
    else if (a.startsWith('--')) throw new Error(`unknown flag ${a}`);
    else if (targetArg === null) targetArg = a;
    else maxWallMin = Number(a);
  }
  return { targetArg, outArg, maxWallMin };
}

export function run(argv) {
  const started = Date.now();
  const { targetArg, outArg, maxWallMin } = parseArgs(argv);
  const targetDir = path.resolve(process.cwd(), targetArg || '');
  if (!targetArg || !existsSync(targetDir)) { console.error('bad targetDir'); process.exit(2); }
  const outDir = outArg ? path.resolve(process.cwd(), outArg) : targetDir;
  mkdirSync(outDir, { recursive: true });
  const mutantsDir = path.join(outDir, 'mutants');
  mkdirSync(mutantsDir, { recursive: true });

  const src = readFileSync(path.join(targetDir, 'model.dfy'), 'utf8');
  const { lines, mutants } = generateMutants(src);
  setupReplayScratch(targetDir, outDir);

  const { excludedById, duplicateOf, redundantSpec, dropVerifyCache } = planExclusions({ src, lines, mutants, workDir: outDir });
  console.error(`dafny-mutate: ${path.basename(targetDir)} exclusions planned in ${Math.round((Date.now() - started) / 1000)}s (R3 probes ${redundantSpec.length} redundant so far)`);

  const wrapper = wrapperLineSet(lines);
  // R7: TwinCompute ensures clauses that hold for arbitrary outputs are vacuous.
  const r7Dir = path.join(outDir, 'r7'); mkdirSync(r7Dir, { recursive: true });
  const vacuous = vacuousLines(src, { workDir: r7Dir, dafny: DAFNY });
  const executed = [], skippedForWall = [];
  for (const mu of mutants) {
    if (!excludedById.has(mu.id) && wrapper.has(mu.line)) excludedById.set(mu.id, wrapper.get(mu.line));
    if (!excludedById.has(mu.id) && vacuous.has(mu.line)) excludedById.set(mu.id, 'R7-vacuous');
    if (excludedById.has(mu.id)) continue;
    if ((Date.now() - started) / 60000 > maxWallMin) { skippedForWall.push(mu.id); continue; }
    const dfyText = mu.make(lines);
    const p = path.join(mutantsDir, mu.id + '.dfy');
    writeFileSync(p, dfyText.join('\n'));
    const v = dropVerifyCache.has(mu.id) ? dropVerifyCache.get(mu.id) : verify(p);
    if (v.malformed) { excludedById.set(mu.id, 'R4-malformed'); continue; }
    // v4: errors>0 with a time out is inconclusive -- in the denominator, never a kill.
    const s = scoreVerify(v);
    let killed = s.killed, killer = s.killer;
    if (!killed && mu.family === 'B') {
      const rp = replay(outDir, dfyText);
      if (rp.diverged) { killed = true; killer = 'replay'; }
    }
    executed.push({ id: mu.id, family: mu.family, line: mu.line + 1, killed, killer, inconclusive: s.inconclusive, timedOut: v.timedOut === true, errors: v.errors, tail: v.out });
    if (executed.length % 10 === 0) console.error(`dafny-mutate: ${path.basename(targetDir)} ${executed.length}/${mutants.length} verified in ${Math.round((Date.now() - started) / 1000)}s`);
  }

  const origTwinModel = path.join(targetDir, 'twin-js', 'model.dfy');
  if (existsSync(origTwinModel)) {
    const scratchTwin = path.join(outDir, 'twin-js', 'model.dfy');
    copyFileSync(origTwinModel, scratchTwin);
    spawnSync(DAFNY, ['translate', 'js', '--no-verify', '--include-runtime', 'model.dfy'], { cwd: path.join(outDir, 'twin-js'), encoding: 'utf8', timeout: 180000 });
    const mjp = path.join(outDir, 'twin-js', 'model.js');
    try {
      const mj = readFileSync(mjp, 'utf8');
      if (!/module\.exports\s*=/.test(mj)) writeFileSync(mjp, mj + '\nmodule.exports = { _module, _dafny, BigNumber };\n');
    } catch { /* no twin translation present */ }
  }

  const killed = executed.filter((e) => e.killed).length;
  const inconclusive = executed.filter((e) => e.inconclusive).length;
  const byFamily = {};
  for (const fam of ['S1', 'S2', 'S3', 'B']) {
    const ex = executed.filter((e) => e.family === fam);
    byFamily[fam] = { executed: ex.length, killed: ex.filter((e) => e.killed).length, inconclusive: ex.filter((e) => e.inconclusive).length };
  }
  const killRate = executed.length ? killed / executed.length : 0;
  const exCount = { R1: 0, R2: 0, R3: 0, R4: 0, R5: 0, R6: 0, R7: 0 };
  for (const r of excludedById.values()) { const k = r.slice(0, 2); if (k in exCount) exCount[k]++; }
  const execById = new Map(executed.map((e) => [e.id, e]));
  const wallSet = new Set(skippedForWall);
  const records = mutants.map((mu) => {
    const rec = { id: mu.id, family: mu.family, line: mu.line + 1 };
    if (excludedById.has(mu.id)) {
      rec.status = 'excluded';
      rec.excluded = excludedById.get(mu.id);
      if (duplicateOf.has(mu.id)) rec.duplicateOf = duplicateOf.get(mu.id);
    } else if (wallSet.has(mu.id)) {
      rec.status = 'wall-skipped';
    } else {
      const e = execById.get(mu.id);
      rec.status = 'executed';
      rec.killed = e.killed; rec.killer = e.killer; rec.inconclusive = e.inconclusive; rec.errors = e.errors; rec.tail = e.tail;
    }
    return rec;
  });
  const log = {
    target: path.basename(targetDir), scorer: 'dafny-mutate', wallMs: Date.now() - started,
    generated: mutants.length,
    excluded: { ...exCount, total: Object.values(exCount).reduce((a, b) => a + b, 0) },
    redundantSpec,
    executed: executed.length, killed, inconclusive,
    killRate: Math.round(killRate * 1000) / 1000, gate: killRate >= 0.8,
    byFamily, skippedForWall: skippedForWall.length,
    mutants: records,
  };
  const logPath = path.join(outDir, 'mutation-log.v2.json');
  writeFileSync(logPath, JSON.stringify(log, null, 1));
  console.log(`dafny-mutate: ${log.target} ${killed}/${executed.length} killed (rate ${log.killRate}, gate>=0.8 ${log.gate}); excluded R1=${exCount.R1} R2=${exCount.R2} R3=${exCount.R3}; redundantSpec=${redundantSpec.length}; families ${JSON.stringify(byFamily)}; inconclusive ${inconclusive} (time out, counted, not a kill); wallSkipped ${skippedForWall.length}`);
  return log;
}

const isMain = process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href;
if (isMain) {
  const log = run(process.argv.slice(2));
  process.exit(log.gate ? 0 : 1);
}
