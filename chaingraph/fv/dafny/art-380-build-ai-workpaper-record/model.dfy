// Target: art-380-build-ai-workpaper-record
// Dafny model. Model of compute(pp)'s output_payload over exact values.
// All inputs are POST-NORMALISATION: the driver applies _str(...).trim() and
// .toLowerCase() where the kernel does. NO float types anywhere.
// Strings are seq<char>, nullable strings are OptStr, the optional HA record
// is OptHa, the ten check flags are bool. No numeric computed field exists.

datatype OptStr = NoStr | Str(s: seq<char>)

datatype OptHa = NoHa | Ha(
  role: seq<char>,
  subject_hash: seq<char>,
  identity_id: seq<char>,
  reason_code: seq<char>,
  has_timestamp: bool,
  timestamp: seq<char>
)

const DEFAULT_STATEMENT: seq<char> := "I have reviewed the referenced tool identity, execution hash, and declared limitations for this engagement."
const NOTICE: seq<char> := "This record carries no client or personnel identity beyond a declared reviewer role and an engagement identifier the caller controls. Real reviewer identity stays off-platform."
const DISCLAIMER: seq<char> := "This is an evidence format, not an audit opinion. It does not assert PCAOB or AICPA endorsement, or that the referenced engagement complies with any standard -- it is designed to satisfy the documentation elements (tool identity, inputs/outputs, limitations, sign-off) described in the cited standard reference. The declared reviewer sign-off becomes a countersigned record only once an OPTIONAL section-16 eddsa-jcs-2022 signature is applied to this emitted artifact."

predicate hexChar(c: char)
{
  ('0' <= c && c <= '9') || ('a' <= c && c <= 'f')
}

function allHex(s: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then true else hexChar(s[0]) && allHex(s[1..])
}

function isHex64(s: seq<char>): bool
{
  |s| == 64 && allHex(s)
}

function isSha256Digest(s: seq<char>): bool
{
  if |s| == 71 then (s[0..7] == "sha256:" && isHex64(s[7..])) else false
}

predicate validClass(s: seq<char>)
{
  s == "bit-exact" || s == "replayable" || s == "seeded-stochastic" || s == "estimated" || s == "deterministic"
}

predicate validHaRole(s: seq<char>)
{
  s == "preparer" || s == "reviewer" || s == "approver" || s == "attestor" || s == "submitter" || s == "model_owner" || s == "compliance_officer" || s == "examiner"
}

function haRoleFor(s: seq<char>): seq<char>
{
  if validHaRole(s) then s else "reviewer"
}

datatype Out = Out(
  tid: OptStr,
  tver: OptStr,
  kdig: OptStr,
  ehash: OptStr,
  genat: OptStr,
  detclass: OptStr,
  conventions: OptStr,
  revrole: OptStr,
  revstmt: OptStr,
  engid: OptStr,
  repperiod: OptStr,
  stdref: OptStr,
  prevhash: OptStr,
  harec: OptHa,
  c0: bool,
  c1: bool,
  c2: bool,
  c3: bool,
  c4: bool,
  c5: bool,
  c6: bool,
  c7: bool,
  c8: bool,
  c9: bool,
  allvalid: bool,
  notice: seq<char>,
  disclaimer: seq<char>
)

lemma HexHelpers()
  ensures hexChar('a') && hexChar('0') && !hexChar('g') && !hexChar('A')
  ensures allHex("")
  ensures allHex("0a9f")
  ensures !allHex("0g9f")
  ensures !isHex64("abc")
  ensures !isSha256Digest("not-a-digest")
  ensures !isSha256Digest("sha256:abc")
{
}

lemma ClassHelpers()
  ensures validClass("deterministic") && validClass("estimated")
  ensures !validClass("bogus")
  ensures haRoleFor("approver") == "approver"
  ensures haRoleFor("bogus") == "reviewer"
  ensures haRoleFor("") == "reviewer"
{
}

