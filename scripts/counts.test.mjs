#!/usr/bin/env node
/**
 * scripts/counts.test.mjs — HUB-COUNT-COUNTERS-SSOT-1 fixture proof for the hub card counters
 * in scripts/counts.mjs (countHubTools / countHubNodes / countHubChains /
 * countChainGuideNodes / countChainGuideChains, their pure *In siblings, claimedToolNumeral,
 * deriveHubCounts and hubReportLines).
 *
 * Why the fixtures are INLINE STRINGS and not files: guides/ and chaingraph/ are published
 * directories. A fixture hub dropped there would be a real page — picked up by the sitemap
 * generator, the dead-link gate, the nav-reachability gate and deriveHubCounts's own directory
 * loop. So every rule is proven against the pure html→number functions, and the file-reading
 * wrappers are proven separately by known-answer cases against REAL shipped pages (below),
 * which is also what keeps the two layers from drifting apart.
 *
 * Run: node scripts/counts.test.mjs
 */

import assert from 'assert'
import {
  hubToolsIn, hubNodesIn, hubChainsIn,
  chainGuideNodesIn, chainGuideChainsIn,
  countHubTools, countHubNodes, countHubChains,
  countChainGuideNodes, countChainGuideChains,
  claimedToolNumeral, deriveHubCounts, hubReportLines, repoRoot,
  enrolledLiveKernels, countCatalogEntries,
} from './counts.mjs'
import { resolve, join } from 'path'

let passed = 0
function check(label, actual, expected) {
  assert.deepStrictEqual(actual, expected, `${label}: expected ${JSON.stringify(expected)}, got ${JSON.stringify(actual)}`)
  passed++
}

const page = (body) => `<!DOCTYPE html><html><head><title>t</title></head><body>${body}</body></html>`

// ── 1. a hub with only tool cards ────────────────────────────────────────────
const ONLY_TOOLS = page(`
  <a class="tool-card-link" href="../tools/001-alpha.html">Alpha</a>
  <a class="tool-card-link" href="../tools/002-beta.html">Beta</a>
  <a class="tool-card-link" href="../tools/003-gamma.html">Gamma</a>
`)
check('only tool cards → tools', hubToolsIn(ONLY_TOOLS), 3)
check('only tool cards → nodes', hubNodesIn(ONLY_TOOLS), 0)
check('only tool cards → chains', hubChainsIn(ONLY_TOOLS), 0)

// ── 2. a hub with only node cards ────────────────────────────────────────────
// The noun ruling (RULINGS 2026-09-18T19:2xZ item 4): a ChainGraph node card is NOT a tool, so
// a page of nothing but node cards must measure tools=0 however its own copy reads.
const ONLY_NODES = page(`
  <a class="tool-card" href="../chaingraph/art-288-map-iso20022-to-evm-calldata.html">art-288</a>
  <a class="node-link" href="../chaingraph/art-289-lint-besu-settlement-contract.html">art-289</a>
  <a class="chain-card-link" href="../chaingraph/art-01-ap2-mandate-chain-validator.html">art-01</a>
`)
check('only node cards → tools is ZERO (noun ruling item 4)', hubToolsIn(ONLY_NODES), 0)
check('only node cards → nodes', hubNodesIn(ONLY_NODES), 3)
check('only node cards → chains', hubChainsIn(ONLY_NODES), 0)

// ── 3. a mixed hub: tools + nodes + chain pages, all three families at once ──
// Shape measured on guides/swift-ledger-hub.html and guides/tradetech-hub.html.
const MIXED = page(`
  <a class="tool-card-link" href="../tools/567-chargeback-evidence-bundle-composer.html">tool</a>
  <a class="tool-card" href="../chaingraph/art-385-agent-token-scope-checker.html">node</a>
  <a class="tool-card-link" href="../chaingraph/art-292-attest-settlement-orchestrator.html">node</a>
  <a class="workflow-link" href="../chaingraph/chains/agent-payment-dispute-evidence.html">chain</a>
  <a class="chain-link" href="../chaingraph/chains/intraday-finality-attestation.html">chain</a>
`)
check('mixed hub → tools', hubToolsIn(MIXED), 1)
check('mixed hub → nodes', hubNodesIn(MIXED), 2)
check('mixed hub → chains', hubChainsIn(MIXED), 2)

