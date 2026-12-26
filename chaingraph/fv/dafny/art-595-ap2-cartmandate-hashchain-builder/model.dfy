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

// ---- cart items (shared by the AP2 CartMandate tools) ----

predicate NonEmpty(v: Opt) { v.Some? && v.v.JStr? && |Trim(v.v.s)| > 0 }
function Str(v: Opt, fallback: str): str { if NonEmpty(v) then Trim(v.v.s) else fallback }
datatype Item = Item(sku: str, description: str, quantity: real, qText: str, unit: real, uText: str, currency: str)
predicate PositiveNum(v: Opt) { v.Some? && v.v.JNum? && v.v.r > 0.0 }
predicate NonNegNum(v: Opt) { v.Some? && v.v.JNum? && v.v.r >= 0.0 }
predicate ValidFields(i: Opt) {
  NonEmpty(Prop(i, U("sku"))) && NonEmpty(Prop(i, U("description"))) && NonEmpty(Prop(i, U("currency")))
  && PositiveNum(Prop(i, U("quantity"))) && NonNegNum(Prop(i, U("unit_price")))
}
predicate ValidItem(x: J) { x.JObj? && ValidFields(Some(x)) }
function ItemOf(x: J): Item requires ValidItem(x) {
  var i := Some(x);
  var q := Prop(i, U("quantity")).v; var p := Prop(i, U("unit_price")).v;
  Item(Trim(Prop(i, U("sku")).v.s), Trim(Prop(i, U("description")).v.s), q.r, q.t, p.r, p.t, Trim(Prop(i, U("currency")).v.s))
}
function At(index: nat): str { U("cart_items[") + IntStr(index) + U("]") }
function ItemReasons(x: J, index: nat): seq<str> {
  if !x.JObj? then [At(index) + U(" must be an object")] else
  var i := Some(x);
  (if NonEmpty(Prop(i, U("sku"))) then [] else [At(index) + U(".sku is required (non-empty string)")])
  + (if NonEmpty(Prop(i, U("description"))) then [] else [At(index) + U(".description is required (non-empty string)")])
  + (if NonEmpty(Prop(i, U("currency"))) then [] else [At(index) + U(".currency is required (non-empty string)")])
  + (if PositiveNum(Prop(i, U("quantity"))) then [] else [At(index) + U(".quantity is required and must be a positive finite number")])
  + (if NonNegNum(Prop(i, U("unit_price"))) then [] else [At(index) + U(".unit_price is required and must be a non-negative finite number")])
}
datatype Items = Items(items: seq<Item>, reasons: seq<str>)
opaque function ReadItems(a: seq<J>, i: nat): Items requires i <= |a| decreases |a| - i {
  if i == |a| then Items([], []) else
  var rest := ReadItems(a, i + 1);
  Items((if ValidItem(a[i]) then [ItemOf(a[i])] else []) + rest.items, ItemReasons(a[i], i) + rest.reasons)
}
// No reason is recorded exactly when every entry is valid, and then the items are the entries in order.
lemma ItemsOK(a: seq<J>, i: nat)
  requires i <= |a|
  ensures ReadItems(a, i).reasons == [] <==> forall k | i <= k < |a| :: ValidItem(a[k])
  ensures ReadItems(a, i).reasons == [] ==> |ReadItems(a, i).items| == |a| - i && forall k | 0 <= k < |a| - i :: ValidItem(a[i + k]) && ReadItems(a, i).items[k] == ItemOf(a[i + k])
  decreases |a| - i
{
  reveal ReadItems();
  if i < |a| {
    ItemsOK(a, i + 1);
    assert ItemReasons(a[i], i) == [] <==> ValidItem(a[i]);
    var rest := ReadItems(a, i + 1);
    if ReadItems(a, i).reasons == [] {
      forall k | 0 <= k < |a| - i ensures ValidItem(a[i + k]) && ReadItems(a, i).items[k] == ItemOf(a[i + k]) {
        if k > 0 { assert ReadItems(a, i).items[k] == rest.items[k - 1]; assert a[i + 1 + (k - 1)] == a[i + k]; }
      }
    }
  }
}
// The preimage of one chain link, keys in the canonical (sorted) order the tool hashes them in.
function ItemO(it: Item): O {
  OObj([(U("currency"), OStr(it.currency)), (U("description"), OStr(it.description)), (U("quantity"), OReal(it.quantity)), (U("sku"), OStr(it.sku)), (U("unit_price"), OReal(it.unit))])
}
// H is keccak-256 of the canonical JSON text of a value, as 0x-prefixed hex. It is a parameter.
// The value hashed for link i, given the links before it.
function Pre(i: int, it: Item, prev: seq<str>): O {
  OObj([(U("index"), OInt(i)), (U("item"), ItemO(it))] + (if |prev| > 0 then [(U("prev"), OStr(prev[|prev| - 1]))] else []))
}
opaque function Links(H: O -> str, items: seq<Item>): seq<str> decreases |items| {
  if |items| == 0 then [] else
  var n := |items| - 1;
  var prev := Links(H, items[..n]);
  prev + [H(Pre(n, items[n], prev))]
}
// Each link covers its index, its item and the link before it.
ghost predicate Chained(H: O -> str, items: seq<Item>, links: seq<str>) {
  |links| == |items| && forall i | 0 <= i < |links| :: links[i] == H(Pre(i, items[i], links[..i]))
}
lemma LinksOK(H: O -> str, items: seq<Item>)
  ensures Chained(H, items, Links(H, items))
  decreases |items|
{
  reveal Links();
  if |items| > 0 {
    var n := |items| - 1;
    LinksOK(H, items[..n]);
    var prev := Links(H, items[..n]);
    var l := Links(H, items);
    assert l == prev + [H(Pre(n, items[n], prev))];
    forall i | 0 <= i < |l| ensures l[i] == H(Pre(i, items[i], l[..i])) {
      assert l[..i] == prev[..i];
      if i < n {
        assert items[..n][i] == items[i];
        assert prev[i] == H(Pre(i, items[..n][i], prev[..i]));
      } else {
        assert prev[..i] == prev;
      }
    }
  }
}

