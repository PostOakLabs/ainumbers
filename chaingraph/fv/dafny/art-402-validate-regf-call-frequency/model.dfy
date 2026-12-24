// art-402-validate-regf-call-frequency: exact model of compute() for the Reg F call-frequency check.
// Strings are sequences of UTF-16 code units. Times are whole seconds.

datatype Num = NotFinite | Ratio(num: int, den: int)
datatype MStr = NoStr | Str(s: seq<int>)
datatype RawCall = RawCall(debt: MStr, ts: MStr, connected: bool)
datatype Call = mkCall(input_index: int, debt_id: seq<int>, timestamp: seq<int>, connected: bool, epoch_sec: int, valid: bool)
datatype Trip = mkTrip(input_index: int, timestamp: seq<int>, calls_in_window: int, window_start_day_offset: int)
datatype Violation = mkViolation(input_index: int, timestamp: seq<int>, prior_connected_input_index: int, days_since_conversation: int)
datatype Debt = mkDebt(debt_id: seq<int>, calls_checked: int, seven_presumption: bool, trips: seq<Trip>, quiet_presumption: bool, violations: seq<Violation>)
datatype Out = mkOut(out_of_domain: bool, debts_checked: int, debts_with_7: int, debts_with_quiet: int, debts: seq<Debt>, invalid_indices: seq<int>, tz_applied: int, window_days: int, disambiguation: string, regulatory_basis: string)

function TzOf(v: Num): int
{
  match v
  case NotFinite => 0
  case Ratio(n, d) => if d <= 0 then 0 else if n >= 0 then n / d else -((-n) / d)
}

// ── timestamp text ───────────────────────────────────────────────────────────
predicate IsSpace(c: int)
{
  (9 <= c <= 13) || c == 32 || c == 160 || c == 5760 || (8192 <= c <= 8202) || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}

function TrimLeft(s: seq<int>): seq<int>
  decreases |s|
{
  if |s| > 0 && IsSpace(s[0]) then TrimLeft(s[1..]) else s
}

function TrimRight(s: seq<int>): seq<int>
  decreases |s|
{
  if |s| > 0 && IsSpace(s[|s|-1]) then TrimRight(s[..|s|-1]) else s
}

predicate Digit(c: int) { 48 <= c <= 57 }

predicate Two(s: seq<int>, i: int)
  requires 0 <= i && i + 2 <= |s|
{
  Digit(s[i]) && Digit(s[i+1])
}

function Val2(s: seq<int>, i: int): int
  requires 0 <= i && i + 2 <= |s|
{
  (s[i] - 48) * 10 + (s[i+1] - 48)
}

// YYYY-MM-DD[T ]HH:MM with optional :SS and optional Z
predicate Shape(s: seq<int>)
{
  (|s| == 16 || |s| == 17 || |s| == 19 || |s| == 20) &&
  Two(s, 0) && Two(s, 2) && s[4] == 45 && Two(s, 5) && s[7] == 45 && Two(s, 8) &&
  (s[10] == 84 || s[10] == 32) && Two(s, 11) && s[13] == 58 && Two(s, 14) &&
  (|s| == 17 ==> s[16] == 90) &&
  (|s| >= 19 ==> s[16] == 58 && Two(s, 17)) &&
  (|s| == 20 ==> s[19] == 90)
}

function DaysFromCivil(y: int, m: int, d: int): int
{
  var yy := if m <= 2 then y - 1 else y;
  var era := yy / 400;
  var yoe := yy - era * 400;
  var doy := (153 * ((m + 9) % 12) + 2) / 5 + d - 1;
  era * 146097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719468
}

// Date.UTC: two-digit years count from 1900, month and day overflow carry over
function UtcSeconds(y: int, mo: int, d: int, h: int, mi: int, sec: int): int
{
  var year := if 0 <= y <= 99 then 1900 + y else y;
  var month0 := mo - 1;
  (DaysFromCivil(year + month0 / 12, month0 % 12 + 1, 1) + d - 1) * 86400 + h * 3600 + mi * 60 + sec
}

function Stamp(s: seq<int>): int
  requires Shape(s)
{
  UtcSeconds(Val2(s, 0) * 100 + Val2(s, 2), Val2(s, 5), Val2(s, 8), Val2(s, 11), Val2(s, 14), if |s| >= 19 then Val2(s, 17) else 0)
}

