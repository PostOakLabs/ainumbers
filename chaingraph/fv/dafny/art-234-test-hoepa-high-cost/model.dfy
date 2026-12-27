// HOEPA High-Cost Mortgage Trigger Test (12 CFR 1026.32(a)(1)) exact-arithmetic model.

const TABLE_VERSION: seq<char> := "HOEPA-REGZ-2026-01-01"
const REFUSAL_ERROR: seq<char> := "year_not_in_table"
const REFUSAL_REG_BASIS: seq<char> := "12 CFR §1026.32(a)(1) HOEPA high-cost mortgage trigger test."
const REFUSAL_NOTE: seq<char> := "Only years 2025 and 2026 are in this version-pinned table. No verdict is returned for any other year: the points-and-fees figures are CPI-adjusted annually, so answering from the wrong vintage would be silently wrong."
const REG_BASIS: seq<char> := "12 CFR §1026.32(a)(1) HOEPA high-cost mortgage trigger test. APR trigger: §1026.32(a)(1)(i). Points-and-fees trigger: §1026.32(a)(1)(ii). Prepayment penalty trigger: §1026.32(a)(1)(iii)."
const CONSUMES_NOTE: seq<char> := "art-220 (lookup_reg_z_thresholds) supplies the HOEPA threshold table (table: hoepa). This node pins the same values for local deterministic compute."
const OUTPUT_NOTE: seq<char> := "HOEPA restrictions apply if ANY trigger is met. APOR must be supplied by caller from FFIEC weekly APOR table (ffiec.gov/ratespread). For HPML escrow requirement: use art-235 (test_hpml_escrow)."
const FR_2025: seq<char> := "FR 2024-27553, effective 2025-01-01; 12 CFR §1026.32(a)(1)(ii)"
const FR_2026: seq<char> := "FR 2025-22773, effective 2026-01-01; 12 CFR §1026.32(a)(1)(ii)"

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

datatype RawBool =
  | BoolMissing
  | BoolNull
  | BoolVal(b: bool)
  | BoolNum(isZeroOrNaN: bool)
  | BoolStr(s: seq<char>)
  | BoolOther

datatype RawStr =
  | StrMissing
  | StrNull
  | StrWrongType
  | StrVal(s: seq<char>)

datatype MaybeInt = NoInt | SomeInt(v: int)

datatype Out = Out(
  refused: bool,
  error: seq<char>,
  year: MaybeInt,
  available_years: seq<int>,
  is_high_cost: bool,
  triggers_fired: seq<seq<char>>,
  apr_trigger_met: bool,
  points_fees_trigger_met: bool,
  prepayment_penalty_trigger_met: bool,
  apr_spread_e4: int,
  apr_pct_e4: int,
  apor_pct_e4: int,
  apr_threshold_e4: int,
  apr_threshold_basis: seq<char>,
  lien_type: seq<char>,
  is_small_dwelling: bool,
  loan_amount_e2: int,
  points_and_fees_e2: int,
  points_fees_limit_e2: int,
  points_fees_limit_pct: int,
  points_fees_floor: int,
  has_prepayment_penalty: bool,
  prepayment_penalty_period_months: Rat,
  prepayment_penalty_pct_e4: int,
  pp_period_limit_months: int,
  pp_pct_limit: int,
  table_version: seq<char>,
  fr_citation: seq<char>,
  regulatory_basis: seq<char>,
  consumes: seq<char>,
  note: seq<char>
)

function IsJsSpace(c: char): bool
{
  var cp := c as int;
  (0x0009 <= cp <= 0x000D) ||
  cp == 0x0020 ||
  cp == 0x00A0 ||
  cp == 0x1680 ||
  (0x2000 <= cp <= 0x200A) ||
  cp == 0x2028 ||
  cp == 0x2029 ||
  cp == 0x202F ||
  cp == 0x205F ||
  cp == 0x3000 ||
  cp == 0xFEFF
}

function TrimLeft(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else if IsJsSpace(s[0]) then TrimLeft(s[1..])
  else s
}

function TrimRight(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else if IsJsSpace(s[|s| - 1]) then TrimRight(s[..|s| - 1])
  else s
}

function JsTrim(s: seq<char>): seq<char>
{
  TrimRight(TrimLeft(s))
}

function SafeNum(x: RawNum): Rat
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

function ToBool(x: RawBool): bool
{
  match x
  case BoolMissing => false
  case BoolNull => false
  case BoolVal(b) => b
  case BoolNum(isZeroOrNaN) => !isZeroOrNaN
  case BoolStr(s) => |s| > 0
  case BoolOther => true
}

