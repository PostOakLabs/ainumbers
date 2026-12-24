// Model of compute() for art-751-sha256-hmac-digest-demonstrator.
// The hash is a parameter H: the proof holds for any function from bytes to bytes.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<Unit>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt<T> = None | Some(v: T)
type Unit = x: int | 0 <= x < 65536
type Byte = x: int | 0 <= x < 256
datatype Out = Out(status: seq<int>, reason: Opt<seq<int>>, alg: seq<int>, mode: Opt<seq<int>>, inLen: Opt<int>, keyLen: Opt<int>, digest: Opt<seq<int>>)

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

const MAX_BYTES: int := 65536
const BLOCK: int := 64

// ---------------- model ----------------
function Get(o: seq<(seq<int>, J)>, k: seq<int>): Opt<J>
{ if |o| == 0 then None else if o[0].0 == k then Some(o[0].1) else Get(o[1..], k) }

// pp || {}: only an object has the fields; any other value reads as {}.
function Field(pp: Opt<J>, k: seq<int>): Opt<J>
{ if pp.Some? && pp.v.JObj? then Get(pp.v.o, k) else None }

predicate IsText(j: Opt<J>, t: seq<int>) { j.Some? && j.v.JStr? && j.v.s == t }

predicate IsHexChar(c: int) { (48 <= c <= 57) || (65 <= c <= 70) || (97 <= c <= 102) }
predicate HexOk(s: seq<Unit>) { |s| % 2 == 0 && forall i | 0 <= i < |s| :: IsHexChar(s[i]) }
function Nib(c: int): int requires IsHexChar(c) ensures 0 <= Nib(c) < 16
{ if c <= 57 then c - 48 else if c <= 70 then c - 55 else c - 87 }
function HexToBytes(s: seq<Unit>): seq<Byte> requires HexOk(s)
{ seq(|s| / 2, i requires 0 <= i < |s| / 2 => (Nib(s[2 * i]) * 16 + Nib(s[2 * i + 1])) as Byte) }

// UTF-8 as the kernel's encoder: a high surrogate followed by a low one is one code point,
// any other surrogate becomes U+FFFD.
function CodeAt(s: seq<Unit>, i: nat): (r: (int, nat))
  requires i < |s|
  ensures 0 <= r.0 < 0x110000 && i < r.1 <= |s| && (r.1 == i + 2 ==> r.0 >= 0x10000) && (r.1 == i + 1 ==> r.0 < 0x10000)
{
  var c: int := s[i];
  var d: int := if i + 1 < |s| then s[i + 1] else 0;
  if 0xD800 <= c <= 0xDBFF then
    (if i + 1 < |s| && 0xDC00 <= d <= 0xDFFF then ((c - 0xD800) * 0x400 + (d - 0xDC00) + 0x10000, i + 2) else (0xFFFD, i + 1))
  else if 0xDC00 <= c <= 0xDFFF then (0xFFFD, i + 1)
  else (c, i + 1)
}
function Enc(code: int): (r: seq<Byte>)
  requires 0 <= code < 0x110000
  ensures 1 <= |r| <= 4 && (code < 0x10000 ==> |r| <= 3)
{
  if code < 0x80 then [code]
  else if code < 0x800 then [0xC0 + code / 64, 0x80 + code % 64]
  else if code < 0x10000 then [0xE0 + code / 4096, 0x80 + (code / 64) % 64, 0x80 + code % 64]
  else [0xF0 + code / 262144, 0x80 + (code / 4096) % 64, 0x80 + (code / 64) % 64, 0x80 + code % 64]
}
function Utf8From(s: seq<Unit>, i: nat, acc: seq<Byte>): seq<Byte>
  requires i <= |s|
  decreases |s| - i
{ if i == |s| then acc else var r := CodeAt(s, i); Utf8From(s, r.1, acc + Enc(r.0)) }

function Utf8(s: seq<Unit>): seq<Byte>
{ Utf8From(s, 0, []) }
by method {
  var a := new Byte[3 * |s|];
  var n := 0;
  var i := 0;
  while i < |s|
    invariant 0 <= i <= |s| && 0 <= n <= 3 * i
    invariant Utf8From(s, 0, []) == Utf8From(s, i, a[..n])
  {
    var r := CodeAt(s, i);
    var e := Enc(r.0);
    ghost var old_a := a[..n];
    forall k | 0 <= k < |e| { a[n + k] := e[k]; }
    assert a[..n + |e|] == old_a + e;
    n := n + |e|;
    i := r.1;
  }
  // a comprehension, not a slice: the compiled slice spreads every element as an argument
  var r := seq(n, k requires 0 <= k < n reads a => a[k]);
  assert r == a[..n];
  return r;
}

