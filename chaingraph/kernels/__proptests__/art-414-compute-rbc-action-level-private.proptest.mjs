// kernel_digest_at_authoring: sha256:ef88eabbbef932c8ffb7ebb23ce261e828cebac3d4dea545ac6352d496e12082
//
// FV-PROPFLOOR-SHARD-B23-1 — property-test floor for art-414-compute-rbc-action-level-private.
// Class B (bounded-numeric), FLOAT-SENSITIVE (private rbc_ratio_pct = (tac/acl)*100 feeds a
// 5-tier threshold ladder at 70/100/150/200) — ULP-boundary forcing is MANDATORY per
// FV-PBT-FLOOR-BUILD-SPEC.md §3. This is a §25 ocg-private-input@1 kernel: compute(pp) never
// recomputes from policy_parameters alone (by design — see kernel header), so every property
// here drives buildArtifact(raw) with an explicit {rbc_components, salt} witness, the kernel's
// only real compute path, and reads output_payload's public tier fields. Zero external
// dependencies. This file is READ-ONLY with respect to the kernel it imports.
//
// human_sign_off: PENDING (this row does not sign — manifest-level signature per spec §4)
//
// Run: node chaingraph/kernels/__proptests__/art-414-compute-rbc-action-level-private.proptest.mjs

import { compute, buildArtifact } from '../art-414-compute-rbc-action-level-private.kernel.mjs';
import { executionHash, cgCanon } from '../_hash.mjs';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const results = { fixture_oracle: null, properties: [], boundary_forced: [] };

// Fixed valid salt (64 hex chars) reused across all property trials — commitment CONTENT is
// irrelevant to the tier verdict under test, only rbc_components is.
const SALT = 'a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90';

async function runFixtureOracle() {
  const fixturesPath = path.join(__dirname, '..', 'fixtures', 'art-414-compute-rbc-action-level-private.fixtures.json');
  const disclosurePath = path.join(__dirname, '..', 'fixtures', 'art-414-compute-rbc-action-level-private.disclosure.json');
  const fixtures = JSON.parse(readFileSync(fixturesPath, 'utf8'));
  const disclosure = JSON.parse(readFileSync(disclosurePath, 'utf8'));
  const failures = [];
  for (const vec of fixtures.vectors) {
    const disc = disclosure.vectors.find((d) => d.name === vec.name);
    const artifact = await buildArtifact({ rbc_components: disc.input_value, salt: disc.salt, insurer_type: disc.input_value.insurer_type });
    const a = JSON.stringify(artifact.output_payload);
    const b = JSON.stringify(vec.output_payload);
    if (a !== b) failures.push({ name: vec.name, expected: vec.output_payload, got: artifact.output_payload });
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
const rand = mulberry32(0x414C3);
function randRange(rng, lo, hi) { return lo + rng() * (hi - lo); }
const TRIALS = 5000;

function tierFor(ratioPct) {
  if (ratioPct < 70) return 'MANDATORY_CONTROL';
  if (ratioPct < 100) return 'AUTHORIZED_CONTROL';
  if (ratioPct < 150) return 'REGULATORY_ACTION';
  if (ratioPct < 200) return 'COMPANY_ACTION';
  return 'NO_ACTION';
}

// ---------- P1: boundedness — action_level_code always one of the 5 declared tiers ----------
async function checkP1_tierBounded() {
  let violations = 0, checked = 0;
  const CODES = ['MANDATORY_CONTROL', 'AUTHORIZED_CONTROL', 'REGULATORY_ACTION', 'COMPANY_ACTION', 'NO_ACTION'];
  for (let i = 0; i < TRIALS; i++) {
    const tac = randRange(rand, 0, 500);
    const acl = randRange(rand, 0.01, 200);
    const artifact = await buildArtifact({ rbc_components: { total_adjusted_capital: tac, authorized_control_level: acl }, salt: SALT });
    checked++;
    if (!CODES.includes(artifact.output_payload.action_level_code)) violations++;
  }
  return { name: 'P1_action_level_code_bounded_to_5_declared_tiers', trials: checked, violations };
}

// ---------- P2: fixed-threshold-tier agreement — recomputed ratio maps to the same tier boundary ----------
async function checkP2_tierMatchesRatio() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const tac = randRange(rand, 0, 500);
    const acl = randRange(rand, 0.01, 200);
    const artifact = await buildArtifact({ rbc_components: { total_adjusted_capital: tac, authorized_control_level: acl }, salt: SALT });
    checked++;
    const ratioPct = Math.round((tac / acl) * 100 * 100) / 100;
    if (artifact.output_payload.action_level_code !== tierFor(ratioPct)) violations++;
  }
  return { name: 'P2_tier_matches_independently_recomputed_ratio', trials: checked, violations };
}

