// Target: art-182-insurance-reporting-readiness-diagnostic
// Exact-rational twin of compute(). See SPEC.md for input classification.

function ScoreTwin(n: int): real
{
  if n == 0 then 0.0 else if n == 1 then 17.0 else if n == 2 then 33.0 else if n == 3 then 50.0 else if n == 4 then 67.0 else if n == 5 then 83.0 else if n == 6 then 100.0 else 0.0
}

function GradeTwin(n: int): seq<char>
{
  if n == 0 then "F" else if n == 1 then "F" else if n == 2 then "E" else if n == 3 then "D" else if n == 4 then "C" else if n == 5 then "B" else if n == 6 then "A" else "F"
}

datatype Out = Out(
  readiness_grade: seq<char>,
  readiness_score: real,
  fully_ready: bool,
  dimensions_met: int,
  dimensions_total: int,
  gaps: seq<seq<char>>,
  flags: seq<seq<char>>
)

lemma ScoreTwinMonotone(n: int, m: int)
  requires 0 <= n && n <= m && m <= 6
  ensures ScoreTwin(n) <= ScoreTwin(m)
{ }

lemma ScoreTwinBounded(n: int)
  requires 0 <= n && n <= 6
  ensures 0.0 <= ScoreTwin(n) && ScoreTwin(n) <= 100.0
{ }

lemma GradeTwinIsFixedGrade(n: int)
  requires 0 <= n && n <= 6
  ensures GradeTwin(n) == "F" || GradeTwin(n) == "E" || GradeTwin(n) == "D" || GradeTwin(n) == "C" || GradeTwin(n) == "B" || GradeTwin(n) == "A"
{ }

lemma TopScoreTopGrade(n: int)
  requires 0 <= n && n <= 6
  ensures (ScoreTwin(n) == 100.0) == (GradeTwin(n) == "A")
{ }

method TwinCompute(ifrs: bool, csm: bool, ra: bool, qrt: bool, recon: bool, ics: bool) returns (o: Out)
  // R1
  ensures o.dimensions_met == (if ifrs then 1 else 0) + (if csm then 1 else 0) + (if ra then 1 else 0) + (if qrt then 1 else 0) + (if recon then 1 else 0) + (if ics then 1 else 0)
  // R2
  ensures o.dimensions_total == 6
  // R3
  ensures o.readiness_score == ScoreTwin(o.dimensions_met)
  // R4
  ensures o.readiness_grade == GradeTwin(o.dimensions_met)
  // R5
  ensures o.gaps == (if ifrs then [] else ["ifrs17_measurement_model_elected"]) + (if csm then [] else ["csm_system_implemented"]) + (if ra then [] else ["risk_adjustment_disclosed"]) + (if qrt then [] else ["sii_qrt_reporting_complete"]) + (if recon then [] else ["sii_ifrs17_reconciliation_done"]) + (if ics then [] else ["ics_assessed"])
  // R6
  ensures o.fully_ready == (o.dimensions_met == 6)
  // R7
  ensures o.flags == ["INSURANCE_REPORTING_READINESS_ASSESSED"] + (if o.dimensions_met == 6 then ["INSURANCE_REPORTING_FULLY_READY"] else if o.readiness_score >= 67.0 then ["INSURANCE_REPORTING_SUBSTANTIALLY_READY"] else if o.readiness_score >= 33.0 then ["INSURANCE_REPORTING_PARTIALLY_READY"] else ["INSURANCE_REPORTING_NOT_READY"])
  // R8
  ensures o.readiness_score == 0.0 || o.readiness_score == 17.0 || o.readiness_score == 33.0 || o.readiness_score == 50.0 || o.readiness_score == 67.0 || o.readiness_score == 83.0 || o.readiness_score == 100.0
{
  var met: int := (if ifrs then 1 else 0) + (if csm then 1 else 0) + (if ra then 1 else 0) + (if qrt then 1 else 0) + (if recon then 1 else 0) + (if ics then 1 else 0);
  var score: real := ScoreTwin(met);
  var gaps: seq<seq<char>> := [];
  if !ifrs { gaps := gaps + ["ifrs17_measurement_model_elected"]; }
  if !csm { gaps := gaps + ["csm_system_implemented"]; }
  if !ra { gaps := gaps + ["risk_adjustment_disclosed"]; }
  if !qrt { gaps := gaps + ["sii_qrt_reporting_complete"]; }
  if !recon { gaps := gaps + ["sii_ifrs17_reconciliation_done"]; }
  if !ics { gaps := gaps + ["ics_assessed"]; }
  var fl: seq<seq<char>> := ["INSURANCE_REPORTING_READINESS_ASSESSED"];
  if met == 6 { fl := fl + ["INSURANCE_REPORTING_FULLY_READY"]; }
  else if score >= 67.0 { fl := fl + ["INSURANCE_REPORTING_SUBSTANTIALLY_READY"]; }
  else if score >= 33.0 { fl := fl + ["INSURANCE_REPORTING_PARTIALLY_READY"]; }
  else { fl := fl + ["INSURANCE_REPORTING_NOT_READY"]; }
  o := Out(GradeTwin(met), score, met == 6, met, 6, gaps, fl);
}

