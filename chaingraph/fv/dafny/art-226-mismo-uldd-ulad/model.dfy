// Model of the ULDD / ULAD structural lint: required field presence, enumeration
// values, numeric ranges, adjustable rate conditional fields, indicator warnings
// and the supplied field count.
//
// The raw parameter object is tagged by value kind and the numeric conversion of
// each range checked field is passed as an exact value. Values with their own
// conversion members are outside the modelled domain.

datatype J = JNull | JBool(b: bool) | JNum(text: seq<char>) | JStr(s: seq<char>) | JArr(items: seq<J>) | JObj(entries: seq<Entry>)
datatype Entry = Entry(key: seq<char>, val: J)

function Find(es: seq<Entry>, k: seq<char>): J
  decreases |es|
{
  if |es| == 0 then JNull else if es[0].key == k then es[0].val else Find(es[1..], k)
}

function Get(v: J, k: seq<char>): J
{
  if v.JObj? then Find(v.entries, k) else JNull
}

predicate Has(v: J, k: seq<char>)
{
  v.JObj? && exists i :: 0 <= i < |v.entries| && v.entries[i].key == k
}

predicate Truthy(v: J)
{
  match v
  case JNull => false
  case JBool(b) => b
  case JNum(t) => t != "0" && t != "NaN"
  case JStr(s) => |s| > 0
  case JArr(_) => true
  case JObj(_) => true
}

predicate Converts(v: J)
  decreases v
{
  match v
  case JArr(xs) => forall i :: 0 <= i < |xs| ==> Converts(xs[i])
  case JObj(_) => !Has(v, "toString") && !Has(v, "valueOf")
  case _ => true
}

function Elem(v: J): seq<char>
  decreases v
{
  match v
  case JNull => ""
  case JBool(b) => if b then "true" else "false"
  case JNum(t) => t
  case JStr(s) => s
  case JArr(xs) => Join(xs)
  case JObj(_) => "[object Object]"
}

function Join(xs: seq<J>): seq<char>
  decreases xs
{
  if |xs| == 0 then ""
  else if |xs| == 1 then Elem(xs[0])
  else Elem(xs[0]) + "," + Join(xs[1..])
}

function LowerChar(c: char): char
{
  if 'A' <= c <= 'Z' then (c as int + 32) as char else c
}

function Lower(s: seq<char>): seq<char>
{
  seq(|s|, i requires 0 <= i < |s| => LowerChar(s[i]))
}


const Scale: int := 1000000

datatype FieldVal = FieldVal(
  defined: bool,
  present: bool,
  strVal: string,
  numOk: bool,
  num6: real,
  truthy: bool,
  isText: bool
)

datatype Loan = Loan(
  loanPurposeType: FieldVal,
  amortizationType: FieldVal,
  loanAmount: FieldVal,
  ltvPct: FieldVal,
  occupancyType: FieldVal,
  propertyType: FieldVal,
  numberOfUnits: FieldVal,
  interestRatePct: FieldVal,
  loanTermMonths: FieldVal,
  armIndexType: FieldVal,
  armMarginPct: FieldVal,
  qualifyingRatePct: FieldVal,
  prepaymentPenaltyIndicator: FieldVal,
  balloonIndicator: FieldVal,
  negativeAmortizationIndicator: FieldVal,
  interestOnlyIndicator: FieldVal,
  buydownIndicator: FieldVal,
  creditScore: FieldVal,
  dtiPct: FieldVal,
  downPaymentPct: FieldVal,
  downPaymentSourceType: FieldVal,
  sellerConcessionAmount: FieldVal,
  miType: FieldVal,
  miCoveragePct: FieldVal,
  channelType: FieldVal,
  docType: FieldVal,
  extraDefined: int
)

datatype LintError =
  | RequiredMissing(field: string)
  | InvalidEnum(field: string, value: string, allowedValues: seq<string>)
  | FieldNotNumeric(field: string)
  | ValueOutOfRange(field: string, value6: real, min: int, max: int)
  | ArmConditionalRequired(field: string, trigger: string)

datatype LintWarning =
  | BalloonLongTermReview(note: string)
  | NegAmFixedRateInconsistency(note: string)
  | LtvOver80NoMi(note: string)

datatype FieldResult = FieldResult(
  field: string,
  required: bool,
  present: bool,
  status: string
)

