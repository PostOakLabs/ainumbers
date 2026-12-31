// Target: art-527-classify-ledger-consensus-finality
//
// Model of compute(pp) over exact rationals: Dafny `real` is exact. Stake
// percentages are real; ledger counters and as_of_ts are int; strings are
// seq<char>. Absent optional numeric facts use locally declared datatypes
// NoneI/SomeI(int) and NoneR/SomeR(real) (Dafny 4.11 has no option<T>).
// The twin driver performs num()/str()/bool()/null-coalesce normalisation.
// Clause ids: SPEC S1-S29 are AGREED in spec-reconciled.md.

datatype OptInt = NoneI | SomeI(value: int)
datatype OptReal = NoneR | SomeR(value: real)

function Hvl(h: OptInt): int
{
  if h.SomeI? then h.value else 0
}

predicate PctOk(v: OptReal)
{
  v.SomeR? && 0.0 <= v.value <= 100.0
}

predicate Conflict(e: OptInt, s: OptInt)
{
  e.SomeI? && s.SomeI? && ((e.value < 1064) != (s.value < 459648000))
}

function PreAct(e: OptInt, s: OptInt): bool
{
  if e.SomeI? then e.value < 1064 else (s.SomeI? && s.value < 459648000)
}

predicate DeadlinePassed(l: OptInt, h: OptInt)
{
  l.SomeI? && Hvl(h) >= l.value + 1
}

function NormResultClass(r: seq<char>): seq<char>
{
  if r == "tes" then "tes" else (if r == "tec" then "tec" else "other")
}

predicate ValidTier(m: seq<char>, t: seq<char>)
{
  (m == "deadline_bounded_inclusion" && (t == "pending" || t == "expired_unprovable" || t == "final_never_included" || t == "final_failure_tec" || t == "final_success")) ||
  (m == "federated_bft" && (t == "pending" || t == "final")) ||
  (m == "alpenglow" && (t == "pending" || t == "notarized_pending" || t == "skipped" || t == "final" || t == "pre_activation"))
}

predicate ValidClaim(t: seq<char>)
{
  t == "pending" || t == "expired_unprovable" || t == "final_never_included" || t == "final_failure_tec" ||
  t == "final_success" || t == "final" || t == "notarized_pending" || t == "skipped" || t == "pre_activation"
}

datatype Out = Out(
  settlement_model: seq<char>,
  outcome: seq<char>,
  finality_tier: seq<char>,
  reorg_exposure: seq<char>,
  required_tier: seq<char>,
  meets_required_tier: bool,
  claimed_tier: seq<char>,
  claim_verdict: seq<char>,
  chain_label: seq<char>,
  as_of_ts: int,
  draft_pinned: bool,
  submitted_at_ledger: OptInt,
  included_in_ledger: OptInt,
  highest_validated_ledger: OptInt,
  result_class: seq<char>,
  time_bounds_max: OptInt
)

lemma NormResultClassIdem(r: seq<char>)
  ensures NormResultClass(NormResultClass(r)) == NormResultClass(r)
{
}

lemma ConflictNoneEpoch(s: OptInt)
  ensures !Conflict(NoneI, s)
{
}

lemma ConflictNoneSlot(e: OptInt)
  ensures !Conflict(e, NoneI)
{
}

lemma PctOkAlgebra()
  ensures PctOk(SomeR(80.0))
  ensures !PctOk(NoneR)
  ensures !PctOk(SomeR(101.0))
{
}

lemma DeadlinePassedMonoHigh(l: OptInt, h1: OptInt, h2: OptInt)
  requires Hvl(h1) <= Hvl(h2)
  ensures DeadlinePassed(l, h1) ==> DeadlinePassed(l, h2)
{
}

lemma ValidTierDefaultIsValid(m: seq<char>)
  ensures m == "deadline_bounded_inclusion" ==> ValidTier(m, "final_success")
  ensures m == "federated_bft" ==> ValidTier(m, "final")
  ensures m == "alpenglow" ==> ValidTier(m, "final")
{
}

