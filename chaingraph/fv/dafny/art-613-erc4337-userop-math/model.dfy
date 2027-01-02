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
const RVersion: string := "entryPointVersion is required and must be one of \"0.6\", \"0.7\", \"0.8\" or \"0.9\" (declared, never inferred -- the supported versions hash different structs and, for v0.6 versus the packed layouts, use different prefund formulas, so a guess silently produces a wrong userOpHash)"
const REntryPoint: string := "entryPoint is required and must be a 20-byte hex address (it is hashed into the userOpHash, so it is never defaulted)"
const RChainId: string := "chainId is required and must be a non-negative uint256 (declared input, never a chain selector and never resolved)"
const RSender: string := "sender is required and must be a 20-byte hex address"
const RNonce: string := "nonce is required and must be a non-negative uint256"
const RInitCode: string := "initCode is required and must be an even-length hex byte string (\"0x\" for none)"
const RCallData: string := "callData is required and must be an even-length hex byte string (\"0x\" for none)"
const RPmData: string := "paymasterAndData is required and must be an even-length hex byte string (\"0x\" for none)"
const RCallGas: string := "callGasLimit is required and must be a non-negative uint256"
const RVerGas: string := "verificationGasLimit is required and must be a non-negative uint256"
const RPreGas: string := "preVerificationGas is required and must be a non-negative uint256"
const RMaxFee: string := "maxFeePerGas is required and must be a non-negative uint256"
const RMaxPrio: string := "maxPriorityFeePerGas is required and must be a non-negative uint256"
const RDelegateBad: string := "eip7702Delegate was supplied but is not a 20-byte hex address"
const RAuthorityBad: string := "eip7702Authority was supplied but is not a 20-byte hex address"
const RDelegateNeeded: string := "initCode carries the EIP-7702 marker under a declared v0.8/v0.9 EntryPoint, so the Eip7702Support initCodeHash override applies and eip7702Delegate is required: the EntryPoint reads the delegate from the sender code, which this kernel never fetches, so it must be declared"
const RVer128: string := "verificationGasLimit exceeds uint128 and cannot be packed into the v0.7 accountGasLimits word"
const RCall128: string := "callGasLimit exceeds uint128 and cannot be packed into the v0.7 accountGasLimits word"
const RFee128: string := "maxFeePerGas exceeds uint128 and cannot be packed into the v0.7 gasFees word"
const RPrio128: string := "maxPriorityFeePerGas exceeds uint128 and cannot be packed into the v0.7 gasFees word"
const RBaseBad: string := "declaredBaseFeePerGas was supplied but is not a non-negative uint256"
const RUsedBad: string := "declaredActualGasUsed was supplied but is not a non-negative uint256"
const RCostBad: string := "declaredActualGasCostWei was supplied but is not a non-negative uint256"
const RL1Bad: string := "declaredL1DataFeeWei was supplied but is not a non-negative uint256"
const RTolBad: string := "reconciliationToleranceWei was supplied but is not a non-negative uint256"
const RPmMagic: string := "paymasterAndData carries the v0.9 paymaster-signature magic with a uint16 length field that would reach before the 52-byte paymasterAndData header; the pinned paymasterDataKeccak reverts on this shape, so no hash is produced"
const Layout06: string := "v0.6 UserOperation -- abi.encode(address sender, uint256 nonce, bytes32 keccak(initCode), bytes32 keccak(callData), uint256 callGasLimit, uint256 verificationGasLimit, uint256 preVerificationGas, uint256 maxFeePerGas, uint256 maxPriorityFeePerGas, bytes32 keccak(paymasterAndData))"
const Layout07: string := "v0.7 PackedUserOperation -- abi.encode(address sender, uint256 nonce, bytes32 keccak(initCode), bytes32 keccak(callData), bytes32 accountGasLimits, uint256 preVerificationGas, bytes32 gasFees, bytes32 keccak(paymasterAndData))"
const LayA: string := " PackedUserOperation -- EIP-712 struct abi.encode(PACKED_USEROP_TYPEHASH, address sender, uint256 nonce, bytes32 initCodeHash"
const LayB: string := ", bytes32 keccak(callData), bytes32 accountGasLimits, uint256 preVerificationGas, bytes32 gasFees, "
const LayC: string := "); userOpHash = keccak256(0x1901 ++ keccak256(EIP712Domain(string name,string version,uint256 chainId,address verifyingContract) with name \"ERC4337\" version \"1\" chainId verifyingContract entryPoint) ++ structHash)"
const OverrideNote: string := " (the Eip7702Support override when initCode carries the 0x7702 marker)"
const PmNote9: string := "bytes32 paymasterDataKeccak(paymasterAndData), which excludes an appended paymaster signature from the hashed bytes"
const PmNote8: string := "bytes32 keccak(paymasterAndData)"
const ShortA: string := " bytes, shorter than the 52-byte v0.7 header that carries paymasterVerificationGasLimit and paymasterPostOpGasLimit. Those two limits are therefore not declared, and the required prefund below omits them -- it is a LOWER BOUND, not the EntryPoint figure."
const BasisEqual: string := "legacy_equal_fee_caps -- maxFeePerGas equals maxPriorityFeePerGas, so the EntryPoint returns maxFeePerGas directly and no basefee is involved"
const BasisBase: string := "declared_base_fee -- min(maxFeePerGas, maxPriorityFeePerGas + declaredBaseFeePerGas), using the CALLER-DECLARED basefee, never a fetched one"
const BasisNone: string := "requires_declared_base_fee -- the fee caps differ, so the price depends on block.basefee, which this kernel never fetches. Supply declaredBaseFeePerGas."
const Formula06: string := "v0.6: (callGasLimit + verificationGasLimit * paymasterMultiplier + preVerificationGas) * maxFeePerGas"
const Formula07: string := ": (verificationGasLimit + callGasLimit + preVerificationGas + paymasterVerificationGasLimit + paymasterPostOpGasLimit) * maxFeePerGas"
const NoteMissing: string := "Reconciliation was not attempted because the inputs above were not declared. This kernel never substitutes a fetched or assumed value for a missing declared one."
const NoteL1: string := "No declaredL1DataFeeWei was supplied, so the recomputed total covers execution gas only. On rollups the charge commonly also includes an L1 data fee, which this kernel NEVER derives -- post-EIP-4844 it depends on the inclusion-time L1 basefee and blob basefee. A positive residual is consistent with an undeclared L1 data fee, and this kernel does not assert which."
const NoteResidual: string := "The declared charge and the charge recomputed from declared inputs differ by more than the declared tolerance. This is a reported difference, not a finding of error: an undeclared fee component, a different effective gas price at inclusion time, or a postOp refund would each produce it."
const PackedType: string := "PackedUserOperation(address sender,uint256 nonce,bytes initCode,bytes callData,bytes32 accountGasLimits,uint256 preVerificationGas,bytes32 gasFees,bytes paymasterAndData)"
const DomainType: string := "EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"

// ---- art-613 compute() ----
// H is keccak-256 over bytes; the four type strings and the domain name and version are ASCII, so U() gives their bytes.
// BigInt arithmetic is Dafny int arithmetic.

datatype Maybe<T> = Nothing | Just(value: T)
const Two128: nat := 0x1_0000_0000_0000_0000_0000_0000_0000_0000
const Uint128Max: nat := 0xffff_ffff_ffff_ffff_ffff_ffff_ffff_ffff
const Uint256Max: nat := 0xffff_ffff_ffff_ffff_ffff_ffff_ffff_ffff_ffff_ffff_ffff_ffff_ffff_ffff_ffff_ffff
type Hash = seq<int> -> seq<int>

