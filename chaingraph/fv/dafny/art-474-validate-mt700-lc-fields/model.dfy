// Target: art-474-validate-mt700-lc-fields
// Exact-integer twin of the SWIFT MT700 documentary-credit field-format and
// date-logic scorer (UCP 600 / MT700 mandatory-field rules). The model owns
// every decision: trimming, YYMMDD validation, ISO 4217 lookup, amount
// parsing, the 20 field outcomes, the weighted score, the verdict and the
// error/warning arrays. The driver performs type conversion only.
//
// Scoring: total_points is the sum of the 20 field weights (119). A field in
// status Ok earns its full weight, Warn earns half, Err and Skip earn zero.
// score = round_half_up(earned2 * 50 / 119) where earned2 is twice the earned
// points, so half-point weights (5/7/9) stay integral. compliant is
// score >= 80 and verdict is the three-band threshold. The model uses int
// throughout: the kernel's only fraction is the half-weight bonus, carried in
// earned2, and every output is an integer count, score or string.

datatype Status = Ok | Warn | Err | Skip

datatype Slot = Slot(isStr: bool, text: seq<char>)

datatype RawIn = RawIn(
  f20: Slot, f40a: Slot, f31c: Slot, f31dDate: Slot, f31dPlace: Slot,
  f32b: Slot, f41Bank: Slot, f41By: Slot, f42: Slot, f43p: Slot,
  f43t: Slot, f44a: Slot, f44b: Slot, f44c: Slot, f45a: Slot,
  f46a: Slot, f48: Slot, f49: Slot, f50: Slot, f59: Slot,
  asOf: Slot)

datatype Issue = Issue(field: seq<char>, message: seq<char>, citation: seq<char>)

datatype FieldResult = FieldResult(
  field: seq<char>, lbl: seq<char>, value: seq<char>, status: Status,
  rule: seq<char>, issue: seq<char>, docMiss: seq<bool>,
  errs: seq<Issue>, warns: seq<Issue>)

datatype Out = Out(
  score: int, verdict: seq<char>, compliant: bool,
  error_count: int, warning_count: int,
  earned2: int, total_points: int, skip_count: int,
  errors: seq<Issue>, warnings: seq<Issue>,
  field_results: seq<FieldResult>)

datatype OptDate = NoDate | HasDate(d: int)
datatype OptInt = NoInt | HasInt(v: int)
datatype NumParse = NP_None | NP_NonPos | NP_NonFin | NP_Pos

function Code(c: char): int { c as int }

function IsWsCode(c: char): bool {
  var x := c as int;
  x == 9 || x == 10 || x == 11 || x == 12 || x == 13 || x == 32 || x == 160 || x == 0x1680
  || (x >= 0x2000 && x <= 0x200A) || x == 0x2028 || x == 0x2029 || x == 0x202F
  || x == 0x205F || x == 0x3000 || x == 0xFEFF
}

// String.prototype.trim: WhiteSpace + LineTerminator, both ends.
function Trim(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then []
  else if IsWsCode(s[0]) then Trim(s[1..])
  else if IsWsCode(s[|s|-1]) then Trim(s[0..|s|-1])
  else s
}

function IsDigit(c: char): bool { var x := c as int; x >= 48 && x <= 57 }

function DigitVal(c: char): int requires IsDigit(c) { c as int - 48 }

function UpperChar(c: char): char {
  var x := c as int;
  if x >= 97 && x <= 122 then (x - 32) as char else c
}

function Upper(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then [] else [UpperChar(s[0])] + Upper(s[1..])
}

function IsLeap(y: int): bool { y % 4 == 0 && (y % 100 != 0 || y % 400 == 0) }

function DaysInMonth(y: int, m: int): int
{
  if m == 2 then (if IsLeap(y) then 29 else 28)
  else if m == 4 || m == 6 || m == 9 || m == 11 then 30
  else 31
}

// parseYYMMDD: six digits, month 1-12, day 1..days-in-month, two-digit year
// 50-99 -> 19yy, 00-49 -> 20yy. The date is the YYYYMMDD integer, whose
// numeric order is the chronological order for valid dates.
function YY2(s: seq<char>): int
{ if |s| >= 2 then (s[0] as int - 48) * 10 + (s[1] as int - 48) else 0 }

function MM2(s: seq<char>): int
{ if |s| >= 4 then (s[2] as int - 48) * 10 + (s[3] as int - 48) else 0 }

function DD2(s: seq<char>): int
{ if |s| >= 6 then (s[4] as int - 48) * 10 + (s[5] as int - 48) else 0 }

function ParseYY(s: seq<char>): OptDate
{
  if |s| != 6 then NoDate
  else if !(IsDigit(s[0]) && IsDigit(s[1]) && IsDigit(s[2]) && IsDigit(s[3])
        && IsDigit(s[4]) && IsDigit(s[5])) then NoDate
  else if MM2(s) < 1 || MM2(s) > 12 || DD2(s) < 1
       || DD2(s) > DaysInMonth(if YY2(s) >= 50 then 1900 + YY2(s) else 2000 + YY2(s), MM2(s)) then NoDate
  else HasDate((if YY2(s) >= 50 then 1900 + YY2(s) else 2000 + YY2(s)) * 10000
             + MM2(s) * 100 + DD2(s))
}

function Take(s: seq<char>, n: int): seq<char>
  requires 0 <= n
{ if n >= |s| then s else s[0..n] }

function Empty(s: seq<char>): bool { |s| == 0 }

function DigitChar(d: int): char requires 0 <= d <= 9 { (48 + d) as char }

function IntToString(n: int): seq<char>
  requires 0 <= n
  decreases n
{
  if n < 10 then [DigitChar(n)] else IntToString(n / 10) + [DigitChar(n % 10)]
}

// Half-up integer division: (2n + d) / (2d) with non-negative n, d > 0.
function RoundDiv(n: int, d: int): int { if d == 0 then 0 else (2 * n + d) / (2 * d) }

function NumDigits(n: int): int
  decreases n
{
  if n < 10 then 1 else 1 + NumDigits(n / 10)
}

