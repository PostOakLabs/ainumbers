// Dafny model of compute() for art-30-agent-commerce-conformance-validator.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// Numbers are exact reals (each input number is a double; the driver passes its exact value), and the 0.005 and
// 0.01 limits are compared exactly. The model answers Unsupported where the kernel would need what the model does
// not carry: JSON.parse of a payload given as text, JavaScript's formatting of a number that is not a whole number
// below 10^21, toUpperCase of a text that is not ASCII, a <= that converts a text or array holding a digit to a
// number, and TTL arithmetic beyond safe integers. It answers Throws where the kernel throws a TypeError, and a
// refusal anywhere wins over a TypeError.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype Option<T> = Nothing | Just(x: T)

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function LookupPairs(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else LookupPairs(ps[1..], key)
}
predicate Falsy(v: J) { v == JNull || v == JBool(false) || v == JNum(0.0) || v == JStr([]) }
predicate Truthy(x: Opt) { x.Some? && !Falsy(x.v) }
predicate Nullish(x: Opt) { x.None? || x.v == JNull }
// x.key: only an object has these members (none of the names read here is a member of a text, array or number).
function Get(x: Opt, key: seq<int>): Opt { if x.Some? && x.v.JObj? then LookupPairs(x.v.o, key) else None }
// a || b, a ?? b
function Or(a: Opt, b: Opt): Opt { if Truthy(a) then a else b }
function Coalesce(a: Opt, b: Opt): Opt { if Nullish(a) then b else a }
// x === y for two values read from the input: an array or object is never === another one.
predicate StrictEq(x: Opt, y: Opt) { (x.None? && y.None?) || (x.Some? && y.Some? && !x.v.JArr? && !x.v.JObj? && x.v == y.v) }
predicate IsNum(x: Opt) { x.Some? && x.v.JNum? }
predicate IsStr(x: Opt) { x.Some? && x.v.JStr? }
predicate IsBool(x: Opt) { x.Some? && x.v.JBool? }
predicate InStrs(x: Opt, l: seq<seq<int>>) { x.Some? && x.v.JStr? && x.v.s in l }

// ---- String(v) ----
function IntStr(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else IntStr(n / 10) + [48 + n % 10] }
function NumStr(n: int): seq<int> { if n >= 0 then IntStr(n) else U("-") + IntStr(-n) }
datatype SR = SOk(t: seq<int>) | SNo
const E21: int := 1000000000000000000000
predicate PlainInt(r: real) { r == r.Floor as real && -E21 < r.Floor < E21 }
function StrJ(v: J): SR decreases v, 1 {
  match v {
    case JNull => SOk(U("null"))
    case JBool(b) => SOk(if b then U("true") else U("false"))
    case JNum(r) => if PlainInt(r) then SOk(NumStr(r.Floor)) else SNo
    case JStr(s) => SOk(s)
    case JArr(a) => Join(a)
    case JObj(_) => SOk(U("[object Object]"))
  }
}
function Join(a: seq<J>): SR decreases a, 0 {
  if |a| == 0 then SOk([])
  else
    var h := if a[0] == JNull then SOk([]) else StrJ(a[0]);
    var t := Join(a[1..]);
    if h.SNo? || t.SNo? then SNo else SOk(h.t + (if |a| > 1 then U(",") else []) + t.t)
}
function Str(x: Opt): SR { if x.None? then SOk(U("undefined")) else StrJ(x.v) }

// ---- the result of a check, or the reason the model stops ----
datatype Check = Check(code: seq<int>, status: seq<int>, note: seq<int>)
datatype Cs = Cs(cs: seq<Check>) | Unsup(why: seq<int>) | Throws
function PASS(): seq<int> { U("pass") }
function FAIL(): seq<int> { U("fail") }
function WARN(): seq<int> { U("warn") }
function PF(b: bool): seq<int> { if b then U("pass") else U("fail") }
function PW(b: bool): seq<int> { if b then U("pass") else U("warn") }
// A note built from fixed text around String(v).
function Note(pre: seq<int>, v: Opt): Option<seq<int>> { var s := Str(v); if s.SOk? then Just(pre + s.t) else Nothing }
// A refusal wins over a TypeError, wherever each happens: the model refuses whenever any part needs what it does not carry.
function Cat(a: Cs, b: Cs): Cs { if a.Cs? && b.Cs? then Cs(a.cs + b.cs) else if a.Unsup? then a else if b.Unsup? then b else Throws }
function C1(fam: string, rest: string, status: seq<int>, note: seq<int>): Cs { Cs([Check(U(fam) + U(rest), status, note)]) }
function CN(fam: string, rest: string, status: seq<int>, note: Option<seq<int>>): Cs { if note.Just? then C1(fam, rest, status, note.x) else Unsup(U("text")) }

// ---- toUpperCase on ASCII text; x?.toUpperCase() ----
datatype UP = UUndef | UStr(s: seq<int>) | UNo | UThrow
predicate Ascii(s: seq<int>) { forall i :: 0 <= i < |s| ==> 0 <= s[i] < 128 }
function Upper(s: seq<int>): seq<int> { seq(|s|, i requires 0 <= i < |s| => if 97 <= s[i] <= 122 then s[i] - 32 else s[i]) }
function OptUpper(x: Opt): UP { if Nullish(x) then UUndef else if !x.v.JStr? then UThrow else if Ascii(x.v.s) then UStr(Upper(x.v.s)) else UNo }

// ---- a <= b with JavaScript's conversion to number (undefined is NaN, null is 0, booleans are 0 and 1) ----
datatype NumC = NC(r: real) | NaN | NCNo
// Number(text): empty or white space is 0; a text with no digit is NaN (unless it spells Infinity); others are not followed.
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
predicate HasDigit(s: seq<int>) { exists i :: 0 <= i < |s| && IsDigit(s[i]) }
function StrNumC(s: seq<int>): NumC {
  var t := TrimR(TrimL(s));
  if |t| == 0 then NC(0.0) else if t == U("Infinity") || t == U("+Infinity") || t == U("-Infinity") || HasDigit(t) then NCNo else NaN
}
function ToNumC(x: Opt): NumC {
  if x.None? then NaN else match x.v {
    case JNull => NC(0.0) case JBool(b) => NC(if b then 1.0 else 0.0) case JNum(r) => NC(r) case JStr(s) => StrNumC(s)
    case JArr(_) => var t := StrJ(x.v); if t.SOk? then StrNumC(t.t) else NCNo
    case JObj(_) => NaN
  }
}

// ---- |a - b| < t, decided in exact arithmetic (t is the double nearest 0.005 or 0.01) ----
const T005: real := 5764607523034235.0 / 1152921504606846976.0
const T01: real := 5764607523034235.0 / 576460752303423488.0
function AbsR(x: real): real { if x < 0.0 then -x else x }

// ---- parseFloat(text) ----
predicate IsWs(c: int) {
  c == 0x09 || c == 0x0B || c == 0x0C || c == 0x20 || c == 0xA0 || c == 0xFEFF || c == 0x0A || c == 0x0D || c == 0x2028 || c == 0x2029
  || c == 0x1680 || (0x2000 <= c <= 0x200A) || c == 0x202F || c == 0x205F || c == 0x3000
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
predicate IsDigit(c: int) { 48 <= c <= 57 }
function DigitRun(s: seq<int>, i: nat): nat requires i <= |s| decreases |s| - i ensures i <= DigitRun(s, i) <= |s| { if i < |s| && IsDigit(s[i]) then DigitRun(s, i + 1) else i }
function Digits(s: seq<int>): int requires forall i :: 0 <= i < |s| ==> IsDigit(s[i]) decreases |s| ensures Digits(s) >= 0 {
  if |s| == 0 then 0 else assert IsDigit(s[|s| - 1]); assert forall i :: 0 <= i < |s| - 1 ==> s[..|s| - 1][i] == s[i]; 10 * Digits(s[..|s| - 1]) + (s[|s| - 1] - 48)
}
function Pow10(n: nat): nat decreases n ensures Pow10(n) >= 1 { if n == 0 then 1 else 10 * Pow10(n - 1) }
predicate StartsWith(s: seq<int>, p: seq<int>) { |p| <= |s| && s[..|p|] == p }
// A finite decimal: sign, the significant digits without leading or trailing zeros (empty for zero), and the
// decimal exponent of the last of them.
datatype PFR = PNaN | PInf(neg: bool) | PDec(neg: bool, digs: seq<int>, e: int)
function StripL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && s[0] == 48 then StripL(s[1..]) else s }
function StripRCount(s: seq<int>): nat decreases |s| ensures StripRCount(s) <= |s| { if |s| > 0 && s[|s| - 1] == 48 then 1 + StripRCount(s[..|s| - 1]) else 0 }
function ParseFloat(s0: seq<int>): PFR {
  var s := TrimL(s0);
  var neg := |s| > 0 && s[0] == 45;
  var b := if |s| > 0 && (s[0] == 43 || s[0] == 45) then s[1..] else s;
  if StartsWith(b, U("Infinity")) then PInf(neg)
  else
    var i1 := DigitRun(b, 0);
    var hasDot := i1 < |b| && b[i1] == 46;
    var i2 := if hasDot then DigitRun(b, i1 + 1) else i1;
    var ip := b[..i1]; var fp := if hasDot then b[i1 + 1..i2] else [];
    if |ip| + |fp| == 0 then PNaN
    else
      var hasE := i2 < |b| && (b[i2] == 101 || b[i2] == 69);
      var j := if hasE && i2 + 1 < |b| && (b[i2 + 1] == 43 || b[i2 + 1] == 45) then i2 + 2 else i2 + 1;
      var j2 := if hasE && j <= |b| then DigitRun(b, j) else 0;
      var useE := hasE && j <= |b| && j2 > j;
      var ex: int := if useE then (if b[i2 + 1] == 45 then 0 - DigitsT(b[j..j2]) else DigitsT(b[j..j2])) else 0;
      var all := StripL(ip + fp);
      var z := StripRCount(all);
      var digs := all[..|all| - z];
      PDec(neg, digs, ex - |fp| + z)
}
// The value of a run of digits (each code unit read as its digit; the runs passed here hold only digits).
function DigitsT(s: seq<int>): nat decreases |s| { if |s| == 0 then 0 else 10 * DigitsT(s[..|s| - 1]) + (if IsDigit(s[|s| - 1]) then s[|s| - 1] - 48 else 0) }
function DecVal(digs: seq<int>, e: int): real {
  if e >= 0 then (DigitsT(digs) * Pow10(e)) as real else DigitsT(digs) as real / Pow10(-e) as real
}
// String(x) of the double nearest a decimal of at most 15 significant digits is that decimal, written the JavaScript way.
function DecText(neg: bool, digs: seq<int>, e: int): SR {
  var k := |digs|; var n := k + e;
  if k == 0 then SOk(U("0"))
  else if k > 15 || n > 21 || n <= -6 then SNo
  else
    var body := if k <= n then digs + seq(n - k, _ => 48) else if n > 0 then digs[..n] + U(".") + digs[n..] else U("0.") + seq(-n, _ => 48) + digs;
    SOk((if neg then U("-") else []) + body)
}

// ---- the regular expressions of the TAP check ----
// /key="([^"]+)"/ : the first place where key=" is followed by one or more code units other than " and then a ".
function QuoteEnd(s: seq<int>, i: nat): int requires i <= |s| decreases |s| - i ensures -1 <= QuoteEnd(s, i) < |s| { if i == |s| then -1 else if s[i] == 34 then i else QuoteEnd(s, i + 1) }
function QuotedAt(s: seq<int>, key: seq<int>, i: nat): Option<seq<int>> requires i <= |s| && |key| > 0 decreases |s| - i {
  if i + |key| > |s| then Nothing
  else if s[i..i + |key|] == key && QuoteEnd(s, i + |key|) > i + |key| then Just(s[i + |key|..QuoteEnd(s, i + |key|)])
  else QuotedAt(s, key, i + 1)
}
// /key(\d+)/ : the digits after the first place where key is followed by a digit.
function DigitsAt(s: seq<int>, key: seq<int>, i: nat): Option<seq<int>> requires i <= |s| && |key| > 0 decreases |s| - i {
  if i + |key| > |s| then Nothing
  else if s[i..i + |key|] == key && DigitRun(s, i + |key|) > i + |key| then Just(s[i + |key|..DigitRun(s, i + |key|)])
  else DigitsAt(s, key, i + 1)
}
predicate ContainsAt(s: seq<int>, p: seq<int>, i: nat) requires i <= |s| decreases |s| - i { (i + |p| <= |s| && s[i..i + |p|] == p) || (i < |s| && ContainsAt(s, p, i + 1)) }
predicate Contains(s: seq<int>, p: seq<int>) { ContainsAt(s, p, 0) }
// s.replace(/^sig\d*=:/, '').replace(/:$/, '')
function StripSig(s: seq<int>): seq<int> {
  var a := if StartsWith(s, U("sig")) && DigitRun(s, 3) + 1 < |s| && s[DigitRun(s, 3)] == 61 && s[DigitRun(s, 3) + 1] == 58 then s[DigitRun(s, 3) + 2..] else s;
  if |a| > 0 && a[|a| - 1] == 58 then a[..|a| - 1] else a
}
predicate B64Char(c: int) { (65 <= c <= 90) || (97 <= c <= 122) || IsDigit(c) || c == 43 || c == 47 }
function B64Run(s: seq<int>, i: nat): nat requires i <= |s| decreases |s| - i ensures i <= B64Run(s, i) <= |s| { if i < |s| && B64Char(s[i]) then B64Run(s, i + 1) else i }
// /^[A-Za-z0-9+/]+=*$/
predicate B64(s: seq<int>) { var k := B64Run(s, 0); k >= 1 && forall i :: k <= i < |s| ==> s[i] == 61 }
// /^[0-9a-f]{64}$/ on String(v || '')
predicate Hex64(x: Opt) {
  var s := Str(Or(x, Some(JStr([]))));
  s.SOk? && |s.t| == 64 && forall i :: 0 <= i < 64 ==> IsDigit(s.t[i]) || 97 <= s.t[i] <= 102
}

// ---- AP2 ----
function Seq(l: seq<Cs>): Cs decreases |l| { if |l| == 0 then Cs([]) else Cat(l[0], Seq(l[1..])) }
function UpEq(a: Opt, b: Opt, fam: string, rest: string, note: string): Cs {
  var x := OptUpper(a); var y := OptUpper(b);
  if x.UNo? || y.UNo? then Unsup(U("upper")) else if x.UThrow? || y.UThrow? then Throws
  else C1(fam, rest, PW((x.UUndef? && y.UUndef?) || (x.UStr? && y.UStr? && x.s == y.s)), U(note))
}
// a <= b: when both sides are texts after ToPrimitive (a text, an array joined, an object as [object Object]),
// JavaScript compares the code units; otherwise it compares the numbers.
datatype PS = PSStr(s: seq<int>) | PSNot | PSNo
function Prim(x: Opt): PS {
  if x.None? then PSNot else match x.v {
    case JStr(s) => PSStr(s)
    case JArr(_) => var t := StrJ(x.v); if t.SOk? then PSStr(t.t) else PSNo
    case JObj(_) => PSStr(U("[object Object]"))
    case _ => PSNot
  }
}
function LexLt(s: seq<int>, t: seq<int>): bool decreases |s| { if |t| == 0 then false else if |s| == 0 then true else if s[0] != t[0] then s[0] < t[0] else LexLt(s[1..], t[1..]) }
function LeCoerce(a: Opt, b: Opt): Option<bool> {
  var p := Prim(a); var q := Prim(b);
  if p.PSNo? || q.PSNo? then Nothing
  else if p.PSStr? && q.PSStr? then Just(!LexLt(q.s, p.s))
  else
    var x := ToNumC(a); var y := ToNumC(b);
    if x.NaN? || y.NaN? then Just(false) else if x.NCNo? || y.NCNo? then Nothing else Just(x.r <= y.r)
}
function AP2Head(intent: Opt): Cs {
  var scope := Get(intent, U("scope"));
  var scopeOk := Truthy(scope) && Get(scope, U("merchant_ids")).Some? && Get(scope, U("merchant_ids")).v.JArr? && Truthy(Get(scope, U("currency"))) && IsNum(Get(scope, U("max_amount")));
  Seq([C1("AP2-", "I00", PASS(), U("intent block present")),
    CN("AP2-", "I01", PF(Get(intent, U("mandate_type")) == Some(JStr(U("intent")))), Note(U("mandate_type="), Get(intent, U("mandate_type")))),
    C1("AP2-", "I02", PF(Truthy(Get(intent, U("mandate_id")))), U("mandate_id present")),
    C1("AP2-", "I03", PW(Truthy(Get(intent, U("expires_at")))), if Truthy(Get(intent, U("expires_at"))) then U("expires_at present") else U("expires_at missing")),
    C1("AP2-", "I04", PF(scopeOk), U("scope fields: merchant_ids, currency, max_amount")),
    C1("AP2-", "I05", PW(IsBool(Get(intent, U("human_not_present")))), U("human_not_present bool")),
    C1("AP2-", "I06", PW(Truthy(Get(intent, U("issuer_id")))), U("issuer_id present"))])
}
function AP2Cart(intent: Opt, cart: Opt): Cs {
  var items := Get(cart, U("items"));
  if !Truthy(cart) then Cs([]) else Seq([
    CN("AP2-", "C01", PF(Get(cart, U("mandate_type")) == Some(JStr(U("cart")))), Note(U("cart.mandate_type="), Get(cart, U("mandate_type")))),
    C1("AP2-", "C02", PF(StrictEq(Get(cart, U("parent_mandate_id")), Get(intent, U("mandate_id")))), U("parent_mandate_id matches intent.mandate_id")),
    C1("AP2-", "C03", PW(Hex64(Get(cart, U("parent_hash")))), U("parent_hash 64-hex")),
    C1("AP2-", "C04", PF(items.Some? && items.v.JArr? && |items.v.a| > 0), U("cart.items non-empty"))])
}
function AP2Pay(intent: Opt, cart: Opt, payment: Opt): Cs {
  if !Truthy(payment) then C1("AP2-", "P00", FAIL(), U("payment block missing"))
  else
    var scope := Get(intent, U("scope"));
    var expected := if Truthy(cart) then Get(cart, U("mandate_id")) else Get(intent, U("mandate_id"));
    var amt := Get(payment, U("amount"));
    var le := LeCoerce(amt, Get(scope, U("max_amount")));
    var hnp := Get(payment, U("human_not_present"));
    Seq([C1("AP2-", "P00", PASS(), U("payment block present")),
      CN("AP2-", "P01", PF(Get(payment, U("mandate_type")) == Some(JStr(U("payment")))), Note(U("payment.mandate_type="), Get(payment, U("mandate_type")))),
      C1("AP2-", "P02", PF(StrictEq(Get(payment, U("parent_mandate_id")), expected)), U("payment.parent_mandate_id chain")),
      C1("AP2-", "P03", PW(Hex64(Get(payment, U("parent_hash")))), U("parent_hash 64-hex")),
      C1("AP2-", "P04", PF(IsNum(amt) && amt.v.r > 0.0), U("payment.amount>0")),
      UpEq(Get(scope, U("currency")), Get(payment, U("currency")), "AP2-", "P05", "currency matches intent.scope.currency"),
      if le.Just? then C1("AP2-", "P06", PW(le.x), U("amount within max_amount cap")) else Unsup(U("compare")),
      C1("AP2-", "P07", PW(IsBool(hnp) && StrictEq(hnp, Get(intent, U("human_not_present")))), U("human_not_present consistent")),
      C1("AP2-", "P08", PF(Truthy(Get(payment, U("payment_method")))), U("payment_method present"))])
}
function AP2(trio: Opt): Cs {
  if !Truthy(trio) then C1("AP2-", "I00", FAIL(), U("ap2_mandate_trio is null/missing"))
  else
    var intent := Get(trio, U("intent")); var cart := Get(trio, U("cart")); var payment := Get(trio, U("payment"));
    if !Truthy(intent) then C1("AP2-", "I00", FAIL(), U("intent block missing"))
    else Cat(AP2Head(intent), Cat(AP2Cart(intent, cart), AP2Pay(intent, cart, payment)))
}