function RoundHalfUp(num: int, den: int): int
{
  if den <= 0 then 0
  else (2 * num + den) / (2 * den)
}

function Round4(r: Rat): int
{
  RoundHalfUp(r.num * 10000, r.den)
}

function Round2(r: Rat): int
{
  RoundHalfUp(r.num * 100, r.den)
}

function DiffRound4(a: Rat, b: Rat): int
{
  if a.den <= 0 || b.den <= 0 then 0
  else RoundHalfUp((a.num * b.den - b.num * a.den) * 10000, a.den * b.den)
}

function ParseYear(x: RawNum): MaybeInt
{
  match x
  case NumMissing => SomeInt(2026)
  case NumNull => SomeInt(2026)
  case NumBool(b) => SomeInt(if b then 1 else 0)
  case NumVal(n, d) => if d > 0 then SomeInt(RoundHalfUp(n, d)) else NoInt
  case NumStr(raw, p) =>
    if raw == "" then SomeInt(2026)
    else if JsTrim(raw) == "" then SomeInt(0)
    else if p.PVal? && p.den > 0 then SomeInt(RoundHalfUp(p.num, p.den))
    else NoInt
  case _ => NoInt
}

function PfFloor(yr: int): int
{
  if yr == 2025 then 1348 else 1380
}

function PfLimitE2(loan: Rat, yr: int): int
{
  var pct5 := RoundHalfUp(loan.num * 5, loan.den);
  var floorCents := PfFloor(yr) * 100;
  var pct8 := RoundHalfUp(loan.num * 8, loan.den);
  if pct5 < floorCents then (if pct8 < floorCents then pct8 else floorCents) else pct5
}

