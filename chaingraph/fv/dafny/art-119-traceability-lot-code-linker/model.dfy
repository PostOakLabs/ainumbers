// Model of the traceability lot code linker: links each event to the one before it by
// lot code equality, records transformations, and lists the breaks. No reals.
//
// Input: the events value, tagged. EventsAbsent stands for a missing list and for any
// value that is not an array (the kernel fails on the latter). Each field of an event is
// tagged by its JavaScript type. A number carries its text form, so that equal numbers
// compare equal; an object or array carries a reference used only to echo it back, and is
// never equal to another value.
//
// Output: Out(lineage, breaks, depth) where lineage is the per-step record
// {step, cte, tlc, linked, new_lot_minted}, breaks is the per-break record
// {index, tlc, expected_prev, got}, and depth is events.length. The kernel's
// compliance_flags (TLC_LINEAGE_ASSESSED plus INTACT/BROKEN) is a deterministic
// function of breaks and lives outside output_payload; it is not modeled or
// compared, exactly as in the ART118 model.

datatype MaybeStr = Absent | Null | PresentString(s: seq<char>) | Num(key: seq<char>, slot: int) | Flag(b: bool) | Obj(ref: int)

datatype Event = Event(
  cte: MaybeStr,
  tlc: MaybeStr,
  prev_tlc: MaybeStr
)

datatype LineageStep = LineageStep(
  step: int,
  cte: MaybeStr,
  tlc: MaybeStr,
  linked: bool,
  new_lot_minted: bool
)

datatype Break = Break(
  index: int,
  tlc: MaybeStr,
  expected_prev: MaybeStr,
  got: MaybeStr
)

datatype Out = Out(
  lineage: seq<LineageStep>,
  breaks: seq<Break>,
  depth: int
)

// JavaScript strict equality on two field values.
function SameStr(a: MaybeStr, b: MaybeStr): bool {
  match a
  case Absent => b.Absent?
  case Null => b.Null?
  case PresentString(x) => b.PresentString? && b.s == x
  case Num(k, _) => b.Num? && b.key == k
  case Flag(f) => b.Flag? && b.b == f
  case Obj(_) => false
}

datatype RawEvents = EventsAbsent | EventsArray(items: seq<Event>)

function EventsOf(raw: RawEvents): seq<Event> {
  if raw.EventsArray? then raw.items else []
}

// The kernel's linked flag: step 0 always links; later steps link iff prev_tlc
// equals the immediately preceding tlc (JS string equality; anything that is
// not a matching string is false).
function LinkedAt(events: seq<Event>, i: int): bool
  requires 0 <= i < |events|
  decreases i
{
  if i == 0 then true
  else SameStr(events[i].prev_tlc, events[i - 1].tlc)
}

// The kernel's new_lot_minted flag: true exactly for CTE type
// "transformation".
function IsTransformation(e: Event): bool {
  SameStr(e.cte, PresentString("transformation"))
}

// A break exists exactly at an index i in (0, |events|) that neither links
// nor is a transformation; the kernel never pushes a break at index 0.
function IsBreakIndex(events: seq<Event>, i: int): bool
  requires 0 <= i < |events|
{
  i > 0 && !LinkedAt(events, i) && !IsTransformation(events[i])
}

function LineageStepAt(events: seq<Event>, i: int): LineageStep
  requires 0 <= i < |events|
{
  LineageStep(i, events[i].cte, events[i].tlc, LinkedAt(events, i), IsTransformation(events[i]))
}

function BreakAt(events: seq<Event>, i: int): Break
  requires 0 < i < |events|
  requires IsBreakIndex(events, i)
{
  Break(i, events[i].tlc, events[i - 1].tlc, events[i].prev_tlc)
}

// Prefix of length i of the lineage (steps 0..i-1, in order).
function ComputedLineage(events: seq<Event>, i: int): seq<LineageStep>
  requires 0 <= i <= |events|
  decreases i
{
  if i == 0 then []
  else ComputedLineage(events, i - 1) + [LineageStepAt(events, i - 1)]
}

