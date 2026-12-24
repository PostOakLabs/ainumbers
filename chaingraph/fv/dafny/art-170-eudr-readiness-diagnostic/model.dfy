// Input values arrive tagged by JavaScript type; strings are UTF-16 code units.
datatype J = JUndef | JNull | JBool(b: bool) | JNum(txt: seq<int>, h: int) | JStr(s: seq<int>) | JArr(h: int) | JObj(h: int)

function U(t: string): seq<int>
{
  seq(|t|, i requires 0 <= i < |t| => t[i] as int)
}

predicate Truthy(v: J)
{
  match v
  case JUndef => false
  case JNull => false
  case JBool(b) => b
  case JNum(t, _) => t != U("0") && t != U("NaN")
  case JStr(s) => |s| > 0
  case JArr(_) => true
  case JObj(_) => true
}

// The === operator: values by content, objects by reference, NaN never equal.
predicate StrictEq(a: J, b: J)
{
  match a
  case JNum(t, _) => b.JNum? && b.txt == t && t != U("NaN")
  case JArr(h) => b.JArr? && b.h == h
  case JObj(h) => b.JObj? && b.h == h
  case _ => a == b
}

// EUDR readiness diagnostic over six yes/no dimensions.
datatype Obligation = Obligation(date: seq<char>, scope: seq<char>)

function ScoreTwin(n: int): int
{
  if n == 0 then 0 else if n == 1 then 17 else if n == 2 then 33 else if n == 3 then 50
  else if n == 4 then 67 else if n == 5 then 83 else 100
}

function GradeTwin(n: int): seq<char>
{
  if n == 2 then "E" else if n == 3 then "D" else if n == 4 then "C" else if n == 5 then "B" else if n == 6 then "A" else "F"
}

function DeadlineTwin(): seq<Obligation>
{
  [Obligation("2026-12-30", "Large and medium operators: mandatory EUDR compliance (EUDR Art. 38)"),
   Obligation("2027-06-30", "Micro-enterprises and SMEs: mandatory EUDR compliance (EUDR Art. 38(3))")]
}

lemma ScoreTwinMonotone(n: int, m: int)
  requires 0 <= n && n <= m && m <= 6
  ensures ScoreTwin(n) <= ScoreTwin(m)
{
}

lemma ScoreTwinStrictlyIncreasing(n: int, m: int)
  requires 0 <= n && n < m && m <= 6
  ensures ScoreTwin(n) < ScoreTwin(m)
{
}

lemma ScoreTwinSubstantiallyReadyThreshold(n: int)
  requires 0 <= n && n <= 6
  ensures (n >= 4 ==> ScoreTwin(n) >= 67) && (ScoreTwin(n) >= 67 ==> n >= 4)
{
}

lemma GradeTwinIsKnownGrade(n: int)
  requires 0 <= n && n <= 6
  ensures GradeTwin(n) == "F" || GradeTwin(n) == "E" || GradeTwin(n) == "D" || GradeTwin(n) == "C" || GradeTwin(n) == "B" || GradeTwin(n) == "A"
{
}

datatype Out = Out(
  outOfDomain: bool,
  readiness_grade: seq<char>,
  readiness_score: int,
  fully_ready: bool,
  dimensions_met: int,
  dimensions_total: int,
  gaps: seq<seq<char>>,
  enforcement_deadlines: seq<Obligation>,
  flags: seq<seq<char>>
)

function One(v: J): int { if v == JBool(true) then 1 else 0 }

function Gap(v: J, name: seq<char>): seq<seq<char>> { if v == JBool(true) then [] else [name] }

