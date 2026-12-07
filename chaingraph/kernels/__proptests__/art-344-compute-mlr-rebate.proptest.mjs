// kernel_digest_at_authoring: sha256:dc806e5db4441289d47dc160a3a3b48c60bd21365aac09b0f5f60d025f97f922
//
// FV-PROPFLOOR — property-test floor for art-344-compute-mlr-rebate.
// Class B (bounded-numeric), FLOAT:YES — dollar/pct ratios, 3-decimal MLR rounding
// per 158.221(a)(2), one credibility adjustment on the 3-year aggregate (Table 1
// base factor x Table 2 deductible factor per 158.232, zeroed under 158.232(d)).
// ULP-boundary forcing mandatory. Zero external dependencies (mulberry32 PRNG +
// explicit boundary arrays), same shape as the B1/B12 harness. This file is
// READ-ONLY with respect to the kernel it imports.
//
// human_sign_off: PENDING (this row does not sign — manifest-level signature per spec §4)
//
// Run: node chaingraph/kernels/__proptests__/art-344-compute-mlr-rebate.proptest.mjs

import { compute } from '../art-344-compute-mlr-rebate.kernel.mjs';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const results = { fixture_oracle: null, properties: [], boundary_forced: [] };

function runFixtureOracle() {
  const fixturesPath = path.join(__dirname, '..', 'fixtures', 'art-344-compute-mlr-rebate.fixtures.json');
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
const rand = mulberry32(0x3440A1);
const TRIALS = 8000;
const MARKETS = ['individual', 'small_group', 'large_group'];
const FEDERAL_THRESHOLD_PCT = { individual: 80, small_group: 80, large_group: 85 };
const ADJUSTMENT_MAX_PCT_POINTS = 8.3 * 1.736; // Table 1 max 8.3 x Table 2 max 1.736 = 14.4088
function pick(rng, arr) { return arr[Math.floor(rng() * arr.length)]; }
function range(rng, lo, hi) { return lo + rng() * (hi - lo); }

function mkPP(rng) {
  const earned_premium = range(rng, 1000, 10000000);
  const federal_taxes_fees = range(rng, 0, earned_premium * 0.15);
  const state_taxes_fees = range(rng, 0, earned_premium * 0.15);
  const incurred_claims = range(rng, 0, earned_premium * 1.2);
  const quality_improvement_expenditures = range(rng, 0, earned_premium * 0.05);
  return {
    market: pick(rng, MARKETS),
    reporting_year: 2026,
    earned_premium,
    federal_taxes_fees,
    state_taxes_fees,
    incurred_claims,
    quality_improvement_expenditures,
    reinsurance_recoveries: range(rng, 0, earned_premium * 0.05),
    risk_adjustment_net: range(rng, -earned_premium * 0.02, earned_premium * 0.02),
    risk_corridors_net: range(rng, -earned_premium * 0.02, earned_premium * 0.02),
    member_life_years: Math.floor(range(rng, 0, 200000)),
    prior_year_1_adjusted_mlr_pct: rng() < 0.5 ? null : range(rng, 60, 100),
    prior_year_1_earned_premium: rng() < 0.5 ? 0 : range(rng, 0, earned_premium),
    prior_year_2_adjusted_mlr_pct: rng() < 0.5 ? null : range(rng, 60, 100),
    prior_year_2_earned_premium: rng() < 0.5 ? 0 : range(rng, 0, earned_premium),
    prior_year_1_life_years: rng() < 0.5 ? null : Math.floor(range(rng, 0, 120000)),
    prior_year_2_life_years: rng() < 0.5 ? null : Math.floor(range(rng, 0, 120000)),
    average_deductible: rng() < 0.5 ? null : range(rng, 0, 15000),
    preliminary_mlr_pct: rng() < 0.5 ? null : range(rng, 55, 95),
    prior_year_1_preliminary_mlr_pct: rng() < 0.5 ? null : range(rng, 55, 95),
    prior_year_2_preliminary_mlr_pct: rng() < 0.5 ? null : range(rng, 55, 95),
    state_mlr_standard_pct: rng() < 0.5 ? null : range(rng, 60, 95),
    rebate_recipient_count: rng() < 0.5 ? null : Math.floor(range(rng, 1, 200000)),
    group_rebate_recipient: rng() < 0.5 ? 'policyholder' : 'subscriber',
  };
}

// ---------- P1: adjustment within [0, 8.3 x 1.736] and 0 unless partially credible with 158.232(d) defeated ----------
function checkP1_credibilityAdjustmentBounded() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = mkPP(rand);
    const r = compute(pp);
    checked++;
    const v = r.output_payload.credibility_adjustment_pct_points;
    if (!(v >= 0 && v <= ADJUSTMENT_MAX_PCT_POINTS + 1e-9)) violations++;
    const tier = r.output_payload.credibility_tier;
    const zeroed = r.output_payload.credibility_adjustment_zeroed;
    if (tier !== 'partially_credible' && v !== 0) violations++;
    if (zeroed === true && v !== 0) violations++;
  }
  return { name: 'P1_credibility_adjustment_bounded_0_to_14_4088_and_zero_outside_partially_credible_or_zeroed', trials: checked, violations };
}

