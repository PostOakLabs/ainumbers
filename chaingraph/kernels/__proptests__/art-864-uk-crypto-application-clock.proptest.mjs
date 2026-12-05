// art-864-uk-crypto-application-clock — class-A property-test FLOOR (FV-PBT-FLOOR-BUILD-SPEC.md).
// kernel_digest_at_authoring: sha256:e6ddc05ef693bf645868280d316226c84fd1102925f320d419060d9ba01a4b3b
// spec: board row FCA-CRYPTO-CLOCK-NODE-1-RESUME-1 (SPEC.md section 4 execution_hash, section 18 deferred landing)
// human_sign_off: PENDING
//
// SCOPE: floor tier only. NOT a proof, NOT Dafny. Internal engineering QC only.
// float_sensitive: NO. The kernel parses timestamps with integer arithmetic. THIS file uses the
// built-in Date object as an INDEPENDENT oracle (the kernel never does), plus a second formatter
// that builds offset timestamps from a UTC instant, so the oracle shares no code with the kernel.
//
// Checks: fixture-oracle gate;
// P1 independent date oracle for window_status and submission_position over random offset timestamps;
// P2 monotonicity of window_status and submission_position in time;
// P3 every junk value on every field refuses, with no clock fields and gate_policy did_not_run;
// P4 determinism, output shape, flag mirror (warnings equals compliance_flags);
// P5 advice purposes never compute; unknown keys never echo their value into the artifact;
// P6 buildArtifact_never_throws;
// P7 red/green pair: a mutant that folds the closing minute into IN_WINDOW is caught by P1.
//
// ZERO external dependencies — Node built-ins plus the in-repo _pbt-common.mjs helpers only.
//
// Run: node chaingraph/kernels/__proptests__/art-864-uk-crypto-application-clock.proptest.mjs

import { compute, buildArtifact } from '../art-864-uk-crypto-application-clock.kernel.mjs';
import { runFixtureOracle, summarize, mulberry32, findShapeViolations } from './_pbt-common.mjs';

const KERNEL_ID = 'art-864-uk-crypto-application-clock';
const SNAP = 'uk-crypto-2026-11-29';

const OPEN = Date.UTC(2026, 8, 30, 8, 0, 0);
const CLOSE_MIN = Date.UTC(2027, 1, 28, 23, 59, 0);
const AFTER = Date.UTC(2027, 2, 1, 0, 0, 0);
const T0 = Date.UTC(2026, 7, 1);
const T1 = Date.UTC(2027, 11, 1);

const pad = (n, w = 2) => String(n).padStart(w, '0');
// Format a UTC instant as an ISO string carrying a chosen offset (minutes), independent of the kernel parser.
function fmt(utcMs, offMin) {
  const d = new Date(utcMs + offMin * 60000);
  const sign = offMin < 0 ? '-' : '+';
  const a = Math.abs(offMin);
  const off = offMin === 0 && utcMs % 2 === 0 ? 'Z' : sign + pad(Math.floor(a / 60)) + ':' + pad(a % 60);
  return d.getUTCFullYear() + '-' + pad(d.getUTCMonth() + 1) + '-' + pad(d.getUTCDate()) + 'T' + pad(d.getUTCHours()) + ':' + pad(d.getUTCMinutes()) + ':' + pad(d.getUTCSeconds()) + '.' + pad(d.getUTCMilliseconds(), 3) + off;
}
const OFFSETS = [0, 60, -60, 330, -480, 840, -720, 45];
function randInstant(rng) {
  const t = T0 + Math.floor(rng() * (T1 - T0));
  // bias a share of draws to the edges so the boundaries are exercised
  const edges = [OPEN, CLOSE_MIN, AFTER];
  const t2 = rng() < 0.4 ? edges[Math.floor(rng() * 3)] + Math.floor(rng() * 5000) - 2500 : t;
  return t2;
}
const base = (extra) => ({ purpose: 'own_fit_review', regime_snapshot: SNAP, currently_carrying_on_uk_activity: true, ...extra });

function oracleWindow(t) {
  if (t < OPEN) return 'BEFORE_WINDOW';
  if (t < CLOSE_MIN) return 'WINDOW_OPEN';
  if (t < AFTER) return 'WINDOW_BOUNDARY_INDETERMINATE';
  return 'WINDOW_CLOSED';
}
function oracleSub(t) {
  if (t < OPEN) return 'BEFORE_WINDOW_OPENED';
  if (t < CLOSE_MIN) return 'IN_WINDOW';
  if (t < AFTER) return 'BOUNDARY_INDETERMINATE';
  return 'AFTER_WINDOW';
}

