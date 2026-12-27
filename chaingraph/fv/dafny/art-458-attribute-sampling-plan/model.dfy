// Exact-rational model of the attribute sampling plan.
// Inputs arrive as JSON-shaped values: numbers arrive as exact decimals m * 10^e,
// missing, null, booleans, strings, arrays and objects keep their shape.
// The base sample size uses the Poisson form ln(alpha)/ln(1 - tdr). The driver evaluates that
// one log quotient with the tool's own floating-point formula and passes it as an exact fraction
// (Base); every clamp, default, multiply, ceiling, interval, fold and selection is done here in
// exact rational arithmetic.

datatype J =
  | JUndef
  | JNull
  | JBool(b: bool)
  | JNum(m: int, e: int)
  | JNaN
  | JInf(pos: bool)
  | JStr(s: seq<int>)
  | JArr(xs: seq<J>)
  | JObj(ks: seq<(seq<int>, J)>)

// CNaN: not a number. COut: infinite, or finite with size above 9007199254740991.
datatype CNum = CNaN | COut | CN(m: int, e: int)
datatype Frac = F(n: int, d: int)
datatype OptF = NoF | YesF(f: Frac)
datatype Base = BFin(n: int, d: int) | BNegInf

const LIMITI: int := 9007199254740991

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function AbsI(x: int): int { if x < 0 then -x else x }
function First(s: seq<int>): int { if |s| == 0 then 48 else s[0] }
function MinI(a: int, b: int): int { if a <= b then a else b }
function MaxI(a: int, b: int): int { if a >= b then a else b }

// ---------- text ----------
predicate IsWs(c: int) {
  c == 0x09 || c == 0x0A || c == 0x0B || c == 0x0C || c == 0x0D || c == 0x20 || c == 0xA0 || c == 0x1680
  || (0x2000 <= c <= 0x200A) || c == 0x2028 || c == 0x2029 || c == 0x202F || c == 0x205F || c == 0x3000 || c == 0xFEFF
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: seq<int>): seq<int> { TrimR(TrimL(s)) }

function IntStr(n: int): seq<int>
  requires n >= 0
  decreases n
{ if n < 10 then [48 + n] else IntStr(n / 10) + [48 + n % 10] }
function IntText(n: int): seq<int> { if n >= 0 then IntStr(n) else U("-") + IntStr(-n) }

function Zeros(k: int): seq<int>
  decreases if k > 0 then k else 0
{ if k <= 0 then [] else [48] + Zeros(k - 1) }

// Plain decimal text of m * 10^e (the text of a finite decimal number).
function DecText(m: int, e: int): seq<int> {
  var sign := if m < 0 then U("-") else [];
  var a := AbsI(m);
  if e >= 0 then sign + IntStr(a) + Zeros(e)
  else
    var k := -e;
    var ds := IntStr(a);
    if |ds| > k then sign + ds[..|ds| - k] + U(".") + ds[|ds| - k..]
    else sign + U("0.") + Zeros(k - |ds|) + ds
}

function StripTZ(m: int, e: int): (int, int)
  requires m != 0
  decreases AbsI(m)
  ensures StripTZ(m, e).0 != 0
{
  if m % 10 == 0 then (assert m / 10 != 0; StripTZ(m / 10, e + 1)) else (m, e)
}

// Text of a finite decimal number: plain form for exponents -6 .. 20,
// scientific form with e+ / e- beyond, as a decimal number is usually shown.
function NumText(m: int, e: int): seq<int> {
  if m == 0 then U("0")
  else
    var p := StripTZ(m, e);
    var a := p.0;
    assert a != 0;
    assert AbsI(a) > 0;
    var e2 := p.1;
    var L := NumDigits(AbsI(a));
    var k := e2 + L - 1;
    if k >= 21 || k < -6 then
      var sign := if m < 0 then U("-") else [];
      var ds := IntStr(AbsI(a));
      var ex := if k >= 0 then U("e+") + IntStr(k) else U("e-") + IntStr(-k);
      sign + [ds[0]] + (if |ds| > 1 then U(".") + ds[1..] else []) + ex
    else DecText(m, e)
}

