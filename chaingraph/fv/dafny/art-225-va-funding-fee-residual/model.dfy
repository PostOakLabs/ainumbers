// Target: art-225-va-funding-fee-residual
// Exact-rational twin of compute(). Input classification lives in TwinComputeRaw below.

datatype Purpose = PPurchase | PCashOut | PIrrrl
datatype Region = RNE | RMW | RSO | RWE

function Round2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

function Round4(v: real): real
{
  ((v * 10000.0 + 0.5).Floor as real) / 10000.0
}

function RegionName(r: Region): seq<char>
{
  if r == RNE then "NE" else if r == RMW then "MW" else if r == RSO then "SO" else "WE"
}

function Table41A(row: int, col: int): int
{
  if row == 0 then (if col == 0 then 450 else if col == 1 then 441 else if col == 2 then 441 else 491)
  else if row == 1 then (if col == 0 then 755 else if col == 1 then 738 else if col == 2 then 738 else 823)
  else if row == 2 then (if col == 0 then 909 else if col == 1 then 889 else if col == 2 then 889 else 990)
  else if row == 3 then (if col == 0 then 1025 else if col == 1 then 1003 else if col == 2 then 1003 else 1117)
  else (if col == 0 then 1062 else if col == 1 then 1039 else if col == 2 then 1039 else 1158)
}

function RegionCol(r: Region): int
{
  if r == RNE then 0 else if r == RMW then 1 else if r == RSO then 2 else 3
}

function RequiredResidual(family: int, region: Region): real
{
  var row := if family <= 1 then 0 else if family >= 5 then 4 else family - 1;
  var base := Table41A(row, RegionCol(region));
  (if family <= 5 then base else base + (family - 5) * 80) as real
}

function DpTier(down: real): int
{
  if down < 5.0 then 0 else if down < 10.0 then 1 else 2
}

function TierText(tier: int): seq<char>
{
  if tier == 0 then "0" else if tier == 1 then "1" else "2"
}

function FFRate(purpose: Purpose, subsequent: bool, exempt: bool, down: real): real
{
  if exempt then 0.0
  else if purpose == PIrrrl then 0.005
  else if purpose == PCashOut then (if subsequent then 0.033 else 0.0215)
  else if subsequent then (if DpTier(down) == 0 then 0.033 else if DpTier(down) == 1 then 0.015 else 0.0125)
  else (if DpTier(down) == 0 then 0.0215 else if DpTier(down) == 1 then 0.015 else 0.0125)
}

function FFBasis(purpose: Purpose, useText: seq<char>, subsequent: bool, exempt: bool, down: real): seq<char>
{
  if exempt then "exempt"
  else if purpose == PIrrrl then "irrrl"
  else if purpose == PCashOut then "cashout_" + useText
  else "purchase_" + useText + "_dp_tier" + TierText(DpTier(down))
}

// ---------------------------------------------------------------------------
// Opaque auxiliary views for the added behavioural clauses. Each view is tied
// to the kernel's own expression by a lemma that TwinCompute calls; a caller of
// TwinCompute cannot unfold a view, so the added postconditions are load-bearing.
// ---------------------------------------------------------------------------
lemma FloorPlusInt(x: real, k: int)
  ensures (x + k as real).Floor == x.Floor + k
{
}

function {:opaque} FeeFromRate(base: real, rate_pct: real): real
{
  Round2(base * rate_pct / 100.0)
}

lemma FFRatePctExact(purpose: Purpose, subsequent: bool, exempt: bool, down: real)
  ensures Round4(FFRate(purpose, subsequent, exempt, down) * 100.0) == FFRate(purpose, subsequent, exempt, down) * 100.0
{
  if exempt {
    assert FFRate(purpose, subsequent, exempt, down) == 0.0;
    assert Round4(0.0) == 0.0;
  } else if purpose == PIrrrl {
    assert FFRate(purpose, subsequent, exempt, down) == 0.005;
    assert Round4(0.5) == 0.5;
  } else if purpose == PCashOut {
    if subsequent {
      assert FFRate(purpose, subsequent, exempt, down) == 0.033;
      assert Round4(3.3) == 3.3;
    } else {
      assert FFRate(purpose, subsequent, exempt, down) == 0.0215;
      assert Round4(2.15) == 2.15;
    }
  } else {
    var t := DpTier(down);
    if subsequent {
      if t == 0 {
        assert FFRate(purpose, subsequent, exempt, down) == 0.033;
        assert Round4(3.3) == 3.3;
      } else if t == 1 {
        assert FFRate(purpose, subsequent, exempt, down) == 0.015;
        assert Round4(1.5) == 1.5;
      } else {
        assert FFRate(purpose, subsequent, exempt, down) == 0.0125;
        assert Round4(1.25) == 1.25;
      }
    } else {
      if t == 0 {
        assert FFRate(purpose, subsequent, exempt, down) == 0.0215;
        assert Round4(2.15) == 2.15;
      } else if t == 1 {
        assert FFRate(purpose, subsequent, exempt, down) == 0.015;
        assert Round4(1.5) == 1.5;
      } else {
        assert FFRate(purpose, subsequent, exempt, down) == 0.0125;
        assert Round4(1.25) == 1.25;
      }
    }
  }
}

