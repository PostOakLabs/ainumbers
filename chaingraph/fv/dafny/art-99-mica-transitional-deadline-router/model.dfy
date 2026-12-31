// art-99-mica-transitional-deadline-router -- exact-integer Dafny twin.
// Mirrors compute(pp) of the pinned kernel (v1.2.0), including the granted/refused
// limb added after the original model was written:
//   - as_of must be a string in the /^\d{4}-\d{2}-\d{2}$/ shape that Date.parse
//     accepts. V8's ISO parser accepts month 01..12 and day 01..31 and
//     normalizes day overflow (2026-02-30 is 2026-03-02), so calendar
//     normalization is built into the day-number formula below.
//   - window_months = Math.round((end - as_of) / 30.44) with the end fixed at
//     2026-07-01 when no decision date is effective, and at min(declared,
//     2026-07-01) when a granted/refused status with a usable decision date is
//     given. 30.44 = 761/25, so the exact integer form is
//     floor((100 * days + 1522) / 3044); no division is ever exactly half.
//     A negative difference is clamped to 0 (the kernel never emits a negative
//     or "-0" window and never says "file" after the transitional period).
//   - decision is wind-down only when existing_registration == "no" and the
//     effective window is < 1; a caller-declared refusal/granted verdict that
//     is already effective (or a refusal/granted with no usable date) yields
//     must-cease/authorised with window 0 or null; a as_of after the effective
//     end yields transitional-expired with window 0. An invalid status yields
//     unresolved with AUTH_STATUS_INVALID, and a missing as_of yields unresolved
//     with AS_OF_REQUIRED (that check wins over everything else).
//   - warnings mirror the kernel's compliance_flags in order:
//     AS_OF_REQUIRED / AUTH_STATUS_INVALID / DECISION_DATE_REQUIRED /
//     DECISION_AFTER_TRANSITIONAL_END / TRANSITIONAL_PERIOD_EXPIRED /
//     DEADLINE_IMMINENT / WIND_DOWN_PATH / DECISION_NOT_YET_EFFECTIVE.
//   - the seven extra output fields exist only when a granted/refused status
//     was supplied and as_of was usable; the driver omits them otherwise so
//     the payload shape matches the kernel byte for byte.

const TransitionalEnd: string := "2026-07-01"
const ReferenceVersion: string := "2026-09"
const StateNotes: string := "Art 143(3) MiCA Reg. (EU) 2023/1114: providers lawfully serving before 30 December 2024 may continue until 1 July 2026 or until their Article 63 authorisation is granted or refused, whichever is sooner. Member States may disapply or shorten the regime (Art 143(3) second subparagraph); the ESMA grandfathering list records national expectations, some of which may not yet be in national law."
const OutputNote: string := "DECISION-SUPPORT DRAFT. Verify current ESMA grandfathering list and national implementation against official sources."
const PreconditionsSubmit: seq<string> := [
  "Submit authorization application to NCA before transitional end",
  "Ensure Art 62 application pack complete"
]
const PreconditionsExpired: seq<string> := [
  "Transitional period ended on 1 July 2026, so cease providing crypto-asset services in the Union until authorised under Article 63",
  "Ensure Art 62 application pack complete"
]
const PreconditionsAuthorised: seq<string> := [
  "Continue under the Article 63 authorisation; the transitional regime no longer applies"
]
const PreconditionsMustCease: seq<string> := [
  "Cease providing crypto-asset services in the Union: the transitional period ended when the authorisation was refused",
  "Providing crypto-asset services again requires authorisation under Article 63"
]
const DecisionDateSemantics: string := "The declared decision date is supplied by the caller and is not asserted to be the legal moment cover ends: Art 143(3) first subparagraph ends cover when an authorisation is \"granted or refused\" and does not fix a decision, notification or later date, and Art 63(9) provides that competent authorities \"shall notify the applicant of their decision within five working days of the date of that decision\". Confirm the date against the competent authority decision."
const MemberStatePeriodsNote: string := "Shortened Member State transitional periods (Art 143(3) second subparagraph) are not modelled: the single date of 1 July 2026 is kept, and it overstates remaining cover where a Member State disapplied or shortened the regime."

datatype OptString = ONone | OSome(string)
datatype OptInt = INone | ISome(int)

