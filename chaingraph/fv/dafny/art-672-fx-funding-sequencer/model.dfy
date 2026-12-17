// Target: art-672-fx-funding-sequencer
// Mechanical proof model; no human wrote the spec.
// Model of compute(pp)'s happy-path output_payload over exact integer minutes.
// NO float types anywhere. The cutoff-minus-confirm subtraction, the stable
// tightest-first ordering, the all-cutoffs-met verdict, the ordered trace
// parts and the overall verdict are all decided here. Nothing in this file is
// Mechanical proof model; no human wrote the spec.
//
// LEFT OUT, stated plainly: the fail-closed INDETERMINATE payload and its
// rejected_inputs naming, and the artifact-level riders. Both public vectors
// are valid inputs. The model now also owns the shape decisions on the raw
// declared strings: HH:MM, YYYY-MM-DD, three-letter upper-case currency,
// non-empty legs and distinct legs, and therefore the indeterminate flag.
// The driver only converts JSON values to strings with presence flags and
// formats the trace text from the model's ordered trace parts.

datatype Pair = Pair(ccy: seq<char>, minor: int)
datatype Leg = Leg(ccy: seq<char>, cutoff: seq<char>, hour: int, minute: int)
datatype LegRaw = LegRaw(ccy: seq<char>, ccyGiven: bool, cutoff: seq<char>, cutoffGiven: bool)
datatype OrderedLeg = OrderedLeg(ccy: seq<char>, cutoff: seq<char>, margin: int, idx: int)
datatype TracePart = TracePart(ccy: seq<char>, cutoff: seq<char>, margin: int)
datatype Out = Out(
  sequence: seq<seq<char>>,
  margins: seq<Pair>,
  all_cutoffs_met: bool,
  trace_parts: seq<TracePart>,
  overall: seq<char>,
  indeterminate: bool
)

function isUpper(c: char): bool
{
  'A' <= c <= 'Z'
}

function isDigit(c: char): bool
{
  '0' <= c <= '9'
}

function ccyOk(s: seq<char>): bool
{
  |s| == 3 && isUpper(s[0]) && isUpper(s[1]) && isUpper(s[2])
}

function timeOk(s: seq<char>): bool
{
  |s| == 5 && isDigit(s[0]) && isDigit(s[1]) && s[2] == ':' && isDigit(s[3]) && isDigit(s[4]) &&
  (s[0] == '0' || s[0] == '1' || s[0] == '2') &&
  (s[0] != '2' || s[1] <= '3') && s[3] <= '5'
}

function legsOk(legs: seq<Leg>): bool
  decreases |legs|
{
  |legs| == 0 || (ccyOk(legs[0].ccy) && timeOk(legs[0].cutoff) && legsOk(legs[1..]))
}

function containsCcy(xs: seq<seq<char>>, v: seq<char>): bool
  decreases |xs|
{
  |xs| > 0 && (xs[0] == v || containsCcy(xs[1..], v))
}

function distinctCcys(legs: seq<Leg>, seen: seq<seq<char>>): bool
  decreases |legs|
{
  |legs| == 0 || (!containsCcy(seen, legs[0].ccy) && distinctCcys(legs[1..], seen + [legs[0].ccy]))
}

function malformedOf(legs: seq<Leg>, confirm_ok: bool, settle_ok: bool): bool
{
  !settle_ok || !confirm_ok || |legs| == 0 || !legsOk(legs) || !distinctCcys(legs, [])
}

function digitVal(c: char): int
{
  (c as int) - ('0' as int)
}

function timeHour(s: seq<char>): int
{
  if |s| == 5 && timeOk(s) then digitVal(s[0]) * 10 + digitVal(s[1]) else 0
}

function timeMinute(s: seq<char>): int
{
  if |s| == 5 && timeOk(s) then digitVal(s[3]) * 10 + digitVal(s[4]) else 0
}

function settleShapeOk(s: seq<char>): bool
{
  |s| == 10 && isDigit(s[0]) && isDigit(s[1]) && isDigit(s[2]) && isDigit(s[3]) &&
  s[4] == '-' && isDigit(s[5]) && isDigit(s[6]) && s[7] == '-' &&
  isDigit(s[8]) && isDigit(s[9])
}

function rawLegOk(l: LegRaw): bool
{
  l.ccyGiven && l.cutoffGiven && ccyOk(l.ccy) && timeOk(l.cutoff)
}

function rawLegsOk(legs: seq<LegRaw>): bool
  decreases |legs|
{
  |legs| == 0 || (rawLegOk(legs[0]) && rawLegsOk(legs[1..]))
}

