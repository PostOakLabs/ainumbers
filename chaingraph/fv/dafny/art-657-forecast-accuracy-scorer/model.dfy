// Target: art-657-forecast-accuracy-scorer
// Mechanical proof model; no human wrote the spec.
// Mechanical proof model; no human wrote the spec.
//
// Self-contained model of compute(pp) over exact rationals (Dafny `real`).
// brier/base/reference/skill/category math is exact real arithmetic;
// `round6(v)` is floor(v*1000000+1/2)/1000000, proved via Floor monotonicity.
// Math.log is transcendental and absent from Dafny real: each log term and
// category log sum is supplied by the twin driver as an exact real input.
// NO float types, no axioms, no assume, no {:verify false}, no {:extern}.
// Clause ids follow spec-reconciled.md (CANDIDATE S17 from pass A only).

function {:opaque} round6(v: real): real
{
  ((v * 1000000.0 + 0.5).Floor as real) / 1000000.0
}

function min(a: real, b: real): real
{
  if a <= b then a else b
}

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma MulNonneg(a: real, b: real)
  requires a >= 0.0 && b >= 0.0
  ensures a * b >= 0.0
{
  assert a * b == b * a;
  assert b * a >= 0.0;
}

lemma SquareLeOne(d: real)
  requires -1.0 <= d <= 1.0
  ensures d * d <= 1.0
{
  assert d + 1.0 >= 0.0;
  assert 1.0 - d >= 0.0;
  MulNonneg(d + 1.0, 1.0 - d);
  assert (d + 1.0) * (1.0 - d) == 1.0 - d * d;
}

lemma Round6Nonneg(x: real)
  requires x >= 0.0
  ensures round6(x) >= 0.0
{
  reveal round6();
  assert x * 1000000.0 + 0.5 >= 0.5;
  assert (x * 1000000.0 + 0.5).Floor >= 0;
}

lemma Round6LeOne(x: real)
  requires x <= 1.0
  ensures round6(x) <= 1.0
{
  reveal round6();
  var y := x * 1000000.0 + 0.5;
  assert y <= 1000000.5;
  FloorMono(y, 1000000.5);
  assert y.Floor <= (1000000.5).Floor;
  assert (1000000.5).Floor == 1000000;
}

lemma Round6Mono(a: real, b: real)
  requires a <= b
  ensures round6(a) <= round6(b)
{
  reveal round6();
  assert a * 1000000.0 + 0.5 <= b * 1000000.0 + 0.5;
  FloorMono(a * 1000000.0 + 0.5, b * 1000000.0 + 0.5);
}

function SumBrier(probs: seq<real>, outcomes: seq<int>, i: int): real
  requires 0 <= i <= |probs| && |probs| == |outcomes|
  decreases |probs| - i
{
  if i == |probs| then 0.0
  else (probs[i] - outcomes[i] as real) * (probs[i] - outcomes[i] as real) + SumBrier(probs, outcomes, i + 1)
}

lemma SumBrierBounds(probs: seq<real>, outcomes: seq<int>, i: int)
  requires 0 <= i <= |probs| && |probs| == |outcomes|
  requires forall k :: i <= k < |probs| ==> 0.0 <= probs[k] <= 1.0 && (outcomes[k] == 0 || outcomes[k] == 1)
  ensures 0.0 <= SumBrier(probs, outcomes, i) && SumBrier(probs, outcomes, i) <= (|probs| as real) - (i as real)
  decreases |probs| - i
{
  if i < |probs| {
    var d := probs[i] - outcomes[i] as real;
    assert -1.0 <= d <= 1.0;
    SquareLeOne(d);
    assert 0.0 <= d * d;
    assert forall k :: i + 1 <= k < |probs| ==> 0.0 <= probs[k] <= 1.0 && (outcomes[k] == 0 || outcomes[k] == 1);
    SumBrierBounds(probs, outcomes, i + 1);
    assert SumBrier(probs, outcomes, i) == d * d + SumBrier(probs, outcomes, i + 1);
  }
}

