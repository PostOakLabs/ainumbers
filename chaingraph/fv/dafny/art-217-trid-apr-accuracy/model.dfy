// Target: art-217-trid-apr-accuracy
// Exact-rational twin of kernel.mjs compute(). Percentages are `real`, no
// floats. Round4 is the exact round-half-up rule from TASK.md and is
// transparent because it occurs in public postconditions.

function abs(x: real): real
{
  if x >= 0.0 then x else -x
}

function Round4(v: real): real
{
  ((v * 10000.0 + 0.5).Floor as real) / 10000.0
}

function isViolation(v: Verdict): bool
{
  v == OVERSTATED_VIOLATION || v == UNDERSTATED_VIOLATION
}

datatype Verdict = ACCURATE | ACCURATE_OVERSTATED_OK | OVERSTATED_VIOLATION | UNDERSTATED_VIOLATION

datatype Out = Out(verdict: Verdict, disclosed_r: real, actual_r: real,
                   difference: real, abs_difference: real, tolerance: real,
                   within_tolerance: bool, irregular: bool, headroom: real)

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma Round4Nonneg(x: real)
  requires x >= 0.0
  ensures Round4(x) >= 0.0
{
  assert (x * 10000.0 + 0.5).Floor >= 0;
}

// Round4 is the identity on multiples of 1/10000.
lemma Round4OfIntOver10000(k: int)
  ensures Round4((k as real) / 10000.0) == (k as real) / 10000.0
{
  assert (((k as real) / 10000.0) * 10000.0 + 0.5).Floor == k;
}

// The kernel's 1e-6 margin cannot change a comparison of two hundredths of a
// basis point (two multiples of 1/10000).
lemma MarginIrrelevant(k: int, m: int)
  ensures ((k as real) / 10000.0 <= (m as real) / 10000.0 + 1.0 / 1000000.0) ==
          ((k as real) / 10000.0 <= (m as real) / 10000.0)
{
  if k <= m {
    assert (k as real) / 10000.0 <= (m as real) / 10000.0;
  } else {
    assert k >= m + 1;
    assert (m as real) / 10000.0 + 1.0 / 1000000.0 < (k as real) / 10000.0;
  }
}

lemma AbsNonneg(x: real)
  ensures abs(x) >= 0.0
{
}

lemma AbsEqZero(x: real)
  ensures abs(x) == 0.0 <==> x == 0.0
{
}

