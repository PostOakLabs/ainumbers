// Dafny model of compute() for art-338-compute-federal-withholding.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// Numbers are exact reals: each input number is a double and the driver passes its exact value. The kernel's arithmetic is
// in doubles; the model does the same steps in exact arithmetic, with a result too large for a double becoming an infinity
// and the infinities and NaN following JavaScript's rules (see the notes on rounding).

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype MInt = NoInt | AnInt(n: int)
datatype Row = Row(at: int, lt: MInt, base: real, rate: real)
datatype Out =
  | Throws
  | Err(years: seq<seq<int>>, error: seq<int>, note: seq<int>)
  | Ok(year: seq<int>, fed: Num, pf: J, periods: int, status: seq<int>, adj: Num, at: int, rate: real, tentA: Num, tentP: Num,
       credit: Num, s4c: real, years: seq<seq<int>>, basis: seq<int>, note: seq<int>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is in the BMP).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

function Lookup(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else Lookup(ps[1..], key)
}
// pp = pp || {}; pp.x on anything that is not an object is undefined.
function Field(pp: Opt, key: seq<int>): Opt { if pp.Some? && pp.v.JObj? then Lookup(pp.v.o, key) else None }

// Number() of a value: Number(undefined) is NaN. A value read from text is the double JavaScript reads: at or beyond
// 2^1024 - 2^970 in size it is an infinity, and below 2^-1022 in size it is on the grid of multiples of 2^-1074 (nearest,
// even on a tie), so that 2^-1075 and less in size read as 0. Above 2^-1022 the double is within 2^-53 of the exact value.
const BIG: real := 179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792.0
const GRID: real := 202402253307310618352495346718917307049556649764142118356901358027430339567995346891960383701437124495187077864316811911389808737385793476867013399940738509921517424276566361364466907742093216341239767678472745068562007483424692698618103355649159556340810056512358769552333414615230502532186327508646006263307707741093494784.0
const SMALL: real := 1.0 / 44942328371557897693232629769725618340449424473557664318357520289433168951375240783177119330601884005280028469967848339414697442203604155623211857659868531094441973356216371319075554900311523529863270738021251442209537670585615720368478277635206809290837627671146574559986811484619929076208839082406056034304.0
function Round(y: real): int { (y + 0.5).Floor }
function OnGrid(r: real): real {
  var y := r * GRID;
  var n := Round(y);
  (if n as real - y == 0.5 && n % 2 != 0 then n - 1 else n) as real / GRID
}
function Clamp(n: Num): Num {
  match n
  case Fin(r) => if r >= BIG then PInf else if r <= -BIG then NInf else if -SMALL < r < SMALL then Fin(OnGrid(r)) else n
  case other => other
}
function NumberOf(x: Opt): Num { if x.None? then NaN else Clamp(ToNumber(x.v)) }
// Math.max(0, safeNum(v, 0)).
function Pos(x: Opt): real { var n := NumberOf(x); if n.Fin? && n.r > 0.0 then n.r else 0.0 }

// ---- Double arithmetic in exact terms: a finite result at or beyond 2^1024 - 2^970 in size is an infinity. ----
function Ov(x: real): Num { if x >= BIG then PInf else if x <= -BIG then NInf else Fin(x) }
function XAdd(a: Num, b: Num): Num {
  if a.NaN? || b.NaN? || (a.PInf? && b.NInf?) || (a.NInf? && b.PInf?) then NaN
  else if a.PInf? || b.PInf? then PInf else if a.NInf? || b.NInf? then NInf else Ov(a.r + b.r)
}
function XNeg(a: Num): Num { match a case Fin(x) => Fin(-x) case PInf => NInf case NInf => PInf case NaN => NaN }
function XSub(a: Num, b: Num): Num { XAdd(a, XNeg(b)) }
function XMul(a: Num, c: real): Num {
  match a case Fin(x) => Ov(x * c) case NaN => NaN case _ => if c == 0.0 then NaN else if c > 0.0 then a else XNeg(a)
}
function XDiv(a: Num, p: int): Num requires p > 0 { match a case Fin(x) => Fin(x / p as real) case _ => a }
// r2(v): Math.round(v * 100) / 100 for a finite v (an infinity when v * 100 is too large), else 0.
opaque function R2(a: Num): Num {
  match a
  case Fin(x) => var y := x * 100.0; if y >= BIG then PInf else if y <= -BIG then NInf else Fin(Round(y) as real / 100.0)
  case _ => Fin(0.0)
}
// Math.max(0, v).
function XMax0(a: Num): Num { match a case Fin(x) => Fin(if x > 0.0 then x else 0.0) case NInf => Fin(0.0) case _ => a }