// ---- art-595 compute() ----

datatype Core = Core(refused: bool, reasons: seq<str>, stage: str, agent: str, subject: str, merchant: str, items: seq<Item>, links: seq<str>, intact: bool, diverged: int, claimed: bool)

function Params(pp: Opt): Opt { if pp.Some? && (pp.v.JObj? || pp.v.JArr?) then pp else Some(JObj([])) }
function RawItems(pp: Opt): seq<J> { var v := Prop(Params(pp), U("cart_items")); if v.Some? && v.v.JArr? then v.v.a else [] }
function Reasons(pp: Opt): seq<str> {
  (if |RawItems(pp)| == 0 then [U("cart_items is required and must be a non-empty array")] else []) + ReadItems(RawItems(pp), 0).reasons
}
predicate HasClaim(pp: Opt) { var v := Prop(Params(pp), U("claimed_links")); v.Some? && v.v.JArr? }
function Claimed(pp: Opt): seq<J> { if HasClaim(pp) then Prop(Params(pp), U("claimed_links")).v.a else [] }
predicate Same(claimed: seq<J>, links: seq<str>, i: int) { 0 <= i < |claimed| && 0 <= i < |links| && claimed[i] == JStr(links[i]) }
function Longer(a: int, b: int): int { if a > b then a else b }
// The first position, from i, where the two lists disagree; -1 if none.
opaque function Diverge(claimed: seq<J>, links: seq<str>, i: nat): int decreases Longer(|claimed|, |links|) - i {
  if i >= Longer(|claimed|, |links|) then -1 else if !Same(claimed, links, i) then i else Diverge(claimed, links, i + 1)
}
lemma DivergeOK(claimed: seq<J>, links: seq<str>, i: nat)
  ensures var d := Diverge(claimed, links, i); var n := Longer(|claimed|, |links|);
    (d == -1 && forall k | i <= k < n :: Same(claimed, links, k)) || (i <= d < n && !Same(claimed, links, d) && forall k | i <= k < d :: Same(claimed, links, k))
  decreases Longer(|claimed|, |links|) - i
{
  reveal Diverge();
  if i < Longer(|claimed|, |links|) && Same(claimed, links, i) { DivergeOK(claimed, links, i + 1); }
}
opaque function Compute(pp: Opt, H: O -> str): Core {
  var p := Params(pp);
  var st := if Prop(p, U("stage")) == Some(JStr(U("closed"))) then U("closed") else U("open");
  var agent := Str(Prop(p, U("agent_id")), U("did:example:agent"));
  var subject := Str(Prop(p, U("subject")), U("did:example:subject"));
  var merchant := Str(Prop(p, U("merchant")), U("example-merchant"));
  if |Reasons(pp)| > 0 then Core(true, Reasons(pp), st, agent, subject, merchant, [], [], false, -1, HasClaim(pp)) else
  var items := ReadItems(RawItems(pp), 0).items;
  var links := Links(H, items);
  var d := if HasClaim(pp) then Diverge(Claimed(pp), links, 0) else -1;
  Core(false, [], st, agent, subject, merchant, items, links, d == -1, d, HasClaim(pp))
}
function Root(c: Core): str { if |c.links| > 0 then c.links[|c.links| - 1] else [] }

