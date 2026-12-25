// Dafny model for art-223-conforming-loan-limit (v1.0.0)
// Exact rational model of FHFA Conforming Loan Limit tables for 2026 and 2027 (default 2027).
// Exact single-line ensures for every output field and every table value.

datatype Opt<T> = None | Some(val: T)
datatype Field<T> = Absent | Null | Val(val: T)
datatype Rat = Rat(num: int, den: int)
predicate ValidRat(r: Rat) { r.den > 0 }
datatype RawStr = StrFalsy | StrVal(s: string)
datatype RawYear =
  | RYMissing
  | RYNull
  | RYStr(s: string, num: Opt<Rat>)
  | RYOther(num: Opt<Rat>)

function IsWs(c: char): bool
{
  c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == (11 as char) || c == (12 as char) || c == (160 as char)
}

function TrimLeft(s: string): string
{
  if |s| == 0 then ""
  else if IsWs(s[0]) then TrimLeft(s[1..])
  else s
}

function TrimRight(s: string): string
{
  if |s| == 0 then ""
  else if IsWs(s[|s| - 1]) then TrimRight(s[..|s| - 1])
  else s
}

function TrimStr(s: string): string
{
  TrimRight(TrimLeft(s))
}

function UpperChar(c: char): char
{
  if 'a' <= c <= 'z' then ((c as int) - 32) as char else c
}

function ToUpperStr(s: string): string
{
  seq(|s|, i requires 0 <= i < |s| => UpperChar(s[i]))
}

function YearSupplied(y: RawYear): bool
{
  match y
  case RYMissing => false
  case RYNull => false
  case RYStr(s, _) => s != ""
  case RYOther(_) => true
}

function YearNum(y: RawYear): Opt<Rat>
{
  match y
  case RYMissing => None
  case RYNull => None
  case RYStr(_, n) => n
  case RYOther(n) => n
}

predicate ValidRawYear(y: RawYear)
{
  YearNum(y).Some? ==> ValidRat(YearNum(y).val)
}

function NormalizeState(st: RawStr): string
{
  if st.StrVal? then TrimStr(ToUpperStr(st.s)) else ""
}

function RatFromInt(n: int): Rat
  ensures ValidRat(RatFromInt(n))
{
  Rat(n, 1)
}

function RoundHalfUp(r: Rat): int
  requires ValidRat(r)
{
  (2 * r.num + r.den) / (2 * r.den)
}

function RatGtZero(r: Rat): bool
  requires ValidRat(r)
{
  r.num > 0
}

function RatLe(a: Rat, b: Rat): bool
  requires ValidRat(a) && ValidRat(b)
{
  a.num * b.den <= b.num * a.den
}

function RatGt(a: Rat, b: Rat): bool
  requires ValidRat(a) && ValidRat(b)
{
  a.num * b.den > b.num * a.den
}

function RatMin(a: Rat, b: Rat): Rat
  requires ValidRat(a) && ValidRat(b)
  ensures ValidRat(RatMin(a, b))
{
  if RatLe(a, b) then a else b
}

datatype Output = Output(
  error: Field<string>,
  conforming: Opt<bool>,
  super_conforming: Opt<bool>,
  jumbo: Opt<bool>,
  classification: Opt<string>,
  loan_program: string,
  loan_amount: Field<Rat>,
  applicable_limit: Field<Rat>,
  baseline_limit: Field<int>,
  area_baseline: Field<int>,
  high_cost_ceiling: Field<int>,
  limit_tier: Field<string>,
  units: Field<int>,
  year: Opt<int>,
  available_years: Field<seq<int>>,
  state_code: Field<string>,
  is_ak_hi_territory: Field<bool>,
  table_version: string,
  table_source: string,
  regulatory_basis: string,
  note: string,
  pii_note: string
)

const NOTE_BAD_YEAR: string := "Only years 2026 and 2027 are in this version-pinned table. No classification is returned for any other year: the limits are re-set annually, so answering from the wrong vintage would be silently wrong."
const NOTE_BAD_AMOUNT: string := "A positive loan_amount is required. No classification is returned without one."
const PII_NOTE_STR: string := "All inputs processed locally in your browser. No data is transmitted."

