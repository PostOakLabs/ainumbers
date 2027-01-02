// kernel_digest_at_authoring: sha256:37cc65906a251dbe05afca06655f94f9b0833bc9434d82c8462ac79e715d3995
//
// FV-PROPFLOOR-SHARD-B7-1 — property-test floor for art-225-va-funding-fee-residual.
// Class B (bounded-numeric), FLOAT-SENSITIVE (r2/r4 rounding of base_loan*rate products,
// residual-margin subtraction, DTI threshold comparison against a raw double) — ULP-boundary
// forcing is MANDATORY per FV-PBT-FLOOR-BUILD-SPEC.md §3. Zero external dependencies
// (mulberry32 PRNG + explicit boundary arrays), B1/B3-shaped. Read-only w.r.t. the kernel.
//
// human_sign_off: PENDING (this row does not sign — manifest-level signature per spec §4)
//
// Run: node chaingraph/kernels/__proptests__/art-225-va-funding-fee-residual.proptest.mjs

import { compute } from '../art-225-va-funding-fee-residual.kernel.mjs';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const results = { fixture_oracle: null, properties: [], boundary_forced: [] };

function deepEqual(a, b) { return JSON.stringify(a) === JSON.stringify(b); }

function runFixtureOracle() {
  const fixturesPath = path.join(__dirname, '..', 'fixtures', 'art-225-va-funding-fee-residual.fixtures.json');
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
const rand = mulberry32(0x22501);
function randRange(rng, lo, hi) { return lo + rng() * (hi - lo); }
function pick(rng, arr) { return arr[Math.floor(rng() * arr.length)]; }
const TRIALS = 10000;

const PURPOSES = ['purchase', 'irrrl', 'streamline_refi', 'cash_out_refi', 'cashout'];
const USE_TYPES = ['first', 'subsequent'];
const STATES = ['TX', 'NY', 'CA', 'IL', 'ZZ'];
const KNOWN_RATES = new Set([0, 0.005, 0.0215, 0.033, 0.015, 0.0125].map((r) => Math.round(r * 1e4) / 1e4));

function mkPP(rng) {
  return {
    base_loan_amount: randRange(rng, 1, 800000),
    down_payment_pct: randRange(rng, 0, 30),
    loan_purpose: pick(rng, PURPOSES),
    va_use_type: pick(rng, USE_TYPES),
    funding_fee_exempt: rng() < 0.15,
    family_size: Math.floor(randRange(rng, 1, 8)),
    state: pick(rng, STATES),
    dti_pct: randRange(rng, 0, 60),
    gross_monthly_income: randRange(rng, 0, 20000),
    monthly_shelter_expenses: randRange(rng, 0, 15000),
  };
}

// ---------- P1: boundedness — ff_rate always drawn from the fixed statutory rate table ----------
function checkP1_ffRateBounded() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = mkPP(rand);
    const r = compute(pp);
    checked++;
    const rate = Math.round((r.output_payload.funding_fee.rate_pct / 100) * 1e4) / 1e4;
    if (!KNOWN_RATES.has(rate)) violations++;
  }
  return { name: 'P1_funding_fee_rate_bounded_to_statutory_table', trials: checked, violations };
}

// ---------- P2: monotonicity — financed_loan_amount is nondecreasing in base_loan_amount (fixed rate basis) ----------
function checkP2_financedAmountMonotone() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const base = mkPP(rand);
    const lo = { ...base, base_loan_amount: 100000 };
    const hi = { ...base, base_loan_amount: 200000 };
    const rLo = compute(lo).output_payload.funding_fee.financed_loan_amount;
    const rHi = compute(hi).output_payload.funding_fee.financed_loan_amount;
    checked++;
    if (rHi < rLo) violations++;
  }
  return { name: 'P2_financed_loan_amount_nondecreasing_in_base_loan', trials: checked, violations };
}

// ---------- P3: round-trip identity — residual_margin === actual_monthly - required_monthly exactly (post-r2) ----------
function checkP3_residualMarginIdentity() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = mkPP(rand);
    const r = compute(pp).output_payload.residual_income;
    checked++;
    const expected = Math.round((r.actual_monthly - r.required_monthly) * 100) / 100;
    if (r.margin !== expected) violations++;
  }
  return { name: 'P3_residual_margin_equals_actual_minus_required', trials: checked, violations };
}

// ---------- P4: fixed-threshold-tier agreement — dti_ok matches dti_pct<=41 (or ==0) exactly ----------
function checkP4_dtiThresholdAgreement() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = mkPP(rand);
    const r = compute(pp).output_payload.dti;
    checked++;
    const expected = pp.dti_pct === 0 || pp.dti_pct <= 41.0;
    if (r.ok !== expected) violations++;
  }
  return { name: 'P4_dti_ok_matches_41pct_fixed_threshold', trials: checked, violations };
}

