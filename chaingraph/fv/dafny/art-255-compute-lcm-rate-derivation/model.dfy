// Target: art-255-compute-lcm-rate-derivation
// Exact-rational twin. All helpers are TRANSPARENT arithmetic abbreviations;
// no {:opaque} helper appears in any TwinCompute postcondition.
// Nullable outputs are OptR; issue strings are an enum. Dead code omitted.

datatype OptR = NoneR | SomeR(v: real)
datatype Issue = PureLoss | Denominator | TotalLoading | NegativeComponents | BadZ
datatype Direction = Up | Down | Flat | NoDirection
datatype Out = Out(
  indicated_rate: OptR, lcm: OptR, lcm_denominator: real, denominator_valid: bool,
  credibility_weighted_loss_cost: real, pure_loss_cost: real, complement_loss_cost: real,
  credibility_z: real, total_loading: real, lae_pct: real, fixed_expense_pct: real,
  variable_exp_pct: real, profit_pct: real, pure_loss_cost_loaded: OptR,
  current_rate: OptR, rate_change_pct: OptR, rate_change_direction: Direction,
  issues: seq<Issue>)

function Round4(v: real): real
{
  ((v * 10000.0 + 0.5).Floor as real) / 10000.0
}

function clamp01(z: real): real
{
  if z < 0.0 then 0.0 else if z > 1.0 then 1.0 else z
}

function TotalLoad(lae: real, fx: real, variableExp: real, profit: real): real
{
  lae + fx + variableExp + profit
}

function DenOf(lae: real, fx: real, variableExp: real, profit: real): real
{
  1.0 - TotalLoad(lae, fx, variableExp, profit)
}

function CwOf(pure: real, comp: real, zRaw: real): real
{
  Round4(clamp01(zRaw) * pure + (1.0 - clamp01(zRaw)) * comp)
}

function LcmOf(den: real): real
  requires den > 0.0
{
  Round4(1.0 / den)
}

function IndOf(cw: real, lcmVal: real): real
{
  Round4(cw * lcmVal)
}

function PllOf(pure: real, lcmVal: real): real
{
  Round4(pure * lcmVal)
}

function RcOf(indVal: real, currentRate: real): real
  requires currentRate > 0.0
{
  Round4((indVal / currentRate - 1.0) * 100.0)
}

function DirectionOf(rc: OptR): Direction
{
  match rc {
    case NoneR => NoDirection
    case SomeR(v) => if v > 0.0 then Up else if v < 0.0 then Down else Flat
  }
}

function IssuesOf(pure: real, lae: real, fx: real, variableExp: real, profit: real, zRaw: real): seq<Issue>
{
  (if pure <= 0.0 then [PureLoss] else []) +
  (if DenOf(lae, fx, variableExp, profit) <= 0.0 then [Denominator] else []) +
  (if TotalLoad(lae, fx, variableExp, profit) >= 1.0 then [TotalLoading] else []) +
  (if lae < 0.0 || fx < 0.0 || variableExp < 0.0 || profit < 0.0 then [NegativeComponents] else []) +
  (if zRaw < 0.0 || zRaw > 1.0 then [BadZ] else [])
}

