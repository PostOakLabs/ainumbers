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

// ---- 810 compute() ----
// H is keccak-256 over a byte sequence.

datatype Maybe<T> = Nothing | Just(value: T)
const RuntimeCap: nat := 24576
const InitcodeCap: nat := 49152

function Nib(c: int): int { if 48 <= c <= 57 then c - 48 else if 97 <= c <= 102 then c - 87 else if 65 <= c <= 70 then c - 55 else -1 }
// An even-length "0x" string gives its body.
function Body(v: Opt): Maybe<str> {
  if v.Some? && v.v.JStr? && |v.v.s| >= 2 && v.v.s[0] == 48 && (v.v.s[1] == 120 || v.v.s[1] == 88) && (|v.v.s| - 2) % 2 == 0 then Just(v.v.s[2..]) else Nothing
}
predicate AllHex(b: str) { forall i | 0 <= i < |b| :: Nib(b[i]) >= 0 }
function Decode(b: str): seq<int> { seq(|b| / 2, i requires 0 <= i < |b| / 2 => Nib(b[2 * i]) * 16 + Nib(b[2 * i + 1])) }
function Fixed(v: Opt, n: nat): Maybe<seq<int>> {
  var b := Body(v);
  if b.Just? && |b.value| == n * 2 && AllHex(b.value) then Just(Decode(b.value)) else Nothing
}
function HexDigit(d: int): int { if d < 10 then 48 + d else 87 + d }
function Hex(b: seq<int>): str {
  [48, 120] + seq(2 * |b|, i requires 0 <= i < 2 * |b| => HexDigit(if i % 2 == 0 then b[i / 2] / 16 else b[i / 2] % 16))
}
predicate Given(v: Opt) { v.Some? && !v.v.JNull? }

function DigitsValue(s: str): nat decreases |s| { if |s| == 0 then 0 else DigitsValue(s[..|s| - 1]) * 10 + (if 48 <= s[|s| - 1] <= 57 then s[|s| - 1] - 48 else 0) }
function NonceOf(v: Opt): Maybe<nat> {
  if v.Some? && v.v.JNum? && v.v.r == v.v.r.Floor as real && 0 <= v.v.r.Floor <= 9007199254740991 then Just(v.v.r.Floor as nat)
  else if v.Some? && v.v.JStr? && 1 <= |v.v.s| <= 20 && (forall i | 0 <= i < |v.v.s| :: 48 <= v.v.s[i] <= 57) && DigitsValue(v.v.s) < 18446744073709551615 then Just(DigitsValue(v.v.s))
  else Nothing
}

// ---- RLP of [sender, nonce] ----
function BE(n: nat): seq<int> decreases n { if n == 0 then [] else BE(n / 256) + [n % 256] }
function BEValue(b: seq<int>): int decreases |b| { if |b| == 0 then 0 else BEValue(b[..|b| - 1]) * 256 + b[|b| - 1] }
function NonceItem(n: nat): seq<int> {
  var nb := BE(n);
  if |nb| == 0 then [128] else if |nb| == 1 && nb[0] < 128 then [nb[0]] else [128 + |nb|] + nb
}
function Rlp(sender: seq<int>, n: nat): seq<int> { [192 + 21 + |NonceItem(n)|, 148] + sender + NonceItem(n) }