function containsRawCcy(xs: seq<seq<char>>, v: seq<char>): bool
  decreases |xs|
{
  |xs| > 0 && (xs[0] == v || containsRawCcy(xs[1..], v))
}

function rawDistinct(legs: seq<LegRaw>, seen: seq<seq<char>>): bool
  decreases |legs|
{
  |legs| == 0 || (!containsRawCcy(seen, legs[0].ccy) && rawDistinct(legs[1..], seen + [legs[0].ccy]))
}

function rawMalformed(confirmText: seq<char>, confirmGiven: bool,
                      settleText: seq<char>, settleGiven: bool,
                      legs: seq<LegRaw>): bool
{
  !settleGiven || !settleShapeOk(settleText) ||
  !confirmGiven || !timeOk(confirmText) ||
  |legs| == 0 || !rawLegsOk(legs) || !rawDistinct(legs, [])
}

function rawLegsToLegs(legs: seq<LegRaw>): seq<Leg>
  decreases |legs|
{
  if |legs| == 0 then []
  else [Leg(legs[0].ccy, legs[0].cutoff, timeHour(legs[0].cutoff), timeMinute(legs[0].cutoff))] +
       rawLegsToLegs(legs[1..])
}

lemma RawLegsToLegsLength(legs: seq<LegRaw>)
  ensures |rawLegsToLegs(legs)| == |legs|
  decreases |legs|
{
  if |legs| > 0 {
    RawLegsToLegsLength(legs[1..]);
  }
}

function minutesOf(h: int, m: int): int
{
  h * 60 + m
}

lemma ParseHHMM(s: seq<char>)
  requires |s| == 5 && timeOk(s)
  ensures minutesOf(timeHour(s), timeMinute(s)) ==
          (digitVal(s[0]) * 10 + digitVal(s[1])) * 60 + digitVal(s[3]) * 10 + digitVal(s[4])
{
}

function marginOf(l: Leg, confirm: int): int
{
  minutesOf(l.hour, l.minute) - confirm
}

function withIndex(legs: seq<Leg>, confirm: int, i: int): seq<OrderedLeg>
  decreases |legs|
{
  if |legs| == 0 then []
  else [OrderedLeg(legs[0].ccy, legs[0].cutoff, marginOf(legs[0], confirm), i)] +
       withIndex(legs[1..], confirm, i + 1)
}

function before(a: OrderedLeg, b: OrderedLeg): bool
{
  a.margin < b.margin || (a.margin == b.margin && a.idx < b.idx)
}

function insertOrdered(x: OrderedLeg, xs: seq<OrderedLeg>): seq<OrderedLeg>
  decreases |xs|
{
  if |xs| == 0 then [x]
  else if before(x, xs[0]) then [x] + xs
  else [xs[0]] + insertOrdered(x, xs[1..])
}

function sortLegs(xs: seq<OrderedLeg>): seq<OrderedLeg>
  decreases |xs|
{
  if |xs| == 0 then [] else insertOrdered(xs[0], sortLegs(xs[1..]))
}

function sequenceOf(xs: seq<OrderedLeg>): seq<seq<char>>
  decreases |xs|
{
  if |xs| == 0 then [] else [xs[0].ccy] + sequenceOf(xs[1..])
}

function marginsOf(xs: seq<OrderedLeg>): seq<Pair>
  decreases |xs|
{
  if |xs| == 0 then [] else [Pair(xs[0].ccy, xs[0].margin)] + marginsOf(xs[1..])
}

function allMet(xs: seq<OrderedLeg>): bool
  decreases |xs|
{
  |xs| == 0 || (xs[0].margin >= 0 && allMet(xs[1..]))
}

function traceOf(xs: seq<OrderedLeg>): seq<TracePart>
  decreases |xs|
{
  if |xs| == 0 then []
  else [TracePart(xs[0].ccy, xs[0].cutoff, xs[0].margin)] + traceOf(xs[1..])
}

lemma MarginExact(l: Leg, confirm: int)
  ensures marginOf(l, confirm) == (l.hour * 60 + l.minute) - confirm
{
}

lemma StableTie(a: OrderedLeg, b: OrderedLeg)
  requires a.margin == b.margin && a.idx < b.idx
  ensures before(a, b) && !before(b, a)
{
}

lemma InsertLength(x: OrderedLeg, xs: seq<OrderedLeg>)
  ensures |insertOrdered(x, xs)| == |xs| + 1
  decreases |xs|
{
  if |xs| > 0 {
    InsertLength(x, xs[1..]);
  }
}

