// Dafny model of compute() for art-130-signature-directory-validator.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units. JSON objects keep their key order.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

datatype Opt = None | Some(v: J)

datatype Out = Out(directory_valid: bool, key_found: bool, key_count: int, algorithm_ok: bool, path_ok: bool)

const WELL_KNOWN: seq<int> := U("/.well-known/http-message-signatures-directory")

// Property read v[key]: only an object has the fields read here.
function Lookup(v: J, key: seq<int>): Opt {
  if v.JObj? then LookupPairs(v.o, key) else None
}

function LookupPairs(ps: seq<(seq<int>, J)>, key: seq<int>): Opt
  decreases |ps|
{
  if |ps| == 0 then None
  else if ps[0].0 == key then Some(ps[0].1)
  else LookupPairs(ps[1..], key)
}

// JavaScript truthiness of a JSON value.
predicate Truthy(v: J) {
  match v
  case JNull => false
  case JBool(b) => b
  case JNum(r) => r != 0.0
  case JStr(s) => |s| > 0
  case _ => true
}

// a === b for two property reads; distinct objects and arrays are never ===.
predicate StrictEq(a: Opt, b: Opt) {
  (a.None? && b.None?) || (a.Some? && b.Some? && !a.v.JArr? && !a.v.JObj? && a.v == b.v)
}

predicate IsEd25519(k: J) {
  k.JObj? && Lookup(k, U("kty")) == Some(JStr(U("OKP"))) && Lookup(k, U("crv")) == Some(JStr(U("Ed25519")))
}

predicate Matches(k: J, kid: Opt) {
  Truthy(k) && StrictEq(Lookup(k, U("kid")), kid)
}

function Keys(dj: Opt): seq<J> {
  if dj.None? then []
  else if !dj.v.JObj? then []
  else match Lookup(dj.v, U("keys"))
    case Some(JArr(a)) => a
    case _ => []
}

function AllEd(ks: seq<J>): bool
  decreases |ks|
{
  if |ks| == 0 then true
  else if !IsEd25519(ks[0]) then false
  else AllEd(ks[1..])
}

function AnyMatch(ks: seq<J>, kid: Opt): bool
  decreases |ks|
{
  if |ks| == 0 then false
  else if Matches(ks[0], kid) then true
  else AnyMatch(ks[1..], kid)
}

lemma AllEdIff(ks: seq<J>)
  ensures AllEd(ks) <==> (forall i :: 0 <= i < |ks| ==> IsEd25519(ks[i]))
  decreases |ks|
{
  if |ks| > 0 { AllEdIff(ks[1..]); }
}

lemma AnyMatchIff(ks: seq<J>, kid: Opt)
  ensures AnyMatch(ks, kid) <==> (exists i :: 0 <= i < |ks| && Matches(ks[i], kid))
  decreases |ks|
{
  if |ks| > 0 {
    AnyMatchIff(ks[1..], kid);
    if !Matches(ks[0], kid) && AnyMatch(ks[1..], kid) {
      var j :| 0 <= j < |ks[1..]| && Matches(ks[1..][j], kid);
      assert Matches(ks[j + 1], kid);
    }
    if exists i :: 0 <= i < |ks| && Matches(ks[i], kid) {
      var i :| 0 <= i < |ks| && Matches(ks[i], kid);
      if i > 0 { assert Matches(ks[1..][i - 1], kid); }
    }
  }
}

function Compute(dj: Opt, kid: Opt, wkp: Opt): Out {
  var ks := Keys(dj);
  var path_ok := wkp == Some(JStr(WELL_KNOWN));
  var all_ed := if |ks| > 0 then AllEd(ks) else false;
  var found := AnyMatch(ks, kid);
  Out(path_ok && all_ed && found, found, |ks|, all_ed, path_ok)
}

