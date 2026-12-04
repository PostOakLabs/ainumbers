// Target: art-365-compute-globe-topup-tax
// Mechanical proof model; no human wrote the spec.
//
// One jurisdiction row is modelled exactly. The driver resolves the parent
// safe-harbour gate, the payroll-rate table default and the cross-row sums,
// then calls TwinCompute once per row. Every money or rate input is an integer
// in micro units (value times 1000000); NO float types anywhere.
// utpr_collected is pinned to zero because that is what the kernel assigns.

const SCALE: int := 1000000
const ASSETS_RATE_U: int := 50000
const MIN_RATE_U: int := 150000

function max0(x: int): int
{
  if x > 0 then x else 0
}

function minInt(a: int, b: int): int
{
  if a <= b then a else b
}

function r6mul(a: int, b: int): int
{
  (a * b + SCALE / 2) / SCALE
}

function r6div(a: int, b: int): int
{
  if b <= 0 then 0 else (a * SCALE + b / 2) / b
}

function r6rate(min_u: int, taxes_u: int, income_u: int): int
{
  if income_u <= 0 then 0 else (min_u * income_u - taxes_u * SCALE + income_u / 2) / income_u
}

function sbieOf(payroll_u: int, assets_u: int, payroll_rate_u: int): int
{
  (payroll_u * payroll_rate_u + assets_u * ASSETS_RATE_U + SCALE / 2) / SCALE
}

lemma SbieOfSample()
  ensures sbieOf(200000000, 300000000, 94000) == 33800000
  ensures sbieOf(80000000, 100000000, 94000) == 12520000
  ensures sbieOf(60000000, 120000000, 94000) == 11640000
{
}

lemma RoundingSamples()
  ensures r6div(70000000, 500000000) == 140000
  ensures r6rate(150000, 70000000, 500000000) == 10000
  ensures r6mul(466200000, 10000) == 4662000
  ensures r6div(108000000, 850000000) == 127059
{
}

datatype Row = Row(
  sbie: int,
  income_net_sbie: int,
  etr_rounded: int,
  below_min: bool,
  top_up_rate: int,
  top_up_amount: int,
  qdmtt_collected: int,
  iir_collected: int,
  utpr_collected: int
)

method TwinCompute(
  income_u: int, taxes_u: int, payroll_u: int, assets_u: int,
  payroll_rate_u: int, qdmtt_enacted: bool, qdmtt_rate_u: int,
  sbs_applies: bool
) returns (o: Row)
  requires income_u >= 0 && taxes_u >= 0 && payroll_u >= 0 && assets_u >= 0
  requires 0 <= payroll_rate_u <= SCALE
  requires 0 <= qdmtt_rate_u <= SCALE
  // SPEC S1
  ensures o.sbie == sbieOf(payroll_u, assets_u, payroll_rate_u)
  // SPEC S2
  ensures o.income_net_sbie == max0(income_u - o.sbie)
  // SPEC S3
  ensures o.etr_rounded == (if income_u > 0 then r6div(taxes_u, income_u) else 0)
  // SPEC S4
  ensures o.below_min == (income_u > 0 && taxes_u * 100 < 15 * income_u)
  // SPEC S5
  ensures o.top_up_rate == (if o.below_min then r6rate(150000, taxes_u, income_u) else 0)
  // SPEC S6
  ensures o.top_up_amount == r6mul(o.income_net_sbie, o.top_up_rate)
  // SPEC S7
  ensures o.qdmtt_collected == (if qdmtt_enacted then minInt(o.top_up_amount, r6mul(o.income_net_sbie, qdmtt_rate_u)) else 0)
  // SPEC S8
  ensures o.iir_collected == (if sbs_applies then 0 else max0(o.top_up_amount - o.qdmtt_collected))
  // SPEC S9
  ensures o.utpr_collected == 0
  // SPEC S10
  ensures sbs_applies ==> o.qdmtt_collected == (if qdmtt_enacted then minInt(o.top_up_amount, r6mul(o.income_net_sbie, qdmtt_rate_u)) else 0)
{
  var sb := sbieOf(payroll_u, assets_u, payroll_rate_u);
  var net := max0(income_u - sb);
  var etr := if income_u > 0 then r6div(taxes_u, income_u) else 0;
  var below := income_u > 0 && taxes_u * 100 < 15 * income_u;
  var rate := if below then r6rate(150000, taxes_u, income_u) else 0;
  var amount := r6mul(net, rate);
  var qdmtt := if qdmtt_enacted then minInt(amount, r6mul(net, qdmtt_rate_u)) else 0;
  var iir := if sbs_applies then 0 else max0(amount - qdmtt);
  o := Row(sb, net, etr, below, rate, amount, qdmtt, iir, 0);
}

