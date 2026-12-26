// Dafny model of compute() for art-191-conversion-receipt-builder (output_payload and compliance_flags).
// Text is a sequence of UTF-16 code units. A JSON number carries the text JavaScript prints for it.
// sha is SHA-256 (hex of the UTF-8 bytes) and lower is String.prototype.toLowerCase; both are parameters.

type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
datatype Check = Check(check: str, pass: bool, detail: str)
datatype Side = Side(sha: str, format: str, filename: Opt)
datatype Conv = Conv(name: str, version: str, engine: Opt, url: Opt)
datatype Out = Threw | Receipt(receiptVersion: str, input: Side, output: Side, converter: Conv, parameters: J, binding: str, checks: seq<Check>, allPass: bool, flags: seq<str>)

// Text written in the model as a string literal.
function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

// ---- Lookup and coercion ----

function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
function Prop(v: Opt, k: str): Opt { if v.Some? && v.v.JObj? then Find(v.v.o, k) else None }

predicate Truthy(v: Opt) {
  v.Some? && match v.v {
    case JNull => false
    case JBool(b) => b
    case JNum(t) => t != U("0")
    case JStr(s) => |s| != 0
    case JArr(_) => true
    case JObj(_) => true
  }
}

// String(x) throws a TypeError for an object with its own "toString" member, also inside an array.
predicate Throws(v: J) {
  match v
  case JObj(o) => Find(o, U("toString")).Some?
  case JArr(a) => exists i | 0 <= i < |a| :: Throws(a[i])
  case _ => false
}

function Join(parts: seq<str>, sep: str): str {
  if |parts| == 0 then [] else if |parts| == 1 then parts[0] else parts[0] + sep + Join(parts[1..], sep)
}

function ToStr(v: J): str {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(t) => t
  case JStr(s) => s
  case JArr(a) => Join(seq(|a|, i requires 0 <= i < |a| => if a[i].JNull? then [] else ToStr(a[i])), U(","))
  case JObj(_) => U("[object Object]")
}

// String(x || '')
function Text(v: Opt): str { if Truthy(v) then ToStr(v.v) else [] }
predicate TextThrows(v: Opt) { Truthy(v) && Throws(v.v) }

predicate IsSpace(c: int) {
  (9 <= c <= 13) || c == 32 || c == 160 || c == 5760 || (8192 <= c <= 8202) || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}
function TrimLeft(s: str): str { if |s| > 0 && IsSpace(s[0]) then TrimLeft(s[1..]) else s }
function TrimRight(s: str): str { if |s| > 0 && IsSpace(s[|s| - 1]) then TrimRight(s[..|s| - 1]) else s }
function Trim(s: str): str { TrimRight(TrimLeft(s)) }

predicate IsHexDigit(c: int) { (48 <= c <= 57) || (97 <= c <= 102) }
function AllHex(s: str): bool { if |s| == 0 then true else IsHexDigit(s[0]) && AllHex(s[1..]) }
predicate Hex64(s: str) { |s| == 64 && AllHex(s) }

// Index of the last '/' or '\', or -1.
function LastSep(s: str): int
  ensures -1 <= LastSep(s) < |s|
{ if |s| == 0 then -1 else if s[|s| - 1] == 47 || s[|s| - 1] == 92 then |s| - 1 else LastSep(s[..|s| - 1]) }
function Basename(s: str): str { if LastSep(s) >= 0 then s[LastSep(s) + 1..] else s }

// ---- Canonical JSON text (sorted keys, then JSON.stringify) ----

function Digit(d: int): int requires 0 <= d < 16 { if d < 10 then 48 + d else 87 + d }
function Hex4(c: int): str requires 0 <= c < 65536 { [92, 117, Digit(c / 4096), Digit(c / 256 % 16), Digit(c / 16 % 16), Digit(c % 16)] }

predicate High(c: int) { 55296 <= c <= 56319 }
predicate Low(c: int) { 56320 <= c <= 57343 }

