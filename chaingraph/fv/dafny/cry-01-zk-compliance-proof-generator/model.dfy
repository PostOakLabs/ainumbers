// Dafny model of compute() for cry-01-zk-compliance-proof-generator.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// A JSON number carries its exact value and its JavaScript text (String(x)), used only where the kernel turns it into text.
// JSON objects keep their key order (the driver passes each key once, as JavaScript holds it).
// All arithmetic is exact: numbers are exact reals, the generator's states are exact integers.

datatype J = JNull | JBool(b: bool) | JNum(r: real, t: seq<int>) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

datatype Opt = None | Some(v: J)
datatype MText = NoText | AText(t: seq<int>)
datatype MInt = NoInt | AnInt(n: int)
datatype Check = Check(index: int, lbl: seq<int>, satisfied: bool)
// Throws: compute() throws. Unknown: the predicate name is not found. Proof: the full result.
datatype Out = Throws
  | Unknown(result: seq<int>, pt: J, err: seq<int>, checks: seq<Check>, flags: seq<seq<int>>)
  | Proof(result: seq<int>, passed: bool, pt: J, lbl: MText, system: MText, count: MInt, commitment: seq<int>, ms: Num, checks: seq<Check>, flags: seq<seq<int>>)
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


// ---- The model ----

function Lookup(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else Lookup(ps[1..], key)
}
function Get(x: Opt, key: seq<int>): Opt { if x.Some? && x.v.JObj? then Lookup(x.v.o, key) else None }
// a ?? d
function Coalesce(v: Opt, d: J): J { if v.None? || v.v.JNull? then d else v.v }

// String(v): arrays join their elements with "," (null elements become ""), objects are "[object Object]".
function Text(v: J): seq<int> decreases v, 1 + (if v.JArr? then |v.a| else 0) {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JStr(s) => s
  case JArr(a) => JoinFrom(v, 0)
  case JObj(_) => U("[object Object]")
}
function JoinFrom(v: J, i: nat): seq<int> requires v.JArr? decreases v, |v.a| - i {
  if i >= |v.a| then [] else
  (if v.a[i].JNull? then [] else Text(v.a[i])) + (if i + 1 < |v.a| then [',' as int] + JoinFrom(v, i + 1) else [])
}

// ToPrimitive for a relational comparison: text for text, arrays and objects; a number otherwise.
datatype Prim = PStr(s: seq<int>) | PN(n: Num)
function ToPrim(v: J): Prim {
  match v
  case JStr(s) => PStr(s)
  case JArr(_) => PStr(Text(v))
  case JObj(_) => PStr(Text(v))
  case JNum(r, _) => PN(Fin(r))
  case JBool(b) => PN(Fin(if b then 1.0 else 0.0))
  case JNull => PN(Fin(0.0))
}
function PNum(p: Prim): Num { match p case PStr(s) => StringToNumber(s) case PN(n) => n }
predicate StrLess(a: seq<int>, b: seq<int>) decreases |a| {
  if |b| == 0 then false else if |a| == 0 then true else if a[0] != b[0] then a[0] < b[0] else StrLess(a[1..], b[1..])
}
datatype Cmp = Undef | CB(b: bool)
function NumLess(x: Num, y: Num): Cmp {
  if x.NaN? || y.NaN? then Undef
  else if x.Fin? && y.Fin? then CB(x.r < y.r)
  else if x.PInf? || y.NInf? then CB(false)
  else CB(true)
}
function Rel(a: J, b: J): Cmp {
  var pa := ToPrim(a); var pb := ToPrim(b);
  if pa.PStr? && pb.PStr? then CB(StrLess(pa.s, pb.s)) else NumLess(PNum(pa), PNum(pb))
}
predicate Lt(a: J, b: J) { Rel(a, b) == CB(true) }
predicate Ge(a: J, b: J) { Rel(a, b) == CB(false) }
predicate Truthy(v: Opt) {
  match v
  case None => false
  case Some(JNull) => false
  case Some(JBool(b)) => b
  case Some(JNum(r, _)) => r != 0.0
  case Some(JStr(s)) => |s| > 0
  case Some(_) => true
}

function N(n: int): J { JNum(n as real, []) }
function Field(data: J, k: seq<int>, d: J): J { Coalesce(Get(Some(data), k), d) }

const NAMES: seq<seq<int>> := [U("amount_below_threshold"), U("sanctions_clear"), U("kyc_complete"), U("travel_rule_threshold"), U("velocity_normal"), U("source_of_funds")]
const LABELS: seq<seq<int>> := [U("Amount Below Threshold"), U("Sanctions Screening Clear"), U("KYC Documentation Complete"), U("Travel Rule Threshold Compliance"), U("Transaction Velocity Within Bounds"), U("Source of Funds Verified")]
const COUNTS: seq<int> := [4, 8, 6, 10, 5, 12]
const SYSTEMS: seq<seq<int>> := [U("Groth16"), U("PLONK"), U("Groth16"), U("PLONK"), U("Groth16"), U("STARK")]
// Names a plain object inherits from Object.prototype: PREDICATES[name] finds a function or Object.prototype itself.
const PROTO: seq<seq<int>> := [U("constructor"), U("__defineGetter__"), U("__defineSetter__"), U("hasOwnProperty"), U("__lookupGetter__"), U("__lookupSetter__"), U("isPrototypeOf"), U("propertyIsEnumerable"), U("toString"), U("valueOf"), U("__proto__"), U("toLocaleString")]

function IndexIn(xs: seq<seq<int>>, k: seq<int>): nat requires k in xs ensures IndexIn(xs, k) < |xs| && xs[IndexIn(xs, k)] == k decreases |xs| {
  if xs[0] == k then 0 else 1 + IndexIn(xs[1..], k)
}

