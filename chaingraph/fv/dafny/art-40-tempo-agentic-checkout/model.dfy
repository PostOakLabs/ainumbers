// Target: art-40-tempo-agentic-checkout
// compute(pp) over the raw tagged input; all defaulting, truthiness and lookup is here.
// Strings are seq<int> of UTF-16 code units. Numbers are their String(n) text ("-0" kept);
// this tool does no arithmetic on them. No float types, no assume/axiom.

datatype J = JUndef | JNull | JBool(b: bool) | JNum(t: seq<int>) | JStr(u: seq<int>)
           | JArr(a: seq<J>) | JObj(f: seq<Field>) | JOther
datatype Field = Field(k: seq<int>, v: J)

datatype Binding = Manual | Acp | VisaTap | OnChain | Inherited(name: seq<int>)

function Units(s: string): seq<int>
{
  seq(|s|, i requires 0 <= i < |s| => s[i] as int)
}

predicate Nullish(v: J)
{
  v.JUndef? || v.JNull?
}

predicate Truthy(v: J)
{
  match v
  case JUndef => false
  case JNull => false
  case JBool(b) => b
  case JNum(t) => t != [48] && t != [45, 48] && t != [78, 97, 78]
  case JStr(u) => |u| != 0
  case _ => true
}

// v ?? d
function Coalesce(v: J, d: J): J
{
  if Nullish(v) then d else v
}

// v || d
function Or(v: J, d: J): J
{
  if Truthy(v) then v else d
}

predicate Known(v: J)
  decreases v
{
  match v
  case JOther => false
  case JArr(a) => forall i | 0 <= i < |a| :: Known(a[i])
  case JObj(f) => forall i | 0 <= i < |f| :: Known(f[i].v)
  case _ => true
}

// (rawRef ?? '') || 'ORD-REF'
function RawMemo(rawRef: J): J
{
  Or(Coalesce(rawRef, JStr([])), JStr(Units("ORD-REF")))
}

// memo.length > 32 for every input the kernel accepts (an object that claims a longer length throws)
predicate Over32(m: J)
{
  (m.JStr? && |m.u| > 32) || (m.JArr? && |m.a| > 32)
}

function MemoOf(rawRef: J): J
{
  var m := RawMemo(rawRef);
  if m.JStr? && |m.u| > 32 then JStr(m.u[..32])
  else if m.JArr? && |m.a| > 32 then JArr(m.a[..32])
  else m
}

function TruncatedOf(rawRef: J): bool
{
  Over32(RawMemo(rawRef))
}

predicate isAlphaNum(c: int)
{
  48 <= c <= 57 || 97 <= c <= 122 || 65 <= c <= 90
}

function lowerChar(c: int): int
{
  if 65 <= c <= 90 then c + 32 else c
}

function cleaned(s: seq<int>, i: int): seq<int>
  decreases |s| - i
{
  if i < 0 || i >= |s| then []
  else if isAlphaNum(s[i]) then [lowerChar(s[i])] + cleaned(s, i + 1)
  else cleaned(s, i + 1)
}

function {:opaque} padRight16(s: seq<int>): (r: seq<int>)
  ensures |r| == 16
{
  if |s| >= 16 then s[..16] else s + seq(16 - |s|, i => 48)
}

function hashAux(s: seq<int>, i: int, h: int): int
  decreases |s| - i
{
  if i < 0 || i >= |s| then h
  else hashAux(s, i + 1, ((h * 32) - h + s[i]) % 4294967296)
}

function hashOf(s: seq<int>): int
{
  hashAux(s, 0, 0)
}

function hexDigit(n: int): int
  requires 0 <= n < 16
{
  if n < 10 then n + 48 else n + 87
}

function hexDigits(h: int): seq<int>
  requires 0 <= h
  decreases h
{
  if h < 16 then [hexDigit(h)] else hexDigits(h / 16) + [hexDigit(h % 16)]
}

function {:opaque} padLeft4(d: seq<int>): (r: seq<int>)
  ensures |r| == 4
{
  if |d| >= 4 then d[..4] else seq(4 - |d|, i => 48) + d
}

function {:opaque} hex4(h: int): (r: seq<int>)
  ensures |r| == 4
{
  if h < 0 then [48, 48, 48, 48] else padLeft4(hexDigits(h))
}