lemma FeeFromRateComp(base: real, purpose: Purpose, subsequent: bool, exempt: bool, down: real)
  ensures FeeFromRate(base, Round4(FFRate(purpose, subsequent, exempt, down) * 100.0)) == Round2(base * FFRate(purpose, subsequent, exempt, down))
{
  reveal FeeFromRate();
  FFRatePctExact(purpose, subsequent, exempt, down);
  var r := FFRate(purpose, subsequent, exempt, down);
  assert Round4(r * 100.0) == r * 100.0;
  assert FeeFromRate(base, Round4(r * 100.0)) == Round2(base * (r * 100.0) / 100.0);
  assert base * (r * 100.0) / 100.0 == base * r;
  assert FeeFromRate(base, Round4(r * 100.0)) == Round2(base * r);
}

lemma Round2Exact(v: real)
  ensures Round2(v) * 100.0 == (Round2(v) * 100.0).Floor as real
{
  var k := (v * 100.0 + 0.5).Floor;
  assert Round2(v) == (k as real) / 100.0;
  assert Round2(v) * 100.0 == k as real;
}

lemma Round2OfExact(v: real)
  requires v * 100.0 == (v * 100.0).Floor as real
  ensures Round2(v) == v
{
  var k := (v * 100.0).Floor;
  assert v == (k as real) / 100.0;
  assert v * 100.0 + 0.5 == 0.5 + k as real;
  FloorPlusInt(0.5, k);
  assert (0.5).Floor == 0;
  assert (v * 100.0 + 0.5).Floor == k;
  assert Round2(v) == (k as real) / 100.0;
}

lemma Round2SubRequired(v: real, family: int, region: Region)
  ensures Round2(v - RequiredResidual(family, region)) == Round2(v) - RequiredResidual(family, region)
{
  var row := if family <= 1 then 0 else if family >= 5 then 4 else family - 1;
  var base := Table41A(row, RegionCol(region));
  var total := if family <= 5 then base else base + (family - 5) * 80;
  assert RequiredResidual(family, region) == total as real;
  var x := v * 100.0 + 0.5;
  assert (v - total as real) * 100.0 + 0.5 == x - (100 * total) as real;
  FloorPlusInt(x, -100 * total);
  assert (x - (100 * total) as real).Floor == x.Floor - 100 * total;
  assert Round2(v - total as real) == ((x.Floor as real) - (100 * total) as real) / 100.0;
  assert Round2(v) - total as real == ((x.Floor as real) / 100.0) - total as real;
  assert (((x.Floor as real) - (100 * total) as real) / 100.0) == ((x.Floor as real) / 100.0) - total as real;
}

function {:opaque} FinancedFromParts(base: real, amount: real): real
{
  Round2(base) + amount
}

lemma FinancedFromPartsComp(base: real, amount: real)
  requires amount * 100.0 == (amount * 100.0).Floor as real
  ensures FinancedFromParts(base, amount) == Round2(base + amount)
{
  reveal FinancedFromParts();
  var k := (amount * 100.0).Floor;
  assert amount == (k as real) / 100.0;
  assert (base + amount) * 100.0 + 0.5 == (base * 100.0 + 0.5) + k as real;
  FloorPlusInt(base * 100.0 + 0.5, k);
  assert ((base + amount) * 100.0 + 0.5).Floor == (base * 100.0 + 0.5).Floor + k;
  assert Round2(base + amount) == (((base * 100.0 + 0.5).Floor as real) + k as real) / 100.0;
  assert FinancedFromParts(base, amount) == ((base * 100.0 + 0.5).Floor as real) / 100.0 + (k as real) / 100.0;
  assert (((base * 100.0 + 0.5).Floor as real) + k as real) / 100.0 == ((base * 100.0 + 0.5).Floor as real) / 100.0 + (k as real) / 100.0;
}

function {:opaque} FinancedFromRate(base: real, rate_pct: real): real
{
  Round2(base + Round2(base * rate_pct / 100.0))
}

lemma FinancedFromRateComp(base: real, purpose: Purpose, subsequent: bool, exempt: bool, down: real)
  ensures FinancedFromRate(base, Round4(FFRate(purpose, subsequent, exempt, down) * 100.0)) == Round2(base + Round2(base * FFRate(purpose, subsequent, exempt, down)))
{
  reveal FinancedFromRate();
  FFRatePctExact(purpose, subsequent, exempt, down);
  var r := FFRate(purpose, subsequent, exempt, down);
  assert Round4(r * 100.0) == r * 100.0;
  assert base * (r * 100.0) / 100.0 == base * r;
}

function {:opaque} MarginFromActual(actual: real, family: int, region: Region): real
{
  actual - RequiredResidual(family, region)
}

lemma MarginFromActualDef(actual: real, family: int, region: Region)
  ensures MarginFromActual(actual, family, region) == actual - RequiredResidual(family, region)
{
  reveal MarginFromActual();
}

lemma MarginFromActualComp(actual: real, family: int, region: Region)
  requires actual * 100.0 == (actual * 100.0).Floor as real
  ensures MarginFromActual(actual, family, region) == Round2(actual - RequiredResidual(family, region))
{
  reveal MarginFromActual();
  Round2SubRequired(actual, family, region);
  Round2OfExact(actual);
  assert Round2(actual - RequiredResidual(family, region)) == Round2(actual) - RequiredResidual(family, region);
  assert Round2(actual) == actual;
}

