// art-758-hdhp-ppo-break-even: exact-rational Dafny model of compute().
// Compares an HDHP plan and a PPO plan: annual premium plus in-network cost
// sharing up to the out-of-pocket maximum, minus the HSA tax shield on
// contributions up to the coverage limit.
// Numeric inputs carry a tag: an exact finite rational, NaN, +Infinity,
// -Infinity or a non-number. Non-finite and non-number values are refused.
// Money must be finite and non-negative; percentages must be finite and in
// [0, 100]. The break-even spend is the first $50 grid point in [0, 20000]
// at which the HDHP total is less than or equal to the PPO total.
// The comparison table holds the fixed key spend levels plus the expected
// spend, with duplicate spends removed and sorted ascending.
// Totals are exact, unrounded dollar amounts.

const SCOPE_NOTE: seq<char> := "Plan-cost model only: premium + in-network cost sharing to the OOP maximum, minus the HSA tax shield on contributions up to the coverage limit. No FSA/HRA interactions, no out-of-network or balance-billing, no prescription-tier carve-outs, no premium tax credits, no state-specific HSA deduction rules, and no investment growth on HSA balances. The HSA catch-up contribution for age 55+ is not applied (the source page does not apply it). Totals are the source page's own dollar arithmetic, unrounded; display rounds to cents."
const REFUSED_BAD_AS_OF: seq<char> := "REFUSED_BAD_AS_OF"
const REFUSED_UNSUPPORTED_PLAN_YEAR: seq<char> := "REFUSED_UNSUPPORTED_PLAN_YEAR"
const REFUSED_BAD_COVERAGE: seq<char> := "REFUSED_BAD_COVERAGE"
const REFUSED_BAD_MONEY: seq<char> := "REFUSED_BAD_MONEY"
const REFUSED_BAD_COINSURANCE: seq<char> := "REFUSED_BAD_COINSURANCE"
const REFUSED_BAD_TAX_RATE: seq<char> := "REFUSED_BAD_TAX_RATE"
const REFUSED_BAD_SPEND: seq<char> := "REFUSED_BAD_SPEND"
const TEXT_BAD_AS_OF: seq<char> := "as_of must be a real calendar date as a YYYY-MM-DD string; the node never reads a clock"
const TEXT_BAD_COVERAGE: seq<char> := "coverage must be 'individual' or 'family'"
const TEXT_BAD_COINSURANCE: seq<char> := "coinsurance percentages must be finite numbers in [0, 100]"
const TEXT_BAD_TAX_RATE: seq<char> := "marginal_tax_rate_pct must be a finite number in [0, 100]"
const TEXT_BAD_SPEND: seq<char> := "expected_annual_spend must be a finite non-negative number of USD dollars"
const WIN_HDHP: seq<char> := "HDHP"
const WIN_PPO: seq<char> := "PPO"
const REC_ALL: seq<char> := "PPO_ALL_LEVELS"
const REC_LIKELY: seq<char> := "PPO_LIKELY"
const REC_BETTER: seq<char> := "HDHP_BETTER"

datatype Num = Fin(r: real) | NNan | NInf | NNegInf | NNonNum
datatype MaybeInt = NoInt | SomeInt(i: int)
datatype MaybeReal = NoReal | SomeReal(r: real)
datatype MaybeText = NoText | SomeText(t: seq<char>)
datatype TableRow = TableRow(spend: real, hdhpTotal: real, ppoTotal: real, hdhpSaves: real)
datatype DomainErr = DomainErr(code: seq<char>, text: seq<char>)
datatype In = In(
  asOf: MaybeText, cov: MaybeText,
  hpm: Num, hdd: Num, hom: Num, ppm: Num, pdd: Num, pom: Num,
  emp: Num, add: Num, hc: Num, pc: Num, tax: Num, spend: Num
)
datatype Out = Out(
  asOfOut: MaybeText,
  covOut: MaybeText,
  breakEven: MaybeInt,
  hdhpAt: MaybeReal,
  ppoAt: MaybeReal,
  winner: MaybeText,
  savings: MaybeReal,
  hsaApplied: MaybeReal,
  hsaShield: MaybeReal,
  table: seq<TableRow>,
  recommendation: MaybeText,
  refusals: seq<DomainErr>,
  refusalReason: MaybeText,
  domainErrors: seq<DomainErr>,
  scopeNote: seq<char>
)

function YearTail(): seq<char>
{
  " has no HSA limit table; supported plan years: 2026, 2027"
}

function YearMsg(y4: seq<char>): seq<char>
{
  "as_of year " + y4 + YearTail()
}

function IsDigit(c: char): bool
{
  c >= '0' && c <= '9'
}

// Digit value at index i, or -1 when the index is outside the string.
function DigAt(s: seq<char>, i: int): int
{
  if 0 <= i && i < |s| then (s[i] as int) - 48 else -1
}

function YearOf(s: seq<char>): int
{
  1000 * DigAt(s, 0) + 100 * DigAt(s, 1) + 10 * DigAt(s, 2) + DigAt(s, 3)
}

