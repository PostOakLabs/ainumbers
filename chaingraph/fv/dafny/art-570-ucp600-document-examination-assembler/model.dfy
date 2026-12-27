// Text is a sequence of UTF-16 code units. A JSON number carries its exact value and the text JavaScript prints for it.
type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
// Property read on a plain object. Anything else has no such property.
function Get(v: J, k: string): Opt { if v.JObj? then Find(v.o, U(k)) else None }

// MODEL
datatype V = Fin(x: real) | Inf(neg: bool) | NaN
const Two52: real := 4503599627370496.0
const Two53: real := 9007199254740992.0
function Pow2(e: int): real decreases (if e >= 0 then e else -e) { if e == 0 then 1.0 else if e > 0 then 2.0 * Pow2(e - 1) else Pow2(e + 1) / 2.0 }
datatype Sc = Sc(y: real, e: int)
// Scale a positive value into [2^52, 2^53), or as low as the smallest exponent allows.
function Norm(y: real, e: int): Sc requires y > 0.0 && e >= -1074
  decreases (if y >= Two53 then 1 else 0), (if y >= Two53 then y else 0.0), e + 1074
{
  if y >= Two53 then Norm(y / 2.0, e + 1) else if y < Two52 && e > -1074 then Norm(y * 2.0, e - 1) else Sc(y, e)
}
// Round to a whole number, ties to even.
function Even(y: real): int { var f := y.Floor; var d := y - f as real; if d > 0.5 || (d == 0.5 && f % 2 == 1) then f + 1 else f }
function Pos(a: real): V requires a > 0.0 {
  var s := Norm(a, 0);
  var q := Even(s.y);
  if s.e > 971 || (s.e == 971 && q >= 9007199254740992) then Inf(false) else Fin(q as real * Pow2(s.e))
}
function Negate(v: V): V { match v case Fin(x) => Fin(-x) case Inf(n) => Inf(!n) case NaN => NaN }
// Nearest binary64 of an exact value.
function Fl(a: real): V { if a == 0.0 then Fin(0.0) else if a > 0.0 then Pos(a) else Negate(Pos(-a)) }
function Add(a: V, b: V): V {
  if a.NaN? || b.NaN? then NaN else if a.Inf? && b.Inf? then (if a.neg == b.neg then a else NaN) else if a.Inf? then a else if b.Inf? then b else Fl(a.x + b.x)
}
predicate Space(c: int) {
  9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}
