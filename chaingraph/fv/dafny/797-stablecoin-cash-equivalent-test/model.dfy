// Holder-side cash-equivalent classification test for a single declared stablecoin
// holding under a proposed cash-equivalents update. The input is a tagged value:
// objects carry named fields, numbers carry their decimal text, and a missing
// field is distinct from null. Declared terms only are evaluated; six criteria
// are each PASS, FAIL or NOT_DETERMINABLE, and the classification is collective.

datatype Val = Missing | Null | Bool(b: bool) | Num(t: string) | Str(s: string)
             | Arr | Obj(fs: seq<(string, Val)>) | Other(t: string)
datatype OptBool = NoBool | SomeBool(b: bool)
datatype OptStr = NoStr | SomeStr(s: string)
datatype OptNum = NoNum | SomeNum(r: real, negZero: bool)
datatype Parsed = PBad | PVal(r: real, negZero: bool)
datatype Scan = Scan(val: int, rest: string, count: nat)
datatype Status = Pass | Fail | NotDeterminable
datatype CriterionId = C1OnDemandContractualRedemption | C2DirectIssuerRedemptionKnown
  | C3NoSignificantFeesRestrictions | C4SegregatedShortTermReserves
  | C5ShortTermOriginalMaturity | C6LawsAndRegulations
datatype ReasonCode =
    OnDemandTermNotDeterminable | OnDemandContractualRedemptionDeclared | RedemptionNotOnDemand
  | NoDirectIssuerRedemptionRight | RedemptionAmountNotKnown
  | AccessViaIntermediaryOnlySecondaryMarketShape | DirectIssuerTermsNotDeterminable
  | DirectIssuerRedemptionKnownAmountDeclared
  | RedemptionGatesOrSuspensionTermsDeclared | RestrictionTermsNotDeterminable
  | DeclaredRedemptionFeesExceedSignificanceThreshold
  | DeclaredRedemptionMinimumExceedsSignificanceThreshold
  | NoSignificantFeesOrRestrictionsDeclared
  | ReserveTermsNotDeterminable | SegregatedOneToOneShortTermLiquidReservesDeclared
  | ReservesNotOneToOneShortTermLiquid
  | OnDemandRedemptionWithQualifyingReservesNoMaturityRequired
  | OnDemandRedemptionWithoutQualifyingReserves | OriginalMaturityNotDeclared
  | OriginalMaturityWithinDeclaredShortTermConvention
  | OriginalMaturityExceedsDeclaredShortTermConvention
  | LegalTreatmentTermsNotDeterminable
  | DeclaredLawOrRegulationProhibitsCashEquivalentTreatment
  | NoDeclaredLegalProhibitionOnTreatment
datatype TermName = HolderHasDirectIssuerRedemption | RedemptionOnDemand
  | RedemptionAmountKnown | GatesOrSuspensionTerms | AccessViaIntermediaryOnly
  | IssuerReserveShortTermLiquidOneToOne | LawsProhibitCashEquivalentTreatment
  | RedemptionFeesBp | RedemptionMinMinor | OriginalMaturityDays | TokenLabel
datatype Warning = RefusedInputShape | RefusedProfileNotPinned
  | InvalidRequiredHolderHasDirectIssuerRedemption | InvalidRequiredRedemptionOnDemand
  | InvalidRequiredRedemptionAmountKnown | InvalidRequiredGatesOrSuspensionTerms
  | InvalidRequiredAccessViaIntermediaryOnly
  | InvalidRequiredIssuerReserveShortTermLiquidOneToOne
  | InvalidOptionalRedemptionFeesBp | InvalidOptionalRedemptionMinMinor
  | InvalidOptionalOriginalMaturityDays | InvalidOptionalTokenLabel
  | ClassificationDoesNotMeet | ClassificationNotDeterminableWarning
  | ContradictoryDirectRightWithIntermediaryOnlyAccess
datatype RefusalReason = InputNotAnObject | HoldingObjectMissing
  | ProfileNotPinnedForThisNode | DeclaredTermsShapeInvalid
datatype Profile = FasbProposed2026_08
datatype Classification = MeetsProposedExamples | DoesNotMeet | ClassificationNotDeterminable
datatype ClassificationLabel = MeetsLabel | DoesNotMeetLabel | NotDeterminableLabel
datatype Criterion = Criterion(criterion: CriterionId, status: Status, reason_code: ReasonCode, input_refs: seq<TermName>)
datatype CriterionShort = CriterionShort(criterion: CriterionId, status: Status, reason_code: ReasonCode)
datatype Disclosure = Disclosure(disclosure: string, applies: string, status: string, scope_note: string)
datatype HoldingDeclared = HoldingDeclared(token_label: OptStr,
  holder_has_direct_issuer_redemption: OptBool, redemption_on_demand: OptBool,
  redemption_amount_known: OptBool, redemption_fees_bp: OptNum,
  redemption_min_minor: OptNum, gates_or_suspension_terms: OptBool,
  access_via_intermediary_only: OptBool, original_maturity_days: OptNum,
  issuer_reserve_short_term_liquid_one_to_one: OptBool,
  laws_prohibit_cash_equivalent_treatment: OptBool)
datatype PolicyDeclared = PolicyDeclared(significant_fees_bp: OptNum,
  significant_min_minor: OptNum, short_term_maturity_days_max: OptNum, policy_note: string)
datatype Export = Export(node: string, mcp_name: string, profile: Profile,
  profile_status: string, comment_deadline: string, declared_terms: HoldingDeclared,
  criteria: seq<CriterionShort>, classification: Classification,
  disclosure_checklist: seq<Disclosure>, exporter: string)
datatype Out =
    RefusedSimple(refused: bool, refusal_reason: RefusalReason, warnings: seq<Warning>)
  | RefusedProfile(refused: bool, refusal_reason: RefusalReason, pinned_profiles: seq<Profile>, warnings: seq<Warning>)
  | RefusedTerms(refused: bool, refusal_reason: RefusalReason, refused_terms: seq<TermName>, warnings: seq<Warning>)
  | Success(refused: bool, warnings: seq<Warning>, profile: Profile, profile_status: string,
      status_note: string, holding_declared: HoldingDeclared, policy_declared: PolicyDeclared,
      criteria: seq<Criterion>, classification: Classification, classification_label: ClassificationLabel,
      opinion_boundary: string, disclosure_checklist: seq<Disclosure>,
      policy_mandate_export: Export)

// Elementary extraction: first field with the given name, Missing when absent
// or when the value is not an object.
function {:opaque} GetFs(fs: seq<(string, Val)>, key: string): Val
  decreases |fs|
{ if |fs| == 0 then Missing else if fs[0].0 == key then fs[0].1 else GetFs(fs[1..], key) }
function {:opaque} Get(v: Val, key: string): Val
{ if v.Obj? then GetFs(v.fs, key) else Missing }
function {:opaque} BoolTermVal(v: Val): OptBool
{ if v.Bool? then SomeBool(v.b) else NoBool }
function {:opaque} StrOf(v: Val): string
{ if v.Str? then v.s else "" }

// Length in UTF-16 code units: code points above the basic plane count twice.
function {:opaque} Utf16Len(s: string): int
  decreases |s|
{ if |s| == 0 then 0 else (if (s[0] as int) > 65535 then 2 else 1) + Utf16Len(s[1..]) }

// Exact decimal parsing of number text (sign, digits, fraction, exponent).
// Non-finite spellings and malformed text parse to PBad.
function {:opaque} Pow10(n: int): real
  requires n >= 0
  ensures Pow10(n) > 0.0
  decreases n
{ if n == 0 then 1.0 else 10.0 * Pow10(n - 1) }
function {:opaque} Pow10Int(n: int): int
  requires n >= 0
  ensures Pow10Int(n) > 0
  decreases n
{ if n == 0 then 1 else 10 * Pow10Int(n - 1) }
function {:opaque} IsDigit(c: char): bool { '0' <= c && c <= '9' }
function {:opaque} ScanDigits(s: string): Scan
  decreases |s|
{
  if |s| > 0 && IsDigit(s[0]) then
    var rest := ScanDigits(s[1..]);
    Scan((s[0] as int) - ('0' as int) + 10 * 0 + rest.val + ((s[0] as int) - ('0' as int)) * (Pow10Int(rest.count) - 1), rest.rest, rest.count + 1)
  else Scan(0, s, 0)
}

