datatype J = Missing | Null | Bool(b:bool) | Num(n:real) | Str(s:string) | Arr(xs:seq<J>) | Obj(fs:map<string,J>)
datatype Result = Outside | Ok(metric:J, aggregation:string, index_value:real, contributing_receipts:nat, window:J, insufficient_evidence:bool, compliance_flags:seq<string>)
function Field(j:J, k:string):J { if j.Obj? && k in j.fs then j.fs[k] else Missing }
function SafeNum(x:real):bool { x != x.Floor as real || -9007199254740991.0 <= x <= 9007199254740991.0 }
function Safe(j:J):bool {
  match j
  case Num(n) => SafeNum(n)
  case Arr(xs) => forall i | 0 <= i < |xs| :: Safe(xs[i])
  case Obj(fs) => forall k | k in fs :: Safe(fs[k])
  case _ => true
}
function Receipts(p:J):seq<J> { var j:=Field(p,"receipts"); if j.Arr? then j.xs else [] }
function Values(rs:seq<J>):seq<real> {
  if |rs|==0 then [] else
    var h:=Field(rs[0],"receipt_hash");
    var x:=Field(rs[0],"measured_metric");
    if h.Str? && |h.s|>0 && x.Num? then [x.n]+Values(rs[1..]) else Values(rs[1..])
}
function Sum(v:seq<real>):real { if |v|==0 then 0.0 else v[0]+Sum(v[1..]) }
function Max(v:seq<real>):real requires |v|>0 { if |v|==1 then v[0] else var s:=Max(v[1..]); if s>v[0] then s else v[0] }
function Min(v:seq<real>):real requires |v|>0 { if |v|==1 then v[0] else var s:=Min(v[1..]); if s<v[0] then s else v[0] }
function Agg(a:J):string { if a.Str? && a.s in {"mean","sum","count","max","min"} then a.s else "mean" }
function Metric(p:J):J { var m:=Field(Field(p,"index_def"),"metric"); if m.Str? then m else Null }
function Window(p:J):J { var w:=Field(Field(p,"index_def"),"window"); if w.Missing? then Null else w }
function Index(a:string,v:seq<real>):real {
  if |v|==0 then 0.0 else if a=="sum" then Sum(v) else if a=="count" then |v| as real else if a=="max" then Max(v) else if a=="min" then Min(v) else Sum(v)/(|v| as real)
}
method TwinCompute(p:J) returns (o: Result)
  ensures o.Outside? == (!Safe(p) || (var z:=Index(Agg(Field(Field(p,"index_def"),"aggregation")),Values(Receipts(p))); z < -9007199254740991.0 || z > 9007199254740991.0) || |Values(Receipts(p))|>9007199254740991)
  ensures o.Ok? ==> o.metric == (var m:=Field(Field(p,"index_def"),"metric"); if m.Str? then m else Null)
  ensures o.Ok? ==> o.aggregation == (var a:=Field(Field(p,"index_def"),"aggregation"); if a.Str? && a.s in {"mean","sum","count","max","min"} then a.s else "mean")
  ensures o.Ok? ==> o.index_value == (var v:=Values(Receipts(p)); if |v|==0 then 0.0 else if o.aggregation=="sum" then Sum(v) else if o.aggregation=="count" then |v| as real else if o.aggregation=="max" then Max(v) else if o.aggregation=="min" then Min(v) else Sum(v)/(|v| as real))
  ensures o.Ok? ==> o.contributing_receipts == |Values(Receipts(p))|
  ensures o.Ok? ==> o.window == (var w:=Field(Field(p,"index_def"),"window"); if w.Missing? then Null else w)
  ensures o.Ok? ==> o.insufficient_evidence == (|Values(Receipts(p))|==0)
  ensures o.Ok? ==> o.compliance_flags == ["PARAMETRIC_INDEX_DERIVED", if |Values(Receipts(p))|==0 then "PARAMETRIC_INDEX_INSUFFICIENT_EVIDENCE" else "PARAMETRIC_INDEX_OK"]
{
  var v:=Values(Receipts(p));
  var n:=|v|;
  var a:=Agg(Field(Field(p,"index_def"),"aggregation"));
  var i:=Index(a,v);
  o := (
  if !Safe(p) || i < -9007199254740991.0 || i > 9007199254740991.0 || n>9007199254740991 then Outside
  else Ok(Metric(p),a,i,n,Window(p),n==0,["PARAMETRIC_INDEX_DERIVED", if n==0 then "PARAMETRIC_INDEX_INSUFFICIENT_EVIDENCE" else "PARAMETRIC_INDEX_OK"])
  );
}
method TwinComputeFull(p:J) returns (o: Result)
{
  o := TwinCompute(p);
}
method AssertSpec(p:J) {
  var o:=TwinCompute(p);
  assert o.Outside? == (!Safe(p) || (var z:=Index(Agg(Field(Field(p,"index_def"),"aggregation")),Values(Receipts(p))); z < -9007199254740991.0 || z > 9007199254740991.0) || |Values(Receipts(p))|>9007199254740991);
  if o.Ok? {
    assert o.metric == (var m:=Field(Field(p,"index_def"),"metric"); if m.Str? then m else Null);
    assert o.aggregation == (var a:=Field(Field(p,"index_def"),"aggregation"); if a.Str? && a.s in {"mean","sum","count","max","min"} then a.s else "mean");
    assert o.index_value == (var v:=Values(Receipts(p)); if |v|==0 then 0.0 else if o.aggregation=="sum" then Sum(v) else if o.aggregation=="count" then |v| as real else if o.aggregation=="max" then Max(v) else if o.aggregation=="min" then Min(v) else Sum(v)/(|v| as real));
    assert o.contributing_receipts == |Values(Receipts(p))|;
    assert o.window == (var w:=Field(Field(p,"index_def"),"window"); if w.Missing? then Null else w);
    assert o.insufficient_evidence == (|Values(Receipts(p))|==0);
    assert o.compliance_flags == ["PARAMETRIC_INDEX_DERIVED", if |Values(Receipts(p))|==0 then "PARAMETRIC_INDEX_INSUFFICIENT_EVIDENCE" else "PARAMETRIC_INDEX_OK"];
  }
}

