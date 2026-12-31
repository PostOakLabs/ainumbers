// Target: art-303-aiuc1-control-evidence-linter. Model of compute(pp).output_payload.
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

datatype Row = Row(control_id: string, pillar: string, status: string)
datatype Out = Out(refused: bool, aiuc1_version: J, version_mismatch: bool, per_control: seq<Row>, per_pillar_coverage: seq<KV>, overall_coverage: J, receipt_backed_count: int, attestation_only_count: int, missing_count: int, procedural_controls_out_of_scope: int, automatable_scope: int, insufficient_evidence: J)
const Controls: seq<(string, string)> := [("AIUC-A-01", "A"), ("AIUC-A-02", "A"), ("AIUC-A-03", "A"), ("AIUC-A-04", "A"), ("AIUC-B-01", "B"), ("AIUC-B-02", "B"), ("AIUC-B-03", "B"), ("AIUC-B-04", "B"), ("AIUC-C-01", "C"), ("AIUC-C-02", "C"), ("AIUC-C-03", "C"), ("AIUC-C-04", "C"), ("AIUC-D-01", "D"), ("AIUC-D-02", "D"), ("AIUC-D-03", "D"), ("AIUC-D-04", "D"), ("AIUC-E-01", "E"), ("AIUC-E-02", "E"), ("AIUC-E-03", "E"), ("AIUC-E-04", "E"), ("AIUC-F-01", "F"), ("AIUC-F-02", "F"), ("AIUC-F-03", "F")]
function ShareOfThree(h: int): string { if h == 0 then "0" else if h == 1 then "0.16666666666666666" else if h == 2 then "0.3333333333333333" else if h == 3 then "0.5" else if h == 4 then "0.6666666666666666" else if h == 5 then "0.8333333333333334" else "1" }
function ShareOfFour(h: int): string { if h == 0 then "0" else if h == 1 then "0.125" else if h == 2 then "0.25" else if h == 3 then "0.375" else if h == 4 then "0.5" else if h == 5 then "0.625" else if h == 6 then "0.75" else if h == 7 then "0.875" else "1" }
function ShareOfAll(h: int): string { if h == 0 then "0" else if h == 1 then "0.021739130434782608" else if h == 2 then "0.043478260869565216" else if h == 3 then "0.06521739130434782" else if h == 4 then "0.08695652173913043" else if h == 5 then "0.10869565217391304" else if h == 6 then "0.13043478260869565" else if h == 7 then "0.15217391304347827" else if h == 8 then "0.17391304347826086" else if h == 9 then "0.1956521739130435" else if h == 10 then "0.21739130434782608" else if h == 11 then "0.2391304347826087" else if h == 12 then "0.2608695652173913" else if h == 13 then "0.2826086956521739" else if h == 14 then "0.30434782608695654" else if h == 15 then "0.32608695652173914" else if h == 16 then "0.34782608695652173" else if h == 17 then "0.3695652173913043" else if h == 18 then "0.391304347826087" else if h == 19 then "0.41304347826086957" else if h == 20 then "0.43478260869565216" else if h == 21 then "0.45652173913043476" else if h == 22 then "0.4782608695652174" else if h == 23 then "0.5" else if h == 24 then "0.5217391304347826" else if h == 25 then "0.5434782608695652" else if h == 26 then "0.5652173913043478" else if h == 27 then "0.5869565217391305" else if h == 28 then "0.6086956521739131" else if h == 29 then "0.6304347826086957" else if h == 30 then "0.6521739130434783" else if h == 31 then "0.6739130434782609" else if h == 32 then "0.6956521739130435" else if h == 33 then "0.717391304347826" else if h == 34 then "0.7391304347826086" else if h == 35 then "0.7608695652173914" else if h == 36 then "0.782608695652174" else if h == 37 then "0.8043478260869565" else if h == 38 then "0.8260869565217391" else if h == 39 then "0.8478260869565217" else if h == 40 then "0.8695652173913043" else if h == 41 then "0.8913043478260869" else if h == 42 then "0.9130434782608695" else if h == 43 then "0.9347826086956522" else if h == 44 then "0.9565217391304348" else if h == 45 then "0.9782608695652174" else "1" }