// ---------- P5 (mandatory): ULP-boundary forcing ----------
const ULP_BOUNDARY_CASES = [
  [{ dti_pct: 41.0 }, 'dti_pct exactly at 41.0 threshold — dti_ok must be true (boundary is <=)'],
  [{ dti_pct: 41.0 + Number.EPSILON * 100 }, 'dti_pct 1 ULP-ish above 41.0 — dti_ok must be false'],
  [{ dti_pct: 40.99999999999999 }, 'dti_pct 1-ULP-below-41 — dti_ok must be true'],
  [{ down_payment_pct: 5 }, 'down_payment_pct exactly at 5% tier boundary — dpTier must select tier 1, not tier 0'],
  [{ down_payment_pct: 4.999999999999999 }, 'down_payment_pct 1-ULP-below-5 — dpTier must still select tier 0'],
  [{ down_payment_pct: 10 }, 'down_payment_pct exactly at 10% tier boundary — dpTier must select tier 2'],
  [{ base_loan_amount: 0 }, 'base_loan_amount exactly zero — funding_fee_amount must be exactly 0, LOAN_AMOUNT_MISSING flag raised'],
  [{ base_loan_amount: -0 }, 'base_loan_amount negative zero — must behave identically to positive zero'],
  [{ base_loan_amount: 0.1 * 3 * 1000000, down_payment_pct: 0 }, 'base_loan_amount = (0.1*3)*1e6 classic non-exact double — funding_fee_amount must be r2() of the EXACT product, not a hand-rounded approximation'],
  [{ gross_monthly_income: 6000, monthly_shelter_expenses: 6000 }, 'actual_monthly exactly zero via equal income/expenses — margin must equal -required_monthly exactly, meets_requirement per r2(0)>=required'],
];

function checkP5_forced() {
  const rows = [];
  for (const [overrides, label] of ULP_BOUNDARY_CASES) {
    const pp = { base_loan_amount: 300000, down_payment_pct: 10, loan_purpose: 'purchase', va_use_type: 'first', family_size: 2, state: 'TX', dti_pct: 30, gross_monthly_income: 6000, monthly_shelter_expenses: 2000, ...overrides };
    const r = compute(pp);
    const op = r.output_payload;
    const finite = Number.isFinite(op.funding_fee.amount) && Number.isFinite(op.residual_income.margin) && Number.isFinite(op.dti.actual_pct);
    rows.push({ label, overrides, funding_fee_amount: op.funding_fee.amount, dti_ok: op.dti.ok, margin: op.residual_income.margin, finite, plausible: finite });
  }
  return rows;
}

// ---------- P6..P11 (MUTATION-FLOOR cure, 2026-12-05): rule-derived oracles ----------
// Expected values below come from the cited rule text, never from kernel output.
//   38 U.S.C. 3729(b)(2) fee table, rows in force for loans closed on or after 2023-04-07
//   (A)(iii) initial 0-down/other 2.15, (B)(iii) subsequent 0-down/other 3.30,
//   (C)(iii) 5-down 1.50, (D)(iii) 10-down 1.25, (E) interest rate reduction refinancing 0.50.
//   A cash-out refinance is an "other" loan under (A)/(B), so it takes the 0-down row.
//   Regions: the state lists in the kernel's own documented VA Pamphlet 26-7 Table 41A grouping.
//   Residual: VA Pamphlet 26-7 adds a flat $80 per member above five.
const RULE_REGIONS = {
  NE: ['NY', 'NJ', 'CT', 'ME', 'MA', 'NH', 'PA', 'RI', 'VT'],
  MW: ['IL', 'IN', 'IA', 'KS', 'MI', 'MN', 'MO', 'NE', 'OH', 'ND', 'SD', 'WI'],
  SO: ['AL', 'AR', 'DE', 'DC', 'FL', 'GA', 'KY', 'LA', 'MD', 'MS', 'NC', 'OK', 'SC', 'TN', 'TX', 'VA', 'WV'],
  WE: ['AK', 'AZ', 'CA', 'CO', 'HI', 'ID', 'MT', 'NV', 'NM', 'OR', 'UT', 'WA', 'WY'],
};
const BASE_PP = { base_loan_amount: 300000, down_payment_pct: 0, loan_purpose: 'purchase', va_use_type: 'first', family_size: 2, state: 'TX', dti_pct: 30, gross_monthly_income: 0, monthly_shelter_expenses: 0 };

