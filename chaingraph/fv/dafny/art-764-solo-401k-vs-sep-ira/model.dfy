// Integer-only Dafny model of the self-employed retirement plan comparator.
// Models compute(pp).output_payload and compliance_flags as exact integers,
// booleans, strings and sequences. No floating point, no real, no quantifiers,
// no verification escapes.
//
// Money is integer cents. Every rate application is floor(a * bp / 10000).
// tax_year is an input: 2026 and 2027 have limit tables; any other year is a
// refusal. Raw inputs cross as tagged slots: for each numeric input the
// driver passes (isInteger, value), for the boolean plan input it passes
// (isBoolean, value), and for the parameter bag it passes (isObject).
// Every validation rule, limit, clamp, tie order, message and flag lives here.

// ---- fixed output text ----

const ScopeNoteText: string := "Estimates maximum CONTRIBUTION ceilings, not after-tax wealth. The marginal rate is a caller input, so tax_savings are a rate-times-contribution identity, not a projection. Not modelled: the Social Security wage base (Pub 505 2026 Worksheet 2-3 caps the 12.4% portion at $184,500, so the true SE rate falls below 15.3% above that base); the employer 25% ceiling measured on compensation net of the employee deferral; SIMPLE $18,100 small-employer limits and the 402(g) aggregation across an outside employer plan; the $400 net-earnings SE-tax floor; Roth catch-up wage thresholds; and plan administration, actuarial or audit cost. Amounts are integer cents with floor division; the Apex source page used IEEE-754 doubles and rounded for display, so sub-cent intermediates differ by construction."

const BadInputText: string := "policy_parameters must be an object carrying tax_year, net_income_usd_cents, age, marginal_rate_bp, existing_employer_plan and existing_deferrals_cents"
const BadTaxYearText: string := "tax_year must be a four-digit integer; the node reads no clock, so the tax year is an input, never \"this year\""
const NoLimitsPrefixText: string := "no IRS limit table is pinned for tax year "
const NoLimitsSuffixText: string := "; this node ships 2026, 2027 only. Extend LIMITS_BY_TAX_YEAR with a cited table rather than reusing another year's limits"
const BadNetIncomeText: string := "net_income_usd_cents must be an integer from 1 to 20000000000 ($0 is refused: a contributor with no net profit has no contribution ceiling to maximise, and the Apex source page silently substituted its 120000-dollar default on a zero input \U{2014} see DIFFERS.md row D2)"
const BadAgeText: string := "age must be an integer from 18 to 120 (age is age AT END OF TAX YEAR, the test 414(v) and 414(v)(2)(E) use)"
const BadMarginalRateText: string := "marginal_rate_bp must be an integer from 0 to 10000 (basis points of one; 2400 = 24%)"
const BadExistingPlanText: string := "existing_employer_plan must be a boolean; it is echoed and flagged, never used in the arithmetic (see SCOPE_NOTE and DIFFERS.md row D4)"
const BadExistingDeferralsText: string := "existing_deferrals_cents must be an integer from 0 to 72000000 (elective deferrals already made to an outside employer plan in the tax year)"

const RefusedFlag: string := "ART764_INPUT_REFUSED"
const SuperBandFlag: string := "ART764_SUPER_CATCHUP_BAND"
const ExistingPlanFlag: string := "ART764_EXISTING_PLAN_NOT_MODELED"

// ---- output datatypes ----

datatype MaybeInt = NoInt | SomeInt(intVal: int)
datatype MaybeBool = NoBool | SomeBool(boolVal: bool)
datatype MaybeStr = NoStr | SomeStr(strVal: string)

datatype SoloInfo = SoloInfo(
  soloEmployeeCents: int,
  soloCatchupCents: int,
  soloEmployerCents: int,
  soloTotalCents: int,
  soloSavingsCents: int,
  soloBindingDeferral: string,
  soloBindingEmployer: string,
  soloBindingTotal: string
)

datatype SepInfo = SepInfo(
  sepTotalCents: int,
  sepSavingsCents: int,
  sepBindingContribution: string
)

datatype SimpleInfo = SimpleInfo(
  simpleEmployeeCents: int,
  simpleEmployerCents: int,
  simpleTotalCents: int,
  simpleSavingsCents: int,
  simpleBindingEmployee: string
)

datatype RankEntry = RankEntry(rankPlan: string, rankTotalCents: int)
datatype DomainError = DomainError(code: string, errorText: string)

datatype MaybeSolo = NoSolo | SomeSolo(soloVal: SoloInfo)
datatype MaybeSep = NoSep | SomeSep(sepVal: SepInfo)
datatype MaybeSimple = NoSimple | SomeSimple(simpleVal: SimpleInfo)

datatype TwinPayload = TwinPayload(
  taxYear: MaybeInt,
  netIncome: MaybeInt,
  seTaxBase: MaybeInt,
  seTax: MaybeInt,
  halfSeDeduction: MaybeInt,
  netEarnings: MaybeInt,
  age: MaybeInt,
  marginalRate: MaybeInt,
  catchupEligible: MaybeBool,
  superCatchupBand: MaybeBool,
  existingPlan: MaybeBool,
  existingDeferrals: MaybeInt,
  solo: MaybeSolo,
  sep: MaybeSep,
  simple: MaybeSimple,
  ranking: seq<RankEntry>,
  winner: MaybeStr,
  winnerTied: MaybeBool,
  winnerTieOrder: seq<string>,
  refusalReason: MaybeStr,
  domainErrors: seq<DomainError>,
  scopeNote: string
)

datatype TwinFull = TwinFull(
  payload: TwinPayload,
  complianceFlags: seq<string>
)

// ---- digits and small pure helpers ----

function DigitChar(d: int): char {
  if d == 0 then '0'
  else if d == 1 then '1'
  else if d == 2 then '2'
  else if d == 3 then '3'
  else if d == 4 then '4'
  else if d == 5 then '5'
  else if d == 6 then '6'
  else if d == 7 then '7'
  else if d == 8 then '8'
  else '9'
}

// Four-digit decimal text for an integer in [1000, 9999].
function FourDigitText(n: int): string {
  [DigitChar(n / 1000), DigitChar((n / 100) % 10), DigitChar((n / 10) % 10), DigitChar(n % 10)]
}

// Floor rate application in basis points.
function {:opaque} ApplyBp(amount: int, bp: int): int
  ensures ApplyBp(amount, bp) == amount * bp / 10000
{
  amount * bp / 10000
}

function {:opaque} MinOf(a: int, b: int): int
  ensures MinOf(a, b) == (if a < b then a else b)
{
  if a < b then a else b
}

function {:opaque} MaxZero(a: int): int
  ensures MaxZero(a) == (if a > 0 then a else 0)
{
  if a > 0 then a else 0
}

// ---- published limits by tax year ----

function {:opaque} SoloDeferralLimit(ty: int): int
  ensures SoloDeferralLimit(ty) == (if ty == 2026 then 2450000 else 2550000)
{
  if ty == 2026 then 2450000 else 2550000
}

// Age-banded 401(k) catch-up: 60 to 63 is the super band, 50 and over is the
// standard band, younger is zero. The super band wins over the 50+ band.
function {:opaque} SoloCatchupLimit(ty: int, age: int): int
  ensures SoloCatchupLimit(ty, age) == (if age >= 60 && age <= 63 then (if ty == 2026 then 1125000 else 1175000) else if age >= 50 then (if ty == 2026 then 800000 else 850000) else 0)
{
  if age >= 60 && age <= 63 then (if ty == 2026 then 1125000 else 1175000)
  else if age >= 50 then (if ty == 2026 then 800000 else 850000)
  else 0
}