function Esc(s: str): str
  decreases |s|
{
  if |s| == 0 then []
  else
    var c := s[0];
    if c == 34 then [92, 34] + Esc(s[1..])
    else if c == 92 then [92, 92] + Esc(s[1..])
    else if c == 8 then [92, 98] + Esc(s[1..])
    else if c == 9 then [92, 116] + Esc(s[1..])
    else if c == 10 then [92, 110] + Esc(s[1..])
    else if c == 12 then [92, 102] + Esc(s[1..])
    else if c == 13 then [92, 114] + Esc(s[1..])
    else if 0 <= c < 32 then Hex4(c) + Esc(s[1..])
    else if High(c) && |s| > 1 && Low(s[1]) then [c, s[1]] + Esc(s[2..])
    else if High(c) || Low(c) then Hex4(c) + Esc(s[1..])
    else [c] + Esc(s[1..])
}
function Quote(s: str): str { [34] + Esc(s) + [34] }

predicate Digits(s: str) { forall i | 0 <= i < |s| :: 48 <= s[i] <= 57 }
function Val(s: str): int requires Digits(s) { if |s| == 0 then 0 else Val(s[..|s| - 1]) * 10 + (s[|s| - 1] - 48) }
// An array-index key: JavaScript lists these first, in numeric order.
predicate IsIndex(s: str) { |s| >= 1 && |s| <= 10 && Digits(s) && (|s| == 1 || s[0] != 48) && Val(s) < 4294967295 }

predicate LexLess(a: str, b: str)
  decreases |a|
{ if |b| == 0 then false else if |a| == 0 then true else if a[0] != b[0] then a[0] < b[0] else LexLess(a[1..], b[1..]) }

predicate KeyLess(a: str, b: str) {
  if IsIndex(a) && IsIndex(b) then Val(a) < Val(b)
  else if IsIndex(a) then true
  else if IsIndex(b) then false
  else LexLess(a, b)
}

function Insert(x: (str, str), l: seq<(str, str)>): seq<(str, str)>
  ensures multiset(Insert(x, l)) == multiset(l) + multiset{x}
{
  if |l| == 0 then [x]
  else if KeyLess(x.0, l[0].0) then [x] + l
  else
    assert l == [l[0]] + l[1..];
    [l[0]] + Insert(x, l[1..])
}
function Sort(l: seq<(str, str)>): seq<(str, str)>
  ensures multiset(Sort(l)) == multiset(l)
{
  if |l| == 0 then []
  else
    assert l == [l[0]] + l[1..];
    Insert(l[0], Sort(l[1..]))
}
// Assigning the key "__proto__" sets the prototype, so that member never reaches the text.
function DropProto(l: seq<(str, str)>): seq<(str, str)> {
  if |l| == 0 then [] else (if l[0].0 == U("__proto__") then [] else [l[0]]) + DropProto(l[1..])
}
function Member(p: (str, str)): str { Quote(p.0) + U(":") + p.1 }
function Members(l: seq<(str, str)>): seq<str> { seq(|l|, i requires 0 <= i < |l| => Member(l[i])) }
function Braced(l: seq<(str, str)>): str { U("{") + Join(Members(Sort(DropProto(l))), U(",")) + U("}") }

function Canon(v: J): str {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(t) => t
  case JStr(s) => Quote(s)
  case JArr(a) => U("[") + Join(seq(|a|, i requires 0 <= i < |a| => Canon(a[i])), U(",")) + U("]")
  case JObj(o) => Braced(seq(|o|, i requires 0 <= i < |o| => (o[i].0, Canon(o[i].1))))
}

// ---- compute ----

function ConverterIn(pp: Opt): Opt { var c := Prop(pp, U("converter")); if c.Some? && (c.v.JObj? || c.v.JArr?) then c else None }
function Params(pp: Opt): J { var p := Prop(pp, U("parameters")); if p.Some? && p.v.JObj? then p.v else JObj([]) }
function Format(pp: Opt, k: str): str { var f := Prop(pp, k); if f.Some? && f.v.JStr? then f.v.s else [] }
function Engine(c: Opt, lower: str -> str): Opt {
  var e := Prop(c, U("engine_sha256"));
  if e.Some? && e.v.JStr? && Hex64(lower(e.v.s)) then Some(JStr(lower(e.v.s))) else None
}
function Url(c: Opt): Opt { var u := Prop(c, U("url")); if u.Some? && u.v.JStr? && |u.v.s| != 0 then u else None }
function FileName(pp: Opt, k: str): Opt { var f := Prop(pp, k); if Truthy(f) then Some(JStr(Basename(ToStr(f.v)))) else None }