// ---- input reading ----
function Nib(c: int): int { if 48 <= c <= 57 then c - 48 else if 97 <= c <= 102 then c - 87 else if 65 <= c <= 70 then c - 55 else -1 }
predicate AllHex(b: str) { forall i | 0 <= i < |b| :: Nib(b[i]) >= 0 }
predicate AllDigits(b: str) { forall i | 0 <= i < |b| :: 48 <= b[i] <= 57 }
function Decode(b: str): seq<int> { seq(|b| / 2, i requires 0 <= i < |b| / 2 => Nib(b[2 * i]) * 16 + Nib(b[2 * i + 1])) }
function HexDigit(d: int): int { if d < 10 then 48 + d else 87 + d }
function HexBare(b: seq<int>): str { seq(2 * |b|, i requires 0 <= i < 2 * |b| => HexDigit(if i % 2 == 0 then b[i / 2] / 16 else b[i / 2] % 16)) }
function Hex(b: seq<int>): str { [48, 120] + HexBare(b) }
function Strip(s: str): str { if |s| >= 2 && s[0] == 48 && (s[1] == 120 || s[1] == 88) then s[2..] else s }
function Lower(s: str): str { seq(|s|, i requires 0 <= i < |s| => if 65 <= s[i] <= 90 then s[i] + 32 else s[i]) }
function Address(v: Opt): Maybe<str> {
  if v.Some? && v.v.JStr? && |Strip(Trim(v.v.s))| == 40 && AllHex(Strip(Trim(v.v.s))) then Just([48, 120] + Lower(Strip(Trim(v.v.s)))) else Nothing
}
function ByteString(v: Opt): Maybe<str> {
  if v.Some? && v.v.JStr? then
    var s := Strip(Trim(v.v.s));
    if AllHex(s) && |s| % 2 == 0 then Just([48, 120] + Lower(s)) else Nothing
  else Nothing
}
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
// A number matches a version when JavaScript prints it that way, a string after trim, lower-casing and one leading v.
function VersionText(v: Opt): str {
  if v.Some? && v.v.JNum? then v.v.t
  else if v.Some? && v.v.JStr? then
    var s := Lower(Trim(v.v.s));
    var u := if |s| > 0 && s[0] == 118 then s[1..] else s;
    if u == U("0.6.0") then U("0.6") else if u == U("0.7.0") then U("0.7") else if u == U("0.8.0") then U("0.8") else if u == U("0.9.0") then U("0.9") else u
  else []
}
function Version(v: Opt): Maybe<nat> {
  var t := VersionText(v);
  if t == U("0.6") then Just(6) else if t == U("0.7") then Just(7) else if t == U("0.8") then Just(8) else if t == U("0.9") then Just(9) else Nothing
}
function VerStr(n: nat): str { U("0.") + NatStr(n) }
predicate Absent(v: Opt) { v.None? || v.v.JNull? }
function Optional(v: Opt): Maybe<nat> { if Absent(v) then Nothing else Uint(v) }
predicate BadOptional(v: Opt) { !Absent(v) && Uint(v).Nothing? }

// ---- bytes ----
function BytesOf(n: nat, k: nat): seq<int> decreases k { if k == 0 then [] else BytesOf(n / 256, k - 1) + [n % 256] }
function Word(n: nat): seq<int> { BytesOf(n, 32) }
function BEValue(b: seq<int>): nat
  requires forall i | 0 <= i < |b| :: 0 <= b[i]
  decreases |b|
{ if |b| == 0 then 0 else BEValue(b[..|b| - 1]) * 256 + b[|b| - 1] }
function Value256(b: seq<int>): nat { if forall i | 0 <= i < |b| :: 0 <= b[i] then BEValue(b) else 0 }
function Pow256(k: nat): nat decreases k { if k == 0 then 1 else 256 * Pow256(k - 1) }
function AddressBytes(a: str): seq<int> { if |a| >= 2 then Decode(a[2..]) else [] }
function AddressWord(a: str): seq<int> { seq(12, _ => 0) + AddressBytes(a) }
function BytesIn(s: str): seq<int> { if |s| >= 2 then Decode(s[2..]) else [] }

const Magic: seq<int> := [0x22, 0xe3, 0x25, 0xa2, 0x97, 0x43, 0x96, 0x56]
predicate Marker7702(b: seq<int>) { |b| >= 2 && b[0] == 0x77 && b[1] == 0x02 && forall i | 2 <= i < |b| && i < 20 :: b[i] == 0 }
// The appended paymaster signature that v0.9 leaves out of the hash.
predicate HasMagic(b: seq<int>) { |b| >= 62 && b[|b| - 8..] == Magic }
function SigLen(b: seq<int>): int { if |b| >= 10 then b[|b| - 10] * 256 + b[|b| - 9] else 0 }
predicate SigTooLong(b: seq<int>) { HasMagic(b) && SigLen(b) > |b| - 62 }
predicate SigExcluded(b: seq<int>) { HasMagic(b) && 0 < SigLen(b) <= |b| - 62 }

datatype Fields = Fields(version: Maybe<nat>, entryPoint: Maybe<str>, chainId: Maybe<nat>, sender: Maybe<str>, nonce: Maybe<nat>,
  initCode: Maybe<str>, callData: Maybe<str>, pmData: Maybe<str>, callGas: Maybe<nat>, verGas: Maybe<nat>, preGas: Maybe<nat>, maxFee: Maybe<nat>, maxPrio: Maybe<nat>,
  delegate: Maybe<str>, delegateBad: bool, authority: Maybe<str>, authorityBad: bool,
  baseFee: Maybe<nat>, baseBad: bool, used: Maybe<nat>, usedBad: bool, cost: Maybe<nat>, costBad: bool, l1: Maybe<nat>, l1Bad: bool, tolerance: nat, toleranceBad: bool)

