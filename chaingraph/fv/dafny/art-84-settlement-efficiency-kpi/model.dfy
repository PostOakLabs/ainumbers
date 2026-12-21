// Target: art-84-settlement-efficiency-kpi
// Recursive seq accumulators replace the JS for...of loop. Exact rationals only.

datatype Inst = Inst(settled: bool, fail_days: real, penalty_amount: real,
                     on_time_allocation: bool, ssi_golden: bool, buyin_triggered: bool)
datatype Dist = Dist(d1: int, d25: int, d610: int, d10p: int)
datatype Grade = GA | GB | GC | GD | GF
datatype Flag = RateCritical | BelowBenchmark | OnTimeLow | SsiLow | BuyinTriggered
datatype Out = Out(
  period_label: seq<char>, total_instructions: int,
  settlement_rate: real, fail_rate: real, settlement_grade: Grade,
  on_time_allocation_rate: real, ssi_golden_coverage_pct: real,
  total_penalty_cost: real, buyin_triggered_count: int,
  fail_duration_distribution: Dist, vs_benchmark_bps: real, flags: seq<Flag>)

function SettledCount(s: seq<Inst>, i: int): int
  decreases |s| - i
{
  if i < 0 || i >= |s| then 0 else (if s[i].settled then 1 else 0) + SettledCount(s, i + 1)
}

function OnTimeCount(s: seq<Inst>, i: int): int
  decreases |s| - i
{
  if i < 0 || i >= |s| then 0 else (if s[i].on_time_allocation then 1 else 0) + OnTimeCount(s, i + 1)
}

function GoldenCount(s: seq<Inst>, i: int): int
  decreases |s| - i
{
  if i < 0 || i >= |s| then 0 else (if s[i].ssi_golden then 1 else 0) + GoldenCount(s, i + 1)
}

function BuyinCount(s: seq<Inst>, i: int): int
  decreases |s| - i
{
  if i < 0 || i >= |s| then 0 else (if s[i].buyin_triggered then 1 else 0) + BuyinCount(s, i + 1)
}

function PenaltySum(s: seq<Inst>, i: int): real
  decreases |s| - i
{
  if i < 0 || i >= |s| then 0.0 else s[i].penalty_amount + PenaltySum(s, i + 1)
}

function DistOf(s: seq<Inst>, i: int): Dist
  decreases |s| - i
{
  if i < 0 || i >= |s| then Dist(0, 0, 0, 0)
  else
    var d := DistOf(s, i + 1);
    var fd := s[i].fail_days;
    if fd == 1.0 then Dist(d.d1 + 1, d.d25, d.d610, d.d10p)
    else if fd <= 5.0 then Dist(d.d1, d.d25 + 1, d.d610, d.d10p)
    else if fd <= 10.0 then Dist(d.d1, d.d25, d.d610 + 1, d.d10p)
    else Dist(d.d1, d.d25, d.d610, d.d10p + 1)
}

function GradeOf(sr: real): Grade
{
  if sr >= 99.0 then GA else if sr >= 97.5 then GB
  else if sr >= 95.0 then GC else if sr >= 90.0 then GD else GF
}

function FlagsOf(sr: real, otr: real, ssi: real, buy: int): seq<Flag>
{
  (if sr < 95.0 then [RateCritical] else if sr < 97.5 then [BelowBenchmark] else []) +
  (if otr < 90.0 then [OnTimeLow] else []) +
  (if ssi < 80.0 then [SsiLow] else []) +
  (if buy > 0 then [BuyinTriggered] else [])
}

lemma SettledCountBounds(s: seq<Inst>, i: int)
  requires 0 <= i && i <= |s|
  ensures 0 <= SettledCount(s, i) && SettledCount(s, i) <= |s| - i
  decreases |s| - i
{
  if i < |s| {
    SettledCountBounds(s, i + 1);
    if s[i].settled {
      assert SettledCount(s, i) == 1 + SettledCount(s, i + 1);
    } else {
      assert SettledCount(s, i) == SettledCount(s, i + 1);
    }
  }
}

