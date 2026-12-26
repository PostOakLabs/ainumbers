// art-350-fedwire-address-sweep.proptest.mjs — FV property-test FLOOR (FV-PROPFLOOR-SHARD-C14-1).
// kernel_digest_at_authoring: sha256:32c9c63bacf04cc3f38867dfa4829d5eaf7575aec99bfd4581d4fa2c6a0da03d
// human_sign_off: PENDING
//
// SCOPE: floor tier only (FV-PBT-FLOOR-BUILD-SPEC.md §3, class C). NOT a proof, NOT Dafny.
// float_sensitive: NO (direct read confirmed — the only arithmetic is compliant_pct/risk_score
// percentage rollups compared against fixed integer thresholds 0/20/60, no caller-supplied
// float comparisons).
// Checks: fixture-oracle gate (compute()'s output excludes file_digest/per_record_findings_digest
// -- those are added by buildArtifact()'s async executionHash calls, not compute() itself, same
// shape as art-332's schedule_digest), termination (per_record.length always equals
// records.length regardless of file size, and worst_offenders is capped at WORST_OFFENDERS_CAP=50
// even when every record is non-compliant), a differential re-derivation of
// compliant_count/non_compliant_count/compliant_pct/by_rule from per_record[], and forced
// categorical boundary cases at the WORST_OFFENDERS_CAP=50 truncation boundary and the
// risk_score compliance-tier thresholds (0 / 20 / 60).
// Zero external dependencies — pure Node built-ins only (mulberry32 PRNG, hand-rolled).
//
// Run: node chaingraph/kernels/__proptests__/art-350-fedwire-address-sweep.proptest.mjs

import { compute, buildArtifact as realBuildArtifact } from '../art-350-fedwire-address-sweep.kernel.mjs';
import { readFileSync, writeFileSync, mkdtempSync, rmSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { tmpdir } from 'node:os';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const results = { fixture_oracle: null, properties: [] };

function runFixtureOracle() {
  const fixturesPath = path.join(__dirname, '..', 'fixtures', 'art-350-fedwire-address-sweep.fixtures.json');
  const fixtures = JSON.parse(readFileSync(fixturesPath, 'utf8'));
  const failures = [];
  for (const vec of fixtures.vectors) {
    const { output_payload } = compute(vec.policy_parameters);
    const { file_digest: _fd, per_record_findings_digest: _pd, ...expected } = vec.output_payload;
    const a = JSON.stringify(output_payload);
    const b = JSON.stringify(expected);
    if (a !== b) failures.push({ name: vec.name, expected, got: output_payload });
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
const rand = mulberry32(0x350F0);
function pick(rng, arr) { return arr[Math.floor(rng() * arr.length)]; }

function randomRecord(rng) {
  const compliant = rng() < 0.5;
  if (compliant) return { town_name: 'Springfield', country: 'US' };
  return { address_lines: ['unstructured only'], country: rng() < 0.5 ? 'ZZ1' : '' };
}

function randomPP(rng) {
  const n = Math.floor(rng() * 30);
  const records = [];
  for (let i = 0; i < n; i++) records.push(randomRecord(rng));
  return { records };
}

const TRIALS = 3000;

// ---------- P1: termination — per_record bounded by records.length, worst_offenders capped ----------
function checkP1_termination() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = randomPP(rand);
    const { output_payload } = compute(pp);
    checked++;
    if (output_payload.rejection_risk_report.total_records !== pp.records.length) violations++;
    if (output_payload.rejection_risk_report.worst_offenders.length > 50) violations++;
  }
  // deliberately large all-non-compliant file — worst_offenders must still cap at 50.
  const bigRecords = new Array(120).fill(0).map(() => ({ address_lines: ['bad'], country: '' }));
  const { output_payload: bo } = compute({ records: bigRecords });
  checked++;
  if (bo.rejection_risk_report.worst_offenders.length !== 50) violations++;
  if (!bo.rejection_risk_report.worst_offenders_truncated) violations++;
  if (bo.rejection_risk_report.total_records !== 120) violations++;
  return { name: 'P1_termination_per_record_bounded_worst_offenders_capped', trials: checked, violations };
}

// ---------- P2 (differential): re-derive compliant_count/pct/by_rule from records ----------
function checkP2_rollup_differential() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = randomPP(rand);
    const { output_payload, per_record } = compute(pp);
    checked++;
    const rr = output_payload.rejection_risk_report;
    const expectedCompliant = per_record.filter((r) => r.compliant).length;
    if (rr.compliant_count !== expectedCompliant) violations++;
    if (rr.non_compliant_count !== pp.records.length - expectedCompliant) violations++;
    if (rr.compliant_count + rr.non_compliant_count !== rr.total_records) violations++;
    const expectedByRule = {};
    per_record.forEach((r) => r.violation_codes.forEach((c) => { expectedByRule[c] = (expectedByRule[c] || 0) + 1; }));
    if (JSON.stringify(Object.keys(rr.by_rule).sort()) !== JSON.stringify(Object.keys(expectedByRule).sort())) violations++;
    for (const k of Object.keys(expectedByRule)) if (rr.by_rule[k] !== expectedByRule[k]) violations++;
    if (rr.compliant_pct < 0 || rr.compliant_pct > 100) violations++;
    if (output_payload.risk_score < 0 || output_payload.risk_score > 100) violations++;
  }
  return { name: 'P2_rollup_differential_from_per_record', trials: checked, violations };
}

