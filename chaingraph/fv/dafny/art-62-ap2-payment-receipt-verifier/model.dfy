// Dafny model of compute() for art-62-ap2-payment-receipt-verifier.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// Numbers are exact reals: each input number is a double and the driver passes its exact value.
// Two JavaScript built-ins are parameters of the model and are not proved: NT is String(number)
// (number to text) and D is new Date(value).getTime() (date parsing). Every property holds for any NT and D.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is in the BMP).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

// ---- JavaScript Number(value) for JSON values, kept exact. ----
datatype Num = Fin(r: real) | PInf | NInf | NaN

function Pow10(n: nat): nat { if n == 0 then 1 else 10 * Pow10(n - 1) }

lemma Pow10Pos(n: nat) ensures Pow10(n) >= 1 { }

predicate IsWs(c: int) {
  var k := c;
  k == 0x09 || k == 0x0B || k == 0x0C || k == 0x20 || k == 0xA0 || k == 0xFEFF || k == 0x0A || k == 0x0D || k == 0x2028 || k == 0x2029
  || k == 0x1680 || (0x2000 <= k <= 0x200A) || k == 0x202F || k == 0x205F || k == 0x3000
}

function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }

predicate IsDigit(c: int) { '0' as int <= c <= '9' as int }
function DigitVal(c: int): nat requires IsDigit(c) { (c - '0' as int) as nat }
predicate AllDigits(s: seq<int>) { forall i :: 0 <= i < |s| ==> IsDigit(s[i]) }
function DigitsVal(s: seq<int>): nat requires AllDigits(s) decreases |s| { if |s| == 0 then 0 else DigitsVal(s[..|s| - 1]) * 10 + DigitVal(s[|s| - 1]) }

function HexVal(c: int): int {
  if '0' as int <= c <= '9' as int then c - '0' as int
  else if 'a' as int <= c <= 'f' as int then c - 'a' as int + 10
  else if 'A' as int <= c <= 'F' as int then c - 'A' as int + 10
  else -1
}
function RadixVal(s: seq<int>, base: int): int requires 2 <= base decreases |s| {
  if |s| == 0 then 0
  else var d := HexVal(s[|s| - 1]); var rest := RadixVal(s[..|s| - 1], base);
    if d < 0 || d >= base || rest < 0 then -1 else rest * base + d
}

function IndexOf(s: seq<int>, c: int): int decreases |s| {
  if |s| == 0 then -1 else if s[0] == c then 0 else var k := IndexOf(s[1..], c); if k < 0 then -1 else k + 1
}
lemma IndexOfBound(s: seq<int>, c: int) ensures -1 <= IndexOf(s, c) < |s| decreases |s| { if |s| > 0 { IndexOfBound(s[1..], c); } }

// Unsigned decimal "12.5e-3" etc.; None when it does not parse.
function Mantissa(m: seq<int>): Opt2 {
  IndexOfBound(m, '.' as int);
  var dot := IndexOf(m, '.' as int);
  if dot < 0 then (if |m| > 0 && AllDigits(m) then Some2(DigitsVal(m) as real) else None2)
  else
    var ip := m[..dot]; var fp := m[dot + 1..];
    if (|ip| + |fp|) > 0 && AllDigits(ip) && AllDigits(fp) then (Pow10Pos(|fp|); Some2(DigitsVal(ip) as real + (DigitsVal(fp) as real) / (Pow10(|fp|) as real))) else None2
}
datatype Opt2 = None2 | Some2(x: real)

function Unsigned(s: seq<int>): Num {
  if s == U("Infinity") then PInf
  else
    var e1 := IndexOf(s, 'e' as int); var e2 := IndexOf(s, 'E' as int);
    IndexOfBound(s, 'e' as int); IndexOfBound(s, 'E' as int);
    var e := if e1 >= 0 then e1 else e2;
    if e < 0 then (match Mantissa(s) case Some2(x) => Fin(x) case None2 => NaN)
    else
      var m := s[..e]; var ex := s[e + 1..];
      var neg := |ex| > 0 && ex[0] == '-' as int;
      var digs := if |ex| > 0 && (ex[0] == '-' as int || ex[0] == '+' as int) then ex[1..] else ex;
      if IndexOf(m, 'e' as int) >= 0 || IndexOf(m, 'E' as int) >= 0 || |digs| == 0 || !AllDigits(digs) then NaN
      else match Mantissa(m)
        case None2 => NaN
        case Some2(x) => var p := DigitsVal(digs); Pow10Pos(p); Fin(if neg then x / (Pow10(p) as real) else x * (Pow10(p) as real))
}

function Neg(n: Num): Num { match n case Fin(r) => Fin(-r) case PInf => NInf case NInf => PInf case NaN => NaN }

function StringToNumber(s0: seq<int>): Num {
  var s := TrimR(TrimL(s0));
  if |s| == 0 then Fin(0.0)
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'x' as int || s[1] == 'X' as int) then (var v := RadixVal(s[2..], 16); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'o' as int || s[1] == 'O' as int) then (var v := RadixVal(s[2..], 8); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'b' as int || s[1] == 'B' as int) then (var v := RadixVal(s[2..], 2); if v < 0 then NaN else Fin(v as real))
  else if s[0] == '-' as int then Neg(Unsigned(s[1..]))
  else if s[0] == '+' as int then Unsigned(s[1..])
  else Unsigned(s)
}

// String(value) for a JSON value inside an array (arrays join with ",", null becomes "").
function ToNumber(v: J): Num {
  match v
  case JNull => Fin(0.0)
  case JBool(b) => Fin(if b then 1.0 else 0.0)
  case JNum(r) => Fin(r)
  case JStr(s) => StringToNumber(s)
  case JObj(_) => NaN
  case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then ArrElemToNumber(a[0]) else NaN
}
// Number(String(x)) for the single element of an array.
function ArrElemToNumber(x: J): Num {
  match x
  case JNull => Fin(0.0)
  case JBool(_) => NaN
  case JNum(r) => Fin(r)
  case JStr(s) => StringToNumber(s)
  case JObj(_) => NaN
  case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then ArrElemToNumber(a[0]) else NaN
}

function Add(a: Num, b: Num): Num {
  match (a, b)
  case (NaN, _) => NaN
  case (_, NaN) => NaN
  case (PInf, NInf) => NaN
  case (NInf, PInf) => NaN
  case (PInf, _) => PInf
  case (_, PInf) => PInf
  case (NInf, _) => NInf
  case (_, NInf) => NInf
  case (Fin(x), Fin(y)) => Fin(x + y)
}

// Math.round(x * 1e6) / 1e6: floor(x * 10^6 + 1/2) / 10^6.
function RoundMicro(n: Num): Num {
  match n case Fin(x) => Fin(((x * 1000000.0 + 0.5).Floor as real) / 1000000.0) case other => other
}

// ---- The model ----
// A time value from new Date(value).getTime(): NaN or a whole number of milliseconds.
datatype TV = TNaN | TMs(ms: int)
datatype Finding = Finding(check: seq<int>, result: seq<int>, detail: seq<int>)
datatype MText = NoText | AText(t: seq<int>)
datatype Head = HNull | HNum(n: Num)
datatype Out =
  | Rejected
  | Out(verdict: seq<int>, intact: bool, hnp: seq<int>, findings: seq<Finding>, sig: MText, headroom: Head, rid: J, hp: J, note: seq<int>, asof: seq<int>)

