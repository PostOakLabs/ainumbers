// Model of compute(pp) for the SLATE report field validator. Each raw record
// field arrives tagged; the model decides presence, emptiness, enum membership,
// numeric coercion and date parseability. Dates are modelled for the forms
// YYYY-MM-DD and YYYY-MM-DDTHH:MM:SSZ and for strings without digits; numeric
// strings for the empty string, plain signed decimals and words. Flagged out of
// domain: any other digit-bearing date or numeric string, hour 24, and an array
// or object used as a numeric field.

datatype Report = Report(
  loan_id_present: bool, loan_id_empty: bool,
  effective_date_present: bool, effective_date_empty: bool, effective_date: seq<char>,
  rate_type_present: bool, rate_type_empty: bool, rate_type: seq<char>,
  rate_present: bool, rate_empty: bool, rate_finite: bool,
  collateral_type_present: bool, collateral_type_empty: bool, collateral_type: seq<char>,
  collateral_value_present: bool, collateral_value_empty: bool, collateral_value_finite: bool, collateral_value_nonneg: bool,
  counterparty_id_present: bool, counterparty_id_empty: bool,
  security_identifier_present: bool, security_identifier_empty: bool, security_identifier: seq<char>,
  quantity_present: bool, quantity_empty: bool, quantity_finite: bool, quantity_pos: bool,
  loan_type_present: bool, loan_type_empty: bool, loan_type: seq<char>
)

datatype Violation = Violation(
  index: int,
  structurally_valid: bool,
  missing_fields: seq<seq<char>>,
  type_errors: seq<seq<char>>
)

datatype Out = Out(
  reports_checked: int,
  reports_valid: int,
  violations: seq<Violation>,
  compliance_flags: seq<seq<char>>,
  field_spec_version: seq<char>,
  regulatory_basis: seq<char>,
  scope_note: seq<char>,
  compliance_date_note: seq<char>,
  outOfDomain: bool
)

function ReqLoanId(): seq<char> { "loan_id" }
function ReqEffectiveDate(): seq<char> { "effective_date" }
function ReqRateType(): seq<char> { "rate_type" }
function ReqRate(): seq<char> { "rate" }
function ReqCollateralType(): seq<char> { "collateral_type" }
function ReqCounterpartyId(): seq<char> { "counterparty_id" }
function ReqSecurityIdentifier(): seq<char> { "security_identifier" }
function ReqQuantity(): seq<char> { "quantity" }
function ReqLoanType(): seq<char> { "loan_type" }

function RequiredFields(): seq<seq<char>>
{
  [ReqLoanId(), ReqEffectiveDate(), ReqRateType(), ReqRate(), ReqCollateralType(),
   ReqCounterpartyId(), ReqSecurityIdentifier(), ReqQuantity(), ReqLoanType()]
}

function FlagNoReports(): seq<char> { "NO_REPORTS_SUPPLIED" }
function FlagAllValid(): seq<char> { "ALL_REPORTS_STRUCTURALLY_VALID" }
function FlagViolations(): seq<char> { "STRUCTURAL_VIOLATIONS_FOUND" }

function IsMissing(present: bool, empty: bool): bool { !present || empty }

predicate IsRateType(s: seq<char>) { s == "FLAT" || s == "REBATE" }
predicate IsCollateralType(s: seq<char>) { s == "CASH" || s == "SECURITIES" || s == "LETTER_OF_CREDIT" }
predicate IsLoanType(s: seq<char>) { s == "NEW" || s == "MODIFICATION" || s == "TERMINATION" }

predicate IsDigit(c: char) { '0' <= c <= '9' }
predicate IsAlphaNum(c: char) { ('A' <= c <= 'Z') || ('a' <= c <= 'z') || ('0' <= c <= '9') }

predicate AllAlphaNum(s: seq<char>)
{
  forall i :: 0 <= i < |s| ==> IsAlphaNum(s[i])
}

predicate IsSecurityIdentifierValid(s: seq<char>)
{
  6 <= |s| <= 12 && AllAlphaNum(s)
}

