datatype Opt<T> = Nil | Some(x: T)
// A JSON value. JU is JavaScript undefined (a missing key).
datatype J = JU | JN | JB(b: bool) | JNum(r: real) | JS(s: string) | JA(a: seq<J>) | JO(keys: seq<string>, v: map<string, J>)
function Get(j: J, k: string): J { if j.JO? && k in j.v then j.v[k] else JU }
datatype Line = Line(counterparty_id: J, counterparty_name: J, limit_type: string, approved_limit_musd: real, current_exposure_musd: real, warning_threshold_pct: real, utilization_pct: Opt<real>, headroom_musd: real, status: string)
datatype Out = Out(counterparties: seq<Line>, breach_list: seq<Line>, warning_list: seq<Line>)
datatype Result = Outside | Ok(d: Out)

// The tool's `cp && cp.k`: a falsy element is passed through itself.
function Field(x: J, k: string): J { if x == JB(false) || x == JNum(0.0) || x == JS("") || x.JN? || x.JU? then x else Get(x, k) }
predicate Truthy(v: J) { !(v.JU? || v.JN? || v == JB(false) || v == JS("") || v == JNum(0.0)) }
function TextOrEmpty(v: J): J { if Truthy(v) then v else JS("") }
// `num` is JavaScript Number(), Nil when not finite.
function SafeNum(v: J, def: real, num: J -> Opt<real>): real { if num(v).Some? then num(v).x else def }
function NonNeg(x: real): real { if x > 0.0 then x else 0.0 }
function Clamp(x: real): real { var low := NonNeg(x); if low < 100.0 then low else 100.0 }
// `fl` rounds a real to the nearest double.
function R2(v: real, fl: real -> real): real { fl((fl(v * 100.0) + 0.5).Floor as real / 100.0) }
function Approved(cp: J, num: J -> Opt<real>): real { NonNeg(SafeNum(Field(cp, "approved_limit_musd"), 0.0, num)) }
function Exposure(cp: J, num: J -> Opt<real>): real { NonNeg(SafeNum(Field(cp, "current_exposure_musd"), 0.0, num)) }
function Threshold(cp: J, num: J -> Opt<real>): real { Clamp(SafeNum(Field(cp, "warning_threshold_pct"), 90.0, num)) }
function LimitType(cp: J): string {
  var raw := Field(cp, "limit_type");
  if raw == JS("settlement") then "settlement" else if raw == JS("pre_settlement") then "pre_settlement" else "aggregate"
}
function Utilization(approved: real, current: real, fl: real -> real): Opt<real> {
  if approved > 0.0 then Some(R2(fl(fl(current / approved) * 100.0), fl)) else Nil
}
function Status(breached: bool, util: Opt<real>, threshold: real): string {
  if breached then "BREACH" else if util.Some? && util.x >= threshold then "WARNING" else "WITHIN_LIMIT"
}
function LineOf(cp: J, num: J -> Opt<real>, fl: real -> real): Line {
  var a := Approved(cp, num); var c := Exposure(cp, num); var w := Threshold(cp, num); var u := Utilization(a, c, fl);
  Line(TextOrEmpty(Field(cp, "counterparty_id")), TextOrEmpty(Field(cp, "counterparty_name")), LimitType(cp), R2(a, fl), R2(c, fl), R2(w, fl), u, R2(fl(a - c), fl), Status(c > a, u, w))
}
function Lines(a: seq<J>, num: J -> Opt<real>, fl: real -> real): (r: seq<Line>)
  ensures |r| == |a| && forall i :: 0 <= i < |a| ==> r[i] == LineOf(a[i], num, fl)
{ if |a| == 0 then [] else Lines(a[..|a|-1], num, fl) + [LineOf(a[|a|-1], num, fl)] }
function WithStatus(ls: seq<Line>, s: string): (r: seq<Line>)
  ensures forall x :: x in r <==> x in ls && x.status == s
  ensures |r| <= |ls|
{
  if |ls| == 0 then [] else
    var p := WithStatus(ls[..|ls|-1], s);
    assert ls == ls[..|ls|-1] + [ls[|ls|-1]];
    p + (if ls[|ls|-1].status == s then [ls[|ls|-1]] else [])
}
predicate Huge(x: real) { x != 0.0 && (x > 10000000000000000000000000000000000000000.0 || x < 0.0000000000000000000000000000000000000001) }
function Input(pp: J): seq<J> { if Get(pp, "counterparties").JA? then Get(pp, "counterparties").a else [] }
predicate OutOfRange(a: seq<J>, num: J -> Opt<real>) { exists i :: 0 <= i < |a| && (Huge(Approved(a[i], num)) || Huge(Exposure(a[i], num))) }

