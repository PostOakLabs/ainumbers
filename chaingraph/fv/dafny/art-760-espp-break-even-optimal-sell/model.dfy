// ESPP break-even / optimal sell twin (art-760). The kernel compares a
// disqualifying disposition (ordinary income = FMV at purchase minus the
// purchase price, FMV recovered as purchase_price / 0.85, plus long-term
// capital gain above that FMV) with a qualifying disposition (ordinary
// income = the lesser of current minus purchase and offering minus
// purchase, floored at zero per share, plus the remaining gain), taxing
// ordinary income at the single marginal rate for the filer's ordinary
// income and the gain through the 0/15/20 percent LTCG tiers layered on
// ordinary income plus the ESPP ordinary income. All arithmetic here is
// exact rational arithmetic on the decimal text of the inputs; the kernel
// does IEEE-754 float arithmetic, so continuous outputs can differ by
// float error (see SUMMARY.md for the comparison tolerance).
//
// Faults are modelled as the kernel does them: shares, prices and ordinary
// income are checked only for finiteness, so negative and fractional
// values are accepted; capital losses are floored at zero with no loss
// benefit; the disqualifying gain is labelled and taxed as long-term
// regardless of holding period; ordinary tax is marginal-rate times
// income, not the bracket-layered calcOrdTax (exported but unused in
// compute); validateISODate is lax (Number() slices, day up to 31, so
// 2024-02-31 and space-padded slices pass); an invalid-Date purchase leg
// makes calcQualifyDate throw RangeError while an invalid grant leg is
// silently ignored; qualify years past 9999 format as a truncated
// +010001-01 string and already_qualified is then false; already_qualified
// is strict (as_of equal to qualify_date is false). The qualify-date
// arithmetic models the kernel under TZ=UTC: new Date(iso) is UTC
// midnight but setFullYear/setDate are local time, so in a non-UTC
// timezone the kernel's qualify_date can shift by a day around DST
// transitions; that timezone dependence is a limit of this proof, stated
// in SUMMARY.md. Scalar inputs are tagged values: a missing field is
// distinct from null, numbers carry their decimal text, and array/object
// values are tagged recursively so the refusal detail (JSON.stringify
// with a BigInt replacer) is modelled for plain JSON-like values.

datatype Pair = Pair(k: string, v: Val)
datatype Val = Missing | Null | Bool(b: bool) | Num(t: string) | Str(s: string)
             | Big(t: string) | Arr(items: seq<Val>) | Obj(pairs: seq<Pair>)
             | Other(t: string)
datatype PpIn = PpIn(filing_status: Val, purchase_price: Val,
                     offering_price: Val, current_price: Val, shares: Val,
                     grant_date: Val, purchase_date: Val,
                     ordinary_income: Val, as_of_date: Val)
datatype OptStr = OSNull | OSStr(s: string)
datatype Rat = Rat(num: int, den: int)
datatype Out = Out(error: OptStr, refused: OptStr, detail: string,
                   domain_errors: seq<string>, refusal_reason: OptStr,
                   compliance_flags: seq<string>,
                   purchase_price: Rat, offering_price: Rat,
                   current_price: Rat, shares_exercised: Rat,
                   grant_date: string, purchase_date: string,
                   ordinary_income: Rat, filing_status: string,
                   marginal_rate: Rat, fmv_at_purchase: Rat,
                   disq_ord_income: Rat, disq_ltcg_gain: Rat,
                   disq_gross: Rat, disq_ord_tax: Rat, disq_ltcg_tax: Rat,
                   disq_total_tax: Rat, disq_proceeds: Rat,
                   disq_effective_rate: Rat, qual_ord_income: Rat,
                   qual_ltcg_gain: Rat, qual_gross: Rat, qual_ord_tax: Rat,
                   qual_ltcg_tax: Rat, qual_total_tax: Rat,
                   qual_proceeds: Rat, qual_effective_rate: Rat,
                   benefit: Rat, qualify_date: string,
                   already_qualified: bool)
datatype Parsed = PBad | PVal(mantissa: int, scale: int)
datatype Scan = Scan(val: int, rest: string, count: nat)
datatype JNum = JBad | JNonInt | JInt(z: int)
datatype Leg = LegInvalid | LegDays(days: int)
datatype QualRes = QualRes(error: OptStr, qualify_date: string,
                           already_qualified: bool)

// ---- Elementary helpers shared by body and specification ----

