// Exact model of the x402 signer recovery verifier. It normalizes a caller-supplied 32-byte
// digest, an optional claimed address, the signature and the recovery id, and reports whether
// a signer can be recovered from the digest and signature and whether it equals the claim.
// The signature recovery is a function parameter: the driver supplies the tool's own copy.
// This file proves everything around it.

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
// A JS object parameter; any value that is not an object (null, array, number and so on) gives an empty object.
function Params(pp: Opt): Opt { if pp.Some? && pp.v.JObj? then pp else Some(JObj([])) }
// String.prototype.trim: white space and line terminators.
predicate Space(c: int) { 9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279 }
function TrimL(s: str): str { if |s| > 0 && Space(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: str): str { if |s| > 0 && Space(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: str): str { TrimR(TrimL(s)) }
function NatStr(n: nat): str decreases n { if n < 10 then [48 + n] else NatStr(n / 10) + [48 + n % 10] }
function IntStr(n: int): str { if n < 0 then [45] + NatStr(-n) else NatStr(n) }
function Pow10(k: nat): int { if k == 0 then 1 else 10 * Pow10(k - 1) }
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
function Lower(s: str): str { seq(|s|, i requires 0 <= i < |s| => if 65 <= s[i] <= 90 then s[i] + 32 else s[i]) }
function Strip0x(s: str): str { if |s| >= 2 && s[0] == 48 && (s[1] == 120 || s[1] == 88) then s[2..] else s }
// Hex text to bytes, two characters per byte. Callers pass normalized even-length hex only.
function HexBytes(s: str): seq<int> { seq(|s| / 2, i requires 0 <= i < |s| / 2 => HexVal(s[2 * i]) * 16 + HexVal(s[2 * i + 1])) }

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
// Non-negative safe integer from a finite integer number, a trimmed decimal or 0x-hex string.
// A leading "0X" is not accepted in a string here.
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

// The digest, normalized: lower-case hex without 0x, or null.
function DigestHex(pp1: Opt): MS { var pp := Params(pp1); Hex32Norm(Prop(pp, U("digest"))) }
// The optional claimed address: absent gives null with no reason; null and the empty string give null.
function Claimed(pp1: Opt): MS { var pp := Params(pp1); AddrNorm(Prop(pp, U("claimedFrom"))) }

// Every refusal reason, in the order the tool records them.
function Reasons(pp1: Opt): seq<str> {
  var pp := Params(pp1);
  var cf := Prop(pp, U("claimedFrom"));
  var sp := ParseSig(pp);
  (if Hex32Norm(Prop(pp, U("digest"))).MSNo? then [U("digest is required and must be a 32-byte hex value (the art-590 recomputed EIP-712 digest)")] else [])
  + (if !cf.JMissing? && !cf.JNull? && !(cf.JStr? && |cf.s| == 0) && AddrNorm(cf).MSNo? then [U("claimedFrom, if supplied, must be a 20-byte hex address")] else [])
  + sp.reasons
  + (if sp.r.MSYes? && sp.s.MSYes? then RecId(pp, sp.emb).reasons else [])
}

// ---- signature recovery, around the function parameter ----

// S is the tool's own signature recovery: digest (32 bytes), r (32 bytes), s (32 bytes),
// recovery id (0 or 1) to the recovered lower-case 0x address, or the failure text.
function SigOf(pp1: Opt, S: (seq<int>, seq<int>, seq<int>, int) -> SigOut): SigOut {
  var pp := Params(pp1);
  var sp := ParseSig(pp);
  S(HexBytes(SOf(Hex32Norm(Prop(pp, U("digest"))))), HexBytes(SOf(sp.r)), HexBytes(SOf(sp.s)), IOf(RecId(pp, sp.emb).id))
}

// ---- the core result ----
const NOTE: str := U("Recovers the ECDSA signer address from a caller-supplied EIP-712 digest and signature. Proves that a given address's private key produced a valid signature over the exact digest bytes supplied -- it does not prove the recovered address is who the payload claims signed it (beyond the recovered_signer_matches_claimed_from comparison this node itself performs), that funds moved, that a transfer settled, or that the authorization was ever submitted on-chain. An authorization is not a settlement. Zero network calls; never a facilitator, proxy, or settlement relay.")

datatype Core = Core(status: St, reasons: seq<str>, digest: MS, signer: MS, claimed: MS, matches: MB, recId: MI, recSrc: MS, note: str)

datatype St = StIndet | StRecFail | StRecov
function StStr(s: St): str { match s case StIndet => U("INDETERMINATE") case StRecFail => U("RECOVERY_FAILED") case StRecov => U("SIGNER_RECOVERED") }

opaque function Compute(pp1: Opt, S: (seq<int>, seq<int>, seq<int>, int) -> SigOut): Core {
  var pp := Params(pp1);
  var rs := Reasons(pp);
  var dh := DigestHex(pp);
  var base := Core(StIndet, rs, if dh.MSYes? then MSYes(U("0x") + SOf(dh)) else MSNo, MSNo, Claimed(pp), MBNo, MINo, MSNo, NOTE);
  if |rs| > 0 then base else
  var so := SigOf(pp, S);
  var rec := RecId(pp, ParseSig(pp).emb);
  var dg := MSYes(U("0x") + SOf(dh));
  if so.SigFail? then
    Core(StRecFail, [SigMsg(so)], dg, MSNo, base.claimed, MBNo, rec.id, rec.src, NOTE)
  else
    var m := base.claimed.MSYes? && base.claimed.s == SigAddr(so);
    Core(StRecov, [], dg, MSYes(SigAddr(so)), base.claimed, if base.claimed.MSYes? then MBYes(m) else MBNo, rec.id, rec.src, NOTE)
}

// ---- specification, one group at a time ----

lemma StatusProps(pp: Opt, S: (seq<int>, seq<int>, seq<int>, int) -> SigOut)
  ensures Compute(pp, S).status == (if |Reasons(pp)| > 0 then StIndet else if SigOf(pp, S).SigFail? then StRecFail else StRecov)
  ensures Compute(pp, S).reasons == (if |Reasons(pp)| > 0 then Reasons(pp) else if SigOf(pp, S).SigFail? then [SigMsg(SigOf(pp, S))] else [])
{
  reveal Compute();
}

lemma FieldProps(pp: Opt, S: (seq<int>, seq<int>, seq<int>, int) -> SigOut)
  ensures Compute(pp, S).digest == (if DigestHex(pp).MSYes? then MSYes(U("0x") + SOf(DigestHex(pp))) else MSNo)
  ensures Compute(pp, S).claimed == Claimed(pp)
  ensures Compute(pp, S).signer == (if |Reasons(pp)| == 0 && SigOf(pp, S).SigOk? then MSYes(SigAddr(SigOf(pp, S))) else MSNo)
  ensures Compute(pp, S).matches == (if |Reasons(pp)| == 0 && SigOf(pp, S).SigOk? && Claimed(pp).MSYes? then MBYes(SigAddr(SigOf(pp, S)) == SOf(Claimed(pp))) else MBNo)
  ensures Compute(pp, S).recId == (if |Reasons(pp)| == 0 then RecId(pp, ParseSig(pp).emb).id else MINo)
  ensures Compute(pp, S).recSrc == (if |Reasons(pp)| == 0 then RecId(pp, ParseSig(pp).emb).src else MSNo)
  ensures Compute(pp, S).note == NOTE
{
  reveal Compute();
}

method TwinCompute(pp: Opt, S: (seq<int>, seq<int>, seq<int>, int) -> SigOut) returns (c: Core)
  ensures c.status == (if |Reasons(pp)| > 0 then StIndet else if SigOf(pp, S).SigFail? then StRecFail else StRecov)
  ensures c.reasons == (if |Reasons(pp)| > 0 then Reasons(pp) else if SigOf(pp, S).SigFail? then [SigMsg(SigOf(pp, S))] else [])
  ensures c.digest == (if DigestHex(pp).MSYes? then MSYes(U("0x") + SOf(DigestHex(pp))) else MSNo)
  ensures c.claimed == Claimed(pp)
  ensures c.signer == (if |Reasons(pp)| == 0 && SigOf(pp, S).SigOk? then MSYes(SigAddr(SigOf(pp, S))) else MSNo)
  ensures c.matches == (if |Reasons(pp)| == 0 && SigOf(pp, S).SigOk? && Claimed(pp).MSYes? then MBYes(SigAddr(SigOf(pp, S)) == SOf(Claimed(pp))) else MBNo)
  ensures c.recId == (if |Reasons(pp)| == 0 then RecId(pp, ParseSig(pp).emb).id else MINo)
  ensures c.recSrc == (if |Reasons(pp)| == 0 then RecId(pp, ParseSig(pp).emb).src else MSNo)
  ensures c.note == NOTE
{
  c := Compute(pp, S);
  StatusProps(pp, S);
  FieldProps(pp, S);
}

// ---- Rendering to the tool's output shape ----

function S(s: str): O { OStr(s) }
function F(k: string, v: O): (str, O) { (U(k), v) }
function Strs(s: seq<str>): O { OArr(seq(|s|, i requires 0 <= i < |s| => OStr(s[i]))) }
function Render(c: Core): O {
  OObj([F("verdict", S(StStr(c.status))), F("reasons", Strs(c.reasons)), F("digest", MSO(c.digest)), F("recovered_signer", MSO(c.signer)),
    F("claimed_from", MSO(c.claimed)), F("recovered_signer_matches_claimed_from", MBO(c.matches)), F("recovery_id", MIO(c.recId)),
    F("recovery_id_source", MSO(c.recSrc)), F("scope_note", S(c.note))])
}
method TwinComputeFull(pp: Opt, S: (seq<int>, seq<int>, seq<int>, int) -> SigOut) returns (o: O)
{
  var c := TwinCompute(pp, S);
  o := Render(c);
}

method AssertSpec(pp: Opt, S: (seq<int>, seq<int>, seq<int>, int) -> SigOut) {
  hide *;
  var c := TwinCompute(pp, S);
  assert c.status == (if |Reasons(pp)| > 0 then StIndet else if SigOf(pp, S).SigFail? then StRecFail else StRecov);
  assert c.reasons == (if |Reasons(pp)| > 0 then Reasons(pp) else if SigOf(pp, S).SigFail? then [SigMsg(SigOf(pp, S))] else []);
  assert c.digest == (if DigestHex(pp).MSYes? then MSYes(U("0x") + SOf(DigestHex(pp))) else MSNo);
  assert c.claimed == Claimed(pp);
  assert c.signer == (if |Reasons(pp)| == 0 && SigOf(pp, S).SigOk? then MSYes(SigAddr(SigOf(pp, S))) else MSNo);
  assert c.matches == (if |Reasons(pp)| == 0 && SigOf(pp, S).SigOk? && Claimed(pp).MSYes? then MBYes(SigAddr(SigOf(pp, S)) == SOf(Claimed(pp))) else MBNo);
  assert c.recId == (if |Reasons(pp)| == 0 then RecId(pp, ParseSig(pp).emb).id else MINo);
  assert c.recSrc == (if |Reasons(pp)| == 0 then RecId(pp, ParseSig(pp).emb).src else MSNo);
  assert c.note == NOTE;
}

// ---- Witnesses ----

function SigStub(d: seq<int>, r: seq<int>, s: seq<int>, i: int): SigOut { SigOk(U("0x7e5f4552091a69125d5dfcb7b8c2659029395bdf")) }
function SigStubNone(d: seq<int>, r: seq<int>, s: seq<int>, i: int): SigOut { SigFail(U("signature recovery failed: bad point")) }

lemma WitnessParsing()
  ensures Hex32Norm(JStr(U("0xb5ed"))) == MSNo && Hex32Norm(JMissing) == MSNo && Hex32Norm(JNull) == MSNo
  ensures Hex32Norm(JNum(0, 0, U("0"))) == MSNo
  ensures Claimed(Some(JObj([]))) == MSNo && Claimed(None) == MSNo
{ }

lemma WitnessRecoveryId()
  ensures RecId(Some(JObj([(U("yParity"), JNum(1, 0, U("1")))])), MINo) == RecN(MIYes(1), MSYes(U("yParity")), [])
  ensures RecId(Some(JObj([(U("v"), JNum(16941, 0, U("16941"))), (U("chainId"), JNum(8453, 0, U("8453")))])), MINo).id == MIYes(0)
  ensures RecId(Some(JObj([(U("v"), JNum(16941, 0, U("16941"))), (U("chainId"), JNum(8453, 0, U("8453")))])), MINo).src == MSYes(U("v:eip155"))
  ensures RecId(Some(JObj([])), MIYes(27)).id == MIYes(0) && RecId(Some(JObj([])), MIYes(27)).src == MSYes(U("embedded_in_signature:v27_28"))
  ensures RecId(Some(JObj([(U("v"), JNum(12, 0, U("12")))])), MINo).id == MINo
{
  reveal RecId();
}

lemma WitnessMissingInputs()
  ensures |Reasons(Some(JObj([])))| == 3
  ensures Reasons(Some(JObj([])))[0] == U("digest is required and must be a 32-byte hex value (the art-590 recomputed EIP-712 digest)")
  ensures Reasons(Some(JObj([])))[1] == U("r is required and must be a 32-byte hex value when signature is not supplied")
  ensures Reasons(Some(JObj([])))[2] == U("s is required and must be a 32-byte hex value when signature is not supplied")
{ }
