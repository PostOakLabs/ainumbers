// art-43-arc-cpn-model: cost of a payment corridor on an incumbent rail against a flat network fee.
// Exact arithmetic over Dafny reals. Inputs arrive tagged with their JSON type.

datatype Js = JUndef | JNull | JBool(b: bool) | JNum(n: real) | JStr(s: seq<char>) | JOther

// Number(v), for the shapes this model covers
function Num(v: Js): real
{
  if v.JNum? then v.n else if v.JBool? && v.b then 1.0 else 0.0
}

// decimal rounding to a scale of k, halves away from zero
function {:opaque} Round(v: real, k: real): real
  requires k > 0.0
{
  if v >= 0.0 then ((v * k + 0.5).Floor as real) / k else -(((-v * k + 0.5).Floor as real) / k)
}

// the rail name as a lookup key; non-text values never name a rail
function Key(r: Js): seq<char>
{
  if r.JUndef? then "swift" else if r.JStr? then r.s else ""
}

predicate Inherited(s: seq<char>)
{
  s in {"constructor", "toString", "toLocaleString", "valueOf", "hasOwnProperty", "isPrototypeOf", "propertyIsEnumerable", "__proto__", "__defineGetter__", "__defineSetter__", "__lookupGetter__", "__lookupSetter__"}
}

predicate Plain(v: Js)
{
  !v.JStr? && !v.JOther?
}

// incumbent cost of one payment
function Incumbent(rail: Js, amount: Js, spread: Js): real
{
  var k := Key(rail);
  var tx := Num(amount);
  var fx := if !spread.JUndef? then Num(spread) else if k == "swift" then 150.0 else if k == "card" then 100.0 else 0.0;
  var fixedFee := if k == "ach" then 0.26 else if k == "sepa" then 0.09 else if k == "card" then 0.10 else if k == "rtp" then 0.045 else 18.0;
  var pct := if k == "ach" || k == "sepa" then 0.0 else if k == "card" then 0.015 else if k == "rtp" then 0.0005 else 0.001;
  fixedFee + tx * pct + tx * (fx / 10000.0)
}

datatype Out = Out(
  out_of_domain: bool,
  verdict: seq<char>,
  rail: Js,
  per_tx_incumbent_usd: real,
  per_tx_cpn_usd: real,
  per_tx_saving_usd: real,
  saving_bps: real,
  fx_spread_bps_applied: real,
  monthly_saving_usd: real,
  annual_saving_usd: real,
  npv_3yr_usd: real,
  impl_cost_usd: real,
  break_even_null: bool,
  break_even_months: real,
  compliance_flags: seq<seq<char>>
)

