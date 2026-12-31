// Target: art-297-agentic-dispute-ce30-linter. Model of compute(pp).output_payload.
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

datatype Status = Present | Missing | Unbound
datatype Elem = Elem(element: string, status: Status)
datatype Out = Out(refused: bool, network: J, reason_code: J, per_element: seq<Elem>, ce30_prior_txn_test: string, ce30_readiness: string, missing_elements: seq<string>, insufficient_evidence: bool, not_a_win_prediction: string)
const NOTE: string := "Asserts that the supplied delegation, agent-identity, and fulfillment artifacts replay to this evidence bundle and, where supplied, meet the CE3.0 prior-transaction linkage test. Never a prediction of dispute outcome or a claim of Visa/Mastercard acceptance."
const E1: string := "authorization_at_delegation"
const E2: string := "agent_identity"
const E3: string := "fulfillment"
const E4: string := "prior_transaction_test"
function Dispute(pp: J): J { Get(pp, "dispute") }
function Evidence(pp: J): J { Get(pp, "evidence") }
function StrOrNull(v: J): J { if v.JS? then v else JN }
function Ref(pp: J): J { StrOrNull(Get(Dispute(pp), "transaction_ref")) }
function Eval(obj: J, ref: J): Status
{
  var d := Get(obj, "digest");
  if !(d.JS? && |d.s| > 0) then Missing else if StrOrNull(Get(obj, "bound_transaction_ref")) == ref then Present else Unbound
}
function Combine(a: Status, b: Status): Status
{
  if a == Present && b == Present then Present else if a == Missing && b == Missing then Missing else Unbound
}
function S1(pp: J): Status { Eval(Get(Evidence(pp), "ap2_mandate"), Ref(pp)) }
function S2(pp: J): Status { Combine(Eval(Get(Evidence(pp), "tap_signature"), Ref(pp)), Eval(Get(Evidence(pp), "agentic_token"), Ref(pp))) }
function S3(pp: J): Status { Eval(Get(Evidence(pp), "delivery_proof"), Ref(pp)) }
predicate Matching(t: J) { var m := Get(t, "matched_data_elements"); Truthy(t) && m.JA? && |m.xs| >= 2 }
function CountMatching(ts: seq<J>): int
  decreases |ts|
{
  if |ts| == 0 then 0 else CountMatching(ts[..|ts| - 1]) + (if Matching(ts[|ts| - 1]) then 1 else 0)
}
function PriorTest(pp: J): string
{
  var p := Get(Evidence(pp), "prior_transactions");
  if p.JA? && |p.xs| > 0 then (if CountMatching(p.xs) >= 2 then "pass" else "fail") else "not_applicable"
}
predicate AllPresent(pp: J) { S1(pp) == Present && S2(pp) == Present && S3(pp) == Present }
function Readiness(pp: J): string { if AllPresent(pp) && PriorTest(pp) != "fail" then "ready" else "gaps" }
function MissingList(a: bool, b: bool, c: bool, d: bool): seq<string> { (if a then [] else [E1]) + (if b then [] else [E2]) + (if c then [] else [E3]) + (if d then [] else [E4]) }
function MissingSpec(pp: J): seq<string> { MissingList(S1(pp) == Present, S2(pp) == Present, S3(pp) == Present, PriorTest(pp) != "fail") }
function Elements(pp: J): seq<Elem> { [Elem(E1, S1(pp)), Elem(E2, S2(pp)), Elem(E3, S3(pp))] }
predicate NeverRefused(o: Out) { !o.refused }
predicate NetworkRule(pp: J, o: Out) { o.network == StrOrNull(Get(Dispute(pp), "network")) }
predicate ReasonRule(pp: J, o: Out) { o.reason_code == StrOrNull(Get(Dispute(pp), "reason_code")) }
predicate InsufficientRule(pp: J, o: Out) { o.insufficient_evidence <==> (S1(pp) == Missing && S2(pp) == Missing && S3(pp) == Missing) }
predicate ElementRule(pp: J, o: Out) { o.per_element == Elements(pp) }
predicate NoContradiction(o: Out) { o.ce30_readiness == "ready" ==> |o.missing_elements| == 0 }

lemma Distinct()
  ensures E1 != E2 && E1 != E3 && E1 != E4 && E2 != E3 && E2 != E4 && E3 != E4
{ }
lemma WitnessCombine()
  ensures Combine(Present, Missing) == Unbound && Combine(Missing, Missing) == Missing && Eval(JN, JN) == Missing
{ }

method TwinCompute(pp: J) returns (o: Out)
  ensures !o.refused
  ensures o.network == StrOrNull(Get(Dispute(pp), "network"))
  ensures o.reason_code == StrOrNull(Get(Dispute(pp), "reason_code"))
  ensures o.per_element == Elements(pp)
  ensures |o.per_element| == 3
  ensures o.ce30_prior_txn_test == PriorTest(pp)
  ensures o.ce30_readiness == Readiness(pp)
  ensures o.missing_elements == MissingSpec(pp)
  ensures o.insufficient_evidence <==> (S1(pp) == Missing && S2(pp) == Missing && S3(pp) == Missing)
  ensures o.not_a_win_prediction == NOTE
  ensures o.ce30_readiness == "ready" ==> |o.missing_elements| == 0
{
  var a := S1(pp);
  var b := S2(pp);
  var c := S3(pp);
  var test := PriorTest(pp);
  var all := (a == Present && b == Present) && c == Present;
  var notFail := test != "fail";
  var ready := if all && notFail then "ready" else "gaps";
  var missing := MissingList(a == Present, b == Present, c == Present, notFail);
  var insufficient := (a == Missing && b == Missing) && c == Missing;
  o := Out(false, StrOrNull(Get(Dispute(pp), "network")), StrOrNull(Get(Dispute(pp), "reason_code")), Elements(pp), test, ready, missing, insufficient, NOTE);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert NeverRefused(o);
  assert NetworkRule(pp, o);
  assert ReasonRule(pp, o);
  assert ElementRule(pp, o);
  assert |o.per_element| == 3;
  assert o.ce30_prior_txn_test == PriorTest(pp);
  assert o.ce30_readiness == Readiness(pp);
  assert o.missing_elements == MissingSpec(pp);
  assert InsufficientRule(pp, o);
  assert o.not_a_win_prediction == NOTE;
  assert NoContradiction(o);
}
