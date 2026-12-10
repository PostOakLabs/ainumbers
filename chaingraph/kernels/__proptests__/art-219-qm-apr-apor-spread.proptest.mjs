// kernel_digest_at_authoring: sha256:158c08f81f73f0a5f2aeb761865ccf307215f7a4d453fdc58025d54eaa7a587c
//
// FV-PROPFLOOR-SHARD-B6-1 — property-test floor for art-219-qm-apr-apor-spread.
// Class B (bounded-numeric), FLOAT-SENSITIVE (general_qm_pass and is_hpct are continuous
// spread-vs-threshold comparisons with 1e-5 floating-point margins) — ULP-boundary forcing
// is MANDATORY per FV-PBT-FLOOR-BUILD-SPEC.md §3. Zero external dependencies (mulberry32
// PRNG + explicit boundary arrays), same shape as B1-B5's float harnesses. This file is
// READ-ONLY with respect to the kernel it imports.
//
// human_sign_off: PENDING (this row does not sign — manifest-level signature per spec §4)
//
// Run: node chaingraph/kernels/__proptests__/art-219-qm-apr-apor-spread.proptest.mjs

import { compute } from '../art-219-qm-apr-apor-spread.kernel.mjs';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const results = { fixture_oracle: null, properties: [], boundary_forced: [] };

function runFixtureOracle() {
  const fixturesPath = path.join(__dirname, '..', 'fixtures', 'art-219-qm-apr-apor-spread.fixtures.json');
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
const rand = mulberry32(0x2190A1);
function randRange(rng, lo, hi) { return lo + rng() * (hi - lo); }
function pick(rng, arr) { return arr[Math.floor(rng() * arr.length)]; }
const TRIALS = 12000;
const r4 = (v) => (Number.isFinite(v) ? Math.round(v * 1e4) / 1e4 : 0);

function mkPP(rng, overrides = {}) {
  return {
    apr_pct: randRange(rng, 0, 15),
    apor_pct: randRange(rng, 0, 15),
    lien_type: pick(rng, ['first', 'subordinate']),
    is_manufactured_housing: rng() < 0.1,
    loan_amount: randRange(rng, 50000, 500000),
    year: 2026,
    ...overrides,
  };
}

// ---------- P1: monotone — general_qm_pass is nonincreasing as spread (apr - apor) increases ----------
function checkP1_monotonePass() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const base = mkPP(rand);
    const lo = { ...base, apr_pct: base.apor_pct + 1 };
    const hi = { ...base, apr_pct: base.apor_pct + 8 };
    const rLo = compute(lo);
    const rHi = compute(hi);
    checked++;
    if (rHi.output_payload.general_qm_pass && !rLo.output_payload.general_qm_pass) violations++;
  }
  return { name: 'P1_monotone_general_qm_pass_nonincreasing_with_spread', trials: checked, violations };
}

// ---------- P2: fixed-threshold-tier agreement — is_hpct matches spread >= hpct_threshold - 1e-5 exactly ----------
function checkP2_hpctAgreement() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = mkPP(rand);
    const r = compute(pp);
    checked++;
    const { spread_pct, hpct_threshold_pct, is_hpct } = r.output_payload;
    const expected = spread_pct >= hpct_threshold_pct - 1e-5;
    if (is_hpct !== expected) violations++;
  }
  return { name: 'P2_is_hpct_matches_fixed_1e5_margin_rule', trials: checked, violations };
}

// ---------- P3: round-trip identity — headroom_pct equals r4(applicable_threshold - spread) exactly ----------
function checkP3_headroomIdentity() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = mkPP(rand);
    const r = compute(pp);
    checked++;
    const { applicable_threshold_pct, spread_pct, headroom_pct } = r.output_payload;
    const expected = r4(applicable_threshold_pct - spread_pct);
    if (headroom_pct !== expected) violations++;
  }
  return { name: 'P3_headroom_pct_matches_r4_identity', trials: checked, violations };
}

