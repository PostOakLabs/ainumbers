// ERC-8056 multiplier reconciler twin. Limit first: the computer's
// rounding itself is not proved. The driver supplies it as a function
// fl: Rat -> FVal, where Rat is an exact rational (sign, numerator,
// denominator) and FVal is a tagged binary64 value (NaN, signed
// Infinity, or sign, mantissa and exponent with value
// mantissa * 2^exponent). Every arithmetic step the tool performs is
// worked out exactly in the model and then passed through fl, in the
// tool's own order: the multiplier ratio division, the subtraction
// from the declared ratio, the conversion of the raw amount, the
// scaled multiplication, each multiplication inside the power-of-ten
// computation, and the final division. Parsing a number, whether a
// JSON number or a multiplier string, is also fl of its exact decimal
// value. Nothing about fl itself is assumed or proved; every check,
// refusal, discrepancy and verdict is proved for every covered input
// and every fl, as rules around the values fl returns. The driver
// passes in the rounding the computer itself performs, wrapped only
// in conversion between exact rationals and binary64 values.
//
// Covered domain, stated next: TwinCompute has no requires, checks
// Covered(pp) itself, and returns the separate result Outside exactly
// when Covered(pp) is false. Covered inputs are plain tagged data
// (null, undefined, boolean, number by its decimal text, string,
// array, object), every string and object key plain ASCII of at most
// 512 characters, nesting at most 32 deep, object keys unique, an
// event_log array of at most 1000 entries, and ex_date values that
// are not arrays or objects. BigInt, Symbol and function values,
// class instances, getters, proxies and assigned extra properties on
// arrays are outside the covered domain and return Outside rather
// than a proved kernel result. Within the covered domain no output
// field is left out: both modes, every verdict, refusal and invalid
// list, the computed and declared amounts, the ratio fields, the
// event count, the discrepancies, the compliance flags and the
// thrown TypeError messages are all in the proof.
//
// Faults modelled as-is: missing raw balances, a missing declared
// type or ex_date, and event entries with no ex_date raise no
// discrepancy, so a ratio match with one dateless event entry
// reconciles with raw_balance_invariant null. A non-number current
// multiplier is reported as invalid_prior_multiplier. Duplicate
// ex_dates are flagged whatever the entries say, an unrelated event
// date reconciles when no declared ex_date is given, only the last
// entry is compared with the declared ex_date, and monotonicity is
// string order, so numeric ex_dates 10 then 9 are non-monotonic. In
// scaled_ui mode the mere presence of interest_bearing_config, even
// null, refuses, as does any extension text containing "interest"
// such as "disinterest"; both multipliers and both timestamps are
// validated even when not in force; negative and infinite multipliers
// are accepted; the declared UI amount is compared as exact text, so
// "5.0" mismatches a computed "5"; and a scaled_ui value that is not
// an object is treated as an empty configuration and reported
// invalid field by field.

datatype Pair = Pair(k: string, v: JVal)
datatype JVal = JNull | JUndef | JBool(b: bool) | JNum(t: string)
              | JStr(s: string) | JArr(items: seq<JVal>)
              | JObj(pairs: seq<Pair>) | JOther
datatype Rat = Rat(neg: bool, num: nat, den: nat)
datatype FVal = FNaN | FInf(neg: bool)
              | FFin(neg: bool, mant: nat, exp: int)
datatype OptStr = OSNone | OSStr(s: string)
datatype OptBool = OBNone | OBVal(b: bool)
datatype OptInt = OINone | OIVal(n: int)
datatype OptVal = OVNone | OVVal(v: JVal)
datatype OptF = OFNone | OFVal(f: FVal)
datatype Out = Outside
  | Done(error: OptStr, mode: OptStr, verdict: string,
         refusal_reason: OptStr, discrepancies: seq<string>,
         multiplier_in_force: OptStr, effective_multiplier: OptVal,
         computed_ui_amount: OptStr, declared_ui_amount: OptStr,
         ui_amount_match: OptBool, declared_action_type: OptVal,
         expected_ratio: OptF, computed_ratio: OptF,
         ratio_match: OptBool, raw_balance_invariant: OptBool,
         event_count: OptInt, compliance_flags: seq<string>)
datatype Scan = Scan(val: int, rest: string, count: nat)
datatype DecParts = DecBad | DecOk(neg: bool, mant: int, frac: nat,
                                   expo: int, digits: nat)

function {:opaque} Pow10Int(n: nat): int
  ensures Pow10Int(n) > 0
  decreases n
{ if n == 0 then 1 else 10 * Pow10Int(n - 1) }
function {:opaque} Pow2Int(n: nat): int
  ensures Pow2Int(n) > 0
  decreases n
{ if n == 0 then 1 else 2 * Pow2Int(n - 1) }
function IsDigit(c: char): bool { '0' <= c && c <= '9' }
function IsAsciiStr(s: string): bool
  decreases |s|
{ if |s| == 0 then true else s[0] as int <= 127 && IsAsciiStr(s[1..]) }
function LowerChar(c: char): char
{ if 'A' <= c && c <= 'Z' then (c as int + 32) as char else c }
function LowerStr(s: string): string
  decreases |s|
{ if |s| == 0 then "" else [LowerChar(s[0])] + LowerStr(s[1..]) }
function StartsWith(s: string, p: string): bool
{ |p| <= |s| && s[..|p|] == p }
function ContainsSub(s: string, p: string): bool
  decreases |s|
{ StartsWith(s, p) || (|s| > 0 && ContainsSub(s[1..], p)) }
function EqCI(s: string, p: string): bool
  decreases |s|
{
  if |p| == 0 then |s| == 0
  else |s| > 0 && LowerChar(s[0]) == p[0] && EqCI(s[1..], p[1..])
}
function StartsCI(s: string, p: string): bool
  decreases |p|
{
  |p| == 0 || (|s| > 0 && LowerChar(s[0]) == p[0] &&
               StartsCI(s[1..], p[1..]))
}
function ContainsInterest(s: string): bool
  decreases |s|
{ StartsCI(s, "interest") || (|s| > 0 && ContainsInterest(s[1..])) }
function StrLt(a: string, b: string): bool
  decreases |a| + |b|
{
  if |a| == 0 then |b| > 0
  else if |b| == 0 then false
  else if a[0] != b[0] then a[0] < b[0]
  else StrLt(a[1..], b[1..])
}
function IntToString(n: nat): string
  decreases n
{
  if n < 10 then [('0' as int + n) as char]
  else IntToString(n / 10) + [('0' as int + n % 10) as char]
}
function Lookup(pairs: seq<Pair>, key: string): JVal
  decreases |pairs|
{
  if |pairs| == 0 then JUndef
  else if pairs[0].k == key then pairs[0].v
  else Lookup(pairs[1..], key)
}
function HasKey(pairs: seq<Pair>, key: string): bool
  decreases |pairs|
{
  |pairs| > 0 && (pairs[0].k == key || HasKey(pairs[1..], key))
}
function Field(v: JVal, key: string): JVal
{ if v.JObj? then Lookup(v.pairs, key) else JUndef }
function HasField(v: JVal, key: string): bool
{ v.JObj? && HasKey(v.pairs, key) }

