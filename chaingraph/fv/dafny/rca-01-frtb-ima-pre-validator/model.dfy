datatype Pos = Pos(w:real,v:real,c:int,d:real,n:bool)
datatype Res = Res(es:real, und:real, nm:real, ratio:real, status:int, ima:real, sa:real, cap:real, binding:bool, classes:seq<real>, hasN:bool, verdict:int)
function Max(a:real,b:real):real { if a>b then a else b }
function Abs(a:real):real { if a<0.0 then -a else a }
function Sum(s:seq<real>):real { if |s|==0 then 0.0 else s[0]+Sum(s[1..]) }
function Merge(a:seq<real>,b:seq<real>):seq<real> decreases |a|+|b| {
  if |a|==0 then b else if |b|==0 then a else if a[0]<=b[0] then [a[0]]+Merge(a[1..],b) else [b[0]]+Merge(a,b[1..])
}
function Sort(a:seq<real>):seq<real> {
  if |a|<2 then a else var m:=|a|/2; Merge(Sort(a[..m]),Sort(a[m..]))
}
function Tail(a:seq<real>,k:int):real requires k>0 {
  var b:=Sort(a); -Sum(b[..(if k<|b| then k else |b|)])/(k as real)
}
function Count(n:nat,c:real):int ensures Count(n,c)>0 {
  var q:=((n as real)*(1.0-c)).Floor; if q>1 then q else 1
}
function Pnl(p:seq<Pos>,z:seq<real>,sqrt:real->real):real {
  if |p|==0 || |z|==0 then 0.0 else p[0].w*p[0].v*z[0]*sqrt(p[0].d/250.0)+Pnl(p[1..],z[1..],sqrt)
}
function Draws(p:seq<Pos>,z:seq<seq<real>>,sqrt:real->real):seq<real> {
  seq(|z|,i requires 0<=i<|z| => Pnl(p,z[i],sqrt))
}
function Class(p:seq<Pos>,c:int):seq<Pos> {
  if |p|==0 then [] else (if p[0].c==c then [p[0]] else [])+Class(p[1..],c)
}
function N(p:seq<Pos>):seq<Pos> {
  if |p|==0 then [] else (if p[0].n then [p[0]] else [])+N(p[1..])
}
function Und(p:seq<Pos>,sqrt:real->real):real {
  if |p|==0 then 0.0 else Abs(p[0].w)*p[0].v*sqrt(p[0].d/250.0)*2.326+Und(p[1..],sqrt)
}
function V(p:seq<Pos>):real {
  if |p|==0 then 0.0 else var a:=p[0]; a.w*a.w*a.v*a.v*(a.d/250.0)+V(p[1..])
}
function Ratio(a:seq<real>,p:seq<Pos>,sqrt:real->real):real {
  if |a|==0 || V(p)+0.000000000000001==0.0 then 0.0 else
    var m:=Sum(a)/(|a| as real);
    var sq:=seq(|a|,i requires 0<=i<|a|=> (a[i]-m)*(a[i]-m));
    sqrt((Sum(sq)/(|a| as real))/(V(p)+0.000000000000001))
}
function Status(r:real):int {
  if 0.8<=r<=1.2 then 2 else if 0.6<=r<=1.5 then 1 else 0
}
// 0 = convergence poor, 1 = floor binding or amber, 2 = nominal.
function Verdict(status:int,binding:bool):int {
  if status==0 then 0 else if status==1 || binding then 1 else 2
}
function ByClass(p:seq<Pos>,cz:seq<seq<seq<real>>>,k:int,s:real->real):seq<real> requires k>0 {
  seq(|cz|,i requires 0<=i<|cz|=> Tail(Draws(Class(p,i),cz[i],s),k))
}
function Surcharge(p:seq<Pos>,nz:seq<seq<real>>,k:int,s:real->real):real requires k>0 {
  Max(0.0,1.5*Tail(Draws(N(p),nz,s),k))
}
method TwinCompute(p:seq<Pos>,z:seq<seq<real>>,cz:seq<seq<seq<real>>>,nz:seq<seq<real>>,c:real,s:real->real) returns(o:Res)
  ensures o.es==Tail(Draws(p,z,s),Count(|z|,c))
  ensures o.und==Und(p,s)
  ensures o.nm==Surcharge(p,nz,Count(|z|,c),s) && o.hasN==(|N(p)|>0)
  ensures o.ratio==Ratio(Draws(p,z,s),p,s) && o.status==Status(o.ratio)
  ensures o.ima==1.5*o.es+o.nm && o.sa==1.25*o.es
  ensures o.cap==Max(o.ima,o.sa) && o.binding==(o.ima<o.sa)
  ensures o.classes==ByClass(p,cz,Count(|z|,c),s)
  ensures o.verdict==Verdict(o.status,o.binding)
{
  var k:=Count(|z|,c); var a:=Draws(p,z,s); var es:=Tail(a,k);
  var nm:=Surcharge(p,nz,k,s); var r:=Ratio(a,p,s);
  var ima:=1.5*es+nm; var sa:=1.25*es;
  o:=Res(es,Und(p,s),nm,r,Status(r),ima,sa,Max(ima,sa),ima<sa,ByClass(p,cz,k,s),|N(p)|>0,Verdict(Status(r),ima<sa));
}
method AssertSpec(p:seq<Pos>,z:seq<seq<real>>,cz:seq<seq<seq<real>>>,nz:seq<seq<real>>,c:real,s:real->real) {
  hide *;
  var o:=TwinCompute(p,z,cz,nz,c,s);
  assert o.es==Tail(Draws(p,z,s),Count(|z|,c));
  assert o.und==Und(p,s);
  assert o.nm==Surcharge(p,nz,Count(|z|,c),s) && o.hasN==(|N(p)|>0);
  assert o.ratio==Ratio(Draws(p,z,s),p,s) && o.status==Status(o.ratio);
  assert o.ima==1.5*o.es+o.nm && o.sa==1.25*o.es;
  assert o.cap==Max(o.ima,o.sa) && o.binding==(o.ima<o.sa);
  assert o.classes==ByClass(p,cz,Count(|z|,c),s);
  assert o.verdict==Verdict(o.status,o.binding);
}
function Round(x:real,d:int):int requires d>0 {
  var n:=((Abs(x)*(d as real))+0.5).Floor; if x<0.0 then -n else n
}
function Positions(u:seq<seq<real>>,nc:int,rate:real):seq<Pos> requires nc>0 {
  if |u|==0 then [] else
    var x:=u[0];
    (if |x|<5 then [] else
      var j:=(x[3]*(nc as real)).Floor % nc;
      var days:seq<real>:=[10.0,20.0,40.0,60.0,120.0];
      [Pos((x[0]*0.06+0.01)*(if x[1]>0.5 then 1.0 else -1.0),x[2]*0.15+0.05,j,if j<|days| then days[j] else 10.0,x[4]<rate)]) + Positions(u[1..],nc,rate)
}
datatype U = U(a:real,b:real)
function Norm(x:U,pi:real,s:real->real,l:real->real,cos:real->real):real {
  s(-2.0*l(x.a+0.000000000000001))*cos(2.0*pi*x.b)
}
function At(z:seq<U>,i:nat,j:nat,n:nat,w:nat):U
  requires i<n && j<w && n*w<=|z|
{
  assert i*w+j < (i+1)*w;
  assert (i+1)*w <= n*w;
  z[i*w+j]
}
function Compile(z:seq<U>,n:nat,w:nat,pi:real,s:real->real,l:real->real,cos:real->real):seq<seq<real>> {
  if n*w>|z| then [] else
  seq(n,i requires 0<=i<n => seq(w,j requires 0<=j<w => Norm(At(z,i,j,n,w),pi,s,l,cos)))
}
method Run(u:seq<seq<real>>,nc:int,n:nat,rate:real,z:seq<U>,cz:seq<seq<U>>,nz:seq<U>,c:real,pi:real,s:real->real,l:real->real,cos:real->real) returns(out:seq<int>) requires nc>0 {
  var p:=Positions(u,nc,rate);
  var cs:=seq(|cz|,i requires 0<=i<|cz| => Compile(cz[i],n,|Class(p,i)|,pi,s,l,cos));
  out:=Render(p,Compile(z,n,|p|,pi,s,l,cos),cs,Compile(nz,n,|N(p)|,pi,s,l,cos),c,s);
}
method Render(p:seq<Pos>,z:seq<seq<real>>,cz:seq<seq<seq<real>>>,nz:seq<seq<real>>,c:real,s:real->real) returns(out:seq<int>) {
  var o:=TwinCompute(p,z,cz,nz,c,s);
  out:=[Round(o.es,100),Round(o.und,100),Round(o.nm,100),Round(o.ratio,10000),o.status,Round(o.ima,100),Round(o.sa,100),Round(o.cap,100),if o.binding then 1 else 0,if o.hasN then 1 else 0,o.verdict]+seq(|o.classes|,i requires 0<=i<|o.classes|=>Round(o.classes[i],100));
}
lemma ExampleCountAndStatus()
  ensures Count(1000,0.975)==25
  ensures Status(1.0)==2 && Status(0.7)==1 && Status(2.0)==0
{ }
lemma ExampleTail()
  ensures Tail([1.0,-2.0],1)==2.0
{
  var a:=[1.0,-2.0];
  assert a[..1]==[1.0] && a[1..]==[-2.0];
  assert Merge([1.0],[-2.0])==[-2.0]+Merge([1.0],[]);
  assert Sort(a)==[-2.0,1.0];
  assert Sort(a)[..1]==[-2.0];
}
lemma ExampleVerdict()
  ensures Verdict(0,true)==0 && Verdict(1,false)==1 && Verdict(2,true)==1 && Verdict(2,false)==2
{ }
