// Target: art-290-check-linea-l2-finality-window
// Machine-checked model over exact integers and booleans.
// All stated properties are discharged by mechanical proof.
//
// Model of compute(pp) over exact rationals/integers: this kernel has no money,
// rate, score or float arithmetic. Tier ranks are exact ints; enum outputs are
// seq<char>; verdicts are bool. The single numeric comparison is the exact
// integer >= in safe_to_release. There are no rounding operations, so there is
// no float-vs-exact rounding difference to measure (divergence must be 0).
// string classification and defaulting are done by the twin driver; TwinCompute
// takes post-classification values: batch_submitted, l1_finalized (bool) and
// corridor_cutoff_rank in {0,1,2}.
// The stated properties are proved below.

function TierRank(l1_finalized: bool, batch_submitted: bool): int
{
  if l1_finalized then 2 else if batch_submitted then 1 else 0
}

function TierString(t: int): seq<char>
  requires 0 <= t <= 2
{
  if t == 0 then "soft" else if t == 1 then "batched" else "l1_final"
}

function RiskString(t: int): seq<char>
  requires 0 <= t <= 2
{
  if t == 0 then "high" else if t == 1 then "low" else "none"
}

datatype Out = Out(
  tier_rank: int,
  finality_tier: seq<char>,
  reorg_window_risk: seq<char>,
  safe_to_release: bool,
  corridor_cutoff: seq<char>,
  draft_pinned: bool
)

// ----- lemma: vacuity control + tier-range property -----
// All decision-table properties are discharged by Z3 directly from the
// transparent functions, so the only lemma needed is this satisfiability
// control. The property lives in the body as an assert (not an ensures):
// no lemma postcondition can be dropped unnoticed,
// and every stated property is load-bearing.

lemma TierRankRange(l1_finalized: bool, batch_submitted: bool)
{
  assert 0 <= TierRank(l1_finalized, batch_submitted) <= 2;
}

// ----- compiled twin -----

method TwinCompute(
  l1_finalized: bool,
  batch_submitted: bool,
  corridor_cutoff_rank: int
) returns (o: Out)
  requires 0 <= corridor_cutoff_rank <= 2
  // SPEC S9
  ensures 0 <= o.tier_rank <= 2
  // SPEC S4
  ensures o.tier_rank == TierRank(l1_finalized, batch_submitted)
  // SPEC S10
  ensures o.corridor_cutoff == TierString(corridor_cutoff_rank)
  // SPEC S1
  ensures (o.finality_tier == "l1_final") <==> l1_finalized
  // SPEC S2
  ensures (o.finality_tier == "batched") <==> (!l1_finalized && batch_submitted)
  // SPEC S3
  ensures (o.finality_tier == "soft") <==> (!l1_finalized && !batch_submitted)
  // SPEC S5
  ensures (o.reorg_window_risk == "none") <==> (o.tier_rank == 2)
  // SPEC S6
  ensures (o.reorg_window_risk == "low") <==> (o.tier_rank == 1)
  // SPEC S7
  ensures (o.reorg_window_risk == "high") <==> (o.tier_rank == 0)
  // SPEC S8
  ensures o.safe_to_release == (o.tier_rank >= corridor_cutoff_rank)
  // SPEC S11
  ensures o.draft_pinned == true
{
  TierRankRange(l1_finalized, batch_submitted);
  var t := TierRank(l1_finalized, batch_submitted);
  o := Out(t, TierString(t), RiskString(t), t >= corridor_cutoff_rank, TierString(corridor_cutoff_rank), true);
  if l1_finalized {
    assert t == 2;
    assert o.finality_tier == "l1_final";
    assert o.reorg_window_risk == "none";
  } else if batch_submitted {
    assert t == 1;
    assert o.finality_tier == "batched";
    assert o.reorg_window_risk == "low";
  } else {
    assert t == 0;
    assert o.finality_tier == "soft";
    assert o.reorg_window_risk == "high";
  }
}

// Spec-consumer: makes TwinCompute's postconditions load-bearing for the
// verify-only mutation gate. Each assert is a reconciled spec clause verbatim.
method TwinPostconditionConsumer(l1_finalized: bool, batch_submitted: bool, corridor_cutoff_rank: int)
  requires 0 <= corridor_cutoff_rank <= 2
{
  var o := TwinCompute(l1_finalized, batch_submitted, corridor_cutoff_rank);
  assert 0 <= o.tier_rank <= 2;
  assert o.tier_rank == TierRank(l1_finalized, batch_submitted);
  assert o.corridor_cutoff == TierString(corridor_cutoff_rank);
  assert (o.finality_tier == "l1_final") <==> l1_finalized;
  assert (o.finality_tier == "batched") <==> (!l1_finalized && batch_submitted);
  assert (o.finality_tier == "soft") <==> (!l1_finalized && !batch_submitted);
  assert (o.reorg_window_risk == "none") <==> (o.tier_rank == 2);
  assert (o.reorg_window_risk == "low") <==> (o.tier_rank == 1);
  assert (o.reorg_window_risk == "high") <==> (o.tier_rank == 0);
  assert o.safe_to_release == (o.tier_rank >= corridor_cutoff_rank);
  assert o.draft_pinned == true;
}