method TwinCompute(rail: Js, amount: Js, volume: Js, spread: Js, months: Js, fee: Js) returns (o: Out)
  ensures o.out_of_domain <==> rail.JOther? || (rail.JStr? && Inherited(rail.s)) || !Plain(amount) || !Plain(volume) || !Plain(spread) || !Plain(months) || !Plain(fee)
  ensures o.rail == if rail.JUndef? then JStr("swift") else rail
  ensures o.fx_spread_bps_applied == if !spread.JUndef? then Num(spread) else if Key(rail) == "swift" then 150.0 else if Key(rail) == "card" then 100.0 else 0.0
  ensures o.per_tx_incumbent_usd == Round(Incumbent(rail, amount, spread), 1000000.0)
  ensures o.per_tx_cpn_usd == Round(if fee.JUndef? then 0.01 else Num(fee), 1000000.0)
  ensures o.per_tx_saving_usd == Round(Incumbent(rail, amount, spread) - (if fee.JUndef? then 0.01 else Num(fee)), 1000000.0)
  ensures o.saving_bps == Round(if Num(amount) > 0.0 then (Incumbent(rail, amount, spread) - (if fee.JUndef? then 0.01 else Num(fee))) / Num(amount) * 10000.0 else 0.0, 100.0)
  ensures o.monthly_saving_usd == Round((Incumbent(rail, amount, spread) - (if fee.JUndef? then 0.01 else Num(fee))) * Num(volume), 100.0)
  ensures o.annual_saving_usd == Round((Incumbent(rail, amount, spread) - (if fee.JUndef? then 0.01 else Num(fee))) * Num(volume) * 12.0, 100.0)
  ensures o.impl_cost_usd == Round((if Num(months) == 0.0 then 3.0 else Num(months)) * 12000.0, 100.0)
  ensures o.npv_3yr_usd == Round((Incumbent(rail, amount, spread) - (if fee.JUndef? then 0.01 else Num(fee))) * Num(volume) * 12.0 * 3.0 - (if Num(months) == 0.0 then 3.0 else Num(months)) * 12000.0, 100.0)
  ensures o.break_even_null <==> (Incumbent(rail, amount, spread) - (if fee.JUndef? then 0.01 else Num(fee))) * Num(volume) * 12.0 <= 0.0
  ensures var a := (Incumbent(rail, amount, spread) - (if fee.JUndef? then 0.01 else Num(fee))) * Num(volume) * 12.0; a > 0.0 ==> o.break_even_months == Round((if Num(months) == 0.0 then 3.0 else Num(months)) * 12000.0 / (a / 12.0), 10.0)
  ensures var a := (Incumbent(rail, amount, spread) - (if fee.JUndef? then 0.01 else Num(fee))) * Num(volume) * 12.0; o.verdict == if a >= 60000.0 && (if Num(months) == 0.0 then 3.0 else Num(months)) * 12000.0 / (a / 12.0) <= 12.0 then "MIGRATE" else if a >= 10000.0 && (if Num(months) == 0.0 then 3.0 else Num(months)) * 12000.0 / (a / 12.0) <= 24.0 then "EVALUATE" else "HOLD"
  ensures o.compliance_flags == [if o.verdict == "MIGRATE" then "ARC_CPN_MIGRATION_RECOMMENDED" else if o.verdict == "EVALUATE" then "ARC_CPN_EVALUATION_RECOMMENDED" else "ARC_CPN_HOLD"] + (if o.fx_spread_bps_applied > 100.0 then ["PFMI_P4_FX_COST_HIGH"] else [])
{
  var ood := rail.JOther? || (rail.JStr? && Inherited(rail.s)) || !Plain(amount) || !Plain(volume) || !Plain(spread) || !Plain(months) || !Plain(fee);
  var echo := if rail.JUndef? then JStr("swift") else rail;
  var k := Key(rail);
  var fx := if !spread.JUndef? then Num(spread) else if k == "swift" then 150.0 else if k == "card" then 100.0 else 0.0;
  var tx := Num(amount);
  var vol := Num(volume);
  var impl := if Num(months) == 0.0 then 3.0 else Num(months);
  var cpn := if fee.JUndef? then 0.01 else Num(fee);
  var inc := Incumbent(rail, amount, spread);
  var saving := inc - cpn;
  var bps := if tx > 0.0 then saving / tx * 10000.0 else 0.0;
  var monthly := saving * vol;
  var annual := monthly * 12.0;
  assert saving == Incumbent(rail, amount, spread) - (if fee.JUndef? then 0.01 else Num(fee));
  assert monthly == (Incumbent(rail, amount, spread) - (if fee.JUndef? then 0.01 else Num(fee))) * Num(volume);
  var cost := impl * 12000.0;
  var finite := annual > 0.0;
  var be := if finite then cost / (annual / 12.0) else 0.0;
  var npv := annual * 3.0 - cost;
  var verdict := "HOLD";
  if finite && annual >= 60000.0 && be <= 12.0 {
    verdict := "MIGRATE";
  } else if finite && annual >= 10000.0 && be <= 24.0 {
    verdict := "EVALUATE";
  }
  var flags := [if verdict == "MIGRATE" then "ARC_CPN_MIGRATION_RECOMMENDED" else if verdict == "EVALUATE" then "ARC_CPN_EVALUATION_RECOMMENDED" else "ARC_CPN_HOLD"];
  if fx > 100.0 {
    flags := flags + ["PFMI_P4_FX_COST_HIGH"];
  }
  assert Round(monthly, 100.0) == Round((Incumbent(rail, amount, spread) - (if fee.JUndef? then 0.01 else Num(fee))) * Num(volume), 100.0);
  o := Out(ood, verdict, echo, Round(inc, 1000000.0), Round(cpn, 1000000.0), Round(saving, 1000000.0), Round(bps, 100.0), fx,
    Round(monthly, 100.0), Round(annual, 100.0), Round(npv, 100.0), Round(cost, 100.0), !finite, Round(be, 10.0), flags);
}