predicate IsPii(k: str) { k == U("name") || k == U("email") || k == U("address") || k == U("phone") || k == U("ssn") || k == U("dob") }
function PiiHits(m: seq<(str, J)>, lower: str -> str): seq<str> {
  if |m| == 0 then [] else (if IsPii(lower(m[0].0)) then [m[0].0] else []) + PiiHits(m[1..], lower)
}

function SideText(s: Side): str {
  Braced((if s.filename.Some? && s.filename.v.JStr? then [(U("filename"), Quote(s.filename.v.s))] else []) + [(U("sha256"), Quote(s.sha)), (U("format"), Quote(s.format))])
}
function ConvText(c: Conv): str {
  Braced([(U("name"), Quote(c.name)), (U("version"), Quote(c.version))]
    + (if c.engine.Some? && c.engine.v.JStr? then [(U("engine_sha256"), Quote(c.engine.v.s))] else [])
    + (if c.url.Some? && c.url.v.JStr? then [(U("url"), Quote(c.url.v.s))] else []))
}
// The text the kernel hashes: the receipt without binding_sha256, keys sorted.
function CoreText(i: Side, o: Side, c: Conv, p: J): str {
  Braced([(U("receipt_version"), Quote(U("1.0"))), (U("input"), SideText(i)), (U("output"), SideText(o)), (U("converter"), ConvText(c)), (U("parameters"), Canon(p))])
}

predicate AnyThrows(pp: Opt) {
  var c := ConverterIn(pp);
  TextThrows(Prop(pp, U("input_sha256"))) || TextThrows(Prop(pp, U("output_sha256"))) || TextThrows(Prop(c, U("name"))) || TextThrows(Prop(c, U("version")))
  || TextThrows(Prop(pp, U("input_filename"))) || TextThrows(Prop(pp, U("output_filename")))
}

const M_IN: str := U("input_sha256 is not a 64-character lowercase hex digest")
const M_OUT: str := U("output_sha256 is not a 64-character lowercase hex digest")
const M_ID: str := U("converter name and/or version missing")
const M_SELF: str := U("input and output digests are identical (self-conversion)")

function Checks(inSha: str, outSha: str, identity: bool, self: bool, hits: seq<str>): seq<Check> {
  [ Check(U("input_sha256_is_64_hex"), Hex64(inSha), if Hex64(inSha) then U("valid") else M_IN),
    Check(U("output_sha256_is_64_hex"), Hex64(outSha), if Hex64(outSha) then U("valid") else M_OUT),
    Check(U("converter_identity_complete"), identity, if identity then U("name and version present") else M_ID),
    Check(U("not_self_conversion"), !self, if self then M_SELF else U("input and output digests differ")),
    Check(U("parameters_free_of_pii_keys"), |hits| == 0,
      if |hits| != 0 then U("parameter key(s) look like PII carriers: ") + Join(hits, U(", ")) else U("no PII-carrier keys detected")) ]
}
function AllPass(cs: seq<Check>): bool { if |cs| == 0 then true else cs[0].pass && AllPass(cs[1..]) }

function Compute(pp: Opt, sha: str -> str, lower: str -> str): Out {
  if AnyThrows(pp) then Threw
  else
    var inSha := lower(Trim(Text(Prop(pp, U("input_sha256")))));
    var outSha := lower(Trim(Text(Prop(pp, U("output_sha256")))));
    var c := ConverterIn(pp);
    var p := Params(pp);
    var conv := Conv(Text(Prop(c, U("name"))), Text(Prop(c, U("version"))), Engine(c, lower), Url(c));
    var identity := conv.name != [] && conv.version != [];
    var self := Hex64(inSha) && inSha == outSha;
    var hits := PiiHits(p.o, lower);
    var checks := Checks(inSha, outSha, identity, self, hits);
    var input := Side(inSha, Format(pp, U("source_format")), FileName(pp, U("input_filename")));
    var output := Side(outSha, Format(pp, U("target_format")), FileName(pp, U("output_filename")));
    var flags := [U("CONVERSION_RECEIPT_BUILT"), if AllPass(checks) then U("RECEIPT_CHECKS_PASS") else U("RECEIPT_CHECKS_HAVE_WARNINGS")]
      + (if self then [U("SELF_CONVERSION_FLAGGED")] else []) + (if |hits| != 0 then [U("PII_CARRIER_KEYS_FLAGGED")] else []);
    Receipt(U("1.0"), input, output, conv, p, sha(CoreText(input, output, conv, p)), checks, AllPass(checks), flags)
}

