// Gross-to-Net Payroll FICA & Net Pay (IRC 3101/3121) exact-arithmetic model.

const REG_2025: seq<char> := "IRC 3101/3121 (FICA, https://www.irs.gov/publications/p15); SSA 2025 Contribution and Benefit Base ($176,100 OASDI wage base, https://www.ssa.gov/oact/cola/cbb.html); IRC 3101(b)(2) Additional Medicare Tax ($200,000 employer-withholding threshold, https://www.irs.gov/publications/p15)."
const REG_2026: seq<char> := "IRC 3101/3121 (FICA, https://www.irs.gov/publications/p15); SSA 2026 Contribution and Benefit Base ($184,500 OASDI wage base, https://www.ssa.gov/oact/cola/cbb.html); IRC 3101(b)(2) Additional Medicare Tax ($200,000 employer-withholding threshold, https://www.irs.gov/publications/p15)."
const REG_2027: seq<char> := "IRC 3101/3121 (FICA, https://www.irs.gov/publications/p15); SSA 2027 Contribution and Benefit Base ($192,300 OASDI wage base, announced 14 Oct 2026, https://www.ssa.gov/oact/cola/cbb.html); IRC 3101(b)(2) Additional Medicare Tax ($200,000 employer-withholding threshold, https://www.irs.gov/publications/p15)."
const ERR_NOTE: seq<char> := "tax_year is a required input and must be one of the supported years. No payroll was computed; this kernel does not fall back to a default Social Security wage base."
const OK_NOTE: seq<char> := "Federal FICA and net pay only; not tax advice. State/local withholding and state disability/unemployment employee contributions out of scope. federal_withholding_per_period is a declared input (e.g. from compute_federal_withholding, which must be called with the same tax_year), not recomputed here."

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

datatype Out = Out(
  refused: bool,
  tax_year: seq<char>,
  net_pay_e2: int,
  fica_wages_e2: int,
  social_security_tax_e2: int,
  ss_taxable_wages_e2: int,
  medicare_tax_e2: int,
  additional_medicare_tax_e2: int,
  additional_medicare_wages_e2: int,
  fica_tax_total_e2: int,
  federal_withholding: Rat,
  pretax: Rat,
  post_tax: Rat,
  ytd_fica_after_e2: int,
  ss_wage_base: int,
  additional_medicare_threshold: int,
  constants_version: seq<char>,
  supported_tax_years: seq<seq<char>>,
  regulatory_basis: seq<char>,
  error: seq<char>,
  note: seq<char>
)

function MaxI(a: int, b: int): int { if a > b then a else b }
function MinI(a: int, b: int): int { if a < b then a else b }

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

function NonNegNum(x: RawNum): Rat
{
  var r := match x
    case NumNull => Rat(0, 1)
    case NumBool(b) => Rat(if b then 1 else 0, 1)
    case NumVal(n, d) => if d > 0 then Rat(n, d) else Rat(0, 1)
    case NumStr(raw, p) =>
      if JsTrim(raw) == "" then Rat(0, 1)
      else if p.PVal? && p.den > 0 then Rat(p.num, p.den)
      else Rat(0, 1)
    case _ => Rat(0, 1);
  if r.num < 0 then Rat(0, 1) else r
}

