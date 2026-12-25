// Model of the output floor simulator: each entry of the caller-supplied phase-in schedule
// raises the applied risk-weighted assets to the floor share of the standardised figure when
// that exceeds the internal-model figure. Numbers are exact rationals. Text, list or object
// values in numeric fields are outside the modelled domain.

datatype J = JU | JN | JB(b: bool) | JNum(x: real) | JNaN | JInf | JS(s: seq<char>) | JA | JO

datatype Entry = Rec(year: J, pct: J) | Scalar(v: J)

datatype YearV = NoYear | NanYear | Yr(x: real)

datatype Row = Row(year: YearV, floor_pct: real, floor_rwa: real, applied_rwa: real, binding: bool, incremental_rwa: real)

datatype Out = Out(path: seq<Row>, binding_floor_year: YearV, floor_ever_binds: bool,
  max_incremental_rwa: real, internal_model_rwa: real, standardized_rwa: real, rule_status: seq<char>)

const Basis: seq<char> := "Basel III finalization output floor (BCBS d424 / 2026 US reproposal): applied RWA = max(internal-model RWA, floor% x standardized RWA)."
const Note: seq<char> := "Phase-in schedule (years and floor percentages) is supplied by the caller from their own jurisdiction’s finalized or proposed rule text -- this kernel applies the published floor mechanic and never vendors or hardcodes a phase-in table."

// Number(v) with a default for results that are not finite.
function SafeNum(v: J, d: real): real
{
  match v
  case JU => d
  case JN => 0.0
  case JB(b) => if b then 1.0 else 0.0
  case JNum(x) => x
  case JNaN => d
  case JInf => d
  case JS(_) => d
  case JA => d
  case JO => d
}

predicate Truthy(v: J)
{
  match v
  case JU => false
  case JN => false
  case JB(b) => b
  case JNum(x) => x != 0.0
  case JNaN => false
  case JInf => true
  case JS(s) => s != []
  case JA => true
  case JO => true
}

predicate Coerced(v: J) { v.JS? || v.JA? || v.JO? }
function Round2(v: real): real { ((v * 100.0 + 0.5).Floor as real) / 100.0 }

function Max(a: real, b: real): real { if a < b then b else a }
function NonNeg(x: real): real { Max(0.0, x) }
function Clamp01(x: real): real { if x < 0.0 then 0.0 else if x > 1.0 then 1.0 else x }

// entry && entry.field: a falsy entry that is not an object is passed on itself.
function YearInput(e: Entry): J
{
  match e
  case Rec(y, _) => y
  case Scalar(v) => if Truthy(v) then JU else v
}

function PctInput(e: Entry): J
{
  match e
  case Rec(_, p) => p
  case Scalar(v) => if Truthy(v) then JU else v
}

// Number.isFinite(Number(v)) ? Number(v) : null
function YearOf(v: J): YearV
{
  match v
  case JN => Yr(0.0)
  case JB(b) => Yr(if b then 1.0 else 0.0)
  case JNum(x) => Yr(x)
  case JU => NoYear
  case JNaN => NoYear
  case JInf => NoYear
  case JS(_) => NoYear
  case JA => NoYear
  case JO => NoYear
}

function FloorShare(pct: real, std: real): real { Round2(pct * std) }

// The year is tested on entry && entry.year but read from entry.year, so a false-like
// entry that is not an object yields a year that is not a number.
function EntryYear(e: Entry): YearV
{
  match e
  case Rec(y, _) => YearOf(y)
  case Scalar(v) => if v == JB(false) || v == JNum(0.0) || v == JS("") then NanYear else NoYear
}

function RowOf(internal: real, std: real, e: Entry): Row
{
  var pct := Clamp01(SafeNum(PctInput(e), 0.0));
  var floor := FloorShare(pct, std);
  var applied := Max(internal, floor);
  Row(EntryYear(e), pct, floor, Round2(applied), floor > internal, Round2(applied - internal))
}

function FirstBindingYear(rs: seq<Row>): YearV
  decreases |rs|
{
  if |rs| == 0 then NoYear else if rs[0].binding then rs[0].year else FirstBindingYear(rs[1..])
}

function MaxInc(rs: seq<Row>, m: real): real
  decreases |rs|
{
  if |rs| == 0 then m else MaxInc(rs[1..], Max(m, rs[0].incremental_rwa))
}

predicate InDomain(internal: J, std: J, sched: seq<Entry>)
{
  !Coerced(internal) && !Coerced(std) &&
  forall i :: 0 <= i < |sched| ==> !Coerced(YearInput(sched[i])) && !Coerced(PctInput(sched[i]))
}

