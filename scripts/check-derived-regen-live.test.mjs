/**
 * scripts/check-derived-regen-live.test.mjs — paired self-test for
 * check-derived-regen-live.mjs (DERIVED-SET-SELFTEST-1, SO #40b pairing).
 *
 * ── WHY THIS FILE EXISTS ─────────────────────────────────────────────────────
 * SO #40b: a checker proven only by "the current repo passes" proves nothing —
 * it would stay green if its own logic were gutted. Each case below reproduces
 * one of the three mined incident SHAPES as a tiny synthetic git fixture, shows
 * the checker RED against the broken shape, then GREEN once the shape is fixed
 * — a mutation control, not a snapshot assertion.
 *
 *   CLASS A (no-write)  — the kernel-index incident: a regen command whose
 *                          literal text omits the flag its generator needs to
 *                          actually write (FINDINGS-HELD line 47).
 *   CLASS B (escape)    — the chaingraph.meta.json / docs/catalog.json
 *                          incident: a generator writes a path its entry never
 *                          declared, escaping the anti-escape guard (SO #47).
 *   CLASS C (duplicate) — the fv-explainer.html incident: one entry lists the
 *                          same path twice in its own artifacts[] (a pure
 *                          authoring typo, distinct from the legitimate
 *                          cross-entry sharing — chain-index/chaingraph-hub,
 *                          counts/debt-ledger — check-derived-declare-parity.mjs
 *                          already treats as advisory).
 *   --changed scoping   — DERIVED-SET-SELFTEST-HOOK-SCOPE-1: entry selection
 *                          for the hook/pre-push leg. A touched generator/gate
 *                          script selects exactly its entry; a touched
 *                          unrelated file selects nothing and PRINTS the skip
 *                          reason; a touched derived-artifacts.mjs (or the
 *                          gate's own script/test) selects ALL; two entries
 *                          sharing one command still run it once; and a RED
 *                          control proves a selection that MISSES a touched
 *                          generator fails this file. DERIVED-SELFTEST-SCOPE-
 *                          CLOSURE-1 widens the per-entry key set: a change to
 *                          a SHARED IMPORT selects every importer, the SECOND
 *                          script of a chained (`&&`) regen command selects its
 *                          entry, an unreadable regen script FAILS OPEN, and
 *                          the closure has its own red control.
 *
 * Fixtures are synthetic, throwaway git repos under os.tmpdir() — nothing
 * under this repo's REPO is ever touched, and the real COVERED list is never
 * consulted here (that would make this a snapshot test, not a mutation
 * control — see check-derived-declare-parity.test.mjs's own header for the
 * same reasoning applied to its sibling gate).
 *
 * Run: node scripts/check-derived-regen-live.test.mjs
 */
import { mkdtempSync, mkdirSync, writeFileSync, rmSync, existsSync, readFileSync, utimesSync } from 'node:fs';
import { execSync } from 'node:child_process';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { runLiveScan, withinEntryDuplicates, crossEntryShares, selectCoveredByDiff, changedSelectionLines,
  parseWorktreePorcelain, staleScratchWorktrees, sweepStaleScratch, hostStateLine, withScratchWorktree, ScratchSetupError,
  staticImportSpecifiers, resolveImportSpecifierRel, regenCommandScripts } from './check-derived-regen-live.mjs';
import { gitEnv } from './_git-env-lib.mjs';

let pass = 0;
let fail = 0;
const failures = [];

function test(name, fn) {
  try {
    fn();
    pass++;
    console.log(`  ✓ ${name}`);
  } catch (e) {
    fail++;
    failures.push(`${name}\n      ${e.message}`);
    console.log(`  ✗ ${name}\n      ${e.message}`);
  }
}

function assert(cond, msg) {
  if (!cond) throw new Error(msg);
}

// ── fixture repo builder ────────────────────────────────────────────────────
// A real git repo (not a bare directory) — runLiveScan needs `git status` and
// `git checkout` to behave, so a synthetic in-memory tree cannot stand in.
// GIT_EXEC_OPTS uses gitEnv() (GIT-ENV-LEAK-SWEEP-1; was cleanGitEnv() re-exported by the module
// under test, now the estate-wide helper directly) — running this file FROM a pre-push hook
// inherits GIT_DIR/GIT_INDEX_FILE pointing at the OUTER repo, which silently redirected every git
// call below at the wrong repository ("fatal: this operation must be run in a work tree",
// reproduced by exporting GIT_DIR before running this file directly).
// Identity is unchanged for the fixture: `git config user.email/user.name` are set on the repo
// below, so commits here never depended on inherited GIT_AUTHOR_*/GIT_COMMITTER_* to begin with.
const GIT_EXEC_OPTS = { stdio: ['ignore', 'pipe', 'pipe'], env: gitEnv() };
const roots = [];
function makeRepo() {
  const dir = mkdtempSync(join(tmpdir(), 'derived-regen-selftest-'));
  roots.push(dir);
  execSync('git init -q', { cwd: dir, ...GIT_EXEC_OPTS });
  execSync('git config user.email test@test.local', { cwd: dir, ...GIT_EXEC_OPTS });
  execSync('git config user.name selftest', { cwd: dir, ...GIT_EXEC_OPTS });
  return dir;
}
function commit(dir, msg) {
  // stdio: 'pipe' — Windows autocrlf prints a harmless LF/CRLF advisory to
  // stderr on `add`; suppressed here so a green run stays quiet.
  execSync('git add -A', { cwd: dir, ...GIT_EXEC_OPTS });
  execSync(`git commit -q -m "${msg}"`, { cwd: dir, ...GIT_EXEC_OPTS });
}
process.on('exit', () => {
  for (const r of roots) { try { rmSync(r, { recursive: true, force: true }); } catch { /* best effort */ } }
});

console.log('check-derived-regen-live.test.mjs');

// ── CLASS A: the kernel-index shape — regen omits the flag its generator needs ─
// kernel-index's REAL entry carries a `gate` (`gen-index.mjs --check`), so these
// fixtures carry a `check.mjs` too — a whole-file comparison that CAN see the
// probe byte, which is what routes the finding to CLASS A rather than
// UNVERIFIABLE (see the disambiguation tests further down for the gate-absent
// and gate-blind cases specifically).
test('CLASS A RED - a regen command missing its required write flag is caught as no-write', () => {
  const dir = makeRepo();
  writeFileSync(join(dir, 'gen.mjs'), `
    import { writeFileSync } from 'node:fs';
    if (process.argv.includes('--write')) writeFileSync('out.json', '{"regenerated":true}\\n');
  `);
  writeFileSync(join(dir, 'check.mjs'), `
    import { readFileSync } from 'node:fs';
    process.exit(readFileSync('out.json', 'utf8') === '{"regenerated":true}\\n' ? 0 : 1);
  `);
  writeFileSync(join(dir, 'out.json'), '{}\n');
  commit(dir, 'init');

  const entry = { id: 'fixture-a', regen: 'node gen.mjs', gate: 'node check.mjs', artifacts: ['out.json'] }; // ⛔ missing --write, on purpose
  const { classA, unverifiable, executionFailures } = runLiveScan({ dir, covered: [entry] });
  assert(executionFailures.length === 0, `regen should exit 0 even when it no-ops: ${JSON.stringify(executionFailures)}`);
  assert(unverifiable.length === 0, `a gated entry must never fall back to UNVERIFIABLE, got ${JSON.stringify(unverifiable)}`);
  assert(classA.length === 1 && classA[0].id === 'fixture-a', `expected exactly one CLASS A finding for fixture-a, got ${JSON.stringify(classA)}`);
});

