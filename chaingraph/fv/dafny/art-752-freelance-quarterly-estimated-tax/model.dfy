// Freelance Quarterly Estimated Tax (2026 IRC 6654 / Schedule SE) exact-arithmetic model.

datatype Rat = Rat(num: int, den: int)

datatype ParsedNum =
  | PNaN
  | PPosInf
  | PNegInf
  | PVal(num: int, den: int)

datatype RawNum =
  | NumMissing
  | NumNull
  | NumBool(b: bool)
  | NumWrongType
  | NumNaN
  | NumPosInf
  | NumNegInf
  | NumVal(num: int, den: int)
  | NumStr(raw: seq<char>, parsed: ParsedNum)

datatype RawStr =
  | StrMissing
  | StrNull
  | StrWrongType
  | StrVal(s: seq<char>)

datatype OptBool = NoBool | SomeBool(b: bool)

datatype Quarter = Quarter(quarter: seq<char>, due: seq<char>, amount_e2: int)

datatype Out = Out(
  net_se_income_e2: int,
  se_tax_e2: int,
  ss_tax_e2: int,
  mc_tax_e2: int,
  agi_e2: int,
  taxable_income_e2: int,
  federal_income_tax_e2: int,
  effective_fed_rate_e2: int,
  state_tax_e2: int,
  total_federal_tax_e2: int,
  total_annual_tax_e2: int,
  effective_total_rate_e2: int,
  per_quarter_e2: int,
  remaining_after_ytd_e2: int,
  safe_harbor_total_e2: int,
  safe_harbor_quarterly_e2: int,
  quarters: seq<Quarter>,
  warnings: seq<seq<char>>
)

function IsJsSpace(c: char): bool
{
  var cp := c as int;
  (0x0009 <= cp <= 0x000D) || cp == 0x0020 || cp == 0x00A0 || cp == 0x1680 ||
  (0x2000 <= cp <= 0x200A) || cp == 0x2028 || cp == 0x2029 || cp == 0x202F ||
  cp == 0x205F || cp == 0x3000 || cp == 0xFEFF
}

function TrimLeft(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s else if IsJsSpace(s[0]) then TrimLeft(s[1..]) else s
}

function TrimRight(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s else if IsJsSpace(s[|s| - 1]) then TrimRight(s[..|s| - 1]) else s
}

function JsTrim(s: seq<char>): seq<char>
{
  TrimRight(TrimLeft(s))
}

function PlusOrZero(x: RawNum): Rat
{
  match x
  case NumNull => Rat(0, 1)
  case NumBool(b) => Rat(if b then 1 else 0, 1)
  case NumVal(n, d) => if d > 0 then Rat(n, d) else Rat(0, 1)
  case NumStr(raw, p) =>
    if JsTrim(raw) == "" then Rat(0, 1)
    else if p.PVal? && p.den > 0 then Rat(p.num, p.den)
    else Rat(0, 1)
  case _ => Rat(0, 1)
}

function IsAgiGiven(x: RawNum): bool
{
  match x
  case NumMissing => false
  case NumNull => false
  case NumBool(_) => true
  case NumVal(_, d) => d > 0
  case NumStr(raw, p) =>
    if raw == "" then false
    else if JsTrim(raw) == "" then true
    else p.PVal? && p.den > 0
  case _ => false
}

function IsPriorTaxAbsent(x: RawNum): bool
{
  match x
  case NumMissing => true
  case NumNull => true
  case NumStr(raw, _) => raw == ""
  case _ => false
}

