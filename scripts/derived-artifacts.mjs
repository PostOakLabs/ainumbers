#!/usr/bin/env node
/**
 * scripts/derived-artifacts.mjs — SSOT for the SHARED DERIVED ARTIFACT set
 * (SITEMAP-MAIN-REGEN-1, anchored on SO #28 / SO #35).
 *
 * ── WHY THIS FILE EXISTS ────────────────────────────────────────────────────
 * SO #28 requires every page/node-adding shard to regenerate a set of derived
 * surfaces. SO #35 then made those artifacts SINGLE-WRITER, because per-branch
 * ownership caused two measured incidents on 2026-08-11:
 *
 *   1. MERGE-REF SKEW — three PRs failed `gen-sitemap-html --check` on the merge
 *      ref within 90 minutes while each was locally green. Each shard had
 *      regenerated the same file from a different base.
 *   2. SILENT CI REMOVAL (worse) — a conflict on these files DELETES the merge
 *      ref, and a `pull_request` run builds on the merge commit, so GitHub
 *      dispatches ZERO CI. PR #1199 lived its entire life ungated and rendered
 *      identical to an all-green PR (SO #34c).
 *
 * The fix is to move freshness OWNERSHIP from PR branches to `main`: a push-to-
 * main workflow regenerates the set and commits any drift, PR-side freshness
 * gates become ADVISORY, and main-side gates stay BLOCKING.
 *
 * ── HOW THE SET BELOW WAS DERIVED (not copied from any enumeration) ─────────
 * SO #35 says explicitly: derive the list, do not trust any enumeration —
 * including its own. So it was measured from the primary source, git history:
 * over the last 600 non-merge commits, 132 ADD a page or a chaingraph node
 * (`tools/*.html`, `guides/*.html`, `chaingraph/graph/nodes/**`,
 * `chaingraph/kernels/*.kernel.mjs`). For each, the files it also MODIFIES were
 * tallied. `share` below is that co-modification rate — the measured rate at
 * which a page-adding shard rewrites the artifact, i.e. exactly the skew rate
 * this row exists to remove.
 *
 * Two filters were then applied to the measured list:
 *
 *   (a) GENERATOR-OWNED. A file a shard hand-edits (its own index.html card row)
 *       is not a derived artifact. Only generator output qualifies.
 *   (b) IDEMPOTENT. Every generator here was run twice against a clean checkout
 *       of fresh `main`; the second pass must produce a zero diff. This is the
 *       load-bearing safety property: a non-idempotent generator in an
 *       auto-commit chain commits churn on every single push. Two generators
 *       FAILED this and are excluded — see EXCLUDED below.
 *
 * ⚠ MEASURE IDEMPOTENCY BY CONTENT HASH, NOT BY `git status`
 * (NODE-FANOUT-REGEN-CLOSE-1, 2026-08-21). A porcelain grep for ` M` misses the
 * `MM` a staged-then-rewritten file reports, which produced a FALSE GREEN for
 * gen-fv-status.mjs on the first pass of this very row. Run the generator twice
 * and compare the BYTES of every path it touched.
 *
 * ── THE SECOND DERIVATION: NODE-REGISTRATION FAN-OUT (2026-08-21) ───────────
 * The measurement above answered "which artifacts does a page-adding commit
 * co-modify?" — a question about what sessions HAD been rewriting by hand. It
 * could not see a surface that goes stale and that nobody was regenerating,
 * because such a surface never appears in a co-modification tally. That blind
 * spot redded `main` three times in one day (art-661/664/665) and, each time,
 * silently ejected every PR from the merge queue.
 *
 * So a second, independent derivation was run against the primary sources: every
 * generator preflight.mjs executes that publishes a freshness gate AND reads the
 * node graph — 30 of them — then every one of those run in write mode against a
 * REAL drifted tree (278e0318, art-665 registered, pre-#1430). Exactly six
 * drifted. They are the six marked below. Fourteen had been in neither list.
 *
 * ⛔ THAT COUNT IS NOW A GATE, NOT A COMMENT: scripts/check-derived-fanout-
 * coverage.mjs recomputes the same candidate set on every preflight run and
 * fails on anything classified in neither list. Adding a node-sensitive
 * generator without deciding its ownership is no longer possible silently.
 *
 * ── CONTEXT SPLIT ───────────────────────────────────────────────────────────
 * PR context   → these gates warn, never block (a shard is now FORBIDDEN by
 *                SO #35 from satisfying them, so blocking would be unsatisfiable).
 * main context → these gates block, and the regen workflow repairs drift.
 *
 * ⛔ NO CHECK IS EVER DELETED. Every gate still RUNS in both contexts; only the
 * exit-code handling differs. A session that forgot regen entirely still sees
 * the warning on its PR.
 *
 * Usage:
 *   node scripts/derived-artifacts.mjs --list     # the set, with generators + measured skew
 *   node scripts/derived-artifacts.mjs --paths    # NUL-free, newline-separated commit pathspec (exit 1 if any is absent on disk;
 *                                                 # report-narrowed per entry — a writesReportRequired entry REFUSES rather
 *                                                 # than fall back to its bare-tree prefix when its report is absent)
 *   node scripts/derived-artifacts.mjs --check-paths  # preflight gate: every declared artifact exists on disk
 *   node scripts/derived-artifacts.mjs --regen    # run every generator in write mode
 *   node scripts/derived-artifacts.mjs --verify   # prove the regen pass was a FIXPOINT: run every
 *                                                 # COVERED gate; a red a second pass heals = exit 1
 *                                                 # (cascade class); a red that persists = warn+0
 *                                                 # (content red the bot cannot heal). NOT preflight.
 *   node scripts/derived-artifacts.mjs --verify --self-test  # embedded self-test: ephemeral mode runs
 *                                                 # DERIVED_ROOT-aware gates only; non-aware gates SKIP
 *   node scripts/derived-artifacts.mjs --context  # print "main" or "pr"
 */
import { execSync } from 'node:child_process';
import { gitEnv } from './_git-env-lib.mjs';
import { existsSync, mkdtempSync, readFileSync, writeFileSync, rmSync, mkdirSync, cpSync } from 'node:fs';
import { resolve, dirname, join } from 'node:path';
import { tmpdir } from 'node:os';
import { fileURLToPath } from 'node:url';
import { nodeFooterPages } from './gen-node-footers.mjs';
import { proofLinkPages, toolLinkPages } from './gen-proof-links.mjs';
import { hubNodePages } from './gen-guides-hub-nodes.mjs';
import { ROOT_CHROME_PAGES } from './gen-root-chrome.mjs';
import { chainAskAgentPages } from './gen-chain-ask-agent.mjs';
import { hubScenePages } from './gen-hub-scenes.mjs';
import { WRITES_REPORT_PATH } from './gen-manifest-examples.mjs';
import { PAGE_MD_TWINS_WRITES_REPORT_PATH } from './gen-page-md-twins.mjs';
import { RECEIPT_BUNDLES_WRITES_REPORT_PATH } from './gen-receipt-bundles.mjs';
// REGEN-ESCAPE-GUARD-ALL-PREFIXES-1: the six new bare-tree entries' report paths come
// from the shared-constants module — importing the generators themselves would RUN
// them (several are script-style with module-level write paths / argv dispatch).
import {
  AGENT_SKILLS_WRITES_REPORT_PATH,
  EVIDENCE_REGISTER_WRITES_REPORT_PATH,
  REGISTRY_KERNEL_RESOLVE_WRITES_REPORT_PATH,
  EUC_REGISTER_WRITES_REPORT_PATH,
  FV_STATUS_WRITES_REPORT_PATH,
  OKF_WRITES_REPORT_PATH,
} from './_gen-writes-reports.mjs';

export const REPO = resolve(dirname(fileURLToPath(import.meta.url)), '..');

// REGEN-OWNS-FACT-STAMPS-1: the fact-stamp pilot pages, enumerated exactly the way
// scripts/gen-fact-stamps.mjs enumerates them — data/bank-fact-freshness.json
// entries through its own node→page mapping (art-* → chaingraph/<node>.html, else
// tools/<node>.html). Mirrored as a local helper instead of imported: the
// generator is script-style (its module body RUNS a write pass on import — the
// REGEN-ESCAPE-GUARD-ALL-PREFIXES-1 class), so it cannot export its page list the
// way gen-chain-ask-agent.mjs / gen-hub-scenes.mjs do. The generator's own
// bidirectional region check guarantees this sidecar-derived set always equals
// the set of pages carrying a FACT-STAMP region, so the declaration can never
// drift from what the generator writes. Sorted for a stable declaration.
function factStampPages() {
  const sidecar = JSON.parse(readFileSync(join(REPO, 'data', 'bank-fact-freshness.json'), 'utf8'));
  const pages = new Set();
  for (const entry of Array.isArray(sidecar.entries) ? sidecar.entries : []) {
    const node = String(entry.node || '');
    pages.add(node.startsWith('art-') ? `chaingraph/${node}.html` : `tools/${node}.html`);
  }
  return [...pages].sort();
}

/**
 * The covered set. One entry per generator invocation.
 *   id       — stable slug, used by workflow steps to name the advisory gate
 *   regen    — write-mode command (run by the main-side regen workflow)
 *   gate     — freshness command; ADVISORY on a PR, BLOCKING on main.
 *              null = the generator has no separate freshness gate.
 *   artifacts— every path the generator writes (the commit pathspec)
 *   share    — measured co-modification rate across the 132 page-adding commits
 */
// PROOFLINKS-TOOLS-1 (2026-11-29): the proof-links writer now also owns the
// tool pages (tools/*.html minus footer-less pages the writer cannot splice,
// e.g. the embedded kernel-vm widget) and the generated tool-node map. One
// hoisted list so `writes` and `artifacts` stay byte-identical (declare-parity
// asserts measured writes ⊆ declared artifacts).
const PROOF_LINKS_WRITES = [...proofLinkPages(), ...toolLinkPages(), 'scripts/tool-node-map.json'];

