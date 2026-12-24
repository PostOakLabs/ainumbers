// Model of compute() for art-344-compute-mlr-rebate (45 CFR 158 medical loss ratio rebate).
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
// Scope: amounts up to 10^100 in size (no overflow in the kernel's doubles) and a reporting year that is a whole number up to 2^53 in size (printed exactly by String()).
const BOUND: real := 10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000.0
const SAFE: real := 9007199254740992.0

function Get(o: seq<(seq<int>, J)>, k: seq<int>): Opt<J> { if |o| == 0 then None else if o[0].0 == k then Some(o[0].1) else Get(o[1..], k) }
function Field(pp: Opt<J>, k: string): Opt<J> { if pp.Some? && pp.v.JObj? then Get(pp.v.o, U(k)) else None }
function Gate(n: Num): Num { match n case Fin(r) => if r >= OVF then PInf else if r <= -OVF then NInf else n case other => other }
// safeNum(v, def): Number(v) when finite, else def. A missing value is undefined, whose Number() is NaN.
opaque function SafeOpt(v: Opt<J>): Opt<real> { match v case None => None case Some(j) => (match Gate(ToNumber(j)) case Fin(r) => Some(r) case _ => None) }
function F(pp: Opt<J>, k: string): real { var s := SafeOpt(Field(pp, k)); if s.Some? then s.v else 0.0 }
function Abs(x: real): real { if x < 0.0 then -x else x }
function NatText(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else NatText(n / 10) + [48 + n % 10] }
function IntText(n: int): seq<int> { if n < 0 then [45] + NatText(-n) else NatText(n) }
function Names(): seq<string> { ["reporting_year", "earned_premium", "federal_taxes_fees", "state_taxes_fees", "incurred_claims", "quality_improvement_expenditures", "reinsurance_recoveries", "risk_adjustment_net", "risk_corridors_net", "member_life_years", "prior_year_1_adjusted_mlr_pct", "prior_year_1_earned_premium", "prior_year_2_adjusted_mlr_pct", "prior_year_2_earned_premium"] }
opaque predicate InScope(pp: Opt<J>) {
  (forall i :: 0 <= i < |Names()| ==> Abs(F(pp, Names()[i])) <= BOUND)
  && F(pp, "reporting_year").Floor as real == F(pp, "reporting_year") && Abs(F(pp, "reporting_year")) <= SAFE
}

// r2(v) = Math.round(v * 100) / 100, that is floor(100 v + 1/2) / 100.
opaque function R2(x: real): real { ((x * 100.0 + 0.5).Floor as real) / 100.0 }
function Ratio(aic: real, aep: real): real requires aep != 0.0 { (aic / aep) * 100.0 }
function TaperPct(mly: real): real { 8.0 * (1.0 - (mly - 1000.0) / (75000.0 - 1000.0)) }
function Ws(cur: real, aep: real, u1: bool, p1: real, e1: real, u2: bool, p2: real, e2: real): real { cur * aep + (if u1 then p1 * e1 else 0.0) + (if u2 then p2 * e2 else 0.0) }
function Wt(aep: real, u1: bool, e1: real, u2: bool, e2: real): real { aep + (if u1 then e1 else 0.0) + (if u2 then e2 else 0.0) }
function Per(amt: real, mly: real): real requires mly != 0.0 { amt / mly }
function Avg(cur: real, ws: real, wt: real): real { if wt > 0.0 then R2(ws / wt) else cur }
function Amt(pts: real, aep: real): real { R2((pts / 100.0) * aep) }
function Max(a: real, b: real): real { if a >= b then a else b }
function Min(a: real, b: real): real { if a <= b then a else b }

datatype Out = Out(market: seq<int>, ry: real, cv: seq<int>, aic: real, aep: real, raw: real, mly: real, tier: seq<int>, cadj: real,
  cur: Opt<real>, avg: Opt<real>, years: int, thr: real, owed: bool, pts: real, amt: real, dm: bool, basis: seq<int>, note: seq<int>) | Refused