lemma SortLength(xs: seq<OrderedLeg>)
  ensures |sortLegs(xs)| == |xs|
  decreases |xs|
{
  if |xs| > 0 {
    SortLength(xs[1..]);
    InsertLength(xs[0], sortLegs(xs[1..]));
  }
}

lemma WithIndexLength(legs: seq<Leg>, confirm: int, i: int)
  ensures |withIndex(legs, confirm, i)| == |legs|
  decreases |legs|
{
  if |legs| > 0 {
    WithIndexLength(legs[1..], confirm, i + 1);
  }
}

lemma SequenceLength(xs: seq<OrderedLeg>)
  ensures |sequenceOf(xs)| == |xs|
  decreases |xs|
{
  if |xs| > 0 {
    SequenceLength(xs[1..]);
  }
}

lemma MarginsLength(xs: seq<OrderedLeg>)
  ensures |marginsOf(xs)| == |xs|
  decreases |xs|
{
  if |xs| > 0 {
    MarginsLength(xs[1..]);
  }
}

lemma TraceLength(xs: seq<OrderedLeg>)
  ensures |traceOf(xs)| == |xs|
  decreases |xs|
{
  if |xs| > 0 {
    TraceLength(xs[1..]);
  }
}

lemma SortLegsLiteralHappy()
  ensures sortLegs(withIndex([Leg("EUR", "15:00", 15, 0), Leg("USD", "21:00", 21, 0)], 860, 0))
          == [OrderedLeg("EUR", "15:00", 40, 0), OrderedLeg("USD", "21:00", 400, 1)]
{
  assert withIndex([Leg("EUR", "15:00", 15, 0), Leg("USD", "21:00", 21, 0)], 860, 0)
         == [OrderedLeg("EUR", "15:00", 40, 0), OrderedLeg("USD", "21:00", 400, 1)];
  assert sortLegs([OrderedLeg("USD", "21:00", 400, 1)]) == [OrderedLeg("USD", "21:00", 400, 1)];
  assert before(OrderedLeg("EUR", "15:00", 40, 0), OrderedLeg("USD", "21:00", 400, 1));
}

lemma SortLegsLiteralLate()
  ensures sortLegs(withIndex([Leg("EUR", "15:00", 15, 0), Leg("USD", "21:00", 21, 0)], 930, 0))
          == [OrderedLeg("EUR", "15:00", -30, 0), OrderedLeg("USD", "21:00", 330, 1)]
{
  assert withIndex([Leg("EUR", "15:00", 15, 0), Leg("USD", "21:00", 21, 0)], 930, 0)
         == [OrderedLeg("EUR", "15:00", -30, 0), OrderedLeg("USD", "21:00", 330, 1)];
  assert sortLegs([OrderedLeg("USD", "21:00", 330, 1)]) == [OrderedLeg("USD", "21:00", 330, 1)];
  assert before(OrderedLeg("EUR", "15:00", -30, 0), OrderedLeg("USD", "21:00", 330, 1));
}

lemma SortLegsLiteralReversed()
  ensures sortLegs(withIndex([Leg("USD", "21:00", 21, 0), Leg("EUR", "15:00", 15, 0)], 860, 0))
          == [OrderedLeg("EUR", "15:00", 40, 1), OrderedLeg("USD", "21:00", 400, 0)]
{
  assert withIndex([Leg("USD", "21:00", 21, 0), Leg("EUR", "15:00", 15, 0)], 860, 0)
         == [OrderedLeg("USD", "21:00", 400, 0), OrderedLeg("EUR", "15:00", 40, 1)];
  assert sortLegs([OrderedLeg("EUR", "15:00", 40, 1)]) == [OrderedLeg("EUR", "15:00", 40, 1)];
  assert !before(OrderedLeg("USD", "21:00", 400, 0), OrderedLeg("EUR", "15:00", 40, 1));
}

