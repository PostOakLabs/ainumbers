// art-862-recompute-book-mtm: class-K property-test FLOOR.
// kernel_digest_at_authoring: sha256:282bc83d63d6c240cf2b1abffe44fb0ad446f9a055b47b3ad1c03fac75f35bb3
// spec: research/day-2026-11-29/specs/BOOK-MTM-RECOMPUTE-SPEC-1.md
// human_sign_off: PENDING
//
// Properties:
//   P1 determinism: compute is a pure function of its input.
//   P2 sum of per-position market value equals the aggregate.
//   P3 pnl = market value - cost basis per position and in aggregate.
//   P4 level buckets partition the book (counts and market value).
//   P5 stale flag matches the strict age > window rule; stale value sums match.
//   P6 refusal shape: numerics null, errors mirror the code, BMTM_REFUSED only.
//   P7 position count bounds: 1000 accepted, 1001 and 0 refused.
//   P8 buildArtifact_never_throws over a junk set; clean input gets a 64-hex hash.
//   P9 compute and buildArtifact agree on the safe-integer domain.
//   P10 prototype-name keys never crash or vanish.
//
// ZERO external dependencies: Node built-ins plus the in-repo _pbt-common.mjs helpers only.
// Run: node chaingraph/kernels/__proptests__/art-862-recompute-book-mtm.proptest.mjs

import { compute, buildArtifact } from '../art-862-recompute-book-mtm.kernel.mjs';
import { runFixtureOracle, summarize, mulberry32, pick, deepEqual, findShapeViolations } from './_pbt-common.mjs';

const KERNEL_ID = 'art-862-recompute-book-mtm';
const BOOK_DATE = '2026-06-30T16:00:00Z';
const BOOK_EPOCH = Date.UTC(2026, 5, 30, 16, 0, 0) / 1000;
const LEVELS = ['L1', 'L2', 'L3', 'not_declared'];

function isoFromEpoch(sec) { return new Date(sec * 1000).toISOString().replace('.000Z', 'Z'); }

function randomBook(rng, n) {
  const count = n ?? 1 + Math.floor(rng() * 8);
  const positions = [];
  for (let i = 0; i < count; i++) {
    const qs = Math.floor(rng() * 3);
    // quantity a multiple of 10^qs so the division is exact for scale-0 prices
    const mult = 10 ** qs;
    const quantity = (Math.floor(rng() * 2001) - 1000) * mult;
    const age = Math.floor(rng() * 200000);
    positions.push({
      position_id: 'P-' + i, quantity, quantity_scale: qs,
      cost_basis_minor: Math.floor(rng() * 2000001) - 1000000,
      mark: {
        price_minor: Math.floor(rng() * 100000), price_scale: 0, currency: 'USD',
        as_of: isoFromEpoch(BOOK_EPOCH - age), source_label: 'synthetic', level: pick(rng, LEVELS),
      },
    });
  }
  return { book_currency: 'USD', minor_unit_exponent: 2, as_of: BOOK_DATE, staleness_window_seconds: Math.floor(rng() * 150000), positions };
}

const basePP = () => randomBook(mulberry32(7), 3);

