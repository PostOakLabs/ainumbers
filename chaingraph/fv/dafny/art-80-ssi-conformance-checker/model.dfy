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
datatype Row = Row(raw:J,ageValue:J,bicText:string,ageBad:bool,bicBad:bool)
datatype Input = Input(raw:J, rows:seq<Row>,threshold:J,thresholdBad:bool)
function Nullish(j:J):bool { j.Null? || j.Missing? }
function OrElse(j:J,b:J):J { if Nullish(j) then b else j }
function Age(r:Row):J { if Nullish(G(r.raw,"last_verified_age_days")) then N(0.0) else r.ageValue }
function Gate(i:Input):J { if G(i.raw,"staleness_threshold_days").Missing? then N(90.0) else i.threshold }
function Greater(a:J,b:J):bool {
 (a.N? && (if b.N? then a.n>b.n else b.NF? && b.tag<0)) || (a.NF? && a.tag>0 && (b.N? || (b.NF? && b.tag<0)))
}
function Upper(a:char):bool { 'A'<=a<='Z' }
function AlphaNum(a:char):bool { Upper(a) || '0'<=a<='9' }
function Bic(s:string):bool { (|s|==8 || |s|==11) && (forall k | 0<=k<6 :: Upper(s[k])) && (forall k | 6<=k<|s| :: AlphaNum(s[k])) }
function NeedBic(r:Row):bool { var b:=G(r.raw,"bic_valid"); b!=B(false) && b!=B(true) && b!=S("true") && OrElse(G(r.raw,"bic"),S(""))!=S("") }
function Format(r:Row):bool { G(r.raw,"bic_valid")==B(false) || (NeedBic(r) && !Bic(r.bicText)) }
function Incomplete(r:Row):bool { G(r.raw,"account_fields_complete") in {B(false),S("false")} }
function NonGolden(r:Row):bool { G(r.raw,"source")!=S("golden") }
function Stale(r:Row,i:Input):bool { Greater(Age(r),Gate(i)) }
function Error(i:Input, rows:seq<Row>):string decreases |rows| {
 if |rows|==0 then (if i.thresholdBad then "Cannot convert object to primitive value" else "")
 else var r:=rows[0]; if r.raw.Null? then "Cannot read properties of null (reading 'last_verified_age_days')"
 else if r.raw.Missing? then "Cannot read properties of undefined (reading 'last_verified_age_days')"
 else if r.ageBad || (NeedBic(r) && r.bicBad) || i.thresholdBad then "Cannot convert object to primitive value"
 else Error(i,rows[1..])
}
function Problem(i:Input):string {
 if i.raw.Missing? then "Cannot read properties of undefined (reading 'ssi_records')" else if i.raw.Null? then "Cannot read properties of null (reading 'ssi_records')"
 else var r:=G(i.raw,"ssi_records"); if !r.Missing? && !r.A? && !r.S? then "ssi_records is not iterable" else Error(i,i.rows)
}
const Codes:=["SSI_STALE","SSI_INCOMPLETE","BIC_FORMAT_INVALID","NON_GOLDEN_SOURCE"]
const Rem:=["Update SSI with golden-source provider. Target ≤90-day verification cadence for T+1.","Complete all required settlement instruction fields (BIC, account number, place of settlement).","Correct BIC format (ISO 9362: 4-char institution + 2-char country + 2-char location [+ 3-char branch]).","Migrate to golden-source SSI provider (S&P Global SSI Automate, DTCC / Omgeo)."]
const Imp:=["HIGH","CRITICAL","HIGH","MEDIUM"]
function Issue(k:nat):J requires k<4 { O(map["issue":=S(Codes[k]),"remediation":=S(Rem[k]),"impact":=S(Imp[k])]) }
function IsIssue(r:Row,i:Input,k:nat):bool { if k==0 then Stale(r,i) else if k==1 then Incomplete(r) else if k==2 then Format(r) else NonGolden(r) }
function Issues(r:Row,i:Input,k:nat):seq<J> decreases 4-k { if k>=4 then [] else (if IsIssue(r,i,k) then [Issue(k)] else [])+Issues(r,i,k+1) }
function Flagged(r:Row,i:Input,rsi:seq<J>):J {
 O(map["market":=OrElse(G(r.raw,"market"),S("")),"instrument_class":=OrElse(G(r.raw,"instrument_class"),S("")),"place_of_settlement":=OrElse(G(r.raw,"place_of_settlement"),S("")),"issues":=A(rsi),"last_verified_age_days":=Age(r),"source":=OrElse(G(r.raw,"source"),S("unknown"))])
}
opaque function Rows(i:Input,r:seq<Row>):seq<J> decreases |r| ensures |Rows(i,r)|<=|r| {
 if |r|==0 then [] else var t:=Issues(r[0],i,0); (if |t|==0 then [] else [Flagged(r[0],i,t)])+Rows(i,r[1..])
}
opaque function Count(i:Input,r:seq<Row>,k:nat):nat decreases |r| ensures Count(i,r,k)<=|r| {
 if |r|==0 then 0 else (if IsIssue(r[0],i,k) then 1 else 0)+Count(i,r[1..],k)
}
function Flags(i:Input,k:nat):seq<string> decreases 4-k { if k>=4 then [] else (if Count(i,i.rows,k)>0 then [Codes[k]] else [])+Flags(i,k+1) }
function Pct(a:int,n:nat,z:real):real { if n==0 then z else Round(a as real/n as real*100.0,10.0) }
function UTF(s:string):nat { if |s|==0 then 0 else (if s[0] as int>65535 then 2 else 1)+UTF(s[1..]) }
function Total(i:Input):nat { var r:=G(i.raw,"ssi_records"); if r.A? then |r.xs| else if r.S? then UTF(r.s) else 0 }
opaque function Large(i:Input):bool { !Safe(i.raw) || (Gate(i).N? && !IntegerSafe(Gate(i).n)) || (exists k | 0<=k<|i.rows| :: Age(i.rows[k]).N? && !IntegerSafe(Age(i.rows[k]).n)) }
const Ref:=O(map["ssi_fail_rate":=S("~30% of settlement fails trace to incorrect/stale SSIs (EquiLend / FinOps — verify current data)"),"golden_providers":=S("S&P Global SSI Automate (live Mar 2026), DTCC / Omgeo"),"bic_standard":=S("ISO 9362:2022")])
const Note:="DECISION-SUPPORT DRAFT — SSI lint results are based on the provided field data. Completeness and staleness checks are configurable. For production use, validate directly against your golden-source SSI provider. ~30% of settlement fails are SSI-related (EquiLend / FinOps — verify); highest-leverage T+1 prep action."
datatype Result = Outside | Throw(message:string) | Inside(payload:J,flags:seq<string>)
method TwinCompute(i: Input) returns (o: Result)
  ensures o.Outside? == Large(i)
  ensures o.Throw? == (!Large(i) && Problem(i)!="")
  ensures o.Throw? ==> o.message==Problem(i)
  ensures o.Inside? ==> G(o.payload,"match_rate")==N(Pct(Total(i)-|Rows(i,i.rows)|,Total(i),100.0))
  ensures o.Inside? ==> G(o.payload,"total_records")==N(Total(i) as real)
  ensures o.Inside? ==> G(o.payload,"clean_records")==N((Total(i)-|Rows(i,i.rows)|) as real)
  ensures o.Inside? ==> G(o.payload,"records_flagged")==A(Rows(i,i.rows))
  ensures o.Inside? ==> G(o.payload,"staleness_breaches")==N(Count(i,i.rows,0) as real)
  ensures o.Inside? ==> G(o.payload,"incomplete_records")==N(Count(i,i.rows,1) as real)
  ensures o.Inside? ==> G(o.payload,"format_errors")==N(Count(i,i.rows,2) as real)
  ensures o.Inside? ==> G(o.payload,"non_golden_source_count")==N(Count(i,i.rows,3) as real)
  ensures o.Inside? ==> G(o.payload,"golden_source_coverage_pct")==N(Pct(|i.rows|-Count(i,i.rows,3),Total(i),0.0))
  ensures o.Inside? ==> G(o.payload,"staleness_threshold_days")==Gate(i)
  ensures o.Inside? ==> G(o.payload,"reference")==Ref
  ensures o.Inside? ==> G(o.payload,"note")==S(Note)
  ensures o.Inside? ==> o.flags==Flags(i,0)
{

  o := if Large(i) then Outside else if Problem(i)!="" then Throw(Problem(i)) else (var rows:=Rows(i,i.rows); var total:=Total(i); Inside(O(map["match_rate":=N(Pct(total-|rows|,total,100.0)),"total_records":=N(total as real),"clean_records":=N((total-|rows|) as real),"records_flagged":=A(rows),"staleness_breaches":=N(Count(i,i.rows,0) as real),"incomplete_records":=N(Count(i,i.rows,1) as real),"format_errors":=N(Count(i,i.rows,2) as real),"non_golden_source_count":=N(Count(i,i.rows,3) as real),"golden_source_coverage_pct":=N(Pct(|i.rows|-Count(i,i.rows,3),Total(i),0.0)),"staleness_threshold_days":=Gate(i),"reference":=Ref,"note":=S(Note)]),Flags(i,0)));
}
method TwinComputeFull(i: Input) returns (o: Result)
{
  o := TwinCompute(i);
}
method AssertSpec(i: Input)
{
  var o := TwinCompute(i);
  assert o.Outside? == Large(i);
  assert o.Throw? == (!Large(i) && Problem(i)!="");
  assert o.Throw? ==> o.message==Problem(i);
  assert o.Inside? ==> G(o.payload,"match_rate")==N(Pct(Total(i)-|Rows(i,i.rows)|,Total(i),100.0));
  assert o.Inside? ==> G(o.payload,"total_records")==N(Total(i) as real);
  assert o.Inside? ==> G(o.payload,"clean_records")==N((Total(i)-|Rows(i,i.rows)|) as real);
  assert o.Inside? ==> G(o.payload,"records_flagged")==A(Rows(i,i.rows));
  assert o.Inside? ==> G(o.payload,"staleness_breaches")==N(Count(i,i.rows,0) as real);
  assert o.Inside? ==> G(o.payload,"incomplete_records")==N(Count(i,i.rows,1) as real);
  assert o.Inside? ==> G(o.payload,"format_errors")==N(Count(i,i.rows,2) as real);
  assert o.Inside? ==> G(o.payload,"non_golden_source_count")==N(Count(i,i.rows,3) as real);
  assert o.Inside? ==> G(o.payload,"golden_source_coverage_pct")==N(Pct(|i.rows|-Count(i,i.rows,3),Total(i),0.0));
  assert o.Inside? ==> G(o.payload,"staleness_threshold_days")==Gate(i);
  assert o.Inside? ==> G(o.payload,"reference")==Ref;
  assert o.Inside? ==> G(o.payload,"note")==S(Note);
  assert o.Inside? ==> o.flags==Flags(i,0);
}
lemma ExampleDefaultInput()
{
  var i:=Input(O(map[]),[],Missing,false);
  reveal Count(), Rows();
  assert Gate(i)==N(90.0) && Total(i)==0 && Rows(i,i.rows)==[];
  assert Pct(0,0,100.0)==100.0 && Pct(0,0,0.0)==0.0;
}
lemma ExampleOneFlaggedRecord()
{
  var r:=Row(O(map["source":=S("manual"),"account_fields_complete":=S("false"),"bic":=S("bad"),"last_verified_age_days":=N(91.0)]),N(91.0),"bad",false,false);
  var i:=Input(O(map[]),[r],Missing,false);
  assert !Bic("bad") && Format(r) && Incomplete(r) && NonGolden(r) && Stale(r,i);
  assert !Greater(N(90.0),Gate(i));
  assert Pct(23,80,100.0)==28.8;
}
