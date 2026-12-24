// Specification of the tool's returned readiness payload.
// Six entity slots are tagged by the driver as True, False, Str, Num, Other
// or Absent; the tool applies the kernel's strict === true test and the
// missing-entity default. Counts are ints, text is seq<char>, no floats.
// Only output_payload is represented; the compliance flag list is outside it.

datatype Slot = True | False | Str(s: seq<char>) | Num(n: int) | Other | Absent

datatype Frameworks = Frameworks(iso_42001: bool, nist_rmf: bool, eu_ai_act: bool)

datatype Out = Out(
  readiness_grade: string,
  readiness_score: int,
  fully_ready: bool,
  dimensions_met: int,
  dimensions_total: int,
  gaps: seq<string>,
  frameworks_addressed: Frameworks
)

function Met(a: bool, i: bool, n: bool, gp: bool, mo: bool, rc: bool): int {
  (if a then 1 else 0) + (if i then 1 else 0) + (if n then 1 else 0)
  + (if gp then 1 else 0) + (if mo then 1 else 0) + (if rc then 1 else 0)
}

function Gaps(a: bool, i: bool, n: bool, gp: bool, mo: bool, rc: bool): seq<string> {
  (if a then [] else ["aims_documented"])
  + (if i then [] else ["impact_assessed"])
  + (if n then [] else ["nist_rmf_mapped"])
  + (if gp then [] else ["gpai_obligations_checked"])
  + (if mo then [] else ["monitoring_plan_active"])
  + (if rc then [] else ["review_cycle_defined"])
}

lemma GapsLength(a: bool, i: bool, n: bool, gp: bool, mo: bool, rc: bool)
  requires a || i || n || gp || mo || rc
  ensures |Gaps(a, i, n, gp, mo, rc)| == 6 - Met(a, i, n, gp, mo, rc)
{
}

lemma MetBounds(a: bool, i: bool, n: bool, gp: bool, mo: bool, rc: bool)
  requires a || i || n || gp || mo || rc
  ensures 0 <= Met(a, i, n, gp, mo, rc) && Met(a, i, n, gp, mo, rc) <= 6
{
}

