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

function Read(t: J, k: string, def: string): string
{
  var j := Get(t, k);
  if j.JS? then j.s else if j.JB? then (if j.b then "true" else "false") else def
}
function Trades(p: J): seq<J>
{
  if Get(p, "trades").JA? then Get(p, "trades").a else []
}

function Ssi(t: J, fl: real -> real): real { if Read(t, "ssi_match_status", "matched") == "mismatched" then fl(0.45) else if Read(t, "ssi_match_status", "matched") == "missing" then fl(0.65) else 0.0 }

function Liq(t: J, fl: real -> real): real { if Read(t, "liquidity_tier", "liquid") == "semi_liquid" then fl(0.15) else if Read(t, "liquidity_tier", "liquid") == "illiquid" then fl(0.30) else 0.0 }

function Cpty(t: J, fl: real -> real): real { if Read(t, "counterparty_fail_band", "low") == "med" then fl(0.15) else if Read(t, "counterparty_fail_band", "low") == "high" then fl(0.30) else 0.0 }

function Deadline(t: J, fl: real -> real): real { if Read(t, "deadline_proximity", "ample") == "tight" then fl(0.20) else if Read(t, "deadline_proximity", "ample") == "breached" then fl(0.50) else 0.0 }

function Part(t: J, fl: real -> real): real { if Read(t, "partial_available", "true") == "true" then fl(-0.05) else if Read(t, "partial_available", "true") == "false" then 0.0 else 0.0 }

function Inv(t: J, fl: real -> real): real { if Read(t, "inventory_status", "long") == "short" then fl(0.20) else if Read(t, "inventory_status", "long") == "uncertain" then fl(0.10) else 0.0 }

predicate CoveredTrade(t: J) { t.JO? &&
  ((Get(t, "ssi_match_status").JU? || Get(t, "ssi_match_status").JN? || Get(t, "ssi_match_status").JS?) && (Read(t, "ssi_match_status", "matched") == "matched" || Read(t, "ssi_match_status", "matched") == "mismatched" || Read(t, "ssi_match_status", "matched") == "missing")) &&
  ((Get(t, "liquidity_tier").JU? || Get(t, "liquidity_tier").JN? || Get(t, "liquidity_tier").JS?) && (Read(t, "liquidity_tier", "liquid") == "liquid" || Read(t, "liquidity_tier", "liquid") == "semi_liquid" || Read(t, "liquidity_tier", "liquid") == "illiquid")) &&
  ((Get(t, "counterparty_fail_band").JU? || Get(t, "counterparty_fail_band").JN? || Get(t, "counterparty_fail_band").JS?) && (Read(t, "counterparty_fail_band", "low") == "low" || Read(t, "counterparty_fail_band", "low") == "med" || Read(t, "counterparty_fail_band", "low") == "high")) &&
  ((Get(t, "deadline_proximity").JU? || Get(t, "deadline_proximity").JN? || Get(t, "deadline_proximity").JS?) && (Read(t, "deadline_proximity", "ample") == "ample" || Read(t, "deadline_proximity", "ample") == "tight" || Read(t, "deadline_proximity", "ample") == "breached")) &&
  ((Get(t, "partial_available").JU? || Get(t, "partial_available").JN? || Get(t, "partial_available").JS? || Get(t, "partial_available").JB?) && (Read(t, "partial_available", "true") == "true" || Read(t, "partial_available", "true") == "false")) &&
  ((Get(t, "inventory_status").JU? || Get(t, "inventory_status").JN? || Get(t, "inventory_status").JS?) && (Read(t, "inventory_status", "long") == "long" || Read(t, "inventory_status", "long") == "short" || Read(t, "inventory_status", "long") == "uncertain"))
}

predicate OutsideInput(p: J)
{
  !p.JO? || !(Get(p, "trades").JU? || Get(p, "trades").JA?) ||
  (exists i :: 0 <= i < |Trades(p)| && !CoveredTrade(Trades(p)[i]))
}
function Clamp(x: real): real { if x < 0.0 then 0.0 else if x > 1.0 then 1.0 else x }
function Fix(x: real, scale: real, fl: real -> real): real
  requires scale > 0.0
{ fl((x * scale + 0.5).Floor as real / scale) }
function Band(score: real, fl: real -> real): string
{
  if score >= fl(0.70) then "VERY_HIGH" else if score >= 0.50 then "HIGH"
  else if score >= fl(0.30) then "MEDIUM" else if score >= fl(0.10) then "LOW" else "NEGLIGIBLE"
}
datatype Row = Row(trade_index: nat, fail_probability_band: string, fail_probability_score: real)
datatype Out = Out(scored_trades: seq<Row>, batch_fail_rate_estimate: real, trade_count: nat)
datatype Result = Outside | Done(d: Out)
opaque function High(rows: seq<Row>): nat
  decreases |rows|
{
  if |rows| == 0 then 0 else (High(rows[..|rows|-1]) +
    (if rows[|rows|-1].fail_probability_band == "HIGH" || rows[|rows|-1].fail_probability_band == "VERY_HIGH" then 1 else 0))
}

