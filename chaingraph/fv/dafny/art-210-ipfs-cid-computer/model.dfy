// Text is a sequence of UTF-16 code units. A JSON number carries its exact value and the text JavaScript prints for it.
type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
// Output values, converted to JavaScript by the driver.
datatype O = ONull | OBool(b: bool) | OInt(i: int) | OReal(r: real) | OStr(s: str) | OArr(a: seq<O>) | OObj(o: seq<(str, O)>)

function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
function Prop(v: Opt, k: str): Opt { if v.Some? && v.v.JObj? then Find(v.v.o, k) else None }
predicate Truthy(v: Opt) {
  v.Some? && match v.v {
    case JNull => false
    case JBool(b) => b
    case JNum(r, _) => r != 0.0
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
  case JNum(_, t) => t
  case JStr(s) => s
  case JArr(a) => Join(seq(|a|, i requires 0 <= i < |a| => if a[i].JNull? then [] else ToStr(a[i])), U(","))
  case JObj(_) => U("[object Object]")
}
// String.prototype.trim: white space and line terminators.
predicate Space(c: int) {
  9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}
function TrimL(s: str): str { if |s| > 0 && Space(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: str): str { if |s| > 0 && Space(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: str): str { TrimR(TrimL(s)) }
function NatStr(n: nat): str decreases n { if n < 10 then [48 + n] else NatStr(n / 10) + [48 + n % 10] }
function IntStr(n: int): str { if n < 0 then [45] + NatStr(-n) else NatStr(n) }
function MapO<T>(f: T -> O, s: seq<T>): seq<O> { seq(|s|, i requires 0 <= i < |s| => f(s[i])) }

// sha is SHA-256, taken as given: bytes in, 32 bytes out.
datatype Codec = Codec(name: str, byte: int, text: str)
datatype Out = Out(cid: str, codec: str, codecCode: str, fn: str, fnCode: str, digestLength: int, digestHex: str, cidHex: str, byteLength: int, verified: bool, disclaimer: str)

// UTF-8 as the tool encodes UTF-16 code units. A high surrogate takes whatever unit follows it.
function Four(cp: int): seq<int> { [240 + (cp / 262144) % 8, 128 + (cp / 4096) % 64, 128 + (cp / 64) % 64, 128 + cp % 64] }
function Utf8(s: str): seq<int> decreases |s| {
  if |s| == 0 then [] else
  var c := s[0];
  if c < 128 then [c] + Utf8(s[1..])
  else if c < 2048 then [192 + c / 64, 128 + c % 64] + Utf8(s[1..])
  else if 55296 <= c <= 56319 then
    // With nothing after it the code point is NaN, and every shifted part of NaN is 0.
    (if |s| == 1 then [240, 128, 128, 128] else Four(65536 + (c - 55296) * 1024 + (s[1] - 56320)) + Utf8(s[2..]))
  else [224 + c / 4096, 128 + (c / 64) % 64, 128 + c % 64] + Utf8(s[1..])
}
function Pow2(n: nat): nat ensures Pow2(n) > 0 { if n == 0 then 1 else 2 * Pow2(n - 1) }
function Letter(i: int): int { if 0 <= i < 26 then 97 + i else 24 + i }
// Emit whole 5-bit groups while at least five bits are waiting.
function Drain(value: int, bits: nat, out: str): (str, nat) decreases bits {
  if bits < 5 then (out, bits) else Drain(value, bits - 5, out + [Letter((value / Pow2(bits - 5)) % 32)])
}
function Base32(b: seq<int>, value: int, bits: nat, out: str): str decreases |b| {
  if |b| == 0 then (if bits > 0 && bits <= 5 then out + [Letter((value * Pow2(5 - bits)) % 32)] else out) else
  var v := (value * 256 + b[0]) % 65536; var d := Drain(v, bits + 8, out);
  Base32(b[1..], v, d.1, d.0)
}
function Digit(d: int): int { if d < 10 then 48 + d else 87 + d }
function Hex(b: seq<int>): str { if |b| == 0 then [] else [Digit((b[0] / 16) % 16), Digit(b[0] % 16)] + Hex(b[1..]) }

// A codec name that is a member of Object.prototype passes the tool's lookup. Its "code" is not a number:
// the byte stored in the CID is 0, and codec_code is the member printed as text.
function Inherited(n: str): bool {
  n == U("constructor") || n == U("__defineGetter__") || n == U("__defineSetter__") || n == U("hasOwnProperty") || n == U("__lookupGetter__")
  || n == U("__lookupSetter__") || n == U("isPrototypeOf") || n == U("propertyIsEnumerable") || n == U("toString") || n == U("valueOf")
  || n == U("__proto__") || n == U("toLocaleString")
}
function Printed(n: str): str {
  if n == U("__proto__") then U("[object Object]")
  else U("function ") + (if n == U("constructor") then U("Object") else n) + U("() { [native code] }")
}
function TextOf(pp: J): str { var v := Prop(Some(pp), U("text")); if v.Some? && v.v.JStr? then v.v.s else [] }
function CodecName(pp: J): Opt { Prop(Some(pp), U("codec")) }
function CodecOf(pp: J): Codec {
  var v := CodecName(pp);
  if v.Some? && v.v.JStr? && v.v.s == U("dag-pb") then Codec(U("dag-pb"), 112, U("70"))
  else if v.Some? && v.v.JStr? && Inherited(v.v.s) then Codec(v.v.s, 0, Printed(v.v.s))
  else Codec(U("raw"), 85, U("55"))
}
function CidBytes(pp: J, sha: seq<int> -> seq<int>): seq<int> { [1, CodecOf(pp).byte, 18, 32] + sha(Utf8(TextOf(pp))) }
function Disclaimer(): str { U("Not legal advice. CID is computed from your input text only. No pinning, no network. Verify against ipfs add --cid-version=1 for your codec before use.") }

method TwinCompute(pp: J, sha: seq<int> -> seq<int>) returns (o: Out)
  ensures o.cid == [98] + Base32([1, CodecOf(pp).byte, 18, 32] + sha(Utf8(TextOf(pp))), 0, 0, [])
  ensures o.codec == CodecOf(pp).name
  ensures CodecName(pp).None? || !CodecName(pp).v.JStr? ==> o.codec == U("raw") && o.codecCode == U("0x55")
  ensures CodecName(pp).Some? && CodecName(pp).v.JStr? && CodecName(pp).v.s == U("dag-pb") ==> o.codecCode == U("0x70")
  ensures o.codecCode == U("0x") + CodecOf(pp).text
  ensures CodecName(pp).Some? && CodecName(pp).v.JStr? && CodecName(pp).v.s == U("dag-pb") ==> o.cidHex == Hex([1, 112, 18, 32] + sha(Utf8(TextOf(pp))))
  ensures CodecName(pp).Some? && CodecName(pp).v.JStr? && CodecName(pp).v.s != U("dag-pb") && Inherited(CodecName(pp).v.s) ==> o.cidHex == Hex([1, 0, 18, 32] + sha(Utf8(TextOf(pp))))
  ensures o.fn == U("sha2-256") && o.fnCode == U("0x12")
  ensures o.digestLength == 32
  ensures o.digestHex == Hex(sha(Utf8(TextOf(pp))))
  ensures o.cidHex == Hex([1, CodecOf(pp).byte, 18, 32] + sha(Utf8(TextOf(pp))))
  ensures o.byteLength == |Utf8(TextOf(pp))|
  ensures o.verified
  ensures o.disclaimer == Disclaimer()
{
  var bytes := Utf8(TextOf(pp)); var digest := sha(bytes); var c := CodecOf(pp); var cid := [1, c.byte, 18, 32] + digest;
  o := Out([98] + Base32(cid, 0, 0, []), c.name, U("0x") + c.text, U("sha2-256"), U("0x12"), 32, Hex(digest), Hex(cid), |bytes|, true, Disclaimer());
}
method AssertSpec(pp: J, sha: seq<int> -> seq<int>) {
  hide *;
  var o := TwinCompute(pp, sha);
  assert o.cid == [98] + Base32([1, CodecOf(pp).byte, 18, 32] + sha(Utf8(TextOf(pp))), 0, 0, []);
  assert o.codec == CodecOf(pp).name;
  assert CodecName(pp).None? || !CodecName(pp).v.JStr? ==> o.codec == U("raw") && o.codecCode == U("0x55");
  assert CodecName(pp).Some? && CodecName(pp).v.JStr? && CodecName(pp).v.s == U("dag-pb") ==> o.codecCode == U("0x70");
  assert o.codecCode == U("0x") + CodecOf(pp).text;
  assert CodecName(pp).Some? && CodecName(pp).v.JStr? && CodecName(pp).v.s == U("dag-pb") ==> o.cidHex == Hex([1, 112, 18, 32] + sha(Utf8(TextOf(pp))));
  assert CodecName(pp).Some? && CodecName(pp).v.JStr? && CodecName(pp).v.s != U("dag-pb") && Inherited(CodecName(pp).v.s) ==> o.cidHex == Hex([1, 0, 18, 32] + sha(Utf8(TextOf(pp))));
  assert o.fn == U("sha2-256") && o.fnCode == U("0x12");
  assert o.digestLength == 32;
  assert o.digestHex == Hex(sha(Utf8(TextOf(pp))));
  assert o.cidHex == Hex([1, CodecOf(pp).byte, 18, 32] + sha(Utf8(TextOf(pp))));
  assert o.byteLength == |Utf8(TextOf(pp))|;
  assert o.verified;
  assert o.disclaimer == Disclaimer();
}
lemma EncodingExample()
  ensures Utf8([65]) == [65] && Utf8([233]) == [195, 169] && Utf8([8364]) == [226, 130, 172]
  ensures Utf8([55357, 56832]) == [240, 159, 152, 128] && Utf8([55357]) == [240, 128, 128, 128]
  ensures Utf8([127]) == [127] && Utf8([128]) == [194, 128]
  ensures Utf8([2047]) == [223, 191] && Utf8([2048]) == [224, 160, 128]
  ensures Utf8([56319, 56320]) == [244, 143, 176, 128]
{}
lemma Base32Example()
  ensures Base32([102], 0, 0, []) == [109, 121]
  ensures Hex([0, 171]) == [48, 48, 97, 98]
  ensures Letter(0) == 97 && Letter(25) == 122 && Letter(26) == 50 && Letter(31) == 55
{}