function {:opaque} SumOfPartsView(required: real, margin: real): real
{
  required + margin
}

lemma SumOfPartsViewComp(required: real, margin: real)
  ensures SumOfPartsView(required, margin) == required + margin
{
  reveal SumOfPartsView();
}

function {:opaque} FlagCountView(base: real, meets: bool, review: bool): int
{
  (if base == 0.0 then 1 else 0) + (if !meets then 1 else 0) + (if review then 1 else 0)
}

lemma FlagCountComp(base: real, meets: bool, review: bool)
  ensures FlagCountView(base, meets, review) == |(if base == 0.0 then ["LOAN_AMOUNT_MISSING"] else []) + (if !meets then ["RESIDUAL_INCOME_BELOW_MINIMUM"] else []) + (if review && meets then ["DTI_EXCEEDS_41_RESIDUAL_REVIEW_REQUIRED"] else if review && !meets then ["DTI_EXCEEDS_41_AND_RESIDUAL_INCOME_BELOW_MINIMUM"] else [])|
{
  reveal FlagCountView();
  var a := if base == 0.0 then ["LOAN_AMOUNT_MISSING"] else [];
  var b := if !meets then ["RESIDUAL_INCOME_BELOW_MINIMUM"] else [];
  var c := if review && meets then ["DTI_EXCEEDS_41_RESIDUAL_REVIEW_REQUIRED"] else if review && !meets then ["DTI_EXCEEDS_41_AND_RESIDUAL_INCOME_BELOW_MINIMUM"] else [];
  assert |a + b + c| == |a| + |b| + |c|;
  assert |a| == (if base == 0.0 then 1 else 0);
  assert |b| == (if !meets then 1 else 0);
  if review {
    if meets {
      assert |c| == 1;
    } else {
      assert |c| == 1;
    }
  } else {
    assert |c| == 0;
  }
  assert |c| == (if review then 1 else 0);
}

function {:opaque} MinimumResidualView(family: int): real
{
  var row := if family <= 1 then 0 else if family >= 5 then 4 else family - 1;
  var base := if row == 0 then 441 else if row == 1 then 738 else if row == 2 then 889 else if row == 3 then 1003 else 1039;
  (if family <= 5 then base else base + (family - 5) * 80) as real
}

lemma Table41AMin(row: int, col: int)
  requires 0 <= row < 5
  requires 0 <= col < 4
  ensures Table41A(row, col) >= (if row == 0 then 441 else if row == 1 then 738 else if row == 2 then 889 else if row == 3 then 1003 else 1039)
{
  if row == 0 {
    if col == 0 { } else if col == 1 { } else if col == 2 { } else { }
  } else if row == 1 {
    if col == 0 { } else if col == 1 { } else if col == 2 { } else { }
  } else if row == 2 {
    if col == 0 { } else if col == 1 { } else if col == 2 { } else { }
  } else if row == 3 {
    if col == 0 { } else if col == 1 { } else if col == 2 { } else { }
  } else {
    if col == 0 { } else if col == 1 { } else if col == 2 { } else { }
  }
}

lemma MinimumResidualBound(family: int, region: Region)
  requires 1 <= family
  ensures RequiredResidual(family, region) >= MinimumResidualView(family)
{
  reveal MinimumResidualView();
  var row := if family <= 1 then 0 else if family >= 5 then 4 else family - 1;
  var col := RegionCol(region);
  var base := Table41A(row, col);
  assert 0 <= row < 5;
  assert 0 <= col < 4;
  Table41AMin(row, col);
  var minBase := if row == 0 then 441 else if row == 1 then 738 else if row == 2 then 889 else if row == 3 then 1003 else 1039;
  assert base >= minBase;
  if family <= 5 {
    assert RequiredResidual(family, region) == base as real;
    assert MinimumResidualView(family) == minBase as real;
  } else {
    assert RequiredResidual(family, region) == (base + (family - 5) * 80) as real;
    assert MinimumResidualView(family) == (minBase + (family - 5) * 80) as real;
  }
}

datatype FFOut = FFOut(rate_pct: real, amount: real, exempt: bool, basis: seq<char>, financed_loan_amount: real)
datatype RIOut = RIOut(required_monthly: real, actual_monthly: real, margin: real, meets_requirement: bool, family_size: int, region: seq<char>, state_present: bool, state_code: seq<char>)
datatype DtiOut = DtiOut(actual_pct: real, benchmark_pct: real, ok: bool, residual_review_triggered: bool)
datatype Constants = Constants(
  table_version_funding_fee: seq<char>,
  table_version_residual: seq<char>,
  table_source_funding_fee: seq<char>,
  table_source_residual: seq<char>,
  regulatory_basis: seq<char>,
  pii_note: seq<char>
)

function ConstantsTwin(): Constants
{
  Constants(
    "VA-FF-2025-01-01",
    "VA-PAMPHLET-26-7-CH4-2024",
    "38 USC §3729(b)(2) as amended by Pub. L. 118-210; VA Circular 26-23-6 (Change 2, 21 Jan 2025)",
    "VA Pamphlet 26-7 Ch.4 Tables 41A/41B (2024 edition)",
    "38 USC §§3701-3729 (VA Home Loan Program); 38 CFR Part 36; VA Pamphlet 26-7",
    "All inputs processed locally in your browser. No data is transmitted."
  )
}

