type str = seq<int>
function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function Max(a: real, b: real): real { if a > b then a else b }
function Min(a: real, b: real): real { if a < b then a else b }
function Abs(x: real): real { if x < 0.0 then -x else x }
// toFixed: round the magnitude half up at scale k.
function Fix(x: real, k: real): real { if k == 0.0 then 0.0 else (if x < 0.0 then -1.0 else 1.0) * ((Abs(x) * k + 0.5).Floor as real) / k }
function Merge(a: seq<real>, b: seq<real>): seq<real> decreases |a| + |b| {
  if |a| == 0 then b else if |b| == 0 then a
  else if a[0] <= b[0] then [a[0]] + Merge(a[1..], b) else [b[0]] + Merge(a, b[1..])
}
function Sort(s: seq<real>): seq<real> decreases |s| {
  if |s| <= 1 then s else Merge(Sort(s[..|s| / 2]), Sort(s[|s| / 2..]))
}
function At(s: seq<real>, i: int): real { if 0 <= i < |s| then s[i] else 0.0 }
datatype DateValue = BadDate | DateValue(y:int,m:int,d:int)
datatype N = Missing | Num(v:real)
datatype Period = Period(start:str, finish:str, stub:N, pay:real, term:bool)
datatype Rev = None | Rev(index:int, mode:int, rate:N, per:N, entries:seq<Period>)
datatype Input = Input(mode:int, principal:real, per:real, rate:N, limit:real, solve:bool, plug:bool, entries:seq<Period>, rev:Rev)
datatype Row = Row(index:nat, opening:real, fraction:real, rate:real, interest:real, pay:real, principal:real, closing:real)
datatype Rows = Rows(rows:seq<Row>, err:int)
datatype Plug = Plug(rows:seq<Row>, applied:bool, amount:real, err:bool)
datatype Rate = NoRequest | Rate(value:N, annual:N, bracketed:bool, steps:nat, err:int)
datatype Remeasured = NotRemeasured | Remeasured(start:real, continuous:bool, segment:Plug)
datatype Out = Out(status:int, count:nat, per:real, rate:Rate, book:Plug, revised:Remeasured, segments:nat)

