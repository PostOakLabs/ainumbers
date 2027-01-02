// Target: art-93-fuzzy-match-calibration-scorer
// Exact-rational twin of the synthetic-pair calibration scorer (see SPEC.md).
// Dafny 4.11, self-contained, no floats, no axioms/assumes.
//
// Pair supplies the kernel's string-algorithm results: sim4 = +sim.toFixed(4),
// pred = unrounded sim >= Clamp01(threshold). The similarity algorithms over
// character strings are not modelled; all aggregate math is exact `real`.

datatype Alg = Lev | JaroWinkler | Phonetic
datatype Flag = HighFpr | LowRecall
datatype Grade = GA | GB | GC | GD | GF
datatype Note = NoPairsNote | SyntheticNote
datatype MaybeReal = MRNone | MRSome(v: real)
datatype MaybeConf = CNone | CSome(c: Conf)
datatype MaybeAlg = MANone | MASome(a: Alg)
datatype Conf = Conf(tp: int, fp: int, tn: int, fn: int)
datatype Pair = Pair(sim4: real, pred: bool, actual: bool, valid: bool)

datatype Out = Out(
  fpr: MaybeReal,
  recall: MaybeReal,
  precision: MaybeReal,
  f1: MaybeReal,
  confusion: MaybeConf,
  thresholdAssessed: MaybeReal,
  thresholdRecommendation: real,
  grade: Grade,
  pairsEvaluated: int,
  algorithmAssessed: MaybeAlg,
  note: Note,
  flags: seq<Flag>
)

function Round4(v: real): real
{
  ((v * 10000.0 + 0.5).Floor as real) / 10000.0
}

function {:opaque} Clamp01(t: real): real
  ensures 0.0 <= Clamp01(t) <= 1.0
{
  if t < 0.0 then 0.0 else if t > 1.0 then 1.0 else t
}

function Runs(raw: seq<Pair>): bool
{
  |raw| > 0
}

function ValidPairs(raw: seq<Pair>): seq<Pair>
  decreases |raw|
{
  if |raw| == 0 then [] else if raw[0].valid then [raw[0]] + ValidPairs(raw[1..]) else ValidPairs(raw[1..])
}

function Counts(s: seq<Pair>): Conf
  decreases |s|
{
  if |s| == 0 then Conf(0, 0, 0, 0)
  else
    var c := Counts(s[1..]);
    if s[0].pred then
      if s[0].actual then Conf(c.tp + 1, c.fp, c.tn, c.fn) else Conf(c.tp, c.fp + 1, c.tn, c.fn)
    else
      if s[0].actual then Conf(c.tp, c.fp, c.tn, c.fn + 1) else Conf(c.tp, c.fp, c.tn + 1, c.fn)
}

function CountsAt(s: seq<Pair>, t: real): Conf
  decreases |s|
{
  if |s| == 0 then Conf(0, 0, 0, 0)
  else
    var c := CountsAt(s[1..], t);
    if s[0].sim4 >= t then
      if s[0].actual then Conf(c.tp + 1, c.fp, c.tn, c.fn) else Conf(c.tp, c.fp + 1, c.tn, c.fn)
    else
      if s[0].actual then Conf(c.tp, c.fp, c.tn, c.fn + 1) else Conf(c.tp, c.fp, c.tn + 1, c.fn)
}

function Frac(n: int, d: int): real
{
  if d > 0 then (n as real) / (d as real) else 0.0
}

function FprOf(c: Conf): real { Frac(c.fp, c.fp + c.tn) }
function RecallOf(c: Conf): real { Frac(c.tp, c.tp + c.fn) }
function PrecOf(c: Conf): real { Frac(c.tp, c.tp + c.fp) }

function F1(p: real, r: real): real
{
  if p + r > 0.0 then Round4(2.0 * p * r / (p + r)) else 0.0
}

function F1Of(c: Conf): real
{
  F1(Round4(PrecOf(c)), Round4(RecallOf(c)))
}

function F12Of(c: Conf): real
{
  var p := PrecOf(c);
  var r := RecallOf(c);
  if p + r > 0.0 then 2.0 * p * r / (p + r) else 0.0
}

function TS(): seq<real>
{
  [0.60, 0.65, 0.70, 0.75, 0.80, 0.85, 0.90, 0.95]
}

function BestFrom(s: seq<Pair>, ts: seq<real>, best: real, bf: real): real
  decreases |ts|
{
  if |ts| == 0 then best
  else
    var f := F12Of(CountsAt(s, ts[0]));
    if f > bf then BestFrom(s, ts[1..], ts[0], f) else BestFrom(s, ts[1..], best, bf)
}

function BestThresh(s: seq<Pair>, seed: real): real
{
  BestFrom(s, TS(), seed, -1.0)
}