function SumOutcome(outcomes: seq<int>, i: int): int
  requires 0 <= i <= |outcomes|
  decreases |outcomes| - i
{
  if i == |outcomes| then 0 else outcomes[i] + SumOutcome(outcomes, i + 1)
}

lemma SumOutcomeBounds(outcomes: seq<int>, i: int)
  requires 0 <= i <= |outcomes|
  requires forall k :: i <= k < |outcomes| ==> outcomes[k] == 0 || outcomes[k] == 1
  ensures 0 <= SumOutcome(outcomes, i) && SumOutcome(outcomes, i) <= |outcomes| - i
  decreases |outcomes| - i
{
  if i < |outcomes| {
    SumOutcomeBounds(outcomes, i + 1);
  }
}

function SumRef(refProb: real, outcomes: seq<int>, i: int): real
  requires 0 <= i <= |outcomes|
  decreases |outcomes| - i
{
  if i == |outcomes| then 0.0
  else (refProb - outcomes[i] as real) * (refProb - outcomes[i] as real) + SumRef(refProb, outcomes, i + 1)
}

lemma SumRefBounds(refProb: real, outcomes: seq<int>, i: int)
  requires 0 <= i <= |outcomes|
  requires 0.0 <= refProb <= 1.0
  requires forall k :: i <= k < |outcomes| ==> outcomes[k] == 0 || outcomes[k] == 1
  ensures 0.0 <= SumRef(refProb, outcomes, i) && SumRef(refProb, outcomes, i) <= (|outcomes| as real) - (i as real)
  decreases |outcomes| - i
{
  if i < |outcomes| {
    var d := refProb - outcomes[i] as real;
    assert -1.0 <= d <= 1.0;
    SquareLeOne(d);
    assert 0.0 <= d * d;
    assert forall k :: i + 1 <= k < |outcomes| ==> outcomes[k] == 0 || outcomes[k] == 1;
    SumRefBounds(refProb, outcomes, i + 1);
    assert SumRef(refProb, outcomes, i) == d * d + SumRef(refProb, outcomes, i + 1);
  }
}

function SumLog(logTerms: seq<real>, i: int): real
  requires 0 <= i <= |logTerms|
  decreases |logTerms| - i
{
  if i == |logTerms| then 0.0 else logTerms[i] + SumLog(logTerms, i + 1)
}

lemma SumLogNonneg(logTerms: seq<real>, i: int)
  requires 0 <= i <= |logTerms|
  requires forall k :: i <= k < |logTerms| ==> logTerms[k] >= 0.0
  ensures SumLog(logTerms, i) >= 0.0
  decreases |logTerms| - i
{
  if i < |logTerms| {
    assert logTerms[i] >= 0.0;
    SumLogNonneg(logTerms, i + 1);
  }
}

function CatCount(cats: seq<int>, c: int, i: int): int
  requires 0 <= i <= |cats|
  decreases |cats| - i
{
  if i == |cats| then 0 else (if cats[i] == c then 1 else 0) + CatCount(cats, c, i + 1)
}

lemma CatCountBounds(cats: seq<int>, c: int, i: int)
  requires 0 <= i <= |cats|
  ensures 0 <= CatCount(cats, c, i) && CatCount(cats, c, i) <= |cats| - i
  decreases |cats| - i
{
  if i < |cats| {
    CatCountBounds(cats, c, i + 1);
  }
}

lemma CatCountStep(cats: seq<int>, c: int, d: int, i: int)
  requires 0 <= i < |cats|
  ensures CatCount(cats, d, i) == CatCount(cats, d, i + 1) + (if cats[i] == d then 1 else 0)
{
}

