datatype Opt<T> = Nil | Some(x: T)
// A JSON value. JU is JavaScript undefined (a missing key).
datatype J = JU | JN | JB(b: bool) | JInf(neg: bool) | JNaN | JNum(r: real) | JS(s: string) | JA(a: seq<J>) | JO(keys: seq<string>, v: map<string, J>)
function Get(j: J, k: string): J { if j.JO? && k in j.v then j.v[k] else JU }
// Product and quotient are opaque so the solver treats them as terms; ExampleCommon checks them.
opaque function Mul(a: real, b: real): real { a * b }
opaque function Div(a: real, b: real): real
  requires b != 0.0
{ a / b }
function Abs(x: real): real { if x < 0.0 then -x else x }
lemma ExampleCommon()
  ensures Mul(6.0, 2.0) == 12.0 && Div(6.0, 2.0) == 3.0 && Abs(-2.0) == 2.0 && Abs(2.0) == 2.0
  ensures Get(JN, "a") == JU
{
  reveal Mul();
  reveal Div();
}

datatype Row = Row(cn_code: string, mass_fraction: real, see_tco2e_per_t: real, contribution_tco2e_per_t: real, source: string)
datatype Scrap = Scrap(applied: bool, scrap_input_share: real)
datatype Out = Out(cumulative_see_tco2e: real, cumulative_see_per_tonne: real, precursor_breakdown: seq<Row>, scrap_adjustment: real, data_quality_grade: string, quantity_tonnes: real, total_mass_fraction: real, scrap_rule: Scrap)
datatype Empty = Empty(cumulative_see_tco2e: real, precursor_breakdown: seq<Row>, scrap_adjustment: real, data_quality_grade: string, quantity_tonnes: real)
datatype Result = Outside | Done(d: Out) | DoneEmpty(e: Empty)
predicate Nullish(j: J) { j.JU? || j.JN? }
function NR(j: J): real { if j.JNum? then j.r else 0.0 }
function FieldText(r: J,k: string,b: string): string { var j := Get(r,k); if j.JS? then j.s else b }
function Num(j: J,n: J -> Opt<real>): real { var v := n(j); if v.Some? then v.x else 0.0 }
function SEE(r: J,n: J -> Opt<real>): real { Num(Get(r,"see_tco2e_per_t"),n) }
function Mass(r: J): real { NR(Get(r,"mass_fraction")) }
function Quantity(p: J): real { var j:=Get(Get(p,"final_good"),"quantity_tonnes"); if j.JNum? then j.r else 1.0 }
function Share(p: J,n: J -> Opt<real>): real { Num(Get(p,"scrap_input_share"),n) }
function Rows(p: J): seq<J> { var r:=Get(p,"precursors"); if r.JA? then r.a else [] }
function Times(a: real,b: real,fl: real -> real): real { fl(Mul(a,b)) }
// The decimal rounding done inside toFixed is on the exact binary fraction, not a binary64 product by scale.
function Fix(x: real,s: real,fl: real -> real): real {
  if s <= 0.0 then 0.0 else
  var a:=Div((Mul(Abs(x),s)+0.5).Floor as real,s);
  fl(if x < 0.0 then -a else a)
}
function Sum(xs: seq<real>,i: nat,acc: real,fl: real -> real): real
  decreases |xs|-i
{ if i >= |xs| then acc else Sum(xs,i+1,fl(acc+xs[i]),fl) }
function ValidRow(r: J,n: J -> Opt<real>): bool {
  var m:=Get(r,"mass_fraction"); var c:=Get(r,"cn_code"); var s:=Get(r,"source");
  var x:=Get(r,"see_tco2e_per_t");
  r.JO? && (Nullish(m) || m.JNum?) && Abs(Mass(r)) <= 1.0e7 &&
  (Nullish(c) || c.JS?) && (Nullish(s) || s.JS?) &&
  (Nullish(x) || (n(x).Some? && Abs(SEE(r,n)) <= 1.0e7))
}
function Domain(p: J,n: J -> Opt<real>): bool {
  var g:=Get(p,"final_good"); var q:=Get(g,"quantity_tonnes"); var rs:=Get(p,"precursors"); var s:=Get(p,"scrap_input_share");
  p.JO? && (g.JU? || g.JO?) && (q.JU? || (q.JNum? && Abs(q.r)<=1.0e4)) &&
  (rs.JU? || rs.JA?) && |Rows(p)| <= 128 &&
  (Nullish(s) || (n(s).Some? && Abs(Share(p,n))<=1.0e7)) &&
  (forall i | 0 <= i < |Rows(p)| :: ValidRow(Rows(p)[i],n))
}
function Masses(rs: seq<J>): seq<real> { seq(|rs|, i requires 0 <= i < |rs| => Mass(rs[i])) }
function Contribution(r: J,n: J -> Opt<real>,fl: real -> real): real { Fix(Times(Mass(r),SEE(r,n),fl),10000.0,fl) }
function Raw(rs: seq<J>,n: J -> Opt<real>,fl: real -> real): real { Fix(Sum(seq(|rs|,i requires 0 <= i < |rs| => Contribution(rs[i],n,fl)),0,0.0,fl),10000.0,fl) }
function Parts(rs: seq<J>,n: J -> Opt<real>,fl: real -> real): seq<Row> {
  seq(|rs|,i requires 0 <= i < |rs| => var r := rs[i]; Row(FieldText(r,"cn_code",""),Mass(r),SEE(r,n),Contribution(r,n,fl),FieldText(r,"source","unknown")))
}
function Credit(x: real,s: real,fl: real -> real): real { if s > 0.0 then -Fix(Times(Times(x,if s < 1.0 then s else 1.0,fl),0.5,fl),10000.0,fl) else 0.0 }
function Whole(x: real): real { if x < 0.0 then 0.0 else x }
function Fraction(rs: seq<J>,fl: real -> real): real { Sum(Masses(rs),0,0.0,fl) }
predicate HasDefault(rs: seq<J>) { exists i | 0 <= i < |rs| :: Get(rs[i],"source") == JS("default") }

