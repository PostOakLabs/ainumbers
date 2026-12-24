// Model of the Tempo validator readiness score: twelve answers in five groups, the
// group and total scores, their rounded percentages, a letter grade and the
// partner-contact notice.
//
// An answer is looked up in the score table by its property key, so a one-element
// list scores like its element. The notice is cleared only by the string "yes".
// Answers whose key names an inherited member of the table, and objects that carry
// their own conversion members, are outside the modelled domain.

datatype J = JNull | JBool(b: bool) | JNum(text: seq<char>) | JStr(s: seq<char>) | JArr(items: seq<J>) | JObj(ownConversion: bool)

function Elem(v: J): seq<char>
  decreases v
{
  match v
  case JNull => ""
  case JBool(b) => if b then "true" else "false"
  case JNum(t) => t
  case JStr(s) => s
  case JArr(xs) => Join(xs)
  case JObj(_) => "[object Object]"
}

function Join(xs: seq<J>): seq<char>
  decreases xs
{
  if |xs| == 0 then ""
  else if |xs| == 1 then Elem(xs[0])
  else Elem(xs[0]) + "," + Join(xs[1..])
}

predicate Converts(v: J)
  decreases v
{
  match v
  case JArr(xs) => forall i :: 0 <= i < |xs| ==> Converts(xs[i])
  case JObj(own) => !own
  case _ => true
}

function Answer(v: J): seq<char>
{
  if v.JNull? then "no" else Elem(v)
}

predicate Inherited(k: seq<char>)
{
  k in ["constructor", "toString", "toLocaleString", "valueOf", "hasOwnProperty", "isPrototypeOf",
        "propertyIsEnumerable", "__proto__", "__defineGetter__", "__defineSetter__",
        "__lookupGetter__", "__lookupSetter__"]
}

predicate InDomain(vs: seq<J>)
{
  forall i :: 0 <= i < |vs| ==> Converts(vs[i]) && !Inherited(Answer(vs[i]))
}

function qscore(a: seq<char>): int
{
  if a == "yes" then 4 else if a == "partial" then 2 else 0
}

function dimScore(a: seq<char>, b: seq<char>, c: seq<char>): int
{
  qscore(a) + qscore(b) + qscore(c)
}

function dimScore2(a: seq<char>, b: seq<char>): int
{
  qscore(a) + qscore(b)
}

function totalScore(q1: seq<char>, q2: seq<char>, q3: seq<char>, q4: seq<char>, q5: seq<char>, q6: seq<char>, q7: seq<char>, q8: seq<char>, q9: seq<char>, q10: seq<char>, q11: seq<char>, q12: seq<char>): int
{
  dimScore(q1, q2, q3) + dimScore(q4, q5, q6) + dimScore2(q7, q8) + dimScore2(q9, q10) + dimScore2(q11, q12)
}

function {:opaque} roundPct(score: int, max: int): int
{
  if max == 0 then 0 else ((score as real) * 100.0 / (max as real) + 0.5).Floor
}

function gradeOf(score: int): seq<char>
{
  if score >= 40 then "A"
  else if score >= 30 then "B"
  else if score >= 20 then "C"
  else if score >= 12 then "D"
  else "F"
}

datatype Out = Out(
  verdict: seq<char>,
  totalScore: int,
  totalMax: int,
  totalPct: int,
  hwScore: int,
  hwMax: int,
  hwPct: int,
  osScore: int,
  osMax: int,
  osPct: int,
  keyScore: int,
  keyMax: int,
  keyPct: int,
  telScore: int,
  telMax: int,
  telPct: int,
  upgScore: int,
  upgMax: int,
  upgPct: int,
  requiresPermissioning: bool,
  ids: seq<seq<char>>,
  labels: seq<seq<char>>
)

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma QScoreRange(a: seq<char>)
  ensures 0 <= qscore(a) <= 4
{
}

lemma DimScoreRange3(a: seq<char>, b: seq<char>, c: seq<char>)
  ensures 0 <= dimScore(a, b, c) <= 12
{
  QScoreRange(a);
  QScoreRange(b);
  QScoreRange(c);
}