// ── 4. class="tool-card" markup is counted (plan v2 §3b's markup-zero class) ─
// The shipped rule required exactly class="tool-card-link" and measured 0 on four hubs.
const TOOL_CARD_MARKUP = page(`
  <a class="tool-card" href="../tools/544-vc2-issuance-composer.html">544</a>
  <a class="tool-card" href="../tools/545-sdjwt-disclosure-workbench.html">545</a>
`)
check('class="tool-card" cards count as tools', hubToolsIn(TOOL_CARD_MARKUP), 2)
// Attribute ORDER must not matter (hub pages ship both orders), and a second class token on the
// card must not hide it.
check('href-before-class order', hubToolsIn(page('<a href="../tools/1-a.html" class="tool-card">a</a>')), 1)
check('extra class token on a card', hubToolsIn(page('<a class="tool-card featured" href="../tools/1-a.html">a</a>')), 1)

// ── 5. a ../tools/ link OUTSIDE any card must NOT count ──────────────────────
// Measured twice in plan v2 §3a: payment-scheme-network has 16 raw ../tools/ links but 14 in a
// card; treasury-liquidity 19 raw, 18 in a card.
const NAV_NOISE = page(`
  <nav><a href="../tools/001-alpha.html">All tools</a>
       <a class="nav-link" href="../tools/002-beta.html">Beta</a>
       <a class="related-card" href="../tools.html#cat-29">Related</a></nav>
  <a class="tool-card-link" href="../tools/003-gamma.html">Gamma</a>
`)
check('nav/prose ../tools/ links are not cards', hubToolsIn(NAV_NOISE), 1)
check('related-card is not a tool card', hubToolsIn(page('<a class="related-card" href="../tools/1-a.html">a</a>')), 0)

// ── 6. a duplicate href counts ONCE ──────────────────────────────────────────
const DUPES = page(`
  <a class="tool-card-link" href="../tools/001-alpha.html">hero card</a>
  <a class="tool-card-link" href="../tools/001-alpha.html">same tool, second card</a>
  <a class="tool-card" href="../chaingraph/art-98-mica-casp-fit-diagnostic.html">node</a>
  <a class="node-link" href="../chaingraph/art-98-mica-casp-fit-diagnostic.html">same node</a>
  <a class="workflow-link" href="../chaingraph/chains/mica-fit.html">chain</a>
  <a class="chain-link" href="../chaingraph/chains/mica-fit.html">same chain</a>
`)
check('duplicate tool href counts once', hubToolsIn(DUPES), 1)
check('duplicate node href counts once', hubNodesIn(DUPES), 1)
check('duplicate chain href counts once', hubChainsIn(DUPES), 1)

// ── 7. chaingraph/guide-* rules (plan v2 §3c) ────────────────────────────────
// Hrefs there are relative to chaingraph/ (bare art-…/chains/…), and one class carries both
// families. Multi-token class lists (card flagship / card chain kyb) are real markup and MUST
// be seen — measuring them with an exact class="card" match is what moved two of §3c's rows.
const CHAIN_GUIDE = page(`
  <a class="card" href="art-98-mica-casp-fit-diagnostic.html">art-98</a>
  <a class="card flagship" href="art-100-mica-casp-authorization-readiness.html">art-100</a>
  <a class="card kyb" href="art-268-compute-cdd-ownership-25pct.html">art-268</a>
  <a class="card chain" href="chains/mica-fit.html">chain</a>
  <a class="card chain flagship" href="chains/mica-casp-authorization.html">chain</a>
  <a class="nav-link" href="art-999-not-a-card.html">nav</a>
  <a class="card" href="../guides/mica-crypto-asset-regulation-hub.html">sibling hub</a>
`)
check('chain-guide nodes (multi-token class lists seen)', chainGuideNodesIn(CHAIN_GUIDE), 3)
check('chain-guide chains', chainGuideChainsIn(CHAIN_GUIDE), 2)
check('chain-guide node link outside a card is not counted', chainGuideNodesIn(page('<a class="nav-link" href="art-1-x.html">x</a>')), 0)
check('a sibling-hub href is neither a node nor a chain', chainGuideNodesIn(page('<a class="card" href="../guides/x-hub.html">x</a>')), 0)
// A ChainGraph page with no art number is not a node page. guides/intoto-attestations-hub.html
// ships exactly this shape, and it is why that hub measures 0 in both families.
check('non-art ../chaingraph/ page is not a node', hubNodesIn(page('<a class="tool-card" href="../chaingraph/intoto-layout-composer.html">x</a>')), 0)