datatype TwinPayload = TwinPayload(
  lintPass: bool,
  errors: seq<LintError>,
  warnings: seq<LintWarning>,
  errorCount: int,
  warningCount: int,
  fieldsSupplied: int,
  fieldResults: seq<FieldResult>,
  ulddPhase: string,
  ulddMandateDate: string,
  tableVersion: string,
  tableSource: string,
  regulatoryBasis: string,
  licenseNote: string,
  piiNote: string
)

// ---- enum dictionaries (public ULDD Phase 5 / ULAD data stencils) ----

function AllowedLoanPurpose(): seq<string> {
  ["Purchase", "CashOutRefinance", "NoCashOutRefinance", "Other"]
}

function AllowedAmortization(): seq<string> {
  ["AdjustableRate", "FixedRate", "GraduatedPaymentMortgage", "OtherAmortizationType"]
}

function AllowedOccupancy(): seq<string> {
  ["InvestorProperty", "PrimaryResidence", "SecondHome"]
}

function AllowedProperty(): seq<string> {
  ["Attached", "Condominium", "Cooperative", "Detached", "HighRiseCondominium",
   "ManufacturedHousing", "ManufacturedHousingCondo", "MH-Advantage",
   "PlanedUnitDevelopment", "DetachedCondominium"]
}

function AllowedArmIndex(): seq<string> {
  ["CmtIndex1Yr", "CmtIndex3Yr", "CmtIndex5Yr", "CmtIndex7Yr", "CmtIndex10Yr",
   "LIBOR6Month", "SOFR30DayAverage", "SOFR90DayAverage", "SOFR180DayAverage",
   "TBillAuction6Mo", "Other"]
}

function AllowedDownPaymentSource(): seq<string> {
  ["Borrower", "Bridge", "CashDeposit", "CheckingOrSavingsAccount",
   "CommunityNonprofit", "EmployerAssistanceProgram", "FHAGift",
   "Gift", "GiftOfEquity", "GovernmentAssistanceProgram", "LifeInsuranceCashValue",
   "LotEquity", "Other", "RealEstatePropertyForSale", "RetirementFunds",
   "SecuredBorrowedFunds", "StocksBonds", "SweatEquity", "TradeEquityFromPropertySwap",
   "TrustFunds", "UnsecuredBorrowedFunds"]
}

function AllowedMiType(): seq<string> {
  ["BorrowerPaid", "LenderPaid", "NoMI", "Split", "Other"]
}

function AllowedChannel(): seq<string> {
  ["Broker", "Correspondent", "Retail", "Wholesale", "Other"]
}

function AllowedDocType(): seq<string> {
  ["FullDocumentation", "LimitedDocumentation", "NoDocumentation",
   "NoRatioDocumentation", "StatedAssets", "StatedIncome", "StatedIncome-StatedAssets"]
}

// ---- required field presence and field_results ----

function RequiredErrorsOf(loan: Loan): seq<LintError> {
  (if !loan.loanPurposeType.present then [RequiredMissing("loan_purpose_type")] else [])
    + (if !loan.amortizationType.present then [RequiredMissing("amortization_type")] else [])
    + (if !loan.loanAmount.present then [RequiredMissing("loan_amount")] else [])
    + (if !loan.ltvPct.present then [RequiredMissing("ltv_pct")] else [])
    + (if !loan.occupancyType.present then [RequiredMissing("occupancy_type")] else [])
    + (if !loan.propertyType.present then [RequiredMissing("property_type")] else [])
    + (if !loan.numberOfUnits.present then [RequiredMissing("number_of_units")] else [])
    + (if !loan.interestRatePct.present then [RequiredMissing("interest_rate_pct")] else [])
    + (if !loan.loanTermMonths.present then [RequiredMissing("loan_term_months")] else [])
    + (if !loan.creditScore.present then [RequiredMissing("credit_score")] else [])
    + (if !loan.dtiPct.present then [RequiredMissing("dti_pct")] else [])
    + (if !loan.channelType.present then [RequiredMissing("channel_type")] else [])
    + (if !loan.docType.present then [RequiredMissing("doc_type")] else [])
}

function FieldResultFor(name: string, f: FieldVal): FieldResult {
  FieldResult(name, true, f.present, if f.present then "ok" else "missing")
}

