// art-269-validate-w8-series-structural — Dafny model.
// Exact single-line ensures for every output field and violation item.

datatype Rat = Rat(num: int, den: int)
predicate ValidRat(r: Rat) { r.den > 0 }

datatype Opt<T> = None | Some(val: T)

datatype JsVal =
  | JsUndef
  | JsNull
  | JsStr(s: string)
  | JsNum(r: Rat, repr: string)
  | JsBool(b: bool)
  | JsOther

predicate ValidJsVal(v: JsVal)
{
  v.JsNum? ==> ValidRat(v.r)
}

datatype ViolationItem = ViolationItem(code: string, message: string)

datatype Input = Input(
  form_type: JsVal,
  chapter3_status: JsVal,
  chapter4_fatca_status: JsVal,
  treaty_country: JsVal,
  treaty_rate_pct: JsVal,
  treaty_rate_num: Opt<Rat>,
  form_date: JsVal,
  reference_date: JsVal
)

predicate ValidInput(inp: Input)
{
  ValidJsVal(inp.form_type) &&
  ValidJsVal(inp.chapter3_status) &&
  ValidJsVal(inp.chapter4_fatca_status) &&
  ValidJsVal(inp.treaty_country) &&
  ValidJsVal(inp.treaty_rate_pct) &&
  (inp.treaty_rate_num.Some? ==> ValidRat(inp.treaty_rate_num.val)) &&
  ValidJsVal(inp.form_date) &&
  ValidJsVal(inp.reference_date)
}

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

function SplitDashAcc(s: string, cur: string): seq<string>
  decreases |s|
{
  if |s| == 0 then [cur]
  else if s[0] == '-' then [cur] + SplitDashAcc(s[1..], "")
  else SplitDashAcc(s[1..], cur + [s[0]])
}

function SplitDash(s: string): seq<string>
{
  SplitDashAcc(s, "")
}

function ParseNatAcc(s: string, acc: int): Opt<int>
  decreases |s|
{
  if |s| == 0 then Some(acc)
  else if '0' <= s[0] <= '9' then ParseNatAcc(s[1..], acc * 10 + ((s[0] as int) - ('0' as int)))
  else None
}

function ParseDecInt(s: string): Opt<int>
{
  var t := TrimStr(s);
  if |t| == 0 then Some(0)
  else if t[0] == '-' then
    if |t| == 1 then None
    else
      match ParseNatAcc(t[1..], 0)
      case None => None
      case Some(v) => Some(-v)
  else if t[0] == '+' then
    if |t| == 1 then None
    else ParseNatAcc(t[1..], 0)
  else ParseNatAcc(t, 0)
}

datatype DateParse =
  | DPNone
  | DPNonInt
  | DPOk(form_year: int, ref_year: int, ref_month: int, ref_day: int)

function ParseDatePair(fdVal: JsVal, rdVal: JsVal): DateParse
{
  if IsJsTruthy(fdVal) && IsJsTruthy(rdVal) && fdVal.JsStr? && rdVal.JsStr? then
    var fd := SplitDash(fdVal.s);
    var rd := SplitDash(rdVal.s);
    if |fd| == 3 && |rd| == 3 then
      var fy := ParseDecInt(fd[0]);
      var ry := ParseDecInt(rd[0]);
      var rm := ParseDecInt(rd[1]);
      var rday := ParseDecInt(rd[2]);
      if fy.Some? && ry.Some? && rm.Some? && rday.Some? then
        DPOk(fy.val, ry.val, rm.val, rday.val)
      else
        DPNonInt
    else
      DPNone
  else
    DPNone
}

predicate IsOutsideInput(inp: Input)
{
  inp.form_type.JsOther? ||
  inp.chapter3_status.JsOther? ||
  inp.chapter4_fatca_status.JsOther? ||
  inp.treaty_country.JsOther? ||
  inp.treaty_rate_pct.JsOther? ||
  ParseDatePair(DefaultEmptyStr(inp.form_date), DefaultEmptyStr(inp.reference_date)).DPNonInt?
}

datatype Output = Output(
  is_structurally_valid: bool,
  form_type: JsVal,
  chapter3_status: JsVal,
  chapter4_fatca_status: JsVal,
  form_ch3_compatible: bool,
  ch3_ch4_consistent: bool,
  treaty_country: JsVal,
  treaty_rate_pct: JsVal,
  has_treaty_rate_expected: bool,
  treaty_rate_expected: int,
  treaty_rate_valid_state: int,
  validity_window_ok: bool,
  has_validity_expiry_date: bool,
  expiry_year: int,
  has_days_until_expiry: bool,
  days_until_expiry: int,
  violation_count: nat,
  violations: seq<ViolationItem>,
  statutory_withholding_rate_pct: int,
  table_version: string,
  table_source: string,
  regulatory_basis: string,
  pii_note: string,
  not_legal_advice: string
)

datatype Result = Ok(o: Output) | Outside