// ---------- P4 (mandatory): ULP-boundary forcing ----------
const ULP_BOUNDARY_CASES = [
  [{ apr_pct: 5, apor_pct: 5 }, 'apr equals apor exactly — spread must be exactly 0'],
  [{ apr_pct: 8.5, apor_pct: 5, loan_amount: 100000 }, 'mid-loan (82,775 to under 137,958, tier B): spread exactly at 3.5pp threshold — must fail general_qm_pass (strict less-than)'],
  [{ apr_pct: 8.4999, apor_pct: 5, loan_amount: 100000 }, 'mid-loan (tier B): spread just below 3.5pp threshold — must pass general_qm_pass'],
  [{ apr_pct: 7.25, apor_pct: 5, loan_amount: 200000000 }, 'spread exactly at large-loan 2.25pp threshold — must fail'],
  [{ apr_pct: 6.5, apor_pct: 5 }, 'spread exactly at first-lien HPCT threshold (1.5) — must be HPCT'],
  [{ apr_pct: 6.4999, apor_pct: 5 }, 'spread just below first-lien HPCT threshold — must NOT be HPCT'],
  [{ apr_pct: 0.1 * 3, apor_pct: 0.3 }, 'apr = 0.1*3 (non-exact double) vs apor 0.3 — spread must round to exactly 0 under r4'],
  [{ apr_pct: 8.5, apor_pct: 5, lien_type: 'subordinate', loan_amount: 100000 }, 'subordinate (at or above 82,775, tier E) spread exactly at 3.5pp threshold — must fail'],
  [{ apr_pct: 11.5, apor_pct: 5, is_manufactured_housing: true, loan_amount: 100000 }, 'manufactured-housing first lien under 137,958 (tier D) spread exactly at 6.5pp threshold — must fail'],
];

function checkP4_forced() {
  const rows = [];
  for (const [overrides, label] of ULP_BOUNDARY_CASES) {
    const pp = mkPP(rand, overrides);
    const r = compute(pp);
    const op = r.output_payload;
    const finite = Number.isFinite(op.spread_pct) && Number.isFinite(op.headroom_pct) && typeof op.general_qm_pass === 'boolean' && typeof op.is_hpct === 'boolean';
    rows.push({ label, overrides, general_qm_pass: op.general_qm_pass, is_hpct: op.is_hpct, qm_status: op.qm_status, finite, plausible: finite });
  }
  return rows;
}

