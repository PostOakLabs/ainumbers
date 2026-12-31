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
datatype Member = Member(entity_id: J, balance: real, wh: real)
datatype Alloc = Alloc(entity_id: J, balance: real, gross_interest: real, withholding_rate: real,
  withholding_amount: real, net_interest: real, allocation_basis: string)
datatype Out = Out(pool_type: string, pool_net_balance: real, arm_length_rate: real, days: real,
  day_count_convention: string, day_count_fraction: real, base_currency: string,
  total_interest_allocated: real, net_interest_payable: real, entity_count: nat,
  allocations: seq<Alloc>, oecd_tp_compliant: bool, table_version: string)
datatype Result = Outside | Throws | Done(d: Out)

// JavaScript truthiness of a JSON-like value.
function Truthy(j: J): bool {
  match j
  case JU => false
  case JN => false
  case JNaN => false
  case JB(b) => b
  case JNum(r) => r != 0.0
  case JS(s) => |s| != 0
  case JInf(_) => true
  case JA(_) => true
  case JO(_, _) => true
}
function Finite(j: J, num: J -> Opt<real>, def: real): real { var r := num(j); if r.Some? then r.x else def }
function Raw(p: J): seq<J> { var v := Get(p, "pool_members"); if v.JA? then v.a else [] }
function Dec(n: nat): string
  decreases n
{ if n < 10 then ["0123456789"[n]] else Dec(n / 10) + ["0123456789"[n % 10]] }
function Norm(m: J, i: nat, num: J -> Opt<real>): Member {
  var id := Get(m, "entity_id");
  Member(if Truthy(id) then id else JS("entity_" + Dec(i)),
    Finite(Get(m, "balance"), num, 0.0), Finite(Get(m, "withholding_rate"), num, 0.0))
}
function Members(p: J, num: J -> Opt<real>): seq<Member> {
  var xs := Raw(p);
  seq(|xs|, i requires 0 <= i < |xs| => Norm(xs[i], i, num))
}
function Sum(xs: seq<real>, n: nat, fl: real -> real): real
  decreases n
{ if n == 0 || n > |xs| then 0.0 else fl(Sum(xs, n - 1, fl) + xs[n - 1]) }
function Balances(ms: seq<Member>): seq<real> { seq(|ms|, i requires 0 <= i < |ms| => ms[i].balance) }
function Credits(ms: seq<Member>): seq<real> {
  seq(|ms|, i requires 0 <= i < |ms| => if ms[i].balance > 0.0 then ms[i].balance else 0.0)
}
function Debits(ms: seq<Member>): seq<real> {
  seq(|ms|, i requires 0 <= i < |ms| => if ms[i].balance < 0.0 then Abs(ms[i].balance) else 0.0)
}
// Math.round is the floor of the exact value plus one half.
function Round4(v: real, fl: real -> real): real { fl((fl(v * 10000.0) + 0.5).Floor as real / 10000.0) }
function Round6(v: real, fl: real -> real): real { fl((fl(v * 1000000.0) + 0.5).Floor as real / 1000000.0) }
function Times(a: real, b: real, fl: real -> real): real { fl(Mul(a, b)) }
function Over(a: real, b: real, fl: real -> real): real
  requires b != 0.0
{ fl(Div(a, b)) }
function Share(gpi: real, balance: real, tp: real, tn: real, fl: real -> real): real {
  if balance > 0.0 && tp > 0.0 then
    Round4(if gpi > 0.0 then Over(Times(gpi, balance, fl), tp, fl) else 0.0, fl)
  else if balance < 0.0 && tn > 0.0 then
    Round4(if gpi < 0.0 then Over(Times(gpi, Abs(balance), fl), tn, fl) else 0.0, fl)
  else 0.0
}
function Finish(m: Member, gross: real, basis: string, fl: real -> real): Alloc {
  var wh := if m.wh > 0.0 && gross > 0.0 then Round4(Times(gross, m.wh, fl), fl) else 0.0;
  Alloc(m.entity_id, m.balance, gross, m.wh, wh, Round4(fl(gross - wh), fl), basis)
}
function Gross(allocs: seq<Alloc>): seq<real> { seq(|allocs|, i requires 0 <= i < |allocs| => allocs[i].gross_interest) }
function Net(allocs: seq<Alloc>): seq<real> { seq(|allocs|, i requires 0 <= i < |allocs| => allocs[i].net_interest) }

