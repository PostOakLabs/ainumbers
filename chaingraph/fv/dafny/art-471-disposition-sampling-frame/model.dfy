// Target: art-471-disposition-sampling-frame
//
// Exact-rational model of compute(pp). Money is not present; rates/confidence are
// `real`, counters/indices are `int`, strings are `seq<char>`. NO float types.
// The Math.log-based sample size cannot be expressed over Dafny reals, so it is
// a declared integer parameter (see spec-reconciled R2). All remaining kernel
// arithmetic (hash fold, interval, offset, systematic selection, round-robin
// workload fanout) is modeled over exact ints/reals.

datatype OptReal = ONone | OSome(v: real)
datatype Work = Work(reviewer_id: seq<char>, disposition_indices: seq<int>)
datatype Out = Out(
  disposition_population_size: int,
  disposition_population_hash: seq<char>,
  plan_method: seq<char>,
  confidence_level: real,
  tolerable_deviation_rate: real,
  expected_deviation_rate: real,
  expansion_factor: OptReal,
  sample_size: int,
  interval: int,
  start_offset: int,
  selected_indices: seq<int>,
  reviewer_roster: seq<seq<char>>,
  reviewer_workload: seq<Work>
)

function minInt(a: int, b: int): int
{
  if a <= b then a else b
}

function ContainsIntFrom(xs: seq<int>, x: int, i: int): bool
  requires 0 <= i <= |xs|
  decreases |xs| - i
{
  if i >= |xs| then false else xs[i] == x || ContainsIntFrom(xs, x, i + 1)
}

function ContainsInt(xs: seq<int>, x: int): bool
{
  ContainsIntFrom(xs, x, 0)
}

function FoldOffsetAcc(h: seq<char>, i: int, acc: int): int
  requires 0 <= i <= |h|
  decreases |h| - i
{
  if i >= |h| then acc else FoldOffsetAcc(h, i + 1, (acc * 31 + h[i] as int) % 4294967296)
}

function FoldOffset(h: seq<char>, interval: int): int
{
  if interval > 0 then FoldOffsetAcc(h, 0, 0) % interval else 0
}

function Expansion(tdr: real, edr: real): real
{
  if edr <= 0.0 then 1.0
  else if tdr <= 0.0 then 0.0
  else if 1.0 - edr / tdr == 0.0 then 0.0
  else 1.0 / (1.0 - edr / tdr)
}

function CountPick(n: int, R: int, j: int): int
  requires R > 0
{
  if n <= j then 0 else (n - 1 - j) / R + 1
}

function PickEvery(sel: seq<int>, R: int, j: int): seq<int>
  requires R > 0
  requires 0 <= j < R
{
  seq(CountPick(|sel|, R, j), t => if 0 <= t * R + j < |sel| then sel[t * R + j] else 0)
}

function WorkloadFrom(sel: seq<int>, roster: seq<seq<char>>, j: int): seq<Work>
  requires |roster| > 0
  requires 0 <= j <= |roster|
  decreases |roster| - j
{
  if j >= |roster| then [] else [Work(roster[j], PickEvery(sel, |roster|, j))] + WorkloadFrom(sel, roster, j + 1)
}

lemma ModBounds(a: int, m: int)
  requires 0 < m
  ensures 0 <= a % m < m
{
}

lemma MulLeMonoLeftInt(c: int, a: int, b: int)
  requires c >= 0
  requires a <= b
  ensures c * a <= c * b
{
  assert c * b - c * a == c * (b - a);
  assert c * (b - a) >= 0;
}

lemma MulNonnegInt(a: int, b: int)
  requires a >= 0
  requires b >= 0
  ensures a * b >= 0
{
  assert a * b == b * a;
  MulLeMonoLeftInt(b, 0, a);
}

lemma DivAtLeastOne(a: int, b: int)
  requires 1 <= b
  requires b <= a
  ensures 1 <= a / b
{
  assert a == (a / b) * b + a % b;
  assert 0 <= a % b < b;
}