// Prefix of length i of the break list (breaks at indices 0..i-1, in order).
function ComputedBreaks(events: seq<Event>, i: int): seq<Break>
  requires 0 <= i <= |events|
  decreases i
{
  if i == 0 then []
  else if IsBreakIndex(events, i - 1)
    then ComputedBreaks(events, i - 1) + [BreakAt(events, i - 1)]
    else ComputedBreaks(events, i - 1)
}

lemma LineageLen(events: seq<Event>, i: int)
  requires 0 <= i <= |events|
  ensures |ComputedLineage(events, i)| == i
  decreases i
{
  if i > 0 {
    LineageLen(events, i - 1);
  }
}

function CountBreaks(events: seq<Event>, i: int): int
  requires 0 <= i <= |events|
  ensures CountBreaks(events, i) >= 0
  decreases i
{
  if i == 0 then 0
  else (if IsBreakIndex(events, i - 1) then 1 else 0) + CountBreaks(events, i - 1)
}

lemma CountBreaksEq(events: seq<Event>, i: int)
  requires 0 <= i <= |events|
  ensures |ComputedBreaks(events, i)| == CountBreaks(events, i)
  decreases i
{
  if i > 0 {
    CountBreaksEq(events, i - 1);
  }
}

lemma NoBreaksWhenEmpty(events: seq<Event>, i: int)
  requires 0 <= i <= |events|
  requires CountBreaks(events, i) == 0
  ensures forall k :: 0 <= k < i ==> (k == 0 || LinkedAt(events, k) || IsTransformation(events[k]))
  decreases i
{
  if i == 0 {
  } else if IsBreakIndex(events, i - 1) {
    assert CountBreaks(events, i) == 1 + CountBreaks(events, i - 1);
    assert CountBreaks(events, i - 1) >= 0;
    assert false;
  } else {
    NoBreaksWhenEmpty(events, i - 1);
    NotBreakGivesLink(events, i - 1);
    assert i - 1 == 0 || LinkedAt(events, i - 1) || IsTransformation(events[i - 1]);
    assert forall k :: 0 <= k < i ==> (k == 0 || LinkedAt(events, k) || IsTransformation(events[k]));
  }
}

lemma NotBreakGivesLink(events: seq<Event>, k: int)
  requires 0 <= k < |events|
  requires !IsBreakIndex(events, k)
  ensures k == 0 || LinkedAt(events, k) || IsTransformation(events[k])
{
  reveal IsBreakIndex;
}

lemma BreaksEmptyClean(events: seq<Event>)
  ensures ComputedBreaks(events, |events|) == [] ==>
    forall k :: 0 < k < |events| ==> (LinkedAt(events, k) || IsTransformation(events[k]))
{
  if ComputedBreaks(events, |events|) == [] {
    CountBreaksEq(events, |events|);
    assert |ComputedBreaks(events, |events|)| == 0;
    assert CountBreaks(events, |events|) == 0;
    NoBreaksWhenEmpty(events, |events|);
  }
}

method TwinCompute(events: seq<Event>) returns (o: Out)
  // S1
  ensures o.depth == |events|
  // S2
  ensures |o.lineage| == |events|
  // S3
  ensures forall i :: 0 <= i < |o.lineage| ==> o.lineage[i].step == i
  // S4
  ensures forall i :: 0 <= i < |o.lineage| ==> o.lineage[i].cte == events[i].cte && o.lineage[i].tlc == events[i].tlc
  // S5
  ensures forall i :: 0 <= i < |o.lineage| ==> o.lineage[i].linked == LinkedAt(events, i)
  // S6
  ensures forall i :: 0 <= i < |o.lineage| ==> o.lineage[i].new_lot_minted == IsTransformation(events[i])
  // S7
  ensures o.breaks == ComputedBreaks(events, |events|)
  // S8
  ensures o.breaks == [] ==> forall i :: 0 < i < |events| ==> (LinkedAt(events, i) || IsTransformation(events[i]))
{
  var lineage := [];
  var breaks := [];
  var i := 0;
  while i < |events|
    invariant 0 <= i <= |events|
    invariant |lineage| == i
    invariant lineage == ComputedLineage(events, i)
    invariant breaks == ComputedBreaks(events, i)
    invariant forall k :: 0 <= k < i ==> lineage[k] == LineageStepAt(events, k)
    decreases |events| - i
  {
    lineage := lineage + [LineageStepAt(events, i)];
    if IsBreakIndex(events, i) {
      breaks := breaks + [BreakAt(events, i)];
    }
    i := i + 1;
  }
  LineageLen(events, |events|);
  BreaksEmptyClean(events);
  o := Out(lineage, breaks, |events|);
}