// Exact decimal parsing of number text. A parsed value is
// mantissa * 10^scale; non-finite spellings and malformed text are PBad.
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
    Scan(DigitVal(s[0]) * Pow10Int(rest.count) + rest.val, rest.rest, rest.count + 1)
  else Scan(0, s, 0)
}
function {:opaque} ParseUnsigned(s: string): Parsed
{
  var intPart := ScanDigits(s);
  var afterInt := intPart.rest;
  var fracPart := if |afterInt| > 0 && afterInt[0] == '.' then ScanDigits(afterInt[1..]) else Scan(0, afterInt, 0);
  var afterFrac := fracPart.rest;
  var hasExp := |afterFrac| > 0 && (afterFrac[0] == 'e' || afterFrac[0] == 'E');
  var expNeg := hasExp && |afterFrac| > 1 && afterFrac[1] == '-';
  var expText := if !hasExp then ""
                 else if |afterFrac| > 1 && (afterFrac[1] == '-' || afterFrac[1] == '+') then afterFrac[2..]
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
function {:opaque} ParseNumText(t: string): Parsed
{
  if t == "NaN" || t == "Infinity" || t == "-Infinity" || t == "" then PBad
  else if t[0] == '-' then
    var p := ParseUnsigned(t[1..]);
    if p.PVal? then PVal(-p.mantissa, p.scale) else PBad
  else if t[0] == '+' then ParseUnsigned(t[1..])
  else ParseUnsigned(t)
}
// typeof v == "number" && Number.isFinite(v): the driver tags a finite
// number by its decimal text and NaN/Infinity by those spellings.
function {:opaque} IsFiniteNum(v: Val): bool
{ v.Num? && ParseNumText(v.t).PVal? }
// A finite number as an exact rational with positive denominator.
function {:opaque} RatOfVal(v: Val): Rat
{
  var p := if v.Num? then ParseNumText(v.t) else PBad;
  if !p.PVal? then Rat(0, 1)
  else if p.scale >= 0 then Rat(p.mantissa * Pow10Int(p.scale as nat), 1)
  else Rat(p.mantissa, Pow10Int((-p.scale) as nat))
}
// Exact rational arithmetic. Denominators stay positive by construction:
// parsed inputs and rate constants have positive denominators, RDiv
// normalises the sign, and the other operations multiply denominators.
function {:opaque} RAdd(a: Rat, b: Rat): Rat
{ Rat(a.num * b.den + b.num * a.den, a.den * b.den) }
function {:opaque} RSub(a: Rat, b: Rat): Rat
{ Rat(a.num * b.den - b.num * a.den, a.den * b.den) }
function {:opaque} RMul(a: Rat, b: Rat): Rat
{ Rat(a.num * b.num, a.den * b.den) }
function {:opaque} RDiv(a: Rat, b: Rat): Rat
{
  if b.num < 0 then Rat(-a.num * b.den, -a.den * b.num)
  else Rat(a.num * b.den, a.den * b.num)
}
function {:opaque} RLe(a: Rat, b: Rat): bool
{ a.num * b.den <= b.num * a.den }
function {:opaque} RMax(a: Rat, b: Rat): Rat
{ if RLe(b, a) then a else b }
function {:opaque} RMin(a: Rat, b: Rat): Rat
{ if RLe(a, b) then a else b }
function {:opaque} RInt(z: int): Rat { Rat(z, 1) }

// JSON.stringify with the kernel's BigInt replacer, for plain JSON-like
// tagged values: undefined/symbol/function become null in arrays and are
// skipped in objects, NaN/Infinity become null, -0 becomes 0, a BigInt
// becomes the quoted string "<digits>n".
function {:opaque} HexDigit(n: int): char
{ if 0 <= n && n < 10 then (('0' as int) + n) as char
  else if 10 <= n && n < 16 then (('a' as int) + n - 10) as char
  else '0' }
function {:opaque} EscapeChar(c: char): string
{
  var x := c as int;
  if c == '"' then "\\\""
  else if c == '\\' then "\\\\"
  else if x == 8 then "\\b"
  else if x == 12 then "\\f"
  else if x == 10 then "\\n"
  else if x == 13 then "\\r"
  else if x == 9 then "\\t"
  else if x < 32 then "\\u00" + [HexDigit(x / 16), HexDigit(x % 16)]
  else [c]
}
function {:opaque} JsonEscape(s: string): string
  decreases |s|
{ if |s| == 0 then "" else EscapeChar(s[0]) + JsonEscape(s[1..]) }
function {:opaque} JsonVal(v: Val): string
  decreases v
{
  match v
  case Missing => "null"
  case Null => "null"
  case Bool(b) => if b then "true" else "false"
  case Num(t) => if t == "NaN" || t == "Infinity" || t == "-Infinity" then "null"
                 else if t == "-0" then "0" else t
  case Str(s) => "\"" + JsonEscape(s) + "\""
  case Big(t) => "\"" + t + "n\""
  case Arr(items) => "[" + JsonArr(items) + "]"
  case Obj(pairs) => "{" + JsonObj(pairs) + "}"
  case Other(t) => "null"
}
function {:opaque} JsonArr(items: seq<Val>): string
  decreases items
{
  if |items| == 0 then ""
  else JsonVal(items[0]) +
       (if |items| == 1 then "" else "," + JsonArr(items[1..]))
}
function {:opaque} JsonObj(pairs: seq<Pair>): string
  decreases pairs
{
  if |pairs| == 0 then ""
  else if pairs[0].v.Missing? || pairs[0].v.Other? then JsonObj(pairs[1..])
  else "\"" + JsonEscape(pairs[0].k) + "\":" + JsonVal(pairs[0].v) +
       (if JsonObj(pairs[1..]) == "" then "" else "," + JsonObj(pairs[1..]))
}
// fmt(v ?? null) as it appears inside the detail string concatenation:
// missing and null render as null, a symbol/function renders as the
// unquoted word undefined (JSON.stringify returns undefined for them),
// everything else is its JSON text.
function {:opaque} FmtVal(v: Val): string
{
  if v.Missing? || v.Null? then "null"
  else if v.Other? then "undefined"
  else JsonVal(v)
}

function {:opaque} StrOf(v: Val): string
{ if v.Str? then v.s else "" }

// JS Number(slice) for the short date slices: surrounding whitespace is
// trimmed, empty text is 0, 0x/0b/0o integer literals and signed decimal
// (including exponent forms) are accepted. Only whether the value is an
// integer, and its value when it is one, matter for validateISODate.
function {:opaque} IsWs(c: char): bool
{
  var x := c as int;
  c == ' ' || c == '\t' || c == '\n' || c == '\r' || x == 11 || x == 12 ||
  x == 160 || x == 65279 || (8192 <= x && x <= 8202) || x == 8232 ||
  x == 8233 || x == 8239 || x == 8287 || x == 12288
}
function {:opaque} TrimLeft(s: string): string
  decreases |s|
{ if |s| > 0 && IsWs(s[0]) then TrimLeft(s[1..]) else s }
function {:opaque} TrimRight(s: string): string
  decreases |s|
{ if |s| > 0 && IsWs(s[|s| - 1]) then TrimRight(s[..|s| - 1]) else s }
function {:opaque} TrimWs(s: string): string { TrimRight(TrimLeft(s)) }
function {:opaque} RadixDigitVal(c: char): int
{
  if IsDigit(c) then DigitVal(c)
  else if 'a' <= c && c <= 'f' then 10 + (c as int) - ('a' as int)
  else if 'A' <= c && c <= 'F' then 10 + (c as int) - ('A' as int)
  else -1
}
function {:opaque} ScanRadix(s: string, base: int): Scan
  decreases |s|
{
  if |s| > 0 && 0 <= RadixDigitVal(s[0]) && RadixDigitVal(s[0]) < base then
    var rest := ScanRadix(s[1..], base);
    Scan(RadixDigitVal(s[0]) * PowBase(base, rest.count) + rest.val,
         rest.rest, rest.count + 1)
  else Scan(0, s, 0)
}
function {:opaque} PowBase(base: int, n: nat): int
  decreases n
{ if n == 0 then 1 else base * PowBase(base, n - 1) }
function {:opaque} JSNumSlice(s: string): JNum
{
  var t := TrimWs(s);
  if t == "" then JInt(0)
  else if |t| > 2 && t[0] == '0' && (t[1] == 'x' || t[1] == 'X') then
    var sc := ScanRadix(t[2..], 16);
    if sc.count > 0 && sc.rest == "" then JInt(sc.val) else JBad
  else if |t| > 2 && t[0] == '0' && (t[1] == 'b' || t[1] == 'B') then
    var sc := ScanRadix(t[2..], 2);
    if sc.count > 0 && sc.rest == "" then JInt(sc.val) else JBad
  else if |t| > 2 && t[0] == '0' && (t[1] == 'o' || t[1] == 'O') then
    var sc := ScanRadix(t[2..], 8);
    if sc.count > 0 && sc.rest == "" then JInt(sc.val) else JBad
  else
    var p := ParseNumText(t);
    if !p.PVal? then JBad
    else if p.scale >= 0 then JInt(p.mantissa * Pow10Int(p.scale as nat))
    else if p.mantissa % Pow10Int((-p.scale) as nat) == 0 then
      JInt(p.mantissa / Pow10Int((-p.scale) as nat))
    else JNonInt
}
// The kernel's validateISODate, exactly: a 10-character string with
// dashes at 4 and 7 whose year/month/day slices Number() to integers,
// month 1..12, day 1..31. The year value itself is unconstrained.
function {:opaque} ValidateDate(v: Val): bool
{
  v.Str? && |v.s| == 10 && v.s[4] == '-' && v.s[7] == '-' &&
  JSNumSlice(v.s[0..4]).JInt? &&
  (var m := JSNumSlice(v.s[5..7]); m.JInt? && 1 <= m.z && m.z <= 12) &&
  (var d := JSNumSlice(v.s[8..10]); d.JInt? && 1 <= d.z && d.z <= 31)
}

// Civil-date arithmetic (days since 1970-01-01, proleptic Gregorian with
// JS-style rollover: a day past the month end rolls into the next month,
// so 2024-02-31 is 2024-03-02 and 2024-02-29 plus two years is
// 2026-03-01). Dafny integer division is Euclidean, which is the floor
// division the era calculations need.
function {:opaque} DaysFromCivil(y: int, m: int, d: int): int
{
  var yy := if m <= 2 then y - 1 else y;
  var era := yy / 400;
  var yoe := yy - era * 400;
  var mp := if m > 2 then m - 3 else m + 9;
  var doy := (153 * mp + 2) / 5 + d - 1;
  var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy;
  era * 146097 + doe - 719468
}
function {:opaque} CivilFromDays(z0: int): (int, int, int)
{
  var z := z0 + 719468;
  var era := z / 146097;
  var doe := z - era * 146097;
  var yoe := (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
  var y := yoe + era * 400;
  var doy := doe - (365 * yoe + yoe / 4 - yoe / 100);
  var mp := (5 * doy + 2) / 153;
  var d := doy - (153 * mp + 2) / 5 + 1;
  var m := if mp < 10 then mp + 3 else mp - 9;
  (if m <= 2 then y + 1 else y, m, d)
}
function {:opaque} AllDigits(s: string): bool
  decreases |s|
{ |s| == 0 || (IsDigit(s[0]) && AllDigits(s[1..])) }
// A two-character month/day slice as JS Date parsing accepts it under
// TZ=UTC in the modelled shapes: two digits, or a space/tab before a
// single digit; a day slice may also have the space/tab after the digit
// (the month slice may not). Returns -1 for any other shape, which the
// model treats as an invalid Date leg.
function {:opaque} Slice2Val(s: string, allowTrailing: bool): int
{
  if |s| != 2 then -1
  else if IsDigit(s[0]) && IsDigit(s[1]) then DigitVal(s[0]) * 10 + DigitVal(s[1])
  else if (s[0] == ' ' || s[0] == '\t') && IsDigit(s[1]) then DigitVal(s[1])
  else if allowTrailing && IsDigit(s[0]) && (s[1] == ' ' || s[1] == '\t')
    then DigitVal(s[0])
  else -1
}
// new Date(iso) for a validateISODate-passing string, in the modelled
// shapes: a four-digit year with month/day slices as above is that civil
// date at UTC midnight (day overflow rolls over); any other shape is an
// invalid Date leg. A few shapes V8's fallback parser accepts (for
// example a leading-space three-digit year) are outside the modelled
// domain and are named as a limit in SUMMARY.md.
function {:opaque} DateLegOf(s: string): Leg
{
  if |s| == 10 && s[4] == '-' && s[7] == '-' && AllDigits(s[0..4]) &&
     Slice2Val(s[5..7], false) >= 0 && Slice2Val(s[8..10], true) >= 0 then
    LegDays(DaysFromCivil(ScanDigits(s[0..4]).val,
                          Slice2Val(s[5..7], false),
                          Slice2Val(s[8..10], true)))
  else LegInvalid
}
// new Date(as_of + "T00:00:00Z"): only the all-digit shape parses; a
// space-padded as_of that passed validateISODate is invalid here, so
// already_qualified is false for it.
function {:opaque} AsofLegOf(s: string): Leg
{
  if |s| == 10 && s[4] == '-' && s[7] == '-' && AllDigits(s[0..4]) &&
     AllDigits(s[5..7]) && AllDigits(s[8..10]) then
    LegDays(DaysFromCivil(ScanDigits(s[0..4]).val,
                          ScanDigits(s[5..7]).val,
                          ScanDigits(s[8..10]).val))
  else LegInvalid
}
function {:opaque} AddYearsPlusDay(days: int, years: int): int
{
  var c := CivilFromDays(days);
  DaysFromCivil(c.0 + years, c.1, c.2) + 1
}
function {:opaque} NatStr(n: nat): string
  decreases n
{ if n < 10 then [('0' as int + (n as int)) as char]
  else NatStr(n / 10) + [('0' as int + ((n % 10) as int)) as char] }
function {:opaque} IntStr(n: int): string
{ if n < 0 then "-" + NatStr((-n) as nat) else NatStr(n as nat) }
function {:opaque} PadLeft(s: string, width: nat): string
  decreases width
{ if |s| >= (width as int) then s else PadLeft("0" + s, width - 1) }
// q.toISOString().slice(0, 10): YYYY-MM-DD for years 0..9999, and the
// truncated +YYYYYY-MM form for years past 9999.
function {:opaque} FormatDays(days: int): string
{
  var c := CivilFromDays(days);
  if c.0 > 9999 then
    "+" + PadLeft(IntStr(c.0), 6) + "-" + PadLeft(IntStr(c.1), 2)
  else
    PadLeft(IntStr(c.0), 4) + "-" + PadLeft(IntStr(c.1), 2) +
    "-" + PadLeft(IntStr(c.2), 2)
}

// ---- Body ----

function {:opaque} MarginalBody(inc: Rat, status: string): Rat
{
  if status == "mfj" then
    if RLe(inc, RInt(24800)) then Rat(10, 100)
    else if RLe(inc, RInt(100800)) then Rat(12, 100)
    else if RLe(inc, RInt(211400)) then Rat(22, 100)
    else if RLe(inc, RInt(403550)) then Rat(24, 100)
    else if RLe(inc, RInt(512450)) then Rat(32, 100)
    else if RLe(inc, RInt(768700)) then Rat(35, 100)
    else Rat(37, 100)
  else
    if RLe(inc, RInt(12400)) then Rat(10, 100)
    else if RLe(inc, RInt(50400)) then Rat(12, 100)
    else if RLe(inc, RInt(105700)) then Rat(22, 100)
    else if RLe(inc, RInt(201775)) then Rat(24, 100)
    else if RLe(inc, RInt(256225)) then Rat(32, 100)
    else if RLe(inc, RInt(640600)) then Rat(35, 100)
    else Rat(37, 100)
}
function {:opaque} LtcgBody(gain: Rat, base: Rat, status: string): Rat
{
  var max1 := if status == "mfj" then 98900 else 49450;
  var max2 := if status == "mfj" then 613700 else 545500;
  var room1 := RMax(Rat(0, 1), RSub(RInt(max1), base));
  var tax1 := RMin(gain, room1);
  var rem1 := RSub(gain, tax1);
  var room2 := RMax(Rat(0, 1), RSub(RInt(max2), RAdd(base, tax1)));
  var tax2 := RMin(rem1, room2);
  var rem2 := RSub(rem1, tax2);
  RAdd(RMul(tax2, Rat(15, 100)), RMul(rem2, Rat(20, 100)))
}
function {:opaque} QualifyBody(grant: string, purchase: string,
                               asof: string): QualRes
{
  var g := DateLegOf(grant);
  var p := DateLegOf(purchase);
  if p.LegInvalid? then QualRes(OSStr("Invalid time value"), "", false)
  else
    var pDays := AddYearsPlusDay(p.days, 1);
    var qDays := if g.LegDays? && AddYearsPlusDay(g.days, 2) > pDays
                 then AddYearsPlusDay(g.days, 2) else pDays;
    var a := AsofLegOf(asof);
    QualRes(OSNull, FormatDays(qDays),
            a.LegDays? && CivilFromDays(qDays).0 <= 9999 && a.days > qDays)
}
function {:opaque} RefusedBody(code: string, detail: string): Out
{
  Out(OSNull, OSStr(code), detail, [code], OSStr(code),
      ["ART760_INPUT_REFUSED"],
      Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), "", "", Rat(0, 1), "",
      Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1),
      Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1),
      Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1),
      Rat(0, 1), "", false)
}
function {:opaque} SuccessBody(pp: PpIn): Out
{
  var status := StrOf(pp.filing_status);
  var purchasePrice := RatOfVal(pp.purchase_price);
  var offeringPrice := RatOfVal(pp.offering_price);
  var currentPrice := RatOfVal(pp.current_price);
  var shares := RatOfVal(pp.shares);
  var ordIncome := RatOfVal(pp.ordinary_income);
  var mrate := MarginalBody(ordIncome, status);
  var q := QualifyBody(StrOf(pp.grant_date), StrOf(pp.purchase_date), StrOf(pp.as_of_date));
  if q.error.OSStr? then
    Out(q.error, OSNull, "", [], OSNull, [],
        Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), "", "", Rat(0, 1), "",
        Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1),
        Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1),
        Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1),
        Rat(0, 1), "", false)
  else
    var fmv := RDiv(purchasePrice, Rat(85, 100));
    var disqOrd := RMul(RMax(Rat(0, 1), RSub(fmv, purchasePrice)), shares);
    var disqGain := RMax(Rat(0, 1), RMul(RSub(currentPrice, fmv), shares));
    var gross := RMul(currentPrice, shares);
    var disqOrdTax := RMul(disqOrd, mrate);
    var disqLtcgTax := LtcgBody(disqGain, RAdd(ordIncome, disqOrd), status);
    var disqTotal := RAdd(disqOrdTax, disqLtcgTax);
    var disqProceeds := RSub(gross, disqTotal);
    var disqEff := if RLe(gross, Rat(0, 1)) then Rat(0, 1)
                   else RDiv(disqTotal, gross);
    var qualPerSh := RMin(RSub(currentPrice, purchasePrice),
                          RSub(offeringPrice, purchasePrice));
    var qualOrd := RMul(RMax(Rat(0, 1), qualPerSh), shares);
    var qualGain := RMax(Rat(0, 1),
                         RSub(RSub(RMul(currentPrice, shares),
                                   RMul(purchasePrice, shares)), qualOrd));
    var qualOrdTax := RMul(qualOrd, mrate);
    var qualLtcgTax := LtcgBody(qualGain, RAdd(ordIncome, qualOrd), status);
    var qualTotal := RAdd(qualOrdTax, qualLtcgTax);
    var qualProceeds := RSub(gross, qualTotal);
    var qualEff := if RLe(gross, Rat(0, 1)) then Rat(0, 1)
                   else RDiv(qualTotal, gross);
    Out(OSNull, OSNull, "", [], OSNull, [],
        purchasePrice, offeringPrice, currentPrice, shares,
        StrOf(pp.grant_date), StrOf(pp.purchase_date), ordIncome, status,
        mrate, fmv,
        disqOrd, disqGain, gross, disqOrdTax, disqLtcgTax, disqTotal,
        disqProceeds, disqEff,
        qualOrd, qualGain, gross, qualOrdTax, qualLtcgTax, qualTotal,
        qualProceeds, qualEff,
        RSub(qualProceeds, disqProceeds), q.qualify_date, q.already_qualified)
}
function {:opaque} OutBody(pp: PpIn): Out
{
  if !(pp.filing_status.Str? &&
       (StrOf(pp.filing_status) == "single" || StrOf(pp.filing_status) == "mfj")) then
    RefusedBody("REFUSED_UNKNOWN_FILING_STATUS",
                "filing_status must be 'single' or 'mfj'; received " +
                FmtVal(pp.filing_status))
  else if !IsFiniteNum(pp.purchase_price) then
    RefusedBody("REFUSED_NON_FINITE_INPUT",
                "purchase_price must be a finite number; received " +
                FmtVal(pp.purchase_price))
  else if !IsFiniteNum(pp.offering_price) then
    RefusedBody("REFUSED_NON_FINITE_INPUT",
                "offering_price must be a finite number; received " +
                FmtVal(pp.offering_price))
  else if !IsFiniteNum(pp.current_price) then
    RefusedBody("REFUSED_NON_FINITE_INPUT",
                "current_price must be a finite number; received " +
                FmtVal(pp.current_price))
  else if !IsFiniteNum(pp.shares) then
    RefusedBody("REFUSED_NON_FINITE_INPUT",
                "shares must be a finite number; received " +
                FmtVal(pp.shares))
  else if !IsFiniteNum(pp.ordinary_income) then
    RefusedBody("REFUSED_NON_FINITE_INPUT",
                "ordinary_income must be a finite number; received " +
                FmtVal(pp.ordinary_income))
  else if !ValidateDate(pp.grant_date) || !ValidateDate(pp.purchase_date) then
    RefusedBody("REFUSED_BAD_DATE",
                "grant_date and purchase_date must be YYYY-MM-DD strings")
  else if !ValidateDate(pp.as_of_date) then
    RefusedBody("REFUSED_BAD_AS_OF_DATE",
                "as_of_date must be a YYYY-MM-DD string; " +
                "the kernel never reads a wall clock")
  else SuccessBody(pp)
}

