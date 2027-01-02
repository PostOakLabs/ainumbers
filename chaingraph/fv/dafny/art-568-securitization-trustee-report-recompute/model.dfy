datatype Opt<T> = Nil | Some(x: T)
// A JSON value. JU is JavaScript undefined (a missing key).
datatype J = JU | JN | JB(b: bool) | JNum(r: real) | JS(s: string) | JA(a: seq<J>) | JO(keys: seq<string>, v: map<string, J>)
function Get(j: J, k: string): J { if j.JO? && k in j.v then j.v[k] else JU }
predicate IsWs(c: char) {
  var n := c as int;
  (9 <= n <= 13) || n == 32 || n == 160 || n == 5760 || (8192 <= n <= 8202) || n == 8232 || n == 8233 || n == 8239 || n == 8287 || n == 12288 || n == 65279
}
function TrimL(s: string): string { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: string): string { if |s| > 0 && IsWs(s[|s|-1]) then TrimR(s[..|s|-1]) else s }
function Trim(s: string): string { TrimR(TrimL(s)) }
function Digit(d: nat): string requires d < 10 { "0123456789"[d..d+1] }
function IntStr(n: nat): string decreases n { if n < 10 then Digit(n) else IntStr(n / 10) + Digit(n % 10) }
function Str(v: J, fallback: string): string { if v.JS? && |Trim(v.s)| > 0 then Trim(v.s) else fallback }
predicate Filled(v: J) { !v.JU? && !v.JN? && !(v.JS? && |Trim(v.s)| == 0) }
function Arr(v: J): seq<J> { if v.JA? then v.a else [] }
function Max(): int { 9007199254740991 }
predicate SafeInt(v: J) { v.JNum? && v.r.Floor as real == v.r && -9007199254740991 <= v.r.Floor <= 9007199254740991 }
function Minor(v: J): int { if SafeInt(v) then v.r.Floor else 0 }
function Abs(x: int): int { if x < 0 then -x else x }
// Names every plain JavaScript object already answers to.
predicate Builtin(s: string) {
  s == "constructor" || s == "__defineGetter__" || s == "__defineSetter__" || s == "hasOwnProperty" || s == "__lookupGetter__" || s == "__lookupSetter__" || s == "isPrototypeOf" || s == "propertyIsEnumerable" || s == "toString" || s == "valueOf" || s == "__proto__" || s == "toLocaleString"
}

// Collections: `order` is the listed types, `pools` their money, `free` the built-in names the tool treats as existing pools.
datatype State = State(order: seq<string>, pools: map<string, int>, free: set<string>)
function CName(c: J, i: nat): string { Str(Get(c, "collection_type"), "POOL-" + IntStr(i + 1)) }
function Amount(c: J): int { Minor(Get(c, "amount_minor_units")) }
function Add(s: State, name: string, amount: int): State {
  if Builtin(name) then (if name == "__proto__" then s else s.(free := s.free + {name}))
  else if name in s.pools then s.(pools := s.pools[name := s.pools[name] + amount])
  else State(s.order + [name], s.pools[name := amount], s.free)
}
function Load(cs: seq<J>): State
  decreases |cs|
{ if |cs| == 0 then State([], map[], {}) else Add(Load(cs[..|cs|-1]), CName(cs[|cs|-1], |cs|-1), Amount(cs[|cs|-1])) }
function Money(m: map<string, int>, k: string): int { if k in m then m[k] else 0 }
function SumOf(order: seq<string>, m: map<string, int>): int
  decreases |order|
{ if |order| == 0 then 0 else SumOf(order[..|order|-1], m) + Money(m, order[|order|-1]) }
function DefaultPool(s: State): string { if |s.order| > 0 then s.order[0] else "combined" }

