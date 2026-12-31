// Target: art-81-allocation-affirmation-conformance
//
// Model of compute(pp) over exact rationals: Dafny `real` IS the rationals.
// Events arrive as parallel sequences — evs[i] status (0 accepted, 1 refused
// timestamp_ct, 2 refused event_type), mins/sec CET time-of-day, sameDay,
// isAlloc (event_type == allocation), mach (format == machine-readable).
// cutoffMins is h*60+mi parsed from cutoff_local by the driver, which also
// performs the regex/calendar parsing (notes.json step 2). The kernel's
// toFixed(1) on on_time_rate is modeled as Round1(v) = floor(v*10 + 1/2)/10
// over exact reals (notes.json step 3). Clause ids: AGREED S1-S9 and
// CANDIDATE S10-S11, R1-R3 per spec-reconciled.md.

function {:opaque} Round1(v: real): real
{
  ((v * 10.0 + 0.5).Floor as real) / 10.0
}

function nEff(evs: seq<int>, eventsArgValid: bool): int
{
  if eventsArgValid then |evs| else 0
}

function OnTimeAt(evs: seq<int>, mins: seq<int>, sec: seq<int>, sameDay: seq<bool>, c: int, i: int): bool
  requires 0 <= i < |evs|
  requires |mins| == |sec| == |sameDay| == |evs|
{
  evs[i] == 0 && sameDay[i] && (mins[i] < c || (mins[i] == c && sec[i] == 0))
}

function CntOk(evs: seq<int>, i: int): int
  requires 0 <= i <= |evs|
  decreases i
{ if i == 0 then 0 else (if evs[i - 1] == 0 then 1 else 0) + CntOk(evs, i - 1) }

function CntVal(evs: seq<int>, v: int, i: int): int
  requires 0 <= i <= |evs|
  decreases i
{ if i == 0 then 0 else (if evs[i - 1] == v then 1 else 0) + CntVal(evs, v, i - 1) }

function CntOnTime(evs: seq<int>, mins: seq<int>, sec: seq<int>, sameDay: seq<bool>, c: int, i: int): int
  requires 0 <= i <= |evs|
  requires |mins| == |sec| == |sameDay| == |evs|
  decreases i
{ if i == 0 then 0 else (if OnTimeAt(evs, mins, sec, sameDay, c, i - 1) then 1 else 0) + CntOnTime(evs, mins, sec, sameDay, c, i - 1) }

function CntNonMachine(evs: seq<int>, mach: seq<bool>, i: int): int
  requires 0 <= i <= |evs|
  requires |mach| == |evs|
  decreases i
{ if i == 0 then 0 else (if evs[i - 1] == 0 && !mach[i - 1] then 1 else 0) + CntNonMachine(evs, mach, i - 1) }

function CntFlagged(evs: seq<int>, mins: seq<int>, sec: seq<int>, sameDay: seq<bool>, mach: seq<bool>, c: int, i: int): int
  requires 0 <= i <= |evs|
  requires |mins| == |sec| == |sameDay| == |evs|
  requires |mach| == |evs|
  decreases i
{ if i == 0 then 0 else (if evs[i - 1] == 0 && (!OnTimeAt(evs, mins, sec, sameDay, c, i - 1) || !mach[i - 1]) then 1 else 0) + CntFlagged(evs, mins, sec, sameDay, mach, c, i - 1) }

function CntLateKind(evs: seq<int>, mins: seq<int>, sec: seq<int>, sameDay: seq<bool>, isAlloc: seq<bool>, c: int, i: int, alloc: bool): int
  requires 0 <= i <= |evs|
  requires |mins| == |sec| == |sameDay| == |evs|
  requires |isAlloc| == |evs|
  decreases i
{ if i == 0 then 0 else (if evs[i - 1] == 0 && !OnTimeAt(evs, mins, sec, sameDay, c, i - 1) && isAlloc[i - 1] == alloc then 1 else 0) + CntLateKind(evs, mins, sec, sameDay, isAlloc, c, i - 1, alloc) }

datatype TwinOut = TwinOut(
  total: int,
  onTime: int,
  fmtNonconf: int,
  flagged: int,
  badTs: int,
  badType: int,
  lateAlloc: int,
  lateConf: int,
  inputValid: bool,
  onTimeRate: real
)

