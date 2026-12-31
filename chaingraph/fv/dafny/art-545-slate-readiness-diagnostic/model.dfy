// Target: art-545-slate-readiness-diagnostic. Model of compute(pp).output_payload.
// compliance_flags, buildArtifact and the hash are not modelled.
// JSON values as the driver tags them. Every test on a value is made in this model.
// A number is carried as its JavaScript String() form: exact, and only compared or echoed.
datatype KV = KV(k: string, v: J)
datatype J = JU | JN | JB(b: bool) | JNum(s: string) | JS(s: string) | JA(xs: seq<J>) | JO(kvs: seq<KV>)

function Lookup(kvs: seq<KV>, k: string): J
  decreases |kvs|
{
  if |kvs| == 0 then JU else if kvs[0].k == k then kvs[0].v else Lookup(kvs[1..], k)
}
function Get(v: J, k: string): J { if v.JO? then Lookup(v.kvs, k) else JU }
predicate Nullish(v: J) { v.JU? || v.JN? }
predicate Truthy(v: J)
{
  match v
  case JU => false
  case JN => false
  case JB(b) => b
  case JNum(s) => s != "0"
  case JS(s) => s != ""
  case JA(_) => true
  case JO(_) => true
}
// JavaScript ===: two objects or arrays parsed from JSON are never the same reference.
predicate SEq(a: J, b: J) { !a.JA? && !a.JO? && a == b }
// destructuring default: applies to undefined only
function Def(v: J, d: J): J { if v.JU? then d else v }
// the ?? null operator
function OrNull(v: J): J { if Nullish(v) then JN else v }

datatype Out = Out(refused: bool, ready: bool, grade: string, passed: int, gaps: seq<string>, version: string, basis: string, scope: string, date_note: string)
const VERSION: string := "finra-rule-6540-obligation-checklist-2026.1"
const BASIS: string := "FINRA Rule 6540 (Securities Lending and Transparency Engine reporting, implementing SEC Rule 10c-1a) obligation checklist."
const SCOPE: string := "Declared-state readiness diagnostic only -- scores a caller-declared reporting pipeline against the Rule 6540 obligation checklist. This is explicitly NOT a full SLATE conformance engine and does not replace art-544-slate-report-validator field-level structural validation of an actual report record. Validate-never-transmit: this tool never calls fetch, never calls an RNSA, and never simulates submission -- readiness is not submission."
const DATENOTE: string := "SEC exemptive order (2025-12-03), issued after the Fifth Circuit remand-without-vacatur in NAPFM v. SEC (2025-08-25), sets the Rule 10c-1a reporting compliance date at 2028-09-28 -- verify against a then-current SEC.gov release before relying on this date."
predicate Met(pp: J, k: string) { Get(pp, k) == JB(true) }
function Gap(b: bool, k: string): seq<string> { if b then [] else [k] }
function One(b: bool): int { if b then 1 else 0 }
function GapSpec(pp: J): seq<string> { Gap(Met(pp, "reporting_agent_registered"), "reporting_agent_registered") + Gap(Met(pp, "same_day_capture_configured"), "same_day_capture_configured") + Gap(Met(pp, "field_spec_mapping_complete"), "field_spec_mapping_complete") + Gap(Met(pp, "unique_loan_identifier_scheme"), "unique_loan_identifier_scheme") + Gap(Met(pp, "recordkeeping_retention_configured"), "recordkeeping_retention_configured") }
function Count(pp: J): int { One(Met(pp, "reporting_agent_registered")) + One(Met(pp, "same_day_capture_configured")) + One(Met(pp, "field_spec_mapping_complete")) + One(Met(pp, "unique_loan_identifier_scheme")) + One(Met(pp, "recordkeeping_retention_configured")) }
function Grade(n: int): string { if n == 0 then "F" else if n == 1 then "E" else if n == 2 then "D" else if n == 3 then "C" else if n == 4 then "B" else "A" }
predicate GapRule(pp: J, o: Out) { o.gaps == GapSpec(pp) }
predicate PassedRule(pp: J, o: Out) { o.passed == Count(pp) }
predicate GradeRule(o: Out) { o.grade == Grade(o.passed) }
predicate Partition(o: Out) { o.passed + |o.gaps| == 5 }
predicate ReadyIffNoGaps(o: Out) { o.ready <==> |o.gaps| == 0 }
predicate TopGradeIffReady(o: Out) { o.ready <==> o.grade == "A" }

lemma WitnessGrade()
  ensures Grade(0) == "F" && Grade(5) == "A"
{ }
lemma WitnessGap()
  ensures |Gap(true, "x")| == 0 && |Gap(false, "x")| == 1
{ }

method TwinCompute(pp: J) returns (o: Out)
  ensures !o.refused
  ensures o.gaps == GapSpec(pp)
  ensures o.passed == Count(pp)
  ensures o.grade == Grade(o.passed)
  ensures o.passed + |o.gaps| == 5
  ensures o.ready <==> |o.gaps| == 0
  ensures o.ready <==> o.grade == "A"
  ensures o.version == VERSION
  ensures o.basis == BASIS
  ensures o.scope == SCOPE
  ensures o.date_note == DATENOTE
{
  var gaps := GapSpec(pp);
  var n := Count(pp);
  o := Out(false, |gaps| == 0, Grade(n), n, gaps, VERSION, BASIS, SCOPE, DATENOTE);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert !o.refused;
  assert GapRule(pp, o);
  assert PassedRule(pp, o);
  assert GradeRule(o);
  assert Partition(o);
  assert ReadyIffNoGaps(o);
  assert TopGradeIffReady(o);
  assert o.version == VERSION;
  assert o.basis == BASIS;
  assert o.scope == SCOPE;
  assert o.date_note == DATENOTE;
}
