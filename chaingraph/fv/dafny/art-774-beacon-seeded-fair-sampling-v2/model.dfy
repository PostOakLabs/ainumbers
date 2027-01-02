// Dafny model of compute() for art-774-beacon-seeded-fair-sampling-v2.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// The HMAC-SHA256 over bytes is a parameter H(key bytes, message bytes) -> digest bytes; every property holds for any H.
// The model covers what goes into each HMAC (the UTF-8 bytes of the key and message texts, in the kernel's order),
// the lower-case hex text of each digest, the 32-bit draw read from its first 8 hex characters, the threshold
// rejection and the partial Fisher-Yates walk.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype TOpt = TNone | TSome(t: seq<int>)
datatype IOpt = INone | ISome(n: int)
datatype Entry = Entry(draw: int, hex: seq<int>, sel: bool, position: int, swap: int, picked: int)
datatype Out = Out(fits: bool, refused: bool, reasons: seq<seq<int>>, source: TOpt, round: TOpt, randomness: TOpt, manifest: TOpt,
  itemCount: IOpt, sampleSize: IOpt, alg: TOpt, seed: seq<int>, selected: seq<int>, draws: int, rejects: int, transcript: seq<Entry>, truncated: bool)

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

// ---- JavaScript Number(value) for JSON values, kept exact. ----
datatype Num = Fin(r: real) | PInf | NInf | NaN

function Pow10(n: nat): nat { if n == 0 then 1 else 10 * Pow10(n - 1) }
lemma Pow10Pos(n: nat) ensures Pow10(n) >= 1 { }

predicate IsWs(c: int) {
  var k := c;
  k == 0x09 || k == 0x0B || k == 0x0C || k == 0x20 || k == 0xA0 || k == 0xFEFF || k == 0x0A || k == 0x0D || k == 0x2028 || k == 0x2029
  || k == 0x1680 || (0x2000 <= k <= 0x200A) || k == 0x202F || k == 0x205F || k == 0x3000
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }

predicate IsDigit(c: int) { '0' as int <= c <= '9' as int }
function DigitVal(c: int): nat requires IsDigit(c) { (c - '0' as int) as nat }
predicate AllDigits(s: seq<int>) { forall i :: 0 <= i < |s| ==> IsDigit(s[i]) }
function DigitsVal(s: seq<int>): nat requires AllDigits(s) decreases |s| { if |s| == 0 then 0 else DigitsVal(s[..|s| - 1]) * 10 + DigitVal(s[|s| - 1]) }

function HexVal(c: int): int {
  if '0' as int <= c <= '9' as int then c - '0' as int
  else if 'a' as int <= c <= 'f' as int then c - 'a' as int + 10
  else if 'A' as int <= c <= 'F' as int then c - 'A' as int + 10
  else -1
}
function RadixVal(s: seq<int>, base: int): int requires 2 <= base decreases |s| {
  if |s| == 0 then 0
  else var d := HexVal(s[|s| - 1]); var rest := RadixVal(s[..|s| - 1], base);
    if d < 0 || d >= base || rest < 0 then -1 else rest * base + d
}
function IndexOf(s: seq<int>, c: int): int decreases |s| {
  if |s| == 0 then -1 else if s[0] == c then 0 else var k := IndexOf(s[1..], c); if k < 0 then -1 else k + 1
}
lemma IndexOfBound(s: seq<int>, c: int) ensures -1 <= IndexOf(s, c) < |s| decreases |s| { if |s| > 0 { IndexOfBound(s[1..], c); } }
datatype Opt2 = None2 | Some2(x: real)
function Mantissa(m: seq<int>): Opt2 {
  IndexOfBound(m, '.' as int);
  var dot := IndexOf(m, '.' as int);
  if dot < 0 then (if |m| > 0 && AllDigits(m) then Some2(DigitsVal(m) as real) else None2)
  else
    var ip := m[..dot]; var fp := m[dot + 1..];
    if (|ip| + |fp|) > 0 && AllDigits(ip) && AllDigits(fp) then (Pow10Pos(|fp|); Some2(DigitsVal(ip) as real + (DigitsVal(fp) as real) / (Pow10(|fp|) as real))) else None2
}
function Unsigned(s: seq<int>): Num {
  if s == U("Infinity") then PInf
  else
    var e1 := IndexOf(s, 'e' as int); var e2 := IndexOf(s, 'E' as int);
    IndexOfBound(s, 'e' as int); IndexOfBound(s, 'E' as int);
    var e := if e1 >= 0 then e1 else e2;
    if e < 0 then (match Mantissa(s) case Some2(x) => Fin(x) case None2 => NaN)
    else
      var m := s[..e]; var ex := s[e + 1..];
      var neg := |ex| > 0 && ex[0] == '-' as int;
      var digs := if |ex| > 0 && (ex[0] == '-' as int || ex[0] == '+' as int) then ex[1..] else ex;
      if IndexOf(m, 'e' as int) >= 0 || IndexOf(m, 'E' as int) >= 0 || |digs| == 0 || !AllDigits(digs) then NaN
      else match Mantissa(m)
        case None2 => NaN
        case Some2(x) => var p := DigitsVal(digs); Pow10Pos(p); Fin(if neg then x / (Pow10(p) as real) else x * (Pow10(p) as real))
}
function Neg(n: Num): Num { match n case Fin(r) => Fin(-r) case PInf => NInf case NInf => PInf case NaN => NaN }
function StringToNumber(s0: seq<int>): Num {
  var s := TrimR(TrimL(s0));
  if |s| == 0 then Fin(0.0)
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'x' as int || s[1] == 'X' as int) then (var v := RadixVal(s[2..], 16); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'o' as int || s[1] == 'O' as int) then (var v := RadixVal(s[2..], 8); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'b' as int || s[1] == 'B' as int) then (var v := RadixVal(s[2..], 2); if v < 0 then NaN else Fin(v as real))
  else if s[0] == '-' as int then Neg(Unsigned(s[1..]))
  else if s[0] == '+' as int then Unsigned(s[1..])
  else Unsigned(s)
}
// Number(v) of a JSON value; Number(undefined) is NaN.
function ToNumber(v: J): Num {
  match v
  case JNull => Fin(0.0)
  case JBool(b) => Fin(if b then 1.0 else 0.0)
  case JNum(r) => Fin(r)
  case JStr(s) => StringToNumber(s)
  case JObj(_) => NaN
  case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then ArrElemToNumber(a[0]) else NaN
}
function ArrElemToNumber(x: J): Num {
  match x
  case JNull => Fin(0.0)
  case JBool(_) => NaN
  case JNum(r) => Fin(r)
  case JStr(s) => StringToNumber(s)
  case JObj(_) => NaN
  case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then ArrElemToNumber(a[0]) else NaN
}
// Text values past the largest double round to Infinity (2^1024 - 2^970 and above).
const OVERFLOW: int := 179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792 // 2^1024 - 2^970
// intOrZero: Number(v) when it is a finite whole number, else 0.
function IntOrZero(v: Opt): int {
  if v.None? then 0
  else match ToNumber(v.v)
    case Fin(x) => if x == x.Floor as real && -(OVERFLOW as real) < x < OVERFLOW as real then x.Floor else 0
    case _ => 0
}