function Unspecified(): seq<int> { [85, 78, 83, 80, 69, 67, 73, 70, 73, 69, 68] }

function ParseCall(i: int, r: RawCall, tz: int): Call
{
  var id := if r.debt.Str? then r.debt.s else Unspecified();
  var ts := if r.ts.Str? then r.ts.s else [];
  var t := TrimRight(TrimLeft(ts));
  if r.ts.Str? && Shape(t) then
    mkCall(i, id, ts, r.connected, if |t| == 17 || |t| == 20 then Stamp(t) else Stamp(t) - tz * 60, true)
  else mkCall(i, id, ts, r.connected, 0, false)
}

function Parse(raw: seq<RawCall>, tz: int): seq<Call>
  ensures |Parse(raw, tz)| == |raw|
{
  seq(|raw|, i requires 0 <= i < |raw| => ParseCall(i, raw[i], tz))
}

// ── grouping and ordering ────────────────────────────────────────────────────
function leSeq(a: seq<int>, b: seq<int>): bool
  decreases |a|
{
  if |a| == 0 then true
  else if |b| == 0 then false
  else if a[0] < b[0] then true
  else if a[0] > b[0] then false
  else leSeq(a[1..], b[1..])
}

function containsSeq(s: seq<seq<int>>, x: seq<int>): bool
{
  exists i :: 0 <= i < |s| && s[i] == x
}

function distinctDebtIds(calls: seq<Call>): seq<seq<int>>
  ensures |distinctDebtIds(calls)| <= |calls|
  decreases |calls|
{
  if |calls| == 0 then []
  else if !calls[0].valid then distinctDebtIds(calls[1..])
  else
    var rest := distinctDebtIds(calls[1..]);
    if containsSeq(rest, calls[0].debt_id) then rest else [calls[0].debt_id] + rest
}

function countValidFor(calls: seq<Call>, debt: seq<int>): int
  ensures 0 <= countValidFor(calls, debt) <= |calls|
  decreases |calls|
{
  if |calls| == 0 then 0
  else (if calls[0].valid && calls[0].debt_id == debt then 1 else 0) + countValidFor(calls[1..], debt)
}

function filterCalls(calls: seq<Call>, debt: seq<int>): seq<Call>
  ensures |filterCalls(calls, debt)| == countValidFor(calls, debt)
  decreases |calls|
{
  if |calls| == 0 then []
  else if calls[0].valid && calls[0].debt_id == debt then [calls[0]] + filterCalls(calls[1..], debt)
  else filterCalls(calls[1..], debt)
}

function insertDebt(sorted: seq<seq<int>>, x: seq<int>): seq<seq<int>>
  ensures |insertDebt(sorted, x)| == |sorted| + 1
  decreases |sorted|
{
  if |sorted| == 0 then [x]
  else if leSeq(x, sorted[0]) then [x] + sorted
  else [sorted[0]] + insertDebt(sorted[1..], x)
}

function sortDebtIds(s: seq<seq<int>>): seq<seq<int>>
  ensures |sortDebtIds(s)| == |s|
  decreases |s|
{
  if |s| == 0 then [] else insertDebt(sortDebtIds(s[..|s|-1]), s[|s|-1])
}

function insertCall(sorted: seq<Call>, x: Call): seq<Call>
  ensures |insertCall(sorted, x)| == |sorted| + 1
  decreases |sorted|
{
  if |sorted| == 0 then [x]
  else if sorted[0].epoch_sec > x.epoch_sec || (sorted[0].epoch_sec == x.epoch_sec && sorted[0].input_index > x.input_index) then [x] + sorted
  else [sorted[0]] + insertCall(sorted[1..], x)
}

function sortCalls(s: seq<Call>): seq<Call>
  ensures |sortCalls(s)| == |s|
  decreases |s|
{
  if |s| == 0 then [] else insertCall(sortCalls(s[..|s|-1]), s[|s|-1])
}

function invalidIndices(calls: seq<Call>): seq<int>
  ensures |invalidIndices(calls)| <= |calls|
  decreases |calls|
{
  if |calls| == 0 then []
  else if !calls[0].valid then [calls[0].input_index] + invalidIndices(calls[1..])
  else invalidIndices(calls[1..])
}

