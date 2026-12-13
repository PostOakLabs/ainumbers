#!/usr/bin/env node
/**
 * scripts/gen-proof-links.mjs — PROOFLINKS-GEN-1 / Anchor Wave C (2026-11-13).
 *
 * WHY: the ~640 node pages publish a kernel-digest meta in <head> and a link to
 * fv-explainer.html and verify.html in the footer, but no reader-facing,
 * restartable inventory of the verification artifacts that actually exist for
 * that node. A reader cannot tell a proven node from a deferred one without
 * reading the graph index, and the estate has no single generated surface that
 * carries the anchor deep link. Before this script there was no writer for that
 * block, so any hand-authored copy would drift the moment a kernel moved.
 *
 * HOW: one pure function of the committed tree (the node's shard, filesystem
 * existence checks, and the kernel digest recomputed from kernel bytes via
 * _buildid.mjs sourceDigest(), never read from the page, SO #34) writes a
 * <details> block between <!--PROOF-LINKS--> sentinels in the page body,
 * immediately above the footer and outside the footer regex. BLOCKS ARE NOT
 * COMMITTED BY A PR: the single writer is derived-artifacts-regen.yml on main
 * (SO #35), which is why scripts/derived-artifacts.mjs declares this entry as
 * advisory on a PR and blocking on main / merge_group, like node-page-footers.
 *
 * Exit codes: the write run exits 0 even on a page it cannot fill (it prints
 * the reason), so one odd page never stops main's regen pass. --check is the
 * alarm: exit 1 on any drifted block or any relative href that does not resolve.
 *
 * PROOFLINKS-TOOLS-1 (2026-11-29) extends the same writer to the tool pages:
 * a generated map (scripts/tool-node-map.json, derived from chaingraph.json
 * plus manifests/, also written here and freshness-checked by --check) decides
 * which tool page carries the full block: a page maps to a node ONLY through
 * the node's url pathname (https://ainumbers.co/tools/<stem>.html) or through
 * its manifest tool_id equal to a live node tool_id. Tool numbers do NOT map
 * to node numbers (tools/152 is a BaaS comparator, art-152 an MCP task
 * validator), so an unmapped page gets ONE generic row to
 * ../chaingraph/verify.html instead of a full block, and the copy promises
 * only what exists. Hrefs are emitted with the ../chaingraph/ prefix; hrefs
 * that are already repo-root relative (../fv-status/, ../fv-explainer.html,
 * ../registry/) work unchanged from tools/ because both directories sit one
 * level below the repo root. Tool pages without a <footer> (today only the
 * embedded kernel-vm widget) are not writable by construction and stay out of
 * the owned set; --check reports them informationally.
 *
 * Usage:
 *   node scripts/gen-proof-links.mjs             # write every drifted block + the tool-node map (main-side regen)
 *   node scripts/gen-proof-links.mjs --check     # exit 1 on drift, a stale map, or a dead relative href
 *   node scripts/gen-proof-links.mjs --only <id>[,<id>] # write just those pages, node id or tool stem (pr-autofix.yml; PR-AUTOFIX-PROOFLINKS-DERIVABLE-1; map is left alone)
 *   node scripts/gen-proof-links.mjs --paths     # print the NODE page list this writer owns
 *   node scripts/gen-proof-links.mjs --selftest  # RED on a mutated scratch page, GREEN after a write (node + mapped + unmapped tool fixtures)
 *
 * Zero-dependency: node builtins only (STANDING ORDER #10). Deterministic: the
 * output is a pure function of the committed tree, no wall clock and no network.
 */
import { readdirSync, readFileSync, writeFileSync, copyFileSync, mkdtempSync, mkdirSync, rmSync, existsSync } from 'node:fs';
import { resolve, dirname, join } from 'node:path';
import { tmpdir } from 'node:os';
import { fileURLToPath, pathToFileURL } from 'node:url';

const REPO = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const CG = resolve(REPO, 'chaingraph');
const KDIR = resolve(CG, 'kernels');
const FIXDIR = resolve(KDIR, 'fixtures');
const PTDIR = resolve(KDIR, '__proptests__');
const RECDIR = resolve(FIXDIR, 'compute-proof');
const SHARD_REL = 'graph/nodes';
const SHARDDIR = resolve(CG, SHARD_REL);
const GRAPH = resolve(CG, 'chaingraph.json');
const MANIFESTS = resolve(REPO, 'manifests');
const TOOLS = resolve(REPO, 'tools');
const MAPREL = 'scripts/tool-node-map.json';
const MAP_PATH = resolve(REPO, MAPREL);
const TOOL_BASE = '../chaingraph/';
const FVPILOT = resolve(CG, 'fv-pilot');
const FVSTATUS = resolve(REPO, 'fv-status');
const REGISTRY = resolve(REPO, 'registry', 'kernel');

const START = '<!--PROOF-LINKS-->';
const END = '<!--/PROOF-LINKS-->';
const ANCHOR_BASE = 'https://anchor.ainumbers.co/?hash=';

/** Repo-relative paths this writer may write; derived-artifacts.mjs declares
 *  exactly this list as the entry's `writes` and `artifacts`. The set is the
 *  node shards intersected with the top-level node pages (642 art pages plus
 *  the non-art node pages), computed from the directory so a node page added
 *  later joins the set, and kept free of any chaingraph.json import at load
 *  time so the assembler can import derived-artifacts.mjs. */
