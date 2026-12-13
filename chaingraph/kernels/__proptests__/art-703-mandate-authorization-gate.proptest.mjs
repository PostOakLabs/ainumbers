// art-703-mandate-authorization-gate.proptest.mjs — class-K property-test FLOOR
// (FV-PBT-FLOOR-BUILD-SPEC.md). Authored against the build spec at
// research/hackathon-builds/ART703-MANDATE-AUTHORIZATION-GATE-BUILD-SPEC-2026-10-01.md.
// kernel_digest_at_authoring: sha256:de1fb32291e04241870bd357ee96bddc43e5c271c831b79b0928246896875475
// human_sign_off: PENDING
//
// SCOPE: floor tier only. NOT a proof, NOT Dafny. Internal engineering QC only.
// float_sensitive: NO — amounts are integers in minor units, the mandate cap converts
// by integer string concatenation through the curated exponent table, timestamps parse
// to integer epoch seconds by civil-date arithmetic, and compute() touches no Date,
// no float accumulation and no Math.random. The digests inside compute() are the
// inlined vendored SHA-256 over the canonical form, pinned by load-time self-checks.
//
// Checks: fixture-oracle gate (F1..F17); P1 any one-unit change to the request after
// authorize makes verify_commit reject with DIGEST_MISMATCH; P2 an expired mandate
// (including the exact expiry boundary) never authorizes; P3 authorization_id is
// stable across key orderings of the inputs (the whole payload is byte-identical);
// P4 invalid-domain inputs are refused with named reasons, never a throw; P5
// determinism (two runs agree byte-for-byte) and output shape (no undefined/NaN/
// non-finite anywhere).
//
// ZERO external dependencies — Node built-ins plus the in-repo _pbt-common.mjs helpers only.
//
// Run: node chaingraph/kernels/__proptests__/art-703-mandate-authorization-gate.proptest.mjs

import { createHash } from 'node:crypto';
import { compute, buildArtifact, meta } from '../art-703-mandate-authorization-gate.kernel.mjs';
import { executionHash } from '../_hash.mjs';
import { runFixtureOracle, summarize, findShapeViolations, mulberry32 } from './_pbt-common.mjs';

const KERNEL_ID = 'art-703-mandate-authorization-gate';

// ---------- declared-domain generator (authorizing draws only) ----------

const CURRENCIES = ['USD', 'EUR', 'JPY', 'KWD', 'GBP']; // exercises exponents 2, 2, 0, 3, 2
const RAILS = ['rail-a', 'rail-b', 'rail-c'];
const CAP_DIGITS = { USD: 2, EUR: 2, JPY: 0, KWD: 3, GBP: 2 };

function pad(n, w) { return String(n).padStart(w, '0'); }
function isoAt(y, mo, d, h, mi, s) { return `${pad(y, 4)}-${pad(mo, 2)}-${pad(d, 2)}T${pad(h, 2)}:${pad(mi, 2)}:${pad(s, 2)}Z`; }

function exp10(n) { let v = 1; for (let i = 0; i < n; i++) v *= 10; return v; }

/** a random draw that satisfies all ten rules, so authorize issues */
function authorizingDraw(rng, over = {}) {
  const ccy = over.currency || CURRENCIES[Math.floor(rng() * CURRENCIES.length)];
  const exp = CAP_DIGITS[ccy];
  const capMajorInt = 100 + Math.floor(rng() * 900); // major-unit integer part
  const fracDigits = exp === 0 ? '' : pad(Math.floor(rng() * exp10(exp)), exp);
  const capString = `${capMajorInt}${exp === 0 ? '' : '.' + fracDigits}`;
  const capMinor = Number(String(capMajorInt) + fracDigits);
  const amount = 1 + Math.floor(rng() * capMinor); // 1..cap => rule 8 clean
  const total = amount + 500 + Math.floor(rng() * 90000); // always covers the amount
  const spent = Math.floor(rng() * (total - amount)); // spent + amount <= total => rule 9 clean
  const rail = over.rail || RAILS[Math.floor(rng() * RAILS.length)];
  const payee = 'merchant:' + Math.floor(rng() * 50);
  const payer = 'acct:' + Math.floor(rng() * 50);
  const day = 1 + Math.floor(rng() * 27);
  const asOf = isoAt(2026, 10, day, 12, 0, 0);
  const issued = isoAt(2026, 10, 1, 0, 0, 0); // <= as_of
  const expires = isoAt(2026, 10, day + 1, 12, 0, 0); // strictly after as_of
  const ttl = 1 + Math.floor(rng() * 900);
  return {
    mode: 'authorize',
    as_of: asOf,
    ttl_seconds: ttl,
    mandate: { mandate_id: 'm-' + Math.floor(rng() * 1000), payer_ref: payer, payee_ref: payee,
               currency: ccy, max_amount: capString, issued_at: issued, expires_at: expires,
               purpose: 'purpose-' + Math.floor(rng() * 100) },
    extensions: { total_budget_minor: total, spent_minor: spent,
                  allowed_rails: [rail, RAILS[Math.floor(rng() * RAILS.length)]],
                  verified_payees: [payee, 'merchant:other'], revoked_at: null },
    request: { payer_ref: payer, payee_ref: payee, amount_minor: amount,
               currency: ccy, rail, purpose: 'purpose-' + Math.floor(rng() * 100) },
  };
}

/** deep key-order shuffle over every object in the value */
function shuffleKeys(v, rng) {
  if (Array.isArray(v)) return v.map((x) => shuffleKeys(x, rng));
  if (v !== null && typeof v === 'object') {
    const ks = Object.keys(v);
    for (let i = ks.length - 1; i > 0; i--) {
      const j = Math.floor(rng() * (i + 1));
      const t = ks[i]; ks[i] = ks[j]; ks[j] = t;
    }
    const o = {};
    for (const k of ks) o[k] = shuffleKeys(v[k], rng);
    return o;
  }
  return v;
}

// ---------- properties ----------

// P1: any one-unit change to the request after authorize makes verify_commit reject
// with DIGEST_MISMATCH. The authorization is presented inside its window, so the only
// possible failure is the digest — proving the binding is to the exact request.
function checkRequestBinding() {
  const rng = mulberry32(703001);
  let checked = 0;
  let violations = 0;
  for (let i = 0; i < 60; i++) {
    const pp = authorizingDraw(rng);
    const r = compute(pp);
    if (r.output_payload.decision !== 'authorize') { violations++; continue; }
    const auth = r.output_payload.authorization;
    const req = pp.request;
    const fields = Object.keys(req);
    const field = fields[Math.floor(rng() * fields.length)];
    let tampered;
    if (field === 'amount_minor') tampered = { ...req, [field]: req[field] + (req[field] > 1 ? 1 : -1) };
    else tampered = { ...req, [field]: req[field] + 'x' };
    const vc = compute({ mode: 'verify_commit', as_of: auth.not_before, authorization: auth, request: tampered });
    checked++;
    const codes = vc.output_payload.reasons.map((x) => x.code);
    if (vc.output_payload.decision !== 'reject' || !codes.includes('DIGEST_MISMATCH')) violations++;
  }
  return { name: 'P1 any one-unit change to the request after authorize makes verify_commit reject', checked, violations };
}

// P2: an expired mandate never authorizes — including the exact boundary as_of ==
// expires_at, and every draw where the mandate expired strictly before as_of.
function checkExpiredNeverAuthorizes() {
  const rng = mulberry32(703002);
  let checked = 0;
  let violations = 0;
  // boundary draw
  const b = authorizingDraw(rng);
  b.mandate.expires_at = b.as_of;
  const rb = compute(b);
  checked++;
  if (rb.output_payload.decision !== 'reject' || !rb.output_payload.reasons.some((x) => x.code === 'EXPIRED')) violations++;
  // random past-expiry draws: expiry sits at 11:00 on the draw's own as_of day, one
  // hour before the 12:00 as_of, so every draw is genuinely past its expiry
  for (let i = 0; i < 60; i++) {
    const pp = authorizingDraw(rng);
    const asOfDay = Number(pp.as_of.slice(8, 10));
    pp.mandate.expires_at = isoAt(2026, 10, asOfDay, 11, 0, 0);
    const r = compute(pp);
    checked++;
    if (r.output_payload.decision !== 'reject' || !r.output_payload.reasons.some((x) => x.code === 'EXPIRED')) violations++;
    if (r.output_payload.authorization !== null) violations++;
  }
  return { name: 'P2 an expired mandate never authorizes, boundary included', checked, violations };
}

// P3: authorization_id is stable across key orderings of the inputs — reshuffling every
// object's keys (top level, mandate, extensions, request) leaves the whole payload
// byte-identical, because both digests canonicalize before hashing.
function checkKeyOrderStability() {
  const rng = mulberry32(703003);
  let checked = 0;
  let violations = 0;
  for (let i = 0; i < 40; i++) {
    const pp = authorizingDraw(rng);
    const first = compute(pp);
    if (first.output_payload.decision !== 'authorize') { violations++; continue; }
    for (let s = 0; s < 3; s++) {
      const again = compute(shuffleKeys(pp, rng));
      checked++;
      if (JSON.stringify(again) !== JSON.stringify(first)) violations++;
    }
  }
  return { name: 'P3 authorization_id is stable across key orderings of the inputs', checked, violations };
}