function Version(pp: J): J { var v := Get(pp, "aiuc1_version"); if Truthy(pp) && v.JS? then v else JN }
predicate Current(pp: J) { Version(pp) == JS("2026-Q1") }
function Entries(pp: J): seq<J> { var v := Get(pp, "control_evidence"); if v.JA? then v.xs else [] }
predicate Names(e: J, c: string) { Get(e, "control_id") == JS(c) }
// the last entry that names a control wins
function Entry(es: seq<J>, c: string): J
  decreases |es|
{
  if |es| == 0 then JU else if Names(es[|es| - 1], c) then es[|es| - 1] else Entry(es[..|es| - 1], c)
}
predicate Receipted(e: J) { var h := Get(e, "receipt_hash"); h.JS? && |h.s| > 0 }
function StatusOf(e: J): string
{
  var v := Get(e, "evidence");
  if !(v.JA? && |v.xs| > 0) then "missing" else if exists i :: 0 <= i < |v.xs| && Receipted(v.xs[i]) then "receipt-backed" else "attestation-only"
}
function Rows(es: seq<J>, cs: seq<(string, string)>): seq<Row>
  decreases |cs|
  ensures |Rows(es, cs)| == |cs|
{
  if |cs| == 0 then [] else [Row(cs[0].0, cs[0].1, StatusOf(Entry(es, cs[0].0)))] + Rows(es, cs[1..])
}
function Count(rs: seq<Row>, s: string): int
  decreases |rs|
  ensures 0 <= Count(rs, s)
{
  if |rs| == 0 then 0 else (if rs[0].status == s then 1 else 0) + Count(rs[1..], s)
}
function Halves(rs: seq<Row>, p: string): int
  decreases |rs|
{
  if |rs| == 0 then 0 else (if rs[0].pillar != p then 0 else if rs[0].status == "receipt-backed" then 2 else if rs[0].status == "attestation-only" then 1 else 0) + Halves(rs[1..], p)
}
function Pillars(rs: seq<Row>): seq<KV>
{
  [KV("A", JNum(ShareOfFour(Halves(rs, "A")))), KV("B", JNum(ShareOfFour(Halves(rs, "B")))), KV("C", JNum(ShareOfFour(Halves(rs, "C")))), KV("D", JNum(ShareOfFour(Halves(rs, "D")))), KV("E", JNum(ShareOfFour(Halves(rs, "E")))), KV("F", JNum(ShareOfThree(Halves(rs, "F"))))]
}
predicate Statuses(rs: seq<Row>) { forall i :: 0 <= i < |rs| ==> rs[i].status == "missing" || rs[i].status == "receipt-backed" || rs[i].status == "attestation-only" }
lemma RowStatuses(es: seq<J>, cs: seq<(string, string)>)
  ensures Statuses(Rows(es, cs))
  decreases |cs|
{
  if |cs| > 0 { RowStatuses(es, cs[1..]); }
}
lemma Split(rs: seq<Row>)
  requires Statuses(rs)
  ensures Count(rs, "receipt-backed") + Count(rs, "attestation-only") + Count(rs, "missing") == |rs|
  decreases |rs|
{
  if |rs| > 0 {
    assert Statuses(rs[1..]);
    Split(rs[1..]);
  }
}
function RowSpec(pp: J): seq<Row> { if Current(pp) then Rows(Entries(pp), Controls) else [] }
predicate NeverRefused(o: Out) { !o.refused }
predicate VersionRule(pp: J, o: Out) { o.aiuc1_version == Version(pp) }
predicate MismatchRule(pp: J, o: Out) { o.version_mismatch <==> !Current(pp) }
predicate RowRule(pp: J, o: Out) { o.per_control == RowSpec(pp) }
predicate PillarRule(pp: J, o: Out) { o.per_pillar_coverage == (if Current(pp) then Pillars(RowSpec(pp)) else []) }
predicate OverallRule(pp: J, o: Out) { o.overall_coverage == (if Current(pp) then JNum(ShareOfAll(2 * o.receipt_backed_count + o.attestation_only_count)) else JNum("0")) }
predicate ReceiptRule(o: Out) { o.receipt_backed_count == Count(o.per_control, "receipt-backed") }
predicate AttestRule(o: Out) { o.attestation_only_count == Count(o.per_control, "attestation-only") }
predicate MissingRule(o: Out) { o.missing_count == Count(o.per_control, "missing") }
predicate InsufficientRule(pp: J, o: Out) { o.insufficient_evidence == (if Current(pp) then JB(|Entries(pp)| == 0) else JU) }
predicate CountsAddUp(o: Out) { o.receipt_backed_count + o.attestation_only_count + o.missing_count == |o.per_control| }
predicate FullScopeOrNothing(o: Out) { |o.per_control| == (if o.version_mismatch then 0 else o.automatable_scope) }

