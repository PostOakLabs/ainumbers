// Exact model of the EIP-7702 authorization tuple decoder. It normalizes chainId, delegate
// address, nonce, signature and recovery id, builds the RLP preimage of the tuple hash, and
// reports whether a signer could be recovered from the signature.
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
function Hex0x(b: seq<int>): str { U("0x") + BytesHex(b) }
function Lower(s: str): str { seq(|s|, i requires 0 <= i < |s| => if 65 <= s[i] <= 90 then s[i] + 32 else s[i]) }
function Strip0x(s: str): str { if |s| >= 2 && s[0] == 48 && (s[1] == 120 || s[1] == 88) then s[2..] else s }
// Hex text to bytes, two characters per byte. Callers pass normalized even-length hex only.
function HexBytes(s: str): seq<int> { seq(|s| / 2, i requires 0 <= i < |s| / 2 => HexVal(s[2 * i]) * 16 + HexVal(s[2 * i + 1])) }
function FlattenSeq(parts: seq<seq<int>>): seq<int> decreases |parts| { if |parts| == 0 then [] else parts[0] + FlattenSeq(parts[1..]) }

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

// Recovery id normalization for EIP-7702: yParity 0/1 wins; else v (when supplied, even as null)
// or the byte embedded in a 65-byte signature: 0/1 raw bit or 27/28 legacy. No EIP-155 branch.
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
  else RecN(MINo, MSNo, [U("v must be 0/1 (raw bit) or 27/28 (legacy); EIP-7702 authorization tuples use yParity, got v=") + IntStr(v.v)])
}

// Every refusal reason, in the order the tool records them.
function Reasons(pp1: Opt): seq<str> {
  var pp := Params(pp1);
  var cv := Prop(pp, U("chainId"));
  var nv := Prop(pp, U("nonce"));
  var sp := ParseSig(pp);
  (if cv.JMissing? || cv.JNull? then [U("chainId is required (0 is valid and means a cross-chain authorization, replayable on any chain per EIP-7702)")] else if NonNegInt(cv).MINo? then [U("chainId must be a non-negative integer, decimal or 0x-hex string")] else [])
  + (if AddrNorm(Prop(pp, U("address"))).MSNo? then [U("address is required and must be a 20-byte hex value (the delegate the EOA is authorizing)")] else [])
  + (if nv.JMissing? || nv.JNull? then [U("nonce is required (a non-negative integer)")] else if NonNegInt(nv).MINo? then [U("nonce must be a non-negative integer, decimal or 0x-hex string")] else [])
  + sp.reasons
  + (if sp.r.MSYes? && sp.s.MSYes? then RecId(pp, sp.emb).reasons else [])
}

// ---- RLP and tuple hash, around the function parameters ----

// Minimal big-endian bytes of a non-negative integer; zero is the empty byte string.
function MinBytes(n: int): seq<int> decreases n { if n <= 0 then [] else if n < 256 then [n] else MinBytes(n / 256) + [n % 256] }
function RlpLen(len: int, offset: int): seq<int> { if len < 56 then [offset + len] else var lb := MinBytes(len); [offset + 55 + |lb|] + lb }
// A single byte below 0x80 is its own encoding; every other byte string gets a length prefix.
function RlpItem(b: seq<int>): seq<int> { if |b| == 1 && b[0] < 0x80 then b else RlpLen(|b|, 128) + b }
function RlpList(items: seq<seq<int>>): seq<int> { var body := FlattenSeq(items); RlpLen(|body|, 192) + body }
// K is keccak-256 over a byte string.
// Authorization tuple hash = K(0x05 || rlp([chain_id, address (20 bytes), nonce])).
function TupleHash(pp1: Opt, K: seq<int> -> seq<int>): seq<int> {
  var pp := Params(pp1);
  var a := SOf(AddrNorm(Prop(pp, U("address"))));
  K([5] + RlpList([RlpItem(MinBytes(IOf(NonNegInt(Prop(pp, U("chainId")))))), RlpItem(HexBytes(if |a| >= 2 then a[2..] else [])), RlpItem(MinBytes(IOf(NonNegInt(Prop(pp, U("nonce"))))))]))
}
// S is the tool's own signature recovery: tuple hash, r (32 bytes), s (32 bytes), recovery id
// (0 or 1) to the recovered lower-case 0x address, or the failure text.
function SigOf(pp1: Opt, K: seq<int> -> seq<int>, S: (seq<int>, seq<int>, seq<int>, int) -> SigOut): SigOut {
  var pp := Params(pp1);
  var sp := ParseSig(pp);
  S(TupleHash(pp, K), HexBytes(SOf(sp.r)), HexBytes(SOf(sp.s)), IOf(RecId(pp, sp.emb).id))
}

