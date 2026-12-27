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
// Names every JavaScript object inherits; the tool's `PARAMS[tax_year]` is truthy for them.
opaque predicate Builtin(s: string) {
  s == "constructor" || s == "toString" || s == "toLocaleString" || s == "valueOf" || s == "hasOwnProperty" || s == "isPrototypeOf" ||
  s == "propertyIsEnumerable" || s == "__proto__" || s == "__defineGetter__" || s == "__defineSetter__" || s == "__lookupGetter__" || s == "__lookupSetter__"
}
predicate Huge(v: J) { v.JNum? && v.r != 0.0 && (Abs(v.r) > 1000000000000000000000000000000000000000000000000000000000000.0 || Abs(v.r) < 0.000000000000000000000000000000000000000000000000000000000001) }
predicate Extreme(p: J) {
  Huge(Get(p, "lowest_cost_self_only_monthly_premium")) || Huge(Get(p, "w2_box1_wages_annual")) || Huge(Get(p, "hourly_rate")) || Huge(Get(p, "fpl_mainland_annual"))
}
datatype Harbor = Harbor(computed: bool, monthly_max_employee_contribution: Opt<real>, affordable: Opt<bool>)
datatype Harbors = Harbors(w2: Harbor, rate_of_pay: Harbor, fpl: Harbor)
function NotComputed(): Harbor { Harbor(false, Nil, Nil) }
// A maximum that is NaN in the tool: computed, printed as null, never affordable.
function NanHarbor(): Harbor { Harbor(true, Nil, Some(false)) }
function Verdict(max: Opt<real>, premium: real): Harbor {
  if max.Nil? then NotComputed() else Harbor(true, max, Some(premium <= max.x))
}
function One(h: Harbor): nat { if h.affordable == Some(true) then 1 else 0 }
predicate Has(s: seq<string>, k: string) { k in s }
function Names(a: Harbor, b: Harbor, c: Harbor): seq<string> {
  (if a.affordable == Some(true) then ["w2"] else []) + (if b.affordable == Some(true) then ["rate_of_pay"] else []) + (if c.affordable == Some(true) then ["fpl"] else [])
}
datatype Out = Out(tax_year: J, affordability_pct: J, lowest_cost_self_only_monthly_premium: J, harbors: Harbors, satisfies_any_harbor: Opt<bool>, harbors_satisfied: seq<string>, error: J)
datatype Result = Outside | Done(d: Out)

method Caps(p: J, year: string, premium: real, fl: real -> real) returns (h: Harbors)
  requires year == "2026" || year == "2027"
  ensures h.w2 == (if Get(p, "w2_box1_wages_annual").JNum? then Verdict(Some(fl(fl(Mul(Get(p, "w2_box1_wages_annual").r, fl(if year == "2026" then 0.0996 else 0.1022))) / 12.0)), premium) else Harbor(false, Nil, Nil))
  ensures h.rate_of_pay == (if Get(p, "hourly_rate").JNum? then Verdict(Some(fl(Mul(fl(Mul(Get(p, "hourly_rate").r, 130.0)), fl(if year == "2026" then 0.0996 else 0.1022)))), premium) else Harbor(false, Nil, Nil))
  ensures h.fpl == Verdict(Some(fl(fl(Mul(if Get(p, "fpl_mainland_annual").JNum? then Get(p, "fpl_mainland_annual").r else if year == "2026" then 15650.0 else 15960.0, fl(if year == "2026" then 0.0996 else 0.1022))) / 12.0)), premium)
{
  var pct := fl(if year == "2026" then 0.0996 else 0.1022);
  var wages := Get(p, "w2_box1_wages_annual");
  var hourly := Get(p, "hourly_rate");
  var given := Get(p, "fpl_mainland_annual");
  var fpl := if given.JNum? then given.r else if year == "2026" then 15650.0 else 15960.0;
  var w2Max := if wages.JNum? then Some(fl(fl(Mul(wages.r, pct)) / 12.0)) else Nil;
  var rateMax := if hourly.JNum? then Some(fl(Mul(fl(Mul(hourly.r, 130.0)), pct))) else Nil;
  var fplMax := Some(fl(fl(Mul(fpl, pct)) / 12.0));
  h := Harbors(Verdict(w2Max, premium), Verdict(rateMax, premium), Verdict(fplMax, premium));
}
method Refusal(year: J, yearOk: bool) returns (d: Out)
  ensures d == Out(if yearOk then year else JN, JN, JU, Harbors(Harbor(false, Nil, Nil), Harbor(false, Nil, Nil), Harbor(false, Nil, Nil)), Nil, [],
    JS(if yearOk then "missing_lowest_cost_self_only_monthly_premium" else "unsupported_or_missing_tax_year"))
{
  var why := if yearOk then "missing_lowest_cost_self_only_monthly_premium" else "unsupported_or_missing_tax_year";
  d := Out(if yearOk then year else JN, JN, JU, Harbors(NotComputed(), NotComputed(), NotComputed()), Nil, [], JS(why));
}