// ---- CBOR metadata ----
datatype Head = Head(major: int, val: int, next: nat)
datatype Val = VBool(b: bool) | VBytes(raw: seq<int>) | VText(text: str)
function CborHead(b: seq<int>, pos: nat): Maybe<Head> {
  if pos >= |b| then Nothing
  else
    var major := b[pos] / 32;
    var info := b[pos] % 32;
    if info < 24 then Just(Head(major, info, pos + 1))
    else if info == 24 then (if pos + 1 < |b| then Just(Head(major, b[pos + 1], pos + 2)) else Nothing)
    else if info == 25 then (if pos + 2 < |b| then Just(Head(major, b[pos + 1] * 256 + b[pos + 2], pos + 3)) else Nothing)
    else Nothing
}
predicate Printable(b: seq<int>) { forall i | 0 <= i < |b| :: 32 <= b[i] <= 126 }
function Lookup(f: seq<(str, Val)>, k: str): Maybe<Val> decreases |f| {
  if |f| == 0 then Nothing else if f[|f| - 1].0 == k then Just(f[|f| - 1].1) else Lookup(f[..|f| - 1], k)
}
datatype Entry = Entry(key: str, val: Val, next: nat)
function OneEntry(b: seq<int>, pos: nat, seen: seq<(str, Val)>): Maybe<Entry> {
  var kh := CborHead(b, pos);
  if kh.Nothing? || kh.value.major != 3 || kh.value.val < 0 || kh.value.next + kh.value.val > |b| then Nothing
  else
    var key := b[kh.value.next..kh.value.next + kh.value.val];
    // A second "__proto__" key is not seen as a duplicate by the tool.
    if !Printable(key) || (Lookup(seen, key).Just? && key != U("__proto__")) then Nothing
    else
      var p := kh.value.next + kh.value.val;
      if p >= |b| then Nothing
      else if b[p] == 244 || b[p] == 245 then Just(Entry(key, VBool(b[p] == 245), p + 1))
      else
        var vh := CborHead(b, p);
        if vh.Nothing? || (vh.value.major != 2 && vh.value.major != 3) || vh.value.val < 0 || vh.value.next + vh.value.val > |b| then Nothing
        else
          var raw := b[vh.value.next..vh.value.next + vh.value.val];
          if vh.value.major == 2 then Just(Entry(key, VBytes(raw), vh.value.next + vh.value.val))
          else if Printable(raw) then Just(Entry(key, VText(raw), vh.value.next + vh.value.val))
          else Nothing
}
function Entries(b: seq<int>, pos: nat, count: nat, seen: seq<(str, Val)>): Maybe<seq<(str, Val)>> decreases count {
  if count == 0 then (if pos == |b| then Just(seen) else Nothing)
  else
    var e := OneEntry(b, pos, seen);
    if e.Nothing? then Nothing else Entries(b, e.value.next, count - 1, seen + [(e.value.key, e.value.val)])
}
function ParseMeta(b: seq<int>): Maybe<seq<(str, Val)>> {
  var top := CborHead(b, 0);
  if top.Nothing? || top.value.major != 5 || top.value.val < 0 || top.value.val > 8 then Nothing
  else Entries(b, top.value.next, top.value.val, [])
}

datatype Meta = Meta(present: bool, suffix: Maybe<nat>, scheme: Maybe<str>, field: Maybe<str>, wellFormed: Maybe<bool>, compiler: Maybe<str>, flags: seq<str>)
const NoMeta := Meta(false, Nothing, Nothing, Nothing, Nothing, Nothing, [])
function IsBytes(f: seq<(str, Val)>, k: str): bool { Lookup(f, k).Just? && Lookup(f, k).value.VBytes? }
function SchemeOf(f: seq<(str, Val)>): Maybe<str> {
  if IsBytes(f, U("ipfs")) then Just(U("ipfs")) else if IsBytes(f, U("bzzr1")) then Just(U("bzzr1")) else if IsBytes(f, U("bzzr0")) then Just(U("bzzr0")) else Nothing
}
function Compiler(f: seq<(str, Val)>): Maybe<str> {
  var s := Lookup(f, U("solc"));
  if s.Just? && s.value.VBytes? && |s.value.raw| == 3 && s.value.raw[0] >= 0 && s.value.raw[1] >= 0 && s.value.raw[2] >= 0 then Just(NatStr(s.value.raw[0]) + [46] + NatStr(s.value.raw[1]) + [46] + NatStr(s.value.raw[2]))
  else if s.Just? && s.value.VText? then Just(s.value.text)
  else Nothing
}
function Metadata(r: seq<int>): Meta {
  if |r| < 2 then NoMeta
  else
    var len := r[|r| - 2] * 256 + r[|r| - 1];
    if len <= 0 || len + 2 > |r| then NoMeta.(suffix := if len >= 0 then Just(len) else Nothing, flags := [U("METADATA_SUFFIX_INVALID")])
    else
      var p := ParseMeta(r[|r| - 2 - len..|r| - 2]);
      if p.Nothing? then NoMeta.(suffix := Just(len), flags := [U("METADATA_SUFFIX_INVALID")])
      else
        var sch := SchemeOf(p.value);
        if sch.Nothing? then Meta(true, Just(len), Nothing, Nothing, Nothing, Compiler(p.value), [])
        else
          var raw := Lookup(p.value, sch.value).value.raw;
          var wf := if sch.value == U("ipfs") then |raw| == 34 && raw[0] == 18 && raw[1] == 32 else |raw| == 32;
          Meta(true, Just(len), sch, Just(Hex(raw)), Just(wf), Compiler(p.value), [U("METADATA_HASH_NOT_RECOMPUTABLE")])
}