function P(pp: Opt, k: string): Opt { Prop(pp, U(k)) }
function Read(pp: Opt): Fields {
  var dl := P(pp, "eip7702Delegate");
  var au := P(pp, "eip7702Authority");
  var tol := P(pp, "reconciliationToleranceWei");
  Fields(Version(P(pp, "entryPointVersion")), Address(P(pp, "entryPoint")), Uint(P(pp, "chainId")), Address(P(pp, "sender")), Uint(P(pp, "nonce")),
    ByteString(P(pp, "initCode")), ByteString(P(pp, "callData")), ByteString(P(pp, "paymasterAndData")),
    Uint(P(pp, "callGasLimit")), Uint(P(pp, "verificationGasLimit")), Uint(P(pp, "preVerificationGas")), Uint(P(pp, "maxFeePerGas")), Uint(P(pp, "maxPriorityFeePerGas")),
    Address(dl), !Absent(dl) && Address(dl).Nothing?, Address(au), !Absent(au) && Address(au).Nothing?,
    Optional(P(pp, "declaredBaseFeePerGas")), BadOptional(P(pp, "declaredBaseFeePerGas")),
    Optional(P(pp, "declaredActualGasUsed")), BadOptional(P(pp, "declaredActualGasUsed")),
    Optional(P(pp, "declaredActualGasCostWei")), BadOptional(P(pp, "declaredActualGasCostWei")),
    Optional(P(pp, "declaredL1DataFeeWei")), BadOptional(P(pp, "declaredL1DataFeeWei")),
    if Absent(tol) || Uint(tol).Nothing? then 0 else Uint(tol).value, BadOptional(tol))
}
predicate Packs(v: Maybe<nat>) { v == Just(7) || v == Just(8) || v == Just(9) }
predicate Typed(v: Maybe<nat>) { v == Just(8) || v == Just(9) }
predicate Is7702(f: Fields) { f.initCode.Just? && Marker7702(BytesIn(f.initCode.value)) }
predicate Applies(f: Fields) { Typed(f.version) && Is7702(f) }
predicate Over(v: Maybe<nat>) { v.Just? && v.value > Uint128Max }
function When(b: bool, s: string): seq<str> { if b then [U(s)] else [] }
function Reasons(f: Fields): seq<str> {
  When(f.version.Nothing?, RVersion) + When(f.entryPoint.Nothing?, REntryPoint) + When(f.chainId.Nothing?, RChainId) + When(f.sender.Nothing?, RSender)
  + When(f.nonce.Nothing?, RNonce) + When(f.initCode.Nothing?, RInitCode) + When(f.callData.Nothing?, RCallData) + When(f.pmData.Nothing?, RPmData)
  + When(f.callGas.Nothing?, RCallGas) + When(f.verGas.Nothing?, RVerGas) + When(f.preGas.Nothing?, RPreGas) + When(f.maxFee.Nothing?, RMaxFee) + When(f.maxPrio.Nothing?, RMaxPrio)
  + When(f.delegateBad, RDelegateBad) + When(f.authorityBad, RAuthorityBad) + When(Applies(f) && f.delegate.Nothing?, RDelegateNeeded)
  + When(f.version == Just(9) && f.pmData.Just? && SigTooLong(BytesIn(f.pmData.value)), RPmMagic)
  + When(Packs(f.version) && Over(f.verGas), RVer128) + When(Packs(f.version) && Over(f.callGas), RCall128)
  + When(Packs(f.version) && Over(f.maxFee), RFee128) + When(Packs(f.version) && Over(f.maxPrio), RPrio128)
  + When(f.baseBad, RBaseBad) + When(f.usedBad, RUsedBad) + When(f.costBad, RCostBad) + When(f.l1Bad, RL1Bad) + When(f.toleranceBad, RTolBad)
}
predicate Present(f: Fields) {
  f.version.Just? && f.entryPoint.Just? && f.chainId.Just? && f.sender.Just? && f.nonce.Just? && f.initCode.Just? && f.callData.Just? && f.pmData.Just?
  && f.callGas.Just? && f.verGas.Just? && f.preGas.Just? && f.maxFee.Just? && f.maxPrio.Just?
}
predicate Accepted(f: Fields) {
  Present(f) && !f.delegateBad && !f.authorityBad && !(Applies(f) && f.delegate.Nothing?)
  && !(f.version == Just(9) && SigTooLong(BytesIn(f.pmData.value)))
  && (Packs(f.version) ==> f.verGas.value <= Uint128Max && f.callGas.value <= Uint128Max && f.maxFee.value <= Uint128Max && f.maxPrio.value <= Uint128Max)
  && !f.baseBad && !f.usedBad && !f.costBad && !f.l1Bad && !f.toleranceBad
}

// ---- hashing ----
function Packed2(hi: nat, lo: nat): seq<int> { Word(hi * Two128 + lo) }
function InitHash(f: Fields, H: Hash): seq<int>
  requires Accepted(f)
{
  var b := BytesIn(f.initCode.value);
  if Applies(f) then (if |b| <= 20 then H(AddressBytes(f.delegate.value)) else H(AddressBytes(f.delegate.value) + b[20..])) else H(b)
}
function PmHash(f: Fields, H: Hash): seq<int>
  requires Accepted(f)
{
  var b := BytesIn(f.pmData.value);
  if f.version == Just(9) && SigExcluded(b) then H(b[..|b| - (SigLen(b) + 10)] + Magic) else H(b)
}
function Separator(f: Fields, H: Hash): seq<int>
  requires Accepted(f)
{ H(H(U(DomainType)) + H(U("ERC4337")) + H(U("1")) + Word(f.chainId.value) + AddressWord(f.entryPoint.value)) }
function PackedBytes(f: Fields, H: Hash): seq<int>
  requires Accepted(f)
{
  var s := AddressWord(f.sender.value) + Word(f.nonce.value);
  var call := H(BytesIn(f.callData.value));
  if f.version == Just(6) then
    s + H(BytesIn(f.initCode.value)) + call + Word(f.callGas.value) + Word(f.verGas.value) + Word(f.preGas.value) + Word(f.maxFee.value) + Word(f.maxPrio.value) + H(BytesIn(f.pmData.value))
  else if f.version == Just(7) then
    s + H(BytesIn(f.initCode.value)) + call + Packed2(f.verGas.value, f.callGas.value) + Word(f.preGas.value) + Packed2(f.maxPrio.value, f.maxFee.value) + H(BytesIn(f.pmData.value))
  else
    H(U(PackedType)) + s + InitHash(f, H) + call + Packed2(f.verGas.value, f.callGas.value) + Word(f.preGas.value) + Packed2(f.maxPrio.value, f.maxFee.value) + PmHash(f, H)
}
function OpHash(f: Fields, H: Hash): seq<int>
  requires Accepted(f)
{
  if f.version == Just(6) || f.version == Just(7) then H(H(PackedBytes(f, H)) + AddressWord(f.entryPoint.value) + Word(f.chainId.value))
  else H([0x19, 0x01] + Separator(f, H) + H(PackedBytes(f, H)))
}

// ---- gas and reconciliation ----
datatype Gas = Gas(required: nat, prefund: nat, pmVer: Maybe<nat>, pmPost: Maybe<nat>, short: bool, price: Maybe<nat>)
function Mul(a: nat, b: nat): nat { a * b }
function Or0(m: Maybe<nat>): nat { if m.Just? then m.value else 0 }
function GasOf(f: Fields): Gas
  requires Accepted(f)
{
  var b := BytesIn(f.pmData.value);
  var has := |b| > 0;
  var read := f.version != Just(6) && has && |b| >= 52;
  var v: Maybe<nat> := if read then Just(Value256(b[20..36])) else Nothing;
  var p: Maybe<nat> := if read then Just(Value256(b[36..52])) else Nothing;
  var req: nat := if f.version == Just(6) then f.callGas.value + Mul(f.verGas.value, if has then 3 else 1) + f.preGas.value
    else f.verGas.value + f.callGas.value + f.preGas.value + Or0(v) + Or0(p);
  var price: Maybe<nat> := if f.maxFee.value == f.maxPrio.value then f.maxFee
    else if f.baseFee.Just? then Just(if f.maxPrio.value + f.baseFee.value < f.maxFee.value then f.maxPrio.value + f.baseFee.value else f.maxFee.value)
    else Nothing;
  Gas(req, Mul(req, f.maxFee.value), v, p, f.version != Just(6) && has && |b| < 52, price)
}
datatype Rec = NotAttempted(noUsed: bool, noCost: bool, noPrice: bool) | Done(execution: nat, total: nat, residual: int, ok: bool)
function Reconcile(f: Fields, price: Maybe<nat>): Rec {
  if f.used.Nothing? || f.cost.Nothing? || price.Nothing? then NotAttempted(f.used.Nothing?, f.cost.Nothing?, price.Nothing?)
  else
    var e := Mul(f.used.value, price.value);
    var t := e + Or0(f.l1);
    var r := f.cost.value - t;
    Done(e, t, r, (if r < 0 then -r else r) <= f.tolerance)
}
function Canonical(v: Maybe<nat>): Maybe<str> {
  if v == Just(6) then Just(U("0x5ff137d4b0fdcd49dca30c7cf57e578a026d2789")) else if v == Just(7) then Just(U("0x0000000071727de22e5e9d8baf0edac6f37da032")) else Nothing
}
datatype Flag = Recomputed | VersionFlag(n: nat) | NonCanonical | OverrideApplied | OverrideNot | SignatureExcluded | Unexplained | Reconciled
function Flags(f: Fields, r: Rec): seq<Flag>
  requires Accepted(f)
{
  [Recomputed, VersionFlag(f.version.value)]
  + (if Canonical(f.version).Just? && f.entryPoint != Canonical(f.version) then [NonCanonical] else [])
  + (if Applies(f) then [OverrideApplied] else if Typed(f.version) && !Is7702(f) then [OverrideNot] else [])
  + (if f.version == Just(9) && SigExcluded(BytesIn(f.pmData.value)) then [SignatureExcluded] else [])
  + (if r.Done? && !r.ok then [Unexplained] else [])
  + (if r.Done? && r.ok then [Reconciled] else [])
}

