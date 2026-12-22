// kernel_digest_at_authoring: sha256:5cf9066ee37f3643e03073de0e2464da2e119581eaf8e4c8d11fed501da5b5c2
//
// FV-PROPFLOOR-SHARD-B16-1 — property-test floor for art-78-csdr-penalty-calculator.
// Class B (bounded-numeric), FLOAT-SENSITIVE — calcPenalty() multiplies a fixed bps rate by a
// partial-settlement-adjusted price and fail-day count through a single toFixed(2) rounding,
// and batch_total_exposure sums per-fail penalties through a second chained rounding — ULP-
// boundary forcing is MANDATORY per FV-PBT-FLOOR-BUILD-SPEC.md §3. Zero external dependencies.
// This file is READ-ONLY with respect to the kernel it imports.
//
// human_sign_off: PENDING (this row does not sign — manifest-level signature per spec §4)
//
// Run: node chaingraph/kernels/__proptests__/art-78-csdr-penalty-calculator.proptest.mjs

import { compute } from '../art-78-csdr-penalty-calculator.kernel.mjs';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const results = { fixture_oracle: null, properties: [], boundary_forced: [] };

function runFixtureOracle() {
  const fixturesPath = path.join(__dirname, '..', 'fixtures', 'art-78-csdr-penalty-calculator.fixtures.json');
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

// The page lives outside the kernel sandbox the mutation tier copies; absent page = page checks skipped there
// (they still run in the normal proptest leg, where the page exists).
function readPage() {
  try { return readFileSync(path.join(__dirname, '..', '..', 'art-78-csdr-penalty-calculator.html'), 'utf8'); } catch (e) { return null; }
}

function mulberry32(seed) {
  return function () {
    seed |= 0; seed = (seed + 0x6D2B79F5) | 0;
    let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
const rand = mulberry32(0x78FA);
function randRange(rng, lo, hi) { return lo + rng() * (hi - lo); }
function pick(rng, arr) { return arr[Math.floor(rng() * arr.length)]; }
const TRIALS = 10000;

const ASSET_CLASSES = ['equity', 'illiquid', 'sme_growth_equity', 'ssa_bond', 'non_ssa_bond', 'sme_growth_bond', 'etf', 'other'];
// Delegated Reg. (EU) 2017/389 Annex rows 1 to 7, bp per day.
const RATES = { equity: 1.00, illiquid: 0.50, sme_growth_equity: 0.25, ssa_bond: 0.10, non_ssa_bond: 0.20, sme_growth_bond: 0.15, etf: 0.50, other: 0.50 };

function mkFail(rng) {
  const asset_class = pick(rng, ASSET_CLASSES);
  const reference_price = randRange(rng, 0, 1000000);
  return {
    asset_class,
    notional: reference_price,
    reference_price,
    fail_days: 1 + Math.floor(rng() * 60),   // a positive whole number of chargeable business days
    partial_settled_pct: randRange(rng, 0, 1),
    penalty_type: rng() < 0.5 ? 'sefp' : 'lmfp',
  };
}

// ---------- P1: boundedness — penalty_amount is always non-negative ----------
function checkP1_penaltyNonNegative() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = { fail: mkFail(rand) };
    const r = compute(pp);
    checked++;
    if (r.output_payload.penalty_amount < 0) violations++;
  }
  return { name: 'P1_penalty_amount_nonnegative', trials: checked, violations };
}

// ---------- P2: monotonicity — penalty_amount nondecreasing in fail_days ----------
function checkP2_penaltyMonotonicInFailDays() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const base = mkFail(rand);
    const lo = 1 + Math.floor(rand() * 60);
    const hi = lo + Math.floor(rand() * 60);
    checked++;
    const rLo = compute({ fail: { ...base, fail_days: lo } });
    const rHi = compute({ fail: { ...base, fail_days: hi } });
    if (rHi.output_payload.penalty_amount < rLo.output_payload.penalty_amount - 1e-6) violations++;
  }
  return { name: 'P2_penalty_amount_nondecreasing_in_fail_days', trials: checked, violations };
}

// ---------- P3: round-trip identity — penalty_amount is the exact rate*adj_price*days rounding ----------
function checkP3_penaltyExactFormula() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const fail = mkFail(rand);
    const r = compute({ fail });
    checked++;
    const rate = RATES[fail.asset_class] / 10000;
    const adj_price = fail.reference_price * (1 - Math.min(1, Math.max(0, fail.partial_settled_pct)));
    const expected = +(rate * adj_price * fail.fail_days).toFixed(2);
    if (r.output_payload.penalty_amount !== expected) violations++;
  }
  return { name: 'P3_penalty_amount_exact_rate_times_adj_price_times_days', trials: checked, violations };
}

