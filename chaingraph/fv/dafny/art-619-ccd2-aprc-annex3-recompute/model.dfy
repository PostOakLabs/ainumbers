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
datatype Flow = Flow(amount: real, t: real)
function List(p: J, k: string): seq<J> { var v := Get(p,k); if v.JA? then v.a else [] }
function N(j: J, num: J -> Opt<real>): real { var r := num(j); if r.Some? then r.x else 0.0 }
function Pos(x: real): real { if x < 0.0 then 0.0 else x }
function Norm(x: J, num: J -> Opt<real>, fl: real -> real): Flow {
  var t := Get(x,"t_years");
  Flow(N(Get(x,"amount"),num), if !t.JN? && !t.JU? then Pos(N(t,num)) else Pos(fl(Pos(N(Get(x,"full_periods"),num)) + Pos(N(Get(x,"fraction"),num)))))
}
function Flows(xs: seq<J>, num: J -> Opt<real>, fl: real -> real): seq<Flow> {
  seq(|xs|, i requires 0 <= i < |xs| => Norm(xs[i],num,fl))
}
function Total(fs: seq<Flow>, fl: real -> real): real
  decreases |fs|
{ if |fs| == 0 then 0.0 else fl(Total(fs[..|fs|-1],fl) + fs[|fs|-1].amount) }
predicate Bounded(fs: seq<Flow>) {
  |fs| <= 512 && forall i :: 0 <= i < |fs| ==> Abs(fs[i].amount) <= 1.0e120
}
function PV(f: Flow, rate: real, pow: (real, real) -> Opt<real>, fl: real -> real): Opt<real> {
  var base := fl(1.0 + rate);
  if base <= 0.0 then Nil else
  var den := pow(base,f.t);
  if den.Nil? || den.x == 0.0 then Nil else Some(fl(Div(f.amount,den.x)))
}
function PVSum(fs: seq<Flow>, rate: real, pow: (real, real) -> Opt<real>, fl: real -> real): Opt<real>
  decreases |fs|
{
  if |fs| == 0 then Some(0.0) else
  var a := PVSum(fs[..|fs|-1],rate,pow,fl); var v := PV(fs[|fs|-1],rate,pow,fl);
  if a.Nil? || v.Nil? then Nil else Some(fl(a.x + v.x))
}
function Residual(d: seq<Flow>, r: seq<Flow>, rate: real, pow: (real, real) -> Opt<real>, fl: real -> real): Opt<real> {
  var a := PVSum(r,rate,pow,fl); var b := PVSum(d,rate,pow,fl);
  if a.Nil? || b.Nil? then Nil else Some(fl(a.x - b.x))
}
predicate Dependent(r: seq<Flow>) { exists i :: 0 <= i < |r| && r[i].amount != 0.0 && r[i].t > 0.0 }
datatype Interval = Interval(lo: real, hi: real)
function Probe(g: real -> Opt<real>, b: Interval, fuel: nat, fl: real -> real): Opt<Interval>
  decreases fuel
{
  if fuel == 0 || b.hi > 100.0 then Nil else
  var v := g(b.hi);
  if v.Nil? then Nil else if v.x <= 0.0 then Some(b) else
  Probe(g,Interval(b.hi,fl(b.hi * 2.0)),fuel-1,fl)
}
function Bracket(g: real -> Opt<real>, dependent: bool, fl: real -> real): Opt<Interval> {
  if !dependent then Nil else
  var z := g(0.0);
  if z.Nil? || z.x < 0.0 then Nil else if z.x == 0.0 then Some(Interval(0.0,0.0))
  // Binary64 doubling of 1e-9 exceeds 100 before 38 probes.
  else Probe(g,Interval(0.0,fl(0.000000001)),38,fl)
}
function Width(b: Interval, fl: real -> real): real { fl(b.hi - b.lo) }
function Mid(b: Interval, fl: real -> real): real { fl(b.lo + fl(Div(Width(b,fl),2.0))) }
datatype Stop = Stop(b: Interval, n: nat)
function Narrow(g: real -> Opt<real>, b: Interval, fuel: nat, n: nat, fl: real -> real): Stop
  decreases fuel
{
  if fuel == 0 || Width(b,fl) <= fl(0.000000001) then Stop(b,n) else
  var m := Mid(b,fl);
  if m <= b.lo || m >= b.hi then Stop(b,n) else
  var v := g(m);
  if v.Nil? then Stop(b,n) else
  Narrow(g,if v.x >= 0.0 then Interval(m,b.hi) else Interval(b.lo,m),fuel-1,n+1,fl)
}
function Aprc(x: real, fl: real -> real): real {
  var pct := fl(x * 100.0);
  var scaled := fl(Abs(pct) * 10.0);
  var whole := (fl(fl(scaled + 0.5) + fl(0.000000001))).Floor as real;
  fl(Div(if pct < 0.0 then -whole else whole,10.0))
}
datatype Out = Out(aprc_pct: Opt<real>, converged: bool, bracketed: bool, iterations_used: nat,
  residual_at_convergence: Opt<real>, num_drawdowns: nat, num_repayments: nat,
  drawdown_total: real, repayment_total: real, total_charge: real)
