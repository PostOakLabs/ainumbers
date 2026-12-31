// Target: art-18-mcp-developer-readiness-scorecard
// Exact-rational twin of compute(); answers are a 15-element seq in fixed question order.
// See SPEC.md for the driver's answer normalisation and section layout.

datatype Answer = AYes | APartial | ANo
datatype SecOut = SecOut(id: seq<char>, name: seq<char>, tool: seq<char>, pct: real)
datatype Gap = Gap(section: seq<char>, tool: seq<char>, question_id: seq<char>, severity: seq<char>)

function Round0(v: real): real { (v + 0.5).Floor as real }

function Points(a: Answer): int
{
  if a == AYes then 2 else if a == APartial then 1 else 0
}

function GotSlice(ans: seq<Answer>, start: int, count: int): int
  requires 0 <= start && 0 <= count && start + count <= |ans|
  decreases count
{
  if count == 0 then 0 else Points(ans[start]) + GotSlice(ans, start + 1, count - 1)
}

function SecPct(got: int, max: int): real
  requires max > 0
{
  Round0((got as real) * 100.0 / (max as real))
}

function SectionAt(ans: seq<Answer>, i: int): SecOut
  requires |ans| == 15
{
  if i == 0 then SecOut("tooldef", "Tool Definitions", "T274 Linter", SecPct(GotSlice(ans, 0, 3), 6))
  else if i == 1 then SecOut("serverjson", "server.json / Registry", "T275 Validator", SecPct(GotSlice(ans, 3, 3), 6))
  else if i == 2 then SecOut("oauth", "OAuth 2.1 Authorization", "T278 Auditor", SecPct(GotSlice(ans, 6, 3), 6))
  else if i == 3 then SecOut("transport", "Transport Security", "T284 Auditor", SecPct(GotSlice(ans, 9, 2), 4))
  else if i == 4 then SecOut("poison", "Tool-Poisoning Hygiene", "T282 Scanner", SecPct(GotSlice(ans, 11, 2), 4))
  else SecOut("spec", "Spec-Revision Compliance", "T280 Scorer", SecPct(GotSlice(ans, 13, 2), 4))
}

function SectionNameOf(i: int): seq<char>
{
  if i < 3 then "Tool Definitions"
  else if i < 6 then "server.json / Registry"
  else if i < 9 then "OAuth 2.1 Authorization"
  else if i < 11 then "Transport Security"
  else if i < 13 then "Tool-Poisoning Hygiene"
  else "Spec-Revision Compliance"
}

function ToolOf(i: int): seq<char>
{
  if i < 3 then "T274 Linter"
  else if i < 6 then "T275 Validator"
  else if i < 9 then "T278 Auditor"
  else if i < 11 then "T284 Auditor"
  else if i < 13 then "T282 Scanner"
  else "T280 Scorer"
}

function QidOf(i: int): seq<char>
{
  if i == 0 then "schema" else if i == 1 then "desc" else if i == 2 then "ann"
  else if i == 3 then "name" else if i == 4 then "meta" else if i == 5 then "pkg"
  else if i == 6 then "prm" else if i == 7 then "aud" else if i == 8 then "pass"
  else if i == 9 then "origin" else if i == 10 then "bind"
  else if i == 11 then "clean" else if i == 12 then "trust"
  else if i == 13 then "rev" else "stateless"
}

function GapAt(ans: seq<Answer>, i: int): seq<Gap>
  requires |ans| == 15 && 0 <= i <= 15
  decreases 15 - i
{
  if i >= 15 then []
  else if ans[i] == ANo then [Gap(SectionNameOf(i), ToolOf(i), QidOf(i), "gap")] + GapAt(ans, i + 1)
  else if ans[i] == APartial then [Gap(SectionNameOf(i), ToolOf(i), QidOf(i), "partial")] + GapAt(ans, i + 1)
  else GapAt(ans, i + 1)
}