datatype Out = Refused(fields: Fields, reasons: seq<str>)
  | Computed(fields: Fields, initHash: seq<int>, pmHash: seq<int>, packedHash: seq<int>, opHash: seq<int>, gas: Gas, rec: Rec, flags: seq<Flag>)
function Compute(pp: Opt, H: Hash): Out {
  var f := Read(pp);
  if |Reasons(f)| > 0 || !Accepted(f) then Refused(f, Reasons(f))
  else
    var g := GasOf(f);
    var r := Reconcile(f, g.price);
    Computed(f, InitHash(f, H), PmHash(f, H), H(PackedBytes(f, H)), OpHash(f, H), g, r, Flags(f, r))
}

// ---- output layout ----
function OS(m: Maybe<str>): O { if m.Just? then OStr(m.value) else ONull }
function Dec(m: Maybe<nat>): O { if m.Just? then OStr(NatStr(m.value)) else ONull }
function D(n: int): O { OStr(IntStr(n)) }
function S(s: string): O { OStr(U(s)) }
function Strs(s: seq<str>): O { OArr(MapO((x: str) => OStr(x), s)) }
function EntryPointEcho(f: Fields): O {
  var c := if f.version.Just? then Canonical(f.version) else Nothing;
  OObj([(U("declared_version"), if f.version.Just? then OStr(VerStr(f.version.value)) else ONull), (U("address"), OS(f.entryPoint)),
    (U("canonical_address_for_declared_version"), OS(c)),
    (U("address_matches_canonical"), if f.entryPoint.Just? && c.Just? then OBool(f.entryPoint.value == c.value) else ONull)])
}
function UserOpEcho(f: Fields): O {
  OObj([(U("sender"), OS(f.sender)), (U("nonce"), Dec(f.nonce)), (U("init_code"), OS(f.initCode)), (U("call_data"), OS(f.callData)), (U("paymaster_and_data"), OS(f.pmData)),
    (U("call_gas_limit"), Dec(f.callGas)), (U("verification_gas_limit"), Dec(f.verGas)), (U("pre_verification_gas"), Dec(f.preGas)),
    (U("max_fee_per_gas"), Dec(f.maxFee)), (U("max_priority_fee_per_gas"), Dec(f.maxPrio))])
}
function PackedWords(f: Fields): O
  requires Accepted(f)
{
  var v := f.version.value;
  var agl := if Packs(f.version) then OStr(Hex(Packed2(f.verGas.value, f.callGas.value))) else ONull;
  var fees := if Packs(f.version) then OStr(Hex(Packed2(f.maxPrio.value, f.maxFee.value))) else ONull;
  var layout := if v == 6 then U(Layout06) else if v == 7 then U(Layout07)
    else U("v") + VerStr(v) + U(LayA) + U(OverrideNote) + U(LayB) + U(if v == 9 then PmNote9 else PmNote8) + U(LayC);
  OObj([(U("layout"), OStr(layout)), (U("word_count"), OInt(if v == 6 then 10 else if v == 7 then 8 else 9)), (U("account_gas_limits"), agl), (U("gas_fees"), fees)])
}
function GasOut(f: Fields, g: Gas): O
  requires Accepted(f)
{
  var b := BytesIn(f.pmData.value);
  var v := f.version.value;
  OObj([(U("entry_point_version"), OStr(VerStr(v))), (U("required_gas"), D(g.required)), (U("required_prefund_wei"), D(g.prefund)),
    (U("prefund_formula"), if v == 6 then S(Formula06) else OStr(U("v") + VerStr(v) + U(Formula07))),
    (U("paymaster_present"), OBool(|b| > 0)), (U("paymaster_address"), if |b| >= 20 then OStr(Hex(b[..20])) else ONull),
    (U("paymaster_multiplier_applied"), if v == 6 then S(if |b| > 0 then "3" else "1") else ONull),
    (U("paymaster_verification_gas_limit"), Dec(g.pmVer)), (U("paymaster_post_op_gas_limit"), Dec(g.pmPost)),
    (U("paymaster_fields_note"), if g.short then OStr(U("paymasterAndData is ") + NatStr(|b|) + U(ShortA)) else ONull),
    (U("declared_base_fee_per_gas"), Dec(f.baseFee)), (U("effective_gas_price_wei"), Dec(g.price)),
    (U("effective_gas_price_basis"), if f.maxFee.value == f.maxPrio.value then S(BasisEqual) else if f.baseFee.Just? then S(BasisBase) else S(BasisNone))])
}
function RecOut(f: Fields, r: Rec): O {
  match r
  case NotAttempted(a, b, c) =>
    OObj([(U("status"), S("NOT_ATTEMPTED")),
      (U("missing_declared_inputs"), Strs(When(a, "declaredActualGasUsed") + When(b, "declaredActualGasCostWei") + When(c, "an effective gas price (supply declaredBaseFeePerGas)"))),
      (U("declared_actual_gas_used"), Dec(f.used)), (U("declared_actual_gas_cost_wei"), Dec(f.cost)), (U("declared_l1_data_fee_wei"), Dec(f.l1)),
      (U("recomputed_execution_cost_wei"), ONull), (U("recomputed_total_charge_wei"), ONull), (U("residual_wei"), ONull), (U("tolerance_wei"), D(f.tolerance)),
      (U("notes"), Strs([U(NoteMissing)]))])
  case Done(e, t, res, ok) =>
    OObj([(U("status"), S(if ok then "RECONCILED" else "RESIDUAL_UNEXPLAINED")), (U("missing_declared_inputs"), OArr([])),
      (U("declared_actual_gas_used"), Dec(f.used)), (U("declared_actual_gas_cost_wei"), Dec(f.cost)), (U("declared_l1_data_fee_wei"), Dec(f.l1)),
      (U("recomputed_execution_cost_wei"), D(e)), (U("recomputed_total_charge_wei"), D(t)), (U("residual_wei"), D(res)), (U("tolerance_wei"), D(f.tolerance)),
      (U("notes"), Strs(When(f.l1.Nothing?, NoteL1) + When(!ok, NoteResidual)))])
}
function FlagStr(x: Flag): str {
  match x
  case Recomputed => U("ERC4337_USEROP_RECOMPUTED")
  case VersionFlag(n) => U("ERC4337_ENTRYPOINT_V0_") + NatStr(n)
  case NonCanonical => U("ERC4337_ENTRYPOINT_ADDRESS_NON_CANONICAL")
  case OverrideApplied => U("ERC4337_EIP7702_INITCODE_OVERRIDE_APPLIED")
  case OverrideNot => U("ERC4337_EIP7702_INITCODE_OVERRIDE_NOT_APPLIED")
  case SignatureExcluded => U("ERC4337_V09_PAYMASTER_SIGNATURE_EXCLUDED_FROM_HASH")
  case Unexplained => U("ERC4337_PAYMASTER_RESIDUAL_UNEXPLAINED")
  case Reconciled => U("ERC4337_PAYMASTER_RECONCILED")
}
function Render(pp: Opt, H: Hash): O {
  match Compute(pp, H)
  case Refused(f, reasons) =>
    OObj([(U("verdict"), S("INDETERMINATE")), (U("reasons"), Strs(reasons)), (U("entry_point"), EntryPointEcho(f)), (U("chain_id"), Dec(f.chainId)), (U("user_op"), UserOpEcho(f)),
      (U("packed_words"), ONull), (U("field_hashes"), ONull), (U("packed_user_op_hash"), ONull), (U("user_op_hash"), ONull), (U("eip7702_delegate_bound"), ONull),
      (U("sender_matches_declared_authority"), ONull), (U("gas_accounting"), ONull), (U("paymaster_reconciliation"), ONull),
      (U("compliance_flags"), Strs([U("ERC4337_USEROP_INDETERMINATE"), U("ERC4337_MALFORMED_INPUT")]))])
  case Computed(f, init, pm, packed, op, g, r, flags) =>
    if !Accepted(f) then ONull else
    OObj([(U("verdict"), S("USEROP_RECOMPUTED")), (U("reasons"), OArr([])), (U("entry_point"), EntryPointEcho(f)), (U("chain_id"), Dec(f.chainId)), (U("user_op"), UserOpEcho(f)),
      (U("packed_words"), PackedWords(f)),
      (U("field_hashes"), OObj([(U("init_code_hash"), OStr(Hex(init))), (U("call_data_hash"), OStr(Hex(H(BytesIn(f.callData.value))))), (U("paymaster_and_data_hash"), OStr(Hex(pm)))])),
      (U("packed_user_op_hash"), OStr(Hex(packed))), (U("user_op_hash"), OStr(Hex(op))), (U("eip7702_delegate_bound"), if Applies(f) then OS(f.delegate) else ONull),
      (U("sender_matches_declared_authority"), if f.authority.Just? then OBool(f.sender == f.authority) else ONull),
      (U("gas_accounting"), GasOut(f, g)), (U("paymaster_reconciliation"), RecOut(f, r)),
      (U("compliance_flags"), Strs(seq(|flags|, i requires 0 <= i < |flags| => FlagStr(flags[i]))))])
}