const STATUTORY_RATE: int := 30
const TABLE_VERSION: string := "IRS-W8-SERIES-CH3-CH4-2024"
const TABLE_SOURCE: string := "IRS W-8BEN Instructions (Rev. Oct 2021); IRS W-8BEN-E Instructions (Rev. Oct 2021); IRS W-8ECI, W-8EXP, W-8IMY Instructions; IRS Publication 901 US Tax Treaties dividend rates; Treas. Reg. §1.1441-1(e)(4)(ii) 3-year validity window."
const REGULATORY_BASIS: string := "Treas. Reg. §1.1441: withholding on US-source income to foreign persons. §1.1441-1(e)(4)(ii): W-8 valid 3 calendar years after signing year. FATCA §§1471-1474 Chapter 4 status requirements for W-8BEN-E. IRS Pub 901 treaty rates. ZERO PII: structural form-type/status/treaty codes only."
const PII_NOTE: string := "ZERO PII: structural form type, Ch.3/Ch.4 status codes, treaty country code, and dates only. No TIN, EIN, name, address, or real beneficial-owner data enters this kernel."
const NOT_LEGAL_ADVICE: string := "Not tax or legal advice. W-8 structural analysis requires review by qualified tax counsel; consult current IRS instructions and your withholding agent policies before certifying beneficial ownership."

function NatToStr(n: nat): string
{
  if n < 10 then ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"][n]
  else NatToStr(n / 10) + ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"][n % 10]
}

function IntToStr(n: int): string
{
  if n < 0 then "-" + NatToStr(-n) else NatToStr(n)
}

function JsValToStr(v: JsVal): string
{
  match v
  case JsUndef => "undefined"
  case JsNull => "null"
  case JsStr(s) => s
  case JsNum(_, repr) => repr
  case JsBool(b) => if b then "true" else "false"
  case JsOther => ""
}

function IsJsTruthy(v: JsVal): bool
{
  match v
  case JsUndef => false
  case JsNull => false
  case JsStr(s) => |s| > 0
  case JsNum(r, _) => r.num != 0
  case JsBool(b) => b
  case JsOther => true
}

function DefaultEmptyStr(v: JsVal): JsVal
{
  if v.JsUndef? then JsStr("") else v
}

function DefaultNull(v: JsVal): JsVal
{
  if v.JsUndef? then JsNull else v
}

function OrNull(v: JsVal): JsVal
{
  if IsJsTruthy(v) then v else JsNull
}

function TreatyCountryUpper(v: JsVal): string
{
  if v.JsStr? then ToUpperStr(v.s) else ""
}

function {:opaque} IsValidFormType(v: JsVal): bool
  ensures IsValidFormType(v) == (v.JsStr? && v.s in {"W-8BEN", "W-8BEN-E", "W-8ECI", "W-8EXP", "W-8IMY"})
{
  v.JsStr? && v.s in {"W-8BEN", "W-8BEN-E", "W-8ECI", "W-8EXP", "W-8IMY"}
}

function {:opaque} IsCh3Status(v: JsVal): bool
{
  v.JsStr? && v.s in {
    "Individual", "Corporation", "Disregarded_entity", "Partnership",
    "Simple_trust", "Grantor_trust", "Complex_trust", "Estate",
    "Government", "Central_bank", "Tax_exempt_organization",
    "Private_foundation", "International_organization",
    "Foreign_government", "U.S. branch"
  }
}

function {:opaque} IsCh4Status(v: JsVal): bool
{
  v.JsStr? && v.s in {
    "NFFE_Active", "NFFE_Passive", "FFI", "Deemed_compliant_FFI",
    "Exempt_beneficial_owner", "Nonparticipating_FFI", "Owner_documented_FFI",
    "Certified_deemed_compliant_FFI", "Participating_FFI",
    "Registered_deemed_compliant_FFI", "Sponsoring_entity", "Territory_FI",
    "Excepted_NFFE", "Direct_reporting_NFFE"
  }
}

function {:opaque} FormAllowsCh3(f: JsVal, ch3: JsVal): bool
{
  if !f.JsStr? then true
  else match f.s
  case "W-8BEN" => ch3 == JsStr("Individual")
  case "W-8BEN-E" => ch3.JsStr? && ch3.s in {
    "Corporation", "Disregarded_entity", "Partnership", "Simple_trust", "Grantor_trust",
    "Complex_trust", "Estate", "Government", "Central_bank", "Tax_exempt_organization",
    "Private_foundation", "International_organization", "Foreign_government"
  }
  case "W-8ECI" => ch3.JsStr? && ch3.s in {
    "Individual", "Corporation", "Partnership", "Simple_trust", "Grantor_trust", "Complex_trust",
    "Estate", "Government", "Central_bank", "Tax_exempt_organization", "Private_foundation"
  }
  case "W-8EXP" => ch3.JsStr? && ch3.s in {
    "Government", "Central_bank", "Tax_exempt_organization", "Private_foundation",
    "International_organization"
  }
  case "W-8IMY" => ch3.JsStr? && ch3.s in {
    "Partnership", "Simple_trust", "Grantor_trust", "Complex_trust", "Estate",
    "FFI", "Territory_FI", "U.S. branch"
  }
  case _ => true
}

