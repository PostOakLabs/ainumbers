// Target: art-398-lint-metro2-record
// Dafny model. Model of compute(pp)'s decisions over exact ints, bools
// and seq<char>. NO float types anywhere.
// The driver resolves ISO date checks, day differences, code-set membership
// and issue message text, then passes the resulting flags and counts.
// Dafny decides the aggregate counts, compliance, score, delinquency echo,
// FCRA obsolescence and the nullable DOFD age in exact int arithmetic.
// FCRA obsolescence threshold is 7 * 365 + 180 = 2735 days.

datatype OptInt = NoInt | IntVal(n: int)

const FCRA_DAYS: int := 2735

function max0(x: int): int
{
  if x > 0 then x else 0
}

datatype Out = Out(
  error_count: int,
  warning_count: int,
  compliant: bool,
  score: int,
  delinquent: bool,
  obsolete: bool,
  age: OptInt,
  codes: seq<seq<char>>,
  field_flags: seq<bool>
)

lemma VerdictHelpers()
  ensures max0(100) == 100
  ensures max0(60) == 60
  ensures max0(0) == 0
  ensures max0(-20) == 0
  ensures FCRA_DAYS == 2735
{
}

method TwinCompute(
  error_count_in: int, warning_count_in: int,
  is_delinquent_in: bool,
  dofd_present: bool, dofd_valid: bool, date_reported_valid: bool,
  dofd_after: bool, age_days_in: int, age_present: bool,
  issue_codes: seq<seq<char>>, field_flags: seq<bool>
) returns (o: Out)
  requires error_count_in >= 0 && warning_count_in >= 0
  requires |field_flags| == 16
  // SPEC S1
  ensures o.error_count == error_count_in
  // SPEC S2
  ensures o.warning_count == warning_count_in
  // SPEC S3
  ensures o.compliant == (o.error_count == 0)
  // SPEC S4
  ensures o.score == max0(100 - 20 * o.error_count - 5 * o.warning_count)
  // SPEC S5
  ensures o.delinquent == is_delinquent_in
  // SPEC S6
  ensures o.obsolete == (dofd_present && dofd_valid && date_reported_valid && !dofd_after && age_present && age_days_in > FCRA_DAYS)
  // SPEC S7
  ensures o.age == (if age_present then IntVal(age_days_in) else NoInt)
  // SPEC S8
  ensures o.codes == issue_codes
  // SPEC S9
  ensures o.field_flags == field_flags
  // CANDIDATE S10
  ensures o.compliant ==> o.error_count == 0
  // CANDIDATE S11
  ensures o.obsolete ==> o.age != NoInt
{
  var e := error_count_in;
  var w := warning_count_in;
  var sc := max0(100 - 20 * e - 5 * w);
  var ob := dofd_present && dofd_valid && date_reported_valid && !dofd_after && age_present && age_days_in > FCRA_DAYS;
  var ag: OptInt := if age_present then IntVal(age_days_in) else NoInt;
  o := Out(e, w, e == 0, sc, is_delinquent_in, ob, ag, issue_codes, field_flags);
}

method AssertSpec(
  error_count_in: int, warning_count_in: int,
  is_delinquent_in: bool,
  dofd_present: bool, dofd_valid: bool, date_reported_valid: bool,
  dofd_after: bool, age_days_in: int, age_present: bool,
  issue_codes: seq<seq<char>>, field_flags: seq<bool>
)
  requires error_count_in >= 0 && warning_count_in >= 0
  requires |field_flags| == 16
{
  var o := TwinCompute(error_count_in, warning_count_in, is_delinquent_in,
                       dofd_present, dofd_valid, date_reported_valid, dofd_after,
                       age_days_in, age_present, issue_codes, field_flags);
  assert o.error_count == error_count_in;
  assert o.warning_count == warning_count_in;
  assert o.compliant == (o.error_count == 0);
  assert o.score == max0(100 - 20 * o.error_count - 5 * o.warning_count);
  assert o.delinquent == is_delinquent_in;
  assert o.obsolete == (dofd_present && dofd_valid && date_reported_valid && !dofd_after && age_present && age_days_in > FCRA_DAYS);
  assert o.age == (if age_present then IntVal(age_days_in) else NoInt);
  assert o.codes == issue_codes;
  assert o.field_flags == field_flags;
  assert o.compliant ==> o.error_count == 0;
  assert o.obsolete ==> o.age != NoInt;
  VerdictHelpers();
}