function GradeOf(f: real): Grade
{
  if f >= 0.90 then GA
  else if f >= 0.80 then GB
  else if f >= 0.65 then GC
  else if f >= 0.50 then GD
  else GF
}

function OutGrade(raw: seq<Pair>): Grade
{
  if Runs(raw) then GradeOf(F1Of(Counts(ValidPairs(raw)))) else GF
}

function FlagsFor(fpr: real, recall: real): seq<Flag>
{
  (if fpr > 0.20 then [HighFpr] else []) + (if recall < 0.80 then [LowRecall] else [])
}

function OutFpr(raw: seq<Pair>): MaybeReal
{
  if Runs(raw) then MRSome(Round4(FprOf(Counts(ValidPairs(raw))))) else MRNone
}

function OutRecall(raw: seq<Pair>): MaybeReal
{
  if Runs(raw) then MRSome(Round4(RecallOf(Counts(ValidPairs(raw))))) else MRNone
}

function OutPrecision(raw: seq<Pair>): MaybeReal
{
  if Runs(raw) then MRSome(Round4(PrecOf(Counts(ValidPairs(raw))))) else MRNone
}

function OutF1(raw: seq<Pair>): MaybeReal
{
  if Runs(raw) then MRSome(F1Of(Counts(ValidPairs(raw)))) else MRNone
}

function OutConfusion(raw: seq<Pair>): MaybeConf
{
  if Runs(raw) then CSome(Counts(ValidPairs(raw))) else CNone
}

function OutThresholdAssessed(raw: seq<Pair>, thresh: real): MaybeReal
{
  if Runs(raw) then MRSome(thresh) else MRNone
}

function {:opaque} OutThresholdRec(raw: seq<Pair>, thresh: real): real
{
  if Runs(raw) then BestThresh(ValidPairs(raw), thresh) else thresh
}

function OutAlgorithm(raw: seq<Pair>, alg: Alg): MaybeAlg
{
  if Runs(raw) then MASome(alg) else MANone
}

function OutNote(raw: seq<Pair>): Note
{
  if Runs(raw) then SyntheticNote else NoPairsNote
}

function {:opaque} OutFlags(raw: seq<Pair>): seq<Flag>
{
  if Runs(raw) then
    FlagsFor(Round4(FprOf(Counts(ValidPairs(raw)))), Round4(RecallOf(Counts(ValidPairs(raw)))))
  else [LowRecall]
}

lemma Round4One()
  ensures Round4(1.0) == 1.0
{
  assert (10000.5).Floor == 10000;
}

lemma Round4Zero()
  ensures Round4(0.0) == 0.0
{
  assert (0.5).Floor == 0;
}

lemma ValidPairsLen(raw: seq<Pair>)
  ensures |ValidPairs(raw)| <= |raw|
  decreases |raw|
{
  if |raw| == 0 {
  } else if raw[0].valid {
    ValidPairsLen(raw[1..]);
    assert ValidPairs(raw) == [raw[0]] + ValidPairs(raw[1..]);
  } else {
    ValidPairsLen(raw[1..]);
    assert ValidPairs(raw) == ValidPairs(raw[1..]);
  }
}

lemma HighFprInFlags(fpr: real, recall: real)
  ensures (HighFpr in FlagsFor(fpr, recall)) <==> (fpr > 0.20)
{
  if fpr > 0.20 {
    if recall < 0.80 {
      assert FlagsFor(fpr, recall) == [HighFpr, LowRecall];
    } else {
      assert FlagsFor(fpr, recall) == [HighFpr];
    }
  } else {
    if recall < 0.80 {
      assert FlagsFor(fpr, recall) == [LowRecall];
    } else {
      assert FlagsFor(fpr, recall) == [];
    }
  }
}

lemma LowRecallInFlags(fpr: real, recall: real)
  ensures (LowRecall in FlagsFor(fpr, recall)) <==> (recall < 0.80)
{
  if fpr > 0.20 {
    if recall < 0.80 {
      assert FlagsFor(fpr, recall) == [HighFpr, LowRecall];
    } else {
      assert FlagsFor(fpr, recall) == [HighFpr];
    }
  } else {
    if recall < 0.80 {
      assert FlagsFor(fpr, recall) == [LowRecall];
    } else {
      assert FlagsFor(fpr, recall) == [];
    }
  }
}

lemma FlagsForLen(fpr: real, recall: real)
  ensures |FlagsFor(fpr, recall)| <= 2
{
  if fpr > 0.20 {
    if recall < 0.80 {
      assert FlagsFor(fpr, recall) == [HighFpr, LowRecall];
    } else {
      assert FlagsFor(fpr, recall) == [HighFpr];
    }
  } else {
    if recall < 0.80 {
      assert FlagsFor(fpr, recall) == [LowRecall];
    } else {
      assert FlagsFor(fpr, recall) == [];
    }
  }
}

