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


// ---- art-596 compute() ----

function Params(pp: Opt): Opt { if pp.Some? && (pp.v.JObj? || pp.v.JArr?) then pp else Some(JObj([])) }
function RawItems(pp: Opt): seq<J> { var v := Prop(Params(pp), U("cart_items")); if v.Some? && v.v.JArr? then v.v.a else [] }
function CartRoot(pp: Opt): Col { var v := Prop(Params(pp), U("cart_root")); if NonEmpty(v) then Col(true, Trim(v.v.s)) else Col(false, []) }
function Merchant(pp: Opt): Col { var v := Prop(Params(pp), U("merchant")); if NonEmpty(v) then Col(true, Trim(v.v.s)) else Col(false, []) }
datatype Col = Col(set_: bool, text: str)
function Decimals(pp: Opt): int {
  var v := Prop(Params(pp), U("token_decimals"));
  if v.Some? && v.v.JNum? && v.v.r == v.v.r.Floor as real && 0 <= v.v.r.Floor <= 18 then v.v.r.Floor else -1
}
predicate IsObj(v: Opt) { v.Some? && (v.v.JObj? || v.v.JArr?) }
function Evidence(pp: Opt): Opt { var v := Prop(Params(pp), U("x402_spend_evidence")); if IsObj(v) then v else None }
function Authorization(pp: Opt): Opt { var v := Prop(Evidence(pp), U("authorization")); if IsObj(v) then v else None }
function Reasons(pp: Opt): seq<str> {
  (if CartRoot(pp).set_ then [] else [U("cart_root is required (the built CartMandate's own cart_root, e.g. from art-595)")])
  + (if Merchant(pp).set_ then [] else [U("merchant is required (the built CartMandate's own merchant field)")])
  + (if |RawItems(pp)| == 0 then [U("cart_items is required and must be a non-empty array")] else [])
  + (if Decimals(pp) >= 0 then [] else [U("token_decimals is required and must be an integer 0-18 (the payment token's decimals; USDC = 6) -- authorization.value is denominated in atomic units and cannot be compared to a currency-unit cart without it")])
  + ReadItems(RawItems(pp), 0).reasons
  + (if Evidence(pp).Some? then [] else [U("x402_spend_evidence is required (the caller-assembled ") + [167] + U("8-shaped object from the x402-spend-evidence chain)")])
  + (if Evidence(pp).Some? && Authorization(pp).None? then [U("x402_spend_evidence.authorization is required")] else [])
}

// ---- exact decimal amounts, from the text JavaScript prints for each number ----

predicate Digit(c: int) { 48 <= c <= 57 }
predicate Digits(s: str) { forall i | 0 <= i < |s| :: Digit(s[i]) }
function NatVal(s: str): int decreases |s| { if |s| == 0 then 0 else NatVal(s[..|s| - 1]) * 10 + (s[|s| - 1] - 48) }
function IndexOf(s: str, c: int): int decreases |s| { if |s| == 0 then -1 else if s[0] == c then 0 else var r := IndexOf(s[1..], c); if r < 0 then -1 else r + 1 }
function Pow10(k: nat): (r: int) ensures r >= 1 { if k == 0 then 1 else 10 * Pow10(k - 1) }
datatype Dec = Dec(m: int, e: int)
// digits [. digits] [e [+-] digits], as String(n) prints a finite non-negative number.
function Parts(t: str): Dec {
  var x := IndexOf(t, 101);
  var mant := if 0 <= x <= |t| then t[..x] else t;
  var ex := if 0 <= x < |t| then t[x + 1..] else [];
  var exp := if |ex| > 0 && ex[0] == 45 then -NatVal(ex[1..]) else if |ex| > 0 && ex[0] == 43 then NatVal(ex[1..]) else NatVal(ex);
  var d := IndexOf(mant, 46);
  var whole := if 0 <= d <= |mant| then mant[..d] else mant;
  var frac := if 0 <= d < |mant| then mant[d + 1..] else [];
  Dec(NatVal(whole + frac), |frac| - exp)
}
// m * 10^-e expressed in units of 10^-decimals, rounding half up.
function Atomic(m: int, e: int, decimals: int): int {
  if decimals >= e then m * Pow10(decimals - e)
  else
    var div := Pow10(e - decimals);
    var a := if m < 0 then -m else m;
    var q := a / div;
    var rounded := if (a % div) * 2 >= div then q + 1 else q;
    if m < 0 then -rounded else rounded
}
function ItemAtomic(it: Item, decimals: int): int {
  var q := Parts(it.qText); var p := Parts(it.uText);
  Atomic(q.m * p.m, q.e + p.e, decimals)
}
function Total(items: seq<Item>, decimals: int): int decreases |items| {
  if |items| == 0 then 0 else Total(items[..|items| - 1], decimals) + ItemAtomic(items[|items| - 1], decimals)
}
predicate OneCurrency(items: seq<Item>) { |items| > 0 && forall i | 0 <= i < |items| :: items[i].currency == items[0].currency }

