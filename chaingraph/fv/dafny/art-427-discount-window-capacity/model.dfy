datatype Cast = F(v:real) | NonFinite | BadNumeric
datatype J = Missing | Null | B(b:bool) | N(n:real) | NF(tag:int) | S(s:string,c:Cast) | A(xs:seq<J>,ac:Cast) | O(fs:map<string,J>,oc:Cast)
function Txt(s:string):J { S(s,NonFinite) }
function Obj(m:map<string,J>):J { O(m,NonFinite) }
function Get(j:J,k:string):J { if j.O? && k in j.fs then j.fs[k] else Missing }
function Seq(j:J):seq<J> { if j.A? then j.xs else [] }
function Truth(j:J):bool { match j case Missing => false case Null => false case B(b) => b case N(n) => n!=0.0 case NF(t) => t!=0 case S(s,_) => |s|!=0 case _ => true }
function ReadNum(j:J):Cast { match j case Missing => NonFinite case Null => F(0.0) case B(b) => F(if b then 1.0 else 0.0) case N(n) => F(n) case NF(_) => NonFinite case S(_,c) => c case A(_,c) => c case O(_,c) => c }
function Num(j:J,d:real):real { var c := ReadNum(j); if c.F? then c.v else d }
function Max0(x:real):real { if x<0.0 then 0.0 else x }
function R2(x:real):real { ((100.0*x+0.5).Floor as real)/100.0 }
const MaxSafe := 9007199254740991.0
function Bounded(x:real):bool { -MaxSafe <= x <= MaxSafe }
datatype Result = Outside | Throw(message:string) | Inside(payload:J,flags:seq<string>)
const Note := "Lendable value = sum(collateral par value x published Fed margin, policy-input margin table). Compared against caller-supplied runnable-liability / uninsured-deposit balance. Not a claim of actual Fed collateral eligibility or advance approval."
const Err := "Cannot convert object to primitive value"
function Pos(p:J):seq<J> { Seq(Get(p,"collateral_positions")) }
function Liabs(p:J):seq<J> { Seq(Get(p,"runnable_liabilities")) }
function Operand(r:J,k:string):J { if Truth(r) then Get(r,k) else r }
function Amount(r:J,k:string):real { Max0(Num(Operand(r,k),0.0)) }
function Margin(r:J):real { var x:=Amount(r,"margin_pct"); if x>100.0 then 100.0 else x }
function Weight(r:J,k:int):real { if k==0 then Amount(r,"par_value_musd") else if k==1 then Amount(r,"par_value_musd")*Margin(r)/100.0 else Amount(r,"balance_musd") }
function Sum(s:seq<J>,k:int):real decreases |s| { if |s|==0 then 0.0 else Sum(s[..|s|-1],k)+Weight(s[|s|-1],k) }
method Accumulate(s:seq<J>,k:int) returns (n:real)
  ensures n==Sum(s,k)
{
  n:=0.0;
  for i:=0 to |s|
    invariant n==Sum(s[..i],k)
  {
    assert s[..i+1][..i]==s[..i];
    n:=n+Weight(s[i],k);
  }
  assert s[..|s|]==s;
}
function Bad(p:J):bool { ReadNum(Get(p,"coverage_target_pct")).BadNumeric? || (exists i | 0<=i<|Pos(p)| :: ReadNum(Operand(Pos(p)[i],"par_value_musd")).BadNumeric? || ReadNum(Operand(Pos(p)[i],"margin_pct")).BadNumeric?) || (exists i | 0<=i<|Liabs(p)| :: ReadNum(Operand(Liabs(p)[i],"balance_musd")).BadNumeric?) }
function Version(p:J):J { var j:=Get(p,"margin_table_version"); if j.S? && |j.s|>0 then Txt(j.s) else Null }
function Target(p:J):real { Max0(Num(Get(p,"coverage_target_pct"),100.0)) }
function Over(a:real,b:real,c:real,t:real):bool { !Bounded(a) || !Bounded(b) || !Bounded(c) || !Bounded(t) || (c>0.0 && !Bounded(b/c*100.0)) }
function Ok(b:real,c:real,t:real):bool { c==0.0 || (c>0.0 && b/c*100.0>=t) }
lemma Nonnegative(s:seq<J>,k:int) ensures Sum(s,k)>=0.0 decreases |s| {
  if |s|>0 { Nonnegative(s[..|s|-1],k); }
}
method TwinCompute(p:J) returns (o:Result)
  ensures o.Throw? == Bad(p)
  ensures o.Throw? ==> o.message==Err
  ensures o.Outside? == (!Bad(p) && Over(Sum(Pos(p),0),Sum(Pos(p),1),Sum(Liabs(p),2),Target(p)))
  ensures o.Inside? ==> Get(o.payload,"margin_table_version")==Version(p)
  ensures o.Inside? ==> Get(o.payload,"collateral_par_value_musd")==N(R2(Sum(Pos(p),0)))
  ensures o.Inside? ==> Get(o.payload,"lendable_value_musd")==N(R2(Sum(Pos(p),1)))
  ensures o.Inside? ==> Get(o.payload,"runnable_liabilities_musd")==N(R2(Sum(Liabs(p),2)))
  ensures o.Inside? ==> Get(o.payload,"coverage_target_pct")==N(R2(Target(p)))
  ensures o.Inside? ==> Get(o.payload,"coverage_pct")== (if Sum(Liabs(p),2)==0.0 then Null else N(R2(Sum(Pos(p),1)/Sum(Liabs(p),2)*100.0)))
  ensures o.Inside? ==> Get(o.payload,"capacity_surplus_shortfall_musd")==N(R2(Sum(Pos(p),1)-Sum(Liabs(p),2)))
  ensures o.Inside? ==> Get(o.payload,"capacity_compliant")==B(Sum(Liabs(p),2)==0.0 || (Sum(Liabs(p),2)>0.0 && Sum(Pos(p),1)/Sum(Liabs(p),2)*100.0>=Target(p)))
  ensures o.Inside? ==> Get(o.payload,"note")==Txt(Note)
  ensures o.Inside? ==> o.flags==[if Ok(Sum(Pos(p),1),Sum(Liabs(p),2),Target(p)) then "DW_CAPACITY_COVERAGE_ADEQUATE" else "DW_CAPACITY_COVERAGE_BELOW_TARGET_DEFICIENT"]
{
  if Bad(p) { o:=Throw(Err); return; }
  var par:=Accumulate(Pos(p),0);
  var lend:=Accumulate(Pos(p),1);
  var run:=Accumulate(Liabs(p),2);
  var t:=Target(p);
  Nonnegative(Liabs(p),2);
  var cov:=if run>0.0 then N(R2(lend/run*100.0)) else Null;
  var pass:=if run>0.0 then lend/run*100.0>=t else true;
  o:=if Over(par,lend,run,t) then Outside else Inside(Obj(map[
    "margin_table_version":=Version(p), "collateral_par_value_musd":=N(R2(par)), "lendable_value_musd":=N(R2(lend)),
    "runnable_liabilities_musd":=N(R2(run)), "coverage_target_pct":=N(R2(t)), "coverage_pct":=cov,
    "capacity_surplus_shortfall_musd":=N(R2(lend-run)), "capacity_compliant":=B(pass), "note":=Txt(Note)
  ]),[if pass then "DW_CAPACITY_COVERAGE_ADEQUATE" else "DW_CAPACITY_COVERAGE_BELOW_TARGET_DEFICIENT"]);
}
method TwinComputeFull(p:J) returns (o:Result) { o:=TwinCompute(p); }
method AssertSpec(p:J) {
  var o:=TwinCompute(p);
  assert o.Throw? == Bad(p);
  assert o.Throw? ==> o.message==Err;
  assert o.Outside? == (!Bad(p) && Over(Sum(Pos(p),0),Sum(Pos(p),1),Sum(Liabs(p),2),Target(p)));
  assert o.Inside? ==> Get(o.payload,"margin_table_version")==Version(p);
  assert o.Inside? ==> Get(o.payload,"collateral_par_value_musd")==N(R2(Sum(Pos(p),0)));
  assert o.Inside? ==> Get(o.payload,"lendable_value_musd")==N(R2(Sum(Pos(p),1)));
  assert o.Inside? ==> Get(o.payload,"runnable_liabilities_musd")==N(R2(Sum(Liabs(p),2)));
  assert o.Inside? ==> Get(o.payload,"coverage_target_pct")==N(R2(Target(p)));
  assert o.Inside? ==> Get(o.payload,"coverage_pct")== (if Sum(Liabs(p),2)==0.0 then Null else N(R2(Sum(Pos(p),1)/Sum(Liabs(p),2)*100.0)));
  assert o.Inside? ==> Get(o.payload,"capacity_surplus_shortfall_musd")==N(R2(Sum(Pos(p),1)-Sum(Liabs(p),2)));
  assert o.Inside? ==> Get(o.payload,"capacity_compliant")==B(Sum(Liabs(p),2)==0.0 || (Sum(Liabs(p),2)>0.0 && Sum(Pos(p),1)/Sum(Liabs(p),2)*100.0>=Target(p)));
  assert o.Inside? ==> Get(o.payload,"note")==Txt(Note);
  assert o.Inside? ==> o.flags==[if Ok(Sum(Pos(p),1),Sum(Liabs(p),2),Target(p)) then "DW_CAPACITY_COVERAGE_ADEQUATE" else "DW_CAPACITY_COVERAGE_BELOW_TARGET_DEFICIENT"];
}
lemma NoLiabilities()
  ensures Sum(Liabs(Null),2)==0.0 && Ok(Sum(Pos(Null),1),Sum(Liabs(Null),2),Target(Null)) && Target(Null)==100.0
{}
lemma ExactlyAtCoverageLimit()
  ensures var p:=Obj(map["collateral_positions":=A([Obj(map["par_value_musd":=N(2.0),"margin_pct":=N(50.0)])],NonFinite),"runnable_liabilities":=A([Obj(map["balance_musd":=N(1.0)])],NonFinite)]); Sum(Pos(p),1)==1.0 && Sum(Liabs(p),2)==1.0 && Ok(Sum(Pos(p),1),Sum(Liabs(p),2),Target(p))
{}
lemma TargetDefaultAndClamp() ensures Target(Obj(map["coverage_target_pct":=Null]))==0.0 && Target(Obj(map["coverage_target_pct":=N(-4.0)]))==0.0 && Target(Obj(map["coverage_target_pct":=NF(0)]))==100.0 {}