function {:opaque} Section415cLimit(ty: int): int
  ensures Section415cLimit(ty) == (if ty == 2026 then 7200000 else 7500000)
{
  if ty == 2026 then 7200000 else 7500000
}

function {:opaque} SepCapLimit(ty: int): int
  ensures SepCapLimit(ty) == (if ty == 2026 then 7200000 else 7500000)
{
  if ty == 2026 then 7200000 else 7500000
}

function {:opaque} SepCapLabel(ty: int): string
  ensures SepCapLabel(ty) == (if ty == 2026 then "sep_annual_cap_72000" else "sep_annual_cap_75000")
{
  if ty == 2026 then "sep_annual_cap_72000" else "sep_annual_cap_75000"
}

function {:opaque} SimpleBaseLimit(ty: int): int
  ensures SimpleBaseLimit(ty) == (if ty == 2026 then 1700000 else 1750000)
{
  if ty == 2026 then 1700000 else 1750000
}

function {:opaque} SimpleCatchupLimit(age: int): int
  ensures SimpleCatchupLimit(age) == (if age >= 60 && age <= 63 then 525000 else if age >= 50 then 400000 else 0)
{
  if age >= 60 && age <= 63 then 525000
  else if age >= 50 then 400000
  else 0
}

// SEP rate for a self-employed person: floor(netEarnings * 2500 / 12500),
// the plan rate r / (1 + r) with r = 25%.
function {:opaque} SepRateAmount(netEarnings: int): int
  ensures SepRateAmount(netEarnings) == netEarnings * 2500 / 12500
{
  netEarnings * 2500 / 12500
}

// ---- binding cap labels ----

function {:opaque} BindingDeferralName(netEarnings: int, room: int): string
  ensures BindingDeferralName(netEarnings, room) == (if netEarnings < room then "net_earnings" else "deferral_limit_less_existing_deferrals")
{
  if netEarnings < room then "net_earnings" else "deferral_limit_less_existing_deferrals"
}

function {:opaque} BindingEmployerName(rateAmount: int, headroom: int, employerRaw: int): string
  ensures BindingEmployerName(rateAmount, headroom, employerRaw) == (if rateAmount <= headroom then "employer_25pct_of_net_earnings" else if employerRaw < 0 then "no_415c_headroom_after_deferral" else "section415c_less_employee_deferral")
{
  if rateAmount <= headroom then "employer_25pct_of_net_earnings"
  else if employerRaw < 0 then "no_415c_headroom_after_deferral"
  else "section415c_less_employee_deferral"
}

function {:opaque} BindingTotalName(total: int, totalRaw: int): string
  ensures BindingTotalName(total, totalRaw) == (if total < totalRaw then "section415c_plus_catchup" else "not_capped")
{
  if total < totalRaw then "section415c_plus_catchup" else "not_capped"
}

function {:opaque} BindingSepName(sepRateAmount: int, sepCap: int, ty: int): string
  ensures BindingSepName(sepRateAmount, sepCap, ty) == (if sepRateAmount <= sepCap then "sep_25pct_of_net_earnings" else if ty == 2026 then "sep_annual_cap_72000" else "sep_annual_cap_75000")
{
  if sepRateAmount <= sepCap then "sep_25pct_of_net_earnings"
  else if ty == 2026 then "sep_annual_cap_72000"
  else "sep_annual_cap_75000"
}

function {:opaque} BindingSimpleName(basePlusCatchup: int, netIncome: int): string
  ensures BindingSimpleName(basePlusCatchup, netIncome) == (if basePlusCatchup <= netIncome then "simple_base_plus_catchup" else "net_income")
{
  if basePlusCatchup <= netIncome then "simple_base_plus_catchup" else "net_income"
}

// ---- winner selection: earliest plan in declared order wins a tie ----

function {:opaque} WinnerName(solo: int, sep: int, simple: int): string
  ensures WinnerName(solo, sep, simple) == (if solo >= sep && solo >= simple then "solo_401k" else if sep >= simple then "sep_ira" else "simple_ira")
{
  if solo >= sep && solo >= simple then "solo_401k"
  else if sep >= simple then "sep_ira"
  else "simple_ira"
}

function {:opaque} WinnerTied(solo: int, sep: int, simple: int): bool
  ensures WinnerTied(solo, sep, simple) == (var m := (if solo >= sep && solo >= simple then solo else if sep >= simple then sep else simple); (solo == m && sep == m) || (solo == m && simple == m) || (sep == m && simple == m))
{
  var m := if solo >= sep && solo >= simple then solo else if sep >= simple then sep else simple;
  (solo == m && sep == m) || (solo == m && simple == m) || (sep == m && simple == m)
}

// ---- refusal payload builder ----

function RefusalPayload(code: string, text: string): TwinPayload {
  TwinPayload(
    taxYear := NoInt,
    netIncome := NoInt,
    seTaxBase := NoInt,
    seTax := NoInt,
    halfSeDeduction := NoInt,
    netEarnings := NoInt,
    age := NoInt,
    marginalRate := NoInt,
    catchupEligible := NoBool,
    superCatchupBand := NoBool,
    existingPlan := NoBool,
    existingDeferrals := NoInt,
    solo := NoSolo,
    sep := NoSep,
    simple := NoSimple,
    ranking := [],
    winner := NoStr,
    winnerTied := NoBool,
    winnerTieOrder := [],
    refusalReason := SomeStr(code),
    domainErrors := [DomainError(code, text)],
    scopeNote := ScopeNoteText
  )
}

// ---- TwinCompute: the scored contract ----