method {:isolate_assertions} TwinCompute(p: J, num: J -> Opt<real>, upper: string -> string, fl: real -> real) returns (o: Result)
  ensures o.Throws? <==> Truthy(Get(p, "base_currency")) && !Get(p, "base_currency").JS?
  ensures o.Outside? <==> !(Truthy(Get(p, "base_currency")) && !Get(p, "base_currency").JS?) && !(|Raw(p)| <= 512 && Abs(Finite(Get(p, "arm_length_rate"), num, 0.0)) <= 1.0e30 && Abs(Finite(Get(p, "days"), num, 1.0)) <= 1.0e30 && (forall i :: 0 <= i < |Raw(p)| ==> Abs(Finite(Get(Raw(p)[i], "balance"), num, 0.0)) <= 1.0e60 && Abs(Finite(Get(Raw(p)[i], "withholding_rate"), num, 0.0)) <= 1.0e30))
  ensures o.Done? ==> o.d.pool_type == (if Get(p, "pool_type") == JS("zba") then "zba" else "notional")
  ensures o.Done? ==> o.d.arm_length_rate == Finite(Get(p, "arm_length_rate"), num, 0.0)
  ensures o.Done? ==> o.d.days == Finite(Get(p, "days"), num, 1.0)
  ensures o.Done? ==> o.d.day_count_convention == (if Get(p, "day_count_convention") == JS("ACT/365") then "ACT/365" else if Get(p, "day_count_convention") == JS("30/360") then "30/360" else "ACT/360")
  ensures o.Done? ==> o.d.day_count_fraction == Round6(Over(o.d.days, if o.d.day_count_convention == "ACT/365" then 365.0 else 360.0, fl), fl)
  ensures o.Done? ==> o.d.base_currency == (if Truthy(Get(p, "base_currency")) then upper(Get(p, "base_currency").s) else "USD")
  ensures o.Done? ==> o.d.entity_count == |Raw(p)| && |o.d.allocations| == |Raw(p)|
  ensures o.Done? ==> o.d.pool_net_balance == Round4(Sum(Balances(Members(p, num)), |Raw(p)|, fl), fl)
  ensures o.Done? ==> forall i :: 0 <= i < |o.d.allocations| ==> o.d.allocations[i].entity_id == (if Truthy(Get(Raw(p)[i], "entity_id")) then Get(Raw(p)[i], "entity_id") else JS("entity_" + Dec(i)))
  ensures o.Done? ==> forall i :: 0 <= i < |o.d.allocations| ==> o.d.allocations[i].balance == Finite(Get(Raw(p)[i], "balance"), num, 0.0)
  ensures o.Done? ==> forall i :: 0 <= i < |o.d.allocations| ==> o.d.allocations[i].withholding_rate == Finite(Get(Raw(p)[i], "withholding_rate"), num, 0.0)
  ensures o.Done? ==> forall i :: 0 <= i < |o.d.allocations| ==> o.d.allocations[i].allocation_basis == (if o.d.pool_type == "zba" then "INDIVIDUAL_ZBA" else "PRO_RATA_NOTIONAL")
  ensures o.Done? && o.d.pool_type == "zba" ==> forall i :: 0 <= i < |o.d.allocations| ==> o.d.allocations[i].gross_interest == Round4(Times(Times(o.d.allocations[i].balance, o.d.arm_length_rate, fl), Over(o.d.days, if o.d.day_count_convention == "ACT/365" then 365.0 else 360.0, fl), fl), fl)
  ensures o.Done? && o.d.pool_type != "zba" ==> forall i :: 0 <= i < |o.d.allocations| && o.d.allocations[i].balance > 0.0 && Sum(Credits(Members(p, num)), |Raw(p)|, fl) > 0.0 ==> var g := Round4(Times(Times(o.d.pool_net_balance, o.d.arm_length_rate, fl), Over(o.d.days, if o.d.day_count_convention == "ACT/365" then 365.0 else 360.0, fl), fl), fl); o.d.allocations[i].gross_interest == Round4(if g > 0.0 then Over(Times(g, o.d.allocations[i].balance, fl), Sum(Credits(Members(p, num)), |Raw(p)|, fl), fl) else 0.0, fl)
  ensures o.Done? && o.d.pool_type != "zba" ==> forall i :: 0 <= i < |o.d.allocations| && o.d.allocations[i].balance < 0.0 && Sum(Debits(Members(p, num)), |Raw(p)|, fl) > 0.0 ==> var g := Round4(Times(Times(o.d.pool_net_balance, o.d.arm_length_rate, fl), Over(o.d.days, if o.d.day_count_convention == "ACT/365" then 365.0 else 360.0, fl), fl), fl); o.d.allocations[i].gross_interest == Round4(if g < 0.0 then Over(Times(g, Abs(o.d.allocations[i].balance), fl), Sum(Debits(Members(p, num)), |Raw(p)|, fl), fl) else 0.0, fl)
  ensures o.Done? && o.d.pool_type != "zba" ==> forall i :: 0 <= i < |o.d.allocations| && o.d.allocations[i].balance == 0.0 ==> o.d.allocations[i].gross_interest == 0.0
  ensures o.Done? ==> forall i :: 0 <= i < |o.d.allocations| ==> o.d.allocations[i].withholding_amount == (if o.d.allocations[i].withholding_rate > 0.0 && o.d.allocations[i].gross_interest > 0.0 then Round4(Times(o.d.allocations[i].gross_interest, o.d.allocations[i].withholding_rate, fl), fl) else 0.0)
  ensures o.Done? ==> forall i :: 0 <= i < |o.d.allocations| ==> o.d.allocations[i].net_interest == Round4(fl(o.d.allocations[i].gross_interest - o.d.allocations[i].withholding_amount), fl)
  ensures o.Done? ==> o.d.total_interest_allocated == Round4(Sum(Gross(o.d.allocations), |o.d.allocations|, fl), fl)
  ensures o.Done? ==> o.d.net_interest_payable == Round4(Sum(Net(o.d.allocations), |o.d.allocations|, fl), fl)
  ensures o.Done? ==> o.d.oecd_tp_compliant
  ensures o.Done? ==> o.d.table_version == "OECD-TP-IHB-INTEREST-ALLOC-2022"
{
  var cur := Get(p, "base_currency");
  if Truthy(cur) && !cur.JS? { return Throws; }
  var zba := Get(p, "pool_type") == JS("zba");
  var rate := Finite(Get(p, "arm_length_rate"), num, 0.0);
  var days := Finite(Get(p, "days"), num, 1.0);
  var c := Get(p, "day_count_convention");
  var conv := if c == JS("ACT/365") then "ACT/365" else if c == JS("30/360") then "30/360" else "ACT/360";
  var ms := Members(p, num);
  if !(|ms| <= 512 && Abs(rate) <= 1.0e30 && Abs(days) <= 1.0e30 &&
    (forall i :: 0 <= i < |ms| ==> Abs(ms[i].balance) <= 1.0e60 && Abs(ms[i].wh) <= 1.0e30)) {
    assert forall i :: 0 <= i < |ms| ==> ms[i] == Norm(Raw(p)[i], i, num);
    return Outside;
  }
  assert forall i :: 0 <= i < |ms| ==> ms[i] == Norm(Raw(p)[i], i, num);
  var currency := if Truthy(cur) then upper(cur.s) else "USD";
  var dcf := Over(days, if conv == "ACT/365" then 365.0 else 360.0, fl);
  var net := Round4(Sum(Balances(ms), |ms|, fl), fl);
  var gpi := Round4(Times(Times(net, rate, fl), dcf, fl), fl);
  var tp := Sum(Credits(ms), |ms|, fl);
  var tn := Sum(Debits(ms), |ms|, fl);
  var allocs := seq(|ms|, i requires 0 <= i < |ms| =>
    if zba then Finish(ms[i], Round4(Times(Times(ms[i].balance, rate, fl), dcf, fl), fl), "INDIVIDUAL_ZBA", fl)
    else Finish(ms[i], Share(gpi, ms[i].balance, tp, tn, fl), "PRO_RATA_NOTIONAL", fl));
  o := Done(Out(if zba then "zba" else "notional", net, rate, days, conv, Round6(dcf, fl), currency,
    Round4(Sum(Gross(allocs), |allocs|, fl), fl), Round4(Sum(Net(allocs), |allocs|, fl), fl), |ms|,
    allocs, true, "OECD-TP-IHB-INTEREST-ALLOC-2022"));
}