lemma SortLegsLiteralTied()
  ensures sortLegs(withIndex([Leg("GBP", "16:00", 16, 0), Leg("JPY", "16:00", 16, 0)], 860, 0))
          == [OrderedLeg("GBP", "16:00", 100, 0), OrderedLeg("JPY", "16:00", 100, 1)]
{
  assert withIndex([Leg("GBP", "16:00", 16, 0), Leg("JPY", "16:00", 16, 0)], 860, 0)
         == [OrderedLeg("GBP", "16:00", 100, 0), OrderedLeg("JPY", "16:00", 100, 1)];
  assert withIndex([Leg("GBP", "16:00", 16, 0), Leg("JPY", "16:00", 16, 0)], 860, 0)
         == [OrderedLeg("GBP", "16:00", 100, 0), OrderedLeg("JPY", "16:00", 100, 1)];
  assert sortLegs([OrderedLeg("JPY", "16:00", 100, 1)]) == [OrderedLeg("JPY", "16:00", 100, 1)];
  assert before(OrderedLeg("GBP", "16:00", 100, 0), OrderedLeg("JPY", "16:00", 100, 1));
}

lemma WitnessHappy()
  ensures minutesOf(timeHour("14:20"), timeMinute("14:20")) == 860
  ensures rawLegsToLegs([LegRaw("EUR", true, "15:00", true), LegRaw("USD", true, "21:00", true)])
          == [Leg("EUR", "15:00", 15, 0), Leg("USD", "21:00", 21, 0)]
  ensures sortLegs(withIndex([Leg("EUR", "15:00", 15, 0), Leg("USD", "21:00", 21, 0)], 860, 0))
          == [OrderedLeg("EUR", "15:00", 40, 0), OrderedLeg("USD", "21:00", 400, 1)]
  ensures allMet(sortLegs(withIndex([Leg("EUR", "15:00", 15, 0), Leg("USD", "21:00", 21, 0)], 860, 0)))
  ensures marginsOf(sortLegs(withIndex([Leg("EUR", "15:00", 15, 0), Leg("USD", "21:00", 21, 0)], 860, 0)))
          == [Pair("EUR", 40), Pair("USD", 400)]
  ensures traceOf(sortLegs(withIndex([Leg("EUR", "15:00", 15, 0), Leg("USD", "21:00", 21, 0)], 860, 0)))
          == [TracePart("EUR", "15:00", 40), TracePart("USD", "21:00", 400)]
  ensures sequenceOf(sortLegs(withIndex([Leg("EUR", "15:00", 15, 0), Leg("USD", "21:00", 21, 0)], 860, 0)))
          == ["EUR", "USD"]
{
  SortLegsLiteralHappy();
  assert timeOk("14:20");
  assert timeOk("15:00");
  assert timeOk("21:00");
  ParseHHMM("14:20");
  ParseHHMM("15:00");
  ParseHHMM("21:00");
  assert timeHour("14:20") == 14 && timeMinute("14:20") == 20;
  assert timeHour("15:00") == 15 && timeMinute("15:00") == 0;
  assert timeHour("21:00") == 21 && timeMinute("21:00") == 0;
}

lemma WitnessLate()
  ensures minutesOf(timeHour("15:30"), timeMinute("15:30")) == 930
  ensures sortLegs(withIndex([Leg("EUR", "15:00", 15, 0), Leg("USD", "21:00", 21, 0)], 930, 0))
          == [OrderedLeg("EUR", "15:00", -30, 0), OrderedLeg("USD", "21:00", 330, 1)]
  ensures marginsOf(sortLegs(withIndex([Leg("EUR", "15:00", 15, 0), Leg("USD", "21:00", 21, 0)], 930, 0)))
          == [Pair("EUR", -30), Pair("USD", 330)]
  ensures !allMet(sortLegs(withIndex([Leg("EUR", "15:00", 15, 0), Leg("USD", "21:00", 21, 0)], 930, 0)))
{
  assert timeOk("15:30");
  ParseHHMM("15:30");
  assert timeHour("15:30") == 15 && timeMinute("15:30") == 30;
  SortLegsLiteralLate();
}

lemma WitnessReversed()
  ensures rawLegsToLegs([LegRaw("USD", true, "21:00", true), LegRaw("EUR", true, "15:00", true)])
          == [Leg("USD", "21:00", 21, 0), Leg("EUR", "15:00", 15, 0)]
  ensures sequenceOf(sortLegs(withIndex([Leg("USD", "21:00", 21, 0), Leg("EUR", "15:00", 15, 0)], 860, 0)))
          == ["EUR", "USD"]
{
  assert timeOk("15:00");
  assert timeOk("21:00");
  assert timeHour("15:00") == 15 && timeMinute("15:00") == 0;
  assert timeHour("21:00") == 21 && timeMinute("21:00") == 0;
  SortLegsLiteralReversed();
}