function {:opaque} DefaultYear(): int
  ensures DefaultYear() == 2027
{
  2027
}

function {:opaque} AvailableYears(): seq<int>
  ensures AvailableYears() == [2026, 2027]
{
  [2026, 2027]
}

function {:opaque} IsAvailableYear(y: int): bool
  ensures IsAvailableYear(y) == (y == 2026 || y == 2027)
{
  y == 2026 || y == 2027
}

function {:opaque} IsAkHiTerritory(state: string): bool
  ensures IsAkHiTerritory(state) == (state == "AK" || state == "HI" || state == "GU" || state == "VI")
{
  state == "AK" || state == "HI" || state == "GU" || state == "VI"
}

function {:opaque} BaselineLimit(year: int, units: int): int
  requires year == 2026 || year == 2027
  requires 1 <= units <= 4
  ensures year == 2026 && units == 1 ==> BaselineLimit(year, units) == 832750
  ensures year == 2026 && units == 2 ==> BaselineLimit(year, units) == 1066250
  ensures year == 2026 && units == 3 ==> BaselineLimit(year, units) == 1288800
  ensures year == 2026 && units == 4 ==> BaselineLimit(year, units) == 1601750
  ensures year == 2027 && units == 1 ==> BaselineLimit(year, units) == 855400
  ensures year == 2027 && units == 2 ==> BaselineLimit(year, units) == 1095250
  ensures year == 2027 && units == 3 ==> BaselineLimit(year, units) == 1323900
  ensures year == 2027 && units == 4 ==> BaselineLimit(year, units) == 1645350
{
  if year == 2026 then
    if units == 1 then 832750
    else if units == 2 then 1066250
    else if units == 3 then 1288800
    else 1601750
  else
    if units == 1 then 855400
    else if units == 2 then 1095250
    else if units == 3 then 1323900
    else 1645350
}

function {:opaque} HighCostCeiling(year: int, units: int): int
  requires year == 2026 || year == 2027
  requires 1 <= units <= 4
  ensures HighCostCeiling(year, units) == (BaselineLimit(year, units) * 3) / 2
{
  (BaselineLimit(year, units) * 3) / 2
}

function {:opaque} TableVersionFor(year: int): string
  requires year == 2026 || year == 2027
  ensures TableVersionFor(year) == (if year == 2026 then "FHFA-CLL-2026" else "FHFA-CLL-2027")
{
  if year == 2026 then "FHFA-CLL-2026" else "FHFA-CLL-2027"
}

function {:opaque} TableSourceFor(year: int): string
  requires year == 2026 || year == 2027
  ensures TableSourceFor(year) == (if year == 2026 then "FHFA Conforming Loan Limit Values for 2026 (fhfa.gov news release, 2025-11-25)" else "FHFA Conforming Loan Limit Values for 2027 (fhfa.gov news release, 2026-11-24)")
{
  if year == 2026 then
    "FHFA Conforming Loan Limit Values for 2026 (fhfa.gov news release, 2025-11-25)"
  else
    "FHFA Conforming Loan Limit Values for 2027 (fhfa.gov news release, 2026-11-24)"
}

function {:opaque} RegulatoryBasisFor(year: int): string
  requires year == 2026 || year == 2027
  ensures RegulatoryBasisFor(year) == (if year == 2026 then "12 U.S.C. \U{00a7}\U{00a7} 1454(a)(2), 1717 (as amended by HERA \U{00a7}1124); FHFA CLL notice 2025-11-25" else "12 U.S.C. \U{00a7}\U{00a7} 1454(a)(2), 1717 (as amended by HERA \U{00a7}1124); FHFA CLL notice 2026-11-24")
{
  if year == 2026 then
    "12 U.S.C. \U{00a7}\U{00a7} 1454(a)(2), 1717 (as amended by HERA \U{00a7}1124); FHFA CLL notice 2025-11-25"
  else
    "12 U.S.C. \U{00a7}\U{00a7} 1454(a)(2), 1717 (as amended by HERA \U{00a7}1124); FHFA CLL notice 2026-11-24"
}