// ---- String(value).trim() ----
datatype FT = FT(ok: bool, t: seq<int>)
function Dec(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else Dec(n / 10) + [48 + n % 10] }
const P21: int := 1000000000000000000000 // 10^21
// String(x) of a number; written by the model only for whole numbers below 10^21 in size.
function NumText(r: real): FT {
  if r == r.Floor as real && -(P21 as real) < r < P21 as real then (if r < 0.0 then FT(true, [45] + Dec(-r.Floor)) else FT(true, Dec(r.Floor))) else FT(false, [])
}
function Str(v: J): FT decreases v, 1 {
  match v
  case JNull => FT(true, U("null"))
  case JBool(b) => FT(true, if b then U("true") else U("false"))
  case JNum(r) => NumText(r)
  case JStr(s) => FT(true, s)
  case JObj(_) => FT(true, U("[object Object]"))
  case JArr(a) => Join(v, 0)
}
// Array.prototype.join(","): null elements give empty text.
function Join(v: J, i: nat): FT requires v.JArr? decreases v, 0, |v.a| - i {
  if i >= |v.a| then FT(true, [])
  else
    var h := if v.a[i].JNull? then FT(true, []) else Str(v.a[i]);
    var rest := Join(v, i + 1);
    FT(h.ok && rest.ok, h.t + (if i + 1 < |v.a| then [44] else []) + rest.t)
}
function S(v: Opt): FT { if v.None? || v.v.JNull? then FT(true, []) else var f := Str(v.v); FT(f.ok, TrimR(TrimL(f.t))) }

function LookupPairs(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else LookupPairs(ps[1..], key)
}
// compute() reads anything that is not an object as {}; an array has none of the fields.
function Field(pp: Opt, key: seq<int>): Opt { if pp.Some? && pp.v.JObj? then LookupPairs(pp.v.o, key) else None }

datatype Read = Read(ok: bool, src: seq<int>, round: seq<int>, rnd: seq<int>, man: seq<int>, alg: seq<int>, ic: int, ss: int)
function ReadIn(pp: Opt): Read {
  var a := S(Field(pp, U("beacon_source"))); var b := S(Field(pp, U("beacon_round"))); var c := S(Field(pp, U("beacon_randomness")));
  var d := S(Field(pp, U("item_manifest_hash"))); var e := S(Field(pp, U("algorithm_id")));
  Read(a.ok && b.ok && c.ok && d.ok && e.ok, a.t, b.t, c.t, d.t, e.t, IntOrZero(Field(pp, U("item_count"))), IntOrZero(Field(pp, U("sample_size"))))
}

const ALG: seq<int> := U("hmac-drbg-sha256-v2")
const MAX_ITEMS: int := 1000000
const MAX_TR: int := 50
const Z32: int := 4294967296
const R_SRC: seq<int> := U("beacon_source must be one of: drand_quicknet, nistir_8213")
const R_ROUND: seq<int> := U("beacon_round is required (the pulse round identifier)")
const R_RND: seq<int> := U("beacon_randomness must be exactly 64 lowercase hex characters (0-9, a-f)")
const R_MAN: seq<int> := U("item_manifest_hash must be exactly 64 lowercase hex characters (0-9, a-f), without a sha256: prefix")
const R_ALG: seq<int> := U("algorithm_id must be hmac-drbg-sha256-v2")
const R_IC: seq<int> := U("item_count must be an integer between 1 and 1000000")
const R_SS: seq<int> := U("sample_size must be a positive integer (0 or missing is a refusal)")
const R_SSIC: seq<int> := U("sample_size cannot exceed item_count")