method TwinCompute(disclosed: real, actual: real, num_advances: real,
                   irr_periods: bool, irr_amounts: bool, demand: bool)
  returns (o: Out)
  // R1a
  ensures o.irregular == (num_advances > 1.0 || irr_periods || irr_amounts || demand)
  // R1b
  ensures o.tolerance == (if o.irregular then 1.0 / 4.0 else 1.0 / 8.0)
  // R2a
  ensures o.difference == Round4(disclosed - actual)
  // R2b
  ensures o.abs_difference == abs(o.difference)
  // R2c
  ensures o.disclosed_r == Round4(disclosed)
  // R2d
  ensures o.actual_r == Round4(actual)
  // R3
  ensures o.within_tolerance == (o.abs_difference <= o.tolerance)
  // R4a
  ensures o.within_tolerance && o.difference >= 0.0 ==> o.verdict == ACCURATE_OVERSTATED_OK
  // R4b
  ensures o.within_tolerance && o.difference < 0.0 ==> o.verdict == ACCURATE
  // R4c
  ensures !o.within_tolerance && o.difference > 0.0 ==> o.verdict == OVERSTATED_VIOLATION
  // R4d
  ensures !o.within_tolerance && o.difference <= 0.0 ==> o.verdict == UNDERSTATED_VIOLATION
  // R5
  ensures o.headroom == o.tolerance - o.abs_difference
  // R6a
  ensures o.within_tolerance ==> o.headroom >= 0.0
  // R6b
  ensures !o.within_tolerance ==> o.headroom < 0.0
  // R7a
  ensures o.verdict == UNDERSTATED_VIOLATION ==> o.difference < 0.0 && o.abs_difference > o.tolerance
  // R7b
  ensures o.verdict == OVERSTATED_VIOLATION ==> o.difference > 0.0 && o.abs_difference > o.tolerance
  // R8
  ensures o.difference == 0.0 ==> o.verdict == ACCURATE_OVERSTATED_OK
  // B1
  ensures disclosed == actual ==> o.within_tolerance && o.headroom == o.tolerance
{
  var irr: bool := num_advances > 1.0 || irr_periods || irr_amounts || demand;
  var kr: int := if irr then 2500 else 1250; // 1/4 or 1/8 of a percentage point in 1/10000 units
  var tol: real := (kr as real) / 10000.0;

  var kd: int := ((disclosed - actual) * 10000.0 + 0.5).Floor;
  var d: real := (kd as real) / 10000.0;
  var ka: int := if d >= 0.0 then kd else -kd;
  var ad: real := (ka as real) / 10000.0;

  assert d == Round4(disclosed - actual);
  assert ad == abs(d);
  assert ad >= 0.0;
  Round4OfIntOver10000(ka);
  MarginIrrelevant(ka, kr);

  var kernelWithin: bool := Round4(ad) <= tol + 1.0 / 1000000.0;
  var within: bool := ad <= tol;
  assert Round4(ad) == ad;
  assert kernelWithin == within;

  var v: Verdict;
  if within {
    if d >= 0.0 {
      v := ACCURATE_OVERSTATED_OK;
    } else {
      v := ACCURATE;
    }
  } else if d > 0.0 {
    v := OVERSTATED_VIOLATION;
  } else {
    v := UNDERSTATED_VIOLATION;
  }

  var hr: real := Round4(tol - ad);
  Round4OfIntOver10000(kr - ka);
  assert tol - ad == ((kr - ka) as real) / 10000.0;
  assert hr == tol - ad;
  if within {
    assert hr >= 0.0;
  } else {
    assert hr < 0.0;
  }

  if d == 0.0 {
    assert ad == 0.0;
    assert within;
    assert v == ACCURATE_OVERSTATED_OK;
    assert hr == tol;
  }

  if v == UNDERSTATED_VIOLATION {
    assert !within && d <= 0.0;
    assert d < 0.0;
    assert ad > tol;
  }
  if v == OVERSTATED_VIOLATION {
    assert !within && d > 0.0;
    assert ad > tol;
  }

  o := Out(v, Round4(disclosed), Round4(actual), d, ad, tol, within, irr, hr);
}

// ---- Spec consumer --------------------------------------------------------

method TwinPostconditionConsumer(disclosed: real, actual: real,
                                 num_advances: real, irr_periods: bool,
                                 irr_amounts: bool, demand: bool)
{
  var o := TwinCompute(disclosed, actual, num_advances, irr_periods, irr_amounts, demand);
  assert o.irregular == (num_advances > 1.0 || irr_periods || irr_amounts || demand);
  assert o.tolerance == (if o.irregular then 1.0 / 4.0 else 1.0 / 8.0);
  assert o.difference == Round4(disclosed - actual);
  assert o.abs_difference == abs(o.difference);
  assert o.disclosed_r == Round4(disclosed);
  assert o.actual_r == Round4(actual);
  assert o.within_tolerance == (o.abs_difference <= o.tolerance);
  assert o.within_tolerance && o.difference >= 0.0 ==> o.verdict == ACCURATE_OVERSTATED_OK;
  assert o.within_tolerance && o.difference < 0.0 ==> o.verdict == ACCURATE;
  assert !o.within_tolerance && o.difference > 0.0 ==> o.verdict == OVERSTATED_VIOLATION;
  assert !o.within_tolerance && o.difference <= 0.0 ==> o.verdict == UNDERSTATED_VIOLATION;
  assert o.headroom == o.tolerance - o.abs_difference;
  assert o.within_tolerance ==> o.headroom >= 0.0;
  assert !o.within_tolerance ==> o.headroom < 0.0;
  assert o.verdict == UNDERSTATED_VIOLATION ==> o.difference < 0.0 && o.abs_difference > o.tolerance;
  assert o.verdict == OVERSTATED_VIOLATION ==> o.difference > 0.0 && o.abs_difference > o.tolerance;
  assert o.difference == 0.0 ==> o.verdict == ACCURATE_OVERSTATED_OK;
  assert disclosed == actual ==> o.within_tolerance && o.headroom == o.tolerance;
}