lemma DistBucketSum(s: seq<Inst>, i: int)
  requires 0 <= i && i <= |s|
  ensures DistOf(s, i).d1 + DistOf(s, i).d25 + DistOf(s, i).d610 + DistOf(s, i).d10p == |s| - i
  decreases |s| - i
{
  if i < |s| {
    DistBucketSum(s, i + 1);
    if s[i].fail_days == 1.0 {
      assert DistOf(s, i) == Dist(DistOf(s, i + 1).d1 + 1, DistOf(s, i + 1).d25, DistOf(s, i + 1).d610, DistOf(s, i + 1).d10p);
    } else if s[i].fail_days <= 5.0 {
      assert DistOf(s, i) == Dist(DistOf(s, i + 1).d1, DistOf(s, i + 1).d25 + 1, DistOf(s, i + 1).d610, DistOf(s, i + 1).d10p);
    } else if s[i].fail_days <= 10.0 {
      assert DistOf(s, i) == Dist(DistOf(s, i + 1).d1, DistOf(s, i + 1).d25, DistOf(s, i + 1).d610 + 1, DistOf(s, i + 1).d10p);
    } else {
      assert DistOf(s, i) == Dist(DistOf(s, i + 1).d1, DistOf(s, i + 1).d25, DistOf(s, i + 1).d610, DistOf(s, i + 1).d10p + 1);
    }
  }
}

lemma FlagsLengthBoundWhenRateHigh(sr: real, otr: real, ssi: real, buy: int)
  requires sr >= 97.5
  ensures |FlagsOf(sr, otr, ssi, buy)| <= 3
{
  assert (if sr < 95.0 then [RateCritical] else if sr < 97.5 then [BelowBenchmark] else []) == [];
  if otr < 90.0 {
  } else {
  }
  if ssi < 80.0 {
  } else {
  }
  if buy > 0 {
  } else {
  }
}

lemma GradeOfAExact(sr: real)
  requires 0.0 <= sr && sr <= 100.0
  ensures (GradeOf(sr) == GA) <==> (sr >= 99.0)
{
  if sr >= 99.0 {
  } else if sr >= 97.5 {
  } else if sr >= 95.0 {
  } else if sr >= 90.0 {
  } else {
  }
}

method TwinCompute(instructions: seq<Inst>, period_label: seq<char>) returns (o: Out)
  ensures o.period_label == period_label // R1a
  ensures (|instructions| == 0) ==> (o.total_instructions == 0 && o.settlement_rate == 100.0 && o.fail_rate == 0.0 && o.settlement_grade == GA && o.on_time_allocation_rate == 100.0 && o.ssi_golden_coverage_pct == 100.0 && o.total_penalty_cost == 0.0 && o.buyin_triggered_count == 0 && o.fail_duration_distribution == Dist(0, 0, 0, 0) && o.vs_benchmark_bps == 0.0 && o.flags == []) // R1
  ensures (|instructions| > 0) ==> (o.total_instructions == |instructions|) // R2a
  ensures (|instructions| > 0) ==> (o.settlement_rate == ((((SettledCount(instructions, 0) as real) / (|instructions| as real) * 100.0) * 100.0 + 0.5).Floor as real) / 100.0) // R4
  ensures (|instructions| > 0) ==> (o.fail_rate == ((((100.0 - o.settlement_rate) * 100.0 + 0.5).Floor as real) / 100.0)) // R4
  ensures (|instructions| > 0) ==> (o.on_time_allocation_rate == ((((OnTimeCount(instructions, 0) as real) / (|instructions| as real) * 100.0) * 10.0 + 0.5).Floor as real) / 10.0) // R5
  ensures (|instructions| > 0) ==> (o.ssi_golden_coverage_pct == ((((GoldenCount(instructions, 0) as real) / (|instructions| as real) * 100.0) * 10.0 + 0.5).Floor as real) / 10.0) // R5
  ensures (|instructions| > 0) ==> (o.settlement_grade == GradeOf(o.settlement_rate)) // R5
  ensures (|instructions| > 0) ==> (o.vs_benchmark_bps == ((((((((o.settlement_rate - 97.5) * 100.0 + 0.5).Floor as real) / 100.0) * 100.0) * 10.0 + 0.5).Floor as real) / 10.0)) // R6
  ensures (|instructions| > 0) ==> (o.total_penalty_cost == (((PenaltySum(instructions, 0) * 100.0 + 0.5).Floor as real) / 100.0)) // R7
  ensures (|instructions| > 0) ==> (o.buyin_triggered_count == BuyinCount(instructions, 0)) // R7
  ensures (|instructions| > 0) ==> (o.fail_duration_distribution == DistOf(instructions, 0)) // R3
  ensures (|instructions| > 0) ==> (o.flags == FlagsOf(o.settlement_rate, o.on_time_allocation_rate, o.ssi_golden_coverage_pct, o.buyin_triggered_count)) // R8
{
  var n := |instructions|;
  if n == 0 {
    o := Out(period_label, 0, 100.0, 0.0, GA, 100.0, 100.0, 0.0, 0, Dist(0, 0, 0, 0), 0.0, []);
  } else {
    var sc := SettledCount(instructions, 0);
    var pen := PenaltySum(instructions, 0);
    var ot := OnTimeCount(instructions, 0);
    var gg := GoldenCount(instructions, 0);
    var buy := BuyinCount(instructions, 0);
    var dist := DistOf(instructions, 0);
    var sr := (((((sc as real) / (n as real) * 100.0) * 100.0 + 0.5).Floor as real) / 100.0);
    var fr := ((((100.0 - sr) * 100.0 + 0.5).Floor as real) / 100.0);
    var otr := (((((ot as real) / (n as real) * 100.0) * 10.0 + 0.5).Floor as real) / 10.0);
    var ssi := (((((gg as real) / (n as real) * 100.0) * 10.0 + 0.5).Floor as real) / 10.0);
    var grade := GradeOf(sr);
    var vs := ((((sr - 97.5) * 100.0 + 0.5).Floor as real) / 100.0);
    var bps := ((((vs * 100.0) * 10.0 + 0.5).Floor as real) / 10.0);
    var pc := (((pen * 100.0 + 0.5).Floor as real) / 100.0);
    var flags := FlagsOf(sr, otr, ssi, buy);
    o := Out(period_label, n, sr, fr, grade, otr, ssi, pc, buy, dist, bps, flags);
  }
}

