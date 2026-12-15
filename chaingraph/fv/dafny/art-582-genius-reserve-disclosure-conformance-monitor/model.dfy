// Target: art-582-genius-reserve-disclosure-conformance-monitor
// Dafny model. Model of compute(pp)'s verdict decisions over exact
// reals, ints and seq<char>. NO float types anywhere.
// The driver resolves Number parsing, toFixed rounding, ISO date arithmetic
// and the informational on-chain numeric comparison. Dafny decides the two
// requirement verdicts, the overall determination and the nullable echoes.

datatype OptReal = NoReal | RealVal(v: real)
datatype OptInt = NoInt | IntVal(n: int)
datatype OptBool = NoBool | BoolVal(b: bool)

function coverageVerdictFor(tokens_positive: bool, ratio_at_least_one: bool): seq<char>
{
  if !tokens_positive then "INDETERMINATE"
  else if ratio_at_least_one then "MET"
  else "NOT_MET"
}

function attestationVerdictFor(
  present: bool, dates_available: bool, days_present: bool,
  days_after: int, examiner_registered: bool, window_days: int
): seq<char>
{
  if !present then "NOT_MET"
  else if !dates_available || !days_present || days_after < 0 then "INDETERMINATE"
  else if !examiner_registered || days_after > window_days then "NOT_MET"
  else "MET"
}

function overallFor(a: seq<char>, b: seq<char>): seq<char>
{
  if a == "NOT_MET" || b == "NOT_MET" then "NOT_MET"
  else if a == "INDETERMINATE" || b == "INDETERMINATE" then "INDETERMINATE"
  else "MET"
}

datatype Out = Out(
  coverage_verdict: seq<char>,
  attestation_verdict: seq<char>,
  overall: seq<char>,
  coverage_ratio_pct: OptReal,
  reserves: real,
  liabilities: real,
  shortfall: OptReal,
  attestation_present: bool,
  days_after_period_end: OptInt,
  examiner_registered: bool,
  window_days: int,
  onchain_match: OptBool,
  onchain_delta: OptReal,
  report_period: seq<char>
)

lemma VerdictHelpers()
  ensures coverageVerdictFor(false, false) == "INDETERMINATE"
  ensures coverageVerdictFor(true, true) == "MET"
  ensures coverageVerdictFor(true, false) == "NOT_MET"
  ensures attestationVerdictFor(false, true, true, 0, true, 30) == "NOT_MET"
  ensures attestationVerdictFor(true, false, false, 0, true, 30) == "INDETERMINATE"
  ensures attestationVerdictFor(true, true, false, 0, true, 30) == "INDETERMINATE"
  ensures attestationVerdictFor(true, true, true, -1, true, 30) == "INDETERMINATE"
  ensures attestationVerdictFor(true, true, true, 31, false, 30) == "NOT_MET"
  ensures attestationVerdictFor(true, true, true, 31, true, 30) == "NOT_MET"
  ensures attestationVerdictFor(true, true, true, 15, true, 30) == "MET"
  ensures overallFor("NOT_MET", "MET") == "NOT_MET"
  ensures overallFor("INDETERMINATE", "MET") == "INDETERMINATE"
  ensures overallFor("MET", "MET") == "MET"
{
}

