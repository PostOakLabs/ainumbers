// Target: art-105-mica-token-service-scoper
// WorkBuddy HY4 Dafny modelling round, 2026-12-14.
//
// Exact model of compute(pp)'s output_payload (all eight fields). The kernel is
// a pure enum router: it has NO arithmetic and NO floating-point path. Every
// modelled value is seq<char>, seq<seq<char>> or bool. No real, no float, and
// no escape-hatch constructs of any kind.
//
// SCOPE. TwinComputeFull takes the raw JSON shape as tagged slots (isStr /
// text / missing) for pp.inputs.token_type and pp.inputs.activity. It applies
// the kernel's destructuring defaults ('other' / 'service'), runs the exact
// six-way else-if ladder, and calls TwinCompute with the decided Kind.
// TwinCompute assembles output_payload and pins every field with an S-clause;
// TwinComputeFull re-derives every field from the raw slots with an F-clause.
// The driver only observes typeof / nullishness and converts JSON into Dafny
// values; it makes no default or routing decision.
//
// Left out: compliance_flags (outside output_payload), buildArtifact,
// execution_hash, meta and the envelope fields. A null / non-object pp or
// pp.inputs makes the kernel throw at destructuring; that case is out of scope
// and the driver normalises it to the missing slot.

datatype Kind = IssuerRoute | ArtEmtService | ArtEmtDual
               | OtherIssuance | CaspService | CaspDual

datatype RawIn = RawIn(
  inputsMissing: bool,
  tokenTypeIsStr: bool, tokenType: seq<char>, tokenTypeMissing: bool,
  activityIsStr: bool, activity: seq<char>, activityMissing: bool
)

datatype Out = Out(
  classification: seq<char>,
  route_target: seq<char>,
  delegated_to_existing: bool,
  existing_chains_delegated: seq<seq<char>>,
  wave20_chains_applicable: seq<seq<char>>,
  rationale: seq<char>,
  mica_note: seq<char>,
  reference_version: seq<char>
)

const EXISTING_CHAINS: seq<seq<char>> := [
  "stablecoin-reserve-stress", "mica-reserve-stress", "classify_digital_asset_regulatory"
]
const WAVE20_CHAINS: seq<seq<char>> := [
  "mica-casp-authorization", "mica-transitional", "mica-whitepaper",
  "mica-mar-surveillance", "mica-travel-rule"
]
const ROUTE_EXISTING: seq<char> := "existing-stablecoin-chains"
const ROUTE_WAVE20: seq<char> := "wave20-mica-chains"
const ROUTE_NATIONAL: seq<char> := "national-rules-check"
const ROUTE_BOTH: seq<char> := "both"

const R_ISSUER: seq<char> := "ART/EMT issuance is governed by Title III (EMT) and Title IV (ART) of MiCA. Authorisation requirements, reserve obligations, and whitepaper rules differ from the CASP service track. Delegate to existing stablecoin reserve and reserve-stress chains."
const R_ART_SERVICE: seq<char> := "Providing crypto-asset services over ART/EMT tokens falls under Title V CASP licensing. The token issuer authorisation and CASP service authorisation are separate tracks under MiCA. Wave 20 chains apply for CASP service assessment."
const R_ART_DUAL: seq<char> := "Dual-track: ART/EMT issuance requires Title III/IV authorisation; CASP services over those tokens require Title V CASP authorisation. Both tracks apply concurrently."
const R_OTHER_ISSUANCE: seq<char> := "Other crypto-assets and utility tokens not qualifying as EMT or ART fall under Title II of MiCA. Some exemptions apply (e.g. utility tokens, small offers). National competent authority rules may also apply. Check NCA guidance before proceeding."
const R_CASP_SERVICE: seq<char> := "Providing crypto-asset services over other/utility tokens falls under Title V CASP licensing. Wave 20 chains cover CASP authorisation, transitional periods, MAR surveillance, and travel rule compliance."
const R_CASP_DUAL: seq<char> := "Other/utility token issuance (Title II) combined with CASP services (Title V) — both tracks apply. Wave 20 chains cover the CASP service dimension; verify Title II exemption eligibility separately."

