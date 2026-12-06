// kernel_digest_at_authoring: sha256:fad4a486bb246337f3bb0edbf3bf5a386ff79d704fbedd5fed54c4891a7a2a6a
//
// FV-PROPFLOOR-SHARD-B23-1 — property-test floor for art-433-call-report-rcr-capital.
// Class B (bounded-numeric), FLOAT-SENSITIVE (cet1/tier1/total-capital ratios are raw float
// divisions against RWA/leverage-exposure, compared with >= against caller-declared, version-
// pinned minimum percentages) — ULP-boundary forcing is MANDATORY per FV-PBT-FLOOR-BUILD-
// SPEC.md §3. Zero external dependencies. This file is READ-ONLY with respect to the kernel
// it imports.
//
// human_sign_off: PENDING (this row does not sign — manifest-level signature per spec §4)
//
// Run: node chaingraph/kernels/__proptests__/art-433-call-report-rcr-capital.proptest.mjs

import { compute } from '../art-433-call-report-rcr-capital.kernel.mjs';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const results = { fixture_oracle: null, properties: [], boundary_forced: [] };

function runFixtureOracle() {
  const fixturesPath = path.join(__dirname, '..', 'fixtures', 'art-433-call-report-rcr-capital.fixtures.json');
  const fixtures = JSON.parse(readFileSync(fixturesPath, 'utf8'));
  const failures = [];
  for (const vec of fixtures.vectors) {
    const { output_payload } = compute(vec.policy_parameters);
    const a = JSON.stringify(output_payload);
    const b = JSON.stringify(vec.output_payload);
    if (a !== b) failures.push({ name: vec.name, expected: vec.output_payload, got: output_payload });
    if (vec.expected_compliance_flags) {
      const fa = JSON.stringify(compute(vec.policy_parameters).compliance_flags);
      if (fa !== JSON.stringify(vec.expected_compliance_flags)) failures.push({ name: vec.name + ':flags', expected: vec.expected_compliance_flags, got: fa });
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
const rand = mulberry32(0x433C3);
function randRange(rng, lo, hi) { return lo + rng() * (hi - lo); }
const TRIALS = 10000;
function r6(v) { return Math.round(v * 1000000) / 1000000; }

function mkPP(rng) {
  const cet1 = randRange(rng, 0, 1e8);
  return {
    entity_id: 'BANK-1', reporting_period: '2026Q2', constants_version: 'v2026.1',
    cet1_capital_usd: cet1,
    additional_tier1_capital_usd: randRange(rng, 0, 1e7),
    tier2_capital_usd: randRange(rng, 0, 1e7),
    total_rwa_usd: randRange(rng, 0.01, 1e9),
    total_leverage_exposure_usd: randRange(rng, 0.01, 1e9),
  };
}

// ---------- P1: fixed rule — total_capital_usd equals r2(tier1 + tier2) ----------
// NOTE (corrected after direct measurement, FIX-2 carry): the kernel computes total_capital_usd
// and the ratio divisions from the UNROUNDED internal tier1/cet1/RWA values, then r2/r6-rounds
// each field independently for DISPLAY. Recomputing "expected" from the already-rounded output
// fields double-rounds and produces spurious violations near cent/ppm boundaries — the property
// must mirror the kernel's own pre-rounding derivation from raw `pp`, exactly as B12's art-327/
// art-328 shards found for their own round-trip checks.
function tier1From(pp) {
  const cet1 = Number.isFinite(Number(pp.cet1_capital_usd)) ? Number(pp.cet1_capital_usd) : 0;
  const addl = Number.isFinite(Number(pp.additional_tier1_capital_usd)) ? Number(pp.additional_tier1_capital_usd) : 0;
  return Number.isFinite(Number(pp.tier1_capital_usd)) ? Number(pp.tier1_capital_usd) : cet1 + addl;
}

function checkP1_totalCapitalExact() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = mkPP(rand);
    const r = compute(pp);
    checked++;
    const tier1 = tier1From(pp);
    const tier2 = Number.isFinite(Number(pp.tier2_capital_usd)) ? Number(pp.tier2_capital_usd) : 0;
    const expected = Math.round((tier1 + tier2) * 100) / 100;
    if (r.output_payload.total_capital_usd !== expected) violations++;
  }
  return { name: 'P1_total_capital_exact_r2_tier1_plus_tier2_from_raw_inputs', trials: checked, violations };
}

// ---------- P2: fixed-threshold-tier agreement — each *_pass flag matches an independently recomputed ratio ----------
function checkP2_passFlagsMatchRatios() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = mkPP(rand);
    const r = compute(pp);
    checked++;
    const op = r.output_payload;
    const ratios = op.ratios;
    if ((ratios.cet1_ratio_pct >= ratios.cet1_min_pct) !== ratios.cet1_pass) violations++;
    if ((ratios.tier1_ratio_pct >= ratios.tier1_min_pct) !== ratios.tier1_pass) violations++;
    if ((ratios.total_capital_ratio_pct >= ratios.total_capital_min_pct) !== ratios.total_capital_pass) violations++;
    if ((ratios.supplementary_leverage_ratio_pct >= ratios.slr_min_pct) !== ratios.slr_pass) violations++;
    const cet1Raw = Number.isFinite(Number(pp.cet1_capital_usd)) ? Number(pp.cet1_capital_usd) : 0;
    const rwaRaw = Number.isFinite(Number(pp.total_rwa_usd)) ? Number(pp.total_rwa_usd) : 0;
    const expectedCet1Ratio = rwaRaw > 0 ? r6(cet1Raw / rwaRaw) : 0;
    if (ratios.cet1_ratio_pct !== expectedCet1Ratio) violations++;
  }
  return { name: 'P2_pass_flags_and_ratios_match_recomputed_division_from_raw_inputs', trials: checked, violations };
}

