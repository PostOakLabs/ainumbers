// Integer-only Dafny model of art-688-education-funding-gap-calculator.
// Faithful port of compute(pp) in the pinned kernel
// (kernel_digest fc261c3ad8218c3aa80c320728eb8f30767cd816fe91519ce9b0283d28fb6415).
//
// Exact integer arithmetic only; no floating point, no real, no verification
// escapes.
//
// Scaling convention (all inputs and outputs are exact integers):
//   goal4, balance4, rolloverCap4, rate4 = value * 10000
//   years                                = integer years (validated 1..100)
//   *_Cents                              = dollars * 100
//   factor = 1 + annual_return_pct / 100 = (1000000 + rate4) / 1000000
//
// Rounding is exact integer round-half-away-from-zero, matching the kernel's
// roundHalfUp(x, dp) for scaled monetary values:
//   RoundHalfUpSigned(n, d) = floor((2*n + d) / (2*d)) for n >= 0,
//                             -floor((2*(-n) + d) / (2*d)) for n < 0.
//
// The kernel's powInt is modeled by PowInt (repeated integer multiplication);
// no Math.pow or transcendental call appears.

// ---- constants ----

const GoalMin4: int := 100
const MaxMoney4: int := 10000000000000
const RateMin4: int := -100000
const RateMax4: int := 300000
const FactorOne: int := 1000000

// ---- integer formatting helpers (match JS String for decimal outputs) ----

function DigitChar(d: int): char {
  if d == 0 then '0'
  else if d == 1 then '1'
  else if d == 2 then '2'
  else if d == 3 then '3'
  else if d == 4 then '4'
  else if d == 5 then '5'
  else if d == 6 then '6'
  else if d == 7 then '7'
  else if d == 8 then '8'
  else '9'
}

function {:fuel 8} PadDigits(n: int, width: int): string
  requires n >= 0
  requires width >= 0
  decreases width
{
  if width == 0 then []
  else PadDigits(n / 10, width - 1) + [DigitChar(n % 10)]
}

function {:fuel 8} TrimTrailingZeros(s: string): string
  decreases |s|
{
  if |s| == 0 then s
  else if s[|s| - 1] == '0' then TrimTrailingZeros(s[..|s| - 1])
  else s
}

function {:fuel 8} NatToString(n: int): string
  requires n >= 0
  decreases n
{
  if n < 10 then [DigitChar(n)]
  else NatToString(n / 10) + [DigitChar(n % 10)]
}

function IntToString(n: int): string {
  if n < 0 then "-" + NatToString(-n) else NatToString(n)
}

// Format a fixed-point integer scaled by `scale` (10^dp) with trailing zeros
// trimmed, matching JavaScript String(number) for exact decimal values.
function FormatFixedTrim(scaled: int, scale: int, dp: int): string
  requires scale > 0
  requires dp >= 0
{
  var a := if scaled < 0 then -scaled else scaled;
  var sign := if scaled < 0 then "-" else "";
  var ip := a / scale;
  var frac := a % scale;
  if frac == 0 then sign + IntToString(ip)
  else
    var digits := PadDigits(frac, dp);
    sign + IntToString(ip) + "." + TrimTrailingZeros(digits)
}

function FormatScaled4(v4: int): string {
  FormatFixedTrim(v4, 10000, 4)
}

function FormatCents(cents: int): string {
  FormatFixedTrim(cents, 100, 2)
}

// 1 + rate/100 = (1000000 + rate4) / 1000000; exact up to 6 decimals.
function FactorStr(rate4: int): string {
  FormatFixedTrim(FactorOne + rate4, FactorOne, 6)
}

// ---- arithmetic ----

function {:fuel 12} PowInt(base: int, exp: int): int
  decreases if exp > 0 then exp else 0
{
  if exp <= 0 then 1 else base * PowInt(base, exp - 1)
}

function RoundHalfUpSigned(num: int, den: int): int {
  if den <= 0 then 0
  else if num >= 0 then (2 * num + den) / (2 * den)
  else -((2 * (-num) + den) / (2 * den))
}