// ---- Lemmas (spec-derived or pure algebraic identities; no invented domain claims) ----

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma Round1Mono(a: real, b: real)
  requires a <= b
  ensures Round1(a) <= Round1(b)
{
  reveal Round1();
  assert a * 10.0 + 0.5 <= b * 10.0 + 0.5;
  FloorMono(a * 10.0 + 0.5, b * 10.0 + 0.5);
}

lemma Round1Nonneg(x: real)
  requires x >= 0.0
  ensures Round1(x) >= 0.0
{
  reveal Round1();
  assert x * 10.0 + 0.5 >= 0.5;
  assert (x * 10.0 + 0.5).Floor >= 0;
}

lemma Round1Le100(x: real)
  requires x <= 100.0
  ensures Round1(x) <= 100.0
{
  reveal Round1();
  assert x * 10.0 + 0.5 <= 1000.5;
  FloorMono(x * 10.0 + 0.5, 1000.5);
  assert (1000.5).Floor == 1000;
}

lemma DivMonoPos(a: real, b: real, c: real)
  requires a <= b
  requires c > 0.0
  ensures a / c <= b / c
{
  assert 1.0 / c > 0.0;
  assert (1.0 / c) * a == a / c;
  assert (1.0 / c) * b == b / c;
  assert (1.0 / c) * a <= (1.0 / c) * b;
}

// SPEC M1 (S8 algebraic): a rounded on-time rate stays inside [0, 100].
lemma RateBounded(on: int, tot: int)
  requires 0 <= on <= tot
  requires tot > 0
  ensures Round1((on as real) * 100.0 / (tot as real)) >= 0.0 && Round1((on as real) * 100.0 / (tot as real)) <= 100.0
{
  assert 0.0 <= (on as real) * 100.0 / (tot as real);
  assert (on as real) * 100.0 / (tot as real) <= 100.0;
  Round1Nonneg((on as real) * 100.0 / (tot as real));
  Round1Le100((on as real) * 100.0 / (tot as real));
}

// SPEC M2 (S8 algebraic): the rate is monotone in the on-time count.
lemma RateMono(on1: int, on2: int, tot: int)
  requires 0 <= on1 <= on2 <= tot
  requires tot > 0
  ensures Round1((on1 as real) * 100.0 / (tot as real)) <= Round1((on2 as real) * 100.0 / (tot as real))
{
  assert (on1 as real) * 100.0 <= (on2 as real) * 100.0;
  DivMonoPos((on1 as real) * 100.0, (on2 as real) * 100.0, (tot as real));
  Round1Mono((on1 as real) * 100.0 / (tot as real), (on2 as real) * 100.0 / (tot as real));
}

// ---- TwinCompute: compiled mirror of compute(pp) on the modeled fields ----

method TwinCompute(
  evs: seq<int>, mins: seq<int>, sec: seq<int>,
  sameDay: seq<bool>, isAlloc: seq<bool>, mach: seq<bool>,
  cutoffMins: int, cutoffValid: bool, eventsArgValid: bool
) returns (o: TwinOut)
  requires |evs| == |mins| == |sec| == |sameDay| == |isAlloc| == |mach|   // R3
  requires cutoffValid ==> (0 <= cutoffMins <= 1439)                      // R1
  requires forall i :: 0 <= i < |evs| && evs[i] == 0 ==>
            (0 <= mins[i] <= 1439 && 0 <= sec[i] <= 59)                   // R2
  ensures !cutoffValid ==> (o.total == 0 && o.onTime == 0 && o.fmtNonconf == 0 && o.flagged == 0 && o.badTs == 0 && o.badType == 0)   // SPEC S1
  ensures cutoffValid ==> o.total == CntOk(evs, nEff(evs, eventsArgValid))   // SPEC S2
  ensures cutoffValid ==> (o.badTs == CntVal(evs, 1, nEff(evs, eventsArgValid)) && o.badType == CntVal(evs, 2, nEff(evs, eventsArgValid)))   // SPEC S3
  ensures cutoffValid ==> o.onTime == CntOnTime(evs, mins, sec, sameDay, cutoffMins, nEff(evs, eventsArgValid))   // SPEC S4
  ensures cutoffValid ==> o.fmtNonconf == CntNonMachine(evs, mach, nEff(evs, eventsArgValid))   // SPEC S5
  ensures cutoffValid ==> o.flagged == CntFlagged(evs, mins, sec, sameDay, mach, cutoffMins, nEff(evs, eventsArgValid))   // SPEC S6
  ensures o.inputValid == (cutoffValid && eventsArgValid && o.badTs == 0 && o.badType == 0)   // SPEC S7
  ensures o.onTimeRate == (if o.total > 0 then Round1((o.onTime as real) * 100.0 / (o.total as real)) else 100.0)   // SPEC S8
  ensures !eventsArgValid ==> o.total == 0   // SPEC S9
  ensures cutoffValid ==> o.lateAlloc == CntLateKind(evs, mins, sec, sameDay, isAlloc, cutoffMins, nEff(evs, eventsArgValid), true)    // CANDIDATE S10
  ensures cutoffValid ==> o.lateConf == CntLateKind(evs, mins, sec, sameDay, isAlloc, cutoffMins, nEff(evs, eventsArgValid), false)   // CANDIDATE S11
{
  var n := nEff(evs, eventsArgValid);
  if cutoffValid {
    var total := CntOk(evs, n);
    var onT := CntOnTime(evs, mins, sec, sameDay, cutoffMins, n);
    var fmtN := CntNonMachine(evs, mach, n);
    var badT := CntVal(evs, 1, n);
    var badTy := CntVal(evs, 2, n);
    var flg := CntFlagged(evs, mins, sec, sameDay, mach, cutoffMins, n);
    var la := CntLateKind(evs, mins, sec, sameDay, isAlloc, cutoffMins, n, true);
    var lc := CntLateKind(evs, mins, sec, sameDay, isAlloc, cutoffMins, n, false);
    var rate := if total > 0 then Round1((onT as real) * 100.0 / (total as real)) else 100.0;
    o := TwinOut(total, onT, fmtN, flg, badT, badTy, la, lc, eventsArgValid && badT == 0 && badTy == 0, rate);
  } else {
    o := TwinOut(0, 0, 0, 0, 0, 0, 0, 0, false, 100.0);
  }
}