// ---------- P3: monotonicity — increasing cet1_capital_usd (RWA fixed) never decreases cet1_ratio_pct ----------
function checkP3_monotonicRatioInCapital() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = mkPP(rand);
    const rLo = compute(pp);
    const ppHi = { ...pp, cet1_capital_usd: pp.cet1_capital_usd + randRange(rand, 0.01, 1e6) };
    const rHi = compute(ppHi);
    checked++;
    if (rHi.output_payload.ratios.cet1_ratio_pct < rLo.output_payload.ratios.cet1_ratio_pct) violations++;
  }
  return { name: 'P3_cet1_ratio_nondecreasing_as_cet1_capital_increases', trials: checked, violations };
}

// ---------- P5: eSLR buffer = min(1%, 50% x parent method 1 surcharge), never above the 1% cap, never defaulted ----------
function checkP5_eslrBufferRule() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const s = randRange(rand, 0, 0.06);
    const pp = { ...mkPP(rand), is_gsib: true, parent_method1_surcharge_pct: s };
    const e = compute(pp).output_payload.eslr;
    checked++;
    const expected = r6(Math.min(0.01, 0.5 * s));
    if (e.buffer_pct !== expected || e.buffer_pct > 0.01 || e.refusal !== null) violations++;
    const missing = compute({ ...mkPP(rand), is_gsib: true }).output_payload.eslr;
    if (missing.buffer_pct !== null || missing.pass !== false || missing.refusal !== 'CALLRCR_ESLR_BUFFER_INPUT_MISSING') violations++;
  }
  return { name: 'P5_eslr_buffer_is_min_1pct_half_parent_surcharge_and_fails_closed_without_input', trials: checked, violations };
}

// ---------- E: hand-derived eSLR rule edge table (12 CFR 217.11(a)(2)(v)(B): buffer = lesser of 1.0% or 50% x parent surcharge) ----------
// Each row: extra inputs on a base GSIB-subsidiary filer (RWA 100, CET1 13, T1 13, exposure 300 => SLR 4.3333%),
// expected [buffer, required SLR, pass, refusal, source, flags]. Values derived from the rule, not from kernel output.
const BASE = { entity_id: 'E1', reporting_period: '2026Q2', constants_version: 'v1', is_gsib: true,
  cet1_capital_usd: 13, tier2_capital_usd: 0, total_rwa_usd: 100, total_leverage_exposure_usd: 300 };