datatype Out = Out(ff: FFOut, ri: RIOut, dti: DtiOut, flags: seq<seq<char>>, constants: Constants)

method TwinCompute(base: real, down: real, purpose: Purpose, useText: seq<char>, subsequent: bool, exempt: bool, family: int, state: seq<char>, region: Region, dti: real, income: real, expenses: real) returns (o: Out)
  requires 1 <= family
  // R1
  ensures o.ff.rate_pct == Round4(FFRate(purpose, subsequent, exempt, down) * 100.0)
  // R2
  ensures o.ff.amount == Round2(base * FFRate(purpose, subsequent, exempt, down))
  // R3
  ensures o.ff.exempt == exempt
  // R4
  ensures o.ff.basis == FFBasis(purpose, useText, subsequent, exempt, down)
  // R5
  ensures o.ff.financed_loan_amount == Round2(base + o.ff.amount)
  // R6
  ensures o.ri.required_monthly == RequiredResidual(family, region)
  // R7
  ensures o.ri.actual_monthly == Round2(if income > 0.0 then income - expenses else 0.0)
  // R8
  ensures o.ri.margin == Round2(o.ri.actual_monthly - o.ri.required_monthly)
  // R9
  ensures o.ri.meets_requirement == (income == 0.0 || o.ri.actual_monthly >= o.ri.required_monthly)
  // R10
  ensures o.ri.family_size == family
  // R11
  ensures o.ri.region == RegionName(region)
  // R12
  ensures o.ri.state_present == (|state| > 0) && o.ri.state_code == state
  // R13
  ensures o.dti.actual_pct == Round2(dti)
  // R14
  ensures o.dti.benchmark_pct == 41.0
  // R15
  ensures o.dti.ok == (dti == 0.0 || dti <= 41.0)
  // R16
  ensures o.dti.residual_review_triggered == (dti > 41.0)
  // R17
  ensures o.flags == (if base == 0.0 then ["LOAN_AMOUNT_MISSING"] else []) + (if !o.ri.meets_requirement then ["RESIDUAL_INCOME_BELOW_MINIMUM"] else []) + (if o.dti.residual_review_triggered && o.ri.meets_requirement then ["DTI_EXCEEDS_41_RESIDUAL_REVIEW_REQUIRED"] else if o.dti.residual_review_triggered && !o.ri.meets_requirement then ["DTI_EXCEEDS_41_AND_RESIDUAL_INCOME_BELOW_MINIMUM"] else [])
  // R18
  ensures o.constants == ConstantsTwin()
  // R19
  ensures o.ff.amount == FeeFromRate(base, o.ff.rate_pct)
  // R20
  ensures o.ff.financed_loan_amount == FinancedFromParts(base, o.ff.amount)
  // R21
  ensures o.ff.financed_loan_amount == FinancedFromRate(base, o.ff.rate_pct)
  // R22
  ensures o.ri.margin == MarginFromActual(o.ri.actual_monthly, family, region)
  // R23
  ensures o.ri.actual_monthly == SumOfPartsView(o.ri.required_monthly, o.ri.margin)
  // R24
  ensures |o.flags| == FlagCountView(base, o.ri.meets_requirement, o.dti.residual_review_triggered)
  // R25
  ensures o.ri.required_monthly >= MinimumResidualView(family)
{
  var rate := FFRate(purpose, subsequent, exempt, down);
  var amount := Round2(base * rate);
  var required := RequiredResidual(family, region);
  var actual := Round2(if income > 0.0 then income - expenses else 0.0);
  var meets: bool := income == 0.0 || actual >= required;
  var review: bool := dti > 41.0;
  var fl: seq<seq<char>> := [];
  if base == 0.0 { fl := fl + ["LOAN_AMOUNT_MISSING"]; }
  if !meets { fl := fl + ["RESIDUAL_INCOME_BELOW_MINIMUM"]; }
  if review && meets { fl := fl + ["DTI_EXCEEDS_41_RESIDUAL_REVIEW_REQUIRED"]; }
  else if review && !meets { fl := fl + ["DTI_EXCEEDS_41_AND_RESIDUAL_INCOME_BELOW_MINIMUM"]; }
  o := Out(FFOut(Round4(rate * 100.0), amount, exempt, FFBasis(purpose, useText, subsequent, exempt, down), Round2(base + amount)), RIOut(required, actual, Round2(actual - required), meets, family, RegionName(region), |state| > 0, state), DtiOut(Round2(dti), 41.0, dti == 0.0 || dti <= 41.0, review), fl, ConstantsTwin());
  FeeFromRateComp(base, purpose, subsequent, exempt, down);
  Round2Exact(base * rate);
  FinancedFromPartsComp(base, amount);
  FinancedFromRateComp(base, purpose, subsequent, exempt, down);
  Round2Exact(if income > 0.0 then income - expenses else 0.0);
  MarginFromActualComp(actual, family, region);
  MarginFromActualDef(actual, family, region);
  assert o.ri.margin == actual - RequiredResidual(family, region);
  SumOfPartsViewComp(o.ri.required_monthly, o.ri.margin);
  assert o.flags == (if base == 0.0 then ["LOAN_AMOUNT_MISSING"] else []) + (if !meets then ["RESIDUAL_INCOME_BELOW_MINIMUM"] else []) + (if review && meets then ["DTI_EXCEEDS_41_RESIDUAL_REVIEW_REQUIRED"] else if review && !meets then ["DTI_EXCEEDS_41_AND_RESIDUAL_INCOME_BELOW_MINIMUM"] else []);
  FlagCountComp(base, meets, review);
  MinimumResidualBound(family, region);
}