function HexDigit(d: int): int requires 0 <= d < 16 { if d < 10 then 48 + d else 87 + d }
function Hex(b: seq<Byte>): seq<int>
{ seq(2 * |b|, k requires 0 <= k < 2 * |b| => HexDigit(if k % 2 == 0 then b[k / 2] / 16 else b[k / 2] % 16)) }

function X(a: Byte, b: Byte): (r: Byte) ensures 0 <= r < 256 { ((a as bv8) ^ (b as bv8)) as int }

function KeyByte(k: seq<Byte>, i: int): Byte { if 0 <= i < |k| then k[i] else 0 }
function KeyPad(k: seq<Byte>, c: Byte): seq<Byte>
{ seq(64, i requires 0 <= i < 64 => X(KeyByte(k, i), c)) }

function Hmac(H: seq<Byte> -> seq<Byte>, key: seq<Byte>, msg: seq<Byte>): seq<Byte>
{
  var k := if |key| > BLOCK then H(key) else key;
  H(KeyPad(k, 0x5c) + H(KeyPad(k, 0x36) + msg))
}

function Rej(mode: Opt<seq<int>>, reason: seq<int>): Out
{ Out(U("rejected"), Some(reason), U("sha-256"), mode, None, None, None) }

opaque function Compute(pp: Opt<J>, H: seq<Byte> -> seq<Byte>): Out
{
  var m := Field(pp, U("mode"));
  var e := Field(pp, U("input_encoding"));
  var inp := Field(pp, U("input"));
  var modeT: seq<int> := if m.Some? && m.v.JStr? then m.v.s else U("sha256");
  if !(m.None? || IsText(m, U("sha256")) || IsText(m, U("hmac_sha256"))) then
    Rej(if m.Some? && m.v.JStr? then Some(m.v.s) else None, U("MODE_UNSUPPORTED"))
  else if !(e.None? || IsText(e, U("utf8")) || IsText(e, U("hex"))) then Rej(Some(modeT), U("INPUT_ENCODING_UNSUPPORTED"))
  else if !(inp.Some? && inp.v.JStr?) then Rej(Some(modeT), U("INPUT_NOT_STRING"))
  else if |inp.v.s| > MAX_BYTES * 2 then Rej(Some(modeT), U("INPUT_TOO_LARGE"))
  else if IsText(e, U("hex")) && !HexOk(inp.v.s) then Rej(Some(modeT), U("INPUT_NOT_HEX"))
  else
    var bytes := if IsText(e, U("hex")) then HexToBytes(inp.v.s) else Utf8(inp.v.s);
    if |bytes| > MAX_BYTES then Rej(Some(modeT), U("INPUT_TOO_LARGE"))
    else if modeT == U("hmac_sha256") then
      var k := Field(pp, U("key_hex"));
      if !(k.Some? && k.v.JStr? && |k.v.s| > 0) then Rej(Some(modeT), U("KEY_MISSING"))
      else if |k.v.s| > MAX_BYTES * 2 || !HexOk(k.v.s) then Rej(Some(modeT), U("KEY_NOT_HEX"))
      else
        var kb := HexToBytes(k.v.s);
        Out(U("ok"), None, U("sha-256"), Some(modeT), Some(|bytes|), Some(|kb|), Some(Hex(Hmac(H, kb, bytes))))
    else Out(U("ok"), None, U("sha-256"), Some(modeT), Some(|bytes|), None, Some(Hex(H(bytes))))
}

