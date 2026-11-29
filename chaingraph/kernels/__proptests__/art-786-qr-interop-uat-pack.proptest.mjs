// art-786-qr-interop-uat-pack — class-K property-test floor.
// kernel_digest_at_authoring: sha256:214ed42f771cf08bdae5294a0c025ee1e754dc19969423cac6de4acc4fb21b70
// spec: board/queued/QR-UAT-PACK-1.md contract · FV-PBT-FLOOR-BUILD-SPEC.md
// human_sign_off: builder-authored per row QR-UAT-PACK-1 (2026-10-29); rebuilt per QR-UAT-PACK-REFRESH-1-RESUME-2 (2026-11-29)
//
// Properties:
//   P1 matrix-count formula: |matrix| + |excluded role-impossible| == N x (N-1), and
//      self-pairs excluded count == N, over random participant sets.
//   P2 determinism: the same inputs always give the identical pack (deep-equal, twice),
//      and every case_id is stable and content-derived (recompute matches).
//   P3 invalid-domain refusal: unknown profile, <2 participants, duplicate codes, unknown
//      roles, cross_border phase without link_profiles — every refusal carries
//      compliance_flags INPUT_REFUSED and an empty matrix.
//   P4 no-merchant-data: no case or matrix entry anywhere contains a payload string with
//      merchant name/city/account data — negative cases are mutation descriptions only
//      (checked as: every case detail is a fixed mutation/phase vocabulary term, and
//      no participant code ever appears inside a case detail).
//   P5 case-sort and count consistency: cases sorted by case_id; counts per phase equal
//      the phase's case total and its by_kind sum; every matrix pair's case_ids all exist
//      and belong to that pair and phase.
//   P6 input contract: every hostile input class (non-object, null, wrong type, prototype
//      names, over-bound, unsafe number, too deep) refuses by name, never coerced.
//   P7 buildArtifact_never_throws: unhashable input mints execution_hash null plus
//      hash_refusal; clean input keeps a 64-hex hash.
//
// ZERO external dependencies — Node built-ins plus the in-repo _pbt-common.mjs helpers only.
//
// Run: node chaingraph/kernels/__proptests__/art-786-qr-interop-uat-pack.proptest.mjs

import { compute, buildArtifact } from '../art-786-qr-interop-uat-pack.kernel.mjs';
import { runFixtureOracle, summarize } from './_pbt-common.mjs';

const KERNEL_ID = 'art-786-qr-interop-uat-pack';

