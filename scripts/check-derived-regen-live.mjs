#!/usr/bin/env node
/**
 * scripts/check-derived-regen-live.mjs — DERIVED-SET-SELFTEST-1
 *
 * ── WHY THIS GATE EXISTS ─────────────────────────────────────────────────────
 * scripts/check-derived-declare-parity.mjs proves the declared set is INTERNALLY
 * consistent by STATICALLY parsing generator source — it never runs anything.
 * That leaves exactly the defect class a static parser cannot see: a regen
 * command whose LITERAL text passes every check but, when actually EXECUTED,
 * (a) does not write at all (the missing-`--write`-flag shape that regressed
 * kernel-index to a silent no-op regen), or (b) writes somewhere the declared
 * `artifacts[]` doesn't cover (the shape that took down a whole regen run when
 * `chaingraph.meta.json` / `docs/catalog.json` escaped the anti-escape guard —
 * SO #47). Both incidents are provable only by RUNNING the command and watching
 * the filesystem and `git status`, which is what this gate does — SO #40(c)'s
 * idempotence proof, applied to the declared LIST itself rather than to one
 * generator's output.
 *
 * ── METHOD ───────────────────────────────────────────────────────────────────
 * Runs in a THROWAWAY git worktree (`git worktree add --detach`, off HEAD),
 * never the shared tree (SO #3 + P13). For every COVERED entry with a `regen`
 * command, in array order (the declared dependency order — `after:` chains
 * like euc-register -> euc-register-page depend on it):
 *
 *   1. PROBE: append one `~` byte to every declared FILE artifact (and, for a
 *      declared DIRECTORY artifact, to one representative file inside it, if
 *      any exists). This guarantees real, unambiguous drift exists before the
 *      command runs — on an already-fresh `main` most generators are
 *      legitimately no-ops (SO #35's whole point), so "did it write anything"
 *      is meaningless without first creating something for it to fix.
 *      `~` specifically, not a space — see runLiveScan()'s inline comment for
 *      the two false-positive classes measured with a space and why `~` (a
 *      non-whitespace byte) closes both.
 *   2. Run the entry's `regen` command for real.
 *   3. CLASS A (no-write): compare the file's mtime before vs after this
 *      entry's regen call. Unchanged means the command never opened it for
 *      writing at all — RED. (Byte content is NOT the signal — most generators
 *      here read-and-splice their own TARGET, so bytes outside a marker region
 *      pass through unchanged even on a real write; mtime is what a real
 *      `writeFileSync` call always moves, measured directly — see the inline
 *      comment at the probe site.)
 *   4. CLASS B (escape): `git status --porcelain -z`, diffed against the
 *      snapshot taken before this entry ran, must name only paths inside this
 *      entry's declared `artifacts[]` (file exact match, or nested under a
 *      declared directory). Anything else is an undeclared write — RED.
 *   5. Restore every probed path via `git checkout -- <path>` before the next
 *      entry runs, so a genuine CLASS A defect in entry N cannot cascade into
 *      a false reading for entry N+1 (e.g. euc-register-page reading a still-
 *      broken register entry that euc-register left unwritten).
 *
 * CLASS C (duplicate) needs no execution: two entries legitimately sharing one
 * output file (marker-region cooperators — `chain-index`/`chaingraph-hub` on
 * `chaingraph-hub.html`, `counts`/`debt-ledger` on `fv-explainer.html`, both
 * documented in derived-artifacts.mjs) is by design and already surfaced as an
 * advisory by check-derived-declare-parity.mjs's own dedupe WARN. What is NEVER
 * legitimate is the SAME entry listing the SAME path twice in its own
 * `artifacts[]` — a pure authoring duplicate (the mined `fv-explainer.html`
 * incident) — so that shape alone is HARD here.
 *
 * ⛔ SO #35 untouched: this reads and executes generators to validate the
 * MANIFEST, it never becomes a second writer of any shared artifact — nothing
 * from the scratch worktree is ever committed, and the worktree is destroyed
 * (`git worktree remove --force`) before this process exits.
 *
 * ── PER-ENTRY TIMEOUT (DERIVED-REGEN-LIVE-SELFTEST-TIMEOUT-1) ────────────────
 * Every regen/gate command this file executes is bounded. Before 2026-09-28 the
 * per-entry `execSync` carried no `timeout`, so one command that waited on the
 * network, on a lock in the scratch tree, or on a child reading stdin blocked
 * the WHOLE gate — and, because preflight.mjs runs inside the pre-push hook,
 * wedged the push with it: measured on the #2101 branch, ~4 % CPU for 20+
 * minutes, killed twice, with no line in the log naming which entry was stuck
 * (ORCH-332, 2026-09-27). Three things close that:
 *   - `timeout: ENTRY_TIMEOUT_MS` (default 180 s, env override
 *     `DERIVED_REGEN_LIVE_TIMEOUT_MS`) + `killSignal: 'SIGKILL'`, and
 *     `stdio[0] = 'ignore'` so no child can block on stdin in the first place.
 *   - a TIMEOUT is its own reported state, named by ENTRY, with the elapsed
 *     seconds and the last 20 output lines — and the scan CONTINUES to the next
 *     entry, so one hung generator can no longer hide every other entry's
 *     verdict (it still hard-fails the gate, exit 1).
 *   - a progress line per target as it starts and ends, so even a run that dies
 *     to an outer kill leaves its culprit named in the log.
 *
 * ── PROBE-TARGET DE-DUPLICATION (DERIVED-REGEN-PROBE-DEDUP-1, 2026-09-28) ────
 * The live scan is O(probe targets), not O(entries): the #2104 full run walked
 * 785 probe targets for 48 regen commands (node-page-footers alone 731 of the
 * 785, ~8-9 min inside one entry id; nav-island 44.4 s for one target) for a
 * 26 min 15 s wall with zero timeouts and exit 0. Every command returned well
 * inside the 180 s per-entry bound, so no bound can shorten the wall — only
 * de-duplication can. Entries legitimately sharing one output file (the
 * marker-region cooperator pattern CLASS C treats as advisory — counts/catalog
 * on mcp/*.json, llms.txt, index.html; chain-index/chaingraph-hub/stats on
 * chaingraph-hub.html; counts/node-page-footers on four node pages; …) each
 * re-probed the SAME bytes and re-ran a regen cycle against them. Now the
 * unique-target set is built once per scan (and per --only run — its covered
 * list is already scoped): the FIRST entry in declared array order to reach a
 * target probes it and runs its cycle exactly once; every LATER entry targeting
 * the same resolved bytes (same absolute path — including a directory artifact
 * whose representative file collides with another entry's file declaration)
 * INHERITS that cycle's verdict instead of repeating it. The inherited verdict
 * is attributed to the inheriting entry (its id/path, the owning run's
 * regen/elapsed/output), so per-entry verdicts and the report shape are
 * unchanged; a progress line marks each reuse. Per-entry progress lines now
 * report the entry's declared target count next to how many are unique to
 * probe, and the scan-end line totals visits vs unique probe cycles, so the
 * saving is visible in the log. Per-target probe isolation INSIDE one entry
 * (one probe per declared target, regen per probe — the runLiveScan docstring's
 * counts/19-paths rationale) is untouched: only the CROSS-ENTRY repeat of the
 * same bytes is collapsed. Verdict classes, the 180 s per-entry bound, --check
 * mtime comparisons and exit codes are unchanged.
 *
 * ── CROSS-INSTANCE SCAN MUTEX (REGEN-CHECK-CONCURRENCY-HEAL-1, 2026-10-08) ───
 * WHY: this is the estate's most expensive gate — hundreds of probe cycles,
 * each one a `cmd.exe → node` generator spawn plus two `git status` walks and
 * a `git checkout` over a freshly materialized ~12k-file scratch worktree —
 * and every `repo/scripts/`-touching push runs it from the pre-push hook. The
 * estate's normal operating state is SEVERAL builders pushing in parallel,
 * and when their full suites reach this gate together the cycles multiply
 * until the gate starves: measured 2026-10-08 (this row's claim-time repro +
 * JCS-PREFIX-ARTIFACT-NOTE-2's six blocked pushes), two concurrent `--check`
 * instances on one checkout were both still mid-scan past seven minutes with
 * ~0.6 s of child wall per probe cycle, and five concurrent instances across
 * sessions left suites killed at 50-60 min and 38 stale `derived-regen-live-*`
 * scratch worktrees (two permanently `locked (reason: initializing)`)
 * registered against the shared `.git` — every dead instance's
 * withScratchWorktree cleanup had lost its process. The scan is correct alone
 * and self-starving in a crowd: a resource problem, not a verdict problem, so
 * the CLI scan paths now SERIALIZE on a mutex instead of racing.
 *
 * MECHANISM (`withScanLock`): one-scan-at-a-time via an atomically created
 * directory (`mkdirSync` is atomic on POSIX and Windows) inside the repo's
 * COMMON git dir — the one filesystem root every worktree of a checkout
 * shares, so two builders pushing from different worktrees collide exactly
 * there and nowhere else. A loser WAITS (250 ms polls, one stderr heartbeat
 * line every 30 s so a hook log names the waiter) and takes its turn; a
 * single scan pays one mkdir + one rmdir, so the solo baseline is untouched.
 * Stale-lock defense: the owner records its pid in `owner.json`; a waiter
 * that finds a DEAD owner pid (the harness exit-137 kill shape) steals the
 * lock immediately instead of waiting forever; a NAMED-owner lock older than
 * `DERIVED_REGEN_LIVE_LOCK_STEAL_MS` (default 60 min — liveness is the
 * primary signal, age only defeats pid recycling) is stolen even from a
 * nominally-live pid, and an OWNERLESS lock (a crash between mkdir and the
 * owner.json write) older than 5 min is stolen regardless — the only
 * legitimate ownerless state is microseconds wide, so a minutes-old
 * ownerless lock is a dead process and must not wedge every waiter for an
 * hour. A lock with no readable owner that is YOUNG is assumed to be an
 * acquirer mid-write: never stolen on sight. Release removes the directory only if the pid inside
 * is still ours, so a stolen-and-reacquired lock is never deleted by its
 * dead hand. The mutex is advisory and fail-open: if the common git dir
 * cannot be resolved the scan runs unlocked with a stderr warning — degraded
 * to the old concurrency, never blocked from running. Scope: the CLI scan
 * paths only (`--check`, report mode, `--only`) — `--self-test`, `--list`
 * and `runLiveScan` (the paired test file's synthetic fixtures) never queue.
 *
 * ── ENTRY-SCOPED MODE, --changed <base-ref> (DERIVED-SET-SELFTEST-HOOK-SCOPE-1) ─
 * The full scan measured 26 min 15 s wall (PR #2104) with ZERO per-entry
 * timeouts — no bound shortens that wall; only running fewer entries can. But
 * preflight runs inside the pre-push hook, and the hook's full-suite trigger
 * (scripts/prepush-full-trigger.mjs) fires on ANY repo/scripts/ diff, so three
 * desk pushes in a row (2026-10-20 to 10-22) sat in this one gate until the
 * 60-minute lane cap and were each completed as a declared --no-verify. The
 * hook's own design (PREFLIGHT-QUICK-1) says the full suite is owed only when
 * it can be PAID. `--changed <base-ref>` is the paid subset for the hook leg:
 * run ONLY the covered entries the pushed diff can affect, selected by
 *   - any script named by the entry's regen or gate command appearing in
 *     `git diff --name-only <base>...HEAD` — every chained (`&&`/`||`/`;`)
 *     sub-command's script, not just primaryScriptPath's first token
 *     (DERIVED-SELFTEST-SCOPE-CLOSURE-1: the second script of a chained regen
 *     command — e.g. append-absence-lineage-record.mjs in the
 *     registry-absence-tree entry — was never a key);
 *   - the transitive static import closure of those scripts — a file they
 *     IMPORT is an input exactly as much as the scripts themselves (measured
 *     2026-11-22: a rename inside scripts/counts.mjs, imported by
 *     gen-evidence-register.mjs / gen-guides-index.mjs / gen-debt-ledger.mjs
 *     and others, selected 0 of 61 entries while verify-counts --check exited
 *     1). The closure reuses the lexical-extractor discipline of
 *     check-derived-declare-parity.mjs (primaryScriptPath is imported from
 *     there; the specifier scan is that file's strip-line-comments-and-regex
 *     approach, not a second parser), and an entry whose closure cannot be
 *     built FAILS OPEN — it is selected;
 *   - any path inside the entry's declared artifacts[] appearing there — most
 *     generators here read-and-splice their own declared artifacts, so those
 *     are INPUTS exactly as much as outputs, and derived-artifacts.mjs lists
 *     them per entry;
 *   - a touched scripts/derived-artifacts.mjs, or a touched copy of THIS gate's
 *     own script or its test, selects ALL entries — the declaration or the
 *     verdict machinery itself moved, so the scoping decision cannot be
 *     trusted to survive it (the same reasoning as DERIVED-SET-SELFTEST-
 *     TRIGGER-1's trigger set);
 *   - an undeterminable diff FAILS OPEN: every entry runs.
 * NO GATE IS REMOVED: every CI context still runs the FULL live scan exactly
 * as before — the workflows invoke preflight bare (no --changed), and
 * preflight.mjs appends `--changed <ref>` ONLY on the pre-push/incremental leg
 * (its own --changed mode, "local/pre-push runs only", is the context signal;
 * DERIVED_REGEN_LIVE_FULL=1 in the environment is the kill-switch that forces
 * the full scan even there). Multi-target entries that share one command still
 * run it once per unique probe target (the PROBE-DE-DUPLICATION section above
 * — scoping selects entries; the scan de-duplicates cycles). `--check` with no
 * `--changed` is byte-for-byte the previous behaviour.
 *
 * Usage:
 *   node scripts/check-derived-regen-live.mjs           # human-readable report
 *   node scripts/check-derived-regen-live.mjs --check    # exit 0/1, wired into preflight (scoped)
 *   node scripts/check-derived-regen-live.mjs --check --changed origin/main
 *                                           # hook/pre-push form (DERIVED-SET-SELFTEST-HOOK-SCOPE-1):
 *                                           # run ONLY the covered entries the diff vs <ref> touches
 *   node scripts/check-derived-regen-live.mjs --list     # print covered entries + regen commands, run nothing
 *   node scripts/check-derived-regen-live.mjs --only <entry>   # run ONE entry (diagnosis)
 *   node scripts/check-derived-regen-live.mjs --self-test      # fixture proof of the timeout path (no real generator)
 *   DERIVED_REGEN_LIVE_TIMEOUT_MS=30000 node scripts/check-derived-regen-live.mjs --only counts
 *   DERIVED_REGEN_LIVE_LOCK_STEAL_MS=60000 node scripts/check-derived-regen-live.mjs --check
 *
 * Scratch-setup knobs (DERIVED-REGEN-LIVE-HARDEN-1, see withScratchWorktree):
 *   DERIVED_REGEN_LIVE_WORKTREE_TIMEOUT_MS   bound on `git worktree add` (default 300000); exceeding it FAILS
 *   DERIVED_REGEN_LIVE_STALE_SCRATCH_MS      age past which a leftover scratch worktree is swept (default 6 h)
 *   DERIVED_REGEN_LIVE_SWEEP=0               skip the stale-scratch sweep (diagnosis only)
 */