// parseFloat over one whitespace-free token, reduced to the four outcomes the
// kernel needs: positive finite, zero/negative/non-numeric, or non-finite
// (Infinity/underflow to zero). The scan mirrors ECMA-262 Str→Number: optional
// sign, integer digits, optional fraction, optional exponent, then stop at the
// first character that cannot continue the numeral; trailing garbage is
// ignored. An exponent marker without digits is ignored (the mantissa is the
// value). A token with no digit, a zero mantissa, a negative value, an
// overflow above the double maximum and an underflow to zero are not positive
// finite numbers. The two boundary magnitudes compare the decimal value with
// the exact double overflow and minimum-subnormal thresholds.
function Pow10(k: int): int
  decreases k
{ if k <= 0 then 1 else 10 * Pow10(k - 1) }

function Pow2(k: int): int
  decreases k
{ if k <= 0 then 1 else 2 * Pow2(k - 1) }

// 2^1024 - 2^970: the smallest magnitude that rounds to Infinity.
function OverflowBound(): int
{ 179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792 }

function AtOverflowBound(mant: int, frac: int, e: int): bool
{ if e >= frac then mant * Pow10(e - frac) >= OverflowBound()
  else mant >= OverflowBound() * Pow10(frac - e) }

// A magnitude of 10^-324 is positive only if it exceeds half the smallest
// positive subnormal, 2^-1075; at or below that midpoint it rounds to zero.
function AtUnderflowPositive(mant: int, d: int): bool
{ mant * Pow2(1075) > Pow10(323 + d) }

function FinishFloat(sign: int, mant: int, frac: int, anyDigit: bool,
                    expMag: int, expSign: int): NumParse
{
  if !anyDigit then NP_None
  else if mant == 0 then NP_NonPos
  else if sign < 0 then NP_NonPos
  else FinishFloat2(mant, frac, expMag, expSign)
}

function FinishFloat2(mant: int, frac: int, expMag: int, expSign: int): NumParse
{
  var e := expSign * expMag;
  var d := NumDigits(mant);
  var mag := e - frac + d - 1;
  if mag > 308 then NP_NonFin
  else if mag < -324 then NP_NonPos
  else if mag == 308 then (if AtOverflowBound(mant, frac, e) then NP_NonFin else NP_Pos)
  else if mag == -324 then (if AtUnderflowPositive(mant, d) then NP_Pos else NP_NonPos)
  else NP_Pos
}

// States: 0 start / sign seen, 1 integer digits, 2 after '.', 3 fraction digits,
// 4 after e/E, 5 exponent sign seen, 6 exponent digits.
function ScanFloat(s: seq<char>, i: int, st: int, sign: int, mant: int,
                  frac: int, expMag: int, expSign: int, anyDigit: bool): NumParse
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i >= |s| then FinishFloat(sign, mant, frac, anyDigit, expMag, expSign)
  else if st == 0 then
    if IsDigit(s[i]) then ScanFloat(s, i + 1, 1, sign, mant * 10 + DigitVal(s[i]), frac, 0, 1, true)
    else if s[i] == '.' then ScanFloat(s, i + 1, 2, sign, mant, frac, 0, 1, anyDigit)
    else if i == 0 && (s[i] == '+' || s[i] == '-') then
      ScanFloat(s, i + 1, 0, if s[i] == '-' then -1 else 1, mant, frac, 0, 1, anyDigit)
    else FinishFloat(sign, mant, frac, anyDigit, expMag, expSign)
  else if st == 1 then
    if IsDigit(s[i]) then ScanFloat(s, i + 1, 1, sign, mant * 10 + DigitVal(s[i]), frac, 0, 1, true)
    else if s[i] == '.' then ScanFloat(s, i + 1, 2, sign, mant, frac, 0, 1, anyDigit)
    else if s[i] == 'e' || s[i] == 'E' then ScanFloat(s, i + 1, 4, sign, mant, frac, 0, 1, anyDigit)
    else FinishFloat(sign, mant, frac, anyDigit, expMag, expSign)
  else if st == 2 then
    if IsDigit(s[i]) then ScanFloat(s, i + 1, 3, sign, mant * 10 + DigitVal(s[i]), frac + 1, 0, 1, true)
    else if s[i] == 'e' || s[i] == 'E' then ScanFloat(s, i + 1, 4, sign, mant, frac, 0, 1, anyDigit)
    else FinishFloat(sign, mant, frac, anyDigit, expMag, expSign)
  else if st == 3 then
    if IsDigit(s[i]) then ScanFloat(s, i + 1, 3, sign, mant * 10 + DigitVal(s[i]), frac + 1, 0, 1, true)
    else if s[i] == 'e' || s[i] == 'E' then ScanFloat(s, i + 1, 4, sign, mant, frac, 0, 1, anyDigit)
    else FinishFloat(sign, mant, frac, anyDigit, expMag, expSign)
  else if st == 4 then
    if s[i] == '+' then ScanFloat(s, i + 1, 5, sign, mant, frac, 0, 1, anyDigit)
    else if s[i] == '-' then ScanFloat(s, i + 1, 5, sign, mant, frac, 0, -1, anyDigit)
    else if IsDigit(s[i]) then ScanFloat(s, i + 1, 6, sign, mant, frac, DigitVal(s[i]), 1, anyDigit)
    else FinishFloat(sign, mant, frac, anyDigit, 0, 1)
  else if st == 5 then
    if IsDigit(s[i]) then ScanFloat(s, i + 1, 6, sign, mant, frac, DigitVal(s[i]), expSign, anyDigit)
    else FinishFloat(sign, mant, frac, anyDigit, 0, 1)
  else
    if IsDigit(s[i]) then ScanFloat(s, i + 1, 6, sign, mant, frac, expMag * 10 + DigitVal(s[i]), expSign, anyDigit)
    else FinishFloat(sign, mant, frac, anyDigit, expMag, expSign)
}

function ScanFloatToken(tok: seq<char>): NumParse { ScanFloat(tok, 0, 0, 1, 0, 0, 0, 1, false) }

function ScanNum(s: seq<char>, i: int, acc: int, any: bool): (int, int, bool)
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i >= |s| then (acc, i, any)
  else if IsDigit(s[i]) then ScanNum(s, i + 1, acc * 10 + DigitVal(s[i]), true)
  else (acc, i, any)
}

