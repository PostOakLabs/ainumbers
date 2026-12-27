// Model of a stateless payment authorization gate.
// Text is a sequence of UTF-16 code units. A JSON number carries its exact value and the text JavaScript prints for it.
type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(ks: seq<str>, vs: seq<J>) | JNaN | JPosInf | JNegInf
datatype Opt = None | Some(v: J)
// Output values, converted to JavaScript by the driver.
datatype O = ONull | OBool(b: bool) | OInt(i: int) | OReal(r: real) | OStr(s: str) | OArr(a: seq<O>) | OObj(o: seq<(str, O)>) | ONaN | OInf | ONegInf

function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function PairSeq(ks: seq<str>, vs: seq<J>): seq<(str, J)> { seq(|ks|, i requires 0 <= i < |ks| => (ks[i], if i < |vs| then vs[i] else JNull)) }
function ObjOf(ps: seq<(str, J)>): J { JObj(seq(|ps|, i requires 0 <= i < |ps| => ps[i].0), seq(|ps|, i requires 0 <= i < |ps| => ps[i].1)) }
function ObjPairs(v: J): seq<(str, J)> { match v case JObj(ks, vs) => PairSeq(ks, vs) case _ => [] }

function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
lemma UInj(a: string, b: string)
  ensures U(a) == U(b) <==> a == b
{
  if U(a) == U(b) {
    assert |U(a)| == |a| && |U(b)| == |b|;
    forall i | 0 <= i < |a| ensures a[i] == b[i] {
      assert U(a)[i] == a[i] as int;
      assert U(b)[i] == b[i] as int;
    }
  }
}
lemma Neq(a: string, b: string) ensures a != b ==> U(a) != U(b) { UInj(a, b); }
lemma FindAt(m: seq<(str, J)>, k: str, j: int)
  requires 0 <= j < |m| && m[j].0 == k && forall i | 0 <= i < j :: m[i].0 != k
  ensures Find(m, k) == Some(m[j].1)
  decreases j
{
  if j == 0 {
    assert Find(m, k) == Some(m[0].1);
  } else {
    assert m[0].0 != k;
    FindAt(m[1..], k, j - 1);
    assert m[1..][j-1] == m[j];
  }
}
lemma FindNone(m: seq<(str, J)>, k: str)
  requires forall i | 0 <= i < |m| :: m[i].0 != k
  ensures Find(m, k) == None
{
  if |m| > 0 {
    FindNone(m[1..], k);
  }
}
function Prop(v: Opt, k: str): Opt { if v.Some? && v.v.JObj? then Find(ObjPairs(v.v), k) else None }

function ToStr(v: J): str {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JStr(s) => s
  case JArr(a) => U("")
  case JObj(_, _) => U("[object Object]")
  case JNaN => U("NaN")
  case JPosInf => U("Infinity")
  case JNegInf => U("-Infinity")
}

function ToOVals(ks: seq<str>, vs: seq<J>): seq<(str, O)> decreases vs {
  if |vs| == 0 || |ks| == 0 then [] else [(ks[0], ToO(vs[0]))] + ToOVals(ks[1..], vs[1..])
}
opaque function ToO(v: J): O {
  match v
  case JNull => ONull
  case JBool(b) => OBool(b)
  case JNum(r, _) => OReal(r)
  case JStr(s) => OStr(s)
  case JArr(a) => OArr(seq(|a|, i requires 0 <= i < |a| => ToO(a[i])))
  case JObj(ks, vs) => OObj(ToOVals(ks, vs))
  case JNaN => ONaN
  case JPosInf => OInf
  case JNegInf => ONegInf
}

// Strict JavaScript equality between two JSON values (objects and arrays never equal each other here).
function JE(a: J, b: J): bool {
  match a
  case JNull => b.JNull?
  case JBool(x) => b.JBool? && b.b == x
  case JNum(r, _) => b.JNum? && b.r == r
  case JStr(s) => b.JStr? && b.s == s
  case JArr(_) => false
  case JObj(_, _) => false
  case JNaN => false
  case JPosInf => b.JPosInf?
  case JNegInf => b.JNegInf?
}

function Field(v: J, k: string): J {
  match v
  case JObj(ks, vs) => var f := Find(PairSeq(ks, vs), U(k)); if f.Some? then f.v else JNull
  case _ => JNull
}

function ParamsJ(pp: Opt): J { if pp.Some? && (pp.v.JObj? || pp.v.JArr?) then pp.v else ObjOf([]) }
function PField(pp: Opt, k: string): J { Field(ParamsJ(pp), k) }

function Mandate(pp: Opt): J { PField(pp, "mandate") }
function Request(pp: Opt): J { PField(pp, "request") }
function MF(pp: Opt, k: string): J { Field(Mandate(pp), k) }
function RF(pp: Opt, k: string): J { Field(Request(pp), k) }
function ExtOf(pp: Opt): J { var e := PField(pp, "extensions"); if e.JObj? then e else ObjOf([]) }
function EF(pp: Opt, k: string): J { Field(ExtOf(pp), k) }

function MapO<T>(f: T -> O, s: seq<T>): seq<O> { seq(|s|, i requires 0 <= i < |s| => f(s[i])) }
function Join(parts: seq<str>, sep: str): str {
  if |parts| == 0 then [] else if |parts| == 1 then parts[0] else parts[0] + sep + Join(parts[1..], sep)
}

// ---- JSON text for strings and arbitrary values (used only for one reason message) ----
function CmpStr(a: str, b: str): int decreases |a| + |b| {
  if |a| == 0 && |b| == 0 then 0
  else if |a| == 0 then -1
  else if |b| == 0 then 1
  else if a[0] < b[0] then -1
  else if a[0] > b[0] then 1
  else CmpStr(a[1..], b[1..])
}
function StrLeq(a: str, b: str): bool { CmpStr(a, b) <= 0 }

function HexDigit(n: int): int { if n < 10 then 48 + n else 87 + n }
function Hex4(c: int): str { [92, 117, HexDigit((c / 4096) % 16), HexDigit((c / 256) % 16), HexDigit((c / 16) % 16), HexDigit(c % 16)] }

function EscFrom(s: str, i: int): str requires 0 <= i decreases |s| - i {
  if i >= |s| then [] else
  var c := s[i];
  if c == 34 then [92, 34] + EscFrom(s, i + 1)
  else if c == 92 then [92, 92] + EscFrom(s, i + 1)
  else if c == 8 then [92, 98] + EscFrom(s, i + 1)
  else if c == 9 then [92, 116] + EscFrom(s, i + 1)
  else if c == 10 then [92, 110] + EscFrom(s, i + 1)
  else if c == 12 then [92, 102] + EscFrom(s, i + 1)
  else if c == 13 then [92, 114] + EscFrom(s, i + 1)
  else if c < 32 then Hex4(c) + EscFrom(s, i + 1)
  else if 55296 <= c <= 56319 && i + 1 < |s| && 56320 <= s[i + 1] <= 57343 then [c, s[i + 1]] + EscFrom(s, i + 2)
  else if 55296 <= c <= 57343 then Hex4(c) + EscFrom(s, i + 1)
  else [c] + EscFrom(s, i + 1)
}
function JsonStrLit(s: str): str { [34] + EscFrom(s, 0) + [34] }
function JsonStrArr(a: seq<J>): str {
  Join(seq(|a|, i requires 0 <= i < |a| => JsonStr(a[i])), U(","))
}
function JsonStrObj(ks: seq<str>, vs: seq<J>): str decreases vs {
  if |vs| == 0 || |ks| == 0 then []
  else JsonStrLit(ks[0]) + U(":") + JsonStr(vs[0]) + (if |vs| > 1 && |ks| > 1 then U(",") + JsonStrObj(ks[1..], vs[1..]) else [])
}
opaque function JsonStr(v: J): str {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JStr(s) => JsonStrLit(s)
  case JArr(a) => U("[") + JsonStrArr(a) + U("]")
  case JObj(ks, vs) => U("{") + JsonStrObj(ks, vs) + U("}")
  case JNaN => U("null")
  case JPosInf => U("null")
  case JNegInf => U("null")
}

// ---- canonical form (object keys sorted by code unit) ----
function Insert(p: (str, J), s: seq<(str, J)>): seq<(str, J)> decreases |s| {
  if |s| == 0 then [p] else if StrLeq(p.0, s[0].0) then [p] + s else [s[0]] + Insert(p, s[1..])
}
function SortP(s: seq<(str, J)>): seq<(str, J)> decreases |s| {
  if |s| == 0 then [] else Insert(s[0], SortP(s[1..]))
}
function InsertO(p: (str, O), s: seq<(str, O)>): seq<(str, O)> decreases |s| {
  if |s| == 0 then [p] else if StrLeq(p.0, s[0].0) then [p] + s else [s[0]] + InsertO(p, s[1..])
}
function SortO(s: seq<(str, O)>): seq<(str, O)> decreases |s| {
  if |s| == 0 then [] else InsertO(s[0], SortO(s[1..]))
}
function CanonVals(ks: seq<str>, vs: seq<J>): seq<(str, O)> decreases vs {
  if |vs| == 0 || |ks| == 0 then [] else [(ks[0], Canon(vs[0]))] + CanonVals(ks[1..], vs[1..])
}
opaque function Canon(v: J): O {
  match v
  case JNull => ONull
  case JBool(b) => OBool(b)
  case JNum(r, _) => OReal(r)
  case JStr(s) => OStr(s)
  case JArr(a) => OArr(seq(|a|, i requires 0 <= i < |a| => Canon(a[i])))
  case JObj(ks, vs) => OObj(SortO(CanonVals(ks, vs)))
  case JNaN => ONaN
  case JPosInf => OInf
  case JNegInf => ONegInf
}

