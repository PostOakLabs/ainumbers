// Target: art-335-compute-dti-ratios
//
// Model of compute(pp) over exact rationals: Dafny `real` IS the rationals.
// Money, ratios and percent values are `real`; strings are `seq<char>`.
// NO float types anywhere. r2(v) = Math.round(v*100)/100 is encoded as the
// exact-real floor(v*S + 1/2)/S with S = 100.
// Driver-side abstractions (logged in notes.json): safeNum/Number coercion is
// performed by the twin driver; underwriting_type is defaulted to "du" by the
// driver's includes() fallback, hence the requires on valid enum values.
// Clause ids S1-S7 are AGREED in spec-reconciled.md.

function {:opaque} r2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma Round2Mono(a: real, b: real)
  requires a <= b
  ensures r2(a) <= r2(b)
{
  reveal r2();
  assert a * 100.0 + 0.5 <= b * 100.0 + 0.5;
  FloorMono(a * 100.0 + 0.5, b * 100.0 + 0.5);
  assert (a * 100.0 + 0.5).Floor <= (b * 100.0 + 0.5).Floor;
}

lemma Round2Upper(x: real)
  ensures r2(x) <= x + 1.0 / 200.0
{
  reveal r2();
  var m := (x * 100.0 + 0.5).Floor;
  assert (m as real) <= x * 100.0 + 0.5;
}

datatype Out = Out(
  front_end_dti_pct: real,
  back_end_dti_pct: real,
  gross_monthly_income: real,
  housing_payment_pitia: real,
  other_monthly_debts: real,
  total_monthly_debt: real,
  dti_tier: seq<char>,
  underwriting_type: seq<char>,
  max_dti_pct: real,
  within_max: bool
)

method TwinCompute(
  grossMonthlyIncome: real,
  housingPaymentPitia: real,
  otherMonthlyDebts: real,
  underwritingType: seq<char>
) returns (o: Out)
  requires underwritingType == "du" || underwritingType == "lpa" || underwritingType == "manual"
  // SPEC S1
  ensures o.gross_monthly_income == r2(grossMonthlyIncome) && o.housing_payment_pitia == r2(housingPaymentPitia) && o.other_monthly_debts == r2(otherMonthlyDebts)
  // SPEC S2
  ensures o.total_monthly_debt == r2(housingPaymentPitia + otherMonthlyDebts)
  // SPEC S3
  ensures (grossMonthlyIncome <= 0.0 ==> o.front_end_dti_pct == 0.0 && o.back_end_dti_pct == 0.0) && (grossMonthlyIncome > 0.0 ==> o.front_end_dti_pct == r2((housingPaymentPitia / grossMonthlyIncome) * 100.0) && o.back_end_dti_pct == r2((o.total_monthly_debt / grossMonthlyIncome) * 100.0))
  // SPEC S4
  ensures o.dti_tier == (if grossMonthlyIncome <= 0.0 then "invalid_income" else if o.back_end_dti_pct <= 36.0 then "standard_manual" else if o.back_end_dti_pct <= 45.0 then "extended_manual_compensating_factors" else if o.back_end_dti_pct <= 50.0 then "du_lpa_only" else "exceeds_max_dti")
  // SPEC S5
  ensures o.max_dti_pct == (if underwritingType == "manual" then 45.0 else 50.0)
  // SPEC S6
  ensures o.within_max == (grossMonthlyIncome > 0.0 && o.back_end_dti_pct <= o.max_dti_pct + 0.000000001)
  // SPEC S7
  ensures o.underwriting_type == underwritingType
{
  var totalDebt := r2(housingPaymentPitia + otherMonthlyDebts);
  var fe: real := 0.0;
  var be: real := 0.0;
  var tier: seq<char> := "invalid_income";
  if (grossMonthlyIncome > 0.0) {
    fe := r2((housingPaymentPitia / grossMonthlyIncome) * 100.0);
    be := r2((totalDebt / grossMonthlyIncome) * 100.0);
    if (be <= 36.0) {
      tier := "standard_manual";
    } else if (be <= 45.0) {
      tier := "extended_manual_compensating_factors";
    } else if (be <= 50.0) {
      tier := "du_lpa_only";
    } else {
      tier := "exceeds_max_dti";
    }
  }
  var maxPct: real := if underwritingType == "manual" then 45.0 else 50.0;
  var within: bool := grossMonthlyIncome > 0.0 && be <= maxPct + 0.000000001;
  o := Out(fe, be, r2(grossMonthlyIncome), r2(housingPaymentPitia), r2(otherMonthlyDebts), totalDebt, tier, underwritingType, maxPct, within);
}

