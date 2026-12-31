// Target: art-305-aiuc1-evidence-freshness-lint
//
// Model of compute(pp).output_payload. The twin driver only tags the raw input:
// every type test, ISO-prefix parse, day count, +12-month clamp, date format,
// default and truthiness decision is made here. Strings are UTF-16 code units.
// No float types in the computation and no verifier escape hatches.
// roundToCents and its lemmas are carried over from the original; the kernel rounds nothing.
// Clause ids S1-S9 are AGREED; S10-S12 cover as_of, cert_expiry and the no-date case.
// Known difference: an impossible calendar date such as 2026-02-31 is accepted by the
// kernel (day 1..31 in any month) and counted as if it rolled over; modelled as coded.

datatype Val = Str(s: seq<int>) | Other
datatype Item = Item(id: Val, receipt: Val)
datatype CVal = CArr(items: seq<Item>) | COther
datatype Date = NoDate | Date(y: int, m: int, d: int)
datatype OptS = NoS | SomeS(v: seq<int>)

datatype Ctrl = Ctrl(id: seq<int>, receiptDay: int, valid: bool)
datatype CtrlOut = CtrlOut(id: seq<int>, ageDays: int)

datatype Out = Out(
  asOf: OptS,
  stale: seq<CtrlOut>,
  staleCount: int,
  certExpiry: OptS,
  certExpired: bool,
  certExpiring: bool,
  insufficient: bool
)

predicate Digit(c: int) { 48 <= c <= 57 }

// /^(\d{4})-(\d{2})-(\d{2})/ on a string, then the month and day range test.
function {:opaque} Parse(v: Val): Date
{
  if v.Str? && |v.s| >= 10
    && Digit(v.s[0]) && Digit(v.s[1]) && Digit(v.s[2]) && Digit(v.s[3]) && v.s[4] == 45
    && Digit(v.s[5]) && Digit(v.s[6]) && v.s[7] == 45 && Digit(v.s[8]) && Digit(v.s[9])
  then
    var y := (v.s[0] - 48) * 1000 + (v.s[1] - 48) * 100 + (v.s[2] - 48) * 10 + (v.s[3] - 48);
    var mo := (v.s[5] - 48) * 10 + (v.s[6] - 48);
    var d := (v.s[8] - 48) * 10 + (v.s[9] - 48);
    if mo < 1 || mo > 12 || d < 1 || d > 31 then NoDate else Date(y, mo, d)
  else NoDate
}

// daysFromCivil. The only negative dividend is -400, so `| 0` and `/` agree.
function {:opaque} Days(y0: int, m: int, d: int): int
{
  var y := if m <= 2 then y0 - 1 else y0;
  var era := (if y >= 0 then y else y - 399) / 400;
  var yoe := y - era * 400;
  var doy := (153 * (m + (if m > 2 then -3 else 9)) + 2) / 5 + d - 1;
  var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy;
  era * 146097 + doe - 719468
}

// addCivilMonths(parts, 12)
function {:opaque} Add12(p: Date): Date
{
  if p.NoDate? then NoDate
  else
    var total := p.y * 12 + (p.m - 1) + 12;
    var y := total / 12;
    var m := total % 12 + 1;
    var dim := if m == 2 then (if y % 4 == 0 && (y % 100 != 0 || y % 400 == 0) then 29 else 28)
      else if m == 4 || m == 6 || m == 9 || m == 11 then 30 else 31;
    Date(y, m, if p.d < dim then p.d else dim)
}

function Two(n: int): seq<int> { [48 + n / 10 % 10, 48 + n % 10] }

// fmtIsoDate; the year is at most 10000 (9999 plus 12 months).
function {:opaque} Fmt(p: Date): OptS
{
  if p.NoDate? then NoS
  else
    var year := (if p.y >= 10000 then [48 + p.y / 10000 % 10] else []) + Two(p.y / 100) + Two(p.y);
    SomeS(year + [45] + Two(p.m) + [45] + Two(p.d))
}

predicate HasDate(v: Val) { Parse(v).Date? }
function DayNum(p: Date): int { if p.Date? then Days(p.y, p.m, p.d) else -1 }
function DayOf(v: Val): int { DayNum(Parse(v)) }
function ExpiryDay(v: Val): int { DayNum(Add12(Parse(v))) }
function Items(c: CVal): seq<Item> { if c.CArr? then c.items else [] }

