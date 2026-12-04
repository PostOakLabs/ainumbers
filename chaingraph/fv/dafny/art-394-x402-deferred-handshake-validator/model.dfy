// Target: art-394-x402-deferred-handshake-validator
// Dafny model. Model of compute(pp) over exact int and seq<char> values.
// NO float types anywhere. The isHttpsUrl decision is modeled over the exact
// ASCII rules in the kernel. Component-name lowercasing, prior-id filtering,
// and id trim are driver-side abstractions passed in as booleans.

datatype Out = Out(
  verdict: seq<char>,
  score: int,
  errors: int,
  warnings: int,
  passes: int,
  total_findings: int,
  offer_findings: int,
  component_findings: int,
  continuity_findings: int,
  offer_errors: int,
  offer_passes: int,
  coverage_errors: int,
  continuity_errors: int,
  continuity_passes: int,
  scheme_ok: bool,
  id_valid: bool,
  url_ok: bool,
  has_ref: bool
)

function lowerChar(c: char): char
{
  var i := c as int;
  if i >= 65 && i <= 90 then (i + 32) as char else c
}

function lowerSeq(s: seq<char>): seq<char>
{
  if |s| == 0 then [] else [lowerChar(s[0])] + lowerSeq(s[1..])
}

function trimChar(c: char): bool
{
  c <= ' '
}

function trimLeft(s: seq<char>): seq<char>
{
  if |s| == 0 then s else if trimChar(s[0]) then trimLeft(s[1..]) else s
}

function trimRight(s: seq<char>): seq<char>
{
  if |s| == 0 then s else if trimChar(s[|s| - 1]) then trimRight(s[..|s| - 1]) else s
}

function trim(s: seq<char>): seq<char>
{
  trimRight(trimLeft(s))
}

function authorityEnd(s: seq<char>, i: int): int
  decreases |s| - i
{
  if i < 0 || i >= |s| then |s|
  else if s[i] == '/' || s[i] == '\\' || s[i] == '?' || s[i] == '#' then i
  else authorityEnd(s, i + 1)
}

function badAuthorityChar(c: char): bool
{
  var i := c as int;
  i <= 32 || i == 127 || c == '<' || c == '>' || c == '^' || c == '|'
}

function authorityOk(s: seq<char>, i: int, e: int): bool
  decreases e - i
{
  if i < 0 || i >= e || i >= |s| then true
  else if badAuthorityChar(s[i]) then false
  else authorityOk(s, i + 1, e)
}

function httpsTail(s: seq<char>): bool
{
  var e := authorityEnd(s, 8);
  e > 8 && authorityOk(s, 8, e)
}

function isHttpsUrlTrimmed(s: seq<char>): bool
{
  if |s| < 8 then false
  else if lowerSeq(s[0..5]) != "https" then false
  else if s[5] != ':' || s[6] != '/' || s[7] != '/' then false
  else httpsTail(s)
}

function isHttpsUrl(value: seq<char>): bool
{
  isHttpsUrlTrimmed(trim(value))
}

function clampScore(v: int): int
{
  if v < 0 then 0 else if v > 100 then 100 else v
}

lemma UrlNeedsAuthority(s: seq<char>)
  requires isHttpsUrlTrimmed(s)
  ensures |s| >= 8 && authorityEnd(s, 8) > 8
{
}

lemma UrlRejectsHttp(s: seq<char>)
  requires |s| >= 5 && lowerSeq(s[0..5]) == "http:"
  ensures !isHttpsUrlTrimmed(s)
{
}

lemma ShortUrlRejected(s: seq<char>)
  requires |s| < 8
  ensures !isHttpsUrlTrimmed(s)
{
}

lemma CoverageComplete(a: bool, b: bool, c: bool)
  requires a && b && c
  ensures (if a then 0 else 1) + (if b then 0 else 1) + (if c then 0 else 1) == 0
{
}

lemma CoverageIncomplete(a: bool, b: bool, c: bool)
  requires !a
  ensures (if a then 0 else 1) + (if b then 0 else 1) + (if c then 0 else 1) >= 1
{
}

lemma ScoreWithinBounds(v: int)
  ensures 0 <= clampScore(v) <= 100
{
}

lemma ErrorForcesRefuse(e: int)
  requires e > 0
  ensures (if e == 0 then "ACCEPT" else "REFUSE") == "REFUSE"
{
}

lemma HttpsASampleFacts()
  ensures isHttpsUrl("https://a")
  ensures isHttpsUrlTrimmed("https://a")
{
  assert trim("https://a") == "https://a";
  assert lowerSeq("https://a"[0..5]) == "https";
  assert authorityEnd("https://a", 8) == 9;
  assert authorityOk("https://a", 8, 9);
  assert httpsTail("https://a");
  assert isHttpsUrlTrimmed("https://a");
}

