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

// MCP server deployability: twelve answers, four domain scores and a grade.
predicate InheritedName(s: seq<int>)
{
  s == U("constructor") || s == U("toString") || s == U("toLocaleString") || s == U("valueOf") ||
  s == U("hasOwnProperty") || s == U("isPrototypeOf") || s == U("propertyIsEnumerable") || s == U("__proto__") ||
  s == U("__defineGetter__") || s == U("__defineSetter__") || s == U("__lookupGetter__") || s == U("__lookupSetter__")
}

// Lists, objects and inherited member names are not followed.
predicate Unmodelled(v: J) { v.JArr? || v.JObj? || (v.JStr? && InheritedName(v.s)) }

predicate AnyUnmodelled(q: seq<J>) { exists i | 0 <= i < |q| :: Unmodelled(q[i]) }

function Ans(v: J): seq<char>
{
  if v == JStr(U("yes")) then "yes" else if v == JStr(U("partial")) then "partial" else if v == JStr(U("no")) then "no" else ""
}

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma MulLeMonoLeft(c: real, a: real, b: real)
  requires c >= 0.0
  requires a <= b
  ensures c * a <= c * b
{
  assert c * b - c * a == c * (b - a);
  assert c * (b - a) >= 0.0;
}

lemma DivMonoPos(a: real, b: real, c: real)
  requires a <= b
  requires c > 0.0
  ensures a / c <= b / c
{
  assert 1.0 / c > 0.0;
  assert (1.0 / c) * a == a / c;
  assert (1.0 / c) * b == b / c;
  MulLeMonoLeft(1.0 / c, a, b);
}

function {:opaque} roundPct(n: int, d: int): int
  requires d != 0
{
  ((100.0 * (n as real)) / (d as real) + 0.5).Floor as int
}

lemma RoundPctMono(nA: int, nB: int, d: int)
  requires nA <= nB
  requires d > 0
  ensures roundPct(nA, d) <= roundPct(nB, d)
{
  reveal roundPct();
  var a: real := (100.0 * (nA as real)) / (d as real) + 0.5;
  var b: real := (100.0 * (nB as real)) / (d as real) + 0.5;
  assert (nA as real) <= (nB as real);
  assert (d as real) > 0.0;
  assert d != 0;
  DivMonoPos(nA as real, nB as real, d as real);
  assert (100.0 * (nA as real)) / (d as real) == (1.0 / (d as real)) * (100.0 * (nA as real));
  assert 100.0 * ((nA as real) / (d as real)) == 100.0 * ((1.0 / (d as real)) * (nA as real));
  assert (1.0 / (d as real)) * (100.0 * (nA as real)) == 100.0 * ((1.0 / (d as real)) * (nA as real));
  assert (100.0 * (nA as real)) / (d as real) == 100.0 * ((nA as real) / (d as real));
  assert (100.0 * (nB as real)) / (d as real) == (1.0 / (d as real)) * (100.0 * (nB as real));
  assert 100.0 * ((nB as real) / (d as real)) == 100.0 * ((1.0 / (d as real)) * (nB as real));
  assert (1.0 / (d as real)) * (100.0 * (nB as real)) == 100.0 * ((1.0 / (d as real)) * (nB as real));
  assert (100.0 * (nB as real)) / (d as real) == 100.0 * ((nB as real) / (d as real));
  MulLeMonoLeft(100.0, (nA as real) / (d as real), (nB as real) / (d as real));
  assert a <= b;
  FloorMono(a, b);
}

lemma RoundPctBounds(n: int, d: int)
  requires d > 0
  requires 0 <= n <= d
  ensures 0 <= roundPct(n, d) <= 100
{
  reveal roundPct();
  var nr: real := n as real;
  var dr: real := d as real;
  assert dr > 0.0;
  assert d != 0;
  assert 0.0 <= nr <= dr;
  DivMonoPos(nr, dr, dr);
  assert dr / dr == 1.0;
  assert nr / dr <= 1.0;
  assert 0.0 <= nr / dr;
  assert (100.0 * nr) / dr == (1.0 / dr) * (100.0 * nr);
  assert 100.0 * (nr / dr) == 100.0 * ((1.0 / dr) * nr);
  assert (1.0 / dr) * (100.0 * nr) == 100.0 * ((1.0 / dr) * nr);
  assert (100.0 * nr) / dr == 100.0 * (nr / dr);
  var y: real := (100.0 * nr) / dr + 0.5;
  assert 0.5 <= y <= 100.5;
  FloorMono(0.5, y);
  FloorMono(y, 100.5);
  assert y.Floor >= 0;
  assert y.Floor <= 100;
}

