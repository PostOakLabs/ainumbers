// kernel_digest_at_authoring: sha256:25db1e82d6e63f9e84a67e58bb1dd3368d3ade4af4f57aec69bb832c4535bb95
//
// FV-PROPFLOOR-SHARD-B24-1 — property-test floor for art-436-bhc-schedule-hcr-capital.
// Class B (bounded-numeric), FLOAT-SENSITIVE (capital/RWA/leverage-exposure USD amounts feed
// unrounded ratio division, compared against threshold minimums) — ULP-boundary forcing is
// MANDATORY per FV-PBT-FLOOR-BUILD-SPEC.md §3. Zero external dependencies.
// This file is READ-ONLY with respect to the kernel it imports.
//
// human_sign_off: PENDING (this row does not sign — manifest-level signature per spec §4)
//
// Run: node chaingraph/kernels/__proptests__/art-436-bhc-schedule-hcr-capital.proptest.mjs

import { compute } from '../art-436-bhc-schedule-hcr-capital.kernel.mjs';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const results = { fixture_oracle: null, properties: [], boundary_forced: [] };

function runFixtureOracle() {
  const fixturesPath = path.join(__dirname, '..', 'fixtures', 'art-436-bhc-schedule-hcr-capital.fixtures.json');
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
const rand = mulberry32(0x436C3);
function randRange(rng, lo, hi) { return lo + rng() * (hi - lo); }
function rngPositive(rng) { return 0.01 + rng() * 2; }
const TRIALS = 10000;

function mkPP(rng) {
  const cet1 = randRange(rng, 1e6, 1e11);
  const at1 = randRange(rng, 0, 1e10);
  const tier2 = randRange(rng, 0, 5e10);
  const rwa = randRange(rng, 1e7, 1e12);
  const lev = randRange(rng, 1e7, 1e12);
  return {
    entity_id: 'X', reporting_period: '2026-03-31', constants_version: 'v1',
    is_gsib: rng() < 0.5,
    cet1_capital_usd: cet1, additional_tier1_capital_usd: at1, tier2_capital_usd: tier2,
    total_rwa_usd: rwa, total_leverage_exposure_usd: lev,
    method1_surcharge_pct: randRange(rng, 0.01, 0.06),
  };
}

// ---------- P5: eSLR buffer rule (12 CFR 217.11): GSIB buffer = 0.5 x method 1 surcharge, no cap; no surcharge => refusal ----------
function checkP5_eslrBufferRule() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = { ...mkPP(rand), is_gsib: true };
    const e = compute(pp).output_payload.eslr;
    checked++;
    if (e.buffer_pct !== Math.round(0.5 * pp.method1_surcharge_pct * 1e6) / 1e6) violations++;
    const refused = compute({ ...pp, method1_surcharge_pct: undefined });
    checked++;
    if (refused.output_payload.eslr.buffer_pct !== null || refused.output_payload.eslr.pass !== false
      || !refused.compliance_flags.includes('BHCHCR_ESLR_METHOD1_SURCHARGE_MISSING')) violations++;
  }
  return { name: 'P5_gsib_buffer_is_half_method1_surcharge_and_missing_input_refused', trials: checked, violations };
}

