#!/usr/bin/env node
// check-reseal-batch.test.mjs — controls for the §18 re-seal batch acceptance gate and the batch builder's
// text surgery (RISC0-310-R5-BATCH-ROUTE-1). Uses only frozen in-repo snapshots (scripts/fixtures/reseal-batch/):
// the art-313 LEGACY shard, its standalone fixture, its kernel and the real risc0 3.1.0 re-seal receipt
// (compute-proof-310, R4), plus the art-123/art-189 shard snapshots for the closing-bracket style round-trips.
// The snapshots are byte-exact copies of origin/main state at freeze time (RISC0-310-R5-CENSUS-EXPORT-1): a
// re-seal batch may rewrite the LIVE art-313 shard + fixture and must not move any control here. The same-bytes
// cases run the REAL verifier and the REAL sandbox recompute; the catch-up cases stub only the seal verdict (no
// catch-up 3.1.0 receipt is in the repo) and keep the real digest + recompute, so C1-C4 are exercised for real.
//
// Negative controls (each must go RED on the named rule): one journal byte changed in a same-bytes receipt (S2),
// a catch-up output that matches no fixtures vector (C4), two risc0 entries (S3), a legacy/unchanged seal (S3+S4),
// a fixture that differs from the shard (S5), a changed field outside the receipt (S5), a changed kernel digest
// record (S3), a stale digest record (C2), a quarantined node (C4), a batch carrying the quarantine, a baseline or
// a ceiling move (PURITY).
// First proof (RISC0-310-R5-FIRSTPROOF-GATE-1): one seal byte flipped (F3), an output matching no fixtures vector
// (F4), two risc0 entries (F2), a kernel digest other than the source (F1), shape moves outside the allowed
// bookkeeping (F5), and a standalone fixture deleted with its shard unchanged (D2, fixture-only branch).
// Base-tree fixture sync (RISC0-310-R5-FIXTURE-SYNC-LEG-1, the hidden #3398 class): a base standalone fixture
// carrying an older journal than the base shard receipt, with the batch syncing it (S6), the same on a catch-up
// node (C6), a base fixture on a never-proved shard under a first proof (F6), and a base fixture equal to the
// base shard receipt re-sealed by the batch (GREEN S6).