function TrimLeft(s: str): str decreases |s| { if |s| > 0 && Space(s[0]) then TrimLeft(s[1..]) else s }
function TrimRight(s: str): str decreases |s| { if |s| > 0 && Space(s[|s| - 1]) then TrimRight(s[..|s| - 1]) else s }
function Trim(s: str): str { TrimRight(TrimLeft(s)) }
datatype S = Text(s: str) | ThrowText
datatype Date = NoDate | DateText(d: str)
datatype Day = NoDay | Epoch(n: int)
datatype Number_ = NoNumber | Amount(r: real)
datatype Bool = NoBool | Flag(b: bool)
function Prop(p: Opt, k: string): Opt { if p.Some? then Get(p.v,k) else None }
function TS(p: Opt, js: J -> S): S {
  if p.None? || p.v.JNull? then Text([]) else if p.v.JStr? then Text(Trim(p.v.s)) else
    var s := js(p.v); if s.Text? then Text(Trim(s.s)) else s
}
function Word(p: Opt, js: J -> S): str { var s := TS(p,js); if s.Text? then s.s else [] }
function N(p: Opt, js: str -> V): V {
  if p.Some? && p.v.JNum? then Fin(p.v.r) else if p.Some? && p.v.JStr? && |Trim(p.v.s)| != 0 then js(p.v.s) else NaN
}
function Minor(p: Opt, js: str -> V): Number_ {
  var n := N(p,js); if n.Fin? && n.x == n.x.Floor as real && -9007199254740991.0 <= n.x <= 9007199254740991.0 then Amount(n.x) else NoNumber
}
function Quantity(p: Opt, js: str -> V): Number_ { var n := N(p,js); if n.Fin? && n.x > 0.0 then Amount(n.x) else NoNumber }
function PosInt(p: Opt): Number_ {
  if p.Some? && p.v.JNum? && p.v.r == p.v.r.Floor as real && 0.0 < p.v.r <= 9007199254740991.0 then Amount(p.v.r) else NoNumber
}
function ReadBool(p: Opt): Bool { if p.Some? && p.v.JBool? then Flag(p.v.b) else NoBool }
predicate True(p: Opt) { p == Some(JBool(true)) }
function Arr(p: Opt): seq<J> { if p.Some? && p.v.JArr? then p.v.a else [] }
predicate Obj(p: Opt) { p.Some? && (p.v.JObj? || p.v.JArr?) }
predicate Dig(n: int) { 48 <= n <= 57 }
function D(p: Opt): Date {
  if p.Some? && p.v.JStr? then
    var s := p.v.s;
    if |s| == 10 && s[4] == 45 && s[7] == 45 && Dig(s[0]) && Dig(s[1]) && Dig(s[2]) && Dig(s[3]) && Dig(s[5]) && Dig(s[6]) && Dig(s[8]) && Dig(s[9])
    then DateText(s) else NoDate
  else NoDate
}
function Lt(a: str, b: str): bool decreases |a| {
  if |b| == 0 then false else if |a| == 0 then true else if a[0] != b[0] then a[0] < b[0] else Lt(a[1..], b[1..])
}
function Le(a: str, b: str): bool { a == b || Lt(a,b) }
function Digits(n: nat, k: nat): str decreases k { if k == 0 then [] else Digits(n / 10,k-1) + [48+n%10] }
function Civil(y0: int, m: int, d: int): int {
  var y := if m <= 2 then y0-1 else y0;
  var era := y / 400;
  var yo := y - 400 * era;
  var mp := if m > 2 then m-3 else m+9;
  var dt := (153*mp+2)/5+d-1;
  era * 146097 + yo*365 + yo/4 - yo/100 + dt - 719468
}
function Parse(d: str): Day {
  if D(Some(JStr(d))).NoDate? || |d| != 10 then NoDay else
    var y := (d[0]-48)*1000+(d[1]-48)*100+(d[2]-48)*10+d[3]-48;
    var m := (d[5]-48)*10+d[6]-48;
    var n := (d[8]-48)*10+d[9]-48;
    if 1 <= m <= 12 && 1 <= n <= 31 then Epoch(Civil(y,m,n)) else NoDay
}
function Render(day: int): Date {
  if day < -100000000 || day > 100000000 then NoDate else
    var z := day+719468;
    var era := z/146097;
    var dt := z-era*146097;
    var yo := (dt-dt/1460+dt/36524-dt/146096)/365;
    var doy := dt-(365*yo+yo/4-yo/100);
    var mp := (5*doy+2)/153;
    var n := doy-(153*mp+2)/5+1;
    var m := if mp < 10 then mp+3 else mp-9;
    var y := 400*era+yo+(if m <= 2 then 1 else 0);
    if n < 0 || m < 0 then NoDate
    else if y >= 0 && y <= 9999 then DateText(Digits(y,4)+[45]+Digits(m,2)+[45]+Digits(n,2))
    else if y >= 10000 then DateText([43]+Digits(y,6)+[45]+Digits(m,2))
    else DateText([45]+Digits(-y,6)+[45]+Digits(m,2))
}
function Move(d: str, n: int): Date { var x := Parse(d); if x.NoDay? then NoDate else Render(x.n+n) }
function ScanBank(d: str, n: nat, h: set<str>, fuel: nat): Date decreases fuel {
  if n == 0 then DateText(d) else if fuel == 0 then NoDate else
    var p := Move(d,1);
    if p.NoDate? then NoDate else
      var x := Parse(p.d);
      var ok := (x.NoDay? || ((x.n+4)%7 != 0 && (x.n+4)%7 != 6)) && p.d !in h;
      ScanBank(p.d,if ok then n-1 else n,h,fuel-1)
}
function Holidays(s: seq<J>): set<str> decreases |s| {
  if |s| == 0 then {} else var d := D(Some(s[0])); (if d.NoDate? then {} else {d.d}) + Holidays(s[1..])
}
function Banks(d: str,h: set<str>): Date { ScanBank(d,5,h,7*(5+|h|)+7) }
function Sub(x: V,y: V): V { Add(x,Negate(y)) }
function Mul(x: V,y: V): V {
  if x.NaN? || y.NaN? then NaN else if x.Fin? && y.Fin? then Fl(x.x*y.x)
  else if x == Fin(0.0) || y == Fin(0.0) then NaN
  else Inf((if x.Inf? then x.neg else x.x < 0.0) != (if y.Inf? then y.neg else y.x < 0.0))
}
function Div(x: V,y: real): V requires y != 0.0 {
  if x.NaN? then NaN else if x.Inf? then Inf(x.neg != (y < 0.0)) else Fl(x.x/y)
}
function Abs(x: V): V { if x.NaN? then NaN else if x.Inf? then Inf(false) else if x.x < 0.0 then Fin(-x.x) else x }
function Variance(a: real,b: real): V { if b == 0.0 then (if a == 0.0 then Fin(0.0) else Inf(false)) else Mul(Abs(Div(Sub(Fin(a),Fin(b)),b)),Fin(100.0)) }
function Ceil(x: V): V { if x.Fin? then Fin(-(-x.x).Floor as real) else x }
function Tol(p: Opt): int { if True(p) then 10 else 5 }
function AtMost(v: V,x: real): bool { if v.NaN? then false else if v.Inf? then v.neg else v.x <= x }
function AtLeast(x: real,v: V): bool { AtMost(v,x) }
function FloorPct(p: Opt): real { if p.Some? && p.v.JNum? && p.v.r > 0.0 then p.v.r else 110.0 }
function Delay(p: Opt): int { var n := PosInt(p); if n.Amount? then n.r.Floor else 21 }