test('CLASS A GREEN - the same generator with the flag present is NOT flagged', () => {
  const dir = makeRepo();
  writeFileSync(join(dir, 'gen.mjs'), `
    import { writeFileSync } from 'node:fs';
    if (process.argv.includes('--write')) writeFileSync('out.json', '{"regenerated":true}\\n');
  `);
  writeFileSync(join(dir, 'check.mjs'), `
    import { readFileSync } from 'node:fs';
    process.exit(readFileSync('out.json', 'utf8') === '{"regenerated":true}\\n' ? 0 : 1);
  `);
  writeFileSync(join(dir, 'out.json'), '{}\n');
  commit(dir, 'init');

  const entry = { id: 'fixture-a', regen: 'node gen.mjs --write', gate: 'node check.mjs', artifacts: ['out.json'] }; // fixed
  const { classA, executionFailures } = runLiveScan({ dir, covered: [entry] });
  assert(executionFailures.length === 0, `regen should exit 0: ${JSON.stringify(executionFailures)}`);
  assert(classA.length === 0, `expected no CLASS A finding once --write is present, got ${JSON.stringify(classA)}`);
});

// ── CLASS A disambiguation — no gate at all: the regen_catalog.py shape ────────
// `catalog` (COVERED, `gate: null`) has no --check to ask, so a no-op read here
// must be reported as its own UNVERIFIABLE state, never assumed a defect.
test('UNVERIFIABLE - an entry with no gate at all gets its own state, not an assumed CLASS A', () => {
  const dir = makeRepo();
  writeFileSync(join(dir, 'gen.mjs'), `// deliberately writes nothing, no --write support, and NO gate to ask\n`);
  writeFileSync(join(dir, 'out.json'), '{}\n');
  commit(dir, 'init');

  const entry = { id: 'fixture-ungated', regen: 'node gen.mjs', artifacts: ['out.json'] }; // no `gate` field at all
  const { classA, unverifiable, executionFailures } = runLiveScan({ dir, covered: [entry] });
  assert(executionFailures.length === 0, `regen should exit 0: ${JSON.stringify(executionFailures)}`);
  assert(classA.length === 0, `an ungated no-op must not be assumed a defect, got ${JSON.stringify(classA)}`);
  assert(unverifiable.length === 1 && unverifiable[0].id === 'fixture-ungated',
    `expected exactly one UNVERIFIABLE finding, got ${JSON.stringify(unverifiable)}`);
});

// ── CLASS A disambiguation — the gen-start-index shape: a skip-if-unchanged
//    generator whose freshness comparison is scoped to a region the probe byte
//    never touches, so its own --check reports the corrupted tree clean. That
//    is a probe-method blind spot, never a defect, and must not be reported
//    as one — measured live against gen-start-index.mjs before this branch
//    existed (it printed "already fresh" against a corrupted start.html).
test('PROBE-BLIND - a gate that also cannot see the probe byte is reported informationally, not as CLASS A', () => {
  const dir = makeRepo();
  // check.mjs and gen.mjs both read ONLY the first line of target.txt — the
  // probe byte (appended at the very end) is invisible to both, exactly like
  // a marker-region generator whose gate reads a substring, not the whole file.
  writeFileSync(join(dir, 'gen.mjs'), `
    import { readFileSync, writeFileSync } from 'node:fs';
    const firstLine = readFileSync('target.txt', 'utf8').split('\\n')[0];
    if (firstLine !== 'MANAGED-VALUE') writeFileSync('target.txt', 'MANAGED-VALUE\\n');
    // else: already fresh by this generator's own definition — no write, by design
  `);
  writeFileSync(join(dir, 'check.mjs'), `
    import { readFileSync } from 'node:fs';
    const firstLine = readFileSync('target.txt', 'utf8').split('\\n')[0];
    process.exit(firstLine === 'MANAGED-VALUE' ? 0 : 1);
  `);
  writeFileSync(join(dir, 'target.txt'), 'MANAGED-VALUE\n');
  commit(dir, 'init');

  const entry = { id: 'fixture-blind', regen: 'node gen.mjs', gate: 'node check.mjs', artifacts: ['target.txt'] };
  const { classA, probeBlind, executionFailures } = runLiveScan({ dir, covered: [entry] });
  assert(executionFailures.length === 0, `regen/gate should exit 0: ${JSON.stringify(executionFailures)}`);
  assert(classA.length === 0, `a probe the gate itself cannot see must NOT be reported as CLASS A, got ${JSON.stringify(classA)}`);
  assert(probeBlind.length === 1 && probeBlind[0].id === 'fixture-blind',
    `expected exactly one PROBE-BLIND finding, got ${JSON.stringify(probeBlind)}`);
});

test('CLASS A via gate disambiguation - a gate that DOES detect the drift, left unfixed by regen, is a genuine finding', () => {
  const dir = makeRepo();
  // check.mjs reads the WHOLE file (so it DOES see the probe byte); gen.mjs is
  // missing its own --write flag, same shape as the kernel-index fixture above,
  // but this time paired with a gate that can actually see the corruption.
  writeFileSync(join(dir, 'gen.mjs'), `
    import { writeFileSync } from 'node:fs';
    if (process.argv.includes('--write')) writeFileSync('target.txt', 'MANAGED-VALUE\\n');
  `);
  writeFileSync(join(dir, 'check.mjs'), `
    import { readFileSync } from 'node:fs';
    process.exit(readFileSync('target.txt', 'utf8') === 'MANAGED-VALUE\\n' ? 0 : 1);
  `);
  writeFileSync(join(dir, 'target.txt'), 'MANAGED-VALUE\n');
  commit(dir, 'init');

  const entry = { id: 'fixture-gated-a', regen: 'node gen.mjs', gate: 'node check.mjs', artifacts: ['target.txt'] }; // ⛔ missing --write
  const { classA, probeBlind, executionFailures } = runLiveScan({ dir, covered: [entry] });
  assert(executionFailures.length === 0, `regen/gate should exit 0: ${JSON.stringify(executionFailures)}`);
  assert(probeBlind.length === 0, `the gate CAN see this corruption, it must not be reported as probe-blind, got ${JSON.stringify(probeBlind)}`);
  assert(classA.length === 1 && classA[0].id === 'fixture-gated-a', `expected exactly one CLASS A finding, got ${JSON.stringify(classA)}`);
});

// ── CLASS B: the chaingraph.meta.json shape — an undeclared path escapes ───────
test('CLASS B RED - a generator writing an undeclared path is caught as an escape', () => {
  const dir = makeRepo();
  writeFileSync(join(dir, 'gen.mjs'), `
    import { writeFileSync } from 'node:fs';
    writeFileSync('declared.json', '{"regenerated":true}\\n');
    writeFileSync('undeclared.json', '{"escaped":true}\\n');
  `);
  writeFileSync(join(dir, 'declared.json'), '{}\n');
  commit(dir, 'init');

  // entry declares ONLY declared.json — undeclared.json is the escape, matching
  // the real chaingraph.meta.json incident (a write with no COVERED entry at all).
  const entry = { id: 'fixture-b', regen: 'node gen.mjs', artifacts: ['declared.json'] };
  const { classB, executionFailures } = runLiveScan({ dir, covered: [entry] });
  assert(executionFailures.length === 0, `regen should exit 0: ${JSON.stringify(executionFailures)}`);
  assert(classB.length === 1 && classB[0].path === 'undeclared.json',
    `expected one CLASS B finding naming undeclared.json, got ${JSON.stringify(classB)}`);
});

test('CLASS B GREEN - declaring the second path makes the same write clean', () => {
  const dir = makeRepo();
  writeFileSync(join(dir, 'gen.mjs'), `
    import { writeFileSync } from 'node:fs';
    writeFileSync('declared.json', '{"regenerated":true}\\n');
    writeFileSync('also-declared.json', '{"regenerated":true}\\n');
  `);
  writeFileSync(join(dir, 'declared.json'), '{}\n');
  writeFileSync(join(dir, 'also-declared.json'), '{}\n');
  commit(dir, 'init');

  const entry = { id: 'fixture-b', regen: 'node gen.mjs', artifacts: ['declared.json', 'also-declared.json'] }; // fixed
  const { classB, executionFailures } = runLiveScan({ dir, covered: [entry] });
  assert(executionFailures.length === 0, `regen should exit 0: ${JSON.stringify(executionFailures)}`);
  assert(classB.length === 0, `expected no CLASS B finding once both paths are declared, got ${JSON.stringify(classB)}`);
});