const PASS: seq<int> := U("PASS")
const FAIL: seq<int> := U("FAIL")
const WARN: seq<int> := U("WARN")
const VC_LABEL: seq<int> := U("W3C Verifiable Credential \U{2014} signed mandate chain")
const API_LABEL: seq<int> := U("API-asserted \U{2014} no cryptographic signature")
const NONE_LABEL: seq<int> := U("No signature present")
const API_TAIL: seq<int> := U(" \U{2014} VC-signed mandate chain recommended for production.")
const NO_SIG: seq<int> := U("No signature on receipt or mandate chain.")
const CHAIN_OK: seq<int> := U("Intent, Cart, and Payment mandate IDs all present.")
const CHAIN_BAD: seq<int> := U("One or more mandate chain IDs (intent/cart/payment) are missing.")
const REF_OK: seq<int> := U("Receipt payment_mandate_ref matches the mandate chain payment_mandate_id.")
const REF_BAD: seq<int> := U("Receipt payment_mandate_ref does not match mandate chain payment_mandate_id.")
const AMT_OFF: seq<int> := U("max_autonomous_amount is 0 or not configured \U{2014} HNP not permitted.")
const CAT_WARN: seq<int> := U("No allowed_categories configured \U{2014} all categories permitted (broad scope).")
const AGE_WARN: seq<int> := U("Cannot compute mandate age \U{2014} mandate_issued_at or executed_at missing or unparseable.")
const CART_OK: seq<int> := U("Cart mandate updated before or at execution.")
const CART_ORDER: seq<int> := U("Cart freshness check inconclusive \U{2014} timestamps may be in wrong order.")
const CART_PARSE: seq<int> := U("Cannot verify cart freshness \U{2014} timestamp parse error.")
const CART_MISSING: seq<int> := U("require_fresh_cart is true but cart_updated_at or executed_at missing.")
const NOTE: seq<int> := U("Educational AP2 v0.2 PaymentReceipt verifier and HNP guardrail. Runtime/post-trade \U{2014} verifies the receipt AFTER an executed payment. art-01 validates the mandate chain BEFORE the buy (pre-trade). Signature verification is an educational approximation \U{2014} production implementations must use a real VC verifier against the AP2 v0.2 FIDO Alliance spec. Not legal or payment advice. Verify AP2 v0.2 rules against current FIDO Alliance / ap2-protocol.org primary sources (2026-06-20).")
const ASOF: seq<int> := U("2026-06-20 \U{2014} verify AP2 v0.2: https://ap2-protocol.org/ \U{00B7} FIDO Alliance governance")
// The own properties of Object.prototype: a lookup in SIG_LEVELS by one of these names finds no level and no label.
const PROTO: seq<seq<int>> := [U("constructor"), U("__defineGetter__"), U("__defineSetter__"), U("hasOwnProperty"), U("__lookupGetter__"), U("__lookupSetter__"),
  U("isPrototypeOf"), U("propertyIsEnumerable"), U("toString"), U("valueOf"), U("__proto__"), U("toLocaleString")]

function Lookup(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else Lookup(ps[1..], key)
}
// A member of a value that destructuring reads: only an object has members.
function Get(x: Opt, key: seq<int>): Opt { if x.Some? && x.v.JObj? then Lookup(x.v.o, key) else None }
// A destructuring default applies only when the member is absent.
function Dflt(x: Opt, d: J): J { if x.None? then d else x.v }

predicate Truthy(v: J) { match v case JNull => false case JBool(b) => b case JNum(r) => r != 0.0 case JStr(s) => |s| > 0 case JArr(_) => true case JObj(_) => true }
// Turning the value into a primitive throws: an object with its own toString member (never callable in JSON), or an array holding one.
predicate Throws(v: J) decreases v { match v case JObj(o) => Lookup(o, U("toString")).Some? case JArr(a) => exists e :: e in a && Throws(e) case _ => false }
// String(v) for a value that does not throw.
function Str(v: J, NT: Num -> seq<int>): seq<int> decreases v {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(r) => NT(Fin(r))
  case JStr(s) => s
  case JObj(_) => U("[object Object]")
  case JArr(a) => JoinS(seq(|a|, i requires 0 <= i < |a| => if a[i].JNull? then [] else Str(a[i], NT)), U(","))
}
function JoinS(ss: seq<seq<int>>, sep: seq<int>): seq<int> decreases |ss| {
  if |ss| == 0 then [] else if |ss| == 1 then ss[0] else ss[0] + sep + JoinS(ss[1..], sep)
}
// Array.prototype.join(", ") on the categories.
function JoinCats(a: seq<J>, NT: Num -> seq<int>): seq<int> { JoinS(seq(|a|, i requires 0 <= i < |a| => if a[i].JNull? then [] else Str(a[i], NT)), U(", ")) }

// x > 0 and a <= b after Number(): NaN compares false.
predicate Pos(n: Num) { n.PInf? || (n.Fin? && n.r > 0.0) }
predicate Le(a: Num, b: Num) { !a.NaN? && !b.NaN? && (a.NInf? || b.PInf? || (a.Fin? && b.Fin? && a.r <= b.r)) }

// The key that SIG_LEVELS[v] looks up is String(v): a text, or an array whose one element gives that text.
predicate KeyIs(v: J, k: seq<int>) decreases v { v == JStr(k) || (v.JArr? && |v.a| == 1 && KeyIs(v.a[0], k)) }
datatype Sig = VC | API | NoSig | Proto
function SigOf(v: J): Sig {
  if KeyIs(v, U("VC-signed")) then VC else if KeyIs(v, U("API-asserted")) then API else if KeyIs(v, U("none")) then NoSig
  else if exists k :: k in PROTO && KeyIs(v, k) then Proto else NoSig
}
function SigLabel(s: Sig): MText { match s case VC => AText(VC_LABEL) case API => AText(API_LABEL) case NoSig => AText(NONE_LABEL) case Proto => NoText }
function SigFinding(s: Sig): Finding {
  match s case VC => Finding(U("signature"), PASS, VC_LABEL) case API => Finding(U("signature"), WARN, API_LABEL + API_TAIL) case _ => Finding(U("signature"), FAIL, NO_SIG)
}
// Strict equality of two JSON values read separately: objects and arrays are never the same reference.
predicate StrictEq(a: J, b: J) { !a.JObj? && !a.JArr? && a == b }
predicate At(s: seq<int>, i: int, a: seq<int>) { 0 <= i && i + |a| <= |s| && s[i..i + |a|] == a }
// String.prototype.includes: a occurs in s.
predicate IsSub(a: seq<int>, s: seq<int>) { exists i | 0 <= i <= |s| - |a| :: At(s, i, a) }

// The fields after destructuring, with their defaults.
datatype In = In(rid: J, ref: J, amount: J, currency: J, exec: J, hp: J, sig: J,
                 intent: J, cart: J, pmid: J, issued: J, cartAt: J,
                 max: J, cats: J, maxAge: J, frc: J, cat: J)
function Read(pp: Opt): In {
  var pr := Get(pp, U("payment_receipt")); var mc := Get(pp, U("mandate_chain")); var hp := Get(pp, U("hnp_policy"));
  In(Dflt(Get(pr, U("receipt_id")), JStr([])), Dflt(Get(pr, U("payment_mandate_ref")), JStr([])), Dflt(Get(pr, U("amount")), JNum(0.0)),
     Dflt(Get(pr, U("currency")), JStr(U("USD"))), Dflt(Get(pr, U("executed_at")), JStr([])), Dflt(Get(pr, U("human_present")), JBool(true)),
     Dflt(Get(pr, U("signature_type")), JStr(U("none"))),
     Dflt(Get(mc, U("intent_mandate_id")), JStr([])), Dflt(Get(mc, U("cart_mandate_id")), JStr([])), Dflt(Get(mc, U("payment_mandate_id")), JStr([])),
     Dflt(Get(mc, U("mandate_issued_at")), JStr([])), Dflt(Get(mc, U("cart_updated_at")), JStr([])),
     Dflt(Get(hp, U("max_autonomous_amount")), JNum(0.0)), Dflt(Get(hp, U("allowed_categories")), JArr([])), Dflt(Get(hp, U("mandate_max_age_sec")), JNum(3600.0)),
     Dflt(Get(hp, U("require_fresh_cart")), JBool(true)), Dflt(Get(hp, U("payment_category")), JStr([])))
}
// Destructuring throws on null (and on a missing policy_parameters); so does the SIG_LEVELS lookup when its key throws.
predicate EarlyThrow(pp: Opt) {
  pp.None? || pp == Some(JNull) || Get(pp, U("payment_receipt")) == Some(JNull) || Get(pp, U("mandate_chain")) == Some(JNull)
  || Get(pp, U("hnp_policy")) == Some(JNull) || Throws(Read(pp).sig)
}

datatype Step = Thrown | Done(f: seq<Finding>, head: Head)