// Consumer: exact mirrors of every TwinCompute postcondition.
method TwinPostconditionConsumer(instructions: seq<Inst>, period_label: seq<char>)
{
  var o := TwinCompute(instructions, period_label);
  assert o.period_label == period_label; // R1a
  assert (|instructions| == 0) ==> (o.total_instructions == 0 && o.settlement_rate == 100.0 && o.fail_rate == 0.0 && o.settlement_grade == GA && o.on_time_allocation_rate == 100.0 && o.ssi_golden_coverage_pct == 100.0 && o.total_penalty_cost == 0.0 && o.buyin_triggered_count == 0 && o.fail_duration_distribution == Dist(0, 0, 0, 0) && o.vs_benchmark_bps == 0.0 && o.flags == []); // R1
  assert (|instructions| > 0) ==> (o.total_instructions == |instructions|); // R2a
  assert (|instructions| > 0) ==> (o.settlement_rate == ((((SettledCount(instructions, 0) as real) / (|instructions| as real) * 100.0) * 100.0 + 0.5).Floor as real) / 100.0); // R4
  assert (|instructions| > 0) ==> (o.fail_rate == ((((100.0 - o.settlement_rate) * 100.0 + 0.5).Floor as real) / 100.0)); // R4
  assert (|instructions| > 0) ==> (o.on_time_allocation_rate == ((((OnTimeCount(instructions, 0) as real) / (|instructions| as real) * 100.0) * 10.0 + 0.5).Floor as real) / 10.0); // R5
  assert (|instructions| > 0) ==> (o.ssi_golden_coverage_pct == ((((GoldenCount(instructions, 0) as real) / (|instructions| as real) * 100.0) * 10.0 + 0.5).Floor as real) / 10.0); // R5
  assert (|instructions| > 0) ==> (o.settlement_grade == GradeOf(o.settlement_rate)); // R5
  assert (|instructions| > 0) ==> (o.vs_benchmark_bps == ((((((((o.settlement_rate - 97.5) * 100.0 + 0.5).Floor as real) / 100.0) * 100.0) * 10.0 + 0.5).Floor as real) / 10.0)); // R6
  assert (|instructions| > 0) ==> (o.total_penalty_cost == (((PenaltySum(instructions, 0) * 100.0 + 0.5).Floor as real) / 100.0)); // R7
  assert (|instructions| > 0) ==> (o.buyin_triggered_count == BuyinCount(instructions, 0)); // R7
  assert (|instructions| > 0) ==> (o.fail_duration_distribution == DistOf(instructions, 0)); // R3
  assert (|instructions| > 0) ==> (o.flags == FlagsOf(o.settlement_rate, o.on_time_allocation_rate, o.ssi_golden_coverage_pct, o.buyin_triggered_count)); // R8
}