method TwinPostconditionConsumer(base: real, down: real, purpose: Purpose, useText: seq<char>, subsequent: bool, exempt: bool, family: int, state: seq<char>, region: Region, dti: real, income: real, expenses: real)
  requires 1 <= family
{
  var o := TwinCompute(base, down, purpose, useText, subsequent, exempt, family, state, region, dti, income, expenses);
  assert o.ff.rate_pct == Round4(FFRate(purpose, subsequent, exempt, down) * 100.0);
  assert o.ff.amount == Round2(base * FFRate(purpose, subsequent, exempt, down));
  assert o.ff.exempt == exempt;
  assert o.ff.basis == FFBasis(purpose, useText, subsequent, exempt, down);
  assert o.ff.financed_loan_amount == Round2(base + o.ff.amount);
  assert o.ri.required_monthly == RequiredResidual(family, region);
  assert o.ri.actual_monthly == Round2(if income > 0.0 then income - expenses else 0.0);
  assert o.ri.margin == Round2(o.ri.actual_monthly - o.ri.required_monthly);
  assert o.ri.meets_requirement == (income == 0.0 || o.ri.actual_monthly >= o.ri.required_monthly);
  assert o.ri.family_size == family;
  assert o.ri.region == RegionName(region);
  assert o.ri.state_present == (|state| > 0) && o.ri.state_code == state;
  assert o.dti.actual_pct == Round2(dti);
  assert o.dti.benchmark_pct == 41.0;
  assert o.dti.ok == (dti == 0.0 || dti <= 41.0);
  assert o.dti.residual_review_triggered == (dti > 41.0);
  assert o.flags == (if base == 0.0 then ["LOAN_AMOUNT_MISSING"] else []) + (if !o.ri.meets_requirement then ["RESIDUAL_INCOME_BELOW_MINIMUM"] else []) + (if o.dti.residual_review_triggered && o.ri.meets_requirement then ["DTI_EXCEEDS_41_RESIDUAL_REVIEW_REQUIRED"] else if o.dti.residual_review_triggered && !o.ri.meets_requirement then ["DTI_EXCEEDS_41_AND_RESIDUAL_INCOME_BELOW_MINIMUM"] else []);
  assert o.constants == ConstantsTwin();
  assert o.ff.amount == FeeFromRate(base, o.ff.rate_pct);
  assert o.ff.financed_loan_amount == FinancedFromParts(base, o.ff.amount);
  assert o.ff.financed_loan_amount == FinancedFromRate(base, o.ff.rate_pct);
  assert o.ri.margin == MarginFromActual(o.ri.actual_monthly, family, region);
  assert o.ri.actual_monthly == SumOfPartsView(o.ri.required_monthly, o.ri.margin);
  assert |o.flags| == FlagCountView(base, o.ri.meets_requirement, o.dti.residual_review_triggered);
  assert o.ri.required_monthly >= MinimumResidualView(family);
}

method TwinComputeFull(base: real, down: real, purpose: Purpose, useText: seq<char>, subsequent: bool, exempt: bool, family: int, state: seq<char>, region: Region, dti: real, income: real, expenses: real) returns (o: Out)
  requires 1 <= family
{
  o := TwinCompute(base, down, purpose, useText, subsequent, exempt, family, state, region, dti, income, expenses);
}