method TwinCompute(entity: J, scope: J, geo: J, dds: J, risk: J, mitigation: J, retention: J) returns (o: Out)
  ensures o.outOfDomain == entity.JNull?
  ensures o.dimensions_met == One(scope) + One(geo) + One(dds) + One(risk) + One(mitigation) + One(retention)
  ensures o.dimensions_total == 6
  ensures o.readiness_score == ScoreTwin(o.dimensions_met)
  ensures o.readiness_grade == GradeTwin(o.dimensions_met)
  ensures o.gaps == Gap(scope, "scope_mapped") + Gap(geo, "geolocation_data_ready") + Gap(dds, "dds_submission_ready") + Gap(risk, "risk_assessed") + Gap(mitigation, "mitigation_documented") + Gap(retention, "retention_system_ready")
  ensures o.fully_ready == (o.dimensions_met == 6)
  ensures o.enforcement_deadlines == DeadlineTwin()
  ensures o.flags == ["EUDR_READINESS_ASSESSED"] + (if o.dimensions_met == 6 then ["EUDR_FULLY_READY"] else if o.readiness_score >= 67 then ["EUDR_SUBSTANTIALLY_READY"] else if o.readiness_score >= 33 then ["EUDR_PARTIALLY_READY"] else ["EUDR_NOT_READY"])
  ensures o.readiness_score == 0 || o.readiness_score == 17 || o.readiness_score == 33 || o.readiness_score == 50 || o.readiness_score == 67 || o.readiness_score == 83 || o.readiness_score == 100
{
  var n := One(scope) + One(geo) + One(dds) + One(risk) + One(mitigation) + One(retention);
  var score := ScoreTwin(n);
  var gaps := Gap(scope, "scope_mapped") + Gap(geo, "geolocation_data_ready") + Gap(dds, "dds_submission_ready") + Gap(risk, "risk_assessed") + Gap(mitigation, "mitigation_documented") + Gap(retention, "retention_system_ready");
  var flags := ["EUDR_READINESS_ASSESSED"];
  if n == 6 {
    flags := flags + ["EUDR_FULLY_READY"];
  } else if score >= 67 {
    flags := flags + ["EUDR_SUBSTANTIALLY_READY"];
  } else if score >= 33 {
    flags := flags + ["EUDR_PARTIALLY_READY"];
  } else {
    flags := flags + ["EUDR_NOT_READY"];
  }
  o := Out(entity.JNull?, GradeTwin(n), score, n == 6, n, 6, gaps, DeadlineTwin(), flags);
}

method TwinComputeFull(entity: J, scope: J, geo: J, dds: J, risk: J, mitigation: J, retention: J) returns (o: Out)
{
  o := TwinCompute(entity, scope, geo, dds, risk, mitigation, retention);
}

method AssertSpec(entity: J, scope: J, geo: J, dds: J, risk: J, mitigation: J, retention: J)
{
  var o := TwinCompute(entity, scope, geo, dds, risk, mitigation, retention);
  assert o.outOfDomain == entity.JNull?;
  assert o.dimensions_met == One(scope) + One(geo) + One(dds) + One(risk) + One(mitigation) + One(retention);
  assert o.dimensions_total == 6;
  assert o.readiness_score == ScoreTwin(o.dimensions_met);
  assert o.readiness_grade == GradeTwin(o.dimensions_met);
  assert o.gaps == Gap(scope, "scope_mapped") + Gap(geo, "geolocation_data_ready") + Gap(dds, "dds_submission_ready") + Gap(risk, "risk_assessed") + Gap(mitigation, "mitigation_documented") + Gap(retention, "retention_system_ready");
  assert o.fully_ready == (o.dimensions_met == 6);
  assert o.enforcement_deadlines == DeadlineTwin();
  assert o.flags == ["EUDR_READINESS_ASSESSED"] + (if o.dimensions_met == 6 then ["EUDR_FULLY_READY"] else if o.readiness_score >= 67 then ["EUDR_SUBSTANTIALLY_READY"] else if o.readiness_score >= 33 then ["EUDR_PARTIALLY_READY"] else ["EUDR_NOT_READY"]);
  assert o.readiness_score == 0 || o.readiness_score == 17 || o.readiness_score == 33 || o.readiness_score == 50 || o.readiness_score == 67 || o.readiness_score == 83 || o.readiness_score == 100;
}