method TwinCompute(
  pure: real, lae: real, fixedExp: real, variableExp: real, profit: real,
  complement: real, zRaw: real, currentRateHas: bool, currentRate: real
) returns (o: Out)
  ensures o.pure_loss_cost == pure && o.lae_pct == lae && o.fixed_expense_pct == fixedExp && o.variable_exp_pct == variableExp && o.profit_pct == profit // R1
  ensures o.complement_loss_cost == complement && o.credibility_z == clamp01(zRaw) // R2
  ensures o.credibility_weighted_loss_cost == CwOf(pure, complement, zRaw) // R2
  ensures o.total_loading == Round4(TotalLoad(lae, fixedExp, variableExp, profit)) // R3
  ensures o.lcm_denominator == Round4(DenOf(lae, fixedExp, variableExp, profit)) // R3
  ensures o.denominator_valid == (DenOf(lae, fixedExp, variableExp, profit) > 0.0) // R3
  ensures o.lcm == (if DenOf(lae, fixedExp, variableExp, profit) > 0.0 then SomeR(LcmOf(DenOf(lae, fixedExp, variableExp, profit))) else NoneR) // R3
  ensures o.indicated_rate == (if DenOf(lae, fixedExp, variableExp, profit) > 0.0 then SomeR(IndOf(CwOf(pure, complement, zRaw), LcmOf(DenOf(lae, fixedExp, variableExp, profit)))) else NoneR) // R4
  ensures o.pure_loss_cost_loaded == (if DenOf(lae, fixedExp, variableExp, profit) > 0.0 then SomeR(PllOf(pure, LcmOf(DenOf(lae, fixedExp, variableExp, profit)))) else NoneR) // R4
  ensures o.current_rate == (if currentRateHas then SomeR(currentRate) else NoneR) // R5
  ensures o.rate_change_pct == (if currentRateHas && currentRate > 0.0 && DenOf(lae, fixedExp, variableExp, profit) > 0.0 then SomeR(RcOf(IndOf(CwOf(pure, complement, zRaw), LcmOf(DenOf(lae, fixedExp, variableExp, profit))), currentRate)) else NoneR) // R5
  ensures o.rate_change_direction == DirectionOf(o.rate_change_pct) // R5
  ensures o.issues == IssuesOf(pure, lae, fixedExp, variableExp, profit, zRaw) // R6
{
  var den := DenOf(lae, fixedExp, variableExp, profit);
  var cw := CwOf(pure, complement, zRaw);
  var valid := den > 0.0;
  var lcmR: OptR := if valid then SomeR(LcmOf(den)) else NoneR;
  var lcmVal: real := if valid then LcmOf(den) else 0.0;
  var ind: OptR := if valid then SomeR(IndOf(cw, lcmVal)) else NoneR;
  var pll: OptR := if valid then SomeR(PllOf(pure, lcmVal)) else NoneR;
  var cur: OptR := if currentRateHas then SomeR(currentRate) else NoneR;
  var rc: OptR := NoneR;
  if currentRateHas && currentRate > 0.0 && valid {
    rc := SomeR(RcOf(IndOf(cw, lcmVal), currentRate));
  }
  o := Out(ind, lcmR, Round4(den), valid, cw, pure, complement, clamp01(zRaw),
            Round4(TotalLoad(lae, fixedExp, variableExp, profit)),
            lae, fixedExp, variableExp, profit, pll, cur, rc, DirectionOf(rc),
            IssuesOf(pure, lae, fixedExp, variableExp, profit, zRaw));
}

