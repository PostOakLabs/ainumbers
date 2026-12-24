// Target: art-115-dpp-data-carrier-validator. Model of compute(pp).output_payload.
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

datatype Out = Out(refused: bool, product_id: J, carrier_valid: bool, missing_elements: seq<string>, ontology_conformant: bool, ontology_version: J)
const Required: seq<string> := ["unique_product_identifier", "lookup_mechanism", "durability", "reparability", "recyclability", "carbon_footprint", "substances_of_concern"]
const Carriers: seq<string> := ["qr_gs1_digital_link", "datamatrix", "nfc", "rfid"]
function Elements(pp: J): J { Def(Get(pp, "elements"), JO([])) }
predicate Absent(pp: J, f: string) { var v := Get(Elements(pp), f); Nullish(v) || v == JS("") }
function Missing(pp: J, names: seq<string>): seq<string>
  decreases |names|
{
  if |names| == 0 then [] else (if Absent(pp, names[0]) then [names[0]] else []) + Missing(pp, names[1..])
}
predicate Throws(pp: J) { Nullish(pp) || Elements(pp).JN? }
predicate CarrierOk(pp: J) { var c := Get(pp, "data_carrier_type"); c.JS? && c.s in Carriers }
predicate IdPresent(pp: J) { var p := Get(pp, "product_id"); p.JS? && |p.s| > 0 }
function MissingSpec(pp: J): seq<string> { if Throws(pp) then [] else Missing(pp, Required) }
lemma MissingMembers(pp: J, names: seq<string>)
  ensures forall f :: f in Missing(pp, names) <==> (f in names && Absent(pp, f))
  decreases |names|
{
  if |names| > 0 {
    MissingMembers(pp, names[1..]);
    assert names == [names[0]] + names[1..];
  }
}

lemma WitnessNoNames(pp: J)
  ensures Missing(pp, []) == []
{ }
lemma WitnessCarrierList()
  ensures |Required| == 7 && |Carriers| == 4
{ }

method TwinCompute(pp: J) returns (o: Out)
  ensures o.refused <==> Throws(pp)
  ensures o.carrier_valid <==> (!Throws(pp) && CarrierOk(pp))
  ensures o.ontology_conformant <==> (!Throws(pp) && |Missing(pp, Required)| == 0 && CarrierOk(pp) && IdPresent(pp))
  ensures o.missing_elements == MissingSpec(pp)
  ensures !Throws(pp) ==> forall f :: f in Required ==> (f in o.missing_elements <==> Absent(pp, f))
  ensures o.product_id == OrNull(Get(pp, "product_id"))
  ensures o.ontology_version == OrNull(Get(pp, "ontology_version"))
{
  var t := Throws(pp);
  var missing := if t then [] else Missing(pp, Required);
  var carrier := !t && CarrierOk(pp);
  var idp := IdPresent(pp);
  var conform := ((!t && |missing| == 0) && carrier) && idp;
  MissingMembers(pp, Required);
  o := Out(t, OrNull(Get(pp, "product_id")), carrier, missing, conform, OrNull(Get(pp, "ontology_version")));
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert o.refused <==> Throws(pp);
  assert o.carrier_valid <==> (!Throws(pp) && CarrierOk(pp));
  assert o.ontology_conformant <==> (!Throws(pp) && |Missing(pp, Required)| == 0 && CarrierOk(pp) && IdPresent(pp));
  assert o.missing_elements == MissingSpec(pp);
  assert !Throws(pp) ==> forall f :: f in Required ==> (f in o.missing_elements <==> Absent(pp, f));
  assert o.product_id == OrNull(Get(pp, "product_id"));
  assert o.ontology_version == OrNull(Get(pp, "ontology_version"));
}