datatype Output = Output(
  as_of: OptString,
  transitional_end_date: string,
  window_months: OptInt,
  file_by_preconditions: seq<string>,
  decision: string,
  warnings: seq<string>,
  state_specific_notes: string,
  reference_version: string,
  note: string,
  authorisation_status: OptString,
  declared_decision_date: OptString,
  effective_end_date: OptString,
  end_reason: string,
  decision_label: OptString,
  decision_date_semantics: string,
  member_state_periods_note: string,
  extras_active: bool
)

// ---- input handling ----

function IsDigit(c: char): bool {
  '0' <= c && c <= '9'
}

// Total: a non-digit yields 0, so no precondition has to be discharged.
function DigitVal(c: char): int {
  if IsDigit(c) then (c as int) - 48 else 0
}

function TwoDigits(a: char, b: char): int {
  DigitVal(a) * 10 + DigitVal(b)
}

// Shape regex /^\d{4}-\d{2}-\d{2}$/ plus the acceptance rule of
// Date.parse on an ISO date: month in 01..12 and day in 01..31.
function ValidAsOf(s: string): bool {
  if |s| != 10 then false
  else if s[4] != '-' || s[7] != '-' then false
  else if !(IsDigit(s[0]) && IsDigit(s[1]) && IsDigit(s[2]) && IsDigit(s[3]) && IsDigit(s[5]) && IsDigit(s[6]) && IsDigit(s[8]) && IsDigit(s[9])) then false
  else
    var m := TwoDigits(s[5], s[6]);
    var d := TwoDigits(s[8], s[9]);
    1 <= m <= 12 && 1 <= d <= 31
}

// ---- calendar arithmetic (Howard Hinnant civil-from-days formula) ----

// Days since 1970-01-01. Dafny int division is Euclidean, so for the negative
// yy of year 0 month 1 or 2 the quotient matches floor division.
function DayNumber(y: int, m: int, d: int): int {
  var yy := if m <= 2 then y - 1 else y;
  var era := yy / 400;
  var yoe := yy - era * 400;
  var mp := if m > 2 then m - 3 else m + 9;
  var doy := (153 * mp + 2) / 5 + (d - 1);
  var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy;
  era * 146097 + doe - 719468
}

function EndDayNumber(): int {
  DayNumber(2026, 7, 1)
}

function DaysToEnd(y: int, m: int, d: int): int {
  EndDayNumber() - DayNumber(y, m, d)
}

// Math.round(days / 30.44) as floor((100 * days + 1522) / 3044).
function WindowMonthsFromDays(days: int): int {
  (100 * days + 1522) / 3044
}

function WindowMonths(y: int, m: int, d: int): int {
  WindowMonthsFromDays(DaysToEnd(y, m, d))
}

// ---- status predicates (kernel AUTH_STATUS_VALUES / statusActive / granted) ----

function IsGranted(s: string): bool {
  s == "granted"
}

function IsRefused(s: string): bool {
  s == "refused"
}

function IsPending(s: string): bool {
  s == "pending"
}

function StatusSupplied(s: string): bool {
  s != ""
}

function StatusInvalid(s: string): bool {
  StatusSupplied(s) && !IsGranted(s) && !IsRefused(s) && !IsPending(s)
}

function StatusActive(s: string): bool {
  IsGranted(s) || IsRefused(s)
}

// ---- window branch predicates (kept from the original model) ----

function WindDown(reg: string, m: OptInt): bool {
  match m
  case ISome(w) => reg == "no" && w < 1
  case INone => false
}

function IsImminent(m: OptInt): bool {
  match m
  case ISome(w) => -12 < w && w < 1
  case INone => false
}

// ---- option helpers (total, no preconditions) ----

function DayNumISO(s: string): int
  requires ValidAsOf(s)
{
  DayNumber(
    DigitVal(s[0]) * 1000 + DigitVal(s[1]) * 100 + DigitVal(s[2]) * 10 + DigitVal(s[3]),
    TwoDigits(s[5], s[6]),
    TwoDigits(s[8], s[9])
  )
}

function DayNumOpt(s: string): OptInt {
  if ValidAsOf(s) then ISome(DayNumISO(s)) else INone
}

function OptIntValue(x: OptInt, dflt: int): int {
  match x
  case ISome(v) => v
  case INone => dflt
}

function OptIntIsSome(x: OptInt): bool {
  match x
  case ISome(_) => true
  case INone => false
}

function OptIntLt(a: OptInt, b: OptInt): bool {
  OptIntIsSome(a) && OptIntIsSome(b) && OptIntValue(a, 0) < OptIntValue(b, 0)
}