function JoinStr(xs: seq<J>): seq<int>
  decreases xs, 0
{
  if |xs| == 0 then []
  else (var h := if xs[0].JNull? || xs[0].JUndef? then [] else StrOf(xs[0]);
        h + (if |xs| > 1 then U(",") else []) + JoinStr(xs[1..]))
}
function StrOf(v: J): seq<int>
  decreases v, 1
{
  match v
  case JUndef => U("undefined")
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(m, e) => NumText(m, e)
  case JNaN => U("NaN")
  case JInf(p) => if p then U("Infinity") else U("-Infinity")
  case JStr(s) => s
  case JArr(xs) => JoinStr(xs)
  case JObj(_) => U("[object Object]")
}

// ---------- number conversion ----------
function Pow10(n: int): int
  requires n >= 0
  decreases n
  ensures Pow10(n) > 0
{ if n == 0 then 1 else 10 * Pow10(n - 1) }

function IsDigit(c: int): bool { 48 <= c <= 57 }
function AllDigits(s: seq<int>): bool { forall i :: 0 <= i < |s| ==> IsDigit(s[i]) }
function Digits(s: seq<int>): int
  requires AllDigits(s)
  ensures |s| > 0 && s[0] != 48 ==> Digits(s) >= 1
  decreases |s|
{
  if |s| == 0 then 0
  else (assert AllDigits(s[..|s| - 1]); 10 * Digits(s[..|s| - 1]) + (s[|s| - 1] - 48))
}
function StripLeadZeros(s: seq<int>): seq<int>
  decreases |s|
  ensures AllDigits(s) ==> AllDigits(StripLeadZeros(s))
  ensures |StripLeadZeros(s)| > 0 ==> StripLeadZeros(s)[0] != 48
{ if |s| > 0 && s[0] == 48 then StripLeadZeros(s[1..]) else s }
function StripTrailZeros(s: seq<int>): seq<int>
  decreases |s|
  ensures AllDigits(s) ==> AllDigits(StripTrailZeros(s))
  ensures |s| > 0 && s[0] != 48 ==> |StripTrailZeros(s)| > 0
  ensures |StripTrailZeros(s)| > 0 ==> First(StripTrailZeros(s)) == First(s)
{ if |s| > 0 && s[|s| - 1] == 48 then StripTrailZeros(s[..|s| - 1]) else s }

function NumDigits(a: int): int
  requires a > 0
  decreases a
{ if a < 10 then 1 else 1 + NumDigits(a / 10) }

// Value sign * a * 10^p with a > 0, capped at the size limit.
function Val(sign: int, a: int, p: int): CNum
  requires a > 0
{
  var L := NumDigits(a);
  if p >= 0 then
    if p > 18 then COut
    else if a * Pow10(p) > LIMITI then COut
    else CN(sign * (a * Pow10(p)), 0)
  else if L + p >= 17 then COut
  else if L + p <= -324 then CN(0, 0)
  else if L + p <= 15 then CN(sign * a, p)
  else if a > LIMITI * Pow10(-p) then COut
  else CN(sign * a, p)
}

function FromNum(m: int, e: int): CNum {
  if m == 0 then CN(0, 0)
  else if m < 0 then Val(-1, AbsI(m), e)
  else Val(1, m, e)
}

function HexVal(c: int): int {
  if IsDigit(c) then c - 48 else if 97 <= c <= 102 then c - 87 else if 65 <= c <= 70 then c - 55 else -1
}
function Radix(s: seq<int>, b: int): int
  decreases |s|
{ if |s| == 0 then 0 else b * Radix(s[..|s| - 1], b) + HexVal(s[|s| - 1]) }

function NonDec(s: seq<int>, b: int, maxlen: int): CNum
  requires b >= 2 && maxlen >= 1
{
  if !(forall i :: 0 <= i < |s| ==> 0 <= HexVal(s[i]) < b) then CNaN
  else
    var z := StripLeadZeros(s);
    if |z| == 0 then CN(0, 0)
    else if |z| > maxlen then COut
    else if Radix(z, b) > LIMITI then COut
    else CN(Radix(z, b), 0)
}

function Find(s: seq<int>, c: int): int
  decreases |s|
  ensures -1 <= Find(s, c) < |s|
{ if |s| == 0 then -1 else if s[0] == c then 0 else var k := Find(s[1..], c); if k < 0 then -1 else k + 1 }
function FindE(b: seq<int>): int {
  var u := Find(b, 101);
  var l := Find(b, 69);
  if u < 0 then l else if l < 0 then u else if u < l then u else l
}