// name || 'unknown'. A truthy non-string name makes the kernel throw.
function NameUnits(name: J): seq<int>
{
  if name.JStr? && |name.u| != 0 then name.u else Units("unknown")
}

function AddrOf(name: J): seq<int>
{
  var s := NameUnits(name);
  [48, 120] + padRight16(cleaned(s, 0)) + hex4(hashOf(s))
}

// String(protocol) as far as a property lookup can tell the difference
function KeyOf(v: J): seq<int>
  decreases v
{
  match v
  case JStr(u) => u
  case JArr(a) => if |a| == 1 then KeyOf(a[0]) else []
  case _ => []
}

// names that PROTOCOL_BINDINGS[...] finds on Object.prototype
predicate IsProtoName(k: seq<int>)
{
  k == Units("constructor") || k == Units("__defineGetter__") || k == Units("__defineSetter__") ||
  k == Units("hasOwnProperty") || k == Units("__lookupGetter__") || k == Units("__lookupSetter__") ||
  k == Units("isPrototypeOf") || k == Units("propertyIsEnumerable") || k == Units("toString") ||
  k == Units("valueOf") || k == Units("__proto__") || k == Units("toLocaleString")
}

function BindingOf(protocol: J): Binding
{
  var k := KeyOf(protocol);
  if k == [65, 67, 80] then Acp
  else if k == Units("Visa TAP") then VisaTap
  else if k == Units("On-chain Tempo tx") then OnChain
  else if IsProtoName(k) then Inherited(k)
  else Manual
}

function StandardOf(b: Binding): string
{
  match b
  case Acp => "ACP (Agentic Commerce Protocol)"
  case VisaTap => "Visa Trusted Agent Protocol (TAP)"
  case Manual => "ISO 20022 pacs.008 (FI-to-FI Customer Credit Transfer)"
  case OnChain => "Tempo MPP (HTTP 402 · live March 2026)"
  case Inherited(_) => ""
}

function FieldsOf(b: Binding): string
{
  match b
  case Acp => "ACP session.reference → memo · ACP buyer_agent → debtor · ACP merchant_agent → creditor"
  case VisaTap => "TAP.reference → memo · TAP.cardholder → debtor · TAP.merchant → creditor"
  case Manual => "RmtInf → memo · Dbtr → debtor · Cdtr → creditor · InstrAmt → instructed_amount"
  case OnChain => "tx.memo → remittance_information · tx.sender → debtor · tx.receiver → creditor · tx.amount → instructed_amount"
  case Inherited(_) => ""
}

datatype Out = Out(
  inDomain: bool,
  protocol: J,
  memo: J,
  truncated: bool,
  amount: J,
  stablecoin: J,
  senderName: J,
  receiverName: J,
  senderLei: J,
  receiverLei: J,
  creditorBic: J,
  settlementDate: J,
  network: string,
  tokenStandard: string,
  currency: string,
  messageType: string,
  chargeBearer: string,
  debtorAgentBic: string,
  senderAddr: seq<int>,
  receiverAddr: seq<int>,
  binding: Binding,
  standard: string,
  fieldsMapped: string
)

