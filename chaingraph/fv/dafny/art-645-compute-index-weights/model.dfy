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
function N(j: J): J { if j.JU? then JN else j }
predicate Truth(v: J) {
  !v.JU? && !v.JN? && !v.JNaN? && (!v.JB? || v.b) && (!v.JNum? || v.r != 0.0) && (!v.JS? || |v.s| > 0)
}
function List(p: J): seq<J> { var x := Get(p,"inputs"); if x.JA? then x.a else [] }
function Key(p: J): J { N(Get(p,"weighting_methodology")) }
predicate Known(m: J) {
  m == JS("market-cap") || m == JS("float-adjusted-market-cap") || m == JS("equal-weight") || m == JS("price-weight") || m == JS("factor-tilted")
}
function Num(j: J): Opt<real> { if j.JNum? then Some(j.r) else Nil }
function Basis(m: J, row: J, fl: real -> real): Opt<real> {
  var cap := Num(Get(row,"market_cap")); var f := Num(Get(row,"float_factor"));
  if m == JS("market-cap") then cap
  else if m == JS("float-adjusted-market-cap") then (if cap.Some? && f.Some? then Some(fl(Mul(cap.x,f.x))) else Nil)
  else if m == JS("equal-weight") then Some(1.0)
  else if m == JS("price-weight") then Num(Get(row,"price"))
  else if m == JS("factor-tilted") then Num(Get(row,"factor_score")) else Nil
}
function Bases(m: J, rows: seq<J>, fl: real -> real): seq<Opt<real>> {
  seq(|rows|, i requires 0 <= i < |rows| => Basis(m,rows[i],fl))
}
function Missing(vs: seq<Opt<real>>, n: nat): nat
  requires n <= |vs|
  decreases |vs|-n
{
  if n == |vs| then 0 else (if vs[n].Nil? then 1 else 0) + Missing(vs,n+1)
}
function Read(v: Opt<real>): real { if v.Some? then v.x else 0.0 }
function Sum(vs: seq<Opt<real>>, n: nat, acc: real, fl: real -> real): real
  requires n <= |vs|
  decreases |vs|-n
{
  if n == |vs| then acc else Sum(vs,n+1,fl(acc + Read(vs[n])),fl)
}
function Qty(x: Opt<real>, total: real, fl: real -> real): real
  requires total != 0.0
{ fl(Div(Read(x),total)) }
datatype Row = Row(security_id: J, weight: real)
function Weights(rows: seq<J>, vs: seq<Opt<real>>, total: real, fl: real -> real): seq<Row>
  requires |rows| == |vs| && total != 0.0
{
  seq(|rows|, i requires 0 <= i < |rows| => Row(N(Get(rows[i],"security_id")),Qty(vs[i],total,fl)))
}
function WeightSum(rs: seq<Row>, n: nat, acc: real, fl: real -> real): real
  requires n <= |rs|
  decreases |rs|-n
{
  if n == |rs| then acc else WeightSum(rs,n+1,fl(acc + rs[n].weight),fl)
}
datatype Ref = Ref(execution_hash: J, tool_id: J)
function RefOf(p: J): Opt<Ref> {
  var x := Get(p,"constituents_ref"); var h := Get(x,"execution_hash");
  if Truth(h) then Some(Ref(h,N(Get(x,"tool_id")))) else Nil
}
predicate TooLarge(x: J) { x.JNum? && Abs(x.r) > 1.0e70 }
opaque predicate OutsideDomain(rows: seq<J>) {
  |rows| > 128 || exists i :: 0 <= i < |rows| && (TooLarge(Get(rows[i],"market_cap")) || TooLarge(Get(rows[i],"float_factor")) || TooLarge(Get(rows[i],"price")) || TooLarge(Get(rows[i],"factor_score")))
}
function HeadError(id: J, date: J, m: J, rows: seq<J>): Opt<string> {
  if !Truth(id) then Some("index_id is required.")
  else if !Truth(date) then Some("as_of_date is required.")
  else if !Known(m) then Some("weighting_methodology must be one of market-cap, float-adjusted-market-cap, equal-weight, price-weight, factor-tilted.")
  else if |rows| == 0 then Some("inputs must be a non-empty array.")
  else Nil
}
function MissingText(m: J, n: nat, show: nat -> string): string {
  show(n) + " input row(s) are missing the field required by weighting_methodology=\"" + (if m.JS? then m.s else "") + "\"."
}
datatype Out = Out(index_id: J, as_of_date: J, structural_error: Opt<string>, weighting_methodology: J,
  constituents_ref: Opt<Ref>, weights: seq<Row>, weight_sum_check: Opt<real>, weight_sum_within_tolerance: Opt<bool>)
