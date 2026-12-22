// Target: 817-eth-l2-stage-classifier
// Model of compute(pp) over declared-valid inputs, that is, inputs that pass the
// kernel's refusal guards. The model pins the 11 criterion statuses, the ordered
// stage walk and its derived level/stage fields, the failed and indeterminate id
// lists, the issues flags, and the fixed edge-case list. All decisions are over
// exact values: bools are ints, counts are int, percentages and day windows are real.
//
// Inputs are POST-DECL codings made by the twin driver:
//   bool fields: 0 = false, 1 = true, 2 = absent or null
//   proof_system_type: "fraud" | "validity" | "none" | "" for absent or null
//   fraud_proof_external_actors: -1 means absent or null, else an integer >= 0
//   share and day windows: -1.0 means absent or null, else a number >= 0
// Refusal validation, the echoed declared/threshold fields and stage_tallies are
// not modelled; the tallies and stage reading follow from the pinned statuses.
// No float types, no assume, no axiom, no verify false, no extern.

datatype Status = Met | Failed | Indet | NA
datatype OptInt = SomeInt(n: int) | NoInt

const IDS: seq<seq<char>> := ["S0-1", "S0-2", "S0-3", "S0-4", "S0-5", "S0-6", "S1-1", "S1-2", "S2-1", "S2-2", "S2-3"]
const EDGE_CASES: seq<seq<char>> := ["liveness_failure_upper_bound", "forced_transaction_delay_upper_bound", "frontrunning_risk", "based_preconfs"]

function boolStatus(c: int): Status
{
  if c == 2 then Indet else (if c == 1 then Met else Failed)
}

function minIntStatus(c: int, lo: int): Status
{
  if c < 0 then Indet else (if c >= lo then Met else Failed)
}

function minRealStatus(c: real, lo: real): Status
{
  if c < 0.0 then Indet else (if c >= lo then Met else Failed)
}

function proofDepend(pt: seq<char>, st: Status): Status
{
  if pt == "" then Indet else (if pt == "fraud" then st else NA)
}

function mkStatuses(
  r1: int, r2: int, r3: int, r4: int, r5: int, r6: int,
  c1: int, c2: int, c3: int,
  pt: seq<char>, actors: int, share: real, nDays: real, uDays: real
): seq<Status>
{
  [
    boolStatus(r1),
    boolStatus(r2),
    boolStatus(r3),
    boolStatus(r4),
    boolStatus(r5),
    proofDepend(pt, minIntStatus(actors, 5)),
    if c1 == 0 then NA else minRealStatus(share, 75.0),
    if c2 == 2 then Indet else (if c2 == 0 then Met else minRealStatus(nDays, 7.0)),
    proofDepend(pt, boolStatus(r6)),
    minRealStatus(uDays, 30.0),
    if c1 == 2 then Indet else (if c1 == 0 then NA else boolStatus(c3))
  ]
}

function countEq(st: seq<Status>, x: Status): int
  decreases |st|
{
  if |st| == 0 then 0 else (if st[0] == x then 1 else 0) + countEq(st[1..], x)
}

function levelOf(st: seq<Status>): seq<char>
  requires |st| == 11
{
  if countEq(st[0..6], Failed) > 0 then "BELOW_STAGE_0"
  else if countEq(st[0..6], Indet) > 0 then "INDETERMINATE"
  else if countEq(st[6..8], Failed) > 0 then "STAGE_0"
  else if countEq(st[6..8], Indet) > 0 then "INDETERMINATE"
  else if countEq(st[8..11], Failed) > 0 then "STAGE_1"
  else if countEq(st[8..11], Indet) > 0 then "INDETERMINATE"
  else "STAGE_2"
}

function confirmedOf(st: seq<Status>): int
  requires |st| == 11
{
  if countEq(st[0..6], Failed) > 0 then -1
  else if countEq(st[0..6], Indet) > 0 then -1
  else if countEq(st[6..8], Failed) > 0 then 0
  else if countEq(st[6..8], Indet) > 0 then 0
  else if countEq(st[8..11], Failed) > 0 then 1
  else if countEq(st[8..11], Indet) > 0 then 1
  else 2
}

function firstUnresolvedOf(st: seq<Status>): OptInt
  requires |st| == 11
{
  if countEq(st[0..6], Failed) > 0 then NoInt
  else if countEq(st[0..6], Indet) > 0 then SomeInt(0)
  else if countEq(st[6..8], Failed) > 0 then NoInt
  else if countEq(st[6..8], Indet) > 0 then SomeInt(1)
  else if countEq(st[8..11], Failed) > 0 then NoInt
  else if countEq(st[8..11], Indet) > 0 then SomeInt(2)
  else NoInt
}