function MonOf(s: seq<char>): int
{
  10 * DigAt(s, 5) + DigAt(s, 6)
}

function DayOf(s: seq<char>): int
{
  10 * DigAt(s, 8) + DigAt(s, 9)
}

function IsLeap(y: int): bool
{
  (y % 4 == 0 && y % 100 != 0) || y % 400 == 0
}

function DaysInMonth(y: int, m: int): int
{
  if m == 2 then (if IsLeap(y) then 29 else 28)
  else if m == 4 || m == 6 || m == 9 || m == 11 then 30
  else 31
}

function IsIsoDate(s: seq<char>): bool
{
  if |s| != 10 then false
  else if s[4] != '-' || s[7] != '-' then false
  else if !(IsDigit(s[0]) && IsDigit(s[1]) && IsDigit(s[2]) && IsDigit(s[3]) && IsDigit(s[5]) && IsDigit(s[6]) && IsDigit(s[8]) && IsDigit(s[9])) then false
  else
    var y := YearOf(s);
    var m := MonOf(s);
    var d := DayOf(s);
    m >= 1 && m <= 12 && d >= 1 && d <= DaysInMonth(y, m)
}

function HasIso(m: MaybeText): bool
{
  match m
  case NoText => false
  case SomeText(t) => IsIsoDate(t)
}

function TextOf(m: MaybeText): seq<char>
{
  match m
  case NoText => ""
  case SomeText(t) => t
}

function First4(s: seq<char>): seq<char>
{
  if |s| >= 4 then s[0..4] else s
}

function YearSupported(y: int): bool
{
  y == 2026 || y == 2027
}

function CovOk(m: MaybeText): bool
{
  match m
  case NoText => false
  case SomeText(t) => t == "individual" || t == "family"
}

function IsMoney(n: Num): bool
{
  n.Fin? && n.r >= 0.0
}

function IsPercent(n: Num): bool
{
  n.Fin? && n.r >= 0.0 && n.r <= 100.0
}

// The validated numeric value; only used when the input passed validation.
function Val(n: Num): real
{
  match n
  case Fin(r) => r
  case _ => 0.0
}

function MinR(a: real, b: real): real { if a < b then a else b }
function MaxR(a: real, b: real): real { if a > b then a else b }
function AbsR(v: real): real { if v < 0.0 then -v else v }

// First failing validation rule, in the tool's precedence order; empty when valid.
function RefuseCode(p: In): seq<char>
{
  if !HasIso(p.asOf) then REFUSED_BAD_AS_OF
  else if !YearSupported(YearOf(TextOf(p.asOf))) then REFUSED_UNSUPPORTED_PLAN_YEAR
  else if !CovOk(p.cov) then REFUSED_BAD_COVERAGE
  else if !IsMoney(p.hpm) then REFUSED_BAD_MONEY
  else if !IsMoney(p.hdd) then REFUSED_BAD_MONEY
  else if !IsMoney(p.hom) then REFUSED_BAD_MONEY
  else if !IsMoney(p.ppm) then REFUSED_BAD_MONEY
  else if !IsMoney(p.pdd) then REFUSED_BAD_MONEY
  else if !IsMoney(p.pom) then REFUSED_BAD_MONEY
  else if !IsMoney(p.emp) then REFUSED_BAD_MONEY
  else if !IsMoney(p.add) then REFUSED_BAD_MONEY
  else if !(IsPercent(p.hc) && IsPercent(p.pc)) then REFUSED_BAD_COINSURANCE
  else if !IsPercent(p.tax) then REFUSED_BAD_TAX_RATE
  else if !IsMoney(p.spend) then REFUSED_BAD_SPEND
  else ""
}

// Message of the first failing validation rule, in the same precedence order.
function RefuseText(p: In): seq<char>
{
  if !HasIso(p.asOf) then TEXT_BAD_AS_OF
  else if !YearSupported(YearOf(TextOf(p.asOf))) then YearMsg(First4(TextOf(p.asOf)))
  else if !CovOk(p.cov) then TEXT_BAD_COVERAGE
  else if !IsMoney(p.hpm) then "policy_parameters.hdhp_premium_monthly must be a finite non-negative number of USD dollars"
  else if !IsMoney(p.hdd) then "policy_parameters.hdhp_deductible must be a finite non-negative number of USD dollars"
  else if !IsMoney(p.hom) then "policy_parameters.hdhp_oop_max must be a finite non-negative number of USD dollars"
  else if !IsMoney(p.ppm) then "policy_parameters.ppo_premium_monthly must be a finite non-negative number of USD dollars"
  else if !IsMoney(p.pdd) then "policy_parameters.ppo_deductible must be a finite non-negative number of USD dollars"
  else if !IsMoney(p.pom) then "policy_parameters.ppo_oop_max must be a finite non-negative number of USD dollars"
  else if !IsMoney(p.emp) then "policy_parameters.employer_hsa must be a finite non-negative number of USD dollars"
  else if !IsMoney(p.add) then "policy_parameters.additional_hsa must be a finite non-negative number of USD dollars"
  else if !(IsPercent(p.hc) && IsPercent(p.pc)) then TEXT_BAD_COINSURANCE
  else if !IsPercent(p.tax) then TEXT_BAD_TAX_RATE
  else if !IsMoney(p.spend) then TEXT_BAD_SPEND
  else ""
}