predicate PredCheck(i: nat, data: J) {
  if i == 0 then Lt(Field(data, U("amount"), N(0)), Field(data, U("threshold"), N(10000)))
  else if i == 1 then !Truthy(Some(Field(data, U("on_sanctions_list"), JBool(false))))
  else if i == 2 then Ge(Field(data, U("kyc_level"), N(0)), Field(data, U("required_kyc_level"), N(2)))
  else if i == 3 then !(Ge(Field(data, U("amount"), N(0)), N(1000)) && !(Truthy(Get(Some(data), U("originator_info"))) && Truthy(Get(Some(data), U("beneficiary_info")))))
  else if i == 4 then Lt(Field(data, U("tx_count_24h"), N(0)), Field(data, U("velocity_limit"), N(50)))
  else Field(data, U("source_of_funds_verified"), JBool(false)) == JBool(true)
}

// The generator: s = (1664525 * s + 1013904223) & 0xFFFFFFFF, a signed 32-bit integer; each draw is (s >>> 0) / 0xFFFFFFFF.
const TWO32: int := 4294967296
function I32(t: int): int { var m := t % TWO32; if m >= 2147483648 then m - TWO32 else m }
function Trunc(r: real): int { if r >= 0.0 then r.Floor else -((-r).Floor) }
function First(x: Num): int { match x case Fin(r) => I32(Trunc(1664525.0 * r + 1013904223.0)) case _ => 0 }
function Next(s: int): int { I32(1664525 * s + 1013904223) }
function States(s: int, n: nat): seq<int> ensures |States(s, n)| == n decreases n { if n == 0 then [] else [s] + States(Next(s), n - 1) }
function Rng(s: int): real { ((s % TWO32) as real) / 4294967295.0 }
function ByteOf(s: int): int { (Rng(s) * 256.0).Floor }

function HD(d: int): int { if d < 10 then '0' as int + d else 'a' as int + d - 10 }
function ToHex(n: nat): seq<int> decreases n { if n < 16 then [HD(n)] else ToHex(n / 16) + [HD(n % 16)] }
function Pad2(t: seq<int>): seq<int> { if |t| < 2 then ['0' as int] + t else t }
function HexAll(st: seq<int>): seq<int> decreases |st| {
  if |st| == 0 then [] else (var b := ByteOf(st[0]); if b >= 0 then Pad2(ToHex(b)) else []) + HexAll(st[1..])
}
function IntStr(n: nat): seq<int> decreases n { if n < 10 then ['0' as int + n] else IntStr(n / 10) + ['0' as int + n % 10] }
function Upper(s: seq<int>): seq<int> decreases |s| {
  if |s| == 0 then [] else [if 'a' as int <= s[0] <= 'z' as int then s[0] - 32 else s[0]] + Upper(s[1..])
}

function MakeChecks(st: seq<int>, n: nat, passed: bool): seq<Check> requires |st| == 32 + n {
  seq(n, i requires 0 <= i < n => Check(i, U("Constraint ") + IntStr(i + 1), if i == 0 then passed else passed || Rng(st[31 + i]) > 0.5))
}

opaque function Compute(pp: Opt): Out {
  if pp.None? || pp.v.JNull? then Throws else
  var seed := Coalesce(Get(pp, U("seed")), JNum(42.0, U("42")));
  var pt := Coalesce(Get(pp, U("predicate_type")), JStr(U("amount_below_threshold")));
  var data := Coalesce(Get(pp, U("data")), JObj([]));
  var key := Text(pt);
  if key !in NAMES && key !in PROTO then Unknown(U("INVALID"), pt, U("Unknown predicate: ") + key, [], [U("ZK_PROOF_INVALID_PREDICATE")])
  else
    var known := key in NAMES;
    var idx := if known then IndexIn(NAMES, key) else 0;
    var passed := known && PredCheck(idx, data);
    var n := if known then COUNTS[idx] else 0;
    var st := States(First(PNum(ToPrim(seed))), 32 + n);
    if !passed && !pt.JStr? then Throws
    else
      var flags := if passed then [U("ZK_PROOF_VALID"), U("ZK_") + SYSTEMS[idx] + U("_VERIFIED")] else [U("ZK_PROOF_INVALID"), U("ZK_PREDICATE_") + Upper(pt.s) + U("_FAILED")];
      Proof(if passed then U("VALID") else U("INVALID"), passed, pt,
        if known then AText(LABELS[idx]) else NoText, if known then AText(SYSTEMS[idx]) else NoText, if known then AnInt(n) else NoInt,
        HexAll(st[..32]), if known then Fin((n * (if SYSTEMS[idx] == U("STARK") then 12 else 8)) as real) else NaN,
        MakeChecks(st, n, passed), flags)
}

// ---- Specification helpers, written apart from the model and opaque ----