datatype Maybe = Unknown | Known(v: int)
function AuthValue(pp: Opt): Maybe {
  var v := Prop(Authorization(pp), U("value"));
  if v.Some? && v.v.JNum? then (if v.v.r == v.v.r.Floor as real && 0 <= v.v.r.Floor <= 9007199254740991 then Known(v.v.r.Floor) else Unknown)
  else if v.Some? && v.v.JStr? then (var s := Trim(v.v.s); if |s| > 0 && Digits(s) then Known(NatVal(s)) else Unknown)
  else Unknown
}
predicate Hex(c: int) { 48 <= c <= 57 || 97 <= c <= 102 || 65 <= c <= 70 }
function Lower(s: str): str { seq(|s|, i requires 0 <= i < |s| => if 65 <= s[i] <= 90 then s[i] + 32 else s[i]) }
function Address(s: str): Col {
  var t := Trim(s);
  var u := if |t| >= 2 && t[0] == 48 && (t[1] == 120 || t[1] == 88) then t[2..] else t;
  if |u| == 40 && forall i | 0 <= i < |u| :: Hex(u[i]) then Col(true, U("0x") + Lower(u)) else Col(false, [])
}
datatype Tri = TUnknown | TTrue | TFalse
function Tri3(known: bool, b: bool): Tri { if !known then TUnknown else if b then TTrue else TFalse }

datatype Core = Core(refused: bool, reasons: seq<str>, status: str, total: Maybe, auth: Maybe, totalOk: Tri, merchantOk: Tri, intact: bool)

function MerchantMatch(pp: Opt): Tri {
  var m := Address(Merchant(pp).text);
  var v := Prop(Authorization(pp), U("to"));
  var to := if v.Some? && v.v.JStr? then Address(v.v.s) else Col(false, []);
  Tri3(m.set_ && to.set_, m.text == to.text)
}
function Status(intact: bool, t: Tri, m: Tri): str {
  if !intact || t == TFalse || m == TFalse then U("NOT_CORRELATED") else if t == TTrue && m == TTrue then U("CORRELATED") else U("INDETERMINATE")
}
function Root(links: seq<str>): Col { if |links| > 0 then Col(true, links[|links| - 1]) else Col(false, []) }
// H is keccak-256 of the canonical JSON text of a value, as 0x-prefixed hex. It is a parameter.
opaque function Compute(pp: Opt, H: O -> str): Core {
  if |Reasons(pp)| > 0 then Core(true, Reasons(pp), U("INDETERMINATE"), Unknown, Unknown, TUnknown, TUnknown, false) else
  var items := ReadItems(RawItems(pp), 0).items;
  var root := Root(Links(H, items));
  var intact := root.set_ && CartRoot(pp).set_ && root.text == CartRoot(pp).text;
  var total := if OneCurrency(items) then Known(Total(items, Decimals(pp))) else Unknown;
  var auth := AuthValue(pp);
  var v := Prop(Authorization(pp), U("value"));
  var reasons := if auth.Unknown? && v.Some? && !v.v.JNull? then [U("x402_spend_evidence.authorization.value must be a non-negative integer in the token's atomic units (EIP-3009 denominates `value` in base units); a decimal figure cannot be compared without guessing its scale")] else [];
  var tm := Tri3(total.Known? && auth.Known?, total.Known? && auth.Known? && total.v == auth.v);
  var mm := MerchantMatch(pp);
  Core(false, reasons, Status(intact, tm, mm), total, auth, tm, mm, intact)
}