method TwinCompute(
  protocol: J,
  rawRef: J,
  senderName: J,
  senderLei: J,
  receiverName: J,
  receiverLei: J,
  amount: J,
  stablecoin: J,
  creditorBic: J,
  settlementDate: J
) returns (o: Out)
  requires true
  ensures o.inDomain <==> Known(protocol) && Known(rawRef) && Known(senderName) && Known(senderLei) && Known(receiverName) && Known(receiverLei) && Known(amount) && Known(stablecoin) && Known(creditorBic) && Known(settlementDate)
  // SPEC S1
  ensures o.protocol == Coalesce(protocol, JStr(Units("Manual ISO 20022")))
  // SPEC S2
  ensures o.memo == MemoOf(rawRef)
  // SPEC S3
  ensures o.truncated == TruncatedOf(rawRef)
  // SPEC S4
  ensures (o.memo.JStr? ==> |o.memo.u| <= 32) && (o.memo.JArr? ==> |o.memo.a| <= 32)
  // SPEC S5
  ensures o.truncated ==> (o.memo.JStr? && |o.memo.u| == 32) || (o.memo.JArr? && |o.memo.a| == 32)
  // SPEC S6
  ensures o.amount == Coalesce(amount, JNum([48]))
  // SPEC S7
  ensures o.stablecoin == Coalesce(stablecoin, JStr(Units("USDC")))
  // SPEC S8
  ensures o.senderName == Coalesce(senderName, JStr([]))
  // SPEC S9
  ensures o.receiverName == Coalesce(receiverName, JStr([]))
  // SPEC S10
  ensures o.senderLei == Or(senderLei, JNull)
  // SPEC S11
  ensures o.receiverLei == Or(receiverLei, JNull)
  // SPEC S12
  ensures o.creditorBic == Or(creditorBic, JStr(Units("TMPOXYZ1")))
  // SPEC S13
  ensures o.settlementDate == Or(settlementDate, JNull)
  // SPEC S14
  ensures o.network == "tempo-mainnet"
  // SPEC S15
  ensures o.tokenStandard == "TIP-20"
  // SPEC S16
  ensures o.currency == "USD"
  // SPEC S17
  ensures o.messageType == "pacs.008.001"
  // SPEC S18
  ensures o.chargeBearer == "SLEV"
  // SPEC S19
  ensures o.debtorAgentBic == "TMPOXYZ1"
  // SPEC S20
  ensures o.senderAddr == AddrOf(senderName)
  // SPEC S21
  ensures o.receiverAddr == AddrOf(receiverName)
  ensures o.binding == BindingOf(o.protocol)
  ensures o.standard == StandardOf(o.binding)
  ensures o.fieldsMapped == FieldsOf(o.binding)
  // stated without the helpers
  ensures |o.senderAddr| == 22 && o.senderAddr[0] == 48 && o.senderAddr[1] == 120
  ensures |o.receiverAddr| == 22 && o.receiverAddr[0] == 48 && o.receiverAddr[1] == 120
  ensures o.truncated && rawRef.JStr? ==> o.memo.JStr? && o.memo.u <= rawRef.u
  ensures rawRef.JStr? && 0 < |rawRef.u| <= 32 ==> o.memo == rawRef && !o.truncated
  ensures o.protocol.JNum? || o.protocol.JBool? || o.protocol.JObj? ==> o.binding == Manual
  ensures o.protocol == JStr([65, 67, 80]) || o.protocol == JArr([JStr([65, 67, 80])]) ==> o.binding == Acp
{
  o := Out(Known(protocol) && Known(rawRef) && Known(senderName) && Known(senderLei) &&
             Known(receiverName) && Known(receiverLei) && Known(amount) && Known(stablecoin) &&
             Known(creditorBic) && Known(settlementDate),
           Coalesce(protocol, JStr(Units("Manual ISO 20022"))),
           MemoOf(rawRef), TruncatedOf(rawRef),
           Coalesce(amount, JNum([48])),
           Coalesce(stablecoin, JStr(Units("USDC"))),
           Coalesce(senderName, JStr([])), Coalesce(receiverName, JStr([])),
           Or(senderLei, JNull), Or(receiverLei, JNull),
           Or(creditorBic, JStr(Units("TMPOXYZ1"))),
           Or(settlementDate, JNull),
           "tempo-mainnet", "TIP-20", "USD", "pacs.008.001", "SLEV", "TMPOXYZ1",
           AddrOf(senderName), AddrOf(receiverName),
           Manual, "", "");
  o := o.(binding := BindingOf(o.protocol));
  o := o.(standard := StandardOf(o.binding), fieldsMapped := FieldsOf(o.binding));
}

method TwinComputeFull(
  protocol: J, rawRef: J, senderName: J, senderLei: J, receiverName: J,
  receiverLei: J, amount: J, stablecoin: J, creditorBic: J, settlementDate: J
) returns (o: Out)
{
  o := TwinCompute(protocol, rawRef, senderName, senderLei, receiverName,
                   receiverLei, amount, stablecoin, creditorBic, settlementDate);
}

lemma MemoBound(rawRef: J)
  ensures MemoOf(rawRef).JStr? ==> |MemoOf(rawRef).u| <= 32
  ensures MemoOf(rawRef).JArr? ==> |MemoOf(rawRef).a| <= 32
{
}

lemma TruncIff(rawRef: J)
  ensures TruncatedOf(rawRef) == Over32(RawMemo(rawRef))
{
}