function FieldResultsOf(loan: Loan): seq<FieldResult> {
  [FieldResultFor("loan_purpose_type", loan.loanPurposeType)]
    + [FieldResultFor("amortization_type", loan.amortizationType)]
    + [FieldResultFor("loan_amount", loan.loanAmount)]
    + [FieldResultFor("ltv_pct", loan.ltvPct)]
    + [FieldResultFor("occupancy_type", loan.occupancyType)]
    + [FieldResultFor("property_type", loan.propertyType)]
    + [FieldResultFor("number_of_units", loan.numberOfUnits)]
    + [FieldResultFor("interest_rate_pct", loan.interestRatePct)]
    + [FieldResultFor("loan_term_months", loan.loanTermMonths)]
    + [FieldResultFor("credit_score", loan.creditScore)]
    + [FieldResultFor("dti_pct", loan.dtiPct)]
    + [FieldResultFor("channel_type", loan.channelType)]
    + [FieldResultFor("doc_type", loan.docType)]
}

// ---- enum validation ----

function EnumCheck(name: string, f: FieldVal, allowed: seq<string>): seq<LintError> {
  if f.defined && !(f.strVal in allowed) then
    [InvalidEnum(name, f.strVal, allowed)]
  else []
}

function EnumErrorsOf(loan: Loan): seq<LintError> {
  EnumCheck("loan_purpose_type", loan.loanPurposeType, AllowedLoanPurpose())
    + EnumCheck("amortization_type", loan.amortizationType, AllowedAmortization())
    + EnumCheck("occupancy_type", loan.occupancyType, AllowedOccupancy())
    + EnumCheck("property_type", loan.propertyType, AllowedProperty())
    + EnumCheck("arm_index_type", loan.armIndexType, AllowedArmIndex())
    + EnumCheck("down_payment_source_type", loan.downPaymentSourceType, AllowedDownPaymentSource())
    + EnumCheck("mi_type", loan.miType, AllowedMiType())
    + EnumCheck("channel_type", loan.channelType, AllowedChannel())
    + EnumCheck("doc_type", loan.docType, AllowedDocType())
}

// ---- range validation ----

function RangeCheck(name: string, f: FieldVal, min: int, max: int): seq<LintError> {
  if !f.defined then []
  else if !f.numOk then [FieldNotNumeric(name)]
  else if f.num6 < (min * Scale) as real || f.num6 > (max * Scale) as real then
    [ValueOutOfRange(name, f.num6, min, max)]
  else []
}

function RangeErrorsOf(loan: Loan): seq<LintError> {
  RangeCheck("loan_amount", loan.loanAmount, 1, 50000000)
    + RangeCheck("ltv_pct", loan.ltvPct, 0, 100)
    + RangeCheck("interest_rate_pct", loan.interestRatePct, 0, 25)
    + RangeCheck("loan_term_months", loan.loanTermMonths, 12, 480)
    + RangeCheck("credit_score", loan.creditScore, 300, 850)
    + RangeCheck("dti_pct", loan.dtiPct, 0, 100)
    + RangeCheck("number_of_units", loan.numberOfUnits, 1, 4)
    + RangeCheck("down_payment_pct", loan.downPaymentPct, 0, 100)
    + RangeCheck("mi_coverage_pct", loan.miCoveragePct, 0, 100)
    + RangeCheck("arm_margin_pct", loan.armMarginPct, 0, 10)
    + RangeCheck("seller_concession_amount", loan.sellerConcessionAmount, 0, 50000000)
    + RangeCheck("qualifying_rate_pct", loan.qualifyingRatePct, 0, 25)
}

// ---- ARM conditionality ----

function ArmErrorsOf(loan: Loan): seq<LintError> {
  if loan.amortizationType.isText && loan.amortizationType.strVal == "AdjustableRate" then
    (if !loan.armIndexType.defined then
      [ArmConditionalRequired("arm_index_type", "amortization_type=AdjustableRate")]
     else [])
    + (if !loan.armMarginPct.defined then
      [ArmConditionalRequired("arm_margin_pct", "amortization_type=AdjustableRate")]
     else [])
  else []
}

function ErrorsOf(loan: Loan): seq<LintError> {
  RequiredErrorsOf(loan) + EnumErrorsOf(loan) + RangeErrorsOf(loan) + ArmErrorsOf(loan)
}

function LintPass(loan: Loan): bool {
  |ErrorsOf(loan)| == 0
}

function ErrorCount(loan: Loan): int {
  |ErrorsOf(loan)|
}

// ---- indicator warnings ----

function SafeNum6(f: FieldVal): real {
  if f.defined && f.numOk then f.num6 else 0.0
}

