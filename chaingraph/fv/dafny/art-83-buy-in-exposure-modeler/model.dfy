// Target: art-83-buy-in-exposure-modeler
//
// Model of compute(pp) over exact rationals: Dafny `real` IS the rationals.
// Money, rates, prices and quantities are `real`; day counts are `int`; strings
// are `seq<char>`. NO float types. The twin driver performs the kernel's pure
// input defaulting (asset_class -> liquid_equity, missing dates -> fail date,
// currency -> EUR, markup -> 0.05, premium -> 0.10) before entry.
// +(v).toFixed(2) is roundCents(v) = floor(v*100+1/2)/100 over exact reals,
// with monotonicity lemma RoundCentsMono. Clause ids follow spec-reconciled.md:
// AGREED and surviving CANDIDATE clauses are tagged // SPEC below.

function {:opaque} roundCents(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

function extensionDays(ac: seq<char>): int
{
  if ac == "liquid_equity" then 7
  else if ac == "government_bond" then 12
  else if ac == "other_bond" then 12
  else if ac == "sme_equity" then 22
  else if ac == "illiquid" then 22
  else 7
}

datatype FailIn = FailIn(
  asset_class: seq<char>,
  quantity: real,
  reference_price: real,
  fail_date_t: int,
  current_date_t: int,
  currency: seq<char>
)

datatype FailOut = FailOut(
  asset_class: seq<char>,
  quantity: real,
  reference_price: real,
  notional: real,
  days_elapsed: int,
  extension_days_threshold: int,
  buyin_eligible: bool,
  buyin_cost: real,
  cash_comp_alt: real,
  currency: seq<char>,
  buyin_markup_pct: real,
  cash_comp_premium_pct: real
)

datatype Out = Out(
  total_buyin_exposure: real,
  total_cash_comp_exposure: real,
  buyin_triggered_count: int,
  total_fails: int,
  modeled_fails: seq<FailOut>
)

function EligibleCount(mfs: seq<FailOut>): int
  decreases |mfs|
{
  if |mfs| == 0 then 0 else (if mfs[0].buyin_eligible then 1 else 0) + EligibleCount(mfs[1..])
}

function SumBuyin(mfs: seq<FailOut>): real
  decreases |mfs|
{
  if |mfs| == 0 then 0.0 else mfs[0].buyin_cost + SumBuyin(mfs[1..])
}

function SumCash(mfs: seq<FailOut>): real
  decreases |mfs|
{
  if |mfs| == 0 then 0.0 else mfs[0].cash_comp_alt + SumCash(mfs[1..])
}

function GoodFail(f: FailOut): bool
{
  f.days_elapsed >= 0 &&
  f.extension_days_threshold == extensionDays(f.asset_class) &&
  f.buyin_eligible == (f.days_elapsed >= f.extension_days_threshold) &&
  f.notional == roundCents(f.quantity * f.reference_price) &&
  (f.buyin_eligible ==> f.buyin_cost == roundCents(f.quantity * f.reference_price * (1.0 + f.buyin_markup_pct))) &&
  (f.buyin_eligible ==> f.cash_comp_alt == roundCents(f.quantity * f.reference_price * (1.0 + f.cash_comp_premium_pct))) &&
  (!f.buyin_eligible ==> f.buyin_cost == 0.0 && f.cash_comp_alt == 0.0) &&
  7 <= f.extension_days_threshold <= 22 &&
  (f.extension_days_threshold == 7 || f.extension_days_threshold == 12 || f.extension_days_threshold == 22)
}

function ModelFail(f: FailIn, markup: real, cashPrem: real): FailOut
{
  var ac := f.asset_class;
  var ed := extensionDays(ac);
  var days := if f.current_date_t - f.fail_date_t < 0 then 0 else f.current_date_t - f.fail_date_t;
  var elig := days >= ed;
  var notional := roundCents(f.quantity * f.reference_price);
  var bc := if elig then roundCents(f.quantity * f.reference_price * (1.0 + markup)) else 0.0;
  var ca := if elig then roundCents(f.quantity * f.reference_price * (1.0 + cashPrem)) else 0.0;
  FailOut(ac, f.quantity, f.reference_price, notional, days, ed, elig, bc, ca, f.currency, markup, cashPrem)
}

function ModelFails(fails: seq<FailIn>, markup: real, cashPrem: real): seq<FailOut>
  decreases |fails|
{
  if |fails| == 0 then []
  else [ModelFail(fails[0], markup, cashPrem)] + ModelFails(fails[1..], markup, cashPrem)
}

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma MulLeMonoLeft(c: real, a: real, b: real)
  requires c >= 0.0
  requires a <= b
  ensures c * a <= c * b
{
  assert c * b - c * a == c * (b - a);
  assert c * (b - a) >= 0.0;
}

// SPEC M1
lemma RoundCentsMono(a: real, b: real)
  requires a <= b
  ensures roundCents(a) <= roundCents(b)
{
  reveal roundCents();
  assert a * 100.0 + 0.5 <= b * 100.0 + 0.5;
  FloorMono(a * 100.0 + 0.5, b * 100.0 + 0.5);
  var fa := (a * 100.0 + 0.5).Floor;
  var fb := (b * 100.0 + 0.5).Floor;
  assert fa <= fb;
  assert (fa as real) <= (fb as real);
  assert 1.0 / 100.0 >= 0.0;
  MulLeMonoLeft(1.0 / 100.0, fa as real, fb as real);
}

lemma RoundCentsZero()
  ensures roundCents(0.0) == 0.0
{
  reveal roundCents();
}

lemma RoundCentsCong(a: real, b: real)
  requires a == b
  ensures roundCents(a) == roundCents(b)
{
}

lemma extensionDaysRange(ac: seq<char>)
  ensures 7 <= extensionDays(ac) <= 22
  ensures extensionDays(ac) == 7 || extensionDays(ac) == 12 || extensionDays(ac) == 22
{
}

lemma GoodFailAppend(mfs: seq<FailOut>, fo: FailOut)
  requires forall j :: 0 <= j < |mfs| ==> GoodFail(mfs[j])
  requires GoodFail(fo)
  ensures forall j :: 0 <= j < |mfs + [fo]| ==> GoodFail((mfs + [fo])[j])
{
  forall j | 0 <= j < |mfs + [fo]|
    ensures GoodFail((mfs + [fo])[j])
  {
    if j < |mfs| {
      assert (mfs + [fo])[j] == mfs[j];
    } else {
      assert j == |mfs|;
      assert (mfs + [fo])[j] == fo;
    }
  }
}

lemma ModelFailGood(f: FailIn, markup: real, cashPrem: real)
  ensures GoodFail(ModelFail(f, markup, cashPrem))
{
  extensionDaysRange(f.asset_class);
  var d := ModelFail(f, markup, cashPrem);
  assert d.asset_class == f.asset_class;
  assert d.quantity == f.quantity;
  assert d.reference_price == f.reference_price;
  assert d.extension_days_threshold == extensionDays(f.asset_class);
  assert d.days_elapsed == (if f.current_date_t - f.fail_date_t < 0 then 0 else f.current_date_t - f.fail_date_t);
  assert d.buyin_eligible == (d.days_elapsed >= d.extension_days_threshold);
  assert d.buyin_markup_pct == markup;
  assert d.cash_comp_premium_pct == cashPrem;
  {
    var a := d.quantity * d.reference_price;
    var b := f.quantity * f.reference_price;
    assert a == b;
    RoundCentsCong(a, b);
    assert d.notional == roundCents(d.quantity * d.reference_price);
  }
  if d.buyin_eligible {
    {
      var a := d.quantity * d.reference_price * (1.0 + d.buyin_markup_pct);
      var b := f.quantity * f.reference_price * (1.0 + markup);
      assert a == b;
      RoundCentsCong(a, b);
      assert d.buyin_cost == roundCents(d.quantity * d.reference_price * (1.0 + d.buyin_markup_pct));
    }
    {
      var a := d.quantity * d.reference_price * (1.0 + d.cash_comp_premium_pct);
      var b := f.quantity * f.reference_price * (1.0 + cashPrem);
      assert a == b;
      RoundCentsCong(a, b);
      assert d.cash_comp_alt == roundCents(d.quantity * d.reference_price * (1.0 + d.cash_comp_premium_pct));
    }
  } else {
    assert d.buyin_cost == 0.0;
    assert d.cash_comp_alt == 0.0;
  }
}

lemma ModelFailsGood(fails: seq<FailIn>, markup: real, cashPrem: real)
  decreases |fails|
  ensures forall i :: 0 <= i < |ModelFails(fails, markup, cashPrem)| ==> GoodFail(ModelFails(fails, markup, cashPrem)[i])
{
  if |fails| > 0 {
    ModelFailGood(fails[0], markup, cashPrem);
    ModelFailsGood(fails[1..], markup, cashPrem);
    assert ModelFails(fails, markup, cashPrem) == [ModelFail(fails[0], markup, cashPrem)] + ModelFails(fails[1..], markup, cashPrem);
    GoodFailAppend(ModelFails(fails[1..], markup, cashPrem), ModelFail(fails[0], markup, cashPrem));
  }
}

lemma ModelFailsLength(fails: seq<FailIn>, markup: real, cashPrem: real)
  decreases |fails|
  ensures |ModelFails(fails, markup, cashPrem)| == |fails|
{
  if |fails| > 0 {
    ModelFailsLength(fails[1..], markup, cashPrem);
  }
}

lemma EligibleCountNonneg(mfs: seq<FailOut>)
  decreases |mfs|
  ensures 0 <= EligibleCount(mfs)
{
  if |mfs| > 0 {
    EligibleCountNonneg(mfs[1..]);
  }
}

lemma EligibleCountBounds(mfs: seq<FailOut>)
  decreases |mfs|
  ensures 0 <= EligibleCount(mfs) <= |mfs|
{
  if |mfs| > 0 {
    EligibleCountBounds(mfs[1..]);
  }
}

lemma SumZeroIfNoEligible(mfs: seq<FailOut>)
  decreases |mfs|
  requires forall j :: 0 <= j < |mfs| ==> !mfs[j].buyin_eligible ==> mfs[j].buyin_cost == 0.0 && mfs[j].cash_comp_alt == 0.0
  requires EligibleCount(mfs) == 0
  ensures SumBuyin(mfs) == 0.0 && SumCash(mfs) == 0.0
{
  if |mfs| > 0 {
    EligibleCountNonneg(mfs[1..]);
    assert !mfs[0].buyin_eligible;
    assert mfs[0].buyin_cost == 0.0;
    assert mfs[0].cash_comp_alt == 0.0;
    assert EligibleCount(mfs[1..]) == 0;
    SumZeroIfNoEligible(mfs[1..]);
  }
}

lemma TransferGood(mfs: seq<FailOut>, o: Out)
  requires o.modeled_fails == mfs
  requires forall i :: 0 <= i < |mfs| ==> GoodFail(mfs[i])
  ensures forall i :: 0 <= i < |o.modeled_fails| ==> GoodFail(o.modeled_fails[i])
{
  forall i | 0 <= i < |o.modeled_fails|
    ensures GoodFail(o.modeled_fails[i])
  {
    assert o.modeled_fails[i] == mfs[i];
  }
}

lemma TransferNotional(mfs: seq<FailOut>, o: Out)
  requires o.modeled_fails == mfs
  requires forall j :: 0 <= j < |mfs| ==> mfs[j].notional == roundCents(mfs[j].quantity * mfs[j].reference_price)
  ensures forall i :: 0 <= i < |o.modeled_fails| ==> o.modeled_fails[i].notional == roundCents(o.modeled_fails[i].quantity * o.modeled_fails[i].reference_price)
{
  forall i | 0 <= i < |o.modeled_fails|
    ensures o.modeled_fails[i].notional == roundCents(o.modeled_fails[i].quantity * o.modeled_fails[i].reference_price)
  {
    assert o.modeled_fails[i] == mfs[i];
    var a := o.modeled_fails[i].quantity * o.modeled_fails[i].reference_price;
    var b := mfs[i].quantity * mfs[i].reference_price;
    assert a == b;
    RoundCentsCong(a, b);
    assert o.modeled_fails[i].notional == mfs[i].notional;
  }
}

lemma TransferBuyinCost(mfs: seq<FailOut>, o: Out)
  requires o.modeled_fails == mfs
  requires forall j :: 0 <= j < |mfs| ==> mfs[j].buyin_eligible ==> mfs[j].buyin_cost == roundCents(mfs[j].quantity * mfs[j].reference_price * (1.0 + mfs[j].buyin_markup_pct))
  ensures forall i :: 0 <= i < |o.modeled_fails| ==> o.modeled_fails[i].buyin_eligible ==> o.modeled_fails[i].buyin_cost == roundCents(o.modeled_fails[i].quantity * o.modeled_fails[i].reference_price * (1.0 + o.modeled_fails[i].buyin_markup_pct))
{
  forall i | 0 <= i < |o.modeled_fails|
    ensures o.modeled_fails[i].buyin_eligible ==> o.modeled_fails[i].buyin_cost == roundCents(o.modeled_fails[i].quantity * o.modeled_fails[i].reference_price * (1.0 + o.modeled_fails[i].buyin_markup_pct))
  {
    assert o.modeled_fails[i] == mfs[i];
    if o.modeled_fails[i].buyin_eligible {
      assert mfs[i].buyin_eligible;
      var a := o.modeled_fails[i].quantity * o.modeled_fails[i].reference_price * (1.0 + o.modeled_fails[i].buyin_markup_pct);
      var b := mfs[i].quantity * mfs[i].reference_price * (1.0 + mfs[i].buyin_markup_pct);
      assert a == b;
      RoundCentsCong(a, b);
      assert o.modeled_fails[i].buyin_cost == mfs[i].buyin_cost;
    }
  }
}

lemma TransferCashAlt(mfs: seq<FailOut>, o: Out)
  requires o.modeled_fails == mfs
  requires forall j :: 0 <= j < |mfs| ==> mfs[j].buyin_eligible ==> mfs[j].cash_comp_alt == roundCents(mfs[j].quantity * mfs[j].reference_price * (1.0 + mfs[j].cash_comp_premium_pct))
  ensures forall i :: 0 <= i < |o.modeled_fails| ==> o.modeled_fails[i].buyin_eligible ==> o.modeled_fails[i].cash_comp_alt == roundCents(o.modeled_fails[i].quantity * o.modeled_fails[i].reference_price * (1.0 + o.modeled_fails[i].cash_comp_premium_pct))
{
  forall i | 0 <= i < |o.modeled_fails|
    ensures o.modeled_fails[i].buyin_eligible ==> o.modeled_fails[i].cash_comp_alt == roundCents(o.modeled_fails[i].quantity * o.modeled_fails[i].reference_price * (1.0 + o.modeled_fails[i].cash_comp_premium_pct))
  {
    assert o.modeled_fails[i] == mfs[i];
    if o.modeled_fails[i].buyin_eligible {
      assert mfs[i].buyin_eligible;
      var a := o.modeled_fails[i].quantity * o.modeled_fails[i].reference_price * (1.0 + o.modeled_fails[i].cash_comp_premium_pct);
      var b := mfs[i].quantity * mfs[i].reference_price * (1.0 + mfs[i].cash_comp_premium_pct);
      assert a == b;
      RoundCentsCong(a, b);
      assert o.modeled_fails[i].cash_comp_alt == mfs[i].cash_comp_alt;
    }
  }
}

method TwinCompute(
  fails: seq<FailIn>,
  markup: real,
  cashPrem: real
) returns (o: Out)
  // SPEC S1
  ensures o.total_fails == |fails|
  // SPEC S2
  ensures |o.modeled_fails| == o.total_fails
  // SPEC S3
  ensures 0 <= o.buyin_triggered_count <= o.total_fails
  // SPEC S4
  ensures o.buyin_triggered_count == EligibleCount(o.modeled_fails)
  // SPEC S5
  ensures o.total_buyin_exposure == roundCents(SumBuyin(o.modeled_fails))
  // SPEC S6
  ensures o.total_cash_comp_exposure == roundCents(SumCash(o.modeled_fails))
  // SPEC S7
  ensures forall i :: 0 <= i < |o.modeled_fails| ==> o.modeled_fails[i].days_elapsed >= 0
  // SPEC S8
  ensures forall i :: 0 <= i < |o.modeled_fails| ==> o.modeled_fails[i].extension_days_threshold == extensionDays(o.modeled_fails[i].asset_class)
  // SPEC S9
  ensures forall i :: 0 <= i < |o.modeled_fails| ==> o.modeled_fails[i].buyin_eligible == (o.modeled_fails[i].days_elapsed >= o.modeled_fails[i].extension_days_threshold)
  // SPEC S10
  ensures forall i :: 0 <= i < |o.modeled_fails| ==> o.modeled_fails[i].notional == roundCents(o.modeled_fails[i].quantity * o.modeled_fails[i].reference_price)
  // SPEC S11
  ensures forall i :: 0 <= i < |o.modeled_fails| ==> o.modeled_fails[i].buyin_eligible ==> o.modeled_fails[i].buyin_cost == roundCents(o.modeled_fails[i].quantity * o.modeled_fails[i].reference_price * (1.0 + o.modeled_fails[i].buyin_markup_pct))
  // SPEC S12
  ensures forall i :: 0 <= i < |o.modeled_fails| ==> o.modeled_fails[i].buyin_eligible ==> o.modeled_fails[i].cash_comp_alt == roundCents(o.modeled_fails[i].quantity * o.modeled_fails[i].reference_price * (1.0 + o.modeled_fails[i].cash_comp_premium_pct))
  // SPEC S13
  ensures forall i :: 0 <= i < |o.modeled_fails| ==> !o.modeled_fails[i].buyin_eligible ==> o.modeled_fails[i].buyin_cost == 0.0 && o.modeled_fails[i].cash_comp_alt == 0.0
  // SPEC S14
  ensures forall i :: 0 <= i < |o.modeled_fails| ==> 7 <= o.modeled_fails[i].extension_days_threshold <= 22
  // SPEC S15
  ensures o.buyin_triggered_count == 0 ==> o.total_buyin_exposure == 0.0 && o.total_cash_comp_exposure == 0.0
  // SPEC S6B
  ensures forall i :: 0 <= i < |o.modeled_fails| ==> (o.modeled_fails[i].extension_days_threshold == 7 || o.modeled_fails[i].extension_days_threshold == 12 || o.modeled_fails[i].extension_days_threshold == 22)
{
  var mfs := ModelFails(fails, markup, cashPrem);
  o := Out(roundCents(SumBuyin(mfs)), roundCents(SumCash(mfs)), EligibleCount(mfs), |fails|, mfs);
  ModelFailsLength(fails, markup, cashPrem);
  ModelFailsGood(fails, markup, cashPrem);
  EligibleCountBounds(mfs);
  TransferGood(mfs, o);
  TransferNotional(mfs, o);
  TransferBuyinCost(mfs, o);
  TransferCashAlt(mfs, o);
  if o.buyin_triggered_count == 0 {
    RoundCentsZero();
    SumZeroIfNoEligible(mfs);
    assert o.total_buyin_exposure == 0.0;
    assert o.total_cash_comp_exposure == 0.0;
  }
}

method TwinComputeFull(fails: seq<FailIn>, markup: real, cashPrem: real) returns (o: Out)
{
  o := TwinCompute(fails, markup, cashPrem);
}

method AssertSpec(fails: seq<FailIn>, markup: real, cashPrem: real)
{
  var o := TwinCompute(fails, markup, cashPrem);
  // SPEC S1
  assert o.total_fails == |fails|;
  // SPEC S2
  assert |o.modeled_fails| == o.total_fails;
  // SPEC S3
  assert 0 <= o.buyin_triggered_count <= o.total_fails;
  // SPEC S4
  assert o.buyin_triggered_count == EligibleCount(o.modeled_fails);
  // SPEC S5
  assert o.total_buyin_exposure == roundCents(SumBuyin(o.modeled_fails));
  // SPEC S6
  assert o.total_cash_comp_exposure == roundCents(SumCash(o.modeled_fails));
  // SPEC S7
  assert forall i :: 0 <= i < |o.modeled_fails| ==> o.modeled_fails[i].days_elapsed >= 0;
  // SPEC S8
  assert forall i :: 0 <= i < |o.modeled_fails| ==> o.modeled_fails[i].extension_days_threshold == extensionDays(o.modeled_fails[i].asset_class);
  // SPEC S9
  assert forall i :: 0 <= i < |o.modeled_fails| ==> o.modeled_fails[i].buyin_eligible == (o.modeled_fails[i].days_elapsed >= o.modeled_fails[i].extension_days_threshold);
  // SPEC S10
  assert forall i :: 0 <= i < |o.modeled_fails| ==> o.modeled_fails[i].notional == roundCents(o.modeled_fails[i].quantity * o.modeled_fails[i].reference_price);
  // SPEC S11
  assert forall i :: 0 <= i < |o.modeled_fails| ==> o.modeled_fails[i].buyin_eligible ==> o.modeled_fails[i].buyin_cost == roundCents(o.modeled_fails[i].quantity * o.modeled_fails[i].reference_price * (1.0 + o.modeled_fails[i].buyin_markup_pct));
  // SPEC S12
  assert forall i :: 0 <= i < |o.modeled_fails| ==> o.modeled_fails[i].buyin_eligible ==> o.modeled_fails[i].cash_comp_alt == roundCents(o.modeled_fails[i].quantity * o.modeled_fails[i].reference_price * (1.0 + o.modeled_fails[i].cash_comp_premium_pct));
  // SPEC S13
  assert forall i :: 0 <= i < |o.modeled_fails| ==> !o.modeled_fails[i].buyin_eligible ==> o.modeled_fails[i].buyin_cost == 0.0 && o.modeled_fails[i].cash_comp_alt == 0.0;
  // SPEC S14
  assert forall i :: 0 <= i < |o.modeled_fails| ==> 7 <= o.modeled_fails[i].extension_days_threshold <= 22;
  // SPEC S15
  assert o.buyin_triggered_count == 0 ==> o.total_buyin_exposure == 0.0 && o.total_cash_comp_exposure == 0.0;
  // SPEC S6B
  assert forall i :: 0 <= i < |o.modeled_fails| ==> (o.modeled_fails[i].extension_days_threshold == 7 || o.modeled_fails[i].extension_days_threshold == 12 || o.modeled_fails[i].extension_days_threshold == 22);
}

method CheckRoundMonotone(a: real, b: real)
  requires a <= b
{
  RoundCentsMono(a, b);
  assert roundCents(a) <= roundCents(b);
}

method CheckExtensionRange(ac: seq<char>)
{
  extensionDaysRange(ac);
  assert 7 <= extensionDays(ac) <= 22;
  assert extensionDays(ac) == 7 || extensionDays(ac) == 12 || extensionDays(ac) == 22;
}
