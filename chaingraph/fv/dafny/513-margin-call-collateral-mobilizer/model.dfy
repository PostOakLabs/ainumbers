// Target: 513-margin-call-collateral-mobilizer
// Machine-checked model over exact rationals.
//
//
// Model of compute(pp) over exact rationals: Dafny `real` IS the rationals.
// Money, rates, notionals and margins are `real`; counts are `int`. NO float types.
// instrument_type is post-classified by the driver: cls 0=uncleared-derivative,
// 1=SFT, 2=other; asset 0=cash_usd, 1=cash_eur, 2=ust, 3=gilt, 4=ig_corp, 5=equity.
// +x.toFixed(2) is exact-real round2 = floor(v*100+1/2)/100, marked opaque so
// the rounding lemmas are load-bearing. SFT-equity's haircut TABLE entry is
// null in the source; the emitted hc is 0 because of the fallback to zero.
// Proven properties over exact rationals.
//

function {:opaque} round2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

function absv(x: real): real
{
  if x < 0.0 then -x else x
}

function haircut(cls: int, asset: int): real
{
  if cls == 0 then
    if asset == 2 || asset == 3 then 1.0 / 50.0
    else if asset == 4 then 2.0 / 25.0
    else if asset == 5 then 3.0 / 20.0
    else 0.0
  else
    if asset == 2 || asset == 3 then 1.0 / 200.0
    else if asset == 4 then 1.0 / 50.0
    else 0.0
}

function ineligible(cls: int, asset: int): bool
{
  cls == 1 && asset == 5
}

datatype Row = Row(asset: int, notional: real, posted: bool)

function eligRaw(cls: int, r: Row): real
{
  if ineligible(cls, r.asset) then 0.0 else r.notional * (1.0 - haircut(cls, r.asset))
}

function imRaw(cls: int, mtm: real, ccp: bool): real
{
  if ccp then 0.0
  else if cls == 0 then absv(mtm)
  else if cls == 1 then absv(mtm) * (51.0 / 50.0)
  else 0.0
}

function vmRaw(cls: int, mtm: real, ccp: bool): real
{
  if ccp then 0.0
  else if cls == 0 then absv(mtm)
  else if cls == 1 then absv(mtm) * (1.0 / 500.0)
  else 0.0
}

function totalReq(cls: int, mtm: real, ccp: bool): real
{
  if ccp then 0.0 else imRaw(cls, mtm, ccp) + (if cls == 0 then vmRaw(cls, mtm, ccp) else 0.0)
}

function mobSum(cls: int, rows: seq<Row>, i: int): real
  decreases |rows| - i
{
  if i < 0 || i >= |rows| then 0.0
  else
    (if !rows[i].posted && eligRaw(cls, rows[i]) > 0.0 then round2(eligRaw(cls, rows[i])) else 0.0)
    + mobSum(cls, rows, i + 1)
}

function sumNotional(rows: seq<Row>, i: int): real
  decreases |rows| - i
{
  if i < 0 || i >= |rows| then 0.0 else rows[i].notional + sumNotional(rows, i + 1)
}

datatype RowOut = RowOut(asset: int, ineligible: bool, hc: real, eligible_value: real, mobilizable: bool)

datatype Out = Out(
  im_call: real,
  vm_call: real,
  total_required: real,
  total_mobilizable: real,
  gap: real,
  shortfall: bool,
  detail: seq<RowOut>,
  detail_len: int
)

// ---------------- rounding glue ----------------
lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma Round2Mono(a: real, b: real)
  requires a <= b
  ensures round2(a) <= round2(b)
{
  reveal round2();
  assert a * 100.0 + 0.5 <= b * 100.0 + 0.5;
  FloorMono(a * 100.0 + 0.5, b * 100.0 + 0.5);
}

lemma Round2Nonneg(x: real)
  requires 0.0 <= x
  ensures 0.0 <= round2(x)
{
  reveal round2();
  assert (x * 100.0 + 0.5).Floor >= 0;
}

lemma Round2Nonpos(x: real)
  requires x <= 0.0
  ensures round2(x) <= 0.0
{
  reveal round2();
  FloorMono(x * 100.0 + 0.5, 0.5);
  assert (0.5).Floor == 0;
}

lemma Round2Zero()
  ensures round2(0.0) == 0.0
{
  reveal round2();
}

lemma Round2Upper(x: real)
  ensures round2(x) <= x + 1.0 / 200.0
{
  reveal round2();
  var m := (x * 100.0 + 0.5).Floor;
  assert (m as real) <= x * 100.0 + 0.5;
}