method TwinCompute(p: J, fl: real -> real) returns (o: Result)
  ensures o.Outside? <==> Extreme(p)
  ensures o.Done? ==> o.d.tax_year == (if (Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) then Get(p, "tax_year") else JN)
  ensures o.Done? ==> !((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) ==> o.d.affordability_pct == JN && o.d.lowest_cost_self_only_monthly_premium == JU && o.d.satisfies_any_harbor == Nil && o.d.harbors_satisfied == []
  ensures o.Done? ==> !((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) ==> o.d.harbors.w2 == Harbor(false, Nil, Nil) && o.d.harbors.rate_of_pay == Harbor(false, Nil, Nil) && o.d.harbors.fpl == Harbor(false, Nil, Nil)
  ensures o.Done? ==> !(Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) ==> o.d.error == JS("unsupported_or_missing_tax_year")
  ensures o.Done? ==> (Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && !Get(p, "lowest_cost_self_only_monthly_premium").JNum? ==> o.d.error == JS("missing_lowest_cost_self_only_monthly_premium")
  ensures o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) ==> o.d.error == JN && o.d.lowest_cost_self_only_monthly_premium == Get(p, "lowest_cost_self_only_monthly_premium")
  ensures o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && Get(p, "tax_year").s == "2026" ==> o.d.affordability_pct == JNum(fl(0.0996))
  ensures o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && Get(p, "tax_year").s == "2027" ==> o.d.affordability_pct == JNum(fl(0.1022))
  ensures o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && Get(p, "tax_year").s != "2026" && Get(p, "tax_year").s != "2027" ==> o.d.affordability_pct == JU
  ensures o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027") ==> (o.d.harbors.w2.computed <==> Get(p, "w2_box1_wages_annual").JNum?)
  ensures o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027") && Get(p, "w2_box1_wages_annual").JNum? ==> o.d.harbors.w2.monthly_max_employee_contribution == Some(fl(fl(Mul(Get(p, "w2_box1_wages_annual").r, fl(if Get(p, "tax_year").s == "2026" then 0.0996 else 0.1022))) / 12.0))
  ensures o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027") ==> (o.d.harbors.rate_of_pay.computed <==> Get(p, "hourly_rate").JNum?)
  ensures o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027") && Get(p, "hourly_rate").JNum? ==> o.d.harbors.rate_of_pay.monthly_max_employee_contribution == Some(fl(Mul(fl(Mul(Get(p, "hourly_rate").r, 130.0)), fl(if Get(p, "tax_year").s == "2026" then 0.0996 else 0.1022))))
  ensures o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027") ==> o.d.harbors.fpl.computed
  ensures o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027") ==> o.d.harbors.fpl.monthly_max_employee_contribution == Some(fl(fl(Mul(if Get(p, "fpl_mainland_annual").JNum? then Get(p, "fpl_mainland_annual").r else (if Get(p, "tax_year").s == "2026" then 15650.0 else 15960.0), fl(if Get(p, "tax_year").s == "2026" then 0.0996 else 0.1022))) / 12.0))
  ensures o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027") ==> o.d.harbors.w2.affordable == (if o.d.harbors.w2.computed && o.d.harbors.w2.monthly_max_employee_contribution.Some? then Some(Get(p, "lowest_cost_self_only_monthly_premium").r <= o.d.harbors.w2.monthly_max_employee_contribution.x) else Nil)
  ensures o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027") && !o.d.harbors.w2.computed ==> o.d.harbors.w2.monthly_max_employee_contribution == Nil
  ensures o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027") ==> o.d.harbors.rate_of_pay.affordable == (if o.d.harbors.rate_of_pay.computed && o.d.harbors.rate_of_pay.monthly_max_employee_contribution.Some? then Some(Get(p, "lowest_cost_self_only_monthly_premium").r <= o.d.harbors.rate_of_pay.monthly_max_employee_contribution.x) else Nil)
  ensures o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027") && !o.d.harbors.rate_of_pay.computed ==> o.d.harbors.rate_of_pay.monthly_max_employee_contribution == Nil
  ensures o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027") ==> o.d.harbors.fpl.affordable == (if o.d.harbors.fpl.computed && o.d.harbors.fpl.monthly_max_employee_contribution.Some? then Some(Get(p, "lowest_cost_self_only_monthly_premium").r <= o.d.harbors.fpl.monthly_max_employee_contribution.x) else Nil)
  ensures o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && Get(p, "tax_year").s != "2026" && Get(p, "tax_year").s != "2027" ==> o.d.harbors.w2 == (if Get(p, "w2_box1_wages_annual").JNum? then Harbor(true, Nil, Some(false)) else Harbor(false, Nil, Nil))
  ensures o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && Get(p, "tax_year").s != "2026" && Get(p, "tax_year").s != "2027" ==> o.d.harbors.rate_of_pay == (if Get(p, "hourly_rate").JNum? then Harbor(true, Nil, Some(false)) else Harbor(false, Nil, Nil))
  ensures o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && Get(p, "tax_year").s != "2026" && Get(p, "tax_year").s != "2027" ==> o.d.harbors.fpl == Harbor(true, Nil, Some(false))
  ensures o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) ==> (Has(o.d.harbors_satisfied, "w2") <==> o.d.harbors.w2.affordable == Some(true))
  ensures o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) ==> (Has(o.d.harbors_satisfied, "rate_of_pay") <==> o.d.harbors.rate_of_pay.affordable == Some(true))
  ensures o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) ==> (Has(o.d.harbors_satisfied, "fpl") <==> o.d.harbors.fpl.affordable == Some(true))
  ensures o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) ==> |o.d.harbors_satisfied| == One(o.d.harbors.w2) + One(o.d.harbors.rate_of_pay) + One(o.d.harbors.fpl)
  ensures o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) ==> o.d.harbors_satisfied == Names(o.d.harbors.w2, o.d.harbors.rate_of_pay, o.d.harbors.fpl)
  ensures o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) ==> o.d.satisfies_any_harbor == (if o.d.harbors.w2.computed || o.d.harbors.rate_of_pay.computed || o.d.harbors.fpl.computed then Some(|o.d.harbors_satisfied| > 0) else Nil)
{
  if Extreme(p) { return Outside; }
  var y := Get(p, "tax_year");
  var premium := Get(p, "lowest_cost_self_only_monthly_premium");
  var yearOk := y.JS? && (y.s == "2026" || y.s == "2027" || Builtin(y.s));
  if !yearOk || !premium.JNum? {
    var d := Refusal(y, yearOk);
    return Done(d);
  }
  var h: Harbors;
  var pct: J;
  if y.s == "2026" || y.s == "2027" {
    h := Caps(p, y.s, premium.r, fl);
    pct := JNum(fl(if y.s == "2026" then 0.0996 else 0.1022));
  } else {
    // PARAMS[year] is an inherited property: the percentage is undefined and every maximum is NaN.
    var w := if Get(p, "w2_box1_wages_annual").JNum? then NanHarbor() else NotComputed();
    var r := if Get(p, "hourly_rate").JNum? then NanHarbor() else NotComputed();
    h := Harbors(w, r, NanHarbor());
    pct := JU;
  }
  var names := Names(h.w2, h.rate_of_pay, h.fpl);
  var any := if h.w2.computed || h.rate_of_pay.computed || h.fpl.computed then Some(|names| > 0) else Nil;
  o := Done(Out(y, pct, premium, h, any, names, JN));
}

