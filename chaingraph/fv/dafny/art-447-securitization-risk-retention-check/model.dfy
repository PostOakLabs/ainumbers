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
datatype Input = Input(raw:J,total:J,held:J,bad:bool)
function Positive(x:J):real { if x.N? && x.n>0.0 then x.n else 0.0 }
opaque function Exposure(i:Input):real { Positive(i.total) }
opaque function Retained(i:Input):real { Positive(i.held) }
opaque function Actual(i:Input):J { if Exposure(i)>0.0 then N(Round(Retained(i)/Exposure(i)*100.0,100.0)) else Null }
function US(i:Input):bool { G(i.raw,"jurisdiction")==S("us") }
function Qrm(i:Input):bool { US(i) && Truth(G(i.raw,"all_exposures_qrm_qualified")) }
function Req(i:Input):real { if Qrm(i) then 0.0 else 5.0 }
function Sole(i:Input):bool { !US(i) && Truth(G(i.raw,"retainer_is_sole_purpose_entity")) }
function Hedged(i:Input):bool { Truth(G(i.raw,"retained_interest_hedged_or_sold")) }
function MethodName(i:Input):string { Str(G(i.raw,"retention_method")) }
function Valid(i:Input):bool { MethodName(i) in {"vertical_slice","horizontal_first_loss","l_shaped","representative_sample","sellers_interest"} }
opaque function Reasons(i:Input):seq<string> {
  var a:=Actual(i);
  (if !Valid(i) then ["INVALID_RETENTION_METHOD"] else [])+(if Req(i)>0.0 && (!a.N? || a.n<Req(i)) then ["RETENTION_BELOW_REQUIRED_THRESHOLD"] else [])+(if Sole(i) then ["RETAINER_FAILS_SOLE_PURPOSE_TEST"] else [])+(if Hedged(i) then ["RETAINED_INTEREST_HEDGED_OR_SOLD"] else [])
}
opaque function Large(i:Input):bool { !Safe(i.raw) || (!i.bad && ((i.total.N? && !IntegerSafe(i.total.n)) || (i.held.N? && !IntegerSafe(i.held.n)) || !BelowBound(Round(Exposure(i),100.0)) || !BelowBound(Round(Retained(i),100.0)) || (Actual(i).N? && !BelowBound(Actual(i).n)))) }
function Texts(s:seq<string>):J { A(seq(|s|,k requires 0<=k<|s| => S(s[k]))) }
const Basis:="EU Securitisation Regulation (EU) 2017/2402 Art.6 (originator/sponsor/original-lender net economic interest, ongoing 5% retention, no hedging/sale, sole-purpose-entity prohibition); U.S. Credit Risk Retention Rule (Dodd-Frank Sec.941, Reg RR, 12 CFR Part 244) 5% base retention with 12 CFR 244.13 Qualified Residential Mortgage exemption."
const Note:="Deterministic structural check from caller-supplied retention method, exposure/retained nominal amounts, and jurisdiction-specific flags for a single reporting date."
datatype Result = Outside | Throw(message:string) | Inside(payload:J,flags:seq<string>)
method TwinCompute(i: Input) returns (o: Result)
  ensures o.Outside? == (Large(i))
  ensures o.Throw? == (!(Large(i)) && (i.bad))
  ensures o.Throw? ==> o.message == "Cannot convert object to primitive value"
  ensures o.Inside? ==> G(o.payload,"jurisdiction")==S(if US(i) then "us" else "eu")
  ensures o.Inside? ==> G(o.payload,"retention_method")==S(MethodName(i))
  ensures o.Inside? ==> G(o.payload,"retention_method_valid")==B(Valid(i))
  ensures o.Inside? ==> G(o.payload,"total_securitized_exposure_musd")==N(Round(Exposure(i),100.0))
  ensures o.Inside? ==> G(o.payload,"retained_amount_musd")==N(Round(Retained(i),100.0))
  ensures o.Inside? ==> G(o.payload,"actual_retention_pct")==Actual(i)
  ensures o.Inside? ==> G(o.payload,"required_retention_pct")==N(Req(i))
  ensures o.Inside? ==> G(o.payload,"qrm_exemption_applied")==B(Qrm(i))
  ensures o.Inside? ==> G(o.payload,"retainer_is_sole_purpose_entity")==B(Sole(i))
  ensures o.Inside? ==> G(o.payload,"retained_interest_hedged_or_sold")==B(Hedged(i))
  ensures o.Inside? ==> G(o.payload,"compliant")==B(|Reasons(i)|==0)
  ensures o.Inside? ==> G(o.payload,"breach_reasons")==Texts(Reasons(i))
  ensures o.Inside? ==> G(o.payload,"regulatory_basis")==S(Basis)
  ensures o.Inside? ==> G(o.payload,"note")==S(Note)
  ensures o.Inside? ==> o.flags==[if |Reasons(i)|==0 then "RETENTION_COMPLIANT" else "RETENTION_NONCOMPLIANT"]
{
  var rs:=Reasons(i); var ok:=|rs|==0;
  o := if Large(i) then Outside else if i.bad then Throw("Cannot convert object to primitive value") else Inside(O(map["jurisdiction":=S(if US(i) then "us" else "eu"),"retention_method":=S(MethodName(i)),"retention_method_valid":=B(Valid(i)),"total_securitized_exposure_musd":=N(Round(Exposure(i),100.0)),"retained_amount_musd":=N(Round(Retained(i),100.0)),"actual_retention_pct":=Actual(i),"required_retention_pct":=N(Req(i)),"qrm_exemption_applied":=B(Qrm(i)),"retainer_is_sole_purpose_entity":=B(Sole(i)),"retained_interest_hedged_or_sold":=B(Hedged(i)),"compliant":=B(ok),"breach_reasons":=Texts(rs),"regulatory_basis":=S(Basis),"note":=S(Note)]),[if ok then "RETENTION_COMPLIANT" else "RETENTION_NONCOMPLIANT"]);
}
method TwinComputeFull(i: Input) returns (o: Result)
{
  o := TwinCompute(i);
}
method AssertSpec(i: Input)
{
  var o := TwinCompute(i);
  assert o.Outside? == (Large(i));
  assert o.Throw? == (!(Large(i)) && (i.bad));
  assert o.Throw? ==> o.message == "Cannot convert object to primitive value";
  assert o.Inside? ==> G(o.payload,"jurisdiction")==S(if US(i) then "us" else "eu");
  assert o.Inside? ==> G(o.payload,"retention_method")==S(MethodName(i));
  assert o.Inside? ==> G(o.payload,"retention_method_valid")==B(Valid(i));
  assert o.Inside? ==> G(o.payload,"total_securitized_exposure_musd")==N(Round(Exposure(i),100.0));
  assert o.Inside? ==> G(o.payload,"retained_amount_musd")==N(Round(Retained(i),100.0));
  assert o.Inside? ==> G(o.payload,"actual_retention_pct")==Actual(i);
  assert o.Inside? ==> G(o.payload,"required_retention_pct")==N(Req(i));
  assert o.Inside? ==> G(o.payload,"qrm_exemption_applied")==B(Qrm(i));
  assert o.Inside? ==> G(o.payload,"retainer_is_sole_purpose_entity")==B(Sole(i));
  assert o.Inside? ==> G(o.payload,"retained_interest_hedged_or_sold")==B(Hedged(i));
  assert o.Inside? ==> G(o.payload,"compliant")==B(|Reasons(i)|==0);
  assert o.Inside? ==> G(o.payload,"breach_reasons")==Texts(Reasons(i));
  assert o.Inside? ==> G(o.payload,"regulatory_basis")==S(Basis);
  assert o.Inside? ==> G(o.payload,"note")==S(Note);
  assert o.Inside? ==> o.flags==[if |Reasons(i)|==0 then "RETENTION_COMPLIANT" else "RETENTION_NONCOMPLIANT"];
}
lemma ExampleThresholdPass()
{
  var i := Input(O(map["jurisdiction" := S("eu"), "retention_method" := S("vertical_slice"), "total_securitized_exposure_musd" := N(2000.000000), "retained_amount_musd" := N(100.000000), "all_exposures_qrm_qualified" := B(false), "retainer_is_sole_purpose_entity" := B(false), "retained_interest_hedged_or_sold" := B(false)]),N(2000.0),N(100.0),false);
  reveal Exposure(), Retained(), Actual(), Reasons();
  assert Valid(i) && Req(i)==5.0;
  assert Actual(i)==N(5.0);
  assert Reasons(i)==[];
}
lemma ExampleBelowFails()
{
  var i := Input(O(map["jurisdiction" := S("eu"), "retention_method" := S("horizontal_first_loss"), "total_securitized_exposure_musd" := N(1500.000000), "retained_amount_musd" := N(45.000000), "all_exposures_qrm_qualified" := B(false), "retainer_is_sole_purpose_entity" := B(false), "retained_interest_hedged_or_sold" := B(false)]),N(1500.0),N(45.0),false);
  reveal Exposure(), Retained(), Actual(), Reasons();
  assert Valid(i) && Req(i)==5.0;
  assert Actual(i)==N(3.0);
  assert Reasons(i)==["RETENTION_BELOW_REQUIRED_THRESHOLD"];
}
lemma ExampleUsExempt()
{
  var i := Input(O(map["jurisdiction" := S("us"), "retention_method" := S("sellers_interest"), "total_securitized_exposure_musd" := N(0.000000), "retained_amount_musd" := N(0.000000), "all_exposures_qrm_qualified" := B(true), "retainer_is_sole_purpose_entity" := B(false), "retained_interest_hedged_or_sold" := B(false)]),N(0.0),N(0.0),false);
  reveal Exposure(), Retained(), Actual(), Reasons();
  assert Valid(i) && Req(i)==0.0;
  assert Actual(i)==Null;
  assert Reasons(i)==[];
}