function highFor(st: seq<Status>): OptInt
  requires |st| == 11
{
  if confirmedOf(st) < 0 then NoInt else SomeInt(confirmedOf(st))
}

function filterStatus(st: seq<Status>, ids: seq<seq<char>>, x: Status): seq<seq<char>>
  decreases |st|
{
  if |st| == 0 then []
  else if |ids| == 0 then []
  else if st[0] == x then [ids[0]] + filterStatus(st[1..], ids[1..], x)
  else filterStatus(st[1..], ids[1..], x)
}

function issuesFor(st: seq<Status>, ids: seq<seq<char>>): seq<seq<char>>
{
  (if |filterStatus(st, ids, Failed)| > 0 then ["CRITERIA_FAILED"] else []) +
  (if |filterStatus(st, ids, Indet)| > 0 then ["DECLARATION_MISSING"] else [])
}

datatype Out = Out(
  refused: bool,
  declared_level: seq<char>,
  highest_confirmed_stage: OptInt,
  first_unresolved_stage: OptInt,
  live_stage_asserted: bool,
  statuses: seq<Status>,
  failed_criteria: seq<seq<char>>,
  indeterminate_criteria: seq<seq<char>>,
  issues: seq<seq<char>>,
  edge_cases_not_evaluated: seq<seq<char>>
)

lemma DeclaredTrueIsMet()
  ensures boolStatus(1) == Met
{
}

lemma DeclaredFalseIsFailed()
  ensures boolStatus(0) == Failed
{
}

lemma MissingIsIndeterminate()
  ensures boolStatus(2) == Indet
{
}

lemma ValidityAndNoneSkipFraudCriteria(s: Status)
  ensures proofDepend("validity", s) == NA
  ensures proofDepend("none", s) == NA
{
}

lemma AbsentProofTypeIsIndeterminate(s: Status)
  ensures proofDepend("", s) == Indet
{
}

lemma FraudProofKeepsStatus(s: Status)
  ensures proofDepend("fraud", s) == s
{
}

lemma StageZeroFailureReadsBelowZero(st: seq<Status>)
  requires |st| == 11
  requires countEq(st[0..6], Failed) > 0
  ensures levelOf(st) == "BELOW_STAGE_0"
  ensures confirmedOf(st) == -1
{
}

lemma StageTwoIndeterminateStopsTheWalk(st: seq<Status>)
  requires |st| == 11
  requires countEq(st[0..6], Failed) == 0
  requires countEq(st[0..6], Indet) == 0
  requires countEq(st[6..8], Failed) == 0
  requires countEq(st[6..8], Indet) == 0
  requires countEq(st[8..11], Failed) == 0
  requires countEq(st[8..11], Indet) > 0
  ensures levelOf(st) == "INDETERMINATE"
  ensures firstUnresolvedOf(st) == SomeInt(2)
  ensures confirmedOf(st) == 1
{
}

