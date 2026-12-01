#!/usr/bin/env node
/**
 * scripts/check-hub-autosweep.mjs — HUB-AUTOSWEEP-GATE-1 (2026-11-30).
 *
 * THE RULE (Tim, 2026-11-27): once 2+ workflows in a category exist they get a
 * guides hub, and every later workflow in that category is swept into it.
 * Design: research/HUB-AUTOSWEEP-SCOPING-2026-11-27.md §2 (workspace root).
 *
 * UNIVERSE: every LIVE node of the assembled graph, any url shape (the HUB-GEN-1
 * `/chaingraph/art-` filter is deliberately NOT repeated). Liveness is
 * scripts/_node-status.mjs; topic slugs are scripts/_hub-categories.mjs
 * resolveNodeHubs() (per-node "hubs" > cluster "hub" > unresolved; "hubs": []
 * + "hub_exempt" is the explicit opt-out).
 *
 * CHECKS (a failure key is the string in brackets):
 *   (d) [d:<tool_id>]        a live node resolves to >=1 slug or is hub_exempt.
 *   (a) [a:<slug>]           a slug with >=2 resolved live nodes and no
 *                            guides/<slug>-hub.html. Exactly 1 node and no hub
 *                            file is the advisory PENDING-HUB (the "2+" rule).
 *   (b) [b:<tool_id>:<slug>] the hub exists but carries no href to the node's
 *                            own page. PR mode counts the pair satisfied when
 *                            the hub exists (the main-side regen, gen-guides-
 *                            hub-nodes.mjs, sweeps the card in after merge, so
 *                            no PR ever edits a hub page for this). --main mode
 *                            runs AFTER that regen and reads the real hrefs.
 *                            Nodes with no on-site page, or whose page is
 *                            absent on disk, are skipped (the writer skips them
 *                            too, so no card can ever exist for them).
 *
 * GRANDFATHER: scripts/hub-autosweep-grandfather.json freezes the failure keys
 * present when the gate landed. Only NON-grandfathered failures red; a
 * grandfathered key that no longer fails prints STALE-GRANDFATHER (advisory).
 * No PR is ever required to edit that file; a later prune row shrinks it.
 *
 * Usage:
 *   node scripts/check-hub-autosweep.mjs            # PR mode (preflight, CI, pre-push)
 *   node scripts/check-hub-autosweep.mjs --main     # main mode: (b) reads real hrefs
 *   node scripts/check-hub-autosweep.mjs --freeze   # rewrite the grandfather file from
 *                                                   # today's PR-mode failures (one-shot)
 *
 * Exit 0 green, 1 red. Zero-dep, read-only apart from --freeze, never touches
 * the assembled graph.
 */
import { readFileSync, readdirSync, existsSync, writeFileSync } from 'node:fs';
import { resolve, dirname, basename } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { resolveNodeHubs } from './_hub-categories.mjs';
import { isLive, nodePagePath } from './_node-status.mjs';
import { derivedResolve } from './_derived-resolve-lib.mjs';

const REPO = resolve(dirname(fileURLToPath(import.meta.url)), '..');
export const GRANDFATHER_REL = 'scripts/hub-autosweep-grandfather.json';

function hubSlugsOnDisk(repo) {
  const dir = resolve(repo, 'guides');
  if (!existsSync(dir)) return new Set();
  return new Set(readdirSync(dir).filter((f) => /-hub\.html$/.test(f)).map((f) => f.slice(0, -'-hub.html'.length)));
}

/** Set of page basenames a hub html links to (href values, hash/query stripped). */
export function hubLinkedBasenames(html) {
  const out = new Set();
  const re = /href\s*=\s*["']([^"']+)["']/gi;
  let m;
  while ((m = re.exec(html)) !== null) {
    const raw = m[1].split('#')[0].split('?')[0];
    if (raw) out.add(basename(raw));
  }
  return out;
}

export function loadGrandfather(repo = REPO) {
  const p = resolve(repo, GRANDFATHER_REL);
  if (!existsSync(p)) return new Set();
  const doc = JSON.parse(readFileSync(p, 'utf8'));
  return new Set(Array.isArray(doc.entries) ? doc.entries : []);
}

/**
 * Pure evaluation over a repo root. Returns
 * { failures: string[], pending: string[], liveCount }.
 * failures are ALL failures (grandfather is applied by the caller).
 */
