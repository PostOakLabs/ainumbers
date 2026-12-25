// Target: art-702-runway-goal-path
// float types anywhere. Dafny models the baseline monthly walk and the goal
// predicate; the driver resolves the lever grid search and candidate ranking.
// Inputs are post-validation: horizon is 1..60 and growth_bp is at least -10000.

datatype OptInt = None | Some(v: int)
datatype Sim = Sim(runway: OptInt, breakeven: OptInt, ending_cash: int)

function roundHalfUpDiv(num: int, den: int): int
  requires den > 0
  requires num >= 0
  ensures roundHalfUpDiv(num, den) >= 0
{
  (num + den / 2) / den
}

function stepRevenue(rev: int, growth_bp: int): int
  requires rev >= 0
  requires growth_bp >= -10000
  ensures stepRevenue(rev, growth_bp) >= 0
{
  roundHalfUpDiv(rev * (10000 + growth_bp), 10000)
}

function simulateFrom(
  rev: int, cash: int, growth_bp: int, burn: int,
  m: int, horizon: int, runway: OptInt, breakeven: OptInt
): Sim
  requires rev >= 0
  requires burn >= 0
  requires growth_bp >= -10000
  requires 1 <= m <= horizon + 1
  decreases horizon - m + 1
{
  if m > horizon then Sim(runway, breakeven, cash)
  else
    var rev2 := if m == 1 then rev else stepRevenue(rev, growth_bp);
    var be := if breakeven == None && rev2 >= burn then Some(m) else breakeven;
    var net := rev2 - burn;
    var next := cash + net;
    var rw := if runway == None && next < 0 then Some((m - 1) * 10000 + (if net == 0 then 0 else (cash * 10000) / (-net))) else runway;
    simulateFrom(rev2, next, growth_bp, burn, m + 1, horizon, rw, be)
}

function baselineSim(cash: int, revenue: int, burn: int, growth_bp: int, horizon: int): Sim
  requires cash >= 0 && revenue >= 0 && burn >= 0
  requires growth_bp >= -10000
  requires 1 <= horizon <= 60
{
  simulateFrom(revenue, cash, growth_bp, burn, 1, horizon, None, None)
}

function runwayMeets(v: OptInt, threshold: int): bool
{
  if v == None then true else v.v >= threshold
}

function breakevenMeets(v: OptInt, month: int): bool
{
  if v == None then false else v.v <= month
}

function goalMeets(goal_type: seq<char>, goal_value: int, s: Sim): bool
{
  if goal_type == "runway_months" then runwayMeets(s.runway, goal_value * 10000)
  else if goal_type == "solvent_through_horizon" then s.runway == None
  else if goal_type == "breakeven_by_month" then breakevenMeets(s.breakeven, goal_value)
  else s.ending_cash >= goal_value
}

datatype Out = Out(
  runway_bp: OptInt,
  solvent: bool,
  breakeven_month: OptInt,
  ending_cash: int,
  baseline_meets: bool
)

lemma RoundingBasics()
  ensures roundHalfUpDiv(1005, 100) == 10
  ensures roundHalfUpDiv(0, 100) == 0
  ensures stepRevenue(2000000, 800) == 2160000
{
  assert 2000000 * (10000 + 800) == 21600000000;
  assert roundHalfUpDiv(21600000000, 10000) == 2160000;
}

lemma WitnessSolventBreakeven()
  ensures baselineSim(100, 100, 100, 0, 2) == Sim(None, Some(1), 100)
  ensures goalMeets("runway_months", 2, baselineSim(100, 100, 100, 0, 2))
  ensures goalMeets("breakeven_by_month", 1, baselineSim(100, 100, 100, 0, 2))
{
}

lemma WitnessCashOutInterpolation()
  ensures baselineSim(50, 0, 100, 0, 1) == Sim(Some(5000), None, -50)
  ensures !goalMeets("runway_months", 1, baselineSim(50, 0, 100, 0, 1))
  ensures !goalMeets("solvent_through_horizon", 0, baselineSim(50, 0, 100, 0, 1))
  ensures !goalMeets("ending_cash_at_least", 0, baselineSim(50, 0, 100, 0, 1))
{
}

method TwinCompute(
  cash: int, revenue: int, burn: int, growth_bp: int, horizon: int,
  goal_type: seq<char>, goal_value: int
) returns (o: Out)
  requires cash >= 0 && revenue >= 0 && burn >= 0
  requires growth_bp >= -10000
  requires 1 <= horizon <= 60
  // SPEC S1
  ensures o.runway_bp == baselineSim(cash, revenue, burn, growth_bp, horizon).runway
  // SPEC S2
  ensures o.solvent == (o.runway_bp == None)
  // SPEC S3
  ensures o.breakeven_month == baselineSim(cash, revenue, burn, growth_bp, horizon).breakeven
  // SPEC S4
  ensures o.ending_cash == baselineSim(cash, revenue, burn, growth_bp, horizon).ending_cash
  // SPEC S5
  ensures o.baseline_meets == goalMeets(goal_type, goal_value, baselineSim(cash, revenue, burn, growth_bp, horizon))
{
  var sim := baselineSim(cash, revenue, burn, growth_bp, horizon);
  o := Out(sim.runway, sim.runway == None, sim.breakeven, sim.ending_cash,
    goalMeets(goal_type, goal_value, sim));
  assert o.runway_bp == sim.runway;
  assert o.solvent == (o.runway_bp == None);
  assert o.breakeven_month == sim.breakeven;
  assert o.ending_cash == sim.ending_cash;
  assert o.baseline_meets == goalMeets(goal_type, goal_value, sim);
}

method TwinComputeFull(
  cash: int, revenue: int, burn: int, growth_bp: int, horizon: int,
  goal_type: seq<char>, goal_value: int
) returns (o: Out)
  requires cash >= 0 && revenue >= 0 && burn >= 0
  requires growth_bp >= -10000
  requires 1 <= horizon <= 60
{
  o := TwinCompute(cash, revenue, burn, growth_bp, horizon, goal_type, goal_value);
}

method AssertSpec(
  cash: int, revenue: int, burn: int, growth_bp: int, horizon: int,
  goal_type: seq<char>, goal_value: int
)
  requires cash >= 0 && revenue >= 0 && burn >= 0
  requires growth_bp >= -10000
  requires 1 <= horizon <= 60
{
  var o := TwinCompute(cash, revenue, burn, growth_bp, horizon, goal_type, goal_value);
  assert o.runway_bp == baselineSim(cash, revenue, burn, growth_bp, horizon).runway;
  assert o.solvent == (o.runway_bp == None);
  assert o.breakeven_month == baselineSim(cash, revenue, burn, growth_bp, horizon).breakeven;
  assert o.ending_cash == baselineSim(cash, revenue, burn, growth_bp, horizon).ending_cash;
  assert o.baseline_meets == goalMeets(goal_type, goal_value, baselineSim(cash, revenue, burn, growth_bp, horizon));
  RoundingBasics();
}