method TwinCompute(
  isObject: bool,
  taxYearIsInt: bool, taxYear: int,
  netIncomeIsInt: bool, netIncome: int,
  ageIsInt: bool, age: int,
  marginalRateIsInt: bool, marginalRate: int,
  planIsBool: bool, plan: bool,
  deferralsIsInt: bool, deferrals: int
) returns (result: TwinFull)
  // Refusal branches: each invalid input has one fixed reason and message.
  ensures !isObject ==> (result.payload.refusalReason == SomeStr("REFUSED_BAD_INPUT") && result.payload.domainErrors == [DomainError("REFUSED_BAD_INPUT", BadInputText)])
  ensures isObject && !(taxYearIsInt && 1000 <= taxYear && taxYear <= 9999) ==> (result.payload.refusalReason == SomeStr("REFUSED_BAD_TAX_YEAR") && result.payload.domainErrors == [DomainError("REFUSED_BAD_TAX_YEAR", BadTaxYearText)])
  ensures isObject && taxYearIsInt && 1000 <= taxYear && taxYear <= 9999 && taxYear != 2026 && taxYear != 2027 ==> (result.payload.refusalReason == SomeStr("NO_LIMITS_FOR_TAX_YEAR") && result.payload.domainErrors == [DomainError("NO_LIMITS_FOR_TAX_YEAR", NoLimitsPrefixText + FourDigitText(taxYear) + NoLimitsSuffixText)])
  ensures isObject && taxYearIsInt && (taxYear == 2026 || taxYear == 2027) && !(netIncomeIsInt && 1 <= netIncome && netIncome <= 20000000000) ==> (result.payload.refusalReason == SomeStr("REFUSED_BAD_NET_INCOME") && result.payload.domainErrors == [DomainError("REFUSED_BAD_NET_INCOME", BadNetIncomeText)])
  ensures isObject && taxYearIsInt && (taxYear == 2026 || taxYear == 2027) && netIncomeIsInt && 1 <= netIncome && netIncome <= 20000000000 && !(ageIsInt && 18 <= age && age <= 120) ==> (result.payload.refusalReason == SomeStr("REFUSED_BAD_AGE") && result.payload.domainErrors == [DomainError("REFUSED_BAD_AGE", BadAgeText)])
  ensures isObject && taxYearIsInt && (taxYear == 2026 || taxYear == 2027) && netIncomeIsInt && 1 <= netIncome && netIncome <= 20000000000 && ageIsInt && 18 <= age && age <= 120 && !(marginalRateIsInt && 0 <= marginalRate && marginalRate <= 10000) ==> (result.payload.refusalReason == SomeStr("REFUSED_BAD_MARGINAL_RATE") && result.payload.domainErrors == [DomainError("REFUSED_BAD_MARGINAL_RATE", BadMarginalRateText)])
  ensures isObject && taxYearIsInt && (taxYear == 2026 || taxYear == 2027) && netIncomeIsInt && 1 <= netIncome && netIncome <= 20000000000 && ageIsInt && 18 <= age && age <= 120 && marginalRateIsInt && 0 <= marginalRate && marginalRate <= 10000 && !planIsBool ==> (result.payload.refusalReason == SomeStr("REFUSED_BAD_EXISTING_PLAN") && result.payload.domainErrors == [DomainError("REFUSED_BAD_EXISTING_PLAN", BadExistingPlanText)])
  ensures isObject && taxYearIsInt && (taxYear == 2026 || taxYear == 2027) && netIncomeIsInt && 1 <= netIncome && netIncome <= 20000000000 && ageIsInt && 18 <= age && age <= 120 && marginalRateIsInt && 0 <= marginalRate && marginalRate <= 10000 && planIsBool && !(deferralsIsInt && 0 <= deferrals && deferrals <= 72000000) ==> (result.payload.refusalReason == SomeStr("REFUSED_BAD_EXISTING_DEFERRALS") && result.payload.domainErrors == [DomainError("REFUSED_BAD_EXISTING_DEFERRALS", BadExistingDeferralsText)])
  // Every valid input takes the computed branch.
  ensures isObject && taxYearIsInt && (taxYear == 2026 || taxYear == 2027) && netIncomeIsInt && 1 <= netIncome && netIncome <= 20000000000 && ageIsInt && 18 <= age && age <= 120 && marginalRateIsInt && 0 <= marginalRate && marginalRate <= 10000 && planIsBool && deferralsIsInt && 0 <= deferrals && deferrals <= 72000000 ==> result.payload.refusalReason == NoStr
  // Refusal payload shape: all computed values are absent and flags are fixed.
  ensures result.payload.refusalReason.SomeStr? ==> (result.payload.ranking == [] && result.payload.winner == NoStr && result.payload.winnerTied == NoBool && result.payload.taxYear == NoInt && result.payload.netIncome == NoInt && result.payload.seTaxBase == NoInt && result.payload.seTax == NoInt && result.payload.halfSeDeduction == NoInt && result.payload.netEarnings == NoInt && result.payload.age == NoInt && result.payload.marginalRate == NoInt && result.payload.catchupEligible == NoBool && result.payload.superCatchupBand == NoBool && result.payload.existingPlan == NoBool && result.payload.existingDeferrals == NoInt && result.payload.solo == NoSolo && result.payload.sep == NoSep && result.payload.simple == NoSimple && result.payload.winnerTieOrder == [] && result.payload.scopeNote == ScopeNoteText && result.complianceFlags == [RefusedFlag])
  // Computed branch: echoed inputs.
  ensures result.payload.refusalReason == NoStr ==> result.payload.taxYear == SomeInt(taxYear)
  ensures result.payload.refusalReason == NoStr ==> result.payload.netIncome == SomeInt(netIncome)
  ensures result.payload.refusalReason == NoStr ==> result.payload.age == SomeInt(age)
  ensures result.payload.refusalReason == NoStr ==> result.payload.marginalRate == SomeInt(marginalRate)
  ensures result.payload.refusalReason == NoStr ==> result.payload.existingPlan == SomeBool(plan)
  ensures result.payload.refusalReason == NoStr ==> result.payload.existingDeferrals == SomeInt(deferrals)
  // Computed branch: self-employment tax chain.
  ensures result.payload.refusalReason == NoStr ==> result.payload.seTaxBase == SomeInt(netIncome * 9235 / 10000)
  ensures result.payload.refusalReason == NoStr ==> result.payload.seTax == SomeInt((netIncome * 9235 / 10000) * 1530 / 10000)
  ensures result.payload.refusalReason == NoStr ==> result.payload.halfSeDeduction == SomeInt(((netIncome * 9235 / 10000) * 1530 / 10000) * 5000 / 10000)
  ensures result.payload.refusalReason == NoStr ==> result.payload.netEarnings == SomeInt(netIncome - (((netIncome * 9235 / 10000) * 1530 / 10000) * 5000 / 10000))
  // Computed branch: age band conditions.
  ensures result.payload.refusalReason == NoStr ==> result.payload.catchupEligible == SomeBool(age >= 50)
  ensures result.payload.refusalReason == NoStr ==> result.payload.superCatchupBand == SomeBool(age >= 60 && age <= 63)
  // Computed branch: solo 401(k) object.
  ensures result.payload.refusalReason == NoStr ==> (var netE := netIncome - (((netIncome * 9235 / 10000) * 1530 / 10000) * 5000 / 10000); var sc := (if age >= 60 && age <= 63 then (if taxYear == 2026 then 1125000 else 1175000) else if age >= 50 then (if taxYear == 2026 then 800000 else 850000) else 0); var dl := (if taxYear == 2026 then 2450000 else 2550000); var room := (if dl + sc - deferrals > 0 then dl + sc - deferrals else 0); var emp := (if netE < room then netE else room); var baseRoom := (if dl - deferrals > 0 then dl - deferrals else 0); var inAA := (if emp < baseRoom then emp else baseRoom); var rateAmt := netE * 2500 / 10000; var c415 := (if taxYear == 2026 then 7200000 else 7500000); var headroom := c415 - inAA; var erRaw := (if rateAmt < headroom then rateAmt else headroom); var er := (if erRaw > 0 then erRaw else 0); var rawTotal := emp + er; var total := (if rawTotal < c415 + sc then rawTotal else c415 + sc); result.payload.solo == SomeSolo(SoloInfo(emp, sc, er, total, total * marginalRate / 10000, (if netE < room then "net_earnings" else "deferral_limit_less_existing_deferrals"), (if rateAmt <= headroom then "employer_25pct_of_net_earnings" else if erRaw < 0 then "no_415c_headroom_after_deferral" else "section415c_less_employee_deferral"), (if total < rawTotal then "section415c_plus_catchup" else "not_capped"))))
  // Computed branch: SEP-IRA object.
  ensures result.payload.refusalReason == NoStr ==> (var netE := netIncome - (((netIncome * 9235 / 10000) * 1530 / 10000) * 5000 / 10000); var cap := (if taxYear == 2026 then 7200000 else 7500000); var sepRate := netE * 2500 / 12500; var sepC := (if sepRate < cap then sepRate else cap); result.payload.sep == SomeSep(SepInfo(sepC, sepC * marginalRate / 10000, (if sepRate <= cap then "sep_25pct_of_net_earnings" else if taxYear == 2026 then "sep_annual_cap_72000" else "sep_annual_cap_75000"))))
  // Computed branch: SIMPLE IRA object.
  ensures result.payload.refusalReason == NoStr ==> (var sb := (if taxYear == 2026 then 1700000 else 1750000); var sca := (if age >= 60 && age <= 63 then 525000 else if age >= 50 then 400000 else 0); var sEmp := (if sb + sca < netIncome then sb + sca else netIncome); var sEr := netIncome * 200 / 10000; result.payload.simple == SomeSimple(SimpleInfo(sEmp, sEr, sEmp + sEr, sEmp * marginalRate / 10000, (if sb + sca <= netIncome then "simple_base_plus_catchup" else "net_income"))))
  // Computed branch: ranking, winner and tie.
  ensures result.payload.refusalReason == NoStr ==> (var netE := netIncome - (((netIncome * 9235 / 10000) * 1530 / 10000) * 5000 / 10000); var sc := (if age >= 60 && age <= 63 then (if taxYear == 2026 then 1125000 else 1175000) else if age >= 50 then (if taxYear == 2026 then 800000 else 850000) else 0); var dl := (if taxYear == 2026 then 2450000 else 2550000); var room := (if dl + sc - deferrals > 0 then dl + sc - deferrals else 0); var emp := (if netE < room then netE else room); var baseRoom := (if dl - deferrals > 0 then dl - deferrals else 0); var inAA := (if emp < baseRoom then emp else baseRoom); var rateAmt := netE * 2500 / 10000; var c415 := (if taxYear == 2026 then 7200000 else 7500000); var headroom := c415 - inAA; var erRaw := (if rateAmt < headroom then rateAmt else headroom); var er := (if erRaw > 0 then erRaw else 0); var rawTotal := emp + er; var total := (if rawTotal < c415 + sc then rawTotal else c415 + sc); var cap := (if taxYear == 2026 then 7200000 else 7500000); var sepRate := netE * 2500 / 12500; var sepC := (if sepRate < cap then sepRate else cap); var sb := (if taxYear == 2026 then 1700000 else 1750000); var sca := (if age >= 60 && age <= 63 then 525000 else if age >= 50 then 400000 else 0); var sEmp := (if sb + sca < netIncome then sb + sca else netIncome); var sTot := sEmp + netIncome * 200 / 10000; result.payload.ranking == [RankEntry("solo_401k", total), RankEntry("sep_ira", sepC), RankEntry("simple_ira", sTot)])
  ensures result.payload.refusalReason == NoStr ==> (var netE := netIncome - (((netIncome * 9235 / 10000) * 1530 / 10000) * 5000 / 10000); var sc := (if age >= 60 && age <= 63 then (if taxYear == 2026 then 1125000 else 1175000) else if age >= 50 then (if taxYear == 2026 then 800000 else 850000) else 0); var dl := (if taxYear == 2026 then 2450000 else 2550000); var room := (if dl + sc - deferrals > 0 then dl + sc - deferrals else 0); var emp := (if netE < room then netE else room); var baseRoom := (if dl - deferrals > 0 then dl - deferrals else 0); var inAA := (if emp < baseRoom then emp else baseRoom); var rateAmt := netE * 2500 / 10000; var c415 := (if taxYear == 2026 then 7200000 else 7500000); var headroom := c415 - inAA; var erRaw := (if rateAmt < headroom then rateAmt else headroom); var er := (if erRaw > 0 then erRaw else 0); var rawTotal := emp + er; var total := (if rawTotal < c415 + sc then rawTotal else c415 + sc); var cap := (if taxYear == 2026 then 7200000 else 7500000); var sepRate := netE * 2500 / 12500; var sepC := (if sepRate < cap then sepRate else cap); var sb := (if taxYear == 2026 then 1700000 else 1750000); var sca := (if age >= 60 && age <= 63 then 525000 else if age >= 50 then 400000 else 0); var sEmp := (if sb + sca < netIncome then sb + sca else netIncome); var sTot := sEmp + netIncome * 200 / 10000; result.payload.winner == SomeStr(if total >= sepC && total >= sTot then "solo_401k" else if sepC >= sTot then "sep_ira" else "simple_ira"))
  ensures result.payload.refusalReason == NoStr ==> (var netE := netIncome - (((netIncome * 9235 / 10000) * 1530 / 10000) * 5000 / 10000); var sc := (if age >= 60 && age <= 63 then (if taxYear == 2026 then 1125000 else 1175000) else if age >= 50 then (if taxYear == 2026 then 800000 else 850000) else 0); var dl := (if taxYear == 2026 then 2450000 else 2550000); var room := (if dl + sc - deferrals > 0 then dl + sc - deferrals else 0); var emp := (if netE < room then netE else room); var baseRoom := (if dl - deferrals > 0 then dl - deferrals else 0); var inAA := (if emp < baseRoom then emp else baseRoom); var rateAmt := netE * 2500 / 10000; var c415 := (if taxYear == 2026 then 7200000 else 7500000); var headroom := c415 - inAA; var erRaw := (if rateAmt < headroom then rateAmt else headroom); var er := (if erRaw > 0 then erRaw else 0); var rawTotal := emp + er; var total := (if rawTotal < c415 + sc then rawTotal else c415 + sc); var cap := (if taxYear == 2026 then 7200000 else 7500000); var sepRate := netE * 2500 / 12500; var sepC := (if sepRate < cap then sepRate else cap); var sb := (if taxYear == 2026 then 1700000 else 1750000); var sca := (if age >= 60 && age <= 63 then 525000 else if age >= 50 then 400000 else 0); var sEmp := (if sb + sca < netIncome then sb + sca else netIncome); var sTot := sEmp + netIncome * 200 / 10000; var m := (if total >= sepC && total >= sTot then total else if sepC >= sTot then sepC else sTot); result.payload.winnerTied == SomeBool((total == m && sepC == m) || (total == m && sTot == m) || (sepC == m && sTot == m)))
  // Computed branch: constants and flags.
  ensures result.payload.refusalReason == NoStr ==> result.payload.winnerTieOrder == ["solo_401k", "sep_ira", "simple_ira"]
  ensures result.payload.refusalReason == NoStr ==> (result.payload.domainErrors == [] && result.payload.scopeNote == ScopeNoteText)
  ensures result.payload.refusalReason == NoStr ==> result.complianceFlags == (if age >= 60 && age <= 63 then [SuperBandFlag] else []) + (if plan then [ExistingPlanFlag] else [])
{
  if !isObject {
    result := TwinFull(RefusalPayload("REFUSED_BAD_INPUT", BadInputText), [RefusedFlag]);
  } else if !(taxYearIsInt && 1000 <= taxYear && taxYear <= 9999) {
    result := TwinFull(RefusalPayload("REFUSED_BAD_TAX_YEAR", BadTaxYearText), [RefusedFlag]);
  } else if taxYear != 2026 && taxYear != 2027 {
    result := TwinFull(RefusalPayload("NO_LIMITS_FOR_TAX_YEAR", NoLimitsPrefixText + FourDigitText(taxYear) + NoLimitsSuffixText), [RefusedFlag]);
  } else if !(netIncomeIsInt && 1 <= netIncome && netIncome <= 20000000000) {
    result := TwinFull(RefusalPayload("REFUSED_BAD_NET_INCOME", BadNetIncomeText), [RefusedFlag]);
  } else if !(ageIsInt && 18 <= age && age <= 120) {
    result := TwinFull(RefusalPayload("REFUSED_BAD_AGE", BadAgeText), [RefusedFlag]);
  } else if !(marginalRateIsInt && 0 <= marginalRate && marginalRate <= 10000) {
    result := TwinFull(RefusalPayload("REFUSED_BAD_MARGINAL_RATE", BadMarginalRateText), [RefusedFlag]);
  } else if !planIsBool {
    result := TwinFull(RefusalPayload("REFUSED_BAD_EXISTING_PLAN", BadExistingPlanText), [RefusedFlag]);
  } else if !(deferralsIsInt && 0 <= deferrals && deferrals <= 72000000) {
    result := TwinFull(RefusalPayload("REFUSED_BAD_EXISTING_DEFERRALS", BadExistingDeferralsText), [RefusedFlag]);
  } else {
    var seBase := ApplyBp(netIncome, 9235);
    var seTax := ApplyBp(seBase, 1530);
    var halfDed := ApplyBp(seTax, 5000);
    var netE := netIncome - halfDed;
    var catchEligible := age >= 50;
    var superBand := age >= 60 && age <= 63;
    var sc := SoloCatchupLimit(taxYear, age);
    var dl := SoloDeferralLimit(taxYear);
    var room := MaxZero(dl + sc - deferrals);
    var emp := MinOf(netE, room);
    var baseRoom := MaxZero(dl - deferrals);
    var inAA := MinOf(emp, baseRoom);
    var rateAmt := ApplyBp(netE, 2500);
    var c415 := Section415cLimit(taxYear);
    var headroom := c415 - inAA;
    var erRaw := MinOf(rateAmt, headroom);
    var er := MaxZero(erRaw);
    var rawTotal := emp + er;
    var total := MinOf(rawTotal, c415 + sc);
    var soloSavings := ApplyBp(total, marginalRate);
    var sepRate := SepRateAmount(netE);
    var sepCap := SepCapLimit(taxYear);
    var sepC := MinOf(sepRate, sepCap);
    var sepSavings := ApplyBp(sepC, marginalRate);
    var sb := SimpleBaseLimit(taxYear);
    var sca := SimpleCatchupLimit(age);
    var sEmp := MinOf(sb + sca, netIncome);
    var sEr := ApplyBp(netIncome, 200);
    var sTot := sEmp + sEr;
    var sSav := ApplyBp(sEmp, marginalRate);
    var winnerName := WinnerName(total, sepC, sTot);
    var winnerTied := WinnerTied(total, sepC, sTot);
    var rank := [RankEntry("solo_401k", total), RankEntry("sep_ira", sepC), RankEntry("simple_ira", sTot)];
    var flags: seq<string> := (if superBand then [SuperBandFlag] else []) + (if plan then [ExistingPlanFlag] else []);
    var soloInfo := SoloInfo(emp, sc, er, total, soloSavings, BindingDeferralName(netE, room), BindingEmployerName(rateAmt, headroom, erRaw), BindingTotalName(total, rawTotal));
    var sepInfo := SepInfo(sepC, sepSavings, BindingSepName(sepRate, sepCap, taxYear));
    var simpleInfo := SimpleInfo(sEmp, sEr, sTot, sSav, BindingSimpleName(sb + sca, netIncome));
    result := TwinFull(
      TwinPayload(
        taxYear := SomeInt(taxYear),
        netIncome := SomeInt(netIncome),
        seTaxBase := SomeInt(seBase),
        seTax := SomeInt(seTax),
        halfSeDeduction := SomeInt(halfDed),
        netEarnings := SomeInt(netE),
        age := SomeInt(age),
        marginalRate := SomeInt(marginalRate),
        catchupEligible := SomeBool(catchEligible),
        superCatchupBand := SomeBool(superBand),
        existingPlan := SomeBool(plan),
        existingDeferrals := SomeInt(deferrals),
        solo := SomeSolo(soloInfo),
        sep := SomeSep(sepInfo),
        simple := SomeSimple(simpleInfo),
        ranking := rank,
        winner := SomeStr(winnerName),
        winnerTied := SomeBool(winnerTied),
        winnerTieOrder := ["solo_401k", "sep_ira", "simple_ira"],
        refusalReason := NoStr,
        domainErrors := [],
        scopeNote := ScopeNoteText
      ),
      flags
    );
  }
}

