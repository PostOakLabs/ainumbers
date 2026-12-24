// Input values arrive tagged by JavaScript type; strings are UTF-16 code units.
datatype J = JUndef | JNull | JBool(b: bool) | JNum(txt: seq<int>, h: int) | JStr(s: seq<int>) | JArr(h: int) | JObj(h: int)

function U(t: string): seq<int>
{
  seq(|t|, i requires 0 <= i < |t| => t[i] as int)
}

predicate Truthy(v: J)
{
  match v
  case JUndef => false
  case JNull => false
  case JBool(b) => b
  case JNum(t, _) => t != U("0") && t != U("NaN")
  case JStr(s) => |s| > 0
  case JArr(_) => true
  case JObj(_) => true
}

// The === operator: values by content, objects by reference, NaN never equal.
predicate StrictEq(a: J, b: J)
{
  match a
  case JNum(t, _) => b.JNum? && b.txt == t && t != U("NaN")
  case JArr(h) => b.JArr? && b.h == h
  case JObj(h) => b.JObj? && b.h == h
  case _ => a == b
}


// Model validation status from tier, last validation date, as-of date and outcome.

predicate IsWs(c: int)
{
  9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}

function TrimLeft(s: seq<int>): seq<int>
  decreases |s|
{
  if |s| == 0 || !IsWs(s[0]) then s else TrimLeft(s[1..])
}

function TrimRight(s: seq<int>): seq<int>
  decreases |s|
{
  if |s| == 0 || !IsWs(s[|s| - 1]) then s else TrimRight(s[..|s| - 1])
}

function Str(v: J): seq<int>
{
  match v
  case JBool(b) => if b then U("true") else U("false")
  case JNum(t, _) => t
  case JStr(s) => TrimRight(TrimLeft(s))
  case _ => []
}

predicate Unmodelled(v: J) { v.JArr? || v.JObj? }

predicate IsDigit(c: int) { 48 <= c <= 57 }

function D(c: int): int { c - 48 }

predicate DateShape(s: seq<int>)
{
  |s| == 10 && IsDigit(s[0]) && IsDigit(s[1]) && IsDigit(s[2]) && IsDigit(s[3]) && s[4] == 45
  && IsDigit(s[5]) && IsDigit(s[6]) && s[7] == 45 && IsDigit(s[8]) && IsDigit(s[9])
}

function Month(s: seq<int>): int
  requires DateShape(s)
{
  10 * D(s[5]) + D(s[6])
}

function Day(s: seq<int>): int
  requires DateShape(s)
{
  10 * D(s[8]) + D(s[9])
}

predicate Parses(s: seq<int>)
{
  DateShape(s) && 1 <= Month(s) <= 12 && 1 <= Day(s) <= 31
}

function FloorDiv(a: int, b: int): int
  requires b > 0
{
  if a >= 0 then a / b else -((b - 1 - a) / b)
}

function DaysFromCivil(y0: int, m: int, d: int): int
{
  var y := if m <= 2 then y0 - 1 else y0;
  var era := FloorDiv(if y >= 0 then y else y - 399, 400);
  var yoe := y - era * 400;
  var doy := FloorDiv(153 * (m + (if m > 2 then -3 else 9)) + 2, 5) + d - 1;
  var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy;
  era * 146097 + doe - 719468
}

function DayNumber(s: seq<int>): int
  requires Parses(s)
{
  DaysFromCivil(1000 * D(s[0]) + 100 * D(s[1]) + 10 * D(s[2]) + D(s[3]), Month(s), Day(s))
}

// max_override is the already converted number of the override field.
predicate AllDigits(t: seq<int>)
{
  |t| > 0 && forall i :: 0 <= i < |t| ==> IsDigit(t[i])
}

function Num(t: seq<int>): int
  decreases |t|
{
  if |t| == 0 then 0 else 10 * Num(t[..|t| - 1]) + D(t[|t| - 1])
}

predicate NotFinite(t: seq<int>)
{
  t == U("NaN") || t == U("Infinity") || t == U("-Infinity")
}