// ---- Specification ----

predicate SHex(s: str) { |s| == 64 && forall i | 0 <= i < 64 :: (48 <= s[i] <= 57) || (97 <= s[i] <= 102) }
function SDigest(pp: Opt, k: str, lower: str -> str): str { lower(Trim(Text(Prop(pp, k)))) }
function SName(pp: Opt, k: str): str { Text(Prop(ConverterIn(pp), k)) }
predicate SIdentity(pp: Opt) { SName(pp, U("name")) != [] && SName(pp, U("version")) != [] }
predicate SSelf(pp: Opt, lower: str -> str) { SHex(SDigest(pp, U("input_sha256"), lower)) && SDigest(pp, U("input_sha256"), lower) == SDigest(pp, U("output_sha256"), lower) }
predicate SHasPii(pp: Opt, lower: str -> str) { exists i | 0 <= i < |Params(pp).o| :: IsPii(lower(Params(pp).o[i].0)) }
predicate SAll(pp: Opt, lower: str -> str) {
  SHex(SDigest(pp, U("input_sha256"), lower)) && SHex(SDigest(pp, U("output_sha256"), lower)) && SIdentity(pp) && !SSelf(pp, lower) && !SHasPii(pp, lower)
}

lemma HexIsSpec(s: str)
  ensures AllHex(s) <==> forall i | 0 <= i < |s| :: IsHexDigit(s[i])
  ensures Hex64(s) <==> SHex(s)
  decreases |s|
{
  if |s| > 0 {
    HexIsSpec(s[1..]);
    assert forall i | 1 <= i < |s| :: s[i] == s[1..][i - 1];
  }
}

lemma PiiIsSpec(m: seq<(str, J)>, lower: str -> str)
  ensures |PiiHits(m, lower)| != 0 <==> exists i | 0 <= i < |m| :: IsPii(lower(m[i].0))
  ensures forall k | k in PiiHits(m, lower) :: IsPii(lower(k))
  ensures |PiiHits(m, lower)| <= |m|
{
  if |m| > 0 {
    PiiIsSpec(m[1..], lower);
    if exists i | 0 <= i < |m| :: IsPii(lower(m[i].0)) {
      var i :| 0 <= i < |m| && IsPii(lower(m[i].0));
      if i > 0 { assert m[1..][i - 1] == m[i]; }
    }
    if exists i | 0 <= i < |m[1..]| :: IsPii(lower(m[1..][i].0)) {
      var i :| 0 <= i < |m[1..]| && IsPii(lower(m[1..][i].0));
      assert m[1..][i] == m[i + 1];
    }
  }
}

lemma AllPassIsSpec(cs: seq<Check>)
  ensures AllPass(cs) <==> forall i | 0 <= i < |cs| :: cs[i].pass
{
  if |cs| > 0 {
    AllPassIsSpec(cs[1..]);
    assert forall i | 1 <= i < |cs| :: cs[i] == cs[1..][i - 1];
  }
}

