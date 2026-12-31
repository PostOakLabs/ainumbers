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
datatype Tier = Tier(l:J,h:J,p:J, problem:string)
datatype Input = Input(raw:J, ix:J, th:J, cov:J, cap:J, mx:J, ts:seq<Tier>, bad:bool)
datatype Pick = MatchAt(at:nat,pct:real) | NoMatch | Broken(reason:string)
function F(q:J,d:real):real { if q.N? then q.n else d }
function Kind(i:Input):string { var k:=Str(G(i.raw,"trigger_type")); if k in {"tiered","linear_index"} then k else "threshold" }
function Coverage(i:Input):real { Num(i.cov) }
function Limit(i:Input):real { F(i.cap,Coverage(i)) }
function Top(i:Input):real { F(i.mx,if Num(i.th)>0.0 then Num(i.th)*2.0 else 1.0) }
function Lower(a:real,b:real):real { if a<b then a else b }
function Clip(x:real):real { if x<0.0 then 0.0 else Lower(x,1.0) }
opaque function Find(x:real,ts:seq<Tier>,n:nat):Pick decreases |ts| {
  if |ts|==0 then NoMatch else
  var t:=ts[0]; var h:=Num(t.h);
  if t.problem!="" then Broken(t.problem) else
  if x>=Num(t.l) && (h==0.0 || x<h) then MatchAt(n,Num(t.p)) else Find(x,ts[1..],n+1)
}
function TierResult(i:Input):Pick { if Kind(i)=="tiered" then Find(Num(i.ix),i.ts,0) else NoMatch }
opaque function Fraction(i:Input,t:Pick):real {
  if Kind(i)=="threshold" then (if Num(i.ix)>=Num(i.th) then 1.0 else 0.0) else
  if Kind(i)=="tiered" then (if t.MatchAt? then Round(Clip(t.pct/100.0),10000.0) else 1.0) else
  var d:=Top(i)-Num(i.th); Round(if d<=0.0 then 0.0 else Clip((Num(i.ix)-Num(i.th))/d),10000.0)
}
opaque function Paid(i:Input,f:real):real { Round(if Kind(i)=="threshold" && f==0.0 then 0.0 else Lower(Coverage(i)*f,Limit(i)),100.0) }
function Hit(i:Input,f:real,q:real):bool { if Kind(i)=="threshold" then f==1.0 else q>0.0 }
function Index(t:Pick):J { if t.MatchAt? then N(t.at as real) else Null }
function TopField(i:Input):J { if Kind(i)=="linear_index" then N(Top(i)) else Null }
function Reason(i:Input):string { if i.bad then "Cannot convert object to primitive value" else var t:=TierResult(i); if t.Broken? then t.reason else "" }
function Good(j:J):bool { !j.N? || IntegerSafe(j.n) }
opaque function Large(i:Input):bool { !Safe(i.raw) || (!i.bad && (!(Good(i.ix)&&Good(i.th)&&Good(i.cov)&&Good(i.cap)&&Good(i.mx)) || (Kind(i)=="linear_index" && !IntegerSafe(Top(i))) || !BelowBound(Paid(i,Fraction(i,TierResult(i))))) ) }
const C10:="PARAMETRIC-TRIGGER-MATH-V1.0-2025"
const C11:="ISO 11116:2023 (parametric insurance); Swiss Re sigma 1/2024 (cat bond triggers); AIR Worldwide trigger methodology guide 2023"
const C12:="ISO 11116:2023 parametric insurance trigger methodology; Swiss Re sigma 1/2024 cat bond trigger types (indemnity / industry loss / parametric / modelled); trigger receipt = neutral dispute artifact per IAIS ICP 19 claims handling principle."
const C13:="ZERO PII: index values, thresholds, and coverage amounts only. No policyholder, event-location, or personal data enters this kernel."
const C14:="anchor.ainumbers.co/mcp -- anchor execution_hash immediately upon trigger event to create a tamper-evident dispute artifact that neither policyholder nor insurer controls (neutral adjudication record)."
const C15:="Not legal or actuarial advice. Trigger determinations require review by a licensed actuary and the controlling policy language."
function Receipt(i:Input,t:Pick,f:real,q:real):J { O(map["trigger_type":=S(Kind(i)),"index_value":=N(Num(i.ix)),"threshold_used":=N(Num(i.th)),"max_index_used":=TopField(i),"trigger_fraction":=N(f),"trigger_hit":=B(Hit(i,f,q)),"payout_amount":=N(q),"coverage_amount":=N(Coverage(i)),"parametric_limit":=N(Limit(i)),"tier_matched_index":=Index(t)]) }
datatype Result = Outside | Throw(message:string) | Inside(payload:J,flags:seq<string>)
method TwinCompute(i: Input) returns (o: Result)
  ensures o.Outside? == (Large(i))
  ensures o.Throw? == (!(Large(i)) && (Reason(i)!=""))
  ensures o.Throw? ==> o.message == Reason(i)
  ensures o.Inside? ==> G(o.payload,"trigger_hit")==B(Hit(i,Fraction(i,TierResult(i)),Paid(i,Fraction(i,TierResult(i)))))
  ensures o.Inside? ==> G(o.payload,"payout_amount")==N(Paid(i,Fraction(i,TierResult(i))))
  ensures o.Inside? ==> G(o.payload,"trigger_fraction")==N(Fraction(i,TierResult(i)))
  ensures o.Inside? ==> G(o.payload,"trigger_type_used")==S(Kind(i))
  ensures o.Inside? ==> G(o.payload,"coverage_amount")==N(Coverage(i))
  ensures o.Inside? ==> G(o.payload,"parametric_limit")==N(Limit(i))
  ensures o.Inside? ==> G(o.payload,"index_value")==N(Num(i.ix))
  ensures o.Inside? ==> G(o.payload,"threshold_used")==N(Num(i.th))
  ensures o.Inside? ==> G(o.payload,"tier_matched_index")==Index(TierResult(i))
  ensures o.Inside? ==> G(o.payload,"trigger_receipt")==Receipt(i,TierResult(i),Fraction(i,TierResult(i)),Paid(i,Fraction(i,TierResult(i))))
  ensures o.Inside? ==> G(o.payload,"table_version")==S(C10)
  ensures o.Inside? ==> G(o.payload,"table_source")==S(C11)
  ensures o.Inside? ==> G(o.payload,"regulatory_basis")==S(C12)
  ensures o.Inside? ==> G(o.payload,"pii_note")==S(C13)
  ensures o.Inside? ==> G(o.payload,"anchor_surface")==S(C14)
  ensures o.Inside? ==> G(o.payload,"not_legal_advice")==S(C15)
  ensures o.Inside? ==> o.flags==[]
{
  var t:=TierResult(i); var f:=Fraction(i,t); var q:=Paid(i,f);
  o := if Large(i) then Outside else if Reason(i)!="" then Throw(Reason(i)) else Inside(O(map["trigger_hit":=B(Hit(i,f,q)),"payout_amount":=N(q),"trigger_fraction":=N(f),"trigger_type_used":=S(Kind(i)),"coverage_amount":=N(Coverage(i)),"parametric_limit":=N(Limit(i)),"index_value":=N(Num(i.ix)),"threshold_used":=N(Num(i.th)),"tier_matched_index":=Index(t),"trigger_receipt":=Receipt(i,t,f,q),"table_version":=S(C10),"table_source":=S(C11),"regulatory_basis":=S(C12),"pii_note":=S(C13),"anchor_surface":=S(C14),"not_legal_advice":=S(C15)]),[]);
}
method TwinComputeFull(i: Input) returns (o: Result)
{
  o := TwinCompute(i);
}
method AssertSpec(i: Input)
{
  var o := TwinCompute(i);
  assert o.Outside? == (Large(i));
  assert o.Throw? == (!(Large(i)) && (Reason(i)!=""));
  assert o.Throw? ==> o.message == Reason(i);
  assert o.Inside? ==> G(o.payload,"trigger_hit")==B(Hit(i,Fraction(i,TierResult(i)),Paid(i,Fraction(i,TierResult(i)))));
  assert o.Inside? ==> G(o.payload,"payout_amount")==N(Paid(i,Fraction(i,TierResult(i))));
  assert o.Inside? ==> G(o.payload,"trigger_fraction")==N(Fraction(i,TierResult(i)));
  assert o.Inside? ==> G(o.payload,"trigger_type_used")==S(Kind(i));
  assert o.Inside? ==> G(o.payload,"coverage_amount")==N(Coverage(i));
  assert o.Inside? ==> G(o.payload,"parametric_limit")==N(Limit(i));
  assert o.Inside? ==> G(o.payload,"index_value")==N(Num(i.ix));
  assert o.Inside? ==> G(o.payload,"threshold_used")==N(Num(i.th));
  assert o.Inside? ==> G(o.payload,"tier_matched_index")==Index(TierResult(i));
  assert o.Inside? ==> G(o.payload,"trigger_receipt")==Receipt(i,TierResult(i),Fraction(i,TierResult(i)),Paid(i,Fraction(i,TierResult(i))));
  assert o.Inside? ==> G(o.payload,"table_version")==S(C10);
  assert o.Inside? ==> G(o.payload,"table_source")==S(C11);
  assert o.Inside? ==> G(o.payload,"regulatory_basis")==S(C12);
  assert o.Inside? ==> G(o.payload,"pii_note")==S(C13);
  assert o.Inside? ==> G(o.payload,"anchor_surface")==S(C14);
  assert o.Inside? ==> G(o.payload,"not_legal_advice")==S(C15);
  assert o.Inside? ==> o.flags==[];
}
lemma Example0()
{
  var i:=Input(O(map["trigger_type" := S("threshold"), "index_value" := N(120.000000), "threshold" := N(100.000000), "coverage_amount" := N(50000.000000), "parametric_limit" := N(50000.000000)]),N(120.0),N(100.0),N(50000.0),N(50000.0),Missing,[],false);
  reveal Fraction(), Paid();
  var t:=TierResult(i);
  var f:=Fraction(i,t);
  var q:=Paid(i,f);
  assert f==1.0;
  assert q==50000.0;
  assert Hit(i,f,q)==true;
}
lemma Example1()
{
  var i:=Input(O(map["trigger_type" := S("threshold"), "index_value" := N(85.000000), "threshold" := N(100.000000), "coverage_amount" := N(50000.000000), "parametric_limit" := N(50000.000000)]),N(85.0),N(100.0),N(50000.0),N(50000.0),Missing,[],false);
  reveal Fraction(), Paid();
  var t:=TierResult(i);
  var f:=Fraction(i,t);
  var q:=Paid(i,f);
  assert f==0.0;
  assert q==0.0;
  assert Hit(i,f,q)==false;
}
lemma Example2()
{
  var i:=Input(O(map["trigger_type" := S("linear_index"), "index_value" := N(60.000000), "threshold" := N(50.000000), "max_index" := N(100.000000), "coverage_amount" := N(100000.000000), "parametric_limit" := N(100000.000000)]),N(60.0),N(50.0),N(100000.0),N(100000.0),N(100.0),[],false);
  reveal Fraction(), Paid();
  var t:=TierResult(i);
  var f:=Fraction(i,t);
  var q:=Paid(i,f);
  assert f==0.2;
  assert q==20000.0;
  assert Hit(i,f,q)==true;
}
lemma ExampleThresholdAtBoundaryAndCap()
{
  reveal Fraction(), Paid();
  var i:=Input(O(map[]),N(10.0),N(10.0),N(8.0),N(3.0),Missing,[],false);
  assert Fraction(i,NoMatch)==1.0;
  assert Paid(i,1.0)==3.0;
  assert Hit(i,1.0,3.0);
}
lemma ExampleTierRoundedButZeroPay()
{
  reveal Fraction(), Paid();
  var i:=Input(O(map["trigger_type":=S("tiered")]),N(10.0),Missing,N(1.0),N(0.0),Missing,[],false);
  var f:=Fraction(i,MatchAt(0,34.195));
  assert f==0.342;
  assert Paid(i,f)==0.0;
  assert !Hit(i,f,0.0);
}
lemma {:fuel Find, 5, 6} ExampleFirstTierWins()
{
  reveal Find(), Fraction();
  var i:=Input(O(map["trigger_type":=S("tiered")]),N(25.0),Missing,N(10.0),Missing,Missing,[Tier(N(0.0),N(25.0),N(10.0),""),Tier(N(25.0),N(0.0),N(25.0),""),Tier(N(0.0),N(0.0),N(100.0),"")],false);
  var t:=TierResult(i);
  assert t==MatchAt(1,25.0);
  assert Fraction(i,t)==0.25;
}