function N(pp: Opt<J>): Opt<J> { if pp.Some? && pp.v.JObj? then pp else None }
opaque function Compute(pp0: Opt<J>): Out
{
  var pp := N(pp0);
  if !InScope(pp) then Refused else
  var market := match Field(pp, "market") case Some(JStr(s)) => (if s == U("individual") || s == U("small_group") || s == U("large_group") then s else U("individual")) case _ => U("individual");
  var ry := F(pp, "reporting_year");
  var aic := R2(F(pp, "incurred_claims") + F(pp, "quality_improvement_expenditures") - F(pp, "reinsurance_recoveries") + F(pp, "risk_adjustment_net") + F(pp, "risk_corridors_net"));
  var aep := R2(F(pp, "earned_premium") - F(pp, "federal_taxes_fees") - F(pp, "state_taxes_fees"));
  var zero := aep <= 0.0;
  var raw := if zero then 0.0 else R2(Ratio(aic, aep));
  var mly := F(pp, "member_life_years");
  var tier := if zero then U("indeterminate") else if mly < 1000.0 then U("non_credible") else if mly >= 75000.0 then U("fully_credible") else U("partially_credible");
  var cadj := if tier == U("partially_credible") then R2(Max(0.0, Min(8.0, TaperPct(mly)))) else 0.0;
  var thr := if market == U("large_group") then 85.0 else 80.0;
  var active := !zero && tier != U("non_credible");
  var cur := R2(raw + cadj);
  var q1 := SafeOpt(Field(pp, "prior_year_1_adjusted_mlr_pct")); var e1 := F(pp, "prior_year_1_earned_premium");
  var q2 := SafeOpt(Field(pp, "prior_year_2_adjusted_mlr_pct")); var e2 := F(pp, "prior_year_2_earned_premium");
  var u1 := q1.Some? && e1 > 0.0; var u2 := q2.Some? && e2 > 0.0;
  var avg := Avg(cur, Ws(cur, aep, u1, if u1 then q1.v else 0.0, e1, u2, if u2 then q2.v else 0.0, e2), Wt(aep, u1, e1, u2, e2));
  var below := active && avg < thr;
  var pts := if below then R2(thr - avg) else 0.0;
  var amt := if below then Amt(pts, aep) else 0.0;
  var owed := below && amt > 0.0;
  var per := if mly > 0.0 then Per(amt, mly) else amt;
  var dm := owed && per < (if market == U("individual") then 5.0 else 20.0);
  Out(market, ry, if ry == 0.0 then U("unspecified") else IntText(ry.Floor), aic, aep, raw, mly, tier, cadj,
    if active then Some(cur) else None, if active then Some(avg) else None,
    if active then 1 + (if u1 then 1 else 0) + (if u2 then 1 else 0) else 0, thr, owed, pts, amt, dm,
    U("45 CFR 158 (ACA Medical Loss Ratio rule): numerator/denominator 158.140-158.162, credibility adjustment 158.230-158.232, 3-year averaging 158.221, rebate calculation 158.240, de minimis 158.243."), U("Credibility-adjustment table is a REPRESENTATIVE linear taper, not the exact CMS deductible-banded schedule -- confirm the precise add-on against the current CMS MLR credibility-adjustment table before filing. De minimis check approximates per-enrollee rebate using member_life_years as the enrollee-count proxy."))
}

