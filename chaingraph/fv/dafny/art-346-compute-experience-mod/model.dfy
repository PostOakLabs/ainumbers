// Model of the experience modification factor: each claim is split at the split point into a
// primary and an excess part, the sums are rounded, and the modification factor and rating class
// follow from the published formula with caller-supplied table values. Numbers are exact
// rationals. Text, list or object values in numeric fields are outside the modelled domain.

datatype J = JU | JN | JB(b: bool) | JNum(x: real) | JNaN | JInf | JS(s: seq<char>) | JA | JO

datatype Out = Out(mod: real, rating_class: seq<char>, actual_primary_losses: real, actual_excess_losses: real,
  actual_total_losses: real, expected_losses: real, expected_primary_losses: real, expected_excess_losses: real,
  split_point: real, weighting_value: real, ballast_value: real, claim_count: int, zero_denominator: bool)

const Basis: seq<char> := "NCCI Experience Rating Plan Manual (published national experience rating formula: Mod = (Ap + W×Ae + (1-W)×Ee + B) / (Ep + B))"
const Note: seq<char> := "Split point, expected losses, expected primary losses, weighting value, and ballast value are licensed NCCI/state rating-bureau table values supplied by the caller from their own NCCI experience rating worksheet -- this kernel never vendors or reproduces those tables, only the published per-claim split and mod formula."

// Number(v) with a default for results that are not finite.
function SafeNum(v: J, d: real): real
{
  match v
  case JU => d
  case JN => 0.0
  case JB(b) => if b then 1.0 else 0.0
  case JNum(x) => x
  case JNaN => d
  case JInf => d
  case JS(_) => d
  case JA => d
  case JO => d
}

predicate Truthy(v: J)
{
  match v
  case JU => false
  case JN => false
  case JB(b) => b
  case JNum(x) => x != 0.0
  case JNaN => false
  case JInf => true
  case JS(s) => s != []
  case JA => true
  case JO => true
}

predicate Coerced(v: J) { v.JS? || v.JA? || v.JO? }
function Round2(v: real): real { ((v * 100.0 + 0.5).Floor as real) / 100.0 }

function Clamp01(x: real): real { if x < 0.0 then 0.0 else if x > 1.0 then 1.0 else x }
function Incurred(v: J): real { if SafeNum(v, 0.0) < 0.0 then 0.0 else SafeNum(v, 0.0) }
function Least(a: real, b: real): real { if a < b then a else b }
function Excess(a: real, split: real): real { if a - split < 0.0 then 0.0 else a - split }

function SumPrimary(cs: seq<J>, split: real): real
  decreases |cs|
{
  if |cs| == 0 then 0.0 else SumPrimary(cs[..|cs| - 1], split) + Least(Incurred(cs[|cs| - 1]), split)
}

function SumExcess(cs: seq<J>, split: real): real
  decreases |cs|
{
  if |cs| == 0 then 0.0 else SumExcess(cs[..|cs| - 1], split) + Excess(Incurred(cs[|cs| - 1]), split)
}

predicate InDomain(cs: seq<J>, split: J, expected: J, primary: J, weight: J, ballast: J)
{
  !Coerced(split) && !Coerced(expected) && !Coerced(primary) && !Coerced(weight) && !Coerced(ballast) &&
  forall i :: 0 <= i < |cs| ==> !Coerced(cs[i])
}

lemma ExcessNotNegative(cs: seq<J>, split: real)
  ensures SumExcess(cs, split) >= 0.0
  decreases |cs|
{
  if |cs| > 0 { ExcessNotNegative(cs[..|cs| - 1], split); }
}

lemma ClampInRange(x: real)
  ensures 0.0 <= Clamp01(x) <= 1.0
{
}

