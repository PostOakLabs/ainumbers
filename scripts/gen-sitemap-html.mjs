#!/usr/bin/env node
/**
 * scripts/gen-sitemap-html.mjs
 *
 * Regenerates sitemap.html's category/link content from the same sources every
 * other section of the site already trusts: tools.html (tool-card grid, the
 * live tool taxonomy), chaingraph.json (live OCG nodes), and filesystem scans
 * of guides/ + chaingraph/ for content that isn't tracked in either SSOT.
 *
 * Fixes the drift documented in SITEMAP-1-BUILD-SPEC.md §M1: sitemap.html was
 * hand-maintained and hadn't been regenerated since 2026-07-09 — missing all
 * 85 guides, 272/313 chaingraph nodes, all 28 chaingraph topic guides, and 11
 * chaingraph infra pages, while carrying a stale 21-category taxonomy that no
 * longer matches tools.html's 32.
 *
 * Usage:
 *   node scripts/gen-sitemap-html.mjs          # regenerate
 *   node scripts/gen-sitemap-html.mjs --check  # freshness + coverage gate
 *                                              # (exit 1 if stale, or if any
 *                                              # sitemap.xml URL is missing
 *                                              # from sitemap.html — see
 *                                              # SITEMAP-HTML-COVERAGE-1 below)
 */
import { readFileSync, writeFileSync, readdirSync } from 'node:fs';
import { gitSync } from './_git-env-lib.mjs';
import { assertMarkerRegion } from './_marker-region-lib.mjs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { deriveCounts, deriveHubCounts, hubCountPhrase, stripHubCountNumeral } from './counts.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = resolve(HERE, '..');
const TARGET = resolve(REPO, 'sitemap.html');
const CHECK = process.argv.includes('--check');

function escHtml(s) {
  return String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
}

// Titles/descriptions/attrs pulled from committed HTML source are already
// entity-escaped (e.g. "&amp;", "&lt;") — decode before storing so escHtml()
// above only ever escapes each character once. Skipping this double-escapes
// ("&amp;amp;", "&amp;lt;") on render.
function decodeEntities(s) {
  return String(s)
    .replace(/&amp;/g, '&')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, "'");
}

function extractTitle(html, fallback) {
  const m = html.match(/<title[^>]*>([^<]+)<\/title>/i);
  if (!m) return fallback;
  return decodeEntities(m[1].split('|')[0].trim());
}

function extractDesc(html) {
  const m = html.match(/<meta\s+name="description"\s+content="([^"]*)"/i);
  return m ? decodeEntities(m[1].trim()) : '';
}

// Source copy (tools.html card-desc, chaingraph.json node descriptions, page
// <title>/<meta description>) was authored for other contexts and can carry
// CONTRACT §1.4 copy-hallmarks (em-dash) that the sitemap gate disallows in
// newly-rendered visible text — scrub before display, same pattern as
// gen-chain-index.mjs's sanitizeCopy (source files are left untouched).
function sanitizeCopy(s) {
  return String(s)
    .replace(/—/g, ', ')
    .replace(/\s+--\s+/g, ', ')
    .replace(/\s{2,}/g, ' ')
    .trim();
}

// Chain composer descriptions carry build vocabulary (wave badge codes W-A..W-G,
// the D0 diagnostic tier) and ", not X" asides that are not reader copy. Remove
// them from the text itself (CONTRACT §1.4): a leading badge code is dropped, a
// mid-sentence "D0" is dropped, and a ", not X" aside is cut at its clause end.
function readerCopy(s) {
  return String(s)
    .replace(/^\s*W-[A-G]\b(?:\s+(?:chain|flagship|convergence terminal))?\s*[.:]?\s*/, '')
    .replace(/\bD0 entry chain\b/g, 'Entry chain')
    .replace(/\bD0\s+/g, '')
    .replace(/,\s+not\s[^.;]*/g, '')
    .replace(/\s{2,}/g, ' ')
    .trim();
}

function truncate(s, n) {
  const clean = String(s).trim();
  return clean.length > n ? clean.slice(0, n).trim() + '…' : clean;
}

function slug(filename) {
  return filename.replace(/\.html$/, '');
}

// ---------------------------------------------------------------------------
// 1. Tool categories — sourced from tools.html, the live tool-card grid.
// ---------------------------------------------------------------------------
const toolsHtml = readFileSync(resolve(REPO, 'tools.html'), 'utf8');

const headingNames = new Map();
{
  const re = /<div class="cat-heading"[^>]*id="([^"]+)"[^>]*>[\s\S]*?<h2 class="cat-name">([\s\S]*?)<\/h2>/g;
  let m;
  while ((m = re.exec(toolsHtml))) {
    headingNames.set(m[1], decodeEntities(m[2].trim()));
  }
  const rbeTitleM = toolsHtml.match(/<h2 class="ai-title">([\s\S]*?)<\/h2>/);
  headingNames.set('rbe', rbeTitleM ? decodeEntities(rbeTitleM[1].trim()) : 'RBE Suite: Rule-Based Engine');
}

