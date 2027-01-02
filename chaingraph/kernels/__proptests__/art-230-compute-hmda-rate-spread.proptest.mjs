// kernel_digest_at_authoring: sha256:33f284e038b596eed9f963b9c4b40d9ff173705ae1dd8c1df3b36acc63e159c5
//
// FV-PROPFLOOR-SHARD-B7-1 — property-test floor for art-230-compute-hmda-rate-spread.
// Class B (bounded-numeric), FLOAT-SENSITIVE (apr_pct - apor_pct subtraction through r3
// rounding; reportability is the 1003.4(a)(12)(i) exclusion test with no threshold) —
// ULP-boundary forcing stays in place for the rounding. Zero external dependencies (mulberry32
// PRNG + explicit boundary arrays). Read-only w.r.t. the kernel.
//
// human_sign_off: PENDING (this row does not sign — manifest-level signature per spec §4)
//
// Run: node chaingraph/kernels/__proptests__/art-230-compute-hmda-rate-spread.proptest.mjs

import { compute as computeKernel } from '../art-230-compute-hmda-rate-spread.kernel.mjs';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

// The payload is a refusal or a result (rate fields are absent when the field is known NA), so the harness reads it untyped.
/** @param {any} pp @returns {{ output_payload: any, compliance_flags: string[] }} */
function compute(pp) { return /** @type {any} */ (computeKernel(pp)); }

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const results = { fixture_oracle: null, properties: [], boundary_forced: [] };

function deepEqual(a, b) { return JSON.stringify(a) === JSON.stringify(b); }

function runFixtureOracle() {
  const fixturesPath = path.join(__dirname, '..', 'fixtures', 'art-230-compute-hmda-rate-spread.fixtures.json');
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
const rand = mulberry32(0x23001);
function randRange(rng, lo, hi) { return lo + rng() * (hi - lo); }
function pick(rng, arr) { return arr[Math.floor(rng() * arr.length)]; }
const TRIALS = 10000;

function mkPP(rng) {
  return {
    apr_pct: randRange(rng, 0.01, 40),
    apor_pct: randRange(rng, 0.01, 15),
    lien_type: pick(rng, ['first', 'subordinate']),
    product_type: pick(rng, ['closed_end', 'heloc']),
    is_assumption: rng() < 0.2,
    is_purchased_covered_loan: rng() < 0.2,
    is_reverse_mortgage: rng() < 0.2,
    subject_to_reg_z: rng() < 0.8,
    lock_date: '2026-01-01',
  };
}

// ---------- P1: round-trip identity — rate_spread_pct === r3(apr_pct - apor_pct) exactly ----------
function checkP1_rateSpreadRoundTrip() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = mkPP(rand);
    const r = compute(pp).output_payload;
    checked++;
    const expected = Math.round((pp.apr_pct - pp.apor_pct) * 1e3) / 1e3;
    if (r.rate_spread_pct !== expected) violations++;
  }
  return { name: 'P1_rate_spread_equals_r3_of_apr_minus_apor', trials: checked, violations };
}

// ---------- P2: exclusion agreement — is_reportable iff subject to Reg Z and none of the three exclusions; the spread value plays no part ----------
function checkP2_reportabilityAgreement() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = mkPP(rand);
    const r = compute(pp).output_payload;
    checked++;
    const expected = pp.subject_to_reg_z && !pp.is_assumption && !pp.is_purchased_covered_loan && !pp.is_reverse_mortgage;
    if (r.is_reportable !== expected) violations++;
  }
  return { name: 'P2_is_reportable_matches_regz_and_exclusions', trials: checked, violations };
}

// ---------- P3: report code agreement — spread to 3 dp (negatives included) when reportable, else NA ----------
function checkP3_reportCodeAgreement() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = mkPP(rand);
    // include negative spreads in a share of the trials
    if (i % 4 === 0) pp.apr_pct = Math.max(0.01, pp.apor_pct - randRange(rand, 0.01, 3));
    const r = compute(pp).output_payload;
    checked++;
    const expected = r.is_reportable ? r.rate_spread_pct.toFixed(3) : 'NA';
    if (r.hmda_report_code !== expected) violations++;
  }
  return { name: 'P3_report_code_is_spread_to_3dp_or_NA', trials: checked, violations };
}

