// Target: art-397-lint-trace-cat-reports
// Mechanical proof model; no human wrote the spec.
// Mechanical proof model; no human wrote the spec.
//
// compute(pp) modeled over exact values: timestamps are int minutes since the
// Unix epoch (floor), counts/minutes are int, CAT quantity/strike are exact
// real, strings are seq<char>. NO float types. Deadline null is the int
// sentinel -1; timely=null/late=null map to false/0 for that sentinel.
// Terms: minute_of_day = m % 1440, day_index = m / 1440; UTC 1970-01-01 was
// Thursday (dow 4), so dow = (day_index + 4) % 7.

function Max0(x: int): int
{
  if x >= 0 then x else 0
}

function ContainsInt(xs: seq<int>, v: int): bool
  decreases |xs|
{
  if |xs| == 0 then false else xs[0] == v || ContainsInt(xs[1..], v)
}

function IsTradingDay(day: int, weekendDays: seq<int>, holidays: seq<int>): bool
{
  !ContainsInt(weekendDays, (day + 4) % 7) && !ContainsInt(holidays, day)
}

function NextTradingDayStart(fromDay: int, weekendDays: seq<int>, holidays: seq<int>, startMin: int, i: int): int
  decreases 30 - i
{
  if i >= 30 then -1
  else if IsTradingDay(fromDay + 1 + i, weekendDays, holidays) then (fromDay + 1 + i) * 1440 + startMin
  else NextTradingDayStart(fromDay, weekendDays, holidays, startMin, i + 1)
}

function DeadlineFromNext(nextStart: int, windowMin: int): int
{
  if nextStart < 0 then -1 else nextStart + windowMin
}

function {:opaque} RoundHalfUp(v: real): int
{
  (v + 0.5).Floor
}

datatype CatEvent = CatEvent(
  isOption: bool,
  missing: int,
  quantityGiven: bool,
  quantity: real,
  tsGiven: bool,
  tsParseable: bool,
  strikeGiven: bool,
  strike: real
)

function StructValid(e: CatEvent): bool
{
  e.missing == 0 &&
  (!e.quantityGiven || e.quantity > 0.0) &&
  (!e.tsGiven || e.tsParseable) &&
  (!e.isOption || !e.strikeGiven || e.strike > 0.0)
}

function CountValid(events: seq<CatEvent>, i: int): int
  decreases |events| - i
{
  if i < 0 || i >= |events| then 0
  else (if StructValid(events[i]) then 1 else 0) + CountValid(events, i + 1)
}

datatype EventResult = EventResult(
  index: int,
  isOption: bool,
  structurallyValid: bool
)

function BuildResults(events: seq<CatEvent>, i: int): seq<EventResult>
  decreases |events| - i
{
  if i < 0 || i >= |events| then []
  else [EventResult(i, events[i].isOption, StructValid(events[i]))] + BuildResults(events, i + 1)
}

datatype Out = Out(
  validTimestamps: bool,
  deadlineMin: int,
  timely: bool,
  lateByMinutes: int,
  windowMin: int,
  calendarVersion: seq<char>,
  catChecked: int,
  catValid: int,
  catInvalid: int,
  eventResults: seq<EventResult>
)

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma RoundHalfUpMono(a: real, b: real)
  requires a <= b
  ensures RoundHalfUp(a) <= RoundHalfUp(b)
{
  reveal RoundHalfUp();
  assert a + 0.5 <= b + 0.5;
  FloorMono(a + 0.5, b + 0.5);
}

lemma CountValidNonneg(events: seq<CatEvent>, i: int)
  requires 0 <= i <= |events|
  ensures 0 <= CountValid(events, i) <= |events| - i
  decreases |events| - i
{
  if i < |events| {
    CountValidNonneg(events, i + 1);
  }
}

lemma BuildResultsLen(events: seq<CatEvent>, i: int)
  requires 0 <= i <= |events|
  ensures |BuildResults(events, i)| == |events| - i
  decreases |events| - i
{
  if i < |events| {
    BuildResultsLen(events, i + 1);
  }
}

lemma BuildResultsAt(events: seq<CatEvent>, i: int, k: int)
  requires 0 <= i < |events|
  requires 0 <= k <= i
  ensures i - k < |BuildResults(events, k)|
  ensures BuildResults(events, k)[i - k] == EventResult(i, events[i].isOption, StructValid(events[i]))
  decreases i - k
{
  if k < i {
    BuildResultsAt(events, i, k + 1);
  }
}

