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

datatype R = Bad | Num(x:real)
datatype Ops = Ops(fl:real->R,parse:str->R)
datatype Charge = Charge(field:str,amount:real,included:bool,treatment:str,citation:str)
datatype Schedule = Schedule(install:bool,count:nat,annual:real,payment:real,days:nat,over:bool,flows:seq<Flow>)
datatype Flow = Flow(amount:real,whole:nat,fraction:real)
datatype Br = Missing | Br(lo:real,hi:real)
datatype Solve = Solve(rate:real,annual:real,iterations:int,bracketed:bool,converged:bool)
datatype Out = Out(klass:str,scope:bool,plan:Schedule,rate:Solve,mapr:R,advanced:real,financed:real,prepaid:real,total:real,excluded:real,payment:real,paid:real,finance:real,charges:seq<Charge>,fcu:bool,small:bool,once:bool,carve:bool,bona:real,exceeds:bool,near:bool,unit:real)
function Get(p:J,k:string):Opt { Prop(Some(p),U(k)) }
function Field(p:J,k:string):str { var z:=Get(p,k); if z.Some? && z.v.JStr? then z.v.s else [] }
function Yes(p:J,k:string):bool { Get(p,k)==Some(JBool(true)) }
function Abs(x:real):real { if x<0.0 then -x else x }
function Value(v:R,d:real):real { if v.Num? then v.x else d }
function F(m:Ops,r:real):real { Value(m.fl(r),0.0) }
function V(v:Opt,d:real,m:Ops):real {
 if v.None? then d else match v.v
 case JNum(r,_) => r
 case JStr(s) => Value(m.parse(s),d)
 case JBool(b) => if b then 1.0 else 0.0
 case _ => d
}
function Pos(x:real):real { if x>0.0 then x else 0.0 }
function Amt(p:J,k:string,m:Ops):real { Pos(V(Get(p,k),0.0,m)) }
function Round(x:real):int { var n:=x.Floor; if x-(n as real)>=0.5 then n+1 else n }
function Count(x:real):nat { var n:=Round(x); if n>0 then n else 0 }
function Fixed(x:real,k:real,m:Ops):real {
 if k==0.0 then x else var z:=m.fl(Abs(x)*k); if z.Bad? then x else
 Value(m.fl((if x<0.0 then -1.0 else 1.0)*(Round(z.x) as real)/k),x)
}
function C(p:J,k:string,inc:bool,t:string,cit:string,m:Ops):Charge { Charge(U(k),Fixed(Amt(p,k,m),100.0,m),inc,U(t),U(cit)) }
function Fcu(p:J):bool { Yes(p,"creditor_is_fcu_or_idi") }
function Small(p:J):bool { Yes(p,"is_short_term_small_amount_loan") }
function Once(p:J):bool { Yes(p,"application_fee_once_in_rolling_12_months") }
function Carve(p:J):bool { Fcu(p) && Small(p) && Once(p) }
function Charges(p:J,m:Ops):seq<Charge> {
 var c:=Carve(p);
 [C(p,"credit_insurance_premium_total",true,"collected_at_consummation","32 CFR 232.4(c)(1)(i)",m),
 C(p,"debt_cancellation_fee_total",true,"collected_at_consummation","32 CFR 232.4(c)(1)(i)",m),
 C(p,"debt_suspension_fee_total",true,"collected_at_consummation","32 CFR 232.4(c)(1)(i)",m),
 C(p,"ancillary_product_fee_total",true,"collected_at_consummation","32 CFR 232.4(c)(1)(ii)",m),
 C(p,"finance_charge_total",true,"carried_by_payment_schedule","32 CFR 232.4(c)(1)(iii)(A)",m),
 C(p,"application_fee",!c,if c then "excluded_carve_out" else "collected_at_consummation","32 CFR 232.4(c)(1)(iii)(B)",m),
 C(p,"participation_fee_annual",true,"collected_at_consummation","32 CFR 232.4(c)(1)(iii)(C)",m),
 C(p,"bona_fide_fee_claimed_total",true,"collected_at_consummation","32 CFR 232.4(d)(1)",m)]
}
function Sum(a:seq<Charge>,x:real,m:Ops):real {
 if |a|==0 then x else Sum(a[1..],if a[0].included && a[0].treatment==U("collected_at_consummation") then F(m,x+a[0].amount) else x,m)
}
function Scope(p:J):bool { var c:=Field(p,"credit_class"); (|c|==0 || c==U("closed_end")) && !Yes(p,"is_credit_card") }
function Class(p:J):str { var c:=Field(p,"credit_class"); if |c|!=0 then c else if Yes(p,"is_credit_card") then U("open_end_credit_card") else U("closed_end") }
function Days(p:J,m:Ops):nat { Count(V(Get(p,"term_days"),0.0,m)) }
function Plan(p:J,advance:real,finance:real,m:Ops):Schedule {
 var days:=Days(p,m); var ct:=Count(V(Get(p,"payment_count"),0.0,m)); var s:=Field(p,"payment_structure");
 var inst:=s==U("installment") || (s!=U("single_payment") && ct>=2);
 var explicit:=Amt(p,"payment_amount",m); var raw:=F(m,advance+finance);
 if !inst then
   var a:=if explicit>0.0 then explicit else Fixed(raw,100.0,m);
   if days==0 then Schedule(false,1,0.0,a,days,false,[])
   else if days<365 then Schedule(false,1,F(m,365.0/(days as real)),a,days,false,[Flow(a,1,0.0)])
   else var full:=Count(F(m,(days as real)/365.0).Floor as real);
        var frac:=F(m,F(m,(days as real)-F(m,(full as real)*365.0))/365.0);
        Schedule(false,1,1.0,a,days,false,[Flow(a,full,frac)])
 else
   var n:=if ct>1 then ct else 1; var w:=V(Get(p,"payments_per_year"),12.0,m); var a:=if explicit>0.0 then explicit else F(m,raw/(n as real));
   Schedule(true,n,if w>1.0 then w else 1.0,a,days,n>600,if n>600 then [] else seq(n,i requires 0<=i<n => Flow(a,i+1,0.0)))
}
function Pow(b:R,n:nat,acc:R,m:Ops):R decreases n {
 if n==0 || acc.Bad? then acc else if b.Bad? then Bad else
 var a:=if n%2==1 then m.fl(acc.x*b.x) else acc;
 if n==1 then a else Pow(m.fl(b.x*b.x),n/2,a,m)
}
function PV(f:Flow,i:real,m:Ops):R {
 var power:=Pow(m.fl(1.0+i),f.whole,Num(1.0),m);
 if power.Bad? then Bad else var den:=m.fl(F(m,1.0+F(m,f.fraction*i))*power.x);
 if den.Bad? || den.x==0.0 then Bad else m.fl(f.amount/den.x)
}
function PVSum(s:seq<Flow>,i:real,m:Ops,a:R):R {
 if |s|==0 || a.Bad? then a else var p:=PV(s[0],i,m); if p.Bad? then Bad else PVSum(s[1..],i,m,m.fl(a.x+p.x))
}
function G(s:seq<Flow>,i:real,fin:real,m:Ops):R { var pv:=PVSum(s,i,m,Num(0.0)); if pv.Bad? then Bad else m.fl(pv.x-fin) }
predicate Depends(s:seq<Flow>) { exists i | 0<=i<|s| :: s[i].amount!=0.0 && (s[i].whole>0 || s[i].fraction>0.0) }
function Bracket(s:seq<Flow>,fin:real,lo:real,hi:real,n:nat,m:Ops):Br decreases n {
 if n==0 || hi>100.0 then Missing else var g:=G(s,hi,fin,m); if g.Bad? then Missing else if g.x<=0.0 then Br(lo,hi) else Bracket(s,fin,hi,F(m,hi*2.0),n-1,m)
}
function Mid(lo:real,hi:real,m:Ops):real { F(m,lo+F(m,F(m,hi-lo)/2.0)) }
function Narrow(s:seq<Flow>,fin:real,lo:real,hi:real,target:real,left:nat,m:Ops):(real,real,int) decreases left {
 if left==0 || F(m,hi-lo)<=target then (lo,hi,300-left) else var mid:=Mid(lo,hi,m);
 if mid<=lo || mid>=hi then (lo,hi,300-left) else var g:=G(s,mid,fin,m);
 if g.Bad? then (lo,hi,300-left) else if g.x>=0.0 then Narrow(s,fin,mid,hi,target,left-1,m) else Narrow(s,fin,lo,mid,target,left-1,m)
}
function NoRate():Solve { Solve(0.0,0.0,0,false,false) }
function SolveRate(plan:Schedule,fin:real,m:Ops):Solve {
 if plan.annual<=0.0 || fin<=0.0 || !Depends(plan.flows) then NoRate() else
 var g:=G(plan.flows,0.0,fin,m);
 if g.Bad? || g.x<0.0 then NoRate() else
 var b:=if g.x==0.0 then Br(0.0,0.0) else Bracket(plan.flows,fin,0.0,F(m,0.000000001),128,m);
 if b.Missing? then NoRate() else
 var denom:=m.fl(plan.annual*100.0); var target:=if denom.Bad? || denom.x==0.0 then 0.0 else F(m,F(m,0.000001)/denom.x);
 var (lo,hi,n):=Narrow(plan.flows,fin,b.lo,b.hi,target,300,m);
 if F(m,hi-lo)>target then Solve(0.0,0.0,n,true,false) else
 var i:=Mid(lo,hi,m); Solve(Fixed(i,1000000.0,m),F(m,F(m,i*plan.annual)*100.0),n,true,true)
}
function Advanced(p:J,m:Ops):real { Amt(p,"loan_amount",m) }
function Fc(p:J,m:Ops):real { Amt(p,"finance_charge_total",m) }
method TwinCompute(p:J,m:Ops) returns (o:Out)
  ensures o.klass==Class(p)
  ensures o.scope <==> Scope(p)
  ensures o.fcu <==> Fcu(p)
  ensures o.small <==> Small(p)
  ensures o.once <==> Once(p)
  ensures o.carve <==> o.fcu && o.small && o.once
  ensures o.plan.days==Days(p,m)
  ensures o.plan.over <==> o.plan.install && o.plan.count>600
  ensures o.advanced==Fixed(Advanced(p,m),100.0,m)
  ensures o.financed==Fixed(F(m,Advanced(p,m)-o.prepaid),100.0,m)
  ensures o.prepaid==Fixed(Sum(o.charges,0.0,m),100.0,m)
  ensures o.total==Fixed(F(m,o.prepaid+Fc(p,m)),100.0,m)
  ensures o.excluded==Fixed(if o.carve then Amt(p,"application_fee",m) else 0.0,100.0,m)
  ensures o.finance==Fixed(F(m,o.paid-Advanced(p,m)),100.0,m)
  ensures o.mapr.Num? <==> o.scope && o.rate.bracketed && o.rate.converged
  ensures o.mapr.Num? ==> o.mapr.x==Fixed(o.rate.annual,100.0,m)
  ensures o.exceeds <==> o.mapr.Num? && o.mapr.x>36.0
  ensures o.near <==> o.mapr.Num? && 30.0<o.mapr.x<=36.0
  ensures !o.scope ==> o.rate==NoRate()
{
 hide Class,Scope,Fcu,Small,Once,Amt,Charges,Fixed,Advanced,Fc,SolveRate;
 var advanced:=Advanced(p,m); var fc:=Fc(p,m); var cs:=Charges(p,m);
 var scope:=Scope(p); var prepaid:=Fixed(Sum(cs,0.0,m),100.0,m);
 var fin:=Fixed(F(m,advanced-prepaid),100.0,m); var plan:=Plan(p,advanced,fc,m);
 var rate:=if !scope || prepaid>advanced then NoRate() else SolveRate(plan,fin,m);
 var mr:=if scope && rate.bracketed && rate.converged then Num(Fixed(rate.annual,100.0,m)) else Bad;
 var paid:=Fixed(F(m,plan.payment*(plan.count as real)),100.0,m);
 return Out(Class(p),scope,plan,rate,mr,Fixed(advanced,100.0,m),fin,prepaid,Fixed(F(m,prepaid+fc),100.0,m),Fixed(if Carve(p) then Amt(p,"application_fee",m) else 0.0,100.0,m),Fixed(plan.payment,100.0,m),paid,Fixed(F(m,paid-advanced),100.0,m),cs,Fcu(p),Small(p),Once(p),Carve(p),Fixed(Amt(p,"bona_fide_fee_claimed_total",m),100.0,m),mr.Num? && mr.x>36.0,mr.Num? && 30.0<mr.x<=36.0,Fixed(plan.annual,1000000.0,m));
}
method AssertSpec(p:J,m:Ops) {
 hide *;
 var o := TwinCompute(p,m);
  assert o.klass==Class(p);
  assert o.scope <==> Scope(p);
  assert o.fcu <==> Fcu(p);
  assert o.small <==> Small(p);
  assert o.once <==> Once(p);
  assert o.carve <==> o.fcu && o.small && o.once;
  assert o.plan.days==Days(p,m);
  assert o.plan.over <==> o.plan.install && o.plan.count>600;
  assert o.advanced==Fixed(Advanced(p,m),100.0,m);
  assert o.financed==Fixed(F(m,Advanced(p,m)-o.prepaid),100.0,m);
  assert o.prepaid==Fixed(Sum(o.charges,0.0,m),100.0,m);
  assert o.total==Fixed(F(m,o.prepaid+Fc(p,m)),100.0,m);
  assert o.excluded==Fixed(if o.carve then Amt(p,"application_fee",m) else 0.0,100.0,m);
  assert o.finance==Fixed(F(m,o.paid-Advanced(p,m)),100.0,m);
  assert o.mapr.Num? <==> o.scope && o.rate.bracketed && o.rate.converged;
  assert o.mapr.Num? ==> o.mapr.x==Fixed(o.rate.annual,100.0,m);
  assert o.exceeds <==> o.mapr.Num? && o.mapr.x>36.0;
  assert o.near <==> o.mapr.Num? && 30.0<o.mapr.x<=36.0;
  assert !o.scope ==> o.rate==NoRate();
}
lemma RoundTieExample() ensures Round(2.5)==3 && Round(-2.5)== -2 {}
lemma BracketCeilingExample(s:seq<Flow>,m:Ops) ensures Bracket(s,5.0,100.0,101.0,128,m)==Missing {}
function Notes():seq<(str,str)> { [(U("approaching_cap_threshold_basis"),U("House heuristic, declared. No authority states a 30 percent warning line; it is named here so a reader can see it is ours and not the regulation.")),(U("regulatory_basis"),U("10 USC 987(b) and 32 CFR 232.4(b) set the 36 percent MAPR limit. 32 CFR 232.4(c)(1) sets the charge set. 32 CFR 232.4(c)(2)(i) directs that a closed-end MAPR is calculated by Regulation Z rules for the annual percentage rate over that charge set, which are 12 CFR 1026.22(a)(1) and Appendix J to 12 CFR part 1026. DoD MLA rule 80 FR 43560 (22 Jul 2015): effective 1 Oct 2015, compliance required 3 Oct 2016, and 3 Oct 2017 for credit card accounts.")),(U("method_basis"),U("Appendix J to 12 CFR part 1026: (a)(2) actuarial recurrence on the unpaid balance; (b)(1) annualise by multiplying the unit-period rate by the unit-periods in a year; (b)(4)(ii) the unit-period of a single advance, single payment transaction is its term, capped at one year; (b)(5)(ii) a monthly unit-period has 12 unit-periods per year; (b)(5)(vi) and (b)(5)(vii) a sub-year single advance, single payment term has one unit-period and 365 divided by the days in the term unit-periods per year; (b)(5)(v)(B) a remaining interval that is not a whole number of months is the remaining days divided by 365; (b)(6) a fraction of a unit-period is priced at simple interest, so only whole unit-periods compound and no base is raised to a fractional power. Accuracy target: the one eighth of one percentage point tolerance in 12 CFR 1026.22(a)(2).")),(U("scope_note"),U("CLOSED-END consumer credit only. Open-end credit, including every credit card account, is OUT OF SCOPE: 32 CFR 232.4(c)(2)(ii)(A) prices it on the balance for a billing cycle under 12 CFR 1026.14(c) and (d), and 32 CFR 232.4(c)(2)(ii)(B) governs a billing cycle with no balance. Neither is computed here, and a call declaring an open-end class or a credit card account returns no rate rather than a closed-end number. The bona fide fee exclusion in 32 CFR 232.4(d)(1) reaches a credit card account under an open-end plan only, so it is unavailable on this path and a caller-declared bona fide amount is included anyway. Charges are modelled as collected at consummation and deducted from the amount financed, except a finance charge, which is carried by the payment schedule; a structure in which an includable charge is instead financed into the payments is out of scope. A schedule of more than 600 payments is also out of scope and returns no rate: that ceiling is a declared structural limit of this node, not a rule of law, and it exists so the work done inside compute() is bounded by a constant rather than by a caller-supplied payment count.")),(U("table_version"),U("MLA-DOD-32CFR232-2015-10-01")),(U("table_source"),U("10 USC 987(b); 32 CFR 232.4(b) limit; 32 CFR 232.4(c)(1)(i) to (iii) charge set; 32 CFR 232.4(c)(1)(iii)(B) Federal credit union and insured depository institution application-fee carve-out; 32 CFR 232.4(c)(2)(i) closed-end computation method; 32 CFR 232.4(d)(1) and (d)(2) bona fide fee exclusion and its ineligible items; 12 CFR 1026.22(a) and Appendix J to 12 CFR part 1026 (eCFR versioner, retrieved 2026-08-14); worked examples 80 FR 43583 and 80 FR 43603 n.347 (retrieved 2026-08-22), republished at CFPB Supervision and Examination Manual, MLA (Sept 2016), pp. MLA 9 to 10.")),(U("pii_note"),U("All inputs are processed locally in your browser. No data is transmitted."))] }