datatype Window = Window(shipment: str, latest: str, shipOk: bool, period: int, deadline: str, expiry: str, within: bool, inExpiry: bool)
datatype Exam = Exam(deadline: str, date: Date, withinExam: Bool)
datatype Tols = Tols(a: real, iv: real, p: int, variance: V, withinTol: bool)
datatype Insurance = InsNone | Ins(a: real, cif: real, pct: real, floor: V, meets: bool, date: Date)
datatype Port = Port(lc: str, doc: str, matched: Bool)
datatype Cross = Cross(vt: Bool, vi: Bool, loading: Port, discharge: Port)
datatype Draft = Draft(tenor: string, days: Number_, basis: Date, a: real, drawee: str, maturity: Date, matches: Bool)
datatype Dr = BadDraft | DraftNone | MaturityFault | GoodDraft(draft: Draft)
function EqOpt(p: Opt,s: string): bool { p == Some(JStr(U(s))) }
function ToPort(lc: str,doc: str): Port { Port(lc,doc,if |lc| == 0 then NoBool else Flag(lc == doc)) }
function OptionalDate(d: Date,cutoff: str): Bool { if d.NoDate? then NoBool else Flag(Le(d.d,cutoff)) }
function CheckTol(a: real,b: real,p: int): Tols { var v := Variance(b,a); Tols(a,b,p,v,AtMost(v,p as real)) }
function ToInsurance(i: Opt,pct: real,num: str -> V): Insurance {
  var a := Minor(Prop(i,"amount_minor"),num); var cif := Minor(Prop(i,"cif_cip_value_minor"),num);
  if !(Obj(i) && a.Amount? && cif.Amount?) then InsNone else
    var f := Ceil(Div(Mul(Fin(cif.r),Fin(pct)),100.0));
    Ins(a.r,cif.r,pct,f,AtLeast(a.r,f),D(Prop(i,"effective_date")))
}
function ToDraft(row: J,terms: Opt,pres: str,shipment: str,invoice: Date,num: str -> V,js: J -> S): Dr {
  var o := Some(row); var drawee := TS(Prop(o,"drawee"),js);
  var tenor := Prop(o,"tenor_type"); var a := Minor(Prop(o,"amount_minor"),num);
  var days := PosInt(Prop(o,"usance_days")); var bs := Prop(o,"usance_basis");
  if drawee.ThrowText? then BadDraft
  else if !a.Amount? then DraftNone
  else if EqOpt(tenor,"sight") then GoodDraft(Draft("sight",NoNumber,NoDate,a.r,drawee.s,DateText(pres),if Obj(terms) then Flag(Prop(terms,"type") == tenor) else NoBool))
  else if EqOpt(tenor,"usance") && days.Amount? && (EqOpt(bs,"shipment_date") || EqOpt(bs,"invoice_date")) then
    var sh := EqOpt(bs,"shipment_date"); var d := if sh then DateText(shipment) else invoice;
    var maturity := if d.NoDate? then NoDate else Move(d.d,days.r.Floor);
    var match_ := Prop(terms,"type") == tenor && Prop(terms,"usance_days").Some? && Prop(terms,"usance_days").v.JNum? && Prop(terms,"usance_days").v.r == days.r && Prop(terms,"usance_basis") == bs;
    if d.DateText? && maturity.NoDate? then MaturityFault else
      GoodDraft(Draft("usance",days,DateText(if sh then U("shipment_date") else U("invoice_date")),a.r,drawee.s,maturity,if Obj(terms) then Flag(match_) else NoBool))
  else DraftNone
}
function Rows(s: seq<J>,terms: Opt,pres: str,ship: str,inv: Date,num: str -> V,js: J -> S): seq<Dr> decreases |s| {
  if |s| == 0 then [] else [ToDraft(s[0],terms,pres,ship,inv,num,js)] + Rows(s[1..],terms,pres,ship,inv,num,js)
}
function Keep(r: seq<Dr>): seq<Draft> decreases |r| { if |r| == 0 then [] else (if r[0].GoodDraft? then [r[0].draft] else []) + Keep(r[1..]) }
function Total(d: seq<Draft>, acc: V): V decreases |d| { if |d| == 0 then acc else Total(d[1..],Add(acc,Fin(d[0].a))) }
predicate Mismatch(d: seq<Draft>) { exists i | 0 <= i < |d| :: d[i].matches == Flag(false) }
predicate BadDates(a: Opt, b: Opt, c: Opt, d: Opt, js: J -> S) {
  (D(a).NoDate? && TS(a,js).ThrowText?) || (D(b).NoDate? && TS(b,js).ThrowText?) || (D(c).NoDate? && TS(c,js).ThrowText?) || (D(d).NoDate? && TS(d,js).ThrowText?)
}
datatype In = In(lc: Opt, k: Opt, ports: Opt, docs: Opt, inv: Opt, shq: Opt, iq: Opt, pd: Date, ed: Date, sd: Date, exp: Date, latest: Date,
                la: Number_, lq: Number_, ia: Number_, vq: Number_, unit: S, load: S, unload: S, shipLoad: S, shipUnload: S, desc: S)
