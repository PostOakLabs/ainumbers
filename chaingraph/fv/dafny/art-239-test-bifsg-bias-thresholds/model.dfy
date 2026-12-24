// Model of the Colorado proxy bias threshold test: two prongs (approval-rate and premium)
// are decided from caller-supplied aggregate regression outputs, shown figures are rounded,
// and the action list follows the flags. Numbers are exact rationals. Text or list values in
// numeric fields, and non-text model types other than false-like values and true, are outside
// the modelled domain.

datatype J = JU | JN | JB(b: bool) | JNum(x: real) | JNaN | JInf | JS(s: seq<char>) | JA | JO

const EmptyDeadline: seq<char> := "December 1 each year"
const EmptyAnchor: seq<char> := "Anchor the test result hash at anchor.ainumbers.co/mcp using anchor_hash. The timestamp IS the annual attestation evidence."
const EmptyPii: seq<char> := "Inputs are AGGREGATE regression outputs only. No individual applicant data, proxy scores, demographic identifiers, or personal information. Zero PII by construction."
const EmptyBasis: seq<char> := "Colorado SB 21-169 (signed 2021-07-06); Colorado Reg. 10-1-1 (effective 2023-11-14)"
const FullDeadline: seq<char> := "December 1 each year (Colorado SB 21-169 / Reg. 10-1-1)"
const FullAnchor: seq<char> := "Anchor the execution_hash at anchor.ainumbers.co/mcp using anchor_hash. The RFC 3161 timestamp IS the annual attestation evidence. One anchor per year, before November 30."
const FullPii: seq<char> := "Inputs are AGGREGATE regression outputs only (p-value, marginal effect %, premium delta). No individual applicant data, proxy scores, demographic identifiers, or personal information enters this kernel. Zero PII by construction."
const FullBasis: seq<char> := "Colorado SB 21-169 (signed 2021-07-06); Colorado Reg. 10-1-1 (effective 2023-11-14, Colorado Division of Insurance, Market Regulation Branch)"
const TableVersion: seq<char> := "CO-SB21169-REG10-1-1-2023"
const TableSource: seq<char> := "Colorado SB 21-169 §3; Colorado Code of Regulations Title 3, Article 4, Part 10-1-1 (effective 2023-11-14)"
const NowApprovalPlan: seq<char> := "Approval-rate bias detected (p < 0.05 AND marginal effect >= 5pp). Document remediation plan per Colorado Reg. 10-1-1 §[6]."
const NowApprovalReview: seq<char> := "Review and update BIFSG proxy variable handling in model pipeline."
const NowPremium: seq<char> := "Premium-rate bias detected (>= 5% above average per $1,000 face). Review pricing model for protected-characteristic proxy effects."
const NowNotify: seq<char> := "Notify Colorado Division of Insurance of material bias finding per SB 21-169 §3."
const NowAnchor: seq<char> := "Anchor this test result at anchor.ainumbers.co/mcp (anchor_hash) before December 1 to constitute annual attestation evidence."

datatype Out = Out(
  empty: bool, test_result: seq<char>, bias_detected: bool,
  p_value: real, p_value_threshold: real, p_value_significant: bool,
  marginal_effect_pct: real, marginal_effect_threshold_pp: real, marginal_effect_flag: bool,
  premium_pct: real, premium_threshold_pct: real, premium_flag: bool,
  remediation_required: bool, test_context: seq<char>, model_type: seq<char>,
  has_year: bool, attestation_year: int, do_now: seq<seq<char>>)

// Number(v) with a default for results that are not finite.
function SafeNum(v: J, d: real): real
{
  match v
  case JU => d
  case JN => 0.0
  case JB(b) => if b then 1.0 else 0.0
  case JNum(x) => x
  case JNaN => d
  case JInf => d
  case JS(_) => d
  case JA => d
  case JO => d
}

function Abs(x: real): real { if x < 0.0 then -x else x }
function Clamp01(x: real): real { if x < 0.0 then 0.0 else if x > 1.0 then 1.0 else x }
function Round2(v: real): real { ((v * 100.0 + 0.5).Floor as real) / 100.0 }
function Round6(v: real): real { ((v * 1000000.0 + 0.5).Floor as real) / 1000000.0 }

predicate Truthy(v: J)
{
  match v
  case JU => false
  case JN => false
  case JB(b) => b
  case JNum(x) => x != 0.0
  case JNaN => false
  case JInf => true
  case JS(s) => s != []
  case JA => true
  case JO => true
}

function ModelName(v: J): seq<char>
{
  if !Truthy(v) then "unknown"
  else if v.JS? then (if |v.s| <= 64 then v.s else v.s[..64])
  else "true"
}

predicate Coerced(v: J) { v.JS? || v.JA? || v.JO? }

predicate InDomain(pv: J, eff: J, prem: J, year: J, mt: J)
{
  !Coerced(pv) && !Coerced(eff) && !Coerced(prem) && !Coerced(year) &&
  (!Truthy(mt) || mt == JB(true) || (mt.JS? && forall i :: 0 <= i < |mt.s| ==> mt.s[i] as int < 65536))
}

lemma RoundNonNegative(v: real)
  requires v >= 0.0
  ensures Round2(v) >= 0.0
{
}

lemma ClampInRange(x: real)
  ensures 0.0 <= Clamp01(x) <= 1.0
{
}

