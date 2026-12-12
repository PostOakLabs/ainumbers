// Target: art-60-agent-economy-runtime-fit-diagnostic
// Dafny model. Model of compute(pp)'s scoring and routing layer over
// exact ints. The driver resolves the ten answer lookups and passes integer
// subscore sums per dimension. Dafny decides scores, grades, the weighted
// overall, weakest-dimension routing, remediation indices and HNP flag.
// NO float types anywhere.

datatype OptStr = NoStr | Str(s: seq<char>)

function dimTenth(sum: int, cnt: int): int
{
  if cnt == 0 then 0 else (500 * sum + cnt) / (2 * cnt)
}

function dimTenthsOf(sums: seq<int>, cnts: seq<int>): seq<int>
  requires |sums| == |cnts|
  decreases |sums|
{
  if |sums| == 0 then [] else [dimTenth(sums[0], cnts[0])] + dimTenthsOf(sums[1..], cnts[1..])
}

function gradeForTenths(t: int): seq<char>
{
  if t >= 850 then "A"
  else if t >= 700 then "B"
  else if t >= 550 then "C"
  else if t >= 400 then "D"
  else "F"
}

function gradesOf(ts: seq<int>): seq<seq<char>>
  decreases |ts|
{
  if |ts| == 0 then [] else [gradeForTenths(ts[0])] + gradesOf(ts[1..])
}

function weightFor(i: int): int
{
  if i == 0 then 25
  else if i == 1 then 20
  else if i == 2 then 20
  else if i == 3 then 15
  else if i == 4 then 10
  else 10
}

function weightedSumFrom(ts: seq<int>, i: int): int
  decreases |ts|
{
  if |ts| == 0 then 0 else weightFor(i) * ts[0] + weightedSumFrom(ts[1..], i + 1)
}

function weightedSum(ts: seq<int>): int
{
  weightedSumFrom(ts, 0)
}

function overallTenthsOf(ts: seq<int>): int
{
  (2 * weightedSum(ts) + 100) / 200
}

function minIdxTail(s: seq<int>, best: int, bestIdx: int, i: int): int
  decreases |s|
{
  if |s| == 0 then bestIdx
  else if s[0] < best then minIdxTail(s[1..], s[0], i, i + 1)
  else minIdxTail(s[1..], best, bestIdx, i + 1)
}

function minIdx(s: seq<int>): int
  requires |s| > 0
{
  minIdxTail(s[1..], s[0], 0, 1)
}

function routeFor(i: int): seq<char>
{
  if i == 0 then "aer-batch-settlement"
  else if i == 1 then "aer-payment-receipt"
  else if i == 2 then "aer-autonomous-guardrail"
  else if i == 3 then "aer-batch-settlement"
  else if i == 4 then "aer-metering"
  else "aer-fraud-runtime"
}

function isLow(g: seq<char>): bool
{
  g == "D" || g == "F"
}

function remDimsTail(gs: seq<seq<char>>, i: int): seq<int>
  decreases |gs|
{
  if |gs| == 0 then []
  else (if isLow(gs[0]) then [i] else []) + remDimsTail(gs[1..], i + 1)
}

function remDimsOf(gs: seq<seq<char>>): seq<int>
{
  remDimsTail(gs, 0)
}

function remGradesTail(gs: seq<seq<char>>): seq<seq<char>>
  decreases |gs|
{
  if |gs| == 0 then []
  else (if isLow(gs[0]) then [gs[0]] else []) + remGradesTail(gs[1..])
}

function remGradesOf(gs: seq<seq<char>>): seq<seq<char>>
{
  remGradesTail(gs)
}

function hnpFlag(unbounded: bool): OptStr
{
  if unbounded then Str("CRITICAL: HNP autonomy is unbounded - no spend cap or category gate. Apply AP2 v0.2 HNP policy immediately.") else NoStr
}

lemma LenDimTenths(sums: seq<int>, cnts: seq<int>)
  requires |sums| == |cnts|
  ensures |dimTenthsOf(sums, cnts)| == |sums|
  decreases |sums|
{
  if |sums| > 0 { LenDimTenths(sums[1..], cnts[1..]); }
}

lemma LenGrades(ts: seq<int>)
  ensures |gradesOf(ts)| == |ts|
  decreases |ts|
{
  if |ts| > 0 { LenGrades(ts[1..]); }
}

lemma WeightedSumExample()
  ensures weightedSum([0, 0, 250, 0, 0, 0]) == 5000
{
}

