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
datatype Input = Input(raw:J,c:string,f:string,b:string,cu:string,cb:bool,fb:bool,bb:bool)
function Default(v:J,d:string):J { if Truth(v) then v else S(d) }
function V(i:Input,k:string,d:string):J { Default(G(i.raw,k),d) }
function Inst(i:Input):J { V(i,"instType","payment_institution") }
function PSD(i:Input):J { V(i,"psd2Status","mostly_compliant") }
function Consent(i:Input):J { V(i,"consentMaturity","standard") }
function Baas(i:Input):J { V(i,"baasScope","none") }
function Jur(i:Input):J { V(i,"jurisdiction","eu_single") }
function Opt(i:Input,k:string,d:string):seq<J> { var a:=G(i.raw,k); if a.A? then a.xs else [Default(a,d)] }
function OF(i:Input):seq<J> { Opt(i,"openFinance","of_none") }
function TPP(i:Input):seq<J> { Opt(i,"tppTypes","tpp_none") }
function SCA(i:Input):seq<J> { Opt(i,"scaExemptions","sca_none") }
function Contains(s:string,p:string):bool decreases |s| { |p|<=|s| && (s[..|p|]==p || (|s|>0 && Contains(s[1..],p))) }
function UK(i:Input):bool { var j:=Jur(i); if j==S("eu_single") then false else if j==S("uk") then true else if j.S? then Contains(j.s,"uk") else j.A? && S("uk") in j.xs }
function Count(vs:seq<J>,ks:seq<string>):nat decreases |ks| { if |ks|==0 then 0 else (if S(ks[0]) in vs then 1 else 0)+Count(vs,ks[1..]) }
function Min(a:real,b:real):real { if a<b then a else b }
function MaxOf(a:real,b:real):real { if a>b then a else b }
function Clamp(a:real):real { MaxOf(0.0,Min(a,100.0)) }
function Score(k:string,ds:map<string,real>,d:real):J { if k in ds then N(ds[k]) else if k=="__proto__" then O(map[]) else if k in {"constructor","__defineGetter__","__defineSetter__","hasOwnProperty","__lookupGetter__","__lookupSetter__","isPrototypeOf","propertyIsEnumerable","toLocaleString","toString","valueOf"} then Missing else N(d) }
function Shift(j:J,a:real,m:real):J { if j.N? then N(MaxOf(m,j.n+a)) else NF(0) }
opaque function D1(i:Input):real { var l:=V(i,"openBankingLevel","ob_testing"); Min(50.0+(if l==S("ob_live") then 25.0 else if l==S("ob_testing") then 10.0 else 0.0)+5.0*(Count(OF(i),["of_savings","of_investments","of_insurance","of_pension","of_mortgage"]) as real)+(if PSD(i)==S("fully_compliant") then 15.0 else if PSD(i)==S("mostly_compliant") then 8.0 else 0.0),100.0) }
opaque function D2(i:Input):real { var s:=TPP(i); Clamp(40.0+15.0*(Count(s,["tpp_pisp","tpp_aisp","tpp_piisp"]) as real)-(if S("tpp_none") in s then 10.0 else 0.0)+(if Inst(i)==S("fintech_tpp") then 10.0 else if Inst(i)==S("baas_platform") then 5.0 else 0.0)) }
opaque function D3(i:Input):real { var s:=SCA(i); if S("sca_none") in s then 20.0 else Min(30.0+12.0*(Count(s,["sca_low_value","sca_recurring","sca_trusted","sca_tra","sca_corp"]) as real),100.0) }
opaque function D4(i:Input):J { var c:=Score(if Truth(G(i.raw,"consentMaturity")) then i.c else "standard",map["advanced":=90.0,"standard":=65.0,"basic":=35.0,"none":=10.0],65.0); if Inst(i)==S("baas_platform") && Consent(i)!=S("advanced") then (if c.N? then N(c.n-15.0) else NF(0)) else c }
opaque function D5(i:Input):J { var f:=Score(if Truth(G(i.raw,"fraudLiability")) then i.f else "shared",map["zero_liability":=90.0,"shared":=70.0,"payer_bears":=40.0,"undefined":=15.0],70.0); if UK(i) then Shift(f,-10.0,10.0) else f }
opaque function D6(i:Input):J { var b:=Score(if Truth(G(i.raw,"baasScope")) then i.b else "none",map["none":=80.0,"limited":=65.0,"moderate":=50.0,"extensive":=30.0],80.0); if b.N? then N(Clamp(b.n-(if Baas(i)==S("extensive") && PSD(i)!=S("fully_compliant") then 20.0 else 0.0)+(if Baas(i)==S("extensive") && Consent(i)==S("advanced") then 20.0 else 0.0))) else NF(0) }
function DS(i:Input):seq<J> { [N(D1(i)),N(D2(i)),N(D3(i)),D4(i),D5(i),D6(i)] }
function Dict(i:Input):J { var ds:=DS(i); var m:=map["d1":=ds[0],"d2":=ds[1],"d3":=ds[2],"d4":=ds[3],"d5":=ds[4],"d6":=ds[5]]; O(map k | k in m && !m[k].Missing? :: if m[k].NF? then Null else m[k]) }
function DataNum(a:J):bool { a.N? }
opaque function Sum(i:Input):J { var d:=DS(i); if forall k | 0<=k<6 :: DataNum(d[k]) then N((20.0*Num(d[0])+18.0*Num(d[1])+18.0*Num(d[2])+20.0*Num(d[3])+14.0*Num(d[4])+10.0*Num(d[5]))/100.0) else Null }
function Overall(i:Input):J { var s:=Sum(i); if s.N? then N(Round(s.n,1.0)) else Null }
function GE(q:J,b:real):bool { q.N? && q.n>=b }
function LT(q:J,b:real):bool { q.N? && q.n<b }
opaque function Band(q:J):string { if GE(q,80.0) then "Strong Readiness" else if GE(q,60.0) then "Moderate Readiness" else if GE(q,40.0) then "Partial Readiness" else "Early Stage" }
function Gaps(xs:seq<J>):nat decreases |xs| { if |xs|==0 then 0 else (if LT(xs[0],40.0) then 1 else 0)+Gaps(xs[1..]) }
opaque function Verdict(s:J,g:nat):string { if g>=3 || LT(s,40.0) then "High Regulatory Risk" else if g>=1 || LT(s,65.0) then "Moderate Readiness — Targeted Gap Remediation Required" else "Strong PSD3/PSR Readiness — Monitor & Maintain" }
function ConsFlag(i:Input):string { if Truth(G(i.raw,"consentMaturity")) then i.cu else "STANDARD" }
function Flags(i:Input,s:J,g:nat):seq<string> { ["PSD3_PSR_READINESS_ASSESSED","COMPLIANCE_MANDATE_ISSUED",if GE(s,75.0) then "PSD3_STRONG_READINESS" else "PSD3_GAP_REMEDIATION_REQUIRED",if g>0 then "CRITICAL_GAPS_IDENTIFIED" else "NO_CRITICAL_GAPS"]+(if UK(i) then ["UK_PSR_SCOPE"] else [])+(if S("tpp_none") !in TPP(i) then ["TPP_LICENSED"] else [])+["CONSENT_MATURITY_"+ConsFlag(i)] }
function Coerce(a:J,e:bool):bool { Truth(a) && e }
function Reason(i:Input):string {
  if i.raw.Null? then "Cannot read properties of null (reading 'instType')" else
  if i.raw.Missing? then "Cannot read properties of undefined (reading 'instType')" else
  if Coerce(G(i.raw,"consentMaturity"),i.cb) then "Cannot convert object to primitive value" else
  if Coerce(G(i.raw,"fraudLiability"),i.fb) then "Cannot convert object to primitive value" else
  if !Jur(i).A? && !Jur(i).S? then "jurisdiction.includes is not a function" else
  if Coerce(G(i.raw,"baasScope"),i.bb) then "Cannot convert object to primitive value" else
  if !Consent(i).S? then "consentMaturity.toUpperCase is not a function" else ""
}
datatype Result = Outside | Throw(message:string) | Inside(payload:J,flags:seq<string>)
method TwinCompute(i: Input) returns (o: Result)
  ensures o.Outside? == (!Safe(i.raw))
  ensures o.Throw? == (!(!Safe(i.raw)) && (Reason(i)!=""))
  ensures o.Throw? ==> o.message == Reason(i)
  ensures o.Inside? ==> G(o.payload,"overall_readiness_score")==Overall(i)
  ensures o.Inside? ==> G(o.payload,"band")==S(Band(Overall(i)))
  ensures o.Inside? ==> G(o.payload,"verdict")==S(Verdict(Overall(i),Gaps(DS(i))))
  ensures o.Inside? ==> G(o.payload,"critical_gaps")==N(Gaps(DS(i)) as real)
  ensures o.Inside? ==> G(o.payload,"domain_scores")==Dict(i)
  ensures o.Inside? ==> o.flags==Flags(i,Overall(i),Gaps(DS(i)))
{
  var s:=Overall(i); var g:=Gaps(DS(i));
  o := if !Safe(i.raw) then Outside else if Reason(i)!="" then Throw(Reason(i)) else Inside(O(map["overall_readiness_score":=s,"band":=S(Band(s)),"verdict":=S(Verdict(s,g)),"critical_gaps":=N(g as real),"domain_scores":=Dict(i)]),Flags(i,s,g));
}
method TwinComputeFull(i: Input) returns (o: Result)
{
  o := TwinCompute(i);
}
method AssertSpec(i: Input)
{
  var o := TwinCompute(i);
  assert o.Outside? == (!Safe(i.raw));
  assert o.Throw? == (!(!Safe(i.raw)) && (Reason(i)!=""));
  assert o.Throw? ==> o.message == Reason(i);
  assert o.Inside? ==> G(o.payload,"overall_readiness_score")==Overall(i);
  assert o.Inside? ==> G(o.payload,"band")==S(Band(Overall(i)));
  assert o.Inside? ==> G(o.payload,"verdict")==S(Verdict(Overall(i),Gaps(DS(i))));
  assert o.Inside? ==> G(o.payload,"critical_gaps")==N(Gaps(DS(i)) as real);
  assert o.Inside? ==> G(o.payload,"domain_scores")==Dict(i);
  assert o.Inside? ==> o.flags==Flags(i,Overall(i),Gaps(DS(i)));
}
lemma {:isolate_assertions} {:fuel Count,8,9} {:fuel Gaps,8,9} ExamplePublishedMinimal()
{
  reveal D1(), D2(), D3(), D4(), D5(), D6(), Sum(), Band(), Verdict();
  var i:=Input(O(map["tppTypes":=A([S("tpp_pisp")]),"scaExemptions":=A([S("sca_low_value")])]),"","","","",false,false,false);
  assert D1(i)==68.0;
  assert D2(i)==55.0;
  assert D3(i)==42.0;
  assert D4(i)==N(65.0);
  assert !UK(i);
  assert D5(i)==N(70.0);
  assert D6(i)==N(80.0);
  assert DS(i)==[N(68.0),N(55.0),N(42.0),N(65.0),N(70.0),N(80.0)];
  assert Sum(i)==N(61.86);
  assert Overall(i)==N(62.0);
  assert Band(Overall(i))=="Moderate Readiness" && Gaps(DS(i))==0;
  assert Verdict(Overall(i),0)=="Moderate Readiness — Targeted Gap Remediation Required";
}
lemma {:isolate_assertions} {:fuel Count,8,9} {:fuel Gaps,8,9} ExamplePlatformCritical()
{
  reveal D1(), D2(), D3(), D4(), D5(), D6(), Sum(), Band(), Verdict();
  var i:=Input(O(map["instType":=S("baas_platform"),"openBankingLevel":=S("other"),"psd2Status":=S("other"),"jurisdiction":=S("uk"),"consentMaturity":=S("none"),"fraudLiability":=S("undefined"),"baasScope":=S("extensive")]),"none","undefined","extensive","NONE",false,false,false);
  assert UK(i);
  assert D5(i)==N(10.0);
  assert DS(i)==[N(50.0),N(35.0),N(20.0),N(-5.0),N(10.0),N(10.0)];
  assert Sum(i)==N(21.3);
  assert Overall(i)==N(21.0) && Gaps(DS(i))==5;
  assert Band(Overall(i))=="Early Stage" && Verdict(Overall(i),5)=="High Regulatory Risk";
  assert S("tpp_none") in TPP(i);
  assert ConsFlag(i)=="NONE";
  assert !GE(Overall(i),75.0);
  var fs:=Flags(i,N(21.0),5);
  assert |fs|==6;
  assert fs[2]=="PSD3_GAP_REMEDIATION_REQUIRED";
  assert fs[4]=="UK_PSR_SCOPE";
}
lemma {:isolate_assertions} ExampleBandEdges()
{
  reveal Band(), Verdict(), D1();
  var p:=Input(O(map["openBankingLevel":=S("ob_live")]),"","","","",false,false,false);
  assert D1(p)==83.0;
  assert Gaps([N(39.0),N(40.0)])==1;
  assert Band(N(39.0))=="Early Stage" && Band(N(40.0))=="Partial Readiness";
  assert Band(N(59.0))=="Partial Readiness" && Band(N(60.0))=="Moderate Readiness";
  assert Band(N(79.0))=="Moderate Readiness" && Band(N(80.0))=="Strong Readiness";
  assert Verdict(N(65.0),0)=="Strong PSD3/PSR Readiness — Monitor & Maintain";
  assert Verdict(N(64.0),0)=="Moderate Readiness — Targeted Gap Remediation Required";
  assert Verdict(N(80.0),3)=="High Regulatory Risk";
}

lemma CheckExamplePublishedMinimal()
{
  ExamplePublishedMinimal();
}
lemma CheckExamplePlatformCritical()
{
  ExamplePlatformCritical();
}
