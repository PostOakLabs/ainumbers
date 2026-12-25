// Target: art-216-trid-tolerance-cure
// Exact-rational twin of the TRID tolerance decision (see SPEC.md).
datatype Bucket = Zero | Ten | NoLimit
datatype Fee = Fee(bucket: Bucket, cc: bool, le: real, cd: real)

datatype Out = Out(
  cure_required: bool,
  cure_amount: real,
  zero_tolerance_violations: int,
  ten_pct_bucket_le_sum: real,
  ten_pct_bucket_increase: real,
  ten_pct_threshold: real,
  ten_pct_excess: real,
  ten_pct_violation: bool,
  total_violations: int,
  fee_violations: seq<bool>
)

function {:opaque} Round2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

function {:opaque} Inc(f: Fee): real { Round2(f.cd - f.le) }
function {:opaque} Active(f: Fee): bool { !f.cc }
function {:opaque} NonNeg(v: real): real { if v < 0.0 then 0.0 else v }

function {:opaque} ZeroViol(s: seq<Fee>): int
  decreases |s|
{
  if |s| == 0 then 0
  else (if Active(s[0]) && s[0].bucket == Zero && Inc(s[0]) > 0.005 then 1 else 0) + ZeroViol(s[1..])
}

function {:opaque} ZeroCure(s: seq<Fee>): real
  decreases |s|
{
  if |s| == 0 then 0.0
  else (if Active(s[0]) && s[0].bucket == Zero && Inc(s[0]) > 0.005 then NonNeg(Inc(s[0])) else 0.0) + ZeroCure(s[1..])
}

function {:opaque} LeSum(s: seq<Fee>): real
  decreases |s|
{
  if |s| == 0 then 0.0
  else (if Active(s[0]) && s[0].bucket == Ten then s[0].le else 0.0) + LeSum(s[1..])
}

function {:opaque} CdSum(s: seq<Fee>): real
  decreases |s|
{
  if |s| == 0 then 0.0
  else (if Active(s[0]) && s[0].bucket == Ten then s[0].cd else 0.0) + CdSum(s[1..])
}

function {:opaque} PosInc(s: seq<Fee>): real
  decreases |s|
{
  if |s| == 0 then 0.0
  else (if Active(s[0]) && s[0].bucket == Ten && Inc(s[0]) > 0.0 then Inc(s[0]) else 0.0) + PosInc(s[1..])
}

function {:opaque} TenExcess(s: seq<Fee>): real
{
  Round2(NonNeg(Round2(CdSum(s) - LeSum(s)) - Round2(LeSum(s) * 0.10)))
}

function {:opaque} TenViol(s: seq<Fee>): bool
{
  TenExcess(s) > 0.005
}

function {:opaque} FinalFlags(s: seq<Fee>, tv: bool): seq<bool>
  decreases |s|
{
  if |s| == 0 then []
  else [(if Active(s[0]) && s[0].bucket == Zero && Inc(s[0]) > 0.005 then true
         else if tv && s[0].bucket == Ten then true
         else false)] + FinalFlags(s[1..], tv)
}

lemma ZeroViolNonneg(s: seq<Fee>)
  ensures 0 <= ZeroViol(s)
  decreases |s|
{
  reveal ZeroViol();
  if |s| != 0 { ZeroViolNonneg(s[1..]); }
}

lemma ZeroCureNonneg(s: seq<Fee>)
  ensures 0.0 <= ZeroCure(s)
  decreases |s|
{
  reveal ZeroCure();
  if |s| != 0 {
    ZeroCureNonneg(s[1..]);
    reveal NonNeg();
    if Active(s[0]) && s[0].bucket == Zero && Inc(s[0]) > 0.005 {
      assert 0.0 <= NonNeg(Inc(s[0]));
    }
  }
}

lemma ZeroViolLe(s: seq<Fee>)
  ensures ZeroViol(s) <= |s|
  decreases |s|
{
  reveal ZeroViol();
  if |s| != 0 { ZeroViolLe(s[1..]); }
}

lemma PosIncNonneg(s: seq<Fee>)
  ensures 0.0 <= PosInc(s)
  decreases |s|
{
  reveal PosInc();
  if |s| != 0 { PosIncNonneg(s[1..]); }
}

