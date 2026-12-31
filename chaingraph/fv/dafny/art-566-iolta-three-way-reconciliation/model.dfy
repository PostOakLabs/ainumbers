// Target: art-566-iolta-three-way-reconciliation
// Model of compute(pp).output_payload over exact integers. Strings are seq<char>,
// counts and minor units are int, booleans are bool. NO float types anywhere.
//
// The driver only tags JSON values (undefined, null, bool, number with its
// safe-integer flag, string, array, object) and reads named fields; every
// fallback, default, trim, date check, numeric-string conversion, sorting,
// rounding-free day count, finding, verdict and message is decided here.
//
// JS number strings are parsed by ParseNumStr (decimal with optional sign,
// fraction and exponent; 0x/0X hex; 0b/0B binary; 0o/0O octal). JS dates are
// modelled as YYYY-MM-DD regex shape plus proleptic Gregorian day numbers with
// JS day rollover (day 01..31, month 01..12, otherwise NaN). NaN ages serialize
// as null and fall in the "90+" bucket, exactly as Math.round(NaN) does.

const SCOPE_NOTE: string := "Performs arithmetic only over caller-declared bank, trust-ledger, and per-client-ledger balances plus caller-declared outstanding items. Does not source, derive, or independently verify any balance and does not determine which bank lines are outstanding."
const CLAUSE_NOTE: string := "ABA Model Rule 1.15 (Safekeeping Property) requires complete trust-fund records and reconciliation of those records. State record-keeping requirements govern the specifics and are not restated here (e.g. California Rule of Professional Conduct 1.15 / trust accounting rules effective 2018-11-01; New York Rule 1.15, 22 NYCRR Part 1200, as amended; Texas Disciplinary Rule 1.14) -- confirm the current rule text for the applicable jurisdiction."

const MAX_CLIENTS: int := 60
const MAX_OUTSTANDING: int := 200
const MAX_ENTRIES: int := 500
const MAX_SAFE: int := 9007199254740991

// ---- input tags -----------------------------------------------------------

datatype JVal =
  | JUndef
  | JNull
  | JBool(b: bool)
  | JNum(safeInt: bool, i: int, lex: seq<char>)
  | JStr(s: seq<char>)
  | JArr(items: seq<JVal>)
  | JObj

datatype EntryIn = EntryIn(date: JVal, amount_minor: JVal, description: JVal)
datatype ClientIn = ClientIn(
  client_id: JVal,
  ending_balance_minor: JVal,
  as_of: JVal,
  entries_is_arr: bool,
  entries: seq<EntryIn>
)
datatype OutItemIn = OutItemIn(typ: JVal, date: JVal, amount_minor: JVal, description: JVal)
datatype PIn = PIn(
  tolerance: JVal,
  sp_start_date: JVal,
  sp_end_date: JVal,
  bank_ending_balance_minor: JVal,
  bank_statement_date: JVal,
  trust_ending_balance_minor: JVal,
  trust_as_of: JVal,
  clients_is_arr: bool,
  clients: seq<ClientIn>,
  outstanding_is_arr: bool,
  outstanding: seq<OutItemIn>
)

// ---- output datatypes -----------------------------------------------------

datatype Sup = SupNull | SupStr(s: seq<char>) | SupInt(n: int) | SupRaw(lex: seq<char>)

datatype OptStr = NoStr | JustStr(s: seq<char>)
datatype OptInt = NoInt | JustInt(n: int)
datatype OptBool = NoBool | JustBool(b: bool)

datatype Decision = Decision(gate_policy: seq<char>, execution_state: seq<char>, reason: OptStr)
datatype Period = Period(start_date: seq<char>, end_date: seq<char>)
datatype OptPeriod = NoPeriod | SomePeriod(p: Period)
datatype ThreeWay = ThreeWay(
  bank_ending_balance_minor: int,
  deposits_in_transit_total_minor: int,
  uncleared_checks_total_minor: int,
  adjusted_bank_balance_minor: int,
  trust_ledger_ending_balance_minor: int,
  client_ledger_total_minor: int,
  bank_vs_trust_minor: int,
  trust_vs_clients_minor: int,
  bank_vs_clients_minor: int,
  equality_holds: bool
)
datatype OptThree = NoThree | SomeThree(t: ThreeWay)
datatype ClientOut = ClientOut(
  client_id: seq<char>,
  ending_balance_minor: int,
  as_of: seq<char>,
  opening_balance_minor: int,
  low_point_minor: int,
  low_point_date: OptStr,
  entry_count: int
)
datatype LedgersOut = NoLedgers | HasLedgers(xs: seq<ClientOut>)
datatype NegFinding = NegFinding(client_id: seq<char>, low_point_minor: int, low_point_date: OptStr)
datatype AgeOut = AgeNull | AgeInt(n: int) | AgeNaN
datatype OutItem = OutItem(
  typ: seq<char>,
  date: seq<char>,
  amount_minor: int,
  description: seq<char>,
  age_days: AgeOut,
  age_bucket: OptStr
)
datatype Summary = Summary(
  deposits_in_transit_total_minor: int,
  uncleared_checks_total_minor: int,
  item_count: int,
  aged_over_90_count: int,
  aged_61_to_90_count: int
)
datatype OptSummary = NoSummary | SomeSummary(sm: Summary)
datatype Mismatch = Mismatch(wher: seq<char>, expected: seq<char>, supplied: seq<char>)
datatype Finding = Finding(code: seq<char>, severity: seq<char>, message: seq<char>, client_id: OptStr)
datatype Rejection = Rejection(wher: seq<char>, reason: seq<char>, supplied: Sup)
datatype Out = Out(
  decision: Decision,
  verdict: seq<char>,
  statement_period: OptPeriod,
  reconciliation_tolerance_minor: OptInt,
  three_way: OptThree,
  client_count: int,
  client_ledgers: LedgersOut,
  negative_balance_findings: seq<NegFinding>,
  outstanding_items: seq<OutItem>,
  outstanding_summary: OptSummary,
  period_boundary_consistent: OptBool,
  period_boundary_mismatches: seq<Mismatch>,
  findings: seq<Finding>,
  rejected_inputs: seq<Rejection>,
  scope_note: seq<char>,
  clause_note: seq<char>
)

