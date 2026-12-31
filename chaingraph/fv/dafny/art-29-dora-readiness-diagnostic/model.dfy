// Target: art-29-dora-readiness-diagnostic
// Exact-rational twin of compute(). The model receives the raw input, tagged (J),
// and makes every lookup, default and classification itself. See repair-notes.md.
// JBool and JNum carry no payload: no number or boolean stringifies to a key that matters.

datatype J = JUndef | JNull | JBool | JNum | JStr(s: string) | JArr(a: seq<J>) | JObj(m: map<string, J>)

// NaN is a possible kernel score (see "Known difference" below).
datatype Num = NaN | R(v: real)

datatype Answer = AYes | APartial | ANo | ANull | AInvalid
datatype Grade = GA | GB | GC | GD | GF
datatype DomainScore = DomainScore(lbl: seq<char>, articles: seq<char>, pct: Num, grade: Grade)
datatype Gap = Gap(question: seq<char>, domain: seq<char>, severity: seq<char>, articles: seq<char>)

function Round0(v: real): real { (v + 0.5).Floor as real }

function Points(a: Answer): int
{
  if a == AYes then 2 else if a == APartial then 1 else 0
}

function GradeOf(p: real): Grade
{
  if p >= 85.0 then GA else if p >= 70.0 then GB else if p >= 55.0 then GC else if p >= 40.0 then GD else GF
}

function GradeTitle(g: Grade): seq<char>
{
  if g == GA then "Review-ready" else if g == GB then "Nearly there" else if g == GC then "Exposed" else if g == GD then "Not ready" else "Stop"
}

function DomainLabel(d: int): seq<char>
{
  if d == 0 then "ICT Risk Management"
  else if d == 1 then "Incident Classification & Reporting"
  else if d == 2 then "Resilience Testing"
  else "Third-Party Risk"
}

function DomainArticles(d: int): seq<char>
{
  if d == 0 then "Art. 5–16" else if d == 1 then "Art. 17–23" else if d == 2 then "Art. 24–27" else "Art. 28–30"
}

function {:opaque} QuestionText(i: int): seq<char>
{
  if i == 0 then "Is there a board-approved ICT risk framework mapped to DORA Articles 5–16?"
  else if i == 1 then "Are critical or important functions (CIFs) formally identified and documented?"
  else if i == 2 then "Has proportionality been assessed and documented for your entity class?"
  else if i == 3 then "Can you classify a major ICT incident against the DORA criteria within the reporting clock?"
  else if i == 4 then "Are NCA submission templates and deadlines tracked end-to-end?"
  else if i == 5 then "Is there a tested escalation runbook from detection to initial notification?"
  else if i == 6 then "Is there a risk-based digital operational resilience testing programme (not just annual pen tests)?"
  else if i == 7 then "If in scope, is TLPT (threat-led penetration testing) scoped and scheduled?"
  else if i == 8 then "Are test findings tracked to closure with board visibility?"
  else if i == 9 then "Is the register of information for all ICT third-party arrangements complete and current?"
  else if i == 10 then "Do critical ICT contracts contain the DORA-mandated provisions (audit, exit, sub-outsourcing)?"
  else "Is ICT concentration risk measured and reported (single-provider dependencies)?"
}

function DomainOfQuestion(i: int): int
{
  if i < 3 then 0 else if i < 6 then 1 else if i < 9 then 2 else 3
}

function EarnedSlice(ans: seq<Answer>, start: int, count: int): int
  requires 0 <= start && 0 <= count && start + count <= |ans|
  decreases count
{
  if count == 0 then 0 else Points(ans[start]) + EarnedSlice(ans, start + 1, count - 1)
}

function PctOf(earned: int, max: int): real
  requires max > 0
{
  Round0(100.0 * (earned as real) / (max as real))
}