// Conservative ISO-8601 date parse model: accepts YYYY-MM-DD and YYYY-MM-DDTHH:MM:SSZ-like shapes
// sufficient for kernel fixture/domain behavior; kernel uses Date.parse finiteness.
predicate IsParseableIsoDate(s: seq<char>)
{
  (|s| == 10 && IsDigit(s[0]) && IsDigit(s[1]) && IsDigit(s[2]) && IsDigit(s[3]) && s[4] == '-' &&
   IsDigit(s[5]) && IsDigit(s[6]) && s[7] == '-' && IsDigit(s[8]) && IsDigit(s[9])) ||
  (|s| >= 20 && IsDigit(s[0]) && IsDigit(s[1]) && IsDigit(s[2]) && IsDigit(s[3]) && s[4] == '-' &&
   IsDigit(s[5]) && IsDigit(s[6]) && s[7] == '-' && IsDigit(s[8]) && IsDigit(s[9]) && s[10] == 'T')
}

function MissingFields(r: Report): seq<seq<char>>
{
  (if IsMissing(r.loan_id_present, r.loan_id_empty) then [ReqLoanId()] else []) +
  (if IsMissing(r.effective_date_present, r.effective_date_empty) then [ReqEffectiveDate()] else []) +
  (if IsMissing(r.rate_type_present, r.rate_type_empty) then [ReqRateType()] else []) +
  (if IsMissing(r.rate_present, r.rate_empty) then [ReqRate()] else []) +
  (if IsMissing(r.collateral_type_present, r.collateral_type_empty) then [ReqCollateralType()] else []) +
  (if IsMissing(r.counterparty_id_present, r.counterparty_id_empty) then [ReqCounterpartyId()] else []) +
  (if IsMissing(r.security_identifier_present, r.security_identifier_empty) then [ReqSecurityIdentifier()] else []) +
  (if IsMissing(r.quantity_present, r.quantity_empty) then [ReqQuantity()] else []) +
  (if IsMissing(r.loan_type_present, r.loan_type_empty) then [ReqLoanType()] else [])
}

function TypeErrors(r: Report): seq<seq<char>>
{
  (if r.rate_type_present && !IsRateType(r.rate_type) then ["rate_type must be one of: FLAT, REBATE"] else []) +
  (if r.collateral_type_present && !IsCollateralType(r.collateral_type) then ["collateral_type must be one of: CASH, SECURITIES, LETTER_OF_CREDIT"] else []) +
  (if r.loan_type_present && !IsLoanType(r.loan_type) then ["loan_type must be one of: NEW, MODIFICATION, TERMINATION"] else []) +
  (if r.rate_present && !r.rate_finite then ["rate must be a finite number"] else []) +
  (if r.quantity_present && !(r.quantity_finite && r.quantity_pos) then ["quantity must be a positive number"] else []) +
  (if r.collateral_value_present && !(r.collateral_value_finite && r.collateral_value_nonneg) then ["collateral_value must be a non-negative number"] else []) +
  (if r.effective_date_present && !IsParseableIsoDate(r.effective_date) then ["effective_date must be a parseable ISO-8601 date string"] else []) +
  (if r.security_identifier_present && !IsSecurityIdentifierValid(r.security_identifier) then ["security_identifier must be a 6-12 character alphanumeric string (CUSIP/ISIN-shaped)"] else [])
}

function ReportValid(r: Report): bool
{
  MissingFields(r) == [] && TypeErrors(r) == []
}

function LintReport(r: Report, idx: int): Violation
{
  var mf := MissingFields(r);
  var te := TypeErrors(r);
  Violation(idx, mf == [] && te == [], mf, te)
}

function CountValid(reports: seq<Report>, i: int): int
  requires 0 <= i <= |reports|
  decreases |reports| - i
{
  if i == |reports| then 0
  else (if ReportValid(reports[i]) then 1 else 0) + CountValid(reports, i + 1)
}

function ViolationsFrom(reports: seq<Report>, i: int): seq<Violation>
  requires 0 <= i <= |reports|
  decreases |reports| - i
{
  if i == |reports| then []
  else
    var v := LintReport(reports[i], i);
    if v.structurally_valid then ViolationsFrom(reports, i + 1)
    else [v] + ViolationsFrom(reports, i + 1)
}

lemma CountValidBound(reports: seq<Report>, i: int)
  requires 0 <= i <= |reports|
  ensures 0 <= CountValid(reports, i) <= |reports| - i
  decreases |reports| - i
{
  if i < |reports| {
    CountValidBound(reports, i + 1);
  }
}

lemma CountValidAll(reports: seq<Report>, i: int)
  requires 0 <= i <= |reports|
  requires forall j :: i <= j < |reports| ==> ReportValid(reports[j])
  ensures CountValid(reports, i) == |reports| - i
  decreases |reports| - i
{
  if i < |reports| {
    assert ReportValid(reports[i]);
    CountValidAll(reports, i + 1);
  }
}