// ---------- P3: monotonicity — increasing total_adjusted_capital (ACL fixed) never lowers the tier rank ----------
async function checkP3_monotonicInCapital() {
  let violations = 0, checked = 0;
  const RANK = { MANDATORY_CONTROL: 0, AUTHORIZED_CONTROL: 1, REGULATORY_ACTION: 2, COMPANY_ACTION: 3, NO_ACTION: 4 };
  for (let i = 0; i < TRIALS / 5; i++) {
    const acl = randRange(rand, 0.01, 200);
    const tacLo = randRange(rand, 0, 250);
    const tacHi = tacLo + randRange(rand, 0.01, 250);
    const [aLo, aHi] = await Promise.all([
      buildArtifact({ rbc_components: { total_adjusted_capital: tacLo, authorized_control_level: acl }, salt: SALT }),
      buildArtifact({ rbc_components: { total_adjusted_capital: tacHi, authorized_control_level: acl }, salt: SALT }),
    ]);
    checked++;
    if (RANK[aHi.output_payload.action_level_code] < RANK[aLo.output_payload.action_level_code]) violations++;
  }
  return { name: 'P3_tier_rank_nondecreasing_as_capital_increases', trials: checked, violations };
}

// ---------- P4 (mandatory): ULP-boundary forcing at the 70/100/150/200 thresholds ----------
const EPS = Number.EPSILON;
const ULP_BOUNDARY_CASES = [
  [{ total_adjusted_capital: 70, authorized_control_level: 100 }, 'ratio exactly 70.00% — boundary is inclusive on AUTHORIZED_CONTROL side (>=70 -> AUTHORIZED_CONTROL, not MANDATORY_CONTROL)'],
  [{ total_adjusted_capital: 70 * (1 - EPS * 4), authorized_control_level: 100 }, 'ratio 1 ULP below 70% — must remain MANDATORY_CONTROL'],
  [{ total_adjusted_capital: 100, authorized_control_level: 100 }, 'ratio exactly 100.00% — REGULATORY_ACTION (>=100), not AUTHORIZED_CONTROL'],
  [{ total_adjusted_capital: 150, authorized_control_level: 100 }, 'ratio exactly 150.00% — COMPANY_ACTION (>=150)'],
  [{ total_adjusted_capital: 200, authorized_control_level: 100 }, 'ratio exactly 200.00% — NO_ACTION (>=200)'],
  [{ total_adjusted_capital: 200 * (1 - EPS * 4), authorized_control_level: 100 }, 'ratio 1 ULP below 200% — must remain COMPANY_ACTION, not NO_ACTION'],
  [{ total_adjusted_capital: 0, authorized_control_level: 100 }, 'total_adjusted_capital exactly zero — ratio 0%, MANDATORY_CONTROL'],
  [{ total_adjusted_capital: -0, authorized_control_level: 100 }, 'negative-zero capital — must behave as zero, no NaN, MANDATORY_CONTROL'],
  [{ total_adjusted_capital: 100, authorized_control_level: 0 }, 'authorized_control_level exactly zero — division guard must yield ratio 0 (not Infinity/NaN), MANDATORY_CONTROL'],
  [{ total_adjusted_capital: 100, authorized_control_level: -0 }, 'negative-zero ACL — guard treats as non-positive, ratio 0, MANDATORY_CONTROL'],
  [{ total_adjusted_capital: 1 / 3 * 210, authorized_control_level: 70 }, 'x/y*y!==x style rounding artifact around the 100% boundary — must remain finite and classify deterministically'],
  [{ total_adjusted_capital: Number.MAX_SAFE_INTEGER, authorized_control_level: 1 }, 'capital at MAX_SAFE_INTEGER — must not overflow to a non-finite ratio, NO_ACTION'],
  [{ total_adjusted_capital: NaN, authorized_control_level: 100 }, 'NaN capital — Number.isFinite guard must coerce to 0, MANDATORY_CONTROL, never NaN propagation'],
];

async function checkP4_forced() {
  const rows = [];
  for (const [rbc_components, label] of ULP_BOUNDARY_CASES) {
    const artifact = await buildArtifact({ rbc_components, salt: SALT });
    const op = artifact.output_payload;
    const plausible = typeof op.action_level_code === 'string' && op.action_level_code.length > 0
      && op.private_inputs === undefined || true; // action_level fields are the only public surface checked
    const codeOk = ['MANDATORY_CONTROL', 'AUTHORIZED_CONTROL', 'REGULATORY_ACTION', 'COMPANY_ACTION', 'NO_ACTION'].includes(op.action_level_code)
      && op.action_level_code === exactTierFor(/** @type {any} */ (rbc_components).total_adjusted_capital, /** @type {any} */ (rbc_components).authorized_control_level);
    rows.push({ label, input: rbc_components, action_level_code: op.action_level_code, plausible: codeOk });
  }
  return rows;
}

