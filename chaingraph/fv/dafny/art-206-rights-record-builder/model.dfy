// Target: art-206-rights-record-builder
// Dafny model. Model of compute(pp) over exact seq<char>, int and bool.
// NO float types anywhere. Nullable strings are OptStr with NoStr meaning the
// kernel's null. The SHA-256 record_hash is a byte digest, computed by the
// driver with the exact same pure-JS routine and echoed, not modelled here.
// What the kernel DECIDES is the five checks, their restricted conjunction,
// and the normalized rights_row; those are pinned here.

datatype OptStr = NoStr | Str(s: seq<char>)

function nullable(s: seq<char>): OptStr
{
  if |s| > 0 then Str(s) else NoStr
}

datatype Out = Out(
  licensor_present: bool,
  licensee_present: bool,
  asset_ref_present: bool,
  license_id_present: bool,
  term_ok: bool,
  all_pass: bool,
  asset_ref: OptStr,
  licensor: OptStr,
  licensee: OptStr,
  license_id: OptStr,
  territory: seq<char>,
  term_years: int,
  renewal: seq<char>,
  rv_copy: bool,
  rv_display: bool,
  rv_commercial: bool,
  rv_exclusive: bool,
  rv_modify: bool,
  rv_sublicense: bool,
  rv_share_alike: bool,
  rv_attribution: bool,
  rv_revocable: bool
)

lemma NullableEmpty()
  ensures nullable("") == NoStr
{
}

lemma NullableNonempty()
  ensures nullable("x") == Str("x")
{
}

lemma AllPassNeedsThree(lp: bool, nep: bool, tok: bool)
  ensures (lp && nep && tok) ==> lp
  ensures (lp && nep && tok) ==> nep
  ensures (lp && nep && tok) ==> tok
{
}

method TwinCompute(
  licensor: seq<char>, licensee: seq<char>, asset_ref: seq<char>, license_id: seq<char>,
  territory: seq<char>, term_years: int, renewal: seq<char>,
  rv_copy: bool, rv_display: bool, rv_commercial: bool, rv_exclusive: bool, rv_modify: bool,
  rv_sublicense: bool, rv_share_alike: bool, rv_attribution: bool, rv_revocable: bool
) returns (o: Out)
  // SPEC S1
  ensures o.licensor_present == (|licensor| > 0)
  // SPEC S2
  ensures o.licensee_present == (|licensee| > 0)
  // SPEC S3
  ensures o.asset_ref_present == (|asset_ref| > 0)
  // SPEC S4
  ensures o.license_id_present == (|license_id| > 0)
  // SPEC S5
  ensures o.term_ok == (term_years > 0)
  // SPEC S6
  ensures o.all_pass == (o.licensor_present && o.licensee_present && o.term_ok)
  // SPEC S7
  ensures o.asset_ref == nullable(asset_ref)
  // SPEC S8
  ensures o.licensor == nullable(licensor)
  // SPEC S9
  ensures o.licensee == nullable(licensee)
  // SPEC S10
  ensures o.license_id == nullable(license_id)
  // SPEC S11
  ensures o.territory == territory
  // SPEC S12
  ensures o.term_years == term_years
  // SPEC S13
  ensures o.renewal == renewal
  // SPEC S14
  ensures o.rv_copy == rv_copy
  // SPEC S15
  ensures o.rv_display == rv_display
  // SPEC S16
  ensures o.rv_commercial == rv_commercial
  // SPEC S17
  ensures o.rv_exclusive == rv_exclusive
  // SPEC S18
  ensures o.rv_modify == rv_modify
  // SPEC S19
  ensures o.rv_sublicense == rv_sublicense
  // SPEC S20
  ensures o.rv_share_alike == rv_share_alike
  // SPEC S21
  ensures o.rv_attribution == rv_attribution
  // SPEC S22
  ensures o.rv_revocable == rv_revocable
  // CANDIDATE S23
  ensures !o.term_ok ==> !o.all_pass
{
  var lp := |licensor| > 0;
  var nep := |licensee| > 0;
  var ap := |asset_ref| > 0;
  var lip := |license_id| > 0;
  var tok := term_years > 0;
  AllPassNeedsThree(lp, nep, tok);
  o := Out(lp, nep, ap, lip, tok, lp && nep && tok,
           nullable(asset_ref), nullable(licensor), nullable(licensee), nullable(license_id),
           territory, term_years, renewal,
           rv_copy, rv_display, rv_commercial, rv_exclusive, rv_modify,
           rv_sublicense, rv_share_alike, rv_attribution, rv_revocable);
}

method AssertSpec(
  licensor: seq<char>, licensee: seq<char>, asset_ref: seq<char>, license_id: seq<char>,
  territory: seq<char>, term_years: int, renewal: seq<char>,
  rv_copy: bool, rv_display: bool, rv_commercial: bool, rv_exclusive: bool, rv_modify: bool,
  rv_sublicense: bool, rv_share_alike: bool, rv_attribution: bool, rv_revocable: bool
)
{
  var o := TwinCompute(licensor, licensee, asset_ref, license_id, territory, term_years, renewal,
                       rv_copy, rv_display, rv_commercial, rv_exclusive, rv_modify,
                       rv_sublicense, rv_share_alike, rv_attribution, rv_revocable);
  assert o.licensor_present == (|licensor| > 0);
  assert o.licensee_present == (|licensee| > 0);
  assert o.asset_ref_present == (|asset_ref| > 0);
  assert o.license_id_present == (|license_id| > 0);
  assert o.term_ok == (term_years > 0);
  assert o.all_pass == (o.licensor_present && o.licensee_present && o.term_ok);
  assert o.asset_ref == nullable(asset_ref);
  assert o.licensor == nullable(licensor);
  assert o.licensee == nullable(licensee);
  assert o.license_id == nullable(license_id);
  assert o.territory == territory;
  assert o.term_years == term_years;
  assert o.renewal == renewal;
  assert o.rv_copy == rv_copy;
  assert o.rv_display == rv_display;
  assert o.rv_commercial == rv_commercial;
  assert o.rv_exclusive == rv_exclusive;
  assert o.rv_modify == rv_modify;
  assert o.rv_sublicense == rv_sublicense;
  assert o.rv_share_alike == rv_share_alike;
  assert o.rv_attribution == rv_attribution;
  assert o.rv_revocable == rv_revocable;
  NullableEmpty();
  NullableNonempty();
  var empty := TwinCompute("", "", "", "", "Worldwide", 0, "none",
                           false, false, false, false, false, false, false, false, false);
  assert empty.all_pass == false;
  assert empty.asset_ref == NoStr;
  var full := TwinCompute("Alice Corp", "Bob LLC", "ipfs://x", "CC-BY-4.0", "USA", 3, "none",
                          true, true, false, false, true, false, false, true, false);
  assert full.all_pass == true;
  assert full.rv_copy == true;
}