function AmountStep(x: In, NT: Num -> seq<int>): Step {
  if Throws(x.max) then Thrown
  else if !Pos(ToNumber(x.max)) then Done([Finding(U("hnp_amount"), FAIL, AMT_OFF)], HNull)
  else if Throws(x.amount) || Throws(x.currency) then Thrown
  else
    var amt := ToNumber(x.amount); var mx := ToNumber(x.max);
    var head := U("Amount ") + NT(amt) + U(" ") + Str(x.currency, NT);
    if Le(amt, mx) then Done([Finding(U("hnp_amount"), PASS, head + U(" \U{2264} max_autonomous_amount ") + Str(x.max, NT))], HNum(Add(mx, Neg(amt))))
    else Done([Finding(U("hnp_amount"), FAIL, head + U(" exceeds max_autonomous_amount ") + Str(x.max, NT))], HNull)
}

function CategoryStep(x: In, NT: Num -> seq<int>): Step {
  var c := x.cats;
  if c.JNull? then Thrown
  else if c.JObj? then
    (var L := Lookup(c.o, U("length")); if L.Some? && (Throws(L.v) || Pos(ToNumber(L.v))) then Thrown else Done([Finding(U("hnp_category"), WARN, CAT_WARN)], HNull))
  else if c.JArr? && |c.a| > 0 then
    if exists e :: e in c.a && StrictEq(e, x.cat) then Done([Finding(U("hnp_category"), PASS, U("Category \"") + Str(x.cat, NT) + U("\" is in allowed_categories."))], HNull)
    else if Throws(x.cat) || Throws(c) then Thrown
    else Done([Finding(U("hnp_category"), FAIL, U("Category \"") + Str(x.cat, NT) + U("\" is NOT in allowed_categories [") + JoinCats(c.a, NT) + U("]."))], HNull)
  else if c.JStr? && |c.s| > 0 then
    if Throws(x.cat) then Thrown
    else if IsSub(Str(x.cat, NT), c.s) then Done([Finding(U("hnp_category"), PASS, U("Category \"") + Str(x.cat, NT) + U("\" is in allowed_categories."))], HNull)
    else Thrown
  else Done([Finding(U("hnp_category"), WARN, CAT_WARN)], HNull)
}

// Math.round((exec - issued) / 1000) on whole milliseconds: floor((d + 500) / 1000).
function AgeOf(i: int, e: int): int { (e - i + 500) / 1000 }

function AgeStep(x: In, NT: Num -> seq<int>, D: J -> TV): Step {
  if !Truthy(x.issued) then Done([], HNull)
  else if Throws(x.maxAge) then Thrown
  else if !Pos(ToNumber(x.maxAge)) then Done([], HNull)
  else
    var known := !Throws(x.issued) && D(x.issued).TMs? && Truthy(x.exec) && !Throws(x.exec) && D(x.exec).TMs?;
    if !known then Done([Finding(U("hnp_mandate_age"), WARN, AGE_WARN)], HNull)
    else
      var age := AgeOf(D(x.issued).ms, D(x.exec).ms);
      var t := U("Mandate age ") + NT(Fin(age as real)) + U("s");
      if Le(Fin(age as real), ToNumber(x.maxAge)) then Done([Finding(U("hnp_mandate_age"), PASS, t + U(" \U{2264} max ") + Str(x.maxAge, NT) + U("s"))], HNull)
      else Done([Finding(U("hnp_mandate_age"), FAIL, t + U(" exceeds max ") + Str(x.maxAge, NT) + U("s \U{2014} STALE_MANDATE."))], HNull)
}

function CartStep(x: In, D: J -> TV): seq<Finding> {
  if !Truthy(x.frc) then []
  else if !(Truthy(x.cartAt) && Truthy(x.exec)) then [Finding(U("hnp_cart_fresh"), WARN, CART_MISSING)]
  else if Throws(x.cartAt) || Throws(x.exec) then [Finding(U("hnp_cart_fresh"), WARN, CART_PARSE)]
  else if D(x.cartAt).TMs? && D(x.exec).TMs? && D(x.cartAt).ms <= D(x.exec).ms then [Finding(U("hnp_cart_fresh"), PASS, CART_OK)]
  else [Finding(U("hnp_cart_fresh"), WARN, CART_ORDER)]
}

function NoFail(fs: seq<Finding>): bool { forall k :: 0 <= k < |fs| ==> fs[k].result != FAIL }

predicate Intact(x: In) { Truthy(x.intent) && Truthy(x.cart) && Truthy(x.pmid) }
predicate RefOk(x: In) { Truthy(x.ref) && StrictEq(x.ref, x.pmid) }
function BaseF(x: In): seq<Finding> {
  [Finding(U("mandate_chain_intact"), if Intact(x) then PASS else FAIL, if Intact(x) then CHAIN_OK else CHAIN_BAD)]
  + (if Intact(x) then [Finding(U("receipt_mandate_ref"), if RefOk(x) then PASS else FAIL, if RefOk(x) then REF_OK else REF_BAD)] else [])
  + [SigFinding(SigOf(x.sig))]
}
// The Human-Not-Present checks, in the kernel's order; any step that throws makes compute() throw.
function Hnp(x: In, NT: Num -> seq<int>, D: J -> TV): Step {
  var a := AmountStep(x, NT); var c := CategoryStep(x, NT); var g := AgeStep(x, NT, D);
  if a.Thrown? || c.Thrown? || g.Thrown? then Thrown else Done(a.f + c.f + g.f + CartStep(x, D), a.head)
}
function Verdict(x: In): seq<int> { if Intact(x) && RefOk(x) && (SigOf(x.sig) == VC || SigOf(x.sig) == API) then U("valid") else U("invalid") }

opaque function Compute(pp: Opt, NT: Num -> seq<int>, D: J -> TV): Out {
  if EarlyThrow(pp) then Rejected
  else
    var x := Read(pp);
    var rid := if Truthy(x.rid) then x.rid else JNull;
    if Truthy(x.hp) then Out(Verdict(x), Intact(x), U("na"), BaseF(x), SigLabel(SigOf(x.sig)), HNull, rid, x.hp, NOTE, ASOF)
    else
      var h := Hnp(x, NT, D);
      if h.Thrown? then Rejected
      else Out(Verdict(x), Intact(x), if NoFail(h.f) then U("authorized") else U("blocked"), BaseF(x) + h.f, SigLabel(SigOf(x.sig)), h.head, rid, x.hp, NOTE, ASOF)
}

// ---- Specification helpers (separate from the model's functions) ----
ghost function SFind(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else SFind(ps[1..], key)
}
ghost function SF(x: Opt, key: seq<int>): Opt { if x.Some? && x.v.JObj? then SFind(x.v.o, key) else None }
ghost function SD(x: Opt, d: J): J { match x case None => d case Some(v) => v }
ghost function SPR(pp: Opt, k: seq<int>): Opt { SF(SF(pp, U("payment_receipt")), k) }
ghost function SMC(pp: Opt, k: seq<int>): Opt { SF(SF(pp, U("mandate_chain")), k) }
ghost function SHP(pp: Opt, k: seq<int>): Opt { SF(SF(pp, U("hnp_policy")), k) }
// JavaScript truthiness of a JSON value.
ghost predicate STr(v: J) { !(v == JNull || v == JBool(false) || v == JNum(0.0) || v == JStr([])) }
ghost predicate SThrows(v: J) decreases v { match v case JObj(o) => SFind(o, U("toString")).Some? case JArr(a) => exists i :: 0 <= i < |a| && SThrows(a[i]) case _ => false }
ghost predicate SKey(v: J, k: seq<int>) decreases v { v == JStr(k) || (v.JArr? && |v.a| == 1 && SKey(v.a[0], k)) }
ghost predicate SProtoKey(v: J) { exists i :: 0 <= i < |PROTO| && SKey(v, PROTO[i]) }
ghost predicate SPos(n: Num) { match n case PInf => true case Fin(r) => r > 0.0 case _ => false }
ghost predicate SLe(a: Num, b: Num) { match (a, b) case (NaN, _) => false case (_, NaN) => false case (NInf, _) => true case (_, PInf) => true case (Fin(x), Fin(y)) => x <= y case _ => false }
ghost function SMinus(a: Num, b: Num): Num {
  match (a, b)
  case (Fin(x), Fin(y)) => Fin(x - y) case (NaN, _) => NaN case (_, NaN) => NaN case (PInf, PInf) => NaN case (NInf, NInf) => NaN
  case (PInf, _) => PInf case (NInf, _) => NInf case (_, PInf) => NInf case (_, NInf) => PInf
}
ghost function SJoin(a: seq<J>, NT: Num -> seq<int>): seq<int> decreases |a| {
  if |a| == 0 then [] else (if a[0].JNull? then [] else Str(a[0], NT)) + (if |a| > 1 then U(", ") + SJoin(a[1..], NT) else [])
}
ghost predicate SAt(s: seq<int>, i: int, a: seq<int>) { 0 <= i && i + |a| <= |s| && s[i..i + |a|] == a }
ghost predicate SSubstr(a: seq<int>, s: seq<int>) { exists i :: SAt(s, i, a) }