// ---------------- specification helpers (written apart from the model) ----------------
function SGet(o: seq<(seq<int>, J)>, k: seq<int>): Opt<J>
  decreases |o|
{
  if |o| == 0 then None
  else
    var r := SGet(o[..|o| - 1], k);
    if r.Some? then r else if o[|o| - 1].0 == k then Some(o[|o| - 1].1) else None
}
function SF(pp: Opt<J>, k: string): Opt<J> { match pp case Some(JObj(o)) => SGet(o, U(k)) case _ => None }
predicate SStr(pp: Opt<J>, k: string) { SF(pp, k).Some? && SF(pp, k).v.JStr? }
function ST(pp: Opt<J>, k: string): seq<Unit> { if SStr(pp, k) then SF(pp, k).v.s else [] }
predicate SModeOk(pp: Opt<J>) { SF(pp, "mode") in {None, Some(JStr(U("sha256"))), Some(JStr(U("hmac_sha256")))} }
predicate SEncOk(pp: Opt<J>) { SF(pp, "input_encoding") in {None, Some(JStr(U("utf8"))), Some(JStr(U("hex")))} }
predicate SHexMode(pp: Opt<J>) { SF(pp, "input_encoding") == Some(JStr(U("hex"))) }
predicate SHmac(pp: Opt<J>) { SF(pp, "mode") == Some(JStr(U("hmac_sha256"))) }
predicate SHexStr(s: seq<Unit>) { |s| % 2 == 0 && forall c | c in s :: c in U("0123456789abcdefABCDEF") }
function SVal(c: int): int { if c < 58 then c - 48 else if c < 97 then c - 55 else c - 87 }
lemma SValRange(c: int) requires c in U("0123456789abcdefABCDEF") ensures 0 <= SVal(c) < 16
{ var t := U("0123456789abcdefABCDEF"); var i :| 0 <= i < |t| && t[i] == c; }
function SDecode(s: seq<Unit>): seq<Byte> requires SHexStr(s) decreases |s|
{ if |s| < 2 then [] else SValRange(s[0]); SValRange(s[1]); assert SHexStr(s[2..]) by { assert forall c | c in s[2..] :: c in s; } [16 * SVal(s[0]) + SVal(s[1])] + SDecode(s[2..]) }
function P64(n: int): int { if n <= 0 then 1 else if n == 1 then 64 else if n == 2 then 4096 else 262144 }
function SEnc(cp: int): seq<Byte> requires 0 <= cp < 0x110000
{
  var n := if cp < 128 then 1 else if cp < 2048 then 2 else if cp < 65536 then 3 else 4;
  var lead := if n == 1 then 0 else if n == 2 then 192 else if n == 3 then 224 else 240;
  [lead + cp / P64(n - 1)] + seq(n - 1, k requires 0 <= k < n - 1 => 128 + (cp / P64(n - 2 - k)) % 64)
}
function SpecU8(s: seq<Unit>): seq<Byte> decreases |s|
{
  if |s| == 0 then []
  else if 0xD800 <= s[0] < 0xDC00 && |s| >= 2 && 0xDC00 <= s[1] < 0xE000 then SEnc(0x10000 + (s[0] as int - 0xD800) * 1024 + (s[1] as int - 0xDC00)) + SpecU8(s[2..])
  else if 0xD800 <= s[0] < 0xE000 then SEnc(0xFFFD) + SpecU8(s[1..])
  else SEnc(s[0]) + SpecU8(s[1..])
}
predicate SInputOk(pp: Opt<J>) { SModeOk(pp) && SEncOk(pp) && SStr(pp, "input") && |ST(pp, "input")| <= 131072 && (if SHexMode(pp) then SHexStr(ST(pp, "input")) else |SpecU8(ST(pp, "input"))| <= 65536) }
predicate SKeyOk(pp: Opt<J>) { SStr(pp, "key_hex") && 0 < |ST(pp, "key_hex")| <= 131072 && SHexStr(ST(pp, "key_hex")) }
function SBytes(pp: Opt<J>): seq<Byte> { if !SHexMode(pp) then SpecU8(ST(pp, "input")) else if SHexStr(ST(pp, "input")) then SDecode(ST(pp, "input")) else [] }
function SpecHex(b: seq<Byte>): seq<int> decreases |b|
{ if |b| == 0 then [] else [U("0123456789abcdef")[b[0] / 16], U("0123456789abcdef")[b[0] % 16]] + SpecHex(b[1..]) }
function SBlock(k: seq<Byte>): seq<Byte> { if |k| >= 64 then k[..64] else k + seq(64 - |k|, _ => 0) }
function SPad(k: seq<Byte>, c: Byte): seq<Byte> { var b := SBlock(k); seq(64, i requires 0 <= i < 64 => X(b[i], c)) }
function SpecHmac(H: seq<Byte> -> seq<Byte>, key: seq<Byte>, msg: seq<Byte>): seq<Byte>
{ var k := if |key| <= 64 then key else H(key); H(SPad(k, 92) + H(SPad(k, 54) + msg)) }
function SKeyBytes(pp: Opt<J>): seq<Byte> { if SHexStr(ST(pp, "key_hex")) then SDecode(ST(pp, "key_hex")) else [] }

