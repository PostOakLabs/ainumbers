#!/usr/bin/env node
// build-reseal-batch.test.mjs — controls for the builder's serialisation-style detector additions.
// RISC0-310-R5-BUILDER-SERIAL-2: the padded-exponent style (`"tolerance": 1e-09`, Python-repr two-digit
// exponents; art-325-tvm-irr and art-326-tvm-xirr).
// RISC0-310-R5-BUILDER-SERIAL-3: the legacy styles the 8 shards still refused on main carry — art-749's
// indent-1 compute_images; art-563/565/661/664's (compact) and art-619's (spaced-braces) array-lines
// compute_images; art-371/476/661/664's indent-2-mixed compute_proof. Every case is a byte-for-byte
// round-trip: the old value re-serialised in the detected style must equal the original bytes before any
// splice, and the refusal must survive anything the added styles do not reproduce exactly.
// RISC0-310-R5-BUILDER-SERIAL-4: art-284-did-webvh-log-verifier's indent-6 compute_proof and
// compute_images (the census's last refusal) unlock as the appended indent-6 style — still byte-gated,
// so anything indent-6 does not reproduce exactly keeps the refusal. The gate-side controls stay in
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

// ── SERIAL-3 real shards: every key of all 8 round-trips byte for byte ─────────────────────────────────
// Both reseal keys, since the legacy layout can sit on either (art-563/565/619/749: compute_images;
// art-371/476/661/664: compute_proof).
for (const nid of ['art-371-simulate-var-monte-carlo', 'art-476-map-agent-payment-mandate', 'art-563-mt9xx-camt-statement-migration-mapper', 'art-565-kya-x402-scope-verifier', 'art-619-ccd2-aprc-annex3-recompute', 'art-661-interest-accrual-recompute', 'art-664-loan-servicing-waterfall-recompute', 'art-749-solana-paychan-voucher-verifier']) {
  const t = readFileSync(resolve(REPO, 'chaingraph/graph/nodes', `${nid}.json`), 'utf8');
  const parsed = JSON.parse(t);
  check(`${nid}: compute_proof round-trips byte for byte`, replaceTopLevel(t, 'compute_proof', parsed.compute_proof) === t);
  check(`${nid}: compute_images round-trips byte for byte`, replaceTopLevel(t, 'compute_images', parsed.compute_images) === t);
}

// ── SERIAL-4: art-284's indent-6 layout is the appended style and now round-trips byte for byte ─────────
for (const k of ['compute_proof', 'compute_images']) {
  const t = readFileSync(resolve(REPO, 'chaingraph/graph/nodes', 'art-284-did-webvh-log-verifier.json'), 'utf8');
  const parsed = JSON.parse(t);
  check(`art-284-did-webvh-log-verifier: ${k} round-trips byte for byte (indent-6)`, replaceTopLevel(t, k, parsed[k]) === t);
}

// ── SERIAL-4 style: indent-6 (art-284 compute_proof/compute_images) ────────────────────────────────────
{
  const val = { system: 'risc0', journal: { output: { valid: true, failures: [] } } };
  const oldText = JSON.stringify(val, null, 6).split('\n').map((l, i) => (i === 0 ? l : '      ' + l)).join('\n');
  check('indent-6: round-trips and the new value re-renders at six spaces per level', (() => {
    if (restyle(oldText, JSON.parse(oldText), JSON.parse(oldText), '      ') !== oldText) return false;
    const out = restyle(oldText, JSON.parse(oldText), { ...val, system: 'sha256-source' }, '      ');
    return out.startsWith('{\n            "system": "sha256-source"') && out.includes('"valid": true');
  })(), JSON.stringify(oldText));
}
check('indent-6 fail-closed: a 3-space-per-level layout is still refused (no style matches)', (() => {
  const val = { system: 'risc0', journal: { valid: true } };
  const oldText = JSON.stringify(val, null, 3).split('\n').map((l, i) => (i === 0 ? l : '   ' + l)).join('\n');
  return refuses(oldText, JSON.parse(oldText), '   ');
})());
check('indent-6 fail-closed: a 6-space layout with one off-width line is still refused', (() => {
  const val = { system: 'risc0', journal: { valid: true } };
  const oldText = JSON.stringify(val, null, 6).split('\n').map((l, i) => (i === 0 ? l : '      ' + l)).join('\n').replace('\n            ', '\n           ');
  return refuses(oldText, JSON.parse(oldText), '      ');
})());

