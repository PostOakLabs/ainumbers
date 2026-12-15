// Target: art-530-default-fund-cover2-sizing
// Mechanical proof model; no human wrote the spec.
// float types anywhere. The driver resolves ids, coercion of malformed amounts,
// display strings and rationale. Dafny decides the Cover-2 arithmetic.

function lossOf(exposure: int, bps: int): int
  requires exposure >= 0
  requires bps >= 0
{
  (exposure * bps) / 10000
}

function insertDesc(x: int, xs: seq<int>): seq<int>
  decreases |xs|
{
  if |xs| == 0 then [x]
  else if x >= xs[0] then [x] + xs
  else [xs[0]] + insertDesc(x, xs[1..])
}

function sortDesc(xs: seq<int>): seq<int>
  decreases |xs|
{
  if |xs| == 0 then [] else insertDesc(xs[0], sortDesc(xs[1..]))
}

function topTwo(xs: seq<int>): (int, int)
{
  var s := sortDesc(xs);
  if |s| == 0 then (0, 0)
  else if |s| == 1 then (s[0], 0)
  else (s[0], s[1])
}

function lossesFor(exposures: seq<int>, bps: int): seq<int>
  requires bps >= 0
  requires forall i :: 0 <= i < |exposures| ==> exposures[i] >= 0
  decreases |exposures|
{
  if |exposures| == 0 then [] else [lossOf(exposures[0], bps)] + lossesFor(exposures[1..], bps)
}

function cover2For(exposures: seq<int>, bps: int): int
  requires bps >= 0
  requires forall i :: 0 <= i < |exposures| ==> exposures[i] >= 0
{
  var t := topTwo(lossesFor(exposures, bps));
  t.0 + t.1
}

function cover2All(exposures: seq<int>, bpss: seq<int>): seq<int>
  requires forall i :: 0 <= i < |bpss| ==> bpss[i] >= 0
  requires forall i :: 0 <= i < |exposures| ==> exposures[i] >= 0
  decreases |bpss|
{
  if |bpss| == 0 then [] else [cover2For(exposures, bpss[0])] + cover2All(exposures, bpss[1..])
}

function firstMaxIndex(xs: seq<int>, i: int, best: int): int
  requires 0 <= i <= |xs|
  requires -1 <= best < |xs|
  decreases |xs| - i
{
  if i == |xs| then best
  else if best < 0 || xs[i] > xs[best] then firstMaxIndex(xs, i + 1, i)
  else firstMaxIndex(xs, i + 1, best)
}

lemma FirstMaxIndexRange(xs: seq<int>, i: int, best: int)
  requires 0 <= i <= |xs|
  requires -1 <= best < |xs|
  ensures var k := firstMaxIndex(xs, i, best); -1 <= k < |xs|
  ensures i < |xs| || best >= 0 ==> 0 <= firstMaxIndex(xs, i, best)
  decreases |xs| - i
{
  if i == |xs| {
    assert firstMaxIndex(xs, i, best) == best;
  } else if best < 0 || xs[i] > xs[best] {
    FirstMaxIndexRange(xs, i + 1, i);
  } else {
    FirstMaxIndexRange(xs, i + 1, best);
  }
}

datatype Out = Out(
  member_count: int,
  scenario_count: int,
  per_scenario: seq<int>,
  worst_index: int,
  worst_req: int,
  fund_adequate: bool,
  shortfall: int
)

lemma Cover2Basics()
  ensures cover2For([], 4620) == 0
  ensures cover2For([100, 200], 1000) == 30
  ensures sortDesc([3, 1, 2]) == [3, 2, 1]
  ensures firstMaxIndex([10, 30, 30, 20], 0, -1) == 1
{
}

method TwinCompute(fund: int, exposures: seq<int>, bpss: seq<int>) returns (o: Out)
  requires fund >= 0
  requires forall i :: 0 <= i < |bpss| ==> bpss[i] >= 0
  requires forall i :: 0 <= i < |exposures| ==> exposures[i] >= 0
  requires |bpss| > 0
  requires |exposures| > 0
  // SPEC S1
  ensures o.member_count == |exposures|
  // SPEC S2
  ensures o.scenario_count == |bpss|
  // SPEC S3
  ensures o.per_scenario == cover2All(exposures, bpss)
  // SPEC S4
  ensures o.worst_index == firstMaxIndex(o.per_scenario, 0, -1)
  // SPEC S5
  ensures 0 <= o.worst_index < |o.per_scenario|
  ensures o.worst_req == (if |o.per_scenario| == 0 then 0 else o.per_scenario[o.worst_index])
  // SPEC S6
  ensures o.fund_adequate == (fund >= o.worst_req)
  // SPEC S7
  ensures o.shortfall == (if o.fund_adequate then 0 else o.worst_req - fund)
{
  var reqs := cover2All(exposures, bpss);
  FirstMaxIndexRange(reqs, 0, -1);
  var wi := firstMaxIndex(reqs, 0, -1);
  assert -1 <= wi < |reqs|;
  assert |reqs| > 0 ==> 0 <= wi;
  var wr := if |reqs| == 0 then 0 else reqs[wi];
  var ok := fund >= wr;
  var sf := if ok then 0 else wr - fund;
  o := Out(|exposures|, |bpss|, reqs, wi, wr, ok, sf);
}

method AssertSpec(fund: int, exposures: seq<int>, bpss: seq<int>)
  requires fund >= 0
  requires forall i :: 0 <= i < |bpss| ==> bpss[i] >= 0
  requires forall i :: 0 <= i < |exposures| ==> exposures[i] >= 0
  requires |bpss| > 0
  requires |exposures| > 0
{
  var o := TwinCompute(fund, exposures, bpss);
  assert o.member_count == |exposures|;
  assert o.scenario_count == |bpss|;
  assert o.per_scenario == cover2All(exposures, bpss);
  assert o.worst_index == firstMaxIndex(o.per_scenario, 0, -1);
  FirstMaxIndexRange(o.per_scenario, 0, -1);
  assert -1 <= o.worst_index < |o.per_scenario|;
  assert |o.per_scenario| > 0 ==> 0 <= o.worst_index;
  assert o.worst_req == (if |o.per_scenario| == 0 then 0 else o.per_scenario[o.worst_index]);
  assert o.fund_adequate == (fund >= o.worst_req);
  assert o.shortfall == (if o.fund_adequate then 0 else o.worst_req - fund);
  Cover2Basics();
}