// assigning a boolean to __proto__ is ignored by JavaScript
function Declare(m: map<string, bool>, id: string, breached: J): map<string, bool> {
  if id == "__proto__" then m else m[id := breached == JB(true)]
}
predicate Stops(id: string, trig: map<string, bool>) { id in trig && trig[id] }
function Triggers(ts: seq<J>): map<string, bool>
  decreases |ts|
{
  if |ts| == 0 then map[] else
    var m := Triggers(ts[..|ts|-1]);
    var t := ts[|ts|-1];
    var id := Str(Get(t, "trigger_id"), "TRIGGER-" + IntStr(|ts|));
    Declare(m, id, Get(t, "breached"))
}
predicate Skipped(t: J, trig: map<string, bool>) {
  var v := Get(t, "trigger_id");
  v.JS? && |Trim(v.s)| > 0 && Stops(Trim(v.s), trig)
}
function Payable(t: J): int {
  var claim := Minor(Get(t, "amount_due_minor_units"));
  var cap := Get(t, "cap_minor_units");
  var due := if !cap.JU? && !cap.JN? && Minor(cap) < claim then Minor(cap) else claim;
  if due > 0 then due else 0
}
datatype Row = Row(tier_id: string, payable: int, skipped: bool, unbacked: bool, available: int, paid: int, short: int)
function Pay(skipped: bool, unbacked: bool, available: int, payable: int): int {
  if skipped then 0
  else if unbacked then payable
  else if available < payable then (if available > 0 then available else 0)
  else payable
}
function Step(t: J, i: nat, s: State, trig: map<string, bool>, dflt: string): (Row, State) {
  var name := Str(Get(t, "collection_type"), dflt);
  var unbacked := name in s.free;
  var known := !unbacked && name in s.pools;
  var available := if known then s.pools[name] else 0;
  var skipped := Skipped(t, trig);
  var paid := Pay(skipped, unbacked, available, Payable(t));
  var row := Row(Str(Get(t, "tier_id"), "TIER-" + IntStr(i + 1)), Payable(t), skipped, unbacked, available, paid, if skipped then 0 else Payable(t) - paid);
  (row, if known then s.(pools := s.pools[name := available - paid]) else s)
}
function Run(ts: seq<J>, s: State, trig: map<string, bool>, dflt: string): (seq<Row>, State)
  decreases |ts|
{
  if |ts| == 0 then ([], s) else
    var before := Run(ts[..|ts|-1], s, trig, dflt);
    var next := Step(ts[|ts|-1], |ts|-1, before.1, trig, dflt);
    (before.0 + [next.0], next.1)
}
function Paid(rs: seq<Row>): int decreases |rs| { if |rs| == 0 then 0 else Paid(rs[..|rs|-1]) + rs[|rs|-1].paid }
function Short(rs: seq<Row>): int decreases |rs| { if |rs| == 0 then 0 else Short(rs[..|rs|-1]) + rs[|rs|-1].short }
function Owed(rs: seq<Row>): int decreases |rs| { if |rs| == 0 then 0 else Owed(rs[..|rs|-1]) + (if rs[|rs|-1].skipped then 0 else rs[|rs|-1].payable) }
function Skips(rs: seq<Row>): nat decreases |rs| { if |rs| == 0 then 0 else Skips(rs[..|rs|-1]) + One(rs[|rs|-1].skipped) }
function Earlier(f: Opt<string>, id: string, short: int): Opt<string> { if f.Nil? && short > 0 then Some(id) else f }
function One(skipped: bool): nat { if skipped then 1 else 0 }
function FirstShort(rs: seq<Row>): Opt<string>
  decreases |rs|
{
  if |rs| == 0 then Nil else
    var f := FirstShort(rs[..|rs|-1]);
    Earlier(f, rs[|rs|-1].tier_id, rs[|rs|-1].short)
}
function SumAbs(cs: seq<J>): int decreases |cs| { if |cs| == 0 then 0 else SumAbs(cs[..|cs|-1]) + Abs(Amount(cs[|cs|-1])) }
function SumPayable(ts: seq<J>): int decreases |ts| { if |ts| == 0 then 0 else SumPayable(ts[..|ts|-1]) + Payable(ts[|ts|-1]) }