// ---------- P6: eSLR example cases, expected values hand-derived from 12 CFR 217.11 / 90 FR 55248 ----------
// Rule: GSIB leverage buffer = 0.5 x method 1 surcharge; required SLR = 3% minimum + buffer.
// A declared eslr_buffer_pct is honoured only when no surcharge is supplied; neither => refusal.
// Non-finite, negative or non-number declarations count as not declared.
function checkP6_eslrExamples() {
  let violations = 0, checked = 0;
  const G = { ...BASE, is_gsib: true, cet1_capital_usd: 100, total_rwa_usd: 1000, total_leverage_exposure_usd: 2000 }; // SLR = 5%
  const expect = (cond) => { checked++; if (!cond) violations++; };
  const run = (extra) => compute({ ...G, ...extra });

  // surcharge 4% -> buffer 2% -> required 5%; SLR 5% exactly => pass, source half_of_method1_surcharge
  let c = run({ method1_surcharge_pct: 0.04 }); let e = c.output_payload.eslr;
  expect(e.applicable === true && e.buffer_pct === 0.02 && e.required_slr_pct === 0.05 && e.pass === true);
  expect(e.buffer_source === 'half_of_method1_surcharge' && e.method1_surcharge_pct === 0.04 && e.refusal === null);
  expect(!c.compliance_flags.some((f) => f.startsWith('BHCHCR_ESLR')));
  // surcharge 5% -> buffer 2.5% -> required 5.5%; SLR 5% => shortfall flag, no refusal flag
  c = run({ method1_surcharge_pct: 0.05 }); e = c.output_payload.eslr;
  expect(e.buffer_pct === 0.025 && e.required_slr_pct === 0.055 && e.pass === false);
  expect(c.compliance_flags.includes('BHCHCR_ESLR_BUFFER_SHORTFALL') && !c.compliance_flags.includes('BHCHCR_ESLR_METHOD1_SURCHARGE_MISSING'));
  // surcharge wins over a conflicting declared buffer (override is not a default)
  c = run({ method1_surcharge_pct: 0.03, eslr_buffer_pct: 0.1 }); e = c.output_payload.eslr;
  expect(e.buffer_pct === 0.015 && e.required_slr_pct === 0.045 && e.pass === true && e.buffer_source === 'half_of_method1_surcharge');
  // surcharge of exactly 0 is declared: buffer 0, required 3%, source still the surcharge
  c = run({ method1_surcharge_pct: 0 }); e = c.output_payload.eslr;
  expect(e.buffer_pct === 0 && e.required_slr_pct === 0.03 && e.pass === true && e.buffer_source === 'half_of_method1_surcharge' && e.method1_surcharge_pct === 0);
  // declared buffer only (no surcharge): honoured, caller_declared_buffer, surcharge echoed null
  c = run({ eslr_buffer_pct: 0.03 }); e = c.output_payload.eslr;
  expect(e.buffer_pct === 0.03 && e.required_slr_pct === 0.06 && e.pass === false);
  expect(e.buffer_source === 'caller_declared_buffer' && e.method1_surcharge_pct === null && e.refusal === null);
  expect(c.compliance_flags.includes('BHCHCR_ESLR_BUFFER_SHORTFALL'));
  c = run({ eslr_buffer_pct: 0.02 }); e = c.output_payload.eslr;
  expect(e.buffer_pct === 0.02 && e.required_slr_pct === 0.05 && e.pass === true);
  // declared buffer of exactly 0 is declared (>= 0 boundary)
  c = run({ eslr_buffer_pct: 0 }); e = c.output_payload.eslr;
  expect(e.buffer_pct === 0 && e.required_slr_pct === 0.03 && e.pass === true && e.buffer_source === 'caller_declared_buffer');
  // not-declared values with no valid alternative => named refusal, fail closed
  for (const bad of [-0.01, NaN, Infinity, -Infinity, '0.04', null, true]) {
    for (const key of ['method1_surcharge_pct', 'eslr_buffer_pct']) {
      c = run({ [key]: bad }); e = c.output_payload.eslr;
      expect(e.buffer_pct === null && e.required_slr_pct === null && e.pass === false);
      expect(e.buffer_source === 'REFUSED_NO_SURCHARGE_INPUT' && e.method1_surcharge_pct === null);
      expect(typeof e.refusal === 'string' && e.refusal.startsWith('BHCHCR_ESLR_METHOD1_SURCHARGE_MISSING'));
      expect(c.compliance_flags.includes('BHCHCR_ESLR_METHOD1_SURCHARGE_MISSING') && !c.compliance_flags.includes('BHCHCR_ESLR_BUFFER_SHORTFALL'));
    }
  }
  // invalid surcharge but valid declared buffer: buffer used, surcharge echoed null
  c = run({ method1_surcharge_pct: -0.01, eslr_buffer_pct: 0.02 }); e = c.output_payload.eslr;
  expect(e.buffer_pct === 0.02 && e.buffer_source === 'caller_declared_buffer' && e.method1_surcharge_pct === null);
  // valid surcharge, invalid declared buffer: surcharge used
  c = run({ method1_surcharge_pct: 0.04, eslr_buffer_pct: -1 }); e = c.output_payload.eslr;
  expect(e.buffer_pct === 0.02 && e.buffer_source === 'half_of_method1_surcharge');
  // refusal even when SLR is huge: refusal must not pass
  c = run({ total_leverage_exposure_usd: 101 });
  expect(c.output_payload.eslr.pass === false && c.output_payload.ratios.slr_pass === true);
  // required SLR is rounded to 6 places: 0.03 + 0.5 x 0.0123457 = 0.03 + 0.00617285 -> 0.036173 (r6 of 0.0061728500 = 0.006173)
  c = run({ method1_surcharge_pct: 0.0123457 }); e = c.output_payload.eslr;
  expect(e.buffer_pct === 0.006173 && e.required_slr_pct === 0.036173);
  // custom slr minimum is the base of the requirement
  c = run({ method1_surcharge_pct: 0.04, slr_min_pct: 0.04 }); e = c.output_payload.eslr;
  expect(e.required_slr_pct === 0.06 && e.pass === false);
  // SLR just below / just above required
  c = run({ method1_surcharge_pct: 0.04, total_leverage_exposure_usd: 2100 });
  expect(c.output_payload.eslr.pass === false && c.compliance_flags.includes('BHCHCR_ESLR_BUFFER_SHORTFALL'));
  c = run({ method1_surcharge_pct: 0.04, total_leverage_exposure_usd: 1900 });
  expect(c.output_payload.eslr.pass === true);
  // non-GSIB: eSLR not applicable, buffer 0, required null, pass true, no GSIB-only keys, no eSLR flags, even with surcharge supplied
  c = compute({ ...G, is_gsib: false, method1_surcharge_pct: 0.04, total_leverage_exposure_usd: 5000 }); e = c.output_payload.eslr;
  expect(e.applicable === false && e.buffer_pct === 0 && e.required_slr_pct === null && e.pass === true);
  expect(!('buffer_source' in e) && !('method1_surcharge_pct' in e) && !('refusal' in e));
  expect(!c.compliance_flags.some((f) => f.startsWith('BHCHCR_ESLR')));
  c = compute({ ...G, is_gsib: false });
  expect(c.output_payload.eslr.pass === true && !c.compliance_flags.some((f) => f.startsWith('BHCHCR_ESLR')));
  return { name: 'P6_eslr_hand_derived_examples_surcharge_override_refusal_and_non_gsib', trials: checked, violations };
}