function OptIntGt(a: OptInt, b: OptInt): bool {
  OptIntIsSome(a) && OptIntIsSome(b) && OptIntValue(a, 0) > OptIntValue(b, 0)
}

function OptStringValue(x: OptString, dflt: string): string {
  match x
  case OSome(v) => v
  case ONone => dflt
}

function OptStringIsSome(x: OptString): bool {
  match x
  case OSome(_) => true
  case ONone => false
}

function OptStringAfter(a: OptString, b: OptString): bool {
  OptStringIsSome(a) && OptStringIsSome(b) && OptIntGt(DayNumOpt(OptStringValue(a, "")), DayNumOpt(OptStringValue(b, "")))
}

function OptBeforeCap(d: OptString): bool {
  OptStringIsSome(d) && OptIntLt(DayNumOpt(OptStringValue(d, "")), ISome(EndDayNumber()))
}

function AsOfLen10(a: OptString): bool {
  match a
  case ONone => true
  case OSome(s) => |s| == 10
}

// ---- derived output pieces (mirror the kernel's ternaries) ----

function EffectiveEndOpt(status: string, asOfOpt: OptString, declaredOpt: OptString): OptString {
  if StatusActive(status) && asOfOpt != ONone && declaredOpt != ONone then
    if OptIntLt(DayNumOpt(OptStringValue(declaredOpt, "")), ISome(EndDayNumber())) then declaredOpt else OSome(TransitionalEnd)
  else ONone
}

function VerdictWarnings(declaredOpt: OptString): seq<string> {
  match declaredOpt
  case ONone => ["DECISION_DATE_REQUIRED"]
  case OSome(s) => if OptIntGt(DayNumOpt(s), ISome(EndDayNumber())) then ["DECISION_AFTER_TRANSITIONAL_END"] else []
}

function EndReasonOf(status: string, decision: string, asOfOpt: OptString, declaredOpt: OptString): string {
  if StatusActive(status) && asOfOpt != ONone && declaredOpt != ONone then
    if OptIntGt(DayNumOpt(OptStringValue(declaredOpt, "")), ISome(EndDayNumber())) then "statutory_deadline"
    else if (decision == "authorised" || decision == "must-cease") then (if IsGranted(status) then "authorisation_granted" else "authorisation_refused")
    else if OptIntLt(DayNumOpt(OptStringValue(declaredOpt, "")), ISome(EndDayNumber())) then (if IsGranted(status) then "authorisation_granted" else "authorisation_refused")
    else "statutory_deadline"
  else if IsGranted(status) then "authorisation_granted" else "authorisation_refused"
}

function DecisionLabelOf(decision: string, status: string): OptString {
  if decision == "authorised" || decision == "must-cease" then OSome(if IsGranted(status) then "authorised (transitional period ended)" else "must cease (transitional period ended)") else ONone
}

function PreconditionsFor(decision: string, status: string): seq<string> {
  if decision == "authorised" || decision == "must-cease" then (if IsGranted(status) then PreconditionsAuthorised else PreconditionsMustCease)
  else if decision == "transitional-expired" then PreconditionsExpired
  else PreconditionsSubmit
}

// ---- scored contract method ----