method TwinCompute(
  settlement_model: seq<char>,
  model_defaulted: bool,
  as_of_ts: int,
  last_ledger_sequence: OptInt,
  submitted_at_ledger: OptInt,
  included_in_ledger: OptInt,
  ledger_validated: bool,
  result_class: seq<char>,
  highest_validated_ledger: OptInt,
  continuous_history_ok: bool,
  externalized: bool,
  time_bounds_max: OptInt,
  observed_epoch: OptInt,
  observed_slot: OptInt,
  notarize_stake_pct: OptReal,
  finalize_stake_pct: OptReal,
  skip_stake_pct: OptReal,
  required_tier: seq<char>,
  claimed_tier: seq<char>,
  chain_label: seq<char>
) returns (o: Out)
  requires model_defaulted ==> (settlement_model != "federated_bft" && settlement_model != "alpenglow")
  // SPEC S1
  ensures o.settlement_model == "deadline_bounded_inclusion" || o.settlement_model == "federated_bft" || o.settlement_model == "alpenglow"
  // SPEC S2
  ensures o.settlement_model == "deadline_bounded_inclusion" && included_in_ledger.SomeI? && ledger_validated && result_class == "tes" ==> o.outcome == "final_success"
  // SPEC S3
  ensures o.settlement_model == "deadline_bounded_inclusion" && included_in_ledger.SomeI? && ledger_validated && result_class == "tec" ==> o.outcome == "final_failure_tec"
  // SPEC S4
  ensures o.settlement_model == "deadline_bounded_inclusion" && DeadlinePassed(last_ledger_sequence, highest_validated_ledger) && included_in_ledger.NoneI? && continuous_history_ok ==> o.outcome == "final_never_included"
  // SPEC S5
  ensures o.settlement_model == "deadline_bounded_inclusion" && DeadlinePassed(last_ledger_sequence, highest_validated_ledger) && included_in_ledger.NoneI? && !continuous_history_ok ==> o.outcome == "expired_unprovable"
  // SPEC S6
  ensures o.settlement_model == "deadline_bounded_inclusion" && !(included_in_ledger.SomeI? && ledger_validated && (result_class == "tes" || result_class == "tec")) && !(DeadlinePassed(last_ledger_sequence, highest_validated_ledger) && included_in_ledger.NoneI?) ==> o.outcome == "pending"
  // SPEC S7
  ensures o.settlement_model == "federated_bft" && externalized ==> o.outcome == "final"
  // SPEC S8
  ensures o.settlement_model == "federated_bft" && !externalized ==> o.outcome == "pending"
  // SPEC S9
  ensures o.settlement_model == "alpenglow" && Conflict(observed_epoch, observed_slot) ==> o.outcome == "pending" && !o.draft_pinned
  // SPEC S10
  ensures o.settlement_model == "alpenglow" && !Conflict(observed_epoch, observed_slot) && PreAct(observed_epoch, observed_slot) ==> o.outcome == "pre_activation" && !o.draft_pinned
  // SPEC S11
  ensures o.settlement_model == "alpenglow" && !Conflict(observed_epoch, observed_slot) && !PreAct(observed_epoch, observed_slot) && !PctOk(notarize_stake_pct) && !PctOk(finalize_stake_pct) && !PctOk(skip_stake_pct) ==> o.outcome == "pending" && o.draft_pinned == !(observed_epoch.SomeI? || observed_slot.SomeI?)
  // SPEC S12
  ensures o.settlement_model == "alpenglow" && !Conflict(observed_epoch, observed_slot) && !PreAct(observed_epoch, observed_slot) && PctOk(notarize_stake_pct) && notarize_stake_pct.value >= 80.0 ==> o.outcome == "final"
  // SPEC S13
  ensures o.settlement_model == "alpenglow" && !Conflict(observed_epoch, observed_slot) && !PreAct(observed_epoch, observed_slot) && PctOk(notarize_stake_pct) && notarize_stake_pct.value < 80.0 && notarize_stake_pct.value >= 60.0 && PctOk(finalize_stake_pct) && finalize_stake_pct.value >= 60.0 ==> o.outcome == "final"
  // SPEC S14
  ensures o.settlement_model == "alpenglow" && !Conflict(observed_epoch, observed_slot) && !PreAct(observed_epoch, observed_slot) && !(PctOk(notarize_stake_pct) && notarize_stake_pct.value >= 80.0) && !(PctOk(notarize_stake_pct) && notarize_stake_pct.value >= 60.0 && PctOk(finalize_stake_pct) && finalize_stake_pct.value >= 60.0) && PctOk(skip_stake_pct) && skip_stake_pct.value >= 60.0 ==> o.outcome == "skipped"
  // SPEC S15
  ensures o.settlement_model == "alpenglow" && !Conflict(observed_epoch, observed_slot) && !PreAct(observed_epoch, observed_slot) && !(PctOk(notarize_stake_pct) && notarize_stake_pct.value >= 80.0) && !(PctOk(notarize_stake_pct) && notarize_stake_pct.value >= 60.0 && PctOk(finalize_stake_pct) && finalize_stake_pct.value >= 60.0) && !(PctOk(skip_stake_pct) && skip_stake_pct.value >= 60.0) && PctOk(notarize_stake_pct) && notarize_stake_pct.value >= 60.0 ==> o.outcome == "notarized_pending"
  // SPEC S16
  ensures o.settlement_model == "alpenglow" && !Conflict(observed_epoch, observed_slot) && !PreAct(observed_epoch, observed_slot) && (PctOk(notarize_stake_pct) || PctOk(finalize_stake_pct) || PctOk(skip_stake_pct)) && !(PctOk(notarize_stake_pct) && notarize_stake_pct.value >= 80.0) && !(PctOk(notarize_stake_pct) && notarize_stake_pct.value >= 60.0 && PctOk(finalize_stake_pct) && finalize_stake_pct.value >= 60.0) && !(PctOk(skip_stake_pct) && skip_stake_pct.value >= 60.0) && !(PctOk(notarize_stake_pct) && notarize_stake_pct.value >= 60.0) ==> o.outcome == "pending"
  // SPEC S17
  ensures o.finality_tier == o.outcome
  // SPEC S18
  ensures o.reorg_exposure == "none"
  // SPEC S19
  ensures o.required_tier == (if ValidTier(o.settlement_model, required_tier) then required_tier else (if o.settlement_model == "deadline_bounded_inclusion" then "final_success" else "final"))
  // SPEC S20
  ensures o.meets_required_tier == (o.outcome == o.required_tier)
  // SPEC S21
  ensures ValidClaim(claimed_tier) && claimed_tier == o.outcome ==> o.claim_verdict == "claim_supported"
  // SPEC S22
  ensures ValidClaim(claimed_tier) && claimed_tier != o.outcome ==> o.claim_verdict == "claim_overstated"
  // SPEC S23
  ensures !ValidClaim(claimed_tier) ==> o.claim_verdict == "no_claim"
  // SPEC S24
  ensures o.draft_pinned == (model_defaulted || (o.settlement_model == "alpenglow" && observed_epoch.NoneI? && observed_slot.NoneI? && !Conflict(observed_epoch, observed_slot) && !PreAct(observed_epoch, observed_slot)))
  // SPEC S25
  ensures o.as_of_ts == as_of_ts
  // SPEC S26
  ensures o.settlement_model == "federated_bft" || o.settlement_model == "alpenglow" || (o.submitted_at_ledger == submitted_at_ledger && o.included_in_ledger == included_in_ledger && o.highest_validated_ledger == SomeI(Hvl(highest_validated_ledger)))
  // SPEC S27
  ensures o.settlement_model != "deadline_bounded_inclusion" || o.result_class == NormResultClass(result_class)
  // SPEC S28
  ensures o.time_bounds_max == (if o.settlement_model == "federated_bft" then time_bounds_max else NoneI)
  // SPEC S29
  ensures o.claimed_tier == claimed_tier && o.chain_label == chain_label
{
  var model := settlement_model;
  if (model != "federated_bft" && model != "alpenglow") {
    model := "deadline_bounded_inclusion";
  }

  var outcome: seq<char> := "pending";
  var modelDraft: bool := false;
  var sub: OptInt := NoneI;
  var inc: OptInt := NoneI;
  var high: OptInt := NoneI;
  var rc: seq<char> := "";
  var tb: OptInt := NoneI;

  if (model == "deadline_bounded_inclusion") {
    sub := submitted_at_ledger;
    inc := included_in_ledger;
    high := SomeI(Hvl(highest_validated_ledger));
    rc := NormResultClass(result_class);
    if (included_in_ledger.SomeI? && ledger_validated && result_class == "tes") {
      outcome := "final_success";
    } else if (included_in_ledger.SomeI? && ledger_validated && result_class == "tec") {
      outcome := "final_failure_tec";
    } else if (DeadlinePassed(last_ledger_sequence, highest_validated_ledger) && included_in_ledger.NoneI? && continuous_history_ok) {
      outcome := "final_never_included";
    } else if (DeadlinePassed(last_ledger_sequence, highest_validated_ledger) && included_in_ledger.NoneI? && !continuous_history_ok) {
      outcome := "expired_unprovable";
    } else {
      outcome := "pending";
    }
  } else if (model == "federated_bft") {
    tb := time_bounds_max;
    if (externalized) {
      outcome := "final";
    } else {
      outcome := "pending";
    }
  } else {
    var supplied := observed_epoch.SomeI? || observed_slot.SomeI?;
    var conflict := Conflict(observed_epoch, observed_slot);
    var preact := PreAct(observed_epoch, observed_slot);
    var nok := PctOk(notarize_stake_pct);
    var fok := PctOk(finalize_stake_pct);
    var sok := PctOk(skip_stake_pct);
    if (conflict) {
      outcome := "pending";
      modelDraft := false;
    } else if (preact) {
      outcome := "pre_activation";
      modelDraft := false;
    } else if (!nok && !fok && !sok) {
      outcome := "pending";
      modelDraft := !supplied;
    } else if (nok && notarize_stake_pct.value >= 80.0) {
      outcome := "final";
      modelDraft := !supplied;
    } else if (nok && notarize_stake_pct.value >= 60.0 && fok && finalize_stake_pct.value >= 60.0) {
      outcome := "final";
      modelDraft := !supplied;
    } else if (sok && skip_stake_pct.value >= 60.0) {
      outcome := "skipped";
      modelDraft := !supplied;
    } else if (nok && notarize_stake_pct.value >= 60.0) {
      outcome := "notarized_pending";
      modelDraft := !supplied;
    } else {
      outcome := "pending";
      modelDraft := !supplied;
    }
  }

  var req := if (ValidTier(model, required_tier)) then required_tier else (if (model == "deadline_bounded_inclusion") then "final_success" else "final");
  var meets := outcome == req;
  var verdict := if (!ValidClaim(claimed_tier)) then "no_claim" else (if (claimed_tier == outcome) then "claim_supported" else "claim_overstated");
  var draft := model_defaulted || modelDraft;

  o := Out(model, outcome, outcome, "none", req, meets, claimed_tier, verdict, chain_label, as_of_ts, draft, sub, inc, high, rc, tb);
}