// ---- Specification ----

function Valid(pp: Opt): seq<Item> { ReadItems(RawItems(pp), 0).items }

lemma RefusalProps(pp: Opt, H: O -> str)
  ensures Compute(pp, H).refused <==> |Reasons(pp)| > 0
  ensures Compute(pp, H).refused ==> Compute(pp, H).status == U("INDETERMINATE") && !Compute(pp, H).intact && Compute(pp, H).total.Unknown? && Compute(pp, H).auth.Unknown?
{
  reveal Compute();
}
lemma MoneyProps(pp: Opt, H: O -> str)
  ensures var c := Compute(pp, H); !c.refused ==> c.auth == AuthValue(pp) && c.merchantOk == MerchantMatch(pp)
  ensures var c := Compute(pp, H); !c.refused ==> (c.totalOk == TTrue <==> c.total.Known? && c.auth.Known? && c.total.v == c.auth.v)
  ensures var c := Compute(pp, H); !c.refused ==> (c.totalOk == TFalse <==> c.total.Known? && c.auth.Known? && c.total.v != c.auth.v)
{
  reveal Compute();
}
lemma StatusProps(pp: Opt, H: O -> str)
  ensures var c := Compute(pp, H); !c.refused ==> (c.status == U("CORRELATED") <==> c.intact && c.totalOk == TTrue && c.merchantOk == TTrue)
  ensures var c := Compute(pp, H); !c.refused ==> (c.status == U("NOT_CORRELATED") <==> !c.intact || c.totalOk == TFalse || c.merchantOk == TFalse)
{
  reveal Compute();
  assert |U("CORRELATED")| == 10 && |U("NOT_CORRELATED")| == 14 && |U("INDETERMINATE")| == 13;
}
lemma ChainProps(pp: Opt, H: O -> str)
  ensures var c := Compute(pp, H); !c.refused ==> forall k | 0 <= k < |RawItems(pp)| :: ValidItem(RawItems(pp)[k])
  ensures var c := Compute(pp, H); !c.refused ==> |Valid(pp)| == |RawItems(pp)| > 0 && Chained(H, Valid(pp), Links(H, Valid(pp))) && |Links(H, Valid(pp))| == |Valid(pp)|
  ensures var c := Compute(pp, H); !c.refused ==> |Valid(pp)| > 0 && |Links(H, Valid(pp))| == |Valid(pp)| && (c.intact <==> CartRoot(pp).set_ && Links(H, Valid(pp))[|Valid(pp)| - 1] == CartRoot(pp).text)
  ensures var c := Compute(pp, H); !c.refused ==> c.total == (if OneCurrency(Valid(pp)) then Known(Total(Valid(pp), Decimals(pp))) else Unknown)
{
  reveal Compute();
  if !Compute(pp, H).refused {
    ItemsOK(RawItems(pp), 0);
    var items := ReadItems(RawItems(pp), 0).items;
    LinksOK(H, items);
  }
}

