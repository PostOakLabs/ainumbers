// art-142-nis2-art21-gap-checker — strengthened Dafny model from kernels-origin.
// Evaluates NIS2 Art. 21(2)(a)-(j): 10 measures scored 0..3, max 30,
// rounded compliance_score %, grade thresholds 90/75/60/40, critical_gaps, remediation_priority.

datatype MeasureInput = MeasureInput(
  measure_id: string,
  implemented: bool,
  documented: bool,
  tested: bool
)

datatype MeasureSummary = MeasureSummary(
  measure_id: string,
  maturity: int
)

datatype Output = Output(
  compliance_score: int,
  overall_grade: string,
  measures_summary: seq<MeasureSummary>,
  critical_gaps: seq<string>,
  remediation_priority: seq<string>
)

const MEASURE_IDS: seq<string> := ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j"]

function {:opaque} MaturityFor(implemented: bool, documented: bool, tested: bool): int
  ensures MaturityFor(implemented, documented, tested) == (if implemented && tested then 3 else if implemented then 2 else if documented then 1 else 0)
{
  if implemented && tested then 3
  else if implemented then 2
  else if documented then 1
  else 0
}

function {:opaque} RoundScore(totalScore: int): int
  requires 0 <= totalScore <= 30
  ensures RoundScore(totalScore) == (totalScore * 20 + 3) / 6
{
  (totalScore * 20 + 3) / 6
}

function {:opaque} GradeFor(score: int): string
  ensures GradeFor(score) == (if score >= 90 then "A" else if score >= 75 then "B" else if score >= 60 then "C" else if score >= 40 then "D" else "F")
{
  if score >= 90 then "A"
  else if score >= 75 then "B"
  else if score >= 60 then "C"
  else if score >= 40 then "D"
  else "F"
}

function SumMaturities(xs: seq<MeasureSummary>): int
{
  if |xs| == 0 then 0 else xs[|xs| - 1].maturity + SumMaturities(xs[..|xs| - 1])
}

function FilterByMat(xs: seq<MeasureSummary>, target: int): seq<string>
{
  if |xs| == 0 then []
  else FilterByMat(xs[..|xs| - 1], target) + (if xs[|xs| - 1].maturity == target then [xs[|xs| - 1].measure_id] else [])
}

function FindMeasure(items: seq<MeasureInput>, id: string): MeasureInput
{
  if |items| == 0 then MeasureInput(id, false, false, false)
  else if items[0].measure_id == id then items[0]
  else FindMeasure(items[1..], id)
}

method TwinCompute(items: seq<MeasureInput>) returns (o: Output)
  ensures |o.measures_summary| == 10
  ensures forall i :: 0 <= i < 10 ==> (var m := FindMeasure(items, MEASURE_IDS[i]); o.measures_summary[i] == MeasureSummary(MEASURE_IDS[i], if m.implemented && m.tested then 3 else if m.implemented then 2 else if m.documented then 1 else 0))
  ensures o.compliance_score == (SumMaturities(o.measures_summary) * 20 + 3) / 6
  ensures o.overall_grade == (if o.compliance_score >= 90 then "A" else if o.compliance_score >= 75 then "B" else if o.compliance_score >= 60 then "C" else if o.compliance_score >= 40 then "D" else "F")
  ensures o.critical_gaps == FilterByMat(o.measures_summary, 0)
  ensures o.remediation_priority == FilterByMat(o.measures_summary, 0) + FilterByMat(o.measures_summary, 1)
{
  var summary: seq<MeasureSummary> := [];
  var crit: seq<string> := [];
  var mat0: seq<string> := [];
  var mat1: seq<string> := [];
  var total: int := 0;

  var i := 0;
  while i < 10
    invariant 0 <= i <= 10
    invariant |summary| == i
    invariant 0 <= total <= 3 * i
    invariant total == SumMaturities(summary)
    invariant forall k :: 0 <= k < i ==> (var m := FindMeasure(items, MEASURE_IDS[k]); summary[k] == MeasureSummary(MEASURE_IDS[k], if m.implemented && m.tested then 3 else if m.implemented then 2 else if m.documented then 1 else 0))
    invariant crit == FilterByMat(summary, 0)
    invariant mat0 == FilterByMat(summary, 0)
    invariant mat1 == FilterByMat(summary, 1)
  {
    var m := FindMeasure(items, MEASURE_IDS[i]);
    var mat := MaturityFor(m.implemented, m.documented, m.tested);
    var entry := MeasureSummary(MEASURE_IDS[i], mat);
    var oldSum := summary;
    summary := summary + [entry];
    assert summary[..i] == oldSum;
    total := total + mat;
    if mat == 0 {
      crit := crit + [MEASURE_IDS[i]];
      mat0 := mat0 + [MEASURE_IDS[i]];
    } else if mat == 1 {
      mat1 := mat1 + [MEASURE_IDS[i]];
    }
    i := i + 1;
  }

  var score := RoundScore(total);
  var grade := GradeFor(score);
  var prio := mat0 + mat1;
  o := Output(score, grade, summary, crit, prio);
}

method TwinComputeFull(items: seq<MeasureInput>) returns (o: Output)
{
  o := TwinCompute(items);
}

method AssertSpec(items: seq<MeasureInput>) returns (o: Output)
{
  o := TwinCompute(items);
  assert |o.measures_summary| == 10;
  assert o.overall_grade == GradeFor(o.compliance_score);
}

lemma WitnessMaturityLevels()
  ensures MaturityFor(true, false, true) == 3
  ensures MaturityFor(true, true, false) == 2
  ensures MaturityFor(false, true, true) == 1
  ensures MaturityFor(false, false, true) == 0
{}

lemma WitnessScoreRounding()
  ensures RoundScore(30) == 100 && GradeFor(100) == "A"
  ensures RoundScore(18) == 60 && GradeFor(60) == "C"
  ensures RoundScore(11) == 37 && GradeFor(37) == "F"
{}

// Restates every proved property of TwinCompute.
method AssertEveryProperty(items: seq<MeasureInput>)
{
  var o := TwinCompute(items);
  assert |o.measures_summary| == 10;
  assert forall i :: 0 <= i < 10 ==> (var m := FindMeasure(items, MEASURE_IDS[i]); o.measures_summary[i] == MeasureSummary(MEASURE_IDS[i], if m.implemented && m.tested then 3 else if m.implemented then 2 else if m.documented then 1 else 0));
  assert o.compliance_score == (SumMaturities(o.measures_summary) * 20 + 3) / 6;
  assert o.overall_grade == (if o.compliance_score >= 90 then "A" else if o.compliance_score >= 75 then "B" else if o.compliance_score >= 60 then "C" else if o.compliance_score >= 40 then "D" else "F");
  assert o.critical_gaps == FilterByMat(o.measures_summary, 0);
  assert o.remediation_priority == FilterByMat(o.measures_summary, 0) + FilterByMat(o.measures_summary, 1);
}