lemma Round2Nonneg(v: real)
  requires 0.0 <= v
  ensures 0.0 <= Round2(v)
{
  reveal Round2();
  var n: int := (v * 100.0 + 0.5).Floor;
  assert Round2(v) == (n as real) / 100.0;
  assert (n as real) <= v * 100.0 + 0.5;
  assert 0.0 <= v * 100.0 + 0.5;
  assert 0 <= n;
}

lemma Round2PosGrid(v: real)
  ensures Round2(v) > 0.0 ==> Round2(v) >= 0.01
{
  reveal Round2();
  var n: int := (v * 100.0 + 0.5).Floor;
  assert Round2(v) == (n as real) / 100.0;
  if Round2(v) > 0.0 {
    assert 0 < n;
  }
}

lemma Round2NegGrid(v: real)
  ensures Round2(v) < 0.0 ==> Round2(v) <= -0.01
{
  reveal Round2();
  var n: int := (v * 100.0 + 0.5).Floor;
  assert Round2(v) == (n as real) / 100.0;
  if Round2(v) < 0.0 {
    assert n < 0;
  }
}

lemma Round2ZeroGrid(v: real)
  ensures (Round2(v) > 0.005) == (Round2(v) > 0.0)
{
  reveal Round2();
  var n: int := (v * 100.0 + 0.5).Floor;
  assert Round2(v) == (n as real) / 100.0;
}

lemma Round2Bounds(v: real)
  ensures Round2(v) <= v + 0.005
  ensures Round2(v) > v - 0.005
{
  reveal Round2();
  var n: int := (v * 100.0 + 0.5).Floor;
  assert Round2(v) == (n as real) / 100.0;
  assert (n as real) <= v * 100.0 + 0.5;
  assert v * 100.0 + 0.5 < (n as real) + 1.0;
}

lemma TenExcessShape(s: seq<Fee>)
  ensures TenExcess(s) == Round2(NonNeg(Round2(CdSum(s) - LeSum(s)) - Round2(LeSum(s) * 0.10)))
{
  reveal TenExcess(); reveal NonNeg(); reveal Round2();
}

lemma FinalFlagsLen(s: seq<Fee>, tv: bool)
  ensures |FinalFlags(s, tv)| == |s|
  decreases |s|
{
  reveal FinalFlags();
  if |s| != 0 { FinalFlagsLen(s[1..], tv); }
}

lemma FinalFlagsPoint(s: seq<Fee>, tv: bool)
  ensures forall i {:trigger FinalFlags(s, tv)[i]} :: 0 <= i < |s| && i < |FinalFlags(s, tv)| ==> FinalFlags(s, tv)[i] == ((Active(s[i]) && s[i].bucket == Zero && Inc(s[i]) > 0.005) || (tv && s[i].bucket == Ten))
  decreases |s|
{
  reveal FinalFlags();
  if |s| != 0 {
    FinalFlagsPoint(s[1..], tv);
    assert FinalFlags(s, tv)[0] == ((Active(s[0]) && s[0].bucket == Zero && Inc(s[0]) > 0.005) || (tv && s[0].bucket == Ten));
  }
}