// ── CLASS B dependency-chain safety net: a CLASS A defect in entry N must not
//    make entry N+1 misreport an escape (the euc-register -> euc-register-page shape) ─
test('DEPENDENCY SAFETY - a no-write entry does not cascade into a false finding for the next entry', () => {
  const dir = makeRepo();
  writeFileSync(join(dir, 'gen-a.mjs'), `// deliberately writes nothing, no --write support at all\n`);
  writeFileSync(join(dir, 'check-a.mjs'), `
    import { readFileSync } from 'node:fs';
    process.exit(readFileSync('a-out.json', 'utf8') === '{}\\n' ? 0 : 1); // "fresh" only means "still {}", so the probe byte trips it
  `);
  writeFileSync(join(dir, 'gen-b.mjs'), `
    import { writeFileSync } from 'node:fs';
    writeFileSync('b-out.json', '{"regenerated":true}\\n');
  `);
  writeFileSync(join(dir, 'a-out.json'), '{}\n');
  writeFileSync(join(dir, 'b-out.json'), '{}\n');
  commit(dir, 'init');

  const entries = [
    { id: 'a', regen: 'node gen-a.mjs', gate: 'node check-a.mjs', artifacts: ['a-out.json'] }, // no-write by construction, gated so it's a real CLASS A not UNVERIFIABLE
    { id: 'b', regen: 'node gen-b.mjs', artifacts: ['b-out.json'], after: 'a' },
  ];
  const { classA, classB, executionFailures } = runLiveScan({ dir, covered: entries });
  assert(executionFailures.length === 0, `both regens should exit 0: ${JSON.stringify(executionFailures)}`);
  assert(classA.length === 1 && classA[0].id === 'a', `expected exactly one CLASS A finding (entry a), got ${JSON.stringify(classA)}`);
  assert(classB.length === 0, `entry a's leftover probe byte must not misattribute to entry b, got ${JSON.stringify(classB)}`);
});

// ── TIMEOUT: the ORCH-332 shape — one regen command never returns ──────────────
// Before DERIVED-REGEN-LIVE-SELFTEST-TIMEOUT-1 the per-entry execSync carried no
// `timeout`, so a command blocked on the network, on a lock, or on stdin hung the
// whole gate (and the pre-push hook with it: ~4 % CPU for 20+ minutes, killed
// twice, with nothing in the log naming the culprit). The bound must (a) fire,
// (b) name the ENTRY, and (c) not stop the scan — the entries AFTER the hung one
// still get their verdicts.
//
// The hanging fixture reaps itself after 30 s instead of sleeping forever:
// execSync's timeout kills the shell, and on Windows the grandchild `node` can
// outlive that kill, so an unbounded sleep would orphan a process per run.
const HANG_SRC = 'setTimeout(() => process.exit(0), 30_000);\n';

test('TIMEOUT RED - a regen command that never returns is bounded, named and killed', () => {
  const dir = makeRepo();
  writeFileSync(join(dir, 'gen-hang.mjs'), HANG_SRC);
  writeFileSync(join(dir, 'out.json'), '{}\n');
  commit(dir, 'init');

  const entry = { id: 'fixture-hang', regen: 'node gen-hang.mjs', artifacts: ['out.json'] };
  // SO40B-SELFTEST-BUDGET-SCALE-1 (RULINGS 2026-10-21T23:55Z item 3, Tim's "A —
  // raise/scale budget"): every fixture budget in this file sits at a flat
  // 10 s floor so a probe's git+node child work survives concurrent FULL
  // preflights; the production default (180 s) is untouched.
  const HANG_KILL_BUDGET_MS = 10_000;
  const startedAt = Date.now();
  const { timeouts, executionFailures, classA } = runLiveScan({ dir, covered: [entry], timeoutMs: HANG_KILL_BUDGET_MS });
  const wallMs = Date.now() - startedAt;

  assert(timeouts.length === 1 && timeouts[0].id === 'fixture-hang',
    `expected exactly one TIMEOUT finding naming fixture-hang, got ${JSON.stringify(timeouts)}`);
  assert(timeouts[0].elapsedMs >= HANG_KILL_BUDGET_MS * 0.9, `the finding must report its elapsed time, got ${timeouts[0].elapsedMs} ms`);
  assert(wallMs < HANG_KILL_BUDGET_MS + 5_000, `the bound must actually cut the 30 s hang short, whole scan took ${wallMs} ms`);
  assert(executionFailures.length === 0, `a timeout is its own state, never an execution failure: ${JSON.stringify(executionFailures)}`);
  assert(classA.length === 0, `a timed-out probe is inconclusive for CLASS A, got ${JSON.stringify(classA)}`);
});

test('TIMEOUT - the scan continues past a hung entry so later entries still get verdicts', () => {
  const dir = makeRepo();
  writeFileSync(join(dir, 'gen-hang.mjs'), HANG_SRC);
  writeFileSync(join(dir, 'gen-b.mjs'), `
    import { writeFileSync } from 'node:fs';
    writeFileSync('b-out.json', '{"regenerated":true}\\n');
    writeFileSync('undeclared.json', '{"escaped":true}\\n');
  `);
  writeFileSync(join(dir, 'a-out.json'), '{}\n');
  writeFileSync(join(dir, 'b-out.json'), '{}\n');
  commit(dir, 'init');

  const entries = [
    { id: 'hang', regen: 'node gen-hang.mjs', artifacts: ['a-out.json'] },
    { id: 'b', regen: 'node gen-b.mjs', artifacts: ['b-out.json'] },
  ];
  // SO40B-SELFTEST-BUDGET-SCALE-1 (RULINGS 2026-10-21T23:55Z item 3): 10 s is
  // the file-wide flat floor, still well under the 30 s hang it must cut short.
  const { timeouts, classB } = runLiveScan({ dir, covered: entries, timeoutMs: 10_000 });
  assert(timeouts.length === 1 && timeouts[0].id === 'hang', `expected the hang named once, got ${JSON.stringify(timeouts)}`);
  assert(classB.length === 1 && classB[0].id === 'b' && classB[0].path === 'undeclared.json',
    `entry b's escape must still be found after the hung entry, got ${JSON.stringify(classB)}`);
});

test('TIMEOUT GREEN - a command that finishes inside the bound is not flagged', () => {
  const dir = makeRepo();
  writeFileSync(join(dir, 'gen.mjs'), `
    import { writeFileSync } from 'node:fs';
    writeFileSync('out.json', '{"regenerated":true}\\n');
  `);
  writeFileSync(join(dir, 'out.json'), '{}\n');
  commit(dir, 'init');

  const entry = { id: 'fixture-fast', regen: 'node gen.mjs', artifacts: ['out.json'] };
  const { timeouts, executionFailures, classA } = runLiveScan({ dir, covered: [entry], timeoutMs: 60000 });
  assert(timeouts.length === 0, `a fast command must not be flagged as a timeout, got ${JSON.stringify(timeouts)}`);
  assert(executionFailures.length === 0, `regen should exit 0: ${JSON.stringify(executionFailures)}`);
  assert(classA.length === 0, `the write moved mtime, so no CLASS A: ${JSON.stringify(classA)}`);
});

test('TIMEOUT - a command that exits NON-ZERO fast is still an execution failure, not a timeout', () => {
  const dir = makeRepo();
  writeFileSync(join(dir, 'gen.mjs'), `process.exit(3); // broken regardless of any probe\n`);
  writeFileSync(join(dir, 'out.json'), '{}\n');
  commit(dir, 'init');

  const entry = { id: 'fixture-broken', regen: 'node gen.mjs', artifacts: ['out.json'] };
  // The bound is not under test here, only the exit-code classification. Under
  // concurrent preflights node startup alone measured 3062 ms against the old
  // 1500 ms bound and the fast exit was misread as a TIMEOUT, so use the same
  // generous bound as the GREEN test.
  const { timeouts, executionFailures } = runLiveScan({ dir, covered: [entry], timeoutMs: 60000 });
  assert(timeouts.length === 0, `a fast non-zero exit is not a timeout, got ${JSON.stringify(timeouts)}`);
  assert(executionFailures.length === 1 && executionFailures[0].id === 'fixture-broken',
    `expected one execution failure, got ${JSON.stringify(executionFailures)}`);
});