// ---- I-JSON safety of a value that is hashed (finite numbers, safe integers) ----
function IsIntegerR(r: real): bool { r.Floor as real == r }
function AllIJson(a: seq<J>): bool { if |a| == 0 then true else IJsonOk(a[0]) && AllIJson(a[1..]) }
function IJsonOk(v: J): bool {
  match v
  case JNull => true
  case JBool(_) => true
  case JStr(_) => true
  case JArr(a) => AllIJson(a)
  case JObj(ks, vs) => AllIJson(vs)
  case JNaN => false
  case JPosInf => false
  case JNegInf => false
  case JNum(r, _) => !(IsIntegerR(r) && (r > 9007199254740991.0 || r < -9007199254740991.0))
}

// ---- UTC timestamps ----
datatype IsoOpt = NoIso | Iso(epoch: int)
function IsDigit(c: int): bool { 48 <= c <= 57 }
function Num2At(s: str, i: int): int requires 0 <= i && i + 1 < |s| { (s[i] - 48) * 10 + (s[i + 1] - 48) }
function FlDiv(a: int, b: int): int requires b > 0 { if a >= 0 then a / b else -((-a + b - 1) / b) }
function DaysFromCivil(y: int, m: int, d: int): int {
  var yy := if m <= 2 then y - 1 else y;
  var era := FlDiv(yy, 400);
  var yoe := yy - era * 400;
  var doy := FlDiv(153 * (m + (if m > 2 then -3 else 9)) + 2, 5) + d - 1;
  var doe := yoe * 365 + FlDiv(yoe, 4) - FlDiv(yoe, 100) + doy;
  era * 146097 + doe - 719468
}
function ParseIsoStr(s: str): IsoOpt {
  if |s| != 20 then NoIso
  else if !(IsDigit(s[0]) && IsDigit(s[1]) && IsDigit(s[2]) && IsDigit(s[3]) && s[4] == 45 && IsDigit(s[5]) && IsDigit(s[6])
    && s[7] == 45 && IsDigit(s[8]) && IsDigit(s[9]) && s[10] == 84 && IsDigit(s[11]) && IsDigit(s[12]) && s[13] == 58
    && IsDigit(s[14]) && IsDigit(s[15]) && s[16] == 58 && IsDigit(s[17]) && IsDigit(s[18]) && s[19] == 90) then NoIso
  else
    var y := (s[0] - 48) * 1000 + (s[1] - 48) * 100 + (s[2] - 48) * 10 + (s[3] - 48);
    var mo := Num2At(s, 5); var d := Num2At(s, 8); var h := Num2At(s, 11); var mi := Num2At(s, 14); var se := Num2At(s, 17);
    if mo < 1 || mo > 12 || d < 1 then NoIso
    else
      var leap := (y % 4 == 0 && y % 100 != 0) || y % 400 == 0;
      var dim := if mo == 2 then (if leap then 29 else 28) else if mo == 4 || mo == 6 || mo == 9 || mo == 11 then 30 else 31;
      if d > dim || h > 23 || mi > 59 || se > 59 then NoIso
      else Iso(DaysFromCivil(y, mo, d) * 86400 + h * 3600 + mi * 60 + se)
}
function ParseIsoJ(v: J): IsoOpt { match v case JStr(s) => ParseIsoStr(s) case _ => NoIso }
function IsIsoOK(v: J): bool { match ParseIsoJ(v) case Iso(_) => true case NoIso => false }
function EpochJ(v: J): int { match ParseIsoJ(v) case Iso(e) => e case NoIso => 0 }
function AsOf(pp: Opt): int { EpochJ(PField(pp, "as_of")) }

function NatStr(n: int): str decreases if n < 10 then 0 else n {
  if n < 10 then (if n < 0 then [] else [48 + n]) else NatStr(n / 10) + [48 + n % 10]
}
function PadLeft(s: str, w: int): str decreases if w - |s| < 0 then 0 else w - |s| {
  if |s| >= w then s else PadLeft([48] + s, w)
}
function Pad4(n: int): str { PadLeft(NatStr(n), 4) }
function Pad2(n: int): str { PadLeft(NatStr(n), 2) }
function CivilY(z: int): int {
  var z2 := z + 719468;
  var era := FlDiv(z2, 146097);
  var doe := z2 - era * 146097;
  var yoe := FlDiv(doe - FlDiv(doe, 1460) + FlDiv(doe, 36524) - FlDiv(doe, 146096), 365);
  var y := yoe + era * 400;
  var doy := doe - (365 * yoe + FlDiv(yoe, 4) - FlDiv(yoe, 100));
  var mp := FlDiv(5 * doy + 2, 153);
  var m := mp + (if mp < 10 then 3 else -9);
  if m <= 2 then y + 1 else y
}
function CivilM(z: int): int {
  var z2 := z + 719468;
  var era := FlDiv(z2, 146097);
  var doe := z2 - era * 146097;
  var yoe := FlDiv(doe - FlDiv(doe, 1460) + FlDiv(doe, 36524) - FlDiv(doe, 146096), 365);
  var doy := doe - (365 * yoe + FlDiv(yoe, 4) - FlDiv(yoe, 100));
  var mp := FlDiv(5 * doy + 2, 153);
  mp + (if mp < 10 then 3 else -9)
}
function CivilD(z: int): int {
  var z2 := z + 719468;
  var era := FlDiv(z2, 146097);
  var doe := z2 - era * 146097;
  var yoe := FlDiv(doe - FlDiv(doe, 1460) + FlDiv(doe, 36524) - FlDiv(doe, 146096), 365);
  var doy := doe - (365 * yoe + FlDiv(yoe, 4) - FlDiv(yoe, 100));
  var mp := FlDiv(5 * doy + 2, 153);
  doy - FlDiv(153 * mp + 2, 5) + 1
}
function IsoFromEpoch(epoch: int): str {
  var days := FlDiv(epoch, 86400);
  var rem := epoch - days * 86400;
  var y := CivilY(days); var m := CivilM(days); var d := CivilD(days);
  var h := FlDiv(rem, 3600);
  var rem2 := rem - h * 3600;
  var mi := FlDiv(rem2, 60);
  var s := rem2 - mi * 60;
  Pad4(y) + U("-") + Pad2(m) + U("-") + Pad2(d) + U("T") + Pad2(h) + U(":") + Pad2(mi) + U(":") + Pad2(s) + U("Z")
}

// ---- minor-unit exponents and cap conversion ----
function Exp0(): seq<str> { [U("BIF"), U("CLP"), U("DJF"), U("GNF"), U("ISK"), U("JPY"), U("KMF"), U("KRW"), U("PYG"), U("RWF"), U("UGX"), U("UYI"), U("VND"), U("VUV"), U("XAF"), U("XOF"), U("XPF")] }
function Exp3(): seq<str> { [U("BHD"), U("IQD"), U("JOD"), U("KWD"), U("LYD"), U("OMR"), U("TND")] }
function Exp2(): seq<str> { [U("AED"), U("AFN"), U("ALL"), U("AMD"), U("ANG"), U("AOA"), U("ARS"), U("AUD"), U("AWG"), U("AZN"), U("BAM"), U("BBD"), U("BDT"), U("BGN"), U("BMD"), U("BND"), U("BOB"), U("BRL"), U("BSD"), U("BTN"), U("BWP"), U("BYN"), U("BZD"), U("CAD"), U("CDF"), U("CHF"), U("CNY"), U("COP"), U("CRC"), U("CUP"), U("CVE"), U("CZK"), U("DKK"), U("DOP"), U("DZD"), U("EGP"), U("ERN"), U("ETB"), U("EUR"), U("FJD"), U("FKP"), U("GBP"), U("GEL"), U("GHS"), U("GIP"), U("GMD"), U("GTQ"), U("GYD"), U("HKD"), U("HNL"), U("HRK"), U("HTG"), U("HUF"), U("IDR"), U("ILS"), U("INR"), U("JMD"), U("KES"), U("KGS"), U("KHR"), U("KYD"), U("KZT"), U("LAK"), U("LBP"), U("LKR"), U("LRD"), U("LSL"), U("MAD"), U("MDL"), U("MGA"), U("MKD"), U("MMK"), U("MNT"), U("MOP"), U("MRU"), U("MUR"), U("MVR"), U("MWK"), U("MXN"), U("MYR"), U("MZN"), U("NAD"), U("NGN"), U("NIO"), U("NOK"), U("NPR"), U("NZD"), U("PAB"), U("PEN"), U("PGK"), U("PHP"), U("PKR"), U("PLN"), U("PRB"), U("QAR"), U("RON"), U("RSD"), U("RUB"), U("SAR"), U("SBD"), U("SCR"), U("SDG"), U("SEK"), U("SGD"), U("SHP"), U("SLE"), U("SOS"), U("SRD"), U("SSP"), U("STN"), U("SVC"), U("SYP"), U("SZL"), U("THB"), U("TJS"), U("TMT"), U("TOP"), U("TRY"), U("TTD"), U("TWD"), U("TZS"), U("UAH"), U("USD"), U("UYU"), U("UZS"), U("VES"), U("WST"), U("XCD"), U("YER"), U("ZAR"), U("ZMW"), U("ZWL")] }
function InStrs(s: str, l: seq<str>): bool decreases |l| { if |l| == 0 then false else if s == l[0] then true else InStrs(s, l[1..]) }
function Upper3(s: str): bool { |s| == 3 && 65 <= s[0] <= 90 && 65 <= s[1] <= 90 && 65 <= s[2] <= 90 }
function MinorExponent(ccy: J): int {
  match ccy
  case JStr(s) => if !Upper3(s) then -1 else if InStrs(s, Exp0()) then 0 else if InStrs(s, Exp3()) then 3 else if InStrs(s, Exp2()) then 2 else -1
  case _ => -1
}