function count7(debts: seq<Debt>): int
  ensures 0 <= count7(debts) <= |debts|
  decreases |debts|
{
  if |debts| == 0 then 0
  else (if debts[0].seven_presumption then 1 else 0) + count7(debts[1..])
}

function countQuiet(debts: seq<Debt>): int
  ensures 0 <= countQuiet(debts) <= |debts|
  decreases |debts|
{
  if |debts| == 0 then 0
  else (if debts[0].quiet_presumption then 1 else 0) + countQuiet(debts[1..])
}

function dayIndex(epoch_sec: int, tz: int): int
{
  (epoch_sec + tz * 60) / 86400
}

function Disambiguation(): string
{
  "validate_regf_call_frequency checks the declared call log against the 12 CFR 1006.14(b)(2) 7-in-7 and post-conversation quiet-period REBUTTABLE PRESUMPTIONS -- it does not determine that harassment occurred, and a debt collector may rebut either presumption with evidence under 1006.14(b)(3)."
}

function RegulatoryBasis(): string
{
  "12 CFR 1006.14(b)(2)(i) (more than seven calls within seven consecutive days per debt) and 1006.14(b)(2)(ii) (a call within seven days after a telephone conversation on that debt); presumptions are rebuttable per 1006.14(b)(3)."
}

lemma LeSeqTotal(a: seq<int>, b: seq<int>)
  ensures leSeq(a, b) || leSeq(b, a)
  decreases |a| + |b|
{
  if |a| > 0 && |b| > 0 && a[0] == b[0] {
    LeSeqTotal(a[1..], b[1..]);
  }
}

lemma LeSeqTrans(a: seq<int>, b: seq<int>, c: seq<int>)
  requires leSeq(a, b) && leSeq(b, c)
  ensures leSeq(a, c)
  decreases |a|
{
  if |a| > 0 && |b| > 0 && |c| > 0 && a[0] == b[0] && b[0] == c[0] {
    LeSeqTrans(a[1..], b[1..], c[1..]);
  }
}

lemma SortDebtIdsLength(s: seq<seq<int>>)
  ensures |sortDebtIds(s)| == |s|
{
}

lemma FilterCallsLength(calls: seq<Call>, debt: seq<int>)
  ensures |filterCalls(calls, debt)| == countValidFor(calls, debt)
{
}

lemma CountNonneg(debts: seq<Debt>)
  ensures count7(debts) >= 0 && countQuiet(debts) >= 0
{
}

lemma DayIndexFloorMono(a: int, b: int, tz: int)
  requires a <= b
  ensures dayIndex(a, tz) <= dayIndex(b, tz)
{
}

// the listed calls, stated over a debt's calls in time order
function CallsInDays(list: seq<Call>, tz: int, lo: int, hi: int, n: nat): nat
  requires n <= |list|
{
  if n == 0 then 0
  else CallsInDays(list, tz, lo, hi, n - 1) + (if lo <= dayIndex(list[n - 1].epoch_sec, tz) <= hi then 1 else 0)
}

function TripsUpTo(list: seq<Call>, tz: int, n: nat): seq<Trip>
  requires n <= |list|
{
  if n == 0 then []
  else
    var day := dayIndex(list[n - 1].epoch_sec, tz);
    var count := CallsInDays(list, tz, day - 6, day, n);
    TripsUpTo(list, tz, n - 1) + (if count > 7 then [mkTrip(list[n - 1].input_index, list[n - 1].timestamp, count, day - 6)] else [])
}

// position of the latest connected call before position n, or -1
function LastConnected(list: seq<Call>, n: nat): int
  requires n <= |list|
  ensures -1 <= LastConnected(list, n) < n
{
  if n == 0 then -1 else if list[n - 1].connected then n - 1 else LastConnected(list, n - 1)
}

