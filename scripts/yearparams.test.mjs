#!/usr/bin/env node
// yearparams.test.mjs - selftests for the year-parameter registry (YEARPARAM-REGISTRY-WU1).
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { validateData, build, renderBundle } from './gen-yearparams.mjs';
import { runDifferential } from './yearparams-differential.mjs';
import { tableLiteral, evalTables, canon } from './lib/yearparams-extract.mjs';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const dir = path.join(root, 'chaingraph', 'kernels');
let pass = 0, fail = 0;
function t(name, fn) {
  try { const r = fn(); if (r && typeof r.then === 'function') throw new Error('sync only'); pass++; }
  catch (e) { fail++; console.error('FAIL ' + name + ': ' + e.message); }
}
const ok = (c, m) => { if (!c) throw new Error(m || 'assertion'); };

const data = JSON.parse(fs.readFileSync(path.join(dir, '_yearparams.data.json'), 'utf8'));
const helper = await import(pathToFileURL(path.join(dir, '_yearparams.mjs')).href);
const fam = { family_id: 'x', rows: [
  { key: '2025', valid_from: '2025-01-01', valid_through: '2025-12-31', value: { a: 1 } },
  { key: '2026', valid_from: '2026-01-01', valid_through: '2026-12-31', value: { a: 2 } },
] };

t('registry data validates', () => ok(validateData(data).length === 0, validateData(data).join(';')));
t('bundle is fresh', () => ok(fs.readFileSync(path.join(dir, '_yearparams.bundle.mjs'), 'utf8') === build(root).text));
t('bundle has no import line', () => ok(!/^import\s/m.test(build(root).text)));
t('covered year returns its row', () => ok(helper.lookupYear(fam, 2026).value.a === 2));
t('string key works', () => ok(helper.lookupYear(fam, '2025').value.a === 1));
t('year above range refused', () => { const r = helper.lookupYear(fam, 2027); ok(!r.ok && r.error === 'year_not_in_table'); });
t('year below range refused', () => ok(helper.lookupYear(fam, 2024).ok === false));
t('no neighbour fallback', () => ok(helper.lookupYear(fam, 2030).value === undefined));
t('refusal lists available years', () => ok(canon(helper.lookupYear(fam, 2030).available_years) === '[2025,2026]'));
t('refusal flag', () => ok(helper.lookupYear(fam, 2030).compliance_flags[0] === 'LOOKUP_YEAR_UNAVAILABLE'));
t('null key refused', () => ok(helper.lookupYear(fam, null).ok === false));
t('undefined key refused', () => ok(helper.lookupYear(fam, undefined).ok === false));
t('empty key refused', () => ok(helper.lookupYear(fam, '').ok === false));
t('date inside validity ok', () => ok(helper.lookupYear(fam, 2026, { date: '2026-06-30' }).ok));
t('date outside validity refused', () => ok(helper.lookupYear(fam, 2026, { date: '2027-01-01' }).error === 'date_outside_validity'));
t('validity edges inclusive', () => ok(helper.lookupYear(fam, 2026, { date: '2026-12-31' }).ok && helper.lookupYear(fam, 2026, { date: '2026-01-01' }).ok));
t('validate rejects bad schema', () => ok(validateData({ schema: 2 }).length > 0));
t('validate rejects reversed validity', () => {
  const bad = JSON.parse(JSON.stringify(data)); bad.families[0].rows[0].valid_from = '2099-01-01';
  ok(validateData(bad).some((e) => e.includes('valid_from after')));
});
t('validate rejects missing citation', () => {
  const bad = JSON.parse(JSON.stringify(data)); bad.families[0].rows[0].source_citation = '';
  ok(validateData(bad).some((e) => e.includes('source_citation')));
});
t('validate rejects bad capture sha', () => {
  const bad = JSON.parse(JSON.stringify(data)); bad.families[0].rows[0].capture.sha256 = 'zz';
  ok(validateData(bad).some((e) => e.includes('capture.sha256')));
});
t('validate rejects duplicate key', () => {
  const bad = JSON.parse(JSON.stringify(data)); bad.families[0].rows.push(bad.families[0].rows[0]);
  ok(validateData(bad).some((e) => e.includes('duplicate key')));
});
t('tableLiteral skips braces in strings', () => ok(tableLiteral("const T = { a: '}', b: [1] };\n", 'T') === "{ a: '}', b: [1] }"));
t('evalTables reads a const table', () => ok(evalTables("import x from './y.mjs';\nconst T = { 1: 2 };\n", ['T']).T['1'] === 2));
t('render is deterministic', () => ok(renderBundle('export function f(){}\n', data) === renderBundle('export function f(){}\n', data)));

// Differential: positive control then a seeded mutation must be caught.
const diff = await runDifferential(root);
t('differential: all tables MATCH', () => ok(diff.bad === 0 && diff.rows.length === data.families.length));
// Mutation control (async, so outside t()).
{
  const tmp = fs.mkdtempSync(path.join(root, '.tmp-yp-'));
  try {
    fs.mkdirSync(path.join(tmp, 'chaingraph'));
    fs.cpSync(dir, path.join(tmp, 'chaingraph', 'kernels'), { recursive: true });
    const f = path.join(tmp, 'chaingraph', 'kernels', '_yearparams.bundle.mjs');
    const src = fs.readFileSync(f, 'utf8');
    const mutated = src.replace('"tier_1_min": 137958', '"tier_1_min": 137959');
    if (mutated === src) { fail++; console.error('FAIL mutation did not apply'); }
    else {
      fs.writeFileSync(f, mutated);
      const r = await runDifferential(tmp);
      if (r.bad > 0 && r.rows.some((x) => x.values === 'DIFF')) pass++; else { fail++; console.error('FAIL mutated value not caught'); }
    }
  } finally { fs.rmSync(tmp, { recursive: true, force: true }); }
}
for (const d of fs.readdirSync(root)) if (d.startsWith('.tmp-yp-')) fs.rmSync(path.join(root, d), { recursive: true, force: true });

console.log('yearparams.test: ' + pass + ' passed, ' + fail + ' failed');
process.exit(fail ? 1 : 0);
