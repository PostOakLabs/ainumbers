// art-807-erc3643-transfer-decision — class-K property-test FLOOR (KERNEL-SCAFFOLD-1 scaffold, authored).
// kernel_digest_at_authoring: sha256:e9129dad58541f1aa86887c5e2f34a4a6fe5bf02c03af8797fb28a4cc5d802c0
// spec: permissioned-token transfer decision recomputed from declared registry, claim, module and token state
// human_sign_off: PENDING
//
// SCOPE: floor tier only (FV-PBT-FLOOR-BUILD-SPEC.md). NOT a proof.
// float_sensitive: NO (BigInt over decimal strings throughout).
// Checks: fixture-oracle gate; decision equals the ordered conjunction of the reported gates
// and denied_by names exactly the first failing gate; a mint is never denied by the pause,
// freeze or balance gates; adding a failing module never turns DENIED into ALLOWED and turns
// ALLOWED into DENIED; max_balance differential against the plain integer rule; zero amount
// and zero receiver always refuse; deleting a required input (required_claim_topics,
// trusted_issuers, compliance_modules) always refuses, never a positive verdict;
// a mint without a supply-limit module refuses with TOKEN_STATE_MISSING when token_state
// is deleted, null or an empty object, while a declared state still decides;
// errors mirrors compliance_flags; no NaN/Infinity anywhere; determinism.
// Zero external dependencies — Node built-ins plus the in-repo _pbt-common.mjs helpers only.
//
// Run: node chaingraph/kernels/__proptests__/art-807-erc3643-transfer-decision.proptest.mjs

import { compute, buildArtifact } from '../art-807-erc3643-transfer-decision.kernel.mjs';
import { runFixtureOracle, summarize, mulberry32, findShapeViolations } from './_pbt-common.mjs';

const KERNEL_ID = 'art-807-erc3643-transfer-decision';
// PR-3239-SEAL-AND-TIERBUDGET-CURE-1: opt-in trial budget for the mutation tier. MUTATION_TIER_NUM_RUNS
// is exported to this test child by scripts/run-mutation-tier.mjs from the sibling
// <id>.mutation.json "mutationTrials" key (read once here: a positive safe integer, else unset).
// When set, each trial loop runs Math.min(<its count>, budget); when unset (standalone runs,
// preflight) every count is exactly what it is today. The 600-deep nesting builder in the
// depth case is a fixture shape, not a trial count; it is never capped.
const TRIAL_RUNS = Number(process.env.MUTATION_TIER_NUM_RUNS);
const TRIAL_BUDGET = Number.isSafeInteger(TRIAL_RUNS) && TRIAL_RUNS > 0 ? TRIAL_RUNS : undefined;
const trials = (n) => Math.min(n, TRIAL_BUDGET ?? n);
const rand = mulberry32(0x807E3);

const A = '0x1111111111111111111111111111111111111111';
const B = '0x2222222222222222222222222222222222222222';
const I1 = '0xaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const Z = '0x0000000000000000000000000000000000000000';
const int = (n) => Math.floor(rand() * n);
const pick = (xs) => xs[int(xs.length)];

function randomPP() {
  const mint = rand() < 0.2;
  const topics = rand() < 0.3 ? [] : [1];
  const recvPresent = rand() < 0.85;
  const claimValid = rand() < 0.8;
  const balA = int(1000), balB = int(1000);
  const modules = [];
  if (rand() < 0.6) modules.push({ id: 'mb', type: 'max_balance', params: { max_balance: String(int(2000)) } });
  if (rand() < 0.3) modules.push({ id: 'cr', type: 'country_restriction', params: { blocked_countries: [pick([840, 826, 250])] } });
  if (rand() < 0.3) modules.push({ id: 'pt', type: 'pass_through', params: { passes: rand() < 0.7 } });
  if (rand() < 0.3) modules.push({ id: 'sl', type: 'supply_limit', params: { supply_limit: String(int(5000)) } });
  return {
    transfer: { from: mint ? Z : A, to: B, amount: String(1 + int(800)) },
    identity_registry: [
      { address: A, identity_present: true, country: 840, claims: [{ topic: 1, issuer: I1, claim_valid: true }] },
      { address: B, identity_present: recvPresent, country: pick([840, 826, 250]), claims: [{ topic: 1, issuer: I1, claim_valid: claimValid }] },
    ],
    required_claim_topics: topics,
    trusted_issuers: rand() < 0.9 ? { '1': [I1] } : {},
    compliance_modules: modules,
    token_state: {
      paused: rand() < 0.15,
      frozen: rand() < 0.15 ? { [pick([A, B])]: true } : {},
      frozen_tokens: rand() < 0.2 ? { [A]: String(int(600)) } : {},
      balances: { [A]: String(balA), [B]: String(balB) },
      total_supply: String(balA + balB),
    },
    fund_covenant: rand() < 0.4 ? { jurisdiction_allowlist: [pick([840, 826])] } : undefined,
  };
}