// ---------- proofs ----------
lemma R2Zero() ensures R2(0.0) == 0.0 { reveal R2(); assert (0.0 * 100.0 + 0.5).Floor == 0; }
lemma R2Nonneg(x: real) requires x >= 0.0 ensures R2(x) >= 0.0 { reveal R2(); assert (x * 100.0 + 0.5).Floor >= 0; }
lemma R2Pos(x: real) requires R2(x) > 0.0 ensures x > 0.0 { reveal R2(); var k := (x * 100.0 + 0.5).Floor; assert k >= 1; }
lemma R2Range(x: real) requires 0.0 <= x <= 8.0 ensures 0.0 <= R2(x) <= 8.0 { reveal R2(); var k := (x * 100.0 + 0.5).Floor; assert 0 <= k <= 800; }
lemma Distinct()
  ensures U("partially_credible") != U("non_credible") && U("partially_credible") != U("fully_credible") && U("partially_credible") != U("indeterminate") && U("non_credible") != U("indeterminate") && U("non_credible") != U("fully_credible")
  ensures U("large_group") != U("individual") && U("large_group") != U("small_group")
{
  assert U("partially_credible")[0] == 112; assert U("non_credible")[0] == 110; assert U("fully_credible")[0] == 102; assert U("indeterminate")[0] == 105;
  assert U("large_group")[0] == 108; assert U("individual")[0] == 105; assert U("small_group")[0] == 115;
}
lemma Taper(m: real) requires 1000.0 <= m < 75000.0
  ensures Max(0.0, Min(8.0, 8.0 * (1.0 - (m - 1000.0) / (75000.0 - 1000.0)))) == 8.0 * (1.0 - (m - 1000.0) / 74000.0)
  ensures 0.0 <= 8.0 * (1.0 - (m - 1000.0) / 74000.0) <= 8.0
{ }

lemma AmtFacts(pts: real, aep: real) requires pts >= 0.0 && aep > 0.0
  ensures Amt(pts, aep) == R2(pts / 100.0 * aep) && Amt(pts, aep) >= 0.0 && (Amt(pts, aep) > 0.0 ==> pts > 0.0)
{
  var x := pts / 100.0 * aep;
  assert x >= 0.0;
  R2Nonneg(x);
  if R2(x) > 0.0 { R2Pos(x); }
}
lemma AmtZero(aep: real) ensures R2(0.0 / 100.0 * aep) == 0.0 { assert 0.0 / 100.0 * aep == 0.0; R2Zero(); }

lemma R2Idem(x: real) ensures R2(R2(x)) == R2(x)
{
  reveal R2();
  var k := (x * 100.0 + 0.5).Floor;
  assert R2(x) * 100.0 == k as real;
  assert (k as real + 0.5).Floor == k;
}

lemma AvgFacts(cur: real, aep: real, u1: bool, p1: real, e1: real, u2: bool, p2: real, e2: real)
  requires aep > 0.0 && (u1 ==> e1 > 0.0) && (u2 ==> e2 > 0.0)
  ensures Avg(cur, Ws(cur, aep, u1, p1, e1, u2, p2, e2), Wt(aep, u1, e1, u2, e2)) == R2((cur * aep + (if u1 then p1 * e1 else 0.0) + (if u2 then p2 * e2 else 0.0)) / (aep + (if u1 then e1 else 0.0) + (if u2 then e2 else 0.0)))
{ }
lemma AvgOne(cur: real, aep: real, p1: real, e1: real, p2: real, e2: real)
  requires aep > 0.0 && R2(cur) == cur
  ensures Avg(cur, Ws(cur, aep, false, p1, e1, false, p2, e2), Wt(aep, false, e1, false, e2)) == cur
  ensures R2((cur * aep + 0.0 + 0.0) / (aep + 0.0 + 0.0)) == cur
{
  var w := cur * aep;
  assert Ws(cur, aep, false, p1, e1, false, p2, e2) == w;
  assert Wt(aep, false, e1, false, e2) == aep;
  assert w / aep == cur;
}

