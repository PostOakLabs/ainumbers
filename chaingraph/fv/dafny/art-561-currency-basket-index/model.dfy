datatype Opt<T> = Nil | Some(x: T)
// A JSON value. JU is JavaScript undefined (a missing key).
datatype J = JU | JN | JB(b: bool) | JNum(r: real) | JS(s: string) | JA(a: seq<J>) | JO(keys: seq<string>, v: map<string, J>)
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
function Name(x: J, trim: string -> string): Opt<string> { if x.JS? && |trim(x.s)| > 0 then Some(trim(x.s)) else Nil }
function Num(x: J): Opt<real> { if x.JNum? then Some(x.r) else Nil }
function Pos(x: J): Opt<real> { if x.JNum? && x.r > 0.0 then Some(x.r) else Nil }
function Mode(p: J, trim: string -> string): Opt<string> {
  var m := Name(Get(p,"mode"),trim);
  if m.Some? && (m.x == "fixed_amount_valuation" || m.x == "derive_amounts_from_target_weights") then m else Nil
}
function Comps(p: J): seq<J> { var c := Get(p,"components"); if c.JA? then c.a else [] }
datatype Comp = Comp(currency: Opt<string>, usd_rate: Opt<real>, fixed_amount: Opt<real>, target_weight: Opt<real>, rebase_usd_rate: Opt<real>)
function Norm(c: J, trim: string -> string): Comp {
  Comp(Name(Get(c,"currency"),trim), Pos(Get(c,"usd_rate")), Num(Get(c,"fixed_amount")), Num(Get(c,"target_weight")), Pos(Get(c,"rebase_usd_rate")))
}
predicate Huge(x: J) { x.JNum? && x.r != 0.0 && (Abs(x.r) > 1000000000000000000000000000000000000000000000000000000000000.0 || Abs(x.r) < 0.000000000000000000000000000000000000000000000000000000000001) }
predicate HugeComp(c: J) { Huge(Get(c,"usd_rate")) || Huge(Get(c,"fixed_amount")) || Huge(Get(c,"target_weight")) || Huge(Get(c,"rebase_usd_rate")) }
predicate TooExtreme(p: J) {
  Huge(Get(p,"index_value_at_rebase")) || Huge(Get(p,"prior_index_value")) || (Get(p,"amount_scale").JNum? && Get(p,"amount_scale").r >= 101.0) ||
  (exists i :: 0 <= i < |Comps(p)| && HugeComp(Comps(p)[i]))
}
// Number(x.toFixed(dp)): half away from zero on the exact value, then one rounding back to a double.
function Fix(x: real, d: real, fl: real -> real): real
  requires d > 0.0
{
  if Abs(x) >= 1000000000000000000000.0 then x else
  var v := fl((Abs(x) * d + 0.5).Floor as real / d);
  if x < 0.0 then -v else v
}
function Scale(p: J): int { var s := Get(p,"amount_scale"); if s.JNum? && s.r >= 0.0 then s.r.Floor else 0 }
function Pow10(n: nat, fl: real -> real): real { if n == 0 then 1.0 else fl(Pow10(n-1,fl) * 10.0) }
function AtRebase(p: J): real { var v := Pos(Get(p,"index_value_at_rebase")); if v.Some? then v.x else 1.0 }
function Cited(h: seq<J>, trim: string -> string): seq<string>
  decreases |h|
{
  if |h| == 0 then [] else Cited(h[..|h|-1],trim) + (var n := Name(h[|h|-1],trim); if n.Some? then [n.x] else [])
}
function Hashes(p: J): seq<J> { var h := Get(p,"parent_print_hashes"); if h.JA? then h.a else [] }
function WeightSum(cs: seq<Comp>, fl: real -> real): real
  decreases |cs|
{
  if |cs| == 0 then 0.0 else var a := WeightSum(cs[..|cs|-1],fl); var w := cs[|cs|-1].target_weight; if w.Some? then fl(a + w.x) else a
}
predicate Unpriced(cs: seq<Comp>) { exists i :: 0 <= i < |cs| && (cs[i].currency.Nil? || cs[i].usd_rate.Nil?) }
predicate Unfixed(cs: seq<Comp>) { exists i :: 0 <= i < |cs| && cs[i].fixed_amount.Nil? }
predicate Untargeted(cs: seq<Comp>) { exists i :: 0 <= i < |cs| && (cs[i].target_weight.Nil? || cs[i].rebase_usd_rate.Nil?) }
// The first structural fault, without the weight-sum test.
function Fault(mode: Opt<string>, basket: Opt<string>, date: Opt<string>, cs: seq<Comp>): Opt<string> {
  if mode.Nil? then Some("mode is required.")
  else if basket.Nil? then Some("basket_id is required.")
  else if date.Nil? then Some("as_of_date is required.")
  else if |cs| == 0 then Some("components must be a non-empty array.")
  else if Unpriced(cs) then Some("every component requires a currency and a positive usd_rate.")
  else if mode.x == "fixed_amount_valuation" && Unfixed(cs) then Some("fixed_amount_valuation requires a fixed_amount on every component.")
  else if mode.x == "derive_amounts_from_target_weights" && Untargeted(cs) then Some("derive_amounts_from_target_weights requires target_weight and rebase_usd_rate on every component.")
  else Nil
}
datatype Row = Row(currency: Opt<string>, fixed_amount: real, usd_rate: real, usd_contribution: real, live_weight_pct: Opt<real>, target_weight_pct: Opt<real>, drift_from_target_pct: Opt<real>)
function AmountOf(c: Comp, derive: bool, base: real, div: real, fl: real -> real): real {
  if derive then (if c.target_weight.Some? && c.rebase_usd_rate.Some? && c.rebase_usd_rate.x != 0.0 then fl(Div(fl(Mul(c.target_weight.x,base)),c.rebase_usd_rate.x)) else 0.0)
  else if c.fixed_amount.Some? && div != 0.0 then fl(Div(c.fixed_amount.x,div)) else 0.0
}
function Value(c: Comp, derive: bool, base: real, div: real, fl: real -> real): real {
  fl(Mul(AmountOf(c,derive,base,div,fl), if c.usd_rate.Some? then c.usd_rate.x else 0.0))
}
function Total(cs: seq<Comp>, derive: bool, base: real, div: real, fl: real -> real): real
  decreases |cs|
{
  if |cs| == 0 then 0.0 else fl(Total(cs[..|cs|-1],derive,base,div,fl) + Value(cs[|cs|-1],derive,base,div,fl))
}
function Live(v: real, total: real, fl: real -> real): Opt<real> { if total > 0.0 then Some(fl(Div(v,total))) else Nil }
function Drift(target: Opt<real>, live: Opt<real>, fl: real -> real): Opt<real> {
  if target.Some? && live.Some? then Some(fl(fl(live.x - target.x) * 100.0)) else Nil
}
function Value8(x: real, fl: real -> real): real { Fix(x,100000000.0,fl) }
function Pct6(x: real, fl: real -> real): real { Fix(x,1000000.0,fl) }
function Ten(x: real, fl: real -> real): real { Fix(x,10000000000.0,fl) }
function MakeRow(c: Comp, derive: bool, base: real, div: real, total: real, fl: real -> real): Row {
  var amt := AmountOf(c,derive,base,div,fl);
  var v := Value(c,derive,base,div,fl);
  var live := Live(v,total,fl);
  var d := Drift(c.target_weight,live,fl);
  Row(c.currency, Ten(amt,fl), Ten(if c.usd_rate.Some? then c.usd_rate.x else 0.0,fl), Value8(v,fl),
    if live.Some? then Some(Pct6(fl(live.x * 100.0),fl)) else Nil,
    if c.target_weight.Some? then Some(Pct6(fl(c.target_weight.x * 100.0),fl)) else Nil,
    if d.Some? then Some(Pct6(d.x,fl)) else Nil)
}
function Top(rows: seq<Row>): (k: nat)
  requires |rows| > 0
  decreases |rows|
  ensures k < |rows|
  ensures forall j :: 0 <= j < |rows| ==> rows[j].usd_contribution <= rows[k].usd_contribution
  ensures forall j :: 0 <= j < k ==> rows[j].usd_contribution < rows[k].usd_contribution
{
  if |rows| == 1 then 0 else
    var b := Top(rows[..|rows|-1]);
    if rows[|rows|-1].usd_contribution > rows[b].usd_contribution then |rows|-1 else b
}
function MaxDrift(rows: seq<Row>): (m: Opt<real>)
  decreases |rows|
  ensures m.Nil? <==> forall j :: 0 <= j < |rows| ==> rows[j].drift_from_target_pct.Nil?
  ensures m.Some? ==> forall j :: 0 <= j < |rows| && rows[j].drift_from_target_pct.Some? ==> Abs(rows[j].drift_from_target_pct.x) <= m.x
  ensures m.Some? ==> exists j :: 0 <= j < |rows| && rows[j].drift_from_target_pct.Some? && Abs(rows[j].drift_from_target_pct.x) == m.x
{
  if |rows| == 0 then Nil else
    var a := MaxDrift(rows[..|rows|-1]); var d := rows[|rows|-1].drift_from_target_pct;
    if d.Nil? then a else if a.Nil? || Abs(d.x) > a.x then Some(Abs(d.x)) else a
}
datatype Out = Out(basket_id: Opt<string>, as_of_date: Opt<string>, mode: Opt<string>, structural_error: Opt<string>, index_value: Opt<real>, components: seq<Row>,
  component_count: nat, dominant_contributor: Opt<string>, dominant_contribution_pct: Opt<real>, max_drift_from_target_pct: Opt<real>, basket_shift_pct: Opt<real>,
  target_weight_sum: Opt<real>, amount_scale: int, parent_print_hashes: seq<string>)