function IntegerPart(t: seq<int>): seq<int>
  decreases |t|
{
  if |t| == 0 || !IsDigit(t[0]) then [] else [t[0]] + IntegerPart(t[1..])
}

predicate HasExp(t: seq<int>, sign: int)
{
  exists i :: 0 <= i < |t| - 1 && t[i] == 101 && t[i + 1] == sign
}

// A finite override of 2^53 days or more is not covered.
predicate Huge(t: seq<int>)
{
  !NotFinite(t) && |t| > 0 && t[0] != 45 && !HasExp(t, 45) && (HasExp(t, 43) || Num(IntegerPart(t)) >= 9007199254740992)
}

// max(1, trunc(x)) of a finite number given in its JavaScript decimal form.
function Whole(t: seq<int>): int
{
  if |t| == 0 || t[0] == 45 || HasExp(t, 45) then 1
  else if Num(IntegerPart(t)) < 1 then 1 else Num(IntegerPart(t))
}

function Tier(v: J): seq<int>
{
  if Str(v) == U("high") || Str(v) == U("moderate") then Str(v) else U("limited")
}

function Outcome(v: J): seq<int>
{
  if Str(v) == U("pass") || Str(v) == U("fail") then Str(v) else U("not_performed")
}

function DefaultCadence(tier: seq<int>): int
{
  if tier == U("high") then 365 else if tier == U("moderate") then 730 else 1095
}

datatype Out = Out(
  outOfDomain: bool,
  tier: seq<int>,
  cadence_days: int,
  outcome_status: seq<int>,
  last_validation_date: seq<int>,
  as_of_date: seq<int>,
  never_validated: bool,
  has_days: bool,
  days_since_validation: int,
  overdue: bool,
  next_due: int,
  validation_status: seq<int>,
  compliance_flags: seq<seq<int>>
)

lemma PinUnparsed()
  ensures !Parses(U("garbage")) && !Parses(U("2025-00-10")) && !Parses(U("2025-13-01")) && !Parses(U("2025-01-00")) && !Parses(U("2025-01-32"))
{
}

lemma PinDiff(a: seq<int>, b: seq<int>)
  requires a == U("2025-08-01") && b == U("2026-01-15")
  ensures Parses(a) && Parses(b) && DayNumber(b) - DayNumber(a) == 167
{
}

method TwinCompute(tierV: J, outcomeV: J, lastV: J, asOfV: J, overrideNum: J) returns (o: Out)
  requires overrideNum.JNum?
  ensures o.outOfDomain == (Unmodelled(tierV) || Unmodelled(outcomeV) || Unmodelled(lastV) || Unmodelled(asOfV) || Huge(overrideNum.txt))
  ensures o.tier == Tier(tierV)
  ensures o.outcome_status == Outcome(outcomeV)
  ensures o.last_validation_date == Str(lastV)
  ensures o.as_of_date == Str(asOfV)
  ensures o.cadence_days == (if NotFinite(overrideNum.txt) then DefaultCadence(o.tier) else Whole(overrideNum.txt))
  ensures o.never_validated == !Parses(Str(lastV))
  ensures o.has_days == (!o.never_validated && Parses(Str(asOfV)))
  ensures o.days_since_validation == (if Parses(Str(lastV)) && Parses(Str(asOfV)) then DayNumber(Str(asOfV)) - DayNumber(Str(lastV)) else 0)
  ensures o.overdue == (o.has_days && o.days_since_validation > o.cadence_days)
  ensures o.next_due == (if o.has_days then o.cadence_days - o.days_since_validation else 0)
  ensures o.validation_status == (if o.never_validated then U("validation_required") else if o.overdue && o.outcome_status == U("fail") then U("restricted_use") else if o.overdue then U("validation_overdue") else if o.outcome_status == U("fail") then U("conditionally_approved") else U("validated"))
  ensures o.compliance_flags == [U("VAL_STATUS_CALCULATED")] + (if o.never_validated then [U("VAL_NEVER_VALIDATED")] else []) + (if o.overdue then [U("VAL_OVERDUE")] else []) + (if o.outcome_status == U("fail") then [U("VAL_OUTCOME_FAIL")] else []) + (if o.validation_status == U("restricted_use") then [U("VAL_RESTRICTED_USE")] else []) + (if o.validation_status == U("validated") then [U("VAL_APPROVED")] else [])
{
  var tier := Tier(tierV);
  var outcome := Outcome(outcomeV);
  var last := Str(lastV);
  var asOf := Str(asOfV);
  var cadence := if NotFinite(overrideNum.txt) then DefaultCadence(tier) else Whole(overrideNum.txt);
  var never := !Parses(last);
  var has := !never && Parses(asOf);
  var days := if Parses(last) && Parses(asOf) then DayNumber(asOf) - DayNumber(last) else 0;
  var overdue := has && days > cadence;
  var next := if has then cadence - days else 0;
  var status := if never then U("validation_required") else if overdue && outcome == U("fail") then U("restricted_use") else if overdue then U("validation_overdue") else if outcome == U("fail") then U("conditionally_approved") else U("validated");
  var flags := [U("VAL_STATUS_CALCULATED")] + (if never then [U("VAL_NEVER_VALIDATED")] else []) + (if overdue then [U("VAL_OVERDUE")] else []) + (if outcome == U("fail") then [U("VAL_OUTCOME_FAIL")] else []) + (if status == U("restricted_use") then [U("VAL_RESTRICTED_USE")] else []) + (if status == U("validated") then [U("VAL_APPROVED")] else []);
  o := Out(Unmodelled(tierV) || Unmodelled(outcomeV) || Unmodelled(lastV) || Unmodelled(asOfV) || Huge(overrideNum.txt),
    tier, cadence, outcome, last, asOf, never, has, days, overdue, next, status, flags);
}