function {:opaque} RoundHalfUp(num: int, den: int): int
{
  if den <= 0 then 0 else (2 * num + den) / (2 * den)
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

function {:opaque} Round2(r: Rat): int
{
  if r.den <= 0 then 0 else RoundHalfUp(r.num * 100, r.den)
}

function IsSupportedYear(x: RawStr): bool
{
  x == StrVal("2025") || x == StrVal("2026") || x == StrVal("2027")
}

function SsWageBaseOf(yr: seq<char>): int
{
  if yr == "2025" then 176100
  else if yr == "2026" then 184500
  else 192300
}

function RegBasisOf(yr: seq<char>): seq<char>
{
  if yr == "2025" then REG_2025
  else if yr == "2026" then REG_2026
  else REG_2027
}

method TwinCompute(
  rTaxYear: RawStr,
  rGross: RawNum,
  rFedWith: RawNum,
  rPretax: RawNum,
  rPostTax: RawNum,
  rYtdBefore: RawNum
) returns (o: Out)
  ensures o.refused == !IsSupportedYear(rTaxYear)
  ensures o.supported_tax_years == ["2025", "2026", "2027"]
  ensures o.refused ==> o.error == "unsupported_or_missing_tax_year" && o.note == ERR_NOTE
  ensures !o.refused ==> o.tax_year == rTaxYear.s && o.constants_version == rTaxYear.s && o.error == "" && o.note == OK_NOTE
  ensures !o.refused ==> o.ss_wage_base == SsWageBaseOf(o.tax_year) && o.additional_medicare_threshold == 200000
  ensures !o.refused ==> o.regulatory_basis == RegBasisOf(o.tax_year)
  ensures !o.refused ==> o.federal_withholding == NonNegNum(rFedWith) && o.pretax == NonNegNum(rPretax) && o.post_tax == NonNegNum(rPostTax)
  ensures !o.refused ==> o.fica_wages_e2 == MaxI(0, Round2(RatSub(NonNegNum(rGross), NonNegNum(rPretax))))
  ensures !o.refused ==> o.ss_taxable_wages_e2 == MinI(o.fica_wages_e2, MaxI(0, Round2(RatSub(Rat(o.ss_wage_base, 1), NonNegNum(rYtdBefore)))))
  ensures !o.refused ==> o.social_security_tax_e2 == RoundHalfUp(o.ss_taxable_wages_e2 * 62, 1000)
  ensures !o.refused ==> o.medicare_tax_e2 == RoundHalfUp(o.fica_wages_e2 * 145, 10000)
  ensures !o.refused ==> o.ytd_fica_after_e2 == Round2(RatAdd(NonNegNum(rYtdBefore), Rat(o.fica_wages_e2, 100)))
  ensures !o.refused ==> o.additional_medicare_wages_e2 == MaxI(0, MaxI(0, o.ytd_fica_after_e2 - 20000000) - MaxI(0, Round2(RatSub(NonNegNum(rYtdBefore), Rat(200000, 1)))))
  ensures !o.refused ==> o.additional_medicare_tax_e2 == RoundHalfUp(o.additional_medicare_wages_e2 * 9, 1000)
  ensures !o.refused ==> o.fica_tax_total_e2 == o.social_security_tax_e2 + o.medicare_tax_e2 + o.additional_medicare_tax_e2
  ensures !o.refused ==> o.net_pay_e2 == MaxI(0, Round2(RatSub(RatSub(RatSub(RatSub(NonNegNum(rGross), NonNegNum(rPretax)), NonNegNum(rFedWith)), Rat(o.fica_tax_total_e2, 100)), NonNegNum(rPostTax))))
{
  if !IsSupportedYear(rTaxYear) {
    o := Out(
      true, "", 0, 0, 0, 0, 0, 0, 0, 0,
      Rat(0, 1), Rat(0, 1), Rat(0, 1), 0, 0, 0,
      "", ["2025", "2026", "2027"], "",
      "unsupported_or_missing_tax_year", ERR_NOTE
    );
    return;
  }

  var yr := rTaxYear.s;
  var ssBase := SsWageBaseOf(yr);
  var gross := NonNegNum(rGross);
  var fedWith := NonNegNum(rFedWith);
  var pretax := NonNegNum(rPretax);
  var postTax := NonNegNum(rPostTax);
  var ytdBefore := NonNegNum(rYtdBefore);

  var ficaWagesE2 := MaxI(0, Round2(RatSub(gross, pretax)));
  var ssRoomE2 := MaxI(0, Round2(RatSub(Rat(ssBase, 1), ytdBefore)));
  var ssTaxableE2 := MinI(ficaWagesE2, ssRoomE2);
  var ssTaxE2 := RoundHalfUp(ssTaxableE2 * 62, 1000);
  var medTaxE2 := RoundHalfUp(ficaWagesE2 * 145, 10000);

  var ytdAfterE2 := Round2(RatAdd(ytdBefore, Rat(ficaWagesE2, 100)));
  var priorOverE2 := MaxI(0, Round2(RatSub(ytdBefore, Rat(200000, 1))));
  var totalOverE2 := MaxI(0, ytdAfterE2 - 20000000);
  var addMedWagesE2 := MaxI(0, totalOverE2 - priorOverE2);
  var addMedTaxE2 := RoundHalfUp(addMedWagesE2 * 9, 1000);
  var ficaTotalE2 := ssTaxE2 + medTaxE2 + addMedTaxE2;

  var netPayRawE2 := Round2(RatSub(RatSub(RatSub(RatSub(gross, pretax), fedWith), Rat(ficaTotalE2, 100)), postTax));
  var netPayE2 := MaxI(0, netPayRawE2);

  o := Out(
    false, yr, netPayE2, ficaWagesE2, ssTaxE2, ssTaxableE2,
    medTaxE2, addMedTaxE2, addMedWagesE2, ficaTotalE2,
    fedWith, pretax, postTax, ytdAfterE2, ssBase, 200000,
    yr, ["2025", "2026", "2027"], RegBasisOf(yr), "", OK_NOTE
  );
}

method TwinComputeFull(
  rTaxYear: RawStr,
  rGross: RawNum,
  rFedWith: RawNum,
  rPretax: RawNum,
  rPostTax: RawNum,
  rYtdBefore: RawNum
) returns (o: Out)
{
  o := TwinCompute(rTaxYear, rGross, rFedWith, rPretax, rPostTax, rYtdBefore);
}

method AssertSpec(
  rTaxYear: RawStr,
  rGross: RawNum,
  rFedWith: RawNum,
  rPretax: RawNum,
  rPostTax: RawNum,
  rYtdBefore: RawNum
)
{
  var o := TwinCompute(rTaxYear, rGross, rFedWith, rPretax, rPostTax, rYtdBefore);
  assert o.refused == !IsSupportedYear(rTaxYear);
  assert o.supported_tax_years == ["2025", "2026", "2027"];
  if o.refused {
    assert o.error == "unsupported_or_missing_tax_year" && o.note == ERR_NOTE;
  } else {
    assert o.tax_year == rTaxYear.s && o.constants_version == rTaxYear.s;
    assert o.ss_wage_base == SsWageBaseOf(o.tax_year) && o.additional_medicare_threshold == 200000;
    assert o.fica_wages_e2 == MaxI(0, Round2(RatSub(NonNegNum(rGross), NonNegNum(rPretax))));
    assert o.ss_taxable_wages_e2 == MinI(o.fica_wages_e2, MaxI(0, Round2(RatSub(Rat(o.ss_wage_base, 1), NonNegNum(rYtdBefore)))));
    assert o.social_security_tax_e2 == RoundHalfUp(o.ss_taxable_wages_e2 * 62, 1000);
    assert o.medicare_tax_e2 == RoundHalfUp(o.fica_wages_e2 * 145, 10000);
    assert o.ytd_fica_after_e2 == Round2(RatAdd(NonNegNum(rYtdBefore), Rat(o.fica_wages_e2, 100)));
    assert o.additional_medicare_wages_e2 == MaxI(0, MaxI(0, o.ytd_fica_after_e2 - 20000000) - MaxI(0, Round2(RatSub(NonNegNum(rYtdBefore), Rat(200000, 1)))));
    assert o.additional_medicare_tax_e2 == RoundHalfUp(o.additional_medicare_wages_e2 * 9, 1000);
    assert o.fica_tax_total_e2 == o.social_security_tax_e2 + o.medicare_tax_e2 + o.additional_medicare_tax_e2;
    assert o.net_pay_e2 == MaxI(0, Round2(RatSub(RatSub(RatSub(RatSub(NonNegNum(rGross), NonNegNum(rPretax)), NonNegNum(rFedWith)), Rat(o.fica_tax_total_e2, 100)), NonNegNum(rPostTax))));
  }
}

lemma Witness2026BandRecovered()
  ensures SsWageBaseOf("2026") == 184500
  ensures RoundHalfUp(450000 * 62, 1000) == 27900
  ensures RoundHalfUp(500000 * 145, 10000) == 7250
{
  reveal RoundHalfUp();
}

lemma WitnessAdditionalMedicare2026()
  ensures SsWageBaseOf("2025") == 176100
  ensures SsWageBaseOf("2027") == 192300
  ensures RoundHalfUp(500000 * 9, 1000) == 4500
{
  reveal RoundHalfUp();
}
