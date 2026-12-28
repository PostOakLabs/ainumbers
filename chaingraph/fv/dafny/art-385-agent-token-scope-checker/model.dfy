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
function Action(p: J): J { Get(p,"requested_action") }
function Token(p: J): J { Get(p,"token") }
function Ancestors(p: J): seq<J> { var v := Get(p,"attenuation_chain"); if v.JA? then v.a else [] }
function Cap(t: J): J { Get(t,"max_amount") }
function Amt(a: J): J { Get(a,"amount") }
function Curr(t: J): J { Get(t,"currency") }
function Exp(t: J): J { Get(t,"expires_at") }
function At(a: J): J { Get(a,"requested_at") }
function Id(t: J): J { var s := Get(t,"token_id"); if s.JU? then JN else s }
function Categories(t: J): seq<J> { var v := Get(t,"allowed_mccs"); if v.JA? then v.a else [] }
predicate Text(s: J) { s.JS? && |s.s| > 0 }
predicate Codes(xs: seq<J>) { forall i :: 0 <= i < |xs| ==> Text(xs[i]) }
predicate Money(s: J) { s.JNum? && 0.0 <= s.r }
opaque predicate Complete(t: J, date: J -> Opt<real>) {
  t.JO? && Money(Cap(t)) && Text(Curr(t)) && Text(Exp(t)) && date(Exp(t)).Some? &&
  Get(t,"allowed_mccs").JA? && |Categories(t)| > 0 && Codes(Categories(t))
}
opaque predicate Invalid(p: J, date: J -> Opt<real>) {
  var a := Action(p); var r := Ancestors(p);
  !a.JO? || !Text(At(a)) || !date(At(a)).Some? || !Text(Curr(a)) || !Text(Get(a,"mcc")) ||
  !(Money(Amt(a)) || Amt(a).JInf? || Amt(a).JNaN?) || !Complete(Token(p),date) || |r| > 128 ||
  (exists i :: 0 <= i < |r| && !Complete(r[i],date))
}
function Rank(t: J, date: J -> Opt<real>): real { var v := date(t); if v.Some? then v.x else 0.0 }
function Amount(t: J): real { if t.JNum? then t.r else 0.0 }
predicate Expired(t: J,a: J,date: J -> Opt<real>) { Rank(Exp(t),date) <= Rank(At(a),date) }
predicate CurrencyDiff(t: J,a: J) { Curr(t) != Curr(a) }
predicate OverCap(t: J,a: J) { !Amt(a).JNum? || Amount(Amt(a)) > Amount(Cap(t)) }
predicate WrongCode(t: J,a: J) { Get(a,"mcc") !in Categories(t) }
predicate Wider(child: J, parent: J,date: J -> Opt<real>) {
  Curr(child) != Curr(parent) || Amount(Cap(child)) > Amount(Cap(parent)) || Rank(Exp(child),date) > Rank(Exp(parent),date) ||
  (exists k :: 0 <= k < |Categories(child)| && Categories(child)[k] !in Categories(parent))
}
predicate Breaks(xs: seq<J>, date: J -> Opt<real>) {
  exists i :: 1 <= i < |xs| && Wider(xs[i],xs[i-1],date)
}
datatype Row = Row(id: string)
function Maybe(v: bool,s: string): seq<Row> { if v then [Row(s)] else [] }
datatype Out = Out(verdict: string, checks_run: nat, failing_checks: seq<Row>, token_id: J, attenuation_depth: nat, enforcement: string)
datatype Result = Outside | Done(d: Out)
method TwinCompute(p: J, date: J -> Opt<real>) returns (o: Result)
  ensures o.Outside? <==> Invalid(p,date)
  ensures o.Done? ==> o.d.checks_run == 5
  ensures o.Done? ==> o.d.attenuation_depth == |Ancestors(p)|
  ensures o.Done? ==> o.d.token_id == Id(Token(p))
  ensures o.Done? ==> o.d.enforcement == "none"
  ensures o.Done? ==> (Row("expiry") in o.d.failing_checks <==> Rank(Exp(Token(p)),date) <= Rank(At(Action(p)),date))
  ensures o.Done? ==> (Row("currency") in o.d.failing_checks <==> Curr(Token(p)) != Curr(Action(p)))
  ensures o.Done? ==> (Row("amount_cap") in o.d.failing_checks <==> !Amt(Action(p)).JNum? || Amount(Amt(Action(p))) > Amount(Cap(Token(p))))
  ensures o.Done? ==> (Row("mcc") in o.d.failing_checks <==> Get(Action(p),"mcc") !in Categories(Token(p)))
  ensures o.Done? ==> (Row("attenuation") in o.d.failing_checks <==> |Ancestors(p)| > 0 && Breaks(Ancestors(p) + [Token(p)],date))
  ensures o.Done? ==> o.d.verdict == (if |o.d.failing_checks| == 0 then "IN_SCOPE" else "OUT_OF_SCOPE")
{
  if Invalid(p,date) { return Outside; }
  var t := Token(p); var a := Action(p); var r := Ancestors(p);
  var failures := Maybe(Expired(t,a,date),"expiry") + Maybe(CurrencyDiff(t,a),"currency") +
    Maybe(OverCap(t,a),"amount_cap") + Maybe(WrongCode(t,a),"mcc") + Maybe(|r| > 0 && Breaks(r+[t],date),"attenuation");
  var verdict := if |failures| > 0 then "OUT_OF_SCOPE" else "IN_SCOPE";
  o := Done(Out(verdict,5,failures,Id(t),|r|,"none"));
}
function Dates(x: J): Opt<real> { if x.JNum? then Some(x.r) else Nil }
lemma ExampleCap(t: J, a: J)
  requires Amt(a) == JNum(100.0) && Cap(t) == JNum(100.0)
  ensures !OverCap(t,a)
{
}
lemma ExampleEqualExpiry(t: J,a: J)
  requires Exp(t) == JNum(1.0) && At(a) == JNum(1.0)
  ensures Expired(t,a,Dates)
{
}
lemma ExampleWidening(child: J, parent: J)
  requires Cap(child) == JNum(101.0) && Cap(parent) == JNum(100.0)
  ensures Wider(child,parent,Dates)
{
}

method AssertSpec(p: J, date: J -> Opt<real>)
{
  hide *;
  var o := TwinCompute(p, date);
  assert o.Outside? <==> Invalid(p,date);
  assert o.Done? ==> o.d.checks_run == 5;
  assert o.Done? ==> o.d.attenuation_depth == |Ancestors(p)|;
  assert o.Done? ==> o.d.token_id == Id(Token(p));
  assert o.Done? ==> o.d.enforcement == "none";
  assert o.Done? ==> (Row("expiry") in o.d.failing_checks <==> Rank(Exp(Token(p)),date) <= Rank(At(Action(p)),date));
  assert o.Done? ==> (Row("currency") in o.d.failing_checks <==> Curr(Token(p)) != Curr(Action(p)));
  assert o.Done? ==> (Row("amount_cap") in o.d.failing_checks <==> !Amt(Action(p)).JNum? || Amount(Amt(Action(p))) > Amount(Cap(Token(p))));
  assert o.Done? ==> (Row("mcc") in o.d.failing_checks <==> Get(Action(p),"mcc") !in Categories(Token(p)));
  assert o.Done? ==> (Row("attenuation") in o.d.failing_checks <==> |Ancestors(p)| > 0 && Breaks(Ancestors(p) + [Token(p)],date));
  assert o.Done? ==> o.d.verdict == (if |o.d.failing_checks| == 0 then "IN_SCOPE" else "OUT_OF_SCOPE");
}