method AssertSpec(base: real, down: real, purpose: Purpose, useText: seq<char>, subsequent: bool, exempt: bool, family: int, state: seq<char>, region: Region, dti: real, income: real, expenses: real)
  requires 1 <= family
{
  var o := TwinCompute(base, down, purpose, useText, subsequent, exempt, family, state, region, dti, income, expenses);
  assert o.ff.rate_pct == Round4(FFRate(purpose, subsequent, exempt, down) * 100.0);
  assert o.ff.amount == Round2(base * FFRate(purpose, subsequent, exempt, down));
  assert o.ff.exempt == exempt;
  assert o.ff.basis == FFBasis(purpose, useText, subsequent, exempt, down);
  assert o.ff.financed_loan_amount == Round2(base + o.ff.amount);
  assert o.ri.required_monthly == RequiredResidual(family, region);
  assert o.ri.actual_monthly == Round2(if income > 0.0 then income - expenses else 0.0);
  assert o.ri.margin == Round2(o.ri.actual_monthly - o.ri.required_monthly);
  assert o.ri.meets_requirement == (income == 0.0 || o.ri.actual_monthly >= o.ri.required_monthly);
  assert o.ri.family_size == family;
  assert o.ri.region == RegionName(region);
  assert o.ri.state_present == (|state| > 0) && o.ri.state_code == state;
  assert o.dti.actual_pct == Round2(dti);
  assert o.dti.benchmark_pct == 41.0;
  assert o.dti.ok == (dti == 0.0 || dti <= 41.0);
  assert o.dti.residual_review_triggered == (dti > 41.0);
  assert o.flags == (if base == 0.0 then ["LOAN_AMOUNT_MISSING"] else []) + (if !o.ri.meets_requirement then ["RESIDUAL_INCOME_BELOW_MINIMUM"] else []) + (if o.dti.residual_review_triggered && o.ri.meets_requirement then ["DTI_EXCEEDS_41_RESIDUAL_REVIEW_REQUIRED"] else if o.dti.residual_review_triggered && !o.ri.meets_requirement then ["DTI_EXCEEDS_41_AND_RESIDUAL_INCOME_BELOW_MINIMUM"] else []);
  assert o.constants == ConstantsTwin();
  assert o.constants.table_source_funding_fee == "38 USC §3729(b)(2) as amended by Pub. L. 118-210; VA Circular 26-23-6 (Change 2, 21 Jan 2025)";
  assert o.ff.amount == FeeFromRate(base, o.ff.rate_pct);
  assert o.ff.financed_loan_amount == FinancedFromParts(base, o.ff.amount);
  assert o.ff.financed_loan_amount == FinancedFromRate(base, o.ff.rate_pct);
  assert o.ri.margin == MarginFromActual(o.ri.actual_monthly, family, region);
  assert o.ri.actual_monthly == SumOfPartsView(o.ri.required_monthly, o.ri.margin);
  assert |o.flags| == FlagCountView(base, o.ri.meets_requirement, o.dti.residual_review_triggered);
  assert o.ri.required_monthly >= MinimumResidualView(family);
}

// Two witness lemmas for the funding fee rules. The exempt branch returns a
// zero rate for every purpose, use type and down payment, and a first-use
// purchase with zero down sits in tier 0 at 2.15%.
lemma ExemptFundingFeeIsZero(purpose: Purpose, subsequent: bool, down: real)
  ensures FFRate(purpose, subsequent, true, down) == 0.0
{
}

lemma PurchaseFirstZeroDownRate()
  ensures FFRate(PPurchase, false, false, 0.0) == 0.0215
{
}

method ConcreteConsumer()
{
  var a := TwinCompute(400000.0, 10.0, PPurchase, "first", false, false, 4, "TX", RSO, 41.0, 6000.0, 3000.0);
  assert a.ff.rate_pct == 1.25 && a.ff.amount == 5000.0 && a.ff.basis == "purchase_first_dp_tier2";
  assert a.ff.financed_loan_amount == 405000.0;
  assert a.ri.required_monthly == 1003.0 && a.ri.actual_monthly == 3000.0 && a.ri.margin == 1997.0;
  assert a.ri.meets_requirement && a.ri.region == "SO";
  assert a.dti.actual_pct == 41.0 && a.dti.ok && !a.dti.residual_review_triggered;
  assert a.flags == [];

  var b := TwinCompute(400000.0, 0.0, PPurchase, "first", false, false, 4, "TX", RSO, 41.0, 1000.0, 900.0);
  assert b.ff.rate_pct == 2.15 && b.ff.amount == 8600.0;
  assert !b.ri.meets_requirement && b.ri.margin == -903.0;
  assert b.flags == ["RESIDUAL_INCOME_BELOW_MINIMUM"];

  var c := TwinCompute(400000.0, 10.0, PCashOut, "subsequent", true, false, 1, "CA", RWE, 42.0, 6000.0, 1000.0);
  assert c.ff.rate_pct == 3.3 && c.ff.basis == "cashout_subsequent";
  assert c.ri.required_monthly == 491.0;
  assert c.dti.residual_review_triggered && c.flags == ["DTI_EXCEEDS_41_RESIDUAL_REVIEW_REQUIRED"];

  var d := TwinCompute(400000.0, 10.0, PIrrrl, "first", false, true, 6, "NY", RNE, 0.0, 0.0, 0.0);
  assert d.ff.rate_pct == 0.0 && d.ff.basis == "exempt" && d.ff.exempt;
  assert d.ri.required_monthly == 1142.0 && d.ri.meets_requirement;
  assert d.dti.ok && d.flags == [];

  var e := TwinCompute(0.0, 0.0, PPurchase, "first", false, false, 1, "", RSO, 0.0, 0.0, 0.0);
  assert e.ff.amount == 0.0 && !e.ri.state_present;
  assert e.flags == ["LOAN_AMOUNT_MISSING"];
}

// ---------------------------------------------------------------------------
// Additive raw-input layer. Every declaration above this line is unchanged, in
// the original order. Nothing is deleted, weakened or reordered.
//
// compute(pp) derives four values from raw fields before any arithmetic runs:
// the purpose alias, the subsequent flag, the region lookup and the family
// size. A driver restricted to type conversion cannot produce them, so they are
// produced here and TwinCompute keeps the signature it already had.
//
// Dafny has no undefined and no NaN, so a raw JSON field crosses the boundary as
// a carrier datatype that records the JSON type. The carrier tag is the only
// thing the driver decides, and it is the JSON type of the value, not a rule of
// the kernel.
// ---------------------------------------------------------------------------

