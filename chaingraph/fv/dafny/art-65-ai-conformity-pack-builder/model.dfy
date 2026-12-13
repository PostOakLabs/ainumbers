// Target: art-65-ai-conformity-pack-builder
// Dafny model. Model of compute(pp)'s scoring and gating decisions over
// exact ints, reals and seq<char>. NO float types anywhere.
// The driver maps the caller's status strings to integer points and resolves
// the presentation strings. Dafny computes the Annex IV, article and overall
// scores, the letter grades, CE readiness and the gap flags.

function sumSeq(s: seq<int>): int
  decreases |s|
{
  if |s| == 0 then 0 else s[0] + sumSeq(s[1..])
}

function roundDiv(n: int, d: int): int
  requires d > 0
{
  (2 * n + d) / (2 * d)
}

function grade(s: real): seq<char>
{
  if s >= 85.0 then "A"
  else if s >= 70.0 then "B"
  else if s >= 55.0 then "C"
  else if s >= 40.0 then "D"
  else "F"
}

function gapsFor(scores: seq<int>): seq<bool>
  decreases |scores|
{
  if |scores| == 0 then [] else (if scores[0] < 4 then [true] else [false]) + gapsFor(scores[1..])
}

datatype Out = Out(
  annex_score: real,
  annex_grade: seq<char>,
  art_score: real,
  art_grade: seq<char>,
  overall: real,
  overall_grade: seq<char>,
  ce_ready: bool,
  gap_flags: seq<bool>,
  annex_scores: seq<int>,
  art_scores: seq<int>,
  doc_count: int,
  route: seq<char>,
  sys_name: seq<char>,
  role: seq<char>,
  use_case: seq<char>
)

lemma ScoringHelpers()
  ensures sumSeq([]) == 0
  ensures sumSeq([4, 2, 0]) == 6
  ensures roundDiv(0, 40) == 0
  ensures roundDiv(40000, 40) == 1000
  ensures grade(100.0) == "A"
  ensures grade(85.0) == "A"
  ensures grade(70.0) == "B"
  ensures grade(55.0) == "C"
  ensures grade(40.0) == "D"
  ensures grade(0.0) == "F"
  ensures gapsFor([4, 2, 0]) == [false, true, true]
{
}

method TwinCompute(
  annex_scores: seq<int>, art_scores: seq<int>, doc_count: int,
  conformity_route: seq<char>, system_name: seq<char>,
  system_role: seq<char>, system_use_case: seq<char>
) returns (o: Out)
  requires |annex_scores| == 10 && |art_scores| == 4
  requires forall i :: 0 <= i < |annex_scores| ==> 0 <= annex_scores[i] <= 4
  requires forall i :: 0 <= i < |art_scores| ==> 0 <= art_scores[i] <= 4
  requires doc_count >= 0
  // SPEC S1
  ensures o.annex_score == (sumSeq(o.annex_scores) as real) * 100.0 / 40.0
  // SPEC S2
  ensures o.annex_grade == grade(o.annex_score)
  // SPEC S3
  ensures o.art_score == (sumSeq(o.art_scores) as real) * 100.0 / 16.0
  // SPEC S4
  ensures o.art_grade == grade(o.art_score)
  // SPEC S5
  ensures o.overall == (roundDiv(550 * sumSeq(o.annex_scores) + 1125 * sumSeq(o.art_scores), 40) as real) / 10.0
  // SPEC S6
  ensures o.overall_grade == grade(o.overall)
  // SPEC S7
  ensures o.ce_ready == (o.annex_score >= 85.0 && o.art_score >= 70.0 && o.doc_count >= 10)
  // SPEC S8
  ensures o.gap_flags == gapsFor(o.annex_scores)
  // SPEC S9
  ensures o.annex_scores == annex_scores
  // SPEC S10
  ensures o.art_scores == art_scores
  // SPEC S11
  ensures o.route == conformity_route
  // SPEC S12
  ensures o.sys_name == system_name
  // SPEC S13
  ensures o.role == system_role
  // SPEC S14
  ensures o.use_case == system_use_case
  // CANDIDATE S15
  ensures o.ce_ready ==> o.doc_count >= 10
{
  var at := sumSeq(annex_scores);
  var bt := sumSeq(art_scores);
  var ascore: real := (at as real) * 100.0 / 40.0;
  var bscore: real := (bt as real) * 100.0 / 16.0;
  var ov: real := (roundDiv(550 * at + 1125 * bt, 40) as real) / 10.0;
  var ready := ascore >= 85.0 && bscore >= 70.0 && doc_count >= 10;
  ScoringHelpers();
  o := Out(ascore, grade(ascore), bscore, grade(bscore), ov, grade(ov), ready,
           gapsFor(annex_scores), annex_scores, art_scores, doc_count,
           conformity_route, system_name, system_role, system_use_case);
}

method AssertSpec(
  annex_scores: seq<int>, art_scores: seq<int>, doc_count: int,
  conformity_route: seq<char>, system_name: seq<char>,
  system_role: seq<char>, system_use_case: seq<char>
)
  requires |annex_scores| == 10 && |art_scores| == 4
  requires forall i :: 0 <= i < |annex_scores| ==> 0 <= annex_scores[i] <= 4
  requires forall i :: 0 <= i < |art_scores| ==> 0 <= art_scores[i] <= 4
  requires doc_count >= 0
{
  var o := TwinCompute(annex_scores, art_scores, doc_count, conformity_route,
                       system_name, system_role, system_use_case);
  assert o.annex_score == (sumSeq(o.annex_scores) as real) * 100.0 / 40.0;
  assert o.annex_grade == grade(o.annex_score);
  assert o.art_score == (sumSeq(o.art_scores) as real) * 100.0 / 16.0;
  assert o.art_grade == grade(o.art_score);
  assert o.overall == (roundDiv(550 * sumSeq(o.annex_scores) + 1125 * sumSeq(o.art_scores), 40) as real) / 10.0;
  assert o.overall_grade == grade(o.overall);
  assert o.ce_ready == (o.annex_score >= 85.0 && o.art_score >= 70.0 && o.doc_count >= 10);
  assert o.gap_flags == gapsFor(o.annex_scores);
  assert o.annex_scores == annex_scores;
  assert o.art_scores == art_scores;
  assert o.route == conformity_route;
  assert o.sys_name == system_name;
  assert o.role == system_role;
  assert o.use_case == system_use_case;
  assert o.ce_ready ==> o.doc_count >= 10;
}