// ---- Inputs ----
function Params(pp: Opt): Opt { if Truthy(pp) then pp else Some(JObj([])) }
function P(pp: Opt, k: string): Opt { Prop(Params(pp), U(k)) }
function RtBody(pp: Opt): Maybe<str> { Body(P(pp, "runtime_code")) }
function CcBody(pp: Opt): Maybe<str> { Body(P(pp, "creation_code")) }
function RtLen(pp: Opt): nat { if RtBody(pp).Just? then |RtBody(pp).value| / 2 else 0 }
function CcLen(pp: Opt): nat { if CcBody(pp).Just? then |CcBody(pp).value| / 2 else 0 }
predicate IsCreate(pp: Opt) { var s := P(pp, "creation_scheme"); s.Some? && s.v.JStr? && s.v.s == U("create") }
predicate IsCreate2(pp: Opt) { var s := P(pp, "creation_scheme"); s.Some? && s.v.JStr? && s.v.s == U("create2") }

function Reasons(pp: Opt): seq<str> {
  var rt := RtBody(pp);
  var cc := CcBody(pp);
  (if rt.Nothing? then [U("runtime_code must be an even-length 0x-prefixed hex string")] else [])
  + (if cc.Nothing? then [U("creation_code must be an even-length 0x-prefixed hex string")] else [])
  + (if rt.Just? && RtLen(pp) <= RuntimeCap && !AllHex(rt.value) then [U("runtime_code contains a non-hex character")] else [])
  + (if cc.Just? && CcLen(pp) <= InitcodeCap && !AllHex(cc.value) then [U("creation_code contains a non-hex character")] else [])
  + (if rt.Just? && RtLen(pp) < 2 then [U("runtime_code must be at least 2 bytes")] else [])
  + (if !IsCreate(pp) && !IsCreate2(pp) then [U("creation_scheme must be create or create2")] else [])
  + (if Fixed(P(pp, "deployer"), 20).Nothing? then [U("deployer must be a 20-byte 0x-prefixed hex address")] else [])
  + (if IsCreate(pp) && NonceOf(P(pp, "nonce")).Nothing? then [U("nonce must be a non-negative integer below 2^64 - 1 for create")] else [])
  + (if IsCreate(pp) && Given(P(pp, "salt")) then [U("salt must be omitted for create")] else [])
  + (if IsCreate2(pp) && Fixed(P(pp, "salt"), 32).Nothing? then [U("salt must be exactly 32 bytes (0x-prefixed hex) for create2")] else [])
  + (if IsCreate2(pp) && Given(P(pp, "nonce")) then [U("nonce must be omitted for create2")] else [])
  + (if Given(P(pp, "declared_address")) && Fixed(P(pp, "declared_address"), 20).Nothing? then [U("declared_address must be a 20-byte 0x-prefixed hex address")] else [])
  + (if Given(P(pp, "declared_verified_source_hash")) && Fixed(P(pp, "declared_verified_source_hash"), 32).Nothing? then [U("declared_verified_source_hash must be a 32-byte 0x-prefixed hex value")] else [])
}

// The conditions under which the tool computes rather than refuses, stated on their own.
predicate Acceptable(pp: Opt) {
  RtBody(pp).Just? && CcBody(pp).Just? && RtLen(pp) >= 2
  && (RtLen(pp) <= RuntimeCap ==> AllHex(RtBody(pp).value))
  && (CcLen(pp) <= InitcodeCap ==> AllHex(CcBody(pp).value))
  && Fixed(P(pp, "deployer"), 20).Just?
  && ((IsCreate(pp) && NonceOf(P(pp, "nonce")).Just? && !Given(P(pp, "salt"))) || (IsCreate2(pp) && Fixed(P(pp, "salt"), 32).Just? && !Given(P(pp, "nonce"))))
  && (Given(P(pp, "declared_address")) ==> Fixed(P(pp, "declared_address"), 20).Just?)
  && (Given(P(pp, "declared_verified_source_hash")) ==> Fixed(P(pp, "declared_verified_source_hash"), 32).Just?)
}