method TwinCompute(
  rApr: RawNum,
  rApor: RawNum,
  rLien: RawStr,
  rSmallDwelling: RawBool,
  rLoan: RawNum,
  rPointsFees: RawNum,
  rHasPP: RawBool,
  rPPMonths: RawNum,
  rPPPct: RawNum,
  rYear: RawNum
) returns (o: Out)
  ensures o.year == ParseYear(rYear)
  ensures o.refused == !(o.year == SomeInt(2025) || o.year == SomeInt(2026))
  ensures o.error == (if o.refused then REFUSAL_ERROR else "")
  ensures o.available_years == (if o.refused then [2025, 2026] else [])
  ensures o.table_version == TABLE_VERSION
  ensures o.refused ==> o.regulatory_basis == REFUSAL_REG_BASIS
  ensures o.refused ==> o.note == REFUSAL_NOTE
  ensures !o.refused ==> o.lien_type == (if rLien == StrVal("subordinate") then "subordinate" else "first")
  ensures !o.refused ==> o.is_small_dwelling == ToBool(rSmallDwelling)
  ensures !o.refused ==> o.apr_pct_e4 == Round4(SafeNum(rApr))
  ensures !o.refused ==> o.apor_pct_e4 == Round4(SafeNum(rApor))
  ensures !o.refused ==> o.apr_spread_e4 == DiffRound4(SafeNum(rApr), SafeNum(rApor))
  ensures !o.refused ==> o.apr_threshold_e4 == (if o.lien_type == "subordinate" || o.is_small_dwelling then 85000 else 65000)
  ensures !o.refused ==> o.apr_threshold_basis == (if o.lien_type == "subordinate" || o.is_small_dwelling then "subordinate_lien_or_small_dwelling_8.5pp" else "first_lien_standard_6.5pp")
  ensures !o.refused ==> o.apr_trigger_met == (o.apr_spread_e4 > o.apr_threshold_e4)
  ensures !o.refused ==> o.loan_amount_e2 == Round2(SafeNum(rLoan))
  ensures !o.refused ==> o.points_and_fees_e2 == Round2(SafeNum(rPointsFees))
  ensures !o.refused ==> o.points_fees_limit_pct == 5
  ensures !o.refused ==> o.points_fees_floor == (if o.year == SomeInt(2025) then 1348 else 1380)
  ensures !o.refused ==> o.points_fees_limit_e2 == PfLimitE2(SafeNum(rLoan), o.year.v)
  ensures !o.refused ==> o.points_fees_trigger_met == (200 * SafeNum(rPointsFees).num > (2 * o.points_fees_limit_e2 + 1) * SafeNum(rPointsFees).den)
  ensures !o.refused ==> o.has_prepayment_penalty == ToBool(rHasPP)
  ensures !o.refused ==> o.prepayment_penalty_period_months == SafeNum(rPPMonths)
  ensures !o.refused ==> o.prepayment_penalty_pct_e4 == Round4(SafeNum(rPPPct))
  ensures !o.refused ==> o.pp_period_limit_months == 36
  ensures !o.refused ==> o.pp_pct_limit == 2
  ensures !o.refused ==> o.prepayment_penalty_trigger_met == (o.has_prepayment_penalty && (SafeNum(rPPMonths).num > 36 * SafeNum(rPPMonths).den || SafeNum(rPPPct).num > 2 * SafeNum(rPPPct).den))
  ensures !o.refused ==> o.triggers_fired == (if o.apr_trigger_met then ["apr_trigger"] else []) + (if o.points_fees_trigger_met then ["points_fees_trigger"] else []) + (if o.prepayment_penalty_trigger_met then ["prepayment_penalty_trigger"] else [])
  ensures !o.refused ==> o.is_high_cost == (|o.triggers_fired| > 0)
  ensures !o.refused ==> o.fr_citation == (if o.year == SomeInt(2025) then FR_2025 else FR_2026)
  ensures !o.refused ==> o.regulatory_basis == REG_BASIS
  ensures !o.refused ==> o.consumes == CONSUMES_NOTE
  ensures !o.refused ==> o.note == OUTPUT_NOTE
{
  var yr := ParseYear(rYear);
  if !(yr == SomeInt(2025) || yr == SomeInt(2026)) {
    o := Out(
      true, REFUSAL_ERROR, yr, [2025, 2026],
      false, [], false, false, false,
      0, 0, 0, 0, "", "", false,
      0, 0, 0, 0, 0,
      false, Rat(0, 1), 0, 0, 0,
      TABLE_VERSION, "", REFUSAL_REG_BASIS, "", REFUSAL_NOTE
    );
    return;
  }

  var apr := SafeNum(rApr);
  var apor := SafeNum(rApor);
  var lien := if rLien == StrVal("subordinate") then "subordinate" else "first";
  var smallDwelling := ToBool(rSmallDwelling);
  var loan := SafeNum(rLoan);
  var pf := SafeNum(rPointsFees);
  var hasPP := ToBool(rHasPP);
  var ppMonths := SafeNum(rPPMonths);
  var ppPct := SafeNum(rPPPct);

  var aprSpreadE4 := DiffRound4(apr, apor);
  var useSub := (lien == "subordinate") || smallDwelling;
  var aprThrE4 := if useSub then 85000 else 65000;
  var aprBasis := if useSub then "subordinate_lien_or_small_dwelling_8.5pp" else "first_lien_standard_6.5pp";
  var aprMet := aprSpreadE4 > aprThrE4;

  var floor := if yr.v == 2025 then 1348 else 1380;
  var pfLimitE2 := PfLimitE2(loan, yr.v);
  var pfMet := 200 * pf.num > (2 * pfLimitE2 + 1) * pf.den;

  var ppMet := hasPP && (ppMonths.num > 36 * ppMonths.den || ppPct.num > 2 * ppPct.den);

  var triggers :=
    (if aprMet then ["apr_trigger"] else []) +
    (if pfMet then ["points_fees_trigger"] else []) +
    (if ppMet then ["prepayment_penalty_trigger"] else []);
  var isHigh := |triggers| > 0;
  var frCit := if yr.v == 2025 then FR_2025 else FR_2026;

  o := Out(
    false, "", yr, [],
    isHigh, triggers, aprMet, pfMet, ppMet,
    aprSpreadE4, Round4(apr), Round4(apor), aprThrE4, aprBasis,
    lien, smallDwelling,
    Round2(loan), Round2(pf), pfLimitE2, 5, floor,
    hasPP, ppMonths, Round4(ppPct), 36, 2,
    TABLE_VERSION, frCit, REG_BASIS, CONSUMES_NOTE, OUTPUT_NOTE
  );
}

method TwinComputeFull(
  rApr: RawNum,
  rApor: RawNum,
  rLien: RawStr,
  rSmallDwelling: RawBool,
  rLoan: RawNum,
  rPointsFees: RawNum,
  rHasPP: RawBool,
  rPPMonths: RawNum,
  rPPPct: RawNum,
  rYear: RawNum
) returns (o: Out)
{
  o := TwinCompute(rApr, rApor, rLien, rSmallDwelling, rLoan, rPointsFees, rHasPP, rPPMonths, rPPPct, rYear);
}

