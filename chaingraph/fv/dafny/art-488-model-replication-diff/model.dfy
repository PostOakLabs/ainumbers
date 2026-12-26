// Dafny model of compute() for art-488-model-replication-diff, in exact arithmetic.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// JSON objects keep their key order (the driver passes each key once, in the order JavaScript holds them).
// The exponential function is a parameter E: the proof holds for any E that returns a non-negative number or +Infinity.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype Num = Fin(r: real) | PInf | NInf | NaN
datatype MR = NoR | AR(x: real)
datatype MN = NoN | AN(n: Num)
datatype MT = NoT | AT(t: seq<int>)
datatype Verdict = Replicated | NotReplicated | NotReplicable

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

// The smallest magnitude that a double operation rounds to Infinity: 2^1024 - 2^970.
const OVF: real := 179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792.0
// The double that the literal 1e-12 denotes, exactly.
const TINY: real := 0.00000000000099999999999999997988664762925561536725284350612952266601496376097202301025390625
const E21: real := 1000000000000000000000.0
const E10: real := 10000000000.0

// ---- property access as JavaScript does it for the keys this kernel reads ----
function Lookup(ps: seq<(seq<int>, J)>, k: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == k then Some(ps[0].1) else Lookup(ps[1..], k)
}
predicate IsDigit(c: int) { '0' as int <= c <= '9' as int }
function DigitsOf(s: seq<int>): int requires forall i :: 0 <= i < |s| ==> IsDigit(s[i]) ensures DigitsOf(s) >= 0 decreases |s| {
  if |s| == 0 then 0 else assert IsDigit(s[|s| - 1]); DigitsOf(s[..|s| - 1]) * 10 + (s[|s| - 1] - '0' as int)
}
// a canonical array index: "0" or digits without a leading zero
predicate IsIndex(k: seq<int>) { |k| > 0 && (forall i :: 0 <= i < |k| ==> IsDigit(k[i])) && (k[0] != '0' as int || |k| == 1) && |k| <= 10 }
function Get(x: Opt, k: seq<int>): Opt {
  if x.None? then None
  else match x.v
    case JObj(o) => Lookup(o, k)
    case JArr(a) => if k == U("length") then Some(JNum(|a| as real)) else if IsIndex(k) && DigitsOf(k) < |a| then Some(a[DigitsOf(k)]) else None
    case _ => None
}
predicate Truthy(v: J) { match v case JNull => false case JBool(b) => b case JNum(r) => r != 0.0 case JStr(s) => |s| > 0 case _ => true }
// x && x.key
function AndGet(x: Opt, k: seq<int>): Opt { if x.None? || !Truthy(x.v) then x else Get(x, k) }
predicate IsObj(x: Opt) { x.Some? && (x.v.JObj? || x.v.JArr?) }
// Object.keys
function Keys(x: Opt): seq<seq<int>> {
  if x.None? then [] else match x.v
    case JObj(o) => seq(|o|, i requires 0 <= i < |o| => o[i].0)
    case JArr(a) => seq(|a|, i requires 0 <= i < |a| => IntText(i))
    case _ => []
}
function FiniteNum(x: Opt): MR { if x.Some? && x.v.JNum? then AR(x.v.r) else NoR }

// ---- text ----
predicate IsWs(c: int) {
  c == 0x09 || c == 0x0B || c == 0x0C || c == 0x20 || c == 0xA0 || c == 0xFEFF || c == 0x0A || c == 0x0D || c == 0x2028 || c == 0x2029
  || c == 0x1680 || (0x2000 <= c <= 0x200A) || c == 0x202F || c == 0x205F || c == 0x3000
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function IntText(n: nat): seq<int> decreases n { if n < 10 then ['0' as int + n] else IntText(n / 10) + ['0' as int + n % 10] }
function Zeros(n: nat): seq<int> { seq(n, _ => '0' as int) }

// JavaScript String(value) for a JSON value; arrays join their elements with ",", null and undefined elements become "".
opaque function Str(v: J): seq<int> decreases v, 1 {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(r) => NumText(r)
  case JStr(s) => s
  case JObj(_) => U("[object Object]")
  case JArr(a) => Join(v, |a|)
}
// the first n elements of array v joined
function Join(v: J, n: nat): seq<int> requires v.JArr? && n <= |v.a| decreases v, 0, n {
  if n == 0 then [] else
  var last := v.a[n - 1];
  var t := if last.JNull? then [] else Str(last);
  if n == 1 then t else Join(v, n - 1) + [',' as int] + t
}
// s(v): String(v == null ? '' : v).trim()
function S(x: Opt): seq<int> { if x.None? || x.v.JNull? then [] else TrimR(TrimL(Str(x.v))) }
function ST(x: Opt): MT { var t := S(x); if |t| == 0 then NoT else AT(t) }

// ---- JavaScript Number::toString for a double, from its exact value ----
function Pow2(n: nat): nat { if n == 0 then 1 else 2 * Pow2(n - 1) }
function Pow10(n: nat): nat { if n == 0 then 1 else 10 * Pow10(n - 1) }
lemma Pow2Pos(n: nat) ensures Pow2(n) >= 1 { }
lemma Pow10Pos(n: nat) ensures Pow10(n) >= 1 { }
function P2(e: int): real { if e >= 0 then Pow2(e) as real else (Pow2Pos(-e); 1.0 / (Pow2(-e) as real)) }
function P10(e: int): real { if e >= 0 then Pow10(e) as real else (Pow10Pos(-e); 1.0 / (Pow10(-e) as real)) }
lemma P2Pos(e: int) ensures P2(e) > 0.0 { if e >= 0 { Pow2Pos(e); } else { Pow2Pos(-e); } }
lemma P10Pos(e: int) ensures P10(e) > 0.0 { if e >= 0 { Pow10Pos(e); } else { Pow10Pos(-e); } }
// number of binary digits of n >= 1, minus 1
function Log2(n: nat): nat requires n >= 1 decreases n { if n == 1 then 0 else 1 + Log2(n / 2) }
// smallest k >= start with a * 2^k >= 1 (stops at 1100)
function UpExp(a: real, k: nat): nat decreases 1100 - k { if k >= 1100 then k else if a * (Pow2(k) as real) >= 1.0 then k else UpExp(a, k + 1) }
// e with 2^e <= a < 2^(e+1), for a > 0
function Exp2(a: real): int requires a > 0.0 { if a >= 1.0 then Log2(a.Floor) else -(UpExp(a, 1) as int) }
// the double nearest to a > 0 (ties to even), at or below the largest double
function RoundDouble(a: real): real requires a > 0.0 {
  var e := if Exp2(a) < -1022 then -1022 else Exp2(a);
  P2Pos(e - 52);
  var q := P2(e - 52);
  var m := a / q;
  var f := m.Floor;
  var n := if m - (f as real) > 0.5 then f + 1 else if m - (f as real) < 0.5 then f else (if f % 2 == 0 then f else f + 1);
  (n as real) * q
}
function Log10(n: nat): nat requires n >= 1 decreases n { if n < 10 then 0 else 1 + Log10(n / 10) }
function UpExp10(a: real, k: nat): nat decreases 400 - k { if k >= 400 then k else if a * (Pow10(k) as real) >= 1.0 then k else UpExp10(a, k + 1) }
// n with 10^(n-1) <= a < 10^n, for a > 0
function DecExp(a: real): int requires a > 0.0 { if a >= 1.0 then Log10(a.Floor) + 1 else 1 - (UpExp10(a, 1) as int) }
// the k-digit candidate nearest to a, and its exponent n
function Cand(a: real, n0: int, k: nat): (int, int) requires k >= 1 {
  P10Pos(n0 - k);
  var m := a / P10(n0 - k);
  var f := m.Floor;
  var s := if m - (f as real) > 0.5 then f + 1 else if m - (f as real) < 0.5 then f else (if f % 2 == 0 then f else f + 1);
  if s >= Pow10(k) then (Pow10(k - 1), n0 + 1) else (s, n0)
}
function Shortest(a: real, n0: int, k: nat): (int, int, nat) requires a > 0.0 && k >= 1 decreases 20 - k {
  var c := Cand(a, n0, k);
  P10Pos(c.1 - k);
  if k >= 20 || (c.0 > 0 && RoundDouble((c.0 as real) * P10(c.1 - k)) == a) then (c.0, c.1, k) else Shortest(a, n0, k + 1)
}
function Digits(s: int): seq<int> { if s <= 0 then U("0") else IntText(s) }
opaque function NumText(r: real): seq<int> {
  if r == 0.0 then U("0")
  else if r < 0.0 then U("-") + PosText(-r)
  else PosText(r)
}
function PosText(a: real): seq<int> requires a > 0.0 {
  var t := Shortest(a, DecExp(a), 1);
  var d := Digits(t.0); var n := t.1; var k := |d|;
  if k <= n <= 21 then d + Zeros(n - k)
  else if 0 < n <= 21 then (if n <= |d| then d[..n] + U(".") + d[n..] else d)
  else if -6 < n <= 0 then U("0.") + Zeros(-n) + d
  else
    var e := n - 1;
    (if k == 1 then d else d[..1] + U(".") + d[1..]) + U("e") + (if e >= 0 then U("+") + IntText(e) else U("-") + IntText(-e))
}

// ---- JavaScript Number(value), kept exact ----
function Mantissa(m: seq<int>): MR {
  var dot := DotAt(m, 0);
  if dot < 0 then (if |m| > 0 && (forall i :: 0 <= i < |m| ==> IsDigit(m[i])) then AR(DigitsOf(m) as real) else NoR)
  else
    var ip := m[..dot]; var fp := m[dot + 1..];
    if |ip| + |fp| > 0 && (forall i :: 0 <= i < |ip| ==> IsDigit(ip[i])) && (forall i :: 0 <= i < |fp| ==> IsDigit(fp[i]))
    then (Pow10Pos(|fp|); AR(DigitsOf(ip) as real + (DigitsOf(fp) as real) / (Pow10(|fp|) as real))) else NoR
}
function DotAt(m: seq<int>, i: nat): int ensures -1 <= DotAt(m, i) < |m| decreases |m| - i { if i >= |m| then -1 else if m[i] == '.' as int then i else DotAt(m, i + 1) }
function EAt(m: seq<int>, i: nat): int ensures -1 <= EAt(m, i) < |m| decreases |m| - i { if i >= |m| then -1 else if m[i] == 'e' as int || m[i] == 'E' as int then i else EAt(m, i + 1) }
function Unsigned(s: seq<int>): Num {
  if s == U("Infinity") then PInf
  else
    var e := EAt(s, 0);
    if e < 0 then (match Mantissa(s) case AR(x) => Fin(x) case NoR => NaN)
    else
      var ex := s[e + 1..];
      var neg := |ex| > 0 && ex[0] == '-' as int;
      var digs := if |ex| > 0 && (ex[0] == '-' as int || ex[0] == '+' as int) then ex[1..] else ex;
      if |digs| == 0 || !(forall i :: 0 <= i < |digs| ==> IsDigit(digs[i])) then NaN
      else match Mantissa(s[..e])
        case NoR => NaN
        case AR(x) => var p := DigitsOf(digs); Pow10Pos(p); Fin(if neg then x / (Pow10(p) as real) else x * (Pow10(p) as real))
}
function HexVal(c: int): int {
  if '0' as int <= c <= '9' as int then c - '0' as int else if 'a' as int <= c <= 'f' as int then c - 'a' as int + 10 else if 'A' as int <= c <= 'F' as int then c - 'A' as int + 10 else -1
}
function Radix(s: seq<int>, b: int): int requires b >= 2 decreases |s| {
  if |s| == 0 then 0 else var d := HexVal(s[|s| - 1]); var r := Radix(s[..|s| - 1], b); if d < 0 || d >= b || r < 0 then -1 else r * b + d
}
function TextNumber(s0: seq<int>): Num {
  var s := TrimR(TrimL(s0));
  if |s| == 0 then Fin(0.0)
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'x' as int || s[1] == 'X' as int) then (var v := Radix(s[2..], 16); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'o' as int || s[1] == 'O' as int) then (var v := Radix(s[2..], 8); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'b' as int || s[1] == 'B' as int) then (var v := Radix(s[2..], 2); if v < 0 then NaN else Fin(v as real))
  else if s[0] == '-' as int then Neg(Unsigned(s[1..]))
  else if s[0] == '+' as int then Unsigned(s[1..])
  else Unsigned(s)
}
function Neg(n: Num): Num { match n case Fin(r) => Fin(-r) case PInf => NInf case NInf => PInf case NaN => NaN }
function ToNumber(v: J): Num {
  match v
  case JNull => Fin(0.0)
  case JBool(b) => Fin(if b then 1.0 else 0.0)
  case JNum(r) => Fin(r)
  case JStr(s) => TextNumber(s)
  case JObj(_) => NaN
  case JArr(a) => TextNumber(Join(v, |a|))
}
// n(v, d): Number(v) when finite, else d
function NumOr(x: Opt, d: real): real {
  if x.None? then d else match ToNumber(x.v) case Fin(r) => if -OVF < r < OVF then r else d case _ => d
}