datatype Status = NotComputed | NotDeclared | Match | Mismatch
datatype Out =
  | Refusal(reasons: seq<str>, flags: seq<str>)
  | Report(fail: bool, ccHash: Maybe<str>, rtHash: Maybe<str>, rtLen: nat, ccLen: nat, rtOk: bool, ccOk: bool, meta: Meta,
      create: bool, address: Maybe<str>, declared: Maybe<str>, addrStatus: Status, srcDeclared: Maybe<str>, srcStatus: Status, flags: seq<str>)

function Low20(h: seq<int>): seq<int> { if |h| >= 12 then h[12..] else [] }
function Recomputed(pp: Opt, H: seq<int> -> seq<int>): Maybe<str>
  requires Acceptable(pp)
{
  var d := Fixed(P(pp, "deployer"), 20).value;
  if IsCreate(pp) then Just(Hex(Low20(H(Rlp(d, NonceOf(P(pp, "nonce")).value)))))
  else if CcLen(pp) <= InitcodeCap then Just(Hex(Low20(H([255] + d + Fixed(P(pp, "salt"), 32).value + H(Decode(CcBody(pp).value))))))
  else Nothing
}
function HexOf(v: Opt, n: nat): Maybe<str> { var f := Fixed(v, n); if Given(v) && f.Just? then Just(Hex(f.value)) else Nothing }
function Compare(computed: Maybe<str>, declared: Maybe<str>): Status {
  if computed.Nothing? then NotComputed else if declared.Nothing? then NotDeclared else if computed.value == declared.value then Match else Mismatch
}
function Flags(rtOver: bool, ccOver: bool, m: seq<str>, a: Status, s: Status): seq<str> {
  (if rtOver then [U("EIP170_RUNTIME_TOO_LARGE")] else []) + (if ccOver then [U("EIP3860_INITCODE_TOO_LARGE")] else []) + m
  + (if a == Mismatch then [U("ADDRESS_MISMATCH")] else []) + (if s == Mismatch then [U("VERIFIED_SOURCE_MISMATCH")] else [])
}

function Compute(pp: Opt, H: seq<int> -> seq<int>): Out {
  if Reasons(pp) != [] || !Acceptable(pp) then Refusal(Reasons(pp), if |Reasons(pp)| > 0 then [U("INPUT_REFUSED")] else [])
  else
    var rtOver := RtLen(pp) > RuntimeCap;
    var ccOver := CcLen(pp) > InitcodeCap;
    var rtHash := if rtOver then Nothing else Just(Hex(H(Decode(RtBody(pp).value))));
    var ccHash := if ccOver then Nothing else Just(Hex(H(Decode(CcBody(pp).value))));
    var m := if rtOver then NoMeta else Metadata(Decode(RtBody(pp).value));
    var address := Recomputed(pp, H);
    var declared := HexOf(P(pp, "declared_address"), 20);
    var a := Compare(address, declared);
    var src := HexOf(P(pp, "declared_verified_source_hash"), 32);
    var s := Compare(rtHash, src);
    Report(rtOver || ccOver || a == Mismatch || s == Mismatch, ccHash, rtHash, RtLen(pp), CcLen(pp), !rtOver, !ccOver, m,
      IsCreate(pp), address, declared, a, src, s, Flags(rtOver, ccOver, m.flags, a, s))
}

