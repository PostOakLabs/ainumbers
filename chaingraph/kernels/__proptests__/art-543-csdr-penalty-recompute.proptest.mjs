// art-543-csdr-penalty-recompute.proptest.mjs — FV property-test FLOOR (FV-PROPFLOOR-SHARD-C28-1).
// kernel_digest_at_authoring: sha256:1df69a141445ea8850287ee7f3b93d7cade802623af90dda066e9bbdcdf6c823
// human_sign_off: PENDING
//
// SCOPE: floor tier only (FV-PBT-FLOOR-BUILD-SPEC.md §3, class C). NOT a proof, NOT Dafny.
// float_sensitive: YES (matches the WU row, direct read confirms). gross_penalty =
// daily_rate_bps/10000 * reference_price * quantity * fail_days is a real IEEE-754 division
// followed by a multiplication chain with ZERO rounding applied anywhere in the file (no r2/r4
// helper exists in this kernel) -- the shipped golden fixture itself already carries visible
// float noise (gross_penalty: 12312.500000000002), confirming genuine accumulation error.
// penalty_amount = gross_penalty - partial_credit is a subtraction of two derived floats
// (catastrophic-cancellation shape when partial_settled_pct is near 1). ULP-boundary forcing is
// mandatory around the arithmetic chain itself (no threshold/branch depends on the float value,
// but boundedness/finiteness of the accumulated result is exactly what a floor must check).
// Checks: fixture-oracle gate, termination (determinations bounded by open_fails.length, never
// exceeding it since some fails may be rejected), boundedness (total_penalty_exposure always
// finite for finite inputs), differential re-derivation of gross_penalty/partial_credit/
// penalty_amount/total_penalty_exposure, permutation-invariance of open_fails order (bounded
// tolerance on the summed total, per the same non-associative-float-sum caveat as art-541), the
// rate_table_version kill-condition forced categorical case, and ULP-boundary forcing (0,
// negative zero, denormal reference_price/quantity, partial_settled_pct exactly 0 and 1
// boundaries, x/y*y!==x-shaped daily_rate_bps chain).
// Zero external dependencies -- pure Node built-ins only (mulberry32 PRNG, hand-rolled).
//
// Run: node chaingraph/kernels/__proptests__/art-543-csdr-penalty-recompute.proptest.mjs

import { compute } from '../art-543-csdr-penalty-recompute.kernel.mjs';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const results = { fixture_oracle: null, properties: [] };
const RATE_TABLE_VERSION = 'CSDR-DR-2017-389-ANNEX';
// Annex of Delegated Regulation (EU) 2017/389, rows 1 to 7, bp/day; one rate per class, any penalty type.
const RATE_TABLE = {
  equity: 1.0,
  illiquid: 0.5,
  sme_growth_equity: 0.25,
  ssa_bond: 0.1,
  non_ssa_bond: 0.2,
  sme_growth_bond: 0.15,
  etf: 0.5,
  other: 0.5,
};

function runFixtureOracle() {
  const fixturesPath = path.join(__dirname, '..', 'fixtures', 'art-543-csdr-penalty-recompute.fixtures.json');
  const fixtures = JSON.parse(readFileSync(fixturesPath, 'utf8'));
  const failures = [];
  for (const vec of fixtures.vectors) {
    const { output_payload } = compute(vec.policy_parameters);
    const a = JSON.stringify(output_payload);
    const b = JSON.stringify(vec.output_payload);
    if (a !== b) failures.push({ name: vec.name, expected: vec.output_payload, got: output_payload });
  }
  results.fixture_oracle = { total: fixtures.vectors.length, failures };
  return failures.length === 0;
}