datatype Result = Outside | Done(d: Out)
function Ds(p: J, num: J -> Opt<real>, fl: real -> real): seq<Flow> { Flows(List(p,"drawdowns"),num,fl) }
function Rs(p: J, num: J -> Opt<real>, fl: real -> real): seq<Flow> { Flows(List(p,"repayments"),num,fl) }
function G(p: J, num: J -> Opt<real>, pow: (real, real) -> Opt<real>, fl: real -> real): (real -> Opt<real>) {
  var d := Ds(p,num,fl); var r := Rs(p,num,fl); x => Residual(d,r,x,pow,fl)
}
function B(p: J, num: J -> Opt<real>, pow: (real, real) -> Opt<real>, fl: real -> real): Opt<Interval> {
  Bracket(G(p,num,pow,fl),Dependent(Rs(p,num,fl)),fl)
}

// Bound the addition used to normalize the split timing form before rounding it.
opaque predicate SplitInRange(xs: seq<J>, num: J -> Opt<real>) {
  forall i :: 0 <= i < |xs| ==> (Get(xs[i],"t_years").JU? || Get(xs[i],"t_years").JN?) ==>
    Pos(N(Get(xs[i],"full_periods"),num)) <= 1.0e120 && Pos(N(Get(xs[i],"fraction"),num)) <= 1.0e120
}
method TwinCompute(p: J, num: J -> Opt<real>, pow: (real, real) -> Opt<real>, fl: real -> real) returns (o: Result)
  ensures o.Outside? <==> !SplitInRange(List(p,"drawdowns"),num) || !SplitInRange(List(p,"repayments"),num) || !Bounded(Ds(p,num,fl)) || !Bounded(Rs(p,num,fl))
  ensures o.Done? ==> (o.d.num_drawdowns == |List(p,"drawdowns")|)
  ensures o.Done? ==> (o.d.num_repayments == |List(p,"repayments")|)
  ensures o.Done? ==> (o.d.drawdown_total == Total(Ds(p,num,fl),fl))
  ensures o.Done? ==> (o.d.repayment_total == Total(Rs(p,num,fl),fl))
  ensures o.Done? ==> (o.d.total_charge == fl(o.d.repayment_total - o.d.drawdown_total))
  ensures o.Done? ==> (o.d.bracketed == B(p,num,pow,fl).Some?)
  ensures o.Done? ==> (B(p,num,pow,fl).Nil? ==> !o.d.converged && o.d.iterations_used == 0)
  ensures o.Done? ==> (B(p,num,pow,fl).Some? ==> (o.d.converged <==> fl(Narrow(G(p,num,pow,fl),B(p,num,pow,fl).x,200,0,fl).b.hi - Narrow(G(p,num,pow,fl),B(p,num,pow,fl).x,200,0,fl).b.lo) <= fl(0.000000001)))
  ensures o.Done? ==> (B(p,num,pow,fl).Some? ==> o.d.iterations_used == Narrow(G(p,num,pow,fl),B(p,num,pow,fl).x,200,0,fl).n)
  ensures o.Done? ==> (o.d.aprc_pct == (if B(p,num,pow,fl).Some? && o.d.converged then Some(fl(Div((fl(fl(fl(Abs(fl(Mid(Narrow(G(p,num,pow,fl),B(p,num,pow,fl).x,200,0,fl).b,fl) * 100.0)) * 10.0) + 0.5) + fl(0.000000001))).Floor as real * (if fl(Mid(Narrow(G(p,num,pow,fl),B(p,num,pow,fl).x,200,0,fl).b,fl) * 100.0) < 0.0 then -1.0 else 1.0),10.0))) else Nil))
  ensures o.Done? ==> (o.d.residual_at_convergence == (if B(p,num,pow,fl).Some? && o.d.converged then G(p,num,pow,fl)(Mid(Narrow(G(p,num,pow,fl),B(p,num,pow,fl).x,200,0,fl).b,fl)) else Nil))
{
  if !SplitInRange(List(p,"drawdowns"),num) || !SplitInRange(List(p,"repayments"),num) { return Outside; }
  var d := Ds(p,num,fl); var r := Rs(p,num,fl);
  if !Bounded(d) || !Bounded(r) { return Outside; }
  var dt := Total(d,fl); var rt := Total(r,fl);
  var g := G(p,num,pow,fl);
  var b := B(p,num,pow,fl);
  var n: nat := 0; var converged := false;
  var pct: Opt<real> := Nil; var residual: Opt<real> := Nil;
  if b.Some? {
    var s := Narrow(g,b.x,200,0,fl);
    n := s.n;
    converged := Width(s.b,fl) <= fl(0.000000001);
    if converged {
      var m := Mid(s.b,fl);
      pct := Some(Aprc(m,fl)); residual := g(m);
    }
  }
  o := Done(Out(pct,converged,b.Some?,n,residual,|d|,|r|,dt,rt,fl(rt - dt)));
}
function Id(x: real): real { x }
function One(x: real): Opt<real> { Some(1.0) }
function Minus(x: real): Opt<real> { Some(-1.0) }
function Zero(x: real): Opt<real> { Some(0.0) }
lemma ExampleBracket()
  ensures Bracket(One,false,Id) == Nil && Bracket(Minus,true,Id) == Nil
  ensures Bracket(Zero,true,Id) == Some(Interval(0.0,0.0))
  ensures Probe(Minus,Interval(75.0,100.0),1,Id) == Some(Interval(75.0,100.0))
  ensures Probe(Minus,Interval(75.0,101.0),1,Id) == Nil
{
}
lemma ExampleNarrow()
  ensures Narrow(Zero,Interval(0.0,2.0),1,0,Id) == Stop(Interval(1.0,2.0),1)
  ensures Narrow(Minus,Interval(0.0,2.0),1,0,Id) == Stop(Interval(0.0,1.0),1)
  ensures Narrow(One,Interval(0.0,0.000000001),1,0,Id) == Stop(Interval(0.0,0.000000001),0)
  ensures Aprc(0.1255,Id) == 12.6
{
  reveal Div();
  assert Narrow(Zero,Interval(1.0,2.0),0,1,Id) == Stop(Interval(1.0,2.0),1);
  assert Narrow(Minus,Interval(0.0,1.0),0,1,Id) == Stop(Interval(0.0,1.0),1);
}