method TwinCompute(pp: J, num: J -> Opt<real>, fl: real -> real) returns (o: Result)
  ensures o.Outside? <==> OutOfRange(Input(pp), num)
  ensures o.Ok? ==> |o.d.counterparties| == |Input(pp)|
  ensures o.Ok? ==> forall i :: 0 <= i < |Input(pp)| ==> o.d.counterparties[i].approved_limit_musd == R2(Approved(Input(pp)[i], num), fl) && o.d.counterparties[i].current_exposure_musd == R2(Exposure(Input(pp)[i], num), fl)
  ensures o.Ok? ==> forall i :: 0 <= i < |Input(pp)| ==> o.d.counterparties[i].warning_threshold_pct == R2(Threshold(Input(pp)[i], num), fl)
  ensures o.Ok? ==> forall i :: 0 <= i < |Input(pp)| && Approved(Input(pp)[i], num) > 0.0 ==> o.d.counterparties[i].utilization_pct == Some(R2(fl(fl(Exposure(Input(pp)[i], num) / Approved(Input(pp)[i], num)) * 100.0), fl))
  ensures o.Ok? ==> forall i :: 0 <= i < |Input(pp)| && Approved(Input(pp)[i], num) <= 0.0 ==> o.d.counterparties[i].utilization_pct.Nil?
  ensures o.Ok? ==> forall i :: 0 <= i < |Input(pp)| ==> o.d.counterparties[i].headroom_musd == R2(fl(Approved(Input(pp)[i], num) - Exposure(Input(pp)[i], num)), fl)
  ensures o.Ok? ==> forall i :: 0 <= i < |Input(pp)| ==> (o.d.counterparties[i].status == "BREACH" <==> Exposure(Input(pp)[i], num) > Approved(Input(pp)[i], num))
  ensures o.Ok? ==> forall i :: 0 <= i < |Input(pp)| ==> (o.d.counterparties[i].status == "WARNING" <==> Exposure(Input(pp)[i], num) <= Approved(Input(pp)[i], num) && o.d.counterparties[i].utilization_pct.Some? && o.d.counterparties[i].utilization_pct.x >= Threshold(Input(pp)[i], num))
  ensures o.Ok? ==> forall i :: 0 <= i < |Input(pp)| ==> o.d.counterparties[i].status == "BREACH" || o.d.counterparties[i].status == "WARNING" || o.d.counterparties[i].status == "WITHIN_LIMIT"
  ensures o.Ok? ==> forall i :: 0 <= i < |Input(pp)| ==> (o.d.counterparties[i].limit_type == "settlement" <==> Field(Input(pp)[i], "limit_type") == JS("settlement")) && (o.d.counterparties[i].limit_type == "pre_settlement" <==> Field(Input(pp)[i], "limit_type") == JS("pre_settlement")) && (o.d.counterparties[i].limit_type == "aggregate" <==> Field(Input(pp)[i], "limit_type") != JS("settlement") && Field(Input(pp)[i], "limit_type") != JS("pre_settlement"))
  ensures o.Ok? ==> forall i :: 0 <= i < |Input(pp)| ==> o.d.counterparties[i].counterparty_id == TextOrEmpty(Field(Input(pp)[i], "counterparty_id")) && o.d.counterparties[i].counterparty_name == TextOrEmpty(Field(Input(pp)[i], "counterparty_name"))
  ensures o.Ok? ==> forall x :: x in o.d.breach_list <==> x in o.d.counterparties && x.status == "BREACH"
  ensures o.Ok? ==> forall x :: x in o.d.warning_list <==> x in o.d.counterparties && x.status == "WARNING"
{
  var a := Input(pp);
  if OutOfRange(a, num) { return Outside; }
  var lines := Lines(a, num, fl);
  forall i | 0 <= i < |a| { LineFacts(a[i], num, fl); }
  o := Ok(Out(lines, WithStatus(lines, "BREACH"), WithStatus(lines, "WARNING")));
}
lemma LineFacts(cp: J, num: J -> Opt<real>, fl: real -> real)
  ensures (var l := LineOf(cp, num, fl);
    (l.status == "BREACH" <==> Exposure(cp, num) > Approved(cp, num))
    && (l.status == "WARNING" <==> Exposure(cp, num) <= Approved(cp, num) && l.utilization_pct.Some? && l.utilization_pct.x >= Threshold(cp, num))
    && (l.status == "BREACH" || l.status == "WARNING" || l.status == "WITHIN_LIMIT")
    && (l.limit_type == "settlement" <==> Field(cp, "limit_type") == JS("settlement"))
    && (l.limit_type == "pre_settlement" <==> Field(cp, "limit_type") == JS("pre_settlement"))
    && (l.limit_type == "aggregate" <==> Field(cp, "limit_type") != JS("settlement") && Field(cp, "limit_type") != JS("pre_settlement")))
{
  assert "BREACH"[0] != "WARNING"[0]; assert "BREACH"[0] != "WITHIN_LIMIT"[0]; assert "WARNING"[1] != "WITHIN_LIMIT"[1];
  assert "settlement"[0] != "pre_settlement"[0]; assert "settlement"[0] != "aggregate"[0]; assert "pre_settlement"[0] != "aggregate"[0];
}

