// Target: art-42-arc-fit-diagnostic
// Machine-checked model over exact rationals.
// All stated properties are discharged by mechanical proof.
//
// Model of compute(pp) over exact rationals. Dafny `real` IS the rationals; all
// counts are `int`. NO float types. The 12 answer strings are post-classified
// by the twin driver to ints {yes:4, partial:2, no:0}, missing/unknown -> 0;
// TwinCompute receives the classified seq<int>, never a string.
// Dimension index order is kernel dim_results order: 0=cpn, 1=stablefx,
// 2=dvp, 3=commerce. TIE_BREAK rank: cpn=0, stablefx=1, commerce=2, dvp=3.
// Verdict codes: 0=F, 1=D, 2=C, 3=B, 4=A (driver maps to letters).
// pct is exact-real round-half-up floor(score*100/max + 1/2), marked opaque so
// the rounding pins are load-bearing. No money or rate arithmetic exists in
// this kernel; the decision table (grade, primary dim, CCTP branch) is proved.
// The stated properties are proved below.

function {:opaque} pctOf(score: int, max: int): real
  requires max != 0
{
  ((((score as real) * 100.0) / (max as real) + 0.5).Floor) as real
}

function tieRank(d: int): int
{
  if d == 0 then 0 else if d == 1 then 1 else if d == 2 then 3 else 2
}

function gradeOf(t: int): int
{
  if t >= 40 then 4
  else if t >= 32 then 3
  else if t >= 24 then 2
  else if t >= 12 then 1
  else 0
}

function dimScore(scores: seq<int>, d: int): int
  requires |scores| == 12
  requires 0 <= d < 4
{
  scores[3 * d] + scores[3 * d + 1] + scores[3 * d + 2]
}

function totalOf(scores: seq<int>): int
  requires |scores| == 12
{
  dimScore(scores, 0) + dimScore(scores, 1) + dimScore(scores, 2) + dimScore(scores, 3)
}

function positiveDim(d: int, scores: seq<int>): int
  requires |scores| == 12
  requires 0 <= d < 4
{
  if dimScore(scores, d) > 0 then 1 else 0
}

function positiveDims(scores: seq<int>): int
  requires |scores| == 12
{
  positiveDim(0, scores) + positiveDim(1, scores) + positiveDim(2, scores) + positiveDim(3, scores)
}

function primaryDim(scores: seq<int>): int
  requires |scores| == 12
{
  if (dimScore(scores, 0) >= dimScore(scores, 1) &&
      dimScore(scores, 0) >= dimScore(scores, 2) &&
      dimScore(scores, 0) >= dimScore(scores, 3)) then 0
  else if (dimScore(scores, 1) > dimScore(scores, 0) &&
           dimScore(scores, 1) >= dimScore(scores, 2) &&
           dimScore(scores, 1) >= dimScore(scores, 3)) then 1
  else if (dimScore(scores, 3) > dimScore(scores, 0) &&
           dimScore(scores, 3) > dimScore(scores, 1) &&
           dimScore(scores, 3) >= dimScore(scores, 2)) then 3
  else 2
}

datatype Out = Out(
  verdict: int,
  total_score: int,
  total_pct: real,
  primary_dim: int,
  primary_chain: int,
  cctp_branch: bool,
  dim0_score: int,
  dim1_score: int,
  dim2_score: int,
  dim3_score: int,
  dim0_pct: real,
  dim1_pct: real,
  dim2_pct: real,
  dim3_pct: real
)

lemma DimScoreBounds(scores: seq<int>, d: int)
  requires |scores| == 12
  requires 0 <= d < 4
  requires forall i :: 0 <= i < 12 ==> (scores[i] == 0 || scores[i] == 2 || scores[i] == 4)
  ensures 0 <= dimScore(scores, d) <= 12
{
  assert 0 <= 3 * d && 3 * d + 2 < 12;
  assert scores[3 * d] == 0 || scores[3 * d] == 2 || scores[3 * d] == 4;
  assert scores[3 * d + 1] == 0 || scores[3 * d + 1] == 2 || scores[3 * d + 1] == 4;
  assert scores[3 * d + 2] == 0 || scores[3 * d + 2] == 2 || scores[3 * d + 2] == 4;
}