// ── 8. claimedToolNumeral — plan v2 §1a's two detector holes must stay closed ─
const meta = (content) => `<html><head><meta name="description" content="${content}"></head><body></body></html>`
check('no description → null', claimedToolNumeral('<html><head></head><body>9 tools</body></html>'), null)
check('description with no claim → null', claimedToolNumeral(meta('Trade finance hub for LC validation.')), null)
check('simple claim', claimedToolNumeral(meta('12 free browser-based DORA compliance tools covering ICT risk.')), 12)
// Hole 1: the shipped detector allows at most THREE filler words, so these two were invisible.
check('four filler words (realtime-payments-ops shape)', claimedToolNumeral(meta('8 free browser-based real-time payments tools for ops teams.')), 8)
check('four filler words (regulatory-compliance-consent shape)', claimedToolNumeral(meta('14 free browser-based regulatory compliance tools.')), 14)
// Hole 2: the shipped detector cannot span an alphanumeric token, so it matched the SUBSTRING
// "11 tools" and reported 11 where the page claims 21.
check('alphanumeric filler token (dlt-tokenization "All 21 Cat-11 tools")', claimedToolNumeral(meta('All 21 Cat-11 tools for tokenization.')), 21)
check('leading numeral wins, not a later one', claimedToolNumeral(meta('7 free tools plus 3 workflows and 12 tools elsewhere.')), 7)
check('thousands separator', claimedToolNumeral(meta('1,185 client-side fintech tools.')), 1185)
check('trailing plus', claimedToolNumeral(meta('590+ browser-based fintech tools.')), 590)
check('singular "tool"', claimedToolNumeral(meta('1 free browser-based tool.')), 1)

// ── 9. known answers against REAL shipped pages (proves the file wrappers, the
//       directory loop, and the aliases — not just the pure functions) ────────
// Every figure below is adjudicated in plan v2 §3a/§3b/§3c. A change to a hub page moves one of
// these, which is the point: the counter is measured against the corpus it will gate.
check('real: credential-workbench-hub tools (§3b, the class-name-only defect)', countHubTools('credential-workbench-hub.html'), 2)
check('real: agent-payment-dispute-evidence-hub tools (§3b: 1 tool …)', countHubTools('agent-payment-dispute-evidence-hub.html'), 1)
check('real: agent-payment-dispute-evidence-hub nodes (§3b: … + 2 nodes; hub has since gained the art-01 card, 3 distinct nodes)', countHubNodes('agent-payment-dispute-evidence-hub.html'), 3)
check('real: swift-ledger-hub nodes (§3b: 5 nodes, count correct)', countHubNodes('swift-ledger-hub.html'), 5)
check('real: swift-ledger-hub chains (§3b: 4 links, its copy says 3)', countHubChains('swift-ledger-hub.html'), 4)
check('real: swift-ledger-hub tools is ZERO (its "5 tools" are nodes)', countHubTools('swift-ledger-hub.html'), 0)
check('real: dora-operational-resilience-hub tools (§3a agree)', countHubTools('dora-operational-resilience-hub.html'), 12)
check('real: payment-scheme-network-hub tools (§3a: 16 raw links, 14 in a card)', countHubTools('payment-scheme-network-hub.html'), 14)
check('real: guide-ai-governance nodes (§3c agree)', countChainGuideNodes('guide-ai-governance.html'), 9)
check('real: guide-ai-governance chains (§3c: 11 card-chain anchors)', countChainGuideChains('guide-ai-governance.html'), 11)
check('real: guide-mortgage-compliance nodes (§3c DISAGREE, claims 6)', countChainGuideNodes('guide-mortgage-compliance.html'), 14)

