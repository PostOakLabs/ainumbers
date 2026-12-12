// Target: art-373-recompute-fund-nav
// Mechanical proof model; no human wrote the spec.
//
// MONEY DOMAIN. Every quantity, price, FX rate, accrual and liability is an int
// scaled by 10^8, which is the kernel's own fixed-point domain (SCALE_EXP = 8,
// toFixed()). Integer arithmetic here is exact and mirrors the kernel's BigInt
// operators one for one, so no float type appears anywhere in this file.
//
// MODELLED: the per-holding quantity x price x FX chain, the accrual amount
// formula including the day-count fraction, the income/expense split, the
// liability chain, the assets/liabilities/net-assets identity, the structural
// guard, and the NAV division with all three rounding modes.
//
// DRIVER SIDE, NOT MODELLED HERE: decimal-string parsing (toFixed), the
// security_id / description / currency / day_count_convention label fields, the
// not_proven / fence / regulatory_framework text, and the per-line rendering of
// the accrual and liability arrays.

const SCALE_EXP: int := 8
const SCALE: int := 100000000

datatype OptInt = NoInt | HasInt(v: int)

// One accrual item. `given` is (item.amount != null); `days_f` and `year_f` are
// toFixed(days) and toFixed(year_days), so a fractional day count survives.
// `side` is 0 for income, 1 for expense.
datatype Acc = Acc(given: bool, amt: int, prin: int, rate: int, days_f: int, year_f: int, fx: int, side: int)

datatype Out = Out(
  holdings_value: int,
  accrued_income_total: int,
  accrued_expense_total: int,
  liabilities_total: int,
  total_assets: int,
  total_liabilities: int,
  net_assets: int,
  shares_fixed: int,
  structural: bool,
  nav: OptInt,
  line_local: seq<int>,
  line_base: seq<int>
)

function absInt(x: int): int
{
  if x < 0 then -x else x
}

// Truncation toward zero, matching JS BigInt division. Dafny's / on int is
// Euclidean, so the negative cases are written out explicitly.
function truncDiv(a: int, b: int): int
  requires b != 0
{
  if a >= 0 then
    (if b > 0 then a / b else -(a / (-b)))
  else
    (if b > 0 then -((-a) / b) else ((-a) / (-b)))
}

function mulFixed(a: int, b: int): int
{
  truncDiv(a * b, SCALE)
}

function divFixed(a: int, b: int): int
  requires b != 0
{
  truncDiv(a * SCALE, b)
}

predicate validPlaces(p: int)
{
  0 <= p <= SCALE_EXP
}

// roundFixedToString's integer core. mode_code: 0 half_up, 1 half_even,
// 2 truncate (kernel.mjs:421-428). Negative zero collapses to zero, matching
// the kernel's `(neg && q !== 0n)` guard.
function roundFixedD(value: int, d: int, mode_code: int): int
  requires d > 0
{
  var neg := value < 0;
  var a := absInt(value);
  var q := a / d;
  var r := a % d;
  var twice := r * 2;
  var q2 :=
    if mode_code == 2 then q
    else if mode_code == 1 then
      (if twice > d || (twice == d && q % 2 == 1) then q + 1 else q)
    else
      (if twice >= d then q + 1 else q);
  if neg && q2 != 0 then -q2 else q2
}

// 10^(SCALE_EXP - places), written out as literals so its positivity needs no
// induction.
function roundFixed(value: int, places: int, mode_code: int): int
  requires validPlaces(places)
{
  if places == 0 then roundFixedD(value, 100000000, mode_code)
  else if places == 1 then roundFixedD(value, 10000000, mode_code)
  else if places == 2 then roundFixedD(value, 1000000, mode_code)
  else if places == 3 then roundFixedD(value, 100000, mode_code)
  else if places == 4 then roundFixedD(value, 10000, mode_code)
  else if places == 5 then roundFixedD(value, 1000, mode_code)
  else if places == 6 then roundFixedD(value, 100, mode_code)
  else if places == 7 then roundFixedD(value, 10, mode_code)
  else roundFixedD(value, 1, mode_code)
}

// --- accruals (kernel.mjs:452-463) -----------------------------------------
// amount present: use it. Otherwise principal x annual_rate x (days / year_days),
// with the day-count fraction computed in the fixed-point domain exactly as the
// kernel's divFixed(daysFixed, yearDaysFixed) does. divFixed returns 0 for a zero
// denominator, so year_f == 0 is modelled as 0 rather than as a division.
function accrualAmount(a: Acc): int
{
  if a.given then a.amt
  else mulFixed(mulFixed(a.prin, a.rate),
                (if a.year_f == 0 then 0 else divFixed(a.days_f, a.year_f)))
}

// --- holdings (kernel.mjs:502-516) -----------------------------------------