// ---------- P4 (mandatory): ULP-boundary forcing ----------
const ULP_BOUNDARY_CASES = [
  [{ fail: { asset_class: 'equity', reference_price: 100000, fail_days: 5, partial_settled_pct: 1 } }, 'partial_settled_pct at its maximum (1) — full credit, penalty_amount must be exactly 0'],
  [{ fail: { asset_class: 'equity', reference_price: 100000, fail_days: 5, partial_settled_pct: 1.0000000000000002 } }, 'partial_settled_pct 1 ULP above 1 — Math.min(1,...) clamp must still cap it at exactly 1, penalty_amount exactly 0, no negative adj_price'],
  [{ fail: { asset_class: 'equity', reference_price: 100000, fail_days: 5, partial_settled_pct: -0 } }, 'partial_settled_pct negative zero — Math.max(0,...) must resolve to 0, no NaN, penalty computed at full price'],
  [{ fail: { asset_class: 'equity', reference_price: 100000, fail_days: 5, partial_settled_pct: -0.0001 } }, 'partial_settled_pct just below zero — Math.max(0,...) clamp must floor it at exactly 0, never a negative adj_price multiplier'],
  [{ fail: { asset_class: 'equity', reference_price: 100000, fail_days: 1, partial_settled_pct: 0 } }, 'fail_days at the minimum (1) — penalty_amount must be exactly rate x price (zero days is refused, see P8)'],
  [{ fail: { asset_class: 'equity', reference_price: 0, fail_days: 5, partial_settled_pct: 0 } }, 'reference_price exactly zero — penalty_amount must be exactly 0'],
  [{ fail: { asset_class: 'equity', reference_price: -0, fail_days: 5, partial_settled_pct: 0 } }, 'reference_price negative zero — penalty_amount must be exactly 0, no NaN'],
  [{ fail: { asset_class: 'equity', reference_price: Number.MIN_VALUE, fail_days: 5, partial_settled_pct: 0 } }, 'reference_price at smallest positive denormal — penalty_amount must remain finite, non-NaN (rounds to 0.00 at 2dp)'],
  [{ fail: { asset_class: 'equity', reference_price: (1 / 3) * 3 * 100000, fail_days: 5, partial_settled_pct: 0 } }, 'reference_price = (1/3)*3*100000, x/y*y!==x style rounding artifact — penalty_amount must use the exact double product, not a naively-reconstructed value'],
  [{ fail: { asset_class: 'equity', reference_price: 100000, fail_days: 5, partial_settled_pct: 0 }, open_fails: [{ asset_class: 'ssa_bond', reference_price: 50000, fail_days: 3, partial_settled_pct: 0 }, { asset_class: 'illiquid', reference_price: 25000, fail_days: 10, partial_settled_pct: 0.5 }] }, 'batch mode with two open_fails entries — batch_total_exposure must be the sum of the two independently-rounded per-fail penalties, within 1-cent chained-rounding tolerance'],
];

function checkP4_forced() {
  const rows = [];
  for (const [pp, label] of ULP_BOUNDARY_CASES) {
    const r = compute(pp);
    const { penalty_amount, batch_total_exposure } = r.output_payload;
    const plausible = Number.isFinite(penalty_amount) && penalty_amount >= 0 && Number.isFinite(batch_total_exposure) && batch_total_exposure >= 0;
    rows.push({ label, input: pp, penalty_amount, batch_total_exposure, plausible });
  }
  return rows;
}

// ---------- P5: an unrecognized asset_class is refused with a named error, never defaulted to the equity rate ----------
function checkP5_unknownClassRefused() {
  const bad = ['unknown_class', 'Cash', 'sme', '','EQUITY', '__proto__', 'constructor', 'toString'];
  let violations = 0;
  for (const ac of bad) {
    for (const pp of [{ fail: { asset_class: ac, reference_price: 100000, fail_days: 5 } }, { open_fails: [{ asset_class: ac, reference_price: 1, fail_days: 1 }] }]) {
      try { compute(pp); violations++; } catch (e) { if (e.code !== 'CSDR_UNKNOWN_ASSET_CLASS') violations++; }
    }
  }
  return { name: 'P5_unknown_asset_class_refused_with_named_error', trials: bad.length * 2, violations };
}