// ── 10. the directory loop and the five aliases ──────────────────────────────
const hubCounts = deriveHubCounts()
const slugs = Object.keys(hubCounts)
assert.ok(slugs.length > 80, `deriveHubCounts covered only ${slugs.length} hubs — the loop lost a directory`)
passed++
check('loop covers both directories', [
  hubCounts['dora-operational-resilience-hub']?.dir,
  hubCounts['guide-ai-governance']?.dir,
], ['guides', 'chaingraph'])
// Every hub in both published directories is present — the whole point of replacing the five
// hand-named constants. Derived from the same directories, so a hub added tomorrow is covered.
for (const [slug, h] of Object.entries(hubCounts)) {
  assert.ok(Number.isInteger(h.tools) && Number.isInteger(h.nodes) && Number.isInteger(h.chains),
    `${slug}: non-integer count in ${JSON.stringify(h)}`)
  assert.ok(h.claimed === null || Number.isInteger(h.claimed), `${slug}: bad claimed ${h.claimed}`)
}
passed++
// The five shipped sentinel keys are aliases onto the loop, and they are the TOOL count only.
for (const [slug, expectedKey] of [
  ['dora-operational-resilience-hub', 'hubTools.dora'],
  ['fraud-risk-hub', 'hubTools.fraudRisk'],
  ['sme-financial-health-hub', 'hubTools.sme'],
  ['tradetech-hub', 'hubTools.tradetech'],
  ['capital-markets-settlement-hub', 'hubTools.capitalMarkets'],
]) {
  assert.ok(hubCounts[slug], `alias source hub missing from the loop: ${slug} (${expectedKey})`)
  assert.strictEqual(hubCounts[slug].tools, countHubTools(`${slug}.html`),
    `${expectedKey}: loop value disagrees with countHubTools(${slug}.html)`)
}
passed++
// tradetech-hub is the calibration case for the noun ruling: it ships all three families, and
// its sentinel must stay on the browser-tool count (11) and never absorb its node count.
// PRE-EXISTING-MAIN-RED repair (COUNTS-HUB-PAGE-OVERLAY-READ-1): the node figure moved 7→10 on
// main in 86ff1de410 (#2318, 2026-10-08 — three GEN:HUB-NODES cards), while this known-answer
// was last touched 2026-09-18 — so the file has been red on main since, unnoticed because it
// is not a preflight GATES entry (the row's consumer run is what surfaced it). The tool count
// is unchanged: plain-main verify-counts --check still passes with hubTools.tradetech=11.
check('tradetech-hub families stay separate', [
  hubCounts['tradetech-hub'].tools, hubCounts['tradetech-hub'].nodes, hubCounts['tradetech-hub'].chains,
], [11, 11, 3]) // node figure 10→11 as the hub gained a card (VERIFY-COUNTS-ENROL-PARITY-1 repair)

// ── 11. hubReportLines verdicts ──────────────────────────────────────────────
const report = hubReportLines({
  'a-hub': { dir: 'guides', file: 'guides/a-hub.html', tools: 5, nodes: 0, chains: 0, claimed: 5 },
  'b-hub': { dir: 'guides', file: 'guides/b-hub.html', tools: 5, nodes: 0, chains: 0, claimed: 7 },
  'c-hub': { dir: 'guides', file: 'guides/c-hub.html', tools: 5, nodes: 0, chains: 0, claimed: null },
  // a chaingraph/guide-* hub's claim is compared against NODES, not tools (§3c)
  'guide-d': { dir: 'chaingraph', file: 'chaingraph/guide-d.html', tools: 0, nodes: 4, chains: 8, claimed: 4 },
}).join('\n')
assert.ok(/a-hub\s+guides\s+5\s+0\s+0\s+5\s+agree/.test(report), 'a-hub should read agree:\n' + report)
assert.ok(/b-hub\s+guides\s+5\s+0\s+0\s+7\s+DISAGREE/.test(report), 'b-hub should read DISAGREE:\n' + report)
assert.ok(/c-hub\s+guides\s+5\s+0\s+0\s+-\s+no-claim/.test(report), 'c-hub should read no-claim:\n' + report)
assert.ok(/guide-d\s+chaingraph\s+0\s+4\s+8\s+4\s+agree/.test(report), 'guide-d claim compares against nodes:\n' + report)
assert.ok(report.includes('4 hub(s): 2 agree, 1 DISAGREE, 1 claim no number.'), 'summary line wrong:\n' + report)
assert.ok(report.includes('b-hub: claims 7, measures 5 (tools=5 nodes=0 chains=0)'), 'disagreement detail wrong:\n' + report)
passed += 6

