// Target: art-403-check-debt-validation-notice
// integer arithmetic for counts and UTC minutes; exact real arithmetic used
// for the 30-day window identity. NO float types, no axioms, no assumes.
// Driver supplies statuses in REQUIRED_ELEMENTS order and date validity flags.

module Art16Model {
}

function ReqName(i: int): seq<char>
  requires 0 <= i < 10
{
  if i == 0 then "debt-collector-name"
  else if i == 1 then "consumer-name"
  else if i == 2 then "account-number-or-reference"
  else if i == 3 then "itemization-date"
  else if i == 4 then "itemized-current-amount"
  else if i == 5 then "itemization-breakdown"
  else if i == 6 then "original-creditor-name-if-different"
  else if i == 7 then "statement-of-dispute-rights-30-day"
  else if i == 8 then "statement-of-right-to-original-creditor-info"
  else "model-form-b1-tear-off"
}

function IncompleteNames(ss: seq<seq<char>>, i: int): seq<seq<char>>
  requires |ss| == 10
  requires 0 <= i <= |ss|
  decreases |ss| - i
{
  if i == |ss| then []
  else if ss[i] == "complete" then IncompleteNames(ss, i + 1)
  else [ReqName(i)] + IncompleteNames(ss, i + 1)
}

lemma IncompleteNamesLenBound(ss: seq<seq<char>>, i: int)
  requires |ss| == 10
  requires 0 <= i <= |ss|
  ensures 0 <= |IncompleteNames(ss, i)| <= |ss| - i
  decreases |ss| - i
{
  if i < |ss| {
    IncompleteNamesLenBound(ss, i + 1);
    if ss[i] == "complete" {
      assert IncompleteNames(ss, i) == IncompleteNames(ss, i + 1);
    } else {
      assert IncompleteNames(ss, i) == [ReqName(i)] + IncompleteNames(ss, i + 1);
      assert |IncompleteNames(ss, i)| == 1 + |IncompleteNames(ss, i + 1)|;
    }
  }
}

lemma ScaleMonoPos(a: real, b: real, c: real)
  requires a <= b
  requires c > 0.0
  ensures c * a <= c * b
{
  assert b - a >= 0.0;
  assert c * (b - a) >= 0.0;
  assert c * b - c * a == c * (b - a);
}

lemma WindowDaysExact(received: int, deadline: int)
  requires deadline == received + 30 * 1440
  ensures ((deadline - received) as real) / 1440.0 == 30.0
{
  assert deadline - received == 30 * 1440;
  assert ((deadline - received) as real) == 43200.0;
  assert 43200.0 / 1440.0 == 30.0;
}

lemma WindowDaysMono(m1: int, m2: int, a: int)
  requires m1 <= m2
  ensures ((m1 + a * 1440) as real) / 1440.0 <= ((m2 + a * 1440) as real) / 1440.0
{
  assert m1 + a * 1440 <= m2 + a * 1440;
  assert (m1 + a * 1440) as real <= (m2 + a * 1440) as real;
  assert 1.0 / 1440.0 > 0.0;
  ScaleMonoPos((m1 + a * 1440) as real, (m2 + a * 1440) as real, 1.0 / 1440.0);
  assert (1.0 / 1440.0) * ((m1 + a * 1440) as real) == ((m1 + a * 1440) as real) / 1440.0;
  assert (1.0 / 1440.0) * ((m2 + a * 1440) as real) == ((m2 + a * 1440) as real) / 1440.0;
}

datatype Out = Out(
  gaps: seq<seq<char>>,
  gap_count: int,
  elements_checked: int,
  completeness_grade: seq<char>,
  compliant: bool,
  mailing_assumption_days: int,
  validation_period_days: int,
  assumed_received_minutes: int,
  dispute_deadline_minutes: int,
  itemization_date_valid: int
)

