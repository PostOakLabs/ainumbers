// Target: art-188-irrbb-disclosure-readiness-diagnostic
// Exact-rational twin of compute(). See SPEC.md for input classification.

function grade(n: int): seq<char>
{
  if n == 0 then "F" else if n == 1 then "F" else if n == 2 then "D" else if n == 3 then "C" else if n == 4 then "B" else if n == 5 then "A" else "F"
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

function ScoreTwin(n: int): real
{
  (n as real) * 20.0
}

lemma ScoreTwinMonotone(n: int, m: int)
  requires 0 <= n && n <= m && m <= 5
  ensures ScoreTwin(n) <= ScoreTwin(m)
{ }

lemma ScoreTwinBounded(n: int)
  requires 0 <= n && n <= 5
  ensures 0.0 <= ScoreTwin(n) && ScoreTwin(n) <= 100.0
{ }

lemma GradeTwinIsFixedGrade(n: int)
  requires 0 <= n && n <= 5
  ensures grade(n) == "F" || grade(n) == "D" || grade(n) == "C" || grade(n) == "B" || grade(n) == "A"
{ }

lemma TopScoreTopGrade(n: int)
  requires 0 <= n && n <= 5
  ensures (ScoreTwin(n) == 100.0) == (grade(n) == "A")
{ }

method TwinCompute(eve: bool, sot: bool, std: bool, csrbb: bool, p3: bool) returns (o: Out)
  // R1
  ensures o.dimensions_met == (if eve then 1 else 0) + (if sot then 1 else 0) + (if std then 1 else 0) + (if csrbb then 1 else 0) + (if p3 then 1 else 0)
  // R2
  ensures o.dimensions_total == 5
  // R3
  ensures o.readiness_score == (o.dimensions_met as real) * 20.0
  // R4
  ensures o.readiness_grade == grade(o.dimensions_met)
  // R5
  ensures o.gaps == (if eve then [] else ["eve_shock_calculated"]) + (if sot then [] else ["sot_eve_nii_evaluated"]) + (if std then [] else ["standardised_approach_mapped"]) + (if csrbb then [] else ["csrbb_scope_assessed"]) + (if p3 then [] else ["pillar3_irrbb1_ready"])
  // R6
  ensures o.fully_ready == (o.dimensions_met == 5)
  // R7
  ensures o.flags == ["IRRBB_DISCLOSURE_READINESS_ASSESSED"] + (if o.dimensions_met == 5 then ["IRRBB_DISCLOSURE_FULLY_READY"] else if o.readiness_score >= 60.0 then ["IRRBB_DISCLOSURE_SUBSTANTIALLY_READY"] else if o.readiness_score >= 40.0 then ["IRRBB_DISCLOSURE_PARTIALLY_READY"] else ["IRRBB_DISCLOSURE_NOT_READY"])
  // R8
  ensures o.readiness_score == 0.0 || o.readiness_score == 20.0 || o.readiness_score == 40.0 || o.readiness_score == 60.0 || o.readiness_score == 80.0 || o.readiness_score == 100.0
{
  var met: int := (if eve then 1 else 0) + (if sot then 1 else 0) + (if std then 1 else 0) + (if csrbb then 1 else 0) + (if p3 then 1 else 0);
  var score: real := (met as real) * 20.0;
  var gaps: seq<seq<char>> := [];
  if !eve { gaps := gaps + ["eve_shock_calculated"]; }
  if !sot { gaps := gaps + ["sot_eve_nii_evaluated"]; }
  if !std { gaps := gaps + ["standardised_approach_mapped"]; }
  if !csrbb { gaps := gaps + ["csrbb_scope_assessed"]; }
  if !p3 { gaps := gaps + ["pillar3_irrbb1_ready"]; }
  var fl: seq<seq<char>> := ["IRRBB_DISCLOSURE_READINESS_ASSESSED"];
  if met == 5 { fl := fl + ["IRRBB_DISCLOSURE_FULLY_READY"]; }
  else if score >= 60.0 { fl := fl + ["IRRBB_DISCLOSURE_SUBSTANTIALLY_READY"]; }
  else if score >= 40.0 { fl := fl + ["IRRBB_DISCLOSURE_PARTIALLY_READY"]; }
  else { fl := fl + ["IRRBB_DISCLOSURE_NOT_READY"]; }
  o := Out(grade(met), score, met == 5, met, 5, gaps, fl);
}

method TwinPostconditionConsumer(eve: bool, sot: bool, std: bool, csrbb: bool, p3: bool)
{
  var o := TwinCompute(eve, sot, std, csrbb, p3);
  assert o.dimensions_met == (if eve then 1 else 0) + (if sot then 1 else 0) + (if std then 1 else 0) + (if csrbb then 1 else 0) + (if p3 then 1 else 0);
  assert o.dimensions_total == 5;
  assert o.readiness_score == (o.dimensions_met as real) * 20.0;
  assert o.readiness_grade == grade(o.dimensions_met);
  assert o.gaps == (if eve then [] else ["eve_shock_calculated"]) + (if sot then [] else ["sot_eve_nii_evaluated"]) + (if std then [] else ["standardised_approach_mapped"]) + (if csrbb then [] else ["csrbb_scope_assessed"]) + (if p3 then [] else ["pillar3_irrbb1_ready"]);
  assert o.fully_ready == (o.dimensions_met == 5);
  assert o.flags == ["IRRBB_DISCLOSURE_READINESS_ASSESSED"] + (if o.dimensions_met == 5 then ["IRRBB_DISCLOSURE_FULLY_READY"] else if o.readiness_score >= 60.0 then ["IRRBB_DISCLOSURE_SUBSTANTIALLY_READY"] else if o.readiness_score >= 40.0 then ["IRRBB_DISCLOSURE_PARTIALLY_READY"] else ["IRRBB_DISCLOSURE_NOT_READY"]);
  assert o.readiness_score == 0.0 || o.readiness_score == 20.0 || o.readiness_score == 40.0 || o.readiness_score == 60.0 || o.readiness_score == 80.0 || o.readiness_score == 100.0;
}

method ConcreteConsumer()
{
  var a := TwinCompute(true, true, true, true, true);
  assert a.dimensions_met == 5 && a.readiness_score == 100.0;
  assert a.readiness_grade == "A" && a.fully_ready && a.gaps == [];
  assert a.flags == ["IRRBB_DISCLOSURE_READINESS_ASSESSED", "IRRBB_DISCLOSURE_FULLY_READY"];

  var b := TwinCompute(true, true, false, false, false);
  assert b.dimensions_met == 2 && b.readiness_score == 40.0;
  assert b.readiness_grade == "D" && !b.fully_ready;
  assert b.flags == ["IRRBB_DISCLOSURE_READINESS_ASSESSED", "IRRBB_DISCLOSURE_PARTIALLY_READY"];

  var c := TwinCompute(true, true, true, false, false);
  assert c.readiness_score == 60.0 && c.readiness_grade == "C";
  assert c.flags == ["IRRBB_DISCLOSURE_READINESS_ASSESSED", "IRRBB_DISCLOSURE_SUBSTANTIALLY_READY"];

  var d := TwinCompute(false, false, false, false, false);
  assert d.readiness_score == 0.0 && d.readiness_grade == "F";
  assert d.gaps == ["eve_shock_calculated", "sot_eve_nii_evaluated", "standardised_approach_mapped", "csrbb_scope_assessed", "pillar3_irrbb1_ready"];
  assert d.flags == ["IRRBB_DISCLOSURE_READINESS_ASSESSED", "IRRBB_DISCLOSURE_NOT_READY"];
}