method AssertTwinOutcomeSpec(
  settlement_model: seq<char>, model_defaulted: bool, as_of_ts: int,
  last_ledger_sequence: OptInt, submitted_at_ledger: OptInt, included_in_ledger: OptInt,
  ledger_validated: bool, result_class: seq<char>, highest_validated_ledger: OptInt,
  continuous_history_ok: bool, externalized: bool, time_bounds_max: OptInt,
  observed_epoch: OptInt, observed_slot: OptInt,
  notarize_stake_pct: OptReal, finalize_stake_pct: OptReal, skip_stake_pct: OptReal,
  required_tier: seq<char>, claimed_tier: seq<char>, chain_label: seq<char>
)
  requires model_defaulted ==> (settlement_model != "federated_bft" && settlement_model != "alpenglow")
{
  var o := TwinCompute(settlement_model, model_defaulted, as_of_ts, last_ledger_sequence,
    submitted_at_ledger, included_in_ledger, ledger_validated, result_class,
    highest_validated_ledger, continuous_history_ok, externalized, time_bounds_max,
    observed_epoch, observed_slot, notarize_stake_pct, finalize_stake_pct,
    skip_stake_pct, required_tier, claimed_tier, chain_label);
  assert o.settlement_model == "deadline_bounded_inclusion" || o.settlement_model == "federated_bft" || o.settlement_model == "alpenglow";
  assert o.settlement_model == "deadline_bounded_inclusion" && included_in_ledger.SomeI? && ledger_validated && result_class == "tes" ==> o.outcome == "final_success";
  assert o.settlement_model == "deadline_bounded_inclusion" && included_in_ledger.SomeI? && ledger_validated && result_class == "tec" ==> o.outcome == "final_failure_tec";
  assert o.settlement_model == "deadline_bounded_inclusion" && DeadlinePassed(last_ledger_sequence, highest_validated_ledger) && included_in_ledger.NoneI? && continuous_history_ok ==> o.outcome == "final_never_included";
  assert o.settlement_model == "deadline_bounded_inclusion" && DeadlinePassed(last_ledger_sequence, highest_validated_ledger) && included_in_ledger.NoneI? && !continuous_history_ok ==> o.outcome == "expired_unprovable";
  assert o.settlement_model == "deadline_bounded_inclusion" && !(included_in_ledger.SomeI? && ledger_validated && (result_class == "tes" || result_class == "tec")) && !(DeadlinePassed(last_ledger_sequence, highest_validated_ledger) && included_in_ledger.NoneI?) ==> o.outcome == "pending";
  assert o.settlement_model == "federated_bft" && externalized ==> o.outcome == "final";
  assert o.settlement_model == "federated_bft" && !externalized ==> o.outcome == "pending";
  assert o.settlement_model == "alpenglow" && Conflict(observed_epoch, observed_slot) ==> o.outcome == "pending" && !o.draft_pinned;
  assert o.settlement_model == "alpenglow" && !Conflict(observed_epoch, observed_slot) && PreAct(observed_epoch, observed_slot) ==> o.outcome == "pre_activation" && !o.draft_pinned;
  assert o.settlement_model == "alpenglow" && !Conflict(observed_epoch, observed_slot) && !PreAct(observed_epoch, observed_slot) && !PctOk(notarize_stake_pct) && !PctOk(finalize_stake_pct) && !PctOk(skip_stake_pct) ==> o.outcome == "pending" && o.draft_pinned == !(observed_epoch.SomeI? || observed_slot.SomeI?);
  assert o.settlement_model == "alpenglow" && !Conflict(observed_epoch, observed_slot) && !PreAct(observed_epoch, observed_slot) && PctOk(notarize_stake_pct) && notarize_stake_pct.value >= 80.0 ==> o.outcome == "final";
  assert o.settlement_model == "alpenglow" && !Conflict(observed_epoch, observed_slot) && !PreAct(observed_epoch, observed_slot) && PctOk(notarize_stake_pct) && notarize_stake_pct.value < 80.0 && notarize_stake_pct.value >= 60.0 && PctOk(finalize_stake_pct) && finalize_stake_pct.value >= 60.0 ==> o.outcome == "final";
  assert o.settlement_model == "alpenglow" && !Conflict(observed_epoch, observed_slot) && !PreAct(observed_epoch, observed_slot) && !(PctOk(notarize_stake_pct) && notarize_stake_pct.value >= 80.0) && !(PctOk(notarize_stake_pct) && notarize_stake_pct.value >= 60.0 && PctOk(finalize_stake_pct) && finalize_stake_pct.value >= 60.0) && PctOk(skip_stake_pct) && skip_stake_pct.value >= 60.0 ==> o.outcome == "skipped";
  assert o.settlement_model == "alpenglow" && !Conflict(observed_epoch, observed_slot) && !PreAct(observed_epoch, observed_slot) && !(PctOk(notarize_stake_pct) && notarize_stake_pct.value >= 80.0) && !(PctOk(notarize_stake_pct) && notarize_stake_pct.value >= 60.0 && PctOk(finalize_stake_pct) && finalize_stake_pct.value >= 60.0) && !(PctOk(skip_stake_pct) && skip_stake_pct.value >= 60.0) && PctOk(notarize_stake_pct) && notarize_stake_pct.value >= 60.0 ==> o.outcome == "notarized_pending";
  assert o.settlement_model == "alpenglow" && !Conflict(observed_epoch, observed_slot) && !PreAct(observed_epoch, observed_slot) && (PctOk(notarize_stake_pct) || PctOk(finalize_stake_pct) || PctOk(skip_stake_pct)) && !(PctOk(notarize_stake_pct) && notarize_stake_pct.value >= 80.0) && !(PctOk(notarize_stake_pct) && notarize_stake_pct.value >= 60.0 && PctOk(finalize_stake_pct) && finalize_stake_pct.value >= 60.0) && !(PctOk(skip_stake_pct) && skip_stake_pct.value >= 60.0) && !(PctOk(notarize_stake_pct) && notarize_stake_pct.value >= 60.0) ==> o.outcome == "pending";
}