const catOrder = [];
const catTools = new Map();
{
  // SITEMAP-HTML-COVERAGE-1 card-scan hardening (measured 2026-11-27): the old
  // body `([\s\S]*?)<\/a>` crossed card boundaries whenever a card's closing
  // </a> is missing — tools.html cards 323 and 440 are unclosed, and their lazy
  // bodies swallowed the NEXT card's anchor, silently dropping tools/452 and
  // tools/453 from sitemap.html while a plain --check stayed green. The body is
  // now open-tag anchored (ends at the next <a or </a>, whichever comes first),
  // which reconstructs the browser's auto-close behavior and lists every card.
  // The class match also accepts variants ("tool-card ref-card"), which had
  // excluded tools/paycode-decoder.html. Per-card desc extraction only reads
  // the card-desc div, so a truncated body loses nothing it used.
  const re = /<a\s+href="(tools\/[^"]+\.html)"\s+class="tool-card(?:\s[^"]*)?"([^>]*)>([\s\S]*?)(?=<a[\s>]|<\/a>)/g;
  let m;
  const seenCardHrefs = new Set();
  while ((m = re.exec(toolsHtml))) {
    const [, href, attrs, body] = m;
    const catM = attrs.match(/data-cat="([^"]+)"/);
    const nameM = attrs.match(/data-name="([^"]+)"/);
    if (!catM || !nameM) continue;
    const cat = catM[1];
    const name = decodeEntities(nameM[1]);
    const descM = body.match(/<div class="card-desc">([\s\S]*?)<\/div>/);
    const desc = descM ? decodeEntities(descM[1].trim()) : '';
    // Variant classes (tool-card ref-card) can share an href with a standard
    // card elsewhere on the page; list each tool page once.
    if (seenCardHrefs.has(href)) continue;
    seenCardHrefs.add(href);
    if (!catTools.has(cat)) { catTools.set(cat, []); catOrder.push(cat); }
    catTools.get(cat).push({ href, name, desc });
  }
}

// ---------------------------------------------------------------------------
// 2. Guides (integration hubs) — guides/*.html.
// ---------------------------------------------------------------------------
function scanHtmlDir(dirPath, relPrefix, filterFn) {
  let entries;
  try { entries = readdirSync(dirPath); } catch { return []; }
  return entries
    .filter(f => f.endsWith('.html') && !f.startsWith('_') && (!filterFn || filterFn(f)))
    .sort()
    .map(f => {
      const html = readFileSync(resolve(dirPath, f), 'utf8');
      const name = slug(f);
      return {
        href: relPrefix + '/' + f,
        name: extractTitle(html, name),
        desc: extractDesc(html),
        file: f,
      };
    });
}

// applyHubCountPhrase — strips any typed "<N> tools" numeral out of a hub page's desc and
// appends the computed hubCountPhrase (HUB-COUNT-DERIVE-AT-REGEN-1 step 2). hubCounts is
// keyed by slug across BOTH families (guides/*-hub.html, chaingraph/guide-*.html); an item
// whose slug carries no hubCounts entry (not a hub page) is returned unchanged.
function applyHubCountPhrase(items, hubCounts) {
  return items.map((item) => {
    const rec = hubCounts[slug(item.file)];
    if (!rec) return item;
    const phrase = hubCountPhrase(rec);
    const stripped = stripHubCountNumeral(item.desc);
    if (!phrase) return { ...item, desc: stripped };
    // Truncate the stripped desc to leave room for the appended phrase BEFORE
    // renderToolRow's own truncate(desc, 160) runs, so the phrase itself is
    // never cut mid-word (measured: "(14 to…" on payment-scheme-network-hub
    // before this budget was reserved).
    const suffix = ` (${phrase})`;
    const budget = Math.max(0, 160 - suffix.length);
    return { ...item, desc: `${truncate(stripped, budget)}${suffix}` };
  });
}

const hubCounts = deriveHubCounts();
const guides = applyHubCountPhrase(scanHtmlDir(resolve(REPO, 'guides'), 'guides'), hubCounts);

// ---------------------------------------------------------------------------
// 3. ChainGraph nodes — chaingraph.json, live nodes only (avoids orphaned art-*
//    pages leaking in — see §M2).
// ---------------------------------------------------------------------------
const cg = JSON.parse(readFileSync(resolve(REPO, 'chaingraph', 'chaingraph.json'), 'utf8'));
function nodeRelHref(n) {
  return (n.url || '').replace('https://ainumbers.co/', '');
}
const ocgNodes = (cg.nodes || [])
  .filter(n => n.status === 'live')
  .slice()
  .sort((a, b) => (a.tool_id || '').localeCompare(b.tool_id || ''))
  .map(n => ({
    href: nodeRelHref(n),
    name: n.display_name || n.tool_id,
    desc: n.description || '',
  }));
// Only chaingraph/-hosted node pages are excluded from the "infra" scan below
// (tools/-hosted nodes, e.g. art-migrated pages under tools/, are covered by
// the tools.html category scan instead and would double-count here).
const nodeFilenames = new Set(
  (cg.nodes || [])
    .map(n => nodeRelHref(n))
    .filter(rel => rel.startsWith('chaingraph/'))
    .map(rel => rel.replace('chaingraph/', ''))
);

// ---------------------------------------------------------------------------
// 4. ChainGraph topic guides — chaingraph/guide-*.html.
// ---------------------------------------------------------------------------
const chaingraphGuides = applyHubCountPhrase(
  scanHtmlDir(resolve(REPO, 'chaingraph'), 'chaingraph', f => f.startsWith('guide-')),
  hubCounts
);

// ---------------------------------------------------------------------------
// 5. ChainGraph infrastructure — every other chaingraph/*.html not covered
//    above (not a live node, not a guide-* page, not a chains/ composer).
// ---------------------------------------------------------------------------
const chaingraphInfra = scanHtmlDir(
  resolve(REPO, 'chaingraph'),
  'chaingraph',
  f => !f.startsWith('guide-') && !nodeFilenames.has(f)
);

