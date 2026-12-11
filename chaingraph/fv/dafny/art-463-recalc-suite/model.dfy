// Target: art-463-recalc-suite
// Mechanical proof model; no human wrote the spec.
// The driver resolves JS numeric parsing, category arrays and 2-decimal
// rounding for interest, EPS, amortization and prepaid inputs. Dafny decides
// depreciation, variances, tolerance gates, total_items and flagged_count.

datatype ItemIn = ItemIn(present: bool, recalculated_cents: int, client_cents: int)
datatype ItemOut = ItemOut(
  present: bool,
  recalculated_cents: int,
  client_cents: int,
  variance_cents: int,
  variance_pct_scaled: int,
  flagged: bool
)
datatype DepOut = DepOut(
  meth: seq<char>,
  period_number: int,
  recalculated_cents: int,
  client_cents: int,
  variance_cents: int,
  variance_pct_scaled: int,
  flagged: bool
)
datatype Out = Out(
  tol_abs_cents: int,
  tol_pct_scaled: int,
  tolerance_declared: bool,
  dep: DepOut,
  others: seq<ItemOut>,
  eps_present: bool,
  eps_basic_cents: int,
  eps_client_basic_cents: int,
  eps_basic_variance: int,
  eps_diluted_cents: int,
  eps_client_diluted_cents: int,
  eps_diluted_variance: int,
  eps_flagged: bool,
  total_items: int,
  flagged_count: int
)

function absInt(x: int): int
{
  if x < 0 then -x else x
}

function varianceOf(recalculated: int, client: int): int
{
  recalculated - client
}

function variancePctOf(variance: int, base: int): int
{
  if base == 0 then 0 else (variance * 10000) / base
}

function within(variance: int, base: int, tol_abs: int, tol_pct: int): bool
{
  absInt(variance) <= tol_abs && (base == 0 || absInt(variancePctOf(variance, base)) <= tol_pct)
}

function flaggedOf(variance: int, base: int, tol_abs: int, tol_pct: int): bool
{
  !within(variance, base, tol_abs, tol_pct)
}

function itemOf(it: ItemIn, tol_abs: int, tol_pct: int): ItemOut
{
  var v := varianceOf(it.recalculated_cents, it.client_cents);
  ItemOut(it.present, it.recalculated_cents, it.client_cents, v,
    variancePctOf(v, it.client_cents), flaggedOf(v, it.client_cents, tol_abs, tol_pct))
}

function mapOtherItems(items: seq<ItemIn>, tol_abs: int, tol_pct: int): seq<ItemOut>
  decreases |items|
{
  if |items| == 0 then [] else [itemOf(items[0], tol_abs, tol_pct)] + mapOtherItems(items[1..], tol_abs, tol_pct)
}

function presentCount(items: seq<ItemIn>): int
  decreases |items|
{
  if |items| == 0 then 0 else (if items[0].present then 1 else 0) + presentCount(items[1..])
}

function flaggedCount(items: seq<ItemOut>): int
  decreases |items|
{
  if |items| == 0 then 0 else (if items[0].present && items[0].flagged then 1 else 0) + flaggedCount(items[1..])
}

function ddbBookAfter(cost: int, salvage: int, life: int, period: int): int
  decreases period
{
  if period <= 0 || life <= 0 then cost
  else
    var prev := ddbBookAfter(cost, salvage, life, period - 1);
    var candidate := (prev * 2) / life;
    var maxAllowed := if prev > salvage then prev - salvage else 0;
    var expense := if candidate < maxAllowed then candidate else maxAllowed;
    prev - expense
}

function ddbExpenseAt(cost: int, salvage: int, life: int, period: int): int
  decreases period
{
  if period <= 0 || life <= 0 then 0
  else
    var prev := ddbBookAfter(cost, salvage, life, period - 1);
    var candidate := (prev * 2) / life;
    var maxAllowed := if prev > salvage then prev - salvage else 0;
    if candidate < maxAllowed then candidate else maxAllowed
}

function depRecalc(
  meth: seq<char>, cost: int, salvage: int, life: int,
  units_total: int, units_period: int, period: int
): int
{
  if meth == "ddb" then ddbExpenseAt(cost, salvage, life, period)
  else if meth == "units_of_production" then
    if units_total > 0 then ((cost - salvage) / units_total) * units_period else 0
  else if life > 0 then (cost - salvage) / life
  else 0
}

lemma BasisAndRoundingHelpers()
  ensures absInt(-160000) == 160000
  ensures varianceOf(480000, 640000) == -160000
  ensures variancePctOf(-160000, 640000) == -2500
  ensures within(0, 100000, 0, 500)
  ensures !within(1000, 149000, 0, 500)
  ensures ddbExpenseAt(2000000, 200000, 5, 2) == 480000
  ensures depRecalc("straight_line", 1000000, 100000, 9, 0, 0, 1) == 100000
{
}

