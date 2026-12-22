#!/usr/bin/env node
// check-bank-fact-freshness.mjs — dated-fact freshness gate (REVERIFY-BANK-1).
//
// WHY: art-428 (SEC Item 1.05 rescission-petition status) and art-427 (Fed
// Discount Window margin-table version) each carry a regulatory fact with no
// refresh owner. Per SO #0 (SURVIVES-THE-MAINTAINER), no recurring human duty
// may ship — so instead of a "REVERIFY-BY" comment addressed to a future
// person, each fact lives in data/bank-fact-freshness.json with its own
// verified_on stamp, and this gate derives staleness from that stamp alone
// (same pattern as SI-DEADLINE-FRESH-1's check-deadline-freshness.mjs over
// data/reg-deadlines.json). Deliberately NOT stored on the chaingraph node
// shard itself — that would make an ordinary doc/date-stamp refresh trip the
// CGSHARD-1 shard-freshness gate and force every re-check through a K-lane
// ASSEMBLE-LAND, which is disproportionate for metadata that never touches a
// kernel's policy_parameters/output_payload. Zero-dependency, node: builtins.
//
// WHAT IT CHECKS NOW (FRESHNESS-VISIBLE-DATE-1): each entry's page must visibly show the
// entry's own verified_on as "Verified <date>". A missing or unparsable date, a missing page, or a
// date that is not in the page's visible text exits 1. Age alone no longer fails: a date older than
// 120 days prints a notice and leaves the exit code alone.
//
// Usage:
//   node scripts/check-bank-fact-freshness.mjs             strict (CI): exit 1 on any fact without a visible date
//   node scripts/check-bank-fact-freshness.mjs --summary    counts only, exit 0

import { readFileSync, existsSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { assertDenominatorOrExit } from './denominator-sentinel.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = resolve(HERE, '..');
const DATA_PATH = resolve(REPO, 'data/bank-fact-freshness.json');

const SUMMARY = process.argv.includes('--summary');

// Same 120-day (quarter + slack) threshold as SI-DEADLINE-FRESH-1, independently
// named here per SO #7 — extending the INPUT SET, never editing the sibling
// gate's constant.
const STALE_THRESHOLD_DAYS = 120;

const MS_PER_DAY = 24 * 60 * 60 * 1000;

const data = JSON.parse(readFileSync(DATA_PATH, 'utf8'));

// ── DENOMINATOR SENTINEL (DENOMINATOR-SENTINEL-1 / F-05) ─────────────────────────────────────────
// Same hole as the sibling deadline gate, same fix, stated once in each because the two gates share a
// shape and no code: `data.entries ?? []` turned an emptied or renamed `entries` key inside a present
// file into "✓ bank-fact-freshness gate clean — 0 fact(s), all verified within 120 days." A deleted
// FILE throws at readFileSync above and fails closed; deleted CONTENT did not.
//
// Asserted before --summary as well as before the strict path — a ledger with nothing in it is not a
// count worth reporting in either mode.
const entries = Array.isArray(data.entries) ? data.entries : [];
assertDenominatorOrExit(entries.length, 1, {
  label: 'check-bank-fact-freshness',
  unit: 'dated regulatory fact(s)',
  scope: `data/bank-fact-freshness.json → .entries[]${Array.isArray(data.entries) ? '' : ' (absent or not an array — present keys: ' + Object.keys(data).join(', ') + ')'}`,
  remedy: 'the entries[] array was emptied, renamed or replaced — restore it: git checkout origin/main -- data/bank-fact-freshness.json',
});

const now = new Date();
const bad = []; // missing / unparsable date, or date not visible on the page: these fail the gate
const old = []; // older than STALE_THRESHOLD_DAYS: printed as a notice only, never changes the exit code

// ── VISIBLE-DATE CHECK (FRESHNESS-VISIBLE-DATE-1) ────────────────────────────────────────────────
// The page for each entry must show the entry's own date to the reader, as "Verified <date>".
// Method and limit: this reads the page SOURCE. It drops script, style, template and comment
// content, strips tags, and looks for the stamp in the text that is left. It does not run a browser,
// so CSS that hides an element is not detected.
function findPage(node) {
  for (const dir of ['chaingraph', 'tools']) {
    const p = resolve(REPO, dir, `${node}.html`);
    if (existsSync(p)) return p;
  }
  return null;
}

function visibleText(html) {
  return html
    .replace(/<!--[\s\S]*?-->/g, ' ')
    .replace(/<(script|style|template)\b[\s\S]*?<\/\1\s*>/gi, ' ')
    .replace(/<[^>]*>/g, ' ')
    .replace(/&nbsp;/gi, ' ')
    .replace(/\s+/g, ' ');
}

const visibleCache = new Map();
function pageVisibleText(path) {
  if (!visibleCache.has(path)) visibleCache.set(path, visibleText(readFileSync(path, 'utf8')));
  return visibleCache.get(path);
}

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
  const pagePath = findPage(entry.node);
  if (!pagePath) {
    bad.push(`${entry.id} — no page found for node "${entry.node}" under chaingraph/ or tools/`);
    continue;
  }
  if (!new RegExp(`Verified\\s+${verifiedOn}`, 'i').test(pageVisibleText(pagePath))) {
    bad.push(`${entry.id} — "Verified ${verifiedOn}" is not visible in the text of ${entry.node}.html`);
  }
  const ageDays = Math.floor((now.getTime() - verifiedDate.getTime()) / MS_PER_DAY);
  if (ageDays > STALE_THRESHOLD_DAYS) old.push({ id: entry.id, verified_on: verifiedOn, age: ageDays });
}

// Notice only, never fatal: printed in both modes, changes no exit code.
if (old.length) {
  console.log(`notice — ${old.length} of ${entries.length} fact(s) last checked more than ${STALE_THRESHOLD_DAYS} days ago. Age alone does not fail this gate; the date shown to the reader is the signal:`);
  for (const e of old) console.log(`  • ${e.id} — last checked ${e.verified_on}, ${e.age} days ago`);
}

if (SUMMARY) {
  console.log(`bank-fact freshness — ${entries.length} fact(s), ${bad.length} without a visible date, ${old.length} older than ${STALE_THRESHOLD_DAYS}d (notice only)`);
  process.exit(0);
}

if (bad.length) {
  console.error(`✗ bank-fact-freshness gate FAILED — ${bad.length} of ${entries.length} fact(s) in data/bank-fact-freshness.json lack a valid, visible last-checked date:`);
  for (const b of bad) console.error(`  • ${b}`);
  console.error('\nFix: show "Verified YYYY-MM-DD" (the entry\'s verified_on) in the page text, and keep verified_on a valid date.');
  process.exit(1);
}

console.log(`✓ bank-fact-freshness gate clean — ${entries.length} fact(s), each page shows its last-checked date.`);
