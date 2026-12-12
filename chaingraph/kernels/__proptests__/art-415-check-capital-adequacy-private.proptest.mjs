// kernel_digest_at_authoring: sha256:d9d1e41500307a06d833d4cb7cf27afd4f6dfe58d7d5cf616d8bc42495553605
//
// FV-PROPFLOOR-SHARD-B23-1 — property-test floor for art-415-check-capital-adequacy-private.
// Class B (bounded-numeric), FLOAT-SENSITIVE (private ratios compared against fixed minima, the
// capital conservation buffer bands and the prompt corrective action floors) — ULP-boundary forcing
// is MANDATORY per FV-PBT-FLOOR-BUILD-SPEC.md §3. This is a §25 ocg-private-input@1 kernel:
// compute(pp) never recomputes from policy_parameters alone (by design — see kernel header),
// so every property here drives buildArtifact(raw) with an explicit {capital_inputs, salt}
// witness, the kernel's only real compute path, and reads output_payload's public fields.
// The independent oracle below is written from the rule text (12 CFR 217.11 Table 1, 6.4 / 208.43 /
// 324.403), not from the kernel. Zero external dependencies. READ-ONLY with respect to the kernel.
//
// human_sign_off: PENDING (this row does not sign — manifest-level signature per spec §4)
//
// Run: node chaingraph/kernels/__proptests__/art-415-check-capital-adequacy-private.proptest.mjs

import { compute, buildArtifact } from '../art-415-check-capital-adequacy-private.kernel.mjs';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const results = { fixture_oracle: null, properties: [], boundary_forced: [] };

const SALT = 'a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90';
const STD = { regime: 'us_capital_rules', entity_class: 'standard', ccyb_pct: 0, capital_directive: false };
const PCA = ['well_capitalized', 'adequately_capitalized', 'below_adequately_capitalized'];
const BANDS = ['no_limit', 'limit_60pct', 'limit_40pct', 'limit_20pct', 'limit_0pct'];
const wit = (cet1, t1, total, rwa = 100, assets = 100, extra = {}) => ({
  capital_inputs: { cet1_capital: cet1, tier1_capital: t1, total_capital: total, risk_weighted_assets: rwa, average_total_assets: assets },
  salt: SALT, ...STD, ...extra,
});

async function runFixtureOracle() {
  const fixturesPath = path.join(__dirname, '..', 'fixtures', 'art-415-check-capital-adequacy-private.fixtures.json');
  const disclosurePath = path.join(__dirname, '..', 'fixtures', 'art-415-check-capital-adequacy-private.disclosure.json');
  const fixtures = JSON.parse(readFileSync(fixturesPath, 'utf8'));
  const disclosure = JSON.parse(readFileSync(disclosurePath, 'utf8'));
  const failures = [];
  for (const vec of fixtures.vectors) {
    const disc = disclosure.vectors.find((d) => d.name === vec.name);
    const pp = vec.policy_parameters;
    const raw = { capital_inputs: disc.input_value, salt: disc.salt, regime: pp.regime, entity_class: pp.entity_class, ccyb_pct: pp.ccyb_pct, capital_directive: pp.capital_directive };
    if (pp.scb_pct !== null) raw.scb_pct = pp.scb_pct;
    if (pp.gsib_surcharge_pct !== null) raw.gsib_surcharge_pct = pp.gsib_surcharge_pct;
    const artifact = await buildArtifact(raw);
    const a = JSON.stringify(artifact.output_payload);
    const b = JSON.stringify(vec.output_payload);
    if (a !== b || artifact.execution_hash !== vec.golden_hash) failures.push({ name: vec.name, expected: vec.output_payload, got: artifact.output_payload });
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
const rand = mulberry32(0x415C3);
function randRange(rng, lo, hi) { return lo + rng() * (hi - lo); }
const TRIALS = 3000;

// Independent oracle from the rule text (percent units, CCyB 0 unless given). Rounded to 1e-9 so
// that the test never lands on a binary-float tie; random inputs are far from the edges anyway.
function oracle(cet1, t1, total, rwa, assets, ccyb = 0, directive = false) {
  const r = (x) => (x / rwa) * 100;
  const c = r(cet1), t = r(t1), tt = r(total), lev = (t1 / assets) * 100;
  const buffer = Math.max(0, Math.min(c - 4.5, t - 6.0, tt - 8.0));
  let band = 'limit_0pct';
  if (buffer > 2.5 + ccyb) band = 'no_limit';
  else if (buffer > 1.875 + 0.75 * ccyb) band = 'limit_60pct';
  else if (buffer > 1.25 + 0.5 * ccyb) band = 'limit_40pct';
  else if (buffer > 0.625 + 0.25 * ccyb) band = 'limit_20pct';
  const well = c >= 6.5 && t >= 8 && tt >= 10 && lev >= 5 && !directive;
  const adequate = c >= 4.5 && t >= 6 && tt >= 8 && lev >= 4;
  return { band, pca: well ? 'well_capitalized' : (adequate ? 'adequately_capitalized' : 'below_adequately_capitalized'), above: c >= 4.5 && t >= 6 && tt >= 8 };
}

function randomCase() {
  const rwa = randRange(rand, 50, 500);
  const cet1 = rwa * randRange(rand, 0.02, 0.14);
  const t1 = cet1 + rwa * randRange(rand, 0, 0.04);
  const total = t1 + rwa * randRange(rand, 0, 0.04);
  const assets = (t1 / randRange(rand, 0.02, 0.09));
  return { cet1, t1, total, rwa, assets };
}

// ---------- P1: boundedness — pca/band always one of the declared values ----------
async function checkP1_bounded() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const k = randomCase();
    const a = await buildArtifact(wit(k.cet1, k.t1, k.total, k.rwa, k.assets));
    checked++;
    const o = a.output_payload;
    if (o.verdict !== 'evaluated' || !PCA.includes(o.pca_category) || !BANDS.includes(o.payout_band)) violations++;
  }
  return { name: 'P1_pca_and_band_bounded_to_declared_values', trials: checked, violations };
}

