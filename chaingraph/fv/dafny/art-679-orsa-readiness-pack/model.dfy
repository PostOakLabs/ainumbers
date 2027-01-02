// Target: art-679-orsa-readiness-pack
//
// Model of compute(pp) over exact values: strings are seq<char>, scenario sets
// are seq<seq<char>>. NO float types and no rounding: the kernel computes no
// numbers (kernel.mjs:62-64). The model receives the five input fields tagged
// with their JavaScript shape and makes every decision itself, including the
// fail-closed path. The driver only tags and converts.

// A JavaScript array slot: a hole (skipped by every and filter), a string, or anything else.
datatype JElem = EHole | EStr(s: seq<char>) | EOther

// A JavaScript field value.
datatype JVal = VUndefined | VNull | VBool(b: bool) | VStr(s: seq<char>) | VArr(items: seq<JElem>) | VOther

datatype TInput = TInput(required: JVal, ran: JVal, flag: JVal, note: JVal, board: JVal)

// The white space and line terminators that String.prototype.trim removes.
predicate IsWs(c: char)
{
  c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\U{000B}' || c == '\U{000C}' ||
  c == '\U{00A0}' || c == '\U{1680}' || ('\U{2000}' <= c <= '\U{200A}') || c == '\U{2028}' ||
  c == '\U{2029}' || c == '\U{202F}' || c == '\U{205F}' || c == '\U{3000}' || c == '\U{FEFF}'
}

function Trim(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else if IsWs(s[0]) then Trim(s[1..])
  else if IsWs(s[|s| - 1]) then Trim(s[..|s| - 1])
  else s
}

predicate ValidName(s: seq<char>)
{
  |Trim(s)| > 0
}

function TrimAll(xs: seq<seq<char>>): seq<seq<char>>
  decreases |xs|
{
  if |xs| == 0 then []
  else [Trim(xs[0])] + TrimAll(xs[1..])
}

predicate Contains(hay: seq<seq<char>>, needle: seq<char>)
{
  exists i :: 0 <= i < |hay| && hay[i] == needle
}

function RequiredMinusRun(req: seq<seq<char>>, run: seq<seq<char>>): seq<seq<char>>
  decreases |req|
{
  if |req| == 0 then []
  else if Contains(TrimAll(run), Trim(req[0])) then RequiredMinusRun(req[1..], run)
  else [req[0]] + RequiredMinusRun(req[1..], run)
}

function JoinNames(xs: seq<seq<char>>): seq<char>
  decreases |xs|
{
  if |xs| == 0 then ""
  else if |xs| == 1 then xs[0]
  else xs[0] + ", " + JoinNames(xs[1..])
}

function TraceOf(req: seq<seq<char>>, run: seq<seq<char>>, flag: bool, note: seq<char>, board: seq<char>): seq<char>
{
  var missing := RequiredMinusRun(req, run);
  var base := "required set minus run set = " +
              (if |missing| == 0 then "none" else JoinNames(missing)) +
              "; liquidity plan flag " + (if flag then "true" else "false");
  var withNote := if |note| == 0 then base else base + "; capital contingency: " + Trim(note);
  if |board| == 0 then withNote else withNote + "; board sign-off: " + Trim(board)
}

// The strings held by an array, holes skipped, order kept.
function Strs(items: seq<JElem>): seq<seq<char>>
  decreases |items|
{
  if |items| == 0 then []
  else if items[0].EStr? then [items[0].s] + Strs(items[1..])
  else Strs(items[1..])
}

// Array.prototype.every(validScenarioName): holes are not visited.
predicate AllNames(items: seq<JElem>)
{
  forall i :: 0 <= i < |items| ==> items[i].EHole? || (items[i].EStr? && ValidName(items[i].s))
}

predicate RequiredOk(v: JVal) { v.VArr? && |v.items| != 0 && AllNames(v.items) }

predicate RunOk(v: JVal) { v.VArr? && AllNames(v.items) }

predicate NoteOk(v: JVal) { v.VUndefined? || (v.VStr? && ValidName(v.s)) }

predicate Computable(x: TInput)
{
  RequiredOk(x.required) && RunOk(x.ran) && x.flag.VBool? && NoteOk(x.note) && NoteOk(x.board)
}