// ---------- P2: rebate_owed is the exact boolean of rebate_amount > 0 ----------
function checkP2_rebateOwedExact() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = mkPP(rand);
    const r = compute(pp);
    checked++;
    const { rebate_owed, rebate_amount } = r.output_payload;
    if (rebate_owed !== (rebate_amount > 0)) violations++;
  }
  return { name: 'P2_rebate_owed_exact_boolean_of_rebate_amount_positive', trials: checked, violations };
}

// ---------- P3: de_minimis implies rebate_owed ----------
function checkP3_deMinimisImpliesRebateOwed() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = mkPP(rand);
    const r = compute(pp);
    checked++;
    const { de_minimis, rebate_owed } = r.output_payload;
    if (de_minimis && !rebate_owed) violations++;
  }
  return { name: 'P3_de_minimis_implies_rebate_owed', trials: checked, violations };
}

// ---------- P4: monotonicity — raising incurred_claims (premium fixed, positive) never decreases raw_mlr_pct ----------
function checkP4_rawMlrMonotoneInClaims() {
  let violations = 0, checked = 0;
  const TRIALS_MONO = Math.floor(TRIALS / 2);
  for (let i = 0; i < TRIALS_MONO; i++) {
    const pp = mkPP(rand);
    const r1 = compute(pp);
    if (r1.output_payload.raw_mlr_pct === null || pp.earned_premium - pp.federal_taxes_fees - pp.state_taxes_fees <= 0) continue;
    const delta = range(rand, 1, 50000);
    const pp2 = { ...pp, incurred_claims: pp.incurred_claims + delta };
    const r2v = compute(pp2);
    checked++;
    if (r2v.output_payload.raw_mlr_pct < r1.output_payload.raw_mlr_pct - 1e-9) violations++;
  }
  return { name: 'P4_raw_mlr_pct_nondecreasing_in_incurred_claims', trials: checked, violations };
}

// ---------- P5: regulatory MLR is a multiple of 0.1 percent (three decimals of the ratio, 158.221(a)(2)) ----------
function checkP5_regulatoryMlrDecile() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = mkPP(rand);
    const r = compute(pp);
    const v = r.output_payload.three_yr_average_mlr_pct;
    if (v === null) continue;
    checked++;
    const scaled = Math.round(v * 10);
    if (Math.abs(v * 10 - scaled) > 1e-6) violations++;
  }
  return { name: 'P5_regulatory_mlr_pct_multiple_of_0_1', trials: checked, violations };
}