method TwinCompute(
  s0: Slot,
  s1: Slot,
  s2: Slot,
  s3: Slot,
  s4: Slot,
  s5: Slot
) returns (o: Out)
  ensures o.gaps == (if s0 == True then [] else ["aims_documented"]) + (if s1 == True then [] else ["impact_assessed"]) + (if s2 == True then [] else ["nist_rmf_mapped"]) + (if s3 == True then [] else ["gpai_obligations_checked"]) + (if s4 == True then [] else ["monitoring_plan_active"]) + (if s5 == True then [] else ["review_cycle_defined"])
  ensures o.readiness_grade == (if (if s0 == True then 1 else 0) + (if s1 == True then 1 else 0) + (if s2 == True then 1 else 0) + (if s3 == True then 1 else 0) + (if s4 == True then 1 else 0) + (if s5 == True then 1 else 0) == 0 then "F" else (if (if s0 == True then 1 else 0) + (if s1 == True then 1 else 0) + (if s2 == True then 1 else 0) + (if s3 == True then 1 else 0) + (if s4 == True then 1 else 0) + (if s5 == True then 1 else 0) == 1 then "F" else (if (if s0 == True then 1 else 0) + (if s1 == True then 1 else 0) + (if s2 == True then 1 else 0) + (if s3 == True then 1 else 0) + (if s4 == True then 1 else 0) + (if s5 == True then 1 else 0) == 2 then "E" else (if (if s0 == True then 1 else 0) + (if s1 == True then 1 else 0) + (if s2 == True then 1 else 0) + (if s3 == True then 1 else 0) + (if s4 == True then 1 else 0) + (if s5 == True then 1 else 0) == 3 then "D" else (if (if s0 == True then 1 else 0) + (if s1 == True then 1 else 0) + (if s2 == True then 1 else 0) + (if s3 == True then 1 else 0) + (if s4 == True then 1 else 0) + (if s5 == True then 1 else 0) == 4 then "C" else (if (if s0 == True then 1 else 0) + (if s1 == True then 1 else 0) + (if s2 == True then 1 else 0) + (if s3 == True then 1 else 0) + (if s4 == True then 1 else 0) + (if s5 == True then 1 else 0) == 5 then "B" else "A"))))))
  ensures o.readiness_score == (if (if s0 == True then 1 else 0) + (if s1 == True then 1 else 0) + (if s2 == True then 1 else 0) + (if s3 == True then 1 else 0) + (if s4 == True then 1 else 0) + (if s5 == True then 1 else 0) == 0 then 0 else (if (if s0 == True then 1 else 0) + (if s1 == True then 1 else 0) + (if s2 == True then 1 else 0) + (if s3 == True then 1 else 0) + (if s4 == True then 1 else 0) + (if s5 == True then 1 else 0) == 1 then 17 else (if (if s0 == True then 1 else 0) + (if s1 == True then 1 else 0) + (if s2 == True then 1 else 0) + (if s3 == True then 1 else 0) + (if s4 == True then 1 else 0) + (if s5 == True then 1 else 0) == 2 then 33 else (if (if s0 == True then 1 else 0) + (if s1 == True then 1 else 0) + (if s2 == True then 1 else 0) + (if s3 == True then 1 else 0) + (if s4 == True then 1 else 0) + (if s5 == True then 1 else 0) == 3 then 50 else (if (if s0 == True then 1 else 0) + (if s1 == True then 1 else 0) + (if s2 == True then 1 else 0) + (if s3 == True then 1 else 0) + (if s4 == True then 1 else 0) + (if s5 == True then 1 else 0) == 4 then 67 else (if (if s0 == True then 1 else 0) + (if s1 == True then 1 else 0) + (if s2 == True then 1 else 0) + (if s3 == True then 1 else 0) + (if s4 == True then 1 else 0) + (if s5 == True then 1 else 0) == 5 then 83 else 100))))))
  ensures o.fully_ready == ((if s0 == True then 1 else 0) + (if s1 == True then 1 else 0) + (if s2 == True then 1 else 0) + (if s3 == True then 1 else 0) + (if s4 == True then 1 else 0) + (if s5 == True then 1 else 0) == 6)
  ensures o.dimensions_total == 6
  ensures o.frameworks_addressed.iso_42001 == ((s0 == True) && (s1 == True))
  ensures o.frameworks_addressed.nist_rmf == (s2 == True)
  ensures o.frameworks_addressed.eu_ai_act == (s3 == True)
  ensures o.dimensions_met == 6 - |o.gaps|
{
  var a := s0 == True;
  var i := s1 == True;
  var n := s2 == True;
  var gp := s3 == True;
  var mo := s4 == True;
  var rc := s5 == True;
  var met := Met(a, i, n, gp, mo, rc);
  var gaps := Gaps(a, i, n, gp, mo, rc);
  var grade := "F";
  if met == 2 { grade := "E"; }
  else if met == 3 { grade := "D"; }
  else if met == 4 { grade := "C"; }
  else if met == 5 { grade := "B"; }
  else if met == 6 { grade := "A"; }
  var score := 0;
  if met == 1 { score := 17; }
  else if met == 2 { score := 33; }
  else if met == 3 { score := 50; }
  else if met == 4 { score := 67; }
  else if met == 5 { score := 83; }
  else if met == 6 { score := 100; }
  o := Out(grade, score, met == 6, met, 6, gaps, Frameworks(a && i, n, gp));
}

method TwinComputeFull(
  s0: Slot,
  s1: Slot,
  s2: Slot,
  s3: Slot,
  s4: Slot,
  s5: Slot
) returns (o: Out)
{
  o := TwinCompute(s0, s1, s2, s3, s4, s5);
}