function ParseIntPrefix(s: seq<char>): OptInt
{
  if |s| == 0 then NoInt
  else if s[0] == '-' || s[0] == '+' then
    if !ScanNum(s[1..], 0, 0, false).2 then NoInt
    else if s[0] == '-' then HasInt(-ScanNum(s[1..], 0, 0, false).0)
    else HasInt(ScanNum(s[1..], 0, 0, false).0)
  else if IsDigit(s[0]) then HasInt(ScanNum(s, 0, 0, false).0)
  else NoInt
}

function Contains(s: seq<char>, sub: seq<char>): bool
  decreases |s|
{
  if |sub| == 0 then true
  else if |s| < |sub| then false
  else if s[0..|sub|] == sub then true
  else Contains(s[1..], sub)
}

function IsWordChar(c: char): bool {
  var x := c as int;
  (x >= 48 && x <= 57) || (x >= 65 && x <= 90) || (x >= 97 && x <= 122) || x == 95
}

function HasWordFrom(s: seq<char>, i: int, w: seq<char>): bool
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i >= |s| then false
  else if i + |w| > |s| then false
  else if s[i..i + |w|] == w
       && (i == 0 || !IsWordChar(s[i - 1]))
       && (i + |w| == |s| || !IsWordChar(s[i + |w|]))
  then true
  else HasWordFrom(s, i + 1, w)
}

function HasWord(s: seq<char>, w: seq<char>): bool
{ if |w| == 0 then true else HasWordFrom(s, 0, w) }

function HasIncoterm(s: seq<char>): bool
{
  var u := Upper(s);
  HasWord(u, "EXW") || HasWord(u, "FCA") || HasWord(u, "CPT") || HasWord(u, "CIP")
  || HasWord(u, "DAP") || HasWord(u, "DPU") || HasWord(u, "DDP") || HasWord(u, "FAS")
  || HasWord(u, "FOB") || HasWord(u, "CFR") || HasWord(u, "CIF")
}

function IsF20Char(c: char): bool {
  var x := c as int;
  (x >= 65 && x <= 90) || (x >= 48 && x <= 57) || c == '/' || c == '-'
}

function AllF20(s: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then true else IsF20Char(s[0]) && AllF20(s[1..])
}

function F20Ok(s: seq<char>): bool
{
  var u := Upper(s);
  |u| >= 1 && |u| <= 16 && AllF20(u)
}

function TokenEnd(s: seq<char>, i: int): int
  requires 0 <= i <= |s|
  decreases |s| - i
  ensures i <= TokenEnd(s, i) <= |s|
  ensures (i < |s| && !IsWsCode(s[i])) ==> i < TokenEnd(s, i)
{
  if i >= |s| then i
  else if IsWsCode(s[i]) then i
  else TokenEnd(s, i + 1)
}

function EmptySeq(): seq<seq<char>> { [] }

function SplitWsAt(s: seq<char>, i: int): seq<seq<char>>
  requires 0 <= i <= |s|
  decreases |s| - i
{
  var e := (if i < |s| && !IsWsCode(s[i]) then TokenEnd(s, i) else i + 1);
  if i >= |s| then EmptySeq()
  else if IsWsCode(s[i]) then SplitWsAt(s, i + 1)
  else [s[i..e]] + SplitWsAt(s, e)
}

function SplitWs(s: seq<char>): seq<seq<char>> { SplitWsAt(s, 0) }

function Tok(parts: seq<seq<char>>, i: int): seq<char>
  requires 0 <= i
{ if i < |parts| then parts[i] else [] }

function IsIso(c: seq<char>): bool
{
  c == "AED"|| c == "AFN"|| c == "ALL"|| c == "AMD"|| c == "ANG"|| c == "AOA"|| c == "ARS"
  || c == "AUD"|| c == "AWG"|| c == "AZN"|| c == "BAM"|| c == "BBD"|| c == "BDT"|| c == "BGN"
  || c == "BHD"|| c == "BMD"|| c == "BND"|| c == "BOB"|| c == "BRL"|| c == "BSD"|| c == "BTN"
  || c == "BWP"|| c == "BYN"|| c == "BZD"|| c == "CAD"|| c == "CDF"|| c == "CHF"|| c == "CLP"
  || c == "CNY"|| c == "COP"|| c == "CRC"|| c == "CUP"|| c == "CVE"|| c == "CZK"|| c == "DJF"
  || c == "DKK"|| c == "DOP"|| c == "DZD"|| c == "EGP"|| c == "ERN"|| c == "ETB"|| c == "EUR"
  || c == "FJD"|| c == "GBP"|| c == "GEL"|| c == "GHS"|| c == "GMD"|| c == "GTQ"|| c == "GYD"
  || c == "HKD"|| c == "HNL"|| c == "HRK"|| c == "HTG"|| c == "HUF"|| c == "IDR"|| c == "ILS"
  || c == "INR"|| c == "IQD"|| c == "IRR"|| c == "ISK"|| c == "JMD"|| c == "JOD"|| c == "JPY"
  || c == "KES"|| c == "KGS"|| c == "KHR"|| c == "KRW"|| c == "KWD"|| c == "KYD"|| c == "KZT"
  || c == "LAK"|| c == "LBP"|| c == "LKR"|| c == "LYD"|| c == "MAD"|| c == "MDL"|| c == "MKD"
  || c == "MNT"|| c == "MOP"|| c == "MRU"|| c == "MUR"|| c == "MVR"|| c == "MWK"|| c == "MXN"
  || c == "MYR"|| c == "MZN"|| c == "NAD"|| c == "NGN"|| c == "NIO"|| c == "NOK"|| c == "NPR"
  || c == "NZD"|| c == "OMR"|| c == "PAB"|| c == "PEN"|| c == "PGK"|| c == "PHP"|| c == "PKR"
  || c == "PLN"|| c == "PYG"|| c == "QAR"|| c == "RON"|| c == "RSD"|| c == "RUB"|| c == "SAR"
  || c == "SBD"|| c == "SCR"|| c == "SDG"|| c == "SEK"|| c == "SGD"|| c == "SHP"|| c == "SLL"
  || c == "SOS"|| c == "SRD"|| c == "STN"|| c == "SVC"|| c == "SYP"|| c == "SZL"|| c == "THB"
  || c == "TJS"|| c == "TMT"|| c == "TND"|| c == "TOP"|| c == "TRY"|| c == "TTD"|| c == "TWD"
  || c == "TZS"|| c == "UAH"|| c == "UGX"|| c == "USD"|| c == "UYU"|| c == "UZS"|| c == "VES"
  || c == "VND"|| c == "VUV"|| c == "WST"|| c == "XAF"|| c == "XCD"|| c == "XOF"|| c == "XPF"
  || c == "YER"|| c == "ZAR"|| c == "ZMW"
}