// ---- TwinComputeFull: the driver entry point, one call only ----

method TwinComputeFull(
  isObject: bool,
  taxYearIsInt: bool, taxYear: int,
  netIncomeIsInt: bool, netIncome: int,
  ageIsInt: bool, age: int,
  marginalRateIsInt: bool, marginalRate: int,
  planIsBool: bool, plan: bool,
  deferralsIsInt: bool, deferrals: int
) returns (o: TwinFull)
{
  o := TwinCompute(isObject, taxYearIsInt, taxYear, netIncomeIsInt, netIncome, ageIsInt, age, marginalRateIsInt, marginalRate, planIsBool, plan, deferralsIsInt, deferrals);
}

// ---- AssertSpec: calls TwinCompute and asserts each contract clause ----

method AssertSpec(
  isObject: bool,
  taxYearIsInt: bool, taxYear: int,
  netIncomeIsInt: bool, netIncome: int,
  ageIsInt: bool, age: int,
  marginalRateIsInt: bool, marginalRate: int,
  planIsBool: bool, plan: bool,
  deferralsIsInt: bool, deferrals: int
)
{
  var result := TwinCompute(isObject, taxYearIsInt, taxYear, netIncomeIsInt, netIncome, ageIsInt, age, marginalRateIsInt, marginalRate, planIsBool, plan, deferralsIsInt, deferrals);
  if result.payload.refusalReason == NoStr {
    assert result.payload.taxYear == SomeInt(taxYear);
    assert result.payload.netIncome == SomeInt(netIncome);
    assert result.payload.age == SomeInt(age);
    assert result.payload.marginalRate == SomeInt(marginalRate);
    assert result.payload.existingPlan == SomeBool(plan);
    assert result.payload.existingDeferrals == SomeInt(deferrals);
    assert result.payload.seTaxBase == SomeInt(netIncome * 9235 / 10000);
    assert result.payload.seTax == SomeInt((netIncome * 9235 / 10000) * 1530 / 10000);
    assert result.payload.halfSeDeduction == SomeInt(((netIncome * 9235 / 10000) * 1530 / 10000) * 5000 / 10000);
    assert result.payload.netEarnings == SomeInt(netIncome - (((netIncome * 9235 / 10000) * 1530 / 10000) * 5000 / 10000));
    assert result.payload.catchupEligible == SomeBool(age >= 50);
    assert result.payload.superCatchupBand == SomeBool(age >= 60 && age <= 63);
    assert (var netE := netIncome - (((netIncome * 9235 / 10000) * 1530 / 10000) * 5000 / 10000); var sc := (if age >= 60 && age <= 63 then (if taxYear == 2026 then 1125000 else 1175000) else if age >= 50 then (if taxYear == 2026 then 800000 else 850000) else 0); var dl := (if taxYear == 2026 then 2450000 else 2550000); var room := (if dl + sc - deferrals > 0 then dl + sc - deferrals else 0); var emp := (if netE < room then netE else room); var baseRoom := (if dl - deferrals > 0 then dl - deferrals else 0); var inAA := (if emp < baseRoom then emp else baseRoom); var rateAmt := netE * 2500 / 10000; var c415 := (if taxYear == 2026 then 7200000 else 7500000); var headroom := c415 - inAA; var erRaw := (if rateAmt < headroom then rateAmt else headroom); var er := (if erRaw > 0 then erRaw else 0); var rawTotal := emp + er; var total := (if rawTotal < c415 + sc then rawTotal else c415 + sc); result.payload.solo == SomeSolo(SoloInfo(emp, sc, er, total, total * marginalRate / 10000, (if netE < room then "net_earnings" else "deferral_limit_less_existing_deferrals"), (if rateAmt <= headroom then "employer_25pct_of_net_earnings" else if erRaw < 0 then "no_415c_headroom_after_deferral" else "section415c_less_employee_deferral"), (if total < rawTotal then "section415c_plus_catchup" else "not_capped"))));
    assert (var netE := netIncome - (((netIncome * 9235 / 10000) * 1530 / 10000) * 5000 / 10000); var cap := (if taxYear == 2026 then 7200000 else 7500000); var sepRate := netE * 2500 / 12500; var sepC := (if sepRate < cap then sepRate else cap); result.payload.sep == SomeSep(SepInfo(sepC, sepC * marginalRate / 10000, (if sepRate <= cap then "sep_25pct_of_net_earnings" else if taxYear == 2026 then "sep_annual_cap_72000" else "sep_annual_cap_75000"))));
    assert (var sb := (if taxYear == 2026 then 1700000 else 1750000); var sca := (if age >= 60 && age <= 63 then 525000 else if age >= 50 then 400000 else 0); var sEmp := (if sb + sca < netIncome then sb + sca else netIncome); var sEr := netIncome * 200 / 10000; result.payload.simple == SomeSimple(SimpleInfo(sEmp, sEr, sEmp + sEr, sEmp * marginalRate / 10000, (if sb + sca <= netIncome then "simple_base_plus_catchup" else "net_income"))));
    assert (var netE := netIncome - (((netIncome * 9235 / 10000) * 1530 / 10000) * 5000 / 10000); var sc := (if age >= 60 && age <= 63 then (if taxYear == 2026 then 1125000 else 1175000) else if age >= 50 then (if taxYear == 2026 then 800000 else 850000) else 0); var dl := (if taxYear == 2026 then 2450000 else 2550000); var room := (if dl + sc - deferrals > 0 then dl + sc - deferrals else 0); var emp := (if netE < room then netE else room); var baseRoom := (if dl - deferrals > 0 then dl - deferrals else 0); var inAA := (if emp < baseRoom then emp else baseRoom); var rateAmt := netE * 2500 / 10000; var c415 := (if taxYear == 2026 then 7200000 else 7500000); var headroom := c415 - inAA; var erRaw := (if rateAmt < headroom then rateAmt else headroom); var er := (if erRaw > 0 then erRaw else 0); var rawTotal := emp + er; var total := (if rawTotal < c415 + sc then rawTotal else c415 + sc); var cap := (if taxYear == 2026 then 7200000 else 7500000); var sepRate := netE * 2500 / 12500; var sepC := (if sepRate < cap then sepRate else cap); var sb := (if taxYear == 2026 then 1700000 else 1750000); var sca := (if age >= 60 && age <= 63 then 525000 else if age >= 50 then 400000 else 0); var sEmp := (if sb + sca < netIncome then sb + sca else netIncome); var sTot := sEmp + netIncome * 200 / 10000; result.payload.ranking == [RankEntry("solo_401k", total), RankEntry("sep_ira", sepC), RankEntry("simple_ira", sTot)]);
    assert (var netE := netIncome - (((netIncome * 9235 / 10000) * 1530 / 10000) * 5000 / 10000); var sc := (if age >= 60 && age <= 63 then (if taxYear == 2026 then 1125000 else 1175000) else if age >= 50 then (if taxYear == 2026 then 800000 else 850000) else 0); var dl := (if taxYear == 2026 then 2450000 else 2550000); var room := (if dl + sc - deferrals > 0 then dl + sc - deferrals else 0); var emp := (if netE < room then netE else room); var baseRoom := (if dl - deferrals > 0 then dl - deferrals else 0); var inAA := (if emp < baseRoom then emp else baseRoom); var rateAmt := netE * 2500 / 10000; var c415 := (if taxYear == 2026 then 7200000 else 7500000); var headroom := c415 - inAA; var erRaw := (if rateAmt < headroom then rateAmt else headroom); var er := (if erRaw > 0 then erRaw else 0); var rawTotal := emp + er; var total := (if rawTotal < c415 + sc then rawTotal else c415 + sc); var cap := (if taxYear == 2026 then 7200000 else 7500000); var sepRate := netE * 2500 / 12500; var sepC := (if sepRate < cap then sepRate else cap); var sb := (if taxYear == 2026 then 1700000 else 1750000); var sca := (if age >= 60 && age <= 63 then 525000 else if age >= 50 then 400000 else 0); var sEmp := (if sb + sca < netIncome then sb + sca else netIncome); var sTot := sEmp + netIncome * 200 / 10000; result.payload.winner == SomeStr(if total >= sepC && total >= sTot then "solo_401k" else if sepC >= sTot then "sep_ira" else "simple_ira"));
    assert (var netE := netIncome - (((netIncome * 9235 / 10000) * 1530 / 10000) * 5000 / 10000); var sc := (if age >= 60 && age <= 63 then (if taxYear == 2026 then 1125000 else 1175000) else if age >= 50 then (if taxYear == 2026 then 800000 else 850000) else 0); var dl := (if taxYear == 2026 then 2450000 else 2550000); var room := (if dl + sc - deferrals > 0 then dl + sc - deferrals else 0); var emp := (if netE < room then netE else room); var baseRoom := (if dl - deferrals > 0 then dl - deferrals else 0); var inAA := (if emp < baseRoom then emp else baseRoom); var rateAmt := netE * 2500 / 10000; var c415 := (if taxYear == 2026 then 7200000 else 7500000); var headroom := c415 - inAA; var erRaw := (if rateAmt < headroom then rateAmt else headroom); var er := (if erRaw > 0 then erRaw else 0); var rawTotal := emp + er; var total := (if rawTotal < c415 + sc then rawTotal else c415 + sc); var cap := (if taxYear == 2026 then 7200000 else 7500000); var sepRate := netE * 2500 / 12500; var sepC := (if sepRate < cap then sepRate else cap); var sb := (if taxYear == 2026 then 1700000 else 1750000); var sca := (if age >= 60 && age <= 63 then 525000 else if age >= 50 then 400000 else 0); var sEmp := (if sb + sca < netIncome then sb + sca else netIncome); var sTot := sEmp + netIncome * 200 / 10000; var m := (if total >= sepC && total >= sTot then total else if sepC >= sTot then sepC else sTot); result.payload.winnerTied == SomeBool((total == m && sepC == m) || (total == m && sTot == m) || (sepC == m && sTot == m)));
    assert result.payload.winnerTieOrder == ["solo_401k", "sep_ira", "simple_ira"];
    assert result.payload.domainErrors == [];
    assert result.payload.scopeNote == ScopeNoteText;
    assert result.complianceFlags == (if age >= 60 && age <= 63 then [SuperBandFlag] else []) + (if plan then [ExistingPlanFlag] else []);
  } else {
    assert result.payload.ranking == [] && result.payload.winner == NoStr && result.payload.winnerTied == NoBool && result.payload.taxYear == NoInt && result.payload.netIncome == NoInt && result.payload.seTaxBase == NoInt && result.payload.seTax == NoInt && result.payload.halfSeDeduction == NoInt && result.payload.netEarnings == NoInt && result.payload.age == NoInt && result.payload.marginalRate == NoInt && result.payload.catchupEligible == NoBool && result.payload.superCatchupBand == NoBool && result.payload.existingPlan == NoBool && result.payload.existingDeferrals == NoInt && result.payload.solo == NoSolo && result.payload.sep == NoSep && result.payload.simple == NoSimple && result.payload.winnerTieOrder == [] && result.payload.scopeNote == ScopeNoteText && result.complianceFlags == [RefusedFlag];
  }
  assert !isObject ==> (result.payload.refusalReason == SomeStr("REFUSED_BAD_INPUT") && result.payload.domainErrors == [DomainError("REFUSED_BAD_INPUT", BadInputText)]);
  assert isObject && !(taxYearIsInt && 1000 <= taxYear && taxYear <= 9999) ==> (result.payload.refusalReason == SomeStr("REFUSED_BAD_TAX_YEAR") && result.payload.domainErrors == [DomainError("REFUSED_BAD_TAX_YEAR", BadTaxYearText)]);
  assert isObject && taxYearIsInt && 1000 <= taxYear && taxYear <= 9999 && taxYear != 2026 && taxYear != 2027 ==> (result.payload.refusalReason == SomeStr("NO_LIMITS_FOR_TAX_YEAR") && result.payload.domainErrors == [DomainError("NO_LIMITS_FOR_TAX_YEAR", NoLimitsPrefixText + FourDigitText(taxYear) + NoLimitsSuffixText)]);
  assert isObject && taxYearIsInt && (taxYear == 2026 || taxYear == 2027) && !(netIncomeIsInt && 1 <= netIncome && netIncome <= 20000000000) ==> (result.payload.refusalReason == SomeStr("REFUSED_BAD_NET_INCOME") && result.payload.domainErrors == [DomainError("REFUSED_BAD_NET_INCOME", BadNetIncomeText)]);
  assert isObject && taxYearIsInt && (taxYear == 2026 || taxYear == 2027) && netIncomeIsInt && 1 <= netIncome && netIncome <= 20000000000 && !(ageIsInt && 18 <= age && age <= 120) ==> (result.payload.refusalReason == SomeStr("REFUSED_BAD_AGE") && result.payload.domainErrors == [DomainError("REFUSED_BAD_AGE", BadAgeText)]);
  assert isObject && taxYearIsInt && (taxYear == 2026 || taxYear == 2027) && netIncomeIsInt && 1 <= netIncome && netIncome <= 20000000000 && ageIsInt && 18 <= age && age <= 120 && !(marginalRateIsInt && 0 <= marginalRate && marginalRate <= 10000) ==> (result.payload.refusalReason == SomeStr("REFUSED_BAD_MARGINAL_RATE") && result.payload.domainErrors == [DomainError("REFUSED_BAD_MARGINAL_RATE", BadMarginalRateText)]);
  assert isObject && taxYearIsInt && (taxYear == 2026 || taxYear == 2027) && netIncomeIsInt && 1 <= netIncome && netIncome <= 20000000000 && ageIsInt && 18 <= age && age <= 120 && marginalRateIsInt && 0 <= marginalRate && marginalRate <= 10000 && !planIsBool ==> (result.payload.refusalReason == SomeStr("REFUSED_BAD_EXISTING_PLAN") && result.payload.domainErrors == [DomainError("REFUSED_BAD_EXISTING_PLAN", BadExistingPlanText)]);
  assert isObject && taxYearIsInt && (taxYear == 2026 || taxYear == 2027) && netIncomeIsInt && 1 <= netIncome && netIncome <= 20000000000 && ageIsInt && 18 <= age && age <= 120 && marginalRateIsInt && 0 <= marginalRate && marginalRate <= 10000 && planIsBool && !(deferralsIsInt && 0 <= deferrals && deferrals <= 72000000) ==> (result.payload.refusalReason == SomeStr("REFUSED_BAD_EXISTING_DEFERRALS") && result.payload.domainErrors == [DomainError("REFUSED_BAD_EXISTING_DEFERRALS", BadExistingDeferralsText)]);
  assert isObject && taxYearIsInt && (taxYear == 2026 || taxYear == 2027) && netIncomeIsInt && 1 <= netIncome && netIncome <= 20000000000 && ageIsInt && 18 <= age && age <= 120 && marginalRateIsInt && 0 <= marginalRate && marginalRate <= 10000 && planIsBool && deferralsIsInt && 0 <= deferrals && deferrals <= 72000000 ==> result.payload.refusalReason == NoStr;
}

