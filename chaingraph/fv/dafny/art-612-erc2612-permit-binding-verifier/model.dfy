// Exact model of the ERC-2612 permit binding verifier. It normalizes caller-supplied EIP-712
// domain fields and Permit struct fields, builds the domain separator, struct hash and digest
// byte strings, normalizes the signature and recovery id, and reports whether the recovered
// signer equals the claimed owner.
// The hashing function and the signature recovery are function parameters: the driver supplies
// the tool's own copies. This file proves everything around them.

// Text is a sequence of UTF-16 code units.
type str = seq<int>
// A JSON value as the tool sees it. JMissing marks an absent member or undefined, JNull a null
// value, JWrong a value that is not JSON. JNum carries the exact value m * 10^-e and the text
// JavaScript prints for it. JNaN, JInf and JNegInf are the non-finite numbers.
datatype J = JMissing | JNull | JWrong | JBool(b: bool) | JNum(m: int, e: int, t: str) | JNaN | JInf | JNegInf | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
// Output values, converted to JavaScript by the driver.
datatype O = ONull | OBool(b: bool) | OInt(i: int) | OStr(s: str) | OArr(a: seq<O>) | OObj(o: seq<(str, O)>)

function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
// Member lookup. An absent member and an undefined value both give JMissing.
function Prop(pp: Opt, k: str): J {
  if pp.Some? && pp.v.JObj? then
    var f := Find(pp.v.o, k);
    if f.Some? then (if f.v.JMissing? then JMissing else f.v) else JMissing
  else JMissing
}
// The parameter object. Any value that is not an object (null, array, number and so on) gives an empty object.
function Params(pp: Opt): Opt { if pp.Some? && pp.v.JObj? then pp else Some(JObj([])) }
// String.prototype.trim: white space and line terminators.
predicate Space(c: int) { 9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279 }
function TrimL(s: str): str { if |s| > 0 && Space(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: str): str { if |s| > 0 && Space(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: str): str { TrimR(TrimL(s)) }
function NatStr(n: nat): str decreases n { if n < 10 then [48 + n] else NatStr(n / 10) + [48 + n % 10] }
function IntStr(n: int): str { if n < 0 then [45] + NatStr(-n) else NatStr(n) }
function Pow10(k: nat): int { if k == 0 then 1 else 10 * Pow10(k - 1) }
function Pow2(k: nat): int { if k == 0 then 1 else 2 * Pow2(k - 1) }
predicate IntNum(m: int, e: int) { e <= 0 || (Pow10(e) > 0 && m % Pow10(e) == 0) }
function IntVal(m: int, e: int): int { if e <= 0 then m * Pow10(-e) else if Pow10(e) > 0 then m / Pow10(e) else 0 }
predicate DecDigit(c: int) { 48 <= c <= 57 }
predicate DecDigits(s: str) { forall i | 0 <= i < |s| :: DecDigit(s[i]) }
function NatVal(s: str): int decreases |s| { if |s| == 0 then 0 else NatVal(s[..|s| - 1]) * 10 + (s[|s| - 1] - 48) }
predicate HexDig(c: int) { 48 <= c <= 57 || 65 <= c <= 70 || 97 <= c <= 102 }
predicate HexDigits(s: str) { forall i | 0 <= i < |s| :: HexDig(s[i]) }
function HexVal(c: int): int { if 48 <= c <= 57 then c - 48 else if 65 <= c <= 70 then c - 55 else if 97 <= c <= 102 then c - 87 else 0 }
function HexValOf(s: str): int decreases |s| { if |s| == 0 then 0 else HexValOf(s[..|s| - 1]) * 16 + HexVal(s[|s| - 1]) }
function HexDigit(n: int): int { if n < 10 then 48 + n else 87 + n }
function Flatten(parts: seq<str>): str decreases |parts| { if |parts| == 0 then [] else parts[0] + Flatten(parts[1..]) }
function BytesHex(b: seq<int>): str { Flatten(seq(|b|, i requires 0 <= i < |b| => [HexDigit(b[i] / 16), HexDigit(b[i] % 16)])) }
function Hex0x(b: seq<int>): str { U("0x") + BytesHex(b) }
function Lower(s: str): str { seq(|s|, i requires 0 <= i < |s| => if 65 <= s[i] <= 90 then s[i] + 32 else s[i]) }
function Strip0x(s: str): str { if |s| >= 2 && s[0] == 48 && (s[1] == 120 || s[1] == 88) then s[2..] else s }
// Hex text to bytes, two characters per byte. Callers pass normalized even-length hex only.
function HexBytes(s: str): seq<int> { seq(|s| / 2, i requires 0 <= i < |s| / 2 => HexVal(s[2 * i]) * 16 + HexVal(s[2 * i + 1])) }
function PadL32(b: seq<int>): seq<int> { seq(32, i requires 0 <= i < 32 => if i >= 32 - |b| && i - (32 - |b|) < |b| then b[i - (32 - |b|)] else 0) }
// Minimal big-endian bytes of a positive integer.
function BytesBE(n: nat): seq<int> decreases n { if n < 256 then [n % 256] else BytesBE(n / 256) + [n % 256] }
function Word256(n: int): seq<int> { if n <= 0 then seq(32, i requires 0 <= i < 32 => 0) else PadL32(BytesBE(n)) }
function AddrWord(addr: str): seq<int> { PadL32(HexBytes(if |addr| >= 2 then addr[2..] else [])) }
// UTF-8 encoding of UTF-16 text: pairs become four bytes, lone surrogates become U+FFFD.
function Utf8(s: str): seq<int> { Utf8From(s, 0) }
function Utf8From(s: str, i: nat): seq<int> decreases |s| - i
  requires i <= |s|
{
  if i >= |s| then [] else
  var code := s[i];
  if 0xD800 <= code <= 0xDBFF then
    (if i + 1 < |s| && 0xDC00 <= s[i + 1] <= 0xDFFF then
      var cp := (code - 0xD800) * 0x400 + (s[i + 1] - 0xDC00) + 0x10000;
      [0xF0 + (cp / 0x40000), 0x80 + ((cp / 0x1000) % 0x40), 0x80 + ((cp / 0x40) % 0x40), 0x80 + (cp % 0x40)] + Utf8From(s, i + 2)
    else [0xEF, 0xBF, 0xBD] + Utf8From(s, i + 1))
  else if 0xDC00 <= code <= 0xDFFF then [0xEF, 0xBF, 0xBD] + Utf8From(s, i + 1)
  else if code < 0x80 then [code] + Utf8From(s, i + 1)
  else if code < 0x800 then [0xC0 + (code / 0x40), 0x80 + (code % 0x40)] + Utf8From(s, i + 1)
  else [0xE0 + (code / 0x1000), 0x80 + ((code / 0x40) % 0x40), 0x80 + (code % 0x40)] + Utf8From(s, i + 1)
}

// ---- small output wrappers ----
datatype SigOut = SigOk(addr: str) | SigFail(msg: str)
datatype MS = MSNo | MSYes(s: str)
datatype MB = MBNo | MBYes(b: bool)
datatype MI = MINo | MIYes(v: int)
function MSO(m: MS): O { if m.MSYes? then OStr(m.s) else ONull }
function MBO(m: MB): O { if m.MBYes? then OBool(m.b) else ONull }
function MIO(m: MI): O { if m.MIYes? then OInt(m.v) else ONull }
function SOf(m: MS): str { if m.MSYes? then m.s else [] }
function IOf(m: MI): int { if m.MIYes? then m.v else 0 }
function SigAddr(o: SigOut): str { if o.SigOk? then o.addr else [] }
function SigMsg(o: SigOut): str { if o.SigFail? then o.msg else [] }

// ---- input normalization ----

// EIP-712 domain name and version: any non-empty string, not trimmed.
function Name(pp: Opt): MS { var v := Prop(pp, U("name")); if v.JStr? && |v.s| > 0 then MSYes(v.s) else MSNo }
function Version(pp: Opt): MS { var v := Prop(pp, U("version")); if v.JStr? && |v.s| > 0 then MSYes(v.s) else MSNo }

// A 20-byte hex address: trim, optional 0x/0X, 40 hex digits, printed as 0x and lower case.
function AddrNorm(v: J): MS {
  if v.JStr? then
    var s := Strip0x(Trim(v.s));
    if |s| == 40 && HexDigits(s) then MSYes(U("0x") + Lower(s)) else MSNo
  else MSNo
}
// A 32-byte hex value: trim, optional 0x/0X, 64 hex digits, printed lower case without 0x.
function Hex32Norm(v: J): MS {
  if v.JStr? then
    var s := Strip0x(Trim(v.s));
    if |s| == 64 && HexDigits(s) then MSYes(Lower(s)) else MSNo
  else MSNo
}
// Non-negative integer from a finite integer number, a trimmed decimal or 0x-hex string.
// The result must be a safe integer. A leading "0X" is not accepted in a string here.
function NonNegInt(v: J): MI {
  if v.JNum? then
    (if IntNum(v.m, v.e) && v.m >= 0 then MIYes(IntVal(v.m, v.e)) else MINo)
  else if v.JStr? then
    var s := Trim(v.s);
    if |s| == 0 then MINo
    else if |s| >= 3 && s[0] == 48 && s[1] == 120 && HexDigits(s[2..]) then
      (var n := HexValOf(s[2..]); if n <= 9007199254740991 then MIYes(n) else MINo)
    else if DecDigits(s) then
      (var n := NatVal(s); if n <= 9007199254740991 then MIYes(n) else MINo)
    else MINo
  else MINo
}
// A uint256 from a finite integer number, a trimmed decimal or 0x-hex string. Must be 0 <= n < 2^256.
function U256(v: J): MI {
  if v.JNum? then
    (if IntNum(v.m, v.e) && v.m >= 0 && IntVal(v.m, v.e) < Pow2(256) then MIYes(IntVal(v.m, v.e)) else MINo)
  else if v.JStr? then
    var s := Trim(v.s);
    if |s| == 0 then MINo
    else if |s| >= 3 && s[0] == 48 && s[1] == 120 && HexDigits(s[2..]) then
      (var n := HexValOf(s[2..]); if n < Pow2(256) then MIYes(n) else MINo)
    else if DecDigits(s) then
      (var n := NatVal(s); if n < Pow2(256) then MIYes(n) else MINo)
    else MINo
  else MINo
}
// Decimal text of a parsed integer, for the echoed fields.
function DecMS(m: MI): MS { if m.MIYes? then MSYes(IntStr(m.v)) else MSNo }
// The byte count shown in the signature-length reason; a half byte is shown as .5.
function Half(n: int): str { if n % 2 == 0 then IntStr(n / 2) else IntStr(n / 2) + U(".5") }

// Signature notation: a non-empty signature string (64 or 65 bytes), or split r and s values.
datatype SigP = SigP(r: MS, s: MS, emb: MI, reasons: seq<str>)
function ParseSig(pp: Opt): SigP {
  var sg := Prop(pp, U("signature"));
  if sg.JStr? && |Trim(sg.s)| > 0 then
    var s := Strip0x(Trim(sg.s));
    if !(|s| > 0 && HexDigits(s)) then SigP(MSNo, MSNo, MINo, [U("signature must be a hex string")])
    else if |s| == 128 then SigP(MSYes(Lower(s[..64])), MSYes(Lower(s[64..])), MINo, [])
    else if |s| == 130 then SigP(MSYes(Lower(s[..64])), MSYes(Lower(s[64..128])), MIYes(HexValOf(s[128..])), [])
    else SigP(MSNo, MSNo, MINo, [U("signature must be 64 bytes (r||s) or 65 bytes (r||s||v) hex, got ") + Half(|s|) + U(" bytes")])
  else
    var r := Hex32Norm(Prop(pp, U("r")));
    var s2 := Hex32Norm(Prop(pp, U("s")));
    SigP(r, s2, MINo,
      (if r.MSNo? then [U("r is required and must be a 32-byte hex value when signature is not supplied")] else [])
      + (if s2.MSNo? then [U("s is required and must be a 32-byte hex value when signature is not supplied")] else []))
}

// Recovery id normalization. yParity 0/1 wins; else v (when supplied, even as null) or the
// byte embedded in a 65-byte signature: 0/1 raw bit, 27/28 legacy, 35 or more EIP-155 with
// chainId*2+35 or chainId*2+36.
datatype RecN = RecN(id: MI, src: MS, reasons: seq<str>)
function RecId(pp: Opt, emb: MI): RecN {
  var yp := NonNegInt(Prop(pp, U("yParity")));
  if yp.MIYes? && (yp.v == 0 || yp.v == 1) then RecN(MIYes(yp.v), MSYes(U("yParity")), []) else
  var vv := Prop(pp, U("v"));
  var hasV := !vv.JMissing?;
  var v := if hasV then NonNegInt(vv) else emb;
  var src := if hasV then MSYes(U("v")) else (if emb.MIYes? then MSYes(U("embedded_in_signature")) else MSNo);
  if v.MINo? then RecN(MINo, MSNo, [U("recovery id required: supply yParity, v, or a 65-byte signature with an embedded v byte")])
  else if v.v == 0 || v.v == 1 then RecN(MIYes(v.v), MSYes(SOf(src) + U(":raw_bit")), [])
  else if v.v == 27 || v.v == 28 then RecN(MIYes(v.v - 27), MSYes(SOf(src) + U(":v27_28")), [])
  else if v.v >= 35 then
    var ci := NonNegInt(Prop(pp, U("chainId")));
    if ci.MINo? then RecN(MINo, MSNo, [U("v=") + IntStr(v.v) + U(" looks like an EIP-155 value (chainId*2+35/36) but chainId was not supplied")])
    else if v.v - (ci.v * 2 + 35) == 0 || v.v - (ci.v * 2 + 35) == 1 then
      RecN(MIYes(v.v - (ci.v * 2 + 35)), MSYes(SOf(src) + U(":eip155")), [])
    else RecN(MINo, MSNo, [U("v=") + IntStr(v.v) + U(" is not consistent with EIP-155 chainId=") + IntStr(ci.v) + U(" (expected chainId*2+35 or +36)")])
  else RecN(MINo, MSNo, [U("v must be 0/1 (raw bit), 27/28 (legacy), or >=35 (EIP-155 chainId*2+35/36); got ") + IntStr(v.v)])
}

// Every refusal reason, in the order the tool records them.
function Reasons(pp1: Opt): seq<str> {
  var pp := Params(pp1);
  var sp := ParseSig(pp);
  (if Name(pp).MSNo? then [U("name is required (EIP-712 domain field, never defaulted)")] else [])
  + (if Version(pp).MSNo? then [U("version is required (EIP-712 domain field, never defaulted)")] else [])
  + (if U256(Prop(pp, U("chainId"))).MINo? then [U("chainId is required and must be a non-negative uint256 (EIP-712 domain field, never defaulted)")] else [])
  + (if AddrNorm(Prop(pp, U("verifyingContract"))).MSNo? then [U("verifyingContract is required and must be a 20-byte hex address (EIP-712 domain field, never defaulted -- a guessed value defeats domain separation)")] else [])
  + (if AddrNorm(Prop(pp, U("owner"))).MSNo? then [U("owner is required and must be a 20-byte hex address")] else [])
  + (if AddrNorm(Prop(pp, U("spender"))).MSNo? then [U("spender is required and must be a 20-byte hex address")] else [])
  + (if U256(Prop(pp, U("value"))).MINo? then [U("value is required and must be a non-negative uint256")] else [])
  + (if U256(Prop(pp, U("nonce"))).MINo? then [U("nonce is required and must be a non-negative uint256 (ERC-2612 nonce is a counter, not bytes32)")] else [])
  + (if U256(Prop(pp, U("deadline"))).MINo? then [U("deadline is required and must be a non-negative uint256 (unix timestamp)")] else [])
  + sp.reasons
  + (if sp.r.MSYes? && sp.s.MSYes? then RecId(pp, sp.emb).reasons else [])
}

// ---- digest and signature, around the two function parameters ----

const DOMAIN_TS := U("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)")
const PERMIT_TS := U("Permit(address owner,address spender,uint256 value,uint256 nonce,uint256 deadline)")
function DomTH(K: seq<int> -> seq<int>): seq<int> { K(Utf8(DOMAIN_TS)) }
function PermTH(K: seq<int> -> seq<int>): seq<int> { K(Utf8(PERMIT_TS)) }
// K is keccak-256 over a byte string.
// domainSeparator = K(typehash, K(name), K(version), chainId word, verifyingContract word)
function DomSep(pp1: Opt, K: seq<int> -> seq<int>): seq<int> {
  var pp := Params(pp1);
  K(DomTH(K) + K(Utf8(SOf(Name(pp)))) + K(Utf8(SOf(Version(pp)))) + Word256(IOf(U256(Prop(pp, U("chainId"))))) + AddrWord(SOf(AddrNorm(Prop(pp, U("verifyingContract"))))))
}
// structHash = K(permit typehash, owner word, spender word, value word, nonce word, deadline word)
function StructHash(pp1: Opt, K: seq<int> -> seq<int>): seq<int> {
  var pp := Params(pp1);
  K(PermTH(K) + AddrWord(SOf(AddrNorm(Prop(pp, U("owner"))))) + AddrWord(SOf(AddrNorm(Prop(pp, U("spender"))))) + Word256(IOf(U256(Prop(pp, U("value"))))) + Word256(IOf(U256(Prop(pp, U("nonce"))))) + Word256(IOf(U256(Prop(pp, U("deadline"))))))
}
// digest = K(0x19 0x01, domainSeparator, structHash)
function Digest(pp1: Opt, K: seq<int> -> seq<int>): seq<int> {
  var pp := Params(pp1);
  K([25, 1] + DomSep(pp, K) + StructHash(pp, K))
}
// S is the tool's own signature recovery: digest, r (32 bytes), s (32 bytes), recovery id
// (0 or 1) to the recovered lower-case 0x address, or the failure text.
function SigOf(pp1: Opt, K: seq<int> -> seq<int>, S: (seq<int>, seq<int>, seq<int>, int) -> SigOut): SigOut {
  var pp := Params(pp1);
  var sp := ParseSig(pp);
  S(Digest(pp, K), HexBytes(SOf(sp.r)), HexBytes(SOf(sp.s)), IOf(RecId(pp, sp.emb).id))
}

// ---- the core result ----
const NOTE: str := U("Recomputes the EIP-712 digest for an ERC-2612 Permit struct from caller-supplied domain and message fields, then recovers the ECDSA signer from a caller-supplied signature and reports whether that signer binds to the caller-claimed owner. Proves a given address's private key produced a valid signature over the exact Permit digest supplied -- it does not prove the nonce used is still current on chain, that the allowance has not already been consumed, that `deadline` has not passed relative to now, or that the permit was ever submitted on-chain. Zero network calls; every field is caller-supplied and echoed, never independently resolved. Never a facilitator, proxy, or settlement relay.")

datatype Core = Core(status: St, reasons: seq<str>, divField: MS, domName: MS, domVersion: MS, domChain: MS, domContract: MS, permOwner: MS, permSpender: MS, permValue: MS, permNonce: MS, permDeadline: MS, domSep: MS, structHash: MS, digest: MS, signer: MS, matches: MB, recId: MI, recSrc: MS, note: str, tyDom: str, tyPerm: str)

datatype St = StIndet | StRecFail | StBinds | StNoBind
function StStr(s: St): str { match s case StIndet => U("INDETERMINATE") case StRecFail => U("RECOVERY_FAILED") case StBinds => U("BINDS") case StNoBind => U("DOES_NOT_BIND") }

opaque function Compute(pp1: Opt, K: seq<int> -> seq<int>, S: (seq<int>, seq<int>, seq<int>, int) -> SigOut): Core {
  var pp := Params(pp1);
  var rs := Reasons(pp);
  var base := Core(StIndet, rs, MSNo, Name(pp), Version(pp), DecMS(U256(Prop(pp, U("chainId")))), AddrNorm(Prop(pp, U("verifyingContract"))),
    AddrNorm(Prop(pp, U("owner"))), AddrNorm(Prop(pp, U("spender"))), DecMS(U256(Prop(pp, U("value")))), DecMS(U256(Prop(pp, U("nonce")))), DecMS(U256(Prop(pp, U("deadline")))),
    MSNo, MSNo, MSNo, MSNo, MBNo, MINo, MSNo, NOTE, Hex0x(DomTH(K)), Hex0x(PermTH(K)));
  if |rs| > 0 then base else
  var so := SigOf(pp, K, S);
  var rec := RecId(pp, ParseSig(pp).emb);
  var ds := MSYes(Hex0x(DomSep(pp, K)));
  var sh := MSYes(Hex0x(StructHash(pp, K)));
  var dg := MSYes(Hex0x(Digest(pp, K)));
  if so.SigFail? then
    Core(StRecFail, [SigMsg(so)], MSNo, base.domName, base.domVersion, base.domChain, base.domContract, base.permOwner, base.permSpender, base.permValue, base.permNonce, base.permDeadline, ds, sh, dg, MSNo, MBNo, rec.id, rec.src, NOTE, base.tyDom, base.tyPerm)
  else
    var m := SigAddr(so) == SOf(AddrNorm(Prop(pp, U("owner"))));
    Core(if m then StBinds else StNoBind, [], if m then MSNo else MSYes(U("owner")), base.domName, base.domVersion, base.domChain, base.domContract, base.permOwner, base.permSpender, base.permValue, base.permNonce, base.permDeadline, ds, sh, dg, MSYes(SigAddr(so)), MBYes(m), rec.id, rec.src, NOTE, base.tyDom, base.tyPerm)
}

// ---- specification, one group at a time ----

lemma StatusProps(pp: Opt, K: seq<int> -> seq<int>, S: (seq<int>, seq<int>, seq<int>, int) -> SigOut)
  ensures Compute(pp, K, S).status == (if |Reasons(pp)| > 0 then StIndet else if SigOf(pp, K, S).SigFail? then StRecFail else if SigAddr(SigOf(pp, K, S)) == SOf(AddrNorm(Prop(pp, U("owner")))) then StBinds else StNoBind)
{
  reveal Compute();
}
lemma ReasonProps(pp: Opt, K: seq<int> -> seq<int>, S: (seq<int>, seq<int>, seq<int>, int) -> SigOut)
  ensures Compute(pp, K, S).reasons == (if |Reasons(pp)| > 0 then Reasons(pp) else if SigOf(pp, K, S).SigFail? then [SigMsg(SigOf(pp, K, S))] else [])
{
  reveal Compute();
}

lemma EchoProps(pp: Opt, K: seq<int> -> seq<int>, S: (seq<int>, seq<int>, seq<int>, int) -> SigOut)
  ensures Compute(pp, K, S).domName == Name(pp) && Compute(pp, K, S).domVersion == Version(pp)
  ensures Compute(pp, K, S).domChain == DecMS(U256(Prop(pp, U("chainId")))) && Compute(pp, K, S).domContract == AddrNorm(Prop(pp, U("verifyingContract")))
  ensures Compute(pp, K, S).permOwner == AddrNorm(Prop(pp, U("owner"))) && Compute(pp, K, S).permSpender == AddrNorm(Prop(pp, U("spender")))
  ensures Compute(pp, K, S).permValue == DecMS(U256(Prop(pp, U("value")))) && Compute(pp, K, S).permNonce == DecMS(U256(Prop(pp, U("nonce")))) && Compute(pp, K, S).permDeadline == DecMS(U256(Prop(pp, U("deadline"))))
{
  reveal Compute();
}

lemma DigestProps(pp: Opt, K: seq<int> -> seq<int>, S: (seq<int>, seq<int>, seq<int>, int) -> SigOut)
  ensures Compute(pp, K, S).domSep == (if |Reasons(pp)| == 0 then MSYes(Hex0x(DomSep(pp, K))) else MSNo)
  ensures Compute(pp, K, S).structHash == (if |Reasons(pp)| == 0 then MSYes(Hex0x(StructHash(pp, K))) else MSNo)
  ensures Compute(pp, K, S).digest == (if |Reasons(pp)| == 0 then MSYes(Hex0x(Digest(pp, K))) else MSNo)
  ensures Compute(pp, K, S).tyDom == Hex0x(DomTH(K)) && Compute(pp, K, S).tyPerm == Hex0x(PermTH(K)) && Compute(pp, K, S).note == NOTE
{
  reveal Compute();
}

lemma MatchProps(pp: Opt, K: seq<int> -> seq<int>, S: (seq<int>, seq<int>, seq<int>, int) -> SigOut)
  ensures Compute(pp, K, S).signer == (if |Reasons(pp)| == 0 && SigOf(pp, K, S).SigOk? then MSYes(SigAddr(SigOf(pp, K, S))) else MSNo)
  ensures Compute(pp, K, S).matches == (if |Reasons(pp)| == 0 && SigOf(pp, K, S).SigOk? then MBYes(SigAddr(SigOf(pp, K, S)) == SOf(AddrNorm(Prop(pp, U("owner"))))) else MBNo)
  ensures Compute(pp, K, S).divField == (if Compute(pp, K, S).status == StNoBind then MSYes(U("owner")) else MSNo)
  ensures Compute(pp, K, S).recId == (if |Reasons(pp)| == 0 then RecId(pp, ParseSig(pp).emb).id else MINo)
  ensures Compute(pp, K, S).recSrc == (if |Reasons(pp)| == 0 then RecId(pp, ParseSig(pp).emb).src else MSNo)
{
  reveal Compute();
  StatusProps(pp, K, S);
}

method TwinCompute(pp: Opt, K: seq<int> -> seq<int>, S: (seq<int>, seq<int>, seq<int>, int) -> SigOut) returns (c: Core)
  ensures c.status == (if |Reasons(pp)| > 0 then StIndet else if SigOf(pp, K, S).SigFail? then StRecFail else if SigAddr(SigOf(pp, K, S)) == SOf(AddrNorm(Prop(pp, U("owner")))) then StBinds else StNoBind)
  ensures c.reasons == (if |Reasons(pp)| > 0 then Reasons(pp) else if SigOf(pp, K, S).SigFail? then [SigMsg(SigOf(pp, K, S))] else [])
  ensures c.divField == (if c.status == StNoBind then MSYes(U("owner")) else MSNo)
  ensures c.domName == Name(pp) && c.domVersion == Version(pp)
  ensures c.domChain == DecMS(U256(Prop(pp, U("chainId")))) && c.domContract == AddrNorm(Prop(pp, U("verifyingContract")))
  ensures c.permOwner == AddrNorm(Prop(pp, U("owner"))) && c.permSpender == AddrNorm(Prop(pp, U("spender")))
  ensures c.permValue == DecMS(U256(Prop(pp, U("value")))) && c.permNonce == DecMS(U256(Prop(pp, U("nonce")))) && c.permDeadline == DecMS(U256(Prop(pp, U("deadline"))))
  ensures c.domSep == (if |Reasons(pp)| == 0 then MSYes(Hex0x(DomSep(pp, K))) else MSNo)
  ensures c.structHash == (if |Reasons(pp)| == 0 then MSYes(Hex0x(StructHash(pp, K))) else MSNo)
  ensures c.digest == (if |Reasons(pp)| == 0 then MSYes(Hex0x(Digest(pp, K))) else MSNo)
  ensures c.signer == (if |Reasons(pp)| == 0 && SigOf(pp, K, S).SigOk? then MSYes(SigAddr(SigOf(pp, K, S))) else MSNo)
  ensures c.matches == (if |Reasons(pp)| == 0 && SigOf(pp, K, S).SigOk? then MBYes(SigAddr(SigOf(pp, K, S)) == SOf(AddrNorm(Prop(pp, U("owner"))))) else MBNo)
  ensures c.recId == (if |Reasons(pp)| == 0 then RecId(pp, ParseSig(pp).emb).id else MINo)
  ensures c.recSrc == (if |Reasons(pp)| == 0 then RecId(pp, ParseSig(pp).emb).src else MSNo)
  ensures c.tyDom == Hex0x(DomTH(K)) && c.tyPerm == Hex0x(PermTH(K)) && c.note == NOTE
{
  c := Compute(pp, K, S);
  StatusProps(pp, K, S);
  ReasonProps(pp, K, S);
  EchoProps(pp, K, S);
  DigestProps(pp, K, S);
  MatchProps(pp, K, S);
}

// ---- Rendering to the tool's output shape ----

function S(s: str): O { OStr(s) }
function F(k: string, v: O): (str, O) { (U(k), v) }
function Strs(s: seq<str>): O { OArr(seq(|s|, i requires 0 <= i < |s| => OStr(s[i]))) }
function Render(c: Core): O {
  OObj([F("verdict", S(StStr(c.status))), F("reasons", Strs(c.reasons)), F("diverging_field", MSO(c.divField)),
    F("domain", OObj([F("name", MSO(c.domName)), F("version", MSO(c.domVersion)), F("chain_id", MSO(c.domChain)), F("verifying_contract", MSO(c.domContract))])),
    F("permit", OObj([F("owner", MSO(c.permOwner)), F("spender", MSO(c.permSpender)), F("value", MSO(c.permValue)), F("nonce", MSO(c.permNonce)), F("deadline", MSO(c.permDeadline))])),
    F("domain_separator", MSO(c.domSep)), F("struct_hash", MSO(c.structHash)), F("digest", MSO(c.digest)), F("recovered_signer", MSO(c.signer)),
    F("recovered_signer_matches_owner", MBO(c.matches)), F("recovery_id", MIO(c.recId)), F("recovery_id_source", MSO(c.recSrc)),
    F("domain_typehash", S(c.tyDom)), F("permit_typehash", S(c.tyPerm)), F("scope_note", S(c.note))])
}
method TwinComputeFull(pp: Opt, K: seq<int> -> seq<int>, S: (seq<int>, seq<int>, seq<int>, int) -> SigOut) returns (o: O)
{
  var c := TwinCompute(pp, K, S);
  o := Render(c);
}

method AssertSpec(pp: Opt, K: seq<int> -> seq<int>, S: (seq<int>, seq<int>, seq<int>, int) -> SigOut) {
  hide *;
  var c := TwinCompute(pp, K, S);
  assert c.status == (if |Reasons(pp)| > 0 then StIndet else if SigOf(pp, K, S).SigFail? then StRecFail else if SigAddr(SigOf(pp, K, S)) == SOf(AddrNorm(Prop(pp, U("owner")))) then StBinds else StNoBind);
  assert c.reasons == (if |Reasons(pp)| > 0 then Reasons(pp) else if SigOf(pp, K, S).SigFail? then [SigMsg(SigOf(pp, K, S))] else []);
  assert c.divField == (if c.status == StNoBind then MSYes(U("owner")) else MSNo);
  assert c.domName == Name(pp) && c.domVersion == Version(pp);
  assert c.domChain == DecMS(U256(Prop(pp, U("chainId")))) && c.domContract == AddrNorm(Prop(pp, U("verifyingContract")));
  assert c.permOwner == AddrNorm(Prop(pp, U("owner"))) && c.permSpender == AddrNorm(Prop(pp, U("spender")));
  assert c.permValue == DecMS(U256(Prop(pp, U("value")))) && c.permNonce == DecMS(U256(Prop(pp, U("nonce")))) && c.permDeadline == DecMS(U256(Prop(pp, U("deadline"))));
  assert c.domSep == (if |Reasons(pp)| == 0 then MSYes(Hex0x(DomSep(pp, K))) else MSNo);
  assert c.structHash == (if |Reasons(pp)| == 0 then MSYes(Hex0x(StructHash(pp, K))) else MSNo);
  assert c.digest == (if |Reasons(pp)| == 0 then MSYes(Hex0x(Digest(pp, K))) else MSNo);
  assert c.signer == (if |Reasons(pp)| == 0 && SigOf(pp, K, S).SigOk? then MSYes(SigAddr(SigOf(pp, K, S))) else MSNo);
  assert c.matches == (if |Reasons(pp)| == 0 && SigOf(pp, K, S).SigOk? then MBYes(SigAddr(SigOf(pp, K, S)) == SOf(AddrNorm(Prop(pp, U("owner"))))) else MBNo);
  assert c.recId == (if |Reasons(pp)| == 0 then RecId(pp, ParseSig(pp).emb).id else MINo);
  assert c.recSrc == (if |Reasons(pp)| == 0 then RecId(pp, ParseSig(pp).emb).src else MSNo);
  assert c.tyDom == Hex0x(DomTH(K)) && c.tyPerm == Hex0x(PermTH(K)) && c.note == NOTE;
}

// ---- Witnesses ----

lemma WitnessParsing()
  ensures Trim(U(" 	")) == [] && Trim(U("  ")) == []
  ensures AddrNorm(JNull) == MSNo && AddrNorm(JMissing) == MSNo && AddrNorm(JNum(0, 0, U("0"))) == MSNo
  ensures U256(JNum(-1, 0, U("-1"))) == MINo && U256(JNaN) == MINo && U256(JInf) == MINo && U256(JNum(15, 1, U("1.5"))) == MINo
  ensures NonNegInt(JNum(42, 0, U("42"))) == MIYes(42) && NonNegInt(JStr(U("7"))) == MIYes(7)
{ }

lemma WitnessRecoveryId()
  ensures RecId(Some(JObj([(U("v"), JNum(27, 0, U("27")))])), MINo).id == MIYes(0)
  ensures RecId(Some(JObj([(U("v"), JNum(27, 0, U("27")))])), MINo).src == MSYes(U("v:v27_28"))
  ensures RecId(Some(JObj([(U("v"), JNum(27, 0, U("27")))])), MINo).reasons == []
  ensures RecId(Some(JObj([(U("yParity"), JNum(1, 0, U("1")))])), MINo) == RecN(MIYes(1), MSYes(U("yParity")), [])
  ensures RecId(Some(JObj([(U("v"), JNum(16941, 0, U("16941"))), (U("chainId"), JNum(8453, 0, U("8453")))])), MINo).id == MIYes(0)
  ensures RecId(Some(JObj([(U("v"), JNum(16941, 0, U("16941"))), (U("chainId"), JNum(8453, 0, U("8453")))])), MINo).src == MSYes(U("v:eip155"))
  ensures RecId(Some(JObj([(U("v"), JNum(16941, 0, U("16941"))), (U("chainId"), JNum(8453, 0, U("8453")))])), MINo).reasons == []
  ensures |RecId(Some(JObj([(U("v"), JNum(30, 0, U("30")))])), MINo).reasons| == 1
  ensures RecId(Some(JObj([])), MINo).id == MINo && |RecId(Some(JObj([])), MINo).reasons| == 1
{
  reveal RecId();
}

lemma WitnessSignatureNotation()
  ensures |ParseSig(Some(JObj([]))).reasons| == 2
  ensures |ParseSig(Some(JObj([(U("signature"), JStr(U("0xdeadbeef")))]))).reasons| == 1
{
  reveal ParseSig();
}

lemma WitnessMissingInputs()
  ensures |Reasons(Some(JObj([])))| == 11
  ensures Reasons(Some(JObj([])))[0] == U("name is required (EIP-712 domain field, never defaulted)")
  ensures Reasons(Some(JObj([])))[10] == U("s is required and must be a 32-byte hex value when signature is not supplied")
{ }