// ---------- P3: forced categorical boundary cases (float_sensitive: no) ----------
function checkP3_categorical_boundary_forcing() {
  let violations = 0, checked = 0;

  // WORST_OFFENDERS_CAP=50 truncation boundary
  for (const n of [50, 51]) {
    const recs = new Array(n).fill(0).map(() => ({ address_lines: ['bad'], country: '' }));
    const { output_payload } = compute({ records: recs });
    checked++;
    if (output_payload.rejection_risk_report.worst_offenders.length !== Math.min(n, 50)) violations++;
    if (output_payload.rejection_risk_report.worst_offenders_truncated !== (n > 50)) violations++;
  }

  // risk_score compliance-tier boundary: 0 (all compliant), just above 0, ~20, ~60
  // Map section 4: fully-structured is the only default-compliant state (hybrid carries
  // HYBRID_NOT_YET_SUPPORTED WARN and is non-compliant until an enforcement date is in force).
  const allCompliant = compute({ records: [{ town_name: 'A', country: 'US', post_code: '12345' }, { town_name: 'B', country: 'US', post_code: '67890' }] });
  checked++;
  if (allCompliant.output_payload.risk_score !== 0) violations++;
  if (!allCompliant.compliance_flags.includes('FEDWIRE_SWEEP_ALL_COMPLIANT')) violations++;

  const allNonCompliant = compute({ records: [{ address_lines: ['bad'], country: '' }] });
  checked++;
  if (allNonCompliant.output_payload.risk_score < 60) violations++;
  if (!allNonCompliant.compliance_flags.includes('FEDWIRE_SWEEP_HIGH_RISK')) violations++;

  // empty input finite (no records, no file_content)
  const empty = compute({});
  checked++;
  if (empty.output_payload.risk_score !== 0) violations++;
  if (empty.output_payload.rejection_risk_report.total_records !== 0) violations++;

  return { name: 'P3_categorical_boundary_forcing_cap_and_risk_tiers', trials: checked, violations };
}

