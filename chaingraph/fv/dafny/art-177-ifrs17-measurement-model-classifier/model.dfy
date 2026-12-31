// Target: art-177-ifrs17-measurement-model-classifier
// Exact-rational twin of compute(). See SPEC.md for input classification.

datatype Out = Out(
  measurement_model: seq<char>,
  eligible_models: seq<seq<char>>,
  direct_participating: bool,
  paa_eligible: bool,
  vfa_eligible: bool,
  coverage_period_months: real,
  is_reinsurance: bool,
  flags: seq<seq<char>>
)

function PaaEligible(coverage_months: real): bool
{
  coverage_months > 0.0 && coverage_months <= 12.0
}

function VfaEligible(direct_par: bool, is_reinsurance: bool): bool
{
  direct_par && !is_reinsurance
}

function ModelChoice(coverage_months: real, direct_par: bool, is_reinsurance: bool, paa_elected: bool, vfa_elected: bool): seq<char>
{
  if paa_elected && PaaEligible(coverage_months) then "PAA" else if vfa_elected && VfaEligible(direct_par, is_reinsurance) then "VFA" else if VfaEligible(direct_par, is_reinsurance) && !paa_elected then "VFA" else if PaaEligible(coverage_months) then "PAA" else "GMM"
}

function EligibleList(coverage_months: real, direct_par: bool, is_reinsurance: bool, paa_elected: bool, vfa_elected: bool): seq<seq<char>>
{
  (if PaaEligible(coverage_months) || paa_elected then ["PAA"] else []) + (if VfaEligible(direct_par, is_reinsurance) || (vfa_elected && !is_reinsurance) then ["VFA"] else []) + ["GMM"]
}

lemma NoEligibilityForcesGmm(coverage_months: real, direct_par: bool, is_reinsurance: bool, paa_elected: bool, vfa_elected: bool)
  requires coverage_months == 24.0
  requires direct_par == false
  requires is_reinsurance == false
  requires paa_elected == true
  requires vfa_elected == true
  ensures ModelChoice(coverage_months, direct_par, is_reinsurance, paa_elected, vfa_elected) == "GMM"
{
}

lemma VfaEligibilityWithoutPaaElectionForcesVfa(coverage_months: real, direct_par: bool, is_reinsurance: bool, paa_elected: bool, vfa_elected: bool)
  requires coverage_months == 6.0
  requires direct_par == true
  requires is_reinsurance == false
  requires paa_elected == false
  requires vfa_elected == false
  ensures ModelChoice(coverage_months, direct_par, is_reinsurance, paa_elected, vfa_elected) == "VFA"
{
}

lemma ReinsuranceHeldExcludesVfaFromEligibleList(coverage_months: real, direct_par: bool, is_reinsurance: bool, paa_elected: bool, vfa_elected: bool)
  requires coverage_months == 24.0
  requires direct_par == true
  requires is_reinsurance == true
  requires paa_elected == true
  requires vfa_elected == true
  ensures "VFA" !in EligibleList(coverage_months, direct_par, is_reinsurance, paa_elected, vfa_elected)
{
}

lemma ModelChoiceIsOneOfFixedModels(coverage_months: real, direct_par: bool, is_reinsurance: bool, paa_elected: bool, vfa_elected: bool)
  requires 0.0 <= coverage_months
  ensures ModelChoice(coverage_months, direct_par, is_reinsurance, paa_elected, vfa_elected) == "PAA" || ModelChoice(coverage_months, direct_par, is_reinsurance, paa_elected, vfa_elected) == "VFA" || ModelChoice(coverage_months, direct_par, is_reinsurance, paa_elected, vfa_elected) == "GMM"
{
}

lemma EligibleListHasPaaWhenCoverageEligible(coverage_months: real, direct_par: bool, is_reinsurance: bool, paa_elected: bool, vfa_elected: bool)
  requires coverage_months > 0.0 && coverage_months <= 12.0
  ensures "PAA" in EligibleList(coverage_months, direct_par, is_reinsurance, paa_elected, vfa_elected)
{
}

