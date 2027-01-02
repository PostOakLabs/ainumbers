// Total cost of homeownership model over exact rationals.
// Models sanitization, hold-years refusal, amortization with mortgage insurance
// cancellation threshold, annual compounding for taxes, carrying costs,
// opportunity cost, home value, tax deduction offset, exit proceeds, equity,
// gross/net/monthly costs, break-even rent, and basis-point cost shares.

datatype NumInput =
  | NFinite(v: real)
  | NPosInf
  | NNegInf
  | NNaN
  | NMissing
  | NNull
  | NWrongType

datatype OptBool =
  | NoBool
  | SomeBool(b: bool)

datatype OptStr =
  | NoStr
  | SomeStr(s: seq<char>)

datatype SaltCap =
  | SCFinite(v: real)
  | SCPosInf
  | SCNegInf

datatype NumOut =
  | NOutNull
  | NVal(v: real)
  | NOutPosInf
  | NOutNegInf
  | NOutNaN

datatype IntOut =
  | IVal(v: int)
  | IOutNaN

datatype ShareBps = ShareBps(
  closingCosts: IntOut,
  totalInterest: IntOut,
  totalMI: IntOut,
  totalPropertyTax: IntOut,
  totalInsurance: IntOut,
  totalMaintenance: IntOut,
  totalHOA: IntOut,
  totalUtilities: IntOut,
  sellingCosts: IntOut,
  oppCost: IntOut,
  deductibleBenefit: IntOut
)

datatype OptShareBps =
  | NoShareBps
  | SomeShareBps(sb: ShareBps)

datatype Inputs = Inputs(
  price: real,
  downPct: real,
  annualRate: real,
  termYears: real,
  closingPct: real,
  miRatePct: real,
  propertyTaxRate: real,
  insuranceAnnual: real,
  hoaMonthly: real,
  maintenancePct: real,
  extraUtilities: real,
  appreciationPct: real,
  taxGrowthPct: real,
  inflationPct: real,
  holdYears: int,
  sellingPct: real,
  oppRatePct: real,
  marginalRatePct: real,
  cMiDropLTVPct: real,
  cSaltCap: SaltCap
)

datatype Out = Out(
  inputs: Inputs,
  downPayment: NumOut,
  loanAmount: NumOut,
  closingCosts: NumOut,
  cashAtClose: NumOut,
  monthlyPayment: NumOut,
  totalInterest: NumOut,
  totalPrincipal: NumOut,
  totalMI: NumOut,
  totalPropertyTax: NumOut,
  totalInsurance: NumOut,
  totalMaintenance: NumOut,
  totalHOA: NumOut,
  totalUtilities: NumOut,
  deductibleBenefit: NumOut,
  oppCost: NumOut,
  homeValueAtExit: NumOut,
  sellingCosts: NumOut,
  loanBalanceAtExit: NumOut,
  netSaleProceeds: NumOut,
  equityFromPrincipal: NumOut,
  equityFromAppreciation: NumOut,
  grossCost: NumOut,
  netCost: NumOut,
  costPerMonth: NumOut,
  netCostPerMonth: NumOut,
  breakEvenMonthlyRent: NumOut,
  shareBps: OptShareBps,
  negativeAppreciation: OptBool,
  refusal: OptStr,
  message: OptStr,
  domain_errors: seq<seq<char>>
)

datatype AmortState = AmortState(
  balance: real,
  totalInterestRaw: real,
  totalPrincipalRaw: real,
  totalMIRaw: real
)

datatype OppState = OppState(
  oppCostRaw: real,
  runningCash: real
)

const PRICE_MAX: real := 50000000.0
const TERM_MAX_YEARS: real := 40.0
const TERM_MAX_MONTHS: real := 480.0
const SELLING_PCT_MAX: real := 20.0
const MI_DROP_LTV_PCT_DEFAULT: real := 80.0
const SALT_CAP_FALLBACK: real := 10000.0
const REFUSAL_CODE: seq<char> := "REFUSED_BAD_HOLD_YEARS"
const REFUSAL_MSG: seq<char> := "Years you plan to stay must be at least 1."

function NumOr(x: NumInput, fb: real): real
{
  match x {
    case NFinite(v) => v
    case _ => fb
  }
}

function MaxReal(a: real, b: real): real
{
  if a >= b then a else b
}

function MinReal(a: real, b: real): real
{
  if a <= b then a else b
}

function ClampReal(v: real, lo: real, hi: real): real
{
  MinReal(MaxReal(v, lo), hi)
}

function {:opaque} RoundInt(v: real): int
{
  (v + 0.5).Floor
}

function {:opaque} Round2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

function {:opaque} TruncReal(v: real): int
{
  if v >= 0.0 then v.Floor else -((-v).Floor)
}

function {:opaque} CeilNat(v: real): nat
{
  if v <= 0.0 then 0 else -((-v).Floor)
}

function {:opaque} PowReal(b: real, k: nat): real
  decreases k
{
  if k == 0 then 1.0 else PowReal(b, k - 1) * b
} by method {
  reveal PowReal;
  var f: real := 1.0;
  var j: int := 0;
  while j < k
    invariant 0 <= j <= k
    invariant f == PowReal(b, j)
  {
    f := f * b;
    j := j + 1;
  }
  return f;
}

function PctOf(x: real, pct: real): real
{
  x * pct / 100.0
}

function TaxBase(price: real, ratePct: real): real
{
  price * ratePct / 100.0
}

function MaintBase(price: real, maintPct: real): real
{
  price * maintPct / 100.0
}

function TaxSum(price: real, ratePct: real, growthPct: real, years: nat): real
{
  SumGrown(TaxBase(price, ratePct), growthPct, years)
}

function MaintSum(price: real, maintPct: real, inflPct: real, years: nat): real
{
  SumGrown(MaintBase(price, maintPct), inflPct, years)
}

function HomeRaw(price: real, appPct: real, years: nat): real
{
  price * PowReal(1.0 + appPct / 100.0, years)
}

function MonthlyRaw(loanAmount: real, annualRate: real, termYears: real): real
{
  var i := annualRate / 100.0 / 12.0;
  var n := MinReal(termYears * 12.0, TERM_MAX_MONTHS);
  var k := CeilNat(n);
  if PowReal(1.0 + i, k) - 1.0 == 0.0 then 0.0
  else loanAmount * i * PowReal(1.0 + i, k) / (PowReal(1.0 + i, k) - 1.0)
}

function DedFinite(totalInterest: real, totalPropertyTax: real, holdYears: int, marginalRatePct: real, cap: real): real
{
  (totalInterest + MinReal(totalPropertyTax, cap * (holdYears as real))) * marginalRatePct / 100.0
}

function DedInf(totalInterest: real, totalPropertyTax: real, marginalRatePct: real): real
{
  (totalInterest + totalPropertyTax) * marginalRatePct / 100.0
}

function {:opaque} SumGrown(base: real, ratePct: real, years: nat): real
  decreases years
{
  if years == 0 then 0.0
  else SumGrown(base, ratePct, years - 1) + base * PowReal(1.0 + ratePct / 100.0, years - 1)
}

function {:opaque} OppAccum(cashAtClose: real, oppRatePct: real, years: nat): OppState
  decreases years
{
  if years == 0 then OppState(0.0, cashAtClose)
  else
    var prev := OppAccum(cashAtClose, oppRatePct, years - 1);
    var gain := prev.runningCash * oppRatePct / 100.0;
    OppState(prev.oppCostRaw + gain, prev.runningCash + gain)
}

function {:opaque} Amortize(
  loanAmount: real,
  price: real,
  i: real,
  monthlyPayment: real,
  miRatePct: real,
  miDropLTV: real,
  months: nat
): AmortState
  requires price > 0.0
  decreases months
{
  if months == 0 then AmortState(loanAmount, 0.0, 0.0, 0.0)
  else
    var prev := Amortize(loanAmount, price, i, monthlyPayment, miRatePct, miDropLTV, months - 1);
    var interestM := prev.balance * i;
    var rawPrin := monthlyPayment - interestM;
    var principalM := if rawPrin > prev.balance then prev.balance else rawPrin;
    var newBal := prev.balance - principalM;
    var ltv := newBal / price;
    var miM := if ltv > miDropLTV then loanAmount * miRatePct / 100.0 / 12.0 else 0.0;
    AmortState(
      newBal,
      prev.totalInterestRaw + interestM,
      prev.totalPrincipalRaw + principalM,
      prev.totalMIRaw + miM
    )
}

lemma LemmaCeilAtLeast12(x: real)
  requires x >= 12.0
  ensures CeilNat(x) >= 12
{
  reveal CeilNat;
  assert ((-x).Floor as real) <= -x <= -12.0;
}

lemma LemmaPowGtOne(b: real, k: nat)
  requires b > 1.0
  requires k >= 1
  ensures PowReal(b, k) > 1.0
  decreases k
{
  reveal PowReal;
  if k == 1 {
    assert PowReal(b, 1) == PowReal(b, 0) * b == b;
  } else {
    LemmaPowGtOne(b, k - 1);
    var prev := PowReal(b, k - 1);
    assert prev > 1.0;
    assert prev * b > 1.0 * b;
    assert PowReal(b, k) == prev * b;
  }
}

lemma LemmaLoanPosImpliesPricePos(price: real, downPct: real)
  requires price >= 0.0
  requires 0.0 <= downPct <= 100.0
  requires Round2(price - Round2(price * downPct / 100.0)) > 0.0
  ensures price > 0.0
{
  reveal Round2;
  if price == 0.0 {
    assert 0.0 * downPct / 100.0 == 0.0;
    assert (0.5).Floor == 0;
    assert Round2(0.0) == 0.0;
    assert false;
  }
}

function {:opaque} ComputeMonthlyPayment(loanAmount: real, annualRate: real, termYears: real): NumOut
  requires annualRate >= 0.0
  requires termYears >= 1.0
{
  var i := annualRate / 100.0 / 12.0;
  var n := MinReal(termYears * 12.0, TERM_MAX_MONTHS);
  var nSteps := CeilNat(n);
  if loanAmount <= 0.0 then NVal(0.0)
  else if i == 0.0 then NVal(Round2(loanAmount / n))
  else if nSteps >= 1 && PowReal(1.0 + i, nSteps) != 1.0 then
    NVal(Round2(MonthlyRaw(loanAmount, annualRate, termYears)))
  else NVal(0.0)
}