function mulberry32(seed) {
  return function () {
    seed |= 0; seed = (seed + 0x6D2B79F5) | 0;
    let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
const rand = mulberry32(0x54300028);
function pick(rng, arr) { return arr[Math.floor(rng() * arr.length)]; }
const ASSET_CLASSES = Object.keys(RATE_TABLE);
const PENALTY_TYPES = ['sefp', 'lmfp', 'csdp'];

function randomFail(rng, i) {
  return {
    fail_id: `F${i}`,
    isin: `ISIN-${i}`,
    asset_class: pick(rng, ASSET_CLASSES),
    penalty_type: pick(rng, PENALTY_TYPES),
    reference_price: Math.floor(rng() * 1000000) / 100,
    quantity: Math.floor(rng() * 100000),
    fail_days: Math.floor(rng() * 30),
    partial_settled_pct: Math.floor(rng() * 101) / 100,
  };
}
function randomPP(rng) {
  const n = Math.floor(rng() * 10);
  return {
    recompute_id: 'PBT-TEST',
    rate_table_version: RATE_TABLE_VERSION,
    open_fails: Array.from({ length: n }, (_, i) => randomFail(rng, i)),
  };
}

const TRIALS = 3000;

// ---------- P1: termination -- determinations never exceed open_fails.length ----------
function checkP1_termination() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = randomPP(rand);
    const { output_payload } = compute(pp);
    checked++;
    if (output_payload.determinations.length > pp.open_fails.length) violations++;
    if (output_payload.fail_count !== output_payload.determinations.length) violations++;
  }
  return { name: 'P1_determinations_bounded_by_open_fails_length', trials: checked, violations };
}

// ---------- P2: boundedness -- total_penalty_exposure always finite for finite inputs ----------
function checkP2_boundedness() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = randomPP(rand);
    const { output_payload } = compute(pp);
    checked++;
    if (!Number.isFinite(output_payload.total_penalty_exposure)) violations++;
    for (const d of output_payload.determinations) {
      if (!Number.isFinite(d.gross_penalty) || !Number.isFinite(d.partial_credit) || !Number.isFinite(d.penalty_amount)) violations++;
      if (d.penalty_amount < -1e-6) violations++; // penalty never goes meaningfully negative
    }
  }
  return { name: 'P2_penalty_amounts_finite_and_nonnegative', trials: checked, violations };
}

// ---------- P3 (differential): gross_penalty/partial_credit/penalty_amount/total re-derived ----------
function checkP3_differential() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = randomPP(rand);
    const { output_payload } = compute(pp);
    checked++;
    let expectedTotal = 0;
    for (const d of output_payload.determinations) {
      const rate = RATE_TABLE[d.asset_class];
      const gross = rate / 10000 * d.reference_price * d.quantity * d.fail_days;
      const credit = gross * d.partial_settled_pct;
      const amount = gross - credit;
      if (d.daily_rate_bps !== rate) violations++;
      if (d.gross_penalty !== gross) violations++;
      if (d.partial_credit !== credit) violations++;
      if (d.penalty_amount !== amount) violations++;
      expectedTotal += amount;
    }
    if (output_payload.total_penalty_exposure !== expectedTotal) violations++;
  }
  return { name: 'P3_penalty_arithmetic_differential', trials: checked, violations };
}

// ---------- P4: metamorphic -- permutation-invariance of open_fails order (tolerant total) ----------
function checkP4_permutation_invariance() {
  let violations = 0, checked = 0;
  for (let i = 0; i < 1200; i++) {
    const pp = randomPP(rand);
    if (pp.open_fails.length < 2) continue;
    const shuffled = { ...pp, open_fails: [...pp.open_fails].sort(() => rand() - 0.5) };
    const r1 = compute(pp).output_payload;
    const r2v = compute(shuffled).output_payload;
    checked++;
    if (r1.fail_count !== r2v.fail_count) violations++;
    // Floating-point summation is not associative; tolerate the ULP-scale drift a reordered
    // reduce() can introduce rather than asserting bit-exact equality (same shape as art-541's
    // documented avg_price_improvement_bps caveat, scaled to this kernel's larger magnitudes).
    const relTol = Math.max(1e-6, Math.abs(r1.total_penalty_exposure) * 1e-9);
    if (Math.abs(r1.total_penalty_exposure - r2v.total_penalty_exposure) > relTol) violations++;
  }
  return { name: 'P4_open_fails_order_invariance_tolerant_total', trials: checked, violations };
}

