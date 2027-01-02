datatype Opt<T> = Nil | Some(x: T)
// A JSON value. JU is JavaScript undefined (a missing key).
datatype J = JU | JN | JB(b: bool) | JNum(r: real) | JS(s: string) | JA(a: seq<J>) | JO(keys: seq<string>, v: map<string, J>)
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
function Num(v: J, fallback: real, number: J -> Opt<real>): real {
  var n := number(v);
  if n.Some? then n.x else fallback
}
predicate Given(j: J) { !j.JU? && !j.JN? }
function RN(x: real): int { (x + 0.5).Floor }
function Cents(x: real, fl: real -> real): int { RN(fl(x*100.0)) }
function Cash(c: int, fl: real -> real): real { fl(c as real / 100.0) }
function Round(x: real, fl: real -> real): real { Cash(Cents(x,fl),fl) }
function Principal(p: J, number: J -> Opt<real>): real { Num(Get(p,"principal"),0.0,number) }
function Plans(p: J): seq<J> { if Get(p,"plans").JA? then Get(p,"plans").a else [] }
function NumInst(v: J, number: J -> Opt<real>): int { RN(Num(Get(v,"num_instalments"),0.0,number)) }
function Ppy(c: J): nat { if c == JS("weekly") then 52 else if c == JS("biweekly") then 26 else if c == JS("monthly") then 12 else 0 }
function Apr(v: J, number: J -> Opt<real>): real { var a := Get(v,"apr_pct"); Num(if Given(a) then a else Get(v,"stated_apr_pct"),0.0,number) }
function Amt(v: J, k: string, number: J -> Opt<real>): real { Num(Get(v,k),0.0,number) }
function Explicit(): seq<string> { ["num_instalments","cadence","stated_apr_pct","apr_pct","upfront_fee","per_instalment_fee","instalment_amount","instalments","down_payment","first_instalment_at_purchase"] }
predicate AnyExplicit(v: J) { exists k :: k in Explicit() && Given(Get(v,k)) }
function Preset(p: J, fl: real -> real): J {
  if p == JS("paypal_pay_in_4") then JO(["num_instalments", "cadence", "stated_apr_pct", "upfront_fee", "per_instalment_fee", "first_instalment_at_purchase"], map["num_instalments" := JNum(4.0), "cadence" := JS("biweekly"), "stated_apr_pct" := JNum(0.0), "upfront_fee" := JNum(0.0), "per_instalment_fee" := JNum(0.0), "first_instalment_at_purchase" := JB(true)]) else
  if p == JS("klarna_pay_in_4") then JO(["num_instalments", "cadence", "stated_apr_pct", "upfront_fee", "per_instalment_fee", "first_instalment_at_purchase"], map["num_instalments" := JNum(4.0), "cadence" := JS("biweekly"), "stated_apr_pct" := JNum(0.0), "upfront_fee" := JNum(0.0), "per_instalment_fee" := JNum(0.0), "first_instalment_at_purchase" := JB(true)]) else
  if p == JS("klarna_service_fee_example") then JO(["num_instalments", "cadence", "stated_apr_pct", "upfront_fee", "per_instalment_fee", "first_instalment_at_purchase", "instalments"], map["num_instalments" := JNum(4.0), "cadence" := JS("biweekly"), "stated_apr_pct" := JNum(fl(35.68)), "upfront_fee" := JNum(fl(4.99)), "per_instalment_fee" := JNum(0.0), "first_instalment_at_purchase" := JB(true), "instalments" := JA([JNum(62.0), JNum(62.0), JNum(62.0), JNum(62.0)])]) else
  if p == JS("afterpay_pay_in_4") then JO(["num_instalments", "cadence", "stated_apr_pct", "upfront_fee", "per_instalment_fee", "first_instalment_at_purchase"], map["num_instalments" := JNum(4.0), "cadence" := JS("biweekly"), "stated_apr_pct" := JNum(0.0), "upfront_fee" := JNum(0.0), "per_instalment_fee" := JNum(0.0), "first_instalment_at_purchase" := JB(true)]) else
  if p == JS("afterpay_finance_fee_example") then JO(["num_instalments", "cadence", "stated_apr_pct", "upfront_fee", "per_instalment_fee", "first_instalment_at_purchase", "instalments"], map["num_instalments" := JNum(4.0), "cadence" := JS("biweekly"), "stated_apr_pct" := JNum(36.0), "upfront_fee" := JNum(0.0), "per_instalment_fee" := JNum(0.0), "first_instalment_at_purchase" := JB(true), "instalments" := JA([JNum(fl(27.5)), JNum(fl(28.26)), JNum(fl(28.26)), JNum(fl(28.26))])]) else
  if p == JS("affirm_pay_in_4_example") then JO(["num_instalments", "cadence", "stated_apr_pct", "upfront_fee", "per_instalment_fee", "first_instalment_at_purchase", "instalments"], map["num_instalments" := JNum(4.0), "cadence" := JS("biweekly"), "stated_apr_pct" := JNum(0.0), "upfront_fee" := JNum(0.0), "per_instalment_fee" := JNum(0.0), "first_instalment_at_purchase" := JB(true), "instalments" := JA([JNum(100.0), JNum(100.0), JNum(100.0), JNum(100.0)])]) else
  if p == JS("affirm_monthly_example") then JO(["num_instalments", "cadence", "stated_apr_pct", "upfront_fee", "per_instalment_fee", "first_instalment_at_purchase", "down_payment", "instalment_amount"], map["num_instalments" := JNum(12.0), "cadence" := JS("monthly"), "stated_apr_pct" := JNum(15.0), "upfront_fee" := JNum(0.0), "per_instalment_fee" := JNum(0.0), "first_instalment_at_purchase" := JB(false), "down_payment" := JNum(80.0), "instalment_amount" := JNum(fl(28.88))]) else
  JU
}
function Settings(v: J, fl: real -> real): J { if Given(Get(v,"preset")) then Preset(Get(v,"preset"),fl) else v }
predicate ValidAmount(v: J, number: J -> Opt<real>) { 0.0 < Num(v,0.0,number) <= 1000000.0 }
function Resolve(v: J, number: J -> Opt<real>, fl: real -> real): Opt<string>
{
  var pres := Given(Get(v,"preset"));
  var explicit := AnyExplicit(v);
  var w := Settings(v,fl);
  var n := NumInst(w,number);
  var a := Apr(w,number);
  var sched := Get(w,"instalments");
  var fixedAmount := Get(w,"instalment_amount");
  if !v.JO? then Some("REFUSED_MALFORMED_PLAN") else
  if pres && explicit then Some("REFUSED_PRESET_AND_EXPLICIT") else
  if !pres && !explicit then Some("REFUSED_EMPTY_PLAN") else
  if pres && w.JU? then Some("REFUSED_UNKNOWN_PRESET") else
  if n < 1 || n > 156 then Some("REFUSED_INVALID_NUM_INSTALMENTS") else
  if Ppy(Get(w,"cadence")) == 0 then Some("REFUSED_UNKNOWN_CADENCE") else
  if a < 0.0 || a > 100.0 then Some("REFUSED_INVALID_APR") else
  if !(0.0 <= Amt(w,"upfront_fee",number) <= 100000.0 && 0.0 <= Amt(w,"per_instalment_fee",number) <= 100000.0 && 0.0 <= Amt(w,"down_payment",number) <= 1000000.0) then Some("REFUSED_INVALID_FEE") else
  if sched.JA? then (if |sched.a| != n || (exists i :: 0 <= i < |sched.a| && !ValidAmount(sched.a[i],number)) then Some("REFUSED_INVALID_INSTALMENTS") else Nil) else
  if Given(fixedAmount) then (if !ValidAmount(fixedAmount,number) then Some("REFUSED_INVALID_INSTALMENT_AMOUNT") else Nil) else
  if a > 0.0 then Some("REFUSED_INSTALMENT_AMOUNT_REQUIRED") else Nil
}
function FirstError(ps: seq<J>, number: J -> Opt<real>, fl: real -> real): Opt<string>
  decreases |ps|
{
  if |ps| == 0 then Nil else (
    var r := Resolve(ps[0],number,fl);
    if r.Some? then r else FirstError(ps[1..],number,fl))
}
function Slot(v: J, pc: int, n: nat, j: nat, number: J -> Opt<real>, fl: real -> real): real
  requires n > 0 && j < n
{
  var xs := Get(v,"instalments");
  var a := Get(v,"instalment_amount");
  if xs.JA? && j < |xs.a| then Round(Num(xs.a[j],0.0,number),fl)
  else if Given(a) then Round(Num(a,0.0,number),fl)
  else (var base := pc / n; Cash(if j+1 == n then pc-base*(n-1) else base,fl))
}
function SumInst(v: J, pc: int, n: nat, k: nat, f: real, number: J -> Opt<real>, fl: real -> real): int
  requires k <= n
  decreases k
{
  if k == 0 then 0 else SumInst(v,pc,n,k-1,f,number,fl) + Cents(Round(fl(Slot(v,pc,n,k-1,number,fl) + f),fl),fl)
}
datatype Row = Row(plan_index: nat, num_instalments: nat, periods_per_year: nat, first_instalment_at_purchase: bool, total_of_payments: real, fee_component_total: real, finance_charge: real, stated_apr_pct: real)
function Price(v: J, ind: nat, principal: real, number: J -> Opt<real>, fl: real -> real): Row
{
  var w := Settings(v,fl);
  var k := NumInst(w,number);
  var n := if k < 0 then 0 else k;
  var up := Round(Amt(w,"upfront_fee",number),fl);
  var fee := Round(Amt(w,"per_instalment_fee",number),fl);
  var down := Round(Amt(w,"down_payment",number),fl);
  var pc := Cents(principal,fl);
  var tc := SumInst(w,pc,n,n,fee,number,fl) + (if down > 0.0 then Cents(down,fl) else 0) + (if up > 0.0 then Cents(up,fl) else 0);
  Row(ind,n,Ppy(Get(w,"cadence")),Get(w,"first_instalment_at_purchase") == JB(true),Cash(tc,fl),Round(fl(up + fl(Mul(fee,n as real))),fl),Cash(tc-pc,fl),Round(Apr(w,number),fl))
}
function Rows(ps: seq<J>, principal: real, number: J -> Opt<real>, fl: real -> real): seq<Row>
  decreases |ps|
{
  if |ps| == 0 then [] else Rows(ps[..|ps|-1],principal,number,fl) + [Price(ps[|ps|-1],|ps|-1,principal,number,fl)]
}
function Insert(row: Row, rs: seq<Row>, fl: real -> real): seq<Row>
  decreases |rs|
{
  if |rs| == 0 then [row] else (
    var a := Cents(row.total_of_payments,fl); var b := Cents(rs[0].total_of_payments,fl);
    if a < b || (a == b && row.plan_index < rs[0].plan_index) then [row]+rs else [rs[0]]+Insert(row,rs[1..],fl))
}
function Sorted(rs: seq<Row>, fl: real -> real): seq<Row>
  decreases |rs|
{
  if |rs| == 0 then [] else Insert(rs[|rs|-1],Sorted(rs[..|rs|-1],fl),fl)
}
function Indices(rs: seq<Row>): seq<nat>
  decreases |rs|
{
  if |rs| == 0 then [] else [rs[0].plan_index]+Indices(rs[1..])
}
function Lowest(rs: seq<Row>, c: int, fl: real -> real): seq<nat>
  decreases |rs|
{
  if |rs| == 0 then [] else ((if Cents(rs[0].total_of_payments,fl) == c then [rs[0].plan_index] else [])+Lowest(rs[1..],c,fl))
}
datatype Ranks = Ranks(ranked_by_total_of_payments: seq<nat>, lowest_total_of_payments_plans: seq<nat>)
datatype Out = Out(refused: bool, domain_error: J, comparison: J, plans: seq<Row>)
datatype Result = Refused(refused: bool, domain_error: string) | Ready(refused: bool, comparison: Ranks, plans: seq<Row>)
method TwinCompute(p: J, number: J -> Opt<real>, fl: real -> real) returns (o: Result)
  ensures o.Refused? <==> (!(Principal(p,number) > 0.0 && Principal(p,number) <= 1000000.0) || (Given(Get(p,"currency")) && Get(p,"currency") != JS("USD")) || |Plans(p)| < 1 || |Plans(p)| > 8 || FirstError(Plans(p),number,fl).Some?)
  ensures o.Refused? ==> o.refused
  ensures o.Ready? ==> !o.refused
  ensures o.Refused? && (!(Principal(p,number) > 0.0 && Principal(p,number) <= 1000000.0)) ==> o.domain_error == "REFUSED_INVALID_PRINCIPAL"
  ensures o.Refused? && !(!(Principal(p,number) > 0.0 && Principal(p,number) <= 1000000.0)) && ((Given(Get(p,"currency")) && Get(p,"currency") != JS("USD"))) ==> o.domain_error == "REFUSED_INVALID_CURRENCY"
  ensures o.Refused? && !(!(Principal(p,number) > 0.0 && Principal(p,number) <= 1000000.0)) && !((Given(Get(p,"currency")) && Get(p,"currency") != JS("USD"))) && (|Plans(p)| < 1) ==> o.domain_error == "REFUSED_NO_PLANS"
  ensures o.Refused? && !(!(Principal(p,number) > 0.0 && Principal(p,number) <= 1000000.0)) && !((Given(Get(p,"currency")) && Get(p,"currency") != JS("USD"))) && !(|Plans(p)| < 1) && (|Plans(p)| > 8) ==> o.domain_error == "REFUSED_TOO_MANY_PLANS"
  ensures o.Refused? && !(!(Principal(p,number) > 0.0 && Principal(p,number) <= 1000000.0)) && !((Given(Get(p,"currency")) && Get(p,"currency") != JS("USD"))) && !(|Plans(p)| < 1) && !(|Plans(p)| > 8) && FirstError(Plans(p),number,fl).Some? ==> o.domain_error == FirstError(Plans(p),number,fl).x
  ensures o.Ready? ==> o.plans == Rows(Plans(p),Principal(p,number),number,fl)
  ensures o.Ready? ==> o.comparison.ranked_by_total_of_payments == Indices(Sorted(o.plans,fl))
  ensures o.Ready? ==> o.comparison.lowest_total_of_payments_plans == (if |Sorted(o.plans,fl)| == 0 then [] else Lowest(Sorted(o.plans,fl),Cents(Sorted(o.plans,fl)[0].total_of_payments,fl),fl))
{
  var pr := Principal(p,number);
  if !(pr > 0.0 && pr <= 1000000.0) { return Refused(true,"REFUSED_INVALID_PRINCIPAL"); }
  var c := Get(p,"currency");
  if Given(c) && c != JS("USD") { return Refused(true,"REFUSED_INVALID_CURRENCY"); }
  var ps := Plans(p);
  if |ps| < 1 { return Refused(true,"REFUSED_NO_PLANS"); }
  if |ps| > 8 { return Refused(true,"REFUSED_TOO_MANY_PLANS"); }
  var e := FirstError(ps,number,fl);
  if e.Some? { return Refused(true,e.x); }
  var rows := Rows(ps,pr,number,fl);
  var sorted := Sorted(rows,fl);
  var low := if |sorted| == 0 then [] else Lowest(sorted,Cents(sorted[0].total_of_payments,fl),fl);
  o := Ready(false,Ranks(Indices(sorted),low),rows);
}
lemma ExampleCents()
  ensures Cents(1.005,x=>x) == 101 && Round(10.123,x=>x) == 10.12
  ensures Slot(JU,100,3,0,j=>Nil,x=>x) == 0.33 && Slot(JU,100,3,2,j=>Nil,x=>x) == 0.34
  ensures Ppy(JS("weekly")) == 52 && Ppy(JS("biweekly")) == 26 && Ppy(JS("monthly")) == 12
{
}
lemma ExampleOrder()
  ensures Insert(Row(2,1,52,false,0.9,0.0,0.0,0.0), [Row(1,1,52,false,0.9,0.0,0.0,0.0),Row(0,1,52,false,1.0,0.0,0.0,0.0)],x=>x) == [Row(1,1,52,false,0.9,0.0,0.0,0.0),Row(2,1,52,false,0.9,0.0,0.0,0.0),Row(0,1,52,false,1.0,0.0,0.0,0.0)]
  ensures Lowest([Row(0,1,52,false,1.0,0.0,0.0,0.0),Row(1,1,52,false,0.9,0.0,0.0,0.0),Row(2,1,52,false,0.9,0.0,0.0,0.0)],90,x=>x) == [1,2]
{
  assert Cents(0.9,x=>x) == 90;
  assert Cents(1.0,x=>x) == 100;
  var a := Row(0,1,52,false,1.0,0.0,0.0,0.0);
  var b := Row(1,1,52,false,0.9,0.0,0.0,0.0);
  var c := Row(2,1,52,false,0.9,0.0,0.0,0.0);
  assert Sorted([],x=>x) == [];
  assert Insert(a,[],x=>x) == [a];
  assert Sorted([a],x=>x) == [a];
  assert Insert(b,[a],x=>x) == [b,a];
  assert Sorted([a,b],x=>x) == [b,a];
  assert Insert(c,[a],x=>x) == [c,a];
  assert Insert(c,[b,a],x=>x) == [b,c,a];
  assert Lowest([c],90,x=>x) == [2];
  assert Lowest([b,c],90,x=>x) == [1,2];
}
function ExampleNum(j: J): Opt<real> { if j.JNum? then Some(j.r) else Nil }
lemma ExamplePricing()
  ensures Price(JO([],map["num_instalments":=JNum(2.0), "cadence":=JS("weekly"), "down_payment":=JNum(8.0), "upfront_fee":=JNum(3.0), "per_instalment_fee":=JNum(2.0), "first_instalment_at_purchase":=JB(true)]),0,100.0,ExampleNum,x=>x) == Row(0,2,52,true,115.0,7.0,15.0,0.0)
{
  reveal Mul();
  var v := JO([],map["num_instalments":=JNum(2.0), "cadence":=JS("weekly"), "down_payment":=JNum(8.0), "upfront_fee":=JNum(3.0), "per_instalment_fee":=JNum(2.0), "first_instalment_at_purchase":=JB(true)]);
  var n: J -> Opt<real> := ExampleNum;
  assert Slot(v,10000,2,0,n,x=>x) == 50.0 && Slot(v,10000,2,1,n,x=>x) == 50.0;
  assert SumInst(v,10000,2,1,2.0,n,x=>x) == 5200;
  assert SumInst(v,10000,2,2,2.0,n,x=>x) == 10400;
}