lemma HashAuxNonneg(s: seq<int>, i: int, h: int)
  requires 0 <= h
  decreases |s| - i
  ensures 0 <= hashAux(s, i, h)
{
  if 0 <= i < |s| {
    HashAuxNonneg(s, i + 1, ((h * 32) - h + s[i]) % 4294967296);
  }
}

lemma HashNonneg(s: seq<int>)
  ensures 0 <= hashOf(s)
{
  HashAuxNonneg(s, 0, 0);
}

// concrete witness: name "A-9z" (upper case, punctuation, padding, hash digits)
lemma AddrWitness()
  ensures AddrOf(JStr([65, 45, 57, 122])) == [48, 120, 97, 57, 122, 48, 48, 48, 48, 48, 48, 48, 48, 48, 48, 48, 48, 48, 49, 101, 51, 99]
{
  reveal padRight16();
  reveal padLeft4();
  reveal hex4();
  var s := [65, 45, 57, 122];
  assert cleaned(s, 3) == [122];
  assert cleaned(s, 2) == [57, 122];
  assert cleaned(s, 0) == [97, 57, 122];
  assert hashAux(s, 2, 2060) == hashAux(s, 3, 63917);
  assert hashOf(s) == 1981549;
  assert hexDigits(1981549) == [49, 101, 51, 99, 54, 100];
}

method AssertSpec(
  protocol: J,
  rawRef: J,
  senderName: J,
  senderLei: J,
  receiverName: J,
  receiverLei: J,
  amount: J,
  stablecoin: J,
  creditorBic: J,
  settlementDate: J
)
{
  var o := TwinCompute(protocol, rawRef, senderName, senderLei, receiverName,
                       receiverLei, amount, stablecoin, creditorBic, settlementDate);
  assert o.inDomain <==> Known(protocol) && Known(rawRef) && Known(senderName) && Known(senderLei) && Known(receiverName) && Known(receiverLei) && Known(amount) && Known(stablecoin) && Known(creditorBic) && Known(settlementDate);
  assert o.protocol == Coalesce(protocol, JStr(Units("Manual ISO 20022")));
  assert o.memo == MemoOf(rawRef);
  assert o.truncated == TruncatedOf(rawRef);
  assert (o.memo.JStr? ==> |o.memo.u| <= 32) && (o.memo.JArr? ==> |o.memo.a| <= 32);
  assert o.truncated ==> (o.memo.JStr? && |o.memo.u| == 32) || (o.memo.JArr? && |o.memo.a| == 32);
  assert o.amount == Coalesce(amount, JNum([48]));
  assert o.stablecoin == Coalesce(stablecoin, JStr(Units("USDC")));
  assert o.senderName == Coalesce(senderName, JStr([]));
  assert o.receiverName == Coalesce(receiverName, JStr([]));
  assert o.senderLei == Or(senderLei, JNull);
  assert o.receiverLei == Or(receiverLei, JNull);
  assert o.creditorBic == Or(creditorBic, JStr(Units("TMPOXYZ1")));
  assert o.settlementDate == Or(settlementDate, JNull);
  assert o.network == "tempo-mainnet";
  assert o.tokenStandard == "TIP-20";
  assert o.currency == "USD";
  assert o.messageType == "pacs.008.001";
  assert o.chargeBearer == "SLEV";
  assert o.debtorAgentBic == "TMPOXYZ1";
  assert o.senderAddr == AddrOf(senderName);
  assert o.receiverAddr == AddrOf(receiverName);
  assert o.binding == BindingOf(o.protocol);
  assert o.standard == StandardOf(o.binding);
  assert o.fieldsMapped == FieldsOf(o.binding);
  assert |o.senderAddr| == 22 && o.senderAddr[0] == 48 && o.senderAddr[1] == 120;
  assert |o.receiverAddr| == 22 && o.receiverAddr[0] == 48 && o.receiverAddr[1] == 120;
  assert o.truncated && rawRef.JStr? ==> o.memo.JStr? && o.memo.u <= rawRef.u;
  assert rawRef.JStr? && 0 < |rawRef.u| <= 32 ==> o.memo == rawRef && !o.truncated;
  assert o.protocol.JNum? || o.protocol.JBool? || o.protocol.JObj? ==> o.binding == Manual;
  assert o.protocol == JStr([65, 67, 80]) || o.protocol == JArr([JStr([65, 67, 80])]) ==> o.binding == Acp;
}