lemma WitnessShares()
  ensures ShareOfFour(8) == "1" && ShareOfThree(0) == "0" && ShareOfAll(46) == "1" && |Controls| == 23
{ }
lemma WitnessStatus()
  ensures StatusOf(JU) == "missing" && StatusOf(JO([KV("evidence", JA([JN]))])) == "attestation-only"
{ }

method TwinCompute(pp: J) returns (o: Out)
  ensures !o.refused
  ensures o.aiuc1_version == Version(pp)
  ensures o.version_mismatch <==> !Current(pp)
  ensures o.per_control == RowSpec(pp)
  ensures o.per_pillar_coverage == (if Current(pp) then Pillars(RowSpec(pp)) else [])
  ensures o.overall_coverage == (if Current(pp) then JNum(ShareOfAll(2 * o.receipt_backed_count + o.attestation_only_count)) else JNum("0"))
  ensures o.receipt_backed_count == Count(o.per_control, "receipt-backed")
  ensures o.attestation_only_count == Count(o.per_control, "attestation-only")
  ensures o.missing_count == Count(o.per_control, "missing")
  ensures o.procedural_controls_out_of_scope == 26
  ensures o.automatable_scope == 23
  ensures o.insufficient_evidence == (if Current(pp) then JB(|Entries(pp)| == 0) else JU)
  ensures o.receipt_backed_count + o.attestation_only_count + o.missing_count == |o.per_control|
  ensures |o.per_control| == (if o.version_mismatch then 0 else o.automatable_scope)
{
  var cur := Current(pp);
  var rows := RowSpec(pp);
  RowStatuses(Entries(pp), Controls);
  Split(rows);
  var r := Count(rows, "receipt-backed");
  var a := Count(rows, "attestation-only");
  var m := Count(rows, "missing");
  if cur {
    o := Out(false, Version(pp), false, rows, Pillars(rows), JNum(ShareOfAll(2 * r + a)), r, a, m, 26, 23, JB(|Entries(pp)| == 0));
  } else {
    o := Out(false, Version(pp), true, rows, [], JNum("0"), r, a, m, 26, 23, JU);
  }
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert NeverRefused(o);
  assert VersionRule(pp, o);
  assert MismatchRule(pp, o);
  assert RowRule(pp, o);
  assert PillarRule(pp, o);
  assert OverallRule(pp, o);
  assert ReceiptRule(o);
  assert AttestRule(o);
  assert MissingRule(o);
  assert o.procedural_controls_out_of_scope == 26;
  assert o.automatable_scope == 23;
  assert InsufficientRule(pp, o);
  assert CountsAddUp(o);
  assert FullScopeOrNothing(o);
}
