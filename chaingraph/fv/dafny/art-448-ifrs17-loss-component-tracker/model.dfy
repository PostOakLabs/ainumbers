datatype J = Missing | Null | Bool(b:bool) | Num(n:real) | Str(s:string) | Arr(xs:seq<J>) | Obj(fs:map<string,J>)
function SafeNum(x:real):bool { x != x.Floor as real || -9007199254740991.0 <= x <= 9007199254740991.0 }
opaque function Safe(j:J):bool {
  match j
  case Num(n) => SafeNum(n)
  case Arr(xs) => forall i | 0 <= i < |xs| :: Safe(xs[i])
  case Obj(fs) => forall k | k in fs :: Safe(fs[k])
  case _ => true
}
datatype Coerced = N(x:real) | NotFinite | Bad
function Value(x:Coerced):real { if x.N? then x.x else 0.0 }
datatype Input = Input(raw:J, shape:nat, o:Coerced, a:Coerced, v:Coerced, r:Coerced, d:Coerced)
function Max(x:real,y:real):real { if x>y then x else y }
function Min(x:real,y:real):real { if x<y then x else y }
function AV(o:real,a:real,d:real):real { (o+a)+d }
function Pre(o:real,a:real,v:real,d:real):real { (o+a)-Min(v,Max(AV(o,a,d),0.0))+d }
function Close(p:real,r:real):real { Max(p-Min(r,Max(p,0.0)),0.0) }
datatype Output = Outside | Throw(message:string) | Ok(closing_lc:real, opening_lc:real, additional_lc:real, reversal_lc:real, release_to_pnl:real, other_adj:real, pre_release:real, fully_reversed:bool, lc_valid:bool, compliance_flags:seq<string>)
method TwinCompute(p: Input) returns (o: Output)
  ensures o.Outside? == (!Safe(p.raw) || (!(p.shape!=0 || p.o.Bad? || p.a.Bad? || p.v.Bad? || p.r.Bad? || p.d.Bad?) && (!(SafeNum(Value(p.o)) && SafeNum(Value(p.a)) && SafeNum(Value(p.v)) && SafeNum(Value(p.r)) && SafeNum(Value(p.d))) || Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d)) < -9007199254740991.0 || Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d)) > 9007199254740991.0 || Close(Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d)),Value(p.r)) > 9007199254740991.0)))
  ensures o.Throw? == (Safe(p.raw) && (p.shape!=0 || p.o.Bad? || p.a.Bad? || p.v.Bad? || p.r.Bad? || p.d.Bad?))
  ensures o.Throw? ==> o.message == (if p.shape==1 then "Cannot read properties of null (reading 'loss_component')" else if p.shape==2 then "Cannot read properties of undefined (reading 'loss_component')" else if p.shape==3 then "Cannot read properties of null (reading 'opening_lc')" else "Cannot convert object to primitive value")
  ensures o.Ok? ==> o.closing_lc == Close(Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d)),Value(p.r))
  ensures o.Ok? ==> o.opening_lc == Value(p.o)
  ensures o.Ok? ==> o.additional_lc == Value(p.a)
  ensures o.Ok? ==> o.reversal_lc == Value(p.v)
  ensures o.Ok? ==> o.release_to_pnl == Value(p.r)
  ensures o.Ok? ==> o.other_adj == Value(p.d)
  ensures o.Ok? ==> o.pre_release == Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d))
  ensures o.Ok? ==> o.fully_reversed == (Close(Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d)),Value(p.r))==0.0 && Value(p.o)>0.0)
  ensures o.Ok? ==> o.lc_valid == (!(Value(p.v)>AV(Value(p.o),Value(p.a),Value(p.d)) && AV(Value(p.o),Value(p.a),Value(p.d))>=0.0) && !(Value(p.r)>Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d)) && Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d))>=0.0))
  ensures o.Ok? ==> o.compliance_flags == ["IFRS17_LOSS_COMPONENT_ROLLFORWARD_ASSESSED"] + (if !(Value(p.v)>AV(Value(p.o),Value(p.a),Value(p.d)) && AV(Value(p.o),Value(p.a),Value(p.d))>=0.0) && !(Value(p.r)>Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d)) && Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d))>=0.0) then ["IFRS17_LOSS_COMPONENT_VALID"] else []) + (if (Value(p.v)>AV(Value(p.o),Value(p.a),Value(p.d)) && AV(Value(p.o),Value(p.a),Value(p.d))>=0.0) then ["IFRS17_LOSS_COMPONENT_REVERSAL_EXCESS"] else []) + (if (Value(p.r)>Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d)) && Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d))>=0.0) then ["IFRS17_LOSS_COMPONENT_RELEASE_EXCESS"] else []) + (if (Close(Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d)),Value(p.r))==0.0 && Value(p.o)>0.0) then ["IFRS17_LOSS_COMPONENT_FULLY_REVERSED"] else [])
{
  o := if !Safe(p.raw) then Outside
  else if p.shape!=0 || p.o.Bad? || p.a.Bad? || p.v.Bad? || p.r.Bad? || p.d.Bad? then Throw(if p.shape==1 then "Cannot read properties of null (reading 'loss_component')" else if p.shape==2 then "Cannot read properties of undefined (reading 'loss_component')" else if p.shape==3 then "Cannot read properties of null (reading 'opening_lc')" else "Cannot convert object to primitive value")
  else
    var av:=AV(Value(p.o),Value(p.a),Value(p.d));
    var pre:=Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d));
    var close:=Close(pre,Value(p.r));
    var rv:=Value(p.v)>av && av>=0.0;
    var rel:=Value(p.r)>pre && pre>=0.0;
    var full:=close==0.0 && Value(p.o)>0.0;
    if !(SafeNum(Value(p.o)) && SafeNum(Value(p.a)) && SafeNum(Value(p.v)) && SafeNum(Value(p.r)) && SafeNum(Value(p.d))) || pre < -9007199254740991.0 || pre > 9007199254740991.0 || close > 9007199254740991.0 then Outside
    else Ok(close,Value(p.o),Value(p.a),Value(p.v),Value(p.r),Value(p.d),pre,full,!rv && !rel,["IFRS17_LOSS_COMPONENT_ROLLFORWARD_ASSESSED"] + (if !rv && !rel then ["IFRS17_LOSS_COMPONENT_VALID"] else []) + (if rv then ["IFRS17_LOSS_COMPONENT_REVERSAL_EXCESS"] else []) + (if rel then ["IFRS17_LOSS_COMPONENT_RELEASE_EXCESS"] else []) + (if full then ["IFRS17_LOSS_COMPONENT_FULLY_REVERSED"] else []));
}
method TwinComputeFull(p: Input) returns (o: Output)
{
  o := TwinCompute(p);
}
method AssertSpec(p:Input) {
  var o:=TwinCompute(p);
  assert o.Outside? == (!Safe(p.raw) || (!(p.shape!=0 || p.o.Bad? || p.a.Bad? || p.v.Bad? || p.r.Bad? || p.d.Bad?) && (!(SafeNum(Value(p.o)) && SafeNum(Value(p.a)) && SafeNum(Value(p.v)) && SafeNum(Value(p.r)) && SafeNum(Value(p.d))) || Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d)) < -9007199254740991.0 || Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d)) > 9007199254740991.0 || Close(Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d)),Value(p.r)) > 9007199254740991.0)));
  assert o.Throw? == (Safe(p.raw) && (p.shape!=0 || p.o.Bad? || p.a.Bad? || p.v.Bad? || p.r.Bad? || p.d.Bad?));
  assert o.Throw? ==> o.message == (if p.shape==1 then "Cannot read properties of null (reading 'loss_component')" else if p.shape==2 then "Cannot read properties of undefined (reading 'loss_component')" else if p.shape==3 then "Cannot read properties of null (reading 'opening_lc')" else "Cannot convert object to primitive value");
  assert o.Ok? ==> o.closing_lc == Close(Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d)),Value(p.r));
  assert o.Ok? ==> o.opening_lc == Value(p.o);
  assert o.Ok? ==> o.additional_lc == Value(p.a);
  assert o.Ok? ==> o.reversal_lc == Value(p.v);
  assert o.Ok? ==> o.release_to_pnl == Value(p.r);
  assert o.Ok? ==> o.other_adj == Value(p.d);
  assert o.Ok? ==> o.pre_release == Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d));
  assert o.Ok? ==> o.fully_reversed == (Close(Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d)),Value(p.r))==0.0 && Value(p.o)>0.0);
  assert o.Ok? ==> o.lc_valid == (!(Value(p.v)>AV(Value(p.o),Value(p.a),Value(p.d)) && AV(Value(p.o),Value(p.a),Value(p.d))>=0.0) && !(Value(p.r)>Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d)) && Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d))>=0.0));
  assert o.Ok? ==> o.compliance_flags == ["IFRS17_LOSS_COMPONENT_ROLLFORWARD_ASSESSED"] + (if !(Value(p.v)>AV(Value(p.o),Value(p.a),Value(p.d)) && AV(Value(p.o),Value(p.a),Value(p.d))>=0.0) && !(Value(p.r)>Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d)) && Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d))>=0.0) then ["IFRS17_LOSS_COMPONENT_VALID"] else []) + (if (Value(p.v)>AV(Value(p.o),Value(p.a),Value(p.d)) && AV(Value(p.o),Value(p.a),Value(p.d))>=0.0) then ["IFRS17_LOSS_COMPONENT_REVERSAL_EXCESS"] else []) + (if (Value(p.r)>Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d)) && Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d))>=0.0) then ["IFRS17_LOSS_COMPONENT_RELEASE_EXCESS"] else []) + (if (Close(Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d)),Value(p.r))==0.0 && Value(p.o)>0.0) then ["IFRS17_LOSS_COMPONENT_FULLY_REVERSED"] else []);
}