const T2025_S: seq<Row> := [Row(0, AnInt(6400), 0.00, 0.00), Row(6400, AnInt(18325), 0.00, 0.10), Row(18325, AnInt(54875), 1192.50, 0.12), Row(54875, AnInt(109750), 5578.50, 0.22), Row(109750, AnInt(203700), 17651.00, 0.24), Row(203700, AnInt(256925), 40199.00, 0.32), Row(256925, AnInt(632750), 57231.00, 0.35), Row(632750, NoInt, 188769.75, 0.37)]
const T2025_M: seq<Row> := [Row(0, AnInt(17100), 0.00, 0.00), Row(17100, AnInt(40950), 0.00, 0.10), Row(40950, AnInt(114050), 2385.00, 0.12), Row(114050, AnInt(223800), 11157.00, 0.22), Row(223800, AnInt(411700), 35302.00, 0.24), Row(411700, AnInt(518150), 80398.00, 0.32), Row(518150, AnInt(768700), 114462.00, 0.35), Row(768700, NoInt, 202154.50, 0.37)]
const T2025_H: seq<Row> := [Row(0, AnInt(13900), 0.00, 0.00), Row(13900, AnInt(30900), 0.00, 0.10), Row(30900, AnInt(78750), 1700.00, 0.12), Row(78750, AnInt(117250), 7442.00, 0.22), Row(117250, AnInt(211200), 15912.00, 0.24), Row(211200, AnInt(264400), 38460.00, 0.32), Row(264400, AnInt(640250), 55484.00, 0.35), Row(640250, NoInt, 187031.50, 0.37)]
const T2026_S: seq<Row> := [Row(0, AnInt(7500), 0.00, 0.00), Row(7500, AnInt(19900), 0.00, 0.10), Row(19900, AnInt(57900), 1240.00, 0.12), Row(57900, AnInt(113200), 5800.00, 0.22), Row(113200, AnInt(209275), 17966.00, 0.24), Row(209275, AnInt(263725), 41024.00, 0.32), Row(263725, AnInt(648100), 58448.00, 0.35), Row(648100, NoInt, 192979.25, 0.37)]
const T2026_M: seq<Row> := [Row(0, AnInt(19300), 0.00, 0.00), Row(19300, AnInt(44100), 0.00, 0.10), Row(44100, AnInt(120100), 2480.00, 0.12), Row(120100, AnInt(230700), 11600.00, 0.22), Row(230700, AnInt(422850), 35932.00, 0.24), Row(422850, AnInt(531750), 82048.00, 0.32), Row(531750, AnInt(788000), 116896.00, 0.35), Row(788000, NoInt, 206583.50, 0.37)]
const T2026_H: seq<Row> := [Row(0, AnInt(15550), 0.00, 0.00), Row(15550, AnInt(33250), 0.00, 0.10), Row(33250, AnInt(83000), 1770.00, 0.12), Row(83000, AnInt(121250), 7740.00, 0.22), Row(121250, AnInt(217300), 16155.00, 0.24), Row(217300, AnInt(271750), 39207.00, 0.32), Row(271750, AnInt(656150), 56631.00, 0.35), Row(656150, NoInt, 191171.00, 0.37)]
function Table(year: seq<int>, status: seq<int>): (r: seq<Row>) ensures |r| == 8 {
  if year == U("2025") then (if status == U("married_filing_jointly") then T2025_M else if status == U("head_of_household") then T2025_H else T2025_S)
  else (if status == U("married_filing_jointly") then T2026_M else if status == U("head_of_household") then T2026_H else T2026_S)
}
predicate InRow(r: Row, a: Num) { (a.Fin? && a.r >= r.at as real && (r.lt.NoInt? || a.r < r.lt.n as real)) || (a.PInf? && r.lt.NoInt?) }
// bracketFor: the first row that holds the amount, else the last row.
function PickRow(rows: seq<Row>, a: Num): Row requires |rows| > 0 decreases |rows| {
  if |rows| == 1 || InRow(rows[0], a) then rows[0] else PickRow(rows[1..], a)
}

const YEARS: seq<seq<int>> := [U("2025"), U("2026")]
const PROTO: seq<seq<int>> := [U("constructor"), U("__defineGetter__"), U("__defineSetter__"), U("hasOwnProperty"), U("__lookupGetter__"), U("__lookupSetter__"), U("isPrototypeOf"), U("propertyIsEnumerable"), U("toString"), U("valueOf"), U("__proto__"), U("toLocaleString")]
const B25: seq<int> := U("IRS Publication 15-T (2025), Section 4, Percentage Method Tables for Automated Payroll Systems; Worksheet 1A.")
const B26: seq<int> := U("IRS Publication 15-T (2026), Section 1, Percentage Method Tables for Automated Payroll Systems and Withholding on Periodic Payments of Pensions and Annuities; Worksheet 1A.")
const NOTE_ERR: seq<int> := U("tax_year is a required input and must be one of the supported editions. No withholding was computed; this kernel does not fall back to a default edition.")
const NOTE_OK: seq<int> := U("STANDARD Withholding Rate Schedules only (Form W-4 Step 2 multiple-jobs checkbox not supported). Federal withholding only; not tax advice; state and local withholding out of scope.")
const ERROR: seq<int> := U("unsupported_or_missing_tax_year")
const STATUSES: seq<seq<int>> := [U("single_or_mfs"), U("married_filing_jointly"), U("head_of_household")]

// The property name String(v) gives when it can be a pay frequency: a text, or a one-element array of such a value.
function KeyName(v: J): seq<int> decreases v {
  match v
  case JStr(s) => s
  case JArr(a) => if |a| == 1 then (assert a[0] in a; KeyName(a[0])) else []
  case _ => []
}
function PeriodsOf(k: seq<int>): int {
  if k == U("daily") then 260 else if k == U("weekly") then 52 else if k == U("biweekly") then 26 else if k == U("semimonthly") then 24 else if k == U("monthly") then 12 else if k == U("quarterly") then 4 else if k == U("semiannually") then 2 else 0
}
predicate IsFreq(x: Opt) { x.Some? && PeriodsOf(KeyName(x.v)) > 0 }

predicate IsProto(y: Opt) { y.Some? && y.v.JStr? && y.v.s in PROTO }
predicate IsYear(y: Opt) { y.Some? && y.v.JStr? && y.v.s in YEARS }
function Freq(f: Opt): J { if IsFreq(f) then f.v else JStr(U("biweekly")) }
function Periods(f: Opt): int { if IsFreq(f) then PeriodsOf(KeyName(f.v)) else 26 }
lemma PeriodsPos(f: Opt) ensures Periods(f) > 0 { }
function Status(st: Opt): seq<int> { if st.Some? && st.v.JStr? && st.v.s in STATUSES then st.v.s else U("single_or_mfs") }
function Backout(status: seq<int>): real { if status == U("married_filing_jointly") then 12900.0 else 8600.0 }
// Worksheet 1A, step 1: the adjusted annual wage amount.
function Adj(g: real, p: int, a4: real, b4: real, status: seq<int>): Num {
  var l1c := R2(XMul(Fin(g), p as real));
  var l1e := R2(XAdd(l1c, Fin(a4)));
  var l1h := R2(XAdd(Fin(b4), Fin(Backout(status))));
  XMax0(R2(XSub(l1e, l1h)))
}
// Worksheet 1A, step 2: the tentative annual withholding in the row.
function TentA(row: Row, adj: Num): Num { R2(XAdd(Fin(row.base), XMul(R2(XSub(adj, Fin(row.at as real))), row.rate))) }
// Worksheet 1A, steps 3 and 4.
function Fed(tP: Num, credit: Num, s4: real): Num { R2(XAdd(XMax0(R2(XSub(tP, credit))), Fin(s4))) }

opaque function OkOut(year: seq<int>, g: real, f: Opt, st: Opt, c3: real, a4: real, b4: real, s4: real): Out {
  var p := Periods(f);
  PeriodsPos(f);
  var status := Status(st);
  var adj := Adj(g, p, a4, b4, status);
  var rows := Table(year, status);
  var row := PickRow(rows, adj);
  var tA := TentA(row, adj);
  var tP := R2(XDiv(tA, p));
  var credit := R2(XDiv(Fin(c3), p));
  Ok(year, Fed(tP, credit, s4), Freq(f), p, status, adj, row.at, row.rate, tA, tP, credit, s4, YEARS, if year == U("2025") then B25 else B26, NOTE_OK)
}