function DomainAt(ans: seq<Answer>, d: int): DomainScore
  requires |ans| == 12 && 0 <= d < 4
{
  var p := PctOf(EarnedSlice(ans, 3 * d, 3), 6);
  DomainScore(DomainLabel(d), DomainArticles(d), R(p), GradeOf(p))
}

function DomainScores(ans: seq<Answer>): seq<DomainScore>
  requires |ans| == 12
{
  [DomainAt(ans, 0), DomainAt(ans, 1), DomainAt(ans, 2), DomainAt(ans, 3)]
}

function SeverityOf(a: Answer): seq<char>
{
  if a == APartial then "partial" else "no"
}

function GapAt(ans: seq<Answer>, i: int): seq<Gap>
  requires |ans| == 12 && 0 <= i <= 12
  decreases 12 - i
{
  if i >= 12 then []
  else if ans[i] == AYes then GapAt(ans, i + 1)
  else [Gap(QuestionText(i), DomainLabel(DomainOfQuestion(i)), SeverityOf(ans[i]), DomainArticles(DomainOfQuestion(i)))] + GapAt(ans, i + 1)
}

function Gaps(ans: seq<Answer>): seq<Gap>
  requires |ans| == 12
{ GapAt(ans, 0) }

function AllAnsweredAt(ans: seq<Answer>, i: int): bool
  requires |ans| == 12 && 0 <= i <= 12
  decreases 12 - i
{
  if i >= 12 then true else (ans[i] != ANull) && AllAnsweredAt(ans, i + 1)
}

function TotalEarned(ans: seq<Answer>): int
  requires |ans| == 12
{ EarnedSlice(ans, 0, 12) }

function ScorePct(ans: seq<Answer>): real
  requires |ans| == 12
{ PctOf(TotalEarned(ans), 24) }

function Flags(p: real): seq<seq<char>>
{
  if p < 40.0 then ["DORA_NOT_READY", "IMMEDIATE_REMEDIATION_REQUIRED"]
  else if p < 70.0 then ["DORA_GAPS_IDENTIFIED", "SUPERVISORY_EXPOSURE"]
  else ["DORA_REVIEW_READY"]
}

// ---- raw input: lookups, ?? defaults, === tests and property-key coercion ----

predicate Nullish(v: J) { v.JUndef? || v.JNull? }

function Get(v: J, k: string): J
{
  if v.JObj? && k in v.m then v.m[k] else JUndef
}

function QId(i: int): string
{
  if i == 0 then "q1" else if i == 1 then "q2" else if i == 2 then "q3" else if i == 3 then "q4"
  else if i == 4 then "q5" else if i == 5 then "q6" else if i == 6 then "q7" else if i == 7 then "q8"
  else if i == 8 then "q9" else if i == 9 then "q10" else if i == 10 then "q11" else "q12"
}

// answers[qid]; a missing or nullish pp.answers gives undefined, as `?? {}` does.
function Raw(pp: J, i: int): J
{
  Get(Get(pp, "answers"), QId(i))
}

// String(v) as used by VALUES[answer]. "" stands for every text that is not a key of VALUES:
// numbers, booleans, plain objects and arrays of two or more elements (they contain a comma).
function KeyOf(v: J): string
  decreases v
{
  match v
  case JStr(s) => s
  case JArr(a) => if |a| == 1 && !Nullish(a[0]) then KeyOf(a[0]) else ""
  case _ => ""
}

// `answer === 'yes'` and `=== 'partial'`: strings only. Drives gaps and all_answered.
function ExactClass(v: J): Answer
{
  if Nullish(v) then ANull
  else if v == JStr("yes") then AYes
  else if v == JStr("partial") then APartial
  else if v == JStr("no") then ANo
  else AInvalid
}

// VALUES[answer] ?? 0: by property key, so ["yes"] scores like "yes". Drives points.
function ScoredClass(v: J): Answer
{
  if Nullish(v) then ANull
  else if KeyOf(v) == "yes" then AYes
  else if KeyOf(v) == "partial" then APartial
  else if KeyOf(v) == "no" then ANo
  else AInvalid
}