datatype OptInt = NoInt | SomeInt(i: int)
function AllDigits(s: str): bool decreases |s| { if |s| == 0 then true else 48 <= s[0] <= 57 && AllDigits(s[1..]) }
function AllDigitsFrom(s: str, i: int): bool requires 0 <= i decreases |s| - i { if i >= |s| then true else 48 <= s[i] <= 57 && AllDigitsFrom(s, i + 1) }
function DecimalShape(s: str): bool {
  if |s| == 0 then false else
  var dot := IndexOfDot(s, 0);
  if dot < 0 then AllDigits(s) else
  dot > 0 && dot + 1 < |s| && AllDigits(s[..dot]) && AllDigitsFrom(s, dot + 1)
}
function IndexOfDot(s: str, i: int): int requires 0 <= i decreases |s| - i { if i >= |s| then -1 else if s[i] == 46 then i else IndexOfDot(s, i + 1) }
function FracPad(f: str, exp: int): str decreases if exp - |f| < 0 then 0 else exp - |f| { if |f| >= exp then f else FracPad(f + [48], exp) }
function ValDigits(s: str, i: int): int requires 0 <= i decreases |s| - i { if i >= |s| then 0 else (s[i] - 48) * Pow10(|s| - 1 - i) + ValDigits(s, i + 1) }
function Pow10(n: int): int decreases n { if n <= 0 then 1 else 10 * Pow10(n - 1) }
function MajorToMinor(s: str, exp: int): OptInt {
  if !DecimalShape(s) then NoInt else
  var dot := IndexOfDot(s, 0);
  var ip := if dot < 0 then s else s[..dot];
  var fp := if dot < 0 then [] else s[dot + 1..];
  if |fp| > exp then NoInt else
  var digits := ip + FracPad(fp, exp);
  if |digits| > 15 then NoInt else SomeInt(ValDigits(digits, 0))
}
function MajorToMinorJ(v: J, exp: int): OptInt { match v case JStr(s) => MajorToMinor(s, exp) case _ => NoInt }

function NumReal(v: J): real { match v case JNum(r, _) => r case _ => 0.0 }
function RInt(r: real): int { r.Floor }
function IntR(i: int): real { i as real }
function IsIntVal(v: J): bool { match v case JNum(r, _) => IsIntegerR(r) case _ => false }
function IsPosIntVal(v: J): bool { match v case JNum(r, _) => IsIntegerR(r) && r > 0.0 case _ => false }
function IsNonNegIntVal(v: J): bool { match v case JNum(r, _) => IsIntegerR(r) && r >= 0.0 case _ => false }
function AllStrArr(a: seq<J>): bool decreases |a| { if |a| == 0 then true else a[0].JStr? && AllStrArr(a[1..]) }
function MemberR(a: seq<J>, x: J): bool decreases |a| { if |a| == 0 then false else JE(a[0], x) || MemberR(a[1..], x) }

// ---- reason codes and texts ----
datatype Reason = Reason(code: str, text: str)
const DETAIL: str := U("mode must be 'authorize' or 'verify_commit'.")
const SCOPE: str := U("The authorization is bound to the exact request digest and mandate digest and is single-use by design: the payment rail enforces single use through the nonce (pass authorization_id as the rail nonce, 0x-prefixed 32-byte hex), not this stateless node. Budget state is caller-supplied (spent_minor). The mandate signature is not verified here.")
const RA_ASOF: Reason := Reason(U("TIMESTAMP_INVALID"), U("as_of must be a UTC timestamp formatted YYYY-MM-DDTHH:MM:SS and ending in Z."))
const RA_MANDATE: Reason := Reason(U("REFUSED_BAD_MANDATE"), U("mandate must be an object with the mandate fields."))
const RA_REQUEST: Reason := Reason(U("REFUSED_BAD_REQUEST"), U("request must be an object with the proposed payment fields."))
const RA_EXT_OBJ: Reason := Reason(U("EXTENSIONS_INVALID"), U("extensions must be an object."))
const RA_EXT_REVOKED: Reason := Reason(U("EXTENSIONS_INVALID"), U("extensions.revoked_at must be null or a UTC timestamp formatted YYYY-MM-DDTHH:MM:SS and ending in Z."))
function ExtBad(f: string): Reason { Reason(U("EXTENSIONS_INVALID"), U("extensions.") + U(f) + U(" has the wrong type.")) }
const RA_ISSUED: Reason := Reason(U("TIMESTAMP_INVALID"), U("mandate.issued_at must be a UTC timestamp formatted YYYY-MM-DDTHH:MM:SS and ending in Z."))
const RA_EXPIRES: Reason := Reason(U("TIMESTAMP_INVALID"), U("mandate.expires_at must be a UTC timestamp formatted YYYY-MM-DDTHH:MM:SS and ending in Z."))
const RA_TTL: Reason := Reason(U("TTL_INVALID"), U("ttl_seconds must be an integer; the window is 1 to 900 seconds, clipped to the mandate expiry."))
const RW_AMOUNT: Reason := Reason(U("AMOUNT_INVALID"), U("request.amount_minor must be an integer greater than zero."))
const RW_REVOKED: Reason := Reason(U("MANDATE_REVOKED"), U("the mandate carries a revocation timestamp at or before as_of."))
const RW_NYV: Reason := Reason(U("NOT_YET_VALID"), U("as_of is before the mandate issue time."))
const RW_EXPIRED: Reason := Reason(U("EXPIRED"), U("as_of is at or after the mandate expiry."))
const RW_CURRENCY: Reason := Reason(U("CURRENCY_MISMATCH"), U("the mandate currency and the request currency differ."))
const RW_PAYER: Reason := Reason(U("PAYER_MISMATCH"), U("the request payer differs from the payer the mandate names."))
const RW_PAYEE: Reason := Reason(U("PAYEE_NOT_COVERED"), U("the request payee is not covered by the mandate payee and the verified payee list."))
function RCurUnknown(ccy: J): Reason {
  Reason(U("CURRENCY_EXPONENT_UNKNOWN"), U("the mandate currency ") + JsonStr(ccy) + U(" has no known minor-unit exponent; the per-payment cap cannot be evaluated."))
}
const RW_MAXAMT: Reason := Reason(U("MAX_AMOUNT_INVALID"), U("mandate.max_amount must be a decimal string in major currency units convertible to integer minor units without rounding."))
const RW_OVERCAP: Reason := Reason(U("OVER_PER_PAYMENT_CAP"), U("the requested amount exceeds the per-payment cap."))
const RW_BUDGET: Reason := Reason(U("OVER_BUDGET"), U("spent plus the requested amount exceeds the declared total budget."))
const RW_RAIL_LIST: Reason := Reason(U("RAIL_NOT_ALLOWED"), U("the request rail is not in the allowed rail list."))
const RW_RAIL_ABSENT: Reason := Reason(U("RAIL_NOT_ALLOWED"), U("no allowed rail list is declared, and an absent allowlist allows no rail."))
const RV_ASOF: Reason := Reason(U("TIMESTAMP_INVALID"), U("as_of must be a UTC timestamp formatted YYYY-MM-DDTHH:MM:SS and ending in Z."))
const RV_BADAUTH: Reason := Reason(U("REFUSED_BAD_AUTHORIZATION"), U("authorization must be the object this node issued on authorize."))
const RV_BADREQ: Reason := Reason(U("REFUSED_BAD_REQUEST"), U("request must be the object being committed."))
const RV_TS: Reason := Reason(U("TIMESTAMP_INVALID"), U("authorization.not_before and authorization.not_after must be UTC timestamps formatted YYYY-MM-DDTHH:MM:SS and ending in Z."))
const RV_AUTHID: Reason := Reason(U("AUTHORIZATION_ID_MISMATCH"), U("the authorization id does not match a recomputation from the presented authorization fields."))
const RV_DIGEST: Reason := Reason(U("DIGEST_MISMATCH"), U("the committed request differs from the authorized request."))
const RV_OP: Reason := Reason(U("OPERATION_MISMATCH"), U("the authorization operation is not 'pay'."))
const RV_NYV: Reason := Reason(U("NOT_YET_VALID"), U("as_of is before the authorization window opens."))
const RV_EXP: Reason := Reason(U("AUTHORIZATION_EXPIRED"), U("as_of is at or after the authorization window closes."))

// ---- shape checks ----
datatype ExtRes = ExtOk(ext: J) | ExtErr(r: Reason)
function ExtReason(pp: Opt): Reason { match CheckExt(pp) case ExtErr(r) => r case ExtOk(_) => RA_EXT_OBJ }
predicate ExtPass(pp: Opt) { match CheckExt(pp) case ExtOk(_) => true case ExtErr(_) => false }
function CheckExt(pp: Opt): ExtRes {
  var v := PField(pp, "extensions");
  if v.JNull? then ExtOk(ObjOf([]))
  else if !v.JObj? then ExtErr(RA_EXT_OBJ)
  else
    var rv := Field(v, "revoked_at");
    if !rv.JNull? && !IsIsoOK(rv) then ExtErr(RA_EXT_REVOKED)
    else
    var tb := Field(v, "total_budget_minor");
    if !tb.JNull? && !IsNonNegIntVal(tb) then ExtErr(ExtBad("total_budget_minor"))
    else
    var sp := Field(v, "spent_minor");
    if !sp.JNull? && !IsNonNegIntVal(sp) then ExtErr(ExtBad("spent_minor"))
    else
    var ar := Field(v, "allowed_rails");
    if !ar.JNull? && !(ar.JArr? && AllStrArr(ar.a)) then ExtErr(ExtBad("allowed_rails"))
    else
    var vp := Field(v, "verified_payees");
    if !vp.JNull? && !(vp.JArr? && AllStrArr(vp.a)) then ExtErr(ExtBad("verified_payees"))
    else ExtOk(v)
}