// ---- non-vacuous witness lemmas ----

// Self-employment tax chain and age-banded catch-up amounts.
lemma WitnessTaxChainAndCatchup()
  ensures ApplyBp(12000000, 9235) == 11082000
  ensures ApplyBp(11082000, 1530) == 1695546
  ensures ApplyBp(1695546, 5000) == 847773
  ensures ApplyBp(24000000, 9235) == 22164000
  ensures ApplyBp(22164000, 1530) == 3391092
  ensures ApplyBp(3391092, 5000) == 1695546
  ensures ApplyBp(6000000, 9235) == 5541000
  ensures ApplyBp(5541000, 1530) == 847773
  ensures ApplyBp(847773, 5000) == 423886
  ensures ApplyBp(11152227, 2500) == 2788056
  ensures ApplyBp(5576114, 2500) == 1394028
  ensures ApplyBp(6000000, 200) == 120000
  ensures ApplyBp(12000000, 200) == 240000
  ensures SoloDeferralLimit(2026) == 2450000
  ensures SoloDeferralLimit(2027) == 2550000
  ensures Section415cLimit(2026) == 7200000
  ensures Section415cLimit(2027) == 7500000
  ensures SepCapLimit(2026) == 7200000
  ensures SepCapLimit(2027) == 7500000
  ensures SepCapLabel(2026) == "sep_annual_cap_72000"
  ensures SepCapLabel(2027) == "sep_annual_cap_75000"
  ensures SimpleBaseLimit(2026) == 1700000
  ensures SimpleBaseLimit(2027) == 1750000
  ensures SoloCatchupLimit(2026, 49) == 0
  ensures SoloCatchupLimit(2026, 50) == 800000
  ensures SoloCatchupLimit(2026, 59) == 800000
  ensures SoloCatchupLimit(2026, 60) == 1125000
  ensures SoloCatchupLimit(2026, 63) == 1125000
  ensures SoloCatchupLimit(2026, 64) == 800000
  ensures SoloCatchupLimit(2027, 45) == 0
  ensures SoloCatchupLimit(2027, 55) == 850000
  ensures SoloCatchupLimit(2027, 62) == 1175000
  ensures SimpleCatchupLimit(49) == 0
  ensures SimpleCatchupLimit(50) == 400000
  ensures SimpleCatchupLimit(59) == 400000
  ensures SimpleCatchupLimit(60) == 525000
  ensures SimpleCatchupLimit(63) == 525000
  ensures SimpleCatchupLimit(64) == 400000
{
  reveal ApplyBp(), SoloDeferralLimit(), SoloCatchupLimit(), Section415cLimit(), SepCapLimit(), SepCapLabel(), SimpleBaseLimit(), SimpleCatchupLimit();
}

