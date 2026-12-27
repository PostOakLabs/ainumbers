// Docket deadline sweep twin (art-588). Limit first: TwinCompute checks
// Covered(pp) itself and returns the separate result Outside exactly
// when Covered(pp) is false: every string in the tagged input is
// plain ASCII (code points 0 to 127), and every date-shaped string
// (YYYY-MM-DD) supplied as as_of_date, as a holiday_dates entry, or as a
// record date is a real calendar date with year at least 1. The kernel
// itself only checks the shape, so it happily sweeps impossible dates
// such as 2026-02-30 (banded by the day JavaScript rolls it to) and
// 2026-13-01 (days_remaining NaN, banded SCHEDULED because both
// comparisons are false); those inputs are outside the covered domain,
// return Outside rather than a proved kernel result, and are not
// compared against the kernel. Non-date-shaped strings are covered:
// they are rejected or recorded INDETERMINATE exactly as the kernel does.
// Within the covered domain the main result is in the proof in full:
// every record's rolled date, roll-step transcript, days_remaining and
// status band, the conflicts, the summary counts, the gate, the rejected
// inputs and the compliance flags. Rolling backward into year 0 and
// rolling forward past 9999-12-31 are modelled as the kernel does them,
// including the malformed rolled_date "+010000-01" the kernel produces
// there (its ISO string sliced to ten characters): that string parses
// back as 1 January 10000, a Saturday, so the roll keeps "rolling" to
// the same string until the 400-step guard stops it, and
// days_remaining is counted to 1 January 10000.
//
// Faults modelled as-is: a holiday only rolls a deadline when
// roll_weekends is true (the flag gates holidays too, despite its name);
// the roll stops after 400 checked days and reports the next, unchecked
// day as rolled_date even if it is still a holiday; due_soon_days_threshold
// is coerced through Number() so "3", true, [3], 3n and even " " (0) are
// accepted while garbage, 2.5, -1 and unsafe integers silently fall back
// to the default 7 with a rejected-input note; roll_weekends and
// roll_direction values of the wrong type or spelling silently take the
// defaults; records with an empty action are dropped (but still leave a
// rejected-input note), while done and INDETERMINATE records are kept;
// INDETERMINATE records never take part in conflicts, done records do;
// conflicts key on the trimmed, lowercased action; at most 500 records
// are kept (empty-action rows do not count toward the cap, rows after
// the cap are never even looked at) and only the first 500 holiday
// entries are read. A Symbol threshold throws, as does a Symbol inside
// an array that gets stringified; a bare Symbol action, type, source,
// date or holiday is stringified to "Symbol(...)" and carried on.
// All arithmetic is exact integer arithmetic (calendar day numbers and
// the threshold as an exact decimal); the kernel's float Number()
// conversion can accept a decimal string that rounds to a safe integer
// where the exact value is not one, and those differing inputs are
// recorded in the notes. The sign of a zero threshold is not
// modelled. Plain JSON-like values plus BigInt, Symbol and function
// values (by their String() text) are modelled; values whose String()
// or Number() depends on valueOf, toString, getters, class instances or
// proxies are outside the modelled domain. Unknown extra input fields
// are ignored by the kernel and by the model (the driver tags only the
// four known fields, recursively).

datatype Pair = Pair(k: string, v: Val)
datatype Val = Missing | Null | Bool(b: bool) | Num(t: string) | Str(s: string)
             | Big(t: string) | Arr(items: seq<Val>) | Obj(pairs: seq<Pair>)
             | Sym(desc: string) | Fn(t: string)
datatype PpIn = PpIn(as_of_date: Val, due_soon_days_threshold: Val,
                     roll_rule: Val, records: Val)
datatype OptStr = OSNull | OSStr(s: string)
datatype OptInt = OINull | OIVal(n: int)
datatype OptBool = OBNull | OBVal(b: bool)
datatype Step = Step(checked_date: string, is_weekend: bool,
                     is_holiday: bool, rolled: bool)
datatype OptRollInfo = ORINull | ORIVal(rolled: bool, steps: seq<Step>)
datatype RecOut = RecOut(record_id: string, date: OptStr, action: string,
                         typ: string, source: string, done: bool,
                         status: string, rolled_date: OptStr,
                         days_remaining: OptInt, roll: OptRollInfo)
datatype Conflict = Conflict(action: string, record_ids: seq<string>,
                             dates: seq<string>)
datatype Supplied = SupNull | SupStr(s: string) | SupNum(n: int)
datatype Rejected = Rejected(where: string, reason: string,
                             supplied: Supplied)
datatype RollRuleOut = RollRuleOut(roll_weekends: bool,
                                   roll_weekends_is_default: bool,
                                   roll_direction: string,
                                   roll_direction_is_default: bool,
                                   holiday_dates: seq<string>)
datatype OptRoll = ORNull | ORVal(rr: RollRuleOut)
datatype Summary = Summary(as_of_date: string, record_count: int,
                           overdue_count: int, due_soon_count: int,
                           scheduled_count: int, done_count: int,
                           indeterminate_count: int, conflict_count: int)
datatype OptSummary = OSuNull | OSuVal(su: Summary)
datatype Out = Outside | Out(error: OptStr, gate_policy: string,
                   execution_state: string, reason: OptStr,
                   as_of_date: OptStr, due_soon_days_threshold: OptInt,
                   due_soon_days_threshold_is_default: OptBool,
                   roll_rule: OptRoll, record_count: int,
                   records: seq<RecOut>, conflicts: seq<Conflict>,
                   sweep_summary: OptSummary,
                   rejected_inputs: seq<Rejected>, scope_note: string,
                   clause_note: string, not_legal_advice_note: string,
                   compliance_flags: seq<string>)
datatype StrRes = SErr(msg: string) | SOk(s: string)
datatype NumRes = NErr(msg: string) | NNaN | NInf(neg: bool)
                | NDec(mant: int, scale: int)
datatype Parsed = PBad | PVal(mantissa: int, scale: int)
datatype Scan = Scan(val: int, rest: string, count: nat)
datatype YMD = YMD(y: int, m: int, d: int)
datatype ThrOut = ThrOut(val: int, is_default: bool,
                         rej: seq<Rejected>)
datatype HolOut = HolOut(dates: seq<string>, rej: seq<Rejected>)
datatype SeenEntry = SeenEntry(key: string, ids: seq<string>,
                               dates: seq<string>)
datatype ProcOut = ProcOut(records: seq<RecOut>, rej: seq<Rejected>,
                           seen: seq<SeenEntry>)
datatype RollOut = RollOut(steps: seq<Step>, rolled_date: string,
                           rolled_day: int)
datatype Counts = Counts(overdue: int, due_soon: int, scheduled: int,
                         done: int, indeterminate: int)

// ---- Elementary helpers shared by body and specification ----

function {:opaque} Pow10Int(n: nat): int
  ensures Pow10Int(n) > 0
  decreases n
{ if n == 0 then 1 else 10 * Pow10Int(n - 1) }
function {:opaque} IsDigit(c: char): bool { '0' <= c && c <= '9' }
function {:opaque} DigitVal(c: char): int { (c as int) - ('0' as int) }

function {:opaque} ScanDigits(s: string): Scan
  decreases |s|
{
  if |s| > 0 && IsDigit(s[0]) then
    var rest := ScanDigits(s[1..]);
    Scan(DigitVal(s[0]) * Pow10Int(rest.count) + rest.val, rest.rest,
         rest.count + 1)
  else Scan(0, s, 0)
}
function {:opaque} ParseUnsigned(s: string): Parsed
{
  var intPart := ScanDigits(s);
  var afterInt := intPart.rest;
  var fracPart := if |afterInt| > 0 && afterInt[0] == '.'
                  then ScanDigits(afterInt[1..]) else Scan(0, afterInt, 0);
  var afterFrac := fracPart.rest;
  var hasExp := |afterFrac| > 0 && (afterFrac[0] == 'e' || afterFrac[0] == 'E');
  var expNeg := hasExp && |afterFrac| > 1 && afterFrac[1] == '-';
  var expText := if !hasExp then ""
                 else if |afterFrac| > 1 &&
                         (afterFrac[1] == '-' || afterFrac[1] == '+')
                      then afterFrac[2..]
                 else afterFrac[1..];
  var expPart := ScanDigits(expText);
  var mantissa := intPart.val * Pow10Int(fracPart.count) + fracPart.val;
  var expVal := if expPart.val > 1000 then 1001 else expPart.val;
  var scale := (if expNeg then -expVal else expVal) - (fracPart.count as int);
  if intPart.count + fracPart.count == 0 then PBad
  else if !hasExp && afterFrac != "" then PBad
  else if hasExp && (expPart.count == 0 || expPart.rest != "") then PBad
  else PVal(mantissa, scale)
}
function {:opaque} ParseDecimalText(t: string): Parsed
{
  if t == "" then PBad
  else if t[0] == '-' then
    var p := ParseUnsigned(t[1..]);
    if p.PVal? then PVal(-p.mantissa, p.scale) else PBad
  else if t[0] == '+' then ParseUnsigned(t[1..])
  else ParseUnsigned(t)
}
function {:opaque} BaseDigitVal(c: char): int
{
  if IsDigit(c) then DigitVal(c)
  else if 'a' <= c && c <= 'f' then 10 + (c as int) - ('a' as int)
  else if 'A' <= c && c <= 'F' then 10 + (c as int) - ('A' as int)
  else 99
}
function {:opaque} BasePow(base: int, n: nat): int
  decreases n
{ if n == 0 then 1 else base * BasePow(base, n - 1) }
function {:opaque} ScanBase(s: string, base: int): Scan
  decreases |s|
{
  if |s| > 0 && BaseDigitVal(s[0]) < base then
    var rest := ScanBase(s[1..], base);
    Scan(BaseDigitVal(s[0]) * BasePow(base, rest.count) + rest.val,
         rest.rest, rest.count + 1)
  else Scan(0, s, 0)
}