// ---- double-style arithmetic on exact values: a result at or beyond the overflow limit becomes an infinity ----
function Fit(x: real): Num { if x >= OVF then PInf else if x <= -OVF then NInf else Fin(x) }
function NAdd(a: Num, b: Num): Num {
  match (a, b)
  case (NaN, _) => NaN
  case (_, NaN) => NaN
  case (PInf, NInf) => NaN
  case (NInf, PInf) => NaN
  case (PInf, _) => PInf
  case (_, PInf) => PInf
  case (NInf, _) => NInf
  case (_, NInf) => NInf
  case (Fin(x), Fin(y)) => Fit(x + y)
}
function NAbs(a: Num): Num { match a case Fin(x) => Fin(if x < 0.0 then -x else x) case NInf => PInf case other => other }
// a / d for d > 0
function NDiv(a: Num, d: real): Num requires d > 0.0 { match a case Fin(x) => Fit(x / d) case other => other }
predicate NLe(a: Num, t: real) { a.Fin? && a.r <= t }
predicate NGt(a: Num, b: Num) {
  match (a, b) case (Fin(x), Fin(y)) => x > y case (PInf, Fin(_)) => true case (PInf, NInf) => true case (Fin(_), NInf) => true case _ => false
}
// +x.toFixed(10): halves away from zero; at 1e21 and beyond toFixed writes the number itself
function Fix10(a: Num): Num {
  match a
  case Fin(x) =>
    if x >= E21 || x <= -E21 then Fin(x)
    else if x >= 0.0 then Fin(((x * E10 + 0.5).Floor as real) / E10)
    else Fin(-(((-x * E10 + 0.5).Floor as real) / E10))
  case other => other
}
// 1 / (1 + exp(-x)), with JavaScript's division for any value the exponential gives
function Sigmoid(x: Num, E: real -> Num): Num
{
  match x
  case NaN => NaN
  case PInf => Fin(1.0)
  case NInf => Fin(0.0)
  case Fin(v) => match E(-v) case Fin(e) => (if e >= 0.0 then Fin(1.0 / (1.0 + e)) else if 1.0 + e == 0.0 then PInf else Fit(1.0 / (1.0 + e))) case NaN => NaN case _ => Fin(0.0)
}

// ---- output ----
datatype Rec = Rec(id: MT, seg: MT, reported: MR, repUndef: bool, recomputed: MN, absd: MN, reld: MN, within: bool, note: MT)
datatype Agg = NoAgg | Agg(total: int, computed: int, out: int, maxd: MN, meand: MN)
datatype Res = Res(version: MT, asof: MT, transform: MT, absTol: MR, relTol: MR, verdict: Verdict, reason: MT, per: seq<Rec>, agg: Agg, failing: seq<seq<int>>)

const R_NO_TRANSFORM: seq<int> := U("no transform declared in model_spec")
const R_NO_COEF: seq<int> := U("model_spec.coefficients is missing or empty — recompute requires at least one declared coefficient")
const R_NO_TOL: seq<int> := U("no tolerance declared — supply tolerance.abs_tolerance and/or tolerance.rel_tolerance")
const R_NO_RECS: seq<int> := U("no records supplied to replicate")
function RBadTransform(t: seq<int>): seq<int> { U("declared transform \"") + t + U("\" is not a recognized recompute path (supported: linear, logistic)") }
opaque function MissingNote(k: seq<int>): seq<int> { U("record missing required feature \"") + k + U("\"") }
const MISSING_REPORTED: seq<int> := U("record missing reported_value")

// the first coefficient key whose feature is not a JSON number, or -1
function FirstMissing(keys: seq<seq<int>>, feats: Opt, i: nat): int ensures -1 <= FirstMissing(keys, feats, i) < |keys| decreases |keys| - i {
  if i >= |keys| then -1 else if FiniteNum(Get(feats, keys[i])).NoR? then i else FirstMissing(keys, feats, i + 1)
}
// intercept + sum of coefficient * feature, in key order (every feature is a number)
function Combo(acc: Num, keys: seq<seq<int>>, coefs: Opt, feats: Opt): Num decreases |keys| {
  if |keys| == 0 then acc
  else
    var fv := FiniteNum(Get(feats, keys[0]));
    var p := if fv.AR? then Fit(NumOr(Get(coefs, keys[0]), 0.0) * fv.x) else NaN;
    Combo(NAdd(acc, p), keys[1..], coefs, feats)
}
function Features(rec: Opt): Opt { var f := AndGet(rec, U("features")); if f.Some? && Truthy(f.v) && IsObj(f) then f else Some(JObj([])) }