method TwinPostconditionConsumer(ifrs: bool, csm: bool, ra: bool, qrt: bool, recon: bool, ics: bool)
{
  var o := TwinCompute(ifrs, csm, ra, qrt, recon, ics);
  assert o.dimensions_met == (if ifrs then 1 else 0) + (if csm then 1 else 0) + (if ra then 1 else 0) + (if qrt then 1 else 0) + (if recon then 1 else 0) + (if ics then 1 else 0);
  assert o.dimensions_total == 6;
  assert o.readiness_score == ScoreTwin(o.dimensions_met);
  assert o.readiness_grade == GradeTwin(o.dimensions_met);
  assert o.gaps == (if ifrs then [] else ["ifrs17_measurement_model_elected"]) + (if csm then [] else ["csm_system_implemented"]) + (if ra then [] else ["risk_adjustment_disclosed"]) + (if qrt then [] else ["sii_qrt_reporting_complete"]) + (if recon then [] else ["sii_ifrs17_reconciliation_done"]) + (if ics then [] else ["ics_assessed"]);
  assert o.fully_ready == (o.dimensions_met == 6);
  assert o.flags == ["INSURANCE_REPORTING_READINESS_ASSESSED"] + (if o.dimensions_met == 6 then ["INSURANCE_REPORTING_FULLY_READY"] else if o.readiness_score >= 67.0 then ["INSURANCE_REPORTING_SUBSTANTIALLY_READY"] else if o.readiness_score >= 33.0 then ["INSURANCE_REPORTING_PARTIALLY_READY"] else ["INSURANCE_REPORTING_NOT_READY"]);
  assert o.readiness_score == 0.0 || o.readiness_score == 17.0 || o.readiness_score == 33.0 || o.readiness_score == 50.0 || o.readiness_score == 67.0 || o.readiness_score == 83.0 || o.readiness_score == 100.0;
}

method ConcreteConsumer()
{
  var a := TwinCompute(true, true, true, true, true, true);
  assert a.dimensions_met == 6 && a.readiness_score == 100.0;
  assert a.readiness_grade == "A" && a.fully_ready && a.gaps == [];
  assert a.flags == ["INSURANCE_REPORTING_READINESS_ASSESSED", "INSURANCE_REPORTING_FULLY_READY"];

  var b := TwinCompute(true, true, false, false, false, false);
  assert b.dimensions_met == 2 && b.readiness_score == 33.0 && b.readiness_grade == "E";
  assert b.flags == ["INSURANCE_REPORTING_READINESS_ASSESSED", "INSURANCE_REPORTING_PARTIALLY_READY"];

  var c := TwinCompute(true, true, true, true, false, false);
  assert c.readiness_score == 67.0 && c.readiness_grade == "C";
  assert c.flags == ["INSURANCE_REPORTING_READINESS_ASSESSED", "INSURANCE_REPORTING_SUBSTANTIALLY_READY"];

  var d := TwinCompute(false, false, false, false, false, false);
  assert d.readiness_score == 0.0 && d.readiness_grade == "F";
  assert d.gaps == ["ifrs17_measurement_model_elected", "csm_system_implemented", "risk_adjustment_disclosed", "sii_qrt_reporting_complete", "sii_ifrs17_reconciliation_done", "ics_assessed"];
}
