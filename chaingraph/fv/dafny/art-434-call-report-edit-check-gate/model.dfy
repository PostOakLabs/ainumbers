// Target: art-434-call-report-edit-check-gate
//
// Model of compute(pp) over exact reals: Dafny `real` is exact rational arithmetic.
// Money, ratios and tolerance are real; counters are int; strings are seq<char>.
// Math.round(v*100)/100 is modeled as floor(v*100 + 1/2)/100 (exact-real r2).
// Clause ids S1-S22 are AGREED; S23-S24 are CANDIDATE from pass B only.

function absR(v: real): real
{
  if v >= 0.0 then v else -v
}

function minR(a: real, b: real): real
{
  if a <= b then a else b
}

function maxR(a: real, b: real): real
{
  if a >= b then a else b
}

function {:opaque} round2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

datatype Out = Out(
  rc01: bool,
  rc02: bool,
  rc03: bool,
  rcr01: bool,
  rcr02: bool,
  rcr03: bool,
  rcr04: bool,
  rcr05: bool,
  meta01: bool,
  meta02: bool,
  check_count: int,
  fatal_failure_count: int,
  warning_failure_count: int,
  all_fatal_passed: bool,
  gate_status: seq<char>,
  entity_id: seq<char>,
  reporting_period: seq<char>,
  report_form: seq<char>,
  rounding_tolerance_usd: real
)

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma Round2Mono(a: real, b: real)
  requires a <= b
  ensures round2(a) <= round2(b)
{
  reveal round2();
  assert a * 100.0 + 0.5 <= b * 100.0 + 0.5;
  FloorMono(a * 100.0 + 0.5, b * 100.0 + 0.5);
}

lemma Round2Nonneg(x: real)
  requires x >= 0.0
  ensures round2(x) >= 0.0
{
  reveal round2();
  assert (x * 100.0 + 0.5).Floor >= 0;
}

lemma AbsRound2Mono(x: real, y: real)
  requires 0.0 <= x <= y
  ensures absR(round2(x)) <= absR(round2(y))
{
  Round2Mono(x, y);
  Round2Nonneg(x);
  Round2Nonneg(y);
}