// ── 12. MERGEGROUP overlay RED control (COUNTS-HUB-PAGE-OVERLAY-READ-1) ──────
// merge-group-shadow assembles the PR tree into DERIVED_ROOT and regenerates the
// GEN:HUB-NODES region of every guides/*-hub.html page in that scratch tree
// (derived-artifacts' 'guides-hub-nodes' writer — the region is regen-written,
// so the hub page BODY is a derived input exactly like tools.html). On a
// hub-tag-sweep PR the scratch page carries N+2 cards where the committed
// checkout page still carries N — the #3416 measured shape
// (hubTools.capitalMarkets expected=11 got=13 at 2 sentinel sites). The hub
// counters must therefore read each hub page's BODY through readDerived (the
// scratch copy when DERIVED_ROOT has one, the checkout otherwise); the SET of
// hub pages (the directory scan in deriveHubCounts) stays repo-rooted, because
// those files are authored. DERIVED_ROOT is captured at module load, so every
// case below re-imports counts.mjs in a subprocess with its own environment.
// The file wrapper countHubTools is what the gate and the aliases ride, so it
// is what this control drives.
import { spawnSync } from 'node:child_process'
import { mkdtempSync, mkdirSync, writeFileSync as writeFixture, rmSync, readFileSync as readFixture } from 'node:fs'
import { tmpdir } from 'node:os'
import { pathToFileURL, fileURLToPath as pathFromUrl } from 'node:url'

const HUB_FILE = 'capital-markets-settlement-hub.html'
const checkoutHtml = readFixture(resolve(repoRoot, 'guides', HUB_FILE), 'utf8')
const checkoutTools = hubToolsIn(checkoutHtml)
// The sweep's 2 extra cards land inside the GEN:HUB-NODES region as tool-family
// cards (the measured drift moved hubTools, not hubNodes), so the fixture adds
// exactly that: two ../tools/ tool-card anchors before the region's END marker.
const REGION_END = '<!--GEN:HUB-NODES:END-->'
assert.ok(checkoutHtml.includes(REGION_END), 'fixture anchor: GEN:HUB-NODES END marker missing from the shipped page')
const fixtureHtml = checkoutHtml.replace(
  REGION_END,
  '<a class="tool-card-link" href="../tools/9999-overlay-fixture-alpha.html">fixture alpha</a>\n' +
  '<a class="tool-card-link" href="../tools/9999-overlay-fixture-beta.html">fixture beta</a>\n' + REGION_END)
check('fixture itself carries 2 more tool cards than the checkout copy', hubToolsIn(fixtureHtml), checkoutTools + 2)

const overlayRoot = mkdtempSync(join(tmpdir(), 'counts-overlay-'))
mkdirSync(resolve(overlayRoot, 'guides'), { recursive: true })
writeFixture(resolve(overlayRoot, 'guides', HUB_FILE), fixtureHtml)
const emptyRoot = mkdtempSync(join(tmpdir(), 'counts-overlay-empty-'))
// The probe runs from a FILE, not --eval: counts.mjs's main-module detection
// calls resolve(process.argv[1]), which throws under --eval (argv[1] undefined).
const probeRoot = mkdtempSync(join(tmpdir(), 'counts-overlay-probe-'))
const probePath = resolve(probeRoot, 'probe.mjs')
writeFixture(probePath,
  `const m = await import(${JSON.stringify(pathToFileURL(pathFromUrl(new URL('./counts.mjs', import.meta.url))).href)});` +
  `process.stdout.write(String(m.countHubTools(${JSON.stringify(HUB_FILE)})))\n`)
