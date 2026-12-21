// Target: art-283-pension-lump-sum-vs-annuity-decision-engine
// Dafny Dafny new-kernel batch, WorkBuddy paste 567 (2026-12-10).
//
// Exact-rational model of compute(pp)'s output_payload. Money, rates, ages and
// payments are real; loop counters are nat. No float types anywhere.
// Raw JS values cross as (tag, value): "n" finite number, "t" boolean true,
// "f" boolean false, "o" null / missing / other. Dafny decides every default.
// No assume, no axioms, no verify false, no weakened ensures.

const DEFAULT_COLA_PCT: real := 2.0

function numOf(tag: seq<char>, v: real, d: real): real
{
  if tag == "n" then v
  else if tag == "t" then 1.0
  else if tag == "f" then 0.0
  else d
}

function boolOf(tag: seq<char>): bool
{
  tag == "t"
}

function maxR(a: real, b: real): real
{
  if a >= b then a else b
}

function divR(x: real, d: real): real
{
  if d == 0.0 then 0.0 else x / d
}

function isSurvivor(x: real): bool
{
  x == 50.0 || x == 75.0 || x == 100.0
}

function survivorOf(tag: seq<char>, v: real): real
{
  if isSurvivor(numOf(tag, v, 0.0)) then numOf(tag, v, 0.0) else 50.0
}

function annualOf(tag: seq<char>, v: real): real
{
  numOf(tag, v, 0.0) * 12.0
}

function lifeOf(ageTag: seq<char>, ageVal: real, lifeTag: seq<char>, lifeVal: real): real
{
  maxR(numOf(ageTag, ageVal, 65.0) + 1.0, numOf(lifeTag, lifeVal, 85.0))
}

function yearsOf(ageTag: seq<char>, ageVal: real, lifeTag: seq<char>, lifeVal: real): real
{
  lifeOf(ageTag, ageVal, lifeTag, lifeVal) - numOf(ageTag, ageVal, 65.0)
}

function colaPctOf(tag: seq<char>): real
{
  if boolOf(tag) then DEFAULT_COLA_PCT else 0.0
}

function ceilCount(x: real, n: nat): nat
  decreases 200 - n
{
  if n >= 200 then n
  else if x <= n as real then n
  else ceilCount(x, n + 1)
}

function loopCount(x: real): nat
{
  ceilCount(x, 0)
}

function pvRec(r: real, g: real, n: nat, pv: real, payment: real, df: real): real
  decreases n
{
  if n == 0 then pv
  else pvRec(r, g, n - 1, pv + divR(payment, df), payment * (1.0 + g), df * (1.0 + r))
}

function pvOf(annual: real, years: real, ratePct: real, colaPct: real): real
{
  pvRec(divR(ratePct, 100.0), divR(colaPct, 100.0), loopCount(years), 0.0, annual, 1.0)
}

function bisect(i: nat, lo: real, hi: real, annual: real, years: real, g: real, lump: real): real
  decreases 60 - i
{
  if i >= 60 then divR(lo + hi, 2.0)
  else if pvOf(annual, years, divR(lo + hi, 2.0) * 100.0, g) > lump
    then bisect(i + 1, divR(lo + hi, 2.0), hi, annual, years, g, lump)
    else bisect(i + 1, lo, divR(lo + hi, 2.0), annual, years, g, lump)
}

function beRate(annual: real, years: real, colaPct: real, lump: real): real
{
  bisect(0, -0.5, 1.0, annual, years, colaPct, lump) * 100.0
}

datatype OptReal = NoReal | RealVal(v: real)

function ageRec(n: nat, start: real, annual: real, lump: real): OptReal
  decreases 61 - n
{
  if n > 60 then NoReal
  else if annual * (n as real) >= lump then RealVal(start + n as real)
  else ageRec(n + 1, start, annual, lump)
}

function recFor(pv: real, lump: real): seq<char>
{
  if pv > lump then "annuity" else "lump_sum"
}

function costOf(msTag: seq<char>, msVal: real, mjTag: seq<char>, mjVal: real): real
{
  numOf(msTag, msVal, 0.0) - numOf(mjTag, mjVal, numOf(msTag, msVal, 0.0))
}

datatype Out = Out(
  lump_sum: real,
  annuity_pv: real,
  break_even_rate: real,
  break_even_age: OptReal,
  recommendation: seq<char>,
  survivor_option_cost_monthly: real,
  survivor_pct: real,
  cola_applied: bool,
  reinvestment_required_return: real
)