opaque function OneRec(rec: Opt, logistic: bool, intercept: real, keys: seq<seq<int>>, coefs: Opt, absTol: MR, relTol: MR, E: real -> Num): Rec
{
  var id := ST(AndGet(rec, U("id")));
  var seg := ST(AndGet(rec, U("segment")));
  var feats := Features(rec);
  // rec && rec.reported_value is the number 0 when rec is 0; the kernel then writes rec.reported_value, which is undefined
  var rep := FiniteNum(AndGet(rec, U("reported_value")));
  var miss := FirstMissing(keys, feats, 0);
  if miss >= 0 || rep.NoR? then
    Rec(id, seg, rep, rec == Some(JNum(0.0)), NoN, NoN, NoN, false, AT(if miss >= 0 then MissingNote(keys[miss]) else MISSING_REPORTED))
  else
    var lc := Combo(Fin(intercept), keys, coefs, feats);
    var rv := if logistic then Sigmoid(lc, E) else lc;
    var ad := NAbs(NAdd(rv, Fin(-rep.x)));
    var ra := if rep.x < 0.0 then -rep.x else rep.x;
    var rd := if ra > TINY then AN(NDiv(ad, ra)) else NoN;
    var pass := (absTol.AR? && NLe(ad, absTol.x)) || (relTol.AR? && rd.AN? && NLe(rd.n, relTol.x));
    Rec(id, seg, rep, false, AN(Fix10(rv)), AN(Fix10(ad)), if rd.AN? then AN(Fix10(rd.n)) else NoN, pass, NoT)
}

// abs_diff before toFixed, for the aggregates
function RawAbs(rec: Opt, logistic: bool, intercept: real, keys: seq<seq<int>>, coefs: Opt, E: real -> Num): Num
{
  var feats := Features(rec);
  var rep := FiniteNum(AndGet(rec, U("reported_value")));
  if FirstMissing(keys, feats, 0) >= 0 || rep.NoR? then Fin(0.0)
  else
    var lc := Combo(Fin(intercept), keys, coefs, feats);
    var rv := if logistic then Sigmoid(lc, E) else lc;
    NAbs(NAdd(rv, Fin(-rep.x)))
}

function CountComputed(ps: seq<Rec>): int decreases |ps| { if |ps| == 0 then 0 else CountComputed(ps[..|ps| - 1]) + (if ps[|ps| - 1].recomputed.AN? then 1 else 0) }
function CountOut(ps: seq<Rec>): int decreases |ps| { if |ps| == 0 then 0 else CountOut(ps[..|ps| - 1]) + (if ps[|ps| - 1].within then 0 else 1) }
// sumAbsDiff and maxAbsDiff, over the computed records
function SumAbs(ps: seq<Rec>, raw: seq<Num>): Num requires |ps| == |raw| decreases |ps| {
  if |ps| == 0 then Fin(0.0) else var s := SumAbs(ps[..|ps| - 1], raw[..|raw| - 1]); if ps[|ps| - 1].recomputed.AN? then NAdd(s, raw[|raw| - 1]) else s
}
function MaxAbs(ps: seq<Rec>, raw: seq<Num>): Num requires |ps| == |raw| decreases |ps| {
  if |ps| == 0 then Fin(0.0) else var m := MaxAbs(ps[..|ps| - 1], raw[..|raw| - 1]); if ps[|ps| - 1].recomputed.AN? && NGt(raw[|raw| - 1], m) then raw[|raw| - 1] else m
}

// text ordering of Array.prototype.sort (UTF-16 code units)
predicate Less(a: seq<int>, b: seq<int>) decreases |a| { |b| > 0 && (|a| == 0 || a[0] < b[0] || (a[0] == b[0] && Less(a[1..], b[1..]))) }
function Insert(x: seq<int>, s: seq<seq<int>>): seq<seq<int>> decreases |s| {
  if |s| == 0 then [x] else if x == s[0] then s else if Less(x, s[0]) then [x] + s else [s[0]] + Insert(x, s[1..])
}
// the failing records' segments, each once, in sorted order
function Failing(ps: seq<Rec>): seq<seq<int>> decreases |ps| {
  if |ps| == 0 then [] else var f := Failing(ps[..|ps| - 1]); var r := ps[|ps| - 1]; if !r.within && r.seg.AT? then Insert(r.seg.t, f) else f
}

opaque function Compute(pp0: Opt, E: real -> Num): Res
{
  var pp := if pp0.None? || !Truthy(pp0.v) then Some(JObj([])) else pp0;
  var ms0 := Get(pp, U("model_spec"));
  var ms := if ms0.Some? && Truthy(ms0.v) && IsObj(ms0) then ms0 else Some(JObj([]));
  var tl0 := Get(pp, U("tolerance"));
  var tl := if tl0.Some? && Truthy(tl0.v) && IsObj(tl0) then tl0 else Some(JObj([]));
  var rs0 := Get(pp, U("records"));
  var recs := if rs0.Some? && rs0.v.JArr? then rs0.v.a else [];
  var version := ST(Get(ms, U("version")));
  var asof := ST(Get(ms, U("as_of_date")));
  var tr := S(Get(ms, U("transform")));
  var intercept := NumOr(Get(ms, U("intercept")), 0.0);
  var cf0 := Get(ms, U("coefficients"));
  var coefs := if cf0.Some? && Truthy(cf0.v) && IsObj(cf0) then cf0 else Some(JObj([]));
  var keys := Keys(coefs);
  var absTol := FiniteNum(Get(tl, U("abs_tolerance")));
  var relTol := FiniteNum(Get(tl, U("rel_tolerance")));
  var trT := if |tr| == 0 then NoT else AT(tr);
  if tr != U("linear") && tr != U("logistic") then
    Res(version, asof, trT, absTol, relTol, NotReplicable, AT(if |tr| == 0 then R_NO_TRANSFORM else RBadTransform(tr)), [], NoAgg, [])
  else if |keys| == 0 then Res(version, asof, trT, absTol, relTol, NotReplicable, AT(R_NO_COEF), [], NoAgg, [])
  else if absTol.NoR? && relTol.NoR? then Res(version, asof, trT, absTol, relTol, NotReplicable, AT(R_NO_TOL), [], NoAgg, [])
  else if |recs| == 0 then Res(version, asof, trT, absTol, relTol, NotReplicable, AT(R_NO_RECS), [], NoAgg, [])
  else
    var lg := tr == U("logistic");
    var per := seq(|recs|, j requires 0 <= j < |recs| => OneRec(Some(recs[j]), lg, intercept, keys, coefs, absTol, relTol, E));
    var raw := seq(|recs|, j requires 0 <= j < |recs| => RawAbs(Some(recs[j]), lg, intercept, keys, coefs, E));
    var cc := CountComputed(per);
    var co := CountOut(per);
    var agg := Agg(|recs|, cc, co, if cc > 0 then AN(Fix10(MaxAbs(per, raw))) else NoN, if cc > 0 then AN(Fix10(NDiv(SumAbs(per, raw), cc as real))) else NoN);
    Res(version, asof, trT, absTol, relTol, if co == 0 then Replicated else NotReplicated, NoT, per, agg, Failing(per))
}

// ---- specification helpers (opaque; revealed only in the lemmas below) ----
function Abs(x: real): real { if x < 0.0 then -x else x }
opaque function SPP(pp: Opt): Opt { if pp.None? || !Truthy(pp.v) then Some(JObj([])) else pp }
opaque function SObj(x: Opt): Opt { if x.Some? && Truthy(x.v) && IsObj(x) then x else Some(JObj([])) }
opaque function SMS(pp: Opt): Opt { SObj(Get(SPP(pp), U("model_spec"))) }
opaque function STol(pp: Opt): Opt { SObj(Get(SPP(pp), U("tolerance"))) }
opaque function SCoefs(pp: Opt): Opt { SObj(Get(SMS(pp), U("coefficients"))) }
opaque function SKeys(pp: Opt): seq<seq<int>> { Keys(SCoefs(pp)) }
opaque function SIc(pp: Opt): real { NumOr(Get(SMS(pp), U("intercept")), 0.0) }
opaque function SRecs(pp: Opt): seq<J> { var r := Get(SPP(pp), U("records")); if r.Some? && r.v.JArr? then r.v.a else [] }
opaque function SFeat(r: J): Opt { var f := AndGet(Some(r), U("features")); if f.Some? && Truthy(f.v) && IsObj(f) then f else Some(JObj([])) }
opaque function SRep(r: J): MR { FiniteNum(AndGet(Some(r), U("reported_value"))) }
// the feature value for key k, as a number
opaque predicate SHas(f: Opt, k: seq<int>) { FiniteNum(Get(f, k)).AR? }
opaque predicate SAll(pp: Opt, f: Opt) { forall i :: 0 <= i < |SKeys(pp)| ==> SHas(f, SKeys(pp)[i]) }
function STerm(c: Opt, f: Opt, k: seq<int>): real { var v := FiniteNum(Get(f, k)); if v.AR? then NumOr(Get(c, k), 0.0) * v.x else 0.0 }
// the exact sum of coefficient * feature over keys
function SSum(c: Opt, f: Opt, ks: seq<seq<int>>): real decreases |ks| { if |ks| == 0 then 0.0 else STerm(c, f, ks[0]) + SSum(c, f, ks[1..]) }
// no term and no running total, starting from acc, reaches the overflow limit
predicate SNoOvf(acc: real, c: Opt, f: Opt, ks: seq<seq<int>>) decreases |ks| {
  -OVF < acc < OVF && (|ks| > 0 ==> -OVF < STerm(c, f, ks[0]) < OVF && SNoOvf(acc + STerm(c, f, ks[0]), c, f, ks[1..]))
}
opaque predicate SExact(pp: Opt, f: Opt) { SNoOvf(SIc(pp), SCoefs(pp), f, SKeys(pp)) }
opaque function SLin(pp: Opt, f: Opt): real { SIc(pp) + SSum(SCoefs(pp), f, SKeys(pp)) }
opaque predicate Sorted(s: seq<seq<int>>) { forall i :: 0 <= i < |s| - 1 ==> Less(s[i], s[i + 1]) }
ghost predicate EOk(E: real -> Num) { forall y :: E(y) == PInf || (E(y).Fin? && E(y).r >= 0.0) }