// ── CLASS C: the fv-explainer.html shape — one entry lists a path twice ────────
test('CLASS C RED - a path listed twice within one entry\'s own artifacts[] is caught', () => {
  const covered = [{ id: 'fixture-c', regen: 'node gen.mjs', artifacts: ['x.html', 'y.html', 'x.html'] }];
  const findings = withinEntryDuplicates(covered);
  assert(findings.length === 1 && findings[0].path === 'x.html' && findings[0].count === 2,
    `expected one within-entry duplicate finding for x.html, got ${JSON.stringify(findings)}`);
});

test('CLASS C GREEN - removing the duplicate clears the finding', () => {
  const covered = [{ id: 'fixture-c', regen: 'node gen.mjs', artifacts: ['x.html', 'y.html'] }];
  const findings = withinEntryDuplicates(covered);
  assert(findings.length === 0, `expected no within-entry duplicate finding, got ${JSON.stringify(findings)}`);
});

test('CLASS C — cross-entry sharing is NOT a within-entry duplicate (legitimate marker-region pattern)', () => {
  const covered = [
    { id: 'writer-1', regen: 'node gen1.mjs', artifacts: ['shared.html'] },
    { id: 'writer-2', regen: 'node gen2.mjs', artifacts: ['shared.html'] },
  ];
  const hard = withinEntryDuplicates(covered);
  const info = crossEntryShares(covered);
  assert(hard.length === 0, `two DIFFERENT entries sharing a path must not be a hard within-entry finding, got ${JSON.stringify(hard)}`);
  assert(info.length === 1 && info[0].path === 'shared.html' && info[0].ids.length === 2,
    `expected one informational cross-entry share for shared.html, got ${JSON.stringify(info)}`);
});

// ── CROSS-INSTANCE SCAN MUTEX (REGEN-CHECK-CONCURRENCY-HEAL-1) ────────────────
// The CLI serializes concurrent live scans on a mkdir-lock in the repo's
// COMMON git dir (two builders' suites push the same repo from different
// worktrees and collide exactly there). These fixtures drive that mutex
// directly against throwaway tmpdir lock dirs — no repo, no generators, no
// scratch worktrees — with injectable clocks/probes so the shapes run in
// milliseconds: free acquire, live-owner wait (never stolen young), dead-owner
// steal, ownerless-young wait, and a release that never deletes a successor's
// lock. The production kill shape these guard against is the harness
// exit-137 mid-scan: its owner.json names a pid that no longer exists, and a
// waiter that could not detect that would wait forever — the exact
// "several at cpu=0s, all parents alive" freeze this row heals.
import { spawn, spawnSync } from 'node:child_process';
import { withScanLock, readLockOwner, isPidAlive } from './check-derived-regen-live.mjs';

function lockFixture() {
  const dir = mkdtempSync(join(tmpdir(), 'derived-regen-lock-'));
  roots.push(dir);
  return join(dir, 'scan.lock');
}

/**
 * A pid proven dead: run `node -e ""` to completion with spawnSync, which
 * reaps the child before returning. An async spawn cannot prove death from a
 * synchronous loop: the Atomics.wait poll blocks the event loop, so libuv
 * never waitpid()s the exited child and POSIX keeps it in the process table
 * as a zombie — which still answers signal 0, so isPidAlive reports the dead
 * owner alive forever and this subtest held the lock for the full 600 s
 * stealMs on the Linux CI runner (win32 has no zombies, which is why the
 * fixture only red there). The reuse guard turns a recycled pid into a fast
 * loud failure instead of a planted live owner.
 */
function deadPidSync() {
  const r = spawnSync(process.execPath, ['-e', ''], { stdio: 'ignore' });
  if (r.error || !Number.isFinite(r.pid)) throw new Error(`dead-pid fixture failed to spawn a reaped child: ${r.error?.message ?? String(r.pid)}`);
  if (isPidAlive(r.pid)) throw new Error(`dead-pid fixture pid ${r.pid} answers signal 0 after a reaped exit (recycled?)`);
  return r.pid;
}

test('MUTEX GREEN - a free lock acquires, runs the body and releases', () => {
  const lockDir = lockFixture();
  const out = withScanLock(lockDir, () => 'ran', { pollMs: 20 });
  assert(out === 'ran', `the body must run under the lock, got ${JSON.stringify(out)}`);
  assert(!existsSync(lockDir), `the lock dir must be removed on release, still exists: ${lockDir}`);
});

test('MUTEX - a live owner is waited for and stolen only past the age bound, never young', () => {
  const lockDir = lockFixture();
  mkdirSync(lockDir);
  writeFileSync(join(lockDir, 'owner.json'), JSON.stringify({ pid: process.pid, startedAt: new Date().toISOString() }));
  const beats = [];
  const startedAt = Date.now();
  const out = withScanLock(lockDir, () => 'ran', {
    pollMs: 25, stealMs: 300, heartbeatMs: 100, isAlive: () => true,
    progress: (line) => beats.push(line),
  });
  const waitedMs = Date.now() - startedAt;
  assert(out === 'ran', `the body must run once the bound expires, got ${JSON.stringify(out)}`);
  assert(waitedMs >= 250, `a live young owner must be WAITED for (bound 300 ms), stolen after only ${waitedMs} ms`);
  assert(beats.some((l) => l.includes('waits its turn')), `a waiting heartbeat must be emitted, got ${JSON.stringify(beats)}`);
  assert(beats.some((l) => l.includes('steal')), `the age-bound steal must be announced, got ${JSON.stringify(beats)}`);
  assert(!existsSync(lockDir), 'the acquired lock must be released after the body');
});

test('MUTEX RED - a dead owner is stolen immediately instead of waited on forever', () => {
  const lockDir = lockFixture();
  const dead = deadPidSync();
  mkdirSync(lockDir);
  writeFileSync(join(lockDir, 'owner.json'), JSON.stringify({ pid: dead, startedAt: new Date().toISOString() }));
  const beats = [];
  const startedAt = Date.now();
  const out = withScanLock(lockDir, () => 'ran', {
    pollMs: 25, stealMs: 10 * 60_000, isAlive: isPidAlive, progress: (line) => beats.push(line),
  });
  const waitedMs = Date.now() - startedAt;
  assert(out === 'ran', `the body must run after the steal, got ${JSON.stringify(out)}`);
  assert(waitedMs < 5_000, `a dead owner must be stolen at once (real stealMs bound in force), took ${waitedMs} ms`);
  assert(beats.some((l) => l.includes('owner is gone')), `the steal line must name the dead owner, got ${JSON.stringify(beats)}`);
  assert(!existsSync(lockDir), 'the lock must be released after the body');
});

test('MUTEX - an ownerless young lock is never stolen on sight, only on age', () => {
  const lockDir = lockFixture();
  mkdirSync(lockDir); // no owner.json — an acquirer between mkdir and its record write
  const beats = [];
  const startedAt = Date.now();
  const out = withScanLock(lockDir, () => 'ran', {
    pollMs: 25, orphanStealMs: 300, isAlive: () => true, progress: (line) => beats.push(line),
  });
  const waitedMs = Date.now() - startedAt;
  assert(out === 'ran', `the body must run, got ${JSON.stringify(out)}`);
  assert(waitedMs >= 250, `an ownerless young lock must wait its bound, stolen after only ${waitedMs} ms`);
  assert(!existsSync(lockDir), 'the lock must be released after the body');
});

