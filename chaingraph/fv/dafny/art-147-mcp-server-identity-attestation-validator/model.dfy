// Target: art-147-mcp-server-identity-attestation-validator. Model of compute(pp).output_payload.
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

datatype Out = Out(refused: bool, identity_valid: bool, has_subject: bool, has_issuer: bool, has_server_info: bool, attested: bool, missing: seq<string>)
const M1: string := "WELL_KNOWN_PATH"
const M2: string := "SUBJECT"
const M3: string := "ISSUER"
const M4: string := "SERVER_INFO"
const M5: string := "ATTESTATION"
function Identity(pp: J): J { Def(Get(pp, "identity"), JO([])) }
predicate Throws(pp: J) { Nullish(pp) || Identity(pp).JN? }
predicate PathOk(pp: J) { Get(pp, "well_known_path") == JS("/.well-known/mcp-server-identity") }
predicate NonEmpty(pp: J, f: string) { var v := Get(Identity(pp), f); v.JS? && |v.s| > 0 }
predicate ServerInfo(pp: J) { var s := Get(Identity(pp), "serverInfo"); Truthy(s) && Truthy(Get(s, "name")) && Truthy(Get(s, "version")) }
predicate Attested(pp: J) { !Nullish(Get(Identity(pp), "attestation")) && Get(pp, "signature_valid") != JB(false) }
function MissingList(p: bool, s: bool, i: bool, v: bool, a: bool): seq<string>
{
  (if p then [] else [M1]) + (if s then [] else [M2]) + (if i then [] else [M3]) + (if v then [] else [M4]) + (if a then [] else [M5])
}
function MissingSpec(pp: J): seq<string> { if Throws(pp) then [] else MissingList(PathOk(pp), NonEmpty(pp, "subject"), NonEmpty(pp, "issuer"), ServerInfo(pp), Attested(pp)) }

lemma DistinctPath()
  ensures M1 != M2 && M1 != M3 && M1 != M4 && M1 != M5
{ }
lemma WitnessNoneMissing()
  ensures MissingList(true, true, true, true, true) == []
{ }
lemma WitnessAllMissing()
  ensures MissingList(false, false, false, false, false) == [M1, M2, M3, M4, M5]
{ }

method TwinCompute(pp: J) returns (o: Out)
  ensures o.refused <==> Throws(pp)
  ensures o.identity_valid <==> (!Throws(pp) && PathOk(pp) && NonEmpty(pp, "subject") && NonEmpty(pp, "issuer") && ServerInfo(pp) && Attested(pp))
  ensures o.has_subject <==> (!Throws(pp) && NonEmpty(pp, "subject"))
  ensures o.has_issuer <==> (!Throws(pp) && NonEmpty(pp, "issuer"))
  ensures o.has_server_info <==> (!Throws(pp) && ServerInfo(pp))
  ensures o.attested <==> (!Throws(pp) && Attested(pp))
  ensures o.missing == MissingSpec(pp)
{
  var t := Throws(pp);
  var p := PathOk(pp);
  var s := !t && NonEmpty(pp, "subject");
  var i := !t && NonEmpty(pp, "issuer");
  var v := !t && ServerInfo(pp);
  var a := !t && Attested(pp);
  var valid := ((((!t && p) && s) && i) && v) && a;
  var missing := if t then [] else MissingList(p, s, i, v, a);
  DistinctPath();
  o := Out(t, valid, s, i, v, a, missing);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert o.refused <==> Throws(pp);
  assert o.identity_valid <==> (!Throws(pp) && PathOk(pp) && NonEmpty(pp, "subject") && NonEmpty(pp, "issuer") && ServerInfo(pp) && Attested(pp));
  assert o.has_subject <==> (!Throws(pp) && NonEmpty(pp, "subject"));
  assert o.has_issuer <==> (!Throws(pp) && NonEmpty(pp, "issuer"));
  assert o.has_server_info <==> (!Throws(pp) && ServerInfo(pp));
  assert o.attested <==> (!Throws(pp) && Attested(pp));
  assert o.missing == MissingSpec(pp);
}
