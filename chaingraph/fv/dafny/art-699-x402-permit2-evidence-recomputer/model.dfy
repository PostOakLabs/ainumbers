// Dafny model of compute().output_payload for the x402 Permit2 evidence recomputer.
// Text is a sequence of UTF-16 code units. JSON numbers carry the decimal text JavaScript prints.
// H is keccak-256 over bytes as a function parameter; the driver supplies the kernel's own copy.

type str = seq<int>

datatype J = JNull | JBool(b: bool) | JNum(t: str) | JBig(t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>) | JUndef | JNaN | JPosInf | JNegInf
datatype Opt = None | Some(v: J)
datatype O = ONull | OBool(b: bool) | OInt(i: int) | OStr(s: str) | OArr(a: seq<O>) | OObj(o: seq<(str, O)>)

datatype MStr = SN | SS(s: str)
datatype MInt = IN | IS(v: int)
datatype MBool = BN | BS(b: bool)
datatype NetRes = NetRes(cid: MInt, comparable: bool, why: str)
datatype Domain = Domain(name: str, chainId: MStr, vc: MStr, canonical: MBool, fieldCount: int)
datatype SigForm = SigForm(
  present: bool, lenClass: MStr, byteLen: MInt, sAbove: MBool, vForm: MStr, vOnchain: MBool,
  erc6492: bool, ecdsa: MBool, r: MStr, s: MStr, yParity: MInt, notes: seq<str>)
datatype Core = Core(
  verdict: str, variant: MStr, errors: seq<str>, warnings: seq<str>, reasons: seq<str>,
  domain: Domain, typeString: MStr, typeHash: MStr, domainTypeHash: str,
  domainSeparator: MStr, structHash: MStr, digest: MStr, message: O,
  x402Binding: O, window: O, nonceFacts: O, allowanceExpiry: O,
  signatureForm: SigForm, handoff591: O, sponsoredApproval: O, handoff612: O, scopeNote: str)
datatype Out = Outside | Result(c: Core)

function {:opaque} U(t: string): str
  ensures |U(t)| == |t|
{ seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function Ascii(s: str): seq<int> { s }

function Find(m: seq<(str, J)>, k: str): Opt decreases |m| {
  if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k)
}
function Prop(v: Opt, k: str): Opt {
  if v.Some? && v.v.JObj? then Find(v.v.o, k) else None
}
function Params(pp: Opt): Opt { if pp.Some? && pp.v.JObj? then pp else Some(JObj([])) }
function ObjProp(v: Opt, k: str): Opt {
  var x := Prop(v, k);
  if x.Some? && x.v.JObj? then x else None
}
function DefinedKey(o: seq<(str, J)>, k: str): bool {
  var v := Find(o, k);
  v.Some? && !v.v.JUndef?
}

// JavaScript String.prototype.trim white space set.
predicate Space(c: int) {
  9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}