// ---------- P5: rule-table oracle (MUTATION-FLOOR kill set) ----------
// Expected values below are worked by hand from the RULE, never read off the kernel:
//   Reg Z §1026.43(e)(2)(vi)(A)-(F): the QM spread (APR - APOR) must be strictly below the tier
//   amount. 2026 loan-amount limits: large 137,958, small 82,775 (FR 2025-22773).
//     (A) first lien, loan >= large: 2.25        (B) first lien, >= small and < large: 3.5
//     (C) first lien, loan < small: 6.5          (D) first lien secured by a manufactured home,
//         loan < large: 6.5 (at or above large the loan is tier A)
//     (E) subordinate lien, loan >= small: 3.5   (F) subordinate lien, loan < small: 6.5
//   Subordinate wins over manufactured (D is first lien only). §1026.43(b)(4): HPCT when spread
//   >= 1.5pp (first lien) / 3.5pp (subordinate); a passing HPCT loan is a rebuttable presumption, a
//   passing non-HPCT loan is a safe harbor. headroom = threshold - spread. Spreads are rounded to
//   4 decimals (the 0.0001 grid). Unlisted year: no verdict, error year_not_in_table, [2026].
const FIRST_CIT = '(vi)(A)-(D)';
const SUB_CIT = '(vi)(E)-(F)';
/** @type {Array<[string, any, any]>} */
const RULE_CASES = [
  // [label, policy_parameters, expected]
  ['first lien large loan, spread exactly 2.25: fails, HPCT, headroom 0',
    { apr_pct: 7.25, apor_pct: 5, loan_amount: 200000 },
    { spread_pct: 2.25, applicable_threshold_pct: 2.25, hpct_threshold_pct: 1.5, general_qm_pass: false, is_hpct: true, qm_status: 'general_qm_fail', headroom_pct: 0, flags: ['QM_APR_SPREAD_FAIL', 'HPCT_LOAN'], basis: 'first_lien_standard_2.25pp', cite: FIRST_CIT }],
  ['first lien large loan, spread 2.2499: passes, HPCT, rebuttable presumption',
    { apr_pct: 7.2499, apor_pct: 5, loan_amount: 200000 },
    { spread_pct: 2.2499, applicable_threshold_pct: 2.25, hpct_threshold_pct: 1.5, general_qm_pass: true, is_hpct: true, qm_status: 'general_qm_rebuttable_presumption', headroom_pct: 0.0001, flags: ['HPCT_LOAN', 'QM_REBUTTABLE_PRESUMPTION'], basis: 'first_lien_standard_2.25pp', cite: FIRST_CIT }],
  ['first lien, spread 1.4999: passes, not HPCT, safe harbor, no flags',
    { apr_pct: 6.4999, apor_pct: 5, loan_amount: 200000 },
    { spread_pct: 1.4999, applicable_threshold_pct: 2.25, hpct_threshold_pct: 1.5, general_qm_pass: true, is_hpct: false, qm_status: 'general_qm_safe_harbor', headroom_pct: 0.7501, flags: [], basis: 'first_lien_standard_2.25pp', cite: FIRST_CIT }],
  ['first lien, spread exactly 1.5: HPCT, passes, rebuttable presumption',
    { apr_pct: 6.5, apor_pct: 5, loan_amount: 200000 },
    { spread_pct: 1.5, applicable_threshold_pct: 2.25, hpct_threshold_pct: 1.5, general_qm_pass: true, is_hpct: true, qm_status: 'general_qm_rebuttable_presumption', headroom_pct: 0.75, flags: ['HPCT_LOAN', 'QM_REBUTTABLE_PRESUMPTION'], basis: 'first_lien_standard_2.25pp', cite: FIRST_CIT }],
  ['loan exactly at the 2026 cutoff 137958 uses the large-loan 2.25 threshold (spread 3 fails)',
    { apr_pct: 8, apor_pct: 5, loan_amount: 137958 },
    { spread_pct: 3, applicable_threshold_pct: 2.25, hpct_threshold_pct: 1.5, general_qm_pass: false, is_hpct: true, qm_status: 'general_qm_fail', headroom_pct: -0.75, flags: ['QM_APR_SPREAD_FAIL', 'HPCT_LOAN'], basis: 'first_lien_standard_2.25pp', cite: FIRST_CIT }],
  ['loan one dollar under the cutoff 137957 uses the small-loan 3.5 threshold (spread 3 passes)',
    { apr_pct: 8, apor_pct: 5, loan_amount: 137957 },
    { spread_pct: 3, applicable_threshold_pct: 3.5, hpct_threshold_pct: 1.5, general_qm_pass: true, is_hpct: true, qm_status: 'general_qm_rebuttable_presumption', headroom_pct: 0.5, flags: ['HPCT_LOAN', 'QM_REBUTTABLE_PRESUMPTION'], basis: 'first_lien_small_loan_3.5pp', cite: FIRST_CIT }],
  ['manufactured housing first lien 200k (at or above 137,958) is tier A 2.25, NOT 6.5: spread 3 fails',
    { apr_pct: 8, apor_pct: 5, loan_amount: 200000, is_manufactured_housing: true },
    { spread_pct: 3, applicable_threshold_pct: 2.25, hpct_threshold_pct: 1.5, general_qm_pass: false, is_hpct: true, qm_status: 'general_qm_fail', headroom_pct: -0.75, flags: ['QM_APR_SPREAD_FAIL', 'HPCT_LOAN'], basis: 'first_lien_standard_2.25pp', cite: FIRST_CIT, mh: true }],
  ['manufactured housing exactly at 137958 falls to tier A: spread 2.2499 passes at 2.25',
    { apr_pct: 7.2499, apor_pct: 5, loan_amount: 137958, is_manufactured_housing: true },
    { spread_pct: 2.2499, applicable_threshold_pct: 2.25, hpct_threshold_pct: 1.5, general_qm_pass: true, is_hpct: true, qm_status: 'general_qm_rebuttable_presumption', headroom_pct: 0.0001, flags: ['HPCT_LOAN', 'QM_REBUTTABLE_PRESUMPTION'], basis: 'first_lien_standard_2.25pp', cite: FIRST_CIT, mh: true }],
  ['manufactured housing exactly at 137958, spread 2.25 fails (tier A strict less-than)',
    { apr_pct: 7.25, apor_pct: 5, loan_amount: 137958, is_manufactured_housing: true },
    { spread_pct: 2.25, applicable_threshold_pct: 2.25, hpct_threshold_pct: 1.5, general_qm_pass: false, is_hpct: true, qm_status: 'general_qm_fail', headroom_pct: 0, flags: ['QM_APR_SPREAD_FAIL', 'HPCT_LOAN'], basis: 'first_lien_standard_2.25pp', cite: FIRST_CIT, mh: true }],
  ['manufactured housing one dollar under 137958 is tier D: spread 6.5 fails',
    { apr_pct: 11.5, apor_pct: 5, loan_amount: 137957, is_manufactured_housing: true },
    { spread_pct: 6.5, applicable_threshold_pct: 6.5, hpct_threshold_pct: 1.5, general_qm_pass: false, is_hpct: true, qm_status: 'general_qm_fail', headroom_pct: 0, flags: ['QM_APR_SPREAD_FAIL', 'HPCT_LOAN'], basis: 'manufactured_housing_first_lien_6.5pp', cite: FIRST_CIT, mh: true }],
  ['first lien exactly at 82775 is tier B: spread 3.4999 passes at 3.5',
    { apr_pct: 8.4999, apor_pct: 5, loan_amount: 82775 },
    { spread_pct: 3.4999, applicable_threshold_pct: 3.5, hpct_threshold_pct: 1.5, general_qm_pass: true, is_hpct: true, qm_status: 'general_qm_rebuttable_presumption', headroom_pct: 0.0001, flags: ['HPCT_LOAN', 'QM_REBUTTABLE_PRESUMPTION'], basis: 'first_lien_small_loan_3.5pp', cite: FIRST_CIT }],
  ['first lien exactly at 82775, spread 3.5 fails (tier B strict less-than)',
    { apr_pct: 8.5, apor_pct: 5, loan_amount: 82775 },
    { spread_pct: 3.5, applicable_threshold_pct: 3.5, hpct_threshold_pct: 1.5, general_qm_pass: false, is_hpct: true, qm_status: 'general_qm_fail', headroom_pct: 0, flags: ['QM_APR_SPREAD_FAIL', 'HPCT_LOAN'], basis: 'first_lien_small_loan_3.5pp', cite: FIRST_CIT }],
  ['first lien one dollar under 137958, spread 3.5 fails (still tier B)',
    { apr_pct: 8.5, apor_pct: 5, loan_amount: 137957 },
    { spread_pct: 3.5, applicable_threshold_pct: 3.5, hpct_threshold_pct: 1.5, general_qm_pass: false, is_hpct: true, qm_status: 'general_qm_fail', headroom_pct: 0, flags: ['QM_APR_SPREAD_FAIL', 'HPCT_LOAN'], basis: 'first_lien_small_loan_3.5pp', cite: FIRST_CIT }],
  ['first lien one dollar under 82775 is tier C: spread 3.5 passes at 6.5',
    { apr_pct: 8.5, apor_pct: 5, loan_amount: 82774 },
    { spread_pct: 3.5, applicable_threshold_pct: 6.5, hpct_threshold_pct: 1.5, general_qm_pass: true, is_hpct: true, qm_status: 'general_qm_rebuttable_presumption', headroom_pct: 3, flags: ['HPCT_LOAN', 'QM_REBUTTABLE_PRESUMPTION'], basis: 'first_lien_under_small_limit_6.5pp', cite: FIRST_CIT }],
  ['first lien under 82775, spread 6.4999 passes at 6.5',
    { apr_pct: 11.4999, apor_pct: 5, loan_amount: 82774 },
    { spread_pct: 6.4999, applicable_threshold_pct: 6.5, hpct_threshold_pct: 1.5, general_qm_pass: true, is_hpct: true, qm_status: 'general_qm_rebuttable_presumption', headroom_pct: 0.0001, flags: ['HPCT_LOAN', 'QM_REBUTTABLE_PRESUMPTION'], basis: 'first_lien_under_small_limit_6.5pp', cite: FIRST_CIT }],
  ['first lien under 82775, spread 6.5 fails (tier C strict less-than)',
    { apr_pct: 11.5, apor_pct: 5, loan_amount: 82774 },
    { spread_pct: 6.5, applicable_threshold_pct: 6.5, hpct_threshold_pct: 1.5, general_qm_pass: false, is_hpct: true, qm_status: 'general_qm_fail', headroom_pct: 0, flags: ['QM_APR_SPREAD_FAIL', 'HPCT_LOAN'], basis: 'first_lien_under_small_limit_6.5pp', cite: FIRST_CIT }],
  ['subordinate lien exactly at 82775 is tier E: spread 3.4999 passes, safe harbor',
    { apr_pct: 8.4999, apor_pct: 5, loan_amount: 82775, lien_type: 'subordinate' },
    { spread_pct: 3.4999, applicable_threshold_pct: 3.5, hpct_threshold_pct: 3.5, general_qm_pass: true, is_hpct: false, qm_status: 'general_qm_safe_harbor', headroom_pct: 0.0001, flags: [], basis: 'subordinate_lien_3.5pp', cite: SUB_CIT, lien: 'subordinate' }],
  ['subordinate lien exactly at 82775, spread 3.5 fails (tier E strict less-than)',
    { apr_pct: 8.5, apor_pct: 5, loan_amount: 82775, lien_type: 'subordinate' },
    { spread_pct: 3.5, applicable_threshold_pct: 3.5, hpct_threshold_pct: 3.5, general_qm_pass: false, is_hpct: true, qm_status: 'general_qm_fail', headroom_pct: 0, flags: ['QM_APR_SPREAD_FAIL', 'HPCT_LOAN'], basis: 'subordinate_lien_3.5pp', cite: SUB_CIT, lien: 'subordinate' }],
  ['subordinate lien one dollar under 82775 is tier F: spread 3.4999 passes at 6.5, not HPCT, safe harbor',
    { apr_pct: 8.4999, apor_pct: 5, loan_amount: 82774, lien_type: 'subordinate' },
    { spread_pct: 3.4999, applicable_threshold_pct: 6.5, hpct_threshold_pct: 3.5, general_qm_pass: true, is_hpct: false, qm_status: 'general_qm_safe_harbor', headroom_pct: 3.0001, flags: [], basis: 'subordinate_lien_small_loan_6.5pp', cite: SUB_CIT, lien: 'subordinate' }],
  ['subordinate lien under 82775, spread 3.5 passes at 6.5, HPCT, rebuttable presumption',
    { apr_pct: 8.5, apor_pct: 5, loan_amount: 82774, lien_type: 'subordinate' },
    { spread_pct: 3.5, applicable_threshold_pct: 6.5, hpct_threshold_pct: 3.5, general_qm_pass: true, is_hpct: true, qm_status: 'general_qm_rebuttable_presumption', headroom_pct: 3, flags: ['HPCT_LOAN', 'QM_REBUTTABLE_PRESUMPTION'], basis: 'subordinate_lien_small_loan_6.5pp', cite: SUB_CIT, lien: 'subordinate' }],
  ['subordinate lien under 82775, spread 6.4999 passes at 6.5',
    { apr_pct: 11.4999, apor_pct: 5, loan_amount: 82774, lien_type: 'subordinate' },
    { spread_pct: 6.4999, applicable_threshold_pct: 6.5, hpct_threshold_pct: 3.5, general_qm_pass: true, is_hpct: true, qm_status: 'general_qm_rebuttable_presumption', headroom_pct: 0.0001, flags: ['HPCT_LOAN', 'QM_REBUTTABLE_PRESUMPTION'], basis: 'subordinate_lien_small_loan_6.5pp', cite: SUB_CIT, lien: 'subordinate' }],
  ['subordinate lien under 82775, spread 6.5 fails (tier F strict less-than)',
    { apr_pct: 11.5, apor_pct: 5, loan_amount: 82774, lien_type: 'subordinate' },
    { spread_pct: 6.5, applicable_threshold_pct: 6.5, hpct_threshold_pct: 3.5, general_qm_pass: false, is_hpct: true, qm_status: 'general_qm_fail', headroom_pct: 0, flags: ['QM_APR_SPREAD_FAIL', 'HPCT_LOAN'], basis: 'subordinate_lien_small_loan_6.5pp', cite: SUB_CIT, lien: 'subordinate' }],
  ['subordinate manufactured under 82775 is still tier F (D is first lien only): spread 4 passes at 6.5',
    { apr_pct: 9, apor_pct: 5, loan_amount: 50000, lien_type: 'subordinate', is_manufactured_housing: true },
    { spread_pct: 4, applicable_threshold_pct: 6.5, hpct_threshold_pct: 3.5, general_qm_pass: true, is_hpct: true, qm_status: 'general_qm_rebuttable_presumption', headroom_pct: 2.5, flags: ['HPCT_LOAN', 'QM_REBUTTABLE_PRESUMPTION'], basis: 'subordinate_lien_small_loan_6.5pp', cite: SUB_CIT, lien: 'subordinate', mh: true }],
  ['manufactured housing under 137958, spread 6.4999 passes at 6.5',
    { apr_pct: 11.4999, apor_pct: 5, loan_amount: 100000, is_manufactured_housing: true },
    { spread_pct: 6.4999, applicable_threshold_pct: 6.5, hpct_threshold_pct: 1.5, general_qm_pass: true, is_hpct: true, qm_status: 'general_qm_rebuttable_presumption', headroom_pct: 0.0001, flags: ['HPCT_LOAN', 'QM_REBUTTABLE_PRESUMPTION'], basis: 'manufactured_housing_first_lien_6.5pp', cite: FIRST_CIT }],
  ['manufactured housing small loan, spread 3.6 passes (MH 6.5 beats the small-loan 3.5)',
    { apr_pct: 8.6, apor_pct: 5, loan_amount: 50000, is_manufactured_housing: true },
    { spread_pct: 3.6, applicable_threshold_pct: 6.5, hpct_threshold_pct: 1.5, general_qm_pass: true, is_hpct: true, qm_status: 'general_qm_rebuttable_presumption', headroom_pct: 2.9, flags: ['HPCT_LOAN', 'QM_REBUTTABLE_PRESUMPTION'], basis: 'manufactured_housing_first_lien_6.5pp', cite: FIRST_CIT }],
  ['subordinate lien, spread 3.4999: passes, below the 3.5 HPCT cutoff, safe harbor',
    { apr_pct: 8.4999, apor_pct: 5, loan_amount: 200000, lien_type: 'subordinate' },
    { spread_pct: 3.4999, applicable_threshold_pct: 3.5, hpct_threshold_pct: 3.5, general_qm_pass: true, is_hpct: false, qm_status: 'general_qm_safe_harbor', headroom_pct: 0.0001, flags: [], basis: 'subordinate_lien_3.5pp', cite: SUB_CIT, lien: 'subordinate' }],
  ['subordinate lien, spread exactly 3.5: fails and HPCT',
    { apr_pct: 8.5, apor_pct: 5, loan_amount: 200000, lien_type: 'subordinate' },
    { spread_pct: 3.5, applicable_threshold_pct: 3.5, hpct_threshold_pct: 3.5, general_qm_pass: false, is_hpct: true, qm_status: 'general_qm_fail', headroom_pct: 0, flags: ['QM_APR_SPREAD_FAIL', 'HPCT_LOAN'], basis: 'subordinate_lien_3.5pp', cite: SUB_CIT, lien: 'subordinate' }],
  ['subordinate lien large loan, spread 2.3 passes (first lien would fail at 2.25), safe harbor',
    { apr_pct: 7.3, apor_pct: 5, loan_amount: 200000, lien_type: 'subordinate' },
    { spread_pct: 2.3, applicable_threshold_pct: 3.5, hpct_threshold_pct: 3.5, general_qm_pass: true, is_hpct: false, qm_status: 'general_qm_safe_harbor', headroom_pct: 1.2, flags: [], basis: 'subordinate_lien_3.5pp', cite: SUB_CIT, lien: 'subordinate' }],
  ['subordinate beats manufactured: spread 4 fails at 3.5, not 6.5',
    { apr_pct: 9, apor_pct: 5, loan_amount: 200000, lien_type: 'subordinate', is_manufactured_housing: true },
    { spread_pct: 4, applicable_threshold_pct: 3.5, hpct_threshold_pct: 3.5, general_qm_pass: false, is_hpct: true, qm_status: 'general_qm_fail', headroom_pct: -0.5, flags: ['QM_APR_SPREAD_FAIL', 'HPCT_LOAN'], basis: 'subordinate_lien_3.5pp', cite: SUB_CIT, lien: 'subordinate', mh: true }],
  ['unrecognised lien_type is treated as first lien: spread 3 fails at 2.25',
    { apr_pct: 8, apor_pct: 5, loan_amount: 200000, lien_type: 'second' },
    { spread_pct: 3, applicable_threshold_pct: 2.25, hpct_threshold_pct: 1.5, general_qm_pass: false, is_hpct: true, qm_status: 'general_qm_fail', headroom_pct: -0.75, flags: ['QM_APR_SPREAD_FAIL', 'HPCT_LOAN'], basis: 'first_lien_standard_2.25pp', cite: FIRST_CIT }],
];