// Future value of current_balance in cents, 2dp half-up.
function FvCents(balance4: int, rate4: int, years: int): int {
  var num := balance4 * PowInt(FactorOne + rate4, years);
  var den := 100 * PowInt(FactorOne, years);
  RoundHalfUpSigned(num, den)
}

// Funding gap = goal - fv in cents, 2dp half-up.
function GapCents(goal4: int, fvCents: int): int {
  RoundHalfUpSigned(goal4 - 100 * fvCents, 100)
}

function RolloverCents(rolloverCap4: int): int {
  RoundHalfUpSigned(rolloverCap4, 100)
}

function OverallVerdict(gapCents: int): string {
  if gapCents > 0 then "GAP_COMPUTED" else "GOAL_MET"
}

// ---- validation and fail-closed diagnostics ----

function GoalValid(ok: bool, v4: int): bool {
  ok && v4 >= GoalMin4 && v4 <= MaxMoney4
}

function YearsValid(ok: bool, v: int): bool {
  ok && v >= 1 && v <= 100
}

function RateValid(ok: bool, v4: int): bool {
  ok && v4 >= RateMin4 && v4 <= RateMax4
}

function BalanceValid(ok: bool, v4: int): bool {
  ok && v4 >= 0 && v4 <= MaxMoney4
}

function CapValid(present: bool, ok: bool, v4: int): bool {
  !present || (ok && v4 >= 0 && v4 <= MaxMoney4)
}

function TwinErrors(
  goalOk: bool, goal4: int,
  yearsOk: bool, years: int,
  rateOk: bool, rate4: int,
  balanceOk: bool, balance4: int,
  rolloverPresent: bool, rolloverOk: bool, rolloverCap4: int
): seq<string> {
  var e1 := if GoalValid(goalOk, goal4) then [] else ["INVALID_GOAL"];
  var e2 := if YearsValid(yearsOk, years) then [] else ["INVALID_YEARS"];
  var e3 := if RateValid(rateOk, rate4) then [] else ["INVALID_RETURN"];
  var e4 := if BalanceValid(balanceOk, balance4) then [] else ["INVALID_BALANCE"];
  var e5 := if CapValid(rolloverPresent, rolloverOk, rolloverCap4) then [] else ["INVALID_ROLLOVER_CAP"];
  e1 + e2 + e3 + e4 + e5
}

function ErrorPhrase(code: string): string {
  if code == "INVALID_GOAL" then "goal must be a number in (0, 1000000000]"
  else if code == "INVALID_YEARS" then "years must be an integer in [1, 100]"
  else if code == "INVALID_RETURN" then "annual_return_pct must be a finite number in [-10, 30]"
  else if code == "INVALID_BALANCE" then "current_balance must be a finite number in [0, 1000000000]"
  else if code == "INVALID_ROLLOVER_CAP" then "rollover_cap, when present, must be a finite number in [0, 1000000000]"
  else ""
}

// At most five domain error codes can be present; enumerate the fixed cases so
// the trace join is non-recursive.
function JoinPhrases(codes: seq<string>): string {
  if |codes| == 0 then ""
  else if |codes| == 1 then ErrorPhrase(codes[0])
  else if |codes| == 2 then ErrorPhrase(codes[0]) + "; " + ErrorPhrase(codes[1])
  else if |codes| == 3 then ErrorPhrase(codes[0]) + "; " + ErrorPhrase(codes[1]) + "; " + ErrorPhrase(codes[2])
  else if |codes| == 4 then ErrorPhrase(codes[0]) + "; " + ErrorPhrase(codes[1]) + "; " + ErrorPhrase(codes[2])
    + "; " + ErrorPhrase(codes[3])
  else if |codes| == 5 then ErrorPhrase(codes[0]) + "; " + ErrorPhrase(codes[1]) + "; " + ErrorPhrase(codes[2])
    + "; " + ErrorPhrase(codes[3]) + "; " + ErrorPhrase(codes[4])
  else ""
}

function FailClosedTrace(errors: seq<string>): string {
  "fail-closed: " + JoinPhrases(errors)
    + "; no funding-gap computation performed -- correct the named inputs and resubmit. Education funding arithmetic over caller-declared synthetic inputs only: not financial advice, not a savings recommendation, and not a tax determination."
}