method AssertSpec(p: J, number: J -> Opt<real>, fl: real -> real)
{
  hide *;
  var o := TwinCompute(p, number, fl);
  assert o.Refused? <==> (!(Principal(p,number) > 0.0 && Principal(p,number) <= 1000000.0) || (Given(Get(p,"currency")) && Get(p,"currency") != JS("USD")) || |Plans(p)| < 1 || |Plans(p)| > 8 || FirstError(Plans(p),number,fl).Some?);
  assert o.Refused? ==> o.refused;
  assert o.Ready? ==> !o.refused;
  assert o.Refused? && (!(Principal(p,number) > 0.0 && Principal(p,number) <= 1000000.0)) ==> o.domain_error == "REFUSED_INVALID_PRINCIPAL";
  assert o.Refused? && !(!(Principal(p,number) > 0.0 && Principal(p,number) <= 1000000.0)) && ((Given(Get(p,"currency")) && Get(p,"currency") != JS("USD"))) ==> o.domain_error == "REFUSED_INVALID_CURRENCY";
  assert o.Refused? && !(!(Principal(p,number) > 0.0 && Principal(p,number) <= 1000000.0)) && !((Given(Get(p,"currency")) && Get(p,"currency") != JS("USD"))) && (|Plans(p)| < 1) ==> o.domain_error == "REFUSED_NO_PLANS";
  assert o.Refused? && !(!(Principal(p,number) > 0.0 && Principal(p,number) <= 1000000.0)) && !((Given(Get(p,"currency")) && Get(p,"currency") != JS("USD"))) && !(|Plans(p)| < 1) && (|Plans(p)| > 8) ==> o.domain_error == "REFUSED_TOO_MANY_PLANS";
  assert o.Refused? && !(!(Principal(p,number) > 0.0 && Principal(p,number) <= 1000000.0)) && !((Given(Get(p,"currency")) && Get(p,"currency") != JS("USD"))) && !(|Plans(p)| < 1) && !(|Plans(p)| > 8) && FirstError(Plans(p),number,fl).Some? ==> o.domain_error == FirstError(Plans(p),number,fl).x;
  assert o.Ready? ==> o.plans == Rows(Plans(p),Principal(p,number),number,fl);
  assert o.Ready? ==> o.comparison.ranked_by_total_of_payments == Indices(Sorted(o.plans,fl));
  assert o.Ready? ==> o.comparison.lowest_total_of_payments_plans == (if |Sorted(o.plans,fl)| == 0 then [] else Lowest(Sorted(o.plans,fl),Cents(Sorted(o.plans,fl)[0].total_of_payments,fl),fl));
}