function Gaps(ans: seq<Answer>): seq<Gap>
  requires |ans| == 15
{ GapAt(ans, 0) }

function HasGapAnswerAt(ans: seq<Answer>, i: int): bool
  requires |ans| == 15 && 0 <= i <= 15
  decreases 15 - i
{
  if i >= 15 then false else (ans[i] == ANo) || HasGapAnswerAt(ans, i + 1)
}

function TotalGot(ans: seq<Answer>): int
  requires |ans| == 15
{ GotSlice(ans, 0, 15) }
function Overall(ans: seq<Answer>): real
  requires |ans| == 15
{ Round0((TotalGot(ans) as real) * 100.0 / 30.0) }
function Verdict(p: real): seq<char>
{
  if p >= 90.0 then "Ship-ready."
  else if p >= 70.0 then "Nearly there — close the gaps below."
  else if p >= 50.0 then "Not ready — several sections need work."
  else "Significant work before shipping."
}
function Flags(p: real, ans: seq<Answer>): seq<seq<char>>
  requires |ans| == 15
{
  (if p >= 90.0 then ["SHIP_READY"] else []) +
  (if HasGapAnswerAt(ans, 0) then ["READINESS_GAPS_FOUND"] else [])
}
function AnswerName(a: Answer): seq<char>
{
  if a == AYes then "yes" else if a == APartial then "partial" else "no"
}
function AnswerNamesAt(ans: seq<Answer>, i: int): seq<seq<char>>
  requires |ans| == 15 && 0 <= i <= 15
  decreases 15 - i
{
  if i >= 15 then [] else [AnswerName(ans[i])] + AnswerNamesAt(ans, i + 1)
}
function AnswerNames(ans: seq<Answer>): seq<seq<char>>
  requires |ans| == 15
{ AnswerNamesAt(ans, 0) }

datatype Out = Out(
  overall: real,
  verdict: seq<char>,
  sections: seq<SecOut>,
  gaps_count: int,
  gaps: seq<Gap>,
  answers_used: seq<seq<char>>,
  note: seq<char>,
  compliance_flags: seq<seq<char>>
)

method TwinCompute(ans: seq<Answer>) returns (o: Out)
  requires |ans| == 15
  // R1
  ensures o.overall == Overall(ans)
  // R2
  ensures o.verdict == Verdict(o.overall)
  // R3
  ensures o.sections == [SectionAt(ans, 0), SectionAt(ans, 1), SectionAt(ans, 2), SectionAt(ans, 3), SectionAt(ans, 4), SectionAt(ans, 5)]
  // R4
  ensures o.gaps_count == |Gaps(ans)|
  // R5
  ensures o.gaps == Gaps(ans)
  // R6
  ensures o.answers_used == AnswerNames(ans)
  // R7
  ensures o.note == "Self-reported rollup across six MCP ship-readiness sections. Validate each weak section with its own deep-dive tool before treating this as a launch gate."
  // R8
  ensures o.compliance_flags == Flags(o.overall, ans)
{
  var ov := Overall(ans);
  o := Out(ov, Verdict(ov),
           [SectionAt(ans, 0), SectionAt(ans, 1), SectionAt(ans, 2), SectionAt(ans, 3), SectionAt(ans, 4), SectionAt(ans, 5)],
           |Gaps(ans)|, Gaps(ans), AnswerNames(ans),
           "Self-reported rollup across six MCP ship-readiness sections. Validate each weak section with its own deep-dive tool before treating this as a launch gate.",
           Flags(ov, ans));
}