// ---- lemmas that connect the confusion counts to the pair list ----

lemma CountsNonneg(s: seq<Pair>)
  ensures 0 <= Counts(s).tp
  ensures 0 <= Counts(s).fp
  ensures 0 <= Counts(s).tn
  ensures 0 <= Counts(s).fn
  decreases |s|
{
  if |s| > 0 {
    CountsNonneg(s[1..]);
  }
}

lemma CountsTotal(s: seq<Pair>)
  ensures Counts(s).tp + Counts(s).fp + Counts(s).tn + Counts(s).fn == |s|
  decreases |s|
{
  if |s| > 0 {
    CountsTotal(s[1..]);
  }
}

// ---- opaque output measures for the added TwinCompute clauses ----

// Number of present optional real slots among fpr, recall, precision, f1.
function {:opaque} RealPresentCount(o: Out): int
{
  (if o.fpr == MRNone then 0 else 1) + (if o.recall == MRNone then 0 else 1) +
  (if o.precision == MRNone then 0 else 1) + (if o.f1 == MRNone then 0 else 1)
}

// 1 when the confusion slot is present, 0 otherwise.
function {:opaque} ConfPresentCount(o: Out): int
{
  if o.confusion == CNone then 0 else 1
}

// 1 when the assessed algorithm slot is present, 0 otherwise.
function {:opaque} AlgPresentCount(o: Out): int
{
  if o.algorithmAssessed == MANone then 0 else 1
}

// 1 when the note is the synthetic-pairs note, 0 otherwise.
function {:opaque} NoteSyntheticCount(o: Out): int
{
  if o.note == SyntheticNote then 1 else 0
}

// 1 when the note is the no-pairs note, 0 otherwise.
function {:opaque} NoteNoPairsCount(o: Out): int
{
  if o.note == NoPairsNote then 1 else 0
}

// 1 when the assessed threshold slot is present, 0 otherwise.
function {:opaque} ThreshAssessedPresentCount(o: Out): int
{
  if o.thresholdAssessed == MRNone then 0 else 1
}

// Number of present optional real slots among fpr and recall.
function {:opaque} FirstHalfPresentCount(o: Out): int
{
  (if o.fpr == MRNone then 0 else 1) + (if o.recall == MRNone then 0 else 1)
}

// Number of present optional real slots among precision, f1 and thresholdAssessed.
function {:opaque} SecondHalfPresentCount(o: Out): int
{
  (if o.precision == MRNone then 0 else 1) + (if o.f1 == MRNone then 0 else 1) +
  (if o.thresholdAssessed == MRNone then 0 else 1)
}

// Number of present slots among the four rates, confusion and thresholdAssessed.
function {:opaque} SixPresentCount(o: Out): int
{
  (if o.fpr == MRNone then 0 else 1) + (if o.recall == MRNone then 0 else 1) +
  (if o.precision == MRNone then 0 else 1) + (if o.f1 == MRNone then 0 else 1) +
  (if o.confusion == CNone then 0 else 1) + (if o.thresholdAssessed == MRNone then 0 else 1)
}

// 1 when the note is synthetic and an algorithm is assessed together.
function {:opaque} RunNoteAlgCode(o: Out): int
{
  if o.note == SyntheticNote && o.algorithmAssessed != MANone then 1 else 0
}

// 2 when both fpr and recall are absent, 0 otherwise.
function {:opaque} AbsentRealPairCode(o: Out): int
{
  if o.fpr == MRNone && o.recall == MRNone then 2 else 0
}

// 1 when confusion, algorithm and note are all in the refusal shape.
function {:opaque} AbsentConfAlgNoteCode(o: Out): int
{
  if o.confusion == CNone && o.algorithmAssessed == MANone && o.note == NoPairsNote then 1 else 0
}

// 1 when the core rate, confusion and threshold slots are all present.
function {:opaque} RunCorePresentCode(o: Out): int
{
  if o.fpr != MRNone && o.recall != MRNone && o.precision != MRNone && o.f1 != MRNone &&
     o.confusion != CNone && o.thresholdAssessed != MRNone then 1 else 0
}

// 1 when every slot is in the refusal shape.
function {:opaque} RefusalShapeCode(o: Out): int
{
  if o.fpr == MRNone && o.recall == MRNone && o.precision == MRNone && o.f1 == MRNone &&
     o.confusion == CNone && o.thresholdAssessed == MRNone && o.algorithmAssessed == MANone &&
     o.note == NoPairsNote then 1 else 0
}

// 1 when every slot is in the run shape.
function {:opaque} RunShapeCode(o: Out): int
{
  if o.fpr != MRNone && o.recall != MRNone && o.precision != MRNone && o.f1 != MRNone &&
     o.confusion != CNone && o.thresholdAssessed != MRNone && o.algorithmAssessed != MANone &&
     o.note == SyntheticNote then 1 else 0
}