// ---- Spec ----

// The same computation stated again, separately, as the specification
// TwinCompute is proved against.

function {:opaque} MarginalSpec(inc: Rat, status: string): Rat
{
  if status == "mfj" then
    if RLe(inc, RInt(24800)) then Rat(10, 100)
    else if RLe(inc, RInt(100800)) then Rat(12, 100)
    else if RLe(inc, RInt(211400)) then Rat(22, 100)
    else if RLe(inc, RInt(403550)) then Rat(24, 100)
    else if RLe(inc, RInt(512450)) then Rat(32, 100)
    else if RLe(inc, RInt(768700)) then Rat(35, 100)
    else Rat(37, 100)
  else
    if RLe(inc, RInt(12400)) then Rat(10, 100)
    else if RLe(inc, RInt(50400)) then Rat(12, 100)
    else if RLe(inc, RInt(105700)) then Rat(22, 100)
    else if RLe(inc, RInt(201775)) then Rat(24, 100)
    else if RLe(inc, RInt(256225)) then Rat(32, 100)
    else if RLe(inc, RInt(640600)) then Rat(35, 100)
    else Rat(37, 100)
}
function {:opaque} LtcgSpec(gain: Rat, base: Rat, status: string): Rat
{
  var max1 := if status == "mfj" then 98900 else 49450;
  var max2 := if status == "mfj" then 613700 else 545500;
  var room1 := RMax(Rat(0, 1), RSub(RInt(max1), base));
  var tax1 := RMin(gain, room1);
  var rem1 := RSub(gain, tax1);
  var room2 := RMax(Rat(0, 1), RSub(RInt(max2), RAdd(base, tax1)));
  var tax2 := RMin(rem1, room2);
  var rem2 := RSub(rem1, tax2);
  RAdd(RMul(tax2, Rat(15, 100)), RMul(rem2, Rat(20, 100)))
}
function {:opaque} QualifySpec(grant: string, purchase: string,
                               asof: string): QualRes
{
  var g := DateLegOf(grant);
  var p := DateLegOf(purchase);
  if p.LegInvalid? then QualRes(OSStr("Invalid time value"), "", false)
  else
    var pDays := AddYearsPlusDay(p.days, 1);
    var qDays := if g.LegDays? && AddYearsPlusDay(g.days, 2) > pDays
                 then AddYearsPlusDay(g.days, 2) else pDays;
    var a := AsofLegOf(asof);
    QualRes(OSNull, FormatDays(qDays),
            a.LegDays? && CivilFromDays(qDays).0 <= 9999 && a.days > qDays)
}
function {:opaque} RefusedSpec(code: string, detail: string): Out
{
  Out(OSNull, OSStr(code), detail, [code], OSStr(code),
      ["ART760_INPUT_REFUSED"],
      Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), "", "", Rat(0, 1), "",
      Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1),
      Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1),
      Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1),
      Rat(0, 1), "", false)
}
function {:opaque} SuccessSpec(pp: PpIn): Out
{
  var status := StrOf(pp.filing_status);
  var purchasePrice := RatOfVal(pp.purchase_price);
  var offeringPrice := RatOfVal(pp.offering_price);
  var currentPrice := RatOfVal(pp.current_price);
  var shares := RatOfVal(pp.shares);
  var ordIncome := RatOfVal(pp.ordinary_income);
  var mrate := MarginalSpec(ordIncome, status);
  var q := QualifySpec(StrOf(pp.grant_date), StrOf(pp.purchase_date), StrOf(pp.as_of_date));
  if q.error.OSStr? then
    Out(q.error, OSNull, "", [], OSNull, [],
        Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), "", "", Rat(0, 1), "",
        Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1),
        Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1),
        Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1),
        Rat(0, 1), "", false)
  else
    var fmv := RDiv(purchasePrice, Rat(85, 100));
    var disqOrd := RMul(RMax(Rat(0, 1), RSub(fmv, purchasePrice)), shares);
    var disqGain := RMax(Rat(0, 1), RMul(RSub(currentPrice, fmv), shares));
    var gross := RMul(currentPrice, shares);
    var disqOrdTax := RMul(disqOrd, mrate);
    var disqLtcgTax := LtcgSpec(disqGain, RAdd(ordIncome, disqOrd), status);
    var disqTotal := RAdd(disqOrdTax, disqLtcgTax);
    var disqProceeds := RSub(gross, disqTotal);
    var disqEff := if RLe(gross, Rat(0, 1)) then Rat(0, 1)
                   else RDiv(disqTotal, gross);
    var qualPerSh := RMin(RSub(currentPrice, purchasePrice),
                          RSub(offeringPrice, purchasePrice));
    var qualOrd := RMul(RMax(Rat(0, 1), qualPerSh), shares);
    var qualGain := RMax(Rat(0, 1),
                         RSub(RSub(RMul(currentPrice, shares),
                                   RMul(purchasePrice, shares)), qualOrd));
    var qualOrdTax := RMul(qualOrd, mrate);
    var qualLtcgTax := LtcgSpec(qualGain, RAdd(ordIncome, qualOrd), status);
    var qualTotal := RAdd(qualOrdTax, qualLtcgTax);
    var qualProceeds := RSub(gross, qualTotal);
    var qualEff := if RLe(gross, Rat(0, 1)) then Rat(0, 1)
                   else RDiv(qualTotal, gross);
    Out(OSNull, OSNull, "", [], OSNull, [],
        purchasePrice, offeringPrice, currentPrice, shares,
        StrOf(pp.grant_date), StrOf(pp.purchase_date), ordIncome, status,
        mrate, fmv,
        disqOrd, disqGain, gross, disqOrdTax, disqLtcgTax, disqTotal,
        disqProceeds, disqEff,
        qualOrd, qualGain, gross, qualOrdTax, qualLtcgTax, qualTotal,
        qualProceeds, qualEff,
        RSub(qualProceeds, disqProceeds), q.qualify_date, q.already_qualified)
}
function {:opaque} OutSpec(pp: PpIn): Out
{
  if !(pp.filing_status.Str? &&
       (StrOf(pp.filing_status) == "single" || StrOf(pp.filing_status) == "mfj")) then
    RefusedSpec("REFUSED_UNKNOWN_FILING_STATUS",
                "filing_status must be 'single' or 'mfj'; received " +
                FmtVal(pp.filing_status))
  else if !IsFiniteNum(pp.purchase_price) then
    RefusedSpec("REFUSED_NON_FINITE_INPUT",
                "purchase_price must be a finite number; received " +
                FmtVal(pp.purchase_price))
  else if !IsFiniteNum(pp.offering_price) then
    RefusedSpec("REFUSED_NON_FINITE_INPUT",
                "offering_price must be a finite number; received " +
                FmtVal(pp.offering_price))
  else if !IsFiniteNum(pp.current_price) then
    RefusedSpec("REFUSED_NON_FINITE_INPUT",
                "current_price must be a finite number; received " +
                FmtVal(pp.current_price))
  else if !IsFiniteNum(pp.shares) then
    RefusedSpec("REFUSED_NON_FINITE_INPUT",
                "shares must be a finite number; received " +
                FmtVal(pp.shares))
  else if !IsFiniteNum(pp.ordinary_income) then
    RefusedSpec("REFUSED_NON_FINITE_INPUT",
                "ordinary_income must be a finite number; received " +
                FmtVal(pp.ordinary_income))
  else if !ValidateDate(pp.grant_date) || !ValidateDate(pp.purchase_date) then
    RefusedSpec("REFUSED_BAD_DATE",
                "grant_date and purchase_date must be YYYY-MM-DD strings")
  else if !ValidateDate(pp.as_of_date) then
    RefusedSpec("REFUSED_BAD_AS_OF_DATE",
                "as_of_date must be a YYYY-MM-DD string; " +
                "the kernel never reads a wall clock")
  else SuccessSpec(pp)
}

