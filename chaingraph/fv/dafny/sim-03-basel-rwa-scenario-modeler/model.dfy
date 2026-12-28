datatype Asset = Asset(w:real,sa:real,m:real)
datatype Input = Input(ead:real,mix:seq<Asset>,fp:real,fl:real,ap:real,al:real,n:nat)
datatype MathOps = MathOps(e:real->real,l:real->real,s:real->real,p:(real,real)->real)
datatype Trio = Trio(sa:real,fi:real,ai:real)
datatype Path = Path(next:int,t:Trio)
datatype Sim = Sim(sa:seq<real>,fi:seq<real>,ai:seq<real>)
datatype Out = Out(c:Trio,floor:real,ff:real,af:real,fb:bool,ab:bool,save:bool,sp:seq<real>,fp:seq<real>,ap:seq<real>)
function Min(x:real,y:real):real {if x<y then x else y}
function Max(x:real,y:real):real {if x>y then x else y}
function Abs(x:real):real {if x<0.0 then -x else x}
function Div(x:real,y:real):real {if y==0.0 then 0.0 else x/y}
function R(x:real):real {(if x<0.0 then -1.0 else 1.0)*((Abs(x)*1000.0+0.5).Floor as real)/1000.0}
function Erf(x:real,m:MathOps):real {
 var t:=1.0/(1.0+0.3275911*Abs(x));
 var q:=1.0-t*(0.254829592+t*(-0.284496736+t*(1.421413741+t*(-1.453152027+t*1.061405429))))*m.e(-x*x);
 if x>=0.0 then q else -q
}
function Inv(p:real,m:MathOps):real {
 var t:=m.s(-2.0*m.l(if p<0.5 then p else 1.0-p));
 var x:=t-Div(2.515517+0.802853*t+0.010328*t*t,1.0+1.432788*t+0.189269*t*t+0.001308*t*t*t);
 if p<0.5 then -x else x
}
function IRB(x:real,lgd:real,m:MathOps):real {
 var p:=Max(x,0.0003);
 var j:=Div(1.0-m.e(-50.0*p),1.0-m.e(-50.0));
 var r:=0.12*j+0.24*(1.0-j);
 var b:=m.p(0.11852-0.05478*m.l(p),2.0);
 var a:=Div(1.0,1.0-1.5*b);
 var k:=Div(Inv(p,m),m.s(1.0-r))+m.s(Div(r,1.0-r))*Inv(0.999,m);
 Max(0.0,lgd*(0.5*(1.0+Erf(Div(k,m.s(2.0)),m))-p)*a*12.5)
}
function Add(a:Trio,b:Trio):Trio {Trio(a.sa+b.sa,a.fi+b.fi,a.ai+b.ai)}
function Central(a:Input,c:seq<Asset>,m:MathOps):Trio {
 if |c|==0 then Trio(0.0,0.0,0.0) else var t:=c[0]; var ex:=a.ead*t.w;
 Add(Trio(ex*t.sa,ex*IRB(Min(a.fp*t.m,0.99),a.fl,m),ex*IRB(Min(a.ap*t.m,0.99),a.al,m)),Central(a,c[1..],m))
}
function Step(s:int):int {(1664525*s+1013904223)%4294967296}
function U(s:int):real {(s as real)/4294967295.0}
function ForAssets(a:Input,c:seq<Asset>,s:int,spread:real,m:MathOps):Path {
 if |c|==0 then Path(s,Trio(0.0,0.0,0.0)) else
 var t:=c[0];var s1:=Step(s);var s2:=Step(s1);var s3:=Step(s2);var s4:=Step(s3);var s5:=Step(s4);var s6:=Step(s5);
 var ead:=a.ead*spread*t.w*(0.9+U(s1)*0.2);
 var sa:=ead*t.sa*(0.85+U(s2)*0.30);
 var fi:=ead*IRB(Min(a.fp*t.m*(0.7+U(s3)*0.6),0.99),a.fl*(0.85+U(s4)*0.3),m);
 var ai:=ead*IRB(Min(a.ap*t.m*(0.7+U(s5)*0.6),0.99),a.al*(0.8+U(s6)*0.4),m);
 var z:=ForAssets(a,c[1..],s6,spread,m);
 Path(z.next,Add(Trio(sa,fi,ai),z.t))
}
function Paths(a:Input,n:nat,s:int,m:MathOps):Sim {
 if n==0 then Sim([],[],[]) else
 var sp:=Step(s);var j:=ForAssets(a,a.mix,sp,0.85+U(sp)*0.30,m);var z:=Paths(a,n-1,j.next,m);var c:=j.t;
 Sim([c.sa]+z.sa,[Max(c.fi,c.sa*0.725)]+z.fi,[Max(c.ai,c.sa*0.725)]+z.ai)
}
function Merge(a:seq<real>,b:seq<real>):seq<real> decreases |a|+|b| {
 if |a|==0 then b else if |b|==0 then a else if a[0]<=b[0] then [a[0]]+Merge(a[1..],b) else [b[0]]+Merge(a,b[1..])
}
function Sort(a:seq<real>):seq<real> {if |a|<2 then a else var j:=|a|/2; Merge(Sort(a[..j]),Sort(a[j..]))}
function Pct(a:seq<real>,p:real):real {
 var k:=-(-(p*(|a| as real))).Floor-1;
 if |a|==0 then 0.0 else R(a[if k<0 then 0 else if k>=|a| then |a|-1 else k])
}
function Pcts(a:seq<real>):seq<real> {
 var s:=Sort(a);[Pct(s,0.05),Pct(s,0.25),Pct(s,0.50),Pct(s,0.75),Pct(s,0.95),Pct(s,0.99)]
}
method TwinCompute(a:Input,m:MathOps) returns(o:Out)
 ensures o.c.sa==Central(a,a.mix,m).sa
 ensures o.c.fi==Central(a,a.mix,m).fi
 ensures o.c.ai==Central(a,a.mix,m).ai
 ensures o.floor==o.c.sa*0.725
 ensures o.ff==Max(o.c.fi,o.floor) && o.fb==(o.floor>o.c.fi)
 ensures o.af==Max(o.c.ai,o.floor) && o.ab==(o.floor>o.c.ai)
 ensures o.save==(o.c.sa>0.0 && Div(o.c.sa-o.af,o.c.sa)>0.1)
 ensures o.sp==Pcts(Paths(a,a.n,42,m).sa)
 ensures o.fp==Pcts(Paths(a,a.n,42,m).fi)
 ensures o.ap==Pcts(Paths(a,a.n,42,m).ai)
{
 var c:=Central(a,a.mix,m); var f:=c.sa*0.725;
 var ff:=Max(c.fi,f);var af:=Max(c.ai,f);
 var z:=Paths(a,a.n,42,m);
 o:=Out(c,f,ff,af,ff>c.fi,af>c.ai,c.sa>0.0&&Div(c.sa-af,c.sa)>0.1,Pcts(z.sa),Pcts(z.fi),Pcts(z.ai));
}
method AssertSpec(a:Input,m:MathOps) {
 hide *;
 var o := TwinCompute(a,m);
  assert o.c.sa==Central(a,a.mix,m).sa;
  assert o.c.fi==Central(a,a.mix,m).fi;
  assert o.c.ai==Central(a,a.mix,m).ai;
  assert o.floor==o.c.sa*0.725;
  assert o.ff==Max(o.c.fi,o.floor) && o.fb==(o.floor>o.c.fi);
  assert o.af==Max(o.c.ai,o.floor) && o.ab==(o.floor>o.c.ai);
  assert o.save==(o.c.sa>0.0 && Div(o.c.sa-o.af,o.c.sa)>0.1);
  assert o.sp==Pcts(Paths(a,a.n,42,m).sa);
  assert o.fp==Pcts(Paths(a,a.n,42,m).fi);
  assert o.ap==Pcts(Paths(a,a.n,42,m).ai);
}
lemma Witnesses()
 ensures Step(42)==1083814273 && Step(Step(42))==378494188
 ensures Pct([1.0,2.0,3.0,8.0],0.25)==1.0 && Pct([1.0,2.0,3.0,8.0],1.0)==8.0
 ensures R(-0.0005)==-0.001 && R(0.0005)==0.001
{}
