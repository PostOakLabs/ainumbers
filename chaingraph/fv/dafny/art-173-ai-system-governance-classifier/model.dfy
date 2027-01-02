// Model of compute(pp) for the AI system governance classifier: EU AI Act tier,
// NIST AI RMF profile, ISO/IEC 42001 control set and GPAI obligations.
// The model receives each raw field tagged: a string, the boolean true, or any
// other value. A null "system" value is flagged out of domain (compute() throws).

datatype Slot = SStr(s: seq<char>) | STrue | SOther

predicate IsStr(v: Slot) { v.SStr? }

function Text(v: Slot): seq<char> { if v.SStr? then v.s else "" }

datatype Out = Out(
  eu_ai_act_tier: seq<char>,
  nist_rmf_profile: seq<char>,
  iso42001_control_set: seq<char>,
  gpai_obligations_applies: bool,
  gpai_obligations_systemic_risk: bool,
  use_case: seq<char>,
  use_case_is_string: bool,
  deployment_context: seq<char>,
  deployment_context_is_string: bool,
  out_of_domain: bool
)

predicate ProhibitedCase(
  processes_biometrics: bool,
  is_emotion_recognition: bool,
  deployment_context_is_string: bool,
  deployment_context: seq<char>
)
{
  (processes_biometrics && deployment_context_is_string && deployment_context == "public_space_law_enforcement") ||
  (is_emotion_recognition && deployment_context_is_string && (deployment_context == "workplace" || deployment_context == "education"))
}

predicate HighRiskContext(deployment_context: seq<char>)
{
  deployment_context == "employment" || deployment_context == "credit" ||
  deployment_context == "education" || deployment_context == "medical" ||
  deployment_context == "law_enforcement" || deployment_context == "migration" ||
  deployment_context == "justice"
}

predicate HighRiskCase(
  affects_critical_infrastructure: bool,
  deployment_context_is_string: bool,
  deployment_context: seq<char>
)
{
  affects_critical_infrastructure || (deployment_context_is_string && HighRiskContext(deployment_context))
}


predicate IsNistBasic(profile: seq<char>)
{
  profile == "T1_basic"
}

predicate IsIsoLight(control_set: seq<char>)
{
  control_set == "light"
}

lemma TierLiteralDistinct()
  ensures "prohibited" != "high_risk"
  ensures "high_risk" != "limited_risk"
  ensures "limited_risk" != "minimal_risk"
{
}

lemma GpaiFlagImplication(is_gpai: bool, has_systemic_risk: bool)
  ensures (is_gpai && has_systemic_risk) ==> is_gpai
{
}

method TwinCompute(
  systemIsNull: bool,
  ucv: Slot,
  dcv: Slot,
  gpaiv: Slot,
  riskv: Slot,
  autov: Slot,
  biov: Slot,
  infrav: Slot,
  emov: Slot
) returns (o: Out)
  // SPEC S1
  ensures o.eu_ai_act_tier == "prohibited" <==> ProhibitedCase((biov == STrue), (emov == STrue), IsStr(dcv), Text(dcv))
  // SPEC S2
  ensures (!ProhibitedCase((biov == STrue), (emov == STrue), IsStr(dcv), Text(dcv)) && HighRiskCase((infrav == STrue), IsStr(dcv), Text(dcv))) <==> o.eu_ai_act_tier == "high_risk"
  // SPEC S3
  ensures o.eu_ai_act_tier == "limited_risk" <==> (!ProhibitedCase((biov == STrue), (emov == STrue), IsStr(dcv), Text(dcv)) && !HighRiskCase((infrav == STrue), IsStr(dcv), Text(dcv)) && (autov == STrue))
  // SPEC S4
  ensures o.eu_ai_act_tier == "minimal_risk" <==> (!ProhibitedCase((biov == STrue), (emov == STrue), IsStr(dcv), Text(dcv)) && !HighRiskCase((infrav == STrue), IsStr(dcv), Text(dcv)) && !(autov == STrue))
  // SPEC S5
  ensures o.eu_ai_act_tier == "prohibited" || o.eu_ai_act_tier == "high_risk" || o.eu_ai_act_tier == "limited_risk" || o.eu_ai_act_tier == "minimal_risk"
  // SPEC S6
  ensures o.nist_rmf_profile == "T3_enhanced" <==> (o.eu_ai_act_tier == "prohibited" || o.eu_ai_act_tier == "high_risk")
  // SPEC S7
  ensures o.nist_rmf_profile == "T2_standard" <==> o.eu_ai_act_tier == "limited_risk"
  // SPEC S8
  ensures IsNistBasic(o.nist_rmf_profile) <==> o.eu_ai_act_tier == "minimal_risk"
  // SPEC S9
  ensures o.iso42001_control_set == "enhanced" <==> (o.eu_ai_act_tier == "prohibited" || o.eu_ai_act_tier == "high_risk")
  // SPEC S10
  ensures o.iso42001_control_set == "standard" <==> o.eu_ai_act_tier == "limited_risk"
  // SPEC S11
  ensures IsIsoLight(o.iso42001_control_set) <==> o.eu_ai_act_tier == "minimal_risk"
  // SPEC S12
  ensures o.gpai_obligations_applies == (gpaiv == STrue)
  // SPEC S13
  ensures o.gpai_obligations_systemic_risk == ((gpaiv == STrue) && (riskv == STrue))
  // SPEC S14
  ensures o.gpai_obligations_systemic_risk ==> o.gpai_obligations_applies
  // SPEC S18
  ensures o.use_case_is_string == IsStr(ucv) && (!IsStr(ucv) || o.use_case == Text(ucv))
  // SPEC S19
  ensures o.deployment_context_is_string == IsStr(dcv) && (!IsStr(dcv) || o.deployment_context == Text(dcv))
{
  var use_case_is_string := IsStr(ucv);
  var use_case := Text(ucv);
  var deployment_context_is_string := IsStr(dcv);
  var deployment_context := Text(dcv);
  var is_gpai := gpaiv == STrue;
  var has_systemic_risk := riskv == STrue;
  var is_autonomous := autov == STrue;
  var processes_biometrics := biov == STrue;
  var affects_critical_infrastructure := infrav == STrue;
  var is_emotion_recognition := emov == STrue;
  var prohibited := ProhibitedCase(processes_biometrics, is_emotion_recognition, deployment_context_is_string, deployment_context);
  var highRisk := HighRiskCase(affects_critical_infrastructure, deployment_context_is_string, deployment_context);
  var eu: seq<char> := "minimal_risk";
  if prohibited {
    eu := "prohibited";
  } else if highRisk {
    eu := "high_risk";
  } else if is_autonomous {
    eu := "limited_risk";
  }
  var nist: seq<char> := "T1_basic";
  var iso: seq<char> := "light";
  if eu == "prohibited" || eu == "high_risk" {
    nist := "T3_enhanced";
    iso := "enhanced";
  } else if eu == "limited_risk" {
    nist := "T2_standard";
    iso := "standard";
  }
  o := Out(eu, nist, iso, is_gpai, is_gpai && has_systemic_risk, use_case, use_case_is_string, deployment_context, deployment_context_is_string, systemIsNull);
}