// ---------------------------------------------------------------------------
// 5b. Chain composer pages — chaingraph/chains/*.html (SITEMAP-HTML-COVERAGE-1).
//     Scan-driven, never a hand list: every non-shim composer page under
//     chains/ is listed, whatever lands there next. Composer titles are of the
//     form "Name · OpenChainGraph Suite · AINumbers.co" (with the middot
//     authored as &middot;); trim everything from the first middot so the row
//     shows the workflow name alone, and never re-escapes the raw entity.
// ---------------------------------------------------------------------------
function trimMidDotSuffix(items) {
  return items.map((item) => ({
    ...item,
    name: String(item.name).split(/\s+(?:·|&middot;)\s*/)[0].trim() || item.name,
  }));
}
const chainPages = trimMidDotSuffix(
  scanHtmlDir(resolve(REPO, 'chaingraph/chains'), 'chaingraph/chains')
    .filter(p => !isRedirectShim(p.href))
).map(p => ({ ...p, desc: readerCopy(p.desc) }));

// ---------------------------------------------------------------------------
// 5c. Trust pages — trust/*.html (SITEMAP-HTML-COVERAGE-1): threat models,
//     data handling, key ceremony, ledger, MCP endpoint, network behavior.
// ---------------------------------------------------------------------------
const trustPages = scanHtmlDir(resolve(REPO, 'trust'), 'trust')
  .filter(p => !isRedirectShim(p.href));

// ---------------------------------------------------------------------------
// 5d. Attestation packs — attestations/**/index.html (SITEMAP-HTML-COVERAGE-1):
//     versioned in-toto attestation pages, one row per published version.
// ---------------------------------------------------------------------------
function scanAttestationIndexFiles(dirPath, relPrefix) {
  let entries;
  try { entries = readdirSync(dirPath, { withFileTypes: true }); } catch { return []; }
  const out = [];
  for (const e of entries.sort((a, b) => a.name.localeCompare(b.name))) {
    const rel = relPrefix ? relPrefix + '/' + e.name : e.name;
    if (e.isDirectory()) out.push(...scanAttestationIndexFiles(resolve(dirPath, e.name), rel));
    else if (e.name === 'index.html') {
      const html = readFileSync(resolve(dirPath, e.name), 'utf8');
      out.push({
        href: rel,
        name: extractTitle(html, rel),
        desc: extractDesc(html),
        file: e.name,
      });
    }
  }
  return out;
}
const attestationPages = scanAttestationIndexFiles(resolve(REPO, 'attestations'), 'attestations')
  .filter(p => !isRedirectShim(p.href));

// ---------------------------------------------------------------------------
// 5d2. Disclosures and Research (SITEMAP-HTML-COVERAGE-2). Both dir sets come
//      from scripts/published-dirs.json, the same manifest regen-sitemap.mjs
//      reads (flatDirs / recursiveDirs / recursiveExcludeSubdirs), so the human
//      page and the XML writer cannot drift apart. Redirect shims are skipped.
// ---------------------------------------------------------------------------
function walkPublishedHtml(dirRel, excludeSet) {
  let entries;
  try { entries = readdirSync(resolve(REPO, dirRel), { withFileTypes: true }); } catch { return []; }
  const out = [];
  for (const e of entries.sort((a, b) => a.name.localeCompare(b.name))) {
    const rel = dirRel + '/' + e.name;
    if (e.isDirectory()) {
      if (!excludeSet.has(rel)) out.push(...walkPublishedHtml(rel, excludeSet));
    } else if (e.name.endsWith('.html') && !isRedirectShim(rel)) {
      const html = readFileSync(resolve(REPO, rel), 'utf8');
      out.push({ href: rel, name: extractTitle(html, rel), desc: extractDesc(html), file: e.name });
    }
  }
  return out;
}
const publishedDirsEarly = JSON.parse(readFileSync(resolve(REPO, 'scripts', 'published-dirs.json'), 'utf8'));
const publishedExcludeSubdirs = new Set(publishedDirsEarly.recursiveExcludeSubdirs || []);
const disclosurePages = publishedDirsEarly.flatDirs.includes('disclosures')
  ? scanHtmlDir(resolve(REPO, 'disclosures'), 'disclosures').filter(p => !isRedirectShim(p.href))
  : [];
const researchPages = publishedDirsEarly.recursiveDirs.includes('research')
  ? walkPublishedHtml('research', publishedExcludeSubdirs)
  : [];
// Feeds and records: the two non-HTML root artifacts the XML sitemap lists.
const feedRows = publishedDirsEarly.rootPages
  .filter(r => r.path === 'rss.xml' || r.path === 'CHANGELOG.md')
  .map(r => r.path === 'rss.xml'
    ? { href: 'rss.xml', name: 'RSS Feed', desc: 'Subscribe to new tools, chains and site updates in any feed reader.' }
    : { href: 'CHANGELOG.md', name: 'Public Changelog', desc: 'The running record of what changed on the site and when.' });

// ---------------------------------------------------------------------------
// 5e. chaingraph/explainers/ — concept explainers the xml publishes and the
//     infra section's own desc already promises ("explainer"); they live in a
//     subdirectory the top-level-only scan above never walked
//     (SITEMAP-HTML-COVERAGE-1). Appended to the infra rows, same section.
// ---------------------------------------------------------------------------
chaingraphInfra.push(...trimMidDotSuffix(
  scanHtmlDir(resolve(REPO, 'chaingraph/explainers'), 'chaingraph/explainers')
    .filter(p => !isRedirectShim(p.href))
));

