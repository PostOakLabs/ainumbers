// art-46-arc-paymaster-model: cost of a user operation paid in gas on one chain against a stablecoin
// fee on another. Exact arithmetic over Dafny reals. Inputs arrive tagged with their JSON type.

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

// the figure used when a field is absent is d
function {:opaque} Eff(v: Js, d: real): real
{
  if v.JUndef? then d else Num(v)
}

// a count of zero or an absent count is replaced by d
function {:opaque} NonZero(v: Js, d: real): real
{
  if v.JUndef? || Num(v) == 0.0 then d else Num(v)
}

// the sponsored percentage, held between 0 and 100
function {:opaque} Pct(v: Js): real
{
  if Eff(v, 0.0) < 0.0 then 0.0 else if Eff(v, 0.0) > 100.0 then 100.0 else Eff(v, 0.0)
}

predicate Plain(v: Js)
{
  !v.JStr? && !v.JOther?
}

datatype Out = Out(
  out_of_domain: bool,
  verdict: seq<char>,
  eth_cost_per_uop_usd: real,
  arc_cost_per_uop_full_usd: real,
  arc_cost_per_uop_user_usd: real,
  arc_cost_per_uop_merchant_usd: real,
  saving_per_uop_usd: real,
  saving_bps: real,
  monthly_saving_usd: real,
  annual_saving_usd: real,
  impl_cost_usd: real,
  break_even_null: bool,
  break_even_months: real,
  compliance_flags: seq<seq<char>>
)