// ---------- examples, with a rounding that changes nothing ----------
function Same(x: real): real { x }
lemma ExampleArithmetic()
  ensures R2(89.995, Same) == 90.0 && R2(89.994, Same) == 89.99
  ensures Clamp(-1.0) == 0.0 && Clamp(101.0) == 100.0 && Clamp(55.0) == 55.0 && NonNeg(-3.0) == 0.0 && NonNeg(3.0) == 3.0
{
  assert (Same(89.995 * 100.0) + 0.5).Floor == 9000;
  assert (Same(89.994 * 100.0) + 0.5).Floor == 8999;
}
lemma ExampleStatus()
  ensures Status(true, Nil, 90.0) == "BREACH" && Status(false, Some(90.0), 90.0) == "WARNING" && Status(false, Some(89.0), 90.0) == "WITHIN_LIMIT" && Status(false, Nil, 0.0) == "WITHIN_LIMIT"
  ensures Utilization(0.0, 5.0, Same) == Nil
  ensures SafeNum(JU, 90.0, (v: J) => Nil) == 90.0
  ensures !Huge(0.0) && !Huge(5.0) && Huge(100000000000000000000000000000000000000000.0)
  ensures Field(JN, "x") == JN && TextOrEmpty(JN) == JS("") && TextOrEmpty(JNum(2.0)) == JNum(2.0)
{ }
lemma ExampleFalsy()
  ensures Field(JB(false), "x") == JB(false) && Field(JNum(0.0), "x") == JNum(0.0) && Field(JS(""), "x") == JS("") && Field(JU, "x") == JU && Field(JO([], map[]), "x") == JU
  ensures !Truthy(JNum(0.0)) && !Truthy(JS("")) && !Truthy(JB(false)) && !Truthy(JU) && Truthy(JS("a")) && Truthy(JB(true))
  ensures TextOrEmpty(JNum(0.0)) == JS("") && TextOrEmpty(JS("a")) == JS("a")
{ }
lemma ExampleDefaultThreshold()
  ensures Threshold(JO([], map[]), (v: J) => Nil) == 90.0
{ assert Field(JO([], map[]), "warning_threshold_pct") == JU; }