lemma LemmaMonthlyIsVal(loanAmount: real, annualRate: real, termYears: real)
  requires annualRate >= 0.0
  requires termYears >= 1.0
  ensures ComputeMonthlyPayment(loanAmount, annualRate, termYears).NVal?
{
  reveal ComputeMonthlyPayment;
}

lemma LemmaMonthlyResult(mp: NumOut, h: int, l: real, r: real, t: real)
  requires h > 0 && r >= 0.0 && t >= 1.0
  requires mp == ComputeMonthlyPayment(l, r, t)
  ensures mp == (
    if h <= 0 then NOutNull
    else
      var i := r / 100.0 / 12.0;
      var n := MinReal(t * 12.0, TERM_MAX_MONTHS);
      var nSteps := CeilNat(n);
      if l <= 0.0 then NVal(0.0)
      else if i == 0.0 then NVal(Round2(l / n))
      else if nSteps >= 1 && PowReal(1.0 + i, nSteps) != 1.0 then
        NVal(Round2(MonthlyRaw(l, r, t)))
      else NVal(0.0)
  )
{
  reveal ComputeMonthlyPayment;
}

function {:opaque} ComputeDeductibleBenefit(
  totalInterest: real,
  totalPropertyTax: real,
  holdYears: int,
  marginalRatePct: real,
  cSaltCap: SaltCap
): NumOut
{
  if cSaltCap.SCFinite? then
    NVal(Round2(DedFinite(totalInterest, totalPropertyTax, holdYears, marginalRatePct, cSaltCap.v)))
  else if cSaltCap.SCPosInf? then
    NVal(Round2(DedInf(totalInterest, totalPropertyTax, marginalRatePct)))
  else
    if marginalRatePct == 0.0 then NOutNaN else NOutNegInf
}

lemma LemmaDeductibleResult(
  db: NumOut,
  ti: real, pt: real, h: int, m: real, s: SaltCap
)
  requires h > 0
  requires db == ComputeDeductibleBenefit(ti, pt, h, m, s)
  ensures db == (
    if h <= 0 then NOutNull
    else if s.SCFinite? then
      NVal(Round2(DedFinite(ti, pt, h, m, s.v)))
    else if s.SCPosInf? then
      NVal(Round2(DedInf(ti, pt, m)))
    else
      if m == 0.0 then NOutNaN else NOutNegInf
  )
{
  reveal ComputeDeductibleBenefit;
}

lemma LemmaHomeValueEq(p1: real, a1: real, h1: nat, p2: real, a2: real, h2: nat)
  requires p1 == p2 && a1 == a2 && h1 == h2
  ensures Round2(p1 * PowReal(1.0 + a1 / 100.0, h1)) == Round2(p2 * PowReal(1.0 + a2 / 100.0, h2))
{
}

method CalcPowLoop(b: real, k: nat) returns (f: real)
  ensures f == PowReal(b, k)
{
  reveal PowReal;
  f := 1.0;
  var j: int := 0;
  while j < k
    invariant 0 <= j <= k
    invariant f == PowReal(b, j)
  {
    f := f * b;
    j := j + 1;
  }
}

method CalcSumGrownLoop(base: real, ratePct: real, years: nat) returns (total: real)
  ensures total == SumGrown(base, ratePct, years)
{
  reveal SumGrown;
  total := 0.0;
  var y: int := 1;
  while y <= years
    invariant 1 <= y <= years + 1
    invariant total == SumGrown(base, ratePct, y - 1)
  {
    var gf := CalcPowLoop(1.0 + ratePct / 100.0, y - 1);
    total := total + base * gf;
    y := y + 1;
  }
}

method CalcInflationTotalsLoop(
  insuranceAnnual: real,
  maintenanceYear1: real,
  hoaYear1: real,
  utilitiesYear1: real,
  inflationPct: real,
  years: nat
) returns (sumIns: real, sumMaint: real, sumHOA: real, sumUtil: real)
  ensures sumIns == SumGrown(insuranceAnnual, inflationPct, years)
  ensures sumMaint == SumGrown(maintenanceYear1, inflationPct, years)
  ensures sumHOA == SumGrown(hoaYear1, inflationPct, years)
  ensures sumUtil == SumGrown(utilitiesYear1, inflationPct, years)
{
  reveal SumGrown;
  sumIns := 0.0;
  sumMaint := 0.0;
  sumHOA := 0.0;
  sumUtil := 0.0;
  var y: int := 1;
  while y <= years
    invariant 1 <= y <= years + 1
    invariant sumIns == SumGrown(insuranceAnnual, inflationPct, y - 1)
    invariant sumMaint == SumGrown(maintenanceYear1, inflationPct, y - 1)
    invariant sumHOA == SumGrown(hoaYear1, inflationPct, y - 1)
    invariant sumUtil == SumGrown(utilitiesYear1, inflationPct, y - 1)
  {
    var gf := CalcPowLoop(1.0 + inflationPct / 100.0, y - 1);
    sumIns := sumIns + insuranceAnnual * gf;
    sumMaint := sumMaint + maintenanceYear1 * gf;
    sumHOA := sumHOA + hoaYear1 * gf;
    sumUtil := sumUtil + utilitiesYear1 * gf;
    y := y + 1;
  }
}

lemma LemmaAmortizeZero(
  loanAmount: real,
  price: real,
  i: real,
  monthlyPayment: real,
  miRatePct: real,
  miDropLTV: real
)
  requires price > 0.0
  ensures AmortState(loanAmount, 0.0, 0.0, 0.0)
    == Amortize(loanAmount, price, i, monthlyPayment, miRatePct, miDropLTV, 0)
{
  reveal Amortize;
}

lemma LemmaAmortizeStep(
  loanAmount: real,
  price: real,
  i: real,
  monthlyPayment: real,
  miRatePct: real,
  miDropLTV: real,
  m: nat,
  bal: real,
  sumInt: real,
  sumPrin: real,
  sumMI: real,
  interestM: real,
  principalM: real,
  newBal: real,
  ltv: real,
  miM: real
)
  requires price > 0.0
  requires AmortState(bal, sumInt, sumPrin, sumMI)
    == Amortize(loanAmount, price, i, monthlyPayment, miRatePct, miDropLTV, m)
  requires interestM == bal * i
  requires principalM == (if monthlyPayment - interestM > bal then bal else monthlyPayment - interestM)
  requires newBal == bal - principalM
  requires ltv == newBal / price
  requires miM == (if ltv > miDropLTV then loanAmount * miRatePct / 100.0 / 12.0 else 0.0)
  ensures AmortState(newBal, sumInt + interestM, sumPrin + principalM, sumMI + miM)
    == Amortize(loanAmount, price, i, monthlyPayment, miRatePct, miDropLTV, m + 1)
{
  reveal Amortize;
}

method CalcAmortizeLoop(
  loanAmount: real,
  price: real,
  i: real,
  monthlyPayment: real,
  miRatePct: real,
  miDropLTV: real,
  months: nat
) returns (bal: real, sumInt: real, sumPrin: real, sumMI: real)
  requires price > 0.0
  ensures AmortState(bal, sumInt, sumPrin, sumMI) == Amortize(loanAmount, price, i, monthlyPayment, miRatePct, miDropLTV, months)
{
  LemmaAmortizeZero(loanAmount, price, i, monthlyPayment, miRatePct, miDropLTV);
  bal := loanAmount;
  sumInt := 0.0;
  sumPrin := 0.0;
  sumMI := 0.0;
  var m: int := 0;
  while m < months
    invariant 0 <= m <= months
    invariant AmortState(bal, sumInt, sumPrin, sumMI) == Amortize(loanAmount, price, i, monthlyPayment, miRatePct, miDropLTV, m)
  {
    var oldBal := bal;
    var oldInt := sumInt;
    var oldPrin := sumPrin;
    var oldMI := sumMI;
    var interestM := oldBal * i;
    var rawPrin := monthlyPayment - interestM;
    var principalM := if rawPrin > oldBal then oldBal else rawPrin;
    var newBal := oldBal - principalM;
    var ltv := newBal / price;
    var miM := if ltv > miDropLTV then loanAmount * miRatePct / 100.0 / 12.0 else 0.0;
    LemmaAmortizeStep(
      loanAmount, price, i, monthlyPayment, miRatePct, miDropLTV,
      m, oldBal, oldInt, oldPrin, oldMI,
      interestM, principalM, newBal, ltv, miM
    );
    bal := newBal;
    sumInt := oldInt + interestM;
    sumPrin := oldPrin + principalM;
    sumMI := oldMI + miM;
    m := m + 1;
  }
}

method CalcOppLoop(cashAtClose: real, oppRatePct: real, years: nat) returns (oppRaw: real, runningCash: real)
  ensures OppState(oppRaw, runningCash) == OppAccum(cashAtClose, oppRatePct, years)
{
  reveal OppAccum;
  oppRaw := 0.0;
  runningCash := cashAtClose;
  var y: int := 1;
  while y <= years
    invariant 1 <= y <= years + 1
    invariant OppState(oppRaw, runningCash) == OppAccum(cashAtClose, oppRatePct, y - 1)
  {
    var gain := runningCash * oppRatePct / 100.0;
    oppRaw := oppRaw + gain;
    runningCash := runningCash + gain;
    y := y + 1;
  }
}

method CalcHomeValueLoop(price: real, appreciationPct: real, years: nat) returns (homeValue: real)
  ensures homeValue == price * PowReal(1.0 + appreciationPct / 100.0, years)
{
  reveal PowReal;
  var g := 1.0 + appreciationPct / 100.0;
  homeValue := price;
  var y: int := 1;
  while y <= years
    invariant 1 <= y <= years + 1
    invariant homeValue == price * PowReal(g, y - 1)
  {
    assert (price * PowReal(g, y - 1)) * g == price * (PowReal(g, y - 1) * g);
    homeValue := homeValue * g;
    y := y + 1;
  }
}