lemma CatCountsSum(cats: seq<int>, i: int)
  requires 0 <= i <= |cats|
  requires forall k :: i <= k < |cats| ==> 0 <= cats[k] < 6
  ensures CatCount(cats, 0, i) + CatCount(cats, 1, i) + CatCount(cats, 2, i) + CatCount(cats, 3, i) + CatCount(cats, 4, i) + CatCount(cats, 5, i) == |cats| - i
  decreases |cats| - i
{
  if i < |cats| {
    CatCountsSum(cats, i + 1);
    var c := cats[i];
    CatCountStep(cats, c, 0, i);
    CatCountStep(cats, c, 1, i);
    CatCountStep(cats, c, 2, i);
    CatCountStep(cats, c, 3, i);
    CatCountStep(cats, c, 4, i);
    CatCountStep(cats, c, 5, i);
    assert (if c == 0 then 1 else 0) + (if c == 1 then 1 else 0) + (if c == 2 then 1 else 0) + (if c == 3 then 1 else 0) + (if c == 4 then 1 else 0) + (if c == 5 then 1 else 0) == 1;
  }
}

function CatBrier(probs: seq<real>, outcomes: seq<int>, cats: seq<int>, c: int, i: int): real
  requires 0 <= i <= |probs| && |probs| == |outcomes| == |cats|
  decreases |probs| - i
{
  if i == |probs| then 0.0
  else (if cats[i] == c then (probs[i] - outcomes[i] as real) * (probs[i] - outcomes[i] as real) else 0.0) + CatBrier(probs, outcomes, cats, c, i + 1)
}

datatype CatStat = CatStat(n: int, has: bool, brier: real, logScore: real)

datatype Out = Out(
  n: int,
  brier_score: real,
  log_score: real,
  base_rate: real,
  reference_probability: real,
  brier_reference: real,
  brier_skill_score: real,
  has_skill: bool,
  accuracy_class: seq<char>,
  cat_stats: seq<CatStat>
)