method TwinComputeFull(raw: RawEvents) returns (o: Out)
{
  o := TwinCompute(EventsOf(raw));
}

// Concrete witnesses and the specification check.

// Linked witness: three steps on TLC-001; step 0 links by construction, steps
// 1 and 2 link to the previous TLC; no breaks.
function WitnessLinked(): seq<Event> {
  [
    Event(PresentString("harvesting"), PresentString("TLC-001"), Null),
    Event(PresentString("shipping"), PresentString("TLC-001"), PresentString("TLC-001")),
    Event(PresentString("receiving"), PresentString("TLC-001"), PresentString("TLC-001"))
  ]
}

// Broken witness: step 1 has TLC-002 but prev_tlc TLC-WRONG; one break at
// index 1, with expected_prev TLC-001 and got TLC-WRONG.
function WitnessBroken(): seq<Event> {
  [
    Event(PresentString("harvesting"), PresentString("TLC-001"), Null),
    Event(PresentString("shipping"), PresentString("TLC-002"), PresentString("TLC-WRONG"))
  ]
}

// Transformation witness: step 1 is a transformation with a wrong prev_tlc, so
// it does not link but mints a new lot and is exempt from breaks; step 2 links
// to the new TLC. No breaks.
function WitnessTransformation(): seq<Event> {
  [
    Event(PresentString("harvesting"), PresentString("TLC-001"), Null),
    Event(PresentString("transformation"), PresentString("TLC-002"), PresentString("TLC-WRONG")),
    Event(PresentString("receiving"), PresentString("TLC-002"), PresentString("TLC-002"))
  ]
}

