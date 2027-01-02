// Target: art-202-tdmrep-reservation-builder
//
// Model of compute(pp) over exact values. NO float types anywhere. The inputs are
// the raw pp fields, type-tagged by the twin driver; every cleaning, default and
// decision of kernel.mjs compute() is made here.
//

// JNum carries String(x); JOther is undefined, null, objects and every other type.
datatype JV = JBool(b: bool) | JNum(text: seq<char>) | JStr(s: seq<char>) | JOther

datatype Option = None | Some(value: seq<char>)
datatype Rule = Rule(location: seq<char>, tdm_reservation: int, tdm_policy: Option)
datatype Check = Check(check: seq<char>, pass: bool, detail: seq<char>)

const TDMREP_SPEC: seq<char> := "https://www.w3.org/community/reports/tdmrep/CG-FINAL-tdmrep-20240202/"
const AIPREF_SPEC: seq<char> := "https://datatracker.ietf.org/doc/draft-ietf-aipref-attach/"

// The set shared by String.prototype.trim and the regex class \s.
function IsWs(c: char): bool
{
  var n := c as int;
  (9 <= n <= 13) || n == 32 || n == 160 || n == 5760 || (8192 <= n <= 8202) || n == 8232 || n == 8233 || n == 8239 || n == 8287 || n == 12288 || n == 65279
}

function HasWs(s: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then false else IsWs(s[0]) || HasWs(s[1..])
}

function TrimStart(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsWs(s[0]) then TrimStart(s[1..]) else s
}

function TrimEnd(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsWs(s[|s| - 1]) then TrimEnd(s[..|s| - 1]) else s
}

// typeof v === 'string' ? v.trim() : ''
function Cleaned(v: JV): seq<char>
{
  if v.JStr? then TrimEnd(TrimStart(v.s)) else ""
}

function Location(v: JV): seq<char>
  ensures |Location(v)| > 0
{
  if |Cleaned(v)| > 0 then Cleaned(v) else "/"
}

function Reserved(v: JV): bool
{
  !(v == JBool(false) || v == JNum("0") || v == JStr("0"))
}

function UrlValid(u: seq<char>): bool
{
  if |u| == 0 then true
  else if 8 <= |u| && u[0..8] == "https://" && 8 < |u| && !HasWs(u) then true
  else if 7 <= |u| && u[0..7] == "http://" && 7 < |u| && !HasWs(u) then true
  else false
}

datatype Out = Out(
  tdm_reservation: int,
  location: seq<char>,
  policy_url: seq<char>,
  iscc_ref: seq<char>,
  content_usage_header: seq<char>,
  meta_tag_html: seq<char>,
  reservation_pass: bool,
  loc_pass: bool,
  url_pass: bool,
  all_pass: bool,
  tdmrep_spec: seq<char>,
  aipref_spec: seq<char>,
  tdmrep_json: seq<Rule>,
  iscc_out: Option,
  schema_checks: seq<Check>
)

lemma HasWsEmpty()
  ensures !HasWs("")
{
}

lemma UrlValidEmpty()
  ensures UrlValid("")
{
}

lemma UrlValidHasHttpPrefix(u: seq<char>)
  requires UrlValid(u) && |u| > 0
  ensures (7 <= |u| && u[0..7] == "http://") || (8 <= |u| && u[0..8] == "https://")
{
}

method TwinCompute(reserved: JV, location: JV, policy_url: JV, iscc_ref: JV) returns (o: Out)
  // SPEC S1
  ensures o.tdm_reservation == (if reserved == JBool(false) || reserved == JNum("0") || reserved == JStr("0") then 0 else 1)
  // SPEC S2
  ensures o.location == Location(location)
  // SPEC S3
  ensures o.policy_url == Cleaned(policy_url)
  // SPEC S4
  ensures o.iscc_ref == Cleaned(iscc_ref)
  // SPEC S5
  ensures o.content_usage_header == (if Reserved(reserved) then "tdm-reservation: 1" else "tdm-reservation: 0") + (if |Cleaned(policy_url)| > 0 then "\ntdm-policy: " + Cleaned(policy_url) else "")
  // SPEC S6
  ensures o.meta_tag_html == (if Reserved(reserved) then "<meta name=\"tdm-reservation\" content=\"1\">" else "<meta name=\"tdm-reservation\" content=\"0\">") + (if |Cleaned(policy_url)| > 0 then "\n<meta name=\"tdm-policy\" content=\"" + Cleaned(policy_url) + "\">" else "")
  // SPEC S7
  ensures o.reservation_pass == true
  // SPEC S8
  ensures o.loc_pass == (Location(location)[0] == '/')
  // SPEC S9
  ensures o.url_pass == UrlValid(Cleaned(policy_url))
  // SPEC S10
  ensures o.all_pass == (Location(location)[0] == '/' && UrlValid(Cleaned(policy_url)))
  // SPEC S11
  ensures o.tdmrep_spec == TDMREP_SPEC
  // SPEC S12
  ensures o.aipref_spec == AIPREF_SPEC
  // Output arrays and nullable field, stated as relations between output fields
  ensures o.tdmrep_json == [Rule(o.location, o.tdm_reservation, if |o.policy_url| > 0 then Some(o.policy_url) else None)]
  ensures o.iscc_out == (if |o.iscc_ref| > 0 then Some(o.iscc_ref) else None)
  ensures |o.schema_checks| == 3 && o.schema_checks[0] == Check("reservation_value", o.reservation_pass, "tdm-reservation: " + (if o.tdm_reservation == 1 then "1 (rights reserved)" else "0 (not reserved)"))
  ensures |o.schema_checks| == 3 && o.schema_checks[1] == Check("location_format", o.loc_pass, (if o.loc_pass then "location valid: " else "location must start with /; got: ") + o.location)
  ensures |o.schema_checks| == 3 && o.schema_checks[2] == Check("policy_url_format", o.url_pass, if |o.policy_url| == 0 then "policy_url not provided (optional)" else (if o.url_pass then "policy_url valid http(s): " else "policy_url not a valid http(s) URL: ") + o.policy_url)
  // Independent of the body's helpers
  ensures o.all_pass <==> forall i :: 0 <= i < |o.schema_checks| ==> o.schema_checks[i].pass
{
  var res: bool := Reserved(reserved);
  var tdm: int := if res then 1 else 0;
  var loc: seq<char> := Location(location);
  var purl: seq<char> := Cleaned(policy_url);
  var iscc: seq<char> := Cleaned(iscc_ref);
  var locPass: bool := loc[0] == '/';
  var urlPass: bool := UrlValid(purl);
  var num: seq<char> := if res then "1" else "0";
  var hdr: seq<char> := "tdm-reservation: " + num + (if |purl| > 0 then "\ntdm-policy: " + purl else "");
  var meta: seq<char> := "<meta name=\"tdm-reservation\" content=\"" + num + "\">" + (if |purl| > 0 then "\n<meta name=\"tdm-policy\" content=\"" + purl + "\">" else "");
  var rules := [Rule(loc, tdm, if |purl| > 0 then Some(purl) else None)];
  var checks := [
    Check("reservation_value", true, "tdm-reservation: " + num + " (" + (if res then "rights reserved" else "not reserved") + ")"),
    Check("location_format", locPass, if locPass then "location valid: " + loc else "location must start with /; got: " + loc),
    Check("policy_url_format", urlPass, if |purl| > 0 then (if urlPass then "policy_url valid http(s): " + purl else "policy_url not a valid http(s) URL: " + purl) else "policy_url not provided (optional)")
  ];
  o := Out(tdm, loc, purl, iscc, hdr, meta, true, locPass, urlPass, locPass && urlPass, TDMREP_SPEC, AIPREF_SPEC, rules, if |iscc| > 0 then Some(iscc) else None, checks);
}