method TwinCompute(pp: Opt, E: real -> Num) returns (o: Res)
  ensures o.verdict == NotReplicable <==> (o.transform != AT(U("linear")) && o.transform != AT(U("logistic"))) || |SKeys(pp)| == 0 || (o.absTol.NoR? && o.relTol.NoR?) || |SRecs(pp)| == 0
  ensures o.verdict == NotReplicable ==> o.per == [] && o.agg == NoAgg && o.failing == [] && o.reason.AT?
  ensures o.verdict != NotReplicable ==> |o.per| == |SRecs(pp)| && o.reason.NoT? && o.agg.Agg? && o.agg.total == |o.per|
  ensures o.absTol == FiniteNum(Get(STol(pp), U("abs_tolerance"))) && o.relTol == FiniteNum(Get(STol(pp), U("rel_tolerance")))
  ensures o.version == ST(Get(SMS(pp), U("version"))) && o.asof == ST(Get(SMS(pp), U("as_of_date"))) && o.transform == ST(Get(SMS(pp), U("transform")))
  ensures o.verdict == Replicated <==> o.verdict != NotReplicable && forall j :: 0 <= j < |o.per| ==> o.per[j].within
  ensures o.agg.Agg? ==> 0 <= o.agg.out <= o.agg.total && 0 <= o.agg.computed <= o.agg.total && o.agg.computed + o.agg.out >= o.agg.total
  ensures o.agg.Agg? ==> (o.agg.computed == 0 <==> forall j :: 0 <= j < |o.per| ==> o.per[j].recomputed.NoN?)
  ensures o.agg.Agg? ==> (o.agg.maxd.AN? <==> o.agg.computed > 0) && (o.agg.meand.AN? <==> o.agg.computed > 0)
  ensures forall j :: 0 <= j < |o.per| ==> o.per[j].reported == SRep(SRecs(pp)[j]) && (o.per[j].recomputed.AN? <==> SRep(SRecs(pp)[j]).AR? && SAll(pp, SFeat(SRecs(pp)[j])))
  ensures forall j :: 0 <= j < |o.per| ==> (o.per[j].note.NoT? <==> o.per[j].recomputed.AN?) && (o.per[j].absd.AN? <==> o.per[j].recomputed.AN?)
  ensures forall j :: 0 <= j < |o.per| && o.per[j].recomputed.NoN? ==> !o.per[j].within && o.per[j].reld.NoN?
  ensures forall j :: 0 <= j < |o.per| && o.per[j].recomputed.AN? ==> o.per[j].reported.AR? && (o.per[j].reld.AN? <==> Abs(o.per[j].reported.x) > TINY)
  ensures forall j, i :: 0 <= j < |o.per| && 0 <= i < |SKeys(pp)| && !SHas(SFeat(SRecs(pp)[j]), SKeys(pp)[i]) && (forall i2 :: 0 <= i2 < i ==> SHas(SFeat(SRecs(pp)[j]), SKeys(pp)[i2])) ==> o.per[j].note == AT(MissingNote(SKeys(pp)[i]))
  ensures forall j :: 0 <= j < |o.per| && SAll(pp, SFeat(SRecs(pp)[j])) && SRep(SRecs(pp)[j]).NoR? ==> o.per[j].note == AT(MISSING_REPORTED)
  ensures forall j :: 0 <= j < |o.per| && o.transform == AT(U("linear")) && o.per[j].recomputed.AN? && SExact(pp, SFeat(SRecs(pp)[j])) && Abs(SLin(pp, SFeat(SRecs(pp)[j]))) < E21 ==> o.per[j].recomputed.n.Fin? && Abs(o.per[j].recomputed.n.r - SLin(pp, SFeat(SRecs(pp)[j]))) <= 0.5 / E10 && (o.per[j].recomputed.n.r * E10).Floor as real == o.per[j].recomputed.n.r * E10
  ensures forall j :: 0 <= j < |o.per| && o.transform == AT(U("logistic")) && o.per[j].recomputed.AN? && SExact(pp, SFeat(SRecs(pp)[j])) && E(-SLin(pp, SFeat(SRecs(pp)[j]))).Fin? && E(-SLin(pp, SFeat(SRecs(pp)[j]))).r >= 0.0 ==> o.per[j].recomputed.n.Fin? && Abs(o.per[j].recomputed.n.r - 1.0 / (1.0 + E(-SLin(pp, SFeat(SRecs(pp)[j]))).r)) <= 0.5 / E10
  ensures forall j :: 0 <= j < |o.per| && o.transform == AT(U("linear")) && o.per[j].recomputed.AN? && o.per[j].reported.AR? && SExact(pp, SFeat(SRecs(pp)[j])) && Abs(SLin(pp, SFeat(SRecs(pp)[j])) - o.per[j].reported.x) < OVF && (Abs(o.per[j].reported.x) > TINY ==> Abs(SLin(pp, SFeat(SRecs(pp)[j])) - o.per[j].reported.x) / Abs(o.per[j].reported.x) < OVF) ==> (o.per[j].within <==> (o.absTol.AR? && Abs(SLin(pp, SFeat(SRecs(pp)[j])) - o.per[j].reported.x) <= o.absTol.x) || (o.relTol.AR? && Abs(o.per[j].reported.x) > TINY && Abs(SLin(pp, SFeat(SRecs(pp)[j])) - o.per[j].reported.x) / Abs(o.per[j].reported.x) <= o.relTol.x))
  ensures forall j :: 0 <= j < |o.per| && o.per[j].recomputed.AN? && o.per[j].absd.AN? && o.per[j].reported.AR? && o.per[j].recomputed.n.Fin? && o.per[j].absd.n.Fin? && Abs(o.per[j].recomputed.n.r) < E21 && o.per[j].absd.n.r < E21 ==> -1.0 / E10 <= o.per[j].absd.n.r - Abs(o.per[j].recomputed.n.r - o.per[j].reported.x) <= 1.0 / E10
  ensures forall a :: 0 <= a < |o.failing| - 1 ==> o.failing[a] != o.failing[a + 1] && !(|o.failing[a + 1]| < |o.failing[a]| && o.failing[a][..|o.failing[a + 1]|] == o.failing[a + 1]) && forall k :: 0 <= k < |o.failing[a]| && k < |o.failing[a + 1]| && o.failing[a][..k] == o.failing[a + 1][..k] ==> o.failing[a][k] <= o.failing[a + 1][k]
  ensures forall t :: t in o.failing <==> exists j :: 0 <= j < |o.per| && !o.per[j].within && o.per[j].seg == AT(t)
{
  o := Compute(pp, E);
  LTop(pp, E); LCounts(pp, E); LRecA(pp, E); LRecC(pp, E); LRecE(pp, E); LRecF(pp, E); LFail(pp, E); SortedOut(o.failing);
}
method TwinComputeFull(pp: Opt, E: real -> Num) returns (o: Res)
{
  o := TwinCompute(pp, E);
}