function ToCtrl(c: Item): Ctrl
{
  var valid := c.id.Str? && |c.id.s| > 0 && HasDate(c.receipt);
  Ctrl(if c.id.Str? then c.id.s else [], if valid then DayOf(c.receipt) else -1, valid)
}

function Ctrls(c: CVal): seq<Ctrl>
{
  var items := Items(c);
  seq(|items|, i requires 0 <= i < |items| => ToCtrl(items[i]))
}

function CountStale(hasAsOf: bool, asOfDay: int, cs: seq<Ctrl>, i: int): int
  requires 0 <= i <= |cs|
  decreases |cs| - i
{
  if i == |cs| then 0
  else
    var c := cs[i];
    (if hasAsOf && c.valid && asOfDay - c.receiptDay > 90 then 1 else 0)
      + CountStale(hasAsOf, asOfDay, cs, i + 1)
}

function StaleFrom(hasAsOf: bool, asOfDay: int, cs: seq<Ctrl>, i: int): seq<CtrlOut>
  requires 0 <= i <= |cs|
  decreases |cs| - i
{
  if i == |cs| then []
  else
    var c := cs[i];
    var rest := StaleFrom(hasAsOf, asOfDay, cs, i + 1);
    if hasAsOf && c.valid && asOfDay - c.receiptDay > 90
      then [CtrlOut(c.id, asOfDay - c.receiptDay)] + rest
      else rest
}

function roundToCents(v: real, S: real): real
  requires S > 0.0
{
  ((v * S + 0.5).Floor as real) / S
}

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma MulLeMonoNonneg(c: real, a: real, b: real)
  requires c >= 0.0
  requires a <= b
  ensures c * a <= c * b
{
}

lemma RoundToCentsMono(v1: real, v2: real, S: real)
  requires S > 0.0
  requires v1 <= v2
  ensures roundToCents(v1, S) <= roundToCents(v2, S)
{
  MulLeMonoNonneg(S, v1, v2);
  assert v1 * S + 0.5 <= v2 * S + 0.5;
  FloorMono(v1 * S + 0.5, v2 * S + 0.5);
  assert ((v1 * S + 0.5).Floor as real) <= ((v2 * S + 0.5).Floor as real);
  assert 1.0 / S > 0.0;
  MulLeMonoNonneg(1.0 / S, (v1 * S + 0.5).Floor as real, (v2 * S + 0.5).Floor as real);
}

lemma CountStaleBounds(hasAsOf: bool, asOfDay: int, cs: seq<Ctrl>, i: int)
  requires 0 <= i <= |cs|
  ensures 0 <= CountStale(hasAsOf, asOfDay, cs, i) <= |cs| - i
  decreases |cs| - i
{
  if i < |cs| {
    CountStaleBounds(hasAsOf, asOfDay, cs, i + 1);
  }
}

lemma StaleLenIsCount(hasAsOf: bool, asOfDay: int, cs: seq<Ctrl>, i: int)
  requires 0 <= i <= |cs|
  ensures |StaleFrom(hasAsOf, asOfDay, cs, i)| == CountStale(hasAsOf, asOfDay, cs, i)
  decreases |cs| - i
{
  if i < |cs| {
    StaleLenIsCount(hasAsOf, asOfDay, cs, i + 1);
    var c := cs[i];
    if hasAsOf && c.valid && asOfDay - c.receiptDay > 90 {
      assert CountStale(hasAsOf, asOfDay, cs, i) == 1 + CountStale(hasAsOf, asOfDay, cs, i + 1);
      assert StaleFrom(hasAsOf, asOfDay, cs, i) == [CtrlOut(c.id, asOfDay - c.receiptDay)] + StaleFrom(hasAsOf, asOfDay, cs, i + 1);
    } else {
      assert CountStale(hasAsOf, asOfDay, cs, i) == CountStale(hasAsOf, asOfDay, cs, i + 1);
      assert StaleFrom(hasAsOf, asOfDay, cs, i) == StaleFrom(hasAsOf, asOfDay, cs, i + 1);
    }
  }
}