datatype Result = Outside | Done(d: Out)

opaque predicate TinyPositive(p: J, fl: real -> real) {
  var rows := List(p); var m := Key(p);
  if !HeadError(N(Get(p,"index_id")),N(Get(p,"as_of_date")),m,rows).Nil? then false else
  var vs := Bases(m,rows,fl); var b := Sum(vs,0,0.0,fl);
  Missing(vs,0) == 0 && 0.0 < b < 1.0e-150
}
method TwinCompute(p: J, show: nat -> string, fl: real -> real) returns (o: Result)
  ensures o.Outside? <==> OutsideDomain(List(p)) || TinyPositive(p,fl)
  ensures o.Done? ==> (o.d.index_id == N(Get(p,"index_id")) && o.d.as_of_date == N(Get(p,"as_of_date")) && o.d.weighting_methodology == Key(p))
  ensures o.Done? ==> (!Truth(N(Get(p,"index_id"))) ==> o.d.structural_error == Some("index_id is required."))
  ensures o.Done? ==> (Truth(N(Get(p,"index_id"))) && !Truth(N(Get(p,"as_of_date"))) ==> o.d.structural_error == Some("as_of_date is required."))
  ensures o.Done? ==> (Truth(N(Get(p,"index_id"))) && Truth(N(Get(p,"as_of_date"))) && !Known(Key(p)) ==> o.d.structural_error == Some("weighting_methodology must be one of market-cap, float-adjusted-market-cap, equal-weight, price-weight, factor-tilted."))
  ensures o.Done? ==> (Truth(N(Get(p,"index_id"))) && Truth(N(Get(p,"as_of_date"))) && Known(Key(p)) && |List(p)| == 0 ==> o.d.structural_error == Some("inputs must be a non-empty array."))
  ensures o.Done? ==> (HeadError(N(Get(p,"index_id")),N(Get(p,"as_of_date")),Key(p),List(p)).Nil? && Missing(Bases(Key(p),List(p),fl),0) > 0 ==> o.d.structural_error == Some(MissingText(Key(p),Missing(Bases(Key(p),List(p),fl),0),show)))
  ensures o.Done? ==> (HeadError(N(Get(p,"index_id")),N(Get(p,"as_of_date")),Key(p),List(p)).Nil? && Missing(Bases(Key(p),List(p),fl),0) == 0 && Sum(Bases(Key(p),List(p),fl),0,0.0,fl) <= 0.0 ==> o.d.structural_error == Some("the sum of weighting-basis values must be strictly positive."))
  ensures o.Done? ==> (HeadError(N(Get(p,"index_id")),N(Get(p,"as_of_date")),Key(p),List(p)).Nil? && Missing(Bases(Key(p),List(p),fl),0) == 0 && Sum(Bases(Key(p),List(p),fl),0,0.0,fl) > 0.0 ==> o.d.structural_error.Nil?)
  ensures o.Done? ==> (o.d.structural_error.Some? ==> o.d.weights == [] && o.d.weight_sum_check.Nil? && o.d.weight_sum_within_tolerance.Nil?)
  ensures o.Done? ==> (o.d.structural_error.Nil? ==> |o.d.weights| == |List(p)|)
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.weights| && i < |List(p)| ==> o.d.weights[i].security_id == N(Get(List(p)[i],"security_id")))
  ensures o.Done? ==> (o.d.structural_error.Nil? && Sum(Bases(Key(p),List(p),fl),0,0.0,fl) > 0.0 ==> (forall i :: 0 <= i < |o.d.weights| && i < |Bases(Key(p),List(p),fl)| ==> o.d.weights[i].weight == fl(Div(Read(Bases(Key(p),List(p),fl)[i]),Sum(Bases(Key(p),List(p),fl),0,0.0,fl)))))
  ensures o.Done? ==> (o.d.structural_error.Nil? ==> o.d.weight_sum_check == Some(WeightSum(o.d.weights,0,0.0,fl)))
  ensures o.Done? ==> (o.d.structural_error.Nil? && o.d.weight_sum_check.Some? ==> o.d.weight_sum_within_tolerance == Some(Abs(fl(o.d.weight_sum_check.x - 1.0)) <= fl(0.000000001)))
  ensures o.Done? ==> (o.d.constituents_ref == (if Truth(Get(Get(p,"constituents_ref"),"execution_hash")) then Some(Ref(Get(Get(p,"constituents_ref"),"execution_hash"),N(Get(Get(p,"constituents_ref"),"tool_id")))) else Nil))
{
  var rows := List(p);
  if OutsideDomain(rows) || TinyPositive(p,fl) { return Outside; }
  var id := N(Get(p,"index_id")); var date := N(Get(p,"as_of_date")); var m := Key(p);
  var err := HeadError(id,date,m,rows);
  var rs: seq<Row> := []; var sum: Opt<real> := Nil; var ok: Opt<bool> := Nil;
  if err.Nil? {
    var vs := Bases(m,rows,fl);
    var missing := Missing(vs,0);
    var total := Sum(vs,0,0.0,fl);
    if missing > 0 {
      err := Some(MissingText(m,missing,show));
    } else if total <= 0.0 {
      err := Some("the sum of weighting-basis values must be strictly positive.");
    } else {
      rs := Weights(rows,vs,total,fl);
      var w := WeightSum(rs,0,0.0,fl);
      sum := Some(w);
      ok := Some(Abs(fl(w - 1.0)) <= fl(0.000000001));
    }
  }
  o := Done(Out(id,date,err,m,RefOf(p),rs,sum,ok));
}
function Id(x: real): real { x }
lemma ExampleBases(row: J)
  ensures Basis(JS("market-cap"),row,Id) == Num(Get(row,"market_cap"))
  ensures Basis(JS("price-weight"),row,Id) == Num(Get(row,"price"))
  ensures Basis(JS("factor-tilted"),row,Id) == Num(Get(row,"factor_score"))
  ensures Basis(JS("equal-weight"),row,Id) == Some(1.0)
  ensures Basis(JS("float-adjusted-market-cap"),row,Id) == (var a := Num(Get(row,"market_cap")); var b := Num(Get(row,"float_factor")); if a.Some? && b.Some? then Some(Mul(a.x,b.x)) else Nil)
{
}
lemma ExampleAccumulators()
  ensures Missing([Some(10.0),Nil],0) == 1
  ensures Sum([Some(10.0),Nil,Some(-3.0)],0,0.0,Id) == 7.0
  ensures WeightSum([Row(JN,0.5),Row(JN,0.25)],0,0.0,Id) == 0.75
{
  var v := [Some(10.0),Nil,Some(-3.0)];
  assert Sum(v,2,10.0,Id) == 7.0;
  assert Sum(v,1,10.0,Id) == 7.0;
  var w := [Row(JN,0.5),Row(JN,0.25)];
  assert WeightSum(w,2,0.75,Id) == 0.75;
}

