// Text is a sequence of UTF-16 code units. A JSON number carries its exact value and the text JavaScript prints for it.
type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
// Property read on a plain object. Anything else has no such property.
function Get(v: J, k: string): Opt { if v.JObj? then Find(v.o, U(k)) else None }

// MODEL
function NatStr(n: int): str requires 0 <= n decreases n { if n < 10 then [48 + n] else NatStr(n / 10) + [48 + n % 10] }
function Dec(n: int): str { if n < 0 then [45] + NatStr(-n) else NatStr(n) }
datatype T = Bad | Txt(s: str)
function Prim(v: J): T decreases v, 0 {
  match v
  case JNull => Txt(U("null"))
  case JBool(b) => Txt(if b then U("true") else U("false"))
  case JNum(_, t) => Txt(t)
  case JStr(s) => Txt(s)
  case JArr(a) => Joined(a)
  case JObj(o) => if Find(o, U("toString")).Some? then Bad else Txt(U("[object Object]"))
}
function Item(v: J): T decreases v, 1 { if v.JNull? then Txt([]) else Prim(v) }
function Joined(a: seq<J>): T decreases a {
  if |a| == 0 then Txt([])
  else
    var h := Item(a[0]);
    if h.Bad? then Bad
    else if |a| == 1 then h
    else
      var rest := Joined(a[1..]);
      if rest.Bad? then Bad else Txt(h.s + U(",") + rest.s)
}
predicate Space(c: int) {
  9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}
function TrimLeft(s: str): str decreases |s| { if |s| > 0 && Space(s[0]) then TrimLeft(s[1..]) else s }
function TrimRight(s: str): str decreases |s| { if |s| > 0 && Space(s[|s| - 1]) then TrimRight(s[..|s| - 1]) else s }
function Trim(s: str): str { TrimRight(TrimLeft(s)) }
function Strip(s: str): str { if |s| >= 2 && s[0] == 48 && (s[1] == 120 || s[1] == 88) then s[2..] else s }
function Nibble(c: int): int {
  if 48 <= c <= 57 then c - 48 else if 65 <= c <= 70 then c - 55 else if 97 <= c <= 102 then c - 87 else -1
}
predicate AllHex(s: str) { forall i | 0 <= i < |s| :: Nibble(s[i]) != -1 }
predicate AllDec(s: str) { forall i | 0 <= i < |s| :: 48 <= s[i] <= 57 }
function LowerHex(s: str): str { seq(|s|, i requires 0 <= i < |s| => if 65 <= s[i] <= 70 then s[i] + 32 else s[i]) }
function Digits(s: str, base: int): int decreases |s| { if |s| == 0 then 0 else Digits(s[..|s| - 1], base) * base + Nibble(s[|s| - 1]) }

datatype MS = No | Ms(s: str)
// A string value, trimmed, with an optional 0x, of exactly n hex digits; returned in lower case.
function HexField(v: Opt, n: int): MS {
  if !(v.Some? && v.v.JStr?) then No
  else
    var s := Strip(Trim(v.v.s));
    if |s| == n && AllHex(s) then Ms(LowerHex(s)) else No
}
function Address(v: Opt): MS { var h := HexField(v, 40); if h.No? then No else Ms(U("0x") + h.s) }
function NonEmpty(v: Opt): MS { if v.Some? && v.v.JStr? && |Trim(v.v.s)| > 0 then Ms(v.v.s) else No }
predicate HasHexPrefix(s: str) { |s| >= 3 && s[0] == 48 && s[1] == 120 && AllHex(s[2..]) }
datatype N = Nil | Int(n: int, text: str)
// A non-negative integer from a number, or from a trimmed decimal or 0x string.
function Whole(v: Opt): N {
  if v.None? then Nil
  else if v.v.JNum? then (if v.v.r == v.v.r.Floor as real && v.v.r.Floor >= 0 then Int(v.v.r.Floor, v.v.t) else Nil)
  else if v.v.JStr? then
    var s := Trim(v.v.s);
    if HasHexPrefix(s) then var n := Digits(s[2..], 16); if n >= 0 then Int(n, Dec(n)) else Nil
    else if |s| > 0 && AllDec(s) then var n := Digits(s, 10); if n >= 0 then Int(n, Dec(n)) else Nil
    else Nil
  else Nil
}
const MaxSafe: int := 9007199254740991
function SafeInt(v: Opt): N {
  var w := Whole(v);
  if w.Int? && v.Some? && v.v.JStr? && w.n > MaxSafe then Nil else w
}
function Pow2(k: nat): int { if k == 0 then 1 else 2 * Pow2(k - 1) }
function Uint(v: Opt, bits: nat): N { var w := Whole(v); if w.Int? && w.n >= Pow2(bits) then Nil else w }
predicate Truthy(v: Opt) {
  v.Some? && match v.v
  case JNull => false
  case JBool(b) => b
  case JNum(r, _) => r != 0.0
  case JStr(s) => |s| > 0
  case JArr(_) => true
  case JObj(_) => true
}
predicate Is(v: Opt, t: string) { v.Some? && v.v.JStr? && v.v.s == U(t) }
predicate Present(v: Opt) { v.Some? && !Is(v, "") }

// Voucher leg
function Half(n: nat): str { NatStr(n / 2) + (if n % 2 == 1 then U(".5") else []) }
datatype SigF = SigF(r: MS, s: MS, v: N, reasons: seq<str>)
function SigFields(pp: J): SigF {
  var g := Get(pp, "signature");
  if g.Some? && g.v.JStr? && |Trim(g.v.s)| > 0 then
    var sig := Strip(Trim(g.v.s));
    if !(|sig| > 0 && AllHex(sig)) then SigF(No, No, Nil, [U("signature must be a hex string")])
    else if |sig| == 128 then SigF(Ms(sig[..64]), Ms(sig[64..128]), Nil, [])
    else if |sig| == 130 then
      var b := Nibble(sig[128]) * 16 + Nibble(sig[129]);
      SigF(Ms(sig[..64]), Ms(sig[64..128]), if b >= 0 then Int(b, Dec(b)) else Nil, [])
    else SigF(No, No, Nil, [U("signature must be 64 bytes (r||s) or 65 bytes (r||s||v) hex, got ") + Half(|sig|) + U(" bytes")])
  else
    var r := HexField(Get(pp, "r"), 64);
    var s := HexField(Get(pp, "s"), 64);
    SigF(r, s, Nil, (if r.No? then [U("r is required and must be a 32-byte hex value when signature is not supplied")] else []) +
      (if s.No? then [U("s is required and must be a 32-byte hex value when signature is not supplied")] else []))
}
datatype RecId = Id(id: int) | NoId(reason: str) | TooBig
function Recovery(pp: J, embedded: N): RecId {
  var y := SafeInt(Get(pp, "yParity"));
  if y.Int? && (y.n == 0 || y.n == 1) then Id(y.n)
  else
    var v := if Present(Get(pp, "v")) then SafeInt(Get(pp, "v")) else embedded;
    if v.Nil? then NoId(U("recovery id required: supply yParity, v, or a 65-byte signature with an embedded v byte"))
    else if v.n == 0 || v.n == 1 then Id(v.n)
    else if v.n == 27 || v.n == 28 then Id(v.n - 27)
    else if v.n >= 35 then
      var c := SafeInt(Get(pp, "domainChainId"));
      if c.Nil? then NoId(U("v=") + v.text + U(" looks like an EIP-155 value (chainId*2+35/36) but domainChainId was not supplied"))
      else if v.n > MaxSafe || c.n * 2 + 36 > MaxSafe then TooBig
      else
        var id := v.n - (c.n * 2 + 35);
        if id != 0 && id != 1 then NoId(U("v=") + v.text + U(" is not consistent with EIP-155 domainChainId=") + c.text + U(" (expected chainId*2+35 or +36)"))
        else Id(id)
    else NoId(U("v must be 0/1 (raw bit), 27/28 (legacy), or >=35 (EIP-155 chainId*2+35/36); got ") + v.text)
}
datatype Rec = Failed(msg: str) | Recovered(highS: bool, address: str)
type Digest = (bool, str, str, int, str, str, int) -> str
type Recover = (str, str, int, str) -> Rec

datatype Voucher = Voucher(verdict: string, reasons: seq<str>, digest: MS, recovered: MS, expected: MS, cumulative: MS, settled: MS,
                           deposit: MS, delta: MS, protocol: MS, contract: MS, channel: MS, noted: bool)