method TwinCompute(s: seq<Fee>) returns (o: Out)
  ensures o.cure_required == (ZeroViol(s) + (if TenViol(s) then 1 else 0) > 0)
  ensures o.cure_amount == Round2(ZeroCure(s) + TenExcess(s))
  ensures o.zero_tolerance_violations == ZeroViol(s)
  ensures o.ten_pct_bucket_le_sum == Round2(LeSum(s))
  ensures o.ten_pct_bucket_increase == Round2(PosInc(s))
  ensures o.ten_pct_threshold == Round2(LeSum(s) * 0.10)
  ensures o.ten_pct_excess == TenExcess(s)
  ensures o.ten_pct_violation == TenViol(s)
  ensures o.total_violations == ZeroViol(s) + (if TenViol(s) then 1 else 0)
  ensures o.fee_violations == FinalFlags(s, TenViol(s))
  ensures o.cure_required == (o.total_violations > 0)
  ensures o.total_violations == o.zero_tolerance_violations + (if o.ten_pct_violation then 1 else 0)
  ensures o.ten_pct_violation <==> o.ten_pct_excess > 0.005
  ensures !o.ten_pct_violation ==> o.ten_pct_excess <= 0.005
  ensures o.ten_pct_violation ==> o.cure_required
  ensures o.zero_tolerance_violations > 0 ==> o.cure_required
  ensures o.total_violations == 0 ==> !o.cure_required
  ensures 0 <= o.zero_tolerance_violations
  ensures 0 <= o.total_violations
  ensures o.zero_tolerance_violations <= |s|
  ensures o.total_violations <= |s| + 1
  ensures 0.0 <= o.cure_amount
  ensures 0.0 <= o.ten_pct_excess
  ensures 0.0 <= o.ten_pct_bucket_increase
  ensures |o.fee_violations| == |s|
  ensures forall i {:trigger o.fee_violations[i]} :: 0 <= i < |s| && i < |o.fee_violations| ==> (o.fee_violations[i] <==> ((Active(s[i]) && s[i].bucket == Zero && Inc(s[i]) > 0.005) || (o.ten_pct_violation && s[i].bucket == Ten)))
  ensures |s| == 0 ==> !o.cure_required && o.total_violations == 0 && o.cure_amount == 0.0 && o.ten_pct_excess == 0.0 && o.fee_violations == []
  ensures o.cure_amount > 0.0 ==> o.cure_amount >= 0.01
  ensures o.ten_pct_bucket_le_sum > 0.0 ==> o.ten_pct_bucket_le_sum >= 0.01
  ensures o.ten_pct_bucket_le_sum < 0.0 ==> o.ten_pct_bucket_le_sum <= -0.01
  ensures o.ten_pct_bucket_increase > 0.0 ==> o.ten_pct_bucket_increase >= 0.01
  ensures o.ten_pct_threshold > 0.0 ==> o.ten_pct_threshold >= 0.01
  ensures o.ten_pct_threshold < 0.0 ==> o.ten_pct_threshold <= -0.01
  ensures o.ten_pct_excess > 0.0 ==> o.ten_pct_excess >= 0.01
  ensures o.ten_pct_bucket_le_sum == 0.0 ==> o.ten_pct_threshold == 0.0
  ensures o.ten_pct_threshold < o.ten_pct_bucket_le_sum * 0.10 + 0.0056
  ensures o.ten_pct_threshold > o.ten_pct_bucket_le_sum * 0.10 - 0.0056
{
  var zv := ZeroViol(s);
  var tv := TenViol(s);
  var zc := ZeroCure(s);
  var lsum := LeSum(s);
  var pinc := PosInc(s);
  var ex := TenExcess(s);
  var flags := FinalFlags(s, tv);
  reveal Round2(); reveal NonNeg(); reveal Inc(); reveal Active();
  reveal ZeroViol(); reveal ZeroCure(); reveal LeSum(); reveal CdSum();
  reveal PosInc(); reveal TenExcess(); reveal TenViol(); reveal FinalFlags();
  ZeroViolNonneg(s);
  ZeroViolLe(s);
  ZeroCureNonneg(s);
  PosIncNonneg(s);
  Round2Nonneg(NonNeg(Round2(CdSum(s) - lsum) - Round2(lsum * 0.10)));
  Round2Nonneg(pinc);
  Round2Nonneg(zc + ex);
  TenExcessShape(s);
  Round2PosGrid(zc + ex);
  Round2NegGrid(zc + ex);
  Round2PosGrid(lsum);
  Round2NegGrid(lsum);
  Round2PosGrid(pinc);
  Round2NegGrid(pinc);
  Round2PosGrid(lsum * 0.10);
  Round2NegGrid(lsum * 0.10);
  Round2PosGrid(NonNeg(Round2(CdSum(s) - lsum) - Round2(lsum * 0.10)));
  Round2NegGrid(NonNeg(Round2(CdSum(s) - lsum) - Round2(lsum * 0.10)));
  Round2ZeroGrid(zc + ex);
  Round2ZeroGrid(lsum);
  Round2ZeroGrid(pinc);
  Round2ZeroGrid(lsum * 0.10);
  Round2ZeroGrid(NonNeg(Round2(CdSum(s) - lsum) - Round2(lsum * 0.10)));
  Round2Bounds(LeSum(s));
  Round2Bounds(LeSum(s) * 0.10);
  FinalFlagsLen(s, tv);
  FinalFlagsPoint(s, tv);
  o := Out(zv + (if tv then 1 else 0) > 0,
           Round2(zc + ex), zv, Round2(lsum), Round2(pinc), Round2(lsum * 0.10),
           ex, tv, zv + (if tv then 1 else 0), flags);
}

