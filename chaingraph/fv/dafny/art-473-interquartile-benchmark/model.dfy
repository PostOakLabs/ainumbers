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
datatype Input = Input(raw:J, comparables:seq<J>, trial:J, rev:J,cost:J,op:J,gross:J,expenses:J,bad:bool)
function Insert(x:real,s:seq<real>):seq<real> { if |s|==0 || x<=s[0] then [x]+s else [s[0]]+Insert(x,s[1..]) }
function Sorted(s:seq<J>):seq<real> { if |s|==0 then [] else if s[0].N? then Insert(s[0].n,Sorted(s[1..])) else Sorted(s[1..]) }
function Q(s:seq<real>,k:nat):J requires k==1 || k==3 {
  var n:=|s|; var u:=k*(n+1); var lo:=u/4; var hi:=(u+3)/4;
  if n==0 then Null else if lo<1 then N(s[0]) else if hi>n then N(s[n-1])
  else N(s[lo-1]+((u%4) as real/4.0)*(s[hi-1]-s[lo-1]))
}
function Median(s:seq<real>):J { var n:=|s|; if n==0 then Null else if n%2==1 then N(s[n/2]) else N((s[n/2-1]+s[n/2])/2.0) }
function Range(s:seq<real>):J { var a:=Q(s,1);var b:=Q(s,3); if a.N? && b.N? then N(b.n-a.n) else Null }
function Verdict(x:J,l:J,h:J):string { if !x.N? || !l.N? || !h.N? then "insufficient_data" else if l.n<=x.n<=h.n then "within_range" else if x.n<l.n then "below_range" else "above_range" }
function Ratio(a:J,b:J):J { if a.N? && b.N? && b.n!=0.0 then N(a.n/b.n) else Null }
function Fin(x:J):J { if x.N? then x else Null }
function IsBig(x:J):bool { x.N? && !BelowBound(x.n) }
function SeqBig(s:seq<J>):bool { if |s|==0 then false else IsBig(s[0]) || SeqBig(s[1..]) }
function Texts(s:seq<string>):J { A(seq(|s|, k requires 0<=k<|s| => S(s[k]))) }
function MissingInputs(n:nat,x:J):J {
 Texts((if n==0 then ["comparable_ratios: no comparables declared -- range cannot be computed"] else [])+(if !x.N? then ["tested_party_ratio: not declared -- no range verdict computed"] else []))
}
function Suite(i:Input):J { O(map["tnmm_net_cost_plus_margin":=Ratio(i.op,i.cost),"tnmm_operating_margin":=Ratio(i.op,i.rev),"berry_ratio":=Ratio(i.gross,i.expenses)]) }
function NumList(s:seq<real>):J { A(seq(|s|, k requires 0<=k<|s| => N(s[k]))) }
function Large(i:Input):bool {
  var s:=Sorted(i.comparables); !Safe(i.raw) || (!i.bad && (SeqBig(i.comparables+[i.trial,i.rev,i.cost,i.op,i.gross,i.expenses]) || SeqBig([Q(s,1),Q(s,3),Median(s),Range(s),Ratio(i.op,i.cost),Ratio(i.op,i.rev),Ratio(i.gross,i.expenses)])))
}
const Notice:="Arithmetic only. Comparable-set selection, functional/DEMPE analysis, and PLI choice are caller judgment and are never performed or validated by this kernel."
datatype Result = Outside | Throw(message:string) | Inside(payload:J,flags:seq<string>)
method TwinCompute(i: Input) returns (o: Result)
  ensures o.Outside? == Large(i)
  ensures o.Throw? == (!Large(i) && i.bad)
  ensures o.Throw? ==> o.message == "Cannot convert object to primitive value"
  ensures o.Inside? ==> G(o.payload,"comparable_count")==N(|Sorted(i.comparables)| as real)
  ensures o.Inside? ==> G(o.payload,"sorted_comparable_ratios")==NumList(Sorted(i.comparables))
  ensures o.Inside? ==> G(o.payload,"q1")==Q(Sorted(i.comparables),1)
  ensures o.Inside? ==> G(o.payload,"median")==Median(Sorted(i.comparables))
  ensures o.Inside? ==> G(o.payload,"q3")==Q(Sorted(i.comparables),3)
  ensures o.Inside? ==> G(o.payload,"iqr")==Range(Sorted(i.comparables))
  ensures o.Inside? ==> G(o.payload,"tested_party_ratio")==Fin(i.trial)
  ensures o.Inside? ==> G(o.payload,"range_verdict")==S(Verdict(i.trial,Q(Sorted(i.comparables),1),Q(Sorted(i.comparables),3)))
  ensures o.Inside? ==> G(o.payload,"ratio_suite")==Suite(i)
  ensures o.Inside? ==> G(o.payload,"missing_inputs")==MissingInputs(|Sorted(i.comparables)|,i.trial)
  ensures o.Inside? ==> G(o.payload,"not_a_comparable_selector")==S(Notice)
  ensures o.Inside? ==> o.flags==["CBCR_TP_BENCHMARK_COMPUTED", if |Sorted(i.comparables)|>0 then "CBCR_TP_BENCHMARK_HAS_COMPARABLES" else "CBCR_TP_BENCHMARK_NO_COMPARABLES"]
{
  var s := Sorted(i.comparables);
  o := if Large(i) then Outside else if i.bad then Throw("Cannot convert object to primitive value") else Inside(O(map["comparable_count":=N(|s| as real),"sorted_comparable_ratios":=NumList(s),"q1":=Q(s,1),"median":=Median(s),"q3":=Q(s,3),"iqr":=Range(s),"tested_party_ratio":=Fin(i.trial),"range_verdict":=S(Verdict(i.trial,Q(s,1),Q(s,3))),"ratio_suite":=Suite(i),"missing_inputs":=MissingInputs(|s|,i.trial),"not_a_comparable_selector":=S(Notice)]),["CBCR_TP_BENCHMARK_COMPUTED", if |s|>0 then "CBCR_TP_BENCHMARK_HAS_COMPARABLES" else "CBCR_TP_BENCHMARK_NO_COMPARABLES"]);
}
method TwinComputeFull(i: Input) returns (o: Result)
{
  o := TwinCompute(i);
}
method AssertSpec(i: Input)
{
  var o := TwinCompute(i);
  assert o.Outside? == Large(i);
  assert o.Throw? == (!Large(i) && i.bad);
  assert o.Throw? ==> o.message == "Cannot convert object to primitive value";
  assert o.Inside? ==> G(o.payload,"comparable_count")==N(|Sorted(i.comparables)| as real);
  assert o.Inside? ==> G(o.payload,"sorted_comparable_ratios")==NumList(Sorted(i.comparables));
  assert o.Inside? ==> G(o.payload,"q1")==Q(Sorted(i.comparables),1);
  assert o.Inside? ==> G(o.payload,"median")==Median(Sorted(i.comparables));
  assert o.Inside? ==> G(o.payload,"q3")==Q(Sorted(i.comparables),3);
  assert o.Inside? ==> G(o.payload,"iqr")==Range(Sorted(i.comparables));
  assert o.Inside? ==> G(o.payload,"tested_party_ratio")==Fin(i.trial);
  assert o.Inside? ==> G(o.payload,"range_verdict")==S(Verdict(i.trial,Q(Sorted(i.comparables),1),Q(Sorted(i.comparables),3)));
  assert o.Inside? ==> G(o.payload,"ratio_suite")==Suite(i);
  assert o.Inside? ==> G(o.payload,"missing_inputs")==MissingInputs(|Sorted(i.comparables)|,i.trial);
  assert o.Inside? ==> G(o.payload,"not_a_comparable_selector")==S(Notice);
  assert o.Inside? ==> o.flags==["CBCR_TP_BENCHMARK_COMPUTED", if |Sorted(i.comparables)|>0 then "CBCR_TP_BENCHMARK_HAS_COMPARABLES" else "CBCR_TP_BENCHMARK_NO_COMPARABLES"];
}

