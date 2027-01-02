datatype Opt<T> = Nil | Some(x: T)
// A JSON value. JU is JavaScript undefined (a missing key).
datatype J = JU | JN | JB(b: bool) | JInf(neg: bool) | JNaN | JNum(r: real) | JS(s: string) | JA(a: seq<J>) | JO(keys: seq<string>, v: map<string, J>)
function Get(j: J, k: string): J { if j.JO? && k in j.v then j.v[k] else JU }
// Product and quotient are opaque so the solver treats them as terms; ExampleCommon checks them.
opaque function Mul(a: real, b: real): real { a * b }
opaque function Div(a: real, b: real): real
  requires b != 0.0
{ a / b }
function Abs(x: real): real { if x < 0.0 then -x else x }
lemma ExampleCommon()
  ensures Mul(6.0, 2.0) == 12.0 && Div(6.0, 2.0) == 3.0 && Abs(-2.0) == 2.0 && Abs(2.0) == 2.0
  ensures Get(JN, "a") == JU
{
  reveal Mul();
  reveal Div();
}

datatype Portfolio = Portfolio(face_value: real, tenor_days: real, currency: string, obligor_quality: string, num_debtors: string)
datatype Row = Row(net_proceeds: int, effective_annual_cost_pct: real, recourse: string)
datatype Rows = Rows(forfaiting: Row, factoring_recourse: Row, factoring_non_recourse: Row, invoice_discounting: Row)
datatype Payload = Payload(portfolio: Portfolio, results: Rows, cheapest_instrument: string, highest_proceeds_instrument: string, cost_ranking: seq<string>)
datatype Result = Outside | InvoiceError | TenorError | Done(d: Payload)
function Read(p: J,k: string,n: J -> Opt<real>): real { var v := n(Get(p,k)); if v.Some? then v.x else 0.0 }
function Text(p: J,k: string,d: string): string { var v := Get(p,k); if v.JS? && |v.s| > 0 then v.s else d }
function Q(a: real,b: real,f: real -> real): real { if b == 0.0 then 0.0 else f(Div(a,b)) }
function M(a: real,b: real,f: real -> real): real { f(Mul(a,b)) }
function P(p: J,k: string,n: J -> Opt<real>,f: real -> real): real { Q(Read(p,k,n),100.0,f) }
function Discount(p: J,t: real,n: J -> Opt<real>,f: real -> real): real { f(1.0 + M(P(p,"forfaiting_discount_rate_pct",n,f), Q(t,360.0,f),f)) }
function F(fv: real,p: J,t: real,n: J -> Opt<real>,f: real -> real): real { f(Q(fv,Discount(p,t,n,f),f) - M(fv,P(p,"forfaiting_arrangement_fee_pct",n,f),f)) }
function Advance(fv: real,t: real,a: real,s: real,c: real,f: real -> real): real {
  var paid := M(fv,a,f); f(f(paid - M(fv,s,f)) - M(M(paid,c,f),Q(t,365.0,f),f))
}
function A(p: J,i: nat,v: real,t: real,n: J -> Opt<real>,f: real -> real): real {
  if i == 0 then F(v,p,t,n,f) else
  if i == 1 then Advance(v,t,P(p,"factoring_advance_rate_pct",n,f),P(p,"factoring_service_fee_pct",n,f),P(p,"factoring_finance_charge_pct",n,f),f) else
  if i == 2 then Advance(v,t,P(p,"nr_factoring_advance_rate_pct",n,f),P(p,"nr_factoring_service_fee_pct",n,f),P(p,"nr_factoring_finance_charge_pct",n,f),f) else
  Advance(v,t,P(p,"id_advance_rate_pct",n,f),P(p,"id_service_fee_pct",n,f),P(p,"id_discount_charge_pct",n,f),f)
}
function Cost(v: real,p: real,t: real,f: real -> real): real {
  var floor := f(1.0e-9); var d := if p > floor then p else floor;
  M(M(Q(f(v-p),d,f),Q(365.0,t,f),f),100.0,f)
}
function Round(v: real): int { (v+0.5).Floor }
function CostDisplay(v: real,f: real -> real): real { Q(Round(M(v,100.0,f)) as real,100.0,f) }
function Name(i: nat): string { if i == 0 then "Forfaiting" else if i == 1 then "Factoring (With Recourse)" else if i == 2 then "Factoring (Non-Recourse)" else "Invoice Discounting" }
function Recourse(i: nat): string { if i == 0 || i == 2 then "non-recourse" else "with-recourse" }
datatype Key = Key(index: nat, value: real)
predicate Before(a: Key,b: Key) { a.value < b.value || (a.value == b.value && a.index <= b.index) }
function Swap(a: Key,b: Key): (Key,Key) { if Before(a,b) then (a,b) else (b,a) }
function Sort(a: Key,b: Key,c: Key,d: Key): seq<Key> {
  var ab := Swap(a,b); var cd := Swap(c,d);
  var lo := Swap(ab.0,cd.0); var hi := Swap(ab.1,cd.1);
  var mid := Swap(lo.1,hi.0); [lo.0,mid.0,mid.1,hi.1]
}
function Names(s: seq<Key>): seq<string> { seq(|s|, i requires 0 <= i < |s| => Name(s[i].index)) }
function Keys(a: real,b: real,c: real,d: real): seq<Key> { [Key(0,a),Key(1,b),Key(2,c),Key(3,d)] }
function Order(s: seq<Key>): seq<Key> { if |s| == 4 then Sort(s[0],s[1],s[2],s[3]) else [] }
predicate Bounds(p: J,v: real,t: real,n: J -> Opt<real>,f: real -> real) {
  1.0e-100 <= t <= 1.0e50 && v <= 1.0e50 &&
  absRates(p,n) && Abs(Discount(p,t,n,f)) >= 1.0e-100
}
predicate absRates(p: J,n: J -> Opt<real>) {
  forall k | k in {"forfaiting_discount_rate_pct","forfaiting_arrangement_fee_pct","factoring_advance_rate_pct","factoring_service_fee_pct","factoring_finance_charge_pct","nr_factoring_advance_rate_pct","nr_factoring_service_fee_pct","nr_factoring_finance_charge_pct","id_advance_rate_pct","id_discount_charge_pct","id_service_fee_pct"} :: Abs(Read(p,k,n)) <= 1.0e30
}
function CK(p: J,v: real,t: real,n: J -> Opt<real>,f: real -> real): seq<Key> {
  Keys(Cost(v,A(p,0,v,t,n,f),t,f),Cost(v,A(p,1,v,t,n,f),t,f),Cost(v,A(p,2,v,t,n,f),t,f),Cost(v,A(p,3,v,t,n,f),t,f))
}
function PK(p: J,v: real,t: real,n: J -> Opt<real>,f: real -> real): seq<Key> { Keys(-A(p,0,v,t,n,f),-A(p,1,v,t,n,f),-A(p,2,v,t,n,f),-A(p,3,v,t,n,f)) }
method {:isolate_assertions} TwinCompute(p: J, n: J -> Opt<real>, f: real -> real) returns (o: Result)
  ensures o.InvoiceError? <==> Read(p,"invoice_value",n) <= 0.0
  ensures o.TenorError? <==> Read(p,"invoice_value",n) > 0.0 && Read(p,"tenor_days",n) <= 0.0
  ensures o.Outside? <==> Read(p,"invoice_value",n) > 0.0 && Read(p,"tenor_days",n) > 0.0 && !Bounds(p,Read(p,"invoice_value",n),Read(p,"tenor_days",n),n,f)
  ensures o.Done? ==> o.d.portfolio.face_value == Read(p,"invoice_value",n)
  ensures o.Done? ==> o.d.portfolio.tenor_days == Read(p,"tenor_days",n)
  ensures o.Done? ==> o.d.portfolio.currency == Text(p,"currency","USD")
  ensures o.Done? ==> o.d.portfolio.obligor_quality == Text(p,"obligor_quality","sub_ig")
  ensures o.Done? ==> o.d.portfolio.num_debtors == Text(p,"num_debtors","mid")
  ensures o.Done? ==> o.d.results.forfaiting.net_proceeds == Round(A(p,0,Read(p,"invoice_value",n),Read(p,"tenor_days",n),n,f))
  ensures o.Done? ==> o.d.results.forfaiting.effective_annual_cost_pct == CostDisplay(Cost(Read(p,"invoice_value",n),A(p,0,Read(p,"invoice_value",n),Read(p,"tenor_days",n),n,f),Read(p,"tenor_days",n),f),f)
  ensures o.Done? ==> o.d.results.forfaiting.recourse == "non-recourse"
  ensures o.Done? ==> o.d.results.factoring_recourse.net_proceeds == Round(A(p,1,Read(p,"invoice_value",n),Read(p,"tenor_days",n),n,f))
  ensures o.Done? ==> o.d.results.factoring_recourse.effective_annual_cost_pct == CostDisplay(Cost(Read(p,"invoice_value",n),A(p,1,Read(p,"invoice_value",n),Read(p,"tenor_days",n),n,f),Read(p,"tenor_days",n),f),f)
  ensures o.Done? ==> o.d.results.factoring_recourse.recourse == "with-recourse"
  ensures o.Done? ==> o.d.results.factoring_non_recourse.net_proceeds == Round(A(p,2,Read(p,"invoice_value",n),Read(p,"tenor_days",n),n,f))
  ensures o.Done? ==> o.d.results.factoring_non_recourse.effective_annual_cost_pct == CostDisplay(Cost(Read(p,"invoice_value",n),A(p,2,Read(p,"invoice_value",n),Read(p,"tenor_days",n),n,f),Read(p,"tenor_days",n),f),f)
  ensures o.Done? ==> o.d.results.factoring_non_recourse.recourse == "non-recourse"
  ensures o.Done? ==> o.d.results.invoice_discounting.net_proceeds == Round(A(p,3,Read(p,"invoice_value",n),Read(p,"tenor_days",n),n,f))
  ensures o.Done? ==> o.d.results.invoice_discounting.effective_annual_cost_pct == CostDisplay(Cost(Read(p,"invoice_value",n),A(p,3,Read(p,"invoice_value",n),Read(p,"tenor_days",n),n,f),Read(p,"tenor_days",n),f),f)
  ensures o.Done? ==> o.d.results.invoice_discounting.recourse == "with-recourse"
  ensures o.Done? ==> o.d.cost_ranking == Names(Order(CK(p,Read(p,"invoice_value",n),Read(p,"tenor_days",n),n,f)))
  ensures o.Done? ==> |o.d.cost_ranking| > 0 && o.d.cheapest_instrument == o.d.cost_ranking[0]
  ensures o.Done? ==> var ranked := Names(Order(PK(p,Read(p,"invoice_value",n),Read(p,"tenor_days",n),n,f))); |ranked| > 0 && o.d.highest_proceeds_instrument == ranked[0]
{
  var v := Read(p,"invoice_value",n);
  if v <= 0.0 { return InvoiceError; }
  var t := Read(p,"tenor_days",n);
  if t <= 0.0 { return TenorError; }
  if !Bounds(p,v,t,n,f) { return Outside; }
  var pf := Portfolio(v,t,Text(p,"currency","USD"),Text(p,"obligor_quality","sub_ig"),Text(p,"num_debtors","mid"));
  var x := A(p,0,v,t,n,f); var y := A(p,1,v,t,n,f); var z := A(p,2,v,t,n,f); var w := A(p,3,v,t,n,f);
  var cx := Cost(v,x,t,f); var cy := Cost(v,y,t,f); var cz := Cost(v,z,t,f); var cw := Cost(v,w,t,f);
  var rows := Rows(Row(Round(x),CostDisplay(cx,f),Recourse(0)),Row(Round(y),CostDisplay(cy,f),Recourse(1)),
                   Row(Round(z),CostDisplay(cz,f),Recourse(2)),Row(Round(w),CostDisplay(cw,f),Recourse(3)));
  var order := Names(Order(Keys(cx,cy,cz,cw)));
  var proceeds := Names(Order(Keys(-x,-y,-z,-w)));
  o := Done(Payload(pf,rows,order[0],proceeds[0],order));
}
function Id(x: real): real { x }
lemma ExampleDisplay()
  ensures Round(2.5) == 3 && Round(-2.5) == -2
  ensures CostDisplay(1.125,Id) == 1.13
{
  reveal Mul();
  reveal Div();
}
lemma ExampleOrder()
  ensures Sort(Key(0,3.0),Key(1,1.0),Key(2,3.0),Key(3,2.0)) == [Key(1,1.0),Key(3,2.0),Key(0,3.0),Key(2,3.0)]
{
}
lemma OrderedPair(a: Key,b: Key)
  ensures Before(Swap(a,b).0,Swap(a,b).1)
  ensures Swap(a,b) == (a,b) || Swap(a,b) == (b,a)
{
}
lemma Transitive(a: Key,b: Key,c: Key)
  requires Before(a,b) && Before(b,c)
  ensures Before(a,c)
{
}
lemma {:isolate_assertions} OrderRule(a: Key,b: Key,c: Key,d: Key)
  ensures var x := Sort(a,b,c,d); |x| == 4 && Before(x[0],x[1]) && Before(x[1],x[2]) && Before(x[2],x[3])
{
  var ab := Swap(a,b); var cd := Swap(c,d);
  var lo := Swap(ab.0,cd.0); var hi := Swap(ab.1,cd.1);
  OrderedPair(a,b); OrderedPair(c,d); OrderedPair(ab.0,cd.0); OrderedPair(ab.1,cd.1);
  Transitive(lo.0,ab.0,ab.1); Transitive(lo.0,cd.0,cd.1);
  Transitive(ab.0,ab.1,hi.1); Transitive(cd.0,cd.1,hi.1);
  var mid := Swap(lo.1,hi.0);
  OrderedPair(lo.1,hi.0);
  assert Before(lo.0,mid.0) && Before(mid.1,hi.1);
}
function ReadSample(j: J): Opt<real> { if j.JNum? then Some(j.r) else Nil }
lemma ExampleArithmetic()
  ensures Cost(10.0,5.0,365.0,Id) == 100.0
  ensures Cost(0.000000002,0.000000001,365.0,Id) == 100.0
  ensures Advance(100.0,365.0,0.8,0.01,0.1,Id) == 71.0
  ensures F(101.0,JO(["forfaiting_discount_rate_pct"],map["forfaiting_discount_rate_pct" := JNum(1.0)]),360.0,ReadSample,Id) == 100.0
{
  reveal Mul();
  reveal Div();
}

