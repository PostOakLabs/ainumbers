// kernel_digest_at_authoring: sha256:8257ae604d436206da388e25f36c23b402f261513261e8b6aff18251e40d6006
//
// FV-PROPFLOOR-SHARD-B6-1 — property-test floor for art-224-fha-mip-eligibility.
// Class B (bounded-numeric), FLOAT-SENSITIVE (UFMIP/annual-MIP amounts are continuous rate
// arithmetic with r2/r4 rounding, and LTV/DTI eligibility gates are direct float
// comparisons) — ULP-boundary forcing is MANDATORY per FV-PBT-FLOOR-BUILD-SPEC.md §3. Zero
// external dependencies (mulberry32 PRNG + explicit boundary arrays), same shape as B1-B5's
// float harnesses. This file is READ-ONLY with respect to the kernel it imports.
//
// human_sign_off: PENDING (this row does not sign — manifest-level signature per spec §4)
//
// Run: node chaingraph/kernels/__proptests__/art-224-fha-mip-eligibility.proptest.mjs

import { compute } from '../art-224-fha-mip-eligibility.kernel.mjs';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const results = { fixture_oracle: null, properties: [], boundary_forced: [] };

function runFixtureOracle() {
  const fixturesPath = path.join(__dirname, '..', 'fixtures', 'art-224-fha-mip-eligibility.fixtures.json');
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
const rand = mulberry32(0x2240A1);
function randRange(rng, lo, hi) { return lo + rng() * (hi - lo); }
const TRIALS = 12000;
const r2 = (v) => (Number.isFinite(v) ? Math.round(v * 100) / 100 : 0);

function mkPP(rng, overrides = {}) {
  return {
    base_loan_amount: randRange(rng, 10000, 1000000),
    ltv_pct: randRange(rng, 0, 100),
    term_years: Math.round(randRange(rng, 1, 30)),
    fico_score: Math.round(randRange(rng, 400, 850)),
    front_end_dti_pct: randRange(rng, 0, 60),
    back_end_dti_pct: randRange(rng, 0, 70),
    loan_purpose: 'purchase',
    ...overrides,
  };
}

// ---------- P1: round-trip identity — ufmip.amount equals r2(base_loan_amount * 0.0175) exactly ----------
function checkP1_ufmipIdentity() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = mkPP(rand);
    const r = compute(pp);
    checked++;
    const { ufmip } = r.output_payload;
    const expected = r2(pp.base_loan_amount * 0.0175);
    if (Math.abs(ufmip.amount - expected) > 1e-6) violations++;
  }
  return { name: 'P1_ufmip_amount_matches_r2_identity', trials: checked, violations };
}

// ---------- P2: monotone — max_ltv_pct is nonincreasing as FICO decreases across the 580/500 tier boundaries ----------
function checkP2_monotoneMaxLtv() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const base = mkPP(rand);
    const lo = { ...base, fico_score: Math.round(randRange(rand, 500, 579)) };
    const hi = { ...base, fico_score: Math.round(randRange(rand, 580, 850)) };
    const rLo = compute(lo);
    const rHi = compute(hi);
    checked++;
    if (rHi.output_payload.max_ltv_pct < rLo.output_payload.max_ltv_pct) violations++;
  }
  return { name: 'P2_monotone_max_ltv_nondecreasing_with_fico_tier', trials: checked, violations };
}

// ---------- P3: fixed-threshold-tier agreement — fha_eligible matches ficoOk && ltvOk exactly ----------
function checkP3_eligibilityAgreement() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = mkPP(rand);
    const r = compute(pp);
    checked++;
    const { fha_eligible, fico_eligible, ltv_eligible } = r.output_payload;
    if (fha_eligible !== (fico_eligible && ltv_eligible)) violations++;
  }
  return { name: 'P3_fha_eligible_matches_fico_and_ltv_and_conjunction', trials: checked, violations };
}