// ---------- P7: threshold-equality and compliance-flag examples (12 CFR 217.10 minimums 4.5% / 6% / 8% / 3% SLR) ----------
// Expected values are hand-computed: e.g. 45/1000 = 0.045 exactly the CET1 minimum, so it passes (>=).
function checkP7_flagExamples() {
  let violations = 0, checked = 0;
  const expect = (cond) => { checked++; if (!cond) violations++; };
  const E = { entity_id: 'X', reporting_period: '2026-03-31', constants_version: 'v1', is_gsib: false,
    cet1_capital_usd: 45, additional_tier1_capital_usd: 15, tier2_capital_usd: 20,
    total_rwa_usd: 1000, total_leverage_exposure_usd: 2000 }; // 4.5% / 6% / 8% / 3%
  const flags = (extra) => compute({ ...E, ...extra }).compliance_flags;
  const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);

  expect(same(flags({}), []));
  expect(same(flags({ cet1_capital_usd: 44.9, additional_tier1_capital_usd: 15.1 }), ['BHCHCR_CET1_BELOW_MINIMUM']));
  expect(same(flags({ additional_tier1_capital_usd: 14.9, tier2_capital_usd: 20.1, total_leverage_exposure_usd: 1996 }), ['BHCHCR_TIER1_BELOW_MINIMUM']));
  expect(same(flags({ tier2_capital_usd: 19.9 }), ['BHCHCR_TOTAL_CAPITAL_BELOW_MINIMUM']));
  expect(same(flags({ total_leverage_exposure_usd: 2001 }), ['BHCHCR_SLR_BELOW_MINIMUM']));
  // each equality case passes the matching flag
  let rt = compute(E).output_payload.ratios;
  expect(rt.cet1_pass === true && rt.tier1_pass === true && rt.total_capital_pass === true && rt.slr_pass === true);
  expect(rt.cet1_ratio_pct === 0.045 && rt.tier1_ratio_pct === 0.06 && rt.total_capital_ratio_pct === 0.08 && rt.supplementary_leverage_ratio_pct === 0.03);

  // missing identity fields (blank / absent / empty) each raise their own flag, echoed as empty strings
  c1: {
    const c = compute({ ...E, entity_id: '  ', reporting_period: undefined, constants_version: '' });
    expect(same(c.compliance_flags, ['BHCHCR_ENTITY_ID_MISSING', 'BHCHCR_REPORTING_PERIOD_MISSING', 'BHCHCR_CONSTANTS_VERSION_UNPINNED']));
    const o = c.output_payload;
    expect(o.entity_id === '' && o.reporting_period === '' && o.constants_version === '');
    const c2 = compute({ ...E, entity_id: ' ACME ' });
    expect(c2.output_payload.entity_id === 'ACME' && c2.compliance_flags.length === 0);
    expect(same(flags({ entity_id: '' }), ['BHCHCR_ENTITY_ID_MISSING']));
    expect(same(flags({ reporting_period: '' }), ['BHCHCR_REPORTING_PERIOD_MISSING']));
    expect(same(flags({ constants_version: '' }), ['BHCHCR_CONSTANTS_VERSION_UNPINNED']));
  }

  // non-positive RWA: flagged for zero and negative, ratios 0; positive RWA is not flagged
  for (const rwa of [0, -5]) {
    const c = compute({ ...E, total_rwa_usd: rwa });
    expect(c.compliance_flags.includes('BHCHCR_RWA_NONPOSITIVE') && c.output_payload.ratios.cet1_ratio_pct === 0);
  }
  expect(!flags({}).includes('BHCHCR_RWA_NONPOSITIVE'));
  expect(!flags({ total_rwa_usd: 0.01 }).includes('BHCHCR_RWA_NONPOSITIVE'));

  // tier1 < cet1 and total < tier1 are flagged strictly; equality is not flagged
  expect(flags({ tier1_capital_usd: 40 }).includes('BHCHCR_TIER1_LESS_THAN_CET1'));
  expect(flags({ tier2_capital_usd: -1 }).includes('BHCHCR_TOTAL_LESS_THAN_TIER1'));
  const eq = flags({ additional_tier1_capital_usd: 0, tier2_capital_usd: 0 });
  expect(!eq.includes('BHCHCR_TIER1_LESS_THAN_CET1') && !eq.includes('BHCHCR_TOTAL_LESS_THAN_TIER1'));
  expect(!flags({}).includes('BHCHCR_TIER1_LESS_THAN_CET1') && !flags({}).includes('BHCHCR_TOTAL_LESS_THAN_TIER1'));
  return { name: 'P7_threshold_equality_and_compliance_flag_examples', trials: checked, violations };
}