// The contract of TwinCompute, proved one group at a time.
lemma StageProps(pp: Opt, H: O -> str)
  ensures Compute(pp, H).stage == U("closed") <==> Prop(Params(pp), U("stage")) == Some(JStr(U("closed")))
{
  reveal Compute();
  assert |U("closed")| == 6 && |U("open")| == 4;
}
lemma RefusalProps(pp: Opt, H: O -> str)
  ensures Compute(pp, H).refused <==> |RawItems(pp)| == 0 || exists k | 0 <= k < |RawItems(pp)| :: !ValidItem(RawItems(pp)[k])
  ensures Compute(pp, H).refused ==> Compute(pp, H).items == [] && Compute(pp, H).links == [] && |Compute(pp, H).reasons| > 0
  ensures !Compute(pp, H).refused ==> |Compute(pp, H).items| == |RawItems(pp)| && forall k | 0 <= k < |Compute(pp, H).items| :: ValidItem(RawItems(pp)[k]) && Compute(pp, H).items[k] == ItemOf(RawItems(pp)[k])
{
  reveal Compute();
  ItemsOK(RawItems(pp), 0);
}
lemma ChainProps(pp: Opt, H: O -> str)
  ensures !Compute(pp, H).refused ==> Chained(H, Compute(pp, H).items, Compute(pp, H).links) && |Compute(pp, H).links| > 0 && Root(Compute(pp, H)) == Compute(pp, H).links[|Compute(pp, H).links| - 1]
{
  reveal Compute();
  ItemsOK(RawItems(pp), 0);
  if !Compute(pp, H).refused {
    var items := ReadItems(RawItems(pp), 0).items;
    LinksOK(H, items);
  }
}
lemma ClaimShape(pp: Opt, H: O -> str)
  ensures var c := Compute(pp, H); !c.refused ==> c.diverged == (if HasClaim(pp) then Diverge(Claimed(pp), c.links, 0) else -1) && (c.intact <==> c.diverged == -1)
  ensures var c := Compute(pp, H); c.refused ==> !c.intact
{
  reveal Compute();
}
lemma Agreement(claimed: seq<J>, links: seq<str>)
  ensures var d := Diverge(claimed, links, 0); d == -1 <==> |claimed| == |links| && forall k | 0 <= k < |links| :: claimed[k] == JStr(links[k])
  ensures var d := Diverge(claimed, links, 0); d != -1 ==> 0 <= d && !Same(claimed, links, d) && forall k | 0 <= k < d :: Same(claimed, links, k)
{
  DivergeOK(claimed, links, 0);
  var d := Diverge(claimed, links, 0);
  if d == -1 && |claimed| != |links| {
    var k := if |claimed| < |links| then |claimed| else |links|;
    assert Same(claimed, links, k);
  }
  if d == -1 {
    assert |claimed| == |links|;
    forall k | 0 <= k < |links| ensures claimed[k] == JStr(links[k]) { assert Same(claimed, links, k); }
  }
  if |claimed| == |links| && (forall k | 0 <= k < |links| :: claimed[k] == JStr(links[k])) && d != -1 {
    assert Same(claimed, links, d);
  }
}