// 1 when the assessed algorithm is the input algorithm.
function {:opaque} AlgMatchesInputCode(o: Out, a: Alg): int
{
  if o.algorithmAssessed == MASome(a) then 1 else 0
}

// 1 when the assessed threshold is the given threshold.
function {:opaque} ThreshMatchesClampCode(o: Out, t: real): int
{
  if o.thresholdAssessed == MRSome(t) then 1 else 0
}

// 2 when every confusion count is non-negative.
function {:opaque} CountsNonnegCode(o: Out): int
{
  match o.confusion
  case CNone => 2
  case CSome(c) => if 0 <= c.tp && 0 <= c.fp && 0 <= c.tn && 0 <= c.fn then 2 else 0
}

// 2 when each confusion count is at most the sum of all four counts.
function {:opaque} CountsBoundedCode(o: Out): int
{
  match o.confusion
  case CNone => 2
  case CSome(c) =>
    if c.tp <= c.tp + c.fp + c.tn + c.fn && c.fp <= c.tp + c.fp + c.tn + c.fn &&
       c.tn <= c.tp + c.fp + c.tn + c.fn && c.fn <= c.tp + c.fp + c.tn + c.fn then 2 else 0
}

// Total of the four confusion counts (0 when confusion is absent).
function {:opaque} ConfTotal(o: Out): int
{
  match o.confusion
  case CNone => 0
  case CSome(c) => c.tp + c.fp + c.tn + c.fn
}

// 2 when the assessed threshold is present only with a value in [0, 1].
function {:opaque} ThreshAssessedUnitCode(o: Out): int
{
  if o.thresholdAssessed == MRNone then 2
  else if 0.0 <= o.thresholdAssessed.v && o.thresholdAssessed.v <= 1.0 then 2 else 0
}

// 2 when every nullable-field presence pair is aligned across the output.
function {:opaque} ShapeAlignmentCode(o: Out): int
{
  if ((o.fpr == MRNone) == (o.confusion == CNone)) &&
     ((o.f1 == MRNone) == (o.recall == MRNone)) &&
     ((o.precision == MRNone) == (o.fpr == MRNone)) &&
     ((o.thresholdAssessed == MRNone) == (o.algorithmAssessed == MANone)) &&
     ((o.note == NoPairsNote) == (o.confusion == CNone)) then 2 else 0
}

// 2 when the output has the all-invalid edge shape.
function {:opaque} EmptyValidShapeCode(o: Out): int
{
  if o.confusion == CSome(Conf(0, 0, 0, 0)) && o.fpr == MRSome(0.0) &&
     o.recall == MRSome(0.0) && o.precision == MRSome(0.0) && o.f1 == MRSome(0.0) &&
     o.grade == GF && o.flags == [LowRecall] then 2 else 0
}

// 2 when the flag list has at most two entries.
function {:opaque} FlagsLenCode(o: Out): int
{
  if |o.flags| <= 2 then 2 else 0
}

// 0 when the grade is GF, 1 otherwise.
function {:opaque} NonFGradeCount(o: Out): int
{
  if o.grade == GF then 0 else 1
}

// 1 when HighFpr is in the flag list, 0 otherwise.
function {:opaque} HighFprFlagCount(o: Out): int
{
  if HighFpr in o.flags then 1 else 0
}

// Number of present optional real slots among fpr and f1.
function {:opaque} FprF1PresenceSum(o: Out): int
{
  (if o.fpr == MRNone then 0 else 1) + (if o.f1 == MRNone then 0 else 1)
}

// Number of present optional real slots among recall and precision.
function {:opaque} RecallPrecisionPresenceSum(o: Out): int
{
  (if o.recall == MRNone then 0 else 1) + (if o.precision == MRNone then 0 else 1)
}