method AssertSpec(p: J, show: nat -> string, fl: real -> real)
{
  hide *;
  var o := TwinCompute(p, show, fl);
  assert o.Outside? <==> OutsideDomain(List(p)) || TinyPositive(p,fl);
  assert o.Done? ==> (o.d.index_id == N(Get(p,"index_id")) && o.d.as_of_date == N(Get(p,"as_of_date")) && o.d.weighting_methodology == Key(p));
  assert o.Done? ==> (!Truth(N(Get(p,"index_id"))) ==> o.d.structural_error == Some("index_id is required."));
  assert o.Done? ==> (Truth(N(Get(p,"index_id"))) && !Truth(N(Get(p,"as_of_date"))) ==> o.d.structural_error == Some("as_of_date is required."));
  assert o.Done? ==> (Truth(N(Get(p,"index_id"))) && Truth(N(Get(p,"as_of_date"))) && !Known(Key(p)) ==> o.d.structural_error == Some("weighting_methodology must be one of market-cap, float-adjusted-market-cap, equal-weight, price-weight, factor-tilted."));
  assert o.Done? ==> (Truth(N(Get(p,"index_id"))) && Truth(N(Get(p,"as_of_date"))) && Known(Key(p)) && |List(p)| == 0 ==> o.d.structural_error == Some("inputs must be a non-empty array."));
  assert o.Done? ==> (HeadError(N(Get(p,"index_id")),N(Get(p,"as_of_date")),Key(p),List(p)).Nil? && Missing(Bases(Key(p),List(p),fl),0) > 0 ==> o.d.structural_error == Some(MissingText(Key(p),Missing(Bases(Key(p),List(p),fl),0),show)));
  assert o.Done? ==> (HeadError(N(Get(p,"index_id")),N(Get(p,"as_of_date")),Key(p),List(p)).Nil? && Missing(Bases(Key(p),List(p),fl),0) == 0 && Sum(Bases(Key(p),List(p),fl),0,0.0,fl) <= 0.0 ==> o.d.structural_error == Some("the sum of weighting-basis values must be strictly positive."));
  assert o.Done? ==> (HeadError(N(Get(p,"index_id")),N(Get(p,"as_of_date")),Key(p),List(p)).Nil? && Missing(Bases(Key(p),List(p),fl),0) == 0 && Sum(Bases(Key(p),List(p),fl),0,0.0,fl) > 0.0 ==> o.d.structural_error.Nil?);
  assert o.Done? ==> (o.d.structural_error.Some? ==> o.d.weights == [] && o.d.weight_sum_check.Nil? && o.d.weight_sum_within_tolerance.Nil?);
  assert o.Done? ==> (o.d.structural_error.Nil? ==> |o.d.weights| == |List(p)|);
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.weights| && i < |List(p)| ==> o.d.weights[i].security_id == N(Get(List(p)[i],"security_id")));
  assert o.Done? ==> (o.d.structural_error.Nil? && Sum(Bases(Key(p),List(p),fl),0,0.0,fl) > 0.0 ==> (forall i :: 0 <= i < |o.d.weights| && i < |Bases(Key(p),List(p),fl)| ==> o.d.weights[i].weight == fl(Div(Read(Bases(Key(p),List(p),fl)[i]),Sum(Bases(Key(p),List(p),fl),0,0.0,fl)))));
  assert o.Done? ==> (o.d.structural_error.Nil? ==> o.d.weight_sum_check == Some(WeightSum(o.d.weights,0,0.0,fl)));
  assert o.Done? ==> (o.d.structural_error.Nil? && o.d.weight_sum_check.Some? ==> o.d.weight_sum_within_tolerance == Some(Abs(fl(o.d.weight_sum_check.x - 1.0)) <= fl(0.000000001)));
  assert o.Done? ==> (o.d.constituents_ref == (if Truth(Get(Get(p,"constituents_ref"),"execution_hash")) then Some(Ref(Get(Get(p,"constituents_ref"),"execution_hash"),N(Get(Get(p,"constituents_ref"),"tool_id")))) else Nil));
}
