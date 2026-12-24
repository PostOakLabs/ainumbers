// Dafny model for 503-canton-tokenization-readiness-diagnostic (v1.0.0)
// Exact integer/half-unit model of compute(rawPp).
// Uses Rat(num, den) for exact representation of half-point weights (15/2 = 7.5).

datatype Opt<T> = None | Some(val: T)
datatype Field<T> = Absent | Null | Val(val: T)
datatype Rat = Rat(num: int, den: int)

datatype DomainScores = DomainScores(
  settlement_ops: Rat,
  custody_eligibility: Rat,
  cash_leg: Rat,
  privacy_disclosure: Rat,
  aml_kya: Rat,
  capital_governance: Rat
)

datatype Output = Output(
  verdict: string,
  total_score: Opt<Rat>,
  domain_scores: Opt<DomainScores>,
  gaps: seq<string>,
  missing_answers: Field<seq<string>>
)

function {:opaque} IsValidAnswer(v: Opt<string>): bool
{
  v.Some? && (v.val == "yes" || v.val == "partial" || v.val == "no")
}

function {:opaque} DomainYesCount(a: Opt<string>, b: Opt<string>): int
{
  (if a == Some("yes") then 1 else 0) + (if b == Some("yes") then 1 else 0)
}

function {:opaque} GradeForTenths(t: int): string
{
  if t >= 850 then "A"
  else if t >= 700 then "B"
  else if t >= 550 then "C"
  else if t >= 400 then "D"
  else if t >= 250 then "E"
  else "F"
}

method TwinCompute(
  q1: Opt<string>, q2: Opt<string>,
  q3: Opt<string>, q4: Opt<string>,
  q5: Opt<string>, q6: Opt<string>,
  q7: Opt<string>, q8: Opt<string>,
  q9: Opt<string>, q10: Opt<string>,
  q11: Opt<string>, q12: Opt<string>
) returns (o: Output)
  ensures (o.verdict == "INDETERMINATE") <==> (!IsValidAnswer(q1) || !IsValidAnswer(q2) || !IsValidAnswer(q3) || !IsValidAnswer(q4) || !IsValidAnswer(q5) || !IsValidAnswer(q6) || !IsValidAnswer(q7) || !IsValidAnswer(q8) || !IsValidAnswer(q9) || !IsValidAnswer(q10) || !IsValidAnswer(q11) || !IsValidAnswer(q12))
  ensures o.verdict == "INDETERMINATE" ==> o.total_score.None? && o.domain_scores.None? && o.gaps == [] && o.missing_answers.Val? && |o.missing_answers.val| > 0
  ensures o.verdict == "INDETERMINATE" ==> o.missing_answers.val == (if IsValidAnswer(q1) then [] else ["q1"]) + (if IsValidAnswer(q2) then [] else ["q2"]) + (if IsValidAnswer(q3) then [] else ["q3"]) + (if IsValidAnswer(q4) then [] else ["q4"]) + (if IsValidAnswer(q5) then [] else ["q5"]) + (if IsValidAnswer(q6) then [] else ["q6"]) + (if IsValidAnswer(q7) then [] else ["q7"]) + (if IsValidAnswer(q8) then [] else ["q8"]) + (if IsValidAnswer(q9) then [] else ["q9"]) + (if IsValidAnswer(q10) then [] else ["q10"]) + (if IsValidAnswer(q11) then [] else ["q11"]) + (if IsValidAnswer(q12) then [] else ["q12"])
  ensures o.verdict != "INDETERMINATE" ==> o.total_score.Some? && o.domain_scores.Some? && o.missing_answers.Absent?
  ensures o.verdict != "INDETERMINATE" ==> o.domain_scores.val == DomainScores(Rat(((if q1 == Some("yes") then 10 else 0) + (if q2 == Some("yes") then 10 else 0)), 1), Rat(((if q3 == Some("yes") then 9 else 0) + (if q4 == Some("yes") then 9 else 0)), 1), Rat(((if q5 == Some("yes") then 9 else 0) + (if q6 == Some("yes") then 9 else 0)), 1), Rat(((if q7 == Some("yes") then 7 else 0) + (if q8 == Some("yes") then 7 else 0)), 1), Rat(((if q9 == Some("yes") then 15 else 0) + (if q10 == Some("yes") then 15 else 0)), 2), Rat(((if q11 == Some("yes") then 15 else 0) + (if q12 == Some("yes") then 15 else 0)), 2))
  ensures o.verdict != "INDETERMINATE" ==> o.total_score.val == Rat(2 * (o.domain_scores.val.settlement_ops.num + o.domain_scores.val.custody_eligibility.num + o.domain_scores.val.cash_leg.num + o.domain_scores.val.privacy_disclosure.num) + o.domain_scores.val.aml_kya.num + o.domain_scores.val.capital_governance.num, 2)
  ensures o.verdict != "INDETERMINATE" ==> o.gaps == (if o.domain_scores.val.settlement_ops.num < 10 then ["settlement_ops"] else []) + (if o.domain_scores.val.custody_eligibility.num < 9 then ["custody_eligibility"] else []) + (if o.domain_scores.val.cash_leg.num < 9 then ["cash_leg"] else []) + (if o.domain_scores.val.privacy_disclosure.num < 7 then ["privacy_disclosure"] else []) + (if o.domain_scores.val.aml_kya.num < 15 then ["aml_kya"] else []) + (if o.domain_scores.val.capital_governance.num < 15 then ["capital_governance"] else [])
  ensures o.verdict != "INDETERMINATE" ==> o.verdict == (if o.total_score.val.num >= 170 then "A" else if o.total_score.val.num >= 140 then "B" else if o.total_score.val.num >= 110 then "C" else if o.total_score.val.num >= 80 then "D" else if o.total_score.val.num >= 50 then "E" else "F")
{
  var missing: seq<string> := (if IsValidAnswer(q1) then [] else ["q1"]) + (if IsValidAnswer(q2) then [] else ["q2"]) + (if IsValidAnswer(q3) then [] else ["q3"]) + (if IsValidAnswer(q4) then [] else ["q4"]) + (if IsValidAnswer(q5) then [] else ["q5"]) + (if IsValidAnswer(q6) then [] else ["q6"]) + (if IsValidAnswer(q7) then [] else ["q7"]) + (if IsValidAnswer(q8) then [] else ["q8"]) + (if IsValidAnswer(q9) then [] else ["q9"]) + (if IsValidAnswer(q10) then [] else ["q10"]) + (if IsValidAnswer(q11) then [] else ["q11"]) + (if IsValidAnswer(q12) then [] else ["q12"]);

  if |missing| > 0 {
    o := Output("INDETERMINATE", None, None, [], Val(missing));
    return;
  }

  var d1 := DomainYesCount(q1, q2) * 10;
  var d2 := DomainYesCount(q3, q4) * 9;
  var d3 := DomainYesCount(q5, q6) * 9;
  var d4 := DomainYesCount(q7, q8) * 7;
  var d5 := DomainYesCount(q9, q10) * 15;
  var d6 := DomainYesCount(q11, q12) * 15;
  reveal DomainYesCount();

  var gaps: seq<string> := (if d1 < 10 then ["settlement_ops"] else []) + (if d2 < 9 then ["custody_eligibility"] else []) + (if d3 < 9 then ["cash_leg"] else []) + (if d4 < 7 then ["privacy_disclosure"] else []) + (if d5 < 15 then ["aml_kya"] else []) + (if d6 < 15 then ["capital_governance"] else []);

  var tot2 := 2 * (d1 + d2 + d3 + d4) + d5 + d6;
  var grade := GradeForTenths(tot2 * 5);
  reveal GradeForTenths();

  o := Output(
    grade,
    Some(Rat(tot2, 2)),
    Some(DomainScores(Rat(d1, 1), Rat(d2, 1), Rat(d3, 1), Rat(d4, 1), Rat(d5, 2), Rat(d6, 2))),
    gaps,
    Absent
  );
}

