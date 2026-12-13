// art-656-derivatives-margin-workbench.proptest.mjs -- floor property test (FV-PBT-FLOOR-BUILD-SPEC.md).
// kernel_digest_at_authoring: sha256:4fbd2e5c7c21a3b59ceebca274b7a1b752db9611c3d86cd80e2242494ea5da2c
// kernel_digest_at_authoring: sha256:4fbd2e5c7c21a3b59ceebca274b7a1b752db9611c3d86cd80e2242494ea5da2c (re-stamped 2026-12-01: strict-input fix, prior sha256:12fe0722)
// spec: DERIV-WORKFLOWS-BUILD-SPEC.md Sec6 (DERIV-WF-MARGIN-1 row), AT-01/AT-02/AT-05 formulas.
// human_sign_off: PENDING
//
// SCOPE: floor tier only, NOT a proof, NOT Dafny. float_sensitive: YES -- margin/PnL/cross-margin
// math is continuous arithmetic over price, notional, correlation, weight, all round6/round4
// rounded -- ULP-boundary forcing is MANDATORY per FV-PBT-FLOOR-BUILD-SPEC.md Sec3.
//
// Checks: fixture-oracle gate, determinism, output-shape (no NaN/undefined anywhere), a fixed
// health-tier rule re-derivation, a buffer/margin-balance identity re-derivation, a cross-margin
// benefit-tier differential re-derivation, and forced ULP/degenerate-domain boundary cases.
//
// Run: node chaingraph/kernels/__proptests__/art-656-derivatives-margin-workbench.proptest.mjs

import { compute } from '../art-656-derivatives-margin-workbench.kernel.mjs';
import { runFixtureOracle, summarize, findShapeViolations, mulberry32, pick } from './_pbt-common.mjs';

const KERNEL_ID = 'art-656-derivatives-margin-workbench';
const rand = mulberry32(0x656A11);

const SIDES = ['long', 'short'];
const VMM_CLASSES = ['regulated_dcm', 'offshore_perp'];

function randRange(rng, lo, hi) { return lo + rng() * (hi - lo); }

function randomPP(rng) {
  const notional = randRange(rng, 0, 500000);
  const hasCross = rng() < 0.5;
  const imr = randRange(rng, 0.01, 0.5);
  const pp = {
    event_market: {
      side: pick(rng, SIDES),
      strike: randRange(rng, -1000, 1000),
      settlement_value: randRange(rng, -1200, 1200),
      unit_value: randRange(rng, 0.01, 1000),
      n_contracts: randRange(rng, 0, 1000),
      min_price: -1000,
      max_price: 1000,
    },
    margin: {
      side: pick(rng, SIDES),
      entry_price: randRange(rng, 0.01, 200000),
      mark_price: randRange(rng, 0.01, 200000),
      notional,
      margin_posted: randRange(rng, 0, notional || 1000),
      margin_mode: rng() < 0.5 ? 'isolated' : 'cross',
      venue_margin_model: {
        class: pick(rng, VMM_CLASSES),
        label: 'fuzz-venue',
        imr,
        mmr: randRange(rng, 0.005, imr), // strict input: mmr must not exceed imr
      },
    },
  };
  if (hasCross) {
    pp.cross_margin = {
      position_b_notional: randRange(rng, 0, 500000),
      position_b_imr: randRange(rng, 0.01, 0.5),
      correlation: randRange(rng, -1, 1),
      weight_a: randRange(rng, 0, 1),
      weight_b: randRange(rng, 0, 1),
    };
  }
  return pp;
}

const TRIALS = 5000;

// ---------- P1: determinism -- same policy_parameters -> byte-identical output_payload ----------
function checkP1_determinism() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = randomPP(rand);
    const a = JSON.stringify(compute(pp).output_payload);
    const b = JSON.stringify(compute(pp).output_payload);
    checked++;
    if (a !== b) violations++;
  }
  return { name: 'P1_determinism', checked, violations };
}

// ---------- P2: output shape -- no NaN/undefined/non-finite anywhere in output_payload ----------
function checkP2_output_shape() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = randomPP(rand);
    const { output_payload } = compute(pp);
    checked++;
    if (findShapeViolations(output_payload).length > 0) violations++;
  }
  return { name: 'P2_output_shape_no_nan_undefined', checked, violations };
}