method TwinCompute(
  report_period: seq<char>,
  tokens_positive: bool,
  ratio_at_least_one: bool,
  reserves: real,
  liabilities: real,
  coverage_ratio_present: bool,
  coverage_ratio_pct: real,
  shortfall_present: bool,
  shortfall: real,
  attestation_present: bool,
  dates_available: bool,
  days_after_present: bool,
  days_after: int,
  examiner_registered: bool,
  window_days: int,
  onchain_match_present: bool,
  onchain_match: bool,
  onchain_delta_present: bool,
  onchain_delta: real
) returns (o: Out)
  requires window_days >= 0
  // SPEC S1
  ensures o.coverage_verdict == coverageVerdictFor(tokens_positive, ratio_at_least_one)
  // SPEC S2
  ensures o.attestation_verdict == attestationVerdictFor(attestation_present, dates_available, days_after_present, days_after, examiner_registered, window_days)
  // SPEC S3
  ensures o.overall == overallFor(o.coverage_verdict, o.attestation_verdict)
  // SPEC S4
  ensures o.coverage_ratio_pct == (if coverage_ratio_present then RealVal(coverage_ratio_pct) else NoReal)
  // SPEC S5
  ensures o.reserves == reserves
  // SPEC S6
  ensures o.liabilities == liabilities
  // SPEC S7
  ensures o.shortfall == (if shortfall_present then RealVal(shortfall) else NoReal)
  // SPEC S8
  ensures o.days_after_period_end == (if days_after_present then IntVal(days_after) else NoInt)
  // SPEC S9
  ensures o.onchain_match == (if onchain_match_present then BoolVal(onchain_match) else NoBool)
  // SPEC S10
  ensures o.onchain_delta == (if onchain_delta_present then RealVal(onchain_delta) else NoReal)
  // SPEC S11
  ensures o.window_days == window_days
  // SPEC S12
  ensures o.report_period == report_period
  // CANDIDATE S13
  ensures o.overall == "NOT_MET" ==> (o.coverage_verdict == "NOT_MET" || o.attestation_verdict == "NOT_MET")
{
  var cv := coverageVerdictFor(tokens_positive, ratio_at_least_one);
  var av := attestationVerdictFor(attestation_present, dates_available, days_after_present, days_after, examiner_registered, window_days);
  var ov := overallFor(cv, av);
  var ratio: OptReal := if coverage_ratio_present then RealVal(coverage_ratio_pct) else NoReal;
  var sf: OptReal := if shortfall_present then RealVal(shortfall) else NoReal;
  var days: OptInt := if days_after_present then IntVal(days_after) else NoInt;
  var om: OptBool := if onchain_match_present then BoolVal(onchain_match) else NoBool;
  var od: OptReal := if onchain_delta_present then RealVal(onchain_delta) else NoReal;
  VerdictHelpers();
  o := Out(cv, av, ov, ratio, reserves, liabilities, sf, attestation_present,
           days, examiner_registered, window_days, om, od, report_period);
}

method AssertSpec(
  report_period: seq<char>,
  tokens_positive: bool,
  ratio_at_least_one: bool,
  reserves: real,
  liabilities: real,
  coverage_ratio_present: bool,
  coverage_ratio_pct: real,
  shortfall_present: bool,
  shortfall: real,
  attestation_present: bool,
  dates_available: bool,
  days_after_present: bool,
  days_after: int,
  examiner_registered: bool,
  window_days: int,
  onchain_match_present: bool,
  onchain_match: bool,
  onchain_delta_present: bool,
  onchain_delta: real
)
  requires window_days >= 0
{
  var o := TwinCompute(report_period, tokens_positive, ratio_at_least_one,
                       reserves, liabilities, coverage_ratio_present,
                       coverage_ratio_pct, shortfall_present, shortfall,
                       attestation_present, dates_available, days_after_present,
                       days_after, examiner_registered, window_days,
                       onchain_match_present, onchain_match,
                       onchain_delta_present, onchain_delta);
  assert o.coverage_verdict == coverageVerdictFor(tokens_positive, ratio_at_least_one);
  assert o.attestation_verdict == attestationVerdictFor(attestation_present, dates_available, days_after_present, days_after, examiner_registered, window_days);
  assert o.overall == overallFor(o.coverage_verdict, o.attestation_verdict);
  assert o.coverage_ratio_pct == (if coverage_ratio_present then RealVal(coverage_ratio_pct) else NoReal);
  assert o.reserves == reserves;
  assert o.liabilities == liabilities;
  assert o.shortfall == (if shortfall_present then RealVal(shortfall) else NoReal);
  assert o.days_after_period_end == (if days_after_present then IntVal(days_after) else NoInt);
  assert o.onchain_match == (if onchain_match_present then BoolVal(onchain_match) else NoBool);
  assert o.onchain_delta == (if onchain_delta_present then RealVal(onchain_delta) else NoReal);
  assert o.window_days == window_days;
  assert o.report_period == report_period;
  assert o.overall == "NOT_MET" ==> (o.coverage_verdict == "NOT_MET" || o.attestation_verdict == "NOT_MET");
}
