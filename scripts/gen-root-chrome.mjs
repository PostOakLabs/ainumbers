#!/usr/bin/env node
/**
 * scripts/gen-root-chrome.mjs
 * Inject the canonical 4-column footer + its CSS into root-level pages
 * (index.html, start.html) between sentinels, from the chrome SSOT
 * (chaingraph/_page-chrome.mjs). Keeps root pages and node pages on ONE
 * footer template — no forked second footer.
 *
 * Sentinels (must already exist in each page):
 *   CSS  : "ROOT-FOOTER-CSS:START" … "ROOT-FOOTER-CSS:END"  (inside a <style> block)
 *   HTML : "ROOT-FOOTER:START"      … "ROOT-FOOTER:END"      (where <footer> lives)
 *
 * Usage:
 *   node scripts/gen-root-chrome.mjs           # write (default)
 *   node scripts/gen-root-chrome.mjs --check    # verify freshness, exit 1 on drift
 *   node scripts/gen-root-chrome.mjs --paths    # print the page list this writer owns
 *
 * FOOTER-LINKS-REFRESH-1 (2026-11-13): this is a main-side writer. It is declared
 * in scripts/derived-artifacts.mjs as the region entry "root-page-footers", so a
 * footer change is a one-file edit of chaingraph/_page-chrome.mjs and main's
 * regen carries it to every page below after merge. That matters because three
 * of these pages (index.html, sitemap.html, tools.html) are whole-file main-only
 * paths a PR may not touch (MAIN-ONLY-PATHS-GATE-1); before this entry nothing
 * main-side rewrote their footer, so any template edit left the deploy gate red.
 * The page list is exported (ROOT_CHROME_PAGES) and the write pass runs only when
 * this file is executed, so derived-artifacts.mjs can import it with no side effect.
 */
import { readFileSync, writeFileSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { ROOT_FOOTER, ROOT_FOOTER_CSS } from '../chaingraph/_page-chrome.mjs';
import { assertMarkerRegion } from './_marker-region-lib.mjs';

const __dir = dirname(fileURLToPath(import.meta.url));
const REPO  = resolve(__dir, '..');
const CHECK = process.argv.includes('--check');

export const ROOT_CHROME_PAGES = [
  'index.html', 'start.html',
  'contact.html', 'convert.html', 'credits.html', 'methods.html',
  'groth16.html', 'mechanical.html',
  'groth16-explainer.html', 'mechanical-explainer.html',
  'security.html', 'suggest.html', 'fv-explainer.html',
  'helm.html', 'sitemap.html', 'tools.html',
  // HUB-CHROME-GATE-1 (2026-08-22): 2 of the 14 hand-synced root pages named by
  // the 2026-08-21 0xAlpha audit (Finding C) — the only 2 of the 14 whose footer
  // actually carries the canonical root/node-page 4-column shape
  // (footer-inner/footer-brand/footer-brand-mark/footer-cols/footer-col), verified
  // by re-derivation against a fresh tree before sentinel insertion. The other 12
  // use a genuinely DIFFERENT footer (the hub-page `-ai` family, a simpler
  // footer-links-only shape, a legacy one-line footer, or no footer at all) — a
  // real design divergence, not staleness, and out of this row's scope to rewrite;
  // see board/done/HUB-CHROME-GATE-1.md for the full 12-file breakdown.
  'about.html', 'mcp.html', 'helm-openclaw.html',
  // FRONT-TO-BACK-PAGE-1 (2026-11-13): the front-to-back prompts page, born on
  // the canonical footer.
  'front-to-back.html',
  // The MandateDesk tool finder, born on the canonical footer.
  'mandatedesk.html',
];

// Regions: [openMarker, closeMarker, payload]. Markers matched loosely so the
// human-readable "do not hand-edit" note on the START line is preserved.
function regions() {
  return [
    ['ROOT-FOOTER-CSS:START', 'ROOT-FOOTER-CSS:END', '\n' + ROOT_FOOTER_CSS + '\n'],
    ['ROOT-FOOTER:START',     'ROOT-FOOTER:END',     '\n' + ROOT_FOOTER + '\n'],
  ];
}

// Replace the text between the line carrying openTag and the line carrying
// closeTag (exclusive of the marker lines) with payload.
function inject(html, page, openTag, closeTag, payload) {
  // MARKER-COUNT GUARD: a duplicated sentinel once shipped as a silent
  // second copy (see scripts/_marker-region-lib.mjs header — the sitemap
  // TOTAL outage). Exactly one START and one END, START first, or we refuse.
  assertMarkerRegion(html, openTag, closeTag, `gen-root-chrome (${page} ${openTag})`);
  const oIdx = html.indexOf(openTag);
  const cIdx = html.indexOf(closeTag);
  if (oIdx === -1 || cIdx === -1) {
    throw new Error(`missing sentinel ${openTag}/${closeTag}`);
  }
  // end of the START marker's line
  const oLineEnd = html.indexOf('\n', oIdx);
  // start of the END marker's line (walk back to previous newline)
  const cLineStart = html.lastIndexOf('\n', cIdx);
  if (oLineEnd === -1 || cLineStart === -1 || cLineStart < oLineEnd) {
    throw new Error(`malformed sentinel region ${openTag}`);
  }
  return html.slice(0, oLineEnd) + payload + html.slice(cLineStart);
}

const PAGES = ROOT_CHROME_PAGES;

function main() {
if (process.argv.includes('--paths')) {
  for (const p of PAGES) console.log(p);
  return;
}
let drift = false;
for (const page of PAGES) {
  const path = resolve(REPO, page);
  const original = readFileSync(path, 'utf-8');
  let html = original;
  for (const [o, c, payload] of regions()) {
    html = inject(html, page, o, c, payload);
  }
  if (html === original) {
    console.log(`  ok   ${page}`);
    continue;
  }
  if (CHECK) {
    console.error(`  DRIFT ${page} — run: node scripts/gen-root-chrome.mjs`);
    drift = true;
  } else {
    writeFileSync(path, html, 'utf-8');
    console.log(`  wrote ${page}`);
  }
}

if (CHECK && drift) {
  console.error('✗ gen-root-chrome: root footer out of sync with chrome SSOT');
  process.exit(1);
}
console.log(`✓ gen-root-chrome: ${PAGES.length} page(s) ${CHECK ? 'fresh' : 'generated'}`);
}

// Run only when executed directly; importing for ROOT_CHROME_PAGES has no side effect.
if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) main();