method AssertSpec(pp: Opt, E: real -> Num)
{
  var o := TwinCompute(pp, E);
  assert o.verdict == NotReplicable <==> (o.transform != AT(U("linear")) && o.transform != AT(U("logistic"))) || |SKeys(pp)| == 0 || (o.absTol.NoR? && o.relTol.NoR?) || |SRecs(pp)| == 0;
  assert o.verdict == NotReplicable ==> o.per == [] && o.agg == NoAgg && o.failing == [] && o.reason.AT?;
  assert o.verdict != NotReplicable ==> |o.per| == |SRecs(pp)| && o.reason.NoT? && o.agg.Agg? && o.agg.total == |o.per|;
  assert o.absTol == FiniteNum(Get(STol(pp), U("abs_tolerance"))) && o.relTol == FiniteNum(Get(STol(pp), U("rel_tolerance")));
  assert o.version == ST(Get(SMS(pp), U("version"))) && o.asof == ST(Get(SMS(pp), U("as_of_date"))) && o.transform == ST(Get(SMS(pp), U("transform")));
  assert o.verdict == Replicated <==> o.verdict != NotReplicable && forall j :: 0 <= j < |o.per| ==> o.per[j].within;
  assert o.agg.Agg? ==> 0 <= o.agg.out <= o.agg.total && 0 <= o.agg.computed <= o.agg.total && o.agg.computed + o.agg.out >= o.agg.total;
  assert o.agg.Agg? ==> (o.agg.computed == 0 <==> forall j :: 0 <= j < |o.per| ==> o.per[j].recomputed.NoN?);
  assert o.agg.Agg? ==> (o.agg.maxd.AN? <==> o.agg.computed > 0) && (o.agg.meand.AN? <==> o.agg.computed > 0);
  assert forall j :: 0 <= j < |o.per| ==> o.per[j].reported == SRep(SRecs(pp)[j]) && (o.per[j].recomputed.AN? <==> SRep(SRecs(pp)[j]).AR? && SAll(pp, SFeat(SRecs(pp)[j])));
  assert forall j :: 0 <= j < |o.per| ==> (o.per[j].note.NoT? <==> o.per[j].recomputed.AN?) && (o.per[j].absd.AN? <==> o.per[j].recomputed.AN?);
  assert forall j :: 0 <= j < |o.per| && o.per[j].recomputed.NoN? ==> !o.per[j].within && o.per[j].reld.NoN?;
  assert forall j :: 0 <= j < |o.per| && o.per[j].recomputed.AN? ==> o.per[j].reported.AR? && (o.per[j].reld.AN? <==> Abs(o.per[j].reported.x) > TINY);
  assert forall j, i :: 0 <= j < |o.per| && 0 <= i < |SKeys(pp)| && !SHas(SFeat(SRecs(pp)[j]), SKeys(pp)[i]) && (forall i2 :: 0 <= i2 < i ==> SHas(SFeat(SRecs(pp)[j]), SKeys(pp)[i2])) ==> o.per[j].note == AT(MissingNote(SKeys(pp)[i]));
  assert forall j :: 0 <= j < |o.per| && SAll(pp, SFeat(SRecs(pp)[j])) && SRep(SRecs(pp)[j]).NoR? ==> o.per[j].note == AT(MISSING_REPORTED);
  assert forall j :: 0 <= j < |o.per| && o.transform == AT(U("linear")) && o.per[j].recomputed.AN? && SExact(pp, SFeat(SRecs(pp)[j])) && Abs(SLin(pp, SFeat(SRecs(pp)[j]))) < E21 ==> o.per[j].recomputed.n.Fin? && Abs(o.per[j].recomputed.n.r - SLin(pp, SFeat(SRecs(pp)[j]))) <= 0.5 / E10 && (o.per[j].recomputed.n.r * E10).Floor as real == o.per[j].recomputed.n.r * E10;
  assert forall j :: 0 <= j < |o.per| && o.transform == AT(U("logistic")) && o.per[j].recomputed.AN? && SExact(pp, SFeat(SRecs(pp)[j])) && E(-SLin(pp, SFeat(SRecs(pp)[j]))).Fin? && E(-SLin(pp, SFeat(SRecs(pp)[j]))).r >= 0.0 ==> o.per[j].recomputed.n.Fin? && Abs(o.per[j].recomputed.n.r - 1.0 / (1.0 + E(-SLin(pp, SFeat(SRecs(pp)[j]))).r)) <= 0.5 / E10;
  assert forall j :: 0 <= j < |o.per| && o.transform == AT(U("linear")) && o.per[j].recomputed.AN? && o.per[j].reported.AR? && SExact(pp, SFeat(SRecs(pp)[j])) && Abs(SLin(pp, SFeat(SRecs(pp)[j])) - o.per[j].reported.x) < OVF && (Abs(o.per[j].reported.x) > TINY ==> Abs(SLin(pp, SFeat(SRecs(pp)[j])) - o.per[j].reported.x) / Abs(o.per[j].reported.x) < OVF) ==> (o.per[j].within <==> (o.absTol.AR? && Abs(SLin(pp, SFeat(SRecs(pp)[j])) - o.per[j].reported.x) <= o.absTol.x) || (o.relTol.AR? && Abs(o.per[j].reported.x) > TINY && Abs(SLin(pp, SFeat(SRecs(pp)[j])) - o.per[j].reported.x) / Abs(o.per[j].reported.x) <= o.relTol.x));
  assert forall j :: 0 <= j < |o.per| && o.per[j].recomputed.AN? && o.per[j].absd.AN? && o.per[j].reported.AR? && o.per[j].recomputed.n.Fin? && o.per[j].absd.n.Fin? && Abs(o.per[j].recomputed.n.r) < E21 && o.per[j].absd.n.r < E21 ==> -1.0 / E10 <= o.per[j].absd.n.r - Abs(o.per[j].recomputed.n.r - o.per[j].reported.x) <= 1.0 / E10;
  assert forall a :: 0 <= a < |o.failing| - 1 ==> o.failing[a] != o.failing[a + 1] && !(|o.failing[a + 1]| < |o.failing[a]| && o.failing[a][..|o.failing[a + 1]|] == o.failing[a + 1]) && forall k :: 0 <= k < |o.failing[a]| && k < |o.failing[a + 1]| && o.failing[a][..k] == o.failing[a + 1][..k] ==> o.failing[a][k] <= o.failing[a + 1][k];
  assert forall t :: t in o.failing <==> exists j :: 0 <= j < |o.per| && !o.per[j].within && o.per[j].seg == AT(t);
}

// ---- witnesses ----
function W(tr: seq<int>, rep: real, tol: real): Opt {
  Some(JObj([(U("model_spec"), JObj([(U("transform"), JStr(tr)), (U("coefficients"), JObj([(U("x"), JNum(2.0))]))])),
    (U("tolerance"), JObj([(U("abs_tolerance"), JNum(tol))])),
    (U("records"), JArr([JObj([(U("segment"), JStr(U("a"))), (U("features"), JObj([(U("x"), JNum(3.0))])), (U("reported_value"), JNum(rep))])]))]))
}
// ten-decimal rounding takes halves away from zero, and from 1e21 on the value is kept as it is
lemma WitnessRounding()
  ensures Fix10(Fin(0.00000000005)) == Fin(0.0000000001) && Fix10(Fin(-0.00000000005)) == Fin(-0.0000000001) && Fix10(Fin(0.00000000004)) == Fin(0.0) && Fix10(Fin(E21 + 0.5)) == Fin(E21 + 0.5)
{
}
function RS(t: string, w: bool): Rec { Rec(NoT, AT(U(t)), NoR, false, NoN, NoN, NoN, w, NoT) }
// failing segments come out sorted and once each; a segment of a record within tolerance is left out
lemma WitnessSegments()
  ensures Failing([RS("b", false), RS("a", false), RS("b", false), RS("c", true)]) == [U("a"), U("b")]
{
  var ps := [RS("b", false), RS("a", false), RS("b", false), RS("c", true)];
  assert ps[..1] == [RS("b", false)] && ps[..2] == [RS("b", false), RS("a", false)] && ps[..3] == [RS("b", false), RS("a", false), RS("b", false)];
  assert ps[..1][..0] == [] && ps[..2][..1] == ps[..1] && ps[..3][..2] == ps[..2] && ps[..|ps| - 1] == ps[..3];
  assert Failing(ps[..1]) == [U("b")];
  assert Less(U("a"), U("b"));
  assert Insert(U("a"), [U("b")]) == [U("a"), U("b")];
  assert Failing(ps[..2]) == [U("a"), U("b")];
  assert U("b") != U("a") && !Less(U("b"), U("a"));
  assert Insert(U("b"), [U("b")]) == [U("b")];
  assert Insert(U("b"), [U("a"), U("b")]) == [U("a")] + Insert(U("b"), [U("b")]);
  assert Failing(ps[..3]) == [U("a"), U("b")];
}
// an unsupported transform is refused with its name in the reason
lemma WitnessUnsupported(E: real -> Num)
  ensures var o := Compute(W(U("probit"), 6.0, 0.5), E); o.verdict == NotReplicable && o.reason == AT(RBadTransform(U("probit"))) && o.per == []
{
  reveal Compute(), Str();
}