function {:opaque} ParseUnsigned(s: string): Parsed
{
  var intPart := ScanDigits(s);
  var afterInt := intPart.rest;
  var fracPart := if |afterInt| > 0 && afterInt[0] == '.' then ScanDigits(afterInt[1..]) else Scan(0, afterInt, 0);
  var afterFrac := fracPart.rest;
  var expSign := if |afterFrac| > 1 && (afterFrac[0] == 'e' || afterFrac[0] == 'E') && afterFrac[1] == '-' then -1
                 else if |afterFrac| > 1 && (afterFrac[0] == 'e' || afterFrac[0] == 'E') && afterFrac[1] == '+' then 1
                 else if |afterFrac| > 0 && (afterFrac[0] == 'e' || afterFrac[0] == 'E') then 1 else 0;
  var expText := if expSign == 0 then ""
                 else if |afterFrac| > 1 && (afterFrac[1] == '-' || afterFrac[1] == '+') then afterFrac[2..]
                 else afterFrac[1..];
  var expPart := ScanDigits(expText);
  var mantissa := intPart.val * Pow10Int(fracPart.count) + fracPart.val;
  var scale := expSign * expPart.val - fracPart.count;
  if intPart.count + fracPart.count == 0 then PBad
  else if expSign == 0 && afterFrac != "" then PBad
  else if expSign != 0 && (expPart.count == 0 || expPart.rest != "") then PBad
  else if scale >= 0 then PVal((mantissa as real) * Pow10(scale), false)
  else PVal((mantissa as real) / Pow10(-scale), false)
}
function {:opaque} ParseNum(t: string): Parsed
{
  if t == "NaN" || t == "Infinity" || t == "-Infinity" || t == "" then PBad
  else if t[0] == '-' then
    var p := ParseUnsigned(t[1..]);
    if p.PVal? then PVal(-p.r, p.r == 0.0) else PBad
  else if t[0] == '+' then ParseUnsigned(t[1..])
  else ParseUnsigned(t)
}
function {:opaque} ParsedOf(v: Val): Parsed
{ if v.Num? then ParseNum(v.t) else PBad }
function {:opaque} ParsedR(v: Val): real
{ match ParsedOf(v) case PVal(r, nz) => r case PBad => 0.0 }
function {:opaque} ParsedNegZero(v: Val): bool
{ match ParsedOf(v) case PVal(r, nz) => nz case PBad => false }
function {:opaque} OptNumR(o: OptNum): real
{ match o case SomeNum(r, nz) => r case NoNum => 0.0 }
function {:opaque} IsFalsy(v: Val): bool
{
  v.Missing? || v.Null? || (v.Bool? && !v.b) ||
  (v.Num? && (v.t == "0" || v.t == "-0" || v.t == "NaN")) ||
  (v.Str? && v.s == "") || (v.Other? && v.t == "bigint:0")
}
// Elementary declared-shape checks for a single term.
function {:opaque} InvalidBoolTerm(v: Val): bool { v != Missing && !v.Bool? }
function {:opaque} InvalidNumTerm(v: Val): bool
{ v != Missing && !(v.Num? && ParsedOf(v).PVal? && ParsedR(v) >= 0.0) }
function {:opaque} InvalidTokenLabel(v: Val): bool
{ v != Missing && !(v.Str? && Utf16Len(StrOf(v)) >= 1 && Utf16Len(StrOf(v)) <= 64) }
// Elementary extraction of declared terms and policy parameters.
function {:opaque} HField(pp: Val, key: string): Val { Get(Get(pp, "holding"), key) }
function {:opaque} PField(pp: Val, key: string): Val { Get(Get(pp, "policy"), key) }
function {:opaque} DirectTerm(pp: Val): OptBool { BoolTermVal(HField(pp, "holder_has_direct_issuer_redemption")) }
function {:opaque} OnDemandTerm(pp: Val): OptBool { BoolTermVal(HField(pp, "redemption_on_demand")) }
function {:opaque} KnownTerm(pp: Val): OptBool { BoolTermVal(HField(pp, "redemption_amount_known")) }
function {:opaque} GatesTerm(pp: Val): OptBool { BoolTermVal(HField(pp, "gates_or_suspension_terms")) }
function {:opaque} ViaTerm(pp: Val): OptBool { BoolTermVal(HField(pp, "access_via_intermediary_only")) }
function {:opaque} ReservesTerm(pp: Val): OptBool { BoolTermVal(HField(pp, "issuer_reserve_short_term_liquid_one_to_one")) }
function {:opaque} LawsTerm(pp: Val): OptBool { BoolTermVal(HField(pp, "laws_prohibit_cash_equivalent_treatment")) }
function {:opaque} EchoNum(v: Val): OptNum
{ if v == Missing then NoNum else SomeNum(ParsedR(v), ParsedNegZero(v)) }
function {:opaque} TokenEcho(v: Val): OptStr
{ if v.Str? then SomeStr(StrOf(v)) else NoStr }
function {:opaque} PolicyNum(v: Val, fallback: real): OptNum
{ if v.Num? && ParsedOf(v).PVal? && ParsedR(v) >= 0.0
  then SomeNum(ParsedR(v), ParsedNegZero(v)) else SomeNum(fallback, false) }

function {:opaque} DisclosureChecklist(): seq<Disclosure>
{ [Disclosure("cash_equivalents_accounting_policy", "all_entities", "retained_existing", "policy for determining which items are treated as cash equivalents"),
      Disclosure("significant_components_of_cash_equivalents_annual", "all_entities_presenting_cash_equivalents", "proposed_new", "annual reporting periods: significant components (named in the text: treasury bills, commercial paper, stablecoins, money market funds) and related amounts of each component presented as cash equivalents"),
      Disclosure("transition_modified_prospective_examples_reconciliation", "entities_applying_the_examples", "proposed", "reconciliation of opening cash, cash equivalents, restricted cash and restricted cash equivalents before and after adoption, in each interim period (if applicable) and the annual year of adoption"),
      Disclosure("transition_nature_and_reason_for_change", "entities_applying_the_examples", "proposed", "nature of and reason for the change in accounting principle"),
      Disclosure("components_disclosure_transition_prospective", "all_entities_first_applying", "proposed", "significant-components disclosure applied prospectively as of the end of the annual reporting period of first application")] }