lemma PropsA(pp: Opt<J>)
  ensures var o := Compute(pp); o.Refused? <==> !InScope(N(pp))
  ensures var o := Compute(pp); o.Out? ==> o.market == (match Field(N(pp), "market") case Some(JStr(s)) => (if s == U("small_group") || s == U("large_group") then s else U("individual")) case _ => U("individual"))
  ensures var o := Compute(pp); o.Out? ==> o.ry == F(N(pp), "reporting_year") && o.cv == (if o.ry == 0.0 then U("unspecified") else IntText(o.ry.Floor))
  ensures var o := Compute(pp); o.Out? ==> o.aic == R2(F(N(pp), "incurred_claims") + F(N(pp), "quality_improvement_expenditures") - F(N(pp), "reinsurance_recoveries") + F(N(pp), "risk_adjustment_net") + F(N(pp), "risk_corridors_net"))
  ensures var o := Compute(pp); o.Out? ==> o.aep == R2(F(N(pp), "earned_premium") - F(N(pp), "federal_taxes_fees") - F(N(pp), "state_taxes_fees"))
  ensures var o := Compute(pp); o.Out? ==> o.raw == (if o.aep <= 0.0 then 0.0 else R2(o.aic / o.aep * 100.0))
  ensures var o := Compute(pp); o.Out? ==> o.mly == F(N(pp), "member_life_years")
  ensures var o := Compute(pp); o.Out? ==> o.tier == (if o.aep <= 0.0 then U("indeterminate") else if o.mly < 1000.0 then U("non_credible") else if o.mly >= 75000.0 then U("fully_credible") else U("partially_credible"))
  ensures var o := Compute(pp); o.Out? ==> o.cadj == (if o.tier == U("partially_credible") then R2(8.0 * (1.0 - (o.mly - 1000.0) / 74000.0)) else 0.0)
  ensures var o := Compute(pp); o.Out? ==> 0.0 <= o.cadj <= 8.0
  ensures var o := Compute(pp); o.Out? ==> o.thr == (if o.market == U("large_group") then 85.0 else 80.0)
  ensures var o := Compute(pp); o.Out? ==> (o.cur.Some? <==> o.aep > 0.0 && o.mly >= 1000.0) && o.avg.Some? == o.cur.Some?
  ensures var o := Compute(pp); o.Out? && o.cur.Some? ==> o.cur.v == R2(o.raw + o.cadj)
  ensures var o := Compute(pp); o.Out? ==> o.years == (if o.cur.None? then 0 else 1 + (if (SafeOpt(Field(N(pp), "prior_year_1_adjusted_mlr_pct")).Some? && F(N(pp), "prior_year_1_earned_premium") > 0.0) then 1 else 0) + (if (SafeOpt(Field(N(pp), "prior_year_2_adjusted_mlr_pct")).Some? && F(N(pp), "prior_year_2_earned_premium") > 0.0) then 1 else 0))
  ensures var o := Compute(pp); o.Out? ==> o.basis == U("45 CFR 158 (ACA Medical Loss Ratio rule): numerator/denominator 158.140-158.162, credibility adjustment 158.230-158.232, 3-year averaging 158.221, rebate calculation 158.240, de minimis 158.243.")
  ensures var o := Compute(pp); o.Out? ==> o.note == U("Credibility-adjustment table is a REPRESENTATIVE linear taper, not the exact CMS deductible-banded schedule -- confirm the precise add-on against the current CMS MLR credibility-adjustment table before filing. De minimis check approximates per-enrollee rebate using member_life_years as the enrollee-count proxy.")
{
  reveal Compute();
  R2Zero(); Distinct();
  var q := N(pp);
  if InScope(q) {
    var o := Compute(pp);
    var mly := F(q, "member_life_years");
    if o.tier == U("partially_credible") { Taper(mly); R2Range(8.0 * (1.0 - (mly - 1000.0) / 74000.0)); }
  }
}

