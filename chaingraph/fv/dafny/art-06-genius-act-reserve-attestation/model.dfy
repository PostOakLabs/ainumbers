// Target: art-06-genius-act-reserve-attestation
// Mechanical proof model; no human wrote the spec.
// The driver resolves per-row eligibility/maturity, cent rounding and AICPA answers.
// Dafny folds the checked rows and decides the verdict and nullable coverage figures.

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

datatype ReserveRow = ReserveRow(cents: nat, failed: bool, conditional: bool)

function CountedCents(rows: seq<ReserveRow>): nat
  decreases |rows|
{
  if |rows| == 0 then 0 else
    (if rows[0].failed || rows[0].conditional then 0 else rows[0].cents) + CountedCents(rows[1..])
}

predicate HardAssetFail(rows: seq<ReserveRow>)
{
  exists row | row in rows :: row.failed && !row.conditional
}

predicate HasConditional(rows: seq<ReserveRow>)
{
  exists row | row in rows :: row.conditional
}

predicate CanMeasure(assets_provided: bool, tokens_provided: bool, tokens_positive: bool, liab: real)
{
  assets_provided && tokens_provided && tokens_positive && liab > 0.0
}

method TwinCompute(
  assets_provided: bool, tokens_provided: bool, tokens_positive: bool,
  rows: seq<ReserveRow>, liab: real, prohibited: real, conditional: real,
  earned: int, high_weight_fail: bool
) returns (o: Out)
  requires liab >= 0.0
  requires prohibited >= 0.0 && conditional >= 0.0
  requires earned >= 0 && earned <= 19
  // SPEC S5
  ensures o.total_reserves == (CountedCents(rows) as real) / 100.0 && o.total_liabilities == liab && o.prohibited == prohibited && o.conditional == conditional
  // SPEC S1
  ensures o.determination == (if (CanMeasure(assets_provided, tokens_provided, tokens_positive, liab) && o.total_reserves < liab) || HardAssetFail(rows) || high_weight_fail then "FAIL" else if !CanMeasure(assets_provided, tokens_provided, tokens_positive, liab) then "INDETERMINATE" else if HasConditional(rows) || (earned * 100 + 9) / 19 < 80 then "WARN" else "PASS")
  // SPEC S2
  ensures o.coverage_pct == (if CanMeasure(assets_provided, tokens_provided, tokens_positive, liab) then RealVal(roundTo(o.total_reserves / liab * 100.0, 10000)) else NoReal)
  // SPEC S3
  ensures o.shortfall == (if CanMeasure(assets_provided, tokens_provided, tokens_positive, liab) then RealVal(roundTo(maxReal(0.0, liab - o.total_reserves), 100)) else NoReal)
  // SPEC S4
  ensures o.aicpa_pct == (earned * 100 + 9) / 19
  // SPEC S6
  ensures (o.coverage_pct == NoReal) == !CanMeasure(assets_provided, tokens_provided, tokens_positive, liab)
  // SPEC S7: neither a refused denominator nor an excluded asset can produce PASS.
  ensures o.determination == "PASS" ==> liab > 0.0 && !HardAssetFail(rows) && !HasConditional(rows)
{
  var reserve := (CountedCents(rows) as real) / 100.0;
  var computable := CanMeasure(assets_provided, tokens_provided, tokens_positive, liab);
  assert computable ==> reserve / liab * 100.0 >= 0.0;
  assert maxReal(0.0, liab - reserve) >= 0.0;
  var cov: OptReal := if computable then RealVal(roundTo(reserve / liab * 100.0, 10000)) else NoReal;
  var short: OptReal := if computable then RealVal(roundTo(maxReal(0.0, liab - reserve), 100)) else NoReal;
  var score := (earned * 100 + 9) / 19;
  var hardFail := (computable && reserve < liab) || HardAssetFail(rows) || high_weight_fail;
  var warn := HasConditional(rows) || score < 80;
  var verdict := if hardFail then "FAIL"
    else if !computable then "INDETERMINATE"
    else if warn then "WARN"
    else "PASS";
  o := Out(verdict, cov, short, score, reserve, liab, prohibited, conditional);
}

method AssertSpec(
  assets_provided: bool, tokens_provided: bool, tokens_positive: bool,
  rows: seq<ReserveRow>, liab: real, prohibited: real, conditional: real,
  earned: int, high_weight_fail: bool
)
  requires liab >= 0.0
  requires prohibited >= 0.0 && conditional >= 0.0
  requires earned >= 0 && earned <= 19
{
  var o := TwinCompute(assets_provided, tokens_provided, tokens_positive, rows, liab, prohibited, conditional, earned, high_weight_fail);
  var computable := assets_provided && tokens_provided && tokens_positive && liab > 0.0;
  var reserve := (CountedCents(rows) as real) / 100.0;
  assert o.determination == (if (computable && reserve < liab) || HardAssetFail(rows) || high_weight_fail then "FAIL" else if !computable then "INDETERMINATE" else if HasConditional(rows) || o.aicpa_pct < 80 then "WARN" else "PASS");
  assert computable ==> reserve / liab * 100.0 >= 0.0;
  assert maxReal(0.0, liab - reserve) >= 0.0;
  assert o.coverage_pct == (if computable then RealVal(roundTo(reserve / liab * 100.0, 10000)) else NoReal);
  assert o.shortfall == (if computable then RealVal(roundTo(maxReal(0.0, liab - reserve), 100)) else NoReal);
  assert o.aicpa_pct == (earned * 100 + 9) / 19;
  assert o.total_reserves == reserve && o.total_liabilities == liab && o.prohibited == prohibited && o.conditional == conditional;
  assert (o.coverage_pct == NoReal) == !computable;
  assert o.determination == "PASS" ==> liab > 0.0 && !HardAssetFail(rows) && !HasConditional(rows);
  ScoringBasics();
}