method AssertTwinFieldSpec(
  settlement_model: seq<char>, model_defaulted: bool, as_of_ts: int,
  last_ledger_sequence: OptInt, submitted_at_ledger: OptInt, included_in_ledger: OptInt,
  ledger_validated: bool, result_class: seq<char>, highest_validated_ledger: OptInt,
  continuous_history_ok: bool, externalized: bool, time_bounds_max: OptInt,
  observed_epoch: OptInt, observed_slot: OptInt,
  notarize_stake_pct: OptReal, finalize_stake_pct: OptReal, skip_stake_pct: OptReal,
  required_tier: seq<char>, claimed_tier: seq<char>, chain_label: seq<char>
)
  requires model_defaulted ==> (settlement_model != "federated_bft" && settlement_model != "alpenglow")
{
  var o := TwinCompute(settlement_model, model_defaulted, as_of_ts, last_ledger_sequence,
    submitted_at_ledger, included_in_ledger, ledger_validated, result_class,
    highest_validated_ledger, continuous_history_ok, externalized, time_bounds_max,
    observed_epoch, observed_slot, notarize_stake_pct, finalize_stake_pct,
    skip_stake_pct, required_tier, claimed_tier, chain_label);
  assert o.finality_tier == o.outcome;
  assert o.reorg_exposure == "none";
  assert o.required_tier == (if ValidTier(o.settlement_model, required_tier) then required_tier else (if o.settlement_model == "deadline_bounded_inclusion" then "final_success" else "final"));
  assert o.meets_required_tier == (o.outcome == o.required_tier);
  assert o.as_of_ts == as_of_ts;
  assert o.settlement_model == "federated_bft" || o.settlement_model == "alpenglow" || (o.submitted_at_ledger == submitted_at_ledger && o.included_in_ledger == included_in_ledger && o.highest_validated_ledger == SomeI(Hvl(highest_validated_ledger)));
  assert o.settlement_model != "deadline_bounded_inclusion" || o.result_class == NormResultClass(result_class);
  assert o.time_bounds_max == (if o.settlement_model == "federated_bft" then time_bounds_max else NoneI);
  assert o.claimed_tier == claimed_tier && o.chain_label == chain_label;
}