function probeHubTools(withRoot) {
  const env = { ...process.env }
  if (withRoot === null) delete env.DERIVED_ROOT
  else env.DERIVED_ROOT = withRoot
  const r = spawnSync(process.execPath, [probePath], { env, encoding: 'utf8' })
  assert.ok(!r.error && r.status === 0, `overlay probe subprocess failed: ${r.error ? r.error.message : (r.stderr || r.status)}`)
  const n = Number(String(r.stdout).trim())
  assert.ok(Number.isInteger(n), `overlay probe returned a non-integer: ${JSON.stringify(r.stdout)} ${r.stderr}`)
  return n
}
try {
  check('no DERIVED_ROOT → checkout value (11-style)', probeHubTools(null), checkoutTools)
  check('DERIVED_ROOT without the hub page → checkout fallback (S18-shape scratch)', probeHubTools(emptyRoot), checkoutTools)
  // The RED control: with the scratch copy present the counter must measure the
  // SCRATCH page (13-style). Before the read-path cure this returns the checkout
  // value and the merge-group Count-drift gate reds (expected=N got=N+2).
  check('DERIVED_ROOT with the hub page → scratch value (13-style)', probeHubTools(overlayRoot), checkoutTools + 2)
} finally {
  rmSync(overlayRoot, { recursive: true, force: true })
  rmSync(emptyRoot, { recursive: true, force: true })
  rmSync(probeRoot, { recursive: true, force: true })
}

// VERIFY-COUNTS-ENROL-PARITY-1: a tree with one extra live kernel NOT yet in order.nodes must
// count the same under verify-counts (DERIVED_ROOT, scratch monolith assembled WITHOUT --enroll)
// as under the regen (--enroll appends it, then counts the enrolled set).
{
  const shards = {
    'a': { tool_id: 'a', status: 'live' },
    'b': { tool_id: 'b', status: 'live' },
    'new-live': { tool_id: 'new-live', status: 'live' },
    'new-draft': { tool_id: 'new-draft', status: 'draft' },
    'new-nokernel': { tool_id: 'new-nokernel', status: 'live' },
  }
  const orderNodes = ['a', 'b']
  const monolith = [shards.a, shards.b]
  const hasKernel = id => id !== 'new-nokernel'
  const readShard = id => shards[id] ?? null
  const onDiskIds = Object.keys(shards)
  // Regen reference: enrol (append missing ids), then count live shards with a kernel.
  const regenCount = [...orderNodes, ...Object.keys(shards).filter(id => !orderNodes.includes(id))]
    .filter(id => shards[id].status === 'live' && hasKernel(id)).length
  const got = enrolledLiveKernels(monolith, { orderNodes, onDiskIds, readShard, hasKernel })
  check('verify-counts enrols a not-yet-in-order live kernel like the regen', got.length, regenCount)
  check('enrolled set names the new kernel', got.map(k => k.tool_id), ['a', 'b', 'new-live'])
  check('already-enrolled tree unchanged', enrolledLiveKernels(monolith, { orderNodes, onDiskIds: ['a', 'b'], readShard, hasKernel }).length, 2)
}

// CATALOG-DESC-COUNT-ALIGN-1: catalog.entries excludes a manifest whose node shard is
// deprecated (what regen_catalog.py skips); live, draft, no-shard and DELETE rules hold.
{
  const root = mkdtempSync(join(tmpdir(), 'counts-catalog-'))
  try {
    mkdirSync(resolve(root, 'manifests'), { recursive: true })
    mkdirSync(resolve(root, 'chaingraph', 'graph', 'nodes'), { recursive: true })
    const man = (slug, extra = {}) => writeFixture(resolve(root, 'manifests', `${slug}.manifest.json`), JSON.stringify({ tool_id: slug, ...extra }))
    const shard = (id, status) => writeFixture(resolve(root, 'chaingraph', 'graph', 'nodes', `${id}.json`), JSON.stringify({ tool_id: id, status }))
    man('live-node'); shard('live-node', 'live')
    man('dep-node'); shard('dep-node', 'deprecated')
    man('planned-node'); shard('planned-node', 'planned')
    man('no-shard-tool')
    man('x DELETE ME')
    check('catalog.entries excludes the deprecated node', countCatalogEntries(root), 3)
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
}

console.log(`counts.test.mjs PASS —${passed} assertion group(s), ${slugs.length} hubs measured by the directory loop`)