lemma MaxIncNotBelow(rs: seq<Row>, m: real)
  ensures MaxInc(rs, m) >= m
  decreases |rs|
{
  if |rs| > 0 { MaxIncNotBelow(rs[1..], Max(m, rs[0].incremental_rwa)); }
}

lemma ClampInRange(x: real)
  ensures 0.0 <= Clamp01(x) <= 1.0
{
}

method TwinCompute(internal: J, std: J, sched: seq<Entry>, status: J) returns (o: Out)
  ensures |o.path| == |sched|
  ensures forall i :: 0 <= i < |sched| && i < |o.path| ==> o.path[i].year == EntryYear(sched[i])
  ensures forall i :: 0 <= i < |sched| && i < |o.path| ==> o.path[i].floor_pct == Clamp01(SafeNum(PctInput(sched[i]), 0.0))
  ensures forall i :: 0 <= i < |o.path| ==> o.path[i].floor_rwa == FloorShare(o.path[i].floor_pct, NonNeg(SafeNum(std, 0.0)))
  ensures forall i :: 0 <= i < |o.path| ==> o.path[i].applied_rwa == Round2(Max(NonNeg(SafeNum(internal, 0.0)), o.path[i].floor_rwa))
  ensures forall i :: 0 <= i < |o.path| ==> o.path[i].binding == (o.path[i].floor_rwa > NonNeg(SafeNum(internal, 0.0)))
  ensures forall i :: 0 <= i < |o.path| ==> o.path[i].incremental_rwa == Round2(Max(NonNeg(SafeNum(internal, 0.0)), o.path[i].floor_rwa) - NonNeg(SafeNum(internal, 0.0)))
  ensures o.floor_ever_binds == (exists i :: 0 <= i < |o.path| && o.path[i].binding)
  ensures o.binding_floor_year == FirstBindingYear(o.path)
  ensures o.max_incremental_rwa == Round2(MaxInc(o.path, 0.0))
  ensures o.internal_model_rwa == Round2(NonNeg(SafeNum(internal, 0.0)))
  ensures o.standardized_rwa == Round2(NonNeg(SafeNum(std, 0.0)))
  ensures o.rule_status == (if status == JS("final") then "final" else "proposed")
{
  var im := NonNeg(SafeNum(internal, 0.0));
  var sd := NonNeg(SafeNum(std, 0.0));
  var rows := seq(|sched|, i requires 0 <= i < |sched| => RowOf(im, sd, sched[i]));
  var ever := exists i :: 0 <= i < |rows| && rows[i].binding;
  var rule := "proposed";
  if status == JS("final") { rule := "final"; }
  o := Out(rows, FirstBindingYear(rows), ever, Round2(MaxInc(rows, 0.0)), Round2(im), Round2(sd), rule);
}

method TwinComputeFull(internal: J, std: J, sched: seq<Entry>, status: J) returns (o: Out)
{
  o := TwinCompute(internal, std, sched, status);
}

method AssertSpec(internal: J, std: J, sched: seq<Entry>, status: J)
{
  var o := TwinCompute(internal, std, sched, status);
  assert |o.path| == |sched|;
  assert forall i :: 0 <= i < |sched| && i < |o.path| ==> o.path[i].year == EntryYear(sched[i]);
  assert forall i :: 0 <= i < |sched| && i < |o.path| ==> o.path[i].floor_pct == Clamp01(SafeNum(PctInput(sched[i]), 0.0));
  assert forall i :: 0 <= i < |o.path| ==> o.path[i].floor_rwa == FloorShare(o.path[i].floor_pct, NonNeg(SafeNum(std, 0.0)));
  assert forall i :: 0 <= i < |o.path| ==> o.path[i].applied_rwa == Round2(Max(NonNeg(SafeNum(internal, 0.0)), o.path[i].floor_rwa));
  assert forall i :: 0 <= i < |o.path| ==> o.path[i].binding == (o.path[i].floor_rwa > NonNeg(SafeNum(internal, 0.0)));
  assert forall i :: 0 <= i < |o.path| ==> o.path[i].incremental_rwa == Round2(Max(NonNeg(SafeNum(internal, 0.0)), o.path[i].floor_rwa) - NonNeg(SafeNum(internal, 0.0)));
  assert o.floor_ever_binds == (exists i :: 0 <= i < |o.path| && o.path[i].binding);
  assert o.binding_floor_year == FirstBindingYear(o.path);
  assert o.max_incremental_rwa == Round2(MaxInc(o.path, 0.0));
  assert o.internal_model_rwa == Round2(NonNeg(SafeNum(internal, 0.0)));
  assert o.standardized_rwa == Round2(NonNeg(SafeNum(std, 0.0)));
  assert o.rule_status == (if status == JS("final") then "final" else "proposed");
}