lemma Facts(pp: Opt, sha: str -> str, lower: str -> str)
  ensures var o := Compute(pp, sha, lower); o.Threw? <==> AnyThrows(pp)
  ensures var o := Compute(pp, sha, lower); o.Receipt? ==> o.input.sha == SDigest(pp, U("input_sha256"), lower) && o.output.sha == SDigest(pp, U("output_sha256"), lower)
  ensures var o := Compute(pp, sha, lower); o.Receipt? ==> o.input.format == Format(pp, U("source_format")) && o.output.format == Format(pp, U("target_format"))
  ensures var o := Compute(pp, sha, lower); o.Receipt? ==> o.input.filename == FileName(pp, U("input_filename")) && o.output.filename == FileName(pp, U("output_filename"))
  ensures var o := Compute(pp, sha, lower); o.Receipt? ==> o.converter.name == SName(pp, U("name")) && o.converter.version == SName(pp, U("version"))
  ensures var o := Compute(pp, sha, lower); o.Receipt? ==> (o.converter.engine.Some? <==> (var e := Prop(ConverterIn(pp), U("engine_sha256")); e.Some? && e.v.JStr? && SHex(lower(e.v.s))))
  ensures var o := Compute(pp, sha, lower); o.Receipt? && o.converter.engine.Some? ==> o.converter.engine.v == JStr(lower(Prop(ConverterIn(pp), U("engine_sha256")).v.s))
  ensures var o := Compute(pp, sha, lower); o.Receipt? && o.converter.url.Some? ==> o.converter.url == Prop(ConverterIn(pp), U("url")) && o.converter.url.v != JStr([])
  ensures var o := Compute(pp, sha, lower); o.Receipt? ==> (o.converter.url.Some? <==> (var u := Prop(ConverterIn(pp), U("url")); u.Some? && u.v.JStr? && |u.v.s| > 0))
  ensures var o := Compute(pp, sha, lower); o.Receipt? ==> o.parameters == Params(pp) && o.receiptVersion == U("1.0")
  ensures var o := Compute(pp, sha, lower); o.Receipt? ==> o.binding == sha(CoreText(o.input, o.output, o.converter, o.parameters))
  ensures var o := Compute(pp, sha, lower); o.Receipt? ==> |o.checks| == 5 && o.checks[0].pass == SHex(o.input.sha) && o.checks[1].pass == SHex(o.output.sha) && o.checks[2].pass == SIdentity(pp) && o.checks[3].pass == !SSelf(pp, lower) && o.checks[4].pass == !SHasPii(pp, lower)
  ensures var o := Compute(pp, sha, lower); o.Receipt? ==> o.checks[0].detail == (if SHex(o.input.sha) then U("valid") else M_IN) && o.checks[1].detail == (if SHex(o.output.sha) then U("valid") else M_OUT)
  ensures var o := Compute(pp, sha, lower); o.Receipt? ==> o.checks[2].detail == (if SIdentity(pp) then U("name and version present") else M_ID) && o.checks[3].detail == (if SSelf(pp, lower) then M_SELF else U("input and output digests differ"))
  ensures var o := Compute(pp, sha, lower); o.Receipt? ==> o.checks[4].detail == (if SHasPii(pp, lower) then U("parameter key(s) look like PII carriers: ") + Join(PiiHits(Params(pp).o, lower), U(", ")) else U("no PII-carrier keys detected"))
  ensures var o := Compute(pp, sha, lower); o.Receipt? ==> o.checks[0].check == U("input_sha256_is_64_hex") && o.checks[1].check == U("output_sha256_is_64_hex") && o.checks[2].check == U("converter_identity_complete") && o.checks[3].check == U("not_self_conversion") && o.checks[4].check == U("parameters_free_of_pii_keys")
  ensures var o := Compute(pp, sha, lower); o.Receipt? ==> o.allPass == SAll(pp, lower)
  ensures var o := Compute(pp, sha, lower); o.Receipt? ==> o.flags == [U("CONVERSION_RECEIPT_BUILT"), if SAll(pp, lower) then U("RECEIPT_CHECKS_PASS") else U("RECEIPT_CHECKS_HAVE_WARNINGS")] + (if SSelf(pp, lower) then [U("SELF_CONVERSION_FLAGGED")] else []) + (if SHasPii(pp, lower) then [U("PII_CARRIER_KEYS_FLAGGED")] else [])
{
  if !AnyThrows(pp) {
    var i := SDigest(pp, U("input_sha256"), lower);
    var o := SDigest(pp, U("output_sha256"), lower);
    HexIsSpec(i); HexIsSpec(o);
    var e := Prop(ConverterIn(pp), U("engine_sha256"));
    if e.Some? && e.v.JStr? { HexIsSpec(lower(e.v.s)); }
    PiiIsSpec(Params(pp).o, lower);
    AllPassIsSpec(Compute(pp, sha, lower).checks);
    var cs := Compute(pp, sha, lower).checks;
    assert AllPass(cs) <==> cs[0].pass && cs[1].pass && cs[2].pass && cs[3].pass && cs[4].pass;
  }
}

