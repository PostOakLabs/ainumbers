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
datatype Text = Text(s:string,bad:bool)
datatype Pair = Pair(id:Text,res:Text)
datatype Input = Input(raw:J,c:Text,h:Text,p:Text,u:Text,t:J,tbad:bool,ss:seq<Text>,rs:seq<Pair>)
function Space(c:char):bool { var n:=c as int; 9<=n<=13 || n in {32,160,5760,8232,8233,8239,8287,12288,65279} || 8192<=n<=8202 }
function Left(s:string):string decreases |s| { if |s|>0 && Space(s[0]) then Left(s[1..]) else s }
function Right(s:string):string decreases |s| { if |s|>0 && Space(s[|s|-1]) then Right(s[..|s|-1]) else s }
function Trim(t:Text):string { Right(Left(t.s)) }
function Maybe(t:Text):J { var s:=Trim(t); if s=="" then Null else S(s) }
function Lower(c:char):char { if 'A'<=c<='Z' then ((c as int)+32) as char else c }
opaque function Kind(t:Text):string { var s:=Trim(t); if |s|!=4 then "invalid" else
  if Lower(s[0])=='p' && Lower(s[1])=='a' && Lower(s[2])=='s' && Lower(s[3])=='s' then "pass" else if Lower(s[0])=='f' && Lower(s[1])=='a' && Lower(s[2])=='i' && Lower(s[3])=='l' then "fail" else "invalid" }