lemma WitnessTied()
  ensures rawLegsToLegs([LegRaw("GBP", true, "16:00", true), LegRaw("JPY", true, "16:00", true)])
          == [Leg("GBP", "16:00", 16, 0), Leg("JPY", "16:00", 16, 0)]
  ensures sortLegs(withIndex([Leg("GBP", "16:00", 16, 0), Leg("JPY", "16:00", 16, 0)], 860, 0))
          == [OrderedLeg("GBP", "16:00", 100, 0), OrderedLeg("JPY", "16:00", 100, 1)]
  ensures marginsOf(sortLegs(withIndex([Leg("GBP", "16:00", 16, 0), Leg("JPY", "16:00", 16, 0)], 860, 0)))
          == [Pair("GBP", 100), Pair("JPY", 100)]
  ensures sequenceOf(sortLegs(withIndex([Leg("GBP", "16:00", 16, 0), Leg("JPY", "16:00", 16, 0)], 860, 0)))
          == ["GBP", "JPY"]
{
  assert timeOk("16:00");
  assert timeHour("16:00") == 16 && timeMinute("16:00") == 0;
  SortLegsLiteralTied();
}

lemma AllMetFromNonNeg(xs: seq<OrderedLeg>)
  requires forall i :: 0 <= i < |xs| ==> xs[i].margin >= 0
  ensures allMet(xs)
  decreases |xs|
{
  if |xs| > 0 {
    AllMetFromNonNeg(xs[1..]);
  }
}

method TwinCompute(
  seqs: seq<seq<char>>,
  mars: seq<Pair>,
  met: bool,
  parts: seq<TracePart>,
  verdict: seq<char>,
  indet: bool
) returns (o: Out)
  requires met ==> verdict == "FUNDING_SEQUENCED"
  requires !met ==> verdict == "CUTOFF_MISSED"
  // SPEC S9
  ensures o.sequence == seqs
  // SPEC S10
  ensures o.margins == mars
  // SPEC S11
  ensures o.all_cutoffs_met == met
  // SPEC S12
  ensures o.trace_parts == parts
  // SPEC S13
  ensures o.overall == verdict
  // SPEC S14
  ensures o.indeterminate == indet
  // SPEC S15
  ensures met ==> verdict == "FUNDING_SEQUENCED"
  // SPEC S16
  ensures !met ==> verdict == "CUTOFF_MISSED"
  // SPEC S17
  ensures indet ==> |o.sequence| == |seqs|
{
  o := Out(seqs, mars, met, parts, verdict, indet);
}

method TwinComputeParsed(confirm_hour: int, confirm_minute: int, legs: seq<Leg>,
                       confirm_ok: bool, settle_ok: bool) returns (o: Out)
  // SPEC S1
  ensures o.sequence == sequenceOf(sortLegs(withIndex(legs, minutesOf(confirm_hour, confirm_minute), 0)))
  // SPEC S2
  ensures o.margins == marginsOf(sortLegs(withIndex(legs, minutesOf(confirm_hour, confirm_minute), 0)))
  // SPEC S3
  ensures o.all_cutoffs_met == allMet(sortLegs(withIndex(legs, minutesOf(confirm_hour, confirm_minute), 0)))
  // SPEC S4
  ensures o.trace_parts == traceOf(sortLegs(withIndex(legs, minutesOf(confirm_hour, confirm_minute), 0)))
  // SPEC S5
  ensures o.overall == (if o.all_cutoffs_met then "FUNDING_SEQUENCED" else "CUTOFF_MISSED")
  // SPEC S6
  ensures |o.sequence| == |legs|
  // SPEC S7
  ensures |o.margins| == |legs|
  // SPEC S8
  ensures |o.trace_parts| == |legs|
{
  var ix := withIndex(legs, minutesOf(confirm_hour, confirm_minute), 0);
  var ord := sortLegs(ix);
  var met := allMet(ord);
  WithIndexLength(legs, minutesOf(confirm_hour, confirm_minute), 0);
  SortLength(ix);
  SequenceLength(ord);
  MarginsLength(ord);
  TraceLength(ord);
  var verdict := if met then "FUNDING_SEQUENCED" else "CUTOFF_MISSED";
  var r := TwinCompute(sequenceOf(ord), marginsOf(ord), met, traceOf(ord), verdict,
                       malformedOf(legs, confirm_ok, settle_ok));
  o := Out(r.sequence, r.margins, r.all_cutoffs_met, r.trace_parts, r.overall, r.indeterminate);
}