// Known difference: the rule is yes/partial/no with anything else worth 0, but an answer whose key is an
// Object.prototype member turns the running total into text, so the kernel returns NaN and grade F.
predicate ProtoKey(k: string)
{
  k == "constructor" || k == "toString" || k == "toLocaleString" || k == "valueOf" || k == "hasOwnProperty" ||
  k == "isPrototypeOf" || k == "propertyIsEnumerable" || k == "__proto__" || k == "__defineGetter__" ||
  k == "__defineSetter__" || k == "__lookupGetter__" || k == "__lookupSetter__"
}

predicate BadAnswer(pp: J, i: int) { ProtoKey(KeyOf(Raw(pp, i))) }

predicate BadDomain(pp: J, d: int) { BadAnswer(pp, 3 * d) || BadAnswer(pp, 3 * d + 1) || BadAnswer(pp, 3 * d + 2) }

predicate Poisoned(pp: J) { BadDomain(pp, 0) || BadDomain(pp, 1) || BadDomain(pp, 2) || BadDomain(pp, 3) }

function ExactOf(pp: J): seq<Answer>
{
  [ExactClass(Raw(pp, 0)), ExactClass(Raw(pp, 1)), ExactClass(Raw(pp, 2)), ExactClass(Raw(pp, 3)),
   ExactClass(Raw(pp, 4)), ExactClass(Raw(pp, 5)), ExactClass(Raw(pp, 6)), ExactClass(Raw(pp, 7)),
   ExactClass(Raw(pp, 8)), ExactClass(Raw(pp, 9)), ExactClass(Raw(pp, 10)), ExactClass(Raw(pp, 11))]
}

function ScoredOf(pp: J): seq<Answer>
{
  [ScoredClass(Raw(pp, 0)), ScoredClass(Raw(pp, 1)), ScoredClass(Raw(pp, 2)), ScoredClass(Raw(pp, 3)),
   ScoredClass(Raw(pp, 4)), ScoredClass(Raw(pp, 5)), ScoredClass(Raw(pp, 6)), ScoredClass(Raw(pp, 7)),
   ScoredClass(Raw(pp, 8)), ScoredClass(Raw(pp, 9)), ScoredClass(Raw(pp, 10)), ScoredClass(Raw(pp, 11))]
}

function ScoreNum(pp: J): Num
{
  if Poisoned(pp) then NaN else R(ScorePct(ScoredOf(pp)))
}

function DomainOf(pp: J, d: int): DomainScore
  requires 0 <= d < 4
{
  if BadDomain(pp, d) then DomainScore(DomainLabel(d), DomainArticles(d), NaN, GF) else DomainAt(ScoredOf(pp), d)
}

function DomainScoresOf(pp: J): seq<DomainScore>
{
  [DomainOf(pp, 0), DomainOf(pp, 1), DomainOf(pp, 2), DomainOf(pp, 3)]
}

// JavaScript: every comparison with NaN is false.
predicate LtNum(n: Num, x: real) { n.R? && n.v < x }

function GradeOfNum(n: Num): Grade { if n.NaN? then GF else GradeOf(n.v) }

function FlagsNum(n: Num): seq<seq<char>> { if n.NaN? then ["DORA_REVIEW_READY"] else Flags(n.v) }

datatype Out = Out(
  score_pct: Num,
  grade: Grade,
  grade_title: seq<char>,
  domain_scores: seq<DomainScore>,
  gaps_count: int,
  gaps: seq<Gap>,
  all_answered: bool,
  supervisory_exposure: bool,
  immediate_action_required: bool,
  incident_route_recommended: bool,
  regulatory_framework: seq<char>,
  applicable_deadline_note: seq<char>,
  compliance_flags: seq<seq<char>>
)

