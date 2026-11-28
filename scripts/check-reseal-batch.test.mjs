#!/usr/bin/env node
// check-reseal-batch.test.mjs — controls for the §18 re-seal batch acceptance gate and the batch builder's
// text surgery (RISC0-310-R5-BATCH-ROUTE-1). Uses only in-repo data: the art-313 shard (legacy receipt) and the
// real risc0 3.1.0 re-seal of it at chaingraph/kernels/fixtures/compute-proof-310/ (R4). The same-bytes cases run
// the REAL verifier and the REAL sandbox recompute; the catch-up cases stub only the seal verdict (no catch-up
// 3.1.0 receipt is in the repo) and keep the real digest + recompute, so C1-C4 are exercised for real.
//
// Negative controls (each must go RED on the named rule): one journal byte changed in a same-bytes receipt (S2),
// a catch-up output that matches no fixtures vector (C4), two risc0 entries (S3), a legacy/unchanged seal (S3+S4),
// a fixture that differs from the shard (S5), a changed field outside the receipt (S5), a changed kernel digest
// record (S3), a stale digest record (C2), a quarantined node (C4), a batch carrying the monolith or a ceiling
// move (PURITY).

import { readFileSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { evaluateNode, inScope, batchPurity } from './check-reseal-batch.mjs';
import { planNode, spliceShardText, spliceFixtureText, topLevelValueSpan, restyle } from './build-reseal-batch.mjs';
import { sourceDigest } from '../chaingraph/kernels/_buildid.mjs';
import { verifySealReport, CURRENT_IMAGE_IDS } from '../chaingraph/kernels/_computeproof.mjs';
import { recomputeJournalOutput } from './recompute-lib.mjs';

const REPO = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const ID = 'art-313-traiga-exposure-assessor';
const shardText = readFileSync(resolve(REPO, 'chaingraph/graph/nodes', `${ID}.json`), 'utf8');
const fixText = readFileSync(resolve(REPO, 'chaingraph/kernels/fixtures/compute-proof', `${ID}.receipt.json`), 'utf8');
const r310 = JSON.parse(readFileSync(resolve(REPO, 'chaingraph/kernels/fixtures/compute-proof-310', `${ID}.receipt.json`), 'utf8'));
const kernelSrc = readFileSync(resolve(REPO, 'chaingraph/kernels', `${ID}.kernel.mjs`), 'utf8');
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

// ── batch purity ─────────────────────────────────────────────────────────────────────────────────────────
const shardOnly = ['chaingraph/graph/nodes/a.json', 'chaingraph/kernels/fixtures/compute-proof/a.receipt.json', 'chaingraph/a.html'];
check('PURITY: shards + fixtures + pages are clean', batchPurity(shardOnly).length === 0);
for (const f of ['chaingraph/chaingraph.json', 'chaingraph/receipt-bundles/a.bundle.json', 'scripts/recompute-equality-quarantine.json', 'scripts/compute-proof-baseline.json', 'scripts/s18-digest-freshness-baseline.json']) {
  check(`RED PURITY: batch carries ${f}`, batchPurity([...shardOnly, f]).length === 1);
}
check('RED PURITY: LEGACY_CEILING moved inside a batch', batchPurity(shardOnly, ['scripts/check-ledger-proof-parity.mjs']).length === 1);

console.log(fails ? `\ncheck-reseal-batch.test: ${fails} FAILED` : '\ncheck-reseal-batch.test: all controls pass');
process.exit(fails ? 1 : 0);