method TwinCompute(pp: Opt, sha: str -> str, lower: str -> str) returns (o: Out)
  ensures o.Threw? <==> AnyThrows(pp)
  ensures o.Receipt? ==> o.input.sha == SDigest(pp, U("input_sha256"), lower) && o.output.sha == SDigest(pp, U("output_sha256"), lower)
  ensures o.Receipt? ==> o.input.format == Format(pp, U("source_format")) && o.output.format == Format(pp, U("target_format"))
  ensures o.Receipt? ==> o.input.filename == FileName(pp, U("input_filename")) && o.output.filename == FileName(pp, U("output_filename"))
  ensures o.Receipt? ==> o.converter.name == SName(pp, U("name")) && o.converter.version == SName(pp, U("version"))
  ensures o.Receipt? ==> (o.converter.engine.Some? <==> (var e := Prop(ConverterIn(pp), U("engine_sha256")); e.Some? && e.v.JStr? && SHex(lower(e.v.s))))
  ensures o.Receipt? && o.converter.engine.Some? ==> o.converter.engine.v == JStr(lower(Prop(ConverterIn(pp), U("engine_sha256")).v.s))
  ensures o.Receipt? && o.converter.url.Some? ==> o.converter.url == Prop(ConverterIn(pp), U("url")) && o.converter.url.v != JStr([])
  ensures o.Receipt? ==> (o.converter.url.Some? <==> (var u := Prop(ConverterIn(pp), U("url")); u.Some? && u.v.JStr? && |u.v.s| > 0))
  ensures o.Receipt? ==> o.parameters == Params(pp) && o.receiptVersion == U("1.0")
  ensures o.Receipt? ==> o.binding == sha(CoreText(o.input, o.output, o.converter, o.parameters))
  ensures o.Receipt? ==> |o.checks| == 5 && o.checks[0].pass == SHex(o.input.sha) && o.checks[1].pass == SHex(o.output.sha) && o.checks[2].pass == SIdentity(pp) && o.checks[3].pass == !SSelf(pp, lower) && o.checks[4].pass == !SHasPii(pp, lower)
  ensures o.Receipt? ==> o.checks[0].detail == (if SHex(o.input.sha) then U("valid") else M_IN) && o.checks[1].detail == (if SHex(o.output.sha) then U("valid") else M_OUT)
  ensures o.Receipt? ==> o.checks[2].detail == (if SIdentity(pp) then U("name and version present") else M_ID) && o.checks[3].detail == (if SSelf(pp, lower) then M_SELF else U("input and output digests differ"))
  ensures o.Receipt? ==> o.checks[4].detail == (if SHasPii(pp, lower) then U("parameter key(s) look like PII carriers: ") + Join(PiiHits(Params(pp).o, lower), U(", ")) else U("no PII-carrier keys detected"))
  ensures o.Receipt? ==> o.checks[0].check == U("input_sha256_is_64_hex") && o.checks[1].check == U("output_sha256_is_64_hex") && o.checks[2].check == U("converter_identity_complete") && o.checks[3].check == U("not_self_conversion") && o.checks[4].check == U("parameters_free_of_pii_keys")
  ensures o.Receipt? ==> o.allPass == SAll(pp, lower)
  ensures o.Receipt? ==> o.flags == [U("CONVERSION_RECEIPT_BUILT"), if SAll(pp, lower) then U("RECEIPT_CHECKS_PASS") else U("RECEIPT_CHECKS_HAVE_WARNINGS")] + (if SSelf(pp, lower) then [U("SELF_CONVERSION_FLAGGED")] else []) + (if SHasPii(pp, lower) then [U("PII_CARRIER_KEYS_FLAGGED")] else [])
{
  o := Compute(pp, sha, lower);
  Facts(pp, sha, lower);
}
method TwinComputeFull(pp: Opt, sha: str -> str, lower: str -> str) returns (o: Out) { o := TwinCompute(pp, sha, lower); }