lemma Round2Idem(x: real)
  ensures round2(round2(x)) == round2(x)
{
  reveal round2();
  var m := (x * 100.0 + 0.5).Floor;
  assert round2(x) == (m as real) / 100.0;
  assert ((m as real) + 0.5).Floor == m;
}

// ---------------- real arithmetic glue ----------------
lemma MulLeMonoLeft(c: real, a: real, b: real)
  requires c >= 0.0
  requires a <= b
  ensures c * a <= c * b
{
  assert c * b - c * a == c * (b - a);
  assert c * (b - a) >= 0.0;
}

lemma MulNonneg(a: real, b: real)
  requires a >= 0.0
  requires b >= 0.0
  ensures a * b >= 0.0
{
  assert a * b == b * a;
  MulLeMonoLeft(b, 0.0, a);
}

lemma AbsvNonneg(x: real)
  ensures 0.0 <= absv(x)
{
}

// ---------------- haircut / eligibility ----------------
lemma HaircutBound(cls: int, asset: int)
  ensures 0.0 <= haircut(cls, asset) && haircut(cls, asset) <= 1.0
{
}

lemma EligRawBounds(cls: int, r: Row)
  requires 0.0 <= r.notional
  ensures 0.0 <= eligRaw(cls, r) && eligRaw(cls, r) <= r.notional
{
  HaircutBound(cls, r.asset);
  if ineligible(cls, r.asset) {
    assert eligRaw(cls, r) == 0.0;
  } else {
    var h := haircut(cls, r.asset);
    assert 0.0 <= 1.0 - h <= 1.0;
    MulNonneg(r.notional, 1.0 - h);
    MulLeMonoLeft(r.notional, 1.0 - h, 1.0);
    assert eligRaw(cls, r) == r.notional * (1.0 - h);
    assert r.notional * 1.0 == r.notional;
  }
}

lemma EligValueBounds(cls: int, r: Row)
  requires 0.0 <= r.notional
  ensures 0.0 <= round2(eligRaw(cls, r)) && round2(eligRaw(cls, r)) <= r.notional + 1.0 / 200.0
{
  EligRawBounds(cls, r);
  Round2Nonneg(eligRaw(cls, r));
  Round2Upper(eligRaw(cls, r));
}

// ---------------- margin-call nonnegativity / cleared-zero ----------------
lemma ImRawNonneg(cls: int, mtm: real, ccp: bool)
  ensures 0.0 <= imRaw(cls, mtm, ccp)
{
  AbsvNonneg(mtm);
  if ccp {
    assert imRaw(cls, mtm, ccp) == 0.0;
  } else if cls == 0 {
    assert imRaw(cls, mtm, ccp) == absv(mtm);
  } else if cls == 1 {
    MulNonneg(absv(mtm), 51.0 / 50.0);
    assert imRaw(cls, mtm, ccp) == absv(mtm) * (51.0 / 50.0);
  } else {
    assert imRaw(cls, mtm, ccp) == 0.0;
  }
}

lemma VmRawNonneg(cls: int, mtm: real, ccp: bool)
  ensures 0.0 <= vmRaw(cls, mtm, ccp)
{
  AbsvNonneg(mtm);
  if ccp {
    assert vmRaw(cls, mtm, ccp) == 0.0;
  } else if cls == 0 {
    assert vmRaw(cls, mtm, ccp) == absv(mtm);
  } else if cls == 1 {
    MulNonneg(absv(mtm), 1.0 / 500.0);
    assert vmRaw(cls, mtm, ccp) == absv(mtm) * (1.0 / 500.0);
  } else {
    assert vmRaw(cls, mtm, ccp) == 0.0;
  }
}

lemma ClearedZero(cls: int, mtm: real)
  ensures imRaw(cls, mtm, true) == 0.0 && vmRaw(cls, mtm, true) == 0.0 && totalReq(cls, mtm, true) == 0.0
{
}

// ---------------- monotone IM in |mtm| ----------------
lemma ImRawMonoAbs(cls: int, a: real, b: real, ccp: bool)
  requires absv(a) <= absv(b)
  ensures imRaw(cls, a, ccp) <= imRaw(cls, b, ccp)
{
  if ccp {
    assert imRaw(cls, a, ccp) == 0.0 && imRaw(cls, b, ccp) == 0.0;
  } else if cls == 0 {
    assert imRaw(cls, a, ccp) == absv(a) && imRaw(cls, b, ccp) == absv(b);
  } else if cls == 1 {
    MulLeMonoLeft(51.0 / 50.0, absv(a), absv(b));
    assert imRaw(cls, a, ccp) == absv(a) * (51.0 / 50.0);
    assert imRaw(cls, b, ccp) == absv(b) * (51.0 / 50.0);
  } else {
    assert imRaw(cls, a, ccp) == 0.0 && imRaw(cls, b, ccp) == 0.0;
  }
}