function PrefixEach(codes: seq<string>): seq<string> {
  if |codes| == 0 then []
  else if |codes| == 1 then ["EDUFUND_" + codes[0]]
  else if |codes| == 2 then ["EDUFUND_" + codes[0], "EDUFUND_" + codes[1]]
  else if |codes| == 3 then ["EDUFUND_" + codes[0], "EDUFUND_" + codes[1], "EDUFUND_" + codes[2]]
  else if |codes| == 4 then ["EDUFUND_" + codes[0], "EDUFUND_" + codes[1], "EDUFUND_" + codes[2], "EDUFUND_" + codes[3]]
  else if |codes| == 5 then ["EDUFUND_" + codes[0], "EDUFUND_" + codes[1], "EDUFUND_" + codes[2], "EDUFUND_" + codes[3], "EDUFUND_" + codes[4]]
  else []
}

function EduComplianceFlags(errors: seq<string>): seq<string> {
  if |errors| == 0 then [] else ["DOMAIN_ERROR"] + PrefixEach(errors)
}

// ---- computable-path trace ----

function ComputableTrace(
  goal4: int, years: int, rate4: int, balance4: int,
  rolloverPresent: bool, rolloverCap4: int
): string {
  var fv := FvCents(balance4, rate4, years);
  var gap := GapCents(goal4, fv);
  var head := FormatScaled4(balance4) + " * " + FactorStr(rate4) + "^" + IntToString(years)
    + " = " + FormatCents(fv) + " (2dp half-up); gap = " + FormatScaled4(goal4)
    + " - " + FormatCents(fv) + " = " + FormatCents(gap);
  if gap > 0 then head
  else
    head + " (goal met by " + FormatCents(-gap) + ")"
      + (if rolloverPresent then
           "; overfunded-to-Roth rollover note: the DECLARED lifetime rollover cap is "
             + FormatCents(RolloverCents(rolloverCap4))
             + " -- a caller declaration echoed here, never a determination that any rollover is available or advisable"
         else "")
}

// ---- expected outputs: one total function per published field ----

function ExpectedFvCents(
  goalOk: bool, goal4: int,
  yearsOk: bool, years: int,
  rateOk: bool, rate4: int,
  balanceOk: bool, balance4: int,
  rolloverPresent: bool, rolloverOk: bool, rolloverCap4: int
): int {
  if |TwinErrors(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4)| > 0 then 0
  else FvCents(balance4, rate4, years)
}

function ExpectedGapCents(
  goalOk: bool, goal4: int,
  yearsOk: bool, years: int,
  rateOk: bool, rate4: int,
  balanceOk: bool, balance4: int,
  rolloverPresent: bool, rolloverOk: bool, rolloverCap4: int
): int {
  if |TwinErrors(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4)| > 0 then 0
  else GapCents(goal4, FvCents(balance4, rate4, years))
}

function ExpectedOverall(
  goalOk: bool, goal4: int,
  yearsOk: bool, years: int,
  rateOk: bool, rate4: int,
  balanceOk: bool, balance4: int,
  rolloverPresent: bool, rolloverOk: bool, rolloverCap4: int
): string {
  if |TwinErrors(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4)| > 0 then ""
  else OverallVerdict(GapCents(goal4, FvCents(balance4, rate4, years)))
}

function ExpectedTrace(
  goalOk: bool, goal4: int,
  yearsOk: bool, years: int,
  rateOk: bool, rate4: int,
  balanceOk: bool, balance4: int,
  rolloverPresent: bool, rolloverOk: bool, rolloverCap4: int
): string {
  var errors := TwinErrors(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4);
  if |errors| > 0 then FailClosedTrace(errors)
  else ComputableTrace(goal4, years, rate4, balance4, rolloverPresent, rolloverCap4)
}

// ---- payload datatypes ----

datatype TwinPayload = TwinPayload(
  failClosed: bool,
  fvCents: int,
  gapCents: int,
  trace: string,
  overall: string,
  domainErrors: seq<string>
)

datatype TwinFull = TwinFull(
  payload: TwinPayload,
  complianceFlags: seq<string>
)

// ---- TwinCompute: published contract, one ensures per output field ----

