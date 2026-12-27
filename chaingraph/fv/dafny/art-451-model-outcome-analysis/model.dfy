datatype J = Missing | Null | Bool(b:bool) | NonFinite(infinite:bool) | Num(n:real) | Str(s:string) | Arr(xs:seq<J>) | Obj(fs:map<string,J>)
function SafeNum(x:real):bool { x != x.Floor as real || -9007199254740991.0 <= x <= 9007199254740991.0 }
opaque function Safe(j:J):bool {
  match j
  case Num(n) => SafeNum(n)
  case Arr(xs) => forall i | 0 <= i < |xs| :: Safe(xs[i])
  case Obj(fs) => forall k | k in fs :: Safe(fs[k])
  case _ => true
}
datatype NumberArg = Finite(value:real) | NotFinite
function Zero(n:NumberArg):real { if n.Finite? then n.value else 0.0 }
function Space(c:char):bool {
  var x := c as int;
  9<=x<=13 || x in {32,160,5760,8232,8233,8239,8287,12288,65279} || 8192<=x<=8202
}
function Left(s:string):string decreases |s| { if |s|>0 && Space(s[0]) then Left(s[1..]) else s }
function Right(s:string):string decreases |s| { if |s|>0 && Space(s[|s|-1]) then Right(s[..|s|-1]) else s }
function Trim(s:string):string { Right(Left(s)) }
datatype TextArg = RawText(source:J,converted:string)
function Label(a:TextArg):string {
  match a.source
    case Missing => ""
    case Null => ""
    case Bool(b) => if b then Trim(a.converted) else ""
    case Num(n) => if n==0.0 then "" else Trim(a.converted)
    case NonFinite(infinite) => if infinite then Trim(a.converted) else ""
    case _ => Trim(a.converted)
}
datatype Row = Row(lab:string,pred:real,act:real,bad:bool)
datatype RawRow = RawRow(lab:TextArg,pred:NumberArg,act:NumberArg,bad:bool)
function Normalize(r:RawRow):Row { Row(Label(r.lab),Zero(r.pred),Zero(r.act),r.bad) }
function Rows(rs:seq<RawRow>):seq<Row> { if |rs|==0 then [] else [Normalize(rs[0])]+Rows(rs[1..]) }
datatype Input = Input(raw:J,t:NumberArg,m:NumberArg,rawRows:seq<RawRow>,bad:bool)
datatype Period = Period(period_label:string,predicted:real,actual:real,error:real,abs_pct_error:real,breach:bool)
datatype Breach = Breach(period_label:string,abs_pct_error:real)
function R(x:real):real { ((100.0*x+0.5).Floor as real)/100.0 }
function Abs(x:real):real { if x<0.0 then -x else x }
function Def(x:real,d:real):real { if x==0.0 then d else x }
function E(r:Row):real { R(r.act-r.pred) }
function Pct(r:Row):real { if r.pred!=0.0 then R(Abs(E(r)/r.pred)*100.0) else if r.act==0.0 then 0.0 else 100.0 }
function Per(r:Row,t:real):(p:Period)
{ Period(r.lab,r.pred,r.act,E(r),Pct(r),Pct(r)>t) }
function Periods(rows:seq<Row>,t:real):seq<Period> { if |rows|==0 then [] else (if rows[0].lab!="" then [Per(rows[0],t)] else [])+Periods(rows[1..],t) }
function Hits(ps:seq<Period>):seq<Breach> { if |ps|==0 then [] else (if ps[0].breach then [Breach(ps[0].period_label,ps[0].abs_pct_error)] else [])+Hits(ps[1..]) }
function Sum(ps:seq<Period>):real { if |ps|==0 then 0.0 else ps[0].abs_pct_error+Sum(ps[1..]) }
function Worst(ps:seq<Period>):Period requires |ps|>0 { if |ps|==1 then ps[0] else var w:=Worst(ps[1..]); if ps[0].abs_pct_error>=w.abs_pct_error then ps[0] else w }
function Mean(ps:seq<Period>):real { if |ps|==0 then 0.0 else R(Sum(ps)/(|ps| as real)) }
function Peak(ps:seq<Period>):real { if |ps|==0 then 0.0 else R(Worst(ps).abs_pct_error) }
function Rate(n:nat,h:nat):real { if n==0 then 0.0 else R((h as real)/(n as real)*100.0) }
function Unsafe(x:real):bool { x < -9007199254740991.0 || x > 9007199254740991.0 }
opaque function BadRow(rs:seq<Row>):bool { exists i | 0<=i<|rs| :: rs[i].bad }
opaque function BigRow(rs:seq<Row>):bool { exists i | 0<=i<|rs| :: !SafeNum(rs[i].pred) || !SafeNum(rs[i].act) }
opaque function BigPeriod(ps:seq<Period>):bool { exists i | 0<=i<|ps| :: Unsafe(ps[i].error) || Unsafe(ps[i].abs_pct_error) }
datatype Output = Outside | Throw(message:string) | Ok(error_threshold_pct:real, max_breach_rate_pct:real, periods:seq<Period>, total_periods:nat, breach_periods:seq<Breach>, mean_absolute_percent_error:real, max_absolute_percent_error:real, breach_rate_pct:real, worst_period:J, outcome_status:string, compliance_flags:seq<string>)
method TwinCompute(i: Input) returns (o: Output)
  ensures o.Outside? == (!Safe(i.raw) || (!(i.bad || BadRow(Rows(i.rawRows))) && (!SafeNum(Zero(i.t)) || !SafeNum(Zero(i.m)) || BigRow(Rows(i.rawRows)) || (var ps:=Periods(Rows(i.rawRows),Def(Zero(i.t),10.0)); BigPeriod(ps) || Unsafe(Mean(ps)) || Unsafe(Peak(ps)) || |ps|>9007199254740991))))
  ensures o.Throw? == (Safe(i.raw) && (i.bad || BadRow(Rows(i.rawRows))))
  ensures o.Throw? ==> o.message=="Cannot convert object to primitive value"
  ensures o.Ok? ==> o.error_threshold_pct == (if Zero(i.t)==0.0 then 10.0 else Zero(i.t))
  ensures o.Ok? ==> o.max_breach_rate_pct == (if Zero(i.m)==0.0 then 20.0 else Zero(i.m))
  ensures o.Ok? ==> o.periods == (Periods(Rows(i.rawRows),o.error_threshold_pct))
  ensures o.Ok? ==> o.total_periods == (|o.periods|)
  ensures o.Ok? ==> o.breach_periods == (Hits(o.periods))
  ensures o.Ok? ==> o.mean_absolute_percent_error == (if |o.periods|==0 then 0.0 else R(Sum(o.periods)/(|o.periods| as real)))
  ensures o.Ok? ==> o.max_absolute_percent_error == (if |o.periods|==0 then 0.0 else R(Worst(o.periods).abs_pct_error))
  ensures o.Ok? ==> o.breach_rate_pct == (if o.total_periods==0 then 0.0 else R((|o.breach_periods| as real)/(o.total_periods as real)*100.0))
  ensures o.Ok? ==> o.worst_period == (if |o.periods|==0 then Null else Str(Worst(o.periods).period_label))
  ensures o.Ok? ==> o.outcome_status == (if o.total_periods==0 then "not_performed" else if o.breach_rate_pct>o.max_breach_rate_pct then "fail" else "pass")
  ensures o.Ok? ==> o.compliance_flags == (["OUT_ANALYSIS_CALCULATED"]+(if o.total_periods==0 then ["OUT_EMPTY_OBSERVATIONS"] else [])+(if |o.breach_periods|>0 then ["OUT_THRESHOLD_BREACH"] else [])+(if o.outcome_status=="fail" then ["OUT_STATUS_FAIL"] else []))
{
  o := if !Safe(i.raw) then Outside
  else if i.bad || BadRow(Rows(i.rawRows)) then Throw("Cannot convert object to primitive value")
  else
    var t:=Def(Zero(i.t),10.0);
    var m:=Def(Zero(i.m),20.0);
    var ps:=Periods(Rows(i.rawRows),t);
    var n:=|ps|;
    var hs:=Hits(ps);
    var mean:=Mean(ps);
    var peak:=Peak(ps);
    var rate:=Rate(n,|hs|);
    var w:=if n==0 then Null else Str(Worst(ps).period_label);
    var status:=if n==0 then "not_performed" else if rate>m then "fail" else "pass";
    var f:=["OUT_ANALYSIS_CALCULATED"]+(if n==0 then ["OUT_EMPTY_OBSERVATIONS"] else [])+(if |hs|>0 then ["OUT_THRESHOLD_BREACH"] else [])+(if status=="fail" then ["OUT_STATUS_FAIL"] else []);
    if !SafeNum(Zero(i.t)) || !SafeNum(Zero(i.m)) || BigRow(Rows(i.rawRows)) || BigPeriod(ps) || Unsafe(mean) || Unsafe(peak) || n>9007199254740991 then Outside
    else Ok(t,m,ps,n,hs,mean,peak,rate,w,status,f);
}
method TwinComputeFull(i: Input) returns (o: Output)
{
  o := TwinCompute(i);
}
method AssertSpec(i: Input)
{
  hide *;
  var o := TwinCompute(i);
  assert o.Outside? == (!Safe(i.raw) || (!(i.bad || BadRow(Rows(i.rawRows))) && (!SafeNum(Zero(i.t)) || !SafeNum(Zero(i.m)) || BigRow(Rows(i.rawRows)) || (var ps:=Periods(Rows(i.rawRows),Def(Zero(i.t),10.0)); BigPeriod(ps) || Unsafe(Mean(ps)) || Unsafe(Peak(ps)) || |ps|>9007199254740991))));
  assert o.Throw? == (Safe(i.raw) && (i.bad || BadRow(Rows(i.rawRows))));
  assert o.Throw? ==> o.message=="Cannot convert object to primitive value";
  assert o.Ok? ==> o.error_threshold_pct == (if Zero(i.t)==0.0 then 10.0 else Zero(i.t));
  assert o.Ok? ==> o.max_breach_rate_pct == (if Zero(i.m)==0.0 then 20.0 else Zero(i.m));
  assert o.Ok? ==> o.periods == (Periods(Rows(i.rawRows),o.error_threshold_pct));
  assert o.Ok? ==> o.total_periods == (|o.periods|);
  assert o.Ok? ==> o.breach_periods == (Hits(o.periods));
  assert o.Ok? ==> o.mean_absolute_percent_error == (if |o.periods|==0 then 0.0 else R(Sum(o.periods)/(|o.periods| as real)));
  assert o.Ok? ==> o.max_absolute_percent_error == (if |o.periods|==0 then 0.0 else R(Worst(o.periods).abs_pct_error));
  assert o.Ok? ==> o.breach_rate_pct == (if o.total_periods==0 then 0.0 else R((|o.breach_periods| as real)/(o.total_periods as real)*100.0));
  assert o.Ok? ==> o.worst_period == (if |o.periods|==0 then Null else Str(Worst(o.periods).period_label));
  assert o.Ok? ==> o.outcome_status == (if o.total_periods==0 then "not_performed" else if o.breach_rate_pct>o.max_breach_rate_pct then "fail" else "pass");
  assert o.Ok? ==> o.compliance_flags == (["OUT_ANALYSIS_CALCULATED"]+(if o.total_periods==0 then ["OUT_EMPTY_OBSERVATIONS"] else [])+(if |o.breach_periods|>0 then ["OUT_THRESHOLD_BREACH"] else [])+(if o.outcome_status=="fail" then ["OUT_STATUS_FAIL"] else []));
}

lemma {:fuel Left, 5, 6} {:fuel Right, 5, 6} ExampleEmptyAndTrimmedLabels()
{
  var a := RawRow(RawText(Bool(false),"false"),NotFinite,Finite(5.0),false);
  var b := RawRow(RawText(Str("  Q1 "),"  Q1 "),NotFinite,Finite(5.0),false);
  assert Normalize(a) == Row("",0.0,5.0,false);
  assert Periods([Normalize(a)],10.0) == [];
  assert Per(Normalize(b),10.0) == Period("Q1",0.0,5.0,5.0,100.0,true);
}

lemma ExampleTwentyPercentMiss()
  ensures E(Row("Q1",10.0,12.0,false)) == 2.0
  ensures Pct(Row("Q1",10.0,12.0,false)) == 20.0
{
  assert R(2.0) == 2.0;
  assert Abs(2.0/10.0)*100.0 == 20.0;
  assert R(20.0) == 20.0;
}

lemma ExampleZeroPrediction()
  ensures Pct(Row("Q1",0.0,5.0,false)) == 100.0
  ensures Pct(Row("Q1",0.0,0.0,false)) == 0.0
  ensures Rate(4,1) == 25.0
{
  assert R(25.0) == 25.0;
}