method AssertSpec(pp: Opt, sha: str -> str, lower: str -> str) {
  hide *;
  reveal Params;
  var o := TwinCompute(pp, sha, lower);
  assert o.Threw? <==> AnyThrows(pp);
  assert o.Receipt? ==> o.input.sha == SDigest(pp, U("input_sha256"), lower) && o.output.sha == SDigest(pp, U("output_sha256"), lower);
  assert o.Receipt? ==> o.input.format == Format(pp, U("source_format")) && o.output.format == Format(pp, U("target_format"));
  assert o.Receipt? ==> o.input.filename == FileName(pp, U("input_filename")) && o.output.filename == FileName(pp, U("output_filename"));
  assert o.Receipt? ==> o.converter.name == SName(pp, U("name")) && o.converter.version == SName(pp, U("version"));
  assert o.Receipt? ==> (o.converter.engine.Some? <==> (var e := Prop(ConverterIn(pp), U("engine_sha256")); e.Some? && e.v.JStr? && SHex(lower(e.v.s))));
  assert o.Receipt? && o.converter.engine.Some? ==> o.converter.engine.v == JStr(lower(Prop(ConverterIn(pp), U("engine_sha256")).v.s));
  assert o.Receipt? && o.converter.url.Some? ==> o.converter.url == Prop(ConverterIn(pp), U("url")) && o.converter.url.v != JStr([]);
  assert o.Receipt? ==> (o.converter.url.Some? <==> (var u := Prop(ConverterIn(pp), U("url")); u.Some? && u.v.JStr? && |u.v.s| > 0));
  assert o.Receipt? ==> o.parameters == Params(pp) && o.receiptVersion == U("1.0");
  assert o.Receipt? ==> o.binding == sha(CoreText(o.input, o.output, o.converter, o.parameters));
  assert o.Receipt? ==> |o.checks| == 5 && o.checks[0].pass == SHex(o.input.sha) && o.checks[1].pass == SHex(o.output.sha) && o.checks[2].pass == SIdentity(pp) && o.checks[3].pass == !SSelf(pp, lower) && o.checks[4].pass == !SHasPii(pp, lower);
  assert o.Receipt? ==> o.checks[0].detail == (if SHex(o.input.sha) then U("valid") else M_IN) && o.checks[1].detail == (if SHex(o.output.sha) then U("valid") else M_OUT);
  assert o.Receipt? ==> o.checks[2].detail == (if SIdentity(pp) then U("name and version present") else M_ID) && o.checks[3].detail == (if SSelf(pp, lower) then M_SELF else U("input and output digests differ"));
  assert o.Receipt? ==> o.checks[4].detail == (if SHasPii(pp, lower) then U("parameter key(s) look like PII carriers: ") + Join(PiiHits(Params(pp).o, lower), U(", ")) else U("no PII-carrier keys detected"));
  assert o.Receipt? ==> o.checks[0].check == U("input_sha256_is_64_hex") && o.checks[1].check == U("output_sha256_is_64_hex") && o.checks[2].check == U("converter_identity_complete") && o.checks[3].check == U("not_self_conversion") && o.checks[4].check == U("parameters_free_of_pii_keys");
  assert o.Receipt? ==> o.allPass == SAll(pp, lower);
  assert o.Receipt? ==> o.flags == [U("CONVERSION_RECEIPT_BUILT"), if SAll(pp, lower) then U("RECEIPT_CHECKS_PASS") else U("RECEIPT_CHECKS_HAVE_WARNINGS")] + (if SSelf(pp, lower) then [U("SELF_CONVERSION_FLAGGED")] else []) + (if SHasPii(pp, lower) then [U("PII_CARRIER_KEYS_FLAGGED")] else []);
}

// ---- Witnesses ----