predicate LowHex(c: int) { 48 <= c <= 57 || 97 <= c <= 102 }
function IsHex64(t: seq<int>): bool { |t| == 64 && AllLowHex(t) }
function AllLowHex(t: seq<int>): bool decreases |t| { |t| == 0 || (LowHex(t[0]) && AllLowHex(t[1..])) }
function ValidSrc(t: seq<int>): bool { t == U("drand_quicknet") || t == U("nistir_8213") }
function IcOk(n: int): bool { n >= 1 && n <= MAX_ITEMS }

function Reasons(r: Read): seq<seq<int>> {
  (if !ValidSrc(r.src) then [R_SRC] else []) + (if |r.round| == 0 then [R_ROUND] else []) + (if !IsHex64(r.rnd) then [R_RND] else [])
  + (if !IsHex64(r.man) then [R_MAN] else []) + (if r.alg != ALG then [R_ALG] else []) + (if !IcOk(r.ic) then [R_IC] else [])
  + (if !(r.ss >= 1) then [R_SS] else if IcOk(r.ic) && r.ss > r.ic then [R_SSIC] else [])
}
function OrNone(t: seq<int>): TOpt { if |t| == 0 then TNone else TSome(t) }

// ---- UTF-8 bytes as the kernel's _utf8Bytes makes them (a lone high surrogate at the end gives F0 80 80 80). ----
function Utf8(s: seq<int>): seq<int> decreases |s| {
  if |s| == 0 then []
  else
    var c := s[0];
    if c < 128 then [c] + Utf8(s[1..])
    else if c < 2048 then [192 + c / 64, 128 + c % 64] + Utf8(s[1..])
    else if 55296 <= c <= 56319 then
      (if |s| == 1 then [240, 128, 128, 128]
       else var cp := 65536 + (c - 55296) * 1024 + (s[1] - 56320);
         [240 + cp / 262144, 128 + (cp / 4096) % 64, 128 + (cp / 64) % 64, 128 + cp % 64] + Utf8(s[2..]))
    else [224 + c / 4096, 128 + (c / 64) % 64, 128 + c % 64] + Utf8(s[1..])
}
// _toHex: two lower-case hex characters per byte.
function HexDigit(d: int): int { if d < 10 then 48 + d else 87 + d }
function Hex(b: seq<int>): seq<int> decreases |b| { if |b| == 0 then [] else var x := b[0] % 256; [HexDigit(x / 16), HexDigit(x % 16)] + Hex(b[1..]) }
// parseInt(hex.slice(0, 8), 16); -1 stands for NaN (empty text).
function ParseHex(t: seq<int>): int decreases |t| { if |t| == 0 then 0 else ParseHex(t[..|t| - 1]) * 16 + HexVal(t[|t| - 1]) }
function Raw(hx: seq<int>): int { if |hx| == 0 then -1 else ParseHex(hx[..if |hx| < 8 then |hx| else 8]) }
function Limit(w: int): int requires w >= 1 { (Z32 / w) * w }
function DrawMsg(k: nat): seq<int> { U("draw:") + Dec(k) }
function SeedMsg(r: Read): seq<int> { r.rnd + [58] + r.round + [58] + ALG }

// ---- Specification helpers (separate from the model's functions) ----
ghost function HexSpec(b: seq<int>): seq<int> { seq(2 * |b|, k requires 0 <= k < 2 * |b| => var x := b[k / 2] % 256; var d := if k % 2 == 0 then x / 16 else x % 16; if d < 10 then 48 + d else 87 + d) }
ghost function Bytes32(b: seq<int>): int requires |b| >= 4 { (b[0] % 256) * 16777216 + (b[1] % 256) * 65536 + (b[2] % 256) * 256 + b[3] % 256 }
ghost function DB(H: (seq<int>, seq<int>) -> seq<int>, seed: seq<int>, k: nat): seq<int> { H(Utf8(seed), Utf8(U("draw:") + Dec(k))) }
ghost function Swapped(p: seq<int>, a: int, b: int): seq<int> ensures |Swapped(p, a, b)| == |p| { if 0 <= a < |p| && 0 <= b < |p| then p[a := p[b]][b := p[a]] else p }
ghost function Replay(n: nat, es: seq<Entry>): seq<int> ensures |Replay(n, es)| == n decreases |es| {
  if |es| == 0 then seq(n, i => i) else var p := Replay(n, es[..|es| - 1]); var e := es[|es| - 1]; if e.sel then Swapped(p, e.position, e.swap) else p
}
ghost predicate Distinct(s: seq<int>) { forall i, j :: 0 <= i < j < |s| ==> s[i] != s[j] }
ghost function MinI(a: int, b: int): int { if a < b then a else b }