function WarningsOf(loan: Loan): seq<LintWarning> {
  (if loan.balloonIndicator.truthy
      && loan.amortizationType.isText && loan.amortizationType.strVal == "FixedRate"
      && SafeNum6(loan.loanTermMonths) > (360 * Scale) as real then
    [BalloonLongTermReview("Balloon indicator with term > 360 months warrants delivery review")]
   else [])
    + (if loan.negativeAmortizationIndicator.truthy
        && loan.amortizationType.strVal == "FixedRate" then
      [NegAmFixedRateInconsistency("Negative amortization with fixed rate is atypical; verify loan type")]
     else [])
    + (if loan.miType.isText && loan.miType.strVal == "NoMI" && SafeNum6(loan.ltvPct) > (80 * Scale) as real then
      [LtvOver80NoMi("LTV > 80% with NoMI typically requires agency credit enhancement or exception")]
     else [])
}

function WarningCount(loan: Loan): int {
  |WarningsOf(loan)|
}

// ---- supplied field count ----

function OneIf(b: bool): int {
  if b then 1 else 0
}

function FieldsSupplied(loan: Loan): int {
  OneIf(loan.loanPurposeType.defined)
    + OneIf(loan.amortizationType.defined)
    + OneIf(loan.loanAmount.defined)
    + OneIf(loan.ltvPct.defined)
    + OneIf(loan.occupancyType.defined)
    + OneIf(loan.propertyType.defined)
    + OneIf(loan.numberOfUnits.defined)
    + OneIf(loan.interestRatePct.defined)
    + OneIf(loan.loanTermMonths.defined)
    + OneIf(loan.armIndexType.defined)
    + OneIf(loan.armMarginPct.defined)
    + OneIf(loan.qualifyingRatePct.defined)
    + OneIf(loan.prepaymentPenaltyIndicator.defined)
    + OneIf(loan.balloonIndicator.defined)
    + OneIf(loan.negativeAmortizationIndicator.defined)
    + OneIf(loan.interestOnlyIndicator.defined)
    + OneIf(loan.buydownIndicator.defined)
    + OneIf(loan.creditScore.defined)
    + OneIf(loan.dtiPct.defined)
    + OneIf(loan.downPaymentPct.defined)
    + OneIf(loan.downPaymentSourceType.defined)
    + OneIf(loan.sellerConcessionAmount.defined)
    + OneIf(loan.miType.defined)
    + OneIf(loan.miCoveragePct.defined)
    + OneIf(loan.channelType.defined)
    + OneIf(loan.docType.defined)
    + loan.extraDefined
}

datatype Num = NotFinite | Finite(x: real)

function LoanValue(pp: J): J
{
  var l := Get(pp, "loan_data");
  if Truthy(l) then l else JObj([])
}

const FIELD_NAMES: seq<seq<char>> := ["loan_purpose_type", "amortization_type", "loan_amount", "ltv_pct", "occupancy_type", "property_type", "number_of_units", "interest_rate_pct", "loan_term_months", "arm_index_type", "arm_margin_pct", "qualifying_rate_pct", "prepayment_penalty_indicator", "balloon_indicator", "negative_amortization_indicator", "interest_only_indicator", "buydown_indicator", "credit_score", "dti_pct", "down_payment_pct", "down_payment_source_type", "seller_concession_amount", "mi_type", "mi_coverage_pct", "channel_type", "doc_type"]

const RANGE_NAMES: seq<seq<char>> := ["loan_amount", "ltv_pct", "interest_rate_pct", "loan_term_months", "credit_score", "dti_pct", "number_of_units", "down_payment_pct", "mi_coverage_pct", "arm_margin_pct", "seller_concession_amount", "qualifying_rate_pct"]

predicate InDomain(pp: J)
{
  forall i :: 0 <= i < |FIELD_NAMES| ==> Converts(Get(LoanValue(pp), FIELD_NAMES[i]))
}

function Shape(v: J, n: Num): FieldVal
{
  var defined := v != JNull;
  FieldVal(defined, defined && v != JStr(""), if defined then Elem(v) else "", defined && n.Finite?,
           if defined && n.Finite? then n.x * (Scale as real) else 0.0, defined && Truthy(v), v.JStr?)
}

function Plain(pp: J, k: seq<char>): FieldVal { Shape(Get(LoanValue(pp), k), NotFinite) }