// ---- R9: a wider irregular tolerance is never stricter --------------------

method BonusR9(disclosed: real, actual: real)
  returns (regular: Out, irregular: Out)
  // R9
  ensures isViolation(irregular.verdict) ==> isViolation(regular.verdict)
{
  regular := TwinCompute(disclosed, actual, 1.0, false, false, false);
  irregular := TwinCompute(disclosed, actual, 2.0, false, false, false);
  if isViolation(irregular.verdict) {
    assert irregular.tolerance == 1.0 / 4.0;
    assert regular.tolerance == 1.0 / 8.0;
    assert regular.tolerance < irregular.tolerance;
    assert !irregular.within_tolerance;
    assert irregular.abs_difference > irregular.tolerance;
    assert regular.abs_difference == irregular.abs_difference;
    assert regular.abs_difference > regular.tolerance;
    assert !regular.within_tolerance;
    if regular.difference > 0.0 {
      assert regular.verdict == OVERSTATED_VIOLATION;
    } else {
      assert regular.verdict == UNDERSTATED_VIOLATION;
    }
    assert isViolation(regular.verdict);
  }
}

// ---- Golden-vector parity (ten vectors from fixtures.json) ----------------

method FixtureParity()
{
  var v1 := TwinCompute(6.5, 6.55, 1.0, false, false, false);
  assert v1.verdict == ACCURATE && v1.difference == -0.05 && v1.abs_difference == 0.05;
  assert v1.tolerance == 0.125 && v1.within_tolerance && !v1.irregular && v1.headroom == 0.075;

  var v2 := TwinCompute(6.6, 6.55, 1.0, false, false, false);
  assert v2.verdict == ACCURATE_OVERSTATED_OK && v2.difference == 0.05 && v2.headroom == 0.075;

  var v3 := TwinCompute(6.5, 6.5, 1.0, false, false, false);
  assert v3.verdict == ACCURATE_OVERSTATED_OK && v3.difference == 0.0 && v3.headroom == 0.125;

  var v4 := TwinCompute(6.5, 6.7, 1.0, false, false, false);
  assert v4.verdict == UNDERSTATED_VIOLATION && v4.difference == -0.2 && !v4.within_tolerance;
  assert v4.headroom == -0.075;

  var v5 := TwinCompute(6.9, 6.7, 1.0, false, false, false);
  assert v5.verdict == OVERSTATED_VIOLATION && v5.difference == 0.2 && v5.headroom == -0.075;

  var v6 := TwinCompute(6.5, 6.625, 1.0, false, false, false);
  assert v6.verdict == ACCURATE && v6.abs_difference == 0.125 && v6.within_tolerance && v6.headroom == 0.0;

  var v7 := TwinCompute(6.5, 6.7, 2.0, false, false, false);
  assert v7.verdict == ACCURATE && v7.irregular && v7.tolerance == 0.25;
  assert v7.abs_difference == 0.2 && v7.headroom == 0.05;

  var v8 := TwinCompute(6.5, 6.8, 1.0, false, false, true);
  assert v8.verdict == UNDERSTATED_VIOLATION && v8.irregular && v8.tolerance == 0.25;
  assert v8.headroom == -0.05;

  var v9 := TwinCompute(6.5, 6.75, 1.0, true, false, false);
  assert v9.verdict == ACCURATE && v9.irregular && v9.abs_difference == 0.25 && v9.headroom == 0.0;

  var v10 := TwinCompute(6.12345, 6.12341, 1.0, false, false, false);
  assert v10.disclosed_r == 6.1235 && v10.actual_r == 6.1234;
  assert v10.difference == 0.0 && v10.verdict == ACCURATE_OVERSTATED_OK;
}
