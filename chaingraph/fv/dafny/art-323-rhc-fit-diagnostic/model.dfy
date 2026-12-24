// Model of compute(pp) for the art-323 fit diagnostic.
// Twelve answers, three per path. Each raw answer arrives tagged: absent or null,
// or the text JavaScript uses as a property key for it. "yes" scores 4,
// "partial" 2, anything else 0. A key that names a built-in object member would
// make the kernel concatenate text into the score; such input is flagged out of
// domain. Math.round(x) is floor(x + 1/2) over exact reals.

datatype Ans = ANull | AKey(k: seq<char>)

predicate Builtin(k: seq<char>)
{
  k == "constructor" || k == "__defineGetter__" || k == "__defineSetter__" || k == "hasOwnProperty" ||
  k == "__lookupGetter__" || k == "__lookupSetter__" || k == "isPrototypeOf" || k == "propertyIsEnumerable" ||
  k == "toString" || k == "valueOf" || k == "__proto__" || k == "toLocaleString"
}

predicate Outside(a: Ans) { a.AKey? && Builtin(a.k) }

function pts(a: Ans): int
  ensures pts(a) == 0 || pts(a) == 2 || pts(a) == 4
{
  if a == AKey("yes") then 4 else if a == AKey("partial") then 2 else 0
}

function labelOf(i: int): seq<char>
{
  if i == 0 then "Stock-Token Application"
  else if i == 1 then "Collateral / Lending Venue"
  else if i == 2 then "Index / Basket / Compliance Characterization"
  else "Agent-Settlement / Redemption Risk"
}

function {:opaque} roundInt(v: real): int
{
  (v + 0.5).Floor
}

function gradeOf(s: int): seq<char>
{
  if s >= 40 then "A"
  else if s >= 30 then "B"
  else if s >= 20 then "C"
  else if s >= 12 then "D"
  else "F"
}

function pathId(i: int): seq<char>
{
  if i == 0 then "stock_app"
  else if i == 1 then "collateral_venue"
  else if i == 2 then "index_basket"
  else "agent_settlement"
}

function tbRank(i: int): int
{
  if i == 3 then 0
  else if i == 1 then 1
  else if i == 0 then 2
  else 3
}

function chainsOf(i: int): seq<seq<char>>
{
  if i == 0 then ["rhc-multiplier-reconciliation", "rhc-valuation-lint"]
  else if i == 1 then ["rhc-collateral-haircut"]
  else if i == 2 then ["rhc-regime-mapping"]
  else ["rhc-bold-finality-classification", "rhc-ap-redemption-stress"]
}

function {:opaque} scoreAt(i: int, s0: int, s1: int, s2: int, s3: int): int
{
  if i == 0 then s0
  else if i == 1 then s1
  else if i == 2 then s2
  else s3
}

function {:opaque} higher(a: int, b: int, s0: int, s1: int, s2: int, s3: int): bool
{
  scoreAt(a, s0, s1, s2, s3) > scoreAt(b, s0, s1, s2, s3) ||
  (scoreAt(a, s0, s1, s2, s3) == scoreAt(b, s0, s1, s2, s3) && tbRank(a) < tbRank(b))
}

function {:opaque} insertIdx(x: int, xs: seq<int>, s0: int, s1: int, s2: int, s3: int): seq<int>
  decreases |xs|
{
  if |xs| == 0 then [x]
  else if higher(x, xs[0], s0, s1, s2, s3) then [x] + xs
  else [xs[0]] + insertIdx(x, xs[1..], s0, s1, s2, s3)
}

function {:opaque} orderedIdx(s0: int, s1: int, s2: int, s3: int): seq<int>
{
  insertIdx(0, insertIdx(1, insertIdx(2, insertIdx(3, [], s0, s1, s2, s3), s0, s1, s2, s3), s0, s1, s2, s3), s0, s1, s2, s3)
}

function {:opaque} primaryIndexOf(s0: int, s1: int, s2: int, s3: int): int
{
  if |orderedIdx(s0, s1, s2, s3)| == 0 then 0 else orderedIdx(s0, s1, s2, s3)[0]
}