function valueOf(s: seq<char>): int
{
  if s == "yes" then 2 else if s == "partial" then 1 else 0
}

function isValid(s: seq<char>): bool
{
  s == "yes" || s == "partial" || s == "no"
}

lemma ValueOfBounds(s: seq<char>)
  ensures 0 <= valueOf(s) <= 2
{
}

function domainScore(a: seq<char>, b: seq<char>, c: seq<char>): int
{
  valueOf(a) + valueOf(b) + valueOf(c)
}

lemma DomainScoreBounds(a: seq<char>, b: seq<char>, c: seq<char>)
  ensures 0 <= domainScore(a, b, c) <= 6
{
  ValueOfBounds(a);
  ValueOfBounds(b);
  ValueOfBounds(c);
}

function totalScore(q1: seq<char>, q2: seq<char>, q3: seq<char>, q4: seq<char>, q5: seq<char>, q6: seq<char>, q7: seq<char>, q8: seq<char>, q9: seq<char>, q10: seq<char>, q11: seq<char>, q12: seq<char>): int
{
  domainScore(q1, q2, q3) + domainScore(q4, q5, q6) + domainScore(q7, q8, q9) + domainScore(q10, q11, q12)
}

lemma TotalScoreBounds(q1: seq<char>, q2: seq<char>, q3: seq<char>, q4: seq<char>, q5: seq<char>, q6: seq<char>, q7: seq<char>, q8: seq<char>, q9: seq<char>, q10: seq<char>, q11: seq<char>, q12: seq<char>)
  ensures 0 <= totalScore(q1, q2, q3, q4, q5, q6, q7, q8, q9, q10, q11, q12) <= 24
{
  DomainScoreBounds(q1, q2, q3);
  DomainScoreBounds(q4, q5, q6);
  DomainScoreBounds(q7, q8, q9);
  DomainScoreBounds(q10, q11, q12);
}

function allValid(q1: seq<char>, q2: seq<char>, q3: seq<char>, q4: seq<char>, q5: seq<char>, q6: seq<char>, q7: seq<char>, q8: seq<char>, q9: seq<char>, q10: seq<char>, q11: seq<char>, q12: seq<char>): bool
{
  isValid(q1) && isValid(q2) && isValid(q3) && isValid(q4) && isValid(q5) && isValid(q6) &&
  isValid(q7) && isValid(q8) && isValid(q9) && isValid(q10) && isValid(q11) && isValid(q12)
}

function grade(pct: int): seq<char>
{
  if pct >= 85 then "A" else if pct >= 70 then "B" else if pct >= 55 then "C" else if pct >= 40 then "D" else "F"
}

datatype Gap = Gap(question: seq<char>, domain: seq<char>, severity: seq<char>)

function gapOf(ans: seq<char>, name: seq<char>, dom: seq<char>): seq<Gap>
{
  var v := valueOf(ans);
  if v == 2 then [] else [Gap(name, dom, if v == 0 then "no" else "partial")]
}

function gapList(q1: seq<char>, q2: seq<char>, q3: seq<char>, q4: seq<char>, q5: seq<char>, q6: seq<char>, q7: seq<char>, q8: seq<char>, q9: seq<char>, q10: seq<char>, q11: seq<char>, q12: seq<char>): seq<Gap>
{
  gapOf(q1, "q1", "defs") + gapOf(q2, "q2", "defs") + gapOf(q3, "q3", "defs") +
  gapOf(q4, "q4", "transport") + gapOf(q5, "q5", "transport") + gapOf(q6, "q6", "transport") +
  gapOf(q7, "q7", "security") + gapOf(q8, "q8", "security") + gapOf(q9, "q9", "security") +
  gapOf(q10, "q10", "ops") + gapOf(q11, "q11", "ops") + gapOf(q12, "q12", "ops")
}

datatype Out = Out(
  outOfDomain: bool,
  verdict: seq<char>,
  score_pct: int,
  defs_pct: int,
  transport_pct: int,
  security_pct: int,
  ops_pct: int,
  all_answered: bool,
  is_deployable: bool,
  gaps: seq<Gap>
)