// Trustee comparison.
function RName(r: J, i: nat): string { Str(Get(r, "tier_id"), "REPORTED-" + IntStr(i + 1)) }
function FirstNamed(rs: seq<Row>, id: string): Opt<Row>
  decreases |rs|
{ if |rs| == 0 then Nil else if rs[0].tier_id == id then Some(rs[0]) else FirstNamed(rs[1..], id) }
predicate Same(paid: int, reported: int) { paid - reported == 0 }
predicate RowAgrees(r: J, i: nat, rs: seq<Row>) {
  var m := FirstNamed(rs, RName(r, i));
  m.Some? && Same(m.x.paid, Minor(Get(r, "amount_minor_units")))
}
predicate AllReportedAgree(rep: seq<J>, rs: seq<Row>) { forall i :: 0 <= i < |rep| ==> RowAgrees(rep[i], i, rs) }
predicate EveryTierReported(rep: seq<J>, rs: seq<Row>) { forall k :: 0 <= k < |rs| ==> exists i :: 0 <= i < |rep| && RName(rep[i], i) == rs[k].tier_id }
predicate Supplied(pp: J) { |Arr(Get(pp, "trustee_reported_distribution"))| > 0 }
predicate Complete(pp: J) {
  Filled(Get(pp, "currency")) && Filled(Get(pp, "deal_ref")) && Filled(Get(pp, "indenture_ref")) && Filled(Get(pp, "period_collections")) && Filled(Get(pp, "period_label")) && Filled(Get(pp, "tiers")) && Filled(Get(pp, "triggers")) && Filled(Get(pp, "trustee_reported_distribution"))
}
function Verdict(tiers: nat, supplied: bool, complete: bool, agree: bool): string {
  if tiers == 0 || !supplied || !complete then "INDETERMINATE" else if agree then "MATCHES" else "DIVERGES"
}
function Loaded(pp: J): State { Load(Arr(Get(pp, "period_collections"))) }
function Waterfall(pp: J): (seq<Row>, State) {
  Run(Arr(Get(pp, "tiers")), Loaded(pp), Triggers(Arr(Get(pp, "triggers"))), DefaultPool(Loaded(pp)))
}
predicate TooLarge(pp: J) { SumAbs(Arr(Get(pp, "period_collections"))) > Max() || SumPayable(Arr(Get(pp, "tiers"))) > Max() }
predicate NoBuiltin(cs: seq<J>) { forall i :: 0 <= i < |cs| ==> !Builtin(CName(cs[i], i)) }