// ---------------- the model agrees with the specification helpers ----------------
lemma GetSnoc(a: seq<(seq<int>, J)>, x: (seq<int>, J), k: seq<int>)
  ensures Get(a + [x], k) == (if Get(a, k).Some? then Get(a, k) else if x.0 == k then Some(x.1) else None)
{ if |a| > 0 { assert (a + [x])[1..] == a[1..] + [x]; GetSnoc(a[1..], x, k); } }

lemma GetEq(o: seq<(seq<int>, J)>, k: seq<int>)
  ensures Get(o, k) == SGet(o, k)
  decreases |o|
{
  if |o| > 0 {
    var a := o[..|o| - 1];
    assert o == a + [o[|o| - 1]];
    GetSnoc(a, o[|o| - 1], k);
    GetEq(a, k);
  }
}

lemma FieldEq(pp: Opt<J>, k: string)
  ensures Field(pp, U(k)) == SF(pp, k)
{ if pp.Some? && pp.v.JObj? { GetEq(pp.v.o, U(k)); } }

lemma HexCharEq(c: int)
  ensures IsHexChar(c) <==> c in U("0123456789abcdefABCDEF")
{ assert U("0123456789abcdefABCDEF") == [48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 97, 98, 99, 100, 101, 102, 65, 66, 67, 68, 69, 70]; }

lemma HexOkEq(s: seq<Unit>)
  ensures HexOk(s) <==> SHexStr(s)
{
  forall i | 0 <= i < |s| { HexCharEq(s[i]); }
  if HexOk(s) { forall c | c in s ensures c in U("0123456789abcdefABCDEF") { var i :| 0 <= i < |s| && s[i] == c; } }
}

lemma DecodeEq(s: seq<Unit>)
  requires HexOk(s)
  ensures SHexStr(s) && HexToBytes(s) == SDecode(s)
  decreases |s|
{
  HexOkEq(s);
  if |s| >= 2 {
    var t := s[2..];
    assert HexOk(t) by { assert forall i | 0 <= i < |t| :: t[i] == s[i + 2]; }
    DecodeEq(t);
    HexCharEq(s[0]); HexCharEq(s[1]);
    assert HexToBytes(s) == [16 * SVal(s[0]) + SVal(s[1])] + HexToBytes(t);
  }
}

lemma EncEq(c: int)
  requires 0 <= c < 0x110000
  ensures Enc(c) == SEnc(c)
{}

lemma Utf8Eq(s: seq<Unit>, i: nat, acc: seq<Byte>)
  requires i <= |s|
  ensures Utf8From(s, i, acc) == acc + SpecU8(s[i..])
  decreases |s| - i
{
  if i < |s| {
    var r := CodeAt(s, i);
    EncEq(r.0);
    Utf8Eq(s, r.1, acc + Enc(r.0));
    var t := s[i..];
    assert t[1..] == s[i + 1..];
    if r.1 == i + 2 { assert t[2..] == s[i + 2..]; }
  } else { assert s[i..] == []; }
}

lemma HexEq(b: seq<Byte>)
  ensures Hex(b) == SpecHex(b)
  decreases |b|
{
  var D := U("0123456789abcdef");
  assert D == [48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 97, 98, 99, 100, 101, 102];
  if |b| > 0 {
    HexEq(b[1..]);
    assert Hex(b) == [D[b[0] / 16], D[b[0] % 16]] + Hex(b[1..]);
  }
}

lemma HmacEq(H: seq<Byte> -> seq<Byte>, key: seq<Byte>, msg: seq<Byte>)
  ensures Hmac(H, key, msg) == SpecHmac(H, key, msg)
{
  var k := if |key| > BLOCK then H(key) else key;
  assert KeyPad(k, 0x36) == SPad(k, 54);
  assert KeyPad(k, 0x5c) == SPad(k, 92);
}

