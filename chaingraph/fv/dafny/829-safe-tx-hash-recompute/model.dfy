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

// ---- 829 compute() ----
// H is keccak-256 over a byte sequence. The type strings are ASCII, so their UTF-8 bytes are their code units.

datatype Maybe<T> = Nothing | Just(value: T)
const MaxData: nat := 32768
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
function Data(v: Opt): Maybe<seq<int>> {
  if v.None? || v.v.JNull? then Just([])
  else if !v.v.JStr? then Nothing
  else
    var s := Strip(Trim(v.v.s));
    if |s| == 0 then Just([]) else if |s| % 2 != 0 || !AllHex(s) then Nothing else Just(Decode(s))
}
function Operation(v: Opt): Maybe<nat> {
  if v.Some? && ((v.v.JNum? && v.v.r == 0.0) || (v.v.JStr? && v.v.s == [48])) then Just(0)
  else if v.Some? && ((v.v.JNum? && v.v.r == 1.0) || (v.v.JStr? && v.v.s == [49])) then Just(1)
  else Nothing
}

// ---- 32-byte words ----
function BytesOf(n: nat, k: nat): seq<int> decreases k { if k == 0 then [] else BytesOf(n / 256, k - 1) + [n % 256] }
function Word(n: nat): seq<int> { BytesOf(n, 32) }
function BEValue(b: seq<int>): int decreases |b| { if |b| == 0 then 0 else BEValue(b[..|b| - 1]) * 256 + b[|b| - 1] }
function Pow256(k: nat): nat decreases k { if k == 0 then 1 else 256 * Pow256(k - 1) }
function AddressWord(a: str): seq<int> { if |a| >= 2 then seq(12, _ => 0) + Decode(a[2..]) else [] }