method TwinCompute(dj: Opt, kid: Opt, wkp: Opt) returns (o: Out)
  ensures wkp.None? ==> !o.path_ok
  ensures (wkp.Some? && !wkp.v.JStr?) ==> !o.path_ok
  ensures (wkp.Some? && wkp.v.JStr? && wkp.v.s != U("/.well-known/http-message-signatures-directory")) ==> !o.path_ok
  ensures (wkp.Some? && wkp.v.JStr? && wkp.v.s == U("/.well-known/http-message-signatures-directory")) ==> o.path_ok
  ensures dj.None? ==> o.key_count == 0
  ensures (dj.Some? && !dj.v.JObj?) ==> o.key_count == 0
  ensures (dj.Some? && dj.v.JObj? && Lookup(dj.v, U("keys")).None?) ==> o.key_count == 0
  ensures (dj.Some? && dj.v.JObj? && Lookup(dj.v, U("keys")).Some? && !Lookup(dj.v, U("keys")).v.JArr?) ==> o.key_count == 0
  ensures (dj.Some? && dj.v.JObj? && Lookup(dj.v, U("keys")).Some? && Lookup(dj.v, U("keys")).v.JArr?) ==> o.key_count == |Lookup(dj.v, U("keys")).v.a|
  ensures o.key_count == 0 ==> !o.algorithm_ok
  ensures (|Keys(dj)| > 0 && forall i :: 0 <= i < |Keys(dj)| ==> Keys(dj)[i].JObj? && Lookup(Keys(dj)[i], U("kty")) == Some(JStr(U("OKP"))) && Lookup(Keys(dj)[i], U("crv")) == Some(JStr(U("Ed25519")))) ==> o.algorithm_ok
  ensures (exists i :: 0 <= i < |Keys(dj)| && !(Keys(dj)[i].JObj? && Lookup(Keys(dj)[i], U("kty")) == Some(JStr(U("OKP"))) && Lookup(Keys(dj)[i], U("crv")) == Some(JStr(U("Ed25519"))))) ==> !o.algorithm_ok
  ensures (kid.None? && exists i :: 0 <= i < |Keys(dj)| && (Keys(dj)[i] != JNull && Keys(dj)[i] != JBool(false) && Keys(dj)[i] != JNum(0.0) && Keys(dj)[i] != JStr(U(""))) && Lookup(Keys(dj)[i], U("kid")).None?) ==> o.key_found
  ensures (kid.Some? && !kid.v.JArr? && !kid.v.JObj? && exists i :: 0 <= i < |Keys(dj)| && (Keys(dj)[i] != JNull && Keys(dj)[i] != JBool(false) && Keys(dj)[i] != JNum(0.0) && Keys(dj)[i] != JStr(U(""))) && Lookup(Keys(dj)[i], U("kid")) == kid) ==> o.key_found
  ensures (forall i :: 0 <= i < |Keys(dj)| ==> !((Keys(dj)[i] != JNull && Keys(dj)[i] != JBool(false) && Keys(dj)[i] != JNum(0.0) && Keys(dj)[i] != JStr(U(""))) && ((Lookup(Keys(dj)[i], U("kid")).None? && kid.None?) || (kid.Some? && !kid.v.JArr? && !kid.v.JObj? && Lookup(Keys(dj)[i], U("kid")) == kid)))) ==> !o.key_found
  ensures o.directory_valid <==> (o.path_ok && o.algorithm_ok && o.key_found)
{
  AllEdIff(Keys(dj));
  AnyMatchIff(Keys(dj), kid);
  o := Compute(dj, kid, wkp);
}

method TwinComputeFull(dj: Opt, kid: Opt, wkp: Opt) returns (o: Out)
{
  o := TwinCompute(dj, kid, wkp);
}