method TwinCompute(
  executionMin: int,
  reportMin: int,
  windowMin: int,
  startMin: int,
  endMin: int,
  weekendDays: seq<int>,
  holidays: seq<int>,
  calendarVersion: seq<char>,
  events: seq<CatEvent>
) returns (o: Out)
  requires executionMin >= 0
  requires reportMin >= 0
  requires windowMin >= 0
  requires startMin >= 0
  requires endMin < 1440
  requires startMin <= endMin
  // SPEC S1
  ensures o.validTimestamps
  // SPEC S2
  ensures o.windowMin == windowMin && o.windowMin >= 0
  // SPEC S3
  ensures IsTradingDay(executionMin / 1440, weekendDays, holidays) && executionMin % 1440 >= startMin && executionMin % 1440 <= endMin && executionMin % 1440 + windowMin <= endMin ==> o.deadlineMin == executionMin + windowMin
  // SPEC S4
  ensures IsTradingDay(executionMin / 1440, weekendDays, holidays) && executionMin % 1440 >= startMin && executionMin % 1440 <= endMin && executionMin % 1440 + windowMin > endMin ==> o.deadlineMin == DeadlineFromNext(NextTradingDayStart(executionMin / 1440, weekendDays, holidays, startMin, 0), windowMin)
  // SPEC S5
  ensures !(IsTradingDay(executionMin / 1440, weekendDays, holidays) && executionMin % 1440 >= startMin && executionMin % 1440 <= endMin) ==> o.deadlineMin == DeadlineFromNext(NextTradingDayStart(executionMin / 1440, weekendDays, holidays, startMin, 0), windowMin)
  // SPEC S6
  ensures o.deadlineMin >= 0 ==> o.timely == (reportMin <= o.deadlineMin)
  // SPEC S7
  ensures o.deadlineMin >= 0 ==> o.lateByMinutes == Max0(reportMin - o.deadlineMin)
  // SPEC S15
  ensures o.lateByMinutes >= 0
  // SPEC S8
  ensures o.catChecked == |events|
  // SPEC S9
  ensures o.catValid == CountValid(events, 0)
  // SPEC S10
  ensures o.catInvalid == |events| - o.catValid
  // SPEC S11
  ensures |o.eventResults| == |events|
  // SPEC S12
  ensures forall i :: 0 <= i < |events| ==> o.eventResults[i].isOption == events[i].isOption
  // SPEC S13
  ensures forall i :: 0 <= i < |events| ==> o.eventResults[i].structurallyValid == StructValid(events[i])
  // CANDIDATE S16
  ensures o.calendarVersion == calendarVersion
{
  var day := executionMin / 1440;
  var modDay := executionMin % 1440;
  var inHours := IsTradingDay(day, weekendDays, holidays) && modDay >= startMin && modDay <= endMin;
  var deadline: int := -1;
  if inHours {
    if modDay + windowMin <= endMin {
      deadline := executionMin + windowMin;
    } else {
      deadline := DeadlineFromNext(NextTradingDayStart(day, weekendDays, holidays, startMin, 0), windowMin);
    }
  } else {
    deadline := DeadlineFromNext(NextTradingDayStart(day, weekendDays, holidays, startMin, 0), windowMin);
  }
  var timely := deadline >= 0 && reportMin <= deadline;
  var lateBy := if deadline >= 0 then Max0(reportMin - deadline) else 0;
  var valid := CountValid(events, 0);
  var results := BuildResults(events, 0);
  BuildResultsLen(events, 0);
  forall i | 0 <= i < |events| {
    BuildResultsAt(events, i, 0);
  }
  o := Out(true, deadline, timely, lateBy, windowMin, calendarVersion, |events|, valid, |events| - valid, results);
}

method AssertDeadlineWithin(executionMin: int, reportMin: int, windowMin: int, startMin: int, endMin: int, weekendDays: seq<int>, holidays: seq<int>, events: seq<CatEvent>)
  requires executionMin >= 0 && reportMin >= 0 && windowMin >= 0
  requires startMin >= 0 && endMin < 1440 && startMin <= endMin
{
  var o := TwinCompute(executionMin, reportMin, windowMin, startMin, endMin, weekendDays, holidays, "finra-2026-standard", events);
  assert IsTradingDay(executionMin / 1440, weekendDays, holidays) && executionMin % 1440 >= startMin && executionMin % 1440 <= endMin && executionMin % 1440 + windowMin <= endMin ==> o.deadlineMin == executionMin + windowMin;
}