// Consumer: verbatim mirrors of every TwinCompute postcondition.
method TwinPostconditionConsumer(
  pure: real, lae: real, fixedExp: real, variableExp: real, profit: real,
  complement: real, zRaw: real, currentRateHas: bool, currentRate: real
)
{
  var o := TwinCompute(pure, lae, fixedExp, variableExp, profit, complement, zRaw, currentRateHas, currentRate);
  assert o.pure_loss_cost == pure && o.lae_pct == lae && o.fixed_expense_pct == fixedExp && o.variable_exp_pct == variableExp && o.profit_pct == profit; // R1
  assert o.complement_loss_cost == complement && o.credibility_z == clamp01(zRaw); // R2
  assert o.credibility_weighted_loss_cost == CwOf(pure, complement, zRaw); // R2
  assert o.total_loading == Round4(TotalLoad(lae, fixedExp, variableExp, profit)); // R3
  assert o.lcm_denominator == Round4(DenOf(lae, fixedExp, variableExp, profit)); // R3
  assert o.denominator_valid == (DenOf(lae, fixedExp, variableExp, profit) > 0.0); // R3
  assert o.lcm == (if DenOf(lae, fixedExp, variableExp, profit) > 0.0 then SomeR(LcmOf(DenOf(lae, fixedExp, variableExp, profit))) else NoneR); // R3
  assert o.indicated_rate == (if DenOf(lae, fixedExp, variableExp, profit) > 0.0 then SomeR(IndOf(CwOf(pure, complement, zRaw), LcmOf(DenOf(lae, fixedExp, variableExp, profit)))) else NoneR); // R4
  assert o.pure_loss_cost_loaded == (if DenOf(lae, fixedExp, variableExp, profit) > 0.0 then SomeR(PllOf(pure, LcmOf(DenOf(lae, fixedExp, variableExp, profit)))) else NoneR); // R4
  assert o.current_rate == (if currentRateHas then SomeR(currentRate) else NoneR); // R5
  assert o.rate_change_pct == (if currentRateHas && currentRate > 0.0 && DenOf(lae, fixedExp, variableExp, profit) > 0.0 then SomeR(RcOf(IndOf(CwOf(pure, complement, zRaw), LcmOf(DenOf(lae, fixedExp, variableExp, profit))), currentRate)) else NoneR); // R5
  assert o.rate_change_direction == DirectionOf(o.rate_change_pct); // R5
  assert o.issues == IssuesOf(pure, lae, fixedExp, variableExp, profit, zRaw); // R6
}

// Additive raw repair, part 439. Every numeric kernel input arrives as a pair:
// a boolean saying that a finite number was supplied, and the value. All eight
// defaults, the credibility clamp, the loading threshold and the issue
// classification are decided here. The driver only converts types.

function Fin(v: real, has: bool, def: real): real
{
  if has then v else def
}

function PureOf(has: bool, val: real): real
{
  Fin(val, has, 0.0)
}

function LaeOf(has: bool, val: real): real
{
  Fin(val, has, 0.0)
}

function FixedOf(has: bool, val: real): real
{
  Fin(val, has, 0.0)
}

function VarOf(has: bool, val: real): real
{
  Fin(val, has, 0.0)
}

function ProfitOf(has: bool, val: real): real
{
  Fin(val, has, 0.0)
}

function CompOf(compHas: bool, compVal: real, pureHas: bool, pureVal: real): real
{
  Fin(compVal, compHas, PureOf(pureHas, pureVal))
}

function ZOf(has: bool, val: real): real
{
  Fin(val, has, 1.0)
}

function CurrentOf(has: bool, val: real): OptR
{
  if has then SomeR(val) else NoneR
}

function RawLoad(
  laeHas: bool, laeVal: real,
  fxHas: bool, fxVal: real,
  varHas: bool, varVal: real,
  profitHas: bool, profitVal: real
): real
{
  TotalLoad(LaeOf(laeHas, laeVal), FixedOf(fxHas, fxVal), VarOf(varHas, varVal), ProfitOf(profitHas, profitVal))
}

function RawDen(
  laeHas: bool, laeVal: real,
  fxHas: bool, fxVal: real,
  varHas: bool, varVal: real,
  profitHas: bool, profitVal: real
): real
{
  DenOf(LaeOf(laeHas, laeVal), FixedOf(fxHas, fxVal), VarOf(varHas, varVal), ProfitOf(profitHas, profitVal))
}

function RawCw(
  pureHas: bool, pureVal: real,
  compHas: bool, compVal: real,
  zHas: bool, zVal: real
): real
{
  CwOf(PureOf(pureHas, pureVal), CompOf(compHas, compVal, pureHas, pureVal), ZOf(zHas, zVal))
}

function RawIssues(
  pureHas: bool, pureVal: real,
  laeHas: bool, laeVal: real,
  fxHas: bool, fxVal: real,
  varHas: bool, varVal: real,
  profitHas: bool, profitVal: real,
  zHas: bool, zVal: real
): seq<Issue>
{
  IssuesOf(PureOf(pureHas, pureVal), LaeOf(laeHas, laeVal), FixedOf(fxHas, fxVal), VarOf(varHas, varVal), ProfitOf(profitHas, profitVal), ZOf(zHas, zVal))
}