lemma TotalScoreBounds(scores: seq<int>)
  requires |scores| == 12
  requires forall i :: 0 <= i < 12 ==> (scores[i] == 0 || scores[i] == 2 || scores[i] == 4)
  ensures 0 <= totalOf(scores) <= 48
{
  DimScoreBounds(scores, 0);
  DimScoreBounds(scores, 1);
  DimScoreBounds(scores, 2);
  DimScoreBounds(scores, 3);
}

lemma GradeTable(t: int)
  requires 0 <= t <= 48
  ensures (gradeOf(t) == 4) <==> (t >= 40)
  ensures (gradeOf(t) == 3) <==> (t >= 32 && t < 40)
  ensures (gradeOf(t) == 2) <==> (t >= 24 && t < 32)
  ensures (gradeOf(t) == 1) <==> (t >= 12 && t < 24)
  ensures (gradeOf(t) == 0) <==> (t < 12)
  ensures 0 <= gradeOf(t) <= 4
{
  if t >= 40 {
  } else if t >= 32 {
  } else if t >= 24 {
  } else if t >= 12 {
  } else {
  }
}

lemma PrimaryDimProperties(scores: seq<int>)
  requires |scores| == 12
  ensures forall d :: 0 <= d < 4 ==> dimScore(scores, primaryDim(scores)) >= dimScore(scores, d)
  ensures forall d :: 0 <= d < 4 && dimScore(scores, d) == dimScore(scores, primaryDim(scores)) ==> tieRank(primaryDim(scores)) <= tieRank(d)
{
  if (dimScore(scores, 0) >= dimScore(scores, 1) &&
      dimScore(scores, 0) >= dimScore(scores, 2) &&
      dimScore(scores, 0) >= dimScore(scores, 3)) {
    assert primaryDim(scores) == 0;
    assert tieRank(0) == 0;
  } else if (dimScore(scores, 1) > dimScore(scores, 0) &&
             dimScore(scores, 1) >= dimScore(scores, 2) &&
             dimScore(scores, 1) >= dimScore(scores, 3)) {
    assert primaryDim(scores) == 1;
    assert dimScore(scores, 0) < dimScore(scores, 1);
    assert tieRank(1) == 1;
    assert tieRank(0) == 0;
  } else if (dimScore(scores, 3) > dimScore(scores, 0) &&
             dimScore(scores, 3) > dimScore(scores, 1) &&
             dimScore(scores, 3) >= dimScore(scores, 2)) {
    assert primaryDim(scores) == 3;
    assert tieRank(3) == 2;
    assert tieRank(2) == 3;
  } else {
    assert primaryDim(scores) == 2;
    assert dimScore(scores, 2) > dimScore(scores, 0);
    assert dimScore(scores, 2) > dimScore(scores, 1);
    assert dimScore(scores, 2) > dimScore(scores, 3);
    assert tieRank(2) == 3;
  }
}

lemma CctpPairwise(scores: seq<int>)
  requires |scores| == 12
  ensures (positiveDims(scores) >= 2) <==>
          ((dimScore(scores, 0) > 0 && dimScore(scores, 1) > 0) ||
           (dimScore(scores, 0) > 0 && dimScore(scores, 2) > 0) ||
           (dimScore(scores, 0) > 0 && dimScore(scores, 3) > 0) ||
           (dimScore(scores, 1) > 0 && dimScore(scores, 2) > 0) ||
           (dimScore(scores, 1) > 0 && dimScore(scores, 3) > 0) ||
           (dimScore(scores, 2) > 0 && dimScore(scores, 3) > 0))
{
  if dimScore(scores, 0) > 0 {
    if dimScore(scores, 1) > 0 {
    } else if dimScore(scores, 2) > 0 {
    } else if dimScore(scores, 3) > 0 {
    } else {
    }
  } else {
    if dimScore(scores, 1) > 0 {
      if dimScore(scores, 2) > 0 {
      } else if dimScore(scores, 3) > 0 {
      } else {
      }
    } else {
      if dimScore(scores, 2) > 0 && dimScore(scores, 3) > 0 {
      } else {
      }
    }
  }
}

