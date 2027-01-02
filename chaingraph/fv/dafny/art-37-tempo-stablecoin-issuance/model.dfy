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
const Codes: seq<string> := [
  "AED", "AFN", "ALL", "AMD", "ANG", "AOA", "ARS", "AUD", "AWG", "AZN", "BAM", "BBD", "BDT", "BGN", "BHD", "BIF", "BMD", "BND", "BOB", "BRL", "BSD", "BTN", "BWP", "BYN", "BZD", "CAD", "CDF", "CHF", "CLP", "CNY", "COP", "CRC", "CUP", "CVE", "CZK", "DJF", "DKK", "DOP", "DZD", "EGP", "ERN", "ETB", "EUR", "FJD", "FKP", "GBP", "GEL", "GHS", "GIP", "GMD", "GNF", "GTQ", "GYD", "HKD", "HNL", "HTG", "HUF", "IDR", "ILS", "INR", "IQD", "IRR", "ISK", "JMD", "JOD", "JPY", "KES", "KGS", "KHR", "KMF", "KPW", "KRW", "KWD", "KYD", "KZT", "LAK", "LBP", "LKR", "LRD", "LSL", "LYD", "MAD", "MDL", "MGA", "MKD", "MMK", "MNT", "MOP", "MRU", "MUR", "MVR", "MWK", "MXN", "MYR", "MZN", "NAD", "NGN", "NIO", "NOK", "NPR", "NZD", "OMR", "PAB", "PEN", "PGK", "PHP", "PKR", "PLN", "PYG", "QAR", "RON", "RSD", "RUB", "RWF", "SAR", "SBD", "SCR", "SDG", "SEK", "SGD", "SHP", "SLE", "SOS", "SRD", "SSP", "STN", "SVC", "SYP", "SZL", "THB", "TJS", "TMT", "TND", "TOP", "TRY", "TTD", "TWD", "TZS", "UAH", "UGX", "USD", "UYU", "UZS", "VES", "VND", "VUV", "WST", "XAF", "XCD", "XOF", "XPF", "YER", "ZAR", "ZMW", "ZWG"]

// TypeErr: compute() throws a TypeError. Out: the output_payload.
datatype Out = TypeErr | Out(verdict: str, fail: int, warn: int,
  currency: bool, supply: bool, rbac: bool, burn: bool, yielding: bool, freeze: bool, ofac: bool,
  reserve: bool, pause: bool, missing: seq<str>)

function Get(pp: J, k: string): Opt { Prop(Some(pp), U(k)) }
predicate Nullish(v: Opt) { v.None? || v.v.JNull? }
predicate Flag(pp: J, k: string) { Truthy(Get(pp, k)) }
predicate Filled(v: Opt) { !Nullish(v) && !(v.v.JStr? && !(Trim(v.v.s) != [])) }

// toUpperCase, for every code unit whose upper case is made of A to Z only. Any other
// character has an upper case outside A to Z, so it cannot help a code match.
function UpperUnit(c: int): str {
  if 97 <= c <= 122 then [c - 32] else if c == 223 then U("SS") else if c == 305 then U("I")
  else if c == 383 then U("S") else if c == 64256 then U("FF") else if c == 64257 then U("FI")
  else if c == 64258 then U("FL") else if c == 64259 then U("FFI") else if c == 64260 then U("FFL")
  else if c == 64261 || c == 64262 then U("ST") else [c]
}
function Upper(s: str): str { if |s| == 0 then [] else UpperUnit(s[0]) + Upper(s[1..]) }
predicate IsCode(u: str) { exists i | 0 <= i < |Codes| :: u == U(Codes[i]) }
predicate BadCurrency(pp: J) { var v := Get(pp, "currencyCode"); !Nullish(v) && !v.v.JStr? }
function Currency(pp: J): str {
  var v := Get(pp, "currencyCode"); if !Nullish(v) && v.v.JStr? then Upper(v.v.s) else []
}

