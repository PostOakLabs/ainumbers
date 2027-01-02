// Model of compute(pp) for the TRAIGA safe harbor pack builder. The model
// receives "rmf_mapping" and "exposure_result" tagged as an object (with the
// fields read from it) or not an object, and decides presence, the echoed
// values and eligibility itself. A non-finite "overall_coverage" is flagged out
// of domain.

datatype Slot = SStr(s: seq<char>) | STrue | SNum(r: real, lit: seq<char>) | SNonFinite | SOther
datatype Rec = NotObj | Obj(band: Slot, coverage: Slot, prohibited: Slot)

predicate BandPresentOf(m: Rec) { m.Obj? && m.band.SStr? }
function BandOf(m: Rec): seq<char> { if BandPresentOf(m) then m.band.s else "" }
predicate OverallPresentOf(m: Rec) { m.Obj? && m.coverage.SNum? }
function OverallOf(m: Rec): real { if OverallPresentOf(m) then m.coverage.r else 0.0 }
function OverallTextOf(m: Rec): seq<char> { if OverallPresentOf(m) then m.coverage.lit else "0" }
predicate ProhibitedOf(e: Rec) { e.Obj? && e.prohibited.STrue? }

function SufficientEvidence(rmf_present: bool, exposure_present: bool): bool
{
  rmf_present && exposure_present
}

function QualifyingBand(band_present: bool, band_in: seq<char>): bool
{
  band_present && (band_in == "Substantial" || band_in == "Comprehensive")
}

function EligibilityFormula(rmf_present: bool, exposure_present: bool, band_present: bool, band_in: seq<char>, prohibited_in: bool): bool
{
  SufficientEvidence(rmf_present, exposure_present) && QualifyingBand(band_present, band_in) && !prohibited_in
}

function EchoReal(x: real): real
{
  x
}

lemma InsufficientDeMorgan(rmf_present: bool, exposure_present: bool)
  ensures (!rmf_present || !exposure_present) == !SufficientEvidence(rmf_present, exposure_present)
{
}

// eligibility can only hold when the substantial-compliance bar is met.
lemma EligibilityImpliesMeets(rmf_present: bool, exposure_present: bool, band_present: bool, band_in: seq<char>, prohibited_in: bool)
  ensures EligibilityFormula(rmf_present, exposure_present, band_present, band_in, prohibited_in) ==> (SufficientEvidence(rmf_present, exposure_present) && QualifyingBand(band_present, band_in))
{
}

// exact-real monotonicity of the pass-through output.
lemma EchoRealMono(a: real, b: real)
  requires a <= b
  ensures EchoReal(a) <= EchoReal(b)
{
}