datatype TimeOpt = NoTime | BadTime | AtTime(t: int)
function TimeField(o: J, k: string): TimeOpt {
  var v := Field(o, k);
  if v.JNull? then NoTime else
  match ParseIsoJ(v) {
    case NoIso => BadTime
    case Iso(e) => AtTime(e)
  }
}
function HasT(t: TimeOpt): bool { match t case AtTime(_) => true case _ => false }
function TV(t: TimeOpt): int { match t case AtTime(e) => e case _ => 0 }
function IsBad(t: TimeOpt): bool { match t case BadTime => true case _ => false }
function TI(pp: Opt): TimeOpt { TimeField(Mandate(pp), "issued_at") }
function TE(pp: Opt): TimeOpt { TimeField(Mandate(pp), "expires_at") }
function TR(pp: Opt): TimeOpt { TimeField(ExtOf(pp), "revoked_at") }

predicate ModeA(pp: Opt) { JE(PField(pp, "mode"), JStr(U("authorize"))) }
predicate ModeV(pp: Opt) { JE(PField(pp, "mode"), JStr(U("verify_commit"))) }

// ---- the ten rules, each as a condition on the input ----
predicate AmtBad(pp: Opt) { !IsPosIntVal(RF(pp, "amount_minor")) }
predicate RevokedNow(pp: Opt) { var t := TR(pp); HasT(t) && TV(t) <= AsOf(pp) }
predicate IssuedLate(pp: Opt) { var t := TI(pp); HasT(t) && AsOf(pp) < TV(t) }
predicate ExpiredNow(pp: Opt) { var t := TE(pp); HasT(t) && AsOf(pp) >= TV(t) }
predicate CurrencyDiff(pp: Opt) { !JE(MF(pp, "currency"), RF(pp, "currency")) }
predicate PayerDiff(pp: Opt) { var mp := MF(pp, "payer_ref"); mp.JStr? && |mp.s| > 0 && !JE(mp, RF(pp, "payer_ref")) }
predicate PayeeBad(pp: Opt) {
  var mp := MF(pp, "payee_ref");
  var vp := EF(pp, "verified_payees");
  (mp.JStr? && |mp.s| > 0 && !JE(mp, RF(pp, "payee_ref")))
  || (vp.JArr? && !MemberR(vp.a, RF(pp, "payee_ref")))
}
function ExpOf(pp: Opt): int { MinorExponent(MF(pp, "currency")) }
function CapOf(pp: Opt): OptInt {
  var m := MF(pp, "max_amount");
  var e := ExpOf(pp);
  if m.JNull? || e < 0 then NoInt else MajorToMinorJ(m, e)
}
predicate CapUnknown(pp: Opt) { var m := MF(pp, "max_amount"); !m.JNull? && ExpOf(pp) < 0 }
predicate MaxBad(pp: Opt) { var m := MF(pp, "max_amount"); var c := CapOf(pp); !m.JNull? && ExpOf(pp) >= 0 && c.NoInt? }
predicate OverCap(pp: Opt) {
  var m := MF(pp, "max_amount");
  var c := CapOf(pp);
  !m.JNull? && ExpOf(pp) >= 0 && c.SomeInt? && IsPosIntVal(RF(pp, "amount_minor"))
  && NumReal(RF(pp, "amount_minor")) > IntR(c.i)
}
function SpentR(pp: Opt): real { var s := EF(pp, "spent_minor"); match s case JNum(r, _) => r case _ => 0.0 }
predicate OverBudget(pp: Opt) {
  var t := EF(pp, "total_budget_minor");
  t.JNum? && IsPosIntVal(RF(pp, "amount_minor"))
  && SpentR(pp) + NumReal(RF(pp, "amount_minor")) > NumReal(t)
}
predicate RailInBad(pp: Opt) { var a := EF(pp, "allowed_rails"); a.JArr? && !MemberR(a.a, RF(pp, "rail")) }
predicate RailAbsent(pp: Opt) { var a := EF(pp, "allowed_rails"); !a.JArr? }

predicate Ready(pp: Opt) {
  ModeA(pp) && IsIsoOK(PField(pp, "as_of")) && Mandate(pp).JObj? && Request(pp).JObj?
  && ExtPass(pp) && !IsBad(TI(pp)) && !IsBad(TE(pp)) && IsIntVal(PField(pp, "ttl_seconds"))
}

// ---- authorization output helpers ----
function MinInt(a: int, b: int): int { if a < b then a else b }
function MaxInt(a: int, b: int): int { if a > b then a else b }
function ClipTtl(pp: Opt): int { MinInt(900, MaxInt(1, RInt(NumReal(PField(pp, "ttl_seconds"))))) }
function NotBeforeS(pp: Opt): str { match PField(pp, "as_of") case JStr(s) => s case _ => [] }
function NotAfterS(pp: Opt): str {
  var e := AsOf(pp) + ClipTtl(pp);
  var t := TE(pp);
  var cut := if HasT(t) then TV(t) else e;
  IsoFromEpoch(MinInt(e, cut))
}
function ReqDigest(pp: Opt, H: O -> str): str { H(Canon(Request(pp))) }
function MandDigest(pp: Opt, H: O -> str): str { H(Canon(ObjOf([(U("mandate"), Mandate(pp)), (U("extensions"), ExtOf(pp))]))) }
function AuthObj(pp: Opt, H: O -> str): J {
  ObjOf([(U("operation"), JStr(U("pay"))), (U("request_digest"), JStr(ReqDigest(pp, H))),
        (U("mandate_digest"), JStr(MandDigest(pp, H))), (U("not_before"), JStr(NotBeforeS(pp))),
        (U("not_after"), JStr(NotAfterS(pp)))])
}
function AuthIdS(pp: Opt, H: O -> str): str { H(Canon(AuthObj(pp, H))) }
function RemOf(pp: Opt): OptInt {
  var t := EF(pp, "total_budget_minor");
  var s := EF(pp, "spent_minor");
  if t.JNum? then SomeInt(RInt(NumReal(t)) - (if s.JNum? then RInt(NumReal(s)) else 0) - RInt(NumReal(RF(pp, "amount_minor"))))
  else NoInt
}

// ---- verify_commit helpers ----
function AuthJ(pp: Opt): J { PField(pp, "authorization") }
function AF(pp: Opt, k: string): J { Field(AuthJ(pp), k) }
datatype OptStr = NoStr | SomeStr(s: str)
function IdOf(a: J): OptStr {
  var v := Field(a, "authorization_id");
  match v case JStr(s) => SomeStr(s) case _ => NoStr
}
function IdStr(a: J): str { match IdOf(a) case SomeStr(s) => s case _ => [] }
function NbE(pp: Opt): int { EpochJ(AF(pp, "not_before")) }
function NaE(pp: Opt): int { EpochJ(AF(pp, "not_after")) }
function RecompObj(pp: Opt): J {
  ObjOf([(U("operation"), AF(pp, "operation")), (U("request_digest"), AF(pp, "request_digest")),
        (U("mandate_digest"), AF(pp, "mandate_digest")), (U("not_before"), AF(pp, "not_before")),
        (U("not_after"), AF(pp, "not_after"))])
}
function RDS(pp: Opt): str { match AF(pp, "request_digest") case JStr(s) => s case _ => [] }
predicate RecompOk(pp: Opt, H: O -> str) {
  AF(pp, "operation").JStr? && AF(pp, "request_digest").JStr? && AF(pp, "mandate_digest").JStr?
  && IdOf(AuthJ(pp)).SomeStr? && IdStr(AuthJ(pp)) == H(Canon(RecompObj(pp)))
}
predicate DigestBad(pp: Opt, H: O -> str) { AF(pp, "request_digest").JStr? && H(Canon(Request(pp))) != RDS(pp) }
predicate OpBad(pp: Opt) { !JE(AF(pp, "operation"), JStr(U("pay"))) }
predicate NotYetV(pp: Opt) { AsOf(pp) < NbE(pp) }
predicate ExpiredV(pp: Opt) { AsOf(pp) >= NaE(pp) }
predicate VReady(pp: Opt) {
  ModeV(pp) && IsIsoOK(PField(pp, "as_of")) && AuthJ(pp).JObj? && Request(pp).JObj?
  && IsIsoOK(AF(pp, "not_before")) && IsIsoOK(AF(pp, "not_after"))
}
predicate OutsideV(pp: Opt) { VReady(pp) && AF(pp, "request_digest").JStr? && !IJsonOk(Request(pp)) }

// ---- core result ----
datatype Auth = Auth(authorization_id: str, operation: str, request_digest: str, mandate_digest: str, not_before: str, not_after: str, nonce_hint: str)
datatype OptAuth = NoAuth | SomeAuth(a: Auth)
// sel: 0 unknown mode, 1 authorize reject, 2 authorize issue, 3 verify reject, 4 verify commit_ok, 5 outside
datatype Core = Core(sel: int, modeVal: O, reasons: seq<Reason>, authz: OptAuth, authId: OptStr, rem: OptInt, outside: bool)

function RejectA(rs: seq<Reason>): Core { Core(1, OStr(U("authorize")), rs, NoAuth, NoStr, NoInt, false) }
function IssueA(a: Auth, rem: OptInt): Core { Core(2, OStr(U("authorize")), [], SomeAuth(a), NoStr, rem, false) }
function RejectV(id: OptStr, rs: seq<Reason>): Core { Core(3, OStr(U("verify_commit")), rs, NoAuth, id, NoInt, false) }
function CommitV(id: OptStr): Core { Core(4, OStr(U("verify_commit")), [], NoAuth, id, NoInt, false) }
function UnknownC(m: J): Core { Core(0, ToO(m), [], NoAuth, NoStr, NoInt, false) }
function OutsideC(mv: O): Core { Core(5, mv, [], NoAuth, NoStr, NoInt, true) }