test('MUTEX - release never deletes a successor\u2019s lock', () => {
  const lockDir = lockFixture();
  const successor = spawn(process.execPath, ['-e', 'setTimeout(() => {}, 8000)'], { stdio: 'ignore' });
  try {
    const out = withScanLock(lockDir, () => {
      // Simulate the mid-body steal-and-replace: a successor acquires the
      // lock while our body runs (its owner.json names a live pid — the
      // successor process spawned above).
      writeFileSync(join(lockDir, 'owner.json'), JSON.stringify({ pid: successor.pid, startedAt: new Date().toISOString() }));
      return 'ran';
    }, { pollMs: 20 });
    assert(out === 'ran', `the body must run, got ${JSON.stringify(out)}`);
    assert(existsSync(lockDir), `a successor\u2019s lock must survive our release, gone: ${lockDir}`);
    assert(readLockOwner(lockDir)?.pid === successor.pid, 'the surviving lock must still name the successor');
  } finally {
    try { rmSync(lockDir, { recursive: true, force: true }); } catch { /* fixture cleanup */ }
  }
});

// ── --changed entry scoping: DERIVED-SET-SELFTEST-HOOK-SCOPE-1 ────────────────
// The selection runs against synthetic repos whose always-run triggers use the
// REAL production path names (scripts/derived-artifacts.mjs, this gate's own
// script and test), so the all-mode rules are exercised exactly as the CLI
// names them, never a paraphrase (SO #34).
function makeSelectionRepo() {
  const dir = makeRepo();
  mkdirSync(join(dir, 'scripts'), { recursive: true });
  writeFileSync(join(dir, 'scripts/derived-artifacts.mjs'), '// fixture manifest\n');
  writeFileSync(join(dir, 'scripts/check-derived-regen-live.mjs'), '// fixture copy of the gate itself\n');
  writeFileSync(join(dir, 'scripts/check-derived-regen-live.test.mjs'), '// fixture copy of the gate test\n');
  writeFileSync(join(dir, 'gen-a.mjs'), "import { writeFileSync } from 'node:fs';\nwriteFileSync('a.json', '{\"regenerated\":true}\\n');\n");
  writeFileSync(join(dir, 'gen-b.mjs'), "import { writeFileSync } from 'node:fs';\nwriteFileSync('b.json', '{\"regenerated\":true}\\n');\n");
  writeFileSync(join(dir, 'gen-shared.mjs'), "import { appendFileSync, writeFileSync } from 'node:fs';\nappendFileSync(process.env.DERIVED_REGEN_LIVE_SELFTEST_RUNS, process.argv[2] + '\\n');\nwriteFileSync(process.argv[2], '{\"regenerated\":true}\\n');\n");
  writeFileSync(join(dir, 'check-a.mjs'), "import { readFileSync } from 'node:fs';\nprocess.exit(readFileSync('a.json', 'utf8') === '{\"regenerated\":true}\\n' ? 0 : 1);\n");
  writeFileSync(join(dir, 'a.json'), '{}\n');
  writeFileSync(join(dir, 'b.json'), '{}\n');
  writeFileSync(join(dir, 'shared.json'), '{}\n');
  writeFileSync(join(dir, 'unrelated.txt'), 'nothing any entry declares\n');
  commit(dir, 'base');
  return dir;
}
function selectionCovered() {
  return [
    { id: 'fixture-sel-a', regen: 'node gen-a.mjs', gate: 'node check-a.mjs', artifacts: ['a.json'] },
    { id: 'fixture-sel-b', regen: 'node gen-b.mjs', artifacts: ['b.json'] },
    { id: 'fixture-sel-shared-1', regen: 'node gen-shared.mjs shared.json', artifacts: ['shared.json'] },
    { id: 'fixture-sel-shared-2', regen: 'node gen-shared.mjs shared.json --second-entry', artifacts: ['shared.json'] },
  ];
}
function headSha(dir) {
  return execSync('git rev-parse HEAD', { cwd: dir, ...GIT_EXEC_OPTS }).toString().trim();
}
function assertSelects(selection, expectedIds, msg) {
  const got = selection.selected.map((e) => e.id).sort().join(',');
  const want = [...expectedIds].sort().join(',');
  if (got !== want) throw new Error(`${msg}: expected selected=[${want || '(none)'}], got [${got || '(none)'}] (mode=${selection.mode}, skipped=[${selection.skipped.join(',')}])`);
}

test('CHANGED GREEN (a) - a change to a generator script selects exactly its entry', () => {
  const dir = makeSelectionRepo();
  const base = headSha(dir);
  writeFileSync(join(dir, 'gen-a.mjs'), "// touched by the diff\nimport { writeFileSync } from 'node:fs';\nwriteFileSync('a.json', '{\"regenerated\":true}\\n');\n");
  commit(dir, 'touch generator');
  const sel = selectCoveredByDiff({ repoPath: dir, baseRef: base, covered: selectionCovered() });
  assert(sel.mode === 'subset', `a generator-only diff must scope, got mode=${sel.mode} (${sel.reason})`);
  assertSelects(sel, ['fixture-sel-a'], 'generator script touched');
});

test('CHANGED GREEN (b) - a change to an unrelated file selects nothing and PRINTS the skipped reason', () => {
  const dir = makeSelectionRepo();
  const base = headSha(dir);
  writeFileSync(join(dir, 'unrelated.txt'), 'still nothing any entry declares\n');
  commit(dir, 'touch unrelated');
  const sel = selectCoveredByDiff({ repoPath: dir, baseRef: base, covered: selectionCovered() });
  assertSelects(sel, [], 'unrelated file touched');
  assert(sel.skipped.length === 4, `every entry must be named as skipped, got ${JSON.stringify(sel.skipped)}`);
  const lines = changedSelectionLines({ baseRef: base, selection: sel });
  const skippedLine = lines.find((l) => l.includes('skipped '));
  assert(skippedLine && skippedLine.includes(sel.reason) && skippedLine.includes('CI still runs the full live scan'),
    `the printed skipped line must carry the skip reason and the CI backstop, got ${JSON.stringify(lines)}`);
});

test('CHANGED GREEN (c) - a change to derived-artifacts.mjs selects ALL entries (the gate own scripts too)', () => {
  const dir = makeSelectionRepo();
  const base = headSha(dir);
  writeFileSync(join(dir, 'scripts/derived-artifacts.mjs'), '// fixture manifest, touched\n');
  commit(dir, 'touch manifest');
  const sel = selectCoveredByDiff({ repoPath: dir, baseRef: base, covered: selectionCovered() });
  assert(sel.mode === 'all', `a manifest diff must select all, got mode=${sel.mode}`);
  assertSelects(sel, ['fixture-sel-a', 'fixture-sel-b', 'fixture-sel-shared-1', 'fixture-sel-shared-2'], 'manifest touched');
  assert(changedSelectionLines({ baseRef: base, selection: sel })[0].includes('running ALL 4'), 'the printed line must say ALL entries run');
  // Same widening for the gate's OWN script or test (DERIVED-SET-SELFTEST-TRIGGER-1's
  // reasoning: a diff that changes the verdict machinery re-proves every entry).
  for (const gateOwn of ['scripts/check-derived-regen-live.mjs', 'scripts/check-derived-regen-live.test.mjs']) {
    const dir2 = makeSelectionRepo();
    const base2 = headSha(dir2);
    writeFileSync(join(dir2, gateOwn), readFileSync(join(dir2, gateOwn), 'utf8') + '// touched\n');
    commit(dir2, 'touch gate own');
    const sel2 = selectCoveredByDiff({ repoPath: dir2, baseRef: base2, covered: selectionCovered() });
    assert(sel2.mode === 'all', `${gateOwn} touched must select all, got mode=${sel2.mode}`);
    assertSelects(sel2, ['fixture-sel-a', 'fixture-sel-b', 'fixture-sel-shared-1', 'fixture-sel-shared-2'], `${gateOwn} touched`);
  }
});