ghost function SHuman(pp: Opt): J { SD(SPR(pp, U("human_present")), JBool(true)) }
ghost function SSigT(pp: Opt): J { SD(SPR(pp, U("signature_type")), JStr(U("none"))) }
ghost function SMaxJ(pp: Opt): J { SD(SHP(pp, U("max_autonomous_amount")), JNum(0.0)) }
ghost function SMaxN(pp: Opt): Num { ToNumber(SMaxJ(pp)) }
ghost function SAmtN(pp: Opt): Num { ToNumber(SD(SPR(pp, U("amount")), JNum(0.0))) }
ghost function SCur(pp: Opt): J { SD(SPR(pp, U("currency")), JStr(U("USD"))) }
ghost function SCats(pp: Opt): J { SD(SHP(pp, U("allowed_categories")), JArr([])) }
ghost function SCat(pp: Opt): J { SD(SHP(pp, U("payment_category")), JStr([])) }
ghost function SExec(pp: Opt): J { SD(SPR(pp, U("executed_at")), JStr([])) }
ghost function SIssued(pp: Opt): J { SD(SMC(pp, U("mandate_issued_at")), JStr([])) }
ghost function SCartAt(pp: Opt): J { SD(SMC(pp, U("cart_updated_at")), JStr([])) }
ghost function SMaxAgeJ(pp: Opt): J { SD(SHP(pp, U("mandate_max_age_sec")), JNum(3600.0)) }
ghost predicate SEarly(pp: Opt) {
  pp.None? || pp == Some(JNull) || SF(pp, U("payment_receipt")) == Some(JNull) || SF(pp, U("mandate_chain")) == Some(JNull) || SF(pp, U("hnp_policy")) == Some(JNull) || SThrows(SSigT(pp))
}
ghost predicate SRefOk(pp: Opt) {
  var r := SD(SPR(pp, U("payment_mandate_ref")), JStr([])); STr(r) && !r.JObj? && !r.JArr? && r == SD(SMC(pp, U("payment_mandate_id")), JStr([]))
}
ghost predicate SNoCats(pp: Opt) { var c := SCats(pp); !(c.JArr? && |c.a| > 0) && !(c.JStr? && |c.s| > 0) }
ghost predicate SCatIn(pp: Opt, NT: Num -> seq<int>) {
  var c := SCats(pp); var x := SCat(pp);
  (c.JArr? && exists i :: 0 <= i < |c.a| && !x.JObj? && !x.JArr? && c.a[i] == x) || (c.JStr? && SSubstr(Str(x, NT), c.s))
}
ghost predicate SAgeOn(pp: Opt) { STr(SIssued(pp)) && SPos(ToNumber(SMaxAgeJ(pp))) }
ghost predicate SCartOn(pp: Opt) { STr(SD(SHP(pp, U("require_fresh_cart")), JBool(true))) }
ghost predicate SAgeKnown(pp: Opt, D: J -> TV) { !SThrows(SIssued(pp)) && D(SIssued(pp)).TMs? && STr(SExec(pp)) && !SThrows(SExec(pp)) && D(SExec(pp)).TMs? }
// Math.round of the age in seconds, as floor(x + 1/2).
ghost function SAge(pp: Opt, D: J -> TV): int { var i := D(SIssued(pp)); var e := D(SExec(pp)); if i.TMs? && e.TMs? then ((e.ms - i.ms) as real / 1000.0 + 0.5).Floor else 0 }
ghost predicate SCartOk(pp: Opt, D: J -> TV) {
  var c := SCartAt(pp); var e := SExec(pp); STr(c) && STr(e) && !SThrows(c) && !SThrows(e) && D(c).TMs? && D(e).TMs? && D(c).ms <= D(e).ms
}

// ---- Lemmas tying the model's functions to the specification helpers ----
lemma FindEq(ps: seq<(seq<int>, J)>, key: seq<int>) ensures SFind(ps, key) == Lookup(ps, key) decreases |ps| { if |ps| > 0 { FindEq(ps[1..], key); } }
lemma GetEq(x: Opt, key: seq<int>) ensures SF(x, key) == Get(x, key) { if x.Some? && x.v.JObj? { FindEq(x.v.o, key); } }
lemma ThrowsEq(v: J) ensures SThrows(v) == Throws(v) decreases v {
  match v
  case JObj(o) => FindEq(o, U("toString"));
  case JArr(a) =>
    forall i | 0 <= i < |a| ensures SThrows(a[i]) == Throws(a[i]) { ThrowsEq(a[i]); }
    if Throws(v) { var e :| e in a && Throws(e); var i :| 0 <= i < |a| && a[i] == e; }
    if SThrows(v) { var i :| 0 <= i < |a| && SThrows(a[i]); assert a[i] in a; }
  case _ =>
}
lemma KeyEq(v: J, k: seq<int>) ensures SKey(v, k) == KeyIs(v, k) decreases v { if v.JArr? && |v.a| == 1 { KeyEq(v.a[0], k); } }
lemma KeyOne(v: J, k1: seq<int>, k2: seq<int>) requires KeyIs(v, k1) && KeyIs(v, k2) ensures k1 == k2 decreases v { if !v.JStr? { KeyOne(v.a[0], k1, k2); } }
lemma JoinEq(a: seq<J>, NT: Num -> seq<int>) ensures JoinCats(a, NT) == SJoin(a, NT) decreases |a| {
  if |a| > 1 {
    JoinEq(a[1..], NT);
    var ss := seq(|a|, i requires 0 <= i < |a| => if a[i].JNull? then [] else Str(a[i], NT));
    assert ss[1..] == seq(|a[1..]|, i requires 0 <= i < |a[1..]| => if a[1..][i].JNull? then [] else Str(a[1..][i], NT));
  }
}
lemma AgeEq(i: int, e: int) ensures AgeOf(i, e) == ((e - i) as real / 1000.0 + 0.5).Floor {
  var d := e - i + 500; var q := d / 1000; var r := d % 1000;
  assert d == q * 1000 + r && 0 <= r < 1000;
  assert (e - i) as real / 1000.0 + 0.5 == d as real / 1000.0;
  assert d as real / 1000.0 == q as real + r as real / 1000.0;
}
lemma CatInEq(a: seq<J>, x: J) ensures (exists e :: e in a && StrictEq(e, x)) <==> (exists i :: 0 <= i < |a| && !x.JObj? && !x.JArr? && a[i] == x) {
  if exists e :: e in a && StrictEq(e, x) { var e :| e in a && StrictEq(e, x); var i :| 0 <= i < |a| && a[i] == e; }
  if exists i :: 0 <= i < |a| && !x.JObj? && !x.JArr? && a[i] == x { var i :| 0 <= i < |a| && !x.JObj? && !x.JArr? && a[i] == x; assert a[i] in a; }
}
lemma NoFailShift(bs: seq<Finding>, h: seq<Finding>) ensures NoFail(h) <==> forall k :: |bs| <= k < |bs + h| ==> (bs + h)[k].result != FAIL {
  if NoFail(h) { forall k | |bs| <= k < |bs + h| ensures (bs + h)[k].result != FAIL { assert (bs + h)[k] == h[k - |bs|]; } }
  if forall k :: |bs| <= k < |bs + h| ==> (bs + h)[k].result != FAIL { forall j | 0 <= j < |h| ensures h[j].result != FAIL { assert (bs + h)[j + |bs|] == h[j]; } }
}
lemma Lits() ensures PASS != FAIL && PASS != WARN && FAIL != WARN {
  assert PASS[0] == 'P' as int && FAIL[0] == 'F' as int && WARN[0] == 'W' as int;
}
lemma SigFacts(v: J)
  ensures SigOf(v) == VC <==> SKey(v, U("VC-signed"))
  ensures SigOf(v) == API <==> SKey(v, U("API-asserted"))
  ensures SigOf(v) == Proto <==> SProtoKey(v)
{
  ProtoDistinct();
  KeyEq(v, U("VC-signed")); KeyEq(v, U("API-asserted")); KeyEq(v, U("none"));
  forall i | 0 <= i < |PROTO| ensures SKey(v, PROTO[i]) == KeyIs(v, PROTO[i]) { KeyEq(v, PROTO[i]); }
  if KeyIs(v, U("VC-signed")) { forall i | 0 <= i < |PROTO| ensures !KeyIs(v, PROTO[i]) { if KeyIs(v, PROTO[i]) { KeyOne(v, U("VC-signed"), PROTO[i]); } } if KeyIs(v, U("API-asserted")) { KeyOne(v, U("VC-signed"), U("API-asserted")); } }
  if KeyIs(v, U("API-asserted")) { forall i | 0 <= i < |PROTO| ensures !KeyIs(v, PROTO[i]) { if KeyIs(v, PROTO[i]) { KeyOne(v, U("API-asserted"), PROTO[i]); } } }
  if KeyIs(v, U("none")) { forall i | 0 <= i < |PROTO| ensures !KeyIs(v, PROTO[i]) { if KeyIs(v, PROTO[i]) { KeyOne(v, U("none"), PROTO[i]); } } }
  if SProtoKey(v) { var i :| 0 <= i < |PROTO| && SKey(v, PROTO[i]); assert PROTO[i] in PROTO; }
  if exists k :: k in PROTO && KeyIs(v, k) { var k :| k in PROTO && KeyIs(v, k); var i :| 0 <= i < |PROTO| && PROTO[i] == k; }
}

