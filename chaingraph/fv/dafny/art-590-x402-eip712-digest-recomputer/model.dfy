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

// ---- art-590 compute() ----
// H is keccak-256 over bytes, utf8 is TextEncoder (used for name and version only; the type strings are ASCII).

datatype Maybe<T> = Nothing | Just(value: T)
const Uint256Max: nat := 0xffff_ffff_ffff_ffff_ffff_ffff_ffff_ffff_ffff_ffff_ffff_ffff_ffff_ffff_ffff_ffff

function Nib(c: int): int { if 48 <= c <= 57 then c - 48 else if 97 <= c <= 102 then c - 87 else if 65 <= c <= 70 then c - 55 else -1 }
predicate AllHex(b: str) { forall i | 0 <= i < |b| :: Nib(b[i]) >= 0 }
predicate AllDigits(b: str) { forall i | 0 <= i < |b| :: 48 <= b[i] <= 57 }
function Decode(b: str): seq<int> { seq(|b| / 2, i requires 0 <= i < |b| / 2 => Nib(b[2 * i]) * 16 + Nib(b[2 * i + 1])) }
function HexDigit(d: int): int { if d < 10 then 48 + d else 87 + d }
function HexBare(b: seq<int>): str { seq(2 * |b|, i requires 0 <= i < 2 * |b| => HexDigit(if i % 2 == 0 then b[i / 2] / 16 else b[i / 2] % 16)) }
function Hex(b: seq<int>): str { [48, 120] + HexBare(b) }
function Strip(s: str): str { if |s| >= 2 && s[0] == 48 && (s[1] == 120 || s[1] == 88) then s[2..] else s }
function Address(v: Opt): Maybe<str> {
  if v.Some? && v.v.JStr? && |Strip(Trim(v.v.s))| == 40 && AllHex(Strip(Trim(v.v.s))) then
    var s := Strip(Trim(v.v.s));
    Just([48, 120] + seq(|s|, i requires 0 <= i < |s| => if 65 <= s[i] <= 70 then s[i] + 32 else s[i]))
  else Nothing
}
// Value of a string of digits in the given base.
function Value(s: str, base: nat): int decreases |s| { if |s| == 0 then 0 else Value(s[..|s| - 1], base) * base + Nib(s[|s| - 1]) }
function InRange(n: int): Maybe<nat> { if 0 <= n <= Uint256Max then Just(n as nat) else Nothing }
function Uint(v: Opt): Maybe<nat> {
  if v.Some? && v.v.JNum? then (if v.v.r == v.v.r.Floor as real then InRange(v.v.r.Floor) else Nothing)
  else if v.Some? && v.v.JStr? then
    var s := Trim(v.v.s);
    if |s| > 2 && s[0] == 48 && s[1] == 120 && AllHex(s[2..]) then InRange(Value(s[2..], 16))
    else if |s| > 0 && AllDigits(s) then InRange(Value(s, 10))
    else Nothing
  else Nothing
}
// ---- 32-byte words ----
function BytesOf(n: nat, k: nat): seq<int> decreases k { if k == 0 then [] else BytesOf(n / 256, k - 1) + [n % 256] }
function Word(n: nat): seq<int> { BytesOf(n, 32) }
function BEValue(b: seq<int>): int decreases |b| { if |b| == 0 then 0 else BEValue(b[..|b| - 1]) * 256 + b[|b| - 1] }
function Pow256(k: nat): nat decreases k { if k == 0 then 1 else 256 * Pow256(k - 1) }
function AddressWord(a: str): seq<int> { if |a| >= 2 then seq(12, _ => 0) + Decode(a[2..]) else [] }


function Hex32(v: Opt): Maybe<str> {
  if v.Some? && v.v.JStr? && |Strip(Trim(v.v.s))| == 64 && AllHex(Strip(Trim(v.v.s))) then
    var s := Strip(Trim(v.v.s));
    Just([48, 120] + seq(|s|, i requires 0 <= i < |s| => if 65 <= s[i] <= 70 then s[i] + 32 else s[i]))
  else Nothing
}
function Params(pp: Opt): Opt { if pp.Some? && (pp.v.JObj? || pp.v.JArr?) then pp else Some(JObj([])) }
function P(pp: Opt, k: string): Opt { Prop(Params(pp), U(k)) }
function Text(v: Opt): Maybe<str> { if v.Some? && v.v.JStr? && |v.v.s| > 0 then Just(v.v.s) else Nothing }