method TwinComputeFull(rail: Js, amount: Js, volume: Js, spread: Js, months: Js, fee: Js) returns (o: Out)
{
  o := TwinCompute(rail, amount, volume, spread, months, fee);
}

method AssertSpec(rail: Js, amount: Js, volume: Js, spread: Js, months: Js, fee: Js)
{
  var o := TwinCompute(rail, amount, volume, spread, months, fee);
  assert o.out_of_domain <==> rail.JOther? || (rail.JStr? && Inherited(rail.s)) || !Plain(amount) || !Plain(volume) || !Plain(spread) || !Plain(months) || !Plain(fee);
  assert o.rail == if rail.JUndef? then JStr("swift") else rail;
  assert o.fx_spread_bps_applied == if !spread.JUndef? then Num(spread) else if Key(rail) == "swift" then 150.0 else if Key(rail) == "card" then 100.0 else 0.0;
  assert o.per_tx_incumbent_usd == Round(Incumbent(rail, amount, spread), 1000000.0);
  assert o.per_tx_cpn_usd == Round(if fee.JUndef? then 0.01 else Num(fee), 1000000.0);
  assert o.per_tx_saving_usd == Round(Incumbent(rail, amount, spread) - (if fee.JUndef? then 0.01 else Num(fee)), 1000000.0);
  assert o.saving_bps == Round(if Num(amount) > 0.0 then (Incumbent(rail, amount, spread) - (if fee.JUndef? then 0.01 else Num(fee))) / Num(amount) * 10000.0 else 0.0, 100.0);
  assert o.monthly_saving_usd == Round((Incumbent(rail, amount, spread) - (if fee.JUndef? then 0.01 else Num(fee))) * Num(volume), 100.0);
  assert o.annual_saving_usd == Round((Incumbent(rail, amount, spread) - (if fee.JUndef? then 0.01 else Num(fee))) * Num(volume) * 12.0, 100.0);
  assert o.impl_cost_usd == Round((if Num(months) == 0.0 then 3.0 else Num(months)) * 12000.0, 100.0);
  assert o.npv_3yr_usd == Round((Incumbent(rail, amount, spread) - (if fee.JUndef? then 0.01 else Num(fee))) * Num(volume) * 12.0 * 3.0 - (if Num(months) == 0.0 then 3.0 else Num(months)) * 12000.0, 100.0);
  assert o.break_even_null <==> (Incumbent(rail, amount, spread) - (if fee.JUndef? then 0.01 else Num(fee))) * Num(volume) * 12.0 <= 0.0;
  assert var a := (Incumbent(rail, amount, spread) - (if fee.JUndef? then 0.01 else Num(fee))) * Num(volume) * 12.0; a > 0.0 ==> o.break_even_months == Round((if Num(months) == 0.0 then 3.0 else Num(months)) * 12000.0 / (a / 12.0), 10.0);
  assert var a := (Incumbent(rail, amount, spread) - (if fee.JUndef? then 0.01 else Num(fee))) * Num(volume) * 12.0; o.verdict == if a >= 60000.0 && (if Num(months) == 0.0 then 3.0 else Num(months)) * 12000.0 / (a / 12.0) <= 12.0 then "MIGRATE" else if a >= 10000.0 && (if Num(months) == 0.0 then 3.0 else Num(months)) * 12000.0 / (a / 12.0) <= 24.0 then "EVALUATE" else "HOLD";
  assert o.compliance_flags == [if o.verdict == "MIGRATE" then "ARC_CPN_MIGRATION_RECOMMENDED" else if o.verdict == "EVALUATE" then "ARC_CPN_EVALUATION_RECOMMENDED" else "ARC_CPN_HOLD"] + (if o.fx_spread_bps_applied > 100.0 then ["PFMI_P4_FX_COST_HIGH"] else []);
}

// a rounded value is within half a unit of the value
lemma RoundNear(v: real, k: real)
  requires k == 100.0
  ensures v - 0.005 <= Round(v, k) <= v + 0.005
{
  reveal Round();
}

lemma RoundOdd(v: real, k: real)
  requires k > 0.0 && v > 0.0
  ensures Round(-v, k) == -Round(v, k)
{
  reveal Round();
}
