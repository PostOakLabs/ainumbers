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
datatype Row = Row(cls:string,loc:string,rawAmount:J,bad:bool)
datatype Input = Input(raw:J,seg:seq<Row>,cl:seq<Row>,ceil:J,bad:bool)
function Space(c:char):bool { var x:=c as int; 9<=x<=13 || x in {32,160,5760,8232,8233,8239,8287,12288,65279} || 8192<=x<=8202 }
function Left(s:string):string decreases |s| { if |s|>0 && Space(s[0]) then Left(s[1..]) else s }
function Right(s:string):string decreases |s| { if |s|>0 && Space(s[|s|-1]) then Right(s[..|s|-1]) else s }
function Clean(s:string,d:string):string { var t:=Right(Left(s)); if t=="" then d else t }
function Class(r:Row):string { Clean(r.cls,"unclassified") }
function Where(r:Row):string { Clean(r.loc,"unspecified") }
function Amount(r:Row):real { if r.rawAmount.N? && r.rawAmount.n>0.0 then r.rawAmount.n else 0.0 }
opaque function Sum(rs:seq<Row>,k:string,all:bool):real decreases |rs| { if |rs|==0 then 0.0 else (if all || Class(rs[0])==k then Amount(rs[0]) else 0.0)+Sum(rs[1..],k,all) }
function Rank(cp:char):int { var n:=cp as int; if n>=65536 then n-10240 else if n>=57344 then n+1048576 else n }
function Before(a:string,b:string):bool decreases |a| { if |a|==0 then |b|>0 else |b|>0 && (if a[0]==b[0] then Before(a[1..],b[1..]) else Rank(a[0])<Rank(b[0])) }
function Insert(a:string,xs:seq<string>):seq<string> decreases |xs| { if |xs|==0 then [a] else if a==xs[0] then xs else if Before(a,xs[0]) then [a]+xs else [xs[0]]+Insert(a,xs[1..]) }
opaque function Classes(rs:seq<Row>):seq<string> decreases |rs| { if |rs|==0 then [] else Insert(Class(rs[0]),Classes(rs[1..])) }
function Ceiling(i:Input):J { if i.ceil.N? then i.ceil else Null }
function Ratio(s:real,c:real):J { if c==0.0 then Null else N(s/c) }
function R4(x:J):J { if x.N? then N(Round(x.n,10000.0)) else Null }
opaque function Status(r:J,c:J):string { if !r.N? then "NO_CLAIMS_OUTSTANDING" else if r.n<1.0 then "UNDER_SEGREGATED" else if c.N? && r.n>c.n then "OVER_SEGREGATED" else "FULLY_SEGREGATED" }
function Line(i:Input,k:string):J { var a:=Sum(i.seg,k,false); var b:=Sum(i.cl,k,false); var r:=Ratio(a,b); O(map["asset_class":=S(k),"segregated_custody_assets_musd":=N(Round(a,100.0)),"customer_claims_musd":=N(Round(b,100.0)),"segregation_ratio":=R4(r),"status":=S(Status(r,Ceiling(i)))]) }
function Rows(i:Input):J { var ks:=Classes(i.seg+i.cl); A(seq(|ks|,j requires 0<=j<|ks| => Line(i,ks[j]))) }
function HasStatus(rs:seq<J>,s:string):bool decreases |rs| { |rs|>0 && (G(rs[0],"status")==S(s) || HasStatus(rs[1..],s)) }
function Inherited(c:string):bool { c in {"constructor","__defineGetter__","__defineSetter__","hasOwnProperty","__lookupGetter__","__lookupSetter__","isPrototypeOf","propertyIsEnumerable","toLocaleString","toString","valueOf"} }
opaque function Accumulate(rs:seq<Row>,m:map<string,J>,cleared:bool):map<string,J> decreases |rs| {
  if |rs|==0 then m else var k:=Where(rs[0]);
  if k=="__proto__" && !cleared then Accumulate(rs[1..],m,true) else
  var q:=if k in m then N(Round(Num(m[k])+Amount(rs[0]),100.0)) else if !cleared && Inherited(k) then Null else N(Round(Amount(rs[0]),100.0));
  Accumulate(rs[1..],m[k:=q],cleared)
}
function Total(i:Input):real { Sum(i.seg,"",true) }
function Claim(i:Input):real { Sum(i.cl,"",true) }
function AllRatio(i:Input):J { Ratio(Total(i),Claim(i)) }
function Overall(i:Input):string { Status(AllRatio(i),Ceiling(i)) }
function Flags(rows:seq<J>,s:string):seq<string> { ["OVERALL_"+s]+(if HasStatus(rows,"UNDER_SEGREGATED") then ["LINE_ITEM_UNDER_SEGREGATED_PRESENT"] else [])+(if HasStatus(rows,"OVER_SEGREGATED") then ["LINE_ITEM_OVER_SEGREGATED_PRESENT"] else [])+(if HasStatus(rows,"NO_CLAIMS_OUTSTANDING") then ["LINE_ITEM_NO_CLAIMS_OUTSTANDING_PRESENT"] else []) }
function Check(j:J):bool { !j.N? || BelowBound(j.n) }
function ProperRows(rs:seq<Row>):bool decreases |rs| { |rs|==0 || ((!rs[0].rawAmount.N? || IntegerSafe(rs[0].rawAmount.n)) && ProperRows(rs[1..])) }
function Fail(rs:seq<Row>):bool decreases |rs| { |rs|>0 && (rs[0].bad || Fail(rs[1..])) }
function Problem(i:Input):bool { i.bad || Fail(i.seg) || Fail(i.cl) }
opaque function Large(i:Input):bool {
  !Safe(i.raw) || (!Problem(i) && ((i.ceil.N? && !IntegerSafe(i.ceil.n)) || !ProperRows(i.seg+i.cl) || !BelowBound(Round(Total(i),100.0)) || !BelowBound(Round(Claim(i),100.0)) || !Check(R4(AllRatio(i))) || (var ls:=Arr(Rows(i)); exists k | 0<=k<|ls| :: !Check(G(ls[k],"segregation_ratio")))))
}
const Formula:="segregation_ratio = segregated_custody_assets_musd / customer_claims_musd"
const Note:="Generic, jurisdiction-neutral segregation check over caller-supplied aggregate totals only (no per-customer or per-wallet line item). Attests the computation over the inputs supplied, not an audit of their source or a determination of regulatory compliance."
datatype Result = Outside | Throw(message:string) | Inside(payload:J,flags:seq<string>)
method TwinCompute(i: Input) returns (o: Result)
  ensures o.Outside? == (Large(i))
  ensures o.Throw? == (!(Large(i)) && (Problem(i)))
  ensures o.Throw? ==> o.message == "Cannot convert object to primitive value"
  ensures o.Inside? ==> G(o.payload,"line_items")==Rows(i)
  ensures o.Inside? ==> G(o.payload,"total_segregated_musd")==N(Round(Total(i),100.0))
  ensures o.Inside? ==> G(o.payload,"total_claims_musd")==N(Round(Claim(i),100.0))
  ensures o.Inside? ==> G(o.payload,"segregation_ratio")==R4(AllRatio(i))
  ensures o.Inside? ==> G(o.payload,"status")==S(Overall(i))
  ensures o.Inside? ==> G(o.payload,"over_segregation_ceiling")==Ceiling(i)
  ensures o.Inside? ==> G(o.payload,"custody_location_breakdown")==O(Accumulate(i.seg,map[],false))
  ensures o.Inside? ==> G(o.payload,"formula")==S(Formula)
  ensures o.Inside? ==> G(o.payload,"note")==S(Note)
  ensures o.Inside? ==> o.flags==Flags(Arr(Rows(i)),Overall(i))
{
  var ls:=Rows(i); var stat:=Overall(i);
  o := if Large(i) then Outside else if Problem(i) then Throw("Cannot convert object to primitive value") else Inside(O(map["line_items":=Rows(i),"total_segregated_musd":=N(Round(Total(i),100.0)),"total_claims_musd":=N(Round(Claim(i),100.0)),"segregation_ratio":=R4(AllRatio(i)),"status":=S(Overall(i)),"over_segregation_ceiling":=Ceiling(i),"custody_location_breakdown":=O(Accumulate(i.seg,map[],false)),"formula":=S(Formula),"note":=S(Note)]),Flags(Arr(ls),stat));
}
method TwinComputeFull(i: Input) returns (o: Result)
{
  o := TwinCompute(i);
}
method AssertSpec(i: Input)
{
  var o := TwinCompute(i);
  assert o.Outside? == (Large(i));
  assert o.Throw? == (!(Large(i)) && (Problem(i)));
  assert o.Throw? ==> o.message == "Cannot convert object to primitive value";
  assert o.Inside? ==> G(o.payload,"line_items")==Rows(i);
  assert o.Inside? ==> G(o.payload,"total_segregated_musd")==N(Round(Total(i),100.0));
  assert o.Inside? ==> G(o.payload,"total_claims_musd")==N(Round(Claim(i),100.0));
  assert o.Inside? ==> G(o.payload,"segregation_ratio")==R4(AllRatio(i));
  assert o.Inside? ==> G(o.payload,"status")==S(Overall(i));
  assert o.Inside? ==> G(o.payload,"over_segregation_ceiling")==Ceiling(i);
  assert o.Inside? ==> G(o.payload,"custody_location_breakdown")==O(Accumulate(i.seg,map[],false));
  assert o.Inside? ==> G(o.payload,"formula")==S(Formula);
  assert o.Inside? ==> G(o.payload,"note")==S(Note);
  assert o.Inside? ==> o.flags==Flags(Arr(Rows(i)),Overall(i));
}
lemma {:fuel Sum, 6, 7} Example538_1()
{
  var i:=Input(O(map[]),[Row("cash","qualified_custodian_bank",N(40.000000),false),Row("ETH","cold_storage_multisig",N(16.000000),false)],[Row("cash","",N(40.000000),false),Row("ETH","",N(20.000000),false)],Null,false);
  reveal Sum(), Status();
  assert Overall(i)=="UNDER_SEGREGATED";
  assert R4(AllRatio(i))==N(0.9333);
  assert Round(Total(i),100.0)==56.0;
}
lemma {:fuel Sum, 6, 7} Example538_2()
{
  var i:=Input(O(map[]),[Row("cash","qualified_custodian_bank",N(5.000000),false)],[],Null,false);
  reveal Sum(), Status();
  assert Overall(i)=="NO_CLAIMS_OUTSTANDING";
  assert R4(AllRatio(i))==Null;
  assert Round(Total(i),100.0)==5.0;
}
lemma {:fuel Sum, 6, 7} Example538_3()
{
  var i:=Input(O(map[]),[Row("cash","qualified_custodian_bank",N(20.000000),false)],[Row("cash","",N(10.000000),false)],N(1.5),false);
  reveal Sum(), Status();
  assert Overall(i)=="OVER_SEGREGATED";
  assert R4(AllRatio(i))==N(2.0);
  assert Round(Total(i),100.0)==20.0;
}
lemma {:fuel Sum, 6, 7} Example538_4()
{
  var i:=Input(O(map[]),[Row("cash","qualified_custodian_bank",N(99.996),false)],[Row("cash","",N(100.000000),false)],Null,false);
  reveal Sum(), Status();
  assert Overall(i)=="UNDER_SEGREGATED";
  assert R4(AllRatio(i))==N(1.0);
  assert Round(Total(i),100.0)==100.0;
}
lemma {:fuel Classes,5,6} {:fuel Sum,5,6} ExampleBoundaryAndClaimsOnly()
{
  reveal Sum(), Classes(), Status();
  assert Status(N(1.0),Null)=="FULLY_SEGREGATED";
  assert Status(N(2.0),N(2.0))=="FULLY_SEGREGATED";
  var i:=Input(O(map[]),[Row("cash","bank",N(5.0),false)],[Row("securities","",N(4.0),false)],Missing,false);
  var ls:=Arr(Rows(i));
  assert |ls|==2;
  assert G(ls[0],"asset_class")==S("cash");
  assert G(ls[1],"asset_class")==S("securities");
  assert G(ls[1],"status")==S("UNDER_SEGREGATED");
}
lemma {:fuel Accumulate,5,6} ExampleLocationRoundsEachRow()
{
  reveal Accumulate();
  var rs:=[Row(" a ","x",N(1.005),false),Row("a","x",N(0.005),false),Row("","",N(-5.0),false)];
  assert Class(rs[0])=="a" && Class(rs[2])=="unclassified";
  assert Where(rs[0])=="x" && Where(rs[1])=="x" && Where(rs[2])=="unspecified";
  assert Amount(rs[0])==1.005 && Amount(rs[1])==0.005 && Amount(rs[2])==0.0;
  assert Round(1.005,100.0)==1.01 && Round(1.01+0.005,100.0)==1.02;
  assert Accumulate(rs,map[],false)==map["x":=N(1.02),"unspecified":=N(0.0)];
  assert Before("BTC","cash");
}

lemma CheckExample538_1()
{
  Example538_1();
}
lemma CheckExample538_2()
{
  Example538_2();
}