// ---- call decoding ----
datatype Cls = Token | Approval | Admin | Multisend
datatype Param = Param(name: str, kind: int) // 0 address, 1 uint256, 2 bool
datatype Fn = Fn(name: str, sig: str, cls: Cls, params: seq<Param>)
function A(n: string): Param { Param(U(n), 0) }
function N(n: string): Param { Param(U(n), 1) }
function F(name: string, sig: string, cls: Cls, params: seq<Param>): Maybe<Fn> { Just(Fn(U(name), U(sig), cls, params)) }
function Table(sel: str): Maybe<Fn> {
  if sel == U("0xa9059cbb") then F("transfer", "transfer(address,uint256)", Token, [A("to"), N("amount")])
  else if sel == U("0x095ea7b3") then F("approve", "approve(address,uint256)", Approval, [A("spender"), N("amount")])
  else if sel == U("0x23b872dd") then F("transferFrom", "transferFrom(address,address,uint256)", Token, [A("from"), A("to"), N("amount_or_token_id")])
  else if sel == U("0xa22cb465") then F("setApprovalForAll", "setApprovalForAll(address,bool)", Approval, [A("operator"), Param(U("approved"), 2)])
  else if sel == U("0x0d582f13") then F("addOwnerWithThreshold", "addOwnerWithThreshold(address,uint256)", Admin, [A("owner"), N("threshold")])
  else if sel == U("0xf8dc5dd9") then F("removeOwner", "removeOwner(address,address,uint256)", Admin, [A("prev_owner"), A("owner"), N("threshold")])
  else if sel == U("0xe318b52b") then F("swapOwner", "swapOwner(address,address,address)", Admin, [A("prev_owner"), A("old_owner"), A("new_owner")])
  else if sel == U("0x694e80c3") then F("changeThreshold", "changeThreshold(uint256)", Admin, [N("threshold")])
  else if sel == U("0x610b5925") then F("enableModule", "enableModule(address)", Admin, [A("module")])
  else if sel == U("0xe19a9dd9") then F("setGuard", "setGuard(address)", Admin, [A("guard")])
  else if sel == U("0xf08a0323") then F("setFallbackHandler", "setFallbackHandler(address)", Admin, [A("handler")])
  else if sel == U("0x8d80ff0a") then F("multiSend", "multiSend(bytes)", Multisend, [])
  else Nothing
}
datatype Arg = AAddr(text: str) | AUint(n: int) | ABool(b: bool) | BadAddr | BadBool
function ArgWord(d: seq<int>, i: nat): seq<int> requires |d| >= 4 + 32 * (i + 1) { d[4 + 32 * i..4 + 32 * (i + 1)] }
function ReadArg(w: seq<int>, kind: int): Arg
  requires |w| == 32
{
  if kind == 0 then (if (forall j | 0 <= j < 12 :: w[j] == 0) then AAddr(Hex(w[12..])) else BadAddr)
  else if kind == 2 then (if (forall j | 0 <= j < 31 :: w[j] == 0) && (w[31] == 0 || w[31] == 1) then ABool(w[31] == 1) else BadBool)
  else AUint(BEValue(w))
}
function ReadArgs(d: seq<int>, p: seq<Param>): seq<Arg>
  requires |d| == 4 + 32 * |p|
{
  seq(|p|, i requires 0 <= i < |p| => ReadArg(ArgWord(d, i), p[i].kind))
}
function FirstBad(args: seq<Arg>): Maybe<str> decreases |args| {
  if |args| == 0 then Nothing
  else if args[0].BadAddr? then Just(U("address argument has non-zero high bytes"))
  else if args[0].BadBool? then Just(U("bool argument is not 0 or 1"))
  else FirstBad(args[1..])
}
datatype Status = NoData | Short | Unknown | Partial | Decoded | Invalid
datatype Call = Call(status: Status, selector: str, fn: Maybe<Fn>, args: seq<Arg>, why: str)
function Selector(d: seq<int>): str requires |d| >= 4 { Hex(d[..4]) }
function DecodeCall(d: seq<int>): Call {
  if |d| == 0 then Call(NoData, [], Nothing, [], U("empty call data (plain ether transfer to the destination)"))
  else if |d| < 4 then Call(Short, [], Nothing, [], U("call data shorter than a 4-byte selector"))
  else
    var sel := Selector(d);
    var e := Table(sel);
    if e.Nothing? then Call(Unknown, sel, Nothing, [], U("selector is not in the fixed table; the call is unexamined, not cleared"))
    else if e.value.cls == Multisend then Call(Partial, sel, e, [], U("multiSend batch: the nested transactions are not decoded"))
    else if |d| != 4 + 32 * |e.value.params| then Call(Invalid, sel, e, [], U("argument length does not match the expected ") + NatStr(|e.value.params|) + U("-word layout"))
    else
      var args := ReadArgs(d, e.value.params);
      var bad := FirstBad(args);
      if bad.Just? then Call(Invalid, sel, e, [], bad.value) else Call(Decoded, sel, e, args, [])
}
predicate NotDecoded(c: Call) { c.status == Short || c.status == Unknown || c.status == Invalid }

// ---- inputs ----
function Params(pp: Opt): Opt { if pp.Some? && (pp.v.JObj? || pp.v.JArr?) then pp else Some(JObj([])) }
function P(pp: Opt, k: string): Opt { Prop(Params(pp), U(k)) }
function VersionText(pp: Opt): str { var v := P(pp, "version"); if v.Some? && v.v.JStr? then Trim(v.v.s) else [] }
predicate VersionOk(pp: Opt) { VersionText(pp) == U("1.3.0") || VersionText(pp) == U("1.4.1") || VersionText(pp) == U("1.5.0") }

datatype Fields = Fields(chainId: Maybe<nat>, safe: Maybe<str>, to: Maybe<str>, value: Maybe<nat>, data: Maybe<seq<int>>, operation: Maybe<nat>,
  safeTxGas: Maybe<nat>, baseGas: Maybe<nat>, gasPrice: Maybe<nat>, gasToken: Maybe<str>, refund: Maybe<str>, nonce: Maybe<nat>)