method TwinCompute(alg: Alg, threshold: real, raw: seq<Pair>) returns (o: Out)
  ensures o.pairsEvaluated == |ValidPairs(raw)|
  ensures o.note == OutNote(raw)
  ensures o.algorithmAssessed == OutAlgorithm(raw, alg)
  ensures o.confusion == OutConfusion(raw)
  ensures o.fpr == OutFpr(raw)
  ensures o.recall == OutRecall(raw)
  ensures o.precision == OutPrecision(raw)
  ensures o.f1 == OutF1(raw)
  ensures o.grade == OutGrade(raw)
  ensures o.thresholdAssessed == OutThresholdAssessed(raw, Clamp01(threshold))
  ensures o.thresholdRecommendation == OutThresholdRec(raw, Clamp01(threshold))
  ensures o.flags == OutFlags(raw)
  ensures !Runs(raw) ==> o.pairsEvaluated == 0
  ensures !Runs(raw) ==> o.fpr == MRNone
  ensures !Runs(raw) ==> o.recall == MRNone
  ensures !Runs(raw) ==> o.precision == MRNone
  ensures !Runs(raw) ==> o.f1 == MRNone
  ensures !Runs(raw) ==> o.confusion == CNone
  ensures !Runs(raw) ==> o.thresholdAssessed == MRNone
  ensures !Runs(raw) ==> o.thresholdRecommendation == Clamp01(threshold)
  ensures !Runs(raw) ==> o.grade == GF
  ensures !Runs(raw) ==> o.algorithmAssessed == MANone
  ensures !Runs(raw) ==> o.note == NoPairsNote
  ensures !Runs(raw) ==> o.flags == [LowRecall]
  ensures Runs(raw) ==> o.note == SyntheticNote
  ensures Runs(raw) ==> o.algorithmAssessed == MASome(alg)
  ensures Runs(raw) ==> o.thresholdAssessed == MRSome(Clamp01(threshold))
  ensures Runs(raw) ==> o.confusion != CNone
  ensures Runs(raw) ==> o.fpr != MRNone
  ensures Runs(raw) ==> ((HighFpr in o.flags) <==> (Round4(FprOf(Counts(ValidPairs(raw)))) > 0.20))
  ensures Runs(raw) ==> ((LowRecall in o.flags) <==> (Round4(RecallOf(Counts(ValidPairs(raw)))) < 0.80))
  ensures (o.fpr == MRNone) <==> (o.confusion == CNone)
  ensures (o.f1 == MRNone) <==> (o.recall == MRNone)
  ensures (o.precision == MRNone) <==> (o.fpr == MRNone)
  ensures (o.thresholdAssessed == MRNone) <==> (o.algorithmAssessed == MANone)
  ensures (o.note == NoPairsNote) <==> (o.confusion == CNone)
  ensures 0 <= o.pairsEvaluated
  ensures o.pairsEvaluated <= |raw|
  ensures |o.flags| <= 2
  ensures o.thresholdAssessed != MRNone ==> 0.0 <= o.thresholdAssessed.v <= 1.0
  ensures Runs(raw) && |ValidPairs(raw)| == 0 ==> o.confusion == CSome(Conf(0, 0, 0, 0))
  ensures Runs(raw) && |ValidPairs(raw)| == 0 ==> o.fpr == MRSome(0.0)
  ensures Runs(raw) && |ValidPairs(raw)| == 0 ==> o.recall == MRSome(0.0)
  ensures Runs(raw) && |ValidPairs(raw)| == 0 ==> o.precision == MRSome(0.0)
  ensures Runs(raw) && |ValidPairs(raw)| == 0 ==> o.f1 == MRSome(0.0)
  ensures Runs(raw) && |ValidPairs(raw)| == 0 ==> o.grade == GF
  ensures Runs(raw) && |ValidPairs(raw)| == 0 ==> o.flags == [LowRecall]
  ensures o.grade == GA ==> Runs(raw)
  ensures o.grade != GF ==> Runs(raw)
  ensures HighFpr in o.flags ==> Runs(raw)
  ensures RealPresentCount(o) == (if Runs(raw) then 4 else 0)
  ensures ConfPresentCount(o) == (if Runs(raw) then 1 else 0)
  ensures AlgPresentCount(o) == (if Runs(raw) then 1 else 0)
  ensures NoteSyntheticCount(o) == (if Runs(raw) then 1 else 0)
  ensures NoteNoPairsCount(o) == (if Runs(raw) then 0 else 1)
  ensures ThreshAssessedPresentCount(o) == (if Runs(raw) then 1 else 0)
  ensures FirstHalfPresentCount(o) == (if Runs(raw) then 2 else 0)
  ensures SecondHalfPresentCount(o) == (if Runs(raw) then 3 else 0)
  ensures SixPresentCount(o) == (if Runs(raw) then 6 else 0)
  ensures RunNoteAlgCode(o) == (if Runs(raw) then 1 else 0)
  ensures AbsentRealPairCode(o) == (if Runs(raw) then 0 else 2)
  ensures AbsentConfAlgNoteCode(o) == (if Runs(raw) then 0 else 1)
  ensures RunCorePresentCode(o) == (if Runs(raw) then 1 else 0)
  ensures RefusalShapeCode(o) == (if Runs(raw) then 0 else 1)
  ensures RunShapeCode(o) == (if Runs(raw) then 1 else 0)
  ensures AlgMatchesInputCode(o, alg) == (if Runs(raw) then 1 else 0)
  ensures ThreshMatchesClampCode(o, Clamp01(threshold)) == (if Runs(raw) then 1 else 0)
  ensures CountsNonnegCode(o) == 2
  ensures CountsBoundedCode(o) == 2
  ensures ConfTotal(o) == |ValidPairs(raw)|
  ensures ThreshAssessedUnitCode(o) == 2
  ensures ShapeAlignmentCode(o) == 2
  ensures Runs(raw) && |ValidPairs(raw)| <= 0 ==> EmptyValidShapeCode(o) == 2
  ensures FlagsLenCode(o) == 2
  ensures NonFGradeCount(o) <= (if Runs(raw) then 1 else 0)
  ensures HighFprFlagCount(o) <= (if Runs(raw) then 1 else 0)
  ensures FprF1PresenceSum(o) == (if Runs(raw) then 2 else 0)
  ensures RecallPrecisionPresenceSum(o) == (if Runs(raw) then 2 else 0)
{
  reveal OutFlags();
  reveal OutThresholdRec();
  reveal RealPresentCount();
  reveal ConfPresentCount();
  reveal AlgPresentCount();
  reveal NoteSyntheticCount();
  reveal NoteNoPairsCount();
  reveal ThreshAssessedPresentCount();
  reveal FirstHalfPresentCount();
  reveal SecondHalfPresentCount();
  reveal SixPresentCount();
  reveal RunNoteAlgCode();
  reveal AbsentRealPairCode();
  reveal AbsentConfAlgNoteCode();
  reveal RunCorePresentCode();
  reveal RefusalShapeCode();
  reveal RunShapeCode();
  reveal AlgMatchesInputCode();
  reveal ThreshMatchesClampCode();
  reveal CountsNonnegCode();
  reveal CountsBoundedCode();
  reveal ConfTotal();
  reveal ThreshAssessedUnitCode();
  reveal ShapeAlignmentCode();
  reveal EmptyValidShapeCode();
  reveal FlagsLenCode();
  reveal NonFGradeCount();
  reveal HighFprFlagCount();
  reveal FprF1PresenceSum();
  reveal RecallPrecisionPresenceSum();
  ValidPairsLen(raw);
  if Runs(raw) {
    var fprR := Round4(FprOf(Counts(ValidPairs(raw))));
    var recR := Round4(RecallOf(Counts(ValidPairs(raw))));
    HighFprInFlags(fprR, recR);
    LowRecallInFlags(fprR, recR);
    FlagsForLen(fprR, recR);
    CountsNonneg(ValidPairs(raw));
    CountsTotal(ValidPairs(raw));
    if |ValidPairs(raw)| == 0 {
      Round4Zero();
      assert ValidPairs(raw) == [];
      assert Counts(ValidPairs(raw)) == Conf(0, 0, 0, 0);
      assert fprR == 0.0 && recR == 0.0;
      assert Round4(PrecOf(Counts(ValidPairs(raw)))) == 0.0;
      assert F1Of(Counts(ValidPairs(raw))) == 0.0;
      assert OutFpr(raw) == MRSome(0.0);
      assert OutRecall(raw) == MRSome(0.0);
      assert OutPrecision(raw) == MRSome(0.0);
      assert OutF1(raw) == MRSome(0.0);
      assert OutGrade(raw) == GF;
      assert OutFlags(raw) == [LowRecall];
    }
  } else {
    assert raw == [];
    assert ValidPairs(raw) == [];
  }
  o := Out(OutFpr(raw), OutRecall(raw), OutPrecision(raw), OutF1(raw), OutConfusion(raw),
           OutThresholdAssessed(raw, Clamp01(threshold)), OutThresholdRec(raw, Clamp01(threshold)),
           OutGrade(raw), |ValidPairs(raw)|, OutAlgorithm(raw, alg), OutNote(raw), OutFlags(raw));
}

