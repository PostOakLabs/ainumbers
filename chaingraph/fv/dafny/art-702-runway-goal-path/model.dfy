// Model of a goal-seek over a fixed monthly cash model: the smallest change in
// price, growth or burn that reaches a declared goal, ranked by least effort.
// All inputs arrive as JSON-shaped values: numbers arrive as exact decimal
// m * 10^e, and missing, null, strings, booleans, arrays and objects keep their
// shape. Money is an integer count of minor units, rates are integer basis points,
// and rounding is half-up (floor for a negative numerator), once per month step
// for revenue and once per scenario for burn.

datatype J =
  | JMissing
  | JNull
  | JBool(b: bool)
  | JNum(m: int, e: int)
  | JNaN
  | JInf(pos: bool)
  | JStr(s: seq<char>)
  | JArr(xs: seq<J>)
  | JObj(ks: seq<(seq<char>, J)>)
  | JWrong

datatype OptI = NoneI | SomeI(v: int)
datatype Sim = Sim(runway: OptI, breakeven: OptI, ending_cash: int)
datatype VRes = VRef(reason: seq<char>, text: seq<char>) | VOk
datatype BaseOut = BaseOut(runway: OptI, solvent: bool, breakeven: OptI, ending_cash: int)
datatype CandOut = CandOut(p: int, g: int, b: int, effort: int, runway: OptI, breakeven: OptI, ending_cash: int)
datatype Out = Out(
  outside: bool,
  refused: bool,
  reason: seq<char>,
  errText: seq<char>,
  base: BaseOut,
  baseMeets: bool,
  cands: seq<CandOut>,
  evaluated: int,
  noneReason: seq<char>,
  scopeNote: seq<char>
)

const LIMIT: int := 9007199254740991

function ScopeTxt(): seq<char>
{
  "One revenue line, constant burn, no financing events, no churn model, and no tax. Integer minor units and integer basis points only; rounding is half-up, applied once per month step."
}

function NoReasonTxt(): seq<char>
{
  "No lever combination inside the declared grids reaches the declared goal."
}

// ---------- JSON value access ----------

function Get(o: J, k: seq<char>): J
  decreases if o.JObj? then |o.ks| else 0
{
  if o.JObj? then
    if |o.ks| == 0 then JMissing
    else if o.ks[0].0 == k then o.ks[0].1
    else Get(JObj(o.ks[1..]), k)
  else JMissing
}

function IsObjLike(v: J): bool
{
  v.JObj? || v.JArr?
}

// ---------- exact decimal numbers ----------

function Pow10(n: int): int
  requires n >= 0
  ensures Pow10(n) > 0
  decreases n
{
  if n == 0 then 1 else 10 * Pow10(n - 1)
}

function IsIntNum(m: int, e: int): bool
{
  e >= 0 || (e < 0 && m % Pow10(-e) == 0)
}

function NumVal(m: int, e: int): int
  requires if e < 0 then IsIntNum(m, e) else true
{
  if e >= 0 then m * Pow10(e) else m / Pow10(-e)
}

function IsIntTag(v: J): bool
{
  v.JNum? && IsIntNum(v.m, v.e)
}

function IntOfJ(v: J): int
{
  if v.JNum? && IsIntNum(v.m, v.e) then NumVal(v.m, v.e) else 0
}

function OverTag(v: J): bool
{
  IsIntTag(v) && (IntOfJ(v) > LIMIT || IntOfJ(v) < -LIMIT)
}

function AnyOver(xs: seq<J>): bool
  decreases |xs|
{
  if |xs| == 0 then false else OverTag(xs[0]) || AnyOver(xs[1..])
}

function GridOver(g: J): bool
{
  g.JArr? && AnyOver(g.xs)
}

