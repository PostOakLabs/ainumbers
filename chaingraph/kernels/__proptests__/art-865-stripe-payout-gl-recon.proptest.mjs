// art-865-stripe-payout-gl-recon: class-K property-test FLOOR.
// kernel_digest_at_authoring: sha256:5fa973b39dc35115057a0a746586c8297d45fce704c31715df3a0cce1ea49852
// spec: STRIPE-PAYOUT-GL-RECON-SPEC-1
// human_sign_off: PENDING
//
// Properties:
//   P1 determinism: compute is a pure function of its input.
//   P2 batch identity: on generated consistent exports every payout's batch_net equals the
//      sum of its non-payout rows' net, and RECONCILED holds when the declared totals match.
//   P3 breakdown partition: bucket amounts minus fees_total equal batch_net.
//   P4 status precedence: VARIANCE > INDETERMINATE > RECONCILED, per payout and for the run;
//      a single perturbed declared total always yields VARIANCE with the exact delta.
//   P5 refusal shape: numerics null, errors mirror the code, SPGR_REFUSED only.
//   P6 caps: 5000 rows and 500 payouts accepted; 5001 rows and 501 payouts refused.
//   P7 buildArtifact_never_throws over a junk set; clean input gets a 64-hex hash.
//   P8 compute and buildArtifact agree on the safe-integer domain.
//   P9 prototype-name keys and ids refuse, never crash or vanish.
//   P10 warnings mirror the conditional flags exactly.
//   P11 a declared failed or canceled payout is always INDETERMINATE whatever the sums say; paid, pending,
//       in_transit or absent never changes the verdict; an unknown status or a negative GL total refuses.
//
// ZERO external dependencies: Node built-ins plus the in-repo _pbt-common.mjs helpers only.
// Run: node chaingraph/kernels/__proptests__/art-865-stripe-payout-gl-recon.proptest.mjs

import { compute, buildArtifact } from '../art-865-stripe-payout-gl-recon.kernel.mjs';
import { runFixtureOracle, summarize, mulberry32, pick, deepEqual, findShapeViolations } from './_pbt-common.mjs';

const KERNEL_ID = 'art-865-stripe-payout-gl-recon';
const CATS = ['charge', 'refund', 'dispute', 'dispute_reversal', 'fee', 'risk_reserved_funds', 'payout_minimum_balance_hold', 'other_adjustment', 'platform_earning', 'tax'];

function randomExport(rng, nPayouts, rowsPer) {
  const np = nPayouts ?? 1 + Math.floor(rng() * 4);
  const transactions = [];
  const payouts = [];
  let seq = 0;
  for (let p = 0; p < np; p++) {
    const pid = 'po_' + p;
    let net = 0;
    const nr = rowsPer ?? 1 + Math.floor(rng() * 6);
    for (let r = 0; r < nr; r++) {
      const amount = Math.floor(rng() * 200001) - 50000;
      const fee = Math.floor(rng() * 3000);
      transactions.push({ balance_transaction_id: 'txn_' + (seq++), automatic_payout_id: pid, reporting_category: pick(rng, CATS), amount, fee, net: amount - fee });
      net += amount - fee;
    }
    const payout_amount = Math.max(net, 0);
    if (net < 0) {
      // keep payouts non-negative: add a balancing charge
      transactions.push({ balance_transaction_id: 'txn_' + (seq++), automatic_payout_id: pid, reporting_category: 'charge', amount: -net, fee: 0, net: -net });
    }
    payouts.push({ payout_id: pid, payout_amount, bank_deposit_total: payout_amount, gl_clearing_total: payout_amount });
  }
  return { currency: 'usd', transactions, payouts };
}

const basePP = () => randomExport(mulberry32(7), 2, 3);

