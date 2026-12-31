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

// MCP Registry server.json entry conformance: schema, name, version and endpoint.
predicate IsAlnum(c: int) { 48 <= c <= 57 || 65 <= c <= 90 || 97 <= c <= 122 }
predicate HeadChar(c: int) { IsAlnum(c) || c == 46 || c == 45 }
predicate TailChar(c: int) { HeadChar(c) || c == 95 }

predicate nameOkSeq(s: seq<int>)
{
  exists k | 0 < k < |s| - 1 :: s[k] == 47 && (forall i | 0 <= i < k :: HeadChar(s[i])) && (forall i | k < i < |s| :: TailChar(s[i]))
}

function Digits(s: seq<int>, i: nat): nat
  requires i <= |s|
  ensures i <= Digits(s, i) <= |s|
  decreases |s| - i
{
  if i < |s| && 48 <= s[i] <= 57 then Digits(s, i + 1) else i
}

predicate versionOkSeq(s: seq<int>)
{
  var a := Digits(s, 0);
  a > 0 && a < |s| && s[a] == 46 &&
  var b := Digits(s, a + 1);
  b > a + 1 && b < |s| && s[b] == 46 && Digits(s, b + 1) > b + 1
}

predicate schemaOk(v: J) { v.JStr? && |v.s| > 0 }
predicate nameOk(v: J) { v.JStr? && nameOkSeq(v.s) }
predicate versionOk(v: J) { v.JStr? && versionOkSeq(v.s) }
predicate NonEmptyList(v: J, n: nat) { v.JArr? && n > 0 }

function missingFor(sok: bool, nok: bool, vok: bool, he: bool): seq<seq<char>>
{
  (if sok then [] else ["$schema"]) + (if nok then [] else ["NAME_REVERSE_DNS"]) +
  (if vok then [] else ["SEMVER_VERSION"]) + (if he then [] else ["PACKAGES_OR_REMOTES"])
}

datatype Out = Out(
  outOfDomain: bool,
  entry_valid: bool,
  schema_ok: bool,
  name_ok: bool,
  version_ok: bool,
  has_packages: bool,
  has_remotes: bool,
  missing: seq<seq<char>>
)

lemma MissingEmptyIffAllOk(sok: bool, nok: bool, vok: bool, he: bool)
  ensures (missingFor(sok, nok, vok, he) == []) == (sok && nok && vok && he)
{
}

method TwinCompute(entry: J, schema: J, name: J, version: J, packages: J, packagesLen: nat, remotes: J, remotesLen: nat) returns (o: Out)
  ensures o.outOfDomain == entry.JNull?
  ensures o.schema_ok == schemaOk(schema)
  ensures o.name_ok == nameOk(name)
  ensures o.version_ok == versionOk(version)
  ensures o.has_packages == NonEmptyList(packages, packagesLen)
  ensures o.has_remotes == NonEmptyList(remotes, remotesLen)
  ensures o.entry_valid == (o.schema_ok && o.name_ok && o.version_ok && (o.has_packages || o.has_remotes))
  ensures o.missing == missingFor(o.schema_ok, o.name_ok, o.version_ok, o.has_packages || o.has_remotes)
  ensures (o.missing == []) == o.entry_valid
{
  var sok := schemaOk(schema);
  var nok := nameOk(name);
  var vok := versionOk(version);
  var hp := NonEmptyList(packages, packagesLen);
  var hr := NonEmptyList(remotes, remotesLen);
  MissingEmptyIffAllOk(sok, nok, vok, hp || hr);
  o := Out(entry.JNull?, sok && nok && vok && (hp || hr), sok, nok, vok, hp, hr, missingFor(sok, nok, vok, hp || hr));
}

method TwinComputeFull(entry: J, schema: J, name: J, version: J, packages: J, packagesLen: nat, remotes: J, remotesLen: nat) returns (o: Out)
{
  o := TwinCompute(entry, schema, name, version, packages, packagesLen, remotes, remotesLen);
}

lemma NameLiteralOk()
  ensures nameOkSeq([97, 46, 98, 47, 99])
{
  var s := [97, 46, 98, 47, 99];
  assert s[3] == 47;
}

lemma NameLiteralBad()
  ensures !nameOkSeq([115, 114, 118])
{
}

lemma VersionLiteralOk()
  ensures versionOkSeq([49, 46, 48, 46, 48])
{
  var s := [49, 46, 48, 46, 48];
  assert Digits(s, 0) == 1;
  assert Digits(s, 2) == 3;
  assert Digits(s, 5) == 5;
  assert Digits(s, 4) == 5;
}

lemma SchemaLiteralOk()
  ensures schemaOk(JStr([120]))
{
}

method AssertSpec(entry: J, schema: J, name: J, version: J, packages: J, packagesLen: nat, remotes: J, remotesLen: nat)
{
  var o := TwinCompute(entry, schema, name, version, packages, packagesLen, remotes, remotesLen);
  assert o.outOfDomain == entry.JNull?;
  assert o.schema_ok == schemaOk(schema);
  assert o.name_ok == nameOk(name);
  assert o.version_ok == versionOk(version);
  assert o.has_packages == NonEmptyList(packages, packagesLen);
  assert o.has_remotes == NonEmptyList(remotes, remotesLen);
  assert o.entry_valid == (o.schema_ok && o.name_ok && o.version_ok && (o.has_packages || o.has_remotes));
  assert o.missing == missingFor(o.schema_ok, o.name_ok, o.version_ok, o.has_packages || o.has_remotes);
  assert (o.missing == []) == o.entry_valid;
}