function Raw(t: J, fl: real -> real): real { Clamp(fl(fl(fl(fl(fl(fl(0.0 + Ssi(t, fl)) + Liq(t, fl)) + Cpty(t, fl)) + Deadline(t, fl)) + Part(t, fl)) + Inv(t, fl))) }

method Score(t: J, i: nat, fl: real -> real) returns (r: Row)
  ensures r.trade_index == i
  ensures r.fail_probability_score == Fix(Raw(t, fl), 1000.0, fl)
  ensures (r.fail_probability_band == "VERY_HIGH" <==> Raw(t, fl) >= fl(0.70))
  ensures (r.fail_probability_band == "HIGH" <==> !(Raw(t, fl) >= fl(0.70)) && Raw(t, fl) >= 0.50)
  ensures (r.fail_probability_band == "MEDIUM" <==> !(Raw(t, fl) >= fl(0.70)) && !(Raw(t, fl) >= 0.50) && Raw(t, fl) >= fl(0.30))
  ensures (r.fail_probability_band == "LOW" <==> !(Raw(t, fl) >= fl(0.70)) && !(Raw(t, fl) >= 0.50) && !(Raw(t, fl) >= fl(0.30)) && Raw(t, fl) >= fl(0.10))
  ensures (r.fail_probability_band == "NEGLIGIBLE" <==> !(Raw(t, fl) >= fl(0.70)) && !(Raw(t, fl) >= 0.50) && !(Raw(t, fl) >= fl(0.30)) && !(Raw(t, fl) >= fl(0.10)))
{
  var x := Raw(t, fl);
  r := Row(i, Band(x, fl), Fix(x, 1000.0, fl));
}