// Facts about every row.
predicate RowOk(r: Row) {
  (r.skipped ==> r.paid == 0 && r.short == 0)
  && (!r.skipped ==> r.paid + r.short == r.payable)
  && (!r.skipped && r.unbacked ==> r.paid == r.payable)
  && (!r.unbacked ==> 0 <= r.paid && (r.paid > 0 ==> r.paid <= r.available))
  && r.payable >= 0 && 0 <= r.paid <= r.payable
}
lemma RunFacts(ts: seq<J>, s: State, trig: map<string, bool>, dflt: string)
  ensures |Run(ts, s, trig, dflt).0| == |ts|
  ensures forall k :: 0 <= k < |ts| ==> RowOk(Run(ts, s, trig, dflt).0[k])
  ensures Paid(Run(ts, s, trig, dflt).0) + Short(Run(ts, s, trig, dflt).0) == Owed(Run(ts, s, trig, dflt).0)
  decreases |ts|
{
  if |ts| > 0 {
    RunFacts(ts[..|ts|-1], s, trig, dflt);
    var rs := Run(ts, s, trig, dflt).0;
    assert rs[..|rs|-1] == Run(ts[..|ts|-1], s, trig, dflt).0;
  }
}
ghost predicate Listed(s: State) {
  (forall i, j :: 0 <= i < j < |s.order| ==> s.order[i] != s.order[j]) && (forall k :: k in s.pools <==> k in s.order)
}
lemma SumChange(order: seq<string>, m: map<string, int>, k: string, v: int)
  requires forall i, j :: 0 <= i < j < |order| ==> order[i] != order[j]
  requires k in m
  ensures SumOf(order, m[k := v]) == SumOf(order, m) + (if k in order then v - m[k] else 0)
  decreases |order|
{
  if |order| > 0 {
    var init := order[..|order|-1];
    SumChange(init, m, k, v);
    assert order[|order|-1] == k ==> k !in init;
    assert k in order <==> k in init || order[|order|-1] == k;
  }
}
lemma LoadListed(cs: seq<J>)
  ensures Listed(Load(cs))
  ensures NoBuiltin(cs) ==> Load(cs).free == {}
  decreases |cs|
{
  if |cs| > 0 {
    var init := cs[..|cs|-1];
    LoadListed(init);
    assert NoBuiltin(cs) ==> NoBuiltin(init) by {
      if NoBuiltin(cs) { forall i | 0 <= i < |init| ensures !Builtin(CName(init[i], i)) { assert init[i] == cs[i]; } }
    }
  }
}
lemma Conserved(ts: seq<J>, s: State, trig: map<string, bool>, dflt: string)
  requires Listed(s) && s.free == {}
  ensures Listed(Run(ts, s, trig, dflt).1) && Run(ts, s, trig, dflt).1.free == {} && Run(ts, s, trig, dflt).1.order == s.order
  ensures Paid(Run(ts, s, trig, dflt).0) + SumOf(s.order, Run(ts, s, trig, dflt).1.pools) == SumOf(s.order, s.pools)
  decreases |ts|
{
  if |ts| > 0 {
    var before := Run(ts[..|ts|-1], s, trig, dflt);
    Conserved(ts[..|ts|-1], s, trig, dflt);
    var next := Step(ts[|ts|-1], |ts|-1, before.1, trig, dflt);
    var rs := before.0 + [next.0];
    assert Run(ts, s, trig, dflt) == (rs, next.1);
    assert rs[..|rs|-1] == before.0;
    var name := Str(Get(ts[|ts|-1], "collection_type"), dflt);
    if name in before.1.pools {
      SumChange(s.order, before.1.pools, name, before.1.pools[name] - next.0.paid);
    }
  }
}

datatype Out = Out(verdict: string, trustee_reported_supplied: bool, tier_count: nat, skipped_tier_count: nat, first_unfunded_tier: Opt<string>, total_collections_minor_units: int, total_paid_minor_units: int, total_shortfall_minor_units: int, residual_minor_units: int, rows: seq<Row>)
datatype Result = Outside | Done(d: Out)