lemma HexIsSpec(b: seq<int>) ensures Hex(b) == HexSpec(b) decreases |b| {
  if |b| > 0 { HexIsSpec(b[1..]); }
}
lemma HexDigitVal(d: int) requires 0 <= d < 16 ensures HexVal(HexDigit(d)) == d { }
lemma Hex8(b: seq<int>) requires |b| >= 4
  ensures |Hex(b)| == 2 * |b|
  ensures Hex(b)[..8] == [HexDigit((b[0] % 256) / 16), HexDigit((b[0] % 256) % 16), HexDigit((b[1] % 256) / 16), HexDigit((b[1] % 256) % 16), HexDigit((b[2] % 256) / 16), HexDigit((b[2] % 256) % 16), HexDigit((b[3] % 256) / 16), HexDigit((b[3] % 256) % 16)]
{
  HexIsSpec(b);
  assert b[1..][1..][1..] == b[3..];
  assert b[3..][1..] == b[4..];
  assert Hex(b) == [HexDigit((b[0] % 256) / 16), HexDigit((b[0] % 256) % 16)] + Hex(b[1..]);
  assert Hex(b[1..]) == [HexDigit((b[1] % 256) / 16), HexDigit((b[1] % 256) % 16)] + Hex(b[1..][1..]);
  assert Hex(b[1..][1..]) == [HexDigit((b[2] % 256) / 16), HexDigit((b[2] % 256) % 16)] + Hex(b[1..][1..][1..]);
  assert Hex(b[3..]) == [HexDigit((b[3] % 256) / 16), HexDigit((b[3] % 256) % 16)] + Hex(b[4..]);
}
lemma Parse8(d: seq<int>) requires |d| == 8 && forall k :: 0 <= k < 8 ==> 0 <= d[k] < 16
  ensures ParseHex(seq(8, k requires 0 <= k < 8 => HexDigit(d[k]))) == ((((((d[0] * 16 + d[1]) * 16 + d[2]) * 16 + d[3]) * 16 + d[4]) * 16 + d[5]) * 16 + d[6]) * 16 + d[7]
{
  var t := seq(8, k requires 0 <= k < 8 => HexDigit(d[k]));
  forall k | 0 <= k < 8 ensures HexVal(t[k]) == d[k] { HexDigitVal(d[k]); }
  assert t[..1][..0] == []; assert t[..2][..1] == t[..1]; assert t[..3][..2] == t[..2]; assert t[..4][..3] == t[..3];
  assert t[..5][..4] == t[..4]; assert t[..6][..5] == t[..5]; assert t[..7][..6] == t[..6]; assert t[..8] == t; assert t[..8][..7] == t[..7];
  assert ParseHex(t[..1]) == HexVal(t[0]);
  assert ParseHex(t[..2]) == ParseHex(t[..1]) * 16 + HexVal(t[1]);
  assert ParseHex(t[..3]) == ParseHex(t[..2]) * 16 + HexVal(t[2]);
  assert ParseHex(t[..4]) == ParseHex(t[..3]) * 16 + HexVal(t[3]);
  assert ParseHex(t[..5]) == ParseHex(t[..4]) * 16 + HexVal(t[4]);
  assert ParseHex(t[..6]) == ParseHex(t[..5]) * 16 + HexVal(t[5]);
  assert ParseHex(t[..7]) == ParseHex(t[..6]) * 16 + HexVal(t[6]);
  assert ParseHex(t) == ParseHex(t[..7]) * 16 + HexVal(t[7]);
}
lemma RawIsBytes(b: seq<int>) requires |b| >= 4 ensures Raw(Hex(b)) == Bytes32(b) {
  HexIsSpec(b);
  var d := [(b[0] % 256) / 16, (b[0] % 256) % 16, (b[1] % 256) / 16, (b[1] % 256) % 16, (b[2] % 256) / 16, (b[2] % 256) % 16, (b[3] % 256) / 16, (b[3] % 256) % 16];
  Hex8(b);
  assert Hex(b)[..8] == seq(8, k requires 0 <= k < 8 => HexDigit(d[k]));
  Parse8(d);
  assert |Hex(b)| >= 8;
  assert (b[0] % 256) / 16 * 16 + (b[0] % 256) % 16 == b[0] % 256;
  assert (b[1] % 256) / 16 * 16 + (b[1] % 256) % 16 == b[1] % 256;
  assert (b[2] % 256) / 16 * 16 + (b[2] % 256) % 16 == b[2] % 256;
  assert (b[3] % 256) / 16 * 16 + (b[3] % 256) % 16 == b[3] % 256;
}

method Walk(n: int, ss: int, seed: seq<int>, H: (seq<int>, seq<int>) -> seq<int>) returns (sel: seq<int>, tr: seq<Entry>, draw: int, rej: int) decreases *
  requires 1 <= ss <= n
  ensures WalkPost(n, ss, seed, H, sel, tr, draw, rej)
{
  // The index array of the partial Fisher-Yates walk (the kernel's Uint32Array).
  var a := new int[n](i => i);
  assert a[..] == seq(n, i => i);
  sel := []; tr := []; draw := 0; rej := 0;
  ghost var all: seq<Entry> := [];
  var key := Utf8(seed);
  InvInit(n, ss, seed, H, a[..]);
  while |sel| < ss
    decreases *
    invariant a.Length == n && key == Utf8(seed)
    invariant Inv(n, ss, seed, H, a[..], sel, all, rej) && draw == |all| && tr == all[..MinI(draw, 50)]
  {
    InvBasic(n, ss, seed, H, a[..], sel, all, rej);
    var b := H(key, Utf8(DrawMsg(draw)));
    var hx := Hex(b);
    var raw := Raw(hx);
    var pos := |sel|; var w := n - pos;
    var e: Entry;
    ghost var idx0, sel0, all0, rej0 := a[..], sel, all, rej;
    if raw >= 0 && raw < Limit(w) {
      var j := pos + raw % w;
      var t := a[pos]; a[pos] := a[j]; a[j] := t;
      assert a[..] == idx0[pos := idx0[j]][j := idx0[pos]];
      e := Entry(draw, hx, true, pos, j, a[pos]);
      sel := sel + [a[pos]];
    } else {
      rej := rej + 1;
      e := Entry(draw, hx, false, pos, 0, 0);
    }
    all := all + [e];
    InvStep(n, ss, seed, H, idx0, sel0, all0, rej0, a[..], sel, all, rej, b, raw);
    if |tr| < MAX_TR { tr := tr + [e]; }
    draw := draw + 1;
    assert tr == all[..MinI(draw, 50)];
  }
  InvExit(n, ss, seed, H, a[..], sel, all, rej, tr);
}