function checkP1P2P3P4P5() {
  let checked = 0, violations = 0;
  const fail = (m) => { violations++; console.log('violation: ' + m); };
  const rng = mulberry32(862);
  for (let t = 0; t < 400; t++) {
    const pp = randomBook(rng);
    checked++;
    const a = compute(pp), b = compute(JSON.parse(JSON.stringify(pp)));
    if (!deepEqual(a, b)) fail('P1 nondeterministic');
    const o = a.output_payload;
    if (o.refusal !== null) { fail('P* valid book refused: ' + o.refusal.code); continue; }
    let sumMV = 0, sumCost = 0, staleMV = 0, staleN = 0;
    const cnt = { L1: 0, L2: 0, L3: 0, not_declared: 0 }, mv = { L1: 0, L2: 0, L3: 0, not_declared: 0 };
    for (const p of o.positions) {
      sumMV += p.market_value_minor; sumCost += p.cost_basis_minor;
      if (p.unrealised_pnl_minor !== p.market_value_minor - p.cost_basis_minor) fail('P3 per-position pnl');
      const exp = p.quantity * p.mark.price_minor / 10 ** p.quantity_scale;
      if (exp !== p.market_value_minor) fail('P2 market value formula');
      const wantStale = Number(p.mark_age_seconds) > Number(pp.staleness_window_seconds);
      if (p.stale !== wantStale) fail('P5 stale rule');
      if (p.stale) { staleMV += p.market_value_minor; staleN++; }
      cnt[p.level]++; mv[p.level] += p.market_value_minor;
    }
    const g = o.aggregates;
    if (g.total_market_value_minor !== sumMV) fail('P2 aggregate MV');
    if (g.total_cost_basis_minor !== sumCost) fail('P3 aggregate cost');
    if (g.total_unrealised_pnl_minor !== sumMV - sumCost) fail('P3 aggregate pnl');
    if (g.stale_market_value_minor !== staleMV || g.stale_position_count !== staleN || o.stale_positions.length !== staleN) fail('P5 stale aggregates');
    let pc = 0, pm = 0;
    for (const l of LEVELS) {
      if (g.by_level[l].position_count !== cnt[l] || g.by_level[l].market_value_minor !== mv[l]) fail('P4 bucket ' + l);
      pc += g.by_level[l].position_count; pm += g.by_level[l].market_value_minor;
    }
    if (pc !== o.positions.length || pm !== sumMV) fail('P4 partition');
    if (g.long_market_value_minor + g.short_market_value_minor !== sumMV) fail('P2 long+short');
    if (findShapeViolations(o).length > 0) fail('output shape');
  }
  return { name: 'P1-P5 determinism, sums, pnl identity, level partition, stale rule', checked, violations };
}

function checkP6Refusals() {
  let checked = 0, violations = 0;
  const junk = [null, undefined, 5, 'x', [], true, {}, { positions: [] }, { ...basePP(), positions: null }, { ...basePP(), as_of: 12 }];
  for (const pp of junk) {
    checked++;
    let r;
    try { r = compute(pp); } catch (e) { violations++; console.log('P6 compute threw: ' + String(e.message).slice(0, 60)); continue; }
    const o = r.output_payload;
    if (o.refusal === null || o.positions !== null || o.aggregates !== null || o.stale_positions !== null) { violations++; console.log('P6 not refused'); continue; }
    if (o.errors.length !== 1 || o.errors[0] !== o.refusal.code || r.compliance_flags.join() !== 'BMTM_REFUSED') { violations++; console.log('P6 refusal shape'); }
  }
  return { name: 'P6 junk input refuses with null numerics and mirrored errors', checked, violations };
}

function checkP7Counts() {
  let checked = 0, violations = 0;
  const mk = (n) => randomBook(mulberry32(n), n);
  for (const [n, want] of [[1, null], [1000, null], [1001, 'POSITION_COUNT'], [0, 'POSITION_COUNT']]) {
    checked++;
    const pp = n === 0 ? { ...basePP(), positions: [] } : mk(n);
    // keep 1000/1001 books exact: price scale 0 and scale-0 quantities
    if (Number(n) > 3) for (const p of pp.positions) { p.quantity_scale = 0; }
    const o = compute(pp).output_payload;
    const got = o.refusal === null ? null : o.refusal.code;
    if (got !== want) { violations++; console.log(`P7 n=${n} got ${got} want ${want}`); }
  }
  return { name: 'P7 position count bounds (1000 ok, 1001 and 0 refused)', checked, violations };
}

async function checkP8BuildArtifactNeverThrows() {
  let checked = 0, violations = 0;
  /** @type {any} */ let deep = 1; for (let i = 0; i < 600; i++) deep = [deep];
  const wide = new Array(1000001).fill(0);
  const hostile = [
    { minor_unit_exponent: 1e300 }, { zzz: 1e300 }, { zzz: Infinity }, { zzz: NaN }, { zzz: { a: [Number.MAX_SAFE_INTEGER + 2] } },
    { zzz: deep }, { zzz: wide }, { zzz: 10n },
  ];
  for (const delta of hostile) {
    checked++;
    try {
      const art = await buildArtifact({ ...basePP(), ...delta });
      const r = art.hash_refusal;
      if (art.execution_hash !== null || !r || !/^REFUSED_INPUT_(UNSAFE_NUMBER|HASH_LIMIT)$/.test(r.reason)) { violations++; console.log(`P8 artifact shape: ${Object.keys(delta)[0]}`); }
    } catch (e) { violations++; console.log(`P8 buildArtifact threw: ${String(e.message).slice(0, 80)}`); }
  }
  for (const pp of [basePP(), { ...basePP(), as_of: '2026-02-31T00:00:00Z' }, null, 5, [], 'x']) {
    checked++;
    try {
      const art = await buildArtifact(pp);
      if (!/^[0-9a-f]{64}$/.test(art.execution_hash) || art.hash_refusal !== undefined) { violations++; console.log('P8 clean input lost its hash'); }
    } catch (e) { violations++; console.log(`P8 clean buildArtifact threw: ${String(e.message).slice(0, 80)}`); }
  }
  return { name: 'buildArtifact_never_throws (null hash + hash_refusal on unhashable, hash on clean)', checked, violations };
}