// ---------- P5: forced categorical -- rate_table_version kill condition ----------
function checkP5_forced_categorical() {
  let violations = 0, checked = 0;
  // missing rate_table_version -> did_not_run, zero exposure, never a division artifact
  checked++;
  {
    const r = compute({ recompute_id: 'X', open_fails: [{ fail_id: 'F1', isin: 'I1', asset_class: 'equity', penalty_type: 'sefp', reference_price: 100, quantity: 10, fail_days: 1 }] }).output_payload;
    if (r.decision.execution_state !== 'did_not_run' || r.total_penalty_exposure !== 0) violations++;
  }
  // empty open_fails -> vacuous pass, ran, zero exposure (distinct from the kill condition)
  checked++;
  {
    const r = compute({ recompute_id: 'X', rate_table_version: RATE_TABLE_VERSION, open_fails: [] }).output_payload;
    if (r.decision.execution_state !== 'ran' || r.total_penalty_exposure !== 0 || r.fail_count !== 0) violations++;
  }
  // no rate for asset_class/penalty_type combo -> rejected, never priced
  checked++;
  {
    const r = compute({ recompute_id: 'X', rate_table_version: RATE_TABLE_VERSION, open_fails: [{ fail_id: 'F1', isin: 'I1', asset_class: 'unknown_class', penalty_type: 'sefp', reference_price: 100, quantity: 10, fail_days: 1 }] }).output_payload;
    if (r.fail_count !== 0 || r.rejected_inputs.length !== 1) violations++;
  }
  // classes with no Annex fixed-rate row (cash, prototype keys, wrong case) -> rejected, never priced
  for (const bad of ['cash', '__proto__', 'constructor', 'toString', 'EQUITY', '']) {
    checked++;
    const r = compute({ recompute_id: 'X', rate_table_version: RATE_TABLE_VERSION, open_fails: [{ fail_id: 'F1', isin: 'I1', asset_class: bad, penalty_type: 'sefp', reference_price: 100, quantity: 10, fail_days: 1 }] }).output_payload;
    if (r.fail_count !== 0 || r.rejected_inputs.length !== 1) violations++;
  }
  // the retired label is refused
  checked++;
  {
    const r = compute({ recompute_id: 'X', rate_table_version: 'CSDR-RTS-2025-10', open_fails: [] }).output_payload;
    if (r.decision.execution_state !== 'did_not_run') violations++;
  }
  // the Annex rate does not depend on penalty type
  checked++;
  {
    const one = (t) => compute({ recompute_id: 'X', rate_table_version: RATE_TABLE_VERSION, open_fails: [{ fail_id: 'F1', isin: 'I1', asset_class: 'ssa_bond', penalty_type: t, reference_price: 100, quantity: 10, fail_days: 1 }] }).output_payload.determinations[0].daily_rate_bps;
    if (one('sefp') !== 0.1 || one('lmfp') !== 0.1 || one('csdp') !== 0.1) violations++;
  }
  return { name: 'P5_forced_categorical_rate_table_kill_condition', trials: checked, violations };
}