lemma DimScoreRange2(a: seq<char>, b: seq<char>)
  ensures 0 <= dimScore2(a, b) <= 8
{
  QScoreRange(a);
  QScoreRange(b);
}

lemma TotalRange(q1: seq<char>, q2: seq<char>, q3: seq<char>, q4: seq<char>, q5: seq<char>, q6: seq<char>, q7: seq<char>, q8: seq<char>, q9: seq<char>, q10: seq<char>, q11: seq<char>, q12: seq<char>)
  ensures 0 <= totalScore(q1,q2,q3,q4,q5,q6,q7,q8,q9,q10,q11,q12) <= 48
{
  DimScoreRange3(q1,q2,q3);
  DimScoreRange3(q4,q5,q6);
  DimScoreRange2(q7,q8);
  DimScoreRange2(q9,q10);
  DimScoreRange2(q11,q12);
}

lemma RoundPctMono(scoreA: int, scoreB: int, max: int)
  requires 0 < max
  requires scoreA <= scoreB
  ensures roundPct(scoreA, max) <= roundPct(scoreB, max)
{
  reveal roundPct();
  var x := (scoreA as real) * 100.0 / (max as real) + 0.5;
  var y := (scoreB as real) * 100.0 / (max as real) + 0.5;
  assert x <= y;
  FloorMono(x, y);
}

lemma RoundPctOfZero(max: int)
  requires 0 < max
  ensures roundPct(0, max) == 0
{
  reveal roundPct();
  assert (0 as real) * 100.0 / (max as real) == 0.0;
}

lemma RoundPctOfSelf(max: int)
  requires 0 < max
  ensures roundPct(max, max) == 100
{
  reveal roundPct();
  var xr := (max as real);
  assert xr != 0.0;
  assert xr / xr == 1.0;
  assert xr * 100.0 / xr == (xr / xr) * 100.0;
}

lemma RoundPctRange(score: int, max: int)
  requires 0 < max
  requires 0 <= score <= max
  ensures 0 <= roundPct(score, max) <= 100
{
  RoundPctMono(0, score, max);
  RoundPctMono(score, max, max);
  RoundPctOfZero(max);
  RoundPctOfSelf(max);
}

method TwinCompute(
  q1: seq<char>, q2: seq<char>, q3: seq<char>, q4: seq<char>,
  q5: seq<char>, q6: seq<char>, q7: seq<char>, q8: seq<char>,
  q9: seq<char>, q10: seq<char>, q11: seq<char>, q12: seq<char>, q8Raw: J
) returns (o: Out)
  ensures o.verdict == gradeOf(totalScore(q1,q2,q3,q4,q5,q6,q7,q8,q9,q10,q11,q12))
  ensures o.totalScore == totalScore(q1,q2,q3,q4,q5,q6,q7,q8,q9,q10,q11,q12)
  ensures o.totalMax == 48
  ensures o.totalPct == roundPct(totalScore(q1,q2,q3,q4,q5,q6,q7,q8,q9,q10,q11,q12),48)
  ensures 0 <= o.totalScore <= o.totalMax
  ensures 0 <= o.totalPct <= 100
  ensures o.requiresPermissioning == (q8Raw != J.JStr("yes"))
  ensures o.hwScore == dimScore(q1,q2,q3)
  ensures o.hwMax == 12
  ensures o.hwPct == roundPct(o.hwScore,o.hwMax)
  ensures o.osScore == dimScore(q4,q5,q6)
  ensures o.osMax == 12
  ensures o.osPct == roundPct(o.osScore,o.osMax)
  ensures o.keyScore == dimScore2(q7,q8)
  ensures o.keyMax == 8
  ensures o.keyPct == roundPct(o.keyScore,o.keyMax)
  ensures o.telScore == dimScore2(q9,q10)
  ensures o.telMax == 8
  ensures o.telPct == roundPct(o.telScore,o.telMax)
  ensures o.upgScore == dimScore2(q11,q12)
  ensures o.upgMax == 8
  ensures o.upgPct == roundPct(o.upgScore,o.upgMax)
  ensures o.ids == ["hw", "os", "key", "tel", "upg"]
  ensures o.labels == ["Hardware", "OS / Software", "Key Management", "Telemetry", "Upgrade Cadence"]
{
  var hw := qscore(q1) + qscore(q2) + qscore(q3);
  var os := qscore(q4) + qscore(q5) + qscore(q6);
  var key := qscore(q7) + qscore(q8);
  var tel := qscore(q9) + qscore(q10);
  var upg := qscore(q11) + qscore(q12);
  var t := hw + os + key + tel + upg;
  TotalRange(q1,q2,q3,q4,q5,q6,q7,q8,q9,q10,q11,q12);
  DimScoreRange3(q1,q2,q3);
  DimScoreRange3(q4,q5,q6);
  DimScoreRange2(q7,q8);
  DimScoreRange2(q9,q10);
  DimScoreRange2(q11,q12);
  RoundPctRange(t, 48);
  RoundPctRange(hw, 12);
  RoundPctRange(os, 12);
  RoundPctRange(key, 8);
  RoundPctRange(tel, 8);
  RoundPctRange(upg, 8);
  o := Out(gradeOf(t), t, 48, roundPct(t,48), hw, 12, roundPct(hw,12), os, 12, roundPct(os,12), key, 8, roundPct(key,8), tel, 8, roundPct(tel,8), upg, 8, roundPct(upg,8), q8Raw != J.JStr("yes"),
    ["hw", "os", "key", "tel", "upg"], ["Hardware", "OS / Software", "Key Management", "Telemetry", "Upgrade Cadence"]);
}