function Id(x: real): real { x }
lemma ExampleRounding()
  ensures Round4(1.23455, Id) == 1.2346 && Round4(-1.23455, Id) == -1.2345
  ensures Round6(0.0000015, Id) == 0.000002 && Round6(-0.0000015, Id) == -0.000001
  ensures Times(6.0, 2.0, Id) == 12.0 && Over(6.0, 2.0, Id) == 3.0
{
  reveal Mul();
  reveal Div();
}
lemma ExampleValues()
  ensures !Truthy(JU) && !Truthy(JN) && !Truthy(JNaN) && !Truthy(JB(false)) && !Truthy(JNum(0.0)) && !Truthy(JS(""))
  ensures Truthy(JB(true)) && Truthy(JNum(-1.0)) && Truthy(JS("a")) && Truthy(JInf(false)) && Truthy(JA([])) && Truthy(JO([], map[]))
  ensures Dec(0) == "0" && Dec(9) == "9" && Dec(10) == "10" && Dec(511) == "511"
{
  assert Dec(5) == "5";
  assert Dec(51) == "51";
}
lemma ExampleSums()
  ensures var ms := [Member(JN, 5.0, 0.0), Member(JN, -3.0, 0.0)];
    Balances(ms) == [5.0, -3.0] && Credits(ms) == [5.0, 0.0] && Debits(ms) == [0.0, 3.0]
  ensures Sum([5.0, -3.0], 2, Id) == 2.0 && Sum([5.0], 0, Id) == 0.0
{
  assert Sum([5.0, -3.0], 1, Id) == 5.0;
}