function Iss(field: seq<char>, message: seq<char>, citation: seq<char>): Issue
{ Issue(field, message, citation) }

function ErrR(field: seq<char>, lbl: seq<char>, value: seq<char>, rule: seq<char>,
             issue: seq<char>, err: Issue): FieldResult
{ FieldResult(field, lbl, Shown(value), Err, rule, issue, [], [err], []) }

function Shown(v: seq<char>): seq<char> { if |v| == 0 then "(empty)" else v }

function WarnR(field: seq<char>, lbl: seq<char>, value: seq<char>, rule: seq<char>,
             issue: seq<char>, warn: Issue): FieldResult
{ FieldResult(field, lbl, Shown(value), Warn, rule, issue, [], [], [warn]) }

function OkR(field: seq<char>, lbl: seq<char>, value: seq<char>, rule: seq<char>): FieldResult
{ FieldResult(field, lbl, Shown(value), Ok, rule, "", [], [], []) }

function SkipR(field: seq<char>, lbl: seq<char>, value: seq<char>, rule: seq<char>): FieldResult
{ FieldResult(field, lbl, Shown(value), Skip, rule, "", [], [], []) }

function Miss(field: seq<char>, lbl: seq<char>, rule: seq<char>, issue: seq<char>,
              msg: seq<char>, cit: seq<char>): FieldResult
{ ErrR(field, lbl, "(empty)", rule, issue, Iss(field, msg, cit)) }

function Fr20(t: seq<char>): FieldResult
{
  if Empty(t) then Miss("20", "DC Number", "Max 16 chars, A-Z 0-9 / -", "Missing mandatory field",
                 "Field 20 (DC Number) is missing.", "UCP 600 Art.1 / MT700 mandatory")
  else if !F20Ok(t) then ErrR("20", "DC Number", t, "Max 16 chars, A-Z 0-9 / -", "Invalid format",
                 Iss("20", "Field 20 contains invalid characters or exceeds 16 chars: \"" + t + "\"",
                     "SWIFT MT700 Field 20 spec"))
  else OkR("20", "DC Number", t, "Max 16 chars, A-Z 0-9 / -")
}

function Fr40A(t: seq<char>): FieldResult
{
  if Empty(t) then Miss("40A", "Form of DC",
                 "IRREVOCABLE | IRREVOCABLE TRANSFERABLE | IRREVOCABLE STANDBY", "Missing",
                 "Field 40A (Form of DC) is missing.", "UCP 600 Art.3 / MT700 mandatory")
  else OkR("40A", "Form of DC", t, "ICC-recognised form")
}

function Fr31C(t: seq<char>, asOf: OptDate): FieldResult
{
  var d := ParseYY(t);
  if Empty(t) then Miss("31C", "Date of Issue", "YYMMDD format", "Missing",
                 "Field 31C (Date of Issue) is missing.", "MT700 mandatory")
  else if d.NoDate? then ErrR("31C", "Date of Issue", t, "YYMMDD format", "Invalid date",
                    Iss("31C", "Field 31C: \"" + t + "\" is not a valid YYMMDD date.", "MT700 date format"))
  else if asOf.HasDate? && d.d < asOf.d then
    WarnR("31C", "Date of Issue", t, "Date must be today or future", "Date in past",
      Iss("31C", "Field 31C: Issue date " + t + " appears to be in the past.", "Operational check"))
  else if !asOf.HasDate? then
    SkipR("31C", "Date of Issue", t, "Valid YYMMDD (past-date check needs as_of_date)")
  else OkR("31C", "Date of Issue", t, "Valid YYMMDD")
}

function Fr31DDate(t: seq<char>, issue: OptDate): FieldResult
{
  var d := ParseYY(t);
  if Empty(t) then Miss("31D Date", "Date of Expiry", "YYMMDD, after issue date", "Missing",
                 "Field 31D (Date of Expiry) is missing.", "UCP 600 Art.6(a) / MT700 mandatory")
  else if d.NoDate? then ErrR("31D Date", "Date of Expiry", t, "Valid YYMMDD", "Invalid date",
                    Iss("31D Date", "Field 31D date \"" + t + "\" is not a valid YYMMDD date.", "UCP 600 Art.6"))
  else if issue.HasDate? && d.d <= issue.d then
    ErrR("31D Date", "Date of Expiry", t, "Must be after Field 31C", "Expiry <= Issue date",
      Iss("31D Date", "Field 31D: Expiry date must be after the issue date (Field 31C).", "UCP 600 Art.6(a)"))
  else OkR("31D Date", "Date of Expiry", t, "After issue date")
}

function Fr31DPlace(t: seq<char>): FieldResult
{
  if Empty(t) then Miss("31D Place", "Place of Expiry", "Place text required", "Missing",
                 "Field 31D: Place of Expiry is required.", "UCP 600 Art.6(a)(ii)")
  else OkR("31D Place", "Place of Expiry", t, "Place specified")
}