datatype Result = Outside | Done(d: Out)
function Normed(cs: seq<J>, trim: string -> string): seq<Comp> { seq(|cs|, i requires 0 <= i < |cs| => Norm(cs[i],trim)) }
lemma FaultFacts(all: seq<J>, trim: string -> string)
  ensures Unpriced(Normed(all,trim)) <==> exists i :: 0 <= i < |all| && (Name(Get(all[i],"currency"),trim).Nil? || !(Get(all[i],"usd_rate").JNum? && Get(all[i],"usd_rate").r > 0.0))
  ensures Unfixed(Normed(all,trim)) <==> exists i :: 0 <= i < |all| && !Get(all[i],"fixed_amount").JNum?
  ensures Untargeted(Normed(all,trim)) <==> exists i :: 0 <= i < |all| && (!Get(all[i],"target_weight").JNum? || !(Get(all[i],"rebase_usd_rate").JNum? && Get(all[i],"rebase_usd_rate").r > 0.0))
{
  var cs := Normed(all,trim);
  if Unpriced(cs) {
    var i :| 0 <= i < |cs| && (cs[i].currency.Nil? || cs[i].usd_rate.Nil?);
    assert cs[i] == Norm(all[i],trim);
    assert (Name(Get(all[i],"currency"),trim).Nil? || !(Get(all[i],"usd_rate").JNum? && Get(all[i],"usd_rate").r > 0.0));
  }
  if exists i :: 0 <= i < |all| && (Name(Get(all[i],"currency"),trim).Nil? || !(Get(all[i],"usd_rate").JNum? && Get(all[i],"usd_rate").r > 0.0)) {
    var i :| 0 <= i < |all| && (Name(Get(all[i],"currency"),trim).Nil? || !(Get(all[i],"usd_rate").JNum? && Get(all[i],"usd_rate").r > 0.0));
    assert cs[i] == Norm(all[i],trim);
  }
  if Unfixed(cs) {
    var i :| 0 <= i < |cs| && cs[i].fixed_amount.Nil?;
    assert cs[i] == Norm(all[i],trim);
    assert !Get(all[i],"fixed_amount").JNum?;
  }
  if exists i :: 0 <= i < |all| && !Get(all[i],"fixed_amount").JNum? {
    var i :| 0 <= i < |all| && !Get(all[i],"fixed_amount").JNum?;
    assert cs[i] == Norm(all[i],trim);
  }
  if Untargeted(cs) {
    var i :| 0 <= i < |cs| && (cs[i].target_weight.Nil? || cs[i].rebase_usd_rate.Nil?);
    assert cs[i] == Norm(all[i],trim);
    assert (!Get(all[i],"target_weight").JNum? || !(Get(all[i],"rebase_usd_rate").JNum? && Get(all[i],"rebase_usd_rate").r > 0.0));
  }
  if exists i :: 0 <= i < |all| && (!Get(all[i],"target_weight").JNum? || !(Get(all[i],"rebase_usd_rate").JNum? && Get(all[i],"rebase_usd_rate").r > 0.0)) {
    var i :| 0 <= i < |all| && (!Get(all[i],"target_weight").JNum? || !(Get(all[i],"rebase_usd_rate").JNum? && Get(all[i],"rebase_usd_rate").r > 0.0));
    assert cs[i] == Norm(all[i],trim);
  }
}
method Screen(p: J, trim: string -> string, show: real -> string, fl: real -> real) returns (mode: Opt<string>, basket: Opt<string>, date: Opt<string>, error: Opt<string>, weights: Opt<real>)
  ensures basket == Name(Get(p,"basket_id"),trim) && date == Name(Get(p,"as_of_date"),trim)
  ensures mode.Some? <==> Name(Get(p,"mode"),trim) == Some("fixed_amount_valuation") || Name(Get(p,"mode"),trim) == Some("derive_amounts_from_target_weights")
  ensures mode.Some? ==> mode == Name(Get(p,"mode"),trim)
  ensures mode.Nil? ==> error == Some("mode is required.")
  ensures mode.Some? && basket.Nil? ==> error == Some("basket_id is required.")
  ensures mode.Some? && basket.Some? && date.Nil? ==> error == Some("as_of_date is required.")
  ensures mode.Some? && basket.Some? && date.Some? && |Comps(p)| == 0 ==> error == Some("components must be a non-empty array.")
  ensures mode.Some? && basket.Some? && date.Some? && |Comps(p)| > 0 && (exists i :: 0 <= i < |Comps(p)| && (Name(Get(Comps(p)[i],"currency"),trim).Nil? || !(Get(Comps(p)[i],"usd_rate").JNum? && Get(Comps(p)[i],"usd_rate").r > 0.0))) ==> error == Some("every component requires a currency and a positive usd_rate.")
  ensures mode.Some? && basket.Some? && date.Some? && |Comps(p)| > 0 && !(exists i :: 0 <= i < |Comps(p)| && (Name(Get(Comps(p)[i],"currency"),trim).Nil? || !(Get(Comps(p)[i],"usd_rate").JNum? && Get(Comps(p)[i],"usd_rate").r > 0.0))) && mode == Some("fixed_amount_valuation") && (exists i :: 0 <= i < |Comps(p)| && !Get(Comps(p)[i],"fixed_amount").JNum?) ==> error == Some("fixed_amount_valuation requires a fixed_amount on every component.")
  ensures mode.Some? && basket.Some? && date.Some? && |Comps(p)| > 0 && !(exists i :: 0 <= i < |Comps(p)| && (Name(Get(Comps(p)[i],"currency"),trim).Nil? || !(Get(Comps(p)[i],"usd_rate").JNum? && Get(Comps(p)[i],"usd_rate").r > 0.0))) && mode == Some("derive_amounts_from_target_weights") && (exists i :: 0 <= i < |Comps(p)| && (!Get(Comps(p)[i],"target_weight").JNum? || !(Get(Comps(p)[i],"rebase_usd_rate").JNum? && Get(Comps(p)[i],"rebase_usd_rate").r > 0.0))) ==> error == Some("derive_amounts_from_target_weights requires target_weight and rebase_usd_rate on every component.")
  ensures mode.Some? && basket.Some? && date.Some? && |Comps(p)| > 0 && !(exists i :: 0 <= i < |Comps(p)| && (Name(Get(Comps(p)[i],"currency"),trim).Nil? || !(Get(Comps(p)[i],"usd_rate").JNum? && Get(Comps(p)[i],"usd_rate").r > 0.0))) && mode == Some("fixed_amount_valuation") && !(exists i :: 0 <= i < |Comps(p)| && !Get(Comps(p)[i],"fixed_amount").JNum?) ==> error == Nil
  ensures weights == (if (Fault(mode,basket,date,Normed(Comps(p),trim)).Nil? && mode == Some("derive_amounts_from_target_weights")) then Some(Pct6(WeightSum(Normed(Comps(p),trim),fl),fl)) else Nil)
  ensures (Fault(mode,basket,date,Normed(Comps(p),trim)).Nil? && mode == Some("derive_amounts_from_target_weights")) && weights.Some? && Abs(fl(weights.x - 1.0)) > fl(0.001) ==> error == Some("target weights must sum to 1 within 0.001; supplied sum is " + show(weights.x) + ".")
  ensures (Fault(mode,basket,date,Normed(Comps(p),trim)).Nil? && mode == Some("derive_amounts_from_target_weights")) && weights.Some? && Abs(fl(weights.x - 1.0)) <= fl(0.001) ==> error == Nil
{
  mode := Mode(p,trim);
  basket := Name(Get(p,"basket_id"),trim);
  date := Name(Get(p,"as_of_date"),trim);
  var all := Comps(p);
  var cs := Normed(all,trim);
  var fault := Fault(mode,basket,date,cs);
  FaultFacts(all,trim);
  weights := Nil;
  error := fault;
  if fault.Nil? && mode == Some("derive_amounts_from_target_weights") {
    var w := Pct6(WeightSum(cs,fl),fl);
    weights := Some(w);
    if Abs(fl(w - 1.0)) > fl(0.001) {
      error := Some("target weights must sum to 1 within 0.001; supplied sum is " + show(w) + ".");
    }
  }
}
method TwinCompute(p: J, trim: string -> string, show: real -> string, fl: real -> real) returns (o: Result)
  ensures o.Outside? <==> TooExtreme(p)
  ensures o.Done? ==> (o.d.basket_id == Name(Get(p,"basket_id"),trim) && o.d.as_of_date == Name(Get(p,"as_of_date"),trim))
  ensures o.Done? ==> (o.d.mode.Some? <==> Name(Get(p,"mode"),trim) == Some("fixed_amount_valuation") || Name(Get(p,"mode"),trim) == Some("derive_amounts_from_target_weights"))
  ensures o.Done? ==> (o.d.mode.Some? ==> o.d.mode == Name(Get(p,"mode"),trim))
  ensures o.Done? ==> (o.d.mode.Nil? ==> o.d.structural_error == Some("mode is required."))
  ensures o.Done? ==> (o.d.mode.Some? && o.d.basket_id.Nil? ==> o.d.structural_error == Some("basket_id is required."))
  ensures o.Done? ==> (o.d.mode.Some? && o.d.basket_id.Some? && o.d.as_of_date.Nil? ==> o.d.structural_error == Some("as_of_date is required."))
  ensures o.Done? ==> (o.d.mode.Some? && o.d.basket_id.Some? && o.d.as_of_date.Some? && |Comps(p)| == 0 ==> o.d.structural_error == Some("components must be a non-empty array."))
  ensures o.Done? ==> (o.d.mode.Some? && o.d.basket_id.Some? && o.d.as_of_date.Some? && |Comps(p)| > 0 && (exists i :: 0 <= i < |Comps(p)| && (Name(Get(Comps(p)[i],"currency"),trim).Nil? || !(Get(Comps(p)[i],"usd_rate").JNum? && Get(Comps(p)[i],"usd_rate").r > 0.0))) ==> o.d.structural_error == Some("every component requires a currency and a positive usd_rate."))
  ensures o.Done? ==> (o.d.mode.Some? && o.d.basket_id.Some? && o.d.as_of_date.Some? && |Comps(p)| > 0 && !(exists i :: 0 <= i < |Comps(p)| && (Name(Get(Comps(p)[i],"currency"),trim).Nil? || !(Get(Comps(p)[i],"usd_rate").JNum? && Get(Comps(p)[i],"usd_rate").r > 0.0))) && o.d.mode == Some("fixed_amount_valuation") && (exists i :: 0 <= i < |Comps(p)| && !Get(Comps(p)[i],"fixed_amount").JNum?) ==> o.d.structural_error == Some("fixed_amount_valuation requires a fixed_amount on every component."))
  ensures o.Done? ==> (o.d.mode.Some? && o.d.basket_id.Some? && o.d.as_of_date.Some? && |Comps(p)| > 0 && !(exists i :: 0 <= i < |Comps(p)| && (Name(Get(Comps(p)[i],"currency"),trim).Nil? || !(Get(Comps(p)[i],"usd_rate").JNum? && Get(Comps(p)[i],"usd_rate").r > 0.0))) && o.d.mode == Some("derive_amounts_from_target_weights") && (exists i :: 0 <= i < |Comps(p)| && (!Get(Comps(p)[i],"target_weight").JNum? || !(Get(Comps(p)[i],"rebase_usd_rate").JNum? && Get(Comps(p)[i],"rebase_usd_rate").r > 0.0))) ==> o.d.structural_error == Some("derive_amounts_from_target_weights requires target_weight and rebase_usd_rate on every component."))
  ensures o.Done? ==> (o.d.mode.Some? && o.d.basket_id.Some? && o.d.as_of_date.Some? && |Comps(p)| > 0 && !(exists i :: 0 <= i < |Comps(p)| && (Name(Get(Comps(p)[i],"currency"),trim).Nil? || !(Get(Comps(p)[i],"usd_rate").JNum? && Get(Comps(p)[i],"usd_rate").r > 0.0))) && o.d.mode == Some("fixed_amount_valuation") && !(exists i :: 0 <= i < |Comps(p)| && !Get(Comps(p)[i],"fixed_amount").JNum?) ==> o.d.structural_error == Nil)
  ensures o.Done? ==> (o.d.target_weight_sum == (if (Fault(o.d.mode,o.d.basket_id,o.d.as_of_date,Normed(Comps(p),trim)).Nil? && o.d.mode == Some("derive_amounts_from_target_weights")) then Some(Pct6(WeightSum(Normed(Comps(p),trim),fl),fl)) else Nil))
  ensures o.Done? ==> ((Fault(o.d.mode,o.d.basket_id,o.d.as_of_date,Normed(Comps(p),trim)).Nil? && o.d.mode == Some("derive_amounts_from_target_weights")) && o.d.target_weight_sum.Some? && Abs(fl(o.d.target_weight_sum.x - 1.0)) > fl(0.001) ==> o.d.structural_error == Some("target weights must sum to 1 within 0.001; supplied sum is " + show(o.d.target_weight_sum.x) + "."))
  ensures o.Done? ==> ((Fault(o.d.mode,o.d.basket_id,o.d.as_of_date,Normed(Comps(p),trim)).Nil? && o.d.mode == Some("derive_amounts_from_target_weights")) && o.d.target_weight_sum.Some? && Abs(fl(o.d.target_weight_sum.x - 1.0)) <= fl(0.001) ==> o.d.structural_error == Nil)
  ensures o.Done? ==> (o.d.amount_scale == (if Get(p,"amount_scale").JNum? && Get(p,"amount_scale").r >= 0.0 then Get(p,"amount_scale").r.Floor else 0))
  ensures o.Done? ==> (o.d.parent_print_hashes == Cited(Hashes(p),trim))
  ensures o.Done? ==> (o.d.structural_error.Some? ==> o.d.index_value == Nil && o.d.components == [] && o.d.dominant_contributor == Nil && o.d.dominant_contribution_pct == Nil && o.d.max_drift_from_target_pct == Nil && o.d.basket_shift_pct == Nil)
  ensures o.Done? ==> (o.d.component_count == |o.d.components|)
  ensures o.Done? ==> (o.d.structural_error.Nil? ==> o.d.index_value == Some(Value8(Total(Normed(Comps(p),trim),(o.d.mode == Some("derive_amounts_from_target_weights")),AtRebase(p),Pow10(if Scale(p) >= 0 then Scale(p) else 0,fl),fl),fl)))
  ensures o.Done? ==> (o.d.structural_error.Nil? ==> |o.d.components| == |Comps(p)|)
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.components| && i < |Comps(p)| ==> o.d.components[i].currency == Name(Get(Comps(p)[i],"currency"),trim))
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.components| && i < |Comps(p)| ==> o.d.components[i].fixed_amount == Ten(AmountOf(Norm(Comps(p)[i],trim),(o.d.mode == Some("derive_amounts_from_target_weights")),AtRebase(p),Pow10(if Scale(p) >= 0 then Scale(p) else 0,fl),fl),fl))
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.components| && i < |Comps(p)| ==> Norm(Comps(p)[i],trim).usd_rate.Some? ==> o.d.components[i].usd_rate == Ten(Get(Comps(p)[i],"usd_rate").r,fl))
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.components| && i < |Comps(p)| ==> o.d.components[i].usd_contribution == Value8(Value(Norm(Comps(p)[i],trim),(o.d.mode == Some("derive_amounts_from_target_weights")),AtRebase(p),Pow10(if Scale(p) >= 0 then Scale(p) else 0,fl),fl),fl))
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.components| && i < |Comps(p)| ==> o.d.components[i].live_weight_pct == (if Total(Normed(Comps(p),trim),(o.d.mode == Some("derive_amounts_from_target_weights")),AtRebase(p),Pow10(if Scale(p) >= 0 then Scale(p) else 0,fl),fl) > 0.0 then Some(Pct6(fl(fl(Div(Value(Norm(Comps(p)[i],trim),(o.d.mode == Some("derive_amounts_from_target_weights")),AtRebase(p),Pow10(if Scale(p) >= 0 then Scale(p) else 0,fl),fl),Total(Normed(Comps(p),trim),(o.d.mode == Some("derive_amounts_from_target_weights")),AtRebase(p),Pow10(if Scale(p) >= 0 then Scale(p) else 0,fl),fl))) * 100.0),fl)) else Nil))
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.components| && i < |Comps(p)| ==> o.d.components[i].target_weight_pct == (if Get(Comps(p)[i],"target_weight").JNum? then Some(Pct6(fl(Get(Comps(p)[i],"target_weight").r * 100.0),fl)) else Nil))
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.components| && i < |Comps(p)| ==> o.d.components[i].drift_from_target_pct == (if Get(Comps(p)[i],"target_weight").JNum? && Total(Normed(Comps(p),trim),(o.d.mode == Some("derive_amounts_from_target_weights")),AtRebase(p),Pow10(if Scale(p) >= 0 then Scale(p) else 0,fl),fl) > 0.0 then Some(Pct6(fl(fl(fl(Div(Value(Norm(Comps(p)[i],trim),(o.d.mode == Some("derive_amounts_from_target_weights")),AtRebase(p),Pow10(if Scale(p) >= 0 then Scale(p) else 0,fl),fl),Total(Normed(Comps(p),trim),(o.d.mode == Some("derive_amounts_from_target_weights")),AtRebase(p),Pow10(if Scale(p) >= 0 then Scale(p) else 0,fl),fl))) - Get(Comps(p)[i],"target_weight").r) * 100.0),fl)) else Nil))
  ensures o.Done? ==> (|o.d.components| > 0 ==> exists k :: 0 <= k < |o.d.components| && o.d.dominant_contributor == o.d.components[k].currency && o.d.dominant_contribution_pct == o.d.components[k].live_weight_pct && (forall j :: 0 <= j < |o.d.components| ==> o.d.components[j].usd_contribution <= o.d.components[k].usd_contribution) && (forall j :: 0 <= j < k ==> o.d.components[j].usd_contribution < o.d.components[k].usd_contribution))
  ensures o.Done? ==> (o.d.max_drift_from_target_pct.Nil? <==> forall j :: 0 <= j < |o.d.components| ==> o.d.components[j].drift_from_target_pct.Nil?)
  ensures o.Done? ==> (o.d.max_drift_from_target_pct.Some? ==> exists k :: 0 <= k < |o.d.components| && o.d.components[k].drift_from_target_pct.Some? && o.d.max_drift_from_target_pct == Some(Pct6(Abs(o.d.components[k].drift_from_target_pct.x),fl)) && (forall j :: 0 <= j < |o.d.components| && o.d.components[j].drift_from_target_pct.Some? ==> Abs(o.d.components[j].drift_from_target_pct.x) <= Abs(o.d.components[k].drift_from_target_pct.x)))
  ensures o.Done? ==> (o.d.basket_shift_pct == (if o.d.structural_error.Nil? && Get(p,"prior_index_value").JNum? && Get(p,"prior_index_value").r > 0.0 then Some(Pct6(fl(fl(Div(fl(Total(Normed(Comps(p),trim),(o.d.mode == Some("derive_amounts_from_target_weights")),AtRebase(p),Pow10(if Scale(p) >= 0 then Scale(p) else 0,fl),fl) - Get(p,"prior_index_value").r),Get(p,"prior_index_value").r)) * 100.0),fl)) else Nil))
{
  hide *;
  reveal Scale; reveal Comps; reveal Normed; reveal Hashes; reveal Pos;
  if TooExtreme(p) { return Outside; }
  var mode, basket, date, error, weights := Screen(p,trim,show,fl);
  var scale := Scale(p);
  var cs := Normed(Comps(p),trim);
  var index: Opt<real> := Nil;
  var rows: seq<Row> := [];
  var dom: Opt<string> := Nil;
  var domPct: Opt<real> := Nil;
  var drift: Opt<real> := Nil;
  var shift: Opt<real> := Nil;
  if error.Nil? {
    index, rows, shift := Valuation(p, trim, cs, mode == Some("derive_amounts_from_target_weights"), Pow10(if scale >= 0 then scale else 0,fl), fl);
  }
  dom, domPct, drift := Pick(rows,fl);
  o := Done(Out(basket, date, mode, error, index, rows, |rows|, dom, domPct, drift, shift, weights, scale, Cited(Hashes(p),trim)));
}
lemma RowFacts(p: J, x: J, trim: string -> string, derive: bool, div: real, total: real, fl: real -> real)
  ensures MakeRow(Norm(x,trim),derive,AtRebase(p),div,total,fl).currency == Name(Get(x,"currency"),trim)
  ensures MakeRow(Norm(x,trim),derive,AtRebase(p),div,total,fl).fixed_amount == Ten(AmountOf(Norm(x,trim),derive,AtRebase(p),div,fl),fl)
  ensures Norm(x,trim).usd_rate.Some? ==> MakeRow(Norm(x,trim),derive,AtRebase(p),div,total,fl).usd_rate == Ten(Get(x,"usd_rate").r,fl)
  ensures MakeRow(Norm(x,trim),derive,AtRebase(p),div,total,fl).usd_contribution == Value8(Value(Norm(x,trim),derive,AtRebase(p),div,fl),fl)
  ensures MakeRow(Norm(x,trim),derive,AtRebase(p),div,total,fl).live_weight_pct == (if total > 0.0 then Some(Pct6(fl(fl(Div(Value(Norm(x,trim),derive,AtRebase(p),div,fl),total)) * 100.0),fl)) else Nil)
  ensures MakeRow(Norm(x,trim),derive,AtRebase(p),div,total,fl).target_weight_pct == (if Get(x,"target_weight").JNum? then Some(Pct6(fl(Get(x,"target_weight").r * 100.0),fl)) else Nil)
  ensures MakeRow(Norm(x,trim),derive,AtRebase(p),div,total,fl).drift_from_target_pct == (if Get(x,"target_weight").JNum? && total > 0.0 then Some(Pct6(fl(fl(fl(Div(Value(Norm(x,trim),derive,AtRebase(p),div,fl),total)) - Get(x,"target_weight").r) * 100.0),fl)) else Nil)
{
}
method Valuation(p: J, trim: string -> string, cs: seq<Comp>, derive: bool, div: real, fl: real -> real) returns (index: Opt<real>, rows: seq<Row>, shift: Opt<real>)
  requires cs == Normed(Comps(p),trim)
  ensures index == Some(Value8(Total(cs,derive,AtRebase(p),div,fl),fl))
  ensures |rows| == |cs|
  ensures forall i :: 0 <= i < |rows| ==> rows[i] == MakeRow(cs[i],derive,AtRebase(p),div,Total(cs,derive,AtRebase(p),div,fl),fl)
  ensures shift == (var prior := Pos(Get(p,"prior_index_value")); if prior.Some? then Some(Pct6(fl(fl(Div(fl(Total(cs,derive,AtRebase(p),div,fl) - prior.x),prior.x)) * 100.0),fl)) else Nil)
  ensures forall i :: 0 <= i < |rows| && i < |Comps(p)| ==> rows[i].currency == Name(Get(Comps(p)[i],"currency"),trim)
  ensures forall i :: 0 <= i < |rows| && i < |Comps(p)| ==> rows[i].fixed_amount == Ten(AmountOf(Norm(Comps(p)[i],trim),derive,AtRebase(p),div,fl),fl)
  ensures forall i :: 0 <= i < |rows| && i < |Comps(p)| ==> Norm(Comps(p)[i],trim).usd_rate.Some? ==> rows[i].usd_rate == Ten(Get(Comps(p)[i],"usd_rate").r,fl)
  ensures forall i :: 0 <= i < |rows| && i < |Comps(p)| ==> rows[i].usd_contribution == Value8(Value(Norm(Comps(p)[i],trim),derive,AtRebase(p),div,fl),fl)
  ensures forall i :: 0 <= i < |rows| && i < |Comps(p)| ==> rows[i].live_weight_pct == (if Total(Normed(Comps(p),trim),derive,AtRebase(p),div,fl) > 0.0 then Some(Pct6(fl(fl(Div(Value(Norm(Comps(p)[i],trim),derive,AtRebase(p),div,fl),Total(Normed(Comps(p),trim),derive,AtRebase(p),div,fl))) * 100.0),fl)) else Nil)
  ensures forall i :: 0 <= i < |rows| && i < |Comps(p)| ==> rows[i].target_weight_pct == (if Get(Comps(p)[i],"target_weight").JNum? then Some(Pct6(fl(Get(Comps(p)[i],"target_weight").r * 100.0),fl)) else Nil)
  ensures forall i :: 0 <= i < |rows| && i < |Comps(p)| ==> rows[i].drift_from_target_pct == (if Get(Comps(p)[i],"target_weight").JNum? && Total(Normed(Comps(p),trim),derive,AtRebase(p),div,fl) > 0.0 then Some(Pct6(fl(fl(fl(Div(Value(Norm(Comps(p)[i],trim),derive,AtRebase(p),div,fl),Total(Normed(Comps(p),trim),derive,AtRebase(p),div,fl))) - Get(Comps(p)[i],"target_weight").r) * 100.0),fl)) else Nil)
{
  hide *;
  reveal Pos; reveal Normed; reveal Comps;
  var base := AtRebase(p);
  var total := Total(cs,derive,base,div,fl);
  index := Some(Value8(total,fl));
  rows := seq(|cs|, i requires 0 <= i < |cs| => MakeRow(cs[i],derive,base,div,total,fl));
  var prior := Pos(Get(p,"prior_index_value"));
  shift := if prior.Some? then Some(Pct6(fl(fl(Div(fl(total - prior.x),prior.x)) * 100.0),fl)) else Nil;
  forall i | 0 <= i < |cs|
  {
    RowFacts(p,Comps(p)[i],trim,derive,div,total,fl);
  }
}
method Pick(rows: seq<Row>, fl: real -> real) returns (dom: Opt<string>, domPct: Opt<real>, drift: Opt<real>)
  ensures |rows| == 0 ==> dom == Nil && domPct == Nil
  ensures |rows| > 0 ==> exists k :: 0 <= k < |rows| && dom == rows[k].currency && domPct == rows[k].live_weight_pct && (forall j :: 0 <= j < |rows| ==> rows[j].usd_contribution <= rows[k].usd_contribution) && (forall j :: 0 <= j < k ==> rows[j].usd_contribution < rows[k].usd_contribution)
  ensures drift.Nil? <==> forall j :: 0 <= j < |rows| ==> rows[j].drift_from_target_pct.Nil?
  ensures drift.Some? ==> exists k :: 0 <= k < |rows| && rows[k].drift_from_target_pct.Some? && drift == Some(Pct6(Abs(rows[k].drift_from_target_pct.x),fl)) && (forall j :: 0 <= j < |rows| && rows[j].drift_from_target_pct.Some? ==> Abs(rows[j].drift_from_target_pct.x) <= Abs(rows[k].drift_from_target_pct.x))
{
  dom := Nil; domPct := Nil; drift := Nil;
  if |rows| > 0 {
    var k := Top(rows);
    dom := rows[k].currency;
    domPct := rows[k].live_weight_pct;
  }
  var m := MaxDrift(rows);
  if m.Some? { drift := Some(Pct6(m.x,fl)); }
}
lemma ExampleRounding()
  ensures Fix(1.005,100.0,x => x) == 1.01 && Fix(-1.005,100.0,x => x) == -1.01
  ensures Value8(0.000000005,x => x) == 0.00000001 && Pct6(0.0000005,x => x) == 0.000001 && Ten(0.00000000005,x => x) == 0.0000000001
  ensures Pow10(2,x => x) == 100.0
{
  assert Pow10(0,x => x) == 1.0;
  assert Pow10(1,x => x) == 10.0;
}
lemma ExampleLists()
  ensures Cited([JS("a"),JS(""),JNum(1.0)],s => s) == ["a"]
  ensures WeightSum([Comp(Nil,Nil,Nil,Some(0.5),Nil),Comp(Nil,Nil,Nil,Some(0.25),Nil)],x => x) == 0.75
  ensures Total([Comp(Nil,Some(2.0),Some(6.0),Nil,Nil),Comp(Nil,Some(1.0),Some(4.0),Nil,Nil)],false,1.0,2.0,x => x) == 8.0
{
  var h := [JS("a"),JS(""),JNum(1.0)];
  assert h[..2][..1] == h[..1];
  assert h[..1][..0] == [];
  assert Cited(h[..1],s => s) == ["a"];
  assert Cited(h[..2],s => s) == ["a"];
  var w := [Comp(Nil,Nil,Nil,Some(0.5),Nil),Comp(Nil,Nil,Nil,Some(0.25),Nil)];
  assert w[..1][..0] == [];
  assert WeightSum(w[..1],x => x) == 0.5;
  var t := [Comp(Nil,Some(2.0),Some(6.0),Nil,Nil),Comp(Nil,Some(1.0),Some(4.0),Nil,Nil)];
  assert t[..1][..0] == [];
  reveal Mul();
  reveal Div();
  assert Value(t[0],false,1.0,2.0,x => x) == 6.0;
  assert Value(t[1],false,1.0,2.0,x => x) == 2.0;
  assert Total(t[..1],false,1.0,2.0,x => x) == 6.0;
}