method AssertSpec(
  rApr: RawNum,
  rApor: RawNum,
  rLien: RawStr,
  rSmallDwelling: RawBool,
  rLoan: RawNum,
  rPointsFees: RawNum,
  rHasPP: RawBool,
  rPPMonths: RawNum,
  rPPPct: RawNum,
  rYear: RawNum
)
{
  var o := TwinCompute(rApr, rApor, rLien, rSmallDwelling, rLoan, rPointsFees, rHasPP, rPPMonths, rPPPct, rYear);
  assert o.year == ParseYear(rYear);
  assert o.refused == !(o.year == SomeInt(2025) || o.year == SomeInt(2026));
  assert o.error == (if o.refused then REFUSAL_ERROR else "");
  assert o.available_years == (if o.refused then [2025, 2026] else []);
  assert o.table_version == TABLE_VERSION;
  if o.refused {
    assert o.regulatory_basis == REFUSAL_REG_BASIS;
    assert o.note == REFUSAL_NOTE;
  } else {
    assert o.lien_type == (if rLien == StrVal("subordinate") then "subordinate" else "first");
    assert o.is_small_dwelling == ToBool(rSmallDwelling);
    assert o.apr_pct_e4 == Round4(SafeNum(rApr));
    assert o.apor_pct_e4 == Round4(SafeNum(rApor));
    assert o.apr_spread_e4 == DiffRound4(SafeNum(rApr), SafeNum(rApor));
    assert o.apr_threshold_e4 == (if o.lien_type == "subordinate" || o.is_small_dwelling then 85000 else 65000);
    assert o.apr_threshold_basis == (if o.lien_type == "subordinate" || o.is_small_dwelling then "subordinate_lien_or_small_dwelling_8.5pp" else "first_lien_standard_6.5pp");
    assert o.apr_trigger_met == (o.apr_spread_e4 > o.apr_threshold_e4);
    assert o.loan_amount_e2 == Round2(SafeNum(rLoan));
    assert o.points_and_fees_e2 == Round2(SafeNum(rPointsFees));
    assert o.points_fees_limit_pct == 5;
    assert o.points_fees_floor == (if o.year == SomeInt(2025) then 1348 else 1380);
    assert o.points_fees_limit_e2 == PfLimitE2(SafeNum(rLoan), o.year.v);
    assert o.points_fees_trigger_met == (200 * SafeNum(rPointsFees).num > (2 * o.points_fees_limit_e2 + 1) * SafeNum(rPointsFees).den);
    assert o.has_prepayment_penalty == ToBool(rHasPP);
    assert o.prepayment_penalty_period_months == SafeNum(rPPMonths);
    assert o.prepayment_penalty_pct_e4 == Round4(SafeNum(rPPPct));
    assert o.pp_period_limit_months == 36;
    assert o.pp_pct_limit == 2;
    assert o.prepayment_penalty_trigger_met == (o.has_prepayment_penalty && (SafeNum(rPPMonths).num > 36 * SafeNum(rPPMonths).den || SafeNum(rPPPct).num > 2 * SafeNum(rPPPct).den));
    assert o.triggers_fired == (if o.apr_trigger_met then ["apr_trigger"] else []) + (if o.points_fees_trigger_met then ["points_fees_trigger"] else []) + (if o.prepayment_penalty_trigger_met then ["prepayment_penalty_trigger"] else []);
    assert o.is_high_cost == (|o.triggers_fired| > 0);
    assert o.fr_citation == (if o.year == SomeInt(2025) then FR_2025 else FR_2026);
    assert o.regulatory_basis == REG_BASIS;
    assert o.consumes == CONSUMES_NOTE;
    assert o.note == OUTPUT_NOTE;
  }
}

lemma WitnessAprTriggerFirstLien()
  ensures DiffRound4(Rat(125, 10), Rat(55, 10)) == 70000
  ensures PfLimitE2(Rat(400000, 1), 2026) == 2000000
{
}

lemma WitnessSmallLoan2026()
  ensures PfLimitE2(Rat(10000, 1), 2026) == 80000
  ensures PfLimitE2(Rat(20000, 1), 2026) == 138000
  ensures PfLimitE2(Rat(20000, 1), 2025) == 134800
{
}

lemma WitnessYearRefusal()
  ensures ParseYear(NumVal(2027, 1)) == SomeInt(2027)
  ensures ParseYear(NumMissing) == SomeInt(2026)
  ensures ParseYear(NumNaN) == NoInt
{
}
