// GloBE substance-based income exclusion (SBIE) and jurisdictional top-up tax model.

type PosInt = x: int | x > 0 witness 1
datatype Rat = Rat(num: int, den: PosInt)
datatype OptRat = NoRat | SomeRat(r: Rat)
datatype OptBool = NoBool | SomeBool(b: bool)

datatype RateRowIn = RateRowIn(
  has_row: bool,
  year: OptRat,
  payroll_rate: OptRat,
  tangible_asset_rate: OptRat
)

datatype Input = Input(
  payroll_costs: OptRat,
  tangible_asset_carrying_value: OptRat,
  target_year: OptRat,
  policy_rate_table: seq<RateRowIn>,
  globe_income: OptRat,
  top_up_tax_percentage: OptRat,
  qdmtt_paid: OptRat
)

datatype Output = Output(
  target_year: Rat,
  rate_row_found: bool,
  refused: bool,
  refusal_error: string,
  payroll_rate: OptRat,
  tangible_asset_rate: OptRat,
  payroll_component: OptRat,
  tangible_asset_component: OptRat,
  sbie: OptRat,
  globe_income: Rat,
  excess_profit: OptRat,
  top_up_tax_percentage: Rat,
  top_up_tax: OptRat,
  qdmtt_paid: Rat,
  qdmtt_over_collection: OptBool,
  jurisdictional_top_up: OptRat
)

const REFUSAL_MISSING_ROW: string := "SBIE_RATE_ROW_MISSING"

function RatOrZero(x: OptRat): Rat
{
  if x.NoRat? then Rat(0, 1) else x.r
}

function ClampNonNeg(x: OptRat): Rat
{
  if x.NoRat? || x.r.num < 0 then Rat(0, 1) else x.r
}

predicate RatEq(a: Rat, b: Rat)
{
  a.num * b.den == b.num * a.den
}

predicate RatGt(a: Rat, b: Rat)
{
  a.num * b.den > b.num * a.den
}

function RatAdd(a: Rat, b: Rat): Rat
{
  Rat(a.num * b.den + b.num * a.den, a.den * b.den)
}

function RatSub(a: Rat, b: Rat): Rat
{
  Rat(a.num * b.den - b.num * a.den, a.den * b.den)
}

function RatMul(a: Rat, b: Rat): Rat
{
  Rat(a.num * b.num, a.den * b.den)
}

function RatMaxZero(a: Rat): Rat
{
  if a.num < 0 then Rat(0, 1) else a
}

function FindRateRowIndex(table: seq<RateRowIn>, targetYear: Rat): int
{
  if |table| == 0 then -1
  else if table[0].has_row && table[0].year.SomeRat? && RatEq(table[0].year.r, targetYear) then 0
  else
    var r := FindRateRowIndex(table[1..], targetYear);
    if r == -1 then -1 else r + 1
}

lemma LemmaFindRateRowBounds(table: seq<RateRowIn>, targetYear: Rat)
  ensures -1 <= FindRateRowIndex(table, targetYear) < |table|
{
  if |table| > 0 && !(table[0].has_row && table[0].year.SomeRat? && RatEq(table[0].year.r, targetYear)) {
    LemmaFindRateRowBounds(table[1..], targetYear);
  }
}

