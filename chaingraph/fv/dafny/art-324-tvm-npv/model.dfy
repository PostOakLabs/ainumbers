datatype J = Missing | Null | B(b:bool) | N(n:real) | NF(tag:int) | S(s:string) | A(xs:seq<J>) | O(fs:map<string,J>)
const Max := 9007199254740991.0
function G(j:J,k:string):J { if j.O? && k in j.fs then j.fs[k] else Missing }
function Num(x:J):real { if x.N? then x.n else 0.0 }
function Str(x:J):string { if x.S? then x.s else "" }
function Arr(x:J):seq<J> { if x.A? then x.xs else [] }
function OrNull(x:J):J { if x.Missing? then Null else x }
function Abs(x:real):real { if x<0.0 then -x else x }
function BelowBound(x:real):bool { -Max<=x<=Max }
function IntegerSafe(x:real):bool { x!=x.Floor as real || BelowBound(x) }
opaque function Safe(j:J):bool {
  match j
    case N(n) => IntegerSafe(n)
    case A(xs) => forall i | 0<=i<|xs| :: Safe(xs[i])
    case O(fs) => forall k | k in fs :: Safe(fs[k])
    case _ => true
}
function Truth(j:J):bool {
  match j
    case Missing => false
    case Null => false
    case B(b) => b
    case N(n) => n!=0.0
    case NF(t) => t!=0
    case S(s) => |s|!=0
    case _ => true
}
function Round(x:real,k:real):real requires k>0.0 { ((x*k+0.5).Floor as real)/k }
datatype DateParts = DateParts(y:J,m:J,d:J)
datatype Flow = Flow(amount:J,t:J,day:DateParts)
datatype Input = Input(raw:J,flows:seq<Flow>,valuation:DateParts,dr:J,error:string)
function DateOK(d:DateParts):bool { d.y.N? && d.m.N? && d.d.N? }
function Jdn(d:DateParts):real {
  var a:=((14.0-Num(d.m))/12.0).Floor as real; var y:=Num(d.y)+4800.0-a; var m:=Num(d.m)+12.0*a-3.0;
  Num(d.d)+(((153.0*m+2.0)/5.0).Floor as real)+365.0*y+((y/4.0).Floor as real)-((y/100.0).Floor as real)+((y/400.0).Floor as real)-32045.0
}
function Fraction(a:DateParts,b:DateParts,x:J):real {
  if !DateOK(a) || !DateOK(b) then 0.0 else if x==S("30/360") then
    var d:=if Num(a.d)==31.0 then 30.0 else Num(a.d);
    var e:=if Num(b.d)==31.0 && d==30.0 then 30.0 else Num(b.d);
    ((Num(b.y)-Num(a.y))*360.0+(Num(b.m)-Num(a.m))*30.0+e-d)/360.0
  else (Jdn(b)-Jdn(a))/(if x==S("ACT/360") then 360.0 else if x==S("ACT/ACT") then 365.25 else 365.0)
}
function Dates(i:Input):bool { G(i.raw,"mode")==S("dates") }
function Conv(i:Input):J { var c:=G(i.raw,"day_count_convention"); if Truth(c) then c else S("ACT/365") }
function Rate(i:Input):real { Num(i.dr)/100.0 }
function Time(i:Input,f:Flow):real { if Dates(i) then Fraction(i.valuation,f.day,Conv(i)) else Num(f.t) }
opaque function PowNat(b:real,n:nat):real decreases n {
  if n==0 then 1.0 else var h:=PowNat(b,n/2); if n%2==0 then h*h else h*h*b
}
opaque function LogLoop(y2:real,k:nat,p:real,s:real,f:nat):real decreases f {
  if f==0 then s else var u:=s+p/(2*k+1) as real; var q:=p*y2; if Abs(q)<0.00000000000000001 then u else LogLoop(y2,k+1,q,u,f-1)
}
opaque function Log(b:real):real {
  if b<=0.0 then -(1000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000.0) else var y:=(b-1.0)/(b+1.0); 2.0*LogLoop(y*y,0,y,0.0,100)
}
opaque function ExpLoop(x:real,n:nat,t:real,s:real,f:nat):real requires n>0 decreases f {
  if f==0 then s else var u:=t*x/n as real; var v:=s+u; if Abs(u)<0.00000000000000001*Abs(v) then v else ExpLoop(x,n+1,u,v,f-1)
}
opaque function Power(b:real,e:real):J {
  if e==0.0 || b==1.0 then N(1.0) else var n:=(e+0.5).Floor;
  if Abs(e-n as real)<0.000000000001 then
    var q:=PowNat(b,if n<0 then -n else n);
    if n<0 then (if q==0.0 then NF(1) else N(1.0/q)) else N(q)
  else N(ExpLoop(e*Log(b),1,1.0,1.0,80))
}
function Product(x:real,y:J):J { if y.N? then N(x*y.n) else if x==0.0 then NF(0) else NF(if x<0.0 then -1 else 1) }
function Plus(x:J,y:J):J { if x.N? && y.N? then N(x.n+y.n) else if x.N? then y else if y.N? then x else if x.NF? && y.NF? && x.tag==y.tag then x else NF(0) }
opaque function Npv(i:Input,fs:seq<Flow>,acc:J):J decreases |fs| {
  if |fs|==0 then acc else Npv(i,fs[1..],Plus(acc,Product(Num(fs[0].amount),Power(1.0+Rate(i),-Time(i,fs[0])))))
}
opaque function Total(fs:seq<Flow>):real decreases |fs| { if |fs|==0 then 0.0 else Num(fs[0].amount)+Total(fs[1..]) }
function TooBig(x:J):bool { x.N? && !IntegerSafe(x.n) }
opaque function BigInputs(i:Input,s:seq<Flow>):bool decreases |s| {
 if |s|==0 then false else TooBig(s[0].amount) || (Dates(i) && (TooBig(s[0].day.y) || TooBig(s[0].day.m) || TooBig(s[0].day.d))) || (!Dates(i) && TooBig(s[0].t)) || BigInputs(i,s[1..])
}
function NpvRounded(i:Input):real { Round(Num(Npv(i,i.flows,N(0.0))),100.0) }
opaque function Large(i:Input):bool {
 !Safe(i.raw) || (i.error=="" && (TooBig(i.dr) || BigInputs(i,i.flows) || (Dates(i) && (TooBig(i.valuation.y) || TooBig(i.valuation.m) || TooBig(i.valuation.d))) || !BelowBound(NpvRounded(i)) || !BelowBound(Round(Total(i.flows),100.0)) || !BelowBound(Round(Rate(i)*100.0,1000000.0))))
}
const PeriodConvention:="n/a (periods mode — t supplied directly)"
const Basis:="Standard discounted cash flow NPV, textbook definition (Brealey/Myers Ch.2)"
const Note:="NPV = sum(CF_t / (1+r)^t). Periods mode: t is a caller-supplied period offset in the rate's own unit. Dates mode: t derived via declared day_count_convention (30/360, ACT/360, ACT/365, ACT/ACT-simplified) from valuation_date. Deterministic pow via Taylor-series exp/ln, no engine transcendentals."
datatype Result = Outside | Throw(message:string) | Inside(payload:J,flags:seq<string>)
method TwinCompute(i: Input) returns (o: Result)
  ensures o.Outside? == Large(i)
  ensures o.Throw? == (!Large(i) && i.error!="")
  ensures o.Throw? ==> o.message==i.error
  ensures o.Inside? ==> G(o.payload,"npv")==N(NpvRounded(i))
  ensures o.Inside? ==> G(o.payload,"discount_rate_pct")==N(Round(Rate(i)*100.0,1000000.0))
  ensures o.Inside? ==> G(o.payload,"num_cash_flows")==N(|i.flows| as real)
  ensures o.Inside? ==> G(o.payload,"total_undiscounted")==N(Round(Total(i.flows),100.0))
  ensures o.Inside? ==> G(o.payload,"mode")==S(if Dates(i) then "dates" else "periods")
  ensures o.Inside? ==> G(o.payload,"day_count_convention")==if Dates(i) then Conv(i) else S(PeriodConvention)
  ensures o.Inside? ==> G(o.payload,"regulatory_basis")==S(Basis)
  ensures o.Inside? ==> G(o.payload,"note")==S(Note)
  ensures o.Inside? ==> o.flags==(if |i.flows|==0 then ["NO_CASH_FLOWS"] else [])+(if Rate(i)<= -1.0 then ["RATE_BELOW_NEGATIVE_100_PCT"] else [])
{

  o := if Large(i) then Outside else if i.error!="" then Throw(i.error) else (var v:=NpvRounded(i); var u:=Round(Total(i.flows),100.0); Inside(O(map["npv":=N(v),"discount_rate_pct":=N(Round(Rate(i)*100.0,1000000.0)),"num_cash_flows":=N(|i.flows| as real),"total_undiscounted":=N(u),"mode":=S(if Dates(i) then "dates" else "periods"),"day_count_convention":=if Dates(i) then Conv(i) else S(PeriodConvention),"regulatory_basis":=S(Basis),"note":=S(Note)]),(if |i.flows|==0 then ["NO_CASH_FLOWS"] else [])+(if Rate(i)<= -1.0 then ["RATE_BELOW_NEGATIVE_100_PCT"] else [])));
}
method TwinComputeFull(i: Input) returns (o: Result)
{
  o := TwinCompute(i);
}
method AssertSpec(i: Input)
{
  var o := TwinCompute(i);
  assert o.Outside? == Large(i);
  assert o.Throw? == (!Large(i) && i.error!="");
  assert o.Throw? ==> o.message==i.error;
  assert o.Inside? ==> G(o.payload,"npv")==N(NpvRounded(i));
  assert o.Inside? ==> G(o.payload,"discount_rate_pct")==N(Round(Rate(i)*100.0,1000000.0));
  assert o.Inside? ==> G(o.payload,"num_cash_flows")==N(|i.flows| as real);
  assert o.Inside? ==> G(o.payload,"total_undiscounted")==N(Round(Total(i.flows),100.0));
  assert o.Inside? ==> G(o.payload,"mode")==S(if Dates(i) then "dates" else "periods");
  assert o.Inside? ==> G(o.payload,"day_count_convention")==if Dates(i) then Conv(i) else S(PeriodConvention);
  assert o.Inside? ==> G(o.payload,"regulatory_basis")==S(Basis);
  assert o.Inside? ==> G(o.payload,"note")==S(Note);
  assert o.Inside? ==> o.flags==(if |i.flows|==0 then ["NO_CASH_FLOWS"] else [])+(if Rate(i)<= -1.0 then ["RATE_BELOW_NEGATIVE_100_PCT"] else []);
}

lemma {:fuel PowNat, 6, 7} ExampleTextbookFlows()
{
 reveal Power(), PowNat();
 assert Power(1.1,-1.0)==N(10.0/11.0);
 assert Power(1.1,-2.0)==N(100.0/121.0);
 assert Power(1.1,-3.0)==N(1000.0/1331.0);
 assert Round(-1000.0+400.0*(10.0/11.0+100.0/121.0+1000.0/1331.0),100.0)==-5.26;
}
lemma ExampleCalendarConvention()
{
 var d:=DateParts(N(2024.0),N(1.0),N(1.0));
 var e:=DateParts(N(2024.0),N(7.0),N(1.0));
 assert Fraction(d,e,S("ACT/365"))==182.0/365.0;
 assert Fraction(d,e,S("30/360"))==0.5;
 assert Fraction(d,e,S("ACT/360"))==182.0/360.0;
}
lemma ExampleTimeZeroAndRatePole()
{
 reveal Power(), PowNat();
 assert Power(1.08,0.0)==N(1.0);
 assert Power(0.0,-1.0)==NF(1);
 assert Round(1.005,100.0)==1.01;
}