lemma CountValidNone(reports: seq<Report>, i: int)
  requires 0 <= i <= |reports|
  requires forall j :: i <= j < |reports| ==> !ReportValid(reports[j])
  ensures CountValid(reports, i) == 0
  decreases |reports| - i
{
  if i < |reports| {
    assert !ReportValid(reports[i]);
    CountValidNone(reports, i + 1);
  }
}

lemma ViolationsFromValid(reports: seq<Report>, i: int)
  requires 0 <= i <= |reports|
  requires forall j :: i <= j < |reports| ==> ReportValid(reports[j])
  ensures ViolationsFrom(reports, i) == []
  decreases |reports| - i
{
  if i < |reports| {
    assert ReportValid(reports[i]);
    var v := LintReport(reports[i], i);
    assert v.structurally_valid;
    ViolationsFromValid(reports, i + 1);
  }
}

lemma ViolationsFromMembers(reports: seq<Report>, i: int)
  requires 0 <= i <= |reports|
  ensures forall k :: 0 <= k < |ViolationsFrom(reports, i)| ==> !ViolationsFrom(reports, i)[k].structurally_valid
  ensures forall k :: 0 <= k < |ViolationsFrom(reports, i)| ==> i <= ViolationsFrom(reports, i)[k].index < |reports|
  decreases |reports| - i
{
  if i < |reports| {
    var v := LintReport(reports[i], i);
    ViolationsFromMembers(reports, i + 1);
    if v.structurally_valid {
    } else {
      assert ViolationsFrom(reports, i) == [v] + ViolationsFrom(reports, i + 1);
      assert ViolationsFrom(reports, i)[0] == v;
      assert !v.structurally_valid;
      assert v.index == i;
      forall k | 0 <= k < |ViolationsFrom(reports, i)| ensures !ViolationsFrom(reports, i)[k].structurally_valid {
        if k == 0 { } else { assert ViolationsFrom(reports, i)[k] == ViolationsFrom(reports, i + 1)[k - 1]; }
      }
      forall k | 0 <= k < |ViolationsFrom(reports, i)| ensures i <= ViolationsFrom(reports, i)[k].index < |reports| {
        if k == 0 { } else { assert ViolationsFrom(reports, i)[k] == ViolationsFrom(reports, i + 1)[k - 1]; }
      }
    }
  }
}

// ---- raw records ----

// JNum carries the sign of a finite number; JNonFinite covers NaN and infinities.
datatype JV = JUndef | JNull | JBool(b: bool) | JNum(sign: int) | JNonFinite | JStr(s: seq<char>) | JOther

datatype Raw = Raw(
  loan_id: JV, effective_date: JV, rate_type: JV, rate: JV, collateral_type: JV,
  collateral_value: JV, counterparty_id: JV, security_identifier: JV, quantity: JV, loan_type: JV
)

datatype Input = NotArray | Items(records: seq<Raw>)

function Records(i: Input): seq<Raw> { if i.Items? then i.records else [] }

predicate Present(v: JV) { !v.JUndef? }
predicate Blank(v: JV) { v.JNull? || v == JStr("") }
function Str(v: JV): seq<char> { if v.JStr? then v.s else "" }

predicate NoDigit(s: seq<char>) { forall i :: 0 <= i < |s| ==> !IsDigit(s[i]) }
predicate AllDigits(s: seq<char>) { forall i :: 0 <= i < |s| ==> IsDigit(s[i]) }
predicate Letter(c: char) { ('A' <= c <= 'Z') || ('a' <= c <= 'z') }

predicate PlainUnsigned(s: seq<char>)
{
  0 < |s| <= 300 && IsDigit(s[0]) && IsDigit(s[|s| - 1]) &&
  ((AllDigits(s)) ||
   exists k :: 0 < k < |s| - 1 && s[k] == '.' && AllDigits(s[..k]) && AllDigits(s[k + 1..]))
}

predicate Plain(s: seq<char>) { PlainUnsigned(s) || (|s| > 0 && s[0] == '-' && PlainUnsigned(s[1..])) }

predicate ContainsInfinity(s: seq<char>)
{
  exists k {:trigger s[k..k + 8]} :: 0 <= k <= |s| - 8 && s[k..k + 8] == "Infinity"
}

predicate Word(s: seq<char>)
{
  NoDigit(s) && (exists i :: 0 <= i < |s| && Letter(s[i])) && !ContainsInfinity(s)
}