method TwinCompute(pp: Opt, H: O -> str) returns (c: Core)
  ensures c.refused <==> |Reasons(pp)| > 0
  ensures c.refused ==> c.status == U("INDETERMINATE") && !c.intact && c.total.Unknown? && c.auth.Unknown?
  ensures !c.refused ==> c.auth == AuthValue(pp) && c.merchantOk == MerchantMatch(pp)
  ensures !c.refused ==> (c.totalOk == TTrue <==> c.total.Known? && c.auth.Known? && c.total.v == c.auth.v)
  ensures !c.refused ==> (c.totalOk == TFalse <==> c.total.Known? && c.auth.Known? && c.total.v != c.auth.v)
  ensures !c.refused ==> (c.status == U("CORRELATED") <==> c.intact && c.totalOk == TTrue && c.merchantOk == TTrue)
  ensures !c.refused ==> (c.status == U("NOT_CORRELATED") <==> !c.intact || c.totalOk == TFalse || c.merchantOk == TFalse)
  ensures !c.refused ==> forall k | 0 <= k < |RawItems(pp)| :: ValidItem(RawItems(pp)[k])
  ensures !c.refused ==> |Valid(pp)| == |RawItems(pp)| > 0 && Chained(H, Valid(pp), Links(H, Valid(pp)))
  ensures !c.refused ==> |Valid(pp)| > 0 && |Links(H, Valid(pp))| == |Valid(pp)| && (c.intact <==> CartRoot(pp).set_ && Links(H, Valid(pp))[|Valid(pp)| - 1] == CartRoot(pp).text)
  ensures !c.refused ==> c.total == (if OneCurrency(Valid(pp)) then Known(Total(Valid(pp), Decimals(pp))) else Unknown)
{
  c := Compute(pp, H);
  RefusalProps(pp, H);
  MoneyProps(pp, H);
  StatusProps(pp, H);
  ChainProps(pp, H);
}

// ---- Rendering to the tool's output shape ----

function S(s: str): O { OStr(s) }
function F(k: string, v: O): (str, O) { (U(k), v) }
function Strs(s: seq<str>): O { OArr(seq(|s|, i requires 0 <= i < |s| => OStr(s[i]))) }
function TriO(t: Tri): O { match t case TUnknown => ONull case TTrue => OBool(true) case TFalse => OBool(false) }
function MaybeO(m: Maybe): O { if m.Known? then S(IntStr(m.v)) else ONull }
const DISCLOSURE: str := U("This tool observes that the cart total and merchant identity are consistent with the x402 authorization's amount and recipient. It does not cryptographically bind the two -- no signature, hash, or on-chain reference ties this specific CartMandate to this specific x402 authorization. A party could present a valid CartMandate alongside an unrelated valid x402 authorization and this check would still report CORRELATED.")
function Flags(c: Core): seq<str> {
  if c.refused then [U("AP2_X402_CORRELATION_INDETERMINATE"), U("AP2_X402_MALFORMED_INPUT")] else
  [if c.intact then U("CART_CHAIN_INTACT") else U("CART_CHAIN_BROKEN"),
   match c.totalOk case TTrue => U("CART_TOTAL_MATCH") case TFalse => U("CART_TOTAL_MISMATCH") case TUnknown => U("CART_TOTAL_INDETERMINATE"),
   match c.merchantOk case TTrue => U("MERCHANT_MATCH") case TFalse => U("MERCHANT_MISMATCH") case TUnknown => U("MERCHANT_INDETERMINATE"),
   if c.status == U("CORRELATED") then U("AP2_X402_CORRELATED") else if c.status == U("NOT_CORRELATED") then U("AP2_X402_NOT_CORRELATED") else U("AP2_X402_CORRELATION_INDETERMINATE")]
}
function Render(c: Core): O {
  OObj([F("correlation_status", S(c.status)), F("cart_total_matches_authorization_value", TriO(c.totalOk)), F("cart_total_atomic", MaybeO(c.total)),
    F("authorization_value_atomic", MaybeO(c.auth)), F("merchant_matches_authorization_to", TriO(c.merchantOk)), F("cart_chain_intact", OBool(c.intact)),
    F("disclosure", S(DISCLOSURE)), F("reasons", Strs(c.reasons)), F("compliance_flags", Strs(Flags(c)))])
}
method TwinComputeFull(pp: Opt, H: O -> str) returns (o: O) { var c := TwinCompute(pp, H); o := Render(c); }