// ---- option helpers -------------------------------------------------------

function IsNoStr(o: OptStr): bool { match o case NoStr => true case JustStr(_) => false }
function IsJustStr(o: OptStr): bool { match o case NoStr => false case JustStr(_) => true }
function StrVal(o: OptStr): seq<char> { match o case NoStr => "" case JustStr(s) => s }
function IsNoInt(o: OptInt): bool { match o case NoInt => true case JustInt(_) => false }
function IntVal(o: OptInt): int { match o case NoInt => 0 case JustInt(n) => n }

// ---- character and string helpers -----------------------------------------

function IsDigit(c: char): bool { '0' <= c <= '9' }
function IsWs(c: char): bool {
  c == ' ' || c == '\t' || c == '\n' || c == '\r' ||
  (c as int) == 11 || (c as int) == 12 || (c as int) == 160 || (c as int) == 5760 ||
  (8192 <= (c as int) <= 8202) || (c as int) == 8232 || (c as int) == 8233 ||
  (c as int) == 8239 || (c as int) == 8287 || (c as int) == 12288 || (c as int) == 65279
}

function DigitVal(c: char): int {
  if c == '0' then 0 else if c == '1' then 1 else if c == '2' then 2 else if c == '3' then 3
  else if c == '4' then 4 else if c == '5' then 5 else if c == '6' then 6 else if c == '7' then 7
  else if c == '8' then 8 else if c == '9' then 9 else 0
}

function DigitChar(n: int): char {
  if n == 0 then '0' else if n == 1 then '1' else if n == 2 then '2' else if n == 3 then '3'
  else if n == 4 then '4' else if n == 5 then '5' else if n == 6 then '6' else if n == 7 then '7'
  else if n == 8 then '8' else '9'
}

function NatToStr(n: int): seq<char>
  requires n >= 0
  decreases n
{
  if n < 10 then [DigitChar(n)] else NatToStr(n / 10) + [DigitChar(n % 10)]
}

function IntToStr(n: int): seq<char> {
  if n < 0 then "-" + NatToStr(-n) else NatToStr(n)
}

function TrimLeft(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsWs(s[0]) then TrimLeft(s[1..]) else s
}

function TrimRight(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsWs(s[|s| - 1]) then TrimRight(s[..|s| - 1]) else s
}

function Trim(s: seq<char>): seq<char> { TrimRight(TrimLeft(s)) }

function StrLt(a: seq<char>, b: seq<char>): bool
  decreases |a| + |b|
{
  if |a| == 0 then |b| > 0
  else if |b| == 0 then false
  else if a[0] < b[0] then true
  else if a[0] > b[0] then false
  else StrLt(a[1..], b[1..])
}

function StrLe(a: seq<char>, b: seq<char>): bool { !StrLt(b, a) }

function AbsInt(n: int): int { if n < 0 then -n else n }

function AllDigitsFrom(s: seq<char>, i: int): bool
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i == |s| then true else IsDigit(s[i]) && AllDigitsFrom(s, i + 1)
}

function AllDigits(s: seq<char>): bool { AllDigitsFrom(s, 0) }

function DigitsValFrom(s: seq<char>, i: int, acc: int): int
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i == |s| then acc else DigitsValFrom(s, i + 1, acc * 10 + DigitVal(s[i]))
}

function DigitsVal(s: seq<char>): int { DigitsValFrom(s, 0, 0) }

// ---- JS String(value).trim() ---------------------------------------------

function JoinArr(items: seq<JVal>, i: int, acc: seq<char>): seq<char>
  requires 0 <= i <= |items|
  decreases items, |items| - i
{
  if i == |items| then acc
  else JoinArr(items, i + 1, if i == 0 then JsStr(items[i]) else acc + "," + JsStr(items[i]))
}

function JsStr(v: JVal): seq<char>
  decreases v
{
  match v
  case JUndef => ""
  case JNull => ""
  case JBool(b) => if b then "true" else "false"
  case JNum(safeInt, i, lex) => if safeInt then IntToStr(i) else lex
  case JStr(s) => s
  case JArr(items) => JoinArr(items, 0, "")
  case JObj => "[object Object]"
}

function S(v: JVal): seq<char> { Trim(JsStr(v)) }

function IsUndef(v: JVal): bool { match v case JUndef => true case _ => false }

function SuppliedNullIfUndef(v: JVal): Sup {
  match v
  case JUndef => SupNull
  case _ => SupStr(S(v))
}

function SuppliedNumOrS(v: JVal): Sup {
  match v
  case JNum(true, i, _) => SupInt(i)
  case JNum(false, _, lex) => SupRaw(lex)
  case _ => SupStr(S(v))
}

// ---- JS Number(string) to safe integer ------------------------------------

function RadixDigitVal(c: char, base: int): int {
  if IsDigit(c) then
    if DigitVal(c) < base then DigitVal(c) else -1
  else if base == 16 && 'a' <= c <= 'f' then (c as int - 'a' as int) + 10
  else if base == 16 && 'A' <= c <= 'F' then (c as int - 'A' as int) + 10
  else -1
}

function ParseRadixAcc(s: seq<char>, i: int, base: int, acc: int): int
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i == |s| then acc
  else
    var d := RadixDigitVal(s[i], base);
    if d < 0 then -1
    else
      var nv := acc * base + d;
      if nv > MAX_SAFE then -1 else ParseRadixAcc(s, i + 1, base, nv)
}

function WrapRadix(n: int): OptInt { if n < 0 then NoInt else JustInt(n) }