function ComputeValue(pp: Val): Out
{
  if IsFalsy(pp) then RefusedSimple(true, HoldingObjectMissing, [RefusedInputShape])
  else if !pp.Obj? then RefusedSimple(true, InputNotAnObject, [RefusedInputShape])
  else if !Get(pp, "holding").Obj? then RefusedSimple(true, HoldingObjectMissing, [RefusedInputShape])
  else if Get(pp, "profile") != Str("fasb_proposed_2026_08") then
    RefusedProfile(true, ProfileNotPinnedForThisNode, [FasbProposed2026_08], [RefusedProfileNotPinned])
  else if (InvalidBoolTerm(HField(pp, "holder_has_direct_issuer_redemption")) || InvalidBoolTerm(HField(pp, "redemption_on_demand")) || InvalidBoolTerm(HField(pp, "redemption_amount_known")) || InvalidBoolTerm(HField(pp, "gates_or_suspension_terms")) || InvalidBoolTerm(HField(pp, "access_via_intermediary_only")) || InvalidBoolTerm(HField(pp, "issuer_reserve_short_term_liquid_one_to_one")) || InvalidNumTerm(HField(pp, "redemption_fees_bp")) || InvalidNumTerm(HField(pp, "redemption_min_minor")) || InvalidNumTerm(HField(pp, "original_maturity_days")) || InvalidTokenLabel(HField(pp, "token_label"))) then
    RefusedTerms(true, DeclaredTermsShapeInvalid, (if InvalidBoolTerm(HField(pp, "holder_has_direct_issuer_redemption")) then [HolderHasDirectIssuerRedemption] else []) + (if InvalidBoolTerm(HField(pp, "redemption_on_demand")) then [RedemptionOnDemand] else []) + (if InvalidBoolTerm(HField(pp, "redemption_amount_known")) then [RedemptionAmountKnown] else []) + (if InvalidBoolTerm(HField(pp, "gates_or_suspension_terms")) then [GatesOrSuspensionTerms] else []) + (if InvalidBoolTerm(HField(pp, "access_via_intermediary_only")) then [AccessViaIntermediaryOnly] else []) + (if InvalidBoolTerm(HField(pp, "issuer_reserve_short_term_liquid_one_to_one")) then [IssuerReserveShortTermLiquidOneToOne] else []) + (if InvalidNumTerm(HField(pp, "redemption_fees_bp")) then [RedemptionFeesBp] else []) + (if InvalidNumTerm(HField(pp, "redemption_min_minor")) then [RedemptionMinMinor] else []) + (if InvalidNumTerm(HField(pp, "original_maturity_days")) then [OriginalMaturityDays] else []) + (if InvalidTokenLabel(HField(pp, "token_label")) then [TokenLabel] else []), (if InvalidBoolTerm(HField(pp, "holder_has_direct_issuer_redemption")) then [InvalidRequiredHolderHasDirectIssuerRedemption] else []) + (if InvalidBoolTerm(HField(pp, "redemption_on_demand")) then [InvalidRequiredRedemptionOnDemand] else []) + (if InvalidBoolTerm(HField(pp, "redemption_amount_known")) then [InvalidRequiredRedemptionAmountKnown] else []) + (if InvalidBoolTerm(HField(pp, "gates_or_suspension_terms")) then [InvalidRequiredGatesOrSuspensionTerms] else []) + (if InvalidBoolTerm(HField(pp, "access_via_intermediary_only")) then [InvalidRequiredAccessViaIntermediaryOnly] else []) + (if InvalidBoolTerm(HField(pp, "issuer_reserve_short_term_liquid_one_to_one")) then [InvalidRequiredIssuerReserveShortTermLiquidOneToOne] else []) + (if InvalidNumTerm(HField(pp, "redemption_fees_bp")) then [InvalidOptionalRedemptionFeesBp] else []) + (if InvalidNumTerm(HField(pp, "redemption_min_minor")) then [InvalidOptionalRedemptionMinMinor] else []) + (if InvalidNumTerm(HField(pp, "original_maturity_days")) then [InvalidOptionalOriginalMaturityDays] else []) + (if InvalidTokenLabel(HField(pp, "token_label")) then [InvalidOptionalTokenLabel] else []))
  else
    var s1: Status := (if OnDemandTerm(pp) == NoBool then NotDeterminable else if OnDemandTerm(pp) == SomeBool(true) then Pass else Fail);
    var r1: ReasonCode := (if OnDemandTerm(pp) == NoBool then OnDemandTermNotDeterminable else if OnDemandTerm(pp) == SomeBool(true) then OnDemandContractualRedemptionDeclared else RedemptionNotOnDemand);
    var s2: Status := (if (DirectTerm(pp) == SomeBool(false) || KnownTerm(pp) == SomeBool(false) || ViaTerm(pp) == SomeBool(true)) then Fail else if (DirectTerm(pp) == NoBool || KnownTerm(pp) == NoBool || ViaTerm(pp) == NoBool) then NotDeterminable else Pass);
    var r2: ReasonCode := (if (DirectTerm(pp) == SomeBool(false) || KnownTerm(pp) == SomeBool(false) || ViaTerm(pp) == SomeBool(true)) then (if DirectTerm(pp) == SomeBool(false) then NoDirectIssuerRedemptionRight else if KnownTerm(pp) == SomeBool(false) then RedemptionAmountNotKnown else AccessViaIntermediaryOnlySecondaryMarketShape) else if (DirectTerm(pp) == NoBool || KnownTerm(pp) == NoBool || ViaTerm(pp) == NoBool) then DirectIssuerTermsNotDeterminable else DirectIssuerRedemptionKnownAmountDeclared);
    var s3: Status := (if GatesTerm(pp) == SomeBool(true) then Fail else if GatesTerm(pp) == NoBool then NotDeterminable else if (HField(pp, "redemption_fees_bp") != Missing && ParsedR(HField(pp, "redemption_fees_bp")) > OptNumR(PolicyNum(PField(pp, "significant_fees_bp"), 25.0))) then Fail else if (HField(pp, "redemption_min_minor") != Missing && ParsedR(HField(pp, "redemption_min_minor")) > OptNumR(PolicyNum(PField(pp, "significant_min_minor"), 1000000.0))) then Fail else Pass);
    var r3: ReasonCode := (if GatesTerm(pp) == SomeBool(true) then RedemptionGatesOrSuspensionTermsDeclared else if GatesTerm(pp) == NoBool then RestrictionTermsNotDeterminable else if (HField(pp, "redemption_fees_bp") != Missing && ParsedR(HField(pp, "redemption_fees_bp")) > OptNumR(PolicyNum(PField(pp, "significant_fees_bp"), 25.0))) then DeclaredRedemptionFeesExceedSignificanceThreshold else if (HField(pp, "redemption_min_minor") != Missing && ParsedR(HField(pp, "redemption_min_minor")) > OptNumR(PolicyNum(PField(pp, "significant_min_minor"), 1000000.0))) then DeclaredRedemptionMinimumExceedsSignificanceThreshold else NoSignificantFeesOrRestrictionsDeclared);
    var s4: Status := (if ReservesTerm(pp) == NoBool then NotDeterminable else if ReservesTerm(pp) == SomeBool(true) then Pass else Fail);
    var r4: ReasonCode := (if ReservesTerm(pp) == NoBool then ReserveTermsNotDeterminable else if ReservesTerm(pp) == SomeBool(true) then SegregatedOneToOneShortTermLiquidReservesDeclared else ReservesNotOneToOneShortTermLiquid);
    var s5: Status := (if HField(pp, "original_maturity_days") == Missing then (if OnDemandTerm(pp) == SomeBool(true) && ReservesTerm(pp) == SomeBool(true) then Pass else if OnDemandTerm(pp) == SomeBool(true) && ReservesTerm(pp) == SomeBool(false) then Fail else NotDeterminable) else if ParsedR(HField(pp, "original_maturity_days")) <= OptNumR(PolicyNum(PField(pp, "short_term_maturity_days_max"), 90.0)) then Pass else Fail);
    var r5: ReasonCode := (if HField(pp, "original_maturity_days") == Missing then (if OnDemandTerm(pp) == SomeBool(true) && ReservesTerm(pp) == SomeBool(true) then OnDemandRedemptionWithQualifyingReservesNoMaturityRequired else if OnDemandTerm(pp) == SomeBool(true) && ReservesTerm(pp) == SomeBool(false) then OnDemandRedemptionWithoutQualifyingReserves else OriginalMaturityNotDeclared) else if ParsedR(HField(pp, "original_maturity_days")) <= OptNumR(PolicyNum(PField(pp, "short_term_maturity_days_max"), 90.0)) then OriginalMaturityWithinDeclaredShortTermConvention else OriginalMaturityExceedsDeclaredShortTermConvention);
    var s6: Status := (if LawsTerm(pp) == NoBool then NotDeterminable else if LawsTerm(pp) == SomeBool(true) then Fail else Pass);
    var r6: ReasonCode := (if LawsTerm(pp) == NoBool then LegalTreatmentTermsNotDeterminable else if LawsTerm(pp) == SomeBool(true) then DeclaredLawOrRegulationProhibitsCashEquivalentTreatment else NoDeclaredLegalProhibitionOnTreatment);
    var criteria: seq<Criterion> := [Criterion(C1OnDemandContractualRedemption, s1, r1, [RedemptionOnDemand]),
      Criterion(C2DirectIssuerRedemptionKnown, s2, r2, [HolderHasDirectIssuerRedemption, RedemptionAmountKnown, AccessViaIntermediaryOnly]),
      Criterion(C3NoSignificantFeesRestrictions, s3, r3, (if GatesTerm(pp) == SomeBool(true) || GatesTerm(pp) == NoBool then [GatesOrSuspensionTerms] else if (HField(pp, "redemption_fees_bp") != Missing && ParsedR(HField(pp, "redemption_fees_bp")) > OptNumR(PolicyNum(PField(pp, "significant_fees_bp"), 25.0))) then [GatesOrSuspensionTerms, RedemptionFeesBp] else if (HField(pp, "redemption_min_minor") != Missing && ParsedR(HField(pp, "redemption_min_minor")) > OptNumR(PolicyNum(PField(pp, "significant_min_minor"), 1000000.0))) then [GatesOrSuspensionTerms, RedemptionMinMinor] else [GatesOrSuspensionTerms, RedemptionFeesBp, RedemptionMinMinor])),
      Criterion(C4SegregatedShortTermReserves, s4, r4, [IssuerReserveShortTermLiquidOneToOne]),
      Criterion(C5ShortTermOriginalMaturity, s5, r5, (if HField(pp, "original_maturity_days") == Missing && OnDemandTerm(pp) == SomeBool(true) && (ReservesTerm(pp) == SomeBool(true) || ReservesTerm(pp) == SomeBool(false)) then [RedemptionOnDemand, IssuerReserveShortTermLiquidOneToOne] else [OriginalMaturityDays])),
      Criterion(C6LawsAndRegulations, s6, r6, [LawsProhibitCashEquivalentTreatment])];
    var classification :=
      if s1 == Fail || s2 == Fail || s3 == Fail || s4 == Fail || s5 == Fail || s6 == Fail then DoesNotMeet
      else if s1 == NotDeterminable || s2 == NotDeterminable || s3 == NotDeterminable || s4 == NotDeterminable || s5 == NotDeterminable || s6 == NotDeterminable then ClassificationNotDeterminable
      else MeetsProposedExamples;
    var outWarnings: seq<Warning> :=
      (if classification == DoesNotMeet then [ClassificationDoesNotMeet] else if classification == ClassificationNotDeterminable then [ClassificationNotDeterminableWarning] else []) +
      (if ViaTerm(pp) == SomeBool(true) && DirectTerm(pp) == SomeBool(true) then [ContradictoryDirectRightWithIntermediaryOnlyAccess] else []);
    var holdingDeclared: HoldingDeclared := HoldingDeclared(TokenEcho(HField(pp, "token_label")), DirectTerm(pp), OnDemandTerm(pp), KnownTerm(pp),
      EchoNum(HField(pp, "redemption_fees_bp")), EchoNum(HField(pp, "redemption_min_minor")), GatesTerm(pp), ViaTerm(pp),
      EchoNum(HField(pp, "original_maturity_days")), ReservesTerm(pp), LawsTerm(pp));
    var disclosure: seq<Disclosure> := DisclosureChecklist();
    Success(false, outWarnings, FasbProposed2026_08, "proposed",
      "exposure_draft_not_authoritative_comment_period_open_through_2026_11_19",
      holdingDeclared,
      PolicyDeclared(PolicyNum(PField(pp, "significant_fees_bp"), 25.0), PolicyNum(PField(pp, "significant_min_minor"), 1000000.0), PolicyNum(PField(pp, "short_term_maturity_days_max"), 90.0),
      "significance_thresholds_are_declared_policy_parameters_not_values_from_the_pinned_text"),
      criteria, classification,
      if classification == MeetsProposedExamples then MeetsLabel else if classification == DoesNotMeet then DoesNotMeetLabel else NotDeterminableLabel,
      "this_node_applies_an_exposure_draft_to_declared_terms_and_is_not_an_accounting_opinion_presentation_as_cash_equivalents_is_a_policy_election",
      disclosure,
      Export("797-stablecoin-cash-equivalent-test", "check_stablecoin_cash_equiv", FasbProposed2026_08, "proposed",
        "2026-11-19", holdingDeclared,
        [CriterionShort(C1OnDemandContractualRedemption, s1, r1), CriterionShort(C2DirectIssuerRedemptionKnown, s2, r2), CriterionShort(C3NoSignificantFeesRestrictions, s3, r3), CriterionShort(C4SegregatedShortTermReserves, s4, r4), CriterionShort(C5ShortTermOriginalMaturity, s5, r5), CriterionShort(C6LawsAndRegulations, s6, r6)],
        classification, disclosure, "ap2ExportBtn"))
}