// ---------------- the stated properties ----------------
lemma Props(pp: Opt<J>, H: seq<Byte> -> seq<Byte>)
  ensures var o := Compute(pp, H); o.alg == U("sha-256") && o.status == (if o.reason.None? then U("ok") else U("rejected")) && (o.reason.Some? ==> o.inLen.None? && o.keyLen.None? && o.digest.None?)
  ensures var o := Compute(pp, H); o.reason.None? <==> SInputOk(pp) && (SHmac(pp) ==> SKeyOk(pp))
  ensures var o := Compute(pp, H); !SModeOk(pp) ==> o.reason == Some(U("MODE_UNSUPPORTED")) && o.mode == (if SStr(pp, "mode") then Some(ST(pp, "mode")) else None)
  ensures var o := Compute(pp, H); SModeOk(pp) ==> o.mode == Some(if SHmac(pp) then U("hmac_sha256") else U("sha256"))
  ensures var o := Compute(pp, H); SModeOk(pp) && !SEncOk(pp) ==> o.reason == Some(U("INPUT_ENCODING_UNSUPPORTED"))
  ensures var o := Compute(pp, H); SModeOk(pp) && SEncOk(pp) && !SStr(pp, "input") ==> o.reason == Some(U("INPUT_NOT_STRING"))
  ensures var o := Compute(pp, H); SModeOk(pp) && SEncOk(pp) && |ST(pp, "input")| > 131072 ==> o.reason == Some(U("INPUT_TOO_LARGE"))
  ensures var o := Compute(pp, H); SModeOk(pp) && SEncOk(pp) && SStr(pp, "input") && |ST(pp, "input")| <= 131072 && SHexMode(pp) && !SHexStr(ST(pp, "input")) ==> o.reason == Some(U("INPUT_NOT_HEX"))
  ensures var o := Compute(pp, H); SModeOk(pp) && SEncOk(pp) && |ST(pp, "input")| <= 131072 && !SHexMode(pp) && |SpecU8(ST(pp, "input"))| > 65536 ==> o.reason == Some(U("INPUT_TOO_LARGE"))
  ensures var o := Compute(pp, H); SInputOk(pp) && SHmac(pp) && !(SStr(pp, "key_hex") && |ST(pp, "key_hex")| > 0) ==> o.reason == Some(U("KEY_MISSING"))
  ensures var o := Compute(pp, H); SInputOk(pp) && SHmac(pp) && |ST(pp, "key_hex")| > 0 && !SKeyOk(pp) ==> o.reason == Some(U("KEY_NOT_HEX"))
  ensures var o := Compute(pp, H); o.reason.None? && SHexMode(pp) ==> o.inLen == Some(|ST(pp, "input")| / 2)
  ensures var o := Compute(pp, H); o.reason.None? && !SHexMode(pp) ==> o.inLen == Some(|SpecU8(ST(pp, "input"))|)
  ensures var o := Compute(pp, H); o.reason.None? && !SHmac(pp) ==> o.keyLen.None? && o.digest == Some(SpecHex(H(SBytes(pp))))
  ensures var o := Compute(pp, H); o.reason.None? && SHmac(pp) ==> o.keyLen == Some(|ST(pp, "key_hex")| / 2) && o.digest == Some(SpecHex(SpecHmac(H, SKeyBytes(pp), SBytes(pp))))
{
  reveal Compute();
  FieldEq(pp, "mode"); FieldEq(pp, "input_encoding"); FieldEq(pp, "input"); FieldEq(pp, "key_hex");
  var s := ST(pp, "input");
  HexOkEq(s);
  HexOkEq(ST(pp, "key_hex"));
  Utf8Eq(s, 0, []);
  assert s[0..] == s;
  if HexOk(s) { DecodeEq(s); }
  if HexOk(ST(pp, "key_hex")) { DecodeEq(ST(pp, "key_hex")); }
  var o := Compute(pp, H);
  if o.reason.None? {
    var bytes := if IsText(Field(pp, U("input_encoding")), U("hex")) then HexToBytes(s) else Utf8(s);
    assert bytes == SBytes(pp);
    if SHmac(pp) {
      assert HexToBytes(ST(pp, "key_hex")) == SKeyBytes(pp);
      HmacEq(H, SKeyBytes(pp), SBytes(pp));
      HexEq(Hmac(H, SKeyBytes(pp), SBytes(pp)));
    } else {
      HexEq(H(SBytes(pp)));
    }
  }
}