lemma DivMulLeInt(a: int, R: int)
  requires a >= 0
  requires R > 0
  ensures (a / R) * R <= a
{
  assert a == (a / R) * R + a % R;
  assert 0 <= a % R < R;
}

lemma ContainsIntSelf(xs: seq<int>, i: int)
  requires 0 <= i < |xs|
  ensures ContainsInt(xs, xs[i])
{
  ContainsIntFromEquiv(xs, xs[i], 0);
}

lemma FoldAccRange(h: seq<char>, i: int, acc: int)
  requires 0 <= acc < 4294967296
  requires 0 <= i <= |h|
  decreases |h| - i
  ensures 0 <= FoldOffsetAcc(h, i, acc) < 4294967296
{
  if i < |h| {
    ModBounds(acc * 31 + h[i] as int, 4294967296);
    assert 0 <= (acc * 31 + h[i] as int) % 4294967296 < 4294967296;
    FoldAccRange(h, i + 1, (acc * 31 + h[i] as int) % 4294967296);
  }
}

lemma FoldOffsetRange(h: seq<char>, interval: int)
  requires interval > 0
  ensures 0 <= FoldOffset(h, interval) < interval
{
  FoldAccRange(h, 0, 0);
  ModBounds(FoldOffsetAcc(h, 0, 0), interval);
}

lemma ContainsIntFromEquiv(xs: seq<int>, x: int, i: int)
  requires 0 <= i <= |xs|
  decreases |xs| - i
  ensures ContainsIntFrom(xs, x, i) <==> (exists k :: i <= k < |xs| && xs[k] == x)
{
  if i < |xs| {
    if xs[i] == x {
      assert ContainsIntFrom(xs, x, i);
    } else {
      ContainsIntFromEquiv(xs, x, i + 1);
    }
  }
}

lemma NotContainsAll(xs: seq<int>, x: int)
  requires !ContainsInt(xs, x)
  ensures forall k :: 0 <= k < |xs| ==> xs[k] != x
{
  ContainsIntFromEquiv(xs, x, 0);
}

lemma AppendUnique(sel: seq<int>, x: int)
  requires forall a, b :: 0 <= a < b < |sel| ==> sel[a] != sel[b]
  requires !ContainsInt(sel, x)
  ensures forall a, b :: 0 <= a < b < |sel + [x]| ==> (sel + [x])[a] != (sel + [x])[b]
{
  NotContainsAll(sel, x);
}

lemma PickEveryBoundAll(sel: seq<int>, R: int, j: int)
  requires R > 0
  requires 0 <= j < R
  ensures forall k :: 0 <= k < CountPick(|sel|, R, j) ==> k * R + j < |sel|
{
  var n := |sel|;
  forall k | 0 <= k < CountPick(n, R, j)
    ensures k * R + j < |sel|
  {
    DivMulLeInt(n - 1 - j, R);
    MulLeMonoLeftInt(R, k, (n - 1 - j) / R);
    assert k <= (n - 1 - j) / R;
    assert k * R <= ((n - 1 - j) / R) * R;
    assert k * R + j <= n - 1;
  }
}

lemma PickEverySubset(sel: seq<int>, R: int, j: int)
  requires R > 0
  requires 0 <= j < R
  ensures forall k :: 0 <= k < |PickEvery(sel, R, j)| ==> ContainsInt(sel, PickEvery(sel, R, j)[k])
{
  PickEveryBoundAll(sel, R, j);
  forall k | 0 <= k < |PickEvery(sel, R, j)|
    ensures ContainsInt(sel, PickEvery(sel, R, j)[k])
  {
    assert |PickEvery(sel, R, j)| == CountPick(|sel|, R, j);
    assert k * R + j < |sel|;
    assert PickEvery(sel, R, j)[k] == sel[k * R + j];
    ContainsIntSelf(sel, k * R + j);
  }
}

lemma WorkloadShape(sel: seq<int>, roster: seq<seq<char>>, j: int)
  requires |roster| > 0
  requires 0 <= j <= |roster|
  ensures |WorkloadFrom(sel, roster, j)| == |roster| - j
  ensures forall t :: 0 <= t < |WorkloadFrom(sel, roster, j)| ==> WorkloadFrom(sel, roster, j)[t].reviewer_id == roster[j + t]
  decreases |roster| - j
{
  if j < |roster| {
    WorkloadShape(sel, roster, j + 1);
  }
}

