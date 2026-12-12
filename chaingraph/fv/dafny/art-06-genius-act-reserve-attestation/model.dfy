// Target: art-06-genius-act-reserve-attestation
// Mechanical proof model; no human wrote the spec.
// The driver resolves asset eligibility, AICPA answers and warning text.
// Dafny decides the four-way determination and the nullable coverage figures.

datatype OptReal = NoReal | RealVal(v: real)

function maxReal(a: real, b: real): real
{
  if a >= b then a else b
}

function roundScaled(x: real, scale: int): int
  requires x >= 0.0
{
  (x * (scale as real) + 0.5).Floor
}

function roundTo(x: real, scale: int): real
  requires x >= 0.0
  requires scale > 0
{
  (roundScaled(x, scale) as real) / (scale as real)
}

datatype Out = Out(
  determination: seq<char>,
  coverage_pct: OptReal,
  shortfall: OptReal,
  aicpa_pct: int,
  total_reserves: real,
  total_liabilities: real,
  prohibited: real,
  conditional: real
)

lemma MaxRealNonNeg(a: real, b: real)
  requires a >= 0.0
  ensures maxReal(a, b) >= 0.0
{
}

lemma ScoringBasics()
  ensures roundTo(100.0, 100) == 100.0
  ensures roundTo(1.23456, 10000) == 1.2346
  ensures (0 * 100 + 9) / 19 == 0
  ensures (19 * 100 + 9) / 19 == 100
{
}

method TwinCompute(
  assets_provided: bool, tokens_provided: bool, tokens_positive: bool,
  reserve: real, liab: real, prohibited: real, conditional: real,
  earned: int, high_weight_fail: bool
) returns (o: Out)
  requires reserve >= 0.0 && liab >= 0.0
  requires prohibited >= 0.0 && conditional >= 0.0
  requires earned >= 0 && earned <= 19
  // SPEC S1
  ensures o.determination == (if ((assets_provided && tokens_provided && tokens_positive && reserve < liab) || prohibited > 0.0 || high_weight_fail) then "FAIL" else if !(assets_provided && tokens_provided && tokens_positive) then "INDETERMINATE" else if (conditional > 0.0 || (earned * 100 + 9) / 19 < 80) then "WARN" else "PASS")
  // SPEC S2
  ensures o.coverage_pct == (if assets_provided && tokens_provided && tokens_positive then RealVal(roundTo(reserve / (if liab > 0.0 then liab else 1.0) * 100.0, 10000)) else NoReal)
  // SPEC S3
  ensures o.shortfall == (if assets_provided && tokens_provided && tokens_positive then RealVal(roundTo(maxReal(0.0, liab - reserve), 100)) else NoReal)
  // SPEC S4
  ensures o.aicpa_pct == (earned * 100 + 9) / 19
  // SPEC S5
  ensures o.total_reserves == reserve && o.total_liabilities == liab && o.prohibited == prohibited && o.conditional == conditional
  // SPEC S6
  ensures (o.coverage_pct == NoReal) == !(assets_provided && tokens_provided && tokens_positive)
{
  var computable := assets_provided && tokens_provided && tokens_positive;
  assert (reserve / (if liab > 0.0 then liab else 1.0) * 100.0) >= 0.0;
  assert maxReal(0.0, liab - reserve) >= 0.0;
  var cov: OptReal := if computable then RealVal(roundTo(reserve / (if liab > 0.0 then liab else 1.0) * 100.0, 10000)) else NoReal;
  var short: OptReal := if computable then RealVal(roundTo(maxReal(0.0, liab - reserve), 100)) else NoReal;
  var score := (earned * 100 + 9) / 19;
  var hardFail := (computable && reserve < liab) || prohibited > 0.0 || high_weight_fail;
  var warn := conditional > 0.0 || score < 80;
  var verdict := if hardFail then "FAIL"
    else if !computable then "INDETERMINATE"
    else if warn then "WARN"
    else "PASS";
  o := Out(verdict, cov, short, score, reserve, liab, prohibited, conditional);
}

method AssertSpec(
  assets_provided: bool, tokens_provided: bool, tokens_positive: bool,
  reserve: real, liab: real, prohibited: real, conditional: real,
  earned: int, high_weight_fail: bool
)
  requires reserve >= 0.0 && liab >= 0.0
  requires prohibited >= 0.0 && conditional >= 0.0
  requires earned >= 0 && earned <= 19
{
  var o := TwinCompute(assets_provided, tokens_provided, tokens_positive, reserve, liab, prohibited, conditional, earned, high_weight_fail);
  assert o.determination == (if (assets_provided && tokens_provided && tokens_positive && reserve < liab) || prohibited > 0.0 || high_weight_fail then "FAIL" else if !(assets_provided && tokens_provided && tokens_positive) then "INDETERMINATE" else if conditional > 0.0 || o.aicpa_pct < 80 then "WARN" else "PASS");
  assert (reserve / (if liab > 0.0 then liab else 1.0) * 100.0) >= 0.0;
  assert maxReal(0.0, liab - reserve) >= 0.0;
  assert o.coverage_pct == (if assets_provided && tokens_provided && tokens_positive then RealVal(roundTo(reserve / (if liab > 0.0 then liab else 1.0) * 100.0, 10000)) else NoReal);
  assert o.shortfall == (if assets_provided && tokens_provided && tokens_positive then RealVal(roundTo(maxReal(0.0, liab - reserve), 100)) else NoReal);
  assert o.aicpa_pct == (earned * 100 + 9) / 19;
  assert o.total_reserves == reserve && o.total_liabilities == liab && o.prohibited == prohibited && o.conditional == conditional;
  ScoringBasics();
}