method WitnessExamples()
{
  // Linked witness: all three steps link, no breaks, depth/lineage 3.
  var linked := WitnessLinked();
  var o1 := TwinCompute(linked);
  // S1: depth is the event count.
  assert o1.depth == 3;
  assert o1.depth == |linked|;
  // S2: one lineage entry per event.
  assert |o1.lineage| == 3;
  assert |o1.lineage| == |linked|;
  // S3: step indices are 0..2.
  assert forall i :: 0 <= i < |o1.lineage| ==> o1.lineage[i].step == i;
  // S4: cte/tlc are echoed per step.
  assert forall i :: 0 <= i < |o1.lineage| ==> o1.lineage[i].cte == linked[i].cte && o1.lineage[i].tlc == linked[i].tlc;
  // S5: every step links (step 0 by construction, 1 and 2 by TLC equality).
  assert forall i :: 0 <= i < |o1.lineage| ==> o1.lineage[i].linked == LinkedAt(linked, i);
  assert o1.lineage[0].linked == true;
  assert o1.lineage[1].linked == true;
  assert o1.lineage[2].linked == true;
  // S6: no transformation, so no new lot is minted.
  assert forall i :: 0 <= i < |o1.lineage| ==> o1.lineage[i].new_lot_minted == IsTransformation(linked[i]);
  assert o1.lineage[0].new_lot_minted == false;
  assert o1.lineage[1].new_lot_minted == false;
  assert o1.lineage[2].new_lot_minted == false;
  // S7: the break list is the computed break list, and it is empty.
  assert o1.breaks == ComputedBreaks(linked, |linked|);
  assert o1.breaks == [];
  // S8: empty breaks implies every positive-index step links or transforms.
  assert o1.breaks == [] ==> forall i :: 0 < i < |linked| ==> (LinkedAt(linked, i) || IsTransformation(linked[i]));

  // Broken witness: two steps, one break at index 1.
  var broken := WitnessBroken();
  var o2 := TwinCompute(broken);
  // S1
  assert o2.depth == 2;
  assert o2.depth == |broken|;
  // S2
  assert |o2.lineage| == 2;
  assert |o2.lineage| == |broken|;
  // S3
  assert forall i :: 0 <= i < |o2.lineage| ==> o2.lineage[i].step == i;
  // S4
  assert forall i :: 0 <= i < |o2.lineage| ==> o2.lineage[i].cte == broken[i].cte && o2.lineage[i].tlc == broken[i].tlc;
  // S5: step 0 links, step 1 does not (TLC-WRONG != TLC-001).
  assert forall i :: 0 <= i < |o2.lineage| ==> o2.lineage[i].linked == LinkedAt(broken, i);
  assert o2.lineage[0].linked == true;
  assert o2.lineage[1].linked == false;
  // S6: neither step is a transformation.
  assert forall i :: 0 <= i < |o2.lineage| ==> o2.lineage[i].new_lot_minted == IsTransformation(broken[i]);
  assert o2.lineage[0].new_lot_minted == false;
  assert o2.lineage[1].new_lot_minted == false;
  // S7: the single break at index 1 with the exact echoed fields.
  assert o2.breaks == ComputedBreaks(broken, |broken|);
  assert o2.breaks == [Break(1, PresentString("TLC-002"), PresentString("TLC-001"), PresentString("TLC-WRONG"))];
  // S8: antecedent false (breaks != []), implication holds.
  assert o2.breaks == [] ==> forall i :: 0 < i < |broken| ==> (LinkedAt(broken, i) || IsTransformation(broken[i]));

  // Transformation witness: three steps, the transformation does not link but
  // mints a new lot and is not a break; step 2 links; no breaks.
  var trans := WitnessTransformation();
  var o3 := TwinCompute(trans);
  // S1
  assert o3.depth == 3;
  assert o3.depth == |trans|;
  // S2
  assert |o3.lineage| == 3;
  assert |o3.lineage| == |trans|;
  // S3
  assert forall i :: 0 <= i < |o3.lineage| ==> o3.lineage[i].step == i;
  // S4
  assert forall i :: 0 <= i < |o3.lineage| ==> o3.lineage[i].cte == trans[i].cte && o3.lineage[i].tlc == trans[i].tlc;
  // S5: step 0 links, step 1 does not (wrong prev on a transformation), step 2 links.
  assert forall i :: 0 <= i < |o3.lineage| ==> o3.lineage[i].linked == LinkedAt(trans, i);
  assert o3.lineage[0].linked == true;
  assert o3.lineage[1].linked == false;
  assert o3.lineage[2].linked == true;
  // S6: only the transformation mints a new lot.
  assert forall i :: 0 <= i < |o3.lineage| ==> o3.lineage[i].new_lot_minted == IsTransformation(trans[i]);
  assert o3.lineage[0].new_lot_minted == false;
  assert o3.lineage[1].new_lot_minted == true;
  assert o3.lineage[2].new_lot_minted == false;
  // S7: the computed break list is empty because the transformation is exempt.
  assert o3.breaks == ComputedBreaks(trans, |trans|);
  assert o3.breaks == [];
  // S8: empty breaks holds; index 1 is a transformation, so the consequent is true.
  assert o3.breaks == [] ==> forall i :: 0 < i < |trans| ==> (LinkedAt(trans, i) || IsTransformation(trans[i]));
}

// Calls TwinCompute on any event list and asserts every property it promises.
method AssertSpec(events: seq<Event>)
{
  var o := TwinCompute(events);
  assert o.depth == |events|;
  assert |o.lineage| == |events|;
  assert forall i :: 0 <= i < |o.lineage| ==> o.lineage[i].step == i;
  assert forall i :: 0 <= i < |o.lineage| ==> o.lineage[i].cte == events[i].cte && o.lineage[i].tlc == events[i].tlc;
  assert forall i :: 0 <= i < |o.lineage| ==> o.lineage[i].linked == LinkedAt(events, i);
  assert forall i :: 0 <= i < |o.lineage| ==> o.lineage[i].new_lot_minted == IsTransformation(events[i]);
  assert o.breaks == ComputedBreaks(events, |events|);
  assert o.breaks == [] ==> forall i :: 0 < i < |events| ==> (LinkedAt(events, i) || IsTransformation(events[i]));
}
