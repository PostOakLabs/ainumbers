// Target: art-340-compute-flsa-regular-rate
//
// Self-contained model of compute(pp) over exact reals. Dafny `real` is the
// rationals: money, hours, rates and amounts are real; no float types.
// r2(v)=Math.round(v*100)/100 is modelled as floor(v*100 + 1/2)/100; every
// argument to r2 is non-negative after the driver's safeNum/Math.max clamping,
// so JS half-up rounding and the exact-real floor form coincide.
// Input clamping is performed by twin-driver.js (RUBRICS sec 4 normalization).
// Clause ids SPEC S1-S7 come from spec-reconciled.md; CANDIDATE S8 was dropped.

function {:opaque} round2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

datatype Out = Out(
  regular_rate: real,
  straight_time_pay: real,
  total_remuneration: real,
  overtime_hours: real,
  overtime_premium_pay: real,
  total_pay_due: real,
  hours_worked_week: real,
  hourly_rate: real,
  nondiscretionary_bonus_amount: real,
  other_includable_pay: real,
  discretionary_bonus_excluded: real,
  constants_version: seq<char>
)

method TwinCompute(hours: real, rate: real, bonus: real, other: real, discretionary: real) returns (o: Out)
  requires hours >= 0.0 && rate >= 0.0 && bonus >= 0.0 && other >= 0.0 && discretionary >= 0.0
  // SPEC S1 — pins straight_time_pay
  ensures o.straight_time_pay == round2(rate * hours)
  // SPEC S2 — pins total_remuneration
  ensures o.total_remuneration == round2(o.straight_time_pay + bonus + other)
  // SPEC S3 — pins regular_rate (zero hours)
  ensures hours == 0.0 ==> o.regular_rate == 0.0
  // SPEC S4 — pins regular_rate (positive hours)
  ensures hours > 0.0 ==> o.regular_rate == round2(o.total_remuneration / hours)
  // SPEC S5 — pins overtime_hours
  ensures o.overtime_hours == (if round2(hours - 40.0) > 0.0 then round2(hours - 40.0) else 0.0)
  // SPEC S6 — pins overtime_premium_pay
  ensures o.overtime_premium_pay == round2(o.overtime_hours * o.regular_rate * 0.5)
  // SPEC S7 — pins total_pay_due
  ensures o.total_pay_due == round2(o.total_remuneration + o.overtime_premium_pay)
{
  var st: real := round2(rate * hours);
  var rem: real := round2(st + bonus + other);
  var rr: real := 0.0;
  if hours > 0.0 {
    rr := round2(rem / hours);
  }
  var ot: real := round2(hours - 40.0);
  if ot <= 0.0 {
    ot := 0.0;
  }
  var prem: real := round2(ot * rr * 0.5);
  var due: real := round2(rem + prem);
  assert prem == round2(ot * rr * 0.5);
  o := Out(rr, st, rem, ot, prem, due, hours, rate, bonus, other, discretionary, "2025");
  assert o.overtime_hours * o.regular_rate * 0.5 == ot * rr * 0.5;
  assert o.overtime_premium_pay == round2(ot * rr * 0.5);
}

// Assertion methods: each calls TwinCompute and asserts one reconciled clause.
// These are consumers (R5-wrapper in the mutation scorer), never mutated.
method AssertS1(hours: real, rate: real, bonus: real, other: real, discretionary: real)
  requires hours >= 0.0 && rate >= 0.0 && bonus >= 0.0 && other >= 0.0 && discretionary >= 0.0
{
  var o := TwinCompute(hours, rate, bonus, other, discretionary);
  assert o.straight_time_pay == round2(rate * hours);
}

method AssertS2(hours: real, rate: real, bonus: real, other: real, discretionary: real)
  requires hours >= 0.0 && rate >= 0.0 && bonus >= 0.0 && other >= 0.0 && discretionary >= 0.0
{
  var o := TwinCompute(hours, rate, bonus, other, discretionary);
  assert o.total_remuneration == round2(o.straight_time_pay + bonus + other);
}

method AssertS3(hours: real, rate: real, bonus: real, other: real, discretionary: real)
  requires hours >= 0.0 && rate >= 0.0 && bonus >= 0.0 && other >= 0.0 && discretionary >= 0.0
{
  var o := TwinCompute(hours, rate, bonus, other, discretionary);
  assert hours == 0.0 ==> o.regular_rate == 0.0;
}

method AssertS4(hours: real, rate: real, bonus: real, other: real, discretionary: real)
  requires hours >= 0.0 && rate >= 0.0 && bonus >= 0.0 && other >= 0.0 && discretionary >= 0.0
{
  var o := TwinCompute(hours, rate, bonus, other, discretionary);
  assert hours > 0.0 ==> o.regular_rate == round2(o.total_remuneration / hours);
}

method AssertS5(hours: real, rate: real, bonus: real, other: real, discretionary: real)
  requires hours >= 0.0 && rate >= 0.0 && bonus >= 0.0 && other >= 0.0 && discretionary >= 0.0
{
  var o := TwinCompute(hours, rate, bonus, other, discretionary);
  assert o.overtime_hours == (if round2(hours - 40.0) > 0.0 then round2(hours - 40.0) else 0.0);
}

method AssertS6(hours: real, rate: real, bonus: real, other: real, discretionary: real)
  requires hours >= 0.0 && rate >= 0.0 && bonus >= 0.0 && other >= 0.0 && discretionary >= 0.0
{
  var o := TwinCompute(hours, rate, bonus, other, discretionary);
  assert o.overtime_premium_pay == round2(o.overtime_hours * o.regular_rate * 0.5);
}

method AssertS7(hours: real, rate: real, bonus: real, other: real, discretionary: real)
  requires hours >= 0.0 && rate >= 0.0 && bonus >= 0.0 && other >= 0.0 && discretionary >= 0.0
{
  var o := TwinCompute(hours, rate, bonus, other, discretionary);
  assert o.total_pay_due == round2(o.total_remuneration + o.overtime_premium_pay);
}

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma Round2Mono(a: real, b: real)
  requires a <= b
  ensures round2(a) <= round2(b)
{
  reveal round2();
  assert a * 100.0 + 0.5 <= b * 100.0 + 0.5;
  FloorMono(a * 100.0 + 0.5, b * 100.0 + 0.5);
}

lemma Round2Nonneg(x: real)
  requires x >= 0.0
  ensures round2(x) >= 0.0
{
  reveal round2();
  assert (x * 100.0 + 0.5).Floor >= 0;
}

lemma Round2Zero()
  ensures round2(0.0) == 0.0
{
  reveal round2();
}