lemma StaleAllAgeGt90(hasAsOf: bool, asOfDay: int, cs: seq<Ctrl>, i: int)
  requires 0 <= i <= |cs|
  ensures forall j :: 0 <= j < |StaleFrom(hasAsOf, asOfDay, cs, i)| ==> StaleFrom(hasAsOf, asOfDay, cs, i)[j].ageDays > 90
  decreases |cs| - i
{
  if i < |cs| {
    StaleAllAgeGt90(hasAsOf, asOfDay, cs, i + 1);
    var c := cs[i];
    if hasAsOf && c.valid && asOfDay - c.receiptDay > 90 {
      assert StaleFrom(hasAsOf, asOfDay, cs, i) == [CtrlOut(c.id, asOfDay - c.receiptDay)] + StaleFrom(hasAsOf, asOfDay, cs, i + 1);
      assert c.id == StaleFrom(hasAsOf, asOfDay, cs, i)[0].id;
      assert forall j {:trigger StaleFrom(hasAsOf, asOfDay, cs, i + 1)[j]} ::
        0 <= j < |StaleFrom(hasAsOf, asOfDay, cs, i + 1)| ==>
        StaleFrom(hasAsOf, asOfDay, cs, i)[j + 1] == StaleFrom(hasAsOf, asOfDay, cs, i + 1)[j];
    } else {
      assert StaleFrom(hasAsOf, asOfDay, cs, i) == StaleFrom(hasAsOf, asOfDay, cs, i + 1);
    }
  }
}

lemma StaleZeroWhenNoAsOf(cs: seq<Ctrl>, i: int)
  requires 0 <= i <= |cs|
  ensures |StaleFrom(false, -1, cs, i)| == 0
  decreases |cs| - i
{
  if i < |cs| {
    StaleZeroWhenNoAsOf(cs, i + 1);
    assert StaleFrom(false, -1, cs, i) == StaleFrom(false, -1, cs, i + 1);
  }
}

lemma NoAsOfAnyDay(asOfDay: int, cs: seq<Ctrl>, i: int)
  requires 0 <= i <= |cs|
  ensures StaleFrom(false, asOfDay, cs, i) == StaleFrom(false, -1, cs, i)
  decreases |cs| - i
{
  if i < |cs| {
    NoAsOfAnyDay(asOfDay, cs, i + 1);
  }
}

lemma DayWitness()
  ensures Days(1970, 1, 1) == 0 && Days(0, 1, 1) == -719528 && Days(2026, 7, 14) == 20648
  ensures Days(2000, 3, 1) - Days(2000, 2, 28) == 2 && Days(1900, 3, 1) - Days(1900, 2, 28) == 1
  ensures Days(2024, 3, 1) - Days(2024, 2, 28) == 2 && Days(2024, 12, 31) - Days(2024, 1, 1) == 365
{
  reveal Days();
}

lemma Add12Witness()
  ensures Add12(Date(2024, 2, 29)) == Date(2025, 2, 28) && Add12(Date(1999, 2, 29)) == Date(2000, 2, 29)
  ensures Add12(Date(2099, 2, 29)) == Date(2100, 2, 28) && Add12(Date(2023, 2, 29)) == Date(2024, 2, 29)
  ensures Add12(Date(2026, 4, 31)) == Date(2027, 4, 30) && Add12(Date(2026, 12, 31)) == Date(2027, 12, 31)
{
  reveal Add12();
}

lemma ParseWitness()
  ensures Parse(Str([50, 48, 50, 54, 45, 49, 50, 45, 51, 49, 84])) == Date(2026, 12, 31)
  ensures Parse(Str([50, 48, 50, 54, 45, 48, 49, 45, 48, 49])) == Date(2026, 1, 1)
  ensures Parse(Str([50, 48, 50, 54, 45, 49, 51, 45, 48, 49])) == NoDate
  ensures Parse(Str([50, 48, 50, 54, 45, 48, 49, 45, 51, 50])) == NoDate
  ensures Parse(Str([50, 48, 50, 54, 45, 48, 48, 45, 48, 49])) == NoDate
  ensures Parse(Str([50, 48, 50, 54, 45, 48, 49, 45, 48, 48])) == NoDate
{
  reveal Parse();
}

lemma FmtWitness()
  ensures Fmt(Date(2026, 7, 4)) == SomeS([50, 48, 50, 54, 45, 48, 55, 45, 48, 52])
  ensures Fmt(Date(10000, 12, 31)) == SomeS([49, 48, 48, 48, 48, 45, 49, 50, 45, 51, 49])
{
  reveal Fmt();
}

lemma CtrlWitness()
  ensures !ToCtrl(Item(Str([]), Str([50, 48, 50, 54, 45, 48, 49, 45, 48, 49]))).valid
  ensures ToCtrl(Item(Str([65]), Str([50, 48, 50, 54, 45, 48, 49, 45, 48, 49]))).valid
{
  ParseWitness();
}