// ---- Single-call entry point: the whole body delegates to TwinCompute ----
method TwinComputeFull(
  evs: seq<int>, mins: seq<int>, sec: seq<int>,
  sameDay: seq<bool>, isAlloc: seq<bool>, mach: seq<bool>,
  cutoffMins: int, cutoffValid: bool, eventsArgValid: bool
) returns (o: TwinOut)
  requires |evs| == |mins| == |sec| == |sameDay| == |isAlloc| == |mach|
  requires cutoffValid ==> (0 <= cutoffMins <= 1439)
  requires forall i :: 0 <= i < |evs| && evs[i] == 0 ==> (0 <= mins[i] <= 1439 && 0 <= sec[i] <= 59)
{
  o := TwinCompute(evs, mins, sec, sameDay, isAlloc, mach, cutoffMins, cutoffValid, eventsArgValid);
}

// ---- Assertion methods: a client calling TwinCompute can rely on each ensured property ----

method AssertSpec(
  evs: seq<int>, mins: seq<int>, sec: seq<int>,
  sameDay: seq<bool>, isAlloc: seq<bool>, mach: seq<bool>,
  cutoffMins: int, cutoffValid: bool, eventsArgValid: bool
)
  requires |evs| == |mins| == |sec| == |sameDay| == |isAlloc| == |mach|
  requires cutoffValid ==> (0 <= cutoffMins <= 1439)
  requires forall i :: 0 <= i < |evs| && evs[i] == 0 ==>
            (0 <= mins[i] <= 1439 && 0 <= sec[i] <= 59)
{
  var o := TwinCompute(evs, mins, sec, sameDay, isAlloc, mach, cutoffMins, cutoffValid, eventsArgValid);
  assert !cutoffValid ==> (o.total == 0 && o.onTime == 0 && o.fmtNonconf == 0 && o.flagged == 0 && o.badTs == 0 && o.badType == 0);   // SPEC S1
  assert cutoffValid ==> o.total == CntOk(evs, nEff(evs, eventsArgValid));   // SPEC S2
  assert cutoffValid ==> (o.badTs == CntVal(evs, 1, nEff(evs, eventsArgValid)) && o.badType == CntVal(evs, 2, nEff(evs, eventsArgValid)));   // SPEC S3
  assert cutoffValid ==> o.onTime == CntOnTime(evs, mins, sec, sameDay, cutoffMins, nEff(evs, eventsArgValid));   // SPEC S4
  assert cutoffValid ==> o.fmtNonconf == CntNonMachine(evs, mach, nEff(evs, eventsArgValid));   // SPEC S5
  assert cutoffValid ==> o.flagged == CntFlagged(evs, mins, sec, sameDay, mach, cutoffMins, nEff(evs, eventsArgValid));   // SPEC S6
  assert o.inputValid == (cutoffValid && eventsArgValid && o.badTs == 0 && o.badType == 0);   // SPEC S7
  assert o.onTimeRate == (if o.total > 0 then Round1((o.onTime as real) * 100.0 / (o.total as real)) else 100.0);   // SPEC S8
  assert !eventsArgValid ==> o.total == 0;   // SPEC S9
  assert cutoffValid ==> o.lateAlloc == CntLateKind(evs, mins, sec, sameDay, isAlloc, cutoffMins, nEff(evs, eventsArgValid), true);   // CANDIDATE S10
  assert cutoffValid ==> o.lateConf == CntLateKind(evs, mins, sec, sameDay, isAlloc, cutoffMins, nEff(evs, eventsArgValid), false);   // CANDIDATE S11
}

