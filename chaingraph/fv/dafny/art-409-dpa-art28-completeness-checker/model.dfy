// Target: art-409-dpa-art28-completeness-checker. Model of compute(pp).output_payload.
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

datatype Clause = Clause(id: string, label_: string, status: string)
datatype Out = Out(refused: bool, verdict: string, art28_complete: bool, coverage_pct: J, present_count: int, weak_count: int, missing_count: int, total_elements: int, clauses: seq<Clause>, missing_clause_ids: seq<string>, weak_clause_ids: seq<string>, not_legal_advice: bool, disclosure: string)
const DISCLOSURE: string := "This is a compliance reading over the text the caller supplied, not legal advice and not a determination that any agreement is compliant."
const Elements: seq<(string, string)> := [("subject_matter", "Subject-matter of the processing"), ("duration", "Duration of the processing"), ("nature_purpose", "Nature and purpose of the processing"), ("data_categories", "Type of personal data and categories of data subjects"), ("controller_instructions_only", "Processing only on documented controller instructions"), ("confidentiality", "Confidentiality commitment for authorised persons"), ("article32_security", "Article 32 security measures"), ("subprocessor_authorization", "Sub-processor authorization (general or specific) + flow-down obligations"), ("data_subject_rights_assistance", "Assistance with data-subject-rights requests"), ("breach_dpia_assistance", "Assistance with Article 32-36 breach notification and DPIA"), ("deletion_or_return", "Deletion or return of personal data at end of processing"), ("audit_rights", "Information availability and audit/inspection rights")]
function Coverage(n: int): string { if n == 0 then "0" else if n == 1 then "8.33" else if n == 2 then "16.67" else if n == 3 then "25" else if n == 4 then "33.33" else if n == 5 then "41.67" else if n == 6 then "50" else if n == 7 then "58.33" else if n == 8 then "66.67" else if n == 9 then "75" else if n == 10 then "83.33" else if n == 11 then "91.67" else "100" }

function Given(pp: J): J { Get(pp, "clause_status") }
function Status(pp: J, k: string): string { var v := Get(Given(pp), k); if v == JS("present") then "present" else if v == JS("weak") then "weak" else "missing" }
function Rows(pp: J, es: seq<(string, string)>): seq<Clause>
  decreases |es|
  ensures |Rows(pp, es)| == |es|
{
  if |es| == 0 then [] else [Clause(es[0].0, es[0].1, Status(pp, es[0].0))] + Rows(pp, es[1..])
}
function Ids(cs: seq<Clause>, s: string): seq<string>
  decreases |cs|
{
  if |cs| == 0 then [] else (if cs[0].status == s then [cs[0].id] else []) + Ids(cs[1..], s)
}
lemma Split(cs: seq<Clause>)
  requires forall i :: 0 <= i < |cs| ==> cs[i].status == "present" || cs[i].status == "weak" || cs[i].status == "missing"
  ensures |Ids(cs, "present")| + |Ids(cs, "weak")| + |Ids(cs, "missing")| == |cs|
  decreases |cs|
{
  if |cs| > 0 { Split(cs[1..]); }
}
lemma RowStatuses(pp: J, es: seq<(string, string)>)
  ensures forall i :: 0 <= i < |Rows(pp, es)| ==> Rows(pp, es)[i].status == "present" || Rows(pp, es)[i].status == "weak" || Rows(pp, es)[i].status == "missing"
  decreases |es|
{
  if |es| > 0 { RowStatuses(pp, es[1..]); }
}
function Verdict(missing: int, weak: int): string { if missing == 0 && weak == 0 then "ART28_COMPLETE" else if missing > 0 then "ART28_INCOMPLETE_MISSING_CLAUSES" else "ART28_INCOMPLETE_WEAK_CLAUSES" }
predicate NeverRefused(o: Out) { !o.refused }
predicate RowRule(pp: J, o: Out) { o.clauses == Rows(pp, Elements) }
predicate PresentRule(o: Out) { o.present_count == |Ids(o.clauses, "present")| }
predicate WeakRule(o: Out) { o.weak_count == |o.weak_clause_ids| }
predicate MissingRule(o: Out) { o.missing_count == |o.missing_clause_ids| }
predicate IdRule(o: Out) { o.missing_clause_ids == Ids(o.clauses, "missing") && o.weak_clause_ids == Ids(o.clauses, "weak") }
predicate VerdictRule(o: Out) { o.verdict == Verdict(o.missing_count, o.weak_count) }
predicate CoverageRule(o: Out) { o.coverage_pct == JNum(Coverage(o.present_count)) }
predicate CountsAddUp(o: Out) { o.present_count + o.weak_count + o.missing_count == o.total_elements }
predicate CompleteIffNoneListed(o: Out) { o.art28_complete <==> (|o.missing_clause_ids| == 0 && |o.weak_clause_ids| == 0) }
predicate TwelveClauses(o: Out) { |o.clauses| == o.total_elements }

lemma WitnessVerdict()
  ensures Verdict(0, 0) == "ART28_COMPLETE" && Verdict(1, 0) == "ART28_INCOMPLETE_MISSING_CLAUSES" && Verdict(0, 1) == "ART28_INCOMPLETE_WEAK_CLAUSES"
{ }
lemma WitnessCoverage()
  ensures Coverage(0) == "0" && Coverage(12) == "100" && |Elements| == 12
{ }

method TwinCompute(pp: J) returns (o: Out)
  ensures !o.refused
  ensures o.clauses == Rows(pp, Elements)
  ensures o.present_count == |Ids(o.clauses, "present")|
  ensures o.weak_count == |o.weak_clause_ids|
  ensures o.missing_count == |o.missing_clause_ids|
  ensures o.missing_clause_ids == Ids(o.clauses, "missing") && o.weak_clause_ids == Ids(o.clauses, "weak")
  ensures o.verdict == Verdict(o.missing_count, o.weak_count)
  ensures o.coverage_pct == JNum(Coverage(o.present_count))
  ensures o.total_elements == 12
  ensures o.not_legal_advice
  ensures o.disclosure == DISCLOSURE
  ensures o.present_count + o.weak_count + o.missing_count == o.total_elements
  ensures o.art28_complete <==> (|o.missing_clause_ids| == 0 && |o.weak_clause_ids| == 0)
  ensures |o.clauses| == o.total_elements
{
  var rows := Rows(pp, Elements);
  RowStatuses(pp, Elements);
  Split(rows);
  var present := Ids(rows, "present");
  var weak := Ids(rows, "weak");
  var missing := Ids(rows, "missing");
  var complete := |missing| == 0 && |weak| == 0;
  o := Out(false, Verdict(|missing|, |weak|), complete, JNum(Coverage(|present|)), |present|, |weak|, |missing|, 12, rows, missing, weak, true, DISCLOSURE);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert NeverRefused(o);
  assert RowRule(pp, o);
  assert PresentRule(o);
  assert WeakRule(o);
  assert MissingRule(o);
  assert IdRule(o);
  assert VerdictRule(o);
  assert CoverageRule(o);
  assert o.total_elements == 12;
  assert o.not_legal_advice;
  assert o.disclosure == DISCLOSURE;
  assert CountsAddUp(o);
  assert CompleteIffNoneListed(o);
  assert TwelveClauses(o);
}