method SanitizeInputs(
  price_in: NumInput,
  downPct_in: NumInput,
  annualRate_in: NumInput,
  termYears_in: NumInput,
  closingPct_in: NumInput,
  miRatePct_in: NumInput,
  propertyTaxRate_in: NumInput,
  insuranceAnnual_in: NumInput,
  hoaMonthly_in: NumInput,
  maintenancePct_in: NumInput,
  extraUtilities_in: NumInput,
  appreciationPct_in: NumInput,
  taxGrowthPct_in: NumInput,
  inflationPct_in: NumInput,
  holdYears_in: NumInput,
  sellingPct_in: NumInput,
  oppRatePct_in: NumInput,
  marginalRatePct_in: NumInput,
  cMiDropLTVPct_in: NumInput,
  cSaltCap_in: NumInput
) returns (inp: Inputs)
  ensures inp.price == ClampReal(NumOr(price_in, 0.0), 0.0, PRICE_MAX)
  ensures inp.downPct == ClampReal(NumOr(downPct_in, 20.0), 0.0, 100.0)
  ensures inp.annualRate == MaxReal(0.0, NumOr(annualRate_in, 0.0))
  ensures inp.termYears == MinReal(if NumOr(termYears_in, 30.0) < 1.0 then 30.0 else NumOr(termYears_in, 30.0), TERM_MAX_YEARS)
  ensures inp.closingPct == MaxReal(0.0, NumOr(closingPct_in, 0.0))
  ensures inp.miRatePct == MaxReal(0.0, NumOr(miRatePct_in, 0.0))
  ensures inp.propertyTaxRate == MaxReal(0.0, NumOr(propertyTaxRate_in, 0.0))
  ensures inp.insuranceAnnual == MaxReal(0.0, NumOr(insuranceAnnual_in, 0.0))
  ensures inp.hoaMonthly == MaxReal(0.0, NumOr(hoaMonthly_in, 0.0))
  ensures inp.maintenancePct == MaxReal(0.0, NumOr(maintenancePct_in, 0.0))
  ensures inp.extraUtilities == MaxReal(0.0, NumOr(extraUtilities_in, 0.0))
  ensures inp.appreciationPct == NumOr(appreciationPct_in, 0.0)
  ensures inp.taxGrowthPct == NumOr(taxGrowthPct_in, 0.0)
  ensures inp.inflationPct == NumOr(inflationPct_in, 0.0)
  ensures inp.holdYears == (match holdYears_in { case NFinite(v) => TruncReal(v) case _ => 0 })
  ensures inp.sellingPct == ClampReal(NumOr(sellingPct_in, 0.0), 0.0, SELLING_PCT_MAX)
  ensures inp.oppRatePct == NumOr(oppRatePct_in, 0.0)
  ensures inp.marginalRatePct == MaxReal(0.0, NumOr(marginalRatePct_in, 0.0))
  ensures inp.cMiDropLTVPct == NumOr(cMiDropLTVPct_in, MI_DROP_LTV_PCT_DEFAULT)
  ensures inp.cSaltCap == (match cSaltCap_in { case NFinite(v) => if v == 0.0 then SCFinite(SALT_CAP_FALLBACK) else SCFinite(v) case NPosInf => SCPosInf case NNegInf => SCNegInf case _ => SCFinite(SALT_CAP_FALLBACK) })
{
  var price := ClampReal(NumOr(price_in, 0.0), 0.0, PRICE_MAX);
  var downPct := ClampReal(NumOr(downPct_in, 20.0), 0.0, 100.0);
  var annualRate := MaxReal(0.0, NumOr(annualRate_in, 0.0));
  var termRaw := NumOr(termYears_in, 30.0);
  var termYears := MinReal(if termRaw < 1.0 then 30.0 else termRaw, TERM_MAX_YEARS);
  var closingPct := MaxReal(0.0, NumOr(closingPct_in, 0.0));
  var miRatePct := MaxReal(0.0, NumOr(miRatePct_in, 0.0));
  var propertyTaxRate := MaxReal(0.0, NumOr(propertyTaxRate_in, 0.0));
  var insuranceAnnual := MaxReal(0.0, NumOr(insuranceAnnual_in, 0.0));
  var hoaMonthly := MaxReal(0.0, NumOr(hoaMonthly_in, 0.0));
  var maintenancePct := MaxReal(0.0, NumOr(maintenancePct_in, 0.0));
  var extraUtilities := MaxReal(0.0, NumOr(extraUtilities_in, 0.0));
  var appreciationPct := NumOr(appreciationPct_in, 0.0);
  var taxGrowthPct := NumOr(taxGrowthPct_in, 0.0);
  var inflationPct := NumOr(inflationPct_in, 0.0);
  var holdYears := match holdYears_in {
    case NFinite(v) => TruncReal(v)
    case _ => 0
  };
  var sellingPct := ClampReal(NumOr(sellingPct_in, 0.0), 0.0, SELLING_PCT_MAX);
  var oppRatePct := NumOr(oppRatePct_in, 0.0);
  var marginalRatePct := MaxReal(0.0, NumOr(marginalRatePct_in, 0.0));
  var cMiDropLTVPct := NumOr(cMiDropLTVPct_in, MI_DROP_LTV_PCT_DEFAULT);
  var cSaltCap := match cSaltCap_in {
    case NFinite(v) => if v == 0.0 then SCFinite(SALT_CAP_FALLBACK) else SCFinite(v)
    case NPosInf => SCPosInf
    case NNegInf => SCNegInf
    case _ => SCFinite(SALT_CAP_FALLBACK)
  };
  inp := Inputs(
    price, downPct, annualRate, termYears, closingPct, miRatePct,
    propertyTaxRate, insuranceAnnual, hoaMonthly, maintenancePct,
    extraUtilities, appreciationPct, taxGrowthPct, inflationPct,
    holdYears, sellingPct, oppRatePct, marginalRatePct,
    cMiDropLTVPct, cSaltCap
  );
}

method ComputeLoanAndMonthly(inp: Inputs) returns (
  downPayment: NumOut,
  loanAmount: NumOut,
  closingCosts: NumOut,
  cashAtClose: NumOut,
  monthlyPayment: NumOut
)
  requires inp.annualRate >= 0.0
  requires inp.termYears >= 1.0
  ensures downPayment == NVal(Round2(inp.price * inp.downPct / 100.0))
  ensures loanAmount == NVal(Round2(inp.price - downPayment.v))
  ensures closingCosts == NVal(Round2(PctOf(inp.price, inp.closingPct)))
  ensures cashAtClose == NVal(Round2(downPayment.v + closingCosts.v))
  ensures monthlyPayment.NVal?
  ensures monthlyPayment == ComputeMonthlyPayment(loanAmount.v, inp.annualRate, inp.termYears)
{
  var dp := Round2(inp.price * inp.downPct / 100.0);
  var la := Round2(inp.price - dp);
  var cc := Round2(PctOf(inp.price, inp.closingPct));
  var cac := Round2(dp + cc);
  downPayment := NVal(dp);
  loanAmount := NVal(la);
  closingCosts := NVal(cc);
  cashAtClose := NVal(cac);
  monthlyPayment := ComputeMonthlyPayment(la, inp.annualRate, inp.termYears);
  LemmaMonthlyIsVal(la, inp.annualRate, inp.termYears);
}

method {:isolate_assertions} ComputeAmortAndCarry(
  inp: Inputs,
  loanAmount: NumOut,
  cashAtClose: NumOut,
  monthlyPayment: NumOut
) returns (
  totalInterest: NumOut,
  totalPrincipal: NumOut,
  totalMI: NumOut,
  totalPropertyTax: NumOut,
  totalInsurance: NumOut,
  totalMaintenance: NumOut,
  totalHOA: NumOut,
  totalUtilities: NumOut,
  deductibleBenefit: NumOut,
  oppCost: NumOut,
  homeValueAtExit: NumOut,
  sellingCosts: NumOut,
  loanBalanceAtExit: NumOut
)
  requires inp.holdYears > 0
  requires inp.price >= 0.0 && 0.0 <= inp.downPct <= 100.0
  requires loanAmount == NVal(Round2(inp.price - Round2(inp.price * inp.downPct / 100.0)))
  requires cashAtClose.NVal? && monthlyPayment.NVal?
  ensures totalInterest == (
    if loanAmount.v <= 0.0 || inp.price <= 0.0 then NVal(0.0)
    else
      var n := MinReal(inp.termYears * 12.0, TERM_MAX_MONTHS);
      var m := MinReal((inp.holdYears as real) * 12.0, n);
      NVal(Round2(Amortize(loanAmount.v, inp.price, inp.annualRate / 100.0 / 12.0, monthlyPayment.v, inp.miRatePct, inp.cMiDropLTVPct / 100.0, CeilNat(m)).totalInterestRaw))
  )
  ensures totalPrincipal == (
    if loanAmount.v <= 0.0 || inp.price <= 0.0 then NVal(0.0)
    else
      var n := MinReal(inp.termYears * 12.0, TERM_MAX_MONTHS);
      var m := MinReal((inp.holdYears as real) * 12.0, n);
      NVal(Round2(Amortize(loanAmount.v, inp.price, inp.annualRate / 100.0 / 12.0, monthlyPayment.v, inp.miRatePct, inp.cMiDropLTVPct / 100.0, CeilNat(m)).totalPrincipalRaw))
  )
  ensures totalMI == (
    if loanAmount.v <= 0.0 || inp.price <= 0.0 then NVal(0.0)
    else
      var n := MinReal(inp.termYears * 12.0, TERM_MAX_MONTHS);
      var m := MinReal((inp.holdYears as real) * 12.0, n);
      NVal(Round2(Amortize(loanAmount.v, inp.price, inp.annualRate / 100.0 / 12.0, monthlyPayment.v, inp.miRatePct, inp.cMiDropLTVPct / 100.0, CeilNat(m)).totalMIRaw))
  )
  ensures totalPropertyTax == NVal(Round2(TaxSum(inp.price, inp.propertyTaxRate, inp.taxGrowthPct, inp.holdYears)))
  ensures totalInsurance == NVal(Round2(SumGrown(inp.insuranceAnnual, inp.inflationPct, inp.holdYears)))
  ensures totalMaintenance == NVal(Round2(MaintSum(inp.price, inp.maintenancePct, inp.inflationPct, inp.holdYears)))
  ensures totalHOA == NVal(Round2(SumGrown(inp.hoaMonthly * 12.0, inp.inflationPct, inp.holdYears)))
  ensures totalUtilities == NVal(Round2(SumGrown(inp.extraUtilities, inp.inflationPct, inp.holdYears)))
  ensures deductibleBenefit == ComputeDeductibleBenefit(totalInterest.v, totalPropertyTax.v, inp.holdYears, inp.marginalRatePct, inp.cSaltCap)
  ensures oppCost == NVal(Round2(OppAccum(cashAtClose.v, inp.oppRatePct, inp.holdYears).oppCostRaw))
  ensures homeValueAtExit == NVal(Round2(HomeRaw(inp.price, inp.appreciationPct, inp.holdYears)))
  ensures sellingCosts == NVal(Round2(PctOf(homeValueAtExit.v, inp.sellingPct)))
  ensures loanBalanceAtExit == (
    var n := MinReal(inp.termYears * 12.0, TERM_MAX_MONTHS);
    if (inp.holdYears as real) * 12.0 > n then NVal(0.0)
    else if loanAmount.v <= 0.0 || inp.price <= 0.0 then NVal(loanAmount.v)
    else
      var m := MinReal((inp.holdYears as real) * 12.0, n);
      NVal(Amortize(loanAmount.v, inp.price, inp.annualRate / 100.0 / 12.0, monthlyPayment.v, inp.miRatePct, inp.cMiDropLTVPct / 100.0, CeilNat(m)).balance)
  )
{
  var i := inp.annualRate / 100.0 / 12.0;
  var n := MinReal(inp.termYears * 12.0, TERM_MAX_MONTHS);
  var monthsToAmortize := MinReal((inp.holdYears as real) * 12.0, n);
  var mSteps := CeilNat(monthsToAmortize);
  var miDropLTV := inp.cMiDropLTVPct / 100.0;
  var bal: real := loanAmount.v;
  var sumInt: real := 0.0;
  var sumPrin: real := 0.0;
  var sumMI: real := 0.0;
  if loanAmount.v > 0.0 {
    LemmaLoanPosImpliesPricePos(inp.price, inp.downPct);
    bal, sumInt, sumPrin, sumMI := CalcAmortizeLoop(loanAmount.v, inp.price, i, monthlyPayment.v, inp.miRatePct, miDropLTV, mSteps);
    assert sumInt == Amortize(loanAmount.v, inp.price, i, monthlyPayment.v, inp.miRatePct, miDropLTV, mSteps).totalInterestRaw;
    assert sumPrin == Amortize(loanAmount.v, inp.price, i, monthlyPayment.v, inp.miRatePct, miDropLTV, mSteps).totalPrincipalRaw;
    assert sumMI == Amortize(loanAmount.v, inp.price, i, monthlyPayment.v, inp.miRatePct, miDropLTV, mSteps).totalMIRaw;
  }
  if (inp.holdYears as real) * 12.0 > n {
    bal := 0.0;
  }
  var ti := if loanAmount.v <= 0.0 then 0.0 else Round2(sumInt);
  var tp := if loanAmount.v <= 0.0 then 0.0 else Round2(sumPrin);
  var tmi := if loanAmount.v <= 0.0 then 0.0 else Round2(sumMI);
  totalInterest := NVal(ti);
  totalPrincipal := NVal(tp);
  totalMI := NVal(tmi);
  loanBalanceAtExit := NVal(bal);

  var sumTax := CalcSumGrownLoop(TaxBase(inp.price, inp.propertyTaxRate), inp.taxGrowthPct, inp.holdYears);
  var tpt := Round2(sumTax);
  totalPropertyTax := NVal(tpt);

  var sumIns, sumMaint, sumHOA, sumUtil := CalcInflationTotalsLoop(
    inp.insuranceAnnual, MaintBase(inp.price, inp.maintenancePct), inp.hoaMonthly * 12.0, inp.extraUtilities, inp.inflationPct, inp.holdYears
  );
  totalInsurance := NVal(Round2(sumIns));
  totalMaintenance := NVal(Round2(sumMaint));
  totalHOA := NVal(Round2(sumHOA));
  totalUtilities := NVal(Round2(sumUtil));

  deductibleBenefit := ComputeDeductibleBenefit(ti, tpt, inp.holdYears, inp.marginalRatePct, inp.cSaltCap);

  var oppRaw, runningCash := CalcOppLoop(cashAtClose.v, inp.oppRatePct, inp.holdYears);
  oppCost := NVal(Round2(oppRaw));

  homeValueAtExit := NVal(Round2(HomeRaw(inp.price, inp.appreciationPct, inp.holdYears)));
  sellingCosts := NVal(Round2(PctOf(homeValueAtExit.v, inp.sellingPct)));
}