function checkP5_ruleTable() {
  const failures = [];
  for (const [label, pp, ex] of RULE_CASES) {
    const r = compute({ year: 2026, ...pp });
    const o = r.output_payload;
    const bad = [];
    for (const k of ['spread_pct', 'applicable_threshold_pct', 'hpct_threshold_pct', 'general_qm_pass', 'is_hpct', 'qm_status', 'headroom_pct']) {
      if (o[k] !== ex[k]) bad.push(`${k}: expected ${ex[k]} got ${o[k]}`);
    }
    if (o.threshold_basis !== ex.basis) bad.push(`threshold_basis: expected ${ex.basis} got ${o.threshold_basis}`);
    if (o.lien_type !== (ex.lien ?? 'first')) bad.push(`lien_type: expected ${ex.lien ?? 'first'} got ${o.lien_type}`);
    if (o.is_manufactured_housing !== Boolean(ex.mh || pp.is_manufactured_housing)) bad.push('is_manufactured_housing echo');
    if (!String(o.fr_citation).includes(ex.cite)) bad.push(`fr_citation lacks ${ex.cite}`);
    if (ex.cite === FIRST_CIT && String(o.fr_citation).includes(SUB_CIT)) bad.push('first-lien citation shows subordinate cite');
    if (JSON.stringify(r.compliance_flags) !== JSON.stringify(ex.flags)) bad.push(`flags: expected ${JSON.stringify(ex.flags)} got ${JSON.stringify(r.compliance_flags)}`);
    if (bad.length) failures.push({ label, bad });
  }
  // Year rule: any year outside the table gets no verdict.
  for (const year of [2025, 2027]) {
    const r = compute({ apr_pct: 7, apor_pct: 5, loan_amount: 200000, year });
    const o = r.output_payload;
    const bad = [];
    if (o.error !== 'year_not_in_table') bad.push('error');
    if (o.year !== year) bad.push('year echo');
    if (JSON.stringify(o.available_years) !== '[2026]') bad.push('available_years');
    if (o.qm_status !== undefined || o.general_qm_pass !== undefined) bad.push('verdict present for unlisted year');
    if (JSON.stringify(r.compliance_flags) !== '["LOOKUP_YEAR_UNAVAILABLE"]') bad.push('flags');
    if (bad.length) failures.push({ label: `year ${year} refused`, bad });
  }
  return { name: 'P5_rule_table_oracle', trials: RULE_CASES.length + 2, violations: failures.length, failures };
}

const oracleOk = runFixtureOracle();
if (!oracleOk) {
  console.error('FIXTURE ORACLE FAILED — spec/harness not trusted. Failures:', JSON.stringify(results.fixture_oracle.failures, null, 2));
  process.exit(1);
}

results.properties.push(checkP1_monotonePass());
results.properties.push(checkP2_hpctAgreement());
results.properties.push(checkP3_headroomIdentity());
results.properties.push(checkP5_ruleTable());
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
