// Text is a sequence of UTF-16 code units. A JSON number carries its exact value and the text JavaScript prints for it.
type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
// Output values, converted to JavaScript by the driver.
datatype O = ONull | OBool(b: bool) | OInt(i: int) | OReal(r: real) | OStr(s: str) | OArr(a: seq<O>) | OObj(o: seq<(str, O)>)

function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
function Prop(v: Opt, k: str): Opt { if v.Some? && v.v.JObj? then Find(v.v.o, k) else None }
predicate Truthy(v: Opt) {
  v.Some? && match v.v {
    case JNull => false
    case JBool(b) => b
    case JNum(r, _) => r != 0.0
    case JStr(s) => |s| != 0
    case JArr(_) => true
    case JObj(_) => true
  }
}
// String(x) throws a TypeError for an object with its own "toString" member, also inside an array.
predicate Throws(v: J) {
  match v
  case JObj(o) => Find(o, U("toString")).Some?
  case JArr(a) => exists i | 0 <= i < |a| :: Throws(a[i])
  case _ => false
}
function Join(parts: seq<str>, sep: str): str {
  if |parts| == 0 then [] else if |parts| == 1 then parts[0] else parts[0] + sep + Join(parts[1..], sep)
}
function ToStr(v: J): str {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JStr(s) => s
  case JArr(a) => Join(seq(|a|, i requires 0 <= i < |a| => if a[i].JNull? then [] else ToStr(a[i])), U(","))
  case JObj(_) => U("[object Object]")
}
// String.prototype.trim: white space and line terminators.
predicate Space(c: int) {
  9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}