method {:isolate_assertions} TwinCompute(p: J, n: J -> Opt<real>, fl: real -> real) returns (o: Result)
  ensures o.Outside? <==> !Domain(p,n)
  ensures !o.Outside? ==> (o.DoneEmpty? <==> |Rows(p)| == 0)
  ensures o.DoneEmpty? ==> o.e.cumulative_see_tco2e == 0.0 && o.e.scrap_adjustment == 0.0 && |o.e.precursor_breakdown| == 0 && o.e.data_quality_grade == "INCOMPLETE" && o.e.quantity_tonnes == Quantity(p)
  ensures o.Done? ==> o.d.quantity_tonnes == Quantity(p)
  ensures o.Done? ==> |o.d.precursor_breakdown| == |Rows(p)|
  ensures o.Done? ==> forall i | 0 <= i < |o.d.precursor_breakdown| && i < |Rows(p)| :: o.d.precursor_breakdown[i].cn_code == FieldText(Rows(p)[i],"cn_code","")
  ensures o.Done? ==> forall i | 0 <= i < |o.d.precursor_breakdown| && i < |Rows(p)| :: o.d.precursor_breakdown[i].source == FieldText(Rows(p)[i],"source","unknown")
  ensures o.Done? ==> forall i | 0 <= i < |o.d.precursor_breakdown| && i < |Rows(p)| :: o.d.precursor_breakdown[i].mass_fraction == Mass(Rows(p)[i])
  ensures o.Done? ==> forall i | 0 <= i < |o.d.precursor_breakdown| && i < |Rows(p)| :: o.d.precursor_breakdown[i].see_tco2e_per_t == SEE(Rows(p)[i],n)
  ensures o.Done? ==> forall i | 0 <= i < |o.d.precursor_breakdown| && i < |Rows(p)| :: o.d.precursor_breakdown[i].contribution_tco2e_per_t == Fix(Times(Mass(Rows(p)[i]),SEE(Rows(p)[i],n),fl),10000.0,fl)
  ensures o.Done? ==> o.d.scrap_rule.scrap_input_share == Share(p,n)
  ensures o.Done? ==> (o.d.scrap_rule.applied <==> Share(p,n) > 0.0)
  ensures o.Done? ==> o.d.scrap_adjustment == (if Share(p,n) > 0.0 then -Fix(Times(Times(Raw(Rows(p),n,fl),if Share(p,n) < 1.0 then Share(p,n) else 1.0,fl),0.5,fl),10000.0,fl) else 0.0)
  ensures o.Done? ==> o.d.cumulative_see_per_tonne == Fix(Whole(fl(Raw(Rows(p),n,fl)+o.d.scrap_adjustment)),10000.0,fl)
  ensures o.Done? ==> o.d.cumulative_see_tco2e == Fix(Times(o.d.cumulative_see_per_tonne,Quantity(p),fl),1000.0,fl)
  ensures o.Done? ==> o.d.total_mass_fraction == Fix(Fraction(Rows(p),fl),10000.0,fl)
  ensures o.Done? ==> (o.d.data_quality_grade == "FRACTION_ERROR" <==> Abs(fl(Fraction(Rows(p),fl)-1.0)) >= fl(0.05))
  ensures o.Done? ==> (o.d.data_quality_grade == "MIXED_DEFAULT_ACTUAL" <==> Abs(fl(Fraction(Rows(p),fl)-1.0)) < fl(0.05) && HasDefault(Rows(p)))
  ensures o.Done? ==> (o.d.data_quality_grade == "ACTUAL_DATA" <==> Abs(fl(Fraction(Rows(p),fl)-1.0)) < fl(0.05) && !HasDefault(Rows(p)))
{
  if !Domain(p,n) { return Outside; }
  var rs:=Rows(p); var q:=Quantity(p);
  if |rs| == 0 { return DoneEmpty(Empty(0.0,[],0.0,"INCOMPLETE",q)); }
  var parts:=Parts(rs,n,fl);
  var raw:=Raw(rs,n,fl); var s:=Share(p,n);
  var credit:=Credit(raw,s,fl);
  var per:=Fix(Whole(fl(raw+credit)),10000.0,fl);
  var total:=Fix(Times(per,q,fl),1000.0,fl);
  var fraction:=Fraction(rs,fl);
  var ok:=Abs(fl(fraction-1.0)) < fl(0.05);
  var grade:=if !ok then "FRACTION_ERROR" else if HasDefault(rs) then "MIXED_DEFAULT_ACTUAL" else "ACTUAL_DATA";
  o:=Done(Out(total,per,parts,credit,grade,q,Fix(fraction,10000.0,fl),Scrap(s > 0.0,s)));
}
function Id(x: real): real { x }
lemma ExamplesFix()
  ensures Fix(0.015,100.0,Id) == 0.02 && Fix(-0.015,100.0,Id) == -0.02
  ensures Credit(2.0,0.0,Id) == 0.0 && Credit(2.0,1.0,Id) == -1.0 && Credit(2.0,2.0,Id) == -1.0
{
  reveal Mul();
  reveal Div();
}
lemma ExamplesFold()
  ensures Sum([1.0,2.0,-1.0],0,0.0,Id) == 2.0 && Whole(-1.0) == 0.0 && Whole(1.0) == 1.0
{
  assert Sum([1.0,2.0,-1.0],2,3.0,Id) == 2.0;
}