function ScanDigits(s: string): Scan
  ensures ScanDigits(s).val >= 0
  decreases |s|
{
  if |s| > 0 && IsDigit(s[0]) then
    var r := ScanDigits(s[1..]);
    Scan((s[0] as int - '0' as int) * Pow10Int(r.count) + r.val,
         r.rest, r.count + 1)
  else Scan(0, s, 0)
}
function ScanSignedInt(s: string): Scan
{
  if |s| > 0 && s[0] == '-' then
    var r := ScanDigits(s[1..]); Scan(-r.val, r.rest, r.count)
  else if |s| > 0 && s[0] == '+' then ScanDigits(s[1..])
  else ScanDigits(s)
}
// Standard decimal text: optional sign, digits with optional fraction
// or a leading-dot fraction, optional exponent. Whole string only.
function ParseDecimal(s: string): DecParts
{
  var neg := |s| > 0 && s[0] == '-';
  var s1 := if |s| > 0 && (s[0] == '-' || s[0] == '+') then s[1..] else s;
  var whole := ScanDigits(s1);
  var hasDot := |whole.rest| > 0 && whole.rest[0] == '.';
  var frac := if hasDot then ScanDigits(whole.rest[1..])
              else Scan(0, whole.rest, 0);
  var mantDigits := whole.count + frac.count;
  var mant := whole.val * Pow10Int(frac.count) + frac.val;
  var rest := frac.rest;
  var hasExp := |rest| > 0 && (rest[0] == 'e' || rest[0] == 'E');
  var expoScan := if hasExp then ScanSignedInt(rest[1..])
                  else Scan(0, rest, 0);
  if mantDigits == 0 || (hasExp && expoScan.count == 0) ||
     |expoScan.rest| != 0 then DecBad
  else DecOk(neg, mant, frac.count, expoScan.val, mantDigits)
}
function DecToRat(d: DecParts): Rat
{
  match d
  case DecBad => Rat(false, 0, 1)
  case DecOk(neg, mant, frac, expo, digits) =>
    if mant == 0 then Rat(neg, 0, 1)
    else
      var shift := expo - frac as int;
      var mag := shift + digits as int;
      if mag > 400 then Rat(neg, Pow10Int(400) as nat, 1)
      else if mag < -400 then Rat(neg, 0, 1)
      else if shift >= 0 then
        Rat(neg, ((if mant > 0 then mant else 0) * Pow10Int(shift as nat)) as nat, 1)
      else Rat(neg, (if mant > 0 then mant else 0) as nat, Pow10Int((-shift) as nat) as nat)
}
function DecMantZero(d: DecParts): bool
{ match d case DecBad => false case DecOk(_, mant, _, _, _) => mant == 0 }
function NumTextValid(t: string): bool
{
  t == "NaN" || t == "Infinity" || t == "-Infinity" ||
  (ParseDecimal(t).DecOk? && |t| <= 40 &&
   !( |t| > 0 && t[0] == '+') &&
   !( |t| > 1 && t[0] == '.' ) &&
   !( |t| > 2 && t[0] == '-' && t[1] == '.'))
}
function KeysUnique(pairs: seq<Pair>): bool
  decreases |pairs|
{
  |pairs| == 0 ||
  (!HasKey(pairs[1..], pairs[0].k) && KeysUnique(pairs[1..]))
}
function CoveredVal(v: JVal, depth: nat): bool
  decreases v
{
  match v
  case JNull => true
  case JUndef => true
  case JBool(_) => true
  case JNum(t) => NumTextValid(t)
  case JStr(s) => |s| <= 512 && IsAsciiStr(s)
  case JOther => false
  case JArr(items) =>
    depth < 32 && CoveredSeq(items, depth + 1)
  case JObj(pairs) =>
    depth < 32 && KeysUnique(pairs) && CoveredPairs(pairs, depth + 1)
}
function CoveredSeq(items: seq<JVal>, depth: nat): bool
  decreases items
{
  |items| == 0 ||
  (CoveredVal(items[0], depth) && CoveredSeq(items[1..], depth))
}
function CoveredPairs(pairs: seq<Pair>, depth: nat): bool
  decreases pairs
{
  |pairs| == 0 ||
  (|pairs[0].k| <= 512 && IsAsciiStr(pairs[0].k) &&
   CoveredVal(pairs[0].v, depth) && CoveredPairs(pairs[1..], depth))
}
function ExDateOk(v: JVal): bool { !v.JArr? && !v.JObj? }
function EntriesExDatesOk(items: seq<JVal>): bool
  decreases |items|
{
  |items| == 0 ||
  (ExDateOk(Field(items[0], "ex_date")) &&
   EntriesExDatesOk(items[1..]))
}
function Covered(pp: JVal): bool
{
  CoveredVal(pp, 0) &&
  ExDateOk(Field(Field(pp, "declared_action"), "ex_date")) &&
  (var ev := Field(pp, "event_log");
   (!ev.JArr? || (|ev.items| <= 1000 && EntriesExDatesOk(ev.items))))
}
function Truthy(v: JVal): bool
{
  match v
  case JNull => false
  case JUndef => false
  case JBool(b) => b
  case JNum(t) => t != "NaN" && !DecMantZero(ParseDecimal(t))
  case JStr(s) => |s| > 0
  case JArr(_) => true
  case JObj(_) => true
  case JOther => true
}

function FZero(neg: bool): FVal { FFin(neg, 0, 0) }
function FOne(): FVal { FFin(false, 1, 0) }
function FIsZero(f: FVal): bool { f.FFin? && f.mant == 0 }
function FSign(f: FVal): bool
{ match f case FNaN => false case FInf(n) => n case FFin(n, _, _) => n }
function RatOfF(f: FVal): Rat
{
  match f
  case FNaN => Rat(false, 0, 1)
  case FInf(n) => Rat(n, 0, 1)
  case FFin(n, mant, exp) =>
    if exp >= 0 then Rat(n, (mant * Pow2Int(exp as nat)) as nat, 1)
    else Rat(n, mant, Pow2Int((-exp) as nat) as nat)
}
function RatMul(a: Rat, b: Rat): Rat
{ Rat(a.neg != b.neg, a.num * b.num, a.den * b.den) }
function RatDiv(a: Rat, b: Rat): Rat
{ Rat(a.neg != b.neg, a.num * b.den, a.den * b.num) }
function RatSub(a: Rat, b: Rat): Rat
{
  var an := a.num as int * b.den as int;
  var bn := b.num as int * a.den as int;
  var v := (if a.neg then -an else an) - (if b.neg then -bn else bn);
  Rat(v < 0, (if v < 0 then -v else v) as nat, a.den * b.den)
}
function FMulFl(a: FVal, b: FVal, fl: Rat -> FVal): FVal
{
  if a.FNaN? || b.FNaN? then FNaN
  else if a.FInf? || b.FInf? then
    if FIsZero(a) || FIsZero(b) then FNaN
    else FInf(FSign(a) != FSign(b))
  else fl(RatMul(RatOfF(a), RatOfF(b)))
}
function FDivFl(a: FVal, b: FVal, fl: Rat -> FVal): FVal
{
  if a.FNaN? || b.FNaN? then FNaN
  else if a.FInf? && b.FInf? then FNaN
  else if a.FInf? then FInf(FSign(a) != FSign(b))
  else if b.FInf? then FZero(FSign(a) != FSign(b))
  else if FIsZero(b) then
    if FIsZero(a) then FNaN else FInf(FSign(a) != FSign(b))
  else fl(RatDiv(RatOfF(a), RatOfF(b)))
}
function FSubFl(a: FVal, b: FVal, fl: Rat -> FVal): FVal
{
  if a.FNaN? || b.FNaN? then FNaN
  else if a.FInf? && b.FInf? then
    if FSign(a) == FSign(b) then FNaN else a
  else if a.FInf? then a
  else if b.FInf? then FInf(!FSign(b))
  else fl(RatSub(RatOfF(a), RatOfF(b)))
}
function FAbs(f: FVal): FVal
{
  match f
  case FNaN => FNaN
  case FInf(_) => FInf(false)
  case FFin(_, mant, exp) => FFin(false, mant, exp)
}
// Compare finite/infinite values: -1, 0, 1; NaN gives 2.
function FCmp(a: FVal, b: FVal): int
{
  if a.FNaN? || b.FNaN? then 2
  else if a.FInf? && b.FInf? then
    if FSign(a) == FSign(b) then 0 else if FSign(a) then -1 else 1
  else if a.FInf? then if FSign(a) then -1 else 1
  else if b.FInf? then if FSign(b) then 1 else -1
  else
    var ra := RatOfF(a); var rb := RatOfF(b);
    var an := ra.num as int * rb.den as int;
    var bn := rb.num as int * ra.den as int;
    var av := if ra.neg then -an else an;
    var bv := if rb.neg then -bn else bn;
    if av < bv then -1 else if av > bv then 1 else 0
}
function FEqualJS(a: FVal, b: FVal): bool { FCmp(a, b) == 0 }
function ParseNumText(t: string, fl: Rat -> FVal): FVal
{
  if t == "NaN" then FNaN
  else if t == "Infinity" then FInf(false)
  else if t == "-Infinity" then FInf(true)
  else fl(DecToRat(ParseDecimal(t)))
}
function IsIntF(f: FVal): bool
{
  f.FFin? && (f.mant == 0 || f.exp >= 0 ||
    f.mant % (Pow2Int((-f.exp) as nat) as nat) == 0)
}
function TruncF(f: FVal): FVal
{
  match f
  case FNaN => FNaN
  case FInf(n) => FInf(n)
  case FFin(n, mant, exp) =>
    if exp >= 0 then FFin(n, (mant * Pow2Int(exp as nat)) as nat, 0)
    else FFin(n, mant / Pow2Int((-exp) as nat) as nat, 0)
}
function FIntVal(f: FVal): int
{
  var t := TruncF(f);
  if t.FFin? then (if t.neg then -(t.mant as int) else t.mant as int)
  else 0
}
function Pow10Phase2(base: FVal, exp: int, acc: FVal,
                    fl: Rat -> FVal): FVal
  requires exp >= 0
  decreases exp
{
  if exp <= 1 then acc
  else
    var e := exp / 2;
    var b := FMulFl(base, base, fl);
    Pow10Phase2(b, e, if e % 2 == 1 then FMulFl(acc, b, fl) else acc, fl)
}
function Pow10Phase1(base: FVal, exp: int, fl: Rat -> FVal): FVal
  requires exp >= 1
  decreases exp
{
  if exp % 2 == 0 then Pow10Phase1(FMulFl(base, base, fl), exp / 2, fl)
  else if exp == 1 then base
  else Pow10Phase2(base, exp, base, fl)
}
function Pow10F(n: int, fl: Rat -> FVal): FVal
{
  if n <= 0 then FOne() else Pow10Phase1(FFin(false, 10, 0), n, fl)
}

