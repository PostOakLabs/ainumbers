#!/usr/bin/env node
// rescore-v3.mjs -- recompute a v2/v3 mutation log's kill rate under the current rules, without re-running Dafny.
// R4 (malformed): a mutant whose Dafny output reports parse or resolution/type errors (and no
//   "N verified, M errors" summary) was never a valid program. Excluded, not counted as killed.
// R5 (wrapper): a mutant on a line inside a `method` other than TwinCompute (pin or consumer
//   wrappers) is excluded. Needs the scored model.dfy; by default the log's grandparent folder
//   (<target>/<mutation-dir>/<log>.json -> <target>/model.dfy), or pass --model <file> after a log.
// Usage: node rescore-v3.mjs <log.json> [--model <model.dfy>] [<log.json> ...]
import { readFileSync, existsSync } from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

const MALFORMED = /parse errors? detected|resolution\/type errors? detected/i;
const SUMMARY = /\d+ verified, \d+ errors?/;
const DECL = /^\s*(?:ghost\s+|static\s+)*(method|lemma|function|predicate|datatype|const|type|module|class|iterator|constructor|twostate)\b(?:\s*\{:[^}]*\})*\s*([A-Za-z_][\w']*)?/;

// R6: lemma lines are excluded too. Returns a Map of 0-based line -> 'R5-wrapper' | 'R6-lemma'.
export function wrapperLineSet(lines) {
  const out = new Map();
  let why = null;
  lines.forEach((ln, i) => {
    const d = ln.match(DECL);
    if (d) why = (d[1] === 'method' && d[2] !== 'TwinCompute') ? 'R5-wrapper' : (d[1] === 'lemma' ? 'R6-lemma' : null);
    if (why) out.set(i, why);
  });
  return out;
}

export function rescore(log, modelText = null) {
  const ex = (log.mutants || []).filter((m) => m.status === 'executed');
  const malformed = ex.filter((m) => !SUMMARY.test(m.tail || '') && MALFORMED.test(m.tail || ''));
  const wrap = modelText ? wrapperLineSet(modelText.split(/\r?\n/)) : null;
  const wrapper = wrap ? ex.filter((m) => !malformed.includes(m) && wrap.has(m.line - 1)) : [];
  const valid = ex.filter((m) => !malformed.includes(m) && !wrapper.includes(m));
  const killed = valid.filter((m) => m.killed).length;
  const byFamily = {};
  for (const fam of ['S1', 'S2', 'S3', 'B']) {
    const f = valid.filter((m) => m.family === fam);
    byFamily[fam] = { executed: f.length, killed: f.filter((m) => m.killed).length };
  }
  const rate = valid.length ? killed / valid.length : 0;
  return {
    target: log.target, v2Rate: log.killRate, v2Executed: ex.length, malformed: malformed.length,
    wrapper: wrap ? wrapper.length : null, executed: valid.length, killed,
    killRate: Number(rate.toFixed(3)), gate: rate >= 0.8, byFamily,
  };
}

const isMain = process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href;
if (isMain) {
  const args = process.argv.slice(2);
  for (let i = 0; i < args.length; i++) {
    const f = args[i];
    let model = null;
    if (args[i + 1] === '--model') { model = args[i + 2]; i += 2; }
    if (!model) { const guess = path.join(path.dirname(path.dirname(f)), 'model.dfy'); if (existsSync(guess)) model = guess; }
    try {
      const r = rescore(JSON.parse(readFileSync(f, 'utf8')), model ? readFileSync(model, 'utf8') : null);
      console.log(JSON.stringify({ file: f, model, ...r }));
    } catch (e) { console.log(JSON.stringify({ file: f, error: String(e.message || e) })); }
  }
}