method TwinCompute(
  offer_is_object: bool, scheme: seq<char>, id_valid: bool, terms_url: seq<char>,
  has_method: bool, has_target_uri: bool, has_digest: bool,
  id_dup: bool, prior_dupes: bool
) returns (o: Out)
  // SPEC S1
  ensures o.scheme_ok == (offer_is_object && scheme == "deferred")
  // SPEC S2
  ensures o.id_valid == (offer_is_object && id_valid)
  // SPEC S3
  ensures o.url_ok == (offer_is_object && isHttpsUrl(terms_url))
  // SPEC S4
  ensures o.offer_findings == (if offer_is_object then 3 else 1)
  // SPEC S5
  ensures o.offer_errors == (if offer_is_object then (if o.scheme_ok then 0 else 1) + (if o.id_valid then 0 else 1) + (if o.url_ok then 0 else 1) else 1)
  // SPEC S6
  ensures o.offer_passes == (if offer_is_object then (if o.scheme_ok then 1 else 0) + (if o.id_valid then 1 else 0) + (if o.url_ok then 1 else 0) else 0)
  // SPEC S7
  ensures o.coverage_errors == (if has_method then 0 else 1) + (if has_target_uri then 0 else 1) + (if has_digest then 0 else 1)
  // SPEC S8
  ensures o.continuity_findings == (if o.id_valid then 1 + (if prior_dupes then 1 else 0) else 0)
  // SPEC S9
  ensures o.continuity_errors == (if o.id_valid then (if id_dup then 1 else 0) + (if prior_dupes then 1 else 0) else 0)
  // SPEC S10
  ensures o.continuity_passes == (if o.id_valid && !id_dup then 1 else 0)
  // SPEC S11
  ensures o.errors == o.offer_errors + o.coverage_errors + o.continuity_errors
  // SPEC S12
  ensures o.passes == o.offer_passes + (3 - o.coverage_errors) + o.continuity_passes
  // SPEC S13
  ensures o.warnings == 0
  // SPEC S14
  ensures o.component_findings == 3
  // SPEC S15
  ensures o.total_findings == o.offer_findings + o.component_findings + o.continuity_findings
  // SPEC S16
  ensures o.score == clampScore(100 - 15 * o.errors - 4 * o.warnings)
  // SPEC S17
  ensures o.verdict == (if o.errors == 0 then "ACCEPT" else "REFUSE")
  // SPEC S18
  ensures o.has_ref == o.id_valid
  // SPEC S19
  ensures o.offer_findings >= 1
  // SPEC S20
  ensures o.continuity_findings >= 0
{
  var sok := offer_is_object && scheme == "deferred";
  var iv := offer_is_object && id_valid;
  var uok := offer_is_object && isHttpsUrl(terms_url);
  var of: int := if offer_is_object then 3 else 1;
  var oe: int := if offer_is_object then (if sok then 0 else 1) + (if iv then 0 else 1) + (if uok then 0 else 1) else 1;
  var op: int := if offer_is_object then (if sok then 1 else 0) + (if iv then 1 else 0) + (if uok then 1 else 0) else 0;
  var ce: int := (if has_method then 0 else 1) + (if has_target_uri then 0 else 1) + (if has_digest then 0 else 1);
  var cf: int := if iv then 1 + (if prior_dupes then 1 else 0) else 0;
  var cerr: int := if iv then (if id_dup then 1 else 0) + (if prior_dupes then 1 else 0) else 0;
  var cp: int := if iv && !id_dup then 1 else 0;
  var err: int := oe + ce + cerr;
  var pass: int := op + (3 - ce) + cp;
  var tot: int := of + 3 + cf;
  var sc: int := clampScore(100 - 15 * err - 4 * 0);
  var vd: seq<char> := if err == 0 then "ACCEPT" else "REFUSE";
  o := Out(vd, sc, err, 0, pass, tot, of, 3, cf, oe, op, ce, cerr, cp, sok, iv, uok, iv);
}

method AssertSpec(
  offer_is_object: bool, scheme: seq<char>, id_valid: bool, terms_url: seq<char>,
  has_method: bool, has_target_uri: bool, has_digest: bool,
  id_dup: bool, prior_dupes: bool
)
{
  var o := TwinCompute(offer_is_object, scheme, id_valid, terms_url,
                       has_method, has_target_uri, has_digest, id_dup, prior_dupes);
  assert o.offer_findings == (if offer_is_object then 3 else 1);
  assert o.continuity_findings == (if o.id_valid then 1 + (if prior_dupes then 1 else 0) else 0);
  assert o.component_findings == 3;
  assert o.total_findings == o.offer_findings + o.component_findings + o.continuity_findings;
  assert o.has_ref == o.id_valid;
  assert o.scheme_ok == (offer_is_object && scheme == "deferred");
  assert o.url_ok == (offer_is_object && isHttpsUrl(terms_url));
  assert o.errors == o.offer_errors + o.coverage_errors + o.continuity_errors;
  assert o.passes == o.offer_passes + (3 - o.coverage_errors) + o.continuity_passes;
  assert o.warnings == 0;
  assert o.score == clampScore(100 - 15 * o.errors - 4 * o.warnings);
  assert o.verdict == (if o.errors == 0 then "ACCEPT" else "REFUSE");
  assert 0 <= o.score <= 100;
  var v := TwinCompute(true, "deferred", true, "https://a", true, true, true, false, false);
  HttpsASampleFacts();
  assert isHttpsUrlTrimmed("https://a");
  assert !isHttpsUrlTrimmed("http://a");
  assert v.score == 100;
  assert v.verdict == "ACCEPT";
  assert v.errors == 0;
  assert v.passes == 7;
  var w := TwinCompute(true, "exact", true, "https://a", true, true, true, false, false);
  assert w.verdict == "REFUSE";
  assert w.score == 85;
  assert w.errors == 1;
  assert w.passes == 6;
}