// Published increasing-loss input.
lemma ExampleIncreasingLoss()
{
  var p := Input(Obj(map["loss_component" := Obj(map["opening_lc" := Num(100.0),"additional_lc" := Num(50.0),"reversal_lc" := Num(0.0),"release_to_pnl" := Num(0.0),"other_adj" := Num(0.0)])]),0,N(100.0),N(50.0),N(0.0),N(0.0),N(0.0));
  var pre := Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d));
  assert AV(Value(p.o),Value(p.a),Value(p.d)) == 150.0;
  assert pre == 150.0;
  assert Close(pre,Value(p.r)) == 150.0;
}

// Published release-excess input.
lemma ExampleReleaseExcess()
{
  var p := Input(Obj(map["loss_component" := Obj(map["opening_lc" := Num(200.0),"additional_lc" := Num(0.0),"reversal_lc" := Num(0.0),"release_to_pnl" := Num(300.0),"other_adj" := Num(0.0)])]),0,N(200.0),N(0.0),N(0.0),N(300.0),N(0.0));
  var pre := Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d));
  assert pre == 200.0;
  assert Value(p.r) > pre;
  assert Close(pre,Value(p.r)) == 0.0;
}

// Published missing-loss-component input.
lemma ExampleUnparseableUsesZero()
{
  var p := Input(Obj(map[]),0,NotFinite,NotFinite,NotFinite,NotFinite,NotFinite);
  assert Value(p.o) == 0.0 && Value(p.a) == 0.0 && Value(p.d) == 0.0;
  assert Pre(Value(p.o),Value(p.a),Value(p.v),Value(p.d)) == 0.0;
}
