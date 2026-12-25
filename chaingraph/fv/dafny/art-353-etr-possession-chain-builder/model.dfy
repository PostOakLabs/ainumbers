// Target: art-353-etr-possession-chain-builder
//
// Model of compute(pp).output_payload over the raw input, tagged by the driver.
// Strings are JavaScript UTF-16 code units (seq<int>), so trim, equality and
// "<" match the kernel for every string, surrogates included.
// possession_receipts and merkle_root are null here: buildArtifact adds them
// after compute(), and this proof does not cover them.
// Known difference: timestamps are ordered as text, not as instants, so values with different UTC offsets or formats can be misordered.

type CharSeq = seq<int>
datatype JV = Nullish | Str(s: CharSeq) | Other
datatype RawEv = Hole | NullEv | ObjEv(fromV: JV, toV: JV, tsV: JV)
datatype RawList = NotArray | ArrayOf(items: seq<RawEv>)

datatype OptStr = NoStr | YesStr(value: CharSeq)
datatype OptTime = NoTime | YesTime(m: CharSeq)
datatype EventRec = EventRec(fromHolder: CharSeq, toHolder: CharSeq, timestamp: OptTime)
datatype BreakRec = BreakRec(index: int, expectedFromHolder: CharSeq, actualFromHolder: CharSeq)
datatype Out = Out(
  document_digest: CharSeq,
  event_count: int,
  chain_continuous: bool,
  continuity_breaks: seq<BreakRec>,
  timestamp_order_valid: bool,
  final_holder: OptStr,
  possession_receipts: OptStr,
  merkle_root: OptStr,
  note: string
)
type EventSeq = seq<EventRec>
type BreakSeq = seq<BreakRec>

// String.prototype.trim: ECMAScript WhiteSpace and LineTerminator
predicate IsWs(c: int)
{
  (9 <= c <= 13) || c == 32 || c == 160 || c == 5760 || (8192 <= c <= 8202) ||
  c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}

function TrimStart(s: CharSeq): CharSeq
  decreases |s|
{
  if |s| > 0 && IsWs(s[0]) then TrimStart(s[1..]) else s
}

function TrimEnd(s: CharSeq): CharSeq
  decreases |s|
{
  if |s| > 0 && IsWs(s[|s| - 1]) then TrimEnd(s[..|s| - 1]) else s
}

function SafeStr(v: JV): CharSeq
{
  if v.Str? then TrimEnd(TrimStart(v.s)) else []
}

function InitOf(v: JV): OptStr
{
  if v.Nullish? then NoStr else YesStr(SafeStr(v))
}

// JavaScript "<" on two strings
predicate LexLt(a: CharSeq, b: CharSeq)
  decreases |a|
{
  |b| > 0 && (|a| == 0 || a[0] < b[0] || (a[0] == b[0] && LexLt(a[1..], b[1..])))
}

function TimeOf(t: CharSeq): OptTime
{
  if t == [] then NoTime else YesTime(t)
}

// forEach skips a hole: it is an event that names the current holder and changes nothing
function EventOf(e: RawEv, holder: OptStr): EventRec
{
  match e {
    case Hole => EventRec(if holder.YesStr? then holder.value else [], [], NoTime)
    case NullEv => EventRec([], [], NoTime)
    case ObjEv(f, t, ts) => EventRec(SafeStr(f), SafeStr(t), TimeOf(SafeStr(ts)))
  }
}

function EventsFrom(items: seq<RawEv>, holder: OptStr): EventSeq
  decreases |items|
{
  if |items| == 0 then []
  else
    var r := EventOf(items[0], holder);
    [r] + EventsFrom(items[1..], if r.toHolder == [] then holder else YesStr(r.toHolder))
}

function EventsOf(l: RawList, init: OptStr): EventSeq
{
  if l.NotArray? then [] else EventsFrom(l.items, init)
}

opaque function Note(): string
{
  "Hash-chained possession receipts over supplied control-transfer events, each receipt binding the prior receipt hash. Detects reordering/insertion/deletion of transfers. Does not itself assess MLETR Art. 10/11 singularity/exclusive-control legal elements -- see check_etr_control_evidence (art-352)."
}

function HolderBefore(es: seq<EventRec>, init: OptStr, i: int): OptStr
  requires 0 <= i <= |es|
  decreases i
{
  if i <= 0 then init
  else if es[i - 1].toHolder == [] then HolderBefore(es, init, i - 1)
  else YesStr(es[i - 1].toHolder)
}

function LastTimeBefore(es: seq<EventRec>, i: int): OptTime
  requires 0 <= i <= |es|
  decreases i
{
  if i <= 0 then NoTime
  else if es[i - 1].timestamp.YesTime? then es[i - 1].timestamp
  else LastTimeBefore(es, i - 1)
}

function IsBreak(es: seq<EventRec>, init: OptStr, i: int): bool
  requires 0 <= i < |es|
{
  match HolderBefore(es, init, i) {
    case NoStr => false
    case YesStr(h) => es[i].fromHolder != h
  }
}

