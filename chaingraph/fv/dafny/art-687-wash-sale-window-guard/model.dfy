// Target: art-687-wash-sale-window-guard
// Dafny model. Model of compute(pp) over exact reals, ints and bools.
// NO float types anywhere. Dates are reduced by the driver to integer epoch
// days from caller-declared ISO strings; the named 61 day rule is sale_day - 30
// through sale_day + 30 inclusive. The driver applies the fail-closed guards
// and normalizes rows before calling TwinCompute.

function round2(x: real): real
{
  ((x * 100.0 + 0.5).Floor as real) / 100.0
}

function countInWindow(days: seq<int>, types: seq<seq<char>>, lo: int, hi: int): int
  requires |days| == |types|
  decreases |days|
{
  if |days| == 0 then 0
  else (if days[0] >= lo && days[0] <= hi then 1 else 0) +
       countInWindow(days[1..], types[1..], lo, hi)
}

function iraInWindow(days: seq<int>, types: seq<seq<char>>, lo: int, hi: int): bool
  requires |days| == |types|
  decreases |days|
{
  if |days| == 0 then false
  else (days[0] >= lo && days[0] <= hi && types[0] == "tax_deferred") ||
       iraInWindow(days[1..], types[1..], lo, hi)
}

function overallOf(flagged: bool): seq<char>
{
  if flagged then "WASH_SALE_FLAGGED" else "WASH_SALE_CLEAR"
}

lemma CountNonneg(days: seq<int>, types: seq<seq<char>>, lo: int, hi: int)
  requires |days| == |types|
  ensures countInWindow(days, types, lo, hi) >= 0
  decreases |days|
{
  if |days| > 0 {
    CountNonneg(days[1..], types[1..], lo, hi);
  }
}

lemma IraImpliesCount(days: seq<int>, types: seq<seq<char>>, lo: int, hi: int)
  requires |days| == |types|
  ensures iraInWindow(days, types, lo, hi) ==> countInWindow(days, types, lo, hi) > 0
  decreases |days|
{
  if |days| > 0 {
    CountNonneg(days[1..], types[1..], lo, hi);
    IraImpliesCount(days[1..], types[1..], lo, hi);
  }
}

lemma Round2OfCents(k: int)
  requires k >= 0
  ensures round2((k as real) / 100.0) == (k as real) / 100.0
{
  assert ((k as real) / 100.0 * 100.0 + 0.5).Floor == k;
}

datatype Out = Out(
  window_start_day: int,
  window_end_day: int,
  replacements_in_window: int,
  disallowed_loss: real,
  ira_trap: bool,
  flagged: bool,
  overall: seq<char>
)

method TwinCompute(sale_day: int, loss: real, purchase_days: seq<int>, purchase_types: seq<seq<char>>) returns (o: Out)
  requires |purchase_days| == |purchase_types|
  requires loss >= 0.0
  // SPEC S1
  ensures o.window_start_day == sale_day - 30
  // SPEC S2
  ensures o.window_end_day == sale_day + 30
  // SPEC S3
  ensures o.replacements_in_window == countInWindow(purchase_days, purchase_types, o.window_start_day, o.window_end_day)
  // SPEC S4
  ensures o.flagged == (o.replacements_in_window > 0)
  // SPEC S5
  ensures o.disallowed_loss == (if o.flagged then round2(loss) else 0.0)
  // SPEC S6
  ensures o.ira_trap == iraInWindow(purchase_days, purchase_types, o.window_start_day, o.window_end_day)
  // SPEC S7
  ensures o.overall == overallOf(o.flagged)
  // CANDIDATE S8
  ensures o.ira_trap ==> o.flagged
{
  var lo := sale_day - 30;
  var hi := sale_day + 30;
  var cnt := countInWindow(purchase_days, purchase_types, lo, hi);
  var flagged := cnt > 0;
  var trap := iraInWindow(purchase_days, purchase_types, lo, hi);
  var dis := if flagged then round2(loss) else 0.0;
  IraImpliesCount(purchase_days, purchase_types, lo, hi);
  o := Out(lo, hi, cnt, dis, trap, flagged, overallOf(flagged));
}

method AssertSpec(sale_day: int, loss: real, purchase_days: seq<int>, purchase_types: seq<seq<char>>)
  requires |purchase_days| == |purchase_types|
  requires loss >= 0.0
{
  var o := TwinCompute(sale_day, loss, purchase_days, purchase_types);
  assert o.window_start_day == sale_day - 30;
  assert o.window_end_day == sale_day + 30;
  assert o.replacements_in_window == countInWindow(purchase_days, purchase_types, o.window_start_day, o.window_end_day);
  assert o.flagged == (o.replacements_in_window > 0);
  assert o.disallowed_loss == (if o.flagged then round2(loss) else 0.0);
  assert o.ira_trap == iraInWindow(purchase_days, purchase_types, o.window_start_day, o.window_end_day);
  assert o.overall == overallOf(o.flagged);
  assert o.ira_trap ==> o.flagged;
  CountNonneg(purchase_days, purchase_types, sale_day - 30, sale_day + 30);
  Round2OfCents(120000);
  var none := TwinCompute(sale_day, loss, [], []);
  assert none.replacements_in_window == 0;
  assert none.flagged == false;
  assert none.ira_trap == false;
  assert none.overall == "WASH_SALE_CLEAR";
  assert none.disallowed_loss == 0.0;
}