method TwinCompute(
  probs: seq<real>,
  outcomes: seq<int>,
  cats: seq<int>,
  logTerms: seq<real>,
  catLogSums: seq<real>,
  refProb: real
) returns (o: Out)
  requires |probs| == |outcomes| && |outcomes| == |cats| && |cats| == |logTerms|
  requires |probs| > 0
  requires forall k :: 0 <= k < |probs| ==> 0.0 <= probs[k] <= 1.0
  requires forall k :: 0 <= k < |probs| ==> outcomes[k] == 0 || outcomes[k] == 1
  requires forall k :: 0 <= k < |probs| ==> 0 <= cats[k] < 6
  requires forall k :: 0 <= k < |logTerms| ==> logTerms[k] >= 0.0
  requires |catLogSums| == 6
  requires forall k :: 0 <= k < 6 ==> catLogSums[k] >= 0.0
  requires 0.0 <= refProb <= 1.0
  // SPEC S1
  ensures o.n == |probs|
  // SPEC S2
  ensures o.brier_score == round6(SumBrier(probs, outcomes, 0) / (|probs| as real))
  // SPEC S3
  ensures 0.0 <= o.brier_score && o.brier_score <= 1.0
  // SPEC S4
  ensures o.base_rate == round6((SumOutcome(outcomes, 0) as real) / (|probs| as real))
  // SPEC S5
  ensures 0.0 <= o.base_rate && o.base_rate <= 1.0
  // SPEC S6
  ensures o.reference_probability == round6(refProb)
  // SPEC S7
  ensures o.brier_reference == round6(SumRef(refProb, outcomes, 0) / (|probs| as real))
  // SPEC S8
  ensures 0.0 <= o.brier_reference && o.brier_reference <= 1.0
  // SPEC S9
  ensures o.has_skill == (SumRef(refProb, outcomes, 0) > 0.0)
  // SPEC S10
  ensures !o.has_skill || o.brier_skill_score == round6(1.0 - (SumBrier(probs, outcomes, 0) / (|probs| as real)) / (SumRef(refProb, outcomes, 0) / (|probs| as real)))
  // SPEC S11
  ensures o.log_score == round6(SumLog(logTerms, 0) / (|probs| as real))
  // SPEC S12
  ensures 0.0 <= o.log_score
  // SPEC S13
  ensures |o.cat_stats| == 6
  // SPEC S14
  ensures o.cat_stats[0].n + o.cat_stats[1].n + o.cat_stats[2].n + o.cat_stats[3].n + o.cat_stats[4].n + o.cat_stats[5].n == o.n
  // SPEC S15
  ensures o.brier_score <= 0.05 ==> o.accuracy_class == "EXCELLENT"
  // SPEC S16
  ensures o.brier_score > 0.05 && o.brier_score <= 0.15 ==> o.accuracy_class == "GOOD"
  // CANDIDATE S17
  ensures o.brier_score > 0.15 && o.brier_score <= 0.25 ==> o.accuracy_class == "FAIR"
  // SPEC S18
  ensures o.brier_score > 0.25 ==> o.accuracy_class == "POOR"
{
  var n := |probs|;
  var nr := n as real;
  var bs := SumBrier(probs, outcomes, 0);
  var os := SumOutcome(outcomes, 0);
  var rs := SumRef(refProb, outcomes, 0);
  var ls := SumLog(logTerms, 0);
  var bscore := round6(bs / nr);
  var skillVal := if rs > 0.0 then round6(1.0 - (bs / nr) / (rs / nr)) else 0.0;
  var cls := if bscore <= 0.05 then "EXCELLENT" else if bscore <= 0.15 then "GOOD" else if bscore <= 0.25 then "FAIR" else "POOR";

  var c0 := CatCount(cats, 0, 0);
  var c1 := CatCount(cats, 1, 0);
  var c2 := CatCount(cats, 2, 0);
  var c3 := CatCount(cats, 3, 0);
  var c4 := CatCount(cats, 4, 0);
  var c5 := CatCount(cats, 5, 0);
  var cs0 := CatStat(c0, c0 > 0, if c0 > 0 then round6(CatBrier(probs, outcomes, cats, 0, 0) / (c0 as real)) else 0.0, if c0 > 0 then round6(catLogSums[0] / (c0 as real)) else 0.0);
  var cs1 := CatStat(c1, c1 > 0, if c1 > 0 then round6(CatBrier(probs, outcomes, cats, 1, 0) / (c1 as real)) else 0.0, if c1 > 0 then round6(catLogSums[1] / (c1 as real)) else 0.0);
  var cs2 := CatStat(c2, c2 > 0, if c2 > 0 then round6(CatBrier(probs, outcomes, cats, 2, 0) / (c2 as real)) else 0.0, if c2 > 0 then round6(catLogSums[2] / (c2 as real)) else 0.0);
  var cs3 := CatStat(c3, c3 > 0, if c3 > 0 then round6(CatBrier(probs, outcomes, cats, 3, 0) / (c3 as real)) else 0.0, if c3 > 0 then round6(catLogSums[3] / (c3 as real)) else 0.0);
  var cs4 := CatStat(c4, c4 > 0, if c4 > 0 then round6(CatBrier(probs, outcomes, cats, 4, 0) / (c4 as real)) else 0.0, if c4 > 0 then round6(catLogSums[4] / (c4 as real)) else 0.0);
  var cs5 := CatStat(c5, c5 > 0, if c5 > 0 then round6(CatBrier(probs, outcomes, cats, 5, 0) / (c5 as real)) else 0.0, if c5 > 0 then round6(catLogSums[5] / (c5 as real)) else 0.0);
  var cstats := [cs0, cs1, cs2, cs3, cs4, cs5];

  o := Out(n, bscore, round6(ls / nr), round6((os as real) / nr), round6(refProb), round6(rs / nr), skillVal, rs > 0.0, cls, cstats);

  assert nr > 0.0;
  SumBrierBounds(probs, outcomes, 0);
  assert 0.0 <= bs && bs <= nr;
  assert 0.0 <= bs / nr && bs / nr <= 1.0;
  Round6Nonneg(bs / nr);
  Round6LeOne(bs / nr);
  SumOutcomeBounds(outcomes, 0);
  assert 0 <= os <= n;
  assert 0.0 <= (os as real) / nr && (os as real) / nr <= 1.0;
  Round6Nonneg((os as real) / nr);
  Round6LeOne((os as real) / nr);
  Round6Nonneg(refProb);
  Round6LeOne(refProb);
  SumRefBounds(refProb, outcomes, 0);
  assert 0.0 <= rs && rs <= nr;
  assert 0.0 <= rs / nr && rs / nr <= 1.0;
  Round6Nonneg(rs / nr);
  Round6LeOne(rs / nr);
  SumLogNonneg(logTerms, 0);
  assert ls >= 0.0;
  assert ls / nr >= 0.0;
  Round6Nonneg(ls / nr);
  CatCountsSum(cats, 0);
  assert c0 + c1 + c2 + c3 + c4 + c5 == n;
}

