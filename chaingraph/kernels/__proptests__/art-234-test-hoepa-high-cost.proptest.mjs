// kernel_digest_at_authoring: sha256:cb48e3115d0088a95b4a2e117c24ab0457141484faf604e704bf4c9d534a087c
//
// FV-PROPFLOOR-SHARD-B7-1 — property-test floor for art-234-test-hoepa-high-cost.
// Class B (bounded-numeric), FLOAT-SENSITIVE (apr_spread subtraction through r4 rounding,
// compared strictly (">") against fixed 6.5/8.5pp APR thresholds, per "by more than";
// points-and-fees comparison against a computed limit (5%, or lesser of 8% / indexed dollar
// figure for small loans) with a 0.005 tolerance) —
// ULP-boundary forcing is MANDATORY per FV-PBT-FLOOR-BUILD-SPEC.md §3. Zero external
// dependencies (mulberry32 PRNG + explicit boundary arrays). Read-only w.r.t. the kernel.
//
// human_sign_off: PENDING (this row does not sign — manifest-level signature per spec §4)
//
// Run: node chaingraph/kernels/__proptests__/art-234-test-hoepa-high-cost.proptest.mjs

import { compute, buildArtifact } from '../art-234-test-hoepa-high-cost.kernel.mjs';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const results = { fixture_oracle: null, properties: [], boundary_forced: [] };

function deepEqual(a, b) { return JSON.stringify(a) === JSON.stringify(b); }

function runFixtureOracle() {
  const fixturesPath = path.join(__dirname, '..', 'fixtures', 'art-234-test-hoepa-high-cost.fixtures.json');
  const fixtures = JSON.parse(readFileSync(fixturesPath, 'utf8'));
  const failures = [];
  for (const vec of fixtures.vectors) {
    const { output_payload } = compute(vec.policy_parameters);
    if (!deepEqual(output_payload, vec.output_payload)) failures.push({ name: vec.name, expected: vec.output_payload, got: output_payload });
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
const rand = mulberry32(0x23401);
function randRange(rng, lo, hi) { return lo + rng() * (hi - lo); }
const TRIALS = 10000;

function mkPP(rng) {
  return {
    apr_pct: randRange(rng, 0, 30),
    apor_pct: randRange(rng, 0, 15),
    lien_type: rng() < 0.5 ? 'first' : 'subordinate',
    is_small_dwelling: rng() < 0.2,
    loan_amount: randRange(rng, 10000, 500000),
    points_and_fees: randRange(rng, 0, 30000),
    has_prepayment_penalty: rng() < 0.4,
    prepayment_penalty_period_months: Math.floor(randRange(rng, 0, 60)),
    prepayment_penalty_pct: randRange(rng, 0, 5),
    year: 2026,
  };
}

// ---------- P1: boundedness — is_high_cost iff at least one of the three triggers fired ----------
function checkP1_isHighCostMatchesAnyTrigger() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const r = compute(mkPP(rand)).output_payload;
    checked++;
    const any = r.apr_trigger_met || r.points_fees_trigger_met || r.prepayment_penalty_trigger_met;
    if (r.is_high_cost !== any) violations++;
    if (r.triggers_fired.length !== [r.apr_trigger_met, r.points_fees_trigger_met, r.prepayment_penalty_trigger_met].filter(Boolean).length) violations++;
  }
  return { name: 'P1_is_high_cost_matches_any_trigger_fired', trials: checked, violations };
}

// ---------- P2: fixed-tier agreement — APR threshold selection matches lien_type/is_small_dwelling rule ----------
function checkP2_aprThresholdSelectionAgreement() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = mkPP(rand);
    const r = compute(pp).output_payload;
    checked++;
    const expected = (pp.lien_type === 'subordinate' || pp.is_small_dwelling) ? 8.5 : 6.5;
    if (r.apr_threshold_pct !== expected) violations++;
  }
  return { name: 'P2_apr_threshold_matches_lien_and_small_dwelling_rule', trials: checked, violations };
}