test('CHANGED GREEN (d) - two entries sharing one command run it exactly ONCE over the selected set', () => {
  const dir = makeSelectionRepo();
  const base = headSha(dir);
  writeFileSync(join(dir, 'gen-shared.mjs'), "// touched by the diff\nimport { appendFileSync, writeFileSync } from 'node:fs';\nappendFileSync(process.env.DERIVED_REGEN_LIVE_SELFTEST_RUNS, process.argv[2] + '\\n');\nwriteFileSync(process.argv[2], '{\"regenerated\":true}\\n');\n");
  commit(dir, 'touch shared generator');
  const sel = selectCoveredByDiff({ repoPath: dir, baseRef: base, covered: selectionCovered() });
  assertSelects(sel, ['fixture-sel-shared-1', 'fixture-sel-shared-2'], 'shared generator touched');
  // The counted-generator log lives OUTSIDE the fixture repo (an in-repo log
  // would be an undeclared write, i.e. CLASS B) - same pattern as the
  // --self-test fixture in check-derived-regen-live.mjs.
  const runsLog = join(tmpdir(), `derived-regen-live-changedtest-runs-${process.pid}.log`);
  process.env.DERIVED_REGEN_LIVE_SELFTEST_RUNS = runsLog;
  try {
    const res = runLiveScan({ dir, covered: sel.selected, timeoutMs: 60_000 });
    const runs = existsSync(runsLog) ? readFileSync(runsLog, 'utf8').split('\n').filter(Boolean) : [];
    assert(runs.filter((r) => r === 'shared.json').length === 1,
      `two entries sharing one command must execute exactly ONE probe cycle over the selected set, got runs=${JSON.stringify(runs)}`);
    assert(![...res.classA, ...res.classB, ...res.executionFailures, ...res.timeouts]
      .some((f) => String(f.id).startsWith('fixture-sel-shared')),
      `the shared entries must stay clean, got ${JSON.stringify([res.classA, res.classB, res.executionFailures])}`);
  } finally {
    delete process.env.DERIVED_REGEN_LIVE_SELFTEST_RUNS;
    try { rmSync(runsLog, { force: true }); } catch { /* best effort */ }
  }
});

test('CHANGED RED CONTROL (e) - a selection that MISSES a touched generator fails this file', () => {
  // SO #34c: proves the (a) assertion is not vacuous. Feed assertSelects the
  // selection a BROKEN --changed implementation would produce for the (a)
  // fixture - one that misses the touched generator - and it must THROW. If a
  // future edit to selectCoveredByDiff stops selecting a touched generator,
  // test (a) fails through this same path.
  const broken = { mode: 'subset', reason: 'no regen/gate script or declared artifact of these entries appears in the diff', selected: [], skipped: ['fixture-sel-a', 'fixture-sel-b', 'fixture-sel-shared-1', 'fixture-sel-shared-2'] };
  let threw = false;
  try { assertSelects(broken, ['fixture-sel-a'], 'RED control'); } catch { threw = true; }
  assert(threw, 'assertSelects must FAIL when the selection misses a touched generator - this file would go red');
});

// ── --changed import-closure scoping: DERIVED-SELFTEST-SCOPE-CLOSURE-1 ────────
// The measured gap this section pins: a change to a file a generator IMPORTS
// (the scripts/counts.mjs shape — imported by gen-evidence-register.mjs,
// gen-guides-index.mjs, gen-debt-ledger.mjs and others) selected 0 of 61
// entries and exited 0 while verify-counts --check exited 1, and the SECOND
// script of a chained (`&&`) regen command was never a key either. Fixtures
// live in their OWN repo so the (a)-(e) fixtures above keep their exact
// selected/skipped arithmetic untouched.
function makeClosureRepo() {
  const dir = makeRepo();
  mkdirSync(join(dir, 'scripts'), { recursive: true });
  writeFileSync(join(dir, 'scripts/derived-artifacts.mjs'), '// fixture manifest\n');
  writeFileSync(join(dir, 'scripts/check-derived-regen-live.mjs'), '// fixture copy of the gate itself\n');
  writeFileSync(join(dir, 'scripts/check-derived-regen-live.test.mjs'), '// fixture copy of the gate test\n');
  writeFileSync(join(dir, 'scripts/counts-fixture.mjs'), "export function deriveCounts() { return { n: 1 }; }\n");
  writeFileSync(join(dir, 'gen-imp-a.mjs'), "import { deriveCounts } from './scripts/counts-fixture.mjs';\nimport { writeFileSync } from 'node:fs';\nwriteFileSync('imp-a.json', JSON.stringify(deriveCounts()) + '\\n');\n");
  writeFileSync(join(dir, 'gen-imp-b.mjs'), "import { deriveCounts } from './scripts/counts-fixture.mjs';\nimport { writeFileSync } from 'node:fs';\nwriteFileSync('imp-b.json', JSON.stringify(deriveCounts()) + '\\n');\n");
  writeFileSync(join(dir, 'gen-noc.mjs'), "import { writeFileSync } from 'node:fs';\nwriteFileSync('noc.json', '{\"regenerated\":true}\\n');\n");
  writeFileSync(join(dir, 'gen-chain-1.mjs'), "import { writeFileSync } from 'node:fs';\nwriteFileSync('chain-1.json', '{\"stage\":1}\\n');\n");
  writeFileSync(join(dir, 'gen-chain-2.mjs'), "import { writeFileSync } from 'node:fs';\nwriteFileSync('chain.json', '{\"stage\":2}\\n');\n");
  writeFileSync(join(dir, 'imp-a.json'), '{}\n');
  writeFileSync(join(dir, 'imp-b.json'), '{}\n');
  writeFileSync(join(dir, 'noc.json'), '{}\n');
  writeFileSync(join(dir, 'chain.json'), '{}\n');
  writeFileSync(join(dir, 'unrelated.txt'), 'nothing any entry reads or declares\n');
  commit(dir, 'base');
  return dir;
}
function closureCovered() {
  return [
    { id: 'fixture-closure-imp-a', regen: 'node gen-imp-a.mjs', artifacts: ['imp-a.json'] },
    { id: 'fixture-closure-imp-b', regen: 'node gen-imp-b.mjs', artifacts: ['imp-b.json'] },
    { id: 'fixture-closure-noc', regen: 'node gen-noc.mjs', artifacts: ['noc.json'] },
    { id: 'fixture-closure-chain', regen: 'node gen-chain-1.mjs --stage 1 && node gen-chain-2.mjs', artifacts: ['chain.json'] },
  ];
}

test('CLOSURE units - the specifier scan and chain split pin the lexical shapes they must cover', () => {
  const src = [
    "import { a } from './x.mjs';",                       // named import-from
    'import * as ns from "../y.mjs";',                    // namespace, double quotes
    'import {',                                           // multi-line named list — the `from` and quote are on different lines
    '  deep,',
    "} from './deep/z.mjs';",
    "import './side-effect.mjs';",                        // bare side-effect import
    "export { helper } from './exported.mjs';",           // export-from re-export
    "const lazy = import('./dynamic.mjs');",              // dynamic import — NOT a static import
    "import { readFileSync } from 'node:fs';",            // bare builtin — kept by the scan, resolved away later
  ].join('\n');
  const specs = staticImportSpecifiers(src);
  for (const want of ['./x.mjs', '../y.mjs', './deep/z.mjs', './side-effect.mjs', './exported.mjs']) {
    assert(specs.includes(want), `specifier scan must find ${want}, got ${JSON.stringify(specs)}`);
  }
  assert(!specs.includes('./dynamic.mjs'), `dynamic import must NOT be in a static closure, got ${JSON.stringify(specs)}`);
  assert(resolveImportSpecifierRel('node:fs', 'gen.mjs') === null, 'node: builtins are not repo files');
  assert(resolveImportSpecifierRel('some-package', 'gen.mjs') === null, 'bare packages are not repo files');
  // The measured codegen shape: gen-index.mjs EMITS `from './${id}.kernel.mjs'`
  // as template-literal OUTPUT TEXT. A lexical scan reads it like an import;
  // the placeholder specifier is runtime-resolved, so it is skipped — not a
  // key, not followed, and NEVER a closure-build failure for its entry.
  assert(resolveImportSpecifierRel('./${id}.kernel.mjs', 'chaingraph/kernels/gen-index.mjs') === null,
    'a template-placeholder specifier is runtime-resolved and must be skipped, not failed on');
  assert(resolveImportSpecifierRel('./a/b.mjs', 'scripts/gen.mjs') === 'scripts/a/b.mjs', 'relative resolution anchors at the importing script');
  assert(resolveImportSpecifierRel('../lib/counts.mjs', 'scripts/gen.mjs') === 'lib/counts.mjs', '.. pops the importing script\'s directory');
  assert(resolveImportSpecifierRel('../outside.mjs', 'gen.mjs') === null, 'a specifier escaping above repo root has no repo-relative key');
  assert(JSON.stringify(regenCommandScripts('node gen-chain-1.mjs --stage 1 && node gen-chain-2.mjs')) === JSON.stringify(['gen-chain-1.mjs', 'gen-chain-2.mjs']),
    `a chained command must yield EVERY sub-command's script, got ${JSON.stringify(regenCommandScripts('node gen-chain-1.mjs --stage 1 && node gen-chain-2.mjs'))}`);
  assert(JSON.stringify(regenCommandScripts('node gen-solo.mjs --write')) === JSON.stringify(['gen-solo.mjs']), 'an unchained command behaves exactly as before');
});

