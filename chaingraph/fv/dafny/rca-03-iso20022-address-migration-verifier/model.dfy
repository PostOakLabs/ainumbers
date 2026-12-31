// Target: rca-03-iso20022-address-migration-verifier
// (Dafny new-kernel batch, 2026-12-12)
//
// Model of compute(pp)'s output_payload over exact values: strings are
// seq<char>, an optional record field is a Field(present, value, len) triple
// (present false means the JSON key was absent or null, exactly what the
// kernel's `rec.nm ?? '(blank)'` and `!rec.nm` see; len is the raw UTF-16
// code-unit length the kernel's .length reports, so astral characters are
// exact even though the seq itself is code-point based), counts are int, the
// readiness rate
// is a real rounded once to two decimals, the issue list is seq<seq<char>> and
// the failing records are seq<FailRec>. NO float types anywhere.
//
// SCOPE. TwinComputeFull takes the raw inputs of compute(pp) (records,
// strictness, trunc_threshold) and performs every check, comparison, lookup,
// sum and decision itself, then calls TwinCompute with the decided values.
// TwinCompute returns the output record. The driver only converts JSON and
// shapes the record; it evaluates nothing.
//
// Kernel behaviours modelled, in kernel order:
//   required fields nm/ctry/twn (trimmed-empty means missing);
//   country allowlist after trim+uppercase; a present non-empty raw ctry that
//   is not in the allowlist adds INVALID_COUNTRY_CODE (a present "" does not,
//   because the kernel tests `rec.ctry` for truthiness first);
//   the LIMITS loop nm/strt/bldg/pst/twn/ctry with raw lengths: over the limit
//   adds FIELD_EXCEEDS_LIMIT:<field>:<len>><limit> and sets truncation_risk,
//   at-or-above limit*trunc_threshold sets truncation_risk without an issue;
//   the GB/US/DE/FR/NL postcode rules on the trimmed ctry and trimmed pst,
//   where an invalid format is only reported in strictness == "strict";
//   strict mode adds MISSING_STREET for a blank street;
//   status PASS / FAIL (any MISSING_* or INVALID_COUNTRY*) / WARN otherwise;
//   the counts, the two-decimal readiness rate, the 20-record failing cap,
//   the verdict thresholds and the compliance flags (flags are modelled but
//   live outside output_payload and are not twin-compared).
//
// Left out, and why:
//   - compliance_flags is outside output_payload in the kernel; it is computed
//     and pinned in the model for completeness but the driver does not return
//     it and twin-compare.json never lists it.
//   - buildArtifact, execution_hash and the chain metadata are outside
//     compute(pp) and cannot change output_payload.
//   - Presentation text: the kernel has no detail text beyond the code strings,
//     which are modelled verbatim.
//   - A non-string record field (number/boolean/object) is outside the corpus:
//     the kernel would throw on .trim for the text fields, and the driver maps
//     a non-string to the absent case (Field(false, "")). A JSON null also
//     crosses as absent, matching `rec.nm ?? '(blank)'`.
//   - trunc_threshold is a JSON number; the model takes it as an exact real
//     and the driver converts the number to that real. Numeric strings and
//     booleans in that slot are outside the corpus.
//   - Trim covers the full JS whitespace set that String.prototype.trim
//     removes (space, tab, CR, LF, VT, FF, NBSP, U+2000-U+200A,
//     U+2028/U+2029/U+202F/U+205F/U+3000, U+FEFF), matching the kernel.

datatype Field = Field(present: bool, value: seq<char>, len: int)

datatype Rec = Rec(
  nm: Field,
  strt: Field,
  bldg: Field,
  pst: Field,
  twn: Field,
  ctry: Field
)

datatype FailRec = FailRec(
  index: int,
  name: seq<char>,
  country: seq<char>,
  status: seq<char>,
  issues: seq<seq<char>>,
  truncation: bool
)

datatype BatchSummary = BatchSummary(
  total: int,
  passed: int,
  warned: int,
  failed: int,
  truncationrisk: int
)

datatype Out = Out(
  verdict: seq<char>,
  readinesspct: real,
  batchsummary: BatchSummary,
  failingrecords: seq<FailRec>,
  complianceflags: seq<seq<char>>
)