// ---------- P3: health tier matches the documented fixed buffer_pct rule exactly ----------
function checkP3_healthTierAgreement() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = randomPP(rand);
    const { output_payload } = compute(pp);
    checked++;
    const { buffer_pct, health } = output_payload.margin;
    const expected = buffer_pct > 100 ? 'GREEN' : buffer_pct > 0 ? 'AMBER' : 'RED';
    if (health !== expected) violations++;
  }
  return { name: 'P3_health_matches_fixed_buffer_pct_tier_rule', checked, violations };
}

// ---------- P4: identity -- buffer == margin_balance - maintenance_threshold (re-derived) ----------
function checkP4_bufferIdentity() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = randomPP(rand);
    const { output_payload } = compute(pp);
    checked++;
    const m = output_payload.margin;
    const expected = Math.round((m.margin_balance - m.maintenance_threshold) * 1e6) / 1e6;
    if (Math.abs(expected - m.buffer) > 1e-6) violations++;
  }
  return { name: 'P4_buffer_equals_margin_balance_minus_maintenance', checked, violations };
}

// ---------- P5 (differential): cross-margin benefit tier matches the documented efficiency_ratio thresholds ----------
function checkP5_benefitTierDifferential() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = randomPP(rand);
    const { output_payload } = compute(pp);
    if (!output_payload.cross_margin) continue;
    checked++;
    const { efficiency_ratio, benefit } = output_payload.cross_margin;
    const expected = efficiency_ratio < 0.75 ? 'SIGNIFICANT'
      : efficiency_ratio <= 0.90 ? 'MODERATE'
      : efficiency_ratio < 1.0 ? 'MINIMAL'
      : 'NONE';
    if (benefit !== expected) violations++;
  }
  return { name: 'P5_cross_margin_benefit_tier_differential', checked, violations };
}

// ---------- P6 (mandatory): ULP-boundary + degenerate-domain forcing ----------
// Strict input: every boundary case is a COMPLETE valid input with one override, or a deliberate
// refusal (refuse: true). The kernel never defaults a bad value, so a refused case must carry
// input_valid false, a non-empty input_issues list and INPUT_REFUSED.
function validBase() {
  return {
    event_market: { side: 'long', strike: 0, settlement_value: 0, unit_value: 1, n_contracts: 1, min_price: -10, max_price: 10 },
    margin: {
      side: 'long', entry_price: 100, mark_price: 100, notional: 100, margin_posted: 10, margin_mode: 'isolated',
      venue_margin_model: { class: 'regulated_dcm', imr: 0.1, mmr: 0.05 },
    },
  };
}
function withOverrides(over) {
  const pp = validBase();
  for (const k of Object.keys(over)) pp[k] = typeof over[k] === 'object' && !Array.isArray(over[k]) && over[k] !== null && pp[k] ? { ...pp[k], ...over[k] } : over[k];
  return pp;
}
const ULP_BOUNDARY_CASES = [
  [{}, false, 'a complete minimal valid input — must not throw or produce NaN'],
  [null, true, 'fully empty policy_parameters — must be refused, never defaulted'],
  [{ margin: { notional: 0, entry_price: 1, mark_price: 1, margin_posted: 0 } }, false, 'zero notional — div-by-zero guard on liquidation_price and leverage_ratio must hold'],
  [{ margin: { venue_margin_model: { class: 'regulated_dcm', imr: 0.1, mmr: 0 } } }, true, 'venue_margin_model.mmr = 0 — must be refused, never clamped to a floor'],
  [{ margin: { entry_price: 0.1 * 3 } }, false, 'entry_price = 0.1*3 (classic non-exact double) — must round-trip through round6 without throwing'],
  [{ margin: { notional: Number.MAX_SAFE_INTEGER / 1e3, entry_price: Number.MAX_SAFE_INTEGER / 1e6, mark_price: Number.MAX_SAFE_INTEGER / 1e6, margin_posted: 1 } }, false, 'notional/entry_price near MAX_SAFE_INTEGER scale — must remain finite or fall back to 0 via round6'],
  [{ event_market: { min_price: 5, max_price: -5, settlement_value: 0, strike: 0 } }, true, 'inverted min/max range — must be refused'],
  [{ cross_margin: { position_b_notional: 0, position_b_imr: 0.1, correlation: 1, weight_a: 1, weight_b: 1 } }, false, 'cross-margin with a zero-notional B leg and correlation at +1 — must stay finite'],
  [{ cross_margin: { position_b_notional: 0, position_b_imr: 0, correlation: 1 } }, true, 'position_b_imr = 0 — must be refused, never clamped'],
  [{ margin: { notional: 100, entry_price: 100, mark_price: 100 + Number.EPSILON, margin_posted: 10, side: 'long' } }, false, 'mark_price 1 epsilon above entry_price — buffer_pct/health must not flip on float noise'],
  [{ margin: { margin_mode: 'cross', notional: 5000, entry_price: 100, mark_price: 100, margin_posted: 500 }, cross_margin: { position_b_notional: 100, correlation: -1, weight_a: 0.5 * 3 / 3, weight_b: 0.7 } }, false, 'weight_a = 0.5*3/3 (non-exact double) + correlation at -1 — efficiency_ratio must stay finite'],
  [{ cross_margin: { position_b_notional: 100, correlation: 1.5 } }, true, 'correlation outside [-1, 1] — must be refused, never clamped'],
];

