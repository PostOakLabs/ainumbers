// Target: art-85-pqc-timeline-fit-diagnostic
// Dafny model. Model of compute(pp) over exact int, bool and seq<char>.
// NO float types anywhere. Every input is an enum string, a bool or a list;
// the driver resolves the enums/lists and passes booleans/int flags here.
// The four dimension scores (each 0-25), their sum, the letter grade, the
// milestone fit and the deadline flag are decided here. do_now / prepare_ahead
// message text, protocol_routes, milestones and notes are assembled by the
// driver from the booleans pinned here.

function invScore(status: seq<char>): int
{
  if status == "complete" then 25 else (if status == "partial" then 12 else 0)
}

function hndlScore(shelf: seq<char>, inventoryComplete: bool): int
{
  var s := 25;
  var s1 := if shelf == "long" then s - 15 else (if shelf == "medium" then s - 7 else s);
  var s2 := if !inventoryComplete then s1 - 5 else s1;
  if s2 < 0 then 0 else s2
}

function vendorScore(roadmap: seq<char>): int
{
  if roadmap == "committed" then 25 else (if roadmap == "partial" then 12 else 0)
}

function agilityScore(maturity: seq<char>): int
{
  if maturity == "high" then 25 else (if maturity == "medium" then 13 else 0)
}

function gradeScore(total: int): seq<char>
{
  if total >= 85 then "A"
  else if total >= 70 then "B"
  else if total >= 55 then "C"
  else if total >= 40 then "D"
  else "F"
}

function milestoneFit(grade: seq<char>): seq<char>
{
  if grade == "A" then "on_track"
  else if grade == "B" then "on_track"
  else if grade == "C" then "at_risk"
  else if grade == "D" then "at_risk"
  else "behind_schedule"
}

function primaryRecommendation(grade: seq<char>): seq<char>
{
  if grade == "A" then "Maintain momentum"
  else if grade == "B" then "Address remaining vendor gaps"
  else if grade == "C" then "Prioritise inventory completion"
  else if grade == "D" then "Launch emergency cryptographic inventory"
  else "Immediate escalation required"
}

lemma HndlScoreBound(shelf: seq<char>, inventoryComplete: bool)
  ensures hndlScore(shelf, inventoryComplete) >= 0
  ensures hndlScore(shelf, inventoryComplete) <= 25
{
}

lemma ScoreSumBound(status: seq<char>, shelf: seq<char>, inventoryComplete: bool,
                    roadmap: seq<char>, maturity: seq<char>)
  ensures invScore(status) + hndlScore(shelf, inventoryComplete) + vendorScore(roadmap) + agilityScore(maturity) >= 0
  ensures invScore(status) + hndlScore(shelf, inventoryComplete) + vendorScore(roadmap) + agilityScore(maturity) <= 100
{
}

lemma DefaultGradeIsF()
  ensures gradeScore(20) == "F"
{
}

lemma AIsOnTrack()
  ensures milestoneFit("A") == "on_track"
  ensures milestoneFit("B") == "on_track"
  ensures milestoneFit("C") == "at_risk"
  ensures milestoneFit("D") == "at_risk"
  ensures milestoneFit("F") == "behind_schedule"
{
}

datatype Out = Out(
  inv: int,
  hndl: int,
  vendor: int,
  agility: int,
  total: int,
  grade: seq<char>,
  fit: seq<char>,
  recommendation: seq<char>,
  deadlineFlag: bool,
  doNowInventory: bool,
  doNowVendor: bool,
  doNowHndl: bool,
  doNowPci: bool,
  prepAgility: bool,
  prepCnsa: bool
)

method TwinCompute(
  status: seq<char>, shelf: seq<char>, inventoryComplete: bool,
  roadmap: seq<char>, maturity: seq<char>,
  cnsaApplicable: bool, euNis2: bool, pciDss: bool,
  hndlLong: bool
) returns (o: Out)
  // SPEC S1
  ensures o.inv == invScore(status)
  // SPEC S2
  ensures o.hndl == hndlScore(shelf, inventoryComplete)
  // SPEC S3
  ensures o.vendor == vendorScore(roadmap)
  // SPEC S4
  ensures o.agility == agilityScore(maturity)
  // SPEC S5
  ensures o.total == o.inv + o.hndl + o.vendor + o.agility
  // SPEC S6
  ensures o.grade == gradeScore(o.total)
  // SPEC S7
  ensures o.fit == milestoneFit(o.grade)
  // SPEC S8
  ensures o.recommendation == primaryRecommendation(o.grade)
  // SPEC S9
  ensures o.deadlineFlag == (status != "complete" && euNis2)
  // SPEC S10
  ensures o.doNowInventory == (status == "none" || status == "partial")
  // SPEC S11
  ensures o.doNowVendor == (roadmap == "none")
  // SPEC S12
  ensures o.doNowHndl == hndlLong
  // SPEC S13
  ensures o.doNowPci == pciDss
  // SPEC S14
  ensures o.prepAgility == (maturity == "low")
  // SPEC S15
  ensures o.prepCnsa == cnsaApplicable
{
  var iv := invScore(status);
  var hs := hndlScore(shelf, inventoryComplete);
  var vs := vendorScore(roadmap);
  var ag := agilityScore(maturity);
  var tot := iv + hs + vs + ag;
  var gr := gradeScore(tot);
  o := Out(iv, hs, vs, ag, tot, gr, milestoneFit(gr), primaryRecommendation(gr),
           status != "complete" && euNis2,
           status == "none" || status == "partial", roadmap == "none", hndlLong, pciDss,
           maturity == "low", cnsaApplicable);
  HndlScoreBound(shelf, inventoryComplete);
  ScoreSumBound(status, shelf, inventoryComplete, roadmap, maturity);
}

method AssertSpec(
  status: seq<char>, shelf: seq<char>, inventoryComplete: bool,
  roadmap: seq<char>, maturity: seq<char>,
  cnsaApplicable: bool, euNis2: bool, pciDss: bool, hndlLong: bool
)
{
  var o := TwinCompute(status, shelf, inventoryComplete, roadmap, maturity,
                       cnsaApplicable, euNis2, pciDss, hndlLong);
  assert o.inv == invScore(status);
  assert o.hndl == hndlScore(shelf, inventoryComplete);
  assert o.vendor == vendorScore(roadmap);
  assert o.agility == agilityScore(maturity);
  assert o.total == o.inv + o.hndl + o.vendor + o.agility;
  assert o.grade == gradeScore(o.total);
  assert o.fit == milestoneFit(o.grade);
  assert o.recommendation == primaryRecommendation(o.grade);
  assert o.deadlineFlag == (status != "complete" && euNis2);
  assert o.doNowInventory == (status == "none" || status == "partial");
  assert o.doNowVendor == (roadmap == "none");
  assert o.doNowHndl == hndlLong;
  assert o.doNowPci == pciDss;
  assert o.prepAgility == (maturity == "low");
  assert o.prepCnsa == cnsaApplicable;
  HndlScoreBound(shelf, inventoryComplete);
  ScoreSumBound(status, shelf, inventoryComplete, roadmap, maturity);
  DefaultGradeIsF();
  AIsOnTrack();
  var d := TwinCompute("none", "short", false, "none", "low", false, false, false, false);
  assert d.inv == 0;
  assert d.hndl == 20;
  assert d.vendor == 0;
  assert d.agility == 0;
  assert d.total == 20;
  assert d.grade == "F";
  assert d.fit == "behind_schedule";
  assert d.deadlineFlag == false;
}