// P4: invalid-domain inputs are refused with a named reason code, never a throw.
function checkRefusals() {
  let checked = 0;
  let violations = 0;
  const rng = mulberry32(703004);
  const good = authorizingDraw(mulberry32(703014));
  const bad = [
    { mode: 'spend' }, { mode: '' }, { mode: null },
    { as_of: 'not-a-time' }, { as_of: '2026-10-01T15:00:00+02:00' }, { as_of: '2026-10-01 15:00:00Z' },
    { as_of: '2026-10-01T15:00:00' }, { as_of: '2026-02-30T15:00:00Z' }, { as_of: '2026-10-01T24:00:00Z' },
    { as_of: 123 },
    { ttl_seconds: '60' }, { ttl_seconds: 1.5 }, { ttl_seconds: null },
    { mandate: null }, { mandate: 'x' }, { mandate: [] },
    { request: null }, { request: 'x' },
    { request: { ...good.request, amount_minor: 1.5 } },
    { extensions: [] }, { extensions: { total_budget_minor: 'x' } },
    { extensions: { spent_minor: -1 } }, { extensions: { allowed_rails: 'rail-a' } },
    { extensions: { verified_payees: [42] } }, { extensions: { revoked_at: 'yesterday' } },
    { mandate: { ...good.mandate, issued_at: '2026-10-01T00:00:00+00:00' } },
    { mandate: { ...good.mandate, expires_at: 'nope' } },
    { mandate: { ...good.mandate, max_amount: '250.' + '0'.repeat(CAP_DIGITS[good.mandate.currency]) + '1' } }, // one fractional digit more than the draw's currency allows
    { mandate: { ...good.mandate, max_amount: 'abc' } },
    { mandate: { ...good.mandate, max_amount: 250 } }, // not a string
    { mandate: { ...good.mandate, currency: 'XYZ' } },
    { mandate: { ...good.mandate, currency: 'usd' } },
    { mandate: { ...good.mandate, currency: 840 } },
  ];
  for (const over of bad) {
    try {
      const r = compute({ ...good, ...over });
      checked++;
      const op = r.output_payload;
      const named = (op.reasons && op.reasons.length > 0) || op.error === 'unknown_mode';
      if (!named) violations++;
      if (!Array.isArray(r.compliance_flags) || r.compliance_flags.length === 0) violations++;
    } catch (e) {
      checked++;
      violations++;
    }
  }
  void rng;
  return { name: 'P4 invalid-domain inputs refused with named reasons, never a throw', checked, violations };
}

// P5: compute() is deterministic (two runs agree byte-for-byte) and every payload —
// authorize, reject and verify_commit — is free of undefined/NaN/non-finite values.
function checkDeterminismAndShape() {
  const rng = mulberry32(703005);
  let checked = 0;
  let violations = 0;
  for (let i = 0; i < 25; i++) {
    const pp = authorizingDraw(rng);
    const r1 = compute(pp);
    const r2 = compute(pp);
    checked++;
    if (JSON.stringify(r1) !== JSON.stringify(r2)) violations++;
    checked++;
    if (findShapeViolations(r1.output_payload).length > 0) violations++;
    // a rejected run and a verify_commit run too
    const rej = compute({ ...pp, request: { ...pp.request, amount_minor: 0 } });
    checked++;
    if (findShapeViolations(rej.output_payload).length > 0) violations++;
    if (r1.output_payload.decision === 'authorize') {
      const vc = compute({ mode: 'verify_commit', as_of: r1.output_payload.authorization.not_before, authorization: r1.output_payload.authorization, request: pp.request });
      checked++;
      if (findShapeViolations(vc.output_payload).length > 0) violations++;
      if (vc.output_payload.decision !== 'commit_ok') violations++;
    }
  }
  return { name: 'P5 determinism and output shape: no undefined/NaN/non-finite anywhere', checked, violations };
}

// ---------- exact-behaviour cases (ART703-MUTATION-FLOOR-LIFT-1) ----------
// These pin the ten-rule gate, the integer time arithmetic, the minor-unit table and the
// JCS digests against an independent reference (node:crypto + Date), so a changed
// comparison, boundary, table entry, reason text or canonical-form step is caught.

const SCOPE_NOTE_EXPECTED =
  'The authorization is bound to the exact request digest and mandate digest and is single-use ' +
  'by design: the payment rail enforces single use through the nonce (pass authorization_id as ' +
  'the rail nonce, 0x-prefixed 32-byte hex), not this stateless node. Budget state is ' +
  'caller-supplied (spent_minor). The mandate signature is not verified here.';

const TEXT = {
  AMOUNT_INVALID: 'request.amount_minor must be an integer greater than zero.',
  MANDATE_REVOKED: 'the mandate carries a revocation timestamp at or before as_of.',
  NOT_YET_VALID: 'as_of is before the mandate issue time.',
  EXPIRED: 'as_of is at or after the mandate expiry.',
  CURRENCY_MISMATCH: 'the mandate currency and the request currency differ.',
  PAYER_MISMATCH: 'the request payer differs from the payer the mandate names.',
  PAYEE_NOT_COVERED: 'the request payee is not covered by the mandate payee and the verified payee list.',
  MAX_AMOUNT_INVALID: 'mandate.max_amount must be a decimal string in major currency units convertible to integer minor units without rounding.',
  OVER_PER_PAYMENT_CAP: 'the requested amount exceeds the per-payment cap.',
  OVER_BUDGET: 'spent plus the requested amount exceeds the declared total budget.',
  RAIL_NOT_ALLOWED: 'the request rail is not in the allowed rail list.',
  RAIL_ABSENT: 'no allowed rail list is declared, and an absent allowlist allows no rail.',
};

function refCanon(v) {
  return Array.isArray(v) ? v.map(refCanon)
    : (v && typeof v === 'object') ? Object.keys(v).sort().reduce((o, k) => { o[k] = refCanon(v[k]); return o; }, {})
    : v;
}
function refDigest(v) { return createHash('sha256').update(JSON.stringify(refCanon(v)), 'utf8').digest('hex'); }
function clone(v) { return JSON.parse(JSON.stringify(v)); }
function fmtEpoch(e) { return new Date(e * 1000).toISOString().replace('.000Z', 'Z'); }
function codesOf(r) { return r.output_payload.reasons.map((x) => x.code); }

function baseDraw(mut) {
  const pp = {
    mode: 'authorize',
    as_of: '2026-10-10T12:00:00Z',
    ttl_seconds: 300,
    mandate: { mandate_id: 'm-1', payer_ref: 'acct:1', payee_ref: 'merchant:1', currency: 'USD', max_amount: '100.00',
               issued_at: '2026-10-01T00:00:00Z', expires_at: '2026-10-11T12:00:00Z', purpose: 'p' },
    extensions: { total_budget_minor: 100000, spent_minor: 0, allowed_rails: ['rail-a'], verified_payees: ['merchant:1'], revoked_at: null },
    request: { payer_ref: 'acct:1', payee_ref: 'merchant:1', amount_minor: 5000, currency: 'USD', rail: 'rail-a', purpose: 'p' },
  };
  if (mut) mut(pp);
  return pp;
}

function makeChecker() {
  const st = { checked: 0, violations: 0, failed: [] };
  const check = (label, cond) => {
    st.checked++;
    if (!cond) { st.violations++; if (st.failed.length < 12) st.failed.push(label); }
  };
  return { st, check };
}
function finish(name, st) {
  if (st.failed.length) console.error(`  ${name} failed: ${st.failed.join(' | ')}`);
  return { name, checked: st.checked, violations: st.violations };
}

function expectReject(check, label, pp, codes, texts) {
  let r;
  try { r = compute(pp); } catch (e) { check(label + ' threw ' + e.message, false); return; }
  const op = r.output_payload;
  check(label + ' codes ' + JSON.stringify(codesOf(r)), JSON.stringify(codesOf(r)) === JSON.stringify(codes));
  check(label + ' decision', op.decision === 'reject' && op.mode === 'authorize');
  check(label + ' primary', op.primary_reason === codes[0]);
  check(label + ' domain_errors', JSON.stringify(op.domain_errors) === JSON.stringify(op.reasons));
  check(label + ' auth null', op.authorization === null && op.remaining_budget_minor === null);
  check(label + ' scope', op.scope_note === SCOPE_NOTE_EXPECTED);
  check(label + ' flags', JSON.stringify(r.compliance_flags) === '["AUTHORIZATION_REFUSED"]');
  if (texts) check(label + ' texts', JSON.stringify(op.reasons.map((x) => x.text)) === JSON.stringify(texts));
}