// ---- Output layout ----
function OS(m: Maybe<str>): O { if m.Just? then OStr(m.value) else ONull }
function StatusName(s: Status, over: string): str {
  match s case NotComputed => U(over) case NotDeclared => U("not_declared") case Match => U("match") case Mismatch => U("mismatch")
}
function Strs(s: seq<str>): O { OArr(MapO((x: str) => OStr(x), s)) }
function Render(pp: Opt, H: seq<int> -> seq<int>): O {
  match Compute(pp, H)
  case Refusal(r, f) => OObj([(U("overall"), OStr(U("refused"))), (U("refusal_reasons"), Strs(r)), (U("warnings"), Strs(f)),
    (U("creation_code_hash"), ONull), (U("runtime_code_hash"), ONull), (U("limit_checks"), ONull), (U("metadata"), ONull),
    (U("address_recomputed"), ONull), (U("verified_source_match"), ONull), (U("compliance_flags"), Strs(f))])
  case Report(fail, cch, rth, rl, cl, rok, cok, m, create, address, declared, a, src, s, f) =>
    OObj([(U("overall"), OStr(if fail then U("fail") else U("pass"))), (U("refusal_reasons"), OArr([])),
      (U("creation_code_hash"), OS(cch)), (U("runtime_code_hash"), OS(rth)),
      (U("limit_checks"), OObj([(U("runtime_bytes"), OInt(rl)), (U("runtime_limit_bytes"), OInt(RuntimeCap)), (U("runtime_within_limit"), OBool(rok)),
        (U("initcode_bytes"), OInt(cl)), (U("initcode_limit_bytes"), OInt(InitcodeCap)), (U("initcode_within_limit"), OBool(cok)),
        (U("initcode_word_count"), OInt((cl + 31) / 32)), (U("initcode_gas_surcharge"), OInt(2 * ((cl + 31) / 32)))])),
      (U("metadata"), OObj([(U("present"), OBool(m.present)), (U("suffix_length"), if m.suffix.Just? then OInt(m.suffix.value) else ONull),
        (U("hash_scheme"), OS(m.scheme)), (U("hash_field"), OS(m.field)),
        (U("hash_field_well_formed"), if m.wellFormed.Just? then OBool(m.wellFormed.value) else ONull), (U("compiler_version"), OS(m.compiler))])),
      (U("address_recomputed"), OObj([(U("scheme"), OStr(if create then U("create") else U("create2"))), (U("address"), OS(address)),
        (U("declared_address"), OS(declared)), (U("status"), OStr(StatusName(a, "not_computed_initcode_over_cap")))])),
      (U("verified_source_match"), OObj([(U("runtime_code_hash"), OS(rth)), (U("declared_hash"), OS(src)), (U("status"), OStr(StatusName(s, "not_computed_runtime_over_cap")))])),
      (U("warnings"), Strs(f)), (U("compliance_flags"), Strs(f))])
}