opaque function SFind(ps: seq<(seq<int>, J)>, k: seq<int>): Opt decreases |ps| { if ps == [] then None else if ps[0].0 != k then SFind(ps[1..], k) else Some(ps[0].1) }
opaque function SMem(x: Opt, k: seq<int>): Opt { match x case Some(JObj(ps)) => SFind(ps, k) case _ => None }
opaque function SOr(v: Opt, d: J): J { match v case Some(JNull) => d case Some(x) => x case None => d }
opaque predicate SNoPP(pp: Opt) { pp == None || pp == Some(JNull) }
opaque function SPT(pp: Opt): J { SOr(SMem(pp, U("predicate_type")), JStr(U("amount_below_threshold"))) }
opaque function SData(pp: Opt, k: seq<int>): Opt { SMem(Some(SOr(SMem(pp, U("data")), JObj([]))), k) }
opaque function SNum(n: int): J { JNum(n as real, []) }
// String(v) as JavaScript writes it.
opaque function SStr(v: J): seq<int> decreases v, 1 + (if v.JArr? then |v.a| else 0) {
  match v
  case JStr(s) => s
  case JNum(_, t) => t
  case JBool(b) => if !b then U("false") else U("true")
  case JNull => U("null")
  case JObj(_) => U("[object Object]")
  case JArr(a) => SJoin(v, 0)
}
opaque function SJoin(v: J, i: nat): seq<int> requires v.JArr? decreases v, |v.a| - i {
  if i < |v.a| then (if v.a[i] == JNull then [] else SStr(v.a[i])) + (if i == |v.a| - 1 then [] else [44] + SJoin(v, i + 1)) else []
}
opaque function SKey(pp: Opt): seq<int> { SStr(SPT(pp)) }
// JavaScript's relational comparison: two texts compare by code units, anything else as numbers.
opaque predicate SText(v: J) { v.JStr? || v.JArr? || v.JObj? }
opaque function SToNum(v: J): Num { match v case JNum(r, _) => Fin(r) case JBool(b) => Fin(if b then 1.0 else 0.0) case JNull => Fin(0.0) case _ => StringToNumber(SStr(v)) }
opaque predicate SLex(a: seq<int>, b: seq<int>) { exists k :: 0 <= k <= |a| && k < |b| && a[..k] == b[..k] && (k == |a| || a[k] < b[k]) }
opaque predicate SNLt(x: Num, y: Num) { !x.NaN? && !y.NaN? && ((x.Fin? && y.Fin? && x.r < y.r) || (x.NInf? && !y.NInf?) || (y.PInf? && !x.PInf?)) }
opaque predicate SLt(a: J, b: J) { if SText(a) && SText(b) then SLex(SStr(a), SStr(b)) else SNLt(SToNum(a), SToNum(b)) }
opaque predicate SGe(a: J, b: J) { if SText(a) && SText(b) then !SLex(SStr(a), SStr(b)) else !SToNum(a).NaN? && !SToNum(b).NaN? && !SNLt(SToNum(a), SToNum(b)) }
opaque predicate STruthy(v: Opt) { match v case Some(JBool(b)) => b case Some(JNum(r, _)) => r != 0.0 case Some(JStr(s)) => s != [] case Some(JArr(_)) => true case Some(JObj(_)) => true case _ => false }

const SKNOWN: set<seq<int>> := {U("amount_below_threshold"), U("sanctions_clear"), U("kyc_complete"), U("travel_rule_threshold"), U("velocity_normal"), U("source_of_funds")}
const SFOUND: set<seq<int>> := SKNOWN + {U("constructor"), U("__defineGetter__"), U("__defineSetter__"), U("hasOwnProperty"), U("__lookupGetter__"), U("__lookupSetter__"), U("isPrototypeOf"), U("propertyIsEnumerable"), U("toString"), U("valueOf"), U("__proto__"), U("toLocaleString")}
opaque function SLabel(k: seq<int>): seq<int> {
  if k == U("amount_below_threshold") then U("Amount Below Threshold") else if k == U("sanctions_clear") then U("Sanctions Screening Clear")
  else if k == U("kyc_complete") then U("KYC Documentation Complete") else if k == U("travel_rule_threshold") then U("Travel Rule Threshold Compliance")
  else if k == U("velocity_normal") then U("Transaction Velocity Within Bounds") else U("Source of Funds Verified")
}
opaque function SSys(k: seq<int>): seq<int> { if k == U("source_of_funds") then U("STARK") else if k == U("sanctions_clear") || k == U("travel_rule_threshold") then U("PLONK") else U("Groth16") }
opaque function SCount(k: seq<int>): int {
  if k == U("amount_below_threshold") then 4 else if k == U("sanctions_clear") then 8 else if k == U("kyc_complete") then 6
  else if k == U("travel_rule_threshold") then 10 else if k == U("velocity_normal") then 5 else 12
}
// The generator in unsigned form: u = (1664525 * u + 1013904223) mod 2^32, starting from the seed's first step.
opaque function STrunc(r: real): int { if r < 0.0 then -((-r).Floor) else r.Floor }
opaque function SU1(pp: Opt): int { var x := SToNum(SOr(SMem(pp, U("seed")), JNum(42.0, U("42")))); if x.Fin? then STrunc(1664525.0 * x.r + 1013904223.0) % 4294967296 else 0 }
opaque function SIter(u: int, n: nat): int decreases n { if n == 0 then u else SIter((1664525 * u + 1013904223) % 4294967296, n - 1) }
opaque function SByte(u: int): int { 256 * u / 4294967295 }
opaque function SHD(d: int): int { if d <= 9 then 48 + d else 87 + d }
opaque function SHex(b: int): seq<int> { if b == 256 then U("100") else if 0 <= b < 256 then [SHD(b / 16), SHD(b % 16)] else [] }
opaque function SCommit(u: int, n: nat): seq<int> decreases n { if n == 0 then [] else SHex(SByte(u)) + SCommit((1664525 * u + 1013904223) % 4294967296, n - 1) }
opaque function SDec(n: nat): seq<int> decreases n { if n >= 10 then SDec(n / 10) + [48 + n % 10] else [48 + n] }
opaque function SUpper(s: seq<int>): seq<int> { seq(|s|, i requires 0 <= i < |s| => if 97 <= s[i] <= 122 then s[i] - 32 else s[i]) }

// ---- Lemmas: the model agrees with the specification ----