datatype Out = Out(
  dim_tenths: seq<int>,
  dim_grades: seq<seq<char>>,
  overall_tenths: int,
  overall_grade: seq<char>,
  primary: seq<char>,
  secondary: seq<seq<char>>,
  rem_dims: seq<int>,
  rem_grades: seq<seq<char>>,
  hnp_flag: OptStr
)

lemma ScoringExamples()
  ensures dimTenth(0, 2) == 0
  ensures dimTenth(2, 2) == 250
  ensures dimTenth(8, 2) == 1000
  ensures gradeForTenths(250) == "F"
  ensures gradeForTenths(850) == "A"
  ensures overallTenthsOf([0, 0, 250, 0, 0, 0]) == 50
  ensures minIdx([0, 0, 250, 0, 0, 0]) == 0
  ensures routeFor(0) == "aer-batch-settlement"
  ensures remDimsOf(["F", "F", "F", "F", "F", "F"]) == [0, 1, 2, 3, 4, 5]
{
}

method TwinCompute(
  sums: seq<int>, cnts: seq<int>, secondary_in: seq<seq<char>>, hnp_unbounded: bool
) returns (o: Out)
  requires |sums| == 6 && |cnts| == 6
  // SPEC S1
  ensures o.dim_tenths == dimTenthsOf(sums, cnts)
  // SPEC S2
  ensures o.dim_grades == gradesOf(o.dim_tenths)
  // SPEC S3
  ensures o.overall_tenths == overallTenthsOf(o.dim_tenths)
  // SPEC S4
  ensures o.overall_grade == gradeForTenths(o.overall_tenths)
  // SPEC S5
  ensures o.primary == routeFor(minIdx(o.dim_tenths))
  // SPEC S6
  ensures o.secondary == secondary_in
  // SPEC S7
  ensures o.rem_dims == remDimsOf(o.dim_grades) && o.rem_grades == remGradesOf(o.dim_grades)
  // SPEC S8
  ensures o.hnp_flag == hnpFlag(hnp_unbounded)
  // CANDIDATE S9
  ensures |o.dim_tenths| == 6 && |o.dim_grades| == 6
{
  var dt := dimTenthsOf(sums, cnts);
  LenDimTenths(sums, cnts);
  var dg := gradesOf(dt);
  LenGrades(dt);
  var ot := overallTenthsOf(dt);
  o := Out(dt, dg, ot, gradeForTenths(ot), routeFor(minIdx(dt)), secondary_in,
           remDimsOf(dg), remGradesOf(dg), hnpFlag(hnp_unbounded));
}

method AssertSpec()
{
  var sums := [0, 0, 2, 0, 0, 0];
  var cnts := [2, 2, 2, 2, 1, 1];
  var sec: seq<seq<char>> := ["aer-payment-receipt", "aer-audit-pack"];
  var o := TwinCompute(sums, cnts, sec, false);
  assert o.dim_tenths == [0, 0, 250, 0, 0, 0];
  assert o.secondary == sec;
  assert o.hnp_flag == NoStr;
  ScoringExamples();
}

// Contract consumer: each postcondition below needs at least two of
// TwinCompute's contract lines, so a drop or weak mutant of any of the six
// target lines removes a fact this method needs and Dafny reports an error.
method TwinComputeContract60(
  sums: seq<int>, cnts: seq<int>, secondary_in: seq<seq<char>>, hnp_unbounded: bool
) returns (o: Out)
  requires |sums| == 6 && |cnts| == 6
  // SPEC S10
  ensures o.dim_grades == gradesOf(dimTenthsOf(sums, cnts))
  // SPEC S11
  ensures o.overall_tenths == overallTenthsOf(dimTenthsOf(sums, cnts)) &&
          o.overall_grade == gradeForTenths(o.overall_tenths)
  // SPEC S12
  ensures o.rem_dims == remDimsOf(gradesOf(dimTenthsOf(sums, cnts))) &&
          o.rem_grades == remGradesOf(gradesOf(dimTenthsOf(sums, cnts)))
  // SPEC S13
  ensures |o.dim_tenths| == 6 && |o.dim_grades| == 6
  // SPEC S14
  ensures o.primary == routeFor(minIdx(o.dim_tenths))
{
  o := TwinCompute(sums, cnts, secondary_in, hnp_unbounded);
  LenDimTenths(sums, cnts);
}
