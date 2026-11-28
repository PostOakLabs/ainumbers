// check-compute-proof-coverage.mjs — §18 Compute-Integrity coverage gate (profile ocg-p18-deterministic).
//
// WHY: §18 (SPEC.md) makes a zkVM compute-integrity proof OPTIONAL at the base-standard level. But for the
// AINumbers reference deployment we want it to be an ENFORCEABLE trust signal, not an optional decoration —
// an OPTIONAL proof an agent can't assume is present is worthless as a credential. This gate is the machine
// check behind the SPEC §18.6 "deterministic-node proof profile": every gpu:false LIVE node must either
//   (a) carry a well-formed, self-consistent `audit_signature.compute_proof` (a real receipt is separately
//       cryptographically verified by chaingraph/kernels/compute-proof.test.mjs — this gate checks the
//       binding/shape + coverage, not the pairing math), OR
//   (b) be explicitly parked with `compute_proof_ready:"deferred"`.
// A gpu:false node that is neither proven nor deferred FAILS. gpu:true nodes are OUT OF SCOPE (heavy /
// Monte-Carlo compute whose in-guest proving cost is prohibitive per SPEC §18.2) and reported informationally.
//
// RATCHET: the count of deferred gpu:false nodes must be <= the pinned baseline (scripts/compute-proof-baseline.json).
// Counts only go DOWN. Proving a deferred node (attach compute_proof, drop the deferred flag) lowers the count;
// the baseline is then tightened with --update-baseline. Once the baseline reaches 0, every new gpu:false node
// must ship a proof or an explicit deferral — no silent backsliding. This mirrors the copy-hallmarks-baseline
// and dead-link-baseline patterns already in this repo.
//
// PROVENANCE DISCRIMINATOR (S18-BASELINE-GUARD-1): a raised ceiling is legal ONLY for a brand-new node — never
// for a node that used to be proven and quietly became deferred. `--update-baseline` used to rewrite
// `deferred_nodes` wholesale with no way to tell the two cases apart (measured 2026-07-31: a ceiling raise from
// a legitimate two-new-node ship looked byte-identical to a proof regression absorbed into the same rewrite).
// The baseline now also pins `known_gpu_false_nodes` — every live gpu:false node's name as of the last pin,
// proven or deferred, i.e. "the whole set the gate has ever seen". For a name newly appearing in `deferred_nodes`:
//   - name NOT in `known_gpu_false_nodes`  → brand-new node, the raise is legal.
//   - name already in `known_gpu_false_nodes` but NOT previously in `deferred_nodes` → it was proven before and
//     is deferred now — a regression — the gate FAILS naming it, in both strict mode and inside --update-baseline
//     itself (a regression blocks the rewrite; it does not get silently absorbed).
// NOTE: this deliberately does NOT use git history to find "the previous state" — every workflow in this repo
// checks out with `fetch-depth: 1` (verified 2026-07-31), so `git show HEAD~1:...` has no parent commit to read
// in CI. The snapshot lives in the baseline file itself instead, so the discriminator needs no git and cannot be
// starved by shallow-clone CI.
//
// This is the §18 analogue of check-kernel-coverage.mjs (§17 registration) and verify-proof-surface.mjs (§16
// page surface). Zero-dependency. Wired into scripts/preflight.mjs + .github/workflows/deploy-to-dreamhost.yml.
//
// ── ADVISORY-ON-PR / HARD-ON-MAIN (PROVE-COVERAGE-GATE-SPLIT-1, 2026-08-22) ────────────────────────
// ⛔ THE DEFECT THIS CLOSES: this gate reads chaingraph.json and NOTHING ELSE (CG_PATH below). Since
// ASSEMBLE-MAINSIDE-1, chaingraph.json is a SHARED DERIVED artifact with a single writer — main's
// derived-artifacts-regen.yml (SO #35, COVERED id 'chaingraph-assemble'). A prove PR therefore edits the
// node SHARDS (chaingraph/graph/nodes/**) and is FORBIDDEN to reassemble chaingraph.json itself. The
// committed monolith stays stale for the whole life of that PR, so:
//   • the deferred set this gate reads still names every node the PR just proved, and
//   • the baseline the PR correctly lowers no longer names them,
// which is byte-identical, to this gate, to N FABRICATED PROOF REGRESSIONS. Measured 2026-08-22:
// PROVE-LAND-RECONCILE-1 declared both prove PRs "structurally unlandable in current shape" on exactly
// this, its second blocker — "removing the 5 tripped the provenance discriminator as 5 fabricated
// regressions". A gate a branch is FORBIDDEN to satisfy must not block that branch.
//
// ✅ THE SPLIT — the same one check-kernel-coverage.mjs (§17, single-writer index.mjs) already applies,
// deliberately NOT a third pattern: the gate RUNS IN FULL and PRINTS ITS FULL FAILURE OUTPUT in both
// contexts; only the exit code differs. isMainContext() (scripts/derived-artifacts.mjs) FAILS CLOSED —
// `pull_request` and `merge_group` are the only two affirmative PR proofs in CI, a resolvable non-main
// feature branch is the only one locally, and every other/undeterminable state BLOCKS.
//   • PR / merge_group  → print + ::warning + exit 0. Main's regen reassembles chaingraph.json on merge.
//   • push:main, schedule, dispatch, unknown → exit 1, unchanged. ⛔ THE MAIN-SIDE JOB IS UNTOUCHED: a
//     genuine fabricated regression survives to main post-regen (the reassembled monolith then really does
//     say fewer nodes are proven than the baseline pins) and HARD-fails there — in deploy-to-dreamhost.yml
//     and in land-verify.yml's push:main run. The split relaxes the PR side only, NEVER the main side.
// ⚠ --update-baseline is NOT context-split: it is an explicit, deliberate act, and its regression refusal
// stays hard in every context.
//
// Usage:
//   node scripts/check-compute-proof-coverage.mjs                  strict: exit 1 on any violation on MAIN;
//                                                                  exit 0 + ::warning on a PR (split above)
//   node scripts/check-compute-proof-coverage.mjs --summary        counts only, exit 0
//   node scripts/check-compute-proof-coverage.mjs --list-deferred  print the deferred gpu:false set, exit 0
//   node scripts/check-compute-proof-coverage.mjs --update-baseline rewrite the baseline to the current state
//                                                                  (deliberate hand act; refuses on regression)
//   node scripts/check-compute-proof-coverage.mjs --regen-baseline  main-side single writer (COVERED id
//                                                                  'compute-proof-baseline'); on regression it
//                                                                  writes nothing, warns, exits 0
//
// ── SINGLE WRITER (PROVE-BASELINE-SINGLE-WRITER-1, 2026-10-19) ──────────────────────────────────────
// Prove PRs and node PRs NEVER edit scripts/compute-proof-baseline.json. Parallel PRs used to conflict
// on it serially, and four PRs merging the same "13 -> 12" hunk left the ceiling 3 too high. Now:
//   • a prove PR lowers the live deferred count; the old ceiling still holds it (count <= ceiling);
//   • a node PR adds a brand-new deferred node; ratchetBreach() exempts names absent from the pin;
//   • main's regen (--regen-baseline) pins the lowered count and the new names after merge.
// What never changed: a node that was known at the last pin and is deferred now is a regression and
// fails in every context (findRegressions), and the ceiling still binds every pinned node.
//
// Self-test (SO #40b, proven-to-reject): scripts/check-compute-proof-coverage.test.mjs — drives the pure
// evaluateCoverage() / findRegressions() / ratchetBreach() / disposition() exports below over in-memory
// fixtures, including the reshaped-prove-PR fixture that motivated this split.