// A decimal numeric text: [+-]? (digits [. digits?] | . digits) ([eE] [+-]? digits)?
function Decimal(s: seq<int>): CNum {
  var sign := if |s| > 0 && s[0] == 45 then -1 else 1;
  var b := if |s| > 0 && (s[0] == 43 || s[0] == 45) then s[1..] else s;
  var ei := FindE(b);
  var mant := if ei >= 0 then b[..ei] else b;
  var ex := if ei >= 0 then b[ei + 1..] else [];
  var dot := Find(mant, 46);
  var ip := if dot >= 0 then mant[..dot] else mant;
  var fp := if dot >= 0 then mant[dot + 1..] else [];
  var esign := if |ex| > 0 && ex[0] == 45 then -1 else 1;
  var ed := if |ex| > 0 && (ex[0] == 43 || ex[0] == 45) then ex[1..] else ex;
  if !(AllDigits(ip) && AllDigits(fp) && |ip| + |fp| > 0 && (ei < 0 || (|ed| > 0 && AllDigits(ed)))) then CNaN
  else
    var digs := ip + fp;
    assert AllDigits(digs);
    var s1 := StripLeadZeros(digs);
    if |s1| == 0 then CN(0, 0)
    else if ei >= 0 && |ed| > 9 then COut
    else if ei < 0 && |ed| > 9 then CN(0, 0)
    else
      var s2 := StripTrailZeros(s1);
      assert AllDigits(s2);
      var tz := |s1| - |s2|;
      var ev := if ei >= 0 then esign * Digits(ed) else 0;
      var p := ev + tz - |fp|;
      Val(sign, Digits(s2), p)
}

function StrNum(s0: seq<int>): CNum {
  var s := Trim(s0);
  if |s| == 0 then CN(0, 0)
  else if s == U("Infinity") || s == U("+Infinity") || s == U("-Infinity") then COut
  else if |s| > 2 && s[0] == 48 && (s[1] == 120 || s[1] == 88) then NonDec(s[2..], 16, 14)
  else if |s| > 2 && s[0] == 48 && (s[1] == 111 || s[1] == 79) then NonDec(s[2..], 8, 18)
  else if |s| > 2 && s[0] == 48 && (s[1] == 98 || s[1] == 66) then NonDec(s[2..], 2, 53)
  else Decimal(s)
}

function NumOf(v: J): CNum
  decreases v, 1
{
  match v
  case JUndef => CNaN
  case JNull => CN(0, 0)
  case JBool(b) => CN(if b then 1 else 0, 0)
  case JNum(m, e) => FromNum(m, e)
  case JNaN => CNaN
  case JInf(_) => COut
  case JStr(s) => StrNum(s)
  case JArr(xs) => StrNum(JoinStr(xs))
  case JObj(_) => CNaN
}

// ---------- fractions ----------
function Gcd(a: int, b: int): int
  requires a > 0 && b >= 0
  decreases b
  ensures Gcd(a, b) >= 1
  ensures b > 0 ==> Gcd(a, b) <= b
{
  if b == 0 then a
  else Gcd(b, a % b)
}

function FNorm(n: int, d: int): Frac
  requires d > 0
{
  if n == 0 then F(0, 1)
  else
    var g := Gcd(AbsI(n), d);
    F(n / g, d / g)
}

function FFromDec(m: int, e: int): Frac
  decreases if e < 0 then -e else e
{
  if e >= 0 then FNorm(m * Pow10(e), 1) else FNorm(m, Pow10(-e))
}

function ClampFrac(f: Frac): Frac
  requires f.d > 0
{
  if f.n <= 0 then F(0, 1)
  else if f.n >= 100 * f.d then F(100, 1)
  else f
}

function FLeq(a: Frac, b: Frac): bool { a.n * b.d <= b.n * a.d }

// clamp(rate in [0, 100]) as a reduced fraction; default when the value is not a number.
function RateOf(pp: J, k: seq<int>, dflt: int): Frac {
  var c := NumOf(Top(pp, k));
  if !c.CN? then F(dflt, 1)
  else ClampFrac(FFromDec(c.m, c.e))
}
lemma RateOfShape(pp: J, k: seq<int>, dflt: int)
  requires 0 <= dflt <= 100
  ensures RateOf(pp, k, dflt).d > 0 && 0 <= RateOf(pp, k, dflt).n <= 100 * RateOf(pp, k, dflt).d
{
}

function Expansion(t: Frac, e: Frac): OptF {
  if FLeq(t, e) then NoF
  else if e.n == 0 then YesF(F(1, 1))
  else YesF(FNorm(t.n * e.d, t.n * e.d - e.n * t.d))
}

