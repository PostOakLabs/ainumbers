// Target: art-374-test-nav-error-materiality
// Mechanical proof model; no human wrote the spec.
//
// Exact fixed-point integers with scale 10^8, NO float types. The driver parses
// decimal strings into scaled integers and renders the result strings; Dafny
// decides signed error, relative error, the industry and declared-policy
// breaches, the verdict, estimated impact and the reprocessing indication.
// The erroneous and corrected NAV values are supplied and asserted here.

const SCALE: int := 100000000
const INDUSTRY_ABSOLUTE: int := 500000
const INDUSTRY_PERCENT: int := 100000000

function absFixed(a: int): int
{
  if a < 0 then -a else a
}

function mulFixed(a: int, b: int): int
{
  (a * b) / SCALE
}

function divFixed(a: int, b: int): int
{
  if b == 0 then 0 else (a * SCALE) / b
}

function errorPct(abs_error: int, corrected_fixed: int): int
{
  if corrected_fixed == 0 then 0 else mulFixed(divFixed(abs_error, absFixed(corrected_fixed)), 100 * SCALE)
}

function directionOf(d: int): seq<char>
{
  if d > 0 then "overstated" else (if d < 0 then "understated" else "none")
}

function verdictOf(structural: bool, material: bool): seq<char>
{
  if structural then "INDETERMINATE" else (if material then "MATERIAL" else "IMMATERIAL")
}

lemma FixedPointSamples()
  ensures absFixed(-100000) == 100000
  ensures errorPct(100000, 1000000000) == 1000000
  ensures errorPct(2000000, 1000000000) == 20000000
  ensures directionOf(100000) == "overstated"
  ensures verdictOf(false, true) == "MATERIAL"
{
}

datatype OptInt = NoInt | SomeInt(v: int)

datatype Out = Out(
  structural_error: bool,
  error_amount: int,
  abs_error: int,
  error_direction: seq<char>,
  error_pct: int,
  industry_abs_breach: bool,
  industry_pct_breach: bool,
  industry_material: bool,
  policy_abs_breach: bool,
  policy_pct_breach: bool,
  policy_material: bool,
  verdict: seq<char>,
  estimated_impact: OptInt,
  reprocessing_need: bool
)

method TwinCompute(
  erroneous_fixed: int, corrected_fixed: int,
  absolute_threshold_fixed: int, percent_threshold_fixed: int,
  shares_fixed: OptInt
) returns (o: Out)
  requires absolute_threshold_fixed >= 0
  requires percent_threshold_fixed >= 0
  // SPEC S1
  ensures o.error_amount == erroneous_fixed - corrected_fixed
  // SPEC S2
  ensures o.abs_error == absFixed(o.error_amount)
  // SPEC S3
  ensures o.error_direction == directionOf(o.error_amount)
  // SPEC S4
  ensures o.structural_error == (corrected_fixed == 0)
  // SPEC S5
  ensures o.error_pct == errorPct(o.abs_error, corrected_fixed)
  // SPEC S6
  ensures o.industry_abs_breach == (o.abs_error >= 500000)
  // SPEC S7
  ensures o.industry_pct_breach == (o.error_pct >= 100000000)
  // SPEC S8
  ensures o.industry_material == (o.industry_abs_breach || o.industry_pct_breach)
  // SPEC S9
  ensures o.policy_abs_breach == (o.abs_error >= absolute_threshold_fixed)
  // SPEC S10
  ensures o.policy_pct_breach == (o.error_pct >= percent_threshold_fixed)
  // SPEC S11
  ensures o.policy_material == (!o.structural_error && (o.policy_abs_breach || o.policy_pct_breach))
  // SPEC S12
  ensures o.verdict == verdictOf(o.structural_error, o.policy_material)
  // SPEC S13
  ensures o.reprocessing_need == o.policy_material
  // SPEC S14
  ensures o.estimated_impact == (if !o.structural_error && o.policy_material && shares_fixed != NoInt then SomeInt(mulFixed(o.abs_error, shares_fixed.v)) else NoInt)
{
  var diff := erroneous_fixed - corrected_fixed;
  var ae := absFixed(diff);
  var structural := corrected_fixed == 0;
  var pct := errorPct(ae, corrected_fixed);
  var iab := ae >= INDUSTRY_ABSOLUTE;
  var ipb := pct >= INDUSTRY_PERCENT;
  var pab := ae >= absolute_threshold_fixed;
  var ppb := pct >= percent_threshold_fixed;
  var material := !structural && (pab || ppb);
  var impact: OptInt := NoInt;
  if !structural && material && shares_fixed != NoInt {
    impact := SomeInt(mulFixed(ae, shares_fixed.v));
  }
  o := Out(structural, diff, ae, directionOf(diff), pct, iab, ipb, iab || ipb,
    pab, ppb, material, verdictOf(structural, material), impact, material);
}

method AssertSpec()
{
  var a := TwinCompute(1000100000, 1000000000, 500000, 100000000, NoInt);
  assert !a.structural_error;
  assert a.error_amount == 100000;
  assert a.abs_error == 100000;
  assert a.error_direction == "overstated";
  assert a.error_pct == 1000000;
  assert !a.industry_abs_breach;
  assert !a.industry_pct_breach;
  assert !a.industry_material;
  assert !a.policy_abs_breach;
  assert !a.policy_pct_breach;
  assert !a.policy_material;
  assert a.verdict == "IMMATERIAL";
  assert a.estimated_impact == NoInt;
  assert !a.reprocessing_need;

  var b := TwinCompute(1002000000, 1000000000, 500000, 100000000, NoInt);
  assert b.error_amount == 2000000;
  assert b.error_pct == 20000000;
  assert b.industry_abs_breach;
  assert b.industry_material;
  assert b.policy_material;
  assert b.verdict == "MATERIAL";
  assert b.reprocessing_need;

  var c := TwinCompute(1000000000, 0, 500000, 100000000, SomeInt(1000));
  assert c.structural_error;
  assert c.error_pct == 0;
  assert !c.policy_material;
  assert c.verdict == "INDETERMINATE";
  assert c.estimated_impact == NoInt;
  FixedPointSamples();
}