// HSA contribution limit for the plan year and coverage class.
function HsaLimitOf(p: In): real
{
  var y := YearOf(TextOf(p.asOf));
  var cov := TextOf(p.cov);
  if y == 2026 then
    (if cov == "individual" then 4400.0 else 8750.0)
  else
    (if cov == "individual" then 4500.0 else 9000.0)
}

function HsaApplied(p: In): real
{
  MinR(Val(p.emp) + Val(p.add), HsaLimitOf(p))
}

function HsaShield(p: In): real
{
  HsaApplied(p) * (Val(p.tax) / 100.0)
}

// In-network cost sharing for one plan at a spend level.
function PlanOOP(spend: real, ded: real, coin: real, oopMax: real): real
{
  var aboveDed := MaxR(0.0, spend - ded);
  var coinsAmt := MinR(aboveDed * coin / 100.0, oopMax - ded);
  var oop := MinR(spend, ded) + MaxR(0.0, coinsAmt);
  MinR(oop, oopMax)
}

function HdhpTotal(s: real, p: In): real
{
  Val(p.hpm) * 12.0 + PlanOOP(s, Val(p.hdd), Val(p.hc), Val(p.hom)) - HsaShield(p)
}

function PpoTotal(s: real, p: In): real
{
  Val(p.ppm) * 12.0 + PlanOOP(s, Val(p.pdd), Val(p.pc), Val(p.pom))
}

// First $50 grid point in [0, 20000] where HDHP total <= PPO total.
function SearchBE(s: int, p: In): MaybeInt
  requires s <= 20050
  decreases 20050 - s
{
  if s > 20000 then NoInt
  else if HdhpTotal(s as real, p) <= PpoTotal(s as real, p) then SomeInt(s)
  else SearchBE(s + 50, p)
}

function WinnerFor(h: real, q: real): seq<char>
{
  if h < q then WIN_HDHP else WIN_PPO
}

function SavingsFor(h: real, q: real): real
{
  AbsR(h - q)
}

function RecFor(be: MaybeInt, e: real): seq<char>
{
  match be
  case NoInt => REC_ALL
  case SomeInt(b) => if e < (b as real) then REC_LIKELY else REC_BETTER
}

// Sorted unique spend levels: the fixed key levels plus the expected spend.
function SpendsFor(e: real): seq<real>
{
  if e <= 0.0 then [0.0, 1500.0, 3000.0, 5000.0, 10000.0, 15000.0, 20000.0]
  else if e < 1500.0 then [0.0, e, 1500.0, 3000.0, 5000.0, 10000.0, 15000.0, 20000.0]
  else if e == 1500.0 then [0.0, 1500.0, 3000.0, 5000.0, 10000.0, 15000.0, 20000.0]
  else if e < 3000.0 then [0.0, 1500.0, e, 3000.0, 5000.0, 10000.0, 15000.0, 20000.0]
  else if e == 3000.0 then [0.0, 1500.0, 3000.0, 5000.0, 10000.0, 15000.0, 20000.0]
  else if e < 5000.0 then [0.0, 1500.0, 3000.0, e, 5000.0, 10000.0, 15000.0, 20000.0]
  else if e == 5000.0 then [0.0, 1500.0, 3000.0, 5000.0, 10000.0, 15000.0, 20000.0]
  else if e < 10000.0 then [0.0, 1500.0, 3000.0, 5000.0, e, 10000.0, 15000.0, 20000.0]
  else if e == 10000.0 then [0.0, 1500.0, 3000.0, 5000.0, 10000.0, 15000.0, 20000.0]
  else if e < 15000.0 then [0.0, 1500.0, 3000.0, 5000.0, 10000.0, e, 15000.0, 20000.0]
  else if e == 15000.0 then [0.0, 1500.0, 3000.0, 5000.0, 10000.0, 15000.0, 20000.0]
  else if e < 20000.0 then [0.0, 1500.0, 3000.0, 5000.0, 10000.0, 15000.0, e, 20000.0]
  else if e == 20000.0 then [0.0, 1500.0, 3000.0, 5000.0, 10000.0, 15000.0, 20000.0]
  else [0.0, 1500.0, 3000.0, 5000.0, 10000.0, 15000.0, 20000.0, e]
}

function MakeTable(xs: seq<real>, p: In): seq<TableRow>
  decreases |xs|
{
  if |xs| == 0 then []
  else
    var s := xs[0];
    var h := HdhpTotal(s, p);
    var q := PpoTotal(s, p);
    [TableRow(s, h, q, q - h)] + MakeTable(xs[1..], p)
}