method TwinCompute(gas: Js, price: Js, eth: Js, arc: Js, uops: Js, spons: Js, months: Js) returns (o: Out)
  ensures o.out_of_domain <==> !Plain(gas) || !Plain(price) || !Plain(eth) || !Plain(arc) || !Plain(uops) || !Plain(spons) || !Plain(months)
  ensures o.eth_cost_per_uop_usd == Round((Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)), 1000000.0)
  ensures o.arc_cost_per_uop_full_usd == Round((Eff(gas, 150000.0) * Eff(arc, 0.000001)), 1000000.0)
  ensures o.arc_cost_per_uop_user_usd == Round((Eff(gas, 150000.0) * Eff(arc, 0.000001)) * ((100.0 - Pct(spons)) / 100.0), 1000000.0)
  ensures o.arc_cost_per_uop_merchant_usd == Round((Eff(gas, 150000.0) * Eff(arc, 0.000001)) * (Pct(spons) / 100.0), 1000000.0)
  ensures o.saving_per_uop_usd == Round(((Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) - (Eff(gas, 150000.0) * Eff(arc, 0.000001))), 1000000.0)
  ensures o.saving_bps == Round(if (Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) > 0.0 then ((Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) - (Eff(gas, 150000.0) * Eff(arc, 0.000001))) / (Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) * 10000.0 else 0.0, 100.0)
  ensures o.monthly_saving_usd == Round((Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) * Eff(uops, 10000.0) - (Eff(gas, 150000.0) * Eff(arc, 0.000001)) * Eff(uops, 10000.0), 100.0)
  ensures o.annual_saving_usd == Round((((Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) * Eff(uops, 10000.0) - (Eff(gas, 150000.0) * Eff(arc, 0.000001)) * Eff(uops, 10000.0)) * 12.0), 100.0)
  ensures o.impl_cost_usd == Round(NonZero(months, 3.0) * 12000.0, 100.0)
  ensures o.break_even_null <==> (((Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) * Eff(uops, 10000.0) - (Eff(gas, 150000.0) * Eff(arc, 0.000001)) * Eff(uops, 10000.0)) * 12.0) <= 0.0
  ensures var a := (((Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) * Eff(uops, 10000.0) - (Eff(gas, 150000.0) * Eff(arc, 0.000001)) * Eff(uops, 10000.0)) * 12.0); a > 0.0 ==> o.break_even_months == Round(NonZero(months, 3.0) * 12000.0 / (a / 12.0), 10.0)
  ensures var a := (((Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) * Eff(uops, 10000.0) - (Eff(gas, 150000.0) * Eff(arc, 0.000001)) * Eff(uops, 10000.0)) * 12.0); o.verdict == if a >= 50000.0 && NonZero(months, 3.0) * 12000.0 / (a / 12.0) <= 12.0 then "MIGRATE" else if a >= 10000.0 && NonZero(months, 3.0) * 12000.0 / (a / 12.0) <= 24.0 then "EVALUATE" else "HOLD"
  ensures o.compliance_flags == [if o.verdict == "MIGRATE" then "ARC_PAYMASTER_MIGRATION_RECOMMENDED" else if o.verdict == "EVALUATE" then "ARC_PAYMASTER_EVALUATION_RECOMMENDED" else "ARC_PAYMASTER_HOLD"] + (if Pct(spons) > 0.0 then ["ERC4337_MERCHANT_SPONSORSHIP_ACTIVE"] else []) + (if (Eff(gas, 150000.0) * Eff(arc, 0.000001)) * ((100.0 - Pct(spons)) / 100.0) == 0.0 then ["ZERO_GAS_USER_EXPERIENCE"] else [])
{
  var ood := !Plain(gas) || !Plain(price) || !Plain(eth) || !Plain(arc) || !Plain(uops) || !Plain(spons) || !Plain(months);
  var g := Eff(gas, 150000.0);
  var p := Eff(price, 30.0);
  var e := Eff(eth, 3500.0);
  var a := Eff(arc, 0.000001);
  var u := Eff(uops, 10000.0);
  var sp := Pct(spons);
  var impl := NonZero(months, 3.0);
  var ethCost := g * p * 0.000000001 * e;
  var full := g * a;
  var user := full * ((100.0 - sp) / 100.0);
  var merchant := full * (sp / 100.0);
  var saving := ethCost - full;
  var bps := if ethCost > 0.0 then saving / ethCost * 10000.0 else 0.0;
  var monthly := ethCost * u - full * u;
  var annual := monthly * 12.0;
  var cost := impl * 12000.0;
  var finite := annual > 0.0;
  var be := if finite then cost / (annual / 12.0) else 0.0;
  var verdict := "HOLD";
  if finite && annual >= 50000.0 && be <= 12.0 {
    verdict := "MIGRATE";
  } else if finite && annual >= 10000.0 && be <= 24.0 {
    verdict := "EVALUATE";
  }
  var flags := [if verdict == "MIGRATE" then "ARC_PAYMASTER_MIGRATION_RECOMMENDED" else if verdict == "EVALUATE" then "ARC_PAYMASTER_EVALUATION_RECOMMENDED" else "ARC_PAYMASTER_HOLD"];
  if sp > 0.0 {
    flags := flags + ["ERC4337_MERCHANT_SPONSORSHIP_ACTIVE"];
  }
  if user == 0.0 {
    flags := flags + ["ZERO_GAS_USER_EXPERIENCE"];
  }
  assert ethCost == (Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0));
  assert Round(ethCost, 1000000.0) == Round((Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)), 1000000.0);
  assert full == (Eff(gas, 150000.0) * Eff(arc, 0.000001));
  assert Round(full, 1000000.0) == Round((Eff(gas, 150000.0) * Eff(arc, 0.000001)), 1000000.0);
  assert user == (Eff(gas, 150000.0) * Eff(arc, 0.000001)) * ((100.0 - Pct(spons)) / 100.0);
  assert Round(user, 1000000.0) == Round((Eff(gas, 150000.0) * Eff(arc, 0.000001)) * ((100.0 - Pct(spons)) / 100.0), 1000000.0);
  assert merchant == (Eff(gas, 150000.0) * Eff(arc, 0.000001)) * (Pct(spons) / 100.0);
  assert Round(merchant, 1000000.0) == Round((Eff(gas, 150000.0) * Eff(arc, 0.000001)) * (Pct(spons) / 100.0), 1000000.0);
  assert saving == ((Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) - (Eff(gas, 150000.0) * Eff(arc, 0.000001)));
  assert Round(saving, 1000000.0) == Round(((Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) - (Eff(gas, 150000.0) * Eff(arc, 0.000001))), 1000000.0);
  assert bps == if (Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) > 0.0 then ((Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) - (Eff(gas, 150000.0) * Eff(arc, 0.000001))) / (Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) * 10000.0 else 0.0;
  assert Round(bps, 100.0) == Round(if (Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) > 0.0 then ((Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) - (Eff(gas, 150000.0) * Eff(arc, 0.000001))) / (Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) * 10000.0 else 0.0, 100.0);
  assert monthly == (Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) * Eff(uops, 10000.0) - (Eff(gas, 150000.0) * Eff(arc, 0.000001)) * Eff(uops, 10000.0);
  assert Round(monthly, 100.0) == Round((Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) * Eff(uops, 10000.0) - (Eff(gas, 150000.0) * Eff(arc, 0.000001)) * Eff(uops, 10000.0), 100.0);
  assert annual == (((Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) * Eff(uops, 10000.0) - (Eff(gas, 150000.0) * Eff(arc, 0.000001)) * Eff(uops, 10000.0)) * 12.0);
  assert Round(annual, 100.0) == Round((((Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) * Eff(uops, 10000.0) - (Eff(gas, 150000.0) * Eff(arc, 0.000001)) * Eff(uops, 10000.0)) * 12.0), 100.0);
  assert cost == NonZero(months, 3.0) * 12000.0;
  assert Round(cost, 100.0) == Round(NonZero(months, 3.0) * 12000.0, 100.0);
  o := Out(ood, verdict, Round(ethCost, 1000000.0), Round(full, 1000000.0), Round(user, 1000000.0), Round(merchant, 1000000.0), Round(saving, 1000000.0),
    Round(bps, 100.0), Round(monthly, 100.0), Round(annual, 100.0), Round(cost, 100.0), !finite, Round(be, 10.0), flags);
}