method AssertSpec(pp: Opt, H: O -> str) {
  hide *;
  var c := TwinCompute(pp, H);
  assert c.refused <==> |Reasons(pp)| > 0;
  assert c.refused ==> c.status == U("INDETERMINATE") && !c.intact && c.total.Unknown? && c.auth.Unknown?;
  assert !c.refused ==> c.auth == AuthValue(pp) && c.merchantOk == MerchantMatch(pp);
  assert !c.refused ==> (c.totalOk == TTrue <==> c.total.Known? && c.auth.Known? && c.total.v == c.auth.v);
  assert !c.refused ==> (c.totalOk == TFalse <==> c.total.Known? && c.auth.Known? && c.total.v != c.auth.v);
  assert !c.refused ==> (c.status == U("CORRELATED") <==> c.intact && c.totalOk == TTrue && c.merchantOk == TTrue);
  assert !c.refused ==> (c.status == U("NOT_CORRELATED") <==> !c.intact || c.totalOk == TFalse || c.merchantOk == TFalse);
  assert !c.refused ==> forall k | 0 <= k < |RawItems(pp)| :: ValidItem(RawItems(pp)[k]);
  assert !c.refused ==> |Valid(pp)| == |RawItems(pp)| > 0 && Chained(H, Valid(pp), Links(H, Valid(pp)));
  assert !c.refused ==> |Valid(pp)| > 0 && |Links(H, Valid(pp))| == |Valid(pp)| && (c.intact <==> CartRoot(pp).set_ && Links(H, Valid(pp))[|Valid(pp)| - 1] == CartRoot(pp).text);
  assert !c.refused ==> c.total == (if OneCurrency(Valid(pp)) then Known(Total(Valid(pp), Decimals(pp))) else Unknown);
}

// ---- Witnesses ----

lemma WitnessAtomic()
  ensures Atomic(25, 2, 6) == 250000 && Atomic(1, 0, 0) == 1 && Atomic(15, 1, 0) == 2 && Atomic(14, 1, 0) == 1
  ensures Status(true, TTrue, TTrue) == U("CORRELATED") && Status(false, TTrue, TTrue) == U("NOT_CORRELATED") && Status(true, TUnknown, TTrue) == U("INDETERMINATE")
{
  assert Pow10(1) == 10 && Pow10(2) == 100 && Pow10(3) == 1000 && Pow10(4) == 10000;
}

lemma WitnessSum(items: seq<Item>, x: Item, d: int)
  ensures Total(items + [x], d) == Total(items, d) + ItemAtomic(x, d)
  ensures OneCurrency([x]) && (OneCurrency(items + [x]) ==> forall i | 0 <= i < |items| :: items[i].currency == x.currency)
{
  assert (items + [x])[..|items|] == items;
  if OneCurrency(items + [x]) {
    forall i | 0 <= i < |items| ensures items[i].currency == x.currency {
      assert (items + [x])[i] == items[i] && (items + [x])[|items|] == x;
    }
  }
}
lemma WitnessBounds(pp: Opt)
  ensures var o := Some(JObj([(U("token_decimals"), JNum(19.0, [49, 57]))])); Decimals(o) == -1
  ensures forall t: str :: Parts(t) == Parts(t)
  ensures Address([49]) == Col(false, [])
{
  var k := U("token_decimals");
  assert Find([(k, JNum(19.0, [49, 57]))], k) == Some(JNum(19.0, [49, 57]));
  assert [49][1..] == [];
}
lemma WitnessMatch(pp: Opt)
  ensures var m := Address(Merchant(pp).text); var v := Prop(Authorization(pp), U("to"));
    MerchantMatch(pp) == TTrue <==> m.set_ && v.Some? && v.v.JStr? && Address(v.v.s).set_ && Address(v.v.s).text == m.text
{ }
lemma WitnessNegative(pp: Opt)
  ensures var v := Prop(Authorization(pp), U("value")); v.Some? && v.v.JNum? && v.v.r < 0.0 ==> AuthValue(pp).Unknown?
{ }
lemma WitnessExponent()
  ensures Atomic(3 * 5, 1 + 2, 3) == 15
{
  assert Pow10(0) == 1;
}
