// Dafny model of compute(pp).output_payload for a post-trade timing classifier.
// Raw parameters are tagged by value kind. Text is a sequence of UTF-16 code units.
// Finite numbers arrive as exact rationals and their JavaScript decimal text; non-finite
// numbers carry separate tags. Declared offsets are limited to integral minutes within
// one million minutes of UTC, keeping epoch and margin arithmetic exact in binary64.
// No clock or host locale is used. Rationale is outside this twin.
// compliance_flags is outside output_payload and is not modelled.

type str = seq<int>
datatype J = JUndef | JNull | JBool(b: bool) | JNum(r: real, t: str) | JNaN | JPosInf | JNegInf | JStr(s: str) | JArr(a: seq<J>) | JObj(es: seq<(str, J)>)
datatype OptJ = NoJ | JustJ(v: J)
datatype OptStr = NoStr | Str(s: str)
datatype OptNum = NoNum | Num(r: real)
datatype Work = Work(step: str, achieved: str, cutoffT: str, cutoffB: str, synth: OptStr)
datatype PRes = PFail(reason: str) | POk(epoch: real, source: str)
datatype StepOut = StepOut(
  step: str,
  synthesised_from: OptStr,
  achieved_at: str,
  achieved_epoch_seconds: OptNum,
  achieved_offset_source: OptStr,
  cutoff_target: str,
  cutoff_target_epoch_seconds: OptNum,
  cutoff_baseline: str,
  cutoff_baseline_epoch_seconds: OptNum,
  margin_seconds: OptNum,
  margin_seconds_baseline: OptNum,
  status: str,
  status_baseline: str,
  breaches_under_target_only: bool,
  baseline_not_compared: bool,
  undetermined_reason: OptStr
)
datatype Out = Out(
  trade_ref: str,
  target_cycle: str,
  baseline_cycle: str,
  cycle_compared: str,
  time_zone_offset_minutes: OptNum,
  at_risk_margin_seconds: real,
  trade_timestamp: str,
  venue_cutoff: str,
  verdict: str,
  verdict_reason: str,
  first_failing_step: OptStr,
  first_newly_breaching_step: OptStr,
  steps: seq<StepOut>,
  step_count: int,
  breached_count: int,
  at_risk_count: int,
  on_time_count: int,
  undetermined_count: int,
  newly_breaching_count: int,
  baseline_not_compared_count: int,
  note: str
)
datatype Outcome = Outside | Answered(c: Out)


opaque function U(t: string): str
{
  seq(|t|, i requires 0 <= i < |t| => t[i] as int)
}

opaque function Find(es: seq<(str, J)>, k: str): OptJ
  decreases |es|
{
  if |es| == 0 then NoJ
  else if es[0].0 == k then JustJ(es[0].1)
  else Find(es[1..], k)
}

opaque function Get(v: J, k: str): J
{
  match v
  case JObj(es) =>
    var f := Find(es, k);
    if f.JustJ? then f.v else JUndef
  case _ => JUndef
}

opaque function Pk(pp: J, k: string): J
{
  Get(pp, U(k))
}

// ---- JavaScript trim and value reads ----

opaque function Space(c: int): bool
{
  c == 9 || (10 <= c && c <= 13) || c == 32 || c == 160 || c == 5760 ||
  (8192 <= c && c <= 8202) || c == 8232 || c == 8233 || c == 8239 || c == 8287 ||
  c == 12288 || c == 65279
}

opaque function TrimL(s: str): str
  decreases |s|
{
  if |s| > 0 && Space(s[0]) then TrimL(s[1..]) else s
}