method AssertSpec(
  s0: Slot,
  s1: Slot,
  s2: Slot,
  s3: Slot,
  s4: Slot,
  s5: Slot
)
{
  var o := TwinCompute(s0, s1, s2, s3, s4, s5);
  assert o.gaps == (if s0 == True then [] else ["aims_documented"]) + (if s1 == True then [] else ["impact_assessed"]) + (if s2 == True then [] else ["nist_rmf_mapped"]) + (if s3 == True then [] else ["gpai_obligations_checked"]) + (if s4 == True then [] else ["monitoring_plan_active"]) + (if s5 == True then [] else ["review_cycle_defined"]);
  assert o.readiness_grade == (if (if s0 == True then 1 else 0) + (if s1 == True then 1 else 0) + (if s2 == True then 1 else 0) + (if s3 == True then 1 else 0) + (if s4 == True then 1 else 0) + (if s5 == True then 1 else 0) == 0 then "F" else (if (if s0 == True then 1 else 0) + (if s1 == True then 1 else 0) + (if s2 == True then 1 else 0) + (if s3 == True then 1 else 0) + (if s4 == True then 1 else 0) + (if s5 == True then 1 else 0) == 1 then "F" else (if (if s0 == True then 1 else 0) + (if s1 == True then 1 else 0) + (if s2 == True then 1 else 0) + (if s3 == True then 1 else 0) + (if s4 == True then 1 else 0) + (if s5 == True then 1 else 0) == 2 then "E" else (if (if s0 == True then 1 else 0) + (if s1 == True then 1 else 0) + (if s2 == True then 1 else 0) + (if s3 == True then 1 else 0) + (if s4 == True then 1 else 0) + (if s5 == True then 1 else 0) == 3 then "D" else (if (if s0 == True then 1 else 0) + (if s1 == True then 1 else 0) + (if s2 == True then 1 else 0) + (if s3 == True then 1 else 0) + (if s4 == True then 1 else 0) + (if s5 == True then 1 else 0) == 4 then "C" else (if (if s0 == True then 1 else 0) + (if s1 == True then 1 else 0) + (if s2 == True then 1 else 0) + (if s3 == True then 1 else 0) + (if s4 == True then 1 else 0) + (if s5 == True then 1 else 0) == 5 then "B" else "A"))))));
  assert o.readiness_score == (if (if s0 == True then 1 else 0) + (if s1 == True then 1 else 0) + (if s2 == True then 1 else 0) + (if s3 == True then 1 else 0) + (if s4 == True then 1 else 0) + (if s5 == True then 1 else 0) == 0 then 0 else (if (if s0 == True then 1 else 0) + (if s1 == True then 1 else 0) + (if s2 == True then 1 else 0) + (if s3 == True then 1 else 0) + (if s4 == True then 1 else 0) + (if s5 == True then 1 else 0) == 1 then 17 else (if (if s0 == True then 1 else 0) + (if s1 == True then 1 else 0) + (if s2 == True then 1 else 0) + (if s3 == True then 1 else 0) + (if s4 == True then 1 else 0) + (if s5 == True then 1 else 0) == 2 then 33 else (if (if s0 == True then 1 else 0) + (if s1 == True then 1 else 0) + (if s2 == True then 1 else 0) + (if s3 == True then 1 else 0) + (if s4 == True then 1 else 0) + (if s5 == True then 1 else 0) == 3 then 50 else (if (if s0 == True then 1 else 0) + (if s1 == True then 1 else 0) + (if s2 == True then 1 else 0) + (if s3 == True then 1 else 0) + (if s4 == True then 1 else 0) + (if s5 == True then 1 else 0) == 4 then 67 else (if (if s0 == True then 1 else 0) + (if s1 == True then 1 else 0) + (if s2 == True then 1 else 0) + (if s3 == True then 1 else 0) + (if s4 == True then 1 else 0) + (if s5 == True then 1 else 0) == 5 then 83 else 100))))));
  assert o.fully_ready == ((if s0 == True then 1 else 0) + (if s1 == True then 1 else 0) + (if s2 == True then 1 else 0) + (if s3 == True then 1 else 0) + (if s4 == True then 1 else 0) + (if s5 == True then 1 else 0) == 6);
  assert o.dimensions_total == 6;
  assert o.frameworks_addressed.iso_42001 == ((s0 == True) && (s1 == True));
  assert o.frameworks_addressed.nist_rmf == (s2 == True);
  assert o.frameworks_addressed.eu_ai_act == (s3 == True);
  assert o.dimensions_met == 6 - |o.gaps|;
}

lemma WitnessMetAllTrue()
  ensures Met(true, true, true, true, true, true) == 6
{ }

lemma WitnessGapsAllTrue()
  ensures Gaps(true, true, true, true, true, true) == []
{ }

lemma WitnessMetEmpty()
  ensures Met(false, false, false, false, false, false) == 0
{ }

lemma WitnessGapsEmptyInput()
  ensures Gaps(false, false, false, false, false, false) == ["aims_documented", "impact_assessed", "nist_rmf_mapped", "gpai_obligations_checked", "monitoring_plan_active", "review_cycle_defined"]
{ }
