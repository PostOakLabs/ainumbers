// Target: art-401-validate-form5500-schedules
// Dafny model. Model of compute(pp) over exact reals, ints and bools.
// NO float types anywhere. The schedule-applicability matrix, the four issue
// conditions, the Schedule H tie and the counts are decided here. Calendar
// dates are reduced by the driver with Date.UTC on caller-declared values and
// passed as strings; an empty seq<char> is the kernel's null deadline.

function round2(x: real): real
{
  ((x * 100.0 + 0.5).Floor as real) / 100.0
}

function absR(x: real): real
{
  if x >= 0.0 then x else -x
}

function b2i(b: bool): int
{
  if b then 1 else 0
}

lemma B2INonneg(b: bool)
  ensures b2i(b) >= 0
{
}

lemma ErrorNonneg(a: bool, b: bool, c: bool, d: bool)
  ensures b2i(a) + b2i(b) + b2i(c) + b2i(d) >= 0
{
  B2INonneg(a);
  B2INonneg(b);
  B2INonneg(c);
  B2INonneg(d);
}

lemma Round2OfCents(k: int)
  requires k >= 0
  ensures round2((k as real) / 100.0) == (k as real) / 100.0
{
  assert ((k as real) / 100.0 * 100.0 + 0.5).Floor == k;
}

lemma AbsRNonneg(x: real)
  ensures absR(x) >= 0.0
{
}

datatype Out = Out(
  is_large_plan: bool,
  pc_invalid: bool,
  sched_h: bool,
  sched_i: bool,
  sched_c: bool,
  sched_g: bool,
  sched_a: bool,
  sched_mb: bool,
  sched_sb: bool,
  sched_r: bool,
  arithmetic_present: bool,
  figures_incomplete: bool,
  expected_ending: real,
  ties: bool,
  tie_mismatch: bool,
  pye_invalid: bool,
  error_count: int,
  warning_count: int,
  compliant: bool,
  applicable_deadline: seq<char>
)

method TwinCompute(
  plan_type: seq<char>, is_multiemployer: bool, has_insurance: bool,
  svc_over_5000: bool, has_pii: bool, participant_count: int, pc_valid: bool,
  plan_year_end_valid: bool, extension_filed: bool,
  filing_deadline: seq<char>, extended_deadline: seq<char>,
  figures_valid: bool, beginning: real, net_income: real, distributions: real, ending: real
) returns (o: Out)
  // SPEC S1
  ensures o.is_large_plan == (pc_valid && participant_count >= 100)
  // SPEC S2
  ensures o.pc_invalid == (!pc_valid || participant_count < 0)
  // SPEC S3
  ensures o.sched_h == o.is_large_plan
  // SPEC S4
  ensures o.sched_i == !o.is_large_plan
  // SPEC S5
  ensures o.sched_c == (o.is_large_plan && svc_over_5000)
  // SPEC S6
  ensures o.sched_g == (o.is_large_plan && has_pii)
  // SPEC S7
  ensures o.sched_a == has_insurance
  // SPEC S8
  ensures o.sched_mb == (plan_type == "defined_benefit" && is_multiemployer)
  // SPEC S9
  ensures o.sched_sb == (plan_type == "defined_benefit" && !is_multiemployer)
  // SPEC S10
  ensures o.sched_r == (plan_type == "defined_benefit" || plan_type == "defined_contribution")
  // SPEC S11
  ensures o.arithmetic_present == (o.is_large_plan && figures_valid)
  // SPEC S12
  ensures o.figures_incomplete == (o.is_large_plan && !figures_valid)
  // SPEC S13
  ensures o.expected_ending == round2(beginning + net_income - distributions)
  // SPEC S14
  ensures o.ties == (absR(o.expected_ending - ending) <= 0.01)
  // SPEC S15
  ensures o.tie_mismatch == (o.arithmetic_present && !o.ties)
  // SPEC S16
  ensures o.pye_invalid == !plan_year_end_valid
  // SPEC S17
  ensures o.error_count == b2i(o.pc_invalid) + b2i(o.figures_incomplete) + b2i(o.tie_mismatch) + b2i(o.pye_invalid)
  // SPEC S18
  ensures o.warning_count == 0
  // SPEC S19
  ensures o.compliant == (o.error_count == 0)
  // SPEC S20
  ensures o.applicable_deadline == (if !plan_year_end_valid then "" else (if extension_filed then extended_deadline else filing_deadline))
  // CANDIDATE S21
  ensures o.pc_invalid ==> !o.is_large_plan
{
  var large := pc_valid && participant_count >= 100;
  var pcBad := !pc_valid || participant_count < 0;
  var present := large && figures_valid;
  var exp := round2(beginning + net_income - distributions);
  var ties := absR(exp - ending) <= 0.01;
  var figBad := large && !figures_valid;
  var tieBad := present && !ties;
  var pyeBad := !plan_year_end_valid;
  var err := b2i(pcBad) + b2i(figBad) + b2i(tieBad) + b2i(pyeBad);
  ErrorNonneg(pcBad, figBad, tieBad, pyeBad);
  var app := if !plan_year_end_valid then "" else (if extension_filed then extended_deadline else filing_deadline);
  o := Out(large, pcBad, large, !large, large && svc_over_5000, large && has_pii,
           has_insurance, plan_type == "defined_benefit" && is_multiemployer,
           plan_type == "defined_benefit" && !is_multiemployer,
           plan_type == "defined_benefit" || plan_type == "defined_contribution",
           present, figBad, exp, ties, tieBad, pyeBad, err, 0, err == 0, app);
}