// Five inputs mirror the kernel's pp.inputs destructuring: existing_registration
// (default "no"), as_of, authorisation_status (default ""), and the caller-declared
// decision date (default ""). The driver supplies "" for absent strings.
method TwinCompute(existingRegistration: string, asOfPresent: bool, asOf: string, status: string, declaredDate: string) returns (o: Output)
  ensures o.transitional_end_date == TransitionalEnd
  ensures o.reference_version == ReferenceVersion
  ensures o.state_specific_notes == StateNotes
  ensures o.note == OutputNote
  ensures AsOfLen10(o.as_of)
  ensures o.extras_active == (StatusActive(status) && o.as_of != ONone)
  ensures o.authorisation_status == (if StatusActive(status) then OSome(status) else ONone)
  ensures o.declared_decision_date == (if StatusActive(status) && ValidAsOf(declaredDate) then OSome(declaredDate) else ONone)
  ensures o.as_of == ONone ==> o.decision == "unresolved"
  ensures o.decision == "unresolved" <==> o.as_of == ONone || StatusInvalid(status)
  ensures o.decision == "unresolved" || o.decision == "wind-down" || o.decision == "file" || o.decision == "transitional-expired" || o.decision == "authorised" || o.decision == "must-cease"
  ensures o.window_months == INone <==> o.decision == "unresolved" || (StatusActive(status) && o.declared_decision_date == ONone)
  ensures o.window_months != INone ==> o.decision != "unresolved"
  ensures (o.decision == "authorised" || o.decision == "must-cease") <==> StatusActive(status) && o.as_of != ONone && (o.declared_decision_date == ONone || OptStringAfter(o.as_of, o.declared_decision_date))
  ensures o.decision == "transitional-expired" ==> o.window_months == ISome(0)
  ensures (o.decision == "wind-down" || o.decision == "file") ==> o.window_months != INone
  ensures o.decision == "wind-down" ==> existingRegistration == "no" && OptIntValue(o.window_months, 0) < 1
  ensures o.decision == "file" ==> existingRegistration != "no" || OptIntValue(o.window_months, 0) >= 1
  ensures (o.decision == "wind-down") <==> "WIND_DOWN_PATH" in o.warnings
  ensures o.as_of == ONone ==> o.warnings == ["AS_OF_REQUIRED"]
  ensures o.as_of != ONone ==> !("AS_OF_REQUIRED" in o.warnings)
  ensures o.as_of != ONone && StatusInvalid(status) ==> o.warnings == ["AUTH_STATUS_INVALID"]
  ensures (o.decision == "authorised" || o.decision == "must-cease") ==> o.warnings == VerdictWarnings(o.declared_decision_date)
  ensures o.decision == "transitional-expired" ==> o.warnings == ["TRANSITIONAL_PERIOD_EXPIRED"] + (if StatusActive(status) then ["DECISION_NOT_YET_EFFECTIVE"] else [])
  ensures o.decision == "wind-down" ==> o.warnings == ["DEADLINE_IMMINENT", "WIND_DOWN_PATH"] + (if StatusActive(status) then ["DECISION_NOT_YET_EFFECTIVE"] else [])
  ensures o.decision == "file" ==> o.warnings == (if OptIntValue(o.window_months, 0) < 1 then ["DEADLINE_IMMINENT"] else []) + (if StatusActive(status) then ["DECISION_NOT_YET_EFFECTIVE"] else [])
  ensures |o.warnings| <= 3
  ensures o.file_by_preconditions == PreconditionsFor(o.decision, status)
  ensures o.effective_end_date == EffectiveEndOpt(status, o.as_of, o.declared_decision_date)
  ensures o.end_reason == EndReasonOf(status, o.decision, o.as_of, o.declared_decision_date)
  ensures o.decision_label == DecisionLabelOf(o.decision, status)
  ensures o.decision_date_semantics == DecisionDateSemantics
  ensures o.member_state_periods_note == MemberStatePeriodsNote
  ensures o.decision == "authorised" ==> IsGranted(status)
  ensures o.decision == "must-cease" ==> IsRefused(status)
  ensures OptIntValue(o.window_months, 0) >= 0
  ensures (o.decision == "authorised" || o.decision == "must-cease") ==> (o.window_months == INone || OptIntValue(o.window_months, 0) == 0)
  ensures o.as_of == OSome(TransitionalEnd) && o.window_months != INone ==> o.window_months == ISome(0)
  ensures o.as_of == OSome("2026-06-02") && !StatusActive(status) && !StatusInvalid(status) ==> o.window_months == ISome(1)
  ensures o.as_of == OSome("2026-06-30") && o.window_months != INone ==> o.window_months == ISome(0)
{
  var asOfOpt: OptString := ONone;
  var declaredOpt: OptString := if StatusActive(status) && ValidAsOf(declaredDate) then OSome(declaredDate) else ONone;
  var statusOpt: OptString := if StatusActive(status) then OSome(status) else ONone;
  var windowOpt: OptInt := INone;
  var decision: string := "unresolved";
  var warnings: seq<string> := [];
  var extrasActive: bool := StatusActive(status) && asOfPresent && ValidAsOf(asOf);

  if asOfPresent && ValidAsOf(asOf) {
    asOfOpt := OSome(asOf);
    var asOfDay := DayNumISO(asOf);
    if StatusInvalid(status) {
      decision := "unresolved";
      warnings := ["AUTH_STATUS_INVALID"];
    } else if StatusActive(status) {
      if ValidAsOf(declaredDate) {
        var declaredDay := DayNumISO(declaredDate);
        if asOfDay > declaredDay {
          // Case D: the declared decision is already effective (or is after the cap).
          windowOpt := ISome(0);
          decision := if IsGranted(status) then "authorised" else "must-cease";
          if declaredDay > EndDayNumber() {
            warnings := ["DECISION_AFTER_TRANSITIONAL_END"];
          } else {
            warnings := [];
          }
        } else {
          // Case E: the decision is not yet effective; the window runs to min(declared, cap).
          var endDay := if declaredDay < EndDayNumber() then declaredDay else EndDayNumber();
          var days := endDay - asOfDay;
          if days < 0 {
            windowOpt := ISome(0);
            decision := "transitional-expired";
            warnings := ["TRANSITIONAL_PERIOD_EXPIRED", "DECISION_NOT_YET_EFFECTIVE"];
          } else {
            var w := WindowMonthsFromDays(days);
            windowOpt := ISome(w);
            if existingRegistration == "no" && w < 1 {
              decision := "wind-down";
              warnings := ["DEADLINE_IMMINENT", "WIND_DOWN_PATH", "DECISION_NOT_YET_EFFECTIVE"];
            } else {
              decision := "file";
              warnings := if w < 1 then ["DEADLINE_IMMINENT", "DECISION_NOT_YET_EFFECTIVE"] else ["DECISION_NOT_YET_EFFECTIVE"];
            }
          }
        }
      } else {
        // Case C: granted/refused with no usable decision date.
        windowOpt := INone;
        decision := if IsGranted(status) then "authorised" else "must-cease";
        warnings := ["DECISION_DATE_REQUIRED"];
      }
    } else {
      // Status pending or empty: identical to no status; no decision-date limb.
      var days := EndDayNumber() - asOfDay;
      if days < 0 {
        windowOpt := ISome(0);
        decision := "transitional-expired";
        warnings := ["TRANSITIONAL_PERIOD_EXPIRED"];
      } else {
        var w := WindowMonthsFromDays(days);
        windowOpt := ISome(w);
        if existingRegistration == "no" && w < 1 {
          decision := "wind-down";
          warnings := ["DEADLINE_IMMINENT", "WIND_DOWN_PATH"];
        } else {
          decision := "file";
          warnings := if w < 1 then ["DEADLINE_IMMINENT"] else [];
        }
      }
    }
  } else {
    asOfOpt := ONone;
    decision := "unresolved";
    warnings := ["AS_OF_REQUIRED"];
  }

  o := Output(
    asOfOpt,
    TransitionalEnd,
    windowOpt,
    PreconditionsFor(decision, status),
    decision,
    warnings,
    StateNotes,
    ReferenceVersion,
    OutputNote,
    statusOpt,
    declaredOpt,
    EffectiveEndOpt(status, asOfOpt, declaredOpt),
    EndReasonOf(status, decision, asOfOpt, declaredOpt),
    DecisionLabelOf(decision, status),
    DecisionDateSemantics,
    MemberStatePeriodsNote,
    extrasActive
  );
}