lemma FinKeepsSupplied(v: real, def: real)
  requires v > 0.0
  ensures Fin(v, true, def) == v
{
}

lemma FinUsesDefault(v: real, def: real)
  requires def > 0.0
  ensures Fin(v, false, def) == def
{
}

lemma DenOfPositive(lae: real, fx: real, variableExp: real, profit: real)
  requires TotalLoad(lae, fx, variableExp, profit) < 1.0
  ensures DenOf(lae, fx, variableExp, profit) > 0.0
{
}

method RawLemmaConsumer()
{
  FinKeepsSupplied(2.0, 7.0);
  assert Fin(2.0, true, 7.0) == 2.0;
  FinUsesDefault(2.0, 7.0);
  assert Fin(2.0, false, 7.0) == 7.0;
  DenOfPositive(0.1, 0.2, 0.3, 0.1);
  assert DenOf(0.1, 0.2, 0.3, 0.1) > 0.0;
}

method TwinComputeRaw(
  pureHas: bool, pureVal: real,
  laeHas: bool, laeVal: real,
  fxHas: bool, fxVal: real,
  varHas: bool, varVal: real,
  profitHas: bool, profitVal: real,
  compHas: bool, compVal: real,
  zHas: bool, zVal: real,
  curHas: bool, curVal: real
) returns (o: Out)
  // SPEC R1
  ensures o.pure_loss_cost == PureOf(pureHas, pureVal)
  // SPEC R1
  ensures o.lae_pct == LaeOf(laeHas, laeVal)
  // SPEC R1
  ensures o.fixed_expense_pct == FixedOf(fxHas, fxVal)
  // SPEC R1
  ensures o.variable_exp_pct == VarOf(varHas, varVal)
  // SPEC R1
  ensures o.profit_pct == ProfitOf(profitHas, profitVal)
  // SPEC R2
  ensures o.complement_loss_cost == CompOf(compHas, compVal, pureHas, pureVal)
  // SPEC R2
  ensures o.credibility_z == clamp01(ZOf(zHas, zVal))
  // SPEC R2
  ensures o.credibility_weighted_loss_cost == RawCw(pureHas, pureVal, compHas, compVal, zHas, zVal)
  // SPEC R3
  ensures o.total_loading == Round4(RawLoad(laeHas, laeVal, fxHas, fxVal, varHas, varVal, profitHas, profitVal))
  // SPEC R3
  ensures o.lcm_denominator == Round4(RawDen(laeHas, laeVal, fxHas, fxVal, varHas, varVal, profitHas, profitVal))
  // SPEC R3
  ensures o.denominator_valid == (RawDen(laeHas, laeVal, fxHas, fxVal, varHas, varVal, profitHas, profitVal) > 0.0)
  // SPEC R3
  ensures o.lcm == (if RawDen(laeHas, laeVal, fxHas, fxVal, varHas, varVal, profitHas, profitVal) > 0.0 then SomeR(LcmOf(RawDen(laeHas, laeVal, fxHas, fxVal, varHas, varVal, profitHas, profitVal))) else NoneR)
  // SPEC R4
  ensures o.indicated_rate == (if RawDen(laeHas, laeVal, fxHas, fxVal, varHas, varVal, profitHas, profitVal) > 0.0 then SomeR(IndOf(RawCw(pureHas, pureVal, compHas, compVal, zHas, zVal), LcmOf(RawDen(laeHas, laeVal, fxHas, fxVal, varHas, varVal, profitHas, profitVal)))) else NoneR)
  // SPEC R4
  ensures o.pure_loss_cost_loaded == (if RawDen(laeHas, laeVal, fxHas, fxVal, varHas, varVal, profitHas, profitVal) > 0.0 then SomeR(PllOf(PureOf(pureHas, pureVal), LcmOf(RawDen(laeHas, laeVal, fxHas, fxVal, varHas, varVal, profitHas, profitVal)))) else NoneR)
  // SPEC R5
  ensures o.current_rate == CurrentOf(curHas, curVal)
  // SPEC R5
  ensures o.rate_change_pct == (if curHas && curVal > 0.0 && RawDen(laeHas, laeVal, fxHas, fxVal, varHas, varVal, profitHas, profitVal) > 0.0 then SomeR(RcOf(IndOf(RawCw(pureHas, pureVal, compHas, compVal, zHas, zVal), LcmOf(RawDen(laeHas, laeVal, fxHas, fxVal, varHas, varVal, profitHas, profitVal))), curVal)) else NoneR)
  // SPEC R5
  ensures o.rate_change_direction == DirectionOf(o.rate_change_pct)
  // SPEC R6
  ensures o.issues == RawIssues(pureHas, pureVal, laeHas, laeVal, fxHas, fxVal, varHas, varVal, profitHas, profitVal, zHas, zVal)
{
  var pure := PureOf(pureHas, pureVal);
  var lae := LaeOf(laeHas, laeVal);
  var fx := FixedOf(fxHas, fxVal);
  var variableExp := VarOf(varHas, varVal);
  var profit := ProfitOf(profitHas, profitVal);
  var comp := CompOf(compHas, compVal, pureHas, pureVal);
  var z := ZOf(zHas, zVal);
  o := TwinCompute(pure, lae, fx, variableExp, profit, comp, z, curHas, curVal);
}