const MICA_NOTE: seq<char> := "MiCA Reg. (EU) 2023/1114: Title III = EMT issuers, Title IV = ART issuers, Title V = CASP service providers. Different licensing tracks."
const REFERENCE_VERSION: seq<char> := "2026-06"

// ---- kernel predicates: strict string equality, so non-strings never match ----

function IsArtEmt(ttIsStr: bool, tt: seq<char>): bool
{
  ttIsStr && (tt == "art" || tt == "emt")
}

function IsOtherUtility(ttIsStr: bool, tt: seq<char>): bool
{
  ttIsStr && (tt == "other" || tt == "utility")
}

function IsIssuance(actIsStr: bool, act: seq<char>): bool
{
  actIsStr && act == "issuance"
}

function IsService(actIsStr: bool, act: seq<char>): bool
{
  actIsStr && act == "service"
}

function IsBoth(actIsStr: bool, act: seq<char>): bool
{
  actIsStr && act == "both"
}

// Branch-for-branch transcription of the six way else-if ladder in compute().
function Decide(ttIsStr: bool, tt: seq<char>, actIsStr: bool, act: seq<char>): Kind
{
  if IsArtEmt(ttIsStr, tt) && IsIssuance(actIsStr, act) then IssuerRoute
  else if IsArtEmt(ttIsStr, tt) && IsService(actIsStr, act) then ArtEmtService
  else if IsArtEmt(ttIsStr, tt) && IsBoth(actIsStr, act) then ArtEmtDual
  else if IsOtherUtility(ttIsStr, tt) && IsIssuance(actIsStr, act) then OtherIssuance
  else if IsOtherUtility(ttIsStr, tt) && IsService(actIsStr, act) then CaspService
  else CaspDual
}

// Each projection is {:opaque}: callers must rely on the published contract
// (or reveal the projection where the proof genuinely needs its body), so the
// S-clauses are load-bearing instead of being re-proved from the body text.
function {:opaque} DelegOf(k: Kind): bool { k == IssuerRoute }

function {:opaque} ClassOf(k: Kind): seq<char>
{
  match k
  case IssuerRoute => "ART/EMT Issuer Route"
  case ArtEmtService => "ART/EMT Token + CASP Service"
  case ArtEmtDual => "ART/EMT Dual Route"
  case OtherIssuance => "Other/Utility Token Issuance"
  case CaspService => "CASP Service Route"
  case CaspDual => "CASP Dual Route"
}

function {:opaque} RouteOf(k: Kind): seq<char>
{
  match k
  case IssuerRoute => ROUTE_EXISTING
  case ArtEmtService => ROUTE_WAVE20
  case ArtEmtDual => ROUTE_BOTH
  case OtherIssuance => ROUTE_NATIONAL
  case CaspService => ROUTE_WAVE20
  case CaspDual => ROUTE_WAVE20
}

function RationaleOf(k: Kind): seq<char>
{
  match k
  case IssuerRoute => R_ISSUER
  case ArtEmtService => R_ART_SERVICE
  case ArtEmtDual => R_ART_DUAL
  case OtherIssuance => R_OTHER_ISSUANCE
  case CaspService => R_CASP_SERVICE
  case CaspDual => R_CASP_DUAL
}

function {:opaque} ExistingOf(k: Kind): seq<seq<char>>
{
  if DelegOf(k) then EXISTING_CHAINS else []
}

function {:opaque} Wave20Of(k: Kind): seq<seq<char>>
{
  if DelegOf(k) then [] else WAVE20_CHAINS
}

// ---- destructuring defaults (undefined only; the driver tags missing) ----