// Multiplier strings follow the tool's pattern then Number(): an
// optional sign, then inf/infinity/nan in any case, or a decimal
// (digits with optional fraction, or a leading-dot fraction, with
// optional exponent), or integer digits followed by one ASCII
// whitespace character, which Number() trims. Anything else, and
// NaN in any spelling, is invalid.
function IsAsciiSpace(c: char): bool
{ c == ' ' || c == '\t' || c == '\n' || c == '\r' ||
  c as int == 11 || c as int == 12 }
function ParseMultString(s: string, fl: Rat -> FVal): OptF
{
  var neg := |s| > 0 && s[0] == '-';
  var s1 := if |s| > 0 && (s[0] == '-' || s[0] == '+') then s[1..] else s;
  if EqCI(s1, "inf") || EqCI(s1, "infinity") then OFVal(FInf(neg))
  else if EqCI(s1, "nan") then OFNone
  else
    var d := ParseDecimal(s);
    if d.DecOk? then OFVal(fl(DecToRat(d)))
    else
      var whole := ScanDigits(s1);
      if whole.count > 0 && |whole.rest| == 1 &&
         IsAsciiSpace(whole.rest[0]) then
        OFVal(fl(Rat(neg, whole.val as nat, 1)))
      else OFNone
}
function ToMult(v: JVal, fl: Rat -> FVal): OptF
{
  match v
  case JNum(t) =>
    var f := ParseNumText(t, fl);
    if f.FNaN? then OFNone else OFVal(f)
  case JStr(s) => ParseMultString(s, fl)
  case _ => OFNone
}
function JoinElem(v: JVal): string
  decreases v
{
  match v
  case JNull => ""
  case JUndef => ""
  case JBool(b) => if b then "true" else "false"
  case JNum(t) => if t == "-0" then "0" else t
  case JStr(s) => s
  case JArr(items) => JoinSeq(items)
  case JObj(_) => "[object Object]"
  case JOther => ""
}
function JoinSeq(items: seq<JVal>): string
  decreases items
{
  if |items| == 0 then ""
  else if |items| == 1 then JoinElem(items[0])
  else JoinElem(items[0]) + "," + JoinSeq(items[1..])
}
function ToStringVal(v: JVal): string
{
  match v
  case JNull => "null"
  case JUndef => "undefined"
  case _ => JoinElem(v)
}
function StrictEq(a: JVal, b: JVal, fl: Rat -> FVal): bool
{
  match a
  case JNull => b.JNull?
  case JUndef => b.JUndef?
  case JBool(x) => b.JBool? && b.b == x
  case JNum(t) => b.JNum? &&
    FEqualJS(ParseNumText(t, fl), ParseNumText(b.t, fl))
  case JStr(s) => b.JStr? && b.s == s
  case _ => false
}
function SameValueZero(a: JVal, b: JVal, fl: Rat -> FVal): bool
{
  (a.JNum? && b.JNum? && a.t == "NaN" && b.t == "NaN") ||
  StrictEq(a, b, fl)
}
function PadZeros(s: string, n: int): string
  ensures |PadZeros(s, n)| >= |s|
  ensures n > 0 ==> |PadZeros(s, n)| == |s| + n
  decreases n
{
  if n <= 0 then s else PadZeros("0" + s, n - 1)
}
function FormatFixedQ(q: nat, dec: int, neg: bool): string
{
  var digits := IntToString(q);
  var body :=
    if dec <= 0 then digits
    else
      var padded := PadZeros(digits, dec - |digits| + 1);
      padded[..|padded| - dec] + "." + padded[|padded| - dec..];
  (if neg then "-" else "") + body
}
function FixedFormat(f: FVal, dec: int): string
{
  match f
  case FNaN => "NaN"
  case FInf(n) => if n then "-inf" else "inf"
  case FFin(n, mant, exp) =>
    var r := RatOfF(FFin(false, mant, exp));
    var scaledNum := r.num * (Pow10Int((if dec > 0 then dec else 0) as nat) as nat);
    var q0 := scaledNum / r.den;
    var rem := scaledNum % r.den;
    var q := if 2 * rem > r.den ||
                (2 * rem == r.den && q0 % 2 == 1) then q0 + 1 else q0;
    FormatFixedQ(q, dec, n)
}
function TrimZeros(s: string): string
  decreases |s|
{
  if |s| > 0 && s[|s| - 1] == '0' then TrimZeros(s[..|s| - 1]) else s
}
function TrimDots(s: string): string
  decreases |s|
{
  if |s| > 0 && s[|s| - 1] == '.' then TrimDots(s[..|s| - 1]) else s
}
function TrimUi(s: string, dec: int): string
{
  if dec <= 0 then s else TrimDots(TrimZeros(s))
}
function AllDigits(s: string): bool
  decreases |s|
{ |s| > 0 && IsDigit(s[0]) && (|s| == 1 || AllDigits(s[1..])) }
function ParseNatCap(s: string, cap: int, acc: int): int
  decreases |s|
{
  if |s| == 0 then acc
  else
    var v := acc * 10 + (s[0] as int - '0' as int);
    ParseNatCap(s[1..], cap, if v > cap then cap + 1 else v)
}
function RawAmount(s: string): int
{ ParseNatCap(s, 18446744073709551615, 0) }
function StripZeros(s: string): string
  decreases |s|
{
  if |s| > 1 && s[0] == '0' then StripZeros(s[1..]) else s
}
function RawOk(v: JVal): bool
{
  v.JStr? && AllDigits(v.s) &&
  (var u := StripZeros(v.s);
   |u| < 20 || (|u| == 20 &&
                 !StrLt("18446744073709551615", u)))
}