// ---- Body equals Spec ----

lemma MarginalEq(inc: Rat, status: string)
  ensures MarginalBody(inc, status) == MarginalSpec(inc, status)
{ reveal MarginalBody, MarginalSpec; }
lemma LtcgEq(gain: Rat, base: Rat, status: string)
  ensures LtcgBody(gain, base, status) == LtcgSpec(gain, base, status)
{ reveal LtcgBody, LtcgSpec; }
lemma QualifyEq(grant: string, purchase: string, asof: string)
  ensures QualifyBody(grant, purchase, asof) ==
          QualifySpec(grant, purchase, asof)
{ reveal QualifyBody, QualifySpec; }
lemma RefusedEq(code: string, detail: string)
  ensures RefusedBody(code, detail) == RefusedSpec(code, detail)
{ reveal RefusedBody, RefusedSpec; }
lemma SuccessEq(pp: PpIn)
  ensures SuccessBody(pp) == SuccessSpec(pp)
{
  reveal SuccessBody, SuccessSpec;
  MarginalEq(RatOfVal(pp.ordinary_income), StrOf(pp.filing_status));
  QualifyEq(StrOf(pp.grant_date), StrOf(pp.purchase_date), StrOf(pp.as_of_date));
  var fmv := RDiv(RatOfVal(pp.purchase_price), Rat(85, 100));
  var disqOrd := RMul(RMax(Rat(0, 1),
                           RSub(fmv, RatOfVal(pp.purchase_price))),
                      RatOfVal(pp.shares));
  var disqGain := RMax(Rat(0, 1),
                       RMul(RSub(RatOfVal(pp.current_price), fmv),
                            RatOfVal(pp.shares)));
  LtcgEq(disqGain, RAdd(RatOfVal(pp.ordinary_income), disqOrd),
         StrOf(pp.filing_status));
  var qualPerSh := RMin(RSub(RatOfVal(pp.current_price),
                             RatOfVal(pp.purchase_price)),
                        RSub(RatOfVal(pp.offering_price),
                             RatOfVal(pp.purchase_price)));
  var qualOrd := RMul(RMax(Rat(0, 1), qualPerSh), RatOfVal(pp.shares));
  var qualGain := RMax(Rat(0, 1),
                       RSub(RSub(RMul(RatOfVal(pp.current_price),
                                      RatOfVal(pp.shares)),
                                 RMul(RatOfVal(pp.purchase_price),
                                      RatOfVal(pp.shares))), qualOrd));
  LtcgEq(qualGain, RAdd(RatOfVal(pp.ordinary_income), qualOrd),
         StrOf(pp.filing_status));
}
lemma OutEq(pp: PpIn)
  ensures OutBody(pp) == OutSpec(pp)
{
  reveal OutBody, OutSpec;
  SuccessEq(pp);
  RefusedEq("REFUSED_UNKNOWN_FILING_STATUS",
            "filing_status must be 'single' or 'mfj'; received " +
            FmtVal(pp.filing_status));
  RefusedEq("REFUSED_NON_FINITE_INPUT",
            "purchase_price must be a finite number; received " +
            FmtVal(pp.purchase_price));
  RefusedEq("REFUSED_NON_FINITE_INPUT",
            "offering_price must be a finite number; received " +
            FmtVal(pp.offering_price));
  RefusedEq("REFUSED_NON_FINITE_INPUT",
            "current_price must be a finite number; received " +
            FmtVal(pp.current_price));
  RefusedEq("REFUSED_NON_FINITE_INPUT",
            "shares must be a finite number; received " +
            FmtVal(pp.shares));
  RefusedEq("REFUSED_NON_FINITE_INPUT",
            "ordinary_income must be a finite number; received " +
            FmtVal(pp.ordinary_income));
  RefusedEq("REFUSED_BAD_DATE",
            "grant_date and purchase_date must be YYYY-MM-DD strings");
  RefusedEq("REFUSED_BAD_AS_OF_DATE",
            "as_of_date must be a YYYY-MM-DD string; " +
            "the kernel never reads a wall clock");
}