method {:isolate_assertions} ComputeTotalsAndShares(
  inp: Inputs,
  closingCosts: NumOut,
  totalInterest: NumOut,
  totalPrincipal: NumOut,
  totalMI: NumOut,
  totalPropertyTax: NumOut,
  totalInsurance: NumOut,
  totalMaintenance: NumOut,
  totalHOA: NumOut,
  totalUtilities: NumOut,
  deductibleBenefit: NumOut,
  oppCost: NumOut,
  homeValueAtExit: NumOut,
  sellingCosts: NumOut,
  loanBalanceAtExit: NumOut
) returns (
  netSaleProceeds: NumOut,
  equityFromPrincipal: NumOut,
  equityFromAppreciation: NumOut,
  grossCost: NumOut,
  netCost: NumOut,
  costPerMonth: NumOut,
  netCostPerMonth: NumOut,
  breakEvenMonthlyRent: NumOut,
  shareBps: OptShareBps
)
  requires inp.holdYears > 0
  requires closingCosts.NVal? && totalInterest.NVal? && totalPrincipal.NVal? && totalMI.NVal?
  requires totalPropertyTax.NVal? && totalInsurance.NVal? && totalMaintenance.NVal? && totalHOA.NVal?
  requires totalUtilities.NVal? && oppCost.NVal? && homeValueAtExit.NVal? && sellingCosts.NVal? && loanBalanceAtExit.NVal?
  ensures netSaleProceeds == NVal(Round2(homeValueAtExit.v - sellingCosts.v - loanBalanceAtExit.v))
  ensures equityFromPrincipal == NVal(Round2(totalPrincipal.v))
  ensures equityFromAppreciation == NVal(Round2(homeValueAtExit.v - inp.price))
  ensures grossCost == (
    match deductibleBenefit {
      case NVal(db) =>
        NVal(Round2(closingCosts.v + totalInterest.v + totalMI.v + totalPropertyTax.v + totalInsurance.v + totalMaintenance.v + totalHOA.v + totalUtilities.v + sellingCosts.v + oppCost.v - db))
      case NOutNaN => NOutNaN
      case _ => NOutPosInf
    }
  )
  ensures netCost == (
    match grossCost {
      case NVal(gc) => NVal(Round2(gc - equityFromAppreciation.v))
      case NOutNaN => NOutNaN
      case _ => NOutPosInf
    }
  )
  ensures costPerMonth == (
    match grossCost {
      case NVal(gc) => NVal(Round2(gc / ((inp.holdYears * 12) as real)))
      case NOutNaN => NOutNaN
      case _ => NOutPosInf
    }
  )
  ensures netCostPerMonth == (
    match netCost {
      case NVal(nc) => NVal(Round2(nc / ((inp.holdYears * 12) as real)))
      case NOutNaN => NOutNaN
      case _ => NOutPosInf
    }
  )
  ensures breakEvenMonthlyRent == netCostPerMonth
  ensures shareBps == (
    match grossCost {
      case NVal(gc) =>
        var denom := MaxReal(gc, 0.01);
        SomeShareBps(ShareBps(
          IVal(RoundInt(closingCosts.v / denom * 10000.0)),
          IVal(RoundInt(totalInterest.v / denom * 10000.0)),
          IVal(RoundInt(totalMI.v / denom * 10000.0)),
          IVal(RoundInt(totalPropertyTax.v / denom * 10000.0)),
          IVal(RoundInt(totalInsurance.v / denom * 10000.0)),
          IVal(RoundInt(totalMaintenance.v / denom * 10000.0)),
          IVal(RoundInt(totalHOA.v / denom * 10000.0)),
          IVal(RoundInt(totalUtilities.v / denom * 10000.0)),
          IVal(RoundInt(sellingCosts.v / denom * 10000.0)),
          IVal(RoundInt(oppCost.v / denom * 10000.0)),
          IVal(RoundInt((-deductibleBenefit.v) / denom * 10000.0))
        ))
      case NOutNaN =>
        SomeShareBps(ShareBps(
          IOutNaN, IOutNaN, IOutNaN, IOutNaN, IOutNaN,
          IOutNaN, IOutNaN, IOutNaN, IOutNaN, IOutNaN, IOutNaN
        ))
      case _ =>
        SomeShareBps(ShareBps(
          IVal(0), IVal(0), IVal(0), IVal(0), IVal(0),
          IVal(0), IVal(0), IVal(0), IVal(0), IVal(0), IOutNaN
        ))
    }
  )
{
  netSaleProceeds := NVal(Round2(homeValueAtExit.v - sellingCosts.v - loanBalanceAtExit.v));
  equityFromPrincipal := NVal(Round2(totalPrincipal.v));
  equityFromAppreciation := NVal(Round2(homeValueAtExit.v - inp.price));
  grossCost := match deductibleBenefit {
    case NVal(db) =>
      NVal(Round2(closingCosts.v + totalInterest.v + totalMI.v + totalPropertyTax.v + totalInsurance.v + totalMaintenance.v + totalHOA.v + totalUtilities.v + sellingCosts.v + oppCost.v - db))
    case NOutNaN => NOutNaN
    case _ => NOutPosInf
  };
  netCost := match grossCost {
    case NVal(gc) => NVal(Round2(gc - equityFromAppreciation.v))
    case NOutNaN => NOutNaN
    case _ => NOutPosInf
  };
  var monthsHeld := (inp.holdYears * 12) as real;
  costPerMonth := match grossCost {
    case NVal(gc) => NVal(Round2(gc / monthsHeld))
    case NOutNaN => NOutNaN
    case _ => NOutPosInf
  };
  netCostPerMonth := match netCost {
    case NVal(nc) => NVal(Round2(nc / monthsHeld))
    case NOutNaN => NOutNaN
    case _ => NOutPosInf
  };
  breakEvenMonthlyRent := netCostPerMonth;
  shareBps := match grossCost {
    case NVal(gc) =>
      var denom := MaxReal(gc, 0.01);
      SomeShareBps(ShareBps(
        IVal(RoundInt(closingCosts.v / denom * 10000.0)),
        IVal(RoundInt(totalInterest.v / denom * 10000.0)),
        IVal(RoundInt(totalMI.v / denom * 10000.0)),
        IVal(RoundInt(totalPropertyTax.v / denom * 10000.0)),
        IVal(RoundInt(totalInsurance.v / denom * 10000.0)),
        IVal(RoundInt(totalMaintenance.v / denom * 10000.0)),
        IVal(RoundInt(totalHOA.v / denom * 10000.0)),
        IVal(RoundInt(totalUtilities.v / denom * 10000.0)),
        IVal(RoundInt(sellingCosts.v / denom * 10000.0)),
        IVal(RoundInt(oppCost.v / denom * 10000.0)),
        IVal(RoundInt((-deductibleBenefit.v) / denom * 10000.0))
      ))
    case NOutNaN =>
      SomeShareBps(ShareBps(
        IOutNaN, IOutNaN, IOutNaN, IOutNaN, IOutNaN,
        IOutNaN, IOutNaN, IOutNaN, IOutNaN, IOutNaN, IOutNaN
      ))
    case _ =>
      SomeShareBps(ShareBps(
        IVal(0), IVal(0), IVal(0), IVal(0), IVal(0),
        IVal(0), IVal(0), IVal(0), IVal(0), IVal(0), IOutNaN
      ))
  };
}