method TwinCompute(pp: Opt<J>, H: seq<Byte> -> seq<Byte>) returns (o: Out)
  ensures o.alg == U("sha-256")
  ensures o.status == (if o.reason.None? then U("ok") else U("rejected"))
  ensures o.reason.Some? ==> o.inLen.None? && o.keyLen.None? && o.digest.None?
  ensures o.reason.None? <==> SInputOk(pp) && (SHmac(pp) ==> SKeyOk(pp))
  ensures !SModeOk(pp) ==> o.reason == Some(U("MODE_UNSUPPORTED")) && o.mode == (if SStr(pp, "mode") then Some(ST(pp, "mode")) else None)
  ensures SModeOk(pp) ==> o.mode == Some(if SHmac(pp) then U("hmac_sha256") else U("sha256"))
  ensures SModeOk(pp) && !SEncOk(pp) ==> o.reason == Some(U("INPUT_ENCODING_UNSUPPORTED"))
  ensures SModeOk(pp) && SEncOk(pp) && !SStr(pp, "input") ==> o.reason == Some(U("INPUT_NOT_STRING"))
  ensures SModeOk(pp) && SEncOk(pp) && |ST(pp, "input")| > 131072 ==> o.reason == Some(U("INPUT_TOO_LARGE"))
  ensures SModeOk(pp) && SEncOk(pp) && SStr(pp, "input") && |ST(pp, "input")| <= 131072 && SHexMode(pp) && !SHexStr(ST(pp, "input")) ==> o.reason == Some(U("INPUT_NOT_HEX"))
  ensures SModeOk(pp) && SEncOk(pp) && |ST(pp, "input")| <= 131072 && !SHexMode(pp) && |SpecU8(ST(pp, "input"))| > 65536 ==> o.reason == Some(U("INPUT_TOO_LARGE"))
  ensures SInputOk(pp) && SHmac(pp) && !(SStr(pp, "key_hex") && |ST(pp, "key_hex")| > 0) ==> o.reason == Some(U("KEY_MISSING"))
  ensures SInputOk(pp) && SHmac(pp) && |ST(pp, "key_hex")| > 0 && !SKeyOk(pp) ==> o.reason == Some(U("KEY_NOT_HEX"))
  ensures o.reason.None? && SHexMode(pp) ==> o.inLen == Some(|ST(pp, "input")| / 2)
  ensures o.reason.None? && !SHexMode(pp) ==> o.inLen == Some(|SpecU8(ST(pp, "input"))|)
  ensures o.reason.None? && !SHmac(pp) ==> o.keyLen.None? && o.digest == Some(SpecHex(H(SBytes(pp))))
  ensures o.reason.None? && SHmac(pp) ==> o.keyLen == Some(|ST(pp, "key_hex")| / 2) && o.digest == Some(SpecHex(SpecHmac(H, SKeyBytes(pp), SBytes(pp))))
{
  o := Compute(pp, H);
  Props(pp, H);
}

method TwinComputeFull(pp: Opt<J>, H: seq<Byte> -> seq<Byte>) returns (o: Out)
{
  o := TwinCompute(pp, H);
}