method TwinComputeFull(alg: Alg, threshold: real, raw: seq<Pair>) returns (o: Out)
{
  o := TwinCompute(alg, threshold, raw);
}

method AssertSpec(alg: Alg, threshold: real, raw: seq<Pair>)
{
  var o := TwinCompute(alg, threshold, raw);
  assert o.pairsEvaluated == |ValidPairs(raw)|;
  assert o.note == OutNote(raw);
  assert o.algorithmAssessed == OutAlgorithm(raw, alg);
  assert o.confusion == OutConfusion(raw);
  assert o.fpr == OutFpr(raw);
  assert o.recall == OutRecall(raw);
  assert o.precision == OutPrecision(raw);
  assert o.f1 == OutF1(raw);
  assert o.grade == OutGrade(raw);
  assert o.thresholdAssessed == OutThresholdAssessed(raw, Clamp01(threshold));
  assert o.thresholdRecommendation == OutThresholdRec(raw, Clamp01(threshold));
  assert o.flags == OutFlags(raw);
  assert !Runs(raw) ==> o.pairsEvaluated == 0;
  assert !Runs(raw) ==> o.fpr == MRNone;
  assert !Runs(raw) ==> o.recall == MRNone;
  assert !Runs(raw) ==> o.precision == MRNone;
  assert !Runs(raw) ==> o.f1 == MRNone;
  assert !Runs(raw) ==> o.confusion == CNone;
  assert !Runs(raw) ==> o.thresholdAssessed == MRNone;
  assert !Runs(raw) ==> o.thresholdRecommendation == Clamp01(threshold);
  assert !Runs(raw) ==> o.grade == GF;
  assert !Runs(raw) ==> o.algorithmAssessed == MANone;
  assert !Runs(raw) ==> o.note == NoPairsNote;
  assert !Runs(raw) ==> o.flags == [LowRecall];
  assert Runs(raw) ==> o.note == SyntheticNote;
  assert Runs(raw) ==> o.algorithmAssessed == MASome(alg);
  assert Runs(raw) ==> o.thresholdAssessed == MRSome(Clamp01(threshold));
  assert Runs(raw) ==> o.confusion != CNone;
  assert Runs(raw) ==> o.fpr != MRNone;
  assert Runs(raw) ==> ((HighFpr in o.flags) <==> (Round4(FprOf(Counts(ValidPairs(raw)))) > 0.20));
  assert Runs(raw) ==> ((LowRecall in o.flags) <==> (Round4(RecallOf(Counts(ValidPairs(raw)))) < 0.80));
  assert (o.fpr == MRNone) <==> (o.confusion == CNone);
  assert (o.f1 == MRNone) <==> (o.recall == MRNone);
  assert (o.precision == MRNone) <==> (o.fpr == MRNone);
  assert (o.thresholdAssessed == MRNone) <==> (o.algorithmAssessed == MANone);
  assert (o.note == NoPairsNote) <==> (o.confusion == CNone);
  assert 0 <= o.pairsEvaluated;
  assert o.pairsEvaluated <= |raw|;
  assert |o.flags| <= 2;
  assert o.thresholdAssessed != MRNone ==> 0.0 <= o.thresholdAssessed.v <= 1.0;
  assert Runs(raw) && |ValidPairs(raw)| == 0 ==> o.confusion == CSome(Conf(0, 0, 0, 0));
  assert Runs(raw) && |ValidPairs(raw)| == 0 ==> o.fpr == MRSome(0.0);
  assert Runs(raw) && |ValidPairs(raw)| == 0 ==> o.recall == MRSome(0.0);
  assert Runs(raw) && |ValidPairs(raw)| == 0 ==> o.precision == MRSome(0.0);
  assert Runs(raw) && |ValidPairs(raw)| == 0 ==> o.f1 == MRSome(0.0);
  assert Runs(raw) && |ValidPairs(raw)| == 0 ==> o.grade == GF;
  assert Runs(raw) && |ValidPairs(raw)| == 0 ==> o.flags == [LowRecall];
  assert o.grade == GA ==> Runs(raw);
  assert o.grade != GF ==> Runs(raw);
  assert HighFpr in o.flags ==> Runs(raw);
  assert RealPresentCount(o) == (if Runs(raw) then 4 else 0);
  assert ConfPresentCount(o) == (if Runs(raw) then 1 else 0);
  assert AlgPresentCount(o) == (if Runs(raw) then 1 else 0);
  assert NoteSyntheticCount(o) == (if Runs(raw) then 1 else 0);
  assert NoteNoPairsCount(o) == (if Runs(raw) then 0 else 1);
  assert ThreshAssessedPresentCount(o) == (if Runs(raw) then 1 else 0);
  assert FirstHalfPresentCount(o) == (if Runs(raw) then 2 else 0);
  assert SecondHalfPresentCount(o) == (if Runs(raw) then 3 else 0);
  assert SixPresentCount(o) == (if Runs(raw) then 6 else 0);
  assert RunNoteAlgCode(o) == (if Runs(raw) then 1 else 0);
  assert AbsentRealPairCode(o) == (if Runs(raw) then 0 else 2);
  assert AbsentConfAlgNoteCode(o) == (if Runs(raw) then 0 else 1);
  assert RunCorePresentCode(o) == (if Runs(raw) then 1 else 0);
  assert RefusalShapeCode(o) == (if Runs(raw) then 0 else 1);
  assert RunShapeCode(o) == (if Runs(raw) then 1 else 0);
  assert AlgMatchesInputCode(o, alg) == (if Runs(raw) then 1 else 0);
  assert ThreshMatchesClampCode(o, Clamp01(threshold)) == (if Runs(raw) then 1 else 0);
  assert CountsNonnegCode(o) == 2;
  assert CountsBoundedCode(o) == 2;
  assert ConfTotal(o) == |ValidPairs(raw)|;
  assert ThreshAssessedUnitCode(o) == 2;
  assert ShapeAlignmentCode(o) == 2;
  assert Runs(raw) && |ValidPairs(raw)| <= 0 ==> EmptyValidShapeCode(o) == 2;
  assert FlagsLenCode(o) == 2;
  assert NonFGradeCount(o) <= (if Runs(raw) then 1 else 0);
  assert HighFprFlagCount(o) <= (if Runs(raw) then 1 else 0);
  assert FprF1PresenceSum(o) == (if Runs(raw) then 2 else 0);
  assert RecallPrecisionPresenceSum(o) == (if Runs(raw) then 2 else 0);
}