// ---------- P6: ULP-boundary forcing around the gross_penalty arithmetic chain ----------
function checkP6_ulp_boundary_forcing() {
  let violations = 0, checked = 0;
  const mk = (fail) => ({ recompute_id: 'X', rate_table_version: RATE_TABLE_VERSION, open_fails: [{ fail_id: 'F1', isin: 'I1', asset_class: 'equity', penalty_type: 'sefp', ...fail }] });

  // partial_settled_pct === 0 -> full penalty, zero credit
  checked++;
  {
    const r = compute(mk({ reference_price: 100, quantity: 10, fail_days: 1, partial_settled_pct: 0 })).output_payload;
    const d = r.determinations[0];
    if (d.partial_credit !== 0 || d.penalty_amount !== d.gross_penalty) violations++;
  }
  // partial_settled_pct === 1 -> full credit, penalty_amount === 0 (catastrophic-cancellation shape)
  checked++;
  {
    const r = compute(mk({ reference_price: 98.5, quantity: 500000, fail_days: 5, partial_settled_pct: 1 })).output_payload;
    const d = r.determinations[0];
    if (Math.abs(d.penalty_amount) > 1e-6) violations++;
  }
  // denormal reference_price -> never throws, never NaN/Infinity
  checked++;
  {
    const r = compute(mk({ reference_price: Number.MIN_VALUE, quantity: 100, fail_days: 1, partial_settled_pct: 0 })).output_payload;
    if (!Number.isFinite(r.determinations[0].gross_penalty)) violations++;
  }
  // negative-zero reference_price -> treated as zero (>=0 check passes for -0)
  checked++;
  {
    const r = compute(mk({ reference_price: -0, quantity: 100, fail_days: 1, partial_settled_pct: 0 })).output_payload;
    if (r.determinations.length !== 1 || r.determinations[0].gross_penalty !== 0) violations++;
  }
  // fail_days === 0 -> zero penalty, never a division artifact
  checked++;
  {
    const r = compute(mk({ reference_price: 100, quantity: 10, fail_days: 0, partial_settled_pct: 0 })).output_payload;
    if (r.determinations[0].gross_penalty !== 0) violations++;
  }
  // x/y*y !== x shaped reference_price -> resolves finite, never throws
  checked++;
  {
    const x = 0.1, y = 3;
    const derived = (x / y) * y;
    const r = compute(mk({ reference_price: 100 + (derived - x), quantity: 1000, fail_days: 2, partial_settled_pct: 0.4 })).output_payload;
    if (!Number.isFinite(r.determinations[0].penalty_amount)) violations++;
  }
  return { name: 'P6_ulp_boundary_forcing_gross_penalty_chain', trials: checked, violations };
}