method {:isolate_assertions} TwinCompute(
  price_in: NumInput,
  downPct_in: NumInput,
  annualRate_in: NumInput,
  termYears_in: NumInput,
  closingPct_in: NumInput,
  miRatePct_in: NumInput,
  propertyTaxRate_in: NumInput,
  insuranceAnnual_in: NumInput,
  hoaMonthly_in: NumInput,
  maintenancePct_in: NumInput,
  extraUtilities_in: NumInput,
  appreciationPct_in: NumInput,
  taxGrowthPct_in: NumInput,
  inflationPct_in: NumInput,
  holdYears_in: NumInput,
  sellingPct_in: NumInput,
  oppRatePct_in: NumInput,
  marginalRatePct_in: NumInput,
  cMiDropLTVPct_in: NumInput,
  cSaltCap_in: NumInput
) returns (o: Out)
  ensures o.inputs.price == ClampReal(NumOr(price_in, 0.0), 0.0, PRICE_MAX)
  ensures o.inputs.downPct == ClampReal(NumOr(downPct_in, 20.0), 0.0, 100.0)
  ensures o.inputs.annualRate == MaxReal(0.0, NumOr(annualRate_in, 0.0))
  ensures o.inputs.termYears == MinReal(if NumOr(termYears_in, 30.0) < 1.0 then 30.0 else NumOr(termYears_in, 30.0), TERM_MAX_YEARS)
  ensures o.inputs.closingPct == MaxReal(0.0, NumOr(closingPct_in, 0.0))
  ensures o.inputs.miRatePct == MaxReal(0.0, NumOr(miRatePct_in, 0.0))
  ensures o.inputs.propertyTaxRate == MaxReal(0.0, NumOr(propertyTaxRate_in, 0.0))
  ensures o.inputs.insuranceAnnual == MaxReal(0.0, NumOr(insuranceAnnual_in, 0.0))
  ensures o.inputs.hoaMonthly == MaxReal(0.0, NumOr(hoaMonthly_in, 0.0))
  ensures o.inputs.maintenancePct == MaxReal(0.0, NumOr(maintenancePct_in, 0.0))
  ensures o.inputs.extraUtilities == MaxReal(0.0, NumOr(extraUtilities_in, 0.0))
  ensures o.inputs.appreciationPct == NumOr(appreciationPct_in, 0.0)
  ensures o.inputs.taxGrowthPct == NumOr(taxGrowthPct_in, 0.0)
  ensures o.inputs.inflationPct == NumOr(inflationPct_in, 0.0)
  ensures o.inputs.holdYears == (match holdYears_in { case NFinite(v) => TruncReal(v) case _ => 0 })
  ensures o.inputs.sellingPct == ClampReal(NumOr(sellingPct_in, 0.0), 0.0, SELLING_PCT_MAX)
  ensures o.inputs.oppRatePct == NumOr(oppRatePct_in, 0.0)
  ensures o.inputs.marginalRatePct == MaxReal(0.0, NumOr(marginalRatePct_in, 0.0))
  ensures o.inputs.cMiDropLTVPct == NumOr(cMiDropLTVPct_in, MI_DROP_LTV_PCT_DEFAULT)
  ensures o.inputs.cSaltCap == (match cSaltCap_in { case NFinite(v) => if v == 0.0 then SCFinite(SALT_CAP_FALLBACK) else SCFinite(v) case NPosInf => SCPosInf case NNegInf => SCNegInf case _ => SCFinite(SALT_CAP_FALLBACK) })
  ensures o.refusal == (if o.inputs.holdYears <= 0 then SomeStr(REFUSAL_CODE) else NoStr)
  ensures o.message == (if o.inputs.holdYears <= 0 then SomeStr(REFUSAL_MSG) else NoStr)
  ensures o.domain_errors == (if o.inputs.holdYears <= 0 then [REFUSAL_CODE] else [])
  ensures o.downPayment == (if o.inputs.holdYears <= 0 then NOutNull else NVal(Round2(o.inputs.price * o.inputs.downPct / 100.0)))
  ensures o.loanAmount == (if o.inputs.holdYears <= 0 then NOutNull else NVal(Round2(o.inputs.price - o.downPayment.v)))
  ensures o.closingCosts == (if o.inputs.holdYears <= 0 then NOutNull else NVal(Round2(PctOf(o.inputs.price, o.inputs.closingPct))))
  ensures o.cashAtClose == (if o.inputs.holdYears <= 0 then NOutNull else NVal(Round2(o.downPayment.v + o.closingCosts.v)))
  ensures o.monthlyPayment == ( if o.inputs.holdYears <= 0 then NOutNull else var i := o.inputs.annualRate / 100.0 / 12.0; var n := MinReal(o.inputs.termYears * 12.0, TERM_MAX_MONTHS); var nSteps := CeilNat(n); if o.loanAmount.v <= 0.0 then NVal(0.0) else if i == 0.0 then NVal(Round2(o.loanAmount.v / n)) else if nSteps >= 1 && PowReal(1.0 + i, nSteps) != 1.0 then NVal(Round2(MonthlyRaw(o.loanAmount.v, o.inputs.annualRate, o.inputs.termYears))) else NVal(0.0) )
  ensures o.totalInterest == ( if o.inputs.holdYears <= 0 then NOutNull else if o.loanAmount.v <= 0.0 || o.inputs.price <= 0.0 then NVal(0.0) else var n := MinReal(o.inputs.termYears * 12.0, TERM_MAX_MONTHS); var m := MinReal((o.inputs.holdYears as real) * 12.0, n); NVal(Round2(Amortize(o.loanAmount.v, o.inputs.price, o.inputs.annualRate / 100.0 / 12.0, o.monthlyPayment.v, o.inputs.miRatePct, o.inputs.cMiDropLTVPct / 100.0, CeilNat(m)).totalInterestRaw)) )
  ensures o.totalPrincipal == ( if o.inputs.holdYears <= 0 then NOutNull else if o.loanAmount.v <= 0.0 || o.inputs.price <= 0.0 then NVal(0.0) else var n := MinReal(o.inputs.termYears * 12.0, TERM_MAX_MONTHS); var m := MinReal((o.inputs.holdYears as real) * 12.0, n); NVal(Round2(Amortize(o.loanAmount.v, o.inputs.price, o.inputs.annualRate / 100.0 / 12.0, o.monthlyPayment.v, o.inputs.miRatePct, o.inputs.cMiDropLTVPct / 100.0, CeilNat(m)).totalPrincipalRaw)) )
  ensures o.totalMI == ( if o.inputs.holdYears <= 0 then NOutNull else if o.loanAmount.v <= 0.0 || o.inputs.price <= 0.0 then NVal(0.0) else var n := MinReal(o.inputs.termYears * 12.0, TERM_MAX_MONTHS); var m := MinReal((o.inputs.holdYears as real) * 12.0, n); NVal(Round2(Amortize(o.loanAmount.v, o.inputs.price, o.inputs.annualRate / 100.0 / 12.0, o.monthlyPayment.v, o.inputs.miRatePct, o.inputs.cMiDropLTVPct / 100.0, CeilNat(m)).totalMIRaw)) )
  ensures o.totalPropertyTax == ( if o.inputs.holdYears <= 0 then NOutNull else NVal(Round2(TaxSum(o.inputs.price, o.inputs.propertyTaxRate, o.inputs.taxGrowthPct, o.inputs.holdYears))) )
  ensures o.totalInsurance == ( if o.inputs.holdYears <= 0 then NOutNull else NVal(Round2(SumGrown(o.inputs.insuranceAnnual, o.inputs.inflationPct, o.inputs.holdYears))) )
  ensures o.totalMaintenance == ( if o.inputs.holdYears <= 0 then NOutNull else NVal(Round2(MaintSum(o.inputs.price, o.inputs.maintenancePct, o.inputs.inflationPct, o.inputs.holdYears))) )
  ensures o.totalHOA == ( if o.inputs.holdYears <= 0 then NOutNull else NVal(Round2(SumGrown(o.inputs.hoaMonthly * 12.0, o.inputs.inflationPct, o.inputs.holdYears))) )
  ensures o.totalUtilities == ( if o.inputs.holdYears <= 0 then NOutNull else NVal(Round2(SumGrown(o.inputs.extraUtilities, o.inputs.inflationPct, o.inputs.holdYears))) )
  ensures o.deductibleBenefit == ( if o.inputs.holdYears <= 0 then NOutNull else if o.inputs.cSaltCap.SCFinite? then NVal(Round2(DedFinite(o.totalInterest.v, o.totalPropertyTax.v, o.inputs.holdYears, o.inputs.marginalRatePct, o.inputs.cSaltCap.v))) else if o.inputs.cSaltCap.SCPosInf? then NVal(Round2(DedInf(o.totalInterest.v, o.totalPropertyTax.v, o.inputs.marginalRatePct))) else if o.inputs.marginalRatePct == 0.0 then NOutNaN else NOutNegInf )
  ensures o.oppCost == ( if o.inputs.holdYears <= 0 then NOutNull else NVal(Round2(OppAccum(o.cashAtClose.v, o.inputs.oppRatePct, o.inputs.holdYears).oppCostRaw)) )
  ensures o.homeValueAtExit == ( if o.inputs.holdYears <= 0 then NOutNull else NVal(Round2(HomeRaw(o.inputs.price, o.inputs.appreciationPct, o.inputs.holdYears))) )
  ensures o.sellingCosts == ( if o.inputs.holdYears <= 0 then NOutNull else NVal(Round2(PctOf(o.homeValueAtExit.v, o.inputs.sellingPct))) )
  ensures o.loanBalanceAtExit == ( if o.inputs.holdYears <= 0 then NOutNull else var n := MinReal(o.inputs.termYears * 12.0, TERM_MAX_MONTHS); if (o.inputs.holdYears as real) * 12.0 > n then NVal(0.0) else if o.loanAmount.v <= 0.0 || o.inputs.price <= 0.0 then NVal(o.loanAmount.v) else var m := MinReal((o.inputs.holdYears as real) * 12.0, n); NVal(Amortize(o.loanAmount.v, o.inputs.price, o.inputs.annualRate / 100.0 / 12.0, o.monthlyPayment.v, o.inputs.miRatePct, o.inputs.cMiDropLTVPct / 100.0, CeilNat(m)).balance) )
  ensures o.netSaleProceeds == ( if o.inputs.holdYears <= 0 then NOutNull else NVal(Round2(o.homeValueAtExit.v - o.sellingCosts.v - o.loanBalanceAtExit.v)) )
  ensures o.equityFromPrincipal == ( if o.inputs.holdYears <= 0 then NOutNull else NVal(Round2(o.totalPrincipal.v)) )
  ensures o.equityFromAppreciation == ( if o.inputs.holdYears <= 0 then NOutNull else NVal(Round2(o.homeValueAtExit.v - o.inputs.price)) )
  ensures o.grossCost == ( if o.inputs.holdYears <= 0 then NOutNull else match o.deductibleBenefit { case NVal(db) => NVal(Round2(o.closingCosts.v + o.totalInterest.v + o.totalMI.v + o.totalPropertyTax.v + o.totalInsurance.v + o.totalMaintenance.v + o.totalHOA.v + o.totalUtilities.v + o.sellingCosts.v + o.oppCost.v - db)) case NOutNaN => NOutNaN case _ => NOutPosInf } )
  ensures o.netCost == ( if o.inputs.holdYears <= 0 then NOutNull else match o.grossCost { case NVal(gc) => NVal(Round2(gc - o.equityFromAppreciation.v)) case NOutNaN => NOutNaN case _ => NOutPosInf } )
  ensures o.costPerMonth == ( if o.inputs.holdYears <= 0 then NOutNull else match o.grossCost { case NVal(gc) => NVal(Round2(gc / ((o.inputs.holdYears * 12) as real))) case NOutNaN => NOutNaN case _ => NOutPosInf } )
  ensures o.netCostPerMonth == ( if o.inputs.holdYears <= 0 then NOutNull else match o.netCost { case NVal(nc) => NVal(Round2(nc / ((o.inputs.holdYears * 12) as real))) case NOutNaN => NOutNaN case _ => NOutPosInf } )
  ensures o.breakEvenMonthlyRent == o.netCostPerMonth
  ensures o.shareBps == ( if o.inputs.holdYears <= 0 then NoShareBps else match o.grossCost { case NVal(gc) => var denom := MaxReal(gc, 0.01); SomeShareBps(ShareBps( IVal(RoundInt(o.closingCosts.v / denom * 10000.0)), IVal(RoundInt(o.totalInterest.v / denom * 10000.0)), IVal(RoundInt(o.totalMI.v / denom * 10000.0)), IVal(RoundInt(o.totalPropertyTax.v / denom * 10000.0)), IVal(RoundInt(o.totalInsurance.v / denom * 10000.0)), IVal(RoundInt(o.totalMaintenance.v / denom * 10000.0)), IVal(RoundInt(o.totalHOA.v / denom * 10000.0)), IVal(RoundInt(o.totalUtilities.v / denom * 10000.0)), IVal(RoundInt(o.sellingCosts.v / denom * 10000.0)), IVal(RoundInt(o.oppCost.v / denom * 10000.0)), IVal(RoundInt((-o.deductibleBenefit.v) / denom * 10000.0)) )) case NOutNaN => SomeShareBps(ShareBps( IOutNaN, IOutNaN, IOutNaN, IOutNaN, IOutNaN, IOutNaN, IOutNaN, IOutNaN, IOutNaN, IOutNaN, IOutNaN )) case _ => SomeShareBps(ShareBps( IVal(0), IVal(0), IVal(0), IVal(0), IVal(0), IVal(0), IVal(0), IVal(0), IVal(0), IVal(0), IOutNaN )) } )
  ensures o.negativeAppreciation == (if o.inputs.holdYears <= 0 then NoBool else SomeBool(o.inputs.appreciationPct < 0.0))
{
  var inp := SanitizeInputs(
    price_in, downPct_in, annualRate_in, termYears_in, closingPct_in,
    miRatePct_in, propertyTaxRate_in, insuranceAnnual_in, hoaMonthly_in,
    maintenancePct_in, extraUtilities_in, appreciationPct_in, taxGrowthPct_in,
    inflationPct_in, holdYears_in, sellingPct_in, oppRatePct_in,
    marginalRatePct_in, cMiDropLTVPct_in, cSaltCap_in
  );

  if inp.holdYears <= 0 {
    o := Out(
      inp,
      NOutNull, NOutNull, NOutNull, NOutNull, NOutNull,
      NOutNull, NOutNull, NOutNull, NOutNull, NOutNull,
      NOutNull, NOutNull, NOutNull, NOutNull, NOutNull,
      NOutNull, NOutNull, NOutNull, NOutNull, NOutNull,
      NOutNull, NOutNull, NOutNull, NOutNull, NOutNull,
      NOutNull, NoShareBps, NoBool,
      SomeStr(REFUSAL_CODE),
      SomeStr(REFUSAL_MSG),
      [REFUSAL_CODE]
    );
    return;
  }

  var downPayment, loanAmount, closingCosts, cashAtClose, monthlyPayment := ComputeLoanAndMonthly(inp);
  var totalInterest, totalPrincipal, totalMI, totalPropertyTax, totalInsurance, totalMaintenance, totalHOA, totalUtilities, deductibleBenefit, oppCost, homeValueAtExit, sellingCosts, loanBalanceAtExit := ComputeAmortAndCarry(
    inp, loanAmount, cashAtClose, monthlyPayment
  );
  var netSaleProceeds, equityFromPrincipal, equityFromAppreciation, grossCost, netCost, costPerMonth, netCostPerMonth, breakEvenMonthlyRent, shareBps := ComputeTotalsAndShares(
    inp, closingCosts, totalInterest, totalPrincipal, totalMI, totalPropertyTax,
    totalInsurance, totalMaintenance, totalHOA, totalUtilities, deductibleBenefit,
    oppCost, homeValueAtExit, sellingCosts, loanBalanceAtExit
  );

  o := Out(
    inp,
    downPayment,
    loanAmount,
    closingCosts,
    cashAtClose,
    monthlyPayment,
    totalInterest,
    totalPrincipal,
    totalMI,
    totalPropertyTax,
    totalInsurance,
    totalMaintenance,
    totalHOA,
    totalUtilities,
    deductibleBenefit,
    oppCost,
    homeValueAtExit,
    sellingCosts,
    loanBalanceAtExit,
    netSaleProceeds,
    equityFromPrincipal,
    equityFromAppreciation,
    grossCost,
    netCost,
    costPerMonth,
    netCostPerMonth,
    breakEvenMonthlyRent,
    shareBps,
    SomeBool(inp.appreciationPct < 0.0),
    NoStr,
    NoStr,
    []
  );
  assert o.inputs == inp;
  assert o.loanAmount == loanAmount;
  assert o.monthlyPayment == monthlyPayment;
  assert o.totalInterest == totalInterest;
  assert o.totalPropertyTax == totalPropertyTax;
  assert o.deductibleBenefit == deductibleBenefit;
  assert o.homeValueAtExit == homeValueAtExit;
  assert o.inputs.price == inp.price && o.inputs.appreciationPct == inp.appreciationPct && o.inputs.holdYears == inp.holdYears;
  LemmaMonthlyResult(o.monthlyPayment, o.inputs.holdYears, o.loanAmount.v, o.inputs.annualRate, o.inputs.termYears);
  LemmaHomeValueEq(inp.price, inp.appreciationPct, inp.holdYears, o.inputs.price, o.inputs.appreciationPct, o.inputs.holdYears);
  LemmaDeductibleResult(o.deductibleBenefit, o.totalInterest.v, o.totalPropertyTax.v, o.inputs.holdYears, o.inputs.marginalRatePct, o.inputs.cSaltCap);
}