function ViolationsUpTo(list: seq<Call>, tz: int, n: nat): seq<Violation>
  requires n <= |list|
{
  if n == 0 then []
  else
    var p := LastConnected(list, n - 1);
    ViolationsUpTo(list, tz, n - 1) +
      (if p >= 0 && 1 <= dayIndex(list[n - 1].epoch_sec, tz) - dayIndex(list[p].epoch_sec, tz) <= 7
       then [mkViolation(list[n - 1].input_index, list[n - 1].timestamp, list[p].input_index, dayIndex(list[n - 1].epoch_sec, tz) - dayIndex(list[p].epoch_sec, tz))]
       else [])
}

// ── order and membership of the debt ids ─────────────────────────────────────
predicate Ascending(s: seq<seq<int>>)
{
  forall i, j :: 0 <= i < j < |s| ==> s[i] != s[j] && leSeq(s[i], s[j])
}

predicate NoDup(s: seq<seq<int>>)
{
  forall i, j :: 0 <= i < j < |s| ==> s[i] != s[j]
}

lemma DistinctFacts(calls: seq<Call>)
  ensures NoDup(distinctDebtIds(calls))
  ensures forall x :: x in distinctDebtIds(calls) <==> exists c :: 0 <= c < |calls| && calls[c].valid && calls[c].debt_id == x
  decreases |calls|
{
  if |calls| > 0 {
    DistinctFacts(calls[1..]);
    var rest := distinctDebtIds(calls[1..]);
    forall x | x in rest
      ensures exists c :: 0 <= c < |calls| && calls[c].valid && calls[c].debt_id == x
    {
      var c :| 0 <= c < |calls[1..]| && calls[1..][c].valid && calls[1..][c].debt_id == x;
      assert calls[c + 1] == calls[1..][c];
    }
    forall x, c | 0 <= c < |calls| && calls[c].valid && calls[c].debt_id == x
      ensures x in distinctDebtIds(calls)
    {
      if c > 0 {
        assert calls[1..][c - 1] == calls[c];
        assert x in rest;
      }
    }
    if calls[0].valid {
      assert containsSeq(rest, calls[0].debt_id) <==> calls[0].debt_id in rest;
    }
  }
}

lemma InsertMembers(sorted: seq<seq<int>>, x: seq<int>)
  ensures multiset(insertDebt(sorted, x)) == multiset(sorted) + multiset{x}
  decreases |sorted|
{
  if |sorted| > 0 && !leSeq(x, sorted[0]) {
    InsertMembers(sorted[1..], x);
    assert sorted == [sorted[0]] + sorted[1..];
  }
}

lemma InsertAscending(sorted: seq<seq<int>>, x: seq<int>)
  requires Ascending(sorted) && x !in sorted
  ensures Ascending(insertDebt(sorted, x))
  decreases |sorted|
{
  if |sorted| > 0 {
    if leSeq(x, sorted[0]) {
      forall j | 0 <= j < |sorted|
        ensures x != sorted[j] && leSeq(x, sorted[j])
      {
        if j > 0 {
          LeSeqTrans(x, sorted[0], sorted[j]);
        }
      }
    } else {
      LeSeqTotal(x, sorted[0]);
      InsertAscending(sorted[1..], x);
      InsertMembers(sorted[1..], x);
      var rest := insertDebt(sorted[1..], x);
      forall j | 0 <= j < |rest|
        ensures sorted[0] != rest[j] && leSeq(sorted[0], rest[j])
      {
        assert rest[j] in multiset(rest);
        if rest[j] != x {
          assert rest[j] in sorted[1..];
          var k :| 0 <= k < |sorted[1..]| && sorted[1..][k] == rest[j];
          assert sorted[k + 1] == rest[j];
        }
      }
    }
  }
}

lemma SortFacts(s: seq<seq<int>>)
  requires NoDup(s)
  ensures Ascending(sortDebtIds(s))
  ensures multiset(sortDebtIds(s)) == multiset(s)
  decreases |s|
{
  if |s| > 0 {
    var init := s[..|s| - 1];
    var last := s[|s| - 1];
    SortFacts(init);
    assert s == init + [last];
    assert last !in init;
    assert last !in multiset(init);
    assert last !in sortDebtIds(init) by {
      assert last !in multiset(sortDebtIds(init));
    }
    InsertAscending(sortDebtIds(init), last);
    InsertMembers(sortDebtIds(init), last);
  }
}

