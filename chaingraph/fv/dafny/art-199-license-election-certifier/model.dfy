// Target: art-199-license-election-certifier
// Dafny model. Model of compute(pp) over exact seq<char> and bool.
// NO float types anywhere. The kernel has no numeric field; the SHA-256
// terms_hash is a byte digest, computed by the driver with the exact same
// pure-JS routine and echoed, not modelled here. What the kernel DECIDES is
// the four checks and their conjunction; those are pinned here. Normalization
// (trim, toLowerCase, non-string to empty) is done by the driver.

predicate knownFamily(s: seq<char>)
{
  s == "cc" || s == "cbe" || s == "pil" || s == "embedded"
}

datatype Out = Out(
  asset_ref_present: bool,
  licensor_present: bool,
  family_known: bool,
  id_present: bool,
  all_pass: bool,
  asset_ref: seq<char>,
  licensor_did: seq<char>,
  family: seq<char>,
  id: seq<char>
)

lemma KnownFamilyCc()
  ensures knownFamily("cc")
{
}

lemma KnownFamilyEmbedded()
  ensures knownFamily("embedded")
{
}

lemma EmptyFamilyUnknown()
  ensures !knownFamily("")
{
}

method TwinCompute(
  asset_ref: seq<char>, licensor_did: seq<char>, family: seq<char>, id: seq<char>
) returns (o: Out)
  // SPEC S1
  ensures o.asset_ref_present == (|asset_ref| > 0)
  // SPEC S2
  ensures o.licensor_present == (|licensor_did| > 0)
  // SPEC S3
  ensures o.family_known == knownFamily(family)
  // SPEC S4
  ensures o.id_present == (|id| > 0)
  // SPEC S5
  ensures o.all_pass == (o.asset_ref_present && o.licensor_present && o.family_known && o.id_present)
  // SPEC S6
  ensures o.asset_ref == asset_ref
  // SPEC S7
  ensures o.licensor_did == licensor_did
  // SPEC S8
  ensures o.family == family
  // SPEC S9
  ensures o.id == id
{
  var ap := |asset_ref| > 0;
  var lp := |licensor_did| > 0;
  var fk := knownFamily(family);
  var ip := |id| > 0;
  o := Out(ap, lp, fk, ip, ap && lp && fk && ip, asset_ref, licensor_did, family, id);
}

method AssertSpec(asset_ref: seq<char>, licensor_did: seq<char>, family: seq<char>, id: seq<char>)
{
  var o := TwinCompute(asset_ref, licensor_did, family, id);
  assert o.asset_ref_present == (|asset_ref| > 0);
  assert o.licensor_present == (|licensor_did| > 0);
  assert o.family_known == knownFamily(family);
  assert o.id_present == (|id| > 0);
  assert o.all_pass == (o.asset_ref_present && o.licensor_present && o.family_known && o.id_present);
  assert o.asset_ref == asset_ref;
  assert o.licensor_did == licensor_did;
  assert o.family == family;
  assert o.id == id;
  KnownFamilyCc();
  KnownFamilyEmbedded();
  EmptyFamilyUnknown();
  var empty := TwinCompute("", "", "", "");
  assert empty.asset_ref_present == false;
  assert empty.licensor_present == false;
  assert empty.family_known == false;
  assert empty.id_present == false;
  assert empty.all_pass == false;
  var full := TwinCompute("ref", "did:key:x", "cc", "CC-BY-4.0");
  assert full.all_pass == true;
}