export const COVERED = [
  {
    id: 'kernel-index',
    regen: 'node chaingraph/kernels/gen-index.mjs --write',
    gate: 'node chaingraph/kernels/gen-index.mjs --check',
    artifacts: ['chaingraph/kernels/index.mjs'],
    share: '81%',
  },




  {
    id: 'kernel-vm-explainer',
    regen: 'node chaingraph/vm/scripts/gen-kernel-vm-explainer.mjs',
    gate: 'node chaingraph/vm/scripts/gen-kernel-vm-explainer.mjs --check',
    artifacts: ['chaingraph/kernel-vm-explainer.html'],
    share: '71%',
  },
  {
    id: 'chaingraph-assemble',
    // ASSEMBLE-MAINSIDE-1 (SO #35 extended): chaingraph.json joins the shared
    // single-writer set. The assembler itself refuses (no write, exit 0) when
    // the shard diff includes node removals/renames or any graph/chains/
    // change — those stay explicit ASSEMBLE/LAND rows, never auto-committed
    // here. Gate command is intentionally identical to preflight.mjs's
    // existing 'chaingraph.json shard freshness (CGSHARD-1)' entry — that
    // string match is what makes it advisory-on-PR/blocking-on-main via the
    // generic ADVISORY_ON_PR categorisation in preflight.mjs, no second gate
    // needed.
    // --enroll (ASSEMBLE-MAINSIDE-ENROLL-1): MAINSIDE-1 shipped assembly
    // without enrolment, so a node shard present on disk but absent from
    // order.nodes (art-662, PR #1412) was silently never assembled. --enroll
    // appends any such id to order.nodes (append-only, no re-sort) BEFORE
    // assembling, closing that gap at the source.
    // DERIVED-DEP-MAP-1 reorder (REGEN-COVERED-ORDER-FIX-3): hoisted BEFORE
    // catalog/stats/counts — all three transitively read chaingraph.json
    // (regen_catalog.py:171, sync-stats.mjs:89, counts.mjs:123), so the
    // assembler is a producer that must precede them (report B3/B4/B7).
    regen: 'node scripts/assemble-chaingraph.mjs --enroll',
    gate: 'node scripts/assemble-chaingraph.mjs --check',
    // chaingraph.meta.json (ENROLL-DECLARE-META-1): --enroll appends new node
    // ids to order.nodes in this file. Undeclared, this write escaped the
    // anti-escape guard and failed the whole regen run (RED-MAIN incident).
    // Explicit `writes:` (declare-parity): the assembler also carries a
    // dynamic --out scratch write (merge-group ephemeral assembly) the static
    // parser cannot resolve — the declared list names the real, default-path
    // write targets, which is exactly what this field is for.
    writes: ['chaingraph/chaingraph.json', 'chaingraph/chaingraph.meta.json'],
    artifacts: ['chaingraph/chaingraph.json', 'chaingraph/chaingraph.meta.json'],
    share: '8%',
  },
  {
    // HUB-AUTOSWEEP-GEN-1 (2026-11-29): the swept member directory of every
    // guides/*-hub.html — one .tool-card card per live node that
    // scripts/_hub-categories.mjs resolveNodeHubs() (HUB-AUTOSWEEP-SSOT-1)
    // maps to the page's slug, rendered by the ONE main-side writer
    // scripts/gen-guides-hub-nodes.mjs between the
    // <!--GEN:HUB-NODES:START-->..<!--GEN:HUB-NODES:END--> marker pair,
    // inserted once immediately before the page's <footer> when a hub has no
    // pair (a hub with zero resolved members and no markers stays
    // byte-identical; the writer never bootstraps an empty region). Regions
    // land main-side post-merge (SO #35): a PR is forbidden to hand-write
    // swept cards, which is why check-main-only-paths.mjs REGION_WRITER_IDS
    // carries 'guides-hub-nodes' and guides hub pages classify region (or
    // sentinel, on the five hubTools.* pages the counts entry already
    // declares — prose edits stay the PR's business, sentinel lines stay
    // refused). Writes happen on a runtime path (one region per hub page),
    // so `writes` is declared explicitly — the full in-scope page list (SO
    // #47a). Idempotent: a second pass is byte-identical
    // (gen-guides-hub-nodes.selftest.mjs proves insert/heal/RED). Ordered
    // after 'chaingraph-assemble' (it renders from chaingraph.json + the
    // hub-categories pair, loaded lazily) and BEFORE 'guides-index',
    // 'counts', 'infra-registry', 'hub-for-hubs-page', 'llms-full' and
    // 'sitemap-html': all of them re-derive hub page copy (hubCountPhrase /
    // hubTools.* sentinels) from the cards this writer adds, so the cascade
    // must see the swept pages in the SAME pass (the REGEN-FIXPOINT law;
    // guides-index moves here with an after: edge so check-derived-fanout-
    // coverage.mjs pins the order mechanically).
    id: 'guides-hub-nodes',
    regen: 'node scripts/gen-guides-hub-nodes.mjs',
    gate: 'node scripts/gen-guides-hub-nodes.mjs --check',
    writes: hubNodePages(),
    artifacts: hubNodePages(),
    after: 'chaingraph-assemble',
    share: 'n/a (new 2026-11-29, HUB-AUTOSWEEP-GEN-1)',
  },
  {
    id: 'guides-index',
    regen: 'node scripts/gen-guides-index.mjs',
    gate: 'node scripts/gen-guides-index.mjs --check',
    artifacts: ['guides/index.html'],
    // HUB-AUTOSWEEP-GEN-1: moved after 'guides-hub-nodes' (was COVERED[1]).
    // gen-guides-index embeds each hub's hubCountPhrase, derived from the
    // cards the hub pages carry — the swept cards change the measured node
    // count, so the index must re-derive AFTER the sweep, or the regen pass
    // is a non-fixpoint (its --check would red the committed index one pass
    // behind). The after: edge is enforced, not merely intended
    // (check-derived-fanout-coverage.mjs orderingViolations).
    after: 'guides-hub-nodes',
    share: '13%',
  },
  {
    // VERIFYBINDING-DIGEST-DEFAULT-1 (2026-11-12): the PUBLISHED KERNEL-DIGEST LIST --
    // every live node's current kernel identity digest, derived from the node SHARDS'
    // compute_images (system sha256-source; the kernel-identity publication), written to
    // chaingraph/kernel-digests.json. The kernel_digest leg of verifyBinding engages by
    // DEFAULT against this list (browser verifiers load and arm it), so a receipt from
    // one tool can no longer pass against another tool's page. Reads only the committed
    // shards -- no after: edge on chaingraph-assemble (they share an input, not a
    // producer/consumer link). prAbsentOk per webmcp-manifest/ai-catalog: main's regen
    // writes the file after merge and a PR is forbidden to commit it (SO #35).
    id: 'kernel-digests',
    regen: 'node scripts/gen-kernel-digests.mjs',
    gate: 'node scripts/gen-kernel-digests.mjs --check',
    writes: ['chaingraph/kernel-digests.json'],
    artifacts: ['chaingraph/kernel-digests.json'],
    prAbsentOk: true,
    share: 'n/a (new 2026-11-12, VERIFYBINDING-DIGEST-DEFAULT-1)',
  },
  {
    // WAVE0-I60-GEN-TIEOUT-1 (2026-12-18): the two VENDORED copies of the published kernel-digest
    // list that the tie-out surfaces read offline -- chaingraph/kernel-digests-snapshot.mjs
    // (whole-file generated module) and the __TIEOUT_SNAPSHOT region of
    // tools/848-tieout-workbench.html (an authored tool page; the writer splices only inside the
    // marker pair). Source: registry/kernel. The stamp is the last first-parent commit that
    // touched registry/kernel, so the regen commit cannot drift it. Advisory on a PR, hard on
    // main, as kernel-digests (SO #35: a PR does not commit the regenerated outputs).
    id: 'tieout-digests',
    regen: 'node scripts/gen-tieout-digests.mjs --write',
    gate: 'node scripts/gen-tieout-digests.mjs --check',
    writes: ['chaingraph/kernel-digests-snapshot.mjs', 'tools/848-tieout-workbench.html'],
    artifacts: ['chaingraph/kernel-digests-snapshot.mjs', 'tools/848-tieout-workbench.html'],
    share: 'n/a (new 2026-12-18, WAVE0-I60-GEN-TIEOUT-1)',
  },
  {
    // KERNEL-ERRATA-READER-1 (2026-11-16), entry 1 of 2: the whole-file ERRATA SNAPSHOT
    // MODULE chaingraph/verify.html imports for the kernel-errata reader
    // (chaingraph/errata-check.mjs). Baked from registry/errata/checkpoint's verbatim
    // lines plus the recorded module errata (chaingraph/errata/sources/*) and their
    // sha256-pinned predicates. prAbsentOk per kernel-digests: main's regen writes the
    // module after merge and a PR is forbidden to commit it (SO #35); the snapshot DATA
    // still ships on every PR head inside receipt-bundle-verify.html's vendored block
    // (entry 2), so the self-contained page works from the moment the PR lands.
    id: 'errata-reader-snapshot',
    regen: 'node scripts/gen-errata-snapshot.mjs --only errata-reader-snapshot',
    gate: 'node scripts/gen-errata-snapshot.mjs --check',
    writes: ['chaingraph/errata/errata-snapshot.mjs'],
    artifacts: ['chaingraph/errata/errata-snapshot.mjs'],
    prAbsentOk: true,
    share: 'n/a (new 2026-11-16, KERNEL-ERRATA-READER-1)',
  },
  {
    // KERNEL-ERRATA-READER-1 (2026-11-16), entry 2 of 2: the REGION writer on the two
    // pages that host the reader. errata.html gains the generated table of module errata
    // between KERNEL-ERRATA-TABLE markers; chaingraph/receipt-bundle-verify.html (a
    // deliberately self-contained page, CONTRACT 1.1: it imports nothing) gets the
    // vendored reader + snapshot blocks between ERRATA-READER-VENDORED and
    // ERRATA-SNAPSHOT-VENDORED markers. Declared in check-main-only-paths.mjs
    // REGION_WRITER_IDS: a PR authors the prose around these regions and carries the
    // pages; main's regen owns the block interiors after merge.
    id: 'errata-page-regions',
    regen: 'node scripts/gen-errata-snapshot.mjs --only errata-page-regions',
    gate: 'node scripts/gen-errata-snapshot.mjs --check',
    writes: ['errata.html', 'chaingraph/receipt-bundle-verify.html'],
    artifacts: ['errata.html', 'chaingraph/receipt-bundle-verify.html'],
    share: 'n/a (new 2026-11-16, KERNEL-ERRATA-READER-1)',
  },
  {
    // REPLAY-HOUSE-SIGN-1 (2026-11-14): the HOUSE LINE of the determinism record. Replays the
    // tracked fixture corpus (scripts/replay-result.mjs) and writes the two digests that
    // .github/workflows/replay-house-attest.yml signs on upstream. Content only, so a fixpoint
    // of the committed kernels and fixtures; no PR hand-edits it (prAbsentOk, SO #35).
    id: 'replay-house-line',
    regen: 'node scripts/gen-replay-house-line.mjs',
    gate: 'node scripts/gen-replay-house-line.mjs --check',
    writes: ['data/replay-house-line.json'],
    artifacts: ['data/replay-house-line.json'],
    prAbsentOk: true,
    share: 'n/a (new 2026-11-14, REPLAY-HOUSE-SIGN-1)',
  },
  {
    // REPLAY-COLLECT-1 (2026-11-21): the WITNESS ROLL. Per module digest, how many distinct accounts
    // reproduced it. The module table is a function of the tracked corpus and the house line; the
    // witnesses come from scripts/collect-replay-witnesses.mjs, which holds the ones already in the
    // file unless GH_TOKEN is set, so a token-less regen and --verify are a byte-stable fixpoint.
    // No PR hand-edits it (prAbsentOk, SO #35).
    id: 'replay-witness-roll',
    regen: 'node scripts/collect-replay-witnesses.mjs --write',
    gate: 'node scripts/collect-replay-witnesses.mjs --check',
    writes: ['data/replay-witness-roll.json'],
    artifacts: ['data/replay-witness-roll.json'],
    prAbsentOk: true,
    share: 'n/a (new 2026-11-21, REPLAY-COLLECT-1)',
  },
  {
    // REGEN-OWNS-FACT-STAMPS-1 (2026-11-22): the visible "Verified YYYY-MM-DD
    // against …" stamps (FACT-STAMPS-PILOT-1) join the single-writer set.
    // Measured cause: main was red 03:35Z-11:31Z because #3244 restamped
    // verified_on in data/bank-fact-freshness.json without rerunning
    // gen-fact-stamps.mjs — 7 pages' FACT-STAMP regions drifted, the hard
    // preflight gate redded every open PR, and merge-lane paused on main-red
    // for 8 h (heal #3247). The derived-artifacts regen repairs main after
    // every merge, but only for generators LISTED here — owning the writer
    // here is the fix (SO #35 shape, no new gate invented).
    // Region-only writer by construction: the generator splices bytes strictly
    // inside FACT-STAMP:START..END and errors on any page/entry mismatch; it
    // never reorders or rewrites page content outside the region. The page
    // list is the generator's own enumeration (factStampPages() above, mirrored
    // because the generator is script-style and cannot be imported), never
    // hand-typed. Writes happen on a runtime path (one region per sidecar
    // page), so `writes:` is declared explicitly. Idempotent: pure function of
    // the committed sidecar + page bytes, no wall clock (generator header,
    // DETERMINISTIC). No `after:` edge: its region span is disjoint from every
    // other pass-internal writer of these pages (e.g. node-page-footers' footer
    // span), and each writer re-reads the file, so any order converges to the
    // same fixpoint.
    id: 'fact-stamps',
    regen: 'node scripts/gen-fact-stamps.mjs',
    gate: 'node scripts/gen-fact-stamps.mjs --check',
    writes: factStampPages(),
    artifacts: factStampPages(),
    share: 'n/a (new 2026-11-22, REGEN-OWNS-FACT-STAMPS-1)',
  },
  {
    // REPLAY-ROLL-SURFACE-1 (2026-11-22): the generated WITNESS-ROLL SECTION on the
    // determinism explainer (chaingraph/determinism-attestation-explainer.html),
    // rendered from data/replay-witness-roll.json by
    // scripts/gen-replay-roll-surface.mjs between REPLAY-ROLL-SURFACE markers. A
    // REGION writer (check-main-only-paths.mjs REGION_WRITER_IDS): a PR authors the
    // prose around the region and carries the page; main's regen owns the region
    // interior after merge. Ordered after 'replay-witness-roll', whose file it
    // renders. The three summary figures are replay.* count sentinels registered in
    // scripts/counts.mjs; the page deliberately stays out of verify-counts.mjs's
    // scan list (the vintage-calendar.html choice at birth).
    id: 'replay-roll-surface',
    regen: 'node scripts/gen-replay-roll-surface.mjs',
    gate: 'node scripts/gen-replay-roll-surface.mjs --check',
    writes: ['chaingraph/determinism-attestation-explainer.html'],
    artifacts: ['chaingraph/determinism-attestation-explainer.html'],
    after: 'replay-witness-roll',
    share: 'n/a (new 2026-11-22, REPLAY-ROLL-SURFACE-1)',
  },
  {
    // PROVE-BASELINE-SINGLE-WRITER-1 (2026-10-19): the §18 deferred ratchet
    // baseline joins the single-writer set. Every prove PR and node PR used to
    // edit scripts/compute-proof-baseline.json (count + deferred_nodes), so
    // parallel PRs conflicted on it serially and identical "13 -> 12" hunks
    // merged more than once. The gate now exempts brand-new deferred nodes from
    // the ceiling and a prove PR already sits under it, so no PR has to touch
    // the file; this entry pins the lowered count and the new names on main.
    // A proof regression is never absorbed: the writer holds (writes nothing,
    // ::warning, exit 0 so the pass is not stopped) and the strict gate reds main.
    // Ordered after 'chaingraph-assemble': it reads the reassembled monolith.
    id: 'compute-proof-baseline',
    regen: 'node scripts/check-compute-proof-coverage.mjs --regen-baseline',
    gate: 'node scripts/check-compute-proof-coverage.mjs --check-baseline',
    writes: ['scripts/compute-proof-baseline.json'],
    artifacts: ['scripts/compute-proof-baseline.json'],
    after: 'chaingraph-assemble',
    share: 'n/a (new 2026-10-19, PROVE-BASELINE-SINGLE-WRITER-1)',
  },
  {
    // CHAIN-PROMPT-INFRA-1 (Tim 2026-09-27, "every new chain ships a genuinely
    // useful example prompt"): the ask-your-agent region of every chain page that
    // has an authored prompt at chaingraph/chain-prompts/<chain>.json, rendered
    // from chaingraph/_page-chrome.mjs buildChainAskAgentBlock() by the ONE
    // main-side writer scripts/gen-chain-ask-agent.mjs. A row commits the JSON
    // only; the page region lands in main's regen pass, so two branches can add
    // prompts for different chains without ever touching the same page bytes.
    // Scope = the prompt directory intersected with chaingraph/chains/<chain>.html,
    // minus the protected hand-built agentic-policy runner. A chain whose page is
    // a node page renders nothing by design (decision F4) and shows up in
    // `--skips`. The page list is computed from those two directories and never
    // from chaingraph.json, so importing this entry cannot make a malformed graph
    // crash the assembler. Writes happen on a runtime path, so `writes` is
    // declared explicitly. Idempotent: a second pass is byte-identical
    // (gen-chain-ask-agent --selftest proves it).
    // Ordered after 'chaingraph-assemble' because the prompts are validated
    // against the assembled graph by scripts/check-chain-prompts.mjs, which
    // preflight runs in the same pass.
    id: 'chain-ask-agent',
    regen: 'node scripts/gen-chain-ask-agent.mjs',
    gate: 'node scripts/gen-chain-ask-agent.mjs --check',
    writes: chainAskAgentPages(),
    artifacts: chainAskAgentPages(),
    after: 'chaingraph-assemble',
    share: 'n/a (new 2026-09-27, CHAIN-PROMPT-INFRA-1)',
  },
  {
    // HUBSCENE-BUILD-1 (Tim 2026-10-06, spec research/HUBSCENES-BUILD-SPEC.md):
    // the generated animated chain-flow scene region of every hub guide page
    // (guides/*-hub.html ∪ chaingraph/guide-*.html, derived never hand-listed),
    // rendered from the assembled catalog by the ONE main-side writer
    // scripts/gen-hub-scenes.mjs. Regions land main-side post-merge (SO #35) —
    // a PR is forbidden to hand-write scene bytes, which is exactly why
    // sync-scene-kit.mjs's scene-required gate ACCEPTS this derived set
    // (generator-scope acceptance). The first insert also lays the SCENE-KIT
    // inline copies byte-identically to sync-scene-kit's own builders, so
    // sync-scene-kit --check keeps policing them. Writes happen on a runtime
    // path (one region per derived page), so `writes` is declared explicitly —
    // the full in-scope page list (SO #47a). Idempotent: a second pass is
    // byte-identical (gen-hub-scenes --selftest proves it). Ordered after
    // 'chaingraph-assemble' (it renders from chaingraph.json, loaded lazily).
    id: 'hub-scenes',
    regen: 'node scripts/gen-hub-scenes.mjs',
    gate: 'node scripts/gen-hub-scenes.mjs --check',
    writes: hubScenePages(),
    artifacts: hubScenePages(),
    after: 'chaingraph-assemble',
    share: 'n/a (new 2026-10-07, HUBSCENE-BUILD-1)',
  },
  {
    // FOOTER-INFRA-COLUMN-1 (Tim 2026-09-27, footer plan v2 decision D1(b)): the
    // footer region of every top-level chaingraph/*.html page, rewritten from
    // chaingraph/_page-chrome.mjs buildFooter() by the ONE main-side writer
    // scripts/gen-node-footers.mjs (footer-only normalizeChrome; nav, CSS and body
    // untouched). Scope = the normalizer's auto-scan set minus CHROME_EXEMPT minus
    // the pinned footer-in-script pages (node-page-chrome-baseline.json, decision
    // D4); the CHROME_EXEMPT pages owned by other entries (kernel-vm-explainer.html,
    // chaingraph-hub.html) are therefore never written here. The page list is
    // computed from the directory, so a node page added later joins the set.
    // Ordering: right after chaingraph-assemble, because the footer's "Spec v…"
    // label is read from chaingraph.json, and ahead of every entry that reads
    // node-page links (nav-island's baseline in particular). Writes happen inside
    // the normalizer on a runtime path, so `writes` is declared explicitly.
    // Idempotent: a second pass is byte-identical (gen-node-footers --selftest).
    id: 'node-page-footers',
    regen: 'node scripts/gen-node-footers.mjs',
    gate: 'node scripts/gen-node-footers.mjs --check',
    writes: nodeFooterPages(),
    artifacts: nodeFooterPages(),
    after: 'chaingraph-assemble',
    share: 'n/a (new 2026-09-27, FOOTER-INFRA-COLUMN-1)',
  },
  {
    // S18-FRESHNESS-DURABLE-FIX-1 (mechanism b, 2026-09-17): the §18 digest-freshness
    // self-test's denominator calibration {total, fresh, stale} as a REGEN-OWNED derived
    // artifact. Every prove landing splices a newly proven node into chaingraph.json in a
    // bot commit on main (measured: the regen rewrites ZERO kernel files, so the stale set
    // never moves — only the denominator does); this generator recomputes the descriptive
    // counts with the gate's own computeStaleness() (one canonicalization — _buildid.mjs
    // sourceDigest, never a second) from that same fresh monolith, so the committed
    // calibration and the committed monolith are self-consistent at EVERY commit and
    // check-s18-digest-freshness.test.mjs stops needing a hand-pinned literal bump per
    // landing. Measured cost of the old pins: two hand heals on 2026-09-17 alone (#1923,
    // MAIN-HEAL-S18-FRESHNESS-118-2). ⚖ DESCRIPTIVE ONLY: the ratchet CEILING
    // (scripts/s18-digest-freshness-baseline.json, stale: 133) is NOT this entry's output
    // and the regen never writes it — --update-baseline stays the sole sanctioned tightener
    // (S18-DIGEST-GATE-1), so the regen can never launder a staleness regression. A
    // kernel-edit staleness event (stale +1, no re-prove) still reds the self-test until
    // the canonical writer is re-run with the moved node NAMED. Idempotent by construction:
    // pure function of the committed tree, no wall clock. Ordered after 'chaingraph-assemble':
    // it reads the monolith that the assembler writes in this same pass.
    id: 's18-freshness-calibration',
    regen: 'node scripts/gen-s18-freshness-calibration.mjs --write',
    gate: 'node scripts/gen-s18-freshness-calibration.mjs --check',
    artifacts: ['scripts/s18-freshness-calibration.json'],
    after: 'chaingraph-assemble',
    share: 'n/a (new 2026-09-17, S18-FRESHNESS-DURABLE-FIX-1)',
  },
  {
    // ZK-TRUST-STAGES-GATE-1 (2026-11-03): the trust-model page's trust.* COUNT
    // sentinels (chaingraph/zk-trust-stages.html) join the single-writer set.
    // The count source is the estate inventory recomputed from chaingraph.json
    // (scripts/zk-trust-inventory.mjs) — main-regenerated — so the gate command
    // is advisory-on-PR via the generic ADVISORY_ON_PR categorisation and
    // blocking on main; it is also DERIVED_ROOT-aware (DERIVED_ROOT_GATES
    // below: on merge_group it overlay-reads the queue's ephemeral assembled
    // monolith through derivedResolve). --fix heals ONLY the sentinel spans
    // (writeIfChanged semantics: a second pass over a healed page is a no-op,
    // no wall clock); banned wording on the page is content red the bot cannot
    // heal — the writer holds and the strict gate owns it. The page's prose is
    // hand-authored: this entry is the ONLY writer of its trust.* sentinels
    // (verify-counts' scan list has no trust.* keys — measured at authoring).
    id: 'zk-trust-page',
    regen: 'node scripts/check-zk-trust-page.mjs --fix',
    gate: 'node scripts/check-zk-trust-page.mjs',
    writes: ['chaingraph/zk-trust-stages.html'],
    artifacts: ['chaingraph/zk-trust-stages.html'],
    // Reads the assembled monolith — assembler precedes it in the pass.
    after: 'chaingraph-assemble',
    share: 'n/a (new 2026-11-03, ZK-TRUST-STAGES-GATE-1)',
  },
  {
    id: 'catalog',
    // SO #28's "catalog counts". Python, but ubuntu-latest ships python3 and
    // preflight already shells to python for check_index_sync.py.
    regen: 'python scripts/regen_catalog.py',
    // SITEMAP-MAINSIDE-1 (2026-08-29): this entry's own regen already writes
    // tools.html (and index.html) main-side — SO #35 forbids a PR from doing it
    // again. But preflight.mjs's separate 'Index sync (tools↔homepage)' gate
    // (python scripts/check_index_sync.py --strict --no-color) checks freshness
    // of exactly that pair and was never wired into this file's `gate` field, so
    // it stayed HARD on every PR context regardless — a PR blocked on content it
    // is forbidden to write (blocked #1410/#1411, the pattern this row exists to
    // close). Wiring it here is what makes preflight.mjs's generic string-match
    // ADVISORY_ON_PR categorisation (built from every COVERED .gate) downgrade it
    // on a PR while it stays BLOCKING on main, same as every other entry below.
    gate: 'python scripts/check_index_sync.py --strict --no-color',
    // Measured 2026-08-16 by running the generator in a clean worktree: it writes
    // exactly these. Two phantom paths ('catalog.json', 'data/catalog.json') were
    // listed here before and made `git add --pathspec-from-file` abort — see
    // --check-paths, which now fails on any declared artifact absent from disk.
    artifacts: [
      'mcp/catalog.json', 'mcp/server.json',
      // HUB-COUNT-STALE-SURFACES-1 + SO #47: regen_catalog.py now also writes
      // the description of the .well-known/mcp/server.json twin, from the SAME
      // server_desc template line as mcp/server.json (the twin previously had
      // NO description writer and froze at "501 ... tools" beside its own
      // tool_count: 590). Cross-entry share with 'counts' (verify-counts --fix
      // owns that file's tool_count) is the declare-parity WARN class by design.
      '.well-known/mcp.json', '.well-known/mcp/server.json',
      'llms.txt', 'tools.html', 'index.html',
    ],
    // DERIVED-DECLARE-PARITY-1: Python, so the parity gate's JS write-target
    // parser cannot statically resolve it — mirrors `artifacts` (the same
    // measured-2026-08-16 list above) so the gate has a ground truth instead
    // of refusing this entry outright.
    writes: [
      'mcp/catalog.json', 'mcp/server.json',
      '.well-known/mcp.json', '.well-known/mcp/server.json',
      'llms.txt', 'tools.html', 'index.html',
    ],
    // DERIVED-DEP-MAP-1 reorder (REGEN-COVERED-ORDER-FIX-3): catalog
    // transitively reads chaingraph.json (regen_catalog.py:171 →
    // counts.mjs:123), written by the assembler that now precedes it (B3).
    after: 'chaingraph-assemble',
    share: '15-27%',
  },
  {
    // MCP-ACTIVITY-EMBED-GEN-1 (2026-09-18): the homepage MCP activity panel's
    // baked data. scripts/mcp-activity-embed.mjs rewrites ONE HTML comment in
    // index.html (`<!--MCP-ACTIVITY v1 {...} -->`) from data/mcp-activity.json,
    // so the chart never fetches (CONTRACT §0, zero network after page load).
    // The history file itself is NOT derived — an operator refreshes it by hand
    // with scripts/mcp-activity-sync.mjs (manual, network + token, deliberately
    // outside preflight GATES and outside this set); this entry owns only the
    // embed of whatever bytes are committed.
    // ORDERED AFTER 'catalog' (DERIVED-DEP-MAP-1): regen_catalog.py rewrites the
    // index CTA line (regen_catalog.py:256-261) and preserves the sentinel, so
    // the embed must run AFTER it — a fresh sentinel is then never clobbered by
    // a later whole-line index rewrite in the same pass.
    // 'counts' also writes index.html further down the pass, but only inside
    // COUNT sentinels (verify-counts.mjs's distinct namespace), never this
    // comment — the cross-entry index.html share is the declare-parity WARN
    // class by design, same as catalog↔counts today.
    // Idempotent: pure function of data/mcp-activity.json, no wall clock
    // (--self-test asserts exactly that, two passes byte-identical).
    // ⚠ Gate string is byte-identical to preflight.mjs's own
    // 'Homepage MCP-ACTIVITY sentinel …' GATES entry (no './' prefix): that
    // exact string match is what advisoryGates() uses to downgrade it on a PR
    // and keep it blocking on main. A './scripts/…' spelling would silently
    // leave the gate HARD on every PR — blocked on a file a PR may not write.
    id: 'mcp-activity-embed',
    regen: 'node scripts/mcp-activity-embed.mjs',
    gate: 'node scripts/mcp-activity-embed.mjs --check',
    // DERIVED-DECLARE-PARITY-1: the writeFileSync call site names `htmlPath`, a
    // runtime variable (argv override, default join(ROOT, 'index.html')) — not a
    // static literal — so the declared list is the ground truth, as with 'stats'.
    writes: ['index.html'],
    artifacts: ['index.html'],
    after: 'catalog',
    share: 'n/a (new 2026-09-18, MCP-ACTIVITY-EMBED-GEN-1)',
  },
  {
    id: 'rule-registry',
    regen: 'node scripts/gen-rule-registry.mjs',
    gate: 'node scripts/gen-rule-registry.mjs --check',
    artifacts: ['chaingraph/kernels/data/rule-registry.json'],
    // Measured 2026-08-16: only one commit to date has added an entry file
    // (645f8a54, #1313) and it did NOT co-modify rule-registry.json — that
    // omission is the incident this row exists to fix (RULEREG-TABLE-LAND-1).
    // n=1, so 0% is the full available sample, not a rounded estimate.
    share: '0% (n=1)',
  },
  {
    id: 'stats',
    regen: 'node scripts/sync-stats.mjs --fix',
    gate: 'node scripts/sync-stats.mjs',
    artifacts: ['mcp.html', 'chaingraph/chaingraph-hub.html'],
    // DERIVED-DECLARE-PARITY-1: sync-stats.mjs writes via a `write(relPath, …)`
    // helper called with a variable, not a literal at the writeFileSync call
    // site — unresolvable by static source analysis. Mirrors `artifacts`.
    writes: ['mcp.html', 'chaingraph/chaingraph-hub.html'],
    // DERIVED-DEP-MAP-1 reorder (REGEN-COVERED-ORDER-FIX-3): stats reads
    // chaingraph.json (sync-stats.mjs:89 → counts.mjs:123) and mcp.html —
    // both written earlier in the pass now (report B4/B7).
    after: 'chaingraph-assemble',
    share: '27%',
  },
  {
    // PROMPT-LIBRARY-PAGE-2 (AGENT-REACH-BUILD-SPEC §3.3): prompts.html, the
    // copy-paste prompt library rendered from mcp/showcase-prompts.json (the
    // same SSOT the worker's prompts/list reads) + the mcp.html #workflows
    // table (the recipes source MCP-SUITE-RECIPES-1 reads) + chaingraph.json
    // (mcp_name → tool_id resolution for the tool chips).
    // PROMPTS-BORROW-LABELS-1 (2026-09-24) adds two inputs to the same entry:
    // chaingraph/kernels/index.mjs (read through the new pure helper
    // scripts/lib-chain-runnability.mjs — the same kernel registry the
    // worker's getKernel() dispatch reads) so every "Every chain" row carries
    // its four-state runnability chip (server/partial/browser/reading, the
    // worker's per-step rule applied verbatim), and
    // scripts/copy-hallmarks-baseline.json (read via check-copy-hallmarks's
    // exported battery) so the generator self-validates rendered copy
    // pre-write. Still positioned BEFORE its same-pass readers —
    // infra-registry's scope walk, sitemap-html, sitemap-xml, start-index and
    // nav-island all consume either the page or the published-dirs rootPages
    // entry this page satisfies — and after the writers of what it reads
    // (chaingraph-assemble for the graph; kernels/index.mjs is written by the
    // 'kernel-index' entry, COVERED's position 0, so the run-order edge "this
    // entry reads a fresh kernel index" holds in every full pass; the
    // #workflows table rows are hand-authored prose that the 'stats' count
    // rewrite does not touch). Deterministic: no wall-clock anywhere, so a
    // second pass is byte-identical (idempotency proven by content hash,
    // PROMPT-LIBRARY-PAGE-2, 2026-09-11).
    id: 'prompts-page',
    regen: 'node scripts/gen-prompts-page.mjs',
    gate: 'node scripts/gen-prompts-page.mjs --check',
    writes: ['prompts.html'],
    artifacts: ['prompts.html'],
    after: 'chaingraph-assemble',
    share: 'n/a (new 2026-09-11, PROMPT-LIBRARY-PAGE-2)',
  },
  {
    // AGENT-SKILLS-EXPORT-1 (2026-09-26, PROMPT-INFRA-UNSTAGED item A3): skills/,
    // the Agent Skills export of the same mcp/showcase-prompts.json the entry
    // above renders into prompts.html. One directory per prompt, each holding a
    // SKILL.md in the agentskills.io format, plus a generator-emitted
    // skills/README.md — so nothing under skills/ is ever hand-written and the
    // --check byte-compare covers the whole tree (a hand-committed README inside
    // a generator-owned tree would fail that compare by construction).
    // Its ONLY data input is the hand-authored SSOT (no pass-internal writer),
    // so it carries no `after:` edge; the two modules it imports
    // (scripts/gen-install-links.mjs for the canonical endpoint and one-click
    // links, chaingraph/exporters/_meta.mjs for the §A9 reliance notice) are
    // code, not derived artifacts.
    // Writes are RUNTIME-NAMED (one directory per prompt id), so the write
    // target is declared as the generator-owned TREE it writes inside, the
    // page-md-twins / euc-register directory precedent.
    // prAbsentOk (ai-catalog precedent): the tree BY DESIGN does not exist on a
    // PR checkout — SO #35 single-writer, derived-artifacts-regen.yml writes it
    // on main after merge and a PR is forbidden to commit it. --check-paths
    // skips it in a PR context only; the existence check stays hard on main.
    // Idempotent: every byte is a pure function of the committed SSOT (no wall
    // clock, no network), proven by a second --check pass byte-exact.
    id: 'agent-skills',
    regen: 'node scripts/gen-agent-skills.mjs',
    gate: 'node scripts/gen-agent-skills.mjs --check',
    writes: ['skills'],
    artifacts: ['skills'],
    // REGEN-ESCAPE-GUARD-ALL-PREFIXES-1 (2026-10-10): bare-tree prefix → the stage
    // set is REQUIRED to be the generator's attested write list (see page-md-twins
    // for the full REGEN-ESCAPE-GUARD-BLIND-HEAL-1 rationale).
    writesReport: AGENT_SKILLS_WRITES_REPORT_PATH,
    writesReportRequired: true,
    prAbsentOk: true,
    share: 'n/a (new 2026-09-26, AGENT-SKILLS-EXPORT-1)',
  },
  {
    // INFRA-PAGE-1 (2026-09-08): the derived page registry over every non-tool
    // published page (gen-infra-registry.mjs — scope walk over
    // published-dirs.json, node/tool/chain pages excluded, redirect shims
    // auto-exempt like the nav gate). One entry per tagged page:
    // { path, title, description, category, featured, facts }. Sorted by
    // category then title; no wall-clock field, so a second pass is
    // byte-identical (idempotency proof). Reads every page (like nav-island)
    // and chaingraph.json (node-url exclusion), so it must run AFTER the
    // page/HTML writers it reads within a pass — `after: prompts-page` pins
    // the newest page its scope walk must see.
    // MOVED BEFORE 'counts' (PROMPT-LIBRARY-PAGE-2, merge_group run 34648973207):
    // when a PR legitimately grows the registry (prompts.html entered the scope
    // walk, 201→202), the old infra-registry-AFTER-counts order left the pass's
    // scratch tree non-converged — counts --fix wrote the infra_pages sentinels
    // from the previous registry bytes while infrastructure-page then rendered
    // the new count, and the standalone Count-drift gate red on the merge commit
    // ("DRIFT infrastructure.html data-count=infra_pages expected=201 got=202").
    // The registry is derived (counts.mjs overlay-reads it), so the sentinel
    // writer must consume the FRESH registry: infra-registry → infrastructure-page
    // → counts. Its own inputs (published-dirs.json, page meta tags) are
    // authored or written by ids still ahead of it, so no other edge moves.
    id: 'infra-registry',
    regen: 'node scripts/gen-infra-registry.mjs',
    gate: 'node scripts/gen-infra-registry.mjs --check',
    // write target is a module-level constant path in the generator, not a
    // literal at the call site (counts precedent) — mirrored in `writes`.
    writes: ['data/infra-registry.json'],
    artifacts: ['data/infra-registry.json'],
    after: 'prompts-page',
    share: 'n/a (new 2026-09-08, INFRA-PAGE-1)',
  },
  {
    // INFRA-PAGE-1: infrastructure.html, generated from the registry above
    // (one section per category, one card per registry entry, JSON-LD
    // CollectionPage ItemList, data-count="infra_pages" sentinel). Consumes
    // ONLY data/infra-registry.json — ordered after it. Stays ahead of
    // 'counts' so the sentinel writer sees this page's final sentinel values
    // (see the infra-registry entry's MOVED note).
    id: 'infrastructure-page',
    regen: 'node scripts/gen-infrastructure-page.mjs',
    gate: 'node scripts/gen-infrastructure-page.mjs --check',
    writes: ['infrastructure.html'],
    artifacts: ['infrastructure.html'],
    after: 'infra-registry',
    share: 'n/a (new 2026-09-08, INFRA-PAGE-1)',
  },
  {
    // HUB-FOR-HUBS-1 (2026-09-21): hub-for-hubs.html, the guide-cluster
    // catalog split out of infrastructure.html (130 guide rows had buried the
    // working sections). Consumes ONLY data/infra-registry.json (+ the
    // authored data/infra-copy-overrides.json display-copy table), so it
    // orders after infra-registry like infrastructure-page. Stays ahead of
    // 'counts': the page carries a data-count="guide_pages" sentinel that
    // verify-counts --fix owns (declared in the counts entry below — SO #47).
    id: 'hub-for-hubs-page',
    regen: 'node scripts/gen-hub-for-hubs-page.mjs',
    gate: 'node scripts/gen-hub-for-hubs-page.mjs --check',
    writes: ['hub-for-hubs.html'],
    artifacts: ['hub-for-hubs.html'],
    after: 'infra-registry',
    share: 'n/a (new 2026-09-21, HUB-FOR-HUBS-1)',
  },
  {
    id: 'counts',
    // Count sentinels (<!--COUNT:key-->N<!--/COUNT-->, data-count="key") across
    // every page that publishes one. File list mirrors verify-counts.mjs's own
    // sentinel list + ATTR_RULES targets.
    regen: 'node scripts/verify-counts.mjs --fix',
    gate: 'node scripts/verify-counts.mjs --check',
    artifacts: [
      'docs/index.html', 'index.html', 'start.html', 'about.html',
      'chaingraph/openchain-graph-paper.html', 'sitemap.html', 'tools.html',
      'mcp.html', 'chaingraph/chaingraph-hub.html',
      'chaingraph/zkvm-compute-integrity.html', 'chaingraph/why-openchain-graph.html',
      // chaingraph/proof-coverage-explainer.html carries zk count sentinels and
      // is in verify-counts.mjs's own scan list (line ~208), but was missing
      // here — measured 2026-10-07 (ART281-SUCCESSOR-CONFLICT-MERGE-1):
      // DERIVED-SET-SELFTEST-1's scratch counts regen (--fix) repaired a real
      // sentinel drift on the page and the anti-escape guard rejected the run
      // as a CLASS B escape. SO #47: declared in the same diff as the write.
      'chaingraph/proof-coverage-explainer.html',
      // chaingraph/webmcp-doorways-explainer.html: same SO #47 shape, second
      // instance — WEBMCP-ESTATE-SENTENCE-1 (#2311) added the page to
      // verify-counts.mjs's scan list (nodes.live estate-size sentinel) without
      // declaring it here; measured 2026-10-07 on the same ART281 merge round:
      // the scratch counts regen repaired the page's drifted sentinel and the
      // anti-escape guard rejected the run as a CLASS B escape.
      'chaingraph/webmcp-doorways-explainer.html',
      // fv-explainer.html carries count sentinels too (verify-counts.mjs's own
      // list includes it). Omitting it here made the regen bot's anti-escape
      // guard reject the whole run — "a generator wrote outside the declared
      // set" — which stalled every downstream regen and kept main red.
      // Reconciled against verify-counts.mjs's full 16-file list, not patched
      // one file at a time. (DERIVED-SET-SELFTEST-1, 2026-08-22: this entry
      // used to list the path TWICE — a pure authoring duplicate with zero
      // effect on coveredPaths()'s Set-dedupe, but caught as a genuine
      // within-entry CLASS C finding by check-derived-regen-live.mjs, which
      // treats that shape as always a bug, unlike the cross-entry sharing
      // check-derived-declare-parity.mjs's WARN allows by design. Collapsed
      // to one entry here so that gate can be wired blocking.)
      'fv-explainer.html',
      '.well-known/mcp.json', '.well-known/mcp/server.json', 'mcp/server.json',
      // MCPCARD-SCHEMA-1: the server card's tool_count is an ATTR_RULE-gated
      // mcp.live count (count-rules.mjs), so verify-counts --fix can write the
      // file — declared here per SO #47 or the anti-escape guard rejects the run.
      '.well-known/mcp/server-card.json',
      // HUB-COUNT-STALE-SURFACES-1: mcp/catalog.json's description prose is now
      // ATTR_RULE-gated (key 'manifests' — the catalog entry count regen_catalog
      // itself writes), so verify-counts --fix can write the file. Cross-entry
      // share with 'catalog' is the declare-parity WARN class by design.
      'mcp/catalog.json',
      'llms.txt',
      // CLAIMS-SENTINEL-TIER1-1: verify-counts.mjs's comment-sentinel scan now also covers the
      // five hub hero pages (hubTools.* — audit Q7). SO #47: any write verify-counts.mjs --fix
      // gains must be declared here in the same diff, or the main-side regen's anti-escape guard
      // rejects the whole run exactly like the fv-explainer.html omission above did.
      'guides/dora-operational-resilience-hub.html', 'guides/fraud-risk-hub.html',
      'guides/sme-financial-health-hub.html', 'guides/tradetech-hub.html',
      'guides/capital-markets-settlement-hub.html',
      // HUB-COUNT-STALE-SURFACES-1: the three suite-wide CTA pages, now
      // sentinel-wrapped and in verify-counts.mjs's scan list — same SO #47 rule.
      'guides/agentic-rail-scenario.html', 'guides/baas-programme-scenario.html',
      'tools/92-sca-exemption-mapper.html',
      // INFRA-PAGE-1: infrastructure.html carries a data-count="infra_pages"
      // sentinel now listed in verify-counts.mjs's file list — undeclared here
      // the regen's anti-escape guard would reject the write (SO #47 precedent).
      'infrastructure.html',
      // HUB-FOR-HUBS-1: hub-for-hubs.html carries a data-count="guide_pages"
      // sentinel (key registered in counts.mjs from the same registry) — same
      // SO #47 rule as infrastructure.html above.
      'hub-for-hubs.html',
      // PROMPT-LIBRARY-PAGE-2: prompts.html's data-count="showcase_prompts"
      // sentinel is now in verify-counts.mjs's file list (key registered in
      // counts.mjs) — same SO #47 rule: declare the write or the anti-escape
      // guard rejects the run. Cross-entry share with 'prompts-page' is the
      // declare-parity WARN class by design.
      'prompts.html',
    ],
    // DERIVED-DECLARE-PARITY-1: verify-counts.mjs writes via a `write(rel, …)`
    // helper called mostly with loop/lookup variables (ATTR_RULES `.file`,
    // the HTML-sentinel loop's `rel`), not literals at the call site —
    // unresolvable by static source analysis. Mirrors `artifacts` (already
    // reconciled against verify-counts.mjs's own file list, see comment above).
    writes: [
      'docs/index.html', 'index.html', 'start.html', 'about.html',
      'chaingraph/openchain-graph-paper.html', 'sitemap.html', 'tools.html',
      'mcp.html', 'chaingraph/chaingraph-hub.html',
      'chaingraph/zkvm-compute-integrity.html', 'chaingraph/why-openchain-graph.html',
      'fv-explainer.html',
      '.well-known/mcp.json', '.well-known/mcp/server.json', 'mcp/server.json',
      '.well-known/mcp/server-card.json',
      'mcp/catalog.json',
      'llms.txt',
      'guides/dora-operational-resilience-hub.html', 'guides/fraud-risk-hub.html',
      'guides/sme-financial-health-hub.html', 'guides/tradetech-hub.html',
      'guides/capital-markets-settlement-hub.html',
      'guides/agentic-rail-scenario.html', 'guides/baas-programme-scenario.html',
      'tools/92-sca-exemption-mapper.html',
      'infrastructure.html',
      'hub-for-hubs.html',
      'prompts.html',
    ],
    share: '27%',
    // DERIVED-DEP-MAP-1 reorder (REGEN-COVERED-ORDER-FIX-3): counts reads
    // chaingraph.json (counts.mjs:123) — assembler precedes it now (B7 also
    // fixed: stats reads mcp.html before counts rewrote its sentinels).
    // PROMPT-LIBRARY-PAGE-2 re-pin (merge_group run 34648973207): counts now
    // also consumes data/infra-registry.json (counts.mjs infra_pages overlay
    // read) and the registry-derived sentinels on infrastructure.html — both
    // written within the pass by 'infrastructure-page'. 'infrastructure-page'
    // is the LAST of counts' pass-internal writers, so it pins the edge.
    after: 'infrastructure-page',
  },
  {
    // estate-map, MOVED here by INFRA-PAGE-1 (was array position 2): the
    // generator now also renders the "Infrastructure map" marker block from
    // data/infra-registry.json, so within one regen pass it must run AFTER
    // 'infra-registry' — running it early would render the block from the
    // previous pass's registry bytes, the exact intermediate-commit cascade
    // REGEN-COVERED-ORDER-FIX-3 exists to prevent. It reads suite-map.json,
    // mcp/showcase-prompts.json and agent-kit/kit.json (no pass-internal
    // writers of those), so this edge is the only ordering constraint.
    id: 'estate-map',
    regen: 'node scripts/gen-estate-map.mjs',
    gate: 'node scripts/gen-estate-map.mjs --check',
    artifacts: ['llms.txt'],
    after: 'infra-registry',
    share: '1%',
  },
  {
    id: 'webmcp-manifest',
    // WEBMCP-MANIFEST-1: /.well-known/webmcp.json, emitted from the live WebMCP
    // registration set by the same generator that emits the page registrations
    // (--manifest --write). The directory listing can never claim a tool the
    // pages do not register: --manifest --check recomputes the file from the
    // live adjudication and reds any drift. Deterministic (no timestamps), so
    // two passes over the same tree are byte-identical (idempotency measured:
    // second --write prints "already byte-exact — no write"). The generator
    // reads ONLY committed sources (manifests/, kernels, tool pages, the OT
    // token file) — nothing any COVERED entry writes within a pass, so it has
    // no after: edge; placed after 'counts' per REGEN-COVERED-ORDER-FIX-2, and
    // BEFORE 'ai-catalog' below on purpose: gen-wellknown-catalogs.mjs includes
    // .well-known/webmcp.json in its entries ONLY IF the file exists, so within
    // one regen pass the webmcp.json write must precede the catalog build.
    regen: 'node scripts/gen-webmcp-registrations.mjs --manifest --write',
    gate: 'node scripts/gen-webmcp-registrations.mjs --manifest --check',
    // DERIVED-DECLARE-PARITY-1: the emitter's writeFileSync call site names a
    // module-level constant (MANIFEST_REL), not a literal — mirrors `artifacts`.
    writes: ['.well-known/webmcp.json'],
    artifacts: ['.well-known/webmcp.json'],
    // prAbsentOk (AI-CATALOG-1's precedent): the file BY DESIGN does not exist
    // on a PR checkout (SO #35 single-writer; derived-artifacts-regen.yml writes
    // it on main after merge and a PR is forbidden to commit it) — --check-paths
    // skips it in a PR context only; the existence check stays hard on main.
    prAbsentOk: true,
    share: '0% (new artifact, no co-modification sample yet)',
  },
  {
    // AI-CATALOG-1 (AGENT-REACH-BUILD-SPEC §3.2): Agentic Resource Discovery
    // catalog + RFC 9727 api-catalog. ONE generator, two entries — separate ids
    // so each artifact's freshness is named individually by the workflow, but a
    // single regen command writes both (the second entry's regen is the same
    // command; it is a no-op second pass, byte-identical by construction since
    // the generator is deterministic). ORDERED AFTER 'counts' ON PURPOSE: the
    // generator READS .well-known/mcp.json, which 'counts' writes — it must not
    // run before counts in the regen sequence. It consumes nothing from
    // chaingraph.json, so no `after: chaingraph-assemble` is needed.
    // (WEBMCP-MANIFEST-1: and AFTER 'webmcp-manifest' above — see its comment.)
    id: 'ai-catalog',
    regen: 'node scripts/gen-wellknown-catalogs.mjs',
    gate: 'node scripts/gen-wellknown-catalogs.mjs --check',
    // MCPCARD-SCHEMA-1: the generator writes ALL THREE well-known files on every
    // run (ai-catalog.json, api-catalog, jwks.json). While its output was
    // byte-stable the live-regen selftest saw no "touch" and the single-file
    // declarations passed; the openapi-url fix makes real writes visible, so the
    // full write-set is declared here and in the api-catalog/jwks entries —
    // the three paths are legitimately shared across the three entries.
    artifacts: ['.well-known/ai-catalog.json', '.well-known/ard.json', '.well-known/api-catalog', '.well-known/jwks.json'],
    // prAbsentOk: the artifact BY DESIGN does not exist on a PR checkout (SO #35
    // single-writer; derived-artifacts-regen.yml writes it on main after merge and
    // a PR is forbidden to commit it). --check-paths skips it in a PR context only;
    // the existence check stays hard on main, and freshness stays advisory-on-PR /
    // blocking-on-main via the generic downgrade.
    prAbsentOk: true,
    // Explicit `writes` (counts precedent): the generator has ONE shared regen
    // command for both artifacts, so static resolution attributes BOTH paths to
    // EACH entry — declare the single path each entry owns.
    writes: ['.well-known/ai-catalog.json', '.well-known/ard.json'],
    // AGENT-SKILLS-DISCOVERY-INDEX-1: the catalog links skills/index.json behind an
    // existence probe, so it must run after 'agent-skills' writes that file.
    after: 'agent-skills',
    share: 'n/a (new 2026-09-05, AI-CATALOG-1)',
  },
  {
    id: 'api-catalog',
    regen: 'node scripts/gen-wellknown-catalogs.mjs',
    gate: 'node scripts/gen-wellknown-catalogs.mjs --check',
    artifacts: ['.well-known/api-catalog', '.well-known/ai-catalog.json', '.well-known/ard.json', '.well-known/jwks.json'],
    prAbsentOk: true, // see the ai-catalog entry above
    writes: ['.well-known/api-catalog', '.well-known/ai-catalog.json', '.well-known/ard.json', '.well-known/jwks.json'],
    share: 'n/a (new 2026-09-05, AI-CATALOG-1)',
  },
  {
    // A2A-CARD-SIGN-1 (AGENT-REACH-BUILD-SPEC §3.8): public key of the A2A Signed
    // Agent Card, emitted by the SAME generator as ai-catalog/api-catalog (third
    // write of one regen command — same no-op-second-pass determinism argument).
    // Its INPUT is .well-known/agent-card.json's committed signatures[] (public
    // material only; the PRIVATE key never touches any runner — see the EXCLUDED
    // entry for scripts/sign-agent-card.mjs). ORDERED AFTER 'counts' like its
    // siblings; it consumes nothing from chaingraph.json.
    id: 'jwks',
    regen: 'node scripts/gen-wellknown-catalogs.mjs',
    gate: 'node scripts/gen-wellknown-catalogs.mjs --check',
    artifacts: ['.well-known/jwks.json', '.well-known/ai-catalog.json', '.well-known/ard.json', '.well-known/api-catalog'],
    prAbsentOk: true, // see the ai-catalog entry above
    writes: ['.well-known/jwks.json', '.well-known/ai-catalog.json', '.well-known/ard.json', '.well-known/api-catalog'],
    share: 'n/a (new 2026-09-05, A2A-CARD-SIGN-1)',
  },
  {
    // PAGE-MD-TWINS-1 (AGENT-REACH-BUILD-SPEC §2 wave 2): one generated markdown
    // twin (<page>.md + <link rel=alternate type=text/markdown>) per live node
    // page and chain page. Writes are runtime-named (one twin per page), so the
    // write targets are declared as the two generator-owned trees it writes
    // inside (euc-register/okf directory precedent). ORDERED AFTER
    // 'chaingraph-assemble' (reads chaingraph.json) and BEFORE 'llms-full'
    // (gen-llms-full.mjs imports collectTwinTargets from gen-page-md-twins.mjs,
    // so the twin set must exist before llms-full renders its twin section).
    id: 'page-md-twins',
    regen: 'node scripts/gen-page-md-twins.mjs',
    gate: 'node scripts/gen-page-md-twins.mjs --check',
    writes: ['tools', 'chaingraph'],
    artifacts: ['tools', 'chaingraph'],
    // REGEN-ESCAPE-GUARD-BLIND-HEAL-1 (2026-10-08): the bare-tree prefixes above
    // BLINDED the regen workflow's escape check — `git add -- chaingraph` stages
    // any file an injector drops under the prefix, and a staged file no longer
    // shows as `??` in the stage step's porcelain self-check (measured on
    // pristine main: dispatch 37834014002 GREEN with chaingraph/UNDECLARED-SELFTEST.txt
    // inside the staged diff). Since 2026-09-27 the writer has the narrowing
    // mechanism (REGEN-MANIFEST-ATTEST-1): the generator writes its ACTUAL write
    // list to a tempdir report and --paths stages those files instead of the
    // prefix glob. This entry adopts it, and REQUIRED: a prefix-wide declaration
    // is only safe when the stage set is the generator's own attested write
    // list, so an absent/unreadable report is a LOUD refusal (see
    // entryCommitPaths), never a silent fallback to the blind prefix. The report
    // can only narrow — every reported path is still filtered against
    // artifacts[] and disk here, so the declaration stays the boundary.
    writesReport: PAGE_MD_TWINS_WRITES_REPORT_PATH,
    writesReportRequired: true,
    after: 'chaingraph-assemble',
    share: 'n/a (new 2026-09-08, PAGE-MD-TWINS-1)',
  },
  {
    id: 'llms-full',
    regen: 'node scripts/gen-llms-full.mjs',
    gate: 'node scripts/gen-llms-full.mjs --check',
    artifacts: ['llms-full.txt'],
    // consumes chaingraph.json (node graph) — must run AFTER the assembler (REGEN-COVERED-ORDER-FIX-1)
    after: 'chaingraph-assemble',
    share: '39%',
  },  {
    // EVREG-1 (2026-09-22): the claim-level evidence register. Reads ONLY the
    // hand-authored evidence/claims.src.json plus the committed source surfaces
    // each claim anchors into — it never reads the node graph, so the fan-out
    // coverage gate has no stake in it beyond this decision entry. Writes:
    // evidence/claims.json (the register) and source/<claim-id>.txt
    // (point-in-time snapshots; the directory shape is declared because file
    // names are claim ids, determined at runtime — the euc-register precedent).
    // ⚠ IDEMPOTENT and bot-safe BY DESIGN: the default write path is ADDITIVE —
    // it never rewrites an existing snapshot's WORDING, because a snapshot is
    // EVIDENCE of what the page said at review time. Page wording drift stays
    // RED on main (check-evidence-register.mjs CLAIM_DRIFT, blocking) until a
    // human re-reviews and runs the builder-only
    // `gen-evidence-register.mjs --revalidate=<id>`; the regen bot can add
    // snapshots for new claims but can never launder a drift (the S18 ruling's
    // "the regen can never launder a staleness regression", same shape).
    // ONE self-certifying exception (EVIDENCE-REGISTER-SENTINEL-AUTOREVAL-1,
    // 2026-09-23): a claim anchored on a `COUNT:<key>` sentinel whose line
    // moved ONLY inside `<!--COUNT:...-->N<!--/COUNT-->` spans, with every new
    // number equal to the counts engine's own value (scripts/counts.mjs), is
    // re-snapshotted by the default write path itself (logged
    // SENTINEL_REVALIDATED <id> <old> -> <new>) — a number the engine derives
    // is not human copy and needs no re-review. Wording drift, and any span
    // number the engine does not confirm (SENTINEL_REVAL_REFUSED), still
    // preserve the snapshot and stay red. The engine is imported lazily, ONLY
    // when such a claim's snapshot actually differs from its live line, so the
    // clean regen path above still reads no node graph.
    // No wall clock anywhere in the output — dates come from the hand-authored
    // src (fv-status lesson).
    id: 'evidence-register',
    regen: 'node scripts/gen-evidence-register.mjs',
    gate: 'node scripts/check-evidence-register.mjs',
    writes: ['evidence/claims.json', 'source'],
    artifacts: ['evidence/claims.json', 'source'],
    // REGEN-ESCAPE-GUARD-ALL-PREFIXES-1 (2026-10-10): the `source` half is a bare-tree
    // prefix (runtime-named <claim-id>.txt) → writesReportRequired (see page-md-twins).
    writesReport: EVIDENCE_REGISTER_WRITES_REPORT_PATH,
    writesReportRequired: true,
    share: 'n/a (new 2026-09-22, EVREG-1 — drifts only when a registered claim page changes, which is exactly when it MUST red)',
  },  {
    id: 'sitemap-html',
    regen: 'node scripts/gen-sitemap-html.mjs',
    gate: 'node scripts/gen-sitemap-html.mjs --check',
    artifacts: ['sitemap.html'],
    // consumes chaingraph.json (node graph) — must run AFTER the assembler (REGEN-COVERED-ORDER-FIX-1)
    after: 'chaingraph-assemble',
    share: '91%',
  },  {
    id: 'start-index',
    regen: 'node scripts/gen-start-index.mjs',
    gate: 'node scripts/gen-start-index.mjs --check',
    artifacts: ['start.html'],
    // consumes chaingraph.json (node graph) — must run AFTER the assembler (REGEN-COVERED-ORDER-FIX-1)
    after: 'chaingraph-assemble',
    share: '23%',
  },  {
    // FOOTER-LINKS-REFRESH-1 (2026-11-13): the ROOT-FOOTER (+ ROOT-FOOTER-CSS)
    // sentinel region of every root page in scripts/gen-root-chrome.mjs
    // ROOT_CHROME_PAGES, rewritten from chaingraph/_page-chrome.mjs ROOT_FOOTER by
    // the ONE main-side writer gen-root-chrome.mjs. The root-page twin of
    // 'node-page-footers': a footer change is a one-file template edit and main's
    // regen carries it. Needed because index.html, sitemap.html and tools.html are
    // whole-file main-only paths (catalog / sitemap-html) a PR may not touch, and
    // no other writer refreshed their footer, so a template edit left
    // gen-root-chrome --check red in preflight on main and in the deploy gate.
    // Region writer (REGION_WRITER_IDS): PRs still author these pages. Placed
    // after the whole-file writers of start.html, sitemap.html, index.html and
    // tools.html so their passes cannot leave a stale footer behind it.
    // Idempotent: the writer only rewrites the region, so a second pass is a no-op.
    id: 'root-page-footers',
    regen: 'node scripts/gen-root-chrome.mjs',
    gate: 'node scripts/gen-root-chrome.mjs --check',
    writes: ROOT_CHROME_PAGES,
    artifacts: ROOT_CHROME_PAGES,
    after: 'start-index',
    share: 'n/a (new 2026-11-13, FOOTER-LINKS-REFRESH-1)',
  },  {
    id: 'chain-index',
    regen: 'node scripts/gen-chain-index.mjs',
    gate: 'node scripts/gen-chain-index.mjs --check',
    artifacts: ['chaingraph/chaingraph-hub.html'],
    // consumes chaingraph.json (node graph) — must run AFTER the assembler (REGEN-COVERED-ORDER-FIX-1)
    after: 'chaingraph-assemble',
    share: '8%',
  },  {
    id: 'chaingraph-hub',
    regen: 'node scripts/gen-chaingraph-hub.mjs',
    gate: 'node scripts/gen-chaingraph-hub.mjs --check',
    artifacts: ['chaingraph/chaingraph-hub.html'],
    // consumes chaingraph.json (node graph) — must run AFTER the assembler (REGEN-COVERED-ORDER-FIX-1)
    after: 'chaingraph-assemble',
    share: '8%',
  },  {
    id: 'chainbuilder-catalog',
    regen: 'node scripts/gen-chainbuilder-catalog.mjs',
    gate: 'node scripts/gen-chainbuilder-catalog.mjs --check',
    artifacts: ['chaingraph/data/chain-builder-catalog.gen.js'],
    // consumes chaingraph.json (node graph) — must run AFTER the assembler (REGEN-COVERED-ORDER-FIX-1)
    after: 'chaingraph-assemble',
    share: '2%',
  },  {
    id: 'workbench',
    regen: 'node scripts/gen-workbench.mjs',
    gate: 'node scripts/gen-workbench.mjs --check',
    artifacts: ['chaingraph/workbench/workbench.html'],
    // consumes chaingraph.json (node graph) — must run AFTER the assembler (REGEN-COVERED-ORDER-FIX-1)
    after: 'chaingraph-assemble',
    share: '2%',
  },  {
    id: 'canvas',
    regen: 'node scripts/gen-canvas.mjs',
    gate: 'node scripts/gen-canvas.mjs --check',
    artifacts: ['chaingraph/workbench/canvas.html'],
    // consumes chaingraph.json (node graph) — must run AFTER the assembler (REGEN-COVERED-ORDER-FIX-1)
    after: 'chaingraph-assemble',
    share: '8%',
  },
  {
    // COMPOSER-PLAN-AND-ROOT-WEBMCP-1 (2026-09-05): the committed chain plan-hash
    // set. check-chain-plan-parity.mjs recomputes every chain's §4 plan hash from
    // chaingraph.json with kernels/_hash.mjs (cgCanon + SHA-256); --write emits
    // the set, the gate form is the parity gate in preflight. Consumes
    // chaingraph.json — after the assembler.
    id: 'chain-plan-hashes',
    regen: 'node scripts/check-chain-plan-parity.mjs --write',
    gate: 'node scripts/check-chain-plan-parity.mjs',
    artifacts: ['data/chain-plan-hashes.json'],
    writes: ['data/chain-plan-hashes.json'],
    after: 'chaingraph-assemble',
    share: 'n/a (new 2026-09-05, COMPOSER-PLAN-AND-ROOT-WEBMCP-1)',
  },
  {
    // COMPOSER-PLAN-AND-ROOT-WEBMCP-1 (2026-09-05): session-receipt Merkle fixtures
    // (>= 5 ordered hash lists with expected roots), generated by ONE script and
    // vendored into the worker via generate.mjs so the site routine and the REAL
    // build_session_receipt assert the SAME roots. Consumes nothing from
    // chaingraph.json (the fixture lists are seed-derived).
    id: 'session-root-fixtures',
    regen: 'node scripts/gen-session-root-fixtures.mjs',
    gate: 'node scripts/gen-session-root-fixtures.mjs --check',
    artifacts: ['data/session-root-fixtures.json'],
    writes: ['data/session-root-fixtures.json'],
    share: 'n/a (new 2026-09-05, COMPOSER-PLAN-AND-ROOT-WEBMCP-1)',
  },
  {
    // REGEN-CASCADE-CONSOLIDATE-1 (2026-09-03): this entry used to sit at array
    // position 2, BEFORE both of its within-pass input writers — 'catalog' writes
    // mcp/catalog.json (regen_catalog.py) and 'chaingraph-assemble' writes
    // chaingraph.json. gen-openapi.mjs copies mcp/catalog.json → docs/catalog.json
    // (gen-openapi.mjs:271-273, :334) and builds its paths from chaingraph.json
    // (:64), so ONE --regen pass copied the PRE-regen catalog bytes and committed
    // them; the App-authored push re-triggered the workflow, whose second pass
    // finally saw the fresh catalog and committed a SECOND chore(derived) commit
    // — measured on main: 2cc118d1 (23 files incl. mcp/catalog.json, NOT
    // docs/catalog.json) then b27ed226 34 s later (docs/catalog.json ONLY), and
    // d98ba95b → 3bdf2938 the same shape 44 s apart. Every such INTERMEDIATE
    // commit reddened "OpenAPI freshness" in Scripts Verify (runs 33577615572 /
    // 33579299274: `stale: …/docs/catalog.json`) — false reds that pattern-match
    // the weekend runbook's HALT signature. One pass now runs every input writer
    // first; `after:` pins the LAST of them (check-derived-fanout-coverage.mjs
    // enforces the edge), so a future re-sort cannot silently re-create the
    // two-commit cascade.
    id: 'openapi',
    regen: 'node scripts/gen-openapi.mjs',
    gate: 'node scripts/gen-openapi.mjs --check',
    // docs/catalog.json is a copy of mcp/catalog.json written by this same script
    // (see scripts/gen-openapi.mjs's own header comment), not by regen_catalog.py —
    // undeclared here until ASSEMBLE-ART628-1-FIX2 (2026-08-16), which is why it read
    // as an "escaped" write the first time art-628's tool-count bump made it drift.
    // ⚠ 'catalog' (mcp/catalog.json) must ALSO precede this entry — since the
    // DERIVED-DEP-MAP-1 reorder it sits after 'chaingraph-assemble' with its own
    // enforced `after:` edge, and this entry's edge below still orders it before
    // 'openapi' (check-derived-fanout-coverage.mjs only pins the LAST writer, so
    // the catalog-before-openapi half is array order — do not re-sort it away).
    after: 'chaingraph-assemble',
    artifacts: ['openapi.json', 'docs/openapi.json', 'docs/catalog.json', 'docs/index.html'],
    share: '27%',
  },
  // ── NODE-REGISTRATION FAN-OUT (NODE-FANOUT-REGEN-CLOSE-1, 2026-08-21) ──────
  // Six surfaces that go stale the moment a node appears in chaingraph.json and
  // NOTHING regenerated them, so every registration redded main: art-661 (#1409
  // ⇒ fixed by #1423), art-664 (#1411 ⇒ fixed inside MAIN-UNBLOCK-0821-1),
  // art-665 (#1428 ⇒ fixed by #1430). Three incidents, one day, byte-identical
  // shape each time — a CLASS, not three instances.
  //
  // ⭐ THEY CASCADE, which is why each incident cost ~6 sequential preflight
  // cycles: `gen-euc-register-page --check` is GREEN while the register ENTRY is
  // still missing and only goes red once gen-euc-register has written it
  // (measured on the real pre-#1430 tree 278e0318). A session fixing one surface
  // could not see the next.
  //
  // ⚠ THESE SIX DECLARE DIRECTORIES, NOT FILE LISTS — deliberately. A node
  // registration ADDS files whose names it alone determines
  // (registry/kernel/<kernel_digest>.json, chaingraph/register/<tool_id>.register.json,
  // chaingraph/okf/{tools,computations}/<tool_id>.md). A literal path list can
  // only ever name what existed at declaration time, so the next node's new file
  // would be undeclared and trip the regen workflow's anti-escape guard — the
  // exact incompatibility EXCLUDED cites for registry/lineage. `git add -- <dir>`
  // stages every change beneath it, including the new files, so the guard stays
  // meaningful. Safe here ONLY because each directory is 100% generator-owned:
  // nothing hand-authored lives in any of them.
  //
  // ⭐ `writes:` on four of them is the declaration-parity gate's explicit escape
  // hatch for a write target that is not a static literal
  // (scripts/check-derived-declare-parity.mjs rule 1): these generators build
  // their filenames from a digest or a tool_id at runtime, so no static parse can
  // name them. Declaring the generator-owned DIRECTORY as both the write target
  // and the declared artifact does not weaken that gate — it is a STRONGER
  // statement than a file list, because `git add -- <dir>` provably covers every
  // future name the generator can produce, which is precisely the coverage a
  // literal list loses the moment the next node lands.
  {
    id: 'registry-kernel-resolve',
    // REGISTRY-RESOLVE-STATIC-1. One kernel_digest -> spec_digest resolution
    // record per in-scope kernel; a new node adds a new <hex>.json.
    regen: 'node scripts/gen-registry-kernel-resolve.mjs --write',
    gate: 'node scripts/gen-registry-kernel-resolve.mjs --check',
    // <kernel_digest>.json — name determined at runtime, so declared as its root.
    writes: ['registry/kernel'],
    artifacts: ['registry/kernel'],
    // REGEN-ESCAPE-GUARD-ALL-PREFIXES-1 (2026-10-10): bare-tree prefix →
    // writesReportRequired (see page-md-twins).
    writesReport: REGISTRY_KERNEL_RESOLVE_WRITES_REPORT_PATH,
    writesReportRequired: true,
    share: '100% (3/3 node registrations on 2026-08-21)',
  },
  {
    id: 'registry-absence-tree',
    // REGISTRY-ABSENCE-TREE-BUILD-1. The F2 NEGATIVE half: the ainumbers-simple-v1
    // sorted-key absence tree over registry/kernel/*, published as ONE fixed-path
    // artifact (registry/absence/tree.json). COVERED-safe by construction: pure
    // function of the key set (no wall-clock, no network), byte-identical on a
    // second pass, fixed literal path list — unlike its lineage/errata siblings
    // in EXCLUDED below, nothing here writes an unbounded tile set.
    // ⚠ The lineage BINDING is a different surface with a different writer: the
    // {tree_root, key_count} entry is appended to registry-lineage-records.json
    // by scripts/append-absence-lineage-record.mjs and published via
    // gen-registry-lineage.mjs (EXCLUDED — Sigsum budget + tile paths;
    // "publishing stays a manual/generated run", gen-registry-absence-tree.mjs
    // header — only the ANCHOR is excluded, the append itself is network-free,
    // deterministic and idempotent: COVERED-safe by this entry's own
    // no-wall-clock / no-network / fixed-path criteria).
    // REGISTRY-ABSENCE-LINEAGE-REBIND-1: the regen command CHAINS the append so
    // a main-side regen commit always carries the tree TOGETHER with its
    // binding record — before this chain, a regen could move tree.json's root
    // while nothing appended the matching record, and the two-command
    // append+publish remedy could itself silently JAM (a records file behind
    // the published log made gen-registry-lineage's size-only skip fire). The
    // append reconciles any log-ahead divergence first, so the binding always
    // lands at the next LOG index. The binding half of
    // `gen-registry-absence-tree.mjs --check` (wired directly into preflight.mjs,
    // hard in every context) still goes red BY DESIGN until the publish+anchor
    // command runs — printed with the failure. That is the same deliberate
    // red-until-anchored philosophy as the node-registration gap gate.
    regen: 'node scripts/gen-registry-absence-tree.mjs --write && node scripts/append-absence-lineage-record.mjs',
    gate: 'node scripts/gen-registry-absence-tree.mjs --check',
    artifacts: ['registry/absence/tree.json', 'chaingraph/kernels/registry-lineage-records.json'],
    // Reads the registry/kernel output of registry-kernel-resolve; a stale key
    // set would publish a stale tree. Order is load-bearing, as with euc-register.
    after: 'registry-kernel-resolve',
    share: 'n/a (new 2026-08-30, REGISTRY-ABSENCE-TREE-BUILD-1)',
  },
  {
    id: 'euc-register',
    // EUC-SITE-1. Was EXCLUDED as NON-IDEMPOTENT ("601 wall-clock rewrites per
    // invocation"). ⛔ THAT REASON IS NO LONGER TRUE and the stale exclusion is
    // half of why three nodes redded main: the generator now routes every write
    // through writeIfChanged() and strips the generated_at stamp before
    // comparing, so two consecutive passes over a clean main are byte-identical
    // (re-measured 2026-08-21 by content hash, not by `git status` — a staged
    // file re-modified reads as `MM`, which a porcelain grep misses).
    // MUST run before 'euc-register-page' — that page is derived from these
    // entries and cannot detect its own staleness until they exist.
    regen: 'node scripts/gen-euc-register.mjs',
    gate: 'node scripts/gen-euc-register.mjs --check',
    // <tool_id>.register.json + index.json — names determined at runtime.
    writes: ['chaingraph/register'],
    artifacts: ['chaingraph/register'],
    // REGEN-ESCAPE-GUARD-ALL-PREFIXES-1 (2026-10-10): bare-tree prefix →
    // writesReportRequired (see page-md-twins).
    writesReport: EUC_REGISTER_WRITES_REPORT_PATH,
    writesReportRequired: true,
    share: '100% (3/3 node registrations on 2026-08-21)',
  },
  {
    id: 'euc-register-page',
    // EUC-SITE-1, the page over the entries above. THE CASCADE TAIL: green
    // while the entry is missing, red once it lands. Order is load-bearing.
    regen: 'node scripts/gen-euc-register-page.mjs',
    gate: 'node scripts/gen-euc-register-page.mjs --check',
    // Enforced, not merely intended: check-derived-fanout-coverage.mjs fails if a
    // future re-sort of this array puts the page before the entries it reads.
    after: 'euc-register',
    artifacts: ['euc-register.html'],
    share: '100% (3/3 node registrations on 2026-08-21)',
  },
  {
    id: 'fv-status',
    // FV-AGENTSURFACE-BUILD-1. IDEMPOTENT ONLY SINCE the skip-if-unchanged guard
    // shipped in this same diff — before it, --write restamped wall-clock
    // issued_at/checked_at/expires_at on every invocation, which in an
    // App-authored (workflow-re-triggering) auto-commit chain never converges.
    // ⛔ Do not register a wall-clock generator here without checking that first.
    regen: 'node scripts/gen-fv-status.mjs --write',
    gate: 'node scripts/gen-fv-status.mjs --check',
    // <spec_digest>.json — name determined at runtime.
    writes: ['fv-status'],
    artifacts: ['fv-status'],
    // REGEN-ESCAPE-GUARD-ALL-PREFIXES-1 (2026-10-10): bare-tree prefix →
    // writesReportRequired (see page-md-twins).
    writesReport: FV_STATUS_WRITES_REPORT_PATH,
    writesReportRequired: true,
    share: '100% (3/3 node registrations on 2026-08-21)',
  },
  {
    // PROOFLINKS-GEN-1 (2026-11-13, Anchor Wave C merged in): the reader-facing
    // "Verification artifacts" <details> block of every node page (the node
    // shards intersected with the top-level pages), rendered by scripts/
    // gen-proof-links.mjs from committed artifacts and a kernel digest
    // recomputed from kernel bytes via _buildid.mjs sourceDigest() (SO #34),
    // never read from the page. The block sits above the footer, outside the
    // footer regex, so node-page-footers and this entry cooperate on the same
    // page bytes in different regions (the declare-parity cross-entry WARN
    // class by design, as with counts/openapi). PRs never commit the block:
    // main's single writer does (SO #35), so the gate is advisory on a PR and
    // blocking on main / merge_group like node-page-footers. Writes happen on
    // a runtime path (one region per derived page), so `writes` is declared
    // explicitly; the page list is computed from the shard/page directories,
    // so a node page added later joins the set. Ordered after node-page-footers
    // AND after chaingraph-assemble (it reads compute_proof_ready from the
    // assembled graph). Idempotent: a second pass is byte-identical
    // (gen-proof-links --selftest).
    // REGEN-FIXPOINT-PROOFLINKS-ORDER-1 (2026-11-25): it also links each node's
    // registry/kernel/<digest>.json (registry-kernel-resolve) and its
    // fv-status/<spec_digest>.json (fv-status), and a NEW node's records are
    // first written by those two entries. Placed before them, pass 1 rendered a
    // new node's rows as "not published" and pass 2 healed them: the non-fixpoint
    // that held main's regen red from the art-850 landing (#3222, ae3073df) on.
    // So it sits here, after fv-status, which already runs after
    // registry-kernel-resolve, and node-page-footers / chaingraph-assemble.
    // PROOFLINKS-TOOLS-1 (2026-11-29): the SAME writer and entry now also own
    // the tool pages and the generated scripts/tool-node-map.json. A tool page
    // gets the full block only when a node resolves through the map (node url
    // pathname or manifest tool_id equal to a live node tool_id; page numbers
    // are NOT authoritative), every other tool page gets ONE generic row to
    // ../chaingraph/verify.html. The id keeps its node-page name: preflight's
    // gate comment and check-main-only-paths REGION_WRITER_IDS pin this exact
    // string. The map is committed once by the introducing PR and kept fresh
    // by this regen (a --only pr-autofix run never rewrites it).
    id: 'node-page-proof-links',
    regen: 'node scripts/gen-proof-links.mjs',
    gate: 'node scripts/gen-proof-links.mjs --check',
    writes: PROOF_LINKS_WRITES,
    artifacts: PROOF_LINKS_WRITES,
    after: 'fv-status',
    share: 'n/a (new 2026-11-13, PROOFLINKS-GEN-1; tool pages + map 2026-11-29, PROOFLINKS-TOOLS-1)',
  },
  {
    id: 'integrator-profile',
    // OCG-INTEGRATOR-PROFILE-1. Reads chaingraph.json + CHANGELOG.md + SPEC.md
    // §15 + conformance-roster.html. The roster is deliberately NOT regenerated
    // (see EXCLUDED — it stamps HEAD), so this entry's only moving input in the
    // regen chain is chaingraph.json itself.
    regen: 'node scripts/gen-integrator-profile.mjs',
    gate: 'node scripts/gen-integrator-profile.mjs --check',
    artifacts: ['chaingraph/integrator-profile.html'],
    share: '100% (3/3 node registrations on 2026-08-21)',
  },
  {
    id: 'okf',
    // The OKF companion bundle: two new concept files per node plus the index/
    // log/mandate-type rollups. Widest single fan-out of the six — 8 files
    // drifted for art-665 alone.
    regen: 'node chaingraph/generate-okf.mjs --write',
    gate: 'node chaingraph/generate-okf.mjs --check',
    // one concept file per node under tools/ and computations/, plus rollups.
    writes: ['chaingraph/okf'],
    artifacts: ['chaingraph/okf'],
    // REGEN-ESCAPE-GUARD-ALL-PREFIXES-1 (2026-10-10): bare-tree prefix →
    // writesReportRequired (see page-md-twins).
    writesReport: OKF_WRITES_REPORT_PATH,
    writesReportRequired: true,
    share: '100% (3/3 node registrations on 2026-08-21)',
  },
  {
    id: 'sitemap-xml',
    // SITEMAP-MAINSIDE-1 (2026-08-29): migrates the ORIGINAL SITEMAP-MAIN-REGEN-1
    // exclusion in from DISCOVER-1 territory. sitemap.xml had the HIGHEST measured
    // co-modification skew of any artifact in this file (94%, 124/132 page-adding
    // commits) yet was left PR-side because SO #35's own sequencing (order #35,
    // "sequencing is load-bearing") required the main-side regen workflow to exist
    // and be proven FIRST. It now does (chaingraph-assemble, counts, and six more
    // entries above all landed after it) — this entry closes the last exclusion the
    // row's own header named. Idempotent: gen-sitemap.mjs scans scripts/published-
    // dirs.json's directory set from the filesystem, no wall-clock field.
    regen: 'node scripts/regen-sitemap.mjs',
    gate: 'node scripts/regen-sitemap.mjs --check',
    artifacts: ['sitemap.xml'],
    share: '94% (124/132; the highest measured skew of any artifact in this file)',
  },
  {
    id: 'trust-signals',
    // TRUST-SIGNALS-WELLKNOWN-1 (2026-09-28): the machine-readable digest of
    // facts the public gates already compute, published at
    // /.well-known/trust-signals.json for third parties and trust directories.
    // Single writer on main, exactly like sitemap-xml above: every number is
    // READ from a gate (the §18 coverage/freshness gates' own exported
    // classifiers, the kernel-determinism gate's exit, the published Sigsum
    // lineage record, the Rekor record fixture, the citation-drift baseline,
    // the conformance manifest) — never typed. `commit` is anchored to the
    // newest NON-bot commit (a literal HEAD sha could never reach this
    // workflow's regenerate→zero-drift fixpoint; see the generator header).
    // Reads chaingraph.json, so it must follow 'chaingraph-assemble' in this
    // array's cascade order.
    regen: 'node scripts/gen-trust-signals.mjs',
    gate: 'node scripts/gen-trust-signals.mjs --check',
    artifacts: ['.well-known/trust-signals.json'],
    after: 'chaingraph-assemble',
    share: 'n/a (new 2026-09-28, TRUST-SIGNALS-WELLKNOWN-1)',
  },
  {
    id: 'sitemap-deploy-coverage',
    // SITEMAP-DEPLOY-SPLIT-1 (2026-09-23): the deploy gate's OWN sitemap leg
    // (verify_repo.py check_sitemap "missing from sitemap.xml"), which stayed
    // HARD on pull_request after SITEMAP-MAINSIDE-1 moved the repair main-side
    // — first flatDirs page-adding PR since (#2023) was unlandable: advisory
    // freshness gates passed while this required context reds (run 35881007896).
    // Same artifact, same regen, same single-writer doctrine as 'sitemap-xml'
    // above; registered separately because advisoryGates() matches the exact
    // command string preflight runs. The PR-side downgrade is missing-only and
    // lives in verify_repo.py itself (whitelist of PR proofs, mirroring
    // isMainContext()); departed-page and every other finding stay hard.
    regen: 'node scripts/regen-sitemap.mjs',
    gate: 'python scripts/verify_repo.py',
    artifacts: ['sitemap.xml'],
    after: 'sitemap-xml',  // same artifact + same regen: run strictly after the owning entry (REGEN-CASCADE-CONSOLIDATE-1)
    share: 'same repair chain as sitemap-xml (measured on #2023: post-merge regen adds the URL)',
  },
  {
    id: 'changelog',
    // CHANGELOG-1 (2026-09-21, CONTRACT Amendment A12); SEED-AUTOFILL contract
    // (2026-09-22): the public changelog is a DERIVED artifact — a pure
    // function of the repository's own git history (first-parent merges +
    // reachable tags) and the committed classification in
    // scripts/changelog-seed.json. Local-git-ONLY: no network, no wall
    // clock, so a regen is byte-reproducible at the same HEAD (the two-pass
    // byte-equality proof this file demands ran at authoring). A merge commit
    // absent from the seed is AUTO-CLASSIFIED from its commit subject's
    // conventional prefix (entry marked "(auto)"; a subject with no
    // recognized prefix — today every pr-shaped merge-queue subject — lands
    // in the seed's "Other" section), and the generator NEVER exits on an
    // unknown merge. The old fail-closed-on-unknown rule reds by design
    // every merge-queue evaluation (measured 2026-09-22: 5 of 7 red Scripts
    // Verify runs in the window, plus MERGEQUEUE-GATE-PARITY reding every
    // OTHER open PR) — a standing red per landing, not a prompt. A curated
    // seed line replaces any auto entry at the next regen (edit the seed,
    // regenerate). STILL FAIL-CLOSED, and these reds are real: an
    // unclassified reachable TAG, a seed entry naming a section outside
    // seed.sections, a SHALLOW checkout, and above all a LEAK-GATE hit (the
    // in-generator internal row-ID/owner/session/vendor vocabulary scan —
    // check-copy-hallmarks scans .html only, so this gate is the only leak
    // net CHANGELOG.md has; the self-test leg
    // scripts/gen-changelog.selftest.mjs plants a leak and proves the
    // exit-1 predicate still fires, plus that auto titles sanitize
    // row-ID-soaked subjects). The generated file carries its own header
    // scope note: changelogs derived from merge commits UNDER-REPORT,
    // because direct pushes and post-merge regen-bot commits are invisible
    // to them.
    regen: 'node scripts/gen-changelog.mjs',
    gate: 'node scripts/gen-changelog.mjs --check',
    writes: ['CHANGELOG.md'],
    artifacts: ['CHANGELOG.md'],
    share: 'n/a (new 2026-09-21, CHANGELOG-1)',
  },
  {
    id: 'nav-island',
    // REGEN-COVERED-ORDER-FIX-4 (2026-09-06, main 60bb7dff red: "debt-ledger was
    // stale after pass 1 and fresh after pass 2"): nav-island now runs BEFORE
    // debt-ledger. gen-debt-ledger.mjs reads every *-baseline.json, including
    // scripts/nav-island-baseline.json this entry prunes, so the ledger must
    // follow the prune. debt-ledger's own write is one region inside
    // fv-explainer.html (a table, never a page or a nav link), so reachability
    // does not depend on it and nav-island need not follow it. Edge recorded in
    // workspace scripts/check-incident-replays.mjs (covered-order fixture).
    // DERIVED-DEP-MAP-1 reorder (REGEN-COVERED-ORDER-FIX-3): moved from the
    // head of the array (was position 4, before every html writer). The check
    // READS every *.html (check-nav-reachability.mjs:131,141) plus
    // chaingraph.json (:186), so it must run AFTER all of them — earliest
    // position yet widest read set (report B5/B6). The baseline is the
    // allowlist of by-design island pages. A new page that is reachable
    // REMOVES entries; one that is not ADDS them. Either way the baseline is
    // shared state every page-adding shard rewrites.
    // --prune, NOT --update: regen may only remove entries that became
    // reachable. --update accepts every current island and would baseline an
    // unlinked page within a minute of it landing (bot commit 130b63db did).
    regen: 'node scripts/check-nav-reachability.mjs --prune',
    // ⚠ --baseline-check ONLY. The plain command (new-island detection) is a
    // content gate, hard in every context — it is NOT a derived-artifact gate
    // and must never be listed here, or a PR that ships an unlinked page goes
    // green (PR #1309, 2026-08-16, chaingraph/integrator-profile.html).
    gate: 'node scripts/check-nav-reachability.mjs --baseline-check',
    artifacts: ['scripts/nav-island-baseline.json'],
    after: 'chaingraph-assemble',
    share: '57%',
  },

  {
    // MANIFEST-EXAMPLES-ANNOTATIONS-1 (2026-09-19): single writer (SO #47) for the
    // five additive fixture-backed manifest keys (input_example / output_example /
    // example_execution_hash / author / license) + mcp_tool_definition.annotations.
    // Reads COMMITTED fixture vectors only (nothing invented, SO #34c); writes
    // manifests/*.json in row-gated batches (pending ceiling carried inside the
    // generator). Byte-exact by construction: --check 0 drift at 1185 manifests.
    // No ordering constraint: consumes only committed bytes, no COVERED output.
    id: 'manifest-examples',
    // --write is REQUIRED here: this generator's default mode is report-only
    // (its own usage doc: "report (no writes) + census"), so a bare regen
    // declared a no-op writer — the exact missing-flag shape DERIVED-SET-SELFTEST-1
    // exists to catch, and it did (2026-09-19, ORCH-146).
    // --landed-only is REQUIRED here too (MAIN-REGEN-OPENAPI-FIXPOINT-1, 2026-09-19):
    // bare --write ignored the ratchet baseline and materialized all 1060 pending
    // manifests (batches 2-10 scope) into the tree, and the openapi entry — which
    // reads manifests/ — failed the fixpoint (run 35429389634). The automated regen
    // must never advance the batch frontier; batch PRs own it via --limit +
    // --update-baseline on bare --write.
    regen: 'node scripts/gen-manifest-examples.mjs --write --landed-only',
    gate: 'node scripts/gen-manifest-examples.mjs --check',
    // tree writer (1185 manifests, batch-gated): explicit writes: ground truth for
    // the static parser (declare-parity), mirroring artifacts
    writes: ['manifests/'],
    artifacts: ['manifests/'],
    // REGEN-MANIFEST-ATTEST-1 (2026-09-27): the COMMIT pathspec emitted by --paths for
    // this entry is the writer's ACTUAL write list of its last --write run (the temp-dir
    // report at WRITES_REPORT_PATH, written by the generator itself), not the static
    // glob alone — so the bot's chore(derived) commit NAMES each rewritten manifest
    // instead of sweeping all of manifests/ under a glob that attests no specific file.
    // Measured cause (commit bfec8c3a): that glob covered the writer's rewrite of the
    // hand-authored manifests/art-693-*.manifest.json — the "unattested own commit"
    // ORCH-316 flagged. Report absent (no --write in this checkout) → the declared glob
    // is the fallback; report paths outside artifacts[] are ignored — the declaration
    // stays the boundary, the report can only narrow what this run stages.
    writesReport: WRITES_REPORT_PATH,
    share: 'n/a (new 2026-09-19, MANIFEST-EXAMPLES-ANNOTATIONS-1)',
  },
  {
    // FEED-TWINS-1 (2026-09-22): the RSS 2.0 change feed. Single writer (SO #47):
    // gen-rss.mjs renders rss.xml from PUBLIC LOCAL SIGNALS ONLY — the merged tool
    // manifest's (mcp/server.json) regen_catalog-maintained `last_updated` date plus
    // release-shaped `v<digit>*` git tags. ⛔ Never scraped from HTML, never derived
    // from chaingraph.json, never sourced from board/ — the generator deliberately
    // contains no node-graph reference, so it is NOT node-sensitive
    // (NODE-FANOUT-REGEN-CLOSE-1's heuristic classifies it out) and needs no
    // `after:` edge: it consumes only committed bytes and local git. Idempotent by
    // construction and wall-clock-free: lastBuildDate = the newest item date, so a
    // second pass on the same committed tree is a zero diff (measured by content
    // hash per this file's own law). rss.xml escapes copy-hallmarks and the egress
    // scans (both HTML-only) — the COVERED gate's GATES entry (preflight.mjs,
    // FEED-TWINS-1) plus its --self-test leg are the only net over this surface.
    id: 'rss',
    regen: 'node scripts/gen-rss.mjs',
    gate: 'node scripts/gen-rss.mjs --check',
    // Explicit `writes:` (declare-parity): names the real, default-path write
    // target, exactly what the field is for.
    writes: ['rss.xml'],
    artifacts: ['rss.xml'],
    share: 'n/a (new 2026-09-22, FEED-TWINS-1)',
  },
  {
    // RECEIPT-BUNDLE-PUBLISH-1 (2026-10-22): one RECEIPT-BUNDLE v0.1 file per live
    // node whose receipt the §18 digest-freshness check classes FRESH, plus an
    // index.json. A thin wrapper over receipt-bundle-build.mjs (no bundle logic of
    // its own); scope is computeStaleness() from check-s18-digest-freshness.mjs, so a
    // stale receipt is never published. Anchor = the published registry-lineage
    // checkpoint, and per RECEIPT-BUNDLE §3.4 every bundle and the index say the log
    // half commits to that checkpoint, not to the receipt. Zero network, no prover,
    // no wall clock: --write twice is a zero diff. Runtime-named files inside one
    // generator-owned tree, so the stage set is the attested writes report
    // (REGEN-ESCAPE-GUARD-ALL-PREFIXES-1) and the tree is prAbsentOk (SO #35: the
    // PR never commits it; main's regen writes it after merge).
    id: 'receipt-bundles',
    regen: 'node scripts/gen-receipt-bundles.mjs --write',
    gate: 'node scripts/gen-receipt-bundles.mjs --check',
    writes: ['chaingraph/receipt-bundles'],
    artifacts: ['chaingraph/receipt-bundles'],
    writesReport: RECEIPT_BUNDLES_WRITES_REPORT_PATH,
    writesReportRequired: true,
    prAbsentOk: true,
    // reads chaingraph.json (node scope + receipts) — must run AFTER the assembler
    after: 'chaingraph-assemble',
    share: 'n/a (new 2026-10-22, RECEIPT-BUNDLE-PUBLISH-1)',
  },
  {
    // REGEN-QUARANTINE-PRUNE-1 (2026-11-23): the §18 recompute-equality QUARANTINE
    // PRUNE — the main-side follow-up that never had an owner. Both 2026-11-23
    // quarantine causes (art-350, art-713) say "DELETE this entry in the follow-up
    // that lands the re-spliced monolith", and the re-splice happens ONLY on main
    // (derived-artifacts-regen.yml), so no PR could ever do it: each stale entry
    // redded main's §18 gate ("quarantined, but its receipt REPRODUCES now") until
    // a hand heal row landed (Scripts Verify runs 45250735999 / 45270542853, each
    // pausing lineage-arm and merge-lane). This entry closes the loop in the SAME
    // bot commit: it re-runs the §18 gate (scripts/check-recompute-equality.mjs
    // --json, ~8 s over the estate) as its own process and deletes exactly the
    // entries that gate reports as cured ("quarantined, but its receipt REPRODUCES
    // now"). ⛔ The ratchet's own law is untouched and mechanically enforced by the
    // helper: counts only go DOWN — it can never add an entry, edit a cause or
    // re-order; a non-reproducing entry stays verbatim; the file is written only
    // when at least one entry goes (byte-identical serialization pinned by the
    // helper's self-test); malformed check output fails closed with no write. The
    // decision of WHAT reproduces stays entirely with check-recompute-equality.mjs.
    // LAST in the array — the prune must see the fully regenerated tree (its input
    // is the post-assemble monolith every earlier entry helped produce), and
    // runRegenPass executes COVERED in array order; the after: edge pins the
    // previous tail and is mechanically enforced by check-derived-fanout-coverage.mjs.
    // prAbsentOk does NOT apply: the quarantine file is committed and present on
    // every PR checkout. Not DERIVED_ROOT-aware by the same rule as the §18 gate
    // itself (it reads the checkout's committed bytes), so in ephemeral mode
    // --verify SKIPS it as main-regen-owned (MERGEGROUP-DERIVED-REGEN-FIX-1).
    id: 'recompute-quarantine-prune',
    regen: 'node scripts/prune-recompute-quarantine.mjs',
    gate: 'node scripts/prune-recompute-quarantine.mjs --check',
    writes: ['scripts/recompute-equality-quarantine.json'],
    artifacts: ['scripts/recompute-equality-quarantine.json'],
    after: 'receipt-bundles',
    share: 'n/a (new 2026-11-23, REGEN-QUARANTINE-PRUNE-1)',
  },
  {
    id: 'debt-ledger',
    // DEBT-LEDGER-1 (0xAlpha/2026-08-21-mechanical-verification-audit.md
    // Finding 3): owns ONE self-delimited region of fv-explainer.html
    // (`<!-- GEN:DEBT-LEDGER:START -->...:END -->`), independent of the
    // `<!--COUNT:-->` sentinels the 'counts' entry above already owns on
    // this same page — same "two generators, two regions, one shared file"
    // pattern as 'chain-index' and 'chaingraph-hub' both declaring
    // chaingraph/chaingraph-hub.html below.
    // REGEN-PRUNE-ORDER-BEFORE-DEBT-LEDGER-1 (2026-11-24): LAST in the array,
    // now pinned after recompute-quarantine-prune (was after nav-island, which
    // still precedes it by array order): the ledger counts every ratchet file,
    // including scripts/recompute-equality-quarantine.json that the prune may
    // shrink in the same pass, so it must see the pruned state (60bb7dff incident).
    regen: 'node scripts/gen-debt-ledger.mjs --write',
    gate: 'node scripts/gen-debt-ledger.mjs --check',
    artifacts: ['fv-explainer.html'],
    after: 'recompute-quarantine-prune',
    share: 'n/a (new 2026-08-21, DEBT-LEDGER-1)',
  },
];