// ---- Specification ----
lemma ReasonsIff(f: Fields)
  ensures Reasons(f) == [] <==> Accepted(f)
{
}
lemma Join128(hi: nat, lo: nat, k: nat)
  requires lo < Pow256(k)
  ensures BytesOf(hi * Pow256(k) + lo, 16 + k) == BytesOf(hi, 16) + BytesOf(lo, k)
  decreases k
{
  if k == 0 {
    assert hi * 1 + 0 == hi;
  } else {
    var p := Pow256(k - 1);
    var n := hi * Pow256(k) + lo;
    assert Pow256(k) == 256 * p;
    assert hi * (256 * p) == 256 * (hi * p);
    assert n == 256 * (hi * p) + lo;
    assert n / 256 == hi * p + lo / 256;
    assert n % 256 == lo % 256;
    Join128(hi, lo / 256, k - 1);
  }
}
lemma Pow16()
  ensures Pow256(16) == Two128
{
  assert Pow256(4) == 0x1_0000_0000;
  assert Pow256(8) == 0x1_0000_0000_0000_0000;
  assert Pow256(12) == 0x1_0000_0000_0000_0000_0000_0000;
}
lemma PackedIsHiLo(hi: nat, lo: nat)
  requires lo <= Uint128Max
  ensures Packed2(hi, lo) == BytesOf(hi, 16) + BytesOf(lo, 16)
{
  Pow16();
  Join128(hi, lo, 16);
}
// The first 16 bytes of a packed word are the high value and the last 16 the low one.
ghost predicate HiLo(w: seq<int>, hi: nat, lo: nat) { w == BytesOf(hi, 16) + BytesOf(lo, 16) }