method TwinPostconditionConsumer(alg: Alg, threshold: real, raw: seq<Pair>)
{
  var o := TwinCompute(alg, threshold, raw);
  assert o.pairsEvaluated == |ValidPairs(raw)|;
  assert o.note == OutNote(raw);
  assert o.algorithmAssessed == OutAlgorithm(raw, alg);
  assert o.confusion == OutConfusion(raw);
  assert o.fpr == OutFpr(raw);
  assert o.recall == OutRecall(raw);
  assert o.precision == OutPrecision(raw);
  assert o.f1 == OutF1(raw);
  assert o.grade == OutGrade(raw);
  assert o.thresholdAssessed == OutThresholdAssessed(raw, Clamp01(threshold));
  assert o.thresholdRecommendation == OutThresholdRec(raw, Clamp01(threshold));
  assert o.flags == OutFlags(raw);
}

method ConcreteConsumer()
{
  Round4One();
  Round4Zero();
  reveal Clamp01();
  reveal OutFlags();
  reveal OutThresholdRec();
  var raw := [Pair(1.0, true, true, true)];
  var o := TwinCompute(Lev, 0.80, raw);
  assert o.pairsEvaluated == 1;
  assert o.confusion == CSome(Conf(1, 0, 0, 0));
  assert o.fpr == MRSome(0.0);
  assert o.recall == MRSome(1.0);
  assert o.precision == MRSome(1.0);
  assert o.f1 == MRSome(1.0);
  assert o.grade == GA;
  assert o.thresholdAssessed == MRSome(0.8);
  assert o.thresholdRecommendation == 0.60;
  assert o.algorithmAssessed == MASome(Lev);
  assert o.note == SyntheticNote;
  assert o.flags == [];

  var r := TwinCompute(JaroWinkler, 0.80, []);
  assert r.pairsEvaluated == 0;
  assert r.confusion == CNone;
  assert r.fpr == MRNone;
  assert r.grade == GF;
  assert r.thresholdRecommendation == 0.80;
  assert r.algorithmAssessed == MANone;
  assert r.note == NoPairsNote;
  assert r.flags == [LowRecall];
}