function Fr32B(t: seq<char>): FieldResult
{
  var parts := SplitWs(t);
  var ccy := Upper(Tok(parts, 0));
  var amt := ScanFloatToken(Tok(parts, 1));
  if Empty(t) then Miss("32B", "Currency/Amount", "ISO 4217 + numeric amount", "Missing",
                 "Field 32B (Currency/Amount) is missing.", "MT700 mandatory")
  else if !IsIso(ccy) then
    ErrR("32B", "Currency/Amount", t, "Valid ISO 4217 code", "Unknown currency",
      Iss("32B", "Field 32B: \"" + ccy + "\" is not a recognised ISO 4217 currency code.", "ISO 4217"))
  else if !amt.NP_Pos? then
    ErrR("32B", "Currency/Amount", t, "Positive numeric amount", "Invalid amount",
      Iss("32B", "Field 32B: Amount is missing or non-positive.", "MT700 spec"))
  else OkR("32B", "Currency/Amount", t, "Valid CCY + amount")
}

function Fr41Bank(t: seq<char>): FieldResult
{
  if Empty(t) then Miss("41 Bank", "Available With", "Bank name or ANY BANK", "Missing",
                 "Field 41: Available With (bank) is missing.", "UCP 600 Art.6(b)")
  else OkR("41 Bank", "Available With", t, "Bank specified")
}

function Fr41By(bank: seq<char>, pay: seq<char>): FieldResult
{
  if Empty(pay) then Miss("41 By", "Available By",
                 "BY PAYMENT/ACCEPTANCE/NEGOTIATION/DEF PAYMENT", "Missing",
                 "Field 41: Available By (payment method) is missing.", "UCP 600 Art.6(b)")
  else if pay == "BY NEGOTIATION" && bank != "" && Upper(bank) != "ANY BANK" && bank == "" then
    WarnR("41 By", "Available By", pay, "By Negotiation -- bank should be specified", "Review",
      Iss("41 By", "Field 41: Credit available by negotiation -- typically available with ANY BANK or a named bank.", "UCP 600 Art.6(b)"))
  else OkR("41 By", "Available By", pay, "Valid payment method")
}

function Fr42(t: seq<char>, pay: seq<char>): FieldResult
{
  if (pay == "BY ACCEPTANCE" || pay == "BY DEF PAYMENT") && Empty(t) then
    ErrR("42", "Drafts At", "(empty)", "Required for Acceptance/Def Payment", "Missing tenor",
      Iss("42", "Field 42: Drafts At is required when Available By Acceptance or Def Payment.", "UCP 600 Art.6 / MT700 conditional"))
  else if !Empty(t) then OkR("42", "Drafts At", t, "Tenor specified")
  else SkipR("42", "Drafts At", "(not required)", "N/A for Payment/Negotiation")
}

function Fr43P(t: seq<char>): FieldResult
{
  if Empty(t) then WarnR("43P", "Partial Shipments", "(empty)", "ALLOWED | NOT ALLOWED", "Not specified",
    Iss("43P", "Field 43P (Partial Shipments) not specified -- defaults to ALLOWED under UCP 600.", "UCP 600 Art.31(a)"))
  else OkR("43P", "Partial Shipments", t, "Valid value")
}

function Fr43T(t: seq<char>): FieldResult
{
  if Empty(t) then WarnR("43T", "Transhipment", "(empty)", "ALLOWED | NOT ALLOWED", "Not specified",
    Iss("43T", "Field 43T (Transhipment) not specified -- defaults to ALLOWED under UCP 600 Art.19-25.", "UCP 600 Art.20(c)"))
  else OkR("43T", "Transhipment", t, "Valid value")
}

function Fr44A(t: seq<char>): FieldResult
{
  if Empty(t) then WarnR("44A", "Port of Loading", "(empty)", "Recommended", "Not specified",
    Iss("44A", "Field 44A (Port of Loading) not specified.", "ISBP 821 / operational best practice"))
  else OkR("44A", "Port of Loading", t, "Specified")
}

function Fr44B(t: seq<char>): FieldResult
{
  if Empty(t) then WarnR("44B", "Port of Discharge", "(empty)", "Recommended", "Not specified",
    Iss("44B", "Field 44B (Port of Discharge) not specified.", "ISBP 821 / operational best practice"))
  else OkR("44B", "Port of Discharge", t, "Specified")
}

function Fr44C(t: seq<char>, issue: OptDate, expiry: OptDate): FieldResult
{
  var d := ParseYY(t);
  if Empty(t) then SkipR("44C", "Latest Shipment", "(not specified)", "Optional -- may use 44D period instead")
  else if d.NoDate? then ErrR("44C", "Latest Shipment", "", "Valid YYMMDD", "Invalid date",
                    Iss("44C", "Field 44C: \"" + t + "\" is not a valid YYMMDD date.", "MT700 spec"))
  else if expiry.HasDate? && d.d > expiry.d then
    ErrR("44C", "Latest Shipment", t, "Must be before expiry (31D)", "After expiry",
      Iss("44C", "Field 44C: Latest Shipment date is after the Expiry date -- impossible.", "UCP 600 Art.6 / operational"))
  else if issue.HasDate? && d.d < issue.d then
    ErrR("44C", "Latest Shipment", t, "Must be after issue (31C)", "Before issue date",
      Iss("44C", "Field 44C: Latest Shipment date is before the Issue date.", "Operational check"))
  else OkR("44C", "Latest Shipment", t, "Valid date sequence")
}

function Fr45A(t: seq<char>): FieldResult
{
  if Empty(t) then Miss("45A", "Description of Goods", "Required -- describe goods clearly", "Missing",
                 "Field 45A (Description of Goods) is missing.", "UCP 600 Art.18(a)(iii) / MT700 mandatory")
  else if !HasIncoterm(t) then
    WarnR("45A", "Description of Goods", Take(t, 40) + "...", "Incoterm recommended", "No Incoterm detected",
      Iss("45A", "Field 45A: No Incoterm detected. Consider specifying trade terms (e.g. CIF, FOB) for clarity.", "ISBP 821 / ICC guidance"))
  else OkR("45A", "Description of Goods", Take(t, 40) + "...", "Goods described with Incoterm")
}

