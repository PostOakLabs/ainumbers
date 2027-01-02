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
datatype E = E(n:J,share:J,bad:bool)
datatype Row = Row(raw:J,etr:J,sbie:J,top:J,entities:seq<E>,bad:bool)
datatype Input = Input(raw:J,year:J,rows:seq<Row>,bad:bool)
function Label(v:J,d:string):J { if v.S? && |v.s|>0 then v else S(d) }
function Coerced(x:J,d:J):J { if x.N? then x else d }
function Group(i:Input):J { Label(G(i.raw,"mne_group_name"),"UNSPECIFIED") }
function Year(i:Input):J { N(Round(Num(Coerced(i.year,N(2024.0))),1.0)) }
function Version(i:Input):J { Label(G(i.raw,"gir_schema_version"),"OECD-GIR-2023-07") }
function Code(r:Row):J { Label(G(r.raw,"jurisdiction_code"),"UNSPECIFIED") }
function Decl(r:Row):J { G(r.raw,"safe_harbour_met") }
function Deemed(r:Row):bool { Decl(r)==B(true) }
function State(r:Row):string { if Deemed(r) then "met" else if Decl(r)==B(false) then "not_met" else "not_evaluated" }
function Tax(r:Row):real { if Deemed(r) then 0.0 else Num(r.top) }
function Share(e:E):real { Num(e.share) }
opaque function Shares(es:seq<E>):real decreases |es| { if |es|==0 then 0.0 else Share(es[0])+Shares(es[1..]) }
opaque function AllocOk(es:seq<E>):bool { |es|==0 || Abs(Shares(es)-1.0)<0.000001 }
function Alloc(r:Row,e:E):J { O(map["entity_name":=Label(e.n,"UNSPECIFIED"),"allocation_share":=N(Share(e)),"allocated_topup_tax":=N(Tax(r)*Share(e))]) }
function Entities(r:Row):J { A(seq(|r.entities|,k requires 0<=k<|r.entities| => Alloc(r,r.entities[k]))) }
function Compose(r:Row):J { O(map["jurisdiction_code":=Code(r),"jurisdictional_etr":=Coerced(r.etr,Null),"sbie_amount":=N(Num(r.sbie)),"raw_topup_tax":=N(Num(r.top)),"deemed_zero_topup":=B(Deemed(r)),"composed_topup_tax":=N(Tax(r)),"safe_harbour_status":=S(State(r)),"constituent_entities":=Entities(r),"allocation_sum_ok":=B(AllocOk(r.entities))]) }
function Rows(rs:seq<Row>):J { A(seq(|rs|,k requires 0<=k<|rs| => Compose(rs[k]))) }
opaque function Total(rs:seq<Row>):real decreases |rs| { if |rs|==0 then 0.0 else Tax(rs[0])+Total(rs[1..]) }
function Count(rs:seq<Row>,s:string):nat decreases |rs| { if |rs|==0 then 0 else (if State(rs[0])==s then 1 else 0)+Count(rs[1..],s) }
function AnyBad(rs:seq<Row>):bool decreases |rs| { |rs|>0 && (!AllocOk(rs[0].entities) || AnyBad(rs[1..])) }
function Xml(i:Input):J { O(map["schema_version":=Version(i),"root_element":=S("GIR"),"mne_group_name":=Group(i),"fiscal_year":=Year(i),"jurisdiction_count":=N(|i.rows| as real)]) }
function Flags(i:Input):seq<string> { (if |i.rows|==0 then ["NO_JURISDICTIONS_SUPPLIED"] else [])+(if AnyBad(i.rows) then ["CONSTITUENT_ENTITY_ALLOCATION_MISMATCH"] else [])+["GIR_COMPOSED","NOT_SUBMITTABLE_NATIONAL_GATEWAY_VARIES"]+(if Count(i.rows,"not_evaluated")>0 then ["JURISDICTIONS_MISSING_SAFE_HARBOUR_VERDICT"] else []) }
function NumSafe(v:J):bool { !v.N? || IntegerSafe(v.n) }
function ESafe(rs:seq<E>,t:real):bool decreases |rs| { |rs|==0 || (NumSafe(rs[0].share) && BelowBound(t*Share(rs[0])) && ESafe(rs[1..],t)) }
function RowSafe(rs:seq<Row>):bool decreases |rs| { |rs|==0 || (NumSafe(rs[0].top) && NumSafe(rs[0].sbie) && NumSafe(rs[0].etr) && ESafe(rs[0].entities,Tax(rs[0])) && RowSafe(rs[1..])) }
function EBad(es:seq<E>):bool decreases |es| { |es|>0 && (es[0].bad || EBad(es[1..])) }
function RBad(rs:seq<Row>):bool decreases |rs| { |rs|>0 && (rs[0].bad || EBad(rs[0].entities) || RBad(rs[1..])) }
function Fail(i:Input):bool { i.bad || RBad(i.rows) }
opaque function Large(i:Input):bool { !Safe(i.raw) || (!Fail(i) && (!NumSafe(i.year) || !BelowBound(Num(Year(i))) || !BelowBound(Total(i.rows)) || !RowSafe(i.rows))) }
datatype Result = Outside | Throw(message:string) | Inside(payload:J,flags:seq<string>)
method TwinCompute(i: Input) returns (o: Result)
  ensures o.Outside? == (Large(i))
  ensures o.Throw? == (!(Large(i)) && (Fail(i)))
  ensures o.Throw? ==> o.message == "Cannot convert object to primitive value"
  ensures o.Inside? ==> G(o.payload,"mne_group_name")==Group(i)
  ensures o.Inside? ==> G(o.payload,"fiscal_year")==Year(i)
  ensures o.Inside? ==> G(o.payload,"gir_schema_version")==Version(i)
  ensures o.Inside? ==> G(o.payload,"jurisdiction_rows")==Rows(i.rows)
  ensures o.Inside? ==> G(o.payload,"total_topup_tax")==N(Total(i.rows))
  ensures o.Inside? ==> G(o.payload,"jurisdictions_with_deemed_zero")==N(Count(i.rows,"met") as real)
  ensures o.Inside? ==> G(o.payload,"jurisdictions_not_evaluated")==N(Count(i.rows,"not_evaluated") as real)
  ensures o.Inside? ==> G(o.payload,"gir_xml_summary")==Xml(i)
  ensures o.Inside? ==> G(o.payload,"submittable")==B(false)
  ensures o.Inside? ==> o.flags==Flags(i)
{
  var rows:=Rows(i.rows); var t:=Total(i.rows);
  o := if Large(i) then Outside else if Fail(i) then Throw("Cannot convert object to primitive value") else Inside(O(map["mne_group_name":=Group(i),"fiscal_year":=Year(i),"gir_schema_version":=Version(i),"jurisdiction_rows":=rows,"total_topup_tax":=N(t),"jurisdictions_with_deemed_zero":=N(Count(i.rows,"met") as real),"jurisdictions_not_evaluated":=N(Count(i.rows,"not_evaluated") as real),"gir_xml_summary":=Xml(i),"submittable":=B(false)]),Flags(i));
}
method TwinComputeFull(i: Input) returns (o: Result)
{
  o := TwinCompute(i);
}
method AssertSpec(i: Input)
{
  var o := TwinCompute(i);
  assert o.Outside? == (Large(i));
  assert o.Throw? == (!(Large(i)) && (Fail(i)));
  assert o.Throw? ==> o.message == "Cannot convert object to primitive value";
  assert o.Inside? ==> G(o.payload,"mne_group_name")==Group(i);
  assert o.Inside? ==> G(o.payload,"fiscal_year")==Year(i);
  assert o.Inside? ==> G(o.payload,"gir_schema_version")==Version(i);
  assert o.Inside? ==> G(o.payload,"jurisdiction_rows")==Rows(i.rows);
  assert o.Inside? ==> G(o.payload,"total_topup_tax")==N(Total(i.rows));
  assert o.Inside? ==> G(o.payload,"jurisdictions_with_deemed_zero")==N(Count(i.rows,"met") as real);
  assert o.Inside? ==> G(o.payload,"jurisdictions_not_evaluated")==N(Count(i.rows,"not_evaluated") as real);
  assert o.Inside? ==> G(o.payload,"gir_xml_summary")==Xml(i);
  assert o.Inside? ==> G(o.payload,"submittable")==B(false);
  assert o.Inside? ==> o.flags==Flags(i);
}
lemma {:isolate_assertions} {:fuel Total,5,6} {:fuel Count,5,6} ExampleDeemedZero()
{
  reveal Total();
  var r:=Row(O(map["safe_harbour_met":=B(true)]),N(0.09),N(200000.0),N(400000.0),[E(S("Acme FR SAS"),N(1.0),false)],false);
  var s:=Row(O(map["safe_harbour_met":=B(false)]),N(0.11),N(100000.0),N(300000.0),[E(S("Acme IE Ltd"),N(1.0),false)],false);
  assert Tax(r)==0.0 && Tax(s)==300000.0;
  assert Total([r,s])==300000.0;
  assert State(r)=="met" && State(s)=="not_met";
  assert Count([r,s],"met")==1;
  assert G(Alloc(r,r.entities[0]),"allocated_topup_tax")==N(0.0);
  assert G(Alloc(s,s.entities[0]),"allocated_topup_tax")==N(300000.0);
}
lemma {:isolate_assertions} {:fuel Shares,5,6} ExamplePublishedMismatch()
{
  reveal Shares(), AllocOk();
  var a:=E(S("Acme NL BV1"),N(0.5),false);
  var b:=E(S("Acme NL BV2"),N(0.3),false);
  var r:=Row(O(map["safe_harbour_met":=B(false)]),N(0.1),N(50000.0),N(250000.0),[a,b],false);
  assert Shares(r.entities)==0.8;
  assert !AllocOk(r.entities);
  assert G(Alloc(r,b),"allocated_topup_tax")==N(75000.0);
  assert G(Compose(r),"jurisdictional_etr")==N(0.1);
  assert G(Compose(r),"allocation_sum_ok")==B(false);
  assert AnyBad([r]);
}
lemma {:isolate_assertions} {:fuel Shares,6,7} ExampleEmptyAndStrictTolerance()
{
  reveal Shares(), AllocOk();
  var i:=Input(O(map[]),Missing,[],false);
  assert Year(i)==N(2024.0);
  assert Group(i)==S("UNSPECIFIED");
  assert Version(i)==S("OECD-GIR-2023-07");
  assert G(Xml(i),"root_element")==S("GIR");
  assert Flags(i)==["NO_JURISDICTIONS_SUPPLIED","GIR_COMPOSED","NOT_SUBMITTABLE_NATIONAL_GATEWAY_VARIES"];
  assert AllocOk([]);
  assert !AllocOk([E(Missing,N(1.000001),false)]);
  assert AllocOk([E(Missing,N(0.9999995),false)]);
}

lemma CheckExampleDeemedZero()
{
  ExampleDeemedZero();
}
lemma CheckExamplePublishedMismatch()
{
  ExamplePublishedMismatch();
}