// Single-call wrapper: whole body is one call; no ensures of its own.
method TwinComputeFull(existingRegistration: string, asOfPresent: bool, asOf: string, status: string, declaredDate: string) returns (o: Output)
{
  o := TwinCompute(existingRegistration, asOfPresent, asOf, status, declaredDate);
}

// ---- non-vacuous witness lemmas ----

// Fixture and edge-case witnesses for date validation and window arithmetic.
lemma WitnessFixtures()
  ensures ValidAsOf("2026-09-12")
  ensures ValidAsOf("2026-06-22")
  ensures ValidAsOf("2026-06-02")
  ensures ValidAsOf("2026-02-30")
  ensures !ValidAsOf("2026-13-01")
  ensures !ValidAsOf("2026-01-00")
  ensures !ValidAsOf("2026-7-01")
  ensures !ValidAsOf("")
  ensures WindowMonths(2026, 9, 12) == -2
  ensures WindowMonths(2026, 6, 22) == 0
  ensures WindowMonths(2026, 6, 2) == 1
  ensures WindowMonths(2026, 7, 1) == 0
  ensures DaysToEnd(2026, 9, 12) == -73
  ensures DaysToEnd(2026, 6, 2) == 29
{
}

// Branch and warning predicate witnesses on both sides of each threshold.
lemma WitnessBranches()
  ensures WindDown("no", ISome(-2))
  ensures WindDown("no", ISome(0))
  ensures !WindDown("no", ISome(1))
  ensures !WindDown("yes", ISome(-2))
  ensures !WindDown("no", INone)
  ensures IsImminent(ISome(0))
  ensures IsImminent(ISome(-11))
  ensures !IsImminent(ISome(1))
  ensures !IsImminent(ISome(-12))
  ensures !IsImminent(INone)
{
}