opaque predicate ListsOk(calls: seq<Call>, tz: int, d: Debt)
{
  var list := sortCalls(filterCalls(calls, d.debt_id));
  d.trips == TripsUpTo(list, tz, |list|) && d.violations == ViolationsUpTo(list, tz, |list|)
}

lemma IdSetFacts(calls: seq<Call>, ids: seq<seq<int>>, debts: seq<Debt>)
  requires ids == sortDebtIds(distinctDebtIds(calls))
  requires |debts| == |ids|
  requires forall i :: 0 <= i < |debts| ==> debts[i].debt_id == ids[i]
  ensures forall i, j :: 0 <= i < j < |debts| ==> debts[i].debt_id != debts[j].debt_id && leSeq(debts[i].debt_id, debts[j].debt_id)
  ensures (set i | 0 <= i < |debts| :: debts[i].debt_id) == (set c | 0 <= c < |calls| && calls[c].valid :: calls[c].debt_id)
{
  DistinctFacts(calls);
  SortFacts(distinctDebtIds(calls));
  var have := set i | 0 <= i < |debts| :: debts[i].debt_id;
  var want := set c | 0 <= c < |calls| && calls[c].valid :: calls[c].debt_id;
  forall x
    ensures x in have <==> x in want
  {
    assert x in ids <==> x in multiset(ids);
    assert x in distinctDebtIds(calls) <==> x in multiset(distinctDebtIds(calls));
    if x in ids {
      var i :| 0 <= i < |ids| && ids[i] == x;
      assert debts[i].debt_id == x;
    }
    if x in have {
      var i :| 0 <= i < |debts| && debts[i].debt_id == x;
      assert ids[i] == x;
    }
  }
}