method TwinComputeFull(reserved: JV, location: JV, policy_url: JV, iscc_ref: JV) returns (o: Out)
{
  o := TwinCompute(reserved, location, policy_url, iscc_ref);
}

method AssertSpec(reserved: JV, location: JV, policy_url: JV, iscc_ref: JV)
{
  var o := TwinCompute(reserved, location, policy_url, iscc_ref);
  assert o.tdm_reservation == (if reserved == JBool(false) || reserved == JNum("0") || reserved == JStr("0") then 0 else 1);
  assert o.location == Location(location);
  assert o.policy_url == Cleaned(policy_url);
  assert o.iscc_ref == Cleaned(iscc_ref);
  assert o.content_usage_header == (if Reserved(reserved) then "tdm-reservation: 1" else "tdm-reservation: 0") + (if |Cleaned(policy_url)| > 0 then "\ntdm-policy: " + Cleaned(policy_url) else "");
  assert o.meta_tag_html == (if Reserved(reserved) then "<meta name=\"tdm-reservation\" content=\"1\">" else "<meta name=\"tdm-reservation\" content=\"0\">") + (if |Cleaned(policy_url)| > 0 then "\n<meta name=\"tdm-policy\" content=\"" + Cleaned(policy_url) + "\">" else "");
  assert o.reservation_pass == true;
  assert o.loc_pass == (Location(location)[0] == '/');
  assert o.url_pass == UrlValid(Cleaned(policy_url));
  assert o.all_pass == (Location(location)[0] == '/' && UrlValid(Cleaned(policy_url)));
  assert o.tdmrep_spec == TDMREP_SPEC;
  assert o.aipref_spec == AIPREF_SPEC;
  assert o.tdmrep_json == [Rule(o.location, o.tdm_reservation, if |o.policy_url| > 0 then Some(o.policy_url) else None)];
  assert o.iscc_out == (if |o.iscc_ref| > 0 then Some(o.iscc_ref) else None);
  assert |o.schema_checks| == 3 && o.schema_checks[0] == Check("reservation_value", o.reservation_pass, "tdm-reservation: " + (if o.tdm_reservation == 1 then "1 (rights reserved)" else "0 (not reserved)"));
  assert |o.schema_checks| == 3 && o.schema_checks[1] == Check("location_format", o.loc_pass, (if o.loc_pass then "location valid: " else "location must start with /; got: ") + o.location);
  assert |o.schema_checks| == 3 && o.schema_checks[2] == Check("policy_url_format", o.url_pass, if |o.policy_url| == 0 then "policy_url not provided (optional)" else (if o.url_pass then "policy_url valid http(s): " else "policy_url not a valid http(s) URL: ") + o.policy_url);
  assert o.all_pass <==> forall i :: 0 <= i < |o.schema_checks| ==> o.schema_checks[i].pass;
}

method AssertEmptyVector()
{
  var o := TwinCompute(JOther, JOther, JOther, JOther);
  UrlValidEmpty();
  HasWsEmpty();
  assert o.tdm_reservation == 1;
  assert o.location == "/";
  assert o.content_usage_header == "tdm-reservation: 1";
  assert o.meta_tag_html == "<meta name=\"tdm-reservation\" content=\"1\">";
  assert o.reservation_pass;
  assert o.loc_pass;
  assert o.url_pass;
  assert o.all_pass;
  assert o.iscc_ref == "";
}