function {:opaque} SuccessNoteFor(year: int): string
  requires year == 2026 || year == 2027
  ensures SuccessNoteFor(year) == "County-level limit sourced from the caller (county_limit_override) when provided. Baseline and ceiling values are the " + (if year == 2026 then "2026" else "2027") + " FHFA announcement. Verify high-cost designation against the FHFA county dataset for the exact limit; in AK, HI, Guam and USVI an above-baseline county limit must be supplied as an override."
{
  var yr := if year == 2026 then "2026" else "2027";
  "County-level limit sourced from the caller (county_limit_override) when provided. Baseline and ceiling values are the " + yr + " FHFA announcement. Verify high-cost designation against the FHFA county dataset for the exact limit; in AK, HI, Guam and USVI an above-baseline county limit must be supplied as an override."
}

function ClampUnits(u: int): int
  ensures ClampUnits(u) == (if u < 1 then 1 else if u > 4 then 4 else u)
{
  if u < 1 then 1 else if u > 4 then 4 else u
}

method TwinCompute(
  loanProgram: RawStr,
  yearRaw: RawYear,
  loanAmountIn: Opt<Rat>,
  unitsIn: Opt<Rat>,
  stateRaw: RawStr,
  highCostCounty: bool,
  countyLimitOverride: Opt<Rat>
) returns (o: Output)
  requires ValidRawYear(yearRaw)
  requires loanAmountIn.Some? ==> ValidRat(loanAmountIn.val)
  requires unitsIn.Some? ==> ValidRat(unitsIn.val)
  requires countyLimitOverride.Some? ==> ValidRat(countyLimitOverride.val)
  ensures o.loan_program == (if loanProgram.StrVal? then TrimStr(loanProgram.s) else "Conventional")
  ensures o.year == (if YearSupplied(yearRaw) then (if YearNum(yearRaw).Some? then Some(RoundHalfUp(YearNum(yearRaw).val)) else None) else Some(2027))
  ensures o.pii_note == PII_NOTE_STR
  ensures (o.year.None? || (o.year.val != 2026 && o.year.val != 2027)) ==> (o.error == Val("year_not_in_table") && o.conforming == None && o.super_conforming == None && o.jumbo == None && o.classification == None && o.loan_amount == Absent && o.applicable_limit == Absent && o.baseline_limit == Absent && o.area_baseline == Absent && o.high_cost_ceiling == Absent && o.limit_tier == Absent && o.units == Absent && o.available_years == Val([2026, 2027]) && o.state_code == Absent && o.is_ak_hi_territory == Absent && o.table_version == "FHFA-CLL-2027" && o.table_source == TableSourceFor(2027) && o.regulatory_basis == RegulatoryBasisFor(2027) && o.note == NOTE_BAD_YEAR)
  ensures (o.year.Some? && (o.year.val == 2026 || o.year.val == 2027) && !(loanAmountIn.Some? && RatGtZero(loanAmountIn.val))) ==> (o.error == Val("loan_amount_missing_or_non_positive") && o.conforming == None && o.super_conforming == None && o.jumbo == None && o.classification == None && o.loan_amount == Val(if loanAmountIn.Some? then loanAmountIn.val else RatFromInt(0)) && o.applicable_limit == Absent && o.baseline_limit == Absent && o.area_baseline == Absent && o.high_cost_ceiling == Absent && o.limit_tier == Absent && o.units == Absent && o.available_years == Val([2026, 2027]) && o.state_code == Absent && o.is_ak_hi_territory == Absent && o.table_version == "FHFA-CLL-2027" && o.table_source == TableSourceFor(2027) && o.regulatory_basis == RegulatoryBasisFor(2027) && o.note == NOTE_BAD_AMOUNT)
  ensures (o.year.Some? && (o.year.val == 2026 || o.year.val == 2027) && loanAmountIn.Some? && RatGtZero(loanAmountIn.val)) ==> o.error == Absent
  ensures o.error.Absent? ==> o.available_years == Absent
  ensures o.error.Absent? ==> o.loan_amount == Val(loanAmountIn.val) && ValidRat(o.loan_amount.val)
  ensures o.error.Absent? ==> o.units == Val(ClampUnits(if unitsIn.Some? then RoundHalfUp(unitsIn.val) else 1))
  ensures o.error.Absent? ==> o.state_code == (if |NormalizeState(stateRaw)| > 0 then Val(NormalizeState(stateRaw)) else Null)
  ensures o.error.Absent? ==> o.is_ak_hi_territory == Val(NormalizeState(stateRaw) == "AK" || NormalizeState(stateRaw) == "HI" || NormalizeState(stateRaw) == "GU" || NormalizeState(stateRaw) == "VI")
  ensures o.error.Absent? ==> o.baseline_limit == Val(BaselineLimit(o.year.val, o.units.val))
  ensures o.error.Absent? ==> o.high_cost_ceiling == Val((o.baseline_limit.val * 3) / 2)
  ensures o.error.Absent? ==> o.area_baseline == Val(if o.is_ak_hi_territory.val then (o.baseline_limit.val * 3) / 2 else o.baseline_limit.val)
  ensures o.error.Absent? ==> o.applicable_limit == Val(if countyLimitOverride.Some? && RatGtZero(countyLimitOverride.val) then countyLimitOverride.val else if highCostCounty && !o.is_ak_hi_territory.val then RatFromInt(o.high_cost_ceiling.val) else RatFromInt(o.area_baseline.val)) && ValidRat(o.applicable_limit.val)
  ensures o.error.Absent? ==> o.limit_tier == Val(if countyLimitOverride.Some? && RatGtZero(countyLimitOverride.val) then "county_override" else if highCostCounty && !o.is_ak_hi_territory.val then "high_cost_ceiling" else if o.is_ak_hi_territory.val then "ak_hi_territory_baseline" else "baseline")
  ensures o.error.Absent? ==> o.conforming == Some(RatLe(o.loan_amount.val, RatMin(RatFromInt(o.area_baseline.val), o.applicable_limit.val)))
  ensures o.error.Absent? ==> o.super_conforming == Some(RatGt(o.loan_amount.val, RatFromInt(o.area_baseline.val)) && RatLe(o.loan_amount.val, o.applicable_limit.val) && RatGt(o.applicable_limit.val, RatFromInt(o.area_baseline.val)))
  ensures o.error.Absent? ==> o.jumbo == Some(RatGt(o.loan_amount.val, o.applicable_limit.val))
  ensures o.error.Absent? ==> o.classification == Some(if o.jumbo.val then "jumbo" else if o.super_conforming.val then "super_conforming" else "conforming")
  ensures o.error.Absent? ==> o.table_version == (if o.year.val == 2026 then "FHFA-CLL-2026" else "FHFA-CLL-2027")
  ensures o.error.Absent? ==> o.table_source == TableSourceFor(o.year.val)
  ensures o.error.Absent? ==> o.regulatory_basis == RegulatoryBasisFor(o.year.val)
  ensures o.error.Absent? ==> o.note == SuccessNoteFor(o.year.val)
{
  var lp := if loanProgram.StrVal? then TrimStr(loanProgram.s) else "Conventional";
  var defYr := DefaultYear();
  var yrSupplied := YearSupplied(yearRaw);
  var yrNum := YearNum(yearRaw);
  var yrOpt: Opt<int> := if yrSupplied then (if yrNum.Some? then Some(RoundHalfUp(yrNum.val)) else None) else Some(defYr);

  if yrOpt.None? || !IsAvailableYear(yrOpt.val) {
    o := Output(
      Val("year_not_in_table"),
      None, None, None, None,
      lp,
      Absent, Absent, Absent, Absent, Absent, Absent, Absent,
      yrOpt,
      Val(AvailableYears()),
      Absent, Absent,
      TableVersionFor(defYr),
      TableSourceFor(defYr),
      RegulatoryBasisFor(defYr),
      NOTE_BAD_YEAR,
      PII_NOTE_STR
    );
    return;
  }

  var yr := yrOpt.val;
  var amt := if loanAmountIn.Some? then loanAmountIn.val else RatFromInt(0);
  if !RatGtZero(amt) {
    o := Output(
      Val("loan_amount_missing_or_non_positive"),
      None, None, None, None,
      lp,
      Val(amt),
      Absent, Absent, Absent, Absent, Absent, Absent,
      Some(yr),
      Val(AvailableYears()),
      Absent, Absent,
      TableVersionFor(defYr),
      TableSourceFor(defYr),
      RegulatoryBasisFor(defYr),
      NOTE_BAD_AMOUNT,
      PII_NOTE_STR
    );
    return;
  }

  var units := ClampUnits(if unitsIn.Some? then RoundHalfUp(unitsIn.val) else 1);
  var baseline := BaselineLimit(yr, units);
  var hcc := HighCostCeiling(yr, units);
  var st := NormalizeState(stateRaw);
  var isAkHi := IsAkHiTerritory(st);
  var areaBase := if isAkHi then (baseline * 3) / 2 else baseline;
  var areaBaseRat := RatFromInt(areaBase);

  var overrideAmt := if countyLimitOverride.Some? then countyLimitOverride.val else RatFromInt(0);
  var applicable: Rat;
  var tier: string;
  if RatGtZero(overrideAmt) {
    applicable := overrideAmt;
    tier := "county_override";
  } else if highCostCounty && !isAkHi {
    applicable := RatFromInt(hcc);
    tier := "high_cost_ceiling";
  } else {
    applicable := areaBaseRat;
    tier := if isAkHi then "ak_hi_territory_baseline" else "baseline";
  }

  var minBaseApp := RatMin(areaBaseRat, applicable);
  var isConforming := RatLe(amt, minBaseApp);
  var isSuper := RatGt(amt, areaBaseRat) && RatLe(amt, applicable) && RatGt(applicable, areaBaseRat);
  var isJumbo := RatGt(amt, applicable);
  var cls := if isJumbo then "jumbo" else if isSuper then "super_conforming" else "conforming";

  var stField: Field<string> := if |st| > 0 then Val(st) else Null;

  o := Output(
    Absent,
    Some(isConforming),
    Some(isSuper),
    Some(isJumbo),
    Some(cls),
    lp,
    Val(amt),
    Val(applicable),
    Val(baseline),
    Val(areaBase),
    Val(hcc),
    Val(tier),
    Val(units),
    Some(yr),
    Absent,
    stField,
    Val(isAkHi),
    TableVersionFor(yr),
    TableSourceFor(yr),
    RegulatoryBasisFor(yr),
    SuccessNoteFor(yr),
    PII_NOTE_STR
  );
}