datatype Fields = Fields(name: Maybe<str>, version: Maybe<str>, chainId: Maybe<nat>, contract: Maybe<str>, from: Maybe<str>, to: Maybe<str>,
  value: Maybe<nat>, validAfter: Maybe<nat>, validBefore: Maybe<nat>, nonce: Maybe<str>)
function Read(pp: Opt): Fields {
  Fields(Text(P(pp, "name")), Text(P(pp, "version")), Uint(P(pp, "chainId")), Address(P(pp, "verifyingContract")), Address(P(pp, "from")), Address(P(pp, "to")),
    Uint(P(pp, "value")), Uint(P(pp, "validAfter")), Uint(P(pp, "validBefore")), Hex32(P(pp, "nonce")))
}
predicate Complete(f: Fields) {
  f.name.Just? && f.version.Just? && f.chainId.Just? && f.contract.Just? && f.from.Just? && f.to.Just? && f.value.Just? && f.validAfter.Just? && f.validBefore.Just? && f.nonce.Just?
}
function When(b: bool, s: string): seq<str> { if b then [U(s)] else [] }
function Reasons(f: Fields): seq<str> {
  When(f.name.Nothing?, "name is required (EIP-712 domain field, never defaulted)")
  + When(f.version.Nothing?, "version is required (EIP-712 domain field, never defaulted)")
  + When(f.chainId.Nothing?, "chainId is required and must be a non-negative uint256 (EIP-712 domain field, never defaulted)")
  + When(f.contract.Nothing?, "verifyingContract is required and must be a 20-byte hex address (EIP-712 domain field, never defaulted -- a guessed value defeats domain separation)")
  + When(f.from.Nothing?, "from is required and must be a 20-byte hex address")
  + When(f.to.Nothing?, "to is required and must be a 20-byte hex address")
  + When(f.value.Nothing?, "value is required and must be a non-negative uint256")
  + When(f.validAfter.Nothing?, "validAfter is required and must be a non-negative uint256")
  + When(f.validBefore.Nothing?, "validBefore is required and must be a non-negative uint256")
  + When(f.nonce.Nothing?, "nonce is required and must be a 32-byte hex value (bytes32)")
}
const DomainType: string := "EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"
const TransferType: string := "TransferWithAuthorization(address from,address to,uint256 value,uint256 validAfter,uint256 validBefore,bytes32 nonce)"

function DomainPre(f: Fields, H: seq<int> -> seq<int>, utf8: str -> seq<int>): seq<int>
  requires Complete(f)
{ H(U(DomainType)) + H(utf8(f.name.value)) + H(utf8(f.version.value)) + Word(f.chainId.value) + AddressWord(f.contract.value) }
function NonceBytes(n: str): seq<int> { if |n| >= 2 then Decode(n[2..]) else [] }
function StructPre(f: Fields, H: seq<int> -> seq<int>): seq<int>
  requires Complete(f)
{ H(U(TransferType)) + AddressWord(f.from.value) + AddressWord(f.to.value) + Word(f.value.value) + Word(f.validAfter.value) + Word(f.validBefore.value) + NonceBytes(f.nonce.value) }

datatype Out = Refused(fields: Fields, reasons: seq<str>) | Computed(fields: Fields, separator: seq<int>, structHash: seq<int>, digest: seq<int>)
function Compute(pp: Opt, H: seq<int> -> seq<int>, utf8: str -> seq<int>): Out {
  var f := Read(pp);
  if |Reasons(f)| > 0 || !Complete(f) then Refused(f, Reasons(f))
  else
    var d := H(DomainPre(f, H, utf8));
    var s := H(StructPre(f, H));
    Computed(f, d, s, H([25, 1] + d + s))
}

