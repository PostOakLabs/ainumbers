datatype Opt<T> = Nil | Some(x: T)
// A JSON value. JU is JavaScript undefined (a missing key).
datatype J = JU | JN | JB(b: bool) | JNum(r: real) | JS(s: string) | JA(a: seq<J>) | JO(keys: seq<string>, v: map<string, J>)
function Get(j: J, k: string): J { if j.JO? && k in j.v then j.v[k] else JU }
datatype Out = Out(verified: bool, hash_match: bool, ts_consistent: bool, algo_match: bool)
datatype Result = TypeFault | Ok(d: Out)

predicate Truthy(v: J) { !(v.JU? || v.JN? || v == JB(false) || v == JS("") || v == JNum(0.0)) }
predicate Primitive(v: J) { !v.JA? && !v.JO? }
// JavaScript === on parsed JSON: two objects or arrays are never the same object.
predicate StrictEq(a: J, b: J) { Primitive(a) && Primitive(b) && a == b }
function Anchor(pp: J): J { Get(pp, "presented_anchor") }
function Claim(pp: J): J { Get(Anchor(pp), "timestamp_claim") }
// The destructuring default applies only when the key is missing.
function Expected(pp: J): J { if Get(pp, "expected_algorithm").JU? then JS("sha256") else Get(pp, "expected_algorithm") }
predicate HashMatch(pp: J) { Get(pp, "document_hash").JS? && Truthy(Anchor(pp)) && StrictEq(Get(Anchor(pp), "document_hash"), Get(pp, "document_hash")) }
predicate TsConsistent(pp: J) { Truthy(Get(pp, "presented_timestamp")) && Truthy(Anchor(pp)) && Truthy(Claim(pp)) && StrictEq(Get(Claim(pp), "timestamp"), Get(pp, "presented_timestamp")) }
predicate AlgoMatch(pp: J) { Truthy(Anchor(pp)) && Truthy(Claim(pp)) && StrictEq(Get(Claim(pp), "algorithm"), Expected(pp)) }
predicate Verified(hash: bool, ts: bool, algo: bool) { hash && ts && algo }

// Statements of the three comparisons, written from the inputs.
predicate HashStated(pp: J) { Get(pp, "document_hash").JS? && Get(Get(pp, "presented_anchor"), "document_hash") == Get(pp, "document_hash") }
predicate TsStated(pp: J) {
  var t := Get(pp, "presented_timestamp"); var c := Get(Get(pp, "presented_anchor"), "timestamp_claim");
  ((t.JS? && t.s != "") || t == JB(true) || (t.JNum? && t.r != 0.0)) && c.JO? && "timestamp" in c.v && c.v["timestamp"] == t
}
predicate AlgoStated(pp: J) {
  var e := Get(pp, "expected_algorithm"); var c := Get(Get(pp, "presented_anchor"), "timestamp_claim");
  c.JO? && "algorithm" in c.v && (if e.JU? then c.v["algorithm"] == JS("sha256") else !e.JA? && !e.JO? && c.v["algorithm"] == e)
}

method TwinCompute(pp: J) returns (o: Result)
  ensures o.TypeFault? <==> pp.JU? || pp.JN?
  ensures o.Ok? && o.d.hash_match ==> HashStated(pp)
  ensures o.Ok? && HashStated(pp) ==> o.d.hash_match
  ensures o.Ok? && o.d.ts_consistent ==> TsStated(pp)
  ensures o.Ok? && TsStated(pp) ==> o.d.ts_consistent
  ensures o.Ok? && o.d.algo_match ==> AlgoStated(pp)
  ensures o.Ok? && AlgoStated(pp) ==> o.d.algo_match
  ensures o.Ok? && o.d.verified ==> o.d.hash_match && o.d.ts_consistent && o.d.algo_match
  ensures o.Ok? && o.d.hash_match && o.d.ts_consistent && o.d.algo_match ==> o.d.verified
{
  if pp.JU? || pp.JN? { return TypeFault; }
  var h := HashMatch(pp);
  var t := TsConsistent(pp);
  var a := AlgoMatch(pp);
  o := Ok(Out(Verified(h, t, a), h, t, a));
}

lemma ExampleTruth()
  ensures !Truthy(JU) && !Truthy(JN) && !Truthy(JB(false)) && !Truthy(JS("")) && !Truthy(JNum(0.0)) && Truthy(JS("a")) && Truthy(JB(true))
  ensures StrictEq(JN, JN) && !StrictEq(JA([]), JA([])) && !StrictEq(JO([], map[]), JO([], map[])) && !StrictEq(JS("1"), JNum(1.0))
  ensures Verified(true, true, true) && !Verified(false, true, true) && !Verified(true, false, true) && !Verified(true, true, false)
  ensures Expected(JO([], map[])) == JS("sha256") && Expected(JO([], map["expected_algorithm" := JN])) == JN
{ }

method AssertSpec(pp: J)
{
  hide *;
  var o := TwinCompute(pp);
  assert o.TypeFault? <==> pp.JU? || pp.JN?;
  assert o.Ok? && o.d.hash_match ==> HashStated(pp);
  assert o.Ok? && HashStated(pp) ==> o.d.hash_match;
  assert o.Ok? && o.d.ts_consistent ==> TsStated(pp);
  assert o.Ok? && TsStated(pp) ==> o.d.ts_consistent;
  assert o.Ok? && o.d.algo_match ==> AlgoStated(pp);
  assert o.Ok? && AlgoStated(pp) ==> o.d.algo_match;
  assert o.Ok? && o.d.verified ==> o.d.hash_match && o.d.ts_consistent && o.d.algo_match;
  assert o.Ok? && o.d.hash_match && o.d.ts_consistent && o.d.algo_match ==> o.d.verified;
}