/**
 * ⛔ DELIBERATELY EXCLUDED — each with the measured reason. Kept here so a future
 * session reads the omission as a decision rather than an oversight.
 *
 * ⭐ `script` (NODE-FANOUT-REGEN-CLOSE-1) is the MACHINE-READABLE half: the repo-
 * relative generator path, so scripts/check-derived-fanout-coverage.mjs can prove
 * that EVERY preflight `--check` generator which reads the node graph is
 * classified — COVERED or EXCLUDED, never merely absent. Absence was the whole
 * defect: gen-euc-register sat here under a reason that had stopped being true,
 * and five other node-sensitive generators appeared in neither list, so three
 * consecutive node registrations redded main with nobody able to see why.
 * ⛔ A new node-sensitive `--check` generator with no entry in either list now
 * fails that gate. Prose alone never caught this and never will.
 */
export const EXCLUDED = [
  {
    what: 'scripts/sync-scene-kit.mjs (scene-kit gate — SCENE-REQUIRED-GATE-1 + SCENE-PACKET-ARROW-LINT-1)',
    script: 'scripts/sync-scene-kit.mjs',
    share: 'n/a — a gate, not a generator',
    why: 'NOT A GENERATOR. It reads the node graph only to scope its advisories to the PR '
       + 'changed-set (resolveChangedScope, exactly as the copy gate consumes it): which pages '
       + 'are new or grew past the scene threshold, and which scenes are new or byte-differ '
       + 'from the base ref. The scene-kit regions it verifies are HAND-AUTHORED page content '
       + 'marked SCENE-KIT:v1 — they derive from scripts/lib/scene-kit.mjs (a static lib), '
       + 'not from chaingraph.json, so no node registration can make them stale and no regen '
       + 'closes on one. Its writes are the explicit --write lane (the same hand-authored '
       + 'regions) and temp-dir self-test fixtures. Listed so the fan-out coverage gate reads '
       + 'a decision, not a gap. Seat-ruled fence extension (ORCH-389, 2026-10-03): the '
       + 'classification rides the row whose preflight amendment surfaced the script — '
       + 'gate-named remedy, disclosed in the PR body and on the channel.',
  },
  {
    what: 'scripts/check-infra-registry.mjs (INFRA-PAGE-1 gate)',
    script: 'scripts/check-infra-registry.mjs',
    share: 'n/a — a gate, not a generator',
    why: 'NOT A GENERATOR. It reads chaingraph.json only to EXCLUDE node pages from the '
       + 'page-derived scope (the same negative half the nav gate applies), and it reads every '
       + 'in-scope page for its ain:category meta. It has no regen mode and writes no repo '
       + 'artifact: its only writeFileSync targets are temp-dir self-test fixtures (removed on '
       + 'exit). The derived artifact it verifies, data/infra-registry.json, is COVERED above '
       + '(id infra-registry). Listed so the fan-out coverage gate reads a decision, not a gap.',
  },
  {
    what: 'consume-vow evidence reads (via scripts/check-vow-vs-code.mjs)',
    script: 'scripts/check-vow-vs-code.mjs',
    share: 'n/a -- the gate writes nothing at all (measured 2026-08-28: read-only source scan; the only writeFileSync targets its own baseline JSON, which is not derived from the node graph)',
    why: 'READ-ONLY STATIC LINT, not a generator. It READS chaingraph/graph/nodes/<id>.json solely to check the declared consumes[] evidence for consume-vow language in kernels (VOW-VS-CODE-LINT-1); it has no regen mode, no artifact output, and is idempotent by construction (zero writes). Classification demanded by NODE-FANOUT-REGEN-CLOSE-1; a MEASURED reason, not a shrug.',
  },
  {
    what: 'chaingraph/clause-edges/index.json (via scripts/gen-clause-edge-report.mjs)',
    script: 'scripts/gen-clause-edge-report.mjs',
    share: '0% — no drift on a real node registration (measured on tree 278e0318, art-665)',
    why: 'NON-IDEMPOTENT wall-clock "generated_at". Re-measured 2026-08-21 by content hash on the real '
       + 'art-665 fixture: a node registration does NOT drift it, so it is not part of the node fan-out '
       + 'class this file now covers. Revisit only if it grows a writeIfChanged() guard like the EUC '
       + 'register did.',
  },
  {
    what: 'chaingraph/clause-edges page (via scripts/gen-clause-edge-report-page.mjs)',
    script: 'scripts/gen-clause-edge-report-page.mjs',
    share: '0% — no drift on a real node registration (measured on tree 278e0318, art-665)',
    why: 'IDEMPOTENT, but derived from the clause-edge report immediately above, which is excluded for '
       + 'wall-clock non-idempotency. Regenerating the page while its data source is frozen would publish a '
       + 'page describing a report main never refreshed — the two move together or not at all.',
  },
  {
    what: 'chaingraph/conformance-roster.html (via scripts/gen-ocg-conformance-roster.mjs)',
    script: 'scripts/gen-ocg-conformance-roster.mjs',
    share: '0% — no drift on a real node registration (measured on tree 278e0318, art-665)',
    why: 'LIVENESS STAMP OF HEAD — the strongest exclusion in this list. The page records "the §15 gates ran '
       + 'clean on main at commit <sha>" plus a run date, so a write-mode run on main ALWAYS diffs (HEAD just '
       + 'moved). The regen workflow pushes with an App token, which re-triggers the workflow, which sees a '
       + 'new HEAD, which diffs again: an unbounded commit chain, not a convergent one (measured 2026-08-21 — '
       + 'the generator rewrote 87c01d2e -> 770f069a on an otherwise-clean tree). Worse than churn, it is a '
       + 'SELF-ATTESTED PROVENANCE CLAIM (SO #34): auto-restamping would assert a gate result for a commit at '
       + 'which no session ran those gates. This page stays a deliberate, dated, human-run assessment.',
  },
  {
    what: 'chaingraph/kernels/*.kernel.mjs identity stamps (via chaingraph/kernels/gen-kernel-identity.mjs --write)',
    script: 'chaingraph/kernels/gen-kernel-identity.mjs',
    share: 'n/a — node-local, authored by the build row',
    why: 'TWO independent reasons. (1) NODE-LOCAL, not shared: SO #28 leaves a node\'s own identity shard to '
       + 'the K row that builds it, and kernel-preflight.mjs + NODE-COMPLETENESS-GATE-1 already block a PR '
       + 'that omits one. (2) ITS WRITE PATH TARGETS chaingraph.json, which has a DIFFERENT single writer '
       + '(assemble-chaingraph.mjs, COVERED id chaingraph-assemble) — two writers on one artifact is the '
       + 'defect SO #35 exists to prevent. ⚠ Measured 2026-08-21 on clean main: `--write` currently CRASHES '
       + '(SyntaxError, its raw text-splice produces invalid JSON at gen-kernel-identity.mjs:323) while '
       + '`--check` passes. Recorded as a finding, not fixed here — out of this row\'s fence.',
  },
  {
    what: 'manifests/*.manifest.json (via scripts/generate-node-manifest.mjs)',
    script: 'scripts/generate-node-manifest.mjs',
    share: 'n/a — node-local, authored by the build row',
    why: 'NODE-LOCAL by CONTRACT (repo/CLAUDE.md §Wave Completion #1): one manifest per tool, written by the '
       + 'row that adds the tool. Its preflight gate is a dry-run (--all --check) over manifests already '
       + 'committed, and it has no whole-estate write mode to run here.',
  },
  {
    what: 'manifests/*.manifest.json input_schema blocks (via scripts/gen-input-schemas.mjs)',
    script: 'scripts/gen-input-schemas.mjs',
    share: 'n/a — node-local, same artifact family as the MFSTGEN-1 entry above',
    why: 'NODE-LOCAL (MANIFEST-SCHEMA-BACKFILL-1): derives one input_schema per tool from THAT kernel\'s '
       + 'measured reads. Its preflight gate (--check) is a read-only freshness verification, and writes '
       + 'happen only on an explicit row-driven --write over per-node disjoint files (one kernel each) — '
       + 'no whole-estate write mode to run on main. The kernel-fix row that changes a kernel\'s reads '
       + 'owes the regen of its own manifest in the same PR; gen-input-schemas.mjs --check enforces that.',
  },
  {
    what: 'manifests/*.manifest.json desired-state deltas (via scripts/apply-manifests.mjs)',
    script: 'scripts/apply-manifests.mjs',
    share: 'n/a — a declarative APPLIER (MANIFEST-APPLY-1), not a node-derived generator',
    why: 'MEASURED not a node-graph reader (2026-09-22): its only inputs are manifests/*.manifest.json, '
       + 'scripts/manifests.desired.json and its own baseline scripts/manifest-apply-baseline.json — zero '
       + 'reads of chaingraph.json or the node graph. The single chaingraph.json mention in its header is '
       + 'the FENCE statement ("never writes chaingraph.json, single-writer"), prose, not an I/O path; it '
       + 'matched this classifier only because classification here is by source text. Writes only '
       + 'assignments declared in the overlay, in explicit --apply mode, minimal-delta (whole-file rewrites '
       + 'refused); its gate is MANIFEST-APPLY-GATE-1 (canonical-form + overlay drift, down-only baseline). '
       + 'Nothing it does can drift when a node registers — listed so the coverage gate reads a decision, not a gap.',
  },
  {
    what: 'chaingraph/kernel-vm.html (via chaingraph/vm/scripts/gen-kernel-vm-html.mjs)',
    script: 'chaingraph/vm/scripts/gen-kernel-vm-html.mjs',
    share: '0% — no drift on a real node registration (measured on tree 278e0318, art-665)',
    why: 'IDEMPOTENT and safe, but it reads the VM surface rather than the node roster: a node registration '
       + 'produced zero drift on the real art-665 fixture. Left out to keep the auto-commit set to writers '
       + 'with a MEASURED reason to be there (its sibling gen-kernel-vm-explainer.mjs IS covered — that one '
       + 'does track the kernel roster). Cover it the day a measurement shows it drifting.',
  },
  {
    what: 'chaingraph/runners/* (via scripts/gen-chain-runners.mjs)',
    script: 'scripts/gen-chain-runners.mjs',
    share: '0% — no drift on a real node registration (measured on tree 278e0318, art-665)',
    why: 'Drifts on CHAIN changes, not node registrations (measured: zero drift for art-665). Chain changes '
       + 'are out of the main-side auto-writer\'s scope by design — assemble-chaingraph.mjs REFUSES any '
       + 'graph/chains/ diff and those land through an explicit ASSEMBLE/LAND row. It also injects links into '
       + 'pages outside its own directory, so its write set is not cleanly declarable, and a wrong '
       + '`artifacts` declaration takes down every other artifact\'s regen in the same run (SO #47).',
  },
  {
    what: 'chaingraph/agentic-payments map output (via scripts/gen-agentic-payments-map.mjs)',
    script: 'scripts/gen-agentic-payments-map.mjs',
    share: '0% — no drift on a real node registration (measured on tree 278e0318, art-665)',
    why: 'Tracks a curated topic map, not the node roster — zero drift on the real art-665 fixture. Its own '
       + 'header already states it writes no file in this shared set.',
  },
  {
    what: 'output-contract sidecars (via scripts/gen-output-schema.mjs)',
    script: 'scripts/gen-output-schema.mjs',
    share: '0% — no drift on a real node registration (measured on tree 278e0318, art-665)',
    why: 'Derived from kernel FIXTURES, not from chaingraph.json membership — a node registering with its '
       + 'fixtures already committed produces no drift (measured). The sidecar moves when a fixture moves, '
       + 'which is a kernel-row event the K row owns.',
  },
  {
    what: 'scripts/check-node-complete.mjs (NODE-COMPLETENESS-GATE-1)',
    script: 'scripts/check-node-complete.mjs',
    share: 'n/a — a gate, not a generator',
    why: 'NOT A GENERATOR. It reads the node graph and matches the --check heuristic, but its only '
       + 'writeFileSync is the --update-baseline path, deliberately human-invoked. There is no derived '
       + 'artifact here for main to own. Listed so the coverage gate reads it as a decision, not a gap.',
  },
  {
    what: 'scripts/renumber-node.mjs (manual node-rename tool)',
    script: 'scripts/renumber-node.mjs',
    share: 'n/a — a manual tool, not a derived-artifact generator',
    why: 'NOT A DERIVED GENERATOR. It is a human-invoked rename helper: it moves and rewrites one '
       + 'unenrolled node\'s own source files (shard, page, kernel, proptest, fixtures, reservation) and '
       + 'restamps them through gen-kernel-identity. It never writes a shared derived artifact '
       + '(chaingraph.json, meta, index.mjs, catalogs) and refuses an enrolled node, so there is nothing '
       + 'for main\'s regen to own and no regen command that could converge. Listed so the fan-out gate '
       + 'reads a decision rather than a gap.',
  },
  {
    what: 'scripts/check-derived-declare-parity.mjs (DERIVED-DECLARE-PARITY-1)',
    script: 'scripts/check-derived-declare-parity.mjs',
    share: 'n/a — a gate, not a generator',
    why: 'NOT A GENERATOR — measured, not assumed. A grep for writeFileSync/writeFile in this script '
       + 'returns 4 hits and every one is inert: two are comments, one is the DETECTION REGEX it uses '
       + 'to find writes in OTHER generators, and one is an error string. Zero are write calls. That '
       + 'distinction is the whole point of the entry — the script statically PARSES other generators\' '
       + 'sources to assert each COVERED entry declares everything it writes, so it reads the node graph '
       + 'transitively through COVERED and trips the coverage heuristic while producing no artifact for '
       + 'main to own. Nothing about it can go stale, and covering it would be incoherent: there is no '
       + 'regen command that could converge. Listed so the fan-out gate reads a decision rather than a '
       + 'gap — same shape and same reason as check-node-complete.mjs directly above.',
  },
  {
    what: 'scripts/assemble-chaingraph.selftest.mjs (ASSEMBLE-CHAIN-CLASSIFY-1 / ASSEMBLE-LAND-STRUCTURAL-1)',
    script: 'scripts/assemble-chaingraph.selftest.mjs',
    share: 'n/a — a paired self-test, not a generator',
    why: 'NOT A GENERATOR — it is the mutation/tamper proof for assemble-chaingraph.mjs\'s classifier, the '
       + 'same CONTROL class the fan-out gate already skips structurally for *.test.mjs. It matched the '
       + 'heuristic only from ASSEMBLE-LAND-STRUCTURAL-1 onward, when case 20 gained a literal \'--check\' '
       + 'token: it spawns the real assembler as a child process to prove --land-structural is refused under '
       + '--check, and CHECK_FLAG_RE cannot tell an argv token it PASSES from a freshness mode it PUBLISHES. '
       + 'It reads the node graph (chaingraph.meta.json, graph/nodes, chaingraph.json) because its fixtures '
       + 'are live shards by design, and it reads chaingraph.json only to assert byte-length INVARIANCE '
       + 'across a refused run. Measured, not assumed: its four writeFileSync calls all target a throwaway '
       + 'mkdtemp board fixture that its own finally-block removes, and it has no --check mode and no repo '
       + 'write path at all, so there is no derived artifact for main to own and no regen command that could '
       + 'converge. Listed so the fan-out gate reads a decision rather than a gap — same shape and same '
       + 'reason as check-node-complete.mjs and check-derived-declare-parity.mjs above.',
  },
  {
    what: 'registry/lineage/** (via scripts/gen-registry-lineage.mjs — REGISTRY-LINEAGE-RETRY-1)',
    script: 'scripts/gen-registry-lineage.mjs',
    share: 'n/a',
    why: 'UNBOUNDED PATH SET, not a fixed rewrite-in-place file list: the C2SP tlog-tiles layout deliberately '
       + 'leaves a stale partial-tile file in place and writes a NEW filename at a new `.p/<W>` path on every '
       + 'single record append (gen-registry-lineage.mjs:54-55, by design — old partials stay valid historical '
       + 'artifacts). A literal `artifacts` list can only ever cover the paths that exist at declaration time. '
       + 'The regen workflow\'s anti-escape guard (.github/workflows/derived-artifacts-regen.yml, "Stage by '
       + 'explicit pathspec, and prove nothing escaped the set") runs `git status --porcelain -- .` over the '
       + 'WHOLE working tree after staging the declared paths — the next legitimate lineage-record append would '
       + 'create an undeclared file and fail that check, taking down every other shared artifact\'s regen in '
       + 'the same run, not just this one. `--check` (read-only, recomputes and verifies the on-disk tree '
       + 'against the published checkpoint) is still wired into scripts/preflight.mjs directly — that path is '
       + 'safe because it never writes. A future session may reconsider COVERED registration if the layout '
       + 'moves to a fixed-name append log, or if the anti-escape guard is scoped to a declared-prefix check.',
  },
  {
    what: 'registry/errata/** (via scripts/gen-registry-errata.mjs — REGISTRY-ERRATA-RETRY-1)',
    script: 'scripts/gen-registry-errata.mjs',
    share: 'n/a',
    why: 'SAME UNBOUNDED-PATH-SET incompatibility as registry/lineage/** immediately above (identical C2SP '
       + 'tlog-tiles layout, identical anti-escape-guard hazard on the next tile-adding append) — PLUS a second, '
       + 'independent reason COVERED registration would be actively harmful here, not merely unsupported: this '
       + 'generator\'s `regen` step performs a LIVE Sigsum add-leaf submission against a 288/24h rate-limited '
       + 'bucket (gen-registry-errata.mjs submitCheckpointToSigsum — unconditional, no skip-if-unchanged guard). '
       + 'COVERED\'s `--regen` runs every entry\'s `regen` command on EVERY push to main (derived-artifacts-regen.yml) '
       + '— wiring this generator there would submit a new Sigsum leaf on every single main-side push, burning the '
       + 'shared per-domain budget on pure liveness noise for an artifact whose entire design intent (row header, '
       + 'BUILD-SPEC §9) is explicitly NO liveness duty: "must not answer on demand, must not imply it tracks a '
       + 'live source." `--check` (read-only recompute-and-verify against the currently-published checkpoint, no '
       + 'network call) is wired into scripts/preflight.mjs directly, same as lineage\'s. Publishing a new entry '
       + 'set stays a manual/generated run: `node scripts/gen-registry-errata.mjs`.',
  },
  {
    what: '.well-known/agent-card.json signatures[] (via scripts/sign-agent-card.mjs — A2A-CARD-SIGN-1)',
    script: 'scripts/sign-agent-card.mjs',
    share: 'n/a',
    why: 'SIGNING NEEDS THE PRIVATE KEY (AGENT-REACH-BUILD-SPEC §3.8). The A2A Signed Agent Card\'s detached '
       + 'JWS is produced by the estate\'s §16 signer (the worker\'s key.pem), which exists only on Tim\'s '
       + 'machine — it is never present on the main-regen runner, by the same law that keeps it out of the '
       + 'site repo entirely. So the card + signature CANNOT be a regen-on-main artifact: the single writer '
       + 'is sign-agent-card.mjs run LOCALLY, and the signed card is committed by the signing row\'s PR. '
       + 'Drift is guarded instead by scripts/check-agent-card-sig.mjs (wired into preflight): any later '
       + 'card content edit without a local re-sign goes RED. Only PUBLIC material (the signatures[] block '
       + 'and .well-known/jwks.json, COVERED id jwks) ever touches main-side generation.',
  },
  {
    what: '.well-known/webmcp-signed.json (via scripts/sign-webmcp-snapshot.mjs, WEBMCP-SIGNED-SNAPSHOT-1)',
    script: 'scripts/sign-webmcp-snapshot.mjs',
    share: 'n/a',
    why: 'SIGNING NEEDS THE PRIVATE KEY. The dated WebMCP tool-surface snapshot is signed (detached EdDSA JWS, '
       + 'protected typ webmcp-snapshot+jws) with the estate\'s section-16 signer, which exists only on the '
       + 'key-holding desk and never on the main-regen runner. The single writer is sign-webmcp-snapshot.mjs '
       + 'run LOCALLY; the signed file is committed by the signing row. Integrity is guarded by '
       + 'scripts/check-webmcp-signed-snapshot.mjs in preflight (RED only on a bad signature or malformed '
       + 'snapshot; age and drift vs the regen-on-main webmcp.json are advisory).',
  },
  {
    what: 'kernel sibling-stamp freshness (via scripts/stamp-writers.mjs — STALE-STAMP-WRITERS-1)',
    script: 'scripts/stamp-writers.mjs',
    share: 'n/a — an orchestrator of the existing repo writers, not a generator',
    why: 'NOT A GENERATOR. It owns no artifact surface of its own: per touched kernel id it only INVOKES '
       + 'the existing writers (gen-kernel-identity.mjs --write --shard=<id>, the proptest floor plus its '
       + 'kernel_digest_at_authoring header restamp, check-ask-agent-block.mjs --write --only <id>), each '
       + 'with its own owner row or gate. Its input set is the CHECKOUT DIFF, not the committed tree: '
       + 'deriveTouchedIds() reads git diff <base>...HEAD + working tree + index + untracked files, so on '
       + 'a clean main-regen checkout (base == HEAD, tree clean) the derived id set is EMPTY and a '
       + 'write-mode run is a defined no-op ("no touched kernel ids - nothing to do"; measured on this '
       + 'PR\'s post-merge tree: --check derives zero ids, writes zero bytes, exit 0). There is no '
       + 'convergent byte set for COVERED to own, so the decision is EXCLUDED; the --check mode stays '
       + 'wired into preflight GATES as the freshness gate that lists each stale stamp with its fix '
       + 'command. Classification demanded by NODE-FANOUT-REGEN-CLOSE-1 at generator add; a MEASURED '
       + 'reason, not a shrug. Fence shape per the ORCH-389 precedent: the classification rides the PR '
       + 'whose preflight amendment surfaced the script.',
  },
];