opaque function TrimR(s: str): str
  decreases |s|
{
  if |s| > 0 && Space(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s
}

opaque function Trim(s: str): str
{
  TrimR(TrimL(s))
}

opaque function RawStr(v: J): str
{
  match v
  case JStr(s) => s
  case _ => []
}

opaque function IsNonEmptyStr(v: J): bool
{
  match v
  case JStr(s) => |Trim(s)| > 0
  case _ => false
}

opaque function TradeRef(pp: J): str
{
  var v := Pk(pp, "trade_ref");
  if IsNonEmptyStr(v) then RawStr(v) else []
}

opaque function TargetCycle(pp: J): str
{
  var v := Pk(pp, "target_cycle");
  if IsNonEmptyStr(v) then Trim(RawStr(v)) else U("T+1")
}

opaque function BaselineCycle(pp: J): str
{
  var v := Pk(pp, "baseline_cycle");
  if IsNonEmptyStr(v) then Trim(RawStr(v)) else U("T+2")
}

opaque function IsDeclared(pp: J): bool
{
  match Pk(pp, "time_zone_offset_minutes")
  case JNum(r, t) => true
  case _ => false
}

opaque function DeclaredOffset(pp: J): real
{
  match Pk(pp, "time_zone_offset_minutes")
  case JNum(r, t) => r
  case _ => 0.0
}

opaque function TimeZoneOpt(pp: J): OptNum
{
  match Pk(pp, "time_zone_offset_minutes")
  case JNum(r, t) => Num(r)
  case _ => NoNum
}

opaque function AtRiskMargin(pp: J): real
{
  match Pk(pp, "at_risk_margin_seconds")
  case JNum(r, t) => if r > 0.0 then r else 0.0
  case _ => 0.0
}

opaque function TradeTimestamp(pp: J): str
{
  var v := Pk(pp, "trade_timestamp");
  if IsNonEmptyStr(v) then RawStr(v) else []
}

opaque function VenueCutoff(pp: J): str
{
  var v := Pk(pp, "venue_cutoff");
  if IsNonEmptyStr(v) then RawStr(v) else []
}

// ---- decimal rendering of exact rational values ----

opaque function AbsDigits(n: nat): str
  decreases n
{
  if n < 10 then [48 + n] else AbsDigits(n / 10) + [48 + n % 10]
}

opaque function IntText(n: int): str
{
  if n == 0 then U("0")
  else if n < 0 then U("-") + AbsDigits((-n) as nat)
  else AbsDigits(n as nat)
}

// ---- ISO 8601 timestamp parsing ----

opaque const R_MISSING: str := U("No timestamp was supplied for this step.")
opaque const R_REGEX: str := U("The timestamp is not an ISO 8601 value of the form YYYY-MM-DDTHH:MM:SS with an optional Z or +HH:MM offset.")
opaque const R_RANGE: str := U("The timestamp names a calendar or clock field outside its permitted range.")
opaque const R_DATE: str := U("The timestamp names a calendar date that does not exist in that month.")
opaque const S_UTC: str := U("explicit_utc")
opaque const S_OFFSET: str := U("explicit_offset")
opaque const S_DECLARED: str := U("declared_time_zone_offset_minutes")
opaque const S_UNDECLARED: str := U("no_offset_declared_treated_as_utc")

opaque function IsDigC(c: int): bool
{
  48 <= c && c <= 57
}

opaque function At(s: str, i: int): int
{
  if 0 <= i && i < |s| then s[i] else -1
}

opaque function D2(s: str, i: int): int
{
  (At(s, i) - 48) * 10 + (At(s, i + 1) - 48)
}

opaque function D4(s: str, i: int): int
{
  ((At(s, i) - 48) * 10 + (At(s, i + 1) - 48)) * 100 + (At(s, i + 2) - 48) * 10 + (At(s, i + 3) - 48)
}

opaque function TailOk(t: str, p: int): bool
{
  if p < 0 || p > |t| then false
  else if p == |t| then true
  else if p + 1 == |t| then At(t, p) == 90
  else if p + 6 == |t| && (At(t, p) == 43 || At(t, p) == 45) && IsDigC(At(t, p + 1)) && IsDigC(At(t, p + 2)) && At(t, p + 3) == 58 && IsDigC(At(t, p + 4)) && IsDigC(At(t, p + 5)) then true
  else false
}

opaque function TsShapeOk(t: str): bool
{
  if |t| < 16 then false
  else if !(IsDigC(At(t, 0)) && IsDigC(At(t, 1)) && IsDigC(At(t, 2)) && IsDigC(At(t, 3)) && At(t, 4) == 45) then false
  else if !(IsDigC(At(t, 5)) && IsDigC(At(t, 6)) && At(t, 7) == 45 && IsDigC(At(t, 8)) && IsDigC(At(t, 9))) then false
  else if !((At(t, 10) == 84 || At(t, 10) == 32) && IsDigC(At(t, 11)) && IsDigC(At(t, 12)) && At(t, 13) == 58 && IsDigC(At(t, 14)) && IsDigC(At(t, 15))) then false
  else if |t| == 16 then true
  else if At(t, 16) == 58 then
    if |t| < 19 then false
    else if !(IsDigC(At(t, 17)) && IsDigC(At(t, 18))) then false
    else TailOk(t, 19)
  else TailOk(t, 16)
}

opaque function HasSecs(t: str): bool
{
  |t| > 16 && At(t, 16) == 58
}

opaque function LeapY(y: int): bool
{
  (y % 4 == 0 && y % 100 != 0) || y % 400 == 0
}

opaque function DaysInMonth(y: int, mo: int): int
{
  if mo == 2 then (if LeapY(y) then 29 else 28)
  else if mo == 4 || mo == 6 || mo == 9 || mo == 11 then 30
  else 31
}

opaque function DaysFromCivil(y: int, mo: int, d: int): int
{
  var yy := y - (if mo <= 2 then 1 else 0);
  var era := yy / 400;
  var yoe := yy - era * 400;
  var mp := mo + (if mo > 2 then -3 else 9);
  var doy := (153 * mp + 2) / 5 + d - 1;
  var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy;
  era * 146097 + doe - 719468
}

opaque function BaseSecs(y: int, mo: int, d: int, h: int, mi: int, s: int): int
{
  DaysFromCivil(y, mo, d) * 86400 + h * 3600 + mi * 60 + s
}

opaque function ParseTs(s0: str, declared: bool, off: real): PRes
{
  if |Trim(s0)| == 0 then PFail(R_MISSING)
  else
    var t := Trim(s0);
    if !TsShapeOk(t) then PFail(R_REGEX)
    else
      var y := D4(t, 0);
      var mo := D2(t, 5);
      var d := D2(t, 8);
      var h := D2(t, 11);
      var mi := D2(t, 14);
      var sec := if HasSecs(t) then D2(t, 17) else 0;
      if mo < 1 || mo > 12 || d < 1 || d > 31 || h > 23 || mi > 59 || sec > 59 then PFail(R_RANGE)
      else if y < 100 || d > DaysInMonth(y, mo) then PFail(R_DATE)
      else
        var base := BaseSecs(y, mo, d, h, mi, sec) as real;
        var p := if HasSecs(t) then 19 else 16;
        if p == |t| then
          if declared then POk(base - off * 60.0, S_DECLARED)
          else POk(base, S_UNDECLARED)
        else if At(t, p) == 90 then POk(base, S_UTC)
        else
          var sign := if At(t, p) == 45 then -1 else 1;
          var om := sign * (D2(t, p + 1) * 60 + D2(t, p + 4));
          POk(base - (om as real) * 60.0, S_OFFSET)
}

opaque function PEpochOpt(p: PRes): OptNum
{
  match p
  case POk(e, s) => Num(e)
  case PFail(r) => NoNum
}

opaque function PSourceOpt(p: PRes): OptStr
{
  match p
  case POk(e, s) => Str(s)
  case PFail(r) => NoStr
}

opaque function CutMargin(cutP: PRes, achP: PRes): OptNum
{
  match cutP
  case POk(ce, cs) =>
    (match achP
     case POk(ae, asrc) => Num(ce - ae)
     case PFail(ar) => NoNum)
  case PFail(cr) => NoNum
}

opaque function StatusFor(m: OptNum, band: real): str
{
  match m
  case NoNum => U("undetermined")
  case Num(x) => if x < 0.0 then U("breached") else if band > 0.0 && x <= band then U("at_risk") else U("on_time")
}

opaque function UndetReason(a: PRes, ct: PRes, m: OptNum): OptStr
{
  match m
  case Num(x) => NoStr
  case NoNum =>
    (match a
     case PFail(ar) => Str(ar)
     case POk(ae, asrc) =>
       (match ct
        case PFail(cr) => Str(cr)
        case POk(ce, cs) => NoStr))
}

// ---- work steps ----

opaque function SuppliedList(pp: J): seq<J>
{
  match Pk(pp, "steps")
  case JArr(a) => a
  case _ => []
}

opaque function WorkOfRaw(raw: J, idx: int): Work
{
  var v := Get(raw, U("step"));
  var nm := if IsNonEmptyStr(v) then RawStr(v) else U("(unnamed-step-") + IntText(idx) + U(")");
  var a := Get(raw, U("achieved_at"));
  var ct := Get(raw, U("cutoff_target"));
  var cb := Get(raw, U("cutoff_baseline"));
  Work(nm,
    if IsNonEmptyStr(a) then RawStr(a) else [],
    if IsNonEmptyStr(ct) then RawStr(ct) else [],
    if IsNonEmptyStr(cb) then RawStr(cb) else [],
    NoStr)
}

opaque function SuppliedWorks(pp: J): seq<Work>
{
  seq(|SuppliedList(pp)|, i requires 0 <= i < |SuppliedList(pp)| => WorkOfRaw(SuppliedList(pp)[i], i))
}

opaque function SynthWorks(pp: J): seq<Work>
{
  var tt := TradeTimestamp(pp);
  var vc := VenueCutoff(pp);
  if |tt| > 0 && |vc| > 0 then
    [Work(U("trade_execution"), tt, vc, vc, Str(U("trade_timestamp and venue_cutoff")))]
  else []
}

opaque function WorkSteps(pp: J): seq<Work>
{
  SynthWorks(pp) + SuppliedWorks(pp)
}

opaque function StepOf(w: Work, band: real, declared: bool, off: real): StepOut
{
  var a := ParseTs(w.achieved, declared, off);
  var ct := ParseTs(w.cutoffT, declared, off);
  var cb := ParseTs(w.cutoffB, declared, off);
  var m := CutMargin(ct, a);
  var mb := CutMargin(cb, a);
  var st := StatusFor(m, band);
  var sb := StatusFor(mb, band);
  var ur := UndetReason(a, ct, m);
  StepOut(w.step, w.synth, w.achieved, PEpochOpt(a), PSourceOpt(a),
    w.cutoffT, PEpochOpt(ct), w.cutoffB, PEpochOpt(cb),
    m, mb, st, sb,
    st == U("breached") && sb == U("on_time"), mb.NoNum?, ur)
}

opaque function OutsideOffset(pp: J): bool
{
  match Pk(pp, "time_zone_offset_minutes")
  case JNum(r, _) => r < -1000000.0 || r > 1000000.0 || r != (r.Floor as real)
  case _ => false
}

opaque function StepsOf(ws: seq<Work>, band: real, declared: bool, off: real): seq<StepOut>
{
  seq(|ws|, i requires 0 <= i < |ws| => StepOf(ws[i], band, declared, off))
}

// First matching indices are computed by a left-to-right scan of the result rows.
opaque predicate FirstIndex(ss: seq<StepOut>, newly: bool, j: int)
{
  -1 <= j < |ss| &&
  (j >= 0 ==> (if newly then ss[j].breaches_under_target_only else ss[j].status == U("breached"))) &&
  (forall i | 0 <= i < |ss| && (j < 0 || i < j) :: !(if newly then ss[i].breaches_under_target_only else ss[i].status == U("breached")))
}

method First(ss: seq<StepOut>, newly: bool) returns (j: int)
  ensures -1 <= j < |ss|
  ensures FirstIndex(ss, newly, j)
{
  hide *;
  reveal FirstIndex;
  j := -1;
  var i := 0;
  while i < |ss|
    invariant 0 <= i <= |ss|
    invariant j == -1
    invariant forall k | 0 <= k < i :: !(if newly then ss[k].breaches_under_target_only else ss[k].status == U("breached"))
    decreases |ss| - i
  {
    if (if newly then ss[i].breaches_under_target_only else ss[i].status == U("breached")) {
      return i;
    }
    i := i + 1;
  }
}

opaque function OptStrVal(o: OptStr): str
{
  if o.Str? then o.s else []
}

opaque const NOTE_TEXT: str := U("Deterministic classification of post-trade step timings the caller supplies, comparing each step against a target-cycle cut-off and a baseline-cycle cut-off to identify which steps the shorter cycle is what breaks. Every cut-off is a caller input: no market or venue cut-off table is shipped, because a table of cut-offs is a maintenance duty that would silently go false. No clock is read and nothing is compared against the present moment. This tool observes no venue, no central securities depository and no matching platform, and it is not monitoring. It computes no settlement penalty, which is a separate concern, and it makes no claim about markets outside the cycle change the caller declares. It is not legal, tax or regulatory advice.")
opaque const V_NO_STEPS: str := U("No post-trade step was supplied, so there is nothing to classify. Each step needs an achieved timestamp and a cut-off for the target cycle, and a cut-off for the baseline cycle if the run is to say whether a breach is new.")

opaque function AtRiskText(pp: J): str
{
  match Pk(pp, "at_risk_margin_seconds")
  case JNum(r, t) => if r > 0.0 then t else U("0")
  case _ => U("0")
}

opaque function VerdictReasonOf( v: str, t: str, b: str, bc: int, nw: int, ar: int, un: int, ot: int, f: OptStr, g: OptStr, bandText: str): str
{
  if v == U("no_steps_supplied") then V_NO_STEPS
  else if v == U("breaches_introduced_by_target_cycle") then
    IntText(nw) + U(" step(s) breach under ") + t + U(" that met their ") + b + U(" cut-off. The first is ") +
      OptStrVal(g) + U(".")
  else if v == U("breached_baseline_not_comparable") then
    IntText(bc) + U(" step(s) breach under ") + t + U(". At least one of them carries no usable ") + b +
      U(" cut-off, so this run cannot say whether the shorter cycle is what breaks it. The first failing step is ") +
      OptStrVal(f) + U(".")
  else if v == U("breached_under_both_cycles") then
    IntText(bc) + U(" step(s) breach under ") + t + U(", and none of them met their ") + b +
      U(" cut-off either, so on these timings the shorter cycle is not what breaks them. The first failing step is ") +
      OptStrVal(f) + U(".")
  else if v == U("at_risk_under_target_cycle") then
    U("No step breaches under ") + t + U(", and ") + IntText(ar) +
      U(" step(s) clear their cut-off inside the declared at-risk band of ") + bandText + U(" second(s).")
  else if v == U("timings_incomplete") then
    U("No step could be classified against ") + t + U(". Every supplied step is missing a usable achieved timestamp or a usable cut-off.")
  else if v == U("on_time_with_timings_incomplete") then
    U("Every one of the ") + IntText(ot) + U(" step(s) this run could classify clears its ") + t +
      U(" cut-off, but ") + IntText(un) + U(" step(s) could not be classified at all. This is not a ready result.")
  else
    U("Every step this run could classify clears its ") + t + U(" cut-off on the timings supplied.")
}

opaque predicate RuleBreachedCount(pp: J, c: Out)
{
  c.breached_count == |set i | 0 <= i < |c.steps| && c.steps[i].status == U("breached") :: i|
}

opaque predicate RuleAtRiskCount(pp: J, c: Out)
{
  c.at_risk_count == |set i | 0 <= i < |c.steps| && c.steps[i].status == U("at_risk") :: i|
}

opaque predicate RuleOnTimeCount(pp: J, c: Out)
{
  c.on_time_count == |set i | 0 <= i < |c.steps| && c.steps[i].status == U("on_time") :: i|
}

opaque predicate RuleUndeterminedCount(pp: J, c: Out)
{
  c.undetermined_count == |set i | 0 <= i < |c.steps| && c.steps[i].status == U("undetermined") :: i|
}

opaque predicate RuleNewlyBreachingCount(pp: J, c: Out)
{
  c.newly_breaching_count == |set i | 0 <= i < |c.steps| && c.steps[i].breaches_under_target_only :: i|
}

opaque predicate RuleBaselineNotComparedCount(pp: J, c: Out)
{
  c.baseline_not_compared_count == |set i | 0 <= i < |c.steps| && c.steps[i].baseline_not_compared :: i|
}

opaque predicate RuleFailing(pp: J, c: Out)
{
  (if c.first_failing_step.NoStr? then (forall i | 0 <= i < |c.steps| :: !(c.steps[i].status == U("breached"))) else (exists i | 0 <= i < |c.steps| :: c.steps[i].status == U("breached") && c.first_failing_step == Str(c.steps[i].step) && (forall k | 0 <= k < i :: !(c.steps[k].status == U("breached")))))
}

opaque predicate RuleNew(pp: J, c: Out)
{
  (if c.first_newly_breaching_step.NoStr? then (forall i | 0 <= i < |c.steps| :: !(c.steps[i].breaches_under_target_only)) else (exists i | 0 <= i < |c.steps| :: c.steps[i].breaches_under_target_only && c.first_newly_breaching_step == Str(c.steps[i].step) && (forall k | 0 <= k < i :: !(c.steps[k].breaches_under_target_only))))
}

opaque predicate RuleVerdict(pp: J, c: Out)
{
  c.verdict == (if c.step_count == 0 then U("no_steps_supplied") else if c.newly_breaching_count > 0 then U("breaches_introduced_by_target_cycle") else if c.breached_count > 0 && (exists i | 0 <= i < |c.steps| :: c.steps[i].status == U("breached") && c.steps[i].baseline_not_compared) then U("breached_baseline_not_comparable") else if c.breached_count > 0 then U("breached_under_both_cycles") else if c.at_risk_count > 0 then U("at_risk_under_target_cycle") else if c.undetermined_count > 0 && c.on_time_count == 0 then U("timings_incomplete") else if c.undetermined_count > 0 then U("on_time_with_timings_incomplete") else U("on_time_under_target_cycle"))
}

opaque predicate RuleEchoRows(pp: J, c: Out)
{
  (forall i | 0 <= i < |c.steps| && i < |WorkSteps(pp)| :: (var z := c.steps[i]; var w := WorkSteps(pp)[i]; z.step == w.step && z.synthesised_from == w.synth && z.achieved_at == w.achieved && z.cutoff_target == w.cutoffT && z.cutoff_baseline == w.cutoffB))
}

opaque predicate RuleParsedRows(pp: J, c: Out)
{
  (forall i | 0 <= i < |c.steps| && i < |WorkSteps(pp)| :: (var z := c.steps[i]; var w := WorkSteps(pp)[i]; var aa := ParseTs(w.achieved, IsDeclared(pp), DeclaredOffset(pp)); z.achieved_epoch_seconds == (if aa.POk? then Num(aa.epoch) else NoNum) && z.achieved_offset_source == (if aa.POk? then Str(aa.source) else NoStr) && z.cutoff_target_epoch_seconds == PEpochOpt(ParseTs(w.cutoffT, IsDeclared(pp), DeclaredOffset(pp))) && z.cutoff_baseline_epoch_seconds == PEpochOpt(ParseTs(w.cutoffB, IsDeclared(pp), DeclaredOffset(pp)))))
}

opaque predicate RuleTargetMargin(pp: J, c: Out)
{
  (forall i | 0 <= i < |c.steps| && i < |WorkSteps(pp)| :: (var z := c.steps[i]; var w := WorkSteps(pp)[i]; z.margin_seconds == (if z.cutoff_target_epoch_seconds.Num? && z.achieved_epoch_seconds.Num? then Num(z.cutoff_target_epoch_seconds.r - z.achieved_epoch_seconds.r) else NoNum)))
}

opaque predicate RuleBaselineMargin(pp: J, c: Out)
{
  (forall i | 0 <= i < |c.steps| && i < |WorkSteps(pp)| :: (var z := c.steps[i]; var w := WorkSteps(pp)[i]; z.margin_seconds_baseline == (if z.cutoff_baseline_epoch_seconds.Num? && z.achieved_epoch_seconds.Num? then Num(z.cutoff_baseline_epoch_seconds.r - z.achieved_epoch_seconds.r) else NoNum)))
}

opaque predicate RuleTargetStatus(pp: J, c: Out)
{
  (forall i | 0 <= i < |c.steps| && i < |WorkSteps(pp)| :: (var z := c.steps[i]; var w := WorkSteps(pp)[i]; z.status == (if z.margin_seconds.NoNum? then U("undetermined") else if z.margin_seconds.r < 0.0 then U("breached") else if c.at_risk_margin_seconds > 0.0 && z.margin_seconds.r <= c.at_risk_margin_seconds then U("at_risk") else U("on_time"))))
}

opaque predicate RuleBaselineStatus(pp: J, c: Out)
{
  (forall i | 0 <= i < |c.steps| && i < |WorkSteps(pp)| :: (var z := c.steps[i]; var w := WorkSteps(pp)[i]; z.status_baseline == (if z.margin_seconds_baseline.NoNum? then U("undetermined") else if z.margin_seconds_baseline.r < 0.0 then U("breached") else if c.at_risk_margin_seconds > 0.0 && z.margin_seconds_baseline.r <= c.at_risk_margin_seconds then U("at_risk") else U("on_time"))))
}

opaque predicate RuleFlags(pp: J, c: Out)
{
  (forall i | 0 <= i < |c.steps| && i < |WorkSteps(pp)| :: (var z := c.steps[i]; var w := WorkSteps(pp)[i]; z.breaches_under_target_only == (z.status == U("breached") && z.status_baseline == U("on_time")) && z.baseline_not_compared == z.margin_seconds_baseline.NoNum?))
}

opaque predicate RuleWhyUndetermined(pp: J, c: Out)
{
  (forall i | 0 <= i < |c.steps| && i < |WorkSteps(pp)| :: (var z := c.steps[i]; var w := WorkSteps(pp)[i]; var aa := ParseTs(w.achieved, IsDeclared(pp), DeclaredOffset(pp)); var tt := ParseTs(w.cutoffT, IsDeclared(pp), DeclaredOffset(pp)); z.undetermined_reason == (if z.margin_seconds.Num? then NoStr else if aa.PFail? then Str(aa.reason) else if tt.PFail? then Str(tt.reason) else NoStr)))
}

opaque function CalculateBreachedCount(ss: seq<StepOut>): int
{
  |set i | 0 <= i < |ss| && ss[i].status == U("breached") :: i|
}

opaque function CalculateAtRiskCount(ss: seq<StepOut>): int
{
  |set i | 0 <= i < |ss| && ss[i].status == U("at_risk") :: i|
}

opaque function CalculateOnTimeCount(ss: seq<StepOut>): int
{
  |set i | 0 <= i < |ss| && ss[i].status == U("on_time") :: i|
}

opaque function CalculateUndeterminedCount(ss: seq<StepOut>): int
{
  |set i | 0 <= i < |ss| && ss[i].status == U("undetermined") :: i|
}

opaque function CalculateNewlyBreachingCount(ss: seq<StepOut>): int
{
  |set i | 0 <= i < |ss| && ss[i].breaches_under_target_only :: i|
}

opaque function CalculateBaselineNotComparedCount(ss: seq<StepOut>): int
{
  |set i | 0 <= i < |ss| && ss[i].baseline_not_compared :: i|
}

opaque function Decide(c: Out): str
{
  (if c.step_count == 0 then U("no_steps_supplied") else if c.newly_breaching_count > 0 then U("breaches_introduced_by_target_cycle") else if c.breached_count > 0 && (exists i | 0 <= i < |c.steps| :: c.steps[i].status == U("breached") && c.steps[i].baseline_not_compared) then U("breached_baseline_not_comparable") else if c.breached_count > 0 then U("breached_under_both_cycles") else if c.at_risk_count > 0 then U("at_risk_under_target_cycle") else if c.undetermined_count > 0 && c.on_time_count == 0 then U("timings_incomplete") else if c.undetermined_count > 0 then U("on_time_with_timings_incomplete") else U("on_time_under_target_cycle"))
}

lemma ProveDomain(pp: J, o: Outcome)
  requires o.Outside? <==> OutsideOffset(pp)
  ensures o.Outside? <==> (match Pk(pp, "time_zone_offset_minutes") case JNum(r, _) => r < -1000000.0 || r > 1000000.0 || r != (r.Floor as real) case _ => false)
{
  hide *;
  reveal OutsideOffset;
}

lemma ProveTradeRef(pp: J, o: Outcome)
  requires o.Answered?
  requires o.c.trade_ref == TradeRef(pp)
  ensures o.Answered? ==> o.c.trade_ref == (if IsNonEmptyStr(Pk(pp, "trade_ref")) then RawStr(Pk(pp, "trade_ref")) else [])
{
  hide *;
  reveal TradeRef;
}

lemma ProveTradeTimestamp(pp: J, o: Outcome)
  requires o.Answered?
  requires o.c.trade_timestamp == TradeTimestamp(pp)
  ensures o.Answered? ==> o.c.trade_timestamp == (if IsNonEmptyStr(Pk(pp, "trade_timestamp")) then RawStr(Pk(pp, "trade_timestamp")) else [])
{
  hide *;
  reveal TradeTimestamp;
}

lemma ProveVenueCutoff(pp: J, o: Outcome)
  requires o.Answered?
  requires o.c.venue_cutoff == VenueCutoff(pp)
  ensures o.Answered? ==> o.c.venue_cutoff == (if IsNonEmptyStr(Pk(pp, "venue_cutoff")) then RawStr(Pk(pp, "venue_cutoff")) else [])
{
  hide *;
  reveal VenueCutoff;
}

lemma ProveTargetCycle(pp: J, o: Outcome)
  requires o.Answered?
  requires o.c.target_cycle == TargetCycle(pp)
  ensures o.Answered? ==> o.c.target_cycle == (if IsNonEmptyStr(Pk(pp, "target_cycle")) then Trim(RawStr(Pk(pp, "target_cycle"))) else U("T+1"))
{
  hide *;
  reveal TargetCycle;
}

lemma ProveBaselineCycle(pp: J, o: Outcome)
  requires o.Answered?
  requires o.c.baseline_cycle == BaselineCycle(pp)
  ensures o.Answered? ==> o.c.baseline_cycle == (if IsNonEmptyStr(Pk(pp, "baseline_cycle")) then Trim(RawStr(Pk(pp, "baseline_cycle"))) else U("T+2"))
{
  hide *;
  reveal BaselineCycle;
}

lemma ProveOffset(pp: J, o: Outcome)
  requires o.Answered?
  requires o.c.time_zone_offset_minutes == TimeZoneOpt(pp)
  ensures o.Answered? ==> o.c.time_zone_offset_minutes == (match Pk(pp, "time_zone_offset_minutes") case JNum(r, _) => Num(r) case _ => NoNum)
{
  hide *;
  reveal TimeZoneOpt;
}

lemma ProveBand(pp: J, o: Outcome)
  requires o.Answered?
  requires o.c.at_risk_margin_seconds == AtRiskMargin(pp)
  ensures o.Answered? ==> o.c.at_risk_margin_seconds == (match Pk(pp, "at_risk_margin_seconds") case JNum(r, _) => if r > 0.0 then r else 0.0 case _ => 0.0)
{
  hide *;
  reveal AtRiskMargin;
}

lemma ProveLength(pp: J, o: Outcome)
  requires o.Answered?
  requires o.c.steps == StepsOf(WorkSteps(pp), AtRiskMargin(pp), IsDeclared(pp), DeclaredOffset(pp)) && o.c.step_count == |o.c.steps|
  ensures o.Answered? ==> |o.c.steps| == |WorkSteps(pp)| && o.c.step_count == |o.c.steps|
{
  hide *;
  reveal StepsOf;
}

lemma ProveBreachedCount(pp: J, o: Outcome)
  requires o.Answered?
  requires o.c.breached_count == CalculateBreachedCount(o.c.steps)
  ensures o.Answered? ==> RuleBreachedCount(pp, o.c)
{
  hide *;
  reveal CalculateBreachedCount, RuleBreachedCount;
}

lemma ProveAtRiskCount(pp: J, o: Outcome)
  requires o.Answered?
  requires o.c.at_risk_count == CalculateAtRiskCount(o.c.steps)
  ensures o.Answered? ==> RuleAtRiskCount(pp, o.c)
{
  hide *;
  reveal CalculateAtRiskCount, RuleAtRiskCount;
}

lemma ProveOnTimeCount(pp: J, o: Outcome)
  requires o.Answered?
  requires o.c.on_time_count == CalculateOnTimeCount(o.c.steps)
  ensures o.Answered? ==> RuleOnTimeCount(pp, o.c)
{
  hide *;
  reveal CalculateOnTimeCount, RuleOnTimeCount;
}

lemma ProveUndeterminedCount(pp: J, o: Outcome)
  requires o.Answered?
  requires o.c.undetermined_count == CalculateUndeterminedCount(o.c.steps)
  ensures o.Answered? ==> RuleUndeterminedCount(pp, o.c)
{
  hide *;
  reveal CalculateUndeterminedCount, RuleUndeterminedCount;
}

lemma ProveNewlyBreachingCount(pp: J, o: Outcome)
  requires o.Answered?
  requires o.c.newly_breaching_count == CalculateNewlyBreachingCount(o.c.steps)
  ensures o.Answered? ==> RuleNewlyBreachingCount(pp, o.c)
{
  hide *;
  reveal CalculateNewlyBreachingCount, RuleNewlyBreachingCount;
}

lemma ProveBaselineNotComparedCount(pp: J, o: Outcome)
  requires o.Answered?
  requires o.c.baseline_not_compared_count == CalculateBaselineNotComparedCount(o.c.steps)
  ensures o.Answered? ==> RuleBaselineNotComparedCount(pp, o.c)
{
  hide *;
  reveal CalculateBaselineNotComparedCount, RuleBaselineNotComparedCount;
}

lemma ProveFailing(pp: J, o: Outcome, j: int)
  requires o.Answered?
  requires -1 <= j < |o.c.steps|
  requires FirstIndex(o.c.steps, false, j)
  requires o.c.first_failing_step == (if j < 0 then NoStr else Str(o.c.steps[j].step))
  ensures o.Answered? ==> RuleFailing(pp, o.c)
{
  hide *;
  reveal FirstIndex, RuleFailing;
  if j >= 0 { assert exists i | 0 <= i < |o.c.steps| :: o.c.steps[i].status == U("breached") && o.c.first_failing_step == Str(o.c.steps[i].step) && (forall k | 0 <= k < i :: !(o.c.steps[k].status == U("breached"))); }
}

lemma ProveNew(pp: J, o: Outcome, j: int)
  requires o.Answered?
  requires -1 <= j < |o.c.steps|
  requires FirstIndex(o.c.steps, true, j)
  requires o.c.first_newly_breaching_step == (if j < 0 then NoStr else Str(o.c.steps[j].step))
  ensures o.Answered? ==> RuleNew(pp, o.c)
{
  hide *;
  reveal FirstIndex, RuleNew;
  if j >= 0 { assert exists i | 0 <= i < |o.c.steps| :: o.c.steps[i].breaches_under_target_only && o.c.first_newly_breaching_step == Str(o.c.steps[i].step) && (forall k | 0 <= k < i :: !(o.c.steps[k].breaches_under_target_only)); }
}

lemma ProveVerdict(pp: J, o: Outcome, before: Out)
  requires o.Answered?
  requires o.c.verdict == Decide(before) && before.steps == o.c.steps && before.step_count == o.c.step_count && before.breached_count == o.c.breached_count && before.newly_breaching_count == o.c.newly_breaching_count && before.at_risk_count == o.c.at_risk_count && before.undetermined_count == o.c.undetermined_count && before.on_time_count == o.c.on_time_count
  ensures o.Answered? ==> RuleVerdict(pp, o.c)
{
  hide *;
  reveal Decide, RuleVerdict;
}

lemma ProveReason(pp: J, o: Outcome)
  requires o.Answered?
  requires o.c.verdict_reason == VerdictReasonOf(o.c.verdict, o.c.target_cycle, o.c.baseline_cycle, o.c.breached_count, o.c.newly_breaching_count, o.c.at_risk_count, o.c.undetermined_count, o.c.on_time_count, o.c.first_failing_step, o.c.first_newly_breaching_step, AtRiskText(pp))
  ensures o.Answered? ==> o.c.verdict_reason == (if o.c.verdict == U("no_steps_supplied") then U("No post-trade step was supplied, so there is nothing to classify. Each step needs an achieved timestamp and a cut-off for the target cycle, and a cut-off for the baseline cycle if the run is to say whether a breach is new.") else if o.c.verdict == U("breaches_introduced_by_target_cycle") then IntText(o.c.newly_breaching_count) + U(" step(s) breach under ") + o.c.target_cycle + U(" that met their ") + o.c.baseline_cycle + U(" cut-off. The first is ") + OptStrVal(o.c.first_newly_breaching_step) + U(".") else if o.c.verdict == U("breached_baseline_not_comparable") then IntText(o.c.breached_count) + U(" step(s) breach under ") + o.c.target_cycle + U(". At least one of them carries no usable ") + o.c.baseline_cycle + U(" cut-off, so this run cannot say whether the shorter cycle is what breaks it. The first failing step is ") + OptStrVal(o.c.first_failing_step) + U(".") else if o.c.verdict == U("breached_under_both_cycles") then IntText(o.c.breached_count) + U(" step(s) breach under ") + o.c.target_cycle + U(", and none of them met their ") + o.c.baseline_cycle + U(" cut-off either, so on these timings the shorter cycle is not what breaks them. The first failing step is ") + OptStrVal(o.c.first_failing_step) + U(".") else if o.c.verdict == U("at_risk_under_target_cycle") then U("No step breaches under ") + o.c.target_cycle + U(", and ") + IntText(o.c.at_risk_count) + U(" step(s) clear their cut-off inside the declared at-risk band of ") + AtRiskText(pp) + U(" second(s).") else if o.c.verdict == U("timings_incomplete") then U("No step could be classified against ") + o.c.target_cycle + U(". Every supplied step is missing a usable achieved timestamp or a usable cut-off.") else if o.c.verdict == U("on_time_with_timings_incomplete") then U("Every one of the ") + IntText(o.c.on_time_count) + U(" step(s) this run could classify clears its ") + o.c.target_cycle + U(" cut-off, but ") + IntText(o.c.undetermined_count) + U(" step(s) could not be classified at all. This is not a ready result.") else U("Every step this run could classify clears its ") + o.c.target_cycle + U(" cut-off on the timings supplied."))
{
  hide *;
  reveal VerdictReasonOf, V_NO_STEPS;
}

lemma ProveNote(pp: J, o: Outcome)
  requires o.Answered?
  requires o.c.note == NOTE_TEXT
  ensures o.Answered? ==> o.c.note == U("Deterministic classification of post-trade step timings the caller supplies, comparing each step against a target-cycle cut-off and a baseline-cycle cut-off to identify which steps the shorter cycle is what breaks. Every cut-off is a caller input: no market or venue cut-off table is shipped, because a table of cut-offs is a maintenance duty that would silently go false. No clock is read and nothing is compared against the present moment. This tool observes no venue, no central securities depository and no matching platform, and it is not monitoring. It computes no settlement penalty, which is a separate concern, and it makes no claim about markets outside the cycle change the caller declares. It is not legal, tax or regulatory advice.")
{
  hide *;
  reveal NOTE_TEXT;
}

lemma ProveWorkOrder(pp: J, o: Outcome)
  requires o.Answered?
  requires true
  ensures o.Answered? ==> WorkSteps(pp) == (if |TradeTimestamp(pp)| > 0 && |VenueCutoff(pp)| > 0 then [Work(U("trade_execution"), TradeTimestamp(pp), VenueCutoff(pp), VenueCutoff(pp), Str(U("trade_timestamp and venue_cutoff")))] else []) + seq(|SuppliedList(pp)|, i requires 0 <= i < |SuppliedList(pp)| => WorkOfRaw(SuppliedList(pp)[i], i))
{
  hide *;
  reveal WorkSteps, SynthWorks, SuppliedWorks;
}

lemma ProveEchoRows(pp: J, o: Outcome)
  requires o.Answered?
  requires o.c.steps == StepsOf(WorkSteps(pp), AtRiskMargin(pp), IsDeclared(pp), DeclaredOffset(pp))
  ensures o.Answered? ==> RuleEchoRows(pp, o.c)
{
  hide *;
  reveal StepsOf, StepOf, RuleEchoRows;
}

lemma ProveParsedRows(pp: J, o: Outcome)
  requires o.Answered?
  requires o.c.steps == StepsOf(WorkSteps(pp), AtRiskMargin(pp), IsDeclared(pp), DeclaredOffset(pp))
  ensures o.Answered? ==> RuleParsedRows(pp, o.c)
{
  hide *;
  reveal StepsOf, StepOf, PEpochOpt, PSourceOpt, RuleParsedRows;
}

lemma ProveTargetMargin(pp: J, o: Outcome)
  requires o.Answered?
  requires o.c.steps == StepsOf(WorkSteps(pp), AtRiskMargin(pp), IsDeclared(pp), DeclaredOffset(pp))
  ensures o.Answered? ==> RuleTargetMargin(pp, o.c)
{
  hide *;
  reveal StepsOf, StepOf, CutMargin, PEpochOpt, RuleTargetMargin;
}

lemma ProveBaselineMargin(pp: J, o: Outcome)
  requires o.Answered?
  requires o.c.steps == StepsOf(WorkSteps(pp), AtRiskMargin(pp), IsDeclared(pp), DeclaredOffset(pp))
  ensures o.Answered? ==> RuleBaselineMargin(pp, o.c)
{
  hide *;
  reveal StepsOf, StepOf, CutMargin, PEpochOpt, RuleBaselineMargin;
}

lemma ProveTargetStatus(pp: J, o: Outcome)
  requires o.Answered?
  requires o.c.steps == StepsOf(WorkSteps(pp), AtRiskMargin(pp), IsDeclared(pp), DeclaredOffset(pp)) && o.c.at_risk_margin_seconds == AtRiskMargin(pp)
  ensures o.Answered? ==> RuleTargetStatus(pp, o.c)
{
  hide *;
  reveal StepsOf, StepOf, StatusFor, RuleTargetStatus;
}

lemma ProveBaselineStatus(pp: J, o: Outcome)
  requires o.Answered?
  requires o.c.steps == StepsOf(WorkSteps(pp), AtRiskMargin(pp), IsDeclared(pp), DeclaredOffset(pp)) && o.c.at_risk_margin_seconds == AtRiskMargin(pp)
  ensures o.Answered? ==> RuleBaselineStatus(pp, o.c)
{
  hide *;
  reveal StepsOf, StepOf, StatusFor, RuleBaselineStatus;
}

lemma ProveFlags(pp: J, o: Outcome)
  requires o.Answered?
  requires o.c.steps == StepsOf(WorkSteps(pp), AtRiskMargin(pp), IsDeclared(pp), DeclaredOffset(pp))
  ensures o.Answered? ==> RuleFlags(pp, o.c)
{
  hide *;
  reveal StepsOf, StepOf, RuleFlags;
}

lemma ProveWhyUndetermined(pp: J, o: Outcome)
  requires o.Answered?
  requires o.c.steps == StepsOf(WorkSteps(pp), AtRiskMargin(pp), IsDeclared(pp), DeclaredOffset(pp))
  ensures o.Answered? ==> RuleWhyUndetermined(pp, o.c)
{
  hide *;
  reveal StepsOf, StepOf, UndetReason, RuleWhyUndetermined;
}

method TwinCompute(pp: J) returns (o: Outcome)
  ensures o.Outside? <==> (match Pk(pp, "time_zone_offset_minutes") case JNum(r, _) => r < -1000000.0 || r > 1000000.0 || r != (r.Floor as real) case _ => false)
  ensures o.Answered? ==> o.c.trade_ref == (if IsNonEmptyStr(Pk(pp, "trade_ref")) then RawStr(Pk(pp, "trade_ref")) else [])
  ensures o.Answered? ==> o.c.trade_timestamp == (if IsNonEmptyStr(Pk(pp, "trade_timestamp")) then RawStr(Pk(pp, "trade_timestamp")) else [])
  ensures o.Answered? ==> o.c.venue_cutoff == (if IsNonEmptyStr(Pk(pp, "venue_cutoff")) then RawStr(Pk(pp, "venue_cutoff")) else [])
  ensures o.Answered? ==> o.c.target_cycle == (if IsNonEmptyStr(Pk(pp, "target_cycle")) then Trim(RawStr(Pk(pp, "target_cycle"))) else U("T+1"))
  ensures o.Answered? ==> o.c.baseline_cycle == (if IsNonEmptyStr(Pk(pp, "baseline_cycle")) then Trim(RawStr(Pk(pp, "baseline_cycle"))) else U("T+2"))
  ensures o.Answered? ==> o.c.cycle_compared == o.c.baseline_cycle + U(" to ") + o.c.target_cycle
  ensures o.Answered? ==> o.c.time_zone_offset_minutes == (match Pk(pp, "time_zone_offset_minutes") case JNum(r, _) => Num(r) case _ => NoNum)
  ensures o.Answered? ==> o.c.at_risk_margin_seconds == (match Pk(pp, "at_risk_margin_seconds") case JNum(r, _) => if r > 0.0 then r else 0.0 case _ => 0.0)
  ensures o.Answered? ==> |o.c.steps| == |WorkSteps(pp)| && o.c.step_count == |o.c.steps|
  ensures o.Answered? ==> RuleBreachedCount(pp, o.c)
  ensures o.Answered? ==> RuleAtRiskCount(pp, o.c)
  ensures o.Answered? ==> RuleOnTimeCount(pp, o.c)
  ensures o.Answered? ==> RuleUndeterminedCount(pp, o.c)
  ensures o.Answered? ==> RuleNewlyBreachingCount(pp, o.c)
  ensures o.Answered? ==> RuleBaselineNotComparedCount(pp, o.c)
  ensures o.Answered? ==> RuleFailing(pp, o.c)
  ensures o.Answered? ==> RuleNew(pp, o.c)
  ensures o.Answered? ==> RuleVerdict(pp, o.c)
  ensures o.Answered? ==> o.c.verdict_reason == (if o.c.verdict == U("no_steps_supplied") then U("No post-trade step was supplied, so there is nothing to classify. Each step needs an achieved timestamp and a cut-off for the target cycle, and a cut-off for the baseline cycle if the run is to say whether a breach is new.") else if o.c.verdict == U("breaches_introduced_by_target_cycle") then IntText(o.c.newly_breaching_count) + U(" step(s) breach under ") + o.c.target_cycle + U(" that met their ") + o.c.baseline_cycle + U(" cut-off. The first is ") + OptStrVal(o.c.first_newly_breaching_step) + U(".") else if o.c.verdict == U("breached_baseline_not_comparable") then IntText(o.c.breached_count) + U(" step(s) breach under ") + o.c.target_cycle + U(". At least one of them carries no usable ") + o.c.baseline_cycle + U(" cut-off, so this run cannot say whether the shorter cycle is what breaks it. The first failing step is ") + OptStrVal(o.c.first_failing_step) + U(".") else if o.c.verdict == U("breached_under_both_cycles") then IntText(o.c.breached_count) + U(" step(s) breach under ") + o.c.target_cycle + U(", and none of them met their ") + o.c.baseline_cycle + U(" cut-off either, so on these timings the shorter cycle is not what breaks them. The first failing step is ") + OptStrVal(o.c.first_failing_step) + U(".") else if o.c.verdict == U("at_risk_under_target_cycle") then U("No step breaches under ") + o.c.target_cycle + U(", and ") + IntText(o.c.at_risk_count) + U(" step(s) clear their cut-off inside the declared at-risk band of ") + AtRiskText(pp) + U(" second(s).") else if o.c.verdict == U("timings_incomplete") then U("No step could be classified against ") + o.c.target_cycle + U(". Every supplied step is missing a usable achieved timestamp or a usable cut-off.") else if o.c.verdict == U("on_time_with_timings_incomplete") then U("Every one of the ") + IntText(o.c.on_time_count) + U(" step(s) this run could classify clears its ") + o.c.target_cycle + U(" cut-off, but ") + IntText(o.c.undetermined_count) + U(" step(s) could not be classified at all. This is not a ready result.") else U("Every step this run could classify clears its ") + o.c.target_cycle + U(" cut-off on the timings supplied."))
  ensures o.Answered? ==> o.c.note == U("Deterministic classification of post-trade step timings the caller supplies, comparing each step against a target-cycle cut-off and a baseline-cycle cut-off to identify which steps the shorter cycle is what breaks. Every cut-off is a caller input: no market or venue cut-off table is shipped, because a table of cut-offs is a maintenance duty that would silently go false. No clock is read and nothing is compared against the present moment. This tool observes no venue, no central securities depository and no matching platform, and it is not monitoring. It computes no settlement penalty, which is a separate concern, and it makes no claim about markets outside the cycle change the caller declares. It is not legal, tax or regulatory advice.")
  ensures o.Answered? ==> WorkSteps(pp) == (if |TradeTimestamp(pp)| > 0 && |VenueCutoff(pp)| > 0 then [Work(U("trade_execution"), TradeTimestamp(pp), VenueCutoff(pp), VenueCutoff(pp), Str(U("trade_timestamp and venue_cutoff")))] else []) + seq(|SuppliedList(pp)|, i requires 0 <= i < |SuppliedList(pp)| => WorkOfRaw(SuppliedList(pp)[i], i))
  ensures o.Answered? ==> RuleEchoRows(pp, o.c)
  ensures o.Answered? ==> RuleParsedRows(pp, o.c)
  ensures o.Answered? ==> RuleTargetMargin(pp, o.c)
  ensures o.Answered? ==> RuleBaselineMargin(pp, o.c)
  ensures o.Answered? ==> RuleTargetStatus(pp, o.c)
  ensures o.Answered? ==> RuleBaselineStatus(pp, o.c)
  ensures o.Answered? ==> RuleFlags(pp, o.c)
  ensures o.Answered? ==> RuleWhyUndetermined(pp, o.c)
{
  hide *;
  if OutsideOffset(pp) {
    o := Outside;
  } else {
    var ws := WorkSteps(pp);
    var ss := StepsOf(ws, AtRiskMargin(pp), IsDeclared(pp), DeclaredOffset(pp));
    var j := First(ss, false);
    var k := First(ss, true);
    var t := TargetCycle(pp);
    var b := BaselineCycle(pp);
    var c := Out(TradeRef(pp), t, b, b + U(" to ") + t, TimeZoneOpt(pp), AtRiskMargin(pp), TradeTimestamp(pp), VenueCutoff(pp), [], [],
      (if j < 0 then NoStr else Str(ss[j].step)), (if k < 0 then NoStr else Str(ss[k].step)), ss, |ss|,
      CalculateBreachedCount(ss),
      CalculateAtRiskCount(ss),
      CalculateOnTimeCount(ss),
      CalculateUndeterminedCount(ss),
      CalculateNewlyBreachingCount(ss),
      CalculateBaselineNotComparedCount(ss), NOTE_TEXT);
    var before := c;
    c := c.(verdict := Decide(before));
    o := Answered(c.(verdict_reason := VerdictReasonOf(c.verdict, c.target_cycle, c.baseline_cycle, c.breached_count, c.newly_breaching_count, c.at_risk_count, c.undetermined_count, c.on_time_count, c.first_failing_step, c.first_newly_breaching_step, AtRiskText(pp))));
    ProveTradeRef(pp, o);
    ProveTradeTimestamp(pp, o);
    ProveVenueCutoff(pp, o);
    ProveTargetCycle(pp, o);
    ProveBaselineCycle(pp, o);
    ProveOffset(pp, o);
    ProveBand(pp, o);
    ProveLength(pp, o);
    ProveBreachedCount(pp, o);
    ProveAtRiskCount(pp, o);
    ProveOnTimeCount(pp, o);
    ProveUndeterminedCount(pp, o);
    ProveNewlyBreachingCount(pp, o);
    ProveBaselineNotComparedCount(pp, o);
    ProveFailing(pp, o, j);
    ProveNew(pp, o, k);
    ProveVerdict(pp, o, before);
    ProveReason(pp, o);
    ProveNote(pp, o);
    ProveWorkOrder(pp, o);
    ProveEchoRows(pp, o);
    ProveParsedRows(pp, o);
    ProveTargetMargin(pp, o);
    ProveBaselineMargin(pp, o);
    ProveTargetStatus(pp, o);
    ProveBaselineStatus(pp, o);
    ProveFlags(pp, o);
    ProveWhyUndetermined(pp, o);
  }
  ProveDomain(pp, o);
}

method TwinComputeFull(pp: J) returns (o: Outcome)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  hide *;
  var o := TwinCompute(pp);
  assert o.Outside? <==> (match Pk(pp, "time_zone_offset_minutes") case JNum(r, _) => r < -1000000.0 || r > 1000000.0 || r != (r.Floor as real) case _ => false);
  assert o.Answered? ==> o.c.trade_ref == (if IsNonEmptyStr(Pk(pp, "trade_ref")) then RawStr(Pk(pp, "trade_ref")) else []);
  assert o.Answered? ==> o.c.trade_timestamp == (if IsNonEmptyStr(Pk(pp, "trade_timestamp")) then RawStr(Pk(pp, "trade_timestamp")) else []);
  assert o.Answered? ==> o.c.venue_cutoff == (if IsNonEmptyStr(Pk(pp, "venue_cutoff")) then RawStr(Pk(pp, "venue_cutoff")) else []);
  assert o.Answered? ==> o.c.target_cycle == (if IsNonEmptyStr(Pk(pp, "target_cycle")) then Trim(RawStr(Pk(pp, "target_cycle"))) else U("T+1"));
  assert o.Answered? ==> o.c.baseline_cycle == (if IsNonEmptyStr(Pk(pp, "baseline_cycle")) then Trim(RawStr(Pk(pp, "baseline_cycle"))) else U("T+2"));
  assert o.Answered? ==> o.c.cycle_compared == o.c.baseline_cycle + U(" to ") + o.c.target_cycle;
  assert o.Answered? ==> o.c.time_zone_offset_minutes == (match Pk(pp, "time_zone_offset_minutes") case JNum(r, _) => Num(r) case _ => NoNum);
  assert o.Answered? ==> o.c.at_risk_margin_seconds == (match Pk(pp, "at_risk_margin_seconds") case JNum(r, _) => if r > 0.0 then r else 0.0 case _ => 0.0);
  assert o.Answered? ==> |o.c.steps| == |WorkSteps(pp)| && o.c.step_count == |o.c.steps|;
  assert o.Answered? ==> RuleBreachedCount(pp, o.c);
  assert o.Answered? ==> RuleAtRiskCount(pp, o.c);
  assert o.Answered? ==> RuleOnTimeCount(pp, o.c);
  assert o.Answered? ==> RuleUndeterminedCount(pp, o.c);
  assert o.Answered? ==> RuleNewlyBreachingCount(pp, o.c);
  assert o.Answered? ==> RuleBaselineNotComparedCount(pp, o.c);
  assert o.Answered? ==> RuleFailing(pp, o.c);
  assert o.Answered? ==> RuleNew(pp, o.c);
  assert o.Answered? ==> RuleVerdict(pp, o.c);
  assert o.Answered? ==> o.c.verdict_reason == (if o.c.verdict == U("no_steps_supplied") then U("No post-trade step was supplied, so there is nothing to classify. Each step needs an achieved timestamp and a cut-off for the target cycle, and a cut-off for the baseline cycle if the run is to say whether a breach is new.") else if o.c.verdict == U("breaches_introduced_by_target_cycle") then IntText(o.c.newly_breaching_count) + U(" step(s) breach under ") + o.c.target_cycle + U(" that met their ") + o.c.baseline_cycle + U(" cut-off. The first is ") + OptStrVal(o.c.first_newly_breaching_step) + U(".") else if o.c.verdict == U("breached_baseline_not_comparable") then IntText(o.c.breached_count) + U(" step(s) breach under ") + o.c.target_cycle + U(". At least one of them carries no usable ") + o.c.baseline_cycle + U(" cut-off, so this run cannot say whether the shorter cycle is what breaks it. The first failing step is ") + OptStrVal(o.c.first_failing_step) + U(".") else if o.c.verdict == U("breached_under_both_cycles") then IntText(o.c.breached_count) + U(" step(s) breach under ") + o.c.target_cycle + U(", and none of them met their ") + o.c.baseline_cycle + U(" cut-off either, so on these timings the shorter cycle is not what breaks them. The first failing step is ") + OptStrVal(o.c.first_failing_step) + U(".") else if o.c.verdict == U("at_risk_under_target_cycle") then U("No step breaches under ") + o.c.target_cycle + U(", and ") + IntText(o.c.at_risk_count) + U(" step(s) clear their cut-off inside the declared at-risk band of ") + AtRiskText(pp) + U(" second(s).") else if o.c.verdict == U("timings_incomplete") then U("No step could be classified against ") + o.c.target_cycle + U(". Every supplied step is missing a usable achieved timestamp or a usable cut-off.") else if o.c.verdict == U("on_time_with_timings_incomplete") then U("Every one of the ") + IntText(o.c.on_time_count) + U(" step(s) this run could classify clears its ") + o.c.target_cycle + U(" cut-off, but ") + IntText(o.c.undetermined_count) + U(" step(s) could not be classified at all. This is not a ready result.") else U("Every step this run could classify clears its ") + o.c.target_cycle + U(" cut-off on the timings supplied."));
  assert o.Answered? ==> o.c.note == U("Deterministic classification of post-trade step timings the caller supplies, comparing each step against a target-cycle cut-off and a baseline-cycle cut-off to identify which steps the shorter cycle is what breaks. Every cut-off is a caller input: no market or venue cut-off table is shipped, because a table of cut-offs is a maintenance duty that would silently go false. No clock is read and nothing is compared against the present moment. This tool observes no venue, no central securities depository and no matching platform, and it is not monitoring. It computes no settlement penalty, which is a separate concern, and it makes no claim about markets outside the cycle change the caller declares. It is not legal, tax or regulatory advice.");
  assert o.Answered? ==> WorkSteps(pp) == (if |TradeTimestamp(pp)| > 0 && |VenueCutoff(pp)| > 0 then [Work(U("trade_execution"), TradeTimestamp(pp), VenueCutoff(pp), VenueCutoff(pp), Str(U("trade_timestamp and venue_cutoff")))] else []) + seq(|SuppliedList(pp)|, i requires 0 <= i < |SuppliedList(pp)| => WorkOfRaw(SuppliedList(pp)[i], i));
  assert o.Answered? ==> RuleEchoRows(pp, o.c);
  assert o.Answered? ==> RuleParsedRows(pp, o.c);
  assert o.Answered? ==> RuleTargetMargin(pp, o.c);
  assert o.Answered? ==> RuleBaselineMargin(pp, o.c);
  assert o.Answered? ==> RuleTargetStatus(pp, o.c);
  assert o.Answered? ==> RuleBaselineStatus(pp, o.c);
  assert o.Answered? ==> RuleFlags(pp, o.c);
  assert o.Answered? ==> RuleWhyUndetermined(pp, o.c);
}