// Range and year-boundary witnesses. The 0000..9999 year span is accepted by
// Date.parse; the window is positive before the end date and negative after.
lemma WitnessYearBounds()
  ensures ValidAsOf("0000-01-01")
  ensures ValidAsOf("9999-12-31")
  ensures WindowMonths(0, 1, 1) > 0
  ensures WindowMonths(9999, 12, 31) < -12
  ensures WindowMonths(2026, 12, 31) < 1
  ensures WindowMonths(2026, 1, 1) >= 1
{
}

// The option tags and the branch predicates agree on both sides.
lemma WitnessTagAgreement()
  ensures AsOfLen10(OSome("2026-09-12")) && AsOfLen10(ONone)
  ensures !WindDown("no", INone) && !IsImminent(INone)
  ensures WindDown("no", ISome(-2)) && IsImminent(ISome(-2))
  ensures WindDown("no", ISome(-12)) && !IsImminent(ISome(-12))
  ensures !WindDown("no", ISome(1)) && !IsImminent(ISome(1))
{
}

// New-limb witnesses: status classification and the effective-date ordering.
lemma WitnessStatus()
  ensures StatusInvalid("maybe")
  ensures StatusSupplied("pending") && !StatusActive("pending")
  ensures StatusActive("granted") && IsGranted("granted") && !IsRefused("granted")
  ensures StatusActive("refused") && IsRefused("refused") && !IsGranted("refused")
  ensures !StatusActive("") && !StatusInvalid("")
  ensures StatusSupplied("GRANDED") && StatusInvalid("GRANDED")
{
}

// The verdict predicate is exactly "active, dated as_of, and either no usable
// decision date or the decision date is strictly after as_of".
lemma WitnessVerdict()
  ensures OptStringAfter(OSome("2026-03-01"), OSome("2026-02-01"))
  ensures !OptStringAfter(OSome("2026-02-01"), OSome("2026-02-01"))
  ensures !OptStringAfter(ONone, OSome("2026-02-01"))
  ensures !OptStringAfter(OSome("2026-02-01"), ONone)
  ensures !OptBeforeCap(OSome("2026-09-01"))
  ensures OptBeforeCap(OSome("2026-06-01"))
  ensures !OptBeforeCap(ONone)
{
}

// New-limb witnesses for the derived output pieces.
lemma WitnessVerdictWarnings()
  ensures VerdictWarnings(ONone) == ["DECISION_DATE_REQUIRED"]
  ensures VerdictWarnings(OSome("2026-09-01")) == ["DECISION_AFTER_TRANSITIONAL_END"]
  ensures VerdictWarnings(OSome("2026-02-01")) == []
{
}

lemma WitnessEffectiveEnd()
  ensures EffectiveEndOpt("granted", OSome("2026-04-01"), OSome("2026-03-10")) == OSome("2026-03-10")
  ensures EffectiveEndOpt("granted", OSome("2026-04-01"), OSome("2026-09-01")) == OSome("2026-07-01")
  ensures EffectiveEndOpt("granted", OSome("2026-04-01"), ONone) == ONone
  ensures EffectiveEndOpt("pending", OSome("2026-04-01"), OSome("2026-03-10")) == ONone
  ensures EffectiveEndOpt("granted", ONone, OSome("2026-03-10")) == ONone
{
}

lemma WitnessEndReason()
  ensures EndReasonOf("refused", "must-cease", OSome("2026-03-01"), OSome("2026-02-01")) == "authorisation_refused"
  ensures EndReasonOf("granted", "authorised", OSome("2026-12-03"), OSome("2026-09-01")) == "statutory_deadline"
  ensures EndReasonOf("granted", "authorised", OSome("2026-04-01"), ONone) == "authorisation_granted"
  ensures EndReasonOf("granted", "wind-down", OSome("2026-06-22"), OSome("2026-09-01")) == "statutory_deadline"
  ensures EndReasonOf("pending", "wind-down", OSome("2026-06-22"), ONone) == "authorisation_refused"
{
}