function Ranged(pp: J, k: seq<char>, n: Num): FieldVal { Shape(Get(LoanValue(pp), k), n) }

function DefinedEntries(es: seq<Entry>): int
  decreases |es|
{
  if |es| == 0 then 0 else (if es[0].val != JNull && es[0].key !in FIELD_NAMES then 1 else 0) + DefinedEntries(es[1..])
}

function DefinedItems(vs: seq<J>): int
  decreases |vs|
{
  if |vs| == 0 then 0 else (if vs[0] != JNull then 1 else 0) + DefinedItems(vs[1..])
}

// property names are counted in UTF-16 code units for text
function Units(s: seq<char>): int
  decreases |s|
{
  if |s| == 0 then 0 else (if s[0] >= '\U{10000}' then 2 else 1) + Units(s[1..])
}

function Extra(pp: J): int
{
  match LoanValue(pp)
  case JObj(es) => DefinedEntries(es)
  case JArr(vs) => DefinedItems(vs)
  case JStr(s) => Units(s)
  case _ => 0
}

function LoanOf(pp: J, nums: seq<Num>): Loan
  requires |nums| == 12
{
  Loan(
    Plain(pp, "loan_purpose_type"),
    Plain(pp, "amortization_type"),
    Ranged(pp, "loan_amount", nums[0]),
    Ranged(pp, "ltv_pct", nums[1]),
    Plain(pp, "occupancy_type"),
    Plain(pp, "property_type"),
    Ranged(pp, "number_of_units", nums[6]),
    Ranged(pp, "interest_rate_pct", nums[2]),
    Ranged(pp, "loan_term_months", nums[3]),
    Plain(pp, "arm_index_type"),
    Ranged(pp, "arm_margin_pct", nums[9]),
    Ranged(pp, "qualifying_rate_pct", nums[11]),
    Plain(pp, "prepayment_penalty_indicator"),
    Plain(pp, "balloon_indicator"),
    Plain(pp, "negative_amortization_indicator"),
    Plain(pp, "interest_only_indicator"),
    Plain(pp, "buydown_indicator"),
    Ranged(pp, "credit_score", nums[4]),
    Ranged(pp, "dti_pct", nums[5]),
    Ranged(pp, "down_payment_pct", nums[7]),
    Plain(pp, "down_payment_source_type"),
    Ranged(pp, "seller_concession_amount", nums[10]),
    Plain(pp, "mi_type"),
    Ranged(pp, "mi_coverage_pct", nums[8]),
    Plain(pp, "channel_type"),
    Plain(pp, "doc_type"),
    Extra(pp))
}

// ---- TwinCompute: scored contract method, one clause per output field ----

method TwinCompute(pp: J, nums: seq<Num>) returns (result: TwinPayload)
  requires |nums| == 12
  ensures result.lintPass == (|result.errors| == 0)
  ensures result.errors == ErrorsOf(LoanOf(pp, nums))
  ensures result.warnings == WarningsOf(LoanOf(pp, nums))
  ensures result.errorCount == |result.errors|
  ensures result.warningCount == |result.warnings|
  ensures result.fieldsSupplied == FieldsSupplied(LoanOf(pp, nums))
  ensures result.fieldResults == FieldResultsOf(LoanOf(pp, nums))
  ensures result.ulddPhase == "Phase 5"
  ensures result.ulddMandateDate == "2025-07-28"
  ensures result.tableVersion == "ULDD-PHASE5-ULAD-1.3-2025-07-28"
  ensures result.tableSource == "Fannie Mae ULDD Phase 5 Data Stencil (public, fanniemae.com); Freddie Mac ULAD Data Dictionary v1.3 (public, freddiemac.com); ULDD Phase 5 mandate effective 2025-07-28"
  ensures result.regulatoryBasis == "12 USC 4501 (FHFA); Fannie Mae ULDD Phase 5 mandate; Freddie Mac ULAD v1.3; Uniform Mortgage Data Program (UMDP)"
  ensures result.licenseNote == "Lints against public ULDD Phase 5 / ULAD data dictionaries. Does not embed or validate against the membership-licensed MISMO v3.x Reference Model schema."
  ensures result.piiNote == "All inputs are processed locally in your browser. No data is transmitted. Loan data is PII: use structural/synthetic inputs only."
{
  var loan := LoanOf(pp, nums);
  var errs := ErrorsOf(loan);
  var warns := WarningsOf(loan);
  result := TwinPayload(
    lintPass := |errs| == 0,
    errors := errs,
    warnings := warns,
    errorCount := |errs|,
    warningCount := |warns|,
    fieldsSupplied := FieldsSupplied(loan),
    fieldResults := FieldResultsOf(loan),
    ulddPhase := "Phase 5",
    ulddMandateDate := "2025-07-28",
    tableVersion := "ULDD-PHASE5-ULAD-1.3-2025-07-28",
    tableSource := "Fannie Mae ULDD Phase 5 Data Stencil (public, fanniemae.com); Freddie Mac ULAD Data Dictionary v1.3 (public, freddiemac.com); ULDD Phase 5 mandate effective 2025-07-28",
    regulatoryBasis := "12 USC 4501 (FHFA); Fannie Mae ULDD Phase 5 mandate; Freddie Mac ULAD v1.3; Uniform Mortgage Data Program (UMDP)",
    licenseNote := "Lints against public ULDD Phase 5 / ULAD data dictionaries. Does not embed or validate against the membership-licensed MISMO v3.x Reference Model schema.",
    piiNote := "All inputs are processed locally in your browser. No data is transmitted. Loan data is PII: use structural/synthetic inputs only."
  );
}