lemma FindSame(ps: seq<(seq<int>, J)>, k: seq<int>) ensures SFind(ps, k) == Lookup(ps, k) decreases |ps| { reveal SFind(); if ps != [] { FindSame(ps[1..], k); } }
lemma MemSame(x: Opt, k: seq<int>) ensures SMem(x, k) == Get(x, k) { reveal SMem(); if x.Some? && x.v.JObj? { FindSame(x.v.o, k); } }
lemma OrSame(v: Opt, d: J) ensures SOr(v, d) == Coalesce(v, d) { reveal SOr(); }
lemma StrSame(v: J) ensures SStr(v) == Text(v) decreases v, 1 + (if v.JArr? then |v.a| else 0) { reveal SStr(); if v.JArr? { JoinSame(v, 0); } }
lemma JoinSame(v: J, i: nat) requires v.JArr? ensures SJoin(v, i) == JoinFrom(v, i) decreases v, |v.a| - i {
  reveal SJoin();
  if i < |v.a| { if v.a[i] != JNull { StrSame(v.a[i]); } if i != |v.a| - 1 { JoinSame(v, i + 1); } }
}
lemma LexSame(a: seq<int>, b: seq<int>) ensures SLex(a, b) <==> StrLess(a, b) decreases |a| {
  reveal SLex();
  if |b| == 0 {
  } else if |a| == 0 {
    assert a[..0] == b[..0];
  } else if a[0] != b[0] {
    if a[0] < b[0] { assert a[..0] == b[..0]; }
    else {
      forall k | 0 <= k <= |a| && k < |b| && a[..k] == b[..k] ensures !(k == |a| || a[k] < b[k]) { if k > 0 { assert a[..k][0] == a[0] && b[..k][0] == b[0]; } }
    }
  } else {
    LexSame(a[1..], b[1..]);
    if StrLess(a[1..], b[1..]) {
      var k :| 0 <= k <= |a[1..]| && k < |b[1..]| && a[1..][..k] == b[1..][..k] && (k == |a[1..]| || a[1..][k] < b[1..][k]);
      assert a[..k + 1] == [a[0]] + a[1..][..k] && b[..k + 1] == [b[0]] + b[1..][..k];
    } else if SLex(a, b) {
      var k :| 0 <= k <= |a| && k < |b| && a[..k] == b[..k] && (k == |a| || a[k] < b[k]);
      assert k > 0;
      assert a[1..][..k - 1] == a[..k][1..] && b[1..][..k - 1] == b[..k][1..];
      assert false;
    }
  }
}
lemma NumSame(v: J) ensures SToNum(v) == PNum(ToPrim(v)) && (SText(v) <==> ToPrim(v).PStr?) && (ToPrim(v).PStr? ==> ToPrim(v).s == SStr(v)) {
  reveal SToNum(), SText(); StrSame(v);
}
lemma RelSame(a: J, b: J) ensures (SLt(a, b) <==> Lt(a, b)) && (SGe(a, b) <==> Ge(a, b)) {
  reveal SLt(), SGe(), SNLt(); NumSame(a); NumSame(b);
  if ToPrim(a).PStr? && ToPrim(b).PStr? { LexSame(SStr(a), SStr(b)); }
}
lemma TruthySame(v: Opt) ensures STruthy(v) == Truthy(v) && Truthy(Some(Coalesce(v, JBool(false)))) == Truthy(v) { reveal STruthy(); }