opaque function Compute(pp: Opt): Out {
  var y := Field(pp, U("tax_year"));
  if IsProto(y) then Throws
  else if !IsYear(y) then Err(YEARS, ERROR, NOTE_ERR)
  else OkOut(y.v.s, Pos(Field(pp, U("gross_wages_per_period"))), Field(pp, U("pay_frequency")), Field(pp, U("filing_status")),
             Pos(Field(pp, U("step3_dependents_credit_annual"))), Pos(Field(pp, U("step4a_other_income_annual"))),
             Pos(Field(pp, U("step4b_deductions_annual"))), Pos(Field(pp, U("step4c_extra_withholding_per_period"))))
}

// ---- Bridges between the model and the specification ----
lemma FindEq(ps: seq<(seq<int>, J)>, key: seq<int>) ensures SFind(ps, key) == Lookup(ps, key) decreases |ps| { reveal SFind(); if |ps| > 0 { FindEq(ps[1..], key); } }
lemma FieldEq(pp: Opt, key: seq<int>) ensures SF(pp, key) == Field(pp, key) { reveal SF(); if pp.Some? && pp.v.JObj? { FindEq(pp.v.o, key); } }
lemma GridEq(r: real) ensures SGrid(r) == OnGrid(r) {
  reveal SGrid();
  var y := r * GRID;
  var k := y.Floor;
  var n := Round(y);
  if y - k as real < 0.5 { assert n == k; } else if y - k as real > 0.5 { assert n == k + 1; } else { assert n == k + 1; assert n as real - y == 0.5; }
}
lemma NumEq(x: Opt) ensures SNumber(x) == NumberOf(x) {
  reveal SNumber();
  if x.Some? { var n := ToNumber(x.v); if n.Fin? { GridEq(n.r); } }
}
lemma PosEq(pp: Opt, k: seq<int>) ensures SPos(pp, k) == Pos(Field(pp, k)) { reveal SPos(); FieldEq(pp, k); NumEq(Field(pp, k)); }
lemma OpsEq()
  ensures forall a {:trigger SR2(a)} :: SR2(a) == R2(a)
  ensures forall a, b {:trigger SAddX(a, b)} :: SAddX(a, b) == XAdd(a, b)
  ensures forall a, b {:trigger SSubX(a, b)} :: SSubX(a, b) == XSub(a, b)
  ensures forall a, c {:trigger SMulX(a, c)} :: SMulX(a, c) == XMul(a, c)
  ensures forall a, p {:trigger SDivX(a, p)} :: p > 0 ==> SDivX(a, p) == XDiv(a, p)
  ensures forall a {:trigger SMax0X(a)} :: SMax0X(a) == XMax0(a)
{
  reveal SR2(), SAddX(), SSubX(), SMulX(), SDivX(), SMax0X(), SOvX(), R2();
  forall a ensures SR2(a) == R2(a) { if a.Fin? { var y := a.r * 100.0; assert SAbs(y) >= SBIG <==> y >= BIG || y <= -BIG; } }
  forall a, b ensures SAddX(a, b) == XAdd(a, b) { if a.Fin? && b.Fin? { assert SAbs(a.r + b.r) >= SBIG <==> a.r + b.r >= BIG || a.r + b.r <= -BIG; } }
  forall a, b ensures SSubX(a, b) == XSub(a, b) { if a.Fin? && b.Fin? { assert SAbs(a.r - b.r) >= SBIG <==> a.r - b.r >= BIG || a.r - b.r <= -BIG; } }
  forall a, c ensures SMulX(a, c) == XMul(a, c) { if a.Fin? { assert SAbs(a.r * c) >= SBIG <==> a.r * c >= BIG || a.r * c <= -BIG; } }
  forall a, p | p > 0 ensures SDivX(a, p) == XDiv(a, p) { }
  forall a ensures SMax0X(a) == XMax0(a) { }
}
predicate WF(R: seq<Row>) {
  |R| >= 1 && R[|R| - 1].lt == NoInt && forall j :: 0 <= j < |R| - 1 ==> R[j].lt == AnInt(R[j + 1].at) && R[j].at < R[j + 1].at
}
lemma PickIdx(R: seq<Row>, a: Num) returns (j: int) requires WF(R) && ((a.Fin? && a.r >= R[0].at as real) || a.PInf?)
  ensures 0 <= j < |R| && PickRow(R, a) == R[j] && SInside(a, R, j) decreases |R|
{
  reveal SInside();
  if |R| > 1 { assert R[0].lt == AnInt(R[1].at) && R[0].at < R[1].at; }
  if |R| == 1 || InRow(R[0], a) { j := 0; }
  else {
    assert R[0].lt == AnInt(R[1].at);
    assert WF(R[1..]) by { forall i | 0 <= i < |R[1..]| - 1 ensures R[1..][i].lt == AnInt(R[1..][i + 1].at) && R[1..][i].at < R[1..][i + 1].at { assert R[1..][i] == R[i + 1]; assert R[1..][i + 1] == R[i + 2]; } }
    var j2 := PickIdx(R[1..], a);
    j := j2 + 1;
    assert R[1..][j2] == R[j];
    if j2 + 1 < |R[1..]| { assert R[1..][j2 + 1] == R[j + 1]; }
    assert SInside(a, R[1..], j2);
    assert j2 == |R[1..]| - 1 <==> j == |R| - 1;
  }
}
lemma TablesWF(year: seq<int>, status: seq<int>) ensures WF(Table(year, status)) && Table(year, status)[0].at == 0 && |Table(year, status)| == 8 && SRows(year, status) == Table(year, status) {
  reveal SRows();
  assert WF(T2025_S) && WF(T2025_M) && WF(T2025_H) && WF(T2026_S) && WF(T2026_M) && WF(T2026_H);
}
lemma AdjShape(x: Num) ensures var a := XMax0(R2(x)); (a.Fin? && a.r >= 0.0) || a.PInf? { reveal R2(); }
lemma KeyEq(v: J) ensures SPFName(v) == (PeriodsOf(KeyName(v)) > 0) && (SPFName(v) ==> SPer(v) == PeriodsOf(KeyName(v))) decreases v {
  reveal SPFName(), SPer();
  if v.JArr? && |v.a| == 1 { assert v.a[0] in v.a; KeyEq(v.a[0]); }
}
lemma Cents(a: Num) ensures var r := R2(a); r.Fin? ==> SIsInt(r.r * 100.0) {
  reveal SIsInt(), R2();
  if a.Fin? && R2(a).Fin? { var n := Round(a.r * 100.0); assert R2(a).r * 100.0 == n as real; }
}
lemma Max0Cents(a: Num) ensures var r := XMax0(R2(a)); r.Fin? ==> SIsInt(r.r * 100.0) { reveal SIsInt(); Cents(a); }