method TwinCompute(pv: J, eff: J, prem: J, ctx: J, mt: J, year: J) returns (o: Out)
  ensures o.empty == (pv.JU? && eff.JU?)
  ensures o.p_value == (if o.empty then 1.0 else Round6(Clamp01(SafeNum(pv, 1.0))))
  ensures o.p_value_significant == (!o.empty && Clamp01(SafeNum(pv, 1.0)) < 0.05)
  ensures o.marginal_effect_pct == (if o.empty then 0.0 else Round2(Abs(SafeNum(eff, 0.0))))
  ensures o.marginal_effect_flag == (!o.empty && Abs(SafeNum(eff, 0.0)) >= 5.0)
  ensures o.premium_pct == (if o.empty then 0.0 else Round2(Abs(SafeNum(prem, 0.0))))
  ensures o.premium_flag == (!o.empty && Abs(SafeNum(prem, 0.0)) >= 5.0)
  ensures o.bias_detected == ((o.p_value_significant && o.marginal_effect_flag) || o.premium_flag)
  ensures o.remediation_required == o.bias_detected
  ensures o.test_result == (if o.empty then "EMPTY_INPUT" else if o.bias_detected then "BIAS_DETECTED_REMEDIATION_REQUIRED" else "PASS")
  ensures o.test_context == (if ctx.JS? && ctx.s == "insurance_premium" then "insurance_premium" else "approval_rate")
  ensures o.model_type == ModelName(mt)
  ensures o.has_year == (!o.empty && (SafeNum(year, 0.0) + 0.5).Floor != 0)
  ensures o.attestation_year == (if o.has_year then (SafeNum(year, 0.0) + 0.5).Floor else 0)
  ensures o.do_now == (if o.empty then [] else (if o.p_value_significant && o.marginal_effect_flag then [NowApprovalPlan, NowApprovalReview] else []) + (if o.premium_flag then [NowPremium] else []) + (if o.bias_detected then [NowNotify] else []) + [NowAnchor])
  ensures o.p_value_threshold == 0.05 && o.marginal_effect_threshold_pp == 5.0 && o.premium_threshold_pct == 5.0
{
  var empty := pv.JU? && eff.JU?;
  var p := Clamp01(SafeNum(pv, 1.0));
  var e := Abs(SafeNum(eff, 0.0));
  var m := Abs(SafeNum(prem, 0.0));
  var sig := !empty && p < 0.05;
  var effFlag := !empty && e >= 5.0;
  var premFlag := !empty && m >= 5.0;
  var approval := sig && effFlag;
  var bias := approval || premFlag;
  var y := (SafeNum(year, 0.0) + 0.5).Floor;
  var hasYear := !empty && y != 0;
  var actions: seq<seq<char>> := [];
  if !empty {
    if approval { actions := actions + [NowApprovalPlan, NowApprovalReview]; }
    if premFlag { actions := actions + [NowPremium]; }
    if bias { actions := actions + [NowNotify]; }
    actions := actions + [NowAnchor];
  }
  var result := "PASS";
  if empty { result := "EMPTY_INPUT"; } else if bias { result := "BIAS_DETECTED_REMEDIATION_REQUIRED"; }
  var context := "approval_rate";
  if ctx.JS? && ctx.s == "insurance_premium" { context := "insurance_premium"; }
  var shownP := 1.0;
  var shownE := 0.0;
  var shownM := 0.0;
  if !empty { shownP := Round6(p); shownE := Round2(e); shownM := Round2(m); }
  o := Out(empty, result, bias, shownP, 0.05, sig, shownE, 5.0, effFlag, shownM, 5.0, premFlag,
           bias, context, ModelName(mt), hasYear, if hasYear then y else 0, actions);
}

method TwinComputeFull(pv: J, eff: J, prem: J, ctx: J, mt: J, year: J) returns (o: Out)
{
  o := TwinCompute(pv, eff, prem, ctx, mt, year);
}

method AssertSpec(pv: J, eff: J, prem: J, ctx: J, mt: J, year: J)
{
  var o := TwinCompute(pv, eff, prem, ctx, mt, year);
  assert o.empty == (pv.JU? && eff.JU?);
  assert o.p_value == (if o.empty then 1.0 else Round6(Clamp01(SafeNum(pv, 1.0))));
  assert o.p_value_significant == (!o.empty && Clamp01(SafeNum(pv, 1.0)) < 0.05);
  assert o.marginal_effect_pct == (if o.empty then 0.0 else Round2(Abs(SafeNum(eff, 0.0))));
  assert o.marginal_effect_flag == (!o.empty && Abs(SafeNum(eff, 0.0)) >= 5.0);
  assert o.premium_pct == (if o.empty then 0.0 else Round2(Abs(SafeNum(prem, 0.0))));
  assert o.premium_flag == (!o.empty && Abs(SafeNum(prem, 0.0)) >= 5.0);
  assert o.bias_detected == ((o.p_value_significant && o.marginal_effect_flag) || o.premium_flag);
  assert o.remediation_required == o.bias_detected;
  assert o.test_result == (if o.empty then "EMPTY_INPUT" else if o.bias_detected then "BIAS_DETECTED_REMEDIATION_REQUIRED" else "PASS");
  assert o.test_context == (if ctx.JS? && ctx.s == "insurance_premium" then "insurance_premium" else "approval_rate");
  assert o.model_type == ModelName(mt);
  assert o.has_year == (!o.empty && (SafeNum(year, 0.0) + 0.5).Floor != 0);
  assert o.attestation_year == (if o.has_year then (SafeNum(year, 0.0) + 0.5).Floor else 0);
  assert o.do_now == (if o.empty then [] else (if o.p_value_significant && o.marginal_effect_flag then [NowApprovalPlan, NowApprovalReview] else []) + (if o.premium_flag then [NowPremium] else []) + (if o.bias_detected then [NowNotify] else []) + [NowAnchor]);
  assert o.p_value_threshold == 0.05 && o.marginal_effect_threshold_pp == 5.0 && o.premium_threshold_pct == 5.0;
}