lemma WorkloadSubset(sel: seq<int>, roster: seq<seq<char>>, j: int)
  requires |roster| > 0
  requires 0 <= j <= |roster|
  ensures forall t, k :: 0 <= t < |WorkloadFrom(sel, roster, j)| && 0 <= k < |WorkloadFrom(sel, roster, j)[t].disposition_indices| ==> ContainsInt(sel, WorkloadFrom(sel, roster, j)[t].disposition_indices[k])
  decreases |roster| - j
{
  if j < |roster| {
    PickEverySubset(sel, |roster|, j);
    WorkloadSubset(sel, roster, j + 1);
  }
}

method TwinCompute(
  confidence_level: real,
  population_size: int,
  tolerable_deviation_rate: real,
  expected_deviation_rate: real,
  population_hash: seq<char>,
  reviewer_roster: seq<seq<char>>,
  sample_size: int
) returns (o: Out)
  requires population_size >= 1
  requires 1 <= sample_size <= population_size
  requires tolerable_deviation_rate <= expected_deviation_rate ==> sample_size == population_size
  requires 0.0 <= tolerable_deviation_rate <= 100.0
  requires 0.0 <= expected_deviation_rate <= 100.0
  requires confidence_level == 90.0 || confidence_level == 95.0 || confidence_level == 99.0
  requires |reviewer_roster| >= 1
  requires forall j :: 0 <= j < |reviewer_roster| ==> |reviewer_roster[j]| > 0
  // SPEC S1
  ensures o.disposition_population_size == population_size && o.confidence_level == confidence_level && o.tolerable_deviation_rate == tolerable_deviation_rate && o.expected_deviation_rate == expected_deviation_rate
  // SPEC S2
  ensures o.plan_method == "full_census_fallback" ==> (o.tolerable_deviation_rate <= o.expected_deviation_rate && o.sample_size == o.disposition_population_size && o.expansion_factor == ONone)
  // SPEC S3
  ensures o.plan_method == "poisson_attribute_sampling" ==> (o.sample_size >= 1 && o.expansion_factor == OSome(Expansion(tolerable_deviation_rate, expected_deviation_rate)))
  // SPEC S5
  ensures o.interval >= 1 && o.interval == o.disposition_population_size / sample_size
  // SPEC S6
  ensures 0 <= o.start_offset && o.start_offset < o.interval
  // SPEC S7
  ensures 1 <= |o.selected_indices| && |o.selected_indices| <= o.sample_size
  // SPEC S8
  ensures forall i :: 0 <= i < |o.selected_indices| ==> 0 <= o.selected_indices[i] < o.disposition_population_size
  // SPEC S9
  ensures forall i, j :: 0 <= i < j < |o.selected_indices| ==> o.selected_indices[i] != o.selected_indices[j]
  // SPEC S10
  ensures |o.reviewer_workload| == |o.reviewer_roster| && forall j :: 0 <= j < |o.reviewer_roster| ==> o.reviewer_workload[j].reviewer_id == o.reviewer_roster[j]
  // SPEC S13
  ensures o.disposition_population_hash == population_hash
  // CANDIDATE S11
  ensures forall j, k :: 0 <= j < |o.reviewer_workload| && 0 <= k < |o.reviewer_workload[j].disposition_indices| ==> ContainsInt(o.selected_indices, o.reviewer_workload[j].disposition_indices[k])
  // CANDIDATE B13
  ensures o.reviewer_roster == reviewer_roster
{
  var pm: seq<char> := "poisson_attribute_sampling";
  var exp: OptReal := ONone;
  if tolerable_deviation_rate <= expected_deviation_rate {
    pm := "full_census_fallback";
    exp := ONone;
  } else if expected_deviation_rate <= 0.0 {
    exp := OSome(1.0);
  } else {
    exp := OSome(Expansion(tolerable_deviation_rate, expected_deviation_rate));
  }

  var interval := population_size / sample_size;
  DivAtLeastOne(population_size, sample_size);
  var start_offset := FoldOffset(population_hash, interval);
  FoldOffsetRange(population_hash, interval);

  var sel: seq<int> := [];
  var i := 0;
  while i < sample_size
    invariant 0 <= i <= sample_size
    invariant |sel| <= i
    invariant i == 0 || 1 <= |sel|
    invariant forall k :: 0 <= k < |sel| ==> 0 <= sel[k] < population_size
    invariant forall a, b :: 0 <= a < b < |sel| ==> sel[a] != sel[b]
    decreases sample_size - i
  {
    var raw := start_offset + i * interval;
    MulNonnegInt(i, interval);
    assert raw >= 0;
    var idx := minInt(population_size - 1, raw);
    assert 0 <= idx < population_size;
    if !ContainsInt(sel, idx) {
      AppendUnique(sel, idx);
      sel := sel + [idx];
    }
    i := i + 1;
  }

  var wl := WorkloadFrom(sel, reviewer_roster, 0);
  WorkloadShape(sel, reviewer_roster, 0);
  WorkloadSubset(sel, reviewer_roster, 0);
  o := Out(population_size, population_hash, pm, confidence_level,
           tolerable_deviation_rate, expected_deviation_rate, exp,
           sample_size, interval, start_offset, sel, reviewer_roster, wl);
}