function localAt(qty: seq<int>, price: seq<int>, i: int): int
  requires |qty| == |price|
  requires 0 <= i < |qty|
{
  mulFixed(qty[i], price[i])
}

function baseAt(qty: seq<int>, price: seq<int>, hfx: seq<int>, i: int): int
  requires |qty| == |price| && |price| == |hfx|
  requires 0 <= i < |qty|
{
  mulFixed(localAt(qty, price, i), hfx[i])
}

function localsFrom(qty: seq<int>, price: seq<int>, k: int): seq<int>
  requires |qty| == |price|
  requires 0 <= k <= |qty|
  decreases |qty| - k
{
  if k == |qty| then []
  else [localAt(qty, price, k)] + localsFrom(qty, price, k + 1)
}

function basesFrom(qty: seq<int>, price: seq<int>, hfx: seq<int>, k: int): seq<int>
  requires |qty| == |price| && |price| == |hfx|
  requires 0 <= k <= |qty|
  decreases |qty| - k
{
  if k == |qty| then []
  else [baseAt(qty, price, hfx, k)] + basesFrom(qty, price, hfx, k + 1)
}

// The total, accumulated independently of the per-line sequence, so that the
// equality with the sum of the sequence is a real statement and not a restatement
// of the definition.
function holdingsSumFrom(qty: seq<int>, price: seq<int>, hfx: seq<int>, i: int): int
  requires |qty| == |price| && |price| == |hfx|
  requires 0 <= i <= |qty|
  decreases |qty| - i
{
  if i == |qty| then 0
  else baseAt(qty, price, hfx, i) + holdingsSumFrom(qty, price, hfx, i + 1)
}

function sumSeq(s: seq<int>): int
  decreases |s|
{
  if |s| == 0 then 0 else s[0] + sumSeq(s[1..])
}

// --- accrual and liability totals ------------------------------------------

function accBaseSum(acc: seq<Acc>, side: int, i: int): int
  requires 0 <= i <= |acc|
  decreases |acc| - i
{
  if i == |acc| then 0
  else (if acc[i].side == side then mulFixed(accrualAmount(acc[i]), acc[i].fx) else 0)
       + accBaseSum(acc, side, i + 1)
}

function liabBaseAt(amt: seq<int>, fx: seq<int>, i: int): int
  requires |amt| == |fx|
  requires 0 <= i < |amt|
{
  mulFixed(amt[i], fx[i])
}

function liabSumFrom(amt: seq<int>, fx: seq<int>, i: int): int
  requires |amt| == |fx|
  requires 0 <= i <= |amt|
  decreases |amt| - i
{
  if i == |amt| then 0
  else liabBaseAt(amt, fx, i) + liabSumFrom(amt, fx, i + 1)
}

// --- lemmas -----------------------------------------------------------------

lemma SumBases(qty: seq<int>, price: seq<int>, hfx: seq<int>, k: int)
  requires |qty| == |price| && |price| == |hfx|
  requires 0 <= k <= |qty|
  decreases |qty| - k
  ensures sumSeq(basesFrom(qty, price, hfx, k)) == holdingsSumFrom(qty, price, hfx, k)
{
  if k < |qty| {
    SumBases(qty, price, hfx, k + 1);
  }
}

lemma BasesLength(qty: seq<int>, price: seq<int>, hfx: seq<int>, k: int)
  requires |qty| == |price| && |price| == |hfx|
  requires 0 <= k <= |qty|
  decreases |qty| - k
  ensures |basesFrom(qty, price, hfx, k)| == |qty| - k
{
  if k < |qty| {
    BasesLength(qty, price, hfx, k + 1);
  }
}

lemma LocalsLength(qty: seq<int>, price: seq<int>, k: int)
  requires |qty| == |price|
  requires 0 <= k <= |qty|
  decreases |qty| - k
  ensures |localsFrom(qty, price, k)| == |qty| - k
{
  if k < |qty| {
    LocalsLength(qty, price, k + 1);
  }
}

// The three rounding modes, distinguished by properties that do not depend on
// the places argument. These are what make a mutant in roundFixedD visible.

lemma RoundSigns(v: int, d: int, mode_code: int)
  requires d > 0
  ensures v >= 0 ==> 0 <= roundFixedD(v, d, mode_code)
  ensures v <= 0 ==> roundFixedD(v, d, mode_code) <= 0
{
}

lemma HalfUpDominatesTruncate(v: int, d: int)
  requires d > 0
  requires v >= 0
  ensures roundFixedD(v, d, 2) <= roundFixedD(v, d, 0)
  ensures roundFixedD(v, d, 0) <= roundFixedD(v, d, 2) + 1
{
}

lemma HalfEvenAtMostHalfUp(v: int, d: int)
  requires d > 0
  requires v >= 0
  ensures roundFixedD(v, d, 1) <= roundFixedD(v, d, 0)
{
}

// --- the recompute ----------------------------------------------------------