// The Outside marker is exact: it fires when some numeric leaf is an integer
// with magnitude above the exact-integer limit.
function IsOutside(pp: J): bool
{
  if !pp.JObj? then false
  else
    OverTag(Get(pp, "cash_minor")) ||
    OverTag(Get(pp, "monthly_revenue_minor")) ||
    OverTag(Get(pp, "monthly_burn_minor")) ||
    OverTag(Get(pp, "revenue_growth_bp")) ||
    OverTag(Get(pp, "horizon_months")) ||
    OverTag(Get(Get(pp, "goal"), "value")) ||
    GridOver(Get(Get(pp, "levers"), "price_uplift_bp")) ||
    GridOver(Get(Get(pp, "levers"), "growth_add_bp")) ||
    GridOver(Get(Get(pp, "levers"), "burn_cut_bp")) ||
    OverTag(Get(Get(pp, "effort_weights"), "price_uplift_bp")) ||
    OverTag(Get(Get(pp, "effort_weights"), "growth_add_bp")) ||
    OverTag(Get(Get(pp, "effort_weights"), "burn_cut_bp")) ||
    OverTag(Get(pp, "max_candidates"))
}

// ---------- validation ----------

function IsMoneyV(v: J): bool
{
  IsIntTag(v) && IntOfJ(v) >= 0
}

function IsBpV(v: J): bool
{
  IsIntTag(v) && IntOfJ(v) >= 0
}

function ValidGoalType(t: seq<char>): bool
{
  t == "runway_months" || t == "solvent_through_horizon" ||
  t == "breakeven_by_month" || t == "ending_cash_at_least"
}

function GoalTypeTag(pp: J): J
{
  Get(Get(pp, "goal"), "type")
}

function GoalTypeOf(pp: J): seq<char>
{
  var t := GoalTypeTag(pp);
  if t.JStr? then t.s else ""
}

function GoalValTag(pp: J): J
{
  Get(Get(pp, "goal"), "value")
}

function GoalValOf(pp: J): int
{
  IntOfJ(GoalValTag(pp))
}

function LeversOf(pp: J): J
{
  Get(pp, "levers")
}

function WeightsOf(pp: J): J
{
  Get(pp, "effort_weights")
}

function IsGridV(g: J): bool
{
  if !g.JArr? then false
  else if |g.xs| > 12 then false
  else (forall i :: 0 <= i < |g.xs| ==> IsBpV(g.xs[i]) && (i > 0 ==> IntOfJ(g.xs[i]) >= IntOfJ(g.xs[i - 1])))
}

function LeverKeyText(k: seq<char>): seq<char>
{
  "levers." + k + " must be a sorted array of non-negative integer basis points with at most 12 values"
}

function WeightKeyText(k: seq<char>): seq<char>
{
  "effort_weights." + k + " must be a non-negative integer"
}

