#!/usr/bin/env node
// check-main-only-paths.mjs — MAIN-ONLY-PATHS-GATE-1 (2026-11-03).
//
// A PR may not carry a file that only main's derived regen writes. derived-artifacts-regen.yml is
// the single writer for every shared derived artifact (SO #35, repo/CLAUDE.md "Wave Completion
// Checklist"); a PR that commits one anyway goes DIRTY the next time main's regen bot rewrites the
// same file, and every later PR that touched it conflicts too. Measured 2026-11-03: besides
// RESERVATIONS.json, the DIRTY PRs conflicted on mcp.html, docs/index.html, mcp/catalog.json,
// .well-known/*.json, about.html, chaingraph/chaingraph-hub.html and
// chaingraph/data/chain-builder-catalog.gen.js — all main-regen outputs.
//
// SSOT: scripts/derived-artifacts.mjs COVERED (the regen's declared write set, the same list the
// regen workflow stages "by explicit pathspec" via `derived-artifacts.mjs --paths`). Nothing here
// enumerates the full write set. The script only CLASSIFIES the COVERED entries:
//
//   whole-file  an exact file path declared by an entry that rewrites the whole file. Any change
//               in the PR diff (add, modify, delete) is refused.
//   sentinel    an .html file declared ONLY by entries that rewrite count sentinels inside an authored
//               page (SENTINEL_WRITER_IDS: verify-counts --fix, sync-stats --fix; their non-HTML
//               targets are whole-file). Prose edits are
//               the PR's business; a changed line carrying a sentinel (`<!--COUNT:`, `data-count=`,
//               a numeric `id="…count…"` span) is refused, because main's regen owns that region.
//               Exception (SENTINEL-PROSE-EDIT-ALLOW-1): the line passes when every COUNT sentinel
//               keeps its base key and value, or is removed; see sentinelProseVerdict.
//   region      a file declared ONLY by entries that rewrite one generated block inside a page the
//               PR authors (REGION_WRITER_IDS, narrowed by REGION_WRITER_PATHS). Never refused:
//               node, chain and hub pages are PR-authored, and pr-autofix.yml writes the
//               ask-agent / a11y blocks per PR.
//   tree        a declared directory prefix (tools, chaingraph, skills, source, manifests/ …).
//               Not refused wholesale: those trees hold PR-authored or per-node files beside the
//               generated ones. TREE_AGGREGATES names the regen-owned rollups inside four of them
//               (fv-status/*.json, chaingraph/register/index.json, okf index/log, receipt-bundles/**),
//               which ARE refused, and source/<claim>.txt snapshots, refused unless the same diff
//               carries evidence/claims.json or evidence/claims.src.json.
//
// PER-PR DERIVABLES (never refused): pr-autofix.yml writes these on the PR head branch itself —
// see its header ("the per-PR derivables autofix"): manifest examples (manifests/*.manifest.json,
// a declared tree here), ask-agent + a11y blocks on chaingraph/*.html and tools/*.html (region
// entries here), and its writer-scope containment allowlist PER_PR_DERIVABLES below. The §18
// baseline (scripts/compute-proof-baseline.json) is NOT per-PR any more: pr-autofix retired that
// writer 2026-10-19 and the file is main-regen single-writer (derived-artifacts.mjs id
// 'compute-proof-baseline'), so it is refused like any other whole-file artifact.
//
// ROW CARRIERS (ROW_CARRIERS below): the monolith, the lineage binding and the §18 quarantine file
// are main-regen outputs, but three row shapes the regen cannot serve commit them in the PR. Each is
// allowed only when the diff carries that row's signature. The quarantine carrier's signature is on
// CONTENT (an add-only quarantine diff plus one modified node shard per added entry), not just paths,
// so collectChanges loads both blob texts and quarantineAddOnlyVerdict compares them; a parse error
// or any shape surprise fails closed.
//
// CARD HOSTS (CARD_HOSTS below, TOOL-CARD-HUNK-ALLOW-1): tools.html and index.html stay whole-file,
// but a PR that adds tools/<n>-<slug>.html may carry card-only insertions for that page there.
//
// CONTEXT
//   pull_request (CI)   HARD. Diff = merge-base(origin/$GITHUB_BASE_REF, HEAD)..HEAD.
//   local (no event)    HARD. Diff = merge-base(origin/main, HEAD)..HEAD — the pre-push hook view;
//                       on main itself the range is empty and the gate passes.
//   merge_group / push / workflow_dispatch / anything else: NOT RUN (exit 0). The queue tree and
//                       main legitimately carry the regen's own commits.
//
// Usage:
//   node scripts/check-main-only-paths.mjs                          # gate
//   node scripts/check-main-only-paths.mjs --base <ref> --head <ref> # dry-run any range (ignores event)
//   node scripts/check-main-only-paths.mjs --list                   # print the classified path sets
//   node scripts/check-main-only-paths.mjs --json                   # machine verdict on stdout
//   node scripts/check-main-only-paths.mjs --self-test              # RED/GREEN fixtures