// ---- assertion consumer ----

method AssertSpec(existingRegistration: string, asOfPresent: bool, asOf: string, status: string, declaredDate: string) returns (o: Output)
{
  o := TwinCompute(existingRegistration, asOfPresent, asOf, status, declaredDate);
  assert o.transitional_end_date == TransitionalEnd;
  assert o.reference_version == ReferenceVersion;
  assert o.file_by_preconditions == PreconditionsFor(o.decision, status);
  assert o.state_specific_notes == StateNotes;
  assert o.note == OutputNote;
  assert AsOfLen10(o.as_of);
  assert o.extras_active == (StatusActive(status) && o.as_of != ONone);
  assert o.authorisation_status == (if StatusActive(status) then OSome(status) else ONone);
  assert o.declared_decision_date == (if StatusActive(status) && ValidAsOf(declaredDate) then OSome(declaredDate) else ONone);
  assert o.as_of == ONone ==> o.decision == "unresolved";
  assert o.decision == "unresolved" <==> o.as_of == ONone || StatusInvalid(status);
  assert o.window_months == INone <==> o.decision == "unresolved" || (StatusActive(status) && o.declared_decision_date == ONone);
  assert o.decision == "unresolved" || o.decision == "wind-down" || o.decision == "file" || o.decision == "transitional-expired" || o.decision == "authorised" || o.decision == "must-cease";
  assert o.decision == "transitional-expired" ==> o.window_months == ISome(0);
  assert (o.decision == "wind-down" || o.decision == "file") ==> o.window_months != INone;
  assert o.decision == "wind-down" ==> existingRegistration == "no" && OptIntValue(o.window_months, 0) < 1;
  assert o.decision == "file" ==> existingRegistration != "no" || OptIntValue(o.window_months, 0) >= 1;
  assert (o.decision == "wind-down") <==> "WIND_DOWN_PATH" in o.warnings;
  assert o.as_of == ONone ==> o.warnings == ["AS_OF_REQUIRED"];
  assert o.as_of != ONone ==> !("AS_OF_REQUIRED" in o.warnings);
  assert o.as_of != ONone && StatusInvalid(status) ==> o.warnings == ["AUTH_STATUS_INVALID"];
  assert (o.decision == "authorised" || o.decision == "must-cease") ==> o.warnings == VerdictWarnings(o.declared_decision_date);
  assert o.decision == "transitional-expired" ==> o.warnings == ["TRANSITIONAL_PERIOD_EXPIRED"] + (if StatusActive(status) then ["DECISION_NOT_YET_EFFECTIVE"] else []);
  assert o.decision == "wind-down" ==> o.warnings == ["DEADLINE_IMMINENT", "WIND_DOWN_PATH"] + (if StatusActive(status) then ["DECISION_NOT_YET_EFFECTIVE"] else []);
  assert o.decision == "file" ==> o.warnings == (if OptIntValue(o.window_months, 0) < 1 then ["DEADLINE_IMMINENT"] else []) + (if StatusActive(status) then ["DECISION_NOT_YET_EFFECTIVE"] else []);
  assert |o.warnings| <= 3;
  assert o.file_by_preconditions == PreconditionsFor(o.decision, status);
  assert o.effective_end_date == EffectiveEndOpt(status, o.as_of, o.declared_decision_date);
  assert o.end_reason == EndReasonOf(status, o.decision, o.as_of, o.declared_decision_date);
  assert o.decision_label == DecisionLabelOf(o.decision, status);
  assert o.decision_date_semantics == DecisionDateSemantics;
  assert o.member_state_periods_note == MemberStatePeriodsNote;
  assert o.decision == "authorised" ==> IsGranted(status);
  assert o.decision == "must-cease" ==> IsRefused(status);
  assert OptIntValue(o.window_months, 0) >= 0;
  assert (o.decision == "authorised" || o.decision == "must-cease") ==> (o.window_months == INone || OptIntValue(o.window_months, 0) == 0);
  assert o.as_of == OSome(TransitionalEnd) && o.window_months != INone ==> o.window_months == ISome(0);
  assert o.as_of == OSome("2026-06-02") && !StatusActive(status) && !StatusInvalid(status) ==> o.window_months == ISome(1);
  assert o.as_of == OSome("2026-06-30") && o.window_months != INone ==> o.window_months == ISome(0);
}