opaque function Ids(rs:seq<Text>):seq<string> decreases |rs| { if |rs|==0 then [] else var k:=Trim(rs[0]); (if k=="" then [] else [k])+Ids(rs[1..]) }
opaque function Record(rs:seq<Pair>,m:map<string,string>,order:seq<string>):(map<string,string>,seq<string>) decreases |rs| { if |rs|==0 then (m,order) else var r:=rs[0]; var k:=Trim(r.id); if k=="" then Record(rs[1..],m,order) else Record(rs[1..],m[k:=Kind(r.res)],if k in m then order else order+[k]) }
function Map(i:Input):map<string,string> { Record(i.rs,map[],[]).0 }
function Order(i:Input):seq<string> { Record(i.rs,map[],[]).1 }
function Existing(ids:seq<string>,m:map<string,string>,want:bool):seq<string> decreases |ids| { if |ids|==0 then [] else (if (ids[0] in m)==want then [ids[0]] else [])+Existing(ids[1..],m,want) }
function Extra(xs:seq<string>,ids:seq<string>):seq<string> decreases |xs| { if |xs|==0 then [] else (if xs[0] !in ids then [xs[0]] else [])+Extra(xs[1..],ids) }
function Select(ids:seq<string>,m:map<string,string>,v:string):seq<string> decreases |ids| { if |ids|==0 then [] else var k:=ids[0]; (if k in m && m[k]==v then [k] else [])+Select(ids[1..],m,v) }
function List(v:seq<string>):J { A(seq(|v|,k requires 0<=k<|v| => S(v[k]))) }
function Sample(i:Input):seq<string> { Ids(i.ss) }
function MissingIds(i:Input):seq<string> { Existing(Sample(i),Map(i),false) }
function Tested(i:Input):seq<string> { Existing(Sample(i),Map(i),true) }
function Passed(i:Input):seq<string> { Select(Sample(i),Map(i),"pass") }
function Failed(i:Input):seq<string> { Select(Sample(i),Map(i),"fail") }
function Coverage(i:Input):bool { |Sample(i)|>0 && |MissingIds(i)|==0 }
function Rate(f:nat,n:nat):real { if n==0 then 0.0 else (f as real)/(n as real) }
function Tol(i:Input):nat { var x:=Num(i.t); if x<=0.0 then 0 else x.Floor }
function Within(i:Input):bool { Coverage(i) && |Failed(i)|<=Tol(i) }
opaque function Conclusion(i:Input):string { if !Coverage(i) then "incomplete" else if Within(i) then "operating_effectively" else "exception_noted" }
function Deficiency(xs:seq<string>):J { if |xs|==0 then Null else O(map["classification_pending":=B(true),"exception_count":=N(|xs| as real),"exception_items":=List(xs),"reason_code":=Null]) }
function Flags(c:string):seq<string> { ["ICFR_CONTROL_TEST_EVALUATED",if c=="operating_effectively" then "ICFR_CONTROL_EFFECTIVE" else if c=="incomplete" then "ICFR_TEST_COVERAGE_INCOMPLETE" else "ICFR_DEFICIENCY_CANDIDATE"] }
function SampleError(rs:seq<Text>):bool decreases |rs| { |rs|>0 && (rs[0].bad || SampleError(rs[1..])) }
function RecordError(rs:seq<Pair>):bool decreases |rs| { |rs|>0 && (rs[0].id.bad || (Trim(rs[0].id)!="" && rs[0].res.bad) || RecordError(rs[1..])) }
function Problem(i:Input):bool { i.c.bad || i.h.bad || i.p.bad || i.u.bad || i.tbad || SampleError(i.ss) || RecordError(i.rs) }
opaque function Large(i:Input):bool { !Safe(i.raw) || (!Problem(i) && i.t.N? && !IntegerSafe(i.t.n)) }
const Note:="This artifact reconciles declared sample coverage and exception count against a tolerable-deviation threshold. Deficiency severity (control / significant / material weakness) and its reason_code are a human reviewer approval record (SPEC.md §27.2), never computed here."
datatype Result = Outside | Throw(message:string) | Inside(payload:J,flags:seq<string>)
method TwinCompute(i: Input) returns (o: Result)
  ensures o.Outside? == (Large(i))
  ensures o.Throw? == (!(Large(i)) && (Problem(i)))
  ensures o.Throw? ==> o.message == "Cannot convert object to primitive value"
  ensures o.Inside? ==> G(o.payload,"control_id")==Maybe(i.c)
  ensures o.Inside? ==> G(o.payload,"population_hash")==Maybe(i.h)
  ensures o.Inside? ==> G(o.payload,"reporting_period")==Maybe(i.p)
  ensures o.Inside? ==> G(o.payload,"sample_size")==N(|Sample(i)| as real)
  ensures o.Inside? ==> G(o.payload,"tested_count")==N(|Tested(i)| as real)
  ensures o.Inside? ==> G(o.payload,"missing_results")==List(MissingIds(i))
  ensures o.Inside? ==> G(o.payload,"extra_results")==List(Extra(Order(i),Sample(i)))
  ensures o.Inside? ==> G(o.payload,"coverage_complete")==B(Coverage(i))
  ensures o.Inside? ==> G(o.payload,"pass_count")==N(|Passed(i)| as real)
  ensures o.Inside? ==> G(o.payload,"fail_count")==N(|Failed(i)| as real)
  ensures o.Inside? ==> G(o.payload,"exception_count")==N(|Failed(i)| as real)
  ensures o.Inside? ==> G(o.payload,"exception_rate")==N(Rate(|Failed(i)|,|Sample(i)|))
  ensures o.Inside? ==> G(o.payload,"tolerable_exception_count")==N(Tol(i) as real)
  ensures o.Inside? ==> G(o.payload,"within_tolerance")==B(Within(i))
  ensures o.Inside? ==> G(o.payload,"test_conclusion")==S(Conclusion(i))
  ensures o.Inside? ==> G(o.payload,"tester_role")==S("preparer")
  ensures o.Inside? ==> G(o.payload,"tester_id")==Maybe(i.u)
  ensures o.Inside? ==> G(o.payload,"gate_status")==S("review_required")
  ensures o.Inside? ==> G(o.payload,"deficiency")==Deficiency(Failed(i))
  ensures o.Inside? ==> G(o.payload,"not_a_severity_judgment")==S(Note)
  ensures o.Inside? ==> o.flags==Flags(Conclusion(i))
{
  var xs:=Failed(i); var f:=|xs|; var n:=|Sample(i)|; var c:=Conclusion(i);
  o := if Large(i) then Outside else if Problem(i) then Throw("Cannot convert object to primitive value") else Inside(O(map["control_id":=Maybe(i.c),"population_hash":=Maybe(i.h),"reporting_period":=Maybe(i.p),"sample_size":=N(n as real),"tested_count":=N(|Tested(i)| as real),"missing_results":=List(MissingIds(i)),"extra_results":=List(Extra(Order(i),Sample(i))),"coverage_complete":=B(Coverage(i)),"pass_count":=N(|Passed(i)| as real),"fail_count":=N(f as real),"exception_count":=N(|xs| as real),"exception_rate":=N(Rate(f,n)),"tolerable_exception_count":=N(Tol(i) as real),"within_tolerance":=B(Within(i)),"test_conclusion":=S(c),"tester_role":=S("preparer"),"tester_id":=Maybe(i.u),"gate_status":=S("review_required"),"deficiency":=Deficiency(xs),"not_a_severity_judgment":=S(Note)]),Flags(c));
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
  assert o.Inside? ==> G(o.payload,"control_id")==Maybe(i.c);
  assert o.Inside? ==> G(o.payload,"population_hash")==Maybe(i.h);
  assert o.Inside? ==> G(o.payload,"reporting_period")==Maybe(i.p);
  assert o.Inside? ==> G(o.payload,"sample_size")==N(|Sample(i)| as real);
  assert o.Inside? ==> G(o.payload,"tested_count")==N(|Tested(i)| as real);
  assert o.Inside? ==> G(o.payload,"missing_results")==List(MissingIds(i));
  assert o.Inside? ==> G(o.payload,"extra_results")==List(Extra(Order(i),Sample(i)));
  assert o.Inside? ==> G(o.payload,"coverage_complete")==B(Coverage(i));
  assert o.Inside? ==> G(o.payload,"pass_count")==N(|Passed(i)| as real);
  assert o.Inside? ==> G(o.payload,"fail_count")==N(|Failed(i)| as real);
  assert o.Inside? ==> G(o.payload,"exception_count")==N(|Failed(i)| as real);
  assert o.Inside? ==> G(o.payload,"exception_rate")==N(Rate(|Failed(i)|,|Sample(i)|));
  assert o.Inside? ==> G(o.payload,"tolerable_exception_count")==N(Tol(i) as real);
  assert o.Inside? ==> G(o.payload,"within_tolerance")==B(Within(i));
  assert o.Inside? ==> G(o.payload,"test_conclusion")==S(Conclusion(i));
  assert o.Inside? ==> G(o.payload,"tester_role")==S("preparer");
  assert o.Inside? ==> G(o.payload,"tester_id")==Maybe(i.u);
  assert o.Inside? ==> G(o.payload,"gate_status")==S("review_required");
  assert o.Inside? ==> G(o.payload,"deficiency")==Deficiency(Failed(i));
  assert o.Inside? ==> G(o.payload,"not_a_severity_judgment")==S(Note);
  assert o.Inside? ==> o.flags==Flags(Conclusion(i));
}
lemma {:isolate_assertions} {:fuel Record,5,6} {:fuel Ids,5,6} {:fuel Existing,5,6} {:fuel Select,5,6} ExampleDuplicateLastResult()
{
  reveal Record(), Ids(), Kind(), Conclusion();
  var e:=Text("",false); var a:=Text("A",false); var b:=Text("B",false); var z:=Text("Z",false); var p:=Text("pass",false); var f:=Text("fail",false); var u:=Text("other",false);
  var i:=Input(O(map[]),e,e,e,e,N(1.0),false,[a,a,b],[Pair(a,p),Pair(z,f),Pair(a,f),Pair(b,u)]);
  assert Kind(p)=="pass" && Kind(f)=="fail" && Kind(u)=="invalid";
  assert Sample(i)==["A","A","B"];
  assert Map(i)==map["A":="fail","B":="invalid","Z":="fail"];
  assert Order(i)==["A","Z","B"];
  assert Failed(i)==["A","A"];
  assert MissingIds(i)==[];
  assert Tested(i)==["A","A","B"];
  assert Passed(i)==[];
  assert Coverage(i) && !Within(i);
  assert Conclusion(i)=="exception_noted";
  assert Rate(|Failed(i)|,|Sample(i)|)==2.0/3.0;
  assert G(Deficiency(Failed(i)),"reason_code")==Null;
  assert Flags(Conclusion(i))[1]=="ICFR_DEFICIENCY_CANDIDATE";
}
lemma {:isolate_assertions} {:fuel Record,5,6} {:fuel Ids,5,6} {:fuel Existing,5,6} {:fuel Select,5,6} ExampleIncomplete()
{
  reveal Record(), Ids(), Kind(), Conclusion();
  var x:=Text("",false); var a:=Text("A",false); var b:=Text("B",false); var p:=Text("PASS",false);
  var i:=Input(O(map[]),x,x,x,x,N(0.9),false,[a,b],[Pair(a,p)]);
  assert Kind(p)=="pass";
  assert Map(i)==map["A":="pass"];
  assert MissingIds(i)==["B"];
  assert Passed(i)==["A"];
  assert Tol(i)==0;
  assert !Coverage(i) && !Within(i);
  assert Conclusion(i)=="incomplete";
  assert Flags(Conclusion(i))[1]=="ICFR_TEST_COVERAGE_INCOMPLETE";
}
lemma {:isolate_assertions} {:fuel Record,5,6} {:fuel Ids,5,6} {:fuel Existing,5,6} {:fuel Select,5,6} ExampleToleranceAtLimit()
{
  reveal Record(), Ids(), Kind(), Conclusion();
  var e:=Text("",false); var a:=Text("A",false); var f:=Text("fail",false);
  var i:=Input(O(map[]),e,e,e,e,N(1.9),false,[a],[Pair(a,f)]);
  assert Map(i)==map["A":="fail"];
  assert Failed(i)==["A"];
  assert Tol(i)==1;
  assert Coverage(i) && Within(i);
  assert Conclusion(i)=="operating_effectively";
  assert Flags(Conclusion(i))[1]=="ICFR_CONTROL_EFFECTIVE";
}

lemma CheckExampleDuplicateLastResult()
{
  ExampleDuplicateLastResult();
}
lemma CheckExampleIncomplete()
{
  ExampleIncomplete();
}