lemma ProtoDistinct()
  ensures U("VC-signed") !in PROTO && U("API-asserted") !in PROTO && U("none") !in PROTO && U("VC-signed") != U("API-asserted")
{
  assert U("VC-signed")[0] == 'V' as int && U("__proto__")[0] == '_' as int;
  forall i | 0 <= i < |PROTO| ensures PROTO[i] != U("VC-signed") && PROTO[i] != U("API-asserted") && PROTO[i] != U("none") { if i == 10 { assert PROTO[i][0] != U("VC-signed")[0]; } }
}
lemma SubEq(a: seq<int>, s: seq<int>) ensures SSubstr(a, s) == IsSub(a, s) {
  if IsSub(a, s) { var i :| 0 <= i <= |s| - |a| && At(s, i, a); assert SAt(s, i, a); }
  if SSubstr(a, s) { var i :| SAt(s, i, a); assert 0 <= i <= |s| - |a| && At(s, i, a); }
}
lemma HnpFacts(x: In, NT: Num -> seq<int>, D: J -> TV)
  requires Hnp(x, NT, D).Done?
  ensures AmountStep(x, NT).Done? && CategoryStep(x, NT).Done? && AgeStep(x, NT, D).Done?
  ensures |AmountStep(x, NT).f| == 1 && |CategoryStep(x, NT).f| == 1 && |AgeStep(x, NT, D).f| == (if Truthy(x.issued) && Pos(ToNumber(x.maxAge)) then 1 else 0) && |CartStep(x, D)| == (if Truthy(x.frc) then 1 else 0)
  ensures Hnp(x, NT, D).f == AmountStep(x, NT).f + CategoryStep(x, NT).f + AgeStep(x, NT, D).f + CartStep(x, D) && Hnp(x, NT, D).head == AmountStep(x, NT).head
{
}
lemma Shape(pp: Opt, NT: Num -> seq<int>, D: J -> TV)
  ensures var o := Compute(pp, NT, D); var x := Read(pp); o.Out? ==> o.intact == Intact(x) && o.hp == x.hp && |BaseF(x)| == (if Intact(x) then 3 else 2) && (Truthy(x.hp) ==> o.findings == BaseF(x) && o.hnp == U("na") && o.headroom == HNull) && (!Truthy(x.hp) ==> Hnp(x, NT, D).Done? && o.findings == BaseF(x) + Hnp(x, NT, D).f && o.headroom == Hnp(x, NT, D).head && o.hnp == (if NoFail(Hnp(x, NT, D).f) then U("authorized") else U("blocked")))
  ensures var o := Compute(pp, NT, D); o.Out? ==> o.verdict == Verdict(Read(pp)) && o.sig == SigLabel(SigOf(Read(pp).sig)) && o.rid == (if Truthy(Read(pp).rid) then Read(pp).rid else JNull) && o.note == NOTE && o.asof == ASOF
  ensures EarlyThrow(pp) ==> Compute(pp, NT, D).Rejected?
  ensures Compute(pp, NT, D).Rejected? && !EarlyThrow(pp) ==> !Truthy(Read(pp).hp) && Hnp(Read(pp), NT, D).Thrown?
{
  reveal Compute();
}

lemma Bridge(pp: Opt, NT: Num -> seq<int>, D: J -> TV)
  ensures forall x: Opt, k :: SF(x, k) == Get(x, k)
  ensures forall v :: STr(v) == Truthy(v)
  ensures forall v :: SThrows(v) == Throws(v)
  ensures forall n :: SPos(n) == Pos(n)
  ensures forall a, b :: SLe(a, b) == Le(a, b)
  ensures forall a, b :: SMinus(a, b) == Add(a, Neg(b))
  ensures forall a :: SJoin(a, NT) == JoinCats(a, NT)
  ensures forall a, s :: SSubstr(a, s) == IsSub(a, s)
  ensures forall i, e :: AgeOf(i, e) == ((e - i) as real / 1000.0 + 0.5).Floor
  ensures var s := Read(pp).sig; (SigOf(s) == VC <==> SKey(s, U("VC-signed"))) && (SigOf(s) == API <==> SKey(s, U("API-asserted"))) && (SigOf(s) == Proto <==> SProtoKey(s))
  ensures SEarly(pp) == EarlyThrow(pp)
  ensures var x := Read(pp); x.rid == SD(SPR(pp, U("receipt_id")), JStr([])) && x.ref == SD(SPR(pp, U("payment_mandate_ref")), JStr([])) && x.amount == SD(SPR(pp, U("amount")), JNum(0.0)) && x.currency == SCur(pp) && x.exec == SExec(pp) && x.hp == SHuman(pp) && x.sig == SSigT(pp)
  ensures var x := Read(pp); x.intent == SD(SMC(pp, U("intent_mandate_id")), JStr([])) && x.cart == SD(SMC(pp, U("cart_mandate_id")), JStr([])) && x.pmid == SD(SMC(pp, U("payment_mandate_id")), JStr([])) && x.issued == SIssued(pp) && x.cartAt == SCartAt(pp)
  ensures var x := Read(pp); x.max == SMaxJ(pp) && x.cats == SCats(pp) && x.maxAge == SMaxAgeJ(pp) && x.frc == SD(SHP(pp, U("require_fresh_cart")), JBool(true)) && x.cat == SCat(pp)
  ensures U("VC-signed") !in PROTO && U("API-asserted") !in PROTO && U("none") !in PROTO
  ensures PASS != FAIL && PASS != WARN && FAIL != WARN
{
  ProtoDistinct();
  Lits();
  forall a, s ensures SSubstr(a, s) == IsSub(a, s) { SubEq(a, s); }
  forall x: Opt, k ensures SF(x, k) == Get(x, k) { GetEq(x, k); }
  forall v ensures SThrows(v) == Throws(v) { ThrowsEq(v); }
  forall a ensures SJoin(a, NT) == JoinCats(a, NT) { JoinEq(a, NT); }
  forall i, e ensures AgeOf(i, e) == ((e - i) as real / 1000.0 + 0.5).Floor { AgeEq(i, e); }
  SigFacts(Read(pp).sig);
}
lemma G1(pp: Opt, NT: Num -> seq<int>, D: J -> TV)
  ensures var o := Compute(pp, NT, D); SEarly(pp) ==> o.Rejected?
  ensures var o := Compute(pp, NT, D); o.Rejected? ==> SEarly(pp) || !STr(SHuman(pp))
  ensures var o := Compute(pp, NT, D); !STr(SHuman(pp)) && (SThrows(SMaxJ(pp)) || SCats(pp) == JNull) ==> o.Rejected?
{
  Bridge(pp, NT, D);
  Shape(pp, NT, D);
  var x := Read(pp);
  if Compute(pp, NT, D).Out? && !Truthy(x.hp) { HnpFacts(x, NT, D); }
}