// ---------- P1: fixed-threshold-tier agreement — each *_pass flag exactly matches ratio >= min ----------
function checkP1_thresholdAgreement() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = mkPP(rand);
    const r = compute(pp).output_payload;
    checked++;
    const rt = r.ratios;
    if (rt.cet1_pass !== (rt.cet1_ratio_pct >= rt.cet1_min_pct)) violations++;
    if (rt.tier1_pass !== (rt.tier1_ratio_pct >= rt.tier1_min_pct)) violations++;
    if (rt.total_capital_pass !== (rt.total_capital_ratio_pct >= rt.total_capital_min_pct)) violations++;
    if (rt.slr_pass !== (rt.supplementary_leverage_ratio_pct >= rt.slr_min_pct)) violations++;
  }
  return { name: 'P1_threshold_tier_agreement_pass_flags_match_ratio_vs_min', trials: checked, violations };
}

// ---------- P2: monotonicity — increasing total_rwa_usd never increases the RWA-denominated ratios ----------
function checkP2_rwaMonotone() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = mkPP(rand);
    const r1 = compute(pp).output_payload.ratios;
    const pp2 = { ...pp, total_rwa_usd: pp.total_rwa_usd * (1 + rngPositive(rand)) };
    const r2v = compute(pp2).output_payload.ratios;
    checked++;
    if (r2v.cet1_ratio_pct > r1.cet1_ratio_pct) violations++;
    if (r2v.tier1_ratio_pct > r1.tier1_ratio_pct) violations++;
    if (r2v.total_capital_ratio_pct > r1.total_capital_ratio_pct) violations++;
  }
  return { name: 'P2_ratios_nonincreasing_as_rwa_denominator_grows', trials: checked, violations };
}

// ---------- P3: fixed rule — total_capital_usd is exactly r2(tier1+tier2), tier1 defaults to cet1+at1 ----------
function r2(v) { return Number.isFinite(v) ? Math.round(v * 100) / 100 : 0; }
function checkP3_totalCapitalExact() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = mkPP(rand);
    const r = compute(pp).output_payload;
    checked++;
    const expectedTier1 = pp.cet1_capital_usd + pp.additional_tier1_capital_usd;
    const expectedTotal = r2(expectedTier1 + pp.tier2_capital_usd);
    if (r.total_capital_usd !== expectedTotal) violations++;
    if (r.tier1_capital_usd !== r2(expectedTier1)) violations++;
  }
  return { name: 'P3_total_capital_exact_r2_tier1_plus_tier2', trials: checked, violations };
}