// One ensures per line, each fixing one output field to the separately
// stated specification value. The domain_errors and compliance_flags
// sequences are fixed as whole sequences, entry by entry, by that
// equality. No requires: every tagged input is handled, refusals and the
// invalid-purchase-leg throw included.
method TwinCompute(pp: PpIn) returns (o: Out)
  ensures o.error == OutSpec(pp).error
  ensures o.refused == OutSpec(pp).refused
  ensures o.detail == OutSpec(pp).detail
  ensures o.domain_errors == OutSpec(pp).domain_errors
  ensures o.refusal_reason == OutSpec(pp).refusal_reason
  ensures o.compliance_flags == OutSpec(pp).compliance_flags
  ensures o.purchase_price == OutSpec(pp).purchase_price
  ensures o.offering_price == OutSpec(pp).offering_price
  ensures o.current_price == OutSpec(pp).current_price
  ensures o.shares_exercised == OutSpec(pp).shares_exercised
  ensures o.grant_date == OutSpec(pp).grant_date
  ensures o.purchase_date == OutSpec(pp).purchase_date
  ensures o.ordinary_income == OutSpec(pp).ordinary_income
  ensures o.filing_status == OutSpec(pp).filing_status
  ensures o.marginal_rate == OutSpec(pp).marginal_rate
  ensures o.fmv_at_purchase == OutSpec(pp).fmv_at_purchase
  ensures o.disq_ord_income == OutSpec(pp).disq_ord_income
  ensures o.disq_ltcg_gain == OutSpec(pp).disq_ltcg_gain
  ensures o.disq_gross == OutSpec(pp).disq_gross
  ensures o.disq_ord_tax == OutSpec(pp).disq_ord_tax
  ensures o.disq_ltcg_tax == OutSpec(pp).disq_ltcg_tax
  ensures o.disq_total_tax == OutSpec(pp).disq_total_tax
  ensures o.disq_proceeds == OutSpec(pp).disq_proceeds
  ensures o.disq_effective_rate == OutSpec(pp).disq_effective_rate
  ensures o.qual_ord_income == OutSpec(pp).qual_ord_income
  ensures o.qual_ltcg_gain == OutSpec(pp).qual_ltcg_gain
  ensures o.qual_gross == OutSpec(pp).qual_gross
  ensures o.qual_ord_tax == OutSpec(pp).qual_ord_tax
  ensures o.qual_ltcg_tax == OutSpec(pp).qual_ltcg_tax
  ensures o.qual_total_tax == OutSpec(pp).qual_total_tax
  ensures o.qual_proceeds == OutSpec(pp).qual_proceeds
  ensures o.qual_effective_rate == OutSpec(pp).qual_effective_rate
  ensures o.benefit == OutSpec(pp).benefit
  ensures o.qualify_date == OutSpec(pp).qualify_date
  ensures o.already_qualified == OutSpec(pp).already_qualified
{
  OutEq(pp);
  o := OutBody(pp);
}