function Read(pp: Opt): Fields {
  Fields(Uint(P(pp, "chainId")), Address(P(pp, "safe")), Address(P(pp, "to")), Uint(P(pp, "value")), Data(P(pp, "data")), Operation(P(pp, "operation")),
    Uint(P(pp, "safeTxGas")), Uint(P(pp, "baseGas")), Uint(P(pp, "gasPrice")), Address(P(pp, "gasToken")), Address(P(pp, "refundReceiver")), Uint(P(pp, "nonce")))
}
predicate Complete(f: Fields) {
  f.chainId.Just? && f.safe.Just? && f.to.Just? && f.value.Just? && f.data.Just? && |f.data.value| <= MaxData && f.operation.Just?
  && f.safeTxGas.Just? && f.baseGas.Just? && f.gasPrice.Just? && f.gasToken.Just? && f.refund.Just? && f.nonce.Just?
}
function When(b: bool, s: string): seq<str> { if b then [U(s)] else [] }
function Malformed(f: Fields): seq<str> {
  When(f.chainId.Nothing?, "chainId is required and must be a non-negative uint256")
  + When(f.safe.Nothing?, "safe is required and must be a 20-byte hex address")
  + When(f.to.Nothing?, "to is required and must be a 20-byte hex address")
  + When(f.value.Nothing?, "value is required and must be a non-negative uint256")
  + (if f.data.Nothing? then [U("data must be even-length hex (0x-prefixed or bare)")] else if |f.data.value| > MaxData then [U("data exceeds the 32768-byte limit of this node")] else [])
  + When(f.operation.Nothing?, "operation is required and must be 0 (call) or 1 (delegatecall)")
  + When(f.safeTxGas.Nothing?, "safeTxGas is required and must be a non-negative uint256")
  + When(f.baseGas.Nothing?, "baseGas is required and must be a non-negative uint256")
  + When(f.gasPrice.Nothing?, "gasPrice is required and must be a non-negative uint256")
  + When(f.gasToken.Nothing?, "gasToken is required and must be a 20-byte hex address (zero address for ether)")
  + When(f.refund.Nothing?, "refundReceiver is required and must be a 20-byte hex address (zero address for tx.origin)")
  + When(f.nonce.Nothing?, "nonce is required and must be a non-negative uint256")
}

const DomainType: string := "EIP712Domain(uint256 chainId,address verifyingContract)"
const SafeTxType: string := "SafeTx(address to,uint256 value,bytes data,uint8 operation,uint256 safeTxGas,uint256 baseGas,uint256 gasPrice,address gasToken,address refundReceiver,uint256 nonce)"
function ZeroAddress(): str { [48, 120] + seq(40, _ => 48) }

function DomainHash(f: Fields, H: seq<int> -> seq<int>): seq<int>
  requires Complete(f)
{ H(H(U(DomainType)) + Word(f.chainId.value) + AddressWord(f.safe.value)) }
function MessageHash(f: Fields, H: seq<int> -> seq<int>): seq<int>
  requires Complete(f)
{
  H(H(U(SafeTxType)) + AddressWord(f.to.value) + Word(f.value.value) + H(f.data.value) + Word(f.operation.value)
    + Word(f.safeTxGas.value) + Word(f.baseGas.value) + Word(f.gasPrice.value) + AddressWord(f.gasToken.value) + AddressWord(f.refund.value) + Word(f.nonce.value))
}

predicate IsName(c: Call, s: string) { c.fn.Just? && c.fn.value.name == U(s) }
function RiskOf(f: Fields, c: Call): seq<str>
  requires Complete(f)
{
  var toSelf := f.to.value == f.safe.value;
  var dec := c.status == Decoded && c.fn.Just?;
  When(c.status == Partial, "MULTISEND_NESTED_NOT_DECODED")
  + When(dec && c.fn.value.cls == Admin && toSelf, "ADMIN_CALL_ON_SAFE")
  + When(dec && c.fn.value.cls == Approval, "TOKEN_APPROVAL")
  + When(dec && c.fn.value.cls == Approval && IsName(c, "approve") && |c.args| == 2 && c.args[1] == AUint(Uint256Max), "APPROVAL_UNLIMITED_AMOUNT")
  + When(dec && c.fn.value.cls == Approval && IsName(c, "setApprovalForAll") && |c.args| == 2 && c.args[1] == ABool(true), "APPROVAL_FOR_ALL_GRANTED")
  + When(NotDecoded(c), "CALL_NOT_DECODED")
  + When(f.operation.value == 1, "DELEGATECALL")
  + When(toSelf && |f.data.value| == 0 && f.value.value > 0, "VALUE_SENT_TO_SELF")
  + When(f.gasToken.value != ZeroAddress() || f.refund.value != ZeroAddress() || f.gasPrice.value > 0, "GAS_REFUND_FIELDS_SET")
}
function Prefixed(r: seq<str>): seq<str> { seq(|r|, i requires 0 <= i < |r| => U("SAFE_TX_") + r[i]) }