lemma ExampleVerdict()
  ensures Verdict(Some(2.0), 2.0) == Harbor(true, Some(2.0), Some(true)) && Verdict(Some(2.0), 2.5).affordable == Some(false) && Verdict(Nil, 1.0) == Harbor(false, Nil, Nil)
  ensures One(Harbor(true, Nil, Some(false))) == 0 && One(Harbor(true, Nil, Some(true))) == 1
{
}
lemma ExampleBuiltin()
  ensures Builtin("toString") && Builtin("constructor") && !Builtin("2028")
{
  reveal Builtin();
}
lemma ExampleNames()
  ensures Names(Verdict(Some(2.0), 1.0), Harbor(false, Nil, Nil), Verdict(Some(2.0), 1.0)) == ["w2", "fpl"]
{
}

method AssertSpec(p: J, fl: real -> real)
{
  hide *;
  var o := TwinCompute(p, fl);
  assert o.Outside? <==> Extreme(p);
  assert o.Done? ==> o.d.tax_year == (if (Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) then Get(p, "tax_year") else JN);
  assert o.Done? ==> !((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) ==> o.d.affordability_pct == JN && o.d.lowest_cost_self_only_monthly_premium == JU && o.d.satisfies_any_harbor == Nil && o.d.harbors_satisfied == [];
  assert o.Done? ==> !((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) ==> o.d.harbors.w2 == Harbor(false, Nil, Nil) && o.d.harbors.rate_of_pay == Harbor(false, Nil, Nil) && o.d.harbors.fpl == Harbor(false, Nil, Nil);
  assert o.Done? ==> !(Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) ==> o.d.error == JS("unsupported_or_missing_tax_year");
  assert o.Done? ==> (Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && !Get(p, "lowest_cost_self_only_monthly_premium").JNum? ==> o.d.error == JS("missing_lowest_cost_self_only_monthly_premium");
  assert o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) ==> o.d.error == JN && o.d.lowest_cost_self_only_monthly_premium == Get(p, "lowest_cost_self_only_monthly_premium");
  assert o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && Get(p, "tax_year").s == "2026" ==> o.d.affordability_pct == JNum(fl(0.0996));
  assert o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && Get(p, "tax_year").s == "2027" ==> o.d.affordability_pct == JNum(fl(0.1022));
  assert o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && Get(p, "tax_year").s != "2026" && Get(p, "tax_year").s != "2027" ==> o.d.affordability_pct == JU;
  assert o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027") ==> (o.d.harbors.w2.computed <==> Get(p, "w2_box1_wages_annual").JNum?);
  assert o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027") && Get(p, "w2_box1_wages_annual").JNum? ==> o.d.harbors.w2.monthly_max_employee_contribution == Some(fl(fl(Mul(Get(p, "w2_box1_wages_annual").r, fl(if Get(p, "tax_year").s == "2026" then 0.0996 else 0.1022))) / 12.0));
  assert o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027") ==> (o.d.harbors.rate_of_pay.computed <==> Get(p, "hourly_rate").JNum?);
  assert o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027") && Get(p, "hourly_rate").JNum? ==> o.d.harbors.rate_of_pay.monthly_max_employee_contribution == Some(fl(Mul(fl(Mul(Get(p, "hourly_rate").r, 130.0)), fl(if Get(p, "tax_year").s == "2026" then 0.0996 else 0.1022))));
  assert o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027") ==> o.d.harbors.fpl.computed;
  assert o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027") ==> o.d.harbors.fpl.monthly_max_employee_contribution == Some(fl(fl(Mul(if Get(p, "fpl_mainland_annual").JNum? then Get(p, "fpl_mainland_annual").r else (if Get(p, "tax_year").s == "2026" then 15650.0 else 15960.0), fl(if Get(p, "tax_year").s == "2026" then 0.0996 else 0.1022))) / 12.0));
  assert o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027") ==> o.d.harbors.w2.affordable == (if o.d.harbors.w2.computed && o.d.harbors.w2.monthly_max_employee_contribution.Some? then Some(Get(p, "lowest_cost_self_only_monthly_premium").r <= o.d.harbors.w2.monthly_max_employee_contribution.x) else Nil);
  assert o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027") && !o.d.harbors.w2.computed ==> o.d.harbors.w2.monthly_max_employee_contribution == Nil;
  assert o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027") ==> o.d.harbors.rate_of_pay.affordable == (if o.d.harbors.rate_of_pay.computed && o.d.harbors.rate_of_pay.monthly_max_employee_contribution.Some? then Some(Get(p, "lowest_cost_self_only_monthly_premium").r <= o.d.harbors.rate_of_pay.monthly_max_employee_contribution.x) else Nil);
  assert o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027") && !o.d.harbors.rate_of_pay.computed ==> o.d.harbors.rate_of_pay.monthly_max_employee_contribution == Nil;
  assert o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027") ==> o.d.harbors.fpl.affordable == (if o.d.harbors.fpl.computed && o.d.harbors.fpl.monthly_max_employee_contribution.Some? then Some(Get(p, "lowest_cost_self_only_monthly_premium").r <= o.d.harbors.fpl.monthly_max_employee_contribution.x) else Nil);
  assert o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && Get(p, "tax_year").s != "2026" && Get(p, "tax_year").s != "2027" ==> o.d.harbors.w2 == (if Get(p, "w2_box1_wages_annual").JNum? then Harbor(true, Nil, Some(false)) else Harbor(false, Nil, Nil));
  assert o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && Get(p, "tax_year").s != "2026" && Get(p, "tax_year").s != "2027" ==> o.d.harbors.rate_of_pay == (if Get(p, "hourly_rate").JNum? then Harbor(true, Nil, Some(false)) else Harbor(false, Nil, Nil));
  assert o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) && Get(p, "tax_year").s != "2026" && Get(p, "tax_year").s != "2027" ==> o.d.harbors.fpl == Harbor(true, Nil, Some(false));
  assert o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) ==> (Has(o.d.harbors_satisfied, "w2") <==> o.d.harbors.w2.affordable == Some(true));
  assert o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) ==> (Has(o.d.harbors_satisfied, "rate_of_pay") <==> o.d.harbors.rate_of_pay.affordable == Some(true));
  assert o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) ==> (Has(o.d.harbors_satisfied, "fpl") <==> o.d.harbors.fpl.affordable == Some(true));
  assert o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) ==> |o.d.harbors_satisfied| == One(o.d.harbors.w2) + One(o.d.harbors.rate_of_pay) + One(o.d.harbors.fpl);
  assert o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) ==> o.d.harbors_satisfied == Names(o.d.harbors.w2, o.d.harbors.rate_of_pay, o.d.harbors.fpl);
  assert o.Done? ==> ((Get(p, "tax_year").JS? && (Get(p, "tax_year").s == "2026" || Get(p, "tax_year").s == "2027" || Builtin(Get(p, "tax_year").s))) && Get(p, "lowest_cost_self_only_monthly_premium").JNum?) ==> o.d.satisfies_any_harbor == (if o.d.harbors.w2.computed || o.d.harbors.rate_of_pay.computed || o.d.harbors.fpl.computed then Some(|o.d.harbors_satisfied| > 0) else Nil);
}