method TwinComputeFull(
  loanProgram: RawStr,
  yearRaw: RawYear,
  loanAmountIn: Opt<Rat>,
  unitsIn: Opt<Rat>,
  stateRaw: RawStr,
  highCostCounty: bool,
  countyLimitOverride: Opt<Rat>
) returns (o: Output)
  requires ValidRawYear(yearRaw)
  requires loanAmountIn.Some? ==> ValidRat(loanAmountIn.val)
  requires unitsIn.Some? ==> ValidRat(unitsIn.val)
  requires countyLimitOverride.Some? ==> ValidRat(countyLimitOverride.val)
{
  o := TwinCompute(loanProgram, yearRaw, loanAmountIn, unitsIn, stateRaw, highCostCounty, countyLimitOverride);
}

lemma Witness2027And2026Limits()
  ensures DefaultYear() == 2027
  ensures BaselineLimit(2026, 1) == 832750 && HighCostCeiling(2026, 1) == 1249125
  ensures BaselineLimit(2026, 2) == 1066250 && HighCostCeiling(2026, 2) == 1599375
  ensures BaselineLimit(2026, 3) == 1288800 && HighCostCeiling(2026, 3) == 1933200
  ensures BaselineLimit(2026, 4) == 1601750 && HighCostCeiling(2026, 4) == 2402625
  ensures BaselineLimit(2027, 1) == 855400 && HighCostCeiling(2027, 1) == 1283100
  ensures BaselineLimit(2027, 2) == 1095250 && HighCostCeiling(2027, 2) == 1642875
  ensures BaselineLimit(2027, 3) == 1323900 && HighCostCeiling(2027, 3) == 1985850
  ensures BaselineLimit(2027, 4) == 1645350 && HighCostCeiling(2027, 4) == 2468025
{
}