// ---- Specification ----
lemma ReasonsIff(pp: Opt)
  ensures Reasons(pp) == [] <==> Acceptable(pp)
{
}
lemma BEOK(n: nat)
  ensures BEValue(BE(n)) == n
  ensures n > 0 ==> |BE(n)| > 0 && BE(n)[0] != 0
  ensures forall i | 0 <= i < |BE(n)| :: 0 <= BE(n)[i] < 256
  decreases n
{
  if n > 0 {
    BEOK(n / 256);
    var p := BE(n / 256);
    assert BE(n) == p + [n % 256];
    assert BE(n)[..|BE(n)| - 1] == p;
    if n / 256 == 0 { assert p == []; }
  }
}
// The nonce item is the canonical RLP form of n.
ghost predicate ItemOK(item: seq<int>, n: nat) {
  (n == 0 ==> item == [128])
  && (0 < n < 128 ==> item == [n])
  && (n >= 128 ==> |item| >= 2 && item[0] == 128 + |item| - 1 && item[1] != 0 && BEValue(item[1..]) == n)
}
lemma ItemLemma(n: nat)
  ensures ItemOK(NonceItem(n), n)
{
  BEOK(n);
  var nb := BE(n);
  if n > 0 {
    if n < 256 {
      assert BE(n / 256) == [];
      assert nb == [n];
    } else {
      BEOK(n / 256);
      assert |nb| >= 2;
    }
    if n >= 128 { assert NonceItem(n) == [128 + |nb|] + nb; assert NonceItem(n)[1..] == nb; }
  }
}
ghost predicate RlpOK(pp: Opt)
  requires Acceptable(pp)
{
  IsCreate(pp) ==> var d := Fixed(P(pp, "deployer"), 20).value; var n := NonceOf(P(pp, "nonce")).value; var r := Rlp(d, n);
    |d| == 20 && |r| >= 23 && r[0] == 192 + |r| - 1 && r[1] == 148 && r[2..22] == d && ItemOK(r[22..], n)
}
lemma RlpLemma(pp: Opt)
  requires Acceptable(pp)
  ensures RlpOK(pp)
{
  if IsCreate(pp) {
    var d := Fixed(P(pp, "deployer"), 20).value; var n := NonceOf(P(pp, "nonce")).value;
    ItemLemma(n);
    var r := Rlp(d, n);
    assert r[2..22] == d;
    assert r[22..] == NonceItem(n);
  }
}
lemma MetaFlags(r: seq<int>)
  ensures var m := Metadata(r); (U("METADATA_HASH_NOT_RECOMPUTABLE") in m.flags <==> m.scheme.Just?) && (m.scheme.Just? ==> m.present && m.field.Just? && m.wellFormed.Just?) && (!m.present ==> m.scheme.Nothing? && m.compiler.Nothing?)
  ensures forall f | f in Metadata(r).flags :: f == U("METADATA_HASH_NOT_RECOMPUTABLE") || f == U("METADATA_SUFFIX_INVALID")
{
  assert |U("METADATA_HASH_NOT_RECOMPUTABLE")| == 30 && |U("METADATA_SUFFIX_INVALID")| == 23;
}
lemma FlagMembership(rtOver: bool, ccOver: bool, m: seq<str>, a: Status, s: Status)
  requires forall f | f in m :: f == U("METADATA_HASH_NOT_RECOMPUTABLE") || f == U("METADATA_SUFFIX_INVALID")
  ensures var f := Flags(rtOver, ccOver, m, a, s);
    (U("EIP170_RUNTIME_TOO_LARGE") in f <==> rtOver) && (U("EIP3860_INITCODE_TOO_LARGE") in f <==> ccOver)
    && (U("ADDRESS_MISMATCH") in f <==> a == Mismatch) && (U("VERIFIED_SOURCE_MISMATCH") in f <==> s == Mismatch)
{
  assert |U("METADATA_HASH_NOT_RECOMPUTABLE")| == 30 && |U("METADATA_SUFFIX_INVALID")| == 23;
  assert |U("EIP170_RUNTIME_TOO_LARGE")| == 24 && |U("EIP3860_INITCODE_TOO_LARGE")| == 26 && |U("ADDRESS_MISMATCH")| == 16 && |U("VERIFIED_SOURCE_MISMATCH")| == 24;
  assert U("EIP170_RUNTIME_TOO_LARGE")[0] == 69 && U("VERIFIED_SOURCE_MISMATCH")[0] == 86;
}