lemma HashFacts(o: Out, pp: Opt, H: Hash)
  requires o == Compute(pp, H)
  ensures o.Computed? && o.fields.version == Just(6) ==> o.packedHash == H(AddressWord(o.fields.sender.value) + Word(o.fields.nonce.value) + H(BytesIn(o.fields.initCode.value)) + H(BytesIn(o.fields.callData.value)) + Word(o.fields.callGas.value) + Word(o.fields.verGas.value) + Word(o.fields.preGas.value) + Word(o.fields.maxFee.value) + Word(o.fields.maxPrio.value) + H(BytesIn(o.fields.pmData.value)))
  ensures o.Computed? && o.fields.version == Just(7) ==> o.packedHash == H(AddressWord(o.fields.sender.value) + Word(o.fields.nonce.value) + H(BytesIn(o.fields.initCode.value)) + H(BytesIn(o.fields.callData.value)) + Packed2(o.fields.verGas.value, o.fields.callGas.value) + Word(o.fields.preGas.value) + Packed2(o.fields.maxPrio.value, o.fields.maxFee.value) + H(BytesIn(o.fields.pmData.value)))
  ensures o.Computed? && Typed(o.fields.version) ==> o.packedHash == H(H(U(PackedType)) + AddressWord(o.fields.sender.value) + Word(o.fields.nonce.value) + o.initHash + H(BytesIn(o.fields.callData.value)) + Packed2(o.fields.verGas.value, o.fields.callGas.value) + Word(o.fields.preGas.value) + Packed2(o.fields.maxPrio.value, o.fields.maxFee.value) + o.pmHash)
  ensures o.Computed? && !Typed(o.fields.version) ==> o.opHash == H(o.packedHash + AddressWord(o.fields.entryPoint.value) + Word(o.fields.chainId.value))
  ensures o.Computed? && Typed(o.fields.version) ==> o.opHash == H([0x19, 0x01] + H(H(U(DomainType)) + H(U("ERC4337")) + H(U("1")) + Word(o.fields.chainId.value) + AddressWord(o.fields.entryPoint.value)) + o.packedHash)
  ensures o.Computed? && !Typed(o.fields.version) ==> o.initHash == H(BytesIn(o.fields.initCode.value))
  ensures o.Computed? && !Applies(o.fields) ==> o.initHash == H(BytesIn(o.fields.initCode.value))
  ensures o.Computed? && Applies(o.fields) && |BytesIn(o.fields.initCode.value)| <= 20 ==> o.initHash == H(AddressBytes(o.fields.delegate.value))
  ensures o.Computed? && Applies(o.fields) && |BytesIn(o.fields.initCode.value)| > 20 ==> o.initHash == H(AddressBytes(o.fields.delegate.value) + BytesIn(o.fields.initCode.value)[20..])
  ensures o.Computed? && !(o.fields.version == Just(9) && SigExcluded(BytesIn(o.fields.pmData.value))) ==> o.pmHash == H(BytesIn(o.fields.pmData.value))
  ensures o.Computed? && o.fields.version == Just(9) && SigExcluded(BytesIn(o.fields.pmData.value)) ==> o.pmHash == H(BytesIn(o.fields.pmData.value)[..|BytesIn(o.fields.pmData.value)| - 10 - SigLen(BytesIn(o.fields.pmData.value))] + Magic)
{
  ReasonsIff(Read(pp));
  if o.Computed? && Typed(o.fields.version) {
    var f := o.fields;
    assert PackedBytes(f, H) == H(U(PackedType)) + AddressWord(f.sender.value) + Word(f.nonce.value) + o.initHash + H(BytesIn(f.callData.value)) + Packed2(f.verGas.value, f.callGas.value) + Word(f.preGas.value) + Packed2(f.maxPrio.value, f.maxFee.value) + o.pmHash;
  }
}
lemma GasFacts(o: Out, pp: Opt, H: Hash)
  requires o == Compute(pp, H)
  ensures o.Computed? && o.fields.version == Just(6) && |BytesIn(o.fields.pmData.value)| == 0 ==> o.gas.required == o.fields.callGas.value + o.fields.verGas.value + o.fields.preGas.value
  ensures o.Computed? && o.fields.version == Just(6) && |BytesIn(o.fields.pmData.value)| > 0 ==> o.gas.required == o.fields.callGas.value + 3 * o.fields.verGas.value + o.fields.preGas.value
  ensures o.Computed? && Packs(o.fields.version) && |BytesIn(o.fields.pmData.value)| >= 52 ==> o.gas.pmVer == Just(Value256(BytesIn(o.fields.pmData.value)[20..36])) && o.gas.pmPost == Just(Value256(BytesIn(o.fields.pmData.value)[36..52])) && o.gas.required == o.fields.verGas.value + o.fields.callGas.value + o.fields.preGas.value + o.gas.pmVer.value + o.gas.pmPost.value
  ensures o.Computed? && Packs(o.fields.version) && |BytesIn(o.fields.pmData.value)| < 52 ==> o.gas.pmVer.Nothing? && o.gas.pmPost.Nothing? && o.gas.required == o.fields.verGas.value + o.fields.callGas.value + o.fields.preGas.value
  ensures o.Computed? ==> (o.gas.short <==> Packs(o.fields.version) && 0 < |BytesIn(o.fields.pmData.value)| < 52)
  ensures o.Computed? ==> o.gas.prefund == o.gas.required * o.fields.maxFee.value
  ensures o.Computed? && o.fields.maxFee == o.fields.maxPrio ==> o.gas.price == o.fields.maxFee
  ensures o.Computed? && o.fields.maxFee != o.fields.maxPrio && o.fields.baseFee.Just? ==> o.gas.price.Just? && o.gas.price.value <= o.fields.maxFee.value && o.gas.price.value <= o.fields.maxPrio.value + o.fields.baseFee.value && (o.gas.price.value == o.fields.maxFee.value || o.gas.price.value == o.fields.maxPrio.value + o.fields.baseFee.value)
  ensures o.Computed? && o.fields.maxFee != o.fields.maxPrio && o.fields.baseFee.Nothing? ==> o.gas.price.Nothing?
  ensures o.Computed? ==> (o.rec.Done? <==> o.fields.used.Just? && o.fields.cost.Just? && o.gas.price.Just?)
  ensures o.Computed? && o.rec.Done? ==> o.rec.execution == o.fields.used.value * o.gas.price.value && o.rec.total == o.rec.execution + Or0(o.fields.l1) && o.rec.residual == o.fields.cost.value - o.rec.total
  ensures o.Computed? && o.rec.Done? ==> (o.rec.ok <==> -(o.fields.tolerance as int) <= o.rec.residual <= o.fields.tolerance as int)
  ensures o.Computed? ==> (NonCanonical in o.flags <==> (o.fields.version == Just(6) || o.fields.version == Just(7)) && o.fields.entryPoint != Canonical(o.fields.version))
  ensures o.Computed? ==> o.flags == Flags(o.fields, o.rec)
{
  ReasonsIff(Read(pp));
}
lemma InputFacts(o: Out, pp: Opt, H: Hash)
  requires o == Compute(pp, H)
  ensures o.Computed? <==> Accepted(Read(pp))
  ensures o.fields == Read(pp)
  ensures o.Refused? ==> o.reasons == Reasons(Read(pp)) && |o.reasons| > 0
  ensures o.Computed? && Packs(o.fields.version) ==> HiLo(Packed2(o.fields.verGas.value, o.fields.callGas.value), o.fields.verGas.value, o.fields.callGas.value) && HiLo(Packed2(o.fields.maxPrio.value, o.fields.maxFee.value), o.fields.maxPrio.value, o.fields.maxFee.value)
{
  ReasonsIff(Read(pp));
  if o.Computed? && Packs(o.fields.version) {
    PackedIsHiLo(o.fields.verGas.value, o.fields.callGas.value);
    PackedIsHiLo(o.fields.maxPrio.value, o.fields.maxFee.value);
  }
}
method TwinCompute(pp: Opt, H: Hash) returns (o: Out)
  ensures o.Computed? <==> Accepted(Read(pp))
  ensures o.fields == Read(pp)
  ensures o.Refused? ==> o.reasons == Reasons(Read(pp)) && |o.reasons| > 0
  ensures o.Computed? && o.fields.version == Just(6) ==> o.packedHash == H(AddressWord(o.fields.sender.value) + Word(o.fields.nonce.value) + H(BytesIn(o.fields.initCode.value)) + H(BytesIn(o.fields.callData.value)) + Word(o.fields.callGas.value) + Word(o.fields.verGas.value) + Word(o.fields.preGas.value) + Word(o.fields.maxFee.value) + Word(o.fields.maxPrio.value) + H(BytesIn(o.fields.pmData.value)))
  ensures o.Computed? && o.fields.version == Just(7) ==> o.packedHash == H(AddressWord(o.fields.sender.value) + Word(o.fields.nonce.value) + H(BytesIn(o.fields.initCode.value)) + H(BytesIn(o.fields.callData.value)) + Packed2(o.fields.verGas.value, o.fields.callGas.value) + Word(o.fields.preGas.value) + Packed2(o.fields.maxPrio.value, o.fields.maxFee.value) + H(BytesIn(o.fields.pmData.value)))
  ensures o.Computed? && Typed(o.fields.version) ==> o.packedHash == H(H(U(PackedType)) + AddressWord(o.fields.sender.value) + Word(o.fields.nonce.value) + o.initHash + H(BytesIn(o.fields.callData.value)) + Packed2(o.fields.verGas.value, o.fields.callGas.value) + Word(o.fields.preGas.value) + Packed2(o.fields.maxPrio.value, o.fields.maxFee.value) + o.pmHash)
  ensures o.Computed? && !Typed(o.fields.version) ==> o.opHash == H(o.packedHash + AddressWord(o.fields.entryPoint.value) + Word(o.fields.chainId.value))
  ensures o.Computed? && Typed(o.fields.version) ==> o.opHash == H([0x19, 0x01] + H(H(U(DomainType)) + H(U("ERC4337")) + H(U("1")) + Word(o.fields.chainId.value) + AddressWord(o.fields.entryPoint.value)) + o.packedHash)
  ensures o.Computed? && Packs(o.fields.version) ==> HiLo(Packed2(o.fields.verGas.value, o.fields.callGas.value), o.fields.verGas.value, o.fields.callGas.value) && HiLo(Packed2(o.fields.maxPrio.value, o.fields.maxFee.value), o.fields.maxPrio.value, o.fields.maxFee.value)
  ensures o.Computed? && !Typed(o.fields.version) ==> o.initHash == H(BytesIn(o.fields.initCode.value))
  ensures o.Computed? && !Applies(o.fields) ==> o.initHash == H(BytesIn(o.fields.initCode.value))
  ensures o.Computed? && Applies(o.fields) && |BytesIn(o.fields.initCode.value)| <= 20 ==> o.initHash == H(AddressBytes(o.fields.delegate.value))
  ensures o.Computed? && Applies(o.fields) && |BytesIn(o.fields.initCode.value)| > 20 ==> o.initHash == H(AddressBytes(o.fields.delegate.value) + BytesIn(o.fields.initCode.value)[20..])
  ensures o.Computed? && !(o.fields.version == Just(9) && SigExcluded(BytesIn(o.fields.pmData.value))) ==> o.pmHash == H(BytesIn(o.fields.pmData.value))
  ensures o.Computed? && o.fields.version == Just(9) && SigExcluded(BytesIn(o.fields.pmData.value)) ==> o.pmHash == H(BytesIn(o.fields.pmData.value)[..|BytesIn(o.fields.pmData.value)| - 10 - SigLen(BytesIn(o.fields.pmData.value))] + Magic)
  ensures o.Computed? && o.fields.version == Just(6) && |BytesIn(o.fields.pmData.value)| == 0 ==> o.gas.required == o.fields.callGas.value + o.fields.verGas.value + o.fields.preGas.value
  ensures o.Computed? && o.fields.version == Just(6) && |BytesIn(o.fields.pmData.value)| > 0 ==> o.gas.required == o.fields.callGas.value + 3 * o.fields.verGas.value + o.fields.preGas.value
  ensures o.Computed? && Packs(o.fields.version) && |BytesIn(o.fields.pmData.value)| >= 52 ==> o.gas.pmVer == Just(Value256(BytesIn(o.fields.pmData.value)[20..36])) && o.gas.pmPost == Just(Value256(BytesIn(o.fields.pmData.value)[36..52])) && o.gas.required == o.fields.verGas.value + o.fields.callGas.value + o.fields.preGas.value + o.gas.pmVer.value + o.gas.pmPost.value
  ensures o.Computed? && Packs(o.fields.version) && |BytesIn(o.fields.pmData.value)| < 52 ==> o.gas.pmVer.Nothing? && o.gas.pmPost.Nothing? && o.gas.required == o.fields.verGas.value + o.fields.callGas.value + o.fields.preGas.value
  ensures o.Computed? ==> (o.gas.short <==> Packs(o.fields.version) && 0 < |BytesIn(o.fields.pmData.value)| < 52)
  ensures o.Computed? ==> o.gas.prefund == o.gas.required * o.fields.maxFee.value
  ensures o.Computed? && o.fields.maxFee == o.fields.maxPrio ==> o.gas.price == o.fields.maxFee
  ensures o.Computed? && o.fields.maxFee != o.fields.maxPrio && o.fields.baseFee.Just? ==> o.gas.price.Just? && o.gas.price.value <= o.fields.maxFee.value && o.gas.price.value <= o.fields.maxPrio.value + o.fields.baseFee.value && (o.gas.price.value == o.fields.maxFee.value || o.gas.price.value == o.fields.maxPrio.value + o.fields.baseFee.value)
  ensures o.Computed? && o.fields.maxFee != o.fields.maxPrio && o.fields.baseFee.Nothing? ==> o.gas.price.Nothing?
  ensures o.Computed? ==> (o.rec.Done? <==> o.fields.used.Just? && o.fields.cost.Just? && o.gas.price.Just?)
  ensures o.Computed? && o.rec.Done? ==> o.rec.execution == o.fields.used.value * o.gas.price.value && o.rec.total == o.rec.execution + Or0(o.fields.l1) && o.rec.residual == o.fields.cost.value - o.rec.total
  ensures o.Computed? && o.rec.Done? ==> (o.rec.ok <==> -(o.fields.tolerance as int) <= o.rec.residual <= o.fields.tolerance as int)
  ensures o.Computed? ==> (NonCanonical in o.flags <==> (o.fields.version == Just(6) || o.fields.version == Just(7)) && o.fields.entryPoint != Canonical(o.fields.version))
  ensures o.Computed? ==> o.flags == Flags(o.fields, o.rec)
{
  o := Compute(pp, H);
  HashFacts(o, pp, H);
  GasFacts(o, pp, H);
  InputFacts(o, pp, H);
}