function AllowedCh3ListStr(f: JsVal): string
{
  if !f.JsStr? then ""
  else match f.s
  case "W-8BEN" => "Individual"
  case "W-8BEN-E" => "Corporation, Disregarded_entity, Partnership, Simple_trust, Grantor_trust, Complex_trust, Estate, Government, Central_bank, Tax_exempt_organization, Private_foundation, International_organization, Foreign_government"
  case "W-8ECI" => "Individual, Corporation, Partnership, Simple_trust, Grantor_trust, Complex_trust, Estate, Government, Central_bank, Tax_exempt_organization, Private_foundation"
  case "W-8EXP" => "Government, Central_bank, Tax_exempt_organization, Private_foundation, International_organization"
  case "W-8IMY" => "Partnership, Simple_trust, Grantor_trust, Complex_trust, Estate, FFI, Territory_FI, U.S. branch"
  case _ => ""
}

function {:opaque} TreatyDivRate(cc: string): int
  ensures TreatyDivRate(cc) in {0, 10, 15, 20, 25, 30}
{
  if cc in {"CN", "JP", "MX", "RO", "RU"} then 10
  else if cc in {"AU", "AT", "BE", "CZ", "DK", "FI", "FR", "DE", "HU", "IS", "IE", "IT", "KZ", "LU", "NL", "NZ", "NO", "PL", "PT", "SK", "SI", "ZA", "ES", "SE", "CH", "UA", "GB"} then 15
  else if cc == "TR" then 20
  else if cc in {"CA", "IL"} then 25
  else if cc == "GR" then 30
  else 0
}

function RateLeExpected(rOpt: Opt<Rat>, expected: int): bool
  requires rOpt.Some? ==> ValidRat(rOpt.val)
{
  rOpt.Some? && rOpt.val.num <= expected * rOpt.val.den
}