// The decision is the ordered conjunction of the reported gates; denied_by is the first
// failing gate (with the module id for a module failure) and null exactly when ALLOWED.
function checkDecisionIsOrderedConjunction() {
  let checked = 0, violations = 0;
  for (let i = 0; i < trials(600); i++) {
    const p = compute(randomPP()).output_payload;
    const first = p.gates.find((g) => !g.passes);
    const want = first ? 'DENIED' : 'ALLOWED';
    if (p.decision !== want) violations++;
    if (!first && p.denied_by !== null) violations++;
    if (first) {
      const wantBy = first.gate === 'COMPLIANCE_MODULE' ? 'COMPLIANCE_MODULE:' + p.failing_module : first.gate;
      if (p.denied_by !== wantBy) violations++;
      if (first.gate === 'COMPLIANCE_MODULE') {
        const firstMod = p.compliance_report.find((r) => r.passes !== true);
        if (!firstMod || firstMod.id !== p.failing_module) violations++;
      }
    }
    checked++;
  }
  return { name: 'decision_is_ordered_conjunction_and_denied_by_is_first', checked, violations };
}

// A mint never reports or fails the pause, freeze or balance gates.
function checkMintSkipsSenderGates() {
  let checked = 0, violations = 0;
  for (let i = 0; i < trials(300); i++) {
    const pp = randomPP();
    pp.transfer.from = Z;
    pp.token_state.paused = true;
    const p = compute(pp).output_payload;
    if (p.operation !== 'mint') violations++;
    if (p.gates.some((g) => ['TOKEN_PAUSED', 'FROZEN', 'INSUFFICIENT_UNFROZEN_BALANCE'].includes(g.gate))) violations++;
    checked++;
  }
  return { name: 'mint_skips_pause_freeze_balance_gates', checked, violations };
}

// Adding a failing caller-declared module: ALLOWED becomes DENIED, DENIED stays DENIED.
function checkFailingModuleIsMonotone() {
  let checked = 0, violations = 0;
  for (let i = 0; i < trials(400); i++) {
    const pp = randomPP();
    const before = compute(pp).output_payload.decision;
    pp.compliance_modules = [...pp.compliance_modules, { id: 'added_fail', type: 'pass_through', params: { passes: false } }];
    const after = compute(pp).output_payload.decision;
    if (after !== 'DENIED') violations++;
    if (before === 'DENIED' && after !== 'DENIED') violations++;
    checked++;
  }
  return { name: 'adding_failing_module_never_allows', checked, violations };
}

// max_balance against the plain integer rule: passes iff amount <= max and held + amount <= max.
function checkMaxBalanceDifferential() {
  let checked = 0, violations = 0;
  for (let i = 0; i < trials(500); i++) {
    const held = int(5000), amount = 1 + int(5000), max = int(8000);
    const pp = {
      transfer: { from: A, to: B, amount: String(amount) },
      identity_registry: [{ address: B, identity_present: true }],
      required_claim_topics: [],
      trusted_issuers: {},
      compliance_modules: [{ id: 'mb', type: 'max_balance', params: { max_balance: String(max), identity_balance: String(held) } }],
      token_state: { balances: { [A]: String(amount) } },
    };
    const r = compute(pp).output_payload.compliance_report[0];
    const want = amount <= max && held + amount <= max;
    if (r.passes !== want) violations++;
    checked++;
  }
  return { name: 'max_balance_matches_integer_rule', checked, violations };
}

