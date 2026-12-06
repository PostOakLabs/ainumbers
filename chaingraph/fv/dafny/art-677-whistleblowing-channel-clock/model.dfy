// Target: art-677-whistleblowing-channel-clock
// Dafny text-only model. Model of compute(pp)'s success-path
// output_payload over exact int and seq<char>. NO float types anywhere.
// The driver performs strict calendar parsing, both Hinnant day-number
// conversions, all input validation and the fail-closed early return. It
// passes the two day numbers and the declared whole-day basis here. The ACK
// difference, the 7-day comparison, the follow-up day number and the verdict
// are decided here. The driver renders the follow-up day number as the
// followup_due date string and assembles the trace, matching kernel wording.
// domain_errors[] and compliance_flags are outside the pinned fields and are
// not modelled. Spec ids: S1-S4 are AGREED; CANDIDATE S5 is a derived
// biconditional.

const ACK_WINDOW_DAYS: int := 7
const OVERALL_CLOCKS_COMPLIANT: seq<char> := "CLOCKS_COMPLIANT"
const OVERALL_ACK_WINDOW_BREACHED: seq<char> := "ACK_WINDOW_BREACHED"

function overallFor(d: int): seq<char>
{
  if d <= ACK_WINDOW_DAYS then OVERALL_CLOCKS_COMPLIANT else OVERALL_ACK_WINDOW_BREACHED
}

lemma OverallMatchesWithin(d: int)
  ensures (overallFor(d) == OVERALL_CLOCKS_COMPLIANT) == (d <= ACK_WINDOW_DAYS)
  ensures (overallFor(d) == OVERALL_ACK_WINDOW_BREACHED) == (d > ACK_WINDOW_DAYS)
{
  if d <= ACK_WINDOW_DAYS {
  } else {
  }
}

lemma AckDaysNonneg(r: int, a: int)
  requires a >= r
  ensures a - r >= 0
{
}

datatype Out = Out(
  ack__days: int,
  ack__within__7: bool,
  followup__day: int,
  overall: seq<char>
)

method TwinCompute(receiptDayNumber: int, ackDayNumber: int, basis: int) returns (o: Out)
  requires ackDayNumber >= receiptDayNumber
  requires basis > 0
  // SPEC S1
  ensures o.ack__days == ackDayNumber - receiptDayNumber
  // SPEC S2
  ensures o.ack__within__7 == (ackDayNumber - receiptDayNumber <= ACK_WINDOW_DAYS)
  // SPEC S3
  ensures o.followup__day == receiptDayNumber + basis
  // SPEC S4
  ensures o.overall == overallFor(ackDayNumber - receiptDayNumber)
  // CANDIDATE S5
  ensures (o.overall == OVERALL_CLOCKS_COMPLIANT) == o.ack__within__7
{
  AckDaysNonneg(receiptDayNumber, ackDayNumber);
  OverallMatchesWithin(ackDayNumber - receiptDayNumber);
  o := Out(ackDayNumber - receiptDayNumber, ackDayNumber - receiptDayNumber <= ACK_WINDOW_DAYS, receiptDayNumber + basis, overallFor(ackDayNumber - receiptDayNumber));
}

method AssertSpec(receiptDayNumber: int, ackDayNumber: int, basis: int)
  requires ackDayNumber >= receiptDayNumber
  requires basis > 0
{
  var o := TwinCompute(receiptDayNumber, ackDayNumber, basis);
  assert o.ack__days == ackDayNumber - receiptDayNumber;
  assert o.ack__within__7 == (ackDayNumber - receiptDayNumber <= ACK_WINDOW_DAYS);
  assert o.followup__day == receiptDayNumber + basis;
  assert o.overall == overallFor(ackDayNumber - receiptDayNumber);
  assert (o.overall == OVERALL_CLOCKS_COMPLIANT) == o.ack__within__7;
  var a := TwinCompute(0, 4, 90);
  assert a.ack__days == 4;
  assert a.ack__within__7;
  assert a.followup__day == 90;
  assert a.overall == OVERALL_CLOCKS_COMPLIANT;
  var b := TwinCompute(0, 14, 90);
  assert b.ack__days == 14;
  assert !b.ack__within__7;
  assert b.followup__day == 90;
  assert b.overall == OVERALL_ACK_WINDOW_BREACHED;
}