lemma PropsB(pp: Opt<J>)
  ensures var o := Compute(pp); o.Out? ==> (o.cur.Some? <==> o.aep > 0.0 && o.mly >= 1000.0) && o.avg.Some? == o.cur.Some?
  ensures var o := Compute(pp); o.Out? && o.cur.Some? ==> o.avg.v == R2((o.cur.v * o.aep + (if (SafeOpt(Field(N(pp), "prior_year_1_adjusted_mlr_pct")).Some? && F(N(pp), "prior_year_1_earned_premium") > 0.0) then SafeOpt(Field(N(pp), "prior_year_1_adjusted_mlr_pct")).v * F(N(pp), "prior_year_1_earned_premium") else 0.0) + (if (SafeOpt(Field(N(pp), "prior_year_2_adjusted_mlr_pct")).Some? && F(N(pp), "prior_year_2_earned_premium") > 0.0) then SafeOpt(Field(N(pp), "prior_year_2_adjusted_mlr_pct")).v * F(N(pp), "prior_year_2_earned_premium") else 0.0)) / (o.aep + (if (SafeOpt(Field(N(pp), "prior_year_1_adjusted_mlr_pct")).Some? && F(N(pp), "prior_year_1_earned_premium") > 0.0) then F(N(pp), "prior_year_1_earned_premium") else 0.0) + (if (SafeOpt(Field(N(pp), "prior_year_2_adjusted_mlr_pct")).Some? && F(N(pp), "prior_year_2_earned_premium") > 0.0) then F(N(pp), "prior_year_2_earned_premium") else 0.0)))
  ensures var o := Compute(pp); o.Out? && o.years == 1 ==> o.avg == o.cur
{
  reveal Compute();
  var q := N(pp);
  if InScope(q) {
    var o := Compute(pp);
    if o.cur.Some? {
      var q1 := SafeOpt(Field(q, "prior_year_1_adjusted_mlr_pct")); var e1 := F(q, "prior_year_1_earned_premium");
      var q2 := SafeOpt(Field(q, "prior_year_2_adjusted_mlr_pct")); var e2 := F(q, "prior_year_2_earned_premium");
      var u1 := q1.Some? && e1 > 0.0; var u2 := q2.Some? && e2 > 0.0;
      R2Idem(o.raw + o.cadj);
      if u1 || u2 { AvgFacts(o.cur.v, o.aep, u1, if u1 then q1.v else 0.0, e1, u2, if u2 then q2.v else 0.0, e2); }
      else {
        assert o.cur.v == R2(o.raw + o.cadj);
        AvgOne(o.cur.v, o.aep, 0.0, e1, 0.0, e2);
        assert o.avg == Some(Avg(o.cur.v, Ws(o.cur.v, o.aep, false, 0.0, e1, false, 0.0, e2), Wt(o.aep, false, e1, false, e2)));
        assert !(SafeOpt(Field(N(pp), "prior_year_1_adjusted_mlr_pct")).Some? && F(N(pp), "prior_year_1_earned_premium") > 0.0);
        assert !(SafeOpt(Field(N(pp), "prior_year_2_adjusted_mlr_pct")).Some? && F(N(pp), "prior_year_2_earned_premium") > 0.0);
      }
    }
  }
}

lemma PropsC(pp: Opt<J>)
  ensures var o := Compute(pp); o.Out? ==> (o.cur.Some? <==> o.aep > 0.0 && o.mly >= 1000.0) && o.avg.Some? == o.cur.Some?
  ensures var o := Compute(pp); o.Out? ==> o.pts == (if o.cur.Some? && o.avg.v < o.thr then R2(o.thr - o.avg.v) else 0.0)
  ensures var o := Compute(pp); o.Out? ==> o.amt == R2(o.pts / 100.0 * o.aep)
  ensures var o := Compute(pp); o.Out? ==> o.owed == (o.amt > 0.0) && o.pts >= 0.0 && o.amt >= 0.0
  ensures var o := Compute(pp); o.Out? && o.owed ==> o.cur.Some? && o.pts > 0.0
  ensures var o := Compute(pp); o.Out? ==> o.dm == (o.owed && (if o.mly > 0.0 then o.amt / o.mly else o.amt) < (if o.market == U("individual") then 5.0 else 20.0))
{
  reveal Compute();
  R2Zero();
  var q := N(pp);
  if InScope(q) {
    var o := Compute(pp);
    if o.cur.Some? && o.avg.v < o.thr {
      R2Nonneg(o.thr - o.avg.v);
      assert o.amt == Amt(o.pts, o.aep);
      AmtFacts(o.pts, o.aep);
    } else {
      assert o.pts == 0.0 && o.amt == 0.0;
      AmtZero(o.aep);
    }
  }
}