method TwinCompute(pp: Opt, H: (seq<int>, seq<int>) -> seq<int>) returns (o: Out) decreases *
  ensures var r := ReadIn(pp); o.fits == r.ok
  ensures var r := ReadIn(pp); o.fits ==> o.reasons == (if !ValidSrc(r.src) then [R_SRC] else []) + (if |r.round| == 0 then [R_ROUND] else []) + (if !(|r.rnd| == 64 && forall i :: 0 <= i < 64 ==> LowHex(r.rnd[i])) then [R_RND] else []) + (if !(|r.man| == 64 && forall i :: 0 <= i < 64 ==> LowHex(r.man[i])) then [R_MAN] else []) + (if r.alg != ALG then [R_ALG] else []) + (if !(1 <= r.ic <= 1000000) then [R_IC] else []) + (if r.ss < 1 then [R_SS] else if 1 <= r.ic <= 1000000 && r.ss > r.ic then [R_SSIC] else [])
  ensures o.fits ==> o.refused == (|o.reasons| > 0)
  ensures var r := ReadIn(pp); o.fits ==> o.source == OrNone(r.src) && o.round == OrNone(r.round) && o.randomness == OrNone(r.rnd) && o.manifest == OrNone(r.man) && o.alg == OrNone(r.alg)
  ensures var r := ReadIn(pp); o.fits ==> o.itemCount == (if 1 <= r.ic <= 1000000 then ISome(r.ic) else INone)
  ensures var r := ReadIn(pp); o.fits ==> o.sampleSize == (if r.ss >= 1 then ISome(r.ss) else INone)
  ensures var r := ReadIn(pp); !o.refused ==> o.seed == HexSpec(H(Utf8(r.man), Utf8(r.rnd + U(":") + r.round + U(":hmac-drbg-sha256-v2"))))
  ensures o.fits && !o.refused ==> 1 <= |o.selected| == o.sampleSize.n <= o.itemCount.n && o.draws == |o.selected| + o.rejects && o.rejects >= 0
  ensures o.fits && !o.refused ==> forall p :: 0 <= p < |o.selected| ==> 0 <= o.selected[p] < o.itemCount.n
  ensures o.fits && !o.refused ==> forall p, q :: 0 <= p < q < |o.selected| ==> o.selected[p] != o.selected[q]
  ensures o.fits && !o.refused ==> |o.transcript| == MinI(o.draws, 50) && o.truncated == (o.draws > 50)
  ensures o.fits && !o.refused ==> forall k :: 0 <= k < |o.transcript| ==> o.transcript[k].draw == k && o.transcript[k].hex == HexSpec(DB(H, o.seed, k)) && 0 <= o.transcript[k].position < |o.selected| && (o.transcript[k].sel ==> o.transcript[k].picked == o.selected[o.transcript[k].position])
  ensures o.fits && !o.refused && |o.transcript| > 0 ==> o.transcript[0].position == 0 && forall k :: 0 <= k < |o.transcript| - 1 ==> o.transcript[k + 1].position == o.transcript[k].position + (if o.transcript[k].sel then 1 else 0)
  ensures o.fits && !o.refused ==> forall k :: 0 <= k < |o.transcript| && |DB(H, o.seed, k)| >= 4 ==> (o.transcript[k].sel <==> Bytes32(DB(H, o.seed, k)) < (Z32 / (o.itemCount.n - o.transcript[k].position)) * (o.itemCount.n - o.transcript[k].position))
  ensures o.fits && !o.refused ==> forall k :: 0 <= k < |o.transcript| && o.transcript[k].sel && |DB(H, o.seed, k)| >= 4 ==> o.transcript[k].swap == o.transcript[k].position + Bytes32(DB(H, o.seed, k)) % (o.itemCount.n - o.transcript[k].position)
  ensures o.fits && !o.refused && !o.truncated ==> o.transcript[|o.transcript| - 1].position + (if o.transcript[|o.transcript| - 1].sel then 1 else 0) == |o.selected| && o.selected == Replay(o.itemCount.n, o.transcript)[..|o.selected|]
{
  var r := ReadIn(pp);
  var reasons := Reasons(r);
  o := Out(r.ok, !r.ok || |reasons| > 0, reasons, OrNone(r.src), OrNone(r.round), OrNone(r.rnd), OrNone(r.man),
    if IcOk(r.ic) then ISome(r.ic) else INone, if r.ss >= 1 then ISome(r.ss) else INone, OrNone(r.alg), [], [], 0, 0, [], false);
  ReasonsOk(r);
  if !r.ok || |reasons| > 0 { return; }
  var n := r.ic; var ss := r.ss;
  var seed := Hex(H(Utf8(r.man), Utf8(SeedMsg(r))));
  HexIsSpec(H(Utf8(r.man), Utf8(SeedMsg(r))));
  assert SeedMsg(r) == r.rnd + U(":") + r.round + U(":hmac-drbg-sha256-v2");
  var sel, tr, draw, rej := Walk(n, ss, seed, H);
  assert forall k: nat :: DB(H, seed, k) == H(Utf8(seed), Utf8(U("draw:") + Dec(k)));
  o := o.(seed := seed, selected := sel, draws := draw, rejects := rej, transcript := tr, truncated := draw > |tr|);
}