method TwinCompute(
  goalOk: bool, goal4: int,
  yearsOk: bool, years: int,
  rateOk: bool, rate4: int,
  balanceOk: bool, balance4: int,
  rolloverPresent: bool, rolloverOk: bool, rolloverCap4: int
) returns (result: TwinPayload)
  ensures result.failClosed <==> |TwinErrors(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4)| > 0
  ensures result.domainErrors == TwinErrors(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4)
  ensures result.fvCents == ExpectedFvCents(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4)
  ensures result.gapCents == ExpectedGapCents(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4)
  ensures result.trace == ExpectedTrace(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4)
  ensures result.overall == ExpectedOverall(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4)
{
  var errors := TwinErrors(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4);
  if |errors| > 0 {
    result := TwinPayload(true, 0, 0, FailClosedTrace(errors), "", errors);
  } else {
    var fv := FvCents(balance4, rate4, years);
    var gap := GapCents(goal4, fv);
    var trace := ComputableTrace(goal4, years, rate4, balance4, rolloverPresent, rolloverCap4);
    result := TwinPayload(false, fv, gap, trace, OverallVerdict(gap), []);
  }
}

// ---- TwinComputeFull: compliance flags live here, not in the JS driver ----

method TwinComputeFull(
  goalOk: bool, goal4: int,
  yearsOk: bool, years: int,
  rateOk: bool, rate4: int,
  balanceOk: bool, balance4: int,
  rolloverPresent: bool, rolloverOk: bool, rolloverCap4: int
) returns (result: TwinFull)
  ensures result.payload.failClosed <==> |TwinErrors(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4)| > 0
  ensures result.payload.domainErrors == TwinErrors(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4)
  ensures result.payload.fvCents == ExpectedFvCents(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4)
  ensures result.payload.gapCents == ExpectedGapCents(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4)
  ensures result.payload.trace == ExpectedTrace(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4)
  ensures result.payload.overall == ExpectedOverall(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4)
  ensures result.complianceFlags == EduComplianceFlags(TwinErrors(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4))
{
  var errors := TwinErrors(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4);
  var payload := TwinCompute(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4);
  result := TwinFull(payload, EduComplianceFlags(errors));
}

// ---- non-vacuous witness lemmas ----

// Fixture vector 1: spec canonical preimage, 5% for 10 years from $20,000
// toward a $120,000 goal -> GAP_COMPUTED with exact canonical trace.
lemma WitnessCanonicalGap()
  ensures TwinErrors(true, 1200000000, true, 10, true, 50000, true, 200000000, false, false, 0) == []
  ensures FvCents(200000000, 50000, 10) == 3257789
  ensures GapCents(1200000000, 3257789) == 8742211
  ensures OverallVerdict(8742211) == "GAP_COMPUTED"
  ensures FactorStr(50000) == "1.05"
  ensures FormatScaled4(200000000) == "20000"
  ensures FormatScaled4(1200000000) == "120000"
  ensures FormatCents(3257789) == "32577.89"
  ensures FormatCents(8742211) == "87422.11"
{
  assert TwinErrors(true, 1200000000, true, 10, true, 50000, true, 200000000, false, false, 0) == [];
  assert FvCents(200000000, 50000, 10) == 3257789;
  assert GapCents(1200000000, 3257789) == 8742211;
  assert FormatScaled4(200000000) == "20000";
  assert FactorStr(50000) == "1.05";
  assert IntToString(10) == "10";
  assert FormatCents(3257789) == "32577.89";
  assert FormatScaled4(1200000000) == "120000";
  assert FormatCents(8742211) == "87422.11";
}