method TwinComputeFull(
  price_in: NumInput,
  downPct_in: NumInput,
  annualRate_in: NumInput,
  termYears_in: NumInput,
  closingPct_in: NumInput,
  miRatePct_in: NumInput,
  propertyTaxRate_in: NumInput,
  insuranceAnnual_in: NumInput,
  hoaMonthly_in: NumInput,
  maintenancePct_in: NumInput,
  extraUtilities_in: NumInput,
  appreciationPct_in: NumInput,
  taxGrowthPct_in: NumInput,
  inflationPct_in: NumInput,
  holdYears_in: NumInput,
  sellingPct_in: NumInput,
  oppRatePct_in: NumInput,
  marginalRatePct_in: NumInput,
  cMiDropLTVPct_in: NumInput,
  cSaltCap_in: NumInput
) returns (o: Out)
{
  o := TwinCompute(
    price_in, downPct_in, annualRate_in, termYears_in, closingPct_in,
    miRatePct_in, propertyTaxRate_in, insuranceAnnual_in, hoaMonthly_in,
    maintenancePct_in, extraUtilities_in, appreciationPct_in, taxGrowthPct_in,
    inflationPct_in, holdYears_in, sellingPct_in, oppRatePct_in,
    marginalRatePct_in, cMiDropLTVPct_in, cSaltCap_in
  );
}