function Validate(pp: J): VRes
{
  if !IsMoneyV(Get(pp, "cash_minor")) then
    VRef("REFUSED_NON_INTEGER_MONEY", "cash_minor must be a non-negative integer count of minor units")
  else if !IsMoneyV(Get(pp, "monthly_revenue_minor")) then
    VRef("REFUSED_NON_INTEGER_MONEY", "monthly_revenue_minor must be a non-negative integer count of minor units")
  else if !IsMoneyV(Get(pp, "monthly_burn_minor")) then
    VRef("REFUSED_NON_INTEGER_MONEY", "monthly_burn_minor must be a non-negative integer count of minor units")
  else if !IsIntTag(Get(pp, "revenue_growth_bp")) then
    VRef("REFUSED_NON_INTEGER_RATE", "revenue_growth_bp must be an integer basis-point rate")
  else if IntOfJ(Get(pp, "revenue_growth_bp")) < -10000 then
    VRef("REFUSED_GROWTH_BELOW_MINUS_10000", "revenue_growth_bp must not be below -10000")
  else if !(IsIntTag(Get(pp, "horizon_months")) && IntOfJ(Get(pp, "horizon_months")) >= 1 && IntOfJ(Get(pp, "horizon_months")) <= 60) then
    VRef("REFUSED_HORIZON_OUT_OF_RANGE", "horizon_months must be an integer between 1 and 60")
  else if !(GoalTypeTag(pp).JStr? && ValidGoalType(GoalTypeOf(pp))) then
    VRef("REFUSED_UNKNOWN_GOAL_TYPE", "goal.type must be one of runway_months, solvent_through_horizon, breakeven_by_month, ending_cash_at_least")
  else if GoalTypeOf(pp) != "solvent_through_horizon" &&
          !(IsIntTag(GoalValTag(pp)) && GoalValOf(pp) >= (if GoalTypeOf(pp) == "ending_cash_at_least" then 0 else 1)) then
    VRef("REFUSED_NON_INTEGER_GOAL", "goal.value must be an integer" + (if GoalTypeOf(pp) == "ending_cash_at_least" then " of at least zero" else " of at least one") + " for goal.type " + GoalTypeOf(pp))
  else if !IsObjLike(LeversOf(pp)) then
    VRef("REFUSED_BAD_LEVER_GRID", "levers must be an object with price_uplift_bp, growth_add_bp and burn_cut_bp arrays")
  else if !IsGridV(Get(LeversOf(pp), "price_uplift_bp")) then
    VRef("REFUSED_BAD_LEVER_GRID", LeverKeyText("price_uplift_bp"))
  else if !IsGridV(Get(LeversOf(pp), "growth_add_bp")) then
    VRef("REFUSED_BAD_LEVER_GRID", LeverKeyText("growth_add_bp"))
  else if !IsGridV(Get(LeversOf(pp), "burn_cut_bp")) then
    VRef("REFUSED_BAD_LEVER_GRID", LeverKeyText("burn_cut_bp"))
  else if !IsObjLike(WeightsOf(pp)) then
    VRef("REFUSED_BAD_EFFORT_WEIGHTS", "effort_weights must be an object with price_uplift_bp, growth_add_bp and burn_cut_bp keys")
  else if !IsBpV(Get(WeightsOf(pp), "price_uplift_bp")) then
    VRef("REFUSED_BAD_EFFORT_WEIGHTS", WeightKeyText("price_uplift_bp"))
  else if !IsBpV(Get(WeightsOf(pp), "growth_add_bp")) then
    VRef("REFUSED_BAD_EFFORT_WEIGHTS", WeightKeyText("growth_add_bp"))
  else if !IsBpV(Get(WeightsOf(pp), "burn_cut_bp")) then
    VRef("REFUSED_BAD_EFFORT_WEIGHTS", WeightKeyText("burn_cut_bp"))
  else if !(IsIntTag(Get(pp, "max_candidates")) && IntOfJ(Get(pp, "max_candidates")) >= 1) then
    VRef("REFUSED_BAD_MAX_CANDIDATES", "max_candidates must be an integer of at least one")
  else VOk
}

function RefReason(pp: J): seq<char>
{
  var v := Validate(pp);
  if v.VRef? then v.reason else ""
}

function RefText(pp: J): seq<char>
{
  var v := Validate(pp);
  if v.VRef? then v.text else ""
}

// ---------- parsed fields of an accepted input ----------

function CashOf(pp: J): int { IntOfJ(Get(pp, "cash_minor")) }
function RevOf(pp: J): int { IntOfJ(Get(pp, "monthly_revenue_minor")) }
function BurnOf(pp: J): int { IntOfJ(Get(pp, "monthly_burn_minor")) }
function GrowthOf(pp: J): int { IntOfJ(Get(pp, "revenue_growth_bp")) }
function HorizonOf(pp: J): int { IntOfJ(Get(pp, "horizon_months")) }
function MaxCandOf(pp: J): int { IntOfJ(Get(pp, "max_candidates")) }
function WpOf(pp: J): int { IntOfJ(Get(WeightsOf(pp), "price_uplift_bp")) }
function WgOf(pp: J): int { IntOfJ(Get(WeightsOf(pp), "growth_add_bp")) }
function WbOf(pp: J): int { IntOfJ(Get(WeightsOf(pp), "burn_cut_bp")) }

function GridSeq(g: J): seq<int>
  decreases if g.JArr? then |g.xs| else 0
{
  if g.JArr? && |g.xs| > 0 then [IntOfJ(g.xs[0])] + GridSeq(JArr(g.xs[1..])) else []
}

function PriceGridOf(pp: J): seq<int> { GridSeq(Get(LeversOf(pp), "price_uplift_bp")) }
function GrowthGridOf(pp: J): seq<int> { GridSeq(Get(LeversOf(pp), "growth_add_bp")) }
function BurnGridOf(pp: J): seq<int> { GridSeq(Get(LeversOf(pp), "burn_cut_bp")) }

// ---------- integer rounding ----------