// ---------------------------------------------------------------------------
// 6. Root pages — fixed curated list (too much non-page noise in a root
//    directory scan; audit-check this list stays current as new root pages
//    are added). Extends the prior hand-typed list with the 2 pages the
//    2026-07-14 audit found missing (start.html, credits.html).
// ---------------------------------------------------------------------------
const rootPages = [
  { icon: '🏠', name: 'Home / Tool Suite', href: 'index.html' },
  { icon: '🧭', name: 'Start (guided entry point)', href: 'start.html' },
  { icon: 'ℹ️', name: 'About', href: 'about.html' },
  { icon: '🏅', name: 'Credits', href: 'credits.html' },
  { icon: '📋', name: 'Methods (how outputs are checked)', href: 'methods.html' },
  { icon: '🗳️', name: 'TwinProof (shareholder meeting pack checker)', href: 'twinproof.html' },
  { icon: '🧾', name: 'Groth16 Receipts (compute proofs)', href: 'groth16.html' },
  { icon: '🧮', name: 'Dafny Proofs (machine-checked models)', href: 'dafny.html' },
  { icon: '⚙️', name: 'Mechanical Verification (evidence and re-runs)', href: 'mechanical.html' },
  { icon: '📐', name: 'Groth16 Explainer (how a receipt is made)', href: 'groth16-explainer.html' },
  { icon: '🔁', name: 'RISC Zero 3.1.0 Upgrade (receipts and the re-seal)', href: 'risc0-310-explainer.html' },
  { icon: '📊', name: 'Mechanical Explainer (the claim ladder, drawn)', href: 'mechanical-explainer.html' },
  { icon: '🔎', name: 'Verification Desk (verify any artifact)', href: 'verification-desk.html' },
  { icon: '🧮', name: 'FV Process Explainer', href: 'fv-explainer.html' },
  { icon: '🛠', name: 'Errata (public corrections)', href: 'errata.html' },
  { icon: '⚠️', name: 'Known Differences (where a tool differs from its rule)', href: 'known-differences.html' },
  { icon: '🔐', name: 'Security', href: 'security.html' },
  { icon: '🛡️', name: 'Privacy', href: 'privacy.html' },
  { icon: '🧠', name: 'Prompt Library', href: 'prompts.html' },
  { icon: '🔁', name: 'Front-to-Back Prompts', href: 'front-to-back.html' },
  { icon: '🧰', name: 'All Tools (directory)', href: 'tools.html' },
  { icon: '🗂', name: 'Workpaper Index (hash-anchored bundles)', href: 'workpaper-index.html' },
  { icon: '🧾', name: 'Evidence Register (hash-anchored claims)', href: 'evidence/index.html' },
  { icon: '🔍', name: 'OIM Viewer', href: 'oim-viewer.html' },
  { icon: '🗓', name: 'Deadline Wall', href: 'deadline-wall.html' },
  { icon: '🔀', name: 'Bundle Diff', href: 'bundle-diff.html' },
  { icon: '⚙️', name: 'Policy Composer (orchestrated)', href: 'chaingraph/chains/agentic-policy.html' },
  { icon: '⚙️', name: 'AML Programme Composer (orchestrated)', href: 'chaingraph/chains/aml-consolidation.html' },
  { icon: '🎯', name: 'Agentic Readiness Diagnostic (A–F)', href: 'chaingraph/art-27-agentic-readiness-diagnostic.html' },
  { icon: '🔌', name: 'MCP Server (docs & connect)', href: 'mcp.html' },
  { icon: '🕸', name: 'WebMCP Overview (browser-native tool pages)', href: 'webmcp.html' },
  { icon: '🔬', name: 'Research (free web AI benchmark and public repos)', href: 'research/index.html' },
  { icon: '📈', name: 'MCP Tool-Use Benchmark (bare, offered, directed)', href: 'mcp-benchmark.html' },
  { icon: '🧪', name: 'Bazantic Walkthrough (ETHOnline 2026 evidence)', href: 'bazantic-walkthrough.html' },
  { icon: '🔁', name: 'Conversion Suite', href: 'convert.html' },
  { icon: '🧩', name: 'Helm (control plane, beta)', href: 'helm.html' },
  { icon: '🚶', name: 'Helm Walkthrough', href: 'helm-walkthrough.html' },
  { icon: '📐', name: 'Helm Technical Design', href: 'helm-technical-design.html' },
  { icon: '🦞', name: 'Helm for OpenClaw and AutoClaw (HelmClaw)', href: 'helm-openclaw.html' },
  { icon: '🎬', name: 'Helm Demo', href: 'helm-demo.html' },
  { icon: '🔌', name: 'Live MCP Apps Server ↗', href: 'https://mcp.ainumbers.co/mcp', ext: true },
  { icon: '🛝', name: 'MCP Playground', href: 'mcp-playground.html' },
  { icon: '📖', name: 'Developer Docs ↗', href: 'https://docs.ainumbers.co', ext: true },
  { icon: '🎯', name: 'MCP Server Deployability Diagnostic (A–F)', href: 'chaingraph/art-28-mcp-server-deployability-diagnostic.html' },
  { icon: '🎯', name: 'DORA Readiness Diagnostic (A–F)', href: 'chaingraph/art-29-dora-readiness-diagnostic.html' },
  { icon: '⚙️', name: 'Card Programme Composer (orchestrated)', href: 'chaingraph/chains/card-programme.html' },
  { icon: '⚙️', name: 'ISO 20022 Cutover Composer (orchestrated)', href: 'chaingraph/chains/iso20022-cutover.html' },
  { icon: '⚙️', name: 'Treasury Corridor Composer (orchestrated)', href: 'chaingraph/chains/treasury-corridor.html' },
  { icon: '🗺', name: 'Sitemap', href: 'sitemap.html', current: true },
  { icon: '🗺', name: 'Infrastructure Map (every page, by job)', href: 'infrastructure.html' },
  { icon: '🧭', name: 'Hubs and Guides Map', href: 'hub-for-hubs.html' },
  { icon: '📇', name: 'EUC Register', href: 'euc-register.html' },
  { icon: '🔑', name: 'Key Ceremony', href: 'key-ceremony.html' },
  { icon: '🔎', name: 'MandateDesk (tool finder, beta)', href: 'mandatedesk.html' },
  { icon: '💡', name: 'Suggest a Tool or Workflow', href: 'suggest.html' },
  { icon: '✉️', name: 'Contact', href: 'contact.html' },
];