import { readFileSync, statSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';
import { gitEnv } from './_git-env-lib.mjs';
import { COVERED } from './derived-artifacts.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = resolve(HERE, '..');
const FIXTURES = resolve(HERE, 'check-main-only-paths.fixtures.json');

// Entries that rewrite count sentinels inside authored pages (verify-counts.mjs --fix,
// sync-stats.mjs --fix). Each id must exist in COVERED (drift guard in classify()).
// MAIN-ONLY-CHROME-REGION-1: 'zk-trust-page' (check-zk-trust-page.mjs --fix) heals only the
// <!--COUNT:trust.*-->N<!--/COUNT--> sentinel values in chaingraph/zk-trust-stages.html (fixCounts,
// span-precise); the page's prose and chrome CSS are PR-authored and no regen ever refreshes them.
export const SENTINEL_WRITER_IDS = new Set(['counts', 'stats', 'zk-trust-page']);

// Writers with region outputs inside PR-authored pages. Each id must exist in COVERED.
export const REGION_WRITER_IDS = new Set([
  'chain-ask-agent',    // ask-agent block on chaingraph/chains/*.html (pr-autofix writes node-page blocks per PR)
  'hub-scenes',         // scene region on chaingraph/guide-*.html hub pages
  'root-page-footers',  // ROOT-FOOTER region on the root pages in gen-root-chrome.mjs (FOOTER-LINKS-REFRESH-1)
  'node-page-footers',  // footer region on chaingraph/<n>-*.html node pages (a node PR authors its page)
  'mcp-activity-embed', // one HTML comment in index.html (index.html is whole-file via 'catalog' anyway)
  'errata-page-regions', // KERNEL-ERRATA-READER-1: table region on errata.html + vendored reader/snapshot blocks on chaingraph/receipt-bundle-verify.html (the snapshot MODULE itself is whole-file via 'errata-reader-snapshot', prAbsentOk)
  'replay-roll-surface', // REPLAY-ROLL-SURFACE-1: witness-roll section between REPLAY-ROLL-SURFACE markers on chaingraph/determinism-attestation-explainer.html (the roll JSON itself is whole-file via 'replay-witness-roll', prAbsentOk)
  'fact-stamps',        // FACT-STAMP region on the pilot node/tool pages; the page itself is PR-authored (REGEN-OWNS-FACT-STAMPS-1; gen-fact-stamps.mjs splices strictly inside FACT-STAMP:START..END)
  'node-page-proof-links', // PROOF-LINKS block between <!--PROOF-LINKS-->..<!--/PROOF-LINKS--> on node pages; the page itself is PR-authored (PROOFLINKS-GEN-1; gen-proof-links.mjs splices strictly inside the marker pair)
  'guides-hub-nodes', // GEN:HUB-NODES swept-member block between <!--GEN:HUB-NODES:START-->..<!--GEN:HUB-NODES:END--> on guides/*-hub.html; the page's prose and chrome are PR-authored (HUB-AUTOSWEEP-GEN-1; gen-guides-hub-nodes.mjs splices strictly inside the marker pair, inserting once before the <footer> on first write). The five hubTools.* hub pages are already declared by the sentinel writer 'counts', whose classification wins (sentinel over region): prose edits stay the PR's business, sentinel lines stay refused — unchanged semantics.
  'integrator-profile', // GEN:KERNEL-IDENTITY / COMPAT-CONTRACT / LADDER blocks on chaingraph/integrator-profile.html; the page's prose and chrome are PR-authored (MAIN-ONLY-CHROME-REGION-1; gen-integrator-profile.mjs splices strictly inside each GEN:<marker>:START..END pair)
  'tieout-digests', // WAVE0-I60-GEN-TIEOUT-1: __TIEOUT_SNAPSHOT region on tools/848-tieout-workbench.html (gen-tieout-digests.mjs splices strictly inside that marker pair); the page itself is PR-authored
]);

// Mixed writers: restrict the region classification to these exact artifact paths. All other
// outputs of the same writer retain normal whole-file classification.
const REGION_WRITER_PATHS = new Map([
  ['tieout-digests', new Set(['tools/848-tieout-workbench.html'])],
]);

// pr-autofix.yml writer-scope containment: the writers' own baseline outputs a PR may carry.
// Keep in step with that workflow's WRITER-SCOPE CONTAINMENT header (minus the retired §18 writer).
export const PER_PR_DERIVABLES = new Set([
  'scripts/a11y-baseline.json',
  'scripts/manifest-examples-baseline.json',
]);

// MAIN-ONLY-QUARANTINE-ADD-CARRIER-1: the §18 quarantine file (COVERED 'recompute-quarantine-prune')
// is whole-file main-only, but a re-prove whose journal output shape changed must add a NAMED entry
// in its PR (the PR-side §18 gate reads the committed monolith, which only main's regen re-splices).
export const QUARANTINE_PATH = 'scripts/recompute-equality-quarantine.json';
// One-time exception for one re-proved receipt; removed by the next PR.
// Names EXACTLY the one tool_id whose quarantine entry that PR deletes (the PR-side gates
// demand the deletion; the add-only carrier above refuses any deletion). No pattern, no
// wildcard: an id not on this list is never accepted by quarantineDeleteOnlyVerdict.
export const ONE_TIME_EXCEPTION_TOOL_IDS = Object.freeze([
  'qfa-02-portfolio-var-engine',
]);
const META_PATH = 'chaingraph/chaingraph.meta.json';
export const NODE_SHARD_RE = /^chaingraph\/graph\/nodes\/[^/]+\.json$/;

// Whole-file artifacts a sanctioned row shape still carries, each allowed ONLY when the same diff
// has that row's signature. Anything else that touches them is refused like any other artifact.
//   ASSEMBLE/LAND rows: the main-side assembler refuses (writes nothing) on node removals/renames
//   or any graph/chains/ change — derived-artifacts.mjs id 'chaingraph-assemble' — so those PRs
//   commit the monolith themselves.
//   New-node enrollment: ENROL-MAIN-SIDE-1 made the enrol main-side (check-a11y-tree.mjs's
//   mid-flight condition is advisory on a PR; the queue's ephemeral `assemble --enroll` and main's
//   regen land it), so a PR no longer NEEDS to carry the monolith. Carrying it stays ALLOWED
//   (harmless: assemble reproduces it byte-for-byte), so existing in-flight lineage PRs and the
//   #2384 cure shape do not turn red.
//   Lineage publish+anchor rows: gen-registry-lineage.mjs is EXCLUDED from the regen (Sigsum
//   budget), so the PR that publishes registry/lineage/ carries its absence tree + binding record
//   (derived-artifacts.mjs id 'registry-absence-tree').
export const ROW_CARRIERS = [
  { paths: ['chaingraph/chaingraph.json', 'chaingraph/chaingraph.meta.json'], row: 'ASSEMBLE/LAND or new-node enrollment (graph/chains/ change, node shard added or removed)',
    when: (changes) => changes.some((c) => c.path.startsWith('chaingraph/graph/chains/') || ((c.status === 'A' || c.status === 'D') && c.path.startsWith('chaingraph/graph/nodes/'))) },
  // Human structural land (assemble-chaingraph --land-structural): the shard edit is already on main,
  // so the land PR touches neither chains/ nor a node add/delete. Its signature is on CONTENT: meta
  // gains >=1 structural_landings entry and loses or alters none (structuralLandingsGainVerdict).
  { paths: [META_PATH, 'chaingraph/chaingraph.json'], row: 'human structural land (meta structural_landings gains an entry)',
    when: (changes) => {
      const m = (changes || []).find((c) => c.path === META_PATH && c.status === 'M' && typeof c.before === 'string' && typeof c.after === 'string');
      return m ? structuralLandingsGainVerdict(m.before, m.after).ok : false;
    } },
  { paths: ['registry/absence/tree.json', 'chaingraph/kernels/registry-lineage-records.json'], row: 'lineage publish (registry/lineage/ change)',
    when: (changes) => changes.some((c) => c.path.startsWith('registry/lineage/')) },
  // Evidence-register re-review: wording drift stays red until a human runs the builder-only
  // `gen-evidence-register.mjs --revalidate=<id>` and commits the re-snapshot (derived-artifacts.mjs
  // id 'evidence-register'), and a new claim is authored in evidence/claims.src.json. The regen bot
  // can never launder a drift, so that PR carries the register beside its source/*.txt or src edit.
  { paths: ['evidence/claims.json'], row: 'evidence re-review (source/*.txt modified or evidence/claims.src.json changed)',
    when: (changes) => changes.some((c) => c.path === 'evidence/claims.src.json' || (c.status === 'M' && /^source\/[^/]+\.txt$/.test(c.path))) },
  // §18 quarantine: a re-prove whose journal output shape changed cannot satisfy the PR-side gate
  // (it reads the committed monolith, which only main's regen re-splices), so it adds a NAMED entry
  // in the PR and the main-side prune deletes it once the re-splice lands. `when` sees paths only,
  // so the signature is verified on CONTENT: collectChanges attaches both blob texts and the verdict
  // fails closed unless the diff is add-only and every added node's shard is modified in the PR.
  { paths: [QUARANTINE_PATH], row: 're-prove with a changed receipt (node shard modified)',
    when: (changes) => {
      const q = (changes || []).find((c) => c.path === QUARANTINE_PATH && c.status === 'M' && typeof c.before === 'string' && typeof c.after === 'string');
      return q ? quarantineAddOnlyVerdict(q.before, q.after, changes).ok : false;
    } },
  // One-time exception for one re-proved receipt; removed by the next PR.
  // Accepts ONLY a quarantine diff that deletes the whole entry named in ONE_TIME_EXCEPTION_TOOL_IDS.
  { paths: [QUARANTINE_PATH], row: 'one-time exception: deletion of the one named quarantine entry only',
    when: (changes) => {
      const q = (changes || []).find((c) => c.path === QUARANTINE_PATH && c.status === 'M' && typeof c.before === 'string' && typeof c.after === 'string');
      return q ? quarantineDeleteOnlyVerdict(q.before, q.after).ok : false;
    } },
];

// Main-only files INSIDE declared trees. A tree is never refused wholesale (it holds per-node
// leaves a PR may carry), but these aggregates are rewritten by every main regen, so a PR copy
// conflicts with the next one. Each entry names the COVERED id whose declared tree it lies in
// (drift guard in classify()); measured on the open PRs 2026-11-03 (SHARED-FILE-CONFLICTS).
export const TREE_AGGREGATES = [
  // gen-fv-status.mjs: one <spec-digest>.json listing every kernel id; 100% generator-owned.
  { id: 'fv-status', tree: 'fv-status', re: /^fv-status\/[^/]+\.json$/ },
  // gen-euc-register.mjs writes the index; per-node <tool_id>.register.json leaves stay allowed.
  { id: 'euc-register', tree: 'chaingraph/register', re: /^chaingraph\/register\/index\.json$/ },
  // generate-okf.mjs rollups; per-node tools/<id>.md and computations/<id>.md leaves stay allowed.
  { id: 'okf', tree: 'chaingraph/okf', re: /^chaingraph\/okf\/(index\.md|log\.md|[^/]+\/index\.md)$/ },
  // gen-receipt-bundles.mjs: the whole tree — the entry is prAbsentOk and says "the PR never
  // commits it; main's regen writes it after merge" (SO #35), leaves included.
  { id: 'receipt-bundles', tree: 'chaingraph/receipt-bundles', re: /^chaingraph\/receipt-bundles\// },
  // gen-evidence-register.mjs writes source/<claim-id>.txt snapshots (additive, bot-safe). A PR may
  // carry one only beside the register it belongs to: an evidence re-review or a new claim commits
  // evidence/claims.json or edits evidence/claims.src.json in the same diff. A bare source/*.txt
  // with neither is a stale-base bulk regen and is refused.
  { id: 'evidence-register', tree: 'source', re: /^source\/[^/]+\.txt$/,
    unless: (changes) => changes.some((c) => c.path === 'evidence/claims.json' || c.path === 'evidence/claims.src.json') },
];

// TOOL-CARD-HUNK-ALLOW-1 (MAIN-ONLY-TOOL-CARD-ALLOW-1, 2026-11-03): tools.html and index.html are
// whole-file via COVERED 'catalog', but only their COUNTS are regen-written; tool cards were always
// hand-authored by the tool's own PR (regen_catalog.py never emits one; derived-artifacts.mjs T667
// note), and check_index_sync --strict + NAV-ISLAND-1 require the card. So a PR that ADDS
// tools/<n>-<slug>.html may modify these files when the ONLY change is inserted card element(s)
// linking to a page that same diff adds. Verified on content, not hunks: strip from the head file
// every whole-line `<a … href="[../]tools/<added page>" … class="…tool-card…"> … </a>` block, drop
// blank lines on both sides, and the result must equal the base file line for line. Counts,
// sentinels, cat-n spans, headings, other tools' cards, and any edit or removal of an existing card
// stay refused, and the refusal names the first differing line.
export const CARD_HOSTS = new Set(['tools.html', 'index.html']);
export const TOOL_PAGE_RE = /^tools\/\d+-[^/]+\.html$/;

// PRIVCLAIM-TILE-HUNK-ALLOW-1 (Tim ruling TIM-PRIVCLAIM-GENERATOR-SSOT-1206): docs/index.html and
// sitemap.html are whole-file main-only, but their zero-server-calls prose and "Server Calls" stat-tile
// label have no generator source, so the privacy qualifier (font request on page load) can only be
// hand-edited there. A PR may modify these two files only by applying the exact rewrites below.
// Verified on content, not hunks: revert each rewrite in the head file (qualified text back to the
// base text) and the result must equal the base file byte for byte, with at least one rewrite
// applied. Any other change (counts, dates, regen-owned blocks, other sentences) stays refused.
export const QUALIFIER_HOSTS = {
  'docs/index.html': [
    { from: '<span class="lbl">Server Calls</span>', to: '<span class="lbl">Server Calls After Load</span>' },
  ],
  'sitemap.html': [
    { from: 'zero server calls. Use the search', to: 'zero server calls apart from the font request on page load. Use the search' },
    { from: '<div class="hero-stat-l">Server Calls</div>', to: '<div class="hero-stat-l">Server Calls After Load</div>' },
  ],
};

/** Pure verdict for one qualifier host. Returns { ok: true, applied } or { ok: false, why }. */
export function qualifierOnlyVerdict(path, before, after) {
  const rules = QUALIFIER_HOSTS[path];
  if (!rules) return { ok: false, why: `${path} is not a qualifier host` };
  let head = after.replace(/\r\n?/g, '\n');
  const base = before.replace(/\r\n?/g, '\n');
  let applied = 0;
  for (const r of rules) {
    if (head.includes(r.to)) { applied++; head = head.split(r.to).join(r.from); }
  }
  if (!applied) return { ok: false, why: 'none of the allowed qualifier rewrites is present' };
  if (head === base) return { ok: true, applied };
  const a = base.split('\n'), b = head.split('\n');
  let p = 0;
  while (p < a.length && p < b.length && a[p] === b[p]) p++;
  const line = (p < b.length ? b[p] : `(removed) ${a[p]}`).trim().slice(0, 120);
  return { ok: false, why: `changed line outside the allowed qualifier rewrites: ${line}` };
}

const lineSplit = (t) =>t.replace(/\r\n?/g, '\n').split('\n');
const escRe = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

/**
 * Pure verdict for one card host. before/after = full file texts; pages = tools/<n>-<slug>.html
 * paths the same diff adds. Returns { ok: true, cards } or { ok: false, why }.
 */
export function cardOnlyVerdict(before, after, pages) {
  const hrefs = pages.map((p) => new RegExp(`href="(?:\\.\\./)?${escRe(p)}"`));
  const head = lineSplit(after);
  const kept = [];
  const cards = [];
  for (let i = 0; i < head.length; i++) {
    const l = head[i];
    const start = /^\s*<a\b/.test(l) && /class="[^"]*\btool-card\b[^"]*"/.test(l) ? hrefs.findIndex((re) => re.test(l)) : -1;
    if (start < 0) { kept.push(l); continue; }
    // Whole-line element: walk to the line that balances the opening <a, which must end the line.
    let depth = 0, j = i, closed = false;
    for (; j < head.length; j++) {
      depth += (head[j].match(/<a\b/g) || []).length - (head[j].match(/<\/a>/g) || []).length;
      if (depth <= 0) { closed = /<\/a>\s*$/.test(head[j]); break; }
    }
    if (!closed) return { ok: false, why: `unterminated or inline ${pages[start]} card starting: ${l.trim().slice(0, 120)}` };
    cards.push(pages[start]);
    i = j;
  }
  if (!cards.length) return { ok: false, why: `no card for the added page(s) ${pages.join(', ')}; only card-only hunks are allowed` };
  const a = lineSplit(before).filter((l) => l.trim() !== '');
  const b = kept.filter((l) => l.trim() !== '');
  // Trim the common prefix and suffix; whatever remains on either side is the offending change.
  let p = 0;
  while (p < a.length && p < b.length && a[p] === b[p]) p++;
  if (p === a.length && p === b.length) return { ok: true, cards };
  let s = 0;
  while (s < a.length - p && s < b.length - p && a[a.length - 1 - s] === b[b.length - 1 - s]) s++;
  const line = (b.length - s > p ? b[p] : `(removed) ${a[p]}`).trim().slice(0, 120);
  return { ok: false, why: `changed line outside the added tool card(s): ${line}` };
}

/**
 * Pure verdict for the §18 quarantine carrier (MAIN-ONLY-QUARANTINE-ADD-CARRIER-1). before/after are
 * the full base-blob and head-blob texts of the quarantine file; changes is the PR's name-status
 * list. Carried ONLY when the diff is add-only — every base entry survives byte-identical and in
 * order, metadata outside `nodes` is untouched, at least one entry is added — AND every added
 * tool_id has chaingraph/graph/nodes/<tool_id>.json MODIFIED in the same diff. A malformed or
 * surprising pair returns { ok: false }, never a pass.
 */
export function quarantineAddOnlyVerdict(beforeText, afterText, changes) {
  const bad = (why) => ({ ok: false, why });
  let before, after;
  try { before = JSON.parse(beforeText); } catch (e) { return bad(`base quarantine JSON unparseable: ${e.message}`); }
  try { after = JSON.parse(afterText); } catch (e) { return bad(`head quarantine JSON unparseable: ${e.message}`); }
  for (const [label, doc] of [['base', before], ['head', after]]) {
    if (!doc || typeof doc !== 'object' || Array.isArray(doc) || !Array.isArray(doc.nodes)) return bad(`${label} quarantine has no nodes array`);
  }
  const idsOf = (nodes) => nodes.map((n) => (n && typeof n === 'object' && typeof n.tool_id === 'string' && n.tool_id ? n.tool_id : null));
  const beforeIds = idsOf(before.nodes), afterIds = idsOf(after.nodes);
  if (beforeIds.includes(null)) return bad('base quarantine carries an entry without a string tool_id');
  if (afterIds.includes(null)) return bad('head quarantine carries an entry without a string tool_id');
  if (new Set(beforeIds).size !== beforeIds.length) return bad('base quarantine duplicates a tool_id');
  if (new Set(afterIds).size !== afterIds.length) return bad('head quarantine duplicates a tool_id');
  const { nodes: _bn, ...beforeMeta } = before;
  const { nodes: _an, ...afterMeta } = after;
  if (JSON.stringify(beforeMeta) !== JSON.stringify(afterMeta)) return bad('quarantine metadata outside nodes changed');
  let j = 0;
  for (let i = 0; i < beforeIds.length; i++) {
    while (j < afterIds.length && afterIds[j] !== beforeIds[i]) j++;
    if (j === afterIds.length) return bad(`base entry ${beforeIds[i]} was deleted`);
    if (JSON.stringify(after.nodes[j]) !== JSON.stringify(before.nodes[i])) return bad(`existing entry ${beforeIds[i]} was edited (deletion, cause edit or reorder)`);
    j++;
  }
  const beforeSet = new Set(beforeIds);
  const added = afterIds.filter((id) => !beforeSet.has(id));
  if (!added.length) return bad('no entry added — the carrier only covers an add-only quarantine diff');
  const modifiedShards = new Set((changes || []).filter((c) => c.status === 'M' && NODE_SHARD_RE.test(c.path)).map((c) => c.path));
  for (const id of added) {
    const shard = `chaingraph/graph/nodes/${id}.json`;
    if (!modifiedShards.has(shard)) return bad(`added entry ${id} has no modified node shard ${shard}`);
  }
  return { ok: true, added };
}

/**
 * One-time exception for one re-proved receipt; removed by the next PR. Pure verdict for the
 * one quarantine deletion. Passes ONLY when: both texts parse with a nodes array of
 * unique string tool_ids; every top-level key other than `nodes` and `_comment` is JSON-identical;
 * `_comment` is the base array plus at most one appended string; the head entries are a byte-identical
 * (JSON) in-order subsequence of the base entries, with nothing added; and exactly one entry is
 * removed and its tool_id is in ONE_TIME_EXCEPTION_TOOL_IDS. Anything else fails closed.
 */
export function quarantineDeleteOnlyVerdict(beforeText, afterText) {
  const bad = (why) => ({ ok: false, why });
  let before, after;
  try { before = JSON.parse(beforeText); } catch (e) { return bad(`base quarantine JSON unparseable: ${e.message}`); }
  try { after = JSON.parse(afterText); } catch (e) { return bad(`head quarantine JSON unparseable: ${e.message}`); }
  for (const [label, doc] of [['base', before], ['head', after]]) {
    if (!doc || typeof doc !== 'object' || Array.isArray(doc) || !Array.isArray(doc.nodes)) return bad(`${label} quarantine has no nodes array`);
  }
  const idsOf = (nodes) => nodes.map((n) => (n && typeof n === 'object' && typeof n.tool_id === 'string' && n.tool_id ? n.tool_id : null));
  const beforeIds = idsOf(before.nodes), afterIds = idsOf(after.nodes);
  if (beforeIds.includes(null) || afterIds.includes(null)) return bad('a quarantine entry has no string tool_id');
  if (new Set(beforeIds).size !== beforeIds.length || new Set(afterIds).size !== afterIds.length) return bad('a quarantine duplicates a tool_id');
  const { nodes: _bn, _comment: bc, ...beforeMeta } = before;
  const { nodes: _an, _comment: ac, ...afterMeta } = after;
  if (JSON.stringify(beforeMeta) !== JSON.stringify(afterMeta)) return bad('quarantine metadata outside nodes/_comment changed');
  if ((bc === undefined) !== (ac === undefined)) return bad('_comment added or removed');
  if (bc !== undefined) {
    if (!Array.isArray(bc) || !Array.isArray(ac)) return bad('_comment is not an array');
    if (ac.length < bc.length || ac.length > bc.length + 1) return bad('_comment may gain at most one appended line');
    for (let i = 0; i < bc.length; i++) if (JSON.stringify(ac[i]) !== JSON.stringify(bc[i])) return bad(`_comment line ${i} was edited`);
    if (ac.length === bc.length + 1 && typeof ac[bc.length] !== 'string') return bad('appended _comment line is not a string');
  }
  let j = 0;
  for (let i = 0; i < beforeIds.length; i++) {
    if (j < afterIds.length && afterIds[j] === beforeIds[i]) {
      if (JSON.stringify(after.nodes[j]) !== JSON.stringify(before.nodes[i])) return bad(`existing entry ${beforeIds[i]} was edited (only whole-entry deletion is allowed)`);
      j++;
    } else if (!ONE_TIME_EXCEPTION_TOOL_IDS.includes(beforeIds[i])) {
      return bad(`entry ${beforeIds[i]} was deleted but is not on the exception list`);
    }
  }
  if (j !== afterIds.length) return bad('head quarantine adds or reorders an entry (exception covers the deletion only)');
  if (beforeIds.length - afterIds.length !== 1) return bad('exactly one entry must be deleted');
  return { ok: true, deleted: beforeIds.filter((id) => !afterIds.includes(id)) };
}

/**
 * Pure verdict for the structural-land carrier (MAIN-ONLY-STRUCTURAL-LANDING-CARRIER-1). before/after
 * are the base and head texts of chaingraph.meta.json. Carried ONLY when `structural_landings` is an
 * array in both, every base entry survives byte-identical as a prefix, and at least one entry is
 * appended. A parse error, a missing array, or a removed/edited entry fails closed.
 */
export function structuralLandingsGainVerdict(beforeText, afterText) {
  const bad = (why) => ({ ok: false, why });
  let before, after;
  try { before = JSON.parse(beforeText); } catch (e) { return bad(`base meta JSON unparseable: ${e.message}`); }
  try { after = JSON.parse(afterText); } catch (e) { return bad(`head meta JSON unparseable: ${e.message}`); }
  const arr = (d) => (d && typeof d === 'object' && !Array.isArray(d) && Array.isArray(d.structural_landings) ? d.structural_landings : null);
  const b = arr(before), a = arr(after);
  if (!b) return bad('base meta has no structural_landings array');
  if (!a) return bad('head meta has no structural_landings array');
  if (a.length <= b.length) return bad('structural_landings gained no entry');
  for (let i = 0; i < b.length; i++) {
    if (JSON.stringify(a[i]) !== JSON.stringify(b[i])) return bad(`base entry ${i} was edited or reordered`);
  }
  // CARRIER-STRUCTURAL-LANDINGS-SHAPE-CHECK-1: every appended entry must have the shape
  // assemble-chaingraph's buildSanctionStamp writes (row, landed_utc, sanctioned[]).
  for (let i = b.length; i < a.length; i++) {
    const e = a[i];
    if (!e || typeof e !== 'object' || Array.isArray(e)) return bad(`appended entry ${i} is not an object`);
    if (typeof e.row !== 'string' || !e.row.trim()) return bad(`appended entry ${i} has no non-empty row`);
    if (typeof e.landed_utc !== 'string' || !/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?Z$/.test(e.landed_utc) || Number.isNaN(Date.parse(e.landed_utc))) {
      return bad(`appended entry ${i} has no ISO UTC landed_utc`);
    }
    if (!Array.isArray(e.sanctioned) || e.sanctioned.length === 0 || !e.sanctioned.every((s) => typeof s === 'string' && s.trim())) {
      return bad(`appended entry ${i} has no non-empty sanctioned list`);
    }
  }
  return { ok: true, added: a.length - b.length };
}

// A changed line in a sentinel-only file is main-owned when it carries one of these.
export const SENTINEL_RE = /<!--\s*COUNT:|data-count=|id="[^"]*count[^"]*"[^>]*>\d+</;

// SENTINEL-PROSE-EDIT-ALLOW-1 (2026-12-22): prose that shares a line with a count sentinel is
// the PR's to edit. The regen owns the VALUE inside <!--COUNT:key-->N<!--/COUNT-->, so a PR passes
// when every sentinel in the head page is one the base page already had, same key and same value
// (moved or removed is fine; a new, extra or changed one is refused). Only the exact form that
// verify-counts.mjs rewrites is covered: data-count, id="…count…" and malformed sentinels on a
// changed line stay refused.
const COUNT_TOKEN_RE = /<!--COUNT:([^-]+?)-->(\d+)<!--\/COUNT-->/g;

/** Pure verdict for one sentinel page. Returns { ok: true } or { ok: false, why }. */
export function sentinelProseVerdict(before, after, lines) {
  const other = lines.find((l) => SENTINEL_RE.test(l.replace(COUNT_TOKEN_RE, '')) || /<!--\s*\/COUNT/.test(l.replace(COUNT_TOKEN_RE, '')));
  if (other !== undefined) return { ok: false, why: `count sentinel edited: ${other.trim().slice(0, 120)}` };
  const left = new Map();
  for (const [t] of before.matchAll(COUNT_TOKEN_RE)) left.set(t, (left.get(t) || 0) + 1);
  for (const [t] of after.matchAll(COUNT_TOKEN_RE)) {
    const n = left.get(t) || 0;
    if (!n) return { ok: false, why: `count sentinel edited: ${t} is not in the base page (value changed, or sentinel added)` };
    left.set(t, n - 1);
  }
  return { ok: true };
}

export const REFUSAL_HINT = (p) => `main's regen writes this; drop it from the PR (git checkout origin/main -- ${p})`;

function isDir(p) {
  if (p.endsWith('/')) return true;
  try { return statSync(resolve(REPO, p)).isDirectory(); } catch { return false; }
}

/**
 * Classify the COVERED entries. Returns { whole, sentinel, region, trees } as Sets of paths.
 * `dirOf` is injectable for the self-test; the default reads the checkout.
 */
export function classify(covered = COVERED, dirOf = isDir, treeAggregates = TREE_AGGREGATES) {
  const ids = new Set(covered.map((c) => c.id));
  for (const id of [...SENTINEL_WRITER_IDS, ...REGION_WRITER_IDS]) {
    if (!ids.has(id)) throw new Error(`check-main-only-paths: classifier names COVERED id "${id}", which derived-artifacts.mjs no longer declares. Update SENTINEL_WRITER_IDS / REGION_WRITER_IDS — a stale id silently changes what is refused.`);
  }
  const aggregates = [];
  const conditional = []; // aggregates a PR may carry when `unless(changes)` holds
  for (const a of treeAggregates) {
    const entry = covered.find((c) => c.id === a.id);
    if (!entry || !(entry.artifacts || []).some((p) => p.replace(/\/$/, '') === a.tree)) {
      throw new Error(`check-main-only-paths: TREE_AGGREGATES names "${a.tree}" under COVERED id "${a.id}", which derived-artifacts.mjs no longer declares. Update TREE_AGGREGATES.`);
    }
    if (a.unless) conditional.push({ re: a.re, unless: a.unless }); else aggregates.push(a.re);
  }
  const owners = new Map(); // path -> Set(entry id)
  const trees = new Set();
  for (const c of covered) {
    for (const p of c.artifacts || []) {
      if (dirOf(p)) { trees.add(p.replace(/\/$/, '')); continue; }
      if (!owners.has(p)) owners.set(p, new Set());
      owners.get(p).add(c.id);
    }
  }
  const whole = new Set(), sentinel = new Set(), region = new Set();
  for (const [p, by] of owners) {
    if (PER_PR_DERIVABLES.has(p)) continue;
    const ids = [...by];
    const isRegionWriter = (id) => REGION_WRITER_IDS.has(id) && (REGION_WRITER_PATHS.get(id)?.has(p) ?? true);
    if (ids.some((id) => !SENTINEL_WRITER_IDS.has(id) && !isRegionWriter(id))) whole.add(p);
    // A sentinel writer's non-HTML target (e.g. .well-known/mcp/server-card.json) has no authored
    // prose around the counts: the whole file is the generator's.
    else if (ids.some((id) => SENTINEL_WRITER_IDS.has(id))) (p.endsWith('.html') ? sentinel : whole).add(p);
    else region.add(p);
  }
  return { whole, sentinel, region, trees, aggregates, conditional };
}

/** Parse `git diff -U0` text into Map(path -> [changed line text, without the +/- marker]). */
export function parseUnifiedDiff(text) {
  const out = new Map();
  let cur = null;
  for (const line of text.split('\n')) {
    if (line.startsWith('diff --git ')) { cur = null; continue; }
    if (line.startsWith('+++ ') || line.startsWith('--- ')) {
      const p = line.slice(4).trim();
      if (p !== '/dev/null') { cur = p.replace(/^[ab]\//, ''); if (!out.has(cur)) out.set(cur, []); }
      continue;
    }
    if (!cur || line.startsWith('@@')) continue;
    if (line.startsWith('+') || line.startsWith('-')) out.get(cur).push(line.slice(1));
  }
  return out;
}

/**
 * Pure verdict. changes: [{ path, status, lines? }] (lines = changed line texts, needed only for
 * sentinel files). Returns [{ path, why }] — every refused path.
 */
export function refusals(changes, sets) {
  const out = [];
  const carried = new Set(ROW_CARRIERS.filter((r) => r.when(changes)).flatMap((r) => r.paths));
  const pages = addedToolPages(changes);
  for (const ch of changes) {
    if (carried.has(ch.path)) continue;
    // Card host with texts attached (collectChanges, fixtures): card-only edits for an added page
    // pass. No added page, not a modify, or no texts: the plain whole-file refusal (fail closed).
    if (CARD_HOSTS.has(ch.path) && sets.whole.has(ch.path) && ch.status === 'M' && pages.length && ch.before != null && ch.after != null) {
      const v = cardOnlyVerdict(ch.before, ch.after, pages);
      if (!v.ok) out.push({ path: ch.path, why: `card-only allowance (TOOL-CARD-HUNK-ALLOW-1) not met: ${v.why}`, hint: `keep only the inserted card element(s) for ${pages.join(', ')}; restore every other line (counts, cat-n, other cards) from origin/main, which main's regen owns` });
      continue;
    }
    if (Object.hasOwn(QUALIFIER_HOSTS, ch.path) && sets.whole.has(ch.path) && ch.status === 'M' && ch.before != null && ch.after != null) {
      const v = qualifierOnlyVerdict(ch.path, ch.before, ch.after);
      if (!v.ok) out.push({ path: ch.path, why: `qualifier-only allowance (PRIVCLAIM-TILE-HUNK-ALLOW-1) not met: ${v.why}`, hint: 'keep only the zero-server-calls qualifier rewrites; restore every other line from origin/main, which main\'s regen owns' });
      continue;
    }
    if (sets.whole.has(ch.path)) out.push({ path: ch.path, why: `whole-file derived artifact (${ch.status})` });
    else if ((sets.aggregates || []).some((re) => re.test(ch.path))) out.push({ path: ch.path, why: `regen-owned aggregate inside a derived tree (${ch.status})` });
    else if ((sets.conditional || []).some((a) => a.re.test(ch.path) && !a.unless(changes))) out.push({ path: ch.path, why: `regen-owned snapshot with no evidence register in the diff (${ch.status})` });
    else if (sets.sentinel.has(ch.path)) {
      if (ch.status === 'A' || ch.status === 'D') { out.push({ path: ch.path, why: `count-sentinel page ${ch.status === 'A' ? 'added' : 'deleted'}` }); continue; }
      const hit = (ch.lines || []).find((l) => SENTINEL_RE.test(l));
      if (!hit) continue;
      // Prose edit around unchanged sentinels passes. No texts attached: refused (fail closed).
      if (ch.before != null && ch.after != null) {
        const v = sentinelProseVerdict(ch.before, ch.after, ch.lines);
        if (!v.ok) out.push({ path: ch.path, why: v.why, hint: "restore the base page's count sentinels (key and value); the prose around them may change (SENTINEL-PROSE-EDIT-ALLOW-1)" });
        continue;
      }
      out.push({ path: ch.path, why: `count sentinel edited: ${hit.trim().slice(0, 120)}` });
    }
  }
  return out;
}

/** tools/<n>-<slug>.html pages the diff adds (the condition for the card-only allowance). */
export function addedToolPages(changes) {
  return changes.filter((c) => c.status === 'A' && TOOL_PAGE_RE.test(c.path)).map((c) => c.path);
}

/** Which mode a run takes. Returns 'hard' or 'skip'. */
export function decideContext(env, explicitRange) {
  if (explicitRange) return 'hard';
  const ev = env.GITHUB_EVENT_NAME;
  if (!ev) return 'hard';
  return ev === 'pull_request' ? 'hard' : 'skip';
}

function git(args) {
  const r = spawnSync('git', args, { cwd: REPO, env: gitEnv(), encoding: 'utf8', maxBuffer: 256 * 1024 * 1024 });
  return { ok: r.status === 0, out: (r.stdout ?? '').trim(), err: (r.stderr ?? '').trim() };
}

/** Collect the PR's changes in base...head. Returns { changes, mb } or { error }. */
export function collectChanges(baseRef, headRef, sets) {
  const mb = git(['merge-base', baseRef, headRef]);
  if (!mb.ok || !mb.out) return { error: `merge-base(${baseRef}, ${headRef}) does not resolve: ${mb.err || 'empty'}` };
  const ns = git(['diff', '--no-renames', '--name-status', mb.out, headRef]);
  if (!ns.ok) return { error: `git diff --name-status failed: ${ns.err}` };
  const changes = ns.out.split('\n').filter(Boolean).map((l) => {
    const [status, ...rest] = l.split('\t');
    return { status: status[0], path: rest.join('\t') };
  });
  const sentinelTouched = changes.filter((c) => sets.sentinel.has(c.path) && c.status === 'M').map((c) => c.path);
  if (sentinelTouched.length) {
    const d = git(['diff', '--no-renames', '-U0', mb.out, headRef, '--', ...sentinelTouched]);
    if (!d.ok) return { error: `git diff -U0 failed: ${d.err}` };
    const lines = parseUnifiedDiff(d.out);
    for (const c of changes) if (lines.has(c.path)) c.lines = lines.get(c.path);
    for (const c of changes) {
      if (!sentinelTouched.includes(c.path) || !(c.lines || []).some((l) => SENTINEL_RE.test(l))) continue;
      const before = git(['show', `${mb.out}:${c.path}`]);
      const after = git(['show', `${headRef}:${c.path}`]);
      if (!before.ok || !after.ok) return { error: `git show ${c.path} failed: ${before.err || after.err}` };
      c.before = before.out; c.after = after.out;
    }
  }
  if (addedToolPages(changes).length) {
    for (const c of changes) {
      if (!CARD_HOSTS.has(c.path) || c.status !== 'M') continue;
      const before = git(['show', `${mb.out}:${c.path}`]);
      const after = git(['show', `${headRef}:${c.path}`]);
      if (!before.ok || !after.ok) return { error: `git show ${c.path} failed: ${before.err || after.err}` };
      c.before = before.out; c.after = after.out;
    }
  }
  for (const c of changes) {
    if (!Object.hasOwn(QUALIFIER_HOSTS, c.path) || c.status !== 'M') continue;
    const before = git(['show', `${mb.out}:${c.path}`]);
    const after = git(['show', `${headRef}:${c.path}`]);
    if (!before.ok || !after.ok) return { error: `git show ${c.path} failed: ${before.err || after.err}` };
    c.before = before.out; c.after = after.out;
  }
  // Quarantine carrier: load both blob texts (merge-base and head) so its `when` can verify the
  // diff is add-only and carries a modified shard per added node. A missing blob fails the gate.
  for (const c of changes) {
    if ((c.path !== QUARANTINE_PATH && c.path !== META_PATH) || c.status !== 'M') continue;
    const before = git(['show', `${mb.out}:${c.path}`]);
    const after = git(['show', `${headRef}:${c.path}`]);
    if (!before.ok || !after.ok) return { error: `git show ${c.path} failed: ${before.err || after.err}` };
    c.before = before.out; c.after = after.out;
  }
  return { changes, mb: mb.out };
}

// ── self-test ────────────────────────────────────────────────────────────────────────────────────

function selfTest() {
  let fails = 0;
  const check = (name, ok, detail = '') => { console.log(`${ok ? '  ✓' : '  ✗'} ${name}${ok || !detail ? '' : ` — ${detail}`}`); if (!ok) fails++; };
  const fx = JSON.parse(readFileSync(FIXTURES, 'utf8'));
  const sets = classify();

  // Card-host cases carry before/after as "@name" references into fx.texts.
  const txt = (v) => (typeof v === 'string' && v.startsWith('@') ? fx.texts[v.slice(1)] : v);
  for (const c of fx.cases) for (const ch of c.changes) { if ('before' in ch) ch.before = txt(ch.before); if ('after' in ch) ch.after = txt(ch.after); }

  console.log('layer 1 — RED/GREEN fixtures against the live SSOT (scripts/derived-artifacts.mjs COVERED)');
  for (const c of fx.cases) {
    const got = refusals(c.changes, sets).map((r) => r.path).sort();
    const want = [...c.refused].sort();
    check(`${c.kind} ${c.name}`, JSON.stringify(got) === JSON.stringify(want), `refused ${JSON.stringify(got)}, want ${JSON.stringify(want)}`);
  }

  console.log('layer 2 — classifier invariants');
  for (const p of fx.mustBeWhole) check(`whole-file: ${p}`, sets.whole.has(p));
  for (const p of fx.mustBeSentinel) check(`sentinel: ${p}`, sets.sentinel.has(p));
  check('region: chaingraph/integrator-profile.html (MAIN-ONLY-CHROME-REGION-1)', sets.region.has('chaingraph/integrator-profile.html') && !sets.whole.has('chaingraph/integrator-profile.html'));
  const tieoutModule = 'chaingraph/kernel-digests-snapshot.mjs';
  const tieoutWorkbench = 'tools/848-tieout-workbench.html';
  check('tie-out snapshot module is whole-file only', sets.whole.has(tieoutModule) && !sets.region.has(tieoutModule) && !sets.sentinel.has(tieoutModule));
  check('tie-out workbench stays region-only', sets.region.has(tieoutWorkbench) && !sets.whole.has(tieoutWorkbench) && !sets.sentinel.has(tieoutWorkbench));
  for (const status of ['M', 'D']) {
    check(`tie-out snapshot module ${status} is refused`, refusals([{ path: tieoutModule, status }], sets).length === 1);
  }
  for (const p of PER_PR_DERIVABLES) check(`per-PR derivable never refused: ${p}`, !sets.whole.has(p) && !sets.sentinel.has(p));
  let threw = false;
  try { classify([{ id: 'only', artifacts: ['x.json'] }], () => false); } catch { threw = true; }
  check('drift guard: a classifier id missing from COVERED throws', threw);
  const toy = classify([
    { id: 'counts', artifacts: ['a.html', 'b.html'] }, { id: 'stats', artifacts: [] },
    { id: 'catalog', artifacts: ['b.html'] }, { id: 'chain-ask-agent', artifacts: ['c.html'] },
    { id: 'hub-scenes', artifacts: [] }, { id: 'node-page-footers', artifacts: [] }, { id: 'root-page-footers', artifacts: [] }, { id: 'mcp-activity-embed', artifacts: [] },
    { id: 'errata-page-regions', artifacts: [] },
    { id: 'replay-roll-surface', artifacts: [] },
    { id: 'fact-stamps', artifacts: [] },
    { id: 'node-page-proof-links', artifacts: [] },
    { id: 'guides-hub-nodes', artifacts: [] },
    { id: 'zk-trust-page', artifacts: [] },
    { id: 'integrator-profile', artifacts: [] },
    { id: 'tieout-digests', artifacts: [] },
    { id: 'tree', artifacts: ['dir/'] },
  ], (p) => p.endsWith('/'), []);
  check('toy: sentinel-only file is sentinel', toy.sentinel.has('a.html') && !toy.whole.has('a.html'));
  check('toy: a whole-file owner wins over a sentinel owner', toy.whole.has('b.html'));
  check('toy: region-only file is region', toy.region.has('c.html'));
  check('toy: directory artifact is a tree', toy.trees.has('dir') && !toy.whole.has('dir/'));
  for (const p of CARD_HOSTS) check(`card host is whole-file (allowance narrows a real refusal): ${p}`, sets.whole.has(p));
  const P = ['tools/900-example-tool.html'];
  const vCount = cardOnlyVerdict(fx.texts.toolsBase, fx.texts.toolsCard900Count, P);
  check('card verdict names the count line', !vCount.ok && /data-count="cat\.6">28/.test(vCount.why), vCount.why);
  const vDrop = cardOnlyVerdict(fx.texts.toolsBase, fx.texts.toolsCard900Drop100, P);
  check('card verdict names a removed existing card', !vDrop.ok && /\(removed\)/.test(vDrop.why), vDrop.why);
  const vInline = cardOnlyVerdict(fx.texts.toolsBase, fx.texts.toolsBase.replace('    </div>', '    <a href="tools/900-example-tool.html" class="tool-card">x</a> <b>y</b>\n    </div>'), P);
  check('card verdict refuses an inline card sharing its line', !vInline.ok, vInline.why);
  const vRel = cardOnlyVerdict(fx.texts.toolsBase, fx.texts.toolsCard900.replace('href="tools/900', 'href="../tools/900'), P);
  check('card verdict accepts a ../tools/ href', vRel.ok, vRel.why);

  // PRIVCLAIM-TILE-HUNK-ALLOW-1: qualifier-only allowance on docs/index.html and sitemap.html.
  for (const p of Object.keys(QUALIFIER_HOSTS)) check(`qualifier host is whole-file (allowance narrows a real refusal): ${p}`, sets.whole.has(p));
  const qSmBase = '<p class="hero-sub"><!--COUNT:tools.browser-->604<!--/COUNT--> tools: zero install, zero PII, zero server calls. Use the search to go.</p>\n<div><div class="hero-stat-n">0</div><div class="hero-stat-l">Server Calls</div></div>\n<span data-count="x">10</span>\n';
  const qSmOk = qSmBase.replace('zero server calls. Use', 'zero server calls apart from the font request on page load. Use').replace('hero-stat-l">Server Calls<', 'hero-stat-l">Server Calls After Load<');
  const qSmCount = qSmOk.replace('>10<', '>11<');
  const qSmOther = qSmOk.replace('zero PII', 'zero PII, zero risk');
  const qSmNone = qSmBase.replace('>10<', '>11<');
  const qRun = (after) => refusals([{ path: 'sitemap.html', status: 'M', before: qSmBase, after }], sets).map((r) => r.path);
  check('qualifier: allowed prose + tile edit passes', qRun(qSmOk).length === 0, JSON.stringify(qRun(qSmOk)));
  check('qualifier: same edit plus a count change is refused', qRun(qSmCount).length === 1);
  check('qualifier: an edit to a different sentence is refused', qRun(qSmOther).length === 1);
  check('qualifier: a count change with no qualifier edit is refused', qRun(qSmNone).length === 1);
  const qDocBase = '<div class="hero-fact"><span class="val">0</span><span class="lbl">Server Calls</span></div>\n<b>9</b>\n';
  const qDocOk = qDocBase.replace('>Server Calls<', '>Server Calls After Load<');
  check('qualifier: docs/index.html tile edit passes', refusals([{ path: 'docs/index.html', status: 'M', before: qDocBase, after: qDocOk }], sets).length === 0);
  check('qualifier: docs/index.html tile edit plus count change is refused', refusals([{ path: 'docs/index.html', status: 'M', before: qDocBase, after: qDocOk.replace('9', '8') }], sets).length === 1);
  check('qualifier: no texts attached stays refused (fail closed)', refusals([{ path: 'docs/index.html', status: 'M' }], sets).length === 1);
  check('qualifier: other whole-file pages get no allowance', refusals([{ path: 'llms.txt', status: 'M', before: qDocBase, after: qDocOk }], sets).length === 1);
  const vQ = qualifierOnlyVerdict('sitemap.html', qSmBase, qSmCount);
  check('qualifier verdict names the first differing line', !vQ.ok && /data-count/.test(vQ.why), vQ.why);

  // SENTINEL-PROSE-EDIT-ALLOW-1: prose edits around unchanged count sentinels.
  const sP = 'chaingraph/openchain-graph-paper.html';
  const T = (k, n) => `<!--COUNT:${k}-->${n}<!--/COUNT-->`;
  const sBase = `<p>Old words: ${T('a.x', 7)} of ${T('b.y', 9)}.</p>`;
  const sRun = (after, before = sBase, extra = {}) => refusals([{ path: sP, status: 'M', before, after, lines: [before, after], ...extra }], sets).length;
  check('prose: sentinel page is sentinel-class (allowance narrows a real refusal)', sets.sentinel.has(sP));
  check('prose: wording changed, sentinels unchanged passes', sRun(sBase.replace('Old', 'New')) === 0);
  check('prose: sentinel removed passes', sRun(`<p>New words: ${T('a.x', 7)}.</p>`) === 0);
  check('prose: sentinels reordered passes', sRun(`<p>${T('b.y', 9)} and ${T('a.x', 7)}</p>`) === 0);
  check('prose: value changed is refused', sRun(sBase.replace('>7<', '>8<').replace('Old', 'New')) === 1);
  check('prose: values swapped between keys is refused', sRun(`<p>New: ${T('a.x', 9)} of ${T('b.y', 7)}</p>`) === 1);
  check('prose: key changed is refused', sRun(sBase.replace('COUNT:a.x', 'COUNT:c.z')) === 1);
  check('prose: new sentinel is refused', sRun(sBase + T('c.z', 1)) === 1);
  check('prose: duplicated sentinel is refused', sRun(sBase + T('a.x', 7)) === 1);
  check('prose: malformed sentinel is refused', sRun(sBase.replace('<!--COUNT:a.x', '<!-- COUNT:a.x')) === 1);
  check('prose: lost closing marker is refused', sRun(sBase.replace('7<!--/COUNT-->', '7')) === 1);
  check('prose: lost opening marker is refused', sRun(sBase.replace('<!--COUNT:a.x-->', '')) === 1);
  check('prose: data-count on a changed line is refused', sRun('<b data-count="k">3</b> new', '<b data-count="k">3</b> old') === 1);
  check('prose: count-id span on a changed line is refused', sRun('<b id="tool-count">3</b> new', '<b id="tool-count">3</b> old') === 1);
  check('prose: no texts attached stays refused (fail closed)', sRun(null, null, { lines: [sBase] }) === 1);
  check('prose: deleting the page is refused', sRun(sBase, sBase, { status: 'D' }) === 1);
  check('prose: whole-file pages get no allowance', refusals([{ path: 'llms.txt', status: 'M', before: sBase, after: sBase.replace('Old', 'New'), lines: [sBase] }], sets).length === 1);

  check('quarantine carrier path is whole-file main-only', sets.whole.has(QUARANTINE_PATH));
  const qBase = JSON.stringify({ v: 1, nodes: [{ tool_id: 'art-100-old', cause: 'c1' }, { tool_id: 'art-200-old', cause: 'c2' }] });
  const qAdd = JSON.stringify({ v: 1, nodes: [{ tool_id: 'art-100-old', cause: 'c1' }, { tool_id: 'art-200-old', cause: 'c2' }, { tool_id: 'art-700-new', cause: 'c3' }] });
  const qChange = [{ path: QUARANTINE_PATH, status: 'M' }, { path: 'chaingraph/graph/nodes/art-700-new.json', status: 'M' }];
  check('quarantine verdict: add-only diff with the added node\'s shard modified passes', quarantineAddOnlyVerdict(qBase, qAdd, qChange).ok);
  check('quarantine verdict: unparseable base fails closed', !quarantineAddOnlyVerdict('{', qAdd, qChange).ok);
  check('quarantine verdict: unparseable head fails closed', !quarantineAddOnlyVerdict(qBase, '{', qChange).ok);
  // One-time exception for one re-proved receipt; removed by the next PR.
  const zIds = [...ONE_TIME_EXCEPTION_TOOL_IDS];
  const zEntry = (id) => ({ tool_id: id, cause: `cause of ${id}` });
  const zBase = { _comment: ['l1', 'l2'], observed_on: '2026-08-11', nodes: [zEntry('art-04-other'), ...zIds.map(zEntry), zEntry('art-55-other')] };
  const zHead = (mut) => { const h = JSON.parse(JSON.stringify(zBase)); mut(h); return JSON.stringify(h); };
  const zBaseText = JSON.stringify(zBase);
  const zOk = zHead((h) => { h.nodes = h.nodes.filter((n) => !zIds.includes(n.tool_id)); h._comment.push('l3'); });
  check('exception: exactly 1 named id, no pattern', zIds.length === 1 && zIds.every((i) => /^[a-z0-9-]+$/.test(i)));
  check('exception (a): the deletion (+ one appended _comment line) passes', quarantineDeleteOnlyVerdict(zBaseText, zOk).ok);
  const zCarry = (after) => refusals([{ path: QUARANTINE_PATH, status: 'M', before: zBaseText, after }], sets).length === 0;
  check('exception (a): refusals() carries the deletion diff', zCarry(zOk));
  const zOther = zHead((h) => { h.nodes = h.nodes.filter((n) => !zIds.includes(n.tool_id) && n.tool_id !== 'art-55-other'); });
  check('exception (b): deleting any other entry as well fails', !quarantineDeleteOnlyVerdict(zBaseText, zOther).ok && !zCarry(zOther));
  const zInstead = zHead((h) => { h.nodes = h.nodes.filter((n) => n.tool_id !== 'art-55-other'); });
  check('exception (b): deleting a different entry instead fails', !quarantineDeleteOnlyVerdict(zBaseText, zInstead).ok && !zCarry(zInstead));
  const zEdit = zHead((h) => { h.nodes.find((n) => n.tool_id === zIds[0]).cause = 'edited'; });
  check('exception (c): editing the listed entry instead of deleting it fails', !quarantineDeleteOnlyVerdict(zBaseText, zEdit).ok && !zCarry(zEdit));
  const zAdd = zHead((h) => { h.nodes.push(zEntry('art-700-new')); });
  const zAddCh = [{ path: QUARANTINE_PATH, status: 'M', before: zBaseText, after: zAdd }, { path: 'chaingraph/graph/nodes/art-700-new.json', status: 'M' }];
  check('exception (d): an added entry fails the deletion exception but still passes the add-only rule', !quarantineDeleteOnlyVerdict(zBaseText, zAdd).ok && quarantineAddOnlyVerdict(zBaseText, zAdd, zAddCh).ok && refusals(zAddCh, sets).length === 0);
  check('exception (d): an added entry without its shard is still refused', refusals([zAddCh[0]], sets).length === 1);
  const zMix = zHead((h) => { h.nodes = h.nodes.filter((n) => !zIds.includes(n.tool_id)); h.nodes.push(zEntry('art-700-new')); });
  check('exception: the deletion mixed with an addition fails', !quarantineDeleteOnlyVerdict(zBaseText, zMix).ok);
  const zReorder = zHead((h) => { h.nodes = h.nodes.filter((n) => !zIds.includes(n.tool_id)).reverse(); });
  check('exception: a reordered entry fails', !quarantineDeleteOnlyVerdict(zBaseText, zReorder).ok);
  const zOld = zHead((h) => { h.nodes = h.nodes.filter((n) => !zIds.includes(n.tool_id)); h._comment[0] = 'edited'; });
  check('exception: an edited old _comment line fails', !quarantineDeleteOnlyVerdict(zBaseText, zOld).ok);
  const zMeta = zHead((h) => { h.nodes = h.nodes.filter((n) => !zIds.includes(n.tool_id)); h.observed_on = '2026-12-20'; });
  check('exception: a metadata edit fails', !quarantineDeleteOnlyVerdict(zBaseText, zMeta).ok);
  const zCom = zHead((h) => { h.nodes = h.nodes.filter((n) => !zIds.includes(n.tool_id)); h._comment.push('l3', 'l4'); });
  check('exception: two appended _comment lines fail', !quarantineDeleteOnlyVerdict(zBaseText, zCom).ok);
  check('exception: an unchanged file is not a deletion', !quarantineDeleteOnlyVerdict(zBaseText, zBaseText).ok);
  check('exception: unparseable head fails closed', !quarantineDeleteOnlyVerdict(zBaseText, '{').ok);
  check('structural-land verdict: unparseable head fails closed', !structuralLandingsGainVerdict(fx.texts.metaLand0, '{').ok);
  check('structural-land verdict: missing array fails closed', !structuralLandingsGainVerdict('{"v":1}', fx.texts.metaLand1).ok);
  // CARRIER-STRUCTURAL-LANDINGS-SHAPE-CHECK-1: shape of the appended entry (one RED per field).
  const goodEntry = { row: 'NEW-ROW', row_state: 'claimed', landed_utc: '2026-12-01T12:00:00.000Z', sanctioned: ['chain-removed y'] };
  const withEntry = (e) => JSON.stringify({ structural_landings: [JSON.parse(fx.texts.metaLand0).structural_landings[0], e], v: 1 });
  const dropKey = (k) => { const e = { ...goodEntry }; delete e[k]; return e; };
  check('shape: well-formed appended entry is carried', structuralLandingsGainVerdict(fx.texts.metaLand0, withEntry(goodEntry)).ok);
  for (const k of ['row', 'sanctioned', 'landed_utc']) {
    const v = structuralLandingsGainVerdict(fx.texts.metaLand0, withEntry(dropKey(k)));
    check(`shape: appended entry missing ${k} is refused`, !v.ok && v.why.includes(k), v.why);
  }
  check('shape: empty row is refused', !structuralLandingsGainVerdict(fx.texts.metaLand0, withEntry({ ...goodEntry, row: '  ' })).ok);
  check('shape: empty sanctioned list is refused', !structuralLandingsGainVerdict(fx.texts.metaLand0, withEntry({ ...goodEntry, sanctioned: [] })).ok);
  check('shape: non-ISO landed_utc is refused', !structuralLandingsGainVerdict(fx.texts.metaLand0, withEntry({ ...goodEntry, landed_utc: 'yesterday' })).ok);
  check('shape: non-object appended entry is refused', !structuralLandingsGainVerdict(fx.texts.metaLand0, withEntry('x')).ok);

  console.log('layer 3 — diff parser + context');
  const parsed = parseUnifiedDiff(fx.unifiedDiff);
  check('parser: two files', parsed.size === 2, [...parsed.keys()].join(','));
  check('parser: changed lines kept, context dropped', (parsed.get('about.html') || []).length === 2);
  check('context: pull_request is hard', decideContext({ GITHUB_EVENT_NAME: 'pull_request' }) === 'hard');
  check('context: local (unset) is hard', decideContext({}) === 'hard');
  check('context: merge_group is skipped', decideContext({ GITHUB_EVENT_NAME: 'merge_group' }) === 'skip');
  check('context: push (main) is skipped', decideContext({ GITHUB_EVENT_NAME: 'push' }) === 'skip');
  check('context: explicit --base/--head is hard on merge_group', decideContext({ GITHUB_EVENT_NAME: 'merge_group' }, true) === 'hard');

  if (fails) { console.error(`✗ check-main-only-paths self-test: ${fails} check(s) failed`); process.exit(1); }
  console.log(`✓ check-main-only-paths self-test: all checks passed (${fx.cases.length} fixtures)`);
}

// ── CLI ──────────────────────────────────────────────────────────────────────────────────────────

const invokedAsMain = process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (invokedAsMain) {
  const argv = process.argv.slice(2);
  const argVal = (flag) => { const i = argv.indexOf(flag); return i >= 0 ? argv[i + 1] : undefined; };
  if (argv.includes('--self-test')) { selfTest(); process.exit(0); }
  const sets = classify();
  if (argv.includes('--list')) {
    for (const k of ['whole', 'sentinel', 'region', 'trees']) {
      console.log(`# ${k} (${sets[k].size})`);
      for (const p of [...sets[k]].sort()) console.log(p);
    }
    process.exit(0);
  }
  const explicit = Boolean(argVal('--base') || argVal('--head'));
  if (decideContext(process.env, explicit) === 'skip') {
    console.log(`check-main-only-paths: not run on ${process.env.GITHUB_EVENT_NAME} (PR-side gate; the queue and main carry the regen's own commits).`);
    process.exit(0);
  }
  const baseRef = argVal('--base') || `origin/${process.env.GITHUB_BASE_REF || 'main'}`;
  const headRef = argVal('--head') || 'HEAD';
  const got = collectChanges(baseRef, headRef, sets);
  if (got.error) { console.error(`✗ check-main-only-paths: ${got.error}. Failing closed.`); process.exit(1); }
  const refused = refusals(got.changes, sets);
  if (argv.includes('--json')) console.log(JSON.stringify({ base: baseRef, head: headRef, merge_base: got.mb, changed: got.changes.length, refused }));
  if (refused.length) {
    console.error(`✗ check-main-only-paths FAILED: ${refused.length} main-only path(s) in ${baseRef}...${headRef} (merge-base ${got.mb.slice(0, 12)}):`);
    for (const r of refused) console.error(`  • ${r.path} — ${r.why}\n      ${r.hint || REFUSAL_HINT(r.path)}`);
    console.error('  derived-artifacts-regen.yml is the single writer for these on main (SO #35, scripts/derived-artifacts.mjs COVERED).');
    process.exit(1);
  }
  console.log(`✓ check-main-only-paths clean: ${got.changes.length} changed path(s) in ${baseRef}...${headRef}, none main-only (${sets.whole.size} whole-file + ${sets.sentinel.size} sentinel-page paths from derived-artifacts.mjs).`);
}