method TwinCompute(pp: Opt, H: O -> str) returns (c: Core)
  ensures c.refused <==> |RawItems(pp)| == 0 || exists k | 0 <= k < |RawItems(pp)| :: !ValidItem(RawItems(pp)[k])
  ensures c.refused ==> c.items == [] && c.links == [] && |c.reasons| > 0
  ensures !c.refused ==> |c.items| == |RawItems(pp)| && forall k | 0 <= k < |c.items| :: ValidItem(RawItems(pp)[k]) && c.items[k] == ItemOf(RawItems(pp)[k])
  ensures !c.refused ==> Chained(H, c.items, c.links) && |c.links| > 0 && Root(c) == c.links[|c.links| - 1]
  ensures !c.refused && !HasClaim(pp) ==> c.intact && c.diverged == -1
  ensures !c.refused && HasClaim(pp) ==> (c.intact <==> |Claimed(pp)| == |c.links| && forall k | 0 <= k < |c.links| :: Claimed(pp)[k] == JStr(c.links[k]))
  ensures !c.refused && !c.intact ==> 0 <= c.diverged && !Same(Claimed(pp), c.links, c.diverged) && forall k | 0 <= k < c.diverged :: Same(Claimed(pp), c.links, k)
  ensures c.intact <==> !c.refused && c.diverged == -1
  ensures c.stage == U("closed") <==> Prop(Params(pp), U("stage")) == Some(JStr(U("closed")))
{
  c := Compute(pp, H);
  RefusalProps(pp, H);
  ChainProps(pp, H);
  ClaimShape(pp, H);
  Agreement(Claimed(pp), c.links);
  StageProps(pp, H);
}

// ---- Rendering to the tool's output shape ----

function S(s: str): O { OStr(s) }
function F(k: string, v: O): (str, O) { (U(k), v) }
const NOTE: str := U("Illustrative AP2 CartMandate hash-chain skeleton (external Google AP2 payments-protocol shape, ap2-protocol.org) -- distinct from the AINumbers Policy Mandate. This chain proves the ordered cart_items list was not altered after the chain was built -- nothing more. It does NOT prove the mandate was authorised by a human, that goods were delivered, that the merchant accepted the cart, that any payment occurred, or that item prices are correct or current (unit_price is caller-supplied, unchecked against any catalog). Zero network calls; never a facilitator, proxy, gateway, or settlement relay. Sign with the agent key and verify against the live AP2 spec before real use.")
function VdcItem(it: Item): O { OObj([F("sku", S(it.sku)), F("description", S(it.description)), F("quantity", OReal(it.quantity)), F("unit_price", OReal(it.unit)), F("currency", S(it.currency))]) }
function Vdc(c: Core): O {
  OObj([F("@context", OArr([S(U("https://www.w3.org/ns/credentials/v2")), S(U("https://ap2-protocol.org/context/v1"))])),
    F("type", OArr([S(U("VerifiableCredential")), S(U("CartMandate"))])), F("issuer", S(c.agent)),
    F("credentialSubject", OObj([F("id", S(c.subject)), F("mandateType", S(U("cart"))), F("stage", S(c.stage)), F("merchant", S(c.merchant)),
      F("cart_items", OArr(MapO(VdcItem, c.items))), F("cart_root", S(Root(c))), F("chain_length", OInt(|c.items|))])),
    F("proof", OObj([F("type", S(U("DataIntegrityProof"))), F("cryptosuite", S(U("eddsa-2022"))), F("verificationMethod", S(c.agent + U("#key-1"))),
      F("proofPurpose", S(U("assertionMethod"))), F("proofValue", S(U("<ILLUSTRATIVE ") + [8212] + U(" sign with the agent key>")))]))])
}
function Strs(s: seq<str>): O { OArr(seq(|s|, i requires 0 <= i < |s| => OStr(s[i]))) }
function Flags(c: Core): seq<str> {
  if c.refused then [U("CARTMANDATE_INDETERMINATE"), U("CARTMANDATE_MALFORMED_INPUT")]
  else [U("CARTMANDATE_CHAIN_BUILT"), if c.stage == U("closed") then U("STAGE_CLOSED") else U("STAGE_OPEN"), if c.intact then U("CART_CHAIN_INTACT") else U("CART_CHAIN_BROKEN")]
}
function Render(c: Core): O {
  OObj([F("vdc", if c.refused then ONull else Vdc(c)), F("vdc_type", S(U("CartMandate"))), F("cart_root", if c.refused then ONull else S(Root(c))),
    F("chain_length", OInt(|c.items|)), F("chain_links", Strs(c.links)), F("cart_chain_intact", if c.refused then ONull else OBool(c.intact)),
    F("first_divergent_index", if c.refused || c.diverged < 0 then ONull else OInt(c.diverged)), F("note", S(NOTE)), F("reasons", Strs(c.reasons)),
    F("compliance_flags", Strs(Flags(c)))])
}
method TwinComputeFull(pp: Opt, H: O -> str) returns (o: O) { var c := TwinCompute(pp, H); o := Render(c); }