// SPEC S2/S4/S8 witnessed concretely: one on-time event of three counted
// events (the other two sit past the cutoff minute) rounds to 33.3.
method AssertRateConcrete()
{
  var o := TwinCompute([0, 0, 0], [1380, 1381, 1382], [0, 0, 0],
                       [true, true, true], [true, false, false], [true, true, true],
                       1380, true, true);
  assert o.total == 3;           // SPEC S2
  assert o.onTime == 1;          // SPEC S4 — event 0 sits exactly on the cutoff minute with sec == 0
  reveal Round1();
  assert o.onTimeRate == 33.3;   // SPEC S8 — floor((100/3)*10 + 1/2)/10
}

// SPEC S4/S6/CANDIDATE S10/S11 witnessed concretely: the cutoff minute is on
// time only when sec == 0; one second past it is late, flagged and LATE_*-ruled.
method AssertBoundaryConcrete()
{
  var o0 := TwinCompute([0], [1380], [0], [true], [true], [true], 1380, true, true);
  assert o0.onTime == 1;      // SPEC S4
  assert o0.flagged == 0;     // SPEC S6
  var o1 := TwinCompute([0], [1380], [1], [true], [true], [true], 1380, true, true);
  assert o1.onTime == 0;      // SPEC S4
  assert o1.flagged == 1;     // SPEC S6
  assert o1.lateAlloc == 1;   // CANDIDATE S10
  assert o1.lateConf == 0;    // CANDIDATE S11
}

// SPEC S3/S7 witnessed concretely: one refused timestamp and one refused
// event_type both refuse the input.
method AssertRefusalConcrete()
{
  var o := TwinCompute([1, 2], [0, 0], [0, 0], [false, false], [false, false], [false, false],
                       1380, true, true);
  assert o.badTs == 1;     // SPEC S3
  assert o.badType == 1;   // SPEC S3
  assert !o.inputValid;    // SPEC S7
}

// SPEC S1/S8/S9 witnessed concretely: an invalid cutoff processes nothing;
// an empty batch and a non-array events value both count nothing at rate 100.
method AssertEmptyConcrete()
{
  var x := TwinCompute([0], [1380], [0], [true], [true], [true], 0, false, true);
  assert x.total == 0;          // SPEC S1
  assert x.onTimeRate == 100.0; // SPEC S8
  var o := TwinCompute([], [], [], [], [], [], 1380, true, true);
  assert o.total == 0;          // SPEC S2
  assert o.onTimeRate == 100.0; // SPEC S8
  var p := TwinCompute([0], [1380], [0], [true], [true], [true], 1380, true, false);
  assert p.total == 0;          // SPEC S9
}

// SPEC M2 (S8 algebraic) witnessed concretely: raising the on-time count never
// lowers the rate.
method AssertRateMonoConcrete()
{
  var a := TwinCompute([0, 0, 0, 0], [1380, 1380, 1380, 1380], [0, 0, 0, 0],
                       [true, true, true, true], [true, true, true, true], [true, true, true, true],
                       1380, true, true);
  var b := TwinCompute([0, 0, 0, 0], [1380, 1380, 1380, 1381], [0, 0, 0, 0],
                       [true, true, true, true], [true, true, true, true], [true, true, true, true],
                       1380, true, true);
  RateMono(3, 4, 4);
  assert a.onTime == 4;   // SPEC S4
  assert b.onTime == 3;   // SPEC S4
  assert b.onTimeRate <= a.onTimeRate;   // SPEC M2
}