function BreakAt(es: seq<EventRec>, init: OptStr, i: int): BreakRec
  requires 0 <= i < |es|
{
  match HolderBefore(es, init, i) {
    case NoStr => BreakRec(i, [], es[i].fromHolder)
    case YesStr(h) => BreakRec(i, h, es[i].fromHolder)
  }
}

function BreaksFrom(es: seq<EventRec>, init: OptStr, i: int): seq<BreakRec>
  requires 0 <= i <= |es|
  decreases |es| - i
{
  if i >= |es| then []
  else if IsBreak(es, init, i) then [BreakAt(es, init, i)] + BreaksFrom(es, init, i + 1)
  else BreaksFrom(es, init, i + 1)
}

function Breaks(es: seq<EventRec>, init: OptStr): seq<BreakRec>
{
  BreaksFrom(es, init, 0)
}

function TimeOKFrom(es: seq<EventRec>, i: int): bool
  requires 0 <= i <= |es|
  decreases |es| - i
{
  if i >= |es| then true
  else if es[i].timestamp.YesTime? && LastTimeBefore(es, i).YesTime? &&
          LexLt(es[i].timestamp.m, LastTimeBefore(es, i).m) then false
  else TimeOKFrom(es, i + 1)
}

function TimeOrderValid(es: seq<EventRec>): bool
{
  TimeOKFrom(es, 0)
}

function FinalHolder(es: seq<EventRec>, init: OptStr): OptStr
{
  if |es| == 0 then init else YesStr(es[|es| - 1].toHolder)
}

lemma HolderBeforeStep(es: seq<EventRec>, init: OptStr, i: int)
  requires 0 <= i < |es|
  ensures HolderBefore(es, init, i + 1) ==
    (if es[i].toHolder == [] then HolderBefore(es, init, i) else YesStr(es[i].toHolder))
{
}

lemma IsBreakNone(es: seq<EventRec>, init: OptStr, i: int)
  requires 0 <= i < |es|
  requires HolderBefore(es, init, i) == NoStr
  ensures !IsBreak(es, init, i)
{
}

lemma IsBreakYes(es: seq<EventRec>, init: OptStr, i: int, h: CharSeq)
  requires 0 <= i < |es|
  requires HolderBefore(es, init, i) == YesStr(h)
  ensures IsBreak(es, init, i) == (es[i].fromHolder != h)
{
}

lemma BreakAtYes(es: seq<EventRec>, init: OptStr, i: int, h: CharSeq)
  requires 0 <= i < |es|
  requires HolderBefore(es, init, i) == YesStr(h)
  ensures BreakAt(es, init, i) == BreakRec(i, h, es[i].fromHolder)
{
}

lemma BreaksFromStep(es: seq<EventRec>, init: OptStr, i: int)
  requires 0 <= i < |es|
  ensures BreaksFrom(es, init, i) ==
    (if IsBreak(es, init, i) then [BreakAt(es, init, i)] else []) + BreaksFrom(es, init, i + 1)
{
}

lemma FinalHolderEq(es: seq<EventRec>, init: OptStr)
  ensures FinalHolder(es, init) ==
    (if |es| == 0 then init else YesStr(es[|es| - 1].toHolder))
{
}

lemma EmptyFacts(init: OptStr)
  ensures Breaks([], init) == []
  ensures TimeOrderValid([]) == true
  ensures FinalHolder([], init) == init
{
}