method TwinCompute(tzRaw: Num, raw: seq<RawCall>) returns (o: Out)
  ensures o.out_of_domain == !(-1000000000 <= TzOf(tzRaw) <= 1000000000)
  ensures o.debts_checked == |o.debts|
  ensures o.debts_with_7 == count7(o.debts)
  ensures o.debts_with_7 <= o.debts_checked
  ensures o.debts_with_quiet == countQuiet(o.debts)
  ensures o.debts_with_quiet <= o.debts_checked
  ensures o.invalid_indices == invalidIndices(Parse(raw, TzOf(tzRaw)))
  ensures o.tz_applied == TzOf(tzRaw)
  ensures o.window_days == 7
  ensures o.disambiguation == Disambiguation()
  ensures o.regulatory_basis == RegulatoryBasis()
  ensures forall i :: 0 <= i < |o.debts| ==> o.debts[i].calls_checked == countValidFor(Parse(raw, TzOf(tzRaw)), o.debts[i].debt_id)
  ensures forall i :: 0 <= i < |o.debts| ==> o.debts[i].seven_presumption == (|o.debts[i].trips| > 0)
  ensures forall i :: 0 <= i < |o.debts| ==> o.debts[i].quiet_presumption == (|o.debts[i].violations| > 0)
  ensures forall i :: 0 <= i < |o.debts| ==> |o.debts[i].trips| <= o.debts[i].calls_checked
  ensures forall i :: 0 <= i < |o.debts| ==> forall k :: 0 <= k < |o.debts[i].trips| ==> o.debts[i].trips[k].calls_in_window > 7
  ensures forall i :: 0 <= i < |o.debts| ==> forall k :: 0 <= k < |o.debts[i].violations| ==> 1 <= o.debts[i].violations[k].days_since_conversation <= 7
  ensures o.debts_checked == |distinctDebtIds(Parse(raw, TzOf(tzRaw)))|
  ensures forall i, j :: 0 <= i < j < |o.debts| ==> o.debts[i].debt_id != o.debts[j].debt_id && leSeq(o.debts[i].debt_id, o.debts[j].debt_id)
  ensures (set i | 0 <= i < |o.debts| :: o.debts[i].debt_id) == (set c | 0 <= c < |raw| && Parse(raw, TzOf(tzRaw))[c].valid :: Parse(raw, TzOf(tzRaw))[c].debt_id)
  ensures forall i :: 0 <= i < |o.debts| ==> o.debts[i].trips == TripsUpTo(sortCalls(filterCalls(Parse(raw, TzOf(tzRaw)), o.debts[i].debt_id)), TzOf(tzRaw), |sortCalls(filterCalls(Parse(raw, TzOf(tzRaw)), o.debts[i].debt_id))|)
  ensures forall i :: 0 <= i < |o.debts| ==> o.debts[i].violations == ViolationsUpTo(sortCalls(filterCalls(Parse(raw, TzOf(tzRaw)), o.debts[i].debt_id)), TzOf(tzRaw), |sortCalls(filterCalls(Parse(raw, TzOf(tzRaw)), o.debts[i].debt_id))|)
{
  hide *;
  reveal TripsUpTo, CallsInDays, ViolationsUpTo, LastConnected;
  var tz := TzOf(tzRaw);
  var calls := Parse(raw, tz);
  var inv := invalidIndices(calls);
  var dIds := sortDebtIds(distinctDebtIds(calls));
  var debts: seq<Debt> := [];
  var di := 0;
  while di < |dIds|
    invariant 0 <= di <= |dIds|
    invariant |debts| == di
    invariant forall i :: 0 <= i < di ==> debts[i].debt_id == dIds[i]
    invariant forall i :: 0 <= i < di ==> ListsOk(calls, tz, debts[i])
    invariant forall i :: 0 <= i < di ==> debts[i].calls_checked == countValidFor(calls, debts[i].debt_id)
    invariant forall i :: 0 <= i < di ==> debts[i].seven_presumption == (|debts[i].trips| > 0)
    invariant forall i :: 0 <= i < di ==> debts[i].quiet_presumption == (|debts[i].violations| > 0)
    invariant forall i :: 0 <= i < di ==> |debts[i].trips| <= debts[i].calls_checked
    invariant forall i :: 0 <= i < di ==> forall k :: 0 <= k < |debts[i].trips| ==> debts[i].trips[k].calls_in_window > 7
    invariant forall i :: 0 <= i < di ==> forall k :: 0 <= k < |debts[i].violations| ==> 1 <= debts[i].violations[k].days_since_conversation <= 7
  {
    var did := dIds[di];
    var list := sortCalls(filterCalls(calls, did));

    var trips: seq<Trip> := [];
    var k := 0;
    while k < |list|
      invariant 0 <= k <= |list|
      invariant |trips| <= k
      invariant trips == TripsUpTo(list, tz, k)
      invariant forall t :: 0 <= t < |trips| ==> trips[t].calls_in_window > 7
    {
      var day := dayIndex(list[k].epoch_sec, tz);
      var windowStart := day - 6;
      var count := 0;
      var l := 0;
      while l <= k
        invariant 0 <= l <= k + 1
        invariant count == CallsInDays(list, tz, windowStart, day, l)
      {
        var d2 := dayIndex(list[l].epoch_sec, tz);
        if windowStart <= d2 <= day {
          count := count + 1;
        }
        l := l + 1;
      }
      if count > 7 {
        trips := trips + [mkTrip(list[k].input_index, list[k].timestamp, count, windowStart)];
      }
      k := k + 1;
    }

    var violations: seq<Violation> := [];
    k := 0;
    while k < |list|
      invariant 0 <= k <= |list|
      invariant forall t :: 0 <= t < |violations| ==> 1 <= violations[t].days_since_conversation <= 7
      invariant violations == ViolationsUpTo(list, tz, k)
    {
      var priorDay := 0;
      var priorIdx := -1;
      var found := false;
      var j := k - 1;
      while j >= 0 && !found
        invariant -1 <= j < k
        invariant !found ==> LastConnected(list, k) == LastConnected(list, j + 1)
        invariant found ==> LastConnected(list, k) >= 0 && priorDay == dayIndex(list[LastConnected(list, k)].epoch_sec, tz) && priorIdx == list[LastConnected(list, k)].input_index
      {
        if list[j].connected {
          priorDay := dayIndex(list[j].epoch_sec, tz);
          priorIdx := list[j].input_index;
          found := true;
        }
        j := j - 1;
      }
      if found {
        var gap := dayIndex(list[k].epoch_sec, tz) - priorDay;
        if 1 <= gap <= 7 {
          violations := violations + [mkViolation(list[k].input_index, list[k].timestamp, priorIdx, gap)];
        }
      }
      k := k + 1;
    }

    var entry := mkDebt(did, |list|, |trips| > 0, trips, |violations| > 0, violations);
    assert ListsOk(calls, tz, entry) by { reveal ListsOk(); }
    debts := debts + [entry];
    di := di + 1;
  }

  IdSetFacts(calls, dIds, debts);
  forall i | 0 <= i < |debts|
    ensures debts[i].trips == TripsUpTo(sortCalls(filterCalls(calls, debts[i].debt_id)), tz, |sortCalls(filterCalls(calls, debts[i].debt_id))|)
    ensures debts[i].violations == ViolationsUpTo(sortCalls(filterCalls(calls, debts[i].debt_id)), tz, |sortCalls(filterCalls(calls, debts[i].debt_id))|)
  {
    reveal ListsOk();
  }
  var ood := !(-1000000000 <= tz <= 1000000000);
  o := mkOut(ood, |debts|, count7(debts), countQuiet(debts), debts, inv, tz, 7, Disambiguation(), RegulatoryBasis());
}

