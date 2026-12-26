// Dafny model for art-864-uk-crypto-application-clock.
// Exact integer epoch-millisecond model of compute(pp), covering closed-schema
// key validation, strict ISO-8601 timestamp parsing with mandatory offset,
// registration allowlist and duplicate checks, due_soon_days validation,
// window status, time_to_close, submission position, provision path,
// restrictions, expedition, docket records, caveats, warnings, and gate policy.

datatype StrInput =
  | SMissing
  | SNull
  | SStr(s: seq<char>)
  | SWrongType

datatype BoolInput =
  | BMissing
  | BNull
  | BBool(b: bool)
  | BWrongType

datatype RegInput =
  | RMissing
  | RNull
  | RArray(items: seq<StrInput>)
  | RWrongType

datatype NumInput =
  | NMissing
  | NNull
  | NWrongType
  | NNaN
  | NPosInf
  | NNegInf
  | NFrac(num: int, den: int)

datatype OptStr =
  | NoStr
  | SomeStr(s: seq<char>)

datatype OptInt =
  | NoInt
  | SomeInt(v: int)

datatype OptBool =
  | NoBool
  | SomeBool(v: bool)

datatype OptStrSeq =
  | NoStrSeq
  | SomeStrSeq(items: seq<seq<char>>)

datatype TimeLeft = TimeLeft(days: int, hours: int)

datatype OptTimeLeft =
  | NoTimeLeft
  | SomeTimeLeft(v: TimeLeft)

datatype RegistrationNote = RegistrationNote(
  registration: seq<char>,
  converts: seq<char>,
  note: seq<char>
)

datatype DocketRecord = DocketRecord(
  date: seq<char>,
  action: seq<char>,
  recordType: seq<char>,
  source: seq<char>,
  done: bool
)

datatype ParsedInstant =
  | ParseOk(ms: int)
  | ParseErrFormat
  | ParseErrInvalid

datatype RegCheck =
  | RegOk(regs: seq<seq<char>>)
  | RegErr(code: seq<char>, field: seq<char>, detail: seq<char>)

datatype Output = Output(
  refused: bool,
  refusal_code: OptStr,
  field: OptStr,
  detail: OptStr,
  reason: OptStr,
  expected_regime_snapshot: OptStr,
  regime_snapshot: OptStr,
  window_status: OptStr,
  time_to_close: OptTimeLeft,
  submission_position: OptStr,
  provision_path: OptStr,
  restrictions: OptStrSeq,
  expedition: OptStr,
  registration_notes: seq<RegistrationNote>,
  docket_records: seq<DocketRecord>,
  due_soon_days: OptInt,
  due_soon_days_is_default: OptBool,
  regime_watch: seq<seq<char>>,
  snapshot_expired: OptBool,
  as_of_after_commencement: OptBool,
  gate_policy: seq<char>,
  fit_read_only: bool,
  not_legal_advice: bool,
  not_an_authorisation_opinion: bool,
  does_not_predict_fca_outcome: bool,
  reliance_notice: seq<char>,
  caveats: seq<seq<char>>,
  warnings: seq<seq<char>>
)

const SNAPSHOT_ID: seq<char> := "uk-crypto-2026-11-29"
const WINDOW_OPEN_MS: int := 1790755200000
const CLOSE_MINUTE_START_MS: int := 1803859140000
const AFTER_WINDOW_MS: int := 1803859200000
const COMMENCEMENT_START_MS: int := 1824418800000
const SNAPSHOT_EXPIRES_FROM_MS: int := 1801440000000
const DAY_MS: int := 86400000
const HOUR_MS: int := 3600000
const MAX_SAFE_INT: int := 9007199254740991

const RELIANCE_NOTICE: seq<char> := "Fit read for the firm's own review. This is not an authorisation opinion, not legal advice and not a prediction of the regulator's decision. It is arithmetic over the dates and facts the firm declared, against a pinned snapshot of the regime. It says nothing about whether the firm is within scope, and it attests to nothing about the firm."
const ADVICE_REFUSAL_REASON: seq<char> := "This node gives a fit read for the firm's own review. It does not give an authorisation opinion or legal advice, and it does not predict the FCA's decision."
const CAVEAT_SNAPSHOT_EXPIRED: seq<char> := "The regime snapshot is past its review-by date; re-check the window and the perimeter guidance before relying on this read."
const CAVEAT_SAVING: seq<char> := "The saving provision applies only where its conditions are met."
const CAVEAT_EXTENSION: seq<char> := "The FCA may extend the application window by amending its direction; the constants here would then be out of date."
const CAVEAT_TRANSITIONAL: seq<char> := "The transitional position applies only where its own conditions are met and may be varied or cancelled by the FCA."
const CAVEAT_RUN_OFF: seq<char> := "An application can still be made outside the window but before the full commencement day; it would fall under the transitional path, not the saving path, only where it has not been determined, or has been refused or withdrawn."
const REGISTRATION_NOTE_TEXT: seq<char> := "Declared and pp only. This node makes no statement about whether it carries over to the new regime."

const REGIME_WATCH: seq<seq<char>> := [
  "perimeter_guidance_final_pending",
  "defi_guidance_final_pending",
  "amending_regulations_partly_in_force_2027",
  "window_may_be_extended_by_direction"
]

function IsKnownKey(k: seq<char>): bool
{
  k == "purpose" ||
  k == "regime_snapshot" ||
  k == "as_of" ||
  k == "currently_carrying_on_uk_activity" ||
  k == "application_submitted_at" ||
  k == "existing_registrations" ||
  k == "due_soon_days"
}

function IsSafeKeyChar(c: char): bool
{
  ('a' <= c <= 'z') || ('0' <= c <= '9') || c == '_'
}

function SafeKeyName(k: seq<char>): seq<char>
{
  if 1 <= |k| <= 40 && (forall i | 0 <= i < |k| :: IsSafeKeyChar(k[i])) then k
  else "(unrepresentable key name)"
}

function {:opaque} FirstUnknownKey(keys: seq<seq<char>>): OptStr
  decreases |keys|
{
  if |keys| == 0 then NoStr
  else if !IsKnownKey(keys[0]) then SomeStr(SafeKeyName(keys[0]))
  else FirstUnknownKey(keys[1..])
}

function IsDigit(c: char): bool
{
  '0' <= c <= '9'
}

function DigitVal(c: char): int
  requires IsDigit(c)
{
  (c as int) - ('0' as int)
}

function DigitChar(d: int): char
  requires 0 <= d <= 9
{
  (('0' as int) + d) as char
}

function NatToStr(n: int): seq<char>
  requires n >= 0
  decreases n
{
  if n < 10 then [DigitChar(n)]
  else NatToStr(n / 10) + [DigitChar(n % 10)]
}

function Parse2(s: seq<char>, i: int): int
  requires 0 <= i && i + 2 <= |s|
  requires IsDigit(s[i]) && IsDigit(s[i + 1])
{
  DigitVal(s[i]) * 10 + DigitVal(s[i + 1])
}