method TwinCompute(ss: seq<seq<char>>, mailed_valid: bool, mailed_minutes: int,
                   item_valid: bool, item_minutes: int, assumption_raw: int)
  returns (o: Out)
  requires |ss| == 10
  // SPEC S3
  ensures o.gaps == IncompleteNames(ss, 0)
  // SPEC S5
  ensures o.compliant == (o.gap_count == 0)
  // SPEC S7
  ensures o.elements_checked == 10
  // SPEC S8
  ensures o.mailing_assumption_days == (if assumption_raw < 0 then 0 else assumption_raw)
  // SPEC S10a
  ensures mailed_valid ==> o.assumed_received_minutes == mailed_minutes + o.mailing_assumption_days * 1440
  // SPEC S10b
  ensures mailed_valid ==> o.dispute_deadline_minutes == o.assumed_received_minutes + 30 * 1440
  // SPEC S11
  ensures o.itemization_date_valid == (if mailed_valid && item_valid then (if item_minutes <= mailed_minutes then 1 else 0) else -1)
  // CANDIDATE S1
  ensures o.gap_count == |IncompleteNames(ss, 0)|
  // CANDIDATE S2
  ensures -1 < o.gap_count && o.gap_count < 11
  // CANDIDATE S1B
  ensures 0 <= o.gap_count && o.gap_count <= o.elements_checked
  // CANDIDATE S4
  ensures o.gap_count == |o.gaps|
  // CANDIDATE S6
  ensures o.completeness_grade == (if o.gap_count == 0 then "A" else if o.gap_count < 2 then "B" else if o.gap_count < 4 then "C" else if o.gap_count < 7 then "D" else "F")
  // CANDIDATE S9
  ensures !mailed_valid ==> (o.validation_period_days == 0 && o.assumed_received_minutes == -1 && o.dispute_deadline_minutes == -1)
  // CANDIDATE S10c
  ensures mailed_valid ==> o.validation_period_days == 30
{
  var gaps := IncompleteNames(ss, 0);
  var gc := |gaps|;
  IncompleteNamesLenBound(ss, 0);
  var grade: seq<char> := if gc == 0 then "A" else if gc < 2 then "B" else if gc < 4 then "C" else if gc < 7 then "D" else "F";
  var compliant := gc == 0;
  var mad := if assumption_raw < 0 then 0 else assumption_raw;
  var recv := -1;
  var dl := -1;
  var vpd := 0;
  if mailed_valid {
    recv := mailed_minutes + mad * 1440;
    dl := recv + 30 * 1440;
    vpd := 30;
  }
  var idv := -1;
  if mailed_valid && item_valid {
    idv := if item_minutes <= mailed_minutes then 1 else 0;
  }
  o := Out(gaps, gc, 10, grade, compliant, mad, vpd, recv, dl, idv);
}

method AssertChecklistSpec(ss: seq<seq<char>>, mailed_valid: bool, mailed_minutes: int, item_valid: bool, item_minutes: int, assumption_raw: int)
  requires |ss| == 10
{
  var o := TwinCompute(ss, mailed_valid, mailed_minutes, item_valid, item_minutes, assumption_raw);
  assert o.gaps == IncompleteNames(ss, 0);
  assert o.gap_count == |IncompleteNames(ss, 0)|;
  assert -1 < o.gap_count && o.gap_count < 11;
  assert 0 <= o.gap_count && o.gap_count <= o.elements_checked;
  assert o.gap_count == |o.gaps|;
  assert o.elements_checked == 10;
}

method AssertGradeSpec(ss: seq<seq<char>>, mailed_valid: bool, mailed_minutes: int, item_valid: bool, item_minutes: int, assumption_raw: int)
  requires |ss| == 10
{
  var o := TwinCompute(ss, mailed_valid, mailed_minutes, item_valid, item_minutes, assumption_raw);
  assert o.compliant == (o.gap_count == 0);
  assert o.completeness_grade == (if o.gap_count == 0 then "A" else if o.gap_count < 2 then "B" else if o.gap_count < 4 then "C" else if o.gap_count < 7 then "D" else "F");
}

method AssertDateSpec(ss: seq<seq<char>>, mailed_valid: bool, mailed_minutes: int, item_valid: bool, item_minutes: int, assumption_raw: int)
  requires |ss| == 10
{
  var o := TwinCompute(ss, mailed_valid, mailed_minutes, item_valid, item_minutes, assumption_raw);
  assert o.mailing_assumption_days == (if assumption_raw < 0 then 0 else assumption_raw);
  assert !mailed_valid ==> (o.validation_period_days == 0 && o.assumed_received_minutes == -1 && o.dispute_deadline_minutes == -1);
  assert mailed_valid ==> o.assumed_received_minutes == mailed_minutes + o.mailing_assumption_days * 1440;
  assert mailed_valid ==> o.dispute_deadline_minutes == o.assumed_received_minutes + 30 * 1440;
  assert mailed_valid ==> o.validation_period_days == 30;
}

method AssertItemSpec(ss: seq<seq<char>>, mailed_valid: bool, mailed_minutes: int, item_valid: bool, item_minutes: int, assumption_raw: int)
  requires |ss| == 10
{
  var o := TwinCompute(ss, mailed_valid, mailed_minutes, item_valid, item_minutes, assumption_raw);
  assert o.itemization_date_valid == (if mailed_valid && item_valid then (if item_minutes <= mailed_minutes then 1 else 0) else -1);
}

method AssertWindowReal(ss: seq<seq<char>>, mailed_valid: bool, mailed_minutes: int, item_valid: bool, item_minutes: int, assumption_raw: int)
  requires |ss| == 10
{
  var o := TwinCompute(ss, mailed_valid, mailed_minutes, item_valid, item_minutes, assumption_raw);
  if mailed_valid {
    WindowDaysExact(o.assumed_received_minutes, o.dispute_deadline_minutes);
    assert ((o.dispute_deadline_minutes - o.assumed_received_minutes) as real) / 1440.0 == 30.0;
    assert o.mailing_assumption_days >= 0;
    if mailed_minutes <= o.assumed_received_minutes {
      WindowDaysMono(mailed_minutes, o.assumed_received_minutes, o.mailing_assumption_days);
    }
  }
}