method TwinCompute(p: J, fl: real -> real) returns (o: Result)
  ensures o.Outside? <==> OutsideInput(p)
  ensures o.Done? ==> o.d.trade_count == |Trades(p)|
  ensures o.Done? ==> |o.d.scored_trades| == |Trades(p)|
  ensures o.Done? ==> o.d.batch_fail_rate_estimate == (if |Trades(p)| == 0 then 0.0 else Fix(fl(fl(Div(High(o.d.scored_trades) as real, |Trades(p)| as real)) * 100.0), 10.0, fl))
  ensures o.Done? ==> (forall j :: 0 <= j < |o.d.scored_trades| && j < |Trades(p)| ==> o.d.scored_trades[j].trade_index == j)
  ensures o.Done? ==> (forall j :: 0 <= j < |o.d.scored_trades| && j < |Trades(p)| ==> o.d.scored_trades[j].fail_probability_score == Fix(Raw(Trades(p)[j], fl), 1000.0, fl))
  ensures o.Done? ==> (forall j :: 0 <= j < |o.d.scored_trades| && j < |Trades(p)| ==> (o.d.scored_trades[j].fail_probability_band == "VERY_HIGH" <==> Raw(Trades(p)[j], fl) >= fl(0.70)))
  ensures o.Done? ==> (forall j :: 0 <= j < |o.d.scored_trades| && j < |Trades(p)| ==> (o.d.scored_trades[j].fail_probability_band == "HIGH" <==> !(Raw(Trades(p)[j], fl) >= fl(0.70)) && Raw(Trades(p)[j], fl) >= 0.50))
  ensures o.Done? ==> (forall j :: 0 <= j < |o.d.scored_trades| && j < |Trades(p)| ==> (o.d.scored_trades[j].fail_probability_band == "MEDIUM" <==> !(Raw(Trades(p)[j], fl) >= fl(0.70)) && !(Raw(Trades(p)[j], fl) >= 0.50) && Raw(Trades(p)[j], fl) >= fl(0.30)))
  ensures o.Done? ==> (forall j :: 0 <= j < |o.d.scored_trades| && j < |Trades(p)| ==> (o.d.scored_trades[j].fail_probability_band == "LOW" <==> !(Raw(Trades(p)[j], fl) >= fl(0.70)) && !(Raw(Trades(p)[j], fl) >= 0.50) && !(Raw(Trades(p)[j], fl) >= fl(0.30)) && Raw(Trades(p)[j], fl) >= fl(0.10)))
  ensures o.Done? ==> (forall j :: 0 <= j < |o.d.scored_trades| && j < |Trades(p)| ==> (o.d.scored_trades[j].fail_probability_band == "NEGLIGIBLE" <==> !(Raw(Trades(p)[j], fl) >= fl(0.70)) && !(Raw(Trades(p)[j], fl) >= 0.50) && !(Raw(Trades(p)[j], fl) >= fl(0.30)) && !(Raw(Trades(p)[j], fl) >= fl(0.10))))
{
  if OutsideInput(p) { return Outside; }
  var ts := Trades(p);
  var rows: seq<Row> := [];
  while |rows| < |ts|
    invariant |rows| <= |ts|
    invariant forall j :: 0 <= j < |rows| && j < |ts| ==> rows[j].trade_index == j
    invariant forall j :: 0 <= j < |rows| && j < |ts| ==> rows[j].fail_probability_score == Fix(Raw(ts[j], fl), 1000.0, fl)
    invariant forall j :: 0 <= j < |rows| && j < |ts| ==> (rows[j].fail_probability_band == "VERY_HIGH" <==> Raw(ts[j], fl) >= fl(0.70))
    invariant forall j :: 0 <= j < |rows| && j < |ts| ==> (rows[j].fail_probability_band == "HIGH" <==> !(Raw(ts[j], fl) >= fl(0.70)) && Raw(ts[j], fl) >= 0.50)
    invariant forall j :: 0 <= j < |rows| && j < |ts| ==> (rows[j].fail_probability_band == "MEDIUM" <==> !(Raw(ts[j], fl) >= fl(0.70)) && !(Raw(ts[j], fl) >= 0.50) && Raw(ts[j], fl) >= fl(0.30))
    invariant forall j :: 0 <= j < |rows| && j < |ts| ==> (rows[j].fail_probability_band == "LOW" <==> !(Raw(ts[j], fl) >= fl(0.70)) && !(Raw(ts[j], fl) >= 0.50) && !(Raw(ts[j], fl) >= fl(0.30)) && Raw(ts[j], fl) >= fl(0.10))
    invariant forall j :: 0 <= j < |rows| && j < |ts| ==> (rows[j].fail_probability_band == "NEGLIGIBLE" <==> !(Raw(ts[j], fl) >= fl(0.70)) && !(Raw(ts[j], fl) >= 0.50) && !(Raw(ts[j], fl) >= fl(0.30)) && !(Raw(ts[j], fl) >= fl(0.10)))
    decreases |ts| - |rows|
  {
    var r := Score(ts[|rows|], |rows|, fl);
    rows := rows + [r];
  }
  var k := High(rows);
  var batch := if |ts| == 0 then 0.0 else Fix(fl(fl(Div(k as real, |ts| as real)) * 100.0), 10.0, fl);
  o := Done(Out(rows, batch, |ts|));
}

lemma ExampleCutoffs()
  ensures Band(0.70, x => x) == "VERY_HIGH" && Band(0.50, x => x) == "HIGH"
  ensures Band(0.30, x => x) == "MEDIUM" && Band(0.10, x => x) == "LOW" && Band(0.099, x => x) == "NEGLIGIBLE"
  ensures Clamp(-0.1) == 0.0 && Clamp(1.2) == 1.0 && Clamp(0.4) == 0.4
  ensures Fix(0.1455, 1000.0, x => x) == 0.146
{
}
lemma ExampleHigh()
  ensures High([Row(0, "HIGH", 0.5), Row(1, "VERY_HIGH", 0.7), Row(2, "MEDIUM", 0.3)]) == 2
{
  reveal High();
  assert High([Row(0, "HIGH", 0.5)]) == 1;
  assert High([Row(0, "HIGH", 0.5), Row(1, "VERY_HIGH", 0.7)]) == 2;
}

lemma ExampleSsi0()
  ensures Ssi(JO(["ssi_match_status"], map["ssi_match_status" := JS("mismatched")]), x => x) == 0.45
{
}

lemma ExampleSsi1()
  ensures Ssi(JO(["ssi_match_status"], map["ssi_match_status" := JS("missing")]), x => x) == 0.65
{
}

lemma ExampleLiq0()
  ensures Liq(JO(["liquidity_tier"], map["liquidity_tier" := JS("semi_liquid")]), x => x) == 0.15
{
}