method AssertSpec(p: J, n: J -> Opt<real>, fl: real -> real)
{
  hide *;
  var o := TwinCompute(p, n, fl);
  assert o.Outside? <==> !Domain(p,n);
  assert !o.Outside? ==> (o.DoneEmpty? <==> |Rows(p)| == 0);
  assert o.DoneEmpty? ==> o.e.cumulative_see_tco2e == 0.0 && o.e.scrap_adjustment == 0.0 && |o.e.precursor_breakdown| == 0 && o.e.data_quality_grade == "INCOMPLETE" && o.e.quantity_tonnes == Quantity(p);
  assert o.Done? ==> o.d.quantity_tonnes == Quantity(p);
  assert o.Done? ==> |o.d.precursor_breakdown| == |Rows(p)|;
  assert o.Done? ==> forall i | 0 <= i < |o.d.precursor_breakdown| && i < |Rows(p)| :: o.d.precursor_breakdown[i].cn_code == FieldText(Rows(p)[i],"cn_code","");
  assert o.Done? ==> forall i | 0 <= i < |o.d.precursor_breakdown| && i < |Rows(p)| :: o.d.precursor_breakdown[i].source == FieldText(Rows(p)[i],"source","unknown");
  assert o.Done? ==> forall i | 0 <= i < |o.d.precursor_breakdown| && i < |Rows(p)| :: o.d.precursor_breakdown[i].mass_fraction == Mass(Rows(p)[i]);
  assert o.Done? ==> forall i | 0 <= i < |o.d.precursor_breakdown| && i < |Rows(p)| :: o.d.precursor_breakdown[i].see_tco2e_per_t == SEE(Rows(p)[i],n);
  assert o.Done? ==> forall i | 0 <= i < |o.d.precursor_breakdown| && i < |Rows(p)| :: o.d.precursor_breakdown[i].contribution_tco2e_per_t == Fix(Times(Mass(Rows(p)[i]),SEE(Rows(p)[i],n),fl),10000.0,fl);
  assert o.Done? ==> o.d.scrap_rule.scrap_input_share == Share(p,n);
  assert o.Done? ==> (o.d.scrap_rule.applied <==> Share(p,n) > 0.0);
  assert o.Done? ==> o.d.scrap_adjustment == (if Share(p,n) > 0.0 then -Fix(Times(Times(Raw(Rows(p),n,fl),if Share(p,n) < 1.0 then Share(p,n) else 1.0,fl),0.5,fl),10000.0,fl) else 0.0);
  assert o.Done? ==> o.d.cumulative_see_per_tonne == Fix(Whole(fl(Raw(Rows(p),n,fl)+o.d.scrap_adjustment)),10000.0,fl);
  assert o.Done? ==> o.d.cumulative_see_tco2e == Fix(Times(o.d.cumulative_see_per_tonne,Quantity(p),fl),1000.0,fl);
  assert o.Done? ==> o.d.total_mass_fraction == Fix(Fraction(Rows(p),fl),10000.0,fl);
  assert o.Done? ==> (o.d.data_quality_grade == "FRACTION_ERROR" <==> Abs(fl(Fraction(Rows(p),fl)-1.0)) >= fl(0.05));
  assert o.Done? ==> (o.d.data_quality_grade == "MIXED_DEFAULT_ACTUAL" <==> Abs(fl(Fraction(Rows(p),fl)-1.0)) < fl(0.05) && HasDefault(Rows(p)));
  assert o.Done? ==> (o.d.data_quality_grade == "ACTUAL_DATA" <==> Abs(fl(Fraction(Rows(p),fl)-1.0)) < fl(0.05) && !HasDefault(Rows(p)));
}