method TwinComputeFull(pp: J, nums: seq<Num>) returns (result: TwinPayload)
  requires |nums| == 12
{
  result := TwinCompute(pp, nums);
}

// ---- concrete fixture builders ----

function Absent(): FieldVal {
  FieldVal(false, false, "", false, 0.0, false, false)
}

function SVal(s: string): FieldVal {
  FieldVal(true, s != "", s, false, 0.0, s != "", true)
}

function NVal(n6: int): FieldVal {
  FieldVal(true, true, "", true, n6 as real, true, false)
}

function BVal(b: bool): FieldVal {
  FieldVal(true, true, if b then "true" else "false", true,
    (if b then Scale else 0) as real, b, false)
}

// Fixture 1: valid_uldd_record. All 13 required fields present, valid enums,
// in-range values, no optional fields.
function FixtureValid(): Loan {
  Loan(
    loanPurposeType := SVal("Purchase"),
    amortizationType := SVal("FixedRate"),
    loanAmount := NVal(400000 * Scale),
    ltvPct := NVal(80 * Scale),
    occupancyType := SVal("PrimaryResidence"),
    propertyType := SVal("Detached"),
    numberOfUnits := NVal(1 * Scale),
    interestRatePct := NVal(6500000),
    loanTermMonths := NVal(360 * Scale),
    armIndexType := Absent(),
    armMarginPct := Absent(),
    qualifyingRatePct := Absent(),
    prepaymentPenaltyIndicator := Absent(),
    balloonIndicator := Absent(),
    negativeAmortizationIndicator := Absent(),
    interestOnlyIndicator := Absent(),
    buydownIndicator := Absent(),
    creditScore := NVal(740 * Scale),
    dtiPct := NVal(38 * Scale),
    downPaymentPct := Absent(),
    downPaymentSourceType := Absent(),
    sellerConcessionAmount := Absent(),
    miType := Absent(),
    miCoveragePct := Absent(),
    channelType := SVal("Retail"),
    docType := SVal("FullDocumentation"),
    extraDefined := 0
  )
}

// Fixture 2: invalid_missing_and_bad_enum. Missing credit_score, dti_pct,
// channel_type, doc_type; invalid occupancy_type "OwnerOccupied".
function FixtureInvalid(): Loan {
  Loan(
    loanPurposeType := SVal("Purchase"),
    amortizationType := SVal("FixedRate"),
    loanAmount := NVal(400000 * Scale),
    ltvPct := NVal(80 * Scale),
    occupancyType := SVal("OwnerOccupied"),
    propertyType := SVal("Detached"),
    numberOfUnits := NVal(1 * Scale),
    interestRatePct := NVal(6500000),
    loanTermMonths := NVal(360 * Scale),
    armIndexType := Absent(),
    armMarginPct := Absent(),
    qualifyingRatePct := Absent(),
    prepaymentPenaltyIndicator := Absent(),
    balloonIndicator := Absent(),
    negativeAmortizationIndicator := Absent(),
    interestOnlyIndicator := Absent(),
    buydownIndicator := Absent(),
    creditScore := Absent(),
    dtiPct := Absent(),
    downPaymentPct := Absent(),
    downPaymentSourceType := Absent(),
    sellerConcessionAmount := Absent(),
    miType := Absent(),
    miCoveragePct := Absent(),
    channelType := Absent(),
    docType := Absent(),
    extraDefined := 0
  )
}

