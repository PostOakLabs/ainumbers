#!/usr/bin/env node
// check-freshness-visible-date.test.mjs — red tests for the two dated-fact gates (FRESHNESS-VISIBLE-DATE-1).
//
// Each case builds a temporary tree (copies of the gate script, its two helper modules, a ledger and
// a page), runs the gate there and checks the exit code. Live data and pages are only read, never
// written. Set FRESHNESS_TEST_SCRIPTS_DIR to a folder holding older copies of the two gate scripts
// to run the same cases against them.
//
// Usage: node scripts/check-freshness-visible-date.test.mjs
import { mkdtempSync, mkdirSync, copyFileSync, writeFileSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = resolve(HERE, '..');
const SCRIPTS_SRC = process.env.FRESHNESS_TEST_SCRIPTS_DIR ? resolve(process.env.FRESHNESS_TEST_SCRIPTS_DIR) : HERE;
const MS_PER_DAY = 24 * 60 * 60 * 1000;

const results = [];
function check(name, ok, detail) {
  results.push({ name, ok });
  console.log(`${ok ? 'PASS' : 'FAIL'}  ${name}${ok ? '' : `  -- ${detail}`}`);
}

function isoDaysAgo(n) {
  return new Date(Date.now() - n * MS_PER_DAY).toISOString().slice(0, 10);
}

function makeTree(scriptName) {
  const root = mkdtempSync(join(tmpdir(), 'fresh-vis-'));
  mkdirSync(join(root, 'scripts'));
  mkdirSync(join(root, 'data'));
  mkdirSync(join(root, 'chaingraph'));
  copyFileSync(join(SCRIPTS_SRC, scriptName), join(root, 'scripts', scriptName));
  for (const helper of ['denominator-sentinel.mjs', '_git-env-lib.mjs']) {
    copyFileSync(join(HERE, helper), join(root, 'scripts', helper));
  }
  return root;
}

function run(root, scriptName) {
  const r = spawnSync(process.execPath, [join(root, 'scripts', scriptName)], { encoding: 'utf8' });
  return { code: r.status, out: `${r.stdout}${r.stderr}` };
}

// ── bank facts ────────────────────────────────────────────────────────────────────────────────────
const BANK = 'check-bank-fact-freshness.mjs';
const NODE = 'art-999-test-node';
const bankPage = (body) => `<!doctype html><html><head><title>t</title></head><body>${body}</body></html>`;

function bankCase(name, { entry, page, expectCode, expectText }) {
  const root = makeTree(BANK);
  try {
    writeFileSync(join(root, 'data/bank-fact-freshness.json'), JSON.stringify({ entries: entry === null ? [] : [{ id: 'e1', node: NODE, fact: 'f', source_url: 'https://example.com', ...entry }] }));
    if (page !== undefined) writeFileSync(join(root, 'chaingraph', `${NODE}.html`), page);
    const { code, out } = run(root, BANK);
    const ok = code === expectCode && (!expectText || expectText.test(out));
    check(`bank: ${name}`, ok, `exit ${code}, wanted ${expectCode}${expectText ? ` and ${expectText}` : ''}; output: ${out.trim().slice(0, 300)}`);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
}

const D = isoDaysAgo(10);
bankCase('date visible exits 0 (control)', { entry: { verified_on: D }, page: bankPage(`<p class="fact-stamp">Verified ${D}</p>`), expectCode: 0 });
bankCase('(a) date missing exits 1', { entry: {}, page: bankPage(`<p>Verified ${D}</p>`), expectCode: 1 });
bankCase('(b) date unparsable exits 1', { entry: { verified_on: 'sometime in autumn' }, page: bankPage('<p>Verified sometime in autumn</p>'), expectCode: 1 });
bankCase('(c1) date only in a script block exits 1', { entry: { verified_on: D }, page: bankPage(`<script>var s="Verified ${D}";</script><p>no stamp</p>`), expectCode: 1 });
bankCase('(c2) date only in a comment exits 1', { entry: { verified_on: D }, page: bankPage(`<!-- Verified ${D} --><p>no stamp</p>`), expectCode: 1 });
bankCase('(c3) a different date shown exits 1', { entry: { verified_on: D }, page: bankPage(`<p>Verified ${isoDaysAgo(50)}</p>`), expectCode: 1 });
bankCase('(c4) no page for the node exits 1', { entry: { verified_on: D }, page: undefined, expectCode: 1 });
const OLD = isoDaysAgo(400);
bankCase('(d) visible date 400 days old exits 0 and prints the notice', { entry: { verified_on: OLD }, page: bankPage(`<p>Verified ${OLD}</p>`), expectCode: 0, expectText: /notice/ });
bankCase('(e) empty ledger exits 1', { entry: null, page: bankPage('<p>x</p>'), expectCode: 1 });

// ── deadline wall ─────────────────────────────────────────────────────────────────────────────────
const DEADLINE = 'check-deadline-freshness.mjs';
const livePage = readFileSync(join(REPO, 'deadline-wall.html'), 'utf8');
const liveEntries = JSON.parse(readFileSync(join(REPO, 'data/reg-deadlines.json'), 'utf8'));
const MARKER = 'var REG_DEADLINES = ';

function pageWithEntries(html, entries) {
  const markerAt = html.indexOf(MARKER);
  const arrayAt = html.indexOf('[', markerAt);
  const endAt = html.indexOf('\n];', arrayAt);
  const literal = `[\n${entries.map((e) => JSON.stringify(e)).join(',\n')}\n];`;
  return html.slice(0, arrayAt) + literal + html.slice(endAt + 3);
}

function deadlineCase(name, { mutate, mutatePage, expectCode, expectText }) {
  const root = makeTree(DEADLINE);
  try {
    let entries = JSON.parse(JSON.stringify(liveEntries.entries));
    let ledger = { ...liveEntries };
    if (mutate) entries = mutate(entries);
    ledger.entries = entries;
    writeFileSync(join(root, 'data/reg-deadlines.json'), JSON.stringify(ledger));
    let html = pageWithEntries(livePage, entries);
    if (mutatePage) html = mutatePage(html);
    writeFileSync(join(root, 'deadline-wall.html'), html);
    const { code, out } = run(root, DEADLINE);
    const ok = code === expectCode && (!expectText || expectText.test(out));
    check(`deadline: ${name}`, ok, `exit ${code}, wanted ${expectCode}${expectText ? ` and ${expectText}` : ''}; output: ${out.trim().slice(0, 300)}`);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
}

deadlineCase('date shown exits 0 (control)', { expectCode: 0 });
deadlineCase('(a) date missing exits 1', { mutate: (es) => { delete es[0].verified_on; return es; }, expectCode: 1 });
deadlineCase('(b) date unparsable exits 1', { mutate: (es) => { es[0].verified_on = 'sometime in autumn'; return es; }, expectCode: 1 });
deadlineCase('(c1) card no longer prints the date exits 1', {
  mutatePage: (h) => h.replace(/Verified\s*'\s*\+\s*escHtml\(\s*e\.verified_on\s*\)/, "Verified'+escHtml('')"),
  expectCode: 1,
});
deadlineCase('(c2) banner no longer prints the date exits 1', {
  mutatePage: (h) => h.replace(/Last verified\s*'\s*\+\s*escHtml\(\s*oldest\s*\)/, "Last verified'+escHtml('')"),
  expectCode: 1,
});
deadlineCase('(d) dates 400 days old exit 0 and print the notice', {
  mutate: (es) => es.map((e) => ({ ...e, verified_on: OLD })),
  expectCode: 0,
  expectText: /notice/,
});
deadlineCase('(e) empty ledger exits 1', { mutate: () => [], expectCode: 1 });

const failed = results.filter((r) => !r.ok);
console.log(`\n${results.length - failed.length}/${results.length} passed`);
process.exit(failed.length ? 1 : 0);