import { readFileSync, writeFileSync, existsSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { isMainContext, derivedResolve } from './derived-artifacts.mjs';
import { loadRatchetBaselineOrExit, readBaselineForUpdate, assertFiniteCeiling } from './ratchet-baseline.mjs';
import { sealParameterSet } from '../chaingraph/kernels/_computeproof.mjs';

// ── LEGACY COUNT (RISC0-310-R4-DUAL-VERIFIER-1) ────────────────────────────────────────────────────
// A receipt whose imageId is in the legacy (risc0 3.0.x) allowlist can only ever verify under the legacy
// parameter set: "not yet re-sealed", never evidence. It is COUNTED here, not treated as missing (a
// same-bytes revert of a re-seal batch must stay green), against a down-only ceiling over live nodes.
// The count is by imageId (no pairing; ledger parity and compute-proof.test run the pairing). Lower the
// ceiling only in a separate PR after a re-seal batch's rollback window, never in the batch itself and never
// automatically by main's regen (a same-bytes revert restores legacy receipts; scripts/check-reseal-batch.mjs
// refuses a ceiling move inside a batch).
export const LEGACY_CEILING = 730;

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = resolve(HERE, '..');
// MERGEGROUP-HARD-GATES-1: on merge_group the job assembles the monolith
// ephemerally into $DERIVED_ROOT (never in-tree), so THIS gate — the §18
// deferred ratchet — reads THAT monolith and is HARD there (isMainContext's
// third state). Everywhere else DERIVED_ROOT is unset and this resolves to the
// committed chaingraph.json exactly as before. The shards, fixtures and the
// baseline stay repo-rooted: they are authored, not derived.
// S18_DERIVED_ROOT (2026-10-16): a PR-only scratch assembly that scripts-verify mounts for THIS gate
// alone. The PR-side §18 ratchet is hard, but a first-prove PR edits shards only, so the committed
// monolith still names its node as deferred. DERIVED_ROOT (merge_group/main) always wins; this
// variable is read by no other gate, so no other gate's PR-side disposition moves.
const CG_PATH = (!process.env.DERIVED_ROOT && process.env.S18_DERIVED_ROOT)
  ? resolve(process.env.S18_DERIVED_ROOT, 'chaingraph', 'chaingraph.json')
  : derivedResolve('chaingraph', 'chaingraph.json');
const FIXTURES_DIR = resolve(REPO, 'chaingraph', 'kernels', 'fixtures');
const BASELINE_PATH = resolve(HERE, 'compute-proof-baseline.json');

// RATCHET-BASELINE-LOADER-1: every key this gate actually reads out of the baseline, declared so the
// shared loader can hard-fail on any of them being absent or the wrong type. The two node lists are
// required, not optional: `deferred_nodes ?? []` / `known_gpu_false_nodes ?? []` would silently turn
// every proof REGRESSION into a legitimate-looking brand-new node (the S18-BASELINE-GUARD-1 discriminator
// reads exactly these two lists).
const BASELINE_REQUIRED_KEYS = [
  'deferred',
  { key: 'deferred_nodes', type: 'name-list' },
  { key: 'known_gpu_false_nodes', type: 'name-list' },
];
const BASELINE_OPTS = {
  label: '§18 compute-proof coverage ratchet',
  repinCommand: 'node scripts/check-compute-proof-coverage.mjs --update-baseline',
};

const SUMMARY = process.argv.includes('--summary');
const LIST_DEFERRED = process.argv.includes('--list-deferred');
const UPDATE_BASELINE = process.argv.includes('--update-baseline');

const VALID_RECEIPT_FORMATS = new Set(['groth16-bn254', 'stark']);

// §18.6(b): a deferred node's reason must be a real, non-empty, non-placeholder string — not just present.
const PLACEHOLDER_REASONS = new Set(['todo', 'tbd', 'n/a', 'na', 'placeholder', 'reason', 'deferred', 'pending', 'xxx', 'tk', '...', '-']);
function isPlaceholderReason(s) {
  return PLACEHOLDER_REASONS.has(s.trim().toLowerCase());
}

// ── classifyNode ──────────────────────────────────────────────────────────────────────────────────
// Returns { state: 'proven' | 'deferred' | 'missing', problems: string[] } where a 'proven' node with a
// malformed proof is downgraded to 'missing' with the specific defects listed. Works for any live node
// (gpu:false or gpu:true) — exported so scripts/counts.mjs can derive the ZK100 figure from the same
// classifier this gate uses, per ZK100-MESSAGING-SPEC.md §1.2 ("one classifier, two callers").
export function classifyNode(node) {
  const name = node.mcp_name || node.tool_id || '(unnamed)';
  const cp = node.audit_signature?.compute_proof ?? node.compute_proof; // canonical home is audit_signature (§18.0)
  if (cp) {
    const problems = [];
    if (cp.type !== 'ZkVmReceipt') problems.push(`type must be "ZkVmReceipt" (got ${JSON.stringify(cp.type)})`);
    if (!VALID_RECEIPT_FORMATS.has(cp.receiptFormat)) problems.push(`receiptFormat must be one of ${[...VALID_RECEIPT_FORMATS].join('/')} (got ${JSON.stringify(cp.receiptFormat)})`);
    if (typeof cp.imageId !== 'string' || !cp.imageId.startsWith('sha256:')) problems.push('imageId missing or not sha256:-form');
    if (typeof cp.seal !== 'string' || cp.seal.length === 0) problems.push('seal missing or empty');
    if (!cp.journal || typeof cp.journal !== 'object') problems.push('journal missing');
    else if (cp.journal.output === undefined) problems.push('journal.output missing (the committed public output — MUST equal output_payload, §18.0)');
    // ⛔⛔ A VERIFYING SEAL IS NOT EVIDENCE THE COMPUTATION SUCCEEDED (PRIVIN-GUEST-EXTEND-1, 2026-08-04).
    // CCPCORE-PROVE-1 measured the universal guest emitting a VALID groth16 seal over
    // {"error":"ocg_run","code":-3,"msg":…} for art-529. The seal was real and it verified — it just
    // proved that the kernel THREW. Every other check here passes on such a receipt (type, format,
    // imageId, seal are all well-formed, and `output` is merely "not undefined"), so the whole estate
    // read it as green and only a hand-run journal inspection caught it. The two lines below make that
    // inspection structural: a journal that commits an error, or whose committed output is not the
    // output_payload OBJECT §18.0 requires it to equal, is a malformed proof -> node is 'missing'.
    else if (cp.journal.error !== undefined) problems.push(`journal commits an ERROR, not a result (${JSON.stringify(cp.journal.error)}) — a verifying seal over a failed run is not a proof of computation (§18.0)`);
    else if (typeof cp.journal.output !== 'object' || cp.journal.output === null || Array.isArray(cp.journal.output)) problems.push(`journal.output must be the output_payload object (§18.0), got ${Array.isArray(cp.journal.output) ? 'an array' : JSON.stringify(cp.journal.output).slice(0, 60)}`);
    // Binding: imageId MUST be published in the node's compute_images (§18.1). Skip only if the images list is
    // absent (a §17 gap that check-kernel-identity coverage owns, not this gate).
    const imgIds = (node.compute_images ?? []).map((i) => i.image_id);
    if (imgIds.length && cp.imageId && !imgIds.includes(cp.imageId)) {
      problems.push(`imageId ${cp.imageId} not present in compute_images (§18.1 binding)`);
    }
    return problems.length ? { name, state: 'missing', problems } : { name, state: 'proven', problems: [] };
  }
  if (node.compute_proof_ready === 'deferred') {
    const reason = node.deferred_reason;
    // §18.6(b): deferral is only a valid park state when a stated, non-empty, non-placeholder reason accompanies it.
    if (typeof reason !== 'string' || reason.trim().length === 0) {
      return { name, state: 'missing', problems: ['compute_proof_ready:"deferred" but deferred_reason is missing or empty (§18.6(b))'] };
    }
    if (isPlaceholderReason(reason)) {
      return { name, state: 'missing', problems: [`deferred_reason is a placeholder (${JSON.stringify(reason)}), needs a true, per-node reason (§18.6(b))`] };
    }
    return { name, state: 'deferred', problems: [] };
  }
  return { name, state: 'missing', problems: ['no compute_proof and no compute_proof_ready:"deferred"'] };
}

// ── zkCoverage ────────────────────────────────────────────────────────────────────────────────────
// Pure function over an already-loaded chaingraph object — the ZK100 figure (ZK100-MESSAGING-SPEC.md §1.1):
// count of ALL live nodes (gpu:false or gpu:true) carrying a valid compute_proof, out of all live nodes in
// scope. Unlike the §18 gate below (which only enforces gpu:false), this counts any live node's proof state —
// the gpu flag is irrelevant to whether a node HAS a real receipt, only to whether the gate mandates one.
export function zkCoverage(chaingraph) {
  const liveNodes = (chaingraph.nodes ?? []).filter((n) => n.status === 'live');
  const states = liveNodes.map(classifyNode);
  const provenNodes = states.filter((r) => r.state === 'proven').length;
  const provenTotal = liveNodes.length;
  // FLOOR, never round: with 522 of 523 proven, Math.round yields 100 and the published sentinel
  // reads "100% ... (522 of 523)" — a self-contradicting overclaim. Flooring reports 99, so the
  // percentage can only reach 100 when every in-scope node is genuinely proven (ASSEMBLE-LAND-19).
  const provenPct = provenTotal ? Math.floor((100 * provenNodes) / provenTotal) : 0;
  return { provenNodes, provenTotal, provenPct };
}

// ── legacyReceipts ────────────────────────────────────────────────────────────────────────────────
// Names of LIVE nodes whose receipt imageId selects the legacy parameter set (see LEGACY COUNT above).
export function legacyReceipts(chaingraph) {
  return (chaingraph.nodes ?? [])
    .filter((n) => n.status === 'live')
    .filter((n) => {
      const cp = n.audit_signature?.compute_proof ?? n.compute_proof;
      return !!cp && sealParameterSet(cp.imageId) === 'legacy';
    })
    .map((n) => n.mcp_name || n.tool_id || '(unnamed)');
}

// ── fixtureGap ────────────────────────────────────────────────────────────────────────────────────
// Conformance-fixture presence (§18.0 binding prerequisite).
// A §18 proof binds journal.output == the fixture vector's output_payload; a node that declares
// conformance_fixtures:true but ships NO fixtures file (or an empty one) can never be legitimately proven
// and silently escapes golden-parity / engine-parity / prove (all of which iterate over existing fixture
// FILES and vacuously skip absent ones). W38 art-221..226 merged deferred with this exact gap. Every
// gpu:false live node claiming conformance_fixtures:true MUST have <tool_id>.fixtures.json with >=1 vector.
//
// `readFixture(toolId)` returns the file text, or null when the file does not exist. Injected rather than
// hardcoded so the self-test can drive every branch (absent / unparseable / zero-vector / good) in memory;
// the default reads chaingraph/kernels/fixtures/ exactly as before.
export function defaultReadFixture(toolId) {
  const fpath = resolve(FIXTURES_DIR, `${toolId}.fixtures.json`);
  return existsSync(fpath) ? readFileSync(fpath, 'utf8') : null;
}

export function fixtureGap(node, readFixture = defaultReadFixture) {
  if (node.conformance_fixtures !== true) return null;
  const name = node.mcp_name || node.tool_id || '(unnamed)';
  const text = readFixture(node.tool_id);
  if (text === null || text === undefined) return { name, reason: `declares conformance_fixtures:true but ${node.tool_id}.fixtures.json is MISSING` };
  let fx;
  try { fx = JSON.parse(text); }
  catch (e) { return { name, reason: `${node.tool_id}.fixtures.json is not valid JSON (${e.message})` }; }
  if (!Array.isArray(fx.vectors) || fx.vectors.length === 0) return { name, reason: `${node.tool_id}.fixtures.json has zero vectors` };
  return null;
}

// ── evaluateCoverage ──────────────────────────────────────────────────────────────────────────────
// Pure partition of an already-loaded chaingraph object into the §18 buckets the strict gate reports on.
// Exported so the self-test drives the SHIPPED classifier, never a stand-in (SO #34: verify by mutation).
export function evaluateCoverage(chaingraph, readFixture = defaultReadFixture) {
  const live = (chaingraph.nodes ?? []).filter((n) => n.status === 'live');
  const gpuFalse = live.filter((n) => n.gpu === false);
  const gpuTrue = live.filter((n) => n.gpu === true);
  const results = gpuFalse.map(classifyNode);
  return {
    gpuFalse,
    gpuTrue,
    proven: results.filter((r) => r.state === 'proven'),
    deferred: results.filter((r) => r.state === 'deferred'),
    missing: results.filter((r) => r.state === 'missing'),
    fixtureGaps: gpuFalse.map((n) => fixtureGap(n, readFixture)).filter(Boolean),
    legacy: legacyReceipts(chaingraph),
  };
}

// ── legacyBreach ─────────────────────────────────────────────────────────────────────────────────
// Down-only ceiling on the legacy count. Pure, so the self-test drives it directly.
export function legacyBreach(legacy, ceiling = LEGACY_CEILING) {
  const c = assertFiniteCeiling(ceiling, { label: '§18 legacy-receipt ceiling', keyName: 'LEGACY_CEILING' });
  return { ceiling: c, count: legacy.length, over: legacy.length > c };
}

// ── findRegressions ──────────────────────────────────────────────────────────────────────────────
// Given the CURRENT deferred set and the OLD (on-disk, pre-write) baseline, name every node that newly
// appears in the deferred set AND already existed (proven or otherwise) at the last pin. That is a proof
// regression, not a legitimate new-node deferral. See the PROVENANCE DISCRIMINATOR header comment.
//
// ⚠ On a PR this function CANNOT distinguish a real regression from the stale-monolith artefact described
// in the ADVISORY-ON-PR header note — both look identical from chaingraph.json alone. That is precisely why
// the DISPOSITION, not this classifier, is what the context split changes: the finding is still computed
// and still printed on a PR, it just does not block a branch that is forbidden to fix it.
export function findRegressions(currentDeferred, oldBaseline) {
  const deferredBefore = new Set(oldBaseline?.deferred_nodes ?? []);
  const knownBefore = new Set(oldBaseline?.known_gpu_false_nodes ?? []);
  const regressions = [];
  const newNodes = [];
  for (const r of currentDeferred) {
    if (deferredBefore.has(r.name)) continue; // already deferred at the last pin — no change to judge
    if (knownBefore.has(r.name)) regressions.push(r.name); // existed at the last pin, wasn't deferred then — regression
    else newNodes.push(r.name); // never seen before — brand-new node, legitimate
  }
  return { regressions, newNodes };
}

// ── ratchetBreach ────────────────────────────────────────────────────────────────────────────────
// The downward-only ceiling check, as a pure function of the current deferred set and the pinned baseline.
// `over` is true when the deferred count ROSE above the pin; `added` names the entrants not in the pin.
//
// ⛔ NO `?? Infinity` DEFAULT — RATCHET-BASELINE-LOADER-1 (gate-integrity F-11). This line used to read
// `baseline?.deferred ?? Infinity`, so a baseline with the key deleted (or the whole file gone, which the
// caller then also tolerated) produced an INFINITE ceiling: `over` was false for every possible count and
// the gate printed its green line. A ceiling that cannot be breached is not a ratchet. The strict caller
// now loads through loadRatchetBaselineOrExit(), and this exported pure function — which the self-test
// calls directly, bypassing that caller — enforces the same rule itself so the guarantee cannot be lost
// at the seam between them.
//
// BRAND-NEW NODES RIDE ABOVE THE CEILING (PROVE-BASELINE-SINGLE-WRITER-1). A deferred node named in
// neither `deferred_nodes` nor `known_gpu_false_nodes` did not exist at the last pin; the ceiling bounds
// only the nodes that did (`counted`), so a node PR no longer has to edit the baseline to land a new
// deferral, and a prove PR no longer has to lower it. Main's regen (`--regen-baseline`, COVERED id
// 'compute-proof-baseline') is the single writer that pins the new names and the lowered count after
// merge. A proven-then-deferred node is still a regression (findRegressions, every context); the
// exemption never reaches it because a known node is never "new".
// ⛔ FAILS CLOSED: with no `known_gpu_false_nodes` array there is no provenance to tell new from old,
// so nothing is exempt and every deferred node counts against the ceiling.
export function ratchetBreach(currentDeferred, baseline) {
  const ceiling = assertFiniteCeiling(baseline?.deferred, { label: '§18 compute-proof deferred ratchet', keyName: 'deferred' });
  const known = new Set(baseline?.deferred_nodes ?? []);
  const knownAll = Array.isArray(baseline?.known_gpu_false_nodes) ? new Set(baseline.known_gpu_false_nodes) : null;
  const newNodes = knownAll
    ? currentDeferred.filter((r) => !known.has(r.name) && !knownAll.has(r.name)).map((r) => r.name)
    : [];
  const counted = currentDeferred.length - newNodes.length;
  return {
    ceiling,
    count: currentDeferred.length,
    counted,
    newNodes,
    over: counted > ceiling,
    added: currentDeferred.filter((r) => !known.has(r.name)).map((r) => r.name),
  };
}

// ── pinnedBaseline ───────────────────────────────────────────────────────────────────────────────
// The baseline object both writers emit (--update-baseline, --regen-baseline), as a pure function of
// the live coverage. Keeping one builder means the two writers cannot drift on shape or sort order.
export function pinnedBaseline(deferred, gpuFalse) {
  return {
    _comment: 'Ratchet ceiling for §18 deferred gpu:false nodes (profile ocg-p18-deterministic). Counts only go DOWN for nodes that existed at the last pin; brand-new deferred nodes ride above the ceiling until main pins them. known_gpu_false_nodes is the provenance snapshot the regression discriminator reads (S18-BASELINE-GUARD-1) — every live gpu:false node name as of this pin, proven or deferred. Single writer: main\'s derived-artifacts regen (node scripts/check-compute-proof-coverage.mjs --regen-baseline). Prove and node PRs never edit this file.',
    deferred: deferred.length,
    deferred_nodes: deferred.map((r) => r.name).sort(),
    known_gpu_false_nodes: gpuFalse.map((n) => n.mcp_name || n.tool_id).sort(),
  };
}

// ── disposition ──────────────────────────────────────────────────────────────────────────────────
// PROVE-COVERAGE-GATE-SPLIT-1. The ONLY place the PR-vs-main split lives: given whether the gate found a
// violation and whether this is a main context, decide the exit code. ⛔ Never consulted for
// --update-baseline, which stays hard everywhere. Failing closed is inherited from isMainContext().
//   failed=false                      → { exit: 0, mode: 'clean'    }
//   failed=true,  mainContext === true → { exit: 1, mode: 'blocking' }   ⛔ main-side job unchanged
//   failed=true,  mainContext === false → { exit: 0, mode: 'advisory' }  ✅ PR-side relaxation, printed in full
// ⚠ FAILS CLOSED, a second time and independently of isMainContext(): the downgrade requires mainContext to
// be the LITERAL boolean false. undefined/null/'' — a caller that forgot the field, or a probe that threw —
// blocks. The relaxation has to be affirmatively earned at both layers, never inherited from a missing value.
export function disposition({ failed, mainContext }) {
  if (!failed) return { exit: 0, mode: 'clean' };
  return mainContext === false ? { exit: 0, mode: 'advisory' } : { exit: 1, mode: 'blocking' };
}

// ── CLI entry point (only runs when this file is executed directly, not when imported) ─────────────
const IS_MAIN = process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (IS_MAIN) {

// ── load ──────────────────────────────────────────────────────────────────────────────────────────
const cg = JSON.parse(readFileSync(CG_PATH, 'utf8'));
const { gpuFalse, gpuTrue, proven, deferred, missing, fixtureGaps, legacy } = evaluateCoverage(cg);

// ── --update-baseline ───────────────────────────────────────────────────────────────────────────
if (UPDATE_BASELINE) {
  // ⚖ THE ONE SANCTIONED ABSENT-BASELINE PATH (RATCHET-BASELINE-LOADER-1). This mode is the file's
  // WRITER: on a first-ever pin there is legitimately nothing to read, and null means "nothing known
  // before", not "the ceiling is infinite" — no ceiling is derived here at all. An EXISTING but corrupt
  // baseline still hard-fails, so a damaged pin can never be overwritten as if it were a clean first pin.
  const oldBaseline = readBaselineForUpdate(BASELINE_PATH, BASELINE_REQUIRED_KEYS, BASELINE_OPTS);
  const { regressions, newNodes } = findRegressions(deferred, oldBaseline);
  if (regressions.length) {
    console.error(`✗ --update-baseline REFUSED — ${regressions.length} node(s) newly appear in the deferred set but already existed at the last pin:`);
    for (const n of regressions) console.error(`  • ${n} — was proven (or otherwise known) before, is now deferred — that's a regression, not a new-node deferral`);
    console.error('  If this is a deliberate re-park of a previously-proven node, that is a Tim call — do not run --update-baseline to absorb it.');
    process.exit(1);
  }
  const baseline = pinnedBaseline(deferred, gpuFalse);
  writeFileSync(BASELINE_PATH, JSON.stringify(baseline, null, 2) + '\n');
  if (newNodes.length) console.log(`  new node(s) accepted: ${newNodes.join(', ')}`);
  console.log(`✓ baseline written: ${deferred.length} deferred gpu:false node(s) → ${BASELINE_PATH}`);
  process.exit(0);
}

// ── --regen-baseline (main-side single writer, PROVE-BASELINE-SINGLE-WRITER-1) ─────────────────────
// Run by derived-artifacts-regen.yml through COVERED id 'compute-proof-baseline', AFTER
// 'chaingraph-assemble', so it reads the freshly reassembled monolith. It pins the live truth the same
// way --update-baseline does (lowered count for proven nodes, brand-new deferred names appended), with
// one difference: a regression is REFUSED WITHOUT FAILING THE PASS. `--regen` stops on the first failing
// generator, and a stopped pass would strand every other derived artifact on main. So on a regression this
// writes NOTHING, prints a ::warning naming the nodes, and exits 0; the strict gate (deploy-to-dreamhost,
// land-verify push:main) stays the place that turns main red on it. The baseline is never rewritten to
// absorb a regression in any mode.
// --check-baseline is its freshness gate (COVERED `gate`): exit 1 when --regen-baseline would rewrite the
// file. Not DERIVED_ROOT-aware, so it is advisory on a PR / merge_group and blocking on main, like every
// other main-regen-owned artifact.
const REGEN_BASELINE = process.argv.includes('--regen-baseline');
const CHECK_BASELINE = process.argv.includes('--check-baseline');
if (REGEN_BASELINE || CHECK_BASELINE) {
  const oldBaseline = readBaselineForUpdate(BASELINE_PATH, BASELINE_REQUIRED_KEYS, BASELINE_OPTS);
  const { regressions, newNodes } = findRegressions(deferred, oldBaseline);
  if (regressions.length) {
    console.error(`::warning title=§18 baseline regen held::${regressions.length} previously-known node(s) are deferred now (${regressions.join(', ')}). Baseline NOT rewritten; the strict §18 gate reds main on this. A deliberate re-park is a Tim call.`);
    process.exit(0);
  }
  const next = JSON.stringify(pinnedBaseline(deferred, gpuFalse), null, 2) + '\n';
  // oldBaseline null = first-ever pin (readBaselineForUpdate's one sanctioned absent path): nothing to compare.
  const prev = oldBaseline ? readFileSync(BASELINE_PATH, 'utf8') : null;
  if (prev === next) {
    console.log(`✓ §18 baseline already current: ${deferred.length} deferred gpu:false node(s)`);
    process.exit(0);
  }
  if (CHECK_BASELINE) {
    console.error(`✗ §18 baseline stale — main's regen would pin ${deferred.length} deferred gpu:false node(s)` +
      (newNodes.length ? ` (new: ${newNodes.join(', ')})` : '') +
      '. Single writer: derived-artifacts-regen.yml (node scripts/check-compute-proof-coverage.mjs --regen-baseline). A PR never edits this file.');
    process.exit(1);
  }
  writeFileSync(BASELINE_PATH, next);
  if (newNodes.length) console.log(`  new node(s) pinned: ${newNodes.join(', ')}`);
  console.log(`✓ §18 baseline regenerated: ${deferred.length} deferred gpu:false node(s) → ${BASELINE_PATH}`);
  process.exit(0);
}

// ── --summary / --list-deferred (non-strict) ──────────────────────────────────────────────────────
if (SUMMARY || LIST_DEFERRED) {
  console.log(`§18 compute-proof coverage — gpu:false live: ${gpuFalse.length} | proven: ${proven.length} | deferred: ${deferred.length} | missing: ${missing.length}   (gpu:true out-of-scope: ${gpuTrue.length}) | legacy receipts (live, not yet re-sealed): ${legacy.length} of ceiling ${LEGACY_CEILING}`);
  if (LIST_DEFERRED) for (const r of deferred) console.log('  deferred: ' + r.name);
  if (missing.length) for (const r of missing) console.log('  MISSING:  ' + r.name + ' — ' + r.problems.join('; '));
  if (fixtureGaps.length) for (const g of fixtureGaps) console.log('  NO-FIXTURE: ' + g.name + ' — ' + g.reason);
  process.exit(0);
}

// ── strict gate ───────────────────────────────────────────────────────────────────────────────────
let failed = false;

// (1) every gpu:false live node must be proven or deferred; a malformed proof is a MISSING with defects.
if (missing.length) {
  failed = true;
  console.error(`✗ §18 coverage FAILED — ${missing.length} gpu:false live node(s) neither carry a valid compute_proof nor are marked compute_proof_ready:"deferred":`);
  for (const r of missing) console.error(`  • ${r.name} — ${r.problems.join('; ')}`);
  console.error('\nFix each: attach a verified audit_signature.compute_proof (see WAVE-V0.6-SECTION18-MANDATE-BUILD-SPEC.md §2),');
  console.error('or park it with compute_proof_ready:"deferred" (+ a deferred_reason) if its in-guest proving cost is prohibitive (SPEC §18.2/§18.6).');
}

// (1b) conformance-fixture presence: a node claiming conformance_fixtures:true MUST ship a non-empty
// fixtures file — otherwise it can never be legitimately proven and slips through every fixture-driven gate.
if (fixtureGaps.length) {
  failed = true;
  console.error(`\n✗ §18 conformance-fixture coverage FAILED — ${fixtureGaps.length} gpu:false live node(s) declare conformance_fixtures:true but have no usable fixtures file:`);
  for (const g of fixtureGaps) console.error(`  • ${g.name} — ${g.reason}`);
  console.error('\nAuthor chaingraph/kernels/fixtures/<tool_id>.fixtures.json with >=1 vector (policy_parameters + output_payload from compute()),');
  console.error('then run: node chaingraph/kernels/golden-parity.test.mjs --update. A deferred node still needs fixtures to be provable later.');
}

// (1c) legacy-receipt ceiling (RISC0-310-R4-DUAL-VERIFIER-1): counted, never "missing"; down only.
{
  const lb = legacyBreach(legacy);
  if (lb.over) {
    failed = true;
    console.error(`\n✗ §18 legacy-receipt ceiling FAILED — ${lb.count} live node(s) carry a receipt under a legacy (risc0 3.0.x) image id, ceiling is ${lb.ceiling} (down only). A new receipt must be sealed under a current (risc0 3.1.0) guest image.`);
  }
}

// (2) ratchet: deferred count must not exceed the pinned baseline.
// (2b) provenance discriminator: independent of the ceiling — a swap (one regression in, one legit prove out)
// can hold the count flat and still hide a proof regression, so this always runs, not just when the ceiling
// is breached. See the PROVENANCE DISCRIMINATOR header comment.
// ⛔ NO existsSync() BRANCH — RATCHET-BASELINE-LOADER-1 (gate-integrity F-11). This block used to be
// wrapped in `if (existsSync(BASELINE_PATH))` with an `else` that printed "⚠ no baseline … (not
// blocking)" and fell through to the green line. Deleting one file therefore disabled BOTH controls this
// block holds — the provenance discriminator AND the ceiling — with nothing red anywhere. The loader
// hard-exits 1 on missing/unparseable/missing-key/non-finite instead.
// ⚠ DELIBERATELY NOT SUBJECT TO THE ADVISORY-ON-PR SPLIT ABOVE. That split exists for ONE reason: this
// gate reads chaingraph.json, a main-only generated monolith a PR is FORBIDDEN to reassemble, so a PR
// cannot satisfy it. The baseline file has the opposite provenance — it is an ordinary committed file
// that the PR itself may edit or delete — so a PR is fully able to satisfy this, and it blocks there too.
const baseline = loadRatchetBaselineOrExit(BASELINE_PATH, BASELINE_REQUIRED_KEYS, BASELINE_OPTS);
{
  const { regressions } = findRegressions(deferred, baseline);
  if (regressions.length) {
    failed = true;
    console.error(`\n✗ §18 deferred-provenance FAILED — ${regressions.length} node(s) newly appear in the deferred set but already existed (proven, or otherwise known) at the last baseline pin:`);
    for (const n of regressions) console.error(`  • ${n} — was proven before, is now deferred (regression, not a new-node deferral)`);
    console.error('  If this is a deliberate re-park of a previously-proven node, that is a Tim call — do not run --update-baseline to absorb it silently.');
  }

  const ratchet = ratchetBreach(deferred, baseline);
  if (ratchet.over) {
    failed = true;
    console.error(`\n✗ §18 deferred ratchet FAILED — ${ratchet.counted} deferred gpu:false node(s) that existed at the last pin, baseline ceiling is ${ratchet.ceiling} (counts only go DOWN).`);
    if (ratchet.added.length) console.error('  Deferred node(s) not in the pinned deferred set: ' + ratchet.added.join(', '));
    console.error('  Brand-new nodes are already exempt; this breach is among nodes the baseline knew. Prove them, or treat it as a regression (a Tim call).');
  }
  if (ratchet.newNodes.length) {
    console.log(`  §18 brand-new deferred node(s) above the ceiling, pinned by main's regen after merge: ${ratchet.newNodes.join(', ')}`);
  }
}

// ── disposition: advisory on a PR, hard on main (PROVE-COVERAGE-GATE-SPLIT-1) ──────────────────────
// ⛔ NOTHING ABOVE IS SKIPPED OR SILENCED — every check ran and every failure line is already on stderr.
// Only the exit code is decided here. chaingraph.json is single-writer-on-main (SO #35), so a PR that
// correctly does NOT reassemble it reads as a fabricated regression through no fault of its own; main's
// post-merge regen is where the monolith becomes current, and that is where this stays hard.
const MAIN_CONTEXT = isMainContext();
const { exit, mode } = disposition({ failed, mainContext: MAIN_CONTEXT });
if (mode === 'advisory') {
  console.error('\n::warning title=Advisory: §18 compute-proof coverage::chaingraph.json is a generated monolith only the main-branch regeneration job may rewrite, so a branch that proves nodes edits the shards and cannot reassemble it — the deferred set read above is STALE for the life of this branch. Main reassembles it post-merge and this gate is HARD there. Advisory here, never on main.');
  process.exit(0);
}
if (exit !== 0) process.exit(exit);
console.log(`✓ §18 coverage clean — ${proven.length}/${gpuFalse.length} gpu:false live nodes proven, ${deferred.length} deferred (≤ baseline), ${gpuTrue.length} gpu:true out-of-scope; ${legacy.length} live legacy receipt(s) (≤ ${LEGACY_CEILING}).`);

} // IS_MAIN