function StateRateOf(x: RawStr): Rat
{
  match x
  case StrVal(s) =>
    if s == "low" then Rat(3, 100)
    else if s == "mid" then Rat(5, 100)
    else if s == "high" then Rat(93, 1000)
    else Rat(0, 1)
  case _ => Rat(0, 1)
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

function {:opaque} RatDiv(a: Rat, b: Rat): Rat
{
  if a.den <= 0 || b.den <= 0 || b.num == 0 then Rat(0, 1)
  else if b.num > 0 then Rat(a.num * b.den, a.den * b.num)
  else Rat(-a.num * b.den, a.den * (-b.num))
}

function {:opaque} RatLt(a: Rat, b: Rat): bool
{
  if a.den <= 0 || b.den <= 0 then false
  else a.num * b.den < b.num * a.den
}

function {:opaque} RatLe(a: Rat, b: Rat): bool
{
  if a.den <= 0 || b.den <= 0 then false
  else a.num * b.den <= b.num * a.den
}

function {:opaque} RatMin(a: Rat, b: Rat): Rat
{
  if RatLe(a, b) then a else b
}

function {:opaque} RatMax(a: Rat, b: Rat): Rat
{
  if RatLe(a, b) then b else a
}

function {:opaque} RoundHalfUp(num: int, den: int): int
{
  if den <= 0 then 0 else (2 * num + den) / (2 * den)
}

function {:opaque} Round2(r: Rat): int
{
  if r.den <= 0 then 0 else RoundHalfUp(r.num * 100, r.den)
}

function {:opaque} BracketSlice(x: Rat, lo: int, hi: int, rateNum: int): Rat
{
  if RatLe(x, Rat(lo, 1)) then Rat(0, 1)
  else RatMul(RatSub(RatMin(x, Rat(hi, 1)), Rat(lo, 1)), Rat(rateNum, 100))
}

function {:opaque} TopBracketSlice(x: Rat, lo: int, rateNum: int): Rat
{
  if RatLe(x, Rat(lo, 1)) then Rat(0, 1)
  else RatMul(RatSub(x, Rat(lo, 1)), Rat(rateNum, 100))
}

function {:opaque} IncomeTax(taxable: Rat, isMfj: bool): Rat
{
  if isMfj then
    var t1 := BracketSlice(taxable, 0, 24800, 10);
    var t2 := BracketSlice(taxable, 24800, 100800, 12);
    var t3 := BracketSlice(taxable, 100800, 211400, 22);
    var t4 := BracketSlice(taxable, 211400, 403550, 24);
    var t5 := BracketSlice(taxable, 403550, 512450, 32);
    var t6 := BracketSlice(taxable, 512450, 768700, 35);
    var t7 := TopBracketSlice(taxable, 768700, 37);
    RatAdd(RatAdd(RatAdd(RatAdd(RatAdd(RatAdd(t1, t2), t3), t4), t5), t6), t7)
  else
    var t1 := BracketSlice(taxable, 0, 12400, 10);
    var t2 := BracketSlice(taxable, 12400, 50400, 12);
    var t3 := BracketSlice(taxable, 50400, 105700, 22);
    var t4 := BracketSlice(taxable, 105700, 201775, 24);
    var t5 := BracketSlice(taxable, 201775, 256225, 32);
    var t6 := BracketSlice(taxable, 256225, 640600, 35);
    var t7 := TopBracketSlice(taxable, 640600, 37);
    RatAdd(RatAdd(RatAdd(RatAdd(RatAdd(RatAdd(t1, t2), t3), t4), t5), t6), t7)
}

method TwinCompute(
  rGross: RawNum,
  rExpenses: RawNum,
  rOtherIncome: RawNum,
  rStatus: RawStr,
  rState: RawStr,
  rPriorTax: RawNum,
  rYtdPaid: RawNum,
  rPriorAgi: RawNum,
  rPriorFullYear: OptBool
) returns (o: Out)
  ensures var netSE := RatSub(PlusOrZero(rGross), PlusOrZero(rExpenses)); o.net_se_income_e2 == Round2(netSE)
  ensures var netSE := RatSub(PlusOrZero(rGross), PlusOrZero(rExpenses)); var sub := RatMul(netSE, Rat(9235, 10000)); var ss := RatMul(RatMin(sub, Rat(184500, 1)), Rat(124, 1000)); var mc := RatMul(sub, Rat(29, 1000)); o.ss_tax_e2 == Round2(ss) && o.mc_tax_e2 == Round2(mc) && o.se_tax_e2 == Round2(RatAdd(ss, mc))
  ensures var netSE := RatSub(PlusOrZero(rGross), PlusOrZero(rExpenses)); var oth := PlusOrZero(rOtherIncome); var sub := RatMul(netSE, Rat(9235, 10000)); var se := RatAdd(RatMul(RatMin(sub, Rat(184500, 1)), Rat(124, 1000)), RatMul(sub, Rat(29, 1000))); var agi := RatSub(RatAdd(netSE, oth), RatMul(se, Rat(1, 2))); var sd := if rStatus == StrVal("mfj") then 32200 else 16100; var ti := RatMax(Rat(0, 1), RatSub(agi, Rat(sd, 1))); var fit := IncomeTax(ti, rStatus == StrVal("mfj")); o.agi_e2 == Round2(agi) && o.taxable_income_e2 == Round2(ti) && o.federal_income_tax_e2 == Round2(fit) && o.effective_fed_rate_e2 == Round2(if RatLt(Rat(0, 1), agi) then RatDiv(fit, agi) else Rat(0, 1))
  ensures var netSE := RatSub(PlusOrZero(rGross), PlusOrZero(rExpenses)); var oth := PlusOrZero(rOtherIncome); var totInc := RatAdd(netSE, oth); var stTax := RatMul(totInc, StateRateOf(rState)); o.state_tax_e2 == Round2(stTax)
  ensures var netSE := RatSub(PlusOrZero(rGross), PlusOrZero(rExpenses)); var oth := PlusOrZero(rOtherIncome); var totInc := RatAdd(netSE, oth); var sub := RatMul(netSE, Rat(9235, 10000)); var se := RatAdd(RatMul(RatMin(sub, Rat(184500, 1)), Rat(124, 1000)), RatMul(sub, Rat(29, 1000))); var agi := RatSub(totInc, RatMul(se, Rat(1, 2))); var sd := if rStatus == StrVal("mfj") then 32200 else 16100; var fit := IncomeTax(RatMax(Rat(0, 1), RatSub(agi, Rat(sd, 1))), rStatus == StrVal("mfj")); var totFed := RatAdd(fit, se); var totTax := RatAdd(totFed, RatMul(totInc, StateRateOf(rState))); o.total_federal_tax_e2 == Round2(totFed) && o.total_annual_tax_e2 == Round2(totTax) && o.effective_total_rate_e2 == Round2(if RatLt(Rat(0, 1), totInc) then RatDiv(totTax, totInc) else Rat(0, 1)) && o.per_quarter_e2 == Round2(RatMul(totTax, Rat(1, 4))) && o.remaining_after_ytd_e2 == Round2(RatMax(Rat(0, 1), RatSub(totTax, PlusOrZero(rYtdPaid))))
  ensures o.quarters == [Quarter("Q1", "Apr 15, 2026", o.per_quarter_e2), Quarter("Q2", "Jun 15, 2026", o.per_quarter_e2), Quarter("Q3", "Sep 15, 2026", o.per_quarter_e2), Quarter("Q4", "Jan 15, 2027", o.per_quarter_e2)]
  ensures var netSE := RatSub(PlusOrZero(rGross), PlusOrZero(rExpenses)); var oth := PlusOrZero(rOtherIncome); var sub := RatMul(netSE, Rat(9235, 10000)); var se := RatAdd(RatMul(RatMin(sub, Rat(184500, 1)), Rat(124, 1000)), RatMul(sub, Rat(29, 1000))); var agi := RatSub(RatAdd(netSE, oth), RatMul(se, Rat(1, 2))); var sd := if rStatus == StrVal("mfj") then 32200 else 16100; var fit := IncomeTax(RatMax(Rat(0, 1), RatSub(agi, Rat(sd, 1))), rStatus == StrVal("mfj")); var totFed := RatAdd(fit, se); var agiG := IsAgiGiven(rPriorAgi); var thr := if rStatus == StrVal("mfs") then 75000 else 150000; var hi := agiG && RatLt(Rat(thr, 1), PlusOrZero(rPriorAgi)); var inapp := rPriorFullYear == SomeBool(false) || IsPriorTaxAbsent(rPriorTax); var pTax := PlusOrZero(rPriorTax); var pUsed := !inapp && (RatLt(Rat(0, 1), pTax) || rPriorFullYear == SomeBool(true)); var shCur := RatMul(totFed, Rat(90, 100)); var shPri := RatMul(pTax, if hi then Rat(110, 100) else Rat(100, 100)); var shAmt := if pUsed then RatMin(shPri, shCur) else shCur; o.safe_harbor_total_e2 == Round2(shAmt) && o.safe_harbor_quarterly_e2 == Round2(RatMul(shAmt, Rat(1, 4)))
  ensures var netSE := RatSub(PlusOrZero(rGross), PlusOrZero(rExpenses)); var sub := RatMul(netSE, Rat(9235, 10000)); var agiG := IsAgiGiven(rPriorAgi); var thr := if rStatus == StrVal("mfs") then 75000 else 150000; var hi := agiG && RatLt(Rat(thr, 1), PlusOrZero(rPriorAgi)); var inapp := rPriorFullYear == SomeBool(false) || IsPriorTaxAbsent(rPriorTax); var pUsed := !inapp && (RatLt(Rat(0, 1), PlusOrZero(rPriorTax)) || rPriorFullYear == SomeBool(true)); o.warnings == (if RatLt(Rat(184500, 1), sub) then ["SS_WAGE_BASE_EXCEEDED"] else []) + (if pUsed then ["SAFE_HARBOR_PRIOR_YEAR_APPLIED"] else []) + (if pUsed && hi then ["SAFE_HARBOR_PRIOR_YEAR_110_APPLIED"] else []) + (if pUsed && !agiG then ["SAFE_HARBOR_110_LEG_UNEVALUATED"] else []) + (if inapp then ["PRIOR_YEAR_LEG_INAPPLICABLE"] else []) + (if RatLt(Rat(0, 1), PlusOrZero(rYtdPaid)) then ["YTD_PAYMENTS_ENTERED"] else [])
{
  var gross := PlusOrZero(rGross);
  var expenses := PlusOrZero(rExpenses);
  var otherIncome := PlusOrZero(rOtherIncome);
  var isMfj := rStatus == StrVal("mfj");
  var stateRate := StateRateOf(rState);
  var priorYearTax := PlusOrZero(rPriorTax);
  var ytdPaid := PlusOrZero(rYtdPaid);

  var netSE := RatSub(gross, expenses);
  var netSESubject := RatMul(netSE, Rat(9235, 10000));
  var ssTax := RatMul(RatMin(netSESubject, Rat(184500, 1)), Rat(124, 1000));
  var mcTax := RatMul(netSESubject, Rat(29, 1000));
  var seTax := RatAdd(ssTax, mcTax);

  var halfSE := RatMul(seTax, Rat(1, 2));
  var totalInc := RatAdd(netSE, otherIncome);
  var agi := RatSub(totalInc, halfSE);
  var stdDed := if isMfj then 32200 else 16100;
  var taxableIncome := RatMax(Rat(0, 1), RatSub(agi, Rat(stdDed, 1)));
  var fedIncomeTax := IncomeTax(taxableIncome, isMfj);
  var effFedRate := if RatLt(Rat(0, 1), agi) then RatDiv(fedIncomeTax, agi) else Rat(0, 1);

  var stateTax := RatMul(totalInc, stateRate);
  var totalFed := RatAdd(fedIncomeTax, seTax);
  var totalTax := RatAdd(totalFed, stateTax);
  var effTotalRate := if RatLt(Rat(0, 1), totalInc) then RatDiv(totalTax, totalInc) else Rat(0, 1);

  var perQtr := RatMul(totalTax, Rat(1, 4));
  var perQtrE2 := Round2(perQtr);
  var remaining := RatMax(Rat(0, 1), RatSub(totalTax, ytdPaid));

  var agiGiven := IsAgiGiven(rPriorAgi);
  var priorAgi := PlusOrZero(rPriorAgi);
  var priorTaxAbsent := IsPriorTaxAbsent(rPriorTax);
  var priorLegInapplicable := rPriorFullYear == SomeBool(false) || priorTaxAbsent;
  var threshold := if rStatus == StrVal("mfs") then 75000 else 150000;
  var highEarner := agiGiven && RatLt(Rat(threshold, 1), priorAgi);
  var priorRate := if highEarner then Rat(110, 100) else Rat(100, 100);
  var safeHarborCurrent := RatMul(totalFed, Rat(90, 100));
  var priorLegUsed := !priorLegInapplicable && (RatLt(Rat(0, 1), priorYearTax) || rPriorFullYear == SomeBool(true));
  var safeHarborPrior := RatMul(priorYearTax, priorRate);
  var safeHarborAmt := if priorLegUsed then RatMin(safeHarborPrior, safeHarborCurrent) else safeHarborCurrent;
  var safeHarborQtr := RatMul(safeHarborAmt, Rat(1, 4));

  var quarters := [
    Quarter("Q1", "Apr 15, 2026", perQtrE2),
    Quarter("Q2", "Jun 15, 2026", perQtrE2),
    Quarter("Q3", "Sep 15, 2026", perQtrE2),
    Quarter("Q4", "Jan 15, 2027", perQtrE2)
  ];

  var warnings :=
    (if RatLt(Rat(184500, 1), netSESubject) then ["SS_WAGE_BASE_EXCEEDED"] else []) +
    (if priorLegUsed then ["SAFE_HARBOR_PRIOR_YEAR_APPLIED"] else []) +
    (if priorLegUsed && highEarner then ["SAFE_HARBOR_PRIOR_YEAR_110_APPLIED"] else []) +
    (if priorLegUsed && !agiGiven then ["SAFE_HARBOR_110_LEG_UNEVALUATED"] else []) +
    (if priorLegInapplicable then ["PRIOR_YEAR_LEG_INAPPLICABLE"] else []) +
    (if RatLt(Rat(0, 1), ytdPaid) then ["YTD_PAYMENTS_ENTERED"] else []);

  o := Out(
    Round2(netSE), Round2(seTax), Round2(ssTax), Round2(mcTax),
    Round2(agi), Round2(taxableIncome), Round2(fedIncomeTax), Round2(effFedRate),
    Round2(stateTax), Round2(totalFed), Round2(totalTax), Round2(effTotalRate),
    perQtrE2, Round2(remaining), Round2(safeHarborAmt), Round2(safeHarborQtr),
    quarters, warnings
  );
}

method TwinComputeFull(
  rGross: RawNum,
  rExpenses: RawNum,
  rOtherIncome: RawNum,
  rStatus: RawStr,
  rState: RawStr,
  rPriorTax: RawNum,
  rYtdPaid: RawNum,
  rPriorAgi: RawNum,
  rPriorFullYear: OptBool
) returns (o: Out)
{
  o := TwinCompute(rGross, rExpenses, rOtherIncome, rStatus, rState, rPriorTax, rYtdPaid, rPriorAgi, rPriorFullYear);
}

method AssertSpec(
  rGross: RawNum,
  rExpenses: RawNum,
  rOtherIncome: RawNum,
  rStatus: RawStr,
  rState: RawStr,
  rPriorTax: RawNum,
  rYtdPaid: RawNum,
  rPriorAgi: RawNum,
  rPriorFullYear: OptBool
)
{
  var o := TwinCompute(rGross, rExpenses, rOtherIncome, rStatus, rState, rPriorTax, rYtdPaid, rPriorAgi, rPriorFullYear);
  assert var netSE := RatSub(PlusOrZero(rGross), PlusOrZero(rExpenses)); o.net_se_income_e2 == Round2(netSE);
  assert var netSE := RatSub(PlusOrZero(rGross), PlusOrZero(rExpenses)); var sub := RatMul(netSE, Rat(9235, 10000)); var ss := RatMul(RatMin(sub, Rat(184500, 1)), Rat(124, 1000)); var mc := RatMul(sub, Rat(29, 1000)); o.ss_tax_e2 == Round2(ss) && o.mc_tax_e2 == Round2(mc) && o.se_tax_e2 == Round2(RatAdd(ss, mc));
  assert var netSE := RatSub(PlusOrZero(rGross), PlusOrZero(rExpenses)); var oth := PlusOrZero(rOtherIncome); var sub := RatMul(netSE, Rat(9235, 10000)); var se := RatAdd(RatMul(RatMin(sub, Rat(184500, 1)), Rat(124, 1000)), RatMul(sub, Rat(29, 1000))); var agi := RatSub(RatAdd(netSE, oth), RatMul(se, Rat(1, 2))); var sd := if rStatus == StrVal("mfj") then 32200 else 16100; var ti := RatMax(Rat(0, 1), RatSub(agi, Rat(sd, 1))); var fit := IncomeTax(ti, rStatus == StrVal("mfj")); o.agi_e2 == Round2(agi) && o.taxable_income_e2 == Round2(ti) && o.federal_income_tax_e2 == Round2(fit) && o.effective_fed_rate_e2 == Round2(if RatLt(Rat(0, 1), agi) then RatDiv(fit, agi) else Rat(0, 1));
  assert var netSE := RatSub(PlusOrZero(rGross), PlusOrZero(rExpenses)); var oth := PlusOrZero(rOtherIncome); var totInc := RatAdd(netSE, oth); var stTax := RatMul(totInc, StateRateOf(rState)); o.state_tax_e2 == Round2(stTax);
  assert var netSE := RatSub(PlusOrZero(rGross), PlusOrZero(rExpenses)); var oth := PlusOrZero(rOtherIncome); var totInc := RatAdd(netSE, oth); var sub := RatMul(netSE, Rat(9235, 10000)); var se := RatAdd(RatMul(RatMin(sub, Rat(184500, 1)), Rat(124, 1000)), RatMul(sub, Rat(29, 1000))); var agi := RatSub(totInc, RatMul(se, Rat(1, 2))); var sd := if rStatus == StrVal("mfj") then 32200 else 16100; var fit := IncomeTax(RatMax(Rat(0, 1), RatSub(agi, Rat(sd, 1))), rStatus == StrVal("mfj")); var totFed := RatAdd(fit, se); var totTax := RatAdd(totFed, RatMul(totInc, StateRateOf(rState))); o.total_federal_tax_e2 == Round2(totFed) && o.total_annual_tax_e2 == Round2(totTax) && o.effective_total_rate_e2 == Round2(if RatLt(Rat(0, 1), totInc) then RatDiv(totTax, totInc) else Rat(0, 1)) && o.per_quarter_e2 == Round2(RatMul(totTax, Rat(1, 4))) && o.remaining_after_ytd_e2 == Round2(RatMax(Rat(0, 1), RatSub(totTax, PlusOrZero(rYtdPaid))));
  assert o.quarters == [Quarter("Q1", "Apr 15, 2026", o.per_quarter_e2), Quarter("Q2", "Jun 15, 2026", o.per_quarter_e2), Quarter("Q3", "Sep 15, 2026", o.per_quarter_e2), Quarter("Q4", "Jan 15, 2027", o.per_quarter_e2)];
  assert var netSE := RatSub(PlusOrZero(rGross), PlusOrZero(rExpenses)); var oth := PlusOrZero(rOtherIncome); var sub := RatMul(netSE, Rat(9235, 10000)); var se := RatAdd(RatMul(RatMin(sub, Rat(184500, 1)), Rat(124, 1000)), RatMul(sub, Rat(29, 1000))); var agi := RatSub(RatAdd(netSE, oth), RatMul(se, Rat(1, 2))); var sd := if rStatus == StrVal("mfj") then 32200 else 16100; var fit := IncomeTax(RatMax(Rat(0, 1), RatSub(agi, Rat(sd, 1))), rStatus == StrVal("mfj")); var totFed := RatAdd(fit, se); var agiG := IsAgiGiven(rPriorAgi); var thr := if rStatus == StrVal("mfs") then 75000 else 150000; var hi := agiG && RatLt(Rat(thr, 1), PlusOrZero(rPriorAgi)); var inapp := rPriorFullYear == SomeBool(false) || IsPriorTaxAbsent(rPriorTax); var pTax := PlusOrZero(rPriorTax); var pUsed := !inapp && (RatLt(Rat(0, 1), pTax) || rPriorFullYear == SomeBool(true)); var shCur := RatMul(totFed, Rat(90, 100)); var shPri := RatMul(pTax, if hi then Rat(110, 100) else Rat(100, 100)); var shAmt := if pUsed then RatMin(shPri, shCur) else shCur; o.safe_harbor_total_e2 == Round2(shAmt) && o.safe_harbor_quarterly_e2 == Round2(RatMul(shAmt, Rat(1, 4)));
  assert var netSE := RatSub(PlusOrZero(rGross), PlusOrZero(rExpenses)); var sub := RatMul(netSE, Rat(9235, 10000)); var agiG := IsAgiGiven(rPriorAgi); var thr := if rStatus == StrVal("mfs") then 75000 else 150000; var hi := agiG && RatLt(Rat(thr, 1), PlusOrZero(rPriorAgi)); var inapp := rPriorFullYear == SomeBool(false) || IsPriorTaxAbsent(rPriorTax); var pUsed := !inapp && (RatLt(Rat(0, 1), PlusOrZero(rPriorTax)) || rPriorFullYear == SomeBool(true)); o.warnings == (if RatLt(Rat(184500, 1), sub) then ["SS_WAGE_BASE_EXCEEDED"] else []) + (if pUsed then ["SAFE_HARBOR_PRIOR_YEAR_APPLIED"] else []) + (if pUsed && hi then ["SAFE_HARBOR_PRIOR_YEAR_110_APPLIED"] else []) + (if pUsed && !agiG then ["SAFE_HARBOR_110_LEG_UNEVALUATED"] else []) + (if inapp then ["PRIOR_YEAR_LEG_INAPPLICABLE"] else []) + (if RatLt(Rat(0, 1), PlusOrZero(rYtdPaid)) then ["YTD_PAYMENTS_ENTERED"] else []);
}

lemma WitnessSingleBracket10()
  ensures Round2(IncomeTax(Rat(12400, 1), false)) == 124000
  ensures StateRateOf(StrVal("high")) == Rat(93, 1000)
{
  reveal IncomeTax(), BracketSlice(), TopBracketSlice(), RatAdd(), RatSub(), RatMul(), RatMin(), RatLe(), Round2(), RoundHalfUp();
}

lemma WitnessMfjBracket10()
  ensures Round2(IncomeTax(Rat(24800, 1), true)) == 248000
  ensures StateRateOf(StrVal("low")) == Rat(3, 100)
  ensures StateRateOf(StrVal("mid")) == Rat(5, 100)
{
  reveal IncomeTax(), BracketSlice(), TopBracketSlice(), RatAdd(), RatSub(), RatMul(), RatMin(), RatLe(), Round2(), RoundHalfUp();
}