function Digits(s:str):bool { |s|==0 || (48<=s[0]<=57 && Digits(s[1..])) }
function Decimal(s:str, acc:int):int { if |s|==0 then acc else Decimal(s[1..],10*acc+s[0]-48) }
function Date(s:str):DateValue {
 if |s|!=10 || s[4]!=45 || s[7]!=45 || !Digits(s[..4]) || !Digits(s[5..7]) || !Digits(s[8..]) then BadDate else
 var y:=Decimal(s[..4],0); var m:=Decimal(s[5..7],0); var d:=Decimal(s[8..],0);
 if 1<=m<=12 && 1<=d<=31 then DateValue(y,m,d) else BadDate
}
predicate Leap(y:int) {y%400==0 || (y%4==0 && y%100!=0)}
function Jdn(d:DateValue):int requires d.DateValue? {
 var a:=(14-d.m)/12; var y:=d.y+4800-a; var m:=d.m+12*a-3;
 d.d+(153*m+2)/5+365*y+y/4-y/100+y/400-32045
}
function Days(a:DateValue,b:DateValue):int requires a.DateValue? && b.DateValue? {Jdn(b)-Jdn(a)}
function Den(y:int):real {if Leap(y) then 366.0 else 365.0}
predicate Feb(d:DateValue) {d.DateValue? && d.m==2 && d.d==(if Leap(d.y) then 29 else 28)}
function Years(y:int,end:int,v:real,fl:real->real):real decreases end-y {if y>=end then v else Years(y+1,end,fl(v+1.0),fl)}
function Fraction(mode:int,a:DateValue,b:DateValue,term:bool,fl:real->real):real requires a.DateValue? && b.DateValue? {
 if mode==4 then fl((Days(a,b) as real)/360.0) else if mode==5 then fl((Days(a,b) as real)/365.0)
 else if mode==6 then
  if a.y==b.y then fl((Days(a,b) as real)/Den(a.y)) else
  var first:=fl((Days(a,DateValue(a.y+1,1,1)) as real)/Den(a.y));
  fl(Years(a.y+1,b.y,first,fl)+fl((Days(DateValue(b.y,1,1),b) as real)/Den(b.y)))
 else
  var da:=if a.d==31 || (mode==3 && Feb(a)) then 30 else a.d;
  var db:=if (b.d==31 && (mode!=1 || da>29)) || (mode==3 && !term && Feb(b)) then 30 else b.d;
  fl(((360*(b.y-a.y)+30*(b.m-a.m)+db-da) as real)/360.0)
}
function Div(x:real,y:real,fl:real->real):real {if y==0.0 then 0.0 else fl(x/y)}
function R(x:real,k:real,fl:real->real):real {
 if k==0.0 then 0.0 else var v:=fl(x*k); fl((if v<0.0 then -1.0 else 1.0)*(fl(Abs(v)+0.5).Floor as real)/k)
}
function PeriodRate(mode:int,rate:real,per:real,frac:real,fl:real->real):real {R(fl((if mode==0 then Div(rate,per,fl) else rate)*frac),10000000000.0,fl)}
function One(i:nat,op:real,frac:real,mode:int,rate:real,per:real,p:real,fl:real->real):Row {
 var f:=R(frac,10000000000.0,fl);var r:=PeriodRate(mode,rate,per,f,fl);
 var interest:=R(fl(op*r),100.0,fl);var pri:=R(fl(p-interest),100.0,fl);
 Row(i,op,f,r,interest,p,pri,R(fl(op-pri),100.0,fl))
}
function Loop(ps:seq<Period>,op:real,mode:int,rate:real,per:real,out:seq<Row>,fl:real->real):Rows {
 if |ps|==0 then Rows(out,0) else var p:=ps[0];
 var a:=Date(p.start);var b:=Date(p.finish);var stub:=if p.stub.Num? then p.stub.v else 1.0;
 if mode==0 && !(0.0<stub<=1.0) then Rows([],5)
 else if mode!=0 && (a.BadDate? || b.BadDate?) then Rows([],4)
 else var f:=if mode==0 then stub else Fraction(mode,a,b,p.term,fl);
 var row:=One(|out|,op,f,mode,rate,per,p.pay,fl);
 Loop(ps[1..],row.closing,mode,rate,per,out+[row],fl)
}
opaque function Schedule(ps:seq<Period>,op:real,mode:int,rate:real,per:real,fl:real->real):Rows {
 if |ps|==0 then Rows([],3) else if |ps|>600 then Rows([],1) else Loop(ps,op,mode,rate,per,[],fl)
}
function Final(rows:seq<Row>,doPlug:bool,limit:real,fl:real->real):Plug {
 if !doPlug || |rows|==0 then Plug(rows,false,0.0,false) else
 var i:=|rows|-1;var last:=rows[i];var residue:=last.closing;
 if residue==0.0 then Plug(rows,false,0.0,false) else if Abs(residue)>limit then Plug(rows,false,residue,true) else
 Plug(rows[i:=last.(principal:=R(fl(last.principal+residue),100.0,fl),closing:=0.0)],true,residue,false)
}