// Zero amount and zero receiver always refuse, with no decision.
function checkRefusals() {
  let checked = 0, violations = 0;
  for (let i = 0; i < trials(200); i++) {
    const pp = randomPP();
    if (i % 2 === 0) pp.transfer.amount = '0'; else pp.transfer.to = Z;
    const { output_payload, compliance_flags } = compute(pp);
    if (output_payload.decision !== null) violations++;
    if (compliance_flags.length !== 1 || compliance_flags[0] !== 'INPUT_REFUSED') violations++;
    checked++;
  }
  return { name: 'zero_amount_or_zero_receiver_refuses', checked, violations };
}

// errors mirrors compliance_flags, and hostile inputs never emit NaN or Infinity.
function checkFlagMirrorAndShape() {
  let checked = 0, violations = 0;
  /** @type {any[]} */
  const nasties = [undefined, null, NaN, Infinity, -1, 1.5, '', 'abc', [], {}, '1e3'];
  for (let i = 0; i < trials(400); i++) {
    const pp = randomPP();
    if (i % 3 === 0) pp.transfer.amount = nasties[i % nasties.length];
    if (i % 5 === 0) pp.required_claim_topics = nasties[i % nasties.length];
    const { output_payload, compliance_flags } = compute(pp);
    if (JSON.stringify(output_payload.errors) !== JSON.stringify(compliance_flags)) violations++;
    if (findShapeViolations(output_payload).length) violations++;
    checked++;
  }
  for (const junk of [undefined, null, 7, 'x', [], {}]) {
    const { output_payload, compliance_flags } = compute(junk);
    if (!compliance_flags.includes('INPUT_REFUSED')) violations++;
    if (findShapeViolations(output_payload).length) violations++;
    checked++;
  }
  return { name: 'flag_mirror_and_no_nan_or_infinity', checked, violations };
}

// Deleting (or nulling) a required input list refuses with INPUT_REFUSED and no
// decision; an explicit empty list stays the caller's statement and evaluates.
function checkRequiredInputsFailClosed() {
  let checked = 0, violations = 0;
  const required = { required_claim_topics: 'REQUIRED_CLAIM_TOPICS_MISSING', trusted_issuers: 'TRUSTED_ISSUERS_MISSING', compliance_modules: 'COMPLIANCE_MODULES_MISSING' };
  for (let i = 0; i < trials(300); i++) {
    for (const [field, reason] of Object.entries(required)) {
      for (const mode of ['delete', 'null']) {
        const pp = randomPP();
        if (mode === 'delete') delete pp[field]; else pp[field] = null;
        const { output_payload, compliance_flags } = compute(pp);
        if (output_payload.decision !== null) violations++;
        if (!output_payload.refusal_reasons.includes(reason)) violations++;
        if (compliance_flags.length !== 1 || compliance_flags[0] !== 'INPUT_REFUSED') violations++;
        checked++;
      }
    }
  }
  for (const [field, empty] of [['required_claim_topics', []], ['compliance_modules', []], ['trusted_issuers', {}]]) {
    const pp = randomPP();
    pp[field] = empty;
    const { output_payload } = compute(pp);
    if (output_payload.refusal_reasons.length !== 0) violations++;
    checked++;
  }
  return { name: 'required_inputs_fail_closed', checked, violations };
}

// A mint without a supply-limit module has no other gate that forces token_state
// to be declared: a deleted, null or empty object must refuse with the named reason
// and no decision, while a declared non-empty state still evaluates.
function checkTokenStateRequiredForMint() {
  let checked = 0, violations = 0;
  for (let i = 0; i < trials(200); i++) {
    const pp = randomPP();
    pp.transfer.from = Z;
    pp.compliance_modules = pp.compliance_modules.filter((m) => m.type !== 'supply_limit');
    for (const mode of ['delete', 'null', 'empty']) {
      const q = JSON.parse(JSON.stringify(pp));
      if (mode === 'delete') delete q.token_state;
      else if (mode === 'null') q.token_state = null;
      else q.token_state = {};
      const { output_payload } = compute(q);
      if (output_payload.decision !== null) violations++;
      if (!output_payload.refusal_reasons.includes('TOKEN_STATE_MISSING')) violations++;
      checked++;
    }
    const declared = compute(pp).output_payload;
    if (declared.decision === null) violations++;
    if (declared.refusal_reasons.includes('TOKEN_STATE_MISSING')) violations++;
    checked++;
  }
  return { name: 'token_state_required_for_mint_without_supply_limit', checked, violations };
}