method AssertSpec(
  price_in: NumInput,
  downPct_in: NumInput,
  annualRate_in: NumInput,
  termYears_in: NumInput,
  closingPct_in: NumInput,
  miRatePct_in: NumInput,
  propertyTaxRate_in: NumInput,
  insuranceAnnual_in: NumInput,
  hoaMonthly_in: NumInput,
  maintenancePct_in: NumInput,
  extraUtilities_in: NumInput,
  appreciationPct_in: NumInput,
  taxGrowthPct_in: NumInput,
  inflationPct_in: NumInput,
  holdYears_in: NumInput,
  sellingPct_in: NumInput,
  oppRatePct_in: NumInput,
  marginalRatePct_in: NumInput,
  cMiDropLTVPct_in: NumInput,
  cSaltCap_in: NumInput
)
{
  var o := TwinCompute(
    price_in, downPct_in, annualRate_in, termYears_in, closingPct_in,
    miRatePct_in, propertyTaxRate_in, insuranceAnnual_in, hoaMonthly_in,
    maintenancePct_in, extraUtilities_in, appreciationPct_in, taxGrowthPct_in,
    inflationPct_in, holdYears_in, sellingPct_in, oppRatePct_in,
    marginalRatePct_in, cMiDropLTVPct_in, cSaltCap_in
  );
  assert o.inputs.price == ClampReal(NumOr(price_in, 0.0), 0.0, PRICE_MAX);
  assert o.inputs.downPct == ClampReal(NumOr(downPct_in, 20.0), 0.0, 100.0);
  assert o.inputs.annualRate == MaxReal(0.0, NumOr(annualRate_in, 0.0));
  assert o.inputs.termYears == MinReal(if NumOr(termYears_in, 30.0) < 1.0 then 30.0 else NumOr(termYears_in, 30.0), TERM_MAX_YEARS);
  assert o.inputs.closingPct == MaxReal(0.0, NumOr(closingPct_in, 0.0));
  assert o.inputs.miRatePct == MaxReal(0.0, NumOr(miRatePct_in, 0.0));
  assert o.inputs.propertyTaxRate == MaxReal(0.0, NumOr(propertyTaxRate_in, 0.0));
  assert o.inputs.insuranceAnnual == MaxReal(0.0, NumOr(insuranceAnnual_in, 0.0));
  assert o.inputs.hoaMonthly == MaxReal(0.0, NumOr(hoaMonthly_in, 0.0));
  assert o.inputs.maintenancePct == MaxReal(0.0, NumOr(maintenancePct_in, 0.0));
  assert o.inputs.extraUtilities == MaxReal(0.0, NumOr(extraUtilities_in, 0.0));
  assert o.inputs.appreciationPct == NumOr(appreciationPct_in, 0.0);
  assert o.inputs.taxGrowthPct == NumOr(taxGrowthPct_in, 0.0);
  assert o.inputs.inflationPct == NumOr(inflationPct_in, 0.0);
  assert o.inputs.holdYears == (match holdYears_in { case NFinite(v) => TruncReal(v) case _ => 0 });
  assert o.inputs.sellingPct == ClampReal(NumOr(sellingPct_in, 0.0), 0.0, SELLING_PCT_MAX);
  assert o.inputs.oppRatePct == NumOr(oppRatePct_in, 0.0);
  assert o.inputs.marginalRatePct == MaxReal(0.0, NumOr(marginalRatePct_in, 0.0));
  assert o.inputs.cMiDropLTVPct == NumOr(cMiDropLTVPct_in, MI_DROP_LTV_PCT_DEFAULT);
  assert o.inputs.cSaltCap == (match cSaltCap_in { case NFinite(v) => if v == 0.0 then SCFinite(SALT_CAP_FALLBACK) else SCFinite(v) case NPosInf => SCPosInf case NNegInf => SCNegInf case _ => SCFinite(SALT_CAP_FALLBACK) });
  assert o.refusal == (if o.inputs.holdYears <= 0 then SomeStr(REFUSAL_CODE) else NoStr);
  assert o.message == (if o.inputs.holdYears <= 0 then SomeStr(REFUSAL_MSG) else NoStr);
  assert o.domain_errors == (if o.inputs.holdYears <= 0 then [REFUSAL_CODE] else []);
  assert o.downPayment == (if o.inputs.holdYears <= 0 then NOutNull else NVal(Round2(o.inputs.price * o.inputs.downPct / 100.0)));
  assert o.loanAmount == (if o.inputs.holdYears <= 0 then NOutNull else NVal(Round2(o.inputs.price - o.downPayment.v)));
  assert o.closingCosts == (if o.inputs.holdYears <= 0 then NOutNull else NVal(Round2(PctOf(o.inputs.price, o.inputs.closingPct))));
  assert o.cashAtClose == (if o.inputs.holdYears <= 0 then NOutNull else NVal(Round2(o.downPayment.v + o.closingCosts.v)));
  assert o.monthlyPayment == (
    if o.inputs.holdYears <= 0 then NOutNull
    else
      var i := o.inputs.annualRate / 100.0 / 12.0;
      var n := MinReal(o.inputs.termYears * 12.0, TERM_MAX_MONTHS);
      var nSteps := CeilNat(n);
      if o.loanAmount.v <= 0.0 then NVal(0.0)
      else if i == 0.0 then NVal(Round2(o.loanAmount.v / n))
      else if nSteps >= 1 && PowReal(1.0 + i, nSteps) != 1.0 then
        NVal(Round2(MonthlyRaw(o.loanAmount.v, o.inputs.annualRate, o.inputs.termYears)))
      else NVal(0.0)
  );
  assert o.totalInterest == (
    if o.inputs.holdYears <= 0 then NOutNull
    else if o.loanAmount.v <= 0.0 || o.inputs.price <= 0.0 then NVal(0.0)
    else
      var n := MinReal(o.inputs.termYears * 12.0, TERM_MAX_MONTHS);
      var m := MinReal((o.inputs.holdYears as real) * 12.0, n);
      NVal(Round2(Amortize(o.loanAmount.v, o.inputs.price, o.inputs.annualRate / 100.0 / 12.0, o.monthlyPayment.v, o.inputs.miRatePct, o.inputs.cMiDropLTVPct / 100.0, CeilNat(m)).totalInterestRaw))
  );
  assert o.totalPrincipal == (
    if o.inputs.holdYears <= 0 then NOutNull
    else if o.loanAmount.v <= 0.0 || o.inputs.price <= 0.0 then NVal(0.0)
    else
      var n := MinReal(o.inputs.termYears * 12.0, TERM_MAX_MONTHS);
      var m := MinReal((o.inputs.holdYears as real) * 12.0, n);
      NVal(Round2(Amortize(o.loanAmount.v, o.inputs.price, o.inputs.annualRate / 100.0 / 12.0, o.monthlyPayment.v, o.inputs.miRatePct, o.inputs.cMiDropLTVPct / 100.0, CeilNat(m)).totalPrincipalRaw))
  );
  assert o.totalMI == (
    if o.inputs.holdYears <= 0 then NOutNull
    else if o.loanAmount.v <= 0.0 || o.inputs.price <= 0.0 then NVal(0.0)
    else
      var n := MinReal(o.inputs.termYears * 12.0, TERM_MAX_MONTHS);
      var m := MinReal((o.inputs.holdYears as real) * 12.0, n);
      NVal(Round2(Amortize(o.loanAmount.v, o.inputs.price, o.inputs.annualRate / 100.0 / 12.0, o.monthlyPayment.v, o.inputs.miRatePct, o.inputs.cMiDropLTVPct / 100.0, CeilNat(m)).totalMIRaw))
  );
  assert o.totalPropertyTax == (
    if o.inputs.holdYears <= 0 then NOutNull
    else NVal(Round2(TaxSum(o.inputs.price, o.inputs.propertyTaxRate, o.inputs.taxGrowthPct, o.inputs.holdYears)))
  );
  assert o.totalInsurance == (
    if o.inputs.holdYears <= 0 then NOutNull
    else NVal(Round2(SumGrown(o.inputs.insuranceAnnual, o.inputs.inflationPct, o.inputs.holdYears)))
  );
  assert o.totalMaintenance == (
    if o.inputs.holdYears <= 0 then NOutNull
    else NVal(Round2(MaintSum(o.inputs.price, o.inputs.maintenancePct, o.inputs.inflationPct, o.inputs.holdYears)))
  );
  assert o.totalHOA == (
    if o.inputs.holdYears <= 0 then NOutNull
    else NVal(Round2(SumGrown(o.inputs.hoaMonthly * 12.0, o.inputs.inflationPct, o.inputs.holdYears)))
  );
  assert o.totalUtilities == (
    if o.inputs.holdYears <= 0 then NOutNull
    else NVal(Round2(SumGrown(o.inputs.extraUtilities, o.inputs.inflationPct, o.inputs.holdYears)))
  );
  assert o.deductibleBenefit == (
    if o.inputs.holdYears <= 0 then NOutNull
    else if o.inputs.cSaltCap.SCFinite? then
      NVal(Round2(DedFinite(o.totalInterest.v, o.totalPropertyTax.v, o.inputs.holdYears, o.inputs.marginalRatePct, o.inputs.cSaltCap.v)))
    else if o.inputs.cSaltCap.SCPosInf? then
      NVal(Round2(DedInf(o.totalInterest.v, o.totalPropertyTax.v, o.inputs.marginalRatePct)))
    else
      if o.inputs.marginalRatePct == 0.0 then NOutNaN else NOutNegInf
  );
  assert o.oppCost == (
    if o.inputs.holdYears <= 0 then NOutNull
    else NVal(Round2(OppAccum(o.cashAtClose.v, o.inputs.oppRatePct, o.inputs.holdYears).oppCostRaw))
  );
  assert o.homeValueAtExit == (
    if o.inputs.holdYears <= 0 then NOutNull
    else NVal(Round2(HomeRaw(o.inputs.price, o.inputs.appreciationPct, o.inputs.holdYears)))
  );
  assert o.sellingCosts == (
    if o.inputs.holdYears <= 0 then NOutNull
    else NVal(Round2(PctOf(o.homeValueAtExit.v, o.inputs.sellingPct)))
  );
  assert o.loanBalanceAtExit == (
    if o.inputs.holdYears <= 0 then NOutNull
    else
      var n := MinReal(o.inputs.termYears * 12.0, TERM_MAX_MONTHS);
      if (o.inputs.holdYears as real) * 12.0 > n then NVal(0.0)
      else if o.loanAmount.v <= 0.0 || o.inputs.price <= 0.0 then NVal(o.loanAmount.v)
      else
        var m := MinReal((o.inputs.holdYears as real) * 12.0, n);
        NVal(Amortize(o.loanAmount.v, o.inputs.price, o.inputs.annualRate / 100.0 / 12.0, o.monthlyPayment.v, o.inputs.miRatePct, o.inputs.cMiDropLTVPct / 100.0, CeilNat(m)).balance)
  );
  assert o.netSaleProceeds == (
    if o.inputs.holdYears <= 0 then NOutNull
    else NVal(Round2(o.homeValueAtExit.v - o.sellingCosts.v - o.loanBalanceAtExit.v))
  );
  assert o.equityFromPrincipal == (
    if o.inputs.holdYears <= 0 then NOutNull
    else NVal(Round2(o.totalPrincipal.v))
  );
  assert o.equityFromAppreciation == (
    if o.inputs.holdYears <= 0 then NOutNull
    else NVal(Round2(o.homeValueAtExit.v - o.inputs.price))
  );
  assert o.grossCost == (
    if o.inputs.holdYears <= 0 then NOutNull
    else match o.deductibleBenefit {
      case NVal(db) =>
        NVal(Round2(o.closingCosts.v + o.totalInterest.v + o.totalMI.v + o.totalPropertyTax.v + o.totalInsurance.v + o.totalMaintenance.v + o.totalHOA.v + o.totalUtilities.v + o.sellingCosts.v + o.oppCost.v - db))
      case NOutNaN => NOutNaN
      case _ => NOutPosInf
    }
  );
  assert o.netCost == (
    if o.inputs.holdYears <= 0 then NOutNull
    else match o.grossCost {
      case NVal(gc) => NVal(Round2(gc - o.equityFromAppreciation.v))
      case NOutNaN => NOutNaN
      case _ => NOutPosInf
    }
  );
  assert o.costPerMonth == (
    if o.inputs.holdYears <= 0 then NOutNull
    else match o.grossCost {
      case NVal(gc) => NVal(Round2(gc / ((o.inputs.holdYears * 12) as real)))
      case NOutNaN => NOutNaN
      case _ => NOutPosInf
    }
  );
  assert o.netCostPerMonth == (
    if o.inputs.holdYears <= 0 then NOutNull
    else match o.netCost {
      case NVal(nc) => NVal(Round2(nc / ((o.inputs.holdYears * 12) as real)))
      case NOutNaN => NOutNaN
      case _ => NOutPosInf
    }
  );
  assert o.breakEvenMonthlyRent == o.netCostPerMonth;
  assert o.shareBps == (
    if o.inputs.holdYears <= 0 then NoShareBps
    else match o.grossCost {
      case NVal(gc) =>
        var denom := MaxReal(gc, 0.01);
        SomeShareBps(ShareBps(
          IVal(RoundInt(o.closingCosts.v / denom * 10000.0)),
          IVal(RoundInt(o.totalInterest.v / denom * 10000.0)),
          IVal(RoundInt(o.totalMI.v / denom * 10000.0)),
          IVal(RoundInt(o.totalPropertyTax.v / denom * 10000.0)),
          IVal(RoundInt(o.totalInsurance.v / denom * 10000.0)),
          IVal(RoundInt(o.totalMaintenance.v / denom * 10000.0)),
          IVal(RoundInt(o.totalHOA.v / denom * 10000.0)),
          IVal(RoundInt(o.totalUtilities.v / denom * 10000.0)),
          IVal(RoundInt(o.sellingCosts.v / denom * 10000.0)),
          IVal(RoundInt(o.oppCost.v / denom * 10000.0)),
          IVal(RoundInt((-o.deductibleBenefit.v) / denom * 10000.0))
        ))
      case NOutNaN =>
        SomeShareBps(ShareBps(
          IOutNaN, IOutNaN, IOutNaN, IOutNaN, IOutNaN,
          IOutNaN, IOutNaN, IOutNaN, IOutNaN, IOutNaN, IOutNaN
        ))
      case _ =>
        SomeShareBps(ShareBps(
          IVal(0), IVal(0), IVal(0), IVal(0), IVal(0),
          IVal(0), IVal(0), IVal(0), IVal(0), IVal(0), IOutNaN
        ))
    }
  );
  assert o.negativeAppreciation == (if o.inputs.holdYears <= 0 then NoBool else SomeBool(o.inputs.appreciationPct < 0.0));
}