test('CLOSURE (f) - a change to a SHARED IMPORT selects every importer and not the non-importer', () => {
  const dir = makeClosureRepo();
  const base = headSha(dir);
  writeFileSync(join(dir, 'scripts/counts-fixture.mjs'), "export function deriveCounts() { return { n: 2 }; } // touched by the diff\n");
  commit(dir, 'touch shared import');
  const sel = selectCoveredByDiff({ repoPath: dir, baseRef: base, covered: closureCovered() });
  assert(sel.mode === 'subset', `a shared-import diff must scope, got mode=${sel.mode} (${sel.reason})`);
  assertSelects(sel, ['fixture-closure-imp-a', 'fixture-closure-imp-b'], 'shared import touched');
  assert(sel.skipped.includes('fixture-closure-noc') && sel.skipped.includes('fixture-closure-chain'),
    `the non-importer and the chained entry must stay skipped, got ${JSON.stringify(sel.skipped)}`);
});

test('CLOSURE (g) - a change to the SECOND script of a chained regen command selects its entry', () => {
  const dir = makeClosureRepo();
  const base = headSha(dir);
  writeFileSync(join(dir, 'gen-chain-2.mjs'), "// touched by the diff\nimport { writeFileSync } from 'node:fs';\nwriteFileSync('chain.json', '{\"stage\":2}\\n');\n");
  commit(dir, 'touch chained second script');
  const sel = selectCoveredByDiff({ repoPath: dir, baseRef: base, covered: closureCovered() });
  assertSelects(sel, ['fixture-closure-chain'], 'chained second script touched');
  assert(sel.skipped.length === 3, `the untouched entries must stay skipped, got ${JSON.stringify(sel.skipped)}`);
});

test('CLOSURE RED CONTROL (h) - the selection a closure-DROPPED implementation produces fails this file', () => {
  // Mirrors RED control (e): proves the (f) assertion is load-bearing. The
  // pre-fix implementation keyed each entry on primaryScriptPath alone; for
  // the (f) fixture that selection is EMPTY (the diff names no primary regen
  // script, no gate script and no declared artifact). If a future edit drops
  // the import closure from selectCoveredByDiff, test (f) fails through this
  // exact shape — assertSelects throws against the importers it must select.
  const broken = { mode: 'subset', reason: 'no regen/gate script, imported script, or declared artifact of these entries appears in the diff', selected: [], skipped: ['fixture-closure-imp-a', 'fixture-closure-imp-b', 'fixture-closure-noc', 'fixture-closure-chain'] };
  let threw = false;
  try { assertSelects(broken, ['fixture-closure-imp-a', 'fixture-closure-imp-b'], 'RED control'); } catch { threw = true; }
  assert(threw, 'assertSelects must FAIL when the selection drops the import closure - this file would go red');
});

test('CLOSURE (i) - an entry whose regen script source is unreadable FAILS OPEN and is selected', () => {
  // The regen command names a script whose source cannot be read (here: never
  // existed — the deleted-file case is the same read failure). The diff
  // touches only an unrelated file, so NO key of this entry appears in it —
  // the selection below is attributable to the fail-open rule alone. A
  // fail-CLOSED regression (skip on unreadable) turns this test red.
  const dir = makeClosureRepo();
  const base = headSha(dir);
  writeFileSync(join(dir, 'unrelated.txt'), 'still nothing any entry reads or declares\n');
  commit(dir, 'touch unrelated');
  const covered = [
    { id: 'fixture-closure-open', regen: 'node gen-missing.mjs', artifacts: ['open.json'] },
    { id: 'fixture-closure-fine', regen: 'node gen-noc.mjs', artifacts: ['noc.json'] },
  ];
  const sel = selectCoveredByDiff({ repoPath: dir, baseRef: base, covered });
  assertSelects(sel, ['fixture-closure-open'], 'unreadable regen script must fail OPEN');
  assert(sel.skipped.length === 1 && sel.skipped[0] === 'fixture-closure-fine',
    `the readable entry must still scope normally, got ${JSON.stringify(sel.skipped)}`);
});

// ── scratch-setup hardening (DERIVED-REGEN-LIVE-HARDEN-1) ────────────────────
// The three guards in withScratchWorktree: a bounded `git worktree add` that
// FAILS on timeout, a sweep of stale scratch worktrees by exact name + age, and
// a host-state line. Every real-git case runs against a FIXTURE repo, so the
// real repo's worktree list is never read or changed by this file.

const HOUR = 3_600_000;
const normWt = (p) => p.replace(/\\/g, '/').toLowerCase();

test('SCRATCH parse - porcelain worktree list yields paths and the locked flag', () => {
  const text = [
    'worktree C:/repo', 'HEAD abc', 'branch refs/heads/main', '',
    'worktree C:/Temp/derived-regen-live-AbC123', 'HEAD def', 'detached', 'locked', '',
    'worktree C:/Temp/derived-regen-live-XyZ789', 'HEAD 012', 'detached', 'locked reason here', '',
    'worktree C:/Temp/derived-regen-live-Qq1111', 'HEAD 345', 'detached', '',
  ].join('\n');
  const got = parseWorktreePorcelain(text);
  assert(got.length === 4, `4 entries expected, got ${got.length}`);
  assert(got[1].locked === true && got[2].locked === true, 'both `locked` forms must set locked');
  assert(got[0].locked === false && got[3].locked === false, 'unlocked entries stay unlocked');
});

test('SCRATCH select - only unlocked, exactly-named, old scratch directly under tmp is stale', () => {
  const tmp = tmpdir();
  const now = 100 * HOUR;
  const old = now - 10 * HOUR;
  const fresh = now - 1 * HOUR;
  const p = (name) => join(tmp, name);
  const ages = new Map([
    [p('derived-regen-live-OLD111'), old],
    [p('derived-regen-live-NEW222'), fresh],
    [p('derived-regen-live-LCK333'), old],
    [p('derived-regen-live-selftest-ABC444'), old],
    [p('derived-regen-live-UNK555'), null],
    [join(tmp, 'nested', 'derived-regen-live-NST666'), old],
    [p('my-own-worktree'), old],
  ]);
  const entries = [...ages.keys()].map((path) => ({ path, locked: path.endsWith('LCK333') }));
  const stale = staleScratchWorktrees({ entries, tmp, now, maxAgeMs: 6 * HOUR, ageOf: (x) => ages.get(x) });
  const names = stale.map((e) => e.path);
  assert(names.length === 1 && names[0].endsWith('derived-regen-live-OLD111'), `only OLD111 may be stale, got ${JSON.stringify(names)}`);
  // RED control: the same matrix with a bound longer than every age selects nothing.
  assert(staleScratchWorktrees({ entries, tmp, now, maxAgeMs: 1000 * HOUR, ageOf: (x) => ages.get(x) }).length === 0,
    'a bound longer than every age must select nothing');
  if (process.platform === 'win32') {
    // git prints forward slashes and may differ in drive-letter case from os.tmpdir().
    const gitStyle = tmp.replace(/\\/g, '/').toUpperCase() + '/derived-regen-live-OLD111';
    assert(staleScratchWorktrees({ entries: [{ path: gitStyle, locked: false }], tmp, now, maxAgeMs: 6 * HOUR, ageOf: () => old }).length === 1,
      'on Windows a forward-slash, case-different tmp path must still match');
  }
});