method TwinPostconditionConsumer(ans: seq<Answer>)
  requires |ans| == 15
{
  var o := TwinCompute(ans);
  assert o.overall == Overall(ans);
  assert o.verdict == Verdict(o.overall);
  assert o.sections == [SectionAt(ans, 0), SectionAt(ans, 1), SectionAt(ans, 2), SectionAt(ans, 3), SectionAt(ans, 4), SectionAt(ans, 5)];
  assert o.gaps_count == |Gaps(ans)|;
  assert o.gaps == Gaps(ans);
  assert o.answers_used == AnswerNames(ans);
  assert o.note == "Self-reported rollup across six MCP ship-readiness sections. Validate each weak section with its own deep-dive tool before treating this as a launch gate.";
  assert o.compliance_flags == Flags(o.overall, ans);
}

method ConcreteConsumer()
{
  var yes: seq<Answer> := [AYes, AYes, AYes, AYes, AYes, AYes, AYes, AYes, AYes, AYes, AYes, AYes, AYes, AYes, AYes];
  var a := TwinCompute(yes);
  assert |a.sections| == 6;
  assert a.gaps_count == |a.gaps|;
  assert a.compliance_flags == Flags(a.overall, yes);

  var no: seq<Answer> := [ANo, ANo, ANo, ANo, ANo, ANo, ANo, ANo, ANo, ANo, ANo, ANo, ANo, ANo, ANo];
  var b := TwinCompute(no);
  assert |b.sections| == 6;
  assert b.gaps_count == |b.gaps|;
  assert b.compliance_flags == Flags(b.overall, no);
}

// Additive raw-input repair. Every declaration below is new. The kernel's
// payload fallback and its yes/partial/no membership test are decided here.
// The driver supplies only JSON type tags and the String() rendering of values.

datatype RawAnswer = RawAnswer(tag: seq<char>, text: seq<char>)
datatype RawInput = RawInput(ptag: seq<char>, atag: seq<char>, answers: seq<RawAnswer>)

function ObjectLike(t: seq<char>): bool
{
  t == "object" || t == "array"
}

function RawToAnswer(a: RawAnswer): Answer
{
  if a.tag == "string" && a.text == "yes" then AYes
  else if a.tag == "string" && a.text == "partial" then APartial
  else ANo
}

function RawAnswerAt(r: RawInput, i: int): RawAnswer
  requires 0 <= i < 15 && |r.answers| == 15
{
  if ObjectLike(r.ptag) && ObjectLike(r.atag) then r.answers[i]
  else RawAnswer("undefined", "undefined")
}

function ClassifiedAt(r: RawInput, i: int): seq<Answer>
  requires 0 <= i <= 15 && |r.answers| == 15
  decreases 15 - i
{
  if i == 15 then [] else [RawToAnswer(RawAnswerAt(r, i))] + ClassifiedAt(r, i + 1)
}

function Classified(r: RawInput): seq<Answer>
  requires |r.answers| == 15
{ ClassifiedAt(r, 0) }

function RankOf(a: Answer): int
{
  if a == ANo then 0 else if a == APartial then 1 else 2
}

lemma PointsMonotone(a: Answer, b: Answer)
  requires RankOf(a) <= RankOf(b)
  ensures Points(a) <= Points(b)
{
  assert Points(a) == RankOf(a);
  assert Points(b) == RankOf(b);
}

lemma GotSliceBounds(ans: seq<Answer>, start: int, count: int)
  requires 0 <= start && 0 <= count && start + count <= |ans|
  ensures 0 <= GotSlice(ans, start, count) <= 2 * count
  decreases count
{
  if count > 0 {
    match ans[start]
    case AYes =>
    case APartial =>
    case ANo =>
    GotSliceBounds(ans, start + 1, count - 1);
  }
}

lemma TotalGotBounds(ans: seq<Answer>)
  requires |ans| == 15
  ensures 0 <= TotalGot(ans) <= 30
{
  GotSliceBounds(ans, 0, 15);
}

lemma ClassifiedLen(r: RawInput, i: int)
  requires 0 <= i <= 15 && |r.answers| == 15
  ensures |ClassifiedAt(r, i)| == 15 - i
  ensures i == 0 ==> |Classified(r)| == 15
  decreases 15 - i
{
  if i < 15 {
    ClassifiedLen(r, i + 1);
  }
}