method {:isolate_assertions} TwinCompute(inp: Input) returns (res: Result)
  requires ValidInput(inp)
  ensures res.Outside? <==> IsOutsideInput(inp)
  ensures res.Ok? ==> res.o.form_type == DefaultEmptyStr(inp.form_type) && res.o.chapter3_status == DefaultEmptyStr(inp.chapter3_status) && res.o.chapter4_fatca_status == DefaultEmptyStr(inp.chapter4_fatca_status)
  ensures res.Ok? ==> res.o.treaty_country == OrNull(DefaultNull(inp.treaty_country)) && res.o.treaty_rate_pct == OrNull(DefaultNull(inp.treaty_rate_pct))
  ensures res.Ok? ==> res.o.statutory_withholding_rate_pct == 30
  ensures res.Ok? ==> res.o.table_version == "IRS-W8-SERIES-CH3-CH4-2024"
  ensures res.Ok? ==> res.o.table_source == "IRS W-8BEN Instructions (Rev. Oct 2021); IRS W-8BEN-E Instructions (Rev. Oct 2021); IRS W-8ECI, W-8EXP, W-8IMY Instructions; IRS Publication 901 US Tax Treaties dividend rates; Treas. Reg. §1.1441-1(e)(4)(ii) 3-year validity window."
  ensures res.Ok? ==> res.o.regulatory_basis == "Treas. Reg. §1.1441: withholding on US-source income to foreign persons. §1.1441-1(e)(4)(ii): W-8 valid 3 calendar years after signing year. FATCA §§1471-1474 Chapter 4 status requirements for W-8BEN-E. IRS Pub 901 treaty rates. ZERO PII: structural form-type/status/treaty codes only."
  ensures res.Ok? ==> res.o.pii_note == "ZERO PII: structural form type, Ch.3/Ch.4 status codes, treaty country code, and dates only. No TIN, EIN, name, address, or real beneficial-owner data enters this kernel."
  ensures res.Ok? ==> res.o.not_legal_advice == "Not tax or legal advice. W-8 structural analysis requires review by qualified tax counsel; consult current IRS instructions and your withholding agent policies before certifying beneficial ownership."
  ensures res.Ok? ==> res.o.form_ch3_compatible == FormAllowsCh3(res.o.form_type, res.o.chapter3_status)
  ensures res.Ok? ==> res.o.ch3_ch4_consistent == (!((res.o.chapter3_status == JsStr("Individual") && IsJsTruthy(res.o.chapter4_fatca_status) && !(res.o.chapter4_fatca_status.JsStr? && res.o.chapter4_fatca_status.s in {"NFFE_Active", "NFFE_Passive", "Excepted_NFFE"}) && res.o.form_type == JsStr("W-8BEN-E")) || (res.o.chapter4_fatca_status.JsStr? && res.o.chapter4_fatca_status.s in {"FFI", "Participating_FFI", "Nonparticipating_FFI"} && res.o.chapter3_status.JsStr? && res.o.chapter3_status.s in {"Individual", "Estate"})))
  ensures res.Ok? ==> res.o.has_validity_expiry_date == ParseDatePair(DefaultEmptyStr(inp.form_date), DefaultEmptyStr(inp.reference_date)).DPOk? && res.o.has_days_until_expiry == ParseDatePair(DefaultEmptyStr(inp.form_date), DefaultEmptyStr(inp.reference_date)).DPOk?
  ensures res.Ok? ==> res.o.expiry_year == (if ParseDatePair(DefaultEmptyStr(inp.form_date), DefaultEmptyStr(inp.reference_date)).DPOk? then ParseDatePair(DefaultEmptyStr(inp.form_date), DefaultEmptyStr(inp.reference_date)).form_year + 3 else 0)
  ensures res.Ok? ==> res.o.validity_window_ok == (var dp := ParseDatePair(DefaultEmptyStr(inp.form_date), DefaultEmptyStr(inp.reference_date)); dp.DPOk? && (dp.ref_year < dp.form_year + 3 || (dp.ref_year == dp.form_year + 3 && (dp.ref_month < 12 || (dp.ref_month == 12 && dp.ref_day <= 31)))))
  ensures res.Ok? ==> res.o.days_until_expiry == (var dp := ParseDatePair(DefaultEmptyStr(inp.form_date), DefaultEmptyStr(inp.reference_date)); if dp.DPOk? then ((dp.form_year + 3) * 365 + 12 * 30 + 31) - (dp.ref_year * 365 + dp.ref_month * 30 + dp.ref_day) else 0)
  ensures res.Ok? ==> res.o.has_treaty_rate_expected == (IsJsTruthy(DefaultNull(inp.treaty_country)) && !DefaultNull(inp.treaty_rate_pct).JsNull? && TreatyDivRate(TreatyCountryUpper(DefaultNull(inp.treaty_country))) > 0)
  ensures res.Ok? ==> res.o.treaty_rate_expected == (if res.o.has_treaty_rate_expected then TreatyDivRate(TreatyCountryUpper(DefaultNull(inp.treaty_country))) else 0)
  ensures res.Ok? ==> res.o.treaty_rate_valid_state == (if res.o.has_treaty_rate_expected then (if RateLeExpected(inp.treaty_rate_num, TreatyDivRate(TreatyCountryUpper(DefaultNull(inp.treaty_country)))) then 1 else 0) else -1)
  ensures res.Ok? ==> res.o.violations == (if !IsValidFormType(res.o.form_type) then [ViolationItem("INVALID_FORM_TYPE", "form_type \"" + JsValToStr(res.o.form_type) + "\" not in W-8 series")] else []) + (if !IsCh3Status(res.o.chapter3_status) then [ViolationItem("INVALID_CH3_STATUS", "chapter3_status \"" + JsValToStr(res.o.chapter3_status) + "\" not recognized")] else []) + (if (res.o.form_type == JsStr("W-8BEN-E") || res.o.form_type == JsStr("W-8ECI")) && !IsCh4Status(res.o.chapter4_fatca_status) then [ViolationItem("INVALID_CH4_STATUS", "chapter4_fatca_status \"" + JsValToStr(res.o.chapter4_fatca_status) + "\" not recognized for " + JsValToStr(res.o.form_type))] else []) + (if !res.o.form_ch3_compatible then [ViolationItem("FORM_CH3_MISMATCH", JsValToStr(res.o.form_type) + " requires Ch.3 status in {" + AllowedCh3ListStr(res.o.form_type) + "}, got \"" + JsValToStr(res.o.chapter3_status) + "\"")] else []) + (if res.o.chapter3_status == JsStr("Individual") && IsJsTruthy(res.o.chapter4_fatca_status) && !(res.o.chapter4_fatca_status.JsStr? && res.o.chapter4_fatca_status.s in {"NFFE_Active", "NFFE_Passive", "Excepted_NFFE"}) && res.o.form_type == JsStr("W-8BEN-E") then [ViolationItem("CH3_CH4_INCONSISTENT", "W-8BEN-E is for entities; Individual Ch.3 status should use W-8BEN")] else []) + (if res.o.chapter4_fatca_status.JsStr? && res.o.chapter4_fatca_status.s in {"FFI", "Participating_FFI", "Nonparticipating_FFI"} && res.o.chapter3_status.JsStr? && res.o.chapter3_status.s in {"Individual", "Estate"} then [ViolationItem("CH3_CH4_INCONSISTENT", "FFI Ch.4 status is incompatible with " + JsValToStr(res.o.chapter3_status) + " Ch.3 status")] else []) + (if !res.o.validity_window_ok && IsJsTruthy(DefaultEmptyStr(inp.form_date)) && IsJsTruthy(DefaultEmptyStr(inp.reference_date)) then [ViolationItem("VALIDITY_EXPIRED", "W-8 form dated " + JsValToStr(DefaultEmptyStr(inp.form_date)) + " expired on " + (if res.o.has_validity_expiry_date then IntToStr(res.o.expiry_year) + "-12-31" else "null") + "; re-collect from payee")] else []) + (if res.o.has_treaty_rate_expected && res.o.treaty_rate_valid_state == 0 then [ViolationItem("TREATY_RATE_EXCEEDS_EXPECTED", "treaty_rate_pct " + JsValToStr(DefaultNull(inp.treaty_rate_pct)) + "% for " + JsValToStr(DefaultNull(inp.treaty_country)) + " exceeds IRS Pub 901 dividend rate " + IntToStr(res.o.treaty_rate_expected) + "% (verify income type)")] else []) + (if IsJsTruthy(DefaultNull(inp.treaty_country)) && DefaultNull(inp.treaty_rate_pct).JsNull? then [ViolationItem("TREATY_RATE_MISSING", "treaty_country " + JsValToStr(DefaultNull(inp.treaty_country)) + " specified but treaty_rate_pct not provided")] else [])
  ensures res.Ok? ==> res.o.violation_count == |res.o.violations|
  ensures res.Ok? ==> res.o.is_structurally_valid == (res.o.violation_count == 0)
{
  if IsOutsideInput(inp) {
    return Outside;
  }

  var ft := DefaultEmptyStr(inp.form_type);
  var ch3 := DefaultEmptyStr(inp.chapter3_status);
  var ch4 := DefaultEmptyStr(inp.chapter4_fatca_status);
  var tc := DefaultNull(inp.treaty_country);
  var tr := DefaultNull(inp.treaty_rate_pct);
  var fdVal := DefaultEmptyStr(inp.form_date);
  var rdVal := DefaultEmptyStr(inp.reference_date);

  var viols: seq<ViolationItem> := [];
  if !IsValidFormType(ft) {
    viols := viols + [ViolationItem("INVALID_FORM_TYPE", "form_type \"" + JsValToStr(ft) + "\" not in W-8 series")];
  }
  var v1 := if !IsValidFormType(ft) then [ViolationItem("INVALID_FORM_TYPE", "form_type \"" + JsValToStr(ft) + "\" not in W-8 series")] else [];
  assert viols == v1;

  if !IsCh3Status(ch3) {
    viols := viols + [ViolationItem("INVALID_CH3_STATUS", "chapter3_status \"" + JsValToStr(ch3) + "\" not recognized")];
  }
  var v2 := v1 + (if !IsCh3Status(ch3) then [ViolationItem("INVALID_CH3_STATUS", "chapter3_status \"" + JsValToStr(ch3) + "\" not recognized")] else []);
  assert viols == v2;

  if ft == JsStr("W-8BEN-E") || ft == JsStr("W-8ECI") {
    if !IsCh4Status(ch4) {
      viols := viols + [ViolationItem("INVALID_CH4_STATUS", "chapter4_fatca_status \"" + JsValToStr(ch4) + "\" not recognized for " + JsValToStr(ft))];
    }
  }
  var v3 := v2 + (if (ft == JsStr("W-8BEN-E") || ft == JsStr("W-8ECI")) && !IsCh4Status(ch4) then [ViolationItem("INVALID_CH4_STATUS", "chapter4_fatca_status \"" + JsValToStr(ch4) + "\" not recognized for " + JsValToStr(ft))] else []);
  assert viols == v3;

  var formCh3Ok := FormAllowsCh3(ft, ch3);
  if !formCh3Ok {
    viols := viols + [ViolationItem("FORM_CH3_MISMATCH", JsValToStr(ft) + " requires Ch.3 status in {" + AllowedCh3ListStr(ft) + "}, got \"" + JsValToStr(ch3) + "\"")];
  }
  var v4 := v3 + (if !formCh3Ok then [ViolationItem("FORM_CH3_MISMATCH", JsValToStr(ft) + " requires Ch.3 status in {" + AllowedCh3ListStr(ft) + "}, got \"" + JsValToStr(ch3) + "\"")] else []);
  assert viols == v4;

  var ch3Ch4Ok := true;
  if ch3 == JsStr("Individual") && IsJsTruthy(ch4) && !(ch4.JsStr? && ch4.s in {"NFFE_Active", "NFFE_Passive", "Excepted_NFFE"}) {
    if ft == JsStr("W-8BEN-E") {
      ch3Ch4Ok := false;
      viols := viols + [ViolationItem("CH3_CH4_INCONSISTENT", "W-8BEN-E is for entities; Individual Ch.3 status should use W-8BEN")];
    }
  }
  var v5 := v4 + (if ch3 == JsStr("Individual") && IsJsTruthy(ch4) && !(ch4.JsStr? && ch4.s in {"NFFE_Active", "NFFE_Passive", "Excepted_NFFE"}) && ft == JsStr("W-8BEN-E") then [ViolationItem("CH3_CH4_INCONSISTENT", "W-8BEN-E is for entities; Individual Ch.3 status should use W-8BEN")] else []);
  assert viols == v5;

  if ch4.JsStr? && ch4.s in {"FFI", "Participating_FFI", "Nonparticipating_FFI"} && ch3.JsStr? && ch3.s in {"Individual", "Estate"} {
    ch3Ch4Ok := false;
    viols := viols + [ViolationItem("CH3_CH4_INCONSISTENT", "FFI Ch.4 status is incompatible with " + JsValToStr(ch3) + " Ch.3 status")];
  }
  var v6 := v5 + (if ch4.JsStr? && ch4.s in {"FFI", "Participating_FFI", "Nonparticipating_FFI"} && ch3.JsStr? && ch3.s in {"Individual", "Estate"} then [ViolationItem("CH3_CH4_INCONSISTENT", "FFI Ch.4 status is incompatible with " + JsValToStr(ch3) + " Ch.3 status")] else []);
  assert viols == v6;

  var valOk := false;
  var hasExp := false;
  var expY := 0;
  var hasDays := false;
  var days := 0;
  var dp := ParseDatePair(fdVal, rdVal);
  if dp.DPOk? {
    expY := dp.form_year + 3;
    hasExp := true;
    valOk := (dp.ref_year < expY) || (dp.ref_year == expY && (dp.ref_month < 12 || (dp.ref_month == 12 && dp.ref_day <= 31)));
    hasDays := true;
    days := (expY * 365 + 12 * 30 + 31) - (dp.ref_year * 365 + dp.ref_month * 30 + dp.ref_day);
  }
  if !valOk && IsJsTruthy(fdVal) && IsJsTruthy(rdVal) {
    var expStr := if hasExp then IntToStr(expY) + "-12-31" else "null";
    viols := viols + [ViolationItem("VALIDITY_EXPIRED", "W-8 form dated " + JsValToStr(fdVal) + " expired on " + expStr + "; re-collect from payee")];
  }
  var v7 := v6 + (if !valOk && IsJsTruthy(fdVal) && IsJsTruthy(rdVal) then [ViolationItem("VALIDITY_EXPIRED", "W-8 form dated " + JsValToStr(fdVal) + " expired on " + (if hasExp then IntToStr(expY) + "-12-31" else "null") + "; re-collect from payee")] else []);
  assert viols == v7;

  var hasTrExp := false;
  var trExp := 0;
  var trState := -1;
  if IsJsTruthy(tc) && !tr.JsNull? {
    var rate := TreatyDivRate(TreatyCountryUpper(tc));
    if rate > 0 {
      hasTrExp := true;
      trExp := rate;
      if RateLeExpected(inp.treaty_rate_num, rate) {
        trState := 1;
      } else {
        trState := 0;
        viols := viols + [ViolationItem("TREATY_RATE_EXCEEDS_EXPECTED", "treaty_rate_pct " + JsValToStr(tr) + "% for " + JsValToStr(tc) + " exceeds IRS Pub 901 dividend rate " + IntToStr(rate) + "% (verify income type)")];
      }
    }
  } else if IsJsTruthy(tc) && tr.JsNull? {
    viols := viols + [ViolationItem("TREATY_RATE_MISSING", "treaty_country " + JsValToStr(tc) + " specified but treaty_rate_pct not provided")];
  }
  var v8 := v7 + (if hasTrExp && trState == 0 then [ViolationItem("TREATY_RATE_EXCEEDS_EXPECTED", "treaty_rate_pct " + JsValToStr(tr) + "% for " + JsValToStr(tc) + " exceeds IRS Pub 901 dividend rate " + IntToStr(trExp) + "% (verify income type)")] else []) + (if IsJsTruthy(tc) && tr.JsNull? then [ViolationItem("TREATY_RATE_MISSING", "treaty_country " + JsValToStr(tc) + " specified but treaty_rate_pct not provided")] else []);
  assert viols == v8;

  res := Ok(Output(
    |viols| == 0,
    ft, ch3, ch4,
    formCh3Ok,
    ch3Ch4Ok,
    OrNull(tc),
    OrNull(tr),
    hasTrExp,
    trExp,
    trState,
    valOk,
    hasExp,
    expY,
    hasDays,
    days,
    |viols|,
    viols,
    STATUTORY_RATE,
    TABLE_VERSION,
    TABLE_SOURCE,
    REGULATORY_BASIS,
    PII_NOTE,
    NOT_LEGAL_ADVICE
  ));
}