method AssertSpec(p: J, num: J -> Opt<real>, pow: (real, real) -> Opt<real>, fl: real -> real)
{
  hide *;
  var o := TwinCompute(p, num, pow, fl);
  assert o.Outside? <==> !SplitInRange(List(p,"drawdowns"),num) || !SplitInRange(List(p,"repayments"),num) || !Bounded(Ds(p,num,fl)) || !Bounded(Rs(p,num,fl));
  assert o.Done? ==> (o.d.num_drawdowns == |List(p,"drawdowns")|);
  assert o.Done? ==> (o.d.num_repayments == |List(p,"repayments")|);
  assert o.Done? ==> (o.d.drawdown_total == Total(Ds(p,num,fl),fl));
  assert o.Done? ==> (o.d.repayment_total == Total(Rs(p,num,fl),fl));
  assert o.Done? ==> (o.d.total_charge == fl(o.d.repayment_total - o.d.drawdown_total));
  assert o.Done? ==> (o.d.bracketed == B(p,num,pow,fl).Some?);
  assert o.Done? ==> (B(p,num,pow,fl).Nil? ==> !o.d.converged && o.d.iterations_used == 0);
  assert o.Done? ==> (B(p,num,pow,fl).Some? ==> (o.d.converged <==> fl(Narrow(G(p,num,pow,fl),B(p,num,pow,fl).x,200,0,fl).b.hi - Narrow(G(p,num,pow,fl),B(p,num,pow,fl).x,200,0,fl).b.lo) <= fl(0.000000001)));
  assert o.Done? ==> (B(p,num,pow,fl).Some? ==> o.d.iterations_used == Narrow(G(p,num,pow,fl),B(p,num,pow,fl).x,200,0,fl).n);
  assert o.Done? ==> (o.d.aprc_pct == (if B(p,num,pow,fl).Some? && o.d.converged then Some(fl(Div((fl(fl(fl(Abs(fl(Mid(Narrow(G(p,num,pow,fl),B(p,num,pow,fl).x,200,0,fl).b,fl) * 100.0)) * 10.0) + 0.5) + fl(0.000000001))).Floor as real * (if fl(Mid(Narrow(G(p,num,pow,fl),B(p,num,pow,fl).x,200,0,fl).b,fl) * 100.0) < 0.0 then -1.0 else 1.0),10.0))) else Nil));
  assert o.Done? ==> (o.d.residual_at_convergence == (if B(p,num,pow,fl).Some? && o.d.converged then G(p,num,pow,fl)(Mid(Narrow(G(p,num,pow,fl),B(p,num,pow,fl).x,200,0,fl).b,fl)) else Nil));
}