// ---- Output layout ----
function OS(m: Maybe<str>): O { if m.Just? then OStr(m.value) else ONull }
function Dec(m: Maybe<nat>): O { if m.Just? then OStr(NatStr(m.value)) else ONull }
function Strs(s: seq<str>): O { OArr(MapO((x: str) => OStr(x), s)) }
function Layout(verdict: string, f: Fields, reasons: seq<str>, d: O, s: O, g: O, flags: seq<str>, H: seq<int> -> seq<int>): O {
  OObj([(U("verdict"), OStr(U(verdict))), (U("reasons"), Strs(reasons)),
    (U("domain"), OObj([(U("name"), OS(f.name)), (U("version"), OS(f.version)), (U("chain_id"), Dec(f.chainId)), (U("verifying_contract"), OS(f.contract))])),
    (U("authorization"), OObj([(U("from"), OS(f.from)), (U("to"), OS(f.to)), (U("value"), Dec(f.value)), (U("valid_after"), Dec(f.validAfter)), (U("valid_before"), Dec(f.validBefore)), (U("nonce"), OS(f.nonce))])),
    (U("domain_separator"), d), (U("struct_hash"), s), (U("digest"), g),
    (U("domain_typehash"), OStr(Hex(H(U(DomainType))))), (U("transfer_with_authorization_typehash"), OStr(Hex(H(U(TransferType))))), (U("compliance_flags"), Strs(flags))])
}
function Render(pp: Opt, H: seq<int> -> seq<int>, utf8: str -> seq<int>): O {
  match Compute(pp, H, utf8)
  case Refused(f, r) => Layout("INDETERMINATE", f, r, ONull, ONull, ONull, [U("X402_DIGEST_INDETERMINATE"), U("X402_MALFORMED_INPUT")], H)
  case Computed(f, d, s, g) => Layout("DIGEST_COMPUTED", f, [], OStr(Hex(d)), OStr(Hex(s)), OStr(Hex(g)), [U("X402_DIGEST_COMPUTED")], H)
}

// ---- Specification ----
lemma WordLemma(n: nat, k: nat)
  requires n < Pow256(k)
  ensures |BytesOf(n, k)| == k && BEValue(BytesOf(n, k)) == n
  ensures forall i | 0 <= i < k :: 0 <= BytesOf(n, k)[i] < 256
  decreases k
{
  if k > 0 {
    WordLemma(n / 256, k - 1);
    var p := BytesOf(n / 256, k - 1);
    assert BytesOf(n, k) == p + [n % 256];
    assert BytesOf(n, k)[..k - 1] == p;
  }
}
lemma Pow32()
  ensures Pow256(32) == Uint256Max + 1
{
  assert Pow256(4) == 0x1_0000_0000;
  assert Pow256(8) == 0x1_0000_0000_0000_0000;
  assert Pow256(12) == 0x1_0000_0000_0000_0000_0000_0000;
  assert Pow256(16) == 0x1_0000_0000_0000_0000_0000_0000_0000_0000;
  assert Pow256(20) == 0x1_0000_0000_0000_0000_0000_0000_0000_0000_0000_0000;
  assert Pow256(24) == 0x1_0000_0000_0000_0000_0000_0000_0000_0000_0000_0000_0000_0000;
  assert Pow256(28) == 0x1_0000_0000_0000_0000_0000_0000_0000_0000_0000_0000_0000_0000_0000_0000;
  assert Pow256(32) == 0x1_0000_0000_0000_0000_0000_0000_0000_0000_0000_0000_0000_0000_0000_0000_0000_0000;
}
// Every address in a preimage is left-padded to 32 bytes.
ghost predicate AddrWordOK(a: str) { var w := AddressWord(a); |w| == 32 && (forall i | 0 <= i < 12 :: w[i] == 0) && w[12..] == Decode(a[2..]) }
lemma AddressLength(v: Opt)
  ensures Address(v).Just? ==> AddrWordOK(Address(v).value)
{
}
lemma ReasonsIff(f: Fields)
  ensures Reasons(f) == [] <==> Complete(f)
{
}
ghost predicate WordOK(n: nat) { |Word(n)| == 32 && BEValue(Word(n)) == n }
ghost predicate NumbersOK(f: Fields)
  requires Complete(f)
{ WordOK(f.chainId.value) && WordOK(f.value.value) && WordOK(f.validAfter.value) && WordOK(f.validBefore.value) }
ghost predicate AddressesOK(f: Fields)
  requires Complete(f)
{ AddrWordOK(f.contract.value) && AddrWordOK(f.from.value) && AddrWordOK(f.to.value) }
ghost predicate NonceOK(f: Fields)
  requires Complete(f)
{ |f.nonce.value| == 66 && |NonceBytes(f.nonce.value)| == 32 }
lemma InBounds(pp: Opt)
  requires Complete(Read(pp))
  ensures NumbersOK(Read(pp)) && AddressesOK(Read(pp)) && NonceOK(Read(pp))
{
  Pow32();
  forall n: nat | n <= Uint256Max ensures WordOK(n) { WordLemma(n, 32); }
  AddressLength(P(pp, "verifyingContract")); AddressLength(P(pp, "from")); AddressLength(P(pp, "to"));
}