method TwinCompute(pp: Opt<J>) returns (o: Out)
  ensures o.Refused? <==> !InScope(N(pp))
  ensures o.Out? ==> o.market == (match Field(N(pp), "market") case Some(JStr(s)) => (if s == U("small_group") || s == U("large_group") then s else U("individual")) case _ => U("individual"))
  ensures o.Out? ==> o.ry == F(N(pp), "reporting_year") && o.cv == (if o.ry == 0.0 then U("unspecified") else IntText(o.ry.Floor))
  ensures o.Out? ==> o.aic == R2(F(N(pp), "incurred_claims") + F(N(pp), "quality_improvement_expenditures") - F(N(pp), "reinsurance_recoveries") + F(N(pp), "risk_adjustment_net") + F(N(pp), "risk_corridors_net"))
  ensures o.Out? ==> o.aep == R2(F(N(pp), "earned_premium") - F(N(pp), "federal_taxes_fees") - F(N(pp), "state_taxes_fees"))
  ensures o.Out? ==> o.raw == (if o.aep <= 0.0 then 0.0 else R2(o.aic / o.aep * 100.0))
  ensures o.Out? ==> o.mly == F(N(pp), "member_life_years")
  ensures o.Out? ==> o.tier == (if o.aep <= 0.0 then U("indeterminate") else if o.mly < 1000.0 then U("non_credible") else if o.mly >= 75000.0 then U("fully_credible") else U("partially_credible"))
  ensures o.Out? ==> o.cadj == (if o.tier == U("partially_credible") then R2(8.0 * (1.0 - (o.mly - 1000.0) / 74000.0)) else 0.0)
  ensures o.Out? ==> 0.0 <= o.cadj <= 8.0
  ensures o.Out? ==> o.thr == (if o.market == U("large_group") then 85.0 else 80.0)
  ensures o.Out? ==> (o.cur.Some? <==> o.aep > 0.0 && o.mly >= 1000.0) && o.avg.Some? == o.cur.Some?
  ensures o.Out? && o.cur.Some? ==> o.cur.v == R2(o.raw + o.cadj)
  ensures o.Out? ==> o.years == (if o.cur.None? then 0 else 1 + (if (SafeOpt(Field(N(pp), "prior_year_1_adjusted_mlr_pct")).Some? && F(N(pp), "prior_year_1_earned_premium") > 0.0) then 1 else 0) + (if (SafeOpt(Field(N(pp), "prior_year_2_adjusted_mlr_pct")).Some? && F(N(pp), "prior_year_2_earned_premium") > 0.0) then 1 else 0))
  ensures o.Out? && o.cur.Some? ==> o.avg.v == R2((o.cur.v * o.aep + (if (SafeOpt(Field(N(pp), "prior_year_1_adjusted_mlr_pct")).Some? && F(N(pp), "prior_year_1_earned_premium") > 0.0) then SafeOpt(Field(N(pp), "prior_year_1_adjusted_mlr_pct")).v * F(N(pp), "prior_year_1_earned_premium") else 0.0) + (if (SafeOpt(Field(N(pp), "prior_year_2_adjusted_mlr_pct")).Some? && F(N(pp), "prior_year_2_earned_premium") > 0.0) then SafeOpt(Field(N(pp), "prior_year_2_adjusted_mlr_pct")).v * F(N(pp), "prior_year_2_earned_premium") else 0.0)) / (o.aep + (if (SafeOpt(Field(N(pp), "prior_year_1_adjusted_mlr_pct")).Some? && F(N(pp), "prior_year_1_earned_premium") > 0.0) then F(N(pp), "prior_year_1_earned_premium") else 0.0) + (if (SafeOpt(Field(N(pp), "prior_year_2_adjusted_mlr_pct")).Some? && F(N(pp), "prior_year_2_earned_premium") > 0.0) then F(N(pp), "prior_year_2_earned_premium") else 0.0)))
  ensures o.Out? && o.years == 1 ==> o.avg == o.cur
  ensures o.Out? ==> o.pts == (if o.cur.Some? && o.avg.v < o.thr then R2(o.thr - o.avg.v) else 0.0)
  ensures o.Out? ==> o.amt == R2(o.pts / 100.0 * o.aep)
  ensures o.Out? ==> o.owed == (o.amt > 0.0) && o.pts >= 0.0 && o.amt >= 0.0
  ensures o.Out? && o.owed ==> o.cur.Some? && o.pts > 0.0
  ensures o.Out? ==> o.dm == (o.owed && (if o.mly > 0.0 then o.amt / o.mly else o.amt) < (if o.market == U("individual") then 5.0 else 20.0))
  ensures o.Out? ==> o.basis == U("45 CFR 158 (ACA Medical Loss Ratio rule): numerator/denominator 158.140-158.162, credibility adjustment 158.230-158.232, 3-year averaging 158.221, rebate calculation 158.240, de minimis 158.243.")
  ensures o.Out? ==> o.note == U("Credibility-adjustment table is a REPRESENTATIVE linear taper, not the exact CMS deductible-banded schedule -- confirm the precise add-on against the current CMS MLR credibility-adjustment table before filing. De minimis check approximates per-enrollee rebate using member_life_years as the enrollee-count proxy.")
{
  o := Compute(pp);
  PropsA(pp); PropsB(pp); PropsC(pp);
}