function Pow(b:real,n:nat,out:real,fl:real->real):real decreases n {
 if n==0 then out else if n==1 then fl(out*b) else Pow(fl(b*b),n/2,if n%2==1 then fl(out*b) else out,fl)
}
function PV(ps:seq<Period>,i:nat,b:real,acc:real,fl:real->real):N {
 if |ps|==0 then Num(acc) else var d:=Pow(b,i,1.0,fl);
 if d==0.0 then Missing else PV(ps[1..],i+1,b,fl(acc+fl(ps[0].pay/d)),fl)
}
function Resid(ps:seq<Period>,principal:real,r:real,fl:real->real):N {
 var p:=PV(ps,1,fl(1.0+r),0.0,fl); if p.Num? then Num(fl(p.v-fl(0.0+principal))) else Missing
}
predicate Dep(ps:seq<Period>) { |ps|>0 && (ps[0].pay!=0.0 || Dep(ps[1..])) }
function Bisect(ps:seq<Period>,p:real,lo:real,hi:real,steps:nat,py:real,fl:real->real):Rate decreases 200-steps {
 var w:=fl(hi-lo);var mid:=fl(lo+fl(w/2.0));var tol:=fl(0.000000001);
 if w<=tol then Rate(Num(mid),Num(fl(mid*py)),true,steps,0)
 else if steps>=200 || mid<=lo || mid>=hi then Rate(Missing,Missing,true,steps,2)
 else var z:=Resid(ps,p,mid,fl); if z.Missing? then Rate(Missing,Missing,true,steps,2)
 else if z.v>=0.0 then Bisect(ps,p,mid,hi,steps+1,py,fl) else Bisect(ps,p,lo,mid,steps+1,py,fl)
}
function Search(ps:seq<Period>,p:real,lo:real,hi:real,cap:nat,py:real,fl:real->real):Rate decreases cap {
 if cap==0 || hi>100.0 then Rate(Missing,Missing,false,0,1) else var z:=Resid(ps,p,hi,fl);
 if z.Missing? then Rate(Missing,Missing,false,0,1) else if z.v<=0.0 then Bisect(ps,p,lo,hi,0,py,fl)
 else Search(ps,p,hi,fl(hi*2.0),cap-1,py,fl)
}
opaque function Solve(a:Input,py:real,fl:real->real):Rate {
 if !a.solve then NoRequest else if a.mode!=0 then Rate(Missing,Missing,false,0,3) else
 var z:=Resid(a.entries,a.principal,0.0,fl);
 if !Dep(a.entries) || z.Missing? || z.v<0.0 then Rate(Missing,Missing,false,0,1)
 else if z.v==0.0 then Bisect(a.entries,a.principal,0.0,0.0,0,py,fl)
 else Search(a.entries,a.principal,0.0,fl(0.000000001),96,py,fl)
}
function Annual(a:Input,r:Rate):N {if r.NoRequest? then a.rate else r.annual}
predicate Mode(k:int){0<=k<=6}
function Revised(a:Input,rows:seq<Row>,annual:real,py:real,fl:real->real):Remeasured {
 var r:=a.rev;
 if !r.Rev? || !(0<=r.index<|rows|) then NotRemeasured else
 var opening:=rows[r.index].closing;
 var s:=Schedule(r.entries,opening,if Mode(r.mode) then r.mode else a.mode,if r.rate.Num? then r.rate.v else annual,if r.per.Num? then r.per.v else py,fl);
 if s.err!=0 then NotRemeasured else Remeasured(opening,|s.rows|>0 && s.rows[0].opening==opening,Final(s.rows,a.plug,a.limit,fl))
}
function Empty():Plug {Plug([],false,0.0,false)}
method TwinCompute(a:Input,fl:real->real) returns (o:Out)
 ensures !Mode(a.mode) ==> o.status == 6 && o.count == 0
 ensures Mode(a.mode) ==> o.count == |a.entries|
 ensures Mode(a.mode) && |a.entries|>600 ==> o.status==1
 ensures o.per == Max(1.0,a.per)
 ensures Mode(a.mode) && |a.entries|<=600 ==> o.rate==Solve(a,o.per,fl)
 ensures Mode(a.mode) && |a.entries|<=600 && Annual(a,o.rate).Missing? ==> o.status==2
 ensures Mode(a.mode) && |a.entries|<=600 && Annual(a,o.rate).Num? ==> o.status==Schedule(a.entries,a.principal,a.mode,Annual(a,o.rate).v,o.per,fl).err
 ensures o.status!=0 ==> o.book==Empty() && o.revised==NotRemeasured && o.segments==0
 ensures o.status==0 ==> Annual(a,o.rate).Num? && o.book==Final(Schedule(a.entries,a.principal,a.mode,Annual(a,o.rate).v,o.per,fl).rows,a.plug,a.limit,fl)
 ensures o.status==0 && Annual(a,o.rate).Num? ==> o.revised==Revised(a,o.book.rows,Annual(a,o.rate).v,o.per,fl)
 ensures o.status==0 ==> o.segments==(if o.revised.Remeasured? then 2 else 1)
 ensures o.book.applied ==> |o.book.rows|>0 && o.book.rows[|o.book.rows|-1].closing==0.0
 ensures o.book.err ==> !o.book.applied && Abs(o.book.amount)>a.limit
{
 var py:=Max(1.0,a.per);var n:=|a.entries|;
 if !Mode(a.mode) {o:=Out(6,0,py,NoRequest,Empty(),NotRemeasured,0);return;}
 if n>600 {o:=Out(1,n,py,NoRequest,Empty(),NotRemeasured,0);return;}
 var rate:=Solve(a,py,fl);var ar:=Annual(a,rate);
 if ar.Missing? {o:=Out(2,n,py,rate,Empty(),NotRemeasured,0);return;}
 var s:=Schedule(a.entries,a.principal,a.mode,ar.v,py,fl);
 if s.err!=0 {o:=Out(s.err,n,py,rate,Empty(),NotRemeasured,0);return;}
 var p:=Final(s.rows,a.plug,a.limit,fl);var rev:=Revised(a,p.rows,ar.v,py,fl);
 o:=Out(0,n,py,rate,p,rev,if rev.Remeasured? then 2 else 1);
}
method AssertSpec(a:Input,fl:real->real) {
 hide *;
 var o := TwinCompute(a,fl);
  assert !Mode(a.mode) ==> o.status == 6 && o.count == 0;
  assert Mode(a.mode) ==> o.count == |a.entries|;
  assert Mode(a.mode) && |a.entries|>600 ==> o.status==1;
  assert o.per == Max(1.0,a.per);
  assert Mode(a.mode) && |a.entries|<=600 ==> o.rate==Solve(a,o.per,fl);
  assert Mode(a.mode) && |a.entries|<=600 && Annual(a,o.rate).Missing? ==> o.status==2;
  assert Mode(a.mode) && |a.entries|<=600 && Annual(a,o.rate).Num? ==> o.status==Schedule(a.entries,a.principal,a.mode,Annual(a,o.rate).v,o.per,fl).err;
  assert o.status!=0 ==> o.book==Empty() && o.revised==NotRemeasured && o.segments==0;
  assert o.status==0 ==> Annual(a,o.rate).Num? && o.book==Final(Schedule(a.entries,a.principal,a.mode,Annual(a,o.rate).v,o.per,fl).rows,a.plug,a.limit,fl);
  assert o.status==0 && Annual(a,o.rate).Num? ==> o.revised==Revised(a,o.book.rows,Annual(a,o.rate).v,o.per,fl);
  assert o.status==0 ==> o.segments==(if o.revised.Remeasured? then 2 else 1);
  assert o.book.applied ==> |o.book.rows|>0 && o.book.rows[|o.book.rows|-1].closing==0.0;
  assert o.book.err ==> !o.book.applied && Abs(o.book.amount)>a.limit;
}
lemma CalendarExample()
 ensures Leap(2024) && !Leap(1900) && Leap(2000)
 ensures Days(DateValue(2024,2,28),DateValue(2024,3,1))==2
{}
lemma MoneyExample()
 ensures R(-1.125,100.0,x=>x)== -1.13
 ensures One(0,100.0,1.0,0,0.12,12.0,25.0,x=>x)==Row(0,100.0,1.0,0.01,1.0,25.0,24.0,76.0)
{}