// ---- lemmas ----
lemma LessProps(x: seq<int>, y: seq<int>) requires Less(x, y)
  ensures x != y && !(|y| < |x| && x[..|y|] == y) && forall k :: 0 <= k < |x| && k < |y| && x[..k] == y[..k] ==> x[k] <= y[k]
  decreases |x|
{
  if |x| > 0 && x[0] == y[0] && Less(x[1..], y[1..]) && !(x[0] < y[0]) {
    LessProps(x[1..], y[1..]);
    if x == y { assert x[1..] == y[1..]; }
    if |y| < |x| && x[..|y|] == y { assert x[1..][..|y[1..]|] == y[1..]; }
    forall k | 0 <= k < |x| && k < |y| && x[..k] == y[..k] ensures x[k] <= y[k] {
      if k > 0 { assert x[1..][..k - 1] == x[..k][1..] && y[1..][..k - 1] == y[..k][1..]; assert x[1..][k - 1] == x[k] && y[1..][k - 1] == y[k]; }
    }
  } else {
    forall k | 0 <= k < |x| && k < |y| && x[..k] == y[..k] ensures x[k] <= y[k] { if k > 0 { assert x[..k][0] == x[0] && y[..k][0] == y[0]; } }
    if |y| < |x| && x[..|y|] == y { assert x[..|y|][0] == x[0]; }
  }
}
lemma SortedOut(s: seq<seq<int>>) requires Sorted(s)
  ensures forall a :: 0 <= a < |s| - 1 ==> s[a] != s[a + 1] && !(|s[a + 1]| < |s[a]| && s[a][..|s[a + 1]|] == s[a + 1]) && forall k :: 0 <= k < |s[a]| && k < |s[a + 1]| && s[a][..k] == s[a + 1][..k] ==> s[a][k] <= s[a + 1][k]
{
  reveal Sorted();
  forall a | 0 <= a < |s| - 1 ensures s[a] != s[a + 1] && !(|s[a + 1]| < |s[a]| && s[a][..|s[a + 1]|] == s[a + 1]) && forall k :: 0 <= k < |s[a]| && k < |s[a + 1]| && s[a][..k] == s[a + 1][..k] ==> s[a][k] <= s[a + 1][k] { LessProps(s[a], s[a + 1]); }
}
lemma LessTri(a: seq<int>, b: seq<int>) ensures a == b || Less(a, b) || Less(b, a) decreases |a| {
  if |a| > 0 && |b| > 0 && a[0] == b[0] { LessTri(a[1..], b[1..]); if a[1..] == b[1..] { assert a == [a[0]] + a[1..] && b == [b[0]] + b[1..]; } }
}
lemma LessIrr(a: seq<int>) ensures !Less(a, a) decreases |a| { if |a| > 0 { LessIrr(a[1..]); } }
lemma InsertOk(x: seq<int>, s: seq<seq<int>>)
  requires Sorted(s)
  ensures Sorted(Insert(x, s)) && (forall t :: t in Insert(x, s) <==> t == x || t in s) && |Insert(x, s)| > 0 && (Insert(x, s)[0] == x || Insert(x, s)[0] == s[0])
  decreases |s|
{
  reveal Sorted();
  if |s| > 0 && x != s[0] && !Less(x, s[0]) {
    LessTri(x, s[0]);
    InsertOk(x, s[1..]);
    var r := Insert(x, s[1..]);
    assert Insert(x, s) == [s[0]] + r;
    if |s| > 1 { assert Less(s[0], s[1]); }
    forall i | 0 <= i < |[s[0]] + r| - 1 ensures Less(([s[0]] + r)[i], ([s[0]] + r)[i + 1]) { if i > 0 { assert ([s[0]] + r)[i] == r[i - 1]; } }
  }
}
lemma FailOk(ps: seq<Rec>)
  ensures Sorted(Failing(ps)) && forall t :: t in Failing(ps) <==> exists j :: 0 <= j < |ps| && !ps[j].within && ps[j].seg == AT(t)
  decreases |ps|
{
  reveal Sorted();
  if |ps| > 0 {
    var q := ps[..|ps| - 1];
    FailOk(q);
    var r := ps[|ps| - 1];
    if !r.within && r.seg.AT? { InsertOk(r.seg.t, Failing(q)); }
    forall t ensures t in Failing(ps) <==> exists j :: 0 <= j < |ps| && !ps[j].within && ps[j].seg == AT(t) {
      if t in Failing(ps) && !(!r.within && r.seg == AT(t)) { var j :| 0 <= j < |q| && !q[j].within && q[j].seg == AT(t); assert ps[j] == q[j]; }
      if exists j :: 0 <= j < |ps| && !ps[j].within && ps[j].seg == AT(t) {
        var j :| 0 <= j < |ps| && !ps[j].within && ps[j].seg == AT(t);
        if j < |q| { assert q[j] == ps[j]; }
      }
    }
  }
}
lemma CountOk(ps: seq<Rec>)
  ensures 0 <= CountOut(ps) <= |ps| && 0 <= CountComputed(ps) <= |ps|
  ensures CountOut(ps) == 0 <==> forall j :: 0 <= j < |ps| ==> ps[j].within
  ensures CountComputed(ps) == 0 <==> forall j :: 0 <= j < |ps| ==> ps[j].recomputed.NoN?
  ensures (forall j :: 0 <= j < |ps| && ps[j].recomputed.NoN? ==> !ps[j].within) ==> CountComputed(ps) + CountOut(ps) >= |ps|
  decreases |ps|
{
  if |ps| > 0 {
    var q := ps[..|ps| - 1];
    CountOk(q);
    assert forall j :: 0 <= j < |q| ==> q[j] == ps[j];
  }
}
lemma MissOk(keys: seq<seq<int>>, f: Opt, i: nat)
  requires i <= |keys|
  ensures FirstMissing(keys, f, i) < 0 <==> forall t :: i <= t < |keys| ==> SHas(f, keys[t])
  ensures FirstMissing(keys, f, i) >= 0 ==> i <= FirstMissing(keys, f, i) && !SHas(f, keys[FirstMissing(keys, f, i)]) && forall t :: i <= t < FirstMissing(keys, f, i) ==> SHas(f, keys[t])
  decreases |keys| - i
{
  reveal SHas();
  if i < |keys| && SHas(f, keys[i]) { MissOk(keys, f, i + 1); }
}
lemma ComboOk(acc: real, ks: seq<seq<int>>, c: Opt, f: Opt)
  requires forall t :: 0 <= t < |ks| ==> SHas(f, ks[t])
  requires SNoOvf(acc, c, f, ks)
  ensures Combo(Fin(acc), ks, c, f) == Fin(acc + SSum(c, f, ks))
  decreases |ks|
{
  reveal SHas();
  if |ks| > 0 {
    assert forall t :: 0 <= t < |ks[1..]| ==> ks[1..][t] == ks[t + 1];
    ComboOk(acc + STerm(c, f, ks[0]), ks[1..], c, f);
  }
}
lemma Fix10Ok(x: real)
  requires -E21 < x < E21
  ensures Fix10(Fin(x)).Fin? && Abs(Fix10(Fin(x)).r - x) <= 0.5 / E10 && (Fix10(Fin(x)).r * E10).Floor as real == Fix10(Fin(x)).r * E10
{
  if x >= 0.0 {
    var m := (x * E10 + 0.5).Floor;
    assert m as real <= x * E10 + 0.5 < m as real + 1.0;
    assert Fix10(Fin(x)).r == (m as real) / E10;
    assert Fix10(Fin(x)).r * E10 == m as real;
  } else {
    var y := -x;
    var m := (y * E10 + 0.5).Floor;
    assert m as real <= y * E10 + 0.5 < m as real + 1.0;
    assert Fix10(Fin(x)).r == -((m as real) / E10);
    assert Fix10(Fin(x)).r * E10 == (-m) as real;
  }
}
// a shown value under 1e21 came from an unrounded value under 1e21 and is within half a unit of it
lemma ShownOk(a: Num)
  requires Fix10(a).Fin? && Abs(Fix10(a).r) < E21
  ensures a.Fin? && -E21 < a.r < E21 && Abs(Fix10(a).r - a.r) <= 0.5 / E10
{
  Fix10Ok(a.r);
}

