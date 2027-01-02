datatype MathOps = MathOps(e:real->real,l:real->real,s:real->real,c:real->real,si:real->real,pi:real,f:real->real)
datatype Input = Input(na:nat,np:nat,h:real,conf:real,rho:real,value:real,seed:int)
datatype Norms = Norms(seed:int,draw:seq<real>)
datatype Setup = Setup(vol:real,mc:seq<real>,alpha:real,scale:real,z:real,phi:real)
datatype Out = Out(mv:real,me:real,pv:real,pe:real,hv:real,vol:real,vd:real,ed:real,verdict:int,tail:bool)
function Max(a:real,b:real):real {if a>b then a else b}
function A(x:real):real {if x<0.0 then -x else x}
function Div(a:real,b:real):real {if b==0.0 then 0.0 else a/b}
opaque function R(x:real,k:real):real requires k>0.0 {(if x<0.0 then -1.0 else 1.0)*((A(x)*k+0.5).Floor as real)/k}
function Step(s:int):int {(1664525*s+1013904223)%4294967296}
function U(s:int):real {(s as real)/4294967295.0}
function Dot(a:seq<real>,b:seq<real>):real {if |a|==0 || |b|==0 then 0.0 else a[0]*b[0]+Dot(a[1..],b[1..])}
function At(a:seq<real>,i:int):real {if 0<=i<|a| then a[i] else 0.0}
function Row(rest:seq<seq<real>>,row:seq<real>,r:real,m:MathOps):seq<real> {
 if |rest|==0 then row+[m.f(m.s(Max(0.0,1.0-Dot(row,row))))] else
 var b:=rest[0];var k:=|row|;
 Row(rest[1..],row+[m.f(Div(r-Dot(row,b),At(b,k)))],r,m)
}
function Cholesky(n:nat,rows:seq<seq<real>>,r:real,m:MathOps):seq<seq<real>> {
 if n==0 then rows else Cholesky(n-1,rows+[Row(rows,[],r,m)],r,m)
}
function Draws(n:nat,s:int,out:seq<real>,m:MathOps):Norms decreases n {
 if n==0 then Norms(s,out) else
 var a:=Step(s);var b:=Step(a);var k:=m.s(-2.0*m.l(U(a)+0.0000000001));var ang:=2.0*m.pi*U(b);
 if n==1 then Norms(b,out+[k*m.c(ang)]) else Draws(n-2,b,out+[k*m.c(ang),k*m.si(ang)],m)
}
function DotF(a:seq<real>,b:seq<real>,acc:real,f:real->real):real {
 if |a|==0 || |b|==0 then acc else DotF(a[1..],b[1..],f(acc+a[0]*b[0]),f)
}
function Pnl(rows:seq<seq<real>>,v:seq<real>,z:seq<real>,f:real->real):real {
 if |rows|==0 || |v|==0 then 0.0 else v[0]*DotF(rows[0],z,0.0,f)+Pnl(rows[1..],v[1..],z,f)
}
function Paths(n:nat,rows:seq<seq<real>>,v:seq<real>,s:int,out:seq<real>,m:MathOps):seq<real> {
 if n==0 then out else var z:=Draws(|v|,s,[],m);Paths(n-1,rows,v,z.seed,out+[m.f(Pnl(rows,v,z.draw,m.f))],m)
}
function Sum(s:seq<real>):real {if |s|==0 then 0.0 else s[0]+Sum(s[1..])}
function Merge(a:seq<real>,b:seq<real>):seq<real> decreases |a|+|b| {
 if |a|==0 then b else if |b|==0 then a else if a[0]<=b[0] then [a[0]]+Merge(a[1..],b) else [b[0]]+Merge(a,b[1..])
}
function Sort(a:seq<real>):seq<real> {if |a|<2 then a else var j:=|a|/2; Merge(Sort(a[..j]),Sort(a[j..]))}
function Inv(p:real,m:MathOps):real {
 var t:=m.s(-2.0*m.l(if p<0.5 then p else 1.0-p));
 var x:=t-Div(2.515517+t*(0.802853+t*0.010328),1.0+t*(1.432788+t*(0.189269+t*0.001308)));
 if p<0.5 then -x else x
}
function Prep(a:Input,m:MathOps):Setup {
 var all:seq<real>:=[0.25,0.20,0.18,0.30,0.15,0.22,0.28,0.16,0.24,0.19];
 var vols:=all[..(if a.na<|all| then a.na else |all|)];var sd:=Dot(vols,vols);var sv:=Sum(vols);
 var vol:=m.s(Div(sd+a.rho*(sv*sv-sd),(a.na as real)*(a.na as real)));
 var scale:=m.s(a.h/252.0);
 var v:=seq(|vols|, i requires 0<=i<|vols| => Div(vols[i]*scale,a.na as real));
 var z:=Inv(a.conf,m);
 Setup(vol,Sort(Paths(a.np,Cholesky(a.na,[],a.rho,m),v,a.seed,[],m)),1.0-a.conf,scale,z,Div(m.e(-z*z/2.0),m.s(2.0*m.pi)))
}
function Idx(n:nat,alpha:real):nat {var k:=((n as real)*alpha).Floor-1;if n==0 || k<0 then 0 else if k>=n then n-1 else k}
opaque function Tail(z:seq<real>,alpha:real):real {
 if |z|==0 then 0.0 else var k:=Idx(|z|,alpha)+1;var j:=if k<=|z| then k else |z|;
 -Sum(z[..j])/(j as real)
}
function Band(x:real):int {if x>0.10 then 2 else if x>0.05 then 1 else 0}
method TwinCompute(a:Input,t:Setup) returns(o:Out)
 ensures o.mv==R(-At(t.mc,Idx(|t.mc|,t.alpha)),1000000.0)
 ensures o.me==R(Tail(t.mc,t.alpha),1000000.0)
 ensures o.pv==R(t.vol*t.scale*t.z,1000000.0)
 ensures o.pe==R(Div(t.vol*t.scale*t.phi,t.alpha),1000000.0)
 ensures o.hv==o.mv
 ensures o.vol==R(t.vol*t.scale*100.0,10000.0)
 ensures o.vd==R(-At(t.mc,Idx(|t.mc|,t.alpha))*a.value,10000.0)
 ensures o.ed==R(Tail(t.mc,t.alpha)*a.value,10000.0)
 ensures o.verdict==Band(-At(t.mc,Idx(|t.mc|,t.alpha)))
 ensures o.tail==(Tail(t.mc,t.alpha)> -At(t.mc,Idx(|t.mc|,t.alpha))*1.5)
{
 var v:=-At(t.mc,Idx(|t.mc|,t.alpha));var e:=Tail(t.mc,t.alpha);
 o:=Out(R(v,1000000.0),R(e,1000000.0),R(t.vol*t.scale*t.z,1000000.0),R(Div(t.vol*t.scale*t.phi,t.alpha),1000000.0),R(v,1000000.0),R(t.vol*t.scale*100.0,10000.0),R(-At(t.mc,Idx(|t.mc|,t.alpha))*a.value,10000.0),R(Tail(t.mc,t.alpha)*a.value,10000.0),Band(v),e>v*1.5);
}
method AssertSpec(a:Input,t:Setup) {
 hide *;
 var o := TwinCompute(a,t);
  assert o.mv==R(-At(t.mc,Idx(|t.mc|,t.alpha)),1000000.0);
  assert o.me==R(Tail(t.mc,t.alpha),1000000.0);
  assert o.pv==R(t.vol*t.scale*t.z,1000000.0);
  assert o.pe==R(Div(t.vol*t.scale*t.phi,t.alpha),1000000.0);
  assert o.hv==o.mv;
  assert o.vol==R(t.vol*t.scale*100.0,10000.0);
  assert o.vd==R(-At(t.mc,Idx(|t.mc|,t.alpha))*a.value,10000.0);
  assert o.ed==R(Tail(t.mc,t.alpha)*a.value,10000.0);
  assert o.verdict==Band(-At(t.mc,Idx(|t.mc|,t.alpha)));
  assert o.tail==(Tail(t.mc,t.alpha)> -At(t.mc,Idx(|t.mc|,t.alpha))*1.5);
}
method Render(a:Input,m:MathOps) returns(o:Out) {
 o:=TwinCompute(a,Prep(a,m));
}
lemma GeneratorExamples()
 ensures Step(42)==1083814273 && Step(Step(42))==378494188
{}
lemma Witnesses()
 ensures Band(0.10)==1 && Band(0.05)==0 && Band(0.10001)==2
 ensures Idx(100,0.025)==1 && Idx(100,0.001)==0
{}