datatype Out =
  | Stop(unsupported: bool, reasons: seq<str>, fields: Fields, flags: seq<str>)
  | Computed(fields: Fields, domain: seq<int>, message: seq<int>, safeTx: seq<int>, dataHash: seq<int>, call: Call, risk: seq<str>, flags: seq<str>)

function VersionReason(): str { U("version must be one of 1.3.0, 1.4.1, 1.5.0; Safe versions before 1.3.0 have no chainId in the domain and are refused, never recomputed") }
function Compute(pp: Opt, H: seq<int> -> seq<int>): Out {
  var f := Read(pp);
  if !VersionOk(pp) || Malformed(f) != [] || !Complete(f) then
    Stop(!VersionOk(pp), (if VersionOk(pp) then [] else [VersionReason()]) + Malformed(f), f, [U("INPUT_REFUSED"), U("SAFE_TX_HASH_NOT_COMPUTED")])
  else
    var domain := DomainHash(f, H);
    var message := MessageHash(f, H);
    var c := DecodeCall(f.data.value);
    var risk := RiskOf(f, c);
    Computed(f, domain, message, H([25, 1] + domain + message), H(f.data.value), c, risk, [U("SAFE_TX_HASH_COMPUTED")] + Prefixed(risk))
}

// ---- Output layout ----
function S(s: str): O { OStr(s) }
function OS(m: Maybe<str>): O { if m.Just? then OStr(m.value) else ONull }
function Dec(m: Maybe<nat>): O { if m.Just? then OStr(NatStr(m.value)) else ONull }
function Strs(s: seq<str>): O { OArr(MapO((x: str) => OStr(x), s)) }
function Tx(f: Fields): O {
  OObj([(U("safe"), OS(f.safe)), (U("chain_id"), Dec(f.chainId)), (U("to"), OS(f.to)), (U("value"), Dec(f.value)),
    (U("operation"), if f.operation.Just? then OInt(f.operation.value) else ONull), (U("safe_tx_gas"), Dec(f.safeTxGas)), (U("base_gas"), Dec(f.baseGas)),
    (U("gas_price"), Dec(f.gasPrice)), (U("gas_token"), OS(f.gasToken)), (U("refund_receiver"), OS(f.refund)), (U("nonce"), Dec(f.nonce))])
}
function ArgO(a: Arg): O {
  match a case AAddr(t) => OStr(t) case AUint(n) => OStr(IntStr(n)) case ABool(b) => OBool(b) case BadAddr => ONull case BadBool => ONull
}
function StatusName(s: Status): str {
  match s case NoData => U("no_data") case Partial => U("partially_decoded") case Decoded => U("decoded")
  case Short => U("not_decoded") case Unknown => U("not_decoded") case Invalid => U("not_decoded")
}
function CallO(c: Call, f: Fields): O {
  var base := [(U("status"), OStr(StatusName(c.status))), (U("selector"), if c.selector == [] then ONull else OStr(c.selector)),
    (U("name"), if c.fn.Just? then OStr(c.fn.value.name) else ONull), (U("signature"), if c.fn.Just? then OStr(c.fn.value.sig) else ONull),
    (U("args"), if c.status == Decoded && c.fn.Just? && |c.args| == |c.fn.value.params|
      then OObj(seq(|c.args|, i requires 0 <= i < |c.args| && |c.args| == |c.fn.value.params| => (c.fn.value.params[i].name, ArgO(c.args[i])))) else ONull),
    (U("reason"), if c.status == Decoded then ONull else OStr(c.why))];
  var admin := if c.status == Decoded && c.fn.Just? && c.fn.value.cls == Admin then [(U("target_is_this_safe"), OBool(f.to == f.safe))] else [];
  var note := if c.status == Decoded && IsName(c, "transferFrom") then [(U("note"), OStr(U("selector 0x23b872dd is shared by ERC-20 and ERC-721 transferFrom; the amount_or_token_id word cannot be told apart from the selector")))]
    else if c.status == Decoded && IsName(c, "approve") then [(U("note"), OStr(U("selector 0x095ea7b3 is shared by ERC-20 and ERC-721 approve")))] else [];
  OObj(base + admin + note)
}
function Layout(verdict: string, code: O, reasons: seq<str>, version: O, tx: O, d: O, m: O, s: O, dh: O, len: O, call: O, risk: seq<str>, flags: seq<str>, H: seq<int> -> seq<int>): O {
  OObj([(U("verdict"), OStr(U(verdict))), (U("refusal_code"), code), (U("reasons"), Strs(reasons)), (U("safe_version"), version), (U("transaction"), tx),
    (U("domain_hash"), d), (U("message_hash"), m), (U("safe_tx_hash"), s), (U("data_keccak256"), dh), (U("data_length_bytes"), len), (U("decoded_call"), call),
    (U("risk_flags"), Strs(risk)), (U("issues"), OArr(MapO((x: str) => OObj([(U("code"), OStr(x))]), risk))),
    (U("domain_typehash"), OStr(Hex(H(U(DomainType))))), (U("safe_tx_typehash"), OStr(Hex(H(U(SafeTxType))))), (U("compliance_flags"), Strs(flags))])
}
function Render(pp: Opt, H: seq<int> -> seq<int>): O {
  var version := if VersionOk(pp) then OStr(VersionText(pp)) else ONull;
  match Compute(pp, H)
  case Stop(u, reasons, f, flags) =>
    Layout(if u then "REFUSED" else "INDETERMINATE", OStr(if u then U("UNSUPPORTED_SAFE_VERSION") else U("MALFORMED_INPUT")), reasons, version, Tx(f),
      ONull, ONull, ONull, ONull, if f.data.Just? then OInt(|f.data.value|) else ONull, ONull, [], flags, H)
  case Computed(f, domain, message, safeTx, dataHash, c, risk, flags) =>
    Layout("HASH_COMPUTED", ONull, [], version, Tx(f), OStr(Hex(domain)), OStr(Hex(message)), OStr(Hex(safeTx)), OStr(Hex(dataHash)),
      OInt(if f.data.Just? then |f.data.value| else 0), CallO(c, f), risk, flags, H)
}