method TwinComputeFull(s: seq<Fee>) returns (o: Out)
{
  o := TwinCompute(s);
}

method AssertSpec(s: seq<Fee>)
{
  var o := TwinCompute(s);
  assert o.cure_required == (ZeroViol(s) + (if TenViol(s) then 1 else 0) > 0);
  assert o.cure_amount == Round2(ZeroCure(s) + TenExcess(s));
  assert o.zero_tolerance_violations == ZeroViol(s);
  assert o.ten_pct_bucket_le_sum == Round2(LeSum(s));
  assert o.ten_pct_bucket_increase == Round2(PosInc(s));
  assert o.ten_pct_threshold == Round2(LeSum(s) * 0.10);
  assert o.ten_pct_excess == TenExcess(s);
  assert o.ten_pct_violation == TenViol(s);
  assert o.total_violations == ZeroViol(s) + (if TenViol(s) then 1 else 0);
  assert o.fee_violations == FinalFlags(s, TenViol(s));
  assert o.cure_required == (o.total_violations > 0);
  assert o.total_violations == o.zero_tolerance_violations + (if o.ten_pct_violation then 1 else 0);
  assert o.ten_pct_violation <==> o.ten_pct_excess > 0.005;
  assert !o.ten_pct_violation ==> o.ten_pct_excess <= 0.005;
  assert o.ten_pct_violation ==> o.cure_required;
  assert o.zero_tolerance_violations > 0 ==> o.cure_required;
  assert o.total_violations == 0 ==> !o.cure_required;
  assert 0 <= o.zero_tolerance_violations;
  assert 0 <= o.total_violations;
  assert o.zero_tolerance_violations <= |s|;
  assert o.total_violations <= |s| + 1;
  assert 0.0 <= o.cure_amount;
  assert 0.0 <= o.ten_pct_excess;
  assert 0.0 <= o.ten_pct_bucket_increase;
  assert |o.fee_violations| == |s|;
  assert forall i {:trigger o.fee_violations[i]} :: 0 <= i < |s| && i < |o.fee_violations| ==> (o.fee_violations[i] <==> ((Active(s[i]) && s[i].bucket == Zero && Inc(s[i]) > 0.005) || (o.ten_pct_violation && s[i].bucket == Ten)));
  assert |s| == 0 ==> !o.cure_required && o.total_violations == 0 && o.cure_amount == 0.0 && o.ten_pct_excess == 0.0 && o.fee_violations == [];
  assert o.cure_amount > 0.0 ==> o.cure_amount >= 0.01;
  assert o.ten_pct_bucket_le_sum > 0.0 ==> o.ten_pct_bucket_le_sum >= 0.01;
  assert o.ten_pct_bucket_le_sum < 0.0 ==> o.ten_pct_bucket_le_sum <= -0.01;
  assert o.ten_pct_bucket_increase > 0.0 ==> o.ten_pct_bucket_increase >= 0.01;
  assert o.ten_pct_threshold > 0.0 ==> o.ten_pct_threshold >= 0.01;
  assert o.ten_pct_threshold < 0.0 ==> o.ten_pct_threshold <= -0.01;
  assert o.ten_pct_excess > 0.0 ==> o.ten_pct_excess >= 0.01;
  assert o.ten_pct_bucket_le_sum == 0.0 ==> o.ten_pct_threshold == 0.0;
  assert o.ten_pct_threshold < o.ten_pct_bucket_le_sum * 0.10 + 0.0056;
  assert o.ten_pct_threshold > o.ten_pct_bucket_le_sum * 0.10 - 0.0056;
}

method TwinPostconditionConsumer(s: seq<Fee>)
{
  var o := TwinCompute(s);
  assert o.cure_required == (ZeroViol(s) + (if TenViol(s) then 1 else 0) > 0);
  assert o.cure_amount == Round2(ZeroCure(s) + TenExcess(s));
  assert o.zero_tolerance_violations == ZeroViol(s);
  assert o.ten_pct_bucket_le_sum == Round2(LeSum(s));
  assert o.ten_pct_bucket_increase == Round2(PosInc(s));
  assert o.ten_pct_threshold == Round2(LeSum(s) * 0.10);
  assert o.ten_pct_excess == TenExcess(s);
  assert o.ten_pct_violation == TenViol(s);
  assert o.total_violations == ZeroViol(s) + (if TenViol(s) then 1 else 0);
  assert o.fee_violations == FinalFlags(s, TenViol(s));
}