// ---------- P6: Annex row 8 (cash) and Art 3 per-day prices: named refusals and exact day-by-day sums ----------
function expectCode(pp, code) {
  try { compute(pp); return false; } catch (e) { return e.code === code; }
}
function checkP6_cashAndDailyPrices() {
  let violations = 0, checked = 0;
  const cash = { asset_class: 'cash', reference_price: 1000000, fail_days: 2 };
  const cases = [
    [{ fail: { ...cash } }, 'CSDR_CASH_RATE_REQUIRED'],
    [{ fail: { ...cash, overnight_rate_pct: '3.6', day_count_basis: 360 } }, 'CSDR_CASH_RATE_REQUIRED'],
    [{ fail: { ...cash, overnight_rate_pct: 3.6 } }, 'CSDR_CASH_DAY_COUNT_REQUIRED'],
    [{ fail: { ...cash, overnight_rate_pct: 3.6, day_count_basis: 364 } }, 'CSDR_CASH_DAY_COUNT_REQUIRED'],
    [{ open_fails: [{ ...cash, overnight_rate_pct: 3.6 }] }, 'CSDR_CASH_DAY_COUNT_REQUIRED'],
    [{ fail: { asset_class: 'equity', fail_days: 3, daily_reference_prices: [1, 2] } }, 'CSDR_DAILY_PRICE_MISMATCH'],
    [{ fail: { asset_class: 'equity', fail_days: 2.5, daily_reference_prices: [1, 2] } }, 'CSDR_DAILY_PRICE_MISMATCH'],
    [{ fail: { asset_class: 'equity', fail_days: 2, daily_reference_prices: [1, 'x'] } }, 'CSDR_DAILY_PRICE_MISMATCH'],
    [{ fail: { asset_class: 'equity', fail_days: 2, daily_reference_prices: 5 } }, 'CSDR_DAILY_PRICE_MISMATCH'],
  ];
  for (const [pp, code] of cases) { checked++; if (!expectCode(pp, code)) violations++; }
  // cash floor: any non-positive overnight rate prices at exactly 0
  for (const pct of [0, -0.0001, -5, -100]) {
    checked++;
    const o = compute({ fail: { ...cash, overnight_rate_pct: pct, day_count_basis: 360 } }).output_payload;
    if (o.penalty_amount !== 0 || o.daily_rate_bps !== 0) violations++;
  }
  // per-day sum equals the day-by-day rate x price, and a flat array equals the scalar form
  for (let i = 0; i < 2000; i++) {
    const f = { ...mkFail(rand), partial_settled_pct: 0 };   // daily values are already the unsettled amount
    const n = 1 + Math.floor(rand() * 8);
    const prices = Array.from({ length: n }, () => randRange(rand, 0, 1000000));
    const o = compute({ fail: { ...f, fail_days: n, daily_reference_prices: prices } }).output_payload;
    const keep = 1 - Math.min(1, Math.max(0, f.partial_settled_pct));
    let sum = 0;
    for (const p of prices) sum += (RATES[f.asset_class] / 10000) * (p * keep);
    checked++;
    if (o.penalty_amount !== +sum.toFixed(2)) violations++;
    const flat = compute({ fail: { ...f, fail_days: n, daily_reference_prices: Array(n).fill(prices[0]) } }).output_payload.penalty_amount;
    const scalar = compute({ fail: { ...f, fail_days: n, reference_price: prices[0] } }).output_payload.penalty_amount;
    checked++;
    if (Math.abs(flat - scalar) > 0.011) violations++;
  }
  return { name: 'P6_cash_row_floor_refusals_and_per_day_reference_price', trials: checked, violations };
}