function Authorize(pp: Opt, H: O -> str): Core {
  match ParseIsoJ(PField(pp, "as_of")) {
    case NoIso => RejectA([RA_ASOF])
    case Iso(_) =>
      var mand := Mandate(pp);
      var req := Request(pp);
      if !mand.JObj? then RejectA([RA_MANDATE])
      else if !req.JObj? then RejectA([RA_REQUEST])
      else
        match CheckExt(pp) {
          case ExtErr(r) => RejectA([r])
          case ExtOk(ext) =>
            if IsBad(TI(pp)) then RejectA([RA_ISSUED])
            else if IsBad(TE(pp)) then RejectA([RA_EXPIRES])
            else if !IsIntVal(PField(pp, "ttl_seconds")) then RejectA([RA_TTL])
            else
              var rs :=
                (if AmtBad(pp) then [RW_AMOUNT] else [])
                + (if RevokedNow(pp) then [RW_REVOKED] else [])
                + (if IssuedLate(pp) then [RW_NYV] else [])
                + (if ExpiredNow(pp) then [RW_EXPIRED] else [])
                + (if CurrencyDiff(pp) then [RW_CURRENCY] else [])
                + (if PayerDiff(pp) then [RW_PAYER] else [])
                + (if PayeeBad(pp) then [RW_PAYEE] else [])
                + (if CapUnknown(pp) then [RCurUnknown(MF(pp, "currency"))] else [])
                + (if MaxBad(pp) then [RW_MAXAMT] else [])
                + (if OverCap(pp) then [RW_OVERCAP] else [])
                + (if OverBudget(pp) then [RW_BUDGET] else [])
                + (if RailInBad(pp) then [RW_RAIL_LIST] else [])
                + (if RailAbsent(pp) then [RW_RAIL_ABSENT] else []);
              if |rs| > 0 then RejectA(rs)
              else if !IJsonOk(req) || !IJsonOk(mand) || !IJsonOk(ExtOf(pp)) then OutsideC(OStr(U("authorize")))
              else
                var rd := H(Canon(req));
                var md := H(Canon(ObjOf([(U("mandate"), mand), (U("extensions"), ext)])));
                var nb := NotBeforeS(pp);
                var na := NotAfterS(pp);
                var aid := H(Canon(ObjOf([(U("operation"), JStr(U("pay"))), (U("request_digest"), JStr(rd)),
                  (U("mandate_digest"), JStr(md)), (U("not_before"), JStr(nb)), (U("not_after"), JStr(na))])));
                IssueA(Auth(aid, U("pay"), rd, md, nb, na, U("0x") + aid), RemOf(pp))
        }
  }
}

function Verify(pp: Opt, H: O -> str): Core {
  match ParseIsoJ(PField(pp, "as_of")) {
    case NoIso => RejectV(NoStr, [RV_ASOF])
    case Iso(_) =>
      var auth := AuthJ(pp);
      var req := Request(pp);
      if !auth.JObj? then RejectV(NoStr, [RV_BADAUTH])
      else if !req.JObj? then RejectV(IdOf(auth), [RV_BADREQ])
      else if !IsIsoOK(AF(pp, "not_before")) || !IsIsoOK(AF(pp, "not_after")) then RejectV(IdOf(auth), [RV_TS])
      else if AF(pp, "request_digest").JStr? && !IJsonOk(req) then OutsideC(OStr(U("verify_commit")))
      else
        var id := IdOf(auth);
        var rs :=
          (if !RecompOk(pp, H) then [RV_AUTHID] else [])
          + (if DigestBad(pp, H) then [RV_DIGEST] else [])
          + (if OpBad(pp) then [RV_OP] else [])
          + (if NotYetV(pp) then [RV_NYV] else [])
          + (if ExpiredV(pp) then [RV_EXP] else []);
        if |rs| > 0 then RejectV(id, rs) else CommitV(id)
  }
}

function Compute(pp: Opt, H: O -> str): Core {
  var m := PField(pp, "mode");
  if JE(m, JStr(U("authorize"))) then Authorize(pp, H)
  else if JE(m, JStr(U("verify_commit"))) then Verify(pp, H)
  else UnknownC(m)
}

// ---- the contract of TwinCompute ----
method {:isolate_assertions} TwinCompute(pp: Opt, H: O -> str) returns (c: Core)
  ensures c.modeVal == (if JE(PField(pp, "mode"), JStr(U("authorize"))) then OStr(U("authorize")) else if JE(PField(pp, "mode"), JStr(U("verify_commit"))) then OStr(U("verify_commit")) else ToO(PField(pp, "mode")))
  ensures c.sel == 0 <==> !(JE(PField(pp, "mode"), JStr(U("authorize"))) || JE(PField(pp, "mode"), JStr(U("verify_commit"))))
  ensures ModeA(pp) && !IsIsoOK(PField(pp, "as_of")) ==> c.sel == 1 && c.reasons == [RA_ASOF]
  ensures ModeA(pp) && IsIsoOK(PField(pp, "as_of")) && !Mandate(pp).JObj? ==> c.sel == 1 && c.reasons == [RA_MANDATE]
  ensures ModeA(pp) && IsIsoOK(PField(pp, "as_of")) && Mandate(pp).JObj? && !Request(pp).JObj? ==> c.sel == 1 && c.reasons == [RA_REQUEST]
  ensures ModeA(pp) && IsIsoOK(PField(pp, "as_of")) && Mandate(pp).JObj? && Request(pp).JObj? && !ExtPass(pp) ==> c.sel == 1 && c.reasons == [ExtReason(pp)]
  ensures ModeA(pp) && IsIsoOK(PField(pp, "as_of")) && Mandate(pp).JObj? && Request(pp).JObj? && ExtPass(pp) && IsBad(TI(pp)) ==> c.sel == 1 && c.reasons == [RA_ISSUED]
  ensures ModeA(pp) && IsIsoOK(PField(pp, "as_of")) && Mandate(pp).JObj? && Request(pp).JObj? && ExtPass(pp) && !IsBad(TI(pp)) && IsBad(TE(pp)) ==> c.sel == 1 && c.reasons == [RA_EXPIRES]
  ensures ModeA(pp) && IsIsoOK(PField(pp, "as_of")) && Mandate(pp).JObj? && Request(pp).JObj? && ExtPass(pp) && !IsBad(TI(pp)) && !IsBad(TE(pp)) && !IsIntVal(PField(pp, "ttl_seconds")) ==> c.sel == 1 && c.reasons == [RA_TTL]
  ensures Ready(pp) ==> (c.sel == 1 <==> (AmtBad(pp) || RevokedNow(pp) || IssuedLate(pp) || ExpiredNow(pp) || CurrencyDiff(pp) || PayerDiff(pp) || PayeeBad(pp) || CapUnknown(pp) || MaxBad(pp) || OverCap(pp) || OverBudget(pp) || RailInBad(pp) || RailAbsent(pp)))
  ensures Ready(pp) ==> c.reasons == (if AmtBad(pp) then [RW_AMOUNT] else []) + (if RevokedNow(pp) then [RW_REVOKED] else []) + (if IssuedLate(pp) then [RW_NYV] else []) + (if ExpiredNow(pp) then [RW_EXPIRED] else []) + (if CurrencyDiff(pp) then [RW_CURRENCY] else []) + (if PayerDiff(pp) then [RW_PAYER] else []) + (if PayeeBad(pp) then [RW_PAYEE] else []) + (if CapUnknown(pp) then [RCurUnknown(MF(pp, "currency"))] else []) + (if MaxBad(pp) then [RW_MAXAMT] else []) + (if OverCap(pp) then [RW_OVERCAP] else []) + (if OverBudget(pp) then [RW_BUDGET] else []) + (if RailInBad(pp) then [RW_RAIL_LIST] else []) + (if RailAbsent(pp) then [RW_RAIL_ABSENT] else [])
  ensures Ready(pp) ==> (c.sel == 2 <==> c.reasons == [] && IJsonOk(Request(pp)) && IJsonOk(Mandate(pp)) && IJsonOk(ExtOf(pp)))
  ensures c.sel == 5 <==> (Ready(pp) && !(AmtBad(pp) || RevokedNow(pp) || IssuedLate(pp) || ExpiredNow(pp) || CurrencyDiff(pp) || PayerDiff(pp) || PayeeBad(pp) || CapUnknown(pp) || MaxBad(pp) || OverCap(pp) || OverBudget(pp) || RailInBad(pp) || RailAbsent(pp)) && !(IJsonOk(Request(pp)) && IJsonOk(Mandate(pp)) && IJsonOk(ExtOf(pp)))) || (VReady(pp) && AF(pp, "request_digest").JStr? && !IJsonOk(Request(pp)))
  ensures ModeA(pp) && c.sel == 1 ==> !c.authz.SomeAuth? && c.rem.NoInt?
  ensures Ready(pp) && c.sel == 2 ==> (match c.authz case SomeAuth(a) => a.operation == U("pay") case NoAuth => false)
  ensures Ready(pp) && c.sel == 2 ==> (match c.authz case SomeAuth(a) => a.request_digest == H(Canon(Request(pp))) case NoAuth => false)
  ensures Ready(pp) && c.sel == 2 ==> (match c.authz case SomeAuth(a) => a.mandate_digest == H(Canon(ObjOf([(U("mandate"), Mandate(pp)), (U("extensions"), ExtOf(pp))]))) case NoAuth => false)
  ensures Ready(pp) && c.sel == 2 ==> (match c.authz case SomeAuth(a) => a.not_before == NotBeforeS(pp) case NoAuth => false)
  ensures Ready(pp) && c.sel == 2 ==> (match c.authz case SomeAuth(a) => a.not_after == NotAfterS(pp) case NoAuth => false)
  ensures Ready(pp) && c.sel == 2 ==> (match c.authz case SomeAuth(a) => a.authorization_id == H(Canon(ObjOf([(U("operation"), JStr(U("pay"))), (U("request_digest"), JStr(H(Canon(Request(pp))))), (U("mandate_digest"), JStr(H(Canon(ObjOf([(U("mandate"), Mandate(pp)), (U("extensions"), ExtOf(pp))]))))), (U("not_before"), JStr(NotBeforeS(pp))), (U("not_after"), JStr(NotAfterS(pp)))]))) case NoAuth => false)
  ensures Ready(pp) && c.sel == 2 ==> (match c.authz case SomeAuth(a) => a.nonce_hint == U("0x") + H(Canon(ObjOf([(U("operation"), JStr(U("pay"))), (U("request_digest"), JStr(H(Canon(Request(pp))))), (U("mandate_digest"), JStr(H(Canon(ObjOf([(U("mandate"), Mandate(pp)), (U("extensions"), ExtOf(pp))]))))), (U("not_before"), JStr(NotBeforeS(pp))), (U("not_after"), JStr(NotAfterS(pp)))]))) case NoAuth => false)
  ensures Ready(pp) && c.sel == 2 ==> c.rem == RemOf(pp)
  ensures ModeV(pp) && !IsIsoOK(PField(pp, "as_of")) ==> c.sel == 3 && c.reasons == [RV_ASOF] && c.authId.NoStr?
  ensures ModeV(pp) && IsIsoOK(PField(pp, "as_of")) && !AuthJ(pp).JObj? ==> c.sel == 3 && c.reasons == [RV_BADAUTH] && c.authId.NoStr?
  ensures ModeV(pp) && IsIsoOK(PField(pp, "as_of")) && AuthJ(pp).JObj? && !Request(pp).JObj? ==> c.sel == 3 && c.reasons == [RV_BADREQ] && c.authId == IdOf(AuthJ(pp))
  ensures ModeV(pp) && IsIsoOK(PField(pp, "as_of")) && AuthJ(pp).JObj? && Request(pp).JObj? && IsIsoOK(AF(pp, "not_before")) && !IsIsoOK(AF(pp, "not_after")) ==> c.sel == 3 && c.reasons == [RV_TS] && c.authId == IdOf(AuthJ(pp))
  ensures ModeV(pp) && IsIsoOK(PField(pp, "as_of")) && AuthJ(pp).JObj? && Request(pp).JObj? && !IsIsoOK(AF(pp, "not_before")) && IsIsoOK(AF(pp, "not_after")) ==> c.sel == 3 && c.reasons == [RV_TS] && c.authId == IdOf(AuthJ(pp))
  ensures ModeV(pp) && IsIsoOK(PField(pp, "as_of")) && AuthJ(pp).JObj? && Request(pp).JObj? && !IsIsoOK(AF(pp, "not_before")) && !IsIsoOK(AF(pp, "not_after")) ==> c.sel == 3 && c.reasons == [RV_TS] && c.authId == IdOf(AuthJ(pp))
  ensures VReady(pp) && !OutsideV(pp) ==> c.reasons == (if !RecompOk(pp, H) then [RV_AUTHID] else []) + (if DigestBad(pp, H) then [RV_DIGEST] else []) + (if OpBad(pp) then [RV_OP] else []) + (if NotYetV(pp) then [RV_NYV] else []) + (if ExpiredV(pp) then [RV_EXP] else [])
  ensures VReady(pp) && !OutsideV(pp) ==> ((c.sel == 3 <==> c.reasons != []) && (c.sel == 4 <==> c.reasons == []))
  ensures ModeV(pp) && c.sel != 5 ==> c.authId == (if IsIsoOK(PField(pp, "as_of")) && AuthJ(pp).JObj? then IdOf(AuthJ(pp)) else NoStr)
{
  Neq("authorize", "verify_commit");
  c := Compute(pp, H);
}