// P6: the ten-rule walk — every rule's reject path, order, boundaries and texts
function checkRuleWalk() {
  const { st, check } = makeChecker();

  // clean issue
  const ok = compute(baseDraw());
  const okp = ok.output_payload;
  check('clean decision', okp.decision === 'authorize' && okp.primary_reason === null);
  check('clean reasons empty', Array.isArray(okp.reasons) && okp.reasons.length === 0 && Array.isArray(okp.domain_errors) && okp.domain_errors.length === 0);
  check('clean flags', JSON.stringify(ok.compliance_flags) === '["AUTHORIZATION_ISSUED"]');
  check('clean remaining', okp.remaining_budget_minor === 95000);
  check('clean scope', okp.scope_note === SCOPE_NOTE_EXPECTED && okp.mode === 'authorize');
  const a = okp.authorization;
  const pp0 = baseDraw();
  const reqD = refDigest(pp0.request);
  const manD = refDigest({ mandate: pp0.mandate, extensions: pp0.extensions });
  check('clean request_digest', a.request_digest === reqD);
  check('clean mandate_digest', a.mandate_digest === manD);
  check('clean not_before', a.not_before === '2026-10-10T12:00:00Z');
  check('clean not_after', a.not_after === '2026-10-10T12:05:00Z');
  check('clean operation', a.operation === 'pay');
  const idRef = refDigest({ operation: 'pay', request_digest: reqD, mandate_digest: manD, not_before: a.not_before, not_after: a.not_after });
  check('clean id', a.authorization_id === idRef && a.nonce_hint === '0x' + idRef);
  check('clean auth keys', JSON.stringify(Object.keys(a).sort()) === JSON.stringify(['authorization_id', 'mandate_digest', 'nonce_hint', 'not_after', 'not_before', 'operation', 'request_digest']));

  // all-fail scenario A (amount invalid hides the cap/budget comparisons)
  expectReject(check, 'allfailA', baseDraw((p) => {
    p.request.amount_minor = 0; p.request.currency = 'EUR'; p.request.payer_ref = 'acct:9'; p.request.payee_ref = 'merchant:9';
    p.mandate.issued_at = '2026-10-20T00:00:00Z'; p.mandate.expires_at = '2026-10-09T00:00:00Z';
    p.mandate.max_amount = 'abc'; p.extensions.revoked_at = '2026-10-10T12:00:00Z'; p.extensions.allowed_rails = ['x'];
  }), ['AMOUNT_INVALID', 'MANDATE_REVOKED', 'NOT_YET_VALID', 'EXPIRED', 'CURRENCY_MISMATCH', 'PAYER_MISMATCH', 'PAYEE_NOT_COVERED', 'MAX_AMOUNT_INVALID', 'RAIL_NOT_ALLOWED'],
  [TEXT.AMOUNT_INVALID, TEXT.MANDATE_REVOKED, TEXT.NOT_YET_VALID, TEXT.EXPIRED, TEXT.CURRENCY_MISMATCH, TEXT.PAYER_MISMATCH, TEXT.PAYEE_NOT_COVERED, TEXT.MAX_AMOUNT_INVALID, TEXT.RAIL_NOT_ALLOWED]);
  // scenario B: cap and budget
  expectReject(check, 'allfailB', baseDraw((p) => { p.request.amount_minor = 200000; }), ['OVER_PER_PAYMENT_CAP', 'OVER_BUDGET'], [TEXT.OVER_PER_PAYMENT_CAP, TEXT.OVER_BUDGET]);
  // no extensions at all: absent allowlist
  expectReject(check, 'noext', baseDraw((p) => { delete p.extensions; }), ['RAIL_NOT_ALLOWED'], [TEXT.RAIL_ABSENT]);
  expectReject(check, 'nullext', baseDraw((p) => { p.extensions = null; }), ['RAIL_NOT_ALLOWED'], [TEXT.RAIL_ABSENT]);
  expectReject(check, 'railsnull', baseDraw((p) => { p.extensions.allowed_rails = null; }), ['RAIL_NOT_ALLOWED'], [TEXT.RAIL_ABSENT]);
  expectReject(check, 'railsempty', baseDraw((p) => { p.extensions.allowed_rails = []; }), ['RAIL_NOT_ALLOWED'], [TEXT.RAIL_NOT_ALLOWED]);
  expectReject(check, 'railother', baseDraw((p) => { p.request.rail = 'rail-b'; }), ['RAIL_NOT_ALLOWED'], [TEXT.RAIL_NOT_ALLOWED]);
  expectReject(check, 'railundef', baseDraw((p) => { delete p.request.rail; }), ['RAIL_NOT_ALLOWED'], [TEXT.RAIL_NOT_ALLOWED]);

  // rule 1 amount variants
  for (const [lbl, v] of [['zero', 0], ['neg', -1], ['frac', 1.5], ['str', '5'], ['null', null], ['nan', NaN], ['true', true]]) {
    expectReject(check, 'amount-' + lbl, baseDraw((p) => { p.request.amount_minor = v; }), ['AMOUNT_INVALID'], [TEXT.AMOUNT_INVALID]);
  }
  check('amount-undef', (() => { const r = compute(baseDraw((p) => { delete p.request.amount_minor; })); return codesOf(r).join() === 'AMOUNT_INVALID'; })());
  check('amount-one ok', compute(baseDraw((p) => { p.request.amount_minor = 1; })).output_payload.decision === 'authorize');

  // rule 2 revocation boundary: at as_of rejects, one second later passes
  expectReject(check, 'revoked-eq', baseDraw((p) => { p.extensions.revoked_at = '2026-10-10T12:00:00Z'; }), ['MANDATE_REVOKED'], [TEXT.MANDATE_REVOKED]);
  expectReject(check, 'revoked-before', baseDraw((p) => { p.extensions.revoked_at = '2026-10-10T11:59:59Z'; }), ['MANDATE_REVOKED'], [TEXT.MANDATE_REVOKED]);
  check('revoked-after ok', compute(baseDraw((p) => { p.extensions.revoked_at = '2026-10-10T12:00:01Z'; })).output_payload.decision === 'authorize');
  check('revoked-undef ok', compute(baseDraw((p) => { delete p.extensions.revoked_at; })).output_payload.decision === 'authorize');

  // rule 3 issued boundary
  check('issued-eq ok', compute(baseDraw((p) => { p.mandate.issued_at = '2026-10-10T12:00:00Z'; })).output_payload.decision === 'authorize');
  expectReject(check, 'issued-after', baseDraw((p) => { p.mandate.issued_at = '2026-10-10T12:00:01Z'; }), ['NOT_YET_VALID'], [TEXT.NOT_YET_VALID]);
  check('issued-null ok', compute(baseDraw((p) => { p.mandate.issued_at = null; })).output_payload.decision === 'authorize');
  check('issued-undef ok', compute(baseDraw((p) => { delete p.mandate.issued_at; })).output_payload.decision === 'authorize');

  // rule 4 expiry boundary
  check('expires-plus1 ok', compute(baseDraw((p) => { p.mandate.expires_at = '2026-10-10T12:00:01Z'; })).output_payload.decision === 'authorize');
  expectReject(check, 'expires-eq', baseDraw((p) => { p.mandate.expires_at = '2026-10-10T12:00:00Z'; }), ['EXPIRED'], [TEXT.EXPIRED]);
  expectReject(check, 'expires-before', baseDraw((p) => { p.mandate.expires_at = '2026-10-10T11:59:59Z'; }), ['EXPIRED'], [TEXT.EXPIRED]);
  check('expires-null ok', compute(baseDraw((p) => { p.mandate.expires_at = null; })).output_payload.decision === 'authorize');
  check('expires-undef ok', compute(baseDraw((p) => { delete p.mandate.expires_at; })).output_payload.decision === 'authorize');

  // rule 5 currency
  expectReject(check, 'ccy', baseDraw((p) => { p.request.currency = 'EUR'; }), ['CURRENCY_MISMATCH'], [TEXT.CURRENCY_MISMATCH]);
  expectReject(check, 'ccy-undef', baseDraw((p) => { delete p.request.currency; }), ['CURRENCY_MISMATCH'], [TEXT.CURRENCY_MISMATCH]);

  // rule 6 payer: only when the mandate names a payer
  expectReject(check, 'payer', baseDraw((p) => { p.request.payer_ref = 'acct:2'; }), ['PAYER_MISMATCH'], [TEXT.PAYER_MISMATCH]);
  check('payer-empty ok', compute(baseDraw((p) => { p.mandate.payer_ref = ''; p.request.payer_ref = 'acct:2'; })).output_payload.decision === 'authorize');
  check('payer-undef ok', compute(baseDraw((p) => { delete p.mandate.payer_ref; p.request.payer_ref = 'acct:2'; })).output_payload.decision === 'authorize');
  check('payer-nonstring ok', compute(baseDraw((p) => { p.mandate.payer_ref = 7; p.request.payer_ref = 'acct:2'; })).output_payload.decision === 'authorize');
  expectReject(check, 'payer-requndef', baseDraw((p) => { delete p.request.payer_ref; }), ['PAYER_MISMATCH'], [TEXT.PAYER_MISMATCH]);

  // rule 7 payee: mandate payee and verified list are independent triggers
  expectReject(check, 'payee-mandate', baseDraw((p) => { p.request.payee_ref = 'merchant:2'; p.extensions.verified_payees = ['merchant:2']; }), ['PAYEE_NOT_COVERED'], [TEXT.PAYEE_NOT_COVERED]);
  expectReject(check, 'payee-list', baseDraw((p) => { p.extensions.verified_payees = ['merchant:2']; }), ['PAYEE_NOT_COVERED'], [TEXT.PAYEE_NOT_COVERED]);
  expectReject(check, 'payee-listempty', baseDraw((p) => { p.extensions.verified_payees = []; }), ['PAYEE_NOT_COVERED'], [TEXT.PAYEE_NOT_COVERED]);
  check('payee-mandate-empty ok', compute(baseDraw((p) => { p.mandate.payee_ref = ''; p.request.payee_ref = 'merchant:2'; p.extensions.verified_payees = ['merchant:2']; })).output_payload.decision === 'authorize');
  check('payee-mandate-undef ok', compute(baseDraw((p) => { delete p.mandate.payee_ref; p.request.payee_ref = 'merchant:2'; p.extensions.verified_payees = ['merchant:2']; })).output_payload.decision === 'authorize');
  check('payee-list-null ok', compute(baseDraw((p) => { p.extensions.verified_payees = null; })).output_payload.decision === 'authorize');
  check('payee-list-absent ok', compute(baseDraw((p) => { delete p.extensions.verified_payees; })).output_payload.decision === 'authorize');
  check('payee-nonstring-mandate ok', compute(baseDraw((p) => { p.mandate.payee_ref = 5; p.request.payee_ref = 'merchant:2'; p.extensions.verified_payees = ['merchant:2']; })).output_payload.decision === 'authorize');

  // rule 8: the cap slot (USD exponent 2, 100.00 -> 10000)
  check('cap-eq ok', compute(baseDraw((p) => { p.request.amount_minor = 10000; })).output_payload.decision === 'authorize');
  expectReject(check, 'cap-plus1', baseDraw((p) => { p.request.amount_minor = 10001; }), ['OVER_PER_PAYMENT_CAP'], [TEXT.OVER_PER_PAYMENT_CAP]);
  check('cap-null ok', compute(baseDraw((p) => { p.mandate.max_amount = null; p.request.amount_minor = 99999; })).output_payload.decision === 'authorize');
  check('cap-undef ok', compute(baseDraw((p) => { delete p.mandate.max_amount; p.request.amount_minor = 99999; })).output_payload.decision === 'authorize');
  const capOk = (cap, ccy, amt) => compute(baseDraw((p) => { p.mandate.max_amount = cap; p.mandate.currency = ccy; p.request.currency = ccy; p.request.amount_minor = amt; p.extensions.total_budget_minor = null; }));
  check('cap USD whole', capOk('7', 'USD', 700).output_payload.decision === 'authorize' && codesOf(capOk('7', 'USD', 701)).join() === 'OVER_PER_PAYMENT_CAP');
  check('cap USD one frac', capOk('7.5', 'USD', 750).output_payload.decision === 'authorize' && codesOf(capOk('7.5', 'USD', 751)).join() === 'OVER_PER_PAYMENT_CAP');
  check('cap USD two frac', capOk('7.05', 'USD', 705).output_payload.decision === 'authorize' && codesOf(capOk('7.05', 'USD', 706)).join() === 'OVER_PER_PAYMENT_CAP');
  check('cap JPY', capOk('7', 'JPY', 7).output_payload.decision === 'authorize' && codesOf(capOk('7', 'JPY', 8)).join() === 'OVER_PER_PAYMENT_CAP');
  check('cap KWD', capOk('7.125', 'KWD', 7125).output_payload.decision === 'authorize' && codesOf(capOk('7.125', 'KWD', 7126)).join() === 'OVER_PER_PAYMENT_CAP');
  check('cap KWD whole', capOk('7', 'KWD', 7000).output_payload.decision === 'authorize' && codesOf(capOk('7', 'KWD', 7001)).join() === 'OVER_PER_PAYMENT_CAP');
  check('cap leading zeros', capOk('007', 'USD', 700).output_payload.decision === 'authorize');
  check('cap zero', codesOf(capOk('0', 'USD', 1)).join() === 'OVER_PER_PAYMENT_CAP');
  check('cap zero frac', codesOf(capOk('0.00', 'USD', 1)).join() === 'OVER_PER_PAYMENT_CAP');
  for (const bad of ['', '.5', '5.', '-5', '+5', ' 5', '5 ', '1e3', '1,5', '0x10', '5.5.5', 'abc', '5a', 'a5', '1.005', '١٢']) {
    check('cap bad ' + JSON.stringify(bad), codesOf(capOk(bad, 'USD', 1)).join() === 'MAX_AMOUNT_INVALID');
  }
  check('cap bad JPY frac', codesOf(capOk('7.0', 'JPY', 7)).join() === 'MAX_AMOUNT_INVALID');
  check('cap bad KWD frac', codesOf(capOk('7.1234', 'KWD', 7)).join() === 'MAX_AMOUNT_INVALID');
  check('cap nonstring', codesOf(capOk(250, 'USD', 1)).join() === 'MAX_AMOUNT_INVALID' && codesOf(capOk(true, 'USD', 1)).join() === 'MAX_AMOUNT_INVALID');
  // digit-length ceiling: 15 digits pass, 16 refused
  check('cap 15 digits', capOk('9999999999999', 'USD', 1).output_payload.decision === 'authorize' && capOk('999999999999999', 'JPY', 1).output_payload.decision === 'authorize');
  check('cap 16 digits', codesOf(capOk('99999999999999', 'USD', 1)).join() === 'MAX_AMOUNT_INVALID' && codesOf(capOk('9999999999999999', 'JPY', 1)).join() === 'MAX_AMOUNT_INVALID');
  check('cap 15 digit compare', codesOf(capOk('999999999999999', 'JPY', 1)).length === 0);
  // unknown exponent
  for (const ccy of ['XYZ', 'ABC', 'XXX', 'usd', 'USDX', 'US', '', 'U$D']) {
    const r = capOk('1', ccy, 1);
    const t = r.output_payload.reasons.map((x) => x.text);
    check('exp-unknown ' + ccy, codesOf(r).join() === 'CURRENCY_EXPONENT_UNKNOWN' && t[0] === 'the mandate currency ' + JSON.stringify(ccy) + ' has no known minor-unit exponent; the per-payment cap cannot be evaluated.');
  }
  const noCcy = compute(baseDraw((p) => { delete p.mandate.currency; delete p.request.currency; }));
  check('exp-undefined text', noCcy.output_payload.reasons.map((x) => x.text)[0] === 'the mandate currency null has no known minor-unit exponent; the per-payment cap cannot be evaluated.');
  const num = compute(baseDraw((p) => { p.mandate.currency = 840; p.request.currency = 840; }));
  check('exp-number', codesOf(num).join() === 'CURRENCY_EXPONENT_UNKNOWN');
  check('unknown ccy without cap ok', compute(baseDraw((p) => { p.mandate.currency = 'XYZ'; p.request.currency = 'XYZ'; delete p.mandate.max_amount; })).output_payload.decision === 'authorize');
  // table: every member, each exponent
  const T0 = ['BIF', 'CLP', 'DJF', 'GNF', 'ISK', 'JPY', 'KMF', 'KRW', 'PYG', 'RWF', 'UGX', 'UYI', 'VND', 'VUV', 'XAF', 'XOF', 'XPF'];
  const T3 = ['BHD', 'IQD', 'JOD', 'KWD', 'LYD', 'OMR', 'TND'];
  const T2 = ['AED', 'AFN', 'ALL', 'AMD', 'ANG', 'AOA', 'ARS', 'AUD', 'AWG', 'AZN', 'BAM', 'BBD', 'BDT', 'BGN', 'BMD', 'BND', 'BOB', 'BRL', 'BSD', 'BTN', 'BWP', 'BYN', 'BZD', 'CAD', 'CDF', 'CHF', 'CNY', 'COP', 'CRC', 'CUP', 'CVE', 'CZK', 'DKK', 'DOP', 'DZD', 'EGP', 'ERN', 'ETB', 'EUR', 'FJD', 'FKP', 'GBP', 'GEL', 'GHS', 'GIP', 'GMD', 'GTQ', 'GYD', 'HKD', 'HNL', 'HRK', 'HTG', 'HUF', 'IDR', 'ILS', 'INR', 'JMD', 'KES', 'KGS', 'KHR', 'KYD', 'KZT', 'LAK', 'LBP', 'LKR', 'LRD', 'LSL', 'MAD', 'MDL', 'MGA', 'MKD', 'MMK', 'MNT', 'MOP', 'MRU', 'MUR', 'MVR', 'MWK', 'MXN', 'MYR', 'MZN', 'NAD', 'NGN', 'NIO', 'NOK', 'NPR', 'NZD', 'PAB', 'PEN', 'PGK', 'PHP', 'PKR', 'PLN', 'PRB', 'QAR', 'RON', 'RSD', 'RUB', 'SAR', 'SBD', 'SCR', 'SDG', 'SEK', 'SGD', 'SHP', 'SLE', 'SOS', 'SRD', 'SSP', 'STN', 'SVC', 'SYP', 'SZL', 'THB', 'TJS', 'TMT', 'TOP', 'TRY', 'TTD', 'TWD', 'TZS', 'UAH', 'USD', 'UYU', 'UZS', 'VES', 'WST', 'XCD', 'YER', 'ZAR', 'ZMW', 'ZWL'];
  /** @type {Array<[string[], number]>} */
  const tables = [[T0, 0], [T2, 2], [T3, 3]];
  for (const [list, exp] of tables) {
    for (const ccy of list) {
      const good = '5' + (exp ? '.' + '0'.repeat(exp) : '');
      const over = '5.' + '0'.repeat(exp + 1);
      const r1 = capOk(good, ccy, 5 * Math.pow(10, exp));
      const r2 = capOk(good, ccy, 5 * Math.pow(10, exp) + 1);
      const r3 = capOk(over, ccy, 1);
      check('table ' + ccy, r1.output_payload.decision === 'authorize' && codesOf(r2).join() === 'OVER_PER_PAYMENT_CAP' && codesOf(r3).join() === 'MAX_AMOUNT_INVALID');
    }
  }

  // rule 9 budget boundary and default spent
  check('budget-eq ok', compute(baseDraw((p) => { p.extensions.spent_minor = 95000; })).output_payload.decision === 'authorize');
  expectReject(check, 'budget-plus1', baseDraw((p) => { p.extensions.spent_minor = 95001; }), ['OVER_BUDGET'], [TEXT.OVER_BUDGET]);
  check('budget-zero-spent ok', compute(baseDraw((p) => { p.extensions.total_budget_minor = 5000; delete p.extensions.spent_minor; })).output_payload.decision === 'authorize');
  expectReject(check, 'budget-nospent-over', baseDraw((p) => { p.extensions.total_budget_minor = 4999; delete p.extensions.spent_minor; }), ['OVER_BUDGET'], [TEXT.OVER_BUDGET]);
  expectReject(check, 'budget-zero', baseDraw((p) => { p.extensions.total_budget_minor = 0; }), ['OVER_BUDGET'], [TEXT.OVER_BUDGET]);
  check('budget-null no rule', compute(baseDraw((p) => { p.extensions.total_budget_minor = null; p.extensions.spent_minor = 9999999; })).output_payload.decision === 'authorize');
  check('budget-null remaining null', compute(baseDraw((p) => { p.extensions.total_budget_minor = null; })).output_payload.remaining_budget_minor === null);
  check('budget-absent remaining null', compute(baseDraw((p) => { delete p.extensions.total_budget_minor; })).output_payload.remaining_budget_minor === null);
  check('remaining nospent', compute(baseDraw((p) => { delete p.extensions.spent_minor; })).output_payload.remaining_budget_minor === 95000);
  check('remaining spent', compute(baseDraw((p) => { p.extensions.spent_minor = 1234; })).output_payload.remaining_budget_minor === 93766);
  check('remaining exact zero', compute(baseDraw((p) => { p.extensions.spent_minor = 95000; })).output_payload.remaining_budget_minor === 0);
  check('remaining spent-null', compute(baseDraw((p) => { p.extensions.spent_minor = null; })).output_payload.remaining_budget_minor === 95000);

  return finish('P6 ten-rule walk: every reject path, boundary, order, text and the minor-unit table', st);
}

