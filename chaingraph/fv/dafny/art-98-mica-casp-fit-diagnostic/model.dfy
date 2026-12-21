// Target: art-98-mica-casp-fit-diagnostic
// Exact integer twin of compute(). R1-R12 in SPEC.md. No float types, no axioms.

datatype Auth = AUTHORISED | TRANSITIONAL | APPLYING | NO_AUTH
datatype Gov = STRONG_GOV | ADEQUATE_GOV | WEAK_GOV
datatype Own = COMPLIANT | UNKNOWN_OWN | SHORTFALL | OTHER_OWN
datatype MarState = IN_PLACE | PARTIAL | NO_MAR | OTHER_MAR
datatype Travel = COMPLIANT_TRAVEL | PARTIAL_TRAVEL | OTHER_TRAVEL
datatype Grade = GA | GB | GC | GD | GF
datatype Gap = GAP_AUTH | GAP_OWN | GAP_WP | GAP_MAR | GAP_TRAVEL
datatype Rec = REC_A | REC_B | REC_C | REC_D | REC_F
datatype Flag = TRANSITIONAL_FLAG | NO_MAR_FLAG | SHORTFALL_FLAG

const REFERENCE_VERSION: seq<char> := "2026-06"
const NOTE: seq<char> := "DECISION-SUPPORT DRAFT. MiCA Title V (CASP) applied 30 Dec 2024. Verify all thresholds against MiCA Reg. (EU) 2023/1114."

datatype Out = Out(
  readiness_grade: Grade,
  services_count: int,
  authorization_score: int,
  own_funds_score: int,
  whitepaper_score: int,
  mar_score: int,
  travel_rule_score: int,
  gaps: seq<Gap>,
  primary_recommendation: Rec,
  secondary_recommendations: seq<seq<char>>,
  reference_version: seq<char>,
  note: seq<char>,
  compliance_flags: seq<Flag>
)

