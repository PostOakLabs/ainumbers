// S-Corp Election Break-Even Modeler exact-arithmetic model.

const ERR_SCOPE_NOTE: seq<char> := "tax_year must be one of the supported years. No break-even was computed; this kernel does not fall back to another year."
const SCOPE_NOTE: seq<char> := "Deterministic model, not tax advice. The Social Security wage base follows tax_year (2026 by default, 2027 supported); the section 199A thresholds follow the same tax_year. The 92.35% SE factor is applied to net earnings from self-employment only, never to W-2 wages (IRS Topic 554) — the port corrects Apex #111 on this point by adjudication of record. The 0.9% Additional Medicare Tax above $200K single / $250K MFJ is NOT modeled. The QBI section 199A trade-off values wages at the adjudicated 19.8% effective rate, flags (from net income as a taxable-income proxy) the tax-year threshold ($201,750 single / $403,500 MFJ in 2026; $208,300 single / $416,600 MFJ in 2027) and phase-out band, and cannot see SSTB status, which disallows the deduction inside the band. Break-even is the first point of a 500-step grid, within one step of the continuous break-even."

const CAV_BE_NONE: seq<char> := "Break-even not reached on the 30,000..1,000,000 grid at this salary share."
const CAV_QBI_BE_NONE: seq<char> := "QBI-adjusted break-even never reached: the QBI value given up outweighs the payroll-tax saving at this salary share."
const CAV_QBI_BAND: seq<char> := "Net income is inside the section 199A phase-out band; an SSTB owner loses the deduction entirely inside the band."
const CAV_ADMIN_BAND: seq<char> := "Admin cost is outside the typical $1,500-$3,000/yr guidance band; the figure is honored as entered."

datatype Rat = Rat(num: int, den: int)

datatype RawNum =
  | NumMissing
  | NumNull
  | NumWrongType
  | NumNaN
  | NumPosInf
  | NumNegInf
  | NumVal(num: int, den: int)

datatype RawStr =
  | StrMissing
  | StrNull
  | StrWrongType
  | StrVal(s: seq<char>)

datatype MaybeInt = NoInt | SomeInt(v: int)

datatype Out = Out(
  refused: bool,
  verdict: seq<char>,
  tax_year_applied: seq<char>,
  supported_tax_years: seq<seq<char>>,
  error: seq<char>,
  net_se_income_e2: int,
  reasonable_salary_pct_e2: int,
  annual_admin_cost_e2: int,
  filing_status: seq<char>,
  owner_health_premium_e2: int,
  reasonable_w2_salary_e2: int,
  distribution_e2: int,
  sole_prop_se_tax_e2: int,
  scorp_payroll_tax_e2: int,
  se_tax_savings_e2: int,
  net_annual_savings_e2: int,
  five_year_savings_e2: int,
  break_even_income: MaybeInt,
  half_se_tax_deduction_e2: int,
  scorp_employer_tax_e2: int,
  qbi_199a_income_e2: int,
  qbi_199a_deduction_tentative_e2: int,
  qbi_199a_value_at_risk_e2: int,
  net_annual_savings_qbi_adjusted_e2: int,
  qbi_adjusted_break_even_income: MaybeInt,
  caveats: seq<seq<char>>,
  scope_note: seq<char>
)

function StrictNumOr(x: RawNum, def: Rat): Rat
{
  match x
  case NumVal(n, d) => if d > 0 then Rat(n, d) else def
  case _ => def
}

function {:opaque} RatAdd(a: Rat, b: Rat): Rat
{
  if a.den <= 0 || b.den <= 0 then Rat(0, 1)
  else Rat(a.num * b.den + b.num * a.den, a.den * b.den)
}

function {:opaque} RatSub(a: Rat, b: Rat): Rat
{
  if a.den <= 0 || b.den <= 0 then Rat(0, 1)
  else Rat(a.num * b.den - b.num * a.den, a.den * b.den)
}

