// ============================================================================
// AppendixJ.dfy -- formal model of 12 CFR part 1026 (Regulation Z) Appendix J,
// the actuarial method for annual percentage rate on closed-end credit.
//
// Formal model of the actuarial method for annual percentage rate.
//
// Written from the regulation text quoted in the spec file (Appendix J (b)(1),
// (b)(6), (b)(7), (b)(8), (b)(9) and 12 CFR 1026.22(a)(2)-(3)), NOT from the
// shipped kernel. The shipped kernel is never read into this model.
//
// Three proof obligations:
//   O1 convergence    -- Bisect terminates and returns a bracket of width eps
//   O2 error bound    -- the bracket bounds the APR error in percentage points
//   O3 iteration order-- present value is invariant under permutation of flows
//
// NOTE ON THE NUMBER TYPE. Dafny's `real` is the RATIONALS, not the reals.
// The root of the Appendix J equation is in general irrational, so a theorem of
// the form "there exists i* with G(i*) == 0" would be FALSE in this model.
// Every claim below is therefore a BRACKETING claim -- sign change plus width --
// which needs no existence axiom and is what a tolerance test actually requires.
// ============================================================================

// ---------------------------------------------------------------------------
// 1. Transaction flows.  (b)(7): q/t are counts of FULL unit-periods, hence
//    integers; the leftover part of the interval lives only in the fraction.
// ---------------------------------------------------------------------------

datatype Flow = Flow(amount: real, q: nat, fr: real)

ghost predicate ValidFlow(fl: Flow) {
  0.0 <= fl.fr < 1.0 && fl.amount >= 0.0
}

ghost predicate ValidFlows(s: seq<Flow>) {
  forall k :: 0 <= k < |s| ==> ValidFlow(s[k])
}

// All advances sit at the beginning of the term (q = 0, fr = 0).  This is the
// single-advance case of Appendix J (c)(1) and the case the monotonicity
// argument (O1/O2) needs; with advances at later dates G need not be monotone
// and no convergence claim is made.
ghost predicate AtOrigin(fl: Flow) { fl.q == 0 && fl.fr == 0.0 }
ghost predicate AllAtOrigin(s: seq<Flow>) {
  forall k :: 0 <= k < |s| ==> AtOrigin(s[k])
}

// ---------------------------------------------------------------------------
// 2. Powers.  (1+i)^q with q a natural number -- no transcendental function is
//    needed anywhere in Appendix J, which is why this model is exact.
// ---------------------------------------------------------------------------

// Z3 does not do nonlinear real arithmetic on its own; these two are the only
// multiplication facts the rest of the file needs, and every monotonicity proof
// below routes through them rather than hoping the solver guesses.
lemma MulLeMonoLeft(c: real, a: real, b: real)
  requires c >= 0.0
  requires a <= b
  ensures c * a <= c * b
{
  assert c * b - c * a == c * (b - a);
  assert c * (b - a) >= 0.0;
}

lemma MulLtMonoLeft(c: real, a: real, b: real)
  requires c > 0.0
  requires a < b
  ensures c * a < c * b
{
  assert c * b - c * a == c * (b - a);
  assert c * (b - a) > 0.0;
}

lemma MulNonNeg(a: real, b: real)
  requires a >= 0.0
  requires b >= 0.0
  ensures a * b >= 0.0
{
  MulLeMonoLeft(a, 0.0, b);
  assert a * 0.0 == 0.0;
}

function Pow(x: real, e: nat): real
  requires x > 0.0
  ensures Pow(x, e) > 0.0
{
  if e == 0 then 1.0 else x * Pow(x, e - 1)
}

lemma PowSucc(x: real, e: nat)
  requires x > 0.0
  ensures Pow(x, e + 1) == x * Pow(x, e)
{
}

lemma PowGeOne(x: real, e: nat)
  requires x >= 1.0
  ensures Pow(x, e) >= 1.0
{
  if e == 0 {
  } else {
    PowGeOne(x, e - 1);
    assert Pow(x, e) == x * Pow(x, e - 1);
    assert x * Pow(x, e - 1) >= 1.0 * Pow(x, e - 1);
  }
}

lemma PowStrictMono(x: real, y: real, e: nat)
  requires 1.0 <= x < y
  requires e >= 1
  ensures Pow(x, e) < Pow(y, e)
{
  if e == 1 {
    assert Pow(x, 1) == x * Pow(x, 0) == x;
    assert Pow(y, 1) == y * Pow(y, 0) == y;
  } else {
    PowStrictMono(x, y, e - 1);
    PowGeOne(x, e - 1);
    PowGeOne(y, e - 1);
    var px := Pow(x, e - 1);
    var py := Pow(y, e - 1);
    assert px < py;
    assert py > 0.0;
    assert Pow(x, e) == x * px;
    assert Pow(y, e) == y * py;
    MulLtMonoLeft(x, px, py);
    assert x * px < x * py;
    MulLtMonoLeft(py, x, y);
    assert py * x < py * y;
    assert x * py == py * x;
    assert y * py == py * y;
    assert x * px < y * py;
  }
}

// ---------------------------------------------------------------------------
// 3. The Appendix J discount factor.
//
//    (b)(8) denominator for a payment j:   (1 + f_j * i) * (1 + i)^t_j
//
//    (b)(6) is what forces the SIMPLE-interest factor (1 + f*i) on the
//    fractional part: "The percentage rate of finance charge for a fraction
//    (less than 1) of a unit-period shall be equal to such fraction multiplied
//    by the percentage rate of finance charge per unit-period."  A compound
//    factor (1+i)^f would not be that fraction times the rate.
// ---------------------------------------------------------------------------