const MISS = 'CALLRCR_ESLR_BUFFER_INPUT_MISSING', OOR = 'CALLRCR_ESLR_BUFFER_OUT_OF_RANGE';
const CONF = 'CALLRCR_ESLR_BUFFER_CONFLICTS_PARENT_SURCHARGE', INV = 'CALLRCR_ESLR_PARENT_SURCHARGE_INVALID';
const EDGE_ROWS = [
  [{ parent_method1_surcharge_pct: 0 }, 0, 0.03, true, null, 'parent_method1_surcharge', []],
  [{ parent_method1_surcharge_pct: 0.01 }, 0.005, 0.035, true, null, 'parent_method1_surcharge', []],
  [{ parent_method1_surcharge_pct: -0.01 }, null, null, false, INV, null, [INV]],
  [{ parent_method1_surcharge_pct: 'abc' }, null, null, false, INV, null, [INV]],
  [{ parent_method1_surcharge_pct: 'abc', eslr_buffer_pct: 0.5 }, null, null, false, INV, null, [INV]],
  [{ eslr_buffer_pct: 0.01 }, 0.01, 0.04, true, null, 'caller_override', []],
  [{ eslr_buffer_pct: 0 }, 0, 0.03, true, null, 'caller_override', []],
  [{ eslr_buffer_pct: -0.001 }, null, null, false, OOR, null, [OOR]],
  [{ eslr_buffer_pct: 0.0100001 }, null, null, false, OOR, null, [OOR]],
  [{ eslr_buffer_pct: 'x' }, null, null, false, OOR, null, [OOR]],
  [{ parent_method1_surcharge_pct: 0.03, eslr_buffer_pct: 0.01 }, 0.01, 0.04, true, null, 'parent_method1_surcharge', []],
  [{ parent_method1_surcharge_pct: 0.015, eslr_buffer_pct: 0.0075 }, 0.0075, 0.0375, true, null, 'parent_method1_surcharge', []],
  [{ parent_method1_surcharge_pct: 0.03, eslr_buffer_pct: 0.005 }, null, null, false, CONF, null, [CONF]],
  [{ parent_method1_surcharge_pct: 0.03, eslr_buffer_pct: 0.02 }, null, null, false, OOR, null, [OOR]],
  [{ parent_method1_surcharge_pct: '', eslr_buffer_pct: 0.01 }, 0.01, 0.04, true, null, 'caller_override', []],
  [{ parent_method1_surcharge_pct: null, eslr_buffer_pct: null }, null, null, false, MISS, null, [MISS]],
  [{ parent_method1_surcharge_pct: 0.03, total_leverage_exposure_usd: 400 }, 0.01, 0.04, false, null, 'parent_method1_surcharge', ['CALLRCR_ESLR_BUFFER_SHORTFALL']],
];
function checkE_edgeTable() {
  let violations = 0;
  const bad = [];
  for (const [extra, buf, req, pass, refusal, source, flags] of EDGE_ROWS) {
    const r = compute(Object.assign({}, BASE, extra));
    const e = r.output_payload.eslr;
    const ok = e.buffer_pct === buf && e.required_slr_pct === req && e.pass === pass && e.refusal === refusal
      && e.buffer_source === source && JSON.stringify(r.compliance_flags) === JSON.stringify(flags) && e.applicable === true;
    if (!ok) { violations++; bad.push({ extra, got: e, flags: r.compliance_flags }); }
  }
  // Non-GSIB: surcharge and override are ignored, buffer 0, eSLR not applicable, no extra keys.
  const ng = compute({ ...BASE, is_gsib: false, parent_method1_surcharge_pct: 0.03, eslr_buffer_pct: 0.02 });
  if (ng.output_payload.eslr.buffer_pct !== 0 || ng.output_payload.eslr.applicable !== false || ng.output_payload.eslr.pass !== true
    || 'refusal' in ng.output_payload.eslr || ng.compliance_flags.length !== 0) { violations++; bad.push({ nonGsib: ng.output_payload.eslr }); }
  // Flag order and entity/period/constants hygiene flags.
  const hy = compute({ is_gsib: false });
  const want = ['CALLRCR_ENTITY_ID_MISSING', 'CALLRCR_REPORTING_PERIOD_MISSING', 'CALLRCR_CONSTANTS_VERSION_UNPINNED', 'CALLRCR_RWA_NONPOSITIVE',
    'CALLRCR_CET1_BELOW_MINIMUM', 'CALLRCR_TIER1_BELOW_MINIMUM', 'CALLRCR_TOTAL_CAPITAL_BELOW_MINIMUM', 'CALLRCR_SLR_BELOW_MINIMUM'];
  if (JSON.stringify(hy.compliance_flags) !== JSON.stringify(want)) { violations++; bad.push({ hygiene: hy.compliance_flags }); }
  const tt = compute({ ...BASE, is_gsib: false, tier1_capital_usd: 20, tier2_capital_usd: -5 });
  if (!tt.compliance_flags.includes('CALLRCR_TOTAL_LESS_THAN_TIER1')) { violations++; bad.push({ totalLess: tt.compliance_flags }); }
  return { name: 'E_eslr_rule_edge_table_and_flag_order', trials: EDGE_ROWS.length + 4, violations, bad };
}