lemma ModShift(t: int, q: int) ensures (t + q * TWO32) % TWO32 == t % TWO32 {
  var a := (t + q * TWO32) / TWO32; var b := t / TWO32;
  assert t + q * TWO32 == a * TWO32 + (t + q * TWO32) % TWO32;
  assert t == b * TWO32 + t % TWO32;
  var d := (t + q * TWO32) % TWO32 - t % TWO32;
  assert d == (b + q - a) * TWO32;
  if b + q - a > 0 { assert d >= TWO32; } else if b + q - a < 0 { assert d <= -TWO32; }
}
lemma I32Mod(t: int) ensures I32(t) % TWO32 == t % TWO32 && -2147483648 <= I32(t) < 2147483648 { var m := t % TWO32; if m >= 2147483648 { ModShift(m, -1); } }
lemma NextMod(s: int) ensures Next(s) % TWO32 == (1664525 * (s % TWO32) + 1013904223) % TWO32 {
  I32Mod(1664525 * s + 1013904223);
  var q := s / TWO32; var r := s % TWO32;
  assert s == q * TWO32 + r;
  assert 1664525 * s + 1013904223 == (1664525 * r + 1013904223) + (1664525 * q) * TWO32;
  ModShift(1664525 * r + 1013904223, 1664525 * q);
}
lemma StatesLen(s: int, n: nat) ensures |States(s, n)| == n decreases n { if n > 0 { StatesLen(Next(s), n - 1); } }
lemma StatesIter(s: int, n: nat, k: nat) requires k < n ensures |States(s, n)| == n && States(s, n)[k] % TWO32 == SIter(s % TWO32, k) decreases n {
  reveal SIter(); StatesLen(s, n);
  if k > 0 { StatesIter(Next(s), n - 1, k - 1); NextMod(s); }
}
lemma StatesPrefix(s: int, m: nat, p: nat) requires p <= m ensures |States(s, m)| == m && States(s, m)[..p] == States(s, p) decreases p {
  StatesLen(s, m);
  if p > 0 { StatesPrefix(Next(s), m - 1, p - 1); }
}
lemma ByteSame(s: int) ensures ByteOf(s) == SByte(s % TWO32) && 0 <= ByteOf(s) <= 256 {
  reveal SByte();
  var u := s % TWO32; var q := 256 * u / 4294967295; var r := 256 * u % 4294967295;
  assert 256 * u == q * 4294967295 + r && 0 <= r < 4294967295;
  var x := Rng(s) * 256.0;
  assert x == (256 * u) as real / 4294967295.0;
  assert (256 * u) as real == q as real * 4294967295.0 + r as real;
  assert x == q as real + r as real / 4294967295.0;
  assert q as real <= x < q as real + 1.0;
  assert x.Floor == q;
  assert q <= 256;
}
lemma HexSame(b: int) requires 0 <= b <= 256 ensures Pad2(ToHex(b)) == SHex(b) {
  reveal SHex(), SHD();
  if b == 256 { assert ToHex(256) == ToHex(16) + [HD(0)]; assert ToHex(16) == ToHex(1) + [HD(0)]; }
}
lemma CommitSame(s: int, n: nat) ensures HexAll(States(s, n)) == SCommit(s % TWO32, n) decreases n {
  reveal SCommit();
  if n > 0 {
    var st := States(s, n);
    assert st[0] == s && st[1..] == States(Next(s), n - 1);
    ByteSame(s); HexSame(ByteOf(s)); CommitSame(Next(s), n - 1); NextMod(s);
  }
}
lemma RngHalf(s: int) ensures Rng(s) > 0.5 <==> s % TWO32 >= 2147483648 { }
lemma UpperSame(s: seq<int>) ensures Upper(s) == SUpper(s) decreases |s| {
  reveal SUpper();
  if |s| > 0 { UpperSame(s[1..]); assert forall i :: 0 <= i < |s| - 1 ==> SUpper(s)[i + 1] == SUpper(s[1..])[i]; }
}
lemma DecSame(n: nat) ensures IntStr(n) == SDec(n) decreases n { reveal SDec(); if n >= 10 { DecSame(n / 10); } }
lemma Distinct()
  ensures U("amount_below_threshold") != U("sanctions_clear") && U("amount_below_threshold") != U("kyc_complete") && U("amount_below_threshold") != U("travel_rule_threshold") && U("amount_below_threshold") != U("velocity_normal") && U("amount_below_threshold") != U("source_of_funds")
  ensures U("sanctions_clear") != U("kyc_complete") && U("sanctions_clear") != U("travel_rule_threshold") && U("sanctions_clear") != U("velocity_normal") && U("sanctions_clear") != U("source_of_funds")
  ensures U("kyc_complete") != U("travel_rule_threshold") && U("kyc_complete") != U("velocity_normal") && U("kyc_complete") != U("source_of_funds")
  ensures U("travel_rule_threshold") != U("velocity_normal") && U("travel_rule_threshold") != U("source_of_funds") && U("velocity_normal") != U("source_of_funds")
{
  assert |U("amount_below_threshold")| == 22 && |U("sanctions_clear")| == 15 && |U("kyc_complete")| == 12 && |U("travel_rule_threshold")| == 21 && |U("velocity_normal")| == 15 && |U("source_of_funds")| == 15;
  assert U("sanctions_clear")[0] == 115 && U("velocity_normal")[0] == 118 && U("source_of_funds")[0] == 115 && U("sanctions_clear")[1] == 97 && U("source_of_funds")[1] == 111;
}
lemma TableSame(key: seq<int>)
  ensures (key in NAMES <==> key in SKNOWN) && (key in NAMES || key in PROTO <==> key in SFOUND)
  ensures key in NAMES ==> var i := IndexIn(NAMES, key); LABELS[i] == SLabel(key) && SYSTEMS[i] == SSys(key) && COUNTS[i] == SCount(key)
  ensures key == U("amount_below_threshold") ==> IndexIn(NAMES, key) == 0
  ensures key == U("sanctions_clear") ==> IndexIn(NAMES, key) == 1
  ensures key == U("kyc_complete") ==> IndexIn(NAMES, key) == 2
  ensures key == U("travel_rule_threshold") ==> IndexIn(NAMES, key) == 3
  ensures key == U("velocity_normal") ==> IndexIn(NAMES, key) == 4
  ensures key == U("source_of_funds") ==> IndexIn(NAMES, key) == 5
{
  reveal SLabel(), SSys(), SCount(); Distinct();
}
lemma Basics(pp: Opt)
  ensures SNoPP(pp) <==> pp.None? || pp.v.JNull?
  ensures SPT(pp) == Coalesce(Get(pp, U("predicate_type")), JStr(U("amount_below_threshold"))) && SKey(pp) == Text(SPT(pp))
  ensures forall k :: SData(pp, k) == Get(Some(Coalesce(Get(pp, U("data")), JObj([]))), k)
  ensures SU1(pp) == First(PNum(ToPrim(Coalesce(Get(pp, U("seed")), JNum(42.0, U("42")))))) % TWO32
  ensures forall n: int :: SNum(n) == N(n)
{
  reveal SNoPP(), SPT(), SData(), SKey(), SU1(), STrunc(), SNum();
  MemSame(pp, U("predicate_type")); OrSame(Get(pp, U("predicate_type")), JStr(U("amount_below_threshold"))); StrSame(SPT(pp));
  MemSame(pp, U("data")); OrSame(Get(pp, U("data")), JObj([]));
  forall k ensures SData(pp, k) == Get(Some(Coalesce(Get(pp, U("data")), JObj([]))), k) { MemSame(Some(Coalesce(Get(pp, U("data")), JObj([]))), k); }
  MemSame(pp, U("seed")); OrSame(Get(pp, U("seed")), JNum(42.0, U("42"))); var sd := Coalesce(Get(pp, U("seed")), JNum(42.0, U("42"))); NumSame(sd);
  var x := PNum(ToPrim(sd)); if x.Fin? { I32Mod(Trunc(1664525.0 * x.r + 1013904223.0)); }
}