async function checkP9SafeDomain() {
  let checked = 0, violations = 0;
  const M = Number.MAX_SAFE_INTEGER;
  const cases = [
    (p) => { p.positions[0].quantity = M; p.positions[0].mark.price_minor = 0; p.positions[0].quantity_scale = 0; },
    (p) => { p.positions[0].quantity = M; p.positions[0].mark.price_minor = 2; p.positions[0].quantity_scale = 0; },
    (p) => { p.positions[0].cost_basis_minor = M; p.positions[0].quantity = 0; },
    (p) => { p.positions[0].cost_basis_minor = -M; p.positions[0].quantity = 1; p.positions[0].quantity_scale = 0; p.positions[0].mark.price_minor = 1; },
    (p) => { p.positions[0].cost_basis_minor = 2 ** 53; },
    (p) => { p.staleness_window_seconds = M; },
    (p) => { p.staleness_window_seconds = 2 ** 53; },
  ];
  for (const mut of cases) {
    checked++;
    const pp = randomBook(mulberry32(3), 1);
    pp.positions[0].quantity_scale = 0; pp.positions[0].mark.as_of = BOOK_DATE;
    mut(pp);
    try {
      const o = compute(pp).output_payload;
      const art = await buildArtifact(pp);
      // compute accepted => every number in the artifact is a safe integer and the hash exists
      if (o.refusal === null) {
        const bad = JSON.stringify(o, (k, v) => (typeof v === 'number' && !Number.isSafeInteger(v) ? '__UNSAFE__' : v)).includes('__UNSAFE__');
        if (bad || art.execution_hash === null) { violations++; console.log('P9 accepted but unhashable'); }
      } else if (art.output_payload === null || !/^[0-9a-f]{64}$/.test(art.execution_hash)) {
        // a refused-but-hashable input must still mint a hash over the refusal payload
        if (art.hash_refusal === undefined) { violations++; console.log('P9 refusal without hash'); }
      }
    } catch (e) { violations++; console.log('P9 threw: ' + String(e.message).slice(0, 80)); }
  }
  return { name: 'P9 compute and buildArtifact agree on the safe-integer domain', checked, violations };
}

function checkP10ProtoKeys() {
  let checked = 0, violations = 0;
  for (const name of ['__proto__', 'constructor', 'prototype']) {
    checked++;
    const pp = basePP();
    pp.positions[0].position_id = name;
    const r = compute(pp).output_payload.refusal;
    if (r === null || r.code !== 'KEY_FORBIDDEN') { violations++; console.log('P10 id ' + name); }
    checked++;
    const pp2 = JSON.parse(JSON.stringify(basePP()).replace('"book_currency"', JSON.stringify(name) + ':1,"book_currency"'));
    const r2 = compute(pp2).output_payload.refusal;
    if (r2 === null || r2.code !== 'KEY_FORBIDDEN') { violations++; console.log('P10 key ' + name); }
  }
  return { name: 'P10 prototype-name ids and keys refuse, never crash or vanish', checked, violations };
}

// ---------- run ----------
let oracle;
try {
  oracle = runFixtureOracle(KERNEL_ID, compute);
} catch (e) {
  oracle = { total: 1, failures: [{ name: 'fixture-oracle-load', expected: '(compute() implemented)', got: String((e && e.message) || e) }] };
}
const properties = [
  checkP1P2P3P4P5(),
  checkP6Refusals(),
  checkP7Counts(),
  await checkP8BuildArtifactNeverThrows(),
  await checkP9SafeDomain(),
  checkP10ProtoKeys(),
];
console.log(`[${KERNEL_ID}] class-K floor property test`);
const ok = summarize(KERNEL_ID, oracle, properties);
process.exit(ok ? 0 : 1);