function {:opaque} RatMul(a: Rat, b: Rat): Rat
{
  if a.den <= 0 || b.den <= 0 then Rat(0, 1)
  else Rat(a.num * b.num, a.den * b.den)
}

function {:opaque} RatLe(a: Rat, b: Rat): bool
{
  if a.den <= 0 || b.den <= 0 then false
  else a.num * b.den <= b.num * a.den
}

function {:opaque} RatLt(a: Rat, b: Rat): bool
{
  if a.den <= 0 || b.den <= 0 then false
  else a.num * b.den < b.num * a.den
}

function {:opaque} RatMin(a: Rat, b: Rat): Rat
{
  if RatLe(a, b) then a else b
}

function {:opaque} RoundHalfUp(num: int, den: int): int
{
  if den <= 0 then 0 else (2 * num + den) / (2 * den)
}

function {:opaque} Round2(r: Rat): int
{
  if r.den <= 0 then 0 else RoundHalfUp(r.num * 100, r.den)
}

function {:opaque} CalcSETax(netIncome: Rat, ssWageBase: int): Rat
{
  var netSE := RatMul(netIncome, Rat(9235, 10000));
  var ssTax := RatMul(RatMin(netSE, Rat(ssWageBase, 1)), Rat(124, 1000));
  var mcTax := RatMul(netSE, Rat(29, 1000));
  RatAdd(ssTax, mcTax)
}

function {:opaque} CalcSCorpSETax(salary: Rat, ssWageBase: int): Rat
{
  var ss := RatMul(RatMin(salary, Rat(ssWageBase, 1)), Rat(124, 1000));
  var mc := RatMul(salary, Rat(29, 1000));
  RatAdd(ss, mc)
}

function {:opaque} SavingsAt(inc: int, salaryPct: Rat, ssWageBase: int, qbiAdj: bool): Rat
{
  var incR := Rat(inc, 1);
  var sal := RatMul(incR, salaryPct);
  var baseSav := RatSub(CalcSETax(incR, ssWageBase), CalcSCorpSETax(sal, ssWageBase));
  if qbiAdj then RatSub(baseSav, RatMul(sal, Rat(198, 1000))) else baseSav
}

function {:opaque} ScanGrid(inc: int, salaryPct: Rat, ssWageBase: int, adminCost: Rat, qbiAdj: bool): MaybeInt
  decreases if inc <= 1000000 then (1000500 - inc) else 0
{
  if inc > 1000000 then NoInt
  else if RatLe(adminCost, SavingsAt(inc, salaryPct, ssWageBase, qbiAdj)) then SomeInt(inc)
  else ScanGrid(inc + 500, salaryPct, ssWageBase, adminCost, qbiAdj)
}

function ResolveYear(x: RawStr): seq<char>
{
  match x
  case StrMissing => "2026"
  case StrNull => "2026"
  case StrVal(s) => if s == "2026" || s == "2027" then s else ""
  case StrWrongType => ""
}

function WageBaseOf(yr: seq<char>): int
{
  if yr == "2027" then 192300 else 184500
}

function QbiThresholdOf(yr: seq<char>, status: seq<char>): int
{
  if yr == "2027" then (if status == "mfj" then 416600 else 208300)
  else (if status == "mfj" then 403500 else 201750)
}

function CavExceeds(yr: seq<char>): seq<char>
{
  "Net income exceeds the " + yr + " section 199A threshold; the deduction may be fully phased out (net income stands in for taxable income)."
}