lemma StaleBoundaryWitness()
  ensures StaleFrom(true, 100, [Ctrl([65], 10, true)], 0) == []
  ensures StaleFrom(true, 100, [Ctrl([65], 9, true)], 0) == [CtrlOut([65], 91)]
  ensures StaleFrom(true, 100, [Ctrl([65], 9, false)], 0) == []
{
}

method TwinCompute(asOf: Val, anniv: Val, controls: CVal) returns (o: Out)
  // SPEC S1
  ensures o.staleCount == |o.stale|
  // SPEC S2
  ensures (forall i :: 0 <= i < |o.stale| ==> o.stale[i].ageDays > 90)
  // SPEC S3
  ensures 0 <= o.staleCount <= |Items(controls)|
  // SPEC S4
  ensures !HasDate(asOf) ==> o.staleCount == 0
  // SPEC S5
  ensures HasDate(asOf) && HasDate(anniv) ==> o.certExpired == (DayOf(asOf) > ExpiryDay(anniv))
  // SPEC S6
  ensures HasDate(asOf) && HasDate(anniv) ==> o.certExpiring == (!o.certExpired && ExpiryDay(anniv) - DayOf(asOf) <= 30)
  // SPEC S7
  ensures o.certExpired ==> !o.certExpiring
  // SPEC S8
  ensures o.insufficient == (|Items(controls)| == 0 && !HasDate(asOf))
  // SPEC S9
  ensures o.stale == StaleFrom(HasDate(asOf), DayOf(asOf), Ctrls(controls), 0)
  // SPEC S10
  ensures o.asOf == Fmt(Parse(asOf))
  // SPEC S11
  ensures o.certExpiry == Fmt(Add12(Parse(anniv)))
  // SPEC S12
  ensures !(HasDate(asOf) && HasDate(anniv)) ==> !o.certExpired && !o.certExpiring
{
  var hasAsOf := HasDate(asOf);
  var asOfDay := DayOf(asOf);
  var cs := Ctrls(controls);
  var stale := StaleFrom(hasAsOf, asOfDay, cs, 0);
  var expired := false;
  var expiring := false;
  if hasAsOf && HasDate(anniv) {
    var expiryDay := ExpiryDay(anniv);
    expired := asOfDay > expiryDay;
    expiring := !expired && expiryDay - asOfDay <= 30;
  }
  o := Out(Fmt(Parse(asOf)), stale, |stale|, Fmt(Add12(Parse(anniv))), expired, expiring, |Items(controls)| == 0 && !hasAsOf);

  StaleLenIsCount(hasAsOf, asOfDay, cs, 0);
  CountStaleBounds(hasAsOf, asOfDay, cs, 0);
  StaleAllAgeGt90(hasAsOf, asOfDay, cs, 0);
  if !hasAsOf {
    assert stale == StaleFrom(false, -1, cs, 0) by { NoAsOfAnyDay(asOfDay, cs, 0); }
    StaleZeroWhenNoAsOf(cs, 0);
  }
}

method TwinComputeFull(asOf: Val, anniv: Val, controls: CVal) returns (o: Out)
{
  o := TwinCompute(asOf, anniv, controls);
}

method AssertSpec(asOf: Val, anniv: Val, controls: CVal)
{
  var o := TwinCompute(asOf, anniv, controls);
  assert o.staleCount == |o.stale|;
  assert (forall i :: 0 <= i < |o.stale| ==> o.stale[i].ageDays > 90);
  assert 0 <= o.staleCount <= |Items(controls)|;
  assert !HasDate(asOf) ==> o.staleCount == 0;
  assert HasDate(asOf) && HasDate(anniv) ==> o.certExpired == (DayOf(asOf) > ExpiryDay(anniv));
  assert HasDate(asOf) && HasDate(anniv) ==> o.certExpiring == (!o.certExpired && ExpiryDay(anniv) - DayOf(asOf) <= 30);
  assert o.certExpired ==> !o.certExpiring;
  assert o.insufficient == (|Items(controls)| == 0 && !HasDate(asOf));
  assert o.stale == StaleFrom(HasDate(asOf), DayOf(asOf), Ctrls(controls), 0);
  assert o.asOf == Fmt(Parse(asOf));
  assert o.certExpiry == Fmt(Add12(Parse(anniv)));
  assert !(HasDate(asOf) && HasDate(anniv)) ==> !o.certExpired && !o.certExpiring;
}