function Pow10(n: int): int
  requires n >= 0
  ensures Pow10(n) > 0
  decreases n
{
  if n == 0 then 1 else 10 * Pow10(n - 1)
}

function FindExp(s: seq<char>, i: int): int
  requires 0 <= i <= |s|
  ensures -1 <= FindExp(s, i) < |s|
  decreases |s| - i
{
  if i == |s| then -1
  else if s[i] == 'e' || s[i] == 'E' then i
  else FindExp(s, i + 1)
}

// -1 on invalid digits; value capped at 1001 once it exceeds 1000.
function ScanExpDigits(s: seq<char>, i: int, acc: int): int
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i == |s| then acc
  else if !IsDigit(s[i]) then -1
  else ScanExpDigits(s, i + 1, if acc > 1000 then 1001 else acc * 10 + DigitVal(s[i]))
}

function ParseExpPart(s: seq<char>): OptInt {
  if |s| == 0 then NoInt
  else if s[0] == '+' then
    (if |s| == 1 then NoInt else WrapExp(ScanExpDigits(s[1..], 0, 0), 1))
  else if s[0] == '-' then
    (if |s| == 1 then NoInt else WrapExp(ScanExpDigits(s[1..], 0, 0), -1))
  else WrapExp(ScanExpDigits(s, 0, 0), 1)
}

function WrapExp(n: int, sign: int): OptInt {
  if n < 0 then NoInt else JustInt(sign * n)
}

datatype Mant = BadMant | OkMant(val: int, frac: int)

function ScanMant(s: seq<char>, i: int, any: bool, seenDot: bool, val: int, frac: int): Mant
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i == |s| then (if any then OkMant(val, frac) else BadMant)
  else
    var c := s[i];
    if IsDigit(c) then
      if seenDot then ScanMant(s, i + 1, true, true, val * 10 + DigitVal(c), frac + 1)
      else ScanMant(s, i + 1, true, false, val * 10 + DigitVal(c), frac)
    else if c == '.' && !seenDot then ScanMant(s, i + 1, any, true, val, frac)
    else BadMant
}

function ParseDecimalUnsigned(t: seq<char>, neg: bool): OptInt {
  var ei := FindExp(t, 0);
  var mant := if ei < 0 then t else t[..ei];
  var eo := if ei < 0 then JustInt(0) else ParseExpPart(t[ei + 1..]);
  match eo
  case NoInt => NoInt
  case JustInt(e) =>
    match ScanMant(mant, 0, false, false, 0, 0)
    case BadMant => NoInt
    case OkMant(val, frac) =>
      var k := e - frac;
      if val == 0 then JustInt(0)
      else if k >= 0 then
        if k > 20 then NoInt
        else
          var mag := val * Pow10(k);
          if mag > MAX_SAFE then NoInt else JustInt(if neg then -mag else mag)
      else
        var d := -k;
        if d > 400 then NoInt
        else
          var p := Pow10(d);
          if val % p != 0 then NoInt
          else
            var mag := val / p;
            if mag > MAX_SAFE then NoInt else JustInt(if neg then -mag else mag)
}

function ParseDecimalSigned(s: seq<char>): OptInt {
  if |s| == 0 then NoInt
  else if s[0] == '+' then ParseDecimalUnsigned(s[1..], false)
  else if s[0] == '-' then ParseDecimalUnsigned(s[1..], true)
  else ParseDecimalUnsigned(s, false)
}

function ParseNumStr(t: seq<char>): OptInt {
  if |t| == 0 then NoInt
  else if |t| >= 2 && t[0] == '0' && (t[1] == 'x' || t[1] == 'X') then
    (if |t| == 2 then NoInt else WrapRadix(ParseRadixAcc(t[2..], 0, 16, 0)))
  else if |t| >= 2 && t[0] == '0' && (t[1] == 'b' || t[1] == 'B') then
    (if |t| == 2 then NoInt else WrapRadix(ParseRadixAcc(t[2..], 0, 2, 0)))
  else if |t| >= 2 && t[0] == '0' && (t[1] == 'o' || t[1] == 'O') then
    (if |t| == 2 then NoInt else WrapRadix(ParseRadixAcc(t[2..], 0, 8, 0)))
  else if t == "Infinity" || t == "+Infinity" || t == "-Infinity" then NoInt
  else ParseDecimalSigned(t)
}

function MinorInt(v: JVal): OptInt {
  match v
  case JNum(true, i, _) => JustInt(i)
  case JNum(false, _, _) => NoInt
  case JStr(s) =>
    var t := Trim(s);
    if |t| == 0 then NoInt else ParseNumStr(t)
  case _ => NoInt
}

function TolDeclared(inp: PIn): bool {
  match inp.tolerance
  case JUndef => false
  case JNull => false
  case JStr(s) => |s| > 0
  case _ => true
}

function TolValid(inp: PIn): bool {
  var t := MinorInt(inp.tolerance);
  !IsNoInt(t) && IntVal(t) >= 0
}

// ---- dates ----------------------------------------------------------------

function IsDateStr(s: seq<char>): bool {
  |s| == 10 && IsDigit(s[0]) && IsDigit(s[1]) && IsDigit(s[2]) && IsDigit(s[3]) && s[4] == '-' &&
  IsDigit(s[5]) && IsDigit(s[6]) && s[7] == '-' && IsDigit(s[8]) && IsDigit(s[9])
}

function DateStrOf(v: JVal): OptStr {
  match v
  case JStr(s) => if IsDateStr(s) then JustStr(s) else NoStr
  case _ => NoStr
}

function DateYear(s: seq<char>): int
  requires IsDateStr(s)
{
  DigitVal(s[0]) * 1000 + DigitVal(s[1]) * 100 + DigitVal(s[2]) * 10 + DigitVal(s[3])
}
function DateMonth(s: seq<char>): int
  requires IsDateStr(s)
{
  DigitVal(s[5]) * 10 + DigitVal(s[6])
}
function DateDay(s: seq<char>): int
  requires IsDateStr(s)
{
  DigitVal(s[8]) * 10 + DigitVal(s[9])
}