function Denom(fl: Flow, i: real): real
  requires i >= 0.0
  requires 0.0 <= fl.fr < 1.0
  ensures Denom(fl, i) >= 1.0
  ensures Denom(fl, i) > 0.0
{
  PowGeOneAux(1.0 + i, fl.q);
  (1.0 + fl.fr * i) * Pow(1.0 + i, fl.q)
}

// expression-position helper so Denom's postcondition is discharged
lemma PowGeOneAux(x: real, e: nat)
  requires x >= 1.0
  ensures Pow(x, e) >= 1.0
{
  PowGeOne(x, e);
}

function Disc(fl: Flow, i: real): real
  requires i >= 0.0
  requires 0.0 <= fl.fr < 1.0
  requires fl.amount >= 0.0
  ensures Disc(fl, i) >= 0.0
{
  fl.amount / Denom(fl, i)
}

// Present value of a list of flows: the left or right side of (b)(8).
function PV(s: seq<Flow>, i: real): real
  requires i >= 0.0
  requires ValidFlows(s)
  ensures PV(s, i) >= 0.0
{
  if |s| == 0 then 0.0 else Disc(s[0], i) + PV(s[1..], i)
}

// The Appendix J general equation as a residual: G(i) == 0 is (b)(8).
function G(adv: seq<Flow>, pay: seq<Flow>, i: real): real
  requires i >= 0.0
  requires ValidFlows(adv) && ValidFlows(pay)
{
  PV(pay, i) - PV(adv, i)
}

// (b)(1) + (b)(7): I = w * i * 100, the NOMINAL annual rate -- a multiplication,
// not a compounding.
function APR(i: real, w: real): real
  requires w >= 1.0
{
  w * i * 100.0
}

// ===========================================================================
// OBLIGATION 3 (stated first because O1/O2 use PV's shape):
//   ITERATION ORDER -- present value does not depend on the order in which the
//   advances/payments arrays are traversed.  (b)(8) is a sum over a set of
//   flows; the regulation names no ordering, so an implementation whose answer
//   depends on traversal order is computing something Appendix J did not
//   define.
// ===========================================================================

lemma ValidFlowsRemove(s: seq<Flow>, k: int)
  requires 0 <= k < |s|
  requires ValidFlows(s)
  ensures ValidFlows(s[..k] + s[k + 1..])
{
  var t := s[..k] + s[k + 1..];
  forall x | 0 <= x < |t| ensures ValidFlow(t[x]) {
    if x < k {
      assert t[x] == s[x];
    } else {
      assert t[x] == s[x + 1];
    }
  }
}

lemma PVRemoveAt(s: seq<Flow>, k: int, i: real)
  requires i >= 0.0
  requires ValidFlows(s)
  requires 0 <= k < |s|
  ensures ValidFlows(s[..k] + s[k + 1..])
  ensures PV(s, i) == Disc(s[k], i) + PV(s[..k] + s[k + 1..], i)
{
  ValidFlowsRemove(s, k);
  if k == 0 {
    assert s[..0] + s[1..] == s[1..];
  } else {
    var tail := s[1..];
    assert ValidFlows(tail);
    PVRemoveAt(tail, k - 1, i);
    assert tail[k - 1] == s[k];
    assert tail[..k - 1] + tail[k..] == s[1..k] + s[k + 1..];
    assert s[..k] + s[k + 1..] == [s[0]] + (s[1..k] + s[k + 1..]);
    assert (s[..k] + s[k + 1..])[1..] == s[1..k] + s[k + 1..];
    assert (s[..k] + s[k + 1..])[0] == s[0];
  }
}

lemma MultisetCancel(a: multiset<Flow>, b: multiset<Flow>, x: Flow)
  requires a + multiset{x} == b + multiset{x}
  ensures a == b
{
  forall y ensures a[y] == b[y] {
    assert (a + multiset{x})[y] == (b + multiset{x})[y];
  }
}

lemma MultisetIndexOf(s: seq<Flow>, x: Flow)
  requires x in multiset(s)
  ensures exists k :: 0 <= k < |s| && s[k] == x
{
  assert x in s;
}

