// Target: art-11-vop-batch-match-rate-analyser
//
// Model of compute(pp)'s output_payload arithmetic over exact reals/ints.
// Per-record similarity is supplied as an exact real (see notes.json); the
// JS twin computes the kernel's normalize/Jaro-Winkler/token-sort pipeline
// and converts each float result to an exact rational before calling here.
// Rate uses exact floor(v*S + 1/2)/S with S = 10 (toFixed(1)).
// Clause ids are the AGREED ids of spec-reconciled.md.

function {:opaque} round1(v: real): real
{
  ((v * 10.0 + 0.5).Floor as real) / 10.0
}

function outcome(s: real, matchT: real, closeT: real): int
{
  if s >= matchT then 2 else if s >= closeT then 1 else 0
}

function countOutcome(sims: seq<real>, matchT: real, closeT: real, i: int, k: int): int
  decreases |sims| - i
{
  if i < 0 || i >= |sims| then 0
  else (if outcome(sims[i], matchT, closeT) == k then 1 else 0) +
       countOutcome(sims, matchT, closeT, i + 1, k)
}

datatype Out = Out(total: int, matches: int, closes: int, nonmatches: int, rate: real)

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma MulLeMonoLeft(c: real, a: real, b: real)
  requires c >= 0.0
  requires a <= b
  ensures c * a <= c * b
{
  assert c * b - c * a == c * (b - a);
  assert b - a >= 0.0;
  assert c * (b - a) >= 0.0;
}

lemma DivMono(a: real, b: real, c: real)
  requires a <= b
  requires c > 0.0
  ensures a / c <= b / c
{
  assert 1.0 / c > 0.0;
  assert a / c == (1.0 / c) * a;
  assert b / c == (1.0 / c) * b;
  MulLeMonoLeft(1.0 / c, a, b);
}

// SPEC M1: required monotonicity lemma for exact round-to-one-decimal.
lemma Round1Mono(a: real, b: real)
  requires a <= b
  ensures round1(a) <= round1(b)
{
  reveal round1();
  assert a * 10.0 + 0.5 <= b * 10.0 + 0.5;
  FloorMono(a * 10.0 + 0.5, b * 10.0 + 0.5);
  assert ((a * 10.0 + 0.5).Floor as real) / 10.0 <= ((b * 10.0 + 0.5).Floor as real) / 10.0;
}

lemma Round1Bounds(v: real)
  requires 0.0 <= v <= 100.0
  ensures 0.0 <= round1(v) <= 100.0
{
  reveal round1();
  var y := v * 10.0 + 0.5;
  assert 0.5 <= y;
  assert y <= 1000.5;
  FloorMono(0.5, y);
  assert (0.5).Floor <= y.Floor;
  assert (0.5).Floor == 0;
  FloorMono(y, 1000.5);
  assert y.Floor <= (1000.5).Floor;
  assert (1000.5).Floor == 1000;
}

lemma OutcomeRange(s: real, matchT: real, closeT: real)
  ensures outcome(s, matchT, closeT) == 0 || outcome(s, matchT, closeT) == 1 || outcome(s, matchT, closeT) == 2
{
  if s >= matchT {
  } else if s >= closeT {
  } else {
  }
}

lemma CountNonneg(sims: seq<real>, matchT: real, closeT: real, i: int, k: int)
  requires 0 <= i <= |sims|
  ensures 0 <= countOutcome(sims, matchT, closeT, i, k)
  decreases |sims| - i
{
  if i < |sims| {
    CountNonneg(sims, matchT, closeT, i + 1, k);
  }
}

lemma CountUpper(sims: seq<real>, matchT: real, closeT: real, i: int, k: int)
  requires 0 <= i <= |sims|
  ensures countOutcome(sims, matchT, closeT, i, k) <= |sims| - i
  decreases |sims| - i
{
  if i < |sims| {
    CountUpper(sims, matchT, closeT, i + 1, k);
  }
}

lemma CountSum(sims: seq<real>, matchT: real, closeT: real, i: int)
  requires 0 <= i <= |sims|
  ensures countOutcome(sims, matchT, closeT, i, 2) + countOutcome(sims, matchT, closeT, i, 1) + countOutcome(sims, matchT, closeT, i, 0) == |sims| - i
  decreases |sims| - i
{
  if i < |sims| {
    CountSum(sims, matchT, closeT, i + 1);
    OutcomeRange(sims[i], matchT, closeT);
  }
}

