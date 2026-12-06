#!/usr/bin/env node
/**
 * scripts/check-node-complete.selftest.mjs — RED/memo controls for NODE-COMPLETENESS-GATE-1.
 *
 * NODE-COMPLETE-ONE-ASSEMBLY-SCAN-1 (2026-11-30): proves, on INJECTED check-shard-assembly
 * stdout (the __setAssemblyScanForTest seam in check-node-complete.mjs — no real estate-sized
 * subprocess, so this stays fast and deterministic), that the per-id classification inside
 * checkRegistration still fails closed and that the once-per-invocation assembly scan memo
 * (assemblyScanOnce) is REUSED across ids in the same invocation:
 *
 *   1. RED leak control — a seeded id listed in the "node shard(s) not yet in the assembled
 *      chaingraph.json" (NODE-REGISTRATION-GAP-1) section FAILs with the exact CLI detail.
 *   2. memo reuse ("spawns once") — a SECOND seeded id, listed in the SAME injected scan, also
 *      FAILs. Both ids are fully registered on the real estate, so a memo miss (a real re-exec)
 *      would have classified them "registered + assembled" and PASSed — a FAIL on the second id
 *      can only come from the memo. (A subprocess-free selftest cannot COUNT real spawns; the
 *      real-scan spawn evidence is the row's OLD-vs-NEW timing measurement.)
 *   3. failed:true control — an id mentioned NOWHERE in a FAILED run's stdout still FAILs
 *      ("check-shard-assembly.mjs itself failed to run cleanly: …"). Same stdout with
 *      failed:false PASSes the same id first, so the verdict flip is attributable to the flag.
 *   4. reset + section controls — resetting the seam to null makes the next call consult the
 *      (re-injected) scan again; PENDING-ASSEMBLE and PAGE_BLOCKED_WAIVER sections PASS with
 *      their exact CLI strings.
 *
 * Assertions target the `registration` axis ONLY: the other four axes are real-estate-dependent
 * (identity/url/page/fixtures of live nodes) and would let this selftest lie about the memo if
 * the estate moved. Seeded ids must be real node ids WITH shard files on disk — evaluateNode
 * short-circuits to `malformed` (never reaching checkRegistration) otherwise — so the guard
 * below fails loudly with a re-pin message rather than silently drifting.
 *
 * NOT wired into preflight.mjs GATES: GATE-SELFTEST-META-1 counts a pair only when it is a
 * live GATES entry, and preflight.mjs is outside this row's edit fence. Run standalone:
 *   node scripts/check-node-complete.selftest.mjs
 */
import { existsSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { evaluateNode, isHardFail, __setAssemblyScanForTest } from './check-node-complete.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const NODES_DIR = resolve(HERE, '..', 'chaingraph', 'graph', 'nodes');

// Real, fully-registered node ids on the estate at authoring time (origin/main b338d4321f).
const SEED = {
  leak1: '503-canton-tokenization-readiness-diagnostic',
  leak2: 'art-228-build-adverse-action-notice',
  unlisted: 'art-428-cyber-incident-clock',
  pending: 'art-618-naic-clo-rbc-factor-calculator',
  waived: 'sim-07-open-banking-consent-flow-stress',
};

const leaks = [
  'check-shard-assembly: 2 node shard(s) not yet in the assembled chaingraph.json:',
  `  - ${SEED.leak1}`,
  `  - ${SEED.leak2}`,
  'check-shard-assembly: exiting 0 (chain case advisory; node case clean or its BLOCKING switch is off).',
].join('\n');

const pendingScan = [
  'check-shard-assembly: PENDING-ASSEMBLE — 1 node shard(s) present on this branch but ABSENT from the base ref, so they are mid-flight shards awaiting ASSEMBLE-LAND, not a registration leak:',
  `  - ${SEED.pending}`,
  'check-shard-assembly: PENDING-ASSEMBLE is INFORMATIONAL, and it is not a pass for the shard itself — ASSEMBLE-LAND must still append the id(s) to chaingraph.meta.json order.nodes and re-run scripts/assemble-chaingraph.mjs. The moment such a shard reaches the base ref unregistered, this gate turns RED on it.',
  'check-shard-assembly: OK — all 780/781 node shard(s) (excluding 0 waived, 1 pending-assemble, 0 writer-blocked) and 24 chain shard(s) are present in the assembled chaingraph.json, every assembled node has a backing shard, and all 781 node shard(s) on disk validate against $defs.node in chaingraph/standard/openchain-graph-v0.4.schema.json.',
  'check-shard-assembly: exiting 0 (chain case advisory; node case clean or its BLOCKING switch is off).',
].join('\n');

const waivedScan = [
  'check-shard-assembly: 1 node shard(s) under an explicit PAGE_BLOCKED_WAIVER (see top of this file) — informational, not a failure:',
  `  - ${SEED.waived}`,
  'check-shard-assembly: OK — all 781/781 node shard(s) (excluding 1 waived, 0 pending-assemble, 0 writer-blocked) and 24 chain shard(s) are present in the assembled chaingraph.json, every assembled node has a backing shard, and all 781 node shard(s) on disk validate against $defs.node in chaingraph/standard/openchain-graph-v0.4.schema.json.',
  'check-shard-assembly: exiting 0 (chain case advisory; node case clean or its BLOCKING switch is off).',
].join('\n');

const EXACT = {
  leak: 'NODE-REGISTRATION-GAP-1 shape — shard present but not registered/assembled (check-shard-assembly.mjs).',
  clean: 'registered + assembled (absent from every unassembled/orphan/pending list in check-shard-assembly.mjs).',
  pending: 'PENDING-ASSEMBLE — new shard, not yet on origin/main; ASSEMBLE-LAND owns registration, not this row.',
  waived: 'explicit PAGE_BLOCKED_WAIVER entry (informational).',
  failedRun: (stdout) => `check-shard-assembly.mjs itself failed to run cleanly:\n${stdout}`,
};

let pass = 0;
let total = 0;
function assert(label, cond) {
  total += 1;
  if (cond) {
    pass += 1;
    console.log(`  ✓ ${label}`);
  } else {
    console.error(`  ✗ ${label}`);
  }
}

// Guards: seeded ids must be real shard files, or evaluateNode short-circuits to `malformed`.
for (const [role, id] of Object.entries(SEED)) {
  total += 1;
  if (existsSync(resolve(NODES_DIR, `${id}.json`))) {
    pass += 1;
  } else {
    console.error(`  ✗ seeded ${role} id ${id} has no chaingraph/graph/nodes/${id}.json — estate changed; re-pin SEED in this file.`);
  }
}

console.log('case 1+2 — RED leak control + same-invocation memo reuse (one injected scan, two seeded ids):');
__setAssemblyScanForTest({ stdout: leaks, failed: false });
{
  const r1 = evaluateNode(SEED.leak1).checks.registration;
  assert(`leaked seeded id ${SEED.leak1} FAILs`, r1.status === 'FAIL');
  assert(`leak detail byte-exact (NODE-REGISTRATION-GAP-1)`, r1.detail === EXACT.leak);
  assert('hard-fail per isHardFail(ratchetLegacy:false)', isHardFail(evaluateNode(SEED.leak1), { ratchetLegacy: false }) === true);
  const r2 = evaluateNode(SEED.leak2).checks.registration;
  assert(`second seeded id ${SEED.leak2} in the SAME invocation FAILs off the SAME memo (a memo miss would re-run the real scan and PASS it)`, r2.status === 'FAIL' && r2.detail === EXACT.leak);
  const r3 = evaluateNode(SEED.unlisted).checks.registration;
  assert(`unlisted id ${SEED.unlisted} PASSes the same failed:false scan (EOF "registered + assembled" path)`, r3.status === 'PASS' && r3.detail === EXACT.clean);
}

console.log('case 3 — failed:true control (same stdout, only the flag flips):');
__setAssemblyScanForTest(null);
__setAssemblyScanForTest({ stdout: leaks, failed: true });
{
  const r = evaluateNode(SEED.unlisted).checks.registration;
  assert(`unlisted id ${SEED.unlisted} FAILs when the scan failed:true`, r.status === 'FAIL');
  assert('failed-run detail byte-exact', r.detail === EXACT.failedRun(leaks));
}

console.log('case 4 — reset seam + PENDING-ASSEMBLE / PAGE_BLOCKED_WAIVER section controls:');
__setAssemblyScanForTest(null);
__setAssemblyScanForTest({ stdout: pendingScan, failed: false });
{
  const r = evaluateNode(SEED.pending).checks.registration;
  assert(`PENDING-ASSEMBLE id ${SEED.pending} PASSes after a null reset (memo forgotten, seam re-consulted)`, r.status === 'PASS');
  assert('pending detail byte-exact', r.detail === EXACT.pending);
}
__setAssemblyScanForTest({ stdout: waivedScan, failed: false });
{
  const r = evaluateNode(SEED.waived).checks.registration;
  assert(`waived id ${SEED.waived} PASSes`, r.status === 'PASS');
  assert('waiver detail byte-exact', r.detail === EXACT.waived);
}

// Hygiene: leave the seam forgotten so importers start clean.
__setAssemblyScanForTest(null);

console.log(`\ncheck-node-complete.selftest: ${pass} of ${total} assertions pass.`);
process.exit(pass === total ? 0 : 1);