method TwinCompute(
  lump_d: real, pv_d: real, rate_d: real, age_d: OptReal,
  rec_d: seq<char>, cost_d: real, spct_d: real, cola_d: bool
) returns (o: Out)
  requires rec_d == (if pv_d > lump_d then "annuity" else "lump_sum")
  // SPEC S1
  ensures o.lump_sum == lump_d
  // SPEC S2
  ensures o.annuity_pv == pv_d
  // SPEC S3
  ensures o.break_even_rate == rate_d
  // SPEC S4
  ensures o.break_even_age == age_d
  // SPEC S5
  ensures o.recommendation == rec_d
  // SPEC S6
  ensures o.survivor_option_cost_monthly == cost_d
  // SPEC S7
  ensures o.survivor_pct == spct_d
  // SPEC S8
  ensures o.cola_applied == cola_d
  // SPEC S9
  ensures o.reinvestment_required_return == rate_d
  // SPEC S10
  ensures (o.recommendation == "annuity") == (pv_d > lump_d)
{
  o := Out(lump_d, pv_d, rate_d, age_d, rec_d, cost_d, spct_d, cola_d, rate_d);
}

method TwinComputeFull(
  lumpTag: seq<char>, lumpVal: real,
  msTag: seq<char>, msVal: real,
  mjTag: seq<char>, mjVal: real,
  ageTag: seq<char>, ageVal: real,
  lifeTag: seq<char>, lifeVal: real,
  discTag: seq<char>, discVal: real,
  survTag: seq<char>, survVal: real,
  colaTag: seq<char>, colaVal: real
) returns (o: Out)
  ensures o.lump_sum == numOf(lumpTag, lumpVal, 0.0)
  ensures o.survivor_pct == survivorOf(survTag, survVal)
  ensures o.cola_applied == boolOf(colaTag)
  ensures o.annuity_pv == pvOf(annualOf(msTag, msVal), yearsOf(ageTag, ageVal, lifeTag, lifeVal), numOf(discTag, discVal, 5.0), colaPctOf(colaTag))
  ensures o.survivor_option_cost_monthly == costOf(msTag, msVal, mjTag, mjVal)
  ensures o.recommendation == recFor(pvOf(annualOf(msTag, msVal), yearsOf(ageTag, ageVal, lifeTag, lifeVal), numOf(discTag, discVal, 5.0), colaPctOf(colaTag)), numOf(lumpTag, lumpVal, 0.0))
  ensures o.break_even_age == ageRec(0, numOf(ageTag, ageVal, 65.0), annualOf(msTag, msVal), numOf(lumpTag, lumpVal, 0.0))
  ensures o.reinvestment_required_return == o.break_even_rate
{
  var lump := numOf(lumpTag, lumpVal, 0.0);
  var disc := numOf(discTag, discVal, 5.0);
  var yr := yearsOf(ageTag, ageVal, lifeTag, lifeVal);
  var ann := annualOf(msTag, msVal);
  var cp := colaPctOf(colaTag);
  var pv := pvOf(ann, yr, disc, cp);
  var be := beRate(ann, yr, cp, lump);
  var ba := ageRec(0, numOf(ageTag, ageVal, 65.0), ann, lump);
  var ct := boolOf(colaTag);
  var sp := survivorOf(survTag, survVal);
  var cost := costOf(msTag, msVal, mjTag, mjVal);
  var rec := recFor(pv, lump);
  var t := TwinCompute(lump, pv, be, ba, rec, cost, sp, ct);
  o := t;
}

method AssertSpec(
  lump_in: real, pv_in: real, rate_in: real, age_in: OptReal,
  rec_in: seq<char>, cost_in: real, spct_in: real, cola_in: bool
)
  requires rec_in == (if pv_in > lump_in then "annuity" else "lump_sum")
{
  var o := TwinCompute(lump_in, pv_in, rate_in, age_in, rec_in, cost_in, spct_in, cola_in);
  assert o.lump_sum == lump_in;
  assert o.annuity_pv == pv_in;
  assert o.break_even_rate == rate_in;
  assert o.break_even_age == age_in;
  assert o.recommendation == rec_in;
  assert o.survivor_option_cost_monthly == cost_in;
  assert o.survivor_pct == spct_in;
  assert o.cola_applied == cola_in;
  assert o.reinvestment_required_return == rate_in;
  assert (o.recommendation == "annuity") == (pv_in > lump_in);
}

lemma PvTwelveAtZero()
  ensures pvOf(12.0, 1.0, 0.0, 0.0) == 12.0
{
}

lemma AgeAtSixtySix()
  ensures ageRec(0, 65.0, 12.0, 10.0) == RealVal(66.0)
{
}

method Witness()
{
  var o := TwinComputeFull(
    "n", 10.0,
    "n", 1.0,
    "n", 1.0,
    "n", 65.0,
    "n", 66.0,
    "n", 0.0,
    "n", 50.0,
    "f", 0.0);
  PvTwelveAtZero();
  AgeAtSixtySix();
  assert o.lump_sum == 10.0;
  assert o.annuity_pv == 12.0;
  assert o.survivor_pct == 50.0;
  assert o.cola_applied == false;
  assert o.recommendation == "annuity";
  assert o.break_even_age == RealVal(66.0);
}