method TwinCompute(
  has_rc_payload: bool,
  has_rcr_payload: bool,
  rc_entity_id: seq<char>,
  rcr_entity_id: seq<char>,
  rc_reporting_period: seq<char>,
  rcr_reporting_period: seq<char>,
  rounding_tolerance_usd: real,
  total_assets_usd: real,
  total_liabilities_usd: real,
  total_equity_capital_usd: real,
  cet1_capital_usd: real,
  tier1_capital_usd: real,
  total_capital_usd: real,
  total_rwa_usd: real,
  cet1_ratio_pct: real,
  total_capital_ratio_pct: real
) returns (o: Out)
  requires has_rc_payload && has_rcr_payload
  requires rounding_tolerance_usd >= 0.0
  requires cet1_ratio_pct >= 0.0 && total_capital_ratio_pct >= 0.0
  // SPEC S1
  ensures o.check_count == 10
  // SPEC S2
  ensures o.rc01 == (absR(round2(total_assets_usd - (total_liabilities_usd + total_equity_capital_usd))) <= rounding_tolerance_usd)
  // SPEC S3
  ensures o.rc02 == (total_assets_usd >= 0.0)
  // SPEC S4
  ensures o.rc03 == (total_equity_capital_usd >= 0.0)
  // SPEC S5
  ensures o.rcr01 == (cet1_capital_usd <= tier1_capital_usd + rounding_tolerance_usd)
  // SPEC S6
  ensures o.rcr02 == (tier1_capital_usd <= total_capital_usd + rounding_tolerance_usd)
  // SPEC S7
  ensures o.rcr03 == (total_rwa_usd > 0.0)
  // SPEC S8
  ensures o.rcr04 == (total_rwa_usd > 0.0 ==> absR(cet1_ratio_pct - cet1_capital_usd / total_rwa_usd) < 0.0005)
  // SPEC S9
  ensures o.rcr05 == (total_rwa_usd > 0.0 ==> absR(total_capital_ratio_pct - total_capital_usd / total_rwa_usd) < 0.0005)
  // SPEC S10
  ensures o.meta01 == (rc_entity_id == rcr_entity_id && has_rc_payload && rc_entity_id != "")
  // SPEC S11
  ensures o.meta02 == (rc_reporting_period == rcr_reporting_period && has_rc_payload && rc_reporting_period != "")
  // SPEC S12
  ensures o.fatal_failure_count == (if !o.rc01 then 1 else 0) + (if !o.rc02 then 1 else 0) + (if !o.rc03 then 1 else 0) + (if !o.rcr01 then 1 else 0) + (if !o.rcr02 then 1 else 0) + (if !o.rcr03 then 1 else 0) + (if !o.meta01 then 1 else 0) + (if !o.meta02 then 1 else 0)
  // SPEC S13
  ensures o.warning_failure_count == (if !o.rcr04 then 1 else 0) + (if !o.rcr05 then 1 else 0)
  // SPEC S14
  ensures o.all_fatal_passed == (o.fatal_failure_count == 0)
  // SPEC S15
  ensures o.gate_status == (if o.fatal_failure_count > 0 then "review_required" else "auto_pass")
  // SPEC S16
  ensures o.entity_id == (if rc_entity_id != "" then rc_entity_id else rcr_entity_id)
  // SPEC S17
  ensures o.reporting_period == (if rc_reporting_period != "" then rc_reporting_period else rcr_reporting_period)
  // SPEC S18
  ensures o.report_form == "FFIEC 031"
  // SPEC S19
  ensures o.rounding_tolerance_usd == rounding_tolerance_usd
  // SPEC S20
  ensures o.fatal_failure_count + o.warning_failure_count <= o.check_count
  // SPEC S21
  ensures !o.all_fatal_passed ==> o.gate_status == "review_required"
  // SPEC S22
  ensures !o.rc01 ==> !o.all_fatal_passed
  // CANDIDATE S23
  ensures o.gate_status == "auto_pass" || o.gate_status == "review_required"
  // CANDIDATE S24
  ensures o.rounding_tolerance_usd >= 0.0
{
  var c01: bool := absR(round2(total_assets_usd - (total_liabilities_usd + total_equity_capital_usd))) <= rounding_tolerance_usd;
  var c02: bool := total_assets_usd >= 0.0;
  var c03: bool := total_equity_capital_usd >= 0.0;
  var c04: bool := cet1_capital_usd <= tier1_capital_usd + rounding_tolerance_usd;
  var c05: bool := tier1_capital_usd <= total_capital_usd + rounding_tolerance_usd;
  var c06: bool := total_rwa_usd > 0.0;
  var c07: bool := total_rwa_usd > 0.0 ==> absR(cet1_ratio_pct - cet1_capital_usd / total_rwa_usd) < 0.0005;
  var c08: bool := total_rwa_usd > 0.0 ==> absR(total_capital_ratio_pct - total_capital_usd / total_rwa_usd) < 0.0005;
  var c09: bool := rc_entity_id == rcr_entity_id && has_rc_payload && rc_entity_id != "";
  var c10: bool := rc_reporting_period == rcr_reporting_period && has_rc_payload && rc_reporting_period != "";
  var fatal: int := (if !c01 then 1 else 0) + (if !c02 then 1 else 0) + (if !c03 then 1 else 0) + (if !c04 then 1 else 0) + (if !c05 then 1 else 0) + (if !c06 then 1 else 0) + (if !c09 then 1 else 0) + (if !c10 then 1 else 0);
  var warn: int := (if !c07 then 1 else 0) + (if !c08 then 1 else 0);
  var allFatal: bool := fatal == 0;
  var gs: seq<char> := if fatal > 0 then "review_required" else "auto_pass";
  var eid: seq<char> := if rc_entity_id != "" then rc_entity_id else rcr_entity_id;
  var per: seq<char> := if rc_reporting_period != "" then rc_reporting_period else rcr_reporting_period;
  o := Out(c01, c02, c03, c04, c05, c06, c07, c08, c09, c10, 10, fatal, warn, allFatal, gs, eid, per, "FFIEC 031", rounding_tolerance_usd);
}