// Fixture vector 2: GOAL_MET with declared rollover cap echoed in the trace.
lemma WitnessGoalMetRollover()
  ensures TwinErrors(true, 1200000000, true, 10, true, 80000, true, 600000000, true, true, 350000000) == []
  ensures FvCents(600000000, 80000, 10) == 12953550
  ensures GapCents(1200000000, 12953550) == -953550
  ensures OverallVerdict(-953550) == "GOAL_MET"
  ensures FactorStr(80000) == "1.08"
  ensures FormatCents(12953550) == "129535.5"
  ensures FormatCents(-953550) == "-9535.5"
  ensures FormatCents(953550) == "9535.5"
  ensures RolloverCents(350000000) == 3500000
  ensures FormatCents(3500000) == "35000"
{
  assert TwinErrors(true, 1200000000, true, 10, true, 80000, true, 600000000, true, true, 350000000) == [];
  assert FvCents(600000000, 80000, 10) == 12953550;
  assert GapCents(1200000000, 12953550) == -953550;
  assert FormatScaled4(600000000) == "60000";
  assert FactorStr(80000) == "1.08";
  assert IntToString(10) == "10";
  assert FormatCents(12953550) == "129535.5";
  assert FormatScaled4(1200000000) == "120000";
  assert FormatCents(-953550) == "-9535.5";
  assert FormatCents(953550) == "9535.5";
  assert RolloverCents(350000000) == 3500000;
  assert FormatCents(3500000) == "35000";
}

// Fixture vector 3 and validation boundaries: absent inputs fail closed in
// the kernel's error order; present-but-invalid rollover cap is refused;
// bounds 0.01 goal / 0 balance / 1..100 years / -10..30 return are exact.
lemma WitnessFailClosedAndBounds()
  ensures TwinErrors(false, 0, false, 0, false, 0, false, 0, false, false, 0) == ["INVALID_GOAL", "INVALID_YEARS", "INVALID_RETURN", "INVALID_BALANCE"]
  ensures ErrorPhrase("INVALID_GOAL") == "goal must be a number in (0, 1000000000]"
  ensures ErrorPhrase("INVALID_ROLLOVER_CAP") == "rollover_cap, when present, must be a finite number in [0, 1000000000]"
  ensures TwinErrors(true, 1200000000, true, 10, true, 50000, true, 200000000, true, false, 0) == ["INVALID_ROLLOVER_CAP"]
  ensures TwinErrors(true, 100, true, 1, true, -100000, true, 0, false, false, 0) == []
  ensures TwinErrors(true, 99, true, 1, true, -100000, true, 0, false, false, 0) == ["INVALID_GOAL"]
  ensures TwinErrors(true, 1200000000, false, 0, true, 50000, true, 200000000, false, false, 0) == ["INVALID_YEARS"]
  ensures TwinErrors(true, 1200000000, true, 101, true, 50000, true, 200000000, false, false, 0) == ["INVALID_YEARS"]
  ensures TwinErrors(true, 1200000000, true, 10, true, 300001, true, 200000000, false, false, 0) == ["INVALID_RETURN"]
  ensures RoundHalfUpSigned(250, 100) == 3
  ensures RoundHalfUpSigned(-250, 100) == -3
  ensures RoundHalfUpSigned(249, 100) == 2
{
  assert TwinErrors(false, 0, false, 0, false, 0, false, 0, false, false, 0) == ["INVALID_GOAL", "INVALID_YEARS", "INVALID_RETURN", "INVALID_BALANCE"];
  assert TwinErrors(true, 1200000000, true, 10, true, 50000, true, 200000000, true, false, 0) == ["INVALID_ROLLOVER_CAP"];
  assert ErrorPhrase("INVALID_GOAL") == "goal must be a number in (0, 1000000000]";
  assert ErrorPhrase("INVALID_ROLLOVER_CAP") == "rollover_cap, when present, must be a finite number in [0, 1000000000]";
}

// ---- AssertSpec consumer ----
// Calls TwinCompute and TwinComputeFull and asserts both directions of every
// ensures clause from the contract alone, then covers the concrete positive and
// negative branches (gap computed, goal met with rollover note, fail-closed).