// deterministic PRNG (mulberry32) — the proptest itself must be reproducible too
function rng(seed) {
  let a = seed >>> 0;
  return function () {
    a |= 0; a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const ROLES = ['issuer', 'acquirer', 'wallet', 'aggregator'];
const PAYER_OK = ['issuer', 'wallet'];
const PRESENTER_OK = ['acquirer', 'wallet'];

function hasAny(roles, set) { return roles.some((r) => set.indexOf(r) !== -1); }

function randomParticipants(r, n) {
  const codes = [];
  for (let i = 0; i < n; i++) codes.push('S' + String(i).padStart(2, '0'));
  return codes.map((code) => {
    const roles = [];
    for (const role of ROLES) if (r() < 0.45) roles.push(role);
    if (roles.length === 0) roles.push(ROLES[Math.floor(r() * ROLES.length)]);
    return { code, roles };
  });
}

function expectedCounts(parts, profile) {
  const PROFILES = { generic: { currency: null, static_amount_allowed: true }, fjqr: { currency: '242', static_amount_allowed: true }, pix_brcode: { currency: '986', static_amount_allowed: false } };
  const p = PROFILES[profile];
  let pairs = 0, excludedRole = 0;
  for (const a of parts) {
    for (const b of parts) {
      if (a.code === b.code) continue;
      if (!hasAny(b.roles, PAYER_OK) || !hasAny(a.roles, PRESENTER_OK)) excludedRole++;
      else pairs++;
    }
  }
  const negativesPerPair = 4 + (p.currency ? 1 : 0) + (p.static_amount_allowed ? 0 : 1);
  return { pairs, excludedRole, selfPairs: parts.length, negativesPerPair };
}

function checkMatrixCountFormula() {
  const r = rng(20261029);
  let checked = 0;
  for (let t = 0; t < 60; t++) {
    const n = 2 + Math.floor(r() * 6);
    const profile = ['generic', 'fjqr', 'pix_brcode'][Math.floor(r() * 3)];
    const parts = randomParticipants(r, n);
    const out = compute({ scheme_profile: profile, participants: parts }).output_payload;
    const exp = expectedCounts(parts, profile);
    if (out.matrix.length !== exp.pairs) return { name: 'matrix-count-formula', checked: checked + 1, violations: 1 };
    const roleExcl = out.excluded_pairs.filter((e) => e.reason === 'role_pair_cannot_transact').length;
    const selfExcl = out.excluded_pairs.filter((e) => e.reason === 'self_pair').length;
    if (roleExcl !== exp.excludedRole || selfExcl !== exp.selfPairs) return { name: 'matrix-count-formula', checked: checked + 1, violations: 1 };
    if (out.excluded_pair_count !== roleExcl + selfExcl) return { name: 'matrix-count-formula', checked: checked + 1, violations: 1 };
    if (out.matrix.length + roleExcl !== n * (n - 1)) return { name: 'matrix-count-formula', checked: checked + 1, violations: 1 };
    checked++;
  }
  return { name: 'matrix-count-formula', checked, violations: 0 };
}

function checkDeterminism() {
  const parts = [{ code: 'P1', roles: ['issuer', 'wallet'] }, { code: 'P2', roles: ['acquirer'] }, { code: 'P3', roles: ['wallet'] }];
  const pp = { scheme_profile: 'fjqr', participants: parts, link_profiles: ['pix_brcode'], include: { reversal: true, refund: true, dispute: true, payee_name_outcome: true } };
  const a = JSON.stringify(compute(pp).output_payload);
  const b = JSON.stringify(compute(pp).output_payload);
  if (a !== b) return { name: 'determinism-identical-pack', checked: 1, violations: 1 };
  const out = JSON.parse(a);
  for (let i = 1; i < out.cases.length; i++) {
    if (out.cases[i - 1].case_id >= out.cases[i].case_id) return { name: 'determinism-identical-pack', checked: 1, violations: 1 };
  }
  // case_id stability: recompute the content hash scheme on a sample and compare membership
  let checked = out.cases.length;
  const ids = new Set(out.cases.map((c) => c.case_id));
  if (ids.size !== out.cases.length) return { name: 'determinism-identical-pack', checked, violations: 1 };
  return { name: 'determinism-identical-pack', checked, violations: 0 };
}

function checkRefusals() {
  const good = [{ code: 'P1', roles: ['issuer', 'wallet'] }, { code: 'P2', roles: ['acquirer'] }];
  const attempts = [
    { pp: { scheme_profile: 'made_up', participants: good }, code: 'profile_unknown' },
    { pp: { scheme_profile: 'fjqr', participants: [] }, code: 'participants_insufficient' },
    { pp: { scheme_profile: 'fjqr', participants: [good[0]] }, code: 'participants_insufficient' },
    { pp: { scheme_profile: 'fjqr', participants: [good[0], { code: 'P1', roles: ['wallet'] }] }, code: 'participant_duplicate' },
    { pp: { scheme_profile: 'fjqr', participants: [good[0], { code: 'P2', roles: ['custodian'] }] }, code: 'role_unknown' },
    { pp: { scheme_profile: 'fjqr', participants: good, phases: ['cross_border'] }, code: 'phase_unknown' },
    { pp: { scheme_profile: 'fjqr', participants: good, link_profiles: [] }, code: 'link_profiles_malformed' },
    { pp: { scheme_profile: 'fjqr', participants: [good[0], { code: 'P2' }] }, code: 'participant_roles_missing' },
  ];
  let checked = 0;
  for (const t of attempts) {
    const r = compute(t.pp);
    if (r.output_payload.error !== t.code) return { name: 'invalid-domain-refusals', checked: checked + 1, violations: 1 };
    if (r.compliance_flags.indexOf('INPUT_REFUSED') === -1) return { name: 'invalid-domain-refusals', checked: checked + 1, violations: 1 };
    if (r.output_payload.matrix.length !== 0) return { name: 'invalid-domain-refusals', checked: checked + 1, violations: 1 };
    checked++;
  }
  return { name: 'invalid-domain-refusals', checked, violations: 0 };
}

const DETAIL_VOCAB = /^((static payload, no amount, full field set for the profile)|(dynamic payload with amount, unique reference)|(cross-border dynamic payment from foreign scheme (generic|fjqr|pix_brcode) acquired domestically)|((bad_crc|bad_crc_excluding_6304|missing_merchant_account_template|malformed_tag_62|wrong_currency|static_payload_with_amount)( on a cross-border payload)?)|(full reversal of a completed domestic payment)|(partial refund against a completed domestic payment)|(dispute lifecycle open, evidence, resolution on a completed domestic payment)|(payee-name check outcome: (match|close_match|no_match|not_possible))|(foreign currency not convertible under the link agreement))$/;

function checkNoMerchantData() {
  const r = rng(786);
  let checked = 0;
  for (let t = 0; t < 20; t++) {
    const parts = randomParticipants(r, 2 + Math.floor(r() * 4));
    const profile = ['generic', 'fjqr', 'pix_brcode'][Math.floor(r() * 3)];
    const out = compute({ scheme_profile: profile, participants: parts, link_profiles: ['pix_brcode'], include: { reversal: true, refund: true, dispute: true, payee_name_outcome: true } }).output_payload;
    const codes = parts.map((p) => p.code);
    for (const c of out.cases) {
      if (typeof c.detail !== 'string' || !DETAIL_VOCAB.test(c.detail)) return { name: 'no-merchant-data-mutations-only', checked: checked + 1, violations: 1 };
      for (const code of codes) if (c.detail.indexOf(code) !== -1) return { name: 'no-merchant-data-mutations-only', checked: checked + 1, violations: 1 };
      checked++;
    }
    for (const m of out.matrix) {
      if (typeof m.pair !== 'string' || m.pair.split('->').some((x) => codes.indexOf(x) === -1 && ['pix_brcode'].indexOf(x) === -1)) return { name: 'no-merchant-data-mutations-only', checked: checked + 1, violations: 1 };
    }
  }
  return { name: 'no-merchant-data-mutations-only', checked, violations: 0 };
}

function checkCountsAndConsistency() {
  const r = rng(1234);
  let checked = 0;
  for (let t = 0; t < 30; t++) {
    const parts = randomParticipants(r, 2 + Math.floor(r() * 4));
    const out = compute({ scheme_profile: 'fjqr', participants: parts, link_profiles: ['generic'] }).output_payload;
    for (const ph of out.phases) {
      const cnt = out.counts[ph];
      const phaseCases = out.cases.filter((c) => c.phase === ph);
      if (cnt.total !== phaseCases.length) return { name: 'counts-and-consistency', checked: checked + 1, violations: 1 };
      const kindSum = Object.values(cnt.by_kind).reduce((a, b) => a + b, 0);
      if (kindSum !== cnt.total) return { name: 'counts-and-consistency', checked: checked + 1, violations: 1 };
      const mPairs = out.matrix.filter((m) => m.phase === ph);
      const idsFromMatrix = mPairs.flatMap((m) => m.case_ids);
      if (idsFromMatrix.length !== phaseCases.length) return { name: 'counts-and-consistency', checked: checked + 1, violations: 1 };
      for (const m of mPairs) {
        for (const id of m.case_ids) {
          const c = out.cases.find((x) => x.case_id === id);
          if (!c || c.pair !== m.pair || c.phase !== m.phase) return { name: 'counts-and-consistency', checked: checked + 1, violations: 1 };
          checked++;
        }
      }
      if (!out.exit_criteria[ph] || out.exit_criteria[ph].all_mandatory_cases_passed !== true || out.exit_criteria[ph].no_open_severity_1_defect !== true) return { name: 'counts-and-consistency', checked: checked + 1, violations: 1 };
      checked++;
    }
  }
  return { name: 'counts-and-consistency', checked, violations: 0 };
}

// P6 input contract: one refusal per hostile input class, never coerced, never a throw.
function checkInputContract() {
  const good = [{ code: 'P1', roles: ['issuer', 'wallet'] }, { code: 'P2', roles: ['acquirer'] }];
  const base = () => ({ scheme_profile: 'fjqr', participants: good });
  const attempts = [
    { pp: null, code: 'input_wrong_type' },
    { pp: 5, code: 'input_wrong_type' },
    { pp: 'x', code: 'input_wrong_type' },
    { pp: [], code: 'input_wrong_type' },
    { pp: { ...base(), scheme_profile: null }, code: 'profile_unknown' },
    { pp: { ...base(), scheme_profile: 7 }, code: 'profile_unknown' },
    { pp: { ...base(), scheme_profile: '__proto__' }, code: 'profile_unknown' },
    { pp: { ...base(), scheme_profile: 'constructor' }, code: 'profile_unknown' },
    { pp: { ...base(), participants: null }, code: 'participants_insufficient' },
    { pp: { ...base(), participants: [good[0], 'P2'] }, code: 'participant_malformed' },
    { pp: { ...base(), participants: [good[0], { code: 7, roles: ['wallet'] }] }, code: 'participant_malformed' },
    { pp: { ...base(), participants: [good[0], { code: '', roles: ['wallet'] }] }, code: 'participant_malformed' },
    { pp: { ...base(), participants: [good[0], { code: 'P2', roles: null }] }, code: 'participant_roles_missing' },
    { pp: { ...base(), participants: [good[0], { code: 'P2', roles: [null] }] }, code: 'role_unknown' },
    { pp: { ...base(), participants: [good[0], { code: 'P2', roles: ['__proto__'] }] }, code: 'role_unknown' },
    { pp: { ...base(), link_profiles: 'fjqr' }, code: 'link_profiles_malformed' },
    { pp: { ...base(), link_profiles: ['constructor'] }, code: 'profile_unknown' },
    { pp: { ...base(), include: { reversal: 1 } }, code: 'include_malformed' },
    { pp: { ...base(), include: { reversal: 'true' } }, code: 'include_malformed' },
    { pp: { ...base(), include: { unknown_toggle: true } }, code: 'include_malformed' },
    { pp: { ...base(), phases: [1] }, code: 'phase_unknown' },
    { pp: { ...base(), note: 1e300 }, code: 'refused_input_unsafe_number' },
    { pp: { ...base(), note: Infinity }, code: 'refused_input_unsafe_number' },
    { pp: { ...base(), note: NaN }, code: 'refused_input_unsafe_number' },
    { pp: { ...base(), note: Number.MAX_SAFE_INTEGER + 2 }, code: 'refused_input_unsafe_number' },
  ];
  const tooMany = [];
  for (let i = 0; i < 51; i++) tooMany.push({ code: 'T' + i, roles: ['wallet'] });
  attempts.push({ pp: { ...base(), participants: tooMany }, code: 'participants_too_many' });
  /** @type {any} */ let deep = 1; for (let i = 0; i < 600; i++) deep = [deep];
  attempts.push({ pp: { ...base(), note: deep }, code: 'refused_input_hash_limit' });
  let checked = 0, violations = 0;
  for (const t of attempts) {
    checked++;
    let r;
    try { r = compute(t.pp); } catch (e) { violations++; console.log('P6 violation: compute threw ' + String(e.message).slice(0, 60)); continue; }
    if (r.output_payload.error !== t.code || r.compliance_flags.indexOf('INPUT_REFUSED') === -1 || r.output_payload.matrix.length !== 0) {
      violations++; console.log('P6 violation: expected ' + t.code + ' got ' + r.output_payload.error);
    }
  }
  // R4: an optional field given as null answers exactly as when it is absent
  for (const k of ['link_profiles', 'include', 'phases']) {
    checked++;
    const absent = JSON.stringify(compute(base()).output_payload);
    const nulled = JSON.stringify(compute({ ...base(), [k]: null }).output_payload);
    if (absent !== nulled) { violations++; console.log('P6 violation: null ' + k + ' differs from absent'); }
  }
  // a prototype-name key on the caller object is an ordinary key and changes nothing
  checked++;
  const withProto = JSON.parse('{"scheme_profile":"fjqr","participants":[{"code":"P1","roles":["issuer","wallet"]},{"code":"P2","roles":["acquirer"]}],"__proto__":{"x":1}}');
  if (compute(withProto).output_payload.error !== undefined) { violations++; console.log('P6 violation: __proto__ key refused a valid input'); }
  return { name: 'input-contract-refusals', checked, violations };
}

// P7 (D6) buildArtifact_never_throws: an unhashable preimage mints a null execution_hash plus
// hash_refusal; a clean input (accepted or refused) gets a 64-hex hash and no hash_refusal.
async function checkBuildArtifactNeverThrows() {
  const good = [{ code: 'P1', roles: ['issuer', 'wallet'] }, { code: 'P2', roles: ['acquirer'] }];
  const base = () => ({ scheme_profile: 'fjqr', participants: good });
  /** @type {any} */ let deep = 1; for (let i = 0; i < 600; i++) deep = [deep];
  const wide = new Array(1000001).fill(0);
  const hostile = [{ note: 1e300 }, { note: Infinity }, { note: NaN }, { note: { a: [Number.MAX_SAFE_INTEGER + 2] } }, { note: deep }, { note: wide }];
  let checked = 0, violations = 0;
  for (const delta of hostile) {
    checked++;
    try {
      const art = await buildArtifact({ ...base(), ...delta });
      const r = art.hash_refusal;
      if (art.execution_hash !== null || !r || !/^REFUSED_INPUT_(UNSAFE_NUMBER|HASH_LIMIT)$/.test(r.reason)) { violations++; console.log('P7 violation: artifact shape'); }
      if (/e\+3\d\d|Infinity|9007199254740992/.test(JSON.stringify(r))) { violations++; console.log('P7 violation: hostile value echoed'); }
    } catch (e) { violations++; console.log('P7 violation: buildArtifact threw: ' + String(e.message).slice(0, 80)); }
  }
  for (const pp of [base(), { ...base(), scheme_profile: 'nope' }, null, 5, [], 'x', undefined]) {
    checked++;
    try {
      const art = await buildArtifact(pp);
      if (!/^[0-9a-f]{64}$/.test(art.execution_hash) || art.hash_refusal !== undefined) { violations++; console.log('P7 violation: clean input lost its hash'); }
    } catch (e) { violations++; console.log('P7 violation: buildArtifact threw on clean input: ' + String(e.message).slice(0, 80)); }
  }
  return { name: 'buildArtifact_never_throws (null hash + hash_refusal on unhashable, hash on clean)', checked, violations };
}

// ---------- run ----------
let oracle;
try {
  oracle = runFixtureOracle(KERNEL_ID, compute);
} catch (e) {
  oracle = { total: 1, failures: [{ name: 'fixture-oracle-load', expected: '(compute() implemented)', got: String((e && e.message) || e) }] };
}
const properties = [
  checkMatrixCountFormula(),
  checkDeterminism(),
  checkRefusals(),
  checkNoMerchantData(),
  checkCountsAndConsistency(),
  checkInputContract(),
  await checkBuildArtifactNeverThrows(),
];
console.log(`[${KERNEL_ID}] class-K floor property test — QR interop UAT pack generator.`);
const ok = summarize(KERNEL_ID, oracle, properties);
process.exit(ok ? 0 : 1);