datatype VR = VTooBig | V(v: Voucher)
function Need(missing: bool, msg: str): seq<str> { if missing then [msg] else [] }
function Show(n: N): MS { if n.Int? then Ms(Dec(n.n)) else No }
function ProtocolOf(pp: J): MS {
  if Is(Get(pp, "protocolVersion"), "v1") then Ms(U("v1")) else if Is(Get(pp, "protocolVersion"), "v2") then Ms(U("v2")) else No
}
function VoucherLeg(pp: J, digest: Digest, recover: Recover): VR {
  var protocol := ProtocolOf(pp);
  var name := NonEmpty(Get(pp, "domainName"));
  var version := NonEmpty(Get(pp, "domainVersion"));
  var chain := Uint(Get(pp, "domainChainId"), 256);
  var contract := Address(Get(pp, "domainVerifyingContract"));
  var channel := HexField(Get(pp, "channelId"), 64);
  var v1 := Is(Get(pp, "protocolVersion"), "v1");
  var bits: nat := if v1 then 128 else 96;
  var cum := Uint(Get(pp, "cumulativeAmount"), bits);
  var settled := Uint(Get(pp, "channelSettled"), 96);
  var deposit := Uint(Get(pp, "channelDeposit"), 96);
  var close := SafeInt(Get(pp, "channelCloseRequestedAt"));
  var auth := if Truthy(Get(pp, "channelAuthorizedSigner")) then Address(Get(pp, "channelAuthorizedSigner")) else No;
  var payer := if Truthy(Get(pp, "channelPayer")) then Address(Get(pp, "channelPayer")) else No;
  var md := Get(pp, "minVoucherDelta");
  var mdGiven := Present(md) && !md.v.JNull?;
  var minDelta := if mdGiven then Uint(md, 96) else Int(0, U("0"));
  var sig := SigFields(pp);
  var rec := if sig.r.Ms? && sig.s.Ms? then Recovery(pp, sig.v) else NoId([]);
  if rec.TooBig? then VTooBig
  else
    var reasons :=
      Need(protocol.No?, U("protocolVersion is required and must be \"v1\" (legacy \"Tempo Stream Channel\" domain, uint128 amount) or \"v2\" (the shipped \"TIP20 Channel Reserve\" reference contract, uint96 amount) -- never guessed")) +
      Need(name.No?, U("domainName is required (EIP-712 domain field, never defaulted -- e.g. \"TIP20 Channel Reserve\" for v2)")) +
      Need(version.No?, U("domainVersion is required (EIP-712 domain field, never defaulted)")) +
      Need(chain.Nil?, U("domainChainId is required and must be a non-negative integer (EIP-712 domain field, never defaulted)")) +
      Need(contract.No?, U("domainVerifyingContract is required and must be a 20-byte hex address (the deployed channel-reserve contract -- a guessed value defeats domain separation)")) +
      Need(channel.No?, U("channelId is required and must be a 32-byte hex value")) +
      Need(cum.Nil?, U("cumulativeAmount is required and must be a non-negative integer fitting uint") + NatStr(bits) + (if protocol.Ms? then [] else U(" (width depends on protocolVersion)"))) +
      Need(settled.Nil?, U("channelSettled is required (the channel's on-file settled/highest-accepted cumulative amount, uint96 per ITIP20ChannelReserve.sol ChannelState -- supply \"0\" for a fresh channel)")) +
      Need(deposit.Nil?, U("channelDeposit is required (the channel's funded deposit cap, uint96)")) +
      Need(close.Nil?, U("channelCloseRequestedAt is required (uint32 timestamp; supply \"0\" for an open channel)")) +
      Need(Truthy(Get(pp, "channelAuthorizedSigner")) && auth.No?, U("channelAuthorizedSigner, if supplied, must be a 20-byte hex address")) +
      Need(Truthy(Get(pp, "channelPayer")) && payer.No?, U("channelPayer, if supplied, must be a 20-byte hex address")) +
      Need(auth.No? && payer.No?, U("either channelAuthorizedSigner or channelPayer is required, to know which address a voucher must be signed by")) +
      Need(mdGiven && minDelta.Nil?, U("minVoucherDelta, if supplied, must be a non-negative integer")) +
      sig.reasons +
      (if sig.r.Ms? && sig.s.Ms? && rec.NoId? then [rec.reason] else []);
    var channel0x := if channel.Ms? then Ms(U("0x") + channel.s) else No;
    if |reasons| > 0 then V(Voucher("VOUCHER_INDETERMINATE", reasons, No, No, No, Show(cum), Show(settled), Show(deposit), No, protocol, contract, channel0x, false))
    else if name.No? || version.No? || chain.Nil? || contract.No? || channel.No? || cum.Nil? || settled.Nil? || deposit.Nil? || close.Nil? || minDelta.Nil? || sig.r.No? || sig.s.No? || !rec.Id? then VTooBig
    else
      var dg := digest(v1, name.s, version.s, chain.n, contract.s, channel.s, cum.n);
      var got := recover(sig.r.s, sig.s.s, rec.id, dg);
      var expected := if auth.Ms? then auth else payer;
      var hex := Ms(U("0x") + dg);
      var full := Voucher("", [], hex, No, expected, Show(cum), Show(settled), Show(deposit), No, protocol, contract, channel0x, false);
      if got.Failed? then V(full.(verdict := "VOUCHER_RECOVERY_FAILED", reasons := [U("signature recovery failed: ") + got.msg]))
      else
        var signer := U("0x") + got.address;
        var signed := full.(recovered := Ms(signer));
        var delta := cum.n - settled.n;
        if got.highS then V(signed.(verdict := "VOUCHER_NON_CANONICAL_SIGNATURE", reasons := [U("signature s value is not canonical (high-S) -- rejected per the MPP session spec\U{2019}s \"enforce canonical (low-s) signatures\" step")]))
        else if expected != Ms(signer) then V(signed.(verdict := "VOUCHER_SIGNER_MISMATCH", reasons := [U("recovered signer does not match channelAuthorizedSigner/channelPayer")]))
        else if close.n != 0 then V(signed.(verdict := "VOUCHER_CHANNEL_CLOSING", reasons := [U("channelCloseRequestedAt is nonzero -- the channel has an outstanding close request, per the session spec\U{2019}s \"channel.closeRequestedAt == 0\" step")]))
        else if cum.n < settled.n then V(signed.(verdict := "VOUCHER_STALE_AMOUNT", reasons := [U("cumulativeAmount is below the channel\U{2019}s on-file settled amount -- a stale or reordered voucher")], delta := Ms(U("0")), noted := true))
        else if cum.n == settled.n then V(signed.(verdict := "VOUCHER_IDEMPOTENT_RETRY", delta := Ms(U("0")), noted := true))
        else if delta < minDelta.n then V(signed.(verdict := "VOUCHER_INSUFFICIENT_DELTA", reasons := [U("delta since last settled amount is below minVoucherDelta")], delta := Ms(Dec(delta))))
        else if cum.n > deposit.n then V(signed.(verdict := "VOUCHER_EXCEEDS_DEPOSIT", reasons := [U("cumulativeAmount exceeds channelDeposit -- the channel is not funded to cover this voucher")], delta := Ms(Dec(delta))))
        else V(signed.(verdict := "VOUCHER_VALID", delta := Ms(Dec(delta))))
}

// Memo leg
datatype Flag = Unset | Set(b: bool)
datatype Memo = Memo(verdict: string, reasons: seq<str>, value: MS, isZero: Flag, matched: Flag, utf8: Flag)
datatype MR = MThrew | M(m: Memo)
predicate Cont(b: int) { 128 <= b <= 191 }
function Utf8(b: seq<int>): bool decreases |b| {
  if |b| == 0 then true
  else if b[0] < 128 then Utf8(b[1..])
  else if 194 <= b[0] <= 223 then |b| >= 2 && Cont(b[1]) && Utf8(b[2..])
  else if 224 <= b[0] <= 239 then
    |b| >= 3 && (if b[0] == 224 then 160 <= b[1] <= 191 else if b[0] == 237 then 128 <= b[1] <= 159 else Cont(b[1])) && Cont(b[2]) && Utf8(b[3..])
  else if 240 <= b[0] <= 244 then
    |b| >= 4 && (if b[0] == 240 then 144 <= b[1] <= 191 else if b[0] == 244 then 128 <= b[1] <= 143 else Cont(b[1])) && Cont(b[2]) && Cont(b[3]) && Utf8(b[4..])
  else false
}
function Bytes(s: str): seq<int> { seq(|s| / 2, i requires 0 <= i < |s| / 2 => Nibble(s[2 * i]) * 16 + Nibble(s[2 * i + 1])) }
function DropZeros(b: seq<int>): seq<int> decreases |b| { if |b| > 0 && b[|b| - 1] == 0 then DropZeros(b[..|b| - 1]) else b }
function MemoLeg(pp: J): MR {
  var value := Get(pp, "memoValue");
  if value.None? || value.v.JNull? || Is(value, "") then M(Memo("MEMO_SKIPPED", [], No, Unset, Unset, Unset))
  else
    var hex := HexField(value, 64);
    if hex.No? then
      var text := Prim(value.v);
      if text.Bad? then MThrew
      else M(Memo("MEMO_MALFORMED", [U("memo.value must be a 32-byte (bytes32) hex value per TIP-20\U{2019}s fixed memo field")], Ms(text.s), Unset, Unset, Unset))
    else
      var zero := forall i | 0 <= i < |hex.s| :: hex.s[i] == 48;
      var e := Get(pp, "memoExpectedReferenceHash");
      var given := Present(e) && !e.v.JNull?;
      var exp := if given then HexField(e, 64) else No;
      var matched := if given && exp.Ms? then Set(exp.s == hex.s) else Unset;
      var utf8 := if Is(Get(pp, "memoExpectedEncoding"), "utf8") then Set(Utf8(DropZeros(Bytes(hex.s)))) else Unset;
      var verdict := if zero then "MEMO_EMPTY" else if matched == Set(false) then "MEMO_REFERENCE_MISMATCH" else "MEMO_VALID";
      M(Memo(verdict, Need(given && exp.No?, U("memo.expectedReferenceHash, if supplied, must be a 32-byte hex value")), Ms(U("0x") + hex.s), Set(zero), matched, utf8))
}

