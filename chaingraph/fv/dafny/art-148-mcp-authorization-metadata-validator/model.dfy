// Input values arrive tagged by JavaScript type; strings are UTF-16 code units.
datatype J = JUndef | JNull | JBool(b: bool) | JNum(txt: seq<int>, h: int) | JStr(s: seq<int>) | JArr(h: int) | JObj(h: int)

function U(t: string): seq<int>
{
  seq(|t|, i requires 0 <= i < |t| => t[i] as int)
}

predicate Truthy(v: J)
{
  match v
  case JUndef => false
  case JNull => false
  case JBool(b) => b
  case JNum(t, _) => t != U("0") && t != U("NaN")
  case JStr(s) => |s| > 0
  case JArr(_) => true
  case JObj(_) => true
}

// The === operator: values by content, objects by reference, NaN never equal.
predicate StrictEq(a: J, b: J)
{
  match a
  case JNum(t, _) => b.JNum? && b.txt == t && t != U("NaN")
  case JArr(h) => b.JArr? && b.h == h
  case JObj(h) => b.JObj? && b.h == h
  case _ => a == b
}

// RFC 9728 protected resource metadata: resource URI, authorization servers,
// scopes and bearer methods.
predicate resourceOk(v: J)
{
  v.JStr? && ((|v.s| >= 7 && v.s[0..7] == U("http://")) || (|v.s| >= 8 && v.s[0..8] == U("https://")))
}

predicate BearerKnown(b: J)
{
  b.JStr? && (b.s == U("header") || b.s == U("body") || b.s == U("query"))
}

predicate allBearerOk(b: seq<J>)
{
  forall i | 0 <= i < |b| :: BearerKnown(b[i])
}

function Count(v: J, n: nat): int
{
  if v.JArr? then n else 0
}

predicate BearerOk(v: J, items: seq<J>)
{
  v.JArr? ==> |items| == 0 || allBearerOk(items)
}

function missingList(rok: bool, a: int, s: int, bok: bool): seq<seq<char>>
{
  (if rok then [] else ["RESOURCE"]) + (if a == 0 then ["AUTHORIZATION_SERVERS"] else []) +
  (if s == 0 then ["SCOPES_SUPPORTED"] else []) + (if bok then [] else ["BEARER_METHODS_UNRECOGNIZED"])
}

datatype Out = Out(
  outOfDomain: bool,
  metadata_valid: bool,
  resource_ok: bool,
  auth_server_count: int,
  scope_count: int,
  bearer_ok: bool,
  missing: seq<seq<char>>
)

lemma HttpPrefixOk()
  ensures resourceOk(JStr([104, 116, 116, 112, 58, 47, 47, 120]))
{
  var s := [104, 116, 116, 112, 58, 47, 47, 120];
  assert s[0..7] == U("http://");
}

lemma MissingEmptyWhenAllOk(a_cnt: int, s_cnt: int)
  requires a_cnt > 0 && s_cnt > 0
  ensures missingList(true, a_cnt, s_cnt, true) == []
{
}

method TwinCompute(metadata: J, resource: J, auth: J, authLen: nat, scopes: J, scopesLen: nat, bearer: J, items: seq<J>) returns (o: Out)
  ensures o.outOfDomain == metadata.JNull?
  ensures o.resource_ok == resourceOk(resource)
  ensures o.auth_server_count == Count(auth, authLen)
  ensures o.scope_count == Count(scopes, scopesLen)
  ensures o.bearer_ok == BearerOk(bearer, items)
  ensures o.metadata_valid == (o.resource_ok && o.auth_server_count > 0 && o.scope_count > 0 && o.bearer_ok)
  ensures o.missing == missingList(o.resource_ok, o.auth_server_count, o.scope_count, o.bearer_ok)
  ensures (o.missing == []) == o.metadata_valid
{
  var rok := resourceOk(resource);
  var a := Count(auth, authLen);
  var s := Count(scopes, scopesLen);
  var bok := BearerOk(bearer, items);
  o := Out(metadata.JNull?, rok && a > 0 && s > 0 && bok, rok, a, s, bok, missingList(rok, a, s, bok));
}

method TwinComputeFull(metadata: J, resource: J, auth: J, authLen: nat, scopes: J, scopesLen: nat, bearer: J, items: seq<J>) returns (o: Out)
{
  o := TwinCompute(metadata, resource, auth, authLen, scopes, scopesLen, bearer, items);
}

method AssertSpec(metadata: J, resource: J, auth: J, authLen: nat, scopes: J, scopesLen: nat, bearer: J, items: seq<J>)
{
  var o := TwinCompute(metadata, resource, auth, authLen, scopes, scopesLen, bearer, items);
  assert o.outOfDomain == metadata.JNull?;
  assert o.resource_ok == resourceOk(resource);
  assert o.auth_server_count == Count(auth, authLen);
  assert o.scope_count == Count(scopes, scopesLen);
  assert o.bearer_ok == BearerOk(bearer, items);
  assert o.metadata_valid == (o.resource_ok && o.auth_server_count > 0 && o.scope_count > 0 && o.bearer_ok);
  assert o.missing == missingList(o.resource_ok, o.auth_server_count, o.scope_count, o.bearer_ok);
  assert (o.missing == []) == o.metadata_valid;
}