method TwinCompute(pp: J) returns (o: Result)
  ensures o.Outside? <==> TooLarge(pp)
  ensures o.Done? ==> o.d.rows == Waterfall(pp).0 && o.d.tier_count == |Arr(Get(pp, "tiers"))| && |o.d.rows| == o.d.tier_count
  ensures o.Done? ==> (o.d.trustee_reported_supplied <==> Supplied(pp))
  ensures o.Done? && (o.d.tier_count == 0 || !Supplied(pp) || !Complete(pp)) ==> o.d.verdict == "INDETERMINATE"
  ensures o.Done? && o.d.tier_count > 0 && Supplied(pp) && Complete(pp) ==> (o.d.verdict == "MATCHES" <==> AllReportedAgree(Arr(Get(pp, "trustee_reported_distribution")), o.d.rows) && EveryTierReported(Arr(Get(pp, "trustee_reported_distribution")), o.d.rows))
  ensures o.Done? && o.d.tier_count > 0 && Supplied(pp) && Complete(pp) ==> o.d.verdict == "MATCHES" || o.d.verdict == "DIVERGES"
  ensures o.Done? ==> o.d.total_collections_minor_units == SumOf(Loaded(pp).order, Loaded(pp).pools)
  ensures o.Done? ==> o.d.residual_minor_units == SumOf(Waterfall(pp).1.order, Waterfall(pp).1.pools)
  ensures o.Done? ==> o.d.total_paid_minor_units == Paid(o.d.rows)
  ensures o.Done? ==> o.d.total_shortfall_minor_units == Short(o.d.rows)
  ensures o.Done? ==> o.d.total_paid_minor_units + o.d.total_shortfall_minor_units == Owed(o.d.rows)
  ensures o.Done? ==> o.d.first_unfunded_tier == FirstShort(o.d.rows)
  ensures o.Done? ==> o.d.skipped_tier_count == Skips(o.d.rows)
  ensures o.Done? ==> forall k :: 0 <= k < |o.d.rows| && o.d.rows[k].skipped ==> o.d.rows[k].paid == 0 && o.d.rows[k].short == 0
  ensures o.Done? ==> forall k :: 0 <= k < |o.d.rows| && !o.d.rows[k].skipped ==> o.d.rows[k].paid + o.d.rows[k].short == o.d.rows[k].payable
  ensures o.Done? ==> forall k :: 0 <= k < |o.d.rows| ==> 0 <= o.d.rows[k].paid <= o.d.rows[k].payable
  ensures o.Done? ==> forall k :: 0 <= k < |o.d.rows| && !o.d.rows[k].unbacked && o.d.rows[k].paid > 0 ==> o.d.rows[k].paid <= o.d.rows[k].available
  ensures o.Done? ==> forall k :: 0 <= k < |o.d.rows| && !o.d.rows[k].skipped && o.d.rows[k].unbacked ==> o.d.rows[k].paid == o.d.rows[k].payable
  ensures o.Done? && NoBuiltin(Arr(Get(pp, "period_collections"))) ==> o.d.total_paid_minor_units + o.d.residual_minor_units == o.d.total_collections_minor_units
{
  if TooLarge(pp) { return Outside; }
  var s := Loaded(pp);
  var w := Waterfall(pp);
  var ts := Arr(Get(pp, "tiers"));
  var rep := Arr(Get(pp, "trustee_reported_distribution"));
  RunFacts(ts, s, Triggers(Arr(Get(pp, "triggers"))), DefaultPool(s));
  LoadListed(Arr(Get(pp, "period_collections")));
  if NoBuiltin(Arr(Get(pp, "period_collections"))) {
    Conserved(ts, s, Triggers(Arr(Get(pp, "triggers"))), DefaultPool(s));
  }
  var agree := AllReportedAgree(rep, w.0) && EveryTierReported(rep, w.0);
  var verdict := Verdict(|ts|, Supplied(pp), Complete(pp), agree);
  assert "MATCHES"[0] != "DIVERGES"[0];
  o := Done(Out(verdict, Supplied(pp), |ts|, Skips(w.0), FirstShort(w.0), SumOf(s.order, s.pools), Paid(w.0), Short(w.0), SumOf(w.1.order, w.1.pools), w.0));
}

lemma ExamplePay()
  ensures Pay(false, false, 300, 500) == 300 && Pay(false, false, -5, 500) == 0 && Pay(false, false, 900, 500) == 500
  ensures Pay(true, false, 900, 500) == 0 && Pay(false, true, 0, 500) == 500
{ }
lemma ExampleBuiltin()
  ensures Builtin("toString") && Builtin("__proto__") && !Builtin("interest")
  ensures Add(State([], map[], {}), "toString", 7) == State([], map[], {"toString"})
  ensures Add(State([], map[], {}), "__proto__", 7) == State([], map[], {})
  ensures Add(State(["a"], map["a" := 2], {}), "a", 3) == State(["a"], map["a" := 5], {})
{ }
lemma ExampleAmounts()
  ensures Minor(JNum(1.5)) == 0 && Minor(JNum(9007199254740991.0)) == 9007199254740991 && Minor(JNum(9007199254740992.0)) == 0
  ensures Payable(JO([], map["amount_due_minor_units" := JNum(100.0), "cap_minor_units" := JNum(60.0)])) == 60
  ensures Payable(JO([], map["amount_due_minor_units" := JNum(-100.0)])) == 0
{ }
lemma ExampleTriggers()
  ensures Declare(map[], "toString", JB(true)) == map["toString" := true] && Declare(map[], "__proto__", JB(true)) == map[]
  ensures Declare(map[], "t", JS("true")) == map["t" := false] && Declare(map[], "t", JN) == map["t" := false]
  ensures Stops("t", map["t" := true]) && !Stops("t", map["t" := false]) && !Stops("t", map[])
{ }
lemma ExampleCounts()
  ensures Earlier(Nil, "A", 1) == Some("A") && Earlier(Some("A"), "B", 1) == Some("A") && Earlier(Nil, "A", 0) == Nil
  ensures One(true) == 1 && One(false) == 0
  ensures Same(5, 5) && !Same(6, 5) && !Same(4, 5)
{ }
lemma ExampleVerdict()
  ensures Verdict(1, true, true, true) == "MATCHES" && Verdict(1, true, true, false) == "DIVERGES"
  ensures Verdict(0, true, true, true) == "INDETERMINATE" && Verdict(1, false, true, true) == "INDETERMINATE" && Verdict(1, true, false, true) == "INDETERMINATE"
{ }

