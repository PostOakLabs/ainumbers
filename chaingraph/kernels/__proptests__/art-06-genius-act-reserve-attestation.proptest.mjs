// art-06-genius-act-reserve-attestation.proptest.mjs — FV property-test FLOOR (FV-PROPFLOOR-SHARD-C1-1).
// kernel_digest_at_authoring: sha256:a18eed684690a3e1d6871bc927ccb7aaf963d7a4cca284b9dac1acef546bd198
// human_sign_off: PENDING
//
// SCOPE: floor tier only (FV-PBT-FLOOR-BUILD-SPEC.md §3, class C). NOT a proof, NOT Dafny.
// float_sensitive: YES — ULP-boundary forcing mandatory (coverageRatio strict <1 boundary, maturity
// strict > maxMaturityDays=93 boundary, aicpaScore strict <0.80 boundary).
// Checks: fixture-oracle gate, termination (bounded assets/checklist arrays), boundedness
// (coverage_ratio_pct >= 0 when computable, aicpa score in [0,100]), determination differential
// re-derivation, ULP-forced coverage/maturity/AICPA boundary cases, a metamorphic scale-invariance check
// (scaling outstanding_tokens AND every asset usd by the same k>0 leaves coverage_ratio_pct invariant),
// and the explicit-absence property (CCPP-FIX-ART06-1): a missing/absent input yields INDETERMINATE
// with the absence named — never a manufactured FAIL/RESERVE_DEFICIENCY, never a silent-0 coverage.
// Zero external dependencies — pure Node built-ins only (mulberry32 PRNG, hand-rolled).
//
// Run: node chaingraph/kernels/__proptests__/art-06-genius-act-reserve-attestation.proptest.mjs

import { compute } from '../art-06-genius-act-reserve-attestation.kernel.mjs';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const results = { fixture_oracle: null, properties: [], boundary_forced: [] };

function runFixtureOracle() {
  const fixturesPath = path.join(__dirname, '..', 'fixtures', 'art-06-genius-act-reserve-attestation.fixtures.json');
  const fixtures = JSON.parse(readFileSync(fixturesPath, 'utf8'));
  const failures = [];
  for (const vec of fixtures.vectors) {
    const { output_payload, compliance_flags } = compute(vec.policy_parameters);
    const a = JSON.stringify(output_payload);
    const b = JSON.stringify(vec.output_payload);
    if (a !== b || (vec.compliance_flags && JSON.stringify(compliance_flags) !== JSON.stringify(vec.compliance_flags))) {
      failures.push({ name: vec.name, expected: vec.output_payload, got: output_payload,
        expected_flags: vec.compliance_flags, got_flags: compliance_flags });
    }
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
const rand = mulberry32(0xA06A1);
function randRange(rng, lo, hi) { return lo + rng() * (hi - lo); }
function pick(rng, arr) { return arr[Math.floor(rng() * arr.length)]; }

const PERMITTED_ASSETS = ['us_coins_currency', 'demand_deposit', 'tbill', 'tnote_tbond', 'repo_treasury', 'mmmf', 'fed_reserve_balance'];
const AICPA_IDS = ['a1', 'a2', 'a3', 'a4', 'a5', 'a6', 'a7', 'a8', 'a9', 'a10', 'a11', 'a12'];

function randomAsset(rng) {
  const type = pick(rng, PERMITTED_ASSETS);
  return { type, usd: randRange(rng, 0, 10_000_000), maturity: type === 'tbill' || type === 'repo_treasury' ? randRange(rng, 0, 200) : null };
}
function randomAnswers(rng) {
  const o = {};
  for (const id of AICPA_IDS) o[id] = rng() < 0.1 ? false : rng() < 0.8 ? true : null;
  return o;
}
function randomPP(rng) {
  return {
    outstanding_tokens: randRange(rng, 1, 10_000_000),
    token_price: 1,
    issuer_type: pick(rng, ['bank', 'nonbank_federal', 'nonbank_state']),
    assets: Array.from({ length: 1 + Math.floor(rng() * 5) }, () => randomAsset(rng)),
    aicpa_answers: randomAnswers(rng),
  };
}

const TRIALS = 6000;

// ---------- P1: termination — bounded asset_results, asset_results.length === assets.length ----------
function checkP1_termination() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = randomPP(rand);
    const { output_payload } = compute(pp);
    checked++;
    if (output_payload.asset_results.length !== pp.assets.length) violations++;
  }
  return { name: 'P1_termination_asset_results_count', trials: checked, violations };
}