lemma MakeTableLen(xs: seq<real>, p: In)
  ensures |MakeTable(xs, p)| == |xs|
  decreases |xs|
{
  if |xs| > 0 {
    MakeTableLen(xs[1..], p);
  }
}


function ComputeOut(p: In): Out
{
  var code := RefuseCode(p);
  if code != "" then
    Out(NoText, NoText, NoInt, NoReal, NoReal, NoText, NoReal, NoReal, NoReal, [], NoText, [], SomeText(code), [DomainErr(code, RefuseText(p))], SCOPE_NOTE)
  else
    var e := Val(p.spend);
    var h := HdhpTotal(e, p);
    var q := PpoTotal(e, p);
    var be := SearchBE(0, p);
    Out(
      p.asOf, p.cov,
      be,
      SomeReal(h),
      SomeReal(q),
      SomeText(WinnerFor(h, q)),
      SomeReal(SavingsFor(h, q)),
      SomeReal(HsaApplied(p)),
      SomeReal(HsaShield(p)),
      MakeTable(SpendsFor(e), p),
      SomeText(RecFor(be, e)),
      [],
      NoText,
      [],
      SCOPE_NOTE
    )
}

function IndIn(
  ao: MaybeText, cv: MaybeText, hpm: real, hdd: real, hom: real, ppm: real, pdd: real, pom: real,
  emp: real, add: real, hc: real, pc: real, tax: real, sp: real
): In
{
  In(ao, cv, Fin(hpm), Fin(hdd), Fin(hom), Fin(ppm), Fin(pdd), Fin(pom), Fin(emp), Fin(add), Fin(hc), Fin(pc), Fin(tax), Fin(sp))
}

// Example 1: individual plan with employer 500 and additional 1500 at a 22% rate.
// The shield is 2000 * 0.22 = 440 and the annual HDHP premium is 180 * 12 = 2160.
// With spend 2000 the PPO OOP is 500 + 20% of 1500 = 800, so 5360; the HDHP
// OOP is 2000, so 2160 + 2000 - 440 = 3720, and the HDHP wins with a 1640 saving.
lemma WitnessIndividualDefaults()
{
  var p := IndIn(SomeText("2026-10-13"), SomeText("individual"), 180.0, 2800.0, 7000.0, 380.0, 500.0, 5000.0, 500.0, 1500.0, 20.0, 20.0, 22.0, 2000.0);
  assert RefuseCode(p) == "";
  assert HsaLimitOf(p) == 4400.0;
  assert HsaApplied(p) == 2000.0;
  assert HsaShield(p) == 440.0;
  assert HdhpTotal(2000.0, p) == 3720.0;
  assert PpoTotal(2000.0, p) == 5360.0;
  assert WinnerFor(3720.0, 5360.0) == "HDHP";
  assert SavingsFor(3720.0, 5360.0) == 1640.0;
  assert SearchBE(0, p) == SomeInt(0);
  assert RecFor(SearchBE(0, p), 2000.0) == "HDHP_BETTER";
}

// Example 2: family plan with contributions 5000 below the 8750 cap and a 24%
// rate; the shield is 1200. At spend 12000 the HDHP OOP is 3000 + 20% of 9000
// = 4800, so the HDHP total is 2880 + 4800 - 1200 = 6480. The PPO OOP is
// 750 + 20% of 11250 = 3000, so the PPO total is 6240 + 3000 = 9240.
lemma WitnessFamilyCap()
{
  var p := IndIn(SomeText("2026-10-13"), SomeText("family"), 240.0, 3000.0, 8000.0, 520.0, 750.0, 6000.0, 1000.0, 4000.0, 20.0, 20.0, 24.0, 12000.0);
  assert RefuseCode(p) == "";
  assert HsaLimitOf(p) == 8750.0;
  assert HsaApplied(p) == 5000.0;
  assert HsaShield(p) == 1200.0;
  assert PlanOOP(12000.0, 3000.0, 20.0, 8000.0) == 4800.0;
  assert HdhpTotal(12000.0, p) == 6480.0;
  assert PlanOOP(12000.0, 750.0, 20.0, 6000.0) == 3000.0;
  assert PpoTotal(12000.0, p) == 9240.0;
}

// Example 3: break-even grid behavior. A plan whose HDHP total stays 1224 while
// the PPO total is 1200 + spend (zero deductibles, zero HDHP coinsurance) is
// above PPO at spend 0 and below at spend 50, so the first grid point is 50.
lemma WitnessBreakEvenGrid()
{
  assert SearchBE(0, IndIn(SomeText("2026-10-13"), SomeText("individual"), 102.0, 0.0, 5000.0, 100.0, 0.0, 5000.0, 0.0, 0.0, 0.0, 100.0, 22.0, 2000.0)) == SomeInt(50);
}