// SEP reduced rate, tax savings and clamps.
lemma WitnessSepRateClampsAndSavings()
  ensures SepRateAmount(11152227) == 2230445
  ensures SepRateAmount(5576114) == 1115222
  ensures SepRateAmount(10000000) == 2000000
  ensures ApplyBp(5238056, 2400) == 1257133
  ensures ApplyBp(2230445, 2400) == 535306
  ensures ApplyBp(1700000, 2400) == 408000
  ensures ApplyBp(1940000, 0) == 0
  ensures ApplyBp(1940000, 1) == 194
  ensures MinOf(5576114, 3575000) == 3575000
  ensures MinOf(11152227, 2450000) == 2450000
  ensures MaxZero(2450000 + 0 - 1000000) == 1450000
  ensures MaxZero(1000000 + 0 - 3250000) == 0
  ensures MaxZero(-5) == 0
  ensures MinOf(3, 7) == 3
  ensures MinOf(9, 7) == 7
{
  reveal SepRateAmount(), ApplyBp(), MinOf(), MaxZero();
}

// Winner order and tie rule: earliest plan in declared order wins.
lemma WitnessWinnerAndTies()
  ensures WinnerName(500, 400, 300) == "solo_401k"
  ensures WinnerName(400, 500, 300) == "sep_ira"
  ensures WinnerName(300, 200, 500) == "simple_ira"
  ensures WinnerName(500, 500, 300) == "solo_401k"
  ensures WinnerName(400, 500, 500) == "sep_ira"
  ensures WinnerName(500, 400, 500) == "solo_401k"
  ensures WinnerName(500, 500, 500) == "solo_401k"
  ensures WinnerTied(500, 400, 300) == false
  ensures WinnerTied(500, 500, 300) == true
  ensures WinnerTied(500, 400, 500) == true
  ensures WinnerTied(400, 500, 500) == true
  ensures WinnerTied(500, 500, 500) == true
  ensures BindingDeferralName(100, 200) == "net_earnings"
  ensures BindingDeferralName(200, 200) == "deferral_limit_less_existing_deferrals"
  ensures BindingEmployerName(100, 200, 100) == "employer_25pct_of_net_earnings"
  ensures BindingEmployerName(200, 100, 100) == "section415c_less_employee_deferral"
  ensures BindingEmployerName(200, 100, -1) == "no_415c_headroom_after_deferral"
  ensures BindingTotalName(100, 200) == "section415c_plus_catchup"
  ensures BindingTotalName(200, 200) == "not_capped"
  ensures BindingSepName(100, 200, 2026) == "sep_25pct_of_net_earnings"
  ensures BindingSepName(200, 100, 2026) == "sep_annual_cap_72000"
  ensures BindingSepName(200, 100, 2027) == "sep_annual_cap_75000"
  ensures BindingSimpleName(100, 200) == "simple_base_plus_catchup"
  ensures BindingSimpleName(200, 100) == "net_income"
{
  reveal WinnerName(), WinnerTied(), BindingDeferralName(), BindingEmployerName(), BindingTotalName(), BindingSepName(), BindingSimpleName();
}