method TwinComputeFull(inp: Input) returns (res: Result)
  requires ValidInput(inp)
{
  res := TwinCompute(inp);
}

method AssertSpec(inp: Input) returns (res: Result)
  requires ValidInput(inp)
{
  res := TwinCompute(inp);
  assert res.Outside? <==> IsOutsideInput(inp);
  if res.Ok? {
    assert res.o.is_structurally_valid == (res.o.violation_count == 0);
    assert res.o.statutory_withholding_rate_pct == 30;
    assert res.o.table_source == TABLE_SOURCE;
    assert res.o.regulatory_basis == REGULATORY_BASIS;
    assert res.o.pii_note == PII_NOTE;
    assert res.o.not_legal_advice == NOT_LEGAL_ADVICE;
  }
}

lemma WitnessTreatyRates()
  ensures TreatyDivRate("GB") == 15 && TreatyDivRate("CN") == 10 && TreatyDivRate("TR") == 20 && TreatyDivRate("CA") == 25 && TreatyDivRate("GR") == 30 && TreatyDivRate("ZZ") == 0
  ensures TreatyCountryUpper(JsStr("gb")) == "GB"
{
  reveal TreatyDivRate();
  assert ToUpperStr("gb") == "GB";
}

lemma WitnessFormCh3()
  ensures FormAllowsCh3(JsStr("W-8BEN"), JsStr("Individual")) && !FormAllowsCh3(JsStr("W-8BEN-E"), JsStr("Individual"))
  ensures ParseDecInt("2024") == Some(2024) && ParseDecInt("abc") == None
{
  reveal FormAllowsCh3();
  assert TrimStr("2024") == "2024";
  assert ParseNatAcc("2024", 0) == Some(2024);
  assert TrimStr("abc") == "abc";
}