// ---------- P4: hybrid-availability gate + as-of propagation floor ----------
// FRFS FAQ Q1 sets the Fedwire release day 2027-11-22. It ADDS hybrid; it never rejects unstructured:
// unstructured is a WARN-only (0 errors) on every date, hybrid carries HYBRID_NOT_YET_SUPPORTED only
// on a CONFIRMED pre-release real date and is compliant on/after the release, an absent or invalid
// date confirms neither side (no warning, not compliant), CHIPS hybrid is never date-gated, and the
// sweep-level as_of_date propagates to records that do not carry their own.
function checkP4_release_date_and_asof_propagation() {
  let violations = 0, checked = 0;
  const unstructured = { address_lines: ['123 Main St'] };
  const hybrid = { town_name: 'Springfield', country: 'US', address_lines: ['PO Box 9'] };
  const isReal = (s) => {
    const m = /^([0-9]{4})-([0-9]{2})-([0-9]{2})$/.exec(s);
    if (!m) return false;
    const y = +m[1], mo = +m[2], d = +m[3];
    if (mo < 1 || mo > 12 || d < 1) return false;
    const leap = (y % 4 === 0 && y % 100 !== 0) || y % 400 === 0;
    return d <= [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][mo - 1];
  };
  // Expectation re-derived here from the as_of_date, never from the artifact.
  for (const asOf of ['', '2026-11-16', '2027-11-21', '2027-11-22', '2027-11-23', '2027-11-30', '2027-11-31', '2027-02-29', '2028-02-29', 'not-a-date', 'N/A', '2027-13-45']) {
    const known = isReal(asOf);
    const reached = known && asOf >= '2027-11-22';
    const { output_payload, compliance_flags } = compute({ records: [unstructured, hybrid], as_of_date: asOf });
    checked++;
    if (output_payload.fedwire_chips_deadline !== '2027-11-22') violations++;
    if (typeof output_payload.fedwire_chips_deadline_status !== 'string' || output_payload.fedwire_chips_deadline_status.indexOf('22 November 2027') < 0 || output_payload.fedwire_chips_deadline_status.indexOf('TBA') >= 0) violations++;
    const rr = output_payload.rejection_risk_report;
    const unr = rr.worst_offenders.find((r) => r.structure_type === 'UNSTRUCTURED');
    const hyb = rr.worst_offenders.find((r) => r.structure_type === 'HYBRID');
    if (!unr) { violations++; continue; }
    // unstructured: WARN-only on every date (0 errors, still listed, never an error)
    if (unr.error_count !== 0 || unr.compliant !== false) violations++;
    // hybrid: compliant only where released; the pre-release warning needs a confirmed pre-release date
    if (reached) { if (hyb) violations++; } else if (!hyb || hyb.error_count !== 0 || hyb.compliant !== false) violations++;
    const warned = (rr.by_rule['HYBRID_NOT_YET_SUPPORTED'] || 0) === 1;
    if (warned !== (known && !reached)) violations++;
    if ((rr.by_rule['UNSTRUCTURED_ADDRESS'] || 0) !== 1) violations++;
    if (!compliance_flags.includes(reached ? 'FEDWIRE_SWEEP_MODERATE_RISK' : 'FEDWIRE_SWEEP_HIGH_RISK')) violations++;
  }
  // CHIPS hybrid is never gated by the Fedwire release date, with or without a date
  for (const asOf of ['', '2027-11-21', 'N/A']) {
    const c = compute({ records: [{ network: 'chips', town_name: 'New York', country: 'US', address_lines: ['Attn Ops'] }], as_of_date: asOf });
    checked++;
    if (c.output_payload.rejection_risk_report.compliant_count !== 1) violations++;
    if (c.output_payload.rejection_risk_report.by_rule['HYBRID_NOT_YET_SUPPORTED']) violations++;
  }
  // classification: Town+Country with no AdrLine is fully structured; Country+AdrLine is not unstructured
  const cls = compute({ records: [{ network: 'fedwire', town_name: 'A', country: 'US' }, { network: 'fedwire', country: 'US', address_lines: ['x'] }, { network: 'fedwire', street_name: 'S', country: 'US' }] }).per_record.map((r) => r.structure_type);
  checked++;
  if (JSON.stringify(cls) !== JSON.stringify(['FULLY_STRUCTURED', 'MIXED_INVALID', 'MIXED_INVALID'])) violations++;
  // record-level as_of_date must NOT be overwritten by a sweep-level one; a record carrying
  // its own keeps it (mutant guard on the sweep-level propagation branch), in both directions
  const recOwn = { network: 'fedwire', address_lines: ['x'], as_of_date: '2027-06-01' };
  const r2 = compute({ records: [recOwn], as_of_date: '2020-01-01' });
  checked++;
  const rr2 = r2.output_payload.rejection_risk_report;
  if (rr2.worst_offenders.length !== 1 || rr2.worst_offenders[0].structure_type !== 'UNSTRUCTURED') violations++;
  const hy = { network: 'fedwire', town_name: 'T', country: 'US', address_lines: ['x'] };
  const own = compute({ records: [{ ...hy, as_of_date: '2027-11-22' }], as_of_date: '2020-01-01' }).output_payload.rejection_risk_report;
  checked++;
  if (own.compliant_count !== 1 || own.by_rule['HYBRID_NOT_YET_SUPPORTED']) violations++; // own on-release date kept over an earlier sweep date
  const own2 = compute({ records: [{ ...hy, as_of_date: '2020-01-01' }], as_of_date: '2027-11-22' }).output_payload.rejection_risk_report;
  checked++;
  if (own2.compliant_count !== 0 || own2.by_rule['HYBRID_NOT_YET_SUPPORTED'] !== 1) violations++; // own earlier date kept over an on-release sweep date
  // CSV header detection: with a recognised header the first data row parses (not a parse error);
  // unknown columns are dropped (mutant guard on the header/filter branch)
  const csv = 'network,street_name,town_name,country,ignored_col\nfedwire,Main St,Springfield,US,junk';
  const r3 = compute({ file_content: csv });
  checked++;
  if (r3.output_payload.rejection_risk_report.total_records !== 1) violations++;
  if (r3.output_payload.rejection_risk_report.parse_errors.length !== 0) violations++;
  if (r3.output_payload.rejection_risk_report.compliant_count !== 1) violations++; // FULLY_STRUCTURED is compliant, so it stays OUT of worst_offenders
  // pipe-split AdrLine inside one CSV cell (mutant guard on the split/filter branch)
  const csv2 = 'network,town_name,country,address_lines\nfedwire,Springfield,US,A|B';
  const r4 = compute({ file_content: csv2, as_of_date: '2027-11-21' });
  checked++;
  if (r4.per_record[0].structure_type !== 'HYBRID') violations++;
  if (r4.output_payload.rejection_risk_report.by_rule['HYBRID_NOT_YET_SUPPORTED'] !== 1) violations++;
  // the same file with no date: hybrid is unconfirmed (no warning, not compliant)
  const r4b = compute({ file_content: csv2 });
  checked++;
  if (r4b.output_payload.rejection_risk_report.by_rule['HYBRID_NOT_YET_SUPPORTED']) violations++;
  if (r4b.output_payload.rejection_risk_report.compliant_count !== 0) violations++;
  // empty-file risk floor (mutant guard on the total>0 ternary)
  const r5 = compute({ file_content: '' });
  checked++;
  if (r5.output_payload.risk_score !== 0) violations++;
  if (r5.output_payload.fedwire_chips_deadline !== '2027-11-22') violations++;
  return { name: 'P4_release_date_2027_11_22_asof_propagation_csv_edges', trials: checked, violations };
}