predicate RecPre(pp: Opt, lg: bool, ic: real, keys: seq<seq<int>>, coefs: Opt, E: real -> Num) { keys == SKeys(pp) && coefs == SCoefs(pp) && ic == SIc(pp) }
lemma RecA(pp: Opt, r: J, lg: bool, ic: real, keys: seq<seq<int>>, coefs: Opt, absTol: MR, relTol: MR, E: real -> Num)
  requires RecPre(pp, lg, ic, keys, coefs, E)
  ensures var o := OneRec(Some(r), lg, ic, keys, coefs, absTol, relTol, E);
            o.reported == SRep(r) && (o.recomputed.AN? <==> SRep(r).AR? && SAll(pp, SFeat(r)))
            && (o.note.NoT? <==> o.recomputed.AN?) && (o.absd.AN? <==> o.recomputed.AN?)
            && (o.recomputed.NoN? ==> !o.within && o.reld.NoN?)
            && (o.recomputed.AN? ==> o.reported.AR? && (o.reld.AN? <==> Abs(o.reported.x) > TINY))
            && (forall i :: 0 <= i < |keys| && !SHas(SFeat(r), keys[i]) && (forall i2 :: 0 <= i2 < i ==> SHas(SFeat(r), keys[i2])) ==> o.note == AT(MissingNote(keys[i])))
            && (SAll(pp, SFeat(r)) && SRep(r).NoR? ==> o.note == AT(MISSING_REPORTED))
{
  reveal SFeat(), SRep(), SKeys(), SCoefs(), SIc(), SAll(), OneRec();
  var o := OneRec(Some(r), lg, ic, keys, coefs, absTol, relTol, E);
  var feats := Features(Some(r));
  assert feats == SFeat(r);
  MissOk(keys, feats, 0);
  var miss := FirstMissing(keys, feats, 0);
  forall i | 0 <= i < |keys| && !SHas(SFeat(r), keys[i]) && (forall i2 :: 0 <= i2 < i ==> SHas(SFeat(r), keys[i2])) ensures o.note == AT(MissingNote(keys[i])) {
    assert miss >= 0;
    if miss < i { assert SHas(feats, keys[miss]); } else if miss > i { assert SHas(feats, keys[i]); }
  }
}
// the unrounded recomputed value, when every feature is a number
lemma RecLc(pp: Opt, r: J, ic: real, keys: seq<seq<int>>, coefs: Opt)
  requires keys == SKeys(pp) && coefs == SCoefs(pp) && ic == SIc(pp) && SAll(pp, SFeat(r)) && SExact(pp, SFeat(r))
  ensures Combo(Fin(ic), keys, coefs, Features(Some(r))) == Fin(SLin(pp, SFeat(r)))
{
  reveal SFeat(), SKeys(), SCoefs(), SIc(), SAll(), SExact(), SLin();
  ComboOk(ic, keys, coefs, Features(Some(r)));
}
lemma RecC(pp: Opt, r: J, lg: bool, ic: real, keys: seq<seq<int>>, coefs: Opt, absTol: MR, relTol: MR, E: real -> Num)
  requires RecPre(pp, lg, ic, keys, coefs, E)
  ensures var o := OneRec(Some(r), lg, ic, keys, coefs, absTol, relTol, E);
            (!lg && o.recomputed.AN? && SExact(pp, SFeat(r)) && Abs(SLin(pp, SFeat(r))) < E21 ==> o.recomputed.n.Fin? && Abs(o.recomputed.n.r - SLin(pp, SFeat(r))) <= 0.5 / E10 && (o.recomputed.n.r * E10).Floor as real == o.recomputed.n.r * E10)
            && (lg && o.recomputed.AN? && SExact(pp, SFeat(r)) && E(-SLin(pp, SFeat(r))).Fin? && E(-SLin(pp, SFeat(r))).r >= 0.0 ==> o.recomputed.n.Fin? && Abs(o.recomputed.n.r - 1.0 / (1.0 + E(-SLin(pp, SFeat(r))).r)) <= 0.5 / E10)
{
  reveal OneRec();
  var o := OneRec(Some(r), lg, ic, keys, coefs, absTol, relTol, E);
  RecA(pp, r, lg, ic, keys, coefs, absTol, relTol, E);
  reveal SAll();
  if o.recomputed.AN? && SExact(pp, SFeat(r)) {
    RecLc(pp, r, ic, keys, coefs);
    if !lg && Abs(SLin(pp, SFeat(r))) < E21 { Fix10Ok(SLin(pp, SFeat(r))); }
    if lg && E(-SLin(pp, SFeat(r))).Fin? && E(-SLin(pp, SFeat(r))).r >= 0.0 {
      var e := E(-SLin(pp, SFeat(r))).r;
      assert 0.0 < 1.0 / (1.0 + e) <= 1.0;
      Fix10Ok(1.0 / (1.0 + e));
    }
  }
}
lemma RecE(pp: Opt, r: J, lg: bool, ic: real, keys: seq<seq<int>>, coefs: Opt, absTol: MR, relTol: MR, E: real -> Num)
  requires RecPre(pp, lg, ic, keys, coefs, E)
  ensures var o := OneRec(Some(r), lg, ic, keys, coefs, absTol, relTol, E);
            (!lg && o.recomputed.AN? && o.reported.AR? && SExact(pp, SFeat(r)) && Abs(SLin(pp, SFeat(r)) - o.reported.x) < OVF && (Abs(o.reported.x) > TINY ==> Abs(SLin(pp, SFeat(r)) - o.reported.x) / Abs(o.reported.x) < OVF) ==> (o.within <==> (absTol.AR? && Abs(SLin(pp, SFeat(r)) - o.reported.x) <= absTol.x) || (relTol.AR? && Abs(o.reported.x) > TINY && Abs(SLin(pp, SFeat(r)) - o.reported.x) / Abs(o.reported.x) <= relTol.x)))
{
  reveal OneRec();
  var o := OneRec(Some(r), lg, ic, keys, coefs, absTol, relTol, E);
  RecA(pp, r, lg, ic, keys, coefs, absTol, relTol, E);
  reveal SAll();
  if !lg && o.recomputed.AN? && SExact(pp, SFeat(r)) { RecLc(pp, r, ic, keys, coefs); reveal SRep(); }
}
lemma RecF(pp: Opt, r: J, lg: bool, ic: real, keys: seq<seq<int>>, coefs: Opt, absTol: MR, relTol: MR, E: real -> Num)
  requires RecPre(pp, lg, ic, keys, coefs, E)
  ensures var o := OneRec(Some(r), lg, ic, keys, coefs, absTol, relTol, E);
            (o.recomputed.AN? && o.absd.AN? && o.reported.AR? && o.recomputed.n.Fin? && o.absd.n.Fin? && Abs(o.recomputed.n.r) < E21 && o.absd.n.r < E21 ==> -1.0 / E10 <= o.absd.n.r - Abs(o.recomputed.n.r - o.reported.x) <= 1.0 / E10)
{
  reveal OneRec();
  var o := OneRec(Some(r), lg, ic, keys, coefs, absTol, relTol, E);
  if o.recomputed.AN? && o.absd.AN? && o.reported.AR? && o.recomputed.n.Fin? && o.absd.n.Fin? && Abs(o.recomputed.n.r) < E21 && o.absd.n.r < E21 {
    var feats := Features(Some(r));
    var rep := FiniteNum(AndGet(Some(r), U("reported_value"))).x;
    var lc := Combo(Fin(ic), keys, coefs, feats);
    var rv := if lg then Sigmoid(lc, E) else lc;
    var ad := NAbs(NAdd(rv, Fin(-rep)));
    assert o.recomputed == AN(Fix10(rv)) && o.absd == AN(Fix10(ad));
    ShownOk(rv); ShownOk(ad);
  }
}