/** Every path the regen may write, deduped and sorted — the commit pathspec. */
export function coveredPaths() {
  return [...new Set(COVERED.flatMap((c) => c.artifacts))].sort();
}

/**
 * REGEN-MANIFEST-ATTEST-1 (2026-09-27): the commit pathspec EMITTED by --paths.
 * Identical to coveredPaths() except an entry carrying `writesReport` contributes its
 * generator's ACTUAL write list of the last --write run (read from the report file),
 * so the bot commit names each rewritten file instead of staging a bare directory glob
 * that attests no specific file. Existence checks (--check-paths, missingPaths) stay
 * on coveredPaths() deliberately: the DECLARED set is the existence contract; the
 * report only NARROWS what this run stages, never widens it.
 *
 * REGEN-ESCAPE-GUARD-BLIND-HEAL-1 (2026-10-08): an entry declaring `writesReportRequired`
 * (page-md-twins, whose `artifacts` are the bare-tree prefixes `tools` / `chaingraph`)
 * must never take the declared-glob fallback below — a missing report would silently
 * restore the exact blindness this row heals (the prefix `git add` stages ANY injected
 * file under it, and the stage step's porcelain self-check cannot see a staged file).
 * A report-required entry with an absent/unreadable report therefore THROWS: the regen
 * workflow's stage step fails loudly, nothing is staged, nothing is committed. Every
 * write-mode run of the generator rewrites the report (empty list included), so the
 * throw can only fire on a checkout that never ran the regen pass — which is exactly
 * the state in which a prefix-wide stage would be unattested guesswork.
 */