// ---- ACP ----
const SIG_PREFIXES: seq<seq<int>> := [U("sha256-hmac:"), U("rs256:"), U("es256:"), U("ed25519:")]
const SPT_FIELDS: seq<seq<int>> := [U("payment_token_id"), U("token_type"), U("scope"), U("issued_at"), U("expires_at"), U("merchant_id")]
predicate SafeIntR(r: real) { r == r.Floor as real && -9007199254740991 <= r.Floor <= 9007199254740991 }
function ACP(p: Opt): Cs {
  var mt0 := Get(p, U("message_type"));
  var mt := if Truthy(mt0) then mt0
            else if Truthy(Get(p, U("agent_id"))) || Truthy(Get(p, U("idempotency_key"))) then Some(JStr(U("CheckoutRequest")))
            else if Truthy(Get(p, U("checkout_id"))) || Truthy(Get(p, U("shared_payment_token"))) then Some(JStr(U("CheckoutResponse")))
            else Some(JStr(U("unknown")));
  var r0 := CN("ACP-", "R00", PF(InStrs(mt, [U("CheckoutRequest"), U("CheckoutResponse")])), Note(U("message_type="), mt));
  if mt == Some(JStr(U("CheckoutRequest"))) then
    var sig := Or(Get(p, U("signature")), Some(JStr([])));
    var s1 := if !Truthy(sig) then C1("ACP-", "SIG1", PASS(), U("signature prefix valid"))
              else if !sig.v.JStr? then Throws
              else C1("ACP-", "SIG1", PW(exists k :: 0 <= k < |SIG_PREFIXES| && StartsWith(sig.v.s, SIG_PREFIXES[k])), U("signature prefix valid"));
    Seq([r0, C1("ACP-", "R01", PF(Truthy(Get(p, U("agent_id")))), U("agent_id present")), C1("ACP-", "R02", PF(Truthy(Get(p, U("merchant_id")))), U("merchant_id present")),
      C1("ACP-", "R03", PF(Truthy(Get(p, U("currency")))), U("currency present")), C1("ACP-", "R04", PF(IsNum(Get(p, U("amount")))), U("amount present")),
      C1("ACP-", "R05", PW(Truthy(Get(p, U("idempotency_key")))), U("idempotency_key present")), s1])
  else if mt == Some(JStr(U("CheckoutResponse"))) then
    var spt := Get(p, U("shared_payment_token"));
    var all := Truthy(spt) && forall k :: 0 <= k < |SPT_FIELDS| ==> !Nullish(Get(spt, SPT_FIELDS[k]));
    var rest := (if !Truthy(spt) then Cs([]) else
      var ex := Get(spt, U("expires_at")); var isd := Get(spt, U("issued_at"));
      var t2 := if !(IsNum(ex) && IsNum(isd)) then C1("ACP-", "SPT2", PASS(), U("ttl not numeric, skip"))
                else if !(SafeIntR(ex.v.r) && SafeIntR(isd.v.r) && SafeIntR(ex.v.r - isd.v.r)) then Unsup(U("ttl"))
                else var ttl := ex.v.r.Floor - isd.v.r.Floor; C1("ACP-", "SPT2", PW(ttl <= 3600), U("ttl=") + NumStr(ttl) + U("s"));
      Seq([CN("ACP-", "SPT1", PW(InStrs(Get(spt, U("scope")), [U("single_use"), U("multi_use")])), Note(U("scope="), Get(spt, U("scope")))), t2]));
    Seq([r0, C1("ACP-", "R01", PF(Truthy(Get(p, U("checkout_id")))), U("checkout_id present")), C1("ACP-", "R02", PF(Truthy(Get(p, U("status")))), U("status present")),
      C1("ACP-", "R03", PF(IsNum(Get(p, U("amount_charged")))), U("amount_charged present")), C1("ACP-", "R04", PF(Truthy(Get(p, U("currency")))), U("currency present")),
      C1("ACP-", "R05", PF(Truthy(Get(p, U("merchant_id")))), U("merchant_id present")), C1("ACP-", "SPT0", PF(all), U("shared_payment_token has all 6 fields")), rest])
  else r0
}

// ---- TAP ----
const VALID_ALGS: seq<seq<int>> := [U("ed25519"), U("ecdsa-p256-sha256"), U("rsa-pss-sha512"), U("hmac-sha256")]
function TAP(h: Opt): Cs {
  var si := Or(Or(Get(h, U("Signature-Input")), Get(h, U("signature-input"))), Some(JStr([])));
  var sb := Or(Or(Get(h, U("Signature")), Get(h, U("signature"))), Some(JStr([])));
  if !si.v.JStr? || !sb.v.JStr? then Throws
  else
    var s := si.v.s; var b := sb.v.s;
    var alg := QuotedAt(s, U("alg=\""), 0);
    var cr := DigitsAt(s, U("created="), 0); var ex := DigitsAt(s, U("expires="), 0);
    var keyid := QuotedAt(s, U("keyid=\""), 0);
    var t5 := (if ex.Just? && cr.Just? then
                (if |ex.x| > 15 || |cr.x| > 15 then Unsup(U("ttl"))
                 else var ttl := DigitsT(ex.x) - DigitsT(cr.x); C1("TAP-", "S05", PW(ttl <= 86400), U("ttl=") + NumStr(ttl) + U("s")))
              else C1("TAP-", "S05", PASS(), U("expires not present, skip ttl check")));
    Seq([C1("TAP-", "S01", PF(|s| > 0), U("Signature-Input header present")), C1("TAP-", "S02", PF(|b| > 0), U("Signature header present")),
      C1("TAP-", "S03", PF(alg.Just? && alg.x in VALID_ALGS), U("alg=") + (if alg.Just? then alg.x else U("null"))),
      C1("TAP-", "S04", PF(cr.Just?), U("created timestamp present")), t5,
      C1("TAP-", "S06", PW(keyid.Just?), U("keyid present")),
      C1("TAP-", "S07", PW(Contains(s, U("@method")) || Contains(s, U("@path"))), U("@method or @path in Signature-Input")),
      C1("TAP-", "S08", PW(B64(StripSig(b))), U("Signature body base64"))])
}

// ---- x402 ----
const LIM300: int := 300
// parseFloat(String(v)), and whether the model can use its value: a finite decimal far enough from the double range's ends.
datatype PFX = PFNo | PFOk(p: PFR)
function PFOf(v: Opt): PFX {
  var s := Str(v);
  if s.SNo? then PFNo else
  var p := ParseFloat(s.t);
  if p.PDec? && |p.digs| > 0 && (|p.digs| + p.e > LIM300 || |p.digs| + p.e < -LIM300) then PFNo else PFOk(p)
}
predicate PFPos(p: PFR) { (p.PInf? && !p.neg) || (p.PDec? && !p.neg && |p.digs| > 0) }
function X402(p: Opt): Cs {
  var pf := PFOf(Get(p, U("maxAmountRequired")));
  Seq([CN("X402", "-F01", PF(InStrs(Get(p, U("scheme")), [U("exact"), U("open")])), Note(U("scheme="), Get(p, U("scheme")))),
    C1("X402", "-F02", PF(Truthy(Get(p, U("network")))), U("network present")),
    if pf.PFNo? then Unsup(U("number")) else CN("X402", "-F03", PF(PFPos(pf.p)), Note(U("maxAmountRequired="), Get(p, U("maxAmountRequired")))),
    C1("X402", "-F04", PF(Truthy(Get(p, U("asset")))), U("asset present")),
    C1("X402", "-F05", PF(Truthy(Get(p, U("payTo")))), U("payTo present")),
    C1("X402", "-F06", PW(IsStr(Get(Get(p, U("extra")), U("resource")))), U("extra.resource string"))])
}

// ---- MPP ----
function MPP(s: Opt): Cs {
  var mode := Get(s, U("mode"));
  var s6 := if mode == Some(JStr(U("subscription"))) then CN("MPP-", "S06", PF(Truthy(Get(s, U("cadence")))), Note(U("subscription requires cadence (="), Get(s, U("cadence"))))
            else if mode == Some(JStr(U("session"))) then C1("MPP-", "S06", PW(!Nullish(Get(s, U("expires_at")))), U("session channel expires_at present"))
            else C1("MPP-", "S06", PASS(), U("charge: no cadence/expiry required"));
  var s6b := if s6.Cs? && mode == Some(JStr(U("subscription"))) then Cs([Check(s6.cs[0].code, s6.cs[0].status, s6.cs[0].note + U(")"))]) else s6;
  var ma := Get(s, U("max_amount"));
  Seq([C1("MPP-", "S00", PASS(), U("mpp_session present")),
    CN("MPP-", "S01", PF(InStrs(mode, [U("charge"), U("session"), U("subscription")])), Note(U("mode="), mode)),
    C1("MPP-", "S02", PW(Truthy(Get(s, U("session_id")))), U("session_id present")),
    C1("MPP-", "S03", PF(IsNum(ma) && ma.v.r > 0.0), U("max_amount>0 (pre-authorized spend cap)")),
    C1("MPP-", "S04", PF(Truthy(Get(s, U("currency")))), U("currency present")),
    C1("MPP-", "S05", PF(Truthy(Or(Get(s, U("payee")), Get(s, U("resource"))))), U("payee or resource present")),
    s6b,
    C1("MPP-", "S07", PW(Truthy(Or(Or(Get(s, U("access_key")), Get(s, U("signature"))), Some(JStr([]))))), U("access_key/signature present (signed pre-authorization)"))])
}

// ---- the cross-protocol checks ----
function XPM(trio: Opt, s: Opt): Cs {
  var intent := if !Truthy(trio) then trio else Get(trio, U("intent"));
  if !Truthy(intent) || !Truthy(s) then Cs([])
  else
    var sm := Get(s, U("max_amount")); var im := Get(Get(intent, U("scope")), U("max_amount"));
    var m1 := (if IsNum(sm) && IsNum(im) then
                var a := Str(sm); var b := Str(im);
                if a.SNo? || b.SNo? then Unsup(U("text")) else C1("XP-M", "01", PW(sm.v.r <= im.v.r), U("mpp cap=") + a.t + U(" within intent max=") + b.t)
              else Cs([]));
    var sc := Get(s, U("currency")); var ic := Get(Get(intent, U("scope")), U("currency"));
    var m2 := if Truthy(sc) && Truthy(ic) then UpEq(sc, ic, "XP-M", "02", "mpp currency matches intent.scope.currency") else Cs([]);
    Cat(m1, m2)
}
function XPb(trio: Opt, x4: Opt): Cs requires Truthy(trio) && Truthy(Get(trio, U("payment"))) {
  var pay := Get(trio, U("payment")); var pa := Get(pay, U("amount"));
  if !Truthy(x4) then Cs([]) else
    var pf := PFOf(Get(x4, U("maxAmountRequired")));
    if pf.PFNo? then Unsup(U("number"))
    else if !IsNum(pa) || pf.p.PNaN? then Cs([])
    else
      var s1 := Str(pa);
      if s1.SNo? then Unsup(U("text"))
      else if pf.p.PInf? then C1("XP-A", "03", WARN(), U("ap2=") + s1.t + U(" x402=") + (if pf.p.neg then U("-Infinity") else U("Infinity")))
      else
        var p := pf.p;
        var v := (if p.neg then -1.0 else 1.0) * DecVal(p.digs, p.e);
        var t := DecText(p.neg, p.digs, p.e);
        if t.SNo? then Unsup(U("number")) else C1("XP-A", "03", PW(AbsR(pa.v.r - v) < T01), U("ap2=") + s1.t + U(" x402=") + t.t)
}
function XP(trio: Opt, acp: Opt, x4: Opt): Cs {
  if !Truthy(trio) then Cs([]) else
  var pay := Get(trio, U("payment"));
  if !Truthy(pay) then Cs([]) else
  var pa := Get(pay, U("amount"));
  var a := (if !Truthy(acp) then Cs([]) else
    var acpAmt := Coalesce(Get(acp, U("amount")), Get(acp, U("amount_charged")));
    var a1 := (if IsNum(pa) && IsNum(acpAmt) then
                var s1 := Str(pa); var s2 := Str(acpAmt);
                if s1.SNo? || s2.SNo? then Unsup(U("text")) else C1("XP-A", "01", PW(AbsR(pa.v.r - acpAmt.v.r) < T005), U("ap2=") + s1.t + U(" acp=") + s2.t)
              else Cs([]));
    Cat(a1, C1("XP-A", "02", PW(StrictEq(Get(pay, U("merchant_id")), Get(acp, U("merchant_id")))), U("merchant_id cross-match"))));
  var b := XPb(trio, x4);
  Cat(a, b)
}

// ---- the whole result ----
function Parts(trio: Opt, acp: Opt, tap: Opt, x4: Opt, mpp: Opt): seq<Cs> {
  [AP2(trio), if Truthy(acp) then ACP(acp) else Cs([]), if Truthy(tap) then TAP(tap) else Cs([]),
   if Truthy(x4) then X402(x4) else Cs([]), if Truthy(mpp) then MPP(mpp) else Cs([]), XP(trio, acp, x4), if Truthy(mpp) then XPM(trio, mpp) else Cs([])]
}
datatype Out = Res(overall: seq<int>, nPass: int, nFail: int, nWarn: int, checks: seq<Check>, protocols: seq<seq<int>>) | Unsupported(why: seq<int>) | Thrown
function Count(cs: seq<Check>, st: seq<int>): int decreases |cs| { if |cs| == 0 then 0 else Count(cs[..|cs| - 1], st) + (if cs[|cs| - 1].status == st then 1 else 0) }
// safeJson(v): a text would be parsed with JSON.parse (the model does not do that); "" parses to nothing.
datatype SJ = SJOk(v: Opt) | SJText
function SafeJson(v: Opt): SJ { if v.Some? && v.v.JStr? then (if |v.v.s| == 0 then SJOk(Some(JNull)) else SJText) else SJOk(Or(v, Some(JNull))) }
opaque function Compute(pp: Opt): Out { Compute0(pp) }
function Compute0(pp: Opt): Out {
  if Nullish(pp) then Thrown
  else
    var t0 := SafeJson(Get(pp, U("ap2_mandate_trio")));
    var a0 := if Truthy(Get(pp, U("acp_payload"))) then SafeJson(Get(pp, U("acp_payload"))) else SJOk(Some(JNull));
    var h0 := if Truthy(Get(pp, U("tap_headers"))) then SafeJson(Get(pp, U("tap_headers"))) else SJOk(Some(JNull));
    var x0 := if Truthy(Get(pp, U("x402_payload"))) then SafeJson(Get(pp, U("x402_payload"))) else SJOk(Some(JNull));
    var m0 := if Truthy(Get(pp, U("mpp_session"))) then SafeJson(Get(pp, U("mpp_session"))) else SJOk(Some(JNull));
    if t0.SJText? || a0.SJText? || h0.SJText? || x0.SJText? || m0.SJText? then Unsupported(U("json"))
    else
      var trio := t0.v; var acp := a0.v; var tap := h0.v; var x4 := x0.v; var mpp := m0.v;
      var all := Seq(Parts(trio, acp, tap, x4, mpp));
      if all.Unsup? then Unsupported(all.why)
      else if all.Throws? then Thrown
      else
        var cs := all.cs;
        var nf := Count(cs, U("fail")); var nw := Count(cs, U("warn")); var np := Count(cs, U("pass"));
        Res(if nf > 0 then U("fail") else if nw > 0 then U("warn") else U("pass"), np, nf, nw, cs,
            [U("AP2")] + (if Truthy(acp) then [U("ACP")] else []) + (if Truthy(tap) then [U("TAP")] else []) + (if Truthy(x4) then [U("x402")] else []) + (if Truthy(mpp) then [U("MPP")] else []))
}

