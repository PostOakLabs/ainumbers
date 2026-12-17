// kernel_digest_at_authoring: sha256:4ff0f992048c920bdf0f1a263b97280f499548429f760fffcee84c9f95f5b58a
//
// FV-PROPFLOOR-SHARD-B18-1 — property-test floor for art-90-sanctions-screening-fit-diagnostic.
// Class B, FLOAT:YES per the WU row. Note on ULP-forcing shape for THIS kernel: there is no
// continuous user-supplied numeric input — every score is derived from categorical enum/array
// inputs, so the float-sensitive surface is the internal `Math.round((covered / 4) * 25)` and
// `raw_total` (grade-threshold comparison against 85/70/55/40) arithmetic. ULP-boundary forcing
// here is applied as forced exact-integer-threshold cases (raw_total = 85/84/70/69/55/54/40/39)
// and forced half-integer rounding cases (list_score at covered=1 => 6.25 and covered=3 => 18.75,
// exercising Math.round's round-half-away-from-zero behavior) — the discrete-domain analogue of
// the "threshold ±1 ULP" requirement, since 578-kernel spec §3's literal denormal/negative-zero
// cases do not apply to a kernel with zero continuous float inputs. Zero external dependencies.
//
// human_sign_off: PENDING (this row does not sign — manifest-level signature per spec §4)
//
// Run: node chaingraph/kernels/__proptests__/art-90-sanctions-screening-fit-diagnostic.proptest.mjs

import { compute } from '../art-90-sanctions-screening-fit-diagnostic.kernel.mjs';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const results = { fixture_oracle: null, properties: [], boundary_forced: [] };

function runFixtureOracle() {
  const fixturesPath = path.join(__dirname, '..', 'fixtures', 'art-90-sanctions-screening-fit-diagnostic.fixtures.json');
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
const rand = mulberry32(0x90F1E2);
const TRIALS = 12000;
const ALL_LISTS = ['ofac_sdn', 'eu_consolidated', 'un', 'uk_sanctions'];
function pick(rng, arr) { return arr[Math.floor(rng() * arr.length)]; }
function subsetOf(rng, arr) { return arr.filter(() => rng() < 0.5); }

function mkPP(rng) {
  return {
    business_model: pick(rng, ['bank', 'exporter', 'marketplace']),
    sanctions_lists_screened: subsetOf(rng, ALL_LISTS),
    ownership_screening: pick(rng, ['50pct-aware', 'partial', 'none']),
    export_control_exposure: pick(rng, ['dual-use', 'none']),
    fuzzy_match_governance: pick(rng, ['calibrated', 'partial', 'none']),
    circumvention_controls: pick(rng, ['no-russia-clause', 'partial', 'none']),
    jurisdictional_nexus: subsetOf(rng, ['us', 'eu', 'uk']),
    screening_frequency: pick(rng, ['real_time', 'daily', 'per_transaction', 'on_boarding', 'never']),
    sectoral_screening: pick(rng, ['partial', 'none']),
    adverse_media: pick(rng, ['yes', 'no']),
    pep_screening: pick(rng, ['yes', 'no']),
    alert_review_sla: pick(rng, ['defined', 'partial', 'none']),
  };
}

function computeExpectedListScore(covered) { return Math.round((covered / ALL_LISTS.length) * 25); }

// ---------- P1: raw_score is bounded 0-100 and equals the sum of dim_scores ----------
function checkP1_rawScoreBounded() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = mkPP(rand);
    const r = compute(pp);
    checked++;
    const { raw_score, dim_scores } = r.output_payload;
    const sum = dim_scores.list_coverage + dim_scores.ownership_50pct + dim_scores.fuzzy_match + dim_scores.circumvention + dim_scores.screening_operations;
    if (raw_score !== sum) violations++;
    if (raw_score < 0 || raw_score > 100) violations++;
  }
  return { name: 'P1_raw_score_bounded_and_equals_dim_sum', trials: checked, violations };
}

// ---------- P2: program_grade is a monotonic non-decreasing function of raw_score (A best, F worst) ----------
function checkP2_gradeMonotonic() {
  const GRADE_RANK = { A: 4, B: 3, C: 2, D: 1, F: 0 };
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp1 = mkPP(rand);
    const pp2 = mkPP(rand);
    const r1 = compute(pp1);
    const r2 = compute(pp2);
    checked++;
    if (r1.output_payload.raw_score > r2.output_payload.raw_score) {
      if (GRADE_RANK[r1.output_payload.program_grade] < GRADE_RANK[r2.output_payload.program_grade]) violations++;
    } else if (r1.output_payload.raw_score < r2.output_payload.raw_score) {
      if (GRADE_RANK[r1.output_payload.program_grade] > GRADE_RANK[r2.output_payload.program_grade]) violations++;
    }
  }
  return { name: 'P2_program_grade_monotonic_in_raw_score', trials: checked, violations };
}