method AssertSpec(pp: Opt, H: Hash)
{
  hide *;
  var o := TwinCompute(pp, H);
  assert o.Computed? <==> Accepted(Read(pp));
  assert o.fields == Read(pp);
  assert o.Refused? ==> o.reasons == Reasons(Read(pp)) && |o.reasons| > 0;
  assert o.Computed? && o.fields.version == Just(6) ==> o.packedHash == H(AddressWord(o.fields.sender.value) + Word(o.fields.nonce.value) + H(BytesIn(o.fields.initCode.value)) + H(BytesIn(o.fields.callData.value)) + Word(o.fields.callGas.value) + Word(o.fields.verGas.value) + Word(o.fields.preGas.value) + Word(o.fields.maxFee.value) + Word(o.fields.maxPrio.value) + H(BytesIn(o.fields.pmData.value))) by { reveal Accepted, Present; }
  assert o.Computed? && o.fields.version == Just(7) ==> o.packedHash == H(AddressWord(o.fields.sender.value) + Word(o.fields.nonce.value) + H(BytesIn(o.fields.initCode.value)) + H(BytesIn(o.fields.callData.value)) + Packed2(o.fields.verGas.value, o.fields.callGas.value) + Word(o.fields.preGas.value) + Packed2(o.fields.maxPrio.value, o.fields.maxFee.value) + H(BytesIn(o.fields.pmData.value))) by { reveal Accepted, Present; }
  assert o.Computed? && Typed(o.fields.version) ==> o.packedHash == H(H(U(PackedType)) + AddressWord(o.fields.sender.value) + Word(o.fields.nonce.value) + o.initHash + H(BytesIn(o.fields.callData.value)) + Packed2(o.fields.verGas.value, o.fields.callGas.value) + Word(o.fields.preGas.value) + Packed2(o.fields.maxPrio.value, o.fields.maxFee.value) + o.pmHash);
  assert o.Computed? && !Typed(o.fields.version) ==> o.opHash == H(o.packedHash + AddressWord(o.fields.entryPoint.value) + Word(o.fields.chainId.value)) by { reveal Accepted, Present; }
  assert o.Computed? && Typed(o.fields.version) ==> o.opHash == H([0x19, 0x01] + H(H(U(DomainType)) + H(U("ERC4337")) + H(U("1")) + Word(o.fields.chainId.value) + AddressWord(o.fields.entryPoint.value)) + o.packedHash) by { reveal Accepted, Present; }
  assert o.Computed? && Packs(o.fields.version) ==> HiLo(Packed2(o.fields.verGas.value, o.fields.callGas.value), o.fields.verGas.value, o.fields.callGas.value) && HiLo(Packed2(o.fields.maxPrio.value, o.fields.maxFee.value), o.fields.maxPrio.value, o.fields.maxFee.value);
  assert o.Computed? && !Typed(o.fields.version) ==> o.initHash == H(BytesIn(o.fields.initCode.value)) by { reveal Accepted, Present; }
  assert o.Computed? && !Applies(o.fields) ==> o.initHash == H(BytesIn(o.fields.initCode.value)) by { reveal Accepted, Present; }
  assert o.Computed? && Applies(o.fields) && |BytesIn(o.fields.initCode.value)| <= 20 ==> o.initHash == H(AddressBytes(o.fields.delegate.value)) by { reveal Accepted, Present; }
  assert o.Computed? && Applies(o.fields) && |BytesIn(o.fields.initCode.value)| > 20 ==> o.initHash == H(AddressBytes(o.fields.delegate.value) + BytesIn(o.fields.initCode.value)[20..]) by { reveal Accepted, Present; }
  assert o.Computed? && !(o.fields.version == Just(9) && SigExcluded(BytesIn(o.fields.pmData.value))) ==> o.pmHash == H(BytesIn(o.fields.pmData.value)) by { reveal Accepted, Present; }
  assert o.Computed? && o.fields.version == Just(9) && SigExcluded(BytesIn(o.fields.pmData.value)) ==> o.pmHash == H(BytesIn(o.fields.pmData.value)[..|BytesIn(o.fields.pmData.value)| - 10 - SigLen(BytesIn(o.fields.pmData.value))] + Magic) by { reveal Accepted, Present, SigExcluded, SigLen, HasMagic; }
  assert o.Computed? && o.fields.version == Just(6) && |BytesIn(o.fields.pmData.value)| == 0 ==> o.gas.required == o.fields.callGas.value + o.fields.verGas.value + o.fields.preGas.value by { reveal Accepted, Present; }
  assert o.Computed? && o.fields.version == Just(6) && |BytesIn(o.fields.pmData.value)| > 0 ==> o.gas.required == o.fields.callGas.value + 3 * o.fields.verGas.value + o.fields.preGas.value by { reveal Accepted, Present; }
  assert o.Computed? && Packs(o.fields.version) && |BytesIn(o.fields.pmData.value)| >= 52 ==> o.gas.pmVer == Just(Value256(BytesIn(o.fields.pmData.value)[20..36])) && o.gas.pmPost == Just(Value256(BytesIn(o.fields.pmData.value)[36..52])) && o.gas.required == o.fields.verGas.value + o.fields.callGas.value + o.fields.preGas.value + o.gas.pmVer.value + o.gas.pmPost.value by { reveal Accepted, Present; }
  assert o.Computed? && Packs(o.fields.version) && |BytesIn(o.fields.pmData.value)| < 52 ==> o.gas.pmVer.Nothing? && o.gas.pmPost.Nothing? && o.gas.required == o.fields.verGas.value + o.fields.callGas.value + o.fields.preGas.value by { reveal Accepted, Present; }
  assert o.Computed? ==> (o.gas.short <==> Packs(o.fields.version) && 0 < |BytesIn(o.fields.pmData.value)| < 52) by { reveal Accepted, Present; }
  assert o.Computed? ==> o.gas.prefund == o.gas.required * o.fields.maxFee.value;
  assert o.Computed? && o.fields.maxFee == o.fields.maxPrio ==> o.gas.price == o.fields.maxFee;
  assert o.Computed? && o.fields.maxFee != o.fields.maxPrio && o.fields.baseFee.Just? ==> o.gas.price.Just? && o.gas.price.value <= o.fields.maxFee.value && o.gas.price.value <= o.fields.maxPrio.value + o.fields.baseFee.value && (o.gas.price.value == o.fields.maxFee.value || o.gas.price.value == o.fields.maxPrio.value + o.fields.baseFee.value);
  assert o.Computed? && o.fields.maxFee != o.fields.maxPrio && o.fields.baseFee.Nothing? ==> o.gas.price.Nothing?;
  assert o.Computed? ==> (o.rec.Done? <==> o.fields.used.Just? && o.fields.cost.Just? && o.gas.price.Just?);
  assert o.Computed? && o.rec.Done? ==> o.rec.execution == o.fields.used.value * o.gas.price.value && o.rec.total == o.rec.execution + Or0(o.fields.l1) && o.rec.residual == o.fields.cost.value - o.rec.total;
  assert o.Computed? && o.rec.Done? ==> (o.rec.ok <==> -(o.fields.tolerance as int) <= o.rec.residual <= o.fields.tolerance as int);
  assert o.Computed? ==> (NonCanonical in o.flags <==> (o.fields.version == Just(6) || o.fields.version == Just(7)) && o.fields.entryPoint != Canonical(o.fields.version));
  assert o.Computed? ==> o.flags == Flags(o.fields, o.rec);
}