lemma RateArgBounds(m: int, total: int)
  requires 0 <= m <= total
  requires total > 0
  ensures 0.0 <= (m as real) * 100.0 / (total as real) <= 100.0
{
  assert (m as real) >= 0.0;
  assert (total as real) > 0.0;
  assert (m as real) <= (total as real);
  DivMono(0.0, (m as real) * 100.0, (total as real));
  assert 0.0 / (total as real) == 0.0;
  DivMono((m as real) * 100.0, (total as real) * 100.0, (total as real));
  assert ((total as real) * 100.0) / (total as real) == 100.0;
}

method TwinCompute(sims: seq<real>, matchT: real, closeT: real) returns (o: Out)
  requires |sims| >= 0
  // SPEC S1
  ensures o.total == |sims|
  // SPEC S2
  ensures o.matches + o.closes + o.nonmatches == o.total
  // SPEC S3
  ensures o.matches >= 0 && o.closes >= 0 && o.nonmatches >= 0
  // SPEC S4
  ensures o.matches <= o.total && o.closes <= o.total && o.nonmatches <= o.total
  // SPEC S5
  ensures o.matches == countOutcome(sims, matchT, closeT, 0, 2)
  // SPEC S6
  ensures o.closes == countOutcome(sims, matchT, closeT, 0, 1)
  // SPEC S7
  ensures o.nonmatches == countOutcome(sims, matchT, closeT, 0, 0)
  // SPEC S8
  ensures o.total == 0 ==> o.rate == 0.0
  // SPEC S9
  ensures o.total > 0 ==> o.rate == round1((o.matches as real) * 100.0 / (o.total as real))
  // SPEC S10
  ensures 0.0 <= o.rate && o.rate <= 100.0
{
  var m: int := countOutcome(sims, matchT, closeT, 0, 2);
  var c: int := countOutcome(sims, matchT, closeT, 0, 1);
  var n: int := countOutcome(sims, matchT, closeT, 0, 0);
  var r: real := 0.0;
  if |sims| > 0 {
    var v: real := (m as real) * 100.0 / (|sims| as real);
    r := round1(v);
  }
  o := Out(|sims|, m, c, n, r);

  CountSum(sims, matchT, closeT, 0);
  CountNonneg(sims, matchT, closeT, 0, 2);
  CountNonneg(sims, matchT, closeT, 0, 1);
  CountNonneg(sims, matchT, closeT, 0, 0);
  CountUpper(sims, matchT, closeT, 0, 2);
  CountUpper(sims, matchT, closeT, 0, 1);
  CountUpper(sims, matchT, closeT, 0, 0);
  if |sims| == 0 {
  } else {
    RateArgBounds(m, |sims|);
    Round1Bounds((m as real) * 100.0 / (|sims| as real));
  }
}

method AssertS1(sims: seq<real>, matchT: real, closeT: real)
{
  var o := TwinCompute(sims, matchT, closeT);
  assert o.total == |sims|;
}

method AssertS2(sims: seq<real>, matchT: real, closeT: real)
{
  var o := TwinCompute(sims, matchT, closeT);
  assert o.matches + o.closes + o.nonmatches == o.total;
}

method AssertS3(sims: seq<real>, matchT: real, closeT: real)
{
  var o := TwinCompute(sims, matchT, closeT);
  assert o.matches >= 0 && o.closes >= 0 && o.nonmatches >= 0;
}

method AssertS4(sims: seq<real>, matchT: real, closeT: real)
{
  var o := TwinCompute(sims, matchT, closeT);
  assert o.matches <= o.total && o.closes <= o.total && o.nonmatches <= o.total;
}

method AssertS5(sims: seq<real>, matchT: real, closeT: real)
{
  var o := TwinCompute(sims, matchT, closeT);
  assert o.matches == countOutcome(sims, matchT, closeT, 0, 2);
}

method AssertS6(sims: seq<real>, matchT: real, closeT: real)
{
  var o := TwinCompute(sims, matchT, closeT);
  assert o.closes == countOutcome(sims, matchT, closeT, 0, 1);
}

method AssertS7(sims: seq<real>, matchT: real, closeT: real)
{
  var o := TwinCompute(sims, matchT, closeT);
  assert o.nonmatches == countOutcome(sims, matchT, closeT, 0, 0);
}

method AssertS8(sims: seq<real>, matchT: real, closeT: real)
{
  var o := TwinCompute(sims, matchT, closeT);
  assert o.total == 0 ==> o.rate == 0.0;
}

method AssertS9(sims: seq<real>, matchT: real, closeT: real)
{
  var o := TwinCompute(sims, matchT, closeT);
  assert o.total > 0 ==> o.rate == round1((o.matches as real) * 100.0 / (o.total as real));
}

method AssertS10(sims: seq<real>, matchT: real, closeT: real)
{
  var o := TwinCompute(sims, matchT, closeT);
  assert 0.0 <= o.rate && o.rate <= 100.0;
}