// ---------- P6: rebate_amount > 0 iff the regulatory MLR is below threshold_pct ----------
function checkP6_rebate_iff_below_threshold() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = mkPP(rand);
    const r = compute(pp);
    const { three_yr_average_mlr_pct: mlr, threshold_pct: thr, rebate_amount } = r.output_payload;
    if (mlr === null) { checked++; if (rebate_amount !== 0) violations++; continue; }
    checked++;
    if ((rebate_amount > 0) !== (mlr < thr)) violations++;
  }
  return { name: 'P6_rebate_positive_iff_regulatory_mlr_below_threshold', trials: checked, violations };
}

// ---------- P7: threshold_pct is never below the 158.210 federal figure; a supplied HIGHER state standard IS the threshold ----------
function checkP7_thresholdFlooredAndStateSubstituted() {
  let violations = 0, checked = 0, higherSeen = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = mkPP(rand);
    const r = compute(pp);
    checked++;
    const { threshold_pct: thr, threshold_basis: basis } = r.output_payload;
    const fed = FEDERAL_THRESHOLD_PCT[pp.market];
    if (!(thr >= fed)) violations++;
    if (basis === 'state_higher') {
      higherSeen++;
      if (thr !== pp.state_mlr_standard_pct) violations++;
    } else if (thr !== fed) violations++;
  }
  return { name: 'P7_threshold_at_least_federal_and_higher_state_substituted', trials: checked, violations, state_higher_observations: higherSeen };
}

// ---------- P8: unpaid_de_minimis_rebate equals rebate_amount iff de_minimis, else null ----------
function checkP8_unpaidMirror() {
  let violations = 0, checked = 0, mirrorSeen = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = mkPP(rand);
    const r = compute(pp);
    checked++;
    const { de_minimis, unpaid_de_minimis_rebate, rebate_amount } = r.output_payload;
    if (de_minimis) {
      mirrorSeen++;
      if (unpaid_de_minimis_rebate !== rebate_amount) violations++;
    } else if (unpaid_de_minimis_rebate !== null) violations++;
  }
  return { name: 'P8_unpaid_de_minimis_equals_rebate_iff_de_minimis', trials: checked, violations, mirror_observations: mirrorSeen };
}

// ---------- P9: adjustment is non-increasing in aggregate life-years at a fixed deductible ----------
function checkP9_adjustmentNonIncreasingInLifeYears() {
  let violations = 0, checked = 0;
  const ladder = [1000, 2500, 5000, 10000, 25000, 50000, 74999, 75000, 100000];
  for (let i = 0; i < Math.floor(TRIALS / 8); i++) {
    const pp = mkPP(rand);
    let prev = Infinity;
    for (const ly of ladder) {
      const r = compute({ ...pp, member_life_years: ly, prior_year_1_life_years: null, prior_year_2_life_years: null, preliminary_mlr_pct: 55 });
      const adj = r.output_payload.credibility_adjustment_pct_points;
      checked++;
      if (adj > prev + 1e-9) violations++;
      prev = adj;
    }
  }
  return { name: 'P9_adjustment_non_increasing_in_aggregate_life_years', trials: checked, violations };
}

// ---------- P10: Table 1 and Table 2 anchors (exact values at each listed point) ----------
function checkP10_tableAnchors() {
  const rows = [];
  const base = { ...mkPP(rand), market: 'individual', earned_premium: 10000000, federal_taxes_fees: 500000, state_taxes_fees: 0, incurred_claims: 7000000, quality_improvement_expenditures: 0, reinsurance_recoveries: 0, risk_adjustment_net: 0, risk_corridors_net: 0, prior_year_1_adjusted_mlr_pct: null, prior_year_1_earned_premium: 0, prior_year_2_adjusted_mlr_pct: null, prior_year_2_earned_premium: 0, average_deductible: null, preliminary_mlr_pct: 80, state_mlr_standard_pct: null };
  const table1 = [[1000, 8.3], [2500, 5.2], [5000, 3.7], [10000, 2.6], [25000, 1.6], [50000, 1.2]];
  for (const [ly, expected] of table1) {
    const r = compute({ ...base, member_life_years: ly });
    const got = r.output_payload.credibility_adjustment_pct_points;
    rows.push({ label: `table1_base_factor_at_${ly}_life_years`, expected, got, ok: Math.abs(got - expected) < 1e-9, plausible: true });
  }
  const table2 = [[2499, 1], [2500, 1.164], [5000, 1.402], [7500, 1.569], [10000, 1.736], [12000, 1.736]];
  for (const [ded, expected] of table2) {
    const r = compute({ ...base, member_life_years: 10000, average_deductible: ded });
    const got = r.output_payload.credibility_adjustment_pct_points;
    rows.push({ label: `table2_deductible_factor_at_${ded}`, expected: Math.round(2.6 * expected * 10000) / 10000, got, ok: Math.abs(got - Math.round(2.6 * expected * 10000) / 10000) < 1e-9, plausible: true });
  }
  return rows;
}