// Refusal texts, four-digit year text and the scope note.
lemma WitnessTextsAndDigits()
  ensures BadInputText == "policy_parameters must be an object carrying tax_year, net_income_usd_cents, age, marginal_rate_bp, existing_employer_plan and existing_deferrals_cents"
  ensures BadTaxYearText == "tax_year must be a four-digit integer; the node reads no clock, so the tax year is an input, never \"this year\""
  ensures BadNetIncomeText == "net_income_usd_cents must be an integer from 1 to 20000000000 ($0 is refused: a contributor with no net profit has no contribution ceiling to maximise, and the Apex source page silently substituted its 120000-dollar default on a zero input \U{2014} see DIFFERS.md row D2)"
  ensures BadAgeText == "age must be an integer from 18 to 120 (age is age AT END OF TAX YEAR, the test 414(v) and 414(v)(2)(E) use)"
  ensures BadMarginalRateText == "marginal_rate_bp must be an integer from 0 to 10000 (basis points of one; 2400 = 24%)"
  ensures BadExistingPlanText == "existing_employer_plan must be a boolean; it is echoed and flagged, never used in the arithmetic (see SCOPE_NOTE and DIFFERS.md row D4)"
  ensures BadExistingDeferralsText == "existing_deferrals_cents must be an integer from 0 to 72000000 (elective deferrals already made to an outside employer plan in the tax year)"
  ensures NoLimitsPrefixText == "no IRS limit table is pinned for tax year "
  ensures NoLimitsSuffixText == "; this node ships 2026, 2027 only. Extend LIMITS_BY_TAX_YEAR with a cited table rather than reusing another year's limits"
  ensures ScopeNoteText == "Estimates maximum CONTRIBUTION ceilings, not after-tax wealth. The marginal rate is a caller input, so tax_savings are a rate-times-contribution identity, not a projection. Not modelled: the Social Security wage base (Pub 505 2026 Worksheet 2-3 caps the 12.4% portion at $184,500, so the true SE rate falls below 15.3% above that base); the employer 25% ceiling measured on compensation net of the employee deferral; SIMPLE $18,100 small-employer limits and the 402(g) aggregation across an outside employer plan; the $400 net-earnings SE-tax floor; Roth catch-up wage thresholds; and plan administration, actuarial or audit cost. Amounts are integer cents with floor division; the Apex source page used IEEE-754 doubles and rounded for display, so sub-cent intermediates differ by construction."
  ensures FourDigitText(2028) == "2028"
  ensures FourDigitText(1999) == "1999"
  ensures FourDigitText(1000) == "1000"
  ensures DigitChar(0) == '0'
  ensures DigitChar(9) == '9'
{
}