// P7: early refusals, extension validation, ttl clipping
function checkRefusalPaths() {
  const { st, check } = makeChecker();
  const one = (label, pp, code, text) => {
    let r;
    try { r = compute(pp); } catch (e) { check(label + ' threw', false); return; }
    const op = r.output_payload;
    check(label + ' code', op.decision === 'reject' && codesOf(r).join() === code && op.primary_reason === code);
    check(label + ' text', op.reasons.length === 1 && op.reasons[0].text === text && op.domain_errors[0].text === text);
    check(label + ' flag', JSON.stringify(r.compliance_flags) === '["AUTHORIZATION_REFUSED"]');
    check(label + ' shape', op.authorization === null && op.remaining_budget_minor === null && op.mode === 'authorize' && op.scope_note === SCOPE_NOTE_EXPECTED);
  };
  const TS = (f) => `${f} must be a UTC timestamp formatted YYYY-MM-DDTHH:MM:SS and ending in Z.`;
  one('asof-bad', baseDraw((p) => { p.as_of = 'x'; p.mandate = null; p.request = null; p.ttl_seconds = 'x'; }), 'TIMESTAMP_INVALID', TS('as_of'));
  one('asof-missing', baseDraw((p) => { delete p.as_of; }), 'TIMESTAMP_INVALID', TS('as_of'));
  one('mandate-null', baseDraw((p) => { p.mandate = null; p.request = null; }), 'REFUSED_BAD_MANDATE', 'mandate must be an object with the mandate fields.');
  one('mandate-array', baseDraw((p) => { p.mandate = []; }), 'REFUSED_BAD_MANDATE', 'mandate must be an object with the mandate fields.');
  one('mandate-string', baseDraw((p) => { p.mandate = 'x'; }), 'REFUSED_BAD_MANDATE', 'mandate must be an object with the mandate fields.');
  one('mandate-missing', baseDraw((p) => { delete p.mandate; }), 'REFUSED_BAD_MANDATE', 'mandate must be an object with the mandate fields.');
  one('request-null', baseDraw((p) => { p.request = null; p.extensions = []; }), 'REFUSED_BAD_REQUEST', 'request must be an object with the proposed payment fields.');
  one('request-array', baseDraw((p) => { p.request = []; }), 'REFUSED_BAD_REQUEST', 'request must be an object with the proposed payment fields.');
  one('request-string', baseDraw((p) => { p.request = 'x'; }), 'REFUSED_BAD_REQUEST', 'request must be an object with the proposed payment fields.');
  one('request-missing', baseDraw((p) => { delete p.request; }), 'REFUSED_BAD_REQUEST', 'request must be an object with the proposed payment fields.');
  one('ext-array', baseDraw((p) => { p.extensions = []; p.mandate.issued_at = 'bad'; }), 'EXTENSIONS_INVALID', 'extensions must be an object.');
  one('ext-string', baseDraw((p) => { p.extensions = 'x'; }), 'EXTENSIONS_INVALID', 'extensions must be an object.');
  one('ext-number', baseDraw((p) => { p.extensions = 5; }), 'EXTENSIONS_INVALID', 'extensions must be an object.');
  one('ext-revoked', baseDraw((p) => { p.extensions.revoked_at = 'yesterday'; p.extensions.total_budget_minor = 'x'; }), 'EXTENSIONS_INVALID', 'extensions.revoked_at must be null or a UTC timestamp formatted YYYY-MM-DDTHH:MM:SS and ending in Z.');
  one('ext-revoked-tz', baseDraw((p) => { p.extensions.revoked_at = '2026-10-10T12:00:00+00:00'; }), 'EXTENSIONS_INVALID', 'extensions.revoked_at must be null or a UTC timestamp formatted YYYY-MM-DDTHH:MM:SS and ending in Z.');
  for (const v of ['x', -1, 1.5, true, [], {}]) {
    one('ext-total ' + JSON.stringify(v), baseDraw((p) => { p.extensions.total_budget_minor = v; p.extensions.spent_minor = 'y'; }), 'EXTENSIONS_INVALID', 'extensions.total_budget_minor has the wrong type.');
    one('ext-spent ' + JSON.stringify(v), baseDraw((p) => { p.extensions.spent_minor = v; p.extensions.allowed_rails = 'y'; }), 'EXTENSIONS_INVALID', 'extensions.spent_minor has the wrong type.');
  }
  for (const v of ['x', 5, {}, [1], ['a', 2], [null]]) {
    one('ext-rails ' + JSON.stringify(v), baseDraw((p) => { p.extensions.allowed_rails = v; p.extensions.verified_payees = 'y'; }), 'EXTENSIONS_INVALID', 'extensions.allowed_rails has the wrong type.');
    one('ext-payees ' + JSON.stringify(v), baseDraw((p) => { p.extensions.verified_payees = v; }), 'EXTENSIONS_INVALID', 'extensions.verified_payees has the wrong type.');
  }
  check('ext-total zero ok', compute(baseDraw((p) => { p.extensions.total_budget_minor = 100000; p.extensions.spent_minor = 0; })).output_payload.decision === 'authorize');
  check('ext-total absent ok', compute(baseDraw((p) => { delete p.extensions.total_budget_minor; delete p.extensions.spent_minor; })).output_payload.decision === 'authorize');
  check('ext-spent zero standalone ok', compute(baseDraw((p) => { delete p.extensions.total_budget_minor; p.extensions.spent_minor = 0; })).output_payload.decision === 'authorize');
  one('issued-bad', baseDraw((p) => { p.mandate.issued_at = 'nope'; p.mandate.expires_at = 'nope'; p.ttl_seconds = 'x'; }), 'TIMESTAMP_INVALID', TS('mandate.issued_at'));
  one('issued-nonstring', baseDraw((p) => { p.mandate.issued_at = 5; }), 'TIMESTAMP_INVALID', TS('mandate.issued_at'));
  one('expires-bad', baseDraw((p) => { p.mandate.expires_at = 'nope'; p.ttl_seconds = 'x'; }), 'TIMESTAMP_INVALID', TS('mandate.expires_at'));
  one('expires-nonstring', baseDraw((p) => { p.mandate.expires_at = 0; }), 'TIMESTAMP_INVALID', TS('mandate.expires_at'));
  const ttlText = 'ttl_seconds must be an integer; the window is 1 to 900 seconds, clipped to the mandate expiry.';
  for (const v of [1.5, '60', null, NaN, Infinity, true, []]) {
    one('ttl ' + String(v), baseDraw((p) => { p.ttl_seconds = v; p.request.amount_minor = 0; }), 'TTL_INVALID', ttlText);
  }
  one('ttl-missing', baseDraw((p) => { delete p.ttl_seconds; }), 'TTL_INVALID', ttlText);

  // ttl clipping: window = clamp(ttl, 1, 900), then the mandate expiry caps it
  const win = (ttl, expires) => compute(baseDraw((p) => { p.ttl_seconds = ttl; p.mandate.expires_at = expires; })).output_payload.authorization.not_after;
  check('ttl 1', win(1, null) === '2026-10-10T12:00:01Z');
  check('ttl 0 -> 1', win(0, null) === '2026-10-10T12:00:01Z');
  check('ttl neg -> 1', win(-50, null) === '2026-10-10T12:00:01Z');
  check('ttl 2', win(2, null) === '2026-10-10T12:00:02Z');
  check('ttl 899', win(899, null) === '2026-10-10T12:14:59Z');
  check('ttl 900', win(900, null) === '2026-10-10T12:15:00Z');
  check('ttl 901 -> 900', win(901, null) === '2026-10-10T12:15:00Z');
  check('ttl huge -> 900', win(1000000, null) === '2026-10-10T12:15:00Z');
  check('ttl 60', win(60, null) === '2026-10-10T12:01:00Z');
  check('ttl 3599-clip', win(900, '2026-10-10T12:05:00Z') === '2026-10-10T12:05:00Z');
  check('expiry just before window', win(900, '2026-10-10T12:14:59Z') === '2026-10-10T12:14:59Z');
  check('expiry just after window', win(900, '2026-10-10T12:15:01Z') === '2026-10-10T12:15:00Z');
  check('expiry equal window', win(300, '2026-10-10T12:05:00Z') === '2026-10-10T12:05:00Z');
  check('expiry one second ahead', win(300, '2026-10-10T12:00:01Z') === '2026-10-10T12:00:01Z');
  check('expiry far ahead', win(300, '2030-01-01T00:00:00Z') === '2026-10-10T12:05:00Z');

  // unknown mode and non-object inputs
  const um = (pp, modeOut) => {
    const r = compute(pp);
    const op = r.output_payload;
    check('um ' + String(modeOut), op.mode === modeOut && op.error === 'unknown_mode' && op.detail === "mode must be 'authorize' or 'verify_commit'."
      && JSON.stringify(op.domain_errors) === JSON.stringify([{ code: 'unknown_mode', text: "mode must be 'authorize' or 'verify_commit'." }])
      && JSON.stringify(r.compliance_flags) === '["ART703_INPUT_REFUSED"]');
  };
  um({ mode: 'spend' }, 'spend');
  um({ mode: '' }, '');
  um({ mode: null }, null);
  um({}, null);
  um(undefined, null);
  um(null, null);
  um('authorize', null);
  um(5, null);
  um([], null);
  um({ mode: 'Authorize' }, 'Authorize');
  um({ mode: 0 }, 0);

  // meta and buildArtifact surface
  check('meta', meta.tool_id === 'art-703-mandate-authorization-gate' && meta.tool_version === '1.0.0' && meta.mcp_name === 'authorize_payment_against_mandate' && meta.mandate_type === 'payment_mandate' && meta.gpu === false);
  return finish('P7 early refusals, extension validation, ttl clipping, unknown mode, meta', st);
}