function entryCommitPaths(entry) {
  if (!entry.writesReport) return entry.artifacts;
  let written = null;
  try {
    const parsed = JSON.parse(readFileSync(entry.writesReport, 'utf8'));
    if (Array.isArray(parsed?.written)) written = parsed.written.filter((p) => typeof p === 'string');
  } catch { /* report absent or unreadable — required vs fallback decided below */ }
  if (!written) {
    if (entry.writesReportRequired) {
      throw new Error(
        `derived-artifacts: entry "${entry.id}" declares writesReportRequired but its writes report ` +
        `(${entry.writesReport}) is absent or unreadable. Refusing to fall back to its declared bare-tree ` +
        `prefix [${entry.artifacts.join(', ')}]: staging the prefix would stage any injected file under it and ` +
        `blind the regen escape check (REGEN-ESCAPE-GUARD-BLIND-HEAL-1). Run the entry's regen command first ` +
        `(${entry.regen}) — every write-mode run writes the report, empty list included.`
      );
    }
    return entry.artifacts;
  }
  const prefixes = entry.artifacts.map((a) => (a.endsWith('/') ? a : `${a}/`));
  const exact = new Set(entry.artifacts);
  // REGEN-ESCAPE-GUARD-ALL-PREFIXES-1 (2026-10-10): a required report may also carry
  // `removed` — the run's attested DELETION list (orphan/stale prunes). The stage
  // step's escape check reds unstaged deletions (` D`) exactly like untracked files,
  // and `git add -- <path>` stages a deletion by pathspec — so a reported removal
  // must be staged or every legitimate prune (the #1479 art-99 shape, the workflow's
  // okf_pair_deletion GREEN control) would red the regen. An absent-on-disk path NOT
  // in `removed` is still dropped — a reported write that vanished mid-run is a
  // dropped path, never a staged phantom.
  let removedSet = new Set();
  try {
    const parsed2 = JSON.parse(readFileSync(entry.writesReport, 'utf8'));
    if (Array.isArray(parsed2?.removed)) removedSet = new Set(parsed2.removed.filter((p) => typeof p === 'string'));
  } catch { /* unreachable here — the same file parsed above */ }
  const kept = [], dropped = [];
  for (const p of written) {
    if (!exact.has(p) && !prefixes.some((pre) => p.startsWith(pre))) { dropped.push(`${p} (outside declared artifacts)`); continue; }
    if (!existsSync(resolve(REPO, p)) && !removedSet.has(p)) { dropped.push(`${p} (absent on disk)`); continue; }
    kept.push(p);
  }
  for (const p of removedSet) {
    if (typeof p !== 'string' || written.includes(p)) continue;
    if (!exact.has(p) && !prefixes.some((pre) => p.startsWith(pre))) { dropped.push(`${p} (outside declared artifacts)`); continue; }
    if (existsSync(resolve(REPO, p))) { dropped.push(`${p} (reported removed but present on disk)`); continue; }
    kept.push(p);
  }
  if (dropped.length) console.error(`derived-artifacts: entry "${entry.id}" writes-report drops ${dropped.length} path(s): ${dropped.join(', ')}`);
  return kept;
}