function checkP1P2P3() {
  let checked = 0, violations = 0;
  const fail = (m) => { violations++; console.log('violation: ' + m); };
  const rng = mulberry32(865);
  for (let t = 0; t < 400; t++) {
    const pp = randomExport(rng);
    checked++;
    const a = compute(pp), b = compute(JSON.parse(JSON.stringify(pp)));
    if (!deepEqual(a, b)) fail('P1 nondeterministic');
    const o = a.output_payload;
    if (o.status !== 'RECONCILED') { fail('P2 consistent export not reconciled: ' + o.status + ' ' + JSON.stringify(o.refusal)); continue; }
    for (const po of o.payouts) {
      const rows = pp.transactions.filter((x) => x.automatic_payout_id === po.payout_id && x.reporting_category !== 'payout');
      const sum = rows.reduce((s, x) => s + x.net, 0);
      if (po.batch_net !== sum || po.row_count !== rows.length) fail('P2 batch sum');
      const bk = po.breakdown;
      const amt = bk.charges + bk.refunds + bk.disputes + bk.reserves + bk.fee_rows + bk.other + bk.unknown;
      if (amt - bk.fees_total !== po.batch_net) fail('P3 breakdown partition');
    }
    if (findShapeViolations(o).length > 0) fail('output shape');
  }
  return { name: 'P1-P3 determinism, batch identity, breakdown partition', checked, violations };
}

function checkP4Precedence() {
  let checked = 0, violations = 0;
  const rng = mulberry32(4865);
  const fields = ['payout_amount', 'bank_deposit_total', 'gl_clearing_total'];
  for (let t = 0; t < 200; t++) {
    const pp = randomExport(rng, 2, 3);
    const f = pick(rng, fields);
    const d = 1 + Math.floor(rng() * 999);
    pp.payouts[0][f] += d;
    if (rng() < 0.5) delete pp.payouts[1].bank_deposit_total; // second payout INDETERMINATE
    checked++;
    const o = compute(pp).output_payload;
    const p0 = o.payouts[0];
    const ident = f === 'payout_amount' ? 'BATCH_NET' : (f === 'bank_deposit_total' ? 'BANK_DEPOSIT' : 'GL_CLEARING');
    const v = p0.variances.find((x) => x.identity === ident);
    // payout_amount up by d: BATCH_NET delta = batch - (pa + d) = -d; bank/GL up by d: delta = pa - (tot + d) = -d.
    if (o.status !== 'VARIANCE' || p0.status !== 'VARIANCE' || !v || v.delta !== -d) { violations++; console.log('P4 ' + f + ' ' + JSON.stringify(p0.variances)); }
    const p1 = o.payouts[1];
    const want1 = pp.payouts[1].bank_deposit_total === undefined ? 'INDETERMINATE' : 'RECONCILED';
    if (p1.status !== want1) { violations++; console.log('P4 second payout ' + p1.status); }
  }
  return { name: 'P4 status precedence and exact deltas', checked, violations };
}

function checkP5Refusals() {
  let checked = 0, violations = 0;
  const junk = [null, undefined, 5, 'x', [], true, {}, { currency: 'usd' }, { ...basePP(), transactions: null }, { ...basePP(), currency: 12 }, { ...basePP(), payouts: [{}] }];
  for (const pp of junk) {
    checked++;
    let r;
    try { r = compute(pp); } catch (e) { violations++; console.log('P5 compute threw: ' + String(e.message).slice(0, 60)); continue; }
    const o = r.output_payload;
    if (o.status !== 'REFUSED' || o.refusal === null || o.payouts !== null || o.totals !== null) { violations++; console.log('P5 not refused'); continue; }
    if (o.errors.length !== 1 || o.errors[0] !== o.refusal.code || r.compliance_flags.join() !== 'SPGR_REFUSED') { violations++; console.log('P5 refusal shape'); }
  }
  return { name: 'P5 junk input refuses with null numerics and mirrored errors', checked, violations };
}

function checkP6Caps() {
  let checked = 0, violations = 0;
  /** @type {Array<[() => any, string | null]>} */
  const cases = [
    [() => randomExport(mulberry32(1), 1, 5000), null],
    [() => randomExport(mulberry32(2), 1, 5001), 'ROW_COUNT'],
    [() => randomExport(mulberry32(3), 500, 1), null],
    [() => randomExport(mulberry32(4), 501, 1), 'PAYOUT_COUNT'],
  ];
  for (const [mk, want] of cases) {
    checked++;
    const pp = mk();
    if (want === null && pp.transactions.length > 5000) pp.transactions.length = 5000; // balancing rows may push over
    if (want === null && pp.transactions.length > 5000) { violations++; continue; }
    const o = compute(pp).output_payload;
    const got = o.refusal === null ? null : o.refusal.code;
    if (want === null ? got !== null : got !== want) { violations++; console.log(`P6 got ${got} want ${want}`); }
  }
  return { name: 'P6 row and payout caps', checked, violations };
}