lemma Facts(pp: Opt)
  ensures var o := Compute(pp); var y := Field(pp, U("tax_year")); (o.Throws? <==> IsProto(y)) && (o.Ok? <==> IsYear(y)) && (o.Err? ==> o == Err(YEARS, ERROR, NOTE_ERR))
  ensures var o := Compute(pp); o.Ok? ==> o == OkOut(Field(pp, U("tax_year")).v.s, Pos(Field(pp, U("gross_wages_per_period"))), Field(pp, U("pay_frequency")), Field(pp, U("filing_status")), Pos(Field(pp, U("step3_dependents_credit_annual"))), Pos(Field(pp, U("step4a_other_income_annual"))), Pos(Field(pp, U("step4b_deductions_annual"))), Pos(Field(pp, U("step4c_extra_withholding_per_period"))))
{
  reveal Compute();
  var y := Field(pp, U("tax_year"));
  if IsYear(y) { assert !IsProto(y) by { assert y.v.s == U("2025") || y.v.s == U("2026"); assert |U("2025")| == 4; assert forall q :: q in PROTO ==> |q| != 4; } }
  if IsYear(y) { OkFacts(y.v.s, Pos(Field(pp, U("gross_wages_per_period"))), Field(pp, U("pay_frequency")), Field(pp, U("filing_status")), Pos(Field(pp, U("step3_dependents_credit_annual"))), Pos(Field(pp, U("step4a_other_income_annual"))), Pos(Field(pp, U("step4b_deductions_annual"))), Pos(Field(pp, U("step4c_extra_withholding_per_period")))); }
}
lemma OkFacts(year: seq<int>, g: real, f: Opt, st: Opt, c3: real, a4: real, b4: real, s4: real)
  ensures var o := OkOut(year, g, f, st, c3, a4, b4, s4); o.Ok? && o.year == year && o.pf == Freq(f) && o.periods == Periods(f) && o.periods > 0 && o.status == Status(st) && o.s4c == s4
  ensures var o := OkOut(year, g, f, st, c3, a4, b4, s4); o.years == YEARS && o.basis == (if year == U("2025") then B25 else B26) && o.note == NOTE_OK
  ensures var o := OkOut(year, g, f, st, c3, a4, b4, s4); o.adj == Adj(g, o.periods, a4, b4, o.status)
  ensures var o := OkOut(year, g, f, st, c3, a4, b4, s4); var row := PickRow(Table(year, o.status), o.adj); o.at == row.at && o.rate == row.rate && o.tentA == TentA(row, o.adj)
  ensures var o := OkOut(year, g, f, st, c3, a4, b4, s4); o.tentP == R2(XDiv(o.tentA, o.periods)) && o.credit == R2(XDiv(Fin(c3), o.periods)) && o.fed == Fed(o.tentP, o.credit, s4)
{
  reveal OkOut();
  PeriodsPos(f);
}
lemma OkP0(pp: Opt) requires IsYear(Field(pp, U("tax_year"))) && Compute(pp).Ok?
  ensures var o := Compute(pp); var f := Field(pp, U("pay_frequency")); o.pf == Freq(f) && o.periods == Periods(f) && o.periods > 0 && o.status == Status(Field(pp, U("filing_status"))) && o.year == Field(pp, U("tax_year")).v.s
{
  Facts(pp);
  OkFacts(Field(pp, U("tax_year")).v.s, Pos(Field(pp, U("gross_wages_per_period"))), Field(pp, U("pay_frequency")), Field(pp, U("filing_status")), Pos(Field(pp, U("step3_dependents_credit_annual"))), Pos(Field(pp, U("step4a_other_income_annual"))), Pos(Field(pp, U("step4b_deductions_annual"))), Pos(Field(pp, U("step4c_extra_withholding_per_period"))));
}
lemma OkP1(pp: Opt) requires IsYear(Field(pp, U("tax_year"))) && Compute(pp).Ok?
  ensures var o := Compute(pp); o.s4c == Pos(Field(pp, U("step4c_extra_withholding_per_period"))) && o.years == YEARS && o.basis == (if o.year == U("2025") then B25 else B26) && o.note == NOTE_OK
{
  Facts(pp);
  OkFacts(Field(pp, U("tax_year")).v.s, Pos(Field(pp, U("gross_wages_per_period"))), Field(pp, U("pay_frequency")), Field(pp, U("filing_status")), Pos(Field(pp, U("step3_dependents_credit_annual"))), Pos(Field(pp, U("step4a_other_income_annual"))), Pos(Field(pp, U("step4b_deductions_annual"))), Pos(Field(pp, U("step4c_extra_withholding_per_period"))));
}
lemma OkP2(pp: Opt) requires IsYear(Field(pp, U("tax_year"))) && Compute(pp).Ok?
  ensures var o := Compute(pp); o.adj == XMax0(R2(XSub(R2(XAdd(R2(XMul(Fin(Pos(Field(pp, U("gross_wages_per_period")))), o.periods as real)), Fin(Pos(Field(pp, U("step4a_other_income_annual")))))), R2(XAdd(Fin(Pos(Field(pp, U("step4b_deductions_annual")))), Fin(if o.status == U("married_filing_jointly") then 12900.0 else 8600.0))))))
{
  Facts(pp);
  OkFacts(Field(pp, U("tax_year")).v.s, Pos(Field(pp, U("gross_wages_per_period"))), Field(pp, U("pay_frequency")), Field(pp, U("filing_status")), Pos(Field(pp, U("step3_dependents_credit_annual"))), Pos(Field(pp, U("step4a_other_income_annual"))), Pos(Field(pp, U("step4b_deductions_annual"))), Pos(Field(pp, U("step4c_extra_withholding_per_period"))));
}
lemma OkP3(pp: Opt) requires IsYear(Field(pp, U("tax_year"))) && Compute(pp).Ok?
  ensures var o := Compute(pp); var row := PickRow(Table(o.year, o.status), o.adj); o.at == row.at && o.rate == row.rate && o.tentA == R2(XAdd(Fin(row.base), XMul(R2(XSub(o.adj, Fin(row.at as real))), row.rate)))
{
  Facts(pp);
  OkFacts(Field(pp, U("tax_year")).v.s, Pos(Field(pp, U("gross_wages_per_period"))), Field(pp, U("pay_frequency")), Field(pp, U("filing_status")), Pos(Field(pp, U("step3_dependents_credit_annual"))), Pos(Field(pp, U("step4a_other_income_annual"))), Pos(Field(pp, U("step4b_deductions_annual"))), Pos(Field(pp, U("step4c_extra_withholding_per_period"))));
}
lemma OkP4(pp: Opt) requires IsYear(Field(pp, U("tax_year"))) && Compute(pp).Ok?
  ensures var o := Compute(pp); o.periods > 0 && o.tentP == R2(XDiv(o.tentA, o.periods)) && o.credit == R2(XDiv(Fin(Pos(Field(pp, U("step3_dependents_credit_annual")))), o.periods)) && o.fed == R2(XAdd(XMax0(R2(XSub(o.tentP, o.credit))), Fin(o.s4c)))
{
  Facts(pp);
  OkFacts(Field(pp, U("tax_year")).v.s, Pos(Field(pp, U("gross_wages_per_period"))), Field(pp, U("pay_frequency")), Field(pp, U("filing_status")), Pos(Field(pp, U("step3_dependents_credit_annual"))), Pos(Field(pp, U("step4a_other_income_annual"))), Pos(Field(pp, U("step4b_deductions_annual"))), Pos(Field(pp, U("step4c_extra_withholding_per_period"))));
}
lemma AdjShapeGen(g: real, p: int, a4: real, b4: real, status: seq<int>) ensures var a := Adj(g, p, a4, b4, status); (a.Fin? && a.r >= 0.0) || a.PInf? { reveal R2(); }
lemma BracketSpec(year: seq<int>, status: seq<int>, adj: Num) requires (adj.Fin? && adj.r >= 0.0) || adj.PInf?
  ensures var row := PickRow(Table(year, status), adj); var R := SRows(year, status); exists j :: 0 <= j < |R| && R[j].at == row.at && R[j].rate == row.rate && SInside(adj, R, j) && TentA(row, adj) == SR2(SAddX(Fin(R[j].base), SMulX(SR2(SSubX(adj, Fin(row.at as real))), row.rate)))
{
  TablesWF(year, status);
  OpsEq();
  var j := PickIdx(Table(year, status), adj);
  var R := SRows(year, status);
  var row := PickRow(Table(year, status), adj);
  assert R[j] == row;
  assert 0 <= j < |R| && R[j].at == row.at && R[j].rate == row.rate && SInside(adj, R, j) && TentA(row, adj) == SR2(SAddX(Fin(R[j].base), SMulX(SR2(SSubX(adj, Fin(row.at as real))), row.rate)));
}
lemma PosNonneg(x: Opt) ensures Pos(x) >= 0.0 { }
lemma Fact0(pp: Opt)
  ensures var o := Compute(pp); o.Throws? <==> SF(pp, U("tax_year")).Some? && SF(pp, U("tax_year")).v.JStr? && SF(pp, U("tax_year")).v.s in SPROTO()
{ Facts(pp); FieldEq(pp, U("tax_year")); reveal SPROTO(); }
lemma Fact1(pp: Opt)
  ensures var o := Compute(pp); o.Ok? <==> SF(pp, U("tax_year")) in [Some(JStr(U("2025"))), Some(JStr(U("2026")))]
{ Facts(pp); FieldEq(pp, U("tax_year")); }
lemma Fact2(pp: Opt)
  ensures var o := Compute(pp); o.Err? ==> o.years == [U("2025"), U("2026")] && o.error == U("unsupported_or_missing_tax_year") && o.note == SNOTE_ERR()
{ Facts(pp); reveal SNOTE_ERR(); }
lemma Fact3(pp: Opt)
  ensures var o := Compute(pp); o.Ok? ==> Some(JStr(o.year)) == SF(pp, U("tax_year")) && o.years == [U("2025"), U("2026")] && o.basis == (if o.year == U("2025") then SB25() else SB26()) && o.note == SNOTE_OK()
{ Facts(pp); if Compute(pp).Ok? { OkP0(pp); OkP1(pp); } FieldEq(pp, U("tax_year")); reveal SB25(), SB26(), SNOTE_OK(); }
lemma Fact4(pp: Opt)
  ensures var o := Compute(pp); o.Ok? ==> (SF(pp, U("pay_frequency")).Some? && SPFName(SF(pp, U("pay_frequency")).v) ==> o.pf == SF(pp, U("pay_frequency")).v && o.periods == SPer(o.pf)) && (!(SF(pp, U("pay_frequency")).Some? && SPFName(SF(pp, U("pay_frequency")).v)) ==> o.pf == JStr(U("biweekly")) && o.periods == 26)
{ Facts(pp); if Compute(pp).Ok? { OkP0(pp); } FieldEq(pp, U("pay_frequency")); var f := Field(pp, U("pay_frequency")); if f.Some? { KeyEq(f.v); } }
lemma Fact5(pp: Opt)
  ensures var o := Compute(pp); o.Ok? ==> (SF(pp, U("filing_status")) == Some(JStr(U("married_filing_jointly"))) ==> o.status == U("married_filing_jointly")) && (SF(pp, U("filing_status")) == Some(JStr(U("head_of_household"))) ==> o.status == U("head_of_household")) && (SF(pp, U("filing_status")) != Some(JStr(U("married_filing_jointly"))) && SF(pp, U("filing_status")) != Some(JStr(U("head_of_household"))) ==> o.status == U("single_or_mfs"))
{ Facts(pp); if Compute(pp).Ok? { OkP0(pp); } FieldEq(pp, U("filing_status")); }
lemma Fact6(pp: Opt)
  ensures var o := Compute(pp); o.Ok? ==> o.s4c == SPos(pp, U("step4c_extra_withholding_per_period"))
{ Facts(pp); if Compute(pp).Ok? { OkP1(pp); } PosEq(pp, U("step4c_extra_withholding_per_period")); }
lemma Fact7(pp: Opt)
  ensures var o := Compute(pp); o.Ok? ==> o.adj == SMax0X(SR2(SSubX(SR2(SAddX(SR2(SMulX(Fin(SPos(pp, U("gross_wages_per_period"))), o.periods as real)), Fin(SPos(pp, U("step4a_other_income_annual"))))), SR2(SAddX(Fin(SPos(pp, U("step4b_deductions_annual"))), Fin(if o.status == U("married_filing_jointly") then 12900.0 else 8600.0))))))
{ Facts(pp); if Compute(pp).Ok? { OkP0(pp); OkP2(pp); } OpsEq(); PosEq(pp, U("gross_wages_per_period")); PosEq(pp, U("step4a_other_income_annual")); PosEq(pp, U("step4b_deductions_annual")); }
lemma Fact8(pp: Opt)
  ensures var o := Compute(pp); o.Ok? ==> exists j :: 0 <= j < |SRows(o.year, o.status)| && SRows(o.year, o.status)[j].at == o.at && SRows(o.year, o.status)[j].rate == o.rate && SInside(o.adj, SRows(o.year, o.status), j) && o.tentA == SR2(SAddX(Fin(SRows(o.year, o.status)[j].base), SMulX(SR2(SSubX(o.adj, Fin(o.at as real))), o.rate)))
{ Facts(pp); if Compute(pp).Ok? { OkP0(pp); OkP3(pp); OkFacts(Field(pp, U("tax_year")).v.s, Pos(Field(pp, U("gross_wages_per_period"))), Field(pp, U("pay_frequency")), Field(pp, U("filing_status")), Pos(Field(pp, U("step3_dependents_credit_annual"))), Pos(Field(pp, U("step4a_other_income_annual"))), Pos(Field(pp, U("step4b_deductions_annual"))), Pos(Field(pp, U("step4c_extra_withholding_per_period")))); AdjShapeGen(Pos(Field(pp, U("gross_wages_per_period"))), Compute(pp).periods, Pos(Field(pp, U("step4a_other_income_annual"))), Pos(Field(pp, U("step4b_deductions_annual"))), Compute(pp).status); BracketSpec(Compute(pp).year, Compute(pp).status, Compute(pp).adj); } }
lemma Fact9(pp: Opt)
  ensures var o := Compute(pp); o.Ok? ==> o.periods > 0 && o.tentP == SR2(SDivX(o.tentA, o.periods)) && o.credit == SR2(Fin(SPos(pp, U("step3_dependents_credit_annual")) / o.periods as real))
{ Facts(pp); if Compute(pp).Ok? { OkP0(pp); OkP4(pp); } OpsEq(); PosEq(pp, U("step3_dependents_credit_annual")); reveal SDivX(); }
lemma Fact10(pp: Opt)
  ensures var o := Compute(pp); o.Ok? ==> o.fed == SR2(SAddX(SMax0X(SR2(SSubX(o.tentP, o.credit))), Fin(o.s4c)))
{ Facts(pp); if Compute(pp).Ok? { OkP4(pp); } OpsEq(); }

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.Throws? <==> SF(pp, U("tax_year")).Some? && SF(pp, U("tax_year")).v.JStr? && SF(pp, U("tax_year")).v.s in SPROTO()
  ensures o.Ok? <==> SF(pp, U("tax_year")) in [Some(JStr(U("2025"))), Some(JStr(U("2026")))]
  ensures o.Err? ==> o.years == [U("2025"), U("2026")] && o.error == U("unsupported_or_missing_tax_year") && o.note == SNOTE_ERR()
  ensures o.Ok? ==> Some(JStr(o.year)) == SF(pp, U("tax_year")) && o.years == [U("2025"), U("2026")] && o.basis == (if o.year == U("2025") then SB25() else SB26()) && o.note == SNOTE_OK()
  ensures o.Ok? ==> (SF(pp, U("pay_frequency")).Some? && SPFName(SF(pp, U("pay_frequency")).v) ==> o.pf == SF(pp, U("pay_frequency")).v && o.periods == SPer(o.pf)) && (!(SF(pp, U("pay_frequency")).Some? && SPFName(SF(pp, U("pay_frequency")).v)) ==> o.pf == JStr(U("biweekly")) && o.periods == 26)
  ensures o.Ok? ==> (SF(pp, U("filing_status")) == Some(JStr(U("married_filing_jointly"))) ==> o.status == U("married_filing_jointly")) && (SF(pp, U("filing_status")) == Some(JStr(U("head_of_household"))) ==> o.status == U("head_of_household")) && (SF(pp, U("filing_status")) != Some(JStr(U("married_filing_jointly"))) && SF(pp, U("filing_status")) != Some(JStr(U("head_of_household"))) ==> o.status == U("single_or_mfs"))
  ensures o.Ok? ==> o.s4c == SPos(pp, U("step4c_extra_withholding_per_period"))
  ensures o.Ok? ==> o.adj == SMax0X(SR2(SSubX(SR2(SAddX(SR2(SMulX(Fin(SPos(pp, U("gross_wages_per_period"))), o.periods as real)), Fin(SPos(pp, U("step4a_other_income_annual"))))), SR2(SAddX(Fin(SPos(pp, U("step4b_deductions_annual"))), Fin(if o.status == U("married_filing_jointly") then 12900.0 else 8600.0))))))
  ensures o.Ok? ==> exists j :: 0 <= j < |SRows(o.year, o.status)| && SRows(o.year, o.status)[j].at == o.at && SRows(o.year, o.status)[j].rate == o.rate && SInside(o.adj, SRows(o.year, o.status), j) && o.tentA == SR2(SAddX(Fin(SRows(o.year, o.status)[j].base), SMulX(SR2(SSubX(o.adj, Fin(o.at as real))), o.rate)))
  ensures o.Ok? ==> o.periods > 0 && o.tentP == SR2(SDivX(o.tentA, o.periods)) && o.credit == SR2(Fin(SPos(pp, U("step3_dependents_credit_annual")) / o.periods as real))
  ensures o.Ok? ==> o.fed == SR2(SAddX(SMax0X(SR2(SSubX(o.tentP, o.credit))), Fin(o.s4c)))
{
  Fact0(pp);
  Fact1(pp);
  Fact2(pp);
  Fact3(pp);
  Fact4(pp);
  Fact5(pp);
  Fact6(pp);
  Fact7(pp);
  Fact8(pp);
  Fact9(pp);
  Fact10(pp);
  o := Compute(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert o.Throws? <==> SF(pp, U("tax_year")).Some? && SF(pp, U("tax_year")).v.JStr? && SF(pp, U("tax_year")).v.s in SPROTO();
  assert o.Ok? <==> SF(pp, U("tax_year")) in [Some(JStr(U("2025"))), Some(JStr(U("2026")))];
  assert o.Err? ==> o.years == [U("2025"), U("2026")] && o.error == U("unsupported_or_missing_tax_year") && o.note == SNOTE_ERR();
  assert o.Ok? ==> Some(JStr(o.year)) == SF(pp, U("tax_year")) && o.years == [U("2025"), U("2026")] && o.basis == (if o.year == U("2025") then SB25() else SB26()) && o.note == SNOTE_OK();
  assert o.Ok? ==> (SF(pp, U("pay_frequency")).Some? && SPFName(SF(pp, U("pay_frequency")).v) ==> o.pf == SF(pp, U("pay_frequency")).v && o.periods == SPer(o.pf)) && (!(SF(pp, U("pay_frequency")).Some? && SPFName(SF(pp, U("pay_frequency")).v)) ==> o.pf == JStr(U("biweekly")) && o.periods == 26);
  assert o.Ok? ==> (SF(pp, U("filing_status")) == Some(JStr(U("married_filing_jointly"))) ==> o.status == U("married_filing_jointly")) && (SF(pp, U("filing_status")) == Some(JStr(U("head_of_household"))) ==> o.status == U("head_of_household")) && (SF(pp, U("filing_status")) != Some(JStr(U("married_filing_jointly"))) && SF(pp, U("filing_status")) != Some(JStr(U("head_of_household"))) ==> o.status == U("single_or_mfs"));
  assert o.Ok? ==> o.s4c == SPos(pp, U("step4c_extra_withholding_per_period"));
  assert o.Ok? ==> o.adj == SMax0X(SR2(SSubX(SR2(SAddX(SR2(SMulX(Fin(SPos(pp, U("gross_wages_per_period"))), o.periods as real)), Fin(SPos(pp, U("step4a_other_income_annual"))))), SR2(SAddX(Fin(SPos(pp, U("step4b_deductions_annual"))), Fin(if o.status == U("married_filing_jointly") then 12900.0 else 8600.0))))));
  assert o.Ok? ==> exists j :: 0 <= j < |SRows(o.year, o.status)| && SRows(o.year, o.status)[j].at == o.at && SRows(o.year, o.status)[j].rate == o.rate && SInside(o.adj, SRows(o.year, o.status), j) && o.tentA == SR2(SAddX(Fin(SRows(o.year, o.status)[j].base), SMulX(SR2(SSubX(o.adj, Fin(o.at as real))), o.rate)));
  assert o.Ok? ==> o.periods > 0 && o.tentP == SR2(SDivX(o.tentA, o.periods)) && o.credit == SR2(Fin(SPos(pp, U("step3_dependents_credit_annual")) / o.periods as real));
  assert o.Ok? ==> o.fed == SR2(SAddX(SMax0X(SR2(SSubX(o.tentP, o.credit))), Fin(o.s4c)));
}

// ---- Witness lemmas ----

// The first published case: 2026, 2,000 every two weeks, single: 52,000 a year less 8,600 is 43,400, in the 12% row from
// 19,900 (1,240 plus 12% of 23,500 is 4,060 a year), and 4,060 / 26 rounds to 156.15 a period.
lemma WitnessPublished() {
  reveal R2();
  var l1c := R2(XMul(Fin(2000.0), 26.0));
  assert l1c == Fin(52000.0);
  var adj := XMax0(R2(XSub(R2(XAdd(l1c, Fin(0.0))), R2(XAdd(Fin(0.0), Fin(8600.0))))));
  assert adj == Fin(43400.0);
  var row := PickRow(T2026_S, adj);
  assert row == Row(19900, AnInt(57900), 1240.00, 0.12);
  var tA := R2(XAdd(Fin(row.base), XMul(R2(XSub(adj, Fin(row.at as real))), row.rate)));
  assert tA == Fin(4060.0);
  var tP := R2(XDiv(tA, 26));
  assert 4060.0 / 26.0 * 100.0 + 0.5 == 1561538.0 / 100.0 + 0.5 + 6.0 / 2600.0 - 8.0 / 100.0 + 8.0 / 100.0 - 6.0 / 2600.0 + 4060.0 / 26.0 * 100.0 - 1561538.0 / 100.0;
  assert Round(4060.0 / 26.0 * 100.0) == 15615;
  assert tP == Fin(156.15);
}

// Wages so large that a year of them is too large for a double: r2 of an infinity is 0, and infinity times a 0% rate is NaN.
lemma WitnessOverflow() {
  reveal R2();
  assert XMul(Fin(BIG / 2.0), 26.0) == PInf;
  assert R2(PInf) == Fin(0.0) && R2(NaN) == Fin(0.0);
  assert XMul(PInf, 0.0) == NaN && XSub(PInf, PInf) == NaN;
  assert R2(Fin(BIG / 50.0)) == PInf;
  assert PickRow(T2026_S, PInf) == T2026_S[7];
  assert XMax0(NInf) == Fin(0.0);
}

// A pay frequency given as an array holding an array holding "weekly" is read as weekly, and "toString" as a tax year makes the kernel throw.
lemma WitnessKeys() {
  assert KeyName(JArr([JArr([JStr(U("weekly"))])])) == U("weekly");
  assert PeriodsOf(U("weekly")) == 52;
  assert U("toString") in PROTO;
}

// ---- Specification helpers (separate from the model's functions) ----

opaque function SFind(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else SFind(ps[1..], key)
}
// A member of policy_parameters, which has none when it is not an object.
opaque function SF(pp: Opt, key: seq<int>): Opt { if pp.Some? && pp.v.JObj? then SFind(pp.v.o, key) else None }
// Number() of a member, with the overflow to infinity of a double and, below 2^-1022 in size, the nearest multiple of 2^-1074
// (even on a tie).
opaque function SNumber(x: Opt): Num {
  if x.None? then NaN else
  var n := ToNumber(x.v);
  if n.Fin? && n.r >= SBIG then PInf else if n.Fin? && -n.r >= SBIG then NInf else if n.Fin? && SAbs(n.r) * SN < 1.0 then Fin(SGrid(n.r)) else n
}
const SBIG: real := 179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792.0
const SG: real := 202402253307310618352495346718917307049556649764142118356901358027430339567995346891960383701437124495187077864316811911389808737385793476867013399940738509921517424276566361364466907742093216341239767678472745068562007483424692698618103355649159556340810056512358769552333414615230502532186327508646006263307707741093494784.0
const SN: real := 44942328371557897693232629769725618340449424473557664318357520289433168951375240783177119330601884005280028469967848339414697442203604155623211857659868531094441973356216371319075554900311523529863270738021251442209537670585615720368478277635206809290837627671146574559986811484619929076208839082406056034304.0
opaque function SGrid(r: real): real {
  var y := r * SG; var k := y.Floor; var f := y - k as real;
  (if f < 0.5 then k else if f > 0.5 then k + 1 else if k % 2 == 0 then k else k + 1) as real / SG
}
function SAbs(x: real): real { if x < 0.0 then -x else x }
opaque predicate SIsInt(x: real) { x == x.Floor as real }
// Math.max(0, Number(v)) when finite, else 0.
opaque function SPos(pp: Opt, k: seq<int>): real { var n := SNumber(SF(pp, k)); if n.Fin? && n.r >= 0.0 then n.r else 0.0 }
// Double arithmetic: a finite result at or beyond the overflow bound in size is an infinity; infinities and NaN as in JavaScript.
opaque function SOvX(x: real): Num { if SAbs(x) >= SBIG then (if x > 0.0 then PInf else NInf) else Fin(x) }
opaque function SAddX(a: Num, b: Num): Num {
  match (a, b)
  case (Fin(x), Fin(y)) => SOvX(x + y)
  case (NaN, _) => NaN
  case (_, NaN) => NaN
  case (PInf, NInf) => NaN
  case (NInf, PInf) => NaN
  case (PInf, _) => PInf
  case (_, PInf) => PInf
  case _ => NInf
}
opaque function SSubX(a: Num, b: Num): Num {
  match (a, b)
  case (Fin(x), Fin(y)) => SOvX(x - y)
  case (NaN, _) => NaN
  case (_, NaN) => NaN
  case (PInf, PInf) => NaN
  case (NInf, NInf) => NaN
  case (PInf, _) => PInf
  case (_, NInf) => PInf
  case _ => NInf
}
opaque function SMulX(a: Num, c: real): Num {
  match a case Fin(x) => SOvX(x * c) case NaN => NaN case PInf => (if c > 0.0 then PInf else if c < 0.0 then NInf else NaN) case NInf => (if c > 0.0 then NInf else if c < 0.0 then PInf else NaN)
}
opaque function SDivX(a: Num, p: int): Num { if a.Fin? && p != 0 then Fin(a.r / p as real) else a }
// Math.round(v * 100) / 100 for a finite v, an infinity when v * 100 is too large, and 0 for anything not finite.
opaque function SR2(a: Num): Num {
  if !a.Fin? then Fin(0.0) else if SAbs(a.r * 100.0) >= SBIG then (if a.r > 0.0 then PInf else NInf) else Fin(((a.r * 100.0 + 0.5).Floor as real) / 100.0)
}
opaque function SMax0X(a: Num): Num { if a == NInf || (a.Fin? && a.r <= 0.0) then Fin(0.0) else a }
// The bracket holding the amount: at or above the row's floor and below the next row's floor (the last row has no top).
opaque predicate SInside(a: Num, R: seq<Row>, j: int) requires 0 <= j < |R| { (a.Fin? && R[j].at as real <= a.r && (j == |R| - 1 || a.r < R[j + 1].at as real)) || (a.PInf? && j == |R| - 1) }
// The kernel's six bracket tables (data copied from the kernel), picked by year and filing status.
opaque function SRows(year: seq<int>, status: seq<int>): seq<Row> {
  if year == U("2025") then (if status == U("married_filing_jointly") then T2025_M else if status == U("head_of_household") then T2025_H else T2025_S)
  else (if status == U("married_filing_jointly") then T2026_M else if status == U("head_of_household") then T2026_H else T2026_S)
}
// A pay frequency name as hasOwnProperty reads it: the name itself, or a one-element array holding such a value.
opaque predicate SPFName(v: J) decreases v { (v.JStr? && v.s in [U("daily"), U("weekly"), U("biweekly"), U("semimonthly"), U("monthly"), U("quarterly"), U("semiannually")]) || (v.JArr? && |v.a| == 1 && (assert v.a[0] in v.a; SPFName(v.a[0]))) }
opaque function SPer(v: J): int decreases v {
  if v.JArr? && |v.a| == 1 then (assert v.a[0] in v.a; SPer(v.a[0])) else if !v.JStr? then 0
  else if v.s == U("daily") then 260 else if v.s == U("weekly") then 52 else if v.s == U("biweekly") then 26 else if v.s == U("semimonthly") then 24
  else if v.s == U("monthly") then 12 else if v.s == U("quarterly") then 4 else if v.s == U("semiannually") then 2 else 0
}
opaque function SPROTO(): seq<seq<int>> { [U("constructor"), U("__defineGetter__"), U("__defineSetter__"), U("hasOwnProperty"), U("__lookupGetter__"), U("__lookupSetter__"), U("isPrototypeOf"), U("propertyIsEnumerable"), U("toString"), U("valueOf"), U("__proto__"), U("toLocaleString")] }
opaque function SB25(): seq<int> { U("IRS Publication 15-T (2025), Section 4, Percentage Method Tables for Automated Payroll Systems; Worksheet 1A.") }
opaque function SB26(): seq<int> { U("IRS Publication 15-T (2026), Section 1, Percentage Method Tables for Automated Payroll Systems and Withholding on Periodic Payments of Pensions and Annuities; Worksheet 1A.") }
opaque function SNOTE_ERR(): seq<int> { U("tax_year is a required input and must be one of the supported editions. No withholding was computed; this kernel does not fall back to a default edition.") }
opaque function SNOTE_OK(): seq<int> { U("STANDARD Withholding Rate Schedules only (Form W-4 Step 2 multiple-jobs checkbox not supported). Federal withholding only; not tax advice; state and local withholding out of scope.") }

// ---- JavaScript Number() of a JSON value (shared library), used by the model and by the clauses as the definition of Number(). ----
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