method TwinCompute(scores: seq<int>) returns (o: Out)
  requires |scores| == 12
  requires forall i :: 0 <= i < 12 ==> (scores[i] == 0 || scores[i] == 2 || scores[i] == 4)
  // SPEC S1
  ensures o.dim0_score == scores[0] + scores[1] + scores[2]
  // SPEC S2
  ensures o.dim1_score == scores[3] + scores[4] + scores[5]
  // SPEC S3
  ensures o.dim2_score == scores[6] + scores[7] + scores[8]
  // SPEC S4
  ensures o.dim3_score == scores[9] + scores[10] + scores[11]
  // SPEC S5
  ensures o.total_score == o.dim0_score + o.dim1_score + o.dim2_score + o.dim3_score
  // SPEC S6
  ensures 0 <= o.dim0_score && o.dim0_score <= 12
  // SPEC S7
  ensures 0 <= o.dim1_score && o.dim1_score <= 12
  // SPEC S8
  ensures 0 <= o.dim2_score && o.dim2_score <= 12
  // SPEC S9
  ensures 0 <= o.dim3_score && o.dim3_score <= 12
  // SPEC S10
  ensures 0 <= o.total_score && o.total_score <= 48
  // SPEC S11
  ensures o.verdict == gradeOf(o.total_score)
  // SPEC S12
  ensures (o.verdict == 4) <==> (o.total_score >= 40)
  // SPEC S13
  ensures (o.verdict == 3) <==> (o.total_score >= 32 && o.total_score < 40)
  // SPEC S14
  ensures (o.verdict == 2) <==> (o.total_score >= 24 && o.total_score < 32)
  // SPEC S15
  ensures (o.verdict == 1) <==> (o.total_score >= 12 && o.total_score < 24)
  // SPEC S16
  ensures (o.verdict == 0) <==> (o.total_score < 12)
  // SPEC S17
  ensures o.dim0_pct == pctOf(o.dim0_score, 12)
  // SPEC S18
  ensures o.dim1_pct == pctOf(o.dim1_score, 12)
  // SPEC S19
  ensures o.dim2_pct == pctOf(o.dim2_score, 12)
  // SPEC S20
  ensures o.dim3_pct == pctOf(o.dim3_score, 12)
  // SPEC S21
  ensures o.total_pct == pctOf(o.total_score, 48)
  // SPEC S22
  ensures o.primary_dim == primaryDim(scores)
  // SPEC S23
  ensures dimScore(scores, o.primary_dim) >= o.dim0_score && dimScore(scores, o.primary_dim) >= o.dim1_score && dimScore(scores, o.primary_dim) >= o.dim2_score && dimScore(scores, o.primary_dim) >= o.dim3_score
  // SPEC S24
  ensures forall d :: 0 <= d < 4 && dimScore(scores, d) == dimScore(scores, o.primary_dim) ==> tieRank(o.primary_dim) <= tieRank(d)
  // SPEC S25
  ensures o.primary_chain == o.primary_dim
  // SPEC S26
  ensures o.cctp_branch == (positiveDims(scores) >= 2)
  // SPEC S27
  ensures o.cctp_branch <==> ((o.dim0_score > 0 && o.dim1_score > 0) || (o.dim0_score > 0 && o.dim2_score > 0) || (o.dim0_score > 0 && o.dim3_score > 0) || (o.dim1_score > 0 && o.dim2_score > 0) || (o.dim1_score > 0 && o.dim3_score > 0) || (o.dim2_score > 0 && o.dim3_score > 0))
  // Additional proven property
  ensures 0 <= o.verdict && o.verdict <= 4
{
  var a := dimScore(scores, 0);
  var b := dimScore(scores, 1);
  var c := dimScore(scores, 2);
  var e := dimScore(scores, 3);
  var tot := a + b + c + e;
  var p := primaryDim(scores);
  var cc := positiveDims(scores) >= 2;

  DimScoreBounds(scores, 0);
  DimScoreBounds(scores, 1);
  DimScoreBounds(scores, 2);
  DimScoreBounds(scores, 3);
  TotalScoreBounds(scores);
  GradeTable(tot);
  PrimaryDimProperties(scores);
  CctpPairwise(scores);

  o := Out(gradeOf(tot), tot, pctOf(tot, 48), p, p, cc,
           a, b, c, e,
           pctOf(a, 12), pctOf(b, 12), pctOf(c, 12), pctOf(e, 12));
}