function checkDeterminism() {
  let checked = 0, violations = 0;
  for (let i = 0; i < trials(100); i++) {
    const pp = randomPP();
    if (JSON.stringify(compute(pp)) !== JSON.stringify(compute(pp))) violations++;
    checked++;
  }
  return { name: 'determinism', checked, violations };
}

// buildArtifact_never_throws (D6): an input whose {policy_parameters, output_payload}
// preimage the shared canonicalizer would reject mints an artifact with a null
// execution_hash and a named hash_refusal (path and class, never the value); a clean
// input, accepted or refused, gets a 64-hex hash and no hash_refusal.
async function checkBuildArtifactNeverThrows() {
  let checked = 0, violations = 0;
  /** @type {any} */ let deep = 1; for (let i = 0; i < 600; i++) deep = [deep];
  const wide = new Array(1000001).fill(0);
  /** @type {Array<[any, RegExp]>} */
  const hostile = [
    [{ chain_id: NaN }, /^REFUSED_INPUT_UNSAFE_NUMBER$/],
    [{ chain_id: Infinity }, /^REFUSED_INPUT_UNSAFE_NUMBER$/],
    [{ chain_id: 1e300 }, /^REFUSED_INPUT_UNSAFE_NUMBER$/],
    [{ zzz: { a: [Number.MAX_SAFE_INTEGER + 2] } }, /^REFUSED_INPUT_UNSAFE_NUMBER$/],
    [{ zzz: 10n }, /^REFUSED_INPUT_UNSAFE_NUMBER$/],
    [{ zzz: deep }, /^REFUSED_INPUT_HASH_LIMIT$/],
    [{ zzz: wide }, /^REFUSED_INPUT_HASH_LIMIT$/],
  ];
  for (const [delta, reasonRe] of hostile) {
    checked++;
    try {
      const art = await buildArtifact({ ...randomPP(), ...delta });
      const r = art.hash_refusal;
      if (art.execution_hash !== null || !r || !reasonRe.test(r.reason) || typeof r.detail !== 'string' || r.detail.indexOf('pp') !== 0) { violations++; console.log('buildArtifact_never_throws violation: artifact shape for ' + Object.keys(delta)[0]); }
      if (/e\+3\d\d|Infinity|NaN|9007199254740992/.test(r ? r.detail : '')) { violations++; console.log('buildArtifact_never_throws violation: hostile value echoed'); }
    } catch (e) { violations++; console.log('buildArtifact_never_throws violation: threw: ' + String(e.message).slice(0, 80)); }
  }
  const countryNaN = randomPP(); countryNaN.identity_registry[0].country = NaN;
  checked++;
  try {
    const art = await buildArtifact(countryNaN);
    if (art.execution_hash !== null || !art.hash_refusal || art.hash_refusal.reason !== 'REFUSED_INPUT_UNSAFE_NUMBER') { violations++; console.log('buildArtifact_never_throws violation: nested country NaN'); }
  } catch (e) { violations++; console.log('buildArtifact_never_throws violation: threw on nested NaN: ' + String(e.message).slice(0, 80)); }
  for (const pp of [randomPP(), randomPP(), { transfer: null }, null, 5, []]) {
    checked++;
    try {
      const art = await buildArtifact(pp);
      if (!/^[0-9a-f]{64}$/.test(art.execution_hash) || art.hash_refusal !== undefined) { violations++; console.log('buildArtifact_never_throws violation: clean input lost its hash'); }
    } catch (e) { violations++; console.log('buildArtifact_never_throws violation: threw on clean input: ' + String(e.message).slice(0, 80)); }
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
  checkDecisionIsOrderedConjunction(),
  checkMintSkipsSenderGates(),
  checkFailingModuleIsMonotone(),
  checkMaxBalanceDifferential(),
  checkRefusals(),
  checkRequiredInputsFailClosed(),
  checkTokenStateRequiredForMint(),
  checkFlagMirrorAndShape(),
  checkDeterminism(),
  await checkBuildArtifactNeverThrows(),
];
console.log(`[${KERNEL_ID}] class-K floor property test — permissioned-token transfer decision.`);
const ok = summarize(KERNEL_ID, oracle, properties);
process.exit(ok ? 0 : 1);