lemma G2(pp: Opt, NT: Num -> seq<int>, D: J -> TV)
  ensures var o := Compute(pp, NT, D); o.Out? ==> (o.intact <==> STr(SD(SMC(pp, U("intent_mandate_id")), JStr([]))) && STr(SD(SMC(pp, U("cart_mandate_id")), JStr([]))) && STr(SD(SMC(pp, U("payment_mandate_id")), JStr([]))))
  ensures var o := Compute(pp, NT, D); o.Out? ==> |o.findings| >= (if o.intact then 3 else 2) && o.findings[0] == Finding(U("mandate_chain_intact"), if o.intact then PASS else FAIL, if o.intact then CHAIN_OK else CHAIN_BAD)
  ensures var o := Compute(pp, NT, D); o.Out? ==> (o.verdict == U("valid") <==> o.intact && SRefOk(pp) && (SKey(SSigT(pp), U("VC-signed")) || SKey(SSigT(pp), U("API-asserted")))) && (o.verdict == U("valid") || o.verdict == U("invalid"))
  ensures var o := Compute(pp, NT, D); o.Out? && o.intact ==> o.findings[1] == Finding(U("receipt_mandate_ref"), if SRefOk(pp) then PASS else FAIL, if SRefOk(pp) then REF_OK else REF_BAD)
  ensures var o := Compute(pp, NT, D); o.Out? ==> var f := o.findings[if o.intact then 2 else 1]; f.check == U("signature") && (f.result == PASS <==> SKey(SSigT(pp), U("VC-signed"))) && (f.result == WARN <==> SKey(SSigT(pp), U("API-asserted"))) && (f.result == FAIL <==> !SKey(SSigT(pp), U("VC-signed")) && !SKey(SSigT(pp), U("API-asserted"))) && f.detail == (if f.result == PASS then VC_LABEL else if f.result == WARN then API_LABEL + API_TAIL else NO_SIG)
  ensures var o := Compute(pp, NT, D); o.Out? ==> o.sig == (if SKey(SSigT(pp), U("VC-signed")) then AText(VC_LABEL) else if SKey(SSigT(pp), U("API-asserted")) then AText(API_LABEL) else if SProtoKey(SSigT(pp)) then NoText else AText(NONE_LABEL))
  ensures var o := Compute(pp, NT, D); o.Out? ==> o.rid == (if STr(SD(SPR(pp, U("receipt_id")), JStr([]))) then SD(SPR(pp, U("receipt_id")), JStr([])) else JNull) && o.hp == SHuman(pp) && o.note == NOTE && o.asof == ASOF
{
  Bridge(pp, NT, D);
  Shape(pp, NT, D);
  var x := Read(pp);
  if Compute(pp, NT, D).Out? && !Truthy(x.hp) { HnpFacts(x, NT, D); }
}

lemma G3(pp: Opt, NT: Num -> seq<int>, D: J -> TV)
  ensures var o := Compute(pp, NT, D); o.Out? && STr(o.hp) ==> o.hnp == U("na") && o.headroom == HNull && |o.findings| == (if o.intact then 3 else 2)
  ensures var o := Compute(pp, NT, D); o.Out? && !STr(o.hp) ==> |o.findings| == (if o.intact then 5 else 4) + (if SAgeOn(pp) then 1 else 0) + (if SCartOn(pp) then 1 else 0)
  ensures var o := Compute(pp, NT, D); o.Out? && !STr(o.hp) ==> (o.hnp == U("authorized") <==> forall k :: (if o.intact then 3 else 2) <= k < |o.findings| ==> o.findings[k].result != FAIL) && (o.hnp == U("authorized") || o.hnp == U("blocked"))
{
  Bridge(pp, NT, D);
  Shape(pp, NT, D);
  var x := Read(pp);
  if Compute(pp, NT, D).Out? && !Truthy(x.hp) { HnpFacts(x, NT, D); NoFailShift(BaseF(x), Hnp(x, NT, D).f); }
}

lemma G4(pp: Opt, NT: Num -> seq<int>, D: J -> TV)
  ensures var o := Compute(pp, NT, D); o.Out? && !STr(o.hp) ==> |o.findings| == (if o.intact then 5 else 4) + (if SAgeOn(pp) then 1 else 0) + (if SCartOn(pp) then 1 else 0)
  ensures var o := Compute(pp, NT, D); o.Out? && !STr(o.hp) ==> var f := o.findings[if o.intact then 3 else 2]; f.check == U("hnp_amount") && (f.result == PASS <==> SPos(SMaxN(pp)) && SLe(SAmtN(pp), SMaxN(pp))) && (f.result == PASS || f.result == FAIL)
  ensures var o := Compute(pp, NT, D); o.Out? && !STr(o.hp) ==> var f := o.findings[if o.intact then 3 else 2]; f.detail == if !SPos(SMaxN(pp)) then AMT_OFF else U("Amount ") + NT(SAmtN(pp)) + U(" ") + Str(SCur(pp), NT) + (if f.result == PASS then U(" \U{2264} max_autonomous_amount ") else U(" exceeds max_autonomous_amount ")) + Str(SMaxJ(pp), NT)
  ensures var o := Compute(pp, NT, D); o.Out? ==> (o.headroom.HNum? <==> !STr(o.hp) && SPos(SMaxN(pp)) && SLe(SAmtN(pp), SMaxN(pp))) && (o.headroom.HNum? ==> o.headroom.n == SMinus(SMaxN(pp), SAmtN(pp)))
{
  Bridge(pp, NT, D);
  Shape(pp, NT, D);
  var x := Read(pp);
  if Compute(pp, NT, D).Out? && !Truthy(x.hp) { HnpFacts(x, NT, D); }
}

lemma G5(pp: Opt, NT: Num -> seq<int>, D: J -> TV)
  ensures var o := Compute(pp, NT, D); o.Out? && !STr(o.hp) ==> |o.findings| == (if o.intact then 5 else 4) + (if SAgeOn(pp) then 1 else 0) + (if SCartOn(pp) then 1 else 0)
  ensures var o := Compute(pp, NT, D); o.Out? && !STr(o.hp) ==> var f := o.findings[if o.intact then 4 else 3]; f.check == U("hnp_category") && (f.result == WARN <==> SNoCats(pp)) && (f.result == PASS <==> !SNoCats(pp) && SCatIn(pp, NT)) && (SCats(pp).JStr? && !SNoCats(pp) ==> f.result == PASS)
  ensures var o := Compute(pp, NT, D); o.Out? && !STr(o.hp) ==> var f := o.findings[if o.intact then 4 else 3]; f.detail == if SNoCats(pp) then CAT_WARN else U("Category \"") + Str(SCat(pp), NT) + (if f.result == PASS then U("\" is in allowed_categories.") else U("\" is NOT in allowed_categories [") + (if SCats(pp).JArr? then SJoin(SCats(pp).a, NT) else []) + U("]."))
{
  Bridge(pp, NT, D);
  Shape(pp, NT, D);
  var x := Read(pp);
  if Compute(pp, NT, D).Out? && !Truthy(x.hp) { HnpFacts(x, NT, D); if x.cats.JArr? { CatInEq(x.cats.a, x.cat); } }
}

lemma G6(pp: Opt, NT: Num -> seq<int>, D: J -> TV)
  ensures var o := Compute(pp, NT, D); o.Out? && !STr(o.hp) ==> |o.findings| == (if o.intact then 5 else 4) + (if SAgeOn(pp) then 1 else 0) + (if SCartOn(pp) then 1 else 0)
  ensures var o := Compute(pp, NT, D); o.Out? && !STr(o.hp) && SAgeOn(pp) ==> var f := o.findings[if o.intact then 5 else 4]; f.check == U("hnp_mandate_age") && (f.result == WARN <==> !SAgeKnown(pp, D)) && (f.result == PASS <==> SAgeKnown(pp, D) && SLe(Fin(SAge(pp, D) as real), ToNumber(SMaxAgeJ(pp))))
  ensures var o := Compute(pp, NT, D); o.Out? && !STr(o.hp) && SAgeOn(pp) ==> var f := o.findings[if o.intact then 5 else 4]; f.detail == if !SAgeKnown(pp, D) then AGE_WARN else U("Mandate age ") + NT(Fin(SAge(pp, D) as real)) + U("s") + (if f.result == PASS then U(" \U{2264} max ") + Str(SMaxAgeJ(pp), NT) + U("s") else U(" exceeds max ") + Str(SMaxAgeJ(pp), NT) + U("s \U{2014} STALE_MANDATE."))
  ensures var o := Compute(pp, NT, D); o.Out? && !STr(o.hp) && SCartOn(pp) ==> var f := o.findings[|o.findings| - 1]; f.check == U("hnp_cart_fresh") && (f.result == PASS <==> SCartOk(pp, D)) && (f.result == PASS || f.result == WARN) && f.detail == (if f.result == PASS then CART_OK else if !STr(SCartAt(pp)) || !STr(SExec(pp)) then CART_MISSING else if SThrows(SCartAt(pp)) || SThrows(SExec(pp)) then CART_PARSE else CART_ORDER)
{
  Bridge(pp, NT, D);
  Shape(pp, NT, D);
  var x := Read(pp);
  if Compute(pp, NT, D).Out? && !Truthy(x.hp) { HnpFacts(x, NT, D); }
}