// ---- rendering to the tool's output shape ----
function ReasonO(r: Reason): O { OObj([(U("code"), OStr(r.code)), (U("text"), OStr(r.text))]) }
function RS(rs: seq<Reason>): O { OArr(seq(|rs|, i requires 0 <= i < |rs| => ReasonO(rs[i]))) }
function AuthO(a: Auth): O {
  OObj([(U("authorization_id"), OStr(a.authorization_id)), (U("operation"), OStr(a.operation)),
    (U("request_digest"), OStr(a.request_digest)), (U("mandate_digest"), OStr(a.mandate_digest)),
    (U("not_before"), OStr(a.not_before)), (U("not_after"), OStr(a.not_after)), (U("nonce_hint"), OStr(a.nonce_hint))])
}
function OptIntO(v: OptInt): O { match v case NoInt => ONull case SomeInt(i) => OInt(i) }
function OptStrO(v: OptStr): O { match v case NoStr => ONull case SomeStr(s) => OStr(s) }
function AuthOptO(v: OptAuth): O { match v case NoAuth => ONull case SomeAuth(a) => AuthO(a) }
function Render(c: Core): O {
  if c.outside then OStr(U("Outside"))
  else if c.sel == 0 then
    OObj([(U("mode"), c.modeVal), (U("error"), OStr(U("unknown_mode"))), (U("detail"), OStr(DETAIL)),
      (U("domain_errors"), RS([Reason(U("unknown_mode"), DETAIL)]))])
  else if c.sel == 1 then
    OObj([(U("mode"), OStr(U("authorize"))), (U("decision"), OStr(U("reject"))),
      (U("primary_reason"), if |c.reasons| > 0 then OStr(c.reasons[0].code) else ONull),
      (U("reasons"), RS(c.reasons)), (U("domain_errors"), RS(c.reasons)),
      (U("authorization"), ONull), (U("remaining_budget_minor"), ONull), (U("scope_note"), OStr(SCOPE))])
  else if c.sel == 2 then
    OObj([(U("mode"), OStr(U("authorize"))), (U("decision"), OStr(U("authorize"))),
      (U("primary_reason"), ONull), (U("reasons"), OArr([])), (U("domain_errors"), OArr([])),
      (U("authorization"), AuthOptO(c.authz)), (U("remaining_budget_minor"), OptIntO(c.rem)), (U("scope_note"), OStr(SCOPE))])
  else
    OObj([(U("mode"), OStr(U("verify_commit"))), (U("decision"), if c.sel == 4 then OStr(U("commit_ok")) else OStr(U("reject"))),
      (U("reasons"), RS(c.reasons)), (U("domain_errors"), RS(c.reasons)), (U("authorization_id"), OptStrO(c.authId))])
}
method TwinComputeFull(pp: Opt, H: O -> str) returns (o: O) { var c := TwinCompute(pp, H); o := Render(c); }