lemma ImCallMonoAbs(cls: int, a: real, b: real, ccp: bool)
  requires absv(a) <= absv(b)
  ensures round2(imRaw(cls, a, ccp)) <= round2(imRaw(cls, b, ccp))
{
  ImRawMonoAbs(cls, a, b, ccp);
  Round2Mono(imRaw(cls, a, ccp), imRaw(cls, b, ccp));
}

// ---------------- fold bounds ----------------
lemma MobSumNonneg(cls: int, rows: seq<Row>, i: int)
  requires 0 <= i <= |rows|
  requires forall k :: 0 <= k < |rows| ==> 0.0 <= rows[k].notional
  ensures 0.0 <= mobSum(cls, rows, i)
  decreases |rows| - i
{
  if i < |rows| {
    var r := rows[i];
    EligValueBounds(cls, r);
    MobSumNonneg(cls, rows, i + 1);
    if !r.posted && eligRaw(cls, r) > 0.0 {
      assert mobSum(cls, rows, i) == round2(eligRaw(cls, r)) + mobSum(cls, rows, i + 1);
    } else {
      assert mobSum(cls, rows, i) == mobSum(cls, rows, i + 1);
    }
  }
}

lemma MobSumLeNotionalsPlusSlack(cls: int, rows: seq<Row>, i: int)
  requires 0 <= i <= |rows|
  requires forall k :: 0 <= k < |rows| ==> 0.0 <= rows[k].notional
  ensures mobSum(cls, rows, i) <= sumNotional(rows, i) + ((|rows| - i) as real) * (1.0 / 200.0)
  decreases |rows| - i
{
  if i < |rows| {
    var r := rows[i];
    EligValueBounds(cls, r);
    MobSumLeNotionalsPlusSlack(cls, rows, i + 1);
    assert |rows| - i == (|rows| - (i + 1)) + 1;
    assert sumNotional(rows, i) == r.notional + sumNotional(rows, i + 1);
    if !r.posted && eligRaw(cls, r) > 0.0 {
      assert mobSum(cls, rows, i) == round2(eligRaw(cls, r)) + mobSum(cls, rows, i + 1);
    } else {
      assert mobSum(cls, rows, i) == mobSum(cls, rows, i + 1);
    }
  }
}