ghost predicate EntryOk(n: int, ss: int, seed: seq<int>, H: (seq<int>, seq<int>) -> seq<int>, e: Entry, k: nat, sel: seq<int>) {
  e.draw == k && e.hex == HexSpec(DB(H, seed, k)) && 0 <= e.position < ss <= n
  && (|DB(H, seed, k)| >= 4 ==> (e.sel <==> Bytes32(DB(H, seed, k)) < (Z32 / (n - e.position)) * (n - e.position)))
  && (e.sel ==> e.position < |sel| && e.picked == sel[e.position])
  && (e.sel && |DB(H, seed, k)| >= 4 ==> e.swap == e.position + Bytes32(DB(H, seed, k)) % (n - e.position))
}
ghost predicate Chain(es: seq<Entry>) { |es| > 0 ==> es[0].position == 0 && forall k :: 0 <= k < |es| - 1 ==> es[k + 1].position == es[k].position + (if es[k].sel then 1 else 0) }
ghost predicate Perm(idx: seq<int>, n: int) { |idx| == n && (forall i :: 0 <= i < n ==> 0 <= idx[i] < n) && (forall i, j :: 0 <= i < j < n ==> idx[i] != idx[j]) }
ghost opaque predicate Inv(n: int, ss: int, seed: seq<int>, H: (seq<int>, seq<int>) -> seq<int>, idx: seq<int>, sel: seq<int>, all: seq<Entry>, rej: int) {
  0 <= |sel| <= ss <= n && 1 <= ss && rej >= 0 && |all| == |sel| + rej && Perm(idx, n) && sel == idx[..|sel|] && idx == Replay(n, all)
  && Chain(all) && (|all| > 0 ==> all[|all| - 1].position + (if all[|all| - 1].sel then 1 else 0) == |sel|)
  && (forall k :: 0 <= k < |all| ==> EntryOk(n, ss, seed, H, all[k], k, sel))
}
ghost predicate WalkPost(n: int, ss: int, seed: seq<int>, H: (seq<int>, seq<int>) -> seq<int>, sel: seq<int>, tr: seq<Entry>, draw: int, rej: int) {
  1 <= |sel| == ss <= n && draw == ss + rej && rej >= 0
  && (forall p :: 0 <= p < |sel| ==> 0 <= sel[p] < n)
  && (forall p, q :: 0 <= p < q < |sel| ==> sel[p] != sel[q])
  && |tr| == MinI(draw, 50) && (draw > |tr|) == (draw > 50)
  && (forall k :: 0 <= k < |tr| ==> EntryOk(n, ss, seed, H, tr[k], k, sel))
  && Chain(tr)
  && (draw <= 50 ==> tr[|tr| - 1].position + (if tr[|tr| - 1].sel then 1 else 0) == |sel| && sel == Replay(n, tr)[..|sel|])
}
lemma InvInit(n: int, ss: int, seed: seq<int>, H: (seq<int>, seq<int>) -> seq<int>, idx: seq<int>)
  requires 1 <= ss <= n && idx == seq(n, i => i)
  ensures Inv(n, ss, seed, H, idx, [], [], 0)
{ reveal Inv(); }
lemma InvBasic(n: int, ss: int, seed: seq<int>, H: (seq<int>, seq<int>) -> seq<int>, idx: seq<int>, sel: seq<int>, all: seq<Entry>, rej: int)
  requires Inv(n, ss, seed, H, idx, sel, all, rej)
  ensures 0 <= |sel| <= ss <= n && |idx| == n && |all| == |sel| + rej && rej >= 0
{ reveal Inv(); }
lemma InvStep(n: int, ss: int, seed: seq<int>, H: (seq<int>, seq<int>) -> seq<int>, idx0: seq<int>, sel0: seq<int>, all0: seq<Entry>, rej0: int,
    idx: seq<int>, sel: seq<int>, all: seq<Entry>, rej: int, b: seq<int>, raw: int)
  requires Inv(n, ss, seed, H, idx0, sel0, all0, rej0) && |sel0| < ss
  requires b == DB(H, seed, |all0|) && raw == Raw(Hex(b))
  requires |sel0| < ss <= n && |idx0| == n && |all| == |all0| + 1
  requires var pos := |sel0|; var w := n - pos; var e := all[|all| - 1]; (all[..|all0|] == all0 && e.draw == |all0| && e.hex == Hex(b) && e.position == pos &&
    if raw >= 0 && raw < Limit(w) then e.sel && e.swap == pos + raw % w && idx == idx0[pos := idx0[e.swap]][e.swap := idx0[pos]] && e.picked == idx[pos] && sel == sel0 + [idx[pos]] && rej == rej0
    else !e.sel && idx == idx0 && sel == sel0 && rej == rej0 + 1)
  ensures Inv(n, ss, seed, H, idx, sel, all, rej)
{
  reveal Inv();
  var pos := |sel0|; var w := n - pos; var e := all[|all| - 1];
  assert DrawMsg(|all0|) == U("draw:") + Dec(|all0|);
  HexIsSpec(b);
  if |b| >= 4 { RawIsBytes(b); }
  if e.sel {
    SwapPerm(idx0, pos, e.swap, n);
    assert idx[..|sel|] == sel;
  }
  assert Replay(n, all) == (if e.sel then Swapped(Replay(n, all0), e.position, e.swap) else Replay(n, all0));
  forall k | 0 <= k < |all| ensures EntryOk(n, ss, seed, H, all[k], k, sel) {
    if k < |all0| { assert all[k] == all0[k]; assert EntryOk(n, ss, seed, H, all0[k], k, sel0); assert sel[..|sel0|] == sel0; }
    else { assert all[k] == e && k == |all0|; if |b| >= 4 { assert Raw(Hex(b)) == Bytes32(b) >= 0; } }
  }
  assert Chain(all) by {
    if |all0| > 0 { assert all[0] == all0[0]; }
    forall k | 0 <= k < |all| - 1 ensures all[k + 1].position == all[k].position + (if all[k].sel then 1 else 0) {
      if k + 1 < |all0| { assert all[k] == all0[k] && all[k + 1] == all0[k + 1]; } else { assert all[k] == all0[|all0| - 1]; }
    }
  }
}
lemma InvExit(n: int, ss: int, seed: seq<int>, H: (seq<int>, seq<int>) -> seq<int>, idx: seq<int>, sel: seq<int>, all: seq<Entry>, rej: int, tr: seq<Entry>)
  requires Inv(n, ss, seed, H, idx, sel, all, rej) && |sel| >= ss && tr == all[..MinI(|all|, 50)]
  ensures WalkPost(n, ss, seed, H, sel, tr, |all|, rej)
{
  reveal Inv();
  forall k | 0 <= k < |tr| ensures EntryOk(n, ss, seed, H, tr[k], k, sel) { assert tr[k] == all[k]; }
  assert Chain(tr) by {
    forall k | 0 <= k < |tr| - 1 ensures tr[k + 1].position == tr[k].position + (if tr[k].sel then 1 else 0) { assert tr[k] == all[k] && tr[k + 1] == all[k + 1]; }
  }
  assert |sel| == ss;
  assert 1 <= |sel| == ss <= n && |all| == ss + rej && rej >= 0;
  assert forall p :: 0 <= p < |sel| ==> 0 <= sel[p] < n;
  assert forall p, q :: 0 <= p < q < |sel| ==> sel[p] != sel[q];
  assert |tr| == MinI(|all|, 50) && (|all| > |tr|) == (|all| > 50);
  if |all| <= 50 { assert MinI(|all|, 50) == |all|; assert tr == all; assert Replay(n, tr) == idx; assert sel == Replay(n, tr)[..|sel|]; }
  else { assert MinI(|all|, 50) == 50; }
}