method AssertSpec(pp: J, num: J -> Opt<real>, fl: real -> real)
{
  hide *;
  var o := TwinCompute(pp, num, fl);
  assert o.Outside? <==> OutOfRange(Input(pp), num);
  assert o.Ok? ==> |o.d.counterparties| == |Input(pp)|;
  assert o.Ok? ==> forall i :: 0 <= i < |Input(pp)| ==> o.d.counterparties[i].approved_limit_musd == R2(Approved(Input(pp)[i], num), fl) && o.d.counterparties[i].current_exposure_musd == R2(Exposure(Input(pp)[i], num), fl);
  assert o.Ok? ==> forall i :: 0 <= i < |Input(pp)| ==> o.d.counterparties[i].warning_threshold_pct == R2(Threshold(Input(pp)[i], num), fl);
  assert o.Ok? ==> forall i :: 0 <= i < |Input(pp)| && Approved(Input(pp)[i], num) > 0.0 ==> o.d.counterparties[i].utilization_pct == Some(R2(fl(fl(Exposure(Input(pp)[i], num) / Approved(Input(pp)[i], num)) * 100.0), fl));
  assert o.Ok? ==> forall i :: 0 <= i < |Input(pp)| && Approved(Input(pp)[i], num) <= 0.0 ==> o.d.counterparties[i].utilization_pct.Nil?;
  assert o.Ok? ==> forall i :: 0 <= i < |Input(pp)| ==> o.d.counterparties[i].headroom_musd == R2(fl(Approved(Input(pp)[i], num) - Exposure(Input(pp)[i], num)), fl);
  assert o.Ok? ==> forall i :: 0 <= i < |Input(pp)| ==> (o.d.counterparties[i].status == "BREACH" <==> Exposure(Input(pp)[i], num) > Approved(Input(pp)[i], num));
  assert o.Ok? ==> forall i :: 0 <= i < |Input(pp)| ==> (o.d.counterparties[i].status == "WARNING" <==> Exposure(Input(pp)[i], num) <= Approved(Input(pp)[i], num) && o.d.counterparties[i].utilization_pct.Some? && o.d.counterparties[i].utilization_pct.x >= Threshold(Input(pp)[i], num));
  assert o.Ok? ==> forall i :: 0 <= i < |Input(pp)| ==> o.d.counterparties[i].status == "BREACH" || o.d.counterparties[i].status == "WARNING" || o.d.counterparties[i].status == "WITHIN_LIMIT";
  assert o.Ok? ==> forall i :: 0 <= i < |Input(pp)| ==> (o.d.counterparties[i].limit_type == "settlement" <==> Field(Input(pp)[i], "limit_type") == JS("settlement")) && (o.d.counterparties[i].limit_type == "pre_settlement" <==> Field(Input(pp)[i], "limit_type") == JS("pre_settlement")) && (o.d.counterparties[i].limit_type == "aggregate" <==> Field(Input(pp)[i], "limit_type") != JS("settlement") && Field(Input(pp)[i], "limit_type") != JS("pre_settlement"));
  assert o.Ok? ==> forall i :: 0 <= i < |Input(pp)| ==> o.d.counterparties[i].counterparty_id == TextOrEmpty(Field(Input(pp)[i], "counterparty_id")) && o.d.counterparties[i].counterparty_name == TextOrEmpty(Field(Input(pp)[i], "counterparty_name"));
  assert o.Ok? ==> forall x :: x in o.d.breach_list <==> x in o.d.counterparties && x.status == "BREACH";
  assert o.Ok? ==> forall x :: x in o.d.warning_list <==> x in o.d.counterparties && x.status == "WARNING";
}