// Expansion factor as an exact fraction for the size formula (t > e).
function EfOf(t: Frac, e: Frac): Frac
  requires t.d > 0 && e.d > 0 && t.n > 0 && !FLeq(t, e)
{
  if e.n == 0 then F(1, 1) else FNorm(t.n * e.d, t.n * e.d - e.n * t.d)
}

// ceil(p / q) for q > 0.
function CeilQ(p: int, q: int): int
  requires q > 0
{ -((-p) / q) }

// raw = ceil(base * expansion); -1 stands for a raw value below one (negative infinity).
function RawOf(b: Base, ef: Frac): int {
  match b
  case BNegInf => -1
  case BFin(n, d) => if d * ef.d > 0 then CeilQ(n * ef.n, d * ef.d) else 0
}

function SampleSize(pop: int, t: Frac, e: Frac, base: Base): int
  requires pop >= 1 && t.d > 0 && e.d > 0 && 0 <= t.n <= 100 * t.d && e.n >= 0
{
  if FLeq(t, e) then pop
  else
    assert t.n * e.d > e.n * t.d;
    assert t.n * e.d > 0;
    assert t.n > 0;
    MaxI(1, MinI(pop, RawOf(base, EfOf(t, e))))
}

// ---------- input access ----------
function Top(pp: J, k: seq<int>): J
  decreases if pp.JObj? then |pp.ks| else 0
{ if pp.JObj? then Lookup(pp.ks, k) else JUndef }
function Lookup(ks: seq<(seq<int>, J)>, k: seq<int>): J
  decreases |ks|
{
  if |ks| == 0 then JUndef
  else if ks[0].0 == k then ks[0].1
  else Lookup(ks[1..], k)
}

const K_CONF: seq<int> := U("confidence_level")
const K_POP: seq<int> := U("population_size")
const K_TDR: seq<int> := U("tolerable_deviation_rate")
const K_EDR: seq<int> := U("expected_deviation_rate")
const K_HASH: seq<int> := U("population_hash")

function IsOutside(pp: J): bool {
  NumOf(Top(pp, K_CONF)).COut? || NumOf(Top(pp, K_POP)).COut? || NumOf(Top(pp, K_TDR)).COut? || NumOf(Top(pp, K_EDR)).COut?
}

function Confidence(pp: J): int {
  var c := NumOf(Top(pp, K_CONF));
  if c.CN? && c.e == 0 && (c.m == 90 || c.m == 95 || c.m == 99) then c.m else 95
}

function TruncDec(m: int, e: int): int {
  if e >= 0 then m * Pow10(e)
  else if m >= 0 then m / Pow10(-e)
  else -((-m) / Pow10(-e))
}

function PopSize(pp: J): int {
  var c := NumOf(Top(pp, K_POP));
  if !c.CN? then 1
  else MaxI(1, TruncDec(c.m, c.e))
}

function TDRate(pp: J): Frac { RateOf(pp, K_TDR, 5) }
function EDRate(pp: J): Frac { RateOf(pp, K_EDR, 0) }

// String(v == null ? '' : v).trim()
function HashText(pp: J): seq<int> {
  var v := Top(pp, K_HASH);
  if v.JNull? || v.JUndef? then []
  else Trim(StrOf(v))
}

function Indef(pp: J): bool { FLeq(TDRate(pp), EDRate(pp)) }
function MethodOf(pp: J): seq<int> {
  if Indef(pp) then U("full_census_fallback") else U("poisson_attribute_sampling")
}
function ExpansionOf(pp: J): OptF { Expansion(TDRate(pp), EDRate(pp)) }
function SampleOf(pp: J, base: Base): int { SampleSize(PopSize(pp), TDRate(pp), EDRate(pp), base) }
function IntervalOf(pp: J, base: Base): int { MaxI(1, PopSize(pp) / SampleOf(pp, base)) }

function Code(c: int): int { c % 65536 }
function FoldAcc(h: seq<int>, i: int, acc: int): int
  requires 0 <= acc < 4294967296 && 0 <= i <= |h|
  decreases |h| - i
{ if i >= |h| then acc else FoldAcc(h, i + 1, (acc * 31 + Code(h[i])) % 4294967296) }

function StartOf(pp: J, base: Base): int { FoldAcc(HashText(pp), 0, 0) % IntervalOf(pp, base) }