function DTokenIsStr(r: RawIn): bool { r.tokenTypeIsStr || r.tokenTypeMissing }
function DToken(r: RawIn): seq<char> { if r.tokenTypeMissing then "other" else r.tokenType }
function DActivityIsStr(r: RawIn): bool { r.activityIsStr || r.activityMissing }
function DActivity(r: RawIn): seq<char> { if r.activityMissing then "service" else r.activity }
function FullKind(r: RawIn): Kind
{
  Decide(DTokenIsStr(r), DToken(r), DActivityIsStr(r), DActivity(r))
}

// ---- SPEC: the decision-level assembler ----

method TwinCompute(k: Kind) returns (o: Out)
  // SPEC S1
  ensures o.classification == ClassOf(k)
  // SPEC S2
  ensures o.route_target == RouteOf(k)
  // SPEC S3
  ensures o.delegated_to_existing == DelegOf(k)
  // SPEC S4
  ensures o.existing_chains_delegated == ExistingOf(k)
  // SPEC S5
  ensures o.wave20_chains_applicable == Wave20Of(k)
  // SPEC S6
  ensures o.rationale == RationaleOf(k)
  // SPEC S7
  ensures o.mica_note == MICA_NOTE
  // SPEC S8
  ensures o.reference_version == REFERENCE_VERSION
  // SPEC S9
  ensures o.delegated_to_existing ==> o.classification == "ART/EMT Issuer Route" && o.route_target == ROUTE_EXISTING
  // SPEC S10
  ensures o.classification == "ART/EMT Token + CASP Service" ==> o.route_target == ROUTE_WAVE20
  // SPEC S11
  ensures o.classification == "ART/EMT Dual Route" ==> o.route_target == ROUTE_BOTH
  // SPEC S12
  ensures o.classification == "Other/Utility Token Issuance" ==> o.route_target == ROUTE_NATIONAL
  // SPEC S13
  ensures o.classification == "CASP Service Route" ==> o.route_target == ROUTE_WAVE20
  // SPEC S14
  ensures o.classification == "CASP Dual Route" ==> o.route_target == ROUTE_WAVE20
  // SPEC S15
  ensures o.delegated_to_existing <==> (o.existing_chains_delegated == EXISTING_CHAINS && o.wave20_chains_applicable == [])
  // SPEC S16
  ensures !o.delegated_to_existing <==> (o.wave20_chains_applicable == WAVE20_CHAINS && o.existing_chains_delegated == [])
  // SPEC S17
  ensures o.route_target in {ROUTE_EXISTING, ROUTE_WAVE20, ROUTE_NATIONAL, ROUTE_BOTH}
  // SPEC S18
  ensures o.classification in {"ART/EMT Issuer Route", "ART/EMT Token + CASP Service", "ART/EMT Dual Route", "Other/Utility Token Issuance", "CASP Service Route", "CASP Dual Route"}
  // SPEC S19
  ensures o.rationale != ""
  // SPEC S20
  ensures o.delegated_to_existing ==> |o.existing_chains_delegated| == 3 && |o.wave20_chains_applicable| == 0
  // SPEC S21
  ensures !o.delegated_to_existing ==> |o.wave20_chains_applicable| == 5 && |o.existing_chains_delegated| == 0
  // SPEC S22: both chain bundles are bounded by their published chain lists
  ensures |o.existing_chains_delegated| <= |EXISTING_CHAINS|
  // SPEC S23
  ensures |o.wave20_chains_applicable| <= |WAVE20_CHAINS|
  // SPEC S24: each bundle length is bounded by the constant list plus the other bundle
  ensures |o.existing_chains_delegated| <= |EXISTING_CHAINS| + |o.wave20_chains_applicable|
  // SPEC S25
  ensures |o.wave20_chains_applicable| <= |WAVE20_CHAINS| + |o.existing_chains_delegated|
{
  reveal ClassOf();
  reveal RouteOf();
  reveal DelegOf();
  reveal ExistingOf();
  reveal Wave20Of();
  o := Out(ClassOf(k), RouteOf(k), DelegOf(k), ExistingOf(k), Wave20Of(k),
           RationaleOf(k), MICA_NOTE, REFERENCE_VERSION);
}