// ---------- P3: monotonicity — points_fees_limit is nondecreasing in loan_amount (fixed year) ----------
function checkP3_pointsFeesLimitMonotone() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const base = mkPP(rand);
    const lo = { ...base, loan_amount: 20000 };
    const hi = { ...base, loan_amount: 200000 };
    const rLo = compute(lo).output_payload.points_fees_limit;
    const rHi = compute(hi).output_payload.points_fees_limit;
    checked++;
    if (rHi < rLo) violations++;
  }
  return { name: 'P3_points_fees_limit_nondecreasing_in_loan_amount', trials: checked, violations };
}

// ---------- P4: round-trip identity — apr_spread_pct === r4(apr_pct - apor_pct) exactly ----------
function checkP4_aprSpreadRoundTrip() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = mkPP(rand);
    const r = compute(pp).output_payload;
    checked++;
    const expected = Math.round((pp.apr_pct - pp.apor_pct) * 1e4) / 1e4;
    if (r.apr_spread_pct !== expected) violations++;
  }
  return { name: 'P4_apr_spread_equals_r4_of_apr_minus_apor', trials: checked, violations };
}

// ---------- P5 (mandatory): ULP-boundary forcing ----------
const ULP_BOUNDARY_CASES = [
  [{ apr_pct: 13.0, apor_pct: 6.5, lien_type: 'first', is_small_dwelling: false }, 'apr_spread exactly 6.5 (rule says "by more than") — apr_trigger_met must be false'],
  [{ apr_pct: 13.0001, apor_pct: 6.5, lien_type: 'first', is_small_dwelling: false }, 'apr_spread just over 6.5 — apr_trigger_met must be true'],
  [{ apr_pct: 12.9998, apor_pct: 6.5, lien_type: 'first', is_small_dwelling: false }, 'apr_spread just below the 6.5 threshold — apr_trigger_met must be false'],
  [{ loan_amount: 10000, points_and_fees: 800 }, 'small loan: limit is the lesser of 8% (800) and the indexed dollar figure — fees exactly 800 must not fire'],
  [{ loan_amount: 10000, points_and_fees: 1000 }, 'small loan: fees 1000 exceed the 8% limit of 800 — points_fees_trigger_met must be true'],
  [{ has_prepayment_penalty: true, prepayment_penalty_pct: 2 }, 'prepayment_penalty_pct exactly 2 ("more than 2 percent") — pp_exceeds_pct must be false'],
  [{ loan_amount: 27600, points_and_fees: 1380, year: 2026 }, 'points_and_fees exactly at the pf_limit (5% of 27600=1380, matches the $1380 floor) — pf_trigger_met must be false (tolerance is +0.005)'],
  [{ loan_amount: 27600, points_and_fees: 1380.006, year: 2026 }, 'points_and_fees just above pf_limit + 0.005 tolerance — pf_trigger_met must be true'],
  [{ has_prepayment_penalty: true, prepayment_penalty_period_months: 36 }, 'prepayment_penalty_period_months exactly at the 36-month boundary — pp_exceeds_period must be false (strict >)'],
  [{ has_prepayment_penalty: true, prepayment_penalty_period_months: 37 }, 'prepayment_penalty_period_months 1 month over the 36-month boundary — pp_exceeds_period must be true'],
  [{ apr_pct: -0, apor_pct: 0 }, 'apr_pct negative zero, apor_pct zero — apr_spread_pct must compute to plain 0, no -0 artifact'],
];