predicate NonZero(s: seq<char>) { exists i :: 0 <= i < |s| && '1' <= s[i] <= '9' }

predicate NumModelled(v: JV)
{
  !v.JOther? && (v.JStr? ==> v.s == "" || Plain(v.s) || Word(v.s))
}

// Number(v) is finite.
predicate Finite(v: JV)
{
  v.JNull? || v.JBool? || v.JNum? || (v.JStr? && (v.s == "" || Plain(v.s)))
}

// Sign of a finite Number(v).
function Sign(v: JV): int
{
  match v
  case JBool(b) => if b then 1 else 0
  case JNum(n) => n
  case JStr(s) => if !NonZero(s) then 0 else if |s| > 0 && s[0] == '-' then -1 else 1
  case _ => 0
}

function Two(a: char, b: char): int
{
  (a as int - '0' as int) * 10 + (b as int - '0' as int)
}

predicate DayShape(s: seq<char>)
{
  |s| >= 10 && IsDigit(s[0]) && IsDigit(s[1]) && IsDigit(s[2]) && IsDigit(s[3]) && s[4] == '-' &&
  IsDigit(s[5]) && IsDigit(s[6]) && s[7] == '-' && IsDigit(s[8]) && IsDigit(s[9])
}

predicate TimeShape(s: seq<char>)
{
  |s| == 20 && DayShape(s) && s[10] == 'T' && IsDigit(s[11]) && IsDigit(s[12]) && s[13] == ':' &&
  IsDigit(s[14]) && IsDigit(s[15]) && s[16] == ':' && IsDigit(s[17]) && IsDigit(s[18]) && s[19] == 'Z'
}

predicate DateModelled(s: seq<char>)
{
  NoDigit(s) || (|s| == 10 && DayShape(s)) || (TimeShape(s) && Two(s[11], s[12]) != 24)
}

predicate DateValid(s: seq<char>)
{
  DayShape(s) && 1 <= Two(s[5], s[6]) <= 12 && 1 <= Two(s[8], s[9]) <= 31 &&
  (|s| == 10 || (TimeShape(s) && Two(s[11], s[12]) <= 23 && Two(s[14], s[15]) <= 59 && Two(s[17], s[18]) <= 59))
}

function Decode(x: Raw): Report
{
  Report(
    Present(x.loan_id), Blank(x.loan_id),
    Present(x.effective_date), Blank(x.effective_date),
    if DateValid(Str(x.effective_date)) then Str(x.effective_date) else "",
    Present(x.rate_type), Blank(x.rate_type), Str(x.rate_type),
    Present(x.rate), Blank(x.rate), Finite(x.rate),
    Present(x.collateral_type), Blank(x.collateral_type), Str(x.collateral_type),
    Present(x.collateral_value), Blank(x.collateral_value), Finite(x.collateral_value), Sign(x.collateral_value) >= 0,
    Present(x.counterparty_id), Blank(x.counterparty_id),
    Present(x.security_identifier), Blank(x.security_identifier), Str(x.security_identifier),
    Present(x.quantity), Blank(x.quantity), Finite(x.quantity), Sign(x.quantity) > 0,
    Present(x.loan_type), Blank(x.loan_type), Str(x.loan_type)
  )
}

function Reports(i: Input): seq<Report>
{
  seq(|Records(i)|, k requires 0 <= k < |Records(i)| => Decode(Records(i)[k]))
}

predicate RecordModelled(x: Raw)
{
  DateModelled(Str(x.effective_date)) && NumModelled(x.rate) && NumModelled(x.quantity) && NumModelled(x.collateral_value)
}

function FieldSpecVersion(): seq<char> { "finra-rule-6540-6500-series-field-spec-2026.1" }
function RegulatoryBasis(): seq<char> { "FINRA Rule 6540 (Securities Lending and Transparency Engine reporting, implementing SEC Rule 10c-1a); Rule 6500-series field definitions (loan terms, rate, collateral type, counterparty)." }
function ScopeNote(): seq<char> { "Field-level structural validator only -- schema-validates report records against the FINRA Rule 6500-series field spec. This is explicitly NOT a full SLATE conformance engine: no cross-record consistency check, no regulatory-timeliness check. Validate-never-transmit: this tool never calls fetch, never calls an RNSA, and never simulates submission -- readiness is not submission." }
function ComplianceDateNote(): seq<char> { "SEC exemptive order (2025-12-03), issued after the Fifth Circuit remand-without-vacatur in NAPFM v. SEC (2025-08-25), sets the Rule 10c-1a reporting compliance date at 2028-09-28 -- verify against a then-current SEC.gov release before relying on this date." }