// Case predicates for the properties below. They are used only in the
// ensures clauses; the body branches on the same conditions written out in
// ComputeValue, so no helper computes the whole result for both sides.
predicate MissingHoldingCase(pp: Val) { IsFalsy(pp) || (pp.Obj? && !Get(pp, "holding").Obj?) }
predicate NotObjectCase(pp: Val) { !IsFalsy(pp) && !pp.Obj? }
predicate UnpinnedProfileCase(pp: Val) { pp.Obj? && Get(pp, "holding").Obj? && Get(pp, "profile") != Str("fasb_proposed_2026_08") }
predicate AnyInvalidTerm(pp: Val) { InvalidBoolTerm(HField(pp, "holder_has_direct_issuer_redemption")) || InvalidBoolTerm(HField(pp, "redemption_on_demand")) || InvalidBoolTerm(HField(pp, "redemption_amount_known")) || InvalidBoolTerm(HField(pp, "gates_or_suspension_terms")) || InvalidBoolTerm(HField(pp, "access_via_intermediary_only")) || InvalidBoolTerm(HField(pp, "issuer_reserve_short_term_liquid_one_to_one")) || InvalidNumTerm(HField(pp, "redemption_fees_bp")) || InvalidNumTerm(HField(pp, "redemption_min_minor")) || InvalidNumTerm(HField(pp, "original_maturity_days")) || InvalidTokenLabel(HField(pp, "token_label")) }
predicate InvalidTermsCase(pp: Val) { pp.Obj? && Get(pp, "holding").Obj? && Get(pp, "profile") == Str("fasb_proposed_2026_08") && AnyInvalidTerm(pp) }
predicate SuccessCase(pp: Val) { pp.Obj? && Get(pp, "holding").Obj? && Get(pp, "profile") == Str("fasb_proposed_2026_08") && !AnyInvalidTerm(pp) }

