// Target: art-135-cyclonedx-sbom-validator. Model of compute(pp).output_payload.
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

function Push<T>(a: seq<T>, x: T): seq<T> { a + [x] }
predicate InRange(i: int, n: int) { 0 <= i <= n }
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

datatype Out = Out(refused: bool, sbom_valid: bool, format: string, spec_version: J, component_count: int, components_missing_purl: seq<int>, has_dependencies: bool)
const Supported: seq<string> := ["1.4", "1.5", "1.6"]
function Sbom(pp: J): J { Def(Get(pp, "sbom"), JO([])) }
predicate Throws(pp: J) { Nullish(pp) || Sbom(pp).JN? || BadString(Get(Sbom(pp), "specVersion")) }
function Comps(pp: J): seq<J> { if Throws(pp) then [] else var c := Get(Sbom(pp), "components"); if c.JA? then c.xs else [] }
predicate Complete(c: J) { Truthy(c) && Truthy(Get(c, "name")) && Truthy(Get(c, "version")) && Truthy(Get(c, "purl")) }
function Gaps(cs: seq<J>, n: int): seq<int>
  requires 0 <= n <= |cs|
  decreases n
{
  if n == 0 then [] else Gaps(cs, n - 1) + (if Complete(cs[n - 1]) then [] else [n - 1])
}
ghost predicate NoneBad(cs: seq<J>, i: int, m: int) requires 0 <= i <= |cs| { m == 0 <==> forall k :: 0 <= k < i ==> Complete(cs[k]) }
lemma GapsShape(cs: seq<J>, n: int)
  requires 0 <= n <= |cs|
  ensures forall i :: i in Gaps(cs, n) <==> (0 <= i < n && !Complete(cs[i]))
  ensures |Gaps(cs, n)| <= n
  decreases n
{
  if n > 0 { GapsShape(cs, n - 1); }
}
predicate FormatOk(pp: J) { !Throws(pp) && Get(Sbom(pp), "bomFormat") == JS("CycloneDX") }
predicate SpecOk(pp: J) { !Throws(pp) && Str(Get(Sbom(pp), "specVersion")) in Supported }
predicate Deps(pp: J) { !Throws(pp) && var d := Get(Sbom(pp), "dependencies"); d.JA? && |d.xs| > 0 }
function VersionSpec(pp: J): J { if Throws(pp) then JN else OrNull(Get(Sbom(pp), "specVersion")) }

lemma WitnessSupported()
  ensures Str(JS("1.5")) in Supported && Str(JNum("1.4")) in Supported
{ }
lemma WitnessIncomplete()
  ensures !Complete(JN) && !Complete(JO([]))
{ }

method TwinCompute(pp: J) returns (o: Out)
  ensures o.refused <==> Throws(pp)
  ensures o.sbom_valid <==> (FormatOk(pp) && SpecOk(pp) && |Comps(pp)| > 0 && (forall i :: 0 <= i < |Comps(pp)| ==> Complete(Comps(pp)[i])) && Deps(pp))
  ensures o.has_dependencies <==> Deps(pp)
  ensures o.format == "CycloneDX"
  ensures o.spec_version == VersionSpec(pp)
  ensures o.component_count == |Comps(pp)|
  ensures o.components_missing_purl == Gaps(Comps(pp), |Comps(pp)|)
  ensures |o.components_missing_purl| <= o.component_count
  ensures forall i :: i in o.components_missing_purl <==> (0 <= i < |Comps(pp)| && !Complete(Comps(pp)[i]))
{
  var cs := Comps(pp);
  var n := |cs|;
  var gaps := [];
  var i := 0;
  while i < n
    invariant InRange(i, n)
    invariant gaps == Gaps(cs, i)
    invariant NoneBad(cs, i, |gaps|)
  {
    if !Complete(cs[i]) {
      gaps := Push(gaps, i);
    }
    i := i + 1;
  }
  GapsShape(cs, n);
  var f := FormatOk(pp);
  var s := SpecOk(pp);
  var d := Deps(pp);
  var valid := (((f && s) && n > 0) && |gaps| == 0) && d;
  o := Out(Throws(pp), valid, "CycloneDX", VersionSpec(pp), n, gaps, d);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert o.refused <==> Throws(pp);
  assert o.sbom_valid <==> (FormatOk(pp) && SpecOk(pp) && |Comps(pp)| > 0 && (forall i :: 0 <= i < |Comps(pp)| ==> Complete(Comps(pp)[i])) && Deps(pp));
  assert o.has_dependencies <==> Deps(pp);
  assert o.format == "CycloneDX";
  assert o.spec_version == VersionSpec(pp);
  assert o.component_count == |Comps(pp)|;
  assert o.components_missing_purl == Gaps(Comps(pp), |Comps(pp)|);
  assert |o.components_missing_purl| <= o.component_count;
  assert forall i :: i in o.components_missing_purl <==> (0 <= i < |Comps(pp)| && !Complete(Comps(pp)[i]));
}