method AssertSpec()
{
  var a := TwinCompute(500000000, 70000000, 200000000, 300000000, 94000, true, 150000, false);
  assert a.sbie == 33800000;
  assert a.income_net_sbie == 466200000;
  assert a.etr_rounded == 140000;
  assert a.below_min;
  assert a.top_up_rate == 10000;
  assert a.top_up_amount == 4662000;
  assert a.qdmtt_collected == 4662000;
  assert a.iir_collected == 0;
  assert a.utpr_collected == 0;

  var b := TwinCompute(150000000, 18000000, 60000000, 120000000, 94000, false, 0, true);
  assert b.sbie == 11640000;
  assert b.top_up_amount == 4150800;
  assert b.qdmtt_collected == 0;
  assert b.iir_collected == 0;
  assert b.utpr_collected == 0;
  SbieOfSample();
  RoundingSamples();
}

// The legacy TwinCompute above is unchanged because its frozen SPEC clauses
// name the three argument function sbieOf. The driver calls the rate aware
// method below, which carries the kernel assets rate and the zero income
// branch inside the model.

function sbieOfRate(payroll_u: int, assets_u: int, payroll_rate_u: int, assets_rate_u: int): int
{
  (payroll_u * payroll_rate_u + assets_u * assets_rate_u + SCALE / 2) / SCALE
}

function zeroIncomeTopUpRate(): int
{
  150000
}

datatype RowAtRate = RowAtRate(
  sbie: int,
  income_net_sbie: int,
  etr_rounded: int,
  below_min: bool,
  top_up_rate: int,
  top_up_amount: int,
  qdmtt_collected: int,
  iir_collected: int,
  utpr_collected: int
)

method TwinComputeAtRate(
  income_u: int, taxes_u: int, payroll_u: int, assets_u: int,
  payroll_rate_u: int, assets_rate_u: int,
  qdmtt_enacted: bool, qdmtt_rate_u: int,
  sbs_applies: bool
) returns (o: RowAtRate)
  requires income_u >= 0 && taxes_u >= 0 && payroll_u >= 0 && assets_u >= 0
  requires 0 <= payroll_rate_u <= SCALE && 0 <= assets_rate_u <= SCALE
  requires 0 <= qdmtt_rate_u <= SCALE
  // SPEC R1
  ensures o.sbie == sbieOfRate(payroll_u, assets_u, payroll_rate_u, assets_rate_u)
  // SPEC R2
  ensures o.income_net_sbie == max0(income_u - o.sbie)
  // SPEC R3
  ensures o.etr_rounded == (if income_u > 0 then r6div(taxes_u, income_u) else 0)
  // SPEC R4
  ensures o.below_min == (if income_u == 0 then true else taxes_u * 100 < 15 * income_u)
  // SPEC R5
  ensures o.top_up_rate == (if o.below_min then (if income_u == 0 then zeroIncomeTopUpRate() else r6rate(150000, taxes_u, income_u)) else 0)
  // SPEC R6
  ensures o.top_up_amount == r6mul(o.income_net_sbie, o.top_up_rate)
  // SPEC R7
  ensures o.qdmtt_collected == (if qdmtt_enacted then minInt(o.top_up_amount, r6mul(o.income_net_sbie, qdmtt_rate_u)) else 0)
  // SPEC R8
  ensures o.iir_collected == (if sbs_applies then 0 else max0(o.top_up_amount - o.qdmtt_collected))
  // SPEC R9
  ensures o.utpr_collected == 0
{
  var sb := sbieOfRate(payroll_u, assets_u, payroll_rate_u, assets_rate_u);
  var net := max0(income_u - sb);
  var etr := if income_u > 0 then r6div(taxes_u, income_u) else 0;
  var below := if income_u == 0 then true else taxes_u * 100 < 15 * income_u;
  var rate := if !below then 0 else (if income_u == 0 then zeroIncomeTopUpRate() else r6rate(150000, taxes_u, income_u));
  var amount := r6mul(net, rate);
  var qdmtt := if qdmtt_enacted then minInt(amount, r6mul(net, qdmtt_rate_u)) else 0;
  var iir := if sbs_applies then 0 else max0(amount - qdmtt);
  o := RowAtRate(sb, net, etr, below, rate, amount, qdmtt, iir, 0);
}

method AssertSpecAtRate()
{
  var d := TwinComputeAtRate(500000000, 70000000, 200000000, 300000000, 94000, 74000, true, 150000, false);
  assert d.sbie == 41000000;
  assert d.income_net_sbie == 459000000;
  assert d.etr_rounded == 140000;
  assert d.below_min;
  assert d.top_up_rate == 10000;
  assert d.top_up_amount == 4590000;
  assert d.qdmtt_collected == 4590000;
  assert d.iir_collected == 0;

  var z := TwinComputeAtRate(0, 0, 200000000, 300000000, 94000, 74000, false, 0, false);
  assert z.sbie == 41000000;
  assert z.income_net_sbie == 0;
  assert z.below_min;
  assert z.top_up_rate == 150000;
  assert z.top_up_amount == 0;
  assert z.qdmtt_collected == 0;
  assert z.iir_collected == 0;
  assert z.utpr_collected == 0;
}