// ---- The properties of Compute, one group of clauses per lemma ----

lemma FA(pp: Opt)
  ensures var o := Compute(pp); o.Throws? <==> SNoPP(pp) || (SKey(pp) in SFOUND && !SPT(pp).JStr? && !(o.Proof? && o.passed))
  ensures var o := Compute(pp); !SNoPP(pp) ==> (o.Unknown? <==> SKey(pp) !in SFOUND)
  ensures var o := Compute(pp); o.Unknown? ==> o.result == U("INVALID") && o.pt == SPT(pp) && o.err == U("Unknown predicate: ") + SKey(pp) && o.checks == [] && o.flags == [U("ZK_PROOF_INVALID_PREDICATE")]
  ensures var o := Compute(pp); o.Proof? ==> o.pt == SPT(pp) && o.result == (if o.passed then U("VALID") else U("INVALID"))
{
  reveal Compute(); Basics(pp); TableSame(SKey(pp));
}
lemma FB(pp: Opt)
  ensures var o := Compute(pp); o.Proof? && SKey(pp) in SKNOWN ==> o.lbl == AText(SLabel(SKey(pp))) && o.system == AText(SSys(SKey(pp))) && o.count == AnInt(SCount(SKey(pp)))
  ensures var o := Compute(pp); o.Proof? && SKey(pp) !in SKNOWN ==> !o.passed && o.lbl == NoText && o.system == NoText && o.count == NoInt && o.ms == NaN && o.checks == []
  ensures var o := Compute(pp); o.Proof? && o.count.AnInt? ==> o.ms == Fin((o.count.n * (if o.system == AText(U("STARK")) then 12 else 8)) as real)
{
  reveal Compute(); Basics(pp); TableSame(SKey(pp));
}
lemma FC(pp: Opt)
  ensures var o := Compute(pp); o.Proof? ==> o.commitment == SCommit(SU1(pp), 32)
{
  reveal Compute(); Basics(pp);
  if !(pp.None? || pp.v.JNull?) {
    var seed := Coalesce(Get(pp, U("seed")), JNum(42.0, U("42")));
    var s1 := First(PNum(ToPrim(seed)));
    forall m: nat | m >= 32 ensures HexAll(States(s1, m)[..32]) == SCommit(SU1(pp), 32) { StatesPrefix(s1, m, 32); CommitSame(s1, 32); }
  }
}
lemma FD(pp: Opt)
  ensures var o := Compute(pp); o.Proof? && o.count.AnInt? ==> |o.checks| == o.count.n && forall i :: 0 <= i < |o.checks| ==> o.checks[i].index == i && o.checks[i].lbl == U("Constraint ") + SDec(i + 1)
  ensures var o := Compute(pp); o.Proof? ==> forall i :: 0 <= i < |o.checks| ==> o.checks[i].satisfied == (o.passed || (i > 0 && SIter(SU1(pp), 31 + i) >= 2147483648))
{
  reveal Compute(); Basics(pp);
  forall n: nat ensures IntStr(n) == SDec(n) { DecSame(n); }
  if !(pp.None? || pp.v.JNull?) {
    var seed := Coalesce(Get(pp, U("seed")), JNum(42.0, U("42")));
    var s1 := First(PNum(ToPrim(seed)));
    var pt := Coalesce(Get(pp, U("predicate_type")), JStr(U("amount_below_threshold")));
    var key := Text(pt);
    var n := if key in NAMES then COUNTS[IndexIn(NAMES, key)] else 0;
    var st := States(s1, 32 + n);
    forall j | 31 < j < 31 + n ensures Rng(st[j]) > 0.5 <==> SIter(SU1(pp), j) >= 2147483648 { StatesIter(s1, 32 + n, j); RngHalf(st[j]); }
  }
}
lemma FE(pp: Opt)
  ensures var o := Compute(pp); o.Proof? && o.passed ==> o.flags == [U("ZK_PROOF_VALID"), U("ZK_") + SSys(SKey(pp)) + U("_VERIFIED")]
  ensures var o := Compute(pp); o.Proof? && !o.passed ==> o.flags == [U("ZK_PROOF_INVALID"), U("ZK_PREDICATE_") + SUpper(SKey(pp)) + U("_FAILED")]
{
  reveal Compute(); Basics(pp); TableSame(SKey(pp));
  if SPT(pp).JStr? { UpperSame(SPT(pp).s); }
}
lemma FP(pp: Opt)
  ensures var o := Compute(pp); !SNoPP(pp) && SKey(pp) == U("amount_below_threshold") ==> (o.Proof? && o.passed <==> SLt(SOr(SData(pp, U("amount")), SNum(0)), SOr(SData(pp, U("threshold")), SNum(10000))))
  ensures var o := Compute(pp); !SNoPP(pp) && SKey(pp) == U("sanctions_clear") ==> (o.Proof? && o.passed <==> !STruthy(SData(pp, U("on_sanctions_list"))))
  ensures var o := Compute(pp); !SNoPP(pp) && SKey(pp) == U("kyc_complete") ==> (o.Proof? && o.passed <==> SGe(SOr(SData(pp, U("kyc_level")), SNum(0)), SOr(SData(pp, U("required_kyc_level")), SNum(2))))
  ensures var o := Compute(pp); !SNoPP(pp) && SKey(pp) == U("travel_rule_threshold") ==> (o.Proof? && o.passed <==> !(SGe(SOr(SData(pp, U("amount")), SNum(0)), SNum(1000)) && !(STruthy(SData(pp, U("originator_info"))) && STruthy(SData(pp, U("beneficiary_info"))))))
  ensures var o := Compute(pp); !SNoPP(pp) && SKey(pp) == U("velocity_normal") ==> (o.Proof? && o.passed <==> SLt(SOr(SData(pp, U("tx_count_24h")), SNum(0)), SOr(SData(pp, U("velocity_limit")), SNum(50))))
  ensures var o := Compute(pp); !SNoPP(pp) && SKey(pp) == U("source_of_funds") ==> (o.Proof? && o.passed <==> SData(pp, U("source_of_funds_verified")) == Some(JBool(true)))
{
  reveal Compute(); Basics(pp); TableSame(SKey(pp)); reveal SOr();
  forall a, b ensures (SLt(a, b) <==> Lt(a, b)) && (SGe(a, b) <==> Ge(a, b)) { RelSame(a, b); }
  forall v ensures STruthy(v) == Truthy(v) && Truthy(Some(Coalesce(v, JBool(false)))) == Truthy(v) { TruthySame(v); }
  forall v: Opt, d ensures SOr(v, d) == Coalesce(v, d) { OrSame(v, d); }
}