function {:opaque} routedAcc(ord: seq<int>, i: int, s0: int, s1: int, s2: int, s3: int): seq<seq<char>>
  requires 0 <= i <= |ord|
  decreases |ord| - i
{
  if i >= |ord| then []
  else if scoreAt(ord[i], s0, s1, s2, s3) > 0 then chainsOf(ord[i]) + routedAcc(ord, i + 1, s0, s1, s2, s3)
  else routedAcc(ord, i + 1, s0, s1, s2, s3)
}

datatype PathOut = PathOut(id: seq<char>, label_: seq<char>, chains: seq<seq<char>>, score: int, max: int, pct: int)

datatype Out = Out(
  verdict: seq<char>,
  total_score: int,
  total_max: int,
  total_pct: int,
  primary_path: seq<char>,
  routed_workflows: seq<seq<char>>,
  path_results: seq<PathOut>
)

function {:opaque} routed(paths: seq<PathOut>): seq<seq<char>>
  requires |paths| == 4
{
  routedAcc(
    orderedIdx(paths[0].score, paths[1].score, paths[2].score, paths[3].score),
    0,
    paths[0].score, paths[1].score, paths[2].score, paths[3].score
  )
}

lemma FloorMono(x: real, y: real)
  requires x <= y
  ensures x.Floor <= y.Floor
{
}

lemma RoundIntMono(a: real, b: real)
  requires a <= b
  ensures roundInt(a) <= roundInt(b)
{
  reveal roundInt();
  assert a + 0.5 <= b + 0.5;
  FloorMono(a + 0.5, b + 0.5);
}

lemma AnswerBound(q: int)
  requires q == 0 || q == 2 || q == 4
  ensures 0 <= q && q <= 4
{
}

lemma GradeDLower(s: int)
  requires gradeOf(s) == "D"
  ensures 12 <= s && s < 20
{
}

lemma InsertNonEmpty(x: int, xs: seq<int>, s0: int, s1: int, s2: int, s3: int)
  ensures multiset(insertIdx(x, xs, s0, s1, s2, s3)) == multiset(xs) + multiset{x}
  decreases |xs|
{
  reveal insertIdx();
  if |xs| > 0 && !higher(x, xs[0], s0, s1, s2, s3) {
    InsertNonEmpty(x, xs[1..], s0, s1, s2, s3);
    assert xs == [xs[0]] + xs[1..];
  }
}

lemma RoutedAccEmpty(ord: seq<int>, i: int, s0: int, s1: int, s2: int, s3: int)
  requires 0 <= i <= |ord|
  ensures routedAcc(ord, i, s0, s1, s2, s3) == [] <==> forall j | i <= j < |ord| :: scoreAt(ord[j], s0, s1, s2, s3) <= 0
  decreases |ord| - i
{
  reveal routedAcc();
  if i < |ord| {
    RoutedAccEmpty(ord, i + 1, s0, s1, s2, s3);
  }
}

lemma RoutedEmpty(paths: seq<PathOut>)
  requires |paths| == 4
  requires forall i | 0 <= i < 4 :: paths[i].score >= 0
  ensures routed(paths) == [] <==> paths[0].score + paths[1].score + paths[2].score + paths[3].score == 0
{
  var s0, s1, s2, s3 := paths[0].score, paths[1].score, paths[2].score, paths[3].score;
  var l3 := insertIdx(3, [], s0, s1, s2, s3);
  var l2 := insertIdx(2, l3, s0, s1, s2, s3);
  var l1 := insertIdx(1, l2, s0, s1, s2, s3);
  var l0 := insertIdx(0, l1, s0, s1, s2, s3);
  InsertNonEmpty(3, [], s0, s1, s2, s3);
  InsertNonEmpty(2, l3, s0, s1, s2, s3);
  InsertNonEmpty(1, l2, s0, s1, s2, s3);
  InsertNonEmpty(0, l1, s0, s1, s2, s3);
  assert multiset(l0) == multiset{0, 1, 2, 3};
  var ord := orderedIdx(s0, s1, s2, s3);
  reveal orderedIdx();
  assert ord == l0;
  RoutedAccEmpty(ord, 0, s0, s1, s2, s3);
  reveal routed();
  reveal scoreAt();
  forall i | 0 <= i < 4 ensures i in ord { assert i in multiset(ord); }
  forall j | 0 <= j < |ord| ensures 0 <= ord[j] < 4 { assert ord[j] in multiset(ord); }
  if routed(paths) == [] {
    assert forall j | 0 <= j < |ord| :: scoreAt(ord[j], s0, s1, s2, s3) <= 0;
    forall i | 0 <= i < 4 ensures scoreAt(i, s0, s1, s2, s3) <= 0 { var j :| 0 <= j < |ord| && ord[j] == i; }
    assert scoreAt(0, s0, s1, s2, s3) <= 0 && scoreAt(1, s0, s1, s2, s3) <= 0 && scoreAt(2, s0, s1, s2, s3) <= 0 && scoreAt(3, s0, s1, s2, s3) <= 0;
  }
}