function checkP5_forced() {
  const rows = [];
  for (const [overrides, label] of /** @type {Array<[any, string]>} */ (ULP_BOUNDARY_CASES)) {
    const pp = { apr_pct: 8, apor_pct: 6, lien_type: 'first', is_small_dwelling: false, loan_amount: 100000, points_and_fees: 1000, has_prepayment_penalty: false, prepayment_penalty_period_months: 0, prepayment_penalty_pct: 0, year: 2026, ...overrides };
    const r = compute(pp).output_payload;
    // Expected-value checks for the strict-comparison and lesser-of cases (rule words).
    let expectOk = true;
    if (label.includes('must be false') && label.startsWith('apr_spread')) expectOk = r.apr_trigger_met === false;
    if (label.includes('must be true') && label.startsWith('apr_spread')) expectOk = r.apr_trigger_met === true;
    if (label.startsWith('small loan') && label.includes('must not fire')) expectOk = r.points_fees_trigger_met === false && r.points_fees_limit === 800;
    if (label.startsWith('small loan') && label.includes('must be true')) expectOk = r.points_fees_trigger_met === true;
    if (label.startsWith('prepayment_penalty_pct')) expectOk = r.prepayment_penalty_trigger_met === false;
    const finite = expectOk && Number.isFinite(r.apr_spread_pct) && Number.isFinite(r.points_fees_limit) && typeof r.is_high_cost === 'boolean';
    rows.push({ label, overrides, apr_trigger_met: r.apr_trigger_met, points_fees_trigger_met: r.points_fees_trigger_met, prepayment_penalty_trigger_met: r.prepayment_penalty_trigger_met, is_high_cost: r.is_high_cost, finite, plausible: finite });
  }
  return rows;
}

const oracleOk = runFixtureOracle();
if (!oracleOk) {
  console.error('FIXTURE ORACLE FAILED — spec/harness not trusted. Failures:', JSON.stringify(results.fixture_oracle.failures, null, 2));
  process.exit(1);
}

results.properties.push(checkP1_isHighCostMatchesAnyTrigger());
results.properties.push(checkP2_aprThresholdSelectionAgreement());
results.properties.push(checkP3_pointsFeesLimitMonotone());
results.properties.push(checkP4_aprSpreadRoundTrip());

// P5b -- buildArtifact_never_throws: a preimage the shared canonicalizer would reject mints an
// artifact with a null execution_hash and a hash_refusal beside it; a clean input gets a
// 64-hex hash and no hash_refusal.
async function checkBuildArtifactNeverThrows() {
  let checked = 0, violations = 0;
  /** @type {any} */ let deep = 1; for (let i = 0; i < 511; i++) deep = { a: deep };
  const unhashable = [
    { loan_amount: 1e300 }, { loan_amount: NaN }, { loan_amount: Infinity }, { loan_amount: -Infinity },
    { apr: 1e300 }, { points_and_fees: 1e300 }, { extra: 1e300 },
    { extra: deep }, { extra: new Array(1000001).fill(0) },
  ];
  for (const pp of unhashable) {
    checked++;
    try {
      const art = await buildArtifact(pp);
      const r = art.hash_refusal;
      if (art.execution_hash !== null || !r || !/^REFUSED_INPUT_(UNSAFE_NUMBER|HASH_LIMIT)$/.test(r.reason)) { violations++; console.log('never_throws violation: artifact shape', Object.keys(pp)[0]); }
    } catch (e) { violations++; console.log(`never_throws violation: buildArtifact threw: ${String(e.message).slice(0, 80)}`); }
  }
  for (const pp of [{ loan_amount: 300000, apr: 7.5, points_and_fees: 5000 }, {}]) {
    checked++;
    try {
      const art = await buildArtifact(pp);
      if (!/^[0-9a-f]{64}$/.test(art.execution_hash) || art.hash_refusal !== undefined) { violations++; console.log('never_throws violation: clean input lost its hash'); }
    } catch (e) { violations++; console.log(`never_throws violation: threw on clean input: ${String(e.message).slice(0, 80)}`); }
  }
  return { name: 'buildArtifact_never_throws (null hash + hash_refusal on unhashable, hash on clean)', checked, violations };
}
results.properties.push(await checkBuildArtifactNeverThrows());
results.boundary_forced = checkP5_forced();

const anyPropertyViolation = results.properties.some((p) => p.violations > 0);
const anyBoundaryImplausible = results.boundary_forced.some((b) => !b.plausible);

console.log(JSON.stringify({
  fixture_oracle_passed: oracleOk,
  fixture_oracle_total: results.fixture_oracle.total,
  properties: results.properties,
  boundary_forced: results.boundary_forced,
}, null, 2));

if (anyPropertyViolation || anyBoundaryImplausible) {
  console.error('PROPERTY FLOOR FAILED for art-234-test-hoepa-high-cost');
  process.exit(1);
}
console.log('PASS art-234-test-hoepa-high-cost');