method RawPostconditionConsumer(
  pureHas: bool, pureVal: real,
  laeHas: bool, laeVal: real,
  fxHas: bool, fxVal: real,
  varHas: bool, varVal: real,
  profitHas: bool, profitVal: real,
  compHas: bool, compVal: real,
  zHas: bool, zVal: real,
  curHas: bool, curVal: real
)
{
  var o := TwinComputeRaw(pureHas, pureVal, laeHas, laeVal, fxHas, fxVal, varHas, varVal, profitHas, profitVal, compHas, compVal, zHas, zVal, curHas, curVal);
  assert o.pure_loss_cost == PureOf(pureHas, pureVal);
  assert o.complement_loss_cost == CompOf(compHas, compVal, pureHas, pureVal);
  assert o.credibility_weighted_loss_cost == RawCw(pureHas, pureVal, compHas, compVal, zHas, zVal);
  assert o.lcm_denominator == Round4(RawDen(laeHas, laeVal, fxHas, fxVal, varHas, varVal, profitHas, profitVal));
  assert o.denominator_valid == (RawDen(laeHas, laeVal, fxHas, fxVal, varHas, varVal, profitHas, profitVal) > 0.0);
  assert o.indicated_rate == (if RawDen(laeHas, laeVal, fxHas, fxVal, varHas, varVal, profitHas, profitVal) > 0.0 then SomeR(IndOf(RawCw(pureHas, pureVal, compHas, compVal, zHas, zVal), LcmOf(RawDen(laeHas, laeVal, fxHas, fxVal, varHas, varVal, profitHas, profitVal)))) else NoneR);
  assert o.current_rate == CurrentOf(curHas, curVal);
  assert o.rate_change_pct == (if curHas && curVal > 0.0 && RawDen(laeHas, laeVal, fxHas, fxVal, varHas, varVal, profitHas, profitVal) > 0.0 then SomeR(RcOf(IndOf(RawCw(pureHas, pureVal, compHas, compVal, zHas, zVal), LcmOf(RawDen(laeHas, laeVal, fxHas, fxVal, varHas, varVal, profitHas, profitVal))), curVal)) else NoneR);
  assert o.rate_change_direction == DirectionOf(o.rate_change_pct);
  assert o.issues == RawIssues(pureHas, pureVal, laeHas, laeVal, fxHas, fxVal, varHas, varVal, profitHas, profitVal, zHas, zVal);
}