method TwinCompute(claims: seq<J>, split: J, expected: J, primary: J, weight: J, ballast: J) returns (o: Out)
  ensures o.actual_primary_losses == Round2(SumPrimary(claims, SafeNum(split, 0.0)))
  ensures o.actual_excess_losses == Round2(SumExcess(claims, SafeNum(split, 0.0)))
  ensures o.actual_total_losses == Round2(o.actual_primary_losses + o.actual_excess_losses)
  ensures o.expected_losses == Round2(SafeNum(expected, 0.0))
  ensures o.expected_primary_losses == Round2(SafeNum(primary, 0.0))
  ensures o.expected_excess_losses == Round2(SafeNum(expected, 0.0) - SafeNum(primary, 0.0))
  ensures o.split_point == Round2(SafeNum(split, 0.0))
  ensures o.weighting_value == Clamp01(SafeNum(weight, 0.0))
  ensures o.ballast_value == Round2(SafeNum(ballast, 0.0))
  ensures o.claim_count == |claims|
  ensures o.zero_denominator == (SafeNum(primary, 0.0) + SafeNum(ballast, 0.0) <= 0.0)
  ensures o.zero_denominator || o.mod == Round2((o.actual_primary_losses + o.weighting_value * o.actual_excess_losses + (1.0 - o.weighting_value) * o.expected_excess_losses + SafeNum(ballast, 0.0)) / (SafeNum(primary, 0.0) + SafeNum(ballast, 0.0)))
  ensures !o.zero_denominator || o.mod == 0.0
  ensures o.rating_class == (if o.zero_denominator then "undetermined" else if o.mod > 1.0 then "debit" else if o.mod < 1.0 then "credit" else "unity")
{
  var sp := SafeNum(split, 0.0);
  var el := SafeNum(expected, 0.0);
  var ep := SafeNum(primary, 0.0);
  var w := Clamp01(SafeNum(weight, 0.0));
  var b := SafeNum(ballast, 0.0);
  var ap := Round2(SumPrimary(claims, sp));
  var ax := Round2(SumExcess(claims, sp));
  var ee := Round2(el - ep);
  var den := ep + b;
  var mod := 0.0;
  var cls := "undetermined";
  if den > 0.0 {
    mod := Round2((ap + w * ax + (1.0 - w) * ee + b) / den);
    cls := if mod > 1.0 then "debit" else if mod < 1.0 then "credit" else "unity";
  }
  o := Out(mod, cls, ap, ax, Round2(ap + ax), Round2(el), Round2(ep), ee, Round2(sp), w, Round2(b), |claims|, den <= 0.0);
}

method TwinComputeFull(claims: seq<J>, split: J, expected: J, primary: J, weight: J, ballast: J) returns (o: Out)
{
  o := TwinCompute(claims, split, expected, primary, weight, ballast);
}

method AssertSpec(claims: seq<J>, split: J, expected: J, primary: J, weight: J, ballast: J)
{
  var o := TwinCompute(claims, split, expected, primary, weight, ballast);
  assert o.actual_primary_losses == Round2(SumPrimary(claims, SafeNum(split, 0.0)));
  assert o.actual_excess_losses == Round2(SumExcess(claims, SafeNum(split, 0.0)));
  assert o.actual_total_losses == Round2(o.actual_primary_losses + o.actual_excess_losses);
  assert o.expected_losses == Round2(SafeNum(expected, 0.0));
  assert o.expected_primary_losses == Round2(SafeNum(primary, 0.0));
  assert o.expected_excess_losses == Round2(SafeNum(expected, 0.0) - SafeNum(primary, 0.0));
  assert o.split_point == Round2(SafeNum(split, 0.0));
  assert o.weighting_value == Clamp01(SafeNum(weight, 0.0));
  assert o.ballast_value == Round2(SafeNum(ballast, 0.0));
  assert o.claim_count == |claims|;
  assert o.zero_denominator == (SafeNum(primary, 0.0) + SafeNum(ballast, 0.0) <= 0.0);
  assert o.zero_denominator || o.mod == Round2((o.actual_primary_losses + o.weighting_value * o.actual_excess_losses + (1.0 - o.weighting_value) * o.expected_excess_losses + SafeNum(ballast, 0.0)) / (SafeNum(primary, 0.0) + SafeNum(ballast, 0.0)));
  assert !o.zero_denominator || o.mod == 0.0;
  assert o.rating_class == (if o.zero_denominator then "undetermined" else if o.mod > 1.0 then "debit" else if o.mod < 1.0 then "credit" else "unity");
}
