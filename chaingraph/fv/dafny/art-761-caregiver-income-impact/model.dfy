// Text is a sequence of UTF-16 code units. A JSON number carries its exact value and the text JavaScript prints for it.
type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
// Output values, converted to JavaScript by the driver.
datatype O = ONull | OBool(b: bool) | OInt(i: int) | OReal(r: real) | OStr(s: str) | OArr(a: seq<O>) | OObj(o: seq<(str, O)>)

function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
function Prop(v: Opt, k: str): Opt { if v.Some? && v.v.JObj? then Find(v.v.o, k) else None }
predicate Truthy(v: Opt) {
  v.Some? && match v.v {
    case JNull => false
    case JBool(b) => b
    case JNum(r, _) => r != 0.0
    case JStr(s) => |s| != 0
    case JArr(_) => true
    case JObj(_) => true
  }
}
// String(x) throws a TypeError for an object with its own "toString" member, also inside an array.
predicate Throws(v: J) {
  match v
  case JObj(o) => Find(o, U("toString")).Some?
  case JArr(a) => exists i | 0 <= i < |a| :: Throws(a[i])
  case _ => false
}
function Join(parts: seq<str>, sep: str): str {
  if |parts| == 0 then [] else if |parts| == 1 then parts[0] else parts[0] + sep + Join(parts[1..], sep)
}
function ToStr(v: J): str {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JStr(s) => s
  case JArr(a) => Join(seq(|a|, i requires 0 <= i < |a| => if a[i].JNull? then [] else ToStr(a[i])), U(","))
  case JObj(_) => U("[object Object]")
}
// String.prototype.trim: white space and line terminators.
predicate Space(c: int) {
  9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}