method TwinComputeFull(
  q1: Opt<string>, q2: Opt<string>,
  q3: Opt<string>, q4: Opt<string>,
  q5: Opt<string>, q6: Opt<string>,
  q7: Opt<string>, q8: Opt<string>,
  q9: Opt<string>, q10: Opt<string>,
  q11: Opt<string>, q12: Opt<string>
) returns (o: Output)
{
  o := TwinCompute(q1, q2, q3, q4, q5, q6, q7, q8, q9, q10, q11, q12);
}

lemma WitnessGradeA()
  ensures 2 * (20 + 18 + 18 + 14) + 15 + 15 >= 170
{}

lemma WitnessIndeterminate()
  ensures !IsValidAnswer(None) && !IsValidAnswer(Some("maybe"))
{
  reveal IsValidAnswer();
}

method AssertSpec()
{
  reveal IsValidAnswer();
  var o1 := TwinCompute(
    Some("yes"), Some("yes"), Some("no"), Some("no"),
    Some("no"), Some("no"), Some("no"), Some("no"),
    Some("no"), Some("no"), Some("no"), Some("no")
  );
  assert o1.verdict == "F";
  assert o1.total_score == Some(Rat(40, 2));
  assert o1.gaps == ["custody_eligibility", "cash_leg", "privacy_disclosure", "aml_kya", "capital_governance"];
  assert o1.missing_answers.Absent?;

  var o2 := TwinCompute(
    Some("yes"), Some("yes"), Some("yes"), Some("yes"),
    Some("yes"), Some("yes"), Some("yes"), Some("yes"),
    Some("yes"), Some("yes"), Some("yes"), Some("yes")
  );
  assert o2.verdict == "A";
  assert o2.total_score == Some(Rat(200, 2));
  assert o2.gaps == [];

  var o3 := TwinCompute(
    Some("yes"), Some("no"), Some("yes"), Some("no"),
    Some("yes"), Some("no"), Some("yes"), Some("no"),
    Some("yes"), Some("no"), Some("yes"), Some("no")
  );
  assert o3.verdict == "D";
  assert o3.total_score == Some(Rat(100, 2));
  assert o3.domain_scores.val.aml_kya == Rat(15, 2);
  assert o3.domain_scores.val.capital_governance == Rat(15, 2);
  assert o3.gaps == [];

  reveal IsValidAnswer();
  var o4 := TwinCompute(None, None, None, None, None, None, None, None, None, None, None, None);
  assert o4.verdict == "INDETERMINATE";
  assert o4.total_score.None? && o4.domain_scores.None? && o4.gaps == [];
  assert o4.missing_answers.Val? && |o4.missing_answers.val| == 12 && o4.missing_answers.val[0] == "q1" && o4.missing_answers.val[1] == "q2" && o4.missing_answers.val[2] == "q3" && o4.missing_answers.val[3] == "q4" && o4.missing_answers.val[4] == "q5" && o4.missing_answers.val[5] == "q6" && o4.missing_answers.val[6] == "q7" && o4.missing_answers.val[7] == "q8" && o4.missing_answers.val[8] == "q9" && o4.missing_answers.val[9] == "q10" && o4.missing_answers.val[10] == "q11" && o4.missing_answers.val[11] == "q12";
}