// Challenge leg
datatype Www = Www(id: str, realm: str, intent: str, amount: str, currency: str, recipient: str, escrow: str, channel: MS, minDelta: MS, chainId: MS, expires: MS)
datatype CR = CThrew | Indeterminate(reasons: seq<str>) | Wellformed(w: Www)
function Echo(v: Opt): T { if !Present(v) then Txt([]) else Prim(v.v) }
function ChallengeLeg(pp: J): CR {
  var id := NonEmpty(Get(pp, "challengeId"));
  var realm := NonEmpty(Get(pp, "challengeRealm"));
  var mt := Get(pp, "challengeMethod");
  var intent := Get(pp, "challengeIntent");
  var a := Get(pp, "challengeAmount");
  var amount := if a.Some? && (a.v.JStr? || a.v.JNum?) then (var t := Prim(a.v); if t.Txt? && |Trim(t.s)| > 0 then Ms(t.s) else No) else No;
  var currency := NonEmpty(Get(pp, "challengeCurrency"));
  var recipient := NonEmpty(Get(pp, "challengeRecipient"));
  var escrow := Address(Get(pp, "challengeEscrowContract"));
  var c := Get(pp, "challengeChannelId");
  var channel := if Present(c) then HexField(c, 64) else No;
  var reasons :=
    Need(id.No?, U("challenge.id is required and must be non-empty -- this node never mints an authoritative id (that would require holding a server-side HMAC secret, out of scope by the red lines), the caller\U{2019}s own server issues and binds it per draft-httpauth-payment-00")) +
    Need(realm.No?, U("challenge.realm is required")) +
    Need(Present(mt) && !Is(mt, "tempo"), U("challenge.method must be \"tempo\" for this node (other MPP methods are out of scope)")) +
    Need(!Is(intent, "session") && !Is(intent, "charge"), U("challenge.intent must be \"session\" or \"charge\"")) +
    Need(amount.No?, U("challenge.amount is required")) +
    Need(currency.No?, U("challenge.currency is required")) +
    Need(recipient.No?, U("challenge.recipient is required (a receiving address string -- never a private key; this node never holds or generates key material, and never becomes the merchant of record on the caller\U{2019}s behalf)")) +
    Need(escrow.No?, U("challenge.escrowContract is required and must be a 20-byte hex address (methodDetails.escrowContract per the Tempo session/charge method spec)")) +
    Need(Present(c) && channel.No?, U("challenge.channelId, if supplied, must be a 32-byte hex value"));
  if |reasons| > 0 || id.No? || realm.No? || amount.No? || currency.No? || recipient.No? || escrow.No? || intent.None? || !intent.v.JStr? then Indeterminate(reasons)
  else
    var md := Get(pp, "challengeMinVoucherDelta");
    var cid := Get(pp, "challengeChainId");
    var mdt := Echo(md);
    var cidt := Echo(cid);
    if mdt.Bad? || cidt.Bad? then CThrew
    else Wellformed(Www(id.s, realm.s, intent.v.s, amount.s, currency.s, recipient.s, escrow.s,
      if channel.Ms? then Ms(U("0x") + channel.s) else No,
      if Present(md) then Ms(mdt.s) else No, if Present(cid) then Ms(cidt.s) else No, NonEmpty(Get(pp, "challengeExpires"))))
}