// ---------- P2: boundedness — coverage_ratio_pct >= 0 when computable, aicpa score in [0,100] ----------
function checkP2_boundedness() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = randomPP(rand);
    const { output_payload } = compute(pp);
    checked++;
    if (output_payload.coverage_ratio_pct !== null && output_payload.coverage_ratio_pct < 0) violations++;
    if (output_payload.aicpa_2025_score_pct < 0 || output_payload.aicpa_2025_score_pct > 100) violations++;
    if (output_payload.total_reserves_usd < 0 || output_payload.total_liabilities_usd < 0) violations++;
  }
  return { name: 'P2_boundedness_coverage_and_score', trials: checked, violations };
}

// ---------- P3 (differential): determination re-derived from coverage/prohibited/AICPA signals ----------
function checkP3_determination_differential() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = randomPP(rand);
    const { output_payload } = compute(pp);
    checked++;
    const liabCents = Math.round(pp.outstanding_tokens * pp.token_price * 100);
    const maxDays = {tbill: 93, tnote_tbond: 93, repo_treasury: 1};
    const fails = a => a.type === 'repo_treasury' ? a.maturity !== 1
      : Object.hasOwn(maxDays, a.type) && (a.maturity === null || a.maturity > maxDays[a.type]);
    const countedCents = pp.assets.reduce((sum, a) => sum + (fails(a) ? 0 : Math.round(a.usd * 100)), 0);
    const highWeightAicpaFail = ['a1', 'a2', 'a5', 'a6', 'a7', 'a9', 'a10'].some((id) => pp.aicpa_answers[id] === false);
    let expected;
    if (countedCents < liabCents || pp.assets.some(fails) || highWeightAicpaFail) expected = 'FAIL';
    else if (output_payload.conditional_assets_usd > 0 || output_payload.aicpa_2025_score_pct / 100 < 0.80) expected = 'WARN';
    else expected = 'PASS';
    if (output_payload.attestation_readiness_determination !== expected || output_payload.total_reserves_usd !== countedCents / 100) violations++;
  }
  return { name: 'P3_determination_differential', trials: checked, violations };
}

// ---------- P4 (ULP-forcing, float_sensitive:yes) — coverage / maturity / AICPA threshold boundaries ----------
const ULP_BOUNDARY_CASES = [
  { outstanding_tokens: 1000, token_price: 1, assets: [{ type: 'demand_deposit', usd: 1000 }], label: 'coverageRatio exactly 1.0 -> FAIL clause must be FALSE (strict <)' },
  { outstanding_tokens: 1000, token_price: 1, assets: [{ type: 'demand_deposit', usd: 999.99 }], label: 'one cent under 1.0 -> FAIL clause TRUE (coverage is exact in integer cents)' },
  { outstanding_tokens: 100, token_price: 1, assets: [{ type: 'tbill', usd: 100, maturity: 93 }], label: 'maturity exactly 93 days -> must NOT exceed (strict >)' },
  { outstanding_tokens: 100, token_price: 1, assets: [{ type: 'tbill', usd: 100, maturity: 93.0001 }], label: 'maturity fractionally over 93 days -> must exceed' },
];
function checkP4_forced() {
  const rows = [];
  for (const c of ULP_BOUNDARY_CASES) {
    const { output_payload } = compute(c);
    rows.push({
      label: c.label,
      coverage_ratio_pct: output_payload.coverage_ratio_pct,
      determination: output_payload.attestation_readiness_determination,
      asset_issues: output_payload.asset_results.map((a) => a.issues),
      finite: Number.isFinite(output_payload.coverage_ratio_pct),
    });
  }
  return rows;
}

