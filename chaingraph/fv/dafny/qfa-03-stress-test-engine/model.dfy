datatype MathOps = MathOps(l:real->real,s:real->real,c:real->real,pi:real)
datatype Input = Input(v:real,e:real,c:real,d:real,n:nat,conf:real,seed:int)
datatype Shock = Shock(e:real,c:real,r:real,v:real,h:real)
datatype Loss = Loss(eq:real,cr:real,ra:real,raw:real,tot:real,cap:bool,sv:real,se:real,days:int)
datatype Out = Out(losses:seq<Loss>,worst:nat,wloss:real,nv:real,av:real,ae:real,mul:real,verdict:int,capital:int,cap:bool,days:int)
function Max(a:real,b:real):real {if a>b then a else b}
function Min(a:real,b:real):real {if a<b then a else b}
function A(x:real):real {if x<0.0 then -x else x}
function Div(a:real,b:real):real {if b==0.0 then 0.0 else a/b}
opaque function R(x:real,k:real):real requires k>0.0 {(if x<0.0 then -1.0 else 1.0)*((A(x)*k+0.5).Floor as real)/k}
function F6(x:real):real { R(x,1000000.0) }
function Step(s:int):int {(1664525*s+1013904223)%4294967296}
function U(s:int):real {(s as real)/4294967296.0}
function Cases():seq<Shock> {[Shock(-0.42,0.06,-0.020,3.0,10.0),Shock(-0.34,0.03,-0.015,2.8,10.0),Shock(-0.45,0.012,-0.025,2.2,20.0),Shock(-0.10,0.035,0.005,4.5,5.0),Shock(-0.20,0.018,0.040,1.8,20.0),Shock(-0.30,0.020,0.005,2.4,5.0)]}
function Paths(n:nat,s:int,scale:real,shift:real,z:seq<real>,m:MathOps):seq<real> {
 if n==0 then z else var a:=Step(s);var b:=Step(a);
 var p:=m.s(-2.0*m.l(U(a)+0.000000000000001))*m.c(2.0*m.pi*U(b));
 Paths(n-1,b,scale,shift,z+[p*scale-shift],m)
}
function Sum(s:seq<real>):real {if |s|==0 then 0.0 else s[0]+Sum(s[1..])}
function Merge(a:seq<real>,b:seq<real>):seq<real> decreases |a|+|b| {
 if |a|==0 then b else if |b|==0 then a else if a[0]<=b[0] then [a[0]]+Merge(a[1..],b) else [b[0]]+Merge(a,b[1..])
}
function Sort(a:seq<real>):seq<real> {if |a|<2 then a else var j:=|a|/2; Merge(Sort(a[..j]),Sort(a[j..]))}
function Count(a:Input):int {var k:=((a.n as real)*(1.0-a.conf)).Floor;if k>0 then k else 1}
datatype Stats = Stats(v:real,e:real)
opaque function Sim(a:Input,s:int,v:real,h:real,l:real,m:MathOps):Stats {
 var p:=Sort(Paths(a.n,s,a.v*v*m.s(h/250.0),l,[],m));var k:=Count(a);
 if 0<k<=|p| then Stats(-p[k-1],Div(-Sum(p[..k]),k as real)) else Stats(0.0,0.0)
}
function Calc(a:Input,b:Shock,i:nat,m:MathOps):Loss {
 var e:=a.e*A(b.e)*a.v/0.15;var c:=a.c*b.c*10.0;var r:=a.d*Max(0.0,b.r);
 var raw:=e+c+r;var tot:=Min(raw,0.90);var z:=Sim(a,a.seed+(i as int)*100+1,b.v,b.h,tot,m);
 Loss(F6(e),F6(c),F6(r),F6(raw),F6(tot),raw>0.90,F6(z.v),F6(z.e),(Div(tot,a.v*0.0005)+0.5).Floor)
}
function Losses(a:Input,m:MathOps):seq<Loss> {
 var bs:=Cases();seq(|bs|,i requires 0<=i<|bs|=>Calc(a,bs[i],i,m))
}
function Pick(z:seq<Loss>,i:nat,b:nat):nat
 requires b<|z| && i<=|z|
 ensures Pick(z,i,b)<|z|
 decreases |z|-i
 {if i==|z| then b else Pick(z,i+1,if z[i].tot>z[b].tot then i else b)}