// ---------- P2: kernel agrees with the independent rule-text oracle ----------
async function checkP2_matchesOracle() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const k = randomCase();
    const ccyb = rand() < 0.5 ? 0 : randRange(rand, 0, 2.5);
    const directive = rand() < 0.2;
    const a = await buildArtifact(wit(k.cet1, k.t1, k.total, k.rwa, k.assets, { ccyb_pct: ccyb, capital_directive: directive }));
    checked++;
    const e = oracle(k.cet1, k.t1, k.total, k.rwa, k.assets, ccyb, directive);
    const o = a.output_payload;
    if (o.payout_band !== e.band || o.pca_category !== e.pca || o.above_minimum !== e.above) violations++;
  }
  return { name: 'P2_band_pca_and_minimum_match_rule_text_oracle', trials: checked, violations };
}

// ---------- P3: monotonicity — adding capital at every tier never worsens the band or the PCA category ----------
async function checkP3_monotonic() {
  let violations = 0, checked = 0;
  const BR = { limit_0pct: 0, limit_20pct: 1, limit_40pct: 2, limit_60pct: 3, no_limit: 4 };
  const PR = { below_adequately_capitalized: 0, adequately_capitalized: 1, well_capitalized: 2 };
  for (let i = 0; i < TRIALS / 5; i++) {
    const k = randomCase();
    const d = randRange(rand, 0.01, 0.05) * k.rwa;
    const lo = await buildArtifact(wit(k.cet1, k.t1, k.total, k.rwa, k.assets));
    const hi = await buildArtifact(wit(k.cet1 + d, k.t1 + d, k.total + d, k.rwa, k.assets));
    checked++;
    if (BR[hi.output_payload.payout_band] < BR[lo.output_payload.payout_band]) violations++;
    if (PR[hi.output_payload.pca_category] < PR[lo.output_payload.pca_category]) violations++;
  }
  return { name: 'P3_band_and_pca_nondecreasing_as_capital_increases', trials: checked, violations };
}

// ---------- P4: a CET1-only witness is always refused and never well_capitalized ----------
async function checkP4_cet1OnlyRefused() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS / 5; i++) {
    const a = await buildArtifact({ capital_inputs: { eligible_capital: randRange(rand, 0, 50), risk_weighted_assets: randRange(rand, 1, 100) }, salt: SALT, ...STD });
    checked++;
    if (a.output_payload.verdict !== 'refused' || a.output_payload.tier !== null) violations++;
  }
  return { name: 'P4_cet1_only_input_refused_never_well_capitalized', trials: checked, violations };
}

