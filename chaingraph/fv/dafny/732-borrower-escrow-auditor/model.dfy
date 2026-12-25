// Dafny model of compute() for 732-borrower-escrow-auditor.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// Numbers are exact reals: each input number is a double and the driver passes its exact value. The kernel works in
// doubles; the model does the same steps in exact arithmetic, keeping only the points where a double becomes
// Infinity (overflow) or a parsed text becomes 0 (underflow), and the kernel's own 1e-9 margins as exact constants.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype Num = Fin(r: real) | PInf | NInf | NaN
datatype MBool = NoBool | ABool(b: bool)
datatype MNum = NoNum | ANum(n: Num)
datatype Line = Line(month: nat, stated: real, recomputed: Num, variance: Num)
datatype Out =
  | RefusedText(field: seq<int>)
  | RefusedPeriods(supplied: nat)
  | Done(periods: nat, start: Num, rb: seq<Num>, low: Num, lowMonth: nat, target: Num, total: Num, cap: Num,
         cushion: MNum, withinCap: MBool, status: seq<int>, shortage: Num, surplus: Num, base: Num, baseSource: seq<int>,
         atOrAbove: MBool, courses: seq<seq<int>>, coursePermitted: MBool, refundRequired: bool, refundUnverified: bool,
         lines: seq<Line>, refusalFree: bool, manual: bool)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

const TOOL_ID: seq<int> := U("732-borrower-escrow-auditor")
const TOOL_VERSION: seq<int> := U("1.0.0")
const RECORD_TYPE: seq<int> := U("escrow_statement_audit")
const METHOD: seq<int> := U("aggregate_escrow_accounting_values_only")
const COMPUTED_FROM: seq<int> := U("borrower_supplied_values_only")
const VERDICT_REFUSED: seq<int> := U("refused")
const VERDICT_COMPLETED: seq<int> := U("completed")
const BECAUSE_TEXT: seq<int> := U("identifier_or_free_text_value_in_declared_field")
const BECAUSE_PERIODS: seq<int> := U("periods_exceed_bounded_12")
const LINE_REASON: seq<int> := U("stated_end_of_month_balance_disagrees_with_recomputed_trial_running_balance")
const MAX_PERIODS: nat := 12
const REPAY_MIN_MONTHS: nat := 12
const C_NOTHING: seq<int> := U("do_nothing")
const C_30: seq<int> := U("repay_within_30_days")
const C_EQUAL: seq<int> := U("repay_equal_monthly_12_plus_months")
const COURSES: seq<seq<int>> := [C_NOTHING, C_30, C_EQUAL]
const SRC_MEP: seq<int> := U("monthly_escrow_payment")
const SRC_MEAN: seq<int> := U("mean_of_monthly_payments")
const SRC_NONE: seq<int> := U("unavailable")
const ST_DEF: seq<int> := U("deficiency")
const ST_SHO: seq<int> := U("shortage")
const ST_SUR: seq<int> := U("surplus")
const ST_BAL: seq<int> := U("balanced")
const EPS: real := 1.0 / 1000000000.0
const LINE_TOL: real := 1.0 / 100.0
const REFUND_FLOOR: real := 50.0
// The least size a double rounds to Infinity (2^1024 - 2^970), and the largest a parsed text rounds to 0 (2^-1075).
const OVF: real := 179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792.0
const UNF: real := 1.0 / 404804506614621236704990693437834614099113299528284236713802716054860679135990693783920767402874248990374155728633623822779617474771586953734026799881477019843034848553132722728933815484186432682479535356945490137124014966849385397236206711298319112681620113024717539104666829230461005064372655017292012526615415482186989568.0

// ---- JSON members ----
function Find(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else Find(ps[1..], key)
}
function Field(pp: Opt, key: seq<int>): Opt { if pp.Some? && pp.v.JObj? then Find(pp.v.o, key) else None }
predicate IsText(x: Opt) { x.Some? && x.v.JStr? }
function Raw(x: Opt): seq<J> { if x.Some? && x.v.JArr? then x.v.a else [] }
function FirstText(a: seq<J>): int decreases |a| {
  if |a| == 0 then -1 else if a[0].JStr? then 0 else var k := FirstText(a[1..]); if k < 0 then -1 else k + 1
}
function Dec(n: nat): seq<int> { if n < 10 then [48 + n] else Dec(n / 10) + [48 + n % 10] }