method TwinComputeFull(pp: Opt<J>) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt<J>)
{
  var o := TwinCompute(pp);
  assert o.Refused? <==> !InScope(N(pp));
  assert o.Out? ==> o.market == (match Field(N(pp), "market") case Some(JStr(s)) => (if s == U("small_group") || s == U("large_group") then s else U("individual")) case _ => U("individual"));
  assert o.Out? ==> o.ry == F(N(pp), "reporting_year") && o.cv == (if o.ry == 0.0 then U("unspecified") else IntText(o.ry.Floor));
  assert o.Out? ==> o.aic == R2(F(N(pp), "incurred_claims") + F(N(pp), "quality_improvement_expenditures") - F(N(pp), "reinsurance_recoveries") + F(N(pp), "risk_adjustment_net") + F(N(pp), "risk_corridors_net"));
  assert o.Out? ==> o.aep == R2(F(N(pp), "earned_premium") - F(N(pp), "federal_taxes_fees") - F(N(pp), "state_taxes_fees"));
  assert o.Out? ==> o.raw == (if o.aep <= 0.0 then 0.0 else R2(o.aic / o.aep * 100.0));
  assert o.Out? ==> o.mly == F(N(pp), "member_life_years");
  assert o.Out? ==> o.tier == (if o.aep <= 0.0 then U("indeterminate") else if o.mly < 1000.0 then U("non_credible") else if o.mly >= 75000.0 then U("fully_credible") else U("partially_credible"));
  assert o.Out? ==> o.cadj == (if o.tier == U("partially_credible") then R2(8.0 * (1.0 - (o.mly - 1000.0) / 74000.0)) else 0.0);
  assert o.Out? ==> 0.0 <= o.cadj <= 8.0;
  assert o.Out? ==> o.thr == (if o.market == U("large_group") then 85.0 else 80.0);
  assert o.Out? ==> (o.cur.Some? <==> o.aep > 0.0 && o.mly >= 1000.0) && o.avg.Some? == o.cur.Some?;
  assert o.Out? && o.cur.Some? ==> o.cur.v == R2(o.raw + o.cadj);
  assert o.Out? ==> o.years == (if o.cur.None? then 0 else 1 + (if (SafeOpt(Field(N(pp), "prior_year_1_adjusted_mlr_pct")).Some? && F(N(pp), "prior_year_1_earned_premium") > 0.0) then 1 else 0) + (if (SafeOpt(Field(N(pp), "prior_year_2_adjusted_mlr_pct")).Some? && F(N(pp), "prior_year_2_earned_premium") > 0.0) then 1 else 0));
  assert o.Out? && o.cur.Some? ==> o.avg.v == R2((o.cur.v * o.aep + (if (SafeOpt(Field(N(pp), "prior_year_1_adjusted_mlr_pct")).Some? && F(N(pp), "prior_year_1_earned_premium") > 0.0) then SafeOpt(Field(N(pp), "prior_year_1_adjusted_mlr_pct")).v * F(N(pp), "prior_year_1_earned_premium") else 0.0) + (if (SafeOpt(Field(N(pp), "prior_year_2_adjusted_mlr_pct")).Some? && F(N(pp), "prior_year_2_earned_premium") > 0.0) then SafeOpt(Field(N(pp), "prior_year_2_adjusted_mlr_pct")).v * F(N(pp), "prior_year_2_earned_premium") else 0.0)) / (o.aep + (if (SafeOpt(Field(N(pp), "prior_year_1_adjusted_mlr_pct")).Some? && F(N(pp), "prior_year_1_earned_premium") > 0.0) then F(N(pp), "prior_year_1_earned_premium") else 0.0) + (if (SafeOpt(Field(N(pp), "prior_year_2_adjusted_mlr_pct")).Some? && F(N(pp), "prior_year_2_earned_premium") > 0.0) then F(N(pp), "prior_year_2_earned_premium") else 0.0)));
  assert o.Out? && o.years == 1 ==> o.avg == o.cur;
  assert o.Out? ==> o.pts == (if o.cur.Some? && o.avg.v < o.thr then R2(o.thr - o.avg.v) else 0.0);
  assert o.Out? ==> o.amt == R2(o.pts / 100.0 * o.aep);
  assert o.Out? ==> o.owed == (o.amt > 0.0) && o.pts >= 0.0 && o.amt >= 0.0;
  assert o.Out? && o.owed ==> o.cur.Some? && o.pts > 0.0;
  assert o.Out? ==> o.dm == (o.owed && (if o.mly > 0.0 then o.amt / o.mly else o.amt) < (if o.market == U("individual") then 5.0 else 20.0));
  assert o.Out? ==> o.basis == U("45 CFR 158 (ACA Medical Loss Ratio rule): numerator/denominator 158.140-158.162, credibility adjustment 158.230-158.232, 3-year averaging 158.221, rebate calculation 158.240, de minimis 158.243.");
  assert o.Out? ==> o.note == U("Credibility-adjustment table is a REPRESENTATIVE linear taper, not the exact CMS deductible-banded schedule -- confirm the precise add-on against the current CMS MLR credibility-adjustment table before filing. De minimis check approximates per-enrollee rebate using member_life_years as the enrollee-count proxy.");
}

// Witness: half a cent rounds up, also below zero (Math.round rounds halves toward +Infinity).
lemma WitnessRound()
  ensures R2(1000.004) == 1000.0 && R2(0.125) == 0.13 && R2(-0.125) == -0.12
{
  reveal R2();
  assert (1000.004 * 100.0 + 0.5).Floor == 100000;
  assert (0.125 * 100.0 + 0.5).Floor == 13;
  assert (-0.125 * 100.0 + 0.5).Floor == -12;
}

// Witness: a reporting year of 2026 prints as "2026" and -7 as "-7"; a reporting year of 2026.5 is out of scope.
lemma WitnessYear()
  ensures IntText(2026) == U("2026") && IntText(-7) == U("-7")
  ensures !InScope(Some(JObj([(U("reporting_year"), JNum(2026.5))])))
{
  reveal InScope(); reveal SafeOpt();
  var pp := Some(JObj([(U("reporting_year"), JNum(2026.5))]));
  assert Field(pp, "reporting_year") == Some(JNum(2026.5));
  assert F(pp, "reporting_year") == 2026.5;
  assert (2026.5).Floor == 2026;
}