test('SCRATCH sweep - removes an OLD leftover scratch worktree and keeps a fresh one (real git, fixture repo)', () => {
  const repo = makeRepo();
  writeFileSync(join(repo, 'a.txt'), 'a\n');
  commit(repo, 'init');
  const oldWt = mkdtempSync(join(tmpdir(), 'derived-regen-live-'));
  const freshWt = mkdtempSync(join(tmpdir(), 'derived-regen-live-'));
  roots.push(oldWt, freshWt);
  // mkdtemp leaves an empty dir; `worktree add` accepts an empty existing dir.
  execSync(`git worktree add --detach "${oldWt}" HEAD`, { cwd: repo, ...GIT_EXEC_OPTS });
  execSync(`git worktree add --detach "${freshWt}" HEAD`, { cwd: repo, ...GIT_EXEC_OPTS });
  const tenHoursAgo = new Date(Date.now() - 10 * HOUR);
  utimesSync(join(oldWt, '.git'), tenHoursAgo, tenHoursAgo);
  const lines = [];
  // RED control first: a bound longer than the planted age removes nothing.
  const none = sweepStaleScratch({ repo, maxAgeMs: 100 * HOUR, log: (l) => lines.push(l) });
  assert(none.removed.length === 0, `a 100 h bound must remove nothing, removed ${JSON.stringify(none.removed)}`);
  const res = sweepStaleScratch({ repo, maxAgeMs: 6 * HOUR, log: (l) => lines.push(l) });
  assert(res.removed.length === 1 && res.failed.length === 0, `exactly one removal expected, got ${JSON.stringify({ removed: res.removed, failed: res.failed })}`);
  const left = normWt(execSync('git worktree list --porcelain', { cwd: repo, ...GIT_EXEC_OPTS }).toString('utf8'));
  assert(!left.includes(normWt(oldWt)), 'the old scratch worktree must no longer be registered');
  assert(left.includes(normWt(freshWt)), 'the fresh scratch worktree must stay registered');
  assert(lines.some((l) => l.includes('removed 1 of 1')), `the sweep must log what it removed, got ${JSON.stringify(lines)}`);
  execSync(`git worktree remove --force "${freshWt}"`, { cwd: repo, ...GIT_EXEC_OPTS });
});

test('SCRATCH setup GREEN - withScratchWorktree hands fn a checked-out tree and unregisters it after', () => {
  const repo = makeRepo();
  writeFileSync(join(repo, 'a.txt'), 'a\n');
  commit(repo, 'init');
  const lines = [];
  const seen = withScratchWorktree((dir) => existsSync(join(dir, 'a.txt')), { repo, log: (l) => lines.push(l) });
  assert(seen === true, 'fn must see the committed file in the scratch tree');
  const left = parseWorktreePorcelain(execSync('git worktree list --porcelain', { cwd: repo, ...GIT_EXEC_OPTS }).toString('utf8'));
  assert(left.length === 1, `only the main worktree may remain registered, got ${left.length}`);
  assert(lines.some((l) => l.startsWith('host state: free RAM')), `the host-state line must print before setup, got ${JSON.stringify(lines)}`);
});

test('SCRATCH LEAK (TEMP-DIR-LEAK-CLEANUP-1) - no scratch dir after a thrown fn; exit listeners are unregistered', () => {
  const repo = makeRepo();
  writeFileSync(join(repo, 'a.txt'), 'a\n');
  commit(repo, 'init');
  const baseExit = process.listeners('exit').length;
  const baseInt = process.listeners('SIGINT').length;
  let seenDir = null;
  let err = null;
  try {
    withScratchWorktree((dir) => { seenDir = dir; throw new Error('regen boom'); }, { repo, log: () => {} });
  } catch (e) { err = e; }
  assert(err && err.message === 'regen boom', 'the fn error must propagate unchanged');
  assert(seenDir && !existsSync(seenDir), `the scratch dir must be gone after a throw, ${seenDir} survived`);
  assert(process.listeners('exit').length === baseExit && process.listeners('SIGINT').length === baseInt, 'cleanup listeners must be unregistered');
  let okDir = null;
  withScratchWorktree((dir) => { okDir = dir; }, { repo, log: () => {} });
  assert(okDir && !existsSync(okDir), 'the scratch dir must be gone after a normal run');
});

test('SCRATCH setup RED - a hung `worktree add` FAILS within its bound as a host-state error, fn never runs', () => {
  const repo = makeRepo();
  writeFileSync(join(repo, 'a.txt'), 'a\n');
  commit(repo, 'init');
  let fnRan = false;
  let err = null;
  const t0 = Date.now();
  try {
    // The stand-in reaps itself after 20 s: on Windows a grandchild can outlive
    // execSync's kill (same reason as the --self-test hang fixture).
    withScratchWorktree(() => { fnRan = true; }, {
      repo,
      addTimeoutMs: 1500,
      addCommand: 'node -e "setTimeout(() => process.exit(0), 20000)"',
      log: () => {},
    });
  } catch (e) { err = e; }
  const wall = Date.now() - t0;
  assert(err instanceof ScratchSetupError, `a ScratchSetupError must be thrown, got ${err && err.constructor.name}: ${err && err.message}`);
  assert(/HOST-STATE/.test(err.message) && /exceeded 2 s/.test(err.message), `the message must name the bound and host state, got: ${err.message}`);
  assert(!fnRan, 'fn must never run when setup failed');
  assert(wall < 15_000, `the bound must cut the hang short, wall was ${wall} ms`);
});

test('SCRATCH setup RETRY - an instant non-timeout failure is retried ONCE, then FAILS naming both attempts', () => {
  const repo = makeRepo();
  writeFileSync(join(repo, 'a.txt'), 'a\n');
  commit(repo, 'init');
  const lines = [];
  let fnRan = false;
  let err = null;
  try {
    withScratchWorktree(() => { fnRan = true; }, {
      repo,
      retryDelayMs: 100,
      addCommand: 'node -e "process.exit(3)"',
      log: (l) => lines.push(l),
    });
  } catch (e) { err = e; }
  assert(err instanceof ScratchSetupError, `a ScratchSetupError must be thrown, got ${err && err.message}`);
  assert(/attempt 2 of 2/.test(err.message) && /exit 3/.test(err.message), `the final message must name attempt 2 and the exit status, got: ${err.message}`);
  assert(lines.some((l) => /attempt 1 of 2/.test(l) && /retrying setup once/.test(l)), `attempt 1 must log the retry, got ${JSON.stringify(lines)}`);
  assert(!fnRan, 'fn must never run when setup failed twice');
});

test('SCRATCH host line - flags RAM below the 4 GB gate and only then', () => {
  const low = hostStateLine({ freeBytes: 3.3 * 1024 ** 3, totalBytes: 16 * 1024 ** 3, scratchCount: 42, worktreeCount: 399 });
  const ok = hostStateLine({ freeBytes: 5.5 * 1024 ** 3, totalBytes: 16 * 1024 ** 3, scratchCount: 0, worktreeCount: 12 });
  assert(low.includes('BELOW the 4 GB gate') && low.includes('399') && low.includes('42'), `low line wrong: ${low}`);
  assert(!ok.includes('BELOW'), `a 5.5 GB line must not warn: ${ok}`);
});

console.log(`\ncheck-derived-regen-live.test.mjs: ${pass} passed, ${fail} failed`);
if (fail > 0) {
  console.log('\nFAILURES:');
  for (const f of failures) console.log(`  - ${f}`);
  process.exit(1);
}