// ── SERIAL-3 style: indent-1 (art-749 compute_images) ──────────────────────────────────────────────────
{
  const val = { system: 'risc0', n: 1 };
  const oldText = JSON.stringify(val, null, 1).split('\n').map((l, i) => (i === 0 ? l : ' ' + l)).join('\n');
  check('indent-1: round-trips and the new value re-renders at one space per level', (() => {
    if (restyle(oldText, JSON.parse(oldText), JSON.parse(oldText), ' ') !== oldText) return false;
    return restyle(oldText, JSON.parse(oldText), { system: 'risc0', n: 2 }, ' ').includes('"n": 2');
  })(), JSON.stringify(oldText));
}

// ── SERIAL-3 style: array-lines, compact elements (art-563/565/661/664 compute_images) ─────────────────
{
  const el1 = { system: 'sha256-source', image_id: 'sha256:aa', valid_from: '2026-01-01' };
  const el2 = { system: 'risc0', image_id: 'sha256:bb', valid_from: '2026-01-02' };
  const el = (v) => JSON.stringify(v);
  const oldText = `[\n    ${el(el1)},\n    ${el(el2)}\n  ]`;
  check('array-lines-compact: round-trips and the new risc0 entry renders compact, one per line', (() => {
    const head = [el1, { ...el2, image_id: 'sha256:cc' }];
    return restyle(oldText, [el1, el2], head, '  ') === `[\n    ${el(el1)},\n    ${el(head[1])}\n  ]`;
  })(), JSON.stringify(oldText));
}

// ── SERIAL-3 style: array-lines, spaced-braces elements (art-619 compute_images) ───────────────────────
{
  const el1 = { system: 'sha256-source', image_id: 'sha256:aa', valid_from: '2026-01-01' };
  const el2 = { system: 'risc0', image_id: 'sha256:bb', valid_from: '2026-01-02' };
  const el = (v) => `{ ${JSON.stringify(v).slice(1, -1).replace(/","/g, '", "').replace(/":/g, '": ')} }`;
  const oldText = `[\n    ${el(el1)},\n    ${el(el2)}\n  ]`;
  check('array-lines-spaced-braces: round-trips and keeps the brace-padded spacing', (() => {
    const head = [el1, { ...el2, image_id: 'sha256:cc' }];
    return restyle(oldText, [el1, el2], head, '  ') === `[\n    ${el(el1)},\n    ${el(head[1])}\n  ]`;
  })(), JSON.stringify(oldText));
}

// ── SERIAL-3 style: indent-2-mixed (art-371/476/661/664 compute_proof) ─────────────────────────────────
{
  // the legacy single-line spacing: a space after every `,`/`:` outside strings (numbers joined `1, "b"`
  // must space too, so this helper is string-aware like the builder's own one-line renders)
  const oneLine = (v) => JSON.stringify(v).replace(/("(\\.|[^"\\])*")|[:,]/g, (m) => (m.startsWith('"') ? m : `${m} `));
  const val = {
    type: 'ZkVmReceipt',
    counts: { a: 1, b: 2 },
    flags: ['X', 'Y'],
    items: [{ k: 1, v: 'x' }, { k: 2, v: 'y' }],
    nested: { deep: { note: 'z' } },
    empty: [],
  };
  const oldText = [
    '{',
    '  "type": "ZkVmReceipt",',
    `  "counts": ${oneLine(val.counts)},`,
    '  "flags": ["X", "Y"],',
    '  "items": [',
    `    ${oneLine(val.items[0])},`,
    `    ${oneLine(val.items[1])}`,
    '  ],',
    '  "nested": {',
    '    "deep": {',
    '      "note": "z"',
    '    }',
    '  },',
    '  "empty": []',
    '}',
  ].join('\n');
  check('indent-2-mixed: round-trips byte for byte', restyle(oldText, val, val, '') === oldText, JSON.stringify(oldText));
  check('indent-2-mixed: splice keeps the style (all-number object stays inline, re-rendered)', (() => {
    const out = restyle(oldText, val, { ...val, counts: { a: 1, b: 3 } }, '');
    return out.includes('"counts": {"a": 1, "b": 3}') && !out.includes('"b": 2');
  })());
}

// ── SERIAL-3 fail-closed: the mixed style must not claim layouts it does not produce ────────────────────
check('mixed fail-closed: a flat object holding a string value inline is refused (must render multiline)', (() => {
  const oldText = '{\n  "note": {"a": 1, "s": "x"}\n}';
  return refuses(oldText, JSON.parse(oldText), '');
})());
check('mixed fail-closed: an array of objects rendered inline is refused', (() => {
  const oneLine = (v) => JSON.stringify(v).replace(/","/g, '", "').replace(/":/g, '": ');
  const oldText = `{\n  "items": [${oneLine({ k: 1 })}]\n}`;
  return refuses(oldText, JSON.parse(oldText), '');
})());

console.log(fails ? `\nbuild-reseal-batch.test: ${fails} FAILED` : '\nbuild-reseal-batch.test: all controls pass');
process.exit(fails ? 1 : 0);