/** The pathspec the regen workflow stages by — declared set, report-narrowed per entry. */
export function commitPaths() {
  return [...new Set(COVERED.flatMap(entryCommitPaths))].sort();
}

/** Gate commands that are advisory on a PR and blocking on main. */
export function advisoryGates() {
  return new Set(COVERED.map((c) => c.gate).filter(Boolean));
}

/**
 * Declared artifacts that do not exist on disk. Must be empty: the regen workflow
 * stages by this exact path list, and `git add` aborts the WHOLE command on a
 * pathspec that matches nothing — so one phantom entry silently stages nothing,
 * and the "escaped output" self-check then reports every real artifact as
 * escaped. (Measured 2026-08-16, runs 31957347527 / 31958761151.)
 */
export function missingPaths() {
  return coveredPaths().filter((p) => !existsSync(resolve(REPO, p)));
}

/**
 * MERGEGROUP-HARD-GATES-1: the advisory freshness gates that read $DERIVED_ROOT
 * (the ephemeral derived tree a merge_group job assembles). On merge_group with
 * DERIVED_ROOT set, isMainContext() is HARD — but ONLY these commands may see
 * the variable, because only they know how to read the scratch tree. Any other
 * advisory gate would read the still-stale in-tree artifacts and falsely red.
 * Callers that spawn gates (preflight.mjs per gate, --verify below) MUST strip
 * DERIVED_ROOT from the child env for commands not in this set.
 *
 * ⛔ Keep in sync with the overlay readers in the gate scripts themselves; the
 * self-test in check-compute-proof-coverage.test.mjs pins the mechanism.
 *
 * MERGEGROUP-DERIVED-REGEN-FIX-1: in EPHEMERAL mode --verify runs ONLY the gates
 * in this set. Every other covered gate is main-regen-owned (regenerated by
 * derived-artifacts-regen.yml on main after merge, per SO #35) and is not
 * DERIVED_ROOT-aware, so its --check reads the still-stale committed artifact
 * and reds every kernel-adding PR inside the queue (#1749, run 34086751113).
 * Such gates are SKIPPED with a printed reason, never executed.
 */
export const DERIVED_ROOT_GATES = new Set([
  'node scripts/check-compute-proof-coverage.mjs',           // §18 deferred ratchet (reads the monolith)
  'node scripts/check-recompute-equality.mjs',               // §18 recompute-equality (reads the monolith; DERIVED-READER-BURNDOWN-RECOMPUTE-EQUALITY-1)
  'node scripts/verify-counts.mjs --check',                  // count drift (reads counts sentinels + counts.mjs inputs)
  'node scripts/derived-artifacts.mjs --verify',             // derived freshness (self; re-scopes per gate below)
  'python scripts/check_index_sync.py --strict --no-color',  // index-sync (reads tools.html)
  'node scripts/regen-sitemap.mjs --check',                  // sitemap freshness (reads sitemap.xml)
  'python scripts/verify_repo.py',                           // deploy gate sitemap leg (SITEMAP-DEPLOY-SPLIT-1; overlay read only)
  'node scripts/check-nav-reachability.mjs',                 // nav islands (reads the monolith for dynamic roots)
  'node scripts/check-nav-reachability.mjs --baseline-check',// nav-island baseline freshness
  // CHAIN-ADD-PR-SIDE-EXECUTE-1 (2026-11-05): the chain-execute gate reads the monolith through
  // derivedResolve, so the queue judges the assembled speculative tree (a chain-add PR's new
  // chain) instead of the committed monolith that main's later regen would then red (#2736).
  'node scripts/check-webmcp-chain-execute.mjs',             // chain-execute (reads the monolith's chains)
  // RISC0-310-R5-BATCH-ROUTE-1: the re-seal batch gate reads the head SHARDS (never the monolith) plus the
  // recompute quarantine for rule C4; the quarantine is main-prune-owned, so it is read through derivedResolve
  // and the queue judges the assembled quarantine.
  'node scripts/check-reseal-batch.mjs',                     // re-seal batch acceptance (reads the quarantine)
  'node scripts/check-hub-autosweep.mjs',                    // hub autosweep (HUB-AUTOSWEEP-GATE-1; reads the monolith via derivedResolve)
  // HUB-COPY-HALLMARKS-PR-PARITY-1: self-contained. It assembles the monolith from the shards into its
  // OWN scratch dir (ignoring any inherited DERIVED_ROOT), sweeps the hubs there and judges them, so
  // it never reads the stale committed monolith and never writes the checkout; the queue runs it as is.
  'node scripts/check-swept-hub-hallmarks.mjs',              // post-sweep hub copy-hallmarks (assembles its own scratch tree)
  // REGEN-VALIDATORS-IN-QUEUE-1 (mechanism A): the two post-regen copy
  // validators (derived-artifacts-regen.yml "Validate the regenerated
  // reader-facing copy") are DERIVED_ROOT-aware — under the merge_group
  // ephemeral tree they read the just-assembled chaingraph.json, so the queue
  // simulates the regen's post-regen validators instead of passing on stale
  // in-tree artifacts. check-shipped-prose reads the monolith directly;
  // check-copy-hallmarks resolves its #descriptions read through
  // chaingraphJsonReadPath().
  'node scripts/check-copy-hallmarks.mjs',                   // reader-facing copy (#descriptions leg is DERIVED_ROOT-aware)
  'node scripts/check-shipped-prose.mjs',                    // shipped prose jargon/slugs (reads the monolith)
  'node scripts/check-structural-carrier.mjs --mode advisory', // structural carrier (advisory reads the monolith via derivedResolve; block mode reads the tree's own)
  // S18-FRESHNESS-MERGEGROUP-DERIVED-ROOT-1 (2026-10-31): the two §18 digest-freshness commands
  // read the monolith (the .test.mjs also the calibration) through derivedResolve — the coverage
  // gate's shape — so they must SEE the merge_group scratch tree. Stripped, they fell back to the
  // COMMITTED monolith, whose OLD journal digest against the queue ref's NEW kernel source counted
  // the edited node stale and failed the exact-equality calibration: every in-place kernel-edit PR
  // ejected from the merge queue (#2730 twice, #2795 — PR-2730-MERGEQUEUE-EJECT-DIAG-1). Spelled
  // exactly as preflight.mjs's GATES list runs them.
  'node scripts/check-s18-digest-freshness.mjs',             // §18 digest-freshness ratchet (reads the monolith)
  'node scripts/check-s18-digest-freshness.test.mjs',        // §18 freshness fixture proof (monolith + calibration)
  // ZK-TRUST-STAGES-GATE-1 (2026-11-03): the trust-page count gate overlay-reads
  // the queue's ephemeral assembled monolith via derivedResolve (the count
  // source), so the merge_group tree is exactly the tree that will be main and
  // the gate can go HARD there. The page's prose is hand-authored, but its
  // trust.* sentinels are regen-written (this entry's --fix), so the CHECK
  // reads the page through the overlay too: `--out` puts the freshly healed
  // page in DERIVED_ROOT (PR-2888-DERIVED-PAGE-READ-1).
  'node scripts/check-zk-trust-page.mjs',                    // trust-page stage counts (reads the monolith)
  // QUEUE-ASSEMBLED-NEWNODE-GATES-1 (2026-11-09): the two gates below read the CHECKOUT registry,
  // which does not contain a new node until main's post-merge regen enrols it, so a new-node PR
  // passed the queue and main went red on the same node: ask-agent "no block" art-756 (runs
  // 42542899593, 42539545126), ask-agent "block drifted" art-793 (42617856331) and art-795
  // (42508010729), output-schema coverage (42517511673). Both now overlay-read the registry, the
  // node pages and the manifests through derivedResolve (the check-a11y-tree.mjs convention), so
  // the merge_group verdict is on the assembled tree that will be main. Spelled exactly as
  // preflight.mjs's GATES list runs them (the --self-test / .test.mjs siblings are hermetic
  // fixture proofs that never overlay, so they stay out of the set).
  'node scripts/check-ask-agent-block.mjs',                  // ask-agent block freshness (registry, pages, manifests overlay)
  'node scripts/check-output-schema-coverage.mjs',           // output-schema coverage (registry, manifests overlay)
  // OBLIGATION-PAGE-1 (2026-11-17): obligation gate O6 overlay-reads the twin
  // (and the registry) through derivedResolve, so the merge_group tree is
  // exactly the tree that will be main: the assembled tree's twins are the
  // freshly regenerated single-writer output, and the gate's STALE findings go
  // HARD there instead of ejecting every coverage-affecting PR on the stale
  // committed twin a PR is forbidden to fix. Spelled exactly as preflight.mjs
  // runs it; the .selftest.mjs sibling is a hermetic fixture proof that never
  // overlays, so it stays out of the set.
  'node scripts/check-obligation-page.mjs',                  // obligation page agreement (registry, twin overlay)
  // VERIFYBINDING-DIGEST-DEFAULT-1 (2026-11-12): check-ledger-hermetic.mjs NAMES the published
  // kernel-digest list (chaingraph/kernel-digests.json) in its fetch allowlist, so the derived-reader
  // text-match classifies it as reading main-regen derived bytes (DERIVED-READER-COVERAGE-1). It
  // never opens that file — it greps the LEDGER PAGE SOURCE for allowlist tokens — and it must stay
  // hard in every context. Membership here is classification-only: the gate is not COVERED, so
  // runVerifyGates never runs it and never skips it for non-awareness.
  'node scripts/check-ledger-hermetic.mjs',                  // ledger hermetic (names kernel-digests.json; reads page source only)
  // PR-3673-CURE-1 (DERIVED-READER-COVERAGE-1): the agent-kit gate reads the hand-authored
  // .well-known/agent-skills/index.json (a committed skills index, never regen-written). Membership is
  // classification-only, like the ledger gate above; the --self-test sibling is a fixture proof and stays out.
  'node scripts/check-agent-kit.mjs',                        // agent kit freshness + schema (reads .well-known/agent-skills/index.json)
  // WEBMCP-SIGNED-EXPIRY-1 (DERIVED-READER-COVERAGE-1): the snapshot freshness gate reads
  // .well-known/webmcp-signed.json through derivedResolve, so a merge_group overlay judges the
  // assembled tree. The file itself is hand-signed (EXCLUDED, never regen-written); the gate is not
  // COVERED, so membership is awareness classification only.
  'node scripts/check-webmcp-snapshot-fresh.mjs',            // snapshot expiry freshness (overlay-reads the signed snapshot)
  // DERIVED-READER-BURNDOWN-CHAIN-DOMAIN-1 (2026-11-05): chain-domain reads the monolith through
  // derivedResolve, so a new chain's missing/invalid domain reds in the queue, not post-regen.
  'node scripts/check-chain-domain.mjs',                     // chain domain enum (reads the monolith's chains)
  // DERIVED-READER-BURNDOWN-CHAIN-STEP-STATUS-1: chain-step-status overlay-reads the monolith's chains/nodes through derivedResolve, so a departed step node reds in the queue, not post-regen.
  'node scripts/check-chain-step-status.mjs',                 // chain step status (reads the monolith's chains + nodes)
  // DERIVED-READER-BURNDOWN-CHAIN-EDGE-CONTRACTS-1: the L1 edge-contract advisory overlay-reads the monolith's chains + adjacency through derivedResolve, so an edge-contradicting chain reds in the queue on the assembled tree, not post-regen.
  'node scripts/check-chain-edge-contracts.mjs --quiet --json', // L1 chain edge contracts (reads the monolith's chains + adjacency)
  // PR-3187-DERIVED-READER-CURE-1 (DERIVED-READER-COVERAGE-1): the WebMCP registration
  // spec gate reads every tracked *.html page, among them the regen-written reader
  // surfaces (chaingraph/chaingraph-hub.html, sitemap.html, tools.html, mcp.html), so its
  // page reads resolve through derivedResolve and a merge_group overlay judges the
  // assembled tree. Spelled exactly as preflight.mjs's GATES list runs it; the
  // --self-test sibling is a fixture proof and stays out of the set.
  'node scripts/check-webmcp-spec.mjs',                      // WebMCP registration spec (page reads overlay-resolve)
  // DERIVED-READER-BURNDOWN-CHAIN-L2-CONTRACTS-1: the L2 contract-composition advisory overlay-reads the monolith through derivedResolve (its chain shards still overlay on top at run time), so a contract-composition red shows in the queue on the assembled tree, not post-regen.
  'node scripts/check-chain-l2-contracts.mjs --quiet --json', // L2 chain contract composition (reads the monolith's chains + nodes + manifests)
  // DERIVED-READER-BURNDOWN-KERNEL-COVERAGE-1: kernel-coverage overlay-reads the monolith and the kernel index through derivedResolve, so a new gpu:false node whose registration is still regen-pending reds in the queue on the assembled tree, not post-regen.
  'node scripts/check-kernel-coverage.mjs',                  // kernel coverage (reads the monolith + kernels/index.mjs)
  // DERIVED-READER-BURNDOWN-MANIFEST-PARITY-1: manifest parity overlay-reads the monolith and the
  // manifests/ tree through derivedResolve (node pages stay authored), so an inline-MANIFEST name or
  // example-hash drift reds in the queue on the assembled tree, not post-regen; its
  // derived-reader-allowlist entry leaves the list.
  'node scripts/check-manifest-parity.mjs',                  // manifest parity (reads the monolith + manifests/)
  // DERIVED-READER-BURNDOWN-WEBMCP-NAME-UNIQUENESS-1: name-uniqueness overlay-reads the monolith's
  // live-node mcp_names through derivedResolve, so a collision (a duplicated registration on one
  // origin, a page registering a foreign node's mcp_name, two nodes sharing one mcp_name) reds in
  // the queue on the assembled tree, not post-regen; its derived-reader-allowlist entry leaves the
  // list. Spelled exactly as preflight.mjs's GATES list runs it; the --self-test sibling is a
  // hermetic fixture proof that never overlays, so it stays out of the set.
  'node scripts/check-webmcp-name-uniqueness.mjs',           // WebMCP name uniqueness (reads the monolith's live-node mcp_names)
]);