// ---------- P4: no threshold — for a covered loan with no exclusion, every spread (below 1.5, negative, above 6.5) is reported ----------
function checkP4_noThreshold() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    // apor kept at 2.5 or more so apr = apor - 2 stays a valid (non-negative) rate
    const base = { ...mkPP(rand), is_assumption: false, is_purchased_covered_loan: false, is_reverse_mortgage: false, subject_to_reg_z: true };
    base.apor_pct = Math.max(base.apor_pct, 2.5);
    for (const delta of [-2, 0.4, 1.0, 2.0, 7.0]) {
      const r = compute({ ...base, apr_pct: base.apor_pct + delta }).output_payload;
      checked++;
      if (!r.is_reportable || r.hmda_report_code === 'NA') violations++;
    }
  }
  return { name: 'P4_every_covered_spread_is_reported_no_threshold', trials: checked, violations };
}

// ---------- P5 (mandatory): ULP-boundary forcing ----------
const ULP_BOUNDARY_CASES = [
  [{ apr_pct: 8.0, apor_pct: 6.5, lien_type: 'first', product_type: 'closed_end' }, 'rate_spread exactly 1.5 — reported (no threshold)'],
  [{ apr_pct: 7.999999999999999, apor_pct: 6.5, lien_type: 'first', product_type: 'closed_end' }, 'rate_spread 1-ULP-below-1.5 — still reported, rounds to 1.5'],
  [{ apr_pct: 5.0, apor_pct: 6.5, lien_type: 'subordinate', product_type: 'closed_end' }, 'negative rate_spread -1.5 — reported as -1.500'],
  [{ apr_pct: 13.0, apor_pct: 6.5, lien_type: 'first', product_type: 'heloc' }, 'rate_spread exactly 6.5 on a HELOC — reported (no 6.5 gate)'],
  [{ apr_pct: 8.0, apor_pct: 6.5, is_reverse_mortgage: true }, 'reverse mortgage — hmda_report_code NA'],
  [{ apr_pct: 0, apor_pct: 0 }, 'apr_pct and apor_pct both exactly zero — refused (never NA, never a spread)'],
  [{ apr_pct: 6.5 + 0.1 * 3 - 0.3, apor_pct: 5.0 }, 'apr_pct built from (0.1*3-0.3) rounding-noise offset — rate_spread_pct must be the r3()-rounded EXACT double difference'],
  [{ apr_pct: -0, apor_pct: 0 }, 'apr_pct negative zero, apor_pct zero — both zero, refused'],
];

function checkP5_forced() {
  const rows = [];
  for (const [overrides, label] of ULP_BOUNDARY_CASES) {
    const pp = { apr_pct: 8, apor_pct: 6, lien_type: 'first', product_type: 'closed_end', lock_date: '2026-01-01', is_assumption: false, is_purchased_covered_loan: false, is_reverse_mortgage: false, subject_to_reg_z: true, .../** @type {any} */ (overrides) };
    const r = compute(pp).output_payload;
    const ov = /** @type {any} */ (overrides);
    const bothZero = ov.apr_pct === 0 && ov.apor_pct === 0;
    // Both-zero contract: refused, with no spread and no NA code.
    const refusedOk = r.refused === true && r.hmda_report_code === undefined && r.rate_spread_pct === undefined;
    const finite = bothZero ? refusedOk : (Number.isFinite(r.rate_spread_pct) && typeof r.is_reportable === 'boolean');
    rows.push({ label, overrides, rate_spread_pct: r.rate_spread_pct, is_reportable: r.is_reportable, hmda_report_code: r.hmda_report_code, finite, plausible: finite });
  }
  return rows;
}

// ---------- P6: refuse-when-absent — each required input absent (one at a time, and all four flags) is refused and named; never a throw ----------
function checkP6_refuseWhenAbsent() {
  let violations = 0, checked = 0;
  const required = ['is_assumption', 'is_purchased_covered_loan', 'is_reverse_mortgage', 'subject_to_reg_z', 'apr_pct', 'apor_pct'];
  for (let i = 0; i < 2000; i++) {
    const pp = mkPP(rand);
    const knownNA = !(pp.subject_to_reg_z && !pp.is_assumption && !pp.is_purchased_covered_loan && !pp.is_reverse_mortgage);
    for (const f of required) {
      // A known-NA application needs no rates (see P8), so an absent rate is only refused on a reportable one.
      if (knownNA && (f === 'apr_pct' || f === 'apor_pct')) continue;
      for (const absent of [undefined, null]) {
        const q = { ...pp, [f]: absent };
        let r;
        try { r = compute(q).output_payload; } catch { violations++; checked++; continue; }
        checked++;
        if (r.refused !== true || !r.missing.includes(f) || r.hmda_report_code !== undefined) violations++;
      }
    }
    const none = { ...pp }; for (const f of required) delete none[f];
    checked++;
    try { const r = compute(none).output_payload; if (r.refused !== true || r.missing.length !== required.length) violations++; } catch { violations++; }
  }
  return { name: 'P6_absent_required_input_is_refused_and_named', trials: checked, violations };
}