// ---- Specification ----
predicate Acceptable(pp: Opt) { VersionOk(pp) && Complete(Read(pp)) }
lemma MalformedIff(f: Fields)
  ensures Malformed(f) == [] <==> Complete(f)
{
}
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
// Every number that goes into a preimage is written as 32 bytes that read back as that number.
ghost predicate WordsOK(f: Fields)
  requires Complete(f)
{
  WordOK(f.chainId.value) && WordOK(f.value.value) && WordOK(f.operation.value) && WordOK(f.safeTxGas.value)
  && WordOK(f.baseGas.value) && WordOK(f.gasPrice.value) && WordOK(f.nonce.value)
}
ghost predicate WordOK(n: nat) { |Word(n)| == 32 && BEValue(Word(n)) == n }
// Every address in a preimage is left-padded to 32 bytes.
ghost predicate AddrWordOK(a: str) { var w := AddressWord(a); |w| == 32 && (forall i | 0 <= i < 12 :: w[i] == 0) && w[12..] == Decode(a[2..]) }
ghost predicate AddrWordsOK(f: Fields)
  requires Complete(f)
{ AddrWordOK(f.safe.value) && AddrWordOK(f.to.value) && AddrWordOK(f.gasToken.value) && AddrWordOK(f.refund.value) }
lemma AddressLength(v: Opt)
  ensures Address(v).Just? ==> AddrWordOK(Address(v).value)
{
}
lemma InBounds(pp: Opt)
  requires Complete(Read(pp))
  ensures WordsOK(Read(pp))
{
  Pow32();
  var f := Read(pp);
  forall n: nat | n <= Uint256Max ensures WordOK(n) { WordLemma(n, 32); }
}
lemma RiskFacts(f: Fields, c: Call)
  requires Complete(f)
  ensures var r := RiskOf(f, c);
    (U("DELEGATECALL") in r <==> f.operation.value == 1)
    && (U("GAS_REFUND_FIELDS_SET") in r <==> f.gasToken.value != ZeroAddress() || f.refund.value != ZeroAddress() || f.gasPrice.value > 0)
    && (U("CALL_NOT_DECODED") in r <==> NotDecoded(c))
    && (U("VALUE_SENT_TO_SELF") in r <==> f.to.value == f.safe.value && |f.data.value| == 0 && f.value.value > 0)
    && (U("ADMIN_CALL_ON_SAFE") in r <==> c.status == Decoded && c.fn.Just? && c.fn.value.cls == Admin && f.to.value == f.safe.value)
    && (U("TOKEN_APPROVAL") in r <==> c.status == Decoded && c.fn.Just? && c.fn.value.cls == Approval)
{
  assert |U("MULTISEND_NESTED_NOT_DECODED")| == 28 && |U("ADMIN_CALL_ON_SAFE")| == 18 && |U("TOKEN_APPROVAL")| == 14 && |U("APPROVAL_UNLIMITED_AMOUNT")| == 25;
  assert |U("APPROVAL_FOR_ALL_GRANTED")| == 24 && |U("CALL_NOT_DECODED")| == 16 && |U("DELEGATECALL")| == 12 && |U("VALUE_SENT_TO_SELF")| == 18 && |U("GAS_REFUND_FIELDS_SET")| == 21;
  assert U("ADMIN_CALL_ON_SAFE")[0] == 65 && U("VALUE_SENT_TO_SELF")[0] == 86;
}