// Lemma layer. Read-only facts about the functions above; no method calls here.
// L1. Only the yes token earns the top score of two points.
lemma OnlyYesScoresTwo(a: Answer)
  requires Points(a) == 2
  ensures a == AYes
{
  if a == AYes { }
  else if a == APartial { assert Points(a) == 1; }
  else { assert Points(a) == 0; }
}

// L2. On any slice that fits inside the answer vector, earned points stay between zero and two per question.
lemma EarnedSliceBounded(ans: seq<Answer>, start: int, count: int)
  requires 0 <= start && 0 <= count && start + count <= |ans|
  ensures 0 <= EarnedSlice(ans, start, count) <= 2 * count
  decreases count
{
  if count > 0 {
    if ans[start] == AYes { assert Points(ans[start]) == 2; }
    else if ans[start] == APartial { assert Points(ans[start]) == 1; }
    else { assert Points(ans[start]) == 0; }
    EarnedSliceBounded(ans, start + 1, count - 1);
    assert EarnedSlice(ans, start, count) == Points(ans[start]) + EarnedSlice(ans, start + 1, count - 1);
  }
}

// L3. A percentage at or above fifty five can never grade below C.
lemma GradeOfAtLeastC(p: real)
  requires p >= 55.0
  ensures GradeOf(p) == GA || GradeOf(p) == GB || GradeOf(p) == GC
{
  if p >= 85.0 { assert GradeOf(p) == GA; }
  else if p >= 70.0 { assert GradeOf(p) == GB; }
  else { assert GradeOf(p) == GC; }
}

// L4. At or above seventy the review-ready token is the only compliance flag.
lemma FlagsReviewReady(p: real)
  requires p >= 70.0
  ensures Flags(p) == ["DORA_REVIEW_READY"]
{
  assert !(p < 40.0) && !(p < 70.0);
}

method TwinCompute(pp: J) returns (o: Out)
  // R1
  ensures o.score_pct == ScoreNum(pp)
  // R2
  ensures o.grade == GradeOfNum(o.score_pct)
  // R3
  ensures o.grade_title == GradeTitle(o.grade)
  // R4
  ensures o.domain_scores == DomainScoresOf(pp)
  // R5
  ensures o.gaps_count == |Gaps(ExactOf(pp))|
  // R6
  ensures o.gaps == Gaps(ExactOf(pp))
  // R7
  ensures o.all_answered == AllAnsweredAt(ExactOf(pp), 0)
  // R8
  ensures o.supervisory_exposure == LtNum(o.score_pct, 70.0)
  // R9
  ensures o.immediate_action_required == LtNum(o.score_pct, 40.0)
  // R10
  ensures o.incident_route_recommended == LtNum(DomainOf(pp, 1).pct, 67.0)
  // R11
  ensures o.regulatory_framework == "DORA (EU) 2022/2554 · EBA/ESMA/EIOPA RTS on ICT risk management · JC 2023 83"
  // R12
  ensures o.applicable_deadline_note == "DORA applies from 17 January 2025 (Art 64); approximately 22,000 Union financial entities (DORA recital 3)"
  // R13
  ensures o.compliance_flags == FlagsNum(o.score_pct)
{
  var exact := ExactOf(pp);
  var sc := if Poisoned(pp) then NaN else R(ScorePct(ScoredOf(pp)));
  var gr := if sc.NaN? then GF else GradeOf(sc.v);
  var domains := [DomainOf(pp, 0), DomainOf(pp, 1), DomainOf(pp, 2), DomainOf(pp, 3)];
  var gaps := Gaps(exact);
  var flags := if sc.R? && sc.v < 40.0 then ["DORA_NOT_READY", "IMMEDIATE_REMEDIATION_REQUIRED"]
    else if sc.R? && sc.v < 70.0 then ["DORA_GAPS_IDENTIFIED", "SUPERVISORY_EXPOSURE"]
    else ["DORA_REVIEW_READY"];
  var incident := domains[1].pct;
  o := Out(sc, gr, GradeTitle(gr), domains, |gaps|, gaps, AllAnsweredAt(exact, 0),
           sc.R? && sc.v < 70.0, sc.R? && sc.v < 40.0, incident.R? && incident.v < 67.0,
           "DORA (EU) 2022/2554 · EBA/ESMA/EIOPA RTS on ICT risk management · JC 2023 83",
           "DORA applies from 17 January 2025 (Art 64); approximately 22,000 Union financial entities (DORA recital 3)", flags);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  hide *;
  reveal AllAnsweredAt, ExactOf, Gaps;
  var o := TwinCompute(pp);
  assert o.score_pct == ScoreNum(pp);
  assert o.grade == GradeOfNum(o.score_pct);
  assert o.grade_title == GradeTitle(o.grade);
  assert o.domain_scores == DomainScoresOf(pp);
  assert o.gaps_count == |Gaps(ExactOf(pp))|;
  assert o.gaps == Gaps(ExactOf(pp));
  assert o.all_answered == AllAnsweredAt(ExactOf(pp), 0);
  assert o.supervisory_exposure == LtNum(o.score_pct, 70.0);
  assert o.immediate_action_required == LtNum(o.score_pct, 40.0);
  assert o.incident_route_recommended == LtNum(DomainOf(pp, 1).pct, 67.0);
  assert o.regulatory_framework == "DORA (EU) 2022/2554 · EBA/ESMA/EIOPA RTS on ICT risk management · JC 2023 83";
  assert o.applicable_deadline_note == "DORA applies from 17 January 2025 (Art 64); approximately 22,000 Union financial entities (DORA recital 3)";
  assert o.compliance_flags == FlagsNum(o.score_pct);
}