method AssertCheckClauses(
  has_rc_payload: bool,
  has_rcr_payload: bool,
  rc_entity_id: seq<char>,
  rcr_entity_id: seq<char>,
  rc_reporting_period: seq<char>,
  rcr_reporting_period: seq<char>,
  rounding_tolerance_usd: real,
  total_assets_usd: real,
  total_liabilities_usd: real,
  total_equity_capital_usd: real,
  cet1_capital_usd: real,
  tier1_capital_usd: real,
  total_capital_usd: real,
  total_rwa_usd: real,
  cet1_ratio_pct: real,
  total_capital_ratio_pct: real
)
  requires has_rc_payload && has_rcr_payload
  requires rounding_tolerance_usd >= 0.0
  requires cet1_ratio_pct >= 0.0 && total_capital_ratio_pct >= 0.0
{
  var o := TwinCompute(has_rc_payload, has_rcr_payload, rc_entity_id, rcr_entity_id, rc_reporting_period, rcr_reporting_period, rounding_tolerance_usd, total_assets_usd, total_liabilities_usd, total_equity_capital_usd, cet1_capital_usd, tier1_capital_usd, total_capital_usd, total_rwa_usd, cet1_ratio_pct, total_capital_ratio_pct);
  assert o.check_count == 10;
  assert o.rc01 == (absR(round2(total_assets_usd - (total_liabilities_usd + total_equity_capital_usd))) <= rounding_tolerance_usd);
  assert o.rc02 == (total_assets_usd >= 0.0);
  assert o.rc03 == (total_equity_capital_usd >= 0.0);
  assert o.rcr01 == (cet1_capital_usd <= tier1_capital_usd + rounding_tolerance_usd);
  assert o.rcr02 == (tier1_capital_usd <= total_capital_usd + rounding_tolerance_usd);
  assert o.rcr03 == (total_rwa_usd > 0.0);
  assert o.rcr04 == (total_rwa_usd > 0.0 ==> absR(cet1_ratio_pct - cet1_capital_usd / total_rwa_usd) < 0.0005);
  assert o.rcr05 == (total_rwa_usd > 0.0 ==> absR(total_capital_ratio_pct - total_capital_usd / total_rwa_usd) < 0.0005);
  assert o.meta01 == (rc_entity_id == rcr_entity_id && has_rc_payload && rc_entity_id != "");
  assert o.meta02 == (rc_reporting_period == rcr_reporting_period && has_rc_payload && rc_reporting_period != "");
  assert o.fatal_failure_count == (if !o.rc01 then 1 else 0) + (if !o.rc02 then 1 else 0) + (if !o.rc03 then 1 else 0) + (if !o.rcr01 then 1 else 0) + (if !o.rcr02 then 1 else 0) + (if !o.rcr03 then 1 else 0) + (if !o.meta01 then 1 else 0) + (if !o.meta02 then 1 else 0);
  assert o.warning_failure_count == (if !o.rcr04 then 1 else 0) + (if !o.rcr05 then 1 else 0);
}

method AssertGateClauses(
  has_rc_payload: bool,
  has_rcr_payload: bool,
  rc_entity_id: seq<char>,
  rcr_entity_id: seq<char>,
  rc_reporting_period: seq<char>,
  rcr_reporting_period: seq<char>,
  rounding_tolerance_usd: real,
  total_assets_usd: real,
  total_liabilities_usd: real,
  total_equity_capital_usd: real,
  cet1_capital_usd: real,
  tier1_capital_usd: real,
  total_capital_usd: real,
  total_rwa_usd: real,
  cet1_ratio_pct: real,
  total_capital_ratio_pct: real
)
  requires has_rc_payload && has_rcr_payload
  requires rounding_tolerance_usd >= 0.0
  requires cet1_ratio_pct >= 0.0 && total_capital_ratio_pct >= 0.0
{
  var o := TwinCompute(has_rc_payload, has_rcr_payload, rc_entity_id, rcr_entity_id, rc_reporting_period, rcr_reporting_period, rounding_tolerance_usd, total_assets_usd, total_liabilities_usd, total_equity_capital_usd, cet1_capital_usd, tier1_capital_usd, total_capital_usd, total_rwa_usd, cet1_ratio_pct, total_capital_ratio_pct);
  assert o.all_fatal_passed == (o.fatal_failure_count == 0);
  assert o.gate_status == (if o.fatal_failure_count > 0 then "review_required" else "auto_pass");
  assert o.entity_id == (if rc_entity_id != "" then rc_entity_id else rcr_entity_id);
  assert o.reporting_period == (if rc_reporting_period != "" then rc_reporting_period else rcr_reporting_period);
  assert o.report_form == "FFIEC 031";
  assert o.rounding_tolerance_usd == rounding_tolerance_usd;
  assert o.fatal_failure_count + o.warning_failure_count <= o.check_count;
  assert !o.all_fatal_passed ==> o.gate_status == "review_required";
  assert !o.rc01 ==> !o.all_fatal_passed;
  assert o.gate_status == "auto_pass" || o.gate_status == "review_required";
  assert o.rounding_tolerance_usd >= 0.0;
}

lemma Round2ToleranceWitness(d: real, t: real)
  requires 0.0 <= d
  requires absR(round2(d)) <= t
  ensures absR(round2(0.0)) <= absR(round2(d))
{
  AbsRound2Mono(0.0, d);
  reveal round2();
}
