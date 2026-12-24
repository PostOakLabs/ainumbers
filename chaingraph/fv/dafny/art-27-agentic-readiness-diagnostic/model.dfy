// Input values arrive tagged by JavaScript type; strings are UTF-16 code units.
datatype J = JUndef | JNull | JBool(b: bool) | JNum(txt: seq<int>, h: int) | JStr(s: seq<int>) | JArr(h: int) | JObj(h: int)

function U(t: string): seq<int>
{
  seq(|t|, i requires 0 <= i < |t| => t[i] as int)
}

predicate Truthy(v: J)
{
  match v
  case JUndef => false
  case JNull => false
  case JBool(b) => b
  case JNum(t, _) => t != U("0") && t != U("NaN")
  case JStr(s) => |s| > 0
  case JArr(_) => true
  case JObj(_) => true
}

// The === operator: values by content, objects by reference, NaN never equal.
predicate StrictEq(a: J, b: J)
{
  match a
  case JNum(t, _) => b.JNum? && b.txt == t && t != U("NaN")
  case JArr(h) => b.JArr? && b.h == h
  case JObj(h) => b.JObj? && b.h == h
  case _ => a == b
}

// Agentic payments readiness: twelve answers, four domain scores and a grade.
datatype Gap = Gap(question: seq<char>, domain: seq<char>, severity: seq<char>)

datatype Out = Out(
  outOfDomain: bool,
  verdict: seq<char>,
  scorePct: int,
  policyPct: int,
  protocolPct: int,
  controlsPct: int,
  runtimePct: int,
  allAnswered: bool,
  isReady: bool,
  gaps: seq<Gap>
)

function val(c: char): int
{
  if c == 'Y' then 2 else if c == 'P' then 1 else 0
}

function good(c: char): bool
{
  c == 'Y' || c == 'P' || c == 'N'
}

function sum3(s: seq<char>, i: int): int
  requires 0 <= i && i + 2 < |s|
{
  val(s[i]) + val(s[i+1]) + val(s[i+2])
}

function totalVal(s: seq<char>): int
  requires |s| == 12
{
  sum3(s, 0) + sum3(s, 3) + sum3(s, 6) + sum3(s, 9)
}

function roundPct(t: int): int
{
  (((t as real) * 100.0) / 6.0 + 0.5).Floor
}

function roundScore(t: int): int
{
  (((t as real) * 100.0) / 24.0 + 0.5).Floor
}

function gradeOf(p: int): seq<char>
{
  if p >= 85 then "A"
  else if p >= 70 then "B"
  else if p >= 55 then "C"
  else if p >= 40 then "D"
  else "F"
}

function allGood(s: seq<char>, i: int): bool
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i == |s| then true else good(s[i]) && allGood(s, i+1)
}

function countGap(s: seq<char>, i: int): int
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i == |s| then 0 else (if s[i] == 'Y' then 0 else 1) + countGap(s, i+1)
}

lemma RoundFloorMono(a: real, b: real)
  requires a <= b
  ensures (a + 0.5).Floor <= (b + 0.5).Floor
{
}

lemma RoundPctMono(a: int, b: int)
  requires a <= b
  ensures roundPct(a) <= roundPct(b)
{
  RoundFloorMono(((a as real) * 100.0) / 6.0 + 0.5, ((b as real) * 100.0) / 6.0 + 0.5);
}

lemma RoundScoreMono(a: int, b: int)
  requires a <= b
  ensures roundScore(a) <= roundScore(b)
{
  RoundFloorMono(((a as real) * 100.0) / 24.0 + 0.5, ((b as real) * 100.0) / 24.0 + 0.5);
}

predicate InheritedName(s: seq<int>)
{
  s == U("constructor") || s == U("toString") || s == U("toLocaleString") || s == U("valueOf") ||
  s == U("hasOwnProperty") || s == U("isPrototypeOf") || s == U("propertyIsEnumerable") || s == U("__proto__") ||
  s == U("__defineGetter__") || s == U("__defineSetter__") || s == U("__lookupGetter__") || s == U("__lookupSetter__")
}

// Lists, objects and inherited member names are not followed.
predicate Unmodelled(v: J) { v.JArr? || v.JObj? || (v.JStr? && InheritedName(v.s)) }

predicate AnyUnmodelled(q: seq<J>) { exists i | 0 <= i < |q| :: Unmodelled(q[i]) }

function Code(v: J): char
{
  if v == JStr(U("yes")) then 'Y' else if v == JStr(U("partial")) then 'P' else if v == JStr(U("no")) then 'N' else 'X'
}

function Codes(q: seq<J>): seq<char>
  requires |q| == 12
{
  seq(12, i requires 0 <= i < 12 => Code(q[i]))
}

