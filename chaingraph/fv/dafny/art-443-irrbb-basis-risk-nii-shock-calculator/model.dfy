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
datatype Row = Row(lab:string,a:real,l:real,b:real,bad:bool)
datatype Result = Result(index_name:string,asset_balance:real,liability_balance:real,beta_vs_reference:real,net_exposure:real,index_shock_bps:real,nii_contribution:real)
datatype Acc = Acc(net:real,nii:real)
datatype OptionalNumber = AbsentNumber | PresentNumber(n:NumberArg)
function Optional(x:OptionalNumber):J { if x.AbsentNumber? then Null else Num(Zero(x.n)) }
datatype RawRow = RawRow(lab:TextArg,a:NumberArg,l:NumberArg,b:NumberArg,bad:bool)
function Normalize(r:RawRow):Row { Row(Label(r.lab),Zero(r.a),Zero(r.l),Zero(r.b),r.bad) }
function Rows(rs:seq<RawRow>):seq<Row> { if |rs|==0 then [] else [Normalize(rs[0])]+Rows(rs[1..]) }
datatype Input = Input(raw:J,s:NumberArg,h:OptionalNumber,t:OptionalNumber,rawRows:seq<RawRow>,bad:bool)
opaque function Round(x:real):real { ((x*100.0+0.5).Floor as real)/100.0 }
function Abs(x:real):real { if x<0.0 then -x else x }
function NonNeg(x:J,d:real):real { if x.Num? then (if x.n>=0.0 then x.n else 0.0) else d }
opaque function Shock(s:real,b:real):real { Round(s*b) }
opaque function Nii(net:real,s:real,h:real):real { Round(net*s/10000.0*(h/12.0)) }
function Per(r:Row,s:real,h:real):(o:Result)
{ Result(if r.lab=="" then "unnamed_index" else r.lab,Round(r.a),Round(r.l),r.b,Round(r.a-r.l),Shock(s,r.b),Nii(Round(r.a-r.l),Shock(s,r.b),h)) }
opaque function Results(rs:seq<Row>,s:real,h:real):seq<Result> { if |rs|==0 then [] else [Per(rs[0],s,h)]+Results(rs[1..],s,h) }
opaque function Fold(rs:seq<Result>,a:Acc):Acc { if |rs|==0 then a else Fold(rs[1..],Acc(Round(a.net+rs[0].net_exposure),Round(a.nii+rs[0].nii_contribution))) }
opaque function Unsafe(x:real):bool { x < -9007199254740991.0 || x > 9007199254740991.0 }
opaque function Bad(rs:seq<Row>):bool { exists i | 0<=i<|rs| :: rs[i].bad }
opaque function Big(rs:seq<Row>):bool { exists i | 0<=i<|rs| :: !SafeNum(rs[i].a) || !SafeNum(rs[i].l) || !SafeNum(rs[i].b) }
opaque function SegBig(rs:seq<Result>):bool { exists i | 0<=i<|rs| :: Unsafe(rs[i].asset_balance) || Unsafe(rs[i].liability_balance) || Unsafe(rs[i].net_exposure) || Unsafe(rs[i].index_shock_bps) || Unsafe(rs[i].nii_contribution) }
function Relative(d:real,p:real):J { if p==0.0 then Null else Num(Round(d/Abs(p))) }
datatype Output = Outside | Throw(message:string) | Ok(index_results:seq<Result>, reference_shock_bps:real, horizon_months:real, total_net_exposure:real, total_nii_contribution:real, parallel_delta_nii:real, basis_risk_delta_nii:real, basis_risk_pct_of_parallel:J, material_threshold_pct:real, is_material:bool, convention:string, compliance_flags:seq<string>)
method TwinCompute(i: Input) returns (o: Output)
  ensures o.Outside? == (!Safe(i.raw) || (!(i.bad || Bad(Rows(i.rawRows))) && (var h:=NonNeg(Optional(i.h),12.0); var rs:=Results(Rows(i.rawRows),Zero(i.s),NonNeg(Optional(i.h),12.0)); var a:=Fold(rs,Acc(0.0,0.0)); var par:=Nii(a.net,Zero(i.s),h); var d:=Round(a.nii-par); var rel:=Relative(d,par); !SafeNum(Zero(i.s)) || (Optional(i.h).Num? && !SafeNum(Optional(i.h).n)) || (Optional(i.t).Num? && !SafeNum(Optional(i.t).n)) || Big(Rows(i.rawRows)) || SegBig(rs) || Unsafe(a.net) || Unsafe(a.nii) || Unsafe(par) || Unsafe(d) || (rel.Num? && Unsafe(rel.n)))))
  ensures o.Throw? == (Safe(i.raw) && (i.bad || Bad(Rows(i.rawRows))))
  ensures o.Throw? ==> o.message=="Cannot convert object to primitive value"
  ensures o.Ok? ==> o.index_results == (Results(Rows(i.rawRows),Zero(i.s),NonNeg(Optional(i.h),12.0)))
  ensures o.Ok? ==> o.reference_shock_bps == (Zero(i.s))
  ensures o.Ok? ==> o.horizon_months == (NonNeg(Optional(i.h),12.0))
  ensures o.Ok? ==> o.total_net_exposure == (Fold(Results(Rows(i.rawRows),Zero(i.s),NonNeg(Optional(i.h),12.0)),Acc(0.0,0.0)).net)
  ensures o.Ok? ==> o.total_nii_contribution == (Fold(Results(Rows(i.rawRows),Zero(i.s),NonNeg(Optional(i.h),12.0)),Acc(0.0,0.0)).nii)
  ensures o.Ok? ==> o.parallel_delta_nii == (Nii(o.total_net_exposure,Zero(i.s),o.horizon_months))
  ensures o.Ok? ==> o.basis_risk_delta_nii == (Round(o.total_nii_contribution-o.parallel_delta_nii))
  ensures o.Ok? ==> o.basis_risk_pct_of_parallel == (Relative(o.basis_risk_delta_nii,o.parallel_delta_nii))
  ensures o.Ok? ==> o.material_threshold_pct == (NonNeg(Optional(i.t),0.1))
  ensures o.Ok? ==> o.is_material == (o.basis_risk_pct_of_parallel.Num? && Abs(o.basis_risk_pct_of_parallel.n)>o.material_threshold_pct)
  ensures o.Ok? ==> o.convention == ("Comptroller's Handbook IRR basis-risk delta-NII (per-index beta vs single reference shock)")
  ensures o.Ok? ==> o.compliance_flags == (["BASIS_RISK_NII_CALCULATED"]+(if o.is_material then ["BASIS_RISK_MATERIAL"] else [])+(if |Rows(i.rawRows)|==0 then ["BASIS_RISK_NO_INDICES_DECLARED"] else []))
{
  o := if !Safe(i.raw) then Outside
  else if i.bad || Bad(Rows(i.rawRows)) then Throw("Cannot convert object to primitive value")
  else
    var h:=NonNeg(Optional(i.h),12.0);
    var t:=NonNeg(Optional(i.t),0.1);
    var rs:=Results(Rows(i.rawRows),Zero(i.s),h);
    var a:=Fold(rs,Acc(0.0,0.0));
    var par:=Nii(a.net,Zero(i.s),h);
    var d:=Round(a.nii-par);
    var rel:=Relative(d,par);
    var m:=rel.Num? && Abs(rel.n)>t;
    var f:=["BASIS_RISK_NII_CALCULATED"]+(if m then ["BASIS_RISK_MATERIAL"] else [])+(if |Rows(i.rawRows)|==0 then ["BASIS_RISK_NO_INDICES_DECLARED"] else []);
    if !SafeNum(Zero(i.s)) || (Optional(i.h).Num? && !SafeNum(Optional(i.h).n)) || (Optional(i.t).Num? && !SafeNum(Optional(i.t).n)) || Big(Rows(i.rawRows)) || SegBig(rs) || Unsafe(a.net) || Unsafe(a.nii) || Unsafe(par) || Unsafe(d) || (rel.Num? && Unsafe(rel.n)) then Outside
    else Ok(rs,Zero(i.s),h,a.net,a.nii,par,d,rel,t,m,"Comptroller's Handbook IRR basis-risk delta-NII (per-index beta vs single reference shock)",f);
}
method TwinComputeFull(i: Input) returns (o: Output)
{
  o := TwinCompute(i);
}
method AssertSpec(i: Input)
{
  hide *;
  var o := TwinCompute(i);
  assert o.Outside? == (!Safe(i.raw) || (!(i.bad || Bad(Rows(i.rawRows))) && (var h:=NonNeg(Optional(i.h),12.0); var rs:=Results(Rows(i.rawRows),Zero(i.s),NonNeg(Optional(i.h),12.0)); var a:=Fold(rs,Acc(0.0,0.0)); var par:=Nii(a.net,Zero(i.s),h); var d:=Round(a.nii-par); var rel:=Relative(d,par); !SafeNum(Zero(i.s)) || (Optional(i.h).Num? && !SafeNum(Optional(i.h).n)) || (Optional(i.t).Num? && !SafeNum(Optional(i.t).n)) || Big(Rows(i.rawRows)) || SegBig(rs) || Unsafe(a.net) || Unsafe(a.nii) || Unsafe(par) || Unsafe(d) || (rel.Num? && Unsafe(rel.n)))));
  assert o.Throw? == (Safe(i.raw) && (i.bad || Bad(Rows(i.rawRows))));
  assert o.Throw? ==> o.message=="Cannot convert object to primitive value";
  assert o.Ok? ==> o.index_results == (Results(Rows(i.rawRows),Zero(i.s),NonNeg(Optional(i.h),12.0)));
  assert o.Ok? ==> o.reference_shock_bps == (Zero(i.s));
  assert o.Ok? ==> o.horizon_months == (NonNeg(Optional(i.h),12.0));
  assert o.Ok? ==> o.total_net_exposure == (Fold(Results(Rows(i.rawRows),Zero(i.s),NonNeg(Optional(i.h),12.0)),Acc(0.0,0.0)).net);
  assert o.Ok? ==> o.total_nii_contribution == (Fold(Results(Rows(i.rawRows),Zero(i.s),NonNeg(Optional(i.h),12.0)),Acc(0.0,0.0)).nii);
  assert o.Ok? ==> o.parallel_delta_nii == (Nii(o.total_net_exposure,Zero(i.s),o.horizon_months));
  assert o.Ok? ==> o.basis_risk_delta_nii == (Round(o.total_nii_contribution-o.parallel_delta_nii));
  assert o.Ok? ==> o.basis_risk_pct_of_parallel == (Relative(o.basis_risk_delta_nii,o.parallel_delta_nii));
  assert o.Ok? ==> o.material_threshold_pct == (NonNeg(Optional(i.t),0.1));
  assert o.Ok? ==> o.is_material == (o.basis_risk_pct_of_parallel.Num? && Abs(o.basis_risk_pct_of_parallel.n)>o.material_threshold_pct);
  assert o.Ok? ==> o.convention == ("Comptroller's Handbook IRR basis-risk delta-NII (per-index beta vs single reference shock)");
  assert o.Ok? ==> o.compliance_flags == (["BASIS_RISK_NII_CALCULATED"]+(if o.is_material then ["BASIS_RISK_MATERIAL"] else [])+(if |Rows(i.rawRows)|==0 then ["BASIS_RISK_NO_INDICES_DECLARED"] else []));
}

// The SOFR exposure from the published three-index example.
lemma ExampleDifferentIndexShock()
{
  reveal Round(), Shock(), Nii();
  var r := Normalize(RawRow(RawText(Str("sofr"),"sofr"),Finite(500000.0),Finite(0.0),Finite(0.9),false));
  var o := Per(r,100.0,12.0);
  assert o.net_exposure == 500000.0 && o.index_shock_bps == 90.0;
  assert o.nii_contribution == 4500.0;
  assert Relative(o.nii_contribution-Nii(o.net_exposure,100.0,12.0),5000.0) == Num(-0.1);
}

lemma {:fuel Left, 5, 6} {:fuel Right, 5, 6} ExampleTransportDefaults()
{
  var r := Normalize(RawRow(RawText(Str(" \t")," \t"),NotFinite,NotFinite,NotFinite,false));
  assert r.lab == "" && r.a == 0.0 && r.b == 0.0;
  assert Per(r,0.0,12.0).index_name == "unnamed_index";
  assert NonNeg(Optional(AbsentNumber),12.0) == 12.0;
  assert NonNeg(Optional(PresentNumber(NotFinite)),12.0) == 0.0;
}