method ConcreteConsumer()
{
  reveal Round2(); reveal NonNeg(); reveal Inc(); reveal Active();
  reveal ZeroViol(); reveal ZeroCure(); reveal LeSum(); reveal CdSum();
  reveal PosInc(); reveal TenExcess(); reveal TenViol(); reveal FinalFlags();
  var s := [Fee(Zero, false, 100.0, 150.0), Fee(Ten, false, 200.0, 250.0), Fee(Ten, true, 10.0, 20.0)];
  var o := TwinCompute(s);
  assert o.zero_tolerance_violations == 1;
  assert o.ten_pct_bucket_le_sum == 200.0;
  assert o.ten_pct_threshold == 20.0;
  assert o.ten_pct_excess == 30.0;
  assert o.ten_pct_violation;
  assert o.total_violations == 2;
  assert o.cure_amount == 80.0;
  assert o.fee_violations == [true, true, true];
}

lemma WitnessZeroToleranceCure()
  ensures ZeroViol([Fee(Zero, false, 100.0, 150.0)]) == 1
  ensures ZeroCure([Fee(Zero, false, 100.0, 150.0)]) == 50.0
  ensures TenViol([Fee(Zero, false, 100.0, 150.0)]) == false
  ensures TenExcess([Fee(Zero, false, 100.0, 150.0)]) == 0.0
  ensures FinalFlags([Fee(Zero, false, 100.0, 150.0)], false) == [true]
{
  reveal ZeroViol(); reveal ZeroCure(); reveal TenViol(); reveal TenExcess();
  reveal FinalFlags(); reveal Round2(); reveal NonNeg(); reveal Inc();
  reveal Active(); reveal LeSum(); reveal CdSum();
}

lemma WitnessTenPctAggregateBelow()
  ensures LeSum([Fee(Ten, false, 200.0, 100.0), Fee(Ten, false, 50.0, 100.0)]) == 250.0
  ensures PosInc([Fee(Ten, false, 200.0, 100.0), Fee(Ten, false, 50.0, 100.0)]) == 50.0
  ensures TenExcess([Fee(Ten, false, 200.0, 100.0), Fee(Ten, false, 50.0, 100.0)]) == 0.0
  ensures TenViol([Fee(Ten, false, 200.0, 100.0), Fee(Ten, false, 50.0, 100.0)]) == false
{
  reveal LeSum(); reveal PosInc(); reveal TenExcess(); reveal TenViol();
  reveal Round2(); reveal NonNeg(); reveal Inc(); reveal Active(); reveal CdSum();
}

lemma WitnessTenPctAggregateExcess()
  ensures TenExcess([Fee(Ten, false, 1000.0, 800.0), Fee(Ten, false, 1000.0, 1500.0)]) == 100.0
  ensures TenViol([Fee(Ten, false, 1000.0, 800.0), Fee(Ten, false, 1000.0, 1500.0)]) == true
  ensures PosInc([Fee(Ten, false, 1000.0, 800.0), Fee(Ten, false, 1000.0, 1500.0)]) == 500.0
  ensures FinalFlags([Fee(Ten, false, 1000.0, 800.0), Fee(Ten, false, 1000.0, 1500.0)], true) == [true, true]
{
  reveal TenExcess(); reveal TenViol(); reveal PosInc(); reveal FinalFlags();
  reveal Round2(); reveal NonNeg(); reveal Inc(); reveal Active(); reveal LeSum(); reveal CdSum();
}

lemma WitnessChangedCircumstanceTenFlagged()
  ensures TenViol([Fee(Ten, true, 100.0, 200.0), Fee(Ten, false, 100.0, 200.0)]) == true
  ensures FinalFlags([Fee(Ten, true, 100.0, 200.0), Fee(Ten, false, 100.0, 200.0)], true) == [true, true]
  ensures PosInc([Fee(Ten, true, 100.0, 200.0), Fee(Ten, false, 100.0, 200.0)]) == 100.0
{
  reveal TenViol(); reveal TenExcess(); reveal FinalFlags(); reveal PosInc();
  reveal Round2(); reveal NonNeg(); reveal Inc(); reveal Active(); reveal LeSum(); reveal CdSum();
}

// Original farm-model TwinCompute contract clause labels, kept out of the ensures block:
// R9
// R2
// R3
// R4
// R5
// R6
// R7
// R8
// R9b
// R10