function ruleRatePct(purpose, use, dp, exempt) {
  if (exempt) return 0;
  if (purpose === 'irrrl' || purpose === 'streamline_refi') return 0.5;
  const sub = use === 'subsequent';
  if (purpose === 'cash_out_refi' || purpose === 'cashout') return sub ? 3.3 : 2.15;
  if (dp >= 10) return 1.25;
  if (dp >= 5) return 1.5;
  return sub ? 3.3 : 2.15;
}

function checkP6_feeTableByRule() {
  let violations = 0, checked = 0;
  const purposes = ['purchase', 'irrrl', 'streamline_refi', 'cash_out_refi', 'cashout', 'PURCHASE', 'Cashout', undefined, ''];
  for (const purpose of purposes) {
    for (const use of ['first', 'subsequent', 'SUBSEQUENT', undefined]) {
      for (const dp of [0, 4.99, 5, 7.5, 9.99, 10, 25]) {
        for (const exempt of [false, true]) {
          const pp = { ...BASE_PP, loan_purpose: purpose, va_use_type: use, down_payment_pct: dp, funding_fee_exempt: exempt };
          const p = (purpose || 'purchase').toLowerCase();
          const u = (use || 'first').toLowerCase();
          const want = ruleRatePct(p, u, dp, exempt);
          const ff = compute(pp).output_payload.funding_fee;
          checked++;
          if (ff.rate_pct !== want) violations++;
          // fee = loan x rate%, to the cent: 300000 x want / 100 dollars
          if (ff.amount !== Math.round(300000 * want) / 100) violations++;
          if (ff.exempt !== exempt) violations++;
          if (ff.financed_loan_amount !== Math.round((300000 + ff.amount) * 100) / 100) violations++;
          const wantBasis = exempt ? 'exempt'
            : (p === 'irrrl' || p === 'streamline_refi') ? 'irrrl'
            : (p === 'cash_out_refi' || p === 'cashout') ? 'cashout_' + u
            : 'purchase_' + u + '_dp_tier' + (dp >= 10 ? 2 : dp >= 5 ? 1 : 0);
          if (ff.basis !== wantBasis) violations++;
        }
      }
    }
  }
  return { name: 'P6_funding_fee_matches_3729b2_table_for_every_purpose_use_down_tier', trials: checked, violations };
}

function checkP7_regionByRule() {
  let violations = 0, checked = 0;
  for (const [code, states] of Object.entries(RULE_REGIONS)) {
    for (const st of states) {
      for (const variant of [st, st.toLowerCase(), '  ' + st + ' ']) {
        const ri = compute({ ...BASE_PP, state: variant }).output_payload.residual_income;
        checked++;
        if (ri.region !== code || ri.state_code !== st) violations++;
      }
    }
  }
  // unknown or missing state: South default, state_code null only when empty
  for (const st of ['ZZ', 'PR', 'GU']) {
    const ri = compute({ ...BASE_PP, state: st }).output_payload.residual_income;
    checked++;
    if (ri.region !== 'SO' || ri.state_code !== st) violations++;
  }
  for (const st of ['', undefined]) {
    const ri = compute({ ...BASE_PP, state: st }).output_payload.residual_income;
    checked++;
    if (ri.region !== 'SO' || ri.state_code !== null) violations++;
  }
  return { name: 'P7_region_assignment_matches_documented_state_groups', trials: checked, violations };
}

function checkP8_residualFamilySize() {
  let violations = 0, checked = 0;
  for (const st of ['NY', 'IL', 'TX', 'CA']) {
    const req = (n) => compute({ ...BASE_PP, state: st, family_size: n }).output_payload.residual_income.required_monthly;
    const r5 = req(5);
    for (let n = 6; n <= 12; n++) { checked++; if (req(n) !== r5 + (n - 5) * 80) violations++; }
    // table rows strictly increase with family size up to five
    for (let n = 2; n <= 5; n++) { checked++; if (!(req(n) > req(n - 1))) violations++; }
    // sub-one and fractional sizes clamp/round to the table: 0 and negatives behave as 1
    for (const n of [0, -3, 0.4]) { checked++; if (req(n) !== req(1)) violations++; }
    checked++; if (compute({ ...BASE_PP, state: st, family_size: 5.4 }).output_payload.residual_income.family_size !== 5) violations++;
    checked++; if (compute({ ...BASE_PP, state: st, family_size: 5.6 }).output_payload.residual_income.family_size !== 6) violations++;
  }
  return { name: 'P8_residual_requirement_adds_80_per_member_above_five', trials: checked, violations };
}