function TrimL(s: str): str { if |s| > 0 && Space(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: str): str { if |s| > 0 && Space(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: str): str { TrimR(TrimL(s)) }
function NatStr(n: nat): str decreases n { if n < 10 then [48 + n] else NatStr(n / 10) + [48 + n % 10] }
function IntStr(n: int): str { if n < 0 then [45] + NatStr(-n) else NatStr(n) }
function MapO<T>(f: T -> O, s: seq<T>): seq<O> { seq(|s|, i requires 0 <= i < |s| => f(s[i])) }

datatype M<T> = Nil | Val(x:T)
datatype In = In(salary:real,age:real,retire:real,care:real,loss:real,setback:real,save:real,growth:real,tax:real,wage:real,benefit:real,supplied:bool,year:int,date:str)
datatype Calc = Calc(years:real,after:real,mid:real,annual:real,direct:real,lost:real,gap:real,setbackCost:real,fraction:real,ssAnnual:real,ssLife:real,total:real,totalSS:real)
datatype Out = No(reason:string) | Yes(i:In,c:Calc)
function P(x:Opt,k:string):Opt { Prop(x,U(k)) }
function Num(x:Opt):M<real> { if x.Some? && x.v.JNum? then Val(x.v.r) else Nil }
function V(x:Opt):real { var n:=Num(x); if n.Val? then n.x else 0.0 }
function Abs(x:real):real { if x<0.0 then -x else x }
function Max(x:real,y:real):real { if x>y then x else y }
function Min(x:real,y:real):real { if x<y then x else y }
function Rnd(x:real):int { (x+0.5).Floor }
function Cents(x:real):O { OInt(Rnd(x*100.0)) }
function Digits(s:str):int { if |s|==0 then 0 else 10*Digits(s[..|s|-1])+s[|s|-1]-48 }
predicate Digit(d:int) { 48<=d<=57 }
function Date(v:Opt):int {
  if !v.Some? || !v.v.JStr? then -1 else var s:=v.v.s;
  if |s|!=10 || s[4]!=45 || s[7]!=45 || !(forall j | 0<=j<10 && j!=4 && j!=7 :: Digit(s[j])) then -1 else
  var y:=Digits(s[..4]); var m:=Digits(s[5..7]); var day:=Digits(s[8..]);
  var leap:=(y%4==0 && y%100!=0)||y%400==0;
  var max:=if m==2 then (if leap then 29 else 28) else if m in [4,6,9,11] then 30 else 31;
  if 1<=m<=12 && 1<=day<=max then y else -1
}
datatype Bound = Bound(key:string,lo:M<real>,hi:M<real>,whole:bool)
function Rules():seq<Bound> { [Bound("salary_usd",Val(0.0),Val(1000000000.0),false),Bound("current_age",Nil,Val(150.0),true),Bound("retirement_age",Nil,Val(150.0),true),
  Bound("care_years",Val(0.0),Val(100.0),false),Bound("income_reduction_pct",Val(0.0),Val(100.0),false),Bound("career_setback_pct",Val(0.0),Val(100.0),false),
  Bound("contribution_401k_pct",Val(0.0),Val(100.0),false),Bound("investment_return_pct",Val(-100.0),Val(100.0),false),Bound("marginal_tax_rate_pct",Val(0.0),Val(100.0),false)] }
function NumericError(pp:Opt,r:seq<Bound>):string {
  if |r|==0 then "" else var b:=r[0]; var n:=Num(P(pp,b.key));
  if !n.Val? then "REFUSED_MISSING_INPUT" else if (b.lo.Val? && n.x<b.lo.x)||(b.hi.Val? && n.x>b.hi.x)||(b.whole && n.x!=n.x.Floor as real) then "REFUSED_OUT_OF_DOMAIN" else NumericError(pp,r[1..])
}
function Validate(pp:Opt,y:int):string {
  if y<0 then "REFUSED_BAD_AS_OF" else if !(2025<=y<=2027) then "REFUSED_UNSUPPORTED_VINTAGE" else
  var e:=NumericError(pp,Rules()); var b:=P(pp,"ss_average_annual_benefit_usd"); var n:=Num(b);
  if e!="" then e else if b.Some? && !b.v.JNull? && (!n.Val? || n.x<=0.0) then "REFUSED_OUT_OF_DOMAIN" else ""
}
function Read(pp:Opt,y:int):In {
  var date:=P(pp,"as_of"); var n:=Num(P(pp,"ss_average_annual_benefit_usd"));
  In(V(P(pp,"salary_usd")),V(P(pp,"current_age")),V(P(pp,"retirement_age")),V(P(pp,"care_years")),V(P(pp,"income_reduction_pct")),V(P(pp,"career_setback_pct")),
    V(P(pp,"contribution_401k_pct")),V(P(pp,"investment_return_pct")),V(P(pp,"marginal_tax_rate_pct")),if y==2025 then 176100.0 else if y==2026 then 184500.0 else 192300.0,
    if n.Val? then n.x else if y==2025 then 24180.0 else if y==2026 then 24864.0 else 26040.0,n.Val?,y,if date.Some? && date.v.JStr? then date.v.s else [])
}
function FV(p:real,r:real,n:real,pow:(real,real)->M<real>):M<real> {
  if r==0.0 then Val(p*n) else var f:=pow(1.0+r,n);
  if !f.Val? then Nil else Val(p*(f.x-1.0)/r)
}
opaque function SsBenefit(b:real,f:real,care:real):real { b*f*Min(care/35.0,0.15) }
predicate InRange(c:Calc) {
  Abs(c.annual)<=100000000000.0 && Abs(c.direct)<=100000000000.0 && Abs(c.lost)<=100000000000.0 && Abs(c.gap)<=100000000000.0 && Abs(c.setbackCost)<=100000000000.0 &&
  Abs(c.ssAnnual)<=100000000000.0 && Abs(c.ssLife)<=100000000000.0 && Abs(c.total)<=100000000000.0 && Abs(c.totalSS)<=100000000000.0
}
predicate TimeOK(i:In,c:Calc) { c.years==i.retire-i.age && c.after==Max(0.0,c.years-i.care) && c.mid==Max(0.0,c.years-i.care/2.0) }
predicate IncomeOK(i:In,c:Calc) { c.annual==i.salary*i.loss/100.0 && c.direct==c.annual*i.care && c.lost==c.annual*i.save/100.0 }
predicate CompoundOK(i:In,c:Calc,pow:(real,real)->M<real>) {
  var rate:=i.growth/100.0; var f:=FV(c.lost,rate,i.care,pow); var h:=pow(1.0+rate,c.after); var s:=FV(i.salary*i.setback/100.0,0.02,c.after,pow);
  f.Val? && h.Val? && s.Val? && c.gap==f.x*h.x && c.setbackCost==s.x
}
predicate SSOK(i:In,c:Calc) {
  i.wage>0.0 && c.fraction==c.annual/i.wage && c.ssAnnual==SsBenefit(i.benefit,c.fraction,i.care) && c.ssLife==20.0*c.ssAnnual
}
function ModelError(pp:Opt):string { Validate(pp,Date(P(pp,"as_of"))) }
method {:isolate_assertions} TwinCompute(pp:Opt,pow:(real,real)->M<real>) returns(o:Out)
  ensures ModelError(pp)!="" ==> o==No(ModelError(pp))
  ensures o.No? && !(ModelError(pp)!="") ==> o.reason=="REFUSED_RESULT_OUT_OF_RANGE"
  ensures o.Yes? ==> o.i==Read(pp,Date(P(pp,"as_of"))) && InRange(o.c)
  ensures o.Yes? ==> TimeOK(o.i,o.c)
  ensures o.Yes? ==> IncomeOK(o.i,o.c)
  ensures o.Yes? ==> CompoundOK(o.i,o.c,pow)
  ensures o.Yes? ==> SSOK(o.i,o.c)
  ensures o.Yes? ==> o.c.total==o.c.direct+o.c.gap+o.c.setbackCost && o.c.totalSS==o.c.total+o.c.ssLife
{
  var y:=Date(P(pp,"as_of"));
  var e:=ModelError(pp);
  if e!="" { o:=No(e); return; }
  var i:=Read(pp,y);
  var t:=i.retire-i.age;
  var after:=Max(0.0,t-i.care);
  var mid:=Max(0.0,t-i.care/2.0);
  var annual:=i.salary*i.loss/100.0;
  var direct:=annual*i.care;
  var lost:=annual*i.save/100.0;
  var rate:=i.growth/100.0;
  var f:=FV(lost,rate,i.care,pow);
  var h:=pow(1.0+rate,after);
  var sc:=FV(i.salary*i.setback/100.0,0.02,after,pow);
  if !f.Val? || !h.Val? || !sc.Val? { o:=No("REFUSED_RESULT_OUT_OF_RANGE"); return; }
  assert i.wage>0.0;
  var fraction:=annual/i.wage;
  var gap:=f.x*h.x;
  var ss:=SsBenefit(i.benefit,fraction,i.care);
  var life:=20.0*ss;
  var total:=direct+gap+sc.x;
  var z:=Calc(t,after,mid,annual,direct,lost,gap,sc.x,fraction,ss,life,total,total+life);
  if !InRange(z) { o:=No("REFUSED_RESULT_OUT_OF_RANGE"); return; }
  o:=Yes(i,z);
}
method AssertSpec(pp:Opt,pow:(real,real)->M<real>) {
  hide *;
  var o := TwinCompute(pp,pow);
  assert ModelError(pp)!="" ==> o==No(ModelError(pp));
  assert o.No? && !(ModelError(pp)!="") ==> o.reason=="REFUSED_RESULT_OUT_OF_RANGE";
  assert o.Yes? ==> o.i==Read(pp,Date(P(pp,"as_of"))) && InRange(o.c);
  assert o.Yes? ==> TimeOK(o.i,o.c);
  assert o.Yes? ==> IncomeOK(o.i,o.c);
  assert o.Yes? ==> CompoundOK(o.i,o.c,pow);
  assert o.Yes? ==> SSOK(o.i,o.c);
  assert o.Yes? ==> o.c.total==o.c.direct+o.c.gap+o.c.setbackCost && o.c.totalSS==o.c.total+o.c.ssLife;
}
lemma Witnesses()
  ensures Rnd(-0.5)==0 && Rnd(0.5)==1
  ensures Min(5.25/35.0,0.15)==0.15 && Min(5.5/35.0,0.15)==0.15
  ensures FV(10.0,0.0,3.0,(x,y)=>Nil)==Val(30.0)
{}
function Flag(b:bool,t:string):seq<O> { if b then [OStr(U(t))] else [] }
function Flags(a:In,c:Calc):seq<O> {
  Flag(a.salary<10000.0 || a.salary>1000000.0,"ART761_OUT_OF_UI_RANGE_SALARY_USD")+
  Flag(a.age<18.0 || a.age>65.0,"ART761_OUT_OF_UI_RANGE_CURRENT_AGE")+
  Flag(a.retire<55.0 || a.retire>75.0,"ART761_OUT_OF_UI_RANGE_RETIREMENT_AGE")+
  Flag(a.care<0.5 || a.care>30.0,"ART761_OUT_OF_UI_RANGE_CARE_YEARS")+
  Flag(a.loss<0.0 || a.loss>100.0,"ART761_OUT_OF_UI_RANGE_INCOME_REDUCTION_PCT")+
  Flag(a.setback<0.0 || a.setback>100.0,"ART761_OUT_OF_UI_RANGE_CAREER_SETBACK_PCT")+
  Flag(a.save<0.0 || a.save>20.0,"ART761_OUT_OF_UI_RANGE_CONTRIBUTION_401K_PCT")+
  Flag(a.growth<1.0 || a.growth>12.0,"ART761_OUT_OF_UI_RANGE_INVESTMENT_RETURN_PCT")+
  Flag(a.tax<10.0 || a.tax>37.0,"ART761_OUT_OF_UI_RANGE_MARGINAL_TAX_RATE_PCT")+
  Flag(a.care>0.0 && c.after==0.0,"ART761_CARE_AT_OR_AFTER_RETIREMENT")+
  Flag(a.care/35.0>=0.15,"ART761_SS_CARE_YEAR_CAP_REACHED")+Flag(a.setback>5.0,"ART761_SETBACK_ABOVE_FIVE_PCT")+
  [OStr(U("ART761_SS_ESTIMATE_MODELED"))]+Flag(a.supplied,"ART761_SS_AVERAGE_BENEFIT_USER_SUPPLIED")
}
method Render(pp:Opt,pow:(real,real)->M<real>) returns(o:O) {
  var z:=TwinCompute(pp,pow);
  var base:seq<(str,O)>:=[(U("marginal_tax_rate_used"),OBool(false)),(U("setback_compounding_rate_bp"),OInt(200)),(U("refusals"),OArr([]))];
  if z.No? {
    var fields:seq<string>:=["as_of","vintage_year","ss_wage_base_usd","ss_average_annual_benefit_usd","ss_average_benefit_source","salary_usd","current_age","retirement_age","care_years",
      "income_reduction_pct","career_setback_pct","contribution_401k_pct","investment_return_pct","marginal_tax_rate_pct","years_to_retirement","years_after_care","years_from_midcare",
      "annual_income_loss_cents","direct_income_loss_cents","annual_401k_lost_cents","retirement_savings_gap_cents","career_setback_cost_cents","ss_reduction_fraction_micro",
      "annual_ss_reduction_cents","ss_lifetime_reduction_cents","total_impact_cents","total_impact_with_ss_cents"];
    var flags:=OArr([OStr(U("ART761_INPUT_REFUSED"))]);
    o:=OObj(base+[(U("refusal_reason"),OStr(U(z.reason))),(U("compliance_flags"),flags),(U("caveats"),flags)]+seq(|fields|,j requires 0<=j<|fields|=>(U(fields[j]),ONull)));
  } else {
    var i:=z.i; var c:=z.c; var flags:=OArr(Flags(i,c));
    o:=OObj(base+[(U("refusal_reason"),ONull),(U("compliance_flags"),flags),(U("caveats"),flags),(U("as_of"),OStr(i.date)),(U("vintage_year"),OInt(i.year)),
      (U("ss_wage_base_usd"),OReal(i.wage)),(U("ss_average_annual_benefit_usd"),OReal(i.benefit)),
      (U("ss_average_benefit_source"),OStr(if i.supplied then U("user_supplied") else U("pinned_official_")+IntStr(i.year))),
      (U("salary_usd"),OReal(i.salary)),(U("current_age"),OReal(i.age)),(U("retirement_age"),OReal(i.retire)),(U("care_years"),OReal(i.care)),
      (U("income_reduction_pct"),OReal(i.loss)),(U("career_setback_pct"),OReal(i.setback)),(U("contribution_401k_pct"),OReal(i.save)),(U("investment_return_pct"),OReal(i.growth)),(U("marginal_tax_rate_pct"),OReal(i.tax)),
      (U("years_to_retirement"),OReal(c.years)),(U("years_after_care"),OReal(c.after)),(U("years_from_midcare"),OReal(c.mid)),
      (U("annual_income_loss_cents"),Cents(c.annual)),(U("direct_income_loss_cents"),Cents(c.direct)),(U("annual_401k_lost_cents"),Cents(c.lost)),(U("retirement_savings_gap_cents"),Cents(c.gap)),
      (U("career_setback_cost_cents"),Cents(c.setbackCost)),(U("ss_reduction_fraction_micro"),OInt(Rnd(c.fraction*1000000.0))),
      (U("annual_ss_reduction_cents"),Cents(c.ssAnnual)),(U("ss_lifetime_reduction_cents"),Cents(c.ssLife)),(U("total_impact_cents"),Cents(c.total)),(U("total_impact_with_ss_cents"),Cents(c.totalSS))]);
  }
}