function Fr46A(t: seq<char>): FieldResult
{
  var up := Upper(t);
  var mi := Contains(up, "INVOICE");
  var mt := Contains(up, "BILL OF LADING") || Contains(up, "AIRWAY BILL") || Contains(up, "AWB")
    || Contains(up, "SEA WAYBILL") || Contains(up, "TRANSPORT DOCUMENT") || Contains(up, "MULTIMODAL");
  var mp := Contains(up, "PACKING");
  var miss := (if mi then 0 else 1) + (if mt then 0 else 1) + (if mp then 0 else 1);
  var docs := [!mi, !mt, !mp];
  var warns := (if !mi then [Iss("46A", "Field 46A: Commercial Invoice not detected -- typically required under UCP 600.", "UCP 600 Art.18")] else [])
    + (if !mt then [Iss("46A", "Field 46A: Transport document (B/L, AWB) not detected -- typically required.", "UCP 600 Art.19-25")] else [])
    + (if !mp then [Iss("46A", "Field 46A: Packing List not detected -- commonly required.", "ISBP 821 best practice")] else []);
  var val := Take(t, 50) + "...";
  var issue := if miss == 0 then "" else IntToString(miss) + " common doc(s) not detected";
  if Empty(t) then Miss("46A", "Documents Required", "Required", "Missing",
                 "Field 46A (Documents Required) is missing.", "UCP 600 Art.18 / MT700 mandatory")
  else if miss > 1 then
    FieldResult("46A", "Documents Required", Shown(val), Warn, "Invoice + transport doc + packing list expected", issue, docs, [], warns)
  else
    FieldResult("46A", "Documents Required", Shown(val), Ok, "Invoice + transport doc + packing list expected", issue, docs, [], warns)
}

function IntOrMinusOne(p: OptInt): int {
  if p.NoInt? then -1 else match p case HasInt(v) => v case NoInt => -1
}

function Fr48(t: seq<char>): FieldResult
{
  var v := IntOrMinusOne(ParseIntPrefix(t));
  if v < 1 then
    ErrR("48", "Presentation Period", t, "Positive integer", "Invalid value",
      Iss("48", "Field 48: Presentation period must be a positive number of days.", "UCP 600 Art.14(c)"))
  else if v > 21 then
    WarnR("48", "Presentation Period", IntToString(v) + " days", "UCP 600 max is 21 days", "Exceeds 21-day rule",
      Iss("48", "Field 48: Presentation period is " + IntToString(v) + " days -- UCP 600 Art.14(c) sets a maximum of 21 days. Presentation after 21 days may be rejected.", "UCP 600 Art.14(c)"))
  else OkR("48", "Presentation Period", IntToString(v) + " days", "Within UCP 600 Art.14(c) limit")
}

function Fr49(t: seq<char>): FieldResult
{
  if Empty(t) then Miss("49", "Confirmation", "CONFIRM | MAY ADD | WITHOUT", "Missing",
                 "Field 49 (Confirmation Instructions) is missing.", "MT700 mandatory / UCP 600 Art.8")
  else OkR("49", "Confirmation", t, "Valid instruction")
}

function Fr50(t: seq<char>): FieldResult
{
  if Empty(t) then Miss("50", "Applicant", "Required", "Missing",
                 "Field 50 (Applicant) is missing.", "MT700 mandatory")
  else OkR("50", "Applicant", t, "Specified")
}

function Fr59(t: seq<char>): FieldResult
{
  if Empty(t) then Miss("59", "Beneficiary", "Required", "Missing",
                 "Field 59 (Beneficiary) is missing.", "MT700 mandatory")
  else OkR("59", "Beneficiary", t, "Specified")
}

function Tr(s: Slot): seq<char> { if s.isStr then Trim(s.text) else "" }

function AsOfDate(r: RawIn): OptDate
{ if r.asOf.isStr then ParseYY(Trim(r.asOf.text)) else NoDate }

function FrAt(r: RawIn, k: int): FieldResult
{
  if k == 0 then Fr20(Tr(r.f20))
  else if k == 1 then Fr40A(Tr(r.f40a))
  else if k == 2 then Fr31C(Tr(r.f31c), AsOfDate(r))
  else if k == 3 then Fr31DDate(Tr(r.f31dDate), ParseYY(Tr(r.f31c)))
  else if k == 4 then Fr31DPlace(Tr(r.f31dPlace))
  else if k == 5 then Fr32B(Tr(r.f32b))
  else if k == 6 then Fr41Bank(Tr(r.f41Bank))
  else if k == 7 then Fr41By(Tr(r.f41Bank), Tr(r.f41By))
  else if k == 8 then Fr42(Tr(r.f42), Tr(r.f41By))
  else if k == 9 then Fr43P(Tr(r.f43p))
  else if k == 10 then Fr43T(Tr(r.f43t))
  else if k == 11 then Fr44A(Tr(r.f44a))
  else if k == 12 then Fr44B(Tr(r.f44b))
  else if k == 13 then Fr44C(Tr(r.f44c), ParseYY(Tr(r.f31c)), ParseYY(Tr(r.f31dDate)))
  else if k == 14 then Fr45A(Tr(r.f45a))
  else if k == 15 then Fr46A(Tr(r.f46a))
  else if k == 16 then Fr48(Tr(r.f48))
  else if k == 17 then Fr49(Tr(r.f49))
  else if k == 18 then Fr50(Tr(r.f50))
  else Fr59(Tr(r.f59))
}

function FieldId(k: int): seq<char>
{
  if k == 0 then "20" else if k == 1 then "40A" else if k == 2 then "31C"
  else if k == 3 then "31D Date" else if k == 4 then "31D Place" else if k == 5 then "32B"
  else if k == 6 then "41 Bank" else if k == 7 then "41 By" else if k == 8 then "42"
  else if k == 9 then "43P" else if k == 10 then "43T" else if k == 11 then "44A"
  else if k == 12 then "44B" else if k == 13 then "44C" else if k == 14 then "45A"
  else if k == 15 then "46A" else if k == 16 then "48" else if k == 17 then "49"
  else if k == 18 then "50" else "59"
}

function FrPrefix(r: RawIn, i: int): seq<FieldResult>
  requires 0 <= i
  decreases i
{
  if i == 0 then [] else FrPrefix(r, i - 1) + [FrAt(r, i - 1)]
}

function FrAll(r: RawIn): seq<FieldResult> { FrPrefix(r, 20) }