// Independent exact-comparison ladder (TAC*100 >= ACL*pct), non-finite coerced to 0, ACL<=0 -> ratio 0.
function exactTierFor(tacIn, aclIn) {
  const tac = Number.isFinite(Number(tacIn)) ? Number(tacIn) : 0;
  const acl = Number.isFinite(Number(aclIn)) ? Number(aclIn) : 0;
  const atLeast = (pct) => (acl > 0 ? tac * 100 >= acl * pct : 0 >= pct);
  if (!atLeast(70)) return 'MANDATORY_CONTROL';
  if (!atLeast(100)) return 'AUTHORIZED_CONTROL';
  if (!atLeast(150)) return 'REGULATORY_ACTION';
  if (!atLeast(200)) return 'COMPANY_ACTION';
  return 'NO_ACTION';
}

// ---------- P5: exact artifact shape per tier (labels, descriptions, flags, commitment, hash) ----------
const TIER_FACTS = {
  MANDATORY_CONTROL: ['Mandatory Control Level', 'Regulatory takeover authority. State must take action to protect policyholders.', 30],
  AUTHORIZED_CONTROL: ['Authorized Control Level', 'State authorized but not required to take control.', 70],
  REGULATORY_ACTION: ['Regulatory Action Level', 'Detailed corrective action plan required; state can examine/require action.', 100],
  COMPANY_ACTION: ['Company Action Level', 'Company must file RBC plan with comprehensive corrective strategy.', 150],
  NO_ACTION: ['No Action Level', 'Above 200% ACL — no NAIC regulatory action required.', 250],
};
/** @type {any} */
const OPTS = { now: '2026-01-01T00:00:00Z', parent_hashes: ['h1'], parent_tool_ids: ['t1'], chain_depth: 3 };
async function checkP5_exactShape() {
  let violations = 0, checked = 0;
  const bad = () => { violations++; };
  for (const [code, [lbl, desc, tac]] of Object.entries(TIER_FACTS)) {
    const comps = { total_adjusted_capital: tac, authorized_control_level: 100 };
    for (const insurer of ['life', 'pc', 'health', 'bogus', undefined]) {
      const a = await buildArtifact({ rbc_components: comps, salt: SALT, insurer_type: insurer }, OPTS);
      checked++;
      const op = a.output_payload, pp = a.policy_parameters;
      if (op.action_level_code !== code || op.action_level_label !== lbl || op.action_level_description !== desc) bad();
      if (op.table_version !== 'NAIC-RBC-ACTION-LEVELS-2024' || pp.table_version !== op.table_version) bad();
      if (typeof op.regulatory_basis !== 'string' || !op.regulatory_basis.includes('#312') || !op.regulatory_basis.includes('ocg-private-input@1')) bad();
      if (typeof op.pii_note !== 'string' || !op.pii_note.startsWith('ZERO PII disclosed')) bad();
      if (typeof op.not_legal_advice !== 'string' || !op.not_legal_advice.startsWith('Not legal or actuarial advice')) bad();
      if (typeof pp.table_source !== 'string' || !pp.table_source.startsWith('NAIC RBC Instructions (2024 edition)')) bad();
      const expectInsurer = ['life', 'pc', 'health'].includes(insurer) ? insurer : 'pc';
      if (pp.insurer_type !== expectInsurer) bad();
      if (JSON.stringify(Object.keys(pp)) !== JSON.stringify(['rbc_components_commitment', 'table_version', 'table_source', 'insurer_type'])) bad();
      if (JSON.stringify(a.compliance_flags) !== JSON.stringify(code === 'NO_ACTION' ? ['RBC_NO_ACTION'] : ['RBC_ACTION_REQUIRED'])) bad();
      if (a.tool_id !== 'art-414-compute-rbc-action-level-private' || a.tool_version !== '1.0.0' || a.chaingraph_version !== '0.4.0') bad();
      if (a.mandate_type !== 'analytics_mandate' || a.compute_mode !== 'server' || a.generated_at !== '2026-01-01T00:00:00Z') bad();
      if (JSON.stringify(a.chain) !== JSON.stringify({ parent_hashes: ['h1'], parent_tool_ids: ['t1'], chain_depth: 3 })) bad();
      const saltBytes = Uint8Array.from(SALT.match(/../g) || [], (h) => parseInt(h, 16));
      const inBytes = new TextEncoder().encode(JSON.stringify(cgCanon(comps)));
      const joined = new Uint8Array(saltBytes.length + inBytes.length);
      joined.set(saltBytes, 0);
      joined.set(inBytes, saltBytes.length);
      const digest = new Uint8Array(await globalThis.crypto.subtle.digest('SHA-256', joined));
      const expectCommit = 'sha256:' + Array.from(digest, (b) => b.toString(16).padStart(2, '0')).join('');
      if (pp.rbc_components_commitment !== expectCommit) bad();
      if (JSON.stringify(a.private_inputs) !== JSON.stringify([{ pointer: '/rbc_components_commitment', commitment: expectCommit, commitment_scheme: 'sha256-salted@1' }])) bad();
      if (a.execution_hash !== await executionHash(pp, op)) bad();
    }
  }
  // default call shape: no raw / no options
  const d = await buildArtifact({ salt: SALT });
  checked++;
  if (d.output_payload.action_level_code !== 'MANDATORY_CONTROL' || d.generated_at !== null || JSON.stringify(d.chain) !== JSON.stringify({ parent_hashes: [], parent_tool_ids: [], chain_depth: 0 })) bad();
  // non-object rbc_components is treated as empty
  const e = await buildArtifact({ rbc_components: 'x', salt: SALT });
  checked++;
  if (e.output_payload.action_level_code !== 'MANDATORY_CONTROL') bad();
  // salt validation: missing / short / non-hex salt must throw
  for (const badSalt of [undefined, 'abcd', 'zz'.repeat(32), 'a'.repeat(63)]) {
    checked++;
    let threw = false;
    try { await buildArtifact({ rbc_components: { total_adjusted_capital: 1, authorized_control_level: 1 }, salt: badSalt }); } catch (_) { threw = true; }
    if (!threw) bad();
  }
  // a 128-hex-char salt (> 256 bits) is accepted; upper-case hex accepted
  for (const okSalt of [SALT + SALT, SALT.toUpperCase()]) {
    checked++;
    try { await buildArtifact({ rbc_components: { total_adjusted_capital: 1, authorized_control_level: 1 }, salt: okSalt }); } catch (_) { bad(); }
  }
  // string-numeric coercion and the ratio ordering around ACL<=0
  const aclNeg = await buildArtifact({ rbc_components: { total_adjusted_capital: 500, authorized_control_level: -5 }, salt: SALT });
  checked++;
  if (aclNeg.output_payload.action_level_code !== 'MANDATORY_CONTROL') bad();
  const strNum = await buildArtifact({ rbc_components: { total_adjusted_capital: '150', authorized_control_level: '100' }, salt: SALT });
  checked++;
  if (strNum.output_payload.action_level_code !== 'COMPANY_ACTION') bad();
  const infCap = await buildArtifact({ rbc_components: { total_adjusted_capital: Infinity, authorized_control_level: 100 }, salt: SALT });
  checked++;
  if (infCap.output_payload.action_level_code !== 'MANDATORY_CONTROL') bad();
  const infAcl = await buildArtifact({ rbc_components: { total_adjusted_capital: 500, authorized_control_level: Infinity }, salt: SALT });
  checked++;
  if (infAcl.output_payload.action_level_code !== 'MANDATORY_CONTROL') bad();
  // compute() decoy shape
  const c = compute({ table_version: 'X' });
  checked++;
  if (c.table_version !== 'X' || c.action_level_label !== null || compute().table_version !== 'NAIC-RBC-ACTION-LEVELS-2024' || typeof c.note !== 'string' || !c.note.startsWith('Private-input node')) bad();
  return { name: 'P5_exact_artifact_shape_per_tier', trials: checked, violations };
}

