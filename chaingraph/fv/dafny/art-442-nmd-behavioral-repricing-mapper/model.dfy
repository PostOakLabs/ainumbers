datatype J = Missing | Null | Bool(b:bool) | NonFinite(infinite:bool) | Num(n:real) | Str(s:string) | Arr(xs:seq<J>) | Obj(fs:map<string,J>)
function SafeNum(x:real):bool { x != x.Floor as real || -9007199254740991.0 <= x <= 9007199254740991.0 }
opaque function Safe(j:J):bool {
  match j
  case Num(n) => SafeNum(n)
  case Arr(xs) => forall i | 0 <= i < |xs| :: Safe(xs[i])
  case Obj(fs) => forall k | k in fs :: Safe(fs[k])
  case _ => true
}
datatype Six = Six(v0:real,v1:real,v2:real,v3:real,v4:real,v5:real)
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
datatype Row = Row(lab:string,b:real,beta:real,a:Six,bad:bool)
datatype Result = Result(name:string,balance:real,beta:real,allocation_sum:real,sums_to_one:bool,rate_sensitive_balance:real,bucket_gaps:Six)
datatype Acc = Acc(gap:Six,b:real,r:real)
datatype RawSix = RawSix(v0:NumberArg,v1:NumberArg,v2:NumberArg,v3:NumberArg,v4:NumberArg,v5:NumberArg)
datatype RawRow = RawRow(lab:TextArg,b:NumberArg,beta:NumberArg,a:RawSix,bad:bool)
function Normalize(r:RawRow):Row { Row(Label(r.lab),Zero(r.b),Zero(r.beta),Six(Zero(r.a.v0),Zero(r.a.v1),Zero(r.a.v2),Zero(r.a.v3),Zero(r.a.v4),Zero(r.a.v5)),r.bad) }
function Rows(rs:seq<RawRow>):seq<Row> { if |rs|==0 then [] else [Normalize(rs[0])]+Rows(rs[1..]) }
datatype Input = Input(raw:J,rawRows:seq<RawRow>)
opaque function Round(x:real):real { ((x*100.0+0.5).Floor as real)/100.0 }
opaque function Max0(x:real):real { if x<0.0 then 0.0 else x }
opaque function Clamp(x:real):real { if x<0.0 then 0.0 else if x>1.0 then 1.0 else x }
opaque function Sum(a:Six):real { a.v0+a.v1+a.v2+a.v3+a.v4+a.v5 }
function Clamps(a:Six):Six { Six(Clamp(a.v0),Clamp(a.v1),Clamp(a.v2),Clamp(a.v3),Clamp(a.v4),Clamp(a.v5)) }
function Add(a:Six,b:Six):Six { Six(Round(a.v0+b.v0),Round(a.v1+b.v1),Round(a.v2+b.v2),Round(a.v3+b.v3),Round(a.v4+b.v4),Round(a.v5+b.v5)) }
opaque function Sens(r:Row):real { Max0(r.b)*Clamp(r.beta) }
opaque function Gap(x:real,y:real):real { -Round(x*y) }
function Per(r:Row):(o:Result)
{
  var z:=Sum(Clamps(r.a));
  Result(if r.lab=="" then "unnamed_segment" else r.lab,Round(Max0(r.b)),Clamp(r.beta),Round(z),0.999<=z<=1.001,Round(Sens(r)),Six(Gap(Sens(r),Clamp(r.a.v0)),Gap(Sens(r),Clamp(r.a.v1)),Gap(Sens(r),Clamp(r.a.v2)),Gap(Sens(r),Clamp(r.a.v3)),Gap(Sens(r),Clamp(r.a.v4)),Gap(Sens(r),Clamp(r.a.v5))))
}
opaque function Results(rs:seq<Row>):seq<Result> { if |rs|==0 then [] else [Per(rs[0])]+Results(rs[1..]) }
opaque function Fold(rs:seq<Row>,a:Acc):Acc {
  if |rs|==0 then a else var r:=rs[0]; var p:=Per(r); Fold(rs[1..],Acc(Add(a.gap,p.bucket_gaps),Round(a.b+Max0(r.b)),Round(a.r+p.rate_sensitive_balance)))
}
opaque function Unsafe(x:real):bool { x < -9007199254740991.0 || x > 9007199254740991.0 }
opaque function Bad(rs:seq<Row>):bool { exists i | 0<=i<|rs| :: rs[i].bad }
opaque function Big(rs:seq<Row>):bool { exists i | 0<=i<|rs| :: !SafeNum(rs[i].b) || !SafeNum(rs[i].beta) || !SafeNum(rs[i].a.v0) || !SafeNum(rs[i].a.v1) || !SafeNum(rs[i].a.v2) || !SafeNum(rs[i].a.v3) || !SafeNum(rs[i].a.v4) || !SafeNum(rs[i].a.v5) }
opaque function BucketBig(a:Six):bool { Unsafe(a.v0) || Unsafe(a.v1) || Unsafe(a.v2) || Unsafe(a.v3) || Unsafe(a.v4) || Unsafe(a.v5) }
opaque function SegBig(rs:seq<Result>):bool { exists i | 0<=i<|rs| :: Unsafe(rs[i].balance) || Unsafe(rs[i].rate_sensitive_balance) || BucketBig(rs[i].bucket_gaps) }
opaque function Mis(rs:seq<Result>):bool { exists i | 0<=i<|rs| :: !rs[i].sums_to_one }
datatype Output = Outside | Throw(message:string) | Ok(net_repricing_gap:Six, segment_results:seq<Result>, total_balance:real, total_rate_sensitive_balance:real, weighted_avg_beta:real, total_net_repricing_gap:real, buckets_used:seq<string>, convention:string, compliance_flags:seq<string>)
method TwinCompute(i: Input) returns (o: Output)
  ensures o.Outside? == (!Safe(i.raw) || (!Bad(Rows(i.rawRows)) && (Big(Rows(i.rawRows)) || SegBig(Results(Rows(i.rawRows))) || (var a:=Fold(Rows(i.rawRows),Acc(Six(0.0,0.0,0.0,0.0,0.0,0.0),0.0,0.0)); Unsafe(a.b) || Unsafe(a.r) || BucketBig(a.gap) || Unsafe(Round(Sum(a.gap)))))))
  ensures o.Throw? == (Safe(i.raw) && Bad(Rows(i.rawRows)))
  ensures o.Throw? ==> o.message=="Cannot convert object to primitive value"
  ensures o.Ok? ==> o.segment_results == (Results(Rows(i.rawRows)))
  ensures o.Ok? ==> o.total_balance == (Fold(Rows(i.rawRows),Acc(Six(0.0,0.0,0.0,0.0,0.0,0.0),0.0,0.0)).b)
  ensures o.Ok? ==> o.total_rate_sensitive_balance == (Fold(Rows(i.rawRows),Acc(Six(0.0,0.0,0.0,0.0,0.0,0.0),0.0,0.0)).r)
  ensures o.Ok? ==> o.weighted_avg_beta == (if o.total_balance>0.0 then Round(o.total_rate_sensitive_balance/o.total_balance) else 0.0)
  ensures o.Ok? ==> o.total_net_repricing_gap == (Round(Sum(o.net_repricing_gap)))
  ensures o.Ok? ==> o.buckets_used == (["on_1m","m1_y1","y1_y3","y3_y5","y5_y10","y10_plus"])
  ensures o.Ok? ==> o.convention == ("OCC 2010-1 NMD core/volatile behavioral repricing mapper (caller-declared allocation)")
  ensures o.Ok? ==> o.compliance_flags == (["NMD_REPRICING_MAPPED"]+(if Mis(o.segment_results) then ["NMD_ALLOCATION_SCHEDULE_INVALID"] else [])+(if |Rows(i.rawRows)|==0 then ["NMD_NO_SEGMENTS_DECLARED"] else []))
  ensures o.Ok? ==> o.net_repricing_gap.v0==Fold(Rows(i.rawRows),Acc(Six(0.0,0.0,0.0,0.0,0.0,0.0),0.0,0.0)).gap.v0
  ensures o.Ok? ==> o.net_repricing_gap.v1==Fold(Rows(i.rawRows),Acc(Six(0.0,0.0,0.0,0.0,0.0,0.0),0.0,0.0)).gap.v1
  ensures o.Ok? ==> o.net_repricing_gap.v2==Fold(Rows(i.rawRows),Acc(Six(0.0,0.0,0.0,0.0,0.0,0.0),0.0,0.0)).gap.v2
  ensures o.Ok? ==> o.net_repricing_gap.v3==Fold(Rows(i.rawRows),Acc(Six(0.0,0.0,0.0,0.0,0.0,0.0),0.0,0.0)).gap.v3
  ensures o.Ok? ==> o.net_repricing_gap.v4==Fold(Rows(i.rawRows),Acc(Six(0.0,0.0,0.0,0.0,0.0,0.0),0.0,0.0)).gap.v4
  ensures o.Ok? ==> o.net_repricing_gap.v5==Fold(Rows(i.rawRows),Acc(Six(0.0,0.0,0.0,0.0,0.0,0.0),0.0,0.0)).gap.v5
{
  o := if !Safe(i.raw) then Outside
  else if Bad(Rows(i.rawRows)) then Throw("Cannot convert object to primitive value")
  else
    var a:=Fold(Rows(i.rawRows),Acc(Six(0.0,0.0,0.0,0.0,0.0,0.0),0.0,0.0));
    var rs:=Results(Rows(i.rawRows));
    var w:=if a.b>0.0 then Round(a.r/a.b) else 0.0;
    var tg:=Round(Sum(a.gap));
    var f:=["NMD_REPRICING_MAPPED"]+(if Mis(rs) then ["NMD_ALLOCATION_SCHEDULE_INVALID"] else [])+(if |Rows(i.rawRows)|==0 then ["NMD_NO_SEGMENTS_DECLARED"] else []);
    if Big(Rows(i.rawRows)) || SegBig(rs) || Unsafe(a.b) || Unsafe(a.r) || BucketBig(a.gap) || Unsafe(Round(Sum(a.gap))) then Outside
    else Ok(a.gap,rs,a.b,a.r,w,tg,["on_1m","m1_y1","y1_y3","y3_y5","y5_y10","y10_plus"],"OCC 2010-1 NMD core/volatile behavioral repricing mapper (caller-declared allocation)",f);
}
method TwinComputeFull(i: Input) returns (o: Output)
{
  o := TwinCompute(i);
}
method AssertSpec(i: Input)
{
  hide *;
  var o := TwinCompute(i);
  assert o.Outside? == (!Safe(i.raw) || (!Bad(Rows(i.rawRows)) && (Big(Rows(i.rawRows)) || SegBig(Results(Rows(i.rawRows))) || (var a:=Fold(Rows(i.rawRows),Acc(Six(0.0,0.0,0.0,0.0,0.0,0.0),0.0,0.0)); Unsafe(a.b) || Unsafe(a.r) || BucketBig(a.gap) || Unsafe(Round(Sum(a.gap)))))));
  assert o.Throw? == (Safe(i.raw) && Bad(Rows(i.rawRows)));
  assert o.Throw? ==> o.message=="Cannot convert object to primitive value";
  assert o.Ok? ==> o.segment_results == (Results(Rows(i.rawRows)));
  assert o.Ok? ==> o.total_balance == (Fold(Rows(i.rawRows),Acc(Six(0.0,0.0,0.0,0.0,0.0,0.0),0.0,0.0)).b);
  assert o.Ok? ==> o.total_rate_sensitive_balance == (Fold(Rows(i.rawRows),Acc(Six(0.0,0.0,0.0,0.0,0.0,0.0),0.0,0.0)).r);
  assert o.Ok? ==> o.weighted_avg_beta == (if o.total_balance>0.0 then Round(o.total_rate_sensitive_balance/o.total_balance) else 0.0);
  assert o.Ok? ==> o.total_net_repricing_gap == (Round(Sum(o.net_repricing_gap)));
  assert o.Ok? ==> o.buckets_used == (["on_1m","m1_y1","y1_y3","y3_y5","y5_y10","y10_plus"]);
  assert o.Ok? ==> o.convention == ("OCC 2010-1 NMD core/volatile behavioral repricing mapper (caller-declared allocation)");
  assert o.Ok? ==> o.compliance_flags == (["NMD_REPRICING_MAPPED"]+(if Mis(o.segment_results) then ["NMD_ALLOCATION_SCHEDULE_INVALID"] else [])+(if |Rows(i.rawRows)|==0 then ["NMD_NO_SEGMENTS_DECLARED"] else []));
  assert o.Ok? ==> o.net_repricing_gap.v0==Fold(Rows(i.rawRows),Acc(Six(0.0,0.0,0.0,0.0,0.0,0.0),0.0,0.0)).gap.v0;
  assert o.Ok? ==> o.net_repricing_gap.v1==Fold(Rows(i.rawRows),Acc(Six(0.0,0.0,0.0,0.0,0.0,0.0),0.0,0.0)).gap.v1;
  assert o.Ok? ==> o.net_repricing_gap.v2==Fold(Rows(i.rawRows),Acc(Six(0.0,0.0,0.0,0.0,0.0,0.0),0.0,0.0)).gap.v2;
  assert o.Ok? ==> o.net_repricing_gap.v3==Fold(Rows(i.rawRows),Acc(Six(0.0,0.0,0.0,0.0,0.0,0.0),0.0,0.0)).gap.v3;
  assert o.Ok? ==> o.net_repricing_gap.v4==Fold(Rows(i.rawRows),Acc(Six(0.0,0.0,0.0,0.0,0.0,0.0),0.0,0.0)).gap.v4;
  assert o.Ok? ==> o.net_repricing_gap.v5==Fold(Rows(i.rawRows),Acc(Six(0.0,0.0,0.0,0.0,0.0,0.0),0.0,0.0)).gap.v5;
}

// Published overallocated schedule.
lemma ExampleInvalidAllocation()
{
  reveal Round(), Max0(), Clamp(), Sum(), Sens(), Gap(), Mis();
  var x := RawRow(RawText(Str("x"),"x"),Finite(100.0),Finite(1.0),RawSix(Finite(0.5),Finite(0.5),Finite(0.5),Finite(0.0),Finite(0.0),Finite(0.0)),false);
  var r := Per(Normalize(x));
  assert r.allocation_sum == 1.5 && !r.sums_to_one;
  assert r.bucket_gaps == Six(-50.0,-50.0,-50.0,0.0,0.0,0.0);
}

lemma {:fuel Left, 5, 6} {:fuel Right, 5, 6} ExampleTransportDefaults()
{
  var x := RawRow(RawText(Str(" \t")," \t"),NotFinite,NotFinite,RawSix(NotFinite,NotFinite,NotFinite,NotFinite,NotFinite,NotFinite),false);
  var r := Normalize(x);
  assert r.lab == "" && r.b == 0.0 && r.beta == 0.0;
  assert Per(r).name == "unnamed_segment";
}