method AssertSpec(p: J, n: J -> Opt<real>, f: real -> real)
{
  hide *;
  var o := TwinCompute(p, n, f);
  assert o.InvoiceError? <==> Read(p,"invoice_value",n) <= 0.0;
  assert o.TenorError? <==> Read(p,"invoice_value",n) > 0.0 && Read(p,"tenor_days",n) <= 0.0;
  assert o.Outside? <==> Read(p,"invoice_value",n) > 0.0 && Read(p,"tenor_days",n) > 0.0 && !Bounds(p,Read(p,"invoice_value",n),Read(p,"tenor_days",n),n,f);
  assert o.Done? ==> o.d.portfolio.face_value == Read(p,"invoice_value",n);
  assert o.Done? ==> o.d.portfolio.tenor_days == Read(p,"tenor_days",n);
  assert o.Done? ==> o.d.portfolio.currency == Text(p,"currency","USD");
  assert o.Done? ==> o.d.portfolio.obligor_quality == Text(p,"obligor_quality","sub_ig");
  assert o.Done? ==> o.d.portfolio.num_debtors == Text(p,"num_debtors","mid");
  assert o.Done? ==> o.d.results.forfaiting.net_proceeds == Round(A(p,0,Read(p,"invoice_value",n),Read(p,"tenor_days",n),n,f));
  assert o.Done? ==> o.d.results.forfaiting.effective_annual_cost_pct == CostDisplay(Cost(Read(p,"invoice_value",n),A(p,0,Read(p,"invoice_value",n),Read(p,"tenor_days",n),n,f),Read(p,"tenor_days",n),f),f);
  assert o.Done? ==> o.d.results.forfaiting.recourse == "non-recourse";
  assert o.Done? ==> o.d.results.factoring_recourse.net_proceeds == Round(A(p,1,Read(p,"invoice_value",n),Read(p,"tenor_days",n),n,f));
  assert o.Done? ==> o.d.results.factoring_recourse.effective_annual_cost_pct == CostDisplay(Cost(Read(p,"invoice_value",n),A(p,1,Read(p,"invoice_value",n),Read(p,"tenor_days",n),n,f),Read(p,"tenor_days",n),f),f);
  assert o.Done? ==> o.d.results.factoring_recourse.recourse == "with-recourse";
  assert o.Done? ==> o.d.results.factoring_non_recourse.net_proceeds == Round(A(p,2,Read(p,"invoice_value",n),Read(p,"tenor_days",n),n,f));
  assert o.Done? ==> o.d.results.factoring_non_recourse.effective_annual_cost_pct == CostDisplay(Cost(Read(p,"invoice_value",n),A(p,2,Read(p,"invoice_value",n),Read(p,"tenor_days",n),n,f),Read(p,"tenor_days",n),f),f);
  assert o.Done? ==> o.d.results.factoring_non_recourse.recourse == "non-recourse";
  assert o.Done? ==> o.d.results.invoice_discounting.net_proceeds == Round(A(p,3,Read(p,"invoice_value",n),Read(p,"tenor_days",n),n,f));
  assert o.Done? ==> o.d.results.invoice_discounting.effective_annual_cost_pct == CostDisplay(Cost(Read(p,"invoice_value",n),A(p,3,Read(p,"invoice_value",n),Read(p,"tenor_days",n),n,f),Read(p,"tenor_days",n),f),f);
  assert o.Done? ==> o.d.results.invoice_discounting.recourse == "with-recourse";
  assert o.Done? ==> o.d.cost_ranking == Names(Order(CK(p,Read(p,"invoice_value",n),Read(p,"tenor_days",n),n,f)));
  assert o.Done? ==> |o.d.cost_ranking| > 0 && o.d.cheapest_instrument == o.d.cost_ranking[0];
  assert o.Done? ==> var ranked := Names(Order(PK(p,Read(p,"invoice_value",n),Read(p,"tenor_days",n),n,f))); |ranked| > 0 && o.d.highest_proceeds_instrument == ranked[0];
}