async function checkP7BuildArtifactNeverThrows() {
  let checked = 0, violations = 0;
  /** @type {any} */ let deep = 1; for (let i = 0; i < 600; i++) deep = [deep];
  const wide = new Array(1000001).fill(0);
  const hostile = [{ currency: 1e300 }, { zzz: 1e300 }, { zzz: Infinity }, { zzz: NaN }, { zzz: { a: [Number.MAX_SAFE_INTEGER + 2] } }, { zzz: deep }, { zzz: wide }, { zzz: 10n }];
  for (const delta of hostile) {
    checked++;
    try {
      const art = await buildArtifact({ ...basePP(), ...delta });
      const r = art.hash_refusal;
      if (art.execution_hash !== null || !r || !/^REFUSED_INPUT_(UNSAFE_NUMBER|HASH_LIMIT)$/.test(r.reason)) { violations++; console.log(`P7 artifact shape: ${Object.keys(delta)[0]}`); }
    } catch (e) { violations++; console.log(`P7 buildArtifact threw: ${String(e.message).slice(0, 80)}`); }
  }
  for (const pp of [basePP(), null, 5, [], 'x', { ...basePP(), currency: 'USD' }]) {
    checked++;
    try {
      const art = await buildArtifact(pp);
      if (!/^[0-9a-f]{64}$/.test(art.execution_hash) || art.hash_refusal !== undefined) { violations++; console.log('P7 clean input lost its hash'); }
    } catch (e) { violations++; console.log(`P7 clean buildArtifact threw: ${String(e.message).slice(0, 80)}`); }
  }
  return { name: 'buildArtifact_never_throws (null hash + hash_refusal on unhashable, hash on clean)', checked, violations };
}

async function checkP8SafeDomain() {
  let checked = 0, violations = 0;
  const M = Number.MAX_SAFE_INTEGER;
  const cases = [
    (p) => { p.transactions[0].amount = M; p.transactions[0].fee = 0; p.transactions[0].net = M; },
    (p) => { p.transactions[0].amount = M; p.transactions[0].fee = -1; p.transactions[0].net = M; },
    (p) => { p.transactions[0].amount = M; p.transactions[1].amount = M; },
    (p) => { p.payouts[0].payout_amount = M; p.payouts[1].payout_amount = M; },
    (p) => { p.payouts[0].gl_clearing_total = -M; },
    (p) => { p.payouts[0].bank_deposit_total = 2 ** 53; },
  ];
  for (const mut of cases) {
    checked++;
    const pp = basePP();
    mut(pp);
    try {
      const o = compute(pp).output_payload;
      const art = await buildArtifact(pp);
      if (o.refusal === null) {
        const bad = JSON.stringify(o, (k, v) => (typeof v === 'number' && !Number.isSafeInteger(v) ? '__UNSAFE__' : v)).includes('__UNSAFE__');
        if (bad || art.execution_hash === null) { violations++; console.log('P8 accepted but unhashable'); }
      } else if (!/^[0-9a-f]{64}$/.test(art.execution_hash) && art.hash_refusal === undefined) {
        violations++; console.log('P8 refusal without hash');
      }
    } catch (e) { violations++; console.log('P8 threw: ' + String(e.message).slice(0, 80)); }
  }
  return { name: 'P8 compute and buildArtifact agree on the safe-integer domain', checked, violations };
}

function checkP9ProtoKeys() {
  let checked = 0, violations = 0;
  for (const name of ['__proto__', 'constructor', 'prototype']) {
    checked++;
    const pp = basePP();
    pp.payouts[0].payout_id = name;
    const r = compute(pp).output_payload.refusal;
    if (r === null || r.code !== 'KEY_FORBIDDEN') { violations++; console.log('P9 id ' + name); }
    checked++;
    const pp2 = JSON.parse(JSON.stringify(basePP()).replace('"currency"', JSON.stringify(name) + ':1,"currency"'));
    const r2 = compute(pp2).output_payload.refusal;
    if (r2 === null || r2.code !== 'KEY_FORBIDDEN') { violations++; console.log('P9 key ' + name); }
    checked++;
    const pp3 = basePP();
    pp3.transactions[0].reporting_category = name === '__proto__' ? 'constructor' : name;
    const o3 = compute(pp3).output_payload;
    if (o3.status !== 'INDETERMINATE' || o3.payouts[0].indeterminate_reasons.indexOf('UNKNOWN_REPORTING_CATEGORY') < 0) { violations++; console.log('P9 category ' + name + ' ' + o3.status); }
  }
  return { name: 'P9 prototype-name ids, keys and categories never crash or vanish', checked, violations };
}