method TwinCompute(
  tool_id_in: seq<char>, tool_version_in: seq<char>, exec_hash_in: seq<char>,
  kernel_digest_in: seq<char>, generated_at_in: seq<char>, det_class_in: seq<char>,
  conventions_in: seq<char>, standard_ref_in: seq<char>, engagement_id_in: seq<char>,
  reporting_period_in: seq<char>, reviewer_role_in: seq<char>, reviewer_statement_in: seq<char>,
  previous_hash_in: seq<char>, reviewer_identity_in: seq<char>, reviewer_ha_role_in: seq<char>
) returns (o: Out)
  // SPEC S1
  ensures o.c0 == (|tool_id_in| > 0)
  // SPEC S2
  ensures o.c1 == (|tool_version_in| > 0)
  // SPEC S3
  ensures o.c2 == isHex64(exec_hash_in)
  // SPEC S4
  ensures o.c3 == isSha256Digest(kernel_digest_in)
  // SPEC S5
  ensures o.c4 == validClass(det_class_in)
  // SPEC S6
  ensures o.c5 == (|conventions_in| > 0)
  // SPEC S7
  ensures o.c6 == (|standard_ref_in| > 0)
  // SPEC S8
  ensures o.c7 == (|engagement_id_in| > 0)
  // SPEC S9
  ensures o.c8 == (|reviewer_role_in| > 0)
  // SPEC S10
  ensures o.c9 == (|previous_hash_in| == 0 || isHex64(previous_hash_in))
  // SPEC S11
  ensures o.allvalid == (o.c0 && o.c1 && o.c2 && o.c3 && o.c4 && o.c5 && o.c6 && o.c7 && o.c8 && o.c9)
  // SPEC S12
  ensures o.tid == (if o.allvalid then Str(tool_id_in) else NoStr)
  // SPEC S13
  ensures o.tver == (if o.allvalid then Str(tool_version_in) else NoStr)
  // SPEC S14
  ensures o.kdig == (if o.allvalid then Str(kernel_digest_in) else NoStr)
  // SPEC S15
  ensures o.ehash == (if o.allvalid then Str(exec_hash_in) else NoStr)
  // SPEC S16
  ensures o.genat == (if o.allvalid && |generated_at_in| > 0 then Str(generated_at_in) else NoStr)
  // SPEC S17
  ensures o.detclass == (if o.allvalid then Str(det_class_in) else NoStr)
  // SPEC S18
  ensures o.conventions == (if o.allvalid then Str(conventions_in) else NoStr)
  // SPEC S19
  ensures o.revrole == (if o.allvalid then Str(reviewer_role_in) else NoStr)
  // SPEC S20
  ensures o.revstmt == (if o.allvalid then Str(reviewer_statement_in) else NoStr)
  // SPEC S21
  ensures o.engid == (if o.allvalid then Str(engagement_id_in) else NoStr)
  // SPEC S22
  ensures o.repperiod == (if o.allvalid && |reporting_period_in| > 0 then Str(reporting_period_in) else NoStr)
  // SPEC S23
  ensures o.stdref == (if o.allvalid then Str(standard_ref_in) else NoStr)
  // SPEC S24
  ensures o.prevhash == (if o.allvalid && |previous_hash_in| > 0 then Str(previous_hash_in) else NoStr)
  // SPEC S25
  ensures o.harec == (if o.allvalid && |reviewer_identity_in| > 0 then Ha(haRoleFor(reviewer_ha_role_in), exec_hash_in, reviewer_identity_in, reviewer_statement_in, |generated_at_in| > 0, generated_at_in) else NoHa)
  // SPEC S26
  ensures o.notice == NOTICE
  // SPEC S27
  ensures o.disclaimer == DISCLAIMER
  // CANDIDATE S28
  ensures (o.harec != NoHa) ==> o.allvalid
{
  var c0 := |tool_id_in| > 0;
  var c1 := |tool_version_in| > 0;
  var c2 := isHex64(exec_hash_in);
  var c3 := isSha256Digest(kernel_digest_in);
  var c4 := validClass(det_class_in);
  var c5 := |conventions_in| > 0;
  var c6 := |standard_ref_in| > 0;
  var c7 := |engagement_id_in| > 0;
  var c8 := |reviewer_role_in| > 0;
  var c9 := |previous_hash_in| == 0 || isHex64(previous_hash_in);
  var av := c0 && c1 && c2 && c3 && c4 && c5 && c6 && c7 && c8 && c9;
  var ha: OptHa := NoHa;
  if av && |reviewer_identity_in| > 0 {
    ha := Ha(haRoleFor(reviewer_ha_role_in), exec_hash_in, reviewer_identity_in,
             reviewer_statement_in, |generated_at_in| > 0, generated_at_in);
  }
  var tid: OptStr := if av then Str(tool_id_in) else NoStr;
  var tver: OptStr := if av then Str(tool_version_in) else NoStr;
  var kdig: OptStr := if av then Str(kernel_digest_in) else NoStr;
  var ehash: OptStr := if av then Str(exec_hash_in) else NoStr;
  var genat: OptStr := if av && |generated_at_in| > 0 then Str(generated_at_in) else NoStr;
  var dc: OptStr := if av then Str(det_class_in) else NoStr;
  var conv: OptStr := if av then Str(conventions_in) else NoStr;
  var rr: OptStr := if av then Str(reviewer_role_in) else NoStr;
  var rs: OptStr := if av then Str(reviewer_statement_in) else NoStr;
  var eid: OptStr := if av then Str(engagement_id_in) else NoStr;
  var rp: OptStr := if av && |reporting_period_in| > 0 then Str(reporting_period_in) else NoStr;
  var sr: OptStr := if av then Str(standard_ref_in) else NoStr;
  var ph: OptStr := if av && |previous_hash_in| > 0 then Str(previous_hash_in) else NoStr;
  o := Out(tid, tver, kdig, ehash, genat, dc, conv, rr, rs, eid, rp, sr, ph, ha,
           c0, c1, c2, c3, c4, c5, c6, c7, c8, c9, av, NOTICE, DISCLAIMER);
}