// One ensures per line, and each ensures fixes one output field (the first
// five fix the output variant for each case). Composite fields are fixed
// subfield by subfield: holding_declared, policy_declared, each criterion,
// and policy_mandate_export.
method TwinCompute(pp: Val) returns (o: Out)
  ensures MissingHoldingCase(pp) ==> o.RefusedSimple?
  ensures NotObjectCase(pp) ==> o.RefusedSimple?
  ensures UnpinnedProfileCase(pp) ==> o.RefusedProfile?
  ensures InvalidTermsCase(pp) ==> o.RefusedTerms?
  ensures SuccessCase(pp) ==> o.Success?
  ensures (MissingHoldingCase(pp) && o.RefusedSimple?) ==> o.refused == true
  ensures (MissingHoldingCase(pp) && o.RefusedSimple?) ==> o.refusal_reason == HoldingObjectMissing
  ensures (MissingHoldingCase(pp) && o.RefusedSimple?) ==> o.warnings == [RefusedInputShape]
  ensures (NotObjectCase(pp) && o.RefusedSimple?) ==> o.refused == true
  ensures (NotObjectCase(pp) && o.RefusedSimple?) ==> o.refusal_reason == InputNotAnObject
  ensures (NotObjectCase(pp) && o.RefusedSimple?) ==> o.warnings == [RefusedInputShape]
  ensures (UnpinnedProfileCase(pp) && o.RefusedProfile?) ==> o.refused == true
  ensures (UnpinnedProfileCase(pp) && o.RefusedProfile?) ==> o.refusal_reason == ProfileNotPinnedForThisNode
  ensures (UnpinnedProfileCase(pp) && o.RefusedProfile?) ==> o.pinned_profiles == [FasbProposed2026_08]
  ensures (UnpinnedProfileCase(pp) && o.RefusedProfile?) ==> o.warnings == [RefusedProfileNotPinned]
  ensures (InvalidTermsCase(pp) && o.RefusedTerms?) ==> o.refused == true
  ensures (InvalidTermsCase(pp) && o.RefusedTerms?) ==> o.refusal_reason == DeclaredTermsShapeInvalid
  ensures (InvalidTermsCase(pp) && o.RefusedTerms?) ==> o.refused_terms == (if InvalidBoolTerm(HField(pp, "holder_has_direct_issuer_redemption")) then [HolderHasDirectIssuerRedemption] else []) + (if InvalidBoolTerm(HField(pp, "redemption_on_demand")) then [RedemptionOnDemand] else []) + (if InvalidBoolTerm(HField(pp, "redemption_amount_known")) then [RedemptionAmountKnown] else []) + (if InvalidBoolTerm(HField(pp, "gates_or_suspension_terms")) then [GatesOrSuspensionTerms] else []) + (if InvalidBoolTerm(HField(pp, "access_via_intermediary_only")) then [AccessViaIntermediaryOnly] else []) + (if InvalidBoolTerm(HField(pp, "issuer_reserve_short_term_liquid_one_to_one")) then [IssuerReserveShortTermLiquidOneToOne] else []) + (if InvalidNumTerm(HField(pp, "redemption_fees_bp")) then [RedemptionFeesBp] else []) + (if InvalidNumTerm(HField(pp, "redemption_min_minor")) then [RedemptionMinMinor] else []) + (if InvalidNumTerm(HField(pp, "original_maturity_days")) then [OriginalMaturityDays] else []) + (if InvalidTokenLabel(HField(pp, "token_label")) then [TokenLabel] else [])
  ensures (InvalidTermsCase(pp) && o.RefusedTerms?) ==> o.warnings == (if InvalidBoolTerm(HField(pp, "holder_has_direct_issuer_redemption")) then [InvalidRequiredHolderHasDirectIssuerRedemption] else []) + (if InvalidBoolTerm(HField(pp, "redemption_on_demand")) then [InvalidRequiredRedemptionOnDemand] else []) + (if InvalidBoolTerm(HField(pp, "redemption_amount_known")) then [InvalidRequiredRedemptionAmountKnown] else []) + (if InvalidBoolTerm(HField(pp, "gates_or_suspension_terms")) then [InvalidRequiredGatesOrSuspensionTerms] else []) + (if InvalidBoolTerm(HField(pp, "access_via_intermediary_only")) then [InvalidRequiredAccessViaIntermediaryOnly] else []) + (if InvalidBoolTerm(HField(pp, "issuer_reserve_short_term_liquid_one_to_one")) then [InvalidRequiredIssuerReserveShortTermLiquidOneToOne] else []) + (if InvalidNumTerm(HField(pp, "redemption_fees_bp")) then [InvalidOptionalRedemptionFeesBp] else []) + (if InvalidNumTerm(HField(pp, "redemption_min_minor")) then [InvalidOptionalRedemptionMinMinor] else []) + (if InvalidNumTerm(HField(pp, "original_maturity_days")) then [InvalidOptionalOriginalMaturityDays] else []) + (if InvalidTokenLabel(HField(pp, "token_label")) then [InvalidOptionalTokenLabel] else [])
  ensures (SuccessCase(pp) && o.Success?) ==> o.refused == false
  ensures (SuccessCase(pp) && o.Success?) ==> o.warnings == (if o.classification == DoesNotMeet then [ClassificationDoesNotMeet] else if o.classification == ClassificationNotDeterminable then [ClassificationNotDeterminableWarning] else []) + (if ViaTerm(pp) == SomeBool(true) && DirectTerm(pp) == SomeBool(true) then [ContradictoryDirectRightWithIntermediaryOnlyAccess] else [])
  ensures (SuccessCase(pp) && o.Success?) ==> o.profile_status == "proposed"
  ensures (SuccessCase(pp) && o.Success?) ==> o.status_note == "exposure_draft_not_authoritative_comment_period_open_through_2026_11_19"
  ensures (SuccessCase(pp) && o.Success?) ==> o.holding_declared.token_label == TokenEcho(HField(pp, "token_label"))
  ensures (SuccessCase(pp) && o.Success?) ==> o.holding_declared.holder_has_direct_issuer_redemption == DirectTerm(pp)
  ensures (SuccessCase(pp) && o.Success?) ==> o.holding_declared.redemption_on_demand == OnDemandTerm(pp)
  ensures (SuccessCase(pp) && o.Success?) ==> o.holding_declared.redemption_amount_known == KnownTerm(pp)
  ensures (SuccessCase(pp) && o.Success?) ==> o.holding_declared.redemption_fees_bp == EchoNum(HField(pp, "redemption_fees_bp"))
  ensures (SuccessCase(pp) && o.Success?) ==> o.holding_declared.redemption_min_minor == EchoNum(HField(pp, "redemption_min_minor"))
  ensures (SuccessCase(pp) && o.Success?) ==> o.holding_declared.gates_or_suspension_terms == GatesTerm(pp)
  ensures (SuccessCase(pp) && o.Success?) ==> o.holding_declared.access_via_intermediary_only == ViaTerm(pp)
  ensures (SuccessCase(pp) && o.Success?) ==> o.holding_declared.original_maturity_days == EchoNum(HField(pp, "original_maturity_days"))
  ensures (SuccessCase(pp) && o.Success?) ==> o.holding_declared.issuer_reserve_short_term_liquid_one_to_one == ReservesTerm(pp)
  ensures (SuccessCase(pp) && o.Success?) ==> o.holding_declared.laws_prohibit_cash_equivalent_treatment == LawsTerm(pp)
  ensures (SuccessCase(pp) && o.Success?) ==> o.policy_declared.significant_fees_bp == PolicyNum(PField(pp, "significant_fees_bp"), 25.0)
  ensures (SuccessCase(pp) && o.Success?) ==> o.policy_declared.significant_min_minor == PolicyNum(PField(pp, "significant_min_minor"), 1000000.0)
  ensures (SuccessCase(pp) && o.Success?) ==> o.policy_declared.short_term_maturity_days_max == PolicyNum(PField(pp, "short_term_maturity_days_max"), 90.0)
  ensures (SuccessCase(pp) && o.Success?) ==> o.policy_declared.policy_note == "significance_thresholds_are_declared_policy_parameters_not_values_from_the_pinned_text"
  ensures (SuccessCase(pp) && o.Success?) ==> |o.criteria| == 6
  ensures (SuccessCase(pp) && o.Success?) ==> o.criteria[0] == Criterion(C1OnDemandContractualRedemption, (if OnDemandTerm(pp) == NoBool then NotDeterminable else if OnDemandTerm(pp) == SomeBool(true) then Pass else Fail), (if OnDemandTerm(pp) == NoBool then OnDemandTermNotDeterminable else if OnDemandTerm(pp) == SomeBool(true) then OnDemandContractualRedemptionDeclared else RedemptionNotOnDemand), [RedemptionOnDemand])
  ensures (SuccessCase(pp) && o.Success?) ==> o.criteria[1] == Criterion(C2DirectIssuerRedemptionKnown, (if (DirectTerm(pp) == SomeBool(false) || KnownTerm(pp) == SomeBool(false) || ViaTerm(pp) == SomeBool(true)) then Fail else if (DirectTerm(pp) == NoBool || KnownTerm(pp) == NoBool || ViaTerm(pp) == NoBool) then NotDeterminable else Pass), (if (DirectTerm(pp) == SomeBool(false) || KnownTerm(pp) == SomeBool(false) || ViaTerm(pp) == SomeBool(true)) then (if DirectTerm(pp) == SomeBool(false) then NoDirectIssuerRedemptionRight else if KnownTerm(pp) == SomeBool(false) then RedemptionAmountNotKnown else AccessViaIntermediaryOnlySecondaryMarketShape) else if (DirectTerm(pp) == NoBool || KnownTerm(pp) == NoBool || ViaTerm(pp) == NoBool) then DirectIssuerTermsNotDeterminable else DirectIssuerRedemptionKnownAmountDeclared), [HolderHasDirectIssuerRedemption, RedemptionAmountKnown, AccessViaIntermediaryOnly])
  ensures (SuccessCase(pp) && o.Success?) ==> o.criteria[2] == Criterion(C3NoSignificantFeesRestrictions, (if GatesTerm(pp) == SomeBool(true) then Fail else if GatesTerm(pp) == NoBool then NotDeterminable else if (HField(pp, "redemption_fees_bp") != Missing && ParsedR(HField(pp, "redemption_fees_bp")) > OptNumR(PolicyNum(PField(pp, "significant_fees_bp"), 25.0))) then Fail else if (HField(pp, "redemption_min_minor") != Missing && ParsedR(HField(pp, "redemption_min_minor")) > OptNumR(PolicyNum(PField(pp, "significant_min_minor"), 1000000.0))) then Fail else Pass), (if GatesTerm(pp) == SomeBool(true) then RedemptionGatesOrSuspensionTermsDeclared else if GatesTerm(pp) == NoBool then RestrictionTermsNotDeterminable else if (HField(pp, "redemption_fees_bp") != Missing && ParsedR(HField(pp, "redemption_fees_bp")) > OptNumR(PolicyNum(PField(pp, "significant_fees_bp"), 25.0))) then DeclaredRedemptionFeesExceedSignificanceThreshold else if (HField(pp, "redemption_min_minor") != Missing && ParsedR(HField(pp, "redemption_min_minor")) > OptNumR(PolicyNum(PField(pp, "significant_min_minor"), 1000000.0))) then DeclaredRedemptionMinimumExceedsSignificanceThreshold else NoSignificantFeesOrRestrictionsDeclared), (if GatesTerm(pp) == SomeBool(true) || GatesTerm(pp) == NoBool then [GatesOrSuspensionTerms] else if (HField(pp, "redemption_fees_bp") != Missing && ParsedR(HField(pp, "redemption_fees_bp")) > OptNumR(PolicyNum(PField(pp, "significant_fees_bp"), 25.0))) then [GatesOrSuspensionTerms, RedemptionFeesBp] else if (HField(pp, "redemption_min_minor") != Missing && ParsedR(HField(pp, "redemption_min_minor")) > OptNumR(PolicyNum(PField(pp, "significant_min_minor"), 1000000.0))) then [GatesOrSuspensionTerms, RedemptionMinMinor] else [GatesOrSuspensionTerms, RedemptionFeesBp, RedemptionMinMinor]))
  ensures (SuccessCase(pp) && o.Success?) ==> o.criteria[3] == Criterion(C4SegregatedShortTermReserves, (if ReservesTerm(pp) == NoBool then NotDeterminable else if ReservesTerm(pp) == SomeBool(true) then Pass else Fail), (if ReservesTerm(pp) == NoBool then ReserveTermsNotDeterminable else if ReservesTerm(pp) == SomeBool(true) then SegregatedOneToOneShortTermLiquidReservesDeclared else ReservesNotOneToOneShortTermLiquid), [IssuerReserveShortTermLiquidOneToOne])
  ensures (SuccessCase(pp) && o.Success?) ==> o.criteria[4] == Criterion(C5ShortTermOriginalMaturity, (if HField(pp, "original_maturity_days") == Missing then (if OnDemandTerm(pp) == SomeBool(true) && ReservesTerm(pp) == SomeBool(true) then Pass else if OnDemandTerm(pp) == SomeBool(true) && ReservesTerm(pp) == SomeBool(false) then Fail else NotDeterminable) else if ParsedR(HField(pp, "original_maturity_days")) <= OptNumR(PolicyNum(PField(pp, "short_term_maturity_days_max"), 90.0)) then Pass else Fail), (if HField(pp, "original_maturity_days") == Missing then (if OnDemandTerm(pp) == SomeBool(true) && ReservesTerm(pp) == SomeBool(true) then OnDemandRedemptionWithQualifyingReservesNoMaturityRequired else if OnDemandTerm(pp) == SomeBool(true) && ReservesTerm(pp) == SomeBool(false) then OnDemandRedemptionWithoutQualifyingReserves else OriginalMaturityNotDeclared) else if ParsedR(HField(pp, "original_maturity_days")) <= OptNumR(PolicyNum(PField(pp, "short_term_maturity_days_max"), 90.0)) then OriginalMaturityWithinDeclaredShortTermConvention else OriginalMaturityExceedsDeclaredShortTermConvention), (if HField(pp, "original_maturity_days") == Missing && OnDemandTerm(pp) == SomeBool(true) && (ReservesTerm(pp) == SomeBool(true) || ReservesTerm(pp) == SomeBool(false)) then [RedemptionOnDemand, IssuerReserveShortTermLiquidOneToOne] else [OriginalMaturityDays]))
  ensures (SuccessCase(pp) && o.Success?) ==> o.criteria[5] == Criterion(C6LawsAndRegulations, (if LawsTerm(pp) == NoBool then NotDeterminable else if LawsTerm(pp) == SomeBool(true) then Fail else Pass), (if LawsTerm(pp) == NoBool then LegalTreatmentTermsNotDeterminable else if LawsTerm(pp) == SomeBool(true) then DeclaredLawOrRegulationProhibitsCashEquivalentTreatment else NoDeclaredLegalProhibitionOnTreatment), [LawsProhibitCashEquivalentTreatment])
  ensures (SuccessCase(pp) && o.Success?) ==> o.classification == (if (o.criteria[0].status == Fail || o.criteria[1].status == Fail || o.criteria[2].status == Fail || o.criteria[3].status == Fail || o.criteria[4].status == Fail || o.criteria[5].status == Fail) then DoesNotMeet else if (o.criteria[0].status == NotDeterminable || o.criteria[1].status == NotDeterminable || o.criteria[2].status == NotDeterminable || o.criteria[3].status == NotDeterminable || o.criteria[4].status == NotDeterminable || o.criteria[5].status == NotDeterminable) then ClassificationNotDeterminable else MeetsProposedExamples)
  ensures (SuccessCase(pp) && o.Success?) ==> o.classification_label == (if o.classification == MeetsProposedExamples then MeetsLabel else if o.classification == DoesNotMeet then DoesNotMeetLabel else NotDeterminableLabel)
  ensures (SuccessCase(pp) && o.Success?) ==> o.opinion_boundary == "this_node_applies_an_exposure_draft_to_declared_terms_and_is_not_an_accounting_opinion_presentation_as_cash_equivalents_is_a_policy_election"
  ensures (SuccessCase(pp) && o.Success?) ==> o.disclosure_checklist == [Disclosure("cash_equivalents_accounting_policy", "all_entities", "retained_existing", "policy for determining which items are treated as cash equivalents"), Disclosure("significant_components_of_cash_equivalents_annual", "all_entities_presenting_cash_equivalents", "proposed_new", "annual reporting periods: significant components (named in the text: treasury bills, commercial paper, stablecoins, money market funds) and related amounts of each component presented as cash equivalents"), Disclosure("transition_modified_prospective_examples_reconciliation", "entities_applying_the_examples", "proposed", "reconciliation of opening cash, cash equivalents, restricted cash and restricted cash equivalents before and after adoption, in each interim period (if applicable) and the annual year of adoption"), Disclosure("transition_nature_and_reason_for_change", "entities_applying_the_examples", "proposed", "nature of and reason for the change in accounting principle"), Disclosure("components_disclosure_transition_prospective", "all_entities_first_applying", "proposed", "significant-components disclosure applied prospectively as of the end of the annual reporting period of first application")]
  ensures (SuccessCase(pp) && o.Success?) ==> o.policy_mandate_export.node == "797-stablecoin-cash-equivalent-test"
  ensures (SuccessCase(pp) && o.Success?) ==> o.policy_mandate_export.mcp_name == "check_stablecoin_cash_equiv"
  ensures (SuccessCase(pp) && o.Success?) ==> o.policy_mandate_export.profile_status == "proposed"
  ensures (SuccessCase(pp) && o.Success?) ==> o.policy_mandate_export.comment_deadline == "2026-11-19"
  ensures (SuccessCase(pp) && o.Success?) ==> o.policy_mandate_export.declared_terms == o.holding_declared
  ensures (SuccessCase(pp) && o.Success?) ==> o.policy_mandate_export.criteria == [CriterionShort(o.criteria[0].criterion, o.criteria[0].status, o.criteria[0].reason_code), CriterionShort(o.criteria[1].criterion, o.criteria[1].status, o.criteria[1].reason_code), CriterionShort(o.criteria[2].criterion, o.criteria[2].status, o.criteria[2].reason_code), CriterionShort(o.criteria[3].criterion, o.criteria[3].status, o.criteria[3].reason_code), CriterionShort(o.criteria[4].criterion, o.criteria[4].status, o.criteria[4].reason_code), CriterionShort(o.criteria[5].criterion, o.criteria[5].status, o.criteria[5].reason_code)]
  ensures (SuccessCase(pp) && o.Success?) ==> o.policy_mandate_export.classification == o.classification
  ensures (SuccessCase(pp) && o.Success?) ==> o.policy_mandate_export.disclosure_checklist == o.disclosure_checklist
  ensures (SuccessCase(pp) && o.Success?) ==> o.policy_mandate_export.exporter == "ap2ExportBtn"
{
  reveal IsFalsy;
  reveal DisclosureChecklist;
  o := ComputeValue(pp);
}