function FloorDiv(a: int, b: int): int
  requires b > 0
{
  if a >= 0 then a / b else -((-a + b - 1) / b)
}

// Half-up for a non-negative numerator over a positive denominator, and floor
// for a negative numerator.
function HalfUpDiv(num: int, den: int): int
  requires den > 0
{
  FloorDiv(num + den / 2, den)
}

function SafeFloorDiv(a: int, b: int): int
{
  if b <= 0 then 0 else FloorDiv(a, b)
}

function StepRevenue(rev: int, growth_bp: int): int
{
  HalfUpDiv(rev * (10000 + growth_bp), 10000)
}

// ---------- one scenario over the cash model ----------

function SimFrom(
  rev: int, cash: int, growth_bp: int, burn: int, m: int, horizon: int,
  runway: OptI, breakeven: OptI
): Sim
  decreases horizon - m + 1
{
  if m > horizon then Sim(runway, breakeven, cash)
  else
    var rev2 := if m == 1 then rev else StepRevenue(rev, growth_bp);
    var be := if breakeven == NoneI && rev2 >= burn then SomeI(m) else breakeven;
    var net := rev2 - burn;
    var next := cash + net;
    var rw := if runway == NoneI && next < 0 then
        SomeI((m - 1) * 10000 + SafeFloorDiv(cash * 10000, -net))
      else runway;
    SimFrom(rev2, next, growth_bp, burn, m + 1, horizon, rw, be)
}

function SimScenario(
  cash: int, revenue: int, burn_base: int, growth_bp: int, horizon: int,
  price: int, growth_add: int, burn_cut: int
): Sim
{
  var rev0 := HalfUpDiv(revenue * (10000 + price), 10000);
  var g := growth_bp + growth_add;
  var burn := HalfUpDiv(burn_base * (10000 - burn_cut), 10000);
  SimFrom(rev0, cash, g, burn, 1, horizon, NoneI, NoneI)
}

function SimOf(pp: J, p: int, g: int, b: int): Sim
{
  SimScenario(CashOf(pp), RevOf(pp), BurnOf(pp), GrowthOf(pp), HorizonOf(pp), p, g, b)
}

// ---------- goal predicate ----------

function GoalMeets(goal_type: seq<char>, goal_value: int, s: Sim): bool
{
  if goal_type == "runway_months" then
    (if s.runway == NoneI then true else s.runway.v >= goal_value * 10000)
  else if goal_type == "solvent_through_horizon" then s.runway == NoneI
  else if goal_type == "breakeven_by_month" then
    (if s.breakeven == NoneI then false else s.breakeven.v <= goal_value)
  else s.ending_cash >= goal_value
}

// ---------- lever grid search ----------

function EffortOf(pp: J, p: int, g: int, b: int): int
{
  HalfUpDiv(WpOf(pp) * p + WgOf(pp) * g + WbOf(pp) * b, 100)
}

// One grid entry: the candidate when the scenario meets the goal, else nothing.
function ComboCand(pp: J, p: int, g: int, b: int): seq<CandOut>
{
  var s := SimOf(pp, p, g, b);
  if GoalMeets(GoalTypeOf(pp), GoalValOf(pp), s) then
    [CandOut(p, g, b, EffortOf(pp, p, g, b), s.runway, s.breakeven, s.ending_cash)]
  else []
}

function LoopB(pp: J, p: int, g: int, bs: seq<int>): seq<CandOut>
  decreases |bs|
{
  if |bs| == 0 then []
  else ComboCand(pp, p, g, bs[0]) + LoopB(pp, p, g, bs[1..])
}

function LoopG(pp: J, p: int, gs: seq<int>, bgrid: seq<int>): seq<CandOut>
  decreases |gs|
{
  if |gs| == 0 then []
  else LoopB(pp, p, gs[0], bgrid) + LoopG(pp, p, gs[1..], bgrid)
}

// Qualifying candidates in grid order: price outer, growth middle, burn inner.
function RawCands(pp: J, pgrid: seq<int>, ggrid: seq<int>, bgrid: seq<int>): seq<CandOut>
  decreases |pgrid|
{
  if |pgrid| == 0 then []
  else LoopG(pp, pgrid[0], ggrid, bgrid) + RawCands(pp, pgrid[1..], ggrid, bgrid)
}