// JavaScript whitespace within ASCII: space, tab, LF, VT, FF, CR.
function {:opaque} IsJsWs(c: char): bool
{ c == ' ' || c == '\t' || c == '\n' || (c as int) == 11 || (c as int) == 12 || c == '\r' }
function {:opaque} TrimLeft(s: string): string
  decreases |s|
{ if |s| > 0 && IsJsWs(s[0]) then TrimLeft(s[1..]) else s }
function {:opaque} TrimRight(s: string): string
  decreases |s|
{
  if |s| > 0 && IsJsWs(s[|s| - 1]) then TrimRight(s[..|s| - 1]) else s
}
function {:opaque} TrimJs(s: string): string { TrimRight(TrimLeft(s)) }
function {:opaque} LowerChar(c: char): char
{ if 'A' <= c && c <= 'Z' then ((c as int) + 32) as char else c }
function {:opaque} LowerAscii(s: string): string
  decreases |s|
{ if |s| == 0 then "" else [LowerChar(s[0])] + LowerAscii(s[1..]) }

// Lexicographic order by code point, as JavaScript string < on ASCII.
function {:opaque} StrCmp(a: string, b: string): int
  decreases |a|
{
  if a == "" then (if b == "" then 0 else -1)
  else if b == "" then 1
  else if a[0] != b[0] then (if (a[0] as int) < (b[0] as int) then -1 else 1)
  else StrCmp(a[1..], b[1..])
}
function {:opaque} InsertStr(s: string, xs: seq<string>): seq<string>
  decreases |xs|
{
  if |xs| == 0 then [s]
  else if StrCmp(s, xs[0]) <= 0 then [s] + xs
  else [xs[0]] + InsertStr(s, xs[1..])
}
function {:opaque} SortStrings(xs: seq<string>): seq<string>
  decreases |xs|
{
  if |xs| == 0 then [] else InsertStr(xs[0], SortStrings(xs[1..]))
}
function {:opaque} ContainsStr(xs: seq<string>, s: string): bool
  decreases |xs|
{ |xs| > 0 && (xs[0] == s || ContainsStr(xs[1..], s)) }
function {:opaque} DedupeStrs(xs: seq<string>): seq<string>
  decreases |xs|
{
  if |xs| == 0 then []
  else if ContainsStr(xs[1..], xs[0]) then DedupeStrs(xs[1..])
  else [xs[0]] + DedupeStrs(xs[1..])
}
function {:opaque} DistinctSorted(xs: seq<string>): seq<string>
{ SortStrings(DedupeStrs(xs)) }
function {:opaque} InsertConflict(c: Conflict,
                                   xs: seq<Conflict>): seq<Conflict>
  decreases |xs|
{
  if |xs| == 0 then [c]
  else if StrCmp(c.action, xs[0].action) <= 0 then [c] + xs
  else [xs[0]] + InsertConflict(c, xs[1..])
}
function {:opaque} SortConflicts(xs: seq<Conflict>): seq<Conflict>
  decreases |xs|
{
  if |xs| == 0 then [] else InsertConflict(xs[0], SortConflicts(xs[1..]))
}
function {:opaque} TakeVals(xs: seq<Val>, n: nat): seq<Val>
  decreases |xs|
{
  if |xs| == 0 || n == 0 then [] else [xs[0]] + TakeVals(xs[1..], n - 1)
}
function {:opaque} Lookup(pairs: seq<Pair>, key: string): Val
  decreases |pairs|
{
  if |pairs| == 0 then Missing
  else if pairs[0].k == key then pairs[0].v
  else Lookup(pairs[1..], key)
}
function {:opaque} FieldOf(v: Val, key: string): Val
{ if v.Obj? then Lookup(v.pairs, key) else Missing }

function {:opaque} IntToString(n: nat): string
  decreases n
{
  if n < 10 then [(('0' as int) + (n as int)) as char]
  else IntToString(n / 10) + [(('0' as int) + ((n % 10) as int)) as char]
}
function {:opaque} PadLeft(s: string, w: nat): string
  decreases w
{ if |s| >= (w as int) then s else "0" + PadLeft(s, w - 1) }

// ---- String() and Number() coercion, exact ----

function {:opaque} StringOf(v: Val): StrRes
  decreases v
{
  match v
  case Missing => SOk("undefined")
  case Null => SOk("null")
  case Bool(b) => SOk(if b then "true" else "false")
  case Num(t) => SOk(if t == "-0" then "0" else t)
  case Str(s) => SOk(s)
  case Big(t) => SOk(t)
  case Arr(items) => JoinVals(items)
  case Obj(pairs) => SOk("[object Object]")
  case Sym(desc) => SOk("Symbol(" + desc + ")")
  case Fn(t) => SOk(t)
}
function {:opaque} JoinVals(items: seq<Val>): StrRes
  decreases items
{
  if |items| == 0 then SOk("")
  else
    var head := if items[0].Missing? || items[0].Null? then SOk("")
                else if items[0].Sym?
                     then SErr("Cannot convert a Symbol value to a string")
                else StringOf(items[0]);
    var tail := JoinVals(items[1..]);
    if head.SErr? then head
    else if tail.SErr? then tail
    else SOk(head.s + (if |items| > 1 then "," else "") + tail.s)
}
// The kernel's s(v): String(v == null ? "" : v).trim(). A bare Symbol is
// fine here; a Symbol inside an array throws.
function {:opaque} SOf(v: Val): StrRes
{
  if v.Missing? || v.Null? then SOk("")
  else
    var r := StringOf(v);
    if r.SErr? then r else SOk(TrimJs(r.s))
}
function {:opaque} SOfStr(v: Val): string
{
  var r := SOf(v);
  if r.SOk? then r.s else ""
}
function {:opaque} SOfErr(v: Val): string
{
  var r := SOf(v);
  if r.SErr? then r.msg else ""
}
// StringOf throws only on a Symbol inside an array.
function {:opaque} HasArrSymbol(v: Val): bool
  decreases v
{
  match v
  case Arr(items) => AnyArrSymbol(items)
  case _ => false
}
function {:opaque} AnyArrSymbol(items: seq<Val>): bool
  decreases items
{
  |items| > 0 && ((items[0].Sym? || HasArrSymbol(items[0])) ||
                  AnyArrSymbol(items[1..]))
}

function {:opaque} NumberOfString(s: string): NumRes
{
  var t := TrimJs(s);
  if t == "" then NDec(0, 0)
  else if t == "Infinity" || t == "+Infinity" then NInf(false)
  else if t == "-Infinity" then NInf(true)
  else if |t| > 2 && t[0] == '0' && (t[1] == 'x' || t[1] == 'X') then
    var sc := ScanBase(t[2..], 16);
    if sc.count > 0 && sc.rest == "" then NDec(sc.val, 0) else NNaN
  else if |t| > 2 && t[0] == '0' && (t[1] == 'b' || t[1] == 'B') then
    var sc := ScanBase(t[2..], 2);
    if sc.count > 0 && sc.rest == "" then NDec(sc.val, 0) else NNaN
  else if |t| > 2 && t[0] == '0' && (t[1] == 'o' || t[1] == 'O') then
    var sc := ScanBase(t[2..], 8);
    if sc.count > 0 && sc.rest == "" then NDec(sc.val, 0) else NNaN
  else
    var p := ParseDecimalText(t);
    if p.PVal? then NDec(p.mantissa, p.scale) else NNaN
}
function {:opaque} NumberOf(v: Val): NumRes
  decreases v
{
  match v
  case Missing => NNaN
  case Null => NDec(0, 0)
  case Bool(b) => NDec(if b then 1 else 0, 0)
  case Num(t) =>
    if t == "NaN" then NNaN
    else if t == "Infinity" then NInf(false)
    else if t == "-Infinity" then NInf(true)
    else
      var p := ParseDecimalText(t);
      if p.PVal? then NDec(p.mantissa, p.scale) else NNaN
  case Str(s) => NumberOfString(s)
  case Big(t) =>
    var p := ParseDecimalText(t);
    if p.PVal? then NDec(p.mantissa, p.scale) else NNaN
  case Arr(items) =>
    var r := StringOf(v);
    if r.SErr? then NErr(r.msg) else NumberOfString(r.s)
  case Obj(pairs) => NNaN
  case Sym(desc) => NErr("Cannot convert a Symbol value to a number")
  case Fn(t) => NNaN
}
// The exact value of mant * 10^scale when it is a non-negative safe
// integer (at most 9007199254740991), else OINull.
datatype Strip = Strip(mant: int, zeros: nat)
function {:opaque} StripZeros(mant: int): Strip
  decreases if mant > 0 then mant else 0
{
  if mant > 0 && mant % 10 == 0 then
    var r := StripZeros(mant / 10);
    Strip(r.mant, r.zeros + 1)
  else Strip(mant, 0)
}
function {:opaque} DecSafeInt(mant: int, scale: int): OptInt
{
  if mant < 0 then OINull
  else if mant == 0 then OIVal(0)
  else if scale >= 0 then
    if scale > 15 then OINull
    else
      var v := mant * Pow10Int(scale as nat);
      if v <= 9007199254740991 then OIVal(v) else OINull
  else
    var st := StripZeros(mant);
    var k := -scale;
    if (st.zeros as int) < k then OINull
    else if (st.zeros as int) - k > 15 then OINull
    else
      var v := st.mant * Pow10Int(((st.zeros as int) - k) as nat);
      if v <= 9007199254740991 then OIVal(v) else OINull
}

// ---- Calendar arithmetic (proleptic Gregorian, day 0 = 0001-01-01) ----