// ── optional inputs and the built-in defaults, decided in Dafny ──────────────
// The kernel's compute(pp) substitutes DEFAULT_RECORDS when pp.records is
// undefined or null, "standard" when pp.strictness is not a string and 0.80
// when pp.trunc_threshold is not a number. Those defaults are decisions on
// the input, so they live in this model. The driver only tags absent (undefined
// or null) versus present; a present non-string strictness or non-number
// threshold is tagged Other and maps to the same built-in default, which is
// what the previous driver did.

datatype MaybeRecords = RecordsAbsent | RecordsPresent(seq<Rec>)

datatype MaybeStrictness = StrictnessAbsent | StrictnessString(seq<char>) | StrictnessOther

datatype MaybeThreshold = ThresholdAbsent | ThresholdNumber(real) | ThresholdOther

// The five built-in records, exactly the kernel's DEFAULT_RECORDS in order.
function DefaultRecords(): seq<Rec>
{
  [
    Rec(Field(true, "Acme GmbH", 9), Field(true, "Hauptstraße", 11), Field(true, "12", 2),
      Field(true, "10115", 5), Field(true, "Berlin", 6), Field(true, "DE", 2)),
    Rec(Field(true, "XYZ Ltd", 7), Field(true, "High Street", 11), Field(true, "100", 3),
      Field(true, "SW1A 2AA", 8), Field(true, "London", 6), Field(true, "GB", 2)),
    Rec(Field(true, "ABC Corp", 8), Field(true, "", 0), Field(true, "1", 1),
      Field(true, "", 0), Field(true, "Paris", 5), Field(true, "FR", 2)),
    Rec(Field(true, "", 0), Field(true, "Via Roma", 8), Field(true, "5", 1),
      Field(true, "00100", 5), Field(true, "Rome", 4), Field(true, "IT", 2)),
    Rec(Field(true, "Global SA", 9), Field(true, "Rue de la Paix", 14), Field(true, "22", 2),
      Field(true, "75001", 5), Field(true, "Paris", 5), Field(true, "FR", 2))
  ]
}

function DefaultStrictness(): seq<char>
{
  "standard"
}

function DefaultThreshold(): real
{
  0.80
}

function ResolveRecords(r: MaybeRecords): seq<Rec>
{
  match r
  case RecordsAbsent => DefaultRecords()
  case RecordsPresent(recs) => recs
}

function ResolveStrictness(s: MaybeStrictness): seq<char>
{
  match s
  case StrictnessAbsent => DefaultStrictness()
  case StrictnessString(text) => text
  case StrictnessOther => DefaultStrictness()
}

function ResolveThreshold(t: MaybeThreshold): real
{
  match t
  case ThresholdAbsent => DefaultThreshold()
  case ThresholdNumber(value) => value
  case ThresholdOther => DefaultThreshold()
}

// ── whitespace and trimming ───────────────────────────────────────────────────

function IsWs(c: char): bool
{
  (c as int) == 9 || (c as int) == 10 || (c as int) == 11 || (c as int) == 12
  || (c as int) == 13 || (c as int) == 32 || (c as int) == 0x00A0 || (c as int) == 0x1680
  || ((c as int) >= 0x2000 && (c as int) <= 0x200A)
  || (c as int) == 0x2028 || (c as int) == 0x2029 || (c as int) == 0x202F
  || (c as int) == 0x205F || (c as int) == 0x3000 || (c as int) == 0xFEFF
}

function TrimLeft(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else if IsWs(s[0]) then TrimLeft(s[1..])
  else s
}

function TrimRight(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else if IsWs(s[|s|-1]) then TrimRight(s[..|s|-1])
  else s
}

function Trim(s: seq<char>): seq<char>
{
  TrimRight(TrimLeft(s))
}

// ── character classes and the country allowlist ───────────────────────────────

function IsDigit(c: char): bool
{
  c >= '0' && c <= '9'
}