method AssertSpec(pp: Opt<J>, H: seq<Byte> -> seq<Byte>)
{
  var o := TwinCompute(pp, H);
  assert o.alg == U("sha-256");
  assert o.status == (if o.reason.None? then U("ok") else U("rejected"));
  assert o.reason.Some? ==> o.inLen.None? && o.keyLen.None? && o.digest.None?;
  assert o.reason.None? <==> SInputOk(pp) && (SHmac(pp) ==> SKeyOk(pp));
  assert !SModeOk(pp) ==> o.reason == Some(U("MODE_UNSUPPORTED")) && o.mode == (if SStr(pp, "mode") then Some(ST(pp, "mode")) else None);
  assert SModeOk(pp) ==> o.mode == Some(if SHmac(pp) then U("hmac_sha256") else U("sha256"));
  assert SModeOk(pp) && !SEncOk(pp) ==> o.reason == Some(U("INPUT_ENCODING_UNSUPPORTED"));
  assert SModeOk(pp) && SEncOk(pp) && !SStr(pp, "input") ==> o.reason == Some(U("INPUT_NOT_STRING"));
  assert SModeOk(pp) && SEncOk(pp) && |ST(pp, "input")| > 131072 ==> o.reason == Some(U("INPUT_TOO_LARGE"));
  assert SModeOk(pp) && SEncOk(pp) && SStr(pp, "input") && |ST(pp, "input")| <= 131072 && SHexMode(pp) && !SHexStr(ST(pp, "input")) ==> o.reason == Some(U("INPUT_NOT_HEX"));
  assert SModeOk(pp) && SEncOk(pp) && |ST(pp, "input")| <= 131072 && !SHexMode(pp) && |SpecU8(ST(pp, "input"))| > 65536 ==> o.reason == Some(U("INPUT_TOO_LARGE"));
  assert SInputOk(pp) && SHmac(pp) && !(SStr(pp, "key_hex") && |ST(pp, "key_hex")| > 0) ==> o.reason == Some(U("KEY_MISSING"));
  assert SInputOk(pp) && SHmac(pp) && |ST(pp, "key_hex")| > 0 && !SKeyOk(pp) ==> o.reason == Some(U("KEY_NOT_HEX"));
  assert o.reason.None? && SHexMode(pp) ==> o.inLen == Some(|ST(pp, "input")| / 2);
  assert o.reason.None? && !SHexMode(pp) ==> o.inLen == Some(|SpecU8(ST(pp, "input"))|);
  assert o.reason.None? && !SHmac(pp) ==> o.keyLen.None? && o.digest == Some(SpecHex(H(SBytes(pp))));
  assert o.reason.None? && SHmac(pp) ==> o.keyLen == Some(|ST(pp, "key_hex")| / 2) && o.digest == Some(SpecHex(SpecHmac(H, SKeyBytes(pp), SBytes(pp))));
}

lemma SGet3(a: (seq<int>, J), b: (seq<int>, J), c: (seq<int>, J), k: seq<int>)
  ensures SGet([a, b], k) == (if a.0 == k then Some(a.1) else if b.0 == k then Some(b.1) else None)
  ensures SGet([a, b, c], k) == (if a.0 == k then Some(a.1) else if b.0 == k then Some(b.1) else if c.0 == k then Some(c.1) else None)
{
  assert [a][..0] == [];
  assert SGet([a], k) == (if a.0 == k then Some(a.1) else None);
  assert [a, b][..1] == [a];
  assert [a, b, c][..2] == [a, b];
}

lemma Lits()
  ensures U("mode") == [109, 111, 100, 101]
  ensures U("input") == [105, 110, 112, 117, 116]
  ensures U("input_encoding") == [105, 110, 112, 117, 116, 95, 101, 110, 99, 111, 100, 105, 110, 103]
  ensures U("key_hex") == [107, 101, 121, 95, 104, 101, 120]
  ensures U("hmac_sha256") == [104, 109, 97, 99, 95, 115, 104, 97, 50, 53, 54]
  ensures U("sha256") == [115, 104, 97, 50, 53, 54]
  ensures U("hex") == [104, 101, 120]
  ensures U("utf8") == [117, 116, 102, 56]
  ensures U("4a656665") == [52, 97, 54, 53, 54, 54, 54, 53]
  ensures U("zz") == [122, 122]
  ensures U("0123456789abcdefABCDEF") == [48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 97, 98, 99, 100, 101, 102, 65, 66, 67, 68, 69, 70]
  ensures U("61efbfbd62") == [54, 49, 101, 102, 98, 102, 98, 100, 54, 50]
  ensures U("16") == [49, 54]
  ensures U("0123456789abcdef") == [48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 97, 98, 99, 100, 101, 102]
{}

// ---------------- witness lemmas ----------------
// With the identity as the hash, the digest shows the bytes: a lone surrogate becomes EF BF BD.
lemma WitnessLoneSurrogate()
  ensures Compute(Some(JObj([(U("input"), JStr([97, 0xD800, 98]))])), (x: seq<Byte>) => x).digest == Some(U("61efbfbd62"))
  ensures Compute(Some(JObj([(U("input"), JStr([0xD83D, 0xDE00]))])), (x: seq<Byte>) => x).inLen == Some(4)
{
  var pp := Some(JObj([(U("input"), JStr([97, 0xD800, 98]))]));
  Lits();
  assert SF(pp, "mode") == None && SF(pp, "input_encoding") == None && SF(pp, "input") == Some(JStr([97, 0xD800, 98]));
  Props(pp, (x: seq<Byte>) => x);
  assert SpecU8([97, 0xD800, 98]) == [97, 0xEF, 0xBF, 0xBD, 98];
  assert SpecHex([97, 0xEF, 0xBF, 0xBD, 98]) == U("61efbfbd62");
  var qq := Some(JObj([(U("input"), JStr([0xD83D, 0xDE00]))]));
  assert SF(qq, "mode") == None && SF(qq, "input_encoding") == None && SF(qq, "input") == Some(JStr([0xD83D, 0xDE00]));
  Props(qq, (x: seq<Byte>) => x);
  assert SpecU8([0xD83D, 0xDE00]) == [0xF0, 0x9F, 0x98, 0x80];
}