export function evaluate({ repo = REPO, main = false } = {}) {
  // DERIVED_ROOT-aware (DERIVED_ROOT_GATES): under the merge_group ephemeral tree the monolith is
  // read from the assembled copy (same pattern as check-reseal-batch.mjs); fixture roots never overlay.
  const graphPath = repo === REPO ? derivedResolve('chaingraph', 'chaingraph.json') : resolve(repo, 'chaingraph', 'chaingraph.json');
  const graph = JSON.parse(readFileSync(graphPath, 'utf8'));
  const live = (Array.isArray(graph?.nodes) ? graph.nodes : []).filter((n) => n && typeof n.tool_id === 'string' && isLive(n));
  const resolved = resolveNodeHubs(repo);
  const hubs = hubSlugsOnDisk(repo);
  const failures = [];
  const pending = [];
  const bySlug = new Map();
  for (const n of live) {
    const r = resolved.get(n.tool_id);
    if (!r || r.source === 'none') { failures.push(`d:${n.tool_id}`); continue; }
    if (r.source === 'exempt') continue;
    for (const slug of r.hubs) {
      if (!bySlug.has(slug)) bySlug.set(slug, []);
      bySlug.get(slug).push(n);
    }
  }
  const linkCache = new Map();
  for (const [slug, nodes] of [...bySlug].sort(([x], [y]) => (x < y ? -1 : 1))) {
    if (!hubs.has(slug)) {
      if (nodes.length >= 2) failures.push(`a:${slug}`);
      else pending.push(`PENDING-HUB ${slug} (${nodes[0].tool_id}: 1 live node, no guides/${slug}-hub.html yet)`);
      continue;
    }
    if (!main) continue; // PR mode: hub exists => the regen sweeps the node in
    if (!linkCache.has(slug)) linkCache.set(slug, hubLinkedBasenames(readFileSync(resolve(repo, 'guides', `${slug}-hub.html`), 'utf8')));
    const linked = linkCache.get(slug);
    for (const n of nodes) {
      const rel = nodePagePath(n);
      if (!rel || !existsSync(resolve(repo, rel))) continue;
      if (!linked.has(basename(rel))) failures.push(`b:${n.tool_id}:${slug}`);
    }
  }
  failures.sort();
  return { failures, pending, liveCount: live.length };
}

/** Apply the grandfather set. */
export function judge(failures, grandfather) {
  const fresh = failures.filter((k) => !grandfather.has(k));
  const failing = new Set(failures);
  const stale = [...grandfather].filter((k) => !failing.has(k)).sort();
  return { fresh, stale, grandfathered: failures.length - fresh.length };
}

function main() {
  const argv = process.argv.slice(2);
  const mainMode = argv.includes('--main');
  if (argv.includes('--freeze')) {
    const { failures } = evaluate({ repo: REPO, main: false });
    const doc = {
      _comment: 'HUB-AUTOSWEEP-GATE-1: failure keys (d:<id>, a:<slug>, b:<id>:<slug>) present when scripts/check-hub-autosweep.mjs landed. Only non-grandfathered failures red; fixed entries print STALE-GRANDFATHER. Never edited by a feature PR; a prune row shrinks it.',
      entries: failures,
    };
    writeFileSync(resolve(REPO, GRANDFATHER_REL), JSON.stringify(doc, null, 2) + '\n');
    console.log(`check-hub-autosweep: froze ${failures.length} entr${failures.length === 1 ? 'y' : 'ies'} into ${GRANDFATHER_REL}`);
    return 0;
  }
  const { failures, pending, liveCount } = evaluate({ repo: REPO, main: mainMode });
  const { fresh, stale, grandfathered } = judge(failures, loadGrandfather(REPO));
  for (const p of pending) console.log(`  advisory ${p}`);
  for (const s of stale) console.log(`  advisory STALE-GRANDFATHER ${s} (no longer failing; a prune row may drop it)`);
  console.log(`check-hub-autosweep [${mainMode ? 'main' : 'PR'} mode]: ${liveCount} live node(s), ${failures.length} failure(s), ${grandfathered} grandfathered, ${fresh.length} new, ${pending.length} PENDING-HUB, ${stale.length} stale grandfather.`);
  if (fresh.length) {
    for (const k of fresh) {
      const [kind, a, b] = k.split(':');
      if (kind === 'd') console.error(`  ✗ ${k}: live node ${a} resolves to no hub slug and has no hub_exempt. Add "hubs": ["<slug>"] (or "hubs": [] + "hub_exempt": "<reason>") to chaingraph/hub-categories/${a}.json.`);
      else if (kind === 'a') console.error(`  ✗ ${k}: 2+ live nodes map to topic "${a}" but guides/${a}-hub.html does not exist. Create the hub page in this PR (prose shell + chrome; the node block is generated on main) or point the nodes at an existing slug.`);
      else console.error(`  ✗ ${k}: guides/${b}-hub.html has no href to node ${a}'s own page after the main regen. Check gen-guides-hub-nodes.mjs skipped it for a reason.`);
    }
    console.error(`✗ check-hub-autosweep: ${fresh.length} non-grandfathered failure(s) (HUB-AUTOSWEEP-GATE-1).`);
    return 1;
  }
  console.log('✓ check-hub-autosweep: no non-grandfathered failures.');
  return 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) process.exit(main());