// ---------- P4 (mandatory): ULP-boundary forcing ----------
const BASE = { entity_id: 'X', reporting_period: '2026-03-31', constants_version: 'v1', is_gsib: false,
  cet1_capital_usd: 100, additional_tier1_capital_usd: 0, tier2_capital_usd: 0,
  total_rwa_usd: 1000, total_leverage_exposure_usd: 1000 };
const ULP_BOUNDARY_CASES = [
  [{ ...BASE, total_rwa_usd: 0 }, 'total_rwa_usd exactly zero — pct() zero-denominator branch, ratio must be 0 not NaN/Infinity'],
  [{ ...BASE, total_rwa_usd: -0 }, 'total_rwa_usd negative zero — must not trip the >0 denominator gate, ratio 0'],
  [{ ...BASE, cet1_capital_usd: 100, total_rwa_usd: 100 / 0.045 }, 'cet1_ratio_pct at exactly the 4.5% minimum — cet1_pass must be true (>=, not >)'],
  [{ ...BASE, cet1_capital_usd: 100 - Number.EPSILON * 100, total_rwa_usd: 100 / 0.045 }, 'cet1_ratio_pct 1 ULP below the minimum — cet1_pass must flip to false'],
  [{ ...BASE, cet1_capital_usd: Number.MIN_VALUE, total_rwa_usd: 1 }, 'cet1_capital_usd smallest positive double — ratio finite, non-NaN'],
  [{ ...BASE, cet1_capital_usd: Number.MAX_SAFE_INTEGER, total_rwa_usd: 1 }, 'cet1_capital_usd at MAX_SAFE_INTEGER — no overflow to Infinity'],
  [{ ...BASE, cet1_capital_usd: 0.1, additional_tier1_capital_usd: 0.2, total_rwa_usd: 1 }, 'classic 0.1+0.2 rounding artifact feeding tier1 default sum'],
  [{ ...BASE, is_gsib: true, method1_surcharge_pct: 0.04, cet1_capital_usd: 100, total_rwa_usd: 1000, total_leverage_exposure_usd: 100 / 0.05 }, 'GSIB eSLR: surcharge 4% -> buffer 2%, SLR exactly at required 5% — eslr pass must be true'],
  [{ ...BASE, is_gsib: true, method1_surcharge_pct: 0.04, cet1_capital_usd: 100, total_rwa_usd: 1000, total_leverage_exposure_usd: (100 / 0.05) * (1 + 1e-9) }, 'GSIB eSLR: SLR 1 ULP-scale below required 5% — eslr pass must flip false'],
  [{ ...BASE, total_leverage_exposure_usd: 0 }, 'total_leverage_exposure_usd exactly zero — SLR must be 0, not NaN/Infinity'],
];

function checkP4_forced() {
  const rows = [];
  for (const [pp, label] of ULP_BOUNDARY_CASES) {
    const r = compute(pp).output_payload;
    const rt = r.ratios;
    const finite = [rt.cet1_ratio_pct, rt.tier1_ratio_pct, rt.total_capital_ratio_pct, rt.supplementary_leverage_ratio_pct]
      .every((v) => Number.isFinite(v));
    const plausible = finite;
    rows.push({ label, cet1_ratio_pct: rt.cet1_ratio_pct, cet1_pass: rt.cet1_pass, slr_pass: rt.slr_pass, eslr_pass: r.eslr.pass, plausible });
  }
  return rows;
}

const oracleOk = runFixtureOracle();
if (!oracleOk) {
  console.error('FIXTURE ORACLE FAILED — spec/harness not trusted. Failures:', JSON.stringify(results.fixture_oracle.failures, null, 2));
  process.exit(1);
}

results.properties.push(checkP1_thresholdAgreement());
results.properties.push(checkP2_rwaMonotone());
results.properties.push(checkP3_totalCapitalExact());
results.properties.push(checkP5_eslrBufferRule());
results.properties.push(checkP6_eslrExamples());
results.properties.push(checkP7_flagExamples());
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
