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

// String(v) of a parsed JSON value. Bad is the TypeError raised for an object with its own "toString" key.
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
// x ?? '' then String(x).
function Coalesced(v: Opt): T { if v.None? || v.v.JNull? then Txt([]) else Prim(v.v) }
function Prop(v: Opt, k: string): Opt { if v.Some? then Get(v.v, k) else None }

const Order: seq<string> := ["id", "operationType", "transactionOperationId",
  "srcAssetId", "srcAssetLedgerInfoType", "srcAssetLedgerInfoId", "srcAccount", "srcAccountType",
  "dstAssetId", "dstAssetLedgerInfoType", "dstAssetLedgerInfoId", "destAccount", "dstAccountType",
  "transactionId", "amount", "execPlanId", "instructionSeq"]
function Concat(receipt: Opt, names: seq<string>): T decreases |names| {
  if |names| == 0 then Txt([])
  else
    var h := Coalesced(Prop(receipt, names[0]));
    var rest := Concat(receipt, names[1..]);
    if h.Bad? || rest.Bad? then Bad else Txt(h.s + rest.s)
}

function Strip(s: str): str { if |s| >= 2 && s[0] == 48 && (s[1] == 120 || s[1] == 88) then s[2..] else s }
function Nibble(c: int): int {
  if 48 <= c <= 57 then c - 48 else if 65 <= c <= 70 then c - 55 else if 97 <= c <= 102 then c - 87 else -1
}
datatype H = Fail(msg: str) | Bytes(b: seq<int>)
function Pairs(s: str, i: nat): H requires i <= |s| && |s| % 2 == 0 && i % 2 == 0 decreases |s| - i {
  if i == |s| then Bytes([])
  else
    var n1 := Nibble(s[i]);
    var n2 := Nibble(s[i + 1]);
    if n1 == -1 || n2 == -1 then Fail(U("hex string expected, got non-hex character \"") + [s[i], s[i + 1]] + U("\" at index ") + NatStr(i))
    else
      var rest := Pairs(s, i + 2);
      if rest.Fail? then rest else Bytes([n1 * 16 + n2] + rest.b)
}
function Hex(t: T): H {
  if t.Bad? then Fail(U("Cannot convert object to primitive value"))
  else
    var s := Strip(t.s);
    if |s| % 2 == 1 then Fail(U("hex string expected, got unpadded hex of length ") + NatStr(|s|))
    else Pairs(s, 0)
}

datatype Sig = Sig(result: bool, errors: seq<str>)
function Signature(sigText: T, keyText: T, digest: str, verify: (seq<int>, str, seq<int>) -> bool): Sig {
  var sg := Hex(sigText);
  if sg.Fail? then Sig(false, [sg.msg])
  else if |sg.b| != 65 then Sig(false, [U("signature must be 65 bytes (r||s||v), got ") + NatStr(|sg.b|)])
  else
    var key := Hex(keyText);
    if key.Fail? then Sig(false, [key.msg])
    else Sig(verify(sg.b[..64], digest, key.b), [])
}

datatype Flag = NoList | Is(b: bool)
datatype Arr = NotArray | Given(a: seq<J>)
datatype Out = Threw
             | Done(hashMatch: bool, computed: str, source: string, sigResult: bool, curve: string, hashFunc: string,
                    against: string, order: seq<string>, declared: Arr, consistent: Flag, errors: seq<str>, scope: string)

function AllSame(a: seq<J>, i: nat): bool requires i <= |a| && |a| <= |Order| decreases |a| - i {
  if i == |a| then true else a[i] == JStr(U(Order[i])) && AllSame(a, i + 1)
}
const Against: string := "caller-supplied verification_public_key (not independently resolved -- see FINP2P-VERIFY-BUILD-SPEC.md \U{A7}2)"
const Scope: string := "Signature and hash verified against supplied FinP2P material only. This node makes no assertion about ledger finality, settlement, or acceptance (FINP2P-VERIFY-BUILD-SPEC.md \U{A7}6)."