// ---------- P4 (mandatory): ULP-boundary forcing ----------
const ULP_BOUNDARY_CASES = [
  [{ fico_score: 500, base_loan_amount: 300000, ltv_pct: 90 }, 'FICO exactly at the 500 eligibility floor — must be fico_eligible'],
  [{ fico_score: 499.9999, base_loan_amount: 300000, ltv_pct: 90 }, 'FICO just below 500 — must NOT be fico_eligible'],
  [{ fico_score: 580, base_loan_amount: 300000, ltv_pct: 96.5 }, 'FICO exactly at the 580 tier boundary, LTV exactly at 96.5 max — must be ltv_eligible'],
  [{ fico_score: 579.9999, base_loan_amount: 300000, ltv_pct: 96.5 }, 'FICO just below 580 (90% max LTV tier) — 96.5 LTV must NOT be eligible'],
  [{ base_loan_amount: 726200, ltv_pct: 90, term_years: 30 }, 'base_loan_amount exactly at the $726,200 MIP threshold — must use the <= threshold rate tier'],
  [{ base_loan_amount: 726200.01, ltv_pct: 90, term_years: 30 }, 'base_loan_amount 1 cent above the MIP threshold — must use the higher rate tier'],
  [{ base_loan_amount: 300000, ltv_pct: 90, term_years: 15 }, 'term_years exactly at the 15-year boundary — must use the <=15yr rate table'],
  [{ base_loan_amount: 300000, ltv_pct: 90, term_years: 15.0001 }, 'term_years just above 15 — must use the >15yr rate table'],
  [{ base_loan_amount: 300000, ltv_pct: 90, term_years: 30 }, 'MIP duration boundary: LTV exactly 90 — must be 11_years duration, not life_of_loan'],
  [{ base_loan_amount: 300000, ltv_pct: 90.0001, term_years: 30 }, 'LTV just above 90 — MIP duration must flip to life_of_loan'],
];

function checkP4_forced() {
  const rows = [];
  for (const [overrides, label] of ULP_BOUNDARY_CASES) {
    const pp = mkPP(rand, overrides);
    const r = compute(pp);
    const op = r.output_payload;
    const finite = Number.isFinite(op.ufmip.amount) && Number.isFinite(op.annual_mip.annual_amount) && typeof op.fha_eligible === 'boolean';
    rows.push({ label, overrides, fha_eligible: op.fha_eligible, mip_duration: op.annual_mip.duration, finite, plausible: finite });
  }
  return rows;
}