// Ranking order: effort ascending, then burn cut, then price uplift, then growth add.
function CandBefore(a: CandOut, b: CandOut): bool
{
  a.effort < b.effort ||
  (a.effort == b.effort &&
    (a.b < b.b ||
      (a.b == b.b &&
        (a.p < b.p || (a.p == b.p && a.g < b.g)))))
}

function InsCand(c: CandOut, xs: seq<CandOut>): seq<CandOut>
  decreases |xs|
{
  if |xs| == 0 then [c]
  else if CandBefore(c, xs[0]) then [c] + xs
  else [xs[0]] + InsCand(c, xs[1..])
}

function SortCands(xs: seq<CandOut>): seq<CandOut>
  decreases |xs|
{
  if |xs| == 0 then []
  else InsCand(xs[0], SortCands(xs[1..]))
}

function TakeCands(xs: seq<CandOut>, k: int): seq<CandOut>
  decreases |xs|
{
  if k <= 0 || |xs| == 0 then []
  else [xs[0]] + TakeCands(xs[1..], k - 1)
}

function CandSpec(pp: J): seq<CandOut>
{
  TakeCands(SortCands(RawCands(pp, PriceGridOf(pp), GrowthGridOf(pp), BurnGridOf(pp))), MaxCandOf(pp))
}

function EvaluatedSpec(pp: J): int
{
  |PriceGridOf(pp)| * |GrowthGridOf(pp)| * |BurnGridOf(pp)|
}

// ---------- example lemmas ----------

lemma RoundingBasics()
  ensures HalfUpDiv(1005, 100) == 10
  ensures HalfUpDiv(0, 100) == 0
  ensures HalfUpDiv(-1, 100) == 0
  ensures HalfUpDiv(1050, 100) == 11
  ensures StepRevenue(2000000, 800) == 2160000
  ensures EffortOf(JObj([("effort_weights", JObj([("price_uplift_bp", JNum(1, 0)), ("growth_add_bp", JNum(2, 0)), ("burn_cut_bp", JNum(1, 0))]))]), 0, 500, 0) == 10
{
}

lemma WitnessSolventBaseline()
  ensures SimScenario(100, 100, 100, 0, 2, 0, 0, 0) == Sim(NoneI, SomeI(1), 100)
  ensures GoalMeets("runway_months", 2, SimScenario(100, 100, 100, 0, 2, 0, 0, 0))
  ensures GoalMeets("breakeven_by_month", 1, SimScenario(100, 100, 100, 0, 2, 0, 0, 0))
{
}

lemma WitnessCashOutInterpolation()
  ensures SimScenario(50, 0, 100, 0, 1, 0, 0, 0) == Sim(SomeI(5000), NoneI, -50)
  ensures !GoalMeets("runway_months", 1, SimScenario(50, 0, 100, 0, 1, 0, 0, 0))
  ensures !GoalMeets("solvent_through_horizon", 0, SimScenario(50, 0, 100, 0, 1, 0, 0, 0))
  ensures !GoalMeets("ending_cash_at_least", 0, SimScenario(50, 0, 100, 0, 1, 0, 0, 0))
{
}

lemma WitnessEffectRanking()
  ensures CandBefore(CandOut(0, 500, 0, 10, NoneI, NoneI, 0), CandOut(1000, 0, 0, 10, NoneI, NoneI, 0))
  ensures !CandBefore(CandOut(1000, 0, 0, 10, NoneI, NoneI, 0), CandOut(0, 500, 0, 10, NoneI, NoneI, 0))
  ensures CandBefore(CandOut(0, 0, 1000, 1, NoneI, NoneI, 0), CandOut(0, 0, 2000, 1, NoneI, NoneI, 0))
  ensures InsCand(CandOut(0, 500, 0, 10, NoneI, NoneI, 0), [CandOut(1000, 0, 0, 10, NoneI, NoneI, 0)])
    == [CandOut(0, 500, 0, 10, NoneI, NoneI, 0), CandOut(1000, 0, 0, 10, NoneI, NoneI, 0)]
  ensures TakeCands([CandOut(0, 0, 0, 0, NoneI, NoneI, 0), CandOut(1, 1, 1, 1, NoneI, NoneI, 0)], 1)
    == [CandOut(0, 0, 0, 0, NoneI, NoneI, 0)]
{
}