method TwinCompute(rmf: Rec, exposure: Rec) returns (o_insufficient_evidence: bool, o_meets_substantial_compliance_bar: bool, o_eligible_for_affirmative_defense_evidence: bool, o_coverage_band_present: bool, o_coverage_band: seq<char>, o_overall_coverage_present: bool, o_overall_coverage: real, o_prohibited_use_detected_present: bool, o_prohibited_use_detected: bool, o_statute_citation: seq<char>, o_framing: seq<char>, o_overall_coverage_text: seq<char>, o_out_of_domain: bool)
  ensures o_insufficient_evidence == (!rmf.Obj? || !exposure.Obj?)
  ensures o_meets_substantial_compliance_bar == (!o_insufficient_evidence && BandPresentOf(rmf) && (BandOf(rmf) == "Substantial" || BandOf(rmf) == "Comprehensive"))
  ensures o_eligible_for_affirmative_defense_evidence == (!o_insufficient_evidence && o_meets_substantial_compliance_bar && exposure.Obj? && !ProhibitedOf(exposure))
  ensures o_coverage_band_present == BandPresentOf(rmf)
  ensures !o_coverage_band_present || o_coverage_band == BandOf(rmf)
  ensures o_overall_coverage_present == OverallPresentOf(rmf)
  ensures !o_overall_coverage_present || o_overall_coverage == OverallOf(rmf)
  ensures o_prohibited_use_detected_present == exposure.Obj?
  ensures !o_prohibited_use_detected_present || o_prohibited_use_detected == ProhibitedOf(exposure)
  ensures o_eligible_for_affirmative_defense_evidence ==> o_meets_substantial_compliance_bar
{
  var rmf_present := rmf.Obj?;
  var exposure_present := exposure.Obj?;
  var band_present := BandPresentOf(rmf);
  var band_in := BandOf(rmf);
  var overall_present := OverallPresentOf(rmf);
  var overall_coverage_in := OverallOf(rmf);
  var prohibited_in := ProhibitedOf(exposure);
  InsufficientDeMorgan(rmf_present, exposure_present);
  EligibilityImpliesMeets(rmf_present, exposure_present, band_present, band_in, prohibited_in);
  EchoRealMono(overall_coverage_in, overall_coverage_in);

  var insuff := !rmf_present || !exposure_present;
  var qual := QualifyingBand(band_present, band_in);
  var meet := !insuff && qual;
  var eligible := EligibilityFormula(rmf_present, exposure_present, band_present, band_in, prohibited_in);

  o_insufficient_evidence := insuff;
  o_meets_substantial_compliance_bar := meet;
  o_eligible_for_affirmative_defense_evidence := eligible;
  o_coverage_band_present := band_present;
  o_coverage_band := band_in;
  o_overall_coverage_present := overall_present;
  o_overall_coverage := EchoReal(overall_coverage_in);
  o_prohibited_use_detected_present := exposure_present;
  o_prohibited_use_detected := prohibited_in;
  o_statute_citation := "Tex. Bus. & Com. Code §553.106 (TRAIGA affirmative defense), eff. 2026-01-01";
  o_framing := "evidence toward the statutory affirmative defense; not a guarantee the defense succeeds";
  o_overall_coverage_text := OverallTextOf(rmf);
  o_out_of_domain := rmf.Obj? && rmf.coverage.SNonFinite?;
}

method TwinComputeFull(rmf: Rec, exposure: Rec) returns (o_insufficient_evidence: bool, o_meets_substantial_compliance_bar: bool, o_eligible_for_affirmative_defense_evidence: bool, o_coverage_band_present: bool, o_coverage_band: seq<char>, o_overall_coverage_present: bool, o_overall_coverage: real, o_prohibited_use_detected_present: bool, o_prohibited_use_detected: bool, o_statute_citation: seq<char>, o_framing: seq<char>, o_overall_coverage_text: seq<char>, o_out_of_domain: bool)
{
  o_insufficient_evidence, o_meets_substantial_compliance_bar, o_eligible_for_affirmative_defense_evidence, o_coverage_band_present, o_coverage_band, o_overall_coverage_present, o_overall_coverage, o_prohibited_use_detected_present, o_prohibited_use_detected, o_statute_citation, o_framing, o_overall_coverage_text, o_out_of_domain := TwinCompute(rmf, exposure);
}

method AssertSpec(rmf: Rec, exposure: Rec)
{
  var i, m, e, bp, b, op, oc, pp, p, sc, fr, ot, od := TwinCompute(rmf, exposure);
  assert i == (!rmf.Obj? || !exposure.Obj?);
  assert m == (!i && BandPresentOf(rmf) && (BandOf(rmf) == "Substantial" || BandOf(rmf) == "Comprehensive"));
  assert e == (!i && m && exposure.Obj? && !ProhibitedOf(exposure));
  assert bp == BandPresentOf(rmf);
  assert !bp || b == BandOf(rmf);
  assert op == OverallPresentOf(rmf);
  assert !op || oc == OverallOf(rmf);
  assert pp == exposure.Obj?;
  assert !pp || p == ProhibitedOf(exposure);
  assert e ==> m;
}