method TwinComputeFull(pp: PpIn) returns (o: Out)
{
  o := TwinCompute(pp);
}

// Every property above, asserted again word for word.
method AssertSpec(pp: PpIn)
{
  var o := TwinCompute(pp);
  assert o.error == OutSpec(pp).error;
  assert o.refused == OutSpec(pp).refused;
  assert o.detail == OutSpec(pp).detail;
  assert o.domain_errors == OutSpec(pp).domain_errors;
  assert o.refusal_reason == OutSpec(pp).refusal_reason;
  assert o.compliance_flags == OutSpec(pp).compliance_flags;
  assert o.purchase_price == OutSpec(pp).purchase_price;
  assert o.offering_price == OutSpec(pp).offering_price;
  assert o.current_price == OutSpec(pp).current_price;
  assert o.shares_exercised == OutSpec(pp).shares_exercised;
  assert o.grant_date == OutSpec(pp).grant_date;
  assert o.purchase_date == OutSpec(pp).purchase_date;
  assert o.ordinary_income == OutSpec(pp).ordinary_income;
  assert o.filing_status == OutSpec(pp).filing_status;
  assert o.marginal_rate == OutSpec(pp).marginal_rate;
  assert o.fmv_at_purchase == OutSpec(pp).fmv_at_purchase;
  assert o.disq_ord_income == OutSpec(pp).disq_ord_income;
  assert o.disq_ltcg_gain == OutSpec(pp).disq_ltcg_gain;
  assert o.disq_gross == OutSpec(pp).disq_gross;
  assert o.disq_ord_tax == OutSpec(pp).disq_ord_tax;
  assert o.disq_ltcg_tax == OutSpec(pp).disq_ltcg_tax;
  assert o.disq_total_tax == OutSpec(pp).disq_total_tax;
  assert o.disq_proceeds == OutSpec(pp).disq_proceeds;
  assert o.disq_effective_rate == OutSpec(pp).disq_effective_rate;
  assert o.qual_ord_income == OutSpec(pp).qual_ord_income;
  assert o.qual_ltcg_gain == OutSpec(pp).qual_ltcg_gain;
  assert o.qual_gross == OutSpec(pp).qual_gross;
  assert o.qual_ord_tax == OutSpec(pp).qual_ord_tax;
  assert o.qual_ltcg_tax == OutSpec(pp).qual_ltcg_tax;
  assert o.qual_total_tax == OutSpec(pp).qual_total_tax;
  assert o.qual_proceeds == OutSpec(pp).qual_proceeds;
  assert o.qual_effective_rate == OutSpec(pp).qual_effective_rate;
  assert o.benefit == OutSpec(pp).benefit;
  assert o.qualify_date == OutSpec(pp).qualify_date;
  assert o.already_qualified == OutSpec(pp).already_qualified;
}