// Witnesses: concrete values, so the definitions cannot be emptied.
lemma Witnesses()
  ensures Nib(48) == 0 && Nib(97) == 10 && Nib(70) == 15 && Nib(103) == -1 && HexDigit(9) == 57 && HexDigit(10) == 97
  ensures BytesOf(258, 3) == [0, 1, 2] && Value256([1, 2]) == 258 && InRange(-1) == Nothing && InRange(Uint256Max + 1) == Nothing && InRange(Uint256Max) == Just(Uint256Max)
  ensures Decode([49, 50]) == [18] && Strip([48, 88, 49]) == [49] && Lower([65, 90, 48]) == [97, 122, 48]
  ensures Marker7702([0x77, 0x02]) && Marker7702([0x77, 0x02, 0]) && !Marker7702([0x77, 0x02, 1]) && !Marker7702([0x77])
  ensures !SigTooLong(seq(52, _ => 0) + [0, 0] + Magic) && !SigExcluded(seq(52, _ => 0) + [0, 0] + Magic)
  ensures SigExcluded(seq(52, _ => 0) + [7, 0, 1] + Magic) && SigTooLong(seq(52, _ => 0) + [0, 1] + Magic)
  ensures Space(9) && !Space(14) && ByteString(Some(JStr([49]))) == Nothing && Address(Some(JStr(seq(41, _ => 48)))) == Nothing
  ensures !Marker7702([0x77, 0x02] + seq(17, _ => 0) + [1]) && !HasMagic(seq(53, _ => 0) + Magic)
  ensures Over(Just(Two128)) && !Over(Just(Uint128Max)) && Canonical(Just(8)) == Nothing && Canonical(Just(6)).Just? && Canonical(Just(7)) != Canonical(Just(6))
{
  assert BytesOf(1, 2) == [0, 1];
  assert [1, 2][..1] == [1] && [1][..0] == [];
  assert BEValue([1]) == 1;
  assert "0x5ff137d4b0fdcd49dca30c7cf57e578a026d2789"[2] == '5' && "0x0000000071727de22e5e9d8baf0edac6f37da032"[2] == '0';
  assert Canonical(Just(6)).value[2] == 53 && Canonical(Just(7)).value[2] == 48;
  assert [0x77, 0x02, 1][2] == 1;
  assert Trim([49]) == [49];
  var long: str := seq(41, _ => 48);
  assert TrimL(long) == long;
  assert TrimR(long) == long;
  assert Strip(long) == long;
  var m := [0x77, 0x02] + seq(17, _ => 0) + [1];
  assert m[19] == 1;
  var a := seq(52, _ => 0) + [0, 0] + Magic;
  var b := seq(52, _ => 0) + [7, 0, 1] + Magic;
  var c := seq(52, _ => 0) + [0, 1] + Magic;
  assert a[|a| - 8..] == Magic && b[|b| - 8..] == Magic && c[|c| - 8..] == Magic;
}