method AssertSpec(p: J, num: J -> Opt<real>, upper: string -> string, fl: real -> real)
{
  hide *;
  var o := TwinCompute(p, num, upper, fl);
  assert o.Throws? <==> Truthy(Get(p, "base_currency")) && !Get(p, "base_currency").JS?;
  assert o.Outside? <==> !(Truthy(Get(p, "base_currency")) && !Get(p, "base_currency").JS?) && !(|Raw(p)| <= 512 && Abs(Finite(Get(p, "arm_length_rate"), num, 0.0)) <= 1.0e30 && Abs(Finite(Get(p, "days"), num, 1.0)) <= 1.0e30 && (forall i :: 0 <= i < |Raw(p)| ==> Abs(Finite(Get(Raw(p)[i], "balance"), num, 0.0)) <= 1.0e60 && Abs(Finite(Get(Raw(p)[i], "withholding_rate"), num, 0.0)) <= 1.0e30));
  assert o.Done? ==> o.d.pool_type == (if Get(p, "pool_type") == JS("zba") then "zba" else "notional");
  assert o.Done? ==> o.d.arm_length_rate == Finite(Get(p, "arm_length_rate"), num, 0.0);
  assert o.Done? ==> o.d.days == Finite(Get(p, "days"), num, 1.0);
  assert o.Done? ==> o.d.day_count_convention == (if Get(p, "day_count_convention") == JS("ACT/365") then "ACT/365" else if Get(p, "day_count_convention") == JS("30/360") then "30/360" else "ACT/360");
  assert o.Done? ==> o.d.day_count_fraction == Round6(Over(o.d.days, if o.d.day_count_convention == "ACT/365" then 365.0 else 360.0, fl), fl);
  assert o.Done? ==> o.d.base_currency == (if Truthy(Get(p, "base_currency")) then upper(Get(p, "base_currency").s) else "USD");
  assert o.Done? ==> o.d.entity_count == |Raw(p)| && |o.d.allocations| == |Raw(p)|;
  assert o.Done? ==> o.d.pool_net_balance == Round4(Sum(Balances(Members(p, num)), |Raw(p)|, fl), fl);
  assert o.Done? ==> forall i :: 0 <= i < |o.d.allocations| ==> o.d.allocations[i].entity_id == (if Truthy(Get(Raw(p)[i], "entity_id")) then Get(Raw(p)[i], "entity_id") else JS("entity_" + Dec(i)));
  assert o.Done? ==> forall i :: 0 <= i < |o.d.allocations| ==> o.d.allocations[i].balance == Finite(Get(Raw(p)[i], "balance"), num, 0.0);
  assert o.Done? ==> forall i :: 0 <= i < |o.d.allocations| ==> o.d.allocations[i].withholding_rate == Finite(Get(Raw(p)[i], "withholding_rate"), num, 0.0);
  assert o.Done? ==> forall i :: 0 <= i < |o.d.allocations| ==> o.d.allocations[i].allocation_basis == (if o.d.pool_type == "zba" then "INDIVIDUAL_ZBA" else "PRO_RATA_NOTIONAL");
  assert o.Done? && o.d.pool_type == "zba" ==> forall i :: 0 <= i < |o.d.allocations| ==> o.d.allocations[i].gross_interest == Round4(Times(Times(o.d.allocations[i].balance, o.d.arm_length_rate, fl), Over(o.d.days, if o.d.day_count_convention == "ACT/365" then 365.0 else 360.0, fl), fl), fl);
  assert o.Done? && o.d.pool_type != "zba" ==> forall i :: 0 <= i < |o.d.allocations| && o.d.allocations[i].balance > 0.0 && Sum(Credits(Members(p, num)), |Raw(p)|, fl) > 0.0 ==> var g := Round4(Times(Times(o.d.pool_net_balance, o.d.arm_length_rate, fl), Over(o.d.days, if o.d.day_count_convention == "ACT/365" then 365.0 else 360.0, fl), fl), fl); o.d.allocations[i].gross_interest == Round4(if g > 0.0 then Over(Times(g, o.d.allocations[i].balance, fl), Sum(Credits(Members(p, num)), |Raw(p)|, fl), fl) else 0.0, fl);
  assert o.Done? && o.d.pool_type != "zba" ==> forall i :: 0 <= i < |o.d.allocations| && o.d.allocations[i].balance < 0.0 && Sum(Debits(Members(p, num)), |Raw(p)|, fl) > 0.0 ==> var g := Round4(Times(Times(o.d.pool_net_balance, o.d.arm_length_rate, fl), Over(o.d.days, if o.d.day_count_convention == "ACT/365" then 365.0 else 360.0, fl), fl), fl); o.d.allocations[i].gross_interest == Round4(if g < 0.0 then Over(Times(g, Abs(o.d.allocations[i].balance), fl), Sum(Debits(Members(p, num)), |Raw(p)|, fl), fl) else 0.0, fl);
  assert o.Done? && o.d.pool_type != "zba" ==> forall i :: 0 <= i < |o.d.allocations| && o.d.allocations[i].balance == 0.0 ==> o.d.allocations[i].gross_interest == 0.0;
  assert o.Done? ==> forall i :: 0 <= i < |o.d.allocations| ==> o.d.allocations[i].withholding_amount == (if o.d.allocations[i].withholding_rate > 0.0 && o.d.allocations[i].gross_interest > 0.0 then Round4(Times(o.d.allocations[i].gross_interest, o.d.allocations[i].withholding_rate, fl), fl) else 0.0);
  assert o.Done? ==> forall i :: 0 <= i < |o.d.allocations| ==> o.d.allocations[i].net_interest == Round4(fl(o.d.allocations[i].gross_interest - o.d.allocations[i].withholding_amount), fl);
  assert o.Done? ==> o.d.total_interest_allocated == Round4(Sum(Gross(o.d.allocations), |o.d.allocations|, fl), fl);
  assert o.Done? ==> o.d.net_interest_payable == Round4(Sum(Net(o.d.allocations), |o.d.allocations|, fl), fl);
  assert o.Done? ==> o.d.oecd_tp_compliant;
  assert o.Done? ==> o.d.table_version == "OECD-TP-IHB-INTEREST-ALLOC-2022";
}
