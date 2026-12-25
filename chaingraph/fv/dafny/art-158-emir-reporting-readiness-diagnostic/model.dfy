// art-158-emir-reporting-readiness-diagnostic — strengthened Dafny model from kernels-origin.
// 5 EMIR reporting dimensions; exact single-line ensures for every output field.

datatype Input = Input(
  iso20022_cutover_done: bool,
  upi_sourcing_configured: bool,
  uti_sharing_sla_met: bool,
  reconciliation_tolerance_set: bool,
  lifecycle_action_controls: bool
)

datatype Output = Output(
  ready: bool,
  grade: string,
  dimensions_passed: int,
  gaps: seq<string>
)

function {:opaque} GradeFor(passed: int): string
  requires 0 <= passed <= 5
  ensures GradeFor(passed) == (if passed == 5 then "A" else if passed == 4 then "B" else if passed == 3 then "C" else if passed == 2 then "D" else if passed == 1 then "E" else "F")
{
  match passed
  case 0 => "F"
  case 1 => "E"
  case 2 => "D"
  case 3 => "C"
  case 4 => "B"
  case 5 => "A"
}

method TwinCompute(inp: Input) returns (o: Output)
  ensures o.gaps == (if !inp.iso20022_cutover_done then ["iso20022_cutover_done"] else []) + (if !inp.upi_sourcing_configured then ["upi_sourcing_configured"] else []) + (if !inp.uti_sharing_sla_met then ["uti_sharing_sla_met"] else []) + (if !inp.reconciliation_tolerance_set then ["reconciliation_tolerance_set"] else []) + (if !inp.lifecycle_action_controls then ["lifecycle_action_controls"] else [])
  ensures o.dimensions_passed == 5 - |o.gaps|
  ensures o.ready == (|o.gaps| == 0)
  ensures o.grade == (if o.dimensions_passed == 5 then "A" else if o.dimensions_passed == 4 then "B" else if o.dimensions_passed == 3 then "C" else if o.dimensions_passed == 2 then "D" else if o.dimensions_passed == 1 then "E" else "F")
{
  var g: seq<string> := [];
  if !inp.iso20022_cutover_done { g := g + ["iso20022_cutover_done"]; }
  var g1 := if !inp.iso20022_cutover_done then ["iso20022_cutover_done"] else [];
  assert g == g1;
  if !inp.upi_sourcing_configured { g := g + ["upi_sourcing_configured"]; }
  var g2 := g1 + (if !inp.upi_sourcing_configured then ["upi_sourcing_configured"] else []);
  assert g == g2;
  if !inp.uti_sharing_sla_met { g := g + ["uti_sharing_sla_met"]; }
  var g3 := g2 + (if !inp.uti_sharing_sla_met then ["uti_sharing_sla_met"] else []);
  assert g == g3;
  if !inp.reconciliation_tolerance_set { g := g + ["reconciliation_tolerance_set"]; }
  var g4 := g3 + (if !inp.reconciliation_tolerance_set then ["reconciliation_tolerance_set"] else []);
  assert g == g4;
  if !inp.lifecycle_action_controls { g := g + ["lifecycle_action_controls"]; }
  var g5 := g4 + (if !inp.lifecycle_action_controls then ["lifecycle_action_controls"] else []);
  assert g == g5;

  var p := 5 - |g|;
  var gr := GradeFor(p);
  var r := |g| == 0;
  o := Output(r, gr, p, g);
}

method TwinComputeFull(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
}

method AssertSpec(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
  assert o.dimensions_passed + |o.gaps| == 5;
  assert o.ready == (o.dimensions_passed == 5);
}

lemma WitnessAllPassed()
  ensures GradeFor(5) == "A" && GradeFor(4) == "B" && GradeFor(3) == "C"
{}

lemma WitnessNonePassed()
  ensures GradeFor(2) == "D" && GradeFor(1) == "E" && GradeFor(0) == "F"
{}

// Restates every proved property of TwinCompute.
method AssertEveryProperty(inp: Input)
{
  var o := TwinCompute(inp);
  assert o.gaps == (if !inp.iso20022_cutover_done then ["iso20022_cutover_done"] else []) + (if !inp.upi_sourcing_configured then ["upi_sourcing_configured"] else []) + (if !inp.uti_sharing_sla_met then ["uti_sharing_sla_met"] else []) + (if !inp.reconciliation_tolerance_set then ["reconciliation_tolerance_set"] else []) + (if !inp.lifecycle_action_controls then ["lifecycle_action_controls"] else []);
  assert o.dimensions_passed == 5 - |o.gaps|;
  assert o.ready == (|o.gaps| == 0);
  assert o.grade == (if o.dimensions_passed == 5 then "A" else if o.dimensions_passed == 4 then "B" else if o.dimensions_passed == 3 then "C" else if o.dimensions_passed == 2 then "D" else if o.dimensions_passed == 1 then "E" else "F");
}
