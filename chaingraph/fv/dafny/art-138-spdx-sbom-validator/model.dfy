// Model of the SPDX document check: version string, document id, packages with
// missing name, version or location, and relationships.
// compliance_flags and the hash are not modelled.
// A number is carried as its JavaScript String() form and only tested for zero or echoed.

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
predicate SEq(a: J, b: J) { !a.JA? && !a.JO? && a == b }
function Def(v: J, d: J): J { if v.JU? then d else v }
function OrNull(v: J): J { if Nullish(v) then JN else v }

datatype Pkg = Pkg(hasName: bool, hasVersionInfo: bool, hasDlLoc: bool, purlFlags: seq<bool>)
function DigitsOnly(t: seq<char>): bool
{ if |t| == 0 then true else '0' <= t[0] && t[0] <= '9' && DigitsOnly(t[1..]) }
function IsSpdxVersionString(s: seq<char>): bool
{
  |s| >= 8 && s[0] == 'S' && s[1] == 'P' && s[2] == 'D' && s[3] == 'X'
  && s[4] == '-' && (s[5] == '2' || s[5] == '3') && s[6] == '.'
  && DigitsOnly(s[7..])
}
function SomePurl(fs: seq<bool>): bool
{ if |fs| == 0 then false else fs[0] || SomePurl(fs[1..]) }
function PkgIncomplete(p: Pkg): bool
{ !(p.hasName && p.hasVersionInfo && (p.hasDlLoc || SomePurl(p.purlFlags))) }
function MissingIndices(pkgs: seq<Pkg>, i: int): seq<int>
  requires 0 <= i <= |pkgs|
  decreases |pkgs| - i
{ if i == |pkgs| then [] else (if PkgIncomplete(pkgs[i]) then [i] else []) + MissingIndices(pkgs, i + 1) }
datatype Out = Out(refused: bool, sbom_valid: bool, format: string, spdx_version: J, package_count: int, packages_missing_version: seq<int>, has_relationships: bool)

function Sbom(pp: J): J { Def(Get(pp, "sbom"), JO([])) }
predicate Throws(pp: J) { Nullish(pp) || Sbom(pp).JN? }
function ArrayOf(v: J): seq<J> { if v.JA? then v.xs else [] }
function RefFlags(rs: seq<J>): seq<bool>
  decreases |rs|
{
  if |rs| == 0 then [] else [Truthy(rs[0]) && Get(rs[0], "referenceType") == JS("purl")] + RefFlags(rs[1..])
}
function PkgOf(p: J): Pkg
{
  Pkg(Truthy(p) && Truthy(Get(p, "name")), Truthy(p) && Truthy(Get(p, "versionInfo")), Truthy(p) && Truthy(Get(p, "downloadLocation")), RefFlags(ArrayOf(Get(p, "externalRefs"))))
}
function PkgsOf(ps: seq<J>): seq<Pkg>
  decreases |ps|
{
  if |ps| == 0 then [] else [PkgOf(ps[0])] + PkgsOf(ps[1..])
}
function Packages(pp: J): seq<Pkg> { if Throws(pp) then [] else PkgsOf(ArrayOf(Get(Sbom(pp), "packages"))) }
predicate VersionOk(pp: J) { var v := Get(Sbom(pp), "spdxVersion"); !Throws(pp) && v.JS? && IsSpdxVersionString(v.s) }
predicate DocIdOk(pp: J) { var d := Get(Sbom(pp), "SPDXID"); !Throws(pp) && d.JS? && |d.s| > 0 }
predicate HasRels(pp: J) { !Throws(pp) && |ArrayOf(Get(Sbom(pp), "relationships"))| > 0 }
function VersionSpec(pp: J): J { if Throws(pp) then JN else OrNull(Get(Sbom(pp), "spdxVersion")) }