function Model(pp: J, hash: (bool, str) -> str, verify: (seq<int>, str, seq<int>) -> bool): Out {
  if pp.JNull? then Threw
  else
    var r := Get(pp, "receipt");
    var receipt := if r.Some? && !r.v.JNull? then r else None;
    var proof := Get(pp, "proof");
    var sha := Prop(proof, "hashFunc") == Some(JStr(U("sha3-256")));
    var name := if sha then "sha3-256" else "keccak_256";
    var text := Concat(receipt, Order);
    if text.Bad? then Threw
    else
      var digest := hash(sha, text.s);
      var list := Prop(proof, "hashListValues");
      var declared := if list.Some? && list.v.JArr? then Given(list.v.a) else NotArray;
      var listed := declared.Given? && |declared.a| > 0;
      var consistent := if listed then Is(|declared.a| == |Order| && AllSame(declared.a, 0)) else NoList;
      var hm := if listed then consistent.b else true;
      var source := if listed then "hashListValues" else "signature_digest";
      var sig := Signature(Coalesced(Prop(proof, "signature")), Coalesced(Get(pp, "verification_public_key")), digest, verify);
      Done(hm, U("0x") + digest, source, sig.result, "secp256k1", name, Against, Order, declared, consistent, sig.errors, Scope)
}