// ---- JavaScript Number(value) ----
function Pow10(n: nat): nat { if n == 0 then 1 else 10 * Pow10(n - 1) }
lemma Pow10Pos(n: nat) ensures Pow10(n) >= 1 { }
predicate IsWs(k: int) {
  k == 0x09 || k == 0x0B || k == 0x0C || k == 0x20 || k == 0xA0 || k == 0xFEFF || k == 0x0A || k == 0x0D || k == 0x2028 || k == 0x2029
  || k == 0x1680 || (0x2000 <= k <= 0x200A) || k == 0x202F || k == 0x205F || k == 0x3000
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
predicate IsDigit(c: int) { 48 <= c <= 57 }
predicate AllDigits(s: seq<int>) { forall i :: 0 <= i < |s| ==> IsDigit(s[i]) }
function DigitsVal(s: seq<int>): nat requires AllDigits(s) decreases |s| { if |s| == 0 then 0 else DigitsVal(s[..|s| - 1]) * 10 + (s[|s| - 1] - 48) as nat }
function HexVal(c: int): int {
  if 48 <= c <= 57 then c - 48 else if 97 <= c <= 102 then c - 87 else if 65 <= c <= 70 then c - 55 else -1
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
datatype Opt2 = None2 | Some2(x: real)
function Mantissa(m: seq<int>): Opt2 {
  IndexOfBound(m, 46);
  var dot := IndexOf(m, 46);
  if dot < 0 then (if |m| > 0 && AllDigits(m) then Some2(DigitsVal(m) as real) else None2)
  else
    var ip := m[..dot]; var fp := m[dot + 1..];
    if (|ip| + |fp|) > 0 && AllDigits(ip) && AllDigits(fp) then (Pow10Pos(|fp|); Some2(DigitsVal(ip) as real + (DigitsVal(fp) as real) / (Pow10(|fp|) as real))) else None2
}
// An exponent far beyond the text's length overflows or underflows whatever the digits are, so it is not expanded.
function Unsigned(s: seq<int>): Num {
  if s == U("Infinity") then PInf
  else
    IndexOfBound(s, 101); IndexOfBound(s, 69);
    var e1 := IndexOf(s, 101); var e2 := IndexOf(s, 69);
    var e := if e1 >= 0 then e1 else e2;
    if e < 0 then (match Mantissa(s) case Some2(x) => Fin(x) case None2 => NaN)
    else
      var m := s[..e]; var ex := s[e + 1..];
      var neg := |ex| > 0 && ex[0] == 45;
      var digs := if |ex| > 0 && (ex[0] == 45 || ex[0] == 43) then ex[1..] else ex;
      if IndexOf(m, 101) >= 0 || IndexOf(m, 69) >= 0 || |digs| == 0 || !AllDigits(digs) then NaN
      else match Mantissa(m)
        case None2 => NaN
        case Some2(x) => var p := DigitsVal(digs);
          if p > |s| + 400 then (if x == 0.0 || neg then Fin(0.0) else PInf)
          else Pow10Pos(p); Fin(if neg then x / (Pow10(p) as real) else x * (Pow10(p) as real))
}
function NegN(n: Num): Num { match n case Fin(r) => Fin(-r) case PInf => NInf case NInf => PInf case NaN => NaN }
function ParseNum(s0: seq<int>): Num {
  var s := TrimR(TrimL(s0));
  if |s| == 0 then Fin(0.0)
  else if |s| > 2 && s[0] == 48 && (s[1] == 120 || s[1] == 88) then (var v := RadixVal(s[2..], 16); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == 48 && (s[1] == 111 || s[1] == 79) then (var v := RadixVal(s[2..], 8); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == 48 && (s[1] == 98 || s[1] == 66) then (var v := RadixVal(s[2..], 2); if v < 0 then NaN else Fin(v as real))
  else if s[0] == 45 then NegN(Unsigned(s[1..]))
  else if s[0] == 43 then Unsigned(s[1..])
  else Unsigned(s)
}
// Number(text), with the value's size as a double: Infinity at or past OVF, 0 at or below UNF.
opaque function StrNum(s: seq<int>): Num {
  match ParseNum(s)
  case Fin(x) => if x >= OVF then PInf else if x <= -OVF then NInf else if -UNF <= x <= UNF then Fin(0.0) else Fin(x)
  case other => other
}
function ToNumber(v: J): Num {
  match v
  case JNull => Fin(0.0)
  case JBool(b) => Fin(if b then 1.0 else 0.0)
  case JNum(r) => Fin(r)
  case JStr(s) => StrNum(s)
  case JObj(_) => NaN
  case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then ElemNumber(a[0]) else NaN
}
// Number(String(x)) for the single element of an array (an array's text joins its elements, null as "").
function ElemNumber(x: J): Num {
  match x
  case JNull => Fin(0.0)
  case JBool(_) => NaN
  case JNum(r) => Fin(r)
  case JStr(s) => StrNum(s)
  case JObj(_) => NaN
  case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then ElemNumber(a[0]) else NaN
}
function JsNum(x: Opt): Num { if x.None? then NaN else ToNumber(x.v) }
function Safe(x: Opt, d: real): real { match JsNum(x) case Fin(r) => r case _ => d }
function Norm(a: seq<J>): seq<real> { seq(|a|, i requires 0 <= i < |a| => Safe(Some(a[i]), 0.0)) }

// ---- double steps on exact values ----
opaque function Ov(y: real): Num { if y >= OVF then PInf else if y <= -OVF then NInf else Fin(y) }
function XAdd(a: Num, b: Num): Num {
  match (a, b)
  case (NaN, _) => NaN
  case (_, NaN) => NaN
  case (PInf, NInf) => NaN
  case (NInf, PInf) => NaN
  case (PInf, _) => PInf
  case (_, PInf) => PInf
  case (NInf, _) => NInf
  case (_, NInf) => NInf
  case (Fin(x), Fin(y)) => Ov(x + y)
}
function XSub(a: Num, b: Num): Num { XAdd(a, NegN(b)) }
function XMulC(a: Num, c: real): Num requires c > 0.0 { match a case Fin(x) => Ov(x * c) case other => other }
function XDivC(a: Num, c: real): Num requires c >= 1.0 { match a case Fin(x) => Fin(x / c) case other => other }
predicate XLt(a: Num, b: Num) {
  match (a, b)
  case (NaN, _) => false
  case (_, NaN) => false
  case (Fin(x), Fin(y)) => x < y
  case (NInf, NInf) => false
  case (NInf, _) => true
  case (_, PInf) => !a.PInf?
  case (_, _) => false
}
predicate XLe(a: Num, b: Num) { !a.NaN? && !b.NaN? && !XLt(b, a) }
function XMin(a: Num, b: Num): Num { if a.NaN? || b.NaN? then NaN else if XLt(b, a) then b else a }
function XAbs(a: Num): Num { match a case Fin(x) => Fin(if x < 0.0 then -x else x) case NInf => PInf case other => other }
// r2: Math.round(v * 100) / 100 for a finite v (half up), else 0.
function R2X(a: Num): Num {
  match a
  case Fin(x) => (match Ov(x * 100.0) case Fin(y) => Fin(((y + 0.5).Floor as real) / 100.0) case other => other)
  case _ => Fin(0.0)
}
function Sum(xs: seq<real>): Num decreases |xs| { if |xs| == 0 then Fin(0.0) else XAdd(Sum(xs[..|xs| - 1]), Fin(xs[|xs| - 1])) }
// Math.floor(total / 6 * 100 + 1e-9) / 100
function CapOf(t: Num): Num {
  match t
  case Fin(x) => (match Ov(x / 6.0 * 100.0) case Fin(y) => Fin(((y + EPS).Floor as real) / 100.0) case other => other)
  case other => other
}

// ---- the statement ----
function At(xs: seq<real>, m: nat): real { if 1 <= m <= |xs| then xs[m - 1] else 0.0 }
function Bal(sb: real, pay: seq<real>, dis: seq<real>, n: nat): (r: seq<Num>) ensures |r| == n + 1 decreases n {
  if n == 0 then [R2X(Fin(sb))]
  else var p := Bal(sb, pay, dis, n - 1);
    p + [R2X(XSub(XAdd(p[n - 1], Fin(At(pay, n))), Fin(At(dis, n))))]
}
function Lines(sbal: seq<real>, rb: seq<Num>, k: nat): seq<Line> requires k <= |sbal| && k < |rb| decreases k {
  if k == 0 then []
  else var v := R2X(XSub(Fin(sbal[k - 1]), rb[k]));
    Lines(sbal, rb, k - 1) + (if XLt(Fin(LINE_TOL), XAbs(v)) then [Line(k, sbal[k - 1], rb[k], v)] else [])
}
function LowIdx(rb: seq<Num>, k: nat): (j: nat) requires 1 <= k < |rb| ensures 1 <= j <= k decreases k {
  if k == 1 then 1 else var j := LowIdx(rb, k - 1); if XLt(rb[k], rb[j]) then k else j
}

predicate HasCushion(sc: Opt) { sc.Some? && sc.v != JNull && sc.v != JStr([]) && JsNum(sc).Fin? }
predicate MepOk(m: Opt) { m.Some? && m.v != JNull && m.v != JStr([]) && !m.v.JBool? && JsNum(m).Fin? && JsNum(m).r > 0.0 }

opaque function Audit(pp: Opt, periods: nat): (r: Out) requires |Raw(Field(pp, U("stated_balances")))| <= periods ensures r.Done? && r.periods == periods && |r.rb| == periods + 1 {
  var sbF := Field(pp, U("starting_balance")); var scF := Field(pp, U("stated_cushion"));
  var bc := Field(pp, U("borrower_current")); var mep := Field(pp, U("monthly_escrow_payment")); var course := Field(pp, U("servicer_chosen_course"));
  var sb := Safe(sbF, 0.0);
  var pay := Norm(Raw(Field(pp, U("monthly_payments"))));
  var dis := Norm(Raw(Field(pp, U("disbursements"))));
  var sbal := Norm(Raw(Field(pp, U("stated_balances"))));
  var hasC := HasCushion(scF);
  var sc := Safe(scF, 0.0);
  var rb := Bal(sb, pay, dis, periods);
  var lines := Lines(sbal, rb, |sbal|);
  var total := R2X(Sum(dis));
  var cap := CapOf(total);
  var within := if hasC then ABool(XLe(XMulC(Fin(sc), 6.0), XAdd(total, Fin(EPS)))) else NoBool;
  var target := if hasC then R2X(XMin(Fin(sc), cap)) else cap;
  var lm := if periods >= 1 then LowIdx(rb, periods) else 1;
  var low := R2X(if periods >= 1 then rb[lm] else rb[0]);
  var isDef := periods >= 1 && XLt(low, Fin(-EPS));
  var spread := R2X(XSub(low, target));
  var isSho := !isDef && periods >= 1 && XLt(spread, Fin(-EPS));
  var isSur := !isDef && !isSho && periods >= 1 && XLt(Fin(EPS), spread);
  var mean := if |pay| > 0 then R2X(XDivC(Sum(pay), |pay| as real)) else Fin(0.0);
  var base := if MepOk(mep) then R2X(JsNum(mep)) else if |pay| > 0 && XLt(Fin(0.0), mean) then mean else Fin(0.0);
  var src := if MepOk(mep) then SRC_MEP else if |pay| > 0 && XLt(Fin(0.0), mean) then SRC_MEAN else SRC_NONE;
  var shortage := if isDef then R2X(NegN(low)) else if isSho then R2X(NegN(spread)) else Fin(0.0);
  var surplus := if isSur then R2X(spread) else Fin(0.0);
  var above := XLe(XSub(base, Fin(EPS)), shortage);
  var atOr := if isSho && src != SRC_NONE then ABool(above) else NoBool;
  var courses := if !isSho then [] else if src == SRC_NONE || above then [C_NOTHING, C_EQUAL] else COURSES;
  var cp := if isSho && course.Some? && course.v.JStr? && course.v.s in COURSES then ABool(course.v.s in courses) else NoBool;
  var refundCase := isSur && XLe(Fin(REFUND_FLOOR - EPS), surplus);
  var bcGiven := bc.Some? && bc.v.JBool?;
  var unverified := refundCase && !bcGiven;
  var required := refundCase && bcGiven && bc.v.b;
  var status := if isDef then ST_DEF else if isSho then ST_SHO else if isSur then ST_SUR else ST_BAL;
  Done(periods, R2X(Fin(sb)), rb, low, lm, target, total, cap, if hasC then ANum(R2X(Fin(sc))) else NoNum, within, status,
       shortage, surplus, base, src, atOr, courses, cp, required, unverified, lines, !unverified, |lines| > 0 || unverified)
}

function Max3(a: nat, b: nat, c: nat): nat { if a >= b && a >= c then a else if b >= c then b else c }

opaque function Compute(pp: Opt): (r: Out) ensures r.Done? ==> |r.rb| == r.periods + 1 {
  var sbF := Field(pp, U("starting_balance")); var scF := Field(pp, U("stated_cushion"));
  var rp := Raw(Field(pp, U("monthly_payments"))); var rd := Raw(Field(pp, U("disbursements"))); var rs := Raw(Field(pp, U("stated_balances")));
  var ip := FirstText(rp); var id := FirstText(rd); var ib := FirstText(rs);
  if IsText(sbF) then RefusedText(U("starting_balance"))
  else if IsText(scF) then RefusedText(U("stated_cushion"))
  else if ip >= 0 then RefusedText(U("monthly_payments[") + Dec(ip) + U("]"))
  else if id >= 0 then RefusedText(U("disbursements[") + Dec(id) + U("]"))
  else if ib >= 0 then RefusedText(U("stated_balances[") + Dec(ib) + U("]"))
  else var maxLen := Max3(|rp|, |rd|, |rs|);
    if maxLen > MAX_PERIODS then RefusedPeriods(maxLen) else Audit(pp, maxLen)
}

// ---- facts about the model's parts ----
lemma BalAt(sb: real, pay: seq<real>, dis: seq<real>, n: nat, m: nat) requires m <= n ensures Bal(sb, pay, dis, n)[m] == Bal(sb, pay, dis, m)[m] decreases n {
  if n > m { BalAt(sb, pay, dis, n - 1, m); }
}
lemma BalStep(sb: real, pay: seq<real>, dis: seq<real>, n: nat)
  ensures Bal(sb, pay, dis, n)[0] == R2X(Fin(sb))
  ensures forall m :: 1 <= m <= n ==> Bal(sb, pay, dis, n)[m] == R2X(XSub(XAdd(Bal(sb, pay, dis, n)[m - 1], Fin(At(pay, m))), Fin(At(dis, m))))
{
  BalAt(sb, pay, dis, n, 0);
  forall m | 1 <= m <= n ensures Bal(sb, pay, dis, n)[m] == R2X(XSub(XAdd(Bal(sb, pay, dis, n)[m - 1], Fin(At(pay, m))), Fin(At(dis, m)))) {
    BalAt(sb, pay, dis, n, m); BalAt(sb, pay, dis, n, m - 1); BalAt(sb, pay, dis, m, m - 1);
  }
}
lemma R2NotNaN(a: Num) ensures !R2X(a).NaN? { reveal Ov(); }
lemma BalNoNaN(sb: real, pay: seq<real>, dis: seq<real>, n: nat) ensures forall m :: 0 <= m <= n ==> !Bal(sb, pay, dis, n)[m].NaN? {
  BalStep(sb, pay, dis, n);
  forall m | 0 <= m <= n ensures !Bal(sb, pay, dis, n)[m].NaN? {
    if m == 0 { R2NotNaN(Fin(sb)); } else { R2NotNaN(XSub(XAdd(Bal(sb, pay, dis, n)[m - 1], Fin(At(pay, m))), Fin(At(dis, m)))); }
  }
}
lemma LtOrder(a: Num, b: Num, c: Num) requires !a.NaN? && !b.NaN? && !c.NaN?
  ensures !XLt(a, a) && (XLt(a, b) || XLt(b, a) || a == b) && (XLt(a, b) && XLt(b, c) ==> XLt(a, c)) && (XLt(a, b) && !XLt(c, b) ==> XLt(a, c)) { }
lemma LowProps(rb: seq<Num>, k: nat) requires 1 <= k < |rb| requires forall m :: 0 <= m < |rb| ==> !rb[m].NaN?
  ensures forall m :: 1 <= m <= k ==> !XLt(rb[m], rb[LowIdx(rb, k)])
  ensures forall m :: 1 <= m < LowIdx(rb, k) ==> XLt(rb[LowIdx(rb, k)], rb[m])
  decreases k
{
  if k > 1 {
    LowProps(rb, k - 1);
    var j := LowIdx(rb, k - 1);
    if XLt(rb[k], rb[j]) {
      forall m | 1 <= m < k ensures XLt(rb[k], rb[m]) { LtOrder(rb[k], rb[j], rb[m]); }
      LtOrder(rb[k], rb[k], rb[k]);
    } else {
      forall m | 1 <= m <= k ensures !XLt(rb[m], rb[j]) { LtOrder(rb[m], rb[j], rb[m]); }
    }
  }
}
lemma LinesProps(sbal: seq<real>, rb: seq<Num>, k: nat) requires k <= |sbal| && k < |rb|
  ensures forall i :: 0 <= i < |Lines(sbal, rb, k)| ==> var l := Lines(sbal, rb, k)[i]; 1 <= l.month <= k && l.stated == sbal[l.month - 1] && l.recomputed == rb[l.month] && l.variance == R2X(XSub(Fin(l.stated), l.recomputed))
  ensures forall i, j :: 0 <= i < j < |Lines(sbal, rb, k)| ==> Lines(sbal, rb, k)[i].month < Lines(sbal, rb, k)[j].month
  ensures forall m :: 1 <= m <= k ==> ((exists i :: 0 <= i < |Lines(sbal, rb, k)| && Lines(sbal, rb, k)[i].month == m) <==> XLt(Fin(LINE_TOL), XAbs(R2X(XSub(Fin(sbal[m - 1]), rb[m])))))
  decreases k
{
  if k > 0 {
    LinesProps(sbal, rb, k - 1);
    var prev := Lines(sbal, rb, k - 1);
    var v := R2X(XSub(Fin(sbal[k - 1]), rb[k]));
    var L := Lines(sbal, rb, k);
    assert L == prev + (if XLt(Fin(LINE_TOL), XAbs(v)) then [Line(k, sbal[k - 1], rb[k], v)] else []);
    forall m | 1 <= m <= k ensures (exists i :: 0 <= i < |L| && L[i].month == m) <==> XLt(Fin(LINE_TOL), XAbs(R2X(XSub(Fin(sbal[m - 1]), rb[m])))) {
      if m < k {
        if exists i :: 0 <= i < |L| && L[i].month == m { var i :| 0 <= i < |L| && L[i].month == m; if i >= |prev| { assert L[i].month == k; } else { assert prev[i].month == m; } }
        if exists i :: 0 <= i < |prev| && prev[i].month == m { var i :| 0 <= i < |prev| && prev[i].month == m; assert L[i] == prev[i]; }
      } else {
        if exists i :: 0 <= i < |L| && L[i].month == m { var i :| 0 <= i < |L| && L[i].month == m; if i < |prev| { assert prev[i].month <= k - 1; } }
        if XLt(Fin(LINE_TOL), XAbs(v)) { assert L[|prev|].month == k; }
      }
    }
  }
}
lemma FirstTextIs(a: seq<J>) ensures FirstText(a) < |a| && (FirstText(a) >= 0 ==> a[FirstText(a)].JStr? && forall k :: 0 <= k < FirstText(a) ==> !a[k].JStr?) && (FirstText(a) < 0 ==> forall k :: 0 <= k < |a| ==> !a[k].JStr?) decreases |a| {
  if |a| > 0 && !a[0].JStr? { FirstTextIs(a[1..]); assert forall k :: 1 <= k < |a| ==> a[k] == a[1..][k - 1]; }
}


// ---- specification helpers (separate from the model's functions; opaque, revealed only in the lemmas) ----
opaque function SFind(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| { if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else SFind(ps[1..], key) }
opaque function SF(pp: Opt, key: seq<int>): Opt { if pp.Some? && pp.v.JObj? then SFind(pp.v.o, key) else None }
opaque predicate SText(x: Opt) { x.Some? && x.v.JStr? }
opaque function SA(pp: Opt, key: seq<int>): seq<J> { var x := SF(pp, key); if x.Some? && x.v.JArr? then x.v.a else [] }
opaque predicate SHasStr(a: seq<J>) { exists i :: 0 <= i < |a| && a[i].JStr? }
// the number of members before the first text
opaque function SLead(a: seq<J>): nat decreases |a| { if |a| == 0 || a[0].JStr? then 0 else 1 + SLead(a[1..]) }
opaque function SDec(n: nat): seq<int> { if n >= 10 then SDec(n / 10) + [n % 10 + 48] else [n + 48] }
opaque predicate SAnyText(pp: Opt) {
  SText(SF(pp, U("starting_balance"))) || SText(SF(pp, U("stated_cushion"))) || SHasStr(SA(pp, U("monthly_payments"))) || SHasStr(SA(pp, U("disbursements"))) || SHasStr(SA(pp, U("stated_balances")))
}
opaque function SName(pp: Opt): seq<int> {
  if SText(SF(pp, U("starting_balance"))) then U("starting_balance")
  else if SText(SF(pp, U("stated_cushion"))) then U("stated_cushion")
  else if SHasStr(SA(pp, U("monthly_payments"))) then U("monthly_payments[") + SDec(SLead(SA(pp, U("monthly_payments")))) + U("]")
  else if SHasStr(SA(pp, U("disbursements"))) then U("disbursements[") + SDec(SLead(SA(pp, U("disbursements")))) + U("]")
  else U("stated_balances[") + SDec(SLead(SA(pp, U("stated_balances")))) + U("]")
}
opaque function SMaxLen(pp: Opt): nat {
  var a := |SA(pp, U("monthly_payments"))|; var b := |SA(pp, U("disbursements"))|; var c := |SA(pp, U("stated_balances"))|;
  if a < b then (if b < c then c else b) else (if a < c then c else a)
}
// Number(value) of a JSON value; text is read with the model's StrNum.
opaque function SNumJ(j: J): Num {
  match j
  case JNull => Fin(0.0)
  case JBool(b) => if b then Fin(1.0) else Fin(0.0)
  case JNum(r) => Fin(r)
  case JStr(s) => StrNum(s)
  case JObj(_) => NaN
  case JArr(a) => if |a| > 1 then NaN else if |a| == 0 then Fin(0.0) else SElemJ(a[0])
}
opaque function SElemJ(j: J): Num {
  match j
  case JNull => Fin(0.0)
  case JBool(_) => NaN
  case JNum(r) => Fin(r)
  case JStr(s) => StrNum(s)
  case JObj(_) => NaN
  case JArr(a) => if |a| > 1 then NaN else if |a| == 0 then Fin(0.0) else SElemJ(a[0])
}
// safeNum(v, 0)
opaque function SSafe(x: Opt): real { if x.Some? && SNumJ(x.v).Fin? then SNumJ(x.v).r else 0.0 }
opaque function SVals(pp: Opt, key: seq<int>): seq<real> { var a := SA(pp, key); seq(|a|, i requires 0 <= i < |a| => SSafe(Some(a[i]))) }
opaque function SAt(xs: seq<real>, m: nat): real { if m == 0 || m > |xs| then 0.0 else xs[m - 1] }
// a double's size: Infinity from OVF on
opaque function SOv(y: real): Num { if -OVF < y < OVF then Fin(y) else if y > 0.0 then PInf else NInf }
opaque function SAdd(a: Num, b: Num): Num {
  if a.NaN? || b.NaN? || (a.PInf? && b.NInf?) || (a.NInf? && b.PInf?) then NaN
  else if a.PInf? || b.PInf? then PInf else if a.NInf? || b.NInf? then NInf else SOv(a.r + b.r)
}
opaque function SNeg(a: Num): Num { if a.Fin? then Fin(0.0 - a.r) else if a.PInf? then NInf else if a.NInf? then PInf else NaN }
// Math.round(v * 100) / 100 for a finite v: the whole number of cents nearest v * 100, halves up.
opaque function SR2(a: Num): Num { if !a.Fin? then Fin(0.0) else if !SOv(a.r * 100.0).Fin? then SOv(a.r * 100.0) else Fin((a.r * 100.0 + 0.5).Floor as real / 100.0) }
opaque predicate SLt(a: Num, b: Num) {
  !a.NaN? && !b.NaN? && (if a.Fin? && b.Fin? then a.r < b.r else (a.NInf? && !b.NInf?) || (b.PInf? && !a.PInf?))
}
opaque predicate SLe(a: Num, b: Num) { !a.NaN? && !b.NaN? && (SLt(a, b) || a == b) }
opaque function SMin(a: Num, b: Num): Num { if a.NaN? || b.NaN? then NaN else if SLt(b, a) then b else a }
opaque function SAbs(a: Num): Num { if a.Fin? && a.r < 0.0 then Fin(-a.r) else if a.NInf? then PInf else a }
opaque function SSum(xs: seq<real>): Num decreases |xs| { if xs == [] then Fin(0.0) else SAdd(SSum(xs[..|xs| - 1]), Fin(xs[|xs| - 1])) }
opaque predicate SIsInt(x: real) { x == x.Floor as real }
opaque predicate SHasCushion(pp: Opt) { var c := SF(pp, U("stated_cushion")); c.Some? && c.v != JNull && c.v != JStr([]) && SNumJ(c.v).Fin? }
opaque predicate SMepOk(pp: Opt) { var c := SF(pp, U("monthly_escrow_payment")); c.Some? && !c.v.JNull? && !c.v.JBool? && c.v != JStr([]) && SNumJ(c.v).Fin? && SNumJ(c.v).r > 0.0 }
opaque function SMep(pp: Opt): Num { var c := SF(pp, U("monthly_escrow_payment")); if c.Some? then SNumJ(c.v) else NaN }
opaque function SMean(pp: Opt): Num { var v := SVals(pp, U("monthly_payments")); var s := SSum(v); if |v| == 0 then Fin(0.0) else if s.Fin? then SR2(Fin(s.r / |v| as real)) else SR2(s) }

// ---- the specification helpers agree with the model's parts ----
lemma FindEq(ps: seq<(seq<int>, J)>, key: seq<int>) ensures SFind(ps, key) == Find(ps, key) decreases |ps| { reveal SFind(); if |ps| > 0 { FindEq(ps[1..], key); } }
lemma LeadEq(a: seq<J>) ensures (SHasStr(a) <==> FirstText(a) >= 0) && (FirstText(a) >= 0 ==> SLead(a) == FirstText(a)) decreases |a| {
  reveal SHasStr(), SLead();
  if |a| > 0 && !a[0].JStr? {
    LeadEq(a[1..]);
    if SHasStr(a) { var i :| 0 <= i < |a| && a[i].JStr?; assert a[1..][i - 1].JStr?; }
    if SHasStr(a[1..]) { var i :| 0 <= i < |a[1..]| && a[1..][i].JStr?; assert a[i + 1].JStr?; }
  }
  if |a| > 0 && a[0].JStr? { assert a[0].JStr?; }
}
lemma DecEq(n: nat) ensures SDec(n) == Dec(n) decreases n { reveal SDec(); if n >= 10 { DecEq(n / 10); } }
lemma NumEq(j: J) ensures SNumJ(j) == ToNumber(j) && SElemJ(j) == ElemNumber(j) decreases j {
  reveal SNumJ(), SElemJ();
  if j.JArr? && |j.a| == 1 { assert j.a[0] in j.a; NumEq(j.a[0]); }
}
lemma FieldEqs(pp: Opt, key: seq<int>)
  ensures SF(pp, key) == Field(pp, key) && SA(pp, key) == Raw(Field(pp, key)) && SVals(pp, key) == Norm(Raw(Field(pp, key)))
  ensures (SHasStr(SA(pp, key)) <==> FirstText(Raw(Field(pp, key))) >= 0) && (SHasStr(SA(pp, key)) ==> SLead(SA(pp, key)) == FirstText(Raw(Field(pp, key))))
{
  reveal SF(), SA(), SVals(), SSafe();
  if pp.Some? && pp.v.JObj? { FindEq(pp.v.o, key); }
  LeadEq(SA(pp, key));
  var a := SA(pp, key);
  forall i | 0 <= i < |a| ensures SSafe(Some(a[i])) == Safe(Some(a[i]), 0.0) { NumEq(a[i]); }
}
lemma OpEqs()
  ensures forall y: real :: SOv(y) == Ov(y)
  ensures forall a: Num, b: Num :: SAdd(a, b) == XAdd(a, b) && SLt(a, b) == XLt(a, b) && SLe(a, b) == XLe(a, b) && SMin(a, b) == XMin(a, b)
  ensures forall a: Num :: SNeg(a) == NegN(a) && SR2(a) == R2X(a) && SAbs(a) == XAbs(a)
  ensures forall xs: seq<real>, m: nat :: SAt(xs, m) == At(xs, m)
{
  reveal SOv(), Ov(), SAdd(), SLt(), SLe(), SMin(), SNeg(), SR2(), SAbs(), SAt();
}
lemma SumEq(xs: seq<real>) ensures SSum(xs) == Sum(xs) decreases |xs| { reveal SSum(); OpEqs(); if |xs| > 0 { SumEq(xs[..|xs| - 1]); } }

// ---- the stated properties, proved about the opaque Compute ----
lemma CD(pp: Opt)
  ensures Compute(pp).Done? ==> !SAnyText(pp) && SMaxLen(pp) <= 12 && |Raw(Field(pp, U("stated_balances")))| <= SMaxLen(pp) && Compute(pp) == Audit(pp, SMaxLen(pp))
{
  reveal Compute(), SAnyText(), SMaxLen(), SText();
  FieldEqs(pp, U("starting_balance")); FieldEqs(pp, U("stated_cushion")); FieldEqs(pp, U("monthly_payments")); FieldEqs(pp, U("disbursements")); FieldEqs(pp, U("stated_balances")); FieldEqs(pp, U("borrower_current")); FieldEqs(pp, U("monthly_escrow_payment")); FieldEqs(pp, U("servicer_chosen_course"));
}

lemma GA(pp: Opt)
  ensures var o := Compute(pp); o.RefusedText? <==> SAnyText(pp)
  ensures var o := Compute(pp); o.RefusedText? ==> o.field == SName(pp)
  ensures var o := Compute(pp); o.RefusedPeriods? <==> !SAnyText(pp) && SMaxLen(pp) > 12
  ensures var o := Compute(pp); o.RefusedPeriods? ==> o.supplied == SMaxLen(pp)
{
  reveal Compute(), SAnyText(), SName(), SText(), SMaxLen();
  FieldEqs(pp, U("starting_balance")); FieldEqs(pp, U("stated_cushion")); FieldEqs(pp, U("monthly_payments")); FieldEqs(pp, U("disbursements")); FieldEqs(pp, U("stated_balances")); FieldEqs(pp, U("borrower_current")); FieldEqs(pp, U("monthly_escrow_payment")); FieldEqs(pp, U("servicer_chosen_course"));
  var rp := Raw(Field(pp, U("monthly_payments"))); var rd := Raw(Field(pp, U("disbursements"))); var rs := Raw(Field(pp, U("stated_balances")));
  if FirstText(rp) >= 0 { DecEq(FirstText(rp)); }
  if FirstText(rd) >= 0 { DecEq(FirstText(rd)); }
  if FirstText(rs) >= 0 { DecEq(FirstText(rs)); }
}

lemma GB(pp: Opt)
  ensures var o := Compute(pp); o.Done? ==> o.periods == SMaxLen(pp) && |o.rb| == o.periods + 1 && o.start == o.rb[0]
  ensures var o := Compute(pp); o.Done? ==> o.rb[0] == SR2(Fin(SSafe(SF(pp, U("starting_balance")))))
  ensures var o := Compute(pp); o.Done? ==> forall m :: 1 <= m <= o.periods ==> o.rb[m] == SR2(SAdd(SAdd(o.rb[m - 1], Fin(SAt(SVals(pp, U("monthly_payments")), m))), SNeg(Fin(SAt(SVals(pp, U("disbursements")), m)))))
{
  CD(pp);
  if Compute(pp).Done? {
    reveal Audit();
    FieldEqs(pp, U("starting_balance")); FieldEqs(pp, U("stated_cushion")); FieldEqs(pp, U("monthly_payments")); FieldEqs(pp, U("disbursements")); FieldEqs(pp, U("stated_balances")); FieldEqs(pp, U("borrower_current")); FieldEqs(pp, U("monthly_escrow_payment")); FieldEqs(pp, U("servicer_chosen_course"));
    OpEqs();
    var n := SMaxLen(pp);
    var sb := Safe(Field(pp, U("starting_balance")), 0.0);
    var pay := Norm(Raw(Field(pp, U("monthly_payments")))); var dis := Norm(Raw(Field(pp, U("disbursements"))));
    reveal SSafe(); NumEqOpt(Field(pp, U("starting_balance"))); BalStep(sb, pay, dis, n);
  }
}

lemma GC(pp: Opt)
  ensures var o := Compute(pp); o.Done? ==> forall i :: 0 <= i < |o.lines| ==> 1 <= o.lines[i].month <= o.periods && o.lines[i].month <= |SVals(pp, U("stated_balances"))| && o.lines[i].stated == SVals(pp, U("stated_balances"))[o.lines[i].month - 1] && o.lines[i].recomputed == o.rb[o.lines[i].month] && o.lines[i].variance == SR2(SAdd(Fin(o.lines[i].stated), SNeg(o.lines[i].recomputed)))
  ensures var o := Compute(pp); o.Done? ==> forall i, j :: 0 <= i < j < |o.lines| ==> o.lines[i].month < o.lines[j].month
  ensures var o := Compute(pp); o.Done? ==> forall m :: 1 <= m <= |SVals(pp, U("stated_balances"))| && m <= o.periods ==> ((exists i :: 0 <= i < |o.lines| && o.lines[i].month == m) <==> SLt(Fin(1.0 / 100.0), SAbs(SR2(SAdd(Fin(SVals(pp, U("stated_balances"))[m - 1]), SNeg(o.rb[m]))))))
{
  CD(pp);
  if Compute(pp).Done? {
    reveal Audit();
    FieldEqs(pp, U("starting_balance")); FieldEqs(pp, U("stated_cushion")); FieldEqs(pp, U("monthly_payments")); FieldEqs(pp, U("disbursements")); FieldEqs(pp, U("stated_balances")); FieldEqs(pp, U("borrower_current")); FieldEqs(pp, U("monthly_escrow_payment")); FieldEqs(pp, U("servicer_chosen_course"));
    OpEqs();
    var n := SMaxLen(pp);
    var sb := Safe(Field(pp, U("starting_balance")), 0.0);
    var pay := Norm(Raw(Field(pp, U("monthly_payments")))); var dis := Norm(Raw(Field(pp, U("disbursements"))));
    var sbal := Norm(Raw(Field(pp, U("stated_balances")))); LinesProps(sbal, Bal(sb, pay, dis, n), |sbal|);
  }
}

lemma AuditCush(pp: Opt, periods: nat) requires |Raw(Field(pp, U("stated_balances")))| <= periods
  ensures var r := Audit(pp, periods); var sc := Field(pp, U("stated_cushion")); r.total == R2X(Sum(Norm(Raw(Field(pp, U("disbursements")))))) && r.cap == CapOf(r.total)
  ensures var r := Audit(pp, periods); var sc := Field(pp, U("stated_cushion")); r.withinCap == (if HasCushion(sc) then ABool(XLe(XMulC(Fin(Safe(sc, 0.0)), 6.0), XAdd(r.total, Fin(EPS)))) else NoBool)
  ensures var r := Audit(pp, periods); var sc := Field(pp, U("stated_cushion")); r.cushion == (if HasCushion(sc) then ANum(R2X(Fin(Safe(sc, 0.0)))) else NoNum) && r.target == (if HasCushion(sc) then R2X(XMin(Fin(Safe(sc, 0.0)), r.cap)) else r.cap)
{ reveal Audit(); }
lemma CapFacts(t: Num)
  ensures t.Fin? && CapOf(t).Fin? ==> SIsInt(CapOf(t).r * 100.0) && CapOf(t).r * 100.0 <= t.r * 100.0 / 6.0 + 1.0 / 1000000000.0 < CapOf(t).r * 100.0 + 1.0
  ensures (t.Fin? ==> (CapOf(t).Fin? <==> SOv(t.r * 100.0 / 6.0).Fin?)) && (!t.Fin? ==> CapOf(t) == t)
{
  reveal Ov(), SOv(), SIsInt();
  if t.Fin? {
    assert t.r / 6.0 * 100.0 == t.r * 100.0 / 6.0;
    if CapOf(t).Fin? {
      var y := t.r * 100.0 / 6.0;
      var f := (y + EPS).Floor;
      assert CapOf(t) == Fin((f as real) / 100.0);
      assert (f as real) / 100.0 * 100.0 == f as real;
    }
  }
}
lemma GD(pp: Opt)
  ensures var o := Compute(pp); o.Done? ==> |SVals(pp, U("stated_balances"))| <= o.periods && o.total == SR2(SSum(SVals(pp, U("disbursements"))))
  ensures var o := Compute(pp); o.Done? && o.total.Fin? && o.cap.Fin? ==> SIsInt(o.cap.r * 100.0) && o.cap.r * 100.0 <= o.total.r * 100.0 / 6.0 + 1.0 / 1000000000.0 < o.cap.r * 100.0 + 1.0
  ensures var o := Compute(pp); o.Done? ==> (o.total.Fin? ==> (o.cap.Fin? <==> SOv(o.total.r * 100.0 / 6.0).Fin?)) && (!o.total.Fin? ==> o.cap == o.total)
{
  CD(pp);
  if Compute(pp).Done? {
    AuditCush(pp, SMaxLen(pp));
    CapFacts(Compute(pp).total);
    FieldEqs(pp, U("disbursements")); FieldEqs(pp, U("stated_balances"));
    OpEqs(); SumEq(Norm(Raw(Field(pp, U("disbursements")))));
  }
}

lemma GD2(pp: Opt)
  ensures var o := Compute(pp); o.Done? ==> (o.withinCap.ABool? <==> SHasCushion(pp)) && (o.cushion.ANum? <==> SHasCushion(pp)) && (!SHasCushion(pp) ==> o.target == o.cap)
  ensures var o := Compute(pp); o.Done? && SHasCushion(pp) ==> o.withinCap.b == SLe(SOv(SSafe(SF(pp, U("stated_cushion"))) * 6.0), SAdd(o.total, Fin(1.0 / 1000000000.0))) && o.cushion.n == SR2(Fin(SSafe(SF(pp, U("stated_cushion"))))) && o.target == SR2(SMin(Fin(SSafe(SF(pp, U("stated_cushion")))), o.cap))
{
  CD(pp);
  if Compute(pp).Done? {
    var n := SMaxLen(pp);
    AuditCush(pp, n);
    FieldEqs(pp, U("stated_cushion")); FieldEqs(pp, U("disbursements")); FieldEqs(pp, U("stated_balances"));
    OpEqs();
    reveal SSafe(), SHasCushion(); NumEqOpt(Field(pp, U("stated_cushion"))); SumEq(Norm(Raw(Field(pp, U("disbursements")))));
    var sc := Field(pp, U("stated_cushion")); var o := Compute(pp);
    assert SF(pp, U("stated_cushion")) == sc;
    assert HasCushion(sc) == SHasCushion(pp);
    assert SSafe(SF(pp, U("stated_cushion"))) == Safe(sc, 0.0);
    var c := Safe(sc, 0.0);
    assert SOv(c * 6.0) == Ov(c * 6.0);
    assert XMulC(Fin(c), 6.0) == Ov(c * 6.0);
    assert SAdd(o.total, Fin(EPS)) == XAdd(o.total, Fin(EPS));
    assert SLe(Ov(c * 6.0), XAdd(o.total, Fin(EPS))) == XLe(Ov(c * 6.0), XAdd(o.total, Fin(EPS)));
    assert SR2(Fin(c)) == R2X(Fin(c));
    assert SMin(Fin(c), o.cap) == XMin(Fin(c), o.cap);
  }
}

lemma GE(pp: Opt)
  ensures var o := Compute(pp); o.Done? && o.periods >= 1 ==> 1 <= o.lowMonth <= o.periods && (forall m :: 1 <= m <= o.periods ==> !SLt(o.rb[m], o.rb[o.lowMonth])) && (forall m :: 1 <= m < o.lowMonth ==> SLt(o.rb[o.lowMonth], o.rb[m])) && o.low == SR2(o.rb[o.lowMonth])
  ensures var o := Compute(pp); o.Done? && o.periods == 0 ==> o.lowMonth == 1 && o.low == SR2(o.rb[0])
  ensures var o := Compute(pp); o.Done? ==> (o.status == U("deficiency") <==> o.periods >= 1 && SLt(o.low, Fin(-1.0 / 1000000000.0)))
  ensures var o := Compute(pp); o.Done? ==> (o.status == U("shortage") <==> o.periods >= 1 && !SLt(o.low, Fin(-1.0 / 1000000000.0)) && SLt(SR2(SAdd(o.low, SNeg(o.target))), Fin(-1.0 / 1000000000.0)))
  ensures var o := Compute(pp); o.Done? ==> (o.status == U("surplus") <==> o.periods >= 1 && !SLt(o.low, Fin(-1.0 / 1000000000.0)) && !SLt(SR2(SAdd(o.low, SNeg(o.target))), Fin(-1.0 / 1000000000.0)) && SLt(Fin(1.0 / 1000000000.0), SR2(SAdd(o.low, SNeg(o.target)))))
  ensures var o := Compute(pp); o.Done? ==> o.status in [U("deficiency"), U("shortage"), U("surplus"), U("balanced")]
{
  CD(pp); Distinct();
  if Compute(pp).Done? {
    reveal Audit();
    FieldEqs(pp, U("starting_balance")); FieldEqs(pp, U("stated_cushion")); FieldEqs(pp, U("monthly_payments")); FieldEqs(pp, U("disbursements")); FieldEqs(pp, U("stated_balances")); FieldEqs(pp, U("borrower_current")); FieldEqs(pp, U("monthly_escrow_payment")); FieldEqs(pp, U("servicer_chosen_course"));
    OpEqs();
    var n := SMaxLen(pp);
    var sb := Safe(Field(pp, U("starting_balance")), 0.0);
    var pay := Norm(Raw(Field(pp, U("monthly_payments")))); var dis := Norm(Raw(Field(pp, U("disbursements"))));
    BalNoNaN(sb, pay, dis, n); if n >= 1 { LowProps(Bal(sb, pay, dis, n), n); }
  }
}

lemma GF(pp: Opt)
  ensures var o := Compute(pp); o.Done? ==> o.shortage == (if o.status == U("deficiency") then SR2(SNeg(o.low)) else if o.status == U("shortage") then SR2(SNeg(SR2(SAdd(o.low, SNeg(o.target))))) else Fin(0.0))
  ensures var o := Compute(pp); o.Done? ==> o.surplus == (if o.status == U("surplus") then SR2(SR2(SAdd(o.low, SNeg(o.target)))) else Fin(0.0))
  ensures var o := Compute(pp); o.Done? ==> (o.baseSource == U("monthly_escrow_payment") <==> SMepOk(pp)) && (SMepOk(pp) ==> o.base == SR2(SMep(pp)))
  ensures var o := Compute(pp); o.Done? && !SMepOk(pp) ==> if |SVals(pp, U("monthly_payments"))| > 0 && SLt(Fin(0.0), SMean(pp)) then o.baseSource == U("mean_of_monthly_payments") && o.base == SMean(pp) else o.baseSource == U("unavailable") && o.base == Fin(0.0)
{
  CD(pp); Distinct();
  if Compute(pp).Done? {
    reveal Audit();
    FieldEqs(pp, U("starting_balance")); FieldEqs(pp, U("stated_cushion")); FieldEqs(pp, U("monthly_payments")); FieldEqs(pp, U("disbursements")); FieldEqs(pp, U("stated_balances")); FieldEqs(pp, U("borrower_current")); FieldEqs(pp, U("monthly_escrow_payment")); FieldEqs(pp, U("servicer_chosen_course"));
    OpEqs();
    var n := SMaxLen(pp);
    var sb := Safe(Field(pp, U("starting_balance")), 0.0);
    var pay := Norm(Raw(Field(pp, U("monthly_payments")))); var dis := Norm(Raw(Field(pp, U("disbursements"))));
    reveal SMepOk(), SMep(), SMean(); NumEqOpt(Field(pp, U("monthly_escrow_payment"))); SumEq(pay);
  }
}

lemma GG(pp: Opt)
  ensures var o := Compute(pp); o.Done? ==> o.courses == (if o.status != U("shortage") then [] else if o.baseSource == U("unavailable") || SLe(SAdd(o.base, Fin(-1.0 / 1000000000.0)), o.shortage) then [U("do_nothing"), U("repay_equal_monthly_12_plus_months")] else [U("do_nothing"), U("repay_within_30_days"), U("repay_equal_monthly_12_plus_months")])
  ensures var o := Compute(pp); o.Done? ==> o.atOrAbove == (if o.status != U("shortage") || o.baseSource == U("unavailable") then NoBool else ABool(SLe(SAdd(o.base, Fin(-1.0 / 1000000000.0)), o.shortage)))
  ensures var o := Compute(pp); o.Done? ==> o.coursePermitted == (if o.status == U("shortage") && SF(pp, U("servicer_chosen_course")).Some? && SF(pp, U("servicer_chosen_course")).v.JStr? && SF(pp, U("servicer_chosen_course")).v.s in [U("do_nothing"), U("repay_within_30_days"), U("repay_equal_monthly_12_plus_months")] then ABool(SF(pp, U("servicer_chosen_course")).v.s in o.courses) else NoBool)
  ensures var o := Compute(pp); o.Done? ==> o.refundUnverified == (o.status == U("surplus") && SLe(Fin(50.0 - 1.0 / 1000000000.0), o.surplus) && !(SF(pp, U("borrower_current")).Some? && SF(pp, U("borrower_current")).v.JBool?))
  ensures var o := Compute(pp); o.Done? ==> o.refundRequired == (o.status == U("surplus") && SLe(Fin(50.0 - 1.0 / 1000000000.0), o.surplus) && SF(pp, U("borrower_current")) == Some(JBool(true)))
  ensures var o := Compute(pp); o.Done? ==> o.manual == (|o.lines| > 0 || o.refundUnverified) && o.refusalFree == !o.refundUnverified
{
  CD(pp); Distinct();
  if Compute(pp).Done? {
    reveal Audit();
    FieldEqs(pp, U("starting_balance")); FieldEqs(pp, U("stated_cushion")); FieldEqs(pp, U("monthly_payments")); FieldEqs(pp, U("disbursements")); FieldEqs(pp, U("stated_balances")); FieldEqs(pp, U("borrower_current")); FieldEqs(pp, U("monthly_escrow_payment")); FieldEqs(pp, U("servicer_chosen_course"));
    OpEqs();
    var n := SMaxLen(pp);
    var sb := Safe(Field(pp, U("starting_balance")), 0.0);
    var pay := Norm(Raw(Field(pp, U("monthly_payments")))); var dis := Norm(Raw(Field(pp, U("disbursements"))));
    
  }
}

lemma Distinct()
  ensures U("deficiency") != U("shortage") && U("deficiency") != U("surplus") && U("deficiency") != U("balanced") && U("shortage") != U("surplus") && U("shortage") != U("balanced") && U("surplus") != U("balanced")
  ensures U("monthly_escrow_payment") != U("mean_of_monthly_payments") && U("monthly_escrow_payment") != U("unavailable") && U("mean_of_monthly_payments") != U("unavailable")
{
  assert U("deficiency")[0] == 100 && U("shortage")[0] == 115 && U("surplus")[0] == 115 && U("balanced")[0] == 98 && U("shortage")[1] == 104 && U("surplus")[1] == 117;
  assert U("monthly_escrow_payment")[0] == 109 && U("monthly_escrow_payment")[1] == 111 && U("mean_of_monthly_payments")[0] == 109 && U("mean_of_monthly_payments")[1] == 101 && U("unavailable")[0] == 117;
}

lemma NumEqOpt(x: Opt) ensures x.Some? ==> SNumJ(x.v) == ToNumber(x.v) { if x.Some? { NumEq(x.v); } }

// ---- witnesses ----
lemma FindOne(k: seq<int>, v: J, key: seq<int>) requires k != key ensures Find([(k, v)], key) == None { assert [(k, v)][1..] == []; }
// Exact half-cent rounding goes up (1.005 to 1.01, -0.005 to 0), and the cushion cap of 100.00 is 16.66, floored to the cent.
lemma WitnessRound()
  ensures R2X(Fin(1.005)) == Fin(1.01) && R2X(Fin(-0.005)) == Fin(0.0) && R2X(Fin(2.344)) == Fin(2.34)
  ensures CapOf(Fin(100.0)) == Fin(16.66) && CapOf(Fin(6.0)) == Fin(1.0)
{
  reveal Ov();
  assert (1.005 * 100.0 + 0.5).Floor == 101; assert (-0.005 * 100.0 + 0.5).Floor == 0; assert (2.344 * 100.0 + 0.5).Floor == 234;
  assert (100.0 / 6.0 * 100.0 + EPS).Floor == 1666; assert (6.0 / 6.0 * 100.0 + EPS).Floor == 100;
}
// Opening 100, deposit 50, disbursement 30: the month ends at 120, and a stated 119 is one line with variance -1; the low point of 120, 90, 95 is month 2.
lemma WitnessStatement()
  ensures Bal(100.0, [50.0], [30.0], 1) == [Fin(100.0), Fin(120.0)]
  ensures Lines([119.0], [Fin(100.0), Fin(120.0)], 1) == [Line(1, 119.0, Fin(120.0), Fin(-1.0))]
  ensures Lines([120.01], [Fin(100.0), Fin(120.0)], 1) == []
  ensures LowIdx([Fin(0.0), Fin(120.0), Fin(90.0), Fin(95.0)], 3) == 2
{
  reveal Ov();
  assert (100.0 * 100.0 + 0.5).Floor == 10000; assert (120.0 * 100.0 + 0.5).Floor == 12000; assert (-1.0 * 100.0 + 0.5).Floor == -100;
  assert ((120.01 - 120.0) * 100.0 + 0.5).Floor == 1;
}
// A text opening balance is refused and named; thirteen months are refused with the count.
lemma WitnessRefusals()
  ensures Compute(Some(JObj([(U("starting_balance"), JStr(U("acct 1")))]))) == RefusedText(U("starting_balance"))
  ensures Compute(Some(JObj([(U("disbursements"), JArr(seq(13, i => JNum(1.0))))]))) == RefusedPeriods(13)
  ensures Compute(Some(JObj([(U("monthly_payments"), JArr([JNum(1.0), JStr(U("x"))]))]))) == RefusedText(U("monthly_payments[1]"))
{
  reveal Compute();
  var a := seq(13, i => JNum(1.0));
  assert FirstText(a) == -1 by { FirstTextIs(a); }
  assert U("disbursements")[0] == 100 && U("monthly_payments")[0] == 109 && U("stated_balances")[0] == 115 && U("starting_balance")[0] == 115 && U("stated_cushion")[0] == 115;
  var ps := [(U("disbursements"), JArr(a))];
  var pd := Some(JObj(ps));
  assert ps[1..] == [];
  assert U("disbursements") != U("monthly_payments") && U("disbursements") != U("stated_balances") && U("disbursements") != U("starting_balance") && U("disbursements") != U("stated_cushion");
  FindOne(U("disbursements"), JArr(a), U("monthly_payments")); FindOne(U("disbursements"), JArr(a), U("stated_balances"));
  FindOne(U("disbursements"), JArr(a), U("starting_balance")); FindOne(U("disbursements"), JArr(a), U("stated_cushion"));
  assert Raw(Field(pd, U("disbursements"))) == a && Raw(Field(pd, U("monthly_payments"))) == [] && Raw(Field(pd, U("stated_balances"))) == [];
  assert !IsText(Field(pd, U("starting_balance"))) && !IsText(Field(pd, U("stated_cushion")));
  var b := [JNum(1.0), JStr(U("x"))];
  assert b[1..] == [JStr(U("x"))];
  assert FirstText(b) == 1;
  assert U("monthly_payments[") + Dec(1) + U("]") == U("monthly_payments[1]");
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.RefusedText? <==> SAnyText(pp)
  ensures o.RefusedText? ==> o.field == SName(pp)
  ensures o.RefusedPeriods? <==> !SAnyText(pp) && SMaxLen(pp) > 12
  ensures o.RefusedPeriods? ==> o.supplied == SMaxLen(pp)
  ensures o.Done? ==> o.periods == SMaxLen(pp) && |o.rb| == o.periods + 1 && o.start == o.rb[0]
  ensures o.Done? ==> o.rb[0] == SR2(Fin(SSafe(SF(pp, U("starting_balance")))))
  ensures o.Done? ==> forall m :: 1 <= m <= o.periods ==> o.rb[m] == SR2(SAdd(SAdd(o.rb[m - 1], Fin(SAt(SVals(pp, U("monthly_payments")), m))), SNeg(Fin(SAt(SVals(pp, U("disbursements")), m)))))
  ensures o.Done? ==> forall i :: 0 <= i < |o.lines| ==> 1 <= o.lines[i].month <= o.periods && o.lines[i].month <= |SVals(pp, U("stated_balances"))| && o.lines[i].stated == SVals(pp, U("stated_balances"))[o.lines[i].month - 1] && o.lines[i].recomputed == o.rb[o.lines[i].month] && o.lines[i].variance == SR2(SAdd(Fin(o.lines[i].stated), SNeg(o.lines[i].recomputed)))
  ensures o.Done? ==> forall i, j :: 0 <= i < j < |o.lines| ==> o.lines[i].month < o.lines[j].month
  ensures o.Done? ==> forall m :: 1 <= m <= |SVals(pp, U("stated_balances"))| && m <= o.periods ==> ((exists i :: 0 <= i < |o.lines| && o.lines[i].month == m) <==> SLt(Fin(1.0 / 100.0), SAbs(SR2(SAdd(Fin(SVals(pp, U("stated_balances"))[m - 1]), SNeg(o.rb[m]))))))
  ensures o.Done? ==> |SVals(pp, U("stated_balances"))| <= o.periods && o.total == SR2(SSum(SVals(pp, U("disbursements"))))
  ensures o.Done? && o.total.Fin? && o.cap.Fin? ==> SIsInt(o.cap.r * 100.0) && o.cap.r * 100.0 <= o.total.r * 100.0 / 6.0 + 1.0 / 1000000000.0 < o.cap.r * 100.0 + 1.0
  ensures o.Done? ==> (o.total.Fin? ==> (o.cap.Fin? <==> SOv(o.total.r * 100.0 / 6.0).Fin?)) && (!o.total.Fin? ==> o.cap == o.total)
  ensures o.Done? ==> (o.withinCap.ABool? <==> SHasCushion(pp)) && (o.cushion.ANum? <==> SHasCushion(pp)) && (!SHasCushion(pp) ==> o.target == o.cap)
  ensures o.Done? && SHasCushion(pp) ==> o.withinCap.b == SLe(SOv(SSafe(SF(pp, U("stated_cushion"))) * 6.0), SAdd(o.total, Fin(1.0 / 1000000000.0))) && o.cushion.n == SR2(Fin(SSafe(SF(pp, U("stated_cushion"))))) && o.target == SR2(SMin(Fin(SSafe(SF(pp, U("stated_cushion")))), o.cap))
  ensures o.Done? && o.periods >= 1 ==> 1 <= o.lowMonth <= o.periods && (forall m :: 1 <= m <= o.periods ==> !SLt(o.rb[m], o.rb[o.lowMonth])) && (forall m :: 1 <= m < o.lowMonth ==> SLt(o.rb[o.lowMonth], o.rb[m])) && o.low == SR2(o.rb[o.lowMonth])
  ensures o.Done? && o.periods == 0 ==> o.lowMonth == 1 && o.low == SR2(o.rb[0])
  ensures o.Done? ==> (o.status == U("deficiency") <==> o.periods >= 1 && SLt(o.low, Fin(-1.0 / 1000000000.0)))
  ensures o.Done? ==> (o.status == U("shortage") <==> o.periods >= 1 && !SLt(o.low, Fin(-1.0 / 1000000000.0)) && SLt(SR2(SAdd(o.low, SNeg(o.target))), Fin(-1.0 / 1000000000.0)))
  ensures o.Done? ==> (o.status == U("surplus") <==> o.periods >= 1 && !SLt(o.low, Fin(-1.0 / 1000000000.0)) && !SLt(SR2(SAdd(o.low, SNeg(o.target))), Fin(-1.0 / 1000000000.0)) && SLt(Fin(1.0 / 1000000000.0), SR2(SAdd(o.low, SNeg(o.target)))))
  ensures o.Done? ==> o.status in [U("deficiency"), U("shortage"), U("surplus"), U("balanced")]
  ensures o.Done? ==> o.shortage == (if o.status == U("deficiency") then SR2(SNeg(o.low)) else if o.status == U("shortage") then SR2(SNeg(SR2(SAdd(o.low, SNeg(o.target))))) else Fin(0.0))
  ensures o.Done? ==> o.surplus == (if o.status == U("surplus") then SR2(SR2(SAdd(o.low, SNeg(o.target)))) else Fin(0.0))
  ensures o.Done? ==> (o.baseSource == U("monthly_escrow_payment") <==> SMepOk(pp)) && (SMepOk(pp) ==> o.base == SR2(SMep(pp)))
  ensures o.Done? && !SMepOk(pp) ==> if |SVals(pp, U("monthly_payments"))| > 0 && SLt(Fin(0.0), SMean(pp)) then o.baseSource == U("mean_of_monthly_payments") && o.base == SMean(pp) else o.baseSource == U("unavailable") && o.base == Fin(0.0)
  ensures o.Done? ==> o.courses == (if o.status != U("shortage") then [] else if o.baseSource == U("unavailable") || SLe(SAdd(o.base, Fin(-1.0 / 1000000000.0)), o.shortage) then [U("do_nothing"), U("repay_equal_monthly_12_plus_months")] else [U("do_nothing"), U("repay_within_30_days"), U("repay_equal_monthly_12_plus_months")])
  ensures o.Done? ==> o.atOrAbove == (if o.status != U("shortage") || o.baseSource == U("unavailable") then NoBool else ABool(SLe(SAdd(o.base, Fin(-1.0 / 1000000000.0)), o.shortage)))
  ensures o.Done? ==> o.coursePermitted == (if o.status == U("shortage") && SF(pp, U("servicer_chosen_course")).Some? && SF(pp, U("servicer_chosen_course")).v.JStr? && SF(pp, U("servicer_chosen_course")).v.s in [U("do_nothing"), U("repay_within_30_days"), U("repay_equal_monthly_12_plus_months")] then ABool(SF(pp, U("servicer_chosen_course")).v.s in o.courses) else NoBool)
  ensures o.Done? ==> o.refundUnverified == (o.status == U("surplus") && SLe(Fin(50.0 - 1.0 / 1000000000.0), o.surplus) && !(SF(pp, U("borrower_current")).Some? && SF(pp, U("borrower_current")).v.JBool?))
  ensures o.Done? ==> o.refundRequired == (o.status == U("surplus") && SLe(Fin(50.0 - 1.0 / 1000000000.0), o.surplus) && SF(pp, U("borrower_current")) == Some(JBool(true)))
  ensures o.Done? ==> o.manual == (|o.lines| > 0 || o.refundUnverified) && o.refusalFree == !o.refundUnverified
{
  GA(pp);
  GB(pp);
  GC(pp);
  GD(pp);
  GD2(pp);
  GE(pp);
  GF(pp);
  GG(pp);
  o := Compute(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert o.RefusedText? <==> SAnyText(pp);
  assert o.RefusedText? ==> o.field == SName(pp);
  assert o.RefusedPeriods? <==> !SAnyText(pp) && SMaxLen(pp) > 12;
  assert o.RefusedPeriods? ==> o.supplied == SMaxLen(pp);
  assert o.Done? ==> o.periods == SMaxLen(pp) && |o.rb| == o.periods + 1 && o.start == o.rb[0];
  assert o.Done? ==> o.rb[0] == SR2(Fin(SSafe(SF(pp, U("starting_balance")))));
  assert o.Done? ==> forall m :: 1 <= m <= o.periods ==> o.rb[m] == SR2(SAdd(SAdd(o.rb[m - 1], Fin(SAt(SVals(pp, U("monthly_payments")), m))), SNeg(Fin(SAt(SVals(pp, U("disbursements")), m)))));
  assert o.Done? ==> forall i :: 0 <= i < |o.lines| ==> 1 <= o.lines[i].month <= o.periods && o.lines[i].month <= |SVals(pp, U("stated_balances"))| && o.lines[i].stated == SVals(pp, U("stated_balances"))[o.lines[i].month - 1] && o.lines[i].recomputed == o.rb[o.lines[i].month] && o.lines[i].variance == SR2(SAdd(Fin(o.lines[i].stated), SNeg(o.lines[i].recomputed)));
  assert o.Done? ==> forall i, j :: 0 <= i < j < |o.lines| ==> o.lines[i].month < o.lines[j].month;
  assert o.Done? ==> forall m :: 1 <= m <= |SVals(pp, U("stated_balances"))| && m <= o.periods ==> ((exists i :: 0 <= i < |o.lines| && o.lines[i].month == m) <==> SLt(Fin(1.0 / 100.0), SAbs(SR2(SAdd(Fin(SVals(pp, U("stated_balances"))[m - 1]), SNeg(o.rb[m]))))));
  assert o.Done? ==> |SVals(pp, U("stated_balances"))| <= o.periods && o.total == SR2(SSum(SVals(pp, U("disbursements"))));
  assert o.Done? && o.total.Fin? && o.cap.Fin? ==> SIsInt(o.cap.r * 100.0) && o.cap.r * 100.0 <= o.total.r * 100.0 / 6.0 + 1.0 / 1000000000.0 < o.cap.r * 100.0 + 1.0;
  assert o.Done? ==> (o.total.Fin? ==> (o.cap.Fin? <==> SOv(o.total.r * 100.0 / 6.0).Fin?)) && (!o.total.Fin? ==> o.cap == o.total);
  assert o.Done? ==> (o.withinCap.ABool? <==> SHasCushion(pp)) && (o.cushion.ANum? <==> SHasCushion(pp)) && (!SHasCushion(pp) ==> o.target == o.cap);
  assert o.Done? && SHasCushion(pp) ==> o.withinCap.b == SLe(SOv(SSafe(SF(pp, U("stated_cushion"))) * 6.0), SAdd(o.total, Fin(1.0 / 1000000000.0))) && o.cushion.n == SR2(Fin(SSafe(SF(pp, U("stated_cushion"))))) && o.target == SR2(SMin(Fin(SSafe(SF(pp, U("stated_cushion")))), o.cap));
  assert o.Done? && o.periods >= 1 ==> 1 <= o.lowMonth <= o.periods && (forall m :: 1 <= m <= o.periods ==> !SLt(o.rb[m], o.rb[o.lowMonth])) && (forall m :: 1 <= m < o.lowMonth ==> SLt(o.rb[o.lowMonth], o.rb[m])) && o.low == SR2(o.rb[o.lowMonth]);
  assert o.Done? && o.periods == 0 ==> o.lowMonth == 1 && o.low == SR2(o.rb[0]);
  assert o.Done? ==> (o.status == U("deficiency") <==> o.periods >= 1 && SLt(o.low, Fin(-1.0 / 1000000000.0)));
  assert o.Done? ==> (o.status == U("shortage") <==> o.periods >= 1 && !SLt(o.low, Fin(-1.0 / 1000000000.0)) && SLt(SR2(SAdd(o.low, SNeg(o.target))), Fin(-1.0 / 1000000000.0)));
  assert o.Done? ==> (o.status == U("surplus") <==> o.periods >= 1 && !SLt(o.low, Fin(-1.0 / 1000000000.0)) && !SLt(SR2(SAdd(o.low, SNeg(o.target))), Fin(-1.0 / 1000000000.0)) && SLt(Fin(1.0 / 1000000000.0), SR2(SAdd(o.low, SNeg(o.target)))));
  assert o.Done? ==> o.status in [U("deficiency"), U("shortage"), U("surplus"), U("balanced")];
  assert o.Done? ==> o.shortage == (if o.status == U("deficiency") then SR2(SNeg(o.low)) else if o.status == U("shortage") then SR2(SNeg(SR2(SAdd(o.low, SNeg(o.target))))) else Fin(0.0));
  assert o.Done? ==> o.surplus == (if o.status == U("surplus") then SR2(SR2(SAdd(o.low, SNeg(o.target)))) else Fin(0.0));
  assert o.Done? ==> (o.baseSource == U("monthly_escrow_payment") <==> SMepOk(pp)) && (SMepOk(pp) ==> o.base == SR2(SMep(pp)));
  assert o.Done? && !SMepOk(pp) ==> if |SVals(pp, U("monthly_payments"))| > 0 && SLt(Fin(0.0), SMean(pp)) then o.baseSource == U("mean_of_monthly_payments") && o.base == SMean(pp) else o.baseSource == U("unavailable") && o.base == Fin(0.0);
  assert o.Done? ==> o.courses == (if o.status != U("shortage") then [] else if o.baseSource == U("unavailable") || SLe(SAdd(o.base, Fin(-1.0 / 1000000000.0)), o.shortage) then [U("do_nothing"), U("repay_equal_monthly_12_plus_months")] else [U("do_nothing"), U("repay_within_30_days"), U("repay_equal_monthly_12_plus_months")]);
  assert o.Done? ==> o.atOrAbove == (if o.status != U("shortage") || o.baseSource == U("unavailable") then NoBool else ABool(SLe(SAdd(o.base, Fin(-1.0 / 1000000000.0)), o.shortage)));
  assert o.Done? ==> o.coursePermitted == (if o.status == U("shortage") && SF(pp, U("servicer_chosen_course")).Some? && SF(pp, U("servicer_chosen_course")).v.JStr? && SF(pp, U("servicer_chosen_course")).v.s in [U("do_nothing"), U("repay_within_30_days"), U("repay_equal_monthly_12_plus_months")] then ABool(SF(pp, U("servicer_chosen_course")).v.s in o.courses) else NoBool);
  assert o.Done? ==> o.refundUnverified == (o.status == U("surplus") && SLe(Fin(50.0 - 1.0 / 1000000000.0), o.surplus) && !(SF(pp, U("borrower_current")).Some? && SF(pp, U("borrower_current")).v.JBool?));
  assert o.Done? ==> o.refundRequired == (o.status == U("surplus") && SLe(Fin(50.0 - 1.0 / 1000000000.0), o.surplus) && SF(pp, U("borrower_current")) == Some(JBool(true)));
  assert o.Done? ==> o.manual == (|o.lines| > 0 || o.refundUnverified) && o.refusalFree == !o.refundUnverified;
}