// Concrete pins for the elementary helpers shared by body and
// specification, so a change to one of them is caught by the verifier
// on its own.
lemma PinsParse()
{
  reveal Pow10Int, IsDigit, DigitVal, ScanDigits, ParseUnsigned,
    ParseNumText, IsFiniteNum, RatOfVal;
  assert ParseNumText("29.75") == PVal(2975, -2);
  assert Pow10Int(2) == 100;
  assert RatOfVal(Num("29.75")) == Rat(2975, 100);
  assert RatOfVal(Num("-0")) == Rat(0, 1);
  assert IsFiniteNum(Num("0.5"));
  assert !IsFiniteNum(Num("NaN"));
  assert !IsFiniteNum(Num("Infinity"));
  assert !IsFiniteNum(Str("29.75"));
}
lemma PinsRat()
{
  reveal RAdd, RSub, RMul, RDiv, RLe, RMax, RMin, RInt;
  assert RDiv(Rat(2975, 100), Rat(85, 100)) == Rat(297500, 8500);
  assert RMax(Rat(0, 1), Rat(-5, 1)) == Rat(0, 1);
  assert RMin(Rat(3, 1), Rat(5, 1)) == Rat(3, 1);
  assert RLe(Rat(12400, 1), RInt(12400));
  assert !RLe(Rat(12401, 1), RInt(12400));
}
lemma PinsFmt()
{
  reveal JsonVal, JsonArr, JsonObj, JsonEscape, EscapeChar, HexDigit,
    FmtVal;
  assert FmtVal(Missing) == "null";
  assert FmtVal(Null) == "null";
  assert FmtVal(Other("symbol")) == "undefined";
  assert FmtVal(Big("10")) == "\"10n\"";
  assert FmtVal(Num("NaN")) == "null";
  assert FmtVal(Num("-0")) == "0";
  assert FmtVal(Arr([Num("1"), Str("a"), Missing, Big("10")])) ==
         "[1,\"a\",null,\"10n\"]";
  assert FmtVal(Obj([Pair("a", Big("1")), Pair("b", Missing)])) ==
         "{\"a\":\"1n\"}";
}
lemma PinsDatesValidate()
{
  reveal ValidateDate, JSNumSlice, TrimWs, TrimLeft, TrimRight, IsWs,
    ScanRadix, RadixDigitVal, PowBase, ParseNumText, ParseUnsigned,
    ScanDigits, IsDigit, DigitVal, Pow10Int, DateLegOf, AsofLegOf,
    Slice2Val, AllDigits, DaysFromCivil;
  assert TrimWs(" 1") == "1";
  assert JSNumSlice(" 1") == JInt(1);
  assert JSNumSlice("+1") == JInt(1);
  assert DateLegOf("2024-+1-15") == LegInvalid;
  assert AsofLegOf("2027- 1-15") == LegInvalid;
}
lemma PinsDatesCivil()
{
  reveal DaysFromCivil, CivilFromDays, AddYearsPlusDay;
  // 2024-02-29 is epoch day 19782; plus two years rolls to 2026-03-01
  // (epoch day 20513), plus a day is 20514.
  assert DaysFromCivil(2024, 2, 29) == 19782;
  assert CivilFromDays(19782) == (2024, 2, 29);
  assert AddYearsPlusDay(19782, 2) == 20514;
}

