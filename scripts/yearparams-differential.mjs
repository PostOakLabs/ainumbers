#!/usr/bin/env node
// yearparams-differential.mjs - differential harness (YEARPARAM-REGISTRY-WU1).
// For each kernel table in the registry: the registry lookup (through the generated
// bundle) must return exactly the kernel's current table value for every covered year,
// the covered key set must equal the kernel's, the table literal digest must match,
// and a year outside the covered range must be refused. Reads kernels; edits nothing.
//   node scripts/yearparams-differential.mjs [--root <repo>]
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { TABLE_SPECS, kernelFile, tableLiteral, evalTables, sha256Hex, canon, tableEntries, rebuildTable } from './lib/yearparams-extract.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));

export async function runDifferential(root) {
  const bundle = await import(pathToFileURL(path.join(root, 'chaingraph', 'kernels', '_yearparams.bundle.mjs')).href);
  const { lookupYear, YEARPARAM_FAMILIES } = bundle;
  const rows = [];
  let bad = 0;
  for (const spec of TABLE_SPECS) {
    const fam = YEARPARAM_FAMILIES.find((f) => f.family_id === spec.family_id);
    const r = { family: spec.family_id, years: 0, values: 'MISSING', literal: 'n/a', refuse: 'n/a' };
    if (!fam) { bad++; rows.push(r); continue; }
    const src = fs.readFileSync(kernelFile(root, spec.art), 'utf8');
    const tbl = evalTables(src, [spec.table])[spec.table];
    const entries = tableEntries(spec.shape, tbl);
    const kernelKeys = entries.map((e) => e.key);
    const regKeys = fam.rows.map((x) => x.key);
    r.years = kernelKeys.length;
    const sameKeys = canon(kernelKeys.slice().sort()) === canon(regKeys.slice().sort());
    let same = sameKeys;
    if (sameKeys) {
      const rebuilt = rebuildTable(spec.shape, fam, lookupYear, kernelKeys);
      same = canon(rebuilt) === canon(tbl);
    }
    r.values = same ? 'MATCH' : 'DIFF';
    r.literal = sha256Hex(tableLiteral(src, spec.table)) === fam.literal_sha256 ? 'MATCH' : 'DIFF';
    const nums = kernelKeys.map(Number).sort((a, b) => a - b);
    const probes = [String(nums[0] - 1), String(nums[nums.length - 1] + 1), '1999'];
    const refused = probes.every((p) => {
      const x = lookupYear(fam, p);
      return x.ok === false && x.error === 'year_not_in_table' && x.compliance_flags[0] === 'LOOKUP_YEAR_UNAVAILABLE' && canon(x.available_years) === canon(nums);
    }) && lookupYear(fam, null).ok === false;
    r.refuse = refused ? 'REFUSED' : 'LEAK';
    if (r.values !== 'MATCH' || r.literal !== 'MATCH' || r.refuse !== 'REFUSED') bad++;
    rows.push(r);
  }
  return { rows, bad };
}

const isMain = process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (isMain) {
  const argv = process.argv.slice(2);
  const ri = argv.indexOf('--root');
  const root = ri >= 0 ? path.resolve(argv[ri + 1]) : path.resolve(here, '..');
  const { rows, bad } = await runDifferential(root);
  console.log('family'.padEnd(46) + 'years  values  literal  out-of-range');
  for (const r of rows) console.log(r.family.padEnd(46) + String(r.years).padEnd(7) + r.values.padEnd(8) + r.literal.padEnd(9) + r.refuse);
  console.log(bad === 0 ? 'yearparams-differential: ' + rows.length + ' tables, every kernel x year MATCH, out-of-range refused' : 'yearparams-differential: FAIL (' + bad + ' tables)');
  process.exit(bad === 0 ? 0 : 1);
}