method TwinCompute(q: seq<J>) returns (o: Out)
  requires |q| == 12
  ensures o.outOfDomain == AnyUnmodelled(q)
  ensures o.score_pct == roundPct(totalScore(Ans(q[0]), Ans(q[1]), Ans(q[2]), Ans(q[3]), Ans(q[4]), Ans(q[5]), Ans(q[6]), Ans(q[7]), Ans(q[8]), Ans(q[9]), Ans(q[10]), Ans(q[11])), 24)
  ensures o.defs_pct == roundPct(domainScore(Ans(q[0]), Ans(q[1]), Ans(q[2])), 6)
  ensures o.transport_pct == roundPct(domainScore(Ans(q[3]), Ans(q[4]), Ans(q[5])), 6)
  ensures o.security_pct == roundPct(domainScore(Ans(q[6]), Ans(q[7]), Ans(q[8])), 6)
  ensures o.ops_pct == roundPct(domainScore(Ans(q[9]), Ans(q[10]), Ans(q[11])), 6)
  ensures o.verdict == grade(o.score_pct)
  ensures o.all_answered == allValid(Ans(q[0]), Ans(q[1]), Ans(q[2]), Ans(q[3]), Ans(q[4]), Ans(q[5]), Ans(q[6]), Ans(q[7]), Ans(q[8]), Ans(q[9]), Ans(q[10]), Ans(q[11]))
  ensures o.is_deployable == (o.verdict == "A" || o.verdict == "B")
  ensures o.gaps == gapList(Ans(q[0]), Ans(q[1]), Ans(q[2]), Ans(q[3]), Ans(q[4]), Ans(q[5]), Ans(q[6]), Ans(q[7]), Ans(q[8]), Ans(q[9]), Ans(q[10]), Ans(q[11]))
  ensures 0 <= o.score_pct <= 100
{
  var tdefs: int := domainScore(Ans(q[0]), Ans(q[1]), Ans(q[2]));
  var ttransport: int := domainScore(Ans(q[3]), Ans(q[4]), Ans(q[5]));
  var tsecurity: int := domainScore(Ans(q[6]), Ans(q[7]), Ans(q[8]));
  var tops: int := domainScore(Ans(q[9]), Ans(q[10]), Ans(q[11]));
  var ttot: int := tdefs + ttransport + tsecurity + tops;
  var sp: int := roundPct(ttot, 24);
  var vd: seq<char> := grade(sp);
  var aa: bool := allValid(Ans(q[0]), Ans(q[1]), Ans(q[2]), Ans(q[3]), Ans(q[4]), Ans(q[5]), Ans(q[6]), Ans(q[7]), Ans(q[8]), Ans(q[9]), Ans(q[10]), Ans(q[11]));
  var dep: bool := vd == "A" || vd == "B";
  var gs: seq<Gap> := gapList(Ans(q[0]), Ans(q[1]), Ans(q[2]), Ans(q[3]), Ans(q[4]), Ans(q[5]), Ans(q[6]), Ans(q[7]), Ans(q[8]), Ans(q[9]), Ans(q[10]), Ans(q[11]));
  TotalScoreBounds(Ans(q[0]), Ans(q[1]), Ans(q[2]), Ans(q[3]), Ans(q[4]), Ans(q[5]), Ans(q[6]), Ans(q[7]), Ans(q[8]), Ans(q[9]), Ans(q[10]), Ans(q[11]));
  RoundPctBounds(ttot, 24);
  o := Out(AnyUnmodelled(q), vd, sp, roundPct(tdefs, 6), roundPct(ttransport, 6), roundPct(tsecurity, 6), roundPct(tops, 6), aa, dep, gs);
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
  assert o.score_pct == roundPct(totalScore(Ans(q[0]), Ans(q[1]), Ans(q[2]), Ans(q[3]), Ans(q[4]), Ans(q[5]), Ans(q[6]), Ans(q[7]), Ans(q[8]), Ans(q[9]), Ans(q[10]), Ans(q[11])), 24);
  assert o.defs_pct == roundPct(domainScore(Ans(q[0]), Ans(q[1]), Ans(q[2])), 6);
  assert o.transport_pct == roundPct(domainScore(Ans(q[3]), Ans(q[4]), Ans(q[5])), 6);
  assert o.security_pct == roundPct(domainScore(Ans(q[6]), Ans(q[7]), Ans(q[8])), 6);
  assert o.ops_pct == roundPct(domainScore(Ans(q[9]), Ans(q[10]), Ans(q[11])), 6);
  assert o.verdict == grade(o.score_pct);
  assert o.all_answered == allValid(Ans(q[0]), Ans(q[1]), Ans(q[2]), Ans(q[3]), Ans(q[4]), Ans(q[5]), Ans(q[6]), Ans(q[7]), Ans(q[8]), Ans(q[9]), Ans(q[10]), Ans(q[11]));
  assert o.is_deployable == (o.verdict == "A" || o.verdict == "B");
  assert o.gaps == gapList(Ans(q[0]), Ans(q[1]), Ans(q[2]), Ans(q[3]), Ans(q[4]), Ans(q[5]), Ans(q[6]), Ans(q[7]), Ans(q[8]), Ans(q[9]), Ans(q[10]), Ans(q[11]));
  assert 0 <= o.score_pct <= 100;
}