lemma ExampleLiq1()
  ensures Liq(JO(["liquidity_tier"], map["liquidity_tier" := JS("illiquid")]), x => x) == 0.30
{
}

lemma ExampleCpty0()
  ensures Cpty(JO(["counterparty_fail_band"], map["counterparty_fail_band" := JS("med")]), x => x) == 0.15
{
}

lemma ExampleCpty1()
  ensures Cpty(JO(["counterparty_fail_band"], map["counterparty_fail_band" := JS("high")]), x => x) == 0.30
{
}

lemma ExampleDeadline0()
  ensures Deadline(JO(["deadline_proximity"], map["deadline_proximity" := JS("tight")]), x => x) == 0.20
{
}

lemma ExampleDeadline1()
  ensures Deadline(JO(["deadline_proximity"], map["deadline_proximity" := JS("breached")]), x => x) == 0.50
{
}

lemma ExamplePart0()
  ensures Part(JO(["partial_available"], map["partial_available" := JS("true")]), x => x) == -0.05
{
}

lemma ExamplePart1()
  ensures Part(JO(["partial_available"], map["partial_available" := JS("false")]), x => x) == 0.0
{
}

lemma ExampleInv0()
  ensures Inv(JO(["inventory_status"], map["inventory_status" := JS("short")]), x => x) == 0.20
{
}

lemma ExampleInv1()
  ensures Inv(JO(["inventory_status"], map["inventory_status" := JS("uncertain")]), x => x) == 0.10
{
}

method AssertSpec(p: J, fl: real -> real)
{
  hide *;
  var o := TwinCompute(p, fl);
  assert o.Outside? <==> OutsideInput(p);
  assert o.Done? ==> o.d.trade_count == |Trades(p)|;
  assert o.Done? ==> |o.d.scored_trades| == |Trades(p)|;
  assert o.Done? ==> o.d.batch_fail_rate_estimate == (if |Trades(p)| == 0 then 0.0 else Fix(fl(fl(Div(High(o.d.scored_trades) as real, |Trades(p)| as real)) * 100.0), 10.0, fl));
  assert o.Done? ==> (forall j :: 0 <= j < |o.d.scored_trades| && j < |Trades(p)| ==> o.d.scored_trades[j].trade_index == j);
  assert o.Done? ==> (forall j :: 0 <= j < |o.d.scored_trades| && j < |Trades(p)| ==> o.d.scored_trades[j].fail_probability_score == Fix(Raw(Trades(p)[j], fl), 1000.0, fl));
  assert o.Done? ==> (forall j :: 0 <= j < |o.d.scored_trades| && j < |Trades(p)| ==> (o.d.scored_trades[j].fail_probability_band == "VERY_HIGH" <==> Raw(Trades(p)[j], fl) >= fl(0.70)));
  assert o.Done? ==> (forall j :: 0 <= j < |o.d.scored_trades| && j < |Trades(p)| ==> (o.d.scored_trades[j].fail_probability_band == "HIGH" <==> !(Raw(Trades(p)[j], fl) >= fl(0.70)) && Raw(Trades(p)[j], fl) >= 0.50));
  assert o.Done? ==> (forall j :: 0 <= j < |o.d.scored_trades| && j < |Trades(p)| ==> (o.d.scored_trades[j].fail_probability_band == "MEDIUM" <==> !(Raw(Trades(p)[j], fl) >= fl(0.70)) && !(Raw(Trades(p)[j], fl) >= 0.50) && Raw(Trades(p)[j], fl) >= fl(0.30)));
  assert o.Done? ==> (forall j :: 0 <= j < |o.d.scored_trades| && j < |Trades(p)| ==> (o.d.scored_trades[j].fail_probability_band == "LOW" <==> !(Raw(Trades(p)[j], fl) >= fl(0.70)) && !(Raw(Trades(p)[j], fl) >= 0.50) && !(Raw(Trades(p)[j], fl) >= fl(0.30)) && Raw(Trades(p)[j], fl) >= fl(0.10)));
  assert o.Done? ==> (forall j :: 0 <= j < |o.d.scored_trades| && j < |Trades(p)| ==> (o.d.scored_trades[j].fail_probability_band == "NEGLIGIBLE" <==> !(Raw(Trades(p)[j], fl) >= fl(0.70)) && !(Raw(Trades(p)[j], fl) >= 0.50) && !(Raw(Trades(p)[j], fl) >= fl(0.30)) && !(Raw(Trades(p)[j], fl) >= fl(0.10))));
}
