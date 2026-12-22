// Target: art-157-emir-lifecycle-event-validator. Model of compute(pp).output_payload.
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

// String(v): arrays join their elements (null becomes empty), objects give [object Object],
// and an object with its own toString key (not callable after JSON.parse) throws.
predicate BadString(v: J)
  decreases v
{
  match v
  case JO(kvs) => exists i :: 0 <= i < |kvs| && kvs[i].k == "toString"
  case JA(xs) => exists i :: 0 <= i < |xs| && BadString(xs[i])
  case _ => false
}
function Str(v: J): string
  decreases v, 0
{
  match v
  case JU => "undefined"
  case JN => "null"
  case JB(b) => if b then "true" else "false"
  case JNum(s) => s
  case JS(s) => s
  case JA(xs) => Join(xs)
  case JO(_) => "[object Object]"
}
function Join(xs: seq<J>): string
  decreases xs, 1
{
  if |xs| == 0 then "" else
  var head := if Nullish(xs[0]) then "" else Str(xs[0]);
  if |xs| == 1 then head else head + "," + Join(xs[1..])
}

datatype Out = Out(refused: bool, action_legal: bool, action_type: J, prior_state: J, allowed: seq<string>)
// the property names every JavaScript object inherits; looking one up gives something with no includes method
const Inherited: seq<string> := ["constructor", "__proto__", "toString", "valueOf", "hasOwnProperty", "isPrototypeOf", "propertyIsEnumerable", "toLocaleString", "__defineGetter__", "__defineSetter__", "__lookupGetter__", "__lookupSetter__"]
function Prior(pp: J): J { Get(pp, "prior_state") }
function Key(pp: J): string
{
  if Prior(pp).JU? then "undefined" else if BadString(Prior(pp)) then "" else Str(Prior(pp))
}
predicate Throws(pp: J) { Nullish(pp) || BadString(Prior(pp)) || Key(pp) in Inherited }
function Listed(k: string): seq<string>
{
  if k == "none" then ["New", "Position"]
  else if k == "open" then ["Modify", "Correct", "Valuation", "Terminate", "Error"]
  else if k == "terminated" then ["Revive", "Correct", "Error"]
  else []
}
predicate In(v: J, l: seq<string>) { v.JS? && v.s in l }
predicate RefusedNoInput(pp: J, o: Out) { Nullish(pp) ==> o.refused }
predicate RefusedBadState(pp: J, o: Out) { BadString(Prior(pp)) ==> o.refused }
predicate RefusedInherited(pp: J, o: Out) { Key(pp) in Inherited ==> o.refused }
predicate AcceptedOtherwise(pp: J, o: Out) { o.refused ==> Throws(pp) }
predicate ActionEcho(pp: J, o: Out) { o.action_type == OrNull(Get(pp, "action_type")) }
predicate StateEcho(pp: J, o: Out) { o.prior_state == OrNull(Prior(pp)) }
predicate LegalRule(pp: J, o: Out) { o.action_legal <==> In(Get(pp, "action_type"), Listed(Key(pp))) }
predicate NoneCase(pp: J, o: Out) { Key(pp) == "none" ==> o.allowed == ["New", "Position"] }
predicate OpenCase(pp: J, o: Out) { Key(pp) == "open" ==> o.allowed == ["Modify", "Correct", "Valuation", "Terminate", "Error"] }
predicate TerminatedCase(pp: J, o: Out) { Key(pp) == "terminated" ==> o.allowed == ["Revive", "Correct", "Error"] }
predicate OtherCase(pp: J, o: Out) { Key(pp) != "none" && Key(pp) != "open" && Key(pp) != "terminated" ==> o.allowed == [] }
predicate LegalIffListed(o: Out) { o.action_legal <==> In(o.action_type, o.allowed) }
predicate NothingListedNothingLegal(o: Out) { |o.allowed| == 0 ==> !o.action_legal }

lemma WitnessListed()
  ensures "New" in Listed("none") && "Revive" in Listed("terminated") && |Listed("x")| == 0
{ }
lemma WitnessIn()
  ensures In(JS("New"), ["New"]) && !In(JN, ["New"])
{ }

method TwinCompute(pp: J) returns (o: Out)
  ensures Nullish(pp) ==> o.refused
  ensures BadString(Prior(pp)) ==> o.refused
  ensures Key(pp) in Inherited ==> o.refused
  ensures o.refused ==> Throws(pp)
  ensures o.action_type == OrNull(Get(pp, "action_type"))
  ensures o.prior_state == OrNull(Prior(pp))
  ensures o.action_legal <==> In(Get(pp, "action_type"), Listed(Key(pp)))
  ensures Key(pp) == "none" ==> o.allowed == ["New", "Position"]
  ensures Key(pp) == "open" ==> o.allowed == ["Modify", "Correct", "Valuation", "Terminate", "Error"]
  ensures Key(pp) == "terminated" ==> o.allowed == ["Revive", "Correct", "Error"]
  ensures Key(pp) != "none" && Key(pp) != "open" && Key(pp) != "terminated" ==> o.allowed == []
  ensures o.action_legal <==> In(o.action_type, o.allowed)
  ensures |o.allowed| == 0 ==> !o.action_legal
  ensures |o.allowed| <= 5
{
  var allowed := Listed(Key(pp));
  var legal := In(Get(pp, "action_type"), allowed);
  o := Out(Throws(pp), legal, OrNull(Get(pp, "action_type")), OrNull(Prior(pp)), allowed);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert RefusedNoInput(pp, o);
  assert RefusedBadState(pp, o);
  assert RefusedInherited(pp, o);
  assert AcceptedOtherwise(pp, o);
  assert ActionEcho(pp, o);
  assert StateEcho(pp, o);
  assert LegalRule(pp, o);
  assert NoneCase(pp, o);
  assert OpenCase(pp, o);
  assert TerminatedCase(pp, o);
  assert OtherCase(pp, o);
  assert LegalIffListed(o);
  assert NothingListedNothingLegal(o);
  assert |o.allowed| <= 5;
}