lemma HA(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> o.nPass + o.nFail + o.nWarn == |o.checks| && forall k :: 0 <= k < |o.checks| ==> o.checks[k].status == U("pass") || o.checks[k].status == U("fail") || o.checks[k].status == U("warn")
  ensures var o := Compute(pp); o.Res? ==> o.nFail == SCount(o.checks, U("fail")) && o.nWarn == SCount(o.checks, U("warn")) && o.nPass == SCount(o.checks, U("pass"))
  ensures var o := Compute(pp); o.Res? ==> (o.overall == U("fail") <==> o.nFail > 0) && (o.overall == U("warn") <==> o.nFail == 0 && o.nWarn > 0) && (o.overall == U("pass") <==> o.nFail == 0 && o.nWarn == 0)
{
  reveal SLook(), SGet(), STruthy(), SCount(), SHas(), SProtos(), SFamily(), SAcpKnown(), SHex64();
  ResIs(pp); GroupA(pp);
}

lemma HB(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> o.protocols == SProtos(pp)
  ensures var o := Compute(pp); o.Res? ==> 1 <= |o.protocols| <= 5 && o.protocols[0] == U("AP2") && (|o.protocols| == 1 <==> !STruthy(SGet(pp, U("acp_payload"))) && !STruthy(SGet(pp, U("tap_headers"))) && !STruthy(SGet(pp, U("x402_payload"))) && !STruthy(SGet(pp, U("mpp_session"))))
{
  reveal SLook(), SGet(), STruthy(), SCount(), SHas(), SProtos(), SFamily(), SAcpKnown(), SHex64();
  ResIs(pp); GroupB(pp);
}

lemma HC(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> |o.checks| >= 1 && o.checks[0].code == U("AP2-I00") && (o.checks[0].status == U("pass") <==> STruthy(SGet(pp, U("ap2_mandate_trio"))) && STruthy(SGet(SGet(pp, U("ap2_mandate_trio")), U("intent"))))
  ensures var o := Compute(pp); o.Res? ==> !STruthy(SGet(pp, U("ap2_mandate_trio"))) ==> |o.checks| >= 1 && o.checks[0] == Check(U("AP2-I00"), U("fail"), U("ap2_mandate_trio is null/missing"))
  ensures var o := Compute(pp); o.Res? ==> forall k :: 0 <= k < |o.checks| ==> |o.checks[k].note| > 0 && SFamily(o.checks[k].code)
  ensures var o := Compute(pp); o.Res? ==> SHas(o.checks, U("AP2-P00")) ==> STruthy(SGet(pp, U("ap2_mandate_trio"))) && STruthy(SGet(SGet(pp, U("ap2_mandate_trio")), U("intent")))
{
  reveal SLook(), SGet(), STruthy(), SCount(), SHas(), SProtos(), SFamily(), SAcpKnown(), SHex64();
  ResIs(pp); GroupC(pp);
}

lemma HD(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> (SHas(o.checks, U("ACP-R00")) <==> STruthy(SGet(pp, U("acp_payload"))))
  ensures var o := Compute(pp); o.Res? ==> (SHas(o.checks, U("TAP-S01")) <==> STruthy(SGet(pp, U("tap_headers"))))
  ensures var o := Compute(pp); o.Res? ==> (SHas(o.checks, U("X402-F01")) <==> STruthy(SGet(pp, U("x402_payload"))))
  ensures var o := Compute(pp); o.Res? ==> (SHas(o.checks, U("MPP-S00")) <==> STruthy(SGet(pp, U("mpp_session"))))
{
  reveal SLook(), SGet(), STruthy(), SCount(), SHas(), SProtos(), SFamily(), SAcpKnown(), SHex64();
  ResIs(pp); GroupD(pp);
}

lemma HE(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> (SHas(o.checks, U("XP-M01")) || SHas(o.checks, U("XP-M02"))) ==> STruthy(SGet(pp, U("mpp_session"))) && STruthy(SGet(pp, U("ap2_mandate_trio")))
  ensures var o := Compute(pp); o.Res? ==> (SHas(o.checks, U("XP-A03")) ==> STruthy(SGet(pp, U("x402_payload"))) && STruthy(SGet(pp, U("ap2_mandate_trio")))) && ((SHas(o.checks, U("XP-A01")) || SHas(o.checks, U("XP-A02"))) ==> STruthy(SGet(pp, U("acp_payload"))) && STruthy(SGet(pp, U("ap2_mandate_trio"))))
  ensures var o := Compute(pp); o.Res? ==> forall k :: 0 <= k < |o.checks| && |o.checks[k].code| >= 4 && o.checks[k].code[..4] == U("TAP-") ==> STruthy(SGet(pp, U("tap_headers")))
{
  reveal SLook(), SGet(), STruthy(), SCount(), SHas(), SProtos(), SFamily(), SAcpKnown(), SHex64();
  ResIs(pp); GroupE(pp); GroupD(pp);
}

lemma HF(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> STruthy(SGet(pp, U("acp_payload"))) ==> exists k :: 0 <= k < |o.checks| && o.checks[k].code == U("ACP-R00") && (o.checks[k].status == U("pass") <==> SAcpKnown(SGet(pp, U("acp_payload"))))
{
  reveal SLook(), SGet(), STruthy(), SCount(), SHas(), SProtos(), SFamily(), SAcpKnown(), SHex64();
  ResIs(pp); GroupF(pp);
}

lemma HG(pp: Opt)
  ensures var o := Compute(pp); o.Res? ==> STruthy(SGet(pp, U("ap2_mandate_trio"))) && STruthy(SGet(SGet(pp, U("ap2_mandate_trio")), U("intent"))) && STruthy(SGet(SGet(pp, U("ap2_mandate_trio")), U("cart"))) ==> exists k :: 0 <= k < |o.checks| && o.checks[k].code == U("AP2-C04") && (o.checks[k].status == U("pass") <==> SGet(SGet(SGet(pp, U("ap2_mandate_trio")), U("cart")), U("items")).Some? && SGet(SGet(SGet(pp, U("ap2_mandate_trio")), U("cart")), U("items")).v.JArr? && |SGet(SGet(SGet(pp, U("ap2_mandate_trio")), U("cart")), U("items")).v.a| > 0)
  ensures var o := Compute(pp); o.Res? ==> STruthy(SGet(pp, U("ap2_mandate_trio"))) && STruthy(SGet(SGet(pp, U("ap2_mandate_trio")), U("intent"))) && STruthy(SGet(SGet(pp, U("ap2_mandate_trio")), U("cart"))) && SGet(SGet(SGet(pp, U("ap2_mandate_trio")), U("cart")), U("parent_hash")).Some? && SGet(SGet(SGet(pp, U("ap2_mandate_trio")), U("cart")), U("parent_hash")).v.JStr? ==> exists k :: 0 <= k < |o.checks| && o.checks[k].code == U("AP2-C03") && (o.checks[k].status == U("pass") <==> SHex64(SGet(SGet(SGet(pp, U("ap2_mandate_trio")), U("cart")), U("parent_hash")).v.s))
{
  reveal SLook(), SGet(), STruthy(), SCount(), SHas(), SProtos(), SFamily(), SAcpKnown(), SHex64();
  ResIs(pp); GroupG(pp);
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.Res? ==> o.nPass + o.nFail + o.nWarn == |o.checks| && forall k :: 0 <= k < |o.checks| ==> o.checks[k].status == U("pass") || o.checks[k].status == U("fail") || o.checks[k].status == U("warn")
  ensures o.Res? ==> o.nFail == SCount(o.checks, U("fail")) && o.nWarn == SCount(o.checks, U("warn")) && o.nPass == SCount(o.checks, U("pass"))
  ensures o.Res? ==> (o.overall == U("fail") <==> o.nFail > 0) && (o.overall == U("warn") <==> o.nFail == 0 && o.nWarn > 0) && (o.overall == U("pass") <==> o.nFail == 0 && o.nWarn == 0)
  ensures (o.Unsupported? <==> SText(pp) || SUAP2(SPay(pp, U("ap2_mandate_trio"))) || SUACP(SPay(pp, U("acp_payload"))) || SUTAP(SPay(pp, U("tap_headers"))) || SUX402(SPay(pp, U("x402_payload"))) || SUMPP(SPay(pp, U("mpp_session"))) || SUXP(SPay(pp, U("ap2_mandate_trio")), SPay(pp, U("acp_payload")), SPay(pp, U("x402_payload"))) || SUXPM(SPay(pp, U("ap2_mandate_trio")), SPay(pp, U("mpp_session")))) && (o.Unsupported? ==> |o.why| > 0)
  ensures o.Res? ==> o.protocols == SProtos(pp)
  ensures o.Res? ==> 1 <= |o.protocols| <= 5 && o.protocols[0] == U("AP2") && (|o.protocols| == 1 <==> !STruthy(SGet(pp, U("acp_payload"))) && !STruthy(SGet(pp, U("tap_headers"))) && !STruthy(SGet(pp, U("x402_payload"))) && !STruthy(SGet(pp, U("mpp_session"))))
  ensures o.Res? ==> |o.checks| >= 1 && o.checks[0].code == U("AP2-I00") && (o.checks[0].status == U("pass") <==> STruthy(SGet(pp, U("ap2_mandate_trio"))) && STruthy(SGet(SGet(pp, U("ap2_mandate_trio")), U("intent"))))
  ensures o.Res? ==> !STruthy(SGet(pp, U("ap2_mandate_trio"))) ==> |o.checks| >= 1 && o.checks[0] == Check(U("AP2-I00"), U("fail"), U("ap2_mandate_trio is null/missing"))
  ensures o.Res? ==> forall k :: 0 <= k < |o.checks| ==> |o.checks[k].note| > 0 && SFamily(o.checks[k].code)
  ensures o.Res? ==> SHas(o.checks, U("AP2-P00")) ==> STruthy(SGet(pp, U("ap2_mandate_trio"))) && STruthy(SGet(SGet(pp, U("ap2_mandate_trio")), U("intent")))
  ensures o.Res? ==> (SHas(o.checks, U("ACP-R00")) <==> STruthy(SGet(pp, U("acp_payload"))))
  ensures o.Res? ==> (SHas(o.checks, U("TAP-S01")) <==> STruthy(SGet(pp, U("tap_headers"))))
  ensures o.Res? ==> (SHas(o.checks, U("X402-F01")) <==> STruthy(SGet(pp, U("x402_payload"))))
  ensures o.Res? ==> (SHas(o.checks, U("MPP-S00")) <==> STruthy(SGet(pp, U("mpp_session"))))
  ensures o.Res? ==> (SHas(o.checks, U("XP-M01")) || SHas(o.checks, U("XP-M02"))) ==> STruthy(SGet(pp, U("mpp_session"))) && STruthy(SGet(pp, U("ap2_mandate_trio")))
  ensures o.Res? ==> (SHas(o.checks, U("XP-A03")) ==> STruthy(SGet(pp, U("x402_payload"))) && STruthy(SGet(pp, U("ap2_mandate_trio")))) && ((SHas(o.checks, U("XP-A01")) || SHas(o.checks, U("XP-A02"))) ==> STruthy(SGet(pp, U("acp_payload"))) && STruthy(SGet(pp, U("ap2_mandate_trio"))))
  ensures o.Res? ==> forall k :: 0 <= k < |o.checks| && |o.checks[k].code| >= 4 && o.checks[k].code[..4] == U("TAP-") ==> STruthy(SGet(pp, U("tap_headers")))
  ensures o.Res? ==> STruthy(SGet(pp, U("acp_payload"))) ==> exists k :: 0 <= k < |o.checks| && o.checks[k].code == U("ACP-R00") && (o.checks[k].status == U("pass") <==> SAcpKnown(SGet(pp, U("acp_payload"))))
  ensures o.Res? ==> STruthy(SGet(pp, U("ap2_mandate_trio"))) && STruthy(SGet(SGet(pp, U("ap2_mandate_trio")), U("intent"))) && STruthy(SGet(SGet(pp, U("ap2_mandate_trio")), U("cart"))) ==> exists k :: 0 <= k < |o.checks| && o.checks[k].code == U("AP2-C04") && (o.checks[k].status == U("pass") <==> SGet(SGet(SGet(pp, U("ap2_mandate_trio")), U("cart")), U("items")).Some? && SGet(SGet(SGet(pp, U("ap2_mandate_trio")), U("cart")), U("items")).v.JArr? && |SGet(SGet(SGet(pp, U("ap2_mandate_trio")), U("cart")), U("items")).v.a| > 0)
  ensures o.Res? ==> STruthy(SGet(pp, U("ap2_mandate_trio"))) && STruthy(SGet(SGet(pp, U("ap2_mandate_trio")), U("intent"))) && STruthy(SGet(SGet(pp, U("ap2_mandate_trio")), U("cart"))) && SGet(SGet(SGet(pp, U("ap2_mandate_trio")), U("cart")), U("parent_hash")).Some? && SGet(SGet(SGet(pp, U("ap2_mandate_trio")), U("cart")), U("parent_hash")).v.JStr? ==> exists k :: 0 <= k < |o.checks| && o.checks[k].code == U("AP2-C03") && (o.checks[k].status == U("pass") <==> SHex64(SGet(SGet(SGet(pp, U("ap2_mandate_trio")), U("cart")), U("parent_hash")).v.s))
  ensures o.Res? <==> !o.Unsupported? && !(pp.None? || pp.v == JNull) && !STAP2(SPay(pp, U("ap2_mandate_trio"))) && !STACP(SPay(pp, U("acp_payload"))) && !STTAP(SPay(pp, U("tap_headers"))) && !STXPM(SPay(pp, U("ap2_mandate_trio")), SPay(pp, U("mpp_session")))
{
  HA(pp);
  KTop(pp);
  HB(pp);
  HC(pp);
  HD(pp);
  HE(pp);
  HF(pp);
  HG(pp);
  o := Compute(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert o.Res? ==> o.nPass + o.nFail + o.nWarn == |o.checks| && forall k :: 0 <= k < |o.checks| ==> o.checks[k].status == U("pass") || o.checks[k].status == U("fail") || o.checks[k].status == U("warn");
  assert o.Res? ==> o.nFail == SCount(o.checks, U("fail")) && o.nWarn == SCount(o.checks, U("warn")) && o.nPass == SCount(o.checks, U("pass"));
  assert o.Res? ==> (o.overall == U("fail") <==> o.nFail > 0) && (o.overall == U("warn") <==> o.nFail == 0 && o.nWarn > 0) && (o.overall == U("pass") <==> o.nFail == 0 && o.nWarn == 0);
  assert (o.Unsupported? <==> SText(pp) || SUAP2(SPay(pp, U("ap2_mandate_trio"))) || SUACP(SPay(pp, U("acp_payload"))) || SUTAP(SPay(pp, U("tap_headers"))) || SUX402(SPay(pp, U("x402_payload"))) || SUMPP(SPay(pp, U("mpp_session"))) || SUXP(SPay(pp, U("ap2_mandate_trio")), SPay(pp, U("acp_payload")), SPay(pp, U("x402_payload"))) || SUXPM(SPay(pp, U("ap2_mandate_trio")), SPay(pp, U("mpp_session")))) && (o.Unsupported? ==> |o.why| > 0);
  assert o.Res? ==> o.protocols == SProtos(pp);
  assert o.Res? ==> 1 <= |o.protocols| <= 5 && o.protocols[0] == U("AP2") && (|o.protocols| == 1 <==> !STruthy(SGet(pp, U("acp_payload"))) && !STruthy(SGet(pp, U("tap_headers"))) && !STruthy(SGet(pp, U("x402_payload"))) && !STruthy(SGet(pp, U("mpp_session"))));
  assert o.Res? ==> |o.checks| >= 1 && o.checks[0].code == U("AP2-I00") && (o.checks[0].status == U("pass") <==> STruthy(SGet(pp, U("ap2_mandate_trio"))) && STruthy(SGet(SGet(pp, U("ap2_mandate_trio")), U("intent"))));
  assert o.Res? ==> !STruthy(SGet(pp, U("ap2_mandate_trio"))) ==> |o.checks| >= 1 && o.checks[0] == Check(U("AP2-I00"), U("fail"), U("ap2_mandate_trio is null/missing"));
  assert o.Res? ==> forall k :: 0 <= k < |o.checks| ==> |o.checks[k].note| > 0 && SFamily(o.checks[k].code);
  assert o.Res? ==> SHas(o.checks, U("AP2-P00")) ==> STruthy(SGet(pp, U("ap2_mandate_trio"))) && STruthy(SGet(SGet(pp, U("ap2_mandate_trio")), U("intent")));
  assert o.Res? ==> (SHas(o.checks, U("ACP-R00")) <==> STruthy(SGet(pp, U("acp_payload"))));
  assert o.Res? ==> (SHas(o.checks, U("TAP-S01")) <==> STruthy(SGet(pp, U("tap_headers"))));
  assert o.Res? ==> (SHas(o.checks, U("X402-F01")) <==> STruthy(SGet(pp, U("x402_payload"))));
  assert o.Res? ==> (SHas(o.checks, U("MPP-S00")) <==> STruthy(SGet(pp, U("mpp_session"))));
  assert o.Res? ==> (SHas(o.checks, U("XP-M01")) || SHas(o.checks, U("XP-M02"))) ==> STruthy(SGet(pp, U("mpp_session"))) && STruthy(SGet(pp, U("ap2_mandate_trio")));
  assert o.Res? ==> (SHas(o.checks, U("XP-A03")) ==> STruthy(SGet(pp, U("x402_payload"))) && STruthy(SGet(pp, U("ap2_mandate_trio")))) && ((SHas(o.checks, U("XP-A01")) || SHas(o.checks, U("XP-A02"))) ==> STruthy(SGet(pp, U("acp_payload"))) && STruthy(SGet(pp, U("ap2_mandate_trio"))));
  assert o.Res? ==> forall k :: 0 <= k < |o.checks| && |o.checks[k].code| >= 4 && o.checks[k].code[..4] == U("TAP-") ==> STruthy(SGet(pp, U("tap_headers")));
  assert o.Res? ==> STruthy(SGet(pp, U("acp_payload"))) ==> exists k :: 0 <= k < |o.checks| && o.checks[k].code == U("ACP-R00") && (o.checks[k].status == U("pass") <==> SAcpKnown(SGet(pp, U("acp_payload"))));
  assert o.Res? ==> STruthy(SGet(pp, U("ap2_mandate_trio"))) && STruthy(SGet(SGet(pp, U("ap2_mandate_trio")), U("intent"))) && STruthy(SGet(SGet(pp, U("ap2_mandate_trio")), U("cart"))) ==> exists k :: 0 <= k < |o.checks| && o.checks[k].code == U("AP2-C04") && (o.checks[k].status == U("pass") <==> SGet(SGet(SGet(pp, U("ap2_mandate_trio")), U("cart")), U("items")).Some? && SGet(SGet(SGet(pp, U("ap2_mandate_trio")), U("cart")), U("items")).v.JArr? && |SGet(SGet(SGet(pp, U("ap2_mandate_trio")), U("cart")), U("items")).v.a| > 0);
  assert o.Res? ==> STruthy(SGet(pp, U("ap2_mandate_trio"))) && STruthy(SGet(SGet(pp, U("ap2_mandate_trio")), U("intent"))) && STruthy(SGet(SGet(pp, U("ap2_mandate_trio")), U("cart"))) && SGet(SGet(SGet(pp, U("ap2_mandate_trio")), U("cart")), U("parent_hash")).Some? && SGet(SGet(SGet(pp, U("ap2_mandate_trio")), U("cart")), U("parent_hash")).v.JStr? ==> exists k :: 0 <= k < |o.checks| && o.checks[k].code == U("AP2-C03") && (o.checks[k].status == U("pass") <==> SHex64(SGet(SGet(SGet(pp, U("ap2_mandate_trio")), U("cart")), U("parent_hash")).v.s));
  assert o.Res? <==> !o.Unsupported? && !(pp.None? || pp.v == JNull) && !STAP2(SPay(pp, U("ap2_mandate_trio"))) && !STACP(SPay(pp, U("acp_payload"))) && !STTAP(SPay(pp, U("tap_headers"))) && !STXPM(SPay(pp, U("ap2_mandate_trio")), SPay(pp, U("mpp_session")));
}

// ---- Specification helpers (separate from the model's functions) ----
opaque function SLook(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| { if |ps| == 0 then None else if ps[|ps| - 1].0 == key && SLook(ps[..|ps| - 1], key).None? then Some(ps[|ps| - 1].1) else SLook(ps[..|ps| - 1], key) }
opaque function SGet(pp: Opt, key: seq<int>): Opt { if pp.Some? && pp.v.JObj? then SLook(pp.v.o, key) else None }
// JavaScript truthiness of a JSON value (absent, null, false, 0 and the empty text are falsy).
opaque predicate STruthy(x: Opt) { x.Some? && x.v != JNull && x.v != JBool(false) && x.v != JNum(0.0) && x.v != JStr([]) }
opaque function SCount(cs: seq<Check>, st: seq<int>): int decreases |cs| { if |cs| == 0 then 0 else SCount(cs[..|cs| - 1], st) + (if cs[|cs| - 1].status == st then 1 else 0) }
opaque predicate SHas(cs: seq<Check>, code: seq<int>) { exists k :: 0 <= k < |cs| && cs[k].code == code }
// The protocols that the input supplies, in the kernel's order.
opaque function SProtos(pp: Opt): seq<seq<int>> {
  [U("AP2")] + (if STruthy(SGet(pp, U("acp_payload"))) then [U("ACP")] else []) + (if STruthy(SGet(pp, U("tap_headers"))) then [U("TAP")] else [])
  + (if STruthy(SGet(pp, U("x402_payload"))) then [U("x402")] else []) + (if STruthy(SGet(pp, U("mpp_session"))) then [U("MPP")] else [])
}
// A check code starts with one of the protocol families.
opaque predicate SFamily(c: seq<int>) {
  |c| >= 4 && (c[..4] == U("AP2-") || c[..4] == U("ACP-") || c[..4] == U("TAP-") || c[..4] == U("X402") || c[..4] == U("MPP-") || c[..4] == U("XP-A") || c[..4] == U("XP-M"))
}
// The ACP message type is known: given as CheckoutRequest or CheckoutResponse, or, when not given, implied by a request or response field.
opaque predicate SAcpKnown(a: Opt) {
  var mt := SGet(a, U("message_type"));
  if STruthy(mt) then mt == Some(JStr(U("CheckoutRequest"))) || mt == Some(JStr(U("CheckoutResponse")))
  else STruthy(SGet(a, U("agent_id"))) || STruthy(SGet(a, U("idempotency_key"))) || STruthy(SGet(a, U("checkout_id"))) || STruthy(SGet(a, U("shared_payment_token")))
}
// 64 lowercase hex digits.
opaque predicate SHex64(t: seq<int>) { |t| == 64 && forall k :: 0 <= k < 64 ==> (48 <= t[k] <= 57 || 97 <= t[k] <= 102) }
// When the model stops. These read the input with the helpers above; the text conversions they name are the
// model's readers for String(v) (Str), JavaScript's <= (LeCoerce), parseFloat (PFOf, ParseFloat), the created=/expires=
// digit patterns (DigitsAt) and the text of a parseFloat value (DecText), which the witness lemmas test.
predicate SNonAscii(x: Opt) { x.Some? && x.v.JStr? && exists i :: 0 <= i < |x.v.s| && !(0 <= x.v.s[i] < 128) }
predicate SNonText(x: Opt) { x.Some? && x.v != JNull && !x.v.JStr? }
predicate SIsText(x: Opt) { x.Some? && x.v.JStr? && |x.v.s| > 0 }
predicate SSafe(r: real) { r == r.Floor as real && -9007199254740991 <= r.Floor <= 9007199254740991 }
predicate SNum(x: Opt) { x.Some? && x.v.JNum? }
predicate SStr(x: Opt) { x.Some? && x.v.JStr? }
// A payload given as JSON text (which the kernel would JSON.parse).
opaque predicate SText(pp: Opt) {
  SIsText(SGet(pp, U("ap2_mandate_trio"))) || SIsText(SGet(pp, U("acp_payload"))) || SIsText(SGet(pp, U("tap_headers"))) || SIsText(SGet(pp, U("x402_payload"))) || SIsText(SGet(pp, U("mpp_session")))
}
// A payload as the checks read it, when none is given as text: the value if truthy, else null.
opaque function SPay(pp: Opt, k: seq<int>): Opt { if STruthy(SGet(pp, k)) then SGet(pp, k) else Some(JNull) }
opaque predicate SUAP2(t: Opt) {
  var i := SGet(t, U("intent")); var c := SGet(t, U("cart")); var p := SGet(t, U("payment")); var sc := SGet(i, U("scope"));
  STruthy(t) && STruthy(i) && (Str(SGet(i, U("mandate_type"))).SNo? || (STruthy(c) && Str(SGet(c, U("mandate_type"))).SNo?)
    || (STruthy(p) && (Str(SGet(p, U("mandate_type"))).SNo? || SNonAscii(SGet(sc, U("currency"))) || SNonAscii(SGet(p, U("currency"))) || LeCoerce(SGet(p, U("amount")), SGet(sc, U("max_amount"))).Nothing?)))
}
opaque predicate STAP2(t: Opt) {
  var i := SGet(t, U("intent")); var p := SGet(t, U("payment")); var sc := SGet(i, U("scope"));
  STruthy(t) && STruthy(i) && STruthy(p) && (SNonText(SGet(sc, U("currency"))) || SNonText(SGet(p, U("currency"))))
}
// The ACP message is read as a CheckoutRequest, or as a CheckoutResponse.
opaque predicate SReq(a: Opt) {
  var mt := SGet(a, U("message_type"));
  (STruthy(mt) && mt == Some(JStr(U("CheckoutRequest")))) || (!STruthy(mt) && (STruthy(SGet(a, U("agent_id"))) || STruthy(SGet(a, U("idempotency_key")))))
}
opaque predicate SResp(a: Opt) {
  var mt := SGet(a, U("message_type"));
  (STruthy(mt) && mt == Some(JStr(U("CheckoutResponse")))) || (!STruthy(mt) && !STruthy(SGet(a, U("agent_id"))) && !STruthy(SGet(a, U("idempotency_key"))) && (STruthy(SGet(a, U("checkout_id"))) || STruthy(SGet(a, U("shared_payment_token")))))
}
opaque predicate SUACP(a: Opt) {
  var mt := SGet(a, U("message_type")); var spt := SGet(a, U("shared_payment_token"));
  var ex := SGet(spt, U("expires_at")); var isd := SGet(spt, U("issued_at"));
  STruthy(a) && ((STruthy(mt) && Str(mt).SNo?) || (SResp(a) && STruthy(spt) && (Str(SGet(spt, U("scope"))).SNo? || (SNum(ex) && SNum(isd) && !(SSafe(ex.v.r) && SSafe(isd.v.r) && SSafe(ex.v.r - isd.v.r))))))
}
opaque predicate STACP(a: Opt) { STruthy(a) && SReq(a) && STruthy(SGet(a, U("signature"))) && !SStr(SGet(a, U("signature"))) }
// The first truthy of two header spellings, else the empty text.
function SOr2(x: Opt, y: Opt): Opt { if STruthy(x) then x else if STruthy(y) then y else Some(JStr([])) }
opaque predicate STTAP(h: Opt) {
  STruthy(h) && (!SStr(SOr2(SGet(h, U("Signature-Input")), SGet(h, U("signature-input")))) || !SStr(SOr2(SGet(h, U("Signature")), SGet(h, U("signature")))))
}
opaque predicate SUTAP(h: Opt) {
  var si := SOr2(SGet(h, U("Signature-Input")), SGet(h, U("signature-input"))); var sb := SOr2(SGet(h, U("Signature")), SGet(h, U("signature")));
  STruthy(h) && SStr(si) && SStr(sb) && DigitsAt(si.v.s, U("expires="), 0).Just? && DigitsAt(si.v.s, U("created="), 0).Just? && (|DigitsAt(si.v.s, U("expires="), 0).x| > 15 || |DigitsAt(si.v.s, U("created="), 0).x| > 15)
}
opaque predicate SUX402(x: Opt) { STruthy(x) && (Str(SGet(x, U("scheme"))).SNo? || PFOf(SGet(x, U("maxAmountRequired"))).PFNo?) }
opaque predicate SUMPP(m: Opt) { STruthy(m) && (Str(SGet(m, U("mode"))).SNo? || (SGet(m, U("mode")) == Some(JStr(U("subscription"))) && Str(SGet(m, U("cadence"))).SNo?)) }
opaque predicate SUXP(t: Opt, a: Opt, x: Opt) {
  var p := SGet(t, U("payment")); var pa := SGet(p, U("amount"));
  var aa := if SGet(a, U("amount")).None? || SGet(a, U("amount")) == Some(JNull) then SGet(a, U("amount_charged")) else SGet(a, U("amount"));
  var pf := PFOf(SGet(x, U("maxAmountRequired")));
  STruthy(t) && STruthy(p) && ((STruthy(a) && SNum(pa) && SNum(aa) && (Str(pa).SNo? || Str(aa).SNo?))
    || (STruthy(x) && (pf.PFNo? || (SNum(pa) && !pf.p.PNaN? && (Str(pa).SNo? || (pf.p.PDec? && DecText(pf.p.neg, pf.p.digs, pf.p.e).SNo?))))))
}
opaque predicate SUXPM(t: Opt, m: Opt) {
  var i := SGet(t, U("intent")); var sm := SGet(m, U("max_amount")); var im := SGet(SGet(i, U("scope")), U("max_amount"));
  var cm := SGet(m, U("currency")); var ci := SGet(SGet(i, U("scope")), U("currency"));
  STruthy(t) && STruthy(i) && STruthy(m) && ((SNum(sm) && SNum(im) && (Str(sm).SNo? || Str(im).SNo?)) || (STruthy(cm) && STruthy(ci) && (SNonAscii(cm) || SNonAscii(ci))))
}
opaque predicate STXPM(t: Opt, m: Opt) {
  var i := SGet(t, U("intent")); var cm := SGet(m, U("currency")); var ci := SGet(SGet(i, U("scope")), U("currency"));
  STruthy(t) && STruthy(i) && STruthy(m) && STruthy(cm) && STruthy(ci) && (SNonText(cm) || SNonText(ci))
}

// ---- Lemmas linking the specification helpers to the model ----
lemma ResIs(pp: Opt)
  ensures Compute(pp) == Compute0(pp)
{
  reveal Compute();
}
lemma LookSnoc(ps: seq<(seq<int>, J)>, x: (seq<int>, J), key: seq<int>)
  ensures LookupPairs(ps + [x], key) == if LookupPairs(ps, key).Some? then LookupPairs(ps, key) else if x.0 == key then Some(x.1) else None
  decreases |ps|
{
  if |ps| > 0 { assert (ps + [x])[1..] == ps[1..] + [x]; LookSnoc(ps[1..], x, key); }
}
lemma SLookEq(ps: seq<(seq<int>, J)>, key: seq<int>)
  ensures SLook(ps, key) == LookupPairs(ps, key)
  decreases |ps|
{
 reveal SLook(), SGet(), STruthy(), SCount(), SHas(), SProtos(), SFamily(), SAcpKnown(), SHex64(); 
  if |ps| > 0 { var q := ps[..|ps| - 1]; SLookEq(q, key); assert ps == q + [ps[|ps| - 1]]; LookSnoc(q, ps[|ps| - 1], key); }
}
lemma SGetEq(x: Opt, key: seq<int>)
  ensures SGet(x, key) == Get(x, key)
{
  reveal SLook(), SGet(), STruthy(), SCount(), SHas(), SProtos(), SFamily(), SAcpKnown(), SHex64();  if x.Some? && x.v.JObj? { SLookEq(x.v.o, key); }
}
lemma TruthyEq(x: Opt)
  ensures STruthy(x) <==> Truthy(x)
{
  reveal SLook(), SGet(), STruthy(), SCount(), SHas(), SProtos(), SFamily(), SAcpKnown(), SHex64();
}
lemma UCat(a: string, b: string)
  ensures U(a + b) == U(a) + U(b)
{
}

// ---- the checks of each protocol ----
ghost predicate StOk(s: seq<int>) { s == U("pass") || s == U("fail") || s == U("warn") }
ghost predicate Good(cs: seq<Check>, fam: seq<int>) { forall k :: 0 <= k < |cs| ==> |cs[k].code| >= 4 && cs[k].code[..4] == fam && |cs[k].note| > 0 && StOk(cs[k].status) }
ghost predicate GoodC(c: Cs, fam: seq<int>) { (c.Cs? ==> Good(c.cs, fam)) && (c.Unsup? ==> |c.why| > 0) }
lemma GoodCat(a: seq<Check>, b: seq<Check>, fam: seq<int>)
  requires Good(a, fam) && Good(b, fam)
  ensures Good(a + b, fam)
{
  
  forall k | 0 <= k < |a + b| ensures |(a + b)[k].code| >= 4 && (a + b)[k].code[..4] == fam && |(a + b)[k].note| > 0 && StOk((a + b)[k].status) { if k < |a| { assert (a + b)[k] == a[k]; } else { assert (a + b)[k] == b[k - |a|]; } }
}
lemma SeqAll(fam: seq<int>)
  ensures forall l {:trigger Seq(l)} :: (forall i :: 0 <= i < |l| ==> GoodC(l[i], fam)) ==> GoodC(Seq(l), fam)
{
  
  forall l | forall i :: 0 <= i < |l| ==> GoodC(l[i], fam) ensures GoodC(Seq(l), fam) { SeqGood(l, fam); }
}
lemma SeqGood(l: seq<Cs>, fam: seq<int>)
  requires forall i :: 0 <= i < |l| ==> GoodC(l[i], fam)
  ensures GoodC(Seq(l), fam) && (Seq(l).Cs? ==> forall i :: 0 <= i < |l| ==> l[i].Cs?)
  decreases |l|
{
  
  if |l| > 0 { SeqGood(l[1..], fam); if Seq(l).Cs? { GoodCat(l[0].cs, Seq(l[1..]).cs, fam); forall i | 0 <= i < |l| ensures l[i].Cs? { if i > 0 { assert l[i] == l[1..][i - 1]; } } } }
}
lemma SeqHead(l: seq<Cs>)
  requires |l| > 0 && Seq(l).Cs?
  ensures l[0].Cs? && Seq(l).cs == l[0].cs + Seq(l[1..]).cs
{
}
lemma C1Good(fam: string, rest: string, st: seq<int>, note: seq<int>)
  requires |fam| == 4 && StOk(st) && |note| > 0
  ensures GoodC(C1(fam, rest, st, note), U(fam))
{
  
  var c := U(fam) + U(rest); assert c[..4] == U(fam);
}
lemma CNGood(fam: string, rest: string, st: seq<int>, note: Option<seq<int>>)
  requires |fam| == 4 && StOk(st) && (note.Just? ==> |note.x| > 0)
  ensures GoodC(CN(fam, rest, st, note), U(fam))
{
  
  if note.Just? { C1Good(fam, rest, st, note.x); } else { assert |U("text")| == 4; }
}
lemma StFacts()
  ensures forall b :: StOk(PF(b)) && StOk(PW(b))
  ensures StOk(PASS()) && StOk(FAIL()) && StOk(WARN())
{
}
lemma NoteLen(pre: seq<int>, v: Opt)
  requires |pre| > 0
  ensures var n := Note(pre, v); n.Just? ==> |n.x| > 0
{
}
lemma UpEqGood(a: Opt, b: Opt, fam: string, rest: string, note: string)
  requires |fam| == 4 && |note| > 0
  ensures GoodC(UpEq(a, b, fam, rest, note), U(fam))
{
  
  StFacts(); var x := OptUpper(a); var y := OptUpper(b); assert |U("upper")| == 5;
  if !(x.UThrow? || y.UThrow? || x.UNo? || y.UNo?) { C1Good(fam, rest, PW((x.UUndef? && y.UUndef?) || (x.UStr? && y.UStr? && x.s == y.s)), U(note)); }
}

lemma GoodAll(fam: string)
  requires |fam| == 4
  ensures forall rest, st, note {:trigger C1(fam, rest, st, note)} :: StOk(st) && |note| > 0 ==> GoodC(C1(fam, rest, st, note), U(fam))
  ensures forall rest: string, st: seq<int>, note: Option<seq<int>> {:trigger CN(fam, rest, st, note)} :: StOk(st) && (note.Just? ==> |note.x| > 0) ==> GoodC(CN(fam, rest, st, note), U(fam))
  ensures forall a, b, rest, note {:trigger UpEq(a, b, fam, rest, note)} :: |note| > 0 ==> GoodC(UpEq(a, b, fam, rest, note), U(fam))
{
  
  forall rest, st, note | StOk(st) && |note| > 0 ensures GoodC(C1(fam, rest, st, note), U(fam)) { C1Good(fam, rest, st, note); }
  forall rest: string, st: seq<int>, note: Option<seq<int>> | StOk(st) && (note.Just? ==> |note.x| > 0) ensures GoodC(CN(fam, rest, st, note), U(fam)) { CNGood(fam, rest, st, note); }
  forall a, b, rest, note: string | |note| > 0 ensures GoodC(UpEq(a, b, fam, rest, note), U(fam)) { UpEqGood(a, b, fam, rest, note); }
}
lemma NotesAll()
  ensures forall pre, v {:trigger Note(pre, v)} :: |pre| > 0 ==> (Note(pre, v).Just? ==> |Note(pre, v).x| > 0)
{
}
lemma CatGood(a: Cs, b: Cs, fam: seq<int>)
  requires GoodC(a, fam) && GoodC(b, fam)
  ensures GoodC(Cat(a, b), fam)
{
  if a.Cs? && b.Cs? { GoodCat(a.cs, b.cs, fam); }
}
lemma AP2Good(trio: Opt)
  ensures GoodC(AP2(trio), U("AP2-"))
{
  
  GoodAll("AP2-"); SeqAll(U("AP2-")); NotesAll(); StFacts(); assert |U("compare")| == 7;
  if Truthy(trio) && Truthy(Get(trio, U("intent"))) {
    var intent := Get(trio, U("intent")); var cart := Get(trio, U("cart")); var payment := Get(trio, U("payment"));
    assert GoodC(AP2Head(intent), U("AP2-")); assert GoodC(AP2Cart(intent, cart), U("AP2-")); assert GoodC(AP2Pay(intent, cart, payment), U("AP2-"));
    CatGood(AP2Cart(intent, cart), AP2Pay(intent, cart, payment), U("AP2-")); CatGood(AP2Head(intent), Cat(AP2Cart(intent, cart), AP2Pay(intent, cart, payment)), U("AP2-"));
  }
}
lemma ACPGood(p: Opt)
  ensures GoodC(ACP(p), U("ACP-"))
{
  
  GoodAll("ACP-"); SeqAll(U("ACP-")); NotesAll(); StFacts(); assert |U("ttl")| == 3; assert |U("ttl=")| == 4;
}
lemma TAPGood(h: Opt)
  ensures GoodC(TAP(h), U("TAP-"))
{
  
  GoodAll("TAP-"); SeqAll(U("TAP-")); NotesAll(); StFacts(); assert |U("ttl")| == 3; assert |U("ttl=")| == 4 && |U("alg=")| == 4;
}
lemma X402Good(p: Opt)
  ensures GoodC(X402(p), U("X402"))
{
  
  GoodAll("X402"); SeqAll(U("X402")); NotesAll(); StFacts(); assert |U("number")| == 6;
}
lemma MPPGood(s: Opt)
  ensures GoodC(MPP(s), U("MPP-"))
{
  
  GoodAll("MPP-"); SeqAll(U("MPP-")); NotesAll(); StFacts();
  var mode := Get(s, U("mode"));
  var s6 := if mode == Some(JStr(U("subscription"))) then CN("MPP-", "S06", PF(Truthy(Get(s, U("cadence")))), Note(U("subscription requires cadence (="), Get(s, U("cadence"))))
            else if mode == Some(JStr(U("session"))) then C1("MPP-", "S06", PW(!Nullish(Get(s, U("expires_at")))), U("session channel expires_at present"))
            else C1("MPP-", "S06", PASS(), U("charge: no cadence/expiry required"));
  assert GoodC(s6, U("MPP-"));
  if s6.Cs? && mode == Some(JStr(U("subscription"))) { assert |s6.cs| == 1; }
}
lemma XPGood(trio: Opt, acp: Opt, x4: Opt)
  ensures GoodC(XP(trio, acp, x4), U("XP-A"))
{
  
  GoodAll("XP-A"); StFacts(); assert |U("number")| == 6 && |U("text")| == 4;
  var r := XP(trio, acp, x4);
  if Truthy(trio) && Truthy(Get(trio, U("payment"))) {
    var pay := Get(trio, U("payment")); var pa := Get(pay, U("amount"));
    if Truthy(acp) {
      var acpAmt := Coalesce(Get(acp, U("amount")), Get(acp, U("amount_charged")));
      var a1 := (if IsNum(pa) && IsNum(acpAmt) then
                var s1 := Str(pa); var s2 := Str(acpAmt);
                if s1.SNo? || s2.SNo? then Unsup(U("text")) else C1("XP-A", "01", PW(AbsR(pa.v.r - acpAmt.v.r) < T005), U("ap2=") + s1.t + U(" acp=") + s2.t)
              else Cs([]));
      var a2 := C1("XP-A", "02", PW(StrictEq(Get(pay, U("merchant_id")), Get(acp, U("merchant_id")))), U("merchant_id cross-match"));
      assert GoodC(a1, U("XP-A")) && GoodC(a2, U("XP-A"));
      if a1.Cs? && a2.Cs? { GoodCat(a1.cs, a2.cs, U("XP-A")); }
    }
    var a := (if !Truthy(acp) then Cs([]) else
      var acpAmt := Coalesce(Get(acp, U("amount")), Get(acp, U("amount_charged")));
      var a1 := (if IsNum(pa) && IsNum(acpAmt) then
                var s1 := Str(pa); var s2 := Str(acpAmt);
                if s1.SNo? || s2.SNo? then Unsup(U("text")) else C1("XP-A", "01", PW(AbsR(pa.v.r - acpAmt.v.r) < T005), U("ap2=") + s1.t + U(" acp=") + s2.t)
              else Cs([]));
      Cat(a1, C1("XP-A", "02", PW(StrictEq(Get(pay, U("merchant_id")), Get(acp, U("merchant_id")))), U("merchant_id cross-match"))));
    assert GoodC(a, U("XP-A"));
    var b := XPb(trio, x4); XPbGood(trio, x4);
    if a.Cs? && b.Cs? { GoodCat(a.cs, b.cs, U("XP-A")); }
  }
}
lemma XPMGood(trio: Opt, s: Opt)
  ensures GoodC(XPM(trio, s), U("XP-M"))
{
  
  GoodAll("XP-M"); StFacts(); assert |U("text")| == 4;
  var r := XPM(trio, s);
  if r.Cs? && |r.cs| > 0 { }
}

lemma XPbGood(trio: Opt, x4: Opt)
  requires Truthy(trio) && Truthy(Get(trio, U("payment")))
  ensures GoodC(XPb(trio, x4), U("XP-A"))
{
  
  GoodAll("XP-A"); StFacts(); assert |U("number")| == 6 && |U("text")| == 4;
}

// ---- the whole list of checks ----
lemma SeqCs(l: seq<Cs>)
  requires Seq(l).Cs?
  ensures (forall i :: 0 <= i < |l| ==> l[i].Cs?) && (|l| > 0 ==> Seq(l).cs == l[0].cs + Seq(l[1..]).cs) && (|l| == 0 ==> Seq(l).cs == [])
  decreases |l|
{
  
  if |l| > 0 { SeqCs(l[1..]); forall i | 0 <= i < |l| ensures l[i].Cs? { if i > 0 { assert l[i] == l[1..][i - 1]; } } }
}
lemma SeqWhy(l: seq<Cs>)
  requires forall i :: 0 <= i < |l| ==> (l[i].Unsup? ==> |l[i].why| > 0)
  ensures Seq(l).Unsup? ==> |Seq(l).why| > 0
  decreases |l|
{
  
  if |l| > 0 { SeqWhy(l[1..]); }
}
function Val(s: SJ): Opt { if s.SJOk? then s.v else None }
ghost function PTrio(pp: Opt): Opt { Val(SafeJson(Get(pp, U("ap2_mandate_trio")))) }
ghost function PSub(pp: Opt, k: seq<int>): Opt { if Truthy(Get(pp, k)) then Val(SafeJson(Get(pp, k))) else Some(JNull) }
ghost function PL(pp: Opt): seq<Cs> { Parts(PTrio(pp), PSub(pp, U("acp_payload")), PSub(pp, U("tap_headers")), PSub(pp, U("x402_payload")), PSub(pp, U("mpp_session"))) }
lemma ResShape(pp: Opt)
  requires Compute0(pp).Res?
  ensures Seq(PL(pp)).Cs? && Compute0(pp).checks == Seq(PL(pp)).cs
  ensures Truthy(PTrio(pp)) <==> STruthy(SGet(pp, U("ap2_mandate_trio")))
  ensures forall k :: k in [U("acp_payload"), U("tap_headers"), U("x402_payload"), U("mpp_session")] ==> (Truthy(PSub(pp, k)) <==> STruthy(SGet(pp, k)))
  ensures Compute0(pp).protocols == [U("AP2")] + (if Truthy(PSub(pp, U("acp_payload"))) then [U("ACP")] else []) + (if Truthy(PSub(pp, U("tap_headers"))) then [U("TAP")] else [])
     + (if Truthy(PSub(pp, U("x402_payload"))) then [U("x402")] else []) + (if Truthy(PSub(pp, U("mpp_session"))) then [U("MPP")] else [])
  ensures var n := Count(Compute0(pp).checks, U("fail")); var w := Count(Compute0(pp).checks, U("warn"));
    Compute0(pp).nFail == n && Compute0(pp).nWarn == w && Compute0(pp).nPass == Count(Compute0(pp).checks, U("pass"))
    && Compute0(pp).overall == (if n > 0 then U("fail") else if w > 0 then U("warn") else U("pass"))
{
 reveal SLook(), SGet(), STruthy(), SCount(), SHas(), SProtos(), SFamily(), SAcpKnown(), SHex64(); 
  SGetEq(pp, U("ap2_mandate_trio")); SGetEq(pp, U("acp_payload")); SGetEq(pp, U("tap_headers")); SGetEq(pp, U("x402_payload")); SGetEq(pp, U("mpp_session"));
}
lemma Seq7(a: Cs, b: Cs, c: Cs, d: Cs, e: Cs, f: Cs, g: Cs)
  requires Seq([a, b, c, d, e, f, g]).Cs?
  ensures a.Cs? && b.Cs? && c.Cs? && d.Cs? && e.Cs? && f.Cs? && g.Cs? && Seq([a, b, c, d, e, f, g]).cs == a.cs + b.cs + c.cs + d.cs + e.cs + f.cs + g.cs
{
  
  var l := [a, b, c, d, e, f, g];
  SeqCs(l); SeqCs(l[1..]); SeqCs(l[2..]); SeqCs(l[3..]); SeqCs(l[4..]); SeqCs(l[5..]); SeqCs(l[6..]);
  assert l[1..][1..] == l[2..]; assert l[2..][1..] == l[3..]; assert l[3..][1..] == l[4..]; assert l[4..][1..] == l[5..]; assert l[5..][1..] == l[6..]; assert l[6..][1..] == [];
  assert l[1..][0] == b && l[2..][0] == c && l[3..][0] == d && l[4..][0] == e && l[5..][0] == f && l[6..][0] == g;
}
ghost function P(pp: Opt, i: int): Cs requires 0 <= i < 7 { PL(pp)[i] }
lemma PartsGood(pp: Opt)
  requires Compute0(pp).Res?
  ensures GoodC(P(pp, 0), U("AP2-")) && GoodC(P(pp, 1), U("ACP-")) && GoodC(P(pp, 2), U("TAP-")) && GoodC(P(pp, 3), U("X402")) && GoodC(P(pp, 4), U("MPP-")) && GoodC(P(pp, 5), U("XP-A")) && GoodC(P(pp, 6), U("XP-M"))
  ensures forall i :: 0 <= i < 7 ==> P(pp, i).Cs?
  ensures Compute0(pp).checks == P(pp, 0).cs + P(pp, 1).cs + P(pp, 2).cs + P(pp, 3).cs + P(pp, 4).cs + P(pp, 5).cs + P(pp, 6).cs
{
  
  ResShape(pp);
  var t := PTrio(pp); var a := PSub(pp, U("acp_payload")); var h := PSub(pp, U("tap_headers")); var x := PSub(pp, U("x402_payload")); var m := PSub(pp, U("mpp_session"));
  AP2Good(t); ACPGood(a); TAPGood(h); X402Good(x); MPPGood(m); XPGood(t, a, x); XPMGood(t, m);
  var l := PL(pp);
  Seq7(l[0], l[1], l[2], l[3], l[4], l[5], l[6]);
  assert l == [l[0], l[1], l[2], l[3], l[4], l[5], l[6]];
}
lemma WhyFacts(pp: Opt)
  ensures (pp.None? || pp.v == JNull ==> Compute0(pp).Thrown?) && (Compute0(pp).Unsupported? ==> |Compute0(pp).why| > 0)
{
  
  assert |U("json")| == 4;
  if Compute0(pp).Unsupported? && !Nullish(pp) {
    var t0 := SafeJson(Get(pp, U("ap2_mandate_trio")));
    var a0 := if Truthy(Get(pp, U("acp_payload"))) then SafeJson(Get(pp, U("acp_payload"))) else SJOk(Some(JNull));
    var h0 := if Truthy(Get(pp, U("tap_headers"))) then SafeJson(Get(pp, U("tap_headers"))) else SJOk(Some(JNull));
    var x0 := if Truthy(Get(pp, U("x402_payload"))) then SafeJson(Get(pp, U("x402_payload"))) else SJOk(Some(JNull));
    var m0 := if Truthy(Get(pp, U("mpp_session"))) then SafeJson(Get(pp, U("mpp_session"))) else SJOk(Some(JNull));
    if !(t0.SJText? || a0.SJText? || h0.SJText? || x0.SJText? || m0.SJText?) {
      var l := Parts(t0.v, a0.v, h0.v, x0.v, m0.v);
      AP2Good(t0.v); ACPGood(a0.v); TAPGood(h0.v); X402Good(x0.v); MPPGood(m0.v); XPGood(t0.v, a0.v, x0.v); XPMGood(t0.v, m0.v);
      SeqWhy(l);
    }
  }
}

// ---- codes and families ----
ghost function PC(pp: Opt, i: int): seq<Check> requires 0 <= i < 7 { if P(pp, i).Cs? then P(pp, i).cs else [] }
ghost function FAM(i: int): seq<int> {
  if i == 0 then U("AP2-") else if i == 1 then U("ACP-") else if i == 2 then U("TAP-") else if i == 3 then U("X402") else if i == 4 then U("MPP-") else if i == 5 then U("XP-A") else U("XP-M")
}
lemma FamDistinct()
  ensures forall i, j :: 0 <= i < 7 && 0 <= j < 7 && i != j ==> FAM(i) != FAM(j)
{
  
  assert U("AP2-") == [65, 80, 50, 45] && U("ACP-") == [65, 67, 80, 45] && U("TAP-") == [84, 65, 80, 45] && U("X402") == [88, 52, 48, 50];
  assert U("MPP-") == [77, 80, 80, 45] && U("XP-A") == [88, 80, 45, 65] && U("XP-M") == [88, 80, 45, 77];
}
lemma Code(fam: string, rest: string, all: string)
  requires fam + rest == all && |fam| == 4
  ensures U(all) == U(fam) + U(rest) && U(all)[..4] == U(fam)
{
  UCat(fam, rest);
}
lemma InParts(pp: Opt, k: int)
  requires Compute0(pp).Res? && 0 <= k < |Compute0(pp).checks|
  ensures exists i :: 0 <= i < 7 && Compute0(pp).checks[k] in PC(pp, i) && |Compute0(pp).checks[k].code| >= 4 && Compute0(pp).checks[k].code[..4] == FAM(i)
{
  
  PartsGood(pp); var x := Compute0(pp).checks[k];
  assert x in Compute0(pp).checks;
  assert x in PC(pp, 0) || x in PC(pp, 1) || x in PC(pp, 2) || x in PC(pp, 3) || x in PC(pp, 4) || x in PC(pp, 5) || x in PC(pp, 6);
  forall i | 0 <= i < 7 && x in PC(pp, i) ensures |x.code| >= 4 && x.code[..4] == FAM(i) { var j :| 0 <= j < |PC(pp, i)| && PC(pp, i)[j] == x; }
}
// A check whose code has family FAM(i) lies in part i.
lemma FamPart(pp: Opt, k: int, i: int)
  requires Compute0(pp).Res? && 0 <= k < |Compute0(pp).checks| && 0 <= i < 7 && |Compute0(pp).checks[k].code| >= 4 && Compute0(pp).checks[k].code[..4] == FAM(i)
  ensures Compute0(pp).checks[k] in PC(pp, i)
{
  InParts(pp, k); FamDistinct();
}
lemma PartIn(pp: Opt, i: int, x: Check)
  requires Compute0(pp).Res? && 0 <= i < 7 && x in PC(pp, i)
  ensures x in Compute0(pp).checks
{
  PartsGood(pp);
}
lemma HasIn(cs: seq<Check>, c: seq<int>)
  ensures SHas(cs, c) <==> exists x :: x in cs && x.code == c
{
 reveal SLook(), SGet(), STruthy(), SCount(), SHas(), SProtos(), SFamily(), SAcpKnown(), SHex64(); 
  if exists x :: x in cs && x.code == c { var x :| x in cs && x.code == c; var j :| 0 <= j < |cs| && cs[j] == x; }
}

// ---- the first check of each protocol ----
lemma FirstOf(l: seq<Cs>)
  requires |l| > 0 && Seq(l).Cs?
  ensures l[0].Cs? && Seq(l).cs == l[0].cs + Seq(l[1..]).cs
{
  SeqCs(l);
}
lemma SeqFirstAll()
  ensures forall l: seq<Cs> {:trigger Seq(l)} :: |l| > 0 && Seq(l).Cs? ==> l[0].Cs? && Seq(l).cs == l[0].cs + Seq(l[1..]).cs
{
  
  forall l: seq<Cs> | |l| > 0 && Seq(l).Cs? ensures l[0].Cs? && Seq(l).cs == l[0].cs + Seq(l[1..]).cs { FirstOf(l); }
}
lemma ACPFirst(p: Opt)
  ensures ACP(p).Cs? ==> |ACP(p).cs| > 0 && ACP(p).cs[0].code == U("ACP-R00")
{
  Code("ACP-", "R00", "ACP-R00"); SeqFirstAll();
}
lemma TAPFirst(h: Opt)
  ensures TAP(h).Cs? ==> |TAP(h).cs| > 0 && TAP(h).cs[0].code == U("TAP-S01")
{
  Code("TAP-", "S01", "TAP-S01"); SeqFirstAll();
}
lemma X402First(p: Opt)
  ensures X402(p).Cs? ==> |X402(p).cs| > 0 && X402(p).cs[0].code == U("X402-F01")
{
  Code("X402", "-F01", "X402-F01"); SeqFirstAll();
}
lemma MPPFirst(s: Opt)
  ensures MPP(s).Cs? ==> |MPP(s).cs| > 0 && MPP(s).cs[0].code == U("MPP-S00")
{
  Code("MPP-", "S00", "MPP-S00"); SeqFirstAll();
}
lemma AP2First(trio: Opt)
  ensures AP2(trio).Cs? ==> |AP2(trio).cs| > 0 && AP2(trio).cs[0].code == U("AP2-I00") && (AP2(trio).cs[0].status == U("pass") <==> Truthy(trio) && Truthy(Get(trio, U("intent"))))
  ensures !Truthy(trio) ==> AP2(trio).Cs? && AP2(trio).cs[0] == Check(U("AP2-I00"), U("fail"), U("ap2_mandate_trio is null/missing"))
  ensures AP2(trio).Cs? && SHas(AP2(trio).cs, U("AP2-P00")) ==> Truthy(trio) && Truthy(Get(trio, U("intent")))
{
 reveal SLook(), SGet(), STruthy(), SCount(), SHas(), SProtos(), SFamily(), SAcpKnown(), SHex64(); 
  Code("AP2-", "I00", "AP2-I00"); Code("AP2-", "P00", "AP2-P00");
  assert U("pass") == [112, 97, 115, 115] && U("fail") == [102, 97, 105, 108];
  assert U("AP2-") + U("I00") == [65, 80, 50, 45, 73, 48, 48] && U("AP2-") + U("P00") == [65, 80, 50, 45, 80, 48, 48];
  SeqFirstAll();
  if AP2(trio).Cs? && Truthy(trio) && Truthy(Get(trio, U("intent"))) {
    var intent := Get(trio, U("intent")); var cart := Get(trio, U("cart")); var payment := Get(trio, U("payment"));
    var h := AP2Head(intent); var r := Cat(AP2Cart(intent, cart), AP2Pay(intent, cart, payment));
    assert AP2(trio) == Cat(h, r);
    assert h.Cs? && |h.cs| > 0 && h.cs[0].code == U("AP2-I00") && h.cs[0].status == U("pass");
  }
  if AP2(trio).Cs? && SHas(AP2(trio).cs, U("AP2-P00")) && !(Truthy(trio) && Truthy(Get(trio, U("intent")))) {
    assert |AP2(trio).cs| == 1;
  }
}
lemma SeqCatHead(a: Cs, l: seq<Cs>)
  requires Seq([a] + l).Cs?
  ensures a.Cs? && Seq([a] + l).cs == a.cs + Seq(l).cs
{
  FirstOf([a] + l); assert ([a] + l)[1..] == l;
}

// ---- the clause groups ----
lemma CountEq(cs: seq<Check>, st: seq<int>)
  ensures SCount(cs, st) == Count(cs, st)
  decreases |cs|
{
  reveal SLook(), SGet(), STruthy(), SCount(), SHas(), SProtos(), SFamily(), SAcpKnown(), SHex64();  if |cs| > 0 { CountEq(cs[..|cs| - 1], st); }
}
lemma CountNonneg(cs: seq<Check>, st: seq<int>)
  ensures Count(cs, st) >= 0
  decreases |cs|
{
  if |cs| > 0 { CountNonneg(cs[..|cs| - 1], st); }
}
lemma CountSum(cs: seq<Check>)
  requires forall k :: 0 <= k < |cs| ==> StOk(cs[k].status)
  ensures Count(cs, U("pass")) + Count(cs, U("fail")) + Count(cs, U("warn")) == |cs|
  decreases |cs|
{
  
  assert U("pass") == [112, 97, 115, 115] && U("fail") == [102, 97, 105, 108] && U("warn") == [119, 97, 114, 110];
  if |cs| > 0 { CountSum(cs[..|cs| - 1]); }
}
lemma AllGood(pp: Opt)
  requires Compute0(pp).Res?
  ensures forall k :: 0 <= k < |Compute0(pp).checks| ==> StOk(Compute0(pp).checks[k].status) && |Compute0(pp).checks[k].note| > 0 && SFamily(Compute0(pp).checks[k].code)
{
 reveal SLook(), SGet(), STruthy(), SCount(), SHas(), SProtos(), SFamily(), SAcpKnown(), SHex64(); 
  PartsGood(pp); FamDistinct();
  forall k | 0 <= k < |Compute0(pp).checks| ensures StOk(Compute0(pp).checks[k].status) && |Compute0(pp).checks[k].note| > 0 && SFamily(Compute0(pp).checks[k].code) {
    InParts(pp, k); var x := Compute0(pp).checks[k];
    var i :| 0 <= i < 7 && x in PC(pp, i) && |x.code| >= 4 && x.code[..4] == FAM(i);
    var j :| 0 <= j < |PC(pp, i)| && PC(pp, i)[j] == x;
  }
}
lemma GroupA(pp: Opt)
  ensures var o := Compute0(pp); o.Res? ==> o.nPass + o.nFail + o.nWarn == |o.checks| && forall k :: 0 <= k < |o.checks| ==> o.checks[k].status == U("pass") || o.checks[k].status == U("fail") || o.checks[k].status == U("warn")
  ensures var o := Compute0(pp); o.Res? ==> o.nFail == SCount(o.checks, U("fail")) && o.nWarn == SCount(o.checks, U("warn")) && o.nPass == SCount(o.checks, U("pass"))
  ensures var o := Compute0(pp); o.Res? ==> (o.overall == U("fail") <==> o.nFail > 0) && (o.overall == U("warn") <==> o.nFail == 0 && o.nWarn > 0) && (o.overall == U("pass") <==> o.nFail == 0 && o.nWarn == 0)
  ensures var o := Compute0(pp); (pp.None? || pp.v == JNull ==> o.Thrown?) && (o.Unsupported? ==> |o.why| > 0)
{
 reveal SLook(), SGet(), STruthy(), SCount(), SHas(), SProtos(), SFamily(), SAcpKnown(), SHex64(); 
  WhyFacts(pp);
  var o := Compute0(pp);
  if o.Res? {
    ResShape(pp); AllGood(pp); CountSum(o.checks); CountEq(o.checks, U("pass")); CountEq(o.checks, U("fail")); CountEq(o.checks, U("warn")); CountNonneg(o.checks, U("fail")); CountNonneg(o.checks, U("warn"));
    assert U("pass") == [112, 97, 115, 115] && U("fail") == [102, 97, 105, 108] && U("warn") == [119, 97, 114, 110];
  }
}
lemma TruthyParts(pp: Opt)
  requires Compute0(pp).Res?
  ensures (Truthy(PTrio(pp)) <==> STruthy(SGet(pp, U("ap2_mandate_trio")))) && (Truthy(PSub(pp, U("acp_payload"))) <==> STruthy(SGet(pp, U("acp_payload"))))
  ensures (Truthy(PSub(pp, U("tap_headers"))) <==> STruthy(SGet(pp, U("tap_headers")))) && (Truthy(PSub(pp, U("x402_payload"))) <==> STruthy(SGet(pp, U("x402_payload")))) && (Truthy(PSub(pp, U("mpp_session"))) <==> STruthy(SGet(pp, U("mpp_session"))))
{
  reveal SLook(), SGet(), STruthy(), SCount(), SHas(), SProtos(), SFamily(), SAcpKnown(), SHex64();  ResShape(pp);
}
lemma GroupB(pp: Opt)
  ensures var o := Compute0(pp); o.Res? ==> o.protocols == SProtos(pp)
  ensures var o := Compute0(pp); o.Res? ==> 1 <= |o.protocols| <= 5 && o.protocols[0] == U("AP2") && (|o.protocols| == 1 <==> !STruthy(SGet(pp, U("acp_payload"))) && !STruthy(SGet(pp, U("tap_headers"))) && !STruthy(SGet(pp, U("x402_payload"))) && !STruthy(SGet(pp, U("mpp_session"))))
{
  reveal SLook(), SGet(), STruthy(), SCount(), SHas(), SProtos(), SFamily(), SAcpKnown(), SHex64();  if Compute0(pp).Res? { ResShape(pp); TruthyParts(pp); }
}
lemma GroupC(pp: Opt)
  ensures var o := Compute0(pp); o.Res? ==> |o.checks| >= 1 && o.checks[0].code == U("AP2-I00") && (o.checks[0].status == U("pass") <==> STruthy(SGet(pp, U("ap2_mandate_trio"))) && STruthy(SGet(SGet(pp, U("ap2_mandate_trio")), U("intent"))))
  ensures var o := Compute0(pp); o.Res? ==> !STruthy(SGet(pp, U("ap2_mandate_trio"))) ==> |o.checks| >= 1 && o.checks[0] == Check(U("AP2-I00"), U("fail"), U("ap2_mandate_trio is null/missing"))
  ensures var o := Compute0(pp); o.Res? ==> forall k :: 0 <= k < |o.checks| ==> |o.checks[k].note| > 0 && SFamily(o.checks[k].code)
  ensures var o := Compute0(pp); o.Res? ==> SHas(o.checks, U("AP2-P00")) ==> STruthy(SGet(pp, U("ap2_mandate_trio"))) && STruthy(SGet(SGet(pp, U("ap2_mandate_trio")), U("intent")))
{
 reveal SLook(), SGet(), STruthy(), SCount(), SHas(), SProtos(), SFamily(), SAcpKnown(), SHex64(); 
  var o := Compute0(pp);
  if o.Res? {
    PartsGood(pp); AllGood(pp); TruthyParts(pp); var t := PTrio(pp); AP2First(t);
    assert P(pp, 0) == AP2(t);
    SGetEq(pp, U("ap2_mandate_trio")); SGetEq(SGet(pp, U("ap2_mandate_trio")), U("intent"));
    assert SGet(pp, U("ap2_mandate_trio")) == Get(pp, U("ap2_mandate_trio"));
    assert Truthy(t) ==> t == Get(pp, U("ap2_mandate_trio"));
    if SHas(o.checks, U("AP2-P00")) {
      var k :| 0 <= k < |o.checks| && o.checks[k].code == U("AP2-P00"); Code("AP2-", "P00", "AP2-P00"); FamPart(pp, k, 0);
      HasIn(PC(pp, 0), U("AP2-P00"));
    }
  }
}
// A payload part: present exactly when the payload is supplied, and the codes of its family come only from it.
lemma SubPart(pp: Opt, i: int, key: seq<int>, fam: string, rest: string, all: string)
  requires Compute0(pp).Res? && 1 <= i <= 4 && |fam| == 4 && fam + rest == all && U(fam) == FAM(i)
  requires key == (if i == 1 then U("acp_payload") else if i == 2 then U("tap_headers") else if i == 3 then U("x402_payload") else U("mpp_session"))
  requires Truthy(PSub(pp, key)) ==> |PC(pp, i)| > 0 && PC(pp, i)[0].code == U(all)
  ensures SHas(Compute0(pp).checks, U(all)) <==> STruthy(SGet(pp, key))
  ensures forall k :: 0 <= k < |Compute0(pp).checks| && |Compute0(pp).checks[k].code| >= 4 && Compute0(pp).checks[k].code[..4] == U(fam) ==> STruthy(SGet(pp, key))
{
 reveal SLook(), SGet(), STruthy(), SCount(), SHas(), SProtos(), SFamily(), SAcpKnown(), SHex64(); 
  PartsGood(pp); TruthyParts(pp); Code(fam, rest, all);
  var o := Compute0(pp);
  assert !Truthy(PSub(pp, key)) ==> PC(pp, i) == [];
  if Truthy(PSub(pp, key)) { var x := PC(pp, i)[0]; assert x in PC(pp, i); PartIn(pp, i, x); HasIn(o.checks, U(all)); }
  if SHas(o.checks, U(all)) { var k :| 0 <= k < |o.checks| && o.checks[k].code == U(all); FamPart(pp, k, i); }
  forall k | 0 <= k < |o.checks| && |o.checks[k].code| >= 4 && o.checks[k].code[..4] == U(fam) ensures STruthy(SGet(pp, key)) { FamPart(pp, k, i); }
}
lemma GroupD(pp: Opt)
  ensures var o := Compute0(pp); o.Res? ==> (SHas(o.checks, U("ACP-R00")) <==> STruthy(SGet(pp, U("acp_payload"))))
  ensures var o := Compute0(pp); o.Res? ==> (SHas(o.checks, U("TAP-S01")) <==> STruthy(SGet(pp, U("tap_headers"))))
  ensures var o := Compute0(pp); o.Res? ==> (SHas(o.checks, U("X402-F01")) <==> STruthy(SGet(pp, U("x402_payload"))))
  ensures var o := Compute0(pp); o.Res? ==> (SHas(o.checks, U("MPP-S00")) <==> STruthy(SGet(pp, U("mpp_session"))))
  ensures var o := Compute0(pp); o.Res? ==> forall k :: 0 <= k < |o.checks| && |o.checks[k].code| >= 4 && o.checks[k].code[..4] == U("TAP-") ==> STruthy(SGet(pp, U("tap_headers")))
{
 reveal SLook(), SGet(), STruthy(), SCount(), SHas(), SProtos(), SFamily(), SAcpKnown(), SHex64(); 
  if Compute0(pp).Res? {
    PartsGood(pp);
    ACPFirst(PSub(pp, U("acp_payload"))); TAPFirst(PSub(pp, U("tap_headers"))); X402First(PSub(pp, U("x402_payload"))); MPPFirst(PSub(pp, U("mpp_session")));
    SubPart(pp, 1, U("acp_payload"), "ACP-", "R00", "ACP-R00"); SubPart(pp, 2, U("tap_headers"), "TAP-", "S01", "TAP-S01");
    SubPart(pp, 3, U("x402_payload"), "X402", "-F01", "X402-F01"); SubPart(pp, 4, U("mpp_session"), "MPP-", "S00", "MPP-S00");
  }
}

lemma XPCodes(trio: Opt, acp: Opt, x4: Opt)
  ensures var r := XP(trio, acp, x4); r.Cs? ==> forall x :: x in r.cs ==>
  (x.code == U("XP-A03") ==> Truthy(x4) && Truthy(trio)) && ((x.code == U("XP-A01") || x.code == U("XP-A02")) ==> Truthy(acp) && Truthy(trio))
{
  
  Code("XP-A", "01", "XP-A01"); Code("XP-A", "02", "XP-A02"); Code("XP-A", "03", "XP-A03");
  assert U("01") == [48, 49] && U("02") == [48, 50] && U("03") == [48, 51];
  var r := XP(trio, acp, x4);
  if r.Cs? && Truthy(trio) && Truthy(Get(trio, U("payment"))) {
    var pay := Get(trio, U("payment")); var pa := Get(pay, U("amount"));
    var b := XPb(trio, x4);
    assert b.Cs? ==> forall x :: x in b.cs ==> x.code == U("XP-A03") && Truthy(x4);
    var a := (if !Truthy(acp) then Cs([]) else
      var acpAmt := Coalesce(Get(acp, U("amount")), Get(acp, U("amount_charged")));
      var a1 := (if IsNum(pa) && IsNum(acpAmt) then
                var s1 := Str(pa); var s2 := Str(acpAmt);
                if s1.SNo? || s2.SNo? then Unsup(U("text")) else C1("XP-A", "01", PW(AbsR(pa.v.r - acpAmt.v.r) < T005), U("ap2=") + s1.t + U(" acp=") + s2.t)
              else Cs([]));
      Cat(a1, C1("XP-A", "02", PW(StrictEq(Get(pay, U("merchant_id")), Get(acp, U("merchant_id")))), U("merchant_id cross-match"))));
    assert a.Cs? ==> forall x :: x in a.cs ==> (x.code == U("XP-A01") || x.code == U("XP-A02")) && Truthy(acp);
    assert r == Cat(a, b);
  }
}
lemma GroupE(pp: Opt)
  ensures var o := Compute0(pp); o.Res? ==> (SHas(o.checks, U("XP-M01")) || SHas(o.checks, U("XP-M02"))) ==> STruthy(SGet(pp, U("mpp_session"))) && STruthy(SGet(pp, U("ap2_mandate_trio")))
  ensures var o := Compute0(pp); o.Res? ==> ((SHas(o.checks, U("XP-A03")) ==> STruthy(SGet(pp, U("x402_payload"))) && STruthy(SGet(pp, U("ap2_mandate_trio"))))
    && ((SHas(o.checks, U("XP-A01")) || SHas(o.checks, U("XP-A02"))) ==> STruthy(SGet(pp, U("acp_payload"))) && STruthy(SGet(pp, U("ap2_mandate_trio")))))
{
 reveal SLook(), SGet(), STruthy(), SCount(), SHas(), SProtos(), SFamily(), SAcpKnown(), SHex64(); 
  var o := Compute0(pp);
  if o.Res? {
    PartsGood(pp); TruthyParts(pp);
    var t := PTrio(pp); var a := PSub(pp, U("acp_payload")); var x := PSub(pp, U("x402_payload")); var m := PSub(pp, U("mpp_session"));
    assert P(pp, 5) == XP(t, a, x); XPCodes(t, a, x);
    assert P(pp, 6) == (if Truthy(m) then XPM(t, m) else Cs([]));
    assert |PC(pp, 6)| > 0 ==> Truthy(m) && Truthy(t);
    Code("XP-M", "01", "XP-M01"); Code("XP-M", "02", "XP-M02"); Code("XP-A", "01", "XP-A01"); Code("XP-A", "02", "XP-A02"); Code("XP-A", "03", "XP-A03");
    forall c | c in [U("XP-M01"), U("XP-M02")] && SHas(o.checks, c) ensures Truthy(m) && Truthy(t) {
      var k :| 0 <= k < |o.checks| && o.checks[k].code == c; FamPart(pp, k, 6);
    }
    assert U("XP-A01") == [88, 80, 45, 65, 48, 49] && U("XP-A02") == [88, 80, 45, 65, 48, 50] && U("XP-A03") == [88, 80, 45, 65, 48, 51];
    forall c | c in [U("XP-A01"), U("XP-A02"), U("XP-A03")] && SHas(o.checks, c)
      ensures (c == U("XP-A03") ==> Truthy(x) && Truthy(t)) && (c != U("XP-A03") ==> Truthy(a) && Truthy(t))
    {
      var k :| 0 <= k < |o.checks| && o.checks[k].code == c; FamPart(pp, k, 5);
      assert o.checks[k] in PC(pp, 5);
      assert U("XP-A01") == [88, 80, 45, 65, 48, 49] && U("XP-A02") == [88, 80, 45, 65, 48, 50] && U("XP-A03") == [88, 80, 45, 65, 48, 51];
    }
    if SHas(o.checks, U("XP-A01")) { assert U("XP-A01") in [U("XP-A01"), U("XP-A02"), U("XP-A03")]; }
    if SHas(o.checks, U("XP-A02")) { assert U("XP-A02") in [U("XP-A01"), U("XP-A02"), U("XP-A03")]; }
    if SHas(o.checks, U("XP-A03")) { assert U("XP-A03") in [U("XP-A01"), U("XP-A02"), U("XP-A03")]; }
    if SHas(o.checks, U("XP-M01")) { assert U("XP-M01") in [U("XP-M01"), U("XP-M02")]; }
    if SHas(o.checks, U("XP-M02")) { assert U("XP-M02") in [U("XP-M01"), U("XP-M02")]; }
  }
}
// ---- the ACP message type and the cart checks ----
lemma PSubIs(pp: Opt, k: seq<int>)
  requires Compute0(pp).Res? && k in [U("acp_payload"), U("tap_headers"), U("x402_payload"), U("mpp_session")] && Truthy(Get(pp, k))
  ensures PSub(pp, k) == Get(pp, k)
{
}
lemma PTrioIs(pp: Opt)
  requires Compute0(pp).Res? && Truthy(Get(pp, U("ap2_mandate_trio")))
  ensures PTrio(pp) == Get(pp, U("ap2_mandate_trio"))
{
}
lemma ACPR00(p: Opt)
  requires ACP(p).Cs?
  ensures |ACP(p).cs| > 0 && ACP(p).cs[0].code == U("ACP-R00")
  ensures var mt0 := Get(p, U("message_type"));
    ACP(p).cs[0].status == U("pass") <==> (if Truthy(mt0) then InStrs(mt0, [U("CheckoutRequest"), U("CheckoutResponse")]) else Truthy(Get(p, U("agent_id"))) || Truthy(Get(p, U("idempotency_key"))) || Truthy(Get(p, U("checkout_id"))) || Truthy(Get(p, U("shared_payment_token"))))
{
  
  ACPFirst(p); SeqFirstAll();
  assert U("pass") == [112, 97, 115, 115] && U("fail") == [102, 97, 105, 108];
  assert |U("unknown")| == 7 && |U("CheckoutRequest")| == 15 && |U("CheckoutResponse")| == 16;
}
lemma AcpKnownEq(p: Opt)
  ensures SAcpKnown(p) <==> (var mt0 := Get(p, U("message_type"));
    if Truthy(mt0) then InStrs(mt0, [U("CheckoutRequest"), U("CheckoutResponse")]) else Truthy(Get(p, U("agent_id"))) || Truthy(Get(p, U("idempotency_key"))) || Truthy(Get(p, U("checkout_id"))) || Truthy(Get(p, U("shared_payment_token"))))
{
 reveal SLook(), SGet(), STruthy(), SCount(), SHas(), SProtos(), SFamily(), SAcpKnown(), SHex64(); 
  reveal SAcpKnown(); reveal STruthy();
  SGetEq(p, U("message_type")); SGetEq(p, U("agent_id")); SGetEq(p, U("idempotency_key")); SGetEq(p, U("checkout_id")); SGetEq(p, U("shared_payment_token"));
}
lemma CartChecks(intent: Opt, cart: Opt)
  requires Truthy(cart) && AP2Cart(intent, cart).Cs?
  ensures var items := Get(cart, U("items")); var cs := AP2Cart(intent, cart).cs;
    (exists j :: 0 <= j < |cs| && cs[j].code == U("AP2-C03") && cs[j].status == PW(Hex64(Get(cart, U("parent_hash")))))
    && (exists j :: 0 <= j < |cs| && cs[j].code == U("AP2-C04") && cs[j].status == PF(items.Some? && items.v.JArr? && |items.v.a| > 0))
{
  
  var items := Get(cart, U("items"));
  var a := CN("AP2-", "C01", PF(Get(cart, U("mandate_type")) == Some(JStr(U("cart")))), Note(U("cart.mandate_type="), Get(cart, U("mandate_type"))));
  var b := C1("AP2-", "C02", PF(StrictEq(Get(cart, U("parent_mandate_id")), Get(intent, U("mandate_id")))), U("parent_mandate_id matches intent.mandate_id"));
  var c := C1("AP2-", "C03", PW(Hex64(Get(cart, U("parent_hash")))), U("parent_hash 64-hex"));
  var d := C1("AP2-", "C04", PF(items.Some? && items.v.JArr? && |items.v.a| > 0), U("cart.items non-empty"));
  var l := [a, b, c, d];
  assert AP2Cart(intent, cart) == Seq(l);
  SeqCs(l); SeqCs(l[1..]); SeqCs(l[2..]); SeqCs(l[3..]);
  assert l[1..][1..] == l[2..] && l[2..][1..] == l[3..] && l[3..][1..] == [];
  var cs := Seq(l).cs;
  assert cs == a.cs + b.cs + c.cs + d.cs;
  Code("AP2-", "C03", "AP2-C03"); Code("AP2-", "C04", "AP2-C04");
  assert cs[|a.cs| + 1] == c.cs[0] && cs[|a.cs| + 2] == d.cs[0];
}
lemma CatIn(a: Cs, b: Cs)
  requires Cat(a, b).Cs?
  ensures a.Cs? && b.Cs? && Cat(a, b).cs == a.cs + b.cs
{
}
lemma CartIn(pp: Opt)
  requires Compute0(pp).Res?
  ensures var t := PTrio(pp); var intent := Get(t, U("intent")); var cart := Get(t, U("cart"));
    Truthy(t) && Truthy(intent) && Truthy(cart) ==> AP2Cart(intent, cart).Cs? && forall x :: x in AP2Cart(intent, cart).cs ==> x in Compute0(pp).checks
{
  
  var t := PTrio(pp); var intent := Get(t, U("intent")); var cart := Get(t, U("cart")); var payment := Get(t, U("payment"));
  if Truthy(t) && Truthy(intent) && Truthy(cart) {
    PartsGood(pp);
    assert P(pp, 0) == AP2(t);
    assert AP2(t) == Cat(AP2Head(intent), Cat(AP2Cart(intent, cart), AP2Pay(intent, cart, payment)));
    CatIn(AP2Head(intent), Cat(AP2Cart(intent, cart), AP2Pay(intent, cart, payment)));
    CatIn(AP2Cart(intent, cart), AP2Pay(intent, cart, payment));
    forall x | x in AP2Cart(intent, cart).cs ensures x in Compute0(pp).checks { assert x in AP2(t).cs; assert x in PC(pp, 0); PartIn(pp, 0, x); }
  }
}
lemma ACPIn(pp: Opt)
  requires Compute0(pp).Res? && Truthy(Get(pp, U("acp_payload")))
  ensures var a := Get(pp, U("acp_payload")); ACP(a).Cs? && |ACP(a).cs| > 0 && ACP(a).cs[0] in Compute0(pp).checks
{
  
  PartsGood(pp); PSubIs(pp, U("acp_payload"));
  var a := Get(pp, U("acp_payload"));
  assert P(pp, 1) == ACP(a);
  ACPR00(a);
  assert ACP(a).cs[0] in PC(pp, 1); PartIn(pp, 1, ACP(a).cs[0]);
}
lemma GroupF(pp: Opt)
  ensures var o := Compute0(pp); o.Res? && STruthy(SGet(pp, U("acp_payload"))) ==> exists k :: 0 <= k < |o.checks| && o.checks[k].code == U("ACP-R00") && (o.checks[k].status == U("pass") <==> SAcpKnown(SGet(pp, U("acp_payload"))))
{
 reveal SLook(), SGet(), STruthy(), SCount(), SHas(), SProtos(), SFamily(), SAcpKnown(), SHex64(); 
  var o := Compute0(pp);
  SGetEq(pp, U("acp_payload")); TruthyEq(SGet(pp, U("acp_payload")));
  if o.Res? && STruthy(SGet(pp, U("acp_payload"))) {
    var a := Get(pp, U("acp_payload"));
    ACPIn(pp); ACPR00(a); AcpKnownEq(a);
    var x := ACP(a).cs[0];
    var k :| 0 <= k < |o.checks| && o.checks[k] == x;
  }
}
lemma GroupG(pp: Opt)
  ensures var o := Compute0(pp); var t := SGet(pp, U("ap2_mandate_trio")); var c := SGet(t, U("cart")); var items := SGet(c, U("items")); o.Res? && STruthy(t) && STruthy(SGet(t, U("intent"))) && STruthy(c) ==> (exists k :: 0 <= k < |o.checks| && o.checks[k].code == U("AP2-C04") && (o.checks[k].status == U("pass") <==> items.Some? && items.v.JArr? && |items.v.a| > 0)) && (c.Some? && SGet(c, U("parent_hash")).Some? && SGet(c, U("parent_hash")).v.JStr? ==> exists k :: 0 <= k < |o.checks| && o.checks[k].code == U("AP2-C03") && (o.checks[k].status == U("pass") <==> SHex64(SGet(c, U("parent_hash")).v.s)))
{
 reveal SLook(), SGet(), STruthy(), SCount(), SHas(), SProtos(), SFamily(), SAcpKnown(), SHex64(); 
  var o := Compute0(pp);
  var t := SGet(pp, U("ap2_mandate_trio"));
  SGetEq(pp, U("ap2_mandate_trio")); TruthyEq(t);
  if o.Res? && STruthy(t) {
    PTrioIs(pp);
    var intent := Get(t, U("intent")); var cart := Get(t, U("cart"));
    SGetEq(t, U("intent")); SGetEq(t, U("cart")); TruthyEq(SGet(t, U("intent"))); TruthyEq(SGet(t, U("cart")));
    if Truthy(intent) && Truthy(cart) {
      CartIn(pp); CartChecks(intent, cart);
      SGetEq(cart, U("items")); SGetEq(cart, U("parent_hash"));
      assert U("pass") == [112, 97, 115, 115] && U("fail") == [102, 97, 105, 108] && U("warn") == [119, 97, 114, 110];
      var cs := AP2Cart(intent, cart).cs;
      var j4 :| 0 <= j4 < |cs| && cs[j4].code == U("AP2-C04") && cs[j4].status == PF(Get(cart, U("items")).Some? && Get(cart, U("items")).v.JArr? && |Get(cart, U("items")).v.a| > 0);
      assert cs[j4] in o.checks; var k4 :| 0 <= k4 < |o.checks| && o.checks[k4] == cs[j4];
      var ph := Get(cart, U("parent_hash"));
      if ph.Some? && ph.v.JStr? {
        var j3 :| 0 <= j3 < |cs| && cs[j3].code == U("AP2-C03") && cs[j3].status == PW(Hex64(ph));
        assert cs[j3] in o.checks; var k3 :| 0 <= k3 < |o.checks| && o.checks[k3] == cs[j3];
        HexEq(ph);
      }
    }
  }
}
lemma HexEq(ph: Opt)
  requires ph.Some? && ph.v.JStr?
  ensures Hex64(ph) <==> SHex64(ph.v.s)
{
 reveal SLook(), SGet(), STruthy(), SCount(), SHas(), SProtos(), SFamily(), SAcpKnown(), SHex64(); 
  reveal SHex64();
  if Truthy(ph) { assert Or(ph, Some(JStr([]))) == ph; } else { assert ph.v.s == []; }
}

// ---- Witnesses: concrete inputs where the model gives a known answer ----
// A text with no leading digit is not a number to parseFloat, toUpperCase changes only a to z, and String() of an array.
lemma WitnessText()
  ensures ParseFloat(U("abc")) == PNaN && Upper(U("uSd1")) == U("USD1")
  ensures StrJ(JArr([JNum(1.0), JNull, JStr(U("q"))])) == SOk(U("1,,q"))
{
  assert U("abc") == [97, 98, 99] && TrimL([97, 98, 99]) == [97, 98, 99] && DigitRun([97, 98, 99], 0) == 0;
  assert U("uSd1") == [117, 83, 100, 49] && U("USD1") == [85, 83, 68, 49];
  assert IntStr(1) == [49] && NumStr(1) == [49] && StrJ(JNum(1.0)) == SOk([49]);
  assert Join([JStr(U("q"))]) == SOk(U("q")); assert Join([JNull, JStr(U("q"))]) == SOk(U(",q"));
  assert [JNum(1.0), JNull, JStr(U("q"))][1..] == [JNull, JStr(U("q"))]; assert [JNull, JStr(U("q"))][1..] == [JStr(U("q"))];
  assert U("1,,q") == [49, 44, 44, 113] && U(",q") == [44, 113] && U("q") == [113] && U(",") == [44];
}
// The signature body test, after the sig1=: prefix and the closing colon are taken off.
lemma WitnessB64()
  ensures B64(StripSig(U("sig1=:YWJj==:"))) && !B64(StripSig(U("sig=:a b:"))) && !B64(U(""))
{
  assert U("sig1=:YWJj==:") == [115, 105, 103, 49, 61, 58, 89, 87, 74, 106, 61, 61, 58] && U("sig") == [115, 105, 103];
  var s := [115, 105, 103, 49, 61, 58, 89, 87, 74, 106, 61, 61, 58];
  assert s[..3] == [115, 105, 103]; assert DigitRun(s, 4) == 4; assert DigitRun(s, 3) == 4;
  assert s[6..] == [89, 87, 74, 106, 61, 61, 58]; assert StripSig(s) == [89, 87, 74, 106, 61, 61];
  var t := [89, 87, 74, 106, 61, 61];
  assert B64Run(t, 4) == 4; assert B64Run(t, 3) == 4; assert B64Run(t, 2) == 4; assert B64Run(t, 1) == 4; assert B64Run(t, 0) == 4;
  assert U("sig=:a b:") == [115, 105, 103, 61, 58, 97, 32, 98, 58];
  var s2 := [115, 105, 103, 61, 58, 97, 32, 98, 58];
  assert s2[..3] == [115, 105, 103]; assert DigitRun(s2, 3) == 3; assert s2[5..] == [97, 32, 98, 58]; assert StripSig(s2) == [97, 32, 98];
  assert B64Run([97, 32, 98], 1) == 1; assert B64Run([97, 32, 98], 0) == 1;
  assert B64Run([], 0) == 0;
}
// ---- Lemmas: when the model stops ----
lemma Bridge()
  ensures forall x, k {:trigger SGet(x, k)} :: SGet(x, k) == Get(x, k)
  ensures forall x {:trigger STruthy(x)} :: STruthy(x) <==> Truthy(x)
{
  forall x, k ensures SGet(x, k) == Get(x, k) { SGetEq(x, k); }
  forall x ensures STruthy(x) <==> Truthy(x) { TruthyEq(x); }
}
lemma UpEqKind(a: Opt, b: Opt, fam: string, rest: string, note: string)
  ensures UpEq(a, b, fam, rest, note).Unsup? <==> SNonAscii(a) || SNonAscii(b)
  ensures UpEq(a, b, fam, rest, note).Throws? <==> !(SNonAscii(a) || SNonAscii(b)) && (SNonText(a) || SNonText(b))
{
}
lemma {:fuel Seq, 10} KAP2Head(i: Opt)
  ensures AP2Head(i).Unsup? <==> Str(Get(i, U("mandate_type"))).SNo?
  ensures !AP2Head(i).Throws?
{
}
lemma {:fuel Seq, 10} KAP2Cart(i: Opt, c: Opt)
  ensures AP2Cart(i, c).Unsup? <==> (Truthy(c) && Str(Get(c, U("mandate_type"))).SNo?)
  ensures !AP2Cart(i, c).Throws?
{
}
lemma {:fuel Seq, 10} KAP2PayUnsup(i: Opt, c: Opt, p: Opt)
  ensures AP2Pay(i, c, p).Unsup? <==> (Truthy(p) && (Str(Get(p, U("mandate_type"))).SNo? || SNonAscii(Get(Get(i, U("scope")), U("currency"))) || SNonAscii(Get(p, U("currency"))) || LeCoerce(Get(p, U("amount")), Get(Get(i, U("scope")), U("max_amount"))).Nothing?))
{
  if Truthy(p) {
    var scope := Get(i, U("scope")); var cur1 := Get(scope, U("currency")); var cur2 := Get(p, U("currency"));
    UpEqKind(cur1, cur2, "AP2-", "P05", "currency matches intent.scope.currency");
  }
}
lemma {:fuel Seq, 10} KAP2PayThrows(i: Opt, c: Opt, p: Opt)
  ensures AP2Pay(i, c, p).Throws? <==> (Truthy(p) && !Str(Get(p, U("mandate_type"))).SNo? && !SNonAscii(Get(Get(i, U("scope")), U("currency"))) && !SNonAscii(Get(p, U("currency"))) && !LeCoerce(Get(p, U("amount")), Get(Get(i, U("scope")), U("max_amount"))).Nothing? && (SNonText(Get(Get(i, U("scope")), U("currency"))) || SNonText(Get(p, U("currency")))))
{
  if Truthy(p) {
    var scope := Get(i, U("scope")); var cur1 := Get(scope, U("currency")); var cur2 := Get(p, U("currency"));
    UpEqKind(cur1, cur2, "AP2-", "P05", "currency matches intent.scope.currency");
  }
}
lemma {:fuel Seq, 10} KAP2UnsupFalsy(t: Opt)
  ensures !Truthy(t) ==> (AP2(t).Unsup? <==> SUAP2(t))
{
  reveal SUAP2(); Bridge();
}
lemma {:fuel Seq, 10} KAP2ThrowsFalsy(t: Opt)
  ensures !Truthy(t) ==> (AP2(t).Throws? <==> !SUAP2(t) && STAP2(t))
{
  reveal SUAP2(), STAP2(); Bridge();
}
lemma {:fuel Seq, 10} KAP2UnsupNoIntent(t: Opt)
  ensures Truthy(t) && !Truthy(Get(t, U("intent"))) ==> (AP2(t).Unsup? <==> SUAP2(t))
{
  reveal SUAP2(); Bridge();
}
lemma {:fuel Seq, 10} KAP2ThrowsNoIntent(t: Opt)
  ensures Truthy(t) && !Truthy(Get(t, U("intent"))) ==> (AP2(t).Throws? <==> !SUAP2(t) && STAP2(t))
{
  reveal SUAP2(), STAP2(); Bridge();
}
lemma {:fuel Seq, 10} KAP2UnsupNoPay(t: Opt)
  ensures Truthy(t) && Truthy(Get(t, U("intent"))) && !Truthy(Get(t, U("payment"))) ==> (AP2(t).Unsup? <==> SUAP2(t))
{
  reveal SUAP2(); Bridge();
  var i := Get(t, U("intent")); var c := Get(t, U("cart")); var p := Get(t, U("payment"));
  KAP2Head(i); KAP2Cart(i, c); KAP2PayUnsup(i, c, p);
}
lemma {:fuel Seq, 10} KAP2ThrowsNoPay(t: Opt)
  ensures Truthy(t) && Truthy(Get(t, U("intent"))) && !Truthy(Get(t, U("payment"))) ==> (AP2(t).Throws? <==> !SUAP2(t) && STAP2(t))
{
  reveal SUAP2(), STAP2(); Bridge();
  var i := Get(t, U("intent")); var c := Get(t, U("cart")); var p := Get(t, U("payment"));
  KAP2Head(i); KAP2Cart(i, c); KAP2PayThrows(i, c, p);
}
lemma {:fuel Seq, 10} KAP2UnsupPay(t: Opt)
  ensures Truthy(t) && Truthy(Get(t, U("intent"))) && Truthy(Get(t, U("payment"))) ==> (AP2(t).Unsup? <==> SUAP2(t))
{
  reveal SUAP2(); Bridge();
  var i := Get(t, U("intent")); var c := Get(t, U("cart")); var p := Get(t, U("payment"));
  KAP2Head(i); KAP2Cart(i, c); KAP2PayUnsup(i, c, p);
}
lemma {:fuel Seq, 10} KAP2ThrowsPay(t: Opt)
  ensures Truthy(t) && Truthy(Get(t, U("intent"))) && Truthy(Get(t, U("payment"))) ==> (AP2(t).Throws? <==> !SUAP2(t) && STAP2(t))
{
  reveal SUAP2(), STAP2(); Bridge();
  var i := Get(t, U("intent")); var c := Get(t, U("cart")); var p := Get(t, U("payment"));
  KAP2Head(i); KAP2Cart(i, c); KAP2PayUnsup(i, c, p); KAP2PayThrows(i, c, p);
}
lemma KAP2(t: Opt)
  ensures AP2(t).Unsup? <==> SUAP2(t)
  ensures AP2(t).Throws? <==> !SUAP2(t) && STAP2(t)
{
  reveal SUAP2(), STAP2(); Bridge();
  if !Truthy(t) { KAP2UnsupFalsy(t); KAP2ThrowsFalsy(t); }
  else if !Truthy(Get(t, U("intent"))) { KAP2UnsupNoIntent(t); KAP2ThrowsNoIntent(t); }
  else if !Truthy(Get(t, U("payment"))) { KAP2UnsupNoPay(t); KAP2ThrowsNoPay(t); }
  else { KAP2UnsupPay(t); KAP2ThrowsPay(t); }
}
lemma {:fuel Seq, 10} KACPUnsupFalsy(a: Opt)
  ensures !Truthy(a) ==> ((if Truthy(a) then ACP(a) else Cs([])).Unsup? <==> SUACP(a))
{
  reveal SUACP(); Bridge();
}
lemma {:fuel Seq, 10} KACPUnsupReq(a: Opt)
  ensures SReq(a) ==> ((if Truthy(a) then ACP(a) else Cs([])).Unsup? <==> SUACP(a))
{
  reveal SUACP(), SReq(), SResp(); Bridge();
}
lemma {:fuel Seq, 10} KACPUnsupResp(a: Opt)
  ensures SResp(a) ==> ((if Truthy(a) then ACP(a) else Cs([])).Unsup? <==> SUACP(a))
{
  reveal SUACP(), SResp(); Bridge();
}
lemma {:fuel Seq, 10} KACPUnsupOther(a: Opt)
  ensures Truthy(a) && !SReq(a) && !SResp(a) ==> ((if Truthy(a) then ACP(a) else Cs([])).Unsup? <==> SUACP(a))
{
  reveal SUACP(), SReq(), SResp(); Bridge();
}
lemma {:fuel Seq, 10} KACPThrowsFalsy(a: Opt)
  ensures !Truthy(a) ==> ((if Truthy(a) then ACP(a) else Cs([])).Throws? <==> !SUACP(a) && STACP(a))
{
  reveal SUACP(), STACP(), SReq(), SResp(); Bridge();
}
lemma {:fuel Seq, 10} KACPThrowsReq(a: Opt)
  ensures SReq(a) ==> ((if Truthy(a) then ACP(a) else Cs([])).Throws? <==> !SUACP(a) && STACP(a))
{
  reveal SUACP(), STACP(), SReq(), SResp(); Bridge();
}
lemma {:fuel Seq, 10} KACPThrowsResp(a: Opt)
  ensures SResp(a) ==> ((if Truthy(a) then ACP(a) else Cs([])).Throws? <==> !SUACP(a) && STACP(a))
{
  reveal STACP(), SReq(), SResp(); Bridge();
}
lemma {:fuel Seq, 10} KACPThrowsOther(a: Opt)
  ensures Truthy(a) && !SReq(a) && !SResp(a) ==> ((if Truthy(a) then ACP(a) else Cs([])).Throws? <==> !SUACP(a) && STACP(a))
{
  reveal STACP(), SReq(), SResp(); Bridge();
}
lemma KACP(a: Opt)
  ensures (if Truthy(a) then ACP(a) else Cs([])).Unsup? <==> SUACP(a)
  ensures (if Truthy(a) then ACP(a) else Cs([])).Throws? <==> !SUACP(a) && STACP(a)
{
  reveal SReq(), SResp();
  if !Truthy(a) { KACPUnsupFalsy(a); KACPThrowsFalsy(a); } else if SReq(a) { KACPUnsupReq(a); KACPThrowsReq(a); } else if SResp(a) { KACPUnsupResp(a); KACPThrowsResp(a); } else { KACPUnsupOther(a); KACPThrowsOther(a); }
}
lemma {:fuel Seq, 10} KTAP(h: Opt)
  ensures (if Truthy(h) then TAP(h) else Cs([])).Unsup? <==> SUTAP(h)
  ensures (if Truthy(h) then TAP(h) else Cs([])).Throws? <==> !SUTAP(h) && STTAP(h)
{
  reveal SUTAP(), STTAP(); Bridge();
}
lemma {:fuel Seq, 10} KX402(x: Opt)
  ensures (if Truthy(x) then X402(x) else Cs([])).Unsup? <==> SUX402(x)
  ensures !(if Truthy(x) then X402(x) else Cs([])).Throws?
{
  reveal SUX402(); Bridge();
}
lemma {:fuel Seq, 10} KMPP(m: Opt)
  ensures (if Truthy(m) then MPP(m) else Cs([])).Unsup? <==> SUMPP(m)
  ensures !(if Truthy(m) then MPP(m) else Cs([])).Throws?
{
  reveal SUMPP(); Bridge();
}
lemma KXP(t: Opt, a: Opt, x: Opt)
  ensures XP(t, a, x).Unsup? <==> SUXP(t, a, x)
  ensures !XP(t, a, x).Throws?
{
  reveal SUXP(); Bridge();
}
lemma KXPM(t: Opt, m: Opt)
  ensures (if Truthy(m) then XPM(t, m) else Cs([])).Unsup? <==> SUXPM(t, m)
  ensures (if Truthy(m) then XPM(t, m) else Cs([])).Throws? <==> !SUXPM(t, m) && STXPM(t, m)
{
  reveal SUXPM(), STXPM(); Bridge();
  if Truthy(m) && Truthy(t) && Truthy(Get(t, U("intent"))) {
    var intent := Get(t, U("intent"));
    UpEqKind(Get(m, U("currency")), Get(Get(intent, U("scope")), U("currency")), "XP-M", "02", "mpp currency matches intent.scope.currency");
  }
}
lemma {:fuel Seq, 10} PartsKind(t: Opt, a: Opt, h: Opt, x: Opt, m: Opt)
  ensures Seq(Parts(t, a, h, x, m)).Unsup? <==> SUAP2(t) || SUACP(a) || SUTAP(h) || SUX402(x) || SUMPP(m) || SUXP(t, a, x) || SUXPM(t, m)
  ensures Seq(Parts(t, a, h, x, m)).Throws? <==> !(SUAP2(t) || SUACP(a) || SUTAP(h) || SUX402(x) || SUMPP(m) || SUXP(t, a, x) || SUXPM(t, m)) && (STAP2(t) || STACP(a) || STTAP(h) || STXPM(t, m))
{
  KAP2(t); KACP(a); KTAP(h); KX402(x); KMPP(m); KXP(t, a, x); KXPM(t, m);
}
lemma NullStops(pp: Opt)
  requires Nullish(pp)
  ensures !SText(pp) && !SUAP2(SPay(pp, U("ap2_mandate_trio"))) && !SUACP(SPay(pp, U("acp_payload"))) && !SUTAP(SPay(pp, U("tap_headers"))) && !SUX402(SPay(pp, U("x402_payload"))) && !SUMPP(SPay(pp, U("mpp_session"))) && !SUXP(SPay(pp, U("ap2_mandate_trio")), SPay(pp, U("acp_payload")), SPay(pp, U("x402_payload"))) && !SUXPM(SPay(pp, U("ap2_mandate_trio")), SPay(pp, U("mpp_session")))
{
  Bridge(); reveal SText(), SPay(), SUAP2(), SUACP(), SUTAP(), SUX402(), SUMPP(), SUXP(), SUXPM();
  assert forall k :: SPay(pp, k) == Some(JNull);
}
lemma PayIs(pp: Opt, k: seq<int>)
  requires !Nullish(pp) && !SIsText(SGet(pp, k))
  ensures SafeJson(Get(pp, k)) == SJOk(SPay(pp, k)) && (if Truthy(Get(pp, k)) then SafeJson(Get(pp, k)) else SJOk(Some(JNull))) == SJOk(SPay(pp, k))
{
  Bridge(); reveal SPay();
}
lemma TextIs(pp: Opt, k: seq<int>)
  requires !Nullish(pp)
  ensures SIsText(SGet(pp, k)) <==> Truthy(Get(pp, k)) && SafeJson(Get(pp, k)).SJText?
  ensures SIsText(SGet(pp, k)) ==> SafeJson(Get(pp, k)).SJText?
{
  Bridge();
}
lemma KTop(pp: Opt)
  ensures var o := Compute(pp); (o.Unsupported? <==> SText(pp) || SUAP2(SPay(pp, U("ap2_mandate_trio"))) || SUACP(SPay(pp, U("acp_payload"))) || SUTAP(SPay(pp, U("tap_headers"))) || SUX402(SPay(pp, U("x402_payload"))) || SUMPP(SPay(pp, U("mpp_session"))) || SUXP(SPay(pp, U("ap2_mandate_trio")), SPay(pp, U("acp_payload")), SPay(pp, U("x402_payload"))) || SUXPM(SPay(pp, U("ap2_mandate_trio")), SPay(pp, U("mpp_session")))) && (o.Unsupported? ==> |o.why| > 0)
  ensures var o := Compute(pp); o.Res? <==> !o.Unsupported? && !(pp.None? || pp.v == JNull) && !STAP2(SPay(pp, U("ap2_mandate_trio"))) && !STACP(SPay(pp, U("acp_payload"))) && !STTAP(SPay(pp, U("tap_headers"))) && !STXPM(SPay(pp, U("ap2_mandate_trio")), SPay(pp, U("mpp_session")))
{
  ResIs(pp); WhyFacts(pp);
  if Nullish(pp) { NullStops(pp); }
  else {
    var k0 := U("ap2_mandate_trio"); var k1 := U("acp_payload"); var k2 := U("tap_headers"); var k3 := U("x402_payload"); var k4 := U("mpp_session");
    TextIs(pp, k0); TextIs(pp, k1); TextIs(pp, k2); TextIs(pp, k3); TextIs(pp, k4);
    assert SText(pp) <==> SIsText(SGet(pp, k0)) || SIsText(SGet(pp, k1)) || SIsText(SGet(pp, k2)) || SIsText(SGet(pp, k3)) || SIsText(SGet(pp, k4)) by { reveal SText(); }
    if !SText(pp) {
      PayIs(pp, k0); PayIs(pp, k1); PayIs(pp, k2); PayIs(pp, k3); PayIs(pp, k4);
      PartsKind(SPay(pp, k0), SPay(pp, k1), SPay(pp, k2), SPay(pp, k3), SPay(pp, k4));
    }
  }
}