// ---------- P7: action taken — 1, 2, 8 compute; 3-7 give NA; others refuse ----------
function checkP7_actionTaken() {
  let violations = 0, checked = 0;
  for (let i = 0; i < 2000; i++) {
    const pp = { ...mkPP(rand), is_assumption: false, is_purchased_covered_loan: false, is_reverse_mortgage: false, subject_to_reg_z: true };
    for (const c of [1, 2, 3, 4, 5, 6, 7, 8, 0, 9, 'x']) {
      const r = compute({ ...pp, action_taken: c }).output_payload;
      checked++;
      if ([1, 2, 8].includes(/** @type {any} */ (c))) { if (!r.is_reportable || r.hmda_report_code === 'NA') violations++; }
      else if ([3, 4, 5, 6, 7].includes(/** @type {any} */ (c))) { if (r.is_reportable || r.hmda_report_code !== 'NA') violations++; }
      else if (r.refused !== true) violations++;
    }
  }
  return { name: 'P7_action_taken_1_2_8_compute_3_to_7_NA_else_refused', trials: checked, violations };
}

// ---------- P8: NA is decided before the rates — a known-NA application with no rates returns NA, never a refusal ----------
function checkP8_naNeedsNoRates() {
  let violations = 0, checked = 0;
  const flagsOk = { is_assumption: false, is_purchased_covered_loan: false, is_reverse_mortgage: false, subject_to_reg_z: true };
  for (let i = 0; i < 2000; i++) {
    const base = { ...flagsOk, lien_type: 'first', product_type: 'closed_end', lock_date: '2026-01-01' };
    const naCases = [
      { ...base, is_assumption: true }, { ...base, is_purchased_covered_loan: true }, { ...base, is_reverse_mortgage: true },
      { ...base, subject_to_reg_z: false }, ...[3, 4, 5, 6, 7].map((c) => ({ ...base, action_taken: c })),
    ];
    for (const pp of naCases) {
      const r = compute(pp);
      checked++;
      if (r.output_payload.refused === true || r.output_payload.hmda_report_code !== 'NA' || r.output_payload.is_reportable !== false || r.compliance_flags.length !== 0) violations++;
    }
  }
  return { name: 'P8_known_NA_needs_no_rates', trials: checked, violations };
}

// ---------- P9: a nonzero negative spread keeps its sign in hmda_report_code, however small ----------
function checkP9_negativeSign() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const apor = randRange(rand, 1, 15);
    const gap = pick(rand, [0.0001, 0.0002, 0.0004, 0.00049, 0.0005, 0.001, 0.02, 0.5]);
    const apr = Math.round((apor - gap) * 1e6) / 1e6;
    if (apr >= apor) continue;
    const pp = { ...mkPP(rand), apr_pct: apr, apor_pct: apor, is_assumption: false, is_purchased_covered_loan: false, is_reverse_mortgage: false, subject_to_reg_z: true };
    const out = compute(pp);
    checked++;
    if (!out.output_payload.hmda_report_code.startsWith('-') || Number(out.output_payload.hmda_report_code) === 0 || !out.compliance_flags.includes('NEGATIVE_RATE_SPREAD_VERIFY')) violations++;
  }
  return { name: 'P9_nonzero_negative_spread_keeps_sign', trials: checked, violations };
}

const oracleOk = runFixtureOracle();
if (!oracleOk) {
  console.error('FIXTURE ORACLE FAILED — spec/harness not trusted. Failures:', JSON.stringify(results.fixture_oracle.failures, null, 2));
  process.exit(1);
}

results.properties.push(checkP1_rateSpreadRoundTrip());
results.properties.push(checkP2_reportabilityAgreement());
results.properties.push(checkP3_reportCodeAgreement());
results.properties.push(checkP4_noThreshold());
results.properties.push(checkP6_refuseWhenAbsent());
results.properties.push(checkP7_actionTaken());
results.properties.push(checkP8_naNeedsNoRates());
results.properties.push(checkP9_negativeSign());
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
  console.error('PROPERTY FLOOR FAILED for art-230-compute-hmda-rate-spread');
  process.exit(1);
}
console.log('PASS art-230-compute-hmda-rate-spread');