method AssertSpec(dj: Opt, kid: Opt, wkp: Opt)
{
  var o := TwinCompute(dj, kid, wkp);
  assert wkp.None? ==> !o.path_ok;
  assert (wkp.Some? && !wkp.v.JStr?) ==> !o.path_ok;
  assert (wkp.Some? && wkp.v.JStr? && wkp.v.s != U("/.well-known/http-message-signatures-directory")) ==> !o.path_ok;
  assert (wkp.Some? && wkp.v.JStr? && wkp.v.s == U("/.well-known/http-message-signatures-directory")) ==> o.path_ok;
  assert dj.None? ==> o.key_count == 0;
  assert (dj.Some? && !dj.v.JObj?) ==> o.key_count == 0;
  assert (dj.Some? && dj.v.JObj? && Lookup(dj.v, U("keys")).None?) ==> o.key_count == 0;
  assert (dj.Some? && dj.v.JObj? && Lookup(dj.v, U("keys")).Some? && !Lookup(dj.v, U("keys")).v.JArr?) ==> o.key_count == 0;
  assert (dj.Some? && dj.v.JObj? && Lookup(dj.v, U("keys")).Some? && Lookup(dj.v, U("keys")).v.JArr?) ==> o.key_count == |Lookup(dj.v, U("keys")).v.a|;
  assert o.key_count == 0 ==> !o.algorithm_ok;
  assert (|Keys(dj)| > 0 && forall i :: 0 <= i < |Keys(dj)| ==> Keys(dj)[i].JObj? && Lookup(Keys(dj)[i], U("kty")) == Some(JStr(U("OKP"))) && Lookup(Keys(dj)[i], U("crv")) == Some(JStr(U("Ed25519")))) ==> o.algorithm_ok;
  assert (exists i :: 0 <= i < |Keys(dj)| && !(Keys(dj)[i].JObj? && Lookup(Keys(dj)[i], U("kty")) == Some(JStr(U("OKP"))) && Lookup(Keys(dj)[i], U("crv")) == Some(JStr(U("Ed25519"))))) ==> !o.algorithm_ok;
  assert (kid.None? && exists i :: 0 <= i < |Keys(dj)| && (Keys(dj)[i] != JNull && Keys(dj)[i] != JBool(false) && Keys(dj)[i] != JNum(0.0) && Keys(dj)[i] != JStr(U(""))) && Lookup(Keys(dj)[i], U("kid")).None?) ==> o.key_found;
  assert (kid.Some? && !kid.v.JArr? && !kid.v.JObj? && exists i :: 0 <= i < |Keys(dj)| && (Keys(dj)[i] != JNull && Keys(dj)[i] != JBool(false) && Keys(dj)[i] != JNum(0.0) && Keys(dj)[i] != JStr(U(""))) && Lookup(Keys(dj)[i], U("kid")) == kid) ==> o.key_found;
  assert (forall i :: 0 <= i < |Keys(dj)| ==> !((Keys(dj)[i] != JNull && Keys(dj)[i] != JBool(false) && Keys(dj)[i] != JNum(0.0) && Keys(dj)[i] != JStr(U(""))) && ((Lookup(Keys(dj)[i], U("kid")).None? && kid.None?) || (kid.Some? && !kid.v.JArr? && !kid.v.JObj? && Lookup(Keys(dj)[i], U("kid")) == kid)))) ==> !o.key_found;
  assert o.directory_valid <==> (o.path_ok && o.algorithm_ok && o.key_found);
}

// Witness: the first published test case is a valid directory with one key.
lemma WitnessValid()
  ensures var o := Compute(Some(JObj([(U("keys"), JArr([JObj([(U("kty"), JStr(U("OKP"))), (U("crv"), JStr(U("Ed25519"))), (U("kid"), JStr(U("key-2026-06")))])]))])), Some(JStr(U("key-2026-06"))), Some(JStr(WELL_KNOWN))); o.directory_valid && o.key_count == 1
{
  assert U("OKP")[0] != U("crv")[0];
  assert U("OKP")[0] != U("kid")[0];
  assert U("OKP")[0] != U("kty")[0];
  assert U("crv")[0] != U("kid")[0];
  assert U("crv")[0] != U("kty")[0];
  assert U("kid")[1] != U("kty")[1];
}

// Witness: one RSA key among Ed25519 keys fails the algorithm check.
lemma WitnessRsaKey()
  ensures var o := Compute(Some(JObj([(U("keys"), JArr([JObj([(U("kty"), JStr(U("OKP"))), (U("crv"), JStr(U("Ed25519"))), (U("kid"), JStr(U("a")))]), JObj([(U("kty"), JStr(U("RSA"))), (U("kid"), JStr(U("b")))])]))])), Some(JStr(U("a"))), Some(JStr(WELL_KNOWN))); !o.algorithm_ok && o.key_found && o.key_count == 2 && !o.directory_valid
{
  assert U("OKP")[0] != U("RSA")[0];
  assert U("OKP")[0] != U("crv")[0];
  assert U("OKP")[0] != U("kid")[0];
  assert U("OKP")[0] != U("kty")[0];
  assert U("RSA")[0] != U("crv")[0];
  assert U("RSA")[0] != U("kid")[0];
  assert U("RSA")[0] != U("kty")[0];
  assert U("a")[0] != U("b")[0];
  assert U("crv")[0] != U("kid")[0];
  assert U("crv")[0] != U("kty")[0];
  assert U("kid")[1] != U("kty")[1];
}