method AssertSpec(
  tool_id_in: seq<char>, tool_version_in: seq<char>, exec_hash_in: seq<char>,
  kernel_digest_in: seq<char>, generated_at_in: seq<char>, det_class_in: seq<char>,
  conventions_in: seq<char>, standard_ref_in: seq<char>, engagement_id_in: seq<char>,
  reporting_period_in: seq<char>, reviewer_role_in: seq<char>, reviewer_statement_in: seq<char>,
  previous_hash_in: seq<char>, reviewer_identity_in: seq<char>, reviewer_ha_role_in: seq<char>
)
{
  var o := TwinCompute(tool_id_in, tool_version_in, exec_hash_in, kernel_digest_in,
                       generated_at_in, det_class_in, conventions_in, standard_ref_in,
                       engagement_id_in, reporting_period_in, reviewer_role_in,
                       reviewer_statement_in, previous_hash_in, reviewer_identity_in,
                       reviewer_ha_role_in);
  assert o.c0 == (|tool_id_in| > 0);
  assert o.c1 == (|tool_version_in| > 0);
  assert o.c2 == isHex64(exec_hash_in);
  assert o.c3 == isSha256Digest(kernel_digest_in);
  assert o.c4 == validClass(det_class_in);
  assert o.c5 == (|conventions_in| > 0);
  assert o.c6 == (|standard_ref_in| > 0);
  assert o.c7 == (|engagement_id_in| > 0);
  assert o.c8 == (|reviewer_role_in| > 0);
  assert o.c9 == (|previous_hash_in| == 0 || isHex64(previous_hash_in));
  assert o.allvalid == (o.c0 && o.c1 && o.c2 && o.c3 && o.c4 && o.c5 && o.c6 && o.c7 && o.c8 && o.c9);
  assert o.tid == (if o.allvalid then Str(tool_id_in) else NoStr);
  assert o.tver == (if o.allvalid then Str(tool_version_in) else NoStr);
  assert o.kdig == (if o.allvalid then Str(kernel_digest_in) else NoStr);
  assert o.ehash == (if o.allvalid then Str(exec_hash_in) else NoStr);
  assert o.genat == (if o.allvalid && |generated_at_in| > 0 then Str(generated_at_in) else NoStr);
  assert o.detclass == (if o.allvalid then Str(det_class_in) else NoStr);
  assert o.conventions == (if o.allvalid then Str(conventions_in) else NoStr);
  assert o.revrole == (if o.allvalid then Str(reviewer_role_in) else NoStr);
  assert o.revstmt == (if o.allvalid then Str(reviewer_statement_in) else NoStr);
  assert o.engid == (if o.allvalid then Str(engagement_id_in) else NoStr);
  assert o.repperiod == (if o.allvalid && |reporting_period_in| > 0 then Str(reporting_period_in) else NoStr);
  assert o.stdref == (if o.allvalid then Str(standard_ref_in) else NoStr);
  assert o.prevhash == (if o.allvalid && |previous_hash_in| > 0 then Str(previous_hash_in) else NoStr);
  assert o.harec == (if o.allvalid && |reviewer_identity_in| > 0 then Ha(haRoleFor(reviewer_ha_role_in), exec_hash_in, reviewer_identity_in, reviewer_statement_in, |generated_at_in| > 0, generated_at_in) else NoHa);
  assert o.notice == NOTICE;
  assert o.disclaimer == DISCLAIMER;
  assert (o.harec != NoHa) ==> o.allvalid;
  HexHelpers();
  ClassHelpers();
}