method TwinCompute(
  tol_abs_cents: int, tol_pct_scaled: int, tolerance_declared: bool,
  dep_present: bool, meth: seq<char>, cost_cents: int, salvage_cents: int,
  useful_life: int, units_total: int, units_period: int, period_number: int,
  client_cents: int, others: seq<ItemIn>,
  eps_present: bool, eps_basic_cents: int, eps_client_basic_cents: int,
  eps_diluted_cents: int, eps_client_diluted_cents: int
) returns (o: Out)
  requires tol_abs_cents >= 0 && tol_pct_scaled >= 0
  requires |others| == 3
  requires client_cents >= 0 && eps_client_basic_cents >= 0 && eps_client_diluted_cents >= 0
  // SPEC S1
  ensures o.tol_abs_cents == tol_abs_cents && o.tol_pct_scaled == tol_pct_scaled && o.tolerance_declared == tolerance_declared
  // SPEC S2
  ensures o.dep.recalculated_cents == depRecalc(meth, cost_cents, salvage_cents, useful_life, units_total, units_period, period_number)
  // SPEC S3
  ensures o.dep.variance_cents == varianceOf(o.dep.recalculated_cents, o.dep.client_cents) && o.dep.flagged == flaggedOf(o.dep.variance_cents, o.dep.client_cents, tol_abs_cents, tol_pct_scaled)
  // SPEC S4
  ensures o.others == mapOtherItems(others, tol_abs_cents, tol_pct_scaled)
  // SPEC S5
  ensures o.eps_present == eps_present && o.eps_flagged == (flaggedOf(o.eps_basic_variance, o.eps_client_basic_cents, tol_abs_cents, tol_pct_scaled) || flaggedOf(o.eps_diluted_variance, o.eps_client_diluted_cents, tol_abs_cents, tol_pct_scaled))
  // SPEC S6
  ensures o.total_items == (if dep_present then 1 else 0) + presentCount(others) + (if eps_present then 1 else 0)
  // SPEC S7
  ensures o.flagged_count == (if dep_present && o.dep.flagged then 1 else 0) + flaggedCount(o.others) + (if eps_present && o.eps_flagged then 1 else 0)
{
  var rec := depRecalc(meth, cost_cents, salvage_cents, useful_life, units_total, units_period, period_number);
  var v := varianceOf(rec, client_cents);
  var dep := DepOut(meth, period_number, rec, client_cents, v,
    variancePctOf(v, client_cents), flaggedOf(v, client_cents, tol_abs_cents, tol_pct_scaled));
  var os := mapOtherItems(others, tol_abs_cents, tol_pct_scaled);
  var vb := varianceOf(eps_basic_cents, eps_client_basic_cents);
  var vd := varianceOf(eps_diluted_cents, eps_client_diluted_cents);
  var ef := flaggedOf(vb, eps_client_basic_cents, tol_abs_cents, tol_pct_scaled)
         || flaggedOf(vd, eps_client_diluted_cents, tol_abs_cents, tol_pct_scaled);
  var total := (if dep_present then 1 else 0) + presentCount(others) + (if eps_present then 1 else 0);
  var flagged := (if dep_present && dep.flagged then 1 else 0) + flaggedCount(os) + (if eps_present && ef then 1 else 0);
  o := Out(tol_abs_cents, tol_pct_scaled, tolerance_declared, dep, os,
    eps_present, eps_basic_cents, eps_client_basic_cents, vb,
    eps_diluted_cents, eps_client_diluted_cents, vd, ef, total, flagged);
}

method AssertSpec(
  tol_abs_cents: int, tol_pct_scaled: int, tolerance_declared: bool,
  dep_present: bool, meth: seq<char>, cost_cents: int, salvage_cents: int,
  useful_life: int, units_total: int, units_period: int, period_number: int,
  client_cents: int, others: seq<ItemIn>,
  eps_present: bool, eps_basic_cents: int, eps_client_basic_cents: int,
  eps_diluted_cents: int, eps_client_diluted_cents: int
)
  requires tol_abs_cents >= 0 && tol_pct_scaled >= 0
  requires |others| == 3
  requires client_cents >= 0 && eps_client_basic_cents >= 0 && eps_client_diluted_cents >= 0
{
  var o := TwinCompute(tol_abs_cents, tol_pct_scaled, tolerance_declared,
    dep_present, meth, cost_cents, salvage_cents, useful_life, units_total,
    units_period, period_number, client_cents, others, eps_present,
    eps_basic_cents, eps_client_basic_cents, eps_diluted_cents,
    eps_client_diluted_cents);
  assert o.tol_abs_cents == tol_abs_cents && o.tol_pct_scaled == tol_pct_scaled && o.tolerance_declared == tolerance_declared;
  assert o.dep.recalculated_cents == depRecalc(meth, cost_cents, salvage_cents, useful_life, units_total, units_period, period_number);
  assert o.dep.variance_cents == varianceOf(o.dep.recalculated_cents, o.dep.client_cents) && o.dep.flagged == flaggedOf(o.dep.variance_cents, o.dep.client_cents, tol_abs_cents, tol_pct_scaled);
  assert o.others == mapOtherItems(others, tol_abs_cents, tol_pct_scaled);
  assert o.eps_present == eps_present && o.eps_flagged == (flaggedOf(o.eps_basic_variance, o.eps_client_basic_cents, tol_abs_cents, tol_pct_scaled) || flaggedOf(o.eps_diluted_variance, o.eps_client_diluted_cents, tol_abs_cents, tol_pct_scaled));
  assert o.total_items == (if dep_present then 1 else 0) + presentCount(others) + (if eps_present then 1 else 0);
  assert o.flagged_count == (if dep_present && o.dep.flagged then 1 else 0) + flaggedCount(o.others) + (if eps_present && o.eps_flagged then 1 else 0);
  BasisAndRoundingHelpers();
}