// Selected indices: start, start + interval, ... for sample_size entries.
function SelectOf(pp: J, base: Base): seq<int> {
  var st := StartOf(pp, base);
  var iv := IntervalOf(pp, base);
  var n := SampleOf(pp, base);
  seq(n, i requires 0 <= i < n => st + i * iv)
}

// ---------- output ----------
datatype Out =
  | Outside
  | Res(
      confidence_level: int,
      population_size: int,
      tolerable_deviation_rate: Frac,
      expected_deviation_rate: Frac,
      population_hash: seq<int>,
      methodUsed: seq<int>,
      expansion_factor: OptF,
      sample_size: int,
      interval: int,
      start_offset: int,
      selected_indices: seq<int>)

lemma SelectLengthOf(pp: J, base: Base)
  requires !IsOutside(pp)
  ensures |SelectOf(pp, base)| == SampleOf(pp, base)
{
  assert 0 <= SampleOf(pp, base);
}

method TwinCompute(pp: J, base: Base) returns (o: Out)
  // outside
  ensures o.Outside? == IsOutside(pp)
  // confidence_level
  ensures !o.Outside? ==> o.confidence_level == Confidence(pp)
  // population_size
  ensures !o.Outside? ==> o.population_size == PopSize(pp)
  // tolerable_deviation_rate
  ensures !o.Outside? ==> o.tolerable_deviation_rate == TDRate(pp)
  // expected_deviation_rate
  ensures !o.Outside? ==> o.expected_deviation_rate == EDRate(pp)
  // population_hash
  ensures !o.Outside? ==> o.population_hash == HashText(pp)
  // method
  ensures !o.Outside? ==> o.methodUsed == MethodOf(pp)
  // expansion_factor
  ensures !o.Outside? ==> o.expansion_factor == ExpansionOf(pp)
  // sample_size
  ensures !o.Outside? ==> o.sample_size == SampleOf(pp, base)
  // interval
  ensures !o.Outside? ==> o.interval == IntervalOf(pp, base)
  // start_offset
  ensures !o.Outside? ==> o.start_offset == StartOf(pp, base)
  // selected_indices
  ensures !o.Outside? ==> o.selected_indices == SelectOf(pp, base)
  // selected_indices length
  ensures !o.Outside? ==> |o.selected_indices| == o.sample_size
{
  if IsOutside(pp) {
    o := Outside;
  } else {
    SelectLengthOf(pp, base);
    o := Res(Confidence(pp), PopSize(pp), TDRate(pp), EDRate(pp), HashText(pp), MethodOf(pp),
             ExpansionOf(pp), SampleOf(pp, base), IntervalOf(pp, base), StartOf(pp, base), SelectOf(pp, base));
  }
}

method TwinComputeFull(pp: J, base: Base) returns (o: Out)
{
  o := TwinCompute(pp, base);
}

method AssertSpec(pp: J, base: Base) returns (o: Out)
{
  hide *;
  o := TwinCompute(pp, base);
  assert o.Outside? == IsOutside(pp);
  assert !o.Outside? ==> o.confidence_level == Confidence(pp);
  assert !o.Outside? ==> o.population_size == PopSize(pp);
  assert !o.Outside? ==> o.tolerable_deviation_rate == TDRate(pp);
  assert !o.Outside? ==> o.expected_deviation_rate == EDRate(pp);
  assert !o.Outside? ==> o.population_hash == HashText(pp);
  assert !o.Outside? ==> o.methodUsed == MethodOf(pp);
  assert !o.Outside? ==> o.expansion_factor == ExpansionOf(pp);
  assert !o.Outside? ==> o.sample_size == SampleOf(pp, base);
  assert !o.Outside? ==> o.interval == IntervalOf(pp, base);
  assert !o.Outside? ==> o.start_offset == StartOf(pp, base);
  assert !o.Outside? ==> o.selected_indices == SelectOf(pp, base);
  assert !o.Outside? ==> |o.selected_indices| == o.sample_size;
}

// ---------- witnesses ----------
function ObjJ(xs: seq<(string, J)>): J { JObj(MapU(xs)) }
function MapU(xs: seq<(string, J)>): seq<(seq<int>, J)> decreases |xs| { if |xs| == 0 then [] else [(U(xs[0].0), xs[0].1)] + MapU(xs[1..]) }