method TwinCompute(a1: Ans, a2: Ans, a3: Ans, a4: Ans, a5: Ans, a6: Ans, a7: Ans, a8: Ans, a9: Ans, a10: Ans, a11: Ans, a12: Ans) returns (o: Out)
  ensures |o.path_results| == 4   // SPEC S0
  ensures o.total_score == o.path_results[0].score + o.path_results[1].score + o.path_results[2].score + o.path_results[3].score   // SPEC S1
  ensures 0 <= o.total_score && o.total_score <= 48   // SPEC S2
  ensures o.total_max == 48   // SPEC S3
  ensures o.total_pct == roundInt((o.total_score as real) * 100.0 / 48.0)   // SPEC S4
  ensures o.verdict == gradeOf(o.total_score)   // SPEC S5
  ensures 0 <= o.path_results[0].score && o.path_results[0].score <= 12   // SPEC S6
  ensures 0 <= o.path_results[1].score && o.path_results[1].score <= 12   // SPEC S7
  ensures 0 <= o.path_results[2].score && o.path_results[2].score <= 12   // SPEC S8
  ensures 0 <= o.path_results[3].score && o.path_results[3].score <= 12   // SPEC S9
  ensures o.path_results[0].max == 12   // SPEC S10
  ensures o.path_results[1].max == 12   // SPEC S11
  ensures o.path_results[2].max == 12   // SPEC S12
  ensures o.path_results[3].max == 12   // SPEC S13
  ensures o.path_results[0].pct == roundInt((o.path_results[0].score as real) * 100.0 / 12.0)   // SPEC S14
  ensures o.path_results[1].pct == roundInt((o.path_results[1].score as real) * 100.0 / 12.0)   // SPEC S15
  ensures o.path_results[2].pct == roundInt((o.path_results[2].score as real) * 100.0 / 12.0)   // SPEC S16
  ensures o.path_results[3].pct == roundInt((o.path_results[3].score as real) * 100.0 / 12.0)   // SPEC S17
  ensures o.primary_path == pathId(primaryIndexOf(o.path_results[0].score, o.path_results[1].score, o.path_results[2].score, o.path_results[3].score))   // SPEC S18
  ensures o.routed_workflows == routed(o.path_results)   // SPEC S19
  ensures o.verdict == "D" ==> 12 <= o.total_score && o.total_score < 20   // CANDIDATE S20
  ensures o.path_results[0].score == pts(a1) + pts(a2) + pts(a3)
  ensures o.path_results[1].score == pts(a4) + pts(a5) + pts(a6)
  ensures o.path_results[2].score == pts(a7) + pts(a8) + pts(a9)
  ensures o.path_results[3].score == pts(a10) + pts(a11) + pts(a12)
  ensures (o.total_score == 0) == (o.routed_workflows == [])
{
  var s0 := pts(a1) + pts(a2) + pts(a3);
  var s1 := pts(a4) + pts(a5) + pts(a6);
  var s2 := pts(a7) + pts(a8) + pts(a9);
  var s3 := pts(a10) + pts(a11) + pts(a12);
  var paths := [
    PathOut("stock_app", labelOf(0), chainsOf(0), s0, 12, roundInt((s0 as real) * 100.0 / 12.0)),
    PathOut("collateral_venue", labelOf(1), chainsOf(1), s1, 12, roundInt((s1 as real) * 100.0 / 12.0)),
    PathOut("index_basket", labelOf(2), chainsOf(2), s2, 12, roundInt((s2 as real) * 100.0 / 12.0)),
    PathOut("agent_settlement", labelOf(3), chainsOf(3), s3, 12, roundInt((s3 as real) * 100.0 / 12.0))
  ];
  var total := paths[0].score + paths[1].score + paths[2].score + paths[3].score;
  o := Out(
    gradeOf(total),
    total,
    48,
    roundInt((total as real) * 100.0 / 48.0),
    pathId(primaryIndexOf(paths[0].score, paths[1].score, paths[2].score, paths[3].score)),
    routed(paths),
    paths
  );
  assert |o.path_results| == 4;
  assert 0 <= o.total_score <= 48;
  RoutedEmpty(o.path_results);
  if o.verdict == "D" {
    assert gradeOf(o.total_score) == "D";
    GradeDLower(o.total_score);
  }
}