method TwinComputeFull(tierV: J, outcomeV: J, lastV: J, asOfV: J, overrideNum: J) returns (o: Out)
  requires overrideNum.JNum?
{
  o := TwinCompute(tierV, outcomeV, lastV, asOfV, overrideNum);
}

method AssertSpec(tierV: J, outcomeV: J, lastV: J, asOfV: J, overrideNum: J)
  requires overrideNum.JNum?
{
  var o := TwinCompute(tierV, outcomeV, lastV, asOfV, overrideNum);
  assert o.outOfDomain == (Unmodelled(tierV) || Unmodelled(outcomeV) || Unmodelled(lastV) || Unmodelled(asOfV) || Huge(overrideNum.txt));
  assert o.tier == Tier(tierV);
  assert o.outcome_status == Outcome(outcomeV);
  assert o.last_validation_date == Str(lastV);
  assert o.as_of_date == Str(asOfV);
  assert o.cadence_days == (if NotFinite(overrideNum.txt) then DefaultCadence(o.tier) else Whole(overrideNum.txt));
  assert o.never_validated == !Parses(Str(lastV));
  assert o.has_days == (!o.never_validated && Parses(Str(asOfV)));
  assert o.days_since_validation == (if Parses(Str(lastV)) && Parses(Str(asOfV)) then DayNumber(Str(asOfV)) - DayNumber(Str(lastV)) else 0);
  assert o.overdue == (o.has_days && o.days_since_validation > o.cadence_days);
  assert o.next_due == (if o.has_days then o.cadence_days - o.days_since_validation else 0);
  assert o.validation_status == (if o.never_validated then U("validation_required") else if o.overdue && o.outcome_status == U("fail") then U("restricted_use") else if o.overdue then U("validation_overdue") else if o.outcome_status == U("fail") then U("conditionally_approved") else U("validated"));
  assert o.compliance_flags == [U("VAL_STATUS_CALCULATED")] + (if o.never_validated then [U("VAL_NEVER_VALIDATED")] else []) + (if o.overdue then [U("VAL_OVERDUE")] else []) + (if o.outcome_status == U("fail") then [U("VAL_OUTCOME_FAIL")] else []) + (if o.validation_status == U("restricted_use") then [U("VAL_RESTRICTED_USE")] else []) + (if o.validation_status == U("validated") then [U("VAL_APPROVED")] else []);
}