import { execSync } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, writeFileSync, readdirSync, statSync, rmSync } from 'node:fs';
import { tmpdir, freemem, totalmem } from 'node:os';
import { join, resolve, relative, basename, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { COVERED, REPO } from './derived-artifacts.mjs';
import { primaryScriptPath } from './check-derived-declare-parity.mjs';
import { gitEnv } from './_git-env-lib.mjs';

// GIT-ENV HYGIENE (measured, not theoretical): the pre-push hook invokes
// preflight.mjs from INSIDE a `git push`, and git sets GIT_DIR/GIT_INDEX_FILE
// (pointing at THIS worktree's git-dir) for that whole process tree. Node's
// execSync inherits process.env by default, so every nested `git` call this
// file spawns against a DIFFERENT directory (the scratch worktree, or —in the
// paired test file— a synthetic fixture repo) was silently redirected at the
// wrong repository and failed with "fatal: this operation must be run in a
// work tree" (reproduced locally by exporting GIT_DIR before running the
// fixture self-test). `cwd`/`-C` alone is not enough to override these — the
// env vars win. Strip them from every git invocation's env so `cwd` is the
// only thing that decides which repository a call operates on.
//
// GIT-ENV-LEAK-SWEEP-1 (2026-08-23): this file's private cleanGitEnv() deleted eight NAMED keys.
// It is now an alias for the estate-wide gitEnv() in scripts/_git-env-lib.mjs, which drops every
// key matching /^GIT_/i. That is a strict SUPERSET of the old eight — nothing this file used to
// scrub is inherited now, the widening only removes MORE ambient git state, and the next variable
// git invents is excluded without anyone remembering to extend a list here. The alias name stays
// because check-regen-repairable.mjs and check-derived-regen-live.test.mjs both import it.
const cleanGitEnv = gitEnv;
const GIT_EXEC_OPTS = { stdio: ['ignore', 'pipe', 'pipe'], env: gitEnv() };

// ── path helpers ─────────────────────────────────────────────────────────────

/** Is `path` (git-status, forward-slash, repo-relative) covered by an entry's declared artifacts? */
function isWithinDeclared(path, artifacts) {
  return artifacts.some((a) => path === a || path.startsWith(a.replace(/\/$/, '') + '/'));
}

/** Find one regular file inside a directory (recursive, first found, deterministic order). */
function firstFileIn(absDir) {
  const stack = [absDir];
  while (stack.length) {
    const dir = stack.shift();
    let entries;
    try { entries = readdirSync(dir, { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name)); }
    catch { continue; }
    for (const e of entries) {
      const abs = join(dir, e.name);
      if (e.isDirectory()) stack.push(abs);
      else if (e.isFile()) return abs;
    }
  }
  return null;
}

// ── per-entry probe anchors ──────────────────────────────────────────────────
// Some declared writers own only a REGION of a structured target they
// re-serialize wholesale. An EOF probe byte on such a target measures the
// wrong thing twice over: it sits outside every region the writer reads, and
// — for a JSON target — makes the file UNPARSEABLE, which no honest writer
// can repair by design. The probe then reads as a false CLASS A against a
// writer that is actually fine (measured 2026-09-19: manifest-examples). For
// entries listed here the probe byte is inserted inside the anchor's quoted
// string VALUE (first occurrence) instead — corruption inside the region the
// writer owns, re-derives and rewrites on every pass, exactly the drift this
// gate exists to see repaired. A real no-write defect still fails: the writer
// never moves mtime, its own --check still reports the corrupted tree STALE,
// CLASS A fires as before. Anchor absent from the target file -> fall back to
// the EOF append, i.e. fail toward the STRICTER probe, never a softer one.
const PROBE_ANCHORS = new Map([
  // gen-manifest-examples.mjs derives author/license for EVERY manifest
  // (planManifest: `set = { author: AUTHOR, license: LICENSE }`, constants)
  // and re-serializes the whole file, so a byte inside the author value is
  // owned-region corruption satisfies() sees and any real writer repairs
  // (MANIFEST-EXAMPLES-ANNOTATIONS-1). The fixture-backed example keys exist
  // only on fixture-carrying manifests and would not match batch-1 files.
  ['manifest-examples', '"author": "'],
]);

/** Probe bytes for one target: anchored inside the entry's owned region when possible, else EOF append. Returns {buf, anchored}. */
function probeBytesFor(entry, original) {
  const anchor = PROBE_ANCHORS.get(entry.id);
  if (anchor) {
    const anchorBuf = Buffer.from(anchor);
    const at = original.indexOf(anchorBuf);
    if (at !== -1) {
      const atEnd = at + anchorBuf.length;
      return {
        buf: Buffer.concat([original.subarray(0, atEnd), Buffer.from('~'), original.subarray(atEnd)]),
        anchored: true,
      };
    }
  }
  return { buf: Buffer.concat([original, Buffer.from('~')]), anchored: false };
}

// ── git status parsing (porcelain v1 -z: NUL-separated, no quoting ambiguity) ─

function gitStatusPaths(cwd) {
  const out = execSync('git status --porcelain=v1 -z', { cwd, ...GIT_EXEC_OPTS }).toString('utf8');
  const tokens = out.split('\0').filter((t) => t.length > 0);
  const paths = new Set();
  let i = 0;
  while (i < tokens.length) {
    const rec = tokens[i];
    const status = rec.slice(0, 2);
    const path = rec.slice(3);
    paths.add(path.replace(/\\/g, '/'));
    i++;
    if (status[0] === 'R' || status[0] === 'C') i++; // consume the ORIG_PATH token git emits for renames/copies
  }
  return paths;
}

// ── class C: static duplicate check (no execution) ────────────────────────────

/** Path listed more than once WITHIN one entry's own artifacts[] — always a bug. */
function withinEntryDuplicates(covered) {
  const findings = [];
  for (const entry of covered) {
    const seen = new Map();
    for (const p of entry.artifacts) seen.set(p, (seen.get(p) || 0) + 1);
    for (const [p, n] of seen) if (n > 1) findings.push({ id: entry.id, path: p, count: n });
  }
  return findings;
}

/** Path shared across two+ entries — legitimate by design (marker-region cooperators), informational only. */
function crossEntryShares(covered) {
  const owners = new Map();
  for (const entry of covered) {
    for (const p of new Set(entry.artifacts)) {
      if (!owners.has(p)) owners.set(p, []);
      owners.get(p).push(entry.id);
    }
  }
  return [...owners.entries()].filter(([, ids]) => ids.length > 1).map(([path, ids]) => ({ path, ids }));
}

// ── --changed <base-ref>: entry-level scoping (DERIVED-SET-SELFTEST-HOOK-SCOPE-1) ─
// See the file header's ENTRY-SCOPED MODE section for the WHY. The per-entry
// key set (DERIVED-SELFTEST-SCOPE-CLOSURE-1): every script the entry's regen
// and gate commands name — chained (`&&`/`||`/`;`) sub-commands included,
// which primaryScriptPath alone never saw — the TRANSITIVE STATIC IMPORT
// CLOSURE of those scripts, and the declared artifacts[]. A diff naming none
// of those cannot change the entry's verdict, and the skipped line names the
// reason so a wrong selection is visible in the log, never silent. (The
// earlier comment called this selection a SUPERSET of what a diff can affect;
// that was false for imports — the measured counts.mjs rename named in the
// header — and false for chained commands' second scripts. It is a superset
// only modulo runtime-resolved input paths, which is exactly what the
// fail-open rules cover.) Everything undeterminable fails OPEN (the entry is
// selected): the scoping narrows what the hook pays for, it must never narrow
// what is proven.
const CHANGED_SCOPE_MANIFEST = 'scripts/derived-artifacts.mjs';
const CHANGED_SCOPE_GATE_OWN = ['scripts/check-derived-regen-live.mjs', 'scripts/check-derived-regen-live.test.mjs'];
const CHANGED_SCOPE_SKIP_REASON = 'no regen/gate script, imported script, or declared artifact of these entries appears in the diff';

// ── per-entry diff keys: chained scripts + transitive static import closure ──
// (DERIVED-SELFTEST-SCOPE-CLOSURE-1 — the helpers selectCoveredByDiff and
// preflight.mjs's derivedRegenLiveScopeTouched() both consume, one
// implementation, never a second parser.)

/**
 * Quoted specifiers of the STATIC `import`/`export … from` statements in JS
 * source. `from '<spec>'` covers import-from and export-from forms including
 * a multi-line named list (the `from` and the quote may sit on different
 * lines — `\s` crosses newlines); bare side-effect `import '<spec>';` is
 * matched separately. Dynamic `import('…')` does NOT match — the `(` breaks
 * the quote adjacency, and dynamic imports are out of scope for a STATIC
 * closure by design. Line comments are stripped first (same discipline as
 * check-derived-declare-parity.mjs's stripComments); a `from '…'` surviving
 * in block-comment prose or inside a string literal can only ADD a key —
 * over-selection is the safe direction and is accepted deliberately; it can
 * never drop one.
 */
function staticImportSpecifiers(src) {
  const stripped = src.replace(/\/\/[^\n]*/g, '');
  const specs = [];
  for (const m of stripped.matchAll(/\bfrom\s*(['"])([^'"\n]+)\1/g)) specs.push(m[2]);
  for (const m of stripped.matchAll(/\bimport\s*(['"])([^'"\n]+)\1/g)) specs.push(m[2]);
  return specs;
}

/**
 * Resolve a static import specifier to a repo-relative forward-slash path,
 * or null when it is not a repo-relative file (bare packages, `node:` and
 * `#`-prefixed subpath imports — nothing the repo's diffs name as source).
 * Purely lexical and does NOT stat the target: a diff that DELETES an
 * imported file must still yield it as a key (the importer's own source
 * still names it), and `..`-popping above the repo root has no repo-relative
 * key at all.
 */
function resolveImportSpecifierRel(spec, fromScriptRel) {
  if (!spec.startsWith('./') && !spec.startsWith('../')) return null;
  // A template-placeholder specifier is RUNTIME-resolved, not a statically
  // knowable repo file — measured shape: gen-index.mjs:76 is a codegen
  // template literal that EMITS `import * as … from './${id}.kernel.mjs';`
  // as its output text, which a lexical scan cannot tell apart from a real
  // import statement (declare-parity's discipline: unresolved, never
  // guessed). Skip it — not a key, not followed, and never a closure-build
  // failure for the entry.
  if (spec.includes('${')) return null;
  const baseDir = fromScriptRel.includes('/') ? fromScriptRel.slice(0, fromScriptRel.lastIndexOf('/')) : '';
  const out = [];
  for (const seg of `${baseDir}/${spec}`.split('/')) {
    if (seg === '' || seg === '.') continue;
    if (seg === '..') {
      if (!out.length) return null; // escapes above the repo root
      out.pop();
      continue;
    }
    out.push(seg);
  }
  return out.join('/');
}

/**
 * Every script path a regen/gate command names: the command is split into its
 * chained (`&&`/`||`/`;`) sub-commands and each contributes its primary
 * script token (primaryScriptPath — the SAME lexical extractor
 * check-derived-declare-parity.mjs uses, reused not reimplemented). The
 * pre-fix key set was the FIRST sub-command's token only, so a diff touching
 * the second script of `node a.mjs --write && node b.mjs` (the
 * registry-absence-tree entry's real shape) was never a key.
 */
function regenCommandScripts(cmd) {
  const out = [];
  for (const segment of String(cmd).split(/&&|\|\||;/)) {
    const s = primaryScriptPath(segment);
    if (s) out.push(s);
  }
  return [...new Set(out)];
}

function readScriptUtf8(p) { return readFileSync(p, 'utf8'); }

/**
 * The diff-key set one COVERED entry's regen+gate commands imply: every
 * script the commands name (chains included) plus the transitive static
 * import closure of those scripts. Returns { ok, keys } — `ok: false` means
 * the closure could not be built (a reachable script's source is unreadable,
 * typically because the diff itself deleted it) and the caller must FAIL
 * OPEN for this entry (select it). `cache` memoizes per-file specifier scans
 * across entries (counts.mjs is parsed once for all its importers); the
 * walk's `seen` set guards import cycles.
 */
function importClosureKeys({ scripts, repoPath, readFile = readScriptUtf8, cache = new Map() }) {
  const keys = new Set(scripts);
  const seen = new Set();
  const stack = [...scripts];
  while (stack.length) {
    const rel = stack.pop();
    if (seen.has(rel)) continue;
    seen.add(rel);
    let specs = cache.get(rel);
    if (specs === undefined) {
      try { specs = staticImportSpecifiers(readFile(join(repoPath, rel))); }
      catch { return { ok: false, keys: null }; } // unreadable source — the ENTRY fails open, never silently narrows
      cache.set(rel, specs);
    }
    for (const spec of specs) {
      const resolved = resolveImportSpecifierRel(spec, rel);
      if (!resolved) continue;
      keys.add(resolved);
      if (/\.(mjs|js|cjs)$/i.test(resolved)) stack.push(resolved); // only JS carries further static imports to follow
    }
  }
  return { ok: true, keys };
}

/** importClosureKeys for one entry: its regen command's scripts plus its gate command's scripts. */
function entryDiffKeys({ entry, repoPath, readFile, cache }) {
  const scripts = regenCommandScripts(entry.regen || '');
  if (entry.gate) scripts.push(...regenCommandScripts(entry.gate));
  return importClosureKeys({ scripts, repoPath, readFile, cache });
}

/**
 * The union of every covered entry's diff keys — the widened trigger set
 * preflight.mjs's derivedRegenLiveScopeTouched() consumes (one
 * implementation with the gate, never a second parser). { ok: false } names
 * the first entry whose closure could not be built, so the caller can fail
 * open (run the gate).
 */
function coveredDiffKeyUnion({ covered, repoPath, readFile, cache = new Map() }) {
  const keys = new Set();
  for (const entry of covered) {
    const r = entryDiffKeys({ entry, repoPath, readFile, cache });
    if (!r.ok) return { ok: false, keys: null, failedEntry: entry.id };
    for (const k of r.keys) keys.add(k);
  }
  return { ok: true, keys, failedEntry: null };
}

/**
 * Which covered entries a `--changed <base-ref>` run must execute, from
 * `git diff --name-only <baseRef>...HEAD` inside `repoPath`. Returns
 * { mode: 'all'|'subset', reason, selected, skipped } — 'all' carries every
 * regen-bearing entry and the reason the scope widened; 'subset' carries the
 * selected entry objects (declared array order) and the skipped entry IDS.
 * Parameterized over covered/repoPath so the paired test drives it against a
 * synthetic fixture repo (same discipline as runLiveScan), never the real list.
 */
function selectCoveredByDiff({ repoPath = REPO, baseRef, covered = COVERED }) {
  const withRegen = covered.filter((c) => c.regen);
  let touched;
  try {
    touched = new Set(
      execSync(`git diff --name-only ${baseRef}...HEAD`, { cwd: repoPath, ...GIT_EXEC_OPTS })
        .toString('utf8').split('\n').map((l) => l.trim()).filter(Boolean),
    );
  } catch (e) {
    return {
      mode: 'all',
      reason: `git diff ${baseRef}...HEAD is undeterminable (${(execOutput(e).split('\n')[0] || 'git failed').slice(0, 200)}) — failing open, running every entry`,
      selected: withRegen,
      skipped: [],
    };
  }
  if (touched.has(CHANGED_SCOPE_MANIFEST)) {
    return { mode: 'all', reason: `${CHANGED_SCOPE_MANIFEST} changed — every entry's declaration may have moved`, selected: withRegen, skipped: [] };
  }
  const gateOwnHit = CHANGED_SCOPE_GATE_OWN.find((p) => touched.has(p));
  if (gateOwnHit) {
    return { mode: 'all', reason: `${gateOwnHit} changed — the gate's own script/test changed, so every entry re-proves itself`, selected: withRegen, skipped: [] };
  }
  const selected = [];
  const skipped = [];
  const importCache = new Map(); // DERIVED-SELFTEST-SCOPE-CLOSURE-1: per-file specifier scans shared across entries
  for (const entry of withRegen) {
    const regenScript = primaryScriptPath(entry.regen);
    const gateScript = entry.gate ? primaryScriptPath(entry.gate) : null;
    // DERIVED-SELFTEST-SCOPE-CLOSURE-1: the closure's keys already include the
    // regen/gate commands' scripts (chains included); the explicit
    // primaryScriptPath hits below are kept as the pre-closure fast path and
    // as belt-and-braces against key-normalization drift.
    const closure = entryDiffKeys({ entry, repoPath, cache: importCache });
    const hit = !closure.ok // the closure could not be built — FAIL OPEN for this entry
      || (regenScript && touched.has(regenScript))
      || (gateScript && touched.has(gateScript))
      || [...closure.keys].some((k) => touched.has(k))
      || [...touched].some((p) => isWithinDeclared(p, entry.artifacts));
    if (hit) selected.push(entry);
    else skipped.push(entry.id);
  }
  return { mode: 'subset', reason: CHANGED_SCOPE_SKIP_REASON, selected, skipped };
}

/**
 * The --changed decision lines — ONE naming the selected set, ONE naming the
 * skipped set with the reason. The CLI writes them to stderr (a run killed
 * from outside keeps them, same rationale as the progress lines); exported so
 * the paired test asserts the skipped reason is actually PRINTED, not just
 * computed.
 */
function changedSelectionLines({ baseRef, selection }) {
  const n = selection.selected.length;
  if (selection.mode === 'all') {
    return [`derived-regen-live: --changed ${baseRef} — running ALL ${n} covered entries (${selection.reason})`];
  }
  const plural = (k) => (k === 1 ? 'y' : 'ies');
  return [
    `derived-regen-live: --changed ${baseRef} — selected ${n} entr${plural(n)}${n ? `: ${selection.selected.map((e) => e.id).join(', ')}` : ''} (a regen/gate script, an imported script, or a declared artifact appears in git diff ${baseRef}...HEAD)`,
    `derived-regen-live: --changed ${baseRef} — skipped ${selection.skipped.length} entr${plural(selection.skipped.length)}${selection.skipped.length ? `: ${selection.skipped.join(', ')}` : ''} (${selection.reason}; CI still runs the full live scan)`,
  ];
}

// ── classes A + B: the live run ────────────────────────────────────────────────

/** Enumerate this entry's probe targets: one per declared FILE, one representative file per declared DIRECTORY. */
function collectProbeTargets(dir, entry, skippedEmptyDirs) {
  const targets = [];
  for (const rel of entry.artifacts) {
    const abs = resolve(dir, rel);
    if (!existsSync(abs)) continue; // absence is check-paths's job, not this gate's
    const st = statSync(abs);
    if (st.isFile()) {
      targets.push({ declaredPath: rel, targetAbs: abs, targetRel: rel });
    } else if (st.isDirectory()) {
      const proxyAbs = firstFileIn(abs);
      if (!proxyAbs) { skippedEmptyDirs.push({ id: entry.id, dir: rel }); continue; }
      targets.push({ declaredPath: rel, targetAbs: proxyAbs, targetRel: relative(dir, proxyAbs).replace(/\\/g, '/') });
    }
  }
  return targets;
}

// Two real generators (gen-debt-ledger.mjs, gen-rule-registry.mjs) shell out to
// `git` themselves against their OWN computed REPO const — same GIT_DIR-
// inheritance hazard as this file's own git calls (see the header comment
// above `cleanGitEnv`), so the entry.regen/entry.gate execution environment
// gets the same treatment, not just this file's direct git calls.
//
// TIMEOUT (DERIVED-REGEN-LIVE-SELFTEST-TIMEOUT-1, see the file header): bounded
// per command, SIGKILL on expiry, stdin already closed (`'ignore'`) so nothing
// can wait on a terminal that isn't there. 180 s is generous against the
// slowest real entry measured (chaingraph-assemble, tens of seconds) and still
// ~3× faster to fail than the two 20-minute stalls that motivated the bound.
const DEFAULT_ENTRY_TIMEOUT_MS = 180_000;
function envTimeoutMs() {
  const raw = process.env.DERIVED_REGEN_LIVE_TIMEOUT_MS;
  if (raw === undefined || raw === '') return DEFAULT_ENTRY_TIMEOUT_MS;
  const n = Number(raw);
  if (!Number.isFinite(n) || n <= 0) {
    console.error(`derived-regen-live: ignoring DERIVED_REGEN_LIVE_TIMEOUT_MS="${raw}" (not a positive number), using ${DEFAULT_ENTRY_TIMEOUT_MS} ms`);
    return DEFAULT_ENTRY_TIMEOUT_MS;
  }
  return n;
}
const EXEC_OPTS = (dir, timeoutMs = DEFAULT_ENTRY_TIMEOUT_MS) => ({
  cwd: dir,
  env: { ...cleanGitEnv(), PYTHONIOENCODING: 'utf-8' },
  stdio: ['ignore', 'pipe', 'pipe'],
  timeout: timeoutMs,
  killSignal: 'SIGKILL',
});
function execOutput(e) { return ((e.stdout?.toString() || '') + (e.stderr?.toString() || '')).trim(); }
/** Last `n` lines of a command's combined output — a timeout report needs the tail, never the whole log. */
function tailLines(text, n = 20) {
  const lines = (text || '').split('\n');
  return lines.slice(-n).join('\n');
}
/**
 * Did this execSync rejection come from the timeout rather than a non-zero exit?
 * Node reports it three different ways depending on platform and how the child
 * died, so all three are accepted: `killed` + the kill signal, or the
 * ETIMEDOUT code. `elapsedMs` is the caller's own measurement, used as the
 * corroborating signal rather than the sole one (a genuinely slow command that
 * exits 1 at 181 s must still read as a failure, not a timeout).
 */
function isTimeoutError(e, timeoutMs, elapsedMs) {
  if (e?.code === 'ETIMEDOUT') return true;
  if (e?.killed === true && elapsedMs >= timeoutMs * 0.9) return true;
  if ((e?.signal === 'SIGKILL' || e?.signal === 'SIGTERM') && elapsedMs >= timeoutMs * 0.9) return true;
  return false;
}

/**
 * Run every COVERED-shaped entry's regen command for real, inside `dir` (must
 * be a git working tree). Returns { classA, classB, executionFailures,
 * probeUnsafe, probeBlind, unverifiable, skippedEmptyDirs, initialDirty }.
 * Pure with respect to REPO —
 * it never creates a worktree itself, which is what makes it directly
 * unit-testable against a synthetic fixture repo (see
 * check-derived-regen-live.test.mjs) without any git-worktree machinery in
 * the test.
 *
 * PROBES ONE DECLARED TARGET AT A TIME, running `entry.regen` once per probe
 * (not once per entry). Measured necessity, not caution for its own sake: the
 * first version corrupted every declared artifact of an entry in one pass —
 * for `counts` (19 declared paths) that made ONE unrelated JSON parse failure
 * inside the run silently swallow the whole invocation, reading as 19 unrelated
 * no-write findings instead of the one real cause. Isolating each probe keeps
 * every finding attributable to the single byte that produced it.
 *
 * DERIVED-REGEN-PROBE-DEDUP-1: targets resolving to the SAME bytes across
 * DIFFERENT entries are probed once — the first entry in array order owns the
 * cycle, later entries inherit its verdict (see the header section). The
 * returned object additionally carries `probeTargetVisits` and
 * `uniqueProbeTargets` so tests can count probes, not just findings.
 */
function runLiveScan({ dir, covered, timeoutMs = DEFAULT_ENTRY_TIMEOUT_MS, progress = () => {} }) {
  const classA = [];
  const classB = [];
  const timeouts = [];
  const executionFailures = [];
  const probeUnsafe = [];
  const probeBlind = [];
  const unverifiable = [];
  const skippedEmptyDirs = [];
  const anchoredProbes = [];

  // DERIVED-REGEN-PROBE-DEDUP-1: the scan's unique-target set, built
  // incrementally in declared dependency order. The FIRST entry to reach a
  // target owns its probe cycle; a LATER entry whose declared target resolves
  // to the same bytes inherits the owner's verdict instead of repeating the
  // cycle. Keyed by resolved absolute path, which is what "same bytes" means
  // here — it covers both identical declared paths and a directory artifact's
  // representative file colliding with another entry's file declaration.
  const sharedProbeResults = new Map(); // targetAbs -> { ownerId, verdict, rec }
  let probeTargetVisits = 0;

  // Attribute an inherited probe verdict to the entry that declares the shared
  // bytes, so per-entry verdicts keep their pre-dedup shape (same record
  // fields, the inheriting entry's id/declaredPath). regen/elapsed/output in an
  // inherited record stay the OWNING run's — they describe the command that
  // actually produced the verdict. An 'ok' cycle pushes nothing, so neither
  // does its inheritor.
  const inheritSharedVerdict = (entry, target, shared) => {
    const rec = shared.rec;
    if (!rec) return;
    if (shared.verdict === 'TIMEOUT') {
      timeouts.push({ id: entry.id, path: target.declaredPath, regen: rec.regen, timeoutMs: rec.timeoutMs, elapsedMs: rec.elapsedMs, output: rec.output });
    } else if (shared.verdict === 'execution-failure') {
      executionFailures.push({ id: entry.id, regen: rec.regen, output: rec.output });
    } else if (shared.verdict === 'probe-unsafe') {
      probeUnsafe.push({ id: entry.id, path: target.declaredPath, reason: rec.reason });
    } else if (shared.verdict === 'probe-blind') {
      probeBlind.push({ id: entry.id, path: target.declaredPath, reason: rec.reason });
    } else if (shared.verdict === 'unverifiable') {
      unverifiable.push({ id: entry.id, path: target.declaredPath, reason: rec.reason });
    } else if (shared.verdict === 'CLASS-A') {
      classA.push({ id: entry.id, path: target.declaredPath, issue: rec.issue });
    }
  };

  let prevStatus = gitStatusPaths(dir);
  const initialDirty = [...prevStatus];

  for (const entry of covered) {
    if (!entry.regen) continue;

    const targets = collectProbeTargets(dir, entry, skippedEmptyDirs);
    if (!targets.length) continue;

    // DERIVED-REGEN-PROBE-DEDUP-1: the entry's declared target count (the old
    // per-entry number) next to how many are unique to probe this scan.
    const freshCount = targets.filter((t) => !sharedProbeResults.has(t.targetAbs)).length;
    progress(`entry ${entry.id}: ${targets.length} declared probe target(s) — ${freshCount} unique to probe, ${targets.length - freshCount} shared (result reused)`);

    for (const target of targets) {
      probeTargetVisits++;

      if (sharedProbeResults.has(target.targetAbs)) {
        const shared = sharedProbeResults.get(target.targetAbs);
        progress(`entry ${entry.id} (${target.declaredPath}) … shared — bytes already probed by entry ${shared.ownerId} (${shared.verdict})`);
        inheritSharedVerdict(entry, target, shared);
        continue;
      }

      let verdict = 'ok';
      let sharedRec = null;
      // PROBE BYTE, chosen deliberately: a single NON-whitespace character
      // (`~`), never a space. Two failure modes were measured and ruled out
      // before landing on this:
      //   - A trailing SPACE is what the first version of this gate used, and
      //     it produced 40 false positives. Most generators here read their
      //     own TARGET and splice fresh content into named marker regions
      //     (gen-sitemap-html.mjs:313 `let src = readFileSync(TARGET,'utf8')`),
      //     passing everything OUTSIDE a marker through byte-for-byte — a
      //     trailing space sits outside every marker and survives untouched.
      //   - `~` still isn't inside any marker, so byte-content comparison
      //     remains unusable for that class — CLASS A below reads mtime
      //     instead, which these generators DO always advance: their final
      //     `writeFileSync(TARGET, src, 'utf8')` (e.g. gen-sitemap-html.mjs:364)
      //     is unconditional, not gated behind whether a marker's content
      //     actually changed (measured: mtime moved even when bytes matched).
      //   - The SEPARATE reason `~` matters at all: a handful of entries
      //     (euc-register, fv-status, …) use a `writeIfChanged()` guard that
      //     `JSON.parse`s the on-disk file and skips the write if the parsed
      //     value already matches (gen-euc-register.mjs:136-141). JSON.parse
      //     tolerates trailing WHITESPACE, so a trailing space round-trips to
      //     an unchanged value and the guard correctly (and mistakenly, for
      //     this probe) skips writing — no mtime move, a false CLASS A. `~`
      //     is not whitespace, so JSON.parse throws, `onDisk` is treated as
      //     unparseable, and the guard takes its "write fresh" branch —
      //     measured: gen-euc-register then reports "wrote 1 changed entry
      //     file(s)" for exactly the probed file.
      const bytesBefore = readFileSync(target.targetAbs);
      const probe = probeBytesFor(entry, bytesBefore);
      if (probe.anchored) anchoredProbes.push({ id: entry.id, path: target.declaredPath });
      writeFileSync(target.targetAbs, probe.buf);
      // Baseline MUST be read AFTER the probe write, not before it — the probe
      // write itself advances mtime, so a "before the probe" baseline would
      // make every entry look written even when regen touched nothing at all.
      const mtimeBefore = statSync(target.targetAbs).mtimeMs;
      // DERIVED-SET-SELFTEST-COST-1: the pre-regen status is DERIVED, not re-walked.
      // `prevStatus` is the tree's exact status after the previous cycle's restore;
      // the probe write above changed exactly one path (`targetRel`), so the
      // status now is `prevStatus ∪ {targetRel}`. That removes one full-tree
      // `git status` walk per probe cycle (measured ~0.6-1 s each against ~0.9 s
      // of actual regen) without changing which paths Class B compares.
      const preStatus = new Set(prevStatus);
      preStatus.add(target.targetRel);

      progress(`entry ${entry.id} (${target.declaredPath}) … start`);
      let execError = null;
      let timedOut = false;
      let elapsedMs = 0;
      {
        const startedAt = Date.now();
        try {
          execSync(entry.regen, EXEC_OPTS(dir, timeoutMs));
          elapsedMs = Date.now() - startedAt;
        } catch (e) {
          elapsedMs = Date.now() - startedAt;
          execError = execOutput(e);
          timedOut = isTimeoutError(e, timeoutMs, elapsedMs);
        }
      }

      if (timedOut) {
        // A timed-out command is NOT re-run (the probe-unsafe disambiguation
        // below would simply hang for another full timeout), and the scan does
        // not stop: one hung generator must not hide every other entry's
        // verdict. Restore the probe, record the entry BY NAME, move on. Still
        // a hard failure overall — see printReport.
        progress(`entry ${entry.id} (${target.declaredPath}) … TIMEOUT ${(elapsedMs / 1000).toFixed(1)} s`);
        try { execSync(`git checkout -- "${target.targetRel}"`, { cwd: dir, ...GIT_EXEC_OPTS }); } catch { /* best effort */ }
        sharedRec = {
          id: entry.id,
          path: target.declaredPath,
          regen: entry.regen,
          timeoutMs,
          elapsedMs,
          output: tailLines(execError),
        };
        timeouts.push(sharedRec);
        verdict = 'TIMEOUT';
        sharedProbeResults.set(target.targetAbs, { ownerId: entry.id, verdict, rec: sharedRec });
        prevStatus = gitStatusPaths(dir);
        continue;
      }

      if (execError !== null) {
        // Was the crash CAUSED by corrupting this specific declared artifact,
        // or is the regen command just broken regardless? Restore this one
        // probe and re-run clean to tell the two apart — a handful of entries
        // (nav-island, catalog, chaingraph-assemble) READ their own declared
        // artifact as REQUIRED STRUCTURED INPUT (not merely a skip-if-
        // unchanged comparison), so corrupting it crashes the parse before the
        // command ever reaches a write. That is a limit of this probe method,
        // not a no-write defect — SO #34c: report it as its own state, never
        // silently folded into either PASS or a hard FAIL.
        try { execSync(`git checkout -- "${target.targetRel}"`, { cwd: dir, ...GIT_EXEC_OPTS }); } catch { /* best effort */ }
        let cleanError = null;
        let cleanTimedOut = false;
        let cleanElapsedMs = 0;
        {
          const startedAt = Date.now();
          try {
            execSync(entry.regen, EXEC_OPTS(dir, timeoutMs));
            cleanElapsedMs = Date.now() - startedAt;
          } catch (e2) {
            cleanElapsedMs = Date.now() - startedAt;
            cleanError = execOutput(e2);
            cleanTimedOut = isTimeoutError(e2, timeoutMs, cleanElapsedMs);
          }
        }
        if (cleanTimedOut) {
          // The probe crashed it and the CLEAN re-run hung — the hang is the
          // finding worth reporting, named by entry, not an execution failure.
          progress(`entry ${entry.id} (${target.declaredPath}) … TIMEOUT ${(cleanElapsedMs / 1000).toFixed(1)} s (clean re-run)`);
          sharedRec = {
            id: entry.id,
            path: target.declaredPath,
            regen: entry.regen,
            timeoutMs,
            elapsedMs: cleanElapsedMs,
            output: tailLines(cleanError),
          };
          timeouts.push(sharedRec);
          verdict = 'TIMEOUT';
        } else if (cleanError !== null) {
          progress(`entry ${entry.id} (${target.declaredPath}) … FAIL ${(cleanElapsedMs / 1000).toFixed(1)} s`);
          sharedRec = { id: entry.id, regen: entry.regen, output: cleanError };
          executionFailures.push(sharedRec);
          verdict = 'execution-failure';
        } else {
          // Every `… start` line gets a terminal line, including the branches
          // that `continue` — a start with no end is exactly the ambiguity the
          // progress output exists to remove.
          progress(`entry ${entry.id} (${target.declaredPath}) … probe-unsafe ${(cleanElapsedMs / 1000).toFixed(1)} s (clean re-run OK)`);
          sharedRec = {
            id: entry.id,
            path: target.declaredPath,
            reason: 'regen reads this declared artifact as required structured input — corrupting it crashes the command; a clean re-run of the same command succeeds, so this is a probe-method limit, not a no-write finding',
          };
          probeUnsafe.push(sharedRec);
          verdict = 'probe-unsafe';
        }
        sharedProbeResults.set(target.targetAbs, { ownerId: entry.id, verdict, rec: sharedRec });
        prevStatus = gitStatusPaths(dir);
        continue; // classA/classB are inconclusive for a probe that never ran to completion
      }

      let mtimeAfter;
      try { mtimeAfter = statSync(target.targetAbs).mtimeMs; } catch { mtimeAfter = mtimeBefore; } // vanished == not (re)written
      if (mtimeAfter <= mtimeBefore) {
        // DISAMBIGUATE before calling this a defect. A handful of entries
        // (start-index, stats, openapi, counts, …) gate their write behind an
        // explicit skip-if-unchanged comparison scoped to the SPECIFIC region
        // or field they own (gen-start-index.mjs's embedded item array,
        // sync-stats.mjs's sentinel count) — measured directly: gen-start-index
        // printed "already fresh" against a `~`-corrupted start.html, because
        // the probe byte sits outside the substring it actually compares. That
        // is not a no-write defect, it is this probe missing the managed
        // region — indistinguishable from a real defect by mtime alone, so ask
        // the entry's OWN freshness gate (the same comparison regen's write
        // path uses, per SO #35's design) whether it still sees the corrupted
        // tree as clean. Gate says clean -> probe-blind, not a defect. Gate
        // says stale (drift the SAME generator can detect) yet write mode just
        // ran and did not fix it -> the real kernel-index-shaped defect.
        if (entry.gate) {
          let gateReportsClean = false;
          // Bounded like regen is: a hung --check gate stalls the run exactly
          // as a hung generator does. A timeout here reads as "not clean",
          // which routes to CLASS A — the gate could not vouch for the tree.
          try { execSync(entry.gate, EXEC_OPTS(dir, timeoutMs)); gateReportsClean = true; } catch { gateReportsClean = false; }
          if (gateReportsClean) {
            sharedRec = {
              id: entry.id,
              path: target.declaredPath,
              reason: "the probe byte sits outside whatever region/field this entry's own --check gate reads, so no drift was visible to test here",
            };
            probeBlind.push(sharedRec);
            verdict = 'probe-blind';
          } else {
            sharedRec = {
              id: entry.id,
              path: target.declaredPath,
              issue: "this entry's own --check gate reports the corrupted artifact STALE, yet the regen command that just ran did not fix it — genuine no-write defect",
            };
            classA.push(sharedRec);
            verdict = 'CLASS-A';
          }
        } else {
          // No --check gate exists for this entry (e.g. `catalog`, a Python
          // generator with no freshness command — derived-artifacts.mjs says
          // so explicitly: "no --check mode"), so there is no independent
          // oracle to ask. SO #34c: a missing result is its own state, never
          // silently folded into a defect OR a pass — report UNVERIFIABLE and
          // move on; guessing either way would be worse than naming the gap.
          sharedRec = {
            id: entry.id,
            path: target.declaredPath,
            reason: 'declared artifact mtime did not advance after regen ran, and this entry has no --check gate to independently confirm whether that is a real no-write defect or a probe-blind spot',
          };
          unverifiable.push(sharedRec);
          verdict = 'unverifiable';
        }
      }

      const postStatus = gitStatusPaths(dir);
      const newlyChanged = [...postStatus].filter((p) => !preStatus.has(p));
      for (const p of newlyChanged) {
        if (!isWithinDeclared(p, entry.artifacts)) {
          classB.push({ id: entry.id, path: p, regen: entry.regen, issue: 'regen touched a path outside its declared artifacts[]' });
        }
      }

      // Restore this probe before the next one — the dependency-chain safety
      // net described in the file header, point 5 (also prevents this probe's
      // leftover byte from being misattributed to the next target or entry).
      let restored = true;
      try { execSync(`git checkout -- "${target.targetRel}"`, { cwd: dir, ...GIT_EXEC_OPTS }); } catch { restored = false; /* best effort */ }
      // DERIVED-SET-SELFTEST-COST-1: the status after the restore is `postStatus`
      // minus the one restored path (checkout touches only `targetRel`), so the
      // second per-cycle walk is derived too. A failed restore re-walks, as before.
      if (restored) { prevStatus = new Set(postStatus); prevStatus.delete(target.targetRel); }
      else prevStatus = gitStatusPaths(dir);
      sharedProbeResults.set(target.targetAbs, { ownerId: entry.id, verdict, rec: sharedRec });
      progress(`entry ${entry.id} (${target.declaredPath}) … ok ${(elapsedMs / 1000).toFixed(1)} s`);
    }
  }

  // DERIVED-REGEN-PROBE-DEDUP-1: the saving, in the log — total target visits
  // vs unique probe cycles actually run.
  progress(`probe-target dedup (DERIVED-REGEN-PROBE-DEDUP-1): ${probeTargetVisits} probe target(s) walked, ${sharedProbeResults.size} unique probe cycle(s) run, ${probeTargetVisits - sharedProbeResults.size} shared verdict(s) reused`);

  return { classA, classB, timeouts, executionFailures, probeUnsafe, probeBlind, unverifiable, skippedEmptyDirs, initialDirty, anchoredProbes, probeTargetVisits, uniqueProbeTargets: sharedProbeResults.size };
}

// ── cross-instance scan mutex (REGEN-CHECK-CONCURRENCY-HEAL-1) ────────────────
// See the header section for the why and the protocol. Zero-dependency on
// purpose (SO #10): mkdir-atomicity for acquisition, a pid+timestamp
// owner.json for staleness, Atomics.wait for the synchronous poll sleep
// (execSync makes this whole file synchronous; an async sleep cannot exist
// here), and `process.kill(pid, 0)` liveness.

const DEFAULT_LOCK_STEAL_MS = 60 * 60_000;   // named owner: dead pids are detected live, this only covers pid recycling
const DEFAULT_ORPHAN_STEAL_MS = 5 * 60_000;  // ownerless lock: legit only for the microseconds-wide mkdir→owner.json gap
function lockStealMs() {
  const raw = process.env.DERIVED_REGEN_LIVE_LOCK_STEAL_MS;
  if (raw === undefined || raw === '') return DEFAULT_LOCK_STEAL_MS;
  const n = Number(raw);
  if (!Number.isFinite(n) || n <= 0) {
    console.error(`derived-regen-live: ignoring DERIVED_REGEN_LIVE_LOCK_STEAL_MS="${raw}" (not a positive number), using ${DEFAULT_LOCK_STEAL_MS} ms`);
    return DEFAULT_LOCK_STEAL_MS;
  }
  return n;
}

/** Is `pid` a live process? EPERM means alive-but-not-ours (Windows, other user) — still alive. */
function isPidAlive(pid) {
  try { process.kill(pid, 0); return true; } catch (e) { return e?.code === 'EPERM'; }
}

/**
 * The COMMON git dir of `repo` — the one `.git` every worktree of the checkout
 * shares. `--path-format=absolute` (git >= 2.31) keeps the answer stable no
 * matter which worktree asks; a relative answer is resolved against `repo`.
 */
function commonGitDir(repo) {
  const out = execSync('git rev-parse --path-format=absolute --git-common-dir', { cwd: repo, ...GIT_EXEC_OPTS }).toString().trim();
  return resolve(repo, out);
}

/**
 * Lock path for the scan mutex, or null when the domain cannot be resolved
 * (fail-open: the scan then runs unlocked, the pre-fix behaviour, with a
 * warning — never blocked from running).
 */
function scanLockDirFor(repo) {
  try {
    return join(commonGitDir(repo), 'derived-regen-live-scan.lock');
  } catch (e) {
    process.stderr.write(`derived-regen-live: cannot resolve the common git dir (${String(e?.message || e).split('\n')[0]}) — running WITHOUT the cross-instance scan mutex\n`);
    return null;
  }
}

/** `{pid, startedAt}` from the lock's owner.json, or null when absent/corrupt. */
function readLockOwner(lockDir) {
  try { return JSON.parse(readFileSync(join(lockDir, 'owner.json'), 'utf8')); } catch { return null; }
}

function lockAgeMs(lockDir, now = Date.now()) {
  try { return now - statSync(lockDir).mtimeMs; } catch { return null; }
}

function sleepSync(ms) {
  Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);
}

/**
 * Run `fn()` holding the scan mutex at `lockDir` (a DIRECTORY — mkdir is the
 * atomic test-and-set). Options are injectable so the paired test file can
 * drive the protocol against throwaway tmpdir locks in milliseconds:
 * - `stealMs`     — age past which a lock is stolen even from a live owner
 * - `pollMs`      — wait-loop sleep between acquire attempts
 * - `heartbeatMs` — how often the waiting line repeats on `progress`
 * - `isAlive`     — pid-liveness probe (tests substitute a constant)
 */
function withScanLock(lockDir, fn, { progress = () => {}, stealMs = lockStealMs(), orphanStealMs = DEFAULT_ORPHAN_STEAL_MS, pollMs = 250, heartbeatMs = 30_000, isAlive = isPidAlive, _now = Date.now } = {}) {
  if (!lockDir) return fn();
  const waitStartedAt = _now();
  let lastHeartbeat = _now();
  let heldByName = 'the previous scan';
  for (;;) {
    try {
      mkdirSync(lockDir); // atomic create-or-EEXIST, both platforms
      break; // acquired
    } catch (e) {
      if (e?.code !== 'EEXIST') throw e; // real failure — never hide it
    }
    // Held. Decide: wait our turn, or steal a provably dead/stale lock.
    const owner = readLockOwner(lockDir);
    const age = lockAgeMs(lockDir, _now());
    heldByName = owner && Number.isFinite(owner.pid) ? `pid ${owner.pid}` : 'an owner that died before writing its record';
    // Age bound: NAMED owners get the generous bound (liveness is the primary
    // signal there; age only defeats pid recycling). OWNERLESS locks get the
    // short bound — the only legitimate ownerless state is the microseconds
    // between mkdir and the owner.json write, so an ownerless lock that is
    // minutes old is a dead process, and waiting out the full named bound on
    // it would wedge every waiter for an hour.
    const expired = age !== null && age > (owner ? stealMs : orphanStealMs);
    const ownerKnownDead = Boolean(owner) && Number.isFinite(owner.pid) && !isAlive(owner.pid);
    if (!expired && !ownerKnownDead) {
      // WAIT — this includes the no-owner-young case: a lock whose owner
      // record is not readable yet is an acquirer between mkdir and its
      // owner.json write, and must never be stolen on sight.
      if (_now() - lastHeartbeat >= heartbeatMs) {
        lastHeartbeat = _now();
        progress(`scan mutex held by ${heldByName} — this scan waits its turn (serialized, REGEN-CHECK-CONCURRENCY-HEAL-1; waited ${((_now() - waitStartedAt) / 1000).toFixed(0)} s so far)`);
      }
      sleepSync(pollMs);
      continue;
    }
    progress(`scan mutex steal: ${expired ? `lock age ${((age ?? 0) / 60000).toFixed(0)} min exceeds the ${((owner ? stealMs : orphanStealMs) / 60000).toFixed(0)} min bound${owner ? '' : ' (ownerless)'}` : `owner is gone (${heldByName})`} — stealing (REGEN-CHECK-CONCURRENCY-HEAL-1)`);
    try { rmSync(lockDir, { recursive: true, force: true }); } catch { /* a racer may have stolen first — the loop re-decides */ }
  }
  try { writeFileSync(join(lockDir, 'owner.json'), JSON.stringify({ pid: process.pid, startedAt: new Date().toISOString() })); } catch { /* best effort — the age bound covers a lost record */ }
  const waitedMs = _now() - waitStartedAt;
  if (waitedMs > 2_000) progress(`scan mutex acquired after ${(waitedMs / 1000).toFixed(1)} s queued behind ${heldByName}`);
  try {
    return fn();
  } finally {
    // Release ONLY a lock that is still ours (or ownerless because our own
    // owner.json write failed) — never a successor's after a steal-and-replace.
    const owner = readLockOwner(lockDir);
    if (!owner || owner.pid === process.pid) {
      try { rmSync(lockDir, { recursive: true, force: true }); } catch { /* best effort */ }
    }
  }
}

// ── scratch-worktree hardening (DERIVED-REGEN-LIVE-HARDEN-1, 2026-11-01) ──────
// Measured 2026-11-01: two builder runs froze at this gate's scratch setup
// (`git worktree add` registered the scratch dir and never wrote a file, 26+
// min) and were reported as "cannot complete on win32". A desk re-run of the
// SAME commit went green in 39 min with the add taking 11.8 s. The freeze was
// host state: free RAM under the 4 GB spawn gate, 27 then 42 leaked scratch
// worktrees from earlier killed runs, ~400 registered worktrees. Three guards:
//   1. The add carries a timeout. Exceeding it FAILS the gate (exit 1) with a
//      message naming host state, never a skip or a pass, so a stall ends in
//      minutes instead of eating a builder's lane cap.
//   2. Before the add, scratch worktrees left by earlier killed runs are
//      removed: registered, unlocked, directly under tmpdir(), named EXACTLY
//      `derived-regen-live-` + mkdtemp's 6-char suffix, and older than the
//      stale bound. A run still in flight is far younger than the bound
//      (the full scan is ~40 min). Removal is `git worktree remove --force` on
//      that one path only; no repo-wide prune, no rmSync of anything else.
//   3. One host-state line is printed first (free RAM, registered scratch
//      count, worktree count), so a later stall is attributable from the log.
const SCRATCH_PREFIX = 'derived-regen-live-';
// mkdtempSync appends exactly six [A-Za-z0-9] characters. The self-test
// fixtures use longer prefixes (derived-regen-live-selftest-…), so they can
// never match, and neither can anything a human named.
const SCRATCH_NAME = /^derived-regen-live-[A-Za-z0-9]{6}$/;
const DEFAULT_WORKTREE_ADD_TIMEOUT_MS = 300_000;
const DEFAULT_STALE_SCRATCH_MS = 6 * 3_600_000;
const LOW_RAM_BYTES = 4 * 1024 ** 3; // the estate's 4 GB spawn gate

function envMs(name, dflt) {
  const v = Number(process.env[name]);
  return Number.isFinite(v) && v > 0 ? v : dflt;
}

/** Normalise a path for comparison: forward slashes, no trailing slash, case-folded on Windows. */
function normPath(p) {
  const s = resolve(p).replace(/\\/g, '/').replace(/\/+$/, '');
  return process.platform === 'win32' ? s.toLowerCase() : s;
}

/** Parse `git worktree list --porcelain` into [{ path, locked }]. */
function parseWorktreePorcelain(text) {
  const out = [];
  let cur = null;
  for (const line of text.split(/\r?\n/)) {
    if (line.startsWith('worktree ')) { cur = { path: line.slice('worktree '.length), locked: false }; out.push(cur); }
    else if (cur && (line === 'locked' || line.startsWith('locked '))) cur.locked = true;
  }
  return out;
}

/**
 * Which registered worktrees are scratch left behind by an earlier killed run?
 * Pure: `ageOf(path)` returns the creation-time ms (or null when unknown, which
 * never qualifies; an unknown age is not evidence of staleness).
 */
function staleScratchWorktrees({ entries, tmp, now, maxAgeMs, ageOf }) {
  const tmpN = normPath(tmp);
  return entries.filter((e) => {
    if (e.locked) return false;
    if (normPath(dirname(e.path)) !== tmpN) return false;
    if (!SCRATCH_NAME.test(basename(e.path))) return false;
    const born = ageOf(e.path);
    return born !== null && now - born > maxAgeMs;
  });
}

/**
 * Creation time of a linked worktree: the mtime of its `.git` file, which git
 * writes once at `worktree add` and never touches again (the directory's own
 * mtime moves whenever the scan writes into it). null when unreadable.
 */
function scratchBornMs(path) {
  try { return statSync(join(path, '.git')).mtimeMs; } catch { return null; }
}

function listWorktrees(repo) {
  return parseWorktreePorcelain(execSync('git worktree list --porcelain', { cwd: repo, ...GIT_EXEC_OPTS, timeout: 60_000 }).toString('utf8'));
}

/** Remove stale scratch worktrees (guard 2). Returns { removed, failed, entries }. Never throws. */
function sweepStaleScratch({ repo = REPO, tmp = tmpdir(), now = Date.now(), maxAgeMs = envMs('DERIVED_REGEN_LIVE_STALE_SCRATCH_MS', DEFAULT_STALE_SCRATCH_MS), ageOf = scratchBornMs, log = () => {} } = {}) {
  let entries;
  try { entries = listWorktrees(repo); } catch (e) { log(`stale-scratch sweep skipped: could not list worktrees (${String(e.message).split('\n')[0]})`); return { removed: [], failed: [], entries: null }; }
  const stale = staleScratchWorktrees({ entries, tmp, now, maxAgeMs, ageOf });
  const removed = [];
  const failed = [];
  for (const e of stale) {
    try { execSync(`git worktree remove --force "${e.path}"`, { cwd: repo, ...GIT_EXEC_OPTS, timeout: 120_000 }); removed.push(e.path); }
    catch { failed.push(e.path); }
  }
  if (stale.length) log(`stale-scratch sweep: removed ${removed.length} of ${stale.length} scratch worktree(s) older than ${(maxAgeMs / 3_600_000).toFixed(1)} h${failed.length ? ` (could not remove: ${failed.join(', ')})` : ''}`);
  return { removed, failed, entries };
}

/** The one host-state line (guard 3). Pure formatter. */
function hostStateLine({ freeBytes, totalBytes, scratchCount, worktreeCount }) {
  const gb = (b) => (b / 1024 ** 3).toFixed(2);
  const low = freeBytes < LOW_RAM_BYTES;
  return `host state: free RAM ${gb(freeBytes)} of ${gb(totalBytes)} GB${low ? ' (BELOW the 4 GB gate: a stall in this run is host-state evidence first)' : ''}; ` +
    `registered worktrees ${worktreeCount ?? 'unknown'}, of which leftover scratch ${scratchCount ?? 'unknown'}`;
}

class ScratchSetupError extends Error {}

// ── CLI: scratch worktree wrapper ──────────────────────────────────────────────

// `opts` exists for the paired test file (a fixture repo, a short bound, a
// stand-in add command). Production callers pass nothing and get REPO, the
// env-configurable bound and the real `git worktree add`.
function withScratchWorktree(fn, opts = {}) {
  const repo = opts.repo || REPO;
  const log = opts.log || ((line) => process.stderr.write(`derived-regen-live: ${line}\n`));
  const addTimeoutMs = opts.addTimeoutMs || envMs('DERIVED_REGEN_LIVE_WORKTREE_TIMEOUT_MS', DEFAULT_WORKTREE_ADD_TIMEOUT_MS);
  const sweep = process.env.DERIVED_REGEN_LIVE_SWEEP === '0'
    ? { removed: [], failed: [], entries: null }
    : sweepStaleScratch({ repo, log });
  const entries = sweep.entries;
  const tmpN = normPath(tmpdir());
  log(hostStateLine({
    freeBytes: freemem(),
    totalBytes: totalmem(),
    worktreeCount: entries ? entries.length : null,
    scratchCount: entries ? entries.filter((e) => normPath(dirname(e.path)) === tmpN && SCRATCH_NAME.test(basename(e.path))).length - sweep.removed.length : null,
  }));
  // A TIMEOUT fails at once. A non-timeout failure gets ONE retry after a short
  // pause: measured 2026-11-01 inside the pre-push hook, the add failed in
  // 0.0 s with no output while 12 sweep removals in the same second also
  // failed, then succeeded standalone minutes later. An instant, silent failure
  // is the host refusing to start a process under load, not a git verdict.
  // The retry only re-attempts SETUP; no derived-set verdict is ever retried.
  const retryDelayMs = opts.retryDelayMs ?? 5_000;
  let scratch = null;
  let lastFailure = '';
  for (let attempt = 1; attempt <= 2 && !scratch; attempt++) {
    const dir = mkdtempSync(join(tmpdir(), SCRATCH_PREFIX));
    const addCommand = opts.addCommand || `git worktree add --detach "${dir}" HEAD`;
    const t0 = Date.now();
    try {
      execSync(addCommand, { cwd: repo, ...GIT_EXEC_OPTS, timeout: addTimeoutMs });
      scratch = dir;
    } catch (e) {
      const elapsedMs = Date.now() - t0;
      try { execSync(`git worktree remove --force "${dir}"`, { cwd: repo, ...GIT_EXEC_OPTS, timeout: 120_000 }); } catch { /* may never have registered */ }
      try { rmSync(dir, { recursive: true, force: true }); } catch { /* best effort */ }
      if (isTimeoutError(e, addTimeoutMs, elapsedMs)) {
        throw new ScratchSetupError(`scratch worktree setup exceeded ${(addTimeoutMs / 1000).toFixed(0)} s (\`git worktree add\`, no generator had run yet). This is a HOST-STATE failure, not a derived-set verdict: check free RAM against the 4 GB gate, leftover ${SCRATCH_PREFIX}* worktrees and disk, then re-run. Do not report it as "cannot complete".`);
      }
      const detail = `exit ${e?.status ?? 'none'}${e?.code ? `, ${e.code}` : ''}${e?.signal ? `, ${e.signal}` : ''}`;
      const said = tailLines(execOutput(e)) || String(e?.message || e).split('\n')[0];
      lastFailure = `scratch worktree setup failed after ${(elapsedMs / 1000).toFixed(1)} s on attempt ${attempt} of 2 (\`git worktree add\`, ${detail}, no generator had run yet): ${said}`;
      if (attempt < 2) {
        log(`${lastFailure}; retrying setup once in ${(retryDelayMs / 1000).toFixed(1)} s`);
        Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, retryDelayMs);
      }
    }
  }
  if (!scratch) {
    throw new ScratchSetupError(`${lastFailure}. An instant failure with no output is usually the host refusing to start a process under load (a HOST-STATE failure, not a derived-set verdict); re-run before reporting anything.`);
  }
  // TEMP-DIR-LEAK-CLEANUP-1: the finally below skips on process.exit()/SIGINT/SIGTERM, so the same
  // removal also runs from an exit listener and signal handlers; `removed` makes it run once.
  let removed = false;
  const removeScratch = () => {
    if (removed) return;
    removed = true;
    try {
      execSync(`git worktree remove --force "${scratch}"`, { cwd: repo, ...GIT_EXEC_OPTS });
    } catch {
      try { rmSync(scratch, { recursive: true, force: true }); execSync('git worktree prune', { cwd: repo, stdio: 'ignore', env: cleanGitEnv() }); }
      catch { /* best effort cleanup — a stray scratch worktree is annoying, never load-bearing */ }
    }
  };
  const onSigint = () => { removeScratch(); process.exit(130); };
  const onSigterm = () => { removeScratch(); process.exit(143); };
  process.on('exit', removeScratch);
  process.on('SIGINT', onSigint);
  process.on('SIGTERM', onSigterm);
  try {
    return fn(scratch);
  } finally {
    removeScratch();
    process.removeListener('exit', removeScratch);
    process.removeListener('SIGINT', onSigint);
    process.removeListener('SIGTERM', onSigterm);
  }
}

function printReport({ classA, classB, timeouts = [], executionFailures, probeUnsafe, probeBlind, unverifiable, skippedEmptyDirs, initialDirty, dupFindings, shareFindings, anchoredProbes, executedCount = COVERED.filter((c) => c.regen).length }) {
  console.log(`derived-regen-live: ${executedCount} regen commands executed in a scratch worktree\n`);

  if (timeouts.length) {
    console.log(`✗ TIMEOUT — ${timeouts.length} regen command(s) exceeded their per-entry bound and were SIGKILLed:`);
    for (const f of timeouts) {
      console.log(`  - "${f.id}" (${f.path}) ran ${(f.elapsedMs / 1000).toFixed(1)} s against a ${(f.timeoutMs / 1000).toFixed(0)} s bound (\`${f.regen}\`)`);
      if (f.output) console.log(`      last output lines:\n      ${f.output.split('\n').join('\n      ')}`);
    }
  } else {
    console.log('✓ no regen command exceeded its per-entry timeout');
  }

  if (initialDirty.length) {
    console.log(`⚠ scratch worktree was not clean immediately after creation (${initialDirty.length} path(s)) — findings below are relative to that baseline\n`);
  }

  if (executionFailures.length) {
    console.log(`✗ EXECUTION FAILURE — ${executionFailures.length} regen command(s) exited non-zero:`);
    for (const f of executionFailures) console.log(`  - "${f.id}" (\`${f.regen}\`):\n      ${f.output.split('\n').join('\n      ')}`);
  } else {
    console.log('✓ every regen command that returned exited 0');
  }

  if (classA.length) {
    console.log(`✗ CLASS A — NO-WRITE — ${classA.length} finding(s):`);
    for (const f of classA) console.log(`  - "${f.id}": ${f.issue} (${f.path})`);
  } else {
    console.log('✓ CLASS A — every entry with a regen command actually wrote its declared artifact(s)');
  }

  if (classB.length) {
    console.log(`✗ CLASS B — ESCAPE — ${classB.length} finding(s):`);
    for (const f of classB) console.log(`  - "${f.id}" (\`${f.regen}\`) touched "${f.path}", not in its declared artifacts[]`);
  } else {
    console.log('✓ CLASS B — every regen run touched only its own declared artifacts[]');
  }

  if (dupFindings.length) {
    console.log(`✗ CLASS C — WITHIN-ENTRY DUPLICATE — ${dupFindings.length} finding(s):`);
    for (const f of dupFindings) console.log(`  - "${f.id}" lists "${f.path}" ${f.count}x in its own artifacts[]`);
  } else {
    console.log('✓ CLASS C — no entry lists the same path twice in its own artifacts[]');
  }

  if (shareFindings.length) {
    console.log(`\nℹ ${shareFindings.length} path(s) legitimately shared across entries (marker-region cooperators, informational only):`);
    for (const f of shareFindings) console.log(`  - "${f.path}": ${f.ids.join(', ')}`);
  }

  if (skippedEmptyDirs.length) {
    console.log(`\nℹ ${skippedEmptyDirs.length} declared directory artifact(s) had no file to probe on this tree (CLASS A skipped for them):`);
    for (const f of skippedEmptyDirs) console.log(`  - "${f.id}": ${f.dir}`);
  }

  if (anchoredProbes.length) {
    console.log(`\nℹ ${anchoredProbes.length} target(s) probed with an ENTRY-ANCHORED byte (corruption inside the region the writer owns and re-serializes; an EOF append would sit outside every owned region and, for a JSON target, be unrepairable by design):`);
    for (const f of anchoredProbes) console.log(`  - "${f.id}" (${f.path})`);
  }

  if (probeUnsafe.length) {
    console.log(`\nℹ ${probeUnsafe.length} target(s) PROBE-UNSAFE — corrupting them crashes their own regen command, but a clean re-run succeeds (not a defect, a limit of this probe method — SO #34c, reported as its own state):`);
    for (const f of probeUnsafe) console.log(`  - "${f.id}" (${f.path}): ${f.reason}`);
  }

  if (probeBlind.length) {
    console.log(`\nℹ ${probeBlind.length} target(s) PROBE-BLIND — the entry's own --check gate reports the corrupted tree clean, so no drift was visible to test at this target (not a defect):`);
    for (const f of probeBlind) console.log(`  - "${f.id}" (${f.path}): ${f.reason}`);
  }

  if (unverifiable.length) {
    console.log(`\nℹ ${unverifiable.length} target(s) UNVERIFIABLE — no --check gate exists on this entry to independently confirm no-write vs probe-blind (SO #34c: a missing result is its own state, never silently a pass OR a fail):`);
    for (const f of unverifiable) console.log(`  - "${f.id}" (${f.path}): ${f.reason}`);
  }

  return executionFailures.length > 0 || classA.length > 0 || classB.length > 0 || dupFindings.length > 0 || timeouts.length > 0;
}

// ── self-test: fixture proof of the timeout path (no real generator) ───────────
// SO #40b shape, in-script so the bound is provable without the paired test
// file: one FAST entry that writes (must pass) plus one entry whose regen
// deliberately outlives the configured bound (must TIMEOUT, by name, within
// that bound). The hanging fixture reaps ITSELF after 30 s rather than sleeping
// forever: Node's execSync timeout kills the shell it spawned, and on Windows a
// grandchild `node -e` can outlive that kill, so an unbounded sleep here would
// leave an orphan process behind every run.
function runSelfTest() {
  const TIMEOUT_MS = 2_000;
  const dir = mkdtempSync(join(tmpdir(), 'derived-regen-live-selftest-'));
  // DERIVED-REGEN-PROBE-DEDUP-1: the counted generator logs each run HERE —
  // deliberately OUTSIDE the fixture repo, because an in-repo log would be an
  // undeclared write and read as CLASS B. gitEnv() passes ambient env through
  // to regen children (minus GIT_*), so process.env reaches the fixture.
  const runsLog = join(tmpdir(), `derived-regen-live-selftest-runs-${process.pid}.log`);
  process.env.DERIVED_REGEN_LIVE_SELFTEST_RUNS = runsLog;
  let failures = 0;
  const ok = (cond, msg) => { console.log(`  ${cond ? '✓' : '✗'} ${msg}`); if (!cond) failures++; };
  try {
    execSync('git init -q', { cwd: dir, ...GIT_EXEC_OPTS });
    execSync('git config user.email test@test.local', { cwd: dir, ...GIT_EXEC_OPTS });
    execSync('git config user.name selftest', { cwd: dir, ...GIT_EXEC_OPTS });
    writeFileSync(join(dir, 'gen-fast.mjs'), "import { writeFileSync } from 'node:fs';\nwriteFileSync('fast.json', '{\"regenerated\":true}\\n');\n");
    writeFileSync(join(dir, 'gen-hang.mjs'), 'setTimeout(() => process.exit(0), 30_000); // outlives the bound, then reaps itself\n');
    writeFileSync(join(dir, 'gen-counted.mjs'), "import { appendFileSync, writeFileSync } from 'node:fs';\nappendFileSync(process.env.DERIVED_REGEN_LIVE_SELFTEST_RUNS, process.argv[2] + '\\n');\nwriteFileSync(process.argv[2], '{\"regenerated\":true}\\n');\n");
    writeFileSync(join(dir, 'fast.json'), '{}\n');
    writeFileSync(join(dir, 'slow.json'), '{}\n');
    writeFileSync(join(dir, 'shared.json'), '{}\n');
    writeFileSync(join(dir, 'unique.json'), '{}\n');
    execSync('git add -A', { cwd: dir, ...GIT_EXEC_OPTS });
    execSync('git commit -q -m fixture', { cwd: dir, ...GIT_EXEC_OPTS });

    const covered = [
      { id: 'fixture-fast', regen: 'node gen-fast.mjs', artifacts: ['fast.json'] },
      // DERIVED-REGEN-PROBE-DEDUP-1 shared-target fixture: two entries, SAME
      // bytes. fixture-shared-a owns the probe cycle; fixture-shared-b must
      // inherit the verdict so the generator runs EXACTLY ONCE for both —
      // while both entries still get verdicts (the b line via the shared
      // result). fixture-unique proves a unique-target entry is unaffected.
      { id: 'fixture-shared-a', regen: 'node gen-counted.mjs shared.json', artifacts: ['shared.json'] },
      { id: 'fixture-shared-b', regen: 'node gen-counted.mjs shared.json --second-entry', artifacts: ['shared.json'] },
      { id: 'fixture-unique', regen: 'node gen-counted.mjs unique.json', artifacts: ['unique.json'] },
      { id: 'fixture-hang', regen: 'node gen-hang.mjs', artifacts: ['slow.json'] },
    ];
    const progressLines = [];
    console.log(`check-derived-regen-live --self-test (bound ${TIMEOUT_MS} ms)`);
    const startedAt = Date.now();
    const res = runLiveScan({ dir, covered, timeoutMs: TIMEOUT_MS, progress: (line) => { progressLines.push(line); console.log(`  · ${line}`); } });
    const wallMs = Date.now() - startedAt;

    ok(res.timeouts.length === 1, `exactly one TIMEOUT finding, got ${res.timeouts.length}`);
    ok(res.timeouts[0]?.id === 'fixture-hang', `the TIMEOUT names the hanging entry, got "${res.timeouts[0]?.id}"`);
    ok(res.timeouts[0]?.elapsedMs >= TIMEOUT_MS * 0.9, `the TIMEOUT reports its elapsed time (${res.timeouts[0]?.elapsedMs} ms)`);
    ok(wallMs < TIMEOUT_MS * 6, `the whole scan finished in ${wallMs} ms, i.e. the bound actually cut the hang short`);
    ok(res.executionFailures.length === 0, `a timeout is NOT reported as an execution failure, got ${JSON.stringify(res.executionFailures)}`);
    ok(!res.timeouts.some((t) => t.id === 'fixture-fast'), 'the fast entry is not flagged as a timeout');
    ok(res.classA.length === 0 && res.classB.length === 0, `the fast entry produced no CLASS A/B finding, got ${JSON.stringify([res.classA, res.classB])}`);

    // DERIVED-REGEN-PROBE-DEDUP-1 assertions: count the probes.
    const runs = existsSync(runsLog) ? readFileSync(runsLog, 'utf8').split('\n').filter(Boolean) : [];
    ok(runs.filter((r) => r === 'shared.json').length === 1,
      `two entries targeting the same bytes executed exactly ONE probe cycle (one generator run), got runs=${JSON.stringify(runs)}`);
    ok(runs.filter((r) => r === 'unique.json').length === 1,
      'the unique-target entry is unaffected — its own probe cycle ran');
    ok(res.uniqueProbeTargets === 4, `4 unique probe targets (fast, shared, unique, slow), got ${res.uniqueProbeTargets}`);
    ok(res.probeTargetVisits === 5, `5 probe-target visits (4 unique + 1 shared reuse), got ${res.probeTargetVisits}`);
    ok(progressLines.some((l) => l.startsWith('entry fixture-shared-a (shared.json) … ok')),
      'fixture-shared-a got its own verdict line');
    ok(progressLines.some((l) => l.startsWith('entry fixture-shared-b (shared.json) … shared')),
      'fixture-shared-b got a verdict via the shared-result line');
    ok(progressLines.some((l) => l.includes('probe-target dedup') && l.includes('1 shared verdict(s) reused')),
      'the scan-end dedup line reports the reuse count');
    ok(![...res.classA, ...res.classB, ...res.executionFailures, ...res.probeUnsafe, ...res.probeBlind, ...res.unverifiable]
      .some((f) => String(f.id).startsWith('fixture-shared') || f.id === 'fixture-unique'),
      'neither shared entry nor the unique entry appears in any finding class');
    ok(printReport({ ...res, dupFindings: [], shareFindings: [], executedCount: covered.length }) === true,
      'printReport hard-fails on a TIMEOUT finding');
  } finally {
    delete process.env.DERIVED_REGEN_LIVE_SELFTEST_RUNS;
    try { rmSync(runsLog, { force: true }); } catch { /* best effort */ }
    try { rmSync(dir, { recursive: true, force: true }); } catch { /* best effort */ }
  }
  console.log(`\ncheck-derived-regen-live --self-test: ${failures === 0 ? 'PASS' : `${failures} assertion(s) FAILED`}`);
  return failures === 0;
}

const isMain = process.argv[1] && resolve(process.argv[1]) === resolve(fileURLToPath(import.meta.url));
if (isMain) {
  const argv = process.argv.slice(2);
  if (argv.includes('--self-test')) {
    process.exit(runSelfTest() ? 0 : 1);
  } else if (argv.includes('--list')) {
    // Diagnosis aid: what WOULD run, and under what bound. Executes nothing.
    console.log(`derived-regen-live: ${COVERED.filter((c) => c.regen).length} covered entries carry a regen command (bound ${envTimeoutMs()} ms each)\n`);
    for (const c of COVERED) {
      if (!c.regen) continue;
      console.log(`  ${c.id}\n    regen: ${c.regen}\n    gate:  ${c.gate || '(none)'}`);
    }
    process.exit(0);
  } else {
    const onlyIdx = argv.indexOf('--only');
    let covered = COVERED;
    if (onlyIdx !== -1) {
      const wanted = argv[onlyIdx + 1];
      if (!wanted || wanted.startsWith('--')) {
        console.error('derived-regen-live: --only needs an entry id (see --list)');
        process.exit(2);
      }
      covered = COVERED.filter((c) => c.id === wanted);
      if (covered.length === 0) {
        console.error(`derived-regen-live: no covered entry with id "${wanted}" (see --list)`);
        process.exit(2);
      }
      console.log(`derived-regen-live: --only "${wanted}" — running one entry, not the whole set\n`);
    }
    const changedIdx = argv.indexOf('--changed');
    if (changedIdx !== -1) {
      // DERIVED-SET-SELFTEST-HOOK-SCOPE-1: entry-level scoping for the
      // hook/pre-push leg (see the file header's ENTRY-SCOPED MODE section).
      // stderr, not stdout, for the same reason as the progress lines: a run
      // killed from outside keeps the decision that scoped it in the log.
      const baseRef = argv[changedIdx + 1];
      if (!baseRef || baseRef.startsWith('--')) {
        console.error('derived-regen-live: --changed needs a base ref (e.g. --changed origin/main)');
        process.exit(2);
      }
      const selection = selectCoveredByDiff({ baseRef, covered });
      for (const line of changedSelectionLines({ baseRef, selection })) process.stderr.write(`${line}\n`);
      covered = selection.selected;
      if (selection.mode === 'subset' && covered.length === 0) {
        // A vacuous scope is a PASS by design: the diff names nothing this gate
        // can re-prove locally, and CI runs the FULL live scan on the same PR
        // (workflows invoke preflight bare — no --changed, ever). Paying the
        // scratch-worktree checkout to execute zero commands would be pure cost.
        process.exit(0);
      }
    }
    const timeoutMs = envTimeoutMs();
    // CLASS C is static and scoped to whatever set is being run, so --only
    // reports duplicates for that entry alone rather than the whole estate's.
    const dupFindings = withinEntryDuplicates(covered);
    const shareFindings = crossEntryShares(covered);
    // stderr, not stdout: preflight captures a gate's stdout and prints it
    // only on failure, so a run killed from OUTSIDE (the 20-minute stalls
    // that motivated this) would lose exactly the lines that name the
    // culprit. stderr streams through.
    const progress = (line) => process.stderr.write(`derived-regen-live: ${line}\n`);
    let result;
    try {
      // REGEN-CHECK-CONCURRENCY-HEAL-1: serialize the scan across every
      // worktree of this repository (the mutex lives in the COMMON git dir) so
      // concurrent full suites take turns instead of starving each other. The
      // mutex covers the scratch worktree add/remove too — its materialization
      // is the heaviest single IO burst in the scan.
      result = withScanLock(scanLockDirFor(REPO), () => withScratchWorktree((dir) => runLiveScan({
        dir,
        covered,
        timeoutMs,
        progress,
      })), { progress });
    } catch (e) {
      // DERIVED-REGEN-LIVE-HARDEN-1 guard 1: a setup failure is a hard FAIL
      // with its own message, never a pass and never a silent skip.
      if (!(e instanceof ScratchSetupError)) throw e;
      console.log(`✗ SCRATCH SETUP — ${e.message}`);
      process.exit(1);
    }
    const hardFail = printReport({ ...result, dupFindings, shareFindings, executedCount: covered.filter((c) => c.regen).length });
    process.exit(hardFail ? 1 : 0);
  }
}

// withScratchWorktree is exported (MERGEQUEUE-GATE-PARITY-1) so
// check-regen-repairable.mjs reuses this exact throwaway-worktree discipline —
// mkdtemp + `git worktree add --detach HEAD` + guaranteed `git worktree remove
// --force` in a finally — rather than growing a second, subtly different
// implementation of it. One scratch-worktree mechanism, one cleanup path.
// The mutex pieces are exported (REGEN-CHECK-CONCURRENCY-HEAL-1) for the
// paired test file to drive against throwaway tmpdir locks.
export { runLiveScan, withinEntryDuplicates, crossEntryShares, isWithinDeclared, gitStatusPaths, cleanGitEnv, withScratchWorktree, selectCoveredByDiff, changedSelectionLines, parseWorktreePorcelain, staleScratchWorktrees, sweepStaleScratch, hostStateLine, ScratchSetupError, withScanLock, scanLockDirFor, readLockOwner, isPidAlive, lockStealMs, staticImportSpecifiers, resolveImportSpecifierRel, regenCommandScripts, importClosureKeys, entryDiffKeys, coveredDiffKeyUnion };