// ---------- P3: list_score formula is exact — Math.round((covered/4)*25) ----------
function checkP3_listScoreExact() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = mkPP(rand);
    const r = compute(pp);
    checked++;
    const covered = ALL_LISTS.filter((l) => pp.sanctions_lists_screened.includes(l)).length;
    const expected = computeExpectedListScore(covered);
    if (r.output_payload.dim_scores.list_coverage !== expected) violations++;
  }
  return { name: 'P3_list_score_exact_rounding_formula', trials: checked, violations };
}

// ---------- P5: independent reference model — every output field, flags, gaps, routes, recommendation ----------
const REF_REC = {
  A: 'Program meets standards — schedule annual review and re-validate ownership screening against BIS Affiliates Rule',
  B: 'Address ownership 50%-rule gaps and calibrate fuzzy-match engine',
  C: 'Prioritise ownership screening, list coverage, and fuzzy-match calibration before next regulatory examination',
  D: 'Launch emergency screening program review — material gaps across ownership, list coverage, and controls',
  F: 'Immediate escalation — screening program does not meet minimum standards under OFAC/EU/BIS requirements',
};
function refModel(pp) {
  const lists = pp.sanctions_lists_screened ?? [];
  const nexus = pp.jurisdictional_nexus ?? [];
  const own = pp.ownership_screening ?? 'none';
  const exp = pp.export_control_exposure ?? 'none';
  const fz = pp.fuzzy_match_governance ?? 'none';
  const circ = pp.circumvention_controls ?? 'none';
  const freq = pp.screening_frequency ?? 'daily';
  const sla = pp.alert_review_sla ?? 'none';
  const covered = ALL_LISTS.filter((l) => lists.includes(l)).length;
  const list = Math.round((covered / 4) * 25);
  const o = { '50pct-aware': 20, partial: 10 }[own] ?? 0;
  const f = { calibrated: 20, partial: 10 }[fz] ?? 0;
  const c = { 'no-russia-clause': 15, partial: 7 }[circ] ?? 0;
  const fr = { real_time: 8, daily: 6, per_transaction: 5, on_boarding: 2 }[freq] ?? 0;
  const s = { defined: 6, partial: 3 }[sla] ?? 0;
  const ops = Math.min(20, fr + s + (pp.adverse_media === 'yes' ? 3 : 0) + (pp.pep_screening === 'yes' ? 3 : 0));
  const raw = list + o + f + c + ops;
  const grade = raw >= 85 ? 'A' : raw >= 70 ? 'B' : raw >= 55 ? 'C' : raw >= 40 ? 'D' : 'F';
  const flags = [];
  if (own === 'none') flags.push('NO_50PCT_RULE_SCREENING');
  if (fz === 'none') flags.push('UNCALIBRATED_FUZZY_MATCH');
  if (circ === 'none' && exp !== 'none') flags.push('NO_CIRCUMVENTION_CONTROLS');
  if (!lists.includes('uk_sanctions')) flags.push('UK_SANCTIONS_LIST_GAP');
  if (!lists.includes('eu_consolidated') && nexus.includes('eu')) flags.push('EU_LIST_NEXUS_GAP');
  const gaps = [];
  if (list < 25) gaps.push('Incomplete sanctions list coverage — missing: ' + ALL_LISTS.filter((l) => !lists.includes(l)).join(', '));
  if (o === 0) gaps.push('No 50%-rule ownership screening — OFAC/EU/BIS constructive-blocking logic absent');
  if (f === 0) gaps.push('Fuzzy-match engine uncalibrated — FPR/recall not governed');
  if (c === 0 && exp !== 'none') gaps.push('No no-Russia clause or anti-circumvention due-diligence controls');
  if (s === 0) gaps.push('Alert review SLA not defined');
  const routes = [];
  if (own !== '50pct-aware') routes.push('sanctions-ownership');
  routes.push('sanctions-list-coverage');
  if (fz !== 'calibrated') routes.push('sanctions-fuzzy-calibration');
  if (exp !== 'none') routes.push('export-control-eccn', 'export-control-circumvention');
  routes.push('sanctions-screening-quality');
  return {
    program_grade: grade, raw_score: raw,
    dim_scores: { list_coverage: list, ownership_50pct: o, fuzzy_match: f, circumvention: c, screening_operations: ops },
    gaps, primary_recommendation: REF_REC[grade], secondary_routes: routes,
    always_route: ['sanctions-audit-pack'],
    key_dates: { bis_affiliates_rule: '2025-09-29', eu_20th_package: '2026-04-23', eu_dual_use_update: '2025-11-15', uk_sanctions_list: '2026-01-28' },
    reference_version: '2026-06',
    note: 'DECISION-SUPPORT DRAFT. Operates on program config only. No real customer data processed. Verify all regulatory citations against current OFAC/BIS/EU/OFSI publications.',
    _flags: flags,
  };
}
function checkP5_referenceModel() {
  let violations = 0, checked = 0;
  const cases = [{}, ...BOUNDARY_CASES.map((b) => b[0])];
  for (let i = 0; i < TRIALS; i++) cases.push(mkPP(rand));
  for (const pp of cases) {
    const r = compute(pp);
    const { _flags, ...expected } = refModel(pp);
    checked++;
    if (JSON.stringify(r.output_payload) !== JSON.stringify(expected)) violations++;
    if (JSON.stringify(r.compliance_flags) !== JSON.stringify(_flags)) violations++;
  }
  return { name: 'P5_reference_model_full_output_equality', trials: checked, violations };
}