lemma WitnessTerritoryAndNormalization()
  ensures IsAkHiTerritory("AK") && IsAkHiTerritory("HI") && IsAkHiTerritory("GU") && IsAkHiTerritory("VI")
  ensures !IsAkHiTerritory("CA") && !IsAkHiTerritory("")
  ensures NormalizeState(StrVal(" ak ")) == "AK"
  ensures NormalizeState(StrFalsy) == ""
  ensures !YearSupplied(RYMissing) && !YearSupplied(RYNull) && !YearSupplied(RYStr("", Some(Rat(0, 1))))
  ensures YearSupplied(RYOther(Some(Rat(2026, 1))))
{
  assert ToUpperStr(" ak ") == " AK ";
  assert TrimLeft(" AK ") == "AK ";
  assert TrimRight("AK ") == "AK";
}

method AssertSpec()
{
  var oDef := TwinCompute(StrVal("Conventional"), RYMissing, Some(Rat(1000000, 1)), Some(Rat(2, 1)), StrFalsy, false, None);
  assert oDef.error.Absent?;
  assert oDef.year == Some(2027);
  assert oDef.baseline_limit == Val(1095250);
  assert oDef.classification == Some("conforming");

  var oSmall := TwinCompute(StrVal(""), RYStr("", Some(Rat(0, 1))), Some(Rat(1, 10)), Some(Rat(1, 1)), StrVal(" ak "), false, None);
  assert oSmall.error.Absent?;
  assert oSmall.loan_program == "";
  assert oSmall.year == Some(2027);
  assert oSmall.classification == Some("conforming");

  var oBadYr := TwinCompute(StrFalsy, RYOther(Some(Rat(2028, 1))), Some(Rat(700000, 1)), Some(Rat(1, 1)), StrFalsy, false, None);
  assert oBadYr.error == Val("year_not_in_table");
  assert oBadYr.loan_program == "Conventional";
  assert oBadYr.loan_amount.Absent?;
  assert oBadYr.classification.None?;
}