function GapOf(c: char, name: seq<char>, dom: seq<char>): seq<Gap>
{
  if c == 'Y' then [] else [Gap(name, dom, if c == 'P' then "partial" else "no")]
}

function GapList(a: seq<char>): seq<Gap>
  requires |a| == 12
{
  GapOf(a[0], "q1", "policy") + GapOf(a[1], "q2", "policy") + GapOf(a[2], "q3", "policy") +
  GapOf(a[3], "q4", "protocol") + GapOf(a[4], "q5", "protocol") + GapOf(a[5], "q6", "protocol") +
  GapOf(a[6], "q7", "controls") + GapOf(a[7], "q8", "controls") + GapOf(a[8], "q9", "controls") +
  GapOf(a[9], "q10", "runtime") + GapOf(a[10], "q11", "runtime") + GapOf(a[11], "q12", "runtime")
}

lemma GapListLength(a: seq<char>)
  requires |a| == 12
  ensures |GapList(a)| == countGap(a, 0)
{
  assert countGap(a, 12) == 0;
  assert countGap(a, 11) == |GapOf(a[11], "q12", "runtime")|;
  assert countGap(a, 10) == |GapOf(a[10], "q11", "runtime")| + countGap(a, 11);
  assert countGap(a, 9) == |GapOf(a[9], "q10", "runtime")| + countGap(a, 10);
  assert countGap(a, 8) == |GapOf(a[8], "q9", "controls")| + countGap(a, 9);
  assert countGap(a, 7) == |GapOf(a[7], "q8", "controls")| + countGap(a, 8);
  assert countGap(a, 6) == |GapOf(a[6], "q7", "controls")| + countGap(a, 7);
  assert countGap(a, 5) == |GapOf(a[5], "q6", "protocol")| + countGap(a, 6);
  assert countGap(a, 4) == |GapOf(a[4], "q5", "protocol")| + countGap(a, 5);
  assert countGap(a, 3) == |GapOf(a[3], "q4", "protocol")| + countGap(a, 4);
  assert countGap(a, 2) == |GapOf(a[2], "q3", "policy")| + countGap(a, 3);
  assert countGap(a, 1) == |GapOf(a[1], "q2", "policy")| + countGap(a, 2);
}

method TwinCompute(q: seq<J>) returns (o: Out)
  requires |q| == 12
  ensures o.outOfDomain == AnyUnmodelled(q)
  ensures o.scorePct == roundScore(totalVal(Codes(q)))
  ensures o.policyPct == roundPct(sum3(Codes(q), 0))
  ensures o.protocolPct == roundPct(sum3(Codes(q), 3))
  ensures o.controlsPct == roundPct(sum3(Codes(q), 6))
  ensures o.runtimePct == roundPct(sum3(Codes(q), 9))
  ensures o.verdict == gradeOf(o.scorePct)
  ensures o.isReady == (o.verdict == "A" || o.verdict == "B")
  ensures o.allAnswered == allGood(Codes(q), 0)
  ensures |o.gaps| == countGap(Codes(q), 0)
{
  var answers := Codes(q);
  var p0 := sum3(answers, 0);
  var p1 := sum3(answers, 3);
  var p2 := sum3(answers, 6);
  var p3 := sum3(answers, 9);
  var tot := p0 + p1 + p2 + p3;
  var sc := roundScore(tot);
  var vd := gradeOf(sc);
  var rd := vd == "A" || vd == "B";
  var ag := allGood(answers, 0);
  GapListLength(answers);
  o := Out(AnyUnmodelled(q), vd, sc, roundPct(p0), roundPct(p1), roundPct(p2), roundPct(p3), ag, rd, GapList(answers));
}

method TwinComputeFull(q: seq<J>) returns (o: Out)
  requires |q| == 12
{
  o := TwinCompute(q);
}

method AssertSpec(q: seq<J>)
  requires |q| == 12
{
  var o := TwinCompute(q);
  assert o.outOfDomain == AnyUnmodelled(q);
  assert o.scorePct == roundScore(totalVal(Codes(q)));
  assert o.policyPct == roundPct(sum3(Codes(q), 0));
  assert o.protocolPct == roundPct(sum3(Codes(q), 3));
  assert o.controlsPct == roundPct(sum3(Codes(q), 6));
  assert o.runtimePct == roundPct(sum3(Codes(q), 9));
  assert o.verdict == gradeOf(o.scorePct);
  assert o.isReady == (o.verdict == "A" || o.verdict == "B");
  assert o.allAnswered == allGood(Codes(q), 0);
  assert |o.gaps| == countGap(Codes(q), 0);
}