method TwinCompute(pp: Opt, H: seq<int> -> seq<int>, utf8: str -> seq<int>) returns (o: Out)
  ensures o.Computed? <==> Complete(Read(pp))
  ensures o.fields == Read(pp)
  ensures o.Refused? ==> o.reasons == Reasons(Read(pp)) && |o.reasons| > 0
  ensures o.Computed? ==> o.separator == H(H(U(DomainType)) + H(utf8(o.fields.name.value)) + H(utf8(o.fields.version.value)) + Word(o.fields.chainId.value) + AddressWord(o.fields.contract.value))
  ensures o.Computed? ==> o.structHash == H(H(U(TransferType)) + AddressWord(o.fields.from.value) + AddressWord(o.fields.to.value) + Word(o.fields.value.value) + Word(o.fields.validAfter.value) + Word(o.fields.validBefore.value) + NonceBytes(o.fields.nonce.value))
  ensures o.Computed? ==> o.digest == H([25, 1] + o.separator + o.structHash)
  ensures o.Computed? ==> NumbersOK(o.fields)
  ensures o.Computed? ==> AddressesOK(o.fields)
  ensures o.Computed? ==> NonceOK(o.fields)
{
  ReasonsIff(Read(pp));
  o := Compute(pp, H, utf8);
  if o.Computed? { InBounds(pp); }
}

method AssertSpec(pp: Opt, H: seq<int> -> seq<int>, utf8: str -> seq<int>)
{
  hide *;
  var o := TwinCompute(pp, H, utf8);
  assert o.Computed? <==> Complete(Read(pp));
  assert o.fields == Read(pp);
  assert o.Refused? ==> o.reasons == Reasons(Read(pp)) && |o.reasons| > 0;
  assert o.Computed? ==> o.separator == H(H(U(DomainType)) + H(utf8(o.fields.name.value)) + H(utf8(o.fields.version.value)) + Word(o.fields.chainId.value) + AddressWord(o.fields.contract.value)) by { reveal Complete; }
  assert o.Computed? ==> o.structHash == H(H(U(TransferType)) + AddressWord(o.fields.from.value) + AddressWord(o.fields.to.value) + Word(o.fields.value.value) + Word(o.fields.validAfter.value) + Word(o.fields.validBefore.value) + NonceBytes(o.fields.nonce.value)) by { reveal Complete; }
  assert o.Computed? ==> o.digest == H([25, 1] + o.separator + o.structHash);
  assert o.Computed? ==> NumbersOK(o.fields) by { reveal Complete; }
  assert o.Computed? ==> AddressesOK(o.fields) by { reveal Complete; }
  assert o.Computed? ==> NonceOK(o.fields) by { reveal Complete; }
}

// Witnesses: concrete values, so the definitions cannot be emptied.
lemma Witnesses()
  ensures Nib(48) == 0 && Nib(97) == 10 && Nib(70) == 15 && Nib(103) == -1 && HexDigit(9) == 57 && HexDigit(10) == 97
  ensures BytesOf(258, 3) == [0, 1, 2] && Value([49, 50], 10) == 12 && Value([49, 97], 16) == 26 && InRange(-1) == Nothing && InRange(Uint256Max + 1) == Nothing && InRange(Uint256Max) == Just(Uint256Max)
  ensures Decode([49, 50]) == [18] && Strip([48, 88, 49]) == [49] && Uint(Some(JStr([49, 50]))) == Just(12) && Text(Some(JStr([]))) == Nothing
{
  assert BytesOf(1, 2) == [0, 1];
  assert [49, 50][..1] == [49] && [49, 97][..1] == [49];
  assert Value([49], 10) == 1 && Value([49], 16) == 1;
  assert Trim([49, 50]) == [49, 50];
  assert AllDigits([49, 50]);
}