// Restates every proved property of TwinCompute.
method AssertEveryProperty(loanProgram: RawStr, yearRaw: RawYear, loanAmountIn: Opt<Rat>, unitsIn: Opt<Rat>, stateRaw: RawStr, highCostCounty: bool, countyLimitOverride: Opt<Rat>)
  requires ValidRawYear(yearRaw)
  requires loanAmountIn.Some? ==> ValidRat(loanAmountIn.val)
  requires unitsIn.Some? ==> ValidRat(unitsIn.val)
  requires countyLimitOverride.Some? ==> ValidRat(countyLimitOverride.val)
{
  var o := TwinCompute(loanProgram, yearRaw, loanAmountIn, unitsIn, stateRaw, highCostCounty, countyLimitOverride);
  assert o.loan_program == (if loanProgram.StrVal? then TrimStr(loanProgram.s) else "Conventional");
  assert o.year == (if YearSupplied(yearRaw) then (if YearNum(yearRaw).Some? then Some(RoundHalfUp(YearNum(yearRaw).val)) else None) else Some(2027));
  assert o.pii_note == PII_NOTE_STR;
  assert (o.year.None? || (o.year.val != 2026 && o.year.val != 2027)) ==> (o.error == Val("year_not_in_table") && o.conforming == None && o.super_conforming == None && o.jumbo == None && o.classification == None && o.loan_amount == Absent && o.applicable_limit == Absent && o.baseline_limit == Absent && o.area_baseline == Absent && o.high_cost_ceiling == Absent && o.limit_tier == Absent && o.units == Absent && o.available_years == Val([2026, 2027]) && o.state_code == Absent && o.is_ak_hi_territory == Absent && o.table_version == "FHFA-CLL-2027" && o.table_source == TableSourceFor(2027) && o.regulatory_basis == RegulatoryBasisFor(2027) && o.note == NOTE_BAD_YEAR);
  assert (o.year.Some? && (o.year.val == 2026 || o.year.val == 2027) && !(loanAmountIn.Some? && RatGtZero(loanAmountIn.val))) ==> (o.error == Val("loan_amount_missing_or_non_positive") && o.conforming == None && o.super_conforming == None && o.jumbo == None && o.classification == None && o.loan_amount == Val(if loanAmountIn.Some? then loanAmountIn.val else RatFromInt(0)) && o.applicable_limit == Absent && o.baseline_limit == Absent && o.area_baseline == Absent && o.high_cost_ceiling == Absent && o.limit_tier == Absent && o.units == Absent && o.available_years == Val([2026, 2027]) && o.state_code == Absent && o.is_ak_hi_territory == Absent && o.table_version == "FHFA-CLL-2027" && o.table_source == TableSourceFor(2027) && o.regulatory_basis == RegulatoryBasisFor(2027) && o.note == NOTE_BAD_AMOUNT);
  assert (o.year.Some? && (o.year.val == 2026 || o.year.val == 2027) && loanAmountIn.Some? && RatGtZero(loanAmountIn.val)) ==> o.error == Absent;
  assert o.error.Absent? ==> o.available_years == Absent;
  assert o.error.Absent? ==> o.loan_amount == Val(loanAmountIn.val) && ValidRat(o.loan_amount.val);
  assert o.error.Absent? ==> o.units == Val(ClampUnits(if unitsIn.Some? then RoundHalfUp(unitsIn.val) else 1));
  assert o.error.Absent? ==> o.state_code == (if |NormalizeState(stateRaw)| > 0 then Val(NormalizeState(stateRaw)) else Null);
  assert o.error.Absent? ==> o.is_ak_hi_territory == Val(NormalizeState(stateRaw) == "AK" || NormalizeState(stateRaw) == "HI" || NormalizeState(stateRaw) == "GU" || NormalizeState(stateRaw) == "VI");
  assert o.error.Absent? ==> o.baseline_limit == Val(BaselineLimit(o.year.val, o.units.val));
  assert o.error.Absent? ==> o.high_cost_ceiling == Val((o.baseline_limit.val * 3) / 2);
  assert o.error.Absent? ==> o.area_baseline == Val(if o.is_ak_hi_territory.val then (o.baseline_limit.val * 3) / 2 else o.baseline_limit.val);
  assert o.error.Absent? ==> o.applicable_limit == Val(if countyLimitOverride.Some? && RatGtZero(countyLimitOverride.val) then countyLimitOverride.val else if highCostCounty && !o.is_ak_hi_territory.val then RatFromInt(o.high_cost_ceiling.val) else RatFromInt(o.area_baseline.val)) && ValidRat(o.applicable_limit.val);
  assert o.error.Absent? ==> o.limit_tier == Val(if countyLimitOverride.Some? && RatGtZero(countyLimitOverride.val) then "county_override" else if highCostCounty && !o.is_ak_hi_territory.val then "high_cost_ceiling" else if o.is_ak_hi_territory.val then "ak_hi_territory_baseline" else "baseline");
  assert o.error.Absent? ==> o.conforming == Some(RatLe(o.loan_amount.val, RatMin(RatFromInt(o.area_baseline.val), o.applicable_limit.val)));
  assert o.error.Absent? ==> o.super_conforming == Some(RatGt(o.loan_amount.val, RatFromInt(o.area_baseline.val)) && RatLe(o.loan_amount.val, o.applicable_limit.val) && RatGt(o.applicable_limit.val, RatFromInt(o.area_baseline.val)));
  assert o.error.Absent? ==> o.jumbo == Some(RatGt(o.loan_amount.val, o.applicable_limit.val));
  assert o.error.Absent? ==> o.classification == Some(if o.jumbo.val then "jumbo" else if o.super_conforming.val then "super_conforming" else "conforming");
  assert o.error.Absent? ==> o.table_version == (if o.year.val == 2026 then "FHFA-CLL-2026" else "FHFA-CLL-2027");
  assert o.error.Absent? ==> o.table_source == TableSourceFor(o.year.val);
  assert o.error.Absent? ==> o.regulatory_basis == RegulatoryBasisFor(o.year.val);
  assert o.error.Absent? ==> o.note == SuccessNoteFor(o.year.val);
}