method TwinCompute(pp: Opt, NT: Num -> seq<int>, D: J -> TV) returns (o: Out)
  ensures SEarly(pp) ==> o.Rejected?
  ensures o.Rejected? ==> SEarly(pp) || !STr(SHuman(pp))
  ensures !STr(SHuman(pp)) && (SThrows(SMaxJ(pp)) || SCats(pp) == JNull) ==> o.Rejected?
  ensures o.Out? ==> (o.intact <==> STr(SD(SMC(pp, U("intent_mandate_id")), JStr([]))) && STr(SD(SMC(pp, U("cart_mandate_id")), JStr([]))) && STr(SD(SMC(pp, U("payment_mandate_id")), JStr([]))))
  ensures o.Out? ==> |o.findings| >= (if o.intact then 3 else 2) && o.findings[0] == Finding(U("mandate_chain_intact"), if o.intact then PASS else FAIL, if o.intact then CHAIN_OK else CHAIN_BAD)
  ensures o.Out? ==> (o.verdict == U("valid") <==> o.intact && SRefOk(pp) && (SKey(SSigT(pp), U("VC-signed")) || SKey(SSigT(pp), U("API-asserted")))) && (o.verdict == U("valid") || o.verdict == U("invalid"))
  ensures o.Out? && o.intact ==> o.findings[1] == Finding(U("receipt_mandate_ref"), if SRefOk(pp) then PASS else FAIL, if SRefOk(pp) then REF_OK else REF_BAD)
  ensures o.Out? ==> var f := o.findings[if o.intact then 2 else 1]; f.check == U("signature") && (f.result == PASS <==> SKey(SSigT(pp), U("VC-signed"))) && (f.result == WARN <==> SKey(SSigT(pp), U("API-asserted"))) && (f.result == FAIL <==> !SKey(SSigT(pp), U("VC-signed")) && !SKey(SSigT(pp), U("API-asserted"))) && f.detail == (if f.result == PASS then VC_LABEL else if f.result == WARN then API_LABEL + API_TAIL else NO_SIG)
  ensures o.Out? ==> o.sig == (if SKey(SSigT(pp), U("VC-signed")) then AText(VC_LABEL) else if SKey(SSigT(pp), U("API-asserted")) then AText(API_LABEL) else if SProtoKey(SSigT(pp)) then NoText else AText(NONE_LABEL))
  ensures o.Out? ==> o.rid == (if STr(SD(SPR(pp, U("receipt_id")), JStr([]))) then SD(SPR(pp, U("receipt_id")), JStr([])) else JNull) && o.hp == SHuman(pp) && o.note == NOTE && o.asof == ASOF
  ensures o.Out? && STr(o.hp) ==> o.hnp == U("na") && o.headroom == HNull && |o.findings| == (if o.intact then 3 else 2)
  ensures o.Out? && !STr(o.hp) ==> |o.findings| == (if o.intact then 5 else 4) + (if SAgeOn(pp) then 1 else 0) + (if SCartOn(pp) then 1 else 0)
  ensures o.Out? && !STr(o.hp) ==> (o.hnp == U("authorized") <==> forall k :: (if o.intact then 3 else 2) <= k < |o.findings| ==> o.findings[k].result != FAIL) && (o.hnp == U("authorized") || o.hnp == U("blocked"))
  ensures o.Out? && !STr(o.hp) ==> var f := o.findings[if o.intact then 3 else 2]; f.check == U("hnp_amount") && (f.result == PASS <==> SPos(SMaxN(pp)) && SLe(SAmtN(pp), SMaxN(pp))) && (f.result == PASS || f.result == FAIL)
  ensures o.Out? && !STr(o.hp) ==> var f := o.findings[if o.intact then 3 else 2]; f.detail == if !SPos(SMaxN(pp)) then AMT_OFF else U("Amount ") + NT(SAmtN(pp)) + U(" ") + Str(SCur(pp), NT) + (if f.result == PASS then U(" \U{2264} max_autonomous_amount ") else U(" exceeds max_autonomous_amount ")) + Str(SMaxJ(pp), NT)
  ensures o.Out? ==> (o.headroom.HNum? <==> !STr(o.hp) && SPos(SMaxN(pp)) && SLe(SAmtN(pp), SMaxN(pp))) && (o.headroom.HNum? ==> o.headroom.n == SMinus(SMaxN(pp), SAmtN(pp)))
  ensures o.Out? && !STr(o.hp) ==> var f := o.findings[if o.intact then 4 else 3]; f.check == U("hnp_category") && (f.result == WARN <==> SNoCats(pp)) && (f.result == PASS <==> !SNoCats(pp) && SCatIn(pp, NT)) && (SCats(pp).JStr? && !SNoCats(pp) ==> f.result == PASS)
  ensures o.Out? && !STr(o.hp) ==> var f := o.findings[if o.intact then 4 else 3]; f.detail == if SNoCats(pp) then CAT_WARN else U("Category \"") + Str(SCat(pp), NT) + (if f.result == PASS then U("\" is in allowed_categories.") else U("\" is NOT in allowed_categories [") + (if SCats(pp).JArr? then SJoin(SCats(pp).a, NT) else []) + U("]."))
  ensures o.Out? && !STr(o.hp) && SAgeOn(pp) ==> var f := o.findings[if o.intact then 5 else 4]; f.check == U("hnp_mandate_age") && (f.result == WARN <==> !SAgeKnown(pp, D)) && (f.result == PASS <==> SAgeKnown(pp, D) && SLe(Fin(SAge(pp, D) as real), ToNumber(SMaxAgeJ(pp))))
  ensures o.Out? && !STr(o.hp) && SAgeOn(pp) ==> var f := o.findings[if o.intact then 5 else 4]; f.detail == if !SAgeKnown(pp, D) then AGE_WARN else U("Mandate age ") + NT(Fin(SAge(pp, D) as real)) + U("s") + (if f.result == PASS then U(" \U{2264} max ") + Str(SMaxAgeJ(pp), NT) + U("s") else U(" exceeds max ") + Str(SMaxAgeJ(pp), NT) + U("s \U{2014} STALE_MANDATE."))
  ensures o.Out? && !STr(o.hp) && SCartOn(pp) ==> var f := o.findings[|o.findings| - 1]; f.check == U("hnp_cart_fresh") && (f.result == PASS <==> SCartOk(pp, D)) && (f.result == PASS || f.result == WARN) && f.detail == (if f.result == PASS then CART_OK else if !STr(SCartAt(pp)) || !STr(SExec(pp)) then CART_MISSING else if SThrows(SCartAt(pp)) || SThrows(SExec(pp)) then CART_PARSE else CART_ORDER)
{
  G1(pp, NT, D);
  G2(pp, NT, D);
  G3(pp, NT, D);
  G4(pp, NT, D);
  G5(pp, NT, D);
  G6(pp, NT, D);
  o := Compute(pp, NT, D);
}

method TwinComputeFull(pp: Opt, NT: Num -> seq<int>, D: J -> TV) returns (o: Out)
{
  o := TwinCompute(pp, NT, D);
}