// P8: integer calendar arithmetic against Date: parse validity and not_after rendering
async function checkCalendar() {
  const { st, check } = makeChecker();
  const run = (asOf, ttl) => compute({
    mode: 'authorize', as_of: asOf, ttl_seconds: ttl,
    mandate: { currency: 'USD' },
    extensions: { allowed_rails: ['r'] },
    request: { amount_minor: 1, currency: 'USD', rail: 'r' },
  });
  // validity: every month length, leap and common, both sides
  const dimOf = (y, mo) => new Date(Date.UTC(y, mo, 0)).getUTCDate();
  for (const y of [1600, 1900, 1999, 2000, 2023, 2024, 2100, 2400]) {
    for (let mo = 1; mo <= 12; mo++) {
      const dim = dimOf(y, mo);
      const mk = (d) => `${String(y).padStart(4, '0')}-${String(mo).padStart(2, '0')}-${String(d).padStart(2, '0')}T00:00:00Z`;
      check(`valid ${mk(dim)}`, run(mk(dim), 5).output_payload.decision === 'authorize');
      check(`valid first ${mk(1)}`, run(mk(1), 5).output_payload.decision === 'authorize');
      const rr = run(mk(dim + 1), 5);
      check(`invalid ${mk(dim + 1)}`, codesOf(rr).join() === 'TIMESTAMP_INVALID');
      check(`invalid day0 ${y}-${mo}`, codesOf(run(mk(0), 5)).join() === 'TIMESTAMP_INVALID');
    }
  }
  for (const bad of ['2024-00-10T00:00:00Z', '2024-13-10T00:00:00Z', '2024-01-32T00:00:00Z', '2024-12-32T00:00:00Z',
    '2024-01-01T24:00:00Z', '2024-01-01T00:60:00Z', '2024-01-01T00:00:60Z', '2024-01-01T23:59:60Z', '2024-01-01T25:00:00Z',
    '2024-01-01T00:99:00Z', '2024-01-01T00:00:99Z', '2024-01-01t00:00:00Z', '2024-01-01T00:00:00z', '2024-01-01T00:00:00.000Z',
    '2024-01-01T00:00:00', '2024-01-01T00:00Z', '2024-01-01 00:00:00Z', ' 2024-01-01T00:00:00Z', '2024-01-01T00:00:00Z ',
    '2024-01-01T00:00:00Zx', 'x2024-01-01T00:00:00Z', '24-01-01T00:00:00Z', '10000-01-01T00:00:00Z', '2024-1-01T00:00:00Z',
    '2024-01-1T00:00:00Z', '2024-01-01T0:00:00Z', '2024-01-01T00:0:00Z', '2024-01-01T00:00:0Z', '2024-01-01T00:00:00+00:00',
    '2024/01/01T00:00:00Z', '', 'Z']) {
    check('bad ' + bad, codesOf(run(bad, 5)).join() === 'TIMESTAMP_INVALID');
  }
  check('bad nonstring', codesOf(run(20240101, 5)).join() === 'TIMESTAMP_INVALID' && codesOf(run(null, 5)).join() === 'TIMESTAMP_INVALID');
  for (const ok of ['2024-01-01T23:59:59Z', '2024-12-31T23:59:59Z', '2024-01-01T00:00:00Z', '2024-02-29T12:30:45Z', '0001-01-01T00:00:00Z', '9999-12-31T23:59:59Z']) {
    check('ok ' + ok, run(ok, 5).output_payload.decision === 'authorize');
  }
  // rendering: not_after across every boundary, plus a seeded sweep
  const render = (E, ttl) => {
    const r = run(fmtEpoch(E), ttl);
    return r.output_payload.authorization ? r.output_payload.authorization.not_after : null;
  };
  const edges = [];
  for (const y of [1600, 1899, 1900, 1969, 1970, 1999, 2000, 2023, 2024, 2100, 2399, 2400, 2999]) {
    for (let mo = 1; mo <= 12; mo++) {
      const nextMonthStart = Date.UTC(y, mo, 1) / 1000;
      edges.push(nextMonthStart - 1, nextMonthStart, nextMonthStart - 86400, nextMonthStart - 86400 - 1);
      edges.push(Date.UTC(y, mo - 1, 1) / 1000);
    }
  }
  edges.push(-1, 0, 1, 59, 60, 3599, 3600, 86399, 86400, -86400, -86401, -2208988800, 253402300799 - 900);
  for (const E of edges) {
    for (const ttl of [1, 2, 59, 60, 61, 900]) {
      const want = fmtEpoch(E + ttl);
      const got = render(E, ttl);
      check(`render ${fmtEpoch(E)}+${ttl}`, got === want);
    }
  }
  const rng = mulberry32(703008);
  for (let i = 0; i < 400; i++) {
    const E = Math.floor(rng() * 253402300799);
    const ttl = 1 + Math.floor(rng() * 900);
    check(`sweep ${E}+${ttl}`, render(E, ttl) === fmtEpoch(E + ttl));
  }
  // not_before echoes as_of; epoch-ordering across years/months/days/hours/minutes/seconds
  const ord = [
    ['2024-02-29T00:00:00Z', '2024-03-01T00:00:00Z'], ['2023-12-31T23:59:59Z', '2024-01-01T00:00:00Z'],
    ['2024-01-01T00:00:00Z', '2024-01-01T00:00:01Z'], ['2024-01-01T00:00:59Z', '2024-01-01T00:01:00Z'],
    ['2024-01-01T00:59:00Z', '2024-01-01T01:00:00Z'], ['2024-01-01T23:00:00Z', '2024-01-02T00:00:00Z'],
    ['2024-01-31T00:00:00Z', '2024-02-01T00:00:00Z'], ['2023-02-28T00:00:00Z', '2023-03-01T00:00:00Z'],
    ['1999-12-31T00:00:00Z', '2000-01-01T00:00:00Z'], ['2000-02-29T00:00:00Z', '2000-03-01T00:00:00Z'],
    ['1900-02-28T00:00:00Z', '1900-03-01T00:00:00Z'], ['2100-02-28T00:00:00Z', '2100-03-01T00:00:00Z'],
    ['2024-04-30T00:00:00Z', '2024-05-01T00:00:00Z'], ['2024-12-31T00:00:00Z', '2025-01-01T00:00:00Z'],
  ];
  for (const [lo, hi] of ord) {
    // mandate window [lo, hi): lo authorizes, hi (== expiry) is expired, one second before hi passes
    const mk = (asOf) => compute({ mode: 'authorize', as_of: asOf, ttl_seconds: 5, mandate: { currency: 'USD', issued_at: lo, expires_at: hi }, extensions: { allowed_rails: ['r'] }, request: { amount_minor: 1, currency: 'USD', rail: 'r' } });
    check('window lo ' + lo, mk(lo).output_payload.decision === 'authorize');
    check('window hi ' + hi, codesOf(mk(hi)).join() === 'EXPIRED');
    const before = fmtEpoch(Date.parse(hi) / 1000 - 1);
    check('window hi-1 ' + before, mk(before).output_payload.decision === 'authorize');
    const pre = fmtEpoch(Date.parse(lo) / 1000 - 1);
    check('window lo-1 ' + pre, codesOf(mk(pre)).join() === 'NOT_YET_VALID');
  }
  return finish('P8 integer calendar arithmetic matches Date across leap, month, era and epoch edges', st);
}