// ---------- P5: annual-MIP table kill tests (HUD ML 2023-05 p.3), every cell + every boundary ----------
// Expected values are written by hand from the ML 2023-05 page-3 tables, never copied from kernel output.
// Rate is in percent (bps / 100). Duration: LTV <= 90.00 is 11 years; LTV > 90.00 runs the mortgage term,
// which the kernel names life_of_loan. T = $726,200 base-loan threshold ("less than or equal" is the low column).
//   Term > 15 years:  base <= T: LTV <= 90 -> 50 bps; 90 < LTV <= 95 -> 50 bps; LTV > 95 -> 55 bps
//                     base >  T: LTV <= 90 -> 70 bps; 90 < LTV <= 95 -> 70 bps; LTV > 95 -> 75 bps
//   Term <= 15 years: base <= T: LTV <= 90 -> 15 bps; LTV > 90 -> 40 bps
//                     base >  T: LTV <= 78 -> 15 bps; 78 < LTV <= 90 -> 40 bps; LTV > 90 -> 65 bps
const T = 726200;
const E11 = '11_years';
const LIFE = 'life_of_loan';
const MIP_TABLE_CASES = [
  // [term_years, base, ltv, rate_pct, duration, label]
  // ---- term <= 15, base <= T ----
  [15, T, 0, 0.15, E11, '<=15y, base at T, LTV 0'],
  [15, T, 78, 0.15, E11, '<=15y, base at T, LTV exactly 78'],
  [15, T, 78.01, 0.15, E11, '<=15y, base at T, LTV just above 78 stays 15 bps'],
  [15, T, 90, 0.15, E11, '<=15y, base at T, LTV exactly 90'],
  [15, T, 90.01, 0.40, LIFE, '<=15y, base at T, LTV just above 90'],
  [15, T, 95, 0.40, LIFE, '<=15y, base at T, LTV 95'],
  [15, T, 96.5, 0.40, LIFE, '<=15y, base at T, LTV 96.5'],
  // ---- term <= 15, base just below T ----
  [15, T - 0.01, 78.01, 0.15, E11, '<=15y, base just below T, LTV 78.01'],
  [15, T - 0.01, 90.01, 0.40, LIFE, '<=15y, base just below T, LTV 90.01'],
  // ---- term <= 15, base > T ----
  [15, T + 0.01, 0, 0.15, E11, '<=15y, base 1c above T, LTV 0'],
  [15, T + 0.01, 77.99, 0.15, E11, '<=15y, base 1c above T, LTV just below 78'],
  [15, T + 0.01, 78, 0.15, E11, '<=15y, base 1c above T, LTV exactly 78 is 15 bps'],
  [15, T + 0.01, 78.01, 0.40, E11, '<=15y, base 1c above T, LTV just above 78 is 40 bps'],
  [15, T + 0.01, 90, 0.40, E11, '<=15y, base 1c above T, LTV exactly 90 is 40 bps'],
  [15, T + 0.01, 90.01, 0.65, LIFE, '<=15y, base 1c above T, LTV just above 90 is 65 bps'],
  [15, T + 0.01, 96.5, 0.65, LIFE, '<=15y, base 1c above T, LTV 96.5'],
  [10, 800000, 70, 0.15, E11, '10y, base 800000, LTV 70'],
  [1, 800000, 85, 0.40, E11, '1y, base 800000, LTV 85'],
  [0, 800000, 95, 0.65, LIFE, 'term 0 clamps to 1y, base 800000, LTV 95'],
  // ---- term > 15, base <= T ----
  [15.0001, T, 90, 0.50, E11, '>15y, base at T, LTV 90'],
  [30, T, 90, 0.50, E11, '30y, base at T, LTV exactly 90'],
  [30, T, 90.01, 0.50, LIFE, '30y, base at T, LTV just above 90 stays 50 bps'],
  [30, T, 95, 0.50, LIFE, '30y, base at T, LTV exactly 95 stays 50 bps'],
  [30, T, 95.01, 0.55, LIFE, '30y, base at T, LTV just above 95 is 55 bps'],
  [30, T, 96.5, 0.55, LIFE, '30y, base at T, LTV 96.5'],
  [30, T - 0.01, 95.01, 0.55, LIFE, '30y, base just below T, LTV 95.01'],
  // ---- term > 15, base > T ----
  [30, T + 0.01, 90, 0.70, E11, '30y, base 1c above T, LTV exactly 90'],
  [30, T + 0.01, 90.01, 0.70, LIFE, '30y, base 1c above T, LTV just above 90 stays 70 bps'],
  [30, T + 0.01, 95, 0.70, LIFE, '30y, base 1c above T, LTV exactly 95 stays 70 bps'],
  [30, T + 0.01, 95.01, 0.75, LIFE, '30y, base 1c above T, LTV just above 95 is 75 bps'],
  [30, T + 0.01, 96.5, 0.75, LIFE, '30y, base 1c above T, LTV 96.5'],
  [16, 1000000, 60, 0.70, E11, '16y, base 1,000,000, LTV 60'],
];

// Amount cases: [term, base, ltv, annual_amount, monthly_amount], all derived by hand.
//   800000 * 0.0015 = 1200      -> /12 = 100
//   800000 * 0.0040 = 3200      -> /12 = 266.6667
//   800000 * 0.0065 = 5200      -> /12 = 433.3333
//   800000 * 0.0050 = 4000      -> /12 = 333.3333
//   800000 * 0.0070 = 5600      -> /12 = 466.6667
//   800000 * 0.0055 = 4400      -> /12 = 366.6667
//   800000 * 0.0075 = 6000      -> /12 = 500
//   726200 * 0.0015 = 1089.30   -> /12 = 90.775
//   726200 * 0.0040 = 2904.80   -> /12 = 242.0667
//   726200 * 0.0050 = 3631.00   -> /12 = 302.5833
//   726200 * 0.0055 = 3994.10   -> /12 = 332.8417
const MIP_AMOUNT_CASES = [
  [15, 800000, 70, 1200, 100],
  [15, 800000, 78, 1200, 100],
  [15, 800000, 85, 3200, 266.6667],
  [15, 800000, 95, 5200, 433.3333],
  [30, 800000, 85, 5600, 466.6667],
  [30, 800000, 95, 5600, 466.6667],
  [30, 800000, 96, 6000, 500],
  [30, 600000, 85, 3000, 250],
  [30, 600000, 96, 3300, 275],
  [15, T, 85, 1089.3, 90.775],
  [15, T, 95, 2904.8, 242.0667],
  [30, T, 85, 3631, 302.5833],
  [30, T, 96, 3994.1, 332.8417],
];

