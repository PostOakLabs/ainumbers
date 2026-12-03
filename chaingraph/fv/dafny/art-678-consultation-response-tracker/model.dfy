// Target: art-678-consultation-response-tracker
// Dafny text-only model. Model of compute(pp)'s success-path
// output_payload over exact int, bool and seq<char>. NO float types anywhere.
// The driver performs calendar-date validation, the Hinnant days-from-civil
// difference, all input validation and the fail-closed early return. It passes
// parallel seqs ids / diffs / responded where diffs[i] = closes - as_of in
// whole days. Counts, the missed list, the least unresponded future diff and
// the verdict are decided here. The trace is assembled in the driver from the
// model's missed ids and next-day count, matching the kernel wording.
// domain_errors[] and compliance_flags are outside the pinned fields and are
// not modelled. Spec ids: S1-S5 are AGREED; CANDIDATE S6 is a derived
// implication.

const OVERALL_ATTENTION_REQUIRED: seq<char> := "ATTENTION_REQUIRED"
const OVERALL_ON_TRACK: seq<char> := "ON_TRACK"
const OVERALL_ALL_RESPONDED: seq<char> := "ALL_RESPONDED"

datatype OptInt = NoInt | Some(n: int)

function countOpen(diffs: seq<int>): int
  decreases |diffs|
{
  if |diffs| == 0 then 0 else (if diffs[0] >= 0 then 1 else 0) + countOpen(diffs[1..])
}

function countClosedUnresponded(diffs: seq<int>, resp: seq<bool>): int
  requires |diffs| == |resp|
  decreases |diffs|
{
  if |diffs| == 0 then 0
  else (if diffs[0] < 0 && !resp[0] then 1 else 0) + countClosedUnresponded(diffs[1..], resp[1..])
}

function missedIds(ids: seq<seq<char>>, diffs: seq<int>, resp: seq<bool>): seq<seq<char>>
  requires |ids| == |diffs| && |diffs| == |resp|
  decreases |ids|
{
  if |ids| == 0 then []
  else (if diffs[0] < 0 && !resp[0] then [ids[0]] else []) + missedIds(ids[1..], diffs[1..], resp[1..])
}

function minOpt(a: int, b: OptInt): OptInt
{
  if b == NoInt then Some(a) else if a < b.n then Some(a) else b
}

function nextDaysOf(diffs: seq<int>, resp: seq<bool>): OptInt
  requires |diffs| == |resp|
  decreases |diffs|
{
  if |diffs| == 0 then NoInt
  else if diffs[0] >= 0 && !resp[0] then minOpt(diffs[0], nextDaysOf(diffs[1..], resp[1..]))
  else nextDaysOf(diffs[1..], resp[1..])
}

function overallFor(ids: seq<seq<char>>, diffs: seq<int>, resp: seq<bool>): seq<char>
  requires |ids| == |diffs| && |diffs| == |resp|
{
  if |missedIds(ids, diffs, resp)| > 0 then OVERALL_ATTENTION_REQUIRED
  else if nextDaysOf(diffs, resp) != NoInt then OVERALL_ON_TRACK
  else OVERALL_ALL_RESPONDED
}

lemma MissedLength(ids: seq<seq<char>>, diffs: seq<int>, resp: seq<bool>)
  requires |ids| == |diffs| && |diffs| == |resp|
  decreases |ids|
  ensures |missedIds(ids, diffs, resp)| == countClosedUnresponded(diffs, resp)
{
  if |ids| > 0 {
    MissedLength(ids[1..], diffs[1..], resp[1..]);
  }
}

datatype Out = Out(
  open: int,
  closed__unresponded: int,
  missed: seq<seq<char>>,
  days__to__next__close: OptInt,
  overall: seq<char>
)

lemma FixtureCanonical()
  ensures countOpen([48, -4]) == 1
  ensures countClosedUnresponded([48, -4], [false, false]) == 1
  ensures missedIds(["C-1", "C-2"], [48, -4], [false, false]) == ["C-2"]
  ensures nextDaysOf([48, -4], [false, false]) == Some(48)
  ensures overallFor(["C-1", "C-2"], [48, -4], [false, false]) == OVERALL_ATTENTION_REQUIRED
{
}

lemma FixtureAllResponded()
  ensures missedIds(["A", "B"], [-33, 89], [true, true]) == []
  ensures nextDaysOf([-33, 89], [true, true]) == NoInt
  ensures overallFor(["A", "B"], [-33, 89], [true, true]) == OVERALL_ALL_RESPONDED
{
}

method TwinCompute(ids: seq<seq<char>>, diffs: seq<int>, resp: seq<bool>) returns (o: Out)
  requires |ids| == |diffs| && |diffs| == |resp|
  // SPEC S1
  ensures o.open == countOpen(diffs)
  // SPEC S2
  ensures o.closed__unresponded == countClosedUnresponded(diffs, resp)
  // SPEC S3
  ensures o.missed == missedIds(ids, diffs, resp)
  // SPEC S4
  ensures o.days__to__next__close == nextDaysOf(diffs, resp)
  // SPEC S5
  ensures o.overall == overallFor(ids, diffs, resp)
  // CANDIDATE S6
  ensures (o.overall == OVERALL_ATTENTION_REQUIRED) ==> o.closed__unresponded > 0
{
  MissedLength(ids, diffs, resp);
  o := Out(countOpen(diffs), countClosedUnresponded(diffs, resp), missedIds(ids, diffs, resp), nextDaysOf(diffs, resp), overallFor(ids, diffs, resp));
}

method AssertSpec(ids: seq<seq<char>>, diffs: seq<int>, resp: seq<bool>)
  requires |ids| == |diffs| && |diffs| == |resp|
{
  var o := TwinCompute(ids, diffs, resp);
  assert o.open == countOpen(diffs);
  assert o.closed__unresponded == countClosedUnresponded(diffs, resp);
  assert o.missed == missedIds(ids, diffs, resp);
  assert o.days__to__next__close == nextDaysOf(diffs, resp);
  assert o.overall == overallFor(ids, diffs, resp);
  assert (o.overall == OVERALL_ATTENTION_REQUIRED) ==> o.closed__unresponded > 0;
  FixtureCanonical();
  FixtureAllResponded();
  var a := TwinCompute(["C-1", "C-2"], [48, -4], [false, false]);
  assert a.open == 1;
  assert a.closed__unresponded == 1;
  assert a.missed == ["C-2"];
  assert a.days__to__next__close == Some(48);
  assert a.overall == OVERALL_ATTENTION_REQUIRED;
  var b := TwinCompute(["A", "B"], [-33, 89], [true, true]);
  assert b.open == 1;
  assert b.missed == [];
  assert b.days__to__next__close == NoInt;
  assert b.overall == OVERALL_ALL_RESPONDED;
}