// HMAC with a hash that keeps only the first byte: the digest is the first key byte XOR 0x5c.
lemma WitnessHmac()
  ensures var o := Compute(Some(JObj([(U("mode"), JStr(U("hmac_sha256"))), (U("input"), JStr([])), (U("key_hex"), JStr(U("4a656665")))])), (x: seq<Byte>) => if |x| > 0 then [x[0]] else []); o.keyLen == Some(4) && o.inLen == Some(0) && o.digest == Some(U("16"))
{
  var pp := Some(JObj([(U("mode"), JStr(U("hmac_sha256"))), (U("input"), JStr([])), (U("key_hex"), JStr(U("4a656665")))]));
  var H := (x: seq<Byte>) => if |x| > 0 then [x[0]] else [];
  Lits();
  SGet3((U("mode"), JStr(U("hmac_sha256"))), (U("input"), JStr([])), (U("key_hex"), JStr(U("4a656665"))), U("mode"));
  SGet3((U("mode"), JStr(U("hmac_sha256"))), (U("input"), JStr([])), (U("key_hex"), JStr(U("4a656665"))), U("input"));
  SGet3((U("mode"), JStr(U("hmac_sha256"))), (U("input"), JStr([])), (U("key_hex"), JStr(U("4a656665"))), U("input_encoding"));
  SGet3((U("mode"), JStr(U("hmac_sha256"))), (U("input"), JStr([])), (U("key_hex"), JStr(U("4a656665"))), U("key_hex"));
  assert SF(pp, "mode") == Some(JStr(U("hmac_sha256"))) && SF(pp, "input_encoding") == None && SF(pp, "input") == Some(JStr([])) && SF(pp, "key_hex") == Some(JStr(U("4a656665")));
  Props(pp, H);
  assert SHexStr(U("4a656665"));
  assert SDecode(U("4a656665")) == [0x4a, 0x65, 0x66, 0x65];
  assert X(0x4a, 92) == 0x16;
  assert SpecHex([0x16]) == U("16");
}

// Rejections: a number as mode echoes no mode; bad hex keeps the default mode.
lemma WitnessRejections()
  ensures var o := Compute(Some(JObj([(U("mode"), JNum(5.0))])), (x: seq<Byte>) => x); o.reason == Some(U("MODE_UNSUPPORTED")) && o.mode.None?
  ensures var o := Compute(Some(JObj([(U("input"), JStr(U("zz"))), (U("input_encoding"), JStr(U("hex")))])), (x: seq<Byte>) => x); o.reason == Some(U("INPUT_NOT_HEX")) && o.mode == Some(U("sha256"))
{
  Lits();
  assert SF(Some(JObj([(U("mode"), JNum(5.0))])), "mode") == Some(JNum(5.0));
  Props(Some(JObj([(U("mode"), JNum(5.0))])), (x: seq<Byte>) => x);
  var pp := Some(JObj([(U("input"), JStr(U("zz"))), (U("input_encoding"), JStr(U("hex")))]));
  SGet3((U("input"), JStr(U("zz"))), (U("input_encoding"), JStr(U("hex"))), (U("input"), JNull), U("mode"));
  SGet3((U("input"), JStr(U("zz"))), (U("input_encoding"), JStr(U("hex"))), (U("input"), JNull), U("input"));
  SGet3((U("input"), JStr(U("zz"))), (U("input_encoding"), JStr(U("hex"))), (U("input"), JNull), U("input_encoding"));
  assert SF(pp, "mode") == None && SF(pp, "input_encoding") == Some(JStr(U("hex"))) && SF(pp, "input") == Some(JStr(U("zz")));
  Props(pp, (x: seq<Byte>) => x);
  assert !SHexStr(U("zz")) by { assert U("zz")[0] == 122; assert 122 !in U("0123456789abcdefABCDEF"); }
}
