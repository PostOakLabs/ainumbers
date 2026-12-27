datatype MathOps = MathOps(e:real->real,l:real->real,s:real->real,n:real->real)
datatype Input = Input(n:nat,c:int,rate:real,lgd:real,mat:real,th:real,seed:int)
datatype Loan = Loan(pd:real,ead:real,d:bool)
datatype Tot = Tot(p:real,e:real,l:real,d:nat,h:nat)
datatype Fit = Fit(auc:real,ks:real)
datatype Out = Out(verdict:int,auc:real,ks:real,gini:real,pd:real,ead:int,el:int,irb:int,sa:int,irc:int,sac:int,save:real,n:nat,d:nat,high:nat,warn:bool)
function Max(a:real,b:real):real {if a>b then a else b}
function Min(a:real,b:real):real {if a<b then a else b}
function A(x:real):real {if x<0.0 then -x else x}
function Div(a:real,b:real):real {if b==0.0 then 0.0 else a/b}
opaque function R(x:real):real {(if x<0.0 then -1.0 else 1.0)*((A(x)*1000000.0+0.5).Floor as real)/1000000.0}
function Money(x:real):int {(x+0.5).Floor}
function Step(s:int):int {(1664525*s+1013904223)%4294967296}
function U(s:int):real {(s as real)/4294967296.0}
function Sector(s:int):real {
 var r:seq<real>:=[0.2,0.5,0.35,0.25,0.15,0.45,0.55,0.4];r[((U(s)*8.0).Floor)%8]
}
function Loans(n:nat,s:int,a:Input,z:seq<Loan>,m:MathOps):seq<Loan> {
 if n==0 then z else
 var x1:=Step(s);var x2:=Step(x1);var x3:=Step(x2);var x4:=Step(x3);var x5:=Step(x4);var x6:=Step(x5);var x7:=Step(x6);var x8:=Step(x7);
 var ld:=(Min(U(x1)*0.9+0.1,1.0)+U(x2)*0.6+0.1)/2.0;
 var credit:=1.0-((Money(U(x3)*400.0+400.0)-400) as real)/400.0;
 var emp:=if U(x4)>0.15 then 1.0 else 0.0;
 var logit:=-2.5+2.5*ld+3.0*credit-1.2*emp+1.5*Sector(x5)+0.8*U(x6);
 var p:=Min(Max(Div(1.0,1.0+m.e(-logit)),0.001),0.999);
 var d:=U(x7)<Min(p*(a.rate/0.07),0.99);
 Loans(n-1,x8,a,z+[Loan(p,U(x8)*900000.0+50000.0,d)],m)
}
function Merge(a:seq<Loan>,b:seq<Loan>):seq<Loan> decreases |a|+|b| {
 if |a|==0 then b else if |b|==0 then a else if a[0].pd>=b[0].pd then [a[0]]+Merge(a[1..],b) else [b[0]]+Merge(a,b[1..])
}
function Sort(a:seq<Loan>):seq<Loan> {if |a|<2 then a else var j:=|a|/2; Merge(Sort(a[..j]),Sort(a[j..]))}
function Totals(a:Input,z:seq<Loan>,t:Tot):Tot {
 if |z|==0 then t else var l:=z[0];
 Totals(a,z[1..],Tot(t.p+l.pd,t.e+l.ead,t.l+l.pd*a.lgd*l.ead,t.d+(if l.d then 1 else 0),t.h+(if l.pd>=a.th then 1 else 0)))
}
function Roc(z:seq<Loan>,nd:real,nn:real,d:real,n:real,area:real,ks:real):Fit {
 if |z|==0 then Fit(area+(1.0-Div(n,nn))*(Div(d,nd)+1.0)/2.0,ks) else
 var y:=d+(if z[0].d then 1.0 else 0.0);var x:=n+(if z[0].d then 0.0 else 1.0);
 var a:=area+Div(x-n,nn)*Div(y+d,nd)/2.0;
 Roc(z[1..],nd,nn,y,x,a,Max(ks,A(Div(y,nd)-Div(x,nn))))
}
function Inv(p:real,m:MathOps):real {
 var t:=m.s(-2.0*m.l(if p<0.5 then p else 1.0-p));
 var x:=t-Div(2.515517+t*(0.802853+t*0.010328),1.0+t*(1.432788+t*(0.189269+t*0.001308)));
 if p<0.5 then -x else x
}
function W(c:int):real {if c==0 then 0.35 else if c==3 then 1.0 else 0.75}
opaque function IRB(a:Input,pd:real,m:MathOps):real {
 var p:=Max(pd,0.0003);var t:=Div(1.0-m.e(-50.0*p),1.0-m.e(-50.0));
 var r:=if a.c==0 then 0.15 else if a.c==2 then 0.04 else 0.12*t+0.24*(1.0-t);
 var k:=0.11852-0.05478*m.l(p);var b:=k*k;
 var adj:=Div(1.0+(a.mat-2.5)*b,1.0-1.5*b);
 var inner:=Div(Inv(p,m),m.s(1.0-r))+m.s(Div(r,1.0-r))*Inv(0.999,m);
 12.5*Max(a.lgd*m.n(inner)*adj-p*a.lgd,0.0)
}
function Band(g:real,p:real):int {if g<0.40 || p>0.10 then 1 else if g<0.60 then 2 else 3}
function Pd(a:Input,t:Tot):real {Div(t.p,a.n as real)}
function I(a:Input,t:Tot,m:MathOps):real {t.e*IRB(a,Pd(a,t),m)}
function S(a:Input,t:Tot):real {t.e*W(a.c)}
method TwinCompute(a:Input,t:Tot,f:Fit,m:MathOps) returns(o:Out)
 ensures o.verdict==(if t.d==0 then 0 else Band(2.0*f.auc-1.0,Pd(a,t)))
 ensures t.d>0 ==> o.auc==R(f.auc)
 ensures t.d>0 ==> o.ks==R(f.ks)
 ensures t.d>0 ==> o.gini==R(2.0*f.auc-1.0)
 ensures t.d>0 ==> o.pd==R(Pd(a,t))
 ensures t.d>0 ==> o.ead==Money(t.e)
 ensures t.d>0 ==> o.el==Money(t.l)
 ensures t.d>0 ==> o.irb==Money(I(a,t,m))
 ensures t.d>0 ==> o.sa==Money(S(a,t))
 ensures t.d>0 ==> o.irc==Money(I(a,t,m)*0.08)
 ensures t.d>0 ==> o.sac==Money(S(a,t)*0.08)
 ensures t.d>0 ==> o.save==R(Div(S(a,t)-I(a,t,m),S(a,t)))
 ensures t.d>0 ==> o.n==a.n && o.d==t.d && o.high==t.h
 ensures t.d>0 ==> o.warn==(f.auc<0.7)
{
 if t.d==0 {o:=Out(0,0.0,0.0,0.0,0.0,0,0,0,0,0,0,0.0,0,0,0,false);return;}
 var g:=2.0*f.auc-1.0;var p:=Pd(a,t);var i:=I(a,t,m);var s:=S(a,t);
 o:=Out(Band(g,p),R(f.auc),R(f.ks),R(g),R(p),Money(t.e),Money(t.l),Money(i),Money(s),Money(i*0.08),Money(s*0.08),R(Div(s-i,s)),a.n,t.d,t.h,f.auc<0.7);
}
method AssertSpec(a:Input,t:Tot,f:Fit,m:MathOps) {
 hide *;
 var o := TwinCompute(a,t,f,m);
  assert o.verdict==(if t.d==0 then 0 else Band(2.0*f.auc-1.0,Pd(a,t)));
  assert t.d>0 ==> o.auc==R(f.auc);
  assert t.d>0 ==> o.ks==R(f.ks);
  assert t.d>0 ==> o.gini==R(2.0*f.auc-1.0);
  assert t.d>0 ==> o.pd==R(Pd(a,t));
  assert t.d>0 ==> o.ead==Money(t.e);
  assert t.d>0 ==> o.el==Money(t.l);
  assert t.d>0 ==> o.irb==Money(I(a,t,m));
  assert t.d>0 ==> o.sa==Money(S(a,t));
  assert t.d>0 ==> o.irc==Money(I(a,t,m)*0.08);
  assert t.d>0 ==> o.sac==Money(S(a,t)*0.08);
  assert t.d>0 ==> o.save==R(Div(S(a,t)-I(a,t,m),S(a,t)));
  assert t.d>0 ==> o.n==a.n && o.d==t.d && o.high==t.h;
  assert t.d>0 ==> o.warn==(f.auc<0.7);
}
method Render(a:Input,m:MathOps) returns(o:Out) {
 var l:=Loans(a.n,a.seed,a,[],m);var t:=Totals(a,l,Tot(0.0,0.0,0.0,0,0));
 var r:=if t.d==0 then Fit(0.0,0.0) else Roc(Sort(l),Max(t.d as real,1.0),Max((a.n as real)-(t.d as real),1.0),0.0,0.0,0.0,0.0);
 o:=TwinCompute(a,t,r,m);
}
lemma Witnesses()
 ensures Step(42)==1083814273 && Step(Step(42))==378494188
 ensures Band(0.4,0.10)==2 && Band(0.6,0.10)==3 && Band(1.0,0.10001)==1
 ensures Money(-2.5)==-2 && Money(2.5)==3
{}
lemma {:fuel Sort,5,6} {:fuel Merge,5,6} {:fuel Roc,5,6} {:fuel Totals,5,6} CalibrationWitnesses()
{
 var l:=Loan(0.2,100.0,true);
 var h:=Loan(0.8,200.0,false);
 var tie:=Loan(0.8,400.0,true);
 var a:=Input(3,0,0.0,0.5,2.5,0.8,42);
 assert Sort([l,h,tie])==[h,tie,l];
 assert Roc([h,tie,l],2.0,1.0,0.0,0.0,0.0,0.0)==Fit(0.0,1.0);
 assert Roc([l],1.0,1.0,0.0,0.0,0.0,0.0)==Fit(1.0,1.0);
 assert Totals(a,[l,h,tie],Tot(0.0,0.0,0.0,0,0))==Tot(1.8,700.0,250.0,2,2);
 assert Sector(0)==0.2 && Sector(4294967295)==0.4;
 assert W(0)==0.35 && W(1)==0.75 && W(2)==0.75 && W(3)==1.0 && W(4)==0.75;
}