method TwinCompute(pp: Opt, H: seq<int> -> seq<int>) returns (o: Out)
  ensures o.Refusal? <==> !Acceptable(pp)
  ensures o.Refusal? ==> o.reasons == Reasons(pp) && |o.reasons| > 0 && o.flags == [U("INPUT_REFUSED")]
  ensures o.Report? ==> o.rtLen == RtLen(pp) && o.ccLen == CcLen(pp)
  ensures o.Report? ==> (o.rtOk <==> RtLen(pp) <= 24576) && (o.ccOk <==> CcLen(pp) <= 49152)
  ensures o.Report? ==> o.rtHash == (if RtLen(pp) <= 24576 then Just(Hex(H(Decode(RtBody(pp).value)))) else Nothing)
  ensures o.Report? ==> o.ccHash == (if CcLen(pp) <= 49152 then Just(Hex(H(Decode(CcBody(pp).value)))) else Nothing)
  ensures o.Report? && IsCreate(pp) ==> o.address == Just(Hex(Low20(H(Rlp(Fixed(P(pp, "deployer"), 20).value, NonceOf(P(pp, "nonce")).value)))))
  ensures o.Report? ==> RlpOK(pp)
  ensures o.Report? && !IsCreate(pp) && CcLen(pp) <= 49152 ==> o.address == Just(Hex(Low20(H([255] + Fixed(P(pp, "deployer"), 20).value + Fixed(P(pp, "salt"), 32).value + H(Decode(CcBody(pp).value))))))
  ensures o.Report? && !IsCreate(pp) && CcLen(pp) > 49152 ==> o.address == Nothing
  ensures o.Report? ==> o.declared == HexOf(P(pp, "declared_address"), 20) && o.srcDeclared == HexOf(P(pp, "declared_verified_source_hash"), 32)
  ensures o.Report? ==> (o.addrStatus == Match <==> o.address.Just? && o.declared == o.address)
  ensures o.Report? ==> (o.addrStatus == Mismatch <==> o.address.Just? && o.declared.Just? && o.declared != o.address)
  ensures o.Report? ==> (o.addrStatus == NotComputed <==> o.address.Nothing?)
  ensures o.Report? ==> (o.srcStatus == Match <==> o.rtHash.Just? && o.srcDeclared == o.rtHash)
  ensures o.Report? ==> (o.srcStatus == Mismatch <==> o.rtHash.Just? && o.srcDeclared.Just? && o.srcDeclared != o.rtHash)
  ensures o.Report? ==> (o.srcStatus == NotComputed <==> o.rtHash.Nothing?)
  ensures o.Report? ==> (U("EIP170_RUNTIME_TOO_LARGE") in o.flags <==> RtLen(pp) > 24576)
  ensures o.Report? ==> (U("EIP3860_INITCODE_TOO_LARGE") in o.flags <==> CcLen(pp) > 49152)
  ensures o.Report? ==> (U("ADDRESS_MISMATCH") in o.flags <==> o.addrStatus == Mismatch)
  ensures o.Report? ==> (U("VERIFIED_SOURCE_MISMATCH") in o.flags <==> o.srcStatus == Mismatch)
  ensures o.Report? ==> (o.fail <==> RtLen(pp) > 24576 || CcLen(pp) > 49152 || o.addrStatus == Mismatch || o.srcStatus == Mismatch)
  ensures o.Report? ==> o.meta == (if RtLen(pp) <= 24576 then Metadata(Decode(RtBody(pp).value)) else NoMeta)
  ensures o.Report? ==> (U("METADATA_HASH_NOT_RECOMPUTABLE") in o.meta.flags <==> o.meta.scheme.Just?) && (o.meta.scheme.Just? ==> o.meta.present && o.meta.field.Just?)
  ensures o.Report? ==> o.flags == Flags(RtLen(pp) > 24576, CcLen(pp) > 49152, o.meta.flags, o.addrStatus, o.srcStatus)
{
  ReasonsIff(pp);
  o := Compute(pp, H);
  if o.Report? {
    RlpLemma(pp);
    if o.rtOk { MetaFlags(Decode(RtBody(pp).value)); }
    FlagMembership(!o.rtOk, !o.ccOk, o.meta.flags, o.addrStatus, o.srcStatus);
  }
}