function Cap(z:seq<Loss>):bool {if |z|==0 then false else z[0].cap || Cap(z[1..])}
function Band(m:real,l:real):int {if m>=3.0 || l>=0.30 then 2 else if m>=1.8 || l>=0.15 then 1 else 0}
function Capital(m:real):int {if m>=3.0 then 2 else if m>=1.8 then 1 else 0}
opaque function Ratio(x:real,y:real):real {if y>0.0 then Div(x,y) else 1.0}
method TwinCompute(a:Input,m:MathOps) returns(o:Out)
 ensures o.losses==Losses(a,m)
 ensures o.worst==Pick(o.losses,1,0)
 ensures o.wloss==o.losses[Pick(o.losses,1,0)].tot
 ensures o.nv==F6(Sim(a,a.seed,1.0,10.0,0.0,m).v)
 ensures o.av==F6(Sim(a,a.seed+9999,Cases()[Pick(o.losses,1,0)].v,Cases()[Pick(o.losses,1,0)].h,o.wloss,m).v)
 ensures o.ae==F6(Sim(a,a.seed+9999,Cases()[Pick(o.losses,1,0)].v,Cases()[Pick(o.losses,1,0)].h,o.wloss,m).e)
 ensures o.mul==R(Ratio(Sim(a,a.seed+9999,Cases()[Pick(o.losses,1,0)].v,Cases()[Pick(o.losses,1,0)].h,o.wloss,m).v,Sim(a,a.seed,1.0,10.0,0.0,m).v),10000.0)
 ensures o.verdict==Band(Ratio(Sim(a,a.seed+9999,Cases()[Pick(o.losses,1,0)].v,Cases()[Pick(o.losses,1,0)].h,o.wloss,m).v,Sim(a,a.seed,1.0,10.0,0.0,m).v),o.wloss)
 ensures o.capital==Capital(Ratio(Sim(a,a.seed+9999,Cases()[Pick(o.losses,1,0)].v,Cases()[Pick(o.losses,1,0)].h,o.wloss,m).v,Sim(a,a.seed,1.0,10.0,0.0,m).v))
 ensures o.cap==Cap(o.losses)
 ensures o.days==o.losses[Pick(o.losses,1,0)].days
{
 var z:=Losses(a,m);var b:=Cases();var w:=Pick(z,1,0);var loss:=z[w].tot;
 var v:=Sim(a,a.seed,1.0,10.0,0.0,m).v; var agg:=Sim(a,a.seed+9999,b[w].v,b[w].h,loss,m);
 var mu:=Ratio(agg.v,v);
 o:=Out(z,w,loss,F6(v),F6(agg.v),F6(agg.e),R(mu,10000.0),Band(mu,loss),Capital(mu),Cap(z),z[w].days);
}
method AssertSpec(a:Input,m:MathOps)
{
 hide *;
 reveal Losses, Cases;
 var o := TwinCompute(a,m);
  assert o.losses==Losses(a,m);
  assert o.worst==Pick(o.losses,1,0);
  assert o.wloss==o.losses[Pick(o.losses,1,0)].tot;
  assert o.nv==F6(Sim(a,a.seed,1.0,10.0,0.0,m).v);
  assert o.av==F6(Sim(a,a.seed+9999,Cases()[Pick(o.losses,1,0)].v,Cases()[Pick(o.losses,1,0)].h,o.wloss,m).v);
  assert o.ae==F6(Sim(a,a.seed+9999,Cases()[Pick(o.losses,1,0)].v,Cases()[Pick(o.losses,1,0)].h,o.wloss,m).e);
  assert o.mul==R(Ratio(Sim(a,a.seed+9999,Cases()[Pick(o.losses,1,0)].v,Cases()[Pick(o.losses,1,0)].h,o.wloss,m).v,Sim(a,a.seed,1.0,10.0,0.0,m).v),10000.0);
  assert o.verdict==Band(Ratio(Sim(a,a.seed+9999,Cases()[Pick(o.losses,1,0)].v,Cases()[Pick(o.losses,1,0)].h,o.wloss,m).v,Sim(a,a.seed,1.0,10.0,0.0,m).v),o.wloss);
  assert o.capital==Capital(Ratio(Sim(a,a.seed+9999,Cases()[Pick(o.losses,1,0)].v,Cases()[Pick(o.losses,1,0)].h,o.wloss,m).v,Sim(a,a.seed,1.0,10.0,0.0,m).v));
  assert o.cap==Cap(o.losses);
  assert o.days==o.losses[Pick(o.losses,1,0)].days;
}
method Render(a:Input,m:MathOps) returns(o:Out) {
 o:=TwinCompute(a,m);
}
lemma GeneratorExamples()
 ensures Step(42)==1083814273 && Step(Step(42))==378494188
{}
lemma Witnesses()
 ensures Band(3.0,0.0)==2 && Band(1.8,0.0)==1 && Band(1.0,0.15)==1
 ensures Capital(3.0)==2 && Capital(1.8)==1
{}