function CharVals(s: string): seq<JVal>
  decreases |s|
{ if |s| == 0 then [] else [JStr(s[..1])] + CharVals(s[1..]) }
function SeenContains(seen: seq<JVal>, v: JVal, fl: Rat -> FVal): bool
  decreases |seen|
{
  |seen| > 0 &&
  (SameValueZero(seen[0], v, fl) || SeenContains(seen[1..], v, fl))
}
function HasDupFrom(entries: seq<JVal>, seen: seq<JVal>,
                    fl: Rat -> FVal): bool
  decreases |entries|
{
  if |entries| == 0 then false
  else
    var ex := Field(entries[0], "ex_date");
    if Truthy(ex) then
      SeenContains(seen, ex, fl) ||
      HasDupFrom(entries[1..], seen + [ex], fl)
    else HasDupFrom(entries[1..], seen, fl)
}
function HasDup(entries: seq<JVal>, fl: Rat -> FVal): bool
{ HasDupFrom(entries, [], fl) }
function NonMono(entries: seq<JVal>, fl: Rat -> FVal): bool
  decreases |entries|
{
  |entries| >= 2 &&
  ((Truthy(Field(entries[0], "ex_date")) &&
    Truthy(Field(entries[1], "ex_date")) &&
    StrLt(ToStringVal(Field(entries[1], "ex_date")),
          ToStringVal(Field(entries[0], "ex_date")))) ||
   NonMono(entries[1..], fl))
}

// ---- Body: decision logic in the tool's order ----
function {:opaque} ErrorOutBody(msg: string): Out
  ensures ErrorOutBody(msg).Done?
{
  Done(OSStr(msg), OSNone, "", OSNone, [], OSNone, OVNone, OSNone,
       OSNone, OBNone, OVNone, OFNone, OFNone, OBNone, OBNone,
       OINone, [])
}
function {:opaque} MainOutBody(pp: JVal, fl: Rat -> FVal): Out
  ensures MainOutBody(pp, fl).Done?
{
  var declaredRaw := Field(pp, "declared_action");
  var declared := if declaredRaw.JUndef? then JObj([]) else declaredRaw;
  if declared.JNull? then
    ErrorOutBody("Cannot read properties of null (reading 'ratio')")
  else
  var ratioVal := Field(declared, "ratio");
  var expected := if ratioVal.JNum?
                  then OFVal(ParseNumText(ratioVal.t, fl)) else OFNone;
  var priorVal := Field(pp, "prior_multiplier");
  var currentVal := Field(pp, "current_multiplier");
  var priorF := if priorVal.JNum? then ParseNumText(priorVal.t, fl)
                else FNaN;
  var computed :=
    if priorVal.JNum? && FCmp(priorF, FZero(false)) == 1 &&
       currentVal.JNum?
    then OFVal(FDivFl(ParseNumText(currentVal.t, fl), priorF, fl))
    else OFNone;
  var ratioMatch :=
    computed.OFVal? && expected.OFVal? &&
    FCmp(FAbs(FSubFl(computed.f, expected.f, fl)),
         fl(Rat(false, 1, 1000000000))) == -1;
  var discRatio :=
    (if computed.OFNone? then ["invalid_prior_multiplier"] else []) +
    (if computed.OFVal? && expected.OFVal? && !ratioMatch
     then ["multiplier_ratio_mismatch"]
     else if expected.OFNone? then ["missing_declared_ratio"]
     else []);
  var eventRaw := Field(pp, "event_log");
  var eventLog := if eventRaw.JUndef? then JArr([]) else eventRaw;
  if !eventLog.JArr? && !eventLog.JStr? then
    ErrorOutBody("event_log is not iterable")
  else
  var entries := if eventLog.JArr? then eventLog.items
                 else CharVals(eventLog.s);
  var declaredEx := Field(declared, "ex_date");
  var lastEx := if |entries| > 0
                then Field(entries[|entries| - 1], "ex_date")
                else JUndef;
  var discEvents :=
    (if HasDup(entries, fl)
     then ["duplicate_event_application"] else []) +
    (if |entries| == 0 then ["no_event_log_entry"] else []) +
    (if NonMono(entries, fl)
     then ["non_monotonic_event_sequence"] else []) +
    (if |entries| > 0 && Truthy(declaredEx) && Truthy(lastEx) &&
        !StrictEq(lastEx, declaredEx, fl)
     then ["declared_ex_date_not_in_event_log"] else []);
  var beforeVal := Field(pp, "raw_balance_before");
  var afterVal := Field(pp, "raw_balance_after");
  var rawInv :=
    if beforeVal.JNum? && afterVal.JNum?
    then OBVal(FEqualJS(ParseNumText(beforeVal.t, fl),
                        ParseNumText(afterVal.t, fl)))
    else OBNone;
  var disc := discRatio + discEvents +
    (if rawInv.OBVal? && !rawInv.b
     then ["raw_balance_moved_without_redemption"] else []);
  var verdict := if |disc| == 0 then "RECONCILED" else "DISCREPANCY";
  var typeVal := Field(declared, "type");
  Done(OSNone, OSNone, verdict, OSNone, disc, OSNone, OVNone, OSNone,
       OSNone, OBNone,
       if typeVal.JNull? || typeVal.JUndef? then OVNone
       else OVVal(typeVal),
       expected, computed, OBVal(ratioMatch), rawInv,
       OIVal(|entries|),
       [if verdict == "RECONCILED" then "RHC_MULTIPLIER_RECONCILED"
        else "RHC_MULTIPLIER_DISCREPANCY"])
}
function {:opaque} ScaledBadBody(cfg: JVal, fl: Rat -> FVal): seq<string>
{
  var rawVal := Field(cfg, "raw_amount");
  var decVal := Field(cfg, "decimals");
  var multVal := Field(cfg, "multiplier");
  var newMultVal := Field(cfg, "new_multiplier");
  var newTsVal := Field(cfg, "new_multiplier_effective_timestamp");
  var unixVal := Field(cfg, "unix_timestamp");
  var declaredVal := Field(cfg, "declared_ui_amount");
  var decF := if decVal.JNum? then ParseNumText(decVal.t, fl) else FNaN;
  var newTsF := if newTsVal.JNum? then ParseNumText(newTsVal.t, fl)
                else FNaN;
  var unixF := if unixVal.JNum? then ParseNumText(unixVal.t, fl)
               else FNaN;
  (if RawOk(rawVal) then [] else ["invalid_raw_amount"]) +
  (if decVal.JNum? && IsIntF(decF) &&
      FCmp(decF, FZero(false)) >= 0 &&
      FCmp(decF, FFin(false, 255, 0)) <= 0
   then [] else ["invalid_decimals"]) +
  (if ToMult(multVal, fl).OFVal? then [] else ["invalid_multiplier"]) +
  (if ToMult(newMultVal, fl).OFVal?
   then [] else ["invalid_new_multiplier"]) +
  (if newTsVal.JNum? && IsIntF(newTsF)
   then [] else ["invalid_effective_timestamp"]) +
  (if unixVal.JNum? && IsIntF(unixF)
   then [] else ["invalid_unix_timestamp"]) +
  (if declaredVal.JStr? then [] else ["invalid_declared_ui_amount"])
}
function {:opaque} UseNewBody(cfg: JVal, fl: Rat -> FVal): bool
{
  var newTsVal := Field(cfg, "new_multiplier_effective_timestamp");
  var unixVal := Field(cfg, "unix_timestamp");
  var newTsF := if newTsVal.JNum? then ParseNumText(newTsVal.t, fl)
                else FNaN;
  var unixF := if unixVal.JNum? then ParseNumText(unixVal.t, fl)
               else FNaN;
  FCmp(unixF, newTsF) >= 0
}
function {:opaque} ScaledValidBody(cfg: JVal, fl: Rat -> FVal): Out
  ensures ScaledValidBody(cfg, fl).Done?
{
  var rawVal := Field(cfg, "raw_amount");
  var decVal := Field(cfg, "decimals");
  var multVal := Field(cfg, "multiplier");
  var newMultVal := Field(cfg, "new_multiplier");
  var declaredVal := Field(cfg, "declared_ui_amount");
  var decF := if decVal.JNum? then ParseNumText(decVal.t, fl) else FNaN;
  var mult := ToMult(multVal, fl);
  var newMult := ToMult(newMultVal, fl);
  var dec := FIntVal(decF);
  var useNew := UseNewBody(cfg, fl);
  var effective := if useNew && newMult.OFVal? then newMult.f
                   else if mult.OFVal? then mult.f else FNaN;
  var echo := if useNew then newMultVal else multVal;
  var rawText := if rawVal.JStr? then rawVal.s else "";
  var rawF := fl(Rat(false,
    (if RawAmount(rawText) > 0 then RawAmount(rawText) else 0) as nat, 1));
  var scaled := FMulFl(rawF, effective, fl);
  var truncated := FDivFl(TruncF(scaled), Pow10F(dec, fl), fl);
  var computedUi := TrimUi(FixedFormat(truncated, dec), dec);
  var uiMatch := declaredVal.JStr? && computedUi == declaredVal.s;
  Done(OSNone, OSStr("scaled_ui"),
       if uiMatch then "RECONCILED" else "DISCREPANCY", OSNone,
       if uiMatch then [] else ["ui_amount_mismatch"],
       OSStr(if useNew then "new_multiplier" else "multiplier"),
       OVVal(echo), OSStr(computedUi),
       if declaredVal.JStr? then OSStr(declaredVal.s) else OSNone,
       OBVal(uiMatch), OVNone, OFNone, OFNone, OBNone, OBNone, OINone,
       [if uiMatch then "RHC_SCALED_UI_RECONCILED"
        else "RHC_SCALED_UI_DISCREPANCY"])
}
function {:opaque} ScaledOutBody(pp: JVal, fl: Rat -> FVal): Out
  ensures ScaledOutBody(pp, fl).Done?
{
  var cfgRaw := Field(pp, "scaled_ui");
  var cfg := if cfgRaw.JObj? || cfgRaw.JArr? then cfgRaw else JObj([]);
  var named := JoinElem(Field(cfg, "extension")) + " " +
    (if HasField(cfg, "interest_bearing_config") &&
        !Field(cfg, "interest_bearing_config").JUndef?
     then "interest" else "");
  if ContainsInterest(named) then
    Done(OSNone, OSStr("scaled_ui"), "REFUSED",
         OSStr("interest_bearing_not_supported"),
         ["interest_bearing_not_supported"], OSNone, OVNone, OSNone,
         OSNone, OBNone, OVNone, OFNone, OFNone, OBNone, OBNone,
         OINone, ["RHC_SCALED_UI_REFUSED"])
  else
    var bad := ScaledBadBody(cfg, fl);
    if |bad| > 0 then
      Done(OSNone, OSStr("scaled_ui"), "INVALID_INPUT", OSNone, bad,
           OSNone, OVNone, OSNone, OSNone, OBNone, OVNone, OFNone,
           OFNone, OBNone, OBNone, OINone,
           ["RHC_SCALED_UI_INPUT_INVALID"])
    else ScaledValidBody(cfg, fl)
}
function {:opaque} ComputeBody(pp: JVal, fl: Rat -> FVal): Out
  ensures ComputeBody(pp, fl).Done?
{
  if pp.JNull? then
    ErrorOutBody("Cannot read properties of null (reading 'declared_action')")
  else if pp.JUndef? then
    ErrorOutBody("Cannot read properties of undefined (reading 'declared_action')")
  else if pp.JObj? && !Field(pp, "scaled_ui").JUndef? then
    ScaledOutBody(pp, fl)
  else MainOutBody(pp, fl)
}

