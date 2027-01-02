datatype Inputs = Inputs(s:real,k:real,t:real,v:real,r:real,q:real,call:bool,valid:bool)
datatype Result = Result(state:int,p:real,d:real,g:real,th:real,ve:real,rh:real,d1:real,d2:real,band:int)
function Abs(x:real):real {if x<0.0 then -x else x}
function Pos(x:real):real {if x>0.0 then x else 0.0}
function Band(d:real):int {if Abs(d)>=0.7 then 2 else if Abs(d)>=0.3 then 1 else 0}
function R(x:real):real { (if x<0.0 then -1.0 else 1.0)*((Abs(x)*1000000.0+0.5).Floor as real)/1000000.0 }
function Div(a:real,b:real):real {if b==0.0 then 0.0 else a/b}
function State(a:Inputs):int {if !a.valid || a.s<=0.0 || a.k<=0.0 then 0 else if a.v<0.0 then 1 else if a.t<=0.0 then 2 else if a.v==0.0 then 3 else 4}
function Cdf(x:real,e:real->real):real {
  var z:=1.0/(1.0+0.2316419*Abs(x));
  var p:=0.3989422820*e(-x*x/2.0)*z*(0.3193815+z*(-0.3565638+z*(1.7814779+z*(-1.8212560+z*1.3302744))));
  if x>=0.0 then 1.0-p else p
}
function Pdf(x:real,e:real->real):real {e(-0.5*x*x)/2.5066282746}
datatype Work = Work(x:real,y:real,u:real,w:real,z:real,ca:real,cb:real,pa:real,pb:real,pdf:real,fwd:real,sgn:real)
function Context(a:Inputs,e:real->real,l:real->real,sq:real->real):Work {
  var st:=State(a);var z:=if st==4 then sq(a.t) else 0.0;
  var x:=if st==4 then Div(l(Div(a.s,a.k))+(a.r-a.q+0.5*a.v*a.v)*a.t,a.v*z) else 0.0;
  var y:=x-a.v*z;
  var u:=if st>=3 then e(-a.q*a.t) else 0.0;
  var w:=if st>=3 then e(-a.r*a.t) else 0.0;
  var sgn:=if a.call then 1.0 else -1.0;
  if st==4 then Work(x,y,u,w,z,Cdf(x,e),Cdf(y,e),Cdf(-x,e),Cdf(-y,e),Pdf(x,e),0.0,sgn)
  else Work(0.0,0.0,u,w,0.0,0.0,0.0,0.0,0.0,0.0,sgn*(a.s*u-a.k*w),sgn)
}
method TwinCompute(a:Inputs,w:Work) returns(o:Result)
  ensures o.state==State(a)
  ensures o.p==(if o.state<2 then 0.0 else if o.state==2 then Pos((if a.call then 1.0 else -1.0)*(a.s-a.k)) else if o.state==3 then R(Pos(w.fwd)) else R(if a.call then a.s*w.u*w.ca-a.k*w.w*w.cb else a.k*w.w*w.pb-a.s*w.u*w.pa))
  ensures o.d==(if o.state<2 then 0.0 else if o.state==2 then (if a.call && a.s>a.k then 1.0 else if !a.call && a.s<a.k then -1.0 else 0.0) else if o.state==3 then R(if w.fwd>0.0 then w.sgn*w.u else 0.0) else R(w.u*(if a.call then w.ca else w.ca-1.0)))
  ensures o.g==(if o.state==4 then R(Div(w.u*w.pdf,a.s*a.v*w.z)) else 0.0)
  ensures o.ve==(if o.state==4 then R(a.s*w.u*w.z*w.pdf/100.0) else 0.0)
  ensures o.rh==(if o.state==4 then R(w.sgn*a.k*a.t*w.w*(if a.call then w.cb else w.pb)/100.0) else if o.state==3 && w.fwd>0.0 then R(w.sgn*a.k*a.t*w.w/100.0) else 0.0)
  ensures o.th==(if o.state==4 then R((Div(-a.s*a.v*w.u*w.pdf,2.0*w.z)+w.sgn*(-a.r*a.k*w.w*(if a.call then w.cb else w.pb)+a.q*a.s*w.u*(if a.call then w.ca else w.pa)))/365.0) else if o.state==3 && w.fwd>0.0 then R(w.sgn*(-a.r*a.k*w.w+a.q*a.s*w.u)/365.0) else 0.0)
  ensures o.d1==(if o.state==4 then R(w.x) else 0.0)
  ensures o.d2==(if o.state==4 then R(w.y) else 0.0)
  ensures o.band==(if o.state==4 then Band(w.u*(if a.call then w.ca else w.ca-1.0)) else if o.state==3 && w.fwd>0.0 then Band(w.sgn*w.u) else 0)
{
  var st:=State(a);
  if st<2 {o:=Result(st,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0);}
  else if st==2 {
    var cp:=if a.call then a.s-a.k else a.k-a.s;
    o:=Result(st,Pos(cp),if cp>0.0 then (if a.call then 1.0 else -1.0) else 0.0,0.0,0.0,0.0,0.0,0.0,0.0,0);
  } else if st==3 {
    var d:=if w.fwd>0.0 then w.sgn*w.u else 0.0;
    var th:=if w.fwd>0.0 then w.sgn*(-a.r*a.k*w.w+a.q*a.s*w.u)/365.0 else 0.0;
    var rh:=if w.fwd>0.0 then w.sgn*a.k*a.t*w.w/100.0 else 0.0;
    o:=Result(st,R(Pos(w.fwd)),R(d),0.0,R(th),0.0,R(rh),0.0,0.0,Band(d));
  } else {
    var p:=if a.call then a.s*w.u*w.ca-a.k*w.w*w.cb else a.k*w.w*w.pb-a.s*w.u*w.pa;
    var d:=w.u*(if a.call then w.ca else w.ca-1.0);
    var th:=(Div(-a.s*a.v*w.u*w.pdf,2.0*w.z)+w.sgn*(-a.r*a.k*w.w*(if a.call then w.cb else w.pb)+a.q*a.s*w.u*(if a.call then w.ca else w.pa)))/365.0;
    o:=Result(st,R(p),R(d),R(Div(w.u*w.pdf,a.s*a.v*w.z)),R(th),R(a.s*w.u*w.z*w.pdf/100.0),R(w.sgn*a.k*a.t*w.w*(if a.call then w.cb else w.pb)/100.0),R(w.x),R(w.y),Band(d));
  }
}
method AssertSpec(a:Inputs,w:Work) {
  hide *;
  var o := TwinCompute(a,w);
  assert o.state==State(a);
  assert o.p==(if o.state<2 then 0.0 else if o.state==2 then Pos((if a.call then 1.0 else -1.0)*(a.s-a.k)) else if o.state==3 then R(Pos(w.fwd)) else R(if a.call then a.s*w.u*w.ca-a.k*w.w*w.cb else a.k*w.w*w.pb-a.s*w.u*w.pa));
  assert o.d==(if o.state<2 then 0.0 else if o.state==2 then (if a.call && a.s>a.k then 1.0 else if !a.call && a.s<a.k then -1.0 else 0.0) else if o.state==3 then R(if w.fwd>0.0 then w.sgn*w.u else 0.0) else R(w.u*(if a.call then w.ca else w.ca-1.0)));
  assert o.g==(if o.state==4 then R(Div(w.u*w.pdf,a.s*a.v*w.z)) else 0.0);
  assert o.ve==(if o.state==4 then R(a.s*w.u*w.z*w.pdf/100.0) else 0.0);
  assert o.rh==(if o.state==4 then R(w.sgn*a.k*a.t*w.w*(if a.call then w.cb else w.pb)/100.0) else if o.state==3 && w.fwd>0.0 then R(w.sgn*a.k*a.t*w.w/100.0) else 0.0);
  assert o.th==(if o.state==4 then R((Div(-a.s*a.v*w.u*w.pdf,2.0*w.z)+w.sgn*(-a.r*a.k*w.w*(if a.call then w.cb else w.pb)+a.q*a.s*w.u*(if a.call then w.ca else w.pa)))/365.0) else if o.state==3 && w.fwd>0.0 then R(w.sgn*(-a.r*a.k*w.w+a.q*a.s*w.u)/365.0) else 0.0);
  assert o.d1==(if o.state==4 then R(w.x) else 0.0);
  assert o.d2==(if o.state==4 then R(w.y) else 0.0);
  assert o.band==(if o.state==4 then Band(w.u*(if a.call then w.ca else w.ca-1.0)) else if o.state==3 && w.fwd>0.0 then Band(w.sgn*w.u) else 0);
}
method Render(a:Inputs,e:real->real,l:real->real,sq:real->real) returns(o:Result) {
  o:=TwinCompute(a,Context(a,e,l,sq));
}
lemma Examples()
  ensures Band(-0.7)==2 && Band(0.3)==1 && Band(0.299)==0
  ensures R(-0.0000005)==-0.000001 && R(0.00000049)==0.0
  ensures State(Inputs(100.0,100.0,1.0,0.0,0.0,0.0,true,true))==3
{}