// Published seven-comparables input, sorted with the interpolating quartile convention.
lemma {:fuel Sorted, 10, 11} {:fuel Insert, 10, 11} ExampleSevenComparables()
{
  var s:=Sorted([N(0.02),N(0.03),N(0.035),N(0.04),N(0.045),N(0.05),N(0.06)]);
  assert s==[0.02,0.03,0.035,0.04,0.045,0.05,0.06];
  assert Q(s,1)==N(0.03) && Q(s,3)==N(0.05) && Median(s)==N(0.04);
  assert Range(s)==N(0.02) && Verdict(N(0.038),Q(s,1),Q(s,3))=="within_range";
  assert Ratio(N(100.0),N(900.0))==N(1.0/9.0) && Ratio(N(400.0),N(250.0))==N(1.6);
}
lemma {:fuel Sorted, 6, 7} {:fuel Insert, 6, 7} ExampleAboveRange()
{
  var s:=Sorted([N(0.01),N(0.015),N(0.02)]);
  assert s==[0.01,0.015,0.02];
  assert Q(s,1)==N(0.01) && Q(s,3)==N(0.02) && Median(s)==N(0.015);
  assert Verdict(N(0.09),Q(s,1),Q(s,3))=="above_range";
  assert Verdict(N(0.009),Q(s,1),Q(s,3))=="below_range";
  assert Ratio(N(1.0),N(0.0))==Null;
}
lemma ExampleTwoPointMedian()
{
  assert Median([0.1,0.2])==N(0.15);
}