method AssertDeadlineRollover(executionMin: int, reportMin: int, windowMin: int, startMin: int, endMin: int, weekendDays: seq<int>, holidays: seq<int>, events: seq<CatEvent>)
  requires executionMin >= 0 && reportMin >= 0 && windowMin >= 0
  requires startMin >= 0 && endMin < 1440 && startMin <= endMin
{
  var o := TwinCompute(executionMin, reportMin, windowMin, startMin, endMin, weekendDays, holidays, "finra-2026-standard", events);
  assert IsTradingDay(executionMin / 1440, weekendDays, holidays) && executionMin % 1440 >= startMin && executionMin % 1440 <= endMin && executionMin % 1440 + windowMin > endMin ==> o.deadlineMin == DeadlineFromNext(NextTradingDayStart(executionMin / 1440, weekendDays, holidays, startMin, 0), windowMin);
  assert !(IsTradingDay(executionMin / 1440, weekendDays, holidays) && executionMin % 1440 >= startMin && executionMin % 1440 <= endMin) ==> o.deadlineMin == DeadlineFromNext(NextTradingDayStart(executionMin / 1440, weekendDays, holidays, startMin, 0), windowMin);
}

method AssertTimeliness(executionMin: int, reportMin: int, windowMin: int, startMin: int, endMin: int, weekendDays: seq<int>, holidays: seq<int>, events: seq<CatEvent>)
  requires executionMin >= 0 && reportMin >= 0 && windowMin >= 0
  requires startMin >= 0 && endMin < 1440 && startMin <= endMin
{
  var o := TwinCompute(executionMin, reportMin, windowMin, startMin, endMin, weekendDays, holidays, "finra-2026-standard", events);
  assert o.validTimestamps;
  assert o.windowMin == windowMin && o.windowMin >= 0;
  assert o.deadlineMin >= 0 ==> o.timely == (reportMin <= o.deadlineMin);
  assert o.deadlineMin >= 0 ==> o.lateByMinutes == Max0(reportMin - o.deadlineMin);
  assert o.lateByMinutes >= 0;
}

method AssertCatCounts(executionMin: int, reportMin: int, windowMin: int, startMin: int, endMin: int, weekendDays: seq<int>, holidays: seq<int>, events: seq<CatEvent>)
  requires executionMin >= 0 && reportMin >= 0 && windowMin >= 0
  requires startMin >= 0 && endMin < 1440 && startMin <= endMin
{
  var o := TwinCompute(executionMin, reportMin, windowMin, startMin, endMin, weekendDays, holidays, "finra-2026-standard", events);
  assert o.catChecked == |events|;
  assert o.catValid == CountValid(events, 0);
  assert o.catInvalid == |events| - o.catValid;
  assert |o.eventResults| == |events|;
}

method AssertCatPerEvent(executionMin: int, reportMin: int, windowMin: int, startMin: int, endMin: int, weekendDays: seq<int>, holidays: seq<int>, events: seq<CatEvent>)
  requires executionMin >= 0 && reportMin >= 0 && windowMin >= 0
  requires startMin >= 0 && endMin < 1440 && startMin <= endMin
{
  var o := TwinCompute(executionMin, reportMin, windowMin, startMin, endMin, weekendDays, holidays, "finra-2026-standard", events);
  assert forall i :: 0 <= i < |events| ==> o.eventResults[i].isOption == events[i].isOption;
  assert forall i :: 0 <= i < |events| ==> o.eventResults[i].structurallyValid == StructValid(events[i]);
}

method AssertCalendarEcho(executionMin: int, reportMin: int, windowMin: int, startMin: int, endMin: int, weekendDays: seq<int>, holidays: seq<int>, events: seq<CatEvent>, version: seq<char>)
  requires executionMin >= 0 && reportMin >= 0 && windowMin >= 0
  requires startMin >= 0 && endMin < 1440 && startMin <= endMin
{
  var o := TwinCompute(executionMin, reportMin, windowMin, startMin, endMin, weekendDays, holidays, version, events);
  assert o.calendarVersion == version;
}