function TrimL(s: str): str { if |s| > 0 && Space(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: str): str { if |s| > 0 && Space(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: str): str { TrimR(TrimL(s)) }
function NatStr(n: nat): str decreases n { if n < 10 then [48 + n] else NatStr(n / 10) + [48 + n % 10] }
function IntStr(n: int): str { if n < 0 then [45] + NatStr(-n) else NatStr(n) }
function MapO<T>(f: T -> O, s: seq<T>): seq<O> { seq(|s|, i requires 0 <= i < |s| => f(s[i])) }

datatype M<T> = Nil | Val(x:T)
datatype Flow = Flow(amount:real,full:nat,frac:real)
datatype Cash = Level(advance:real,payment:real,n:nat,odd:real) | General(advances:seq<Flow>,payments:seq<Flow>)
datatype Bracket = Absent | Found(lo:real,hi:real)
datatype State = State(lo:real,hi:real,it:nat)
datatype Result = Result(rate:real,annual:real,it:nat,ok:bool,bracketed:bool)
function Pow(x:real,n:nat):real { if n==0 then 1.0 else var a:=Pow(x,n/2); if n%2==0 then a*a else x*a*a }
function Max(a:real,b:real):real { if a>b then a else b }
function Abs(x:real):real { if x<0.0 then -x else x }
function Q(x:real,k:real):real requires k>0.0 { ((x*k+0.5).Floor as real)/k }
const Huge: real := 1.797693134862315708145274237317043568e308
function Fin(x:real):M<real> { if Abs(x)>Huge then Nil else Val(x) }
function PV(x:Flow,r:real):M<real> {
  var d:=(1.0+x.frac*r)*Pow(1.0+r,x.full);
  if d==0.0 || Abs(d)>Huge then Nil else Fin(x.amount/d)
}
function Add(a:M<real>,b:M<real>):M<real> { if a.Val? && b.Val? then Fin(a.x+b.x) else Nil }
function PVSum(xs:seq<Flow>,r:real,t:M<real>):M<real> {
  if |xs|==0 || t.Nil? then t else PVSum(xs[1..],r,Add(t,PV(xs[0],r)))
}
function Sum(xs:seq<Flow>):real { if |xs|==0 then 0.0 else xs[0].amount+Sum(xs[1..]) }
predicate Dep(xs:seq<Flow>) { exists j | 0<=j<|xs| :: xs[j].amount!=0.0 && (xs[j].full>0 || xs[j].frac>0.0) }
predicate Dependent(c:Cash) { if c.Level? then c.payment!=0.0 && c.n>0 else Dep(c.payments) }
function Residual(c:Cash,r:real):M<real> requires r>=0.0 {
  if c.Level? then
    if r==0.0 then Fin(c.payment*(c.n as real)-c.advance)
    else var f:=Pow(1.0+r,c.n); var denominator:=(1.0+c.odd*r)*f;
    if denominator==0.0 || Abs(denominator)>Huge then Nil
    else Fin(c.payment*(f-1.0)/r/denominator-c.advance)
  else var p:=PVSum(c.payments,r,Val(0.0)); var a:=PVSum(c.advances,r,Val(0.0));
  if p.Val? && a.Val? then Fin(p.x-a.x) else Nil
}
function Search(c:Cash,lo:real,hi:real,fuel:nat):Bracket
  requires 0.0<=lo<=hi
  ensures Search(c,lo,hi,fuel).Found? ==> 0.0<=Search(c,lo,hi,fuel).lo<=Search(c,lo,hi,fuel).hi<=100.0
  decreases fuel
{
  if fuel==0 || hi>100.0 then Absent else
  var g:=Residual(c,hi);
  if !g.Val? then Absent else if g.x<=0.0 then Found(lo,hi) else Search(c,hi,2.0*hi,fuel-1)
}
function Initial(c:Cash):Bracket
{
  if !Dependent(c) then Absent else var g:=Residual(c,0.0);
  if !g.Val? || g.x<0.0 then Absent else if g.x==0.0 then Found(0.0,0.0) else Search(c,0.0,0.000000001,64)
}
function Bisect(c:Cash,s:State,w:real,left:nat):State
  requires 0.0<=s.lo<=s.hi && w>0.0
  decreases left
{
  if left==0 || s.hi-s.lo<=w then s else
  var mid:=s.lo+(s.hi-s.lo)/2.0;
  if mid<=s.lo || mid>=s.hi then s else var g:=Residual(c,mid);
  if !g.Val? then s else
  Bisect(c,if g.x>=0.0 then State(mid,s.hi,s.it+1) else State(s.lo,mid,s.it+1),w,left-1)
}
function Width(ppy:real):real requires ppy>=1.0 ensures Width(ppy)>0.0 { 0.000001/(ppy*100.0) }
function Solve(c:Cash,ppy:real):Result requires ppy>=1.0 {
  var b:=Initial(c);
  if !b.Found? then Result(0.0,0.0,0,false,false) else
    var w:=Width(ppy); var z:=Bisect(c,State(b.lo,b.hi,0),w,200);
    if z.hi-z.lo>w then Result(0.0,0.0,z.it,false,true) else
    var mid:=z.lo+(z.hi-z.lo)/2.0;
    Result(Q(mid,1000000.0),Q(mid*ppy*100.0,10000.0),z.it,true,true)
}
predicate IterOK(c:Cash,ppy:real,o:Result) requires ppy>=1.0 {
  var b:=Initial(c); if !b.Found? then o.it==0 else o.it==Bisect(c,State(b.lo,b.hi,0),Width(ppy),200).it
}
predicate ConvergenceOK(c:Cash,ppy:real,o:Result) requires ppy>=1.0 {
  var b:=Initial(c); var w:=Width(ppy);
  if !b.Found? then !o.ok else var z:=Bisect(c,State(b.lo,b.hi,0),w,200); o.ok==(z.hi-z.lo<=w)
}
predicate RateOK(c:Cash,ppy:real,o:Result) requires ppy>=1.0 {
  var b:=Initial(c);
  b.Found? && (var z:=Bisect(c,State(b.lo,b.hi,0),Width(ppy),200); var m:=(z.lo+z.hi)/2.0;
  o.rate==Q(m,1000000.0) && o.annual==Q(m*ppy*100.0,10000.0))
}
method TwinCompute(c:Cash,ppy:real) returns(o:Result)
  requires ppy>=1.0
  ensures o.bracketed==Initial(c).Found?
  ensures IterOK(c,ppy,o)
  ensures ConvergenceOK(c,ppy,o)
  ensures o.ok ==> RateOK(c,ppy,o)
  ensures !o.ok ==> o.rate==0.0 && o.annual==0.0
{
  o:=Solve(c,ppy);
}
method AssertSpec(c:Cash,ppy:real) requires ppy>=1.0 {
  hide *;
  var o := TwinCompute(c,ppy);
  assert o.bracketed==Initial(c).Found?;
  assert IterOK(c,ppy,o);
  assert ConvergenceOK(c,ppy,o);
  assert o.ok ==> RateOK(c,ppy,o);
  assert !o.ok ==> o.rate==0.0 && o.annual==0.0;
}
lemma Witnesses()
  ensures Residual(Level(100.0,60.0,2,0.5),0.0)==Val(20.0)
  ensures PV(Flow(66.0,1,0.0),0.1)==Val(60.0)
  ensures PV(Flow(63.0,0,0.5),0.1)==Val(60.0)
  ensures Initial(Level(100.0,50.0,2,0.0))==Found(0.0,0.0)
  ensures Initial(Level(100.0,49.0,2,0.0))==Absent
  ensures Initial(Level(100.0,0.0,12000,0.0))==Absent
  ensures Bisect(Level(100.0,150.0,1,0.0),State(0.0,0.5,0),0.25,1)==State(0.25,0.5,1)
  ensures Q(0.00125,10000.0)==0.0013
{}
function P(x:Opt,k:string):Opt { Prop(x,U(k)) }
function Num(x:Opt,d:real):real { if x.Some? && x.v.JNum? then x.v.r else d }
function Pos(x:int):nat { if x>0 then x else 0 }
function FlowOf(j:J):Flow {
  var x:=Some(j); var t:=Max(Num(P(x,"periods_from_consummation"),0.0),0.0);
  var f:=P(x,"full_periods"); var has:=f.Some? && f.v.JNum?;
  var k:=if has then Pos((Num(f,0.0)+0.5).Floor) else Pos(t.Floor);
  var frac:=if has then Max(0.0,Num(P(x,"fraction"),0.0)) else t-(k as real);
  var extra:=Pos(frac.Floor);
  Flow(Num(P(x,"amount"),0.0),k+extra,frac-(extra as real))
}
function Flag(b:bool,t:string):seq<O> { if b then [OStr(U(t))] else [] }
method Render(pp:Opt) returns(o:O) {
  var py:=Max(1.0,Num(P(pp,"periods_per_year"),12.0));
  var ap:=P(pp,"advances"); var pm:=P(pp,"payments");
  var c:Cash; var cap:=false; var aa:real; var ppmt:real; var n:nat;
  if ap.Some? && ap.v.JArr? && pm.Some? && pm.v.JArr? {
    var av:=ap.v.a; var pv:=pm.v.a;
    var a:=seq(|av|,j requires 0<=j<|av|=>FlowOf(av[j])); var p:=seq(|pv|,j requires 0<=j<|pv|=>FlowOf(pv[j]));
    c:=General(a,p); aa:=Sum(a); ppmt:=Sum(p); n:=|p|;
  } else {
    var req:=(Num(P(pp,"num_payments"),1.0)+0.5).Floor;
    cap:=req>12000; n:=if cap then 12000 else if req<1 then 1 else req;
    var adv:=Num(P(pp,"loan_amount"),0.0); var pmt:=Num(P(pp,"payment_amount"),0.0);
    var f:=Max(0.0,Num(P(pp,"odd_days"),0.0))/Max(1.0,Num(P(pp,"unit_period_days"),30.0));
    c:=Level(adv,pmt,n,f-(f.Floor as real)); aa:=adv; ppmt:=pmt*(n as real);
  }
  var z:=TwinCompute(c,py);
  var flags:=Flag(cap,"NUM_PAYMENTS_CAPPED")+Flag(!z.ok,"APR_DID_NOT_CONVERGE")+Flag(!z.bracketed,"APR_NOT_BRACKETED")
    +Flag(z.bracketed && z.ok && z.annual<=0.0,"APR_NON_POSITIVE")+Flag(z.annual>40.0,"APR_EXCEEDS_40_PCT_VERIFY");
  o:=OObj([(U("apr_pct"),if z.ok then OReal(z.annual) else ONull),(U("periodic_rate"),if z.ok then OReal(z.rate) else ONull),
    (U("periods_per_year"),OReal(py)),(U("num_payments"),OInt(n)),(U("advance_total"),OReal(Q(aa,10000.0))),
    (U("payment_total"),OReal(Q(ppmt,10000.0))),(U("finance_charge"),OReal(Q(ppmt-aa,10000.0))),
    (U("iterations"),OInt(z.it)),(U("converged"),OBool(z.ok)),(U("bracketed"),OBool(z.bracketed)),(U("compliance_flags"),OArr(flags))]);
}