function TrimL(s: str): str decreases |s| { if |s| > 0 && Space(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: str): str decreases |s| { if |s| > 0 && Space(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function {:opaque} Trim(s: str): str { TrimR(TrimL(s)) }

function TStr(v: Opt): MStr {
  if v.Some? && v.v.JStr? && |Trim(v.v.s)| > 0 then SS(Trim(v.v.s)) else SN
}
function MStrVal(m: MStr): str { if m.SS? then m.s else [] }
function MIntVal(m: MInt): int { if m.IS? then m.v else 0 }
function MBoolVal(m: MBool): bool { if m.BS? then m.b else false }

function NatStr(n: nat): str decreases n { if n < 10 then [48 + n] else NatStr(n / 10) + [48 + n % 10] }
function {:opaque} IntStr(n: int): str { if n < 0 then [45] + NatStr(-n) else NatStr(n) }

function {:opaque} Pow2Pos(e: nat): int
  ensures Pow2Pos(e) > 0
  ensures e >= 1 ==> Pow2Pos(e) >= 2
  decreases e
{
  if e == 0 then 1
  else if e % 2 == 0 then var h := Pow2Pos(e / 2); h * h
  else 2 * Pow2Pos(e - 1)
}
function {:opaque} Pow10Pos(e: nat): int
  ensures Pow10Pos(e) > 0
  ensures e >= 1 ==> Pow10Pos(e) >= 10
  decreases e
{
  if e == 0 then 1
  else if e % 2 == 0 then var h := Pow10Pos(e / 2); h * h
  else 10 * Pow10Pos(e - 1)
}
function MaxSafe(): int { 9007199254740991 }

function IsDigit(c: int): bool { 48 <= c <= 57 }
function AllDigitsFrom(s: str, i: nat): bool decreases |s| - i {
  if i >= |s| then true else IsDigit(s[i]) && AllDigitsFrom(s, i + 1)
}
function AllDigits(s: str): bool { AllDigitsFrom(s, 0) }
function ScanDigits(s: str, i: nat): nat
  ensures i <= ScanDigits(s, i)
  ensures i <= |s| ==> ScanDigits(s, i) <= |s|
  decreases |s| - i
{
  if i < |s| && IsDigit(s[i]) then ScanDigits(s, i + 1) else i
}
function AccumDigits(s: str, i: nat, e: nat, acc: int): int decreases |s| - i {
  if i >= e || i >= |s| then acc else AccumDigits(s, i + 1, e, acc * 10 + (s[i] - 48))
}
function DigitsValue(s: str): int { AccumDigits(s, 0, |s|, 0) }

function HexVal(c: int): int {
  if 48 <= c <= 57 then c - 48 else if 65 <= c <= 70 then c - 55 else if 97 <= c <= 102 then c - 87 else -1
}
function AllHexFrom(s: str, i: nat): bool decreases |s| - i {
  if i >= |s| then true else HexVal(s[i]) >= 0 && AllHexFrom(s, i + 1)
}
function AllHex(s: str): bool { AllHexFrom(s, 0) }
function HexAcc(s: str, i: nat, e: nat, acc: int): int decreases |s| - i {
  if i >= e || i >= |s| then acc else HexAcc(s, i + 1, e, acc * 16 + HexVal(s[i]))
}
function HexToInt(s: str): int { HexAcc(s, 0, |s|, 0) }
function {:opaque} LowerAscii(s: str): str {
  seq(|s|, i requires 0 <= i < |s| => if 65 <= s[i] <= 90 then s[i] + 32 else s[i])
}
function {:opaque} HasPrefix(s: str, p: str): bool { if |s| >= |p| then s[..|p|] == p else false }
function {:opaque} Rep(s: str, n: nat): str decreases n { if n == 0 then [] else s + Rep(s, n - 1) }
function {:opaque} ZeroPadLeft(s: str, n: nat): str { if |s| >= n then s else PadRec(s, (n - |s|) as nat) }
function PadRec(s: str, k: nat): str decreases k { if k == 0 then s else U("0") + PadRec(s, k - 1) }

function HexNib(n: int): int { if n < 10 then 48 + n else 87 + n }
function HexRec(bs: seq<int>, i: nat): str decreases |bs| - i {
  if i >= |bs| then [] else [HexNib(bs[i] / 16), HexNib(bs[i] % 16)] + HexRec(bs, i + 1)
}
function {:opaque} Hex(bs: seq<int>): str { U("0x") + HexRec(bs, 0) }
function HexFromNat(n: nat): str decreases n {
  if n < 16 then [HexNib(n)] else HexFromNat(n / 16) + [HexNib(n % 16)]
}
function {:opaque} HexOfInt(n: int): str { if n <= 0 then U("0") else HexFromNat(n as nat) }

function ByteAt(v: int, k: nat): int { (v / Pow2Pos(8 * k)) % 256 }
function {:opaque} UintWord(v: int): seq<int> { seq(32, i requires 0 <= i < 32 => ByteAt(v, 31 - i)) }

function StripHexPrefix(s: str): str {
  if |s| >= 2 && s[0] == 48 && (s[1] == 120 || s[1] == 88) then s[2..] else s
}
function {:opaque} AddrNorm(v: Opt): MStr {
  if v.Some? && v.v.JStr? then
    var b := StripHexPrefix(Trim(v.v.s));
    if |b| == 40 && AllHex(b) then SS(U("0x") + LowerAscii(b)) else SN
  else SN
}
function AddrVal(m: MStr): str { MStrVal(m) }
function PairBytes(s: str, i: nat): seq<int> decreases |s| - i {
  if i + 2 > |s| then [] else [HexVal(s[i]) * 16 + HexVal(s[i + 1])] + PairBytes(s, i + 2)
}
function AddrBytes(addr: str): seq<int> { PairBytes(addr, 2) }
function {:opaque} WordAddr(addr: str): seq<int> { seq(12, i requires 0 <= i < 12 => 0) + AddrBytes(addr) }

datatype ExpParse = ExpParse(ok: bool, val: int)
function ParseExpPart(t: str, after: nat): ExpParse {
  if after < |t| && (t[after] == 101 || t[after] == 69) then
    var es := after + 1;
    if es >= |t| then ExpParse(false, 0) else
    var eneg := t[es] == 45;
    var eplus := t[es] == 43;
    var ds := if eneg || eplus then es + 1 else es;
    var de := ScanDigits(t, ds);
    if de == ds || de != |t| then ExpParse(false, 0) else
    var raw := AccumDigits(t, ds, de, 0);
    ExpParse(true, if eneg then -raw else raw)
  else ExpParse(true, 0)
}
// Exact integer value of a finite JavaScript Number's String(v) text, when it is an integer.
function {:opaque} ParseNumInt(t: str): MInt {
  var neg := |t| > 0 && t[0] == 45;
  var st := if neg then 1 else 0;
  var iEnd := ScanDigits(t, st);
  var dot := iEnd < |t| && t[iEnd] == 46;
  var fStart := if dot then iEnd + 1 else iEnd;
  var fEnd := ScanDigits(t, fStart);
  var e := ParseExpPart(t, fEnd);
  if !e.ok || (iEnd == st && fEnd == fStart) then IN else
  var fl: nat := fEnd - fStart;
  var iv := AccumDigits(t, st, iEnd, 0);
  var fv := AccumDigits(t, fStart, fEnd, 0);
  var mant := iv * Pow10Pos(fl) + fv;
  var net := e.val - (fl as int);
  var sign := if neg then -1 else 1;
  if mant == 0 then IS(0)
  else if net >= 0 then IS(sign * mant * Pow10Pos(net as nat))
  else if net < -20 then IN
  else
    var d := Pow10Pos((-net) as nat);
    if mant % d == 0 then IS(sign * (mant / d)) else IN
}
function {:opaque} ParseUint256Str(s0: str): MInt {
  var s := Trim(s0);
  if |s| == 0 then IN
  else if |s| > 2 && s[0] == 48 && s[1] == 120 && AllHexFrom(s, 2) then
    var v := HexAcc(s, 2, |s|, 0);
    if v < Pow2Pos(256) then IS(v) else IN
  else if AllDigits(s) then
    var v := DigitsValue(s);
    if v < Pow2Pos(256) then IS(v) else IN
  else IN
}
function {:opaque} ParseUint256(v: Opt): MInt {
  if v.Some? && v.v.JStr? then ParseUint256Str(v.v.s)
  else if v.Some? && v.v.JNum? then
    var m := ParseNumInt(v.v.t);
    if m.IS? && m.v >= 0 && m.v < Pow2Pos(256) then m else IN
  else if v.Some? && v.v.JBig? then
    var t := v.v.t;
    if |t| > 0 && AllDigits(t) then
      var x := DigitsValue(t);
      if x < Pow2Pos(256) then IS(x) else IN
    else IN
  else IN
}
function FirstNonZero(s: str, i: nat): nat decreases |s| - i {
  if i >= |s| then |s| else if s[i] != 48 then i else FirstNonZero(s, i + 1)
}
function Take16(s: str, i: nat, k: nat, acc: int): int decreases 16 - k {
  if k >= 16 then acc
  else if i < |s| then Take16(s, i + 1, k + 1, acc * 10 + (s[i] - 48))
  else Take16(s, i, k + 1, acc * 10)
}
function HasNonZeroFrom(s: str, i: nat): bool decreases |s| - i {
  if i >= |s| then false else s[i] != 48 || HasNonZeroFrom(s, i + 1)
}
// True when a finite number's String(v) text has magnitude above 9007199254740991.
function {:opaque} BeyondSafe(t: str): bool {
  var neg := |t| > 0 && t[0] == 45;
  var st := if neg then 1 else 0;
  var ie := ScanDigits(t, st);
  if ie == st then false else
  var dot := ie < |t| && t[ie] == 46;
  var fs := if dot then ie + 1 else ie;
  var fe := ScanDigits(t, fs);
  var e := ParseExpPart(t, fe);
  if !e.ok then false else
  var dg := t[st..ie] + t[fs..fe];
  var fz := FirstNonZero(dg, 0);
  if fz >= |dg| then false else
  var eff := (ie - st) as int + e.val - (fz as int);
  if eff > 16 then true
  else if eff < 16 then false
  else
    var pre := Take16(dg, fz, 0, 0);
    if pre > 9007199254740991 then true
    else if pre < 9007199254740991 then false
    else HasNonZeroFrom(dg, fz + 16)
}
function {:opaque} IsBigJNum(v: Opt): bool {
  v.Some? && v.v.JNum? && BeyondSafe(v.v.t)
}
function {:opaque} NetworkOf(v: Opt): NetRes {
  var s := TStr(v);
  if s.SN? then NetRes(IN, false, U("network absent"))
  else if HasPrefix(s.s, U("eip155:")) && |s.s| > 7 && AllDigits(s.s[7..]) then
    NetRes(IS(DigitsValue(s.s[7..])), true, [])
  else if |s.s| > 0 && AllDigits(s.s) then NetRes(IS(DigitsValue(s.s)), true, [])
  else NetRes(IN, false, U("network \"") + s.s + U("\" is not an eip155 chain reference, so no chain id can be compared"))
}

function VariantRaw(pp: Opt): MStr { TStr(Prop(Params(pp), U("variant"))) }
function VariantIs(raw: str): bool {
  raw == U("x402_witness_transfer") || raw == U("permit_transfer_from") || raw == U("permit_single")
}
function BatchIs(raw: str): bool {
  raw == U("permit_batch_transfer_from") || raw == U("x402_batch_witness_transfer") || raw == U("permit_batch")
}
function IsX(pp: Opt): bool { var v := VariantRaw(pp); v.SS? && v.s == U("x402_witness_transfer") }
function IsTransfer(pp: Opt): bool { var v := VariantRaw(pp); v.SS? && v.s == U("permit_transfer_from") }
function IsSingle(pp: Opt): bool { var v := VariantRaw(pp); v.SS? && v.s == U("permit_single") }
function IsTransferLike(pp: Opt): bool { IsX(pp) || IsTransfer(pp) }

function Chain(pp: Opt): MInt { ParseUint256(Prop(Params(pp), U("chainId"))) }
function Verifying(pp: Opt): MStr { AddrNorm(Prop(Params(pp), U("verifyingContract"))) }
function VersionSupplied(pp: Opt): bool {
  var p := Params(pp);
  var pv := p.Some? && p.v.JObj? && DefinedKey(p.v.o, U("version"));
  var d := ObjProp(p, U("domain"));
  pv || (d.Some? && d.v.JObj? && DefinedKey(d.v.o, U("version")))
}
function PermitToken(pp: Opt): MStr { AddrNorm(Prop(ObjProp(Params(pp), U("permitted")), U("token"))) }
function PermitAmount(pp: Opt): MInt { ParseUint256(Prop(ObjProp(Params(pp), U("permitted")), U("amount"))) }
function Spender(pp: Opt): MStr { AddrNorm(Prop(Params(pp), U("spender"))) }
function Nonce(pp: Opt): MInt { ParseUint256(Prop(Params(pp), U("nonce"))) }
function Deadline(pp: Opt): MInt { ParseUint256(Prop(Params(pp), U("deadline"))) }
function WitnessTo(pp: Opt): MStr { AddrNorm(Prop(ObjProp(Params(pp), U("witness")), U("to"))) }
function WitnessAfter(pp: Opt): MInt { ParseUint256(Prop(ObjProp(Params(pp), U("witness")), U("validAfter"))) }
function DetailsToken(pp: Opt): MStr { AddrNorm(Prop(ObjProp(Params(pp), U("details")), U("token"))) }
function DetailsAmount(pp: Opt): MInt { ParseUint256(Prop(ObjProp(Params(pp), U("details")), U("amount"))) }
function DetailsExpiration(pp: Opt): MInt { ParseUint256(Prop(ObjProp(Params(pp), U("details")), U("expiration"))) }
function DetailsNonce(pp: Opt): MInt { ParseUint256(Prop(ObjProp(Params(pp), U("details")), U("nonce"))) }
function SigDeadline(pp: Opt): MInt { ParseUint256(Prop(Params(pp), U("sigDeadline"))) }
function FromAddr(pp: Opt): MStr { AddrNorm(Prop(Params(pp), U("from"))) }
function NowUnix(pp: Opt): MInt { ParseUint256(Prop(Params(pp), U("now_unix"))) }
function Requirement(pp: Opt): Opt { ObjProp(Params(pp), U("requirement")) }
function RequirementDeclared(pp: Opt): bool { Requirement(pp).Some? }
function ReqScheme(pp: Opt): MStr {
  var s := TStr(Prop(Requirement(pp), U("scheme")));
  if s.SS? && (s.s == U("exact") || s.s == U("upto")) then s else SN
}
function ReqAsset(pp: Opt): MStr { AddrNorm(Prop(Requirement(pp), U("asset"))) }
function ReqPayTo(pp: Opt): MStr { AddrNorm(Prop(Requirement(pp), U("payTo"))) }
function ReqAmount(pp: Opt): MInt { ParseUint256(Prop(Requirement(pp), U("amount"))) }
function {:opaque} NetworkRes(pp: Opt): NetRes {
  if RequirementDeclared(pp) then NetworkOf(Prop(Requirement(pp), U("network")))
  else NetRes(IN, false, U("no payment requirement was supplied"))
}
function SignedToken(pp: Opt): MStr { if IsSingle(pp) then DetailsToken(pp) else PermitToken(pp) }
function SignedAmount(pp: Opt): MInt { if IsSingle(pp) then DetailsAmount(pp) else PermitAmount(pp) }
function {:opaque} SpenderIsProxy(pp: Opt): MBool {
  var s := Spender(pp);
  if s.SS? then BS(s.s == U("0x402085c248eea27d92e8b30b2c58ed07f9e20001")) else BN
}
function {:opaque} WitnessMatches(pp: Opt): MBool {
  if !IsX(pp) then BN
  else
    var pt := ReqPayTo(pp);
    if pt.SN? then BN else BS(WitnessTo(pp).SS? && WitnessTo(pp).s == pt.s)
}
function {:opaque} TokenMatches(pp: Opt): MBool {
  var a := ReqAsset(pp);
  if a.SN? then BN else BS(SignedToken(pp).SS? && SignedToken(pp).s == a.s)
}
function {:opaque} ChainMatches(pp: Opt): MBool {
  var n := NetworkRes(pp);
  if n.comparable && Chain(pp).IS? && n.cid.IS? then BS(Chain(pp).v == n.cid.v) else BN
}
function {:opaque} AmountRelation(pp: Opt): str {
  var ra := ReqAmount(pp);
  var sc := ReqScheme(pp);
  var sa := SignedAmount(pp);
  if ra.IS? && sc.SS? then
    if sc.s == U("exact") then (if sa.IS? && sa.v == ra.v then U("EQUAL") else U("NOT_EQUAL"))
    else if sa.IS? && sa.v == ra.v then U("EQUAL_TO_CEILING")
    else if sa.IS? && ra.v < sa.v then U("WITHIN_CEILING")
    else U("EXCEEDS_CEILING")
  else U("NOT_EVALUATED")
}
function TriBool(v: Opt): MBool { if v.Some? && v.v.JBool? then BS(v.v.b) else BN }
function {:opaque} NonceUsed(pp: Opt): MBool { TriBool(Prop(Params(pp), U("nonce_already_used"))) }
function ExtObj(pp: Opt): Opt { ObjProp(Params(pp), U("eip2612GasSponsoring")) }

function SecpOrder(): int { 0xfffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141 }
function HalfOrder(): int { SecpOrder() / 2 }
function SigNone(): SigForm {
  SigForm(false, SN, IN, BN, SN, BN, false, BN, SN, SN, IN, [])
}
function {:opaque} SigOf(v: Opt): SigForm {
  var t := TStr(v);
  if t.SN? then SigNone() else
  var body := StripHexPrefix(t.s);
  if !AllHex(body) || |body| % 2 != 0 then
    SigForm(true, SS(U("other-non-ecdsa")), IN, BN, SN, BN, false, BS(false), SN, SN, IN,
      [U("signature is not an even-length hex string, so no signature form can be read from it")])
  else if |body| >= 64 && LowerAscii(body[|body| - 64..]) == Rep(U("6492"), 16) then
    SigForm(true, SS(U("erc6492-wrapped")), IS(|body| / 2), BN, SN, BN, true, BS(false), SN, SN, IN,
      [U("signature carries the counterfactual-deployment wrapper marker, so it wraps a contract-wallet signature and elliptic-curve recovery does not apply to these bytes")])
  else if |body| == 130 then
    var rHex := LowerAscii(body[..64]);
    var sBig := HexToInt(body[64..128]);
    var vv := HexToInt(body[128..130]);
    var vForm := if vv == 0 || vv == 1 then SS(U("raw_y_parity")) else if vv == 27 || vv == 28 then SS(U("legacy_27_28")) else SS(U("unrecognised"));
    var vOn := if vv == 27 || vv == 28 then BS(true) else if vv == 0 || vv == 1 then BS(false) else BS(false);
    var yp := if vv == 0 then IS(0) else if vv == 1 then IS(1) else if vv == 27 then IS(0) else if vv == 28 then IS(1) else IN;
    var high := sBig > HalfOrder();
    var vNote := if vv == 0 || vv == 1 then [U("the 65-byte form carries a raw y-parity byte of ") + IntStr(vv) + U(" where the on-chain recovery precompile expects 27 or 28, so an unmodified submission of these bytes recovers nothing")]
      else if vv == 27 || vv == 28 then [] else [U("the final byte of the 65-byte form is ") + IntStr(vv) + U(", which is neither a raw y-parity bit nor the 27/28 the on-chain recovery precompile expects")];
    var sNote := if high then [U("s sits above half the curve order. The Permit2 signature-verification library masks only the compact form's parity bit and applies no low-s rule, so it accepts this; other token implementations reject it outright, which is why the fact travels with the digest")] else [];
    SigForm(true, SS(U("65")), IS(65), BS(high), vForm, vOn, false, BS(vv == 0 || vv == 1 || vv == 27 || vv == 28),
      SS(U("0x") + rHex), SS(U("0x") + ZeroPadLeft(HexOfInt(sBig), 64)), yp, vNote + sNote)
  else if |body| == 128 then
    var rHex := LowerAscii(body[..64]);
    var vs := HexToInt(body[64..128]);
    var top := if vs >= Pow2Pos(255) then 1 else 0;
    var sBig := if top == 1 then vs - Pow2Pos(255) else vs;
    var high := sBig > HalfOrder();
    var sNote := if high then [U("s sits above half the curve order. The Permit2 signature-verification library masks only the compact form's parity bit and applies no low-s rule, so it accepts this; other token implementations reject it outright, which is why the fact travels with the digest")] else [];
    SigForm(true, SS(U("64-eip2098")), IS(64), BS(high), SS(U("compact_packed_y_parity")), BS(true), false, BS(true),
      SS(U("0x") + rHex), SS(U("0x") + ZeroPadLeft(HexOfInt(sBig), 64)), IS(top),
      [U("compact 64-byte form: the y-parity bit was unpacked from the high bit of the second word and the s value was masked back out")] + sNote)
  else
    SigForm(true, SS(U("other-non-ecdsa")), IS(|body| / 2), BN, SN, BN, false, BS(false), SN, SN, IN,
      [U("signature is ") + IntStr((|body| / 2) as int) + U(" bytes, which is neither the 65-byte nor the 64-byte elliptic-curve form, so recovery does not apply and a contract-wallet verification path would be the one to read these bytes")])
}
function SigField(pp: Opt): SigForm { SigOf(Prop(Params(pp), U("signature"))) }

function ErrVariant(pp: Opt): seq<str> {
  var v := VariantRaw(pp);
  if v.SN? then [U("variant is required and must be one of x402_witness_transfer, permit_transfer_from, permit_single (never inferred from the other fields)")]
  else if VariantIs(v.s) then []
  else if BatchIs(v.s) then [U("variant \"") + v.s + U("\" is a batch message shape and is refused in this version: a batch hashes an array of items and this kernel encodes single items only")]
  else [U("variant \"") + v.s + U("\" is not recognised and is refused rather than approximated; supported: x402_witness_transfer, permit_transfer_from, permit_single")]
}
function ErrDomain(pp: Opt): seq<str> {
  (if Chain(pp).IN? then [U("chainId is required and must be a non-negative uint256 (domain field, never defaulted)")] else [])
  + (if Verifying(pp).SN? then [U("verifyingContract is required and must be a 20-byte hex address (domain field, never defaulted: a guessed value defeats domain separation)")] else [])
  + (if VersionSupplied(pp) then [U("a version field was supplied for the domain, and this domain has exactly three fields (name, chainId, verifyingContract). Hashing a four-field domain produces a different separator and therefore a different digest, so the field is refused rather than dropped")] else [])
}
function ErrTransfer(pp: Opt): seq<str> {
  (if PermitToken(pp).SN? then [U("permitted.token is required and must be a 20-byte hex address")] else [])
  + (if PermitAmount(pp).IN? then [U("permitted.amount is required and must be a non-negative uint256")] else [])
  + (if Spender(pp).SN? then [U("spender is required and must be a 20-byte hex address")] else [])
  + (if Nonce(pp).IN? then [U("nonce is required and must be a non-negative uint256")] else [])
  + (if Deadline(pp).IN? then [U("deadline is required and must be a non-negative uint256 (unix seconds)")] else [])
  + (if IsX(pp) then
      (if WitnessTo(pp).SN? then [U("witness.to is required and must be a 20-byte hex address (it is the destination the witness binds)")] else [])
      + (if WitnessAfter(pp).IN? then [U("witness.validAfter is required and must be a non-negative uint256 (unix seconds)")] else [])
    else [])
}
function ErrSingle(pp: Opt): seq<str> {
  (if DetailsToken(pp).SN? then [U("details.token is required and must be a 20-byte hex address")] else [])
  + (if DetailsAmount(pp).IN? then [U("details.amount is required and must be a non-negative integer")]
     else if DetailsAmount(pp).v > Pow2Pos(160) - 1 then [U("details.amount exceeds the 160-bit width this message shape encodes")] else [])
  + (if DetailsExpiration(pp).IN? then [U("details.expiration is required and must be a non-negative integer")]
     else if DetailsExpiration(pp).v > Pow2Pos(48) - 1 then [U("details.expiration exceeds the 48-bit width this message shape encodes")] else [])
  + (if DetailsNonce(pp).IN? then [U("details.nonce is required and must be a non-negative integer")]
     else if DetailsNonce(pp).v > Pow2Pos(48) - 1 then [U("details.nonce exceeds the 48-bit width this message shape encodes")] else [])
  + (if Spender(pp).SN? then [U("spender is required and must be a 20-byte hex address")] else [])
  + (if SigDeadline(pp).IN? then [U("sigDeadline is required and must be a non-negative uint256 (unix seconds)")] else [])
}
function {:opaque} ErrorsList(pp: Opt): seq<str> {
  ErrVariant(pp) + ErrDomain(pp)
  + (if IsTransferLike(pp) then ErrTransfer(pp) else if IsSingle(pp) then ErrSingle(pp) else [])
}
function HasErrors(pp: Opt): bool { |ErrorsList(pp)| > 0 }

function {:opaque} WarnNoncanon(pp: Opt): seq<str> {
  var vc := Verifying(pp);
  if vc.SS? && vc.s != U("0x000000000022d473030f116ddee9f6b43ac78ba3") then [U("verifyingContract is not the canonical Permit2 deployment, so this digest belongs to some other deployment of the same message shape")] else []
}
function ErrWarnings(pp: Opt): seq<str> { WarnNoncanon(pp) + SigField(pp).notes }
function ExtErrors(pp: Opt): seq<str> {
  var e := ExtObj(pp);
  if !e.Some? then []
  else
    var ef := AddrNorm(Prop(e, U("from"))); var ea := AddrNorm(Prop(e, U("asset"))); var es := AddrNorm(Prop(e, U("spender")));
    var em := ParseUint256(Prop(e, U("amount"))); var en := ParseUint256(Prop(e, U("nonce"))); var ed := ParseUint256(Prop(e, U("deadline")));
    var sg := TStr(Prop(e, U("signature"))); var vr := TStr(Prop(e, U("version")));
    (if ef.SN? then [U("eip2612GasSponsoring.from must be a 20-byte hex address")] else [])
    + (if ea.SN? then [U("eip2612GasSponsoring.asset must be a 20-byte hex address")] else [])
    + (if es.SN? then [U("eip2612GasSponsoring.spender must be a 20-byte hex address")] else [])
    + (if em.IN? then [U("eip2612GasSponsoring.amount must be a non-negative uint256")] else [])
    + (if en.IN? then [U("eip2612GasSponsoring.nonce must be a non-negative uint256")] else [])
    + (if ed.IN? then [U("eip2612GasSponsoring.deadline must be a non-negative uint256")] else [])
    + (if sg.SN? then [U("eip2612GasSponsoring.signature must be supplied")] else [])
    + (if vr.SN? then [U("eip2612GasSponsoring.version must be supplied")] else [])
    + (if sg.SS? && !(SigOf(Some(JStr(sg.s))).lenClass.SS? && SigOf(Some(JStr(sg.s))).lenClass.s == U("65")) then [U("eip2612GasSponsoring.signature must be the 65-byte concatenated form")] else [])
}
function ExtSpenderCanonical(pp: Opt): MBool {
  var e := ExtObj(pp);
  if !e.Some? then BN else
  var es := AddrNorm(Prop(e, U("spender")));
  if es.SN? then BN else BS(es.s == U("0x000000000022d473030f116ddee9f6b43ac78ba3"))
}
function ExtOwnerMatches(pp: Opt): MBool {
  var e := ExtObj(pp);
  if !e.Some? then BN else
  var ef := AddrNorm(Prop(e, U("from"))); var fr := FromAddr(pp);
  if ef.SN? || fr.SN? then BN else BS(ef.s == fr.s)
}
function ExtAmountCovers(pp: Opt): MBool {
  var e := ExtObj(pp);
  if !e.Some? then BN else
  var em := ParseUint256(Prop(e, U("amount"))); var sa := SignedAmount(pp);
  if em.IN? || sa.IN? then BN else BS(em.v >= sa.v)
}
function ExtDeadlineStatus(pp: Opt): str {
  var e := ExtObj(pp);
  if !e.Some? then U("NOT_EVALUATED") else
  var ed := ParseUint256(Prop(e, U("deadline"))); var now := NowUnix(pp);
  if ed.IS? && now.IS? then (if now.v <= ed.v then U("WITHIN") else U("EXPIRED")) else U("NOT_EVALUATED")
}
function ExtTokenName(pp: Opt): MStr {
  var ex := ObjProp(Requirement(pp), U("extra"));
  if ex.Some? then TStr(Prop(ex, U("name"))) else SN
}
function ExtTokenVersion(pp: Opt): MStr {
  var ex := ObjProp(Requirement(pp), U("extra"));
  if ex.Some? then TStr(Prop(ex, U("version"))) else SN
}
function {:opaque} SponsoredWarnings(pp: Opt): seq<str> {
  var e := ExtObj(pp);
  if !e.Some? then [] else
  (if ExtSpenderCanonical(pp).BS? && !ExtSpenderCanonical(pp).b then [U("the sponsored approval names a spender other than the canonical Permit2 deployment, so it would not put the transfer contract in funds")] else [])
  + (if ExtOwnerMatches(pp).BS? && !ExtOwnerMatches(pp).b then [U("the sponsored approval owner is not the payer claimed for the transfer message")] else [])
  + (if ExtAmountCovers(pp).BS? && !ExtAmountCovers(pp).b then [U("the sponsored approval amount is below the amount the transfer message signs for")] else [])
  + (if ExtDeadlineStatus(pp) == U("EXPIRED") then [U("the declared current time is past the sponsored approval deadline")] else [])
  + (if ExtTokenName(pp).SN? || ExtTokenVersion(pp).SN? then [U("the token typed-data domain name or version was not declared in the requirement extra block, so the sponsored-approval handoff record carries nulls for them rather than an assumed value. The extension payload's own version field is a schema version and is never used here")] else [])
}
function IsOutside(pp: Opt): bool {
  var p := Params(pp); var e := ExtObj(pp); var r := Requirement(pp);
  IsBigJNum(Prop(p, U("chainId"))) || IsBigJNum(Prop(p, U("now_unix")))
  || (if IsTransferLike(pp) then
        IsBigJNum(Prop(ObjProp(p, U("permitted")), U("amount"))) || IsBigJNum(Prop(p, U("nonce"))) || IsBigJNum(Prop(p, U("deadline")))
        || (if IsX(pp) then IsBigJNum(Prop(ObjProp(p, U("witness")), U("validAfter"))) else false)
      else if IsSingle(pp) then
        IsBigJNum(Prop(ObjProp(p, U("details")), U("amount"))) || IsBigJNum(Prop(ObjProp(p, U("details")), U("expiration")))
        || IsBigJNum(Prop(ObjProp(p, U("details")), U("nonce"))) || IsBigJNum(Prop(p, U("sigDeadline")))
      else false)
  || IsBigJNum(Prop(r, U("amount")))
  || (if e.Some? then IsBigJNum(Prop(e, U("amount"))) || IsBigJNum(Prop(e, U("nonce"))) || IsBigJNum(Prop(e, U("deadline"))) else false)
}
function EffectiveDeadline(pp: Opt): MInt { if IsSingle(pp) then SigDeadline(pp) else Deadline(pp) }
function {:opaque} DeadlineStatus(pp: Opt): str {
  var n := NowUnix(pp);
  if n.IN? then U("NOT_EVALUATED") else if n.v <= MIntVal(EffectiveDeadline(pp)) then U("WITHIN") else U("EXPIRED")
}
function {:opaque} ValidAfterStatus(pp: Opt): str {
  var n := NowUnix(pp);
  if !IsX(pp) || n.IN? then U("NOT_EVALUATED")
  else if n.v >= MIntVal(WitnessAfter(pp)) then U("ACTIVE") else U("NOT_YET_VALID")
}
function AllowanceClass(pp: Opt): str {
  var ex := DetailsExpiration(pp);
  if ex.IS? && ex.v == 0 then U("CURRENT_BLOCK_ONLY")
  else if NowUnix(pp).IN? then U("NOT_EVALUATED")
  else if nowval(pp) <= MIntVal(ex) then U("WITHIN") else U("EXPIRED")
}
function nowval(pp: Opt): int { MIntVal(NowUnix(pp)) }
function {:opaque} SigHandoffPresent(pp: Opt): bool {
  var s := SigField(pp);
  s.ecdsa.BS? && s.ecdsa.b && s.r.SS? && s.s.SS? && s.yParity.IS?
}
function {:opaque} SuccessWarnings1(pp: Opt): seq<str> {
  var nr := NetworkRes(pp);
  WarnNoncanon(pp) + SigField(pp).notes
  + (if IsX(pp) && SpenderIsProxy(pp).BS? && !SpenderIsProxy(pp).b then [U("the signed spender is not the pinned x402 exact proxy, so the destination binding this witness pattern relies on would be enforced by some other contract")] else [])
  + (if IsX(pp) && ReqPayTo(pp).SS? && WitnessMatches(pp).BS? && !WitnessMatches(pp).b then [U("the destination bound into the witness is not the payTo address of the declared requirement")] else [])
  + (if ReqAsset(pp).SS? && TokenMatches(pp).BS? && !TokenMatches(pp).b then [U("the token in the signed message is not the asset of the declared requirement")] else [])
  + (if nr.comparable && ChainMatches(pp).BS? && !ChainMatches(pp).b then [U("the signed chain id does not match the chain the declared requirement names, and a wallet asked to sign for a chain other than the active one should refuse")] else [])
}
function {:opaque} SuccessWarnings2(pp: Opt): seq<str> {
  var rel := AmountRelation(pp);
  var now := NowUnix(pp);
  (if ReqAmount(pp).IS? && ReqScheme(pp).SS? && (rel == U("NOT_EQUAL") || rel == U("EXCEEDS_CEILING")) then
      [U("under the \"") + ReqScheme(pp).s + U("\" scheme the requirement amount ") + IntStr(ReqAmount(pp).v) + U(" does not hold against the signed amount ") + IntStr(MIntVal(SignedAmount(pp)))]
     else if RequirementDeclared(pp) && ReqAmount(pp).IS? && ReqScheme(pp).SN? then
      [U("the requirement declares no recognised scheme, so the amount comparison has no rule to apply and is reported as not evaluated")]
     else [])
  + (if now.IS? && DeadlineStatus(pp) == U("EXPIRED") then [U("the declared current time is past the signed deadline")] else [])
  + (if IsX(pp) && now.IS? && ValidAfterStatus(pp) == U("NOT_YET_VALID") then [U("the declared current time is earlier than the witness validAfter, and the proxy rejects a settlement attempted before that point")] else [])
}
function {:opaque} SuccessWarnings3(pp: Opt): seq<str> {
  var ex := DetailsExpiration(pp);
  (if NonceUsed(pp).BS? && NonceUsed(pp).b then [U("the caller declares this nonce already spent against its own record, and this kernel reads no chain to confirm or contradict that")] else [])
  + (if IsSingle(pp) && ex.IS? && ex.v == 0 then [U("an expiration of zero does not mean the allowance never expires: the stored expiration is set to the block timestamp, so the allowance lasts only the duration of that block")] else [])
  + (if SigHandoffPresent(pp) && FromAddr(pp).SN? then [U("no claimed signer was supplied, so the handoff record carries a null claimedFrom and the receiving node will report that rather than a binding")] else [])
  + SponsoredWarnings(pp)
}
function {:opaque} SuccessWarnings(pp: Opt): seq<str> {
  SuccessWarnings1(pp) + SuccessWarnings2(pp) + SuccessWarnings3(pp)
}
function {:opaque} WarningsOf(pp: Opt): seq<str> { if HasErrors(pp) then ErrWarnings(pp) else SuccessWarnings(pp) }
function TypeDomainText(): str { U("EIP712Domain(string name,uint256 chainId,address verifyingContract)") }
function TypeTokenText(): str { U("TokenPermissions(address token,uint256 amount)") }
function TypeWitnessText(): str { U("Witness(address to,uint256 validAfter)") }
function TypeWitnessTransferText(): str { U("PermitWitnessTransferFrom(TokenPermissions permitted,address spender,uint256 nonce,uint256 deadline,Witness witness)TokenPermissions(address token,uint256 amount)Witness(address to,uint256 validAfter)") }
function TypeTransferText(): str { U("PermitTransferFrom(TokenPermissions permitted,address spender,uint256 nonce,uint256 deadline)TokenPermissions(address token,uint256 amount)") }
function TypeDetailsText(): str { U("PermitDetails(address token,uint160 amount,uint48 expiration,uint48 nonce)") }
function TypeSingleText(): str { U("PermitSingle(PermitDetails details,address spender,uint256 sigDeadline)PermitDetails(address token,uint160 amount,uint48 expiration,uint48 nonce)") }

function TokenPermissionsHash(pp: Opt, K: seq<int> -> seq<int>): seq<int> {
  K(K(Ascii(TypeTokenText())) + WordAddr(MStrVal(PermitToken(pp))) + UintWord(MIntVal(PermitAmount(pp))))
}
function WitnessHash(pp: Opt, K: seq<int> -> seq<int>): seq<int> {
  K(K(Ascii(TypeWitnessText())) + WordAddr(MStrVal(WitnessTo(pp))) + UintWord(MIntVal(WitnessAfter(pp))))
}
function DetailsHash(pp: Opt, K: seq<int> -> seq<int>): seq<int> {
  K(K(Ascii(TypeDetailsText())) + WordAddr(MStrVal(SignedToken(pp))) + UintWord(MIntVal(DetailsAmount(pp)))
    + UintWord(MIntVal(DetailsExpiration(pp))) + UintWord(MIntVal(DetailsNonce(pp))))
}
function {:opaque} DomainSeparatorVal(pp: Opt, K: seq<int> -> seq<int>): seq<int> {
  K(K(Ascii(TypeDomainText())) + K(Ascii(U("Permit2"))) + UintWord(MIntVal(Chain(pp))) + WordAddr(MStrVal(Verifying(pp))))
}
function {:opaque} TypeHashVal(pp: Opt, K: seq<int> -> seq<int>): seq<int> {
  if IsX(pp) then K(Ascii(TypeWitnessTransferText()))
  else if IsTransfer(pp) then K(Ascii(TypeTransferText()))
  else K(Ascii(TypeSingleText()))
}
function {:opaque} StructHashVal(pp: Opt, K: seq<int> -> seq<int>): seq<int> {
  if IsX(pp) then
    K(TypeHashVal(pp, K) + TokenPermissionsHash(pp, K) + WordAddr(MStrVal(Spender(pp)))
      + UintWord(MIntVal(Nonce(pp))) + UintWord(MIntVal(Deadline(pp))) + WitnessHash(pp, K))
  else if IsTransfer(pp) then
    K(TypeHashVal(pp, K) + TokenPermissionsHash(pp, K) + WordAddr(MStrVal(Spender(pp)))
      + UintWord(MIntVal(Nonce(pp))) + UintWord(MIntVal(Deadline(pp))))
  else
    K(TypeHashVal(pp, K) + DetailsHash(pp, K) + WordAddr(MStrVal(Spender(pp))) + UintWord(MIntVal(SigDeadline(pp))))
}
function {:opaque} DigestVal(pp: Opt, K: seq<int> -> seq<int>): seq<int> {
  K([25, 1] + DomainSeparatorVal(pp, K) + StructHashVal(pp, K))
}
function TokPermRule(pp: Opt, K: seq<int> -> seq<int>): seq<int> {
  K(K(Ascii(U("TokenPermissions(address token,uint256 amount)"))) + WordAddr(MStrVal(PermitToken(pp))) + UintWord(MIntVal(PermitAmount(pp))))
}
function WitRule(pp: Opt, K: seq<int> -> seq<int>): seq<int> {
  K(K(Ascii(U("Witness(address to,uint256 validAfter)"))) + WordAddr(MStrVal(WitnessTo(pp))) + UintWord(MIntVal(WitnessAfter(pp))))
}
function DetRule(pp: Opt, K: seq<int> -> seq<int>): seq<int> {
  K(K(Ascii(U("PermitDetails(address token,uint160 amount,uint48 expiration,uint48 nonce)"))) + WordAddr(MStrVal(SignedToken(pp)))
    + UintWord(MIntVal(DetailsAmount(pp))) + UintWord(MIntVal(DetailsExpiration(pp))) + UintWord(MIntVal(DetailsNonce(pp))))
}
function {:opaque} DomSepRule(pp: Opt, K: seq<int> -> seq<int>): seq<int> {
  K(K(Ascii(U("EIP712Domain(string name,uint256 chainId,address verifyingContract)"))) + K(Ascii(U("Permit2")))
    + UintWord(MIntVal(Chain(pp))) + WordAddr(MStrVal(Verifying(pp))))
}
function {:opaque} TypeRule(pp: Opt, K: seq<int> -> seq<int>): seq<int> {
  if IsX(pp) then K(Ascii(U("PermitWitnessTransferFrom(TokenPermissions permitted,address spender,uint256 nonce,uint256 deadline,Witness witness)TokenPermissions(address token,uint256 amount)Witness(address to,uint256 validAfter)")))
  else if IsTransfer(pp) then K(Ascii(U("PermitTransferFrom(TokenPermissions permitted,address spender,uint256 nonce,uint256 deadline)TokenPermissions(address token,uint256 amount)")))
  else K(Ascii(U("PermitSingle(PermitDetails details,address spender,uint256 sigDeadline)PermitDetails(address token,uint160 amount,uint48 expiration,uint48 nonce)")))
}
function {:opaque} StructRule(pp: Opt, K: seq<int> -> seq<int>): seq<int> {
  if IsX(pp) then
    K(TypeRule(pp, K) + TokPermRule(pp, K) + WordAddr(MStrVal(Spender(pp)))
      + UintWord(MIntVal(Nonce(pp))) + UintWord(MIntVal(Deadline(pp))) + WitRule(pp, K))
  else if IsTransfer(pp) then
    K(TypeRule(pp, K) + TokPermRule(pp, K) + WordAddr(MStrVal(Spender(pp)))
      + UintWord(MIntVal(Nonce(pp))) + UintWord(MIntVal(Deadline(pp))))
  else
    K(TypeRule(pp, K) + DetRule(pp, K) + WordAddr(MStrVal(Spender(pp))) + UintWord(MIntVal(SigDeadline(pp))))
}
function {:opaque} DigestRule(pp: Opt, K: seq<int> -> seq<int>): seq<int> {
  K([25, 1] + DomSepRule(pp, K) + StructRule(pp, K))
}
function MaybeS(m: MStr): O { if m.SS? then OStr(m.s) else ONull }
function MaybeI(m: MInt): O { if m.IS? then OInt(m.v) else ONull }
function MaybeB(m: MBool): O { if m.BS? then OBool(m.b) else ONull }
function StrArrO(s: seq<str>): O { OArr(seq(|s|, i requires 0 <= i < |s| => OStr(s[i]))) }
function MaybeNumStr(m: MInt): MStr { if m.IS? then SS(IntStr(m.v)) else SN }

function {:opaque} MessageO(pp: Opt, K: seq<int> -> seq<int>): O {
  if IsX(pp) then
    OObj([(U("permitted"), OObj([(U("token"), OStr(MStrVal(PermitToken(pp)))), (U("amount"), OStr(IntStr(MIntVal(PermitAmount(pp)))))]))
      , (U("spender"), OStr(MStrVal(Spender(pp))))
      , (U("nonce"), OStr(IntStr(MIntVal(Nonce(pp)))))
      , (U("deadline"), OStr(IntStr(MIntVal(Deadline(pp)))))
      , (U("witness"), OObj([(U("to"), OStr(MStrVal(WitnessTo(pp)))), (U("valid_after"), OStr(IntStr(MIntVal(WitnessAfter(pp)))))]))
      , (U("witness_type_string"), OStr(TypeWitnessText()))
      , (U("witness_hash"), OStr(Hex(WitnessHash(pp, K))))
      , (U("token_permissions_hash"), OStr(Hex(TokenPermissionsHash(pp, K))))])
  else if IsTransfer(pp) then
    OObj([(U("permitted"), OObj([(U("token"), OStr(MStrVal(PermitToken(pp)))), (U("amount"), OStr(IntStr(MIntVal(PermitAmount(pp)))))]))
      , (U("spender"), OStr(MStrVal(Spender(pp))))
      , (U("nonce"), OStr(IntStr(MIntVal(Nonce(pp)))))
      , (U("deadline"), OStr(IntStr(MIntVal(Deadline(pp)))))
      , (U("token_permissions_hash"), OStr(Hex(TokenPermissionsHash(pp, K))))])
  else
    OObj([(U("details"), OObj([(U("token"), OStr(MStrVal(DetailsToken(pp)))), (U("amount"), OStr(IntStr(MIntVal(DetailsAmount(pp))))),
        (U("expiration"), OStr(IntStr(MIntVal(DetailsExpiration(pp))))), (U("nonce"), OStr(IntStr(MIntVal(DetailsNonce(pp)))))]))
      , (U("spender"), OStr(MStrVal(Spender(pp))))
      , (U("sig_deadline"), OStr(IntStr(MIntVal(SigDeadline(pp)))))
      , (U("details_hash"), OStr(Hex(DetailsHash(pp, K))))])
}
function {:opaque} BindingO(pp: Opt): O {
  var nr := NetworkRes(pp);
  var ra := ReqAmount(pp);
  OObj([(U("requirement_declared"), OBool(RequirementDeclared(pp)))
    , (U("scheme"), MaybeS(ReqScheme(pp)))
    , (U("spender_is_x402_permit2_proxy"), MaybeB(SpenderIsProxy(pp)))
    , (U("witness_to_matches_pay_to"), MaybeB(WitnessMatches(pp)))
    , (U("token_matches_asset"), MaybeB(TokenMatches(pp)))
    , (U("chain_matches_network"), MaybeB(ChainMatches(pp)))
    , (U("network_comparison_note"), if nr.comparable then ONull else OStr(nr.why))
    , (U("amount_vs_requirement"), OStr(AmountRelation(pp)))
    , (U("signed_amount"), OStr(IntStr(MIntVal(SignedAmount(pp)))))
    , (U("requirement_amount"), MaybeS(MaybeNumStr(ra)))])
}
function {:opaque} WindowO(pp: Opt): O {
  var n := NowUnix(pp);
  OObj([(U("now_unix"), MaybeS(MaybeNumStr(n)))
    , (U("deadline"), OStr(IntStr(MIntVal(EffectiveDeadline(pp)))))
    , (U("deadline_status"), OStr(DeadlineStatus(pp)))
    , (U("valid_after"), if IsX(pp) then OStr(IntStr(MIntVal(WitnessAfter(pp)))) else ONull)
    , (U("valid_after_status"), OStr(ValidAfterStatus(pp)))])
}
function {:opaque} NonceFactsO(pp: Opt): O {
  if IsSingle(pp) then
    OObj([(U("nonce_space"), OStr(U("allowance_transfer_sequential")))
      , (U("sequential_nonce"), OStr(IntStr(MIntVal(DetailsNonce(pp)))))
      , (U("nonce_word_pos"), ONull)
      , (U("nonce_bit_pos"), ONull)
      , (U("nonce_already_used"), MaybeB(NonceUsed(pp)))
      , (U("space_note"), OStr(U("The allowance message shape uses a sequential per-owner-token-spender counter. It is a different space from the unordered bitmap the transfer shapes use, and the two are never conflated.")))])
  else
    OObj([(U("nonce_space"), OStr(U("signature_transfer_unordered_bitmap")))
      , (U("sequential_nonce"), ONull)
      , (U("nonce_word_pos"), OStr(IntStr(MIntVal(Nonce(pp)) / 256)))
      , (U("nonce_bit_pos"), OInt(MIntVal(Nonce(pp)) % 256))
      , (U("nonce_already_used"), MaybeB(NonceUsed(pp)))
      , (U("space_note"), OStr(U("The transfer message shapes use an unordered bitmap: the upper 248 bits index the word and the low 8 bits index the bit within it. It is a different space from the allowance shape's sequential counter, and the two are never conflated.")))])
}
function {:opaque} AllowanceO(pp: Opt): O {
  if !IsSingle(pp) then ONull else
  var ex := DetailsExpiration(pp);
  OObj([(U("expiration"), OStr(IntStr(MIntVal(ex))))
    , (U("expiration_is_zero"), OBool(ex.IS? && ex.v == 0))
    , (U("classification"), OStr(AllowanceClass(pp)))
    , (U("rule_note"), OStr(U("If the inputted expiration is 0, the stored expiration is set to block.timestamp, so the allowance only lasts the duration of the block.")))])
}
function {:opaque} Handoff591O(pp: Opt, K: seq<int> -> seq<int>): O {
  if !SigHandoffPresent(pp) then ONull else
  var sf := SigField(pp);
  OObj([(U("digest"), OStr(Hex(DigestVal(pp, K))))
    , (U("claimedFrom"), MaybeS(FromAddr(pp)))
    , (U("r"), OStr(MStrVal(sf.r)))
    , (U("s"), OStr(MStrVal(sf.s)))
    , (U("yParity"), OInt(MIntVal(sf.yParity)))])
}
function ExtAmountM(): MInt { IS(0) }
function {:opaque} SponsoredO(pp: Opt): O {
  var e := ExtObj(pp);
  if !e.Some? then ONull else
  var em := ParseUint256(Prop(e, U("amount")));
  var ed := ParseUint256(Prop(e, U("deadline")));
  OObj([(U("errors"), StrArrO(ExtErrors(pp)))
    , (U("spender_is_canonical_permit2"), MaybeB(ExtSpenderCanonical(pp)))
    , (U("owner_matches_from"), MaybeB(ExtOwnerMatches(pp)))
    , (U("amount_covers_permitted"), MaybeB(ExtAmountCovers(pp)))
    , (U("amount"), MaybeS(MaybeNumStr(em)))
    , (U("deadline"), MaybeS(MaybeNumStr(ed)))
    , (U("deadline_status"), OStr(ExtDeadlineStatus(pp)))
    , (U("extension_schema_version"), MaybeS(TStr(Prop(e, U("version")))))])
}
function {:opaque} Handoff612O(pp: Opt): O {
  var e := ExtObj(pp);
  if !e.Some? then ONull else
  var em := ParseUint256(Prop(e, U("amount")));
  var en := ParseUint256(Prop(e, U("nonce")));
  var ed := ParseUint256(Prop(e, U("deadline")));
  OObj([(U("name"), MaybeS(ExtTokenName(pp)))
    , (U("version"), MaybeS(ExtTokenVersion(pp)))
    , (U("chainId"), OStr(IntStr(MIntVal(Chain(pp)))))
    , (U("verifyingContract"), MaybeS(AddrNorm(Prop(e, U("asset")))))
    , (U("owner"), MaybeS(AddrNorm(Prop(e, U("from")))))
    , (U("spender"), MaybeS(AddrNorm(Prop(e, U("spender")))))
    , (U("value"), MaybeS(MaybeNumStr(em)))
    , (U("nonce"), MaybeS(MaybeNumStr(en)))
    , (U("deadline"), MaybeS(MaybeNumStr(ed)))
    , (U("signature"), MaybeS(TStr(Prop(e, U("signature")))))])
}
function {:opaque} ScopeNote(): str {
  U("Recomputes the Permit2 typed-data digest for a single-item x402 witness transfer, an unwitnessed signature transfer, or an allowance permit, from caller-supplied domain and message fields, and reports binding facts against a caller-supplied payment requirement. It proves nothing about who signed: signer recovery is the downstream recovery node's job and this kernel emits its input record instead. It reads no chain, so nonce spend state, stored allowance, contract code and the current block time are caller-declared inputs echoed back, and an absent input reports NOT_EVALUATED. Zero network calls. Never a facilitator, proxy or settlement relay.")
}
function CanonicalFlag(pp: Opt): MBool {
  var vc := Verifying(pp);
  if vc.SS? then BS(vc.s == U("0x000000000022d473030f116ddee9f6b43ac78ba3")) else BN
}
function DomainOf(pp: Opt): Domain {
  Domain(U("Permit2"), MaybeNumStr(Chain(pp)), Verifying(pp), CanonicalFlag(pp), 3)
}
function DomainTypeHash(K: seq<int> -> seq<int>): str {
  Hex(K(Ascii(TypeDomainText())))
}
function Compute(pp: Opt, K: seq<int> -> seq<int>): Out {
  var sf := SigField(pp);
  var dom := DomainOf(pp);
  if HasErrors(pp) then
    Result(Core(U("INDETERMINATE"), VariantRaw(pp), ErrorsList(pp), WarnNoncanon(pp) + sf.notes, ErrorsList(pp), dom,
      SN, SN, DomainTypeHash(K), SN, SN, SN, ONull, ONull, ONull, ONull, ONull, sf, ONull, ONull, ONull, ScopeNote()))
  else
    var ts := if IsX(pp) then TypeWitnessTransferText() else if IsTransfer(pp) then TypeTransferText() else TypeSingleText();
    Result(Core(U("DIGEST_RECOMPUTED"), VariantRaw(pp), [], SuccessWarnings(pp), [], dom,
      SS(ts), SS(Hex(TypeHashVal(pp, K))), DomainTypeHash(K), SS(Hex(DomainSeparatorVal(pp, K))), SS(Hex(StructHashVal(pp, K))), SS(Hex(DigestVal(pp, K))),
      MessageO(pp, K), BindingO(pp), WindowO(pp), NonceFactsO(pp), AllowanceO(pp), sf, Handoff591O(pp, K), SponsoredO(pp), Handoff612O(pp), ScopeNote()))
}

function ErrVariantRule(pp: Opt): seq<str> {
  var v := VariantRaw(pp);
  if v.SN? then [U("variant is required and must be one of x402_witness_transfer, permit_transfer_from, permit_single (never inferred from the other fields)")]
  else if VariantIs(v.s) then []
  else if BatchIs(v.s) then [U("variant \"") + v.s + U("\" is a batch message shape and is refused in this version: a batch hashes an array of items and this kernel encodes single items only")]
  else [U("variant \"") + v.s + U("\" is not recognised and is refused rather than approximated; supported: x402_witness_transfer, permit_transfer_from, permit_single")]
}

function ErrDomainRule(pp: Opt): seq<str> {
  (if Chain(pp).IN? then [U("chainId is required and must be a non-negative uint256 (domain field, never defaulted)")] else [])
  + (if Verifying(pp).SN? then [U("verifyingContract is required and must be a 20-byte hex address (domain field, never defaulted: a guessed value defeats domain separation)")] else [])
  + (if VersionSupplied(pp) then [U("a version field was supplied for the domain, and this domain has exactly three fields (name, chainId, verifyingContract). Hashing a four-field domain produces a different separator and therefore a different digest, so the field is refused rather than dropped")] else [])
}

function ErrTransferRule(pp: Opt): seq<str> {
  (if PermitToken(pp).SN? then [U("permitted.token is required and must be a 20-byte hex address")] else [])
  + (if PermitAmount(pp).IN? then [U("permitted.amount is required and must be a non-negative uint256")] else [])
  + (if Spender(pp).SN? then [U("spender is required and must be a 20-byte hex address")] else [])
  + (if Nonce(pp).IN? then [U("nonce is required and must be a non-negative uint256")] else [])
  + (if Deadline(pp).IN? then [U("deadline is required and must be a non-negative uint256 (unix seconds)")] else [])
  + (if IsX(pp) then
      (if WitnessTo(pp).SN? then [U("witness.to is required and must be a 20-byte hex address (it is the destination the witness binds)")] else [])
      + (if WitnessAfter(pp).IN? then [U("witness.validAfter is required and must be a non-negative uint256 (unix seconds)")] else [])
    else [])
}

function ErrSingleRule(pp: Opt): seq<str> {
  (if DetailsToken(pp).SN? then [U("details.token is required and must be a 20-byte hex address")] else [])
  + (if DetailsAmount(pp).IN? then [U("details.amount is required and must be a non-negative integer")]
     else if DetailsAmount(pp).v > Pow2Pos(160) - 1 then [U("details.amount exceeds the 160-bit width this message shape encodes")] else [])
  + (if DetailsExpiration(pp).IN? then [U("details.expiration is required and must be a non-negative integer")]
     else if DetailsExpiration(pp).v > Pow2Pos(48) - 1 then [U("details.expiration exceeds the 48-bit width this message shape encodes")] else [])
  + (if DetailsNonce(pp).IN? then [U("details.nonce is required and must be a non-negative integer")]
     else if DetailsNonce(pp).v > Pow2Pos(48) - 1 then [U("details.nonce exceeds the 48-bit width this message shape encodes")] else [])
  + (if Spender(pp).SN? then [U("spender is required and must be a 20-byte hex address")] else [])
  + (if SigDeadline(pp).IN? then [U("sigDeadline is required and must be a non-negative uint256 (unix seconds)")] else [])
}

function {:opaque} ErrorsRule(pp: Opt): seq<str> {
  ErrVariantRule(pp) + ErrDomainRule(pp)
  + (if IsTransferLike(pp) then ErrTransferRule(pp) else if IsSingle(pp) then ErrSingleRule(pp) else [])
}

function HasErrorsRule(pp: Opt): bool { |ErrorsRule(pp)| > 0 }

function {:opaque} SigSpecOf(v: Opt): SigForm {
  var t := TStr(v);
  if t.SN? then SigNone() else
  var body := StripHexPrefix(t.s);
  if !AllHex(body) || |body| % 2 != 0 then
    SigForm(true, SS(U("other-non-ecdsa")), IN, BN, SN, BN, false, BS(false), SN, SN, IN,
      [U("signature is not an even-length hex string, so no signature form can be read from it")])
  else if |body| >= 64 && LowerAscii(body[|body| - 64..]) == Rep(U("6492"), 16) then
    SigForm(true, SS(U("erc6492-wrapped")), IS(|body| / 2), BN, SN, BN, true, BS(false), SN, SN, IN,
      [U("signature carries the counterfactual-deployment wrapper marker, so it wraps a contract-wallet signature and elliptic-curve recovery does not apply to these bytes")])
  else if |body| == 130 then
    var rHex := LowerAscii(body[..64]);
    var sBig := HexToInt(body[64..128]);
    var vv := HexToInt(body[128..130]);
    var vForm := if vv == 0 || vv == 1 then SS(U("raw_y_parity")) else if vv == 27 || vv == 28 then SS(U("legacy_27_28")) else SS(U("unrecognised"));
    var vOn := if vv == 27 || vv == 28 then BS(true) else if vv == 0 || vv == 1 then BS(false) else BS(false);
    var yp := if vv == 0 then IS(0) else if vv == 1 then IS(1) else if vv == 27 then IS(0) else if vv == 28 then IS(1) else IN;
    var high := sBig > HalfOrder();
    var vNote := if vv == 0 || vv == 1 then [U("the 65-byte form carries a raw y-parity byte of ") + IntStr(vv) + U(" where the on-chain recovery precompile expects 27 or 28, so an unmodified submission of these bytes recovers nothing")]
      else if vv == 27 || vv == 28 then [] else [U("the final byte of the 65-byte form is ") + IntStr(vv) + U(", which is neither a raw y-parity bit nor the 27/28 the on-chain recovery precompile expects")];
    var sNote := if high then [U("s sits above half the curve order. The Permit2 signature-verification library masks only the compact form's parity bit and applies no low-s rule, so it accepts this; other token implementations reject it outright, which is why the fact travels with the digest")] else [];
    SigForm(true, SS(U("65")), IS(65), BS(high), vForm, vOn, false, BS(vv == 0 || vv == 1 || vv == 27 || vv == 28),
      SS(U("0x") + rHex), SS(U("0x") + ZeroPadLeft(HexOfInt(sBig), 64)), yp, vNote + sNote)
  else if |body| == 128 then
    var rHex := LowerAscii(body[..64]);
    var vs := HexToInt(body[64..128]);
    var top := if vs >= Pow2Pos(255) then 1 else 0;
    var sBig := if top == 1 then vs - Pow2Pos(255) else vs;
    var high := sBig > HalfOrder();
    var sNote := if high then [U("s sits above half the curve order. The Permit2 signature-verification library masks only the compact form's parity bit and applies no low-s rule, so it accepts this; other token implementations reject it outright, which is why the fact travels with the digest")] else [];
    SigForm(true, SS(U("64-eip2098")), IS(64), BS(high), SS(U("compact_packed_y_parity")), BS(true), false, BS(true),
      SS(U("0x") + rHex), SS(U("0x") + ZeroPadLeft(HexOfInt(sBig), 64)), IS(top),
      [U("compact 64-byte form: the y-parity bit was unpacked from the high bit of the second word and the s value was masked back out")] + sNote)
  else
    SigForm(true, SS(U("other-non-ecdsa")), IS(|body| / 2), BN, SN, BN, false, BS(false), SN, SN, IN,
      [U("signature is ") + IntStr((|body| / 2) as int) + U(" bytes, which is neither the 65-byte nor the 64-byte elliptic-curve form, so recovery does not apply and a contract-wallet verification path would be the one to read these bytes")])
}

function {:opaque} WarnNoncanonRule(pp: Opt): seq<str> {
  var vc := Verifying(pp);
  if vc.SS? && vc.s != U("0x000000000022d473030f116ddee9f6b43ac78ba3") then [U("verifyingContract is not the canonical Permit2 deployment, so this digest belongs to some other deployment of the same message shape")] else []
}

function ExtSpenderCanonicalRule(pp: Opt): MBool {
  var e := ExtObj(pp);
  if !e.Some? then BN else
  var es := AddrNorm(Prop(e, U("spender")));
  if es.SN? then BN else BS(es.s == U("0x000000000022d473030f116ddee9f6b43ac78ba3"))
}

function ExtOwnerMatchesRule(pp: Opt): MBool {
  var e := ExtObj(pp);
  if !e.Some? then BN else
  var ef := AddrNorm(Prop(e, U("from"))); var fr := FromAddr(pp);
  if ef.SN? || fr.SN? then BN else BS(ef.s == fr.s)
}

function ExtAmountCoversRule(pp: Opt): MBool {
  var e := ExtObj(pp);
  if !e.Some? then BN else
  var em := ParseUint256(Prop(e, U("amount"))); var sa := SignedAmount(pp);
  if em.IN? || sa.IN? then BN else BS(em.v >= sa.v)
}

function ExtDeadlineStatusRule(pp: Opt): str {
  var e := ExtObj(pp);
  if !e.Some? then U("NOT_EVALUATED") else
  var ed := ParseUint256(Prop(e, U("deadline"))); var now := NowUnix(pp);
  if ed.IS? && now.IS? then (if now.v <= ed.v then U("WITHIN") else U("EXPIRED")) else U("NOT_EVALUATED")
}

function ExtTokenNameRule(pp: Opt): MStr {
  var ex := ObjProp(Requirement(pp), U("extra"));
  if ex.Some? then TStr(Prop(ex, U("name"))) else SN
}

function ExtTokenVersionRule(pp: Opt): MStr {
  var ex := ObjProp(Requirement(pp), U("extra"));
  if ex.Some? then TStr(Prop(ex, U("version"))) else SN
}

function {:opaque} SponsoredWarningsRule(pp: Opt): seq<str> {
  var e := ExtObj(pp);
  if !e.Some? then [] else
  (if ExtSpenderCanonicalRule(pp).BS? && !ExtSpenderCanonicalRule(pp).b then [U("the sponsored approval names a spender other than the canonical Permit2 deployment, so it would not put the transfer contract in funds")] else [])
  + (if ExtOwnerMatchesRule(pp).BS? && !ExtOwnerMatchesRule(pp).b then [U("the sponsored approval owner is not the payer claimed for the transfer message")] else [])
  + (if ExtAmountCoversRule(pp).BS? && !ExtAmountCoversRule(pp).b then [U("the sponsored approval amount is below the amount the transfer message signs for")] else [])
  + (if ExtDeadlineStatusRule(pp) == U("EXPIRED") then [U("the declared current time is past the sponsored approval deadline")] else [])
  + (if ExtTokenNameRule(pp).SN? || ExtTokenVersionRule(pp).SN? then [U("the token typed-data domain name or version was not declared in the requirement extra block, so the sponsored-approval handoff record carries nulls for them rather than an assumed value. The extension payload's own version field is a schema version and is never used here")] else [])
}

function {:opaque} SuccessWarnings1Rule(pp: Opt): seq<str> {
  var nr := NetworkResRule(pp);
  WarnNoncanonRule(pp) + SigSpecFieldRule(pp).notes
  + (if IsX(pp) && SpenderIsProxyRule(pp).BS? && !SpenderIsProxyRule(pp).b then [U("the signed spender is not the pinned x402 exact proxy, so the destination binding this witness pattern relies on would be enforced by some other contract")] else [])
  + (if IsX(pp) && ReqPayTo(pp).SS? && WitnessMatchesRule(pp).BS? && !WitnessMatchesRule(pp).b then [U("the destination bound into the witness is not the payTo address of the declared requirement")] else [])
  + (if ReqAsset(pp).SS? && TokenMatchesRule(pp).BS? && !TokenMatchesRule(pp).b then [U("the token in the signed message is not the asset of the declared requirement")] else [])
  + (if nr.comparable && ChainMatchesRule(pp).BS? && !ChainMatchesRule(pp).b then [U("the signed chain id does not match the chain the declared requirement names, and a wallet asked to sign for a chain other than the active one should refuse")] else [])
}
function {:opaque} SuccessWarnings2Rule(pp: Opt): seq<str> {
  var rel := AmountRelationRule(pp);
  var now := NowUnix(pp);
  (if ReqAmount(pp).IS? && ReqScheme(pp).SS? && (rel == U("NOT_EQUAL") || rel == U("EXCEEDS_CEILING")) then
      [U("under the \"") + ReqScheme(pp).s + U("\" scheme the requirement amount ") + IntStr(ReqAmount(pp).v) + U(" does not hold against the signed amount ") + IntStr(MIntVal(SignedAmount(pp)))]
     else if RequirementDeclared(pp) && ReqAmount(pp).IS? && ReqScheme(pp).SN? then
      [U("the requirement declares no recognised scheme, so the amount comparison has no rule to apply and is reported as not evaluated")]
     else [])
  + (if now.IS? && DeadlineStatusRule(pp) == U("EXPIRED") then [U("the declared current time is past the signed deadline")] else [])
  + (if IsX(pp) && now.IS? && ValidAfterStatusRule(pp) == U("NOT_YET_VALID") then [U("the declared current time is earlier than the witness validAfter, and the proxy rejects a settlement attempted before that point")] else [])
}
function {:opaque} SuccessWarnings3Rule(pp: Opt): seq<str> {
  var ex := DetailsExpiration(pp);
  (if NonceUsedRule(pp).BS? && NonceUsedRule(pp).b then [U("the caller declares this nonce already spent against its own record, and this kernel reads no chain to confirm or contradict that")] else [])
  + (if IsSingle(pp) && ex.IS? && ex.v == 0 then [U("an expiration of zero does not mean the allowance never expires: the stored expiration is set to the block timestamp, so the allowance lasts only the duration of that block")] else [])
  + (if SigHandoffPresentRule(pp) && FromAddr(pp).SN? then [U("no claimed signer was supplied, so the handoff record carries a null claimedFrom and the receiving node will report that rather than a binding")] else [])
  + SponsoredWarningsRule(pp)
}
function {:opaque} SuccessWarningsRule(pp: Opt): seq<str> {
  SuccessWarnings1Rule(pp) + SuccessWarnings2Rule(pp) + SuccessWarnings3Rule(pp)
}

function SigSpecFieldRule(pp: Opt): SigForm { SigSpecOf(Prop(Params(pp), U("signature"))) }
function {:opaque} WarningsRule(pp: Opt): seq<str> { if HasErrorsRule(pp) then WarnNoncanonRule(pp) + SigSpecFieldRule(pp).notes else SuccessWarningsRule(pp) }

function {:opaque} AmountRelationRule(pp: Opt): str {
  var ra := ReqAmount(pp);
  var sc := ReqScheme(pp);
  var sa := SignedAmount(pp);
  if ra.IS? && sc.SS? then
    if sc.s == U("exact") then (if sa.IS? && sa.v == ra.v then U("EQUAL") else U("NOT_EQUAL"))
    else if sa.IS? && sa.v == ra.v then U("EQUAL_TO_CEILING")
    else if sa.IS? && ra.v < sa.v then U("WITHIN_CEILING")
    else U("EXCEEDS_CEILING")
  else U("NOT_EVALUATED")
}

function {:opaque} SpenderIsProxyRule(pp: Opt): MBool {
  var s := Spender(pp);
  if s.SS? then BS(s.s == U("0x402085c248eea27d92e8b30b2c58ed07f9e20001")) else BN
}

function {:opaque} WitnessMatchesRule(pp: Opt): MBool {
  if !IsX(pp) then BN
  else
    var pt := ReqPayTo(pp);
    if pt.SN? then BN else BS(WitnessTo(pp).SS? && WitnessTo(pp).s == pt.s)
}

function {:opaque} TokenMatchesRule(pp: Opt): MBool {
  var a := ReqAsset(pp);
  if a.SN? then BN else BS(SignedToken(pp).SS? && SignedToken(pp).s == a.s)
}

function {:opaque} ChainMatchesRule(pp: Opt): MBool {
  var n := NetworkResRule(pp);
  if n.comparable && Chain(pp).IS? && n.cid.IS? then BS(Chain(pp).v == n.cid.v) else BN
}

function {:opaque} NetworkResRule(pp: Opt): NetRes {
  if RequirementDeclared(pp) then NetworkOf(Prop(Requirement(pp), U("network")))
  else NetRes(IN, false, U("no payment requirement was supplied"))
}

function {:opaque} DeadlineStatusRule(pp: Opt): str {
  var n := NowUnix(pp);
  if n.IN? then U("NOT_EVALUATED") else if n.v <= MIntVal(EffectiveDeadline(pp)) then U("WITHIN") else U("EXPIRED")
}

function {:opaque} ValidAfterStatusRule(pp: Opt): str {
  var n := NowUnix(pp);
  if !IsX(pp) || n.IN? then U("NOT_EVALUATED")
  else if n.v >= MIntVal(WitnessAfter(pp)) then U("ACTIVE") else U("NOT_YET_VALID")
}

function AllowanceClassRule(pp: Opt): str {
  var ex := DetailsExpiration(pp);
  if ex.IS? && ex.v == 0 then U("CURRENT_BLOCK_ONLY")
  else if NowUnix(pp).IN? then U("NOT_EVALUATED")
  else if nowval(pp) <= MIntVal(ex) then U("WITHIN") else U("EXPIRED")
}

function {:opaque} NonceUsedRule(pp: Opt): MBool { TriBool(Prop(Params(pp), U("nonce_already_used"))) }

function {:opaque} SigHandoffPresentRule(pp: Opt): bool {
  var s := SigSpecFieldRule(pp);
  s.ecdsa.BS? && s.ecdsa.b && s.r.SS? && s.s.SS? && s.yParity.IS?
}

function ExtErrorsRule(pp: Opt): seq<str> {
  var e := ExtObj(pp);
  if !e.Some? then []
  else
    var ef := AddrNorm(Prop(e, U("from"))); var ea := AddrNorm(Prop(e, U("asset"))); var es := AddrNorm(Prop(e, U("spender")));
    var em := ParseUint256(Prop(e, U("amount"))); var en := ParseUint256(Prop(e, U("nonce"))); var ed := ParseUint256(Prop(e, U("deadline")));
    var sg := TStr(Prop(e, U("signature"))); var vr := TStr(Prop(e, U("version")));
    (if ef.SN? then [U("eip2612GasSponsoring.from must be a 20-byte hex address")] else [])
    + (if ea.SN? then [U("eip2612GasSponsoring.asset must be a 20-byte hex address")] else [])
    + (if es.SN? then [U("eip2612GasSponsoring.spender must be a 20-byte hex address")] else [])
    + (if em.IN? then [U("eip2612GasSponsoring.amount must be a non-negative uint256")] else [])
    + (if en.IN? then [U("eip2612GasSponsoring.nonce must be a non-negative uint256")] else [])
    + (if ed.IN? then [U("eip2612GasSponsoring.deadline must be a non-negative uint256")] else [])
    + (if sg.SN? then [U("eip2612GasSponsoring.signature must be supplied")] else [])
    + (if vr.SN? then [U("eip2612GasSponsoring.version must be supplied")] else [])
    + (if sg.SS? && !(SigSpecOf(Some(JStr(sg.s))).lenClass.SS? && SigSpecOf(Some(JStr(sg.s))).lenClass.s == U("65")) then [U("eip2612GasSponsoring.signature must be the 65-byte concatenated form")] else [])
}

function {:opaque} BeyondSafeRule(t: str): bool {
  var neg := |t| > 0 && t[0] == 45;
  var st := if neg then 1 else 0;
  var ie := ScanDigits(t, st);
  if ie == st then false else
  var dot := ie < |t| && t[ie] == 46;
  var fs := if dot then ie + 1 else ie;
  var fe := ScanDigits(t, fs);
  var e := ParseExpPart(t, fe);
  if !e.ok then false else
  var dg := t[st..ie] + t[fs..fe];
  var fz := FirstNonZero(dg, 0);
  if fz >= |dg| then false else
  var eff := (ie - st) as int + e.val - (fz as int);
  if eff > 16 then true
  else if eff < 16 then false
  else
    var pre := Take16(dg, fz, 0, 0);
    if pre > 9007199254740991 then true
    else if pre < 9007199254740991 then false
    else HasNonZeroFrom(dg, fz + 16)
}

function IsBigJNumRule(v: Opt): bool {
  v.Some? && v.v.JNum? && BeyondSafeRule(v.v.t)
}

function {:opaque} MessageRule(pp: Opt, K: seq<int> -> seq<int>): O {
  if IsX(pp) then
    OObj([(U("permitted"), OObj([(U("token"), OStr(MStrVal(PermitToken(pp)))), (U("amount"), OStr(IntStr(MIntVal(PermitAmount(pp)))))]))
      , (U("spender"), OStr(MStrVal(Spender(pp))))
      , (U("nonce"), OStr(IntStr(MIntVal(Nonce(pp)))))
      , (U("deadline"), OStr(IntStr(MIntVal(Deadline(pp)))))
      , (U("witness"), OObj([(U("to"), OStr(MStrVal(WitnessTo(pp)))), (U("valid_after"), OStr(IntStr(MIntVal(WitnessAfter(pp)))))]))
      , (U("witness_type_string"), OStr(TypeWitnessText()))
      , (U("witness_hash"), OStr(Hex(WitRule(pp, K))))
      , (U("token_permissions_hash"), OStr(Hex(TokPermRule(pp, K))))])
  else if IsTransfer(pp) then
    OObj([(U("permitted"), OObj([(U("token"), OStr(MStrVal(PermitToken(pp)))), (U("amount"), OStr(IntStr(MIntVal(PermitAmount(pp)))))]))
      , (U("spender"), OStr(MStrVal(Spender(pp))))
      , (U("nonce"), OStr(IntStr(MIntVal(Nonce(pp)))))
      , (U("deadline"), OStr(IntStr(MIntVal(Deadline(pp)))))
      , (U("token_permissions_hash"), OStr(Hex(TokPermRule(pp, K))))])
  else
    OObj([(U("details"), OObj([(U("token"), OStr(MStrVal(DetailsToken(pp)))), (U("amount"), OStr(IntStr(MIntVal(DetailsAmount(pp))))),
        (U("expiration"), OStr(IntStr(MIntVal(DetailsExpiration(pp))))), (U("nonce"), OStr(IntStr(MIntVal(DetailsNonce(pp)))))]))
      , (U("spender"), OStr(MStrVal(Spender(pp))))
      , (U("sig_deadline"), OStr(IntStr(MIntVal(SigDeadline(pp)))))
      , (U("details_hash"), OStr(Hex(DetRule(pp, K))))])
}

function {:opaque} BindingRule(pp: Opt): O {
  var nr := NetworkResRule(pp);
  var ra := ReqAmount(pp);
  OObj([(U("requirement_declared"), OBool(RequirementDeclared(pp)))
    , (U("scheme"), MaybeS(ReqScheme(pp)))
    , (U("spender_is_x402_permit2_proxy"), MaybeB(SpenderIsProxyRule(pp)))
    , (U("witness_to_matches_pay_to"), MaybeB(WitnessMatchesRule(pp)))
    , (U("token_matches_asset"), MaybeB(TokenMatchesRule(pp)))
    , (U("chain_matches_network"), MaybeB(ChainMatchesRule(pp)))
    , (U("network_comparison_note"), if nr.comparable then ONull else OStr(nr.why))
    , (U("amount_vs_requirement"), OStr(AmountRelationRule(pp)))
    , (U("signed_amount"), OStr(IntStr(MIntVal(SignedAmount(pp)))))
    , (U("requirement_amount"), MaybeS(MaybeNumStr(ra)))])
}

function {:opaque} WindowRule(pp: Opt): O {
  var n := NowUnix(pp);
  OObj([(U("now_unix"), MaybeS(MaybeNumStr(n)))
    , (U("deadline"), OStr(IntStr(MIntVal(EffectiveDeadline(pp)))))
    , (U("deadline_status"), OStr(DeadlineStatusRule(pp)))
    , (U("valid_after"), if IsX(pp) then OStr(IntStr(MIntVal(WitnessAfter(pp)))) else ONull)
    , (U("valid_after_status"), OStr(ValidAfterStatusRule(pp)))])
}

function {:opaque} NonceFactsRule(pp: Opt): O {
  if IsSingle(pp) then
    OObj([(U("nonce_space"), OStr(U("allowance_transfer_sequential")))
      , (U("sequential_nonce"), OStr(IntStr(MIntVal(DetailsNonce(pp)))))
      , (U("nonce_word_pos"), ONull)
      , (U("nonce_bit_pos"), ONull)
      , (U("nonce_already_used"), MaybeB(NonceUsedRule(pp)))
      , (U("space_note"), OStr(U("The allowance message shape uses a sequential per-owner-token-spender counter. It is a different space from the unordered bitmap the transfer shapes use, and the two are never conflated.")))])
  else
    OObj([(U("nonce_space"), OStr(U("signature_transfer_unordered_bitmap")))
      , (U("sequential_nonce"), ONull)
      , (U("nonce_word_pos"), OStr(IntStr(MIntVal(Nonce(pp)) / 256)))
      , (U("nonce_bit_pos"), OInt(MIntVal(Nonce(pp)) % 256))
      , (U("nonce_already_used"), MaybeB(NonceUsedRule(pp)))
      , (U("space_note"), OStr(U("The transfer message shapes use an unordered bitmap: the upper 248 bits index the word and the low 8 bits index the bit within it. It is a different space from the allowance shape's sequential counter, and the two are never conflated.")))])
}

function {:opaque} AllowanceRule(pp: Opt): O {
  if !IsSingle(pp) then ONull else
  var ex := DetailsExpiration(pp);
  OObj([(U("expiration"), OStr(IntStr(MIntVal(ex))))
    , (U("expiration_is_zero"), OBool(ex.IS? && ex.v == 0))
    , (U("classification"), OStr(AllowanceClassRule(pp)))
    , (U("rule_note"), OStr(U("If the inputted expiration is 0, the stored expiration is set to block.timestamp, so the allowance only lasts the duration of the block.")))])
}

function {:opaque} Handoff591Rule(pp: Opt, K: seq<int> -> seq<int>): O {
  if !SigHandoffPresentRule(pp) then ONull else
  var sf := SigSpecFieldRule(pp);
  OObj([(U("digest"), OStr(Hex(DigestRule(pp, K))))
    , (U("claimedFrom"), MaybeS(FromAddr(pp)))
    , (U("r"), OStr(MStrVal(sf.r)))
    , (U("s"), OStr(MStrVal(sf.s)))
    , (U("yParity"), OInt(MIntVal(sf.yParity)))])
}

function {:opaque} SponsoredRule(pp: Opt): O {
  var e := ExtObj(pp);
  if !e.Some? then ONull else
  var em := ParseUint256(Prop(e, U("amount")));
  var ed := ParseUint256(Prop(e, U("deadline")));
  OObj([(U("errors"), StrArrO(ExtErrorsRule(pp)))
    , (U("spender_is_canonical_permit2"), MaybeB(ExtSpenderCanonicalRule(pp)))
    , (U("owner_matches_from"), MaybeB(ExtOwnerMatchesRule(pp)))
    , (U("amount_covers_permitted"), MaybeB(ExtAmountCoversRule(pp)))
    , (U("amount"), MaybeS(MaybeNumStr(em)))
    , (U("deadline"), MaybeS(MaybeNumStr(ed)))
    , (U("deadline_status"), OStr(ExtDeadlineStatusRule(pp)))
    , (U("extension_schema_version"), MaybeS(TStr(Prop(e, U("version")))))])
}

function {:opaque} Handoff612Rule(pp: Opt): O {
  var e := ExtObj(pp);
  if !e.Some? then ONull else
  var em := ParseUint256(Prop(e, U("amount")));
  var en := ParseUint256(Prop(e, U("nonce")));
  var ed := ParseUint256(Prop(e, U("deadline")));
  OObj([(U("name"), MaybeS(ExtTokenNameRule(pp)))
    , (U("version"), MaybeS(ExtTokenVersionRule(pp)))
    , (U("chainId"), OStr(IntStr(MIntVal(Chain(pp)))))
    , (U("verifyingContract"), MaybeS(AddrNorm(Prop(e, U("asset")))))
    , (U("owner"), MaybeS(AddrNorm(Prop(e, U("from")))))
    , (U("spender"), MaybeS(AddrNorm(Prop(e, U("spender")))))
    , (U("value"), MaybeS(MaybeNumStr(em)))
    , (U("nonce"), MaybeS(MaybeNumStr(en)))
    , (U("deadline"), MaybeS(MaybeNumStr(ed)))
    , (U("signature"), MaybeS(TStr(Prop(e, U("signature")))))])
}

function {:opaque} ScopeNoteRule(): str {
  U("Recomputes the Permit2 typed-data digest for a single-item x402 witness transfer, an unwitnessed signature transfer, or an allowance permit, from caller-supplied domain and message fields, and reports binding facts against a caller-supplied payment requirement. It proves nothing about who signed: signer recovery is the downstream recovery node's job and this kernel emits its input record instead. It reads no chain, so nonce spend state, stored allowance, contract code and the current block time are caller-declared inputs echoed back, and an absent input reports NOT_EVALUATED. Zero network calls. Never a facilitator, proxy or settlement relay.")
}

function OutsideRule(pp: Opt): bool {
  var p := Params(pp); var e := ExtObj(pp); var r := Requirement(pp);
  IsBigJNumRule(Prop(p, U("chainId"))) || IsBigJNumRule(Prop(p, U("now_unix")))
  || (if IsTransferLike(pp) then
        IsBigJNumRule(Prop(ObjProp(p, U("permitted")), U("amount"))) || IsBigJNumRule(Prop(p, U("nonce"))) || IsBigJNumRule(Prop(p, U("deadline")))
        || (if IsX(pp) then IsBigJNumRule(Prop(ObjProp(p, U("witness")), U("validAfter"))) else false)
      else if IsSingle(pp) then
        IsBigJNumRule(Prop(ObjProp(p, U("details")), U("amount"))) || IsBigJNumRule(Prop(ObjProp(p, U("details")), U("expiration")))
        || IsBigJNumRule(Prop(ObjProp(p, U("details")), U("nonce"))) || IsBigJNumRule(Prop(p, U("sigDeadline")))
      else false)
  || IsBigJNumRule(Prop(r, U("amount")))
  || (if e.Some? then IsBigJNumRule(Prop(e, U("amount"))) || IsBigJNumRule(Prop(e, U("nonce"))) || IsBigJNumRule(Prop(e, U("deadline"))) else false)
}

lemma LemmaErrorsEquiv(pp: Opt)
  ensures ErrorsList(pp) == ErrorsRule(pp)
  ensures HasErrors(pp) == HasErrorsRule(pp)
{
  reveal ErrorsList, ErrorsRule;
}

lemma LemmaSigEquiv(v: Opt)
  ensures SigOf(v) == SigSpecOf(v)
{
  reveal SigOf, SigSpecOf;
}

lemma LemmaExtErrorsEquiv(pp: Opt)
  ensures ExtErrors(pp) == ExtErrorsRule(pp)
{
  var e := ExtObj(pp);
  if e.Some? {
    var sg := TStr(Prop(e, U("signature")));
    if sg.SS? {
      LemmaSigEquiv(Some(JStr(sg.s)));
    }
  }
}

lemma LemmaWarningPartsEquiv(pp: Opt)
  ensures WarnNoncanon(pp) == WarnNoncanonRule(pp)
  ensures SpenderIsProxy(pp) == SpenderIsProxyRule(pp)
  ensures WitnessMatches(pp) == WitnessMatchesRule(pp)
  ensures TokenMatches(pp) == TokenMatchesRule(pp)
  ensures NetworkRes(pp) == NetworkResRule(pp)
  ensures ChainMatches(pp) == ChainMatchesRule(pp)
  ensures AmountRelation(pp) == AmountRelationRule(pp)
  ensures DeadlineStatus(pp) == DeadlineStatusRule(pp)
  ensures ValidAfterStatus(pp) == ValidAfterStatusRule(pp)
  ensures NonceUsed(pp) == NonceUsedRule(pp)
  ensures SigHandoffPresent(pp) == SigHandoffPresentRule(pp)
{
  LemmaSigEquiv(Prop(Params(pp), U("signature")));
  reveal WarnNoncanon, WarnNoncanonRule, SpenderIsProxy, SpenderIsProxyRule,
         WitnessMatches, WitnessMatchesRule, TokenMatches, TokenMatchesRule,
         NetworkRes, NetworkResRule, ChainMatches, ChainMatchesRule,
         AmountRelation, AmountRelationRule, DeadlineStatus, DeadlineStatusRule,
         ValidAfterStatus, ValidAfterStatusRule, NonceUsed, NonceUsedRule,
         SigHandoffPresent, SigHandoffPresentRule;
}

lemma LemmaSponsoredWarningsEquiv(pp: Opt)
  ensures SponsoredWarnings(pp) == SponsoredWarningsRule(pp)
{
  reveal SponsoredWarnings, SponsoredWarningsRule;
}

lemma LemmaSW1Equiv(pp: Opt)
  ensures SuccessWarnings1(pp) == SuccessWarnings1Rule(pp)
{
  LemmaSigEquiv(Prop(Params(pp), U("signature")));
  LemmaWarningPartsEquiv(pp);
  reveal SuccessWarnings1, SuccessWarnings1Rule;
}

lemma LemmaSW2Equiv(pp: Opt)
  ensures SuccessWarnings2(pp) == SuccessWarnings2Rule(pp)
{
  LemmaWarningPartsEquiv(pp);
  reveal SuccessWarnings2, SuccessWarnings2Rule;
}

lemma LemmaSW3Equiv(pp: Opt)
  ensures SuccessWarnings3(pp) == SuccessWarnings3Rule(pp)
{
  LemmaWarningPartsEquiv(pp);
  LemmaSponsoredWarningsEquiv(pp);
  reveal SuccessWarnings3, SuccessWarnings3Rule;
}

lemma LemmaWarningsEquiv(pp: Opt)
  ensures HasErrors(pp) ==> WarnNoncanon(pp) + SigField(pp).notes == WarningsRule(pp)
  ensures !HasErrors(pp) ==> SuccessWarnings(pp) == WarningsRule(pp)
{
  LemmaErrorsEquiv(pp);
  LemmaSigEquiv(Prop(Params(pp), U("signature")));
  LemmaWarningPartsEquiv(pp);
  LemmaSW1Equiv(pp);
  LemmaSW2Equiv(pp);
  LemmaSW3Equiv(pp);
  reveal WarningsRule, SuccessWarnings, SuccessWarningsRule;
}

lemma LemmaDigestsEquiv(pp: Opt, K: seq<int> -> seq<int>)
  ensures TokenPermissionsHash(pp, K) == TokPermRule(pp, K)
  ensures WitnessHash(pp, K) == WitRule(pp, K)
  ensures DetailsHash(pp, K) == DetRule(pp, K)
  ensures DomainSeparatorVal(pp, K) == DomSepRule(pp, K)
  ensures TypeHashVal(pp, K) == TypeRule(pp, K)
  ensures StructHashVal(pp, K) == StructRule(pp, K)
  ensures DigestVal(pp, K) == DigestRule(pp, K)
{
  reveal DomainSeparatorVal, DomSepRule, TypeHashVal, TypeRule, StructHashVal, StructRule, DigestVal, DigestRule;
}

lemma LemmaMessageEquiv(pp: Opt, K: seq<int> -> seq<int>)
  ensures MessageO(pp, K) == MessageRule(pp, K)
{
  LemmaDigestsEquiv(pp, K);
  reveal MessageO, MessageRule;
}

lemma LemmaBindingWindowEquiv(pp: Opt)
  ensures BindingO(pp) == BindingRule(pp)
  ensures WindowO(pp) == WindowRule(pp)
{
  LemmaWarningPartsEquiv(pp);
  reveal BindingO, BindingRule, WindowO, WindowRule;
}

lemma LemmaNonceAllowanceEquiv(pp: Opt)
  ensures NonceFactsO(pp) == NonceFactsRule(pp)
  ensures AllowanceO(pp) == AllowanceRule(pp)
{
  LemmaWarningPartsEquiv(pp);
  reveal NonceFactsO, NonceFactsRule, AllowanceO, AllowanceRule;
}

lemma LemmaHandoffsEquiv(pp: Opt, K: seq<int> -> seq<int>)
  ensures Handoff591O(pp, K) == Handoff591Rule(pp, K)
  ensures SponsoredO(pp) == SponsoredRule(pp)
  ensures Handoff612O(pp) == Handoff612Rule(pp)
  ensures ScopeNote() == ScopeNoteRule()
{
  LemmaSigEquiv(Prop(Params(pp), U("signature")));
  LemmaWarningPartsEquiv(pp);
  LemmaExtErrorsEquiv(pp);
  LemmaDigestsEquiv(pp, K);
  reveal Handoff591O, Handoff591Rule, SponsoredO, SponsoredRule, Handoff612O, Handoff612Rule, ScopeNote, ScopeNoteRule;
}

method TwinCompute(pp: Opt, K: seq<int> -> seq<int>) returns (o: Out)
  ensures o.Outside? <==> (var p := Params(pp); var e := ExtObj(pp); var r := Requirement(pp); IsBigJNum(Prop(p, U("chainId"))) || IsBigJNum(Prop(p, U("now_unix"))) || (if IsTransferLike(pp) then IsBigJNum(Prop(ObjProp(p, U("permitted")), U("amount"))) || IsBigJNum(Prop(p, U("nonce"))) || IsBigJNum(Prop(p, U("deadline"))) || (if IsX(pp) then IsBigJNum(Prop(ObjProp(p, U("witness")), U("validAfter"))) else false) else if IsSingle(pp) then IsBigJNum(Prop(ObjProp(p, U("details")), U("amount"))) || IsBigJNum(Prop(ObjProp(p, U("details")), U("expiration"))) || IsBigJNum(Prop(ObjProp(p, U("details")), U("nonce"))) || IsBigJNum(Prop(p, U("sigDeadline"))) else false) || IsBigJNum(Prop(r, U("amount"))) || (if e.Some? then IsBigJNum(Prop(e, U("amount"))) || IsBigJNum(Prop(e, U("nonce"))) || IsBigJNum(Prop(e, U("deadline"))) else false))
  ensures o.Result? ==> o.c.verdict == (if HasErrorsRule(pp) then U("INDETERMINATE") else U("DIGEST_RECOMPUTED"))
  ensures o.Result? ==> o.c.variant == VariantRaw(pp)
  ensures o.Result? ==> o.c.errors == ErrorsRule(pp)
  ensures o.Result? ==> o.c.warnings == WarningsRule(pp)
  ensures o.Result? ==> o.c.reasons == ErrorsRule(pp)
  ensures o.Result? ==> o.c.domain == Domain(U("Permit2"), MaybeNumStr(Chain(pp)), Verifying(pp), if Verifying(pp).SS? then BS(Verifying(pp).s == U("0x000000000022d473030f116ddee9f6b43ac78ba3")) else BN, 3)
  ensures o.Result? ==> o.c.typeString == (if HasErrorsRule(pp) then SN else if IsX(pp) then SS(U("PermitWitnessTransferFrom(TokenPermissions permitted,address spender,uint256 nonce,uint256 deadline,Witness witness)TokenPermissions(address token,uint256 amount)Witness(address to,uint256 validAfter)")) else if IsTransfer(pp) then SS(U("PermitTransferFrom(TokenPermissions permitted,address spender,uint256 nonce,uint256 deadline)TokenPermissions(address token,uint256 amount)")) else SS(U("PermitSingle(PermitDetails details,address spender,uint256 sigDeadline)PermitDetails(address token,uint160 amount,uint48 expiration,uint48 nonce)")))
  ensures o.Result? ==> o.c.typeHash == (if HasErrorsRule(pp) then SN else SS(Hex(TypeRule(pp, K))))
  ensures o.Result? ==> o.c.domainTypeHash == Hex(K(Ascii(U("EIP712Domain(string name,uint256 chainId,address verifyingContract)"))))
  ensures o.Result? ==> o.c.domainSeparator == (if HasErrorsRule(pp) then SN else SS(Hex(DomSepRule(pp, K))))
  ensures o.Result? ==> o.c.structHash == (if HasErrorsRule(pp) then SN else SS(Hex(StructRule(pp, K))))
  ensures o.Result? ==> o.c.digest == (if HasErrorsRule(pp) then SN else SS(Hex(DigestRule(pp, K))))
  ensures o.Result? ==> o.c.message == (if HasErrorsRule(pp) then ONull else MessageRule(pp, K))
  ensures o.Result? ==> o.c.x402Binding == (if HasErrorsRule(pp) then ONull else BindingRule(pp))
  ensures o.Result? ==> o.c.window == (if HasErrorsRule(pp) then ONull else WindowRule(pp))
  ensures o.Result? ==> o.c.nonceFacts == (if HasErrorsRule(pp) then ONull else NonceFactsRule(pp))
  ensures o.Result? ==> o.c.allowanceExpiry == (if HasErrorsRule(pp) then ONull else AllowanceRule(pp))
  ensures o.Result? ==> o.c.signatureForm == SigSpecOf(Prop(Params(pp), U("signature")))
  ensures o.Result? ==> o.c.handoff591 == (if HasErrorsRule(pp) then ONull else Handoff591Rule(pp, K))
  ensures o.Result? ==> o.c.sponsoredApproval == (if HasErrorsRule(pp) then ONull else SponsoredRule(pp))
  ensures o.Result? ==> o.c.handoff612 == (if HasErrorsRule(pp) then ONull else Handoff612Rule(pp))
  ensures o.Result? ==> o.c.scopeNote == ScopeNoteRule()
{
  if IsOutside(pp) {
    o := Outside;
  } else {
    LemmaErrorsEquiv(pp);
    LemmaSigEquiv(Prop(Params(pp), U("signature")));
    LemmaWarningsEquiv(pp);
    LemmaDigestsEquiv(pp, K);
    LemmaMessageEquiv(pp, K);
    LemmaBindingWindowEquiv(pp);
    LemmaNonceAllowanceEquiv(pp);
    LemmaHandoffsEquiv(pp, K);
    o := Compute(pp, K);
  }
}

method TwinComputeFull(pp: Opt, K: seq<int> -> seq<int>) returns (o: Out) {
  o := TwinCompute(pp, K);
}

method AssertSpec(pp: Opt, K: seq<int> -> seq<int>) {
  hide *;
  var o := TwinCompute(pp, K);
  assert o.Outside? <==> (var p := Params(pp); var e := ExtObj(pp); var r := Requirement(pp); IsBigJNum(Prop(p, U("chainId"))) || IsBigJNum(Prop(p, U("now_unix"))) || (if IsTransferLike(pp) then IsBigJNum(Prop(ObjProp(p, U("permitted")), U("amount"))) || IsBigJNum(Prop(p, U("nonce"))) || IsBigJNum(Prop(p, U("deadline"))) || (if IsX(pp) then IsBigJNum(Prop(ObjProp(p, U("witness")), U("validAfter"))) else false) else if IsSingle(pp) then IsBigJNum(Prop(ObjProp(p, U("details")), U("amount"))) || IsBigJNum(Prop(ObjProp(p, U("details")), U("expiration"))) || IsBigJNum(Prop(ObjProp(p, U("details")), U("nonce"))) || IsBigJNum(Prop(p, U("sigDeadline"))) else false) || IsBigJNum(Prop(r, U("amount"))) || (if e.Some? then IsBigJNum(Prop(e, U("amount"))) || IsBigJNum(Prop(e, U("nonce"))) || IsBigJNum(Prop(e, U("deadline"))) else false));
  assert o.Result? ==> o.c.verdict == (if HasErrorsRule(pp) then U("INDETERMINATE") else U("DIGEST_RECOMPUTED"));
  assert o.Result? ==> o.c.variant == VariantRaw(pp);
  assert o.Result? ==> o.c.errors == ErrorsRule(pp);
  assert o.Result? ==> o.c.warnings == WarningsRule(pp);
  assert o.Result? ==> o.c.reasons == ErrorsRule(pp);
  assert o.Result? ==> o.c.domain == Domain(U("Permit2"), MaybeNumStr(Chain(pp)), Verifying(pp), if Verifying(pp).SS? then BS(Verifying(pp).s == U("0x000000000022d473030f116ddee9f6b43ac78ba3")) else BN, 3);
  assert o.Result? ==> o.c.typeString == (if HasErrorsRule(pp) then SN else if IsX(pp) then SS(U("PermitWitnessTransferFrom(TokenPermissions permitted,address spender,uint256 nonce,uint256 deadline,Witness witness)TokenPermissions(address token,uint256 amount)Witness(address to,uint256 validAfter)")) else if IsTransfer(pp) then SS(U("PermitTransferFrom(TokenPermissions permitted,address spender,uint256 nonce,uint256 deadline)TokenPermissions(address token,uint256 amount)")) else SS(U("PermitSingle(PermitDetails details,address spender,uint256 sigDeadline)PermitDetails(address token,uint160 amount,uint48 expiration,uint48 nonce)")));
  assert o.Result? ==> o.c.typeHash == (if HasErrorsRule(pp) then SN else SS(Hex(TypeRule(pp, K))));
  assert o.Result? ==> o.c.domainTypeHash == Hex(K(Ascii(U("EIP712Domain(string name,uint256 chainId,address verifyingContract)"))));
  assert o.Result? ==> o.c.domainSeparator == (if HasErrorsRule(pp) then SN else SS(Hex(DomSepRule(pp, K))));
  assert o.Result? ==> o.c.structHash == (if HasErrorsRule(pp) then SN else SS(Hex(StructRule(pp, K))));
  assert o.Result? ==> o.c.digest == (if HasErrorsRule(pp) then SN else SS(Hex(DigestRule(pp, K))));
  assert o.Result? ==> o.c.message == (if HasErrorsRule(pp) then ONull else MessageRule(pp, K));
  assert o.Result? ==> o.c.x402Binding == (if HasErrorsRule(pp) then ONull else BindingRule(pp));
  assert o.Result? ==> o.c.window == (if HasErrorsRule(pp) then ONull else WindowRule(pp));
  assert o.Result? ==> o.c.nonceFacts == (if HasErrorsRule(pp) then ONull else NonceFactsRule(pp));
  assert o.Result? ==> o.c.allowanceExpiry == (if HasErrorsRule(pp) then ONull else AllowanceRule(pp));
  assert o.Result? ==> o.c.signatureForm == SigSpecOf(Prop(Params(pp), U("signature")));
  assert o.Result? ==> o.c.handoff591 == (if HasErrorsRule(pp) then ONull else Handoff591Rule(pp, K));
  assert o.Result? ==> o.c.sponsoredApproval == (if HasErrorsRule(pp) then ONull else SponsoredRule(pp));
  assert o.Result? ==> o.c.handoff612 == (if HasErrorsRule(pp) then ONull else Handoff612Rule(pp));
  assert o.Result? ==> o.c.scopeNote == ScopeNoteRule();
}

lemma LemmaPow2_48()
  ensures Pow2Pos(48) == 281474976710656
{
  reveal Pow2Pos;
  assert Pow2Pos(0) == 1;
  assert Pow2Pos(1) == 2;
  assert Pow2Pos(2) == 4;
  assert Pow2Pos(3) == 8;
  assert Pow2Pos(6) == 64;
  assert Pow2Pos(12) == 4096;
  assert Pow2Pos(24) == 16777216;
  assert Pow2Pos(48) == 281474976710656;
}

lemma LemmaPow2_256()
  ensures Pow2Pos(256) == 0x10000000000000000000000000000000000000000000000000000000000000000
{
  reveal Pow2Pos;
  assert Pow2Pos(0) == 1;
  assert Pow2Pos(1) == 2;
  assert Pow2Pos(2) == 4;
  assert Pow2Pos(4) == 16;
  assert Pow2Pos(8) == 256;
  assert Pow2Pos(16) == 0x10000;
  assert Pow2Pos(32) == 0x100000000;
  assert Pow2Pos(64) == 0x10000000000000000;
  assert Pow2Pos(128) == 0x100000000000000000000000000000000;
  assert Pow2Pos(256) == 0x10000000000000000000000000000000000000000000000000000000000000000;
}

lemma LemmaAllHex2(s: str, i: nat)
  requires i + 2 <= |s|
  requires HexVal(s[i]) >= 0 && HexVal(s[i + 1]) >= 0
  requires AllHexFrom(s, i + 2)
  ensures AllHexFrom(s, i)
{ }

lemma LemmaAllHex8(s: str, i: nat)
  requires i + 8 <= |s|
  requires HexVal(s[i]) >= 0 && HexVal(s[i + 1]) >= 0 && HexVal(s[i + 2]) >= 0 && HexVal(s[i + 3]) >= 0
  requires HexVal(s[i + 4]) >= 0 && HexVal(s[i + 5]) >= 0 && HexVal(s[i + 6]) >= 0 && HexVal(s[i + 7]) >= 0
  requires AllHexFrom(s, i + 8)
  ensures AllHexFrom(s, i)
{
  LemmaAllHex2(s, i + 6);
  LemmaAllHex2(s, i + 4);
  LemmaAllHex2(s, i + 2);
  LemmaAllHex2(s, i);
}

lemma LemmaAllHex16(t: string)
  requires |t| == 16
  requires HexVal(t[0] as int) >= 0 && HexVal(t[1] as int) >= 0 && HexVal(t[2] as int) >= 0 && HexVal(t[3] as int) >= 0
  requires HexVal(t[4] as int) >= 0 && HexVal(t[5] as int) >= 0 && HexVal(t[6] as int) >= 0 && HexVal(t[7] as int) >= 0
  requires HexVal(t[8] as int) >= 0 && HexVal(t[9] as int) >= 0 && HexVal(t[10] as int) >= 0 && HexVal(t[11] as int) >= 0
  requires HexVal(t[12] as int) >= 0 && HexVal(t[13] as int) >= 0 && HexVal(t[14] as int) >= 0 && HexVal(t[15] as int) >= 0
  ensures AllHex(U(t))
{
  reveal U;
  var s := U(t);
  assert s[0] == t[0] as int && s[1] == t[1] as int && s[2] == t[2] as int && s[3] == t[3] as int;
  assert s[4] == t[4] as int && s[5] == t[5] as int && s[6] == t[6] as int && s[7] == t[7] as int;
  assert s[8] == t[8] as int && s[9] == t[9] as int && s[10] == t[10] as int && s[11] == t[11] as int;
  assert s[12] == t[12] as int && s[13] == t[13] as int && s[14] == t[14] as int && s[15] == t[15] as int;
  LemmaAllHex8(s, 8);
  LemmaAllHex8(s, 0);
}

lemma LemmaAllHexConcatAt(a: str, b: str, i: nat)
  requires i <= |a| + |b|
  requires i <= |a| ==> AllHexFrom(a, i)
  requires AllHex(b)
  requires i > |a| ==> AllHexFrom(b, i - |a|)
  ensures AllHexFrom(a + b, i)
  decreases |a| + |b| - i
{
  if i < |a| {
    assert (a + b)[i] == a[i];
    LemmaAllHexConcatAt(a, b, i + 1);
  } else if i < |a| + |b| {
    assert (a + b)[i] == b[i - |a|];
    LemmaAllHexConcatAt(a, b, i + 1);
  }
}

lemma LemmaAllHexConcat(a: str, b: str)
  requires AllHex(a) && AllHex(b)
  ensures AllHex(a + b)
{
  LemmaAllHexConcatAt(a, b, 0);
}

function FixtureSigBody(): str {
  U("25756b2bf0339679") + U("40a5fdc0735ab623") + U("fea0727447b70dbf") + U("4980a4e26a10a1e1")
  + U("68a8a260ea84da98") + U("a5674371f183b87b") + U("966c972e320aac93") + U("d1e85916ca50aa84") + U("1c")
}
function FixtureSig(): str { U("0x") + FixtureSigBody() }

lemma WitnessParsing()
  ensures ParseUint256(Some(JStr(U("10000")))) == IS(10000)
  ensures ParseUint256(Some(JStr(U("0x10")))) == IS(16)
  ensures ParseUint256(Some(JStr(U("281474976710655")))) == IS(281474976710655)
  ensures ParseUint256(Some(JStr(U("1e3")))) == IN
  ensures ParseUint256(Some(JNum(U("1000")))) == IS(1000)
  ensures ParseUint256(Some(JNum(U("1e-7")))) == IN
  ensures ParseUint256(Some(JStr([160]))) == IN
{
  reveal U, Trim, ParseUint256, ParseUint256Str, ParseNumInt, Pow10Pos;
  LemmaPow2_256();
  var s1 := U("10000");
  assert s1 == [49, 48, 48, 48, 48];
  assert AllDigitsFrom(s1, 5) && AllDigitsFrom(s1, 4) && AllDigitsFrom(s1, 3) && AllDigitsFrom(s1, 2) && AllDigitsFrom(s1, 1) && AllDigitsFrom(s1, 0);
  assert AccumDigits(s1, 0, 5, 0) == AccumDigits(s1, 1, 5, 1) == AccumDigits(s1, 2, 5, 10) == AccumDigits(s1, 3, 5, 100) == AccumDigits(s1, 4, 5, 1000) == 10000;
  var s2 := U("0x10");
  assert s2 == [48, 120, 49, 48];
  assert AllHexFrom(s2, 4) && AllHexFrom(s2, 3) && AllHexFrom(s2, 2);
  assert HexAcc(s2, 2, 4, 0) == HexAcc(s2, 3, 4, 1) == HexAcc(s2, 4, 4, 16) == 16;
  var s3 := U("281474976710655");
  assert s3 == [50, 56, 49, 52, 55, 52, 57, 55, 54, 55, 49, 48, 54, 53, 53];
  assert AllDigitsFrom(s3, 15) && AllDigitsFrom(s3, 14) && AllDigitsFrom(s3, 13) && AllDigitsFrom(s3, 12)
      && AllDigitsFrom(s3, 11) && AllDigitsFrom(s3, 10) && AllDigitsFrom(s3, 9) && AllDigitsFrom(s3, 8)
      && AllDigitsFrom(s3, 7) && AllDigitsFrom(s3, 6) && AllDigitsFrom(s3, 5) && AllDigitsFrom(s3, 4)
      && AllDigitsFrom(s3, 3) && AllDigitsFrom(s3, 2) && AllDigitsFrom(s3, 1) && AllDigitsFrom(s3, 0);
  assert AccumDigits(s3, 0, 15, 0) == AccumDigits(s3, 1, 15, 2) == AccumDigits(s3, 2, 15, 28)
      == AccumDigits(s3, 3, 15, 281) == AccumDigits(s3, 4, 15, 2814) == AccumDigits(s3, 5, 15, 28147)
      == AccumDigits(s3, 6, 15, 281474) == AccumDigits(s3, 7, 15, 2814749) == AccumDigits(s3, 8, 15, 28147497)
      == AccumDigits(s3, 9, 15, 281474976) == AccumDigits(s3, 10, 15, 2814749767) == AccumDigits(s3, 11, 15, 28147497671)
      == AccumDigits(s3, 12, 15, 281474976710) == AccumDigits(s3, 13, 15, 2814749767106)
      == AccumDigits(s3, 14, 15, 28147497671065) == 281474976710655;
  var s4 := U("1e3");
  assert s4 == [49, 101, 51];
  assert !AllDigitsFrom(s4, 1) && !AllDigitsFrom(s4, 0);
  var s5 := U("1000");
  assert s5 == [49, 48, 48, 48];
  assert ScanDigits(s5, 4) == 4 && ScanDigits(s5, 3) == 4 && ScanDigits(s5, 2) == 4 && ScanDigits(s5, 1) == 4 && ScanDigits(s5, 0) == 4;
  assert AccumDigits(s5, 0, 4, 0) == AccumDigits(s5, 1, 4, 1) == AccumDigits(s5, 2, 4, 10) == AccumDigits(s5, 3, 4, 100) == 1000;
  var s6 := U("1e-7");
  assert s6 == [49, 101, 45, 55];
  assert ScanDigits(s6, 1) == 1 && ScanDigits(s6, 0) == 1;
  assert ScanDigits(s6, 4) == 4 && ScanDigits(s6, 3) == 4;
  assert AccumDigits(s6, 3, 4, 0) == AccumDigits(s6, 4, 4, 7) == 7;
  assert ParseExpPart(s6, 1) == ExpParse(true, -7);
  assert AccumDigits(s6, 0, 1, 0) == AccumDigits(s6, 1, 1, 1) == 1;
  assert Pow10Pos(0) == 1 && Pow10Pos(1) == 10 && Pow10Pos(2) == 100 && Pow10Pos(3) == 1000 && Pow10Pos(6) == 1000000 && Pow10Pos(7) == 10000000;
  assert ParseNumInt(s6) == IN;
}

lemma WitnessSignature()
  ensures SigSpecOf(None).present == false && SigSpecOf(None).ecdsa == BN
  ensures SigSpecOf(Some(JStr(U("0x")))).present && SigSpecOf(Some(JStr(U("0x")))).lenClass == SS(U("other-non-ecdsa"))
  ensures SigSpecOf(Some(JStr(U("zz")))).present && SigSpecOf(Some(JStr(U("zz")))).ecdsa == BS(false)
  ensures SigSpecOf(Some(JStr(FixtureSig()))).lenClass == SS(U("65"))
  ensures SigSpecOf(Some(JStr(FixtureSig()))).ecdsa == BS(true)
{
  reveal U, Trim, SigSpecOf, LowerAscii, Rep;
  var c0 := U("25756b2bf0339679");
  var c1 := U("40a5fdc0735ab623");
  var c2 := U("fea0727447b70dbf");
  var c3 := U("4980a4e26a10a1e1");
  var c4 := U("68a8a260ea84da98");
  var c5 := U("a5674371f183b87b");
  var c6 := U("966c972e320aac93");
  var c7 := U("d1e85916ca50aa84");
  var c8 := U("1c");
  LemmaAllHex16("25756b2bf0339679");
  LemmaAllHex16("40a5fdc0735ab623");
  LemmaAllHex16("fea0727447b70dbf");
  LemmaAllHex16("4980a4e26a10a1e1");
  LemmaAllHex16("68a8a260ea84da98");
  LemmaAllHex16("a5674371f183b87b");
  LemmaAllHex16("966c972e320aac93");
  LemmaAllHex16("d1e85916ca50aa84");
  assert c8 == [49, 99] && AllHexFrom(c8, 2) && AllHexFrom(c8, 1) && AllHexFrom(c8, 0);
  var b1 := c0 + c1; LemmaAllHexConcat(c0, c1);
  var b2 := b1 + c2; LemmaAllHexConcat(b1, c2);
  var b3 := b2 + c3; LemmaAllHexConcat(b2, c3);
  var b4 := b3 + c4; LemmaAllHexConcat(b3, c4);
  var b5 := b4 + c5; LemmaAllHexConcat(b4, c5);
  var b6 := b5 + c6; LemmaAllHexConcat(b5, c6);
  var b7 := b6 + c7; LemmaAllHexConcat(b6, c7);
  var body := b7 + c8; LemmaAllHexConcat(b7, c8);
  var raw := FixtureSig();
  assert body == FixtureSigBody() && raw == U("0x") + body;
  assert |raw| == 132 && raw[0] == 48 && raw[1] == 120 && raw[131] == 99;
  assert Trim(raw) == raw;
  assert StripHexPrefix(raw) == body && |body| == 130;
  assert AllHex(body);
  assert body[66] == b4[66] == c4[2] == 97;
  assert LowerAscii(body[66..])[0] == 97;
  assert Rep(U("6492"), 16)[0] == 54;
  assert LowerAscii(body[66..]) != Rep(U("6492"), 16);
  assert body[128..130] == c8;
  assert HexAcc(c8, 0, 2, 0) == HexAcc(c8, 1, 2, 1) == 28;
}

lemma WitnessTrim()
  ensures Trim([160]) == []
  ensures TStr(Some(JStr([160]))) == SN
  ensures TStr(Some(JStr([160, 49, 50, 48, 160]))) == SS([49, 50, 48])
{
  reveal Trim;
}

lemma WitnessRange()
  ensures Pow2Pos(48) - 1 == 281474976710655
  ensures Pow2Pos(160) - 1 > 0
  ensures HalfOrder() > 0 && SecpOrder() == 2 * HalfOrder() + 1
{
  LemmaPow2_48();
}