function DaysFromCivil(y0: int, m: int, d: int): int {
  var y := if m <= 2 then y0 - 1 else y0;
  var era := (if y >= 0 then y else y - 399) / 400;
  var yoe := y - era * 400;
  var mp := if m > 2 then m - 3 else m + 9;
  var doy := (153 * mp + 2) / 5 + d - 1;
  var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy;
  era * 146097 + doe - 719468
}

// Date.parse(s + "T00:00:00Z") / 86400000 for a regex-valid date string.
// Invalid month/day gives NoInt (JS NaN). Day 01..31 rolls over as in JS Date.
function DayNumOfDate(s: seq<char>): OptInt {
  if !IsDateStr(s) then NoInt
  else
    var m := DateMonth(s);
    var d := DateDay(s);
    if m < 1 || m > 12 || d < 1 || d > 31 then NoInt
    else JustInt(DaysFromCivil(DateYear(s), m, 1) + d - 1)
}

function DayDiffOpt(fromDate: seq<char>, toDate: seq<char>): OptInt {
  var a := DayNumOfDate(fromDate);
  var b := DayNumOfDate(toDate);
  match a
  case NoInt => NoInt
  case JustInt(da) =>
    match b
    case NoInt => NoInt
    case JustInt(db) => JustInt(db - da)
}

function AgeBucketOf(days: int): seq<char> {
  if days < 0 then "future_dated"
  else if days <= 30 then "0-30"
  else if days <= 60 then "31-60"
  else if days <= 90 then "61-90"
  else "90+"
}

function BucketFromOpt(age: OptInt): seq<char> {
  match age
  case NoInt => "90+"
  case JustInt(d) => AgeBucketOf(d)
}

function AgeFromDiff(age: OptInt): AgeOut {
  match age
  case NoInt => AgeNaN
  case JustInt(d) => AgeInt(d)
}

// ---- period and bank/trust validation -------------------------------------

datatype PeriodRes = PeriodRes(start: OptStr, end: OptStr, valid: bool, period: OptPeriod, rejects: seq<Rejection>)

function PeriodResult(inp: PIn): PeriodRes {
  var so := DateStrOf(inp.sp_start_date);
  var eo := DateStrOf(inp.sp_end_date);
  var r1 := if IsNoStr(so) then [Rejection("statement_period.start_date", "absent or not YYYY-MM-DD", SuppliedNullIfUndef(inp.sp_start_date))] else [];
  var r2 := if IsNoStr(eo) then [Rejection("statement_period.end_date", "absent or not YYYY-MM-DD", SuppliedNullIfUndef(inp.sp_end_date))] else [];
  var startStr := StrVal(so);
  var endStr := StrVal(eo);
  var both := IsJustStr(so) && IsJustStr(eo);
  var after := both && StrLt(endStr, startStr);
  var r3 := if after then [Rejection("statement_period", "start_date is after end_date", SupStr(startStr + ".." + endStr))] else [];
  var valid := both && !StrLt(endStr, startStr);
  var per := if valid then SomePeriod(Period(startStr, endStr)) else NoPeriod;
  PeriodRes(so, eo, valid, per, r1 + r2 + r3)
}

datatype LegRes = LegRes(ending: OptInt, date: OptStr, rejects: seq<Rejection>)

function BankResult(inp: PIn): LegRes {
  var e := MinorInt(inp.bank_ending_balance_minor);
  var d := DateStrOf(inp.bank_statement_date);
  var r1 := if IsNoInt(e) then [Rejection("bank.ending_balance_minor", "absent or not an integer number of minor units", SupNull)] else [];
  var r2 := if IsNoStr(d) then [Rejection("bank.statement_date", "absent or not YYYY-MM-DD", SuppliedNullIfUndef(inp.bank_statement_date))] else [];
  LegRes(e, d, r1 + r2)
}

function TrustResult(inp: PIn): LegRes {
  var e := MinorInt(inp.trust_ending_balance_minor);
  var d := DateStrOf(inp.trust_as_of);
  var r1 := if IsNoInt(e) then [Rejection("trust_ledger.ending_balance_minor", "absent or not an integer number of minor units", SupNull)] else [];
  var r2 := if IsNoStr(d) then [Rejection("trust_ledger.as_of", "absent or not YYYY-MM-DD", SuppliedNullIfUndef(inp.trust_as_of))] else [];
  LegRes(e, d, r1 + r2)
}

// ---- per-client processing ------------------------------------------------

datatype Entry = Entry(date: seq<char>, amount_minor: int, description: seq<char>)

function TakeEntries(es: seq<EntryIn>, n: int): seq<EntryIn>
  requires n >= 0
{
  if |es| <= n then es else es[..n]
}

function TakeOut(es: seq<OutItemIn>, n: int): seq<OutItemIn>
  requires n >= 0
{
  if |es| <= n then es else es[..n]
}

datatype EntAcc = EntAcc(entries: seq<Entry>, rejected: seq<Rejection>)

function ProcessEntries(es: seq<EntryIn>, i: int, ci: int, cid: seq<char>): EntAcc
  requires 0 <= i <= |es|
  decreases |es| - i
{
  if i == |es| then EntAcc([], [])
  else
    var e := es[i];
    var d := DateStrOf(e.date);
    var a := MinorInt(e.amount_minor);
    var rest := ProcessEntries(es, i + 1, ci, cid);
    if IsNoStr(d) || IsNoInt(a) then
      var r := Rejection("client_ledgers[" + IntToStr(ci) + "].entries[" + IntToStr(i) + "]", "date must be YYYY-MM-DD and amount_minor an integer number of minor units", SupStr(cid));
      EntAcc(rest.entries, [r] + rest.rejected)
    else
      EntAcc([Entry(StrVal(d), IntVal(a), S(e.description))] + rest.entries, rest.rejected)
}

