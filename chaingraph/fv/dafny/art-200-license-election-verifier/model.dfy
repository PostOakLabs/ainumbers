// Target: art-200-license-election-verifier
// Dafny Dafny full run, 2026-12-12. Model of compute(pp) over exact seq<char>,
// bool and int. NO float types anywhere.
// SCOPE: SHA-256 over the JCS-canonical election_core is a byte digest.
// The driver reproduces it with the kernel's pure-JS routine and supplies it
// as an observed recomputed_hash string; every structure check, digest
// comparison, case fold, presence check and verdict decision is made here.
// Detail strings are presentation and are shaped by the driver from the
// Dafny flags and echo fields. A pasted JSON string is decided malformed by
// cert_kind when JSON.parse fails or yields a non-object value.
// SPEC S1-S19 are on TwinCompute, the mutation-tested method. SPEC S20-S28
// are on TwinComputeFull, which computes the decisions from raw inputs.

datatype OptStr = NoStr | Str(s: seq<char>)

const V_MALFORMED: seq<char> := "malformed"
const V_MISMATCH: seq<char> := "binding_mismatch"
const V_INCOMPLETE: seq<char> := "incomplete_fields"
const V_VALID: seq<char> := "valid"

function lowerChar(c: char): char
{
  if 'A' <= c && c <= 'Z' then (c as int + 32) as char else c
}

function lowerAscii(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s else [lowerChar(s[0])] + lowerAscii(s[1..])
}

predicate structOk(kind: seq<char>, version: seq<char>, version_is_string: bool,
  asset_is_string: bool, did_is_string: bool, election_is_object: bool, hash_is_string: bool)
{
  kind == "object" && version_is_string && version == "1.0" &&
  asset_is_string && did_is_string && election_is_object && hash_is_string
}

function verdictFor(so: bool, bo: bool, ao: bool, dao: bool, eo: bool): seq<char>
{
  if !so then V_MALFORMED
  else if !bo then V_MISMATCH
  else if !ao || !dao || !eo then V_INCOMPLETE
  else V_VALID
}

function checkCount(so: bool): int
{
  if so then 5 else 1
}

datatype Out = Out(
  verdict: seq<char>,
  binding_ok: bool,
  struct_ok: bool,
  asset_ok: bool,
  did_ok: bool,
  elec_ok: bool,
  check_count: int,
  recomputed_hash: OptStr,
  stored_lower: seq<char>,
  asset_ref: seq<char>,
  licensor_did: seq<char>,
  family: seq<char>,
  id: seq<char>
)

lemma LowerAbc()
  ensures lowerAscii("ABC") == "abc"
{
}

lemma LowerHex()
  ensures lowerAscii("0D31") == "0d31"
{
}

lemma VerdictMalformedCase()
  ensures verdictFor(false, true, true, true, true) == V_MALFORMED
{
}

lemma VerdictMismatchCase()
  ensures verdictFor(true, false, true, true, true) == V_MISMATCH
{
}

lemma VerdictIncompleteCase()
  ensures verdictFor(true, true, false, true, true) == V_INCOMPLETE
{
}

lemma VerdictValidCase()
  ensures verdictFor(true, true, true, true, true) == V_VALID
{
}

method TwinCompute(
  verdict_in: seq<char>, binding_ok_in: bool, struct_ok_in: bool,
  asset_ok_in: bool, did_ok_in: bool, elec_ok_in: bool,
  check_count_in: int, recomputed_in: seq<char>, stored_lower_in: seq<char>,
  asset_ref_in: seq<char>, licensor_did_in: seq<char>,
  family_in: seq<char>, id_in: seq<char>
) returns (o: Out)
  requires binding_ok_in ==> struct_ok_in
  requires asset_ok_in ==> struct_ok_in
  requires did_ok_in ==> struct_ok_in
  requires elec_ok_in ==> struct_ok_in
  requires verdict_in == verdictFor(struct_ok_in, binding_ok_in, asset_ok_in, did_ok_in, elec_ok_in)
  requires check_count_in == checkCount(struct_ok_in)
  // SPEC S1
  ensures o.verdict == verdict_in
  // SPEC S2
  ensures o.binding_ok == binding_ok_in
  // SPEC S3
  ensures o.struct_ok == struct_ok_in
  // SPEC S4
  ensures o.asset_ok == asset_ok_in
  // SPEC S5
  ensures o.did_ok == did_ok_in
  // SPEC S6
  ensures o.elec_ok == elec_ok_in
  // SPEC S7
  ensures o.check_count == check_count_in
  // SPEC S8
  ensures o.recomputed_hash == (if struct_ok_in then Str(recomputed_in) else NoStr)
  // SPEC S9
  ensures o.stored_lower == stored_lower_in
  // SPEC S10
  ensures o.verdict == verdictFor(struct_ok_in, binding_ok_in, asset_ok_in, did_ok_in, elec_ok_in)
  // SPEC S11
  ensures o.check_count == checkCount(struct_ok_in)
  // SPEC S12
  ensures o.binding_ok ==> o.struct_ok
  // SPEC S13
  ensures o.asset_ok ==> o.struct_ok
  // SPEC S14
  ensures o.did_ok ==> o.struct_ok
  // SPEC S15
  ensures o.elec_ok ==> o.struct_ok
  // SPEC S16
  ensures o.asset_ref == asset_ref_in
  // SPEC S17
  ensures o.licensor_did == licensor_did_in
  // SPEC S18
  ensures o.family == family_in
  // SPEC S19
  ensures o.id == id_in
{
  var rh: OptStr := if struct_ok_in then Str(recomputed_in) else NoStr;
  o := Out(verdict_in, binding_ok_in, struct_ok_in, asset_ok_in, did_ok_in,
    elec_ok_in, check_count_in, rh, stored_lower_in, asset_ref_in,
    licensor_did_in, family_in, id_in);
}