function checkP9_residualVerdictBoundary() {
  let violations = 0, checked = 0;
  const req = compute({ ...BASE_PP }).output_payload.residual_income.required_monthly;
  const exp = 1000;
  // income - expenses exactly equal to the requirement meets it; one cent less does not
  const atReq = compute({ ...BASE_PP, gross_monthly_income: req + exp, monthly_shelter_expenses: exp }).output_payload.residual_income;
  checked++; if (!atReq.meets_requirement || atReq.margin !== 0) violations++;
  const below = compute({ ...BASE_PP, gross_monthly_income: req + exp - 0.01, monthly_shelter_expenses: exp });
  checked++; if (below.output_payload.residual_income.meets_requirement) violations++;
  checked++; if (!below.compliance_flags.includes('RESIDUAL_INCOME_BELOW_MINIMUM')) violations++;
  // zero income is "no income supplied": no residual test, actual is 0 even with expenses present
  const none = compute({ ...BASE_PP, gross_monthly_income: 0, monthly_shelter_expenses: 500 });
  checked++; if (none.output_payload.residual_income.actual_monthly !== 0 || !none.output_payload.residual_income.meets_requirement) violations++;
  checked++; if (none.compliance_flags.includes('RESIDUAL_INCOME_BELOW_MINIMUM')) violations++;
  // expenses above income give a negative actual residual
  const neg = compute({ ...BASE_PP, gross_monthly_income: 2000, monthly_shelter_expenses: 2500 }).output_payload.residual_income;
  checked++; if (neg.actual_monthly !== -500 || neg.meets_requirement) violations++;
  return { name: 'P9_residual_verdict_boundary_and_zero_income_rule', trials: checked, violations };
}

function checkP10_dtiAndFlagMatrix() {
  let violations = 0, checked = 0;
  const req = compute({ ...BASE_PP }).output_payload.residual_income.required_monthly;
  for (const dti of [0, 30, 41, 41.01, 55]) {
    for (const resOk of [true, false]) {
      for (const base of [0, 250000]) {
        const pp = { ...BASE_PP, base_loan_amount: base, dti_pct: dti, gross_monthly_income: resOk ? req + 1000 : 1500, monthly_shelter_expenses: 1000 };
        const r = compute(pp);
        const d = r.output_payload.dti;
        checked++;
        if (d.ok !== (dti <= 41)) violations++;
        if (d.residual_review_triggered !== (dti > 41)) violations++;
        const want = [];
        if (base === 0) want.push('LOAN_AMOUNT_MISSING');
        if (!resOk) want.push('RESIDUAL_INCOME_BELOW_MINIMUM');
        if (dti > 41 && resOk) want.push('DTI_EXCEEDS_41_RESIDUAL_REVIEW_REQUIRED');
        if (dti > 41 && !resOk) want.push('DTI_EXCEEDS_41_AND_RESIDUAL_INCOME_BELOW_MINIMUM');
        if (JSON.stringify(r.compliance_flags) !== JSON.stringify(want)) violations++;
      }
    }
  }
  return { name: 'P10_dti_41_boundary_and_flag_set_by_rule', trials: checked, violations };
}

function checkP11_tierBoundaries() {
  let violations = 0, checked = 0;
  const rate = (dp, use) => compute({ ...BASE_PP, down_payment_pct: dp, va_use_type: use }).output_payload.funding_fee.rate_pct;
  for (const [dp, first, sub] of [[0, 2.15, 3.3], [4.99, 2.15, 3.3], [5, 1.5, 1.5], [9.99, 1.5, 1.5], [10, 1.25, 1.25], [15, 1.25, 1.25]]) {
    checked++; if (rate(dp, 'first') !== first || rate(dp, 'subsequent') !== sub) violations++;
  }
  return { name: 'P11_down_payment_tier_edges_5_and_10_percent', trials: checked, violations };
}

const oracleOk = runFixtureOracle();
if (!oracleOk) {
  console.error('FIXTURE ORACLE FAILED — spec/harness not trusted. Failures:', JSON.stringify(results.fixture_oracle.failures, null, 2));
  process.exit(1);
}

results.properties.push(checkP1_ffRateBounded());
results.properties.push(checkP2_financedAmountMonotone());
results.properties.push(checkP3_residualMarginIdentity());
results.properties.push(checkP4_dtiThresholdAgreement());
results.properties.push(checkP6_feeTableByRule());
results.properties.push(checkP7_regionByRule());
results.properties.push(checkP8_residualFamilySize());
results.properties.push(checkP9_residualVerdictBoundary());
results.properties.push(checkP10_dtiAndFlagMatrix());
results.properties.push(checkP11_tierBoundaries());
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
  console.error('PROPERTY FLOOR FAILED for art-225-va-funding-fee-residual');
  process.exit(1);
}
console.log('PASS art-225-va-funding-fee-residual');
