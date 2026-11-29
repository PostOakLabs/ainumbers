#!/usr/bin/env node
// build-reseal-batch.test.mjs — controls for the builder's serialisation-style detector additions.
// RISC0-310-R5-BUILDER-SERIAL-2: the padded-exponent style (`"tolerance": 1e-09`, Python-repr two-digit
// exponents; art-325-tvm-irr and art-326-tvm-xirr). Every case is a byte-for-byte round-trip: the old value
// re-serialised in the detected style must equal the original bytes before any splice, and the refusal must
// survive anything the padded form does not reproduce exactly. The gate-side controls stay in
// check-reseal-batch.test.mjs (RISC0-310-R5-CENSUS-EXPORT-1); this file only exercises the builder.

import { readFileSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { restyle, replaceTopLevel, topLevelValueSpan } from './build-reseal-batch.mjs';

const REPO = resolve(dirname(fileURLToPath(import.meta.url)), '..');
let fails = 0;
const check = (name, cond, extra = '') => { console.log(`${cond ? 'ok  ' : 'FAIL'} ${name}${!cond && extra ? ` — ${extra}` : ''}`); if (!cond) fails++; };
const refuses = (text, val, prefix) => { try { restyle(text, val, val, prefix); return false; } catch { return true; } };
const linePrefix = (text, pos) => { const ls = text.lastIndexOf('\n', pos - 1) + 1; return (text.slice(ls, pos).match(/^\s*/) || [''])[0]; };

// ── real shards: the style found ────────────────────────────────────────────────────────────────────────
// art-325-tvm-irr / art-326-tvm-xirr: indent-2 compute_proof at a 6-space key prefix, journal.output tolerance
// written `1e-09`. These round-trips are what the detector addition unlocks; the census in the PR quotes the
// full reproduced/refused counts over main.
for (const nid of ['art-325-tvm-irr', 'art-326-tvm-xirr']) {
  const t = readFileSync(resolve(REPO, 'chaingraph/graph/nodes', `${nid}.json`), 'utf8');
  const parsed = JSON.parse(t);
  check(`${nid}: compute_proof carries a padded exponent token`, t.includes('"tolerance": 1e-09') && parsed.compute_proof.journal.output.tolerance === 1e-9);
  check(`${nid}: padded-exponent style round-trips compute_proof byte for byte`, replaceTopLevel(t, 'compute_proof', parsed.compute_proof) === t);
  check(`${nid}: compute_images stays compact and round-trips`, replaceTopLevel(t, 'compute_images', parsed.compute_images) === t);
}

// ── splice renders the NEW value in the detected style ──────────────────────────────────────────────────
// Same layout and convention as the real shards: a different padded exponent, everything else untouched.
{
  const val = { type: 'ZkVmReceipt', journal: { output: { tol: 1e-9, note: 'bisection' } } };
  const oldText = JSON.stringify(val, null, 2).split('\n').map((l, i) => (i === 0 ? l : '      ' + l)).join('\n').replace('1e-9', '1e-09');
  const patched = replaceTopLevel(`{\n      "compute_proof": ${oldText.replace(/\n/g, '\n  ')}\n    }\n}`, 'compute_proof', { ...val, journal: { output: { tol: 2e-9, note: 'bisection' } } });
  check('exp2 splice: new value keeps the two-digit padded convention (2e-09)', patched.includes('"tol": 2e-09'), JSON.stringify(patched));
  check('exp2 splice: one padded exponent never leaks into surrounding text', !patched.includes('1e-09') && !patched.includes('2e-9'));
}

// ── the original rule is unchanged for texts the plain styles already reproduce ─────────────────────────
check('plain style: an unpadded `1e-9` value still renders unpadded (no style stolen)', (() => {
  const val = { a: 1e-9 };
  const text = JSON.stringify(val, null, 2).split('\n').map((l, i) => (i === 0 ? l : '  ' + l)).join('\n');
  return replaceTopLevel(`{\n  "k": ${text}\n}`, 'k', { a: 2e-9 }) === `{\n  "k": ${text.replace('1e-9', '2e-9')}\n}`;
})(), 'unpadded text must keep the plain first-match');
check('plain style: neighbour shard without exponents is unaffected', (() => {
  const t = readFileSync(resolve(REPO, 'chaingraph/graph/nodes', 'art-324-tvm-npv.json'), 'utf8');
  const parsed = JSON.parse(t);
  return replaceTopLevel(replaceTopLevel(t, 'compute_proof', parsed.compute_proof), 'compute_images', parsed.compute_images) === t;
})());

// ── padding is applied to number tokens only, never to string contents ──────────────────────────────────
check('exp2 precision: `1e-9` inside a string is left alone while a bare `2e-07` token round-trips', (() => {
  const val = { note: 'rate floor 1e-9 applies', prob: 2e-7 };
  const oldText = JSON.stringify(val, null, 2).split('\n').map((l, i) => (i === 0 ? l : '    ' + l)).join('\n').replace('2e-7', '2e-07');
  return restyle(oldText, JSON.parse(oldText), JSON.parse(oldText), '    ') === oldText;
})());
check('exp2 fail-closed: padding inside a string alone is not claimed by the style (rendered unpadded)', (() => {
  // the string carries `1e-09`, the bare token is unpadded: JSON.stringify reproduces the string byte for byte,
  // so this text belongs to the PLAIN style — the padded style must not match, and the render stays unpadded.
  const val = { note: 'floor 1e-09 applies', tol: 1e-9 };
  const oldText = JSON.stringify(val, null, 2).split('\n').map((l, i) => (i === 0 ? l : '    ' + l)).join('\n');
  return restyle(oldText, JSON.parse(oldText), JSON.parse(oldText), '    ') === oldText;
})());
check('exp2 fail-closed: a differently-cased `1E-09` token is still refused', (() => {
  const val = { tol: 1e-9 };
  const oldText = JSON.stringify(val, null, 2).replace('1e-9', '1E-09');
  return refuses(oldText, JSON.parse(oldText), '');
})());
check('exp2 fail-closed: a padded exponent next to a trailing-zero float is still refused', (() => {
  const val = { tol: 1e-9, rate: 0.5 };
  const oldText = JSON.stringify(val, null, 2).replace('1e-9', '1e-09').replace('0.5', '0.50');
  return refuses(oldText, JSON.parse(oldText), '');
})());

// ── the style is layout-independent: every variant round-trips its own layout ───────────────────────────
for (const [name, render] of Object.entries({
  compact: (v) => JSON.stringify(v),
  'compact-spaced': (v) => JSON.stringify(v).replace(/","/g, '", "').replace(/":/g, '": '),
  'indent-4': (v) => JSON.stringify(v, null, 4),
  'indent-tab': (v) => JSON.stringify(v, null, '\t'),
})) {
  const val = { tol: 1e-9 };
  const oldText = render(val).replace('1e-9', '1e-09');
  check(`exp2 variant ${name}: padded exponent round-trips and re-renders padded`, (() => {
    if (restyle(oldText, JSON.parse(oldText), JSON.parse(oldText), '') !== oldText) return false;
    return restyle(oldText, JSON.parse(oldText), { tol: 3e-9 }, '').includes('3e-09');
  })(), JSON.stringify(oldText));
}

// ── topLevelValueSpan still finds the key under the real shards' deeper indent ──────────────────────────
{
  const t = readFileSync(resolve(REPO, 'chaingraph/graph/nodes', 'art-325-tvm-irr.json'), 'utf8');
  const span = topLevelValueSpan(t, 'compute_proof');
  check('span: art-325 compute_proof span starts after `"compute_proof": `', span && t.slice(span[0], span[0] + 1) === '{' && linePrefix(t, t.lastIndexOf('"compute_proof"', span[0])) === '      ');
}

console.log(fails ? `\nbuild-reseal-batch.test: ${fails} FAILED` : '\nbuild-reseal-batch.test: all controls pass');
process.exit(fails ? 1 : 0);