// SPEC
// Text of receipt field k: empty when the receipt or the field is missing or null.
function FieldText(pp: J, k: string): T {
  var v := Prop(Get(pp, "receipt"), k);
  if v.None? || v.v.JNull? then Txt([]) else Prim(v.v)
}
function S(pp: J, k: string): str { if FieldText(pp, k).Txt? then FieldText(pp, k).s else [] }
predicate Printable(pp: J) {
  FieldText(pp, "id").Txt? && FieldText(pp, "operationType").Txt? && FieldText(pp, "transactionOperationId").Txt? &&
  FieldText(pp, "srcAssetId").Txt? && FieldText(pp, "srcAssetLedgerInfoType").Txt? && FieldText(pp, "srcAssetLedgerInfoId").Txt? &&
  FieldText(pp, "srcAccount").Txt? && FieldText(pp, "srcAccountType").Txt? && FieldText(pp, "dstAssetId").Txt? &&
  FieldText(pp, "dstAssetLedgerInfoType").Txt? && FieldText(pp, "dstAssetLedgerInfoId").Txt? && FieldText(pp, "destAccount").Txt? &&
  FieldText(pp, "dstAccountType").Txt? && FieldText(pp, "transactionId").Txt? && FieldText(pp, "amount").Txt? &&
  FieldText(pp, "execPlanId").Txt? && FieldText(pp, "instructionSeq").Txt?
}
// The seventeen field texts in the documented order, with nothing between them.
function Message(pp: J): str {
  S(pp, "id") + (S(pp, "operationType") + (S(pp, "transactionOperationId") +
  (S(pp, "srcAssetId") + (S(pp, "srcAssetLedgerInfoType") + (S(pp, "srcAssetLedgerInfoId") + (S(pp, "srcAccount") + (S(pp, "srcAccountType") +
  (S(pp, "dstAssetId") + (S(pp, "dstAssetLedgerInfoType") + (S(pp, "dstAssetLedgerInfoId") + (S(pp, "destAccount") + (S(pp, "dstAccountType") +
  (S(pp, "transactionId") + (S(pp, "amount") + (S(pp, "execPlanId") + (S(pp, "instructionSeq") + []))))))))))))))))
}
predicate UsesSha(pp: J) { Prop(Get(pp, "proof"), "hashFunc") == Some(JStr(U("sha3-256"))) }
function Digest(pp: J, hash: (bool, str) -> str): str { hash(UsesSha(pp), Message(pp)) }
function ListGiven(pp: J): Opt { Prop(Get(pp, "proof"), "hashListValues") }
predicate Listed(pp: J) { ListGiven(pp).Some? && ListGiven(pp).v.JArr? && |ListGiven(pp).v.a| >= 1 }
predicate IsDocumented(a: seq<J>) {
  |a| == 17 &&
  a[0] == JStr(U("id")) && a[1] == JStr(U("operationType")) && a[2] == JStr(U("transactionOperationId")) &&
  a[3] == JStr(U("srcAssetId")) && a[4] == JStr(U("srcAssetLedgerInfoType")) && a[5] == JStr(U("srcAssetLedgerInfoId")) &&
  a[6] == JStr(U("srcAccount")) && a[7] == JStr(U("srcAccountType")) && a[8] == JStr(U("dstAssetId")) &&
  a[9] == JStr(U("dstAssetLedgerInfoType")) && a[10] == JStr(U("dstAssetLedgerInfoId")) && a[11] == JStr(U("destAccount")) &&
  a[12] == JStr(U("dstAccountType")) && a[13] == JStr(U("transactionId")) && a[14] == JStr(U("amount")) &&
  a[15] == JStr(U("execPlanId")) && a[16] == JStr(U("instructionSeq"))
}
// The text the tool hex-decodes: String(x ?? '') with a leading 0x or 0X removed.
function SigIn(pp: J): T { Coalesced(Prop(Get(pp, "proof"), "signature")) }
function KeyIn(pp: J): T { Coalesced(Get(pp, "verification_public_key")) }
predicate HexDigit(c: int) { 48 <= c <= 57 || 65 <= c <= 70 || 97 <= c <= 102 }
function Val(c: int): int { if c <= 57 then c - 48 else if c <= 70 then c - 55 else c - 87 }
predicate WellFormed(t: T) { t.Txt? && |Strip(t.s)| % 2 == 0 && forall i | 0 <= i < |Strip(t.s)| :: HexDigit(Strip(t.s)[i]) }
function Octets(t: T): seq<int> {
  var s := if WellFormed(t) then Strip(t.s) else [];
  seq(|s| / 2, i requires 0 <= i < |s| / 2 => 16 * Val(s[2 * i]) + Val(s[2 * i + 1]))
}
// k is the first pair of s that holds a character which is not a hex digit.
predicate FirstBad(s: str, k: nat) {
  2 * k + 2 <= |s| && (forall i | 0 <= i < 2 * k :: HexDigit(s[i])) && !(HexDigit(s[2 * k]) && HexDigit(s[2 * k + 1]))
}
function NotHexMessage(s: str, k: nat): str requires 2 * k + 2 <= |s| {
  U("hex string expected, got non-hex character \"") + [s[2 * k], s[2 * k + 1]] + U("\" at index ") + NatStr(2 * k)
}
// What is wrong with one hex input, if anything.
ghost predicate Reports(t: T, e: str) {
  if t.Bad? then e == U("Cannot convert object to primitive value")
  else
    var s := Strip(t.s);
    if |s| % 2 == 1 then e == U("hex string expected, got unpadded hex of length ") + NatStr(|s|)
    else forall k: nat :: FirstBad(s, k) ==> e == NotHexMessage(s, k)
}
predicate SigOk(pp: J) { WellFormed(SigIn(pp)) && |Octets(SigIn(pp))| == 65 }
// The r and s bytes: the signature without its last byte.
function SigHead(pp: J): seq<int> { if SigOk(pp) then Octets(SigIn(pp))[..64] else [] }
predicate Documented(pp: J) { Listed(pp) && IsDocumented(ListGiven(pp).v.a) }
function Declared(pp: J): Arr { if ListGiven(pp).Some? && ListGiven(pp).v.JArr? then Given(ListGiven(pp).v.a) else NotArray }
lemma AllSameIs(a: seq<J>, i: nat)
  requires i <= |a| && |a| <= |Order|
  ensures AllSame(a, i) <==> forall j | i <= j < |a| :: a[j] == JStr(U(Order[j]))
  decreases |a| - i
{
  hide U;
  if i < |a| { AllSameIs(a, i + 1); }
}
lemma ListIs(a: seq<J>)
  ensures (|a| == |Order| && AllSame(a, 0)) <==> IsDocumented(a)
{
  hide U;
  if |a| == |Order| {
    AllSameIs(a, 0);
    if IsDocumented(a) {
      forall j | 0 <= j < |a| ensures a[j] == JStr(U(Order[j])) {
        assert j == 0 || j == 1 || j == 2 || j == 3 || j == 4 || j == 5 || j == 6 || j == 7 || j == 8 || j == 9 || j == 10 || j == 11 || j == 12 || j == 13 || j == 14 || j == 15 || j == 16;
      }
    }
  }
}
function ModelReceipt(pp: J): Opt { var r := Get(pp, "receipt"); if r.Some? && !r.v.JNull? then r else None }
lemma Step(pp: J, i: nat)
  requires i < |Order|
  ensures var rest := Concat(ModelReceipt(pp), Order[i + 1..]); var h := FieldText(pp, Order[i]);
    Concat(ModelReceipt(pp), Order[i..]) == if h.Bad? || rest.Bad? then Bad else Txt(h.s + rest.s)
{
  assert Order[i..][0] == Order[i] && Order[i..][1..] == Order[i + 1..];
  assert Coalesced(Prop(ModelReceipt(pp), Order[i])) == FieldText(pp, Order[i]);
  hide Prim, Coalesced, FieldText, ModelReceipt, U;
}
function Glue(pp: J, i: nat): str requires i <= |Order| decreases |Order| - i { if i == |Order| then [] else S(pp, Order[i]) + Glue(pp, i + 1) }
predicate From(pp: J, i: nat) requires i <= |Order| { forall j | i <= j < |Order| :: FieldText(pp, Order[j]).Txt? }
lemma TailIs(pp: J, i: nat)
  requires i <= |Order|
  ensures Concat(ModelReceipt(pp), Order[i..]).Txt? <==> From(pp, i)
  ensures From(pp, i) ==> Concat(ModelReceipt(pp), Order[i..]) == Txt(Glue(pp, i))
  decreases |Order| - i
{
  hide Prim, Coalesced, FieldText, ModelReceipt, U, S;
  if i < |Order| {
    TailIs(pp, i + 1);
    Step(pp, i);
    reveal S;
  } else { assert Order[i..] == []; }
}
lemma GlueIs(pp: J)
  ensures Glue(pp, 0) == Message(pp)
{
  hide S;
  assert Glue(pp, 17) == [];
  assert Glue(pp, 16) == S(pp, "instructionSeq") + [];
  assert Glue(pp, 15) == S(pp, "execPlanId") + Glue(pp, 16);
  assert Glue(pp, 14) == S(pp, "amount") + Glue(pp, 15);
  assert Glue(pp, 13) == S(pp, "transactionId") + Glue(pp, 14);
  assert Glue(pp, 12) == S(pp, "dstAccountType") + Glue(pp, 13);
  assert Glue(pp, 11) == S(pp, "destAccount") + Glue(pp, 12);
  assert Glue(pp, 10) == S(pp, "dstAssetLedgerInfoId") + Glue(pp, 11);
  assert Glue(pp, 9) == S(pp, "dstAssetLedgerInfoType") + Glue(pp, 10);
  assert Glue(pp, 8) == S(pp, "dstAssetId") + Glue(pp, 9);
  assert Glue(pp, 7) == S(pp, "srcAccountType") + Glue(pp, 8);
  assert Glue(pp, 6) == S(pp, "srcAccount") + Glue(pp, 7);
  assert Glue(pp, 5) == S(pp, "srcAssetLedgerInfoId") + Glue(pp, 6);
  assert Glue(pp, 4) == S(pp, "srcAssetLedgerInfoType") + Glue(pp, 5);
  assert Glue(pp, 3) == S(pp, "srcAssetId") + Glue(pp, 4);
  assert Glue(pp, 2) == S(pp, "transactionOperationId") + Glue(pp, 3);
  assert Glue(pp, 1) == S(pp, "operationType") + Glue(pp, 2);
  assert Glue(pp, 0) == S(pp, "id") + Glue(pp, 1);
}
lemma PrintableIs(pp: J)
  ensures From(pp, 0) <==> Printable(pp)
{
  hide FieldText;
  assert Order[0] == "id";
  assert Order[1] == "operationType";
  assert Order[2] == "transactionOperationId";
  assert Order[3] == "srcAssetId";
  assert Order[4] == "srcAssetLedgerInfoType";
  assert Order[5] == "srcAssetLedgerInfoId";
  assert Order[6] == "srcAccount";
  assert Order[7] == "srcAccountType";
  assert Order[8] == "dstAssetId";
  assert Order[9] == "dstAssetLedgerInfoType";
  assert Order[10] == "dstAssetLedgerInfoId";
  assert Order[11] == "destAccount";
  assert Order[12] == "dstAccountType";
  assert Order[13] == "transactionId";
  assert Order[14] == "amount";
  assert Order[15] == "execPlanId";
  assert Order[16] == "instructionSeq";
  if Printable(pp) {
    forall j | 0 <= j < |Order| ensures FieldText(pp, Order[j]).Txt? {
      assert j == 0 || j == 1 || j == 2 || j == 3 || j == 4 || j == 5 || j == 6 || j == 7 || j == 8 || j == 9 || j == 10 || j == 11 || j == 12 || j == 13 || j == 14 || j == 15 || j == 16;
    }
  }
}
lemma ConcatIs(pp: J)
  ensures Concat(ModelReceipt(pp), Order).Txt? <==> Printable(pp)
  ensures Printable(pp) ==> Concat(ModelReceipt(pp), Order) == Txt(Message(pp))
{
  hide Prim, Coalesced, FieldText, ModelReceipt, U, Concat, S;
  TailIs(pp, 0); PrintableIs(pp); GlueIs(pp);
  assert Order[0..] == Order;
}
predicate AllHex(s: str, a: int, b: int) requires 0 <= a <= b <= |s| { forall j | a <= j < b :: HexDigit(s[j]) }
lemma PairsIs(s: str, i: nat)
  requires i <= |s| && |s| % 2 == 0 && i % 2 == 0
  ensures Pairs(s, i).Bytes? <==> AllHex(s, i, |s|)
  ensures Pairs(s, i).Bytes? ==> |Pairs(s, i).b| == (|s| - i) / 2
  ensures Pairs(s, i).Bytes? ==> forall m | 0 <= m < (|s| - i) / 2 :: Pairs(s, i).b[m] == 16 * Val(s[i + 2 * m]) + Val(s[i + 2 * m + 1])
  ensures Pairs(s, i).Fail? && AllHex(s, 0, i) ==> forall k: nat :: FirstBad(s, k) ==> Pairs(s, i).msg == NotHexMessage(s, k)
  decreases |s| - i
{
  hide U, NatStr;
  if i < |s| {
    PairsIs(s, i + 2);
    assert Nibble(s[i]) != -1 <==> HexDigit(s[i]);
    assert Nibble(s[i + 1]) != -1 <==> HexDigit(s[i + 1]);
    if HexDigit(s[i]) && HexDigit(s[i + 1]) {
      assert Nibble(s[i]) == Val(s[i]) && Nibble(s[i + 1]) == Val(s[i + 1]);
      if Pairs(s, i).Bytes? {
        forall m | 0 <= m < (|s| - i) / 2 ensures Pairs(s, i).b[m] == 16 * Val(s[i + 2 * m]) + Val(s[i + 2 * m + 1]) {
          if m > 0 { assert i + 2 * m == i + 2 + 2 * (m - 1); }
        }
      }
    } else if AllHex(s, 0, i) {
      forall k: nat | FirstBad(s, k) ensures Pairs(s, i).msg == NotHexMessage(s, k) {
        assert 2 * k == i;
      }
    }
  }
}
lemma HexIs(t: T)
  ensures Hex(t).Bytes? <==> WellFormed(t)
  ensures Hex(t).Bytes? ==> Hex(t).b == Octets(t)
  ensures Hex(t).Fail? ==> Reports(t, Hex(t).msg)
{
  hide U, NatStr, Strip;
  if t.Txt? && |Strip(t.s)| % 2 == 0 { PairsIs(Strip(t.s), 0); }
}
lemma SigIs(a: T, k: T, digest: str, verify: (seq<int>, str, seq<int>) -> bool)
  ensures var g := Signature(a, k, digest, verify); var ok := WellFormed(a) && |Octets(a)| == 65;
    (g.result <==> ok && WellFormed(k) && verify(Octets(a)[..64], digest, Octets(k))) && |g.errors| == (if ok && WellFormed(k) then 0 else 1)
  ensures var g := Signature(a, k, digest, verify); !WellFormed(a) ==> |g.errors| == 1 && Reports(a, g.errors[0])
  ensures var g := Signature(a, k, digest, verify); WellFormed(a) && |Octets(a)| != 65 ==> g.errors == [U("signature must be 65 bytes (r||s||v), got ") + NatStr(|Octets(a)|)]
  ensures var g := Signature(a, k, digest, verify); WellFormed(a) && |Octets(a)| == 65 && !WellFormed(k) ==> |g.errors| == 1 && Reports(k, g.errors[0])
{
  HexIs(a); HexIs(k);
  hide Hex, Reports, U, NatStr, WellFormed, Octets;
}
method TwinCompute(pp: J, hash: (bool, str) -> str, verify: (seq<int>, str, seq<int>) -> bool) returns (o: Out)
  ensures o.Threw? <==> pp.JNull? || !Printable(pp)
  ensures o.Done? ==> o.hashFunc == (if UsesSha(pp) then "sha3-256" else "keccak_256")
  ensures o.Done? ==> o.computed == U("0x") + hash(UsesSha(pp), Message(pp))
  ensures o.Done? ==> (o.hashMatch <==> (Listed(pp) ==> Documented(pp)))
  ensures o.Done? ==> o.source == (if Listed(pp) then "hashListValues" else "signature_digest")
  ensures o.Done? ==> o.consistent == (if Listed(pp) then Is(Documented(pp)) else NoList)
  ensures o.Done? ==> o.declared == Declared(pp)
  ensures o.Done? ==> o.curve == "secp256k1" && o.order == Order && o.against == Against && o.scope == Scope
  ensures o.Done? ==> (o.sigResult <==> SigOk(pp) && WellFormed(KeyIn(pp)) && verify(SigHead(pp), Digest(pp, hash), Octets(KeyIn(pp))))
  ensures o.Done? ==> |o.errors| == (if SigOk(pp) && WellFormed(KeyIn(pp)) then 0 else 1)
  ensures o.Done? && !WellFormed(SigIn(pp)) ==> |o.errors| == 1 && Reports(SigIn(pp), o.errors[0])
  ensures o.Done? && WellFormed(SigIn(pp)) && |Octets(SigIn(pp))| != 65 ==> o.errors == [U("signature must be 65 bytes (r||s||v), got ") + NatStr(|Octets(SigIn(pp))|)]
  ensures o.Done? && SigOk(pp) && !WellFormed(KeyIn(pp)) ==> |o.errors| == 1 && Reports(KeyIn(pp), o.errors[0])
{
  o := Model(pp, hash, verify);
  Threws(pp, hash, verify);
  if o.Done? { HashPart(pp, hash, verify); SigPart(pp, hash, verify); }
}
lemma Threws(pp: J, hash: (bool, str) -> str, verify: (seq<int>, str, seq<int>) -> bool)
  ensures Model(pp, hash, verify).Threw? <==> pp.JNull? || !Printable(pp)
{
  ConcatIs(pp);
  hide Concat, Printable, Message, Signature, Coalesced, U, AllSame, Prop;
  reveal Prop;
}
lemma HashPart(pp: J, hash: (bool, str) -> str, verify: (seq<int>, str, seq<int>) -> bool)
  requires Model(pp, hash, verify).Done?
  ensures var o := Model(pp, hash, verify); o.hashFunc == (if UsesSha(pp) then "sha3-256" else "keccak_256") && o.computed == U("0x") + hash(UsesSha(pp), Message(pp))
  ensures var o := Model(pp, hash, verify); (o.hashMatch <==> (Listed(pp) ==> Documented(pp))) && o.source == (if Listed(pp) then "hashListValues" else "signature_digest")
  ensures var o := Model(pp, hash, verify); o.consistent == (if Listed(pp) then Is(Documented(pp)) else NoList)
  ensures var o := Model(pp, hash, verify); o.declared == Declared(pp)
  ensures var o := Model(pp, hash, verify); o.curve == "secp256k1" && o.order == Order && o.against == Against && o.scope == Scope
{
  ConcatIs(pp);
  if Listed(pp) { ListIs(ListGiven(pp).v.a); }
  hide Concat, Printable, Message, Signature, Coalesced, U, AllSame, IsDocumented;
}
lemma SigPart(pp: J, hash: (bool, str) -> str, verify: (seq<int>, str, seq<int>) -> bool)
  requires Model(pp, hash, verify).Done?
  ensures var o := Model(pp, hash, verify); (o.sigResult <==> SigOk(pp) && WellFormed(KeyIn(pp)) && verify(SigHead(pp), Digest(pp, hash), Octets(KeyIn(pp)))) && |o.errors| == (if SigOk(pp) && WellFormed(KeyIn(pp)) then 0 else 1)
  ensures var o := Model(pp, hash, verify); !WellFormed(SigIn(pp)) ==> |o.errors| == 1 && Reports(SigIn(pp), o.errors[0])
  ensures var o := Model(pp, hash, verify); WellFormed(SigIn(pp)) && |Octets(SigIn(pp))| != 65 ==> o.errors == [U("signature must be 65 bytes (r||s||v), got ") + NatStr(|Octets(SigIn(pp))|)]
  ensures var o := Model(pp, hash, verify); SigOk(pp) && !WellFormed(KeyIn(pp)) ==> |o.errors| == 1 && Reports(KeyIn(pp), o.errors[0])
{
  ConcatIs(pp);
  SigIs(SigIn(pp), KeyIn(pp), Digest(pp, hash), verify);
  hide Concat, Printable, Message, Signature, Coalesced, U, AllSame, WellFormed, Octets, Reports, NatStr;
}
method AssertSpec(pp: J, hash: (bool, str) -> str, verify: (seq<int>, str, seq<int>) -> bool) {
  hide *;
  var o := TwinCompute(pp, hash, verify);
  assert o.Threw? <==> pp.JNull? || !Printable(pp);
  assert o.Done? ==> o.hashFunc == (if UsesSha(pp) then "sha3-256" else "keccak_256");
  assert o.Done? ==> o.computed == U("0x") + hash(UsesSha(pp), Message(pp));
  assert o.Done? ==> (o.hashMatch <==> (Listed(pp) ==> Documented(pp)));
  assert o.Done? ==> o.source == (if Listed(pp) then "hashListValues" else "signature_digest");
  assert o.Done? ==> o.consistent == (if Listed(pp) then Is(Documented(pp)) else NoList);
  assert o.Done? ==> o.declared == Declared(pp);
  assert o.Done? ==> o.curve == "secp256k1" && o.order == Order && o.against == Against && o.scope == Scope;
  assert o.Done? ==> (o.sigResult <==> SigOk(pp) && WellFormed(KeyIn(pp)) && verify(SigHead(pp), Digest(pp, hash), Octets(KeyIn(pp))));
  assert o.Done? ==> |o.errors| == (if SigOk(pp) && WellFormed(KeyIn(pp)) then 0 else 1);
  assert o.Done? && !WellFormed(SigIn(pp)) ==> |o.errors| == 1 && Reports(SigIn(pp), o.errors[0]);
  assert o.Done? && WellFormed(SigIn(pp)) && |Octets(SigIn(pp))| != 65 ==> o.errors == [U("signature must be 65 bytes (r||s||v), got ") + NatStr(|Octets(SigIn(pp))|)];
  assert o.Done? && SigOk(pp) && !WellFormed(KeyIn(pp)) ==> |o.errors| == 1 && Reports(KeyIn(pp), o.errors[0]);
}
lemma ExampleHex()
{
  assert Nibble(48) == 0 && Nibble(57) == 9 && Nibble(65) == 10 && Nibble(70) == 15 && Nibble(97) == 10 && Nibble(102) == 15;
  assert Nibble(47) == -1 && Nibble(58) == -1 && Nibble(71) == -1 && Nibble(96) == -1 && Nibble(103) == -1;
  assert Strip([48, 120, 49]) == [49] && Strip([48, 88]) == [] && Strip([49, 120]) == [49, 120];
}
lemma ExampleText()
{
  assert NatStr(0) == [48] && NatStr(63) == [54, 51] && NatStr(100) == [49, 48, 48];
  assert Item(JNull) == Txt([]) && Joined([]) == Txt([]);
}