lemma WitnessRefusalAndClamps()
  ensures TruncReal(0.0) == 0
  ensures TruncReal(-0.9) == 0
  ensures NumOr(NMissing, MI_DROP_LTV_PCT_DEFAULT) == 80.0
  ensures NumOr(NWrongType, 20.0) == 20.0
  ensures ClampReal(60000000.0, 0.0, PRICE_MAX) == 50000000.0
  ensures ClampReal(-1000.0, 0.0, PRICE_MAX) == 0.0
  ensures ClampReal(25.0, 0.0, SELLING_PCT_MAX) == 20.0
{
  reveal TruncReal;
  assert (0.9).Floor == 0;
}

lemma WitnessOneYear()
  ensures Round2(450000.0 * 20.0 / 100.0) == 90000.0
  ensures Round2(450000.0 - 90000.0) == 360000.0
  ensures Round2(450000.0 * 2.5 / 100.0) == 11250.0
  ensures Round2(90000.0 + 11250.0) == 101250.0
  ensures Round2(SumGrown(450000.0 * 1.1 / 100.0, 2.0, 1)) == 4950.0
  ensures Round2(SumGrown(1800.0, 3.0, 1)) == 1800.0
  ensures Round2(SumGrown(450000.0 * 1.0 / 100.0, 3.0, 1)) == 4500.0
  ensures Round2(SumGrown(1200.0, 3.0, 1)) == 1200.0
  ensures Round2(OppAccum(101250.0, 5.0, 1).oppCostRaw) == 5062.5
  ensures Round2(450000.0 * PowReal(1.0 + 3.0 / 100.0, 1)) == 463500.0
  ensures Round2(463500.0 * 6.0 / 100.0) == 27810.0
  ensures Round2(463500.0 - 450000.0) == 13500.0
{
  reveal PowReal, SumGrown, OppAccum, Round2;
  assert PowReal(1.0 + 2.0 / 100.0, 0) == 1.0;
  assert PowReal(1.0 + 3.0 / 100.0, 0) == 1.0;
  assert PowReal(1.0 + 3.0 / 100.0, 1) == 1.03;
  assert SumGrown(4950.0, 2.0, 1) == 4950.0;
  assert SumGrown(1800.0, 3.0, 1) == 1800.0;
  assert SumGrown(4500.0, 3.0, 1) == 4500.0;
  assert SumGrown(1200.0, 3.0, 1) == 1200.0;
  assert OppAccum(101250.0, 5.0, 1) == OppState(5062.5, 106312.5);
  assert (90000.0 * 100.0 + 0.5).Floor == 9000000;
  assert (360000.0 * 100.0 + 0.5).Floor == 36000000;
  assert (11250.0 * 100.0 + 0.5).Floor == 1125000;
  assert (101250.0 * 100.0 + 0.5).Floor == 10125000;
  assert (4950.0 * 100.0 + 0.5).Floor == 495000;
  assert (1800.0 * 100.0 + 0.5).Floor == 180000;
  assert (4500.0 * 100.0 + 0.5).Floor == 450000;
  assert (1200.0 * 100.0 + 0.5).Floor == 120000;
  assert (5062.5 * 100.0 + 0.5).Floor == 506250;
  assert (463500.0 * 100.0 + 0.5).Floor == 46350000;
  assert (27810.0 * 100.0 + 0.5).Floor == 2781000;
  assert (13500.0 * 100.0 + 0.5).Floor == 1350000;
}

lemma WitnessTwoYearGrowth()
  ensures Round2(SumGrown(450000.0 * 1.1 / 100.0, 2.0, 2)) == 9999.0
  ensures Round2(SumGrown(1800.0, 3.0, 2)) == 3654.0
  ensures Round2(SumGrown(450000.0 * 1.0 / 100.0, 3.0, 2)) == 9135.0
  ensures Round2(SumGrown(1200.0, 3.0, 2)) == 2436.0
  ensures Round2(OppAccum(101250.0, 5.0, 2).oppCostRaw) == 10378.13
  ensures Round2(450000.0 * PowReal(1.0 + 3.0 / 100.0, 2)) == 477405.0
  ensures Round2(477405.0 * 6.0 / 100.0) == 28644.3
  ensures Round2(477405.0 - 450000.0) == 27405.0
{
  reveal PowReal, SumGrown, OppAccum, Round2;
  assert PowReal(1.0 + 2.0 / 100.0, 0) == 1.0;
  assert PowReal(1.0 + 2.0 / 100.0, 1) == 1.02;
  assert PowReal(1.0 + 3.0 / 100.0, 0) == 1.0;
  assert PowReal(1.0 + 3.0 / 100.0, 1) == 1.03;
  assert PowReal(1.0 + 3.0 / 100.0, 2) == 1.0609;
  assert SumGrown(4950.0, 2.0, 1) == 4950.0;
  assert SumGrown(4950.0, 2.0, 2) == 9999.0;
  assert SumGrown(1800.0, 3.0, 1) == 1800.0;
  assert SumGrown(1800.0, 3.0, 2) == 3654.0;
  assert SumGrown(4500.0, 3.0, 1) == 4500.0;
  assert SumGrown(4500.0, 3.0, 2) == 9135.0;
  assert SumGrown(1200.0, 3.0, 1) == 1200.0;
  assert SumGrown(1200.0, 3.0, 2) == 2436.0;
  assert OppAccum(101250.0, 5.0, 1) == OppState(5062.5, 106312.5);
  assert OppAccum(101250.0, 5.0, 2) == OppState(10378.125, 111628.125);
  assert (9999.0 * 100.0 + 0.5).Floor == 999900;
  assert (3654.0 * 100.0 + 0.5).Floor == 365400;
  assert (9135.0 * 100.0 + 0.5).Floor == 913500;
  assert (2436.0 * 100.0 + 0.5).Floor == 243600;
  assert (10378.125 * 100.0 + 0.5).Floor == 1037813;
  assert (477405.0 * 100.0 + 0.5).Floor == 47740500;
  assert (28644.3 * 100.0 + 0.5).Floor == 2864430;
  assert (27405.0 * 100.0 + 0.5).Floor == 2740500;
}

lemma WitnessMiThresholdMonthOne()
  ensures Round2(360000.0 / 360.0) == 1000.0
  ensures Amortize(360000.0, 450000.0, 0.0, 1000.0, 0.55, 80.0 / 100.0, 1) == AmortState(359000.0, 0.0, 1000.0, 0.0)
  ensures Amortize(360450.0, 450000.0, 6.5 / 100.0 / 12.0, 2278.29, 0.55, 80.0 / 100.0, 1) == AmortState(360124.1475, 1952.4375, 325.8525, 165.20625)
  ensures Round2(165.20625) == 165.21
{
  reveal Amortize, Round2;
  assert (1000.0 * 100.0 + 0.5).Floor == 100000;
  assert 359000.0 / 450000.0 <= 0.8;
  assert (6.5 / 100.0 / 12.0) * 1200.0 == 6.5;
  assert 1952.4375 * 1200.0 == 360450.0 * 6.5;
  assert 360450.0 * (6.5 / 100.0 / 12.0) == 1952.4375;
  assert 2278.29 - 1952.4375 == 325.8525;
  assert 360450.0 - 325.8525 == 360124.1475;
  assert 360124.1475 > 0.8 * 450000.0;
  assert 360124.1475 / 450000.0 > 0.8;
  assert 165.20625 * 1200.0 == 360450.0 * 0.55;
  assert 360450.0 * 0.55 / 100.0 / 12.0 == 165.20625;
  assert (165.20625 * 100.0 + 0.5).Floor == 16521;
}