// ROOT-PAGE-COVERAGE (sitemap-drift guard): the curated list above is
// hand-maintained, and it drifted silently for two months (20 root pages,
// methods/groth16/mechanical included, were missing from sitemap.html). This
// assert makes that drift loud: every committed root-level *.html page must
// appear in the list. The allowlist covers committed-but-unpublished HTML,
// if any ever lands.
//
// The scan is COMMITTED-view first (git ls-files): a working tree often holds
// untracked scratch HTML, and failing preflight on somebody's scratch file
// would teach people to ignore the gate. Falls back to a plain directory scan
// when git is unavailable (same net effect minus the untracked-file exclusion).
const ROOT_PAGE_SCAN_ALLOWLIST = new Set([
  'CANONICAL_TOOL_EXAMPLE.html',
]);
function committedRootHtmlPages() {
  try {
    // gitSync (GIT-ENV-LEAK-SWEEP-1): scrubbed env, so repo discovery cannot be
    // redirected by inherited GIT_DIR/GIT_WORK_TREE from a hook's environment.
    return gitSync(['ls-files'], { cwd: REPO })
      .split('\n')
      .filter((f) => f !== '' && !f.includes('/') && f.endsWith('.html') && !ROOT_PAGE_SCAN_ALLOWLIST.has(f));
  } catch {
    return null; // git unavailable — fall back to the working-tree scan
  }
}
const committedRootPages = committedRootHtmlPages();
const scannedRootPages = (committedRootPages === null
  ? readdirSync(REPO, { withFileTypes: true })
      .filter(e => e.isFile() && e.name.endsWith('.html') && !ROOT_PAGE_SCAN_ALLOWLIST.has(e.name))
      .map(e => e.name)
  : committedRootPages);
const curatedHrefs = new Set(rootPages.map(p => p.href));
const missingRootPages = scannedRootPages.filter(f => !curatedHrefs.has(f));
if (missingRootPages.length) {
  console.error('gen-sitemap-html: root page(s) missing from the curated rootPages list. Add each one (icon/name/href) so sitemap.html stays complete:');
  for (const f of missingRootPages) console.error('  ' + f);
  process.exit(1);
}
// Two-list consistency: scripts/published-dirs.json rootPages drives sitemap.xml
// and check_tools' root-page JS scan, while the curated list above drives this
// listing. Adversarial pass 2026-09-21: dropping a page from published-dirs was
// caught by NOTHING (verify_repo's sitemap check only tests manifest→sitemap,
// not sitemap→manifest). Every committed root page must therefore be in BOTH
// lists, or the page silently leaves one of the surfaces.
const publishedDirs = JSON.parse(readFileSync(resolve(REPO, 'scripts', 'published-dirs.json'), 'utf8'));
const publishedRootPaths = new Set(publishedDirs.rootPages.map(r => r.path));
const missingFromPublishedDirs = scannedRootPages.filter(f => !publishedRootPaths.has(f));
if (missingFromPublishedDirs.length) {
  console.error('gen-sitemap-html: root page(s) missing from scripts/published-dirs.json rootPages (they would silently drop from sitemap.xml and the root-page JS-syntax scan):');
  for (const f of missingFromPublishedDirs) console.error('  ' + f);
  process.exit(1);
}

// ---------------------------------------------------------------------------
// Render
// ---------------------------------------------------------------------------
function renderToolRow(item, numLabel) {
  const name = sanitizeCopy(item.name);
  const desc = sanitizeCopy(item.desc);
  const dataName = escHtml((numLabel ? numLabel + ' ' : '') + name).toLowerCase();
  return `            <a href="${escHtml(item.href)}" class="tool-row" data-name="${dataName}">` +
    (numLabel ? `<span class="tool-num">${escHtml(numLabel)}</span>` : '<span class="tool-num">–</span>') +
    `<div class="tool-info"><div class="tool-name">${escHtml(name)}</div>` +
    `<div class="tool-desc">${escHtml(truncate(desc, 160))}</div></div>` +
    `<span class="tool-arrow" aria-hidden="true">→</span></a>`;
}

function renderSection({ id, num, name, desc, rows }) {
  return `          <section class="cat-section" id="${id}" aria-labelledby="${id}-heading">
            <div class="cat-header">
              <span class="cat-num">${escHtml(num)}</span>
              <h2 class="cat-name" id="${id}-heading">${escHtml(sanitizeCopy(name))}</h2>
              <span class="cat-count">${rows.length} ${rows.length === 1 ? 'entry' : 'entries'}</span>
            </div>` +
    (desc ? `\n            <p class="cat-desc">${escHtml(sanitizeCopy(desc))}</p>` : '') +
    `\n${rows.map(r => renderToolRow(r)).join('\n')}\n          </section>`;
}