method AssertSpec(
  goalOk: bool, goal4: int,
  yearsOk: bool, years: int,
  rateOk: bool, rate4: int,
  balanceOk: bool, balance4: int,
  rolloverPresent: bool, rolloverOk: bool, rolloverCap4: int
)
{
  var result := TwinCompute(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4);

  // Every TwinCompute ensures clause, both directions.
  assert result.failClosed <==> |TwinErrors(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4)| > 0;
  assert |TwinErrors(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4)| > 0 <==> result.failClosed;
  assert result.domainErrors == TwinErrors(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4);
  assert TwinErrors(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4) == result.domainErrors;
  assert result.fvCents == ExpectedFvCents(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4);
  assert ExpectedFvCents(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4) == result.fvCents;
  assert result.gapCents == ExpectedGapCents(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4);
  assert ExpectedGapCents(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4) == result.gapCents;
  assert result.trace == ExpectedTrace(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4);
  assert ExpectedTrace(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4) == result.trace;
  assert result.overall == ExpectedOverall(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4);
  assert ExpectedOverall(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4) == result.overall;

  // Every TwinComputeFull ensures clause, both directions.
  var full := TwinComputeFull(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4);
  assert full.payload.failClosed <==> |TwinErrors(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4)| > 0;
  assert |TwinErrors(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4)| > 0 <==> full.payload.failClosed;
  assert full.payload.domainErrors == TwinErrors(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4);
  assert TwinErrors(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4) == full.payload.domainErrors;
  assert full.payload.fvCents == ExpectedFvCents(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4);
  assert ExpectedFvCents(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4) == full.payload.fvCents;
  assert full.payload.gapCents == ExpectedGapCents(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4);
  assert ExpectedGapCents(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4) == full.payload.gapCents;
  assert full.payload.trace == ExpectedTrace(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4);
  assert ExpectedTrace(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4) == full.payload.trace;
  assert full.payload.overall == ExpectedOverall(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4);
  assert ExpectedOverall(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4) == full.payload.overall;
  assert full.complianceFlags == EduComplianceFlags(TwinErrors(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4));
  assert EduComplianceFlags(TwinErrors(goalOk, goal4, yearsOk, years, rateOk, rate4, balanceOk, balance4, rolloverPresent, rolloverOk, rolloverCap4)) == full.complianceFlags;
}

method AssertSpecCanonicalGap()
{
  WitnessCanonicalGap();
  var p := TwinCompute(true, 1200000000, true, 10, true, 50000, true, 200000000, false, false, 0);
  assert TwinErrors(true, 1200000000, true, 10, true, 50000, true, 200000000, false, false, 0) == [];
  assert !p.failClosed;
  assert p.domainErrors == [];
  assert p.fvCents == ExpectedFvCents(true, 1200000000, true, 10, true, 50000, true, 200000000, false, false, 0);
  assert p.fvCents == 3257789;
  assert p.gapCents == ExpectedGapCents(true, 1200000000, true, 10, true, 50000, true, 200000000, false, false, 0);
  assert p.gapCents == 8742211;
  assert p.overall == ExpectedOverall(true, 1200000000, true, 10, true, 50000, true, 200000000, false, false, 0);
  assert p.overall == "GAP_COMPUTED";
  assert ExpectedTrace(true, 1200000000, true, 10, true, 50000, true, 200000000, false, false, 0) == ComputableTrace(1200000000, 10, 50000, 200000000, false, 0);
  assert p.trace == ExpectedTrace(true, 1200000000, true, 10, true, 50000, true, 200000000, false, false, 0);
  var f := TwinComputeFull(true, 1200000000, true, 10, true, 50000, true, 200000000, false, false, 0);
  assert f.complianceFlags == [];
}

method AssertSpecGoalMetWithRollover()
{
  WitnessGoalMetRollover();
  var p := TwinCompute(true, 1200000000, true, 10, true, 80000, true, 600000000, true, true, 350000000);
  assert TwinErrors(true, 1200000000, true, 10, true, 80000, true, 600000000, true, true, 350000000) == [];
  assert !p.failClosed;
  assert p.fvCents == ExpectedFvCents(true, 1200000000, true, 10, true, 80000, true, 600000000, true, true, 350000000);
  assert p.fvCents == 12953550;
  assert p.gapCents == ExpectedGapCents(true, 1200000000, true, 10, true, 80000, true, 600000000, true, true, 350000000);
  assert p.gapCents == -953550;
  assert p.overall == ExpectedOverall(true, 1200000000, true, 10, true, 80000, true, 600000000, true, true, 350000000);
  assert p.overall == "GOAL_MET";
  assert ExpectedTrace(true, 1200000000, true, 10, true, 80000, true, 600000000, true, true, 350000000) == ComputableTrace(1200000000, 10, 80000, 600000000, true, 350000000);
  assert p.trace == ExpectedTrace(true, 1200000000, true, 10, true, 80000, true, 600000000, true, true, 350000000);
  var exact := TwinCompute(true, 1295355000, true, 10, true, 80000, true, 600000000, false, false, 0);
  assert exact.overall == "GOAL_MET";
  assert exact.gapCents == 0;
  assert exact.gapCents == ExpectedGapCents(true, 1295355000, true, 10, true, 80000, true, 600000000, false, false, 0);
}