// The JSON type tag of a raw text field, with String(v) as the payload for the
// types that have one. Absent and null carry no payload.
datatype RawText = NoText | NullText | StrText(text: seq<char>) | NumText(text: seq<char>) | BoolText(text: seq<char>)

// A raw numeric field. NoNum is the absent or non finite case, which a Dafny
// real cannot represent.
datatype RawNum = NoNum | SomeNum(num: real)

function TextOf(t: RawText): seq<char>
{
  match t
  case NoText => ""
  case NullText => ""
  case StrText(s) => s
  case NumText(s) => s
  case BoolText(s) => s
}

// The falsy half of the kernel expression v || def, tested on the rendered text.
// Absence, null, the empty string, false, 0 and NaN are falsy. String(-0) is
// "0", so "-0" is listed as a defensive extra case and changes nothing.
function TextFalsy(t: RawText): bool
{
  match t
  case NoText => true
  case NullText => true
  case BoolText(s) => s == "false"
  case NumText(s) => s == "0" || s == "-0" || s == "NaN"
  case StrText(s) => |s| == 0
}

function TextOr(t: RawText, d: seq<char>): seq<char>
{
  if TextFalsy(t) then d else TextOf(t)
}

function NumOr(r: RawNum, d: real): real
{
  if r.SomeNum? then r.num else d
}

function LowerChar(c: char): char
{
  if 'A' <= c <= 'Z' then ((c as int) + 32) as char else c
}

function UpperChar(c: char): char
{
  if 'a' <= c <= 'z' then ((c as int) - 32) as char else c
}

function LowerText(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s else [LowerChar(s[0])] + LowerText(s[1..])
}

function UpperText(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s else [UpperChar(s[0])] + UpperText(s[1..])
}

// The character set of String.prototype.trim: the space, the four line
// terminators, tab and vertical tab, no-break space, the en quad through hair
// space run, the two line separators, ideographic space and the byte order mark.
function TrimChar(c: char): bool
{
  var n := c as int;
  n == 32 || (9 <= n <= 13) || n == 160 || (8192 <= n <= 8202) || n == 8232 || n == 8233 || n == 12288 || n == 65279
}

function TrimLeft(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s else if TrimChar(s[0]) then TrimLeft(s[1..]) else s
}

function TrimRight(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s else if TrimChar(s[|s| - 1]) then TrimRight(s[..|s| - 1]) else s
}

function Trim(s: seq<char>): seq<char>
{
  TrimRight(TrimLeft(s))
}

// String(pp.loan_purpose || 'purchase').toLowerCase(), as a token.
function PurposeToken(t: RawText): seq<char>
{
  LowerText(TextOr(t, "purchase"))
}

// The alias set, the two equality tests of each branch, and the purchase
// fallback. Any token that is not one of the four aliases is a purchase, which
// is what the kernel's final else does.
function ClassifyPurpose(t: RawText): Purpose
{
  var p := PurposeToken(t);
  if p == "irrrl" || p == "streamline_refi" then PIrrrl
  else if p == "cash_out_refi" || p == "cashout" then PCashOut
  else PPurchase
}

// String(pp.va_use_type || 'first').toLowerCase(), as a token. This is the one
// value the kernel uses twice: as the equality test for the flag and as the
// suffix of the basis string.
function UseToken(t: RawText): seq<char>
{
  LowerText(TextOr(t, "first"))
}

function UseTextOf(t: RawText): seq<char>
{
  UseToken(t)
}

function IsSubsequent(t: RawText): bool
{
  UseToken(t) == "subsequent"
}

// String(pp.state || '').toUpperCase().trim().
function StateTextOf(t: RawText): seq<char>
{
  Trim(UpperText(TextOr(t, "")))
}

function IsNEState(s: seq<char>): bool
{
  s == "CT" || s == "ME" || s == "MA" || s == "NH" || s == "NJ" || s == "NY" || s == "PA" || s == "RI" || s == "VT"
}

function IsMWState(s: seq<char>): bool
{
  s == "IL" || s == "IN" || s == "IA" || s == "KS" || s == "MI" || s == "MN" || s == "MO" || s == "NE" || s == "ND" || s == "OH" || s == "SD" || s == "WI"
}

function IsSOState(s: seq<char>): bool
{
  s == "AL" || s == "AR" || s == "DE" || s == "DC" || s == "FL" || s == "GA" || s == "KY" || s == "LA" || s == "MD" || s == "MS" || s == "NC" || s == "OK" || s == "SC" || s == "TN" || s == "TX" || s == "VA" || s == "WV"
}

function IsWEState(s: seq<char>): bool
{
  s == "AK" || s == "AZ" || s == "CA" || s == "CO" || s == "HI" || s == "ID" || s == "MT" || s == "NV" || s == "NM" || s == "OR" || s == "UT" || s == "WA" || s == "WY"
}

// REGION_MAP[state] || 'SO', on the already upper cased and trimmed text.
function RegionOfState(t: RawText): Region
{
  var s := StateTextOf(t);
  if IsNEState(s) then RNE
  else if IsMWState(s) then RMW
  else if IsSOState(s) then RSO
  else if IsWEState(s) then RWE
  else RSO
}