function Read(pp: J,num: str -> V,js: J -> S): In {
  var lc := Get(pp,"lc"); var q := Prop(lc,"quantity"); var port := Prop(lc,"named_ports");
  var docs := Get(pp,"documents"); var iv := Prop(docs,"invoice"); var sh := Prop(docs,"transport_doc"); var iq := Prop(iv,"quantity");
  In(lc,q,port,docs,iv,sh,iq,D(Get(pp,"presentation_date")),D(Get(pp,"examination_date")),D(Prop(sh,"shipment_date")),D(Prop(lc,"expiry_date")),D(Prop(lc,"latest_shipment_date")),
    Minor(Prop(lc,"amount_minor"),num),Quantity(Prop(q,"value"),num),Minor(Prop(iv,"amount_minor"),num),Quantity(Prop(iq,"value"),num),
    TS(Prop(q,"unit"),js),TS(Prop(port,"loading"),js),TS(Prop(port,"discharge"),js),TS(Prop(sh,"port_of_loading"),js),TS(Prop(sh,"port_of_discharge"),js),TS(Prop(iv,"goods_description"),js))
}
predicate Missing(i: In) { i.la.NoNumber? || i.lq.NoNumber? || !i.unit.Text? || |i.unit.s| == 0 || i.exp.NoDate? || i.latest.NoDate? || i.pd.NoDate? || i.ia.NoNumber? || i.vq.NoNumber? || i.sd.NoDate? }
predicate FailText(pp: J,i: In,js: J -> S) {
  i.unit.ThrowText? || i.load.ThrowText? || i.unload.ThrowText? || i.shipLoad.ThrowText? || i.shipUnload.ThrowText? || i.desc.ThrowText? ||
  BadDates(Prop(i.lc,"expiry_date"),Prop(i.lc,"latest_shipment_date"),Get(pp,"presentation_date"),Prop(i.shq,"shipment_date"),js)
}
function Limit(s: seq<J>): seq<J> { if |s| <= 10 then s else s[..10] }
predicate NeedsReview(w: Window,e: Exam,q: Tols,a: Tols,i: Insurance,insuranceMissing: bool,x: Cross,d: seq<Draft>) {
  !w.shipOk || !w.within || !w.inExpiry || e.withinExam == Flag(false) || !q.withinTol || !a.withinTol || insuranceMissing ||
  (i.Ins? && (!i.meets || (i.date.DateText? && !Le(i.date.d,w.shipment)))) ||
  x.vt == Flag(false) || x.vi == Flag(false) || x.loading.matched == Flag(false) || x.discharge.matched == Flag(false) ||
  Mismatch(d) || (|d| != 0 && Total(d,Fin(0.0)) != Fin(a.iv))
}
datatype Out = TypeFault | DateFault | Incomplete(incompletePres: Date) | Done(pres: str,w: Window,e: Exam,q: Tols,a: Tols,unit: str,ins: Insurance,x: Cross,d: seq<Draft>,discrepant: bool)
function Model(pp: J,num: str -> V,js: J -> S): Out {
  var i := Read(pp,num,js);
  if FailText(pp,i,js) then TypeFault else if Missing(i) then Incomplete(i.pd) else
    var period := Delay(Prop(i.lc,"presentation_period_days"));
    var deadline := Move(i.sd.d,period);
    var exam := Banks(i.pd.d,Holidays(Arr(Get(pp,"bank_holidays"))));
    if deadline.NoDate? || exam.NoDate? then DateFault else
      var w := Window(i.sd.d,i.latest.d,Le(i.sd.d,i.latest.d),period,deadline.d,i.exp.d,Le(i.pd.d,deadline.d),Le(i.pd.d,i.exp.d));
      var e := Exam(exam.d,i.ed,OptionalDate(i.ed,exam.d));
      var q := CheckTol(i.lq.r,i.vq.r,Tol(Prop(i.k,"tolerance_about")));
      var a := CheckTol(i.la.r,i.ia.r,Tol(Prop(i.lc,"amount_tolerance_about")));
      var p := Prop(i.docs,"insurance");
      var n := ToInsurance(p,FloorPct(Prop(i.lc,"min_insurance_pct_of_cif")),num);
      var c := Get(pp,"goods_description_conforms");
      var x := Cross(ReadBool(Prop(c,"invoice_vs_transport")),ReadBool(Prop(c,"invoice_vs_insurance")),ToPort(i.load.s,i.shipLoad.s),ToPort(i.unload.s,i.shipUnload.s));
      var r := Rows(Limit(Arr(Prop(i.docs,"drafts"))),Prop(i.lc,"tenor_requirement"),i.pd.d,i.sd.d,D(Prop(i.inv,"invoice_date")),num,js);
      if BadDraft in r then TypeFault else if MaturityFault in r then DateFault else
        var d := Keep(r);
        Done(i.pd.d,w,e,q,a,i.unit.s,n,x,d,NeedsReview(w,e,q,a,n,True(Prop(i.lc,"insurance_required")) && !Obj(p),x,d))
}
// SPEC
function SumDraft(d: seq<Draft>, n: nat): V requires n <= |d| {
  if n == 0 then Fin(0.0) else Add(SumDraft(d,n-1),Fin(d[n-1].a))
}
lemma AccIs(d: seq<Draft>, i: nat)
  requires i <= |d|
  ensures Total(d[i..],SumDraft(d,i)) == SumDraft(d,|d|)
  decreases |d|-i
{
  if i < |d| {
    assert d[i..][1..] == d[i+1..];
    AccIs(d,i+1);
  }
  hide Add, Fl;
}
lemma RowCount(s: seq<J>,terms: Opt,pres: str,ship: str,inv: Date,num: str -> V,js: J -> S)
  ensures |Rows(s,terms,pres,ship,inv,num,js)| == |s|
  decreases |s|
{ if |s| != 0 { RowCount(s[1..],terms,pres,ship,inv,num,js); } hide ToDraft; }
lemma KeepCount(r: seq<Dr>)
  ensures |Keep(r)| <= |r|
  decreases |r|
{ if |r| != 0 { KeepCount(r[1..]); } }
function Cut(s: seq<J>): seq<J> { if |s| <= 10 then s else s[..10] }
function DraftSpec(i: In,num: str -> V,js: J -> S): seq<Dr> requires !Missing(i) {
  Rows(Cut(Arr(Prop(i.docs,"drafts"))),Prop(i.lc,"tenor_requirement"),i.pd.d,i.sd.d,D(Prop(i.inv,"invoice_date")),num,js)
}
function ExpectedPeriod(p: Opt): int {
  if p.Some? && p.v.JNum? && p.v.r == p.v.r.Floor as real && 1.0 <= p.v.r <= 9007199254740991.0 then p.v.r.Floor else 21
}
function ExpectedPct(p: Opt): real { if p.Some? && p.v.JNum? && p.v.r > 0.0 then p.v.r else 110.0 }
function Formula(a: real,b: real): V {
  if a != 0.0 then Mul(Abs(Div(Add(Fin(b),Fin(-a)),a)),Fin(100.0))
  else if b == 0.0 then Fin(0.0) else Inf(false)
}
lemma Vars(a: real,b: real,p: int)
  ensures CheckTol(a,b,p) == Tols(a,b,p,Formula(a,b),AtMost(Formula(a,b),p as real))
{ hide Fl, Mul, Div, Add, Abs; }
predicate ReqGap(i: In) {
  !(i.la.Amount? && i.lq.Amount? && i.unit.Text? && |i.unit.s| > 0 && i.exp.DateText? && i.latest.DateText? && i.pd.DateText? && i.ia.Amount? && i.vq.Amount? && i.sd.DateText?)
}
function ExamSpec(i: In, pp: J): Date requires !Missing(i) {
  ScanBank(i.pd.d,5,Holidays(Arr(Get(pp,"bank_holidays"))),7*(5+|Holidays(Arr(Get(pp,"bank_holidays")))|)+7)
}
function InsSpec(i: In,num: str -> V): Insurance {
  var x := Prop(i.docs,"insurance"); var a := Minor(Prop(x,"amount_minor"),num); var cif := Minor(Prop(x,"cif_cip_value_minor"),num);
  if Obj(x) && a.Amount? && cif.Amount? then
    var p := ExpectedPct(Prop(i.lc,"min_insurance_pct_of_cif"));
    var f := Ceil(Div(Mul(Fin(cif.r),Fin(p)),100.0));
    Ins(a.r,cif.r,p,f,AtMost(f,a.r),D(Prop(x,"effective_date")))
  else InsNone
}
lemma InsuranceIs(i: In,num: str -> V)
  ensures ToInsurance(Prop(i.docs,"insurance"),FloorPct(Prop(i.lc,"min_insurance_pct_of_cif")),num) == InsSpec(i,num)
{ hide Fl, Mul, Div, Ceil, Minor; }
predicate ReviewSpec(pp: J, i: In, o: Out)
  requires o.Done?
{
  !o.w.shipOk || !o.w.within || !o.w.inExpiry || o.e.withinExam == Flag(false) || !o.q.withinTol || !o.a.withinTol ||
  (True(Prop(i.lc,"insurance_required")) && !Obj(Prop(i.docs,"insurance"))) ||
  (o.ins.Ins? && (!o.ins.meets || (o.ins.date.DateText? && Lt(o.w.shipment,o.ins.date.d)))) ||
  o.x.vt == Flag(false) || o.x.vi == Flag(false) || o.x.loading.matched == Flag(false) || o.x.discharge.matched == Flag(false) ||
  (exists k | 0 <= k < |o.d| :: o.d[k].matches == Flag(false)) || (|o.d| > 0 && SumDraft(o.d,|o.d|) != Fin(o.a.iv))
}
lemma Ordered(a: str,b: str)
  ensures (Lt(a,b) <==> !Le(b,a))
  decreases |a|
{
  if |a| != 0 && |b| != 0 && a[0] == b[0] {
    Ordered(a[1..],b[1..]);
    assert (a == b) <==> a[1..] == b[1..] by { assert a == [a[0]] + a[1..]; assert b == [b[0]] + b[1..]; }
  }
}
lemma VerdictIs(pp: J, i: In, o: Out)
  requires o.Done?
  ensures NeedsReview(o.w,o.e,o.q,o.a,o.ins,True(Prop(i.lc,"insurance_required")) && !Obj(Prop(i.docs,"insurance")),o.x,o.d) <==> ReviewSpec(pp,i,o)
{
  AccIs(o.d,0);
  assert o.d[0..] == o.d;
  if o.ins.Ins? && o.ins.date.DateText? { Ordered(o.w.shipment,o.ins.date.d); }
  hide Fl, Add, Lt, Le;
}
method TwinCompute(pp: J, num: str -> V, js: J -> S) returns (o: Out)
  ensures var i := Read(pp,num,js); o.Incomplete? <==> !FailText(pp,i,js) && ReqGap(i)
  ensures o.Incomplete? ==> o.incompletePres == D(Get(pp,"presentation_date"))
  ensures o.Done? ==> var i := Read(pp,num,js); !Missing(i) && i.pd.DateText? && i.sd.DateText? && i.latest.DateText? && i.exp.DateText? && o.pres == i.pd.d && o.w.shipment == i.sd.d && o.w.latest == i.latest.d && o.w.expiry == i.exp.d
  ensures o.Done? ==> var i := Read(pp,num,js); o.w.period == ExpectedPeriod(Prop(i.lc,"presentation_period_days"))
  ensures o.Done? ==> Move(o.w.shipment,o.w.period) == DateText(o.w.deadline)
  ensures o.Done? ==> (o.w.shipOk <==> Le(o.w.shipment,o.w.latest))
  ensures o.Done? ==> (o.w.within <==> Le(o.pres,o.w.deadline))
  ensures o.Done? ==> (o.w.inExpiry <==> Le(o.pres,o.w.expiry))
  ensures o.Done? ==> var i := Read(pp,num,js); !Missing(i) && ExamSpec(i,pp) == DateText(o.e.deadline) && o.e.date == i.ed
  ensures o.Done? ==> o.e.withinExam == (if o.e.date.DateText? then Flag(Le(o.e.date.d,o.e.deadline)) else NoBool)
  ensures o.Done? ==> var i := Read(pp,num,js); !Missing(i) && i.unit.Text? && i.lq.Amount? && i.vq.Amount? && o.unit == i.unit.s && o.q.a == i.lq.r && o.q.iv == i.vq.r && o.q.p == (if True(Prop(i.k,"tolerance_about")) then 10 else 5)
  ensures o.Done? ==> var i := Read(pp,num,js); !Missing(i) && i.la.Amount? && i.ia.Amount? && o.a.a == i.la.r && o.a.iv == i.ia.r && o.a.p == (if True(Prop(i.lc,"amount_tolerance_about")) then 10 else 5)
  ensures o.Done? ==> o.q.variance == Formula(o.q.a,o.q.iv) && (o.q.withinTol <==> AtMost(o.q.variance,o.q.p as real))
  ensures o.Done? ==> o.a.variance == Formula(o.a.a,o.a.iv) && (o.a.withinTol <==> AtMost(o.a.variance,o.a.p as real))
  ensures o.Done? ==> o.ins == InsSpec(Read(pp,num,js),num)
  ensures o.Done? ==> var c := Get(pp,"goods_description_conforms"); o.x.vt == ReadBool(Prop(c,"invoice_vs_transport")) && o.x.vi == ReadBool(Prop(c,"invoice_vs_insurance"))
  ensures o.Done? ==> var i := Read(pp,num,js); i.load.Text? && i.shipLoad.Text? && o.x.loading == Port(i.load.s,i.shipLoad.s,if |i.load.s| == 0 then NoBool else Flag(i.load.s == i.shipLoad.s))
  ensures o.Done? ==> var i := Read(pp,num,js); i.unload.Text? && i.shipUnload.Text? && o.x.discharge == Port(i.unload.s,i.shipUnload.s,if |i.unload.s| == 0 then NoBool else Flag(i.unload.s == i.shipUnload.s))
  ensures o.Done? ==> var i := Read(pp,num,js); !Missing(i) && o.d == Keep(DraftSpec(i,num,js))
  ensures o.Done? ==> |o.d| <= 10
  ensures o.Done? ==> (o.discrepant <==> ReviewSpec(pp,Read(pp,num,js),o))
{
  o := Model(pp,num,js);
  hide Fl, ScanBank, Move, ToDraft, SumDraft, Rows, Keep, Holidays, ToInsurance, NeedsReview, Abs, Add, Mul, Div, Minor, Quantity;
  if o.Done? {
    var i := Read(pp,num,js);
    Vars(i.la.r,i.ia.r,o.a.p); Vars(i.lq.r,i.vq.r,o.q.p);
    InsuranceIs(i,num);
    var s := Cut(Arr(Prop(i.docs,"drafts")));
    RowCount(s,Prop(i.lc,"tenor_requirement"),i.pd.d,i.sd.d,D(Prop(i.inv,"invoice_date")),num,js);
    KeepCount(DraftSpec(i,num,js));
    VerdictIs(pp,i,o);
  }
}
method AssertSpec(pp: J, num: str -> V, js: J -> S) {
  hide *;
  var o := TwinCompute(pp,num,js);
  assert var i := Read(pp,num,js); o.Incomplete? <==> !FailText(pp,i,js) && ReqGap(i);
  assert o.Incomplete? ==> o.incompletePres == D(Get(pp,"presentation_date"));
  assert o.Done? ==> var i := Read(pp,num,js); !Missing(i) && i.pd.DateText? && i.sd.DateText? && i.latest.DateText? && i.exp.DateText? && o.pres == i.pd.d && o.w.shipment == i.sd.d && o.w.latest == i.latest.d && o.w.expiry == i.exp.d;
  assert o.Done? ==> var i := Read(pp,num,js); o.w.period == ExpectedPeriod(Prop(i.lc,"presentation_period_days"));
  assert o.Done? ==> Move(o.w.shipment,o.w.period) == DateText(o.w.deadline);
  assert o.Done? ==> (o.w.shipOk <==> Le(o.w.shipment,o.w.latest));
  assert o.Done? ==> (o.w.within <==> Le(o.pres,o.w.deadline));
  assert o.Done? ==> (o.w.inExpiry <==> Le(o.pres,o.w.expiry));
  assert o.Done? ==> var i := Read(pp,num,js); !Missing(i) && ExamSpec(i,pp) == DateText(o.e.deadline) && o.e.date == i.ed;
  assert o.Done? ==> o.e.withinExam == (if o.e.date.DateText? then Flag(Le(o.e.date.d,o.e.deadline)) else NoBool);
  assert o.Done? ==> var i := Read(pp,num,js); !Missing(i) && i.unit.Text? && i.lq.Amount? && i.vq.Amount? && o.unit == i.unit.s && o.q.a == i.lq.r && o.q.iv == i.vq.r && o.q.p == (if True(Prop(i.k,"tolerance_about")) then 10 else 5);
  assert o.Done? ==> var i := Read(pp,num,js); !Missing(i) && i.la.Amount? && i.ia.Amount? && o.a.a == i.la.r && o.a.iv == i.ia.r && o.a.p == (if True(Prop(i.lc,"amount_tolerance_about")) then 10 else 5);
  assert o.Done? ==> o.q.variance == Formula(o.q.a,o.q.iv) && (o.q.withinTol <==> AtMost(o.q.variance,o.q.p as real));
  assert o.Done? ==> o.a.variance == Formula(o.a.a,o.a.iv) && (o.a.withinTol <==> AtMost(o.a.variance,o.a.p as real));
  assert o.Done? ==> o.ins == InsSpec(Read(pp,num,js),num);
  assert o.Done? ==> var c := Get(pp,"goods_description_conforms"); o.x.vt == ReadBool(Prop(c,"invoice_vs_transport")) && o.x.vi == ReadBool(Prop(c,"invoice_vs_insurance"));
  assert o.Done? ==> var i := Read(pp,num,js); i.load.Text? && i.shipLoad.Text? && o.x.loading == Port(i.load.s,i.shipLoad.s,if |i.load.s| == 0 then NoBool else Flag(i.load.s == i.shipLoad.s));
  assert o.Done? ==> var i := Read(pp,num,js); i.unload.Text? && i.shipUnload.Text? && o.x.discharge == Port(i.unload.s,i.shipUnload.s,if |i.unload.s| == 0 then NoBool else Flag(i.unload.s == i.shipUnload.s));
  assert o.Done? ==> var i := Read(pp,num,js); !Missing(i) && o.d == Keep(DraftSpec(i,num,js));
  assert o.Done? ==> |o.d| <= 10;
  assert o.Done? ==> (o.discrepant <==> ReviewSpec(pp,Read(pp,num,js),o));
}
lemma ExampleCalendar()
{
  assert Civil(1970,1,1) == 0 && Civil(1969,12,31) == -1 && Civil(2000,2,29) == 11016;
  assert Render(0) == DateText([49,57,55,48,45,48,49,45,48,49]);
  assert Civil(1900,3,1)-Civil(1900,2,28) == 1 && Civil(2000,3,1)-Civil(2000,2,28) == 2;
}
lemma ExampleInput(num: str -> V)
{
  assert Minor(None,num) == NoNumber && Minor(Some(JNum(0.0,[])),num) == Amount(0.0);
  assert Minor(Some(JNum(9007199254740991.0,[])),num) == Amount(9007199254740991.0);
  assert Minor(Some(JNum(-9007199254740991.0,[])),num) == Amount(-9007199254740991.0);
  assert Minor(Some(JNum(9007199254740992.0,[])),num) == NoNumber && Minor(Some(JNum(1.5,[])),num) == NoNumber;
  assert Trim([32,65,32]) == [65] by { assert [32,65,32][1..] == [65,32] && [65,32][..1] == [65]; }
  assert Space(9) && Space(13) && !Space(8) && !Space(14) && Space(32) && Space(160) && Space(5760) && Space(8192) && Space(8202) && !Space(8203) && Space(8232) && Space(8233) && Space(8239) && Space(8287) && Space(12288) && Space(65279) && !Space(65);
}
lemma ExampleNumbers()
{
  assert Pow2(3) == 8.0 && Pow2(-2) == 0.25;
  assert Even(2.5) == 2 && Even(3.5) == 4 && Even(2.4) == 2 && Even(2.6) == 3;
  assert Add(NaN,Fin(1.0)) == NaN && Add(Inf(false),Inf(true)) == NaN && Add(Inf(false),Inf(false)) == Inf(false);
  assert !AtMost(Inf(false),0.0) && AtMost(Inf(true),0.0) && AtMost(Fin(1.0),1.0) && !AtMost(Fin(1.0),0.0);
  assert Div(Inf(false),-1.0) == Inf(true) && Div(Inf(false),1.0) == Inf(false);
  assert Ceil(Fin(1.5)) == Fin(2.0) && Ceil(Fin(-1.5)) == Fin(-1.0) && Ceil(Fin(2.0)) == Fin(2.0);
}
lemma ExampleDateShapes()
{
  assert Dig(48) && Dig(57) && !Dig(47) && !Dig(58);
  assert Parse([]) == NoDay;
  assert Parse([50,48,50,54,47,48,54,45,49,53]) == NoDay;
  assert Parse([50,48,50,54,45,49,51,45,48,49]) == NoDay;
  assert Parse([50,48,50,54,45,48,49,45,51,50]) == NoDay;
  assert D(Some(JStr([50,48,50,54,45,48,54,45,49,53]))) == DateText([50,48,50,54,45,48,54,45,49,53]);
  assert D(Some(JStr([50,48,50,54,47,48,54,45,49,53]))) == NoDate;
  assert Parse([50,48,50,54,45,48,54,45,49,53]) == Epoch(20619);
}
lemma ExampleRenders()
{
  assert Digits(10000,6) == [48,49,48,48,48,48] by { assert Digits(100,4) == [48,49,48,48]; }
  assert Civil(10000,1,1) == 2932897;
  assert Render(2932897) == DateText([43,48,49,48,48,48,48,45,48,49]);
  assert Render(19904) == DateText([50,48,50,52,45,48,54,45,51,48]);
  assert Render(100000001) == NoDate && Render(-100000001) == NoDate;
}
lemma ExampleRows(num: str -> V, js: J -> S)
{
  assert EqOpt(Some(JStr(U("sight"))),"sight") && !EqOpt(Some(JStr(U("usance"))),"sight") && !EqOpt(None,"sight");
  assert PosInt(Some(JNum(1.0,[]))) == Amount(1.0) && PosInt(Some(JNum(0.0,[]))) == NoNumber && PosInt(Some(JNum(1.5,[]))) == NoNumber;
  assert Keep([]) == [] && Keep([DraftNone]) == [] by { assert [DraftNone][1..] == []; }
  assert ToDraft(JObj([]),None,[],[],NoDate,num,js) == DraftNone;
}
lemma ExampleInitialBank()
{
  assert ScanBank([49,57,55,48,45,48,49,45,48,49],0,{},0) == DateText([49,57,55,48,45,48,49,45,48,49]);
  assert ScanBank([],1,{},0) == NoDate;
}
