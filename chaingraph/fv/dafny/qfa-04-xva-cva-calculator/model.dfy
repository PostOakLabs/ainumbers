datatype MathOps = MathOps(e:real->real,l:real->real,s:real->real,c:real->real,pi:real,f:real->real)
datatype Input = Input(notional:real,mat:real,vol:real,r:real,pd:real,lgd:real,own:real,fs:real,np:nat,ns:nat,seed:int)
datatype Ex = Ex(pos:real,neg:real)
datatype CV = CV(c:real,d:real,f:real)
datatype Res = Res(c:real,d:real,f:real,x:real,peak:real,pct:real,risk:int,paths:nat,steps:nat)
function Max(a:real,b:real):real {if a>b then a else b}
function Min(a:real,b:real):real {if a<b then a else b}
function A(x:real):real {if x<0.0 then -x else x}
function Div(a:real,b:real):real {if b==0.0 then 0.0 else a/b}
opaque function R(x:real,k:real):real requires k>0.0 {(if x<0.0 then -1.0 else 1.0)*((A(x)*k+0.5).Floor as real)/k}
function Step(s:int):int {(1664525*s+1013904223)%4294967296}
function U(s:int):real {(s as real)/4294967296.0}
function Update(prior:seq<Ex>,s:int,v:real,drift:real,scale:real,out:seq<Ex>,m:MathOps):seq<Ex> {
 if |prior|==0 then out else
 var u:=Step(s);var w:=Step(u);var z:=m.s(-2.0*m.l(U(u)+0.000000000000001))*m.c(2.0*m.pi*U(w));
 var after:=v+v*drift+z*scale;var x:=prior[0];
 Update(prior[1..],w,after,drift,scale,out+[Ex(m.f(x.pos+Max(after,0.0)),m.f(x.neg+Min(after,0.0)))],m)
}
function Exposure(a:Input,i:nat,sums:seq<Ex>,dt:real,scale:real,m:MathOps):seq<Ex>
 decreases if i<a.np then a.np-i else 0
{
 if i>=a.np then sums else
 Exposure(a,i+1,Update(sums,a.seed+6257*(i as int),0.0,a.r*dt,scale,[],m),dt,scale,m)
}
function Means(a:Input,m:MathOps):seq<Ex> {
 var dt:=Div(a.mat,a.ns as real);
 var sums:=Exposure(a,0,seq(a.ns,_=>Ex(0.0,0.0)),dt,a.vol*m.s(dt)*a.notional*0.1,m);
 [Ex(0.0,0.0)]+seq(|sums|,i requires 0<=i<|sums|=>Ex(Div(sums[i].pos,a.np as real),Div(sums[i].neg,a.np as real)))
}
function Integrate(a:Input,z:seq<Ex>,i:nat,dt:real,m:MathOps):CV {
 if |z|<2 then CV(0.0,0.0,0.0) else
 var t0:=(i as real)*dt;var t1:=((i+1) as real)*dt;
 var c0:=m.e(-a.pd*t0);var c1:=m.e(-a.pd*t1);var o0:=m.e(-a.own*t0);var o1:=m.e(-a.own*t1);
 var df:=m.e(-a.r*(t0+t1)/2.0);var e:=(z[0].pos+z[1].pos)/2.0;var n:=(z[0].neg+z[1].neg)/2.0;
 var next:=Integrate(a,z[1..],i+1,dt,m);
 CV(a.lgd*e*(c0-c1)*df+next.c,(1.0-a.lgd)*(-n)*(o0-o1)*df+next.d,a.fs*e*c0*df*dt+next.f)
}
function Peak(z:seq<Ex>):real {if |z|==0 then 0.0 else Max(z[0].pos,Peak(z[1..]))}
function Risk(x:real):int {if x>200000.0 then 2 else if x>50000.0 then 1 else 0}
opaque function Calc(a:Input,z:seq<Ex>,m:MathOps):CV {Integrate(a,z,0,Div(a.mat,a.ns as real),m)}
method TwinCompute(a:Input,z:seq<Ex>,m:MathOps) returns(o:Res)
 ensures o.c==R(Calc(a,z,m).c,100.0)
 ensures o.d==R(Calc(a,z,m).d,100.0)
 ensures o.f==R(Calc(a,z,m).f,100.0)
 ensures o.x==R(Calc(a,z,m).c-Calc(a,z,m).d+Calc(a,z,m).f,100.0)
 ensures o.peak==R(Peak(z),100.0)
 ensures a.notional>0.0 ==> o.pct==R(Div(Peak(z)*100.0,a.notional),1000.0)
 ensures a.notional<=0.0 ==> o.pct==R(0.0,1000.0)
 ensures o.risk==Risk(Calc(a,z,m).c)
 ensures o.paths==a.np
 ensures o.steps==a.ns
{
 var v:=Calc(a,z,m);var p:=Peak(z);
 o:=Res(R(v.c,100.0),R(v.d,100.0),R(v.f,100.0),R(v.c-v.d+v.f,100.0),R(p,100.0),R((if a.notional>0.0 then Div(p*100.0,a.notional) else 0.0),1000.0),Risk(v.c),a.np,a.ns);
}
method AssertSpec(a:Input,z:seq<Ex>,m:MathOps) {
 hide *;
 var o := TwinCompute(a,z,m);
  assert o.c==R(Calc(a,z,m).c,100.0);
  assert o.d==R(Calc(a,z,m).d,100.0);
  assert o.f==R(Calc(a,z,m).f,100.0);
  assert o.x==R(Calc(a,z,m).c-Calc(a,z,m).d+Calc(a,z,m).f,100.0);
  assert o.peak==R(Peak(z),100.0);
  assert a.notional>0.0 ==> o.pct==R(Div(Peak(z)*100.0,a.notional),1000.0);
  assert a.notional<=0.0 ==> o.pct==R(0.0,1000.0);
  assert o.risk==Risk(Calc(a,z,m).c);
  assert o.paths==a.np;
  assert o.steps==a.ns;
}
method Render(a:Input,m:MathOps) returns(o:Res) {
 o:=TwinCompute(a,Means(a,m),m);
}
lemma GeneratorExamples()
 ensures Step(42)==1083814273 && Step(Step(42))==378494188
{}
lemma Witnesses()
 ensures Risk(50000.0)==0 && Risk(200000.0)==1 && Risk(200000.01)==2
{}