const sections = [];

for (const cat of catOrder) {
  const items = catTools.get(cat);
  const name = headingNames.get(cat) || cat;
  sections.push({ id: cat === 'mcp' ? 'cat-mcp' : cat === 'rbe' ? 'cat-rbe' : cat, num: cat.toUpperCase(), name, desc: '', rows: items });
}
sections.push({ id: 'cat-guides', num: '–', name: 'Integration Guides & Hubs', desc: 'Deep-dive integration hubs for standards, rails, and regulatory frameworks — each links out to the relevant tool suite.', rows: guides });
sections.push({ id: 'cat-ocg-nodes', num: 'OCG', name: 'OpenChainGraph Nodes', desc: 'Every live OpenChainGraph node: single-step, chainable, MCP-callable tools. Composed into multi-step workflows on the OpenChainGraph hub.', rows: ocgNodes });
sections.push({ id: 'cat-ocg-guides', num: 'OCG', name: 'OpenChainGraph Topic Guides', desc: '', rows: chaingraphGuides });
sections.push({ id: 'cat-ocg-infra', num: 'OCG', name: 'OpenChainGraph Infrastructure', desc: 'Spec, verifier, explainer, and utility pages supporting the OpenChainGraph standard.', rows: chaingraphInfra });
sections.push({ id: 'cat-chains', num: 'OCG', name: 'Chain Composers', desc: 'Every live chain composer page: guided, multi-step workflows assembled from the OpenChainGraph node suite, from policy drafting to evidence packs and audit trails.', rows: chainPages });
sections.push({ id: 'cat-trust', num: '–', name: 'Trust & Transparency', desc: 'Threat models and operating policies: anchor relay, data handling, key ceremony, ledger, MCP endpoint, network behavior, and reliance terms.', rows: trustPages });
sections.push({ id: 'cat-attestations', num: '–', name: 'Attestation Packs', desc: 'Versioned in-toto attestation packs for OpenChainGraph execution receipts.', rows: attestationPages });
sections.push({ id: 'cat-disclosures', num: '–', name: 'Disclosures', desc: 'Public disclosures on gated chains, mandate compilation, receipt anchor binding, and terms.', rows: disclosurePages });
sections.push({ id: 'cat-research', num: '–', name: 'Research', desc: 'Published research notes, benchmarks, and datasets.', rows: researchPages });
sections.push({ id: 'cat-feeds', num: '–', name: 'Feeds and Records', desc: 'The RSS feed and the public changelog.', rows: feedRows });

const geoBlock =`          <!-- GEO / LLMEO block -->
          <div class="geo-block" aria-label="About AINumbers.co for search engines and language models">
            <p class="geo-title">About this site</p>
            <p class="geo-text">
              <strong>AINumbers.co</strong> is a free, open-source suite of browser-based fintech tools. All tools run entirely client-side using deterministic, rule-based logic, so no data is ever transmitted to a server. Ideal for <strong>payments engineers, compliance professionals, treasury analysts, and fintech product managers</strong> who need to work with payment standards and financial regulations without standing up infrastructure.
              <br><br>
              <strong>Standards covered:</strong> ISO 20022 (pain, pacs, camt, camt), SWIFT MT (MT103, MT202, MT940, MT950), NACHA ACH, FedNow, RTP, SEPA SCT/SCT Inst, IBAN (ISO 13616), BIC (ISO 9362), LEI (ISO 17442), UETR (RFC 4122), MCC (ISO 18245), Visa/Mastercard interchange, Durbin Amendment, DORA, PCI DSS v4, Basel III/IV, IFRS 9, FATF, Peppol, and more.
              <br><br>
              <strong>License:</strong> CC BY 4.0: fork, adapt, and embed freely with attribution.
            </p>
          </div>

`;

const rootPagesBlock = `          <!-- ── SITE PAGES ── -->
          <section class="cat-section" id="pages" aria-labelledby="pages-heading">
            <div class="cat-header">
              <span class="cat-num">–</span>
              <h2 class="cat-name" id="pages-heading">Site Pages</h2>
            </div>
            <div class="page-grid">
${rootPages.map(p => `              <a href="${escHtml(p.href)}" class="page-row"${p.ext ? ' target="_blank" rel="noopener"' : ''}${p.current ? ' aria-current="page"' : ''}><span class="page-icon">${p.icon}</span><span class="page-name">${escHtml(p.name)}</span></a>`).join('\n')}
            </div>
          </section>`;