method TwinCompute(
  auth: Auth,
  gov: Gov,
  own: Own,
  whitepaper_not_required: bool,
  mar: MarState,
  travel: Travel,
  services_count: int
) returns (o: Out)
  // R1
  ensures o.authorization_score == (if (if auth == AUTHORISED then 100 else if auth == TRANSITIONAL then 70 else if auth == APPLYING then 50 else 0) + (if gov == STRONG_GOV then 20 else if gov == ADEQUATE_GOV then 10 else 0) > 100 then 100 else (if auth == AUTHORISED then 100 else if auth == TRANSITIONAL then 70 else if auth == APPLYING then 50 else 0) + (if gov == STRONG_GOV then 20 else if gov == ADEQUATE_GOV then 10 else 0))
  // R2
  ensures o.own_funds_score == (if own == COMPLIANT then 100 else if own == UNKNOWN_OWN then 50 else 0)
  // R3
  ensures o.whitepaper_score == (if whitepaper_not_required then 100 else 50)
  // R4
  ensures o.mar_score == (if mar == IN_PLACE then 100 else if mar == PARTIAL then 50 else 0)
  // R5
  ensures o.travel_rule_score == (if travel == COMPLIANT_TRAVEL then 100 else if travel == PARTIAL_TRAVEL then 50 else 0)
  // R7
  ensures o.readiness_grade == (var s := o.authorization_score + o.own_funds_score + o.whitepaper_score + o.mar_score + o.travel_rule_score; if s >= 440 then GA else if s >= 360 then GB else if s >= 280 then GC else if s >= 200 then GD else GF)
  // R8
  ensures o.gaps == (if o.authorization_score < 75 then [GAP_AUTH] else []) + (if o.own_funds_score < 75 then [GAP_OWN] else []) + (if o.whitepaper_score < 75 then [GAP_WP] else []) + (if o.mar_score < 75 then [GAP_MAR] else []) + (if o.travel_rule_score < 75 then [GAP_TRAVEL] else [])
  // R9
  ensures o.primary_recommendation == (if o.readiness_grade == GA then REC_A else if o.readiness_grade == GB then REC_B else if o.readiness_grade == GC then REC_C else if o.readiness_grade == GD then REC_D else REC_F)
  // R10
  ensures o.services_count == services_count
  // R11
  ensures o.compliance_flags == (if auth == TRANSITIONAL then [TRANSITIONAL_FLAG] else []) + (if mar == NO_MAR then [NO_MAR_FLAG] else []) + (if own == SHORTFALL then [SHORTFALL_FLAG] else [])
  // R12
  ensures o.secondary_recommendations == []
  // R12
  ensures o.reference_version == REFERENCE_VERSION
  // R12
  ensures o.note == NOTE
{
  var base: int := if auth == AUTHORISED then 100 else if auth == TRANSITIONAL then 70 else if auth == APPLYING then 50 else 0;
  var bonus: int := if gov == STRONG_GOV then 20 else if gov == ADEQUATE_GOV then 10 else 0;
  var authScore: int := if base + bonus > 100 then 100 else base + bonus;
  var ownScore: int := if own == COMPLIANT then 100 else if own == UNKNOWN_OWN then 50 else 0;
  var wpScore: int := if whitepaper_not_required then 100 else 50;
  var marScore: int := if mar == IN_PLACE then 100 else if mar == PARTIAL then 50 else 0;
  var trScore: int := if travel == COMPLIANT_TRAVEL then 100 else if travel == PARTIAL_TRAVEL then 50 else 0;
  var sum: int := authScore + ownScore + wpScore + marScore + trScore;
  var grade: Grade := if sum >= 440 then GA else if sum >= 360 then GB else if sum >= 280 then GC else if sum >= 200 then GD else GF;
  var gaps: seq<Gap> := [];
  if authScore < 75 { gaps := gaps + [GAP_AUTH]; }
  if ownScore < 75 { gaps := gaps + [GAP_OWN]; }
  if wpScore < 75 { gaps := gaps + [GAP_WP]; }
  if marScore < 75 { gaps := gaps + [GAP_MAR]; }
  if trScore < 75 { gaps := gaps + [GAP_TRAVEL]; }
  var rec: Rec := if grade == GA then REC_A else if grade == GB then REC_B else if grade == GC then REC_C else if grade == GD then REC_D else REC_F;
  var flags: seq<Flag> := [];
  if auth == TRANSITIONAL { flags := flags + [TRANSITIONAL_FLAG]; }
  if mar == NO_MAR { flags := flags + [NO_MAR_FLAG]; }
  if own == SHORTFALL { flags := flags + [SHORTFALL_FLAG]; }
  o := Out(grade, services_count, authScore, ownScore, wpScore, marScore, trScore,
           gaps, rec, [], REFERENCE_VERSION, NOTE, flags);
}

// Consumer: every postcondition is load-bearing. Note the R1 clause is a single line
// because the scorer only mutates single-line ensures.
method TwinPostconditionConsumer(auth: Auth, gov: Gov, own: Own, whitepaper_not_required: bool,
  mar: MarState, travel: Travel, services_count: int)
{
  var o := TwinCompute(auth, gov, own, whitepaper_not_required, mar, travel, services_count);
  assert o.authorization_score == (if (if auth == AUTHORISED then 100 else if auth == TRANSITIONAL then 70 else if auth == APPLYING then 50 else 0) + (if gov == STRONG_GOV then 20 else if gov == ADEQUATE_GOV then 10 else 0) > 100 then 100 else (if auth == AUTHORISED then 100 else if auth == TRANSITIONAL then 70 else if auth == APPLYING then 50 else 0) + (if gov == STRONG_GOV then 20 else if gov == ADEQUATE_GOV then 10 else 0));
  assert o.own_funds_score == (if own == COMPLIANT then 100 else if own == UNKNOWN_OWN then 50 else 0);
  assert o.whitepaper_score == (if whitepaper_not_required then 100 else 50);
  assert o.mar_score == (if mar == IN_PLACE then 100 else if mar == PARTIAL then 50 else 0);
  assert o.travel_rule_score == (if travel == COMPLIANT_TRAVEL then 100 else if travel == PARTIAL_TRAVEL then 50 else 0);
  assert o.readiness_grade == (var s := o.authorization_score + o.own_funds_score + o.whitepaper_score + o.mar_score + o.travel_rule_score; if s >= 440 then GA else if s >= 360 then GB else if s >= 280 then GC else if s >= 200 then GD else GF);
  assert o.gaps == (if o.authorization_score < 75 then [GAP_AUTH] else []) + (if o.own_funds_score < 75 then [GAP_OWN] else []) + (if o.whitepaper_score < 75 then [GAP_WP] else []) + (if o.mar_score < 75 then [GAP_MAR] else []) + (if o.travel_rule_score < 75 then [GAP_TRAVEL] else []);
  assert o.primary_recommendation == (if o.readiness_grade == GA then REC_A else if o.readiness_grade == GB then REC_B else if o.readiness_grade == GC then REC_C else if o.readiness_grade == GD then REC_D else REC_F);
  assert o.services_count == services_count;
  assert o.compliance_flags == (if auth == TRANSITIONAL then [TRANSITIONAL_FLAG] else []) + (if mar == NO_MAR then [NO_MAR_FLAG] else []) + (if own == SHORTFALL then [SHORTFALL_FLAG] else []);
  assert o.secondary_recommendations == [];
  assert o.reference_version == REFERENCE_VERSION;
  assert o.note == NOTE;
}

