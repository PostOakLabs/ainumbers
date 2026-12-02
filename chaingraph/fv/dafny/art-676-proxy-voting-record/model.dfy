// Target: art-676-proxy-voting-record
// Dafny text-only model. Model of compute(pp)'s success-path
// output_payload over exact int and seq<char>. NO float types anywhere.
// The driver performs strict UTC calendar-date parsing, input validation,
// the share sum and the fail-closed early return. It passes the validated
// share list and the whole-day count daysBefore here. The deadline comparison
// and the verdict are decided here. The trace is assembled in the driver
// from the model's outputs, matching the kernel wording. domain_errors[] and
// compliance_flags are outside the pinned record fields and are not modelled.
// Spec ids: S1-S4 are AGREED; CANDIDATE S5 is a derived biconditional.

const OVERALL_VOTE_RECORDED: seq<char> := "VOTE_RECORDED"
const OVERALL_INSTRUCTION_LATE: seq<char> := "INSTRUCTION_LATE"

function sumShares(xs: seq<int>): int
  decreases |xs|
{
  if |xs| == 0 then 0 else xs[0] + sumShares(xs[1..])
}

function overallFor(within: bool): seq<char>
{
  if within then OVERALL_VOTE_RECORDED else OVERALL_INSTRUCTION_LATE
}

lemma SumSharesSingleton(x: int)
  ensures sumShares([x]) == x
{
}

lemma OverallMatchesWithin(within: bool)
  ensures (overallFor(within) == OVERALL_VOTE_RECORDED) == within
  ensures (overallFor(within) == OVERALL_INSTRUCTION_LATE) == !within
{
  if within {
  } else {
  }
}

datatype Out = Out(
  entitled__shares: int,
  instruction__within__deadline: bool,
  days__before__deadline: int,
  overall: seq<char>
)

method TwinCompute(shares: seq<int>, daysBefore: int) returns (o: Out)
  requires |shares| > 0
  // SPEC S1
  ensures o.entitled__shares == sumShares(shares)
  // SPEC S2
  ensures o.instruction__within__deadline == (daysBefore >= 0)
  // SPEC S3
  ensures o.days__before__deadline == daysBefore
  // SPEC S4
  ensures o.overall == overallFor(daysBefore >= 0)
  // CANDIDATE S5
  ensures (o.overall == OVERALL_VOTE_RECORDED) == o.instruction__within__deadline
{
  OverallMatchesWithin(daysBefore >= 0);
  o := Out(sumShares(shares), daysBefore >= 0, daysBefore, overallFor(daysBefore >= 0));
}

method AssertSpec(shares: seq<int>, daysBefore: int)
  requires |shares| > 0
{
  var o := TwinCompute(shares, daysBefore);
  assert o.entitled__shares == sumShares(shares);
  assert o.instruction__within__deadline == (daysBefore >= 0);
  assert o.days__before__deadline == daysBefore;
  assert o.overall == overallFor(daysBefore >= 0);
  assert (o.overall == OVERALL_VOTE_RECORDED) == o.instruction__within__deadline;
  SumSharesSingleton(1200);
  var a := TwinCompute([1200], 11);
  assert a.entitled__shares == 1200;
  assert a.instruction__within__deadline;
  assert a.days__before__deadline == 11;
  assert a.overall == OVERALL_VOTE_RECORDED;
  var b := TwinCompute([1200], -2);
  assert !b.instruction__within__deadline;
  assert b.days__before__deadline == -2;
  assert b.overall == OVERALL_INSTRUCTION_LATE;
}