function Parse4(s: seq<char>, i: int): int
  requires 0 <= i && i + 4 <= |s|
  requires IsDigit(s[i]) && IsDigit(s[i + 1]) && IsDigit(s[i + 2]) && IsDigit(s[i + 3])
{
  DigitVal(s[i]) * 1000 + DigitVal(s[i + 1]) * 100 + DigitVal(s[i + 2]) * 10 + DigitVal(s[i + 3])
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

function DaysFromCivil(y: int, m: int, d: int): int
  requires y >= 1970 && 1 <= m <= 12
{
  var yy := if m <= 2 then y - 1 else y;
  var era := yy / 400;
  var yoe := yy - era * 400;
  var mp := (m + 9) % 12;
  var doy := (153 * mp + 2) / 5 + d - 1;
  var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy;
  era * 146097 + doe - 719468
}

function {:opaque} ParseInstant(s: seq<char>): ParsedInstant
{
  if |s| < 20 then ParseErrFormat
  else if !(
    IsDigit(s[0]) && IsDigit(s[1]) && IsDigit(s[2]) && IsDigit(s[3]) &&
    s[4] == '-' &&
    IsDigit(s[5]) && IsDigit(s[6]) &&
    s[7] == '-' &&
    IsDigit(s[8]) && IsDigit(s[9]) &&
    s[10] == 'T' &&
    IsDigit(s[11]) && IsDigit(s[12]) &&
    s[13] == ':' &&
    IsDigit(s[14]) && IsDigit(s[15]) &&
    s[16] == ':' &&
    IsDigit(s[17]) && IsDigit(s[18])
  ) then ParseErrFormat
  else
    var hasZ := s[|s| - 1] == 'Z';
    var tzStart := if hasZ then |s| - 1 else |s| - 6;
    if tzStart < 19 then ParseErrFormat
    else if !hasZ && !(
      (s[tzStart] == '+' || s[tzStart] == '-') &&
      IsDigit(s[tzStart + 1]) && IsDigit(s[tzStart + 2]) &&
      s[tzStart + 3] == ':' &&
      IsDigit(s[tzStart + 4]) && IsDigit(s[tzStart + 5])
    ) then ParseErrFormat
    else if tzStart != 19 && !(
      tzStart >= 21 && tzStart <= 29 &&
      s[19] == '.' &&
      (forall i | 20 <= i < tzStart :: IsDigit(s[i]))
    ) then ParseErrFormat
    else
      var y := Parse4(s, 0);
      var mo := Parse2(s, 5);
      var d := Parse2(s, 8);
      var hh := Parse2(s, 11);
      var mi := Parse2(s, 14);
      var ss := Parse2(s, 17);
      if y < 1970 || y > 2999 || mo < 1 || mo > 12 then ParseErrInvalid
      else if d < 1 || d > DaysInMonth(y, mo) then ParseErrInvalid
      else if hh > 23 || mi > 59 || ss > 59 then ParseErrInvalid
      else
        var oh := if hasZ then 0 else Parse2(s, tzStart + 1);
        var om := if hasZ then 0 else Parse2(s, tzStart + 4);
        if !hasZ && (oh > 23 || om > 59) then ParseErrInvalid
        else
          var ms := if tzStart == 19 then 0 else
            DigitVal(s[20]) * 100
            + (if tzStart >= 22 then DigitVal(s[21]) * 10 else 0)
            + (if tzStart >= 23 then DigitVal(s[22]) else 0);
          var off := if hasZ then 0 else (if s[tzStart] == '-' then -1 else 1) * (oh * 60 + om) * 60000;
          ParseOk(DaysFromCivil(y, mo, d) * DAY_MS + ((hh * 60 + mi) * 60 + ss) * 1000 + ms - off)
}

function IsValidRegistration(r: seq<char>): bool
{
  r == "mlr_cryptoasset" ||
  r == "fsma_part4a" ||
  r == "psr" ||
  r == "emr" ||
  r == "s21_approver"
}

function {:opaque} ValidateRegistrations(items: seq<StrInput>, idx: int, seen: seq<seq<char>>): RegCheck
  requires 0 <= idx <= |items|
  decreases |items| - idx
{
  if idx == |items| then RegOk(seen)
  else
    match items[idx] {
      case SStr(r) =>
        if !IsValidRegistration(r) then
          RegErr("REFUSED_INPUT_ENUM", "existing_registrations[" + NatToStr(idx) + "]", "not in the allowed list")
        else if r in seen then
          RegErr("REFUSED_INPUT_DUPLICATE", "existing_registrations[" + NatToStr(idx) + "]", "duplicate entry")
        else
          ValidateRegistrations(items, idx + 1, seen + [r])
      case _ =>
        RegErr("REFUSED_INPUT_WRONG_TYPE", "existing_registrations[" + NatToStr(idx) + "]", "must be a string")
    }
}

function {:opaque} BuildRegistrationNotes(regs: seq<seq<char>>): seq<RegistrationNote>
  decreases |regs|
{
  if |regs| == 0 then []
  else [RegistrationNote(regs[0], "not_determined", REGISTRATION_NOTE_TEXT)] + BuildRegistrationNotes(regs[1..])
}

function MakeRefusal(code: seq<char>, fieldName: seq<char>, detailText: seq<char>): Output
{
  Output(
    true,
    SomeStr(code),
    SomeStr(fieldName),
    SomeStr(detailText),
    if code == "REFUSED_ADVICE_SCOPE" then SomeStr(ADVICE_REFUSAL_REASON) else NoStr,
    if code == "REFUSED_REGIME_SNAPSHOT_MISMATCH" then SomeStr(SNAPSHOT_ID) else NoStr,
    NoStr,
    NoStr,
    NoTimeLeft,
    NoStr,
    NoStr,
    NoStrSeq,
    NoStr,
    [],
    [],
    NoInt,
    NoBool,
    [],
    NoBool,
    NoBool,
    "did_not_run",
    true,
    true,
    true,
    true,
    RELIANCE_NOTICE,
    [],
    [code]
  )
}

method TwinCompute(
  isPlainObj: bool,
  keys: seq<seq<char>>,
  purposeIn: StrInput,
  snapshotIn: StrInput,
  asOfIn: StrInput,
  carryingIn: BoolInput,
  subIn: StrInput,
  regIn: RegInput,
  dueIn: NumInput
) returns (o: Output)
  ensures o.refused == (!isPlainObj || FirstUnknownKey(keys).SomeStr? || purposeIn != SStr("own_fit_review") || snapshotIn != SStr(SNAPSHOT_ID) || !asOfIn.SStr? || !ParseInstant(asOfIn.s).ParseOk? || !carryingIn.BBool? || subIn.SWrongType? || (subIn.SStr? && !ParseInstant(subIn.s).ParseOk?) || regIn.RWrongType? || (regIn.RArray? && ValidateRegistrations(regIn.items, 0, []).RegErr?) || (!dueIn.NMissing? && !dueIn.NNull? && (!dueIn.NFrac? || dueIn.den <= 0 || dueIn.num % dueIn.den != 0 || dueIn.num / dueIn.den < 1 || dueIn.num / dueIn.den > 90)) || (subIn.SStr? && ParseInstant(subIn.s).ms > ParseInstant(asOfIn.s).ms))
  ensures o.refusal_code == (if !isPlainObj then SomeStr("REFUSED_INPUT_WRONG_TYPE") else if FirstUnknownKey(keys).SomeStr? then SomeStr("REFUSED_UNKNOWN_FIELD") else if purposeIn.SMissing? || purposeIn.SNull? then SomeStr("REFUSED_INPUT_MISSING") else if purposeIn.SWrongType? then SomeStr("REFUSED_INPUT_WRONG_TYPE") else if purposeIn.s != "own_fit_review" && purposeIn.s != "authorisation_opinion" && purposeIn.s != "legal_advice" && purposeIn.s != "outcome_prediction" then SomeStr("REFUSED_INPUT_ENUM") else if purposeIn.s != "own_fit_review" then SomeStr("REFUSED_ADVICE_SCOPE") else if snapshotIn.SMissing? || snapshotIn.SNull? then SomeStr("REFUSED_INPUT_MISSING") else if snapshotIn.SWrongType? then SomeStr("REFUSED_INPUT_WRONG_TYPE") else if snapshotIn.s != SNAPSHOT_ID then SomeStr("REFUSED_REGIME_SNAPSHOT_MISMATCH") else if asOfIn.SMissing? || asOfIn.SNull? then SomeStr("REFUSED_INPUT_MISSING") else if asOfIn.SWrongType? then SomeStr("REFUSED_INPUT_WRONG_TYPE") else if ParseInstant(asOfIn.s).ParseErrFormat? then SomeStr("REFUSED_INPUT_DATE_FORMAT") else if ParseInstant(asOfIn.s).ParseErrInvalid? then SomeStr("REFUSED_INPUT_DATE_INVALID") else if carryingIn.BMissing? || carryingIn.BNull? then SomeStr("REFUSED_INPUT_MISSING") else if carryingIn.BWrongType? then SomeStr("REFUSED_INPUT_WRONG_TYPE") else if subIn.SWrongType? then SomeStr("REFUSED_INPUT_WRONG_TYPE") else if subIn.SStr? && ParseInstant(subIn.s).ParseErrFormat? then SomeStr("REFUSED_INPUT_DATE_FORMAT") else if subIn.SStr? && ParseInstant(subIn.s).ParseErrInvalid? then SomeStr("REFUSED_INPUT_DATE_INVALID") else if regIn.RWrongType? then SomeStr("REFUSED_INPUT_WRONG_TYPE") else if regIn.RArray? && ValidateRegistrations(regIn.items, 0, []).RegErr? then SomeStr(ValidateRegistrations(regIn.items, 0, []).code) else if dueIn.NWrongType? then SomeStr("REFUSED_INPUT_WRONG_TYPE") else if dueIn.NNaN? || dueIn.NPosInf? || dueIn.NNegInf? then SomeStr("REFUSED_INPUT_UNSAFE_NUMBER") else if dueIn.NFrac? && (dueIn.den <= 0 || dueIn.num % dueIn.den != 0) then SomeStr("REFUSED_INPUT_NOT_INTEGER") else if dueIn.NFrac? && (dueIn.num / dueIn.den < -MAX_SAFE_INT || dueIn.num / dueIn.den > MAX_SAFE_INT) then SomeStr("REFUSED_INPUT_UNSAFE_INTEGER") else if dueIn.NFrac? && (dueIn.num / dueIn.den < 1 || dueIn.num / dueIn.den > 90) then SomeStr("REFUSED_INPUT_OUT_OF_RANGE") else if subIn.SStr? && ParseInstant(subIn.s).ms > ParseInstant(asOfIn.s).ms then SomeStr("REFUSED_SUBMISSION_AFTER_AS_OF") else NoStr)
  ensures o.field == (if !isPlainObj then SomeStr("policy_parameters") else if FirstUnknownKey(keys).SomeStr? then FirstUnknownKey(keys) else if purposeIn != SStr("own_fit_review") then SomeStr("purpose") else if snapshotIn != SStr(SNAPSHOT_ID) then SomeStr("regime_snapshot") else if !asOfIn.SStr? || !ParseInstant(asOfIn.s).ParseOk? then SomeStr("as_of") else if !carryingIn.BBool? then SomeStr("currently_carrying_on_uk_activity") else if subIn.SWrongType? || (subIn.SStr? && !ParseInstant(subIn.s).ParseOk?) then SomeStr("application_submitted_at") else if regIn.RWrongType? then SomeStr("existing_registrations") else if regIn.RArray? && ValidateRegistrations(regIn.items, 0, []).RegErr? then SomeStr(ValidateRegistrations(regIn.items, 0, []).field) else if !dueIn.NMissing? && !dueIn.NNull? && (!dueIn.NFrac? || dueIn.den <= 0 || dueIn.num % dueIn.den != 0 || dueIn.num / dueIn.den < 1 || dueIn.num / dueIn.den > 90) then SomeStr("due_soon_days") else if subIn.SStr? && ParseInstant(subIn.s).ms > ParseInstant(asOfIn.s).ms then SomeStr("application_submitted_at") else NoStr)
  ensures o.detail == (if !isPlainObj then SomeStr("must be an object") else if FirstUnknownKey(keys).SomeStr? then SomeStr("unknown input field") else if purposeIn.SMissing? || purposeIn.SNull? then SomeStr("required") else if purposeIn.SWrongType? then SomeStr("must be a string") else if purposeIn.s != "own_fit_review" && purposeIn.s != "authorisation_opinion" && purposeIn.s != "legal_advice" && purposeIn.s != "outcome_prediction" then SomeStr("not in the allowed list") else if purposeIn.s != "own_fit_review" then SomeStr("only own_fit_review computes") else if snapshotIn.SMissing? || snapshotIn.SNull? then SomeStr("required") else if snapshotIn.SWrongType? then SomeStr("must be a string") else if snapshotIn.s != SNAPSHOT_ID then SomeStr("does not match the pinned snapshot") else if asOfIn.SMissing? || asOfIn.SNull? then SomeStr("required") else if asOfIn.SWrongType? then SomeStr("must be a string") else if ParseInstant(asOfIn.s).ParseErrFormat? then SomeStr("ISO-8601 date-time with an offset is required") else if ParseInstant(asOfIn.s).ParseErrInvalid? then SomeStr("not a real date and time") else if carryingIn.BMissing? || carryingIn.BNull? then SomeStr("required") else if carryingIn.BWrongType? then SomeStr("must be a boolean") else if subIn.SWrongType? then SomeStr("must be a string") else if subIn.SStr? && ParseInstant(subIn.s).ParseErrFormat? then SomeStr("ISO-8601 date-time with an offset is required") else if subIn.SStr? && ParseInstant(subIn.s).ParseErrInvalid? then SomeStr("not a real date and time") else if regIn.RWrongType? then SomeStr("must be an array") else if regIn.RArray? && ValidateRegistrations(regIn.items, 0, []).RegErr? then SomeStr(ValidateRegistrations(regIn.items, 0, []).detail) else if dueIn.NWrongType? then SomeStr("must be a number") else if dueIn.NNaN? || dueIn.NPosInf? || dueIn.NNegInf? then SomeStr("must be finite") else if dueIn.NFrac? && (dueIn.den <= 0 || dueIn.num % dueIn.den != 0) then SomeStr("must be a whole number") else if dueIn.NFrac? && (dueIn.num / dueIn.den < -MAX_SAFE_INT || dueIn.num / dueIn.den > MAX_SAFE_INT) then SomeStr("outside the safe integer range") else if dueIn.NFrac? && (dueIn.num / dueIn.den < 1 || dueIn.num / dueIn.den > 90) then SomeStr("must be 1 to 90") else if subIn.SStr? && ParseInstant(subIn.s).ms > ParseInstant(asOfIn.s).ms then SomeStr("is later than as_of") else NoStr)
  ensures o.reason == (if o.refusal_code == SomeStr("REFUSED_ADVICE_SCOPE") then SomeStr(ADVICE_REFUSAL_REASON) else NoStr)
  ensures o.expected_regime_snapshot == (if o.refusal_code == SomeStr("REFUSED_REGIME_SNAPSHOT_MISMATCH") then SomeStr(SNAPSHOT_ID) else NoStr)
  ensures o.regime_snapshot == (if o.refused then NoStr else SomeStr(SNAPSHOT_ID))
  ensures o.window_status == (if o.refused then NoStr else SomeStr(if ParseInstant(asOfIn.s).ms < WINDOW_OPEN_MS then "BEFORE_WINDOW" else if ParseInstant(asOfIn.s).ms < CLOSE_MINUTE_START_MS then "WINDOW_OPEN" else if ParseInstant(asOfIn.s).ms < AFTER_WINDOW_MS then "WINDOW_BOUNDARY_INDETERMINATE" else "WINDOW_CLOSED"))
  ensures o.time_to_close == (if !o.refused && o.window_status == SomeStr("WINDOW_OPEN") then SomeTimeLeft(TimeLeft((CLOSE_MINUTE_START_MS - ParseInstant(asOfIn.s).ms) / DAY_MS, ((CLOSE_MINUTE_START_MS - ParseInstant(asOfIn.s).ms) % DAY_MS) / HOUR_MS)) else NoTimeLeft)
  ensures o.submission_position == (if o.refused || !subIn.SStr? then NoStr else SomeStr(if ParseInstant(subIn.s).ms < WINDOW_OPEN_MS then "BEFORE_WINDOW_OPENED" else if ParseInstant(subIn.s).ms < CLOSE_MINUTE_START_MS then "IN_WINDOW" else if ParseInstant(subIn.s).ms < AFTER_WINDOW_MS then "BOUNDARY_INDETERMINATE" else "AFTER_WINDOW"))
  ensures o.provision_path == (if o.refused then NoStr else SomeStr(if !carryingIn.b then "NEW_ENTRANT_NO_SAVING_PATH" else if subIn.SStr? then (if ParseInstant(subIn.s).ms < WINDOW_OPEN_MS then "PRE_WINDOW_SUBMISSION_TREATMENT_NOT_DETERMINED" else if ParseInstant(subIn.s).ms < CLOSE_MINUTE_START_MS then "SAVING_PROVISION_IF_CONDITIONS_MET" else if ParseInstant(subIn.s).ms < AFTER_WINDOW_MS then "INDETERMINATE_AT_WINDOW_BOUNDARY" else if ParseInstant(subIn.s).ms >= COMMENCEMENT_START_MS then "SUBMITTED_AT_OR_AFTER_COMMENCEMENT_NOT_COVERED" else "TRANSITIONAL_IF_UNDETERMINED_AT_COMMENCEMENT") else if ParseInstant(asOfIn.s).ms < CLOSE_MINUTE_START_MS then "APPLY_IN_WINDOW_TO_PRESERVE_SAVING_PATH" else if ParseInstant(asOfIn.s).ms < AFTER_WINDOW_MS then "INDETERMINATE_AT_WINDOW_BOUNDARY" else "RUN_OFF_BEFORE_COMMENCEMENT"))
  ensures o.restrictions == (if !o.refused && o.provision_path == SomeStr("TRANSITIONAL_IF_UNDETERMINED_AT_COMMENCEMENT") then SomeStrSeq(["no_new_uk_customers", "performance_of_pre_existing_contracts_only"]) else NoStrSeq)
  ensures o.expedition == (if !o.refused && o.provision_path == SomeStr("TRANSITIONAL_IF_UNDETERMINED_AT_COMMENCEMENT") then SomeStr("not_expected") else NoStr)
  ensures o.registration_notes == (if o.refused then [] else if regIn.RArray? then BuildRegistrationNotes(ValidateRegistrations(regIn.items, 0, []).regs) else [])
  ensures o.docket_records == (if o.refused then [] else [DocketRecord("2026-09-30", "application window opens", "milestone", "fca-direction-rap", ParseInstant(asOfIn.s).ms >= WINDOW_OPEN_MS), DocketRecord("2027-02-28", "application window closes (last minute 23:59 GMT)", "deadline", "fca-direction-rap", ParseInstant(asOfIn.s).ms >= AFTER_WINDOW_MS), DocketRecord("2027-10-25", "full commencement day", "milestone", "uksi-2026-102", ParseInstant(asOfIn.s).ms >= COMMENCEMENT_START_MS)])
  ensures o.due_soon_days == (if o.refused then NoInt else SomeInt(if dueIn.NFrac? then dueIn.num / dueIn.den else 14))
  ensures o.due_soon_days_is_default == (if o.refused then NoBool else SomeBool(dueIn.NMissing? || dueIn.NNull?))
  ensures o.regime_watch == (if o.refused then [] else REGIME_WATCH)
  ensures o.snapshot_expired == (if o.refused then NoBool else SomeBool(ParseInstant(asOfIn.s).ms >= SNAPSHOT_EXPIRES_FROM_MS))
  ensures o.as_of_after_commencement == (if o.refused then NoBool else SomeBool(ParseInstant(asOfIn.s).ms >= COMMENCEMENT_START_MS))
  ensures o.gate_policy == (if o.refused then "did_not_run" else if o.snapshot_expired == SomeBool(true) || o.submission_position == SomeStr("BOUNDARY_INDETERMINATE") || o.window_status == SomeStr("WINDOW_BOUNDARY_INDETERMINATE") || o.as_of_after_commencement == SomeBool(true) || o.provision_path == SomeStr("TRANSITIONAL_IF_UNDETERMINED_AT_COMMENCEMENT") || o.provision_path == SomeStr("RUN_OFF_BEFORE_COMMENCEMENT") || o.provision_path == SomeStr("PRE_WINDOW_SUBMISSION_TREATMENT_NOT_DETERMINED") || o.provision_path == SomeStr("SUBMITTED_AT_OR_AFTER_COMMENCEMENT_NOT_COVERED") || o.provision_path == SomeStr("INDETERMINATE_AT_WINDOW_BOUNDARY") then "review_required" else "auto_pass")
  ensures o.fit_read_only == true
  ensures o.not_legal_advice == true
  ensures o.not_an_authorisation_opinion == true
  ensures o.does_not_predict_fca_outcome == true
  ensures o.reliance_notice == RELIANCE_NOTICE
  ensures o.caveats == (if o.refused then [] else (if o.snapshot_expired == SomeBool(true) then [CAVEAT_SNAPSHOT_EXPIRED] else []) + [CAVEAT_SAVING, CAVEAT_EXTENSION] + (if o.provision_path == SomeStr("TRANSITIONAL_IF_UNDETERMINED_AT_COMMENCEMENT") then [CAVEAT_TRANSITIONAL] else if o.provision_path == SomeStr("RUN_OFF_BEFORE_COMMENCEMENT") then [CAVEAT_RUN_OFF] else []))
  ensures o.warnings == (if o.refused then (if o.refusal_code.SomeStr? then [o.refusal_code.s] else []) else (if o.gate_policy == "review_required" then ["REVIEW_REQUIRED"] else []) + (if o.snapshot_expired == SomeBool(true) then ["SNAPSHOT_EXPIRED"] else []) + (if o.submission_position == SomeStr("BOUNDARY_INDETERMINATE") || o.window_status == SomeStr("WINDOW_BOUNDARY_INDETERMINATE") then ["WINDOW_BOUNDARY_INDETERMINATE"] else []) + (if o.as_of_after_commencement == SomeBool(true) then ["AS_OF_AFTER_COMMENCEMENT"] else []))
{
  if !isPlainObj {
    o := MakeRefusal("REFUSED_INPUT_WRONG_TYPE", "policy_parameters", "must be an object");
    return;
  }

  var unk := FirstUnknownKey(keys);
  if unk.SomeStr? {
    o := MakeRefusal("REFUSED_UNKNOWN_FIELD", unk.s, "unknown input field");
    return;
  }

  if purposeIn.SMissing? || purposeIn.SNull? {
    o := MakeRefusal("REFUSED_INPUT_MISSING", "purpose", "required");
    return;
  }
  if purposeIn.SWrongType? {
    o := MakeRefusal("REFUSED_INPUT_WRONG_TYPE", "purpose", "must be a string");
    return;
  }
  if purposeIn.s != "own_fit_review" && purposeIn.s != "authorisation_opinion" && purposeIn.s != "legal_advice" && purposeIn.s != "outcome_prediction" {
    o := MakeRefusal("REFUSED_INPUT_ENUM", "purpose", "not in the allowed list");
    return;
  }
  if purposeIn.s != "own_fit_review" {
    o := MakeRefusal("REFUSED_ADVICE_SCOPE", "purpose", "only own_fit_review computes");
    return;
  }

  if snapshotIn.SMissing? || snapshotIn.SNull? {
    o := MakeRefusal("REFUSED_INPUT_MISSING", "regime_snapshot", "required");
    return;
  }
  if snapshotIn.SWrongType? {
    o := MakeRefusal("REFUSED_INPUT_WRONG_TYPE", "regime_snapshot", "must be a string");
    return;
  }
  if snapshotIn.s != SNAPSHOT_ID {
    o := MakeRefusal("REFUSED_REGIME_SNAPSHOT_MISMATCH", "regime_snapshot", "does not match the pinned snapshot");
    return;
  }

  if asOfIn.SMissing? || asOfIn.SNull? {
    o := MakeRefusal("REFUSED_INPUT_MISSING", "as_of", "required");
    return;
  }
  if asOfIn.SWrongType? {
    o := MakeRefusal("REFUSED_INPUT_WRONG_TYPE", "as_of", "must be a string");
    return;
  }
  var asOfParsed := ParseInstant(asOfIn.s);
  if asOfParsed.ParseErrFormat? {
    o := MakeRefusal("REFUSED_INPUT_DATE_FORMAT", "as_of", "ISO-8601 date-time with an offset is required");
    return;
  }
  if asOfParsed.ParseErrInvalid? {
    o := MakeRefusal("REFUSED_INPUT_DATE_INVALID", "as_of", "not a real date and time");
    return;
  }
  var asOfMs := asOfParsed.ms;

  if carryingIn.BMissing? || carryingIn.BNull? {
    o := MakeRefusal("REFUSED_INPUT_MISSING", "currently_carrying_on_uk_activity", "required");
    return;
  }
  if carryingIn.BWrongType? {
    o := MakeRefusal("REFUSED_INPUT_WRONG_TYPE", "currently_carrying_on_uk_activity", "must be a boolean");
    return;
  }

  var hasSub := false;
  var subMs := 0;
  if subIn.SWrongType? {
    o := MakeRefusal("REFUSED_INPUT_WRONG_TYPE", "application_submitted_at", "must be a string");
    return;
  } else if subIn.SStr? {
    var subParsed := ParseInstant(subIn.s);
    if subParsed.ParseErrFormat? {
      o := MakeRefusal("REFUSED_INPUT_DATE_FORMAT", "application_submitted_at", "ISO-8601 date-time with an offset is required");
      return;
    }
    if subParsed.ParseErrInvalid? {
      o := MakeRefusal("REFUSED_INPUT_DATE_INVALID", "application_submitted_at", "not a real date and time");
      return;
    }
    hasSub := true;
    subMs := subParsed.ms;
  }

  var regs: seq<seq<char>> := [];
  if regIn.RWrongType? {
    o := MakeRefusal("REFUSED_INPUT_WRONG_TYPE", "existing_registrations", "must be an array");
    return;
  } else if regIn.RArray? {
    var rc := ValidateRegistrations(regIn.items, 0, []);
    if rc.RegErr? {
      o := MakeRefusal(rc.code, rc.field, rc.detail);
      return;
    }
    regs := rc.regs;
  }

  var dueSoon := 14;
  var dueDef := true;
  if dueIn.NWrongType? {
    o := MakeRefusal("REFUSED_INPUT_WRONG_TYPE", "due_soon_days", "must be a number");
    return;
  }
  if dueIn.NNaN? || dueIn.NPosInf? || dueIn.NNegInf? {
    o := MakeRefusal("REFUSED_INPUT_UNSAFE_NUMBER", "due_soon_days", "must be finite");
    return;
  }
  if dueIn.NFrac? {
    if dueIn.den <= 0 || dueIn.num % dueIn.den != 0 {
      o := MakeRefusal("REFUSED_INPUT_NOT_INTEGER", "due_soon_days", "must be a whole number");
      return;
    }
    var d := dueIn.num / dueIn.den;
    if d < -MAX_SAFE_INT || d > MAX_SAFE_INT {
      o := MakeRefusal("REFUSED_INPUT_UNSAFE_INTEGER", "due_soon_days", "outside the safe integer range");
      return;
    }
    if d < 1 || d > 90 {
      o := MakeRefusal("REFUSED_INPUT_OUT_OF_RANGE", "due_soon_days", "must be 1 to 90");
      return;
    }
    dueSoon := d;
    dueDef := false;
  }

  if hasSub && subMs > asOfMs {
    o := MakeRefusal("REFUSED_SUBMISSION_AFTER_AS_OF", "application_submitted_at", "is later than as_of");
    return;
  }

  var win :=
    if asOfMs < WINDOW_OPEN_MS then "BEFORE_WINDOW"
    else if asOfMs < CLOSE_MINUTE_START_MS then "WINDOW_OPEN"
    else if asOfMs < AFTER_WINDOW_MS then "WINDOW_BOUNDARY_INDETERMINATE"
    else "WINDOW_CLOSED";

  var ttc :=
    if win == "WINDOW_OPEN" then
      SomeTimeLeft(TimeLeft((CLOSE_MINUTE_START_MS - asOfMs) / DAY_MS, ((CLOSE_MINUTE_START_MS - asOfMs) % DAY_MS) / HOUR_MS))
    else NoTimeLeft;

  var subPos :=
    if !hasSub then NoStr
    else SomeStr(
      if subMs < WINDOW_OPEN_MS then "BEFORE_WINDOW_OPENED"
      else if subMs < CLOSE_MINUTE_START_MS then "IN_WINDOW"
      else if subMs < AFTER_WINDOW_MS then "BOUNDARY_INDETERMINATE"
      else "AFTER_WINDOW"
    );

  var snapExp := asOfMs >= SNAPSHOT_EXPIRES_FROM_MS;
  var afterComm := asOfMs >= COMMENCEMENT_START_MS;

  var path :=
    if !carryingIn.b then "NEW_ENTRANT_NO_SAVING_PATH"
    else if hasSub then (
      if subMs < WINDOW_OPEN_MS then "PRE_WINDOW_SUBMISSION_TREATMENT_NOT_DETERMINED"
      else if subMs < CLOSE_MINUTE_START_MS then "SAVING_PROVISION_IF_CONDITIONS_MET"
      else if subMs < AFTER_WINDOW_MS then "INDETERMINATE_AT_WINDOW_BOUNDARY"
      else if subMs >= COMMENCEMENT_START_MS then "SUBMITTED_AT_OR_AFTER_COMMENCEMENT_NOT_COVERED"
      else "TRANSITIONAL_IF_UNDETERMINED_AT_COMMENCEMENT"
    )
    else if asOfMs < CLOSE_MINUTE_START_MS then "APPLY_IN_WINDOW_TO_PRESERVE_SAVING_PATH"
    else if asOfMs < AFTER_WINDOW_MS then "INDETERMINATE_AT_WINDOW_BOUNDARY"
    else "RUN_OFF_BEFORE_COMMENCEMENT";

  var restr :=
    if path == "TRANSITIONAL_IF_UNDETERMINED_AT_COMMENCEMENT" then
      SomeStrSeq(["no_new_uk_customers", "performance_of_pre_existing_contracts_only"])
    else NoStrSeq;

  var exped :=
    if path == "TRANSITIONAL_IF_UNDETERMINED_AT_COMMENCEMENT" then SomeStr("not_expected")
    else NoStr;

  var regNotes := if regIn.RArray? then BuildRegistrationNotes(regs) else [];

  var dockets := [
    DocketRecord("2026-09-30", "application window opens", "milestone", "fca-direction-rap", asOfMs >= WINDOW_OPEN_MS),
    DocketRecord("2027-02-28", "application window closes (last minute 23:59 GMT)", "deadline", "fca-direction-rap", asOfMs >= AFTER_WINDOW_MS),
    DocketRecord("2027-10-25", "full commencement day", "milestone", "uksi-2026-102", asOfMs >= COMMENCEMENT_START_MS)
  ];

  var needsReview :=
    snapExp ||
    subPos == SomeStr("BOUNDARY_INDETERMINATE") ||
    win == "WINDOW_BOUNDARY_INDETERMINATE" ||
    afterComm ||
    path == "TRANSITIONAL_IF_UNDETERMINED_AT_COMMENCEMENT" ||
    path == "RUN_OFF_BEFORE_COMMENCEMENT" ||
    path == "PRE_WINDOW_SUBMISSION_TREATMENT_NOT_DETERMINED" ||
    path == "SUBMITTED_AT_OR_AFTER_COMMENCEMENT_NOT_COVERED" ||
    path == "INDETERMINATE_AT_WINDOW_BOUNDARY";

  var gate := if needsReview then "review_required" else "auto_pass";

  var cavs :=
    (if snapExp then [CAVEAT_SNAPSHOT_EXPIRED] else [])
    + [CAVEAT_SAVING, CAVEAT_EXTENSION]
    + (if path == "TRANSITIONAL_IF_UNDETERMINED_AT_COMMENCEMENT" then [CAVEAT_TRANSITIONAL]
       else if path == "RUN_OFF_BEFORE_COMMENCEMENT" then [CAVEAT_RUN_OFF]
       else []);

  var warns :=
    (if needsReview then ["REVIEW_REQUIRED"] else [])
    + (if snapExp then ["SNAPSHOT_EXPIRED"] else [])
    + (if subPos == SomeStr("BOUNDARY_INDETERMINATE") || win == "WINDOW_BOUNDARY_INDETERMINATE" then ["WINDOW_BOUNDARY_INDETERMINATE"] else [])
    + (if afterComm then ["AS_OF_AFTER_COMMENCEMENT"] else []);

  o := Output(
    false,
    NoStr,
    NoStr,
    NoStr,
    NoStr,
    NoStr,
    SomeStr(SNAPSHOT_ID),
    SomeStr(win),
    ttc,
    subPos,
    SomeStr(path),
    restr,
    exped,
    regNotes,
    dockets,
    SomeInt(dueSoon),
    SomeBool(dueDef),
    REGIME_WATCH,
    SomeBool(snapExp),
    SomeBool(afterComm),
    gate,
    true,
    true,
    true,
    true,
    RELIANCE_NOTICE,
    cavs,
    warns
  );
}

method TwinComputeFull(
  isPlainObj: bool,
  keys: seq<seq<char>>,
  purposeIn: StrInput,
  snapshotIn: StrInput,
  asOfIn: StrInput,
  carryingIn: BoolInput,
  subIn: StrInput,
  regIn: RegInput,
  dueIn: NumInput
) returns (o: Output)
{
  o := TwinCompute(isPlainObj, keys, purposeIn, snapshotIn, asOfIn, carryingIn, subIn, regIn, dueIn);
}

method AssertSpec(
  isPlainObj: bool,
  keys: seq<seq<char>>,
  purposeIn: StrInput,
  snapshotIn: StrInput,
  asOfIn: StrInput,
  carryingIn: BoolInput,
  subIn: StrInput,
  regIn: RegInput,
  dueIn: NumInput
)
{
  var o := TwinCompute(isPlainObj, keys, purposeIn, snapshotIn, asOfIn, carryingIn, subIn, regIn, dueIn);
  assert o.refused == (!isPlainObj || FirstUnknownKey(keys).SomeStr? || purposeIn != SStr("own_fit_review") || snapshotIn != SStr(SNAPSHOT_ID) || !asOfIn.SStr? || !ParseInstant(asOfIn.s).ParseOk? || !carryingIn.BBool? || subIn.SWrongType? || (subIn.SStr? && !ParseInstant(subIn.s).ParseOk?) || regIn.RWrongType? || (regIn.RArray? && ValidateRegistrations(regIn.items, 0, []).RegErr?) || (!dueIn.NMissing? && !dueIn.NNull? && (!dueIn.NFrac? || dueIn.den <= 0 || dueIn.num % dueIn.den != 0 || dueIn.num / dueIn.den < 1 || dueIn.num / dueIn.den > 90)) || (subIn.SStr? && ParseInstant(subIn.s).ms > ParseInstant(asOfIn.s).ms));
  assert o.refusal_code == (if !isPlainObj then SomeStr("REFUSED_INPUT_WRONG_TYPE") else if FirstUnknownKey(keys).SomeStr? then SomeStr("REFUSED_UNKNOWN_FIELD") else if purposeIn.SMissing? || purposeIn.SNull? then SomeStr("REFUSED_INPUT_MISSING") else if purposeIn.SWrongType? then SomeStr("REFUSED_INPUT_WRONG_TYPE") else if purposeIn.s != "own_fit_review" && purposeIn.s != "authorisation_opinion" && purposeIn.s != "legal_advice" && purposeIn.s != "outcome_prediction" then SomeStr("REFUSED_INPUT_ENUM") else if purposeIn.s != "own_fit_review" then SomeStr("REFUSED_ADVICE_SCOPE") else if snapshotIn.SMissing? || snapshotIn.SNull? then SomeStr("REFUSED_INPUT_MISSING") else if snapshotIn.SWrongType? then SomeStr("REFUSED_INPUT_WRONG_TYPE") else if snapshotIn.s != SNAPSHOT_ID then SomeStr("REFUSED_REGIME_SNAPSHOT_MISMATCH") else if asOfIn.SMissing? || asOfIn.SNull? then SomeStr("REFUSED_INPUT_MISSING") else if asOfIn.SWrongType? then SomeStr("REFUSED_INPUT_WRONG_TYPE") else if ParseInstant(asOfIn.s).ParseErrFormat? then SomeStr("REFUSED_INPUT_DATE_FORMAT") else if ParseInstant(asOfIn.s).ParseErrInvalid? then SomeStr("REFUSED_INPUT_DATE_INVALID") else if carryingIn.BMissing? || carryingIn.BNull? then SomeStr("REFUSED_INPUT_MISSING") else if carryingIn.BWrongType? then SomeStr("REFUSED_INPUT_WRONG_TYPE") else if subIn.SWrongType? then SomeStr("REFUSED_INPUT_WRONG_TYPE") else if subIn.SStr? && ParseInstant(subIn.s).ParseErrFormat? then SomeStr("REFUSED_INPUT_DATE_FORMAT") else if subIn.SStr? && ParseInstant(subIn.s).ParseErrInvalid? then SomeStr("REFUSED_INPUT_DATE_INVALID") else if regIn.RWrongType? then SomeStr("REFUSED_INPUT_WRONG_TYPE") else if regIn.RArray? && ValidateRegistrations(regIn.items, 0, []).RegErr? then SomeStr(ValidateRegistrations(regIn.items, 0, []).code) else if dueIn.NWrongType? then SomeStr("REFUSED_INPUT_WRONG_TYPE") else if dueIn.NNaN? || dueIn.NPosInf? || dueIn.NNegInf? then SomeStr("REFUSED_INPUT_UNSAFE_NUMBER") else if dueIn.NFrac? && (dueIn.den <= 0 || dueIn.num % dueIn.den != 0) then SomeStr("REFUSED_INPUT_NOT_INTEGER") else if dueIn.NFrac? && (dueIn.num / dueIn.den < -MAX_SAFE_INT || dueIn.num / dueIn.den > MAX_SAFE_INT) then SomeStr("REFUSED_INPUT_UNSAFE_INTEGER") else if dueIn.NFrac? && (dueIn.num / dueIn.den < 1 || dueIn.num / dueIn.den > 90) then SomeStr("REFUSED_INPUT_OUT_OF_RANGE") else if subIn.SStr? && ParseInstant(subIn.s).ms > ParseInstant(asOfIn.s).ms then SomeStr("REFUSED_SUBMISSION_AFTER_AS_OF") else NoStr);
  assert o.field == (if !isPlainObj then SomeStr("policy_parameters") else if FirstUnknownKey(keys).SomeStr? then FirstUnknownKey(keys) else if purposeIn != SStr("own_fit_review") then SomeStr("purpose") else if snapshotIn != SStr(SNAPSHOT_ID) then SomeStr("regime_snapshot") else if !asOfIn.SStr? || !ParseInstant(asOfIn.s).ParseOk? then SomeStr("as_of") else if !carryingIn.BBool? then SomeStr("currently_carrying_on_uk_activity") else if subIn.SWrongType? || (subIn.SStr? && !ParseInstant(subIn.s).ParseOk?) then SomeStr("application_submitted_at") else if regIn.RWrongType? then SomeStr("existing_registrations") else if regIn.RArray? && ValidateRegistrations(regIn.items, 0, []).RegErr? then SomeStr(ValidateRegistrations(regIn.items, 0, []).field) else if !dueIn.NMissing? && !dueIn.NNull? && (!dueIn.NFrac? || dueIn.den <= 0 || dueIn.num % dueIn.den != 0 || dueIn.num / dueIn.den < 1 || dueIn.num / dueIn.den > 90) then SomeStr("due_soon_days") else if subIn.SStr? && ParseInstant(subIn.s).ms > ParseInstant(asOfIn.s).ms then SomeStr("application_submitted_at") else NoStr);
  assert o.detail == (if !isPlainObj then SomeStr("must be an object") else if FirstUnknownKey(keys).SomeStr? then SomeStr("unknown input field") else if purposeIn.SMissing? || purposeIn.SNull? then SomeStr("required") else if purposeIn.SWrongType? then SomeStr("must be a string") else if purposeIn.s != "own_fit_review" && purposeIn.s != "authorisation_opinion" && purposeIn.s != "legal_advice" && purposeIn.s != "outcome_prediction" then SomeStr("not in the allowed list") else if purposeIn.s != "own_fit_review" then SomeStr("only own_fit_review computes") else if snapshotIn.SMissing? || snapshotIn.SNull? then SomeStr("required") else if snapshotIn.SWrongType? then SomeStr("must be a string") else if snapshotIn.s != SNAPSHOT_ID then SomeStr("does not match the pinned snapshot") else if asOfIn.SMissing? || asOfIn.SNull? then SomeStr("required") else if asOfIn.SWrongType? then SomeStr("must be a string") else if ParseInstant(asOfIn.s).ParseErrFormat? then SomeStr("ISO-8601 date-time with an offset is required") else if ParseInstant(asOfIn.s).ParseErrInvalid? then SomeStr("not a real date and time") else if carryingIn.BMissing? || carryingIn.BNull? then SomeStr("required") else if carryingIn.BWrongType? then SomeStr("must be a boolean") else if subIn.SWrongType? then SomeStr("must be a string") else if subIn.SStr? && ParseInstant(subIn.s).ParseErrFormat? then SomeStr("ISO-8601 date-time with an offset is required") else if subIn.SStr? && ParseInstant(subIn.s).ParseErrInvalid? then SomeStr("not a real date and time") else if regIn.RWrongType? then SomeStr("must be an array") else if regIn.RArray? && ValidateRegistrations(regIn.items, 0, []).RegErr? then SomeStr(ValidateRegistrations(regIn.items, 0, []).detail) else if dueIn.NWrongType? then SomeStr("must be a number") else if dueIn.NNaN? || dueIn.NPosInf? || dueIn.NNegInf? then SomeStr("must be finite") else if dueIn.NFrac? && (dueIn.den <= 0 || dueIn.num % dueIn.den != 0) then SomeStr("must be a whole number") else if dueIn.NFrac? && (dueIn.num / dueIn.den < -MAX_SAFE_INT || dueIn.num / dueIn.den > MAX_SAFE_INT) then SomeStr("outside the safe integer range") else if dueIn.NFrac? && (dueIn.num / dueIn.den < 1 || dueIn.num / dueIn.den > 90) then SomeStr("must be 1 to 90") else if subIn.SStr? && ParseInstant(subIn.s).ms > ParseInstant(asOfIn.s).ms then SomeStr("is later than as_of") else NoStr);
  assert o.reason == (if o.refusal_code == SomeStr("REFUSED_ADVICE_SCOPE") then SomeStr(ADVICE_REFUSAL_REASON) else NoStr);
  assert o.expected_regime_snapshot == (if o.refusal_code == SomeStr("REFUSED_REGIME_SNAPSHOT_MISMATCH") then SomeStr(SNAPSHOT_ID) else NoStr);
  assert o.regime_snapshot == (if o.refused then NoStr else SomeStr(SNAPSHOT_ID));
  assert o.window_status == (if o.refused then NoStr else SomeStr(if ParseInstant(asOfIn.s).ms < WINDOW_OPEN_MS then "BEFORE_WINDOW" else if ParseInstant(asOfIn.s).ms < CLOSE_MINUTE_START_MS then "WINDOW_OPEN" else if ParseInstant(asOfIn.s).ms < AFTER_WINDOW_MS then "WINDOW_BOUNDARY_INDETERMINATE" else "WINDOW_CLOSED"));
  assert o.time_to_close == (if !o.refused && o.window_status == SomeStr("WINDOW_OPEN") then SomeTimeLeft(TimeLeft((CLOSE_MINUTE_START_MS - ParseInstant(asOfIn.s).ms) / DAY_MS, ((CLOSE_MINUTE_START_MS - ParseInstant(asOfIn.s).ms) % DAY_MS) / HOUR_MS)) else NoTimeLeft);
  assert o.submission_position == (if o.refused || !subIn.SStr? then NoStr else SomeStr(if ParseInstant(subIn.s).ms < WINDOW_OPEN_MS then "BEFORE_WINDOW_OPENED" else if ParseInstant(subIn.s).ms < CLOSE_MINUTE_START_MS then "IN_WINDOW" else if ParseInstant(subIn.s).ms < AFTER_WINDOW_MS then "BOUNDARY_INDETERMINATE" else "AFTER_WINDOW"));
  assert o.provision_path == (if o.refused then NoStr else SomeStr(if !carryingIn.b then "NEW_ENTRANT_NO_SAVING_PATH" else if subIn.SStr? then (if ParseInstant(subIn.s).ms < WINDOW_OPEN_MS then "PRE_WINDOW_SUBMISSION_TREATMENT_NOT_DETERMINED" else if ParseInstant(subIn.s).ms < CLOSE_MINUTE_START_MS then "SAVING_PROVISION_IF_CONDITIONS_MET" else if ParseInstant(subIn.s).ms < AFTER_WINDOW_MS then "INDETERMINATE_AT_WINDOW_BOUNDARY" else if ParseInstant(subIn.s).ms >= COMMENCEMENT_START_MS then "SUBMITTED_AT_OR_AFTER_COMMENCEMENT_NOT_COVERED" else "TRANSITIONAL_IF_UNDETERMINED_AT_COMMENCEMENT") else if ParseInstant(asOfIn.s).ms < CLOSE_MINUTE_START_MS then "APPLY_IN_WINDOW_TO_PRESERVE_SAVING_PATH" else if ParseInstant(asOfIn.s).ms < AFTER_WINDOW_MS then "INDETERMINATE_AT_WINDOW_BOUNDARY" else "RUN_OFF_BEFORE_COMMENCEMENT"));
  assert o.restrictions == (if !o.refused && o.provision_path == SomeStr("TRANSITIONAL_IF_UNDETERMINED_AT_COMMENCEMENT") then SomeStrSeq(["no_new_uk_customers", "performance_of_pre_existing_contracts_only"]) else NoStrSeq);
  assert o.expedition == (if !o.refused && o.provision_path == SomeStr("TRANSITIONAL_IF_UNDETERMINED_AT_COMMENCEMENT") then SomeStr("not_expected") else NoStr);
  assert o.registration_notes == (if o.refused then [] else if regIn.RArray? then BuildRegistrationNotes(ValidateRegistrations(regIn.items, 0, []).regs) else []);
  assert o.docket_records == (if o.refused then [] else [DocketRecord("2026-09-30", "application window opens", "milestone", "fca-direction-rap", ParseInstant(asOfIn.s).ms >= WINDOW_OPEN_MS), DocketRecord("2027-02-28", "application window closes (last minute 23:59 GMT)", "deadline", "fca-direction-rap", ParseInstant(asOfIn.s).ms >= AFTER_WINDOW_MS), DocketRecord("2027-10-25", "full commencement day", "milestone", "uksi-2026-102", ParseInstant(asOfIn.s).ms >= COMMENCEMENT_START_MS)]);
  assert o.due_soon_days == (if o.refused then NoInt else SomeInt(if dueIn.NFrac? then dueIn.num / dueIn.den else 14));
  assert o.due_soon_days_is_default == (if o.refused then NoBool else SomeBool(dueIn.NMissing? || dueIn.NNull?));
  assert o.regime_watch == (if o.refused then [] else REGIME_WATCH);
  assert o.snapshot_expired == (if o.refused then NoBool else SomeBool(ParseInstant(asOfIn.s).ms >= SNAPSHOT_EXPIRES_FROM_MS));
  assert o.as_of_after_commencement == (if o.refused then NoBool else SomeBool(ParseInstant(asOfIn.s).ms >= COMMENCEMENT_START_MS));
  assert o.gate_policy == (if o.refused then "did_not_run" else if o.snapshot_expired == SomeBool(true) || o.submission_position == SomeStr("BOUNDARY_INDETERMINATE") || o.window_status == SomeStr("WINDOW_BOUNDARY_INDETERMINATE") || o.as_of_after_commencement == SomeBool(true) || o.provision_path == SomeStr("TRANSITIONAL_IF_UNDETERMINED_AT_COMMENCEMENT") || o.provision_path == SomeStr("RUN_OFF_BEFORE_COMMENCEMENT") || o.provision_path == SomeStr("PRE_WINDOW_SUBMISSION_TREATMENT_NOT_DETERMINED") || o.provision_path == SomeStr("SUBMITTED_AT_OR_AFTER_COMMENCEMENT_NOT_COVERED") || o.provision_path == SomeStr("INDETERMINATE_AT_WINDOW_BOUNDARY") then "review_required" else "auto_pass");
  assert o.fit_read_only == true;
  assert o.not_legal_advice == true;
  assert o.not_an_authorisation_opinion == true;
  assert o.does_not_predict_fca_outcome == true;
  assert o.reliance_notice == RELIANCE_NOTICE;
  assert o.caveats == (if o.refused then [] else (if o.snapshot_expired == SomeBool(true) then [CAVEAT_SNAPSHOT_EXPIRED] else []) + [CAVEAT_SAVING, CAVEAT_EXTENSION] + (if o.provision_path == SomeStr("TRANSITIONAL_IF_UNDETERMINED_AT_COMMENCEMENT") then [CAVEAT_TRANSITIONAL] else if o.provision_path == SomeStr("RUN_OFF_BEFORE_COMMENCEMENT") then [CAVEAT_RUN_OFF] else []));
  assert o.warnings == (if o.refused then (if o.refusal_code.SomeStr? then [o.refusal_code.s] else []) else (if o.gate_policy == "review_required" then ["REVIEW_REQUIRED"] else []) + (if o.snapshot_expired == SomeBool(true) then ["SNAPSHOT_EXPIRED"] else []) + (if o.submission_position == SomeStr("BOUNDARY_INDETERMINATE") || o.window_status == SomeStr("WINDOW_BOUNDARY_INDETERMINATE") then ["WINDOW_BOUNDARY_INDETERMINATE"] else []) + (if o.as_of_after_commencement == SomeBool(true) then ["AS_OF_AFTER_COMMENCEMENT"] else []));
}

lemma WitnessInWindowSavingPath()
  ensures ParseInstant("2026-12-15T00:00:00Z") == ParseOk(1797292800000)
  ensures ParseInstant("2026-12-01T10:00:00Z") == ParseOk(1796119200000)
  ensures (CLOSE_MINUTE_START_MS - 1797292800000) / DAY_MS == 75
  ensures ((CLOSE_MINUTE_START_MS - 1797292800000) % DAY_MS) / HOUR_MS == 23
  ensures FirstUnknownKey(["purpose", "regime_snapshot", "currently_carrying_on_uk_activity", "as_of", "application_submitted_at"]) == NoStr
{
  reveal ParseInstant, FirstUnknownKey;
  assert DaysFromCivil(2026, 12, 15) == 20802;
  assert DaysFromCivil(2026, 12, 1) == 20788;
  assert FirstUnknownKey(["application_submitted_at"]) == NoStr;
  assert FirstUnknownKey(["as_of", "application_submitted_at"]) == NoStr;
  assert FirstUnknownKey(["currently_carrying_on_uk_activity", "as_of", "application_submitted_at"]) == NoStr;
  assert FirstUnknownKey(["regime_snapshot", "currently_carrying_on_uk_activity", "as_of", "application_submitted_at"]) == NoStr;
}

lemma WitnessLateTransitionalAndMilestones()
  ensures ParseInstant("2027-03-02T10:00:00Z") == ParseOk(1803981600000)
  ensures ParseInstant("2027-03-02T09:00:00Z") == ParseOk(1803978000000)
  ensures WINDOW_OPEN_MS < SNAPSHOT_EXPIRES_FROM_MS < CLOSE_MINUTE_START_MS < AFTER_WINDOW_MS < 1803978000000 < 1803981600000 < COMMENCEMENT_START_MS
  ensures AFTER_WINDOW_MS - CLOSE_MINUTE_START_MS == 60000
{
  reveal ParseInstant;
  assert DaysFromCivil(2027, 3, 2) == 20879;
}

lemma WitnessRefusalExamples()
  ensures FirstUnknownKey(["purpose", "wallet_address"]) == SomeStr("wallet_address")
  ensures ValidateRegistrations([SStr("psr"), SStr("psr")], 0, []) == RegErr("REFUSED_INPUT_DUPLICATE", "existing_registrations[1]", "duplicate entry")
  ensures ParseInstant("2027-02-29T00:00:00Z") == ParseErrInvalid
  ensures ParseInstant("2026-12-15T00:00:00") == ParseErrFormat
{
  reveal FirstUnknownKey, ValidateRegistrations, ParseInstant;
  assert forall i | 0 <= i < |"wallet_address"| :: IsSafeKeyChar("wallet_address"[i]);
  assert FirstUnknownKey(["wallet_address"]) == SomeStr("wallet_address");
  assert ValidateRegistrations([SStr("psr"), SStr("psr")], 1, ["psr"]) == RegErr("REFUSED_INPUT_DUPLICATE", "existing_registrations[1]", "duplicate entry");
  assert !IsLeap(2027);
}