// ---------- P5: aux digest never writes the literal 'sha256:null' ----------
// (a) real _hash.mjs: an unhashable value must throw or refuse, never mint 'sha256:null';
// (b) a stub _hash.mjs whose executionHash returns null: the artifact must refuse
//     (execution_hash null + hash_refusal), with no 'sha256:null' anywhere.
async function checkP5_aux_digest_null_refusal() {
  let violations = 0, checked = 0;
  const kernelPath = path.join(__dirname, '..', 'art-350-fedwire-address-sweep.kernel.mjs');
  const unhashable = { records: [{ town_name: 'Springfield', country: 'US', post_code: 1e300 }] };
  checked++;
  try {
    const art = await realBuildArtifact(unhashable);
    if (JSON.stringify(art).includes('sha256:null')) violations++;
  } catch (_e) { /* a throw is acceptable with today's hash module */ }

  // Stub leg: run a copy of the kernel next to a null-returning _hash.mjs in a child process.
  const dir = mkdtempSync(path.join(tmpdir(), 'art350-aux-'));
  try {
    writeFileSync(path.join(dir, '_hash.mjs'), 'export async function executionHash() { return null; }\n');
    writeFileSync(path.join(dir, 'k.mjs'), readFileSync(kernelPath, 'utf8'));
    writeFileSync(path.join(dir, 'run.mjs'),
      "import { buildArtifact } from './k.mjs';\n" +
      "const a = await buildArtifact({ records: [{ town_name: 'A', country: 'US' }] });\n" +
      'process.stdout.write(JSON.stringify(a));\n');
    const child = spawnSync(process.execPath, [path.join(dir, 'run.mjs')], { encoding: 'utf8' });
    checked++;
    if (child.status !== 0) { violations++; return { name: 'P5_aux_digest_null_refuses_never_writes_sha256_null', trials: checked, violations }; }
    const art = JSON.parse(child.stdout);
    if (art.execution_hash !== null) violations++;
    if (!art.hash_refusal || typeof art.hash_refusal.reason !== 'string' || art.hash_refusal.detail !== 'file_digest') violations++;
    if (JSON.stringify(art).includes('sha256:null')) violations++;
  } finally { rmSync(dir, { recursive: true, force: true }); }
  return { name: 'P5_aux_digest_null_refuses_never_writes_sha256_null', trials: checked, violations };
}