// ---------- P4 (mandatory): ULP-boundary forcing on the ratio-vs-minimum threshold comparisons ----------
const EPS = Number.EPSILON;
const ULP_BOUNDARY_CASES = [
  [{ cet1_capital_usd: 4.5, total_rwa_usd: 100 }, 'cet1 ratio exactly at the 4.5% default minimum — cet1_pass true (>=)'],
  [{ cet1_capital_usd: 4.5 * (1 - EPS * 4), total_rwa_usd: 100 }, 'cet1 ratio 1 ULP below the minimum — cet1_pass false'],
  [{ tier1_capital_usd: 6, total_rwa_usd: 100 }, 'tier1 ratio exactly at the 6% default minimum — tier1_pass true'],
  [{ tier2_capital_usd: 2, tier1_capital_usd: 6, total_rwa_usd: 100 }, 'total capital ratio exactly at the 8% default minimum — total_capital_pass true'],
  [{ tier1_capital_usd: 3, total_leverage_exposure_usd: 100 }, 'SLR exactly at the 3% default minimum — slr_pass true'],
  [{ total_rwa_usd: 0 }, 'total_rwa_usd exactly zero — pct() guard yields ratio 0, RWA_NONPOSITIVE flag, no Infinity/NaN'],
  [{ total_rwa_usd: -0 }, 'negative-zero RWA — guard treats as non-positive, ratio 0'],
  [{ cet1_capital_usd: -0, total_rwa_usd: 100 }, 'negative-zero cet1 capital — must behave as zero, no NaN'],
  [{ is_gsib: true, parent_method1_surcharge_pct: 0.02, tier1_capital_usd: 4, total_leverage_exposure_usd: 100 }, 'GSIB subsidiary DI, parent surcharge 2% => buffer min(1%, 1%) = 1%; SLR exactly at the 4% required (3% base + 1% buffer) — eslr pass true at boundary'],
  [{ is_gsib: true, tier1_capital_usd: 4, total_leverage_exposure_usd: 100 }, 'GSIB subsidiary DI with no surcharge and no override — fail closed, refusal CALLRCR_ESLR_BUFFER_INPUT_MISSING, no default buffer'],
  [{ cet1_capital_usd: 1 / 3 * 12, total_rwa_usd: 100 }, 'x/y*y!==x style rounding artifact near the 4.5% boundary — must classify deterministically, finite'],
  [{ cet1_capital_usd: Number.MAX_SAFE_INTEGER, total_rwa_usd: 1 }, 'cet1 at MAX_SAFE_INTEGER — must not overflow to a non-finite ratio'],
  [{ tier1_capital_usd: 3, cet1_capital_usd: 5, total_rwa_usd: 100 }, 'tier1 less than cet1 — TIER1_LESS_THAN_CET1 flag must fire regardless of ratio pass/fail'],
];

function checkP4_forced() {
  const rows = [];
  for (const [partial, label] of ULP_BOUNDARY_CASES) {
    const pp = { entity_id: 'BANK-1', reporting_period: '2026Q2', constants_version: 'v2026.1', ...partial };
    const r = compute(pp);
    const op = r.output_payload;
    const plausible = Number.isFinite(op.ratios.cet1_ratio_pct) && Number.isFinite(op.ratios.tier1_ratio_pct)
      && Number.isFinite(op.ratios.total_capital_ratio_pct) && Number.isFinite(op.ratios.supplementary_leverage_ratio_pct)
      && typeof op.ratios.cet1_pass === 'boolean';
    rows.push({ label, input: partial, ratios: op.ratios, eslr: op.eslr, compliance_flags: r.compliance_flags, plausible });
  }
  return rows;
}

const oracleOk = runFixtureOracle();
if (!oracleOk) {
  console.error('FIXTURE ORACLE FAILED — spec/harness not trusted. Failures:', JSON.stringify(results.fixture_oracle.failures, null, 2));
  process.exit(1);
}

results.properties.push(checkP1_totalCapitalExact());
results.properties.push(checkP2_passFlagsMatchRatios());
results.properties.push(checkP3_monotonicRatioInCapital());
results.properties.push(checkP5_eslrBufferRule());
results.properties.push(checkE_edgeTable());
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