// 90% confidence, 50% tolerable rate, no expected deviation: base ln(0.1)/ln(0.5) is about 3.32,
// so the raw size is 4; a population of 2 caps it at 2.
lemma WitnessStandard()
  ensures SampleOf(ObjJ([("confidence_level", JNum(90, 0)), ("population_size", JNum(1000, 0)),
                         ("tolerable_deviation_rate", JNum(50, 0)), ("expected_deviation_rate", JNum(0, 0)),
                         ("population_hash", JStr(U("abc")))]), BFin(3321928094887362, 1000000000000000)) == 4
  ensures Confidence(ObjJ([("confidence_level", JNum(90, 0))])) == 90
  ensures PopSize(ObjJ([("population_size", JNum(1000, 0))])) == 1000
  ensures TDRate(ObjJ([("tolerable_deviation_rate", JNum(50, 0))])) == F(50, 1)
  ensures EDRate(ObjJ([("expected_deviation_rate", JNum(0, 0))])) == F(0, 1)
  ensures Expansion(F(50, 1), F(0, 1)) == YesF(F(1, 1))
  ensures MethodOf(ObjJ([("tolerable_deviation_rate", JNum(50, 0)), ("expected_deviation_rate", JNum(0, 0))])) == U("poisson_attribute_sampling")
  ensures SampleSize(1000, F(50, 1), F(0, 1), BFin(3321928094887362, 1000000000000000)) == 4
  ensures SampleSize(2, F(50, 1), F(0, 1), BFin(3321928094887362, 1000000000000000)) == 2
  ensures !IsOutside(ObjJ([("population_size", JNum(1000, 0))]))
{
}

// TDR <= EDR falls back to a full census; the expansion factor is absent.
lemma WitnessCensusAndExpansion()
  ensures MethodOf(ObjJ([("tolerable_deviation_rate", JNum(2, 0)), ("expected_deviation_rate", JNum(5, 0))])) == U("full_census_fallback")
  ensures Expansion(F(2, 1), F(5, 1)) == NoF
  ensures SampleSize(15, F(2, 1), F(5, 1), BFin(3, 1)) == 15
  ensures Expansion(F(10, 1), F(2, 1)) == YesF(F(5, 4))
  ensures Expansion(F(5, 1), F(5, 1)) == NoF
  ensures IntervalOf(ObjJ([("population_size", JNum(15, 0)), ("tolerable_deviation_rate", JNum(2, 0)), ("expected_deviation_rate", JNum(5, 0))]), BFin(3, 1)) == 1
  ensures SampleSize(1000, F(50, 1), F(25, 1), BFin(1, 1)) == 2
{
}

// Defaults, clamping, trimming of spaces, and the outside condition.
lemma WitnessDefaultsAndTrim()
  ensures Confidence(ObjJ([])) == 95
  ensures Confidence(ObjJ([("confidence_level", JNull)])) == 95
  ensures Confidence(ObjJ([("confidence_level", JNum(97, 0))])) == 95
  ensures PopSize(ObjJ([])) == 1
  ensures PopSize(ObjJ([("population_size", JNum(-7, 0))])) == 1
  ensures PopSize(ObjJ([("population_size", JNum(250000, -2))])) == 2500
  ensures TDRate(ObjJ([])) == F(5, 1)
  ensures TDRate(ObjJ([("tolerable_deviation_rate", JNum(150, 0))])) == F(100, 1)
  ensures TDRate(ObjJ([("tolerable_deviation_rate", JNum(-3, 0))])) == F(0, 1)
  ensures EDRate(ObjJ([])) == F(0, 1)
  ensures HashText(ObjJ([("population_hash", JNull)])) == []
  ensures IsOutside(ObjJ([("population_size", JInf(true))]))
  ensures IsOutside(ObjJ([("population_size", JNum(9007199254740992, 0))]))
  ensures !IsOutside(ObjJ([("population_size", JNum(9007199254740991, 0))]))
  ensures !IsOutside(ObjJ([("population_size", JNum(1000, 0))]))
  ensures PopSize(ObjJ([("population_size", JNum(9007199254740991, 0))])) == 9007199254740991
{
}

// Spaces are trimmed; infinity in a rate field is outside; ceiling of a rational.
lemma WitnessText()
  ensures HashText(ObjJ([("population_hash", JStr([32, 32]))])) == []
  ensures IsOutside(ObjJ([("tolerable_deviation_rate", JStr(U("Infinity")))]))
  ensures CeilQ(7, 2) == 4 && CeilQ(6, 2) == 3 && CeilQ(1, 3) == 1 && CeilQ(-1, 2) == 0
{
}