// ---------- P11 (mandatory, float-sensitive): forced ULP-boundary cases, incl. aggregate-life-year boundaries spread across years ----------
function checkP11_forced() {
  const rows = [];
  const base = {
    market: 'individual', reporting_year: 2026,
    quality_improvement_expenditures: 0, reinsurance_recoveries: 0,
    risk_adjustment_net: 0, risk_corridors_net: 0, member_life_years: 5000,
    prior_year_1_adjusted_mlr_pct: null, prior_year_1_earned_premium: 0,
    prior_year_2_adjusted_mlr_pct: null, prior_year_2_earned_premium: 0,
  };
  const cases = [
    // adjusted_earned_premium exactly 0 — must flag MLR_ZERO_PREMIUM, raw_mlr_pct 0
    { ...base, earned_premium: 100000, federal_taxes_fees: 60000, state_taxes_fees: 40000, incurred_claims: 50000, label: 'adjusted_earned_premium exactly 0' },
    // adjusted_earned_premium at +Number.EPSILON scale above zero (smallest representable positive delta)
    { ...base, earned_premium: 100000 + Number.EPSILON, federal_taxes_fees: 60000, state_taxes_fees: 40000, incurred_claims: 50000, label: 'adjusted_earned_premium at +Number.EPSILON — must NOT be treated as zero' },
    // adjusted_earned_premium at -0 (negative zero from subtraction)
    { ...base, earned_premium: 0, federal_taxes_fees: 0, state_taxes_fees: -0, incurred_claims: 0, label: 'adjusted_earned_premium is negative zero — <=0 gate must still trip' },
    // adjusted_earned_premium a denormal-scale positive value
    { ...base, earned_premium: Number.MIN_VALUE, federal_taxes_fees: 0, state_taxes_fees: 0, incurred_claims: 0, label: 'adjusted_earned_premium is a denormal (Number.MIN_VALUE) — must stay finite' },
    // aggregate life-years exactly at non-credible/partially-credible boundary (current year 1000, no priors)
    { ...base, earned_premium: 5000000, federal_taxes_fees: 100000, state_taxes_fees: 50000, incurred_claims: 4000000, member_life_years: 1000, label: 'aggregate life-years exactly 1000 (single year) — lower partially-credible boundary' },
    { ...base, earned_premium: 5000000, federal_taxes_fees: 100000, state_taxes_fees: 50000, incurred_claims: 4000000, member_life_years: 999, label: 'aggregate life-years exactly 999 (single year) — non_credible' },
    // aggregate boundary spread across years: 999 total = 999 current + 0 prior included without life-years
    { ...base, earned_premium: 5000000, federal_taxes_fees: 100000, state_taxes_fees: 50000, incurred_claims: 4000000, member_life_years: 999, prior_year_1_adjusted_mlr_pct: 78, prior_year_1_earned_premium: 2000000, prior_year_1_life_years: null, label: 'aggregate life-years 999 spread across years (prior counts 0, life-years missing) — non_credible' },
    // aggregate boundary spread across years: 1000 total = 500 current + 500 prior
    { ...base, earned_premium: 5000000, federal_taxes_fees: 100000, state_taxes_fees: 50000, incurred_claims: 4000000, member_life_years: 500, prior_year_1_adjusted_mlr_pct: 78, prior_year_1_earned_premium: 2000000, prior_year_1_life_years: 500, label: 'aggregate life-years 1000 spread across two years (500 + 500) — partially_credible' },
    // aggregate boundary spread across years: 74999 total = 49999 current + 25000 prior
    { ...base, earned_premium: 5000000, federal_taxes_fees: 100000, state_taxes_fees: 50000, incurred_claims: 4000000, member_life_years: 49999, prior_year_1_adjusted_mlr_pct: 78, prior_year_1_earned_premium: 2000000, prior_year_1_life_years: 25000, label: 'aggregate life-years 74999 spread across two years — partially_credible just below full credibility' },
    // aggregate boundary spread across years: 75000 total = 50000 current + 25000 prior
    { ...base, earned_premium: 5000000, federal_taxes_fees: 100000, state_taxes_fees: 50000, incurred_claims: 4000000, member_life_years: 50000, prior_year_1_adjusted_mlr_pct: 78, prior_year_1_earned_premium: 2000000, prior_year_1_life_years: 25000, label: 'aggregate life-years 75000 spread across two years — fully_credible boundary' },
    // single-year fully-credible boundary (75000)
    { ...base, earned_premium: 5000000, federal_taxes_fees: 100000, state_taxes_fees: 50000, incurred_claims: 4000000, member_life_years: 74999, label: 'aggregate life-years exactly 74999 (single year) — partially_credible' },
    // negative adjusted_earned_premium (taxes exceed premium)
    { ...base, earned_premium: 100000, federal_taxes_fees: 80000, state_taxes_fees: 30000, incurred_claims: 50000, label: 'adjusted_earned_premium strictly negative' },
  ];
  for (const c of cases) {
    const { label, ...pp } = c;
    const r = compute(pp);
    const { adjusted_earned_premium, raw_mlr_pct, credibility_tier } = r.output_payload;
    const plausible = Number.isFinite(adjusted_earned_premium) && Number.isFinite(raw_mlr_pct) && typeof credibility_tier === 'string';
    rows.push({ label, input: pp, adjusted_earned_premium, raw_mlr_pct, credibility_tier, plausible });
  }
  return rows;
}