// ---- SPEC: the raw-input entry point ----

method TwinComputeFull(r: RawIn) returns (o: Out)
  // SPEC F1
  ensures o.classification == ClassOf(FullKind(r))
  // SPEC F2
  ensures o.route_target == RouteOf(FullKind(r))
  // SPEC F3
  ensures o.delegated_to_existing == DelegOf(FullKind(r))
  // SPEC F4
  ensures o.existing_chains_delegated == ExistingOf(FullKind(r))
  // SPEC F5
  ensures o.wave20_chains_applicable == Wave20Of(FullKind(r))
  // SPEC F6
  ensures o.rationale == RationaleOf(FullKind(r))
  // SPEC F7
  ensures o.mica_note == MICA_NOTE
  // SPEC F8
  ensures o.reference_version == REFERENCE_VERSION
  // SPEC F9
  ensures r.tokenTypeMissing ==> !o.delegated_to_existing && o.existing_chains_delegated == []
  // SPEC F10
  ensures r.activityMissing ==> o.route_target == ROUTE_WAVE20 && !o.delegated_to_existing
  // SPEC F11
  ensures !r.tokenTypeIsStr && !r.tokenTypeMissing ==> o.classification == "CASP Dual Route" && !o.delegated_to_existing
  // SPEC F12
  ensures !r.activityIsStr && !r.activityMissing ==> o.classification == "CASP Dual Route" && !o.delegated_to_existing
  // SPEC F13
  ensures o.delegated_to_existing ==> r.tokenTypeIsStr && (r.tokenType == "art" || r.tokenType == "emt")
                                      && r.activityIsStr && r.activity == "issuance"
  // SPEC F14
  ensures r.inputsMissing && r.tokenTypeMissing && r.activityMissing
          ==> o.classification == "CASP Service Route" && !o.delegated_to_existing
{
  reveal ClassOf();
  reveal RouteOf();
  reveal DelegOf();
  reveal ExistingOf();
  reveal Wave20Of();
  o := TwinCompute(FullKind(r));
}

// ---- contract consumers: every SPEC clause asserted from a real call ----

method AssertSpec(k: Kind)
{
  var o := TwinCompute(k);
  assert o.classification == ClassOf(k);
  assert o.route_target == RouteOf(k);
  assert o.delegated_to_existing == DelegOf(k);
  assert o.existing_chains_delegated == ExistingOf(k);
  assert o.wave20_chains_applicable == Wave20Of(k);
  assert o.rationale == RationaleOf(k);
  assert o.mica_note == MICA_NOTE;
  assert o.reference_version == REFERENCE_VERSION;
  assert o.delegated_to_existing ==> o.classification == "ART/EMT Issuer Route" && o.route_target == ROUTE_EXISTING;
  assert o.classification == "ART/EMT Token + CASP Service" ==> o.route_target == ROUTE_WAVE20;
  assert o.classification == "ART/EMT Dual Route" ==> o.route_target == ROUTE_BOTH;
  assert o.classification == "Other/Utility Token Issuance" ==> o.route_target == ROUTE_NATIONAL;
  assert o.classification == "CASP Service Route" ==> o.route_target == ROUTE_WAVE20;
  assert o.classification == "CASP Dual Route" ==> o.route_target == ROUTE_WAVE20;
  assert o.delegated_to_existing <==> (o.existing_chains_delegated == EXISTING_CHAINS && o.wave20_chains_applicable == []);
  assert !o.delegated_to_existing <==> (o.wave20_chains_applicable == WAVE20_CHAINS && o.existing_chains_delegated == []);
  assert o.route_target in {ROUTE_EXISTING, ROUTE_WAVE20, ROUTE_NATIONAL, ROUTE_BOTH};
  assert o.classification in {"ART/EMT Issuer Route", "ART/EMT Token + CASP Service", "ART/EMT Dual Route",
                              "Other/Utility Token Issuance", "CASP Service Route", "CASP Dual Route"};
  assert o.rationale != "";
  assert o.delegated_to_existing ==> |o.existing_chains_delegated| == 3 && |o.wave20_chains_applicable| == 0;
  assert !o.delegated_to_existing ==> |o.wave20_chains_applicable| == 5 && |o.existing_chains_delegated| == 0;
  assert |o.existing_chains_delegated| <= |EXISTING_CHAINS|;
  assert |o.wave20_chains_applicable| <= |WAVE20_CHAINS|;
  assert |o.existing_chains_delegated| <= |EXISTING_CHAINS| + |o.wave20_chains_applicable|;
  assert |o.wave20_chains_applicable| <= |WAVE20_CHAINS| + |o.existing_chains_delegated|;
}