lemma WitnessRunOnePair()
  ensures Runs([Pair(1.0, true, true, true)]) == true
  ensures Counts(ValidPairs([Pair(1.0, true, true, true)])) == Conf(1, 0, 0, 0)
  ensures OutFpr([Pair(1.0, true, true, true)]) == MRSome(0.0)
  ensures OutRecall([Pair(1.0, true, true, true)]) == MRSome(1.0)
  ensures OutPrecision([Pair(1.0, true, true, true)]) == MRSome(1.0)
  ensures OutF1([Pair(1.0, true, true, true)]) == MRSome(1.0)
  ensures OutGrade([Pair(1.0, true, true, true)]) == GA
  ensures OutFlags([Pair(1.0, true, true, true)]) == []
{
  reveal OutFlags();
  Round4Zero();
  Round4One();
}

lemma WitnessRefusal()
  ensures Runs([]) == false
  ensures OutNote([]) == NoPairsNote
  ensures OutAlgorithm([], Phonetic) == MANone
  ensures OutThresholdAssessed([], 0.8) == MRNone
  ensures OutThresholdRec([], 0.8) == 0.8
  ensures OutGrade([]) == GF
  ensures OutFlags([]) == [LowRecall]
{
  reveal OutFlags();
  reveal OutThresholdRec();
}

lemma WitnessAllInvalid()
  ensures Runs([Pair(0.0, false, true, false)]) == true
  ensures ValidPairs([Pair(0.0, false, true, false)]) == []
  ensures OutFpr([Pair(0.0, false, true, false)]) == MRSome(0.0)
  ensures OutConfusion([Pair(0.0, false, true, false)]) == CSome(Conf(0, 0, 0, 0))
  ensures OutGrade([Pair(0.0, false, true, false)]) == GF
  ensures OutFlags([Pair(0.0, false, true, false)]) == [LowRecall]
  ensures OutNote([Pair(0.0, false, true, false)]) == SyntheticNote
{
  reveal OutFlags();
  Round4Zero();
}

lemma WitnessThresholdScan()
  ensures BestThresh([Pair(1.0, true, true, true)], 0.80) == 0.60
{
}

// Original farm-model TwinCompute contract clause labels, kept out of the ensures block:
// R1
// R1
// R1
// R2
// R3
// R4
// R5
// R6
// R7
// R8
// R9
// R10