function {:opaque} IsDateFormat(s: string): bool
  ensures IsDateFormat(s) ==> |s| == 10
{
  |s| == 10 && IsDigit(s[0]) && IsDigit(s[1]) && IsDigit(s[2]) &&
  IsDigit(s[3]) && s[4] == '-' && IsDigit(s[5]) && IsDigit(s[6]) &&
  s[7] == '-' && IsDigit(s[8]) && IsDigit(s[9])
}
function {:opaque} IsDateVal(v: Val): bool
  ensures IsDateVal(v) ==> v.Str?
{ v.Str? && IsDateFormat(v.s) }
function {:opaque} ParseYMD(s: string): YMD
{
  if IsDateFormat(s) then
    YMD(DigitVal(s[0]) * 1000 + DigitVal(s[1]) * 100 +
        DigitVal(s[2]) * 10 + DigitVal(s[3]),
        DigitVal(s[5]) * 10 + DigitVal(s[6]),
        DigitVal(s[8]) * 10 + DigitVal(s[9]))
  else YMD(1, 1, 1)
}
function {:opaque} IsLeap(y: int): bool
{ y % 4 == 0 && (y % 100 != 0 || y % 400 == 0) }
function {:opaque} DaysInMonth(y: int, m: int): int
{
  if m == 2 then (if IsLeap(y) then 29 else 28)
  else if m == 4 || m == 6 || m == 9 || m == 11 then 30
  else 31
}
function {:opaque} IsRealDateStr(s: string): bool
{
  if !IsDateFormat(s) then false
  else
    var t := ParseYMD(s);
    t.y >= 1 && 1 <= t.m && t.m <= 12 && 1 <= t.d &&
    t.d <= DaysInMonth(t.y, t.m)
}
function {:opaque} DaysBeforeYear(y: int): int
{
  var u := y - 1;
  365 * u + u / 4 - u / 100 + u / 400
}
function {:opaque} DaysBeforeMonth(y: int, m: int): int
{
  var base := if m <= 1 then 0
              else if m == 2 then 31
              else if m == 3 then 59
              else if m == 4 then 90
              else if m == 5 then 120
              else if m == 6 then 151
              else if m == 7 then 181
              else if m == 8 then 212
              else if m == 9 then 243
              else if m == 10 then 273
              else if m == 11 then 304
              else 334;
  base + (if m > 2 && IsLeap(y) then 1 else 0)
}
function {:opaque} DayNumOfYMD(t: YMD): int
{ DaysBeforeYear(t.y) + DaysBeforeMonth(t.y, t.m) + t.d - 1 }
function {:opaque} DayNumOfDateStr(s: string): int
{ DayNumOfYMD(ParseYMD(s)) }
// Inverse of DayNumOfYMD (Hinnant's civil_from_days, shifted so that
// day 0 is 0001-01-01; Dafny int division is Euclidean).
function {:opaque} YMDOfDayNum(z0: int): YMD
  ensures 1 <= YMDOfDayNum(z0).m && YMDOfDayNum(z0).m <= 12
  ensures 1 <= YMDOfDayNum(z0).d && YMDOfDayNum(z0).d <= 31
{
  var z := z0 + 306;
  var era := (if z >= 0 then z else z - 146096) / 146097;
  var doe := z - era * 146097;
  var yoe := (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
  var y := yoe + era * 400;
  var doy := doe - (365 * yoe + yoe / 4 - yoe / 100);
  var mp := (5 * doy + 2) / 153;
  var d := doy - (153 * mp + 2) / 5 + 1;
  var m := if mp < 10 then mp + 3 else mp - 9;
  YMD(y + (if m <= 2 then 1 else 0), m, d)
}
// How the kernel renders a rolled-to day: toISOString().slice(0, 10),
// which is YYYY-MM-DD for years 0 to 9999 and the malformed
// "+010000-01" style prefix outside that range.
function {:opaque} FormatDayNum(z: int): string
{
  var t := YMDOfDayNum(z);
  if 0 <= t.y && t.y <= 9999 then
    PadLeft(IntToString(t.y as nat), 4) + "-" +
    PadLeft(IntToString(t.m as nat), 2) + "-" +
    PadLeft(IntToString(t.d as nat), 2)
  else if t.y > 9999 then
    "+" + PadLeft(IntToString(t.y as nat), 6) + "-" +
    PadLeft(IntToString(t.m as nat), 2)
  else
    "-" + PadLeft(IntToString((-t.y) as nat), 6) + "-" +
    PadLeft(IntToString(t.m as nat), 2)
}
// 0001-01-01 was a Monday; day-of-week 0 is Sunday.
function {:opaque} DowOfDayNum(z: int): int
{ (z + 1) % 7 }
function {:opaque} IsWeekendChecked(checked: string, day: int): bool
{
  if checked == "+010000-01" then true
  else if IsDateFormat(checked) then
    var dow := DowOfDayNum(day);
    dow == 0 || dow == 6
  else false
}
// The checked string after one roll step. Once the malformed
// "+010000-01" is reached, adding a day parses it as 1 January 10000
// and slices the result back to the same string, for ever.
function {:opaque} NextCheckedStr(checked: string, nextDay: int): string
{ if checked == "+010000-01" then checked else FormatDayNum(nextDay) }
// The day number days_remaining is counted to: the malformed string
// parses as 1 January 10000 however many guard steps were burned on it.
function {:opaque} RolledDayValue(checked: string, day: int): int
{
  if checked == "+010000-01" then DayNumOfDateStr("9999-12-31") + 1
  else day
}

// ---- Covered domain ----

function {:opaque} AsciiStr(s: string): bool
  decreases |s|
{ |s| == 0 || ((s[0] as int) <= 127 && AsciiStr(s[1..])) }
function {:opaque} AsciiVal(v: Val): bool
  decreases v
{
  match v
  case Missing => true
  case Null => true
  case Bool(b) => true
  case Num(t) => AsciiStr(t)
  case Str(s) => AsciiStr(s)
  case Big(t) => AsciiStr(t)
  case Arr(items) => AsciiVals(items)
  case Obj(pairs) => AsciiPairs(pairs)
  case Sym(desc) => AsciiStr(desc)
  case Fn(t) => AsciiStr(t)
}
function {:opaque} AsciiVals(items: seq<Val>): bool
  decreases items
{
  |items| == 0 || (AsciiVal(items[0]) && AsciiVals(items[1..]))
}
function {:opaque} AsciiPairs(pairs: seq<Pair>): bool
  decreases pairs
{
  |pairs| == 0 ||
  (AsciiStr(pairs[0].k) && AsciiVal(pairs[0].v) && AsciiPairs(pairs[1..]))
}
function {:opaque} DateValReal(v: Val): bool
{ !IsDateVal(v) || IsRealDateStr(v.s) }
function {:opaque} AllDateValsReal(items: seq<Val>): bool
  decreases |items|
{
  |items| == 0 || (DateValReal(items[0]) && AllDateValsReal(items[1..]))
}
function {:opaque} AllRecordDatesReal(items: seq<Val>): bool
  decreases |items|
{
  |items| == 0 ||
  (DateValReal(FieldOf(items[0], "date")) &&
   AllRecordDatesReal(items[1..]))
}
function {:opaque} HolidayItems(pp: PpIn): seq<Val>
{
  var hd := FieldOf(pp.roll_rule, "holiday_dates");
  if hd.Arr? then hd.items else []
}
function {:opaque} RecordItems(pp: PpIn): seq<Val>
{ if pp.records.Arr? then pp.records.items else [] }
function {:opaque} Covered(pp: PpIn): bool
{
  AsciiVal(pp.as_of_date) && AsciiVal(pp.due_soon_days_threshold) &&
  AsciiVal(pp.roll_rule) && AsciiVal(pp.records) &&
  DateValReal(pp.as_of_date) &&
  AllDateValsReal(HolidayItems(pp)) &&
  AllRecordDatesReal(RecordItems(pp))
}

// ---- Where the kernel throws, in its own order ----

function {:opaque} HolidayScanErr(items: seq<Val>): string
  decreases |items|
{
  if |items| == 0 then ""
  else if IsDateVal(items[0]) then HolidayScanErr(items[1..])
  else
    var e := SOfErr(items[0]);
    if e != "" then e else HolidayScanErr(items[1..])
}
function {:opaque} RecordScanErr(items: seq<Val>, kept: nat): string
  decreases |items|
{
  if |items| == 0 || kept >= 500 then ""
  else
    var row := items[0];
    var dateV := FieldOf(row, "date");
    var e1 := SOfErr(FieldOf(row, "action"));
    var e2 := SOfErr(FieldOf(row, "type"));
    var e3 := SOfErr(FieldOf(row, "source"));
    if e1 != "" then e1
    else if e2 != "" then e2
    else if e3 != "" then e3
    else if SOfStr(FieldOf(row, "action")) == "" then
      RecordScanErr(items[1..], kept)
    else if !IsDateVal(dateV) && !dateV.Missing? && SOfErr(dateV) != "" then
      SOfErr(dateV)
    else RecordScanErr(items[1..], kept + 1)
}
function {:opaque} ThrDeclared(v: Val): bool
{ !v.Missing? && !v.Null? && v != Str("") }
function {:opaque} ErrorOf(pp: PpIn): string
{
  if !IsDateVal(pp.as_of_date) then SOfErr(pp.as_of_date)
  else if ThrDeclared(pp.due_soon_days_threshold) &&
          NumberOf(pp.due_soon_days_threshold).NErr? then
    NumberOf(pp.due_soon_days_threshold).msg
  else
    var he := HolidayScanErr(TakeVals(HolidayItems(pp), 500));
    if he != "" then he
    else RecordScanErr(RecordItems(pp), 0)
}

// ---- Notes, exactly as the kernel carries them ----

function {:opaque} ScopeNote(): string
{ "Recomputes bands and roll derivations over a caller-declared snapshot of deadline records at one as-of moment. Does not source, generate, or independently verify a deadline; every record and the as-of date are caller-declared inputs. Not a calendaring system of record and not a reminder or scheduling service." }
function {:opaque} ClauseNote(): string
{ "FRCP 6(a)(1)(C) (computing time: if the last day is a Saturday, Sunday, or legal holiday, the period continues to run until the next day that is not one) is cited here as a dated, structural EXAMPLE of what a roll rule looks like. This kernel does not encode FRCP 6 or any jurisdiction’s current computation-of-time rule -- roll_weekends, roll_direction, and holiday_dates are declared inputs every time." }
function {:opaque} NotLegalNote(): string
{ "Not legal advice. Not a calendaring system of record. Does not send reminders or perform scheduling." }

// ---- Body ----

function {:opaque} ThrBody(v: Val): ThrOut
{
  if !ThrDeclared(v) then ThrOut(7, true, [])
  else
    var n := NumberOf(v);
    var ok := if n.NDec? then DecSafeInt(n.mant, n.scale) else OINull;
    if ok.OIVal? then ThrOut(ok.n, false, [])
    else ThrOut(7, true,
      [Rejected("due_soon_days_threshold",
        "not a non-negative safe integer number of days -- default 7 used instead",
        SupStr(SOfStr(v)))])
}
function {:opaque} HolProcBody(items: seq<Val>, dates: seq<string>,
                                rej: seq<Rejected>, i: nat): HolOut
  decreases |items|
{
  if |items| == 0 then HolOut(SortStrings(dates), rej)
  else if IsDateVal(items[0]) then
    HolProcBody(items[1..],
      if ContainsStr(dates, items[0].s) then dates else dates + [items[0].s],
      rej, i + 1)
  else
    HolProcBody(items[1..], dates,
      rej + [Rejected("roll_rule.holiday_dates[" + IntToString(i) + "]",
                      "not YYYY-MM-DD",
                      if items[0].Missing? then SupNull
                      else SupStr(SOfStr(items[0])))],
      i + 1)
}
function {:opaque} HolBody(items: seq<Val>): HolOut
{
  var r := HolProcBody(TakeVals(items, 500), [], [], 0);
  if |items| > 500 then
    HolOut(r.dates, r.rej + [Rejected("roll_rule.holiday_dates",
      "more than 500 holiday dates supplied", SupNum(|items|))])
  else r
}
function {:opaque} RollBody(day: int, checked: string, fuel: nat,
                             holidays: seq<string>, rollWeekends: bool,
                             stepDays: int): RollOut
  decreases fuel
{
  var weekend := IsWeekendChecked(checked, day);
  var holiday := ContainsStr(holidays, checked);
  var needs := rollWeekends && (weekend || holiday);
  var step := Step(checked, weekend, holiday, needs);
  if !needs then RollOut([step], checked, RolledDayValue(checked, day))
  else if fuel <= 1 then
    var nxt := NextCheckedStr(checked, day + stepDays);
    RollOut([step], nxt, RolledDayValue(nxt, day + stepDays))
  else
    var rest := RollBody(day + stepDays,
                         NextCheckedStr(checked, day + stepDays),
                         fuel - 1, holidays, rollWeekends, stepDays);
    RollOut([step] + rest.steps, rest.rolled_date, rest.rolled_day)
}
function {:opaque} AddSeenBody(seen: seq<SeenEntry>, key: string,
                                id: string, date: string): seq<SeenEntry>
  decreases |seen|
{
  if |seen| == 0 then [SeenEntry(key, [id], [date])]
  else if seen[0].key == key then
    [SeenEntry(key, seen[0].ids + [id], seen[0].dates + [date])] + seen[1..]
  else [seen[0]] + AddSeenBody(seen[1..], key, id, date)
}
function {:opaque} ProcessBody(items: seq<Val>, i: nat, asofDay: int,
                                thr: int, holidays: seq<string>,
                                rollWeekends: bool, stepDays: int,
                                accRec: seq<RecOut>, accRej: seq<Rejected>,
                                seen: seq<SeenEntry>): ProcOut
  decreases |items|
{
  if |items| == 0 || |accRec| >= 500 then ProcOut(accRec, accRej, seen)
  else
    var row := items[0];
    var dateV := FieldOf(row, "date");
    var action := SOfStr(FieldOf(row, "action"));
    var typ0 := SOfStr(FieldOf(row, "type"));
    var typ := if typ0 == "" then "deadline" else typ0;
    var source := SOfStr(FieldOf(row, "source"));
    var done := FieldOf(row, "done") == Bool(true);
    var recId := "rec-" + IntToString(i);
    if action == "" then
      ProcessBody(items[1..], i + 1, asofDay, thr, holidays, rollWeekends,
        stepDays, accRec,
        accRej + [Rejected("records[" + IntToString(i) + "].action",
                           "absent", SupNull)],
        seen)
    else if !IsDateVal(dateV) then
      var supplied := if dateV.Missing? then SupNull
                      else SupStr(SOfStr(dateV));
      ProcessBody(items[1..], i + 1, asofDay, thr, holidays, rollWeekends,
        stepDays,
        accRec + [RecOut(recId,
                    if dateV.Missing? then OSNull else OSStr(SOfStr(dateV)),
                    action, typ, source, done, "INDETERMINATE",
                    OSNull, OINull, ORINull)],
        accRej + [Rejected("records[" + IntToString(i) + "].date",
          "absent or not YYYY-MM-DD -- record recorded as INDETERMINATE, not dropped",
          supplied)],
        seen)
    else
      var day := DayNumOfDateStr(dateV.s);
      var roll := RollBody(day, dateV.s, 400, holidays, rollWeekends,
                           stepDays);
      var days := roll.rolled_day - asofDay;
      var status := if done then "DONE"
                    else if days < 0 then "OVERDUE"
                    else if days <= thr then "DUE_SOON"
                    else "SCHEDULED";
      ProcessBody(items[1..], i + 1, asofDay, thr, holidays, rollWeekends,
        stepDays,
        accRec + [RecOut(recId, OSStr(dateV.s), action, typ, source, done,
                    status, OSStr(roll.rolled_date), OIVal(days),
                    ORIVal(roll.rolled_date != dateV.s, roll.steps))],
        accRej,
        AddSeenBody(seen, LowerAscii(action), recId, dateV.s))
}
function {:opaque} ConflictsBody(seen: seq<SeenEntry>): seq<Conflict>
  decreases |seen|
{
  if |seen| == 0 then []
  else
    var distinct := DistinctSorted(seen[0].dates);
    var rest := ConflictsBody(seen[1..]);
    if |distinct| > 1 then
      SortConflicts([Conflict(seen[0].key, seen[0].ids, distinct)] + rest)
    else rest
}
function {:opaque} CountsBody(records: seq<RecOut>): Counts
  ensures CountsBody(records).overdue >= 0
  ensures CountsBody(records).indeterminate >= 0
  decreases |records|
{
  if |records| == 0 then Counts(0, 0, 0, 0, 0)
  else
    var r := CountsBody(records[1..]);
    var st := records[0].status;
    Counts(r.overdue + (if st == "OVERDUE" then 1 else 0),
           r.due_soon + (if st == "DUE_SOON" then 1 else 0),
           r.scheduled + (if st == "SCHEDULED" then 1 else 0),
           r.done + (if st == "DONE" then 1 else 0),
           r.indeterminate + (if st == "INDETERMINATE" then 1 else 0))
}
function {:opaque} FlagsBody(counts: Counts, conflictCount: int,
                              rejCount: int): seq<string>
{
  ["DOCKET_SWEEP_EVALUATED"] +
  (if counts.overdue > 0 then ["DOCKET_OVERDUE_PRESENT"] else []) +
  (if counts.due_soon > 0 then ["DOCKET_DUE_SOON_PRESENT"] else []) +
  (if conflictCount > 0 then ["DOCKET_CONFLICT_PRESENT"] else []) +
  (if counts.indeterminate > 0 then ["DOCKET_INDETERMINATE_PRESENT"]
   else []) +
  (if rejCount > 0 then ["DOCKET_INPUTS_REJECTED"] else [])
}
function {:opaque} RollRuleBody(pp: PpIn, holidays: seq<string>): RollRuleOut
{
  var rwV := FieldOf(pp.roll_rule, "roll_weekends");
  var rdV := FieldOf(pp.roll_rule, "roll_direction");
  RollRuleOut(if rwV.Bool? then rwV.b else false,
              !rwV.Bool?,
              if rdV == Str("backward") then "backward" else "forward",
              rdV != Str("forward") && rdV != Str("backward"),
              holidays)
}
function {:opaque} OutBody(pp: PpIn): Out
{
  var err := ErrorOf(pp);
  if err != "" then
    Out(OSStr(err), "review_required", "did_not_run", OSNull, OSNull,
        OINull, OBNull, ORNull, 0, [], [], OSuNull, [],
        ScopeNote(), ClauseNote(), NotLegalNote(), [])
  else if !IsDateVal(pp.as_of_date) then
    Out(OSNull, "review_required", "did_not_run",
        OSStr("as_of_date_not_declared"), OSNull, OINull, OBNull, ORNull,
        0, [], [], OSuNull,
        [Rejected("as_of_date", "absent or not YYYY-MM-DD",
                  if pp.as_of_date.Missing? then SupNull
                  else SupStr(SOfStr(pp.as_of_date)))],
        ScopeNote(), ClauseNote(), NotLegalNote(),
        ["DOCKET_AS_OF_DATE_NOT_DECLARED"])
  else
    var thr := ThrBody(pp.due_soon_days_threshold);
    var hol := HolBody(HolidayItems(pp));
    var rr := RollRuleBody(pp, hol.dates);
    var recordsIn := RecordItems(pp);
    var proc := ProcessBody(recordsIn, 0, DayNumOfDateStr(pp.as_of_date.s),
                  thr.val, hol.dates, rr.roll_weekends,
                  if rr.roll_direction == "backward" then -1 else 1,
                  [], [], []);
    var rej := thr.rej + hol.rej + proc.rej +
      (if |recordsIn| > 500 then
         [Rejected("records", "more than 500 records supplied",
                   SupNum(|recordsIn|))]
       else []) +
      (if |proc.records| == 0 && |recordsIn| == 0 then
         [Rejected("records",
           "absent or empty -- at least one deadline record is required for a sweep",
           SupNull)]
       else []);
    if |proc.records| == 0 then
      Out(OSNull, "review_required", "did_not_run",
          OSStr("no_usable_records"), OSStr(pp.as_of_date.s),
          OIVal(thr.val), OBVal(thr.is_default), ORVal(rr), 0, [], [],
          OSuNull, rej, ScopeNote(), ClauseNote(), NotLegalNote(),
          ["DOCKET_NO_USABLE_RECORDS"])
    else
      var conflicts := ConflictsBody(proc.seen);
      var counts := CountsBody(proc.records);
      var needsReview := counts.overdue > 0 || counts.indeterminate > 0 ||
                         |conflicts| > 0;
      Out(OSNull, if needsReview then "review_required" else "auto_pass",
          "ran", OSNull, OSStr(pp.as_of_date.s), OIVal(thr.val),
          OBVal(thr.is_default), ORVal(rr), |proc.records|, proc.records,
          conflicts,
          OSuVal(Summary(pp.as_of_date.s, |proc.records|, counts.overdue,
                         counts.due_soon, counts.scheduled, counts.done,
                         counts.indeterminate, |conflicts|)),
          rej, ScopeNote(), ClauseNote(), NotLegalNote(),
          FlagsBody(counts, |conflicts|, |rej|))
}

// ---- Spec: the same sweep stated again, field by field ----

function {:opaque} ThrSpec(v: Val): ThrOut
{
  var declared := match v
                  case Missing => false
                  case Null => false
                  case Str(s) => s != ""
                  case _ => true;
  if !declared then ThrOut(7, true, [])
  else
    var n := NumberOf(v);
    var ok := if n.NDec? then DecSafeInt(n.mant, n.scale) else OINull;
    match ok
    case OIVal(x) => ThrOut(x, false, [])
    case OINull => ThrOut(7, true,
      [Rejected("due_soon_days_threshold",
        "not a non-negative safe integer number of days -- default 7 used instead",
        SupStr(SOfStr(v)))])
}
function {:opaque} HolProcSpec(items: seq<Val>, dates: seq<string>,
                                rej: seq<Rejected>, i: nat): HolOut
  decreases |items|
{
  if |items| == 0 then HolOut(SortStrings(dates), rej)
  else if !IsDateVal(items[0]) then
    HolProcSpec(items[1..], dates,
      rej + [Rejected("roll_rule.holiday_dates[" + IntToString(i) + "]",
                      "not YYYY-MM-DD",
                      if items[0].Missing? then SupNull
                      else SupStr(SOfStr(items[0])))],
      i + 1)
  else
    HolProcSpec(items[1..],
      if ContainsStr(dates, items[0].s) then dates else dates + [items[0].s],
      rej, i + 1)
}
function {:opaque} HolSpec(items: seq<Val>): HolOut
{
  var r := HolProcSpec(TakeVals(items, 500), [], [], 0);
  if |items| <= 500 then r
  else HolOut(r.dates, r.rej + [Rejected("roll_rule.holiday_dates",
         "more than 500 holiday dates supplied", SupNum(|items|))])
}
function {:opaque} RollSpec(day: int, checked: string, fuel: nat,
                             holidays: seq<string>, rollWeekends: bool,
                             stepDays: int): RollOut
  decreases fuel
{
  var weekend := IsWeekendChecked(checked, day);
  var holiday := ContainsStr(holidays, checked);
  var needs := (rollWeekends && weekend) || (rollWeekends && holiday);
  var step := Step(checked, weekend, holiday, needs);
  if needs && fuel > 1 then
    var rest := RollSpec(day + stepDays,
                         NextCheckedStr(checked, day + stepDays),
                         fuel - 1, holidays, rollWeekends, stepDays);
    RollOut([step] + rest.steps, rest.rolled_date, rest.rolled_day)
  else if needs then
    var nxt := NextCheckedStr(checked, day + stepDays);
    RollOut([step], nxt, RolledDayValue(nxt, day + stepDays))
  else RollOut([step], checked, RolledDayValue(checked, day))
}
function {:opaque} AddSeenSpec(seen: seq<SeenEntry>, key: string,
                                id: string, date: string): seq<SeenEntry>
  decreases |seen|
{
  if |seen| > 0 && seen[0].key != key then
    [seen[0]] + AddSeenSpec(seen[1..], key, id, date)
  else if |seen| > 0 then
    [SeenEntry(seen[0].key, seen[0].ids + [id],
               seen[0].dates + [date])] + seen[1..]
  else [SeenEntry(key, [id], [date])]
}
function {:opaque} ProcessSpec(items: seq<Val>, i: nat, asofDay: int,
                                thr: int, holidays: seq<string>,
                                rollWeekends: bool, stepDays: int,
                                accRec: seq<RecOut>, accRej: seq<Rejected>,
                                seen: seq<SeenEntry>): ProcOut
  decreases |items|
{
  if |items| == 0 || |accRec| >= 500 then ProcOut(accRec, accRej, seen)
  else
    var row := items[0];
    var dateV := FieldOf(row, "date");
    var action := SOfStr(FieldOf(row, "action"));
    var typ0 := SOfStr(FieldOf(row, "type"));
    var typ := if typ0 != "" then typ0 else "deadline";
    var source := SOfStr(FieldOf(row, "source"));
    var done := FieldOf(row, "done") == Bool(true);
    var recId := "rec-" + IntToString(i);
    if action != "" && IsDateVal(dateV) then
      var day := DayNumOfDateStr(dateV.s);
      var roll := RollSpec(day, dateV.s, 400, holidays, rollWeekends,
                           stepDays);
      var days := -(asofDay - roll.rolled_day);
      var status := if done then "DONE"
                    else if days <= -1 then "OVERDUE"
                    else if days < thr + 1 then "DUE_SOON"
                    else "SCHEDULED";
      ProcessSpec(items[1..], i + 1, asofDay, thr, holidays, rollWeekends,
        stepDays,
        accRec + [RecOut(recId, OSStr(dateV.s), action, typ, source, done,
                    status, OSStr(roll.rolled_date), OIVal(days),
                    ORIVal(roll.rolled_date != dateV.s, roll.steps))],
        accRej,
        AddSeenSpec(seen, LowerAscii(action), recId, dateV.s))
    else if action == "" then
      ProcessSpec(items[1..], i + 1, asofDay, thr, holidays, rollWeekends,
        stepDays, accRec,
        accRej + [Rejected("records[" + IntToString(i) + "].action",
                           "absent", SupNull)],
        seen)
    else
      var supplied := if dateV.Missing? then SupNull
                      else SupStr(SOfStr(dateV));
      ProcessSpec(items[1..], i + 1, asofDay, thr, holidays, rollWeekends,
        stepDays,
        accRec + [RecOut(recId,
                    if dateV.Missing? then OSNull else OSStr(SOfStr(dateV)),
                    action, typ, source, done, "INDETERMINATE",
                    OSNull, OINull, ORINull)],
        accRej + [Rejected("records[" + IntToString(i) + "].date",
          "absent or not YYYY-MM-DD -- record recorded as INDETERMINATE, not dropped",
          supplied)],
        seen)
}
function {:opaque} ConflictsSpec(seen: seq<SeenEntry>): seq<Conflict>
  decreases |seen|
{
  if |seen| == 0 then []
  else
    var distinct := DistinctSorted(seen[0].dates);
    var rest := ConflictsSpec(seen[1..]);
    if |distinct| <= 1 then rest
    else SortConflicts([Conflict(seen[0].key, seen[0].ids, distinct)] + rest)
}
function {:opaque} CountsSpec(records: seq<RecOut>): Counts
  decreases |records|
{
  if |records| == 0 then Counts(0, 0, 0, 0, 0)
  else
    var r := CountsSpec(records[1..]);
    var st := records[0].status;
    if st == "OVERDUE" then
      Counts(r.overdue + 1, r.due_soon, r.scheduled, r.done,
             r.indeterminate)
    else if st == "DUE_SOON" then
      Counts(r.overdue, r.due_soon + 1, r.scheduled, r.done,
             r.indeterminate)
    else if st == "SCHEDULED" then
      Counts(r.overdue, r.due_soon, r.scheduled + 1, r.done,
             r.indeterminate)
    else if st == "DONE" then
      Counts(r.overdue, r.due_soon, r.scheduled, r.done + 1,
             r.indeterminate)
    else if st == "INDETERMINATE" then
      Counts(r.overdue, r.due_soon, r.scheduled, r.done,
             r.indeterminate + 1)
    else r
}
function {:opaque} FlagsSpec(counts: Counts, conflictCount: int,
                              rejCount: int): seq<string>
{
  ["DOCKET_SWEEP_EVALUATED"] +
  (if counts.overdue <= 0 then [] else ["DOCKET_OVERDUE_PRESENT"]) +
  (if counts.due_soon <= 0 then [] else ["DOCKET_DUE_SOON_PRESENT"]) +
  (if conflictCount <= 0 then [] else ["DOCKET_CONFLICT_PRESENT"]) +
  (if counts.indeterminate <= 0 then []
   else ["DOCKET_INDETERMINATE_PRESENT"]) +
  (if rejCount <= 0 then [] else ["DOCKET_INPUTS_REJECTED"])
}
function {:opaque} RollRuleSpec(pp: PpIn, holidays: seq<string>): RollRuleOut
{
  var rwV := FieldOf(pp.roll_rule, "roll_weekends");
  var rdV := FieldOf(pp.roll_rule, "roll_direction");
  RollRuleOut(match rwV case Bool(b) => b case _ => false,
              !rwV.Bool?,
              if rdV == Str("backward") then "backward" else "forward",
              rdV != Str("forward") && rdV != Str("backward"),
              holidays)
}
function {:opaque} OutSpec(pp: PpIn): Out
  ensures OutSpec(pp).Out?
{
  var err := ErrorOf(pp);
  if err != "" then
    Out(OSStr(err), "review_required", "did_not_run", OSNull, OSNull,
        OINull, OBNull, ORNull, 0, [], [], OSuNull, [],
        ScopeNote(), ClauseNote(), NotLegalNote(), [])
  else if !IsDateVal(pp.as_of_date) then
    Out(OSNull, "review_required", "did_not_run",
        OSStr("as_of_date_not_declared"), OSNull, OINull, OBNull, ORNull,
        0, [], [], OSuNull,
        [Rejected("as_of_date", "absent or not YYYY-MM-DD",
                  if pp.as_of_date.Missing? then SupNull
                  else SupStr(SOfStr(pp.as_of_date)))],
        ScopeNote(), ClauseNote(), NotLegalNote(),
        ["DOCKET_AS_OF_DATE_NOT_DECLARED"])
  else
    var thr := ThrSpec(pp.due_soon_days_threshold);
    var hol := HolSpec(HolidayItems(pp));
    var rr := RollRuleSpec(pp, hol.dates);
    var recordsIn := RecordItems(pp);
    var proc := ProcessSpec(recordsIn, 0, DayNumOfDateStr(pp.as_of_date.s),
                  thr.val, hol.dates, rr.roll_weekends,
                  if rr.roll_direction == "backward" then -1 else 1,
                  [], [], []);
    var rej := thr.rej + hol.rej + proc.rej +
      (if |recordsIn| > 500 then
         [Rejected("records", "more than 500 records supplied",
                   SupNum(|recordsIn|))]
       else []) +
      (if |proc.records| == 0 && |recordsIn| == 0 then
         [Rejected("records",
           "absent or empty -- at least one deadline record is required for a sweep",
           SupNull)]
       else []);
    if |proc.records| == 0 then
      Out(OSNull, "review_required", "did_not_run",
          OSStr("no_usable_records"), OSStr(pp.as_of_date.s),
          OIVal(thr.val), OBVal(thr.is_default), ORVal(rr), 0, [], [],
          OSuNull, rej, ScopeNote(), ClauseNote(), NotLegalNote(),
          ["DOCKET_NO_USABLE_RECORDS"])
    else
      var conflicts := ConflictsSpec(proc.seen);
      var counts := CountsSpec(proc.records);
      Out(OSNull,
          if counts.overdue + counts.indeterminate + |conflicts| == 0
          then "auto_pass" else "review_required",
          "ran", OSNull, OSStr(pp.as_of_date.s), OIVal(thr.val),
          OBVal(thr.is_default), ORVal(rr), |proc.records|, proc.records,
          conflicts,
          OSuVal(Summary(pp.as_of_date.s, |proc.records|, counts.overdue,
                         counts.due_soon, counts.scheduled, counts.done,
                         counts.indeterminate, |conflicts|)),
          rej, ScopeNote(), ClauseNote(), NotLegalNote(),
          FlagsSpec(counts, |conflicts|, |rej|))
}

// ---- Body equals Spec ----

lemma ThrEq(v: Val)
  ensures ThrBody(v) == ThrSpec(v)
{ reveal ThrBody, ThrSpec, ThrDeclared; }
lemma HolProcEq(items: seq<Val>, dates: seq<string>,
                rej: seq<Rejected>, i: nat)
  ensures HolProcBody(items, dates, rej, i) ==
          HolProcSpec(items, dates, rej, i)
  decreases |items|
{
  reveal HolProcBody, HolProcSpec;
  if |items| > 0 {
    if IsDateVal(items[0]) {
      HolProcEq(items[1..],
        if ContainsStr(dates, items[0].s) then dates
        else dates + [items[0].s], rej, i + 1);
    } else {
      HolProcEq(items[1..], dates,
        rej + [Rejected("roll_rule.holiday_dates[" + IntToString(i) + "]",
                        "not YYYY-MM-DD",
                        if items[0].Missing? then SupNull
                        else SupStr(SOfStr(items[0])))], i + 1);
    }
  }
}
lemma HolEq(items: seq<Val>)
  ensures HolBody(items) == HolSpec(items)
{
  reveal HolBody, HolSpec;
  HolProcEq(TakeVals(items, 500), [], [], 0);
}
lemma RollEq(day: int, checked: string, fuel: nat,
             holidays: seq<string>, rollWeekends: bool, stepDays: int)
  ensures RollBody(day, checked, fuel, holidays, rollWeekends, stepDays) ==
          RollSpec(day, checked, fuel, holidays, rollWeekends, stepDays)
  decreases fuel
{
  reveal RollBody, RollSpec;
  var weekend := IsWeekendChecked(checked, day);
  var holiday := ContainsStr(holidays, checked);
  if rollWeekends && (weekend || holiday) && fuel > 1 {
    RollEq(day + stepDays, NextCheckedStr(checked, day + stepDays),
           fuel - 1,
           holidays, rollWeekends, stepDays);
  }
}
lemma AddSeenEq(seen: seq<SeenEntry>, key: string, id: string,
                date: string)
  ensures AddSeenBody(seen, key, id, date) ==
          AddSeenSpec(seen, key, id, date)
  decreases |seen|
{
  reveal AddSeenBody, AddSeenSpec;
  if |seen| > 0 && seen[0].key != key {
    AddSeenEq(seen[1..], key, id, date);
  }
}
lemma ProcessEq(items: seq<Val>, i: nat, asofDay: int, thr: int,
                holidays: seq<string>, rollWeekends: bool, stepDays: int,
                accRec: seq<RecOut>, accRej: seq<Rejected>,
                seen: seq<SeenEntry>)
  ensures ProcessBody(items, i, asofDay, thr, holidays, rollWeekends,
                      stepDays, accRec, accRej, seen) ==
          ProcessSpec(items, i, asofDay, thr, holidays, rollWeekends,
                      stepDays, accRec, accRej, seen)
  decreases |items|
{
  reveal ProcessBody, ProcessSpec;
  if |items| > 0 && |accRec| < 500 {
    var row := items[0];
    var dateV := FieldOf(row, "date");
    var action := SOfStr(FieldOf(row, "action"));
    var typ0 := SOfStr(FieldOf(row, "type"));
    var typ := if typ0 == "" then "deadline" else typ0;
    var source := SOfStr(FieldOf(row, "source"));
    var done := FieldOf(row, "done") == Bool(true);
    var recId := "rec-" + IntToString(i);
    if action == "" {
      ProcessEq(items[1..], i + 1, asofDay, thr, holidays, rollWeekends,
        stepDays, accRec,
        accRej + [Rejected("records[" + IntToString(i) + "].action",
                           "absent", SupNull)], seen);
    } else if !IsDateVal(dateV) {
      ProcessEq(items[1..], i + 1, asofDay, thr, holidays, rollWeekends,
        stepDays,
        accRec + [RecOut(recId,
                    if dateV.Missing? then OSNull else OSStr(SOfStr(dateV)),
                    action, typ, source, done, "INDETERMINATE",
                    OSNull, OINull, ORINull)],
        accRej + [Rejected("records[" + IntToString(i) + "].date",
          "absent or not YYYY-MM-DD -- record recorded as INDETERMINATE, not dropped",
          if dateV.Missing? then SupNull else SupStr(SOfStr(dateV)))],
        seen);
    } else {
      var day := DayNumOfDateStr(dateV.s);
      RollEq(day, dateV.s, 400, holidays, rollWeekends, stepDays);
      var roll := RollBody(day, dateV.s, 400, holidays, rollWeekends,
                           stepDays);
      var days := roll.rolled_day - asofDay;
      var status := if done then "DONE"
                    else if days < 0 then "OVERDUE"
                    else if days <= thr then "DUE_SOON"
                    else "SCHEDULED";
      AddSeenEq(seen, LowerAscii(action), recId, dateV.s);
      ProcessEq(items[1..], i + 1, asofDay, thr, holidays, rollWeekends,
        stepDays,
        accRec + [RecOut(recId, OSStr(dateV.s), action, typ, source, done,
                    status, OSStr(roll.rolled_date), OIVal(days),
                    ORIVal(roll.rolled_date != dateV.s, roll.steps))],
        accRej, AddSeenBody(seen, LowerAscii(action), recId, dateV.s));
    }
  }
}
lemma ConflictsEq(seen: seq<SeenEntry>)
  ensures ConflictsBody(seen) == ConflictsSpec(seen)
  decreases |seen|
{
  reveal ConflictsBody, ConflictsSpec;
  if |seen| > 0 { ConflictsEq(seen[1..]); }
}
lemma CountsEq(records: seq<RecOut>)
  ensures CountsBody(records) == CountsSpec(records)
  decreases |records|
{
  reveal CountsBody, CountsSpec;
  if |records| > 0 { CountsEq(records[1..]); }
}
lemma FlagsEq(counts: Counts, conflictCount: int, rejCount: int)
  ensures FlagsBody(counts, conflictCount, rejCount) ==
          FlagsSpec(counts, conflictCount, rejCount)
{
  reveal FlagsBody, FlagsSpec;
  assert (if counts.overdue > 0 then ["DOCKET_OVERDUE_PRESENT"] else []) ==
         (if counts.overdue <= 0 then [] else ["DOCKET_OVERDUE_PRESENT"]);
  assert (if counts.due_soon > 0 then ["DOCKET_DUE_SOON_PRESENT"] else []) ==
         (if counts.due_soon <= 0 then [] else ["DOCKET_DUE_SOON_PRESENT"]);
  assert (if conflictCount > 0 then ["DOCKET_CONFLICT_PRESENT"] else []) ==
         (if conflictCount <= 0 then [] else ["DOCKET_CONFLICT_PRESENT"]);
  assert (if counts.indeterminate > 0
          then ["DOCKET_INDETERMINATE_PRESENT"] else []) ==
         (if counts.indeterminate <= 0 then []
          else ["DOCKET_INDETERMINATE_PRESENT"]);
  assert (if rejCount > 0 then ["DOCKET_INPUTS_REJECTED"] else []) ==
         (if rejCount <= 0 then [] else ["DOCKET_INPUTS_REJECTED"]);
}
lemma OutEq(pp: PpIn)
  ensures OutBody(pp) == OutSpec(pp)
{
  reveal OutBody, OutSpec, RollRuleBody, RollRuleSpec;
  ThrEq(pp.due_soon_days_threshold);
  HolEq(HolidayItems(pp));
  if ErrorOf(pp) == "" && IsDateVal(pp.as_of_date) {
    var thr := ThrBody(pp.due_soon_days_threshold);
    var hol := HolBody(HolidayItems(pp));
    var rr := RollRuleBody(pp, hol.dates);
    ProcessEq(RecordItems(pp), 0, DayNumOfDateStr(pp.as_of_date.s),
              thr.val, hol.dates, rr.roll_weekends,
              if rr.roll_direction == "backward" then -1 else 1,
              [], [], []);
    var proc := ProcessBody(RecordItems(pp), 0,
                  DayNumOfDateStr(pp.as_of_date.s), thr.val, hol.dates,
                  rr.roll_weekends,
                  if rr.roll_direction == "backward" then -1 else 1,
                  [], [], []);
    ConflictsEq(proc.seen);
    CountsEq(proc.records);
    var rej := thr.rej + hol.rej + proc.rej +
      (if |RecordItems(pp)| > 500 then
         [Rejected("records", "more than 500 records supplied",
                   SupNum(|RecordItems(pp)|))]
       else []) +
      (if |proc.records| == 0 && |RecordItems(pp)| == 0 then
         [Rejected("records",
           "absent or empty -- at least one deadline record is required for a sweep",
           SupNull)]
       else []);
    FlagsEq(CountsBody(proc.records), |ConflictsBody(proc.seen)|, |rej|);
  }
}

// One ensures per line, each fixing one output field to the separately
// stated specification value in the covered case, plus the one exact
// property saying when the separate Outside result happens. The records,
// conflicts, rejected_inputs and compliance_flags sequences are each
// fixed as a whole sequence by that equality. No requires: the model
// checks Covered(pp) itself.
method TwinCompute(pp: PpIn) returns (o: Out)
  ensures o.Outside? == !Covered(pp)
  ensures Covered(pp) ==> o.error == OutSpec(pp).error
  ensures Covered(pp) ==> o.gate_policy == OutSpec(pp).gate_policy
  ensures Covered(pp) ==> o.execution_state == OutSpec(pp).execution_state
  ensures Covered(pp) ==> o.reason == OutSpec(pp).reason
  ensures Covered(pp) ==> o.as_of_date == OutSpec(pp).as_of_date
  ensures Covered(pp) ==> o.due_soon_days_threshold == OutSpec(pp).due_soon_days_threshold
  ensures Covered(pp) ==> o.due_soon_days_threshold_is_default == OutSpec(pp).due_soon_days_threshold_is_default
  ensures Covered(pp) ==> o.roll_rule == OutSpec(pp).roll_rule
  ensures Covered(pp) ==> o.record_count == OutSpec(pp).record_count
  ensures Covered(pp) ==> o.records == OutSpec(pp).records
  ensures Covered(pp) ==> o.conflicts == OutSpec(pp).conflicts
  ensures Covered(pp) ==> o.sweep_summary == OutSpec(pp).sweep_summary
  ensures Covered(pp) ==> o.rejected_inputs == OutSpec(pp).rejected_inputs
  ensures Covered(pp) ==> o.scope_note == OutSpec(pp).scope_note
  ensures Covered(pp) ==> o.clause_note == OutSpec(pp).clause_note
  ensures Covered(pp) ==> o.not_legal_advice_note == OutSpec(pp).not_legal_advice_note
  ensures Covered(pp) ==> o.compliance_flags == OutSpec(pp).compliance_flags
{
  if Covered(pp) {
    OutEq(pp);
    o := OutBody(pp);
  } else {
    o := Outside;
  }
}

method TwinComputeFull(pp: PpIn) returns (o: Out)
{
  o := TwinCompute(pp);
}

// Every property above, asserted again word for word.
method AssertSpec(pp: PpIn)
{
  hide *;
  var o := TwinCompute(pp);
  assert o.Outside? == !Covered(pp);
  assert Covered(pp) ==> o.error == OutSpec(pp).error;
  assert Covered(pp) ==> o.gate_policy == OutSpec(pp).gate_policy;
  assert Covered(pp) ==> o.execution_state == OutSpec(pp).execution_state;
  assert Covered(pp) ==> o.reason == OutSpec(pp).reason;
  assert Covered(pp) ==> o.as_of_date == OutSpec(pp).as_of_date;
  assert Covered(pp) ==> o.due_soon_days_threshold == OutSpec(pp).due_soon_days_threshold;
  assert Covered(pp) ==> o.due_soon_days_threshold_is_default == OutSpec(pp).due_soon_days_threshold_is_default;
  assert Covered(pp) ==> o.roll_rule == OutSpec(pp).roll_rule;
  assert Covered(pp) ==> o.record_count == OutSpec(pp).record_count;
  assert Covered(pp) ==> o.records == OutSpec(pp).records;
  assert Covered(pp) ==> o.conflicts == OutSpec(pp).conflicts;
  assert Covered(pp) ==> o.sweep_summary == OutSpec(pp).sweep_summary;
  assert Covered(pp) ==> o.rejected_inputs == OutSpec(pp).rejected_inputs;
  assert Covered(pp) ==> o.scope_note == OutSpec(pp).scope_note;
  assert Covered(pp) ==> o.clause_note == OutSpec(pp).clause_note;
  assert Covered(pp) ==> o.not_legal_advice_note == OutSpec(pp).not_legal_advice_note;
  assert Covered(pp) ==> o.compliance_flags == OutSpec(pp).compliance_flags;
}

// Concrete pins for the elementary helpers shared by body and
// specification, so a change to one of them is caught by the verifier
// on its own.
lemma PinsStrings()
{
  reveal TrimJs, TrimLeft, TrimRight, IsJsWs, LowerAscii, LowerChar,
    StrCmp, InsertStr, SortStrings, ContainsStr, DedupeStrs,
    DistinctSorted, InsertConflict, SortConflicts, IntToString, PadLeft,
    TakeVals, Lookup, FieldOf;
  assert TrimJs("  File\t") == "File";
  assert TrimJs("\r\n x ") == "x";
  assert LowerAscii("File ABC-09") == "file abc-09";
  assert StrCmp("abc", "abd") == -1;
  assert StrCmp("ab", "abc") == -1;
  assert StrCmp("b", "abc") == 1;
  assert StrCmp("2026-01-06", "2026-01-07") == -1;
  assert InsertStr("a", ["b", "b"]) == ["a", "b", "b"];
  assert SortStrings(["a", "b"]) == ["a", "b"];
  assert SortStrings(["b", "a", "b"]) == ["a", "b", "b"];
  assert DedupeStrs(["b", "a", "b"]) == ["a", "b"];
  assert DistinctSorted(["b", "a", "b"]) == ["a", "b"];
  assert ContainsStr(["a", "b"], "b");
  assert !ContainsStr(["a", "b"], "c");
  assert IntToString(0) == "0";
  assert IntToString(500) == "500";
  assert PadLeft("1", 4) == "0001";
  assert PadLeft("2026", 4) == "2026";
  assert SortConflicts([Conflict("b", ["rec-1"], ["2026-01-01"]),
                        Conflict("a", ["rec-0"], ["2026-01-02"])])[0].action
    == "a";
  assert TakeVals([Num("1"), Num("2"), Num("3")], 2) ==
    [Num("1"), Num("2")];
  assert FieldOf(Obj([Pair("date", Str("2026-01-06"))]), "date") ==
    Str("2026-01-06");
  assert FieldOf(Arr([]), "date") == Missing;
  assert FieldOf(Null, "date") == Missing;
}
lemma PinsCoercionText()
{
  reveal StringOf, JoinVals, SOf, SOfStr, SOfErr, NumberOf,
    NumberOfString, ParseDecimalText, ParseUnsigned, ScanDigits, IsDigit,
    DigitVal, Pow10Int, ScanBase, BaseDigitVal, BasePow, DecSafeInt,
    StripZeros, TrimJs, TrimLeft, TrimRight, IsJsWs, ThrDeclared,
    HasArrSymbol, AnyArrSymbol;
  assert SOfStr(Missing) == "";
  assert SOfStr(Null) == "";
  assert SOfStr(Bool(true)) == "true";
  assert SOfStr(Num("-0")) == "0";
  assert SOfStr(Num("1e+21")) == "1e+21";
  assert SOfStr(Str("  File ")) == "File";
  assert SOfStr(Big("42")) == "42";
  assert SOfStr(Arr([Str("A"), Null, Missing, Num("3")])) == "A,,,3";
  assert SOfStr(Arr([Arr([Str("A")]), Obj([])])) == "A,[object Object]";
  assert SOfStr(Obj([])) == "[object Object]";
  assert SOfStr(Sym("x")) == "Symbol(x)";
  assert SOfErr(Arr([Sym("x")])) ==
    "Cannot convert a Symbol value to a string";
  assert Pow10Int(0) == 1;
  assert ScanDigits("3") == Scan(3, "", 1);
  assert ParseDecimalText("3") == PVal(3, 0);
}

lemma PinsCoercionNumber()
{
  reveal StringOf, JoinVals, SOf, SOfStr, SOfErr, NumberOf,
    NumberOfString, ParseDecimalText, ParseUnsigned, ScanDigits, IsDigit,
    DigitVal, Pow10Int, ScanBase, BaseDigitVal, BasePow, DecSafeInt,
    StripZeros, TrimJs, TrimLeft, TrimRight, IsJsWs, ThrDeclared,
    HasArrSymbol, AnyArrSymbol;
  assert ScanBase("10", 16) == Scan(16, "", 2);
  assert ScanBase("101", 2) == Scan(5, "", 3);
  assert ScanBase("17", 8) == Scan(15, "", 2);
  assert NumberOf(Bool(true)) == NDec(1, 0);
  assert NumberOf(Null) == NDec(0, 0);
  assert TrimJs(" 3 ") == "3";
  assert NumberOfString("3") == NDec(3, 0);
  assert NumberOf(Str(" 3 ")) == NDec(3, 0);
  assert NumberOf(Str(" ")) == NDec(0, 0);
  assert NumberOf(Str("")) == NDec(0, 0);
  assert NumberOf(Str("0x10")) == NDec(16, 0);
  assert NumberOf(Str("0b101")) == NDec(5, 0);
  assert NumberOf(Str("0o17")) == NDec(15, 0);
  assert NumberOf(Str("-0x10")) == NNaN;
  assert NumberOf(Str("garbage")) == NNaN;
  assert NumberOf(Arr([Num("3")])) == NDec(3, 0);
}

lemma PinsCoercionRest()
{
  reveal StringOf, JoinVals, SOf, SOfStr, SOfErr, NumberOf,
    NumberOfString, ParseDecimalText, ParseUnsigned, ScanDigits, IsDigit,
    DigitVal, Pow10Int, ScanBase, BaseDigitVal, BasePow, DecSafeInt,
    StripZeros, TrimJs, TrimLeft, TrimRight, IsJsWs, ThrDeclared,
    HasArrSymbol, AnyArrSymbol;
  assert NumberOf(Str("Infinity")) == NInf(false);
  assert NumberOf(Arr([])) == NDec(0, 0);
  assert NumberOf(Obj([])) == NNaN;
  assert NumberOf(Sym("x")) ==
    NErr("Cannot convert a Symbol value to a number");
  assert NumberOf(Arr([Sym("x")])) ==
    NErr("Cannot convert a Symbol value to a string");
  assert DecSafeInt(7, 0) == OIVal(7);
  assert DecSafeInt(25, -1) == OINull;
  assert DecSafeInt(250, -1) == OIVal(25);
  assert DecSafeInt(-1, 0) == OINull;
  assert DecSafeInt(9007199254740991, 0) == OIVal(9007199254740991);
  assert DecSafeInt(9007199254740992, 0) == OINull;
  assert DecSafeInt(1, 16) == OINull;
  assert DecSafeInt(1000, -3) == OIVal(1);
  assert !ThrDeclared(Missing) && !ThrDeclared(Null) &&
         !ThrDeclared(Str(""));
  assert ThrDeclared(Str(" ")) && ThrDeclared(Bool(false)) &&
         ThrDeclared(Num("0"));
}
lemma PinsSafeInt()
{
  reveal DecSafeInt, StripZeros, Pow10Int;
  assert Pow10Int(0) == 1;
  assert StripZeros(1000) == Strip(1, 3);
  assert DecSafeInt(1000, -3) == OIVal(1);
  assert DecSafeInt(9007199254740991, 0) == OIVal(9007199254740991);
  assert DecSafeInt(9007199254740992, 0) == OINull;
  assert DecSafeInt(25, -1) == OINull;
}

lemma PinsCalendar()
{
  reveal IsDateFormat, IsDateVal, ParseYMD, IsLeap, DaysInMonth,
    IsRealDateStr, DaysBeforeYear, DaysBeforeMonth, DayNumOfYMD,
    DayNumOfDateStr, YMDOfDayNum, FormatDayNum, DowOfDayNum,
    IsWeekendChecked, IsDigit, DigitVal, IntToString, PadLeft;
  assert IsDateFormat("2026-01-05");
  assert !IsDateFormat("2026-1-05");
  assert IsRealDateStr("2024-02-29");
  assert !IsRealDateStr("2026-02-29");
  assert !IsRealDateStr("1900-02-29");
  assert IsRealDateStr("2000-02-29");
  assert !IsRealDateStr("0000-01-01");
  assert !IsRealDateStr("2026-13-01");
}
lemma PinsCalendarDayNum()
{
  reveal IsDateFormat, ParseYMD, IsLeap, DaysBeforeYear, DaysBeforeMonth,
    DayNumOfYMD, DayNumOfDateStr, YMDOfDayNum, IsDigit, DigitVal;
  assert DayNumOfDateStr("0001-01-01") == 0;
  assert DayNumOfDateStr("0001-01-02") == 1;
  assert DayNumOfDateStr("2026-01-05") - DayNumOfDateStr("2026-01-01") == 4;
  assert DayNumOfDateStr("2025-01-01") - DayNumOfDateStr("2024-01-01") == 366;
  assert DayNumOfDateStr("2026-01-01") - DayNumOfDateStr("2025-01-01") == 365;
  assert YMDOfDayNum(0) == YMD(1, 1, 1);
  assert YMDOfDayNum(DayNumOfDateStr("2026-08-08")) == YMD(2026, 8, 8);
  assert YMDOfDayNum(-1) == YMD(0, 12, 31);
}
lemma PinsCalendar2()
{
  reveal IsDateFormat, IsDateVal, ParseYMD, IsLeap, DaysInMonth,
    IsRealDateStr, DaysBeforeYear, DaysBeforeMonth, DayNumOfYMD,
    DayNumOfDateStr, YMDOfDayNum, FormatDayNum, DowOfDayNum,
    IsWeekendChecked, NextCheckedStr, RolledDayValue, IsDigit, DigitVal,
    IntToString, PadLeft;
  assert NextCheckedStr("+010000-01", 9999999) == "+010000-01";
  assert RolledDayValue("+010000-01", 9999999) ==
    DayNumOfDateStr("9999-12-31") + 1;
  assert FormatDayNum(0) == "0001-01-01";
  assert FormatDayNum(-1) == "0000-12-31";
  assert DowOfDayNum(0) == 1;
  assert IsWeekendChecked("2026-08-08", DayNumOfDateStr("2026-08-08"));
  assert !IsWeekendChecked("2026-08-10", DayNumOfDateStr("2026-08-10"));
  assert IsWeekendChecked("+010000-01", DayNumOfDateStr("9999-12-31") + 1);
}
lemma PinsCoveredAndError()
{
  reveal Covered, AsciiVal, AsciiVals, AsciiPairs, AsciiStr, DateValReal,
    AllDateValsReal, AllRecordDatesReal, HolidayItems, RecordItems,
    ErrorOf, HolidayScanErr, RecordScanErr, ThrDeclared, IsDateVal,
    IsDateFormat, IsRealDateStr, ParseYMD, IsLeap, DaysInMonth, IsDigit,
    DigitVal, FieldOf, Lookup, TakeVals, SOfErr, SOf, SOfStr, StringOf,
    JoinVals, TrimJs, TrimLeft, TrimRight, IsJsWs, NumberOf;
  var good := PpIn(Str("2026-01-05"), Missing, Missing,
    Arr([Obj([Pair("date", Str("2026-01-06")),
              Pair("action", Str("File"))])]));
  assert AsciiStr("5");
  assert AsciiStr("01-05");
  assert AsciiStr("2026-01-05");
  assert IsRealDateStr("2026-01-05");
  assert IsRealDateStr("2026-01-06");
  assert Covered(good);
  assert ErrorOf(good) == "";
  var badDate := PpIn(Str("2026-02-30"), Missing, Missing, Missing);
  assert IsDateVal(Str("2026-02-30"));
  assert !IsRealDateStr("2026-02-30");
  assert !Covered(badDate);
  var symThr := PpIn(Str("2026-01-05"), Sym("x"), Missing, Missing);
  assert ErrorOf(symThr) ==
    "Cannot convert a Symbol value to a number";
  var symArr := PpIn(Str("2026-01-05"), Missing, Missing,
    Arr([Obj([Pair("date", Str("2026-01-06")),
              Pair("action", Arr([Sym("x")]))])]));
  assert ErrorOf(symArr) ==
    "Cannot convert a Symbol value to a string";
}

// Example lemmas. Small year-1 dates keep the concrete arithmetic light:
// 0001-01-01 was a Monday, so 0001-01-06 was a Saturday.
lemma ExampleWeekendHolidayRoll()
{
  reveal RollSpec, IsWeekendChecked, IsDateFormat, IsDigit, DowOfDayNum,
    ContainsStr, FormatDayNum, YMDOfDayNum, IntToString, PadLeft,
    NextCheckedStr, RolledDayValue, DayNumOfDateStr, ParseYMD,
    DayNumOfYMD, DaysBeforeYear, DaysBeforeMonth, IsLeap, DigitVal;
  var r := RollSpec(5, "0001-01-06", 400, ["0001-01-08"], true, 1);
  assert r.rolled_date == "0001-01-09";
  assert r.rolled_day == 8;
  assert |r.steps| == 4;
  assert r.steps[0].is_weekend && r.steps[0].rolled;
  assert r.steps[2].is_holiday && r.steps[2].rolled;
  assert !r.steps[3].rolled;
  var back := RollSpec(5, "0001-01-06", 400, [], true, -1);
  assert back.rolled_date == "0001-01-05";
}
lemma ExampleBands()
{
  var items := [Obj([Pair("date", Str("0001-01-01")),
                     Pair("action", Str(" File "))]),
                Obj([Pair("date", Str("0001-01-03")),
                     Pair("action", Str("file"))])];
  reveal ProcessSpec, RollSpec, AddSeenSpec, ConflictsSpec, FieldOf,
    Lookup, SOf, SOfStr, StringOf, JoinVals, TrimJs, TrimLeft, TrimRight,
    IsJsWs, LowerAscii, LowerChar, IsDateVal, IsDateFormat, IsDigit,
    DigitVal, ParseYMD, DayNumOfDateStr, DayNumOfYMD, DaysBeforeYear,
    DaysBeforeMonth, IsLeap, IsWeekendChecked, DowOfDayNum, ContainsStr,
    FormatDayNum, YMDOfDayNum, IntToString, PadLeft, NextCheckedStr,
    RolledDayValue, DistinctSorted,
    DedupeStrs, SortStrings, InsertStr, StrCmp, SortConflicts,
    InsertConflict;
  var proc := ProcessSpec(items, 0, 0, 1, [], false, 1, [], [], []);
  assert |proc.records| == 2;
  assert proc.records[0].status == "DUE_SOON";
  assert proc.records[0].days_remaining == OIVal(0);
  assert proc.records[1].status == "SCHEDULED";
  assert proc.records[1].days_remaining == OIVal(2);
}
lemma ExampleAsOfMissingAndSymbolThrow()
{
  var pp := PpIn(Missing, Missing, Missing, Missing);
  var o := OutSpec(pp);
  reveal OutSpec, ErrorOf, HolidayScanErr, RecordScanErr, ThrDeclared,
    HolidayItems, RecordItems, FieldOf, Lookup, SOf, SOfStr, SOfErr,
    StringOf, JoinVals, TrimJs, TrimLeft, TrimRight, IsJsWs, IsDateVal,
    IsDateFormat, IsDigit, ScopeNote, ClauseNote, NotLegalNote;
  assert ErrorOf(pp) == "";
  assert !IsDateVal(Missing);
  assert o.Out?;
  assert o.execution_state == "did_not_run";
  assert o.reason == OSStr("as_of_date_not_declared");
  assert o.compliance_flags == ["DOCKET_AS_OF_DATE_NOT_DECLARED"];
  var pp2 := PpIn(Str("2026-01-05"), Sym("x"), Missing, Missing);
  var o2 := OutSpec(pp2);
  reveal NumberOf, ThrDeclared, IsDateVal, IsDateFormat, IsDigit,
    DigitVal;
  assert ErrorOf(pp2) ==
    "Cannot convert a Symbol value to a number";
  assert o2.Out?;
  assert o2.error ==
    OSStr("Cannot convert a Symbol value to a number");
}
lemma PinsNotes()
{
  reveal ScopeNote, ClauseNote, NotLegalNote;
  assert ScopeNote() == "Recomputes bands and roll derivations over a caller-declared snapshot of deadline records at one as-of moment. Does not source, generate, or independently verify a deadline; every record and the as-of date are caller-declared inputs. Not a calendaring system of record and not a reminder or scheduling service.";
  assert ClauseNote() == "FRCP 6(a)(1)(C) (computing time: if the last day is a Saturday, Sunday, or legal holiday, the period continues to run until the next day that is not one) is cited here as a dated, structural EXAMPLE of what a roll rule looks like. This kernel does not encode FRCP 6 or any jurisdiction’s current computation-of-time rule -- roll_weekends, roll_direction, and holiday_dates are declared inputs every time.";
  assert NotLegalNote() == "Not legal advice. Not a calendaring system of record. Does not send reminders or perform scheduling.";
}
method ExampleOutside()
{
  var pp := PpIn(Str("2026-02-30"), Missing, Missing, Missing);
  reveal Covered, AsciiVal, AsciiStr, DateValReal, IsDateVal,
    IsDateFormat, IsRealDateStr, ParseYMD, IsLeap, DaysInMonth, IsDigit,
    DigitVal, HolidayItems, RecordItems, FieldOf, Lookup,
    AllDateValsReal, AllRecordDatesReal;
  assert !Covered(pp);
  var o := TwinCompute(pp);
  assert o.Outside?;
}