// An absent annotation is the empty string; a present valid one is never empty.
function Annot(v: JVal): seq<char>
{
  if v.VStr? then v.s else ""
}

function ErrorCodes(x: TInput): seq<seq<char>>
{
  (if RequiredOk(x.required) then [] else ["INVALID_SCENARIOS_REQUIRED"]) +
  (if RunOk(x.ran) then [] else ["INVALID_SCENARIOS_RUN"]) +
  (if x.flag.VBool? then [] else ["INVALID_LIQUIDITY_FLAG"]) +
  (if NoteOk(x.note) && NoteOk(x.board) then [] else ["INVALID_OPTIONAL_NOTE"])
}

function Phrase(code: seq<char>): seq<char>
{
  if code == "INVALID_SCENARIOS_REQUIRED" then "scenarios_required must be a non-empty array of declared scenario names"
  else if code == "INVALID_SCENARIOS_RUN" then "scenarios_run must be an array of declared scenario names"
  else if code == "INVALID_LIQUIDITY_FLAG" then "liquidity_plan_documented must be a boolean (true when the plan is documented, false when it is not)"
  else "capital_contingency_note and board_sign_off_reference, when present, must be non-empty strings"
}

function Reasons(codes: seq<seq<char>>): seq<char>
  decreases |codes|
{
  if |codes| == 0 then ""
  else if |codes| == 1 then Phrase(codes[0])
  else Phrase(codes[0]) + "; " + Reasons(codes[1..])
}

function RefusalTrace(codes: seq<seq<char>>): seq<char>
{
  "fail-closed: " + Reasons(codes) + "; no readiness verdict computed -- correct the named inputs and resubmit. ORSA readiness arithmetic over caller-declared synthetic inputs only: not legal advice, not a materiality assessment, and not a supervisory submission."
}

// Refused stands for the payload whose scenarios_missing, liquidity_plan and overall are null.
datatype Out =
  | Computed(scenarios_missing: seq<seq<char>>, liquidity_plan: seq<char>, trace: seq<char>, overall: seq<char>)
  | Refused(trace: seq<char>, domain_errors: seq<seq<char>>)

lemma MissingLenLe(req: seq<seq<char>>, run: seq<seq<char>>)
  ensures |RequiredMinusRun(req, run)| <= |req|
  decreases |req|
{
  if |req| > 0 {
    MissingLenLe(req[1..], run);
    if Contains(TrimAll(run), Trim(req[0])) {
      assert RequiredMinusRun(req, run) == RequiredMinusRun(req[1..], run);
    } else {
      assert RequiredMinusRun(req, run) == [req[0]] + RequiredMinusRun(req[1..], run);
      assert |RequiredMinusRun(req, run)| == 1 + |RequiredMinusRun(req[1..], run)|;
    }
  }
}

lemma TrimIdempotent(s: seq<char>)
  ensures Trim(Trim(s)) == Trim(s)
  decreases |s|
{
  if |s| > 0 && IsWs(s[0]) {
    TrimIdempotent(s[1..]);
  } else if |s| > 0 && IsWs(s[|s| - 1]) {
    TrimIdempotent(s[..|s| - 1]);
  }
}

lemma StrsLenLe(items: seq<JElem>)
  ensures |Strs(items)| <= |items|
  decreases |items|
{
  if |items| > 0 {
    StrsLenLe(items[1..]);
  }
}

lemma WitnessRefusedCodes()
  ensures ErrorCodes(TInput(VNull, VOther, VStr("true"), VNull, VUndefined)) == ["INVALID_SCENARIOS_REQUIRED", "INVALID_SCENARIOS_RUN", "INVALID_LIQUIDITY_FLAG", "INVALID_OPTIONAL_NOTE"]
{
}

lemma WitnessTrim()
  ensures Trim("\t a\U{00A0}") == "a"
{
  assert "\t a\U{00A0}"[1..] == " a\U{00A0}";
  assert " a\U{00A0}"[1..] == "a\U{00A0}";
  assert "a\U{00A0}"[..1] == "a";
}

lemma WitnessEmptyRequired()
  ensures !RequiredOk(VArr([]))
{
}

lemma WitnessJoins()
  ensures JoinNames(["a", "b"]) == "a, b"
  ensures Reasons(["INVALID_SCENARIOS_RUN", "INVALID_LIQUIDITY_FLAG"]) == Phrase("INVALID_SCENARIOS_RUN") + "; " + Phrase("INVALID_LIQUIDITY_FLAG")
{
}