method ConcretePins()
{
  var a := TwinCompute(AUTHORISED, STRONG_GOV, COMPLIANT, true, IN_PLACE, COMPLIANT_TRAVEL, 3);
  assert a.authorization_score == 100;
  assert a.readiness_grade == GA;
  assert a.gaps == [];
  assert a.services_count == 3;
  assert a.compliance_flags == [];
  var b := TwinCompute(NO_AUTH, WEAK_GOV, SHORTFALL, false, NO_MAR, OTHER_TRAVEL, 0);
  assert b.authorization_score == 0;
  assert b.readiness_grade == GF;
  assert b.gaps == [GAP_AUTH, GAP_OWN, GAP_WP, GAP_MAR, GAP_TRAVEL];
  assert b.compliance_flags == [NO_MAR_FLAG, SHORTFALL_FLAG];
  var c := TwinCompute(TRANSITIONAL, ADEQUATE_GOV, UNKNOWN_OWN, true, PARTIAL, COMPLIANT_TRAVEL, 1);
  assert c.authorization_score == 80;
  assert c.readiness_grade == GB;
  assert c.compliance_flags == [TRANSITIONAL_FLAG];
}

// Additive raw-input repair, part 434. Everything above this comment is the
// supplied file, byte for byte. Each raw input below is a supplied flag plus
// the value as the kernel receives it. Defaults, string classifications, the
// strict false test on whitepaper_required and the services count all live in
// Dafny. The kernel destructures member_state but no branch reads it, so no
// raw parameter or output depends on it.

datatype RawBool = RBoolFalse | RBoolTrue | RBoolOther

function ServicesOf(hasServices: bool, rawServices: seq<seq<char>>): seq<seq<char>>
{
  if hasServices then rawServices else []
}

function StatusOf(hasStatus: bool, rawStatus: seq<char>): seq<char>
{
  if hasStatus then rawStatus else "none"
}

function MaturityOf(hasGov: bool, rawGov: seq<char>): seq<char>
{
  if hasGov then rawGov else "weak"
}

function OwnStatusOf(hasOwn: bool, rawOwn: seq<char>): seq<char>
{
  if hasOwn then rawOwn else "unknown"
}

function ArrangementsOf(hasMar: bool, rawMar: seq<char>): seq<char>
{
  if hasMar then rawMar else "none"
}

function TravelStatusOf(hasTravel: bool, rawTravel: seq<char>): seq<char>
{
  if hasTravel then rawTravel else "none"
}

function WhitepaperNotRequiredOf(hasWp: bool, rawWp: RawBool): bool
{
  if !hasWp then true else rawWp == RBoolFalse
}

function AuthOf(status: seq<char>): Auth
{
  if status == "authorised" then AUTHORISED else if status == "transitional" then TRANSITIONAL else if status == "applying" then APPLYING else NO_AUTH
}

function GovOf(maturity: seq<char>): Gov
{
  if maturity == "strong" then STRONG_GOV else if maturity == "adequate" then ADEQUATE_GOV else WEAK_GOV
}