// P9: canonical digests match an independent reference; verify_commit reasons, order and window
function checkDigestsAndVerify() {
  const { st, check } = makeChecker();
  const rng = mulberry32(703009);
  const requests = [
    { payer_ref: 'a', payee_ref: 'b', amount_minor: 5, currency: 'USD', rail: 'r' },
    { z: 1, a: [3, 1, 2], m: { y: null, b: true, a: false }, amount_minor: 7, currency: 'USD', rail: 'r' },
    { amount_minor: 9, currency: 'USD', rail: 'r', nested: [{ b: 1, a: [{ d: 'x', c: 'y' }] }, [2, { q: 1, p: 2 }]], '10': 'ten', '9': 'nine', 'B': 'upper', 'a': 'lower' },
    { amount_minor: 3, currency: 'USD', rail: 'r', text: 'é€中🌍 "quoted" \\ back\nline\ttab \u0001 ctrl', empty: '', emptyObj: {}, emptyArr: [], f: 1.5, neg: -3, zero: 0, big: 9007199254740991 },
    { amount_minor: 4, currency: 'USD', rail: 'r', k1: 'a', k2: 'b', k3: 'c', k4: 'd', k5: 'e', k6: 'f', k7: 'g', k8: 'h', k9: 'i', k10: 'j', k11: 'k' },
  ];
  for (let i = 0; i < requests.length; i++) {
    const req = requests[i];
    const pp = baseDraw((p) => {
      p.request = clone(req);
      p.mandate.currency = 'USD';
      p.extensions.total_budget_minor = null;
      p.mandate.max_amount = null;
      p.mandate.payee_ref = req.payee_ref || null;
      p.mandate.payer_ref = req.payer_ref || null;
      p.extensions.verified_payees = null;
      p.extensions.allowed_rails = ['r'];
    });
    // for requests without payer/payee, the mandate carries none, so the rule is not triggered
    pp.mandate.payee_ref = req.payee_ref || '';
    pp.mandate.payer_ref = req.payer_ref || '';
    const r = compute(pp);
    const a = r.output_payload.authorization;
    check('digest request ' + i, !!a && a.request_digest === refDigest(pp.request));
    if (a) {
      check('digest mandate ' + i, a.mandate_digest === refDigest({ mandate: pp.mandate, extensions: pp.extensions }));
      check('digest id ' + i, a.authorization_id === refDigest({ operation: 'pay', request_digest: a.request_digest, mandate_digest: a.mandate_digest, not_before: a.not_before, not_after: a.not_after }));
      check('digest hex 64 ' + i, /^[0-9a-f]{64}$/.test(a.request_digest) && /^[0-9a-f]{64}$/.test(a.mandate_digest) && /^[0-9a-f]{64}$/.test(a.authorization_id));
      const vc = compute({ mode: 'verify_commit', as_of: a.not_before, authorization: a, request: clone(req) });
      check('verify ok ' + i, vc.output_payload.decision === 'commit_ok' && vc.output_payload.reasons.length === 0);
    }
  }
  // mandate digest depends on extensions and mandate both, and on nested array order
  const m1 = compute(baseDraw()).output_payload.authorization;
  const m2 = compute(baseDraw((p) => { p.extensions.allowed_rails = ['rail-a', 'rail-z']; })).output_payload.authorization;
  const m3 = compute(baseDraw((p) => { p.mandate.purpose = 'q'; })).output_payload.authorization;
  check('mandate digest sees extensions', m1.mandate_digest !== m2.mandate_digest && m1.authorization_id !== m2.authorization_id);
  check('mandate digest sees mandate', m1.mandate_digest !== m3.mandate_digest);
  check('request digest same across mandate change', m1.request_digest === m3.request_digest);
  const o1 = compute(baseDraw((p) => { p.request.list = [1, 2]; })).output_payload.authorization;
  const o2 = compute(baseDraw((p) => { p.request.list = [2, 1]; })).output_payload.authorization;
  check('array order matters', o1.request_digest !== o2.request_digest && o1.request_digest === refDigest(baseDraw((p) => { p.request.list = [1, 2]; }).request));
  // authorization_id sees every window field
  const w1 = compute(baseDraw((p) => { p.ttl_seconds = 10; })).output_payload.authorization;
  const w2 = compute(baseDraw((p) => { p.ttl_seconds = 11; })).output_payload.authorization;
  check('id sees not_after', w1.authorization_id !== w2.authorization_id);

  // I-JSON guard: non-finite and unsafe integers refuse to canonicalize (throw), nested too
  const throws = (pp) => { try { compute(pp); return null; } catch (e) { return String(e.message); } };
  const t1 = throws(baseDraw((p) => { p.request.extra = Infinity; }));
  check('guard infinity', !!t1 && t1.startsWith('Non-finite number (Infinity) is not valid I-JSON; cannot canonicalize for hashing.'));
  const t2 = throws(baseDraw((p) => { p.request.extra = [1, { deep: -Infinity }]; }));
  check('guard nested -infinity', !!t2 && t2.startsWith('Non-finite number (-Infinity) is not valid I-JSON'));
  const t3 = throws(baseDraw((p) => { p.request.extra = NaN; }));
  check('guard nan', !!t3 && t3.startsWith('Non-finite number (NaN) is not valid I-JSON'));
  const t4 = throws(baseDraw((p) => { p.request.extra = 9007199254740992; }));
  check('guard unsafe int', !!t4 && t4.startsWith('Integer 9007199254740992 exceeds 2^53 and is not safe I-JSON; pass it as a string.'));
  const t5 = throws(baseDraw((p) => { p.mandate.extra = { arr: [1e300 * 1e300] }; }));
  check('guard mandate side', !!t5 && t5.startsWith('Non-finite number'));
  const t6 = throws(baseDraw((p) => { p.extensions.extra = 1e21; }));
  check('guard ext unsafe', !!t6 && t6.startsWith('Integer 1e+21 exceeds 2^53'));
  check('guard allows safe edge', throws(baseDraw((p) => { p.request.extra = 9007199254740991; })) === null);
  check('guard allows negative safe edge', throws(baseDraw((p) => { p.request.extra = -9007199254740991; })) === null);
  check('guard allows float', throws(baseDraw((p) => { p.request.extra = 1.5; })) === null);
  check('guard allows null/str/bool', throws(baseDraw((p) => { p.request.extra = [null, 'x', true, false, {}]; })) === null);
  const t7 = throws(baseDraw((p) => { p.request.extra = -9007199254740992; }));
  check('guard unsafe negative', !!t7 && t7.startsWith('Integer -9007199254740992 exceeds 2^53'));

  // verify_commit
  const auth = compute(baseDraw()).output_payload.authorization;
  const req = baseDraw().request;
  const vc = (over, asOf) => compute({ mode: 'verify_commit', as_of: asOf === undefined ? auth.not_before : asOf, authorization: { ...auth, ...over }, request: req });
  const vcr = (r, codes, label) => {
    const op = r.output_payload;
    check(label + ' codes ' + JSON.stringify(codesOf(r)), JSON.stringify(codesOf(r)) === JSON.stringify(codes));
    check(label + ' decision', op.decision === (codes.length ? 'reject' : 'commit_ok') && op.mode === 'verify_commit');
    check(label + ' dom', JSON.stringify(op.domain_errors) === JSON.stringify(op.reasons));
    check(label + ' flags', JSON.stringify(r.compliance_flags) === (codes.length ? '["COMMIT_REJECTED"]' : '["COMMIT_VERIFIED"]'));
  };
  const rid = (o) => refDigest({ operation: o.operation, request_digest: o.request_digest, mandate_digest: o.mandate_digest, not_before: o.not_before, not_after: o.not_after });
  const T = {
    AUTHORIZATION_ID_MISMATCH: 'the authorization id does not match a recomputation from the presented authorization fields.',
    DIGEST_MISMATCH: 'the committed request differs from the authorized request.',
    OPERATION_MISMATCH: "the authorization operation is not 'pay'.",
    NOT_YET_VALID: 'as_of is before the authorization window opens.',
    AUTHORIZATION_EXPIRED: 'as_of is at or after the authorization window closes.',
  };
  const texts = (r) => r.output_payload.reasons.map((x) => x.text);
  vcr(vc({}), [], 'vc-ok');
  check('vc-ok id', vc({}).output_payload.authorization_id === auth.authorization_id);
  // window boundaries
  vcr(vc({}, auth.not_after), ['AUTHORIZATION_EXPIRED'], 'vc-at-close');
  check('vc-at-close text', texts(vc({}, auth.not_after))[0] === T.AUTHORIZATION_EXPIRED);
  vcr(vc({}, fmtEpoch(Date.parse(auth.not_after) / 1000 - 1)), [], 'vc-before-close');
  vcr(vc({}, fmtEpoch(Date.parse(auth.not_after) / 1000 + 1)), ['AUTHORIZATION_EXPIRED'], 'vc-after-close');
  vcr(vc({}, fmtEpoch(Date.parse(auth.not_before) / 1000 - 1)), ['NOT_YET_VALID'], 'vc-before-open');
  check('vc-before-open text', texts(vc({}, fmtEpoch(Date.parse(auth.not_before) / 1000 - 1)))[0] === T.NOT_YET_VALID);
  vcr(vc({}, fmtEpoch(Date.parse(auth.not_before) / 1000 + 1)), [], 'vc-after-open');
  // id mismatch variants
  const bad = (over, label, codes) => {
    const r = vc(over);
    vcr(r, codes, label);
    return r;
  };
  const r1 = bad({ authorization_id: 'f'.repeat(64) }, 'vc-badid', ['AUTHORIZATION_ID_MISMATCH']);
  check('vc-badid text/echo', texts(r1)[0] === T.AUTHORIZATION_ID_MISMATCH && r1.output_payload.authorization_id === 'f'.repeat(64));
  bad({ authorization_id: undefined }, 'vc-noid', ['AUTHORIZATION_ID_MISMATCH']);
  check('vc-noid echo null', vc({ authorization_id: undefined }).output_payload.authorization_id === null);
  check('vc-numid echo null', vc({ authorization_id: 5 }).output_payload.authorization_id === null);
  bad({ operation: 5 }, 'vc-op-nonstring', ['AUTHORIZATION_ID_MISMATCH', 'OPERATION_MISMATCH']);
  bad({ request_digest: 5 }, 'vc-rd-nonstring', ['AUTHORIZATION_ID_MISMATCH', 'OPERATION_MISMATCH'].slice(0, 1));
  bad({ mandate_digest: null }, 'vc-md-null', ['AUTHORIZATION_ID_MISMATCH']);
  bad({ mandate_digest: undefined }, 'vc-md-undef', ['AUTHORIZATION_ID_MISMATCH']);
  // operation mismatch with a consistent id
  const refund = { ...auth, operation: 'refund' };
  refund.authorization_id = rid(refund);
  const rr = compute({ mode: 'verify_commit', as_of: auth.not_before, authorization: refund, request: req });
  vcr(rr, ['OPERATION_MISMATCH'], 'vc-refund');
  check('vc-refund text', texts(rr)[0] === T.OPERATION_MISMATCH);
  // digest mismatch with a consistent id
  const forged = { ...auth, request_digest: '0'.repeat(64) };
  forged.authorization_id = rid(forged);
  const fr = compute({ mode: 'verify_commit', as_of: auth.not_before, authorization: forged, request: req });
  vcr(fr, ['DIGEST_MISMATCH'], 'vc-forged-digest');
  check('vc-forged text', texts(fr)[0] === T.DIGEST_MISMATCH);
  // everything wrong at once, in order
  const worst = { ...auth, request_digest: '0'.repeat(64), operation: 'refund' };
  const wr = compute({ mode: 'verify_commit', as_of: fmtEpoch(Date.parse(auth.not_before) / 1000 - 1), authorization: worst, request: req });
  vcr(wr, ['AUTHORIZATION_ID_MISMATCH', 'DIGEST_MISMATCH', 'OPERATION_MISMATCH', 'NOT_YET_VALID'], 'vc-worst-early');
  check('vc-worst texts', JSON.stringify(texts(wr)) === JSON.stringify([T.AUTHORIZATION_ID_MISMATCH, T.DIGEST_MISMATCH, T.OPERATION_MISMATCH, T.NOT_YET_VALID]));
  const wl = compute({ mode: 'verify_commit', as_of: auth.not_after, authorization: worst, request: req });
  vcr(wl, ['AUTHORIZATION_ID_MISMATCH', 'DIGEST_MISMATCH', 'OPERATION_MISMATCH', 'AUTHORIZATION_EXPIRED'], 'vc-worst-late');
  // request tampered
  vcr(compute({ mode: 'verify_commit', as_of: auth.not_before, authorization: auth, request: { ...req, amount_minor: 5001 } }), ['DIGEST_MISMATCH'], 'vc-tamper');
  // key order of the committed request does not matter
  const reordered = {}; for (const k of Object.keys(req).reverse()) reordered[k] = req[k];
  vcr(compute({ mode: 'verify_commit', as_of: auth.not_before, authorization: auth, request: reordered }), [], 'vc-reordered');
  // early refusals
  const TS2 = (f) => `${f} must be a UTC timestamp formatted YYYY-MM-DDTHH:MM:SS and ending in Z.`;
  const early = (label, pp, code, text, idOut) => {
    const r = compute(pp);
    vcr(r, [code], label);
    check(label + ' text', texts(r)[0] === text && r.output_payload.reasons.length === 1);
    check(label + ' echo', r.output_payload.authorization_id === idOut && Object.keys(r.output_payload).sort().join() === 'authorization_id,decision,domain_errors,mode,reasons');
  };
  early('vc-asof-bad', { mode: 'verify_commit', as_of: 'x', authorization: auth, request: req }, 'TIMESTAMP_INVALID', TS2('as_of'), null);
  early('vc-asof-missing', { mode: 'verify_commit', authorization: auth, request: req }, 'TIMESTAMP_INVALID', TS2('as_of'), null);
  early('vc-auth-null', { mode: 'verify_commit', as_of: auth.not_before, authorization: null, request: req }, 'REFUSED_BAD_AUTHORIZATION', 'authorization must be the object this node issued on authorize.', null);
  early('vc-auth-array', { mode: 'verify_commit', as_of: auth.not_before, authorization: [], request: req }, 'REFUSED_BAD_AUTHORIZATION', 'authorization must be the object this node issued on authorize.', null);
  early('vc-auth-string', { mode: 'verify_commit', as_of: auth.not_before, authorization: 'x', request: req }, 'REFUSED_BAD_AUTHORIZATION', 'authorization must be the object this node issued on authorize.', null);
  early('vc-auth-missing', { mode: 'verify_commit', as_of: auth.not_before, request: req }, 'REFUSED_BAD_AUTHORIZATION', 'authorization must be the object this node issued on authorize.', null);
  for (const badReq of [null, [], 'x', undefined]) {
    early('vc-req ' + JSON.stringify(badReq), { mode: 'verify_commit', as_of: auth.not_before, authorization: auth, request: badReq }, 'REFUSED_BAD_REQUEST', 'request must be the object being committed.', auth.authorization_id);
  }
  early('vc-nb-bad', { mode: 'verify_commit', as_of: auth.not_before, authorization: { ...auth, not_before: 'x' }, request: req }, 'TIMESTAMP_INVALID', 'authorization.not_before and authorization.not_after must be UTC timestamps formatted YYYY-MM-DDTHH:MM:SS and ending in Z.', auth.authorization_id);
  early('vc-na-bad', { mode: 'verify_commit', as_of: auth.not_before, authorization: { ...auth, not_after: 5 }, request: req }, 'TIMESTAMP_INVALID', 'authorization.not_before and authorization.not_after must be UTC timestamps formatted YYYY-MM-DDTHH:MM:SS and ending in Z.', auth.authorization_id);
  early('vc-na-missing', { mode: 'verify_commit', as_of: auth.not_before, authorization: { ...auth, not_after: undefined }, request: req }, 'TIMESTAMP_INVALID', 'authorization.not_before and authorization.not_after must be UTC timestamps formatted YYYY-MM-DDTHH:MM:SS and ending in Z.', auth.authorization_id);
  early('vc-nonstring-id', { mode: 'verify_commit', as_of: auth.not_before, authorization: { ...auth, not_before: undefined, authorization_id: 12 }, request: req }, 'TIMESTAMP_INVALID', 'authorization.not_before and authorization.not_after must be UTC timestamps formatted YYYY-MM-DDTHH:MM:SS and ending in Z.', null);

  // random tamper: any single field flip is always rejected, honest presentation always commits
  for (let i = 0; i < 40; i++) {
    const pp = authorizingDraw(rng);
    const iss = compute(pp).output_payload.authorization;
    const honest = compute({ mode: 'verify_commit', as_of: iss.not_before, authorization: iss, request: pp.request });
    check('rand honest ' + i, honest.output_payload.decision === 'commit_ok');
    for (const f of ['authorization_id', 'request_digest', 'mandate_digest', 'operation', 'not_before', 'not_after']) {
      const t = { ...iss, [f]: f.endsWith('before') ? '2026-10-01T00:00:00Z' : f === 'not_after' ? '2026-10-30T00:00:00Z' : iss[f] + 'x' };
      if (t[f] === iss[f]) continue;
      const rj = compute({ mode: 'verify_commit', as_of: iss.not_before, authorization: t, request: pp.request });
      check('rand tamper ' + f + ' ' + i, rj.output_payload.decision === 'reject');
    }
  }
  return finish('P9 JCS digests match an independent reference; verify_commit reasons, order and window', st);
}