function checkP10Mirror() {
  let checked = 0, violations = 0;
  const rng = mulberry32(10865);
  for (let t = 0; t < 200; t++) {
    const pp = randomExport(rng, 2, 3);
    if (rng() < 0.3) pp.transactions[0].net += 1;
    if (rng() < 0.3) pp.payouts[1].gl_clearing_total += 7;
    if (rng() < 0.3) pp.transactions.push({ balance_transaction_id: 'txn_orphan', automatic_payout_id: 'po_x', reporting_category: 'charge', amount: 1, fee: 0, net: 1 });
    checked++;
    const r = compute(pp);
    if (r.output_payload.warnings.join() !== r.compliance_flags.slice(1).join()) { violations++; console.log('P10 mirror'); }
    if (r.compliance_flags[0] !== 'SPGR_' + r.output_payload.status) { violations++; console.log('P10 head flag'); }
  }
  return { name: 'P10 warnings mirror the conditional flags', checked, violations };
}

function checkP11PayoutStatus() {
  let checked = 0, violations = 0;
  const rng = mulberry32(11865);
  for (let t = 0; t < 200; t++) {
    const pp = /** @type {any} */ (randomExport(rng, 2, 3));
    const base = compute(pp).output_payload;
    const st = pick(rng, ['failed', 'canceled']);
    const perturb = rng() < 0.5;
    if (perturb) pp.payouts[0].bank_deposit_total += 1 + Math.floor(rng() * 99);
    pp.payouts[0].payout_status = st;
    checked++;
    const o = compute(pp).output_payload;
    const p0 = o.payouts[0];
    const want = st === 'failed' ? 'PAYOUT_FAILED' : 'PAYOUT_CANCELED';
    if (p0.status !== 'INDETERMINATE' || p0.indeterminate_reasons.indexOf(want) < 0 || p0.payout_status !== st) { violations++; console.log('P11 forced status ' + p0.status); }
    if (perturb && p0.variances.length === 0) { violations++; console.log('P11 variance hidden'); }
    if (o.status !== 'INDETERMINATE') { violations++; console.log('P11 run status ' + o.status); }
    for (const ok of ['paid', 'pending', 'in_transit']) {
      checked++;
      const q = /** @type {any} */ (randomExport(mulberry32(5 + t), 2, 3));
      q.payouts[0].payout_status = ok;
      const b = compute(q).output_payload;
      if (b.status !== 'RECONCILED' || b.payouts[0].payout_status !== ok) { violations++; console.log('P11 benign status ' + ok); }
    }
    if (base.status !== 'RECONCILED') { violations++; console.log('P11 base'); }
  }
  for (const bad of ['FAILED', 'unknown', '', 7, null]) {
    checked++;
    const pp = /** @type {any} */ (basePP());
    pp.payouts[0].payout_status = bad;
    const r = compute(pp).output_payload.refusal;
    if (r === null || r.code !== 'INPUT_TYPE') { violations++; console.log('P11 bad status accepted ' + String(bad)); }
  }
  checked++;
  const neg = basePP();
  neg.payouts[0].gl_clearing_total = -1;
  const rn = compute(neg).output_payload.refusal;
  if (rn === null || rn.code !== 'INPUT_TYPE') { violations++; console.log('P11 negative GL accepted'); }
  return { name: 'P11 declared failed or canceled payout forces INDETERMINATE; bad status and negative GL refuse', checked, violations };
}

// ---------- run ----------
let oracle;
try {
  oracle = runFixtureOracle(KERNEL_ID, compute);
} catch (e) {
  oracle = { total: 1, failures: [{ name: 'fixture-oracle-load', expected: '(compute() implemented)', got: String((e && e.message) || e) }] };
}
const properties = [
  checkP1P2P3(),
  checkP4Precedence(),
  checkP5Refusals(),
  checkP6Caps(),
  await checkP7BuildArtifactNeverThrows(),
  await checkP8SafeDomain(),
  checkP9ProtoKeys(),
  checkP10Mirror(),
  checkP11PayoutStatus(),
];
console.log(`[${KERNEL_ID}] class-K floor property test`);
const ok = summarize(KERNEL_ID, oracle, properties);
process.exit(ok ? 0 : 1);