function InsertEntry(e: Entry, r: seq<Entry>): seq<Entry>
  decreases |r|
{
  if |r| == 0 then [e]
  else if StrLt(r[0].date, e.date) then [r[0]] + InsertEntry(e, r[1..])
  else [e] + r
}

function SortEntries(es: seq<Entry>): seq<Entry>
  decreases |es|
{
  if |es| == 0 then []
  else InsertEntry(es[0], SortEntries(es[1..]))
}

function SumAmounts(es: seq<Entry>): int
  decreases |es|
{
  if |es| == 0 then 0 else es[0].amount_minor + SumAmounts(es[1..])
}

datatype MinRun = MinRun(running: int, low: int, lowDate: OptStr)

function RunEntries(es: seq<Entry>, i: int, running: int, low: int, lowDate: OptStr): MinRun
  requires 0 <= i <= |es|
  decreases |es| - i
{
  if i == |es| then MinRun(running, low, lowDate)
  else
    var nr := running + es[i].amount_minor;
    if nr < low then RunEntries(es, i + 1, nr, nr, JustStr(es[i].date))
    else RunEntries(es, i + 1, nr, low, lowDate)
}

function InSeen(seen: seq<seq<char>>, id: seq<char>): bool
  decreases |seen|
{
  if |seen| == 0 then false
  else if seen[0] == id then true
  else InSeen(seen[1..], id)
}

datatype ClientAcc = ClientAcc(
  accepted: seq<ClientOut>,
  negatives: seq<NegFinding>,
  rejected: seq<Rejection>,
  total: int,
  seen: seq<seq<char>>
)

function AddRej(acc: ClientAcc, r: Rejection): ClientAcc {
  ClientAcc(acc.accepted, acc.negatives, acc.rejected + [r], acc.total, acc.seen)
}

function ProcessClients(clients: seq<ClientIn>, i: int, acc: ClientAcc, startDate: OptStr): ClientAcc
  requires 0 <= i <= |clients|
  decreases |clients| - i
{
  if i == |clients| || |acc.accepted| >= MAX_CLIENTS then acc
  else
    var row := clients[i];
    var cid := S(row.client_id);
    var endOpt := MinorInt(row.ending_balance_minor);
    var asOfOpt := DateStrOf(row.as_of);
    if cid == "" then
      ProcessClients(clients, i + 1, AddRej(acc, Rejection("client_ledgers[" + IntToStr(i) + "].client_id", "absent", SupNull)), startDate)
    else if InSeen(acc.seen, cid) then
      ProcessClients(clients, i + 1, AddRej(acc, Rejection("client_ledgers[" + IntToStr(i) + "].client_id", "duplicate client_id", SupStr(cid))), startDate)
    else if IsNoInt(endOpt) then
      ProcessClients(clients, i + 1, AddRej(acc, Rejection("client_ledgers[" + IntToStr(i) + "].ending_balance_minor", "absent or not an integer number of minor units", SupStr(cid))), startDate)
    else if IsNoStr(asOfOpt) then
      ProcessClients(clients, i + 1, AddRej(acc, Rejection("client_ledgers[" + IntToStr(i) + "].as_of", "absent or not YYYY-MM-DD", SupStr(cid))), startDate)
    else
      var entriesIn := if row.entries_is_arr then TakeEntries(row.entries, MAX_ENTRIES) else [];
      var ea := ProcessEntries(entriesIn, 0, i, cid);
      var sorted := SortEntries(ea.entries);
      var activity := SumAmounts(sorted);
      var ending := IntVal(endOpt);
      var opening := ending - activity;
      var mr := RunEntries(sorted, 0, opening, opening, startDate);
      var neg := if mr.low < 0 then [NegFinding(cid, mr.low, mr.lowDate)] else [];
      var co := ClientOut(cid, ending, StrVal(asOfOpt), opening, mr.low, mr.lowDate, |sorted|);
      var acc2 := ClientAcc(acc.accepted + [co], acc.negatives + neg, acc.rejected + ea.rejected, acc.total + ending, acc.seen + [cid]);
      ProcessClients(clients, i + 1, acc2, startDate)
}

// ---- outstanding items ----------------------------------------------------

function OutType(v: JVal): OptStr {
  match v
  case JStr(s) => if s == "deposit_in_transit" || s == "uncleared_check" then JustStr(s) else NoStr
  case _ => NoStr
}

datatype OutAcc = OutAcc(items: seq<OutItem>, rejected: seq<Rejection>, dep: int, chk: int)

function ProcessOutstanding(rows: seq<OutItemIn>, i: int, acc: OutAcc, periodValid: bool, endDate: seq<char>): OutAcc
  requires 0 <= i <= |rows|
  decreases |rows| - i
{
  if i == |rows| then acc
  else
    var row := rows[i];
    var ty := OutType(row.typ);
    var dt := DateStrOf(row.date);
    var am := MinorInt(row.amount_minor);
    if IsNoStr(ty) || IsNoStr(dt) || IsNoInt(am) || IntVal(am) <= 0 then
      var sup := if IsUndef(row.typ) then SupNull else SupStr(S(row.typ));
      var r := Rejection("outstanding_items[" + IntToStr(i) + "]", "type must be deposit_in_transit/uncleared_check, date YYYY-MM-DD, amount_minor a positive integer", sup);
      ProcessOutstanding(rows, i + 1, OutAcc(acc.items, acc.rejected + [r], acc.dep, acc.chk), periodValid, endDate)
    else
      var amt := IntVal(am);
      var dateStr := StrVal(dt);
      var typeStr := StrVal(ty);
      var ageOpt := if periodValid then DayDiffOpt(dateStr, endDate) else NoInt;
      var bucket := if periodValid then JustStr(BucketFromOpt(ageOpt)) else NoStr;
      var ageOut := if periodValid then AgeFromDiff(ageOpt) else AgeNull;
      var item := OutItem(typeStr, dateStr, amt, S(row.description), ageOut, bucket);
      var dep2 := if typeStr == "deposit_in_transit" then acc.dep + amt else acc.dep;
      var chk2 := if typeStr == "deposit_in_transit" then acc.chk else acc.chk + amt;
      ProcessOutstanding(rows, i + 1, OutAcc(acc.items + [item], acc.rejected, dep2, chk2), periodValid, endDate)
}