method TwinCompute(
  rTaxYear: RawStr,
  rNetIncome: RawNum,
  rSalaryPct: RawNum,
  rAdminCost: RawNum,
  rHealthPrem: RawNum,
  rStatus: RawStr
) returns (o: Out)
  ensures o.refused == (ResolveYear(rTaxYear) == "")
  ensures o.refused ==> o.error == "unsupported_tax_year" && o.supported_tax_years == ["2026", "2027"] && o.scope_note == ERR_SCOPE_NOTE
  ensures !o.refused ==> o.tax_year_applied == ResolveYear(rTaxYear) && o.error == "" && o.scope_note == SCOPE_NOTE
  ensures !o.refused ==> o.filing_status == (if rStatus == StrVal("mfj") then "mfj" else "single")
  ensures !o.refused ==> o.net_se_income_e2 == Round2(StrictNumOr(rNetIncome, Rat(150000, 1)))
  ensures !o.refused ==> o.reasonable_salary_pct_e2 == Round2(StrictNumOr(rSalaryPct, Rat(50, 1)))
  ensures !o.refused ==> o.annual_admin_cost_e2 == Round2(StrictNumOr(rAdminCost, Rat(3000, 1)))
  ensures !o.refused ==> o.owner_health_premium_e2 == Round2(StrictNumOr(rHealthPrem, Rat(0, 1)))
  ensures !o.refused ==> var ni := StrictNumOr(rNetIncome, Rat(150000, 1)); var sp := RatMul(StrictNumOr(rSalaryPct, Rat(50, 1)), Rat(1, 100)); var sal := RatMul(ni, sp); o.reasonable_w2_salary_e2 == Round2(sal) && o.distribution_e2 == Round2(RatSub(ni, sal)) && o.qbi_199a_income_e2 == Round2(RatSub(ni, sal))
  ensures !o.refused ==> var ni := StrictNumOr(rNetIncome, Rat(150000, 1)); var sp := RatMul(StrictNumOr(rSalaryPct, Rat(50, 1)), Rat(1, 100)); var sal := RatMul(ni, sp); var base := WageBaseOf(o.tax_year_applied); var spTax := CalcSETax(ni, base); var scTax := CalcSCorpSETax(sal, base); o.sole_prop_se_tax_e2 == Round2(spTax) && o.scorp_payroll_tax_e2 == Round2(scTax) && o.half_se_tax_deduction_e2 == Round2(RatMul(spTax, Rat(1, 2))) && o.scorp_employer_tax_e2 == Round2(RatMul(scTax, Rat(1, 2)))
  ensures !o.refused ==> var ni := StrictNumOr(rNetIncome, Rat(150000, 1)); var sp := RatMul(StrictNumOr(rSalaryPct, Rat(50, 1)), Rat(1, 100)); var sal := RatMul(ni, sp); var ac := StrictNumOr(rAdminCost, Rat(3000, 1)); var base := WageBaseOf(o.tax_year_applied); var seSav := RatSub(CalcSETax(ni, base), CalcSCorpSETax(sal, base)); var netSav := RatSub(seSav, ac); o.se_tax_savings_e2 == Round2(seSav) && o.net_annual_savings_e2 == Round2(netSav) && o.five_year_savings_e2 == Round2(RatMul(netSav, Rat(5, 1))) && o.verdict == (if RatLe(Rat(0, 1), netSav) then "SCORP_WINS" else "SOLE_PROP_WINS")
  ensures !o.refused ==> var ni := StrictNumOr(rNetIncome, Rat(150000, 1)); var sp := RatMul(StrictNumOr(rSalaryPct, Rat(50, 1)), Rat(1, 100)); var sal := RatMul(ni, sp); var ac := StrictNumOr(rAdminCost, Rat(3000, 1)); var base := WageBaseOf(o.tax_year_applied); var seSav := RatSub(CalcSETax(ni, base), CalcSCorpSETax(sal, base)); var qbiRisk := RatMul(sal, Rat(198, 1000)); o.qbi_199a_deduction_tentative_e2 == Round2(RatMul(RatSub(ni, sal), Rat(20, 100))) && o.qbi_199a_value_at_risk_e2 == Round2(qbiRisk) && o.net_annual_savings_qbi_adjusted_e2 == Round2(RatSub(RatSub(seSav, qbiRisk), ac))
  ensures !o.refused ==> var sp := RatMul(StrictNumOr(rSalaryPct, Rat(50, 1)), Rat(1, 100)); var ac := StrictNumOr(rAdminCost, Rat(3000, 1)); var base := WageBaseOf(o.tax_year_applied); o.break_even_income == ScanGrid(30000, sp, base, ac, false) && o.qbi_adjusted_break_even_income == ScanGrid(30000, sp, base, ac, true)
  ensures !o.refused ==> var ni := StrictNumOr(rNetIncome, Rat(150000, 1)); var ac := StrictNumOr(rAdminCost, Rat(3000, 1)); var thr := QbiThresholdOf(o.tax_year_applied, o.filing_status); var bw := if o.filing_status == "mfj" then 150000 else 75000; o.caveats == (if o.break_even_income.NoInt? then [CAV_BE_NONE] else []) + (if o.qbi_adjusted_break_even_income.NoInt? then [CAV_QBI_BE_NONE] else []) + (if RatLt(Rat(thr + bw, 1), ni) then [CavExceeds(o.tax_year_applied)] else if RatLt(Rat(thr, 1), ni) then [CAV_QBI_BAND] else []) + (if RatLt(ac, Rat(1500, 1)) || RatLt(Rat(3000, 1), ac) then [CAV_ADMIN_BAND] else [])
{
  var yr := ResolveYear(rTaxYear);
  if yr == "" {
    o := Out(
      true, "", "", ["2026", "2027"], "unsupported_tax_year",
      0, 0, 0, "", 0, 0, 0, 0, 0, 0, 0, 0, NoInt, 0, 0, 0, 0, 0, 0, NoInt, [], ERR_SCOPE_NOTE
    );
    return;
  }

  var base := WageBaseOf(yr);
  var netIncome := StrictNumOr(rNetIncome, Rat(150000, 1));
  var salaryPctRaw := StrictNumOr(rSalaryPct, Rat(50, 1));
  var salaryPct := RatMul(salaryPctRaw, Rat(1, 100));
  var adminCost := StrictNumOr(rAdminCost, Rat(3000, 1));
  var healthPrem := StrictNumOr(rHealthPrem, Rat(0, 1));
  var status := if rStatus == StrVal("mfj") then "mfj" else "single";

  var salary := RatMul(netIncome, salaryPct);
  var dist := RatSub(netIncome, salary);
  var spTax := CalcSETax(netIncome, base);
  var scTax := CalcSCorpSETax(salary, base);
  var seSav := RatSub(spTax, scTax);
  var netSav := RatSub(seSav, adminCost);
  var fiveYr := RatMul(netSav, Rat(5, 1));

  var qbiDed := RatMul(dist, Rat(20, 100));
  var qbiRisk := RatMul(salary, Rat(198, 1000));
  var netSavQbi := RatSub(RatSub(seSav, qbiRisk), adminCost);

  var be := ScanGrid(30000, salaryPct, base, adminCost, false);
  var qbiBe := ScanGrid(30000, salaryPct, base, adminCost, true);

  var thr := QbiThresholdOf(yr, status);
  var bw := if status == "mfj" then 150000 else 75000;
  var caveats :=
    (if be.NoInt? then [CAV_BE_NONE] else []) +
    (if qbiBe.NoInt? then [CAV_QBI_BE_NONE] else []) +
    (if RatLt(Rat(thr + bw, 1), netIncome) then [CavExceeds(yr)]
     else if RatLt(Rat(thr, 1), netIncome) then [CAV_QBI_BAND]
     else []) +
    (if RatLt(adminCost, Rat(1500, 1)) || RatLt(Rat(3000, 1), adminCost) then [CAV_ADMIN_BAND] else []);

  var verdict := if RatLe(Rat(0, 1), netSav) then "SCORP_WINS" else "SOLE_PROP_WINS";

  o := Out(
    false, verdict, yr, [], "",
    Round2(netIncome), Round2(salaryPctRaw), Round2(adminCost), status, Round2(healthPrem),
    Round2(salary), Round2(dist), Round2(spTax), Round2(scTax),
    Round2(seSav), Round2(netSav), Round2(fiveYr), be,
    Round2(RatMul(spTax, Rat(1, 2))), Round2(RatMul(scTax, Rat(1, 2))),
    Round2(dist), Round2(qbiDed), Round2(qbiRisk), Round2(netSavQbi), qbiBe,
    caveats, SCOPE_NOTE
  );
}

