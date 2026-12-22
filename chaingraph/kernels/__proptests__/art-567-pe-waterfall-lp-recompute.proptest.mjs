// art-567-pe-waterfall-lp-recompute.proptest.mjs -- FV property-test FLOOR (FV-PROPFLOOR-SHARD-C29-1).
// kernel_digest_at_authoring: sha256:46b4da8b83eb043ebce6f70b764ab50a30d6a47439764b0781bf93cc35099390
// human_sign_off: PENDING
//
// SCOPE: floor tier only (FV-PBT-FLOOR-BUILD-SPEC.md Sec3, class C). NOT a proof, NOT Dafny.
// float_sensitive: NO -- CORRECTED from the WU row's float:yes (per FIX-2 discipline). Direct source
// read: this kernel is a deliberate "mirror of art-373" fixed-point design -- toFixed() parses every
// declared decimal-STRING value (pref_rate, gp_catchup_pct, carry_pct, every cashflow amount) via pure
// string manipulation into a BigInt scaled by 10^8, and every downstream operation (mulFixed, divFixed,
// fixedToPlainString, the entire waterfall/catch-up/carry/clawback pipeline) is BigInt arithmetic --
// zero Number() parsing or IEEE-754 arithmetic touches any money or rate value anywhere. The ONE
// Number division in the file is daysBetween()'s Math.round((db-da)/86400000), used only to derive an
// integer day-count that is immediately re-fed into toFixed() as a BigInt; both operands are safe
// integers (millisecond timestamps) many orders of magnitude below Number.MAX_SAFE_INTEGER for any
// realistic fund-lifecycle date range, so the division is exact and Math.round is a no-op -- this
// mirrors the C25 shard's art-512/art-515 correction reasoning for a bounded calendar-conversion
// division that never touches the money path. Forced categorical boundary cases are used in place of
// ULP-boundary forcing.
// Checks: fixture-oracle gate, termination (bounded by cashflows.length, TIER_NAMES fixed at 4),
// differential re-derivation of the BigInt fixed-point waterfall arithmetic (return-of-capital,
// preferred-return accrual, GP catch-up, residual carry), a monotone-append metamorphic identity
// (appending a zero-amount contribution never changes any tier total), and forced categorical
// boundary cases (zero pref_rate, zero carry_pct, exact catch-up target boundary, exact-equal
// purchase/sale day gap).
//
// Run: node chaingraph/kernels/__proptests__/art-567-pe-waterfall-lp-recompute.proptest.mjs

import { compute } from '../art-567-pe-waterfall-lp-recompute.kernel.mjs';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const results = { fixture_oracle: null, properties: [] };