function OwnOf(status: seq<char>): Own
{
  if status == "compliant" then COMPLIANT else if status == "unknown" then UNKNOWN_OWN else if status == "shortfall" then SHORTFALL else OTHER_OWN
}

function MarOf(arrangements: seq<char>): MarState
{
  if arrangements == "in-place" then IN_PLACE else if arrangements == "partial" then PARTIAL else if arrangements == "none" then NO_MAR else OTHER_MAR
}

function TravelOf(status: seq<char>): Travel
{
  if status == "compliant" then COMPLIANT_TRAVEL else if status == "partial" then PARTIAL_TRAVEL else OTHER_TRAVEL
}

function AuthScoreOf(auth: Auth, gov: Gov): int
{
  if (if auth == AUTHORISED then 100 else if auth == TRANSITIONAL then 70 else if auth == APPLYING then 50 else 0) + (if gov == STRONG_GOV then 20 else if gov == ADEQUATE_GOV then 10 else 0) > 100 then 100 else (if auth == AUTHORISED then 100 else if auth == TRANSITIONAL then 70 else if auth == APPLYING then 50 else 0) + (if gov == STRONG_GOV then 20 else if gov == ADEQUATE_GOV then 10 else 0)
}

function OwnScoreOf(own: Own): int
{
  if own == COMPLIANT then 100 else if own == UNKNOWN_OWN then 50 else 0
}

function WpScoreOf(notRequired: bool): int
{
  if notRequired then 100 else 50
}

function MarScoreOf(mar: MarState): int
{
  if mar == IN_PLACE then 100 else if mar == PARTIAL then 50 else 0
}

function TravelScoreOf(travel: Travel): int
{
  if travel == COMPLIANT_TRAVEL then 100 else if travel == PARTIAL_TRAVEL then 50 else 0
}

function GradeOf(sum: int): Grade
{
  if sum >= 440 then GA else if sum >= 360 then GB else if sum >= 280 then GC else if sum >= 200 then GD else GF
}

function GapsOf(authScore: int, ownScore: int, wpScore: int, marScore: int, trScore: int): seq<Gap>
{
  (if authScore < 75 then [GAP_AUTH] else []) + (if ownScore < 75 then [GAP_OWN] else []) + (if wpScore < 75 then [GAP_WP] else []) + (if marScore < 75 then [GAP_MAR] else []) + (if trScore < 75 then [GAP_TRAVEL] else [])
}

function RecOf(grade: Grade): Rec
{
  if grade == GA then REC_A else if grade == GB then REC_B else if grade == GC then REC_C else if grade == GD then REC_D else REC_F
}

function FlagsOf(auth: Auth, mar: MarState, own: Own): seq<Flag>
{
  (if auth == TRANSITIONAL then [TRANSITIONAL_FLAG] else []) + (if mar == NO_MAR then [NO_MAR_FLAG] else []) + (if own == SHORTFALL then [SHORTFALL_FLAG] else [])
}

function RawServicesCount(hasServices: bool, rawServices: seq<seq<char>>): int
{
  |ServicesOf(hasServices, rawServices)|
}

function RawAuthScore(hasStatus: bool, rawStatus: seq<char>, hasGov: bool, rawGov: seq<char>): int
{
  AuthScoreOf(AuthOf(StatusOf(hasStatus, rawStatus)), GovOf(MaturityOf(hasGov, rawGov)))
}

function RawOwnScore(hasOwn: bool, rawOwn: seq<char>): int
{
  OwnScoreOf(OwnOf(OwnStatusOf(hasOwn, rawOwn)))
}

function RawWpScore(hasWp: bool, rawWp: RawBool): int
{
  WpScoreOf(WhitepaperNotRequiredOf(hasWp, rawWp))
}

function RawMarScore(hasMar: bool, rawMar: seq<char>): int
{
  MarScoreOf(MarOf(ArrangementsOf(hasMar, rawMar)))
}

function RawTravelScore(hasTravel: bool, rawTravel: seq<char>): int
{
  TravelScoreOf(TravelOf(TravelStatusOf(hasTravel, rawTravel)))
}