method TwinCompute(input: Input) returns (o: Out)
  ensures o.reports_checked == |Reports(input)|
  ensures o.reports_valid == CountValid(Reports(input), 0)
  ensures o.violations == ViolationsFrom(Reports(input), 0)
  ensures forall k :: 0 <= k < |o.violations| ==> !o.violations[k].structurally_valid
  ensures 0 <= o.reports_valid <= o.reports_checked
  ensures o.reports_checked == 0 ==> o.compliance_flags == [FlagNoReports()]
  ensures o.reports_checked > 0 && |o.violations| == 0 ==> o.compliance_flags == [FlagAllValid()]
  ensures o.reports_checked > 0 && |o.violations| > 0 ==> o.compliance_flags == [FlagViolations()]
  ensures forall k :: 0 <= k < |o.violations| ==> 0 <= o.violations[k].index < |Reports(input)|
{
  var reports := Reports(input);
  var checked := |reports|;
  CountValidBound(reports, 0);
  var valid := CountValid(reports, 0);
  var violations := ViolationsFrom(reports, 0);
  ViolationsFromMembers(reports, 0);
  var flags: seq<seq<char>>;
  if checked == 0 {
    flags := [FlagNoReports()];
  } else if |violations| == 0 {
    flags := [FlagAllValid()];
  } else {
    flags := [FlagViolations()];
  }
  o := Out(checked, valid, violations, flags, FieldSpecVersion(), RegulatoryBasis(), ScopeNote(), ComplianceDateNote(),
    exists k :: 0 <= k < |Records(input)| && !RecordModelled(Records(input)[k]));
}

method TwinComputeFull(input: Input) returns (o: Out)
{
  o := TwinCompute(input);
}

// ---- non-vacuous witness lemmas ----

// A fully valid report: every required field present and non-empty, enums in range,
// finite positive numbers, parseable date and an alphanumeric 9-character identifier.
function ValidReport(): Report
{
  Report(
    true, false,
    true, false, "2026-08-01",
    true, false, "FLAT",
    true, false, true,
    true, false, "CASH",
    true, false, true, true,
    true, false,
    true, false, "037833100",
    true, false, true, true,
    true, false, "NEW"
  )
}

// A report missing effective_date and carrying a non-finite rate.
function InvalidReport(): Report
{
  Report(
    true, false,
    true, true, "",
    true, false, "FLAT",
    true, false, false,
    true, false, "CASH",
    false, false, true, true,
    true, false,
    true, false, "037833100",
    true, false, true, true,
    true, false, "NEW"
  )
}

lemma WitnessValidReport()
  ensures MissingFields(ValidReport()) == []
  ensures TypeErrors(ValidReport()) == []
  ensures ReportValid(ValidReport())
  ensures LintReport(ValidReport(), 0).structurally_valid
  ensures CountValid([ValidReport()], 0) == 1
  ensures ViolationsFrom([ValidReport()], 0) == []
{
}

lemma WitnessInvalidReport()
  ensures "effective_date" in MissingFields(InvalidReport())
  ensures "rate must be a finite number" in TypeErrors(InvalidReport())
  ensures !ReportValid(InvalidReport())
  ensures !LintReport(InvalidReport(), 3).structurally_valid
  ensures |ViolationsFrom([InvalidReport()], 0)| == 1
  ensures ViolationsFrom([InvalidReport()], 0)[0].index == 0
  ensures CountValid([InvalidReport()], 0) == 0
{
}

method AssertSpec(input: Input)
{
  var o := TwinCompute(input);
  assert o.reports_checked == |Reports(input)|;
  assert o.reports_valid == CountValid(Reports(input), 0);
  assert o.violations == ViolationsFrom(Reports(input), 0);
  assert forall k :: 0 <= k < |o.violations| ==> !o.violations[k].structurally_valid;
  assert 0 <= o.reports_valid <= o.reports_checked;
  assert o.reports_checked == 0 ==> o.compliance_flags == [FlagNoReports()];
  assert o.reports_checked > 0 && |o.violations| == 0 ==> o.compliance_flags == [FlagAllValid()];
  assert o.reports_checked > 0 && |o.violations| > 0 ==> o.compliance_flags == [FlagViolations()];
  assert forall k :: 0 <= k < |o.violations| ==> 0 <= o.violations[k].index < |Reports(input)|;
}