method AssertSpec(pp: Opt, H: O -> str) {
  hide *;
  var c := TwinCompute(pp, H);
  assert c.refused <==> |RawItems(pp)| == 0 || exists k | 0 <= k < |RawItems(pp)| :: !ValidItem(RawItems(pp)[k]);
  assert c.refused ==> c.items == [] && c.links == [] && |c.reasons| > 0;
  assert !c.refused ==> |c.items| == |RawItems(pp)| && forall k | 0 <= k < |c.items| :: ValidItem(RawItems(pp)[k]) && c.items[k] == ItemOf(RawItems(pp)[k]);
  assert !c.refused ==> Chained(H, c.items, c.links) && |c.links| > 0 && Root(c) == c.links[|c.links| - 1];
  assert !c.refused && !HasClaim(pp) ==> c.intact && c.diverged == -1;
  assert !c.refused && HasClaim(pp) ==> (c.intact <==> |Claimed(pp)| == |c.links| && forall k | 0 <= k < |c.links| :: Claimed(pp)[k] == JStr(c.links[k]));
  assert !c.refused && !c.intact ==> 0 <= c.diverged && !Same(Claimed(pp), c.links, c.diverged) && forall k | 0 <= k < c.diverged :: Same(Claimed(pp), c.links, k);
  assert c.intact <==> !c.refused && c.diverged == -1;
  assert c.stage == U("closed") <==> Prop(Params(pp), U("stage")) == Some(JStr(U("closed")));
}

// ---- Witnesses ----

lemma WitnessItems()
  ensures !ValidItem(JNull) && !ValidItem(JObj([])) && |ItemReasons(JNull, 0)| == 1 && |ItemReasons(JObj([]), 0)| == 5
  ensures Diverge([], [], 0) == -1 && Diverge([], [[1]], 0) == 0 && Diverge([JStr([1])], [[1]], 0) == -1 && Diverge([JStr([2])], [[1]], 0) == 0
{
  reveal Diverge();
  assert JStr([2]) != JStr([1]);
}

lemma WitnessBounds()
  ensures !PositiveNum(Some(JNum(0.0, [48]))) && NonNegNum(Some(JNum(0.0, [48])))
  ensures forall it: Item :: Pre(1, it, [[5]]) == OObj([(U("index"), OInt(1)), (U("item"), ItemO(it)), (U("prev"), OStr([5]))])
  ensures forall it: Item :: Pre(2, it, [[5], [6]]) == OObj([(U("index"), OInt(2)), (U("item"), ItemO(it)), (U("prev"), OStr([6]))])
{ }