method CheckSpec(
  probs: seq<real>,
  outcomes: seq<int>,
  cats: seq<int>,
  logTerms: seq<real>,
  catLogSums: seq<real>,
  refProb: real
)
  requires |probs| == |outcomes| && |outcomes| == |cats| && |cats| == |logTerms|
  requires |probs| > 0
  requires forall k :: 0 <= k < |probs| ==> 0.0 <= probs[k] <= 1.0
  requires forall k :: 0 <= k < |probs| ==> outcomes[k] == 0 || outcomes[k] == 1
  requires forall k :: 0 <= k < |probs| ==> 0 <= cats[k] < 6
  requires forall k :: 0 <= k < |logTerms| ==> logTerms[k] >= 0.0
  requires |catLogSums| == 6
  requires forall k :: 0 <= k < 6 ==> catLogSums[k] >= 0.0
  requires 0.0 <= refProb <= 1.0
{
  var o := TwinCompute(probs, outcomes, cats, logTerms, catLogSums, refProb);
  assert o.n == |probs|;
  assert o.brier_score == round6(SumBrier(probs, outcomes, 0) / (|probs| as real));
  assert 0.0 <= o.brier_score && o.brier_score <= 1.0;
  assert o.base_rate == round6((SumOutcome(outcomes, 0) as real) / (|probs| as real));
  assert 0.0 <= o.base_rate && o.base_rate <= 1.0;
  assert o.reference_probability == round6(refProb);
  assert o.brier_reference == round6(SumRef(refProb, outcomes, 0) / (|probs| as real));
  assert 0.0 <= o.brier_reference && o.brier_reference <= 1.0;
  assert o.has_skill == (SumRef(refProb, outcomes, 0) > 0.0);
  assert !o.has_skill || o.brier_skill_score == round6(1.0 - (SumBrier(probs, outcomes, 0) / (|probs| as real)) / (SumRef(refProb, outcomes, 0) / (|probs| as real)));
  assert o.log_score == round6(SumLog(logTerms, 0) / (|probs| as real));
  assert 0.0 <= o.log_score;
  assert |o.cat_stats| == 6;
  assert o.cat_stats[0].n + o.cat_stats[1].n + o.cat_stats[2].n + o.cat_stats[3].n + o.cat_stats[4].n + o.cat_stats[5].n == o.n;
  assert o.brier_score <= 0.05 ==> o.accuracy_class == "EXCELLENT";
  assert o.brier_score > 0.05 && o.brier_score <= 0.15 ==> o.accuracy_class == "GOOD";
  assert o.brier_score > 0.15 && o.brier_score <= 0.25 ==> o.accuracy_class == "FAIR";
  assert o.brier_score > 0.25 ==> o.accuracy_class == "POOR";
}