// Spec-consumer: makes TwinCompute's postconditions load-bearing for the
// verify-only mutation gate. Each assert is a reconciled spec clause; dropping
// or weakening any ensures makes this method fail to verify.
method TwinPostconditionConsumer(scores: seq<int>)
  requires |scores| == 12
  requires forall i :: 0 <= i < 12 ==> (scores[i] == 0 || scores[i] == 2 || scores[i] == 4)
{
  var o := TwinCompute(scores);
  assert o.dim0_score == scores[0] + scores[1] + scores[2];
  assert o.dim1_score == scores[3] + scores[4] + scores[5];
  assert o.dim2_score == scores[6] + scores[7] + scores[8];
  assert o.dim3_score == scores[9] + scores[10] + scores[11];
  assert o.total_score == o.dim0_score + o.dim1_score + o.dim2_score + o.dim3_score;
  assert 0 <= o.dim0_score && o.dim0_score <= 12;
  assert 0 <= o.dim1_score && o.dim1_score <= 12;
  assert 0 <= o.dim2_score && o.dim2_score <= 12;
  assert 0 <= o.dim3_score && o.dim3_score <= 12;
  assert 0 <= o.total_score && o.total_score <= 48;
  assert o.verdict == gradeOf(o.total_score);
  assert (o.verdict == 4) <==> (o.total_score >= 40);
  assert (o.verdict == 3) <==> (o.total_score >= 32 && o.total_score < 40);
  assert (o.verdict == 2) <==> (o.total_score >= 24 && o.total_score < 32);
  assert (o.verdict == 1) <==> (o.total_score >= 12 && o.total_score < 24);
  assert (o.verdict == 0) <==> (o.total_score < 12);
  assert o.dim0_pct == pctOf(o.dim0_score, 12);
  assert o.dim1_pct == pctOf(o.dim1_score, 12);
  assert o.dim2_pct == pctOf(o.dim2_score, 12);
  assert o.dim3_pct == pctOf(o.dim3_score, 12);
  assert o.total_pct == pctOf(o.total_score, 48);
  assert o.primary_dim == primaryDim(scores);
  assert dimScore(scores, o.primary_dim) >= o.dim0_score && dimScore(scores, o.primary_dim) >= o.dim1_score && dimScore(scores, o.primary_dim) >= o.dim2_score && dimScore(scores, o.primary_dim) >= o.dim3_score;
  assert forall d :: 0 <= d < 4 && dimScore(scores, d) == dimScore(scores, o.primary_dim) ==> tieRank(o.primary_dim) <= tieRank(d);
  assert o.primary_chain == o.primary_dim;
  assert o.cctp_branch == (positiveDims(scores) >= 2);
  assert o.cctp_branch <==> ((o.dim0_score > 0 && o.dim1_score > 0) || (o.dim0_score > 0 && o.dim2_score > 0) || (o.dim0_score > 0 && o.dim3_score > 0) || (o.dim1_score > 0 && o.dim2_score > 0) || (o.dim1_score > 0 && o.dim3_score > 0) || (o.dim2_score > 0 && o.dim3_score > 0));
  assert 0 <= o.verdict && o.verdict <= 4;
}