lemma FrPrefixLen(r: RawIn, i: int)
  requires 0 <= i
  ensures |FrPrefix(r, i)| == i
{
  if i > 0 { FrPrefixLen(r, i - 1); }
}

function CountErr(fs: seq<FieldResult>): int
  decreases |fs|
{
  if |fs| == 0 then 0 else (if fs[0].status == Err then 1 else 0) + CountErr(fs[1..])
}

function CountWarn(fs: seq<FieldResult>): int
  decreases |fs|
{
  if |fs| == 0 then 0 else (if fs[0].status == Warn then 1 else 0) + CountWarn(fs[1..])
}

function CountSkip(fs: seq<FieldResult>): int
  decreases |fs|
{
  if |fs| == 0 then 0 else (if fs[0].status == Skip then 1 else 0) + CountSkip(fs[1..])
}

function CountOk(fs: seq<FieldResult>): int
  decreases |fs|
{
  if |fs| == 0 then 0 else (if fs[0].status == Ok then 1 else 0) + CountOk(fs[1..])
}

function CountDocMiss(fs: seq<FieldResult>): int
  decreases |fs|
{
  if |fs| == 0 then 0 else |fs[0].docMiss| + CountDocMiss(fs[1..])
}

function SumErrs(fs: seq<FieldResult>): int
  decreases |fs|
{
  if |fs| == 0 then 0 else |fs[0].errs| + SumErrs(fs[1..])
}

function SumWarns(fs: seq<FieldResult>): int
  decreases |fs|
{
  if |fs| == 0 then 0 else |fs[0].warns| + SumWarns(fs[1..])
}

function EarnedAcc(fs: seq<FieldResult>, i: int): int
  requires 0 <= i <= |fs|
  decreases i
{
  if i == 0 then 0
  else EarnedAcc(fs, i - 1) +
       (if fs[i - 1].status == Ok then 2 * Weight(fs[i - 1].field)
        else if fs[i - 1].status == Warn then Weight(fs[i - 1].field) else 0)
}

function Earned2(fs: seq<FieldResult>): int { EarnedAcc(fs, |fs|) }

function ConcatErrs(fs: seq<FieldResult>): seq<Issue>
  decreases |fs|
{
  if |fs| == 0 then [] else fs[0].errs + ConcatErrs(fs[1..])
}

function ConcatWarns(fs: seq<FieldResult>): seq<Issue>
  decreases |fs|
{
  if |fs| == 0 then [] else fs[0].warns + ConcatWarns(fs[1..])
}

function Verdict(score: int): seq<char>
{
  if score >= 80 then "compliant"
  else if score >= 60 then "marginal"
  else "non_compliant"
}

function Weight(field: seq<char>): int
{
  if field == "20" then 10
  else if field == "40A" then 8
  else if field == "31C" then 8
  else if field == "31D Date" then 9
  else if field == "31D Place" then 5
  else if field == "32B" then 8
  else if field == "41 Bank" then 6
  else if field == "41 By" then 6
  else if field == "42" then 5
  else if field == "43P" then 4
  else if field == "43T" then 4
  else if field == "44A" then 3
  else if field == "44B" then 3
  else if field == "44C" then 5
  else if field == "45A" then 7
  else if field == "46A" then 8
  else if field == "48" then 5
  else if field == "49" then 5
  else if field == "50" then 5
  else if field == "59" then 5
  else 0
}
lemma FrAtFieldAll(r: RawIn)
  ensures forall k :: 0 <= k < 20 ==> FrAt(r, k).field == FieldId(k)
{
  var k := 0;
  while k < 20
    invariant 0 <= k <= 20
    invariant forall j :: 0 <= j < k ==> FrAt(r, j).field == FieldId(j)
    decreases 20 - k
  {
    if k == 0 { assert FrAt(r, 0).field == "20"; }
    else if k == 1 { assert FrAt(r, 1).field == "40A"; }
    else if k == 2 { assert FrAt(r, 2).field == "31C"; }
    else if k == 3 { assert FrAt(r, 3).field == "31D Date"; }
    else if k == 4 { assert FrAt(r, 4).field == "31D Place"; }
    else if k == 5 { assert FrAt(r, 5).field == "32B"; }
    else if k == 6 { assert FrAt(r, 6).field == "41 Bank"; }
    else if k == 7 { assert FrAt(r, 7).field == "41 By"; }
    else if k == 8 { assert FrAt(r, 8).field == "42"; }
    else if k == 9 { assert FrAt(r, 9).field == "43P"; }
    else if k == 10 { assert FrAt(r, 10).field == "43T"; }
    else if k == 11 { assert FrAt(r, 11).field == "44A"; }
    else if k == 12 { assert FrAt(r, 12).field == "44B"; }
    else if k == 13 { assert FrAt(r, 13).field == "44C"; }
    else if k == 14 { assert FrAt(r, 14).field == "45A"; }
    else if k == 15 { assert FrAt(r, 15).field == "46A"; }
    else if k == 16 { assert FrAt(r, 16).field == "48"; }
    else if k == 17 { assert FrAt(r, 17).field == "49"; }
    else if k == 18 { assert FrAt(r, 18).field == "50"; }
    else { assert FrAt(r, 19).field == "59"; }
    k := k + 1;
  }
}

lemma ConcatErrsLen(fs: seq<FieldResult>)
  ensures |ConcatErrs(fs)| == SumErrs(fs)
{
  if |fs| == 0 {
  } else {
    assert |ConcatErrs(fs)| == |fs[0].errs| + |ConcatErrs(fs[1..])|;
    assert SumErrs(fs) == |fs[0].errs| + SumErrs(fs[1..]);
    ConcatErrsLen(fs[1..]);
  }
}

lemma ConcatWarnsLen(fs: seq<FieldResult>)
  ensures |ConcatWarns(fs)| == SumWarns(fs)
{
  if |fs| == 0 {
  } else {
    assert |ConcatWarns(fs)| == |fs[0].warns| + |ConcatWarns(fs[1..])|;
    assert SumWarns(fs) == |fs[0].warns| + SumWarns(fs[1..]);
    ConcatWarnsLen(fs[1..]);
  }
}