function p1Oracle(fn, seed, count) {
  let checked = 0, violations = 0;
  const rng = mulberry32(seed);
  for (let i = 0; i < count; i++) {
    const sub = randInstant(rng);
    const asOf = sub + Math.floor(rng() * 4 * 86400000);
    const o = fn(base({
      as_of: fmt(asOf, OFFSETS[Math.floor(rng() * OFFSETS.length)]),
      application_submitted_at: fmt(sub, OFFSETS[Math.floor(rng() * OFFSETS.length)]),
    })).output_payload;
    checked++;
    if (o.refused !== false || o.submission_position !== oracleSub(sub) || o.window_status !== oracleWindow(asOf)) violations++;
  }
  return { checked, violations };
}

function checkP1() { return { name: 'P1 window_status and submission_position match an independent Date oracle', ...p1Oracle(compute, 86401, 600) }; }

function checkP2Monotone() {
  let checked = 0, violations = 0;
  const wOrder = ['BEFORE_WINDOW', 'WINDOW_OPEN', 'WINDOW_BOUNDARY_INDETERMINATE', 'WINDOW_CLOSED'];
  const sOrder = ['BEFORE_WINDOW_OPENED', 'IN_WINDOW', 'BOUNDARY_INDETERMINATE', 'AFTER_WINDOW'];
  const rng = mulberry32(86402);
  for (let i = 0; i < 400; i++) {
    const a = randInstant(rng);
    const b = a + Math.floor(rng() * 90000000);
    const oa = compute(base({ as_of: fmt(b, 0), application_submitted_at: fmt(a, 0) })).output_payload;
    const ob = compute(base({ as_of: fmt(b + 1000, 0), application_submitted_at: fmt(b, 0) })).output_payload;
    checked++;
    if (sOrder.indexOf(ob.submission_position) < sOrder.indexOf(oa.submission_position)) violations++;
    if (wOrder.indexOf(ob.window_status) < wOrder.indexOf(oa.window_status)) violations++;
  }
  return { name: 'P2 window_status and submission_position never move backwards in time', checked, violations };
}

function checkP3Junk() {
  let checked = 0, violations = 0;
  const good = () => base({ as_of: '2026-12-15T00:00:00Z', application_submitted_at: '2026-12-01T10:00:00Z', existing_registrations: ['psr'], due_soon_days: 10 });
  const bads = [null, '', 'x', 1, 0, -1, 1.5, NaN, Infinity, 1e300, 9007199254740993, {}, [], [1], true, false, 'constructor', '__proto__', '2026-12-15', '2026-12-15T00:00:00', '2026-12-15T24:00:00Z', '2027-02-29T00:00:00Z'];
  const keys = ['purpose', 'regime_snapshot', 'as_of', 'currently_carrying_on_uk_activity', 'application_submitted_at', 'existing_registrations', 'due_soon_days'];
  for (const k of keys) {
    for (const bad of bads) {
      const pp = good();
      pp[k] = bad;
      // a few combinations are legitimately valid (a boolean for the carrying flag, null on an optional field because null reads as absent, a due_soon_days of 1, an empty registrations list)
      const legit = (k === 'currently_carrying_on_uk_activity' && typeof bad === 'boolean') || (bad === null && ['application_submitted_at', 'existing_registrations', 'due_soon_days'].includes(k)) || (k === 'due_soon_days' && bad === 1) || (k === 'existing_registrations' && Array.isArray(bad) && bad.length === 0);
      const o = compute(pp).output_payload;
      checked++;
      if (legit) { if (o.refused !== false) violations++; continue; }
      if (o.refused !== true || typeof o.refusal_code !== 'string' || o.gate_policy !== 'did_not_run' || 'window_status' in o || 'provision_path' in o || 'docket_records' in o) violations++;
    }
  }
  for (const bad of [null, undefined, 5, 'x', [], [1]]) {
    checked++;
    const o = compute(bad).output_payload;
    if (o.refused !== true || o.gate_policy !== 'did_not_run') violations++;
  }
  return { name: 'P3 every junk value on every field refuses without clock fields', checked, violations };
}