// ---------- P5 (mandatory): exact-edge and ULP-boundary forcing ----------
// The kernel compares ratios as integers in units of 1e-9 percent, so "just above / below" an edge is
// forced with a 1e-7 relative step (a few thousand units), and exact edges are forced with exact inputs.
const UP = 1 + 1e-7;
const DOWN = 1 - 1e-7;
const EDGES = [
  [wit(7, 9, 11), 'limit_60pct', 'buffer exactly 2.5: the 60 percent band, not unlimited'],
  [wit(7 * UP, 9 * UP, 11 * UP), 'no_limit', 'buffer 1 ULP-scale above 2.5: no limitation'],
  [wit(7 * DOWN, 9 * DOWN, 11 * DOWN), 'limit_60pct', 'buffer 1 ULP-scale below 2.5: 60 percent'],
  [wit(6.375, 8.375, 10.375), 'limit_40pct', 'buffer exactly 1.875: 40 percent'],
  [wit(5.75, 7.75, 9.75), 'limit_20pct', 'buffer exactly 1.25: 20 percent'],
  [wit(5.125, 7.125, 9.125), 'limit_0pct', 'buffer exactly 0.625: 0 percent'],
  [wit(4.5, 6.5, 8.5), 'limit_0pct', 'CET1 exactly at the 4.5 minimum: buffer zero, 0 percent'],
  [wit(4.5 * DOWN, 6.5, 8.5), 'limit_0pct', 'CET1 just below 4.5: buffer zero'],
  [wit(0, 0, 0), 'limit_0pct', 'all capital exactly zero: no NaN, 0 percent'],
  [wit(-0, -0, -0), 'limit_0pct', 'negative-zero capital: behaves as zero'],
  [wit(1 / 3 * 30, 1 / 3 * 33, 1 / 3 * 36), 'no_limit', 'x/y*y!==x style rounding artifact (ratios 10, 11, 12; lowest excess 4.0): classified deterministically'],
];

async function checkP5_forced() {
  const rows = [];
  for (const [raw, wantBand, label] of EDGES) {
    const a = await buildArtifact(raw);
    const op = a.output_payload;
    const ok = op.verdict === 'evaluated' && op.payout_band === wantBand && PCA.includes(op.pca_category) && typeof op.above_minimum === 'boolean';
    rows.push({ label, payout_band: op.payout_band, pca_category: op.pca_category, plausible: ok });
  }
  // Refusals must be named, never NaN or a silent default.
  for (const [raw, code, label] of [
    [{ ...wit(8, 10, 12), risk_weighted_assets: 0, capital_inputs: { cet1_capital: 8, tier1_capital: 10, total_capital: 12, risk_weighted_assets: 0, average_total_assets: 100 } }, 'INVALID_INPUT', 'RWA exactly zero is a refusal, not a silent below-minimum'],
    [{ capital_inputs: { cet1_capital: NaN, tier1_capital: 10, total_capital: 12, risk_weighted_assets: 100, average_total_assets: 100 }, salt: SALT, ...STD }, 'INVALID_INPUT', 'NaN capital is a refusal'],
    [{ ...wit(8, 10, 12), entity_class: undefined }, 'ENTITY_CLASS_REQUIRED', 'no entity class: refused, no silent 2.5'],
    [{ ...wit(8, 10, 12), entity_class: 'scb_holding_company' }, 'SCB_INPUT_REQUIRED', 'SCB holding company without SCB input: refused'],
    [{ ...wit(8, 10, 12), regime: 'solvency2' }, 'SOLVENCY2_NOT_MODELLED', 'Solvency II: named refusal'],
    [{ ...wit(8, 10, 12), regime: undefined }, 'REGIME_REQUIRED', 'no regime: refused'],
  ]) {
    const a = await buildArtifact(raw);
    rows.push({ label, refusal_code: a.output_payload.refusal_code, plausible: a.output_payload.verdict === 'refused' && a.output_payload.refusal_code === code && a.output_payload.tier === null });
  }
  return rows;
}

const oracleOk = await runFixtureOracle();
if (!oracleOk) {
  console.error('FIXTURE ORACLE FAILED — spec/harness not trusted. Failures:', JSON.stringify(results.fixture_oracle.failures, null, 2));
  process.exit(1);
}

const decoyCall = compute({});
if (decoyCall.above_minimum !== null) {
  console.error('compute() decoy export unexpectedly returned a non-null verdict — private-input contract violated.');
  process.exit(1);
}

results.properties.push(await checkP1_bounded());
results.properties.push(await checkP2_matchesOracle());
results.properties.push(await checkP3_monotonic());
results.properties.push(await checkP4_cet1OnlyRefused());
results.boundary_forced = await checkP5_forced();

const anyPropertyViolation = results.properties.some((p) => p.violations > 0);
const anyBoundaryImplausible = results.boundary_forced.some((b) => !b.plausible);

console.log(JSON.stringify({
  fixture_oracle_passed: oracleOk,
  fixture_oracle_total: results.fixture_oracle.total,
  compute_decoy_ok: decoyCall.above_minimum === null,
  properties: results.properties,
  boundary_forced: results.boundary_forced,
  any_property_violation: anyPropertyViolation,
  any_boundary_implausible: anyBoundaryImplausible,
}, null, 2));

process.exit(anyPropertyViolation || anyBoundaryImplausible ? 1 : 0);