method AssertFull(r: RawIn)
{
  var o := TwinComputeFull(r);
  assert o.classification == ClassOf(FullKind(r));
  assert o.route_target == RouteOf(FullKind(r));
  assert o.delegated_to_existing == DelegOf(FullKind(r));
  assert o.existing_chains_delegated == ExistingOf(FullKind(r));
  assert o.wave20_chains_applicable == Wave20Of(FullKind(r));
  assert o.rationale == RationaleOf(FullKind(r));
  assert o.mica_note == MICA_NOTE;
  assert o.reference_version == REFERENCE_VERSION;
  assert r.tokenTypeMissing ==> !o.delegated_to_existing && o.existing_chains_delegated == [];
  assert r.activityMissing ==> o.route_target == ROUTE_WAVE20 && !o.delegated_to_existing;
  assert !r.tokenTypeIsStr && !r.tokenTypeMissing ==> o.classification == "CASP Dual Route" && !o.delegated_to_existing;
  assert !r.activityIsStr && !r.activityMissing ==> o.classification == "CASP Dual Route" && !o.delegated_to_existing;
  assert o.delegated_to_existing ==> r.tokenTypeIsStr && (r.tokenType == "art" || r.tokenType == "emt")
                                     && r.activityIsStr && r.activity == "issuance";
  assert r.inputsMissing && r.tokenTypeMissing && r.activityMissing
         ==> o.classification == "CASP Service Route" && !o.delegated_to_existing;
}

// ---- lemmas ----

lemma TokenKindsDisjoint(ttIsStr: bool, tt: seq<char>)
  ensures !(IsArtEmt(ttIsStr, tt) && IsOtherUtility(ttIsStr, tt))
{
}

lemma DecideIssuerIff(ttIsStr: bool, tt: seq<char>, actIsStr: bool, act: seq<char>)
  ensures Decide(ttIsStr, tt, actIsStr, act) == IssuerRoute
          <==> (IsArtEmt(ttIsStr, tt) && IsIssuance(actIsStr, act))
{
}

lemma NonStringTokenFallsBack(actIsStr: bool, act: seq<char>)
  ensures Decide(false, "", actIsStr, act) == CaspDual
{
}

lemma NonStringActivityFallsBack(ttIsStr: bool, tt: seq<char>)
  ensures Decide(ttIsStr, tt, false, "") == CaspDual
{
}

lemma BundleComplement(k: Kind)
  ensures ExistingOf(k) == [] <==> Wave20Of(k) == WAVE20_CHAINS
  ensures Wave20Of(k) == [] <==> ExistingOf(k) == EXISTING_CHAINS
{
  reveal ExistingOf();
  reveal Wave20Of();
}

lemma RouteMembership(k: Kind)
  ensures RouteOf(k) in {ROUTE_EXISTING, ROUTE_WAVE20, ROUTE_NATIONAL, ROUTE_BOTH}
  ensures ClassOf(k) in {"ART/EMT Issuer Route", "ART/EMT Token + CASP Service", "ART/EMT Dual Route",
                         "Other/Utility Token Issuance", "CASP Service Route", "CASP Dual Route"}
{
  reveal RouteOf();
  reveal ClassOf();
}