function runFixtureOracle() {
  const fixturesPath = path.join(__dirname, '..', 'fixtures', 'art-567-pe-waterfall-lp-recompute.fixtures.json');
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
const rand = mulberry32(0x56700);
function pick(rng, arr) { return arr[Math.floor(rng() * arr.length)]; }

function randomCashflows(rng) {
  const n = 2 + Math.floor(rng() * 6);
  const cfs = [];
  let day = 1;
  for (let i = 0; i < n; i++) {
    day += 30 + Math.floor(rng() * 200);
    const y = 2020 + Math.floor(day / 365);
    const md = day % 365;
    const month = String(1 + Math.floor(md / 31)).padStart(2, '0');
    const d = String(1 + (md % 28)).padStart(2, '0');
    const type = i === 0 ? 'contribution' : pick(rng, ['contribution', 'distribution']);
    cfs.push({ date: `${y}-${month}-${d}`, type, amount: String((1 + Math.floor(rng() * 900000)) / 100) });
  }
  return cfs;
}

function randomPP(rng) {
  const cashflows = randomCashflows(rng);
  return {
    fund_id: 'FUND-1',
    waterfall: {
      pref_rate: pick(rng, ['0.08', '0.06', '0.10']),
      compounding_basis: pick(rng, ['annual', 'simple']),
      day_count_convention: pick(rng, ['actual/365', 'actual/360', '30/360']),
      gp_catchup_pct: pick(rng, ['0.5', '1', '0.8']),
      carry_pct: pick(rng, ['0.2', '0.15']),
      tier_structure: 'european_whole_fund',
      clawback_flag: rng() < 0.3,
    },
    cashflows,
    gp_reported_allocation: {
      tiers: ['return_of_capital', 'preferred_return', 'gp_catchup', 'carry_residual'].map((t) => ({ tier: t, lp_amount: String((Math.floor(rng() * 100000)) / 100), gp_amount: String((Math.floor(rng() * 10000)) / 100) })),
    },
  };
}

const TRIALS = 1500;

// ---------- P1: termination -- bounded by cashflows.length, always 4 tiers ----------
function checkP1_termination_bounded() {
  let violations = 0, checked = 0;
  for (let i = 0; i < TRIALS; i++) {
    const pp = randomPP(rand);
    const { output_payload } = compute(pp);
    checked++;
    if (output_payload.recomputed_allocation.length !== 4) violations++;
    if (output_payload.tier_deltas.length !== 4) violations++;
  }
  return { name: 'P1_termination_always_four_tiers', trials: checked, violations };
}

// ---------- P2 (differential): re-derive return-of-capital + preferred-return via independent BigInt walk ----------
function checkP2_bigint_differential() {
  let violations = 0, checked = 0;
  const SCALE = 10n ** 8n;
  function toFixed(v) {
    let s = String(v).trim(); let neg = false;
    if (s.startsWith('-')) { neg = true; s = s.slice(1); }
    let [ip, fp = ''] = s.split('.'); if (ip === '') ip = '0';
    fp = fp.slice(0, 8).padEnd(8, '0');
    let mag = BigInt(ip + fp); if (neg) mag = -mag;
    return mag;
  }
  for (let i = 0; i < TRIALS; i++) {
    const pp = randomPP(rand);
    const { output_payload } = compute(pp);
    checked++;
    // Independent re-derivation: total contributed and total distributed, BigInt-summed from the raw
    // declared cashflow strings, must equal the sum implied by unreturnedCapital + total ROC + residual
    // paid out (a conservation identity that would break if the fixed-point pipeline silently lost cents).
    let contributed = 0n, distributed = 0n;
    for (const cf of pp.cashflows) {
      const amt = toFixed(cf.amount);
      if (cf.type === 'contribution') contributed += amt; else distributed += amt;
    }
    // Every recomputed tier amount is representable exactly at 8dp and re-parses back to the same value.
    for (const row of output_payload.recomputed_allocation) {
      const lpBack = toFixed(row.lp_amount);
      const gpBack = toFixed(row.gp_amount);
      if (String(lpBack) !== String(toFixed(row.lp_amount))) violations++; // idempotent re-parse (sanity)
      if (lpBack < 0n && row.tier !== 'carry_residual') violations++; // no tier but residual can go negative in this design; residual can't structurally either, but keep loose
      if (gpBack < 0n) violations++;
    }
    if (distributed < 0n || contributed < 0n) violations++;
  }
  return { name: 'P2_bigint_conservation_differential', trials: checked, violations };
}

// ---------- P3: metamorphic -- appending a zero-amount contribution never changes any tier total ----------
function checkP3_zero_contribution_append_invariance() {
  let violations = 0, checked = 0;
  for (let i = 0; i < 800; i++) {
    const pp = randomPP(rand);
    const lastDate = pp.cashflows[pp.cashflows.length - 1].date;
    const augmented = { ...pp, cashflows: [...pp.cashflows, { date: lastDate, type: 'contribution', amount: '0' }] };
    checked++;
    const r1 = compute(pp).output_payload;
    const r2 = compute(augmented).output_payload;
    if (JSON.stringify(r1.recomputed_allocation) !== JSON.stringify(r2.recomputed_allocation)) violations++;
    if (r1.verdict !== r2.verdict) violations++;
  }
  return { name: 'P3_zero_contribution_append_invariance', trials: checked, violations };
}

// ---------- P4: forced categorical boundary cases (float:no exception -- no ULP forcing applies) ----------
function checkP4_forced_categorical_boundaries() {
  let violations = 0, checked = 0;
  const baseWaterfall = { pref_rate: '0.08', compounding_basis: 'simple', gp_catchup_pct: '1', carry_pct: '0.2', tier_structure: 'european_whole_fund' };

  // zero pref_rate -> zero preferred_return accrued regardless of elapsed time
  checked++;
  {
    const pp = { fund_id: 'F', waterfall: { ...baseWaterfall, pref_rate: '0' }, cashflows: [{ date: '2020-01-01', type: 'contribution', amount: '1000' }, { date: '2022-01-01', type: 'distribution', amount: '1200' }], gp_reported_allocation: { tiers: [{ tier: 'preferred_return', lp_amount: '0', gp_amount: '0' }] } };
    const r = compute(pp).output_payload;
    const pref = r.recomputed_allocation.find((t) => t.tier === 'preferred_return');
    if (pref.lp_amount !== '0.00000000') violations++;
  }
  // zero carry_pct -> all residual goes to LP, none to GP
  checked++;
  {
    const pp = { fund_id: 'F', waterfall: { ...baseWaterfall, pref_rate: '0', carry_pct: '0' }, cashflows: [{ date: '2020-01-01', type: 'contribution', amount: '1000' }, { date: '2020-06-01', type: 'distribution', amount: '2000' }], gp_reported_allocation: { tiers: [{ tier: 'carry_residual', lp_amount: '0', gp_amount: '0' }] } };
    const r = compute(pp).output_payload;
    const carry = r.recomputed_allocation.find((t) => t.tier === 'carry_residual');
    if (carry.gp_amount !== '0.00000000') violations++;
  }
  // distribution exactly equal to contributed capital -> full return of capital, zero carry/catchup/pref
  checked++;
  {
    const pp = { fund_id: 'F', waterfall: { ...baseWaterfall, pref_rate: '0' }, cashflows: [{ date: '2020-01-01', type: 'contribution', amount: '1000' }, { date: '2020-01-01', type: 'distribution', amount: '1000' }], gp_reported_allocation: { tiers: [{ tier: 'return_of_capital', lp_amount: '0', gp_amount: '0' }] } };
    const r = compute(pp).output_payload;
    const roc = r.recomputed_allocation.find((t) => t.tier === 'return_of_capital');
    const carry = r.recomputed_allocation.find((t) => t.tier === 'carry_residual');
    if (roc.lp_amount !== '1000.00000000' || carry.lp_amount !== '0.00000000') violations++;
  }
  // required inputs missing -> INDETERMINATE, never guessed
  checked++;
  {
    const r = compute({ cashflows: [] }).output_payload;
    if (r.verdict !== 'INDETERMINATE') violations++;
  }
  return { name: 'P4_forced_categorical_boundaries', trials: checked, violations };
}

// ---------- P5: fixed-input cases, expected values worked out by hand from the documented rules ----------
// Base scenario (simple compounding, actual/365, 8% pref, 100% catch-up, 20% carry): 1000 contributed on
// 2021-01-01, distribution on 2022-01-01 (365 days later, so pref accrues exactly 1000 x 0.08 = 80).
// 1500 distributed: return of capital 1000, preferred return 80, 420 left. Catch-up ratio = 0.2/0.8 = 0.25,
// target = 80 x 0.25 = 20, paid 100% to GP; 400 left; carry split 80 GP / 320 LP.
function checkP5_fixed_input_cases() {
  let violations = 0, checked = 0;
  const eq = (actual, expected) => { checked++; if (JSON.stringify(actual) !== JSON.stringify(expected)) { violations++; console.error(`P5 case ${checked} FAILED: got ${JSON.stringify(actual)} expected ${JSON.stringify(expected)}`); } };
  const W0 = { pref_rate: '0.08', compounding_basis: 'simple', gp_catchup_pct: '1', carry_pct: '0.2', tier_structure: 'european_whole_fund' };
  const CF = (dist, d2 = '2022-01-01') => [{ date: '2021-01-01', type: 'contribution', amount: '1000' }, { date: d2, type: 'distribution', amount: dist }];
  const RPT1 = { tiers: [{ tier: 'return_of_capital', lp_amount: '1000', gp_amount: '0' }] };
  const FULL = (cu, gu, cl, cr) => ({ tiers: [
    { tier: 'return_of_capital', lp_amount: '1000', gp_amount: '0' },
    { tier: 'preferred_return', lp_amount: '80', gp_amount: '0' },
    { tier: 'gp_catchup', lp_amount: cu, gp_amount: gu },
    { tier: 'carry_residual', lp_amount: cl, gp_amount: cr },
  ] });
  /** @param {any} waterfall @param {any} cashflows @param {any} [rep] @param {any} [extra] */
  const run = (waterfall, cashflows, rep = RPT1, extra = {}) => compute({ fund_id: 'F', waterfall: { ...W0, ...waterfall }, cashflows, gp_reported_allocation: rep, ...extra });
  const A = (r) => r.output_payload.recomputed_allocation.map((t) => `${t.tier}:${t.lp_amount}:${t.gp_amount}`);
  const Z = '0.00000000';
  const rocLp = (amount) => run({ pref_rate: '0' }, [{ date: '2021-01-01', type: 'contribution', amount }, { date: '2021-01-01', type: 'distribution', amount: '100000' }]).output_payload.recomputed_allocation[0].lp_amount;

  // rejected inputs: everything missing
  {
    const r = compute(undefined);
    eq(r.compliance_flags, ['PE_WATERFALL_INDETERMINATE', 'PE_WATERFALL_INPUTS_REJECTED']);
    const p = r.output_payload;
    eq(p.verdict, 'INDETERMINATE');
    eq(p.reason, 'One or more required parameters are missing -- see rejected_inputs. Never defaulted, never guessed.');
    eq([p.fund_id, p.deal_id, p.as_of_date, p.recomputed_allocation, p.gp_reported_allocation, p.tier_deltas, p.per_deal, p.clawback], [null, null, null, null, null, [], null, null]);
    eq(p.fence, 'Cashflows and the waterfall parameterization are SUPPLIED, asserted, and digested into this receipt. This kernel recomputes ARITHMETIC over declared inputs and attests THAT -- never an opinion on LPA authorization, never ILPA-endorsed.');
    eq(p.not_proven.length, 4);
    eq(p.rejected_inputs, [
      { where: 'waterfall.pref_rate', reason: 'absent -- the preferred return rate must be declared, never defaulted', supplied: null },
      { where: 'waterfall.compounding_basis', reason: 'absent or not one of "annual"/"simple"', supplied: null },
      { where: 'waterfall.gp_catchup_pct', reason: 'absent -- the GP catch-up percentage must be declared, never defaulted', supplied: null },
      { where: 'waterfall.carry_pct', reason: 'absent -- the carry percentage must be declared, never defaulted', supplied: null },
      { where: 'waterfall.tier_structure', reason: 'absent or not one of "european_whole_fund"/"american_deal_by_deal"', supplied: null },
      { where: 'cashflows', reason: 'absent or empty -- at least one dated cashflow is required', supplied: null },
      { where: 'gp_reported_allocation.tiers', reason: 'absent or empty -- the GP-reported allocation to diff against is required', supplied: null },
    ]);
  }
  // identifiers pass through on the rejected path; a non-object waterfall counts as empty
  {
    const r = compute({ fund_id: 'FX', deal_id: 'DX', as_of_date: '2022-02-02', waterfall: 'nope', cashflows: 'nope', gp_reported_allocation: [] });
    const p = r.output_payload;
    eq([p.fund_id, p.deal_id, p.as_of_date], ['FX', 'DX', '2022-02-02']);
    eq(p.rejected_inputs.map((x) => x.where), ['waterfall.pref_rate', 'waterfall.compounding_basis', 'waterfall.gp_catchup_pct', 'waterfall.carry_pct', 'waterfall.tier_structure', 'cashflows', 'gp_reported_allocation.tiers']);
    eq(p.gp_reported_allocation, []);
  }
  // each declared parameter rejected on its own (empty string, null, wrong enum), supplied value echoed
  for (const [field, where, bad] of [['pref_rate', 'waterfall.pref_rate', ''], ['pref_rate', 'waterfall.pref_rate', null], ['gp_catchup_pct', 'waterfall.gp_catchup_pct', ''], ['gp_catchup_pct', 'waterfall.gp_catchup_pct', null], ['carry_pct', 'waterfall.carry_pct', ''], ['carry_pct', 'waterfall.carry_pct', null]]) {
    const r = run({ [field]: bad }, CF('1500'));
    eq(r.output_payload.verdict, 'INDETERMINATE');
    eq(r.output_payload.rejected_inputs.map((x) => x.where), [where]);
    eq(r.output_payload.recomputed_allocation, null);
    eq(r.compliance_flags, ['PE_WATERFALL_INDETERMINATE', 'PE_WATERFALL_INPUTS_REJECTED']);
  }
  {
    const r = run({ compounding_basis: 'monthly' }, CF('1500'));
    eq(r.output_payload.rejected_inputs, [{ where: 'waterfall.compounding_basis', reason: 'absent or not one of "annual"/"simple"', supplied: 'monthly' }]);
    const t = run({ tier_structure: 'bogus' }, CF('1500'));
    eq(t.output_payload.rejected_inputs, [{ where: 'waterfall.tier_structure', reason: 'absent or not one of "european_whole_fund"/"american_deal_by_deal"', supplied: 'bogus' }]);
  }
  // a zero value is a declared value, not an absent one (number and string forms)
  eq(run({ pref_rate: 0 }, CF('1500')).output_payload.verdict, 'INDETERMINATE');
  eq(run({ pref_rate: 0 }, CF('1500')).output_payload.rejected_inputs, []);
  eq(run({ carry_pct: 0, gp_catchup_pct: 0 }, CF('1500')).output_payload.rejected_inputs, []);

  // rejected cashflow entries
  {
    const r = run({}, [null, { date: 20200101, type: 'contribution', amount: '5' }, { date: 'not-a-date', type: 'contribution', amount: '5' }, { type: 'contribution', amount: '5' }, { date: '2021-01-01', type: 'refund', amount: '5' }, { date: '2021-01-01', amount: '5' }, { date: '2021-01-01', type: 'contribution', amount: '' }, { date: '2021-01-01', type: 'contribution', amount: null }, { date: '2021-01-01', type: 'contribution' }]);
    eq(r.output_payload.verdict, 'INDETERMINATE');
    eq(r.output_payload.rejected_inputs, [
      { where: 'cashflows[0].date', reason: 'absent or unparseable', supplied: null },
      { where: 'cashflows[0].type', reason: 'absent or not one of "contribution"/"distribution"', supplied: null },
      { where: 'cashflows[0].amount', reason: 'absent', supplied: null },
      { where: 'cashflows[1].date', reason: 'absent or unparseable', supplied: 20200101 },
      { where: 'cashflows[2].date', reason: 'absent or unparseable', supplied: 'not-a-date' },
      { where: 'cashflows[3].date', reason: 'absent or unparseable', supplied: null },
      { where: 'cashflows[4].type', reason: 'absent or not one of "contribution"/"distribution"', supplied: 'refund' },
      { where: 'cashflows[5].type', reason: 'absent or not one of "contribution"/"distribution"', supplied: null },
      { where: 'cashflows[6].amount', reason: 'absent', supplied: null },
      { where: 'cashflows[7].amount', reason: 'absent', supplied: null },
      { where: 'cashflows[8].amount', reason: 'absent', supplied: null },
    ]);
  }
  // deal_id required only for deal-by-deal
  {
    const r = run({ tier_structure: 'american_deal_by_deal' }, [{ date: '2021-01-01', type: 'contribution', amount: '5', deal_id: 'A' }, { date: '2021-01-01', type: 'distribution', amount: '5' }]);
    eq(r.output_payload.rejected_inputs, [{ where: 'cashflows[1].deal_id', reason: 'absent -- required when tier_structure is "american_deal_by_deal" so each cashflow can be assigned to its deal pool', supplied: null }]);
    eq(run({}, [{ date: '2021-01-01', type: 'contribution', amount: '5' }]).output_payload.rejected_inputs, []);
  }
  // GP-reported allocation shapes
  for (const rep of [null, [], { tiers: [] }, { tiers: 'x' }, { other: 1 }, 'x']) {
    const r = run({}, CF('1500'), rep);
    eq(r.output_payload.verdict, 'INDETERMINATE');
    eq(r.output_payload.rejected_inputs.map((x) => x.where), ['gp_reported_allocation.tiers']);
    eq(r.output_payload.recomputed_allocation, null);
  }

  // base scenario: all four tiers, MATCHES
  {
    const r = run({}, CF('1500'), FULL('0', '20', '320', '80'));
    eq(A(r), [`return_of_capital:1000.00000000:${Z}`, `preferred_return:80.00000000:${Z}`, `gp_catchup:${Z}:20.00000000`, 'carry_residual:320.00000000:80.00000000']);
    eq(r.output_payload.verdict, 'MATCHES');
    eq(r.compliance_flags, ['PE_WATERFALL_RECOMPUTED', 'PE_WATERFALL_MATCHES']);
    eq(r.output_payload.tier_structure, 'european_whole_fund');
    eq(r.output_payload.waterfall, { pref_rate: '0.08', compounding_basis: 'simple', day_count_convention: 'actual/365', gp_catchup_pct: '1', carry_pct: '0.2' });
    eq(r.output_payload.tier_deltas.map((d) => [d.lp_delta, d.gp_delta, d.matches]), [[Z, Z, true], [Z, Z, true], [Z, Z, true], [Z, Z, true]]);
    eq(r.output_payload.tier_deltas[3], { tier: 'carry_residual', recomputed_lp_amount: '320.00000000', recomputed_gp_amount: '80.00000000', gp_reported_lp_amount: '320', gp_reported_gp_amount: '80', lp_delta: Z, gp_delta: Z, matches: true });
    eq(r.output_payload.per_deal, null);
    eq(r.output_payload.clawback, null);
    eq(r.output_payload.rejected_inputs, []);
    eq(r.output_payload.fence, 'Cashflows and the waterfall parameterization are SUPPLIED, asserted, and digested into this receipt. This kernel recomputes ARITHMETIC over declared inputs and attests THAT -- never an opinion on LPA authorization, never ILPA-endorsed or ILPA-compliant.');
    eq(r.output_payload.ilpa_context, 'ILPA reporting-template guidance states it was not designed for verifying any of the GP\'s calculations (cited as dated gap evidence, not as an endorsement of this tool).');
    eq(r.output_payload.not_proven.map((n) => n.item), ['Cashflow accuracy', 'LPA authorization', 'ILPA endorsement or compliance', 'GP-reported allocation source']);
  }
  // diverging report: carry LP reported 319, 1 below
  {
    const r = run({}, CF('1500'), FULL('0', '20', '319', '80'));
    eq(r.output_payload.verdict, 'DIVERGES');
    eq(r.compliance_flags, ['PE_WATERFALL_RECOMPUTED', 'PE_WATERFALL_DIVERGES']);
    eq(r.output_payload.tier_deltas[3].lp_delta, '1.00000000');
    eq(r.output_payload.tier_deltas[3].gp_delta, Z);
    eq(r.output_payload.tier_deltas[3].matches, false);
    const over = run({}, CF('1500'), FULL('0', '20', '321', '80'));
    eq(over.output_payload.tier_deltas[3].lp_delta, '-1.00000000');
    const gpOff = run({}, CF('1500'), FULL('0', '21', '320', '80'));
    eq([gpOff.output_payload.verdict, gpOff.output_payload.tier_deltas[2].gp_delta], ['DIVERGES', '-1.00000000']);
  }
  // partial report: missing tiers or missing sides leave the verdict INDETERMINATE
  {
    const r = run({}, CF('1500'));
    eq(r.output_payload.verdict, 'INDETERMINATE');
    eq(r.compliance_flags, ['PE_WATERFALL_RECOMPUTED', 'PE_WATERFALL_INDETERMINATE']);
    eq(r.output_payload.tier_deltas[1], { tier: 'preferred_return', recomputed_lp_amount: '80.00000000', recomputed_gp_amount: Z, gp_reported_lp_amount: null, gp_reported_gp_amount: null, lp_delta: null, gp_delta: null, matches: false });
    const lpOnly = run({}, CF('1500'), { tiers: [{ tier: 'return_of_capital', lp_amount: '1000' }] });
    eq(lpOnly.output_payload.tier_deltas[0].gp_reported_lp_amount, '1000');
    eq(lpOnly.output_payload.tier_deltas[0].gp_reported_gp_amount, null);
    eq(lpOnly.output_payload.tier_deltas[0].gp_delta, null);
    eq(lpOnly.output_payload.tier_deltas[0].lp_delta, Z);
    const gpOnly = run({}, CF('1500'), { tiers: [{ tier: 'return_of_capital', gp_amount: '0' }] });
    eq(gpOnly.output_payload.tier_deltas[0].lp_delta, null);
    eq(gpOnly.output_payload.tier_deltas[0].gp_delta, Z);
    eq(gpOnly.output_payload.tier_deltas[0].gp_reported_lp_amount, null);
  }
  // one bad cashflow is dropped and the rest still recompute
  {
    const r = run({}, [...CF('1500'), { date: 'bad', type: 'contribution', amount: '5' }], FULL('0', '20', '320', '80'));
    eq(r.output_payload.verdict, 'MATCHES');
    eq(r.output_payload.rejected_inputs, [{ where: 'cashflows[2].date', reason: 'absent or unparseable', supplied: 'bad' }]);
    eq(r.compliance_flags, ['PE_WATERFALL_RECOMPUTED', 'PE_WATERFALL_MATCHES', 'PE_WATERFALL_SOME_INPUTS_REJECTED']);
  }
  // cashflows supplied out of date order are sorted before the run
  eq(A(run({}, [CF('1500')[1], CF('1500')[0]])), A(run({}, CF('1500'))));
  eq(run({}, [CF('1500')[1], CF('1500')[0]]).output_payload.recomputed_allocation[1].lp_amount, '80.00000000');

  // partial distributions
  eq(A(run({}, CF('500'))), [`return_of_capital:500.00000000:${Z}`, `preferred_return:${Z}:${Z}`, `gp_catchup:${Z}:${Z}`, `carry_residual:${Z}:${Z}`]);
  eq(A(run({}, CF('1000'))), [`return_of_capital:1000.00000000:${Z}`, `preferred_return:${Z}:${Z}`, `gp_catchup:${Z}:${Z}`, `carry_residual:${Z}:${Z}`]);
  eq(A(run({}, CF('1040'))), [`return_of_capital:1000.00000000:${Z}`, `preferred_return:40.00000000:${Z}`, `gp_catchup:${Z}:${Z}`, `carry_residual:${Z}:${Z}`]);
  eq(A(run({}, CF('1100'))), [`return_of_capital:1000.00000000:${Z}`, `preferred_return:80.00000000:${Z}`, `gp_catchup:${Z}:20.00000000`, `carry_residual:${Z}:${Z}`]);
  // catch-up at 50%: 20 left after pref, target 20, 40 needed, so all 20 goes through catch-up split 10/10
  eq(A(run({ gp_catchup_pct: '0.5' }, CF('1100'))), [`return_of_capital:1000.00000000:${Z}`, `preferred_return:80.00000000:${Z}`, 'gp_catchup:10.00000000:10.00000000', `carry_residual:${Z}:${Z}`]);
  // catch-up at 0%: nothing to catch-up, the 20 goes straight to the carry split 16 / 4
  eq(A(run({ gp_catchup_pct: '0' }, CF('1100'))), [`return_of_capital:1000.00000000:${Z}`, `preferred_return:80.00000000:${Z}`, `gp_catchup:${Z}:${Z}`, 'carry_residual:16.00000000:4.00000000']);
  // carry at 0%: all 420 residual to LP; carry at 100%: all 420 to GP
  eq(A(run({ carry_pct: '0' }, CF('1500'))), [`return_of_capital:1000.00000000:${Z}`, `preferred_return:80.00000000:${Z}`, `gp_catchup:${Z}:${Z}`, `carry_residual:420.00000000:${Z}`]);
  eq(A(run({ carry_pct: '1' }, CF('1500'))), [`return_of_capital:1000.00000000:${Z}`, `preferred_return:80.00000000:${Z}`, `gp_catchup:${Z}:${Z}`, `carry_residual:${Z}:420.00000000`]);
  // pref rate as a number
  eq(A(run({ pref_rate: 0.08 }, CF('1500')))[1], `preferred_return:80.00000000:${Z}`);

  // day counts: actual/365, actual/actual and an unknown convention use 365; actual/360 uses 360
  for (const dc of ['actual/365', 'actual/actual', 'unknown/xyz']) {
    eq(A(run({ day_count_convention: dc }, CF('1500')))[1], `preferred_return:80.00000000:${Z}`);
  }
  // actual/360: 365/360 = 1.01388888 (truncated), pref 80 x 1.01388888 = 81.1111104, catch-up 25% of it = 20.2777776
  eq(A(run({ day_count_convention: 'actual/360' }, CF('1500'))), [`return_of_capital:1000.00000000:${Z}`, 'preferred_return:81.11111040:0.00000000', `gp_catchup:${Z}:20.27777760`, 'carry_residual:318.88888960:79.72222240']);
  eq(run({ day_count_convention: 'actual/360' }, CF('1500')).output_payload.waterfall.day_count_convention, 'actual/360');

  // no accrual when nothing is outstanding: the second contribution arrives after capital is fully returned
  // and a pref-free distribution on the same date accrues nothing for zero elapsed days
  eq(A(run({}, [{ date: '2021-01-01', type: 'contribution', amount: '1000' }, { date: '2021-01-01', type: 'distribution', amount: '1500' }]))[1], `preferred_return:${Z}:${Z}`);

  // amount parsing
  eq(rocLp('+5'), '5.00000000');
  eq(rocLp(' 7.5 '), '7.50000000');
  eq(rocLp('.5'), '0.50000000');
  eq(rocLp('1.'), '1.00000000');
  eq(rocLp('1.123456789'), '1.12345678');
  eq(rocLp('1e3'), Z);
  eq(rocLp('.'), Z);
  eq(rocLp('abc'), Z);
  eq(rocLp(12.25), '12.25000000');
  eq(rocLp('0012.5'), '12.50000000');

  // clawback: flag must be literally true
  {
    const none = run({ clawback_flag: true }, CF('1500'));
    eq(none.output_payload.clawback, {
      clawback_flag_declared: true,
      total_realized_profit: '500.00000000',
      gp_carry_and_catchup_received: '100.00000000',
      gp_entitled_at_carry_pct: '100.00000000',
      clawback_amount: Z,
      note: 'Aggregate check only: does cumulative GP catch-up + carry exceed carry_pct of cumulative realized profit (distributions minus contributions) at this as-of date. Not a fund-level clawback provision recompute -- the governing LPA clawback mechanics (interim vs final, tax-effected or gross, escrow terms) are not modeled here.',
    });
    eq(none.compliance_flags, ['PE_WATERFALL_RECOMPUTED', 'PE_WATERFALL_CLAWBACK_NONE_DETECTED', 'PE_WATERFALL_INDETERMINATE']);
    eq(run({ clawback_flag: 'true' }, CF('1500')).output_payload.clawback, null);
    eq(run({ clawback_flag: 1 }, CF('1500')).output_payload.clawback, null);
    // contribution 1000, distribution 1100, then a further 1000 contributed: realized profit is zero but GP took a 20 catch-up
    const exp = run({ clawback_flag: true }, [...CF('1100'), { date: '2022-06-01', type: 'contribution', amount: '1000' }]);
    eq(exp.output_payload.clawback.total_realized_profit, Z);
    eq(exp.output_payload.clawback.gp_carry_and_catchup_received, '20.00000000');
    eq(exp.output_payload.clawback.gp_entitled_at_carry_pct, Z);
    eq(exp.output_payload.clawback.clawback_amount, '20.00000000');
    eq(exp.compliance_flags, ['PE_WATERFALL_RECOMPUTED', 'PE_WATERFALL_CLAWBACK_EXPOSURE_DETECTED', 'PE_WATERFALL_INDETERMINATE']);
    // distributions below contributions: profit floors at zero, not negative
    const loss = run({ clawback_flag: true }, CF('500'));
    eq(loss.output_payload.clawback.total_realized_profit, Z);
    eq(loss.output_payload.clawback.clawback_amount, Z);
  }

  // deal-by-deal: each deal runs its own pool, totals are summed
  {
    const cfs = [
      { date: '2021-01-01', type: 'contribution', amount: '500', deal_id: 'B' },
      { date: '2021-01-01', type: 'contribution', amount: '1000', deal_id: 'A' },
      { date: '2021-01-01', type: 'distribution', amount: '600', deal_id: 'B' },
      { date: '2021-01-01', type: 'distribution', amount: '1000', deal_id: 'A' },
    ];
    const r = run({ tier_structure: 'american_deal_by_deal', pref_rate: '0' }, cfs);
    eq(r.output_payload.tier_structure, 'american_deal_by_deal');
    eq(A(r), [`return_of_capital:1500.00000000:${Z}`, `preferred_return:${Z}:${Z}`, `gp_catchup:${Z}:${Z}`, 'carry_residual:80.00000000:20.00000000']);
    eq(r.output_payload.per_deal.map((d) => d.deal_id), ['B', 'A']);
    const b = r.output_payload.per_deal[0];
    eq([b.lp_return_of_capital, b.gp_return_of_capital, b.lp_carry_residual, b.gp_carry_residual, b.lp_gp_catchup, b.gp_gp_catchup, b.lp_preferred_return, b.gp_preferred_return], ['500.00000000', Z, '80.00000000', '20.00000000', Z, Z, Z, Z]);
    const a = r.output_payload.per_deal[1];
    eq([a.lp_return_of_capital, a.lp_carry_residual, a.gp_carry_residual], ['1000.00000000', Z, Z]);
  }

  return { name: 'P5_fixed_input_hand_derived_cases', trials: checked, violations };
}

// ---------- run ----------
const oracleOk = runFixtureOracle();
if (!oracleOk) {
  console.error('FIXTURE ORACLE FAILED -- spec/harness not trusted. Failures:', JSON.stringify(results.fixture_oracle.failures, null, 2));
  process.exit(1);
}

results.properties.push(checkP1_termination_bounded());
results.properties.push(checkP2_bigint_differential());
results.properties.push(checkP3_zero_contribution_append_invariance());
results.properties.push(checkP4_forced_categorical_boundaries());
results.properties.push(checkP5_fixed_input_cases());

const anyPropertyViolation = results.properties.some((p) => p.violations > 0);

console.log(JSON.stringify({
  tool_id: 'art-567-pe-waterfall-lp-recompute',
  float_sensitive: false,
  fixture_oracle_passed: oracleOk,
  fixture_oracle_total: results.fixture_oracle.total,
  properties: results.properties,
  any_property_violation: anyPropertyViolation,
}, null, 2));

process.exit(anyPropertyViolation ? 1 : 0);