lemma ReasonsOk(r: Read) ensures (forall i :: 0 <= i < |r.rnd| ==> LowHex(r.rnd[i])) <==> AllLowHex(r.rnd) ensures (forall i :: 0 <= i < |r.man| ==> LowHex(r.man[i])) <==> AllLowHex(r.man) {
  AllLowHexIs(r.rnd); AllLowHexIs(r.man);
}
lemma AllLowHexIs(t: seq<int>) ensures AllLowHex(t) <==> forall i :: 0 <= i < |t| ==> LowHex(t[i]) decreases |t| {
  if |t| > 0 { AllLowHexIs(t[1..]); assert forall i :: 1 <= i < |t| ==> t[i] == t[1..][i - 1]; }
}
lemma SwapPerm(p: seq<int>, a: int, b: int, n: int)
  requires |p| == n && 0 <= a < n && 0 <= b < n
  requires forall i :: 0 <= i < n ==> 0 <= p[i] < n
  requires forall i, j :: 0 <= i < j < n ==> p[i] != p[j]
  ensures var q := p[a := p[b]][b := p[a]]; q == Swapped(p, a, b) && (forall i :: 0 <= i < n ==> 0 <= q[i] < n) && (forall i, j :: 0 <= i < j < n ==> q[i] != q[j])
{
  var q := p[a := p[b]][b := p[a]];
  forall i, j | 0 <= i < j < n ensures q[i] != q[j] {
    var pi := if i == b then a else if i == a then b else i;
    var pj := if j == b then a else if j == a then b else j;
    assert q[i] == p[pi] && q[j] == p[pj];
    assert pi != pj;
    if pi < pj { assert p[pi] != p[pj]; } else { assert p[pj] != p[pi]; }
  }
}

method TwinComputeFull(pp: Opt, H: (seq<int>, seq<int>) -> seq<int>) returns (o: Out) decreases * {
  o := TwinCompute(pp, H);
}

