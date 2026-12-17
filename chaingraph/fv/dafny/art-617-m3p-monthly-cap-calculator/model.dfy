// Target: art-617-m3p-monthly-cap-calculator
// Mechanical proof model; no human wrote the spec.
//
// Exact integer cents and integer months only, NO float types.
// The twin driver resolves plan-year lookup, branch text, string echoes and the
// dollar display; Dafny decides domain validity, the numerator and half-up cents.
// Inputs branch_valid, is_first, incurred, remaining, newly and months are the
// post-normalisation, type-checked values the driver passes to TwinCompute.

datatype OptInt = NoInt | SomeInt(v: int)

function monthsMax(is_first: bool): int
{
  if is_first then 12 else 11
}

predicate numeratorOk(is_first: bool, threshold: int, incurred: int, remaining: int, newly: int)
{
  if is_first then 0 <= incurred <= threshold
  else 0 <= remaining <= threshold && 0 <= newly <= threshold && remaining + newly <= threshold
}

function numeratorValue(is_first: bool, threshold: int, incurred: int, remaining: int, newly: int): int
{
  if is_first then threshold - incurred else remaining + newly
}

lemma NumeratorValueNonneg(is_first: bool, threshold: int, incurred: int, remaining: int, newly: int)
  requires 0 <= threshold
  requires numeratorOk(is_first, threshold, incurred, remaining, newly)
  ensures 0 <= numeratorValue(is_first, threshold, incurred, remaining, newly)
{
  if is_first {
  } else {
  }
}

// round_half_up_cents with exact integer division. roundedFromQuotient splits
// the remainder compare so roundHalfUpCents needs no precondition and can be
// used in an ensures expression unconditionally.
function roundedFromQuotient(q: int, r: int, m: int): int
{
  if 2 * r >= m then q + 1 else q
}

function roundHalfUpCents(n: int, m: int): int
{
  if m <= 0 then 0 else roundedFromQuotient(n / m, n - (n / m) * m, m)
}

lemma RoundNonneg(n: int, m: int)
  requires 0 <= n
  requires 1 <= m
  ensures roundHalfUpCents(n, m) >= 0
{
  var q := n / m;
  assert q >= 0;
  assert n - q * m >= 0;
}

lemma RoundingVectors()
  ensures roundHalfUpCents(200000, 12) == 16667
  ensures roundHalfUpCents(200000, 3) == 66667
  ensures roundHalfUpCents(200000, 11) == 18182
{
}

lemma FirstMonthSample()
  ensures numeratorOk(true, 210000, 10000, 0, 0)
  ensures numeratorValue(true, 210000, 10000, 0, 0) == 200000
{
}

datatype Out = Out(
  valid_input: bool,
  numerator_cents: OptInt,
  months_remaining: int,
  cap_cents: OptInt
)

method TwinCompute(
  branch_valid: bool, is_first: bool, threshold: int,
  incurred: int, remaining: int, newly: int, months: int
) returns (o: Out)
  requires 0 <= threshold
  // SPEC S1
  ensures o.valid_input == (branch_valid && numeratorOk(is_first, threshold, incurred, remaining, newly) && 1 <= months <= monthsMax(is_first))
  // SPEC S2
  ensures o.numerator_cents == (if o.valid_input then SomeInt(numeratorValue(is_first, threshold, incurred, remaining, newly)) else NoInt)
  // SPEC S3
  ensures o.months_remaining == months
  // SPEC S4
  ensures o.cap_cents == (if o.valid_input then SomeInt(roundHalfUpCents(numeratorValue(is_first, threshold, incurred, remaining, newly), months)) else NoInt)
  // SPEC S5
  ensures !o.valid_input ==> o.cap_cents == NoInt
  // SPEC S6
  ensures o.valid_input ==> exists v: int :: o.cap_cents == SomeInt(v) && v >= 0
  // SPEC S7
  ensures o.valid_input ==> o.numerator_cents != NoInt
  // SPEC S8
  ensures !o.valid_input ==> o.numerator_cents == NoInt
{
  var nok := numeratorOk(is_first, threshold, incurred, remaining, newly);
  var mok := 1 <= months <= monthsMax(is_first);
  var ok := branch_valid && nok && mok;
  var cap: OptInt := NoInt;
  if ok {
    NumeratorValueNonneg(is_first, threshold, incurred, remaining, newly);
    RoundNonneg(numeratorValue(is_first, threshold, incurred, remaining, newly), months);
    cap := SomeInt(roundHalfUpCents(numeratorValue(is_first, threshold, incurred, remaining, newly), months));
  }
  var num: OptInt := if ok then SomeInt(numeratorValue(is_first, threshold, incurred, remaining, newly)) else NoInt;
  o := Out(ok, num, months, cap);
}

method AssertSpec()
{
  var o := TwinCompute(true, true, 210000, 10000, 0, 0, 12);
  assert o.valid_input;
  assert o.numerator_cents == SomeInt(200000);
  assert o.cap_cents == SomeInt(16667);
  assert o.months_remaining == 12;
  RoundingVectors();
  FirstMonthSample();

  var b := TwinCompute(true, false, 210000, 0, 10000, 10000, 11);
  assert b.valid_input;
  assert b.numerator_cents == SomeInt(20000);
  assert b.cap_cents == SomeInt(1818);

  var c := TwinCompute(true, true, 210000, 210001, 0, 0, 12);
  assert !c.valid_input;
  assert c.cap_cents == NoInt;
  assert c.numerator_cents == NoInt;
}
