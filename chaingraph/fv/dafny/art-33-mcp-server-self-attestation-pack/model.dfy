// Target: art-33-mcp-server-self-attestation-pack
// Dafny model. Model of compute(pp)'s decision layer over exact ints.
// The twin driver resolves the five domain checks (regex and object-shape
// tests in plain JS) and passes pass/warn/fail counts plus the ordered
// fail and warn check codes. Dafny decides scores, grade, counters and the
// fail-then-warn remediation skeleton. NO float types anywhere.

function pctOf(got: int, max: int): int
{
  if max == 0 then 100 else (200 * got + max) / (2 * max)
}

function gradeFor(pct: int): seq<char>
{
  if pct >= 90 then "A"
  else if pct >= 78 then "B"
  else if pct >= 62 then "C"
  else if pct >= 45 then "D"
  else "F"
}

function domGot(p: int, w: int): int
{
  2 * p + w
}

function domMax(p: int, w: int, f: int): int
{
  2 * (p + w + f)
}

function sumSeq(s: seq<int>): int
  decreases |s|
{
  if |s| == 0 then 0 else s[0] + sumSeq(s[1..])
}

function scoresOf(pc: seq<int>, wc: seq<int>, fc: seq<int>): seq<int>
  requires |pc| == |wc| && |pc| == |fc|
  decreases |pc|
{
  if |pc| == 0 then []
  else [pctOf(domGot(pc[0], wc[0]), domMax(pc[0], wc[0], fc[0]))] + scoresOf(pc[1..], wc[1..], fc[1..])
}

function repeatStr(s: seq<char>, n: int): seq<seq<char>>
  decreases n
{
  if n <= 0 then [] else [s] + repeatStr(s, n - 1)
}

function ranksOf(n: int): seq<int>
  decreases n
{
  if n <= 0 then [] else ranksOf(n - 1) + [n]
}

datatype Out = Out(
  composite_grade: seq<char>,
  composite_score: int,
  domain_scores: seq<int>,
  pass_count: int,
  warn_count: int,
  fail_count: int,
  remediation_codes: seq<seq<char>>,
  remediation_domains: seq<char>,
  remediation_severities: seq<seq<char>>,
  remediation_ranks: seq<int>
)

lemma ScoringExamples()
  ensures pctOf(11, 12) == 92
  ensures pctOf(39, 40) == 98
  ensures pctOf(0, 0) == 100
  ensures gradeFor(98) == "A"
  ensures gradeFor(92) == "A"
  ensures gradeFor(78) == "B"
  ensures gradeFor(62) == "C"
  ensures gradeFor(45) == "D"
  ensures gradeFor(44) == "F"
  ensures ranksOf(1) == [1]
  ensures repeatStr("fail", 1) == ["fail"]
{
}

method TwinCompute(
  pc: seq<int>, wc: seq<int>, fc: seq<int>,
  fail_codes: seq<seq<char>>, warn_codes: seq<seq<char>>,
  fail_doms: seq<char>, warn_doms: seq<char>
) returns (o: Out)
  requires |pc| == 5 && |wc| == 5 && |fc| == 5
  requires |fail_codes| == |fail_doms| && |warn_codes| == |warn_doms|
  requires |fail_codes| == sumSeq(fc) && |warn_codes| == sumSeq(wc)
  // SPEC S1
  ensures o.composite_score == pctOf(2 * sumSeq(pc) + sumSeq(wc), 2 * (sumSeq(pc) + sumSeq(wc) + sumSeq(fc)))
  // SPEC S2
  ensures o.composite_grade == gradeFor(o.composite_score)
  // SPEC S3
  ensures o.domain_scores == scoresOf(pc, wc, fc)
  // SPEC S4
  ensures o.pass_count == sumSeq(pc)
  // SPEC S5
  ensures o.warn_count == sumSeq(wc)
  // SPEC S6
  ensures o.fail_count == sumSeq(fc)
  // SPEC S7
  ensures o.remediation_codes == fail_codes + warn_codes
  // SPEC S8
  ensures o.remediation_domains == fail_doms + warn_doms
  // SPEC S9
  ensures o.remediation_severities == repeatStr("fail", |fail_codes|) + repeatStr("warn", |warn_codes|)
  ensures o.remediation_ranks == ranksOf(|fail_codes| + |warn_codes|)
  // CANDIDATE S10
  ensures o.fail_count > 0 ==> |o.remediation_codes| > 0
{
  var got := 2 * sumSeq(pc) + sumSeq(wc);
  var mx := 2 * (sumSeq(pc) + sumSeq(wc) + sumSeq(fc));
  var cs := pctOf(got, mx);
  var ds := scoresOf(pc, wc, fc);
  var codes := fail_codes + warn_codes;
  var doms := fail_doms + warn_doms;
  var sevs := repeatStr("fail", |fail_codes|) + repeatStr("warn", |warn_codes|);
  var ranks := ranksOf(|fail_codes| + |warn_codes|);
  o := Out(gradeFor(cs), cs, ds, sumSeq(pc), sumSeq(wc), sumSeq(fc), codes, doms, sevs, ranks);
}

method AssertSpec()
{
  var pc := [7, 5, 4, 4, 3];
  var wc := [0, 1, 0, 0, 0];
  var fc := [0, 0, 0, 0, 0];
  var failCodes: seq<seq<char>> := [];
  var warnCodes: seq<seq<char>> := ["B01"];
  var o := TwinCompute(pc, wc, fc, failCodes, warnCodes, "", "B");
  assert o.composite_score == 98;
  assert o.composite_grade == "A";
  assert o.domain_scores == [100, 92, 100, 100, 100];
  assert o.pass_count == 23;
  assert o.warn_count == 1;
  assert o.fail_count == 0;
  assert o.remediation_codes == ["B01"];
  assert o.remediation_domains == "B";
  assert o.remediation_severities == ["warn"];
  assert o.remediation_ranks == [1];
  ScoringExamples();
}