method TwinCompute(
  r1: int, r2: int, r3: int, r4: int, r5: int, r6: int,
  c1: int, c2: int, c3: int,
  pt: seq<char>, actors: int, share: real, nDays: real, uDays: real
) returns (o: Out)
  // SPEC S1
  ensures o.refused == false
  // SPEC S2
  ensures |o.statuses| == 11
  // SPEC S3
  ensures o.statuses == mkStatuses(r1, r2, r3, r4, r5, r6, c1, c2, c3, pt, actors, share, nDays, uDays)
  // SPEC S4
  ensures o.statuses[0] == boolStatus(r1)
  // SPEC S5
  ensures o.statuses[1] == boolStatus(r2)
  // SPEC S6
  ensures o.statuses[2] == boolStatus(r3)
  // SPEC S7
  ensures o.statuses[3] == boolStatus(r4)
  // SPEC S8
  ensures o.statuses[4] == boolStatus(r5)
  // SPEC S9
  ensures o.statuses[5] == proofDepend(pt, minIntStatus(actors, 5))
  // SPEC S10
  ensures o.statuses[6] == (if c1 == 0 then NA else minRealStatus(share, 75.0))
  // SPEC S11
  ensures o.statuses[7] == (if c2 == 2 then Indet else (if c2 == 0 then Met else minRealStatus(nDays, 7.0)))
  // SPEC S12
  ensures o.statuses[8] == proofDepend(pt, boolStatus(r6))
  // SPEC S13
  ensures o.statuses[9] == minRealStatus(uDays, 30.0)
  // SPEC S14
  ensures o.statuses[10] == (if c1 == 2 then Indet else (if c1 == 0 then NA else boolStatus(c3)))
  // SPEC S15
  ensures o.declared_level == levelOf(mkStatuses(r1, r2, r3, r4, r5, r6, c1, c2, c3, pt, actors, share, nDays, uDays))
  // SPEC S16
  ensures o.highest_confirmed_stage == highFor(mkStatuses(r1, r2, r3, r4, r5, r6, c1, c2, c3, pt, actors, share, nDays, uDays))
  // SPEC S17
  ensures o.first_unresolved_stage == firstUnresolvedOf(mkStatuses(r1, r2, r3, r4, r5, r6, c1, c2, c3, pt, actors, share, nDays, uDays))
  // SPEC S18
  ensures o.live_stage_asserted == false
  // SPEC S19
  ensures o.failed_criteria == filterStatus(mkStatuses(r1, r2, r3, r4, r5, r6, c1, c2, c3, pt, actors, share, nDays, uDays), IDS, Failed)
  // SPEC S20
  ensures o.indeterminate_criteria == filterStatus(mkStatuses(r1, r2, r3, r4, r5, r6, c1, c2, c3, pt, actors, share, nDays, uDays), IDS, Indet)
  // SPEC S21
  ensures o.issues == issuesFor(mkStatuses(r1, r2, r3, r4, r5, r6, c1, c2, c3, pt, actors, share, nDays, uDays), IDS)
  // SPEC S22
  ensures o.edge_cases_not_evaluated == EDGE_CASES
{
  var sts: seq<Status> := mkStatuses(r1, r2, r3, r4, r5, r6, c1, c2, c3, pt, actors, share, nDays, uDays);
  assert |sts| == 11;
  var failed := filterStatus(sts, IDS, Failed);
  var indet := filterStatus(sts, IDS, Indet);
  var issues := issuesFor(sts, IDS);
  var high := highFor(sts);
  var level := levelOf(sts);
  var firstU := firstUnresolvedOf(sts);
  o := Out(false, level, high, firstU, false, sts, failed, indet, issues, EDGE_CASES);
}

method AssertSpec(
  r1: int, r2: int, r3: int, r4: int, r5: int, r6: int,
  c1: int, c2: int, c3: int,
  pt: seq<char>, actors: int, share: real, nDays: real, uDays: real
)
{
  var o := TwinCompute(r1, r2, r3, r4, r5, r6, c1, c2, c3, pt, actors, share, nDays, uDays);
  var sts := mkStatuses(r1, r2, r3, r4, r5, r6, c1, c2, c3, pt, actors, share, nDays, uDays);
  assert |sts| == 11;
  assert o.refused == false;
  assert |o.statuses| == 11;
  assert o.statuses == sts;
  assert o.statuses[0] == boolStatus(r1);
  assert o.statuses[1] == boolStatus(r2);
  assert o.statuses[2] == boolStatus(r3);
  assert o.statuses[3] == boolStatus(r4);
  assert o.statuses[4] == boolStatus(r5);
  assert o.statuses[5] == proofDepend(pt, minIntStatus(actors, 5));
  assert o.statuses[6] == (if c1 == 0 then NA else minRealStatus(share, 75.0));
  assert o.statuses[7] == (if c2 == 2 then Indet else (if c2 == 0 then Met else minRealStatus(nDays, 7.0)));
  assert o.statuses[8] == proofDepend(pt, boolStatus(r6));
  assert o.statuses[9] == minRealStatus(uDays, 30.0);
  assert o.statuses[10] == (if c1 == 2 then Indet else (if c1 == 0 then NA else boolStatus(c3)));
  assert o.declared_level == levelOf(sts);
  assert o.highest_confirmed_stage == highFor(sts);
  assert o.first_unresolved_stage == firstUnresolvedOf(sts);
  assert o.live_stage_asserted == false;
  assert o.failed_criteria == filterStatus(sts, IDS, Failed);
  assert o.indeterminate_criteria == filterStatus(sts, IDS, Indet);
  assert o.issues == issuesFor(sts, IDS);
  assert o.edge_cases_not_evaluated == EDGE_CASES;
  DeclaredTrueIsMet();
  DeclaredFalseIsFailed();
  MissingIsIndeterminate();
  ValidityAndNoneSkipFraudCriteria(Met);
  AbsentProofTypeIsIndeterminate(Met);
  FraudProofKeepsStatus(Failed);
  if countEq(sts[0..6], Failed) > 0 {
    StageZeroFailureReadsBelowZero(sts);
  }
  if countEq(sts[0..6], Failed) == 0 && countEq(sts[0..6], Indet) == 0 &&
     countEq(sts[6..8], Failed) == 0 && countEq(sts[6..8], Indet) == 0 &&
     countEq(sts[8..11], Failed) == 0 && countEq(sts[8..11], Indet) > 0 {
    StageTwoIndeterminateStopsTheWalk(sts);
  }
}