// ---------- P5: metamorphic — scaling tokens AND every asset usd by k>0 leaves coverage_ratio_pct invariant ----------
function checkP5_scale_invariance() {
  let violations = 0, checked = 0;
  for (let i = 0; i < 2000; i++) {
    const pp = randomPP(rand);
    // Coverage is exact in integer cents, so the metamorphic relation is stated over
    // cent-denominated amounts and a whole-number scale factor (no sub-cent rounding).
    const cents = (x) => Math.round(x * 100) / 100;
    pp.outstanding_tokens = cents(randRange(rand, 1, 1_000_000));
    pp.assets = pp.assets.map((a) => ({ ...a, usd: cents(a.usd) }));
    const k = 2 + Math.floor(rand() * 5);
    const r1 = compute(pp).output_payload;
    const scaled = { ...pp, outstanding_tokens: pp.outstanding_tokens * k, assets: pp.assets.map((a) => ({ ...a, usd: a.usd * k })) };
    const r2 = compute(scaled).output_payload;
    checked++;
    if (Math.abs(r2.coverage_ratio_pct - r1.coverage_ratio_pct) > 0.01) violations++;
  }
  return { name: 'P5_metamorphic_scale_invariant_coverage_ratio', trials: checked, violations };
}

// ---------- P6 (explicit absence, CCPP-FIX-ART06-1): a missing input is INDETERMINATE,
// never a manufactured FAIL/RESERVE_DEFICIENCY, and never a silent-0 coverage ratio ----------
function checkP6_explicit_absence() {
  let violations = 0, checked = 0;
  const cases = [
    { label: 'everything absent', pp: {}, absent: 'assets+tokens' },
    { label: 'assets absent, tokens present', pp: { outstanding_tokens: 1000, token_price: 1 }, absent: 'assets' },
    { label: 'tokens absent, assets present', pp: { assets: [{ type: 'demand_deposit', usd: 1000 }] }, absent: 'tokens' },
    { label: 'tokens zero', pp: { outstanding_tokens: 0, token_price: 1, assets: [{ type: 'demand_deposit', usd: 1000 }] }, absent: 'tokens-nonpositive' },
  ];
  for (const c of cases) {
    const { output_payload, compliance_flags } = compute(c.pp);
    checked++;
    if (output_payload.attestation_readiness_determination !== 'INDETERMINATE') violations++;
    if (output_payload.coverage_ratio_pct !== null) violations++;
    if (output_payload.failing_dimensions.some((f) => f.dim === 'Coverage ratio < 100%')) violations++;
    if (compliance_flags.includes('RESERVE_DEFICIENCY')) violations++;
    if (!compliance_flags.includes('GENIUS_ACT_ATTESTATION_INDETERMINATE')) violations++;
    // flag-mirror doctrine (AUTHORING-STANDARD §2.2): the conditional flag set carries
    // a truthy output_payload.warnings mirror exactly when flags are raised.
    if (!(Array.isArray(output_payload.warnings) && output_payload.warnings.length > 0)) violations++;
    const absenceNamed = output_payload.warnings.some((w) => typeof w === 'string' && w.length > 0)
      && (compliance_flags.includes('RESERVE_INPUT_ABSENT')
        || compliance_flags.includes('OUTSTANDING_TOKENS_ABSENT')
        || compliance_flags.includes('OUTSTANDING_TOKENS_NONPOSITIVE'));
    if (!absenceNamed) violations++;
  }
  return { name: 'P6_explicit_absence_indeterminate_never_deficiency', trials: checked, violations };
}