// Receipt leg
datatype Big = NotInt | BigIs(n: int)
function Based(s: str, base: int): Big {
  if |s| > 0 && (forall i | 0 <= i < |s| :: 0 <= Nibble(s[i]) < base) then BigIs(Digits(s, base)) else NotInt
}
// BigInt(text)
function ToBigInt(t: str): Big {
  var s := Trim(t);
  if |s| >= 2 && s[0] == 48 && (s[1] == 120 || s[1] == 88) then Based(s[2..], 16)
  else if |s| >= 2 && s[0] == 48 && (s[1] == 111 || s[1] == 79) then Based(s[2..], 8)
  else if |s| >= 2 && s[0] == 48 && (s[1] == 98 || s[1] == 66) then Based(s[2..], 2)
  else if |s| >= 1 && s[0] == 45 then (var m := Based(s[1..], 10); if m.BigIs? then BigIs(-m.n) else NotInt)
  else if |s| >= 1 && s[0] == 43 then Based(s[1..], 10)
  else if |s| == 0 then BigIs(0)
  else Based(s, 10)
}
datatype Receipt = Receipt(intent: str, timestamp: J, channel: MS, challengeId: str, cumulative: MS, spent: MS, digest: MS, subject: J)
datatype RR = RR(verdict: string, receipt: seq<Receipt>)
function OrNull(v: Opt): J { if Truthy(v) then v.v else JNull }
function Withheld(why: string): RR { RR(why, []) }
function ReceiptLeg(pp: J, v: Voucher, c: CR): RR {
  if !c.Wellformed? then Withheld("RECEIPT_WITHHELD_CHALLENGE_INDETERMINATE")
  else if v.verdict != "VOUCHER_VALID" && v.verdict != "VOUCHER_IDEMPOTENT_RETRY" then Withheld("RECEIPT_WITHHELD_VOUCHER_INVALID")
  else if v.contract != Ms(c.w.escrow) then Withheld("RECEIPT_WITHHELD_CONTRACT_MISMATCH")
  else if c.w.channel.Ms? && c.w.channel != v.channel then Withheld("RECEIPT_WITHHELD_CHANNEL_MISMATCH")
  else
    var delta := if v.delta.Ms? then ToBigInt(v.delta.s) else BigIs(0);
    var required := ToBigInt(c.w.amount);
    if v.verdict == "VOUCHER_VALID" && required.BigIs? && delta.BigIs? && delta.n < required.n then Withheld("RECEIPT_WITHHELD_INSUFFICIENT_AMOUNT")
    else RR("RECEIPT_EMITTED", [Receipt(c.w.intent, OrNull(Get(pp, "now")), v.channel, c.w.id, v.cumulative, v.delta, v.digest, OrNull(Get(pp, "subjectExecutionHash")))])
}
datatype Out = Outside | Threw | Done(voucher: Voucher, memo: Memo, challenge: CR, receipt: RR, reasons: seq<str>)
const Scope: string := "Verifies a Tempo Machine Payments Protocol (MPP) session voucher offline (ecrecover, no RPC/database lookup), validates a TIP-20 32-byte memo structurally, and validates/renders a merchant-side HTTP 402 Payment challenge plus a Payment-Receipt-shaped binding to an optional subject execution_hash. Never holds a private key, never signs, never escrows third-party funds, never initiates a payment, never operates a live endpoint -- every field is caller-supplied and echoed, nothing is fetched or resolved independently. Sources: github.com/tempoxyz/mpp-specs (MIT/Apache-2) and github.com/tempoxyz/tempo tips/verify/src/TIP20ChannelReserve.sol (primary contract source for the Voucher typehash and ChannelState fields)."
const SettleNote: string := "Off-chain MPP session acceptance and on-chain TIP20ChannelReserve.settle() apply the SAME cumulativeAmount at two different layers with different strictness: settle() reverts AmountNotIncreasing when cumulativeAmount <= channel.settled (strict increase only), while the off-chain session server treats cumulativeAmount === settled as an idempotent retry (safe to accept, no double-charge). This node reports the off-chain verdict."
function ChallengeReasons(c: CR): seq<str> { if c.Indeterminate? then c.reasons else [] }
function Model(pp: J, digest: Digest, recover: Recover): Out {
  var v := VoucherLeg(pp, digest, recover);
  if v.VTooBig? then Outside
  else
    var m := MemoLeg(pp);
    var c := ChallengeLeg(pp);
    if m.MThrew? || c.CThrew? then Threw
    else Done(v.v, m.m, c, ReceiptLeg(pp, v.v, c), v.v.reasons + m.m.reasons + ChallengeReasons(c))
}
// SPEC
function Val(n: N): int { if n.Int? then n.n else 0 }
function Sx(m: MS): str { if m.Ms? then m.s else [] }
predicate IsV1(pp: J) { Is(Get(pp, "protocolVersion"), "v1") }
function CumIn(pp: J): N { Uint(Get(pp, "cumulativeAmount"), if IsV1(pp) then 128 else 96) }
function SettledIn(pp: J): N { Uint(Get(pp, "channelSettled"), 96) }
function DepositIn(pp: J): N { Uint(Get(pp, "channelDeposit"), 96) }
function CloseIn(pp: J): N { SafeInt(Get(pp, "channelCloseRequestedAt")) }
function AuthIn(pp: J): MS { if Truthy(Get(pp, "channelAuthorizedSigner")) then Address(Get(pp, "channelAuthorizedSigner")) else No }
function PayerIn(pp: J): MS { if Truthy(Get(pp, "channelPayer")) then Address(Get(pp, "channelPayer")) else No }
function Expected(pp: J): MS { if AuthIn(pp).Ms? then AuthIn(pp) else PayerIn(pp) }
predicate MinGiven(pp: J) { var m := Get(pp, "minVoucherDelta"); m.Some? && !m.v.JNull? && !Is(m, "") }
function MinDeltaIn(pp: J): int { if MinGiven(pp) then Val(Uint(Get(pp, "minVoucherDelta"), 96)) else 0 }
function RecIn(pp: J): RecId { Recovery(pp, SigFields(pp).v) }
predicate HasRS(pp: J) { SigFields(pp).r.Ms? && SigFields(pp).s.Ms? }
// The input cannot be answered: the recovery marker needs EIP-155 arithmetic beyond exact doubles.
predicate TooBigIn(pp: J) {
  var y := SafeInt(Get(pp, "yParity"));
  var v := if Present(Get(pp, "v")) then SafeInt(Get(pp, "v")) else SigFields(pp).v;
  var c := SafeInt(Get(pp, "domainChainId"));
  HasRS(pp) && !(y.Int? && (y.n == 0 || y.n == 1)) && v.Int? && v.n >= 35 && c.Int? && (v.n > 9007199254740991 || c.n * 2 + 36 > 9007199254740991)
}
// Every field the voucher leg needs is there and well formed.
predicate Complete(pp: J) {
  (IsV1(pp) || Is(Get(pp, "protocolVersion"), "v2")) &&
  NonEmpty(Get(pp, "domainName")).Ms? && NonEmpty(Get(pp, "domainVersion")).Ms? && Uint(Get(pp, "domainChainId"), 256).Int? &&
  Address(Get(pp, "domainVerifyingContract")).Ms? && HexField(Get(pp, "channelId"), 64).Ms? &&
  CumIn(pp).Int? && SettledIn(pp).Int? && DepositIn(pp).Int? && CloseIn(pp).Int? &&
  (Truthy(Get(pp, "channelAuthorizedSigner")) ==> AuthIn(pp).Ms?) && (Truthy(Get(pp, "channelPayer")) ==> PayerIn(pp).Ms?) &&
  (AuthIn(pp).Ms? || PayerIn(pp).Ms?) && (MinGiven(pp) ==> Uint(Get(pp, "minVoucherDelta"), 96).Int?) &&
  SigFields(pp).reasons == [] && HasRS(pp) && RecIn(pp).Id?
}
function DigestIn(pp: J, digest: Digest): str {
  digest(IsV1(pp), Sx(NonEmpty(Get(pp, "domainName"))), Sx(NonEmpty(Get(pp, "domainVersion"))), Val(Uint(Get(pp, "domainChainId"), 256)),
    Sx(Address(Get(pp, "domainVerifyingContract"))), Sx(HexField(Get(pp, "channelId"), 64)), Val(CumIn(pp)))
}
function GotIn(pp: J, digest: Digest, recover: Recover): Rec {
  recover(Sx(SigFields(pp).r), Sx(SigFields(pp).s), if RecIn(pp).Id? then RecIn(pp).id else 0, DigestIn(pp, digest))
}
// A canonical signature by the expected address.
predicate Signed(pp: J, digest: Digest, recover: Recover) {
  var g := GotIn(pp, digest, recover);
  Complete(pp) && g.Recovered? && !g.highS && Expected(pp) == Ms(U("0x") + g.address)
}
predicate Open(pp: J, digest: Digest, recover: Recover) { Signed(pp, digest, recover) && Val(CloseIn(pp)) == 0 }
function Over(pp: J): int { Val(CumIn(pp)) - Val(SettledIn(pp)) }
predicate MemoGiven(pp: J) { var m := Get(pp, "memoValue"); m.Some? && !m.v.JNull? && !Is(m, "") }
function MemoHex(pp: J): MS { HexField(Get(pp, "memoValue"), 64) }
predicate AllZero(pp: J) { forall i | 0 <= i < |Sx(MemoHex(pp))| :: Sx(MemoHex(pp))[i] == 48 }
predicate OtherRef(pp: J) {
  var e := Get(pp, "memoExpectedReferenceHash");
  e.Some? && !e.v.JNull? && !Is(e, "") && HexField(e, 64).Ms? && HexField(e, 64).s != Sx(MemoHex(pp))
}
predicate RefOk(pp: J) { var e := Get(pp, "memoExpectedReferenceHash"); e.Some? && !e.v.JNull? && !Is(e, "") && HexField(e, 64).Ms? }
function Echoed(v: Opt): MS { if v.Some? && !Is(v, "") && Prim(v.v).Txt? then Ms(Prim(v.v).s) else No }
function MemoText(pp: J): str { var m := Get(pp, "memoValue"); if m.Some? && Prim(m.v).Txt? then Prim(m.v).s else [] }
predicate MemoFault(pp: J) { MemoGiven(pp) && MemoHex(pp).No? && Prim(Get(pp, "memoValue").v).Bad? }
predicate ChallengeOk(pp: J) {
  var a := Get(pp, "challengeAmount"); var m := Get(pp, "challengeMethod"); var c := Get(pp, "challengeChannelId");
  NonEmpty(Get(pp, "challengeId")).Ms? && NonEmpty(Get(pp, "challengeRealm")).Ms? && (m.None? || Is(m, "") || Is(m, "tempo")) &&
  (Is(Get(pp, "challengeIntent"), "session") || Is(Get(pp, "challengeIntent"), "charge")) &&
  a.Some? && (a.v.JStr? || a.v.JNum?) && Prim(a.v).Txt? && |Trim(Prim(a.v).s)| > 0 &&
  NonEmpty(Get(pp, "challengeCurrency")).Ms? && NonEmpty(Get(pp, "challengeRecipient")).Ms? && Address(Get(pp, "challengeEscrowContract")).Ms? &&
  (c.Some? && !Is(c, "") ==> HexField(c, 64).Ms?)
}
predicate ChallengeFault(pp: J) { ChallengeOk(pp) && (Echo(Get(pp, "challengeMinVoucherDelta")).Bad? || Echo(Get(pp, "challengeChainId")).Bad?) }
function AmountText(pp: J): str { var a := Get(pp, "challengeAmount"); if a.Some? && Prim(a.v).Txt? then Prim(a.v).s else [] }
predicate Paid(v: Voucher) { v.verdict == "VOUCHER_VALID" || v.verdict == "VOUCHER_IDEMPOTENT_RETRY" }
// A new voucher must cover the amount the challenge asks for.
predicate Short(pp: J, v: Voucher) {
  var need := ToBigInt(AmountText(pp));
  var d := if v.delta.Ms? then ToBigInt(v.delta.s) else BigIs(0);
  v.verdict == "VOUCHER_VALID" && need.BigIs? && d.BigIs? && d.n < need.n
}
predicate ChannelAgrees(pp: J, v: Voucher) {
  var c := Get(pp, "challengeChannelId");
  c.Some? && !Is(c, "") ==> v.channel == Ms(U("0x") + Sx(HexField(c, 64)))
}