method {:isolate_assertions} TwinCompute(inp: Input) returns (o: Output)
  ensures o.target_year == RatOrZero(inp.target_year)
  ensures o.globe_income == RatOrZero(inp.globe_income)
  ensures o.top_up_tax_percentage == ClampNonNeg(inp.top_up_tax_percentage)
  ensures o.qdmtt_paid == ClampNonNeg(inp.qdmtt_paid)
  ensures o.rate_row_found == (FindRateRowIndex(inp.policy_rate_table, o.target_year) >= 0)
  ensures o.refused == !o.rate_row_found
  ensures o.refused ==> (o.refusal_error == REFUSAL_MISSING_ROW && o.payroll_rate == NoRat && o.tangible_asset_rate == NoRat && o.payroll_component == NoRat && o.tangible_asset_component == NoRat && o.sbie == NoRat && o.excess_profit == NoRat && o.top_up_tax == NoRat && o.qdmtt_over_collection == NoBool && o.jurisdictional_top_up == NoRat)
  ensures !o.refused ==> (0 <= FindRateRowIndex(inp.policy_rate_table, o.target_year) < |inp.policy_rate_table| && o.refusal_error == "")
  ensures !o.refused ==> (var idx := FindRateRowIndex(inp.policy_rate_table, o.target_year); 0 <= idx < |inp.policy_rate_table| && o.payroll_rate == SomeRat(ClampNonNeg(inp.policy_rate_table[idx].payroll_rate)) && o.tangible_asset_rate == SomeRat(ClampNonNeg(inp.policy_rate_table[idx].tangible_asset_rate)))
  ensures !o.refused ==> (o.payroll_rate.SomeRat? && o.tangible_asset_rate.SomeRat? && o.payroll_component == SomeRat(RatMul(ClampNonNeg(inp.payroll_costs), o.payroll_rate.r)) && o.tangible_asset_component == SomeRat(RatMul(ClampNonNeg(inp.tangible_asset_carrying_value), o.tangible_asset_rate.r)))
  ensures !o.refused ==> (o.payroll_component.SomeRat? && o.tangible_asset_component.SomeRat? && o.sbie == SomeRat(RatAdd(o.payroll_component.r, o.tangible_asset_component.r)))
  ensures !o.refused ==> (o.sbie.SomeRat? && o.excess_profit == SomeRat(RatMaxZero(RatSub(o.globe_income, o.sbie.r))))
  ensures !o.refused ==> (o.excess_profit.SomeRat? && o.top_up_tax == SomeRat(RatMul(o.excess_profit.r, o.top_up_tax_percentage)))
  ensures !o.refused ==> (o.top_up_tax.SomeRat? && o.qdmtt_over_collection == SomeBool(RatGt(o.qdmtt_paid, o.top_up_tax.r)))
  ensures !o.refused ==> (o.top_up_tax.SomeRat? && o.jurisdictional_top_up == SomeRat(RatMaxZero(RatSub(o.top_up_tax.r, o.qdmtt_paid))))
{
  var payrollCosts := if inp.payroll_costs.NoRat? || inp.payroll_costs.r.num < 0 then Rat(0, 1) else inp.payroll_costs.r;
  var tangibleVal := if inp.tangible_asset_carrying_value.NoRat? || inp.tangible_asset_carrying_value.r.num < 0 then Rat(0, 1) else inp.tangible_asset_carrying_value.r;
  var targetYear := if inp.target_year.NoRat? then Rat(0, 1) else inp.target_year.r;
  var globeInc := if inp.globe_income.NoRat? then Rat(0, 1) else inp.globe_income.r;
  var topUpPct := if inp.top_up_tax_percentage.NoRat? || inp.top_up_tax_percentage.r.num < 0 then Rat(0, 1) else inp.top_up_tax_percentage.r;
  var qdmttPaid := if inp.qdmtt_paid.NoRat? || inp.qdmtt_paid.r.num < 0 then Rat(0, 1) else inp.qdmtt_paid.r;

  LemmaFindRateRowBounds(inp.policy_rate_table, targetYear);
  var idx := FindRateRowIndex(inp.policy_rate_table, targetYear);
  if idx < 0 {
    o := Output(
      targetYear, false, true, REFUSAL_MISSING_ROW,
      NoRat, NoRat, NoRat, NoRat, NoRat,
      globeInc, NoRat, topUpPct, NoRat, qdmttPaid, NoBool, NoRat
    );
    return;
  }

  var row := inp.policy_rate_table[idx];
  var pr := if row.payroll_rate.NoRat? || row.payroll_rate.r.num < 0 then Rat(0, 1) else row.payroll_rate.r;
  var tr := if row.tangible_asset_rate.NoRat? || row.tangible_asset_rate.r.num < 0 then Rat(0, 1) else row.tangible_asset_rate.r;

  var pComp := Rat(payrollCosts.num * pr.num, payrollCosts.den * pr.den);
  var tComp := Rat(tangibleVal.num * tr.num, tangibleVal.den * tr.den);
  var sbie := Rat(pComp.num * tComp.den + tComp.num * pComp.den, pComp.den * tComp.den);

  var diffInc := Rat(globeInc.num * sbie.den - sbie.num * globeInc.den, globeInc.den * sbie.den);
  var excess := if diffInc.num < 0 then Rat(0, 1) else diffInc;

  var topUp := Rat(excess.num * topUpPct.num, excess.den * topUpPct.den);
  var overColl := qdmttPaid.num * topUp.den > topUp.num * qdmttPaid.den;

  var diffTop := Rat(topUp.num * qdmttPaid.den - qdmttPaid.num * topUp.den, topUp.den * qdmttPaid.den);
  var finalTop := if diffTop.num < 0 then Rat(0, 1) else diffTop;

  o := Output(
    targetYear, true, false, "",
    SomeRat(pr), SomeRat(tr), SomeRat(pComp), SomeRat(tComp), SomeRat(sbie),
    globeInc, SomeRat(excess), topUpPct, SomeRat(topUp), qdmttPaid,
    SomeBool(overColl), SomeRat(finalTop)
  );
}