const anchorBlock = `          <!-- ── ANCHOR SUITE ── -->
          <section class="cat-section" id="cat-anchor" aria-labelledby="cat-anchor-heading">
            <div class="cat-header">
              <span class="cat-num" style="color:var(--teal)">⚓</span>
              <h2 class="cat-name" id="cat-anchor-heading">Anchor Suite</h2>
              <span class="cat-count">6 pages · anchor.ainumbers.co</span>
            </div>
            <p class="cat-desc">Browser-based document timestamping at anchor.ainumbers.co. Hash any file locally with WebCrypto SHA-256, send the hash to independent RFC 3161 timestamp authorities, and verify the receipt forever. Supports OCG v0.7 §20 anchor_bindings for decision artifacts. No file leaves your browser.</p>
            <div class="page-grid">
              <a href="https://anchor.ainumbers.co/" class="page-row"><span class="page-icon">⚓</span><span class="page-name">Anchor Suite home</span></a>
              <a href="https://anchor.ainumbers.co/anchor.html" class="page-row"><span class="page-icon">🔒</span><span class="page-name">Anchor a document</span></a>
              <a href="https://anchor.ainumbers.co/verify.html" class="page-row"><span class="page-icon">✓</span><span class="page-name">Verify a receipt</span></a>
              <a href="https://anchor.ainumbers.co/artifacts.html" class="page-row"><span class="page-icon">📂</span><span class="page-name">Library</span></a>
              <a href="https://anchor.ainumbers.co/integrate.html" class="page-row"><span class="page-icon">🔗</span><span class="page-name">Integrate</span></a>
              <a href="https://anchor.ainumbers.co/docs/" class="page-row"><span class="page-icon">📄</span><span class="page-name">Docs</span></a>
            </div>
          </section>`;

const noResultsBlock = `          <div class="no-results" id="noResults" aria-live="polite">
            <p>No tools match your search. Try a different keyword: payment standard, rail name, regulation, or tool category.</p>
          </div>`;

const categoriesBody = geoBlock +
  sections.map(s => renderSection(s)).join('\n\n') + '\n\n' +
  rootPagesBlock + '\n\n' +
  anchorBlock + '\n\n' +
  noResultsBlock;

const tocLinks = sections
  .map(s => `          <a class="toc-link" href="#${s.id}" onclick="scrollToId('${s.id}',this)"><span class="toc-dot"></span>${escHtml(s.name)}</a>`)
  .concat([
    `          <a class="toc-link" href="#pages" onclick="scrollToId('pages',this)"><span class="toc-dot"></span>Site Pages</a>`,
    `          <a class="toc-link" href="#cat-anchor" onclick="scrollToId('cat-anchor',this)"><span class="toc-dot"></span>Anchor Suite</a>`,
  ])
  .join('\n');

const totalToolRows = sections.reduce((n, s) => n + s.rows.length, 0);
const counts = await deriveCounts();
const categoryCount = counts.categories; // SSOT: cat-heading spans in tools.html (does not include rbe, matches counts.mjs doctrine)

// ---------------------------------------------------------------------------
// Splice into sitemap.html via sentinel markers.
// ---------------------------------------------------------------------------
let src = readFileSync(TARGET, 'utf8');
let changed = false;