method AssertSpec(pp: Opt, NT: Num -> seq<int>, D: J -> TV)
{
  var o := TwinCompute(pp, NT, D);
  assert SEarly(pp) ==> o.Rejected?;
  assert o.Rejected? ==> SEarly(pp) || !STr(SHuman(pp));
  assert !STr(SHuman(pp)) && (SThrows(SMaxJ(pp)) || SCats(pp) == JNull) ==> o.Rejected?;
  assert o.Out? ==> (o.intact <==> STr(SD(SMC(pp, U("intent_mandate_id")), JStr([]))) && STr(SD(SMC(pp, U("cart_mandate_id")), JStr([]))) && STr(SD(SMC(pp, U("payment_mandate_id")), JStr([]))));
  assert o.Out? ==> |o.findings| >= (if o.intact then 3 else 2) && o.findings[0] == Finding(U("mandate_chain_intact"), if o.intact then PASS else FAIL, if o.intact then CHAIN_OK else CHAIN_BAD);
  assert o.Out? ==> (o.verdict == U("valid") <==> o.intact && SRefOk(pp) && (SKey(SSigT(pp), U("VC-signed")) || SKey(SSigT(pp), U("API-asserted")))) && (o.verdict == U("valid") || o.verdict == U("invalid"));
  assert o.Out? && o.intact ==> o.findings[1] == Finding(U("receipt_mandate_ref"), if SRefOk(pp) then PASS else FAIL, if SRefOk(pp) then REF_OK else REF_BAD);
  assert o.Out? ==> var f := o.findings[if o.intact then 2 else 1]; f.check == U("signature") && (f.result == PASS <==> SKey(SSigT(pp), U("VC-signed"))) && (f.result == WARN <==> SKey(SSigT(pp), U("API-asserted"))) && (f.result == FAIL <==> !SKey(SSigT(pp), U("VC-signed")) && !SKey(SSigT(pp), U("API-asserted"))) && f.detail == (if f.result == PASS then VC_LABEL else if f.result == WARN then API_LABEL + API_TAIL else NO_SIG);
  assert o.Out? ==> o.sig == (if SKey(SSigT(pp), U("VC-signed")) then AText(VC_LABEL) else if SKey(SSigT(pp), U("API-asserted")) then AText(API_LABEL) else if SProtoKey(SSigT(pp)) then NoText else AText(NONE_LABEL));
  assert o.Out? ==> o.rid == (if STr(SD(SPR(pp, U("receipt_id")), JStr([]))) then SD(SPR(pp, U("receipt_id")), JStr([])) else JNull) && o.hp == SHuman(pp) && o.note == NOTE && o.asof == ASOF;
  assert o.Out? && STr(o.hp) ==> o.hnp == U("na") && o.headroom == HNull && |o.findings| == (if o.intact then 3 else 2);
  assert o.Out? && !STr(o.hp) ==> |o.findings| == (if o.intact then 5 else 4) + (if SAgeOn(pp) then 1 else 0) + (if SCartOn(pp) then 1 else 0);
  assert o.Out? && !STr(o.hp) ==> (o.hnp == U("authorized") <==> forall k :: (if o.intact then 3 else 2) <= k < |o.findings| ==> o.findings[k].result != FAIL) && (o.hnp == U("authorized") || o.hnp == U("blocked"));
  assert o.Out? && !STr(o.hp) ==> var f := o.findings[if o.intact then 3 else 2]; f.check == U("hnp_amount") && (f.result == PASS <==> SPos(SMaxN(pp)) && SLe(SAmtN(pp), SMaxN(pp))) && (f.result == PASS || f.result == FAIL);
  assert o.Out? && !STr(o.hp) ==> var f := o.findings[if o.intact then 3 else 2]; f.detail == if !SPos(SMaxN(pp)) then AMT_OFF else U("Amount ") + NT(SAmtN(pp)) + U(" ") + Str(SCur(pp), NT) + (if f.result == PASS then U(" \U{2264} max_autonomous_amount ") else U(" exceeds max_autonomous_amount ")) + Str(SMaxJ(pp), NT);
  assert o.Out? ==> (o.headroom.HNum? <==> !STr(o.hp) && SPos(SMaxN(pp)) && SLe(SAmtN(pp), SMaxN(pp))) && (o.headroom.HNum? ==> o.headroom.n == SMinus(SMaxN(pp), SAmtN(pp)));
  assert o.Out? && !STr(o.hp) ==> var f := o.findings[if o.intact then 4 else 3]; f.check == U("hnp_category") && (f.result == WARN <==> SNoCats(pp)) && (f.result == PASS <==> !SNoCats(pp) && SCatIn(pp, NT)) && (SCats(pp).JStr? && !SNoCats(pp) ==> f.result == PASS);
  assert o.Out? && !STr(o.hp) ==> var f := o.findings[if o.intact then 4 else 3]; f.detail == if SNoCats(pp) then CAT_WARN else U("Category \"") + Str(SCat(pp), NT) + (if f.result == PASS then U("\" is in allowed_categories.") else U("\" is NOT in allowed_categories [") + (if SCats(pp).JArr? then SJoin(SCats(pp).a, NT) else []) + U("]."));
  assert o.Out? && !STr(o.hp) && SAgeOn(pp) ==> var f := o.findings[if o.intact then 5 else 4]; f.check == U("hnp_mandate_age") && (f.result == WARN <==> !SAgeKnown(pp, D)) && (f.result == PASS <==> SAgeKnown(pp, D) && SLe(Fin(SAge(pp, D) as real), ToNumber(SMaxAgeJ(pp))));
  assert o.Out? && !STr(o.hp) && SAgeOn(pp) ==> var f := o.findings[if o.intact then 5 else 4]; f.detail == if !SAgeKnown(pp, D) then AGE_WARN else U("Mandate age ") + NT(Fin(SAge(pp, D) as real)) + U("s") + (if f.result == PASS then U(" \U{2264} max ") + Str(SMaxAgeJ(pp), NT) + U("s") else U(" exceeds max ") + Str(SMaxAgeJ(pp), NT) + U("s \U{2014} STALE_MANDATE."));
  assert o.Out? && !STr(o.hp) && SCartOn(pp) ==> var f := o.findings[|o.findings| - 1]; f.check == U("hnp_cart_fresh") && (f.result == PASS <==> SCartOk(pp, D)) && (f.result == PASS || f.result == WARN) && f.detail == (if f.result == PASS then CART_OK else if !STr(SCartAt(pp)) || !STr(SExec(pp)) then CART_MISSING else if SThrows(SCartAt(pp)) || SThrows(SExec(pp)) then CART_PARSE else CART_ORDER);
}

// ---- Witness lemmas ----
// Human not present, amount exactly at the cap: the amount check passes with zero headroom; no categories gives a warning, which
// does not block; the receipt itself is invalid (no mandate chain, no signature).
lemma Witness1(NT: Num -> seq<int>, D: J -> TV)
  ensures var pp := Some(JObj([(U("payment_receipt"), JObj([(U("human_present"), JBool(false)), (U("amount"), JNum(100.0))])),
                               (U("hnp_policy"), JObj([(U("max_autonomous_amount"), JNum(100.0)), (U("require_fresh_cart"), JBool(false))]))]));
          var o := Compute(pp, NT, D); o.Out? && o.hnp == U("authorized") && |o.findings| == 4 && o.headroom == HNum(Fin(0.0)) && o.verdict == U("invalid") && o.findings[3].result == WARN
{
  reveal Compute();
  assert U("allowed_categories")[0] != U("require_fresh_cart")[0];
  Lits();
}
// A text allowed_categories that does not contain the category: compute() throws (String has no join), and so does the model.
lemma Witness2(NT: Num -> seq<int>, D: J -> TV)
  ensures var pp := Some(JObj([(U("payment_receipt"), JObj([(U("human_present"), JBool(false))])),
                               (U("hnp_policy"), JObj([(U("allowed_categories"), JStr(U("food"))), (U("payment_category"), JStr(U("fuel")))]))]));
          Compute(pp, NT, D).Rejected?
{
  reveal Compute();
  var pp := Some(JObj([(U("payment_receipt"), JObj([(U("human_present"), JBool(false))])),
                       (U("hnp_policy"), JObj([(U("allowed_categories"), JStr(U("food"))), (U("payment_category"), JStr(U("fuel")))]))]));
  var x := Read(pp);
  assert x.cats == JStr(U("food")) && x.cat == JStr(U("fuel"));
  assert !IsSub(U("fuel"), U("food")) by { if IsSub(U("fuel"), U("food")) { var i :| 0 <= i <= 0 && At(U("food"), i, U("fuel")); assert U("food")[2] != U("fuel")[2]; } }
}