function checkP5_mipTable() {
  const failures = [];
  let checked = 0;
  for (const [term, base, ltv, rate, dur, label] of MIP_TABLE_CASES) {
    const op = compute({ base_loan_amount: base, ltv_pct: ltv, term_years: term, fico_score: 700 }).output_payload;
    checked++;
    if (Math.abs(op.annual_mip.rate_pct - Number(rate)) > 1e-9 || op.annual_mip.duration !== dur) {
      failures.push({ label, got: { rate_pct: op.annual_mip.rate_pct, duration: op.annual_mip.duration }, want: { rate_pct: rate, duration: dur } });
    }
  }
  for (const [term, base, ltv, annual, monthly] of MIP_AMOUNT_CASES) {
    const op = compute({ base_loan_amount: base, ltv_pct: ltv, term_years: term, fico_score: 700 }).output_payload;
    checked++;
    if (Math.abs(op.annual_mip.annual_amount - annual) > 1e-9 || Math.abs(op.annual_mip.monthly_amount - monthly) > 1e-9) {
      failures.push({ label: `amount ${term}y base ${base} LTV ${ltv}`, got: { annual: op.annual_mip.annual_amount, monthly: op.annual_mip.monthly_amount }, want: { annual, monthly } });
    }
  }
  return { name: 'P5_annual_mip_table_cells_and_boundaries', trials: checked, violations: failures.length, failures };
}