// Fixture 3: ARM-conditional and range/non-numeric errors.
// loan_amount is a non-numeric string, ltv_pct is 101, arm_margin_pct is 12,
// arm_index_type is absent while amortization_type is AdjustableRate.
function FixtureArmRange(): Loan {
  Loan(
    loanPurposeType := SVal("Purchase"),
    amortizationType := SVal("AdjustableRate"),
    loanAmount := SVal("abc"),
    ltvPct := NVal(101 * Scale),
    occupancyType := SVal("PrimaryResidence"),
    propertyType := SVal("Detached"),
    numberOfUnits := NVal(1 * Scale),
    interestRatePct := NVal(6500000),
    loanTermMonths := NVal(360 * Scale),
    armIndexType := Absent(),
    armMarginPct := NVal(12 * Scale),
    qualifyingRatePct := Absent(),
    prepaymentPenaltyIndicator := Absent(),
    balloonIndicator := Absent(),
    negativeAmortizationIndicator := Absent(),
    interestOnlyIndicator := Absent(),
    buydownIndicator := Absent(),
    creditScore := NVal(740 * Scale),
    dtiPct := NVal(38 * Scale),
    downPaymentPct := Absent(),
    downPaymentSourceType := Absent(),
    sellerConcessionAmount := Absent(),
    miType := Absent(),
    miCoveragePct := Absent(),
    channelType := SVal("Retail"),
    docType := SVal("FullDocumentation"),
    extraDefined := 0
  )
}

// Fixture 4: all three indicator warnings. FixedRate, balloon, negative
// amortization, NoMI with LTV 85.
function FixtureWarnings(): Loan {
  Loan(
    loanPurposeType := SVal("Purchase"),
    amortizationType := SVal("FixedRate"),
    loanAmount := NVal(400000 * Scale),
    ltvPct := NVal(85 * Scale),
    occupancyType := SVal("PrimaryResidence"),
    propertyType := SVal("Detached"),
    numberOfUnits := NVal(1 * Scale),
    interestRatePct := NVal(6500000),
    loanTermMonths := NVal(400 * Scale),
    armIndexType := Absent(),
    armMarginPct := Absent(),
    qualifyingRatePct := Absent(),
    prepaymentPenaltyIndicator := Absent(),
    balloonIndicator := BVal(true),
    negativeAmortizationIndicator := BVal(true),
    interestOnlyIndicator := Absent(),
    buydownIndicator := Absent(),
    creditScore := NVal(740 * Scale),
    dtiPct := NVal(38 * Scale),
    downPaymentPct := Absent(),
    downPaymentSourceType := Absent(),
    sellerConcessionAmount := Absent(),
    miType := SVal("NoMI"),
    miCoveragePct := Absent(),
    channelType := SVal("Retail"),
    docType := SVal("FullDocumentation"),
    extraDefined := 0
  )
}

// ---- non-vacuous witness lemmas ----

lemma WitnessValidRecord()
  ensures LintPass(FixtureValid())
  ensures ErrorCount(FixtureValid()) == 0
  ensures WarningCount(FixtureValid()) == 0
  ensures FieldsSupplied(FixtureValid()) == 13
  ensures ErrorsOf(FixtureValid()) == []
  ensures WarningsOf(FixtureValid()) == []
  ensures |FieldResultsOf(FixtureValid())| == 13
  ensures FieldResultsOf(FixtureValid())[0] == FieldResult("loan_purpose_type", true, true, "ok")
  ensures FieldResultsOf(FixtureValid())[12] == FieldResult("doc_type", true, true, "ok")
{
  var loan := FixtureValid();
  assert ErrorsOf(loan) == [];
  assert WarningsOf(loan) == [];
  assert FieldsSupplied(loan) == 13;
  assert |FieldResultsOf(loan)| == 13;
}

