// Target: art-313-traiga-exposure-assessor. Model of compute(pp).output_payload.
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

datatype Out = Out(refused: bool, traiga_applicable: bool, detected: bool, matched: seq<string>, statute_citation: string, penalty: int, cure_days: int)
const CITATION: string := "Tex. Bus. & Com. Code Ch. 552-553 (TRAIGA, HB 149), eff. 2026-01-01"
const Categories: seq<string> := ["intentional_self_harm_incitement", "intentional_violence_incitement", "intentional_illegal_activity_facilitation", "intentional_unlawful_discrimination", "csam_or_illegal_sexual_content", "child_impersonation_sexual_chat"]
function Uses(pp: J): seq<J> { var v := Get(pp, "asserted_use_flags"); if v.JA? then v.xs else [] }
predicate IsCategory(v: J) { v.JS? && v.s in Categories }
function Matched(us: seq<J>): seq<string>
  decreases |us|
  ensures |Matched(us)| <= |us|
  ensures forall i :: 0 <= i < |Matched(us)| ==> Matched(us)[i] in Categories
  ensures |Matched(us)| > 0 <==> exists i :: 0 <= i < |us| && IsCategory(us[i])
{
  if |us| == 0 then [] else
  assert forall i :: 1 <= i < |us| ==> us[i] == us[1..][i - 1];
  (if IsCategory(us[0]) then [us[0].s] else []) + Matched(us[1..])
}
predicate ApplicableRule(pp: J, o: Out) { o.traiga_applicable <==> Get(pp, "deploys_in_texas") == JB(true) }
predicate MatchedRule(pp: J, o: Out) { o.matched == Matched(Uses(pp)) }
predicate DetectedIffSomeMatched(o: Out) { o.detected <==> |o.matched| > 0 }
predicate DetectedIffSomeAsserted(pp: J, o: Out) { o.detected <==> exists i :: 0 <= i < |Uses(pp)| && IsCategory(Uses(pp)[i]) }
predicate OnlyCategories(o: Out) { forall i :: 0 <= i < |o.matched| ==> o.matched[i] in Categories }
predicate NoMoreThanAsserted(pp: J, o: Out) { |o.matched| <= |Uses(pp)| }

lemma WitnessCategory()
  ensures IsCategory(JS("csam_or_illegal_sexual_content")) && !IsCategory(JS("x")) && |Categories| == 6
{ }
lemma WitnessMatched()
  ensures |Matched([])| == 0
{ }

method TwinCompute(pp: J) returns (o: Out)
  ensures !o.refused
  ensures o.traiga_applicable <==> Get(pp, "deploys_in_texas") == JB(true)
  ensures o.matched == Matched(Uses(pp))
  ensures o.detected <==> |o.matched| > 0
  ensures o.detected <==> exists i :: 0 <= i < |Uses(pp)| && IsCategory(Uses(pp)[i])
  ensures forall i :: 0 <= i < |o.matched| ==> o.matched[i] in Categories
  ensures |o.matched| <= |Uses(pp)|
  ensures o.statute_citation == CITATION
  ensures o.penalty == 200000
  ensures o.cure_days == 60
{
  var matched := Matched(Uses(pp));
  o := Out(false, Get(pp, "deploys_in_texas") == JB(true), |matched| > 0, matched, CITATION, 200000, 60);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert !o.refused;
  assert ApplicableRule(pp, o);
  assert MatchedRule(pp, o);
  assert DetectedIffSomeMatched(o);
  assert DetectedIffSomeAsserted(pp, o);
  assert OnlyCategories(o);
  assert NoMoreThanAsserted(pp, o);
  assert o.statute_citation == CITATION;
  assert o.penalty == 200000;
  assert o.cure_days == 60;
}