method TwinComputeFull(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
}

method AssertSpec(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
  assert o.target_year == RatOrZero(inp.target_year);
  assert o.globe_income == RatOrZero(inp.globe_income);
  assert o.top_up_tax_percentage == ClampNonNeg(inp.top_up_tax_percentage);
  assert o.qdmtt_paid == ClampNonNeg(inp.qdmtt_paid);
  assert o.rate_row_found == (FindRateRowIndex(inp.policy_rate_table, o.target_year) >= 0);
  assert o.refused == !o.rate_row_found;
  if o.refused {
    assert o.refusal_error == REFUSAL_MISSING_ROW && o.payroll_rate == NoRat && o.tangible_asset_rate == NoRat && o.payroll_component == NoRat && o.tangible_asset_component == NoRat && o.sbie == NoRat && o.excess_profit == NoRat && o.top_up_tax == NoRat && o.qdmtt_over_collection == NoBool && o.jurisdictional_top_up == NoRat;
  } else {
    var idx := FindRateRowIndex(inp.policy_rate_table, o.target_year);
    assert o.refusal_error == "";
    assert o.payroll_rate == SomeRat(ClampNonNeg(inp.policy_rate_table[idx].payroll_rate));
    assert o.tangible_asset_rate == SomeRat(ClampNonNeg(inp.policy_rate_table[idx].tangible_asset_rate));
    assert o.payroll_component == SomeRat(RatMul(ClampNonNeg(inp.payroll_costs), o.payroll_rate.r));
    assert o.tangible_asset_component == SomeRat(RatMul(ClampNonNeg(inp.tangible_asset_carrying_value), o.tangible_asset_rate.r));
    assert o.sbie == SomeRat(RatAdd(o.payroll_component.r, o.tangible_asset_component.r));
    assert o.excess_profit == SomeRat(RatMaxZero(RatSub(o.globe_income, o.sbie.r)));
    assert o.top_up_tax == SomeRat(RatMul(o.excess_profit.r, o.top_up_tax_percentage));
    assert o.qdmtt_over_collection == SomeBool(RatGt(o.qdmtt_paid, o.top_up_tax.r));
    assert o.jurisdictional_top_up == SomeRat(RatMaxZero(RatSub(o.top_up_tax.r, o.qdmtt_paid)));
  }
}

lemma WitnessConstantsAndHelpers()
  ensures REFUSAL_MISSING_ROW == "SBIE_RATE_ROW_MISSING"
  ensures RatOrZero(NoRat) == Rat(0, 1) && RatOrZero(SomeRat(Rat(-5, 1))) == Rat(-5, 1)
  ensures ClampNonNeg(SomeRat(Rat(-1, 2))) == Rat(0, 1) && ClampNonNeg(SomeRat(Rat(0, 2))) == Rat(0, 2)
  ensures RatEq(Rat(2025, 1), Rat(4050, 2)) && !RatEq(Rat(2025, 1), Rat(2024, 1))
  ensures RatGt(Rat(3, 2), Rat(1, 1)) && !RatGt(Rat(1, 1), Rat(1, 1))
  ensures RatMaxZero(Rat(-3, 2)) == Rat(0, 1) && RatMaxZero(Rat(3, 2)) == Rat(3, 2)
{}