import { readFileSync, existsSync, readdirSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { resolve, dirname, join } from 'node:path';
import { tmpdir } from 'node:os';
import { fileURLToPath } from 'node:url';
import { evaluateNode, inScope, firstProofScope, fixtureOnlyCheck, batchPurity, jcs, censusReceipts, classifyReceipt } from './check-reseal-batch.mjs';
import {
  planNode, spliceShardText, spliceFixtureText, topLevelValueSpan, restyle,
  replaceTopLevel, removeTopLevelKey, appendTopLevelKey, planFirstProof, spliceFirstProofText,
} from './build-reseal-batch.mjs';
import { sourceDigest } from '../chaingraph/kernels/_buildid.mjs';
import { verifySealReport, CURRENT_IMAGE_IDS } from '../chaingraph/kernels/_computeproof.mjs';
import { recomputeJournalOutput } from './recompute-lib.mjs';

const REPO = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const ID = 'art-313-traiga-exposure-assessor';
// FROZEN snapshots of origin/main state at freeze time: the controls must not depend on the LIVE art-313 shard,
// standalone fixture or kernel — a re-seal batch (or a kernel-lane re-prove) may rewrite all three.
const SNAP = resolve(REPO, 'scripts/fixtures/reseal-batch');
const shardText = readFileSync(resolve(SNAP, 'art-313-legacy.shard.json'), 'utf8');
const fixText = readFileSync(resolve(SNAP, 'art-313-legacy.fixture.json'), 'utf8');
const r310 = JSON.parse(readFileSync(resolve(SNAP, 'art-313-reseal-310.json'), 'utf8'));
const kernelSrc = readFileSync(resolve(SNAP, 'art-313-legacy.kernel.mjs'), 'utf8');
const base = JSON.parse(shardText);
const clone = (o) => JSON.parse(JSON.stringify(o));
const rec = {
  node: ID, class: 'same', compute_proof: r310,
  compute_images_risc0: { system: 'risc0', image_id: r310.imageId, valid_from: '2026-11-27' },
  replaces_risc0: base.compute_images.filter((e) => e.system === 'risc0'),
};
const realDeps = {
  sourceDigest, verifySealReport, currentIds: CURRENT_IMAGE_IDS,
  recompute: (id, cp) => recomputeJournalOutput({ tool_id: id, compute_proof: cp }),
};
const stubSeal = { ...realDeps, verifySealReport: () => 'current' };

let fails = 0;
const check = (name, cond, extra = '') => { console.log(`${cond ? 'ok  ' : 'FAIL'} ${name}${!cond && extra ? ` — ${extra}` : ''}`); if (!cond) fails++; };
const rules = (r) => [...new Set(r.failures.map((f) => f.rule))].sort();
const has = (r, rule) => r.failures.some((f) => f.rule === rule || f.rule.endsWith(`/${rule}`));

// ── builder text surgery on the real shard + fixture ─────────────────────────────────────────────────────
const plan = planNode(base, rec);
const headText = spliceShardText(shardText, plan);
const head = JSON.parse(headText);
const fixHeadText = spliceFixtureText(fixText, plan.headCp);
const fixHead = JSON.parse(fixHeadText);
check('planNode: store record matches this tree (not stale)', plan.staleStore === false);
check('splice: shard compute_proof is the 3.1.0 receipt (JCS)', JSON.stringify(head.compute_proof) === JSON.stringify(plan.headCp));
check('splice: exactly one risc0 compute_images entry, naming the new id', head.compute_images.filter((e) => e.system === 'risc0').length === 1 && head.compute_images.find((e) => e.system === 'risc0').image_id === r310.imageId);
const changedLines = (a, b) => { const x = a.split('\n'); const y = b.split('\n'); return x.length === y.length ? x.filter((l, i) => l !== y[i]).length : -1; };
check('splice: shard keeps its formatting (same line count, only receipt lines differ)', changedLines(shardText, headText) >= 1 && changedLines(shardText, headText) <= 3, `changed=${changedLines(shardText, headText)}`);
check('splice: fixture keeps its formatting (same line count)', changedLines(fixText, fixHeadText) >= 1);
const twoR0 = { ...base, compute_images: [...base.compute_images, { system: 'risc0', image_id: 'sha256:' + 'ab'.repeat(32), valid_from: '2026-01-01' }] };
const p2 = planNode(twoR0, { ...rec, replaces_risc0: twoR0.compute_images.filter((e) => e.system === 'risc0') });
check('planNode: two old risc0 entries are REPLACED by one (art-649 shape)', p2.headImages.filter((e) => e.system === 'risc0').length === 1 && p2.removedRisc0 === 2);
check('planNode: a store record describing other risc0 entries is stale', planNode(twoR0, rec).staleStore === true);
check('topLevelValueSpan ignores a nested key of the same name', topLevelValueSpan('{"a":{"seal":1},"seal":2}', 'seal').join() === '23,24');
let threw = false; try { restyle('{ "a":1 }', { a: 1 }, { a: 2 }, ''); } catch { threw = true; }
check('restyle refuses a formatting it cannot reproduce', threw);

// ── closing-bracket prefix style (RISC0-310-R5-BUILDER-SERIAL-1) ─────────────────────────────────────────────
// art-123..134, 189, 190, 195..197: a 2-space value whose continuation lines indent from the closing bracket's
// column, not the key's line. Each case round-trips (old -> old must equal the original bytes) before any splice.
const cbText = '{\n      "compute_proof": {\n    "a": 1,\n    "b": [\n      2\n    ]\n  }\n}';
const cbSpan = topLevelValueSpan(cbText, 'compute_proof');
const cbOld = cbText.slice(cbSpan[0], cbSpan[1]);
check('closing-prefix style: old value round-trips byte for byte', restyle(cbOld, JSON.parse(cbOld), JSON.parse(cbOld), '      ') === cbOld);
const cbNew = replaceTopLevel(cbText, 'compute_proof', { a: 9, b: [2] });
check('closing-prefix style: splice rewrites only the changed line', cbNew === cbText.replace('"a": 1', '"a": 9'), JSON.stringify(cbNew));
threw = false; try { restyle('{\n      "a": 1\n   }', { a: 1 }, { a: 2 }, '  '); } catch { threw = true; }
check('closing-prefix style: a closing prefix that still does not reproduce the body is refused', threw);
check('closing-prefix style: key-prefix match keeps the original rule (same output)', restyle('{\n    "a": 1\n  }', { a: 1 }, { a: 2 }, '  ') === '{\n    "a": 2\n  }');
for (const [nid, snap] of [
  ['art-123-c2pa-manifest-validator', 'art-123-legacy.shard.json'],
  ['art-189-markdown-document-converter', 'art-189-legacy.shard.json'],
]) {
  const t = readFileSync(resolve(SNAP, snap), 'utf8');
  const cp = JSON.parse(t).compute_proof;
  check(`closing-prefix style: frozen ${nid} shard round-trips (compute_proof + compute_images)`, replaceTopLevel(replaceTopLevel(t, 'compute_proof', cp), 'compute_images', JSON.parse(t).compute_images) === t);
}

// ── gate: same-bytes, real verifier ──────────────────────────────────────────────────────────────────────
const input = (o = {}) => ({ id: ID, base, head, kernelSrc, fixtureBase: JSON.parse(fixText), fixtureHead: fixHead, quarantined: false, privateInput: false, ...o });
const ok = await evaluateNode(input(), realDeps);
check('GREEN same-bytes: real 3.1.0 re-seal passes S1-S5', ok.klass === 'same-bytes' && !ok.failures.length, JSON.stringify(ok.failures));
check('GREEN verdict line names the class and seal=current', /^PASS art-313.*\[same-bytes\] seal=current/.test(ok.verdict), ok.verdict);
check('inScope: re-sealed shard with unchanged kernel is in scope', inScope({ base, head, kernelChanged: false }));
check('inScope: kernel changed in the diff is out of scope (kernel lane)', !inScope({ base, head, kernelChanged: true }));
check('inScope: new node (no base receipt) is out of scope', !inScope({ base: { ...base, compute_proof: undefined }, head, kernelChanged: false }));

// NEGATIVE: one journal byte changed (S2)
const h2 = clone(head); h2.compute_proof.journal.output.cure_window_days = 61;
const f2 = clone(h2.compute_proof);
const s2 = await evaluateNode(input({ head: h2, fixtureHead: f2 }), realDeps);
check('RED S2: same-bytes receipt with one journal byte changed', s2.klass === 'same-bytes' && has(s2, 'S2'), JSON.stringify(rules(s2)));
check('RED S2 also fails the real seal (S4)', has(s2, 'S4'));

// NEGATIVE: two risc0 entries (S3)
const h3 = clone(head); h3.compute_images.push(clone(rec.replaces_risc0[0]));
const s3 = await evaluateNode(input({ head: h3 }), realDeps);
check('RED S3: shard with two risc0 entries', has(s3, 'S3') && s3.failures.some((f) => /2 risc0 entries/.test(f.msg)), JSON.stringify(s3.failures));

// NEGATIVE: legacy receipt left in place (imageId unchanged)
const h4 = clone(base); h4.compute_proof.seal = base.compute_proof.seal.replace(/^./, (c) => (c === 'A' ? 'B' : 'A'));
const s4 = await evaluateNode(input({ head: h4, fixtureHead: null, fixtureBase: null }), realDeps);
check('RED S3+S4: unchanged legacy image id, tampered seal', has(s4, 'S3') && has(s4, 'S4'), JSON.stringify(rules(s4)));

// NEGATIVE: fixture differs (S5), fixture deleted (S5), field outside receipt (S5), digest record moved (S3)
check('RED S5: fixture not equal to head.compute_proof', has(await evaluateNode(input({ fixtureHead: JSON.parse(fixText) }), realDeps), 'S5'));
check('RED S5: fixture deleted', has(await evaluateNode(input({ fixtureHead: null }), realDeps), 'S5'));
const h5 = clone(head); h5.compute_proof_ready = 'deferred';
check('RED S5: compute_proof_ready flipped inside a batch', has(await evaluateNode(input({ head: h5 }), realDeps), 'S5'));
const h6 = clone(head); h6.compute_images.find((e) => e.system === 'sha256-source').valid_from = '2026-11-28';
check('RED S3: sha256-source record changed', has(await evaluateNode(input({ head: h6 }), realDeps), 'S3'));
const h7 = clone(head); h7.compute_proof.imageId = 'sha256:' + '00'.repeat(32); h7.compute_images.find((e) => e.system === 'risc0').image_id = h7.compute_proof.imageId;
check('RED S3: image id outside the 3.1.0 set', has(await evaluateNode(input({ head: h7, fixtureHead: clone(h7.compute_proof) }), realDeps), 'S3'));

// ── gate: catch-up (seal verdict stubbed; digest + recompute real) ───────────────────────────────────────
const digest = await sourceDigest(kernelSrc);
const staleBase = clone(base); staleBase.compute_proof.journal.kernel_digest = 'sha256:' + '11'.repeat(32);
const cuHead = clone(head); // journal names today's digest, output reproduces from fixtures vector
const cuIn = (o = {}) => input({ base: staleBase, head: cuHead, fixtureBase: null, fixtureHead: null, ...o });
const cu = await evaluateNode(cuIn(), stubSeal);
check('GREEN catch-up: digest moved, output reproduces in the sandbox (C1-C5)', cu.klass === 'catch-up' && !cu.failures.length, JSON.stringify(cu.failures));
check('GREEN catch-up verdict names the reproducing vector', /recompute matches vector/.test(cu.verdict), cu.verdict);
const cuBad = clone(cuHead); cuBad.compute_proof.journal.output.penalty_per_violation_usd = 1;
const c4 = await evaluateNode(cuIn({ head: cuBad }), stubSeal);
check('RED C4: catch-up output matches no fixtures vector', c4.klass === 'catch-up' && rules(c4).join() === 'C4', JSON.stringify(rules(c4)));
const cuWrongDigest = clone(cuHead); cuWrongDigest.compute_proof.journal.kernel_digest = 'sha256:' + '22'.repeat(32);
check('RED C1: head journal digest is not today\'s kernel', has(await evaluateNode(cuIn({ head: cuWrongDigest }), stubSeal), 'C1'));
const staleRec = (s) => { const c = clone(s); c.compute_images.find((e) => e.system === 'sha256-source').image_id = 'sha256:' + '33'.repeat(32); return c; };
check('RED C2: stale sha256-source record (art-02/08/99/qfa-02 shape)', has(await evaluateNode(cuIn({ base: staleRec(staleBase), head: staleRec(cuHead) }), stubSeal), 'C2'));
const cuVer = clone(cuHead); cuVer.compute_proof.journal.chaingraph_version = '0.5.0';
check('RED C3: chaingraph_version moved', has(await evaluateNode(cuIn({ head: cuVer }), stubSeal), 'C3'));
check('RED C4: quarantined node is never batched', has(await evaluateNode(cuIn({ quarantined: true }), stubSeal), 'C4'));
const priv = await evaluateNode(cuIn({ head: cuBad, privateInput: true }), stubSeal);
check('§25 private input: no recompute, verdict says seal + image id only', !priv.failures.length && /seal \+ image id only/.test(priv.verdict), priv.verdict);
check('catch-up with the real seal over a moved journal fails S4 (no stub)', has(await evaluateNode(cuIn({ head: cuBad }), realDeps), 'S4'));
check('sanity: the digest the controls use is the real one', cuHead.compute_proof.journal.kernel_digest === digest);

// ── gate: first proof (RISC0-310-R5-FIRSTPROOF-GATE-1), real verifier + real recompute ──────────────────
// The base is the real art-313 shard turned into a deferred, never-proved shard by the builder's own text surgery
// (no compute_proof, no risc0 entry, compute_proof_ready 'deferred', a deferred_reason). The head is the builder's
// first-proof splice of the real risc0 3.1.0 receipt onto it, so the receipt, seal and recompute are all genuine.
const fpBaseText = appendTopLevelKey(appendTopLevelKey(
  replaceTopLevel(removeTopLevelKey(shardText, 'compute_proof'), 'compute_images', base.compute_images.filter((e) => e.system !== 'risc0')),
  'compute_proof_ready', 'deferred'), 'deferred_reason', 'never proved (test control)');
const fpBase = JSON.parse(fpBaseText);
check('surgery: deferred base has no compute_proof and no risc0 entry', !fpBase.compute_proof && !fpBase.compute_images.some((e) => e.system === 'risc0') && fpBase.compute_proof_ready === 'deferred');
const fpRec = { node: ID, class: 'firstproof', compute_proof: r310, compute_images_risc0: rec.compute_images_risc0, replaces_risc0: [] };
const fpPlan = planFirstProof(fpBase, fpRec);
const fpHeadText = spliceFirstProofText(fpBaseText, fpPlan);
const fpHead = JSON.parse(fpHeadText);
check('splice: first proof adds compute_proof, one risc0 entry, ready, drops deferred_reason', jcs(fpHead.compute_proof) === jcs(r310) && fpHead.compute_images.filter((e) => e.system === 'risc0').length === 1 && fpHead.compute_proof_ready === 'ready' && !('deferred_reason' in fpHead));
let fpThrew = false; try { planFirstProof(base, fpRec); } catch { fpThrew = true; }
check('planFirstProof refuses a shard that already has a receipt', fpThrew);
const fpIn = (o = {}) => ({ id: ID, base: fpBase, head: fpHead, kernelSrc, fixtureBase: null, fixtureHead: null, quarantined: false, privateInput: false, ...o });
check('firstProofScope: deferred base + receipted head, kernel unchanged', firstProofScope({ base: fpBase, head: fpHead, kernelChanged: false }));
check('firstProofScope: kernel changed in the same diff stays out (kernel lane)', !firstProofScope({ base: fpBase, head: fpHead, kernelChanged: true }));
check('firstProofScope: brand-new node (no base shard) stays out', !firstProofScope({ base: null, head: fpHead, kernelChanged: false }));
check('firstProofScope: a re-seal is not a first proof', !firstProofScope({ base, head, kernelChanged: false }));
const fp = await evaluateNode(fpIn(), realDeps);
check('GREEN first-proof: real 3.1.0 receipt on a deferred shard passes F1-F5', fp.klass === 'first-proof' && !fp.failures.length, JSON.stringify(fp.failures));
check('GREEN first-proof verdict names the class, seal=current and the vector', /^PASS art-313.*\[first-proof\] seal=current · recompute matches vector/.test(fp.verdict), fp.verdict);
check('GREEN first-proof with an equal standalone fixture', !(await evaluateNode(fpIn({ fixtureHead: clone(r310) }), realDeps)).failures.length);

// NEGATIVE F3: one seal byte flipped (real verifier)
const fpSeal = clone(fpHead); fpSeal.compute_proof.seal = fpSeal.compute_proof.seal.replace(/^./, (c) => (c === 'A' ? 'B' : 'A'));
const f3 = await evaluateNode(fpIn({ head: fpSeal }), realDeps);
check('RED F3: first-proof receipt with one seal byte flipped', rules(f3).join() === 'F3', JSON.stringify(rules(f3)));
// NEGATIVE F4: output matches no fixtures vector (seal stubbed so only F4 can fire)
const fpOut = clone(fpHead); fpOut.compute_proof.journal.output.penalty_per_violation_usd = 1;
const f4 = await evaluateNode(fpIn({ head: fpOut }), stubSeal);
check('RED F4: first-proof output matches no fixtures vector', rules(f4).join() === 'F4', JSON.stringify(rules(f4)));
check('RED F4: first proof of a quarantined node', has(await evaluateNode(fpIn({ quarantined: true }), realDeps), 'F4'));
const fpPriv = await evaluateNode(fpIn({ head: fpOut, privateInput: true }), stubSeal);
check('§25 first proof: no recompute, verdict says seal + image id only', !fpPriv.failures.length && /seal \+ image id only/.test(fpPriv.verdict), fpPriv.verdict);
// NEGATIVE F2: two risc0 entries; image id outside the 3.1.0 set
const fpTwo = clone(fpHead); fpTwo.compute_images.push(clone(base.compute_images.find((e) => e.system === 'risc0')));
const f2a = await evaluateNode(fpIn({ head: fpTwo }), realDeps);
check('RED F2: first proof with two risc0 entries', rules(f2a).join() === 'F2' && f2a.failures.some((f) => /2 risc0 entries/.test(f.msg)), JSON.stringify(f2a.failures));
const fpOld = clone(fpHead); fpOld.compute_proof.imageId = 'sha256:' + '00'.repeat(32); fpOld.compute_images.find((e) => e.system === 'risc0').image_id = fpOld.compute_proof.imageId;
check('RED F2: first-proof image id outside the 3.1.0 set', has(await evaluateNode(fpIn({ head: fpOld }), stubSeal), 'F2'));
// NEGATIVE F1: journal names a kernel digest other than the source; stale sha256-source record
const fpDig = clone(fpHead); fpDig.compute_proof.journal.kernel_digest = 'sha256:' + '22'.repeat(32);
const f1 = await evaluateNode(fpIn({ head: fpDig }), stubSeal);
check('RED F1: first proof naming a kernel digest other than the source', has(f1, 'F1') && !has(f1, 'F2') && !has(f1, 'F5'), JSON.stringify(rules(f1)));
check('RED F1: stale sha256-source record on a first proof', has(await evaluateNode(fpIn({ base: staleRec(fpBase), head: staleRec(fpHead) }), stubSeal), 'F1'));
// NEGATIVE F5: shape
const fpField = clone(fpHead); fpField.mcp_name = 'renamed_tool';
check('RED F5: a field outside the receipt changed in a first proof', has(await evaluateNode(fpIn({ head: fpField }), realDeps), 'F5'));
const fpReady = clone(fpHead); fpReady.compute_proof_ready = 'deferred-again';
check('RED F5: compute_proof_ready moved anywhere but deferred -> ready/absent', has(await evaluateNode(fpIn({ head: fpReady }), realDeps), 'F5'));
const fpNoReady = clone(fpHead); delete fpNoReady.compute_proof_ready;
check('GREEN F5: compute_proof_ready dropped on a first proof is allowed', !(await evaluateNode(fpIn({ head: fpNoReady }), realDeps)).failures.length);
const fpCyc = clone(fpHead); fpCyc.cycle_preflight = 'exec-only runq-cpu, MAX over all fixture vectors (test control)';
check('GREEN F5: cycle_preflight added by the prover is allowed (#3127 shape)', !(await evaluateNode(fpIn({ head: fpCyc }), realDeps)).failures.length);
const fpCycDrop = clone(fpHead); delete fpCycDrop.cycle_preflight;
check('RED F5: cycle_preflight dropped on a first proof', has(await evaluateNode(fpIn({ base: { ...fpBase, cycle_preflight: 'x' }, head: fpCycDrop }), realDeps), 'F5'));
const fpReason = clone(fpHead); fpReason.deferred_reason = 'edited';
check('RED F5: deferred_reason edited instead of dropped', has(await evaluateNode(fpIn({ head: fpReason }), realDeps), 'F5'));
const fpSrc = clone(fpHead); fpSrc.compute_images.find((e) => e.system === 'sha256-source').valid_from = '2026-11-28';
check('RED F5: sha256-source record changed in a first proof', has(await evaluateNode(fpIn({ head: fpSrc }), realDeps), 'F5'));
check('RED F5: first-proof standalone fixture differs from head.compute_proof', has(await evaluateNode(fpIn({ fixtureHead: JSON.parse(fixText) }), realDeps), 'F5'));
check('RED F5: first-proof standalone fixture deleted', has(await evaluateNode(fpIn({ fixtureBase: clone(r310) }), realDeps), 'F5'));

// D2: a standalone fixture deleted while its shard is unchanged (fixture-only branch)
const d2 = fixtureOnlyCheck({ id: ID, fixtureBase: JSON.parse(fixText), fixtureHead: null, headShard: base });
check('RED D2: standalone fixture deleted with its shard unchanged', d2.length === 1 && d2[0].rule === 'S5' && /was deleted/.test(d2[0].msg), JSON.stringify(d2));
check('fixture-only: an unchanged-equal fixture passes', fixtureOnlyCheck({ id: ID, fixtureBase: JSON.parse(fixText), fixtureHead: JSON.parse(fixText), headShard: base }).length === 0);
check('fixture-only: a divergent fixture still fails S5', fixtureOnlyCheck({ id: ID, fixtureBase: JSON.parse(fixText), fixtureHead: clone(r310), headShard: base }).length === 1);

// ── S6/C6/F6: base-tree fixture sync (RISC0-310-R5-FIXTURE-SYNC-LEG-1, the hidden #3398 class) ───────────
// The BASE tree must not already carry the divergence: a standalone fixture present at BASE that differs from
// the BASE shard's compute_proof means the batch rewrites the fixture's published id unannounced (batch 05, #3400,
// rode an art-293 fixture-journal change as [same-bytes]). The fixture change belongs in its own PR.
const olderFix = clone(base.compute_proof); olderFix.journal.kernel_digest = 'sha256:' + 'aa'.repeat(32);
const s6red = await evaluateNode(input({ fixtureBase: olderFix }), realDeps);
check('RED S6: base fixture carries an older journal than the base shard; the batch syncs it', rules(s6red).join() === 'S6', JSON.stringify(rules(s6red)));
check('RED S6: message names both journal kernel_digests and the own-PR pattern', s6red.failures.some((f) => /journal kernel_digest sha256:aaaaaaaa/.test(f.msg) && /journal kernel_digest sha256:46ddb72f/.test(f.msg) && /fixture-sync: land it in its own PR/.test(f.msg)), JSON.stringify(s6red.failures));
check('GREEN S6: base fixture equals the base shard receipt; the batch re-seals both', !(await evaluateNode(input(), realDeps)).failures.some((f) => f.rule === 'S6'));
const olderCuFix = clone(staleBase.compute_proof); olderCuFix.journal.kernel_digest = 'sha256:' + 'bb'.repeat(32);
const c6red = await evaluateNode(cuIn({ fixtureBase: olderCuFix, fixtureHead: clone(cuHead.compute_proof) }), stubSeal);
check('RED C6: catch-up base fixture out of sync with the base shard receipt', rules(c6red).join() === 'C6', JSON.stringify(rules(c6red)));
check('S6: a node whose base fixture is absent is unaffected', !(await evaluateNode(input({ fixtureBase: null, fixtureHead: null }), realDeps)).failures.some((f) => f.rule === 'S6') && !(await evaluateNode(cuIn(), stubSeal)).failures.some((f) => f.rule === 'C6'));
const olderFpFix = clone(r310); olderFpFix.journal.kernel_digest = 'sha256:' + 'cc'.repeat(32);
const f6red = await evaluateNode(fpIn({ fixtureBase: olderFpFix, fixtureHead: clone(fpHead.compute_proof) }), realDeps);
check('RED F6: first proof over a base fixture that differs from the (absent) base receipt', rules(f6red).join() === 'F6', JSON.stringify(rules(f6red)));

// Optional positive control from a re-seal store (read only): `--store <dir>` holding <id>.receipt.json records.
// CI passes no store and reports a skip.
const storeIdx = process.argv.indexOf('--store');
const STORE_REC = storeIdx > 0 ? resolve(process.argv[storeIdx + 1], `${ID}.receipt.json`) : null;
if (STORE_REC && existsSync(STORE_REC)) {
  const sr = JSON.parse(readFileSync(STORE_REC, 'utf8'));
  const sPlan = planFirstProof(fpBase, { ...sr, replaces_risc0: [] });
  const sHead = JSON.parse(spliceFirstProofText(fpBaseText, sPlan));
  const sRes = await evaluateNode(fpIn({ head: sHead }), realDeps);
  check('GREEN store-mirror record (verifier store, read only) passes F1-F5 as a first proof', !sRes.failures.length, JSON.stringify(sRes.failures));
  console.log(`     ${sRes.verdict}`);
} else console.log(`skip store positive: ${STORE_REC ? `${STORE_REC} not found` : 'no --store given'}`);

// ── census (RISC0-310-R5-CENSUS-EXPORT-1): read-only {id, imageId, class} per shard ──────────────────────
{
  const cenRoot = mkdtempSync(join(tmpdir(), 'reseal-census-'));
  try {
    const kText = 'export const CENSUS_FIXTURE_KERNEL = 1;\n';
    const kDigest = await sourceDigest(kText);
    mkdirSync(resolve(cenRoot, 'chaingraph', 'graph', 'nodes'), { recursive: true });
    mkdirSync(resolve(cenRoot, 'chaingraph', 'kernels'), { recursive: true });
    const shard = (id, body) => writeFileSync(resolve(cenRoot, 'chaingraph', 'graph', 'nodes', `${id}.json`), body);
    const kernel = (id) => writeFileSync(resolve(cenRoot, 'chaingraph', 'kernels', `${id}.kernel.mjs`), kText);
    const proof = (imageId, digest) => ({ imageId, journal: { kernel_digest: digest } });
    kernel('zz-census-same');
    shard('zz-census-same', JSON.stringify({ compute_proof: proof('sha256:' + 'aa'.repeat(32), kDigest) }));
    kernel('zz-census-catchup');
    shard('zz-census-catchup', JSON.stringify({ compute_proof: proof('sha256:' + 'bb'.repeat(32), 'sha256:' + '00'.repeat(32)) }));
    shard('zz-census-noproof', JSON.stringify({ mcp_name: 'zz-census-noproof' }));
    shard('zz-census-nokernel', JSON.stringify({ compute_proof: proof('sha256:' + 'cc'.repeat(32), kDigest) }));
    const cen = await censusReceipts({ root: cenRoot });
    const byId = Object.fromEntries(cen.map((r) => [r.id, r]));
    check('census: same-bytes shard classed by the shared CLASS rule', byId['zz-census-same']?.class === 'same-bytes' && byId['zz-census-same']?.imageId === 'sha256:' + 'aa'.repeat(32), JSON.stringify(byId['zz-census-same']));
    check('census: catch-up shard when the journal names another kernel', byId['zz-census-catchup']?.class === 'catch-up', JSON.stringify(byId['zz-census-catchup']));
    check('census: no compute_proof => none with a reason', byId['zz-census-noproof']?.class === 'none' && typeof byId['zz-census-noproof']?.reason === 'string' && byId['zz-census-noproof']?.imageId === null, JSON.stringify(byId['zz-census-noproof']));
    check('census: missing kernel file => none with a reason (fail closed)', byId['zz-census-nokernel']?.class === 'none' && /kernel/.test(byId['zz-census-nokernel']?.reason ?? ''), JSON.stringify(byId['zz-census-nokernel']));
    check('census: receipted entries carry exactly id/imageId/class; none adds reason', JSON.stringify(Object.keys(byId['zz-census-same']).sort()) === JSON.stringify(['class', 'id', 'imageId']) && JSON.stringify(Object.keys(byId['zz-census-nokernel']).sort()) === JSON.stringify(['class', 'id', 'imageId', 'reason']));
    check('census: sorted by id', JSON.stringify(cen.map((r) => r.id)) === JSON.stringify([...cen.map((r) => r.id)].sort()));
    check('census: classifyReceipt is the one CLASS rule the gate uses', classifyReceipt(kDigest, kDigest).klass === 'same-bytes' && classifyReceipt('sha256:' + '00'.repeat(32), kDigest).klass === 'catch-up' && classifyReceipt(kDigest, null).klass === 'catch-up' && classifyReceipt(kDigest, kDigest).sameBytes === true);
  } finally { rmSync(cenRoot, { recursive: true, force: true }); }

  // Real tree: the census must cover every shard exactly once, classed, sorted, read-only.
  const real = await censusReceipts();
  const kc = {};
  for (const r of real) kc[r.class] = (kc[r.class] ?? 0) + 1;
  const shardTotal = readdirSync(resolve(REPO, 'chaingraph', 'graph', 'nodes')).filter((n) => n.endsWith('.json')).length;
  check('census: real tree — one entry per shard, classes sum to the shard total', real.length === shardTotal && (kc['same-bytes'] ?? 0) + (kc['catch-up'] ?? 0) + (kc['none'] ?? 0) === shardTotal, `census=${real.length} shards=${shardTotal} ${JSON.stringify(kc)}`);
  check('census: real tree — sorted, and every receipted entry names an imageId', JSON.stringify(real.map((r) => r.id)) === JSON.stringify([...real.map((r) => r.id)].sort()) && real.every((r) => r.class === 'none' || (typeof r.imageId === 'string' && r.imageId.startsWith('sha256:'))));
  console.log(`     census on the real tree: ${real.length} shards — same-bytes ${kc['same-bytes'] ?? 0}, catch-up ${kc['catch-up'] ?? 0}, none ${kc['none'] ?? 0}`);
}

// ── batch purity ─────────────────────────────────────────────────────────────────────────────────────────
const shardOnly = ['chaingraph/graph/nodes/a.json', 'chaingraph/kernels/fixtures/compute-proof/a.receipt.json', 'chaingraph/a.html'];
check('PURITY: shards + fixtures + pages are clean', batchPurity(shardOnly).length === 0);
for (const f of ['scripts/recompute-equality-quarantine.json', 'scripts/compute-proof-baseline.json', 'scripts/s18-digest-freshness-baseline.json']) {
  check(`RED PURITY: batch carries ${f}`, batchPurity([...shardOnly, f]).length === 1);
}
check('RED PURITY: LEGACY_CEILING moved inside a batch', batchPurity(shardOnly, ['scripts/check-ledger-proof-parity.mjs']).length === 1);

// ── one-time exception for seven re-proved receipts (removed by the next PR) ───────────────────────────
const { SEVEN_REPROVED_IDS: SEVEN, sevenDeletionsOnly } = await import('./check-reseal-batch.mjs');
const QREL = 'scripts/recompute-equality-quarantine.json';
const qe = (id) => ({ tool_id: id, cause: `cause of ${id}` });
const qBase = { _comment: ['l1', 'l2'], observed_on: '2026-08-11', nodes: [qe('art-04-other'), ...SEVEN.map(qe), qe('art-55-other'), qe('art-99-last')] };
const qHead = (mut) => { const h = clone(qBase); h.nodes = h.nodes.filter((n) => !SEVEN.includes(n.tool_id)); mut(h); return JSON.stringify(h); };
const qBaseText = JSON.stringify(qBase);
const exc = (headText, examinedIds = SEVEN) => ({ baseText: qBaseText, headText, examinedIds });
const pure = (headText, files = [...shardOnly, QREL], examinedIds = SEVEN) => batchPurity(files, [], exc(headText, examinedIds));
check('EXCEPTION: exactly seven named ids', SEVEN.length === 7 && new Set(SEVEN).size === 7);
check('EXCEPTION: the exact seven deletions pass', pure(qHead(() => {})).length === 0);
check('EXCEPTION: the seven deletions plus one appended _comment line pass', pure(qHead((h) => { h._comment.push('l3'); })).length === 0);
check('EXCEPTION: a file list alone still refuses the quarantine', batchPurity([...shardOnly, QREL]).length === 1);
check('EXCEPTION: six of the seven fails', pure(JSON.stringify({ ...clone(qBase), nodes: qBase.nodes.filter((n) => !SEVEN.slice(1).includes(n.tool_id)) })).length === 1);
check('EXCEPTION: an eighth deletion fails', pure(qHead((h) => { h.nodes = h.nodes.filter((n) => n.tool_id !== 'art-55-other'); })).length === 1);
check('EXCEPTION: an added entry fails', pure(qHead((h) => { h.nodes.push(qe('art-700-new')); })).length === 1);
check('EXCEPTION: an edited entry fails', pure(qHead((h) => { h.nodes.find((n) => n.tool_id === 'art-55-other').cause = 'edited'; })).length === 1);
check('EXCEPTION: a reordered entry fails', pure(qHead((h) => { h.nodes.reverse(); })).length === 1);
check('EXCEPTION: an edited old _comment line fails', pure(qHead((h) => { h._comment[0] = 'edited'; })).length === 1);
check('EXCEPTION: two appended _comment lines fail', pure(qHead((h) => { h._comment.push('l3', 'l4'); })).length === 1);
check('EXCEPTION: another top-level field changed fails', pure(qHead((h) => { h.observed_on = '2026-12-20'; })).length === 1);
check('EXCEPTION: one of the seven receipts missing from the batch fails', pure(qHead(() => {}), undefined, SEVEN.slice(1)).length === 1);
check('EXCEPTION: no exception object keeps the refusal', batchPurity([...shardOnly, QREL], [], null).length === 1);
check('EXCEPTION: the seven deletions with another forbidden file still fail', pure(qHead(() => {}), [...shardOnly, QREL, 'scripts/compute-proof-baseline.json']).length === 1);
check('EXCEPTION: the seven deletions with a moved ceiling still fail', batchPurity([...shardOnly, QREL], ['scripts/check-ledger-proof-parity.mjs'], exc(qHead(() => {}), SEVEN)).length === 1);
check('EXCEPTION: unparseable head fails closed', pure('{').length === 1 && !sevenDeletionsOnly(qBaseText, '{'));
{
  const h8 = clone(head); h8.compute_proof_ready = 'deferred';
  check('EXCEPTION: compute_proof_ready change on one of the seven still fails S5', has(await evaluateNode(input({ id: SEVEN[0], head: h8 }), realDeps), 'S5'));
}

console.log(fails ? `\ncheck-reseal-batch.test: ${fails} FAILED` : '\ncheck-reseal-batch.test: all controls pass');
process.exit(fails ? 1 : 0);