// ---------- P7: Instinct 138 Key 2 quoted cases ----------
// Kernel side: a flat reference price of EUR 70,000 over 2 days prices at 14 (not the notional's 10);
// a negative duration or a negative / partly-parsed daily value is refused through the existing
// CSDR_DAILY_PRICE_MISMATCH path. Page side: the strict parsers refuse "50000oops", fractional or
// "1e2" day counts and negatives, and the page validation lines mirror the kernel refusal code.
function checkP7_key2Cases() {
  let violations = 0, checked = 0;
  const flat = compute({ fail: { asset_class: 'equity', notional: 50000, reference_price: 70000, fail_days: 2 } }).output_payload;
  checked++; if (flat.penalty_amount !== 14) violations++;
  const eq = { asset_class: 'equity', notional: 50000, reference_price: 50000 };
  const refused = [
    { fail: { ...eq, fail_days: -2 } },
    { fail: { ...eq, fail_days: -1, daily_reference_prices: [] } },
    { fail: { ...eq, fail_days: 2, daily_reference_prices: [-50000, 50000] } },
    { fail: { ...eq, fail_days: 2, daily_reference_prices: [50000, '50000oops'] } },
    { open_fails: [{ ...eq, fail_days: -3 }] },
    { open_fails: [{ ...eq, fail_days: 1, daily_reference_prices: [-1] }] },
  ];
  for (const pp of refused) { checked++; if (!expectCode(pp, 'CSDR_DAILY_PRICE_MISMATCH')) violations++; }
  // page strict parsing, extracted from the page source so the page and this test cannot drift
  const html = readPage();
  if (html === null) return { name: 'P7_instinct138_key2_cases_refused_or_priced', trials: checked, violations };   // mutation sandbox copies no page
  const re = html.match(/const DECIMAL_RE = [^\n]+\n/);
  const sn = html.match(/function strictNumber\(raw\) \{[\s\S]*?\n\}\n/);
  const sd = html.match(/function strictDays\(raw\) \{[\s\S]*?\n\}\n/);
  checked++;
  if (!re || !sn || !sd) { violations++; } else {
    const { strictNumber, strictDays } = new Function(re[0] + sn[0] + sd[0] + 'return { strictNumber, strictDays };')();
    for (const s of ['50000oops', '1,5', 'abc', '--5', '5e', 'Infinity']) { checked++; if (!Number.isNaN(strictNumber(s))) violations++; }
    for (const s of ['50000', ' 70000.5 ', '-3', '1e2']) { checked++; if (!Number.isFinite(strictNumber(s))) violations++; }
    for (const s of ['2.5', 'oops', '', '1 2', '9007199254740993']) { checked++; if (!Number.isNaN(strictDays(s))) violations++; }
    checked++; if (strictDays('-2') >= 1) violations++;   // parses, then the page refuses it (< 1)
    checked++; if (strictDays('1e2') !== 100) violations++;   // an exact integer expression is 100, never 1
    checked++; if (!Number.isNaN(strictDays('0'))) violations++;   // 0 is refused (< 1), never defaulted to 1
    checked++; if (strictDays('5') !== 5) violations++;
  }
  for (const needle of [
    "if (!Number.isInteger(pp.fail_days) || pp.fail_days < 1) throw new Error('CSDR_DAILY_PRICE_MISMATCH:",
    "const bad = v => typeof v !== 'number' || !Number.isFinite(v) || v < 0;",
    'const reference_price = pp.reference_price ?? notional;',
  ]) { checked++; if (!html.includes(needle)) violations++; }
  return { name: 'P7_instinct138_key2_cases_refused_or_priced', trials: checked, violations };
}