// Example 4: ties and recommendation boundaries. Equal plan totals make the PPO
// the winner (strict comparison) while break-even uses <=, and a spend just below
// break-even recommends PPO_LIKELY.
lemma WitnessTieAndRecommendation()
{
  assert WinnerFor(4600.0, 4600.0) == "PPO";
  assert SavingsFor(4600.0, 4600.0) == 0.0;
  assert RecFor(SomeInt(13200), 13200.0) == "HDHP_BETTER";
  assert RecFor(SomeInt(13200), 13150.0) == "PPO_LIKELY";
  assert RecFor(NoInt, 3000.0) == "PPO_ALL_LEVELS";
  assert SpendsFor(2000.0) == [0.0, 1500.0, 2000.0, 3000.0, 5000.0, 10000.0, 15000.0, 20000.0];
  assert SpendsFor(1500.0) == [0.0, 1500.0, 3000.0, 5000.0, 10000.0, 15000.0, 20000.0];
  assert SpendsFor(25000.0) == [0.0, 1500.0, 3000.0, 5000.0, 10000.0, 15000.0, 20000.0, 25000.0];
}

// Example 5: validation rules and refusal messages, including calendar checks.
lemma WitnessValidation()
{
  var good := IndIn(SomeText("2026-10-13"), SomeText("individual"), 180.0, 2800.0, 7000.0, 380.0, 500.0, 5000.0, 500.0, 1500.0, 20.0, 20.0, 22.0, 2000.0);
  assert IsIsoDate("2026-10-13");
  assert !IsIsoDate("2026-02-30");
  assert IsIsoDate("2024-02-29");
  assert !IsIsoDate("2025-02-29");
  assert RefuseCode(IndIn(SomeText("2026-02-30"), SomeText("individual"), 180.0, 2800.0, 7000.0, 380.0, 500.0, 5000.0, 500.0, 1500.0, 20.0, 20.0, 22.0, 2000.0)) == "REFUSED_BAD_AS_OF";
  assert RefuseCode(IndIn(SomeText("2028-01-01"), SomeText("individual"), 180.0, 2800.0, 7000.0, 380.0, 500.0, 5000.0, 500.0, 1500.0, 20.0, 20.0, 22.0, 2000.0)) == "REFUSED_UNSUPPORTED_PLAN_YEAR";
  assert First4("2028-01-01") == "2028";
  assert ("as_of year " + "2028") == "as_of year 2028";
  assert YearMsg("2028") == "as_of year 2028" + YearTail();
  assert YearTail() == " has no HSA limit table; supported plan years: 2026, 2027";
  assert RefuseText(IndIn(SomeText("2028-01-01"), SomeText("individual"), 180.0, 2800.0, 7000.0, 380.0, 500.0, 5000.0, 500.0, 1500.0, 20.0, 20.0, 22.0, 2000.0)) == YearMsg("2028");
  assert RefuseCode(IndIn(SomeText("2026-10-13"), SomeText("family+"), 180.0, 2800.0, 7000.0, 380.0, 500.0, 5000.0, 500.0, 1500.0, 20.0, 20.0, 22.0, 2000.0)) == "REFUSED_BAD_COVERAGE";
  assert RefuseCode(IndIn(SomeText("2026-10-13"), SomeText("individual"), 180.0, -1.0, 7000.0, 380.0, 500.0, 5000.0, 500.0, 1500.0, 20.0, 20.0, 22.0, 2000.0)) == "REFUSED_BAD_MONEY";
  assert RefuseText(IndIn(SomeText("2026-10-13"), SomeText("individual"), 180.0, -1.0, 7000.0, 380.0, 500.0, 5000.0, 500.0, 1500.0, 20.0, 20.0, 22.0, 2000.0)) == "policy_parameters.hdhp_deductible must be a finite non-negative number of USD dollars";
  assert RefuseCode(IndIn(SomeText("2026-10-13"), SomeText("individual"), 180.0, 2800.0, 7000.0, 380.0, 500.0, 5000.0, 500.0, 1500.0, 20.0, 20.0, 140.0, 2000.0)) == "REFUSED_BAD_TAX_RATE";
  var bad := In(SomeText("2026-10-13"), SomeText("individual"), Fin(180.0), Fin(2800.0), Fin(7000.0), Fin(380.0), Fin(500.0), Fin(5000.0), Fin(500.0), Fin(1500.0), Fin(20.0), Fin(20.0), Fin(22.0), NNonNum);
  assert RefuseCode(bad) == "REFUSED_BAD_SPEND";
  var nanTax := In(SomeText("2026-10-13"), SomeText("individual"), Fin(180.0), Fin(2800.0), Fin(7000.0), Fin(380.0), Fin(500.0), Fin(5000.0), Fin(500.0), Fin(1500.0), Fin(20.0), Fin(20.0), NNan, Fin(2000.0));
  assert RefuseCode(nanTax) == "REFUSED_BAD_TAX_RATE";
  assert RefuseCode(good) == "";
}