// Published fixture: mean-aggregation.
lemma {:fuel Values, 6, 7} {:fuel Sum, 6, 7} {:fuel Max, 6, 7} {:fuel Min, 6, 7} ExampleMeanAggregation()
{
  var p := Obj(map["receipts" := Arr([Obj(map["receipt_hash" := Str("sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"), "measured_metric" := Num(10.000000)]), Obj(map["receipt_hash" := Str("sha256:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"), "measured_metric" := Num(20.000000)]), Obj(map["receipt_hash" := Str("sha256:cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"), "measured_metric" := Num(30.000000)])]), "index_def" := Obj(map["metric" := Str("wind_speed_mph"), "aggregation" := Str("mean"), "window" := Obj(map["from" := Str("2026-08-01"), "to" := Str("2026-08-31")])])]);
  var rs := Receipts(p);
  var v := Values(rs);
  assert v == [10.0,20.0,30.0];
  var a := Agg(Field(Field(p,"index_def"),"aggregation"));
  assert a == "mean";
  assert Index(a,v) == 20.0;
  assert |v| == 3;
  assert Metric(p) == Str("wind_speed_mph");
}

// Published fixture: empty-set.
lemma {:fuel Values, 6, 7} {:fuel Sum, 6, 7} {:fuel Max, 6, 7} {:fuel Min, 6, 7} ExampleEmptyEvidence()
{
  var p := Obj(map["receipts" := Arr([]), "index_def" := Obj(map["metric" := Str("wind_speed_mph"), "aggregation" := Str("mean")])]);
  var rs := Receipts(p);
  var v := Values(rs);
  assert v == [];
  var a := Agg(Field(Field(p,"index_def"),"aggregation"));
  assert a == "mean";
  assert Index(a,v) == 0.0;
  assert |v| == 0;
  assert Metric(p) == Str("wind_speed_mph");
}

lemma CheckExampleMeanAggregation()
{
  ExampleMeanAggregation();
}
lemma CheckExampleEmptyEvidence()
{
  ExampleEmptyEvidence();
}