method TwinCompute(pp: Opt, H: seq<int> -> seq<int>) returns (o: Out)
  ensures o.Computed? <==> Acceptable(pp)
  ensures o.fields == Read(pp)
  ensures o.Stop? ==> (o.unsupported <==> !VersionOk(pp))
  ensures o.Stop? ==> o.reasons == (if VersionOk(pp) then [] else [VersionReason()]) + Malformed(Read(pp))
  ensures o.Stop? ==> |o.reasons| > 0 && o.flags == [U("INPUT_REFUSED"), U("SAFE_TX_HASH_NOT_COMPUTED")]
  ensures o.Computed? ==> o.domain == H(H(U(DomainType)) + Word(o.fields.chainId.value) + AddressWord(o.fields.safe.value))
  ensures o.Computed? ==> o.message == MessageHash(o.fields, H)
  ensures o.Computed? ==> o.safeTx == H([25, 1] + o.domain + o.message)
  ensures o.Computed? ==> o.dataHash == H(o.fields.data.value)
  ensures o.Computed? ==> WordsOK(o.fields)
  ensures o.Computed? ==> AddrWordsOK(o.fields)
  ensures o.Computed? ==> o.call == DecodeCall(o.fields.data.value)
  ensures o.Computed? ==> (o.call.status == Decoded <==> |o.fields.data.value| >= 4 && var e := Table(Selector(o.fields.data.value)); e.Just? && e.value.cls != Multisend && |o.fields.data.value| == 4 + 32 * |e.value.params| && FirstBad(ReadArgs(o.fields.data.value, e.value.params)) == Nothing)
  ensures o.Computed? ==> o.risk == RiskOf(o.fields, o.call)
  ensures o.Computed? ==> (U("DELEGATECALL") in o.risk <==> o.fields.operation.value == 1)
  ensures o.Computed? ==> (U("GAS_REFUND_FIELDS_SET") in o.risk <==> o.fields.gasToken.value != ZeroAddress() || o.fields.refund.value != ZeroAddress() || o.fields.gasPrice.value > 0)
  ensures o.Computed? ==> (U("CALL_NOT_DECODED") in o.risk <==> NotDecoded(o.call))
  ensures o.Computed? ==> (U("VALUE_SENT_TO_SELF") in o.risk <==> o.fields.to.value == o.fields.safe.value && |o.fields.data.value| == 0 && o.fields.value.value > 0)
  ensures o.Computed? ==> (U("ADMIN_CALL_ON_SAFE") in o.risk <==> o.call.status == Decoded && o.call.fn.Just? && o.call.fn.value.cls == Admin && o.fields.to.value == o.fields.safe.value)
  ensures o.Computed? ==> (U("TOKEN_APPROVAL") in o.risk <==> o.call.status == Decoded && o.call.fn.Just? && o.call.fn.value.cls == Approval)
  ensures o.Computed? ==> o.flags == [U("SAFE_TX_HASH_COMPUTED")] + Prefixed(o.risk)
{
  MalformedIff(Read(pp));
  o := Compute(pp, H);
  if o.Computed? {
    InBounds(pp);
    AddressLength(P(pp, "safe")); AddressLength(P(pp, "to")); AddressLength(P(pp, "gasToken")); AddressLength(P(pp, "refundReceiver"));
    RiskFacts(o.fields, o.call);
  }
}