// S18-FRESHNESS-MERGEGROUP-DERIVED-ROOT-1 (2026-10-31): derivedRoot/derivedResolve moved VERBATIM
// to _derived-resolve-lib.mjs (a leaf — imports nothing from this estate) and re-exported here so
// every existing importer of this module is unchanged. In-place reason: THIS file statically
// imports RECEIPT_BUNDLES_WRITES_REPORT_PATH from gen-receipt-bundles.mjs (see the import block
// above), which imports computeStaleness from check-s18-digest-freshness.mjs; once check-s18
// imported derivedResolve from HERE, that cycle left RECEIPT_BUNDLES_WRITES_REPORT_PATH in TDZ at
// the 'receipt-bundles' entry's writesReport literal below whenever gen-receipt-bundles.mjs was
// the ENTRY process — exactly what DERIVED-SET-SELFTEST-1 executes — with "ReferenceError:
// Cannot access 'RECEIPT_BUNDLES_WRITES_REPORT_PATH' before initialization". The leaf breaks the
// cycle at its root; the resolver's bytes and semantics are identical (same DERIVED_ROOT overlay,
// same existsSync fallback, same REPO base).
import { derivedRoot } from './_derived-resolve-lib.mjs';
export { derivedResolve, derivedRoot } from './_derived-resolve-lib.mjs';

/**
 * Is this a MAIN context (gates block) or a PR context (gates warn)?
 *
 * ⚠ FAILS CLOSED. Anything undeterminable returns true — a gate stays BLOCKING
 * when we cannot prove we are on a PR. The downgrade is the privilege; it has to
 * be affirmatively earned, never inherited from a failed lookup.
 */
export function isMainContext({ cwd = REPO } = {}) {
  // ⚠ STRUCTURED AS A WHITELIST OF PR PROOFS, NOT A BLACKLIST OF MAIN ONES.
  // An earlier draft asked "is GITHUB_REF_NAME === 'main'?" and returned false
  // otherwise — which made an EMPTY/absent ref name read as "PR", i.e. it failed
  // OPEN, silently downgrading gates in an unknown CI context. (Caught by the
  // context probe, not by review.) Only an affirmative proof of a PR may earn
  // the downgrade; every other state blocks.

  // CI: `pull_request` is a PR proof — the regen bot writes these artifacts
  // AFTER merge (SO #35), so staleness on a branch is by-construction.
  // Treating `merge_group` as MAIN made a queued assemble that obeys SO #35 get
  // ejected by its own freshness gate (ASSEMBLE-LAND-0817-1 folded-in step,
  // 2026-08-17). push-to-main, schedule, workflow_dispatch, workflow_call and
  // anything unrecognised still BLOCK.
  //
  // MERGEGROUP-HARD-GATES-1 (2026-09-06) — `merge_group` gains a THIRD state.
  // SO #35's rationale (the branch cannot regenerate a single-writer artifact)
  // is TRUE for `pull_request` and FALSE for `merge_group`: the merge_group ref
  // is byte-for-byte the tree that will be main, and the merge_group job now
  // assembles the derived tree EPHEMERALLY into $DERIVED_ROOT (assemble-chaingraph
  // --out + derived-artifacts --out; nothing is ever written to the checkout, and
  // nothing derived is ever committed). Fresh inputs exist, so the gates go HARD
  // there — that is the whole point of the row: the four same-day red-mains
  // (#1697/#1700, #1727 class, #1759) were all `exit 0 + ::warning` on
  // merge_group and `exit 1` only on push:main.
  //   pull_request                                  → PR-advisory (inputs stale by construction)
  //   merge_group, DERIVED_ROOT set (non-empty)     → HARD (inputs are the assembled speculative tree)
  //   merge_group, DERIVED_ROOT absent/empty        → PR-advisory (legacy shape: a workflow that
  //                                                   has not grown the assembly step yet)
  //   anything else in CI                           → HARD (fail closed, unchanged)
  if (process.env.GITHUB_ACTIONS === 'true') {
    const event = process.env.GITHUB_EVENT_NAME;
    if (event === 'pull_request') return false;
    if (event === 'merge_group') {
      return Boolean(process.env.DERIVED_ROOT && process.env.DERIVED_ROOT.trim());
    }
    return true;
  }

  // Local pre-push: a feature branch is the PR proof. It must RESOLVE, and be
  // neither `main` nor a detached HEAD, before the downgrade applies.
  //
  // PREPUSH-DERIVED-ADVISORY-1: a DETACHED HEAD (scratch worktrees that merge main
  // and push `HEAD:refs/heads/<branch>`) used to fail closed here, so a new-node PR
  // pushed from one saw the main-only derived gates (kernel index, infra registry,
  // node footers, a11y mid-flight enrol) HARD while the same tree is advisory in PR
  // CI. A detached HEAD earns the SAME downgrade only on affirmative proof it is not
  // main: origin/main resolves AND HEAD is NOT an ancestor of it (HEAD carries
  // commits main lacks, which main itself never does). HEAD == origin/main, behind
  // it, an unresolvable origin/main, or any git error all stay HARD (fail closed).
  // No env var participates; a branch literally named `main` stays HARD.
  return localHeadIsMain({ cwd });
}

/** Local-context probe. `cwd` is injectable ONLY so the self-test can aim it at a
 *  fixture repo; production callers take the default (this checkout). */
export function localHeadIsMain({ cwd = REPO } = {}) {
  const git = (args) => execSync(`git ${args}`, { cwd, env: gitEnv(), stdio: ['ignore', 'pipe', 'ignore'] }).toString().trim();
  try {
    const branch = git('rev-parse --abbrev-ref HEAD');
    if (!branch || branch === 'main') return true; // fail closed
    if (branch !== 'HEAD') return false;           // named feature branch = PR proof
    // Detached HEAD: needs the ancestry proof described above.
    git('rev-parse --verify --quiet refs/remotes/origin/main');
    try {
      git('merge-base --is-ancestor HEAD refs/remotes/origin/main');
      return true;  // exit 0: HEAD is main or behind it, no PR proof
    } catch (e) {
      return e && e.status === 1 ? false : true; // exit 1 = not an ancestor = PR proof; anything else fails closed
    }
  } catch {
    return true; // undeterminable → fail closed, gates block
  }
}

// ── CLI ─────────────────────────────────────────────────────────────────────
/** One full write-mode pass over every COVERED generator, in array order.
 *  Stops on the first generator failure — a half-regenerated tree must never
 *  reach a commit. (Shared by --regen and --verify's classification pass.) */
function runRegenPass() {
  for (const c of COVERED) {
    process.stdout.write(`▶ ${c.id} … `);
    try {
      execSync(c.regen, {
        cwd: REPO,
        env: { ...process.env, PYTHONIOENCODING: 'utf-8' },
        stdio: ['ignore', 'pipe', 'pipe'],
      });
      console.log('ok');
    } catch (e) {
      console.log('FAILED');
      console.error(`\n${c.regen}\n` + ((e.stdout?.toString() || '') + (e.stderr?.toString() || '')).trim());
      process.exit(1);
    }
  }
}

/** REGEN-REPORT-UNION-1: each entry's writes report as it stands now (null when absent or
 *  unreadable). COVERED by default; --verify --self-test injects a temp-file entry. */
function snapshotWritesReports(entries = COVERED) {
  const snap = new Map();
  for (const c of entries) {
    if (!c.writesReport) continue;
    try { snap.set(c.writesReport, JSON.parse(readFileSync(c.writesReport, 'utf8'))); } catch { snap.set(c.writesReport, null); }
  }
  return snap;
}

/** REGEN-REPORT-UNION-1: put back every path an earlier pass wrote. A writer rewrites its
 *  report on every --write run (gen-manifest-examples.mjs, empty list included), so a second
 *  pass that writes nothing new would otherwise erase the first pass's list and --paths would
 *  stage none of those files. The declared artifacts[] stay the boundary: entryCommitPaths()
 *  still drops anything outside them or absent on disk.
 *  MAIN-REGEN-FVSTATUS-DELETE-1 (2026-11-03): `removed` is unioned the same way. A content-
 *  addressed rename (gen-fv-status.mjs deletes fv-status/<old digest>.json and writes the new
 *  one) attests the deletion ONLY in pass 1; pass 2 finds no orphan left and rewrites the
 *  report with `removed: []`, so the deletion fell out of --paths and the stage step's escape
 *  check red-flagged a DECLARED deletion as ` D` (runs 41712547414, 41716872657). */
function unionWritesReports(before) {
  const list = (r, k) => (r && Array.isArray(r[k]) ? r[k] : []);
  for (const [p, prev] of before) {
    if (!prev || (!Array.isArray(prev.written) && !Array.isArray(prev.removed))) continue;
    let cur = null;
    try { cur = JSON.parse(readFileSync(p, 'utf8')); } catch { /* no report after the pass: restore the earlier one */ }
    const written = [...new Set([...list(prev, 'written'), ...list(cur, 'written')])].sort();
    const merged = { ...(cur || prev), written };
    const removed = [...new Set([...list(prev, 'removed'), ...list(cur, 'removed')])].sort();
    if (removed.length || Array.isArray((cur || prev).removed)) merged.removed = removed;
    writeFileSync(p, JSON.stringify(merged, null, 2) + '\n', 'utf8');
  }
}

/** --verify's classification step (REGEN-CASCADE-CONSOLIDATE-1): ONE more full regen
 *  pass, then every covered gate again. Injectable so --verify --self-test can drive it
 *  without spawning anything; production calls pass nothing.
 *  REGEN-REPORT-UNION-1: the writes reports are snapshotted before the pass and unioned
 *  after it, so a file the first pass rewrote stays in the --paths commit set (main's
 *  derived regen escaped on the node-700 manifest without this: runs 36871263397,
 *  36873698714). */
function classifyWithSecondPass({ regen = runRegenPass, gates = () => runVerifyGates('pass-2'), entries = COVERED } = {}) {
  const before = snapshotWritesReports(entries);
  regen();
  unionWritesReports(before);
  return gates();
}

// ── RECEIPT-BUNDLES-SAME-RUN-PUBLISH-1 (2026-11-02, runs 41424221501 / 41428082131) ──
// receipt-bundles is the one COVERED entry whose ANCHOR writer is not orderable
// inside COVERED: the published registry-lineage checkpoint it byte-copies
// (§3.4) is written by derived-artifacts-regen.yml's "Publish the registry
// lineage log" step, which runs BETWEEN the --regen step and this --verify
// step. On any landing that grows the F2 key set (first exercised by #2806's
// art-782), one run does: regen writes bundles anchored at checkpoint N →
// publish moves the log to N+1 → pass-1 gates see every bundle stale → pass 2
// heals → the fixpoint classifier refuses, the bot commits NOTHING, and main
// stays red forever because the external Sigsum log is already anchored at
// N+1 while no run can ever commit the N+1-anchored bundles. No `after:` edge
// can fix this — the writer is a workflow step, not a COVERED entry — so the
// classifier must recognise the shape instead of refusing it.
//
// The recognition is PROOF-GATED and fails closed, in the same style as
// LINEAGE-BINDING-REGEN-REPAIRABLE-1: the reclassification fires only when
//   (1) pass 1's red set was EXACTLY [receipt-bundles] — no other gate moved;
//   (2) pass 2 healed it and broke nothing (newlyRed empty);
//   (3) the read-only `append-absence-lineage-record.mjs --verify-regen-binding`
//       check proves BINDING-OK — the published log is a byte-identical prefix
//       of the records file AND the last absence record is the recomputed root,
//       i.e. the publish this run already ran is complete and the ONLY drift
//       left is the bundles lagging it.
// In that state the pass-2 tree IS the fresh, self-consistent fixpoint tree
// (regen on the committed result is zero-drift: the publish's size-only skip
// makes it a no-op on the next run), so committing it is the ONE-commit landing
// the openapi edge pattern exists to produce — refusing it would demand an
// order fix that the COVERED mechanism cannot express. Any other shape still
// hard-fails as before.
const SAME_RUN_PUBLISH_ENTRY_ID = 'receipt-bundles';
export const SAME_RUN_PUBLISH_PROOF_CMD = 'node scripts/append-absence-lineage-record.mjs --verify-regen-binding';

/** Pure decision (the embedded --verify --self-test drives it with an injected
 *  exec; production runs the real read-only proof command). Throws from exec
 *  are drift=false — an unrunnable proof can never unlock the commit path. */
export function isSameRunPublishDrift(healed, newlyRed, exec = (cmd) =>
  execSync(cmd, { cwd: REPO, env: { ...process.env, PYTHONIOENCODING: 'utf-8' }, stdio: ['ignore', 'pipe', 'pipe'] }).toString()
) {
  if (newlyRed.length) return false;
  if (healed.length !== 1 || healed[0] !== SAME_RUN_PUBLISH_ENTRY_ID) return false;
  try {
    return exec(SAME_RUN_PUBLISH_PROOF_CMD).includes('BINDING-OK');
  } catch {
    return false;
  }
}

/** One freshness-gate pass for --verify (MERGEGROUP-DERIVED-REGEN-FIX-1): in
 *  ephemeral mode (DERIVED_ROOT set, unless opts.ephemeral overrides) a covered
 *  gate NOT in DERIVED_ROOT_GATES is main-regen-owned and SKIPS with a printed
 *  reason — it can never be fresh against a tree it cannot see. Aware gates
 *  still run HARD. The opts hooks (list/awareSet/exec) exist for the embedded
 *  --verify --self-test only; production calls pass nothing. */
function runVerifyGates(passLabel, opts = {}) {
  const ephemeral = opts.ephemeral ?? Boolean(derivedRoot());
  const list = opts.list ?? COVERED;
  const awareSet = opts.awareSet ?? DERIVED_ROOT_GATES;
  const execGate = opts.exec ?? ((cmd, o) => execSync(cmd, o));
  const failed = [], skipped = [];
  for (const c of list) {
    if (!c.gate) continue;
    if (ephemeral && !awareSet.has(c.gate)) {
      console.log(`▶ [${passLabel}] ${c.id} … skip (main-regen-owned, not DERIVED_ROOT-aware; regenerated by derived-artifacts-regen.yml on main)`);
      skipped.push(c.id);
      continue;
    }
    const env = { ...process.env, PYTHONIOENCODING: 'utf-8' };
    // MERGEGROUP-HARD-GATES-1: only DERIVED_ROOT_GATES may see the scratch
    // mount — any other COVERED gate would read the still-stale in-tree
    // artifacts and hard-fail under the merge_group context flip.
    if (ephemeral && !awareSet.has(c.gate)) delete env.DERIVED_ROOT;
    process.stdout.write(`▶ [${passLabel}] ${c.id} … `);
    try {
      execGate(c.gate, { cwd: REPO, env, stdio: ['ignore', 'pipe', 'pipe'] });
      console.log('ok');
    } catch (e) {
      console.log('STALE');
      if (e?.simulated !== true) {
        console.error(`\n${c.gate}\n` + ((e.stdout?.toString() || '') + (e.stderr?.toString() || '')).trim());
      }
      failed.push(c.id);
    }
  }
  return { failed, skipped };
}

/**
 * makeDerivedOutScratch — TEMP-DIR-LEAK-CLEANUP-1. Creates the `derived-out-*` scratch base for
 * `--out` and returns { tmpBase, wt, cleanup }. cleanup() removes the throwaway worktree and the
 * base once; it also runs from an exit listener and SIGINT/SIGTERM handlers, so process.exit()
 * and a kill leave nothing in tmpdir(). Calling cleanup() unregisters the listeners.
 */
export function makeDerivedOutScratch(repo, env) {
  const tmpBase = mkdtempSync(join(tmpdir(), 'derived-out-'));
  const wt = join(tmpBase, 'wt');
  let done = false;
  const onSigint = () => { cleanup(); process.exit(130); };
  const onSigterm = () => { cleanup(); process.exit(143); };
  function cleanup() {
    if (done) return;
    done = true;
    process.removeListener('exit', cleanup);
    process.removeListener('SIGINT', onSigint);
    process.removeListener('SIGTERM', onSigterm);
    try { execSync(`git worktree remove --force ${JSON.stringify(wt)}`, { cwd: repo, env, stdio: 'pipe' }); } catch { /* may never have registered */ }
    try { rmSync(tmpBase, { recursive: true, force: true }); } catch { /* best effort */ }
  }
  process.on('exit', cleanup);
  process.on('SIGINT', onSigint);
  process.on('SIGTERM', onSigterm);
  return { tmpBase, wt, cleanup };
}

const isMain = process.argv[1] &&
  resolve(process.argv[1]) === resolve(fileURLToPath(import.meta.url));