method TwinComputeFull(tzRaw: Num, raw: seq<RawCall>) returns (o: Out)
{
  o := TwinCompute(tzRaw, raw);
}

method AssertSpec(tzRaw: Num, raw: seq<RawCall>)
{
  hide *;
  var o := TwinCompute(tzRaw, raw);
  assert o.out_of_domain == !(-1000000000 <= TzOf(tzRaw) <= 1000000000);
  assert o.debts_checked == |o.debts|;
  assert o.debts_with_7 == count7(o.debts);
  assert o.debts_with_7 <= o.debts_checked;
  assert o.debts_with_quiet == countQuiet(o.debts);
  assert o.debts_with_quiet <= o.debts_checked;
  assert o.invalid_indices == invalidIndices(Parse(raw, TzOf(tzRaw)));
  assert o.tz_applied == TzOf(tzRaw);
  assert o.window_days == 7;
  assert o.disambiguation == Disambiguation();
  assert o.regulatory_basis == RegulatoryBasis();
  assert forall i :: 0 <= i < |o.debts| ==> o.debts[i].calls_checked == countValidFor(Parse(raw, TzOf(tzRaw)), o.debts[i].debt_id);
  assert forall i :: 0 <= i < |o.debts| ==> o.debts[i].seven_presumption == (|o.debts[i].trips| > 0);
  assert forall i :: 0 <= i < |o.debts| ==> o.debts[i].quiet_presumption == (|o.debts[i].violations| > 0);
  assert forall i :: 0 <= i < |o.debts| ==> |o.debts[i].trips| <= o.debts[i].calls_checked;
  assert forall i :: 0 <= i < |o.debts| ==> forall k :: 0 <= k < |o.debts[i].trips| ==> o.debts[i].trips[k].calls_in_window > 7;
  assert forall i :: 0 <= i < |o.debts| ==> forall k :: 0 <= k < |o.debts[i].violations| ==> 1 <= o.debts[i].violations[k].days_since_conversation <= 7;
  assert o.debts_checked == |distinctDebtIds(Parse(raw, TzOf(tzRaw)))|;
  assert forall i, j :: 0 <= i < j < |o.debts| ==> o.debts[i].debt_id != o.debts[j].debt_id && leSeq(o.debts[i].debt_id, o.debts[j].debt_id);
  assert (set i | 0 <= i < |o.debts| :: o.debts[i].debt_id) == (set c | 0 <= c < |raw| && Parse(raw, TzOf(tzRaw))[c].valid :: Parse(raw, TzOf(tzRaw))[c].debt_id);
  assert forall i :: 0 <= i < |o.debts| ==> o.debts[i].trips == TripsUpTo(sortCalls(filterCalls(Parse(raw, TzOf(tzRaw)), o.debts[i].debt_id)), TzOf(tzRaw), |sortCalls(filterCalls(Parse(raw, TzOf(tzRaw)), o.debts[i].debt_id))|);
  assert forall i :: 0 <= i < |o.debts| ==> o.debts[i].violations == ViolationsUpTo(sortCalls(filterCalls(Parse(raw, TzOf(tzRaw)), o.debts[i].debt_id)), TzOf(tzRaw), |sortCalls(filterCalls(Parse(raw, TzOf(tzRaw)), o.debts[i].debt_id))|);
}