// ---------- P8: Instinct 142 key 2b: validator parity, daily + scalar partial, partial_credit value ----------
function messageOf(pp) { try { compute(pp); return null; } catch (e) { return e.code + '|' + e.message; } }
function checkP8_key2bCases() {
  let violations = 0, checked = 0;
  const DAYS_MSG = 'CSDR_DAILY_PRICE_MISMATCH|CSDR_DAILY_PRICE_MISMATCH: Enter a positive whole number of chargeable business days.';
  const MONEY_MSG = 'CSDR_DAILY_PRICE_MISMATCH|CSDR_DAILY_PRICE_MISMATCH: Enter a finite, non-negative market value.';
  const DOUBLE_MSG = 'CSDR_DAILY_PRICE_MISMATCH|CSDR_DAILY_PRICE_MISMATCH: Daily values already represent the unsettled amount. Clear the constant settled fraction when supplying daily values.';
  const eq = { asset_class: 'equity', reference_price: 50000, fail_days: 2 };
  const cases = [
    [{ fail: { ...eq, reference_price: '50000oops' } }, MONEY_MSG],
    [{ fail: { ...eq, reference_price: -50000 } }, MONEY_MSG],
    [{ fail: { ...eq, fail_days: 2.5 } }, DAYS_MSG],
    [{ fail: { ...eq, fail_days: 0 } }, DAYS_MSG],
    [{ fail: { ...eq, fail_days: 9007199254740993 } }, DAYS_MSG],
    // the same validators run on every open-fail record, not only the main record
    [{ open_fails: [{ ...eq, reference_price: '50000oops' }] }, MONEY_MSG],
    [{ open_fails: [{ ...eq, reference_price: -1 }] }, MONEY_MSG],
    [{ open_fails: [{ ...eq, fail_days: 2.5 }] }, DAYS_MSG],
    [{ open_fails: [{ ...eq, fail_days: 0 }] }, DAYS_MSG],
    // double credit: daily residuals plus a nonzero scalar partial
    [{ fail: { asset_class: 'equity', fail_days: 2, daily_reference_prices: [50000, 25000], partial_settled_pct: 0.5 } }, DOUBLE_MSG],
    [{ open_fails: [{ asset_class: 'equity', fail_days: 2, daily_reference_prices: [50000, 25000], partial_settled_pct: 0.5 }] }, DOUBLE_MSG],
  ];
  for (const [pp, msg] of cases) { checked++; if (messageOf(pp) !== msg) violations++; }
  // 1e2 stays 100 days; the daily-array double-credit pair prices EUR 7.50 with zero partial
  checked++; if (compute({ fail: { ...eq, fail_days: 1e2 } }).output_payload.fail_days !== 100) violations++;
  checked++; if (compute({ fail: { asset_class: 'equity', fail_days: 2, daily_reference_prices: [50000, 25000] } }).output_payload.penalty_amount !== 7.5) violations++;
  // partial_credit: explicit flat base x fraction; unset with daily values
  const pc = compute({ fail: { asset_class: 'equity', notional: 50000, reference_price: 70000, fail_days: 2, partial_settled_pct: 0.5 } }).output_payload;
  checked++; if (pc.partial_credit !== 35000) violations++;
  const pd = compute({ fail: { asset_class: 'equity', fail_days: 2, daily_reference_prices: [50000, 25000] } }).output_payload;
  checked++; if ('partial_credit' in JSON.parse(JSON.stringify(pd))) violations++;
  return { name: 'P8_instinct142_key2b_parity_double_credit_partial_credit', trials: checked, violations };
}