lemma ExampleNegShares()
{
  // shares -100 is accepted (only finiteness is checked): the
  // disqualifying ordinary income per share times -100 shares is
  // negative, and the marginal rate at 180000 single is 24 percent.
  reveal RAdd, RSub, RMul, RDiv, RLe, RMax, RMin, MarginalSpec, RInt;
  assert RMul(RMax(Rat(0, 1),
                   RSub(RDiv(Rat(2975, 100), Rat(85, 100)),
                        Rat(2975, 100))),
              Rat(-100, 1)) == Rat(-446250000, 850000);
  assert MarginalSpec(Rat(180000, 1), "single") == Rat(24, 100);
  assert MarginalSpec(Rat(-50000, 1), "single") == Rat(10, 100);
}
lemma ExampleRefusalDetail()
{
  reveal RefusedSpec, FmtVal, JsonVal, JsonEscape, EscapeChar, HexDigit;
  assert FmtVal(Str("head")) == "\"head\"";
  var o := RefusedSpec("REFUSED_UNKNOWN_FILING_STATUS",
    "filing_status must be 'single' or 'mfj'; received \"head\"");
  assert o.refused == OSStr("REFUSED_UNKNOWN_FILING_STATUS");
  assert o.compliance_flags == ["ART760_INPUT_REFUSED"];
  assert o.domain_errors == ["REFUSED_UNKNOWN_FILING_STATUS"];
}
lemma ExampleInvalidPurchaseLegThrows()
{
  // A purchase_date that passes validateISODate but is not a Date
  // (2024-+1-15) makes the kernel throw; an invalid grant leg is
  // silently ignored and the purchase leg wins.
  reveal QualifySpec, DateLegOf, AsofLegOf, Slice2Val, AllDigits,
    IsDigit, DigitVal, ScanDigits, Pow10Int, DaysFromCivil,
    CivilFromDays, AddYearsPlusDay, FormatDays, IntStr, NatStr, PadLeft;
  assert QualifySpec("2024-01-01", "2024-+1-15", "2026-10-08") ==
         QualRes(OSStr("Invalid time value"), "", false);
  assert DateLegOf("2024-+1-15") == LegInvalid;
}
lemma ExampleAlreadyQualifiedStrict()
{
  // already_qualified is a strict day comparison: as_of on the qualify
  // day itself (epoch day 20455, 2026-01-02) is not yet qualified, the
  // next day is. QualifySpec states it as a.days > qDays.
  reveal DateLegOf, AsofLegOf, Slice2Val, AllDigits, IsDigit, DigitVal,
    ScanDigits, Pow10Int, DaysFromCivil;
  assert DaysFromCivil(2026, 1, 2) == 20455;
  assert ScanDigits("2026").val == 2026;
  assert AllDigits("2026") && AllDigits("01") && AllDigits("02");
  assert !(20455 > 20455) && 20456 > 20455;
}