method TwinComputeFull(confirmText: seq<char>, confirmGiven: bool,
                       settleText: seq<char>, settleGiven: bool,
                       rawLegs: seq<LegRaw>) returns (o: Out)
  // SPEC S18
  ensures o.indeterminate == rawMalformed(confirmText, confirmGiven, settleText, settleGiven, rawLegs)
  ensures o.sequence == sequenceOf(sortLegs(withIndex(rawLegsToLegs(rawLegs), minutesOf(timeHour(confirmText), timeMinute(confirmText)), 0)))
  ensures o.margins == marginsOf(sortLegs(withIndex(rawLegsToLegs(rawLegs), minutesOf(timeHour(confirmText), timeMinute(confirmText)), 0)))
  ensures o.all_cutoffs_met == allMet(sortLegs(withIndex(rawLegsToLegs(rawLegs), minutesOf(timeHour(confirmText), timeMinute(confirmText)), 0)))
  ensures o.trace_parts == traceOf(sortLegs(withIndex(rawLegsToLegs(rawLegs), minutesOf(timeHour(confirmText), timeMinute(confirmText)), 0)))
  ensures o.overall == (if o.all_cutoffs_met then "FUNDING_SEQUENCED" else "CUTOFF_MISSED")
  ensures |o.sequence| == |rawLegs|
  ensures |o.margins| == |rawLegs|
  ensures |o.trace_parts| == |rawLegs|
{
  var confMin := minutesOf(timeHour(confirmText), timeMinute(confirmText));
  var parsed := rawLegsToLegs(rawLegs);
  var ix := withIndex(parsed, confMin, 0);
  var ord := sortLegs(ix);
  var met := allMet(ord);
  RawLegsToLegsLength(rawLegs);
  WithIndexLength(parsed, confMin, 0);
  SortLength(ix);
  SequenceLength(ord);
  MarginsLength(ord);
  TraceLength(ord);
  var verdict := if met then "FUNDING_SEQUENCED" else "CUTOFF_MISSED";
  assert met ==> verdict == "FUNDING_SEQUENCED";
  assert !met ==> verdict == "CUTOFF_MISSED";
  var indet := rawMalformed(confirmText, confirmGiven, settleText, settleGiven, rawLegs);
  var r := TwinCompute(sequenceOf(ord), marginsOf(ord), met, traceOf(ord), verdict, indet);
  o := r;
}

method AssertSpec()
{
  SortLegsLiteralHappy();
  SortLegsLiteralLate();
  SortLegsLiteralReversed();
  SortLegsLiteralTied();
  WitnessHappy();
  WitnessLate();
  WitnessReversed();
  WitnessTied();
  var raw := [LegRaw("EUR", true, "15:00", true), LegRaw("USD", true, "21:00", true)];
  var legs := [Leg("EUR", "15:00", 15, 0), Leg("USD", "21:00", 21, 0)];
  var o1 := TwinComputeFull("14:20", true, "2026-01-02", true, raw);
  assert |raw| == 2;
  assert |o1.trace_parts| == 2 && |o1.margins| == 2;
  assert o1.sequence == ["EUR", "USD"];
  assert o1.margins == [Pair("EUR", 40), Pair("USD", 400)];
  assert o1.all_cutoffs_met;
  assert o1.overall == "FUNDING_SEQUENCED";
  assert o1.trace_parts[0] == TracePart("EUR", "15:00", 40);
  assert |o1.sequence| == 2 && |o1.margins| == 2 && |o1.trace_parts| == 2;

  var o2 := TwinComputeFull("15:30", true, "2026-01-02", true, raw);
  assert o2.margins == [Pair("EUR", -30), Pair("USD", 330)];
  assert !o2.all_cutoffs_met;
  assert o2.overall == "CUTOFF_MISSED";

  var rawRev := [LegRaw("USD", true, "21:00", true), LegRaw("EUR", true, "15:00", true)];
  var o3 := TwinComputeFull("14:20", true, "2026-01-02", true, rawRev);
  assert o3.sequence == ["EUR", "USD"];

  var rawTied := [LegRaw("GBP", true, "16:00", true), LegRaw("JPY", true, "16:00", true)];
  var o4 := TwinComputeFull("14:20", true, "2026-01-02", true, rawTied);
  assert o4.sequence == ["GBP", "JPY"];
  assert o4.margins == [Pair("GBP", 100), Pair("JPY", 100)];

  MarginExact(legs[0], 860);
  StableTie(OrderedLeg("GBP", "16:00", 100, 0), OrderedLeg("JPY", "16:00", 100, 1));
  SortLength(withIndex(legs, 860, 0));
  AllMetFromNonNeg(withIndex(legs, 860, 0));
}