// ---- the core result ----
const NOTE: str := U("Recomputes the EIP-7702 authorization-tuple hash from declared (chain_id, address, nonce) fields, recovers the ECDSA signer from the caller-supplied signature, and reports the address the recovered signer is authorizing as its delegate. Proves that a private key produced a valid signature over the exact tuple supplied -- it does NOT judge the delegate contract's code, does not confirm the authorization was ever submitted or applied on-chain, and does not confirm the recovered signer's account nonce matches the declared nonce at any block. An authorization is not a settlement, and a recovered delegate address is not a safety verdict. Zero network calls; never a facilitator, proxy, or settlement relay.")

datatype Core = Core(status: St, reasons: seq<str>, chainId: MI, cross: MB, delegate: MS, nonce: MI, tupleHash: MS, signer: MS, recId: MI, recSrc: MS, note: str)

// cross_chain_authorization: true for chainId 0; on the refusal path null when chainId did not parse, else false.
function RefusalCross(c: MI): MB { if c.MINo? then MBNo else if c.v == 0 then MBYes(true) else MBYes(false) }

datatype St = StIndet | StRecFail | StAuth
function StStr(s: St): str { match s case StIndet => U("INDETERMINATE") case StRecFail => U("RECOVERY_FAILED") case StAuth => U("AUTHORIZATION_RECOVERED") }

opaque function Compute(pp1: Opt, K: seq<int> -> seq<int>, S: (seq<int>, seq<int>, seq<int>, int) -> SigOut): Core {
  var pp := Params(pp1);
  var rs := Reasons(pp);
  var ci := NonNegInt(Prop(pp, U("chainId")));
  var nc := NonNegInt(Prop(pp, U("nonce")));
  var base := Core(StIndet, rs, ci, RefusalCross(ci), AddrNorm(Prop(pp, U("address"))), nc, MSNo, MSNo, MINo, MSNo, NOTE);
  if |rs| > 0 then base else
  var so := SigOf(pp, K, S);
  var rec := RecId(pp, ParseSig(pp).emb);
  var th := MSYes(Hex0x(TupleHash(pp, K)));
  if so.SigFail? then
    Core(StRecFail, [SigMsg(so)], ci, MBYes(ci.v == 0), base.delegate, nc, th, MSNo, rec.id, rec.src, NOTE)
  else
    Core(StAuth, [], ci, MBYes(ci.v == 0), base.delegate, nc, th, MSYes(SigAddr(so)), rec.id, rec.src, NOTE)
}

// ---- specification, one group at a time ----

lemma StatusProps(pp: Opt, K: seq<int> -> seq<int>, S: (seq<int>, seq<int>, seq<int>, int) -> SigOut)
  ensures Compute(pp, K, S).status == (if |Reasons(pp)| > 0 then StIndet else if SigOf(pp, K, S).SigFail? then StRecFail else StAuth)
  ensures Compute(pp, K, S).reasons == (if |Reasons(pp)| > 0 then Reasons(pp) else if SigOf(pp, K, S).SigFail? then [SigMsg(SigOf(pp, K, S))] else [])
{
  reveal Compute();
}

lemma EchoProps(pp: Opt, K: seq<int> -> seq<int>, S: (seq<int>, seq<int>, seq<int>, int) -> SigOut)
  ensures Compute(pp, K, S).chainId == NonNegInt(Prop(pp, U("chainId")))
  ensures Compute(pp, K, S).delegate == AddrNorm(Prop(pp, U("address")))
  ensures Compute(pp, K, S).nonce == NonNegInt(Prop(pp, U("nonce")))
  ensures Compute(pp, K, S).cross == (if NonNegInt(Prop(pp, U("chainId"))).MIYes? && NonNegInt(Prop(pp, U("chainId"))).v == 0 then MBYes(true) else if NonNegInt(Prop(pp, U("chainId"))).MINo? then MBNo else MBYes(false))
  ensures Compute(pp, K, S).note == NOTE
{
  reveal Compute();
}