method TwinCompute(coverage_months: real, direct_par: bool, is_reinsurance: bool, paa_elected: bool, vfa_elected: bool) returns (o: Out)
  // R1
  ensures o.coverage_period_months == coverage_months
  // R2
  ensures o.direct_participating == direct_par
  // R3
  ensures o.is_reinsurance == is_reinsurance
  // R4
  ensures o.paa_eligible == (coverage_months > 0.0 && coverage_months <= 12.0)
  // R5
  ensures o.vfa_eligible == (direct_par && !is_reinsurance)
  // R6
  ensures o.eligible_models == (if o.paa_eligible || paa_elected then ["PAA"] else []) + (if o.vfa_eligible || (vfa_elected && !is_reinsurance) then ["VFA"] else []) + ["GMM"]
  // R7
  ensures o.measurement_model == (if paa_elected && o.paa_eligible then "PAA" else if vfa_elected && o.vfa_eligible then "VFA" else if o.vfa_eligible && !paa_elected then "VFA" else if o.paa_eligible then "PAA" else "GMM")
  // R8
  ensures o.flags == ["IFRS17_MEASUREMENT_MODEL_CLASSIFIED", "IFRS17_MODEL_" + o.measurement_model] + (if o.vfa_eligible then ["IFRS17_VFA_ELIGIBLE"] else []) + (if o.paa_eligible then ["IFRS17_PAA_ELIGIBLE"] else []) + (if is_reinsurance then ["IFRS17_REINSURANCE_HELD"] else [])
{
  var pe: bool := coverage_months > 0.0 && coverage_months <= 12.0;
  var ve: bool := direct_par && !is_reinsurance;
  var em: seq<seq<char>> := [];
  if pe || paa_elected { em := em + ["PAA"]; }
  if ve || (vfa_elected && !is_reinsurance) { em := em + ["VFA"]; }
  em := em + ["GMM"];
  var mm: seq<char> := "GMM";
  if paa_elected && pe {
    mm := "PAA";
  } else if vfa_elected && ve {
    mm := "VFA";
  } else if ve && !paa_elected {
    mm := "VFA";
  } else if pe {
    mm := "PAA";
  }
  var fl := ["IFRS17_MEASUREMENT_MODEL_CLASSIFIED", "IFRS17_MODEL_" + mm];
  if ve { fl := fl + ["IFRS17_VFA_ELIGIBLE"]; }
  if pe { fl := fl + ["IFRS17_PAA_ELIGIBLE"]; }
  if is_reinsurance { fl := fl + ["IFRS17_REINSURANCE_HELD"]; }
  o := Out(mm, em, direct_par, pe, ve, coverage_months, is_reinsurance, fl);
}

method TwinPostconditionConsumer(coverage_months: real, direct_par: bool, is_reinsurance: bool, paa_elected: bool, vfa_elected: bool)
{
  var o := TwinCompute(coverage_months, direct_par, is_reinsurance, paa_elected, vfa_elected);
  assert o.coverage_period_months == coverage_months;
  assert o.direct_participating == direct_par;
  assert o.is_reinsurance == is_reinsurance;
  assert o.paa_eligible == (coverage_months > 0.0 && coverage_months <= 12.0);
  assert o.vfa_eligible == (direct_par && !is_reinsurance);
  assert o.eligible_models == (if o.paa_eligible || paa_elected then ["PAA"] else []) + (if o.vfa_eligible || (vfa_elected && !is_reinsurance) then ["VFA"] else []) + ["GMM"];
  assert o.measurement_model == (if paa_elected && o.paa_eligible then "PAA" else if vfa_elected && o.vfa_eligible then "VFA" else if o.vfa_eligible && !paa_elected then "VFA" else if o.paa_eligible then "PAA" else "GMM");
  assert o.flags == ["IFRS17_MEASUREMENT_MODEL_CLASSIFIED", "IFRS17_MODEL_" + o.measurement_model] + (if o.vfa_eligible then ["IFRS17_VFA_ELIGIBLE"] else []) + (if o.paa_eligible then ["IFRS17_PAA_ELIGIBLE"] else []) + (if is_reinsurance then ["IFRS17_REINSURANCE_HELD"] else []);
}

method ConcreteConsumer()
{
  var a := TwinCompute(12.0, false, false, true, false);
  assert a.paa_eligible && a.measurement_model == "PAA";
  assert a.eligible_models == ["PAA", "GMM"];
  assert a.flags == ["IFRS17_MEASUREMENT_MODEL_CLASSIFIED", "IFRS17_MODEL_" + a.measurement_model, "IFRS17_PAA_ELIGIBLE"];
  assert "IFRS17_MODEL_" + a.measurement_model == "IFRS17_MODEL_PAA";

  var b := TwinCompute(24.0, true, false, false, false);
  assert a.paa_eligible && b.vfa_eligible;
  assert b.measurement_model == "VFA";
  assert b.eligible_models == ["VFA", "GMM"];

  var c := TwinCompute(13.0, false, false, true, false);
  assert !c.paa_eligible;
  assert c.measurement_model == "GMM";
  assert c.eligible_models == ["PAA", "GMM"];

  var d := TwinCompute(0.0, false, false, false, false);
  assert !d.paa_eligible && d.measurement_model == "GMM";
  assert d.eligible_models == ["GMM"];

  var e := TwinCompute(6.0, true, true, false, false);
  assert !e.vfa_eligible && e.is_reinsurance;
  assert e.flags == ["IFRS17_MEASUREMENT_MODEL_CLASSIFIED", "IFRS17_MODEL_PAA", "IFRS17_PAA_ELIGIBLE", "IFRS17_REINSURANCE_HELD"];
}