// ---------------- compiled twin ----------------
method TwinCompute(
  cls: int,
  mtm: real,
  ccp: bool,
  rows: seq<Row>
) returns (o: Out)
  // SPEC S1
  ensures o.im_call == round2(imRaw(cls, mtm, ccp))
  // SPEC S2
  ensures o.vm_call == round2(vmRaw(cls, mtm, ccp))
  // SPEC S3
  ensures o.total_required == round2(totalReq(cls, mtm, ccp))
  // SPEC S4
  ensures o.total_mobilizable == round2(mobSum(cls, rows, 0))
  // SPEC S5
  ensures o.gap == round2(totalReq(cls, mtm, ccp) - mobSum(cls, rows, 0))
  // SPEC S6
  ensures o.shortfall == (0.0 < totalReq(cls, mtm, ccp) - mobSum(cls, rows, 0))
  // SPEC S7
  ensures o.detail_len == |rows|
  ensures |o.detail| == |rows|
  // SPEC S8
  ensures forall k :: 0 <= k < |rows| ==> o.detail[k].ineligible == ineligible(cls, rows[k].asset)
  // SPEC S9
  ensures forall k :: 0 <= k < |rows| ==> o.detail[k].eligible_value == round2(eligRaw(cls, rows[k]))
  // SPEC S10
  ensures forall k :: 0 <= k < |rows| ==> o.detail[k].mobilizable == (!rows[k].posted && 0.0 < eligRaw(cls, rows[k]))
  // SPEC S11
  ensures forall k :: 0 <= k < |rows| ==> o.detail[k].hc == haircut(cls, rows[k].asset)
  // SPEC S12
  ensures ccp ==> (o.im_call == 0.0 && o.vm_call == 0.0 && o.total_required == 0.0)
  // SPEC S13
  ensures 0.0 <= o.im_call && 0.0 <= o.vm_call
  // SPEC S14
  ensures forall k :: 0 <= k < |rows| && 0.0 <= rows[k].notional ==> 0.0 <= o.detail[k].eligible_value
  // Additional proven property.
  ensures (forall k :: 0 <= k < |rows| ==> 0.0 <= rows[k].notional) ==> 0.0 <= o.total_mobilizable
{
  var ir := imRaw(cls, mtm, ccp);
  var vr := vmRaw(cls, mtm, ccp);
  var tr := totalReq(cls, mtm, ccp);
  var ms := mobSum(cls, rows, 0);

  ImRawNonneg(cls, mtm, ccp);
  VmRawNonneg(cls, mtm, ccp);
  Round2Nonneg(ir);
  Round2Nonneg(vr);

  if ccp {
    ClearedZero(cls, mtm);
    Round2Zero();
    assert ir == 0.0 && vr == 0.0 && tr == 0.0;
    assert round2(ir) == 0.0 && round2(vr) == 0.0 && round2(tr) == 0.0;
  }

  if (forall k :: 0 <= k < |rows| ==> 0.0 <= rows[k].notional) {
    MobSumNonneg(cls, rows, 0);
    Round2Nonneg(ms);
  }

  var d: seq<RowOut> := [];
  var i := 0;
  while i < |rows|
    invariant 0 <= i <= |rows|
    invariant |d| == i
    invariant forall k :: 0 <= k < i ==> d[k].ineligible == ineligible(cls, rows[k].asset)
    invariant forall k :: 0 <= k < i ==> d[k].eligible_value == round2(eligRaw(cls, rows[k]))
    invariant forall k :: 0 <= k < i ==> d[k].mobilizable == (!rows[k].posted && 0.0 < eligRaw(cls, rows[k]))
    invariant forall k :: 0 <= k < i ==> d[k].hc == haircut(cls, rows[k].asset)
    invariant forall k :: 0 <= k < i ==> d[k].asset == rows[k].asset
    invariant forall k :: 0 <= k < i && 0.0 <= rows[k].notional ==> 0.0 <= d[k].eligible_value
  {
    var r := rows[i];
    if 0.0 <= r.notional {
      EligValueBounds(cls, r);
    }
    d := d + [RowOut(r.asset, ineligible(cls, r.asset), haircut(cls, r.asset), round2(eligRaw(cls, r)), !r.posted && 0.0 < eligRaw(cls, r))];
    i := i + 1;
  }

  o := Out(round2(ir), round2(vr), round2(tr), round2(ms), round2(tr - ms), 0.0 < tr - ms, d, |d|);
}

// Postcondition consumer: re-asserts every reconciled property from TwinCompute.
//
//
//
method TwinPostconditionConsumer(cls: int, mtm: real, ccp: bool, rows: seq<Row>)
{
  var o := TwinCompute(cls, mtm, ccp, rows);
  assert o.im_call == round2(imRaw(cls, mtm, ccp));
  assert o.vm_call == round2(vmRaw(cls, mtm, ccp));
  assert o.total_required == round2(totalReq(cls, mtm, ccp));
  assert o.total_mobilizable == round2(mobSum(cls, rows, 0));
  assert o.gap == round2(totalReq(cls, mtm, ccp) - mobSum(cls, rows, 0));
  assert o.shortfall == (0.0 < totalReq(cls, mtm, ccp) - mobSum(cls, rows, 0));
  assert o.detail_len == |rows|;
  assert forall k :: 0 <= k < |rows| ==> o.detail[k].ineligible == ineligible(cls, rows[k].asset);
  assert forall k :: 0 <= k < |rows| ==> o.detail[k].eligible_value == round2(eligRaw(cls, rows[k]));
  assert forall k :: 0 <= k < |rows| ==> o.detail[k].mobilizable == (!rows[k].posted && 0.0 < eligRaw(cls, rows[k]));
  assert forall k :: 0 <= k < |rows| ==> o.detail[k].hc == haircut(cls, rows[k].asset);
  assert ccp ==> (o.im_call == 0.0 && o.vm_call == 0.0 && o.total_required == 0.0);
  assert 0.0 <= o.im_call && 0.0 <= o.vm_call;
  assert forall k :: 0 <= k < |rows| && 0.0 <= rows[k].notional ==> 0.0 <= o.detail[k].eligible_value;
  assert (forall k :: 0 <= k < |rows| ==> 0.0 <= rows[k].notional) ==> 0.0 <= o.total_mobilizable;
}