lemma HashProps(pp: Opt, K: seq<int> -> seq<int>, S: (seq<int>, seq<int>, seq<int>, int) -> SigOut)
  ensures Compute(pp, K, S).tupleHash == (if |Reasons(pp)| == 0 then MSYes(Hex0x(TupleHash(pp, K))) else MSNo)
  ensures Compute(pp, K, S).signer == (if |Reasons(pp)| == 0 && SigOf(pp, K, S).SigOk? then MSYes(SigAddr(SigOf(pp, K, S))) else MSNo)
  ensures Compute(pp, K, S).recId == (if |Reasons(pp)| == 0 then RecId(pp, ParseSig(pp).emb).id else MINo)
  ensures Compute(pp, K, S).recSrc == (if |Reasons(pp)| == 0 then RecId(pp, ParseSig(pp).emb).src else MSNo)
{
  reveal Compute();
}

method TwinCompute(pp: Opt, K: seq<int> -> seq<int>, S: (seq<int>, seq<int>, seq<int>, int) -> SigOut) returns (c: Core)
  ensures c.status == (if |Reasons(pp)| > 0 then StIndet else if SigOf(pp, K, S).SigFail? then StRecFail else StAuth)
  ensures c.reasons == (if |Reasons(pp)| > 0 then Reasons(pp) else if SigOf(pp, K, S).SigFail? then [SigMsg(SigOf(pp, K, S))] else [])
  ensures c.chainId == NonNegInt(Prop(pp, U("chainId")))
  ensures c.delegate == AddrNorm(Prop(pp, U("address")))
  ensures c.nonce == NonNegInt(Prop(pp, U("nonce")))
  ensures c.cross == (if NonNegInt(Prop(pp, U("chainId"))).MIYes? && NonNegInt(Prop(pp, U("chainId"))).v == 0 then MBYes(true) else if NonNegInt(Prop(pp, U("chainId"))).MINo? then MBNo else MBYes(false))
  ensures c.tupleHash == (if |Reasons(pp)| == 0 then MSYes(Hex0x(TupleHash(pp, K))) else MSNo)
  ensures c.signer == (if |Reasons(pp)| == 0 && SigOf(pp, K, S).SigOk? then MSYes(SigAddr(SigOf(pp, K, S))) else MSNo)
  ensures c.recId == (if |Reasons(pp)| == 0 then RecId(pp, ParseSig(pp).emb).id else MINo)
  ensures c.recSrc == (if |Reasons(pp)| == 0 then RecId(pp, ParseSig(pp).emb).src else MSNo)
  ensures c.note == NOTE
{
  c := Compute(pp, K, S);
  StatusProps(pp, K, S);
  EchoProps(pp, K, S);
  HashProps(pp, K, S);
}

// ---- Rendering to the tool's output shape ----

function S(s: str): O { OStr(s) }
function F(k: string, v: O): (str, O) { (U(k), v) }
function Strs(s: seq<str>): O { OArr(seq(|s|, i requires 0 <= i < |s| => OStr(s[i]))) }
function Render(c: Core): O {
  OObj([F("verdict", S(StStr(c.status))), F("reasons", Strs(c.reasons)), F("chain_id", MIO(c.chainId)), F("cross_chain_authorization", MBO(c.cross)),
    F("delegate_address", MSO(c.delegate)), F("nonce", MIO(c.nonce)), F("authorization_tuple_hash", MSO(c.tupleHash)),
    F("recovered_signer", MSO(c.signer)), F("recovery_id", MIO(c.recId)), F("recovery_id_source", MSO(c.recSrc)), F("scope_note", S(c.note))])
}
method TwinComputeFull(pp: Opt, K: seq<int> -> seq<int>, S: (seq<int>, seq<int>, seq<int>, int) -> SigOut) returns (o: O)
{
  var c := TwinCompute(pp, K, S);
  o := Render(c);
}