// ---- The twin ----

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.Throws? <==> SNoPP(pp) || (SKey(pp) in SFOUND && !SPT(pp).JStr? && !(o.Proof? && o.passed))
  ensures !SNoPP(pp) ==> (o.Unknown? <==> SKey(pp) !in SFOUND)
  ensures o.Unknown? ==> o.result == U("INVALID") && o.pt == SPT(pp) && o.err == U("Unknown predicate: ") + SKey(pp) && o.checks == [] && o.flags == [U("ZK_PROOF_INVALID_PREDICATE")]
  ensures o.Proof? ==> o.pt == SPT(pp) && o.result == (if o.passed then U("VALID") else U("INVALID"))
  ensures o.Proof? && SKey(pp) in SKNOWN ==> o.lbl == AText(SLabel(SKey(pp))) && o.system == AText(SSys(SKey(pp))) && o.count == AnInt(SCount(SKey(pp)))
  ensures o.Proof? && SKey(pp) !in SKNOWN ==> !o.passed && o.lbl == NoText && o.system == NoText && o.count == NoInt && o.ms == NaN && o.checks == []
  ensures o.Proof? && o.count.AnInt? ==> o.ms == Fin((o.count.n * (if o.system == AText(U("STARK")) then 12 else 8)) as real)
  ensures o.Proof? ==> o.commitment == SCommit(SU1(pp), 32)
  ensures o.Proof? && o.count.AnInt? ==> |o.checks| == o.count.n && forall i :: 0 <= i < |o.checks| ==> o.checks[i].index == i && o.checks[i].lbl == U("Constraint ") + SDec(i + 1)
  ensures o.Proof? ==> forall i :: 0 <= i < |o.checks| ==> o.checks[i].satisfied == (o.passed || (i > 0 && SIter(SU1(pp), 31 + i) >= 2147483648))
  ensures o.Proof? && o.passed ==> o.flags == [U("ZK_PROOF_VALID"), U("ZK_") + SSys(SKey(pp)) + U("_VERIFIED")]
  ensures o.Proof? && !o.passed ==> o.flags == [U("ZK_PROOF_INVALID"), U("ZK_PREDICATE_") + SUpper(SKey(pp)) + U("_FAILED")]
  ensures !SNoPP(pp) && SKey(pp) == U("amount_below_threshold") ==> (o.Proof? && o.passed <==> SLt(SOr(SData(pp, U("amount")), SNum(0)), SOr(SData(pp, U("threshold")), SNum(10000))))
  ensures !SNoPP(pp) && SKey(pp) == U("sanctions_clear") ==> (o.Proof? && o.passed <==> !STruthy(SData(pp, U("on_sanctions_list"))))
  ensures !SNoPP(pp) && SKey(pp) == U("kyc_complete") ==> (o.Proof? && o.passed <==> SGe(SOr(SData(pp, U("kyc_level")), SNum(0)), SOr(SData(pp, U("required_kyc_level")), SNum(2))))
  ensures !SNoPP(pp) && SKey(pp) == U("travel_rule_threshold") ==> (o.Proof? && o.passed <==> !(SGe(SOr(SData(pp, U("amount")), SNum(0)), SNum(1000)) && !(STruthy(SData(pp, U("originator_info"))) && STruthy(SData(pp, U("beneficiary_info"))))))
  ensures !SNoPP(pp) && SKey(pp) == U("velocity_normal") ==> (o.Proof? && o.passed <==> SLt(SOr(SData(pp, U("tx_count_24h")), SNum(0)), SOr(SData(pp, U("velocity_limit")), SNum(50))))
  ensures !SNoPP(pp) && SKey(pp) == U("source_of_funds") ==> (o.Proof? && o.passed <==> SData(pp, U("source_of_funds_verified")) == Some(JBool(true)))
{
  o := Compute(pp);
  FA(pp); FB(pp); FC(pp); FD(pp); FE(pp); FP(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out) {
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt) {
  var o := TwinCompute(pp);
  assert o.Throws? <==> SNoPP(pp) || (SKey(pp) in SFOUND && !SPT(pp).JStr? && !(o.Proof? && o.passed));
  assert !SNoPP(pp) ==> (o.Unknown? <==> SKey(pp) !in SFOUND);
  assert o.Unknown? ==> o.result == U("INVALID") && o.pt == SPT(pp) && o.err == U("Unknown predicate: ") + SKey(pp) && o.checks == [] && o.flags == [U("ZK_PROOF_INVALID_PREDICATE")];
  assert o.Proof? ==> o.pt == SPT(pp) && o.result == (if o.passed then U("VALID") else U("INVALID"));
  assert o.Proof? && SKey(pp) in SKNOWN ==> o.lbl == AText(SLabel(SKey(pp))) && o.system == AText(SSys(SKey(pp))) && o.count == AnInt(SCount(SKey(pp)));
  assert o.Proof? && SKey(pp) !in SKNOWN ==> !o.passed && o.lbl == NoText && o.system == NoText && o.count == NoInt && o.ms == NaN && o.checks == [];
  assert o.Proof? && o.count.AnInt? ==> o.ms == Fin((o.count.n * (if o.system == AText(U("STARK")) then 12 else 8)) as real);
  assert o.Proof? ==> o.commitment == SCommit(SU1(pp), 32);
  assert o.Proof? && o.count.AnInt? ==> |o.checks| == o.count.n && forall i :: 0 <= i < |o.checks| ==> o.checks[i].index == i && o.checks[i].lbl == U("Constraint ") + SDec(i + 1);
  assert o.Proof? ==> forall i :: 0 <= i < |o.checks| ==> o.checks[i].satisfied == (o.passed || (i > 0 && SIter(SU1(pp), 31 + i) >= 2147483648));
  assert o.Proof? && o.passed ==> o.flags == [U("ZK_PROOF_VALID"), U("ZK_") + SSys(SKey(pp)) + U("_VERIFIED")];
  assert o.Proof? && !o.passed ==> o.flags == [U("ZK_PROOF_INVALID"), U("ZK_PREDICATE_") + SUpper(SKey(pp)) + U("_FAILED")];
  assert !SNoPP(pp) && SKey(pp) == U("amount_below_threshold") ==> (o.Proof? && o.passed <==> SLt(SOr(SData(pp, U("amount")), SNum(0)), SOr(SData(pp, U("threshold")), SNum(10000))));
  assert !SNoPP(pp) && SKey(pp) == U("sanctions_clear") ==> (o.Proof? && o.passed <==> !STruthy(SData(pp, U("on_sanctions_list"))));
  assert !SNoPP(pp) && SKey(pp) == U("kyc_complete") ==> (o.Proof? && o.passed <==> SGe(SOr(SData(pp, U("kyc_level")), SNum(0)), SOr(SData(pp, U("required_kyc_level")), SNum(2))));
  assert !SNoPP(pp) && SKey(pp) == U("travel_rule_threshold") ==> (o.Proof? && o.passed <==> !(SGe(SOr(SData(pp, U("amount")), SNum(0)), SNum(1000)) && !(STruthy(SData(pp, U("originator_info"))) && STruthy(SData(pp, U("beneficiary_info"))))));
  assert !SNoPP(pp) && SKey(pp) == U("velocity_normal") ==> (o.Proof? && o.passed <==> SLt(SOr(SData(pp, U("tx_count_24h")), SNum(0)), SOr(SData(pp, U("velocity_limit")), SNum(50))));
  assert !SNoPP(pp) && SKey(pp) == U("source_of_funds") ==> (o.Proof? && o.passed <==> SData(pp, U("source_of_funds_verified")) == Some(JBool(true)));
}

// ---- Witnesses ----

// The default seed 42: the first state is 1083814273, whose byte is 0x40, and the next byte is 0x16 (the published commitment starts "4016").
// The largest state 2^32 - 1 draws exactly 1, so its byte is 256 and is written with three digits.
lemma WitnessGenerator()
  ensures First(Fin(42.0)) == 1083814273 && SU1(Some(JObj([]))) == 1083814273
  ensures SCommit(1083814273, 2) == U("4016")
  ensures SByte(4294967295) == 256 && SHex(256) == U("100") && ByteOf(-1) == 256
{
  reveal SCommit(), SHex(), SHD(), SByte(); Basics(Some(JObj([])));
  assert Trunc(1664525.0 * 42.0 + 1013904223.0) == 1083814273;
  assert (1664525 * 1083814273 + 1013904223) % 4294967296 == 378494188;
  assert Rng(-1) == 1.0;
}
// Comparisons as JavaScript makes them: two texts by code units, otherwise as numbers (empty text is 0, true is 1); an object compares as the text [object Object].
lemma WitnessCompare()
  ensures !Lt(JStr(U("9")), JStr(U("10"))) && Lt(JNum(-1.0, U("-1")), JStr([])) && Ge(JBool(true), JStr([]))
  ensures Lt(JStr(U("[")), JObj([])) && !Ge(JStr(U("[")), JObj([]))
  ensures Text(JArr([JNum(1.0, U("1")), JNull, JStr(U("a"))])) == U("1,,a") && Text(JArr([JStr(U("kyc_complete"))])) == U("kyc_complete")
{
  assert U("9")[0] == 57 && U("10")[0] == 49;
  assert StringToNumber([]) == Fin(0.0);
  assert U("[")[0] == 91 && Text(JObj([]))[0] == 91 && |U("[")| == 1 && |Text(JObj([]))| == 15;
  assert StrLess(U("[")[1..], Text(JObj([]))[1..]);
}
// An unknown name: a number given as the predicate type is reported with its text.
lemma WitnessUnknown()
  ensures Compute(Some(JObj([(U("predicate_type"), JNum(5.0, U("5")))]))) == Unknown(U("INVALID"), JNum(5.0, U("5")), U("Unknown predicate: 5"), [], [U("ZK_PROOF_INVALID_PREDICATE")])
{
  reveal Compute();
  assert U("5") !in NAMES && U("5") !in PROTO;
}