method AssertSpec(pp: Opt, H: seq<int> -> seq<int>)
{
  hide *;
  var o := TwinCompute(pp, H);
  assert o.Computed? <==> Acceptable(pp);
  assert o.fields == Read(pp);
  assert o.Stop? ==> (o.unsupported <==> !VersionOk(pp));
  assert o.Stop? ==> o.reasons == (if VersionOk(pp) then [] else [VersionReason()]) + Malformed(Read(pp));
  assert o.Stop? ==> |o.reasons| > 0 && o.flags == [U("INPUT_REFUSED"), U("SAFE_TX_HASH_NOT_COMPUTED")];
  assert o.Computed? ==> o.domain == H(H(U(DomainType)) + Word(o.fields.chainId.value) + AddressWord(o.fields.safe.value)) by { reveal Acceptable, Complete; }
  assert o.Computed? ==> o.message == MessageHash(o.fields, H) by { reveal Acceptable, Complete; }
  assert o.Computed? ==> o.safeTx == H([25, 1] + o.domain + o.message);
  assert o.Computed? ==> o.dataHash == H(o.fields.data.value) by { reveal Acceptable, Complete; }
  assert o.Computed? ==> WordsOK(o.fields) by { reveal Acceptable, Complete; }
  assert o.Computed? ==> AddrWordsOK(o.fields) by { reveal Acceptable, Complete; }
  assert o.Computed? ==> o.call == DecodeCall(o.fields.data.value) by { reveal Acceptable, Complete; }
  assert o.Computed? ==> (o.call.status == Decoded <==> |o.fields.data.value| >= 4 && var e := Table(Selector(o.fields.data.value)); e.Just? && e.value.cls != Multisend && |o.fields.data.value| == 4 + 32 * |e.value.params| && FirstBad(ReadArgs(o.fields.data.value, e.value.params)) == Nothing) by { reveal Acceptable, Complete; }
  assert o.Computed? ==> o.risk == RiskOf(o.fields, o.call);
  assert o.Computed? ==> (U("DELEGATECALL") in o.risk <==> o.fields.operation.value == 1) by { reveal Acceptable, Complete; }
  assert o.Computed? ==> (U("GAS_REFUND_FIELDS_SET") in o.risk <==> o.fields.gasToken.value != ZeroAddress() || o.fields.refund.value != ZeroAddress() || o.fields.gasPrice.value > 0) by { reveal Acceptable, Complete; }
  assert o.Computed? ==> (U("CALL_NOT_DECODED") in o.risk <==> NotDecoded(o.call));
  assert o.Computed? ==> (U("VALUE_SENT_TO_SELF") in o.risk <==> o.fields.to.value == o.fields.safe.value && |o.fields.data.value| == 0 && o.fields.value.value > 0) by { reveal Acceptable, Complete; }
  assert o.Computed? ==> (U("ADMIN_CALL_ON_SAFE") in o.risk <==> o.call.status == Decoded && o.call.fn.Just? && o.call.fn.value.cls == Admin && o.fields.to.value == o.fields.safe.value) by { reveal Acceptable, Complete; }
  assert o.Computed? ==> (U("TOKEN_APPROVAL") in o.risk <==> o.call.status == Decoded && o.call.fn.Just? && o.call.fn.value.cls == Approval);
  assert o.Computed? ==> o.flags == [U("SAFE_TX_HASH_COMPUTED")] + Prefixed(o.risk);
}