// supplyCap > 0 with JavaScript's string-to-number conversion.
predicate Digit(c: int, radix: int) {
  (48 <= c <= 57 && c - 48 < radix) || (radix == 16 && (65 <= c <= 70 || 97 <= c <= 102))
}
predicate AllDigits(s: str, radix: int) { forall i | 0 <= i < |s| :: Digit(s[i], radix) }
predicate NonZero(s: str) { exists i | 0 <= i < |s| :: s[i] != 48 }
function Value(s: str): nat {
  if |s| == 0 then 0 else var d := s[|s| - 1] - 48; 10 * Value(s[..|s| - 1]) + (if 0 <= d <= 9 then d else 0)
}
function Index(s: str, a: int, b: int): nat ensures Index(s, a, b) <= |s| {
  if |s| == 0 || s[0] == a || s[0] == b then 0 else 1 + Index(s[1..], a, b)
}
function Pow10(n: nat): nat { if n == 0 then 1 else 10 * Pow10(n - 1) }
function Pow2(n: nat): nat { if n == 0 then 1 else 2 * Pow2(n - 1) }
// m times 10 to the net, as a double, is above zero (values up to 2 to the -1075 round to zero).
predicate Survives(m: nat, net: int) {
  m != 0 && var top := |NatStr(m)| + net;
  if top <= -324 then false else if top >= -322 then true
  else if net >= 0 then true else m * Pow2(1075) > Pow10(-net)
}
predicate ExponentOk(x: str) {
  var d := if |x| > 0 && (x[0] == 43 || x[0] == 45) then x[1..] else x; |d| > 0 && AllDigits(d, 10)
}
function Exponent(x: str): int {
  if |x| > 0 && x[0] == 45 then -(Value(x[1..]) as int) else if |x| > 0 && x[0] == 43 then Value(x[1..]) else Value(x)
}
predicate DecimalPositive(s: str) {
  var e := Index(s, 101, 69);
  var mant := s[..e];
  var ex := if e < |s| then s[e + 1..] else U("0");
  var p := Index(mant, 46, 46);
  var whole := mant[..p];
  var frac := if p < |mant| then mant[p + 1..] else [];
  AllDigits(whole, 10) && AllDigits(frac, 10) && |whole| + |frac| > 0 && ExponentOk(ex)
  && Survives(Value(whole + frac), Exponent(ex) - |frac|)
}
function Radix(c: int): int {
  if c == 120 || c == 88 then 16 else if c == 111 || c == 79 then 8 else if c == 98 || c == 66 then 2 else 10
}
predicate StrPositive(s: str) {
  var t := Trim(s);
  if t == U("Infinity") || t == U("+Infinity") then true
  else if |t| >= 2 && t[0] == 48 && Radix(t[1]) != 10 then |t| > 2 && AllDigits(t[2..], Radix(t[1])) && NonZero(t[2..])
  else if |t| > 0 && t[0] == 43 then DecimalPositive(t[1..])
  else DecimalPositive(t)
}
predicate BadSupply(pp: J) { var v := Get(pp, "supplyCap"); v.Some? && Throws(v.v) }
predicate SupplyPositive(pp: J) {
  var v := Get(pp, "supplyCap");
  !Nullish(v) && match v.v {
    case JBool(b) => b
    case JNum(r, _) => r > 0.0
    case JStr(s) => StrPositive(s)
    case JArr(_) => StrPositive(ToStr(v.v))
    case _ => false
  }
}

const Required: seq<string> := ["allowlistEnabled", "blocklistEnabled", "freezeEnabled", "ofacEnabled",
  "roleBurnBlocked", "roleIssuer", "rolePause", "yieldEnabled"]
function Missing(pp: J, keys: seq<string>): seq<str> {
  if |keys| == 0 then [] else (if Filled(Get(pp, keys[0])) then [] else [U(keys[0])]) + Missing(pp, keys[1..])
}
function Count(b: bool): int { if b then 1 else 0 }
lemma MissingEmpty(pp: J, keys: seq<string>)
  ensures |Missing(pp, keys)| == 0 <==> forall i | 0 <= i < |keys| :: Filled(Get(pp, keys[i]))
  ensures |Missing(pp, keys)| <= |keys|
{
  if |keys| > 0 {
    MissingEmpty(pp, keys[1..]);
    assert forall i | 0 <= i < |keys[1..]| :: keys[1..][i] == keys[i + 1];
  }
}