method TwinComputeFull(
  rTaxYear: RawStr,
  rNetIncome: RawNum,
  rSalaryPct: RawNum,
  rAdminCost: RawNum,
  rHealthPrem: RawNum,
  rStatus: RawStr
) returns (o: Out)
{
  o := TwinCompute(rTaxYear, rNetIncome, rSalaryPct, rAdminCost, rHealthPrem, rStatus);
}

method AssertSpec(
  rTaxYear: RawStr,
  rNetIncome: RawNum,
  rSalaryPct: RawNum,
  rAdminCost: RawNum,
  rHealthPrem: RawNum,
  rStatus: RawStr
)
{
  hide *;
  var o := TwinCompute(rTaxYear, rNetIncome, rSalaryPct, rAdminCost, rHealthPrem, rStatus);
  assert o.refused == (ResolveYear(rTaxYear) == "");
  assert o.refused ==> o.error == "unsupported_tax_year" && o.supported_tax_years == ["2026", "2027"] && o.scope_note == ERR_SCOPE_NOTE;
  assert !o.refused ==> o.tax_year_applied == ResolveYear(rTaxYear) && o.error == "" && o.scope_note == SCOPE_NOTE;
  assert !o.refused ==> o.filing_status == (if rStatus == StrVal("mfj") then "mfj" else "single");
  assert !o.refused ==> o.net_se_income_e2 == Round2(StrictNumOr(rNetIncome, Rat(150000, 1)));
  assert !o.refused ==> o.reasonable_salary_pct_e2 == Round2(StrictNumOr(rSalaryPct, Rat(50, 1)));
  assert !o.refused ==> o.annual_admin_cost_e2 == Round2(StrictNumOr(rAdminCost, Rat(3000, 1)));
  assert !o.refused ==> o.owner_health_premium_e2 == Round2(StrictNumOr(rHealthPrem, Rat(0, 1)));
  assert !o.refused ==> var ni := StrictNumOr(rNetIncome, Rat(150000, 1)); var sp := RatMul(StrictNumOr(rSalaryPct, Rat(50, 1)), Rat(1, 100)); var sal := RatMul(ni, sp); o.reasonable_w2_salary_e2 == Round2(sal) && o.distribution_e2 == Round2(RatSub(ni, sal)) && o.qbi_199a_income_e2 == Round2(RatSub(ni, sal));
  assert !o.refused ==> var ni := StrictNumOr(rNetIncome, Rat(150000, 1)); var sp := RatMul(StrictNumOr(rSalaryPct, Rat(50, 1)), Rat(1, 100)); var sal := RatMul(ni, sp); var base := WageBaseOf(o.tax_year_applied); var spTax := CalcSETax(ni, base); var scTax := CalcSCorpSETax(sal, base); o.sole_prop_se_tax_e2 == Round2(spTax) && o.scorp_payroll_tax_e2 == Round2(scTax) && o.half_se_tax_deduction_e2 == Round2(RatMul(spTax, Rat(1, 2))) && o.scorp_employer_tax_e2 == Round2(RatMul(scTax, Rat(1, 2)));
  assert !o.refused ==> var ni := StrictNumOr(rNetIncome, Rat(150000, 1)); var sp := RatMul(StrictNumOr(rSalaryPct, Rat(50, 1)), Rat(1, 100)); var sal := RatMul(ni, sp); var ac := StrictNumOr(rAdminCost, Rat(3000, 1)); var base := WageBaseOf(o.tax_year_applied); var seSav := RatSub(CalcSETax(ni, base), CalcSCorpSETax(sal, base)); var netSav := RatSub(seSav, ac); o.se_tax_savings_e2 == Round2(seSav) && o.net_annual_savings_e2 == Round2(netSav) && o.five_year_savings_e2 == Round2(RatMul(netSav, Rat(5, 1))) && o.verdict == (if RatLe(Rat(0, 1), netSav) then "SCORP_WINS" else "SOLE_PROP_WINS");
  assert !o.refused ==> var ni := StrictNumOr(rNetIncome, Rat(150000, 1)); var sp := RatMul(StrictNumOr(rSalaryPct, Rat(50, 1)), Rat(1, 100)); var sal := RatMul(ni, sp); var ac := StrictNumOr(rAdminCost, Rat(3000, 1)); var base := WageBaseOf(o.tax_year_applied); var seSav := RatSub(CalcSETax(ni, base), CalcSCorpSETax(sal, base)); var qbiRisk := RatMul(sal, Rat(198, 1000)); o.qbi_199a_deduction_tentative_e2 == Round2(RatMul(RatSub(ni, sal), Rat(20, 100))) && o.qbi_199a_value_at_risk_e2 == Round2(qbiRisk) && o.net_annual_savings_qbi_adjusted_e2 == Round2(RatSub(RatSub(seSav, qbiRisk), ac));
  assert !o.refused ==> var sp := RatMul(StrictNumOr(rSalaryPct, Rat(50, 1)), Rat(1, 100)); var ac := StrictNumOr(rAdminCost, Rat(3000, 1)); var base := WageBaseOf(o.tax_year_applied); o.break_even_income == ScanGrid(30000, sp, base, ac, false) && o.qbi_adjusted_break_even_income == ScanGrid(30000, sp, base, ac, true);
  assert !o.refused ==> var ni := StrictNumOr(rNetIncome, Rat(150000, 1)); var ac := StrictNumOr(rAdminCost, Rat(3000, 1)); var thr := QbiThresholdOf(o.tax_year_applied, o.filing_status); var bw := if o.filing_status == "mfj" then 150000 else 75000; o.caveats == (if o.break_even_income.NoInt? then [CAV_BE_NONE] else []) + (if o.qbi_adjusted_break_even_income.NoInt? then [CAV_QBI_BE_NONE] else []) + (if RatLt(Rat(thr + bw, 1), ni) then [CavExceeds(o.tax_year_applied)] else if RatLt(Rat(thr, 1), ni) then [CAV_QBI_BAND] else []) + (if RatLt(ac, Rat(1500, 1)) || RatLt(Rat(3000, 1), ac) then [CAV_ADMIN_BAND] else []);
}

lemma WitnessDefault150k2026()
  ensures Round2(CalcSETax(Rat(150000, 1), 184500)) == 2119433
  ensures Round2(CalcSCorpSETax(Rat(75000, 1), 184500)) == 1147500
{
  reveal CalcSETax(), CalcSCorpSETax(), RatMul(), RatAdd(), RatMin(), RatLe(), Round2(), RoundHalfUp();
}

lemma WitnessAboveCap400k2026()
  ensures WageBaseOf("2026") == 184500
  ensures WageBaseOf("2027") == 192300
  ensures Round2(CalcSCorpSETax(Rat(200000, 1), 184500)) == 2867800
  ensures QbiThresholdOf("2026", "single") == 201750
  ensures QbiThresholdOf("2027", "mfj") == 416600
{
  reveal CalcSCorpSETax(), RatMul(), RatAdd(), RatMin(), RatLe(), Round2(), RoundHalfUp();
}