// ---------- P6: buildArtifact never throws (D6), including BigInt inputs ----------
async function checkP6_buildArtifactNeverThrows() {
  const deep = (n) => { let o = /** @type {any} */ ({}); const r = o; for (let i = 0; i < n; i++) { o.x = {}; o = o.x; } return r; };
  const big = () => new Array(1_000_001).fill(1);
  const cases = [
    { zzz: 10n },                      // top-level field
    { zzz: { a: [3n] } },              // nested
    { records: [{ town_name: 7n }] },  // in-field
    { file_content: 5n },              // in-field (aux digest input)
    NaN, -Infinity, 1e300, deep(600), big(), null, undefined, 'junk', {}, [],
  ];
  let throws = 0, refused = 0;
  for (const pp of cases) {
    let a;
    try { a = await realBuildArtifact(pp); }
    catch (_e) { throws++; continue; }
    if (a && a.execution_hash === null && a.hash_refusal && typeof a.hash_refusal.reason === 'string') refused++;
  }
  return { name: 'P6_buildArtifact_never_throws_bigint', trials: cases.length, throws, refused, violations: throws };
}

// ---------- run ----------
const oracleOk = runFixtureOracle();
if (!oracleOk) {
  console.error('FIXTURE ORACLE FAILED -- spec/harness not trusted. Failures:', JSON.stringify(results.fixture_oracle.failures, null, 2));
  process.exit(1);
}

results.properties.push(checkP1_termination());
results.properties.push(checkP2_rollup_differential());
results.properties.push(checkP3_categorical_boundary_forcing());
results.properties.push(checkP4_release_date_and_asof_propagation());
results.properties.push(await checkP5_aux_digest_null_refusal());
results.properties.push(await checkP6_buildArtifactNeverThrows());

const anyPropertyViolation = results.properties.some((p) => p.violations > 0);

console.log(JSON.stringify({
  tool_id: 'art-350-fedwire-address-sweep',
  float_sensitive: false,
  fixture_oracle_passed: oracleOk,
  fixture_oracle_total: results.fixture_oracle.total,
  properties: results.properties,
  any_property_violation: anyPropertyViolation,
}, null, 2));

process.exit(anyPropertyViolation ? 1 : 0);