method TwinComputeRaw(r: RawInput) returns (o: Out)
  requires |r.answers| == 15 && |Classified(r)| == 15
  // SPEC R1
  ensures o.overall == Overall(Classified(r))
  // SPEC R2
  ensures o.verdict == Verdict(o.overall)
  // SPEC R3
  ensures o.sections == [SectionAt(Classified(r), 0), SectionAt(Classified(r), 1), SectionAt(Classified(r), 2), SectionAt(Classified(r), 3), SectionAt(Classified(r), 4), SectionAt(Classified(r), 5)]
  // SPEC R4
  ensures o.gaps_count == |Gaps(Classified(r))|
  // SPEC R5
  ensures o.gaps == Gaps(Classified(r))
  // SPEC R6
  ensures o.answers_used == AnswerNames(Classified(r))
  // SPEC R7
  ensures o.note == "Self-reported rollup across six MCP ship-readiness sections. Validate each weak section with its own deep-dive tool before treating this as a launch gate."
  // SPEC R8
  ensures o.compliance_flags == Flags(o.overall, Classified(r))
{
  ClassifiedLen(r, 0);
  var ans := Classified(r);
  o := TwinCompute(ans);
}

method RawPostconditionConsumer(r: RawInput)
  requires |r.answers| == 15
{
  ClassifiedLen(r, 0);
  var o := TwinComputeRaw(r);
  assert o.overall == Overall(Classified(r));
  assert o.verdict == Verdict(o.overall);
  assert o.sections == [SectionAt(Classified(r), 0), SectionAt(Classified(r), 1), SectionAt(Classified(r), 2), SectionAt(Classified(r), 3), SectionAt(Classified(r), 4), SectionAt(Classified(r), 5)];
  assert o.gaps_count == |Gaps(Classified(r))|;
  assert o.gaps == Gaps(Classified(r));
  assert o.answers_used == AnswerNames(Classified(r));
  assert o.note == "Self-reported rollup across six MCP ship-readiness sections. Validate each weak section with its own deep-dive tool before treating this as a launch gate.";
  assert o.compliance_flags == Flags(o.overall, Classified(r));
}

function RawYes(): RawAnswer { RawAnswer("string", "yes") }
function RawPartial(): RawAnswer { RawAnswer("string", "partial") }
function RawNo(): RawAnswer { RawAnswer("string", "no") }
function AllOf(a: RawAnswer): seq<RawAnswer>
{
  [a, a, a, a, a, a, a, a, a, a, a, a, a, a, a]
}

method ConcreteRawConsumer()
{
  var goodRaw := RawInput("object", "object", AllOf(RawYes()));
  ClassifiedLen(goodRaw, 0);
  var og := TwinComputeRaw(goodRaw);
  assert |og.sections| == 6;
  assert og.gaps_count == |og.gaps|;
  assert og.compliance_flags == Flags(og.overall, Classified(goodRaw));

  var mixedRaw := RawInput("object", "object", [
    RawYes(), RawYes(), RawYes(), RawYes(), RawYes(),
    RawYes(), RawYes(), RawYes(), RawYes(), RawYes(),
    RawPartial(), RawPartial(), RawNo(), RawNo(), RawNo()
  ]);
  ClassifiedLen(mixedRaw, 0);
  var om := TwinComputeRaw(mixedRaw);
  assert |om.sections| == 6;
  assert om.gaps_count == |om.gaps|;
  assert om.answers_used == AnswerNames(Classified(mixedRaw));

  var fallbackRaw := RawInput("null", "undefined", AllOf(RawAnswer("number", "1")));
  ClassifiedLen(fallbackRaw, 0);
  var of := TwinComputeRaw(fallbackRaw);
  assert |of.sections| == 6;
  assert of.gaps_count == |of.gaps|;
}