// ---------- P7: exact-output pins -- validation boundaries, reasons, flags, defaults, private inputs ----------
function checkP7_exact_pins() {
  let violations = 0, checked = 0;
  const eq = (a, b) => { checked++; if (JSON.stringify(a) !== JSON.stringify(b)) violations++; };
  const base = { fail_id: 'F1', isin: 'I1', asset_class: 'equity', penalty_type: 'sefp', reference_price: 100, quantity: 10, fail_days: 1 };
  const run = (fail, extra = {}) => compute({ recompute_id: 'X', rate_table_version: RATE_TABLE_VERSION, open_fails: [fail], ...extra });
  const rejectedOf = (fail) => run(fail).output_payload.rejected_inputs;
  const COMMIT = 'sha256:' + 'a'.repeat(64);

  // boundary: zero price/quantity/fail_days accepted; just-negative rejected
  eq(run({ ...base, reference_price: 0 }).output_payload.fail_count, 1);
  eq(run({ ...base, reference_price: -0.01 }).output_payload.fail_count, 0);
  eq(run({ ...base, quantity: 0 }).output_payload.fail_count, 1);
  eq(run({ ...base, quantity: -1 }).output_payload.fail_count, 0);
  eq(run({ ...base, fail_days: 0 }).output_payload.fail_count, 1);
  eq(run({ ...base, fail_days: -1 }).output_payload.fail_count, 0);
  eq(run({ ...base, fail_days: 1.5 }).output_payload.fail_count, 0);
  eq(run({ ...base, reference_price: Infinity }).output_payload.fail_count, 0);
  eq(run({ ...base, reference_price: '100' }).output_payload.fail_count, 0);
  eq(run({ ...base, quantity: NaN }).output_payload.fail_count, 0);
  eq(run({ ...base, quantity: '10' }).output_payload.fail_count, 0);

  // exact rejection records
  eq(rejectedOf({ ...base, reference_price: -5 }), [{ where: 'open_fails[0].reference_price', reason: 'must be a caller-supplied non-negative finite number -- never derived from notional', supplied: -5 }]);
  eq(rejectedOf({ ...base, quantity: -2 }), [{ where: 'open_fails[0].quantity', reason: 'must be a non-negative finite number', supplied: -2 }]);
  eq(rejectedOf({ ...base, fail_days: 2.5 }), [{ where: 'open_fails[0].fail_days', reason: 'must be a non-negative integer', supplied: 2.5 }]);
  eq(rejectedOf({ ...base, isin: undefined }), [{ where: 'open_fails[0].isin', reason: 'neither isin nor isin_commitment supplied', supplied: null }]);
  eq(rejectedOf({ ...base, isin: '   ' }), [{ where: 'open_fails[0].isin', reason: 'neither isin nor isin_commitment supplied', supplied: null }]);
  eq(rejectedOf({ ...base, isin: undefined, isin_commitment: 'sha256:abc' }), [{ where: 'open_fails[0].isin_commitment', reason: 'not a well-formed sha256-salted@1 commitment', supplied: 'sha256:abc' }]);
  eq(rejectedOf({ ...base, counterparty_id_commitment: 'bad' }), [{ where: 'open_fails[0].counterparty_id_commitment', reason: 'not a well-formed sha256-salted@1 commitment', supplied: 'bad' }]);
  eq(rejectedOf({ ...base, asset_class: 'cash' }), [{ where: 'open_fails[0]', reason: 'no Annex rate for asset_class="cash" / penalty_type="sefp"; allowed asset_class: equity, illiquid, sme_growth_equity, ssa_bond, non_ssa_bond, sme_growth_bond, etf, other', supplied: { asset_class: 'cash', penalty_type: 'sefp' } }]);
  eq(rejectedOf({ ...base, penalty_type: 'xxxx' }).length, 1);
  eq(rejectedOf({ ...base, penalty_type: undefined })[0].supplied, { asset_class: 'equity', penalty_type: null });
  eq(compute({ recompute_id: 'X', rate_table_version: RATE_TABLE_VERSION, open_fails: [null, base] }).output_payload.rejected_inputs[0].where, 'open_fails[0].isin');

  // kill-condition record + flags
  const k = compute({ recompute_id: ' R1 ', rate_table_version: 'nope', open_fails: [base] });
  eq(k.compliance_flags, ['CSDR_PENALTY_KILL_CONDITION_RATE_TABLE_VERSION_INVALID']);
  eq(k.output_payload.decision, { execution_state: 'did_not_run', reason: 'rate_table_version_missing_or_mismatched' });
  eq(k.output_payload.recompute_id, 'R1');
  eq(k.output_payload.rate_table_version, 'nope');
  eq(k.output_payload.fail_count, 0);
  eq(k.output_payload.rejected_inputs[0].where, 'rate_table_version');
  eq(k.output_payload.rejected_inputs[0].reason, 'must be exactly "CSDR-DR-2017-389-ANNEX" -- the Annex rate schedule is a closed, versioned, enumerated table (TRADFI-OPS-BUILD-SPEC.md §0) and cannot be silently substituted');
  eq(k.output_payload.rejected_inputs[0].supplied, 'nope');
  eq(k.private_input_candidates, []);
  eq(compute(undefined).output_payload.rate_table_version, null);
  eq(compute(undefined).output_payload.recompute_id, '');
  eq(compute({ rate_table_version: 42 }).output_payload.rate_table_version, null);
  eq(compute({ rate_table_version: '  ' + RATE_TABLE_VERSION + '  ', open_fails: [] }).output_payload.decision.execution_state, 'ran');
  eq(compute({ rate_table_version: RATE_TABLE_VERSION, open_fails: 'x' }).output_payload.fail_count, 0);
  eq(compute({ rate_table_version: RATE_TABLE_VERSION }).output_payload.recompute_id, '');

  // success path: exact record, flags, defaults, trimming
  const ok = compute({ recompute_id: ' R1 ', rate_table_version: RATE_TABLE_VERSION, open_fails: [{ ...base, fail_id: ' F9 ', isin: ' I9 ', counterparty_id: ' C9 ', asset_class: ' ssa_bond ', penalty_type: ' lmfp ', partial_settled_pct: 0.25, reference_price: 1000, quantity: 20, fail_days: 3 }, { ...base, fail_id: undefined }] });
  eq(ok.compliance_flags, ['CSDR_PENALTY_RECOMPUTED', 'CSDR_PENALTY_FAILS_PRICED']);
  eq(ok.output_payload.recompute_id, 'R1');
  eq(ok.output_payload.rate_table_version, RATE_TABLE_VERSION);
  eq(ok.output_payload.decision, { execution_state: 'ran', reason: null });
  eq(ok.output_payload.determinations[0], { fail_id: 'F9', isin: 'I9', isin_private: false, counterparty_id: 'C9', asset_class: 'ssa_bond', penalty_type: 'lmfp', daily_rate_bps: 0.1, reference_price: 1000, quantity: 20, fail_days: 3, partial_settled_pct: 0.25, gross_penalty: 0.1 / 10000 * 1000 * 20 * 3, partial_credit: 0.1 / 10000 * 1000 * 20 * 3 * 0.25, penalty_amount: 0.1 / 10000 * 1000 * 20 * 3 - 0.1 / 10000 * 1000 * 20 * 3 * 0.25 });
  eq(ok.output_payload.determinations[1].fail_id, 'fail-1');
  eq(ok.output_payload.determinations[1].counterparty_id, null);
  eq(ok.output_payload.determinations[1].partial_settled_pct, 0);
  eq(ok.private_input_candidates, []);
  eq(typeof ok.output_payload.note, 'string');
  eq(ok.output_payload.note.startsWith('DECISION-SUPPORT DRAFT -- not a regulatory penalty notice.'), true);

  // partial_settled_pct clamp boundaries
  const pct = (p) => run({ ...base, partial_settled_pct: p }).output_payload.determinations[0].partial_settled_pct;
  eq(pct(0), 0); eq(pct(1), 1); eq(pct(0.5), 0.5); eq(pct(1.0001), 0); eq(pct(-0.0001), 0); eq(pct('0.5'), 0); eq(pct(NaN), 0);
  eq(run({ ...base, partial_settled_pct: 0.5 }).output_payload.determinations[0].penalty_amount, 0.05);

  // private inputs
  const pr = run({ ...base, isin: undefined, isin_commitment: COMMIT, counterparty_id_commitment: COMMIT });
  eq(pr.compliance_flags, ['CSDR_PENALTY_RECOMPUTED', 'CSDR_PENALTY_PRIVATE_INPUT_USED', 'CSDR_PENALTY_FAILS_PRICED']);
  eq(pr.private_input_candidates, [
    { pointer: '/open_fails/0/isin_commitment', commitment: COMMIT, commitment_scheme: 'sha256-salted@1' },
    { pointer: '/open_fails/0/counterparty_id_commitment', commitment: COMMIT, commitment_scheme: 'sha256-salted@1' },
  ]);
  eq(pr.output_payload.determinations[0].isin, COMMIT);
  eq(pr.output_payload.determinations[0].isin_private, true);
  eq(pr.output_payload.determinations[0].counterparty_id, COMMIT);
  // commitment wins over plaintext when both are supplied; malformed hex / wrong length refused
  eq(run({ ...base, isin_commitment: COMMIT }).output_payload.determinations[0].isin, COMMIT);
  eq(run({ ...base, isin_commitment: 'sha256:' + 'A'.repeat(64) }).output_payload.fail_count, 0);
  eq(run({ ...base, isin_commitment: 'sha256:' + 'a'.repeat(63) }).output_payload.fail_count, 0);
  eq(run({ ...base, isin_commitment: 'sha256:' + 'a'.repeat(65) }).output_payload.fail_count, 0);
  eq(run({ ...base, isin_commitment: 'x' + COMMIT }).output_payload.fail_count, 0);
  eq(run({ ...base, counterparty_id_commitment: COMMIT + 'x' }).output_payload.fail_count, 0);

  // rejected + priced mix flags
  const mix = compute({ recompute_id: 'X', rate_table_version: RATE_TABLE_VERSION, open_fails: [base, { ...base, asset_class: 'cash' }] });
  eq(mix.compliance_flags, ['CSDR_PENALTY_RECOMPUTED', 'CSDR_PENALTY_INPUTS_REJECTED', 'CSDR_PENALTY_FAILS_PRICED']);
  eq(rejectedOf({ ...base, asset_class: 'cash' }).length, 1);
  const none = compute({ recompute_id: 'X', rate_table_version: RATE_TABLE_VERSION, open_fails: [{ ...base, asset_class: 'cash' }] });
  eq(none.compliance_flags, ['CSDR_PENALTY_RECOMPUTED', 'CSDR_PENALTY_INPUTS_REJECTED']);
  eq(compute({ recompute_id: 'X', rate_table_version: RATE_TABLE_VERSION, open_fails: [] }).compliance_flags, ['CSDR_PENALTY_RECOMPUTED']);

  // exact rates per class
  const rates = { equity: 1, illiquid: 0.5, sme_growth_equity: 0.25, ssa_bond: 0.1, non_ssa_bond: 0.2, sme_growth_bond: 0.15, etf: 0.5, other: 0.5 };
  for (const [c, r] of Object.entries(rates)) eq(run({ ...base, asset_class: c }).output_payload.determinations[0].daily_rate_bps, r);
  for (const t of ['sefp', 'lmfp', 'csdp']) eq(run({ ...base, penalty_type: t }).output_payload.fail_count, 1);

  // exact total over several fails
  const tot = compute({ recompute_id: 'X', rate_table_version: RATE_TABLE_VERSION, open_fails: [{ ...base, reference_price: 100, quantity: 100, fail_days: 10 }, { ...base, fail_id: 'F2', reference_price: 50, quantity: 200, fail_days: 4 }] }).output_payload;
  eq(tot.total_penalty_exposure, 1 / 10000 * 100 * 100 * 10 + 1 / 10000 * 50 * 200 * 4);
  eq(tot.fail_count, 2);
  return { name: 'P7_exact_output_pins_validation_boundaries_and_records', trials: checked, violations };
}

// ---------- run ----------
const oracleOk = runFixtureOracle();
if (!oracleOk) {
  console.error('FIXTURE ORACLE FAILED -- spec/harness not trusted. Failures:', JSON.stringify(results.fixture_oracle.failures, null, 2));
  process.exit(1);
}

results.properties.push(checkP1_termination());
results.properties.push(checkP2_boundedness());
results.properties.push(checkP3_differential());
results.properties.push(checkP4_permutation_invariance());
results.properties.push(checkP5_forced_categorical());
results.properties.push(checkP6_ulp_boundary_forcing());
results.properties.push(checkP7_exact_pins());

const anyPropertyViolation = results.properties.some((p) => p.violations > 0);

console.log(JSON.stringify({
  tool_id: 'art-543-csdr-penalty-recompute',
  float_sensitive: true,
  fixture_oracle_passed: oracleOk,
  fixture_oracle_total: results.fixture_oracle.total,
  properties: results.properties,
  any_property_violation: anyPropertyViolation,
}, null, 2));

process.exit(anyPropertyViolation ? 1 : 0);