function RawSum(hasStatus: bool, rawStatus: seq<char>, hasGov: bool, rawGov: seq<char>, hasOwn: bool, rawOwn: seq<char>, hasWp: bool, rawWp: RawBool, hasMar: bool, rawMar: seq<char>, hasTravel: bool, rawTravel: seq<char>): int
{
  RawAuthScore(hasStatus, rawStatus, hasGov, rawGov) + RawOwnScore(hasOwn, rawOwn) + RawWpScore(hasWp, rawWp) + RawMarScore(hasMar, rawMar) + RawTravelScore(hasTravel, rawTravel)
}

function RawGrade(hasStatus: bool, rawStatus: seq<char>, hasGov: bool, rawGov: seq<char>, hasOwn: bool, rawOwn: seq<char>, hasWp: bool, rawWp: RawBool, hasMar: bool, rawMar: seq<char>, hasTravel: bool, rawTravel: seq<char>): Grade
{
  GradeOf(RawSum(hasStatus, rawStatus, hasGov, rawGov, hasOwn, rawOwn, hasWp, rawWp, hasMar, rawMar, hasTravel, rawTravel))
}

function RawGaps(hasStatus: bool, rawStatus: seq<char>, hasGov: bool, rawGov: seq<char>, hasOwn: bool, rawOwn: seq<char>, hasWp: bool, rawWp: RawBool, hasMar: bool, rawMar: seq<char>, hasTravel: bool, rawTravel: seq<char>): seq<Gap>
{
  GapsOf(RawAuthScore(hasStatus, rawStatus, hasGov, rawGov), RawOwnScore(hasOwn, rawOwn), RawWpScore(hasWp, rawWp), RawMarScore(hasMar, rawMar), RawTravelScore(hasTravel, rawTravel))
}

function RawRec(hasStatus: bool, rawStatus: seq<char>, hasGov: bool, rawGov: seq<char>, hasOwn: bool, rawOwn: seq<char>, hasWp: bool, rawWp: RawBool, hasMar: bool, rawMar: seq<char>, hasTravel: bool, rawTravel: seq<char>): Rec
{
  RecOf(RawGrade(hasStatus, rawStatus, hasGov, rawGov, hasOwn, rawOwn, hasWp, rawWp, hasMar, rawMar, hasTravel, rawTravel))
}

function RawFlags(hasStatus: bool, rawStatus: seq<char>, hasOwn: bool, rawOwn: seq<char>, hasMar: bool, rawMar: seq<char>): seq<Flag>
{
  FlagsOf(AuthOf(StatusOf(hasStatus, rawStatus)), MarOf(ArrangementsOf(hasMar, rawMar)), OwnOf(OwnStatusOf(hasOwn, rawOwn)))
}

lemma RawDefaultLemma()
  ensures StatusOf(false, "") == "none"
  ensures MaturityOf(false, "") == "weak"
  ensures OwnStatusOf(false, "") == "unknown"
  ensures ArrangementsOf(false, "") == "none"
  ensures TravelStatusOf(false, "") == "none"
  ensures WhitepaperNotRequiredOf(false, RBoolOther) == true
  ensures AuthOf(StatusOf(false, "")) == NO_AUTH
  ensures MarOf(ArrangementsOf(false, "")) == NO_MAR
{
}