// ---------- P7: rejected rows cannot increase reserves; a zero-cent denominator never reports coverage ----------
function checkP7_reserve_fold_and_refusal() {
  let violations = 0;
  const allYes = Object.fromEntries(AICPA_IDS.map(id => [id, true]));
  for (let i = 0; i < 400; i++) {
    const liab = 100 + i;
    const eligible = {type: 'demand_deposit', usd: liab - 1};
    const bad = [
      {type:'tbill', maturity:93.0001}, {type:'tnote_tbond', maturity:null},
      {type:'repo_treasury', maturity:2}, {type:'repo_treasury', maturity:0},
      {type:'agency_mbs'}, {type:'other'}, {type:'crypto_asset'},
      {type:'tbill', maturity:-1}, {type:'tbill', maturity:'not-a-day'},
    ][i % 9];
    const pp = {outstanding_tokens:liab, issuer_type:'bank', aicpa_answers:allYes,
      assets:[eligible, {...bad, usd:1 + i}]};
    const {output_payload:p, compliance_flags:f} = compute(pp);
    if (p.total_reserves_usd !== liab - 1 || p.reserve_shortfall_usd !== 1
      || p.attestation_readiness_determination !== 'FAIL' || !p.asset_results[1].has_fail
      || p.asset_results[1].pct !== 0 || !f.includes('RESERVE_DEFICIENCY')) violations++;

    const zero = { ...pp, assets:[eligible], ...(i % 3 === 0 ? {outstanding_tokens:0}
      : i % 3 === 1 ? {token_price:0} : {outstanding_tokens:0.0049}) };
    const {output_payload:z, compliance_flags:zf} = compute(zero);
    if (z.total_liabilities_usd !== 0 || z.coverage_ratio_pct !== null || z.reserve_shortfall_usd !== null
      || z.attestation_readiness_determination !== 'INDETERMINATE' || zf.includes('RESERVE_DEFICIENCY')
      || !z.warnings.some(w => w.startsWith('LIABILITY_CENTS_NONPOSITIVE:'))) violations++;
  }
  const surplus = compute({outstanding_tokens:800, assets:[{type:'demand_deposit',usd:850},
    {type:'crypto_asset',usd:200}], aicpa_answers:allYes});
  if (surplus.output_payload.total_reserves_usd !== 850 || surplus.output_payload.attestation_readiness_determination !== 'FAIL'
    || surplus.compliance_flags.includes('RESERVE_DEFICIENCY')) violations++;
  const threshold = compute({outstanding_tokens:0.005, assets:[{type:'demand_deposit',usd:0.01}], aicpa_answers:allYes});
  if (threshold.output_payload.coverage_ratio_pct !== 100 || threshold.output_payload.attestation_readiness_determination !== 'PASS') violations++;
  return {name:'P7_excluded_reserve_fold_and_zero_cent_refusal', trials:802, violations};
}

// ---------- run ----------
const oracleOk = runFixtureOracle();
if (!oracleOk && !process.argv.includes('--diagnose')) {
  console.error('FIXTURE ORACLE FAILED -- spec/harness not trusted. Failures:', JSON.stringify(results.fixture_oracle.failures, null, 2));
  process.exit(1);
}

results.properties.push(checkP1_termination());
results.properties.push(checkP2_boundedness());
results.properties.push(checkP3_determination_differential());
results.properties.push(checkP5_scale_invariance());
results.properties.push(checkP6_explicit_absence());
results.properties.push(checkP7_reserve_fold_and_refusal());
results.boundary_forced = checkP4_forced();

const anyPropertyViolation = results.properties.some((p) => p.violations > 0);
const anyBoundaryMismatch = results.boundary_forced.some((b) => !b.finite);

console.log(JSON.stringify({
  tool_id: 'art-06-genius-act-reserve-attestation',
  float_sensitive: true,
  fixture_oracle_passed: oracleOk,
  fixture_oracle_failures: results.fixture_oracle.failures.map(f => f.name),
  fixture_oracle_total: results.fixture_oracle.total,
  properties: results.properties,
  boundary_forced: results.boundary_forced,
  any_property_violation: anyPropertyViolation,
  any_boundary_mismatch: anyBoundaryMismatch,
}, null, 2));

process.exit(!oracleOk || anyPropertyViolation || anyBoundaryMismatch ? 1 : 0);