// Example 6: plan-year limits and cost sharing. The 2027 family limit is
// 9000, the 2026 family limit is 8750 and the 2027 individual limit is 4500.
lemma WitnessLimitsAndOOP()
{
  var p26f := IndIn(SomeText("2026-12-31"), SomeText("family"), 240.0, 3000.0, 8000.0, 520.0, 750.0, 6000.0, 5000.0, 5000.0, 20.0, 20.0, 22.0, 2000.0);
  assert HsaLimitOf(p26f) == 8750.0;
  assert HsaApplied(p26f) == 8750.0;
  assert HsaShield(p26f) == 1925.0;
  var p27f := IndIn(SomeText("2027-12-31"), SomeText("family"), 240.0, 3000.0, 8000.0, 520.0, 750.0, 6000.0, 5000.0, 5000.0, 20.0, 20.0, 22.0, 2000.0);
  assert RefuseCode(p27f) == "";
  assert HsaLimitOf(p27f) == 9000.0;
  assert HsaApplied(p27f) == 9000.0;
  assert HsaShield(p27f) == 1980.0;
  var p27i := IndIn(SomeText("2027-01-01"), SomeText("individual"), 180.0, 2800.0, 7000.0, 380.0, 500.0, 5000.0, 500.0, 1500.0, 20.0, 20.0, 22.0, 2000.0);
  assert HsaLimitOf(p27i) == 4500.0;
  var p26i := IndIn(SomeText("2026-01-01"), SomeText("individual"), 180.0, 2800.0, 7000.0, 380.0, 500.0, 5000.0, 500.0, 1500.0, 20.0, 20.0, 22.0, 2000.0);
  assert HsaLimitOf(p26i) == 4400.0;
  assert PlanOOP(1000.0, 5000.0, 20.0, 3000.0) == 1000.0;
  var pTie := IndIn(SomeText("2026-10-13"), SomeText("individual"), 300.0, 500.0, 5000.0, 300.0, 500.0, 5000.0, 0.0, 0.0, 20.0, 20.0, 24.0, 3000.0);
  assert SearchBE(0, pTie) == SomeInt(0);
  assert RecFor(NoInt, 3000.0) == "PPO_ALL_LEVELS";
}

// Example 7: the table spend brackets and row totals for the default plan.
lemma WitnessSpendBracketsAndTable()
{
  assert SpendsFor(0.0) == [0.0, 1500.0, 3000.0, 5000.0, 10000.0, 15000.0, 20000.0];
  assert SpendsFor(1000.0) == [0.0, 1000.0, 1500.0, 3000.0, 5000.0, 10000.0, 15000.0, 20000.0];
  assert SpendsFor(2000.0) == [0.0, 1500.0, 2000.0, 3000.0, 5000.0, 10000.0, 15000.0, 20000.0];
  assert SpendsFor(4000.0) == [0.0, 1500.0, 3000.0, 4000.0, 5000.0, 10000.0, 15000.0, 20000.0];
  assert SpendsFor(7500.0) == [0.0, 1500.0, 3000.0, 5000.0, 7500.0, 10000.0, 15000.0, 20000.0];
  assert SpendsFor(12000.0) == [0.0, 1500.0, 3000.0, 5000.0, 10000.0, 12000.0, 15000.0, 20000.0];
  assert SpendsFor(17000.0) == [0.0, 1500.0, 3000.0, 5000.0, 10000.0, 15000.0, 17000.0, 20000.0];
  assert SpendsFor(1500.0) == [0.0, 1500.0, 3000.0, 5000.0, 10000.0, 15000.0, 20000.0];
  assert SpendsFor(3000.0) == [0.0, 1500.0, 3000.0, 5000.0, 10000.0, 15000.0, 20000.0];
  assert SpendsFor(5000.0) == [0.0, 1500.0, 3000.0, 5000.0, 10000.0, 15000.0, 20000.0];
  assert SpendsFor(10000.0) == [0.0, 1500.0, 3000.0, 5000.0, 10000.0, 15000.0, 20000.0];
  assert SpendsFor(20000.0) == [0.0, 1500.0, 3000.0, 5000.0, 10000.0, 15000.0, 20000.0];
  assert SpendsFor(25000.0) == [0.0, 1500.0, 3000.0, 5000.0, 10000.0, 15000.0, 20000.0, 25000.0];
}

// Example 8: table row values for the default plan: at spend 0 HDHP total is
// 1720 and PPO total is 4560 (saving 2840); at 1500 they are 3220 and 5260.
lemma WitnessMakeTableRow()
{
  var p := IndIn(SomeText("2026-10-13"), SomeText("individual"), 180.0, 2800.0, 7000.0, 380.0, 500.0, 5000.0, 500.0, 1500.0, 20.0, 20.0, 22.0, 2000.0);
  assert HdhpTotal(0.0, p) == 1720.0;
  assert PpoTotal(0.0, p) == 4560.0;
  assert PpoTotal(0.0, p) - HdhpTotal(0.0, p) == 2840.0;
  assert HdhpTotal(1500.0, p) == 3220.0;
  assert PpoTotal(1500.0, p) == 5260.0;
  assert PpoTotal(1500.0, p) - HdhpTotal(1500.0, p) == 2040.0;
}