method TwinComputeRaw(
  hasServices: bool, rawServices: seq<seq<char>>,
  hasStatus: bool, rawStatus: seq<char>,
  hasGov: bool, rawGov: seq<char>,
  hasOwn: bool, rawOwn: seq<char>,
  hasWp: bool, rawWp: RawBool,
  hasMar: bool, rawMar: seq<char>,
  hasTravel: bool, rawTravel: seq<char>
) returns (o: Out)
  // SPEC R1
  ensures o.authorization_score == RawAuthScore(hasStatus, rawStatus, hasGov, rawGov)
  // SPEC R2
  ensures o.own_funds_score == RawOwnScore(hasOwn, rawOwn)
  // SPEC R3
  ensures o.whitepaper_score == RawWpScore(hasWp, rawWp)
  // SPEC R4
  ensures o.mar_score == RawMarScore(hasMar, rawMar)
  // SPEC R5
  ensures o.travel_rule_score == RawTravelScore(hasTravel, rawTravel)
  // SPEC R6
  ensures o.readiness_grade == RawGrade(hasStatus, rawStatus, hasGov, rawGov, hasOwn, rawOwn, hasWp, rawWp, hasMar, rawMar, hasTravel, rawTravel)
  // SPEC R7
  ensures o.gaps == RawGaps(hasStatus, rawStatus, hasGov, rawGov, hasOwn, rawOwn, hasWp, rawWp, hasMar, rawMar, hasTravel, rawTravel)
  // SPEC R8
  ensures o.primary_recommendation == RawRec(hasStatus, rawStatus, hasGov, rawGov, hasOwn, rawOwn, hasWp, rawWp, hasMar, rawMar, hasTravel, rawTravel)
  // SPEC R9
  ensures o.services_count == RawServicesCount(hasServices, rawServices)
  // SPEC R10
  ensures o.compliance_flags == RawFlags(hasStatus, rawStatus, hasOwn, rawOwn, hasMar, rawMar)
  // SPEC R11
  ensures o.secondary_recommendations == []
  // SPEC R12
  ensures o.reference_version == REFERENCE_VERSION
  // SPEC R13
  ensures o.note == NOTE
{
  var services := ServicesOf(hasServices, rawServices);
  var status := StatusOf(hasStatus, rawStatus);
  var maturity := MaturityOf(hasGov, rawGov);
  var ownStatus := OwnStatusOf(hasOwn, rawOwn);
  var notRequired := WhitepaperNotRequiredOf(hasWp, rawWp);
  var arrangements := ArrangementsOf(hasMar, rawMar);
  var travelStatus := TravelStatusOf(hasTravel, rawTravel);
  var auth := AuthOf(status);
  var gov := GovOf(maturity);
  var own := OwnOf(ownStatus);
  var mar := MarOf(arrangements);
  var travel := TravelOf(travelStatus);
  o := TwinCompute(auth, gov, own, notRequired, mar, travel, |services|);
  assert o.authorization_score == RawAuthScore(hasStatus, rawStatus, hasGov, rawGov);
  assert o.own_funds_score == RawOwnScore(hasOwn, rawOwn);
  assert o.whitepaper_score == RawWpScore(hasWp, rawWp);
  assert o.mar_score == RawMarScore(hasMar, rawMar);
  assert o.travel_rule_score == RawTravelScore(hasTravel, rawTravel);
  assert o.readiness_grade == RawGrade(hasStatus, rawStatus, hasGov, rawGov, hasOwn, rawOwn, hasWp, rawWp, hasMar, rawMar, hasTravel, rawTravel);
  assert o.gaps == RawGaps(hasStatus, rawStatus, hasGov, rawGov, hasOwn, rawOwn, hasWp, rawWp, hasMar, rawMar, hasTravel, rawTravel);
  assert o.primary_recommendation == RawRec(hasStatus, rawStatus, hasGov, rawGov, hasOwn, rawOwn, hasWp, rawWp, hasMar, rawMar, hasTravel, rawTravel);
  assert o.services_count == RawServicesCount(hasServices, rawServices);
  assert o.compliance_flags == RawFlags(hasStatus, rawStatus, hasOwn, rawOwn, hasMar, rawMar);
  assert o.secondary_recommendations == [];
  assert o.reference_version == REFERENCE_VERSION;
  assert o.note == NOTE;
}