function IsLetter(c: char): bool
{
  (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z')
}

function IsAlnum(c: char): bool
{
  IsDigit(c) || IsLetter(c)
}

function Up(c: char): char
{
  if c >= 'a' && c <= 'z' then (((c as int) - 32) as char) else c
}

function Upper(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then []
  else Upper(s[..|s|-1]) + [Up(s[|s|-1])]
}

function UpperTrim(s: seq<char>): seq<char>
{
  Upper(Trim(s))
}

function IsValidUpper(u: seq<char>): bool
{
  u == "DE" || u == "FR" || u == "IT" || u == "ES" || u == "NL" || u == "PL"
  || u == "SE" || u == "GB" || u == "AT" || u == "BE" || u == "CH" || u == "DK"
  || u == "NO" || u == "FI" || u == "PT" || u == "IE" || u == "CZ" || u == "HU"
  || u == "RO" || u == "SK" || u == "SI" || u == "HR" || u == "BG" || u == "EE"
  || u == "LV" || u == "LT" || u == "LU" || u == "MT" || u == "CY" || u == "GR"
  || u == "US" || u == "CA" || u == "AU" || u == "JP" || u == "SG" || u == "HK"
  || u == "AE" || u == "IN" || u == "BR" || u == "ZA"
}

function IsValidCountry(s: seq<char>): bool
{
  IsValidUpper(UpperTrim(s))
}

// ── postcode patterns ─────────────────────────────────────────────────────────

function Digits4(s: seq<char>): bool
{
  |s| == 4 && IsDigit(s[0]) && IsDigit(s[1]) && IsDigit(s[2]) && IsDigit(s[3])
}

function Digits5(s: seq<char>): bool
{
  |s| == 5 && IsDigit(s[0]) && IsDigit(s[1]) && IsDigit(s[2]) && IsDigit(s[3]) && IsDigit(s[4])
}

function IsTwoLetters(s: seq<char>): bool
{
  |s| == 2 && IsLetter(s[0]) && IsLetter(s[1])
}

function IsOneLetter(s: seq<char>): bool
{
  |s| == 1 && IsLetter(s[0])
}

// The GB area: 1-2 letters, a digit, then an optional alphanumeric.
function IsAreaPart(p: seq<char>): bool
{
  if |p| == 2 then IsOneLetter(p[..1]) && IsDigit(p[1])
  else if |p| == 3 then (IsTwoLetters(p[..2]) && IsDigit(p[2]))
    || (IsOneLetter(p[..1]) && IsDigit(p[1]) && IsAlnum(p[2]))
  else if |p| == 4 then IsTwoLetters(p[..2]) && IsDigit(p[2]) && IsAlnum(p[3])
  else false
}

// The GB suffix: a digit followed by two letters.
function IsGbSuffix(s: seq<char>): bool
{
  |s| == 3 && IsDigit(s[0]) && IsTwoLetters(s[1..])
}

// Every character in s[i..j] is whitespace; an empty range is true.
function IsWsRun(s: seq<char>, i: int, j: int): bool
  requires 0 <= i <= j <= |s|
  decreases j - i
{
  if i >= j then true
  else IsWs(s[i]) && IsWsRun(s, i + 1, j)
}

// /^[A-Z]{1,2}[0-9][0-9A-Z]?\s*[0-9][A-Z]{2}$/i, exercised on the trimmed
// postcode. The area part is 2-4 characters, the whitespace run is between it
// and the final 3-character suffix, so enumerating the area length is exact.
function IsGbPostcode(s: seq<char>): bool
{
  if |s| < 5 || |s| > 8 then false
  else ((IsAreaPart(s[..2]) && IsWsRun(s, 2, |s|-3) && IsGbSuffix(s[|s|-3..]))
    || (|s| >= 6 && IsAreaPart(s[..3]) && IsWsRun(s, 3, |s|-3) && IsGbSuffix(s[|s|-3..]))
    || (|s| >= 7 && IsAreaPart(s[..4]) && IsWsRun(s, 4, |s|-3) && IsGbSuffix(s[|s|-3..])))
}

// /^\d{5}(-\d{4})?$/
function IsUsPostcode(s: seq<char>): bool
{
  if |s| == 5 then Digits5(s)
  else if |s| == 10 && s[5] == '-' && Digits5(s[..5]) && Digits4(s[6..]) then true
  else false
}

// /^\d{5}$/ (DE and FR share the pattern)
function IsDeFrPostcode(s: seq<char>): bool
{
  Digits5(s)
}

// /^\d{4}\s*[A-Z]{2}$/i
function IsNlPostcode(s: seq<char>): bool
{
  |s| >= 6 && Digits4(s[..4]) && IsWsRun(s, 4, |s|-2) && IsTwoLetters(s[|s|-2..])
}

function PostcodeOk(key: seq<char>, pst: seq<char>): bool
{
  if key == "GB" then IsGbPostcode(pst)
  else if key == "US" then IsUsPostcode(pst)
  else if key == "DE" then IsDeFrPostcode(pst)
  else if key == "FR" then IsDeFrPostcode(pst)
  else if key == "NL" then IsNlPostcode(pst)
  else false
}

function IsRuleCountry(key: seq<char>): bool
{
  key == "GB" || key == "US" || key == "DE" || key == "FR" || key == "NL"
}

// ── per-field helpers ─────────────────────────────────────────────────────────

function IsBlankF(f: Field): bool
{
  !f.present || Trim(f.value) == ""
}

function HasF(f: Field): bool
{
  f.present && f.value != ""
}

function LenChecked(f: Field): bool
{
  f.present && f.value != ""
}

function LenOfF(f: Field): int
// f.len is the raw UTF-16 length the kernel reports (the driver passes the
// JS string length), so the limit comparisons are exact for astral characters.
{
  if f.present then f.len else 0
}

function CountryKey(f: Field): seq<char>
{
  if f.present then Upper(Trim(f.value)) else ""
}

function PstBlank(f: Field): bool
{
  !f.present || Trim(f.value) == ""
}

function OverLimit(f: Field, limit: int, thr: real): bool
  requires limit >= 0
{
  LenChecked(f) && (LenOfF(f) as real) > limit as real
}

function Approaching(f: Field, limit: int, thr: real): bool
  requires limit >= 0
{
  LenChecked(f) && (LenOfF(f) as real) >= (limit as real) * thr
}

// The integer text of a non-negative count, used in FIELD_EXCEEDS_LIMIT.
function IntToChars(n: int): seq<char>
  requires n >= 0
  decreases n
{
  if n < 10 then [(48 + n) as char]
  else IntToChars(n / 10) + [(48 + (n % 10)) as char]
}

function LenIssue(field: seq<char>, len: int, limit: int): seq<char>
  requires len >= 0
  requires limit >= 0
{
  "FIELD_EXCEEDS_LIMIT:" + field + ":" + IntToChars(len) + ">" + IntToChars(limit)
}

function LimitIssueFor(f: Field, field: seq<char>, limit: int, thr: real): seq<seq<char>>
  requires limit >= 0
{
  if OverLimit(f, limit, thr) then [LenIssue(field, LenOfF(f), limit)] else []
}

// Issues in the kernel's push order: the three required fields, the country
// code, then the six LIMITS entries in nm/strt/bldg/pst/twn/ctry order, then
// the country postcode rule and finally the strict street rule.
function BaseIssues(rec: Rec): seq<seq<char>>
{
  (if IsBlankF(rec.nm) then ["MISSING_NAME"] else []) +
  (if IsBlankF(rec.ctry) then ["MISSING_COUNTRY"] else []) +
  (if IsBlankF(rec.twn) then ["MISSING_TOWN"] else []) +
  (if HasF(rec.ctry) && !IsValidCountry(rec.ctry.value) then ["INVALID_COUNTRY_CODE"] else [])
}

function LimitIssues(rec: Rec, thr: real): seq<seq<char>>
{
  LimitIssueFor(rec.nm, "nm", 140, thr) +
  LimitIssueFor(rec.strt, "strt", 70, thr) +
  LimitIssueFor(rec.bldg, "bldg", 16, thr) +
  LimitIssueFor(rec.pst, "pst", 16, thr) +
  LimitIssueFor(rec.twn, "twn", 35, thr) +
  LimitIssueFor(rec.ctry, "ctry", 2, thr)
}

function PostcodeIssues(rec: Rec, strictness: seq<char>): seq<seq<char>>
{
  if IsRuleCountry(CountryKey(rec.ctry)) then
    ((if PstBlank(rec.pst) then ["MISSING_REQUIRED_POSTCODE"]
      else if (strictness == "strict" && !PostcodeOk(CountryKey(rec.ctry), Trim(rec.pst.value)))
        then ["INVALID_POSTCODE_FORMAT"]
      else []))
  else []
}

function StreetIssue(rec: Rec, strictness: seq<char>): seq<seq<char>>
{
  if strictness == "strict" && IsBlankF(rec.strt) then ["MISSING_STREET"] else []
}

function Issues(rec: Rec, strictness: seq<char>, thr: real): seq<seq<char>>
{
  BaseIssues(rec) + LimitIssues(rec, thr) + PostcodeIssues(rec, strictness) + StreetIssue(rec, strictness)
}

function StartsWith(s: seq<char>, p: seq<char>): bool
  decreases |s| + |p|
{
  if |p| == 0 then true
  else if |s| < |p| then false
  else s[0] == p[0] && StartsWith(s[1..], p[1..])
}

function AnyFailIssue(issues: seq<seq<char>>): bool
  decreases |issues|
{
  if |issues| == 0 then false
  else (StartsWith(issues[0], "MISSING_") || StartsWith(issues[0], "INVALID_COUNTRY")
    || AnyFailIssue(issues[1..]))
}

function StatusOf(issues: seq<seq<char>>): seq<char>
{
  if |issues| == 0 then "PASS"
  else if AnyFailIssue(issues) then "FAIL"
  else "WARN"
}

function TruncRec(rec: Rec, thr: real): bool
{
  OverLimit(rec.nm, 140, thr) || Approaching(rec.nm, 140, thr) ||
  OverLimit(rec.strt, 70, thr) || Approaching(rec.strt, 70, thr) ||
  OverLimit(rec.bldg, 16, thr) || Approaching(rec.bldg, 16, thr) ||
  OverLimit(rec.pst, 16, thr) || Approaching(rec.pst, 16, thr) ||
  OverLimit(rec.twn, 35, thr) || Approaching(rec.twn, 35, thr) ||
  OverLimit(rec.ctry, 2, thr) || Approaching(rec.ctry, 2, thr)
}

// ── counts and the capped failing list ────────────────────────────────────────

function PassCount(recs: seq<Rec>, strictness: seq<char>, thr: real): int
  decreases |recs|
{
  if |recs| == 0 then 0
  else ((if StatusOf(Issues(recs[0], strictness, thr)) == "PASS" then 1 else 0)
    + PassCount(recs[1..], strictness, thr))
}

function WarnCount(recs: seq<Rec>, strictness: seq<char>, thr: real): int
  decreases |recs|
{
  if |recs| == 0 then 0
  else ((if StatusOf(Issues(recs[0], strictness, thr)) == "WARN" then 1 else 0)
    + WarnCount(recs[1..], strictness, thr))
}

function FailCount(recs: seq<Rec>, strictness: seq<char>, thr: real): int
  decreases |recs|
{
  if |recs| == 0 then 0
  else ((if StatusOf(Issues(recs[0], strictness, thr)) == "FAIL" then 1 else 0)
    + FailCount(recs[1..], strictness, thr))
}

function TruncCount(recs: seq<Rec>, thr: real): int
  decreases |recs|
{
  if |recs| == 0 then 0
  else (if TruncRec(recs[0], thr) then 1 else 0) + TruncCount(recs[1..], thr)
}

function NameOf(rec: Rec): seq<char>
{
  if rec.nm.present then rec.nm.value else "(blank)"
}

function CountryOf(rec: Rec): seq<char>
{
  if rec.ctry.present then rec.ctry.value else "(blank)"
}

function FailRecsFrom(recs: seq<Rec>, strictness: seq<char>, thr: real, i: int): seq<FailRec>
  requires 0 <= i <= |recs|
  decreases |recs| - i
{
  if i >= |recs| then []
  else
    (if StatusOf(Issues(recs[i], strictness, thr)) == "PASS" then []
     else [FailRec(i, NameOf(recs[i]), CountryOf(recs[i]),
       StatusOf(Issues(recs[i], strictness, thr)), Issues(recs[i], strictness, thr),
       TruncRec(recs[i], thr))])
    + FailRecsFrom(recs, strictness, thr, i + 1)
}

function TakeFailRecs(s: seq<FailRec>, n: int): seq<FailRec>
  decreases n, |s|
{
  if n <= 0 || |s| == 0 then []
  else [s[0]] + TakeFailRecs(s[1..], n - 1)
}

function FailingRecords(recs: seq<Rec>, strictness: seq<char>, thr: real): seq<FailRec>
{
  TakeFailRecs(FailRecsFrom(recs, strictness, thr, 0), 20)
}

// ── the two-decimal readiness rate, the verdict and the flags ─────────────────

// Round(pass/total*100) to two decimals, half up, in exact integer hundredths.
function Round2(pass: int, total: int): int
  requires total > 0
{
  (pass * 10000) / total + (if 2 * ((pass * 10000) % total) >= total then 1 else 0)
}

function ReadinessPct(pass: int, total: int): real
  requires total > 0
{
  Round2(pass, total) as real / 100.0
}

function VerdictOf(pct: real): seq<char>
{
  if pct >= 95.0 then "READY"
  else (if pct >= 80.0 then "PARTIAL" else "NOT_READY")
}

function FlagsOf(passed: int, total: int, truncCount: int, failed: int, pct: real): seq<seq<char>>
{
  (
  (if pct >= 95.0 then ["ISO20022_NOV2026_READY"]
   else if pct >= 80.0 then ["ISO20022_NOV2026_PARTIAL"]
   else ["ISO20022_NOV2026_NOT_READY"]) +
  (if truncCount > 0 then ["TRUNCATION_RISK_DETECTED"] else []) +
  (if failed > 0 then ["RECORDS_FAILING_VALIDATION"] else []))
}

// ── the decision-value method: exactly the output record ──────────────────────

method TwinCompute(
  readinesspct: real,
  total: int,
  passed: int,
  warned: int,
  failed: int,
  truncationrisk: int,
  failingrecords: seq<FailRec>,
  complianceflags: seq<seq<char>>
) returns (o: Out)
  // SPEC S1
  ensures o.verdict == VerdictOf(readinesspct)
  // SPEC S2
  ensures o.readinesspct == readinesspct
  // SPEC S3
  ensures o.batchsummary.total == total
  // SPEC S4
  ensures o.batchsummary.passed == passed
  // SPEC S5
  ensures o.batchsummary.warned == warned
  // SPEC S6
  ensures o.batchsummary.failed == failed
  // SPEC S7
  ensures o.batchsummary.truncationrisk == truncationrisk
  // SPEC S8
  ensures o.failingrecords == failingrecords
  // SPEC S9
  ensures o.complianceflags == complianceflags
  // SPEC S10
  ensures (readinesspct >= 95.0) ==> (o.verdict == "READY")
  // SPEC S11
  ensures (readinesspct >= 80.0 && readinesspct < 95.0) ==> (o.verdict == "PARTIAL")
  // SPEC S12
  ensures readinesspct < 80.0 ==> (o.verdict == "NOT_READY")
{
  o := Out(VerdictOf(readinesspct), readinesspct,
    BatchSummary(total, passed, warned, failed, truncationrisk),
    failingrecords, complianceflags);
}

// ── the raw-input entry point: every check, lookup, sum and decision ──────────

method TwinComputeFull(
  records: seq<Rec>,
  strictness: seq<char>,
  trunc_threshold: real
) returns (o: Out)
  // SPEC S13
  ensures o.batchsummary.total == |records|
  // SPEC S14
  ensures o.batchsummary.passed == PassCount(records, strictness, trunc_threshold)
  // SPEC S15
  ensures o.batchsummary.warned == WarnCount(records, strictness, trunc_threshold)
  // SPEC S16
  ensures o.batchsummary.failed == FailCount(records, strictness, trunc_threshold)
  // SPEC S17
  ensures o.batchsummary.truncationrisk == TruncCount(records, trunc_threshold)
  // SPEC S18
  ensures o.failingrecords == FailingRecords(records, strictness, trunc_threshold)
  // SPEC S19
  ensures o.readinesspct == (if |records| == 0 then 0.0
    else ReadinessPct(PassCount(records, strictness, trunc_threshold), |records|))
  // SPEC S20
  ensures o.complianceflags == FlagsOf(
    PassCount(records, strictness, trunc_threshold), |records|,
    TruncCount(records, trunc_threshold), FailCount(records, strictness, trunc_threshold),
    (if |records| == 0 then 0.0
     else ReadinessPct(PassCount(records, strictness, trunc_threshold), |records|)))
  // SPEC S21
  ensures o.verdict == VerdictOf(o.readinesspct)
{
  var total := |records|;
  var passed := PassCount(records, strictness, trunc_threshold);
  var warned := WarnCount(records, strictness, trunc_threshold);
  var failed := FailCount(records, strictness, trunc_threshold);
  var truncCount := TruncCount(records, trunc_threshold);
  var pct := if total == 0 then 0.0 else ReadinessPct(passed, total);
  var flags := FlagsOf(passed, total, truncCount, failed, pct);
  var failing := FailingRecords(records, strictness, trunc_threshold);
  o := TwinCompute(pct, total, passed, warned, failed, truncCount, failing, flags);
}

// ── the optional-argument entry point: same decisions, defaults in Dafny ─────
// TwinComputeFull keeps its raw-input parameters and all 21 SPEC clauses
// unchanged. TwinComputeWithDefaults is the entry point the driver calls: it takes the three
// optional inputs as Maybe values, resolves them with the functions above, and
// delegates every check, comparison, lookup, sum and decision to TwinComputeFull.

method TwinComputeWithDefaults(
  records: MaybeRecords,
  strictness: MaybeStrictness,
  trunc_threshold: MaybeThreshold
) returns (o: Out)
  ensures o.batchsummary.total == |ResolveRecords(records)|
  ensures o.batchsummary.passed == PassCount(ResolveRecords(records), ResolveStrictness(strictness), ResolveThreshold(trunc_threshold))
  ensures o.batchsummary.warned == WarnCount(ResolveRecords(records), ResolveStrictness(strictness), ResolveThreshold(trunc_threshold))
  ensures o.batchsummary.failed == FailCount(ResolveRecords(records), ResolveStrictness(strictness), ResolveThreshold(trunc_threshold))
  ensures o.batchsummary.truncationrisk == TruncCount(ResolveRecords(records), ResolveThreshold(trunc_threshold))
  ensures o.failingrecords == FailingRecords(ResolveRecords(records), ResolveStrictness(strictness), ResolveThreshold(trunc_threshold))
  ensures o.readinesspct == (if |ResolveRecords(records)| == 0 then 0.0
    else ReadinessPct(PassCount(ResolveRecords(records), ResolveStrictness(strictness), ResolveThreshold(trunc_threshold)), |ResolveRecords(records)|))
  ensures o.complianceflags == FlagsOf(
    PassCount(ResolveRecords(records), ResolveStrictness(strictness), ResolveThreshold(trunc_threshold)), |ResolveRecords(records)|,
    TruncCount(ResolveRecords(records), ResolveThreshold(trunc_threshold)), FailCount(ResolveRecords(records), ResolveStrictness(strictness), ResolveThreshold(trunc_threshold)),
    (if |ResolveRecords(records)| == 0 then 0.0
     else ReadinessPct(PassCount(ResolveRecords(records), ResolveStrictness(strictness), ResolveThreshold(trunc_threshold)), |ResolveRecords(records)|)))
  ensures o.verdict == VerdictOf(o.readinesspct)
{
  o := TwinComputeFull(
    ResolveRecords(records),
    ResolveStrictness(strictness),
    ResolveThreshold(trunc_threshold));
}

// ── assertion method: asserts every SPEC clause from the decision values ──────

method AssertSpec(
  readinesspct: real,
  total: int,
  passed: int,
  warned: int,
  failed: int,
  truncationrisk: int,
  failingrecords: seq<FailRec>,
  complianceflags: seq<seq<char>>
)
{
  var o := TwinCompute(readinesspct, total, passed, warned, failed, truncationrisk,
    failingrecords, complianceflags);
  assert o.verdict == VerdictOf(readinesspct);
  assert o.readinesspct == readinesspct;
  assert o.batchsummary.total == total;
  assert o.batchsummary.passed == passed;
  assert o.batchsummary.warned == warned;
  assert o.batchsummary.failed == failed;
  assert o.batchsummary.truncationrisk == truncationrisk;
  assert o.failingrecords == failingrecords;
  assert o.complianceflags == complianceflags;
  assert (readinesspct >= 95.0) ==> (o.verdict == "READY");
  assert (readinesspct >= 80.0 && readinesspct < 95.0) ==> (o.verdict == "PARTIAL");
  assert readinesspct < 80.0 ==> (o.verdict == "NOT_READY");
}


// ── lemmas: the built-in defaults and small pure-function facts ───────────────
// Each lemma is a literal case or a direct consequence of a function body. The
// asserts unfold the function definitions; the proofs use only definitional
// reasoning, with no unchecked assumptions or verification directives.

lemma DefaultRecordsCount()
  ensures |DefaultRecords()| == 5
{
  assert |DefaultRecords()| == 5;
}

lemma DefaultRecordLookups()
  ensures DefaultRecords()[0].nm.value == "Acme GmbH"
  ensures DefaultRecords()[1].nm.value == "XYZ Ltd"
  ensures DefaultRecords()[4].ctry.value == "FR"
{
  assert DefaultRecords()[0].nm.value == "Acme GmbH";
  assert DefaultRecords()[1].nm.value == "XYZ Ltd";
  assert DefaultRecords()[4].ctry.value == "FR";
}

lemma DefaultStrictnessIsStandard()
  ensures DefaultStrictness() == "standard"
{
  assert DefaultStrictness() == "standard";
}

lemma ResolveRecordsAbsentIsDefault()
  ensures ResolveRecords(RecordsAbsent) == DefaultRecords()
{
  assert ResolveRecords(RecordsAbsent) == DefaultRecords();
}

lemma ResolveStrictnessAbsentIsDefault()
  ensures ResolveStrictness(StrictnessAbsent) == DefaultStrictness()
{
  assert ResolveStrictness(StrictnessAbsent) == DefaultStrictness();
}

lemma ResolveThresholdAbsentIsDefault()
  ensures ResolveThreshold(ThresholdAbsent) == DefaultThreshold()
{
  assert ResolveThreshold(ThresholdAbsent) == DefaultThreshold();
}

lemma Round2Literal()
  ensures Round2(1, 3) == 3333
{
  assert Round2(1, 3) == 3333;
}

lemma StatusEmptyIsPass()
  ensures StatusOf([]) == "PASS"
{
  assert StatusOf([]) == "PASS";
}

lemma IsValidUpperDe()
  ensures IsValidUpper("DE")
{
  assert IsValidUpper("DE");
}

lemma Digits5Literal()
  ensures Digits5("12345")
{
  assert Digits5("12345");
}

lemma UpLowercaseLetter()
  ensures Up('d') == 'D'
{
  assert Up('d') == 'D';
}

lemma ResolveThresholdNumberIsValue()
  ensures ResolveThreshold(ThresholdNumber(0.80)) == 0.80
{
  assert ResolveThreshold(ThresholdNumber(0.80)) == 0.80;
}


// ── witness: hand-derived rounding and flag values ───────────────────────────
// Three concrete values derived by hand: the zero and full rates and the
// three-flag composition for a 0-percent batch with one failure and one
// truncation risk. These are pure function evaluations on short literals.
// Per-record count assertions on sequence literals are left to the twin
// stage, which exercises them on the public and fuzzed vectors.

method Witness()
{
  assert ReadinessPct(0, 1) == 0.0;
  assert ReadinessPct(1, 1) == 100.0;
  assert FlagsOf(0, 1, 1, 1, 0.0) == ["ISO20022_NOV2026_NOT_READY", "TRUNCATION_RISK_DETECTED", "RECORDS_FAILING_VALIDATION"];
}