lemma WitnessTraceTail()
  ensures TraceOf([], [], true, "", "") == "required set minus run set = " + "none" + "; liquidity plan flag " + "true"
  ensures TraceOf([], [], false, "n", "b") == "required set minus run set = " + "none" + "; liquidity plan flag " + "false" + "; capital contingency: " + "n" + "; board sign-off: " + "b"
{
  assert RequiredMinusRun([], []) == [];
  assert Trim("n") == "n";
  assert Trim("b") == "b";
}

method TwinCompute(x: TInput) returns (o: Out)
  // REFUSAL R1
  ensures o.Computed? <==> Computable(x)
  // REFUSAL R2
  ensures !Computable(x) ==> o.Refused? && o.domain_errors == ErrorCodes(x)
  // REFUSAL R3
  ensures !Computable(x) ==> o.Refused? && o.trace == RefusalTrace(ErrorCodes(x))
  // SPEC S1
  ensures Computable(x) ==> o.Computed? && o.liquidity_plan == (if x.flag.b then "DOCUMENTED" else "MISSING")
  // SPEC S2
  ensures Computable(x) ==> o.Computed? && o.scenarios_missing == RequiredMinusRun(Strs(x.required.items), Strs(x.ran.items))
  // SPEC S3
  ensures Computable(x) ==> o.Computed? && o.overall == (if |o.scenarios_missing| == 0 && x.flag.b then "READY" else "NOT_READY")
  // SPEC S4
  ensures Computable(x) ==> o.Computed? && o.trace == TraceOf(Strs(x.required.items), Strs(x.ran.items), x.flag.b, Annot(x.note), Annot(x.board))
  // CANDIDATE S5
  ensures Computable(x) ==> o.Computed? && |o.scenarios_missing| <= |x.required.items|
  // CANDIDATE S6
  ensures Computable(x) ==> o.Computed? && (o.overall == "READY" ==> o.liquidity_plan == "DOCUMENTED")
{
  if !Computable(x) {
    var codes := ErrorCodes(x);
    o := Refused(RefusalTrace(codes), codes);
  } else {
    var req := Strs(x.required.items);
    var ran := Strs(x.ran.items);
    var flag := x.flag.b;
    var missing := RequiredMinusRun(req, ran);
    MissingLenLe(req, ran);
    StrsLenLe(x.required.items);
    o := Computed(missing,
                  if flag then "DOCUMENTED" else "MISSING",
                  TraceOf(req, ran, flag, Annot(x.note), Annot(x.board)),
                  if |missing| == 0 && flag then "READY" else "NOT_READY");
  }
}

method TwinComputeFull(x: TInput) returns (o: Out)
{
  o := TwinCompute(x);
}

method AssertSpec(x: TInput)
{
  var o := TwinCompute(x);
  // REFUSAL R1
  assert o.Computed? <==> Computable(x);
  // REFUSAL R2
  assert !Computable(x) ==> o.Refused? && o.domain_errors == ErrorCodes(x);
  // REFUSAL R3
  assert !Computable(x) ==> o.Refused? && o.trace == RefusalTrace(ErrorCodes(x));
  // SPEC S1
  assert Computable(x) ==> o.Computed? && o.liquidity_plan == (if x.flag.b then "DOCUMENTED" else "MISSING");
  // SPEC S2
  assert Computable(x) ==> o.Computed? && o.scenarios_missing == RequiredMinusRun(Strs(x.required.items), Strs(x.ran.items));
  // SPEC S3
  assert Computable(x) ==> o.Computed? && o.overall == (if |o.scenarios_missing| == 0 && x.flag.b then "READY" else "NOT_READY");
  // SPEC S4
  assert Computable(x) ==> o.Computed? && o.trace == TraceOf(Strs(x.required.items), Strs(x.ran.items), x.flag.b, Annot(x.note), Annot(x.board));
  // CANDIDATE S5
  assert Computable(x) ==> o.Computed? && |o.scenarios_missing| <= |x.required.items|;
  // CANDIDATE S6
  assert Computable(x) ==> o.Computed? && (o.overall == "READY" ==> o.liquidity_plan == "DOCUMENTED");
}