lemma WitnessRateLookup()
  ensures FindRateRowIndex([RateRowIn(true, SomeRat(Rat(2024, 1)), SomeRat(Rat(1, 10)), SomeRat(Rat(8, 100))), RateRowIn(true, SomeRat(Rat(2025, 1)), SomeRat(Rat(96, 1000)), SomeRat(Rat(74, 1000)))], Rat(2025, 1)) == 1
  ensures FindRateRowIndex([RateRowIn(true, SomeRat(Rat(2024, 1)), SomeRat(Rat(1, 10)), SomeRat(Rat(8, 100)))], Rat(2031, 1)) == -1
  ensures FindRateRowIndex([RateRowIn(true, SomeRat(Rat(0, 1)), SomeRat(Rat(1, 10)), SomeRat(Rat(8, 100)))], RatOrZero(NoRat)) == 0
{}

// Restates every proved property of TwinCompute.
method AssertEveryProperty(inp: Input)
{
  var o := TwinCompute(inp);
  assert o.target_year == RatOrZero(inp.target_year);
  assert o.globe_income == RatOrZero(inp.globe_income);
  assert o.top_up_tax_percentage == ClampNonNeg(inp.top_up_tax_percentage);
  assert o.qdmtt_paid == ClampNonNeg(inp.qdmtt_paid);
  assert o.rate_row_found == (FindRateRowIndex(inp.policy_rate_table, o.target_year) >= 0);
  assert o.refused == !o.rate_row_found;
  assert o.refused ==> (o.refusal_error == REFUSAL_MISSING_ROW && o.payroll_rate == NoRat && o.tangible_asset_rate == NoRat && o.payroll_component == NoRat && o.tangible_asset_component == NoRat && o.sbie == NoRat && o.excess_profit == NoRat && o.top_up_tax == NoRat && o.qdmtt_over_collection == NoBool && o.jurisdictional_top_up == NoRat);
  assert !o.refused ==> (0 <= FindRateRowIndex(inp.policy_rate_table, o.target_year) < |inp.policy_rate_table| && o.refusal_error == "");
  assert !o.refused ==> (var idx := FindRateRowIndex(inp.policy_rate_table, o.target_year); 0 <= idx < |inp.policy_rate_table| && o.payroll_rate == SomeRat(ClampNonNeg(inp.policy_rate_table[idx].payroll_rate)) && o.tangible_asset_rate == SomeRat(ClampNonNeg(inp.policy_rate_table[idx].tangible_asset_rate)));
  assert !o.refused ==> (o.payroll_rate.SomeRat? && o.tangible_asset_rate.SomeRat? && o.payroll_component == SomeRat(RatMul(ClampNonNeg(inp.payroll_costs), o.payroll_rate.r)) && o.tangible_asset_component == SomeRat(RatMul(ClampNonNeg(inp.tangible_asset_carrying_value), o.tangible_asset_rate.r)));
  assert !o.refused ==> (o.payroll_component.SomeRat? && o.tangible_asset_component.SomeRat? && o.sbie == SomeRat(RatAdd(o.payroll_component.r, o.tangible_asset_component.r)));
  assert !o.refused ==> (o.sbie.SomeRat? && o.excess_profit == SomeRat(RatMaxZero(RatSub(o.globe_income, o.sbie.r))));
  assert !o.refused ==> (o.excess_profit.SomeRat? && o.top_up_tax == SomeRat(RatMul(o.excess_profit.r, o.top_up_tax_percentage)));
  assert !o.refused ==> (o.top_up_tax.SomeRat? && o.qdmtt_over_collection == SomeBool(RatGt(o.qdmtt_paid, o.top_up_tax.r)));
  assert !o.refused ==> (o.top_up_tax.SomeRat? && o.jurisdictional_top_up == SomeRat(RatMaxZero(RatSub(o.top_up_tax.r, o.qdmtt_paid))));
}