method TwinComputeFull(
  v1: J, v2: J, v3: J, v4: J, v5: J, v6: J, v7: J, v8: J, v9: J, v10: J, v11: J, v12: J
) returns (o: Out)
{
  o := TwinCompute(Answer(v1), Answer(v2), Answer(v3), Answer(v4), Answer(v5), Answer(v6), Answer(v7), Answer(v8), Answer(v9), Answer(v10), Answer(v11), Answer(v12), v8);
}

method AssertSpec(q1: seq<char>, q2: seq<char>, q3: seq<char>, q4: seq<char>, q5: seq<char>, q6: seq<char>, q7: seq<char>, q8: seq<char>, q9: seq<char>, q10: seq<char>, q11: seq<char>, q12: seq<char>, q8Raw: J)
{
  var o := TwinCompute(q1, q2, q3, q4, q5, q6, q7, q8, q9, q10, q11, q12, q8Raw);
  assert o.verdict == gradeOf(totalScore(q1,q2,q3,q4,q5,q6,q7,q8,q9,q10,q11,q12));
  assert o.totalScore == totalScore(q1,q2,q3,q4,q5,q6,q7,q8,q9,q10,q11,q12);
  assert o.totalMax == 48;
  assert o.totalPct == roundPct(totalScore(q1,q2,q3,q4,q5,q6,q7,q8,q9,q10,q11,q12),48);
  assert 0 <= o.totalScore <= o.totalMax;
  assert 0 <= o.totalPct <= 100;
  assert o.requiresPermissioning == (q8Raw != J.JStr("yes"));
  assert o.hwScore == dimScore(q1,q2,q3);
  assert o.hwMax == 12;
  assert o.hwPct == roundPct(o.hwScore,o.hwMax);
  assert o.osScore == dimScore(q4,q5,q6);
  assert o.osMax == 12;
  assert o.osPct == roundPct(o.osScore,o.osMax);
  assert o.keyScore == dimScore2(q7,q8);
  assert o.keyMax == 8;
  assert o.keyPct == roundPct(o.keyScore,o.keyMax);
  assert o.telScore == dimScore2(q9,q10);
  assert o.telMax == 8;
  assert o.telPct == roundPct(o.telScore,o.telMax);
  assert o.upgScore == dimScore2(q11,q12);
  assert o.upgMax == 8;
  assert o.upgPct == roundPct(o.upgScore,o.upgMax);
  assert o.ids == ["hw", "os", "key", "tel", "upg"];
  assert o.labels == ["Hardware", "OS / Software", "Key Management", "Telemetry", "Upgrade Cadence"];
}