method TwinComputeFull(gas: Js, price: Js, eth: Js, arc: Js, uops: Js, spons: Js, months: Js) returns (o: Out)
{
  o := TwinCompute(gas, price, eth, arc, uops, spons, months);
}

method AssertSpec(gas: Js, price: Js, eth: Js, arc: Js, uops: Js, spons: Js, months: Js)
{
  var o := TwinCompute(gas, price, eth, arc, uops, spons, months);
  assert o.out_of_domain <==> !Plain(gas) || !Plain(price) || !Plain(eth) || !Plain(arc) || !Plain(uops) || !Plain(spons) || !Plain(months);
  assert o.eth_cost_per_uop_usd == Round((Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)), 1000000.0);
  assert o.arc_cost_per_uop_full_usd == Round((Eff(gas, 150000.0) * Eff(arc, 0.000001)), 1000000.0);
  assert o.arc_cost_per_uop_user_usd == Round((Eff(gas, 150000.0) * Eff(arc, 0.000001)) * ((100.0 - Pct(spons)) / 100.0), 1000000.0);
  assert o.arc_cost_per_uop_merchant_usd == Round((Eff(gas, 150000.0) * Eff(arc, 0.000001)) * (Pct(spons) / 100.0), 1000000.0);
  assert o.saving_per_uop_usd == Round(((Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) - (Eff(gas, 150000.0) * Eff(arc, 0.000001))), 1000000.0);
  assert o.saving_bps == Round(if (Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) > 0.0 then ((Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) - (Eff(gas, 150000.0) * Eff(arc, 0.000001))) / (Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) * 10000.0 else 0.0, 100.0);
  assert o.monthly_saving_usd == Round((Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) * Eff(uops, 10000.0) - (Eff(gas, 150000.0) * Eff(arc, 0.000001)) * Eff(uops, 10000.0), 100.0);
  assert o.annual_saving_usd == Round((((Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) * Eff(uops, 10000.0) - (Eff(gas, 150000.0) * Eff(arc, 0.000001)) * Eff(uops, 10000.0)) * 12.0), 100.0);
  assert o.impl_cost_usd == Round(NonZero(months, 3.0) * 12000.0, 100.0);
  assert o.break_even_null <==> (((Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) * Eff(uops, 10000.0) - (Eff(gas, 150000.0) * Eff(arc, 0.000001)) * Eff(uops, 10000.0)) * 12.0) <= 0.0;
  assert var a := (((Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) * Eff(uops, 10000.0) - (Eff(gas, 150000.0) * Eff(arc, 0.000001)) * Eff(uops, 10000.0)) * 12.0); a > 0.0 ==> o.break_even_months == Round(NonZero(months, 3.0) * 12000.0 / (a / 12.0), 10.0);
  assert var a := (((Eff(gas, 150000.0) * Eff(price, 30.0) * 0.000000001 * Eff(eth, 3500.0)) * Eff(uops, 10000.0) - (Eff(gas, 150000.0) * Eff(arc, 0.000001)) * Eff(uops, 10000.0)) * 12.0); o.verdict == if a >= 50000.0 && NonZero(months, 3.0) * 12000.0 / (a / 12.0) <= 12.0 then "MIGRATE" else if a >= 10000.0 && NonZero(months, 3.0) * 12000.0 / (a / 12.0) <= 24.0 then "EVALUATE" else "HOLD";
  assert o.compliance_flags == [if o.verdict == "MIGRATE" then "ARC_PAYMASTER_MIGRATION_RECOMMENDED" else if o.verdict == "EVALUATE" then "ARC_PAYMASTER_EVALUATION_RECOMMENDED" else "ARC_PAYMASTER_HOLD"] + (if Pct(spons) > 0.0 then ["ERC4337_MERCHANT_SPONSORSHIP_ACTIVE"] else []) + (if (Eff(gas, 150000.0) * Eff(arc, 0.000001)) * ((100.0 - Pct(spons)) / 100.0) == 0.0 then ["ZERO_GAS_USER_EXPERIENCE"] else []);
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