method TwinComputeFull(a1: Ans, a2: Ans, a3: Ans, a4: Ans, a5: Ans, a6: Ans, a7: Ans, a8: Ans, a9: Ans, a10: Ans, a11: Ans, a12: Ans) returns (o: Out, out_of_domain: bool)
{
  out_of_domain := Outside(a1) || Outside(a2) || Outside(a3) || Outside(a4) || Outside(a5) || Outside(a6) ||
    Outside(a7) || Outside(a8) || Outside(a9) || Outside(a10) || Outside(a11) || Outside(a12);
  o := TwinCompute(a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12);
}

method AssertSpec(a1: Ans, a2: Ans, a3: Ans, a4: Ans, a5: Ans, a6: Ans, a7: Ans, a8: Ans, a9: Ans, a10: Ans, a11: Ans, a12: Ans)
{
  var o := TwinCompute(a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12);
  assert |o.path_results| == 4;
  assert o.total_score == o.path_results[0].score + o.path_results[1].score + o.path_results[2].score + o.path_results[3].score;
  assert 0 <= o.total_score && o.total_score <= 48;
  assert o.total_max == 48;
  assert o.total_pct == roundInt((o.total_score as real) * 100.0 / 48.0);
  assert o.verdict == gradeOf(o.total_score);
  assert 0 <= o.path_results[0].score && o.path_results[0].score <= 12;
  assert 0 <= o.path_results[1].score && o.path_results[1].score <= 12;
  assert 0 <= o.path_results[2].score && o.path_results[2].score <= 12;
  assert 0 <= o.path_results[3].score && o.path_results[3].score <= 12;
  assert o.path_results[0].max == 12;
  assert o.path_results[1].max == 12;
  assert o.path_results[2].max == 12;
  assert o.path_results[3].max == 12;
  assert o.path_results[0].pct == roundInt((o.path_results[0].score as real) * 100.0 / 12.0);
  assert o.path_results[1].pct == roundInt((o.path_results[1].score as real) * 100.0 / 12.0);
  assert o.path_results[2].pct == roundInt((o.path_results[2].score as real) * 100.0 / 12.0);
  assert o.path_results[3].pct == roundInt((o.path_results[3].score as real) * 100.0 / 12.0);
  assert o.primary_path == pathId(primaryIndexOf(o.path_results[0].score, o.path_results[1].score, o.path_results[2].score, o.path_results[3].score));
  assert o.routed_workflows == routed(o.path_results);
  assert o.verdict == "D" ==> 12 <= o.total_score && o.total_score < 20;
  assert o.path_results[0].score == pts(a1) + pts(a2) + pts(a3);
  assert o.path_results[1].score == pts(a4) + pts(a5) + pts(a6);
  assert o.path_results[2].score == pts(a7) + pts(a8) + pts(a9);
  assert o.path_results[3].score == pts(a10) + pts(a11) + pts(a12);
  assert (o.total_score == 0) == (o.routed_workflows == []);
}

lemma GradeAtForty()
  ensures gradeOf(40) == "A" && gradeOf(39) == "B"
{
}

lemma AnswerPoints()
  ensures pts(AKey("yes")) == 4 && pts(AKey("partial")) == 2 && pts(ANull) == 0
{
}