// ---- result assembly ------------------------------------------------------

function ClientMismatches(xs: seq<ClientOut>, endDate: seq<char>): seq<Mismatch>
  decreases |xs|
{
  if |xs| == 0 then []
  else
    (if xs[0].as_of != endDate then [Mismatch("client_ledgers[" + xs[0].client_id + "].as_of", endDate, xs[0].as_of)] else []) +
    ClientMismatches(xs[1..], endDate)
}

function CountBucket(xs: seq<OutItem>, b: seq<char>): int
  decreases |xs|
{
  if |xs| == 0 then 0
  else (if IsJustStr(xs[0].age_bucket) && StrVal(xs[0].age_bucket) == b then 1 else 0) + CountBucket(xs[1..], b)
}

function NegFindingsToFindings(xs: seq<NegFinding>): seq<Finding>
  decreases |xs|
{
  if |xs| == 0 then []
  else
    [Finding("CLIENT_LEDGER_WENT_NEGATIVE", "high",
      "Client " + xs[0].client_id + " ledger reached " + IntToStr(xs[0].low_point_minor) + " minor units on " + StrVal(xs[0].low_point_date) + ".",
      JustStr(xs[0].client_id))] + NegFindingsToFindings(xs[1..])
}

function AnyHigh(xs: seq<Finding>): bool
  decreases |xs|
{
  if |xs| == 0 then false else xs[0].severity == "high" || AnyHigh(xs[1..])
}

function EmptyAbsent(): Out {
  Out(
    Decision("review_required", "did_not_run", JustStr("reconciliation_tolerance_not_declared")),
    "INCOMPLETE",
    NoPeriod,
    NoInt,
    NoThree,
    0,
    NoLedgers,
    [],
    [],
    NoSummary,
    NoBool,
    [],
    [],
    [Rejection("reconciliation_tolerance_minor", "absent -- a tolerance must be declared, never defaulted", SupNull)],
    SCOPE_NOTE,
    CLAUSE_NOTE
  )
}

function EmptyInvalid(inp: PIn): Out {
  Out(
    Decision("review_required", "did_not_run", JustStr("reconciliation_tolerance_not_declared")),
    "INCOMPLETE",
    NoPeriod,
    NoInt,
    NoThree,
    0,
    NoLedgers,
    [],
    [],
    NoSummary,
    NoBool,
    [],
    [],
    [Rejection("reconciliation_tolerance_minor", "not a non-negative safe integer number of minor units", SuppliedNumOrS(inp.tolerance))],
    SCOPE_NOTE,
    CLAUSE_NOTE
  )
}

function EmptyIncomplete(period: OptPeriod, tol: int, count: int, rej: seq<Rejection>): Out {
  Out(
    Decision("review_required", "did_not_run", JustStr("required_inputs_incomplete")),
    "INCOMPLETE",
    period,
    JustInt(tol),
    NoThree,
    count,
    NoLedgers,
    [],
    [],
    NoSummary,
    NoBool,
    [],
    [],
    rej,
    SCOPE_NOTE,
    CLAUSE_NOTE
  )
}

function RanResult(inp: PIn, tolOpt: OptInt, pr: PeriodRes, br: LegRes, tr: LegRes, cacc: ClientAcc, oacc: OutAcc, allRej: seq<Rejection>): Out {
  var tol := IntVal(tolOpt);
  var bankEnd := IntVal(br.ending);
  var trustEnd := IntVal(tr.ending);
  var adjusted := bankEnd + oacc.dep - oacc.chk;
  var bvsTrust := adjusted - trustEnd;
  var tvsClients := trustEnd - cacc.total;
  var bvsClients := adjusted - cacc.total;
  var eqHolds := AbsInt(bvsTrust) <= tol && AbsInt(tvsClients) <= tol && AbsInt(bvsClients) <= tol;
  var tw := ThreeWay(bankEnd, oacc.dep, oacc.chk, adjusted, trustEnd, cacc.total, bvsTrust, tvsClients, bvsClients, eqHolds);
  var endDate := StrVal(pr.end);
  var bankDate := StrVal(br.date);
  var trustDate := StrVal(tr.date);
  var m1 := if bankDate != endDate then [Mismatch("bank.statement_date", endDate, bankDate)] else [];
  var m2 := if trustDate != endDate then [Mismatch("trust_ledger.as_of", endDate, trustDate)] else [];
  var mism := m1 + m2 + ClientMismatches(cacc.accepted, endDate);
  var consistent := |mism| == 0;
  var over90 := CountBucket(oacc.items, "90+");
  var b61 := CountBucket(oacc.items, "61-90");
  var summ := Summary(oacc.dep, oacc.chk, |oacc.items|, over90, b61);
  var f1 := if !eqHolds then [Finding("THREE_WAY_EQUALITY_BREAK", "high", "Adjusted bank balance, trust ledger total, and sum of client ledgers do not agree within tolerance.", NoStr)] else [];
  var f3 := if !consistent then [Finding("PERIOD_BOUNDARY_INCONSISTENT", "high", "One or more balances are stated as of a date other than the statement period end.", NoStr)] else [];
  var f4 := if over90 > 0 then [Finding("OUTSTANDING_ITEM_AGED_OVER_90_DAYS", "high", IntToStr(over90) + " outstanding item(s) are more than 90 days old as of period end.", NoStr)] else [];
  var f5 := if b61 > 0 then [Finding("OUTSTANDING_ITEM_AGED_61_TO_90_DAYS", "warning", IntToStr(b61) + " outstanding item(s) are 61-90 days old as of period end.", NoStr)] else [];
  var finds := f1 + NegFindingsToFindings(cacc.negatives) + f3 + f4 + f5;
  var hasHigh := !eqHolds || |cacc.negatives| > 0 || !consistent || over90 > 0;
  var verdict := if hasHigh then "DISCREPANT" else "RECONCILED";
  var gate := if hasHigh then "review_required" else "auto_pass";
  Out(
    Decision(gate, "ran", NoStr),
    verdict,
    pr.period,
    JustInt(tol),
    SomeThree(tw),
    |cacc.accepted|,
    HasLedgers(cacc.accepted),
    cacc.negatives,
    oacc.items,
    SomeSummary(summ),
    JustBool(consistent),
    mism,
    finds,
    allRej,
    SCOPE_NOTE,
    CLAUSE_NOTE
  )
}