function checkP6_forced() {
  const rows = [];
  for (const [over, refuse, label] of ULP_BOUNDARY_CASES) {
    const pp = over === null ? {} : withOverrides(over);
    const { output_payload, compliance_flags } = compute(pp);
    const violations = findShapeViolations(output_payload);
    let plausible;
    let health = null;
    if (refuse) {
      plausible = violations.length === 0 && output_payload.input_valid === false
        && output_payload.input_issues.length > 0 && compliance_flags.includes('INPUT_REFUSED')
        && output_payload.margin === null;
    } else {
      health = output_payload.margin && output_payload.margin.health;
      plausible = violations.length === 0 && output_payload.input_valid === true
        && ['GREEN', 'AMBER', 'RED'].includes(health);
    }
    rows.push({ label, health, plausible, violations });
  }
  return rows;
}

// ---------- P7: strict input -- every defect class is refused, never coerced, clamped or defaulted ----------
function checkP7_strictRefusal() {
  const spoilers = [
    (p) => { p.event_market.side = 'SHORT'; },
    (p) => { p.margin.side = 'Long'; },
    (p) => { p.margin.margin_mode = 'CROSS'; },
    (p) => { p.margin.venue_margin_model.class = 'unknown_class'; },
    (p) => { p.margin.venue_margin_model.imr = 10; },
    (p) => { p.margin.venue_margin_model.imr = null; },
    (p) => { p.margin.venue_margin_model.mmr = p.margin.venue_margin_model.imr + 0.01; },
    (p) => { p.margin.notional = -1; },
    (p) => { p.margin.mark_price = 0; },
    (p) => { p.margin.entry_price = 0; },
    (p) => { p.margin.entry_price = '100'; },
    (p) => { p.event_market.strike = ''; },
    (p) => { delete p.margin; },
  ];
  let violations = 0, checked = 0;
  for (let i = 0; i < 2000; i++) {
    const pp = randomPP(rand);
    pick(rand, spoilers)(pp);
    const { output_payload, compliance_flags } = compute(pp);
    checked++;
    if (output_payload.input_valid !== false || !compliance_flags.includes('INPUT_REFUSED')
      || output_payload.input_issues.length === 0 || output_payload.margin !== null) violations++;
  }
  return { name: 'P7_strict_input_always_refused', checked, violations };
}

// ---------- run ----------
let oracle;
try {
  oracle = runFixtureOracle(KERNEL_ID, compute);
} catch (e) {
  oracle = { total: 1, failures: [{ name: 'fixture-oracle-load', expected: '(compute() implemented)', got: String((e && e.message) || e) }] };
}
const properties = [
  checkP1_determinism(),
  checkP2_output_shape(),
  checkP3_healthTierAgreement(),
  checkP4_bufferIdentity(),
  checkP5_benefitTierDifferential(),
  checkP7_strictRefusal(),
];
const boundaryForced = checkP6_forced();
const anyBoundaryImplausible = boundaryForced.some((b) => !b.plausible);
if (anyBoundaryImplausible) {
  console.error('BOUNDARY FORCING FAILURES:', JSON.stringify(boundaryForced.filter((b) => !b.plausible), null, 2));
}

console.log(`[${KERNEL_ID}] float-sensitive floor property test.`);
const ok = summarize(KERNEL_ID, oracle, properties) && !anyBoundaryImplausible;
process.exit(ok ? 0 : 1);
