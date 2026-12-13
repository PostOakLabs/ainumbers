// Target: art-674-eba-im-model-validation-tracker
// Dafny text-only model. Model of compute(pp)'s success-path
// output_payload over exact int and seq<char>. NO float types anywhere.
// The driver performs UTC date parsing, all input validation and the
// fail-closed early return. It passes parallel seqs ids / sts / ages where
// sts 0 = submitted, 1 = approved, 2 = rejected, and ages[i] is the whole-day
// age for submitted entries (0 for others). Counts, pending ids, pending ages
// and the overall verdict are decided here. The pending_age_days object and
// the trace are assembled in the driver from o.pending__ids and
// o.pending__ages, matching the kernel wording. domain_errors[] and
// compliance_flags are outside the pinned fields and are not modelled.
// Spec ids: S1-S5 are AGREED; CANDIDATE S6 is a derived implication.

const OVERALL_TRACKING_EMPTY: seq<char> := "TRACKING_EMPTY"
const OVERALL_TRACKING_AGED: seq<char> := "TRACKING_AGED"
const OVERALL_TRACKING_CURRENT: seq<char> := "TRACKING_CURRENT"
const AGE_ATTENTION_DAYS: int := 180

function countWhere(sts: seq<int>, code: int): int
  decreases |sts|
{
  if |sts| == 0 then 0 else (if sts[0] == code then 1 else 0) + countWhere(sts[1..], code)
}

function idsWhere(ids: seq<seq<char>>, sts: seq<int>, code: int): seq<seq<char>>
  requires |ids| == |sts|
  decreases |ids|
{
  if |ids| == 0 then [] else (if sts[0] == code then [ids[0]] else []) + idsWhere(ids[1..], sts[1..], code)
}

function agesWhere(ages: seq<int>, sts: seq<int>, code: int): seq<int>
  requires |ages| == |sts|
  decreases |ages|
{
  if |ages| == 0 then [] else (if sts[0] == code then [ages[0]] else []) + agesWhere(ages[1..], sts[1..], code)
}

predicate anyAged(sts: seq<int>, ages: seq<int>)
  requires |sts| == |ages|
  decreases |sts|
{
  if |sts| == 0 then false
  else (sts[0] == 0 && ages[0] > AGE_ATTENTION_DAYS) || anyAged(sts[1..], ages[1..])
}

function overallFor(sts: seq<int>, ages: seq<int>): seq<char>
  requires |sts| == |ages|
{
  if countWhere(sts, 0) == 0 && countWhere(sts, 1) == 0 then OVERALL_TRACKING_EMPTY
  else if anyAged(sts, ages) then OVERALL_TRACKING_AGED
  else OVERALL_TRACKING_CURRENT
}

lemma IdsWhereLength(ids: seq<seq<char>>, sts: seq<int>, code: int)
  requires |ids| == |sts|
  decreases |ids|
  ensures |idsWhere(ids, sts, code)| == countWhere(sts, code)
{
  if |ids| > 0 {
    IdsWhereLength(ids[1..], sts[1..], code);
  }
}

lemma AgesWhereLength(ages: seq<int>, sts: seq<int>, code: int)
  requires |ages| == |sts|
  decreases |ages|
  ensures |agesWhere(ages, sts, code)| == countWhere(sts, code)
{
  if |ages| > 0 {
    AgesWhereLength(ages[1..], sts[1..], code);
  }
}

lemma EmptyVerdictMeansNoCounts(sts: seq<int>, ages: seq<int>)
  requires |sts| == |ages|
  ensures overallFor(sts, ages) == OVERALL_TRACKING_EMPTY ==> (countWhere(sts, 0) == 0 && countWhere(sts, 1) == 0)
{
  if countWhere(sts, 0) == 0 && countWhere(sts, 1) == 0 {
  } else {
  }
}

datatype Out = Out(
  approved: int,
  pending: int,
  pending__ids: seq<seq<char>>,
  pending__ages: seq<int>,
  overall: seq<char>
)

lemma FixtureParity()
  ensures countWhere([0, 1], 1) == 1
  ensures countWhere([0, 1], 0) == 1
  ensures idsWhere(["IM-1", "IM-2"], [0, 1], 0) == ["IM-1"]
  ensures agesWhere([94, 0], [0, 1], 0) == [94]
  ensures !anyAged([0, 1], [94, 0])
  ensures overallFor([0, 1], [94, 0]) == OVERALL_TRACKING_CURRENT
{
}

lemma FixtureAged()
  ensures anyAged([0, 1], [218, 0])
  ensures overallFor([0, 1], [218, 0]) == OVERALL_TRACKING_AGED
{
}

method TwinCompute(ids: seq<seq<char>>, sts: seq<int>, ages: seq<int>) returns (o: Out)
  requires |ids| == |sts| && |sts| == |ages|
  // SPEC S1
  ensures o.approved == countWhere(sts, 1)
  // SPEC S2
  ensures o.pending == countWhere(sts, 0)
  // SPEC S3
  ensures o.pending__ids == idsWhere(ids, sts, 0)
  // SPEC S4
  ensures o.pending__ages == agesWhere(ages, sts, 0)
  // SPEC S5
  ensures o.overall == overallFor(sts, ages)
  // CANDIDATE S6
  ensures (o.overall == OVERALL_TRACKING_EMPTY) ==> (o.approved == 0 && o.pending == 0)
{
  IdsWhereLength(ids, sts, 0);
  AgesWhereLength(ages, sts, 0);
  EmptyVerdictMeansNoCounts(sts, ages);
  o := Out(countWhere(sts, 1), countWhere(sts, 0), idsWhere(ids, sts, 0), agesWhere(ages, sts, 0), overallFor(sts, ages));
}

method AssertSpec(ids: seq<seq<char>>, sts: seq<int>, ages: seq<int>)
  requires |ids| == |sts| && |sts| == |ages|
{
  var o := TwinCompute(ids, sts, ages);
  assert o.approved == countWhere(sts, 1);
  assert o.pending == countWhere(sts, 0);
  assert o.pending__ids == idsWhere(ids, sts, 0);
  assert o.pending__ages == agesWhere(ages, sts, 0);
  assert o.overall == overallFor(sts, ages);
  assert (o.overall == OVERALL_TRACKING_EMPTY) ==> (o.approved == 0 && o.pending == 0);
  FixtureParity();
  FixtureAged();
  var a := TwinCompute(["IM-1", "IM-2"], [0, 1], [94, 0]);
  assert a.approved == 1;
  assert a.pending == 1;
  assert a.pending__ids == ["IM-1"];
  assert a.pending__ages == [94];
  assert a.overall == OVERALL_TRACKING_CURRENT;
  var b := TwinCompute(["IM-1", "IM-2"], [0, 1], [218, 0]);
  assert b.overall == OVERALL_TRACKING_AGED;
}