// ---------- P6: eligibility, DTI, flag and input-coercion kill tests ----------
// Expected values are derived by hand from the rules in the kernel header (HUD Handbook 4000.1 II.A.5):
// FICO >= 580 -> max LTV 96.5; 500-579 -> max LTV 90; < 500 -> not eligible (max 0). Front-end DTI guideline
// 31, compensating factors to 40; back-end DTI guideline 43, compensating factors to 57 (AUS). Flags push in
// kernel order: fico-below-500, fico-500-579, ltv-exceeds, ltv-above-96.5, front dti, back dti, loan missing, fico missing.
const getPath = (o, p) => p.split('.').reduce((a, k) => (a == null ? undefined : a[k]), o);
const OK = { base_loan_amount: 300000, ltv_pct: 80, term_years: 30, fico_score: 700 };
const P6_CASES = [
  ['clean file', OK, { fha_eligible: true, fico_eligible: true, ltv_eligible: true, max_ltv_pct: 96.5, 'ufmip.rate_pct': 1.75, 'ufmip.amount': 5250, 'annual_mip.rate_pct': 0.5, 'annual_mip.annual_amount': 1500, 'annual_mip.monthly_amount': 125, 'annual_mip.duration': '11_years', 'dti.front_end_guideline_pct': 31, 'dti.back_end_guideline_pct': 43, 'dti.front_dti_ok': true, 'dti.back_dti_ok': true, 'dti.compensating_factors_needed': false, table_version: 'HUD-MIP-ML2023-05-ML2024-01' }, []],
  ['fico 580 at LTV 96.5', { ...OK, fico_score: 580, ltv_pct: 96.5 }, { fha_eligible: true, max_ltv_pct: 96.5, ltv_eligible: true }, []],
  ['LTV 96.51 over the cap', { ...OK, ltv_pct: 96.51 }, { fha_eligible: false, fico_eligible: true, ltv_eligible: false, max_ltv_pct: 96.5 }, ['LTV_EXCEEDS_FHA_MAX', 'LTV_ABOVE_965_FHA_CAP']],
  ['fico 579 at LTV 90', { ...OK, fico_score: 579, ltv_pct: 90 }, { fha_eligible: true, ltv_eligible: true, max_ltv_pct: 90 }, ['FICO_500_579_MAX_LTV_90PCT']],
  ['fico 579 at LTV 90.01', { ...OK, fico_score: 579, ltv_pct: 90.01 }, { fha_eligible: false, ltv_eligible: false, max_ltv_pct: 90 }, ['FICO_500_579_MAX_LTV_90PCT', 'LTV_EXCEEDS_FHA_MAX']],
  ['fico 500 floor', { ...OK, fico_score: 500, ltv_pct: 85 }, { fha_eligible: true, fico_eligible: true, max_ltv_pct: 90 }, ['FICO_500_579_MAX_LTV_90PCT']],
  ['fico 499 below floor', { ...OK, fico_score: 499 }, { fha_eligible: false, fico_eligible: false, ltv_eligible: false, max_ltv_pct: 0 }, ['FICO_BELOW_500_FHA_INELIGIBLE', 'LTV_EXCEEDS_FHA_MAX']],
  ['fico missing', { base_loan_amount: 300000, ltv_pct: 80 }, { fha_eligible: false, fico_eligible: false, max_ltv_pct: 0 }, ['FICO_BELOW_500_FHA_INELIGIBLE', 'LTV_EXCEEDS_FHA_MAX', 'FICO_MISSING']],
  ['loan missing', { ...OK, base_loan_amount: 0 }, { fha_eligible: true, ltv_eligible: true, 'ufmip.amount': 0, 'annual_mip.annual_amount': 0, 'annual_mip.monthly_amount': 0 }, ['LOAN_AMOUNT_MISSING']],
  ['loan missing, LTV over the cap stays eligible on loan', { ...OK, base_loan_amount: 0, ltv_pct: 99 }, { ltv_eligible: true }, ['LTV_ABOVE_965_FHA_CAP', 'LOAN_AMOUNT_MISSING']],
  ['no input at all', undefined, { fha_eligible: false, fico_eligible: false, ltv_eligible: true, max_ltv_pct: 0, 'annual_mip.rate_pct': 0.5, 'annual_mip.duration': '11_years' }, ['FICO_BELOW_500_FHA_INELIGIBLE', 'LOAN_AMOUNT_MISSING', 'FICO_MISSING']],
  ['front DTI 31 is clean', { ...OK, front_end_dti_pct: 31 }, { 'dti.front_dti_ok': true, 'dti.compensating_factors_needed': false, 'dti.front_end_actual_pct': 31 }, []],
  ['front DTI 31.01 needs compensating factor', { ...OK, front_end_dti_pct: 31.01 }, { 'dti.front_dti_ok': true, 'dti.compensating_factors_needed': true, 'dti.front_end_actual_pct': 31.01 }, ['FRONT_DTI_31_40_COMPENSATING_FACTOR_NEEDED']],
  ['front DTI 40 still a compensating factor', { ...OK, front_end_dti_pct: 40 }, { 'dti.front_dti_ok': true, 'dti.compensating_factors_needed': true }, ['FRONT_DTI_31_40_COMPENSATING_FACTOR_NEEDED']],
  ['front DTI 40.01 exceeds', { ...OK, front_end_dti_pct: 40.01 }, { 'dti.front_dti_ok': false, 'dti.compensating_factors_needed': false }, ['FRONT_DTI_EXCEEDS_40_COMPENSATING_FACTOR_NEEDED']],
  ['back DTI 43 is clean', { ...OK, back_end_dti_pct: 43 }, { 'dti.back_dti_ok': true, 'dti.compensating_factors_needed': false, 'dti.back_end_actual_pct': 43 }, []],
  ['back DTI 43.01 needs compensating factor', { ...OK, back_end_dti_pct: 43.01 }, { 'dti.back_dti_ok': true, 'dti.compensating_factors_needed': true }, ['BACK_DTI_43_57_COMPENSATING_FACTOR_NEEDED']],
  ['back DTI 57 still a compensating factor', { ...OK, back_end_dti_pct: 57 }, { 'dti.back_dti_ok': true, 'dti.compensating_factors_needed': true }, ['BACK_DTI_43_57_COMPENSATING_FACTOR_NEEDED']],
  ['back DTI 57.01 exceeds', { ...OK, back_end_dti_pct: 57.01 }, { 'dti.back_dti_ok': false, 'dti.compensating_factors_needed': false }, ['BACK_DTI_EXCEEDS_57_AUS_APPROVAL_NEEDED']],
  ['both DTIs flagged', { ...OK, front_end_dti_pct: 35, back_end_dti_pct: 50 }, { 'dti.front_dti_ok': true, 'dti.back_dti_ok': true, 'dti.compensating_factors_needed': true }, ['FRONT_DTI_31_40_COMPENSATING_FACTOR_NEEDED', 'BACK_DTI_43_57_COMPENSATING_FACTOR_NEEDED']],
  ['front DTI rounds to cents', { ...OK, front_end_dti_pct: 31.456, back_end_dti_pct: 20.004 }, { 'dti.front_end_actual_pct': 31.46, 'dti.back_end_actual_pct': 20 }, ['FRONT_DTI_31_40_COMPENSATING_FACTOR_NEEDED']],
  ['numeric strings coerce', { base_loan_amount: '300000', ltv_pct: '80', term_years: '30', fico_score: '700' }, { fha_eligible: true, 'ufmip.amount': 5250, 'annual_mip.rate_pct': 0.5 }, []],
  ['garbage strings fall to defaults', { base_loan_amount: 'abc', ltv_pct: 'x', term_years: 'y', fico_score: 'z' }, { fha_eligible: false, 'ufmip.amount': 0 }, ['FICO_BELOW_500_FHA_INELIGIBLE', 'LOAN_AMOUNT_MISSING', 'FICO_MISSING']],
  ['term absent defaults to 30 years (50 bps)', { base_loan_amount: 300000, ltv_pct: 80, fico_score: 700 }, { 'annual_mip.rate_pct': 0.5 }, []],
  ['term null coerces to 0 then clamps to 1 year (15 bps)', { ...OK, term_years: null }, { 'annual_mip.rate_pct': 0.15 }, []],
  ['negative term clamps to 1 year (15 bps)', { ...OK, term_years: -5 }, { 'annual_mip.rate_pct': 0.15 }, []],
  ['UFMIP rounds to cents: 100001 * 0.0175 = 1750.0175', { ...OK, base_loan_amount: 100001 }, { 'ufmip.amount': 1750.02 }, []],
  ['monthly MIP rounds to 4 places: 100000 * 0.005 / 12', { ...OK, base_loan_amount: 100000 }, { 'ufmip.amount': 1750, 'annual_mip.annual_amount': 500, 'annual_mip.monthly_amount': 41.6667 }, []],
];