function reEscape(s) {
  return s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

function spliceSentinel(text, startTag, endTag, body) {
  // MARKER-COUNT GUARD (see scripts/_marker-region-lib.mjs): a duplicated
  // sentinel region silently ships a stale second copy beside the fresh one.
  try {
    assertMarkerRegion(text, startTag, endTag, 'gen-sitemap-html (sitemap.html)');
  } catch (e) {
    console.error('gen-sitemap-html: ' + e.message);
    process.exit(2);
  }
  const re = new RegExp(`${reEscape(startTag)}[\\s\\S]*?${reEscape(endTag)}`);
  const replacement = `${startTag}\n${body}\n          ${endTag}`;
  const next = text.replace(re, replacement);
  if (next !== text) changed = true;
  return next;
}

src = spliceSentinel(
  src,
  '<!-- GEN:SITEMAP-TOC:START (generator-owned — do not hand-edit; regenerate via node scripts/gen-sitemap-html.mjs) -->',
  '<!-- GEN:SITEMAP-TOC:END -->',
  tocLinks
);

src = spliceSentinel(
  src,
  '<!-- GEN:SITEMAP-CATEGORIES:START (generator-owned — do not hand-edit; regenerate via node scripts/gen-sitemap-html.mjs) -->',
  '<!-- GEN:SITEMAP-CATEGORIES:END -->',
  categoriesBody
);

{
  const before = src;
  src = src.replace(/id="hero-cat-n">\d+/, `id="hero-cat-n">${categoryCount}`);
  src = src.replace(/across \d+ categories/, `across ${categoryCount} categories`);
  // COPYROT-SWEEP-1 (ROOT-3): global flag — a non-global replace patched only the
  // FIRST searchCount span, fossilizing any duplicate at a stale count. The template
  // now carries ONE span; the /g keeps this fix honest if a duplicate ever reappears.
  src = src.replace(/<span id="searchCount" aria-live="polite">\d+ tools<\/span>/g, `<span id="searchCount" aria-live="polite">${totalToolRows} tools</span>`);
  // TOTAL collapse: a duplicate TOTAL marker block once shipped (an orphaned
  // `const TOTAL = 1419;` beside the live block), and the old single-block regex
  // could not remove the orphan — worse, the doubled `const TOTAL` was a
  // SyntaxError that killed the page's whole inline script (search included)
  // while --check stayed green, because --check only diffs the category region.
  // Collapse EVERY block (and any orphaned block missing its END) to one token,
  // then keep exactly one live block carrying the current count. Zero blocks is
  // equally broken (TOTAL would be undefined at runtime), so it aborts too.
  const totalBlockCount = (src.match(/\/\* GEN:SITEMAP-TOTAL:START \(generator-owned\) \*\/ const TOTAL = \d+;/g) || []).length;
  if (totalBlockCount === 0) {
    console.error('gen-sitemap-html: sitemap.html carries NO GEN:SITEMAP-TOTAL marker block — refusing to write. Restore the block: /* GEN:SITEMAP-TOTAL:START (generator-owned) */ const TOTAL = <count>; /* GEN:SITEMAP-TOTAL:END */');
    process.exit(1);
  }
  src = src.replace(/\/\* GEN:SITEMAP-TOTAL:START \(generator-owned\) \*\/ const TOTAL = \d+;( \/\* GEN:SITEMAP-TOTAL:END \*\/)?/g, '\u0000SITEMAP_TOTAL_TOKEN\u0000');
  src = src.replace('\u0000SITEMAP_TOTAL_TOKEN\u0000', `/* GEN:SITEMAP-TOTAL:START (generator-owned) */ const TOTAL = ${totalToolRows}; /* GEN:SITEMAP-TOTAL:END */`);
  src = src.replace(/(?:\u0000SITEMAP_TOTAL_TOKEN\u0000)+/g, '');
  if (src.includes('SITEMAP_TOTAL_TOKEN')) {
    console.error('gen-sitemap-html: INTERNAL ERROR — TOTAL token survived collapse; aborting without write.');
    process.exit(1);
  }
  if (src !== before) changed = true;
}

// ---------------------------------------------------------------------------
// SITEMAP-HTML-COVERAGE-1 (SO #34c red-before-green): every apex URL listed in
// sitemap.xml must also be reachable by a human from sitemap.html. The xml is
// crawler-complete by construction (regen-sitemap.mjs scans
// scripts/published-dirs.json), but the HUMAN page's sections drifted silently
// (measured 2026-11-27 on origin/main: 452 xml URLs with no sitemap.html link,
// 412 of them chain-composer pages, plus every trust/ page and both
// attestation packs). This assertion turns that drift into a hard --check
// failure. Two exemptions, both explicit:
//   shims      — redirect forwarders (<meta http-equiv=refresh> / robots
//                noindex) are auto-exempt, detecting them exactly the way
//                NAV-ISLAND-1's check-nav-reachability.mjs isShim() does;
//   exclusions — the reviewed, commented list below: xml-published surfaces
//                this page intentionally does not enumerate as sections (yet).
// The check reads the GENERATED src (post-splice), so --check validates what
// would ship, not the stale committed bytes; after merge the main-side
// single-writer regen (SO #35) writes the sections and satisfies it.
// ---------------------------------------------------------------------------
const SITEMAP_COVERAGE_APEX = 'https://ainumbers.co/';
// SITEMAP-HTML-COVERAGE-2: emptied. The RSS feed, changelog, disclosures and
// research pages now have generated sections, so nothing is excused by hand.
// Redirect shims stay auto-exempt via isRedirectShim() below.
const SITEMAP_XML_COVERAGE_EXCLUSIONS = new Map([]);

// Mirror of check-nav-reachability.mjs isShim() (NAV-ISLAND-1): whitespace-
// stripped meta-refresh / robots-noindex detection. An UNREADABLE file is NOT
// exempt — a sitemap.xml URL whose page is missing from the tree is exactly
// the drift this assertion must report, never silently excuse.
function isRedirectShim(relPath) {
  let html;
  try { html = readFileSync(resolve(REPO, relPath), 'utf8'); } catch { return false; }
  const t = html.replace(/\s+/g, '');
  return /http-equiv=["']?refresh/i.test(t) || /name=["']?robots["']?content=["'][^"']*noindex/i.test(t);
}

function checkXmlCoverage(src) {
  const xml = readFileSync(resolve(REPO, 'sitemap.xml'), 'utf8');
  const linked = new Set();
  for (const m of src.matchAll(/href="([^"]+)"/g)) {
    const h = m[1].split('#')[0];
    if (/^(https?:|mailto:|tel:|javascript:|data:)/i.test(h)) continue;
    linked.add(h);
  }
  const missing = [];
  for (const m of xml.matchAll(/<loc>([^<]+)<\/loc>/g)) {
    const loc = m[1];
    // External surfaces (docs./anchor./mcp. hosts) are curated links, not a
    // scannable section; only apex URLs are assertable here.
    if (!loc.startsWith(SITEMAP_COVERAGE_APEX)) continue;
    const rel = loc.slice(SITEMAP_COVERAGE_APEX.length).replace(/\/$/, '') || 'index.html';
    if (linked.has(rel)) continue;
    if (SITEMAP_XML_COVERAGE_EXCLUSIONS.has(rel)) continue;
    if (isRedirectShim(rel)) continue;
    missing.push(rel);
  }
  if (missing.length) {
    console.error(`gen-sitemap-html --check: sitemap.xml coverage FAIL — ${missing.length} sitemap.xml URL(s) are neither linked from sitemap.html, nor redirect shims, nor on the reviewed exclusion list (SITEMAP-HTML-COVERAGE-1):`);
    for (const rel of missing) console.error('  ' + rel);
    process.exit(1);
  }
}

if (CHECK) {
  checkXmlCoverage(src);
  if (changed || src !== readFileSync(TARGET, 'utf8')) {
    console.error('gen-sitemap-html --check FAIL: sitemap.html is stale. Run: node scripts/gen-sitemap-html.mjs');
    process.exit(1);
  }
  console.log(`gen-sitemap-html --check: OK (${sections.length} sections, ${totalToolRows} entries, ${categoryCount} tool categories).`);
  process.exit(0);
}

writeFileSync(TARGET, src, 'utf8');
console.log(`gen-sitemap-html: regenerated (${sections.length} sections, ${totalToolRows} entries: ${catOrder.reduce((n, c) => n + catTools.get(c).length, 0)} tools + ${guides.length} guides + ${ocgNodes.length} OCG nodes + ${chaingraphGuides.length} OCG guides + ${chaingraphInfra.length} OCG infra).`);