lemma CountsSum4(fs: seq<FieldResult>)
  decreases |fs|
  ensures CountErr(fs) + CountWarn(fs) + CountSkip(fs) + CountOk(fs) == |fs|
{
  if |fs| == 0 {
  } else {
    assert CountErr(fs) == (if fs[0].status == Err then 1 else 0) + CountErr(fs[1..]);
    assert CountWarn(fs) == (if fs[0].status == Warn then 1 else 0) + CountWarn(fs[1..]);
    assert CountSkip(fs) == (if fs[0].status == Skip then 1 else 0) + CountSkip(fs[1..]);
    assert CountOk(fs) == (if fs[0].status == Ok then 1 else 0) + CountOk(fs[1..]);
    CountsSum4(fs[1..]);
  }
}

lemma FrAllLen(r: RawIn)
  ensures |FrAll(r)| == 20
{
  FrPrefixLen(r, 20);
}

// Witness lemmas: concrete values derived by hand from the kernel arithmetic.
lemma ScoreRoundingWitness()
  ensures RoundDiv(114 * 100, 119) == 96
  ensures RoundDiv(35 * 50, 119) == 15
  ensures RoundDiv(0, 119) == 0
{ }

lemma CountWitness()
  ensures SumErrs([ErrR("20", "DC Number", "", "r", "i", Iss("20", "m", "c"))]) == 1
  ensures SumWarns([WarnR("43P", "Partial Shipments", "", "r", "i",
                    Iss("43P", "m", "c"))]) == 1
  ensures CountErr([ErrR("20", "DC Number", "", "r", "i", Iss("20", "m", "c"))]) == 1
  ensures CountWarn([WarnR("43P", "Partial Shipments", "", "r", "i",
                    Iss("43P", "m", "c"))]) == 1
  ensures CountSkip([SkipR("42", "Drafts At", "(not required)", "r")]) == 1
  ensures CountDocMiss([FieldResult("46A", "Documents Required", "x", Ok, "r", "", [false, true, false], [], [])]) == 3
{ }

method TwinCompute(r: RawIn) returns (o: Out)
  ensures 0 <= o.score // SPEC S1
  ensures o.total_points == 119 // SPEC S2
  ensures o.compliant == (o.score >= 80) // SPEC S3
  ensures o.verdict == (if o.score >= 80 then "compliant" else if o.score >= 60 then "marginal" else "non_compliant") // SPEC S4
  ensures o.error_count == SumErrs(o.field_results) // SPEC S5
  ensures o.warning_count == SumWarns(o.field_results) // SPEC S6
  ensures o.skip_count == CountSkip(o.field_results) // SPEC S7
  ensures CountErr(o.field_results) + CountWarn(o.field_results) + CountSkip(o.field_results) + CountOk(o.field_results) == 20 // SPEC S8
  ensures o.earned2 == Earned2(o.field_results) // SPEC S9
  ensures o.score == RoundDiv(o.earned2 * 50, o.total_points) // SPEC S10
  ensures |o.errors| == o.error_count // SPEC S11
  ensures |o.warnings| == o.warning_count // SPEC S12
  ensures |o.field_results| == 20 // SPEC S13
{
  FrAllLen(r);
  FrAtFieldAll(r);
  var fs := FrAll(r);
  assert |fs| == 20;
  var errs := ConcatErrs(fs);
  var warns := ConcatWarns(fs);
  var earned := 0;
  var i := 0;
  while i < 20
    invariant 0 <= i <= 20
    invariant |fs| == 20
    invariant earned == EarnedAcc(fs, i)
    invariant earned >= 0
    decreases 20 - i
  {
    if fs[i].status == Ok { earned := earned + 2 * Weight(fs[i].field); }
    else if fs[i].status == Warn { earned := earned + Weight(fs[i].field); }
    i := i + 1;
  }
  assert earned == EarnedAcc(fs, 20);
  assert earned >= 0;
  assert earned == Earned2(fs);
  ConcatErrsLen(fs);
  ConcatWarnsLen(fs);
  CountsSum4(fs);
  assert CountErr(fs) + CountWarn(fs) + CountSkip(fs) + CountOk(fs) == 20;
  assert |ConcatErrs(fs)| == SumErrs(fs);
  assert |ConcatWarns(fs)| == SumWarns(fs);
  var score := (earned * 100 + 119) / 238;
  return Out(score, Verdict(score), score >= 80, SumErrs(fs), SumWarns(fs), earned, 119, CountSkip(fs), errs, warns, fs);
}

method TwinComputeFull(r: RawIn) returns (o: Out)
{
  o := TwinCompute(r);
}

method AssertSpec(r: RawIn)
{
  var o := TwinCompute(r);
  assert 0 <= o.score;
  assert o.total_points == 119;
  assert o.compliant == (o.score >= 80);
  assert o.error_count == SumErrs(o.field_results);
  assert o.warning_count == SumWarns(o.field_results);
  assert o.skip_count == CountSkip(o.field_results);
  assert CountErr(o.field_results) + CountWarn(o.field_results) + CountSkip(o.field_results) + CountOk(o.field_results) == 20;
  assert o.earned2 == Earned2(o.field_results);
  assert o.score == RoundDiv(o.earned2 * 50, o.total_points);
  assert |o.errors| == o.error_count;
  assert |o.warnings| == o.warning_count;
  assert |o.field_results| == 20;
}

// Upper-casing is modelled for ASCII only, and substring lengths are counted
// in characters, so a DC number, currency/amount, goods description or
// documents field holding a non-ASCII character is not modelled. The
// presentation period is read by parseInt into an IEEE-754 double; a positive
// value above 2^53 - 1 can round and is printed in the double's shortest
// decimal form, so it is not modelled by exact integers either.
predicate HasNonAscii(s: seq<char>)
{
  exists i :: 0 <= i < |s| && s[i] as int > 127
}

predicate Outside(r: RawIn)
{
  HasNonAscii(Tr(r.f20)) || HasNonAscii(Tr(r.f32b))
  || HasNonAscii(Tr(r.f45a)) || HasNonAscii(Tr(r.f46a))
  || IntOrMinusOne(ParseIntPrefix(Tr(r.f48))) > 9007199254740991
}