method AssertTwinClaimSpec(
  settlement_model: seq<char>, model_defaulted: bool, as_of_ts: int,
  last_ledger_sequence: OptInt, submitted_at_ledger: OptInt, included_in_ledger: OptInt,
  ledger_validated: bool, result_class: seq<char>, highest_validated_ledger: OptInt,
  continuous_history_ok: bool, externalized: bool, time_bounds_max: OptInt,
  observed_epoch: OptInt, observed_slot: OptInt,
  notarize_stake_pct: OptReal, finalize_stake_pct: OptReal, skip_stake_pct: OptReal,
  required_tier: seq<char>, claimed_tier: seq<char>, chain_label: seq<char>
)
  requires model_defaulted ==> (settlement_model != "federated_bft" && settlement_model != "alpenglow")
{
  var o := TwinCompute(settlement_model, model_defaulted, as_of_ts, last_ledger_sequence,
    submitted_at_ledger, included_in_ledger, ledger_validated, result_class,
    highest_validated_ledger, continuous_history_ok, externalized, time_bounds_max,
    observed_epoch, observed_slot, notarize_stake_pct, finalize_stake_pct,
    skip_stake_pct, required_tier, claimed_tier, chain_label);
  assert ValidClaim(claimed_tier) && claimed_tier == o.outcome ==> o.claim_verdict == "claim_supported";
  assert ValidClaim(claimed_tier) && claimed_tier != o.outcome ==> o.claim_verdict == "claim_overstated";
  assert !ValidClaim(claimed_tier) ==> o.claim_verdict == "no_claim";
  assert o.draft_pinned == (model_defaulted || (o.settlement_model == "alpenglow" && observed_epoch.NoneI? && observed_slot.NoneI? && !Conflict(observed_epoch, observed_slot) && !PreAct(observed_epoch, observed_slot)));
}
