// yearparams-extract.mjs - read-only extraction of year tables from kernel source
// (YEARPARAM-REGISTRY-WU1). Reads kernels; never writes or edits them.
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import crypto from 'node:crypto';

// The 12 true multi-year kernels. shape 'object' = { year: value }, 'pairs' = [[year, ...rest]].
export const TABLE_SPECS = [
  { art: 'art-218', table: 'QM_TIERS_BY_YEAR', shape: 'object', family_id: 'art-218.qm-tiers-by-year' },
  { art: 'art-220', table: 'QM_POINTS_FEES', shape: 'object', family_id: 'art-220.qm-points-fees' },
  { art: 'art-220', table: 'HOEPA', shape: 'object', family_id: 'art-220.hoepa' },
  { art: 'art-220', table: 'HPML', shape: 'object', family_id: 'art-220.hpml' },
  { art: 'art-220', table: 'CARD_PENALTY', shape: 'object', family_id: 'art-220.card-penalty' },
  { art: 'art-223', table: 'TABLES', shape: 'object', family_id: 'art-223.cll-tables' },
  { art: 'art-234', table: 'HOEPA_PF', shape: 'object', family_id: 'art-234.hoepa-pf' },
  { art: 'art-235', table: 'SMALL_ORIGINATOR_ASSET_LIMIT_BY_YEAR', shape: 'object', family_id: 'art-235.small-originator-asset-limit' },
  { art: 'art-235', table: 'INSURED_INSTITUTION_ASSET_LIMIT_BY_YEAR', shape: 'object', family_id: 'art-235.insured-institution-asset-limit' },
  { art: 'art-338', table: 'PARAMS', shape: 'object', family_id: 'art-338.withholding-params' },
  { art: 'art-339', table: 'PARAMS', shape: 'object', family_id: 'art-339.gross-to-net-params' },
  { art: 'art-365', table: 'SBIE_RATES', shape: 'object', family_id: 'art-365.sbie-rates' },
  { art: 'art-456', table: 'DEFAULT_SIMPLIFIED_ETR_RATES', shape: 'object', family_id: 'art-456.simplified-etr-rates' },
  { art: 'art-617', table: 'PLAN_YEAR_PARAMS', shape: 'object', family_id: 'art-617.plan-year-params' },
  { art: 'art-70', table: 'MARKUP_BY_YEAR', shape: 'object', family_id: 'art-70.markup-by-year' },
  { art: 'art-713', table: 'SS_WAGE_BASE_TABLE', shape: 'pairs', family_id: 'art-713.ss-wage-base' },
  { art: 'art-713', table: 'QBI_THRESHOLD_TABLE', shape: 'pairs', family_id: 'art-713.qbi-threshold' },
];

export function kernelsDir(root) { return path.join(root, 'chaingraph', 'kernels'); }

export function kernelFile(root, art) {
  const dir = kernelsDir(root);
  const hits = fs.readdirSync(dir).filter((f) => f.startsWith(art + '-') && f.endsWith('.kernel.mjs'));
  if (hits.length !== 1) throw new Error('kernel file for ' + art + ': expected 1, found ' + hits.length);
  return path.join(dir, hits[0]);
}

// Text of `const NAME = <literal>;` initializer, found by bracket matching that
// skips strings, template literals and comments.
export function tableLiteral(source, name) {
  const m = new RegExp('^const ' + name + '\\s*=\\s*', 'm').exec(source);
  if (!m) throw new Error('table not found: ' + name);
  const start = m.index + m[0].length;
  let i = start, depth = 0;
  for (; i < source.length; i++) {
    const c = source[i], n = source[i + 1];
    if (c === '/' && n === '/') { while (i < source.length && source[i] !== '\n') i++; continue; }
    if (c === '/' && n === '*') { i = source.indexOf('*/', i + 2) + 1; continue; }
    if (c === "'" || c === '"' || c === '`') {
      const q = c; i++;
      while (i < source.length && source[i] !== q) { if (source[i] === '\\') i++; i++; }
      continue;
    }
    if (c === '{' || c === '[' || c === '(') depth++;
    else if (c === '}' || c === ']' || c === ')') depth--;
    else if (c === ';' && depth === 0) break;
  }
  return source.slice(start, i);
}

// Evaluate the kernel as a plain script (imports and export keywords stripped, as the
// guest VM does) and return the named tables, deep-cloned through JSON.
export function evalTables(source, names) {
  const body = source
    .replace(/^import\s+.*$/gm, '')
    .replace(/^export\s+\{[^}]*\}\s*;?\s*$/gm, '')
    .replace(/^export\s+(?=(async\s+)?function\b|const\b|class\b)/gm, '');
  const code = 'function executionHash(){return "";}\nfunction policyParametersHash(){return "";}\n' + body +
    '\n;(function(){ return JSON.stringify({' + names.map((n) => JSON.stringify(n) + ':' + n).join(',') + '}); })()';
  const out = vm.runInNewContext(code, {}, { timeout: 5000 });
  return JSON.parse(out);
}

export function sha256Hex(text) { return crypto.createHash('sha256').update(text, 'utf8').digest('hex'); }

// Canonical JSON (sorted keys) for deep comparison.
export function canon(v) {
  if (Array.isArray(v)) return '[' + v.map(canon).join(',') + ']';
  if (v && typeof v === 'object') return '{' + Object.keys(v).sort().map((k) => JSON.stringify(k) + ':' + canon(v[k])).join(',') + '}';
  return JSON.stringify(v);
}

// Kernel table value -> ordered [{ key, value }] rows.
export function tableEntries(shape, tbl) {
  if (shape === 'pairs') return tbl.map((e) => ({ key: String(e[0]), value: e.slice(1) }));
  return Object.keys(tbl).map((k) => ({ key: k, value: tbl[k] }));
}

// Rebuild the kernel-shaped table from registry rows (via the given lookup function).
export function rebuildTable(shape, family, lookup, keys) {
  const rows = keys.map((k) => {
    const r = lookup(family, k);
    if (!r.ok) throw new Error('lookup refused covered key ' + k + ' in ' + family.family_id);
    return { key: k, value: r.value };
  });
  if (shape === 'pairs') return rows.map((r) => [r.key, ...r.value]);
  const o = {};
  for (const r of rows) o[r.key] = r.value;
  return o;
}