function ComputeMain(inp: PIn): Out {
  var tolOpt := MinorInt(inp.tolerance);
  var pr := PeriodResult(inp);
  var br := BankResult(inp);
  var tr := TrustResult(inp);
  var clientsInLen := if inp.clients_is_arr then |inp.clients| else 0;
  var clientsSeq := if inp.clients_is_arr then inp.clients else [];
  var cacc := ProcessClients(clientsSeq, 0, ClientAcc([], [], [], 0, []), pr.start);
  var rejPrefix := pr.rejects + br.rejects + tr.rejects + cacc.rejected;
  var rejTooMany := if clientsInLen > MAX_CLIENTS then [Rejection("client_ledgers", "more than 60 client ledgers supplied", SupInt(clientsInLen))] else [];
  var rejEmpty := if |cacc.accepted| == 0 then [Rejection("client_ledgers", "absent or empty -- at least one per-client ledger is required for the three-way check", SupNull)] else [];
  var outRows := if inp.outstanding_is_arr then TakeOut(inp.outstanding, MAX_OUTSTANDING) else [];
  var oacc := ProcessOutstanding(outRows, 0, OutAcc([], [], 0, 0), pr.valid, StrVal(pr.end));
  var allRej := rejPrefix + rejTooMany + rejEmpty + oacc.rejected;
  var requiredMissing := IsNoInt(br.ending) || IsNoStr(br.date) || IsNoInt(tr.ending) || IsNoStr(tr.date) || !pr.valid || |cacc.accepted| == 0;
  if requiredMissing then
    EmptyIncomplete(pr.period, IntVal(tolOpt), |cacc.accepted|, allRej)
  else
    RanResult(inp, tolOpt, pr, br, tr, cacc, oacc, allRej)
}

function ComputeOut(inp: PIn): Out {
  if !TolDeclared(inp) then EmptyAbsent()
  else if !TolValid(inp) then EmptyInvalid(inp)
  else ComputeMain(inp)
}

// ---- output projections used by the contract ------------------------------

function DecisionOf(inp: PIn): Decision { ComputeOut(inp).decision }
function VerdictOf(inp: PIn): seq<char> { ComputeOut(inp).verdict }
function StatementPeriodOf(inp: PIn): OptPeriod { ComputeOut(inp).statement_period }
function ToleranceOf(inp: PIn): OptInt { ComputeOut(inp).reconciliation_tolerance_minor }
function ThreeWayOf(inp: PIn): OptThree { ComputeOut(inp).three_way }
function ClientCountOf(inp: PIn): int { ComputeOut(inp).client_count }
function ClientLedgersOf(inp: PIn): LedgersOut { ComputeOut(inp).client_ledgers }
function NegativeFindingsOf(inp: PIn): seq<NegFinding> { ComputeOut(inp).negative_balance_findings }
function OutstandingItemsOf(inp: PIn): seq<OutItem> { ComputeOut(inp).outstanding_items }
function OutstandingSummaryOf(inp: PIn): OptSummary { ComputeOut(inp).outstanding_summary }
function PeriodConsistentOf(inp: PIn): OptBool { ComputeOut(inp).period_boundary_consistent }
function MismatchesOf(inp: PIn): seq<Mismatch> { ComputeOut(inp).period_boundary_mismatches }
function FindingsOf(inp: PIn): seq<Finding> { ComputeOut(inp).findings }
function RejectedOf(inp: PIn): seq<Rejection> { ComputeOut(inp).rejected_inputs }
function ScopeNoteOf(inp: PIn): seq<char> { ComputeOut(inp).scope_note }
function ClauseNoteOf(inp: PIn): seq<char> { ComputeOut(inp).clause_note }

// ---- contract method ------------------------------------------------------