lemma WitnessInvalidMissingAndBadEnum()
  ensures !LintPass(FixtureInvalid())
  ensures ErrorCount(FixtureInvalid()) == 5
  ensures FieldsSupplied(FixtureInvalid()) == 9
  ensures ErrorsOf(FixtureInvalid()) == [
    RequiredMissing("credit_score"),
    RequiredMissing("dti_pct"),
    RequiredMissing("channel_type"),
    RequiredMissing("doc_type"),
    InvalidEnum("occupancy_type", "OwnerOccupied", AllowedOccupancy())
  ]
  ensures FieldResultsOf(FixtureInvalid())[9] == FieldResult("credit_score", true, false, "missing")
  ensures FieldResultsOf(FixtureInvalid())[12] == FieldResult("doc_type", true, false, "missing")
{
  var loan := FixtureInvalid();
  assert ErrorsOf(loan) == [
    RequiredMissing("credit_score"),
    RequiredMissing("dti_pct"),
    RequiredMissing("channel_type"),
    RequiredMissing("doc_type"),
    InvalidEnum("occupancy_type", "OwnerOccupied", AllowedOccupancy())
  ];
  assert FieldsSupplied(loan) == 9;
}

lemma WitnessArmRangeAndNonNumeric()
  ensures ErrorCount(FixtureArmRange()) == 4
  ensures FieldsSupplied(FixtureArmRange()) == 14
  ensures ErrorsOf(FixtureArmRange()) == [
    FieldNotNumeric("loan_amount"),
    ValueOutOfRange("ltv_pct", (101 * Scale) as real, 0, 100),
    ValueOutOfRange("arm_margin_pct", (12 * Scale) as real, 0, 10),
    ArmConditionalRequired("arm_index_type", "amortization_type=AdjustableRate")
  ]
  ensures WarningsOf(FixtureArmRange()) == []
{
  var loan := FixtureArmRange();
  assert ErrorsOf(loan) == [
    FieldNotNumeric("loan_amount"),
    ValueOutOfRange("ltv_pct", (101 * Scale) as real, 0, 100),
    ValueOutOfRange("arm_margin_pct", (12 * Scale) as real, 0, 10),
    ArmConditionalRequired("arm_index_type", "amortization_type=AdjustableRate")
  ];
}

lemma WitnessIndicatorWarnings()
  ensures LintPass(FixtureWarnings())
  ensures WarningCount(FixtureWarnings()) == 3
  ensures WarningsOf(FixtureWarnings()) == [
    BalloonLongTermReview("Balloon indicator with term > 360 months warrants delivery review"),
    NegAmFixedRateInconsistency("Negative amortization with fixed rate is atypical; verify loan type"),
    LtvOver80NoMi("LTV > 80% with NoMI typically requires agency credit enhancement or exception")
  ]
{
  var loan := FixtureWarnings();
  assert ErrorsOf(loan) == [];
  assert WarningsOf(loan) == [
    BalloonLongTermReview("Balloon indicator with term > 360 months warrants delivery review"),
    NegAmFixedRateInconsistency("Negative amortization with fixed rate is atypical; verify loan type"),
    LtvOver80NoMi("LTV > 80% with NoMI typically requires agency credit enhancement or exception")
  ];
}

method AssertSpec(pp: J, nums: seq<Num>)
  requires |nums| == 12
{
  var result := TwinCompute(pp, nums);
  assert result.lintPass == (|result.errors| == 0);
  assert result.errors == ErrorsOf(LoanOf(pp, nums));
  assert result.warnings == WarningsOf(LoanOf(pp, nums));
  assert result.errorCount == |result.errors|;
  assert result.warningCount == |result.warnings|;
  assert result.fieldsSupplied == FieldsSupplied(LoanOf(pp, nums));
  assert result.fieldResults == FieldResultsOf(LoanOf(pp, nums));
  assert result.ulddPhase == "Phase 5";
  assert result.ulddMandateDate == "2025-07-28";
  assert result.tableVersion == "ULDD-PHASE5-ULAD-1.3-2025-07-28";
  assert result.tableSource == "Fannie Mae ULDD Phase 5 Data Stencil (public, fanniemae.com); Freddie Mac ULAD Data Dictionary v1.3 (public, freddiemac.com); ULDD Phase 5 mandate effective 2025-07-28";
  assert result.regulatoryBasis == "12 USC 4501 (FHFA); Fannie Mae ULDD Phase 5 mandate; Freddie Mac ULAD v1.3; Uniform Mortgage Data Program (UMDP)";
  assert result.licenseNote == "Lints against public ULDD Phase 5 / ULAD data dictionaries. Does not embed or validate against the membership-licensed MISMO v3.x Reference Model schema.";
  assert result.piiNote == "All inputs are processed locally in your browser. No data is transmitted. Loan data is PII: use structural/synthetic inputs only.";
}
