#!/usr/bin/env node
// seed-yearparams.mjs - one-shot, deterministic seed of the year-parameter registry
// data file from the figures the kernels carry today (YEARPARAM-REGISTRY-WU1).
// Values are copied verbatim by evaluating each kernel's table; no new year, no new
// capture. Reads kernels; writes only chaingraph/kernels/_yearparams.data.json.
//   node scripts/seed-yearparams.mjs [--root <repo>] [--check]
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { TABLE_SPECS, kernelFile, tableLiteral, evalTables, sha256Hex, tableEntries } from './lib/yearparams-extract.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const argv = process.argv.slice(2);
const ri = argv.indexOf('--root');
const root = ri >= 0 ? path.resolve(argv[ri + 1]) : path.resolve(here, '..');
const check = argv.includes('--check');
const outFile = path.join(root, 'chaingraph', 'kernels', '_yearparams.data.json');

function citationOf(v) {
  if (v && typeof v === 'object' && !Array.isArray(v)) {
    for (const f of ['fr_citation', 'source', 'table_source']) if (typeof v[f] === 'string') return v[f];
  }
  return 'kernel table row (no per-row citation recorded in the kernel)';
}

export function buildData(rootDir) {
  const families = [];
  for (const spec of TABLE_SPECS) {
    const file = kernelFile(rootDir, spec.art);
    const src = fs.readFileSync(file, 'utf8');
    const tbl = evalTables(src, [spec.table])[spec.table];
    const rows = tableEntries(spec.shape, tbl).map(({ key, value }) => {
      if (!/^[0-9]{4}$/.test(key)) throw new Error(spec.family_id + ': non-year key ' + key);
      const digest = value && typeof value === 'object' && typeof value.source_digest === 'string' && value.source_digest.startsWith('sha256:')
        ? value.source_digest.slice(7) : null;
      return {
        key,
        valid_from: key + '-01-01',
        valid_through: key + '-12-31',
        source_citation: citationOf(value),
        capture: { path: null, sha256: digest },
        value,
      };
    });
    families.push({
      family_id: spec.family_id,
      kernel: path.basename(file, '.kernel.mjs'),
      table: spec.table,
      shape: spec.shape,
      literal_sha256: sha256Hex(tableLiteral(src, spec.table)),
      rows,
    });
  }
  return { schema: 1, note: 'Seeded verbatim from the kernel tables as they are; no new year, no new capture. valid_from/valid_through are the calendar year of the key.', families };
}

const isMain = process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (isMain) {
  const text = JSON.stringify(buildData(root), null, 2) + '\n';
  if (check) {
    const cur = fs.existsSync(outFile) ? fs.readFileSync(outFile, 'utf8') : '';
    if (cur !== text) { console.error('seed-yearparams: data file differs from a fresh seed'); process.exit(1); }
    console.log('seed-yearparams: data file equals a fresh seed');
  } else {
    fs.writeFileSync(outFile, text);
    console.log('seed-yearparams: wrote ' + outFile);
  }
}