if (isMain) {
  const arg = process.argv[2];
  if (arg === '--paths') {
    // Refuse to emit a pathspec that would abort `git add` — fail here, loudly,
    // rather than let the workflow swallow the abort and misreport.
    const missing = missingPaths();
    if (missing.length) {
      console.error(`✗ derived-artifacts --paths: ${missing.length} declared artifact(s) do not exist on disk:\n  ${missing.join('\n  ')}\n  Fix the SSOT entry (or run the generator that should create it).`);
      process.exit(1);
    }
    console.log(commitPaths().join('\n'));
  } else if (arg === '--check-paths') {
    // AI-CATALOG-1: entries flagged `prAbsentOk` declare artifacts that BY DESIGN
    // do not exist on a PR checkout (SO #35: written by this regen workflow on
    // main after merge; a PR is forbidden to commit them). In a PR context the
    // existence check skips them — freshness is still enforced by their --check
    // gates via the generic advisory downgrade, and the existence check stays
    // HARD on main, where the regen has no excuse. isMainContext fails closed,
    // so an undeterminable context keeps the full hard check.
    const prSkip = new Set(
      isMainContext()
        ? []
        : COVERED.filter((c) => c.prAbsentOk).flatMap((c) => c.artifacts)
    );
    const missing = missingPaths().filter((p) => !prSkip.has(p));
    if (missing.length) {
      console.log(`✗ derived-artifacts: ${missing.length} declared artifact(s) missing on disk:\n  ${missing.join('\n  ')}`);
      process.exit(1);
    }
    console.log(`✓ derived-artifacts: all declared artifacts exist on disk${prSkip.size ? ` (${prSkip.size} prAbsentOk path(s) skipped in PR context)` : ''}.`);
  } else if (arg === '--context') {
    console.log(isMainContext() ? 'main' : 'pr');
  } else if (arg === '--regen') {
    // Run every generator in write mode, in dependency order (counts last: they
    // read numbers the earlier generators establish). Stops on first failure —
    // a half-regenerated tree must never reach a commit.
    runRegenPass();
    console.log('\nregen complete');
  } else if (arg === '--out') {
    // MERGEGROUP-HARD-GATES-1: assemble the ENTIRE derived tree ephemerally,
    // for the merge_group job. The single-writer law (SO #35) is untouched —
    // nothing is written to the checkout; the job asserts a clean tree after.
    //   node scripts/derived-artifacts.mjs --out <scratch-dir>
    // Mechanism: a THROWAWAY GIT WORKTREE of HEAD carries the full regen pass
    // (every COVERED generator resolves paths module-relative, so running the
    // worktree's own copy of this script writes only inside the worktree), then
    // every COVERED artifact is copied out to <scratch-dir> preserving its
    // repo-relative path. The workflow points DERIVED_ROOT at the scratch dir
    // and the DERIVED_ROOT-aware gates overlay-read from it.
    const out = process.argv[3];
    if (!out || process.argv[4]) {
      console.error('usage: node scripts/derived-artifacts.mjs --out <scratch-dir>');
      process.exit(2);
    }
    const OUT = resolve(out);
    // gitEnv() (GIT-ENV-LEAK-SWEEP-1): the worktree spawns must not inherit the
    // ambient GIT_* environment under the pre-push hook, and must never see the
    // scratch mount (DERIVED_ROOT) — a nested regen must re-derive, not recurse.
    const envNoDerived = gitEnv();
    delete envNoDerived.DERIVED_ROOT;
    // TEMP-DIR-LEAK-CLEANUP-1: tmpBase is removed on a normal end, a throw, process.exit()
    // and SIGINT/SIGTERM (see makeDerivedOutScratch).
    const { wt, cleanup: outCleanup } = makeDerivedOutScratch(REPO, envNoDerived);
    try {
      execSync(`git worktree add --detach ${JSON.stringify(wt)} HEAD`, { cwd: REPO, env: envNoDerived, stdio: 'pipe' });
      console.log(`▶ ephemeral regen pass in throwaway worktree ${wt} …`);
      execSync(`${JSON.stringify(process.execPath)} scripts/derived-artifacts.mjs --regen`, {
        cwd: wt, env: envNoDerived, stdio: 'inherit',
      });
      mkdirSync(OUT, { recursive: true });
      let copied = 0, missing = [];
      for (const p of coveredPaths()) {
        const src = join(wt, p);
        if (!existsSync(src)) { missing.push(p); continue; }
        const dst = join(OUT, p);
        // Some COVERED artifacts are DIRECTORIES (e.g. chaingraph/okf) — copy
        // recursively either way.
        cpSync(src, dst, { recursive: true, force: true });
        copied++;
      }
      console.log(`✓ derived-artifacts --out: ${copied} artifact(s) copied to ${OUT}` +
        (missing.length ? `\n  ⚠ absent after regen (overlay falls back to the checkout for these): ${missing.join(', ')}` : ''));
    } finally {
      outCleanup();
    }
  } else if (arg === '--verify' && process.argv[3] === '--self-test') {
    // MERGEGROUP-DERIVED-REGEN-FIX-1 — embedded self-test for the ephemeral
    // skip rule (no processes spawned; the gate exec is injected). Pins BOTH
    // directions:
    //   (a) a stale DERIVED_ROOT-AWARE gate in ephemeral mode still FAILS (hard);
    //   (b) a stale non-aware gate in ephemeral mode SKIPS (never executes);
    //   (c) outside ephemeral mode nothing is skipped — every gate still runs.
    const AWARE = 'node scripts/verify-counts.mjs --check'; // a real DERIVED_ROOT_GATES command
    const fail = (msg) => { console.error(`✗ self-test: ${msg}`); process.exit(1); };
    const staleErr = Object.assign(new Error('stale (simulated)'), { simulated: true, stdout: '', stderr: '' });
    const list = [
      { id: 'selftest-aware-stale', gate: AWARE },
      { id: 'selftest-nonaware-stale', gate: 'node scripts/derived-artifacts.mjs --selftest-nonaware-sentinel' },
    ];
    const execStale = () => { throw staleErr; };
    const okExec = () => {};

    const a = runVerifyGates('selftest', { list, ephemeral: true, awareSet: new Set([AWARE]), exec: execStale });
    a.failed.length === 1 && a.failed[0] === 'selftest-aware-stale' || fail(`aware stale gate must FAIL in ephemeral mode, got failed=${JSON.stringify(a.failed)}`);
    a.skipped.length === 1 && a.skipped[0] === 'selftest-nonaware-stale' || fail(`non-aware stale gate must SKIP in ephemeral mode, got skipped=${JSON.stringify(a.skipped)}`);
    console.log('✓ self-test (a): stale DERIVED_ROOT-aware gate FAILED hard in ephemeral mode');

    const b = runVerifyGates('selftest', { list: [list[1]], ephemeral: true, awareSet: new Set([AWARE]), exec: execStale });
    b.failed.length === 0 && b.skipped.length === 1 || fail(`non-aware stale gate must exit-0-skip in ephemeral mode, got failed=${JSON.stringify(b.failed)} skipped=${JSON.stringify(b.skipped)}`);
    console.log('✓ self-test (b): stale non-aware gate SKIPPED (exit-0 class) in ephemeral mode');

    const c = runVerifyGates('selftest', { list, ephemeral: false, exec: execStale });
    c.failed.length === 2 && c.skipped.length === 0 || fail(`non-ephemeral mode must not skip, got failed=${JSON.stringify(c.failed)} skipped=${JSON.stringify(c.skipped)}`);
    console.log('✓ self-test (c): non-ephemeral mode still executes every gate (no skips)');

    const d = runVerifyGates('selftest', { list, ephemeral: true, awareSet: new Set([AWARE]), exec: okExec });
    d.failed.length === 0 && d.skipped.length === 1 || fail(`green ephemeral run must not fail, got failed=${JSON.stringify(d.failed)} skipped=${JSON.stringify(d.skipped)}`);

    // TEMP-DIR-LEAK-CLEANUP-1: the `--out` scratch base leaves nothing in tmpdir() after a normal
    // end or a thrown error, and its exit/signal listeners are unregistered afterwards.
    {
      const listenerCount = () => process.listeners('exit').length + process.listeners('SIGINT').length + process.listeners('SIGTERM').length;
      const base0 = listenerCount();
      const leakEnv = gitEnv();
      delete leakEnv.DERIVED_ROOT;
      const s1 = makeDerivedOutScratch(REPO, leakEnv);
      mkdirSync(s1.wt, { recursive: true });
      writeFileSync(join(s1.wt, 'x'), '1');
      listenerCount() === base0 + 3 || fail(`makeDerivedOutScratch must register 3 listeners, got ${listenerCount() - base0}`);
      s1.cleanup();
      !existsSync(s1.tmpBase) || fail(`derived-out scratch survived a normal cleanup: ${s1.tmpBase}`);
      let s2 = null;
      try { s2 = makeDerivedOutScratch(REPO, leakEnv); throw new Error('regen boom'); } catch { s2.cleanup(); }
      !existsSync(s2.tmpBase) || fail(`derived-out scratch survived a thrown error: ${s2.tmpBase}`);
      listenerCount() === base0 || fail('derived-out cleanup listeners must be unregistered after cleanup');
      console.log('✓ self-test (leak): derived-out scratch removed after a normal end and a thrown error, listeners unregistered');
    }

    // REGEN-REPORT-UNION-1: pass 1 rewrote a manifest and the writer's report names it; a
    // content red after pass 1 forces the classification pass, whose writer re-run finds
    // nothing new and rewrites its report (gen-manifest-examples.mjs writes the report on
    // every --write run, empty list included). The manifest must stay in the --paths set, or
    // the regen workflow's escape check fails on it (runs 36871263397, 36873698714).
    const udir = mkdtempSync(join(tmpdir(), 'da-report-union-'));
    const cleanUnionDir = () => rmSync(udir, { recursive: true, force: true });
    process.once('exit', cleanUnionDir); // fail() calls process.exit, which skips the finally below
    try {
      const rp = join(udir, 'writes.json');
      const put = (written) => writeFileSync(rp, JSON.stringify({ written }, null, 2) + '\n', 'utf8');
      // Real committed files, so entryCommitPaths' on-disk filter keeps them.
      const MAN_A = 'manifests/01-a2a-fee-route-optimizer.manifest.json';
      const MAN_B = 'manifests/152-baas-provider-comparator.manifest.json';
      const entry = { id: 'selftest-manifest-examples', artifacts: ['manifests/'], writesReport: rp };
      const contentRed = () => ({ failed: ['selftest-content-red'], skipped: [] });

      // (e) pass 2 writes nothing: the pass-1 manifest must still be staged.
      put([MAN_A]);
      const e = classifyWithSecondPass({ entries: [entry], regen: () => put([]), gates: contentRed });
      e.failed.length === 1 || fail(`the simulated content red must persist across pass 2, got ${JSON.stringify(e.failed)}`);
      const stagedE = entryCommitPaths(entry);
      stagedE.includes(MAN_A) || fail(`--paths must still stage the manifest pass 1 rewrote after a pass-2 content red, got ${JSON.stringify(stagedE)}`);
      console.log('✓ self-test (e): a pass-2 content red keeps the pass-1 manifest in --paths');

      // (f) pass 2 writes a different manifest: both passes' writes are staged, sorted, once each.
      put([MAN_A]);
      classifyWithSecondPass({ entries: [entry], regen: () => put([MAN_B, MAN_A]), gates: contentRed });
      const stagedF = entryCommitPaths(entry);
      JSON.stringify(stagedF) === JSON.stringify([MAN_A, MAN_B].sort()) || fail(`--paths must stage both passes' writes once each, got ${JSON.stringify(stagedF)}`);
      console.log('✓ self-test (f): writes from both passes are staged, sorted and deduplicated');

      // (g) REGEN-ESCAPE-GUARD-BLIND-HEAL-1: the report NARROWS the stage set to the
      // generator's own write list. An injected sibling under the SAME declared prefix
      // — the page-md-twins shape (artifacts ['tools','chaingraph'], the guard was
      // blind under both) — can never enter the stage set while a report exists: the
      // prefix glob is gone, so the workflow's porcelain escape check sees the
      // injected file as `??` and refuses. Pinned against the manifest-examples temp
      // fixture because the real entry's stage set is only ever exercised on a
      // runner; this case pins the MECHANISM.
      put([MAN_A]);
      const gEntry = { id: 'selftest-escape-narrow', artifacts: ['manifests/'], writesReport: rp, writesReportRequired: true };
      const stagedG = entryCommitPaths(gEntry);
      JSON.stringify(stagedG) === JSON.stringify([MAN_A]) || fail(`a report-narrowed entry must stage exactly its generator's write list, got ${JSON.stringify(stagedG)}`);
      !stagedG.includes('manifests/INJECTED-REGEN-ESCAPE.txt') || fail('an injected path under the declared prefix must never be staged');
      console.log('✓ self-test (g): an injected path under the declared prefix is never staged — the stage set is the generator\'s attested write list only');

      // (g2) REGEN-ESCAPE-GUARD-ALL-PREFIXES-1: EVERY entry carrying
      // `writesReportRequired` must actually narrow. With an EMPTY report (the
      // truthful attestation of a clean write pass), the stage set must be EMPTY —
      // the bare prefix glob must be gone for each of them, so any injected file
      // under any of their prefixes stays unstaged (`??`) and the regen workflow's
      // porcelain escape check sees it. Iterates the field, not a hand-list, so a
      // future writesReportRequired entry cannot regress silently.
      const requiredEntries = COVERED.filter((x) => x.writesReportRequired);
      requiredEntries.length >= 7 || fail(`expected at least 7 writesReportRequired entries (page-md-twins + the six REGEN-ESCAPE-GUARD-ALL-PREFIXES-1 prefixes), got ${requiredEntries.length}: ${requiredEntries.map((x) => x.id).join(', ')}`);
      for (const c of requiredEntries) {
        c.writesReport || fail(`entry "${c.id}" declares writesReportRequired but no writesReport path`);
        put([]);
        const narrowed = entryCommitPaths({ ...c, writesReport: rp });
        JSON.stringify(narrowed) === JSON.stringify([]) || fail(`entry "${c.id}" with an empty writes report must stage NOTHING (never its bare prefix ${JSON.stringify(c.artifacts)}), got ${JSON.stringify(narrowed)}`);
      }
      console.log(`✓ self-test (g2): all ${requiredEntries.length} writesReportRequired entries (${requiredEntries.map((x) => x.id).join(', ')}) narrow to their attested write list — an injected file under any declared prefix is never staged`);

      // (g3) REGEN-ESCAPE-GUARD-ALL-PREFIXES-1: an ATTESTED removal (the report's
      // `removed` list — an orphan/stale prune) MUST be staged: the escape check
      // reds unstaged deletions (` D`) exactly like untracked files, and the
      // workflow's okf_pair_deletion case is a designed GREEN control (the #1479
      // art-99 shape). `git add -- <path>` stages a deletion by pathspec. An
      // injected file is still never staged — it is in neither list.
      writeFileSync(rp, JSON.stringify({ written: [], removed: ['manifests/GONE-attested.manifest.json'] }, null, 2) + '\n', 'utf8');
      const stagedRemoval = entryCommitPaths({ id: 'selftest-removal', artifacts: ['manifests/'], writesReport: rp, writesReportRequired: true });
      JSON.stringify(stagedRemoval) === JSON.stringify(['manifests/GONE-attested.manifest.json']) || fail(`an attested removal must be staged (git add stages deletions by pathspec), got ${JSON.stringify(stagedRemoval)}`);
      const stagedRemoval2 = entryCommitPaths({ id: 'selftest-removal-inject', artifacts: ['manifests/'], writesReport: rp, writesReportRequired: true, });
      stagedRemoval2.includes('manifests/INJECTED-REGEN-ESCAPE.txt') && fail('an injected path is in neither report list and must never be staged');
      console.log('✓ self-test (g3): an attested removal is staged by pathspec; an injected file is in neither list and never staged');

      // (g4) MAIN-REGEN-FVSTATUS-DELETE-1: a content-addressed rename in a declared
      // directory survives the classification pass. Pass 1 deletes <old>.json and writes
      // <new>.json; pass 2 finds no orphan and rewrites its report with both lists empty
      // (gen-fv-status.mjs's skip-if-unchanged path). The deletion must stay in --paths,
      // or the stage step reds ` D fv-status/<old>.json` (runs 41712547414, 41716872657).
      // An undeclared removal carried through the same union is still dropped.
      const FV_OLD = 'manifests/0000-selftest-old-digest.json';
      const FV_OUT = 'chaingraph/UNDECLARED-SELFTEST.json';
      const fvEntry = { id: 'selftest-content-addressed', artifacts: ['manifests/'], writesReport: rp, writesReportRequired: true };
      writeFileSync(rp, JSON.stringify({ written: [MAN_A], removed: [FV_OLD, FV_OUT] }, null, 2) + '\n', 'utf8');
      classifyWithSecondPass({ entries: [fvEntry], regen: () => writeFileSync(rp, JSON.stringify({ written: [], removed: [] }, null, 2) + '\n', 'utf8'), gates: contentRed });
      const stagedG4 = entryCommitPaths(fvEntry).sort();
      JSON.stringify(stagedG4) === JSON.stringify([MAN_A, FV_OLD].sort()) || fail(`a pass-1 attested deletion must stay staged after an empty pass-2 report, and an undeclared removal must stay dropped, got ${JSON.stringify(stagedG4)}`);
      console.log('✓ self-test (g4): a content-addressed rename (pass-1 delete + write) stays staged across an empty pass-2 report; an undeclared removal is still dropped');

      // (h) a report-REQUIRED entry with an ABSENT report must REFUSE loudly, never
      // fall back to the bare-tree prefix — the silent fallback would restore the
      // exact blindness this row heals on every checkout that has not run the regen
      // pass yet (the throw is what the workflow's stage step surfaces as RED).
      const hEntry = { id: 'selftest-report-required', artifacts: ['tools', 'chaingraph'], writesReport: join(udir, 'absent-writes.json'), writesReportRequired: true };
      let threw = null;
      try { entryCommitPaths(hEntry); } catch (e) { threw = e; }
      (threw && /writesReportRequired/.test(threw.message)) || fail(`a report-required entry with an absent report must throw, got ${JSON.stringify(threw && threw.message)}`);
      console.log('✓ self-test (h): a report-required entry refuses to fall back to its bare-tree prefix when the report is absent');

      // (i) the legacy shape is untouched: WITHOUT writesReportRequired, a missing
      // report still falls back to the declared glob (REGEN-MANIFEST-ATTEST-1's
      // documented "no --write in this checkout" behavior — manifest-examples
      // keeps it; this row did not change settled entries).
      const iEntry = { id: 'selftest-report-optional', artifacts: ['manifests/'], writesReport: join(udir, 'also-absent.json') };
      JSON.stringify(entryCommitPaths(iEntry)) === JSON.stringify(['manifests/']) || fail('a report-optional entry must keep the documented declared-glob fallback');
      console.log('✓ self-test (i): a report-optional entry keeps the documented declared-glob fallback');

      // (j) RECEIPT-BUNDLES-SAME-RUN-PUBLISH-1: the classifier's reclassification
      // fires ONLY on the exact proven shape — healed set exactly [receipt-bundles],
      // nothing newly red, and the read-only binding proof says BINDING-OK. Every
      // other shape must stay a hard fixpoint refusal.
      const bindOk = () => 'append-absence-lineage-record: BINDING-OK records=105 log=105 …';
      const bindFail = () => { throw new Error('append-absence-lineage-record: BINDING-FAIL LAST-RECORD — …'); };
      isSameRunPublishDrift(['receipt-bundles'], [], bindOk) || fail('healed=[receipt-bundles] + BINDING-OK must classify as same-run publish drift');
      console.log('✓ self-test (j1): healed=[receipt-bundles] with a BINDING-OK proof classifies as same-run publish drift');
      !isSameRunPublishDrift(['receipt-bundles'], [], bindFail) || fail('a failing binding proof must NOT classify as same-run publish drift');
      !isSameRunPublishDrift(['receipt-bundles', 'trust-signals'], [], bindOk) || fail('a multi-entry healed set must NOT classify (only the proven single-entry shape)');
      !isSameRunPublishDrift(['receipt-bundles'], ['sitemap-xml'], bindOk) || fail('a pass-2 NEW red must NOT classify (non-idempotent generator stays hard)');
      !isSameRunPublishDrift(['openapi'], [], bindOk) || fail('a healed non-receipt-bundles entry must NOT classify');
      console.log('✓ self-test (j2): every non-proven shape (failing proof, multi-entry, newlyRed, other entry) still hard-fails');
    } finally {
      cleanUnionDir();
    }
    console.log('\n✓ derived-artifacts --verify --self-test: all directions green.');
    process.exit(0);
  } else if (arg === '--verify') {
    // REGEN-CASCADE-CONSOLIDATE-1 (2026-09-03): prove the regen pass left every
    // covered surface fresh, BEFORE the bot commits. Two-tier verdict, because
    // two different red classes reach this step and only one of them is the
    // bot's to refuse on:
    //
    //   (a) FIXPOINT VIOLATION — a gate red after pass 1 that a SECOND full
    //       regen pass heals. That is the REGEN-CASCADE-CONSOLIDATE-1 shape
    //       itself (pass 1 committed fresh mcp/catalog.json + stale
    //       docs/catalog.json; the re-triggered run healed it in a SECOND bot
    //       commit, reddening "OpenAPI freshness" on the intermediate — runs
    //       33577615572 / 33579299274). A one-pass regen must be a fixpoint.
    //       FAIL HERE: no commit, name the entry, fix the COVERED order.
    //   (b) CONTENT RED regen cannot heal — a gate still red after the second
    //       pass (measured instance: ead1b2a8, T667 manifest landed without its
    //       hand-authored tools.html card; check_index_sync was red on that
    //       tree, and human commit c91b372a/#1664 landed the missing card). The
    //       bot's commit neither causes nor heals it, and REFUSING to commit
    //       would only let every other covered artifact go stale on top of an
    //       already-red main (a disabled SO #35 writer is strictly worse). WARN
    //       with the gate named, exit 0 — the same commit-anyway behavior this
    //       workflow always had for that class, made loud instead of silent.
    //
    // Tier decision is made on the RED SET DELTA between the two passes — an
    // independently recomputed property of the tree (SO #34), never a claim the
    // regen step makes about itself.
    //
    // ⛔ Deliberately NOT wired into preflight.mjs: on a PR these same gates are
    // ADVISORY BY DESIGN (SO #35 — a shard is forbidden from satisfying them), so
    // this mode would red every honest PR. It exists for the main-side writer to
    // prove its own tree before committing it.
    const EPHEMERAL = Boolean(derivedRoot());
    const gateCount = COVERED.filter((c) => c.gate).length;
    const { failed: red1, skipped: skipped1 } = runVerifyGates('pass-1');
    if (red1.length === 0) {
      console.log(`\n✓ derived-artifacts --verify: ${gateCount - skipped1.length}/${gateCount} covered freshness gates green` +
        (skipped1.length ? `, ${skipped1.length} skipped (main-regen-owned, not DERIVED_ROOT-aware)` : '') +
        ' — one pass is a fixpoint on this tree.');
      process.exit(0);
    }
    if (EPHEMERAL) {
      // MERGEGROUP-HARD-GATES-1: in ephemeral mode (merge_group + DERIVED_ROOT)
      // this invocation is a GATE, not the bot's self-check. The in-tree second
      // regen pass below would WRITE to the checkout — the exact thing the
      // ephemeral design forbids — and could never heal a red anyway, because
      // the scratch tree, not the checkout, is the gate's input. Fail hard and
      // name the red set: the speculative merge result is stale/broken and the
      // queue must refuse it.
      console.error(`\n✗ derived-artifacts --verify (ephemeral DERIVED_ROOT): ${red1.length} covered freshness gate(s) RED against the assembled speculative tree: ${red1.join(', ')}` +
        (skipped1.length ? ` (${skipped1.length} main-regen-owned gate(s) skipped as not DERIVED_ROOT-aware)` : ''));
      console.error('  The merge_group ref is byte-for-byte the tree that will be main, so this drift');
      console.error('  would red main post-merge. Fix it in the PR; nothing is written to the checkout.');
      process.exit(1);
    }
    console.error(`\n⚠ pass-1 red set (${red1.length}): ${red1.join(', ')} — running ONE second regen pass to classify (fixpoint violation vs un-healable content red) …\n`);
    const { failed: red2 } = classifyWithSecondPass();
    const healed = red1.filter((id) => !red2.includes(id));
    const newlyRed = red2.filter((id) => !red1.includes(id));
    if (healed.length && isSameRunPublishDrift(healed, newlyRed)) {
      console.warn(`::warning title=Same-run lineage publish ordering (receipt-bundles)::pass 1 was red ONLY on receipt-bundles because this run's "Publish the registry lineage log" step moved registry/lineage/checkpoint AFTER the regen pass had written the bundles (RECEIPT-BUNDLES-SAME-RUN-PUBLISH-1; runs 41424221501 / 41428082131). Pass 2 rewrote the bundles against the freshly published checkpoint, and ${SAME_RUN_PUBLISH_PROOF_CMD} proves BINDING-OK (published log is a byte-identical prefix of the records file; last absence record is the recomputed root) — so the pass-2 tree now staged is the fresh, self-consistent fixpoint tree. Committing it is the one-commit landing; no cascade, and the next run's regen is zero-drift.`);
      console.log('\n✓ derived-artifacts --verify: same-run lineage-publish drift recognised (RECEIPT-BUNDLES-SAME-RUN-PUBLISH-1) — the healed pass-2 tree is committed as the fixpoint landing.');
      process.exit(0);
    }
    if (healed.length || newlyRed.length) {
      if (healed.length) {
        console.error(`\n✗ derived-artifacts --verify: the regen pass is NOT a fixpoint — ${healed.join(', ')} was stale after pass 1 and fresh after pass 2.`);
        console.error('  This is the REGEN-CASCADE-CONSOLIDATE-1 class: committing pass 1\'s tree reddens every');
        console.error('  push-triggered gate suite on the intermediate commit, and a second bot commit then');
        console.error('  heals it. Fix the ORDER in COVERED (see openapi\'s after: edge) or the generator —');
        console.error('  do not commit and heal.');
      }
      if (newlyRed.length) {
        console.error(`\n✗ derived-artifacts --verify: second pass BROKE ${newlyRed.join(', ')} (red after pass 2, green after pass 1) — a non-idempotent generator.`);
      }
      process.exit(1);
    }
    console.warn(`::warning title=Un-healable covered-gate red (content-level)::${red2.join(', ')} stayed red across a second full regen pass. This red is on the PUSHED TREE's hand-authored content, not on the regen (measured instance: ead1b2a8, T667 card missing until #1664). The bot will still commit its fresh regen outputs — main is already red on the content gate either way, and refusing would only let every other covered artifact go stale too.`);
    process.exit(0);
  } else {
    console.log(`Shared derived artifacts — ${COVERED.length} generators, ${coveredPaths().length} paths`);
    console.log(`context: ${isMainContext() ? 'main (gates BLOCK)' : 'pr (gates WARN)'}\n`);
    for (const c of COVERED) {
      console.log(`  ${c.id.padEnd(22)} skew ${String(c.share).padStart(6)}   ${c.regen}`);
      for (const a of c.artifacts) console.log(`  ${' '.repeat(22)}   → ${a}`);
    }
    console.log('\n⛔ EXCLUDED (decisions, not oversights):');
    for (const e of EXCLUDED) console.log(`  - ${e.what}\n      skew: ${e.share}\n      ${e.why}`);
  }
}