method TwinCompute(document_digest: JV, initial_holder: JV, control_transfer_events: RawList) returns (o: Out)
  // SPEC S1
  ensures o.document_digest <= SafeStr(document_digest) && SafeStr(document_digest) <= o.document_digest
  // SPEC S2
  ensures o.event_count >= |EventsOf(control_transfer_events, InitOf(initial_holder))| && o.event_count <= |EventsOf(control_transfer_events, InitOf(initial_holder))|
  // SPEC S3
  ensures o.chain_continuous == (|o.continuity_breaks| == 0)
  // SPEC S4
  ensures o.continuity_breaks <= Breaks(EventsOf(control_transfer_events, InitOf(initial_holder)), InitOf(initial_holder)) && Breaks(EventsOf(control_transfer_events, InitOf(initial_holder)), InitOf(initial_holder)) <= o.continuity_breaks
  // SPEC S5
  ensures o.timestamp_order_valid == TimeOrderValid(EventsOf(control_transfer_events, InitOf(initial_holder)))
  // SPEC S6
  ensures o.final_holder == (if |EventsOf(control_transfer_events, InitOf(initial_holder))| == 0 then InitOf(initial_holder) else YesStr(EventsOf(control_transfer_events, InitOf(initial_holder))[|EventsOf(control_transfer_events, InitOf(initial_holder))| - 1].toHolder))
  // SPEC S7
  ensures forall j :: j + 1 > 0 && j < |o.continuity_breaks| ==> (-1) < o.continuity_breaks[j].index && o.continuity_breaks[j].index < |EventsOf(control_transfer_events, InitOf(initial_holder))|
  // SPEC S8
  ensures o.possession_receipts == NoStr
  // SPEC S9
  ensures o.merkle_root == NoStr
  // SPEC S10
  ensures o.note == Note()
{
  var init := InitOf(initial_holder);
  var evs := EventsOf(control_transfer_events, init);
  var i: int := 0;
  var cnt: int := 0;
  var brks: BreakSeq := [];
  var holder: OptStr := init;

  while i < |evs|
    invariant 0 <= i <= |evs|
    invariant cnt == i
    invariant 0 <= cnt
    invariant cnt <= |evs|
    invariant 0 <= |brks|
    invariant |brks| <= i
    invariant |brks| <= |evs|
    invariant forall j :: 0 <= j < |brks| ==> 0 <= brks[j].index && brks[j].index < |evs|
    invariant brks + BreaksFrom(evs, init, i) == Breaks(evs, init)
    invariant holder == HolderBefore(evs, init, i)
  {
    var e := evs[i];
    cnt := cnt + 1;

    match holder {
      case NoStr =>
        IsBreakNone(evs, init, i);
        BreaksFromStep(evs, init, i);
        assert BreaksFrom(evs, init, i) == BreaksFrom(evs, init, i + 1);
      case YesStr(h) =>
        if true && e.fromHolder != h {
          var oldBrks := brks;
          brks := oldBrks + [BreakRec(i, h, e.fromHolder)];
          IsBreakYes(evs, init, i, h);
          BreakAtYes(evs, init, i, h);
          BreaksFromStep(evs, init, i);
          assert IsBreak(evs, init, i);
          assert brks + BreaksFrom(evs, init, i + 1) ==
            (oldBrks + [BreakRec(i, h, e.fromHolder)]) + BreaksFrom(evs, init, i + 1);
          assert (oldBrks + [BreakRec(i, h, e.fromHolder)]) + BreaksFrom(evs, init, i + 1) ==
            oldBrks + ([BreakAt(evs, init, i)] + BreaksFrom(evs, init, i + 1));
          assert oldBrks + ([BreakAt(evs, init, i)] + BreaksFrom(evs, init, i + 1)) ==
            oldBrks + BreaksFrom(evs, init, i);
        } else {
          IsBreakYes(evs, init, i, h);
          BreaksFromStep(evs, init, i);
          assert !IsBreak(evs, init, i);
          assert BreaksFrom(evs, init, i) == BreaksFrom(evs, init, i + 1);
        }
    }

    if e.toHolder != [] {
      holder := YesStr(e.toHolder);
    }
    HolderBeforeStep(evs, init, i);
    i := i + 1;
  }

  assert i == |evs|;
  assert BreaksFrom(evs, init, i) == [];
  assert brks == Breaks(evs, init);
  var fin := FinalHolder(evs, init);
  FinalHolderEq(evs, init);
  var valid := TimeOrderValid(evs);
  o := Out(SafeStr(document_digest), cnt, |brks| == 0, brks, valid, fin, NoStr, NoStr, Note());
}

method TwinComputeFull(document_digest: JV, initial_holder: JV, control_transfer_events: RawList) returns (o: Out)
{
  o := TwinCompute(document_digest, initial_holder, control_transfer_events);
}

method AssertSpec(document_digest: JV, initial_holder: JV, control_transfer_events: RawList)
{
  var o := TwinCompute(document_digest, initial_holder, control_transfer_events);
  assert o.document_digest <= SafeStr(document_digest) && SafeStr(document_digest) <= o.document_digest;
  assert o.event_count >= |EventsOf(control_transfer_events, InitOf(initial_holder))| && o.event_count <= |EventsOf(control_transfer_events, InitOf(initial_holder))|;
  assert o.chain_continuous == (|o.continuity_breaks| == 0);
  assert o.continuity_breaks <= Breaks(EventsOf(control_transfer_events, InitOf(initial_holder)), InitOf(initial_holder)) && Breaks(EventsOf(control_transfer_events, InitOf(initial_holder)), InitOf(initial_holder)) <= o.continuity_breaks;
  assert o.timestamp_order_valid == TimeOrderValid(EventsOf(control_transfer_events, InitOf(initial_holder)));
  assert o.final_holder == (if |EventsOf(control_transfer_events, InitOf(initial_holder))| == 0 then InitOf(initial_holder) else YesStr(EventsOf(control_transfer_events, InitOf(initial_holder))[|EventsOf(control_transfer_events, InitOf(initial_holder))| - 1].toHolder));
  assert forall j :: j + 1 > 0 && j < |o.continuity_breaks| ==> (-1) < o.continuity_breaks[j].index && o.continuity_breaks[j].index < |EventsOf(control_transfer_events, InitOf(initial_holder))|;
  assert o.possession_receipts == NoStr;
  assert o.merkle_root == NoStr;
  assert o.note == Note();
}