lemma ExampleMissingTimestamp()
  ensures ParseTs([], false, 0.0) == PFail(R_MISSING)
{
  hide *;
  reveal ParseTs, Trim, TrimL, TrimR;
}

lemma ExampleCutoffBoundaries()
  ensures StatusFor(Num(-1.0), 60.0) == U("breached")
  ensures StatusFor(Num(0.0), 0.0) == U("on_time")
  ensures StatusFor(Num(60.0), 60.0) == U("at_risk")
  ensures StatusFor(Num(61.0), 60.0) == U("on_time")
{
  hide *;
  reveal StatusFor;
}

// Literal witnesses check that fixed user-facing parser reasons have not drifted.
lemma ExampleBrokenTimestampText()
  ensures ParseTs([], false, 0.0) == PFail(U("No timestamp was supplied for this step."))
  ensures ParseTs([120], false, 0.0) == PFail(U("The timestamp is not an ISO 8601 value of the form YYYY-MM-DDTHH:MM:SS with an optional Z or +HH:MM offset."))
{
  hide *;
  reveal ParseTs, Trim, TrimL, TrimR, Space, TsShapeOk, R_MISSING, R_REGEX;
}

lemma ExampleInvalidCalendarTexts()
  ensures ParseTs([49,57,55,48,45,49,51,45,48,49,84,48,48,58,48,48], false, 0.0) == PFail(U("The timestamp names a calendar or clock field outside its permitted range."))
  ensures ParseTs([49,57,55,48,45,48,50,45,51,48,84,48,48,58,48,48], false, 0.0) == PFail(U("The timestamp names a calendar date that does not exist in that month."))
{
  hide *;
  reveal ParseTs, Trim, TrimL, TrimR, Space, TsShapeOk, IsDigC, At, D2, D4, HasSecs, DaysInMonth, LeapY, R_RANGE, R_DATE;
}

lemma ExampleEpochAndOffsetText()
  ensures ParseTs([49,57,55,48,45,48,49,45,48,49,84,48,48,58,48,48,90], false, 0.0) == POk(0.0, U("explicit_utc"))
  ensures ParseTs([49,57,55,48,45,48,49,45,48,49,84,48,48,58,48,48], true, 1.0) == POk(-60.0, U("declared_time_zone_offset_minutes"))
  ensures ParseTs([49,57,55,48,45,48,49,45,48,49,84,48,48,58,48,48], false, 0.0) == POk(0.0, U("no_offset_declared_treated_as_utc"))
  ensures ParseTs([49,57,55,48,45,48,49,45,48,49,84,48,48,58,48,48,43,48,48,58,48,49], false, 0.0) == POk(-60.0, U("explicit_offset"))
{
  hide *;
  reveal ParseTs, Trim, TrimL, TrimR, Space, TsShapeOk, TailOk, IsDigC, At, D2, D4, HasSecs, DaysInMonth, BaseSecs, DaysFromCivil, S_UTC, S_DECLARED, S_UNDECLARED, S_OFFSET;
}