// ---------- the model ----------

method TwinCompute(pp: J) returns (o: Out)
  // P1
  ensures o.outside == IsOutside(pp)
  // P2
  ensures !o.outside ==> o.refused == (Validate(pp).VRef?)
  // P3
  ensures !o.outside && o.refused ==> (o.reason == RefReason(pp) && o.errText == RefText(pp))
  // P4
  ensures !o.outside && !o.refused ==> o.base.runway == SimOf(pp, 0, 0, 0).runway
  // P5
  ensures !o.outside && !o.refused ==> o.base.solvent == (o.base.runway == NoneI)
  // P6
  ensures !o.outside && !o.refused ==> o.base.breakeven == SimOf(pp, 0, 0, 0).breakeven
  // P7
  ensures !o.outside && !o.refused ==> o.base.ending_cash == SimOf(pp, 0, 0, 0).ending_cash
  // P8
  ensures !o.outside && !o.refused ==> o.baseMeets == GoalMeets(GoalTypeOf(pp), GoalValOf(pp), SimOf(pp, 0, 0, 0))
  // P9
  ensures !o.outside && !o.refused ==> o.cands == CandSpec(pp)
  // P10
  ensures !o.outside && !o.refused ==> o.evaluated == EvaluatedSpec(pp)
  // P11
  ensures !o.outside && !o.refused ==> o.noneReason == (if |CandSpec(pp)| == 0 then NoReasonTxt() else "")
  // P12
  ensures o.scopeNote == ScopeTxt()
  // P13
  ensures (o.outside || o.refused) ==> (o.cands == [] && o.evaluated == 0 && !o.baseMeets && o.noneReason == "")
{
  if IsOutside(pp) {
    o := Out(true, false, "", "", BaseOut(NoneI, false, NoneI, 0), false, [], 0, "", ScopeTxt());
  } else {
    var v := Validate(pp);
    if v.VRef? {
      o := Out(false, true, v.reason, v.text, BaseOut(NoneI, false, NoneI, 0), false, [], 0, "", ScopeTxt());
    } else {
      var baseSim := SimOf(pp, 0, 0, 0);
      var cands := CandSpec(pp);
      var nr := if |cands| == 0 then NoReasonTxt() else "";
      o := Out(false, false, "", "",
        BaseOut(baseSim.runway, baseSim.runway == NoneI, baseSim.breakeven, baseSim.ending_cash),
        GoalMeets(GoalTypeOf(pp), GoalValOf(pp), baseSim),
        cands, EvaluatedSpec(pp), nr, ScopeTxt());
    }
  }
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  hide *;
  var o := TwinCompute(pp);
  assert o.outside == IsOutside(pp);
  assert !o.outside ==> o.refused == (Validate(pp).VRef?);
  assert !o.outside && o.refused ==> (o.reason == RefReason(pp) && o.errText == RefText(pp));
  assert !o.outside && !o.refused ==> o.base.runway == SimOf(pp, 0, 0, 0).runway;
  assert !o.outside && !o.refused ==> o.base.solvent == (o.base.runway == NoneI);
  assert !o.outside && !o.refused ==> o.base.breakeven == SimOf(pp, 0, 0, 0).breakeven;
  assert !o.outside && !o.refused ==> o.base.ending_cash == SimOf(pp, 0, 0, 0).ending_cash;
  assert !o.outside && !o.refused ==> o.baseMeets == GoalMeets(GoalTypeOf(pp), GoalValOf(pp), SimOf(pp, 0, 0, 0));
  assert !o.outside && !o.refused ==> o.cands == CandSpec(pp);
  assert !o.outside && !o.refused ==> o.evaluated == EvaluatedSpec(pp);
  assert !o.outside && !o.refused ==> o.noneReason == (if |CandSpec(pp)| == 0 then NoReasonTxt() else "");
  assert o.scopeNote == ScopeTxt();
  assert (o.outside || o.refused) ==> (o.cands == [] && o.evaluated == 0 && !o.baseMeets && o.noneReason == "");
  RoundingBasics();
}