// Concrete fixture witnesses through the public contract.
method WitnessFixtureVectors()
{
  // 2026 limits, 12,000,000 cents profit, age 45, 2400 bp, no outside plan.
  var r := TwinCompute(true, true, 2026, true, 12000000, true, 45, true, 2400, true, false, true, 0);
  assert r.payload.refusalReason == NoStr;
  assert r.payload.seTaxBase == SomeInt(11082000);
  assert r.payload.seTax == SomeInt(1695546);
  assert r.payload.halfSeDeduction == SomeInt(847773);
  assert r.payload.netEarnings == SomeInt(11152227);
  assert r.payload.catchupEligible == SomeBool(false);
  assert r.payload.superCatchupBand == SomeBool(false);
  assert r.payload.solo == SomeSolo(SoloInfo(2450000, 0, 2788056, 5238056, 1257133, "deferral_limit_less_existing_deferrals", "employer_25pct_of_net_earnings", "not_capped"));
  assert r.payload.sep == SomeSep(SepInfo(2230445, 535306, "sep_25pct_of_net_earnings"));
  assert r.payload.simple == SomeSimple(SimpleInfo(1700000, 240000, 1940000, 408000, "simple_base_plus_catchup"));
  assert r.payload.ranking == [RankEntry("solo_401k", 5238056), RankEntry("sep_ira", 2230445), RankEntry("simple_ira", 1940000)];
  assert r.payload.winner == SomeStr("solo_401k");
  assert r.payload.winnerTied == SomeBool(false);
  assert r.payload.winnerTieOrder == ["solo_401k", "sep_ira", "simple_ira"];
  assert r.payload.domainErrors == [];
  assert r.complianceFlags == [];

  // Age 62 super catch-up band at 6,000,000 cents profit, 2200 bp.
  var s := TwinCompute(true, true, 2026, true, 6000000, true, 62, true, 2200, true, false, true, 0);
  assert s.payload.refusalReason == NoStr;
  assert s.payload.superCatchupBand == SomeBool(true);
  assert s.payload.solo == SomeSolo(SoloInfo(3575000, 1125000, 1394028, 4969028, 1093186, "deferral_limit_less_existing_deferrals", "employer_25pct_of_net_earnings", "not_capped"));
  assert s.payload.sep == SomeSep(SepInfo(1115222, 245348, "sep_25pct_of_net_earnings"));
  assert s.payload.simple == SomeSimple(SimpleInfo(2225000, 120000, 2345000, 489500, "simple_base_plus_catchup"));
  assert s.payload.winner == SomeStr("solo_401k");
  assert s.complianceFlags == [SuperBandFlag];

  // Zero net income is refused with the net income message.
  var z := TwinCompute(true, true, 2026, true, 0, true, 45, true, 2400, true, false, true, 0);
  assert z.payload.refusalReason == SomeStr("REFUSED_BAD_NET_INCOME");
  assert z.payload.domainErrors == [DomainError("REFUSED_BAD_NET_INCOME", BadNetIncomeText)];
  assert z.payload.ranking == [];
  assert z.complianceFlags == [RefusedFlag];

  // 2028 has no published limit table.
  var u := TwinCompute(true, true, 2028, true, 15000000, true, 45, true, 2400, true, false, true, 0);
  assert u.payload.refusalReason == SomeStr("NO_LIMITS_FOR_TAX_YEAR");
  assert u.payload.domainErrors == [DomainError("NO_LIMITS_FOR_TAX_YEAR", NoLimitsPrefixText + "2028" + NoLimitsSuffixText)];
  assert u.complianceFlags == [RefusedFlag];

  // A non-object parameter bag is refused before any field check.
  var b := TwinCompute(false, false, 0, false, 0, false, 0, false, 0, false, false, false, 0);
  assert b.payload.refusalReason == SomeStr("REFUSED_BAD_INPUT");
  assert b.payload.domainErrors == [DomainError("REFUSED_BAD_INPUT", BadInputText)];
  assert b.complianceFlags == [RefusedFlag];
}