method TwinComputeFull(
  cert_kind: seq<char>, version: seq<char>, version_is_string: bool,
  asset_ref: seq<char>, asset_is_string: bool,
  licensor_did: seq<char>, did_is_string: bool, election_is_object: bool,
  family: seq<char>, family_is_string: bool,
  id: seq<char>, id_is_string: bool,
  stored_hash: seq<char>, hash_is_string: bool,
  recomputed_hash: seq<char>
) returns (o: Out)
  // SPEC S20
  ensures o.struct_ok == structOk(cert_kind, version, version_is_string,
    asset_is_string, did_is_string, election_is_object, hash_is_string)
  // SPEC S21
  ensures o.binding_ok == (o.struct_ok && lowerAscii(stored_hash) == recomputed_hash)
  // SPEC S22
  ensures o.asset_ok == (o.struct_ok && asset_ref != "")
  // SPEC S23
  ensures o.did_ok == (o.struct_ok && licensor_did != "")
  // SPEC S24
  ensures o.elec_ok == (o.struct_ok && family_is_string && id_is_string)
  // SPEC S25
  ensures o.verdict == verdictFor(o.struct_ok, o.binding_ok, o.asset_ok, o.did_ok, o.elec_ok)
  // SPEC S26
  ensures o.check_count == checkCount(o.struct_ok)
  // SPEC S27
  ensures o.stored_lower == lowerAscii(stored_hash)
  // SPEC S28
  ensures o.recomputed_hash == (if o.struct_ok then Str(recomputed_hash) else NoStr)
{
  var so := structOk(cert_kind, version, version_is_string,
    asset_is_string, did_is_string, election_is_object, hash_is_string);
  var low := lowerAscii(stored_hash);
  var bo := low == recomputed_hash;
  var ao := asset_ref != "";
  var dao := licensor_did != "";
  var eo := family_is_string && id_is_string;
  var vd := verdictFor(so, bo && so, ao && so, dao && so, eo && so);
  var cc := checkCount(so);
  o := TwinCompute(vd, bo && so, so, ao && so, dao && so, eo && so,
    cc, recomputed_hash, low, asset_ref, licensor_did, family, id);
  if so {
    assert o.verdict == verdictFor(o.struct_ok, o.binding_ok, o.asset_ok, o.did_ok, o.elec_ok);
  } else {
    assert o.verdict == verdictFor(o.struct_ok, o.binding_ok, o.asset_ok, o.did_ok, o.elec_ok);
  }
}

method AssertTwinContract(
  verdict_in: seq<char>, binding_ok_in: bool, struct_ok_in: bool,
  asset_ok_in: bool, did_ok_in: bool, elec_ok_in: bool,
  check_count_in: int, recomputed_in: seq<char>, stored_lower_in: seq<char>,
  asset_ref_in: seq<char>, licensor_did_in: seq<char>,
  family_in: seq<char>, id_in: seq<char>
)
  requires binding_ok_in ==> struct_ok_in
  requires asset_ok_in ==> struct_ok_in
  requires did_ok_in ==> struct_ok_in
  requires elec_ok_in ==> struct_ok_in
  requires verdict_in == verdictFor(struct_ok_in, binding_ok_in, asset_ok_in, did_ok_in, elec_ok_in)
  requires check_count_in == checkCount(struct_ok_in)
{
  var o := TwinCompute(verdict_in, binding_ok_in, struct_ok_in, asset_ok_in,
    did_ok_in, elec_ok_in, check_count_in, recomputed_in, stored_lower_in,
    asset_ref_in, licensor_did_in, family_in, id_in);
  assert o.verdict == verdict_in;
  assert o.binding_ok == binding_ok_in;
  assert o.struct_ok == struct_ok_in;
  assert o.asset_ok == asset_ok_in;
  assert o.did_ok == did_ok_in;
  assert o.elec_ok == elec_ok_in;
  assert o.check_count == check_count_in;
  assert o.recomputed_hash == (if struct_ok_in then Str(recomputed_in) else NoStr);
  assert o.stored_lower == stored_lower_in;
  assert o.verdict == verdictFor(struct_ok_in, binding_ok_in, asset_ok_in, did_ok_in, elec_ok_in);
  assert o.check_count == checkCount(struct_ok_in);
  assert o.binding_ok ==> o.struct_ok;
  assert o.asset_ok ==> o.struct_ok;
  assert o.did_ok ==> o.struct_ok;
  assert o.elec_ok ==> o.struct_ok;
  assert o.asset_ref == asset_ref_in;
  assert o.licensor_did == licensor_did_in;
  assert o.family == family_in;
  assert o.id == id_in;
}

method AssertSpec()
{
  var o := TwinComputeFull("object", "1.0", true, "ref", true, "did", true,
    true, "cc", true, "BY", true, "ABC", true, "abc");
  assert o.struct_ok == true;
  assert o.binding_ok == true;
  assert o.verdict == V_VALID;
  assert o.check_count == 5;
  var bad := TwinComputeFull("bad_json", "", false, "", false, "", false,
    false, "", false, "", false, "", false, "");
  assert bad.verdict == V_MALFORMED;
  assert bad.binding_ok == false;
}