lemma RecTooBig(pp: J)
  ensures HasRS(pp) ==> (Recovery(pp, SigFields(pp).v).TooBig? <==> TooBigIn(pp))
  ensures SigFields(pp).reasons == [] ==> HasRS(pp)
{
  hide U, NatStr, Dec, SafeInt, HexField, AllHex, Strip, Trim, Half, Nibble;
}
lemma VoucherFacts(pp: J, digest: Digest, recover: Recover)
  requires !TooBigIn(pp)
  ensures var r := VoucherLeg(pp, digest, recover); r.V?
  ensures var v := VoucherLeg(pp, digest, recover).v; (v.verdict == "VOUCHER_INDETERMINATE" <==> !Complete(pp)) && (v.digest == No <==> !Complete(pp)) && (Complete(pp) ==> v.digest == Ms(U("0x") + DigestIn(pp, digest)))
  ensures var v := VoucherLeg(pp, digest, recover).v; (v.verdict == "VOUCHER_RECOVERY_FAILED" <==> Complete(pp) && GotIn(pp, digest, recover).Failed?)
  ensures var v := VoucherLeg(pp, digest, recover).v; var g := GotIn(pp, digest, recover); (v.verdict == "VOUCHER_NON_CANONICAL_SIGNATURE" <==> Complete(pp) && g.Recovered? && g.highS)
  ensures var v := VoucherLeg(pp, digest, recover).v; var g := GotIn(pp, digest, recover); (v.verdict == "VOUCHER_SIGNER_MISMATCH" <==> Complete(pp) && g.Recovered? && !g.highS && Expected(pp) != Ms(U("0x") + g.address))
  ensures var v := VoucherLeg(pp, digest, recover).v; (v.verdict == "VOUCHER_CHANNEL_CLOSING" <==> Signed(pp, digest, recover) && Val(CloseIn(pp)) != 0)
  ensures var v := VoucherLeg(pp, digest, recover).v; (v.verdict == "VOUCHER_STALE_AMOUNT" <==> Open(pp, digest, recover) && Over(pp) < 0)
  ensures var v := VoucherLeg(pp, digest, recover).v; (v.verdict == "VOUCHER_IDEMPOTENT_RETRY" <==> Open(pp, digest, recover) && Over(pp) == 0)
  ensures var v := VoucherLeg(pp, digest, recover).v; (v.verdict == "VOUCHER_INSUFFICIENT_DELTA" <==> Open(pp, digest, recover) && Over(pp) > 0 && Over(pp) < MinDeltaIn(pp))
  ensures var v := VoucherLeg(pp, digest, recover).v; (v.verdict == "VOUCHER_EXCEEDS_DEPOSIT" <==> Open(pp, digest, recover) && Over(pp) > 0 && Over(pp) >= MinDeltaIn(pp) && Val(CumIn(pp)) > Val(DepositIn(pp)))
  ensures var v := VoucherLeg(pp, digest, recover).v; (v.verdict == "VOUCHER_VALID" <==> Open(pp, digest, recover) && Over(pp) > 0 && Over(pp) >= MinDeltaIn(pp) && Val(CumIn(pp)) <= Val(DepositIn(pp)))
  ensures var v := VoucherLeg(pp, digest, recover).v; v.delta == (if !Open(pp, digest, recover) then No else if Over(pp) <= 0 then Ms(U("0")) else Ms(Dec(Over(pp))))
  ensures var v := VoucherLeg(pp, digest, recover).v; (|v.reasons| == 0 <==> v.verdict == "VOUCHER_VALID" || v.verdict == "VOUCHER_IDEMPOTENT_RETRY") && v.cumulative == Show(CumIn(pp)) && v.settled == Show(SettledIn(pp)) && v.deposit == Show(DepositIn(pp))
  ensures var v := VoucherLeg(pp, digest, recover).v; v.recovered == (if Complete(pp) && GotIn(pp, digest, recover).Recovered? then Ms(U("0x") + GotIn(pp, digest, recover).address) else No) && v.expected == (if Complete(pp) then Expected(pp) else No)
  ensures var v := VoucherLeg(pp, digest, recover).v; v.protocol == (if IsV1(pp) then Ms(U("v1")) else if Is(Get(pp, "protocolVersion"), "v2") then Ms(U("v2")) else No) && v.noted == (Open(pp, digest, recover) && Over(pp) <= 0)
  ensures var v := VoucherLeg(pp, digest, recover).v; var ch := HexField(Get(pp, "channelId"), 64); v.channel == (if ch.Ms? then Ms(U("0x") + ch.s) else No) && v.contract == Address(Get(pp, "domainVerifyingContract"))
{
  RecTooBig(pp);
  hide U, NatStr, Dec, Uint, Address, HexField, NonEmpty, SafeInt, SigFields, Recovery, Truthy;
}
lemma MemoFacts(pp: J)
  ensures MemoLeg(pp).MThrew? <==> MemoFault(pp)
  ensures var r := MemoLeg(pp); r.M? ==> (r.m.verdict == "MEMO_SKIPPED" <==> !MemoGiven(pp)) && (r.m.verdict == "MEMO_MALFORMED" <==> MemoGiven(pp) && MemoHex(pp).No?)
  ensures var r := MemoLeg(pp); r.M? ==> (r.m.verdict == "MEMO_EMPTY" <==> MemoGiven(pp) && MemoHex(pp).Ms? && AllZero(pp))
  ensures var r := MemoLeg(pp); r.M? ==> (r.m.verdict == "MEMO_REFERENCE_MISMATCH" <==> MemoGiven(pp) && MemoHex(pp).Ms? && !AllZero(pp) && OtherRef(pp))
  ensures var r := MemoLeg(pp); r.M? ==> (r.m.verdict == "MEMO_VALID" <==> MemoGiven(pp) && MemoHex(pp).Ms? && !AllZero(pp) && !OtherRef(pp))
  ensures var r := MemoLeg(pp); r.M? ==> r.m.utf8 == (if MemoGiven(pp) && MemoHex(pp).Ms? && Is(Get(pp, "memoExpectedEncoding"), "utf8") then Set(Utf8(DropZeros(Bytes(MemoHex(pp).s)))) else Unset)
  ensures var r := MemoLeg(pp); r.M? ==> r.m.value == (if !MemoGiven(pp) then No else if MemoHex(pp).Ms? then Ms(U("0x") + MemoHex(pp).s) else Ms(MemoText(pp)))
  ensures var r := MemoLeg(pp); r.M? ==> r.m.isZero == (if MemoGiven(pp) && MemoHex(pp).Ms? then Set(AllZero(pp)) else Unset) && r.m.matched == (if MemoGiven(pp) && MemoHex(pp).Ms? && RefOk(pp) then Set(!OtherRef(pp)) else Unset)
{
  hide U, HexField, Prim, Utf8, DropZeros, Bytes;
  if MemoHex(pp).Ms? { assert Sx(MemoHex(pp)) == MemoHex(pp).s; }
}
lemma ChallengeFacts(pp: J)
  ensures var c := ChallengeLeg(pp); (c.CThrew? <==> ChallengeFault(pp)) && (c.Indeterminate? <==> !ChallengeOk(pp)) && (c.Indeterminate? ==> |c.reasons| > 0)
  ensures var c := ChallengeLeg(pp); c.Wellformed? ==> c.w.amount == AmountText(pp) && c.w.escrow == Sx(Address(Get(pp, "challengeEscrowContract")))
  ensures var c := ChallengeLeg(pp); c.Wellformed? ==> var cid := Get(pp, "challengeChannelId"); c.w.channel == (if cid.Some? && !Is(cid, "") then Ms(U("0x") + Sx(HexField(cid, 64))) else No)
  ensures var c := ChallengeLeg(pp); c.Wellformed? ==> c.w.id == Sx(NonEmpty(Get(pp, "challengeId"))) && c.w.realm == Sx(NonEmpty(Get(pp, "challengeRealm"))) && c.w.currency == Sx(NonEmpty(Get(pp, "challengeCurrency"))) && c.w.recipient == Sx(NonEmpty(Get(pp, "challengeRecipient")))
  ensures var c := ChallengeLeg(pp); c.Wellformed? ==> Get(pp, "challengeIntent") == Some(JStr(c.w.intent)) && c.w.expires == NonEmpty(Get(pp, "challengeExpires"))
  ensures var c := ChallengeLeg(pp); c.Wellformed? ==> c.w.minDelta == Echoed(Get(pp, "challengeMinVoucherDelta")) && c.w.chainId == Echoed(Get(pp, "challengeChainId"))
{
  hide U, HexField, NonEmpty, Address, Trim, Prim;
}
method TwinCompute(pp: J, digest: Digest, recover: Recover) returns (o: Out)
  ensures o.Outside? <==> TooBigIn(pp)
  ensures o.Threw? <==> !TooBigIn(pp) && (MemoFault(pp) || ChallengeFault(pp))
  ensures o.Done? ==> o.reasons == o.voucher.reasons + o.memo.reasons + ChallengeReasons(o.challenge)
  ensures o.Done? ==> (o.voucher.verdict == "VOUCHER_INDETERMINATE" <==> !Complete(pp)) && (o.voucher.digest == No <==> !Complete(pp))
  ensures o.Done? && Complete(pp) ==> o.voucher.digest == Ms(U("0x") + DigestIn(pp, digest))
  ensures o.Done? ==> (o.voucher.verdict == "VOUCHER_RECOVERY_FAILED" <==> Complete(pp) && GotIn(pp, digest, recover).Failed?)
  ensures o.Done? ==> (o.voucher.verdict == "VOUCHER_NON_CANONICAL_SIGNATURE" <==> Complete(pp) && GotIn(pp, digest, recover).Recovered? && GotIn(pp, digest, recover).highS)
  ensures o.Done? ==> (o.voucher.verdict == "VOUCHER_SIGNER_MISMATCH" <==> Complete(pp) && GotIn(pp, digest, recover).Recovered? && !GotIn(pp, digest, recover).highS && Expected(pp) != Ms(U("0x") + GotIn(pp, digest, recover).address))
  ensures o.Done? ==> (o.voucher.verdict == "VOUCHER_CHANNEL_CLOSING" <==> Signed(pp, digest, recover) && Val(CloseIn(pp)) != 0)
  ensures o.Done? ==> (o.voucher.verdict == "VOUCHER_STALE_AMOUNT" <==> Open(pp, digest, recover) && Val(CumIn(pp)) < Val(SettledIn(pp)))
  ensures o.Done? ==> (o.voucher.verdict == "VOUCHER_IDEMPOTENT_RETRY" <==> Open(pp, digest, recover) && Val(CumIn(pp)) == Val(SettledIn(pp)))
  ensures o.Done? ==> (o.voucher.verdict == "VOUCHER_INSUFFICIENT_DELTA" <==> Open(pp, digest, recover) && Over(pp) > 0 && Over(pp) < MinDeltaIn(pp))
  ensures o.Done? ==> (o.voucher.verdict == "VOUCHER_EXCEEDS_DEPOSIT" <==> Open(pp, digest, recover) && Over(pp) > 0 && Over(pp) >= MinDeltaIn(pp) && Val(CumIn(pp)) > Val(DepositIn(pp)))
  ensures o.Done? ==> (o.voucher.verdict == "VOUCHER_VALID" <==> Open(pp, digest, recover) && Over(pp) > 0 && Over(pp) >= MinDeltaIn(pp) && Val(CumIn(pp)) <= Val(DepositIn(pp)))
  ensures o.Done? ==> o.voucher.delta == (if !Open(pp, digest, recover) then No else if Over(pp) <= 0 then Ms(U("0")) else Ms(Dec(Over(pp))))
  ensures o.Done? ==> o.voucher.cumulative == Show(CumIn(pp)) && o.voucher.settled == Show(SettledIn(pp)) && o.voucher.deposit == Show(DepositIn(pp))
  ensures o.Done? ==> (o.memo.verdict == "MEMO_SKIPPED" <==> !MemoGiven(pp)) && (o.memo.verdict == "MEMO_MALFORMED" <==> MemoGiven(pp) && MemoHex(pp).No?)
  ensures o.Done? ==> (o.memo.verdict == "MEMO_EMPTY" <==> MemoGiven(pp) && MemoHex(pp).Ms? && AllZero(pp))
  ensures o.Done? ==> (o.memo.verdict == "MEMO_REFERENCE_MISMATCH" <==> MemoGiven(pp) && MemoHex(pp).Ms? && !AllZero(pp) && OtherRef(pp))
  ensures o.Done? ==> (o.memo.verdict == "MEMO_VALID" <==> MemoGiven(pp) && MemoHex(pp).Ms? && !AllZero(pp) && !OtherRef(pp))
  ensures o.Done? ==> o.memo.utf8 == (if MemoGiven(pp) && MemoHex(pp).Ms? && Is(Get(pp, "memoExpectedEncoding"), "utf8") then Set(Utf8(DropZeros(Bytes(MemoHex(pp).s)))) else Unset)
  ensures o.Done? ==> (o.challenge.Wellformed? <==> ChallengeOk(pp))
  ensures o.Done? ==> (o.receipt.verdict == "RECEIPT_WITHHELD_CHALLENGE_INDETERMINATE" <==> !ChallengeOk(pp))
  ensures o.Done? ==> (o.receipt.verdict == "RECEIPT_WITHHELD_VOUCHER_INVALID" <==> ChallengeOk(pp) && !Paid(o.voucher))
  ensures o.Done? ==> (o.receipt.verdict == "RECEIPT_WITHHELD_CONTRACT_MISMATCH" <==> ChallengeOk(pp) && Paid(o.voucher) && o.voucher.contract != Ms(Sx(Address(Get(pp, "challengeEscrowContract")))))
  ensures o.Done? ==> (o.receipt.verdict == "RECEIPT_WITHHELD_CHANNEL_MISMATCH" <==> ChallengeOk(pp) && Paid(o.voucher) && o.voucher.contract == Ms(Sx(Address(Get(pp, "challengeEscrowContract")))) && !ChannelAgrees(pp, o.voucher))
  ensures o.Done? ==> (o.receipt.verdict == "RECEIPT_WITHHELD_INSUFFICIENT_AMOUNT" <==> ChallengeOk(pp) && Paid(o.voucher) && o.voucher.contract == Ms(Sx(Address(Get(pp, "challengeEscrowContract")))) && ChannelAgrees(pp, o.voucher) && Short(pp, o.voucher))
  ensures o.Done? ==> (o.receipt.verdict == "RECEIPT_EMITTED" <==> ChallengeOk(pp) && Paid(o.voucher) && o.voucher.contract == Ms(Sx(Address(Get(pp, "challengeEscrowContract")))) && ChannelAgrees(pp, o.voucher) && !Short(pp, o.voucher))
  ensures o.Done? ==> |o.receipt.receipt| == (if o.receipt.verdict == "RECEIPT_EMITTED" then 1 else 0)
  ensures o.Done? && |o.receipt.receipt| == 1 ==> o.receipt.receipt[0].cumulative == o.voucher.cumulative && o.receipt.receipt[0].spent == o.voucher.delta && o.receipt.receipt[0].digest == o.voucher.digest && o.receipt.receipt[0].channel == o.voucher.channel
  ensures o.Done? && |o.receipt.receipt| == 1 ==> o.receipt.receipt[0].timestamp == OrNull(Get(pp, "now")) && o.receipt.receipt[0].subject == OrNull(Get(pp, "subjectExecutionHash"))
  ensures o.Done? ==> o.voucher.recovered == (if Complete(pp) && GotIn(pp, digest, recover).Recovered? then Ms(U("0x") + GotIn(pp, digest, recover).address) else No) && o.voucher.expected == (if Complete(pp) then Expected(pp) else No)
  ensures o.Done? ==> o.voucher.protocol == (if IsV1(pp) then Ms(U("v1")) else if Is(Get(pp, "protocolVersion"), "v2") then Ms(U("v2")) else No) && o.voucher.noted == (Open(pp, digest, recover) && Over(pp) <= 0)
  ensures o.Done? ==> o.voucher.channel == (if HexField(Get(pp, "channelId"), 64).Ms? then Ms(U("0x") + HexField(Get(pp, "channelId"), 64).s) else No) && o.voucher.contract == Address(Get(pp, "domainVerifyingContract"))
  ensures o.Done? ==> o.memo.value == (if !MemoGiven(pp) then No else if MemoHex(pp).Ms? then Ms(U("0x") + MemoHex(pp).s) else Ms(MemoText(pp)))
  ensures o.Done? ==> o.memo.isZero == (if MemoGiven(pp) && MemoHex(pp).Ms? then Set(AllZero(pp)) else Unset) && o.memo.matched == (if MemoGiven(pp) && MemoHex(pp).Ms? && RefOk(pp) then Set(!OtherRef(pp)) else Unset)
  ensures o.Done? && o.challenge.Wellformed? ==> o.challenge.w.id == Sx(NonEmpty(Get(pp, "challengeId"))) && o.challenge.w.realm == Sx(NonEmpty(Get(pp, "challengeRealm"))) && o.challenge.w.currency == Sx(NonEmpty(Get(pp, "challengeCurrency"))) && o.challenge.w.recipient == Sx(NonEmpty(Get(pp, "challengeRecipient")))
  ensures o.Done? && o.challenge.Wellformed? ==> Get(pp, "challengeIntent") == Some(JStr(o.challenge.w.intent)) && o.challenge.w.expires == NonEmpty(Get(pp, "challengeExpires"))
  ensures o.Done? && o.challenge.Wellformed? ==> o.challenge.w.amount == AmountText(pp) && o.challenge.w.escrow == Sx(Address(Get(pp, "challengeEscrowContract")))
  ensures o.Done? && o.challenge.Wellformed? ==> o.challenge.w.channel == (if Get(pp, "challengeChannelId").Some? && !Is(Get(pp, "challengeChannelId"), "") then Ms(U("0x") + Sx(HexField(Get(pp, "challengeChannelId"), 64))) else No) && o.challenge.w.minDelta == Echoed(Get(pp, "challengeMinVoucherDelta")) && o.challenge.w.chainId == Echoed(Get(pp, "challengeChainId"))
  ensures o.Done? && |o.receipt.receipt| == 1 ==> o.challenge.Wellformed? && o.receipt.receipt[0].intent == o.challenge.w.intent && o.receipt.receipt[0].challengeId == o.challenge.w.id
{
  o := Model(pp, digest, recover);
  Top(pp, digest, recover);
  if !TooBigIn(pp) {
    VoucherFacts(pp, digest, recover); MemoFacts(pp); ChallengeFacts(pp);
    if o.Done? { ReceiptFacts(pp, o.voucher, o.challenge); }
  }
}
lemma Top(pp: J, digest: Digest, recover: Recover)
  ensures VoucherLeg(pp, digest, recover).VTooBig? <==> TooBigIn(pp)
{
  if !TooBigIn(pp) { VoucherFacts(pp, digest, recover); }
  else {
    RecTooBig(pp);
    hide U, NatStr, Dec, Uint, Address, HexField, NonEmpty, SafeInt, SigFields, Recovery, Truthy, TooBigIn;
  }
}
lemma ReceiptFacts(pp: J, v: Voucher, c: CR)
  requires c == ChallengeLeg(pp) && !c.CThrew?
  ensures var r := ReceiptLeg(pp, v, c); (r.verdict == "RECEIPT_WITHHELD_CHALLENGE_INDETERMINATE" <==> !ChallengeOk(pp)) && (r.verdict == "RECEIPT_WITHHELD_VOUCHER_INVALID" <==> ChallengeOk(pp) && !Paid(v))
  ensures var r := ReceiptLeg(pp, v, c); var same := v.contract == Ms(Sx(Address(Get(pp, "challengeEscrowContract")))); (r.verdict == "RECEIPT_WITHHELD_CONTRACT_MISMATCH" <==> ChallengeOk(pp) && Paid(v) && !same) && (r.verdict == "RECEIPT_WITHHELD_CHANNEL_MISMATCH" <==> ChallengeOk(pp) && Paid(v) && same && !ChannelAgrees(pp, v))
  ensures var r := ReceiptLeg(pp, v, c); var same := v.contract == Ms(Sx(Address(Get(pp, "challengeEscrowContract")))); (r.verdict == "RECEIPT_WITHHELD_INSUFFICIENT_AMOUNT" <==> ChallengeOk(pp) && Paid(v) && same && ChannelAgrees(pp, v) && Short(pp, v)) && (r.verdict == "RECEIPT_EMITTED" <==> ChallengeOk(pp) && Paid(v) && same && ChannelAgrees(pp, v) && !Short(pp, v))
  ensures var r := ReceiptLeg(pp, v, c); |r.receipt| == (if r.verdict == "RECEIPT_EMITTED" then 1 else 0)
  ensures var r := ReceiptLeg(pp, v, c); |r.receipt| == 1 ==> r.receipt[0].cumulative == v.cumulative && r.receipt[0].spent == v.delta && r.receipt[0].digest == v.digest && r.receipt[0].channel == v.channel && r.receipt[0].timestamp == OrNull(Get(pp, "now")) && r.receipt[0].subject == OrNull(Get(pp, "subjectExecutionHash"))
  ensures var r := ReceiptLeg(pp, v, c); |r.receipt| == 1 ==> r.receipt[0].intent == c.w.intent && r.receipt[0].challengeId == c.w.id
{
  ChallengeFacts(pp);
  hide U, ToBigInt, ChallengeLeg, ChallengeOk, HexField, Address, OrNull, AmountText;
}
method AssertSpec(pp: J, digest: Digest, recover: Recover) {
  hide *;
  var o := TwinCompute(pp, digest, recover);
  assert o.Outside? <==> TooBigIn(pp);
  assert o.Threw? <==> !TooBigIn(pp) && (MemoFault(pp) || ChallengeFault(pp));
  assert o.Done? ==> o.reasons == o.voucher.reasons + o.memo.reasons + ChallengeReasons(o.challenge);
  assert o.Done? ==> (o.voucher.verdict == "VOUCHER_INDETERMINATE" <==> !Complete(pp)) && (o.voucher.digest == No <==> !Complete(pp));
  assert o.Done? && Complete(pp) ==> o.voucher.digest == Ms(U("0x") + DigestIn(pp, digest));
  assert o.Done? ==> (o.voucher.verdict == "VOUCHER_RECOVERY_FAILED" <==> Complete(pp) && GotIn(pp, digest, recover).Failed?);
  assert o.Done? ==> (o.voucher.verdict == "VOUCHER_NON_CANONICAL_SIGNATURE" <==> Complete(pp) && GotIn(pp, digest, recover).Recovered? && GotIn(pp, digest, recover).highS);
  assert o.Done? ==> (o.voucher.verdict == "VOUCHER_SIGNER_MISMATCH" <==> Complete(pp) && GotIn(pp, digest, recover).Recovered? && !GotIn(pp, digest, recover).highS && Expected(pp) != Ms(U("0x") + GotIn(pp, digest, recover).address));
  assert o.Done? ==> (o.voucher.verdict == "VOUCHER_CHANNEL_CLOSING" <==> Signed(pp, digest, recover) && Val(CloseIn(pp)) != 0);
  assert o.Done? ==> (o.voucher.verdict == "VOUCHER_STALE_AMOUNT" <==> Open(pp, digest, recover) && Val(CumIn(pp)) < Val(SettledIn(pp)));
  assert o.Done? ==> (o.voucher.verdict == "VOUCHER_IDEMPOTENT_RETRY" <==> Open(pp, digest, recover) && Val(CumIn(pp)) == Val(SettledIn(pp)));
  assert o.Done? ==> (o.voucher.verdict == "VOUCHER_INSUFFICIENT_DELTA" <==> Open(pp, digest, recover) && Over(pp) > 0 && Over(pp) < MinDeltaIn(pp));
  assert o.Done? ==> (o.voucher.verdict == "VOUCHER_EXCEEDS_DEPOSIT" <==> Open(pp, digest, recover) && Over(pp) > 0 && Over(pp) >= MinDeltaIn(pp) && Val(CumIn(pp)) > Val(DepositIn(pp)));
  assert o.Done? ==> (o.voucher.verdict == "VOUCHER_VALID" <==> Open(pp, digest, recover) && Over(pp) > 0 && Over(pp) >= MinDeltaIn(pp) && Val(CumIn(pp)) <= Val(DepositIn(pp)));
  assert o.Done? ==> o.voucher.delta == (if !Open(pp, digest, recover) then No else if Over(pp) <= 0 then Ms(U("0")) else Ms(Dec(Over(pp))));
  assert o.Done? ==> o.voucher.cumulative == Show(CumIn(pp)) && o.voucher.settled == Show(SettledIn(pp)) && o.voucher.deposit == Show(DepositIn(pp));
  assert o.Done? ==> (o.memo.verdict == "MEMO_SKIPPED" <==> !MemoGiven(pp)) && (o.memo.verdict == "MEMO_MALFORMED" <==> MemoGiven(pp) && MemoHex(pp).No?);
  assert o.Done? ==> (o.memo.verdict == "MEMO_EMPTY" <==> MemoGiven(pp) && MemoHex(pp).Ms? && AllZero(pp));
  assert o.Done? ==> (o.memo.verdict == "MEMO_REFERENCE_MISMATCH" <==> MemoGiven(pp) && MemoHex(pp).Ms? && !AllZero(pp) && OtherRef(pp));
  assert o.Done? ==> (o.memo.verdict == "MEMO_VALID" <==> MemoGiven(pp) && MemoHex(pp).Ms? && !AllZero(pp) && !OtherRef(pp));
  assert o.Done? ==> o.memo.utf8 == (if MemoGiven(pp) && MemoHex(pp).Ms? && Is(Get(pp, "memoExpectedEncoding"), "utf8") then Set(Utf8(DropZeros(Bytes(MemoHex(pp).s)))) else Unset);
  assert o.Done? ==> (o.challenge.Wellformed? <==> ChallengeOk(pp));
  assert o.Done? ==> (o.receipt.verdict == "RECEIPT_WITHHELD_CHALLENGE_INDETERMINATE" <==> !ChallengeOk(pp));
  assert o.Done? ==> (o.receipt.verdict == "RECEIPT_WITHHELD_VOUCHER_INVALID" <==> ChallengeOk(pp) && !Paid(o.voucher));
  assert o.Done? ==> (o.receipt.verdict == "RECEIPT_WITHHELD_CONTRACT_MISMATCH" <==> ChallengeOk(pp) && Paid(o.voucher) && o.voucher.contract != Ms(Sx(Address(Get(pp, "challengeEscrowContract")))));
  assert o.Done? ==> (o.receipt.verdict == "RECEIPT_WITHHELD_CHANNEL_MISMATCH" <==> ChallengeOk(pp) && Paid(o.voucher) && o.voucher.contract == Ms(Sx(Address(Get(pp, "challengeEscrowContract")))) && !ChannelAgrees(pp, o.voucher));
  assert o.Done? ==> (o.receipt.verdict == "RECEIPT_WITHHELD_INSUFFICIENT_AMOUNT" <==> ChallengeOk(pp) && Paid(o.voucher) && o.voucher.contract == Ms(Sx(Address(Get(pp, "challengeEscrowContract")))) && ChannelAgrees(pp, o.voucher) && Short(pp, o.voucher));
  assert o.Done? ==> (o.receipt.verdict == "RECEIPT_EMITTED" <==> ChallengeOk(pp) && Paid(o.voucher) && o.voucher.contract == Ms(Sx(Address(Get(pp, "challengeEscrowContract")))) && ChannelAgrees(pp, o.voucher) && !Short(pp, o.voucher));
  assert o.Done? ==> |o.receipt.receipt| == (if o.receipt.verdict == "RECEIPT_EMITTED" then 1 else 0);
  assert o.Done? && |o.receipt.receipt| == 1 ==> o.receipt.receipt[0].cumulative == o.voucher.cumulative && o.receipt.receipt[0].spent == o.voucher.delta && o.receipt.receipt[0].digest == o.voucher.digest && o.receipt.receipt[0].channel == o.voucher.channel;
  assert o.Done? && |o.receipt.receipt| == 1 ==> o.receipt.receipt[0].timestamp == OrNull(Get(pp, "now")) && o.receipt.receipt[0].subject == OrNull(Get(pp, "subjectExecutionHash"));
  assert o.Done? ==> o.voucher.recovered == (if Complete(pp) && GotIn(pp, digest, recover).Recovered? then Ms(U("0x") + GotIn(pp, digest, recover).address) else No) && o.voucher.expected == (if Complete(pp) then Expected(pp) else No);
  assert o.Done? ==> o.voucher.protocol == (if IsV1(pp) then Ms(U("v1")) else if Is(Get(pp, "protocolVersion"), "v2") then Ms(U("v2")) else No) && o.voucher.noted == (Open(pp, digest, recover) && Over(pp) <= 0);
  assert o.Done? ==> o.voucher.channel == (if HexField(Get(pp, "channelId"), 64).Ms? then Ms(U("0x") + HexField(Get(pp, "channelId"), 64).s) else No) && o.voucher.contract == Address(Get(pp, "domainVerifyingContract"));
  assert o.Done? ==> o.memo.value == (if !MemoGiven(pp) then No else if MemoHex(pp).Ms? then Ms(U("0x") + MemoHex(pp).s) else Ms(MemoText(pp)));
  assert o.Done? ==> o.memo.isZero == (if MemoGiven(pp) && MemoHex(pp).Ms? then Set(AllZero(pp)) else Unset) && o.memo.matched == (if MemoGiven(pp) && MemoHex(pp).Ms? && RefOk(pp) then Set(!OtherRef(pp)) else Unset);
  assert o.Done? && o.challenge.Wellformed? ==> o.challenge.w.id == Sx(NonEmpty(Get(pp, "challengeId"))) && o.challenge.w.realm == Sx(NonEmpty(Get(pp, "challengeRealm"))) && o.challenge.w.currency == Sx(NonEmpty(Get(pp, "challengeCurrency"))) && o.challenge.w.recipient == Sx(NonEmpty(Get(pp, "challengeRecipient")));
  assert o.Done? && o.challenge.Wellformed? ==> Get(pp, "challengeIntent") == Some(JStr(o.challenge.w.intent)) && o.challenge.w.expires == NonEmpty(Get(pp, "challengeExpires"));
  assert o.Done? && o.challenge.Wellformed? ==> o.challenge.w.amount == AmountText(pp) && o.challenge.w.escrow == Sx(Address(Get(pp, "challengeEscrowContract")));
  assert o.Done? && o.challenge.Wellformed? ==> o.challenge.w.channel == (if Get(pp, "challengeChannelId").Some? && !Is(Get(pp, "challengeChannelId"), "") then Ms(U("0x") + Sx(HexField(Get(pp, "challengeChannelId"), 64))) else No) && o.challenge.w.minDelta == Echoed(Get(pp, "challengeMinVoucherDelta")) && o.challenge.w.chainId == Echoed(Get(pp, "challengeChainId"));
  assert o.Done? && |o.receipt.receipt| == 1 ==> o.challenge.Wellformed? && o.receipt.receipt[0].intent == o.challenge.w.intent && o.receipt.receipt[0].challengeId == o.challenge.w.id;
}
lemma ExampleRead()
{
  assert Trim([32, 9, 97, 32]) == [97] && Strip([48, 120, 49]) == [49] && Strip([48, 88]) == [];
  assert Nibble(48) == 0 && Nibble(57) == 9 && Nibble(65) == 10 && Nibble(70) == 15 && Nibble(97) == 10 && Nibble(102) == 15 && Nibble(103) == -1;
  assert LowerHex([65, 70, 48, 97]) == [97, 102, 48, 97];
  assert NatStr(0) == [48] && NatStr(10) == [49, 48] && Half(130) == NatStr(65) && Dec(-7) == [45, 55];
  assert Pow2(0) == 1 && Pow2(3) == 8;
  assert Digits([49, 50], 10) == 12 && Digits([49, 48], 16) == 16;
}
lemma ExampleUtf8()
{
  assert Utf8([]) && Utf8([65]) && Utf8([194, 128]) && !Utf8([193, 128]) && !Utf8([128]) && !Utf8([245, 128, 128, 128]);
  assert Utf8([224, 160, 128]) && !Utf8([224, 159, 191]) && Utf8([237, 159, 191]) && !Utf8([237, 160, 128]);
  assert Utf8([240, 144, 128, 128]) && !Utf8([240, 143, 191, 191]) && Utf8([244, 143, 191, 191]) && !Utf8([244, 144, 128, 128]);
  assert DropZeros([65, 0, 0]) == [65] && DropZeros([0]) == [];
}
lemma ExampleNibble()
{
  assert Nibble(47) == -1 && Nibble(58) == -1 && Nibble(64) == -1 && Nibble(71) == -1 && Nibble(96) == -1 && Nibble(103) == -1;
  assert Strip([48, 88, 49]) == [49] && Strip([48]) == [48] && Strip([48, 121]) == [48, 121];
  assert !Space(8) && Space(9) && Space(13) && !Space(14) && Space(32) && !Space(33) && Space(160) && Space(5760);
  assert !Space(8191) && Space(8192) && Space(8202) && !Space(8203) && Space(8232) && Space(8233) && Space(8239) && Space(8287) && Space(12288) && Space(65279);
}
lemma ExampleNumbers()
{
  assert Dec(0) == [48] && Dec(5) == [53] && Dec(-1) == [45, 49];
  assert Half(128) == NatStr(64) && Half(131) == NatStr(65) + U(".5");
  assert Based([55], 8) == BigIs(7) && Based([56], 8) == NotInt && Based([], 10) == NotInt;
  assert ToBigInt([48, 111, 55]) == BigIs(7) && ToBigInt([48, 79, 55]) == BigIs(7);
  assert ToBigInt([48, 98, 49]) == BigIs(1) && ToBigInt([48, 66, 49]) == BigIs(1);
  assert ToBigInt([48, 120, 49]) == BigIs(1) && ToBigInt([48, 88, 49]) == BigIs(1);
  assert ToBigInt([45, 53]) == BigIs(-5) && ToBigInt([43, 55]) == BigIs(7);
  assert ToBigInt([]) == BigIs(0) && ToBigInt([53]) == BigIs(5) && ToBigInt([46]) == NotInt;
}
lemma ExampleText()
{
  assert Item(JNull) == Txt([]) && Joined([]) == Txt([]) && Joined([JStr([97])]) == Txt([97]);
  assert Joined([JStr([98])]) == Txt([98]) && Joined([JStr([97]), JStr([98])]) == Txt([97] + U(",") + [98]);
  assert Prim(JBool(true)) == Txt(U("true")) && Prim(JBool(false)) == Txt(U("false")) && Prim(JNull) == Txt(U("null"));
  assert Prim(JObj([])) == Txt(U("[object Object]"));
  assert Need(true, [1]) == [[1]] && Need(false, [1]) == [];
}
lemma ExampleFields()
{
  assert Whole(None) == Nil && Whole(Some(JBool(true))) == Nil;
  assert Whole(Some(JNum(0.0, [48]))) == Int(0, [48]) && Whole(Some(JNum(-1.0, [45, 49]))) == Nil && Whole(Some(JNum(1.5, [49]))) == Nil;
  assert !Truthy(None) && !Truthy(Some(JNull)) && !Truthy(Some(JNum(0.0, [48]))) && !Truthy(Some(JStr([]))) && Truthy(Some(JStr([48]))) && Truthy(Some(JArr([])));
  assert !Present(None) && Present(Some(JNull));
}