method AssertSpec(pp: J)
{
  hide *;
  var o := TwinCompute(pp);
  assert o.Outside? <==> TooLarge(pp);
  assert o.Done? ==> o.d.rows == Waterfall(pp).0 && o.d.tier_count == |Arr(Get(pp, "tiers"))| && |o.d.rows| == o.d.tier_count;
  assert o.Done? ==> (o.d.trustee_reported_supplied <==> Supplied(pp));
  assert o.Done? && (o.d.tier_count == 0 || !Supplied(pp) || !Complete(pp)) ==> o.d.verdict == "INDETERMINATE";
  assert o.Done? && o.d.tier_count > 0 && Supplied(pp) && Complete(pp) ==> (o.d.verdict == "MATCHES" <==> AllReportedAgree(Arr(Get(pp, "trustee_reported_distribution")), o.d.rows) && EveryTierReported(Arr(Get(pp, "trustee_reported_distribution")), o.d.rows));
  assert o.Done? && o.d.tier_count > 0 && Supplied(pp) && Complete(pp) ==> o.d.verdict == "MATCHES" || o.d.verdict == "DIVERGES";
  assert o.Done? ==> o.d.total_collections_minor_units == SumOf(Loaded(pp).order, Loaded(pp).pools);
  assert o.Done? ==> o.d.residual_minor_units == SumOf(Waterfall(pp).1.order, Waterfall(pp).1.pools);
  assert o.Done? ==> o.d.total_paid_minor_units == Paid(o.d.rows);
  assert o.Done? ==> o.d.total_shortfall_minor_units == Short(o.d.rows);
  assert o.Done? ==> o.d.total_paid_minor_units + o.d.total_shortfall_minor_units == Owed(o.d.rows);
  assert o.Done? ==> o.d.first_unfunded_tier == FirstShort(o.d.rows);
  assert o.Done? ==> o.d.skipped_tier_count == Skips(o.d.rows);
  assert o.Done? ==> forall k :: 0 <= k < |o.d.rows| && o.d.rows[k].skipped ==> o.d.rows[k].paid == 0 && o.d.rows[k].short == 0;
  assert o.Done? ==> forall k :: 0 <= k < |o.d.rows| && !o.d.rows[k].skipped ==> o.d.rows[k].paid + o.d.rows[k].short == o.d.rows[k].payable;
  assert o.Done? ==> forall k :: 0 <= k < |o.d.rows| ==> 0 <= o.d.rows[k].paid <= o.d.rows[k].payable;
  assert o.Done? ==> forall k :: 0 <= k < |o.d.rows| && !o.d.rows[k].unbacked && o.d.rows[k].paid > 0 ==> o.d.rows[k].paid <= o.d.rows[k].available;
  assert o.Done? ==> forall k :: 0 <= k < |o.d.rows| && !o.d.rows[k].skipped && o.d.rows[k].unbacked ==> o.d.rows[k].paid == o.d.rows[k].payable;
  assert o.Done? && NoBuiltin(Arr(Get(pp, "period_collections"))) ==> o.d.total_paid_minor_units + o.d.residual_minor_units == o.d.total_collections_minor_units;
}