method AssertSpec(p: J, trim: string -> string, show: real -> string, fl: real -> real)
{
  hide *;
  var o := TwinCompute(p, trim, show, fl);
  assert o.Outside? <==> TooExtreme(p);
  assert o.Done? ==> (o.d.basket_id == Name(Get(p,"basket_id"),trim) && o.d.as_of_date == Name(Get(p,"as_of_date"),trim));
  assert o.Done? ==> (o.d.mode.Some? <==> Name(Get(p,"mode"),trim) == Some("fixed_amount_valuation") || Name(Get(p,"mode"),trim) == Some("derive_amounts_from_target_weights"));
  assert o.Done? ==> (o.d.mode.Some? ==> o.d.mode == Name(Get(p,"mode"),trim));
  assert o.Done? ==> (o.d.mode.Nil? ==> o.d.structural_error == Some("mode is required."));
  assert o.Done? ==> (o.d.mode.Some? && o.d.basket_id.Nil? ==> o.d.structural_error == Some("basket_id is required."));
  assert o.Done? ==> (o.d.mode.Some? && o.d.basket_id.Some? && o.d.as_of_date.Nil? ==> o.d.structural_error == Some("as_of_date is required."));
  assert o.Done? ==> (o.d.mode.Some? && o.d.basket_id.Some? && o.d.as_of_date.Some? && |Comps(p)| == 0 ==> o.d.structural_error == Some("components must be a non-empty array."));
  assert o.Done? ==> (o.d.mode.Some? && o.d.basket_id.Some? && o.d.as_of_date.Some? && |Comps(p)| > 0 && (exists i :: 0 <= i < |Comps(p)| && (Name(Get(Comps(p)[i],"currency"),trim).Nil? || !(Get(Comps(p)[i],"usd_rate").JNum? && Get(Comps(p)[i],"usd_rate").r > 0.0))) ==> o.d.structural_error == Some("every component requires a currency and a positive usd_rate."));
  assert o.Done? ==> (o.d.mode.Some? && o.d.basket_id.Some? && o.d.as_of_date.Some? && |Comps(p)| > 0 && !(exists i :: 0 <= i < |Comps(p)| && (Name(Get(Comps(p)[i],"currency"),trim).Nil? || !(Get(Comps(p)[i],"usd_rate").JNum? && Get(Comps(p)[i],"usd_rate").r > 0.0))) && o.d.mode == Some("fixed_amount_valuation") && (exists i :: 0 <= i < |Comps(p)| && !Get(Comps(p)[i],"fixed_amount").JNum?) ==> o.d.structural_error == Some("fixed_amount_valuation requires a fixed_amount on every component."));
  assert o.Done? ==> (o.d.mode.Some? && o.d.basket_id.Some? && o.d.as_of_date.Some? && |Comps(p)| > 0 && !(exists i :: 0 <= i < |Comps(p)| && (Name(Get(Comps(p)[i],"currency"),trim).Nil? || !(Get(Comps(p)[i],"usd_rate").JNum? && Get(Comps(p)[i],"usd_rate").r > 0.0))) && o.d.mode == Some("derive_amounts_from_target_weights") && (exists i :: 0 <= i < |Comps(p)| && (!Get(Comps(p)[i],"target_weight").JNum? || !(Get(Comps(p)[i],"rebase_usd_rate").JNum? && Get(Comps(p)[i],"rebase_usd_rate").r > 0.0))) ==> o.d.structural_error == Some("derive_amounts_from_target_weights requires target_weight and rebase_usd_rate on every component."));
  assert o.Done? ==> (o.d.mode.Some? && o.d.basket_id.Some? && o.d.as_of_date.Some? && |Comps(p)| > 0 && !(exists i :: 0 <= i < |Comps(p)| && (Name(Get(Comps(p)[i],"currency"),trim).Nil? || !(Get(Comps(p)[i],"usd_rate").JNum? && Get(Comps(p)[i],"usd_rate").r > 0.0))) && o.d.mode == Some("fixed_amount_valuation") && !(exists i :: 0 <= i < |Comps(p)| && !Get(Comps(p)[i],"fixed_amount").JNum?) ==> o.d.structural_error == Nil);
  assert o.Done? ==> (o.d.target_weight_sum == (if (Fault(o.d.mode,o.d.basket_id,o.d.as_of_date,Normed(Comps(p),trim)).Nil? && o.d.mode == Some("derive_amounts_from_target_weights")) then Some(Pct6(WeightSum(Normed(Comps(p),trim),fl),fl)) else Nil));
  assert o.Done? ==> ((Fault(o.d.mode,o.d.basket_id,o.d.as_of_date,Normed(Comps(p),trim)).Nil? && o.d.mode == Some("derive_amounts_from_target_weights")) && o.d.target_weight_sum.Some? && Abs(fl(o.d.target_weight_sum.x - 1.0)) > fl(0.001) ==> o.d.structural_error == Some("target weights must sum to 1 within 0.001; supplied sum is " + show(o.d.target_weight_sum.x) + "."));
  assert o.Done? ==> ((Fault(o.d.mode,o.d.basket_id,o.d.as_of_date,Normed(Comps(p),trim)).Nil? && o.d.mode == Some("derive_amounts_from_target_weights")) && o.d.target_weight_sum.Some? && Abs(fl(o.d.target_weight_sum.x - 1.0)) <= fl(0.001) ==> o.d.structural_error == Nil);
  assert o.Done? ==> (o.d.amount_scale == (if Get(p,"amount_scale").JNum? && Get(p,"amount_scale").r >= 0.0 then Get(p,"amount_scale").r.Floor else 0));
  assert o.Done? ==> (o.d.parent_print_hashes == Cited(Hashes(p),trim));
  assert o.Done? ==> (o.d.structural_error.Some? ==> o.d.index_value == Nil && o.d.components == [] && o.d.dominant_contributor == Nil && o.d.dominant_contribution_pct == Nil && o.d.max_drift_from_target_pct == Nil && o.d.basket_shift_pct == Nil);
  assert o.Done? ==> (o.d.component_count == |o.d.components|);
  assert o.Done? ==> (o.d.structural_error.Nil? ==> o.d.index_value == Some(Value8(Total(Normed(Comps(p),trim),(o.d.mode == Some("derive_amounts_from_target_weights")),AtRebase(p),Pow10(if Scale(p) >= 0 then Scale(p) else 0,fl),fl),fl)));
  assert o.Done? ==> (o.d.structural_error.Nil? ==> |o.d.components| == |Comps(p)|);
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.components| && i < |Comps(p)| ==> o.d.components[i].currency == Name(Get(Comps(p)[i],"currency"),trim));
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.components| && i < |Comps(p)| ==> o.d.components[i].fixed_amount == Ten(AmountOf(Norm(Comps(p)[i],trim),(o.d.mode == Some("derive_amounts_from_target_weights")),AtRebase(p),Pow10(if Scale(p) >= 0 then Scale(p) else 0,fl),fl),fl));
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.components| && i < |Comps(p)| ==> Norm(Comps(p)[i],trim).usd_rate.Some? ==> o.d.components[i].usd_rate == Ten(Get(Comps(p)[i],"usd_rate").r,fl));
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.components| && i < |Comps(p)| ==> o.d.components[i].usd_contribution == Value8(Value(Norm(Comps(p)[i],trim),(o.d.mode == Some("derive_amounts_from_target_weights")),AtRebase(p),Pow10(if Scale(p) >= 0 then Scale(p) else 0,fl),fl),fl));
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.components| && i < |Comps(p)| ==> o.d.components[i].live_weight_pct == (if Total(Normed(Comps(p),trim),(o.d.mode == Some("derive_amounts_from_target_weights")),AtRebase(p),Pow10(if Scale(p) >= 0 then Scale(p) else 0,fl),fl) > 0.0 then Some(Pct6(fl(fl(Div(Value(Norm(Comps(p)[i],trim),(o.d.mode == Some("derive_amounts_from_target_weights")),AtRebase(p),Pow10(if Scale(p) >= 0 then Scale(p) else 0,fl),fl),Total(Normed(Comps(p),trim),(o.d.mode == Some("derive_amounts_from_target_weights")),AtRebase(p),Pow10(if Scale(p) >= 0 then Scale(p) else 0,fl),fl))) * 100.0),fl)) else Nil));
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.components| && i < |Comps(p)| ==> o.d.components[i].target_weight_pct == (if Get(Comps(p)[i],"target_weight").JNum? then Some(Pct6(fl(Get(Comps(p)[i],"target_weight").r * 100.0),fl)) else Nil));
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.components| && i < |Comps(p)| ==> o.d.components[i].drift_from_target_pct == (if Get(Comps(p)[i],"target_weight").JNum? && Total(Normed(Comps(p),trim),(o.d.mode == Some("derive_amounts_from_target_weights")),AtRebase(p),Pow10(if Scale(p) >= 0 then Scale(p) else 0,fl),fl) > 0.0 then Some(Pct6(fl(fl(fl(Div(Value(Norm(Comps(p)[i],trim),(o.d.mode == Some("derive_amounts_from_target_weights")),AtRebase(p),Pow10(if Scale(p) >= 0 then Scale(p) else 0,fl),fl),Total(Normed(Comps(p),trim),(o.d.mode == Some("derive_amounts_from_target_weights")),AtRebase(p),Pow10(if Scale(p) >= 0 then Scale(p) else 0,fl),fl))) - Get(Comps(p)[i],"target_weight").r) * 100.0),fl)) else Nil));
  assert o.Done? ==> (|o.d.components| > 0 ==> exists k :: 0 <= k < |o.d.components| && o.d.dominant_contributor == o.d.components[k].currency && o.d.dominant_contribution_pct == o.d.components[k].live_weight_pct && (forall j :: 0 <= j < |o.d.components| ==> o.d.components[j].usd_contribution <= o.d.components[k].usd_contribution) && (forall j :: 0 <= j < k ==> o.d.components[j].usd_contribution < o.d.components[k].usd_contribution));
  assert o.Done? ==> (o.d.max_drift_from_target_pct.Nil? <==> forall j :: 0 <= j < |o.d.components| ==> o.d.components[j].drift_from_target_pct.Nil?);
  assert o.Done? ==> (o.d.max_drift_from_target_pct.Some? ==> exists k :: 0 <= k < |o.d.components| && o.d.components[k].drift_from_target_pct.Some? && o.d.max_drift_from_target_pct == Some(Pct6(Abs(o.d.components[k].drift_from_target_pct.x),fl)) && (forall j :: 0 <= j < |o.d.components| && o.d.components[j].drift_from_target_pct.Some? ==> Abs(o.d.components[j].drift_from_target_pct.x) <= Abs(o.d.components[k].drift_from_target_pct.x)));
  assert o.Done? ==> (o.d.basket_shift_pct == (if o.d.structural_error.Nil? && Get(p,"prior_index_value").JNum? && Get(p,"prior_index_value").r > 0.0 then Some(Pct6(fl(fl(Div(fl(Total(Normed(Comps(p),trim),(o.d.mode == Some("derive_amounts_from_target_weights")),AtRebase(p),Pow10(if Scale(p) >= 0 then Scale(p) else 0,fl),fl) - Get(p,"prior_index_value").r),Get(p,"prior_index_value").r)) * 100.0),fl)) else Nil));
}