method AssertSpec(pp: Opt, H: (seq<int>, seq<int>) -> seq<int>) decreases * {
  var o := TwinCompute(pp, H);
  assert var r := ReadIn(pp); o.fits == r.ok;
  assert var r := ReadIn(pp); o.fits ==> o.reasons == (if !ValidSrc(r.src) then [R_SRC] else []) + (if |r.round| == 0 then [R_ROUND] else []) + (if !(|r.rnd| == 64 && forall i :: 0 <= i < 64 ==> LowHex(r.rnd[i])) then [R_RND] else []) + (if !(|r.man| == 64 && forall i :: 0 <= i < 64 ==> LowHex(r.man[i])) then [R_MAN] else []) + (if r.alg != ALG then [R_ALG] else []) + (if !(1 <= r.ic <= 1000000) then [R_IC] else []) + (if r.ss < 1 then [R_SS] else if 1 <= r.ic <= 1000000 && r.ss > r.ic then [R_SSIC] else []);
  assert o.fits ==> o.refused == (|o.reasons| > 0);
  assert var r := ReadIn(pp); o.fits ==> o.source == OrNone(r.src) && o.round == OrNone(r.round) && o.randomness == OrNone(r.rnd) && o.manifest == OrNone(r.man) && o.alg == OrNone(r.alg);
  assert var r := ReadIn(pp); o.fits ==> o.itemCount == (if 1 <= r.ic <= 1000000 then ISome(r.ic) else INone);
  assert var r := ReadIn(pp); o.fits ==> o.sampleSize == (if r.ss >= 1 then ISome(r.ss) else INone);
  assert var r := ReadIn(pp); !o.refused ==> o.seed == HexSpec(H(Utf8(r.man), Utf8(r.rnd + U(":") + r.round + U(":hmac-drbg-sha256-v2"))));
  assert o.fits && !o.refused ==> 1 <= |o.selected| == o.sampleSize.n <= o.itemCount.n && o.draws == |o.selected| + o.rejects && o.rejects >= 0;
  assert o.fits && !o.refused ==> forall p :: 0 <= p < |o.selected| ==> 0 <= o.selected[p] < o.itemCount.n;
  assert o.fits && !o.refused ==> forall p, q :: 0 <= p < q < |o.selected| ==> o.selected[p] != o.selected[q];
  assert o.fits && !o.refused ==> |o.transcript| == MinI(o.draws, 50) && o.truncated == (o.draws > 50);
  assert o.fits && !o.refused ==> forall k :: 0 <= k < |o.transcript| ==> o.transcript[k].draw == k && o.transcript[k].hex == HexSpec(DB(H, o.seed, k)) && 0 <= o.transcript[k].position < |o.selected| && (o.transcript[k].sel ==> o.transcript[k].picked == o.selected[o.transcript[k].position]);
  assert o.fits && !o.refused && |o.transcript| > 0 ==> o.transcript[0].position == 0 && forall k :: 0 <= k < |o.transcript| - 1 ==> o.transcript[k + 1].position == o.transcript[k].position + (if o.transcript[k].sel then 1 else 0);
  assert o.fits && !o.refused ==> forall k :: 0 <= k < |o.transcript| && |DB(H, o.seed, k)| >= 4 ==> (o.transcript[k].sel <==> Bytes32(DB(H, o.seed, k)) < (Z32 / (o.itemCount.n - o.transcript[k].position)) * (o.itemCount.n - o.transcript[k].position));
  assert o.fits && !o.refused ==> forall k :: 0 <= k < |o.transcript| && o.transcript[k].sel && |DB(H, o.seed, k)| >= 4 ==> o.transcript[k].swap == o.transcript[k].position + Bytes32(DB(H, o.seed, k)) % (o.itemCount.n - o.transcript[k].position);
  assert o.fits && !o.refused && !o.truncated ==> o.transcript[|o.transcript| - 1].position + (if o.transcript[|o.transcript| - 1].sel then 1 else 0) == |o.selected| && o.selected == Replay(o.itemCount.n, o.transcript)[..|o.selected|];
}

// Witness: the kernel's UTF-8 bytes for A, e-acute, the euro sign, an emoji pair and a lone high surrogate at the end.
lemma WitnessUtf8() ensures Utf8([65, 233, 8364, 55357, 56832, 55296]) == [65, 195, 169, 226, 130, 172, 240, 159, 152, 128, 240, 128, 128, 128] {
  assert [65, 233, 8364, 55357, 56832, 55296][1..] == [233, 8364, 55357, 56832, 55296];
  assert [233, 8364, 55357, 56832, 55296][1..] == [8364, 55357, 56832, 55296];
  assert [8364, 55357, 56832, 55296][1..] == [55357, 56832, 55296];
  assert [55357, 56832, 55296][2..] == [55296];
}
// Witness: draw hex ffffffff... is 2^32 - 1, rejected for a window of 3 (limit 4294967295) and of 10^6 (limit 4294000000);
// draw 00000005 lands on offset 5 % 3 = 2.
lemma WitnessDraw() ensures Raw(Hex([255, 255, 255, 255, 7])) == 4294967295 && Limit(3) == 4294967295 && Limit(1000000) == 4294000000 && Raw(Hex([0, 0, 0, 5])) % 3 == 2 {
  RawIsBytes([255, 255, 255, 255, 7]); RawIsBytes([0, 0, 0, 5]);
}
// Witness: the reasons in order for a source in capitals, an empty round, good hex, a wrong algorithm and 11 of 10 items.
lemma WitnessReasons() ensures Reasons(Read(true, U("DRAND_QUICKNET"), [], seq(64, i => 97), seq(64, i => 48), U("hmac-drbg-sha256-v1"), 10, 11)) == [R_SRC, R_ROUND, R_ALG, R_SSIC] {
  AllLowHexIs(seq(64, i => 97)); AllLowHexIs(seq(64, i => 48));
  assert U("DRAND_QUICKNET")[0] != U("drand_quicknet")[0] && U("DRAND_QUICKNET")[0] != U("nistir_8213")[0];
  assert U("hmac-drbg-sha256-v1")[18] != ALG[18];
}
