#!/usr/bin/env node
// check-deadline-freshness.mjs — deadline-wall freshness gate (SI-DEADLINE-FRESH-1).
//
// WHY: `data/reg-deadlines.json` entries each carry their own `verified_on` stamp,
// and `deadline-wall.html` renders it to the reader (SO #0 option 2/3 — the reader
// performs the freshness check, or reads a dated observation). But nothing asserts
// that stamp is still recent — an entry could go stale for months with no signal.
// This gate derives staleness FROM the entry's own `verified_on` field (never a
// hand-maintained "last checked" ledger) and reds out past a threshold. Per SO #0
// (SURVIVES-THE-MAINTAINER, "no recurring human duty may ship"): this REPLACES the
// standing-quarterly-reverify chore START-INFRA-BUILD-SPEC.md §8 originally
// mandated — the gate reports staleness, it does not promise anyone will act by
// a date. Zero-dependency, node: builtins only (site repo is zero-dep).
//
// WHAT IT CHECKS NOW (FRESHNESS-VISIBLE-DATE-1): every entry has a valid verified_on, the page's
// REG_DEADLINES copy matches the JSON, and the page script prints each entry's verified_on on its
// card and the oldest one in the banner. Age alone no longer fails: a date older than 120 days
// prints a notice and leaves the exit code alone. The visible-date check reads the page source and
// does not run a browser.
//
// Usage:
//   node scripts/check-deadline-freshness.mjs             strict (CI): exit 1 on a missing, invalid or unshown date
//   node scripts/check-deadline-freshness.mjs --summary    counts only, exit 0

import { readFileSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { assertDenominatorOrExit } from './denominator-sentinel.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = resolve(HERE, '..');
const DATA_PATH = resolve(REPO, 'data/reg-deadlines.json');

const SUMMARY = process.argv.includes('--summary');

// The chore this gate replaces was a standing QUARTERLY re-verify. 120 days is a
// quarter (~91 days) plus slack, so a slightly-late check doesn't red the build on
// day 92 — but a genuinely stale entry (no source re-check across a full quarter
// and change) does. Named constant per row's requirement — never a magic number.
const STALE_THRESHOLD_DAYS = 120;

const MS_PER_DAY = 24 * 60 * 60 * 1000;

// The deadline wall carries its own hand-maintained copy of this data (a
// `var REG_DEADLINES = [...]` literal, commented "mirrors data/reg-deadlines.json").
// Nothing compared the two until this gate did, and they HAD already drifted:
// pillar-two-gir's jurisdiction read "OECD / Global" on the page against
// "OECD / Global (model rule; local implementation varies by country)" in the JSON.
const PAGE_PATH = resolve(REPO, 'deadline-wall.html');
const PAGE_MARKER = 'var REG_DEADLINES = ';

const data = JSON.parse(readFileSync(DATA_PATH, 'utf8'));

// ── DENOMINATOR SENTINEL (DENOMINATOR-SENTINEL-1 / F-05) ─────────────────────────────────────────
// `data.entries ?? []` was the hole: a MISSING ledger file throws here (readFileSync), which fails
// closed and is fine — but an EMPTIED or RENAMED `entries` key inside a present file degraded silently
// to zero entries, and the gate closed with "✓ deadline-freshness gate clean — 0 entries, all verified
// within 120 days." Every entry vacuously fresh, nothing checked, exit 0.
//
// Asserted before --summary as well as before the strict path: the ledger being non-empty is a
// precondition of this gate having anything to say in EITHER mode, not a property of the verdict.
const entries = Array.isArray(data.entries) ? data.entries : [];
assertDenominatorOrExit(entries.length, 1, {
  label: 'check-deadline-freshness',
  unit: 'dated deadline entr(y|ies)',
  scope: `data/reg-deadlines.json → .entries[]${Array.isArray(data.entries) ? '' : ' (absent or not an array — present keys: ' + Object.keys(data).join(', ') + ')'}`,
  remedy: 'the entries[] array was emptied, renamed or replaced — restore it: git checkout origin/main -- data/reg-deadlines.json',
});

// ── PAGE PARITY (FRESHNESS-REVERIFY-1) ───────────────────────────────────────────────────────────
// Extract the page's REG_DEADLINES array literal and compare it to the JSON entry for entry. The
// literal is pure JSON (one object per line, no trailing comma, no JS-only syntax), so JSON.parse
// is the whole parser — deliberately NOT a regex field-scrape, which would miss added/removed keys.
// Key order is normalised before comparison: the two copies are the same DATA, not the same bytes.
function canon(value) {
  if (Array.isArray(value)) return value.map(canon);
  if (value && typeof value === 'object') {
    return Object.fromEntries(Object.keys(value).sort().map((k) => [k, canon(value[k])]));
  }
  return value;
}

function readPageEntries() {
  let html;
  try {
    html = readFileSync(PAGE_PATH, 'utf8');
  } catch (err) {
    return { error: `deadline-wall.html unreadable: ${err.message}` };
  }
  const markerAt = html.indexOf(PAGE_MARKER);
  if (markerAt === -1) return { error: `no "${PAGE_MARKER}" block in deadline-wall.html (was the page rewritten?)` };
  const arrayAt = html.indexOf('[', markerAt);
  const endAt = html.indexOf('\n];', arrayAt);
  if (arrayAt === -1 || endAt === -1) return { error: 'REG_DEADLINES block found but its array literal is unterminated (expected a line reading "];")' };
  try {
    return { entries: JSON.parse(html.slice(arrayAt, endAt + 2)) };
  } catch (err) {
    return { error: `REG_DEADLINES array is not parseable JSON: ${err.message}` };
  }
}

const page = readPageEntries();
const parityDiffs = [];
if (!page.error) {
  const jsonById = new Map(entries.map((e) => [e.id, e]));
  const pageById = new Map(page.entries.map((e) => [e.id, e]));
  for (const id of jsonById.keys()) {
    if (!pageById.has(id)) parityDiffs.push(`${id} — present in data/reg-deadlines.json, MISSING from deadline-wall.html`);
  }
  for (const id of pageById.keys()) {
    if (!jsonById.has(id)) parityDiffs.push(`${id} — present in deadline-wall.html, MISSING from data/reg-deadlines.json`);
  }
  for (const [id, jsonEntry] of jsonById) {
    const pageEntry = pageById.get(id);
    if (!pageEntry) continue;
    for (const field of new Set([...Object.keys(jsonEntry), ...Object.keys(pageEntry)])) {
      const a = JSON.stringify(canon(jsonEntry[field]));
      const b = JSON.stringify(canon(pageEntry[field]));
      if (a !== b) parityDiffs.push(`${id}.${field} — JSON ${a ?? '(absent)'} vs page ${b ?? '(absent)'}`);
    }
  }
  const jsonOrder = entries.map((e) => e.id).join(',');
  const pageOrder = page.entries.map((e) => e.id).join(',');
  if (!parityDiffs.length && jsonOrder !== pageOrder) parityDiffs.push('entry ORDER differs between data/reg-deadlines.json and deadline-wall.html');
}

const now = new Date();

// ── VISIBLE-DATE CHECK (FRESHNESS-VISIBLE-DATE-1) ────────────────────────────────────────────────
// The page's own script must print each entry's verified_on on its card and in the banner. Method
// and limit: this reads the page SOURCE for the two statements that write the date. It does not run
// a browser, so it cannot see the rendered DOM, and a reader without JavaScript sees no date because
// the page writes it at load time.
function pageDateErrors() {
  let html;
  try {
    html = readFileSync(PAGE_PATH, 'utf8');
  } catch (err) {
    return [`deadline-wall.html unreadable: ${err.message}`];
  }
  const errs = [];
  if (!/Verified\s*'\s*\+\s*escHtml\(\s*e\.verified_on\s*\)/.test(html)) {
    errs.push('deadline-wall.html no longer prints each entry\'s verified_on on its card (expected "Verified "+escHtml(e.verified_on))');
  }
  const banner = /getElementById\(\s*'verifyBanner'\s*\)\.innerHTML\s*=[\s\S]{0,120}?Last verified\s*'\s*\+\s*escHtml\(\s*oldest\s*\)/.test(html);
  const oldestFromStamps = /map\(\s*function\s*\(\s*e\s*\)\s*\{\s*return\s+e\.verified_on\s*;?\s*\}\s*\)[\s\S]{0,300}oldest\s*=/.test(html);
  if (!banner || !oldestFromStamps) {
    errs.push('deadline-wall.html no longer prints the oldest verified_on in the "Last verified" banner');
  }
  return errs;
}

const bad = []; // missing or unparsable date: fails the gate
const old = []; // older than STALE_THRESHOLD_DAYS: printed as a notice only
for (const entry of entries) {
  const verifiedOn = entry.verified_on;
  if (!verifiedOn) {
    bad.push(`${entry.id} — no verified_on field`);
    continue;
  }
  const verifiedDate = /^\d{4}-\d{2}-\d{2}$/.test(String(verifiedOn)) ? new Date(`${verifiedOn}T00:00:00Z`) : new Date(NaN);
  if (Number.isNaN(verifiedDate.getTime())) {
    bad.push(`${entry.id} — unparseable verified_on date (verified_on="${verifiedOn}")`);
    continue;
  }
  const ageDays = Math.floor((now.getTime() - verifiedDate.getTime()) / MS_PER_DAY);
  if (ageDays > STALE_THRESHOLD_DAYS) old.push({ id: entry.id, verified_on: verifiedOn, age: ageDays });
}
const dateErrors = pageDateErrors();

// Notice only, never fatal: printed in both modes, changes no exit code.
if (old.length) {
  console.log(`notice — ${old.length} of ${entries.length} entr${entries.length === 1 ? 'y' : 'ies'} last checked more than ${STALE_THRESHOLD_DAYS} days ago. Age alone does not fail this gate; the date shown to the reader is the signal:`);
  for (const e of old) console.log(`  • ${e.id} — last checked ${e.verified_on}, ${e.age} days ago`);
}

if (SUMMARY) {
  console.log(`deadline freshness — ${entries.length} entr${entries.length === 1 ? 'y' : 'ies'}, ${bad.length} without a valid date, ${old.length} older than ${STALE_THRESHOLD_DAYS}d (notice only), ${dateErrors.length} visible-date problem(s), ${page.error ? 'page parity UNCHECKED' : parityDiffs.length + ' page-parity difference(s)'}`);
  process.exit(0);
}

if (page.error || parityDiffs.length) {
  console.error(`✗ deadline-wall page-parity check FAILED — deadline-wall.html's REG_DEADLINES copy does not match data/reg-deadlines.json:`);
  if (page.error) console.error(`  • ${page.error}`);
  for (const d of parityDiffs) console.error(`  • ${d}`);
  console.error('\nFix: apply the same change to BOTH copies — data/reg-deadlines.json and the REG_DEADLINES block in deadline-wall.html.');
}

if (bad.length || dateErrors.length) {
  console.error(`✗ deadline-freshness gate FAILED — the last-checked date is missing, invalid or not shown:`);
  for (const b of bad) console.error(`  • ${b}`);
  for (const d of dateErrors) console.error(`  • ${d}`);
  console.error('\nFix: give every entry in data/reg-deadlines.json a valid verified_on (YYYY-MM-DD), and keep the page printing it on each card and in the banner.');
}

// All failures are reported before any exits, so one run tells you everything that is wrong.
if (bad.length || dateErrors.length || page.error || parityDiffs.length) process.exit(1);

console.log(`✓ deadline-freshness gate clean — ${entries.length} entr${entries.length === 1 ? 'y' : 'ies'}, each with a valid date that the page prints on its card and in the banner; deadline-wall.html's copy matches the JSON entry for entry.`);