method {:isolate_assertions} AssertSpec(pp: Opt, H: O -> str) {
  hide *;
  var c := TwinCompute(pp, H);
  assert c.modeVal == (if JE(PField(pp, "mode"), JStr(U("authorize"))) then OStr(U("authorize")) else if JE(PField(pp, "mode"), JStr(U("verify_commit"))) then OStr(U("verify_commit")) else ToO(PField(pp, "mode")));
  assert c.sel == 0 <==> !(JE(PField(pp, "mode"), JStr(U("authorize"))) || JE(PField(pp, "mode"), JStr(U("verify_commit"))));
  assert ModeA(pp) && !IsIsoOK(PField(pp, "as_of")) ==> c.sel == 1 && c.reasons == [RA_ASOF];
  assert ModeA(pp) && IsIsoOK(PField(pp, "as_of")) && !Mandate(pp).JObj? ==> c.sel == 1 && c.reasons == [RA_MANDATE];
  assert ModeA(pp) && IsIsoOK(PField(pp, "as_of")) && Mandate(pp).JObj? && !Request(pp).JObj? ==> c.sel == 1 && c.reasons == [RA_REQUEST];
  assert ModeA(pp) && IsIsoOK(PField(pp, "as_of")) && Mandate(pp).JObj? && Request(pp).JObj? && !ExtPass(pp) ==> c.sel == 1 && c.reasons == [ExtReason(pp)];
  assert ModeA(pp) && IsIsoOK(PField(pp, "as_of")) && Mandate(pp).JObj? && Request(pp).JObj? && ExtPass(pp) && IsBad(TI(pp)) ==> c.sel == 1 && c.reasons == [RA_ISSUED];
  assert ModeA(pp) && IsIsoOK(PField(pp, "as_of")) && Mandate(pp).JObj? && Request(pp).JObj? && ExtPass(pp) && !IsBad(TI(pp)) && IsBad(TE(pp)) ==> c.sel == 1 && c.reasons == [RA_EXPIRES];
  assert ModeA(pp) && IsIsoOK(PField(pp, "as_of")) && Mandate(pp).JObj? && Request(pp).JObj? && ExtPass(pp) && !IsBad(TI(pp)) && !IsBad(TE(pp)) && !IsIntVal(PField(pp, "ttl_seconds")) ==> c.sel == 1 && c.reasons == [RA_TTL];
  assert Ready(pp) ==> (c.sel == 1 <==> (AmtBad(pp) || RevokedNow(pp) || IssuedLate(pp) || ExpiredNow(pp) || CurrencyDiff(pp) || PayerDiff(pp) || PayeeBad(pp) || CapUnknown(pp) || MaxBad(pp) || OverCap(pp) || OverBudget(pp) || RailInBad(pp) || RailAbsent(pp)));
  assert Ready(pp) ==> c.reasons == (if AmtBad(pp) then [RW_AMOUNT] else []) + (if RevokedNow(pp) then [RW_REVOKED] else []) + (if IssuedLate(pp) then [RW_NYV] else []) + (if ExpiredNow(pp) then [RW_EXPIRED] else []) + (if CurrencyDiff(pp) then [RW_CURRENCY] else []) + (if PayerDiff(pp) then [RW_PAYER] else []) + (if PayeeBad(pp) then [RW_PAYEE] else []) + (if CapUnknown(pp) then [RCurUnknown(MF(pp, "currency"))] else []) + (if MaxBad(pp) then [RW_MAXAMT] else []) + (if OverCap(pp) then [RW_OVERCAP] else []) + (if OverBudget(pp) then [RW_BUDGET] else []) + (if RailInBad(pp) then [RW_RAIL_LIST] else []) + (if RailAbsent(pp) then [RW_RAIL_ABSENT] else []);
  assert Ready(pp) ==> (c.sel == 2 <==> c.reasons == [] && IJsonOk(Request(pp)) && IJsonOk(Mandate(pp)) && IJsonOk(ExtOf(pp)));
  assert c.sel == 5 <==> (Ready(pp) && !(AmtBad(pp) || RevokedNow(pp) || IssuedLate(pp) || ExpiredNow(pp) || CurrencyDiff(pp) || PayerDiff(pp) || PayeeBad(pp) || CapUnknown(pp) || MaxBad(pp) || OverCap(pp) || OverBudget(pp) || RailInBad(pp) || RailAbsent(pp)) && !(IJsonOk(Request(pp)) && IJsonOk(Mandate(pp)) && IJsonOk(ExtOf(pp)))) || (VReady(pp) && AF(pp, "request_digest").JStr? && !IJsonOk(Request(pp)));
  assert ModeA(pp) && c.sel == 1 ==> !c.authz.SomeAuth? && c.rem.NoInt?;
  assert Ready(pp) && c.sel == 2 ==> (match c.authz case SomeAuth(a) => a.operation == U("pay") case NoAuth => false);
  assert Ready(pp) && c.sel == 2 ==> (match c.authz case SomeAuth(a) => a.request_digest == H(Canon(Request(pp))) case NoAuth => false);
  assert Ready(pp) && c.sel == 2 ==> (match c.authz case SomeAuth(a) => a.mandate_digest == H(Canon(ObjOf([(U("mandate"), Mandate(pp)), (U("extensions"), ExtOf(pp))]))) case NoAuth => false);
  assert Ready(pp) && c.sel == 2 ==> (match c.authz case SomeAuth(a) => a.not_before == NotBeforeS(pp) case NoAuth => false);
  assert Ready(pp) && c.sel == 2 ==> (match c.authz case SomeAuth(a) => a.not_after == NotAfterS(pp) case NoAuth => false);
  assert Ready(pp) && c.sel == 2 ==> (match c.authz case SomeAuth(a) => a.authorization_id == H(Canon(ObjOf([(U("operation"), JStr(U("pay"))), (U("request_digest"), JStr(H(Canon(Request(pp))))), (U("mandate_digest"), JStr(H(Canon(ObjOf([(U("mandate"), Mandate(pp)), (U("extensions"), ExtOf(pp))]))))), (U("not_before"), JStr(NotBeforeS(pp))), (U("not_after"), JStr(NotAfterS(pp)))]))) case NoAuth => false);
  assert Ready(pp) && c.sel == 2 ==> (match c.authz case SomeAuth(a) => a.nonce_hint == U("0x") + H(Canon(ObjOf([(U("operation"), JStr(U("pay"))), (U("request_digest"), JStr(H(Canon(Request(pp))))), (U("mandate_digest"), JStr(H(Canon(ObjOf([(U("mandate"), Mandate(pp)), (U("extensions"), ExtOf(pp))]))))), (U("not_before"), JStr(NotBeforeS(pp))), (U("not_after"), JStr(NotAfterS(pp)))]))) case NoAuth => false);
  assert Ready(pp) && c.sel == 2 ==> c.rem == RemOf(pp);
  assert ModeV(pp) && !IsIsoOK(PField(pp, "as_of")) ==> c.sel == 3 && c.reasons == [RV_ASOF] && c.authId.NoStr?;
  assert ModeV(pp) && IsIsoOK(PField(pp, "as_of")) && !AuthJ(pp).JObj? ==> c.sel == 3 && c.reasons == [RV_BADAUTH] && c.authId.NoStr?;
  assert ModeV(pp) && IsIsoOK(PField(pp, "as_of")) && AuthJ(pp).JObj? && !Request(pp).JObj? ==> c.sel == 3 && c.reasons == [RV_BADREQ] && c.authId == IdOf(AuthJ(pp));
  assert ModeV(pp) && IsIsoOK(PField(pp, "as_of")) && AuthJ(pp).JObj? && Request(pp).JObj? && IsIsoOK(AF(pp, "not_before")) && !IsIsoOK(AF(pp, "not_after")) ==> c.sel == 3 && c.reasons == [RV_TS] && c.authId == IdOf(AuthJ(pp));
  assert ModeV(pp) && IsIsoOK(PField(pp, "as_of")) && AuthJ(pp).JObj? && Request(pp).JObj? && !IsIsoOK(AF(pp, "not_before")) && IsIsoOK(AF(pp, "not_after")) ==> c.sel == 3 && c.reasons == [RV_TS] && c.authId == IdOf(AuthJ(pp));
  assert ModeV(pp) && IsIsoOK(PField(pp, "as_of")) && AuthJ(pp).JObj? && Request(pp).JObj? && !IsIsoOK(AF(pp, "not_before")) && !IsIsoOK(AF(pp, "not_after")) ==> c.sel == 3 && c.reasons == [RV_TS] && c.authId == IdOf(AuthJ(pp));
  assert VReady(pp) && !OutsideV(pp) ==> c.reasons == (if !RecompOk(pp, H) then [RV_AUTHID] else []) + (if DigestBad(pp, H) then [RV_DIGEST] else []) + (if OpBad(pp) then [RV_OP] else []) + (if NotYetV(pp) then [RV_NYV] else []) + (if ExpiredV(pp) then [RV_EXP] else []);
  assert VReady(pp) && !OutsideV(pp) ==> ((c.sel == 3 <==> c.reasons != []) && (c.sel == 4 <==> c.reasons == []));
  assert ModeV(pp) && c.sel != 5 ==> c.authId == (if IsIsoOK(PField(pp, "as_of")) && AuthJ(pp).JObj? then IdOf(AuthJ(pp)) else NoStr);
}