function checkP4Shape() {
  let checked = 0, violations = 0;
  const rng = mulberry32(86404);
  for (let i = 0; i < 200; i++) {
    const t = randInstant(rng);
    const pp = base({ as_of: fmt(t, 0), currently_carrying_on_uk_activity: rng() < 0.7 });
    if (rng() < 0.5) pp.application_submitted_at = fmt(t - Math.floor(rng() * 86400000 * 30), 0);
    const a = compute(pp), b = compute(pp);
    checked += 4;
    if (JSON.stringify(a) !== JSON.stringify(b)) violations++;
    if (findShapeViolations(a.output_payload).length) violations++;
    if (JSON.stringify(a.output_payload.warnings) !== JSON.stringify(a.compliance_flags)) violations++;
    const op = a.output_payload;
    if (op.fit_read_only !== true || op.not_legal_advice !== true || op.not_an_authorisation_opinion !== true || op.does_not_predict_fca_outcome !== true || typeof op.reliance_notice !== 'string') violations++;
  }
  return { name: 'P4 determinism, shape, flag mirror, disclaimer flags always true', checked, violations };
}

async function checkP5AdviceAndEcho() {
  let checked = 0, violations = 0;
  for (const p of ['authorisation_opinion', 'legal_advice', 'outcome_prediction']) {
    checked++;
    const o = compute(base({ purpose: p, as_of: '2026-12-15T00:00:00Z' })).output_payload;
    if (o.refusal_code !== 'REFUSED_ADVICE_SCOPE' || o.gate_policy !== 'did_not_run' || 'provision_path' in o) violations++;
  }
  for (const key of ['wallet_address', 'private_key', 'seed', 'x']) {
    checked++;
    const secret = 'SECRETVALUE' + key;
    const o = compute({ ...base({ as_of: '2026-12-15T00:00:00Z' }), [key]: secret }).output_payload;
    if (JSON.stringify(o).includes(secret) || o.refusal_code !== 'REFUSED_UNKNOWN_FIELD') violations++;
  }
  checked++;
  const pk = compute(JSON.parse('{"purpose":"own_fit_review","regime_snapshot":"' + SNAP + '","as_of":"2026-12-15T00:00:00Z","currently_carrying_on_uk_activity":true,"__proto__":{"x":1}}')).output_payload;
  if (pk.refusal_code !== 'REFUSED_UNKNOWN_FIELD') violations++;
  return { name: 'P5 advice purposes never compute; refused unknown fields never echo their value in the output', checked, violations };
}

async function checkP6NeverThrows() {
  let checked = 0, violations = 0;
  const ok = base({ as_of: '2026-12-15T00:00:00Z' });
  const inputs = [null, undefined, 1, 'x', [], ok, { ...ok, extra: 1e300 }, { ...ok, extra: { deep: [Infinity] } },
    { ...ok, due_soon_days: 1e300 }, { ...ok, due_soon_days: 9007199254740993 }, { ...ok, currently_carrying_on_uk_activity: 10n },
    { ...ok, zzz: { a: [3n] } }, { ...ok, as_of: { toString() { throw new Error('x'); } } }];
  for (const pp of inputs) {
    checked++;
    try {
      const a = await buildArtifact(pp);
      const hashable = a.execution_hash !== null;
      if (!hashable && !a.hash_refusal) violations++;
      if (hashable && a.hash_refusal) violations++;
    } catch { violations++; }
  }
  return { name: 'buildArtifact_never_throws', checked, violations };
}

// P7 red/green: the mutant reports the closing minute as IN_WINDOW, which is the guess the node refuses to make.
function checkP7RedGreen() {
  const mutant = (pp) => {
    const r = compute(pp);
    const o = r.output_payload;
    if (o.submission_position === 'BOUNDARY_INDETERMINATE') return { ...r, output_payload: { ...o, submission_position: 'IN_WINDOW' } };
    return r;
  };
  const green = p1Oracle(compute, 86407, 300).violations;
  const red = p1Oracle(mutant, 86407, 300).violations;
  return { name: 'P7 red/green pair (kernel green, boundary-guessing mutant red)', checked: 2, violations: (green === 0 ? 0 : 1) + (red > 0 ? 0 : 1) };
}

let oracle;
try {
  oracle = runFixtureOracle(KERNEL_ID, compute);
} catch (e) {
  oracle = { total: 1, failures: [{ name: 'fixture-oracle-load', expected: '(compute() implemented)', got: String((e && e.message) || e) }] };
}
const properties = [
  checkP1(), checkP2Monotone(), checkP3Junk(), checkP4Shape(),
  await checkP5AdviceAndEcho(), await checkP6NeverThrows(), checkP7RedGreen(),
];
console.log(`[${KERNEL_ID}] class-A floor property test.`);
const ok = summarize(KERNEL_ID, oracle, properties);
process.exit(ok ? 0 : 1);