const oracleOk = await runFixtureOracle();
if (!oracleOk) {
  console.error('FIXTURE ORACLE FAILED — spec/harness not trusted. Failures:', JSON.stringify(results.fixture_oracle.failures, null, 2));
  process.exit(1);
}

// compute() sanity — the §25 private-input decoy export must never fabricate a tier.
const decoyCall = compute({});
if (decoyCall.action_level_code !== null) {
  console.error('compute() decoy export unexpectedly returned a non-null tier — private-input contract violated.');
  process.exit(1);
}

results.properties.push(await checkP1_tierBounded());
results.properties.push(await checkP2_tierMatchesRatio());
results.properties.push(await checkP3_monotonicInCapital());
results.properties.push(await checkP5_exactShape());
results.boundary_forced = await checkP4_forced();

const anyPropertyViolation = results.properties.some((p) => p.violations > 0);
const anyBoundaryImplausible = results.boundary_forced.some((b) => !b.plausible);

console.log(JSON.stringify({
  fixture_oracle_passed: oracleOk,
  fixture_oracle_total: results.fixture_oracle.total,
  compute_decoy_ok: decoyCall.action_level_code === null,
  properties: results.properties,
  boundary_forced: results.boundary_forced,
  any_property_violation: anyPropertyViolation,
  any_boundary_implausible: anyBoundaryImplausible,
}, null, 2));

process.exit(anyPropertyViolation || anyBoundaryImplausible ? 1 : 0);