// ---- witness lemmas over real inputs ----
lemma WitnessReject()
{
  var pp := Some(ObjOf([(U("mode"), JStr(U("authorize"))), (U("as_of"), JStr(U("not-a-time")))]));
  var c := Compute(pp, (o: O) => U(""));
  assert c.sel == 1 && c.reasons == [RA_ASOF] && !c.outside;
}
lemma Iso60() ensures IsoFromEpoch(1767225660) == U("2026-01-01T00:01:00Z") {}
lemma ReqFacts(req: J)
  requires req == ObjOf([(U("amount_minor"), JNum(150.0, U("150"))), (U("rail"), JStr(U("r")))])
  ensures Field(req, "amount_minor") == JNum(150.0, U("150"))
  ensures Field(req, "rail") == JStr(U("r"))
  ensures Field(req, "currency") == JNull && Field(req, "payer_ref") == JNull && Field(req, "payee_ref") == JNull
  ensures IJsonOk(req)
{
  Neq("amount_minor", "rail");
  FindAt(ObjPairs(req), U("amount_minor"), 0);
  FindAt(ObjPairs(req), U("rail"), 1);
  Neq("amount_minor", "currency"); Neq("rail", "currency"); FindNone(ObjPairs(req), U("currency"));
  Neq("amount_minor", "payer_ref"); Neq("rail", "payer_ref"); FindNone(ObjPairs(req), U("payer_ref"));
  Neq("amount_minor", "payee_ref"); Neq("rail", "payee_ref"); FindNone(ObjPairs(req), U("payee_ref"));
}
lemma ExtFacts(ext: J)
  requires ext == ObjOf([(U("allowed_rails"), JArr([JStr(U("r"))]))])
  ensures Field(ext, "allowed_rails") == JArr([JStr(U("r"))])
  ensures Field(ext, "revoked_at") == JNull && Field(ext, "total_budget_minor") == JNull && Field(ext, "spent_minor") == JNull && Field(ext, "verified_payees") == JNull
  ensures IJsonOk(ext)
{
  FindAt(ObjPairs(ext), U("allowed_rails"), 0);
  Neq("allowed_rails", "revoked_at"); FindNone(ObjPairs(ext), U("revoked_at"));
  Neq("allowed_rails", "total_budget_minor"); FindNone(ObjPairs(ext), U("total_budget_minor"));
  Neq("allowed_rails", "spent_minor"); FindNone(ObjPairs(ext), U("spent_minor"));
  Neq("allowed_rails", "verified_payees"); FindNone(ObjPairs(ext), U("verified_payees"));
}
lemma PPFacts(pp: Opt, req: J, ext: J, mand: J)
  requires pp == Some(ObjOf([(U("mode"), JStr(U("authorize"))), (U("as_of"), JStr(U("2026-01-01T00:00:00Z"))), (U("ttl_seconds"), JNum(60.0, U("60"))),
    (U("mandate"), mand), (U("request"), req), (U("extensions"), ext)]))
  requires req == ObjOf([(U("amount_minor"), JNum(150.0, U("150"))), (U("rail"), JStr(U("r")))])
  requires ext == ObjOf([(U("allowed_rails"), JArr([JStr(U("r"))]))])
  requires mand == ObjOf([])
  ensures Request(pp) == req && Mandate(pp) == mand && ExtOf(pp) == ext
  ensures PField(pp, "mode") == JStr(U("authorize")) && PField(pp, "as_of") == JStr(U("2026-01-01T00:00:00Z")) && PField(pp, "ttl_seconds") == JNum(60.0, U("60"))
  ensures CheckExt(pp) == ExtOk(ext)
{
  Neq("mode", "as_of"); FindAt(ObjPairs(pp.v), U("mode"), 0);
  FindAt(ObjPairs(pp.v), U("as_of"), 1);
  Neq("mode", "ttl_seconds"); Neq("as_of", "ttl_seconds"); FindAt(ObjPairs(pp.v), U("ttl_seconds"), 2);
  Neq("mode", "mandate"); Neq("as_of", "mandate"); Neq("ttl_seconds", "mandate"); FindAt(ObjPairs(pp.v), U("mandate"), 3);
  Neq("mode", "request"); Neq("as_of", "request"); Neq("ttl_seconds", "request"); Neq("mandate", "request"); FindAt(ObjPairs(pp.v), U("request"), 4);
  Neq("mode", "extensions"); Neq("as_of", "extensions"); Neq("ttl_seconds", "extensions"); Neq("mandate", "extensions"); Neq("request", "extensions"); FindAt(ObjPairs(pp.v), U("extensions"), 5);
  Neq("allowed_rails", "revoked_at"); FindNone(ObjPairs(ext), U("revoked_at"));
  Neq("allowed_rails", "total_budget_minor"); FindNone(ObjPairs(ext), U("total_budget_minor"));
  Neq("allowed_rails", "spent_minor"); FindNone(ObjPairs(ext), U("spent_minor"));
  Neq("allowed_rails", "verified_payees"); FindNone(ObjPairs(ext), U("verified_payees"));
  assert Field(ext, "allowed_rails") == JArr([JStr(U("r"))]);
}
lemma AuthTime(pp: Opt, req: J, ext: J, mand: J)
  requires pp == Some(ObjOf([(U("mode"), JStr(U("authorize"))), (U("as_of"), JStr(U("2026-01-01T00:00:00Z"))), (U("ttl_seconds"), JNum(60.0, U("60"))),
    (U("mandate"), mand), (U("request"), req), (U("extensions"), ext)]))
  requires req == ObjOf([(U("amount_minor"), JNum(150.0, U("150"))), (U("rail"), JStr(U("r")))])
  requires ext == ObjOf([(U("allowed_rails"), JArr([JStr(U("r"))]))])
  requires mand == ObjOf([])
  ensures AsOf(pp) == 1767225600 && ClipTtl(pp) == 60 && TE(pp) == NoTime
  ensures NotAfterS(pp) == U("2026-01-01T00:01:00Z")
{
  PPFacts(pp, req, ext, mand);
  Iso60();
  assert PField(pp, "as_of") == JStr(U("2026-01-01T00:00:00Z"));
  assert ParseIsoStr(U("2026-01-01T00:00:00Z")) == Iso(1767225600);
  assert AsOf(pp) == 1767225600;
  assert PField(pp, "ttl_seconds") == JNum(60.0, U("60"));
  assert ClipTtl(pp) == 60;
  assert TE(pp) == NoTime;
  assert NotAfterS(pp) == U("2026-01-01T00:01:00Z");
}
lemma WitnessAuthorize(H: O -> str)
{
  var req := ObjOf([(U("amount_minor"), JNum(150.0, U("150"))), (U("rail"), JStr(U("r")))]);
  var ext := ObjOf([(U("allowed_rails"), JArr([JStr(U("r"))]))]);
  var mand := ObjOf([]);
  var pp := Some(ObjOf([(U("mode"), JStr(U("authorize"))), (U("as_of"), JStr(U("2026-01-01T00:00:00Z"))), (U("ttl_seconds"), JNum(60.0, U("60"))),
    (U("mandate"), mand), (U("request"), req), (U("extensions"), ext)]));
  ReqFacts(req);
  ExtFacts(ext);
  PPFacts(pp, req, ext, mand);
  AuthTime(pp, req, ext, mand);
  var md := H(Canon(ObjOf([(U("mandate"), mand), (U("extensions"), ext)])));
  var rd := H(Canon(req));
  var aid := H(Canon(ObjOf([(U("operation"), JStr(U("pay"))), (U("request_digest"), JStr(rd)),
    (U("mandate_digest"), JStr(md)), (U("not_before"), JStr(U("2026-01-01T00:00:00Z"))),
    (U("not_after"), JStr(U("2026-01-01T00:01:00Z")))])));
  var c := Compute(pp, H);
  assert c.sel == 2 && c.reasons == [] && !c.outside && c.rem.NoInt?;
  assert c.authz.SomeAuth?;
  assert c.authz.a.operation == U("pay");
  assert c.authz.a.request_digest == rd;
  assert c.authz.a.mandate_digest == md;
  assert c.authz.a.not_before == U("2026-01-01T00:00:00Z");
  assert c.authz.a.not_after == U("2026-01-01T00:01:00Z");
  assert c.authz.a.authorization_id == aid;
  assert c.authz.a.nonce_hint == U("0x") + aid;
}
lemma VAuthFields(auth: J, rd: str, aid: str)
  requires auth == ObjOf([(U("operation"), JStr(U("pay"))), (U("request_digest"), JStr(rd)), (U("mandate_digest"), JStr(U("m"))),
    (U("not_before"), JStr(U("2026-01-01T00:00:00Z"))), (U("not_after"), JStr(U("2026-01-01T00:01:00Z"))), (U("authorization_id"), JStr(aid))])
  ensures Field(auth, "operation") == JStr(U("pay")) && Field(auth, "request_digest") == JStr(rd) && Field(auth, "mandate_digest") == JStr(U("m"))
  ensures Field(auth, "not_before") == JStr(U("2026-01-01T00:00:00Z")) && Field(auth, "not_after") == JStr(U("2026-01-01T00:01:00Z"))
  ensures Field(auth, "authorization_id") == JStr(aid)
{
  Neq("operation", "request_digest"); FindAt(ObjPairs(auth), U("operation"), 0);
  Neq("operation", "mandate_digest"); Neq("request_digest", "mandate_digest"); FindAt(ObjPairs(auth), U("request_digest"), 1);
  Neq("operation", "not_before"); Neq("request_digest", "not_before"); Neq("mandate_digest", "not_before"); FindAt(ObjPairs(auth), U("mandate_digest"), 2);
  Neq("operation", "not_after"); Neq("request_digest", "not_after"); Neq("mandate_digest", "not_after"); Neq("not_before", "not_after"); FindAt(ObjPairs(auth), U("not_before"), 3);
  Neq("operation", "authorization_id"); Neq("request_digest", "authorization_id"); Neq("mandate_digest", "authorization_id"); Neq("not_before", "authorization_id"); Neq("not_after", "authorization_id"); FindAt(ObjPairs(auth), U("not_after"), 4);
  FindAt(ObjPairs(auth), U("authorization_id"), 5);
}
lemma VPPFacts(pp: Opt, auth: J, req: J, rd: str, aid: str)
  requires pp == Some(ObjOf([(U("mode"), JStr(U("verify_commit"))), (U("as_of"), JStr(U("2026-01-01T00:00:30Z"))), (U("authorization"), auth), (U("request"), req)]))
  requires auth == ObjOf([(U("operation"), JStr(U("pay"))), (U("request_digest"), JStr(rd)), (U("mandate_digest"), JStr(U("m"))),
    (U("not_before"), JStr(U("2026-01-01T00:00:00Z"))), (U("not_after"), JStr(U("2026-01-01T00:01:00Z"))), (U("authorization_id"), JStr(aid))])
  ensures AuthJ(pp) == auth && Request(pp) == req
  ensures PField(pp, "mode") == JStr(U("verify_commit")) && PField(pp, "as_of") == JStr(U("2026-01-01T00:00:30Z"))
  ensures AF(pp, "operation") == JStr(U("pay")) && AF(pp, "request_digest") == JStr(rd) && AF(pp, "mandate_digest") == JStr(U("m"))
  ensures AF(pp, "not_before") == JStr(U("2026-01-01T00:00:00Z")) && AF(pp, "not_after") == JStr(U("2026-01-01T00:01:00Z"))
  ensures IdOf(auth) == SomeStr(aid)
{
  Neq("mode", "as_of"); FindAt(ObjPairs(pp.v), U("mode"), 0);
  FindAt(ObjPairs(pp.v), U("as_of"), 1);
  Neq("mode", "authorization"); Neq("as_of", "authorization"); FindAt(ObjPairs(pp.v), U("authorization"), 2);
  Neq("mode", "request"); Neq("as_of", "request"); Neq("authorization", "request"); FindAt(ObjPairs(pp.v), U("request"), 3);
  VAuthFields(auth, rd, aid);
  assert AuthJ(pp) == auth && Request(pp) == req;
}
lemma VTime()
  ensures ParseIsoStr(U("2026-01-01T00:00:00Z")) == Iso(1767225600)
  ensures ParseIsoStr(U("2026-01-01T00:00:30Z")) == Iso(1767225630)
  ensures ParseIsoStr(U("2026-01-01T00:01:00Z")) == Iso(1767225660)
{}
lemma WitnessVerify(H: O -> str)
{
  var req := ObjOf([(U("x"), JNum(1.0, U("1")))]);
  var rd := H(Canon(req));
  var obj := ObjOf([(U("operation"), JStr(U("pay"))), (U("request_digest"), JStr(rd)), (U("mandate_digest"), JStr(U("m"))),
    (U("not_before"), JStr(U("2026-01-01T00:00:00Z"))), (U("not_after"), JStr(U("2026-01-01T00:01:00Z")))]);
  var aid := H(Canon(obj));
  var auth := ObjOf([(U("operation"), JStr(U("pay"))), (U("request_digest"), JStr(rd)), (U("mandate_digest"), JStr(U("m"))),
    (U("not_before"), JStr(U("2026-01-01T00:00:00Z"))), (U("not_after"), JStr(U("2026-01-01T00:01:00Z"))), (U("authorization_id"), JStr(aid))]);
  var pp := Some(ObjOf([(U("mode"), JStr(U("verify_commit"))), (U("as_of"), JStr(U("2026-01-01T00:00:30Z"))), (U("authorization"), auth), (U("request"), req)]));
  VPPFacts(pp, auth, req, rd, aid);
  VTime();
  assert ParseIsoStr(U("2026-01-01T00:00:30Z")) == Iso(1767225630);
  assert AsOf(pp) == 1767225630;
  assert ParseIsoStr(U("2026-01-01T00:00:00Z")) == Iso(1767225600);
  assert ParseIsoStr(U("2026-01-01T00:01:00Z")) == Iso(1767225660);
  assert NbE(pp) == 1767225600 && NaE(pp) == 1767225660;
  assert RecompObj(pp) == obj;
  assert IJsonOk(req);
  var c := Compute(pp, H);
  assert c.sel == 4 && c.reasons == [] && !c.outside;
}