// ---- witnesses ----

// Published golden vector: policy_parameters = {}, both slots missing.
method WitnessDefaultFixture()
{
  var r := RawIn(true, false, "", true, false, "", true);
  NonStringTokenFallsBack(false, "");
  reveal ClassOf();
  reveal RouteOf();
  reveal DelegOf();
  reveal ExistingOf();
  reveal Wave20Of();
  var o := TwinComputeFull(r);
  assert o.classification == "CASP Service Route";
  assert o.route_target == ROUTE_WAVE20;
  assert !o.delegated_to_existing;
  assert o.existing_chains_delegated == [];
  assert o.wave20_chains_applicable == WAVE20_CHAINS;
  assert o.rationale == R_CASP_SERVICE;
  assert o.mica_note == MICA_NOTE;
  assert o.reference_version == "2026-06";
}

method WitnessIssuer()
{
  var r := RawIn(false, true, "art", false, true, "issuance", false);
  assert DTokenIsStr(r) && DToken(r) == "art";
  assert DActivityIsStr(r) && DActivity(r) == "issuance";
  assert FullKind(r) == IssuerRoute;
  reveal ClassOf();
  reveal RouteOf();
  reveal DelegOf();
  reveal ExistingOf();
  reveal Wave20Of();
  var o := TwinComputeFull(r);
  assert o.classification == "ART/EMT Issuer Route";
  assert o.route_target == ROUTE_EXISTING;
  assert o.delegated_to_existing;
  assert o.existing_chains_delegated == EXISTING_CHAINS;
  assert o.wave20_chains_applicable == [];
  assert o.rationale == R_ISSUER;
}

method WitnessArtService()
{
  var r := RawIn(false, true, "emt", false, true, "service", false);
  reveal ClassOf();
  reveal RouteOf();
  reveal DelegOf();
  var o := TwinComputeFull(r);
  assert o.classification == "ART/EMT Token + CASP Service";
  assert o.route_target == ROUTE_WAVE20;
  assert !o.delegated_to_existing;
  assert o.rationale == R_ART_SERVICE;
}

method WitnessArtDual()
{
  var r := RawIn(false, true, "art", false, true, "both", false);
  reveal ClassOf();
  reveal RouteOf();
  var o := TwinComputeFull(r);
  assert o.classification == "ART/EMT Dual Route";
  assert o.route_target == ROUTE_BOTH;
  assert o.rationale == R_ART_DUAL;
}

method WitnessOtherIssuance()
{
  var r := RawIn(false, true, "utility", false, true, "issuance", false);
  reveal ClassOf();
  reveal RouteOf();
  var o := TwinComputeFull(r);
  assert o.classification == "Other/Utility Token Issuance";
  assert o.route_target == ROUTE_NATIONAL;
  assert o.rationale == R_OTHER_ISSUANCE;
}

method WitnessFallback()
{
  var r := RawIn(false, true, "other", false, true, "both", false);
  reveal ClassOf();
  reveal RouteOf();
  var o := TwinComputeFull(r);
  assert o.classification == "CASP Dual Route";
  assert o.route_target == ROUTE_WAVE20;
  assert o.rationale == R_CASP_DUAL;
}

// Non-string slots: strict equality means no branch matches, so the fallback
// is selected even when the other slot is a recognised enum value.
method WitnessNonStringSlots()
{
  var r1 := RawIn(false, false, "", false, true, "issuance", false);
  reveal ClassOf();
  reveal DelegOf();
  var o1 := TwinComputeFull(r1);
  assert o1.classification == "CASP Dual Route";
  assert !o1.delegated_to_existing;
  var r2 := RawIn(false, true, "art", false, false, "", false);
  reveal Wave20Of();
  var o2 := TwinComputeFull(r2);
  assert o2.classification == "CASP Dual Route";
  assert !o2.delegated_to_existing;
  assert o2.wave20_chains_applicable == WAVE20_CHAINS;
}