method TwinCompute(pp: J) returns (o: Out)
  ensures o.TypeErr? <==> BadCurrency(pp) || BadSupply(pp)
  ensures o.Out? ==> (o.currency <==> IsCode(Currency(pp)))
  ensures o.Out? ==> (o.supply <==> SupplyPositive(pp))
  ensures o.Out? && Get(pp, "supplyCap").Some? && Get(pp, "supplyCap").v.JNum? ==> (o.supply <==> Get(pp, "supplyCap").v.r > 0.0)
  ensures o.Out? && Nullish(Get(pp, "supplyCap")) ==> !o.supply
  ensures o.Out? ==> (o.rbac <==> Flag(pp, "roleIssuer") && Flag(pp, "rolePause"))
  ensures o.Out? ==> (o.burn <==> !Flag(pp, "roleBurnBlocked"))
  ensures o.Out? ==> (o.yielding <==> Flag(pp, "yieldEnabled"))
  ensures o.Out? ==> (o.freeze <==> Flag(pp, "freezeEnabled"))
  ensures o.Out? ==> (o.ofac <==> Flag(pp, "ofacEnabled"))
  ensures o.Out? ==> o.reserve && (o.pause <==> Flag(pp, "rolePause"))
  ensures o.Out? ==> o.fail == Count(!o.currency) + Count(!o.supply) + Count(!o.rbac) + Count(!o.freeze) + Count(!o.ofac)
  ensures o.Out? ==> o.warn == Count(o.burn) + Count(o.yielding) + Count(!o.pause)
  ensures o.Out? ==> (|o.missing| == 0 <==> forall i | 0 <= i < |Required| :: Filled(Get(pp, Required[i])))
  ensures o.Out? ==> |o.missing| <= 8
  ensures o.Out? ==> (o.verdict == U("INDETERMINATE") <==> |o.missing| > 0)
  ensures o.Out? ==> (o.verdict == U("FAIL") <==> |o.missing| == 0 && o.fail > 0)
  ensures o.Out? ==> (o.verdict == U("WARN") <==> |o.missing| == 0 && o.fail == 0 && o.warn > 0)
  ensures o.Out? ==> (o.verdict == U("PASS") <==> |o.missing| == 0 && o.fail == 0 && o.warn == 0)
{
  hide IsCode, SupplyPositive, BadSupply, Upper, Trim, Get, Truthy, Filled;
  if BadCurrency(pp) || BadSupply(pp) { return TypeErr; }
  var currency := IsCode(Currency(pp));
  var supply := SupplyPositive(pp);
  assert Get(pp, "supplyCap").Some? && Get(pp, "supplyCap").v.JNum? ==> (supply <==> Get(pp, "supplyCap").v.r > 0.0) by { reveal SupplyPositive; }
  assert Nullish(Get(pp, "supplyCap")) ==> !supply by { reveal SupplyPositive; }
  var rbac := Flag(pp, "roleIssuer") && Flag(pp, "rolePause");
  var burn := !Flag(pp, "roleBurnBlocked");
  var yielding := Flag(pp, "yieldEnabled");
  var freeze := Flag(pp, "freezeEnabled");
  var ofac := Flag(pp, "ofacEnabled");
  var pause := Flag(pp, "rolePause");
  var fail := Count(!currency) + Count(!supply) + Count(!rbac) + Count(!freeze) + Count(!ofac);
  var warn := Count(burn) + Count(yielding) + Count(!pause);
  var missing := Missing(pp, Required);
  MissingEmpty(pp, Required);
  var verdict := if |missing| > 0 then U("INDETERMINATE") else if fail > 0 then U("FAIL") else if warn > 0 then U("WARN") else U("PASS");
  assert U("INDETERMINATE")[0] == 73 && U("FAIL")[0] == 70 && U("WARN")[0] == 87 && U("PASS")[0] == 80;
  o := Out(verdict, fail, warn, currency, supply, rbac, burn, yielding, freeze, ofac, true, pause, missing);
}

method AssertSpec(pp: J) {
  hide *;
  var o := TwinCompute(pp);
  assert o.TypeErr? <==> BadCurrency(pp) || BadSupply(pp);
  assert o.Out? ==> (o.currency <==> IsCode(Currency(pp)));
  assert o.Out? ==> (o.supply <==> SupplyPositive(pp));
  assert o.Out? && Get(pp, "supplyCap").Some? && Get(pp, "supplyCap").v.JNum? ==> (o.supply <==> Get(pp, "supplyCap").v.r > 0.0);
  assert o.Out? && Nullish(Get(pp, "supplyCap")) ==> !o.supply;
  assert o.Out? ==> (o.rbac <==> Flag(pp, "roleIssuer") && Flag(pp, "rolePause"));
  assert o.Out? ==> (o.burn <==> !Flag(pp, "roleBurnBlocked"));
  assert o.Out? ==> (o.yielding <==> Flag(pp, "yieldEnabled"));
  assert o.Out? ==> (o.freeze <==> Flag(pp, "freezeEnabled"));
  assert o.Out? ==> (o.ofac <==> Flag(pp, "ofacEnabled"));
  assert o.Out? ==> o.reserve && (o.pause <==> Flag(pp, "rolePause"));
  assert o.Out? ==> o.fail == Count(!o.currency) + Count(!o.supply) + Count(!o.rbac) + Count(!o.freeze) + Count(!o.ofac);
  assert o.Out? ==> o.warn == Count(o.burn) + Count(o.yielding) + Count(!o.pause);
  assert o.Out? ==> (|o.missing| == 0 <==> forall i | 0 <= i < |Required| :: Filled(Get(pp, Required[i])));
  assert o.Out? ==> |o.missing| <= 8;
  assert o.Out? ==> (o.verdict == U("INDETERMINATE") <==> |o.missing| > 0);
  assert o.Out? ==> (o.verdict == U("FAIL") <==> |o.missing| == 0 && o.fail > 0);
  assert o.Out? ==> (o.verdict == U("WARN") <==> |o.missing| == 0 && o.fail == 0 && o.warn > 0);
  assert o.Out? ==> (o.verdict == U("PASS") <==> |o.missing| == 0 && o.fail == 0 && o.warn == 0);
}

lemma NegativeTextIsNotPositive()
  ensures !DecimalPositive(U("-1"))
{
  assert Index(U("-1"), 101, 69) == 2;
  assert U("-1")[..2] == U("-1");
  assert Index(U("-1"), 46, 46) == 2;
  assert !Digit(U("-1")[0], 10);
}

lemma DottedIUpperCasesToI()
  ensures Upper([305]) == U("I")
{
  assert [305][1..] == [];
}
