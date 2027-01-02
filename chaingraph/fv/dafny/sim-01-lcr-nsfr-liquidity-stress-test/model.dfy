datatype Input = Input(l1:real,l2a:real,l2b:real,ro:real,wo:real,so:real,inflow:real,asf:real,rl:real,rs:real,rr:real,scenario:int,n:nat,seed:int)
datatype Params = Params(om:real,im:real,lv:real,nv:real)
datatype Draw = Draw(seed:int,a:real,b:real,ok:bool)
datatype Days = Days(seed:int,a:real,b:real,ok:bool)
datatype Sims = Sims(l:seq<real>,n:seq<real>,lb:nat,nb:nat,ok:bool)
datatype Out = Out(lm:real,nm:real,lp:real,np:real,lb:real,nb:real,lc:bool,nc:bool,lh:bool,nh:bool,verdict:int,ok:bool)
function Max(a:real,b:real):real {if a>b then a else b}
function A(x:real):real {if x<0.0 then -x else x}
function Div(a:real,b:real):real {if b==0.0 then 0.0 else a/b}
function R(x:real,k:real):real requires k>0.0 {(if x<0.0 then -1.0 else 1.0)*((A(x)*k+0.5).Floor as real)/k}
function Step(s:int):int {(1664525*s+1013904223)%4294967296}
function U(s:int):real {(s as real)/4294967295.0}
function ParamsFor(i:int):Params {if i==1 then Params(0.8,1.1,0.02,0.015) else if i==2 then Params(1.3,0.7,0.10,0.060) else Params(1.0,1.0,0.05,0.03)}
function Pair(s:int,f:nat,l:real->real,sq:real->real):Draw decreases f {
 if f==0 then Draw(s,0.0,0.0,false) else
 var s1:=Step(s);var s2:=Step(s1);var u:=2.0*U(s1)-1.0;var v:=2.0*U(s2)-1.0;var z:=u*u+v*v;
 if z>=1.0 || z==0.0 then Pair(s2,f-1,l,sq) else
 var m:=sq(Div(-2.0*l(z),z)); Draw(s2,u*m,v*m,true)
}
function RunDays(n:nat,x:Days,v:real,d1:real,d2:real,l:real->real,sq:real->real):Days {
 if n==0 || !x.ok then x else
 var z:=Pair(x.seed,128,l,sq);
 RunDays(n-1,Days(z.seed,x.a*(1.0+z.a*v*d1),x.b*(1.0+z.b*v*d2),z.ok),v,d1,d2,l,sq)
}
function Simulate(a:Input,p:Params,k:nat,s:int,acc:Sims,l:real->real,sq:real->real):Sims {
 if k==0 || !acc.ok then acc else
 var h:=a.l1+0.85*a.l2a+0.75*a.l2b;
 var o:=(a.ro+a.wo+a.so)*p.om-a.inflow*p.im;
 var b:=RunDays(30,Days(s,h,o,true),p.lv,0.1,0.2,l,sq);
 var d:=RunDays(250,Days(b.seed,a.asf,a.rl+a.rs+a.rr,b.ok),p.nv,0.05,0.03,l,sq);
 var lc:=Max(0.0,b.a)/Max(0.01,b.b);var nc:=Max(0.0,d.a)/Max(0.01,d.b);
 Simulate(a,p,k-1,d.seed,Sims(acc.l+[R(lc,10000.0)],acc.n+[R(nc,10000.0)],acc.lb+(if lc<1.0 then 1 else 0),acc.nb+(if nc<1.0 then 1 else 0),d.ok),l,sq)
}
function Runs(a:Input,l:real->real,sq:real->real):Sims {Simulate(a,ParamsFor(a.scenario),a.n,a.seed,Sims([],[],0,0,true),l,sq)}
function Merge(a:seq<real>,b:seq<real>):seq<real> decreases |a|+|b| {
 if |a|==0 then b else if |b|==0 then a else if a[0]<=b[0] then [a[0]]+Merge(a[1..],b) else [b[0]]+Merge(a,b[1..])
}
function Sort(a:seq<real>):seq<real> {if |a|<2 then a else var j:=|a|/2; Merge(Sort(a[..j]),Sort(a[j..]))}
function Pct(a:seq<real>,p:real):real {
 var k:=-(-(p*(|a| as real))).Floor-1;
 if |a|==0 then 0.0 else a[if k<0 then 0 else if k>=|a| then |a|-1 else k]
}
function Percent(n:nat,d:nat):real {if d==0 then 0.0 else R((n as real)*100.0/(d as real),100.0)}
function Verdict(l:real,n:real):int {if l>=1.0 && n>=1.0 then 2 else if l>=0.9 || n>=0.9 then 1 else 0}
method TwinCompute(a:Input,l:real->real,sq:real->real) returns(o:Out)
 ensures o.ok==Runs(a,l,sq).ok
 ensures o.lm==Pct(Sort(Runs(a,l,sq).l),0.50)
 ensures o.nm==Pct(Sort(Runs(a,l,sq).n),0.50)
 ensures o.lp==Pct(Sort(Runs(a,l,sq).l),0.05)
 ensures o.np==Pct(Sort(Runs(a,l,sq).n),0.05)
 ensures o.lb==Percent(Runs(a,l,sq).lb,a.n)
 ensures o.nb==Percent(Runs(a,l,sq).nb,a.n)
 ensures o.lc==(o.lm>=1.0) && o.nc==(o.nm>=1.0)
 ensures o.lh==(o.lb>20.0) && o.nh==(o.nb>20.0)
 ensures o.verdict==Verdict(o.lm,o.nm)
{
 var t:=Runs(a,l,sq);var ls:=Sort(t.l);var ns:=Sort(t.n);
 var lm:=Pct(ls,0.50);var nm:=Pct(ns,0.50);var lb:=Percent(t.lb,a.n);var nb:=Percent(t.nb,a.n);
 o:=Out(lm,nm,Pct(ls,0.05),Pct(ns,0.05),lb,nb,lm>=1.0,nm>=1.0,lb>20.0,nb>20.0,Verdict(lm,nm),t.ok);
}
method AssertSpec(a:Input,l:real->real,sq:real->real) {
 hide *;
 var o := TwinCompute(a,l,sq);
  assert o.ok==Runs(a,l,sq).ok;
  assert o.lm==Pct(Sort(Runs(a,l,sq).l),0.50);
  assert o.nm==Pct(Sort(Runs(a,l,sq).n),0.50);
  assert o.lp==Pct(Sort(Runs(a,l,sq).l),0.05);
  assert o.np==Pct(Sort(Runs(a,l,sq).n),0.05);
  assert o.lb==Percent(Runs(a,l,sq).lb,a.n);
  assert o.nb==Percent(Runs(a,l,sq).nb,a.n);
  assert o.lc==(o.lm>=1.0) && o.nc==(o.nm>=1.0);
  assert o.lh==(o.lb>20.0) && o.nh==(o.nb>20.0);
  assert o.verdict==Verdict(o.lm,o.nm);
}
lemma GeneratorExamples()
 ensures Step(42)==1083814273 && Step(Step(42))==378494188
{}
lemma Witnesses()
 ensures Verdict(0.9,0.0)==1 && Verdict(1.0,1.0)==2 && Verdict(0.8999,0.8999)==0
 ensures Pct([0.0,1.0],1.0)==1.0
{}