export function proofLinkPages() {
  if (!existsSync(SHARDDIR) || !existsSync(CG)) return [];
  const pages = new Set(readdirSync(CG).filter((f) => f.endsWith('.html')));
  return readdirSync(SHARDDIR)
    .filter((f) => f.endsWith('.json'))
    .map((f) => f.slice(0, -'.json'.length))
    .filter((id) => pages.has(`${id}.html`))
    .sort()
    .map((id) => `chaingraph/${id}.html`);
}

/** PROOFLINKS-TOOLS-1: repo-relative paths of the tool pages this writer owns.
 *  The set is tools/*.html MINUS pages without a <footer>: withBlock refuses to
 *  place a block in <head>, so a footer-less page (measured 2026-11-29: only the
 *  embedded kernel-vm widget) is not writable by construction and stays out of
 *  the owned set; footerlessToolPages() reports the complement. Memoized: it
 *  reads every page a single time, and derived-artifacts.mjs consumes the list at import time, so it
 *  must stay free of any chaingraph.json read (see proofLinkPages above). */
let toolPagesCache = null;
export function toolLinkPages() {
  if (toolPagesCache) return toolPagesCache;
  if (!existsSync(TOOLS)) { toolPagesCache = []; return toolPagesCache; }
  toolPagesCache = readdirSync(TOOLS)
    .filter((f) => f.endsWith('.html'))
    .filter((f) => /<footer\b/i.test(readFileSync(resolve(TOOLS, f), 'utf8')))
    .sort()
    .map((f) => `tools/${f}`);
  return toolPagesCache;
}

/** The complement of toolLinkPages() inside tools/*.html: published tool pages
 *  this writer cannot own because no block can be placed without a <footer>. */
export function footerlessToolPages() {
  if (!existsSync(TOOLS)) return [];
  return readdirSync(TOOLS)
    .filter((f) => f.endsWith('.html'))
    .filter((f) => !/<footer\b/i.test(readFileSync(resolve(TOOLS, f), 'utf8')))
    .sort()
    .map((f) => `tools/${f}`);
}

/** PROOFLINKS-TOOLS-1: the generated tool-page -> node map, written to
 *  scripts/tool-node-map.json on the regen path and freshness-checked by
 *  --check. A tool page resolves to a node through exactly two authoritative
 *  channels, in this precedence:
 *  1. node-url - the node's url pathname names the page
 *     (https://ainumbers.co/tools/<stem>.html);
 *  2. manifest-tool-id - the page's manifest stem declares a tool_id equal to a
 *     live node tool_id (the manifest stem itself is NOT the tool_id: e.g.
 *     01-a2a-fee-route-optimizer.manifest.json declares tool_id
 *     a2a-fee-calculator, so keying on stems would misresolve).
 *  Everything else (page numbers, title similarity, existing page links) is
 *  NOT authoritative: tool numbers do not map to node numbers. An unmapped
 *  page gets the generic verify row, and the block copy promises only what
 *  exists. Pure function of chaingraph.json + manifests/: sorted keys, no wall
 *  clock, deterministic bytes for the freshness gate. Called from the run path,
 *  never at module import time (the assembler imports this file through
 *  derived-artifacts.mjs). */