// P10: the artifact wrapper
async function checkArtifact() {
  const { st, check } = makeChecker();
  const pp = baseDraw();
  const art = await buildArtifact(pp, { now: '2026-10-10T12:00:00Z', parent_hashes: ['h1'], parent_tool_ids: ['t1'], chain_depth: 2 });
  const out = compute(pp);
  check('art context', art['@context'] === 'https://ainumbers.co/chaingraph/context/v0.3/context.jsonld');
  check('art version', art.chaingraph_version === '0.4.0' && art.mandate_type === 'payment_mandate');
  check('art ids', art.tool_id === 'art-703-mandate-authorization-gate' && art.tool_version === '1.0.0');
  check('art generated', art.generated_at === '2026-10-10T12:00:00Z');
  check('art hash', art.execution_hash === await executionHash(pp, out.output_payload));
  check('art chain', JSON.stringify(art.chain) === JSON.stringify({ parent_hashes: ['h1'], parent_tool_ids: ['t1'], chain_depth: 2 }));
  check('art pp/out/flags', art.policy_parameters === pp && JSON.stringify(art.output_payload) === JSON.stringify(out.output_payload) && JSON.stringify(art.compliance_flags) === JSON.stringify(out.compliance_flags));
  check('art modes', art.compute_mode === 'server' && art.compute_proof_ready === 'deferred');
  check('art audit', JSON.stringify(art.audit_signature) === JSON.stringify({ payloadType: 'application/vnd.openchain.graph+json;version=0.4', payload: '', signatures: [] }));
  const dflt = await buildArtifact(pp);
  check('art defaults', dflt.generated_at === null && JSON.stringify(dflt.chain) === JSON.stringify({ parent_hashes: [], parent_tool_ids: [], chain_depth: 0 }));
  return finish('P10 artifact wrapper fields', st);
}

// ---------- run ----------
let oracle;
try {
  oracle = runFixtureOracle(KERNEL_ID, compute);
} catch (e) {
  oracle = { total: 1, failures: [{ name: 'fixture-oracle-load', expected: '(compute() implemented)', got: String((e && e.message) || e) }] };
}
const properties = [
  checkRequestBinding(),
  checkExpiredNeverAuthorizes(),
  checkKeyOrderStability(),
  checkRefusals(),
  checkDeterminismAndShape(),
  checkRuleWalk(),
  checkRefusalPaths(),
  await checkCalendar(),
  checkDigestsAndVerify(),
  await checkArtifact(),
];
console.log(`[${KERNEL_ID}] class-K floor property test — F1..F17 fixture oracle + P1..P5.`);
const ok = summarize(KERNEL_ID, oracle, properties);
process.exit(ok ? 0 : 1);
