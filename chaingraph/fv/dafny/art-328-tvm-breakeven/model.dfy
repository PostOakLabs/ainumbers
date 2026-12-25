datatype J = Missing | Null | Bool(b:bool) | Num(n:real) | Str(s:string) | Arr(xs:seq<J>) | Obj(fs:map<string,J>)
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
datatype Opt = None | Some(x:real)
datatype Input = Input(raw:J,bad:bool,f:NumberArg,p:NumberArg,v:NumberArg,c:Opt)
function R(x:real,k:real):real requires k>0.0 { ((x*k+0.5).Floor as real)/k }
function BU(i:Input):real { if Zero(i.p)-Zero(i.v)>0.0 then Zero(i.f)/(Zero(i.p)-Zero(i.v)) else 0.0 }
function BR(i:Input):real { BU(i)*Zero(i.p) }
function Ratio(i:Input):real { if Zero(i.p)-Zero(i.v)>0.0 && Zero(i.p)!=0.0 then (Zero(i.p)-Zero(i.v))/Zero(i.p) else 0.0 }
function MU(i:Input):Opt { if i.c.Some? && Zero(i.p)-Zero(i.v)>0.0 then Some(R(i.c.x-BU(i),100.0)) else None }
function MP(i:Input):Opt { if i.c.Some? && i.c.x!=0.0 && Zero(i.p)-Zero(i.v)>0.0 then Some(R((i.c.x-BU(i))/i.c.x*100.0,10000.0)) else None }
function Unsafe(x:real):bool { x < -9007199254740991.0 || x > 9007199254740991.0 }
datatype Output = Outside | Throw(message:string) | Ok(breakeven_units:real, breakeven_revenue:real, unit_contribution:real, contribution_margin_ratio:real, fixed_costs:real, price_per_unit:real, variable_cost_per_unit:real, margin_of_safety_units:Opt, margin_of_safety_pct:Opt, regulatory_basis:string, note:string, compliance_flags:seq<string>)
method TwinCompute(i: Input) returns (o: Output)
  ensures o.Outside? == (!Safe(i.raw) || (!i.bad && (!SafeNum(Zero(i.f)) || !SafeNum(Zero(i.p)) || !SafeNum(Zero(i.v)) || (i.c.Some? && !SafeNum(i.c.x)) || Unsafe(R(BU(i),100.0)) || Unsafe(R(BR(i),100.0)) || Unsafe(R(Zero(i.p)-Zero(i.v),10000.0)) || Unsafe(R(Ratio(i),10000.0)) || Unsafe(R(Zero(i.f),100.0)) || Unsafe(R(Zero(i.p),100.0)) || Unsafe(R(Zero(i.v),100.0)) || (MU(i).Some? && Unsafe(MU(i).x)) || (MP(i).Some? && Unsafe(MP(i).x)))))
  ensures o.Throw? == (Safe(i.raw) && i.bad)
  ensures o.Throw? ==> o.message=="Cannot convert object to primitive value"
  ensures o.Ok? ==> o.breakeven_units == (R(BU(i),100.0))
  ensures o.Ok? ==> o.breakeven_revenue == (R(BR(i),100.0))
  ensures o.Ok? ==> o.unit_contribution == (R(Zero(i.p)-Zero(i.v),10000.0))
  ensures o.Ok? ==> o.contribution_margin_ratio == (R(Ratio(i),10000.0))
  ensures o.Ok? ==> o.fixed_costs == (R(Zero(i.f),100.0))
  ensures o.Ok? ==> o.price_per_unit == (R(Zero(i.p),100.0))
  ensures o.Ok? ==> o.variable_cost_per_unit == (R(Zero(i.v),100.0))
  ensures o.Ok? ==> o.margin_of_safety_units == (MU(i))
  ensures o.Ok? ==> o.margin_of_safety_pct == (MP(i))
  ensures o.Ok? ==> o.regulatory_basis == ("Standard cost-volume-profit (CVP) breakeven analysis, textbook definition (managerial accounting)")
  ensures o.Ok? ==> o.note == ("breakeven_units = fixed_costs / (price_per_unit - variable_cost_per_unit). margin_of_safety fields populate only when current_units is supplied and unit_contribution is positive.")
  ensures o.Ok? ==> o.compliance_flags == ((if (Zero(i.p)-Zero(i.v))<=0.0 then ["NON_POSITIVE_UNIT_CONTRIBUTION"] else [])+(if Zero(i.p)==0.0 then ["ZERO_PRICE_PER_UNIT"] else [])+(if i.c.Some? && (Zero(i.p)-Zero(i.v))>0.0 && i.c.x<BU(i) then ["CURRENT_VOLUME_BELOW_BREAKEVEN"] else []))
{
  o := if !Safe(i.raw) then Outside
  else if i.bad then Throw("Cannot convert object to primitive value")
  else
    var rawU:=Zero(i.p)-Zero(i.v);
    var rawBu:=BU(i);
    var bu:=R(BU(i),100.0);
    var br:=R(BR(i),100.0);
    var u:=R(Zero(i.p)-Zero(i.v),10000.0);
    var cr:=R(Ratio(i),10000.0);
    var f:=R(Zero(i.f),100.0);
    var p:=R(Zero(i.p),100.0);
    var v:=R(Zero(i.v),100.0);
    var mu:=MU(i);
    var mp:=MP(i);
    var fl:=(if rawU<=0.0 then ["NON_POSITIVE_UNIT_CONTRIBUTION"] else [])+(if Zero(i.p)==0.0 then ["ZERO_PRICE_PER_UNIT"] else [])+(if i.c.Some? && rawU>0.0 && i.c.x<rawBu then ["CURRENT_VOLUME_BELOW_BREAKEVEN"] else []);
    if !SafeNum(Zero(i.f)) || !SafeNum(Zero(i.p)) || !SafeNum(Zero(i.v)) || (i.c.Some? && !SafeNum(i.c.x)) || Unsafe(bu) || Unsafe(br) || Unsafe(u) || Unsafe(cr) || Unsafe(f) || Unsafe(p) || Unsafe(v) || (mu.Some? && Unsafe(mu.x)) || (mp.Some? && Unsafe(mp.x)) then Outside
    else Ok(bu,br,u,cr,f,p,v,mu,mp,"Standard cost-volume-profit (CVP) breakeven analysis, textbook definition (managerial accounting)","breakeven_units = fixed_costs / (price_per_unit - variable_cost_per_unit). margin_of_safety fields populate only when current_units is supplied and unit_contribution is positive.",fl);
}
method TwinComputeFull(i: Input) returns (o: Output)
{
  o := TwinCompute(i);
}
method AssertSpec(i:Input) {
  var o:=TwinCompute(i);
  assert o.Outside? == (!Safe(i.raw) || (!i.bad && (!SafeNum(Zero(i.f)) || !SafeNum(Zero(i.p)) || !SafeNum(Zero(i.v)) || (i.c.Some? && !SafeNum(i.c.x)) || Unsafe(R(BU(i),100.0)) || Unsafe(R(BR(i),100.0)) || Unsafe(R(Zero(i.p)-Zero(i.v),10000.0)) || Unsafe(R(Ratio(i),10000.0)) || Unsafe(R(Zero(i.f),100.0)) || Unsafe(R(Zero(i.p),100.0)) || Unsafe(R(Zero(i.v),100.0)) || (MU(i).Some? && Unsafe(MU(i).x)) || (MP(i).Some? && Unsafe(MP(i).x)))));
  assert o.Throw? == (Safe(i.raw) && i.bad);
  assert o.Throw? ==> o.message=="Cannot convert object to primitive value";
  assert o.Ok? ==> o.breakeven_units == (R(BU(i),100.0));
  assert o.Ok? ==> o.breakeven_revenue == (R(BR(i),100.0));
  assert o.Ok? ==> o.unit_contribution == (R(Zero(i.p)-Zero(i.v),10000.0));
  assert o.Ok? ==> o.contribution_margin_ratio == (R(Ratio(i),10000.0));
  assert o.Ok? ==> o.fixed_costs == (R(Zero(i.f),100.0));
  assert o.Ok? ==> o.price_per_unit == (R(Zero(i.p),100.0));
  assert o.Ok? ==> o.variable_cost_per_unit == (R(Zero(i.v),100.0));
  assert o.Ok? ==> o.margin_of_safety_units == (MU(i));
  assert o.Ok? ==> o.margin_of_safety_pct == (MP(i));
  assert o.Ok? ==> o.regulatory_basis == ("Standard cost-volume-profit (CVP) breakeven analysis, textbook definition (managerial accounting)");
  assert o.Ok? ==> o.note == ("breakeven_units = fixed_costs / (price_per_unit - variable_cost_per_unit). margin_of_safety fields populate only when current_units is supplied and unit_contribution is positive.");
  assert o.Ok? ==> o.compliance_flags == ((if (Zero(i.p)-Zero(i.v))<=0.0 then ["NON_POSITIVE_UNIT_CONTRIBUTION"] else [])+(if Zero(i.p)==0.0 then ["ZERO_PRICE_PER_UNIT"] else [])+(if i.c.Some? && (Zero(i.p)-Zero(i.v))>0.0 && i.c.x<BU(i) then ["CURRENT_VOLUME_BELOW_BREAKEVEN"] else []));
}

// Published CVP case.
lemma ExampleAboveBreakeven()
{
  var i := Input(Obj(map["fixed_costs" := Num(50000.000000), "price_per_unit" := Num(25.000000), "variable_cost_per_unit" := Num(15.000000), "current_units" := Num(6000.000000)]),false,Finite(50000.0),Finite(25.0),Finite(15.0),Some(6000.0));
  assert BU(i) == 5000.0;
  assert BR(i) == 125000.0;
  assert Ratio(i) == 0.4;
  assert MU(i) == Some(1000.0);
  assert MP(i) == Some(16.6667);
}

// Price is absent: its Number conversion is nonfinite, so the model uses zero.
lemma ExampleNonPositiveContribution()
{
  var i := Input(Obj(map["fixed_costs" := Num(100.0), "variable_cost_per_unit" := Num(15.0), "current_units" := Num(1.0)]),false,Finite(100.0),NotFinite,Finite(15.0),Some(1.0));
  assert Zero(i.p) == 0.0;
  assert Zero(i.p)-Zero(i.v) == -15.0;
  assert BU(i) == 0.0 && BR(i) == 0.0 && Ratio(i) == 0.0;
  assert MU(i) == None && MP(i) == None;
}