// Restates every proved property of TwinCompute.
method AssertEveryProperty(inp: Input)
  requires ValidInput(inp)
{
  var res := TwinCompute(inp);
  assert res.Outside? <==> IsOutsideInput(inp);
  assert res.Ok? ==> res.o.form_type == DefaultEmptyStr(inp.form_type) && res.o.chapter3_status == DefaultEmptyStr(inp.chapter3_status) && res.o.chapter4_fatca_status == DefaultEmptyStr(inp.chapter4_fatca_status);
  assert res.Ok? ==> res.o.treaty_country == OrNull(DefaultNull(inp.treaty_country)) && res.o.treaty_rate_pct == OrNull(DefaultNull(inp.treaty_rate_pct));
  assert res.Ok? ==> res.o.statutory_withholding_rate_pct == 30;
  assert res.Ok? ==> res.o.table_version == "IRS-W8-SERIES-CH3-CH4-2024";
  assert res.Ok? ==> res.o.table_source == "IRS W-8BEN Instructions (Rev. Oct 2021); IRS W-8BEN-E Instructions (Rev. Oct 2021); IRS W-8ECI, W-8EXP, W-8IMY Instructions; IRS Publication 901 US Tax Treaties dividend rates; Treas. Reg. §1.1441-1(e)(4)(ii) 3-year validity window.";
  assert res.Ok? ==> res.o.regulatory_basis == "Treas. Reg. §1.1441: withholding on US-source income to foreign persons. §1.1441-1(e)(4)(ii): W-8 valid 3 calendar years after signing year. FATCA §§1471-1474 Chapter 4 status requirements for W-8BEN-E. IRS Pub 901 treaty rates. ZERO PII: structural form-type/status/treaty codes only.";
  assert res.Ok? ==> res.o.pii_note == "ZERO PII: structural form type, Ch.3/Ch.4 status codes, treaty country code, and dates only. No TIN, EIN, name, address, or real beneficial-owner data enters this kernel.";
  assert res.Ok? ==> res.o.not_legal_advice == "Not tax or legal advice. W-8 structural analysis requires review by qualified tax counsel; consult current IRS instructions and your withholding agent policies before certifying beneficial ownership.";
  assert res.Ok? ==> res.o.form_ch3_compatible == FormAllowsCh3(res.o.form_type, res.o.chapter3_status);
  assert res.Ok? ==> res.o.ch3_ch4_consistent == (!((res.o.chapter3_status == JsStr("Individual") && IsJsTruthy(res.o.chapter4_fatca_status) && !(res.o.chapter4_fatca_status.JsStr? && res.o.chapter4_fatca_status.s in {"NFFE_Active", "NFFE_Passive", "Excepted_NFFE"}) && res.o.form_type == JsStr("W-8BEN-E")) || (res.o.chapter4_fatca_status.JsStr? && res.o.chapter4_fatca_status.s in {"FFI", "Participating_FFI", "Nonparticipating_FFI"} && res.o.chapter3_status.JsStr? && res.o.chapter3_status.s in {"Individual", "Estate"})));
  assert res.Ok? ==> res.o.has_validity_expiry_date == ParseDatePair(DefaultEmptyStr(inp.form_date), DefaultEmptyStr(inp.reference_date)).DPOk? && res.o.has_days_until_expiry == ParseDatePair(DefaultEmptyStr(inp.form_date), DefaultEmptyStr(inp.reference_date)).DPOk?;
  assert res.Ok? ==> res.o.expiry_year == (if ParseDatePair(DefaultEmptyStr(inp.form_date), DefaultEmptyStr(inp.reference_date)).DPOk? then ParseDatePair(DefaultEmptyStr(inp.form_date), DefaultEmptyStr(inp.reference_date)).form_year + 3 else 0);
  assert res.Ok? ==> res.o.validity_window_ok == (var dp := ParseDatePair(DefaultEmptyStr(inp.form_date), DefaultEmptyStr(inp.reference_date)); dp.DPOk? && (dp.ref_year < dp.form_year + 3 || (dp.ref_year == dp.form_year + 3 && (dp.ref_month < 12 || (dp.ref_month == 12 && dp.ref_day <= 31)))));
  assert res.Ok? ==> res.o.days_until_expiry == (var dp := ParseDatePair(DefaultEmptyStr(inp.form_date), DefaultEmptyStr(inp.reference_date)); if dp.DPOk? then ((dp.form_year + 3) * 365 + 12 * 30 + 31) - (dp.ref_year * 365 + dp.ref_month * 30 + dp.ref_day) else 0);
  assert res.Ok? ==> res.o.has_treaty_rate_expected == (IsJsTruthy(DefaultNull(inp.treaty_country)) && !DefaultNull(inp.treaty_rate_pct).JsNull? && TreatyDivRate(TreatyCountryUpper(DefaultNull(inp.treaty_country))) > 0);
  assert res.Ok? ==> res.o.treaty_rate_expected == (if res.o.has_treaty_rate_expected then TreatyDivRate(TreatyCountryUpper(DefaultNull(inp.treaty_country))) else 0);
  assert res.Ok? ==> res.o.treaty_rate_valid_state == (if res.o.has_treaty_rate_expected then (if RateLeExpected(inp.treaty_rate_num, TreatyDivRate(TreatyCountryUpper(DefaultNull(inp.treaty_country)))) then 1 else 0) else -1);
  assert res.Ok? ==> res.o.violations == (if !IsValidFormType(res.o.form_type) then [ViolationItem("INVALID_FORM_TYPE", "form_type \"" + JsValToStr(res.o.form_type) + "\" not in W-8 series")] else []) + (if !IsCh3Status(res.o.chapter3_status) then [ViolationItem("INVALID_CH3_STATUS", "chapter3_status \"" + JsValToStr(res.o.chapter3_status) + "\" not recognized")] else []) + (if (res.o.form_type == JsStr("W-8BEN-E") || res.o.form_type == JsStr("W-8ECI")) && !IsCh4Status(res.o.chapter4_fatca_status) then [ViolationItem("INVALID_CH4_STATUS", "chapter4_fatca_status \"" + JsValToStr(res.o.chapter4_fatca_status) + "\" not recognized for " + JsValToStr(res.o.form_type))] else []) + (if !res.o.form_ch3_compatible then [ViolationItem("FORM_CH3_MISMATCH", JsValToStr(res.o.form_type) + " requires Ch.3 status in {" + AllowedCh3ListStr(res.o.form_type) + "}, got \"" + JsValToStr(res.o.chapter3_status) + "\"")] else []) + (if res.o.chapter3_status == JsStr("Individual") && IsJsTruthy(res.o.chapter4_fatca_status) && !(res.o.chapter4_fatca_status.JsStr? && res.o.chapter4_fatca_status.s in {"NFFE_Active", "NFFE_Passive", "Excepted_NFFE"}) && res.o.form_type == JsStr("W-8BEN-E") then [ViolationItem("CH3_CH4_INCONSISTENT", "W-8BEN-E is for entities; Individual Ch.3 status should use W-8BEN")] else []) + (if res.o.chapter4_fatca_status.JsStr? && res.o.chapter4_fatca_status.s in {"FFI", "Participating_FFI", "Nonparticipating_FFI"} && res.o.chapter3_status.JsStr? && res.o.chapter3_status.s in {"Individual", "Estate"} then [ViolationItem("CH3_CH4_INCONSISTENT", "FFI Ch.4 status is incompatible with " + JsValToStr(res.o.chapter3_status) + " Ch.3 status")] else []) + (if !res.o.validity_window_ok && IsJsTruthy(DefaultEmptyStr(inp.form_date)) && IsJsTruthy(DefaultEmptyStr(inp.reference_date)) then [ViolationItem("VALIDITY_EXPIRED", "W-8 form dated " + JsValToStr(DefaultEmptyStr(inp.form_date)) + " expired on " + (if res.o.has_validity_expiry_date then IntToStr(res.o.expiry_year) + "-12-31" else "null") + "; re-collect from payee")] else []) + (if res.o.has_treaty_rate_expected && res.o.treaty_rate_valid_state == 0 then [ViolationItem("TREATY_RATE_EXCEEDS_EXPECTED", "treaty_rate_pct " + JsValToStr(DefaultNull(inp.treaty_rate_pct)) + "% for " + JsValToStr(DefaultNull(inp.treaty_country)) + " exceeds IRS Pub 901 dividend rate " + IntToStr(res.o.treaty_rate_expected) + "% (verify income type)")] else []) + (if IsJsTruthy(DefaultNull(inp.treaty_country)) && DefaultNull(inp.treaty_rate_pct).JsNull? then [ViolationItem("TREATY_RATE_MISSING", "treaty_country " + JsValToStr(DefaultNull(inp.treaty_country)) + " specified but treaty_rate_pct not provided")] else []);
  assert res.Ok? ==> res.o.violation_count == |res.o.violations|;
  assert res.Ok? ==> res.o.is_structurally_valid == (res.o.violation_count == 0);
}