method TwinComputeFull(pp: Val) returns (o: Out)
{
  o := TwinCompute(pp);
}


ghost function RepeatX(n: nat): string
  decreases n
{ if n == 0 then "" else "x" + RepeatX(n - 1) }

lemma Utf16LenRepeatX(n: nat)
  ensures Utf16Len(RepeatX(n)) == n
  decreases n
{
  reveal Utf16Len;
  if n > 0 {
    Utf16LenRepeatX(n - 1);
    assert RepeatX(n)[0] == 'x';
    assert RepeatX(n)[1..] == RepeatX(n - 1);
  }
}

// Concrete pins for the elementary helpers shared by body and properties,
// so a change to one of them is caught by the verifier on its own.
lemma HelperPins()
{
  reveal GetFs, Get, BoolTermVal, StrOf, Utf16Len, IsFalsy, InvalidBoolTerm, InvalidNumTerm, InvalidTokenLabel, EchoNum, TokenEcho, PolicyNum, ParsedOf, ParsedR, ParsedNegZero, ParseNum, ParseUnsigned, ScanDigits, IsDigit, Pow10, Pow10Int;
  assert IsFalsy(Null) && IsFalsy(Bool(false)) && IsFalsy(Str("")) && IsFalsy(Num("0")) && IsFalsy(Missing);
  assert !IsFalsy(Bool(true)) && !IsFalsy(Str("x")) && !IsFalsy(Num("1")) && !IsFalsy(Obj([])) && !IsFalsy(Arr);
  assert Get(Obj([("a", Bool(true)), ("b", Num("2"))]), "a") == Bool(true);
  assert Get(Obj([("a", Bool(true))]), "b") == Missing;
  assert Get(Null, "a") == Missing;
  assert BoolTermVal(Bool(true)) == SomeBool(true) && BoolTermVal(Str("x")) == NoBool && BoolTermVal(Missing) == NoBool;
  assert InvalidBoolTerm(Str("x")) && InvalidBoolTerm(Null) && !InvalidBoolTerm(Bool(false)) && !InvalidBoolTerm(Missing);
  assert InvalidNumTerm(Num("-1")) && InvalidNumTerm(Str("1")) && InvalidNumTerm(Null);
  assert !InvalidNumTerm(Num("0")) && !InvalidNumTerm(Missing);
  assert InvalidTokenLabel(Str("")) && InvalidTokenLabel(Num("1")) && InvalidTokenLabel(Null);
  assert !InvalidTokenLabel(Str("a")) && !InvalidTokenLabel(Missing);
  assert Utf16Len("") == 0 && Utf16Len("ab") == 2;
  assert TokenEcho(Str("a")) == SomeStr("a") && TokenEcho(Missing) == NoStr && TokenEcho(Num("1")) == NoStr;
  assert EchoNum(Missing) == NoNum;
  assert EchoNum(Num("1")) == SomeNum(1.0, false);
  Utf16LenRepeatX(64);
  Utf16LenRepeatX(65);
  assert !InvalidTokenLabel(Str(RepeatX(64)));
  assert InvalidTokenLabel(Str(RepeatX(65)));
  assert PolicyNum(Str("x"), 25.0) == SomeNum(25.0, false);
  assert PolicyNum(Num("-1"), 90.0) == SomeNum(90.0, false);
  assert PolicyNum(Missing, 1000000.0) == SomeNum(1000000.0, false);
}

// A holding with direct on-demand redemption for a known amount, no gates,
// qualifying reserves, short maturity and no legal prohibition meets every
// criterion.
lemma WitnessMeets()
{
  reveal GetFs, Get, BoolTermVal, IsFalsy, InvalidBoolTerm, InvalidNumTerm, InvalidTokenLabel, HField, PField, DirectTerm, OnDemandTerm, KnownTerm, GatesTerm, ViaTerm, ReservesTerm, LawsTerm, ParsedOf, ParsedR, ParsedNegZero, OptNumR, EchoNum, TokenEcho, PolicyNum, StrOf;
  var pp := Obj([("profile", Str("fasb_proposed_2026_08")), ("holding", Obj([("holder_has_direct_issuer_redemption", Bool(true)), ("redemption_on_demand", Bool(true)), ("redemption_amount_known", Bool(true)), ("gates_or_suspension_terms", Bool(false)), ("access_via_intermediary_only", Bool(false)), ("issuer_reserve_short_term_liquid_one_to_one", Bool(true)), ("laws_prohibit_cash_equivalent_treatment", Bool(false))]))]);
  assert !IsFalsy(pp);
  assert Get(pp, "holding").Obj?;
  assert Get(pp, "profile") == Str("fasb_proposed_2026_08");
  assert DirectTerm(pp) == SomeBool(true) && OnDemandTerm(pp) == SomeBool(true);
  assert KnownTerm(pp) == SomeBool(true) && GatesTerm(pp) == SomeBool(false);
  assert ViaTerm(pp) == SomeBool(false) && ReservesTerm(pp) == SomeBool(true);
  assert LawsTerm(pp) == SomeBool(false);
  var o := ComputeValue(pp);
  assert o.Success?;
  assert o.classification == MeetsProposedExamples;
  assert o.warnings == [];
  assert |o.criteria| == 6;
  assert o.criteria[0].status == Pass && o.criteria[1].status == Pass && o.criteria[2].status == Pass;
  assert o.criteria[3].status == Pass && o.criteria[4].status == Pass && o.criteria[5].status == Pass;
  assert o.policy_mandate_export.classification == MeetsProposedExamples;
}

// A holding without a direct issuer redemption right, reached only through an
// intermediary, does not meet the criteria.
lemma WitnessDoesNotMeet()
{
  reveal GetFs, Get, BoolTermVal, IsFalsy, InvalidBoolTerm, InvalidNumTerm, InvalidTokenLabel, HField, PField, DirectTerm, OnDemandTerm, KnownTerm, GatesTerm, ViaTerm, ReservesTerm, LawsTerm, ParsedOf, ParsedR, ParsedNegZero, OptNumR, EchoNum, TokenEcho, PolicyNum, StrOf;
  var pp := Obj([("profile", Str("fasb_proposed_2026_08")), ("holding", Obj([("holder_has_direct_issuer_redemption", Bool(false)), ("redemption_on_demand", Bool(true)), ("redemption_amount_known", Bool(true)), ("gates_or_suspension_terms", Bool(false)), ("access_via_intermediary_only", Bool(true)), ("issuer_reserve_short_term_liquid_one_to_one", Bool(true)), ("laws_prohibit_cash_equivalent_treatment", Bool(false))]))]);
  assert !IsFalsy(pp);
  assert Get(pp, "holding").Obj?;
  assert Get(pp, "profile") == Str("fasb_proposed_2026_08");
  assert DirectTerm(pp) == SomeBool(false) && ViaTerm(pp) == SomeBool(true);
  var o := ComputeValue(pp);
  assert o.Success?;
  assert o.classification == DoesNotMeet;
  assert o.warnings == [ClassificationDoesNotMeet];
  assert o.criteria[1].status == Fail;
  assert o.criteria[1].reason_code == NoDirectIssuerRedemptionRight;
  assert o.criteria[4].status == Pass;
}

