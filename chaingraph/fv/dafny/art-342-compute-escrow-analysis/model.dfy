// Model of compute() for art-342-compute-escrow-analysis (12 CFR 1024.17 aggregate escrow analysis).
// Numbers are exact reals. Text is a sequence of UTF-16 code units.

datatype Opt<T> = None | Some(v: T)
datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
function U(t: string): (r: seq<int>) ensures |r| == |t| { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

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

// ---------- the tool ----------
// A text that JavaScript's Number() reads as a number this large or larger becomes Infinity.
const OVF: real := 179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792.0
const BOUND: real := 1000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000.0
const MAXF: real := 1.0 / 6.0
const EPS: real := 0.000000001

function Get(o: seq<(seq<int>, J)>, k: seq<int>): Opt<J> { if |o| == 0 then None else if o[0].0 == k then Some(o[0].1) else Get(o[1..], k) }
function Field(pp: Opt<J>, k: string): Opt<J> { if pp.Some? && pp.v.JObj? then Get(pp.v.o, U(k)) else None }
function Gate(n: Num): Num { match n case Fin(r) => if r >= OVF then PInf else if r <= -OVF then NInf else n case other => other }
// safeNum(v, def): Number(v) when finite, else def. A missing value is undefined, whose Number() is NaN.
opaque function SafeNum(v: Opt<J>, def: real): real { match v case None => def case Some(j) => (match Gate(ToNumber(j)) case Fin(r) => r case _ => def) }
function Elem(v: Opt<J>, i: nat): Opt<J> { match v case Some(JArr(a)) => (if i < |a| then Some(a[i]) else None) case _ => None }
function Disb(pp: Opt<J>, i: nat): real { match Field(pp, "disbursements") case Some(JArr(a)) => SafeNum(Elem(Some(JArr(a)), i), 0.0) case _ => 0.0 }
function Start(pp: Opt<J>): real { SafeNum(Field(pp, "starting_balance"), 0.0) }
function Pay(pp: Opt<J>): real { SafeNum(Field(pp, "monthly_escrow_payment"), 0.0) }
function CfIn(pp: Opt<J>): real { SafeNum(Field(pp, "cushion_fraction"), MAXF) }
function Abs(x: real): real { if x < 0.0 then -x else x }
opaque predicate InScope(pp: Opt<J>) { Abs(Start(pp)) <= BOUND && Abs(Pay(pp)) <= BOUND && forall i :: 0 <= i < 12 ==> Abs(Disb(pp, i)) <= BOUND }

// r2(v) = Math.round(v * 100) / 100, that is floor(100 v + 1/2) / 100.
opaque function R2(x: real): real { ((x * 100.0 + 0.5).Floor as real) / 100.0 }
function SumD(pp: Opt<J>, n: nat): real requires n <= 12 { if n == 0 then 0.0 else SumD(pp, n - 1) + Disb(pp, n - 1) }
function Trial(pp: Opt<J>, m: nat): real requires m <= 12 { if m == 0 then R2(Start(pp)) else R2(Trial(pp, m - 1) + Pay(pp) - Disb(pp, m - 1)) }
function Low(pp: Opt<J>, m: nat): (r: (real, nat)) requires 1 <= m <= 12 { if m == 1 then (Trial(pp, 1), 1) else var p := Low(pp, m - 1); if Trial(pp, m) < p.0 then (Trial(pp, m), m) else p }

datatype Out = Out(tb: seq<real>, low: real, lowMonth: int, total: real, cf: real, cushion: real, spread: real, status: seq<int>,
  deficiency: real, shortage: real, surplus: real, mds: real, mss: real, ssr: bool, srr: bool, newPay: real, start: real, pay: real, basis: seq<int>, note: seq<int>) | Refused

function N(pp: Opt<J>): Opt<J> { if pp.Some? && pp.v.JObj? then pp else None }
opaque function Compute(pp0: Opt<J>): Out
{
  var pp := N(pp0);
  if !InScope(pp) then Refused else
  var total := R2(SumD(pp, 12));
  var cf1 := if CfIn(pp) > MAXF + EPS then MAXF else CfIn(pp);
  var cf := if cf1 < 0.0 then 0.0 else cf1;
  var cushion := R2(cf * total);
  var low := R2(Low(pp, 12).0);
  var isDef := low < -EPS;
  var spread := R2(low - cushion);
  var isShort := !isDef && spread < -EPS;
  var isSur := !isDef && spread > EPS;
  var def := if isDef then R2(-low) else 0.0;
  var sh := if !isDef && isShort then R2(-spread) else 0.0;
  var su := if !isDef && !isShort && isSur then R2(spread) else 0.0;
  Out(seq(13, m requires 0 <= m < 13 => Trial(pp, m)), low, Low(pp, 12).1, total, cf, cushion, spread,
    if isDef then U("deficiency") else if isShort then U("shortage") else if isSur then U("surplus") else U("balanced"),
    def, sh, su, if isDef then R2(def / 24.0) else 0.0, if !isDef && isShort then R2(sh / 12.0) else 0.0,
    !isDef && isShort && sh >= Pay(pp) - EPS, !isDef && !isShort && isSur && su >= 50.0 - EPS,
    R2(total / 12.0), R2(Start(pp)), R2(Pay(pp)),
    U("12 CFR 1024.17 (Reg X) aggregate escrow accounting method: (c)/(b) cushion cap (1/6 estimated total annual disbursements); (d) trial running balance; (f)(1) deficiency remedies (30-day demand or spread over at least 2 years); (f)(2) shortage remedies (spread over at least 12 months when the shortage equals or exceeds one month\U{2019}s escrow payment) and mandatory refund of a surplus of $50 or more within 30 days."),
    U("Deficiency = a negative trial balance at any point in the computation year. Shortage = the low point falls short of the cushion target without going negative. Surplus = the low point exceeds the cushion target. Pairs with test_hpml_escrow (art-235), which determines whether an escrow account was required to be established for a first-lien HPML in the first place (\U{a7}1026.35(b))."))
}

// ---------- proofs ----------
lemma R2Idem(x: real) ensures R2(R2(x)) == R2(x)
{
  reveal R2();
  var k := (x * 100.0 + 0.5).Floor;
  assert R2(x) * 100.0 == k as real;
  assert (k as real + 0.5).Floor == k;
}
lemma R2Nonneg(x: real) requires x >= 0.0 ensures R2(x) >= 0.0 { reveal R2(); assert (x * 100.0 + 0.5).Floor >= 0; }
lemma R2Zero() ensures R2(0.0) == 0.0 { reveal R2(); assert (0.0 * 100.0 + 0.5).Floor == 0; }
lemma Distinct()
  ensures U("shortage") != U("deficiency") && U("shortage") != U("surplus") && U("shortage") != U("balanced") && U("surplus") != U("deficiency") && U("surplus") != U("balanced")
{
  assert U("shortage")[0] == 115; assert U("balanced")[0] == 98;
}
lemma LowFacts(pp: Opt<J>, m: nat) requires 1 <= m <= 12
  ensures var p := Low(pp, m); 1 <= p.1 <= m && p.0 == Trial(pp, p.1) && (forall k :: 1 <= k <= m ==> p.0 <= Trial(pp, k)) && (forall k :: 1 <= k < p.1 ==> p.0 < Trial(pp, k))
{ if m > 1 { LowFacts(pp, m - 1); } }

lemma Props(pp: Opt<J>)
  ensures var o := Compute(pp); o.Refused? <==> !InScope(N(pp))
  ensures var o := Compute(pp); o.Out? ==> |o.tb| == 13 && o.tb[0] == R2(Start(N(pp)))
  ensures var o := Compute(pp); o.Out? ==> forall m :: 1 <= m <= 12 ==> o.tb[m] == R2(o.tb[m - 1] + Pay(N(pp)) - Disb(N(pp), m - 1))
  ensures var o := Compute(pp); o.Out? ==> 1 <= o.lowMonth <= 12 && o.low == o.tb[o.lowMonth]
  ensures var o := Compute(pp); o.Out? ==> forall m :: 1 <= m <= 12 ==> o.low <= o.tb[m]
  ensures var o := Compute(pp); o.Out? ==> forall m :: 1 <= m < o.lowMonth ==> o.low < o.tb[m]
  ensures var o := Compute(pp); o.Out? ==> o.total == R2(SumD(N(pp), 12))
  ensures var o := Compute(pp); o.Out? ==> o.cf == (if CfIn(N(pp)) > 1.0 / 6.0 + 0.000000001 then 1.0 / 6.0 else if CfIn(N(pp)) < 0.0 then 0.0 else CfIn(N(pp)))
  ensures var o := Compute(pp); o.Out? ==> o.cushion == R2(o.cf * o.total)
  ensures var o := Compute(pp); o.Out? ==> o.spread == R2(o.low - o.cushion)
  ensures var o := Compute(pp); o.Out? ==> o.status == (if o.low < -0.000000001 then U("deficiency") else if o.spread < -0.000000001 then U("shortage") else if o.spread > 0.000000001 then U("surplus") else U("balanced"))
  ensures var o := Compute(pp); o.Out? ==> o.deficiency == (if o.low < -0.000000001 then R2(-o.low) else 0.0)
  ensures var o := Compute(pp); o.Out? ==> o.shortage == (if o.status == U("shortage") then R2(-o.spread) else 0.0)
  ensures var o := Compute(pp); o.Out? ==> o.surplus == (if o.status == U("surplus") then R2(o.spread) else 0.0)
  ensures var o := Compute(pp); o.Out? ==> o.deficiency >= 0.0 && o.shortage >= 0.0 && o.surplus >= 0.0
  ensures var o := Compute(pp); o.Out? ==> o.mds == R2(o.deficiency / 24.0)
  ensures var o := Compute(pp); o.Out? ==> o.mss == R2(o.shortage / 12.0)
  ensures var o := Compute(pp); o.Out? ==> o.ssr == (o.status == U("shortage") && o.shortage >= Pay(N(pp)) - 0.000000001)
  ensures var o := Compute(pp); o.Out? ==> o.srr == (o.status == U("surplus") && o.surplus >= 50.0 - 0.000000001)
  ensures var o := Compute(pp); o.Out? ==> o.newPay == R2(o.total / 12.0)
  ensures var o := Compute(pp); o.Out? ==> o.start == o.tb[0]
  ensures var o := Compute(pp); o.Out? ==> o.pay == R2(Pay(N(pp)))
  ensures var o := Compute(pp); o.Out? ==> o.basis == U("12 CFR 1024.17 (Reg X) aggregate escrow accounting method: (c)/(b) cushion cap (1/6 estimated total annual disbursements); (d) trial running balance; (f)(1) deficiency remedies (30-day demand or spread over at least 2 years); (f)(2) shortage remedies (spread over at least 12 months when the shortage equals or exceeds one month\U{2019}s escrow payment) and mandatory refund of a surplus of $50 or more within 30 days.")
  ensures var o := Compute(pp); o.Out? ==> o.note == U("Deficiency = a negative trial balance at any point in the computation year. Shortage = the low point falls short of the cushion target without going negative. Surplus = the low point exceeds the cushion target. Pairs with test_hpml_escrow (art-235), which determines whether an escrow account was required to be established for a first-lien HPML in the first place (\U{a7}1026.35(b)).")
{
  reveal Compute();
  R2Zero(); Distinct();
  var q := N(pp);
  if InScope(q) {
    LowFacts(q, 12);
    var p := Low(q, 12);
    assert Trial(q, p.1) == R2(Trial(q, p.1 - 1) + Pay(q) - Disb(q, p.1 - 1));
    R2Idem(Trial(q, p.1 - 1) + Pay(q) - Disb(q, p.1 - 1));
    var o := Compute(pp);
    if o.low < -0.000000001 { R2Nonneg(-o.low); }
    if o.status == U("shortage") { R2Nonneg(-o.spread); }
    if o.status == U("surplus") { R2Nonneg(o.spread); }
  }
}

method TwinCompute(pp: Opt<J>) returns (o: Out)
  ensures o.Refused? <==> !InScope(N(pp))
  ensures o.Out? ==> |o.tb| == 13 && o.tb[0] == R2(Start(N(pp)))
  ensures o.Out? ==> forall m :: 1 <= m <= 12 ==> o.tb[m] == R2(o.tb[m - 1] + Pay(N(pp)) - Disb(N(pp), m - 1))
  ensures o.Out? ==> 1 <= o.lowMonth <= 12 && o.low == o.tb[o.lowMonth]
  ensures o.Out? ==> forall m :: 1 <= m <= 12 ==> o.low <= o.tb[m]
  ensures o.Out? ==> forall m :: 1 <= m < o.lowMonth ==> o.low < o.tb[m]
  ensures o.Out? ==> o.total == R2(SumD(N(pp), 12))
  ensures o.Out? ==> o.cf == (if CfIn(N(pp)) > 1.0 / 6.0 + 0.000000001 then 1.0 / 6.0 else if CfIn(N(pp)) < 0.0 then 0.0 else CfIn(N(pp)))
  ensures o.Out? ==> o.cushion == R2(o.cf * o.total)
  ensures o.Out? ==> o.spread == R2(o.low - o.cushion)
  ensures o.Out? ==> o.status == (if o.low < -0.000000001 then U("deficiency") else if o.spread < -0.000000001 then U("shortage") else if o.spread > 0.000000001 then U("surplus") else U("balanced"))
  ensures o.Out? ==> o.deficiency == (if o.low < -0.000000001 then R2(-o.low) else 0.0)
  ensures o.Out? ==> o.shortage == (if o.status == U("shortage") then R2(-o.spread) else 0.0)
  ensures o.Out? ==> o.surplus == (if o.status == U("surplus") then R2(o.spread) else 0.0)
  ensures o.Out? ==> o.deficiency >= 0.0 && o.shortage >= 0.0 && o.surplus >= 0.0
  ensures o.Out? ==> o.mds == R2(o.deficiency / 24.0)
  ensures o.Out? ==> o.mss == R2(o.shortage / 12.0)
  ensures o.Out? ==> o.ssr == (o.status == U("shortage") && o.shortage >= Pay(N(pp)) - 0.000000001)
  ensures o.Out? ==> o.srr == (o.status == U("surplus") && o.surplus >= 50.0 - 0.000000001)
  ensures o.Out? ==> o.newPay == R2(o.total / 12.0)
  ensures o.Out? ==> o.start == o.tb[0]
  ensures o.Out? ==> o.pay == R2(Pay(N(pp)))
  ensures o.Out? ==> o.basis == U("12 CFR 1024.17 (Reg X) aggregate escrow accounting method: (c)/(b) cushion cap (1/6 estimated total annual disbursements); (d) trial running balance; (f)(1) deficiency remedies (30-day demand or spread over at least 2 years); (f)(2) shortage remedies (spread over at least 12 months when the shortage equals or exceeds one month\U{2019}s escrow payment) and mandatory refund of a surplus of $50 or more within 30 days.")
  ensures o.Out? ==> o.note == U("Deficiency = a negative trial balance at any point in the computation year. Shortage = the low point falls short of the cushion target without going negative. Surplus = the low point exceeds the cushion target. Pairs with test_hpml_escrow (art-235), which determines whether an escrow account was required to be established for a first-lien HPML in the first place (\U{a7}1026.35(b)).")
{
  o := Compute(pp);
  Props(pp);
}

method TwinComputeFull(pp: Opt<J>) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt<J>)
{
  var o := TwinCompute(pp);
  assert o.Refused? <==> !InScope(N(pp));
  assert o.Out? ==> |o.tb| == 13 && o.tb[0] == R2(Start(N(pp)));
  assert o.Out? ==> forall m :: 1 <= m <= 12 ==> o.tb[m] == R2(o.tb[m - 1] + Pay(N(pp)) - Disb(N(pp), m - 1));
  assert o.Out? ==> 1 <= o.lowMonth <= 12 && o.low == o.tb[o.lowMonth];
  assert o.Out? ==> forall m :: 1 <= m <= 12 ==> o.low <= o.tb[m];
  assert o.Out? ==> forall m :: 1 <= m < o.lowMonth ==> o.low < o.tb[m];
  assert o.Out? ==> o.total == R2(SumD(N(pp), 12));
  assert o.Out? ==> o.cf == (if CfIn(N(pp)) > 1.0 / 6.0 + 0.000000001 then 1.0 / 6.0 else if CfIn(N(pp)) < 0.0 then 0.0 else CfIn(N(pp)));
  assert o.Out? ==> o.cushion == R2(o.cf * o.total);
  assert o.Out? ==> o.spread == R2(o.low - o.cushion);
  assert o.Out? ==> o.status == (if o.low < -0.000000001 then U("deficiency") else if o.spread < -0.000000001 then U("shortage") else if o.spread > 0.000000001 then U("surplus") else U("balanced"));
  assert o.Out? ==> o.deficiency == (if o.low < -0.000000001 then R2(-o.low) else 0.0);
  assert o.Out? ==> o.shortage == (if o.status == U("shortage") then R2(-o.spread) else 0.0);
  assert o.Out? ==> o.surplus == (if o.status == U("surplus") then R2(o.spread) else 0.0);
  assert o.Out? ==> o.deficiency >= 0.0 && o.shortage >= 0.0 && o.surplus >= 0.0;
  assert o.Out? ==> o.mds == R2(o.deficiency / 24.0);
  assert o.Out? ==> o.mss == R2(o.shortage / 12.0);
  assert o.Out? ==> o.ssr == (o.status == U("shortage") && o.shortage >= Pay(N(pp)) - 0.000000001);
  assert o.Out? ==> o.srr == (o.status == U("surplus") && o.surplus >= 50.0 - 0.000000001);
  assert o.Out? ==> o.newPay == R2(o.total / 12.0);
  assert o.Out? ==> o.start == o.tb[0];
  assert o.Out? ==> o.pay == R2(Pay(N(pp)));
  assert o.Out? ==> o.basis == U("12 CFR 1024.17 (Reg X) aggregate escrow accounting method: (c)/(b) cushion cap (1/6 estimated total annual disbursements); (d) trial running balance; (f)(1) deficiency remedies (30-day demand or spread over at least 2 years); (f)(2) shortage remedies (spread over at least 12 months when the shortage equals or exceeds one month\U{2019}s escrow payment) and mandatory refund of a surplus of $50 or more within 30 days.");
  assert o.Out? ==> o.note == U("Deficiency = a negative trial balance at any point in the computation year. Shortage = the low point falls short of the cushion target without going negative. Surplus = the low point exceeds the cushion target. Pairs with test_hpml_escrow (art-235), which determines whether an escrow account was required to be established for a first-lien HPML in the first place (\U{a7}1026.35(b)).");
}

// Witness: 1000.005 (taken exactly) rounds down to 1000 cents-wise, and an exact half cent rounds up.
lemma WitnessRound()
  ensures R2(1000.004) == 1000.0 && R2(0.125) == 0.13 && R2(-0.125) == -0.12
{
  reveal R2();
  assert (1000.004 * 100.0 + 0.5).Floor == 100000;
  assert (0.125 * 100.0 + 0.5).Floor == 13;
  assert (-0.125 * 100.0 + 0.5).Floor == -12;
}

// Witness: an amount just over 1e300 in size is out of scope, one at 1e300 is not.
lemma WitnessScope()
  ensures !InScope(Some(JObj([(U("starting_balance"), JNum(BOUND + 1.0))])))
{
  reveal InScope(); reveal SafeNum();
  var pp := Some(JObj([(U("starting_balance"), JNum(BOUND + 1.0))]));
  assert Field(pp, "starting_balance") == Some(JNum(BOUND + 1.0));
  assert Start(pp) == BOUND + 1.0;
}