// O3.  The headline order-invariance theorem.
lemma {:vcs_split_on_every_assert} PVPermutationInvariant(s: seq<Flow>, t: seq<Flow>, i: real)
  requires i >= 0.0
  requires ValidFlows(s) && ValidFlows(t)
  requires multiset(s) == multiset(t)
  ensures PV(s, i) == PV(t, i)
{
  if |s| == 0 {
    assert multiset(t) == multiset{};
    assert |multiset(t)| == |t|;
    assert |t| == 0;
    assert t == [];
  } else {
    assert s[0] in multiset(s);
    assert s[0] in multiset(t);
    MultisetIndexOf(t, s[0]);
    var k :| 0 <= k < |t| && t[k] == s[0];
    PVRemoveAt(t, k, i);
    var t' := t[..k] + t[k + 1..];
    assert multiset(t) == multiset(t') + multiset{t[k]} by {
      assert t == t[..k] + [t[k]] + t[k + 1..];
    }
    assert multiset(s) == multiset(s[1..]) + multiset{s[0]} by {
      assert s == [s[0]] + s[1..];
    }
    assert t[k] == s[0];
    assert multiset(s[1..]) + multiset{s[0]} == multiset(t') + multiset{s[0]};
    MultisetCancel(multiset(s[1..]), multiset(t'), s[0]);
    assert multiset(s[1..]) == multiset(t');
    PVPermutationInvariant(s[1..], t', i);
    assert PV(s, i) == Disc(s[0], i) + PV(s[1..], i);
    assert PV(t, i) == Disc(t[k], i) + PV(t', i);
  }
}

// Corollary in the shape an implementer cares about: reversing the array cannot
// change the present value.
lemma PVReverseInvariant(s: seq<Flow>, i: real)
  requires i >= 0.0
  requires ValidFlows(s)
  ensures var r := seq(|s|, x requires 0 <= x < |s| => s[|s| - 1 - x]);
          ValidFlows(r) && PV(s, i) == PV(r, i)
{
  var r := seq(|s|, x requires 0 <= x < |s| => s[|s| - 1 - x]);
  assert ValidFlows(r);
  assert multiset(s) == multiset(r) by {
    ReverseSameMultiset(s, r);
  }
  PVPermutationInvariant(s, r, i);
}

lemma ReverseSameMultiset(s: seq<Flow>, r: seq<Flow>)
  requires |r| == |s|
  requires forall x :: 0 <= x < |s| ==> r[x] == s[|s| - 1 - x]
  ensures multiset(s) == multiset(r)
{
  if |s| == 0 {
    assert s == [] && r == [];
  } else {
    var s' := s[..|s| - 1];
    var r' := r[1..];
    assert |r'| == |s'|;
    forall x | 0 <= x < |s'| ensures r'[x] == s'[|s'| - 1 - x] {
      assert r'[x] == r[x + 1] == s[|s| - 2 - x];
    }
    ReverseSameMultiset(s', r');
    assert s == s' + [s[|s| - 1]];
    assert r == [r[0]] + r';
    assert r[0] == s[|s| - 1];
  }
}

// ===========================================================================
// OBLIGATION 1: CONVERGENCE.
//
// Strict monotonicity of G gives uniqueness of any root; bisection on a
// sign-changing bracket then halves the bracket every step, so after N steps
// the rate is pinned to a bracket of width (hi0-lo0)/2^N.  Newton-Raphson --
// what the shipped kernel uses -- has no such unconditional guarantee; nothing
// in Appendix J requires Newton, and (b)(9)(i) in fact illustrates linear
// interpolation.
// ===========================================================================

lemma DivAntitone(a: real, d1: real, d2: real)
  requires a > 0.0
  requires 0.0 < d1 < d2
  ensures a / d2 < a / d1
{
  var x := a / d1;
  var y := a / d2;
  assert x * d1 == a;
  assert y * d2 == a;
  assert x > 0.0;
  assert y > 0.0;
  if y >= x {
    assert y * d2 >= x * d2;
    assert x * d2 > x * d1;
    assert y * d2 > x * d1;
    assert false;
  }
}

lemma DivAntitoneWeak(a: real, d1: real, d2: real)
  requires a >= 0.0
  requires 0.0 < d1 <= d2
  ensures a / d2 <= a / d1
{
  if a > 0.0 && d1 < d2 {
    DivAntitone(a, d1, d2);
  } else if d1 == d2 {
  } else {
    assert a == 0.0;
    assert a / d2 == 0.0 && a / d1 == 0.0;
  }
}

lemma DenomMono(fl: Flow, i1: real, i2: real)
  requires ValidFlow(fl)
  requires 0.0 <= i1 <= i2
  ensures Denom(fl, i1) <= Denom(fl, i2)
{
  PowGeOne(1.0 + i1, fl.q);
  PowGeOne(1.0 + i2, fl.q);
  if fl.q >= 1 && i1 < i2 {
    PowStrictMono(1.0 + i1, 1.0 + i2, fl.q);
  } else if fl.q == 0 {
    assert Pow(1.0 + i1, 0) == 1.0 == Pow(1.0 + i2, 0);
  }
  var p1 := Pow(1.0 + i1, fl.q);
  var p2 := Pow(1.0 + i2, fl.q);
  assert p1 <= p2 && p1 > 0.0 && p2 > 0.0;
  MulLeMonoLeft(fl.fr, i1, i2);
  MulNonNeg(fl.fr, i1);
  var c1 := 1.0 + fl.fr * i1;
  var c2 := 1.0 + fl.fr * i2;
  assert c1 >= 1.0 && c1 <= c2;
  assert Denom(fl, i1) == c1 * p1;
  assert Denom(fl, i2) == c2 * p2;
  MulLeMonoLeft(c1, p1, p2);
  assert c1 * p1 <= c1 * p2;
  MulLeMonoLeft(p2, c1, c2);
  assert p2 * c1 <= p2 * c2;
  assert c1 * p2 == p2 * c1;
  assert c2 * p2 == p2 * c2;
  assert c1 * p1 <= c2 * p2;
}

lemma DenomStrictMono(fl: Flow, i1: real, i2: real)
  requires ValidFlow(fl)
  requires 0.0 <= i1 < i2
  requires fl.q >= 1 || fl.fr > 0.0
  ensures Denom(fl, i1) < Denom(fl, i2)
{
  PowGeOne(1.0 + i1, fl.q);
  PowGeOne(1.0 + i2, fl.q);
  var p1 := Pow(1.0 + i1, fl.q);
  var p2 := Pow(1.0 + i2, fl.q);
  MulLeMonoLeft(fl.fr, i1, i2);
  MulNonNeg(fl.fr, i1);
  var c1 := 1.0 + fl.fr * i1;
  var c2 := 1.0 + fl.fr * i2;
  assert c1 >= 1.0 && c1 <= c2 && p1 >= 1.0 && p2 >= 1.0;
  assert Denom(fl, i1) == c1 * p1;
  assert Denom(fl, i2) == c2 * p2;
  if fl.q >= 1 {
    PowStrictMono(1.0 + i1, 1.0 + i2, fl.q);
    assert p1 < p2;
    MulLtMonoLeft(c1, p1, p2);
    assert c1 * p1 < c1 * p2;
    MulLeMonoLeft(p2, c1, c2);
    assert p2 * c1 <= p2 * c2;
    assert c1 * p2 == p2 * c1;
    assert c2 * p2 == p2 * c2;
    assert c1 * p1 < c2 * p2;
  } else {
    assert fl.q == 0;
    assert fl.fr > 0.0;
    assert p1 == 1.0 && p2 == 1.0;
    MulLtMonoLeft(fl.fr, i1, i2);
    assert c1 < c2;
    assert c1 * p1 == c1 && c2 * p2 == c2;
  }
}

lemma DiscAntitone(fl: Flow, i1: real, i2: real)
  requires ValidFlow(fl)
  requires 0.0 <= i1 <= i2
  ensures Disc(fl, i2) <= Disc(fl, i1)
{
  DenomMono(fl, i1, i2);
  DivAntitoneWeak(fl.amount, Denom(fl, i1), Denom(fl, i2));
}

lemma DiscStrictAntitone(fl: Flow, i1: real, i2: real)
  requires ValidFlow(fl)
  requires 0.0 <= i1 < i2
  requires fl.amount > 0.0
  requires fl.q >= 1 || fl.fr > 0.0
  ensures Disc(fl, i2) < Disc(fl, i1)
{
  DenomStrictMono(fl, i1, i2);
  DivAntitone(fl.amount, Denom(fl, i1), Denom(fl, i2));
}

lemma PVAntitone(s: seq<Flow>, i1: real, i2: real)
  requires ValidFlows(s)
  requires 0.0 <= i1 <= i2
  ensures PV(s, i2) <= PV(s, i1)
{
  if |s| == 0 {
  } else {
    DiscAntitone(s[0], i1, i2);
    PVAntitone(s[1..], i1, i2);
  }
}

ghost predicate HasRateBearingPayment(s: seq<Flow>) {
  exists k :: 0 <= k < |s| && s[k].amount > 0.0 && (s[k].q >= 1 || s[k].fr > 0.0)
}

lemma PVStrictAntitone(s: seq<Flow>, i1: real, i2: real)
  requires ValidFlows(s)
  requires 0.0 <= i1 < i2
  requires HasRateBearingPayment(s)
  ensures PV(s, i2) < PV(s, i1)
{
  var k :| 0 <= k < |s| && s[k].amount > 0.0 && (s[k].q >= 1 || s[k].fr > 0.0);
  if k == 0 {
    DiscStrictAntitone(s[0], i1, i2);
    PVAntitone(s[1..], i1, i2);
  } else {
    DiscAntitone(s[0], i1, i2);
    assert HasRateBearingPayment(s[1..]) by {
      assert s[1..][k - 1] == s[k];
    }
    PVStrictAntitone(s[1..], i1, i2);
  }
}

// Advances at the origin do not move with i -- (b)(8) with q=0 and e=0 gives a
// denominator of exactly 1.
lemma PVAtOriginConstant(s: seq<Flow>, i1: real, i2: real)
  requires ValidFlows(s) && AllAtOrigin(s)
  requires i1 >= 0.0 && i2 >= 0.0
  ensures PV(s, i1) == PV(s, i2)
{
  if |s| == 0 {
  } else {
    assert Denom(s[0], i1) == 1.0;
    assert Denom(s[0], i2) == 1.0;
    assert Disc(s[0], i1) == s[0].amount / 1.0 == s[0].amount;
    assert Disc(s[0], i2) == s[0].amount / 1.0 == s[0].amount;
    PVAtOriginConstant(s[1..], i1, i2);
  }
}

// O1(a).  G is strictly decreasing, hence has at most one root: the rate the
// regulation speaks of is unique when it exists.
lemma GStrictAntitone(adv: seq<Flow>, pay: seq<Flow>, i1: real, i2: real)
  requires ValidFlows(adv) && ValidFlows(pay)
  requires AllAtOrigin(adv)
  requires HasRateBearingPayment(pay)
  requires 0.0 <= i1 < i2
  ensures G(adv, pay, i2) < G(adv, pay, i1)
{
  PVStrictAntitone(pay, i1, i2);
  PVAtOriginConstant(adv, i1, i2);
}

lemma GRootUnique(adv: seq<Flow>, pay: seq<Flow>, r1: real, r2: real)
  requires ValidFlows(adv) && ValidFlows(pay)
  requires AllAtOrigin(adv)
  requires HasRateBearingPayment(pay)
  requires r1 >= 0.0 && r2 >= 0.0
  requires G(adv, pay, r1) == 0.0 && G(adv, pay, r2) == 0.0
  ensures r1 == r2
{
  if r1 < r2 {
    GStrictAntitone(adv, pay, r1, r2);
  } else if r2 < r1 {
    GStrictAntitone(adv, pay, r2, r1);
  }
}

// O1(b).  Bisection: terminates, keeps the sign change, halves the width.
method Bisect(adv: seq<Flow>, pay: seq<Flow>, lo0: real, hi0: real, steps: nat)
    returns (lo: real, hi: real)
  requires ValidFlows(adv) && ValidFlows(pay)
  requires 0.0 <= lo0 < hi0
  requires G(adv, pay, lo0) >= 0.0
  requires G(adv, pay, hi0) <= 0.0
  ensures lo0 <= lo < hi <= hi0
  ensures G(adv, pay, lo) >= 0.0
  ensures G(adv, pay, hi) <= 0.0
  ensures hi - lo == (hi0 - lo0) / Pow(2.0, steps)
{
  lo := lo0;
  hi := hi0;
  var k := 0;
  while k < steps
    invariant 0 <= k <= steps
    invariant lo0 <= lo < hi <= hi0
    invariant G(adv, pay, lo) >= 0.0
    invariant G(adv, pay, hi) <= 0.0
    invariant hi - lo == (hi0 - lo0) / Pow(2.0, k)
    decreases steps - k
  {
    var mid := (lo + hi) / 2.0;
    assert lo < mid < hi;
    var gmid := G(adv, pay, mid);
    ghost var oldLo := lo;
    ghost var oldHi := hi;
    if gmid >= 0.0 {
      lo := mid;
    } else {
      hi := mid;
    }
    assert hi - lo == (oldHi - oldLo) / 2.0;
    PowSucc(2.0, k);
    assert Pow(2.0, k + 1) == 2.0 * Pow(2.0, k);
    HalfDiv(hi0 - lo0, Pow(2.0, k));
    k := k + 1;
  }
}

lemma HalfDiv(a: real, b: real)
  requires b > 0.0
  ensures (a / b) / 2.0 == a / (2.0 * b)
{
  var x := a / b;
  assert x * b == a;
  var y := a / (2.0 * b);
  assert y * (2.0 * b) == a;
  assert (y * 2.0) * b == a;
  assert x * b == (y * 2.0) * b;
}

// ===========================================================================
// OBLIGATION 2: ERROR BOUND.
//
// The bracket bounds the APR error directly.  Combined with 1026.22(a)(2)'s
// 1/8 of 1 percentage point, this is the statement that actually decides
// whether a disclosed rate is accurate.
// ===========================================================================

// Any root of the Appendix J equation lies inside the returned bracket.
lemma RootInBracket(adv: seq<Flow>, pay: seq<Flow>, lo: real, hi: real, r: real)
  requires ValidFlows(adv) && ValidFlows(pay)
  requires AllAtOrigin(adv)
  requires HasRateBearingPayment(pay)
  requires 0.0 <= lo < hi
  requires G(adv, pay, lo) >= 0.0
  requires G(adv, pay, hi) <= 0.0
  requires r >= 0.0 && G(adv, pay, r) == 0.0
  ensures lo <= r <= hi
{
  if r < lo {
    GStrictAntitone(adv, pay, r, lo);   // G(lo) < G(r) == 0, contradicts G(lo) >= 0
  }
  if r > hi {
    GStrictAntitone(adv, pay, hi, r);   // 0 == G(r) < G(hi) <= 0
  }
}

// O2.  Reported rate = bracket midpoint; error at most half the bracket width,
// and the APR error is that scaled by w * 100 -- (b)(1)'s annualisation.
lemma AprErrorBound(adv: seq<Flow>, pay: seq<Flow>, lo: real, hi: real, r: real, w: real)
  requires ValidFlows(adv) && ValidFlows(pay)
  requires AllAtOrigin(adv)
  requires HasRateBearingPayment(pay)
  requires 0.0 <= lo < hi
  requires G(adv, pay, lo) >= 0.0
  requires G(adv, pay, hi) <= 0.0
  requires r >= 0.0 && G(adv, pay, r) == 0.0
  requires w >= 1.0
  ensures -((hi - lo) / 2.0) <= (lo + hi) / 2.0 - r <= (hi - lo) / 2.0
  ensures -(w * 100.0 * (hi - lo) / 2.0) <= APR((lo + hi) / 2.0, w) - APR(r, w) <= w * 100.0 * (hi - lo) / 2.0
{
  RootInBracket(adv, pay, lo, hi, r);
  var mid := (lo + hi) / 2.0;
  assert APR(mid, w) - APR(r, w) == w * 100.0 * (mid - r);
}

// The 1026.22(a)(2) instance: monthly transaction, unit bracket, 20 halvings.
// w*100*(hi-lo)/2 = 12*100*(1/2^20)/2 = 600/1048576 < 0.125.
lemma RegulationZToleranceMet_Monthly()
  ensures 12.0 * 100.0 * (1.0 / Pow(2.0, 20)) / 2.0 < 0.125
{
  PowTwoTwenty();
}

lemma PowTwoTwenty()
  ensures Pow(2.0, 20) == 1048576.0
{
  // Twenty explicit doublings; the solver will not unfold a recursive function
  // twenty deep on its own.
  PowSucc(2.0, 0);  PowSucc(2.0, 1);  PowSucc(2.0, 2);  PowSucc(2.0, 3);
  PowSucc(2.0, 4);  PowSucc(2.0, 5);  PowSucc(2.0, 6);  PowSucc(2.0, 7);
  PowSucc(2.0, 8);  PowSucc(2.0, 9);  PowSucc(2.0, 10); PowSucc(2.0, 11);
  PowSucc(2.0, 12); PowSucc(2.0, 13); PowSucc(2.0, 14); PowSucc(2.0, 15);
  PowSucc(2.0, 16); PowSucc(2.0, 17); PowSucc(2.0, 18); PowSucc(2.0, 19);
}

// ===========================================================================
// OBLIGATION 4: IEEE-754 DOUBLE ROUNDING-ERROR BOUND.
//
// O1-O3 above are proved over Dafny's `real` -- the exact rationals. The
// shipped kernel computes in IEEE-754 binary64. Until now the bridge between
// the two was PURELY EMPIRICAL (max observed
// divergence 0.000048pp). This section replaces that bridge with a PROVED
// one: a generic, reusable rounding-error-accumulation lemma, instantiated
// against a structural (cited, conservative) operation count for the
// shipped kernel's PV/APR computation, composed with the O2 bracket-width
// bound and the 1026.22(a)(2) tolerance into one named margin theorem.
//
// THIS AUGMENTS THE DIFFERENTIAL TEST. IT DOES NOT REPLACE IT.
// This section proves a POINTWISE evaluation-error bound: at a FIXED rate i,
// how far the float-computed residual/APR can drift from the exact-real one
// as a result of ROUNDING alone. It does NOT model the bisection loop's
// CONTROL FLOW -- i.e. it says nothing about whether a rounding-perturbed
// comparison could flip which branch (lo := mid vs hi := mid) the shipped
// solver takes near a near-degenerate root. That is exactly the territory
// of a vanishing-derivative early exit and remains covered
// only by the differential test, never by this lemma. Likewise, this proof
// assumes the float computation implements the SAME function as the Dafny
// model (per-flow discount, simple-interest fraction, permutation-invariant
// sum); whether the shipped bytes actually do is the port gap O1-O3 already
// name, closed empirically by the differential test, not by this section.
//
// MODEL (a standard numerical-analysis reference, 3rd ed.,
// Thm 2.2 / the standard `fl` model): IEEE 754-2008 mandates correctly-
// rounded +, -, *, / , so every elementary floating-point operation
// satisfies
//     fl(x op y) = (x op y) * (1 + delta),   |delta| <= u
// where u = 2^-53 is the double unit roundoff, PROVIDED no overflow or
// underflow occurs. This is a hardware/standard guarantee, not a fact about
// Dafny's `real` -- it is ASSERTED as an axiom below (site-indexed, so a
// chain of k operations gets k INDEPENDENT perturbations, never one delta
// reused), exactly as O1-O3 are proved FROM axioms about `real` arithmetic
// that Dafny itself supplies. `FRel`/`FRelBound` are that axiom.
// ===========================================================================

const U: real := 1.0 / 9007199254740992.0   // 2^-53, IEEE-754 binary64 unit roundoff

// Per-operation relative perturbation, indexed by an arbitrary "site" so a
// chain of k chained operations can carry k independent error terms.
ghost function FRel(site: nat): real

lemma {:axiom} FRelBound(site: nat)
  ensures -U <= FRel(site) <= U

// A "both-sides-bounded, both-sides-nonnegative-lower" product bound, reused
// below the way DenomMono/DenomStrictMono reuse MulLeMonoLeft: two monotone
// steps rather than trusting Z3 with a general nonlinear product.
lemma ProdBothBounded(a: real, b: real, loA: real, hiA: real, loB: real, hiB: real)
  requires 0.0 <= loA <= a <= hiA
  requires 0.0 <= loB <= b <= hiB
  ensures loA * loB <= a * b <= hiA * hiB
{
  MulLeMonoLeft(b, a, hiA);     // b*a <= b*hiA
  MulLeMonoLeft(hiA, b, hiB);   // hiA*b <= hiA*hiB
  assert a * b == b * a;
  assert hiA * b == b * hiA;
  MulLeMonoLeft(loA, loB, b);   // loA*loB <= loA*b
  MulLeMonoLeft(b, loA, a);     // b*loA <= b*a
  assert loA * b == b * loA;
}

// a>=0, b<=0 ==> a*b<=0 -- the one sign lemma the induction below needs.
lemma MulNonPos(a: real, b: real)
  requires a >= 0.0
  requires b <= 0.0
  ensures a * b <= 0.0
{
  MulLeMonoLeft(a, b, 0.0);
}

// |d| <= U, cp >= 0  ==>  -U*cp <= d*cp <= U*cp.  Isolated into its own lemma
// (rather than inlined asserts) -- verified in a smaller local context.
lemma BoundedPerturbTimesNonneg(d: real, cp: real)
  requires -U <= d <= U
  requires cp >= 0.0
  ensures -U * cp <= d * cp <= U * cp
{
  MulLeMonoLeft(cp, d, U);
  MulLeMonoLeft(cp, -U, d);
  assert cp * d <= cp * U;
  assert cp * (-U) <= cp * d;
  assert d * cp == cp * d;
  assert cp * U == U * cp;
  assert cp * (-U) == -U * cp;
}

// ChainProd(k) = product of k independent (1 + delta_site) factors -- the
// exact quantity the composition of k rounded operations perturbs an exact
// value by (V_float = V_exact * ChainProd(k), for the k sites the chain
// touches). Bounded between the all-low and all-high extremes at every k.
ghost function ChainProd(k: nat): real
  ensures ChainProd(k) > 0.0
  ensures Pow(1.0 - U, k) <= ChainProd(k) <= Pow(1.0 + U, k)
{
  if k == 0 then 1.0
  else
    FRelBound(k - 1);
    PowSucc(1.0 - U, k - 1);
    PowSucc(1.0 + U, k - 1);
    ProdBothBounded(1.0 + FRel(k - 1), ChainProd(k - 1),
                     1.0 - U, 1.0 + U, Pow(1.0 - U, k - 1), Pow(1.0 + U, k - 1));
    assert Pow(1.0 - U, k) == (1.0 - U) * Pow(1.0 - U, k - 1);
    assert Pow(1.0 + U, k) == (1.0 + U) * Pow(1.0 + U, k - 1);
    assert (1.0 - U) * Pow(1.0 - U, k - 1)
        <= (1.0 + FRel(k - 1)) * ChainProd(k - 1)
        <= (1.0 + U) * Pow(1.0 + U, k - 1);
    (1.0 + FRel(k - 1)) * ChainProd(k - 1)
}

// The headline accumulation bound: after k chained roundings (kU <= 1/2, true
// for any realistic op count -- U is ~1.1e-16), the compounded relative error
// is bounded LINEARLY by 2*k*U. (This is a deliberately loose constant next
// to the tight gamma_k = kU/(1-kU) -- U's literal-constant status keeps
// every step below linear arithmetic in the induction variable, at the cost
// of a factor of ~2; the looseness is irrelevant at realistic k, see the
// numeric corollary below.)
lemma {:induction false} ChainProdBound(k: nat)
  requires (k as real) * U <= 0.5
  ensures 1.0 - 2.0 * (k as real) * U <= ChainProd(k) <= 1.0 + 2.0 * (k as real) * U
  decreases k
{
  if k == 0 {
  } else {
    var km1 := (k - 1) as real;
    var kk := k as real;
    assert kk == km1 + 1.0;
    assert 0.0 <= km1 <= kk;
    assert km1 * U <= kk * U <= 0.5;
    ChainProdBound(k - 1);
    // IH: 1 - 2*km1*U <= ChainProd(k-1) <= 1 + 2*km1*U
    FRelBound(k - 1);
    // -U <= FRel(k-1) <= U
    var cp := ChainProd(k - 1);
    assert cp > 0.0;
    var d := FRel(k - 1);
    assert -U <= d <= U;

    var loBound := U * (1.0 - 2.0 * km1 * U);
    var hiBound := U * (1.0 + 2.0 * km1 * U);
    MulLeMonoLeft(U, cp, 1.0 + 2.0 * km1 * U);      // U*cp <= hiBound
    MulLeMonoLeft(U, 1.0 - 2.0 * km1 * U, cp);      // loBound <= U*cp
    assert loBound <= U * cp;
    assert U * cp <= hiBound;

    // U*U is a concrete literal (U is a const), so hiBound/loBound are
    // LINEAR in km1 once expanded -- no symbolic nonlinear term survives.
    assert hiBound == U + 2.0 * km1 * (U * U);
    assert loBound == U - 2.0 * km1 * (U * U);
    assert 2.0 * km1 * (U * U) <= U;     // km1*U <= 0.5  ==>  2*km1*U*U <= U
    assert hiBound <= U + U;
    assert -(U + U) <= loBound;

    BoundedPerturbTimesNonneg(d, cp);
    assert -U * cp <= d * cp;
    assert d * cp <= U * cp;
    assert -(U + U) <= d * cp;
    assert d * cp <= U + U;

    assert ChainProd(k) == (1.0 + d) * cp;   // unfolds the else-branch
    assert ChainProd(k) == cp + d * cp;
    assert ChainProd(k) <= cp + (U + U);
    assert ChainProd(k) >= cp - (U + U);
    assert ChainProd(k) <= (1.0 + 2.0 * km1 * U) + 2.0 * U;
    assert ChainProd(k) >= (1.0 - 2.0 * km1 * U) - 2.0 * U;
    assert 2.0 * km1 * U + 2.0 * U == 2.0 * kk * U;
  }
}

// Turn a bounded relative-error chain into an ABSOLUTE bound on any quantity
// of known sign and magnitude cap: if 0 <= V <= cap, then V*ChainProd(k) --
// V perturbed by the k-operation rounding chain -- lands within cap*2*k*U
// of V, regardless of V's exact value (the cap is what the kernel's
// APR/PV magnitude range supplies below).
lemma RelErrorToAbsBound(V: real, cap: real, k: nat)
  requires 0.0 <= V <= cap
  requires (k as real) * U <= 0.5
  ensures -(cap * 2.0 * (k as real) * U) <= V * ChainProd(k) - V <= cap * 2.0 * (k as real) * U
{
  ChainProdBound(k);
  var B := 2.0 * (k as real) * U;
  assert B >= 0.0;
  assert 1.0 - B <= ChainProd(k) <= 1.0 + B;
  var e := ChainProd(k) - 1.0;
  assert -B <= e <= B;
  assert V * ChainProd(k) - V == V * e;
  MulLeMonoLeft(V, e, B);         // V*e <= V*B
  MulLeMonoLeft(B, V, cap);       // B*V <= B*cap
  assert V * e <= V * B;
  assert V * B == B * V;
  assert B * V <= B * cap;
  assert B * cap == cap * B;
  assert V * e <= cap * B;
  MulLeMonoLeft(V, -B, e);        // V*(-B) <= V*e
  assert V * (-B) <= V * e;
  assert V * (-B) == -(V * B);
  assert -(V * B) <= V * e;
  assert V * B <= cap * B;        // reuse the chain above
  assert -(cap * B) <= -(V * B);
  assert cap * B == cap * 2.0 * (k as real) * U;
}

// ---------------------------------------------------------------------------
// Structural (conservative, cited) operation count for the shipped kernel's
// evaluation of G(i)/APR(i) at one fixed rate i, for the shorthand-schedule
// shape buildStandardSchedule() builds -- one advance at the origin plus n
// regular payments sharing an odd-days fraction. Counted from
// the shipped kernel source (read for
// this op-count ONLY; the stated properties
// above this line was written from Appendix J, never the kernel):
//   powInt(base, e)   -- exponentiation by squaring: <= 2*e multiplications.
//                         (Genuinely O(log2 e); 2*e is a deliberately loose
//                         linear over-approximation, chosen so this count
//                         needs no log2 in Dafny. See KernelOpCount comment.)
//   pvFlow            -- 1 mult (frac*i) + 1 add (+1.0) + 1 div, plus its
//                         powInt call                       = 2*full + 3
//   pvSum(flows)      -- n calls to pvFlow + (n-1) additions
//   residual          -- 1 subtraction (payments leg minus advances leg)
//   APR scaling       -- i*ppy*100                           = 2 mults
// The advance leg is exactly 1 flow at full=0 (buildStandardSchedule),
// contributing a flat 3 ops; maxFull bounds every payment's full-period
// count.
// ---------------------------------------------------------------------------
function KernelOpCount(n: nat, maxFull: nat): nat
{
  n * (2 * maxFull + 3) + n + 3 + 1 + 2
}

// Generous ceiling on the reported APR magnitude this bound is stated for --
// ~50x the kernel's own APR_EXCEEDS_40_PCT_VERIFY review flag, chosen so the
// margin holds far outside the kernel's normal operating range, not because
// the kernel is expected to approach it.
const APR_CAP_PP: real := 2000.0

// ⭐ THE COMPOSED THEOREM. Representative worst-case shape: 480 payments,
// 480 full periods (a long-horizon boundary case),
// monthly unit-period (w=12), 20 bisection halvings (the same instance
// RegulationZToleranceMet_Monthly already proves clears 1026.22(a)(2) on
// the exact-real bracket alone). Composes that bracket-width term with the
// float rounding term via the triangle inequality: the two are independent
// error sources over the same reported quantity, so their sum bounds the
// total.
lemma DeployedKernelToleranceMet_Representative(V: real)
  requires 0.0 <= V <= APR_CAP_PP
  ensures
    var K := KernelOpCount(480, 480);
    -(APR_CAP_PP * 2.0 * (K as real) * U) <= V * ChainProd(K) - V <= APR_CAP_PP * 2.0 * (K as real) * U
  ensures
    var K := KernelOpCount(480, 480);
    12.0 * 100.0 * (1.0 / Pow(2.0, 20)) / 2.0 + APR_CAP_PP * 2.0 * (K as real) * U < 0.125
{
  var K := KernelOpCount(480, 480);
  assert K == 462726;
  assert (K as real) * U <= 0.5;
  RelErrorToAbsBound(V, APR_CAP_PP, K);
  RegulationZToleranceMet_Monthly();
  PowTwoTwenty();
  assert APR_CAP_PP * 2.0 * (K as real) * U < 0.1245;
  assert 12.0 * 100.0 * (1.0 / Pow(2.0, 20)) / 2.0 < 0.0006;
}

// ===========================================================================
// EXECUTABLE LAYER -- compiled to JavaScript for the differential test.
//
// Everything crosses the CLI boundary as integers so that no decimal parsing
// is involved and every quantity inside the model is an exact rational:
//   amounts in cents, fractions as num/den, the bracket in 1/den units.
// ===========================================================================

function ParseNatFrom(s: string, k: nat, acc: nat): nat
  decreases |s| - k
{
  if k >= |s| then acc
  else if '0' <= s[k] <= '9' then ParseNatFrom(s, k + 1, acc * 10 + (s[k] as int - '0' as int) as nat)
  else acc
}

function ParseNat(s: string): nat { ParseNatFrom(s, 0, 0) }

// Build the payment leg of a regular schedule: n payments of `amt`, the jth at
// t_j = t0 + (j-1) full unit-periods and a shared fraction f = frNum/frDen.
// This is exactly the Appendix J (c)(1) special-form transaction -- single
// advance, regular payments, with or without an odd first period -- whose
// closed form the regulation gives as
//     A = [ 1 / ((1+f*i)(1+i)^t) ] * ( P * a''_n )
// with a'' the annuity-due of (b)(7).  Expanding a''_n places payment j at
// t + (j-1) full unit-periods, all sharing the one fraction f.
function RegularPayments(amt: real, n: nat, t0: nat, frNum: nat, frDen: nat): seq<Flow>
  requires frDen >= 1
  requires 0 <= frNum < frDen
  requires amt >= 0.0
  ensures |RegularPayments(amt, n, t0, frNum, frDen)| == n
  ensures ValidFlows(RegularPayments(amt, n, t0, frNum, frDen))
{
  seq(n, j requires 0 <= j < n => Flow(amt, t0 + j, (frNum as real) / (frDen as real)))
}

method {:main} Main(args: seq<string>) {
  // argv: prog advCents payCents n t0 frNum frDen w steps
  if |args| < 9 {
    print "USAGE advCents payCents n t0 frNum frDen w steps\n";
    return;
  }
  var advCents := ParseNat(args[1]);
  var payCents := ParseNat(args[2]);
  var n := ParseNat(args[3]);
  var t0 := ParseNat(args[4]);
  var frNum := ParseNat(args[5]);
  var frDen := ParseNat(args[6]);
  var w := ParseNat(args[7]);
  var steps := ParseNat(args[8]);

  if frDen == 0 || frNum >= frDen || n == 0 || w == 0 {
    print "BADARGS\n";
    return;
  }

  var advAmt := (advCents as real) / 100.0;
  var payAmt := (payCents as real) / 100.0;
  var adv := [Flow(advAmt, 0, 0.0)];
  var pay := RegularPayments(payAmt, n, t0, frNum, frDen);

  assert ValidFlows(adv);
  assert ValidFlows(pay);

  // Bracket [0, 1] on the periodic rate.  G(0) = sum(P) - A, G(1) is deeply
  // discounted.  Both are checked at runtime; if the sign change is absent the
  // program reports NOBRACKET rather than a rate (POST-5).
  var g0 := G(adv, pay, 0.0);
  var g1 := G(adv, pay, 1.0);
  if !(g0 >= 0.0 && g1 <= 0.0) {
    print "NOBRACKET\n";
    return;
  }

  var lo, hi := Bisect(adv, pay, 0.0, 1.0, steps);
  var mid := (lo + hi) / 2.0;

  // APR in micro-percentage-points, floored/ceiled from the exact bracket so
  // the harness never sees a rounded intermediate.
  var aprLo := APR(lo, w as real) * 1000000.0;
  var aprHi := APR(hi, w as real) * 1000000.0;
  var aprMid := APR(mid, w as real) * 1000000.0;

  print "APR_MICRO_LO ", aprLo.Floor, "\n";
  print "APR_MICRO_HI ", aprHi.Floor + 1, "\n";
  print "APR_MICRO_MID ", aprMid.Floor, "\n";
}