method TwinCompute(
  qty: seq<int>,
  price: seq<int>,
  hfx: seq<int>,
  acc: seq<Acc>,
  liab_amt: seq<int>,
  liab_fx: seq<int>,
  shares: int,
  places: int,
  mode_code: int
) returns (o: Out)
  requires |qty| == |price| && |price| == |hfx|
  requires |liab_amt| == |liab_fx|
  requires validPlaces(places)
  // SPEC S1
  ensures o.holdings_value == sumSeq(o.line_base)
  // SPEC S2
  ensures |o.line_base| == |qty|
  // SPEC S3
  ensures |o.line_local| == |qty|
  // SPEC S4
  ensures o.holdings_value == holdingsSumFrom(qty, price, hfx, 0)
  // SPEC S5
  ensures o.accrued_income_total == accBaseSum(acc, 0, 0)
  // SPEC S6
  ensures o.accrued_expense_total == accBaseSum(acc, 1, 0)
  // SPEC S7
  ensures o.liabilities_total == liabSumFrom(liab_amt, liab_fx, 0)
  // SPEC S8
  ensures o.total_assets == o.holdings_value + o.accrued_income_total
  // SPEC S9
  ensures o.total_liabilities == o.liabilities_total + o.accrued_expense_total
  // SPEC S10
  ensures o.net_assets == o.total_assets - o.total_liabilities
  // SPEC S11
  ensures o.shares_fixed == shares
  // SPEC S12
  ensures o.structural == (shares <= 0)
  // SPEC S13
  ensures (o.nav == NoInt) == o.structural
  // SPEC S14
  ensures !o.structural ==> o.nav == HasInt(roundFixed(divFixed(o.net_assets, shares), places, mode_code))
{
  var locals := localsFrom(qty, price, 0);
  var bases := basesFrom(qty, price, hfx, 0);
  SumBases(qty, price, hfx, 0);
  BasesLength(qty, price, hfx, 0);
  LocalsLength(qty, price, 0);
  var hv := holdingsSumFrom(qty, price, hfx, 0);
  var inc := accBaseSum(acc, 0, 0);
  var exp := accBaseSum(acc, 1, 0);
  var lv := liabSumFrom(liab_amt, liab_fx, 0);
  var ta := hv + inc;
  var tl := lv + exp;
  var na := ta - tl;
  var structural := shares <= 0;
  var nav: OptInt :=
    if structural then NoInt
    else HasInt(roundFixed(divFixed(na, shares), places, mode_code));
  o := Out(hv, inc, exp, lv, ta, tl, na, shares, structural, nav, locals, bases);
}

method AssertSpec(
  qty: seq<int>,
  price: seq<int>,
  hfx: seq<int>,
  acc: seq<Acc>,
  liab_amt: seq<int>,
  liab_fx: seq<int>,
  shares: int,
  places: int,
  mode_code: int
)
  requires |qty| == |price| && |price| == |hfx|
  requires |liab_amt| == |liab_fx|
  requires validPlaces(places)
{
  var o := TwinCompute(qty, price, hfx, acc, liab_amt, liab_fx, shares, places, mode_code);
  assert o.holdings_value == sumSeq(o.line_base);
  assert |o.line_base| == |qty|;
  assert |o.line_local| == |qty|;
  assert o.holdings_value == holdingsSumFrom(qty, price, hfx, 0);
  assert o.accrued_income_total == accBaseSum(acc, 0, 0);
  assert o.accrued_expense_total == accBaseSum(acc, 1, 0);
  assert o.liabilities_total == liabSumFrom(liab_amt, liab_fx, 0);
  assert o.total_assets == o.holdings_value + o.accrued_income_total;
  assert o.total_liabilities == o.liabilities_total + o.accrued_expense_total;
  assert o.net_assets == o.total_assets - o.total_liabilities;
  assert o.shares_fixed == shares;
  assert o.structural == (shares <= 0);
  assert (o.nav == NoInt) == o.structural;
  assert !o.structural ==> o.nav == HasInt(roundFixed(divFixed(o.net_assets, shares), places, mode_code));

  // The three public rounding-matrix vectors reduce to one scaled value:
  // net assets 1005.00000000 over 1000.00000000 shares is 1.005 exactly.
  assert roundFixed(100500000, 2, 0) == 101;
  assert roundFixed(100500000, 2, 1) == 100;
  assert roundFixed(100500000, 2, 2) == 100;
  RoundSigns(100500000, 1000000, 0);
  HalfUpDominatesTruncate(100500000, 1000000);
  HalfEvenAtMostHalfUp(100500000, 1000000);

  // A zero share count fires the structural guard and emits no NAV.
  var none: seq<int> := [];
  var z := TwinCompute(none, none, none, [], none, none, 0, 2, 0);
  assert z.structural;
  assert z.nav == NoInt;
  assert z.holdings_value == 0;
  assert z.net_assets == 0;
}