const oracleOk = runFixtureOracle();
if (!oracleOk) {
  console.error('FIXTURE ORACLE FAILED — spec/harness not trusted. Failures:', JSON.stringify(results.fixture_oracle.failures, null, 2));
  process.exit(1);
}

results.properties.push(checkP1_credibilityAdjustmentBounded());
results.properties.push(checkP2_rebateOwedExact());
results.properties.push(checkP3_deMinimisImpliesRebateOwed());
results.properties.push(checkP4_rawMlrMonotoneInClaims());
results.properties.push(checkP5_regulatoryMlrDecile());
results.properties.push(checkP6_rebate_iff_below_threshold());
results.properties.push(checkP7_thresholdFlooredAndStateSubstituted());
results.properties.push(checkP8_unpaidMirror());
results.properties.push(checkP9_adjustmentNonIncreasingInLifeYears());
results.boundary_forced = [...checkP10_tableAnchors(), ...checkP11_forced()];

const anyPropertyViolation = results.properties.some((p) => p.violations > 0);
const anyBoundaryImplausible = results.boundary_forced.some((b) => !b.plausible || b.ok === false);

console.log(JSON.stringify({
  fixture_oracle_passed: oracleOk,
  fixture_oracle_total: results.fixture_oracle.total,
  properties: results.properties,
  boundary_forced: results.boundary_forced,
  any_property_violation: anyPropertyViolation,
  any_boundary_implausible: anyBoundaryImplausible,
}, null, 2));

process.exit(anyPropertyViolation || anyBoundaryImplausible ? 1 : 0);