method AssertSpec(
  plan_type: seq<char>, is_multiemployer: bool, has_insurance: bool,
  svc_over_5000: bool, has_pii: bool, participant_count: int, pc_valid: bool,
  plan_year_end_valid: bool, extension_filed: bool,
  filing_deadline: seq<char>, extended_deadline: seq<char>,
  figures_valid: bool, beginning: real, net_income: real, distributions: real, ending: real
)
{
  var o := TwinCompute(plan_type, is_multiemployer, has_insurance, svc_over_5000, has_pii,
                       participant_count, pc_valid, plan_year_end_valid, extension_filed,
                       filing_deadline, extended_deadline,
                       figures_valid, beginning, net_income, distributions, ending);
  assert o.is_large_plan == (pc_valid && participant_count >= 100);
  assert o.pc_invalid == (!pc_valid || participant_count < 0);
  assert o.sched_h == o.is_large_plan;
  assert o.sched_i == !o.is_large_plan;
  assert o.sched_c == (o.is_large_plan && svc_over_5000);
  assert o.sched_g == (o.is_large_plan && has_pii);
  assert o.sched_a == has_insurance;
  assert o.sched_mb == (plan_type == "defined_benefit" && is_multiemployer);
  assert o.sched_sb == (plan_type == "defined_benefit" && !is_multiemployer);
  assert o.sched_r == (plan_type == "defined_benefit" || plan_type == "defined_contribution");
  assert o.arithmetic_present == (o.is_large_plan && figures_valid);
  assert o.figures_incomplete == (o.is_large_plan && !figures_valid);
  assert o.expected_ending == round2(beginning + net_income - distributions);
  assert o.ties == (absR(o.expected_ending - ending) <= 0.01);
  assert o.tie_mismatch == (o.arithmetic_present && !o.ties);
  assert o.pye_invalid == !plan_year_end_valid;
  assert o.error_count == b2i(o.pc_invalid) + b2i(o.figures_incomplete) + b2i(o.tie_mismatch) + b2i(o.pye_invalid);
  assert o.warning_count == 0;
  assert o.compliant == (o.error_count == 0);
  assert o.applicable_deadline == (if !plan_year_end_valid then "" else (if extension_filed then extended_deadline else filing_deadline));
  assert o.pc_invalid ==> !o.is_large_plan;
  Round2OfCents(103000000);
  AbsRNonneg(0.0);
  var fixture := TwinCompute("defined_benefit", false, true, true, true, 250, true, true, false,
                             "2026-07-31", "2026-10-15", true, 1000000.0, 50000.0, 20000.0, 1030000.0);
  assert fixture.is_large_plan == true;
  assert fixture.sched_h == true;
  assert fixture.sched_a == true;
  assert fixture.sched_sb == true;
  assert fixture.ties == true;
  assert fixture.error_count == 0;
  assert fixture.compliant == true;
  assert fixture.applicable_deadline == "2026-07-31";
}