method TwinComputeFull(systemIsNull: bool, ucv: Slot, dcv: Slot, gpaiv: Slot, riskv: Slot, autov: Slot, biov: Slot, infrav: Slot, emov: Slot) returns (o: Out)
{
  o := TwinCompute(systemIsNull, ucv, dcv, gpaiv, riskv, autov, biov, infrav, emov);
}

method AssertSpec(systemIsNull: bool, ucv: Slot, dcv: Slot, gpaiv: Slot, riskv: Slot, autov: Slot, biov: Slot, infrav: Slot, emov: Slot)
{
  var o := TwinCompute(systemIsNull, ucv, dcv, gpaiv, riskv, autov, biov, infrav, emov);
  assert o.eu_ai_act_tier == "prohibited" <==> ProhibitedCase((biov == STrue), (emov == STrue), IsStr(dcv), Text(dcv));
  assert (!ProhibitedCase((biov == STrue), (emov == STrue), IsStr(dcv), Text(dcv)) && HighRiskCase((infrav == STrue), IsStr(dcv), Text(dcv))) <==> o.eu_ai_act_tier == "high_risk";
  assert o.eu_ai_act_tier == "limited_risk" <==> (!ProhibitedCase((biov == STrue), (emov == STrue), IsStr(dcv), Text(dcv)) && !HighRiskCase((infrav == STrue), IsStr(dcv), Text(dcv)) && (autov == STrue));
  assert o.eu_ai_act_tier == "minimal_risk" <==> (!ProhibitedCase((biov == STrue), (emov == STrue), IsStr(dcv), Text(dcv)) && !HighRiskCase((infrav == STrue), IsStr(dcv), Text(dcv)) && !(autov == STrue));
  assert o.eu_ai_act_tier == "prohibited" || o.eu_ai_act_tier == "high_risk" || o.eu_ai_act_tier == "limited_risk" || o.eu_ai_act_tier == "minimal_risk";
  assert o.nist_rmf_profile == "T3_enhanced" <==> (o.eu_ai_act_tier == "prohibited" || o.eu_ai_act_tier == "high_risk");
  assert o.nist_rmf_profile == "T2_standard" <==> o.eu_ai_act_tier == "limited_risk";
  assert IsNistBasic(o.nist_rmf_profile) <==> o.eu_ai_act_tier == "minimal_risk";
  assert o.iso42001_control_set == "enhanced" <==> (o.eu_ai_act_tier == "prohibited" || o.eu_ai_act_tier == "high_risk");
  assert o.iso42001_control_set == "standard" <==> o.eu_ai_act_tier == "limited_risk";
  assert IsIsoLight(o.iso42001_control_set) <==> o.eu_ai_act_tier == "minimal_risk";
  assert o.gpai_obligations_applies == (gpaiv == STrue);
  assert o.gpai_obligations_systemic_risk == ((gpaiv == STrue) && (riskv == STrue));
  assert o.gpai_obligations_systemic_risk ==> o.gpai_obligations_applies;
  assert o.use_case_is_string == IsStr(ucv) && (!IsStr(ucv) || o.use_case == Text(ucv));
  assert o.deployment_context_is_string == IsStr(dcv) && (!IsStr(dcv) || o.deployment_context == Text(dcv));
}