// ---- Specification: the same rules stated separately ----
function {:opaque} ErrorOutSpec(msg: string): Out
  ensures ErrorOutSpec(msg).Done?
{
  Done(OSStr(msg), OSNone, "", OSNone, [], OSNone, OVNone, OSNone,
       OSNone, OBNone, OVNone, OFNone, OFNone, OBNone, OBNone,
       OINone, [])
}
function {:opaque} MainOutSpec(pp: JVal, fl: Rat -> FVal): Out
  ensures MainOutSpec(pp, fl).Done?
{
  var declaredRaw := Field(pp, "declared_action");
  var declared := if declaredRaw.JUndef? then JObj([]) else declaredRaw;
  if declared.JNull? then
    ErrorOutSpec("Cannot read properties of null (reading 'ratio')")
  else
  var ratioVal := Field(declared, "ratio");
  var expected := if ratioVal.JNum?
                  then OFVal(ParseNumText(ratioVal.t, fl)) else OFNone;
  var priorVal := Field(pp, "prior_multiplier");
  var currentVal := Field(pp, "current_multiplier");
  var priorF := if priorVal.JNum? then ParseNumText(priorVal.t, fl)
                else FNaN;
  var computed :=
    if priorVal.JNum? && FCmp(priorF, FZero(false)) == 1 &&
       currentVal.JNum?
    then OFVal(FDivFl(ParseNumText(currentVal.t, fl), priorF, fl))
    else OFNone;
  var ratioMatch :=
    computed.OFVal? && expected.OFVal? &&
    FCmp(FAbs(FSubFl(computed.f, expected.f, fl)),
         fl(Rat(false, 1, 1000000000))) == -1;
  var discRatio :=
    (if computed.OFNone? then ["invalid_prior_multiplier"] else []) +
    (if computed.OFVal? && expected.OFVal? && !ratioMatch
     then ["multiplier_ratio_mismatch"]
     else if expected.OFNone? then ["missing_declared_ratio"]
     else []);
  var eventRaw := Field(pp, "event_log");
  var eventLog := if eventRaw.JUndef? then JArr([]) else eventRaw;
  if !eventLog.JArr? && !eventLog.JStr? then
    ErrorOutSpec("event_log is not iterable")
  else
  var entries := if eventLog.JArr? then eventLog.items
                 else CharVals(eventLog.s);
  var declaredEx := Field(declared, "ex_date");
  var lastEx := if |entries| > 0
                then Field(entries[|entries| - 1], "ex_date")
                else JUndef;
  var discEvents :=
    (if HasDup(entries, fl)
     then ["duplicate_event_application"] else []) +
    (if |entries| == 0 then ["no_event_log_entry"] else []) +
    (if NonMono(entries, fl)
     then ["non_monotonic_event_sequence"] else []) +
    (if |entries| > 0 && Truthy(declaredEx) && Truthy(lastEx) &&
        !StrictEq(lastEx, declaredEx, fl)
     then ["declared_ex_date_not_in_event_log"] else []);
  var beforeVal := Field(pp, "raw_balance_before");
  var afterVal := Field(pp, "raw_balance_after");
  var rawInv :=
    if beforeVal.JNum? && afterVal.JNum?
    then OBVal(FEqualJS(ParseNumText(beforeVal.t, fl),
                        ParseNumText(afterVal.t, fl)))
    else OBNone;
  var disc := discRatio + discEvents +
    (if rawInv.OBVal? && !rawInv.b
     then ["raw_balance_moved_without_redemption"] else []);
  var verdict := if |disc| == 0 then "RECONCILED" else "DISCREPANCY";
  var typeVal := Field(declared, "type");
  Done(OSNone, OSNone, verdict, OSNone, disc, OSNone, OVNone, OSNone,
       OSNone, OBNone,
       if typeVal.JNull? || typeVal.JUndef? then OVNone
       else OVVal(typeVal),
       expected, computed, OBVal(ratioMatch), rawInv,
       OIVal(|entries|),
       [if verdict == "RECONCILED" then "RHC_MULTIPLIER_RECONCILED"
        else "RHC_MULTIPLIER_DISCREPANCY"])
}
function {:opaque} ScaledBadSpec(cfg: JVal, fl: Rat -> FVal): seq<string>
{
  var rawVal := Field(cfg, "raw_amount");
  var decVal := Field(cfg, "decimals");
  var multVal := Field(cfg, "multiplier");
  var newMultVal := Field(cfg, "new_multiplier");
  var newTsVal := Field(cfg, "new_multiplier_effective_timestamp");
  var unixVal := Field(cfg, "unix_timestamp");
  var declaredVal := Field(cfg, "declared_ui_amount");
  var decF := if decVal.JNum? then ParseNumText(decVal.t, fl) else FNaN;
  var newTsF := if newTsVal.JNum? then ParseNumText(newTsVal.t, fl)
                else FNaN;
  var unixF := if unixVal.JNum? then ParseNumText(unixVal.t, fl)
               else FNaN;
  (if RawOk(rawVal) then [] else ["invalid_raw_amount"]) +
  (if decVal.JNum? && IsIntF(decF) &&
      FCmp(decF, FZero(false)) >= 0 &&
      FCmp(decF, FFin(false, 255, 0)) <= 0
   then [] else ["invalid_decimals"]) +
  (if ToMult(multVal, fl).OFVal? then [] else ["invalid_multiplier"]) +
  (if ToMult(newMultVal, fl).OFVal?
   then [] else ["invalid_new_multiplier"]) +
  (if newTsVal.JNum? && IsIntF(newTsF)
   then [] else ["invalid_effective_timestamp"]) +
  (if unixVal.JNum? && IsIntF(unixF)
   then [] else ["invalid_unix_timestamp"]) +
  (if declaredVal.JStr? then [] else ["invalid_declared_ui_amount"])
}
function {:opaque} UseNewSpec(cfg: JVal, fl: Rat -> FVal): bool
{
  var newTsVal := Field(cfg, "new_multiplier_effective_timestamp");
  var unixVal := Field(cfg, "unix_timestamp");
  var newTsF := if newTsVal.JNum? then ParseNumText(newTsVal.t, fl)
                else FNaN;
  var unixF := if unixVal.JNum? then ParseNumText(unixVal.t, fl)
               else FNaN;
  FCmp(unixF, newTsF) >= 0
}
function {:opaque} ScaledValidSpec(cfg: JVal, fl: Rat -> FVal): Out
  ensures ScaledValidSpec(cfg, fl).Done?
{
  var rawVal := Field(cfg, "raw_amount");
  var decVal := Field(cfg, "decimals");
  var multVal := Field(cfg, "multiplier");
  var newMultVal := Field(cfg, "new_multiplier");
  var declaredVal := Field(cfg, "declared_ui_amount");
  var decF := if decVal.JNum? then ParseNumText(decVal.t, fl) else FNaN;
  var mult := ToMult(multVal, fl);
  var newMult := ToMult(newMultVal, fl);
  var dec := FIntVal(decF);
  var useNew := UseNewSpec(cfg, fl);
  var effective := if useNew && newMult.OFVal? then newMult.f
                   else if mult.OFVal? then mult.f else FNaN;
  var echo := if useNew then newMultVal else multVal;
  var rawText := if rawVal.JStr? then rawVal.s else "";
  var rawF := fl(Rat(false,
    (if RawAmount(rawText) > 0 then RawAmount(rawText) else 0) as nat, 1));
  var scaled := FMulFl(rawF, effective, fl);
  var truncated := FDivFl(TruncF(scaled), Pow10F(dec, fl), fl);
  var computedUi := TrimUi(FixedFormat(truncated, dec), dec);
  var uiMatch := declaredVal.JStr? && computedUi == declaredVal.s;
  Done(OSNone, OSStr("scaled_ui"),
       if uiMatch then "RECONCILED" else "DISCREPANCY", OSNone,
       if uiMatch then [] else ["ui_amount_mismatch"],
       OSStr(if useNew then "new_multiplier" else "multiplier"),
       OVVal(echo), OSStr(computedUi),
       if declaredVal.JStr? then OSStr(declaredVal.s) else OSNone,
       OBVal(uiMatch), OVNone, OFNone, OFNone, OBNone, OBNone, OINone,
       [if uiMatch then "RHC_SCALED_UI_RECONCILED"
        else "RHC_SCALED_UI_DISCREPANCY"])
}
function {:opaque} ScaledOutSpec(pp: JVal, fl: Rat -> FVal): Out
  ensures ScaledOutSpec(pp, fl).Done?
{
  var cfgRaw := Field(pp, "scaled_ui");
  var cfg := if cfgRaw.JObj? || cfgRaw.JArr? then cfgRaw else JObj([]);
  var named := JoinElem(Field(cfg, "extension")) + " " +
    (if HasField(cfg, "interest_bearing_config") &&
        !Field(cfg, "interest_bearing_config").JUndef?
     then "interest" else "");
  if ContainsInterest(named) then
    Done(OSNone, OSStr("scaled_ui"), "REFUSED",
         OSStr("interest_bearing_not_supported"),
         ["interest_bearing_not_supported"], OSNone, OVNone, OSNone,
         OSNone, OBNone, OVNone, OFNone, OFNone, OBNone, OBNone,
         OINone, ["RHC_SCALED_UI_REFUSED"])
  else
    var bad := ScaledBadSpec(cfg, fl);
    if |bad| > 0 then
      Done(OSNone, OSStr("scaled_ui"), "INVALID_INPUT", OSNone, bad,
           OSNone, OVNone, OSNone, OSNone, OBNone, OVNone, OFNone,
           OFNone, OBNone, OBNone, OINone,
           ["RHC_SCALED_UI_INPUT_INVALID"])
    else ScaledValidSpec(cfg, fl)
}
function {:opaque} ComputeSpec(pp: JVal, fl: Rat -> FVal): Out
  ensures ComputeSpec(pp, fl).Done?
{
  if pp.JNull? then
    ErrorOutSpec("Cannot read properties of null (reading 'declared_action')")
  else if pp.JUndef? then
    ErrorOutSpec("Cannot read properties of undefined (reading 'declared_action')")
  else if pp.JObj? && !Field(pp, "scaled_ui").JUndef? then
    ScaledOutSpec(pp, fl)
  else MainOutSpec(pp, fl)
}
lemma MainEq(pp: JVal, fl: Rat -> FVal)
  ensures MainOutBody(pp, fl) == MainOutSpec(pp, fl)
{
  reveal MainOutBody, MainOutSpec, ErrorOutBody, ErrorOutSpec;
}
lemma ScaledBadEq(cfg: JVal, fl: Rat -> FVal)
  ensures ScaledBadBody(cfg, fl) == ScaledBadSpec(cfg, fl)
{
  reveal ScaledBadBody, ScaledBadSpec;
}
lemma UseNewEq(cfg: JVal, fl: Rat -> FVal)
  ensures UseNewBody(cfg, fl) == UseNewSpec(cfg, fl)
{
  reveal UseNewBody, UseNewSpec;
}
lemma ScaledValidEq(cfg: JVal, fl: Rat -> FVal)
  ensures ScaledValidBody(cfg, fl) == ScaledValidSpec(cfg, fl)
{
  reveal ScaledValidBody, ScaledValidSpec;
  UseNewEq(cfg, fl);
}
lemma ScaledEq(pp: JVal, fl: Rat -> FVal)
  ensures ScaledOutBody(pp, fl) == ScaledOutSpec(pp, fl)
{
  reveal ScaledOutBody, ScaledOutSpec;
  var cfgRaw := Field(pp, "scaled_ui");
  var cfg := if cfgRaw.JObj? || cfgRaw.JArr? then cfgRaw else JObj([]);
  ScaledBadEq(cfg, fl);
  ScaledValidEq(cfg, fl);
}
lemma ComputeEq(pp: JVal, fl: Rat -> FVal)
  ensures ComputeBody(pp, fl) == ComputeSpec(pp, fl)
{
  reveal ComputeBody, ComputeSpec, ErrorOutBody, ErrorOutSpec;
  MainEq(pp, fl);
  ScaledEq(pp, fl);
}
lemma ComputeBodyDone(pp: JVal, fl: Rat -> FVal)
  ensures ComputeBody(pp, fl).Done?
{
  reveal ComputeBody, MainOutBody, ScaledOutBody, ErrorOutBody;
}
method TwinCompute(pp: JVal, fl: Rat -> FVal) returns (o: Out)
  ensures o.Outside? == !Covered(pp)
  ensures Covered(pp) ==> o.error == ComputeSpec(pp, fl).error
  ensures Covered(pp) ==> o.mode == ComputeSpec(pp, fl).mode
  ensures Covered(pp) ==> o.verdict == ComputeSpec(pp, fl).verdict
  ensures Covered(pp) ==> o.refusal_reason == ComputeSpec(pp, fl).refusal_reason
  ensures Covered(pp) ==> o.discrepancies == ComputeSpec(pp, fl).discrepancies
  ensures Covered(pp) ==> o.multiplier_in_force == ComputeSpec(pp, fl).multiplier_in_force
  ensures Covered(pp) ==> o.effective_multiplier == ComputeSpec(pp, fl).effective_multiplier
  ensures Covered(pp) ==> o.computed_ui_amount == ComputeSpec(pp, fl).computed_ui_amount
  ensures Covered(pp) ==> o.declared_ui_amount == ComputeSpec(pp, fl).declared_ui_amount
  ensures Covered(pp) ==> o.ui_amount_match == ComputeSpec(pp, fl).ui_amount_match
  ensures Covered(pp) ==> o.declared_action_type == ComputeSpec(pp, fl).declared_action_type
  ensures Covered(pp) ==> o.expected_ratio == ComputeSpec(pp, fl).expected_ratio
  ensures Covered(pp) ==> o.computed_ratio == ComputeSpec(pp, fl).computed_ratio
  ensures Covered(pp) ==> o.ratio_match == ComputeSpec(pp, fl).ratio_match
  ensures Covered(pp) ==> o.raw_balance_invariant == ComputeSpec(pp, fl).raw_balance_invariant
  ensures Covered(pp) ==> o.event_count == ComputeSpec(pp, fl).event_count
  ensures Covered(pp) ==> o.compliance_flags == ComputeSpec(pp, fl).compliance_flags
{
  if Covered(pp) {
    ComputeEq(pp, fl);
    ComputeBodyDone(pp, fl);
    o := ComputeBody(pp, fl);
  } else {
    o := Outside;
  }
}
method TwinComputeFull(pp: JVal, fl: Rat -> FVal) returns (o: Out)
{
  o := TwinCompute(pp, fl);
}
method AssertSpec(pp: JVal, fl: Rat -> FVal)
{
  hide *;
  var o := TwinCompute(pp, fl);
  assert o.Outside? == !Covered(pp);
  assert Covered(pp) ==> o.error == ComputeSpec(pp, fl).error;
  assert Covered(pp) ==> o.mode == ComputeSpec(pp, fl).mode;
  assert Covered(pp) ==> o.verdict == ComputeSpec(pp, fl).verdict;
  assert Covered(pp) ==> o.refusal_reason == ComputeSpec(pp, fl).refusal_reason;
  assert Covered(pp) ==> o.discrepancies == ComputeSpec(pp, fl).discrepancies;
  assert Covered(pp) ==> o.multiplier_in_force == ComputeSpec(pp, fl).multiplier_in_force;
  assert Covered(pp) ==> o.effective_multiplier == ComputeSpec(pp, fl).effective_multiplier;
  assert Covered(pp) ==> o.computed_ui_amount == ComputeSpec(pp, fl).computed_ui_amount;
  assert Covered(pp) ==> o.declared_ui_amount == ComputeSpec(pp, fl).declared_ui_amount;
  assert Covered(pp) ==> o.ui_amount_match == ComputeSpec(pp, fl).ui_amount_match;
  assert Covered(pp) ==> o.declared_action_type == ComputeSpec(pp, fl).declared_action_type;
  assert Covered(pp) ==> o.expected_ratio == ComputeSpec(pp, fl).expected_ratio;
  assert Covered(pp) ==> o.computed_ratio == ComputeSpec(pp, fl).computed_ratio;
  assert Covered(pp) ==> o.ratio_match == ComputeSpec(pp, fl).ratio_match;
  assert Covered(pp) ==> o.raw_balance_invariant == ComputeSpec(pp, fl).raw_balance_invariant;
  assert Covered(pp) ==> o.event_count == ComputeSpec(pp, fl).event_count;
  assert Covered(pp) ==> o.compliance_flags == ComputeSpec(pp, fl).compliance_flags;
}
lemma ExamplePrimitiveDiscrepancy(fl: Rat -> FVal)
  ensures ComputeSpec(JNum("5"), fl).Done?
  ensures ComputeSpec(JNum("5"), fl).verdict == "DISCREPANCY"
  ensures ComputeSpec(JNum("5"), fl).discrepancies ==
    ["invalid_prior_multiplier", "missing_declared_ratio",
     "no_event_log_entry"]
  ensures ComputeSpec(JNum("5"), fl).event_count == OIVal(0)
{
  reveal ComputeSpec, MainOutSpec, ErrorOutSpec;
}
lemma ExampleInterestRefused(fl: Rat -> FVal)
  ensures ComputeSpec(
    JObj([Pair("scaled_ui",
      JObj([Pair("interest_bearing_config", JNull)]))]), fl).verdict ==
    "REFUSED"
  ensures ComputeSpec(
    JObj([Pair("scaled_ui",
      JObj([Pair("interest_bearing_config", JNull)]))]), fl)
    .discrepancies == ["interest_bearing_not_supported"]
{
  reveal ComputeSpec, ScaledOutSpec;
  assert ContainsInterest("") == false;
  assert ContainsInterest("t") == false;
  assert ContainsInterest("st") == false;
  assert ContainsInterest("est") == false;
  assert ContainsInterest("rest") == false;
  assert ContainsInterest("erest") == false;
  assert ContainsInterest("terest") == false;
  assert ContainsInterest("nterest") == false;
  assert ContainsInterest("interest") == true;
  assert ContainsInterest(" interest") == true;
}
lemma ExampleOutside()
  ensures !Covered(JOther)
{
}
lemma PinsParse()
  ensures ParseDecimal("1.25") == DecOk(false, 125, 2, 0, 3)
  ensures ParseDecimal(".5") == DecOk(false, 5, 1, 0, 1)
  ensures ParseDecimal("5.") == DecOk(false, 5, 0, 0, 1)
  ensures ParseDecimal("1e") == DecBad
  ensures DecToRat(ParseDecimal("0.001")) == Rat(false, 1, 1000)
{
  reveal Pow10Int;
}
lemma PinsMult(fl: Rat -> FVal)
  ensures ParseMultString("inf", fl) == OFVal(FInf(false))
  ensures ParseMultString("-Infinity", fl) == OFVal(FInf(true))
  ensures ParseMultString("NaN", fl) == OFNone
  ensures ParseMultString("1 ", fl) == OFVal(fl(Rat(false, 1, 1)))
  ensures ParseMultString("1x", fl) == OFNone
  ensures ParseMultString("2.5", fl) == OFVal(fl(Rat(false, 25, 10)))
{
  reveal Pow10Int;
  assert EqCI("", "") == true;
  assert EqCI("y", "y") == true;
  assert EqCI("ty", "ty") == true;
  assert EqCI("ity", "ity") == true;
  assert EqCI("nity", "nity") == true;
  assert EqCI("inity", "inity") == true;
  assert EqCI("finity", "finity") == true;
  assert EqCI("nfinity", "nfinity") == true;
  assert EqCI("Infinity", "infinity") == true;
  assert EqCI("", "") == true;
  assert EqCI("f", "f") == true;
  assert EqCI("nf", "nf") == true;
  assert EqCI("inf", "inf") == true;
  assert EqCI("", "") == true;
  assert EqCI("N", "n") == true;
  assert EqCI("aN", "an") == true;
  assert EqCI("NaN", "nan") == true;
  assert ParseDecimal("2.5") == DecOk(false, 25, 1, 0, 2);
  assert DecToRat(DecOk(false, 25, 1, 0, 2)) == Rat(false, 25, 10);
}
lemma PinsFixed()
  ensures FixedFormat(FFin(false, 15, -1), 2) == "7.50"
  ensures FixedFormat(FFin(true, 1, -2), 0) == "-0"
  ensures FixedFormat(FFin(false, 5, -1), 0) == "2"
  ensures FixedFormat(FFin(false, 7, -1), 0) == "4"
  ensures FixedFormat(FInf(false), 2) == "inf"
  ensures TrimUi("7.50", 2) == "7.5"
  ensures TrimUi("100", 0) == "100"
  ensures TrimUi("0.00", 2) == "0"
{
  reveal Pow10Int, Pow2Int;
  assert Pow10Int(2) == 100;
  assert RatOfF(FFin(false, 15, -1)) == Rat(false, 15, 2);
  assert IntToString(750) == "750";
  assert FormatFixedQ(750, 2, false) == "7.50";
  assert TrimZeros("0.00") == "0.";
  assert TrimDots("0.") == "0";
  assert TrimUi("0.00", 2) == "0";
}
lemma PinsPow10(fl: Rat -> FVal)
  ensures Pow10F(0, fl) == FFin(false, 1, 0)
  ensures Pow10F(1, fl) == FFin(false, 10, 0)
  ensures Pow10F(2, fl) == fl(Rat(false, 100, 1))
  ensures Pow10F(3, fl) ==
    FMulFl(FFin(false, 10, 0), fl(Rat(false, 100, 1)), fl)
{
  reveal Pow2Int;
}
lemma PinsText()
  ensures ContainsInterest("disinterest") == true
  ensures ContainsInterest("scaled") == false
  ensures JoinElem(JArr([JStr("a"), JNull, JNum("-0")])) == "a,,0"
  ensures ToStringVal(JNull) == "null"
  ensures StrLt("10", "9") == true
{
  assert ContainsInterest("") == false;
  assert ContainsInterest("t") == false;
  assert ContainsInterest("st") == false;
  assert ContainsInterest("est") == false;
  assert ContainsInterest("rest") == false;
  assert ContainsInterest("erest") == false;
  assert ContainsInterest("terest") == false;
  assert ContainsInterest("nterest") == false;
  assert ContainsInterest("interest") == true;
  assert ContainsInterest("sinterest") == true;
  assert ContainsInterest("isinterest") == true;
  assert ContainsInterest("disinterest") == true;
}
lemma PinsRawMax()
  ensures RawOk(JStr("18446744073709551615")) == true
  ensures RawOk(JStr("01")) == true
  ensures RawOk(JStr("")) == false
{
  assert AllDigits("5") == true;
  assert AllDigits("15") == true;
  assert AllDigits("615") == true;
  assert AllDigits("1615") == true;
  assert AllDigits("51615") == true;
  assert AllDigits("551615") == true;
  assert AllDigits("9551615") == true;
  assert AllDigits("09551615") == true;
  assert AllDigits("709551615") == true;
  assert AllDigits("3709551615") == true;
  assert AllDigits("73709551615") == true;
  assert AllDigits("073709551615") == true;
  assert AllDigits("4073709551615") == true;
  assert AllDigits("44073709551615") == true;
  assert AllDigits("744073709551615") == true;
  assert AllDigits("6744073709551615") == true;
  assert AllDigits("46744073709551615") == true;
  assert AllDigits("446744073709551615") == true;
  assert AllDigits("8446744073709551615") == true;
  assert AllDigits("18446744073709551615") == true;
  assert StrLt("", "") == false;
  assert StrLt("5", "5") == false;
  assert StrLt("15", "15") == false;
  assert StrLt("615", "615") == false;
  assert StrLt("1615", "1615") == false;
  assert StrLt("51615", "51615") == false;
  assert StrLt("551615", "551615") == false;
  assert StrLt("9551615", "9551615") == false;
  assert StrLt("09551615", "09551615") == false;
  assert StrLt("709551615", "709551615") == false;
  assert StrLt("3709551615", "3709551615") == false;
  assert StrLt("73709551615", "73709551615") == false;
  assert StrLt("073709551615", "073709551615") == false;
  assert StrLt("4073709551615", "4073709551615") == false;
  assert StrLt("44073709551615", "44073709551615") == false;
  assert StrLt("744073709551615", "744073709551615") == false;
  assert StrLt("6744073709551615", "6744073709551615") == false;
  assert StrLt("46744073709551615", "46744073709551615") == false;
  assert StrLt("446744073709551615", "446744073709551615") == false;
  assert StrLt("8446744073709551615", "8446744073709551615") == false;
  assert StrLt("18446744073709551615", "18446744073709551615") == false;
}
lemma PinsRawOver()
  ensures RawOk(JStr("18446744073709551616")) == false
{
  assert AllDigits("6") == true;
  assert AllDigits("16") == true;
  assert AllDigits("616") == true;
  assert AllDigits("1616") == true;
  assert AllDigits("51616") == true;
  assert AllDigits("551616") == true;
  assert AllDigits("9551616") == true;
  assert AllDigits("09551616") == true;
  assert AllDigits("709551616") == true;
  assert AllDigits("3709551616") == true;
  assert AllDigits("73709551616") == true;
  assert AllDigits("073709551616") == true;
  assert AllDigits("4073709551616") == true;
  assert AllDigits("44073709551616") == true;
  assert AllDigits("744073709551616") == true;
  assert AllDigits("6744073709551616") == true;
  assert AllDigits("46744073709551616") == true;
  assert AllDigits("446744073709551616") == true;
  assert AllDigits("8446744073709551616") == true;
  assert AllDigits("18446744073709551616") == true;
  assert StrLt("", "") == false;
  assert StrLt("5", "6") == true;
  assert StrLt("15", "16") == true;
  assert StrLt("615", "616") == true;
  assert StrLt("1615", "1616") == true;
  assert StrLt("51615", "51616") == true;
  assert StrLt("551615", "551616") == true;
  assert StrLt("9551615", "9551616") == true;
  assert StrLt("09551615", "09551616") == true;
  assert StrLt("709551615", "709551616") == true;
  assert StrLt("3709551615", "3709551616") == true;
  assert StrLt("73709551615", "73709551616") == true;
  assert StrLt("073709551615", "073709551616") == true;
  assert StrLt("4073709551615", "4073709551616") == true;
  assert StrLt("44073709551615", "44073709551616") == true;
  assert StrLt("744073709551615", "744073709551616") == true;
  assert StrLt("6744073709551615", "6744073709551616") == true;
  assert StrLt("46744073709551615", "46744073709551616") == true;
  assert StrLt("446744073709551615", "446744073709551616") == true;
  assert StrLt("8446744073709551615", "8446744073709551616") == true;
  assert StrLt("18446744073709551615", "18446744073709551616") == true;
}
lemma PinsF()
  ensures TruncF(FFin(true, 15, -1)) == FFin(true, 7, 0)
  ensures IsIntF(FFin(false, 6, -1)) == true
  ensures IsIntF(FFin(false, 5, -1)) == false
  ensures FCmp(FInf(true), FFin(false, 0, 0)) == -1
  ensures FEqualJS(FNaN, FNaN) == false
{
  reveal Pow2Int;
}
lemma PinsCovered()
  ensures Covered(JStr("abc")) == true
  ensures Covered(JObj([Pair("a", JNum("1")),
                        Pair("a", JNum("2"))])) == false
  ensures Lookup([Pair("a", JNum("1"))], "b") == JUndef
{
}