method AssertSpec(pp: Val)
{
  hide *;
  var o := TwinCompute(pp);
  assert MissingHoldingCase(pp) ==> o.RefusedSimple?;
  assert NotObjectCase(pp) ==> o.RefusedSimple?;
  assert UnpinnedProfileCase(pp) ==> o.RefusedProfile?;
  assert InvalidTermsCase(pp) ==> o.RefusedTerms?;
  assert SuccessCase(pp) ==> o.Success?;
  assert (MissingHoldingCase(pp) && o.RefusedSimple?) ==> o.refused == true;
  assert (MissingHoldingCase(pp) && o.RefusedSimple?) ==> o.refusal_reason == HoldingObjectMissing;
  assert (MissingHoldingCase(pp) && o.RefusedSimple?) ==> o.warnings == [RefusedInputShape];
  assert (NotObjectCase(pp) && o.RefusedSimple?) ==> o.refused == true;
  assert (NotObjectCase(pp) && o.RefusedSimple?) ==> o.refusal_reason == InputNotAnObject;
  assert (NotObjectCase(pp) && o.RefusedSimple?) ==> o.warnings == [RefusedInputShape];
  assert (UnpinnedProfileCase(pp) && o.RefusedProfile?) ==> o.refused == true;
  assert (UnpinnedProfileCase(pp) && o.RefusedProfile?) ==> o.refusal_reason == ProfileNotPinnedForThisNode;
  assert (UnpinnedProfileCase(pp) && o.RefusedProfile?) ==> o.pinned_profiles == [FasbProposed2026_08];
  assert (UnpinnedProfileCase(pp) && o.RefusedProfile?) ==> o.warnings == [RefusedProfileNotPinned];
  assert (InvalidTermsCase(pp) && o.RefusedTerms?) ==> o.refused == true;
  assert (InvalidTermsCase(pp) && o.RefusedTerms?) ==> o.refusal_reason == DeclaredTermsShapeInvalid;
  assert (InvalidTermsCase(pp) && o.RefusedTerms?) ==> o.refused_terms == (if InvalidBoolTerm(HField(pp, "holder_has_direct_issuer_redemption")) then [HolderHasDirectIssuerRedemption] else []) + (if InvalidBoolTerm(HField(pp, "redemption_on_demand")) then [RedemptionOnDemand] else []) + (if InvalidBoolTerm(HField(pp, "redemption_amount_known")) then [RedemptionAmountKnown] else []) + (if InvalidBoolTerm(HField(pp, "gates_or_suspension_terms")) then [GatesOrSuspensionTerms] else []) + (if InvalidBoolTerm(HField(pp, "access_via_intermediary_only")) then [AccessViaIntermediaryOnly] else []) + (if InvalidBoolTerm(HField(pp, "issuer_reserve_short_term_liquid_one_to_one")) then [IssuerReserveShortTermLiquidOneToOne] else []) + (if InvalidNumTerm(HField(pp, "redemption_fees_bp")) then [RedemptionFeesBp] else []) + (if InvalidNumTerm(HField(pp, "redemption_min_minor")) then [RedemptionMinMinor] else []) + (if InvalidNumTerm(HField(pp, "original_maturity_days")) then [OriginalMaturityDays] else []) + (if InvalidTokenLabel(HField(pp, "token_label")) then [TokenLabel] else []);
  assert (InvalidTermsCase(pp) && o.RefusedTerms?) ==> o.warnings == (if InvalidBoolTerm(HField(pp, "holder_has_direct_issuer_redemption")) then [InvalidRequiredHolderHasDirectIssuerRedemption] else []) + (if InvalidBoolTerm(HField(pp, "redemption_on_demand")) then [InvalidRequiredRedemptionOnDemand] else []) + (if InvalidBoolTerm(HField(pp, "redemption_amount_known")) then [InvalidRequiredRedemptionAmountKnown] else []) + (if InvalidBoolTerm(HField(pp, "gates_or_suspension_terms")) then [InvalidRequiredGatesOrSuspensionTerms] else []) + (if InvalidBoolTerm(HField(pp, "access_via_intermediary_only")) then [InvalidRequiredAccessViaIntermediaryOnly] else []) + (if InvalidBoolTerm(HField(pp, "issuer_reserve_short_term_liquid_one_to_one")) then [InvalidRequiredIssuerReserveShortTermLiquidOneToOne] else []) + (if InvalidNumTerm(HField(pp, "redemption_fees_bp")) then [InvalidOptionalRedemptionFeesBp] else []) + (if InvalidNumTerm(HField(pp, "redemption_min_minor")) then [InvalidOptionalRedemptionMinMinor] else []) + (if InvalidNumTerm(HField(pp, "original_maturity_days")) then [InvalidOptionalOriginalMaturityDays] else []) + (if InvalidTokenLabel(HField(pp, "token_label")) then [InvalidOptionalTokenLabel] else []);
  assert (SuccessCase(pp) && o.Success?) ==> o.refused == false;
  assert (SuccessCase(pp) && o.Success?) ==> o.warnings == (if o.classification == DoesNotMeet then [ClassificationDoesNotMeet] else if o.classification == ClassificationNotDeterminable then [ClassificationNotDeterminableWarning] else []) + (if ViaTerm(pp) == SomeBool(true) && DirectTerm(pp) == SomeBool(true) then [ContradictoryDirectRightWithIntermediaryOnlyAccess] else []);
  assert (SuccessCase(pp) && o.Success?) ==> o.profile_status == "proposed";
  assert (SuccessCase(pp) && o.Success?) ==> o.status_note == "exposure_draft_not_authoritative_comment_period_open_through_2026_11_19";
  assert (SuccessCase(pp) && o.Success?) ==> o.holding_declared.token_label == TokenEcho(HField(pp, "token_label"));
  assert (SuccessCase(pp) && o.Success?) ==> o.holding_declared.holder_has_direct_issuer_redemption == DirectTerm(pp);
  assert (SuccessCase(pp) && o.Success?) ==> o.holding_declared.redemption_on_demand == OnDemandTerm(pp);
  assert (SuccessCase(pp) && o.Success?) ==> o.holding_declared.redemption_amount_known == KnownTerm(pp);
  assert (SuccessCase(pp) && o.Success?) ==> o.holding_declared.redemption_fees_bp == EchoNum(HField(pp, "redemption_fees_bp"));
  assert (SuccessCase(pp) && o.Success?) ==> o.holding_declared.redemption_min_minor == EchoNum(HField(pp, "redemption_min_minor"));
  assert (SuccessCase(pp) && o.Success?) ==> o.holding_declared.gates_or_suspension_terms == GatesTerm(pp);
  assert (SuccessCase(pp) && o.Success?) ==> o.holding_declared.access_via_intermediary_only == ViaTerm(pp);
  assert (SuccessCase(pp) && o.Success?) ==> o.holding_declared.original_maturity_days == EchoNum(HField(pp, "original_maturity_days"));
  assert (SuccessCase(pp) && o.Success?) ==> o.holding_declared.issuer_reserve_short_term_liquid_one_to_one == ReservesTerm(pp);
  assert (SuccessCase(pp) && o.Success?) ==> o.holding_declared.laws_prohibit_cash_equivalent_treatment == LawsTerm(pp);
  assert (SuccessCase(pp) && o.Success?) ==> o.policy_declared.significant_fees_bp == PolicyNum(PField(pp, "significant_fees_bp"), 25.0);
  assert (SuccessCase(pp) && o.Success?) ==> o.policy_declared.significant_min_minor == PolicyNum(PField(pp, "significant_min_minor"), 1000000.0);
  assert (SuccessCase(pp) && o.Success?) ==> o.policy_declared.short_term_maturity_days_max == PolicyNum(PField(pp, "short_term_maturity_days_max"), 90.0);
  assert (SuccessCase(pp) && o.Success?) ==> o.policy_declared.policy_note == "significance_thresholds_are_declared_policy_parameters_not_values_from_the_pinned_text";
  assert (SuccessCase(pp) && o.Success?) ==> |o.criteria| == 6;
  assert (SuccessCase(pp) && o.Success?) ==> o.criteria[0] == Criterion(C1OnDemandContractualRedemption, (if OnDemandTerm(pp) == NoBool then NotDeterminable else if OnDemandTerm(pp) == SomeBool(true) then Pass else Fail), (if OnDemandTerm(pp) == NoBool then OnDemandTermNotDeterminable else if OnDemandTerm(pp) == SomeBool(true) then OnDemandContractualRedemptionDeclared else RedemptionNotOnDemand), [RedemptionOnDemand]);
  assert (SuccessCase(pp) && o.Success?) ==> o.criteria[1] == Criterion(C2DirectIssuerRedemptionKnown, (if (DirectTerm(pp) == SomeBool(false) || KnownTerm(pp) == SomeBool(false) || ViaTerm(pp) == SomeBool(true)) then Fail else if (DirectTerm(pp) == NoBool || KnownTerm(pp) == NoBool || ViaTerm(pp) == NoBool) then NotDeterminable else Pass), (if (DirectTerm(pp) == SomeBool(false) || KnownTerm(pp) == SomeBool(false) || ViaTerm(pp) == SomeBool(true)) then (if DirectTerm(pp) == SomeBool(false) then NoDirectIssuerRedemptionRight else if KnownTerm(pp) == SomeBool(false) then RedemptionAmountNotKnown else AccessViaIntermediaryOnlySecondaryMarketShape) else if (DirectTerm(pp) == NoBool || KnownTerm(pp) == NoBool || ViaTerm(pp) == NoBool) then DirectIssuerTermsNotDeterminable else DirectIssuerRedemptionKnownAmountDeclared), [HolderHasDirectIssuerRedemption, RedemptionAmountKnown, AccessViaIntermediaryOnly]);
  assert (SuccessCase(pp) && o.Success?) ==> o.criteria[2] == Criterion(C3NoSignificantFeesRestrictions, (if GatesTerm(pp) == SomeBool(true) then Fail else if GatesTerm(pp) == NoBool then NotDeterminable else if (HField(pp, "redemption_fees_bp") != Missing && ParsedR(HField(pp, "redemption_fees_bp")) > OptNumR(PolicyNum(PField(pp, "significant_fees_bp"), 25.0))) then Fail else if (HField(pp, "redemption_min_minor") != Missing && ParsedR(HField(pp, "redemption_min_minor")) > OptNumR(PolicyNum(PField(pp, "significant_min_minor"), 1000000.0))) then Fail else Pass), (if GatesTerm(pp) == SomeBool(true) then RedemptionGatesOrSuspensionTermsDeclared else if GatesTerm(pp) == NoBool then RestrictionTermsNotDeterminable else if (HField(pp, "redemption_fees_bp") != Missing && ParsedR(HField(pp, "redemption_fees_bp")) > OptNumR(PolicyNum(PField(pp, "significant_fees_bp"), 25.0))) then DeclaredRedemptionFeesExceedSignificanceThreshold else if (HField(pp, "redemption_min_minor") != Missing && ParsedR(HField(pp, "redemption_min_minor")) > OptNumR(PolicyNum(PField(pp, "significant_min_minor"), 1000000.0))) then DeclaredRedemptionMinimumExceedsSignificanceThreshold else NoSignificantFeesOrRestrictionsDeclared), (if GatesTerm(pp) == SomeBool(true) || GatesTerm(pp) == NoBool then [GatesOrSuspensionTerms] else if (HField(pp, "redemption_fees_bp") != Missing && ParsedR(HField(pp, "redemption_fees_bp")) > OptNumR(PolicyNum(PField(pp, "significant_fees_bp"), 25.0))) then [GatesOrSuspensionTerms, RedemptionFeesBp] else if (HField(pp, "redemption_min_minor") != Missing && ParsedR(HField(pp, "redemption_min_minor")) > OptNumR(PolicyNum(PField(pp, "significant_min_minor"), 1000000.0))) then [GatesOrSuspensionTerms, RedemptionMinMinor] else [GatesOrSuspensionTerms, RedemptionFeesBp, RedemptionMinMinor]));
  assert (SuccessCase(pp) && o.Success?) ==> o.criteria[3] == Criterion(C4SegregatedShortTermReserves, (if ReservesTerm(pp) == NoBool then NotDeterminable else if ReservesTerm(pp) == SomeBool(true) then Pass else Fail), (if ReservesTerm(pp) == NoBool then ReserveTermsNotDeterminable else if ReservesTerm(pp) == SomeBool(true) then SegregatedOneToOneShortTermLiquidReservesDeclared else ReservesNotOneToOneShortTermLiquid), [IssuerReserveShortTermLiquidOneToOne]);
  assert (SuccessCase(pp) && o.Success?) ==> o.criteria[4] == Criterion(C5ShortTermOriginalMaturity, (if HField(pp, "original_maturity_days") == Missing then (if OnDemandTerm(pp) == SomeBool(true) && ReservesTerm(pp) == SomeBool(true) then Pass else if OnDemandTerm(pp) == SomeBool(true) && ReservesTerm(pp) == SomeBool(false) then Fail else NotDeterminable) else if ParsedR(HField(pp, "original_maturity_days")) <= OptNumR(PolicyNum(PField(pp, "short_term_maturity_days_max"), 90.0)) then Pass else Fail), (if HField(pp, "original_maturity_days") == Missing then (if OnDemandTerm(pp) == SomeBool(true) && ReservesTerm(pp) == SomeBool(true) then OnDemandRedemptionWithQualifyingReservesNoMaturityRequired else if OnDemandTerm(pp) == SomeBool(true) && ReservesTerm(pp) == SomeBool(false) then OnDemandRedemptionWithoutQualifyingReserves else OriginalMaturityNotDeclared) else if ParsedR(HField(pp, "original_maturity_days")) <= OptNumR(PolicyNum(PField(pp, "short_term_maturity_days_max"), 90.0)) then OriginalMaturityWithinDeclaredShortTermConvention else OriginalMaturityExceedsDeclaredShortTermConvention), (if HField(pp, "original_maturity_days") == Missing && OnDemandTerm(pp) == SomeBool(true) && (ReservesTerm(pp) == SomeBool(true) || ReservesTerm(pp) == SomeBool(false)) then [RedemptionOnDemand, IssuerReserveShortTermLiquidOneToOne] else [OriginalMaturityDays]));
  assert (SuccessCase(pp) && o.Success?) ==> o.criteria[5] == Criterion(C6LawsAndRegulations, (if LawsTerm(pp) == NoBool then NotDeterminable else if LawsTerm(pp) == SomeBool(true) then Fail else Pass), (if LawsTerm(pp) == NoBool then LegalTreatmentTermsNotDeterminable else if LawsTerm(pp) == SomeBool(true) then DeclaredLawOrRegulationProhibitsCashEquivalentTreatment else NoDeclaredLegalProhibitionOnTreatment), [LawsProhibitCashEquivalentTreatment]);
  assert (SuccessCase(pp) && o.Success?) ==> o.classification == (if (o.criteria[0].status == Fail || o.criteria[1].status == Fail || o.criteria[2].status == Fail || o.criteria[3].status == Fail || o.criteria[4].status == Fail || o.criteria[5].status == Fail) then DoesNotMeet else if (o.criteria[0].status == NotDeterminable || o.criteria[1].status == NotDeterminable || o.criteria[2].status == NotDeterminable || o.criteria[3].status == NotDeterminable || o.criteria[4].status == NotDeterminable || o.criteria[5].status == NotDeterminable) then ClassificationNotDeterminable else MeetsProposedExamples);
  assert (SuccessCase(pp) && o.Success?) ==> o.classification_label == (if o.classification == MeetsProposedExamples then MeetsLabel else if o.classification == DoesNotMeet then DoesNotMeetLabel else NotDeterminableLabel);
  assert (SuccessCase(pp) && o.Success?) ==> o.opinion_boundary == "this_node_applies_an_exposure_draft_to_declared_terms_and_is_not_an_accounting_opinion_presentation_as_cash_equivalents_is_a_policy_election";
  assert (SuccessCase(pp) && o.Success?) ==> o.disclosure_checklist == [Disclosure("cash_equivalents_accounting_policy", "all_entities", "retained_existing", "policy for determining which items are treated as cash equivalents"), Disclosure("significant_components_of_cash_equivalents_annual", "all_entities_presenting_cash_equivalents", "proposed_new", "annual reporting periods: significant components (named in the text: treasury bills, commercial paper, stablecoins, money market funds) and related amounts of each component presented as cash equivalents"), Disclosure("transition_modified_prospective_examples_reconciliation", "entities_applying_the_examples", "proposed", "reconciliation of opening cash, cash equivalents, restricted cash and restricted cash equivalents before and after adoption, in each interim period (if applicable) and the annual year of adoption"), Disclosure("transition_nature_and_reason_for_change", "entities_applying_the_examples", "proposed", "nature of and reason for the change in accounting principle"), Disclosure("components_disclosure_transition_prospective", "all_entities_first_applying", "proposed", "significant-components disclosure applied prospectively as of the end of the annual reporting period of first application")];
  assert (SuccessCase(pp) && o.Success?) ==> o.policy_mandate_export.node == "797-stablecoin-cash-equivalent-test";
  assert (SuccessCase(pp) && o.Success?) ==> o.policy_mandate_export.mcp_name == "check_stablecoin_cash_equiv";
  assert (SuccessCase(pp) && o.Success?) ==> o.policy_mandate_export.profile_status == "proposed";
  assert (SuccessCase(pp) && o.Success?) ==> o.policy_mandate_export.comment_deadline == "2026-11-19";
  assert (SuccessCase(pp) && o.Success?) ==> o.policy_mandate_export.declared_terms == o.holding_declared;
  assert (SuccessCase(pp) && o.Success?) ==> o.policy_mandate_export.criteria == [CriterionShort(o.criteria[0].criterion, o.criteria[0].status, o.criteria[0].reason_code), CriterionShort(o.criteria[1].criterion, o.criteria[1].status, o.criteria[1].reason_code), CriterionShort(o.criteria[2].criterion, o.criteria[2].status, o.criteria[2].reason_code), CriterionShort(o.criteria[3].criterion, o.criteria[3].status, o.criteria[3].reason_code), CriterionShort(o.criteria[4].criterion, o.criteria[4].status, o.criteria[4].reason_code), CriterionShort(o.criteria[5].criterion, o.criteria[5].status, o.criteria[5].reason_code)];
  assert (SuccessCase(pp) && o.Success?) ==> o.policy_mandate_export.classification == o.classification;
  assert (SuccessCase(pp) && o.Success?) ==> o.policy_mandate_export.disclosure_checklist == o.disclosure_checklist;
  assert (SuccessCase(pp) && o.Success?) ==> o.policy_mandate_export.exporter == "ap2ExportBtn";
}