lemma SepStep(p: str, n: int) requires 0 < n <= |p| && p[n - 1] != 47 && p[n - 1] != 92 ensures LastSep(p[..n]) == LastSep(p[..n - 1]) {
  assert p[..n][..n - 1] == p[..n - 1];
}
lemma BaseW(p: str) requires p == [97, 47, 98, 92, 99, 46, 116, 120, 116] ensures LastSep(p) == 3 {
  assert p == p[..9];
  SepStep(p, 9); SepStep(p, 8); SepStep(p, 7); SepStep(p, 6); SepStep(p, 5);
}
lemma WitnessHelpers()
  ensures Basename(U("a/b\\c.txt")) == U("c.txt") && Basename(U("x")) == U("x")
  ensures Trim(U(" \tAB ")) == U("AB")
  ensures Esc([34, 92, 8, 9, 10, 12, 13, 1, 97]) == [92, 34, 92, 92, 92, 98, 92, 116, 92, 110, 92, 102, 92, 114, 92, 117, 48, 48, 48, 49, 97]
  ensures Esc([55357, 56832]) == [55357, 56832] && Esc([56832]) == [92, 117, 100, 101, 48, 48]
  ensures KeyLess(U("2"), U("10")) && KeyLess(U("10"), U("-1")) && !KeyLess(U("a"), U("1")) && KeyLess(U("B"), U("a")) && !IsIndex(U("01"))
  ensures Text(Some(JNum(U("0")))) == [] && Text(Some(JBool(true))) == U("true") && Text(Some(JArr([JNull, JStr(U("b"))]))) == U(",b")
  ensures Throws(JArr([JObj([(U("toString"), JNull)])]))
{
  var p := [97, 47, 98, 92, 99, 46, 116, 120, 116];
  assert U("a/b\\c.txt") == p;
  BaseW(p);
  assert p[4..] == U("c.txt");
  var a := [JNull, JStr(U("b"))];
  assert seq(|a|, i requires 0 <= i < |a| => if a[i].JNull? then [] else ToStr(a[i])) == [[], U("b")];
  assert Join([[], U("b")], U(",")) == U(",b");
  assert TrimLeft(U(" \tAB ")) == U("AB ");
  assert JArr([JObj([(U("toString"), JNull)])]).a[0] == JObj([(U("toString"), JNull)]);
}
// Which values count as absent, which characters are trimmed, and which keys count as personal.
lemma WitnessRules()
  ensures !Truthy(Some(JStr([]))) && !Truthy(Some(JNum(U("0")))) && !Truthy(Some(JBool(false))) && !Truthy(Some(JNull)) && !Truthy(None) && Truthy(Some(JArr([])))
  ensures IsSpace(9) && IsSpace(32) && IsSpace(160) && IsSpace(65279) && !IsSpace(133)
  ensures FileName(Some(JObj([(U("f"), JStr([]))])), U("f")) == None
  ensures IsPii(U("name")) && IsPii(U("email")) && IsPii(U("address")) && IsPii(U("phone")) && IsPii(U("ssn")) && IsPii(U("dob")) && !IsPii(U("Name"))
{
  assert U("Name")[0] != U("name")[0];
}
lemma WitnessSlash()
  ensures LastSep([97, 47, 98]) == 1
{
  assert [97, 47, 98][..2] == [97, 47];
}
lemma WitnessCanon()
  ensures Canon(JObj([(U("b"), JNum(U("1"))), (U("a"), JArr([JNull, JBool(false)]))])) == U("{\"a\":[null,false],\"b\":1}")
{
  var a := JArr([JNull, JBool(false)]);
  assert seq(|a.a|, i requires 0 <= i < |a.a| => Canon(a.a[i])) == [U("null"), U("false")];
  assert Join([U("null"), U("false")], U(",")) == U("null,false");
  assert Canon(a) == U("[null,false]");
  var o := [(U("b"), JNum(U("1"))), (U("a"), a)];
  var l := seq(|o|, i requires 0 <= i < |o| => (o[i].0, Canon(o[i].1)));
  assert l == [(U("b"), U("1")), (U("a"), U("[null,false]"))];
  assert DropProto(l) == l by { assert DropProto(l[1..]) == l[1..]; }
  assert Sort(l) == [l[1], l[0]] by { assert Sort(l[1..]) == [l[1]]; }
  assert Members([l[1], l[0]]) == [Member(l[1]), Member(l[0])];
  assert Esc(U("a")) == U("a") && Esc(U("b")) == U("b");
  assert Member(l[1]) == U("\"a\":[null,false]");
  assert Member(l[0]) == U("\"b\":1");
  assert Join([Member(l[1]), Member(l[0])], U(",")) == U("\"a\":[null,false],\"b\":1");
  assert Braced(l) == U("{\"a\":[null,false],\"b\":1}");
}