method AssertSpec(pp: Opt, H: seq<int> -> seq<int>)
{
  hide *;
  var o := TwinCompute(pp, H);
  assert o.Refusal? <==> !Acceptable(pp);
  assert o.Refusal? ==> o.reasons == Reasons(pp) && |o.reasons| > 0 && o.flags == [U("INPUT_REFUSED")];
  assert o.Report? ==> o.rtLen == RtLen(pp) && o.ccLen == CcLen(pp);
  assert o.Report? ==> (o.rtOk <==> RtLen(pp) <= 24576) && (o.ccOk <==> CcLen(pp) <= 49152);
  assert o.Report? ==> o.rtHash == (if RtLen(pp) <= 24576 then Just(Hex(H(Decode(RtBody(pp).value)))) else Nothing) by { reveal Acceptable; }
  assert o.Report? ==> o.ccHash == (if CcLen(pp) <= 49152 then Just(Hex(H(Decode(CcBody(pp).value)))) else Nothing) by { reveal Acceptable; }
  assert o.Report? && IsCreate(pp) ==> o.address == Just(Hex(Low20(H(Rlp(Fixed(P(pp, "deployer"), 20).value, NonceOf(P(pp, "nonce")).value))))) by { reveal Acceptable, IsCreate, IsCreate2, U; }
  assert o.Report? ==> RlpOK(pp);
  assert o.Report? && !IsCreate(pp) && CcLen(pp) <= 49152 ==> o.address == Just(Hex(Low20(H([255] + Fixed(P(pp, "deployer"), 20).value + Fixed(P(pp, "salt"), 32).value + H(Decode(CcBody(pp).value)))))) by { reveal Acceptable; }
  assert o.Report? && !IsCreate(pp) && CcLen(pp) > 49152 ==> o.address == Nothing;
  assert o.Report? ==> o.declared == HexOf(P(pp, "declared_address"), 20) && o.srcDeclared == HexOf(P(pp, "declared_verified_source_hash"), 32);
  assert o.Report? ==> (o.addrStatus == Match <==> o.address.Just? && o.declared == o.address);
  assert o.Report? ==> (o.addrStatus == Mismatch <==> o.address.Just? && o.declared.Just? && o.declared != o.address);
  assert o.Report? ==> (o.addrStatus == NotComputed <==> o.address.Nothing?);
  assert o.Report? ==> (o.srcStatus == Match <==> o.rtHash.Just? && o.srcDeclared == o.rtHash);
  assert o.Report? ==> (o.srcStatus == Mismatch <==> o.rtHash.Just? && o.srcDeclared.Just? && o.srcDeclared != o.rtHash);
  assert o.Report? ==> (o.srcStatus == NotComputed <==> o.rtHash.Nothing?);
  assert o.Report? ==> (U("EIP170_RUNTIME_TOO_LARGE") in o.flags <==> RtLen(pp) > 24576);
  assert o.Report? ==> (U("EIP3860_INITCODE_TOO_LARGE") in o.flags <==> CcLen(pp) > 49152);
  assert o.Report? ==> (U("ADDRESS_MISMATCH") in o.flags <==> o.addrStatus == Mismatch);
  assert o.Report? ==> (U("VERIFIED_SOURCE_MISMATCH") in o.flags <==> o.srcStatus == Mismatch);
  assert o.Report? ==> (o.fail <==> RtLen(pp) > 24576 || CcLen(pp) > 49152 || o.addrStatus == Mismatch || o.srcStatus == Mismatch);
  assert o.Report? ==> o.meta == (if RtLen(pp) <= 24576 then Metadata(Decode(RtBody(pp).value)) else NoMeta) by { reveal Acceptable; }
  assert o.Report? ==> (U("METADATA_HASH_NOT_RECOMPUTABLE") in o.meta.flags <==> o.meta.scheme.Just?) && (o.meta.scheme.Just? ==> o.meta.present && o.meta.field.Just?);
  assert o.Report? ==> o.flags == Flags(RtLen(pp) > 24576, CcLen(pp) > 49152, o.meta.flags, o.addrStatus, o.srcStatus);
}

// Witnesses: concrete values, so the definitions cannot be emptied.
lemma Witnesses()
  ensures Nib(48) == 0 && Nib(97) == 10 && Nib(70) == 15 && Nib(103) == -1 && HexDigit(9) == 57 && HexDigit(10) == 97
  ensures NonceItem(0) == [128] && NonceItem(127) == [127] && NonceItem(128) == [129, 128] && NonceItem(1024) == [130, 4, 0]
  ensures CborHead([163], 0) == Just(Head(5, 3, 1)) && CborHead([88, 34], 0) == Just(Head(2, 34, 2)) && CborHead([89, 1, 0], 0) == Just(Head(2, 256, 3))
  ensures SchemeOf([(U("bzzr0"), VBytes([1]))]) == Just(U("bzzr0")) && SchemeOf([(U("ipfs"), VText([]))]) == Nothing
  ensures Compiler([(U("solc"), VBytes([0, 8, 20]))]) == Just(U("0.8.20"))
  ensures Body(Some(JStr([48, 120, 49]))) == Nothing && Decode([49, 50]) == [18] && !Given(Some(JNull)) && !Given(None)
{
  assert BE(127) == [127] && BE(128) == [128] && BE(4) == [4] && BE(1024) == [4, 0];
  assert |U("bzzr0")| == 5 && |U("ipfs")| == 4 && |U("bzzr1")| == 5 && U("bzzr0")[4] == 48 && U("bzzr1")[4] == 49;
  assert |U("solc")| == 4;
  assert NatStr(0) == [48] && NatStr(8) == [56] && NatStr(20) == [50, 48];
  assert U("0.8.20") == [48, 46, 56, 46, 50, 48];
  var f := [(U("solc"), VBytes([0, 8, 20]))];
  assert Lookup(f, U("solc")) == Just(VBytes([0, 8, 20]));
  assert NatStr(0) + [46] + NatStr(8) + [46] + NatStr(20) == [48, 46, 56, 46, 50, 48];
}