method AssertSpec(pp: Opt, K: seq<int> -> seq<int>, S: (seq<int>, seq<int>, seq<int>, int) -> SigOut) {
  hide *;
  var c := TwinCompute(pp, K, S);
  assert c.status == (if |Reasons(pp)| > 0 then StIndet else if SigOf(pp, K, S).SigFail? then StRecFail else StAuth);
  assert c.reasons == (if |Reasons(pp)| > 0 then Reasons(pp) else if SigOf(pp, K, S).SigFail? then [SigMsg(SigOf(pp, K, S))] else []);
  assert c.chainId == NonNegInt(Prop(pp, U("chainId")));
  assert c.delegate == AddrNorm(Prop(pp, U("address")));
  assert c.nonce == NonNegInt(Prop(pp, U("nonce")));
  assert c.cross == (if NonNegInt(Prop(pp, U("chainId"))).MIYes? && NonNegInt(Prop(pp, U("chainId"))).v == 0 then MBYes(true) else if NonNegInt(Prop(pp, U("chainId"))).MINo? then MBNo else MBYes(false));
  assert c.tupleHash == (if |Reasons(pp)| == 0 then MSYes(Hex0x(TupleHash(pp, K))) else MSNo);
  assert c.signer == (if |Reasons(pp)| == 0 && SigOf(pp, K, S).SigOk? then MSYes(SigAddr(SigOf(pp, K, S))) else MSNo);
  assert c.recId == (if |Reasons(pp)| == 0 then RecId(pp, ParseSig(pp).emb).id else MINo);
  assert c.recSrc == (if |Reasons(pp)| == 0 then RecId(pp, ParseSig(pp).emb).src else MSNo);
  assert c.note == NOTE;
}

// ---- Witnesses ----

function KZero(b: seq<int>): seq<int> { seq(32, i requires 0 <= i < 32 => 0) }
function SigStub(d: seq<int>, r: seq<int>, s: seq<int>, i: int): SigOut { SigOk(U("0x2c7536e3605d9c16a7a3d7b1898e529396a65c23")) }

lemma WitnessRlp()
  ensures MinBytes(0) == [] && MinBytes(1) == [1] && MinBytes(256) == [1, 0] && MinBytes(8453) == [33, 5]
  ensures RlpLen(1, 128) == [129] && RlpLen(56, 128) == [184, 56]
  ensures RlpItem([5]) == [5] && RlpItem([]) == [128] && RlpItem([128]) == [129, 128] && RlpItem([1, 2]) == [130, 1, 2]
  ensures RlpList([RlpItem(MinBytes(0))]) == [193, 128]
{ }

lemma WitnessParsing()
  ensures NonNegInt(JNum(0, 0, U("0"))) == MIYes(0) && NonNegInt(JNum(8453, 0, U("8453"))) == MIYes(8453)
  ensures NonNegInt(JNull) == MINo && NonNegInt(JMissing) == MINo && NonNegInt(JNaN) == MINo && NonNegInt(JNum(15, 1, U("1.5"))) == MINo
  ensures AddrNorm(JStr(U("0xabcd"))) == MSNo && AddrNorm(JMissing) == MSNo
{ }

lemma WitnessRecoveryId()
  ensures RecId(Some(JObj([(U("yParity"), JNum(1, 0, U("1")))])), MINo) == RecN(MIYes(1), MSYes(U("yParity")), [])
  ensures RecId(Some(JObj([(U("v"), JNum(27, 0, U("27")))])), MINo).id == MIYes(0)
  ensures RecId(Some(JObj([(U("v"), JNum(27, 0, U("27")))])), MINo).src == MSYes(U("v:v27_28"))
  ensures RecId(Some(JObj([(U("v"), JNum(16941, 0, U("16941")))])), MINo).id == MINo && |RecId(Some(JObj([(U("v"), JNum(16941, 0, U("16941")))])), MINo).reasons| == 1
  ensures RecId(Some(JObj([])), MIYes(28)).id == MIYes(1) && RecId(Some(JObj([])), MIYes(28)).src == MSYes(U("embedded_in_signature:v27_28"))
{
  reveal RecId();
}

lemma WitnessMissingInputs()
  ensures |Reasons(Some(JObj([])))| == 5
  ensures Reasons(Some(JObj([])))[0] == U("chainId is required (0 is valid and means a cross-chain authorization, replayable on any chain per EIP-7702)")
  ensures |Reasons(Some(JObj([(U("chainId"), JNull), (U("nonce"), JNull), (U("signature"), JStr(U("0xdeadbeef")))])))| == 4
{ }