method TwinCompute(pp: J) returns (o: Out)
  ensures o.refused <==> Throws(pp)
  ensures o.sbom_valid == (VersionOk(pp) && DocIdOk(pp) && o.package_count > 0 && |MissingIndices(Packages(pp), 0)| == 0 && o.has_relationships)
  ensures o.format == "SPDX"
  ensures o.spdx_version == VersionSpec(pp)
  ensures o.package_count == |Packages(pp)|
  ensures o.packages_missing_version == MissingIndices(Packages(pp), 0)
  ensures o.has_relationships == HasRels(pp)
  ensures forall k :: 0 <= k < |Packages(pp)| ==> (k in o.packages_missing_version <==> PkgIncomplete(Packages(pp)[k]))
{
  var ps := Packages(pp);
  var missing := MissingIndices(ps, 0);
  var rels := HasRels(pp);
  var valid := VersionOk(pp) && DocIdOk(pp) && |ps| > 0 && |missing| == 0 && rels;
  MissingIndicesSuffix(ps, 0);
  o := Out(Throws(pp), valid, "SPDX", VersionSpec(pp), |ps|, missing, rels);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert o.refused <==> Throws(pp);
  assert o.sbom_valid == (VersionOk(pp) && DocIdOk(pp) && o.package_count > 0 && |MissingIndices(Packages(pp), 0)| == 0 && o.has_relationships);
  assert o.format == "SPDX";
  assert o.spdx_version == VersionSpec(pp);
  assert o.package_count == |Packages(pp)|;
  assert o.packages_missing_version == MissingIndices(Packages(pp), 0);
  assert o.has_relationships == HasRels(pp);
  assert forall k :: 0 <= k < |Packages(pp)| ==> (k in o.packages_missing_version <==> PkgIncomplete(Packages(pp)[k]));
}

lemma MissingIndicesSuffix(pkgs: seq<Pkg>, i: int)
  requires 0 <= i <= |pkgs|
  ensures forall j :: j in MissingIndices(pkgs, i) <==> (i <= j < |pkgs| && PkgIncomplete(pkgs[j]))
  decreases |pkgs| - i
{
  if i == |pkgs| {
    assert MissingIndices(pkgs, i) == [];
    assert forall j: int :: !(j in []);
  } else {
    MissingIndicesSuffix(pkgs, i + 1);
    var t := MissingIndices(pkgs, i + 1);
    assert forall j :: j in t <==> (i + 1 <= j < |pkgs| && PkgIncomplete(pkgs[j]));
    if PkgIncomplete(pkgs[i]) {
      assert MissingIndices(pkgs, i) == [i] + t;
      assert forall j :: j in ([i] + t) <==> (j in [i] || j in t);
      assert forall j :: j in [i] <==> j == i;
    } else {
      assert MissingIndices(pkgs, i) == [] + t;
      assert forall j :: j in ([] + t) <==> (j in [] || j in t);
      assert forall j: int :: !(j in []);
    }
  }
}
lemma MissingIndicesMembership(pkgs: seq<Pkg>, k: int)
  requires 0 <= k < |pkgs|
  ensures k in MissingIndices(pkgs, 0) <==> PkgIncomplete(pkgs[k])
{
  MissingIndicesSuffix(pkgs, 0);
  assert k in MissingIndices(pkgs, 0) <==> (0 <= k < |pkgs| && PkgIncomplete(pkgs[k]));
}
lemma MissingIndicesEmptyIff(pkgs: seq<Pkg>, i: int)
  requires 0 <= i <= |pkgs|
  ensures |MissingIndices(pkgs, i)| == 0 <==> (forall k | i <= k < |pkgs| :: !PkgIncomplete(pkgs[k]))
  decreases |pkgs| - i
{
  MissingIndicesSuffix(pkgs, i);
  if forall k | i <= k < |pkgs| :: !PkgIncomplete(pkgs[k]) {
    assert forall j :: !(j in MissingIndices(pkgs, i));
    assert |MissingIndices(pkgs, i)| == 0 <==> MissingIndices(pkgs, i) == [];
    assert MissingIndices(pkgs, i) == [];
  } else {
    var k :| i <= k < |pkgs| && PkgIncomplete(pkgs[k]);
    assert k in MissingIndices(pkgs, i);
    assert |MissingIndices(pkgs, i)| > 0;
  }
}