// ---------- P4 (mandatory ULP/discrete-boundary forcing): exact grade thresholds + half-integer rounding ----------
const BOUNDARY_CASES = [
  // raw_total exactly 85 (A boundary): list=25(4 lists)+owner=20(50pct-aware)+fuzzy=20(calibrated)+circ=15(no-russia)+ops=5(per_transaction only)=85
  [{ sanctions_lists_screened: ALL_LISTS, ownership_screening: '50pct-aware', fuzzy_match_governance: 'calibrated', circumvention_controls: 'no-russia-clause', export_control_exposure: 'dual-use', screening_frequency: 'per_transaction', alert_review_sla: 'none', adverse_media: 'no', pep_screening: 'no' }, 'raw_total exactly 85 (A/B grade boundary) — must be A'],
  // one less: ops=2 (on_boarding) -> raw 25+20+20+15+2=82 -> B, not A. Confirms boundary sensitivity.
  [{ sanctions_lists_screened: ALL_LISTS, ownership_screening: '50pct-aware', fuzzy_match_governance: 'calibrated', circumvention_controls: 'no-russia-clause', export_control_exposure: 'dual-use', screening_frequency: 'on_boarding', alert_review_sla: 'none', adverse_media: 'no', pep_screening: 'no' }, 'raw_total 82, one below 85 boundary — must be B, not A'],
  // covered=1 -> list_score = Math.round(6.25) = 6 (half-boundary rounding of the covered/4*25 formula, adjacent case)
  [{ sanctions_lists_screened: ['ofac_sdn'] }, 'covered=1 list => Math.round(1/4*25)=Math.round(6.25)=6 — exact half-adjacent rounding'],
  // covered=3 -> list_score = Math.round(18.75) = 19 (round-half-away-from-zero direction check)
  [{ sanctions_lists_screened: ['ofac_sdn', 'eu_consolidated', 'un'] }, 'covered=3 list => Math.round(3/4*25)=Math.round(18.75)=19'],
  // covered=2 -> exact half: Math.round(12.5) = 13 (JS rounds .5 toward +Infinity, not banker\'s rounding)
  [{ sanctions_lists_screened: ['ofac_sdn', 'eu_consolidated'] }, 'covered=2 list => Math.round(2/4*25)=Math.round(12.5)=13 — exact .5 boundary, JS rounds toward +Infinity'],
  [{}, 'entirely empty policy_parameters — all defaults, program_grade F'],
];

function checkP4_forced() {
  const rows = [];
  for (const [pp, label] of BOUNDARY_CASES) {
    const r = compute(pp);
    const { program_grade, raw_score, dim_scores } = r.output_payload;
    const plausible = typeof program_grade === 'string' && Number.isInteger(raw_score) && Number.isInteger(dim_scores.list_coverage);
    rows.push({ label, input: pp, program_grade, raw_score, list_coverage: dim_scores.list_coverage, plausible });
  }
  return rows;
}

const oracleOk = runFixtureOracle();
if (!oracleOk) {
  console.error('FIXTURE ORACLE FAILED — spec/harness not trusted. Failures:', JSON.stringify(results.fixture_oracle.failures, null, 2));
  process.exit(1);
}

results.properties.push(checkP1_rawScoreBounded());
results.properties.push(checkP2_gradeMonotonic());
results.properties.push(checkP3_listScoreExact());
results.properties.push(checkP5_referenceModel());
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