// Witness for the two approval flags: they depend on the argument, not only on the call.
lemma ApprovalWitness(f: Fields)
  requires Complete(f)
  ensures U("APPROVAL_UNLIMITED_AMOUNT") !in RiskOf(f, Call(Decoded, [], Table(U("0x095ea7b3")), [AAddr([]), AUint(1)], []))
  ensures U("APPROVAL_FOR_ALL_GRANTED") !in RiskOf(f, Call(Decoded, [], Table(U("0xa22cb465")), [AAddr([]), ABool(false)], []))
{
  assert |U("MULTISEND_NESTED_NOT_DECODED")| == 28 && |U("ADMIN_CALL_ON_SAFE")| == 18 && |U("TOKEN_APPROVAL")| == 14 && |U("APPROVAL_UNLIMITED_AMOUNT")| == 25;
  assert |U("APPROVAL_FOR_ALL_GRANTED")| == 24 && |U("CALL_NOT_DECODED")| == 16 && |U("DELEGATECALL")| == 12 && |U("VALUE_SENT_TO_SELF")| == 18 && |U("GAS_REFUND_FIELDS_SET")| == 21;
  assert U("0x095ea7b3") != U("0xa9059cbb") by { assert U("0x095ea7b3")[2] == 48; assert U("0xa9059cbb")[2] == 97; }
  assert U("0xa22cb465")[3] == 50 && U("0xa9059cbb")[3] == 57 && U("0x095ea7b3")[2] == 48 && U("0xa22cb465")[2] == 97 && U("0x23b872dd")[2] == 50;
}

// Witnesses: concrete values, so the definitions cannot be emptied.
lemma Witnesses()
  ensures Nib(48) == 0 && Nib(97) == 10 && Nib(70) == 15 && Nib(103) == -1 && HexDigit(9) == 57 && HexDigit(10) == 97
  ensures BytesOf(258, 3) == [0, 1, 2] && Value([49, 50], 10) == 12 && Value([49, 97], 16) == 26 && InRange(-1) == Nothing && InRange(Uint256Max + 1) == Nothing
  ensures Decode([49, 50]) == [18] && Strip([48, 88, 49]) == [49] && Operation(Some(JStr([49]))) == Just(1) && Operation(Some(JNum(2.0, [50]))) == Nothing
  ensures Data(None) == Just([]) && Data(Some(JBool(true))) == Nothing
  ensures ReadArg(seq(31, _ => 0) + [2], 2) == BadBool && ReadArg([1] + seq(31, _ => 0), 0) == BadAddr
  ensures ReadArg(seq(11, _ => 0) + [1] + seq(20, _ => 0), 0) == BadAddr
  ensures InRange(Uint256Max) == Just(Uint256Max) && Data(Some(JNull)) == Just([])
  ensures Uint(Some(JStr([49, 50]))) == Just(12)
  ensures NotDecoded(Call(Short, [], Nothing, [], [])) && !NotDecoded(Call(Partial, [], Nothing, [], []))
{
  var x := seq(11, _ => 0) + [1] + seq(20, _ => 0);
  assert x[11] == 1;
  assert Trim([49, 50]) == [49, 50];
  assert AllDigits([49, 50]);
  assert BytesOf(1, 2) == [0, 1];
  assert [49, 50][..1] == [49] && [49, 97][..1] == [49];
  assert Value([49], 10) == 1 && Value([49], 16) == 1;
  var w := seq(31, _ => 0) + [2];
  assert w[31] == 2;
  var v := [1] + seq(31, _ => 0);
  assert v[0] == 1;
}