export function buildToolNodeMap() {
  const g = readJson(GRAPH);
  const nodes = g && Array.isArray(g.nodes) ? g.nodes : [];
  const liveToolIds = new Set();
  for (const n of nodes) if (n && typeof n.tool_id === 'string') liveToolIds.add(n.tool_id);
  const mapped = new Map();
  for (const n of nodes) {
    const u = n && typeof n.url === 'string' ? n.url : null;
    if (!u) continue;
    const m = u.match(/^https?:\/\/[^/]+\/tools\/([^/?#]+)\.html$/);
    if (!m || !existsSync(resolve(TOOLS, `${m[1]}.html`))) continue;
    if (!mapped.has(m[1])) mapped.set(m[1], { node: n.tool_id, via: 'node-url' });
  }
  if (existsSync(MANIFESTS)) {
    for (const f of readdirSync(MANIFESTS)) {
      if (!f.endsWith('.manifest.json') || f.includes('DELETE ME')) continue;
      const stem = f.slice(0, -'.manifest.json'.length);
      if (mapped.has(stem) || !existsSync(resolve(TOOLS, `${stem}.html`))) continue;
      const mf = readJson(resolve(MANIFESTS, f));
      if (!mf || typeof mf.tool_id !== 'string' || !liveToolIds.has(mf.tool_id)) continue;
      mapped.set(stem, { node: mf.tool_id, via: 'manifest-tool-id' });
    }
  }
  const sorted = {};
  for (const k of [...mapped.keys()].sort()) sorted[k] = mapped.get(k);
  return {
    generatedBy: 'scripts/gen-proof-links.mjs (PROOFLINKS-TOOLS-1)',
    rule: 'a tool page maps to a node through the node url pathname tools/<stem>.html, or through its manifest tool_id equal to a live node tool_id; unmapped pages carry the generic chaingraph/verify.html row',
    mapped: sorted,
  };
}

/** The map's canonical byte form: JSON, two-space indent, trailing newline. */
export function toolNodeMapJson() {
  return `${JSON.stringify(buildToolNodeMap(), null, 2)}\n`;
}

/** The generic one-row block for tool pages no node resolves to. Copy promises
 *  only what exists (no per-page coverage claim) and passes the copy-hallmarks
 *  gate (no em-dashes, no build codes). */
function genericBlock() {
  return [
    START,
    '<details class="proof-links">',
    '  <summary>Verification artifacts</summary>',
    '  <ul>',
    `  <li>Verification status: <a href="${TOOL_BASE}verify.html">chaingraph/verify.html</a></li>`,
    '  </ul>',
    '</details>',
    END,
  ].join('\n');
}

function toolIdOf(pageRel) {
  const f = pageRel.slice(pageRel.lastIndexOf('/') + 1);
  return f.endsWith('.html') ? f.slice(0, -'.html'.length) : f;
}

function readJson(p) {
  try { return JSON.parse(readFileSync(p, 'utf8')); } catch { return null; }
}

function escapeHtml(s) {
  return String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
}

/** The assembled graph is read LAZILY (never at import time) for the one field
 *  the shard itself does not carry: compute_proof_ready. Shards hold the inline
 *  compute_proof; the assembler adds the §18 readiness verdict, so this entry
 *  is declared after node-page-footers (itself after chaingraph-assemble). */
let graphNodes = null;
function graphNode(toolId) {
  if (graphNodes === null) {
    graphNodes = new Map();
    const g = readJson(GRAPH);
    if (g && Array.isArray(g.nodes)) {
      for (const n of g.nodes) {
        if (n && typeof n.tool_id === 'string') graphNodes.set(n.tool_id, n);
      }
    }
  }
  return graphNodes.get(toolId) || null;
}

/** A row is either a static relative link or plain "not published" text. Only
 *  relative hrefs are emitted for files, so --check can resolve every one.
 *  `base` prefixes chaingraph-relative hrefs for tool pages ('../chaingraph/');
 *  hrefs that already start with ../ are repo-root relative and work unchanged
 *  from tools/ (both directories sit one level below the repo root). */
function fileRow(label, relFromChaingraph, text, base = '') {
  if (relFromChaingraph && existsSync(resolve(CG, relFromChaingraph))) {
    const href = relFromChaingraph.startsWith('../') ? relFromChaingraph : base + relFromChaingraph;
    return `  <li>${label}: <a href="${escapeHtml(href)}">${escapeHtml(text || relFromChaingraph)}</a></li>`;
  }
  return `  <li>${label}: not published</li>`;
}

function textRow(label, text) {
  return `  <li>${label}: ${escapeHtml(text)}</li>`;
}

/** The fv-status surface is keyed by spec digest and carries a kernel_ids list.
 *  Link the records that enrol this node; never a dead link when none do. */
function fvStatusRows(toolId, base = '') {
  if (!existsSync(FVSTATUS)) return [fileRow('Formal verification status', null, null, base)];
  const hits = readdirSync(FVSTATUS)
    .filter((f) => f.endsWith('.json'))
    .map((f) => ({ f, rec: readJson(join(FVSTATUS, f)) }))
    .filter((x) => x.rec && Array.isArray(x.rec.kernel_ids) && x.rec.kernel_ids.includes(toolId))
    .sort((a, b) => a.f.localeCompare(b.f));
  if (!hits.length) return [fileRow('Formal verification status', null, null, base)];
  return hits.map((x) => fileRow('Formal verification status', `../fv-status/${x.f}`, x.rec.spec_version || x.f, base));
}

/** The block is a pure function of the tree. sourceDigest() and
 *  classifyPilotStatus() are imported lazily so importing this module (which
 *  derived-artifacts.mjs does) never touches WebCrypto at load time.
 *  `base` is the href prefix for chaingraph-relative links ('' on node pages,
 *  '../chaingraph/' on tool pages). `toolId` is always the NODE id: a tool
 *  page passes the node its map entry resolved to. */
async function buildBlock(toolId, base = '') {
  const { sourceDigest } = await import(pathToFileURL(resolve(KDIR, '_buildid.mjs')).href);
  const { classifyPilotStatus } = await import(pathToFileURL(resolve(REPO, 'scripts', 'check-fv-pilot-badge.mjs')).href);

  const kernelRel = `kernels/${toolId}.kernel.mjs`;
  const kernelAbs = resolve(CG, kernelRel);
  const digest = existsSync(kernelAbs) ? await sourceDigest(readFileSync(kernelAbs, 'utf8')) : null;
  const digestHex = digest ? digest.replace(/^sha256:/, '') : null;

  const node = graphNode(toolId);
  const nodeProof = node && node.compute_proof;
  const ready = !!(node && node.compute_proof_ready === 'ready');

  const rows = [];
  rows.push(fileRow('Kernel source', existsSync(kernelAbs) ? kernelRel : null, `${toolId}.kernel.mjs`, base));
  rows.push(textRow('Kernel digest', digest || 'not published'));
  rows.push(fileRow('Golden fixtures', `kernels/fixtures/${toolId}.fixtures.json`, 'fixtures', base));
  rows.push(fileRow('Property tests', `kernels/__proptests__/${toolId}.proptest.mjs`, 'proptest', base));

  const standalone = `kernels/fixtures/compute-proof/${toolId}.receipt.json`;
  const shardRel = `${SHARD_REL}/${toolId}.json`;
  const shard = readJson(resolve(CG, shardRel));
  const hasProof = !!(shard && shard.compute_proof && typeof shard.compute_proof === 'object');
  if (existsSync(resolve(CG, standalone))) {
    const rec = readJson(resolve(CG, standalone)) || {};
    const imageId = rec.imageId || (rec.journal && rec.journal.imageId) || (nodeProof && nodeProof.imageId);
    rows.push(fileRow('zk receipt', standalone, imageId || 'receipt', base));
    if (imageId) rows.push(textRow('Receipt image id', imageId));
    rows.push(textRow('Proof status', ready ? 'verified' : 'deferred'));
  } else if (hasProof) {
    const imageId = shard.compute_proof.imageId || (nodeProof && nodeProof.imageId) || '';
    rows.push(fileRow('zk receipt', shardRel, `${toolId}.json`, base));
    if (imageId) rows.push(textRow('Receipt image id', imageId));
    rows.push(textRow('Proof status', ready ? 'verified' : 'deferred'));
  } else {
    rows.push(textRow('zk receipt', 'proof deferred'));
    rows.push(textRow('Proof status', 'deferred'));
  }

  const pilotRel = `fv-pilot/${toolId}.json`;
  const pilotAbs = resolve(CG, pilotRel);
  let pilotRow;
  if (existsSync(pilotAbs)) {
    const rec = readJson(pilotAbs);
    const kernelSource = existsSync(kernelAbs) ? readFileSync(kernelAbs, 'utf8') : null;
    const status = rec ? await classifyPilotStatus(rec, kernelSource, sourceDigest) : null;
    pilotRow = status && status.badge
      ? fileRow('Formal verification tier', pilotRel, `class ${status.class}: ${status.label}`, base)
      : fileRow('Formal verification tier', null, null, base);
  } else {
    pilotRow = fileRow('Formal verification tier', null, null, base);
  }
  rows.push(pilotRow);
  rows.push(...fvStatusRows(toolId, base));
  rows.push(fileRow('Formal verification explainer', '../fv-explainer.html', 'fv-explainer.html', base));
  rows.push(textRow('Formal verification source', 'formal proof not published'));

  if (digestHex) rows.push(fileRow('On-chain registry record', `../registry/kernel/${digestHex}.json`, digestHex, base));

  const manifest = readJson(resolve(MANIFESTS, `${toolId}.manifest.json`));
  const fixtures = readJson(resolve(FIXDIR, `${toolId}.fixtures.json`));
  const firstVector = fixtures && Array.isArray(fixtures.vectors) ? fixtures.vectors[0] : null;
  const exampleHash = (manifest && typeof manifest.example_execution_hash === 'string' && manifest.example_execution_hash)
    || (firstVector && typeof firstVector.golden_hash === 'string' ? firstVector.golden_hash : null);
  // Visible labels stay free of the anchoring vocabulary: ANCHOR-WORDING-GATE-1
  // checks "immutable"/"trustless" on ANY page whose visible text says "anchor",
  // and two node pages already use "immutable" in unrelated copy. The deep link
  // and the explainer href are the anchor artifacts; the labels need not repeat
  // the word, and no baseline may be raised to absorb the collateral hit.
  if (exampleHash) {
    rows.push(`  <li>Timestamp record: <a href="${ANCHOR_BASE}${encodeURIComponent(exampleHash)}">record this example execution hash</a></li>`);
  } else {
    rows.push(textRow('Timestamp record', 'no example execution hash published'));
  }
  rows.push(fileRow('Timestamp explainer', 'anchors-explainer.html', 'timestamp explainer', base));

  return [
    START,
    '<details class="proof-links">',
    '  <summary>Verification artifacts</summary>',
    '  <ul>',
    ...rows,
    '  </ul>',
    '</details>',
    END,
  ].join('\n');
}

function blockSpan(html) {
  const a = html.indexOf(START);
  if (a === -1) return null;
  const b = html.indexOf(END, a);
  if (b === -1) return null;
  return [a, b + END.length];
}

/** True when the page carries a sentinel pair with nothing but whitespace between. */
function isEmptyPair(html) {
  const span = blockSpan(html);
  if (!span) return false;
  return html.slice(span[0] + START.length, span[1] - END.length).trim() === '';
}

function footerOffset(html) {
  return html.search(/<footer\b[^>]*>/i);
}

/** Insert or replace the block immediately above the <footer>, never in <head>. */
function withBlock(html, block) {
  const span = blockSpan(html);
  if (span) return html.slice(0, span[0]) + block + html.slice(span[1]);
  const f = footerOffset(html);
  if (f === -1) throw new Error('no <footer> found: refusing to place the block in <head>');
  const before = html.slice(0, f);
  const sep = before.endsWith('\n') ? '' : '\n';
  return before + sep + block + '\n' + html.slice(f);
}

/** Relative hrefs emitted by buildBlock must resolve; the external anchor link
 *  is a plain URL and is deliberately exempt. `hrefRoot` is the directory the
 *  page lives in (CG for chaingraph pages, REPO for tool pages: a tool page's
 *  ../chaingraph/ and ../fv-status/ hrefs both resolve from the repo root). */
function checkHrefs(block, pageId, hrefRoot = CG) {
  const bad = [];
  for (const m of block.matchAll(/href="([^"]+)"/g)) {
    const href = m[1];
    if (/^https?:\/\//.test(href)) continue;
    if (!existsSync(resolve(hrefRoot, href))) bad.push(`${pageId}: dead href ${href}`);
  }
  return bad;
}

/** One write/check pass over `targets` (repo-relative page paths). Exported for
 *  the selftest and probe tooling; `dir` is the tree root the target paths
 *  resolve against (a scratch copy mirrors the repo layout in tests). */
export async function run({ apply, dir = REPO, targets }) {
  const changed = [];
  const pending = [];
  const skipped = [];
  const dead = [];
  let map = null;
  const mapFor = () => { if (!map) map = buildToolNodeMap().mapped; return map; };
  for (const page of targets) {
    const stem = toolIdOf(page);
    const isTool = page.startsWith('tools/');
    const abs = resolve(dir, page);
    if (!existsSync(abs)) { skipped.push(`${page}: page missing in target dir`); continue; }
    let block;
    try {
      if (!isTool) {
        block = await buildBlock(stem);
      } else {
        const entry = mapFor()[stem];
        block = entry ? await buildBlock(entry.node, TOOL_BASE) : genericBlock();
      }
    }
    catch (e) { skipped.push(`${page}: ${e.message}`); continue; }
    // Href roots are the page's OWN directory: chaingraph-relative hrefs and
    // repo-root-relative ../ hrefs both resolve from there, on either kind.
    dead.push(...checkHrefs(block, page, isTool ? TOOLS : CG));
    const before = readFileSync(abs, 'utf8');
    const after = withBlock(before, block);
    if (after !== before) {
      // An empty pair is a new page waiting for its first regen (PROOFLINKS-NEWNODE-1):
      // "to be generated", advisory under --check, not drift. Any non-empty
      // block that differs (wrong content) is still drift.
      if (isEmptyPair(before)) pending.push(page); else changed.push(page);
      if (apply) writeFileSync(abs, after);
    }
  }
  return { changed, pending, skipped, dead, targets: targets.length };
}

async function selftest() {
  const fails = [];
  const sample = proofLinkPages().find((p) => /^chaingraph\/art-\d+/.test(p));
  if (!sample) { console.error('selftest: no art page to sample'); process.exit(2); }
  const tmp = mkdtempSync(join(tmpdir(), 'gen-proof-links-'));
  let mappedStem = null;
  let unmappedStem = null;
  try {
    mkdirSync(join(tmp, 'chaingraph'), { recursive: true });

    // ── node-page controls (PROOFLINKS-GEN-1, semantics unchanged) ──────────
    const fname = toolIdOf(sample) + '.html';
    const src = resolve(CG, fname);
    const dst = join(tmp, 'chaingraph', fname);
    copyFileSync(src, dst);

    // The sample may already carry a block (main's regen wrote it). Strip it on
    // the scratch copy so the write control always has drift to repair, on both
    // a pre-regen PR tree and a post-regen main tree.
    const copied = readFileSync(dst, 'utf8');
    const existing = blockSpan(copied);
    if (existing) writeFileSync(dst, copied.slice(0, existing[0]) + copied.slice(existing[1]));

    const first = await run({ apply: true, dir: tmp, targets: [sample] });
    if (first.changed.length !== 1) fails.push(`write control: expected 1 change, got ${first.changed.length}`);
    if (first.dead.length) fails.push(`GREEN control: dead hrefs: ${first.dead.join('; ')}`);

    const written = readFileSync(dst, 'utf8');
    const span = blockSpan(written);
    if (!span) fails.push('write control: sentinels not present after write');
    const f = footerOffset(written);
    if (!span || f === -1 || !(span[1] <= f)) fails.push('block is not above the footer');

    const green = await run({ apply: false, dir: tmp, targets: [sample] });
    if (green.changed.length !== 0) fails.push(`GREEN control: expected 0 drift, got ${green.changed.length}`);

    const mutated = written.replace('Verification artifacts', 'Verification artifactss');
    if (mutated === written) fails.push('RED control: mutation target not found');
    writeFileSync(dst, mutated);
    const red = await run({ apply: false, dir: tmp, targets: [sample] });
    if (red.changed.length !== 1) fails.push(`RED control: expected 1 drift, got ${red.changed.length}`);

    // PROOFLINKS-NEWNODE-1: an EMPTY sentinel pair is "to be generated"
    // (pending, advisory), never drift; a block with wrong content stays RED.
    writeFileSync(dst, written.slice(0, span[0]) + START + END + written.slice(span[1]));
    const emptyCheck = await run({ apply: false, dir: tmp, targets: [sample] });
    if (emptyCheck.changed.length !== 0) fails.push(`empty pair: counted as drift (${emptyCheck.changed.length}), expected advisory`);
    if (emptyCheck.pending.length !== 1) fails.push(`empty pair: expected 1 pending, got ${emptyCheck.pending.length}`);
    const emptyWrite = await run({ apply: true, dir: tmp, targets: [sample] });
    if (emptyWrite.pending.length !== 1 || readFileSync(dst, 'utf8') !== written) fails.push('empty pair: write did not fill the pair to the generated block');

    writeFileSync(dst, written);
    await run({ apply: true, dir: tmp, targets: [sample] });
    const once = readFileSync(dst, 'utf8');
    await run({ apply: true, dir: tmp, targets: [sample] });
    if (readFileSync(dst, 'utf8') !== once) fails.push('second write was not byte-identical');

    // ── PROOFLINKS-TOOLS-1: the generated map is deterministic ──────────────
    const mapJson = toolNodeMapJson();
    try { JSON.parse(mapJson); } catch { fails.push('map: generated JSON does not parse'); }
    if (toolNodeMapJson() !== mapJson) fails.push('map: not byte-identical between two calls');
    const mappedStems = Object.keys(buildToolNodeMap().mapped);
    const mappedSet = new Set(mappedStems);

    // ── mapped tool page: the full block with ../chaingraph/ hrefs ──────────
    mappedStem = mappedStems
      .find((s) => { const p = resolve(TOOLS, `${s}.html`); return existsSync(p) && /<footer\b/i.test(readFileSync(p, 'utf8')); });
    if (!mappedStem) {
      fails.push('tool fixtures: no mapped tool page with a <footer> to sample');
    } else {
      mkdirSync(join(tmp, 'tools'), { recursive: true });
      const mrel = `tools/${mappedStem}.html`;
      const mdst = join(tmp, 'tools', `${mappedStem}.html`);
      copyFileSync(resolve(TOOLS, `${mappedStem}.html`), mdst);
      const mcopied = readFileSync(mdst, 'utf8');
      const mexisting = blockSpan(mcopied);
      if (mexisting) writeFileSync(mdst, mcopied.slice(0, mexisting[0]) + mcopied.slice(mexisting[1]));

      const mfirst = await run({ apply: true, dir: tmp, targets: [mrel] });
      if (mfirst.changed.length !== 1) fails.push(`tool mapped write control: expected 1 change, got ${mfirst.changed.length}`);
      if (mfirst.dead.length) fails.push(`tool mapped GREEN control: dead hrefs: ${mfirst.dead.join('; ')}`);

      const mwritten = readFileSync(mdst, 'utf8');
      const mspan = blockSpan(mwritten);
      if (!mspan) fails.push('tool mapped write control: sentinels not present after write');
      const mf = footerOffset(mwritten);
      if (!mspan || mf === -1 || !(mspan[1] <= mf)) fails.push('tool mapped block is not above the footer');
      const mblock = mspan ? mwritten.slice(mspan[0], mspan[1]) : '';
      if (!mblock.includes(TOOL_BASE)) fails.push('tool mapped block: no ../chaingraph/ href present');
      if (/href="(?!https?:|\.\.\/)[^"]+"/.test(mblock)) fails.push('tool mapped block: an href is neither external nor repo-root relative');

      const mgreen = await run({ apply: false, dir: tmp, targets: [mrel] });
      if (mgreen.changed.length !== 0) fails.push(`tool mapped GREEN control: expected 0 drift, got ${mgreen.changed.length}`);

      const mmutated = mwritten.replace('Verification artifacts', 'Verification artifactss');
      if (mmutated === mwritten) fails.push('tool mapped RED control: mutation target not found');
      writeFileSync(mdst, mmutated);
      const mred = await run({ apply: false, dir: tmp, targets: [mrel] });
      if (mred.changed.length !== 1) fails.push(`tool mapped RED control: expected 1 drift, got ${mred.changed.length}`);

      writeFileSync(mdst, mwritten);
      await run({ apply: true, dir: tmp, targets: [mrel] });
      if (readFileSync(mdst, 'utf8') !== mwritten) fails.push('tool mapped: second write was not byte-identical');

      // Same-stem isolation: several mapped stems exist in BOTH trees (e.g.
      // chaingraph/503-*.html and tools/503-*.html). A tools/ target must never
      // write the chaingraph twin and vice versa.
      if (proofLinkPages().includes(`chaingraph/${mappedStem}.html`)) {
        const tdst = join(tmp, 'chaingraph', `${mappedStem}.html`);
        copyFileSync(resolve(CG, `${mappedStem}.html`), tdst);
        const twinBefore = readFileSync(tdst, 'utf8');
        writeFileSync(mdst, mwritten.replace('Verification artifacts', 'Verification artifactss'));
        await run({ apply: true, dir: tmp, targets: [mrel] });
        if (readFileSync(tdst, 'utf8') !== twinBefore) fails.push('same-stem isolation: a tools/ target wrote the chaingraph twin');
      }
    }

    // ── unmapped tool page: exactly ONE generic verify row ──────────────────
    const prefer = '01-a2a-fee-route-optimizer';
    const unmappedStems = toolLinkPages().map((p) => toolIdOf(p)).filter((s) => !mappedSet.has(s));
    unmappedStem = unmappedStems.includes(prefer) ? prefer : unmappedStems[0];
    if (!unmappedStem) {
      fails.push('tool fixtures: no unmapped tool page to sample');
    } else {
      mkdirSync(join(tmp, 'tools'), { recursive: true });
      const urel = `tools/${unmappedStem}.html`;
      const udst = join(tmp, 'tools', `${unmappedStem}.html`);
      copyFileSync(resolve(TOOLS, `${unmappedStem}.html`), udst);
      const ucopied = readFileSync(udst, 'utf8');
      const uexisting = blockSpan(ucopied);
      if (uexisting) writeFileSync(udst, ucopied.slice(0, uexisting[0]) + ucopied.slice(uexisting[1]));

      const ufirst = await run({ apply: true, dir: tmp, targets: [urel] });
      if (ufirst.changed.length !== 1) fails.push(`tool generic write control: expected 1 change, got ${ufirst.changed.length}`);
      if (ufirst.dead.length) fails.push(`tool generic GREEN control: dead hrefs: ${ufirst.dead.join('; ')}`);

      const uwritten = readFileSync(udst, 'utf8');
      const uspan = blockSpan(uwritten);
      if (!uspan) fails.push('tool generic write control: sentinels not present after write');
      const ublock = uspan ? uwritten.slice(uspan[0], uspan[1]) : '';
      const ulis = ublock.match(/<li>/g) || [];
      if (ulis.length !== 1) fails.push(`tool generic block: expected exactly 1 row, got ${ulis.length}`);
      if (!ublock.includes(`<a href="${TOOL_BASE}verify.html">`)) fails.push('tool generic block: verify.html row missing');

      const ugreen = await run({ apply: false, dir: tmp, targets: [urel] });
      if (ugreen.changed.length !== 0) fails.push(`tool generic GREEN control: expected 0 drift, got ${ugreen.changed.length}`);

      const umutated = uwritten.replace('chaingraph/verify.html', 'chaingraph/verify.htmll');
      if (umutated === uwritten) fails.push('tool generic RED control: mutation target not found');
      writeFileSync(udst, umutated);
      const ured = await run({ apply: false, dir: tmp, targets: [urel] });
      if (ured.changed.length !== 1) fails.push(`tool generic RED control: expected 1 drift, got ${ured.changed.length}`);
    }

    // ── shared node controls (unchanged) ─────────────────────────────────────
    // --only parsing: comma list, repeats and the = form all collapse to ids.
    const parsed = parseOnly(['--only', 'a,b', '--only=c', '--only', 'd']).join(',');
    if (parsed !== 'a,b,c,d') fails.push(`--only parse: expected a,b,c,d got ${parsed}`);

    // Stale-digest control: a block naming a wrong digest (main's block after a
    // sync) is rewritten to the page's own kernel digest.
    const goodDigest = (once.match(/Kernel digest: (sha256:[0-9a-f]{64})/) || [])[1];
    if (!goodDigest) fails.push('stale control: no kernel digest line in generated block');
    else {
      // Mutate only inside the block: the page head carries the same digest meta.
      const bs = blockSpan(once);
      const stale = once.slice(0, bs[0]) + once.slice(bs[0], bs[1]).split(goodDigest.replace('sha256:', '')).join('0'.repeat(64)) + once.slice(bs[1]);
      writeFileSync(dst, stale);
      const rs = await run({ apply: true, dir: tmp, targets: [sample] });
      if (rs.changed.length !== 1) fails.push(`stale control: expected 1 rewrite, got ${rs.changed.length}`);
      if (readFileSync(dst, 'utf8') !== once) fails.push('stale control: block not restored to the own-kernel digest');
    }

    // --only scoping: run() over one target leaves a second page untouched.
    const other = proofLinkPages().find((p) => p !== sample && /^chaingraph\/art-\d+/.test(p));
    if (other) {
      const oname = toolIdOf(other) + '.html';
      const odst = join(tmp, 'chaingraph', oname);
      copyFileSync(resolve(CG, oname), odst);
      const ob = readFileSync(odst, 'utf8');
      const os = blockSpan(ob);
      if (os) writeFileSync(odst, ob.slice(0, os[0]) + ob.slice(os[1]));
      const beforeOther = readFileSync(odst, 'utf8');
      writeFileSync(dst, once.replace('Verification artifacts', 'Verification artifactss'));
      const one = await run({ apply: true, dir: tmp, targets: [sample] });
      if (one.changed.length !== 1 || readFileSync(odst, 'utf8') !== beforeOther) fails.push('--only scope: a page outside the target set was written');
    }
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
  if (fails.length) {
    console.error(`✗ gen-proof-links selftest FAILED on ${sample}:`);
    fails.forEach((x) => console.error('    ' + x));
    process.exit(1);
  }
  console.log(`✓ gen-proof-links selftest: node block above the footer, mapped tool page gets the ../chaingraph/ block, unmapped page gets the one generic verify row, GREEN controls 0 drift, mutated blocks RED, relative hrefs resolve, second writes byte-identical (samples ${sample}, tools/${mappedStem}.html, tools/${unmappedStem}.html).`);
}

/** --only <id>[,<id>...] (repeatable, also --only=<ids>): the node ids to limit to. */
export function parseOnly(args) {
  const ids = [];
  for (let i = 0; i < args.length; i++) {
    let v = null;
    if (args[i] === '--only') v = args[++i] || '';
    else if (args[i].startsWith('--only=')) v = args[i].slice('--only='.length);
    if (v !== null) ids.push(...v.split(',').map((s) => s.trim()).filter(Boolean));
  }
  return ids;
}

async function main() {
  const args = process.argv.slice(2);
  if (args.includes('--paths')) { proofLinkPages().forEach((p) => console.log(p)); return; }
  if (args.includes('--selftest')) { await selftest(); return; }

  const check = args.includes('--check');
  let targets = [...proofLinkPages(), ...toolLinkPages()];
  const only = parseOnly(args);
  if (args.some((a) => a === '--only' || a.startsWith('--only=')) && !only.length) {
    console.error('gen-proof-links: --only needs at least one node id or tool page stem');
    process.exit(2);
  }
  if (only.length) {
    const want = new Set(only);
    const have = new Set(targets.map(toolIdOf));
    for (const id of only) if (!have.has(id)) console.log(`gen-proof-links: --only ${id}: not a page this writer owns, skipped`);
    targets = targets.filter((p) => want.has(toolIdOf(p)));
  }
  const result = await run({ apply: !check, targets });

  // The generated tool-node map (PROOFLINKS-TOOLS-1). --check compares bytes;
  // a full write run refreshes it on disk. A --only run leaves it alone: the
  // pr-autofix path stages narrow page fixes, the map belongs to main's regen.
  const expectedMap = toolNodeMapJson();
  const onDiskMap = existsSync(MAP_PATH) ? readFileSync(MAP_PATH, 'utf8') : null;
  const mapStale = onDiskMap !== expectedMap;
  let mapWritten = false;
  if (!check && !only.length && mapStale) {
    writeFileSync(MAP_PATH, expectedMap);
    mapWritten = true;
  }

  if (check) {
    const problems = [];
    if (mapStale) problems.push(`${MAPREL} is stale or missing: regenerate with node scripts/gen-proof-links.mjs`);
    const nodeChanged = result.changed.filter((p) => !p.startsWith('tools/'));
    const toolChanged = result.changed.filter((p) => p.startsWith('tools/'));
    if (nodeChanged.length) problems.push(`${nodeChanged.length} node page(s) differ from the generator: ${nodeChanged.slice(0, 12).join(', ')}${nodeChanged.length > 12 ? ', …' : ''}`);
    if (toolChanged.length) problems.push(`${toolChanged.length} tool page(s) differ from the generator: ${toolChanged.slice(0, 12).join(', ')}${toolChanged.length > 12 ? ', …' : ''}`);
    if (result.dead.length) problems.push(`${result.dead.length} dead relative href(s): ${result.dead.slice(0, 12).join('; ')}`);
    if (result.skipped.length) problems.push(`${result.skipped.length} page(s) skipped: ${result.skipped.slice(0, 12).join('; ')}`);
    if (problems.length) {
      console.error('✗ proof-links are stale (PROOFLINKS-GEN-1 / PROOFLINKS-TOOLS-1). Main-side single writer: node scripts/gen-proof-links.mjs');
      problems.forEach((p) => console.error('    ' + p));
      process.exit(1);
    }
    if (result.pending.length) console.log(`advisory: ${result.pending.length} page(s) carry an empty proof-links pair, to be generated by the next main-side regen: ${result.pending.slice(0, 12).join(', ')}${result.pending.length > 12 ? ', …' : ''}`);
    console.log(`✓ proof links fresh: ${result.targets} page(s) (${proofLinkPages().length} node, ${toolLinkPages().length} tool) match the generator; ${MAPREL} fresh.`);
    return;
  }
  const mappedCount = Object.keys(buildToolNodeMap().mapped).length;
  const nodeChanged = result.changed.filter((p) => !p.startsWith('tools/'));
  const toolChanged = result.changed.filter((p) => p.startsWith('tools/'));
  console.log(`gen-proof-links: wrote ${nodeChanged.length} of ${proofLinkPages().length} node page(s)${nodeChanged.length ? ': ' + nodeChanged.slice(0, 12).join(', ') + (nodeChanged.length > 12 ? ', …' : '') : ''}.`);
  console.log(`gen-proof-links: wrote ${toolChanged.length} of ${toolLinkPages().length} tool page(s) (${mappedCount} mapped get the full block, ${toolLinkPages().length - mappedCount} get the generic verify row)${toolChanged.length ? ': ' + toolChanged.slice(0, 12).join(', ') + (toolChanged.length > 12 ? ', …' : '') : ''}.`);
  if (mapWritten) console.log(`gen-proof-links: ${MAPREL} regenerated.`);
  if (result.dead.length) console.log(`gen-proof-links: ${result.dead.length} dead relative href(s) in generated blocks: ${result.dead.slice(0, 12).join('; ')}`);
  if (result.skipped.length) console.log(`gen-proof-links: skipped ${result.skipped.length}: ${result.skipped.slice(0, 12).join('; ')}`);
  const footerless = footerlessToolPages();
  if (footerless.length) console.log(`gen-proof-links: ${footerless.length} tool page(s) without a <footer> are not writable (the block refuses <head> placement): ${footerless.slice(0, 12).join(', ')}`);
}

const IS_CLI = process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href;
if (IS_CLI) main().catch((e) => { console.error(`gen-proof-links: ${e.stack || e.message}`); process.exit(1); });