// Example 7: precedence and messages of validation, calendar checks and the
// coinsurance refusal path.
lemma WitnessValidationOrder()
{
  var badDate := IndIn(SomeText("2026-02-30"), SomeText("bad"), 180.0, 2800.0, 7000.0, 380.0, 500.0, 5000.0, 500.0, 1500.0, 20.0, 20.0, 22.0, 2000.0);
  assert RefuseCode(badDate) == "REFUSED_BAD_AS_OF";
  var badYear := IndIn(SomeText("2028-01-01"), SomeText("bad"), 180.0, 2800.0, 7000.0, 380.0, 500.0, 5000.0, 500.0, 1500.0, 20.0, 20.0, 22.0, 2000.0);
  assert RefuseCode(badYear) == "REFUSED_UNSUPPORTED_PLAN_YEAR";
  var badCov := IndIn(SomeText("2026-10-13"), SomeText("bad"), 180.0, -1.0, 7000.0, 380.0, 500.0, 5000.0, 500.0, 1500.0, 20.0, 20.0, 22.0, 2000.0);
  assert RefuseCode(badCov) == "REFUSED_BAD_COVERAGE";
  var badHpm := IndIn(SomeText("2026-10-13"), SomeText("individual"), -1.0, -1.0, 7000.0, 380.0, 500.0, 5000.0, 500.0, 1500.0, 20.0, 20.0, 22.0, 2000.0);
  assert RefuseCode(badHpm) == "REFUSED_BAD_MONEY";
  assert RefuseText(badHpm) == "policy_parameters.hdhp_premium_monthly must be a finite non-negative number of USD dollars";
  var badCoin := IndIn(SomeText("2026-10-13"), SomeText("individual"), 180.0, 2800.0, 7000.0, 380.0, 500.0, 5000.0, 500.0, 1500.0, 101.0, 20.0, 22.0, 2000.0);
  assert RefuseCode(badCoin) == "REFUSED_BAD_COINSURANCE";
  assert RefuseText(badCoin) == "coinsurance percentages must be finite numbers in [0, 100]";
  var badCoin2 := IndIn(SomeText("2026-10-13"), SomeText("individual"), 180.0, 2800.0, 7000.0, 380.0, 500.0, 5000.0, 500.0, 1500.0, 20.0, 101.0, 22.0, 2000.0);
  assert RefuseCode(badCoin2) == "REFUSED_BAD_COINSURANCE";
  var badTax := In(SomeText("2026-10-13"), SomeText("individual"), Fin(180.0), Fin(2800.0), Fin(7000.0), Fin(380.0), Fin(500.0), Fin(5000.0), Fin(500.0), Fin(1500.0), Fin(20.0), Fin(20.0), NNonNum, Fin(2000.0));
  assert RefuseCode(badTax) == "REFUSED_BAD_TAX_RATE";
  assert RefuseText(badTax) == "marginal_tax_rate_pct must be a finite number in [0, 100]";
  var badSpend := In(SomeText("2026-10-13"), SomeText("individual"), Fin(180.0), Fin(2800.0), Fin(7000.0), Fin(380.0), Fin(500.0), Fin(5000.0), Fin(500.0), Fin(1500.0), Fin(20.0), Fin(20.0), Fin(22.0), NNan);
  assert RefuseCode(badSpend) == "REFUSED_BAD_SPEND";
  assert RefuseText(badSpend) == "expected_annual_spend must be a finite non-negative number of USD dollars";
  assert IsIsoDate("2026-01-01") && IsIsoDate("2026-12-31") && IsIsoDate("2027-01-01");
  assert !IsIsoDate("2026-13-01") && !IsIsoDate("2026-00-10") && !IsIsoDate("2026-04-31") && IsIsoDate("2026-04-30");
  assert !IsIsoDate("2026-10-1") && !IsIsoDate("2026-1-01") && !IsIsoDate("20261013") && !IsIsoDate("2026/10/13");
}