method TwinCompute(inp: PIn) returns (o: Out)
  ensures o.decision == DecisionOf(inp)
  ensures o.verdict == VerdictOf(inp)
  ensures o.statement_period == StatementPeriodOf(inp)
  ensures o.reconciliation_tolerance_minor == ToleranceOf(inp)
  ensures o.three_way == ThreeWayOf(inp)
  ensures o.client_count == ClientCountOf(inp)
  ensures o.client_ledgers == ClientLedgersOf(inp)
  ensures o.negative_balance_findings == NegativeFindingsOf(inp)
  ensures o.outstanding_items == OutstandingItemsOf(inp)
  ensures o.outstanding_summary == OutstandingSummaryOf(inp)
  ensures o.period_boundary_consistent == PeriodConsistentOf(inp)
  ensures o.period_boundary_mismatches == MismatchesOf(inp)
  ensures o.findings == FindingsOf(inp)
  ensures o.rejected_inputs == RejectedOf(inp)
  ensures o.scope_note == ScopeNoteOf(inp)
  ensures o.clause_note == ClauseNoteOf(inp)
  ensures o.verdict == "RECONCILED" ==> o.decision.gate_policy == "auto_pass"
  ensures o.decision.gate_policy == "auto_pass" ==> o.verdict == "RECONCILED"
  ensures o.verdict == "DISCREPANT" ==> o.decision.gate_policy == "review_required"
  ensures o.decision.gate_policy == "review_required" ==> (o.verdict == "DISCREPANT" || o.verdict == "INCOMPLETE")
  ensures o.decision.execution_state == "did_not_run" ==> o.verdict == "INCOMPLETE"
  ensures o.verdict == "INCOMPLETE" ==> o.decision.execution_state == "did_not_run"
  ensures o.decision.execution_state == "ran" ==> (o.verdict == "RECONCILED" || o.verdict == "DISCREPANT")
  ensures o.verdict == "RECONCILED" ==> o.decision.execution_state == "ran"
  ensures o.decision.execution_state == "ran" ==> o.decision.reason == NoStr
  ensures o.decision.execution_state == "did_not_run" ==> (o.decision.reason == JustStr("reconciliation_tolerance_not_declared") || o.decision.reason == JustStr("required_inputs_incomplete"))
{
  o := ComputeOut(inp);
}

method TwinComputeFull(inp: PIn) returns (o: Out)
{
  o := TwinCompute(inp);
}

method AssertSpec(inp: PIn) returns (o: Out)
{
  o := TwinCompute(inp);
  assert o.decision == DecisionOf(inp);
  assert o.verdict == VerdictOf(inp);
  assert o.statement_period == StatementPeriodOf(inp);
  assert o.reconciliation_tolerance_minor == ToleranceOf(inp);
  assert o.three_way == ThreeWayOf(inp);
  assert o.client_count == ClientCountOf(inp);
  assert o.client_ledgers == ClientLedgersOf(inp);
  assert o.negative_balance_findings == NegativeFindingsOf(inp);
  assert o.outstanding_items == OutstandingItemsOf(inp);
  assert o.outstanding_summary == OutstandingSummaryOf(inp);
  assert o.period_boundary_consistent == PeriodConsistentOf(inp);
  assert o.period_boundary_mismatches == MismatchesOf(inp);
  assert o.findings == FindingsOf(inp);
  assert o.rejected_inputs == RejectedOf(inp);
  assert o.scope_note == ScopeNoteOf(inp);
  assert o.clause_note == ClauseNoteOf(inp);
  assert o.verdict == "RECONCILED" ==> o.decision.gate_policy == "auto_pass";
  assert o.decision.gate_policy == "auto_pass" ==> o.verdict == "RECONCILED";
  assert o.verdict == "DISCREPANT" ==> o.decision.gate_policy == "review_required";
  assert o.decision.gate_policy == "review_required" ==> (o.verdict == "DISCREPANT" || o.verdict == "INCOMPLETE");
  assert o.decision.execution_state == "did_not_run" ==> o.verdict == "INCOMPLETE";
  assert o.verdict == "INCOMPLETE" ==> o.decision.execution_state == "did_not_run";
  assert o.decision.execution_state == "ran" ==> (o.verdict == "RECONCILED" || o.verdict == "DISCREPANT");
  assert o.verdict == "RECONCILED" ==> o.decision.execution_state == "ran";
  assert o.decision.execution_state == "ran" ==> o.decision.reason == NoStr;
  assert o.decision.execution_state == "did_not_run" ==> (o.decision.reason == JustStr("reconciliation_tolerance_not_declared") || o.decision.reason == JustStr("required_inputs_incomplete"));
}

// ---- non-vacuous witness lemmas -------------------------------------------

function BadTolInp(): PIn {
  PIn(JNum(true, -1, ""), JUndef, JUndef, JUndef, JUndef, JUndef, JUndef, false, [], false, [])
}

function NoTolInp(): PIn {
  PIn(JUndef, JStr("2026-06-01"), JStr("2026-06-30"), JNum(true, 5000000, ""), JStr("2026-06-30"),
    JNum(true, 5000000, ""), JStr("2026-06-30"), true, [], false, [])
}

lemma WitnessToleranceInvalid()
  ensures ComputeOut(BadTolInp()).decision == Decision("review_required", "did_not_run", JustStr("reconciliation_tolerance_not_declared"))
  ensures ComputeOut(BadTolInp()).verdict == "INCOMPLETE"
  ensures ComputeOut(BadTolInp()).reconciliation_tolerance_minor == NoInt
  ensures ComputeOut(BadTolInp()).three_way == NoThree
  ensures ComputeOut(BadTolInp()).rejected_inputs == [Rejection("reconciliation_tolerance_minor", "not a non-negative safe integer number of minor units", SupInt(-1))]
{
}

lemma WitnessParsingAndAging()
  ensures MinorInt(JNum(true, 100, "")) == JustInt(100)
  ensures MinorInt(JNum(false, 0, "1.5")) == NoInt
  ensures IsDateStr("2026-06-30")
  ensures !IsDateStr("2026-6-30")
  ensures AgeBucketOf(30) == "0-30"
  ensures AgeBucketOf(31) == "31-60"
  ensures AgeBucketOf(61) == "61-90"
  ensures AgeBucketOf(91) == "90+"
{
}

lemma WitnessToleranceMissing()
  ensures ComputeOut(NoTolInp()).verdict == "INCOMPLETE"
  ensures ComputeOut(NoTolInp()).decision == Decision("review_required", "did_not_run", JustStr("reconciliation_tolerance_not_declared"))
  ensures ComputeOut(NoTolInp()).three_way == NoThree
  ensures ComputeOut(NoTolInp()).rejected_inputs == [Rejection("reconciliation_tolerance_minor", "absent -- a tolerance must be declared, never defaulted", SupNull)]
{
}