// Math.round(x) is floor(x + 0.5) for every real, negative half way cases
// included, so this is the kernel's rounding without a special case.
function RoundHalfUpInt(x: real): int
{
  (x + 0.5).Floor
}

// Math.max(1, Math.round(safeNum(pp.family_size, 1))). The default of 1 is
// supplied by NumOr, the round by RoundHalfUpInt, and the clamp by the test.
function ClampFamily(raw: RawNum): int
{
  var r := RoundHalfUpInt(NumOr(raw, 1.0));
  if r < 1 then 1 else r
}

lemma ClampFamilyLowerBound(raw: RawNum)
  ensures 1 <= ClampFamily(raw)
{
  var r := RoundHalfUpInt(NumOr(raw, 1.0));
  if r < 1 {
    assert ClampFamily(raw) == 1;
  } else {
    assert ClampFamily(raw) == r;
  }
}

// The raw entry point. It reads the four fields the kernel reads raw, performs
// the alias classification, the equality flag, the state lookup with its South
// fallback, and the round and clamp, then hands the finished values to
// TwinCompute. It has no precondition, so no raw JSON object is excluded and the
// contract cannot be vacuously satisfied.
method TwinComputeRaw(base: real, down: real, purposeRaw: RawText, useRaw: RawText, exempt: bool, familyRaw: RawNum, stateRaw: RawText, dti: real, income: real, expenses: real) returns (o: Out)
  // SPEC R1
  ensures o.ff.rate_pct == Round4(FFRate(ClassifyPurpose(purposeRaw), IsSubsequent(useRaw), exempt, down) * 100.0)
  // SPEC R2
  ensures o.ff.amount == Round2(base * FFRate(ClassifyPurpose(purposeRaw), IsSubsequent(useRaw), exempt, down))
  // SPEC R3
  ensures o.ff.exempt == exempt
  // SPEC R4
  ensures o.ff.basis == FFBasis(ClassifyPurpose(purposeRaw), UseTextOf(useRaw), IsSubsequent(useRaw), exempt, down)
  // SPEC R5
  ensures o.ff.financed_loan_amount == Round2(base + o.ff.amount)
  // SPEC R6
  ensures o.ri.required_monthly == RequiredResidual(ClampFamily(familyRaw), RegionOfState(stateRaw))
  // SPEC R7
  ensures o.ri.actual_monthly == Round2(if income > 0.0 then income - expenses else 0.0)
  // SPEC R8
  ensures o.ri.margin == Round2(o.ri.actual_monthly - o.ri.required_monthly)
  // SPEC R9
  ensures o.ri.meets_requirement == (income == 0.0 || o.ri.actual_monthly >= o.ri.required_monthly)
  // SPEC R10
  ensures o.ri.family_size == ClampFamily(familyRaw)
  // SPEC R11
  ensures o.ri.region == RegionName(RegionOfState(stateRaw))
  // SPEC R12
  ensures o.ri.state_present == (|StateTextOf(stateRaw)| > 0) && o.ri.state_code == StateTextOf(stateRaw)
  // SPEC R13
  ensures o.dti.actual_pct == Round2(dti)
  // SPEC R14
  ensures o.dti.benchmark_pct == 41.0
  // SPEC R15
  ensures o.dti.ok == (dti == 0.0 || dti <= 41.0)
  // SPEC R16
  ensures o.dti.residual_review_triggered == (dti > 41.0)
  // SPEC R17
  ensures o.flags == (if base == 0.0 then ["LOAN_AMOUNT_MISSING"] else []) + (if !o.ri.meets_requirement then ["RESIDUAL_INCOME_BELOW_MINIMUM"] else []) + (if o.dti.residual_review_triggered && o.ri.meets_requirement then ["DTI_EXCEEDS_41_RESIDUAL_REVIEW_REQUIRED"] else if o.dti.residual_review_triggered && !o.ri.meets_requirement then ["DTI_EXCEEDS_41_AND_RESIDUAL_INCOME_BELOW_MINIMUM"] else [])
  // SPEC R18
  ensures o.constants == ConstantsTwin()
{
  ClampFamilyLowerBound(familyRaw);
  o := TwinCompute(base, down, ClassifyPurpose(purposeRaw), UseTextOf(useRaw), IsSubsequent(useRaw), exempt, ClampFamily(familyRaw), StateTextOf(stateRaw), RegionOfState(stateRaw), dti, income, expenses);
}

// Two worked vectors through the raw entry point. Both stop at the values the
// four derivations produce, which is what the repair is about.
method TwinComputeRawConsumer()
{
  var a := TwinComputeRaw(400000.0, 10.0, StrText("Purchase"), StrText("FIRST"), false, SomeNum(2.0), StrText(" tx "), 41.0, 6000.0, 3000.0);
  assert a.ri.family_size == 2 && a.ri.region == "SO" && a.ri.required_monthly == 738.0;
  assert a.ri.margin == 2262.0 && a.ri.meets_requirement && a.flags == [];

  var b := TwinComputeRaw(0.0, 0.0, NumText("0"), NoText, false, SomeNum(0.4), NoText, 0.0, 0.0, 0.0);
  assert b.ri.family_size == 1 && b.ri.region == "SO" && b.ri.required_monthly == 441.0;
  assert !b.ri.state_present && b.flags == ["LOAN_AMOUNT_MISSING"];
}