method TwinCompute(p: In) returns (o: Out)
  // Both identity fields are null on a refusal and echoed otherwise.
  ensures o.asOfOut == (if RefuseCode(p) == "" then p.asOf else NoText)
  // Coverage is null on a refusal and echoed otherwise.
  ensures o.covOut == (if RefuseCode(p) == "" then p.cov else NoText)
  // Break-even: null on a refusal; otherwise the first $50 grid point in [0, 20000] with HDHP total <= PPO total, or null when none.
  ensures o.breakEven == (if RefuseCode(p) == "" then SearchBE(0, p) else NoInt)
  // HDHP total at expected spend: null on a refusal; otherwise 12 * monthly premium + plan OOP - HSA shield.
  ensures o.hdhpAt == (if RefuseCode(p) == "" then SomeReal(HdhpTotal(Val(p.spend), p)) else NoReal)
  // PPO total at expected spend: null on a refusal; otherwise 12 * monthly premium + plan OOP.
  ensures o.ppoAt == (if RefuseCode(p) == "" then SomeReal(PpoTotal(Val(p.spend), p)) else NoReal)
  // Winner is null on a refusal; otherwise HDHP only when the HDHP total is strictly less than the PPO total, else PPO.
  ensures o.winner == (if RefuseCode(p) == "" then SomeText((if HdhpTotal(Val(p.spend), p) < PpoTotal(Val(p.spend), p) then WIN_HDHP else WIN_PPO)) else NoText)
  // Savings is null on a refusal; otherwise the absolute difference of the two totals at expected spend.
  ensures o.savings == (if RefuseCode(p) == "" then SomeReal(AbsR(HdhpTotal(Val(p.spend), p) - PpoTotal(Val(p.spend), p))) else NoReal)
  // HSA amount applied is null on a refusal; otherwise employer + additional contributions capped at the coverage limit.
  ensures o.hsaApplied == (if RefuseCode(p) == "" then SomeReal(MinR(Val(p.emp) + Val(p.add), HsaLimitOf(p))) else NoReal)
  // HSA tax shield is null on a refusal; otherwise applied contributions times the marginal rate fraction.
  ensures o.hsaShield == (if RefuseCode(p) == "" then SomeReal(HsaApplied(p) * (Val(p.tax) / 100.0)) else NoReal)
  // Comparison table: empty on a refusal; otherwise one row per sorted unique key level plus expected spend, in ascending order, each row giving both totals and PPO minus HDHP.
  ensures o.table == (if RefuseCode(p) == "" then MakeTable(SpendsFor(Val(p.spend)), p) else [])
  // Table length equals the number of sorted unique spend levels (0 on a refusal).
  ensures |o.table| == (if RefuseCode(p) == "" then |SpendsFor(Val(p.spend))| else 0)
  // Recommendation: null on a refusal; PPO_ALL_LEVELS with no grid break-even, PPO_LIKELY when expected spend is below break-even, else HDHP_BETTER.
  ensures o.recommendation == (if RefuseCode(p) == "" then SomeText(RecFor(SearchBE(0, p), Val(p.spend))) else NoText)
  // Refusals list is always empty.
  ensures o.refusals == []
  // Refusal reason is null when valid and the failing rule code otherwise.
  ensures o.refusalReason == (if RefuseCode(p) == "" then NoText else SomeText(RefuseCode(p)))
  // Domain errors list is empty when valid and one (code, message) entry otherwise.
  ensures o.domainErrors == (if RefuseCode(p) == "" then [] else [DomainErr(RefuseCode(p), RefuseText(p))])
  // The scope note is the same in both states.
  ensures o.scopeNote == SCOPE_NOTE
{
  hide *;
  reveal ComputeOut, HsaApplied, HsaShield, WinnerFor, SavingsFor, RecFor;
  MakeTableLen(SpendsFor(Val(p.spend)), p);
  o := ComputeOut(p);
}

method TwinComputeFull(p: In) returns (o: Out)
{
  o := TwinCompute(p);
}

method AssertSpec(p: In)
{
  hide *;
  var o := TwinCompute(p);
  assert o.asOfOut == (if RefuseCode(p) == "" then p.asOf else NoText);
  assert o.covOut == (if RefuseCode(p) == "" then p.cov else NoText);
  assert o.breakEven == (if RefuseCode(p) == "" then SearchBE(0, p) else NoInt);
  assert o.hdhpAt == (if RefuseCode(p) == "" then SomeReal(HdhpTotal(Val(p.spend), p)) else NoReal);
  assert o.ppoAt == (if RefuseCode(p) == "" then SomeReal(PpoTotal(Val(p.spend), p)) else NoReal);
  assert o.winner == (if RefuseCode(p) == "" then SomeText((if HdhpTotal(Val(p.spend), p) < PpoTotal(Val(p.spend), p) then WIN_HDHP else WIN_PPO)) else NoText);
  assert o.savings == (if RefuseCode(p) == "" then SomeReal(AbsR(HdhpTotal(Val(p.spend), p) - PpoTotal(Val(p.spend), p))) else NoReal);
  assert o.hsaApplied == (if RefuseCode(p) == "" then SomeReal(MinR(Val(p.emp) + Val(p.add), HsaLimitOf(p))) else NoReal);
  assert o.hsaShield == (if RefuseCode(p) == "" then SomeReal(HsaApplied(p) * (Val(p.tax) / 100.0)) else NoReal);
  assert o.table == (if RefuseCode(p) == "" then MakeTable(SpendsFor(Val(p.spend)), p) else []);
  assert |o.table| == (if RefuseCode(p) == "" then |SpendsFor(Val(p.spend))| else 0);
  assert o.recommendation == (if RefuseCode(p) == "" then SomeText(RecFor(SearchBE(0, p), Val(p.spend))) else NoText);
  assert o.refusals == [];
  assert o.refusalReason == (if RefuseCode(p) == "" then NoText else SomeText(RefuseCode(p)));
  assert o.domainErrors == (if RefuseCode(p) == "" then [] else [DomainErr(RefuseCode(p), RefuseText(p))]);
  assert o.scopeNote == SCOPE_NOTE;
}