method CheckSpec(
  confidence_level: real,
  population_size: int,
  tolerable_deviation_rate: real,
  expected_deviation_rate: real,
  population_hash: seq<char>,
  reviewer_roster: seq<seq<char>>,
  sample_size: int
)
  requires population_size >= 1
  requires 1 <= sample_size <= population_size
  requires tolerable_deviation_rate <= expected_deviation_rate ==> sample_size == population_size
  requires 0.0 <= tolerable_deviation_rate <= 100.0
  requires 0.0 <= expected_deviation_rate <= 100.0
  requires confidence_level == 90.0 || confidence_level == 95.0 || confidence_level == 99.0
  requires |reviewer_roster| >= 1
  requires forall j :: 0 <= j < |reviewer_roster| ==> |reviewer_roster[j]| > 0
{
  var o := TwinCompute(confidence_level, population_size, tolerable_deviation_rate,
    expected_deviation_rate, population_hash, reviewer_roster, sample_size);
  assert o.disposition_population_size == population_size && o.confidence_level == confidence_level && o.tolerable_deviation_rate == tolerable_deviation_rate && o.expected_deviation_rate == expected_deviation_rate;
  assert o.plan_method == "full_census_fallback" ==> (o.tolerable_deviation_rate <= o.expected_deviation_rate && o.sample_size == o.disposition_population_size && o.expansion_factor == ONone);
  assert o.plan_method == "poisson_attribute_sampling" ==> (o.sample_size >= 1 && o.expansion_factor == OSome(Expansion(tolerable_deviation_rate, expected_deviation_rate)));
  assert o.interval >= 1 && o.interval == o.disposition_population_size / sample_size;
  assert 0 <= o.start_offset && o.start_offset < o.interval;
  assert 1 <= |o.selected_indices| && |o.selected_indices| <= o.sample_size;
  assert forall i :: 0 <= i < |o.selected_indices| ==> 0 <= o.selected_indices[i] < o.disposition_population_size;
  assert forall i, j :: 0 <= i < j < |o.selected_indices| ==> o.selected_indices[i] != o.selected_indices[j];
  assert |o.reviewer_workload| == |o.reviewer_roster| && forall j :: 0 <= j < |o.reviewer_roster| ==> o.reviewer_workload[j].reviewer_id == o.reviewer_roster[j];
  assert o.disposition_population_hash == population_hash;
  assert forall j, k :: 0 <= j < |o.reviewer_workload| && 0 <= k < |o.reviewer_workload[j].disposition_indices| ==> ContainsInt(o.selected_indices, o.reviewer_workload[j].disposition_indices[k]);
  assert o.reviewer_roster == reviewer_roster;
}