method ConcreteConsumer()
{
  var m: map<string, J> := map["q1" := JStr("yes"), "q2" := JStr("yes"), "q3" := JStr("yes"), "q4" := JStr("yes"), "q5" := JStr("yes"), "q6" := JStr("yes"), "q7" := JStr("yes"), "q8" := JStr("yes"), "q9" := JStr("yes"), "q10" := JStr("yes"), "q11" := JStr("yes"), "q12" := JStr("yes")];
  var p := JObj(map["answers" := JObj(m)]);
  assert Get(p, "answers") == JObj(m);
  assert Raw(p, 0) == JStr("yes") by { assert QId(0) == "q1"; }
  assert Raw(p, 1) == JStr("yes") by { assert QId(1) == "q2"; }
  assert Raw(p, 2) == JStr("yes") by { assert QId(2) == "q3"; }
  assert Raw(p, 3) == JStr("yes") by { assert QId(3) == "q4"; }
  assert Raw(p, 4) == JStr("yes") by { assert QId(4) == "q5"; }
  assert Raw(p, 5) == JStr("yes") by { assert QId(5) == "q6"; }
  assert Raw(p, 6) == JStr("yes") by { assert QId(6) == "q7"; }
  assert Raw(p, 7) == JStr("yes") by { assert QId(7) == "q8"; }
  assert Raw(p, 8) == JStr("yes") by { assert QId(8) == "q9"; }
  assert Raw(p, 9) == JStr("yes") by { assert QId(9) == "q10"; }
  assert Raw(p, 10) == JStr("yes") by { assert QId(10) == "q11"; }
  assert Raw(p, 11) == JStr("yes") by { assert QId(11) == "q12"; }
  assert ExactOf(p) == [AYes, AYes, AYes, AYes, AYes, AYes, AYes, AYes, AYes, AYes, AYes, AYes];
  var a := TwinCompute(p);
  assert |a.domain_scores| == 4 && a.gaps_count == |a.gaps| && a.all_answered;
  assert a.compliance_flags == FlagsNum(a.score_pct);

  var b := TwinCompute(JNull);
  assert ExactOf(JNull)[0] == ANull;
  assert |b.domain_scores| == 4 && b.gaps_count == |b.gaps| && !b.all_answered;
}