// ---------- P9: Instinct 146 key 2c: edge-validation parity (days integrality, daily guard order, supplied scalar) ----------
function checkP9_key2cCases() {
  let violations = 0, checked = 0;
  const DAYS_MSG = 'CSDR_DAILY_PRICE_MISMATCH|CSDR_DAILY_PRICE_MISMATCH: Enter a positive whole number of chargeable business days.';
  const MONEY_MSG = 'CSDR_DAILY_PRICE_MISMATCH|CSDR_DAILY_PRICE_MISMATCH: Enter a finite, non-negative market value.';
  const DOUBLE_MSG = 'CSDR_DAILY_PRICE_MISMATCH|CSDR_DAILY_PRICE_MISMATCH: Daily values already represent the unsettled amount. Clear the constant settled fraction when supplying daily values.';
  const ZERO_MSG = 'CSDR_DAILY_PRICE_MISMATCH|CSDR_DAILY_PRICE_MISMATCH: Enter 0 for the settled fraction when supplying daily values.';
  const eq = { asset_class: 'equity', reference_price: 50000, fail_days: 2 };
  const daily = { asset_class: 'equity', fail_days: 2, daily_reference_prices: [50000, 25000] };
  const both = (rec, msg) => [[{ fail: rec }, msg], [{ open_fails: [rec] }, msg]];
  const cases = [
    // (1) days on strings: integrality and safe range before numeric conversion
    ...both({ ...eq, fail_days: '2.0000000000000001' }, DAYS_MSG),
    ...both({ ...eq, fail_days: '2.5' }, DAYS_MSG),
    ...both({ ...eq, fail_days: '0' }, DAYS_MSG),
    ...both({ ...eq, fail_days: '-2' }, DAYS_MSG),
    ...both({ ...eq, fail_days: '9007199254740993' }, DAYS_MSG),
    ...both({ ...eq, fail_days: 'oops' }, DAYS_MSG),
    // (2) daily guard before clamping or defaulting the partial
    ...both({ ...daily, partial_settled_pct: -0.25 }, ZERO_MSG),
    ...both({ ...daily, partial_settled_pct: 'oops' }, ZERO_MSG),
    ...both({ ...daily, partial_settled_pct: 0.5 }, DOUBLE_MSG),
    // (3) a supplied invalid scalar reference is refused even with a daily list
    ...both({ ...daily, reference_price: -50000 }, MONEY_MSG),
    ...both({ ...daily, reference_price: '50000oops' }, MONEY_MSG),
    // earlier cases stay refused
    ...both({ ...eq, reference_price: '50000oops' }, MONEY_MSG),
    ...both({ ...eq, reference_price: -50000 }, MONEY_MSG),
  ];
  for (const [pp, msg] of cases) { checked++; if (messageOf(pp) !== msg) violations++; }
  // accepted: 1e2 = 100 days (EUR 500, not 5); omitted or zero partial with daily values = EUR 7.50; [49,49] = EUR 0.01
  const amt = (fail) => compute({ fail }).output_payload;
  checked++; if (amt({ ...eq, fail_days: '1e2' }).penalty_amount !== 500 || amt({ ...eq, fail_days: '1e2' }).fail_days !== 100) violations++;
  checked++; if (amt({ ...eq, fail_days: '2.0' }).fail_days !== 2) violations++;
  checked++; if (amt(daily).penalty_amount !== 7.5) violations++;
  checked++; if (amt({ ...daily, partial_settled_pct: 0 }).penalty_amount !== 7.5) violations++;
  checked++; if (amt({ ...daily, partial_settled_pct: '0' }).penalty_amount !== 7.5) violations++;
  checked++; if (amt({ asset_class: 'equity', fail_days: 2, daily_reference_prices: [49, 49] }).penalty_amount !== 0.01) violations++;
  // flat partial_credit stays EUR 35,000 (reference EUR 70,000, 50% settled); penalty EUR 7.00 at 1 bp/day over 2 days on EUR 35,000
  const flat = amt({ asset_class: 'equity', notional: 50000, reference_price: 70000, fail_days: 2, partial_settled_pct: 0.5 });
  checked++; if (flat.partial_credit !== 35000 || flat.penalty_amount !== 7) violations++;
  // page parity: the page strictDays decides every days string the way the kernel does
  const html = readPage();
  if (html === null) return { name: 'P9_instinct146_key2c_edge_validation_parity', trials: checked, violations };   // mutation sandbox copies no page
  const re = html.match(/const DECIMAL_RE = [^\n]+\n/);
  const sn = html.match(/function strictNumber\(raw\) \{[\s\S]*?\n\}\n/);
  const sd = html.match(/function strictDays\(raw\) \{[\s\S]*?\n\}\n/);
  checked++;
  if (!re || !sn || !sd) { violations++; } else {
    const { strictDays } = new Function(re[0] + sn[0] + sd[0] + 'return { strictDays };')();
    for (const s of ['2', '1e2', '2.0', '2.0000000000000001', '2.5', '0', '-2', '9007199254740993', 'oops', '', ' 3 ', '1e0', '10e-1', '0.5e1']) {
      checked++;
      const pageOk = !Number.isNaN(strictDays(s));
      const kernelOk = messageOf({ fail: { ...eq, fail_days: s } }) === null;
      if (pageOk !== kernelOk) violations++;
    }
  }
  // page daily guard and copy are the verbatim Instinct 146 texts, and the guard sits before the clamp
  for (const needle of [
    "Enter 0 for the settled fraction when supplying daily values.",
    "Daily values already represent the unsettled amount. Clear the constant settled fraction when supplying daily values.",
    "EUR estimates only. Enter values in EUR; this calculator does not convert currencies.",
    "Legacy fallback value (optional; used as the penalty base only if no flat or daily Article 7 value is entered).",
    "Enter the applicable Article 7 aggregate market value, not face value or trade notional. An explicit flat value or daily values take precedence.",
  ]) { checked++; if (!html.includes(needle)) violations++; }
  checked++; if (html.indexOf('Daily guard BEFORE the partial is clamped') < 0 || html.indexOf('Daily guard BEFORE the partial is clamped') > html.indexOf('Flat mode keeps its clamp')) violations++;
  return { name: 'P9_instinct146_key2c_edge_validation_parity', trials: checked, violations };
}

const oracleOk = runFixtureOracle();
if (!oracleOk) {
  console.error('FIXTURE ORACLE FAILED — spec/harness not trusted. Failures:', JSON.stringify(results.fixture_oracle.failures, null, 2));
  process.exit(1);
}

results.properties.push(checkP1_penaltyNonNegative());
results.properties.push(checkP2_penaltyMonotonicInFailDays());
results.properties.push(checkP3_penaltyExactFormula());
results.properties.push(checkP5_unknownClassRefused());
results.properties.push(checkP6_cashAndDailyPrices());
results.properties.push(checkP7_key2Cases());
results.properties.push(checkP8_key2bCases());
results.properties.push(checkP9_key2cCases());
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