// ---- Assertion methods: one per AGREED clause, each calls TwinCompute ----

method CheckS1(g: real, h: real, d: real, u: seq<char>)
  requires u == "du" || u == "lpa" || u == "manual"
{
  var o := TwinCompute(g, h, d, u);
  assert o.gross_monthly_income == r2(g) && o.housing_payment_pitia == r2(h) && o.other_monthly_debts == r2(d);
}

method CheckS2(g: real, h: real, d: real, u: seq<char>)
  requires u == "du" || u == "lpa" || u == "manual"
{
  var o := TwinCompute(g, h, d, u);
  assert o.total_monthly_debt == r2(h + d);
}

method CheckS3(g: real, h: real, d: real, u: seq<char>)
  requires u == "du" || u == "lpa" || u == "manual"
{
  var o := TwinCompute(g, h, d, u);
  assert (g <= 0.0 ==> o.front_end_dti_pct == 0.0 && o.back_end_dti_pct == 0.0);
  assert (g > 0.0 ==> o.front_end_dti_pct == r2((h / g) * 100.0) && o.back_end_dti_pct == r2((o.total_monthly_debt / g) * 100.0));
}

method CheckS4(g: real, h: real, d: real, u: seq<char>)
  requires u == "du" || u == "lpa" || u == "manual"
{
  var o := TwinCompute(g, h, d, u);
  assert o.dti_tier == (if g <= 0.0 then "invalid_income" else if o.back_end_dti_pct <= 36.0 then "standard_manual" else if o.back_end_dti_pct <= 45.0 then "extended_manual_compensating_factors" else if o.back_end_dti_pct <= 50.0 then "du_lpa_only" else "exceeds_max_dti");
}

method CheckS5(g: real, h: real, d: real, u: seq<char>)
  requires u == "du" || u == "lpa" || u == "manual"
{
  var o := TwinCompute(g, h, d, u);
  assert o.max_dti_pct == (if u == "manual" then 45.0 else 50.0);
}

method CheckS6(g: real, h: real, d: real, u: seq<char>)
  requires u == "du" || u == "lpa" || u == "manual"
{
  var o := TwinCompute(g, h, d, u);
  assert o.within_max == (g > 0.0 && o.back_end_dti_pct <= o.max_dti_pct + 0.000000001);
}

method CheckS7(g: real, h: real, d: real, u: seq<char>)
  requires u == "du" || u == "lpa" || u == "manual"
{
  var o := TwinCompute(g, h, d, u);
  assert o.underwriting_type == u;
}

// Restates every proved property of TwinCompute.
method AssertEveryProperty(grossMonthlyIncome: real, housingPaymentPitia: real, otherMonthlyDebts: real, underwritingType: seq<char>)
  requires underwritingType == "du" || underwritingType == "lpa" || underwritingType == "manual"
{
  var o := TwinCompute(grossMonthlyIncome, housingPaymentPitia, otherMonthlyDebts, underwritingType);
  assert o.gross_monthly_income == r2(grossMonthlyIncome) && o.housing_payment_pitia == r2(housingPaymentPitia) && o.other_monthly_debts == r2(otherMonthlyDebts);
  assert o.total_monthly_debt == r2(housingPaymentPitia + otherMonthlyDebts);
  assert (grossMonthlyIncome <= 0.0 ==> o.front_end_dti_pct == 0.0 && o.back_end_dti_pct == 0.0) && (grossMonthlyIncome > 0.0 ==> o.front_end_dti_pct == r2((housingPaymentPitia / grossMonthlyIncome) * 100.0) && o.back_end_dti_pct == r2((o.total_monthly_debt / grossMonthlyIncome) * 100.0));
  assert o.dti_tier == (if grossMonthlyIncome <= 0.0 then "invalid_income" else if o.back_end_dti_pct <= 36.0 then "standard_manual" else if o.back_end_dti_pct <= 45.0 then "extended_manual_compensating_factors" else if o.back_end_dti_pct <= 50.0 then "du_lpa_only" else "exceeds_max_dti");
  assert o.max_dti_pct == (if underwritingType == "manual" then 45.0 else 50.0);
  assert o.within_max == (grossMonthlyIncome > 0.0 && o.back_end_dti_pct <= o.max_dti_pct + 0.000000001);
  assert o.underwriting_type == underwritingType;
}