lemma LTop(pp: Opt, E: real -> Num)
  ensures var o := Compute(pp, E);
            (o.verdict == NotReplicable <==> (o.transform != AT(U("linear")) && o.transform != AT(U("logistic"))) || |SKeys(pp)| == 0 || (o.absTol.NoR? && o.relTol.NoR?) || |SRecs(pp)| == 0)
            && (o.verdict == NotReplicable ==> o.per == [] && o.agg == NoAgg && o.failing == [] && o.reason.AT?)
            && (o.verdict != NotReplicable ==> |o.per| == |SRecs(pp)| && o.reason.NoT? && o.agg.Agg? && o.agg.total == |o.per|)
            && o.absTol == FiniteNum(Get(STol(pp), U("abs_tolerance"))) && o.relTol == FiniteNum(Get(STol(pp), U("rel_tolerance")))
            && o.version == ST(Get(SMS(pp), U("version"))) && o.asof == ST(Get(SMS(pp), U("as_of_date"))) && o.transform == ST(Get(SMS(pp), U("transform")))
{
  reveal Compute(), SPP(), SObj(), SMS(), STol(), SCoefs(), SKeys(), SRecs();
  var ms := SMS(pp);
  TrimOk(Str'(Get(ms, U("version")))); TrimOk(Str'(Get(ms, U("as_of_date")))); TrimOk(Str'(Get(ms, U("transform"))));
}
function Str'(x: Opt): seq<int> { if x.None? || x.v.JNull? then [] else Str(x.v) }
lemma TrimOk(t: seq<int>) ensures var u := TrimR(TrimL(t)); |u| > 0 ==> !IsWs(u[0]) && !IsWs(u[|u| - 1]) {
  TrimLOk(t); TrimROk(TrimL(t));
}
lemma TrimLOk(t: seq<int>) ensures |TrimL(t)| > 0 ==> !IsWs(TrimL(t)[0]) decreases |t| { if |t| > 0 && IsWs(t[0]) { TrimLOk(t[1..]); } }
lemma TrimROk(t: seq<int>) ensures |TrimR(t)| > 0 ==> !IsWs(TrimR(t)[|TrimR(t)| - 1]) && (|t| > 0 && !IsWs(t[0]) ==> TrimR(t)[0] == t[0]) decreases |t| { if |t| > 0 && IsWs(t[|t| - 1]) { TrimROk(t[..|t| - 1]); } }

lemma LCounts(pp: Opt, E: real -> Num)
  ensures var o := Compute(pp, E);
            (o.verdict == Replicated <==> o.verdict != NotReplicable && forall j :: 0 <= j < |o.per| ==> o.per[j].within)
            && (o.agg.Agg? ==> 0 <= o.agg.out <= o.agg.total && 0 <= o.agg.computed <= o.agg.total && o.agg.computed + o.agg.out >= o.agg.total)
            && (o.agg.Agg? ==> (o.agg.computed == 0 <==> forall j :: 0 <= j < |o.per| ==> o.per[j].recomputed.NoN?))
            && (o.agg.Agg? ==> (o.agg.maxd.AN? <==> o.agg.computed > 0) && (o.agg.meand.AN? <==> o.agg.computed > 0))
{
  reveal Compute();
  var o := Compute(pp, E);
  CountOk(o.per);
  LRecA(pp, E);
}


lemma PerIs(pp: Opt, E: real -> Num)
  ensures var o := Compute(pp, E); (o.verdict == NotReplicable ==> o.per == []) && (o.verdict != NotReplicable ==> |o.per| == |SRecs(pp)| && forall j :: 0 <= j < |o.per| ==> o.per[j] == OneRec(Some(SRecs(pp)[j]), o.transform == AT(U("logistic")), SIc(pp), SKeys(pp), SCoefs(pp), o.absTol, o.relTol, E))
{
  reveal Compute(), SPP(), SObj(), SMS(), STol(), SCoefs(), SKeys(), SRecs(), SIc();
}

lemma LRecA(pp: Opt, E: real -> Num)
  ensures var o := Compute(pp, E); (|o.per| <= |SRecs(pp)| && (
            (forall j :: 0 <= j < |o.per| ==> o.per[j].reported == SRep(SRecs(pp)[j]) && (o.per[j].recomputed.AN? <==> SRep(SRecs(pp)[j]).AR? && SAll(pp, SFeat(SRecs(pp)[j]))))
            && (forall j :: 0 <= j < |o.per| ==> (o.per[j].note.NoT? <==> o.per[j].recomputed.AN?) && (o.per[j].absd.AN? <==> o.per[j].recomputed.AN?))
            && (forall j :: 0 <= j < |o.per| && o.per[j].recomputed.NoN? ==> !o.per[j].within && o.per[j].reld.NoN?)
            && (forall j :: 0 <= j < |o.per| && o.per[j].recomputed.AN? ==> o.per[j].reported.AR? && (o.per[j].reld.AN? <==> Abs(o.per[j].reported.x) > TINY))
            && (forall j, i :: 0 <= j < |o.per| && 0 <= i < |SKeys(pp)| && !SHas(SFeat(SRecs(pp)[j]), SKeys(pp)[i]) && (forall i2 :: 0 <= i2 < i ==> SHas(SFeat(SRecs(pp)[j]), SKeys(pp)[i2])) ==> o.per[j].note == AT(MissingNote(SKeys(pp)[i])))
            && (forall j :: 0 <= j < |o.per| && SAll(pp, SFeat(SRecs(pp)[j])) && SRep(SRecs(pp)[j]).NoR? ==> o.per[j].note == AT(MISSING_REPORTED))))
{
  var o := Compute(pp, E);
  PerIs(pp, E);
  if o.verdict != NotReplicable {
    var recs := SRecs(pp);
    var lg := o.transform == AT(U("logistic"));
    forall j | 0 <= j < |o.per| { RecA(pp, recs[j], lg, SIc(pp), SKeys(pp), SCoefs(pp), o.absTol, o.relTol, E); }
  }
}

lemma LRecC(pp: Opt, E: real -> Num)
  ensures var o := Compute(pp, E); (|o.per| <= |SRecs(pp)| && (
            (forall j :: 0 <= j < |o.per| && o.transform == AT(U("linear")) && o.per[j].recomputed.AN? && SExact(pp, SFeat(SRecs(pp)[j])) && Abs(SLin(pp, SFeat(SRecs(pp)[j]))) < E21 ==> o.per[j].recomputed.n.Fin? && Abs(o.per[j].recomputed.n.r - SLin(pp, SFeat(SRecs(pp)[j]))) <= 0.5 / E10 && (o.per[j].recomputed.n.r * E10).Floor as real == o.per[j].recomputed.n.r * E10)
            && (forall j :: 0 <= j < |o.per| && o.transform == AT(U("logistic")) && o.per[j].recomputed.AN? && SExact(pp, SFeat(SRecs(pp)[j])) && E(-SLin(pp, SFeat(SRecs(pp)[j]))).Fin? && E(-SLin(pp, SFeat(SRecs(pp)[j]))).r >= 0.0 ==> o.per[j].recomputed.n.Fin? && Abs(o.per[j].recomputed.n.r - 1.0 / (1.0 + E(-SLin(pp, SFeat(SRecs(pp)[j]))).r)) <= 0.5 / E10)))
{
  var o := Compute(pp, E);
  PerIs(pp, E);
  if o.verdict != NotReplicable {
    var recs := SRecs(pp);
    var lg := o.transform == AT(U("logistic"));
    forall j | 0 <= j < |o.per| { RecC(pp, recs[j], lg, SIc(pp), SKeys(pp), SCoefs(pp), o.absTol, o.relTol, E); }
  }
}

lemma LRecE(pp: Opt, E: real -> Num)
  ensures var o := Compute(pp, E); (|o.per| <= |SRecs(pp)| && (
            (forall j :: 0 <= j < |o.per| && o.transform == AT(U("linear")) && o.per[j].recomputed.AN? && o.per[j].reported.AR? && SExact(pp, SFeat(SRecs(pp)[j])) && Abs(SLin(pp, SFeat(SRecs(pp)[j])) - o.per[j].reported.x) < OVF && (Abs(o.per[j].reported.x) > TINY ==> Abs(SLin(pp, SFeat(SRecs(pp)[j])) - o.per[j].reported.x) / Abs(o.per[j].reported.x) < OVF) ==> (o.per[j].within <==> (o.absTol.AR? && Abs(SLin(pp, SFeat(SRecs(pp)[j])) - o.per[j].reported.x) <= o.absTol.x) || (o.relTol.AR? && Abs(o.per[j].reported.x) > TINY && Abs(SLin(pp, SFeat(SRecs(pp)[j])) - o.per[j].reported.x) / Abs(o.per[j].reported.x) <= o.relTol.x)))))
{
  var o := Compute(pp, E);
  PerIs(pp, E);
  if o.verdict != NotReplicable {
    var recs := SRecs(pp);
    var lg := o.transform == AT(U("logistic"));
    forall j | 0 <= j < |o.per| { RecE(pp, recs[j], lg, SIc(pp), SKeys(pp), SCoefs(pp), o.absTol, o.relTol, E); }
  }
}

lemma LRecF(pp: Opt, E: real -> Num)
  ensures var o := Compute(pp, E); (|o.per| <= |SRecs(pp)| && (
            (forall j :: 0 <= j < |o.per| && o.per[j].recomputed.AN? && o.per[j].absd.AN? && o.per[j].reported.AR? && o.per[j].recomputed.n.Fin? && o.per[j].absd.n.Fin? && Abs(o.per[j].recomputed.n.r) < E21 && o.per[j].absd.n.r < E21 ==> -1.0 / E10 <= o.per[j].absd.n.r - Abs(o.per[j].recomputed.n.r - o.per[j].reported.x) <= 1.0 / E10)))
{
  var o := Compute(pp, E);
  PerIs(pp, E);
  if o.verdict != NotReplicable {
    var recs := SRecs(pp);
    var lg := o.transform == AT(U("logistic"));
    forall j | 0 <= j < |o.per| { RecF(pp, recs[j], lg, SIc(pp), SKeys(pp), SCoefs(pp), o.absTol, o.relTol, E); }
  }
}
lemma LFail(pp: Opt, E: real -> Num)
  ensures var o := Compute(pp, E); Sorted(o.failing) && forall t :: t in o.failing <==> exists j :: 0 <= j < |o.per| && !o.per[j].within && o.per[j].seg == AT(t)
{
  reveal Compute();
  var o := Compute(pp, E);
  FailOk(o.per);
}