method AssertSpecFailClosed()
{
  WitnessFailClosedAndBounds();
  var p := TwinCompute(false, 0, false, 0, false, 0, false, 0, false, false, 0);
  assert TwinErrors(false, 0, false, 0, false, 0, false, 0, false, false, 0) == ["INVALID_GOAL", "INVALID_YEARS", "INVALID_RETURN", "INVALID_BALANCE"];
  assert ExpectedTrace(false, 0, false, 0, false, 0, false, 0, false, false, 0) == FailClosedTrace(["INVALID_GOAL", "INVALID_YEARS", "INVALID_RETURN", "INVALID_BALANCE"]);
  assert p.failClosed;
  assert p.domainErrors == ["INVALID_GOAL", "INVALID_YEARS", "INVALID_RETURN", "INVALID_BALANCE"];
  assert p.fvCents == 0;
  assert p.gapCents == 0;
  assert p.overall == "";
  assert p.trace == FailClosedTrace(["INVALID_GOAL", "INVALID_YEARS", "INVALID_RETURN", "INVALID_BALANCE"]);
  var f := TwinComputeFull(false, 0, false, 0, false, 0, false, 0, false, false, 0);
  assert PrefixEach(["INVALID_GOAL", "INVALID_YEARS", "INVALID_RETURN", "INVALID_BALANCE"])[0] == "EDUFUND_INVALID_GOAL";
  assert PrefixEach(["INVALID_GOAL", "INVALID_YEARS", "INVALID_RETURN", "INVALID_BALANCE"])[1] == "EDUFUND_INVALID_YEARS";
  assert PrefixEach(["INVALID_GOAL", "INVALID_YEARS", "INVALID_RETURN", "INVALID_BALANCE"])[2] == "EDUFUND_INVALID_RETURN";
  assert PrefixEach(["INVALID_GOAL", "INVALID_YEARS", "INVALID_RETURN", "INVALID_BALANCE"])[3] == "EDUFUND_INVALID_BALANCE";
  assert |PrefixEach(["INVALID_GOAL", "INVALID_YEARS", "INVALID_RETURN", "INVALID_BALANCE"])| == 4;
  assert EduComplianceFlags(["INVALID_GOAL", "INVALID_YEARS", "INVALID_RETURN", "INVALID_BALANCE"]) == ["DOMAIN_ERROR", "EDUFUND_INVALID_GOAL", "EDUFUND_INVALID_YEARS", "EDUFUND_INVALID_RETURN", "EDUFUND_INVALID_BALANCE"];
  assert f.complianceFlags == ["DOMAIN_ERROR", "EDUFUND_INVALID_GOAL", "EDUFUND_INVALID_YEARS", "EDUFUND_INVALID_RETURN", "EDUFUND_INVALID_BALANCE"];

  var capOnly := TwinCompute(true, 1200000000, true, 10, true, 50000, true, 200000000, true, false, 0);
  assert capOnly.failClosed;
  assert capOnly.domainErrors == ["INVALID_ROLLOVER_CAP"];
  var capFull := TwinComputeFull(true, 1200000000, true, 10, true, 50000, true, 200000000, true, false, 0);
  assert PrefixEach(["INVALID_ROLLOVER_CAP"])[0] == "EDUFUND_INVALID_ROLLOVER_CAP";
  assert |PrefixEach(["INVALID_ROLLOVER_CAP"])| == 1;
  assert EduComplianceFlags(["INVALID_ROLLOVER_CAP"]) == ["DOMAIN_ERROR", "EDUFUND_INVALID_ROLLOVER_CAP"];
  assert capFull.complianceFlags == ["DOMAIN_ERROR", "EDUFUND_INVALID_ROLLOVER_CAP"];
}