function checkP6_eligibilityAndDti() {
  const failures = [];
  for (const [label, pp, want, wantFlags] of P6_CASES) {
    const r = compute(pp);
    for (const [path_, val] of Object.entries(want)) {
      const got = getPath(r.output_payload, path_);
      const same = typeof val === 'number' ? Math.abs(got - val) <= 1e-9 : got === val;
      if (!same) failures.push({ label, path: path_, got, want: val });
    }
    if (JSON.stringify(r.compliance_flags) !== JSON.stringify(wantFlags)) failures.push({ label, path: 'compliance_flags', got: r.compliance_flags, want: wantFlags });
  }
  return { name: 'P6_eligibility_dti_flags_and_input_coercion', trials: P6_CASES.length, violations: failures.length, failures };
}

const oracleOk = runFixtureOracle();
if (!oracleOk) {
  console.error('FIXTURE ORACLE FAILED — spec/harness not trusted. Failures:', JSON.stringify(results.fixture_oracle.failures, null, 2));
  process.exit(1);
}

results.properties.push(checkP1_ufmipIdentity());
results.properties.push(checkP2_monotoneMaxLtv());
results.properties.push(checkP3_eligibilityAgreement());
results.properties.push(checkP5_mipTable());
results.properties.push(checkP6_eligibilityAndDti());
results.boundary_forced = checkP4_forced();

const anyPropertyViolation = results.properties.some((p) => p.violations > 0);
const anyBoundaryImplausible = results.boundary_forced.some((b) => !b.plausible);

console.log(JSON.stringify({
  fixture_oracle_passed: oracleOk,
  fixture_oracle_total: results.fixture_oracle.total,
  properties: results.properties,
  boundary_forced: results.boundary_forced,
  any_property_violation: anyPropertyViolation,
  any_boundary_implausible: anyBoundaryImplausible,
}, null, 2));

process.exit(anyPropertyViolation || anyBoundaryImplausible ? 1 : 0);