method RawPostconditionConsumer(
  hasServices: bool, rawServices: seq<seq<char>>,
  hasStatus: bool, rawStatus: seq<char>,
  hasGov: bool, rawGov: seq<char>,
  hasOwn: bool, rawOwn: seq<char>,
  hasWp: bool, rawWp: RawBool,
  hasMar: bool, rawMar: seq<char>,
  hasTravel: bool, rawTravel: seq<char>
)
{
  var o := TwinComputeRaw(hasServices, rawServices, hasStatus, rawStatus, hasGov, rawGov, hasOwn, rawOwn, hasWp, rawWp, hasMar, rawMar, hasTravel, rawTravel);
  assert o.authorization_score == RawAuthScore(hasStatus, rawStatus, hasGov, rawGov);
  assert o.own_funds_score == RawOwnScore(hasOwn, rawOwn);
  assert o.whitepaper_score == RawWpScore(hasWp, rawWp);
  assert o.mar_score == RawMarScore(hasMar, rawMar);
  assert o.travel_rule_score == RawTravelScore(hasTravel, rawTravel);
  assert o.readiness_grade == RawGrade(hasStatus, rawStatus, hasGov, rawGov, hasOwn, rawOwn, hasWp, rawWp, hasMar, rawMar, hasTravel, rawTravel);
  assert o.gaps == RawGaps(hasStatus, rawStatus, hasGov, rawGov, hasOwn, rawOwn, hasWp, rawWp, hasMar, rawMar, hasTravel, rawTravel);
  assert o.primary_recommendation == RawRec(hasStatus, rawStatus, hasGov, rawGov, hasOwn, rawOwn, hasWp, rawWp, hasMar, rawMar, hasTravel, rawTravel);
  assert o.services_count == RawServicesCount(hasServices, rawServices);
  assert o.compliance_flags == RawFlags(hasStatus, rawStatus, hasOwn, rawOwn, hasMar, rawMar);
  assert o.secondary_recommendations == [];
  assert o.reference_version == REFERENCE_VERSION;
  assert o.note == NOTE;
}

method ConcreteRawConsumer()
{
  var emptyText: seq<char> := [];
  var emptyServices: seq<seq<char>> := [];

  var z := TwinComputeRaw(false, emptyServices, false, emptyText, false, emptyText, false, emptyText, false, RBoolFalse, false, emptyText, false, emptyText);
  assert z.authorization_score == 0;
  assert z.own_funds_score == 50;
  assert z.whitepaper_score == 100;
  assert z.mar_score == 0;
  assert z.travel_rule_score == 0;
  assert z.readiness_grade == GF;
  assert z.gaps == [GAP_AUTH, GAP_OWN, GAP_MAR, GAP_TRAVEL];
  assert z.primary_recommendation == REC_F;
  assert z.services_count == 0;
  assert z.compliance_flags == [NO_MAR_FLAG];

  var fullServices: seq<seq<char>> := ["a", "b", "c"];
  var a := TwinComputeRaw(true, fullServices, true, "authorised", true, "strong", true, "compliant", true, RBoolFalse, true, "in-place", true, "compliant");
  assert a.authorization_score == 100;
  assert a.own_funds_score == 100;
  assert a.whitepaper_score == 100;
  assert a.mar_score == 100;
  assert a.travel_rule_score == 100;
  assert a.readiness_grade == GA;
  assert a.gaps == [];
  assert a.services_count == 3;
  assert a.compliance_flags == [];

  var d := TwinComputeRaw(true, emptyServices, true, "none", true, "weak", true, "unknown", true, RBoolFalse, true, "none", true, "none");
  assert d.authorization_score == z.authorization_score;
  assert d.own_funds_score == z.own_funds_score;
  assert d.whitepaper_score == z.whitepaper_score;
  assert d.mar_score == z.mar_score;
  assert d.travel_rule_score == z.travel_rule_score;
  assert d.readiness_grade == z.readiness_grade;
  assert d.gaps == z.gaps;
  assert d.compliance_flags == z.compliance_flags;

  var wTrue := TwinComputeRaw(false, emptyServices, false, emptyText, false, emptyText, false, emptyText, true, RBoolTrue, false, emptyText, false, emptyText);
  assert wTrue.whitepaper_score == 50;
  var wOther := TwinComputeRaw(false, emptyServices, false, emptyText, false, emptyText, false, emptyText, true, RBoolOther, false, emptyText, false, emptyText);
  assert wOther.whitepaper_score == 50;

  var t := TwinComputeRaw(false, emptyServices, true, "transitional", true, "adequate", true, "shortfall", false, RBoolFalse, true, "partial", true, "partial");
  assert t.authorization_score == 80;
  assert t.own_funds_score == 0;
  assert t.whitepaper_score == 100;
  assert t.mar_score == 50;
  assert t.travel_rule_score == 50;
  assert t.readiness_grade == GC;
  assert t.gaps == [GAP_OWN, GAP_MAR, GAP_TRAVEL];
  assert t.compliance_flags == [TRANSITIONAL_FLAG, SHORTFALL_FLAG];
  assert t.primary_recommendation == REC_C;
}
