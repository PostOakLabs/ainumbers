// Perp funding carry twin (art-270), partial proof. Fields left out first:
// the compound annual figures and everything worked out from them are NOT
// modelled, because they use a power (and its logarithm): the top-level
// compound_annualized_rate_pct, cross_venue_arb.gross_compound_arb_apr_pct,
// delta_neutral_carry.perp_funding_compound_apr_pct and
// delta_neutral_carry.total_carry_compound_pct are absent from Out, from
// every ensures, and from the comparison (the test strips them from the
// kernel result). The main result is kept in full: venue and asset, the
// per-period and hourly rates, the simple annualized rate, the basis
// prices, basis_usd, basis_pct and annualized_basis_pct, the cross-venue
// arb apart from its compound figure, the delta-neutral carry apart from
// its compound figures, the cap, every note string, the compliance flags
// and the thrown error. the comparison keeps to Covered(pp): every string in
// the tagged input (including Symbol descriptions and function text) is
// plain ASCII, so lowercasing and String() are the ASCII ones modelled
// here; non-ASCII text is outside the covered domain.
//
// Within the covered domain the kernel is modelled as it is, faults
// included: safeNum silently coerces through Number() and falls back to a
// default only when that is not finite, so null, "" and [] become 0 (not
// the default: cadence clamps to 0.0001, spot to 0.000001, a null
// defi_yield_pct_annual counts as 0 and produces a delta-neutral carry,
// while a missing or garbage defi yield produces none); an unknown venue
// is echoed lowercased but takes Hyperliquid defaults, an unknown venue2
// takes Binance defaults, and the all-lowercase prototype names
// "constructor" and "__proto__" hit inherited properties, so their
// cadence and taker defaults are undefined, become NaN, and echo as
// cadence_hours 0 with hourly and simple rates 0; venue and venue2 are
// lowercased but not trimmed, and a truthy non-string venue or venue2
// throws; cadence is clamped below at 0.0001, taker fee at 0 and basis
// prices at 0.000001, while the funding rate is not clamped at all; the
// Hyperliquid cap flag tests the per-period rate, not the hourly rate,
// and only when cadence is at most 1, so 100 percent per 8 hours raises
// no cap flag; hourly, basis and differential figures are rounded before
// the figures worked out from them; days_to_break_even divides the
// round-trip fee by daily_diff/100, making it 100 times the fee divided
// by the daily differential (113.33 days in the published fixture where
// fee/daily is 1.13); the arb note says long venue1 receives funding,
// which is backwards for a positive rate, and is modelled as written;
// rounding a finite huge value can produce Infinity (round6 of 1e308),
// while rounding an already infinite or NaN value produces 0, so an
// overflowing hourly rate collapses the simple rate to 0. All arithmetic
// is exact rational arithmetic on the decimal text of the inputs;
// Math.round(x) is floor(x + 1/2); float overflow uses the exact
// threshold MaxFloatInt below (the decimal 1.7976931348623157e308).
// Plain JSON-like values plus BigInt, Symbol (by description) and
// function values (by their String() text) are modelled; values whose
// Number() or String() depends on valueOf, toString, getters, class
// instances or proxies are outside the modelled domain. Decimal exponent
// magnitude in parsing is capped at 1001, as in earlier proofs. Unknown
// extra input fields are ignored by the kernel and by the model (the
// driver tags only the twelve known fields, recursively).

datatype Pair = Pair(k: string, v: Val)
datatype Val = Missing | Null | Bool(b: bool) | Num(t: string) | Str(s: string)
             | Big(t: string) | Arr(items: seq<Val>) | Obj(pairs: seq<Pair>)
             | Sym(desc: string) | Func(t: string)
// Field order is the kernel's evaluation order (asset is read last).
datatype PpIn = PpIn(venue: Val, cadence_hours: Val,
                     funding_rate_pct_per_period: Val, taker_fee_pct: Val,
                     basis_spot_price: Val, basis_perp_price: Val,
                     venue2: Val, venue2_cadence_hours: Val,
                     venue2_funding_rate_pct_per_period: Val,
                     venue2_taker_fee_pct: Val, defi_yield_pct_annual: Val,
                     asset: Val)
datatype OptStr = OSNull | OSStr(s: string)
datatype Rat = Rat(num: int, den: int)
datatype XVal = XNaN | XInf(neg: bool) | XRat(r: Rat)
datatype FVal = FInf(neg: bool) | FUnits(units: int, digits: nat)
datatype NRes = NError(msg: string) | NFinite(r: Rat) | NNonFinite
datatype SRes = SError(msg: string) | SNum(x: XVal)
datatype StrRes = StrError(msg: string) | StrVal(s: string)
datatype VenueDef = VDef(taker: XVal, cadence: XVal)
datatype Main = Main(venue: string, cadence: XVal, rate: XVal, taker: XVal,
                     spot: XVal, perp: XVal, hourly: FVal, simple: FVal,
                     basis_usd: FVal, basis_pct: FVal, annualized_basis: FVal)
datatype MainRes = MError(msg: string) | MVal(m: Main)
datatype Cross = Cross(present: bool, venue2: string, v1_hourly: FVal,
                       v2_hourly: FVal, differential: FVal, gross_simple: FVal,
                       round_trip_fee: FVal, days_present: bool,
                       days_to_break_even: FVal, arb_viable: bool)
datatype CrossRes = CError(msg: string) | CVal(c: Cross)
datatype Delta = Delta(present: bool, perp_simple: FVal, defi_yield: FVal,
                       total_simple: FVal, hedge_fee: FVal)
datatype DeltaRes = DError(msg: string) | DVal(d: Delta)
datatype Out = Out(error: OptStr, venue: string, asset: string,
                   funding_rate_pct_per_period: FVal, cadence_hours: FVal,
                   hourly_rate_pct: FVal, simple_annualized_rate_pct: FVal,
                   basis_spot_price: FVal, basis_perp_price: FVal,
                   basis_usd: FVal, basis_pct: FVal,
                   annualized_basis_pct: FVal,
                   cross_present: bool, cross_venue1: string,
                   cross_venue1_hourly_rate_pct: FVal, cross_venue2: string,
                   cross_venue2_hourly_rate_pct: FVal,
                   cross_differential_hourly_pct: FVal,
                   cross_gross_simple_arb_apr_pct: FVal,
                   cross_round_trip_fee_pct: FVal, cross_days_present: bool,
                   cross_days_to_break_even: FVal, cross_arb_viable: bool,
                   cross_note: string,
                   delta_present: bool,
                   delta_perp_funding_simple_apr_pct: FVal,
                   delta_defi_yield_apy_pct: FVal,
                   delta_total_carry_simple_pct: FVal,
                   delta_hedge_open_close_fee_pct: FVal,
                   delta_strategy_note: string,
                   hl_funding_cap_pct_per_hour: FVal,
                   hl_typical_rate_note: string, table_version: string,
                   table_source: string, regulatory_basis: string,
                   pii_note: string, not_financial_advice: string,
                   compliance_flags: seq<string>)
datatype Parsed = PBad | PVal(mantissa: int, scale: int)
datatype Scan = Scan(val: int, rest: string, count: nat)

// ---- Elementary helpers shared by body and specification ----

// The overflow threshold: 1.7976931348623157e308 as an exact integer.
function {:opaque} MaxFloatInt(): int
{ 179769313486231570000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000 }

function {:opaque} Pow10Int(n: nat): int
  ensures Pow10Int(n) > 0
  decreases n
{ if n == 0 then 1 else 10 * Pow10Int(n - 1) }
function {:opaque} IsDigit(c: char): bool { '0' <= c && c <= '9' }
function {:opaque} DigitVal(c: char): int { (c as int) - ('0' as int) }
function {:opaque} AbsInt(z: int): int { if z < 0 then -z else z }
function {:opaque} MinInt(a: int, b: int): int { if a < b then a else b }
function {:opaque} MaxInt(a: int, b: int): int { if a < b then b else a }
// Math.round(num / den) for den > 0: floor(x + 1/2), halves toward +infinity.
function {:opaque} RoundRat(num: int, den: int): int
{ if den <= 0 then 0 else (2 * num + den) / (2 * den) }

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
function {:opaque} ParseDecimalText(t: string): Parsed
{
  if t == "" then PBad
  else if t[0] == '-' then
    var p := ParseUnsigned(t[1..]);
    if p.PVal? then PVal(-p.mantissa, p.scale) else PBad
  else if t[0] == '+' then ParseUnsigned(t[1..])
  else ParseUnsigned(t)
}
function {:opaque} RatOfParsed(p: Parsed): Rat
{
  if !p.PVal? then Rat(0, 1)
  else if p.scale >= 0 then Rat(p.mantissa * Pow10Int(p.scale as nat), 1)
  else Rat(p.mantissa, Pow10Int((-p.scale) as nat))
}
// JS string-to-number whitespace, by code point so no invisible literal
// appears in this file.
function {:opaque} IsJsWs(c: char): bool
{
  var x := c as int;
  x == 9 || x == 10 || x == 11 || x == 12 || x == 13 || x == 32 ||
  x == 160 || x == 5760 || (8192 <= x && x <= 8202) || x == 8232 ||
  x == 8233 || x == 8239 || x == 8287 || x == 12288 || x == 65279
}
function {:opaque} TrimLeft(s: string): string
  decreases |s|
{ if |s| > 0 && IsJsWs(s[0]) then TrimLeft(s[1..]) else s }
function {:opaque} TrimRight(s: string): string
  decreases |s|
{ if |s| > 0 && IsJsWs(s[|s| - 1]) then TrimRight(s[..|s| - 1]) else s }
function {:opaque} TrimJs(s: string): string { TrimRight(TrimLeft(s)) }

function {:opaque} BaseDigitVal(c: char): int
{
  if IsDigit(c) then DigitVal(c)
  else if 'a' <= c && c <= 'f' then (c as int) - ('a' as int) + 10
  else if 'A' <= c && c <= 'F' then (c as int) - ('A' as int) + 10
  else -1
}
function {:opaque} ScanBase(s: string, base: int): Parsed
  decreases |s|
{
  if |s| == 0 then PBad
  else if BaseDigitVal(s[0]) < 0 || BaseDigitVal(s[0]) >= base then PBad
  else if |s| == 1 then PVal(BaseDigitVal(s[0]), 0)
  else
    var rest := ScanBase(s[1..], base);
    if rest.PVal? then PVal(BaseDigitVal(s[0]) * BasePow(base, |s| - 1) + rest.mantissa, 0)
    else PBad
}
function {:opaque} BasePow(base: int, n: nat): int
  requires base > 0
  ensures BasePow(base, n) > 0
  decreases n
{ if n == 0 then 1 else base * BasePow(base, n - 1) }
function {:opaque} XOfRat(r: Rat): XVal { XRat(r) }
function {:opaque} XInt(n: int): XVal { XRat(Rat(n, 1)) }
function {:opaque} XOfF(f: FVal): XVal
{
  match f
  case FInf(neg) => XInf(neg)
  case FUnits(u, d) => XRat(Rat(u, Pow10Int(d)))
}
// round_k(v) in the kernel: 0 for non-finite v, a signed Infinity when
// v * 10^k overflows, otherwise Math.round(v * 10^k) units of 10^-k.
function {:opaque} RoundK(x: XVal, k: nat): FVal
{
  match x
  case XNaN => FUnits(0, k)
  case XInf(neg) => FUnits(0, k)
  case XRat(r) =>
    if AbsInt(Pow10Int(k) * r.num) > MaxFloatInt() * r.den then FInf(r.num < 0)
    else FUnits(RoundRat(Pow10Int(k) * r.num, r.den), k)
}
function {:opaque} XNeg(x: XVal): XVal
{
  match x
  case XNaN => XNaN
  case XInf(neg) => XInf(!neg)
  case XRat(r) => XRat(Rat(-r.num, r.den))
}
function {:opaque} XAdd(x: XVal, y: XVal): XVal
{
  if x.XNaN? || y.XNaN? then XNaN
  else if x.XInf? && y.XInf? then if x.neg == y.neg then x else XNaN
  else if x.XInf? then x
  else if y.XInf? then y
  else
    var num := x.r.num * y.r.den + y.r.num * x.r.den;
    var den := x.r.den * y.r.den;
    if AbsInt(num) > MaxFloatInt() * den then XInf(num < 0)
    else XRat(Rat(num, den))
}
function {:opaque} XSub(x: XVal, y: XVal): XVal { XAdd(x, XNeg(y)) }
function {:opaque} XMul(x: XVal, y: XVal): XVal
{
  if x.XNaN? || y.XNaN? then XNaN
  else if x.XInf? || y.XInf? then
    var xZero := x.XRat? && x.r.num == 0;
    var yZero := y.XRat? && y.r.num == 0;
    if xZero || yZero then XNaN
    else
      var xn := if x.XInf? then x.neg else x.r.num < 0;
      var yn := if y.XInf? then y.neg else y.r.num < 0;
      XInf(xn != yn)
  else
    var num := x.r.num * y.r.num;
    var den := x.r.den * y.r.den;
    if AbsInt(num) > MaxFloatInt() * den then XInf(num < 0)
    else XRat(Rat(num, den))
}
function {:opaque} XDiv(x: XVal, y: XVal): XVal
{
  if x.XNaN? || y.XNaN? then XNaN
  else if x.XInf? && y.XInf? then XNaN
  else if y.XInf? then XRat(Rat(0, 1))
  else if x.XInf? then
    XInf(x.neg != (y.r.num < 0))
  else if y.r.num == 0 then
    if x.r.num == 0 then XNaN else XInf((x.r.num < 0) != (y.r.den < 0))
  else
    var num := x.r.num * y.r.den;
    var den := x.r.den * y.r.num;
    var n2 := if den < 0 then -num else num;
    var d2 := if den < 0 then -den else den;
    if AbsInt(n2) > MaxFloatInt() * d2 then XInf(n2 < 0)
    else XRat(Rat(n2, d2))
}
// Math.max(x, r) for a rational floor r: NaN stays NaN.
function {:opaque} XMaxRat(x: XVal, r: Rat): XVal
{
  match x
  case XNaN => XNaN
  case XInf(neg) => if neg then XRat(r) else x
  case XRat(q) => if q.num * r.den < r.num * q.den then XRat(r) else x
}
function {:opaque} XAbsGtInt(x: XVal, t: int): bool
{
  match x
  case XNaN => false
  case XInf(neg) => true
  case XRat(r) => AbsInt(r.num) > t * r.den
}
function {:opaque} XLeInt(x: XVal, t: int): bool
{
  match x
  case XNaN => false
  case XInf(neg) => neg
  case XRat(r) => r.num <= t * r.den
}
function {:opaque} XGtZero(x: XVal): bool
{
  match x
  case XNaN => false
  case XInf(neg) => !neg
  case XRat(r) => r.num > 0
}
function {:opaque} FPositive(f: FVal): bool
{
  match f
  case FInf(neg) => !neg
  case FUnits(u, d) => u > 0
}
function {:opaque} FGtInt(f: FVal, t: int): bool
{
  match f
  case FInf(neg) => !neg
  case FUnits(u, d) => u > t * Pow10Int(d)
}
function {:opaque} FGt(f: FVal, g: FVal): bool
{
  if f.FInf? && g.FInf? then !f.neg && g.neg
  else if f.FInf? then !f.neg
  else if g.FInf? then g.neg
  else f.units * Pow10Int(g.digits) > g.units * Pow10Int(f.digits)
}

// Number(string) for plain strings, before safeNum's finite gate.
function {:opaque} NumberOfString(s: string): NRes
{
  var t := TrimJs(s);
  if t == "" then NFinite(Rat(0, 1))
  else if t == "Infinity" || t == "+Infinity" || t == "-Infinity" then NNonFinite
  else if |t| > 2 && t[0] == '0' && (t[1] == 'x' || t[1] == 'X') then
    var p := ScanBase(t[2..], 16);
    if p.PVal? then NFinite(RatOfParsed(p)) else NNonFinite
  else if |t| > 2 && t[0] == '0' && (t[1] == 'b' || t[1] == 'B') then
    var p := ScanBase(t[2..], 2);
    if p.PVal? then NFinite(RatOfParsed(p)) else NNonFinite
  else if |t| > 2 && t[0] == '0' && (t[1] == 'o' || t[1] == 'O') then
    var p := ScanBase(t[2..], 8);
    if p.PVal? then NFinite(RatOfParsed(p)) else NNonFinite
  else
    var p := ParseDecimalText(t);
    if p.PVal? then NFinite(RatOfParsed(p)) else NNonFinite
}
function {:opaque} ValHasSymbol(v: Val): bool
  decreases v
{
  match v
  case Arr(items) => AnySymbol(items)
  case Sym(desc) => true
  case _ => false
}
function {:opaque} AnySymbol(items: seq<Val>): bool
  decreases items
{ |items| > 0 && (ValHasSymbol(items[0]) || AnySymbol(items[1..])) }

// Number(v) for plain JSON-like values plus BigInt, Symbol and function.
// A Symbol is the one plain value that throws.
function {:opaque} NumberOf(v: Val): NRes
  decreases v, 0
{
  match v
  case Missing => NNonFinite
  case Null => NFinite(Rat(0, 1))
  case Bool(b) => NFinite(Rat(if b then 1 else 0, 1))
  case Num(t) => if t == "NaN" || t == "Infinity" || t == "-Infinity"
                 then NNonFinite
                 else
                   var p := ParseDecimalText(t);
                   if p.PVal? then NFinite(RatOfParsed(p)) else NNonFinite
  case Str(s) => NumberOfString(s)
  case Big(t) =>
    var p := ParseDecimalText(t);
    if p.PVal? then NFinite(RatOfParsed(p)) else NNonFinite
  case Arr(items) =>
    if |items| == 0 then NFinite(Rat(0, 1))
    else if |items| == 1 then ArrElemNumber(items[0])
    else if AnySymbol(items) then NError("Cannot convert a Symbol value to a string")
    else NNonFinite
  case Obj(pairs) => NNonFinite
  case Sym(desc) => NError("Cannot convert a Symbol value to a number")
  case Func(t) => NNonFinite
}
// Number([x]) is Number(String(x)): missing and null become "", booleans
// and plain objects become NaN, a nested array recurses, a Symbol throws
// the string message.
function {:opaque} ArrElemNumber(v: Val): NRes
  decreases v, 1
{
  match v
  case Missing => NFinite(Rat(0, 1))
  case Null => NFinite(Rat(0, 1))
  case Bool(b) => NNonFinite
  case Obj(pairs) => NNonFinite
  case Sym(desc) => NError("Cannot convert a Symbol value to a string")
  case Func(t) => NNonFinite
  case _ => NumberOf(v)
}
// safeNum(v, def): Number(v) when finite, else the default. A finite
// exact value past MaxFloatInt is float Infinity, so it takes the default.
function {:opaque} SafeNumDef(v: Val, def: XVal): SRes
{
  var n := NumberOf(v);
  match n
  case NError(msg) => SError(msg)
  case NNonFinite => SNum(def)
  case NFinite(r) =>
    if AbsInt(r.num) <= MaxFloatInt() * r.den then SNum(XRat(r)) else SNum(def)
}

// String(v) for plain values; a Symbol inside an array throws.
function {:opaque} StringOf(v: Val): StrRes
  decreases v, 0
{
  match v
  case Missing => StrVal("undefined")
  case Null => StrVal("null")
  case Bool(b) => StrVal(if b then "true" else "false")
  case Num(t) => StrVal(t)
  case Str(s) => StrVal(s)
  case Big(t) => StrVal(t)
  case Arr(items) => JoinVals(items)
  case Obj(pairs) => StrVal("[object Object]")
  case Sym(desc) => StrVal("Symbol(" + desc + ")")
  case Func(t) => StrVal(t)
}
function {:opaque} JoinVals(items: seq<Val>): StrRes
  decreases items, 1
{
  if |items| == 0 then StrVal("")
  else
    var head := ArrElemString(items[0]);
    if head.StrError? then head
    else if |items| == 1 then head
    else
      var rest := JoinVals(items[1..]);
      if rest.StrError? then rest else StrVal(head.s + "," + rest.s)
}
function {:opaque} ArrElemString(v: Val): StrRes
  decreases v, 2
{
  match v
  case Missing => StrVal("")
  case Null => StrVal("")
  case Sym(desc) => StrError("Cannot convert a Symbol value to a string")
  case _ => StringOf(v)
}

function {:opaque} IsFalsy(v: Val): bool
{
  match v
  case Missing => true
  case Null => true
  case Bool(b) => !b
  case Num(t) => t == "0" || t == "-0" || t == "NaN"
  case Str(s) => s == ""
  case Big(t) => t == "0"
  case _ => false
}
function {:opaque} LowerChar(c: char): char
{ if 'A' <= c && c <= 'Z' then ((c as int) + 32) as char else c }
function {:opaque} LowerStr(s: string): string
  decreases |s|
{ if |s| == 0 then "" else [LowerChar(s[0])] + LowerStr(s[1..]) }
// (pp.venue || fallback).toLowerCase() and the venue2 form: a truthy
// non-string throws, with the kernel's exact message supplied by the caller.
function {:opaque} VenueName(v: Val, fallback: string, msg: string): StrRes
{
  if IsFalsy(v) then StrVal(fallback)
  else if v.Str? then StrVal(LowerStr(v.s))
  else StrError(msg)
}
// VENUE_FEES[name] || VENUE_FEES[fallback], including the inherited
// "constructor" and "__proto__" properties, whose taker_pct and
// cadence_hours are undefined (modelled as NaN defaults).
function {:opaque} VenueTable(name: string): VenueDef
{
  if name == "hyperliquid" then VDef(XRat(Rat(35, 1000)), XRat(Rat(1, 1)))
  else if name == "binance" then VDef(XRat(Rat(5, 100)), XRat(Rat(8, 1)))
  else if name == "bybit" then VDef(XRat(Rat(55, 1000)), XRat(Rat(8, 1)))
  else if name == "dydx_v4" then VDef(XRat(Rat(5, 100)), XRat(Rat(8, 1)))
  else if name == "okx" then VDef(XRat(Rat(5, 100)), XRat(Rat(8, 1)))
  else VDef(XNaN, XNaN)
}
function {:opaque} IsKnownVenue(name: string): bool
{
  name == "hyperliquid" || name == "binance" || name == "bybit" ||
  name == "dydx_v4" || name == "okx"
}
function {:opaque} VenueDefOf(name: string, fallback: string): VenueDef
{
  if IsKnownVenue(name) then VenueTable(name)
  else if name == "constructor" || name == "__proto__" then VDef(XNaN, XNaN)
  else VenueTable(fallback)
}

function {:opaque} AllAscii(s: string): bool
  decreases |s|
{ |s| == 0 || ((s[0] as int) < 128 && AllAscii(s[1..])) }
function {:opaque} AsciiVal(v: Val): bool
  decreases v
{
  match v
  case Str(s) => AllAscii(s)
  case Sym(desc) => AllAscii(desc)
  case Func(t) => AllAscii(t)
  case Arr(items) => AsciiVals(items)
  case Obj(pairs) => AsciiPairs(pairs)
  case _ => true
}
function {:opaque} AsciiVals(items: seq<Val>): bool
  decreases items
{ |items| == 0 || (AsciiVal(items[0]) && AsciiVals(items[1..])) }
function {:opaque} AsciiPairs(pairs: seq<Pair>): bool
  decreases pairs
{
  |pairs| == 0 ||
  (AllAscii(pairs[0].k) && AsciiVal(pairs[0].v) && AsciiPairs(pairs[1..]))
}
// The covered domain: plain ASCII text everywhere in the tagged input.
// The compound figures are left out for every input, covered or not.
function {:opaque} Covered(pp: PpIn): bool
{
  AsciiVal(pp.venue) && AsciiVal(pp.cadence_hours) &&
  AsciiVal(pp.funding_rate_pct_per_period) && AsciiVal(pp.taker_fee_pct) &&
  AsciiVal(pp.basis_spot_price) && AsciiVal(pp.basis_perp_price) &&
  AsciiVal(pp.venue2) && AsciiVal(pp.venue2_cadence_hours) &&
  AsciiVal(pp.venue2_funding_rate_pct_per_period) &&
  AsciiVal(pp.venue2_taker_fee_pct) && AsciiVal(pp.defi_yield_pct_annual) &&
  AsciiVal(pp.asset)
}

function {:opaque} CrossNote(): string
{ "Long venue1 (receive funding) + short venue2 (pay funding). Delta-neutral when position sizes match. Profitable when venue1_hourly > venue2_hourly and differential APR > round-trip fees." }
function {:opaque} DeltaNote(): string
{ "Hold collateral asset (e.g. Ethena sUSDe) for DeFi yield. Short perp hedges spot price exposure. Net APR = funding received + collateral yield. Fee drag = 2x taker fee for open+close of the hedge." }

// ---- Body ----

function {:opaque} MainBody(pp: PpIn): MainRes
{
  var venueRes := VenueName(pp.venue, "hyperliquid",
    "(pp.venue || \"hyperliquid\").toLowerCase is not a function");
  if venueRes.StrError? then MError(venueRes.msg)
  else
    var venue := venueRes.s;
    var vdef := VenueDefOf(venue, "hyperliquid");
    var cad := SafeNumDef(pp.cadence_hours, vdef.cadence);
    var rate := SafeNumDef(pp.funding_rate_pct_per_period, XRat(Rat(1, 100)));
    var taker := SafeNumDef(pp.taker_fee_pct, vdef.taker);
    var spotSafe := SafeNumDef(pp.basis_spot_price, XRat(Rat(60000, 1)));
    if cad.SError? then MError(cad.msg)
    else if rate.SError? then MError(rate.msg)
    else if taker.SError? then MError(taker.msg)
    else if spotSafe.SError? then MError(spotSafe.msg)
    else
      var spot := XMaxRat(spotSafe.x, Rat(1, 1000000));
      var perpSafe := SafeNumDef(pp.basis_perp_price, spot);
      if perpSafe.SError? then MError(perpSafe.msg)
      else
        var cadence := XMaxRat(cad.x, Rat(1, 10000));
        var takerX := XMaxRat(taker.x, Rat(0, 1));
        var perp := XMaxRat(perpSafe.x, Rat(1, 1000000));
        var hourly := RoundK(XDiv(rate.x, cadence), 6);
        var simple := RoundK(XMul(XOfF(hourly), XInt(8760)), 4);
        var basisUsd := RoundK(XSub(perp, spot), 6);
        var basisPct := RoundK(XMul(XDiv(XOfF(basisUsd), spot), XInt(100)), 6);
        var annualized := RoundK(XMul(XOfF(basisPct),
                                      XDiv(XInt(8760), cadence)), 4);
        MVal(Main(venue, cadence, rate.x, takerX, spot, perp, hourly, simple,
                  basisUsd, basisPct, annualized))
}
function {:opaque} CrossBody(pp: PpIn, m: Main): CrossRes
{
  var venue2Res := VenueName(pp.venue2, "",
    "(pp.venue2 || \"\").toLowerCase is not a function");
  if venue2Res.StrError? then CError(venue2Res.msg)
  else
    var venue2 := venue2Res.s;
    if venue2 == "" || venue2 == m.venue then
      CVal(Cross(false, venue2, FUnits(0, 6), FUnits(0, 6), FUnits(0, 6),
                 FUnits(0, 4), FUnits(0, 6), false, FUnits(0, 2), false))
    else
      var v2def := VenueDefOf(venue2, "binance");
      var v2cad := SafeNumDef(pp.venue2_cadence_hours, v2def.cadence);
      var v2rate := SafeNumDef(pp.venue2_funding_rate_pct_per_period,
                               XRat(Rat(3, 100)));
      var v2taker := SafeNumDef(pp.venue2_taker_fee_pct, v2def.taker);
      if v2cad.SError? then CError(v2cad.msg)
      else if v2rate.SError? then CError(v2rate.msg)
      else if v2taker.SError? then CError(v2taker.msg)
      else
        var v2cadence := XMaxRat(v2cad.x, Rat(1, 10000));
        var v2takerX := XMaxRat(v2taker.x, Rat(0, 1));
        var v2hourly := RoundK(XDiv(v2rate.x, v2cadence), 6);
        var diff := RoundK(XSub(XOfF(m.hourly), XOfF(v2hourly)), 6);
        var grossSimple := RoundK(XMul(XOfF(diff), XInt(8760)), 4);
        var roundTrip := RoundK(XMul(XInt(2), XAdd(m.taker, v2takerX)), 6);
        var daily := XMul(XOfF(diff), XInt(24));
        var daysPresent := XGtZero(daily);
        var days := if daysPresent
                    then RoundK(XDiv(XOfF(roundTrip), XDiv(daily, XInt(100))), 2)
                    else FUnits(0, 2);
        var viable := FPositive(diff) && FGt(grossSimple, roundTrip);
        CVal(Cross(true, venue2, RoundK(XOfF(m.hourly), 6), RoundK(XOfF(v2hourly), 6),
                   diff, grossSimple, roundTrip, daysPresent, days, viable))
}
function {:opaque} DeltaBody(pp: PpIn, m: Main): DeltaRes
{
  var defi := SafeNumDef(pp.defi_yield_pct_annual, XNaN);
  if defi.SError? then DError(defi.msg)
  else if defi.x.XRat? && defi.x.r.num >= 0 then
    DVal(Delta(true, RoundK(XOfF(m.simple), 4), RoundK(defi.x, 4),
               RoundK(XAdd(XOfF(m.simple), defi.x), 4),
               RoundK(XMul(XInt(2), m.taker), 6)))
  else
    DVal(Delta(false, FUnits(0, 4), FUnits(0, 4), FUnits(0, 4), FUnits(0, 6)))
}
function {:opaque} FlagsBody(m: Main, c: Cross): seq<string>
{
  var cap := if XAbsGtInt(m.rate, 4) && XLeInt(m.cadence, 1)
             then ["ABOVE_HL_FUNDING_CAP"] else [];
  var extreme := if FGtInt(m.simple, 500) || FGtInt(FNeg(m.simple), 500)
                 then ["EXTREME_ANNUALIZED_RATE"] else [];
  var arb := if c.present && !c.arb_viable
             then ["ARB_NOT_VIABLE_AFTER_FEES"] else [];
  cap + extreme + arb
}
function {:opaque} FNeg(f: FVal): FVal
{
  match f
  case FInf(neg) => FInf(!neg)
  case FUnits(u, d) => FUnits(-u, d)
}
function {:opaque} ErrorOutBody(msg: string): Out
{
  Out(OSStr(msg), "", "", FUnits(0, 6), FUnits(0, 6), FUnits(0, 6),
      FUnits(0, 4), FUnits(0, 6), FUnits(0, 6), FUnits(0, 6), FUnits(0, 6),
      FUnits(0, 4), false, "", FUnits(0, 6), "", FUnits(0, 6), FUnits(0, 6),
      FUnits(0, 4), FUnits(0, 6), false, FUnits(0, 2), false, "",
      false, FUnits(0, 4), FUnits(0, 4), FUnits(0, 4), FUnits(0, 6), "",
      FUnits(0, 0), "", "", "", "", "", "", [])
}
function {:opaque} OutBody(pp: PpIn): Out
{
  var mainRes := MainBody(pp);
  if mainRes.MError? then ErrorOutBody(mainRes.msg)
  else
    var m := mainRes.m;
    var crossRes := CrossBody(pp, m);
    if crossRes.CError? then ErrorOutBody(crossRes.msg)
    else
      var deltaRes := DeltaBody(pp, m);
      if deltaRes.DError? then ErrorOutBody(deltaRes.msg)
      else
        var assetRes := if IsFalsy(pp.asset) then StrVal("BTC")
                        else StringOf(pp.asset);
        if assetRes.StrError? then ErrorOutBody(assetRes.msg)
        else
          var c := crossRes.c;
          var d := deltaRes.d;
          Out(OSNull, m.venue, assetRes.s,
              RoundK(m.rate, 6), RoundK(m.cadence, 6), m.hourly, m.simple,
              RoundK(m.spot, 6), RoundK(m.perp, 6), m.basis_usd, m.basis_pct,
              m.annualized_basis,
              c.present, if c.present then m.venue else "",
              c.v1_hourly, if c.present then c.venue2 else "", c.v2_hourly,
              c.differential, c.gross_simple, c.round_trip_fee,
              c.days_present, c.days_to_break_even, c.arb_viable,
              if c.present then CrossNote() else "",
              d.present, d.perp_simple, d.defi_yield, d.total_simple,
              d.hedge_fee, if d.present then DeltaNote() else "",
              FUnits(4, 0),
              "Hyperliquid typical funding ~0.01%/hr (cap 4%/hr). Simple annualized at typical rate: 0.01 * 8760 = 87.6%. Compound: (1.0001)^8760 - 1 = ~143%.",
              "PERP-FUNDING-CARRY-2024",
              "Hyperliquid documentation 2024 (hourly funding cap 4%/hr, taker 3.5 bps); Binance perpetuals fee schedule 2024 (8h funding, taker 5 bps); Ethena sUSDe documentation for delta-neutral carry strategy. Compound APR: (1 + hourly_rate/100)^8760 - 1 using deterministic fdlibm pow.",
              "Perpetual futures funding is market-determined and changes continuously. Delta-neutral carry strategies combine DeFi and perpetual futures exposure; they are unregulated in most jurisdictions. Verify all rates with venue APIs before trading.",
              "ZERO PII: rate inputs and venue parameters only. No account, API key, wallet address, or personal data enters this kernel.",
              "Not financial or investment advice. Perpetual funding rates are volatile; liquidation risk, basis risk, and smart contract risk all apply. For informational purposes only.",
              FlagsBody(m, c))
}

// ---- Spec ----
// The same computation stated again, with the basis figures worked out
// before the hourly figures, the cross and delta presence tests stated
// in negated form, and the flags assembled by successive appends.

function {:opaque} MainSpec(pp: PpIn): MainRes
{
  var venueRes := VenueName(pp.venue, "hyperliquid",
    "(pp.venue || \"hyperliquid\").toLowerCase is not a function");
  if venueRes.StrError? then MError(venueRes.msg)
  else
    var venue := venueRes.s;
    var vdef := VenueDefOf(venue, "hyperliquid");
    var cad := SafeNumDef(pp.cadence_hours, vdef.cadence);
    var rate := SafeNumDef(pp.funding_rate_pct_per_period, XRat(Rat(1, 100)));
    var taker := SafeNumDef(pp.taker_fee_pct, vdef.taker);
    var spotSafe := SafeNumDef(pp.basis_spot_price, XRat(Rat(60000, 1)));
    if cad.SError? then MError(cad.msg)
    else if rate.SError? then MError(rate.msg)
    else if taker.SError? then MError(taker.msg)
    else if spotSafe.SError? then MError(spotSafe.msg)
    else
      var spot := XMaxRat(spotSafe.x, Rat(1, 1000000));
      var perpSafe := SafeNumDef(pp.basis_perp_price, spot);
      if perpSafe.SError? then MError(perpSafe.msg)
      else
        var cadence := XMaxRat(cad.x, Rat(1, 10000));
        var takerX := XMaxRat(taker.x, Rat(0, 1));
        var perp := XMaxRat(perpSafe.x, Rat(1, 1000000));
        var basisUsd := RoundK(XSub(perp, spot), 6);
        var basisPct := RoundK(XMul(XDiv(XOfF(basisUsd), spot), XInt(100)), 6);
        var annualized := RoundK(XMul(XOfF(basisPct),
                                      XDiv(XInt(8760), cadence)), 4);
        var hourly := RoundK(XDiv(rate.x, cadence), 6);
        var simple := RoundK(XMul(XOfF(hourly), XInt(8760)), 4);
        MVal(Main(venue, cadence, rate.x, takerX, spot, perp, hourly, simple,
                  basisUsd, basisPct, annualized))
}
function {:opaque} CrossSpec(pp: PpIn, m: Main): CrossRes
{
  var venue2Res := VenueName(pp.venue2, "",
    "(pp.venue2 || \"\").toLowerCase is not a function");
  if venue2Res.StrError? then CError(venue2Res.msg)
  else
    var venue2 := venue2Res.s;
    if !(venue2 != "" && venue2 != m.venue) then
      CVal(Cross(false, venue2, FUnits(0, 6), FUnits(0, 6), FUnits(0, 6),
                 FUnits(0, 4), FUnits(0, 6), false, FUnits(0, 2), false))
    else
      var v2def := VenueDefOf(venue2, "binance");
      var v2cad := SafeNumDef(pp.venue2_cadence_hours, v2def.cadence);
      var v2rate := SafeNumDef(pp.venue2_funding_rate_pct_per_period,
                               XRat(Rat(3, 100)));
      var v2taker := SafeNumDef(pp.venue2_taker_fee_pct, v2def.taker);
      if v2cad.SError? then CError(v2cad.msg)
      else if v2rate.SError? then CError(v2rate.msg)
      else if v2taker.SError? then CError(v2taker.msg)
      else
        var v2cadence := XMaxRat(v2cad.x, Rat(1, 10000));
        var v2takerX := XMaxRat(v2taker.x, Rat(0, 1));
        var v2hourly := RoundK(XDiv(v2rate.x, v2cadence), 6);
        var diff := RoundK(XSub(XOfF(m.hourly), XOfF(v2hourly)), 6);
        var grossSimple := RoundK(XMul(XOfF(diff), XInt(8760)), 4);
        var roundTrip := RoundK(XMul(XInt(2), XAdd(m.taker, v2takerX)), 6);
        var daily := XMul(XOfF(diff), XInt(24));
        var daysPresent := XGtZero(daily);
        var days := if daysPresent
                    then RoundK(XDiv(XOfF(roundTrip), XDiv(daily, XInt(100))), 2)
                    else FUnits(0, 2);
        var viable := FPositive(diff) && FGt(grossSimple, roundTrip);
        CVal(Cross(true, venue2, RoundK(XOfF(m.hourly), 6), RoundK(XOfF(v2hourly), 6),
                   diff, grossSimple, roundTrip, daysPresent, days, viable))
}
function {:opaque} DeltaSpec(pp: PpIn, m: Main): DeltaRes
{
  var defi := SafeNumDef(pp.defi_yield_pct_annual, XNaN);
  if defi.SError? then DError(defi.msg)
  else if !(defi.x.XRat? && defi.x.r.num >= 0) then
    DVal(Delta(false, FUnits(0, 4), FUnits(0, 4), FUnits(0, 4), FUnits(0, 6)))
  else
    DVal(Delta(true, RoundK(XOfF(m.simple), 4), RoundK(defi.x, 4),
               RoundK(XAdd(XOfF(m.simple), defi.x), 4),
               RoundK(XMul(XInt(2), m.taker), 6)))
}
function {:opaque} FlagsSpec(m: Main, c: Cross): seq<string>
{
  var flags: seq<string> := [];
  var flags1 := if XAbsGtInt(m.rate, 4) && XLeInt(m.cadence, 1)
                then flags + ["ABOVE_HL_FUNDING_CAP"] else flags;
  var flags2 := if FGtInt(m.simple, 500) || FGtInt(FNeg(m.simple), 500)
                then flags1 + ["EXTREME_ANNUALIZED_RATE"] else flags1;
  if c.present && !c.arb_viable then flags2 + ["ARB_NOT_VIABLE_AFTER_FEES"]
  else flags2
}
function {:opaque} ErrorOutSpec(msg: string): Out
{
  Out(OSStr(msg), "", "", FUnits(0, 6), FUnits(0, 6), FUnits(0, 6),
      FUnits(0, 4), FUnits(0, 6), FUnits(0, 6), FUnits(0, 6), FUnits(0, 6),
      FUnits(0, 4), false, "", FUnits(0, 6), "", FUnits(0, 6), FUnits(0, 6),
      FUnits(0, 4), FUnits(0, 6), false, FUnits(0, 2), false, "",
      false, FUnits(0, 4), FUnits(0, 4), FUnits(0, 4), FUnits(0, 6), "",
      FUnits(0, 0), "", "", "", "", "", "", [])
}
function {:opaque} OutSpec(pp: PpIn): Out
{
  var mainRes := MainSpec(pp);
  if mainRes.MError? then ErrorOutSpec(mainRes.msg)
  else
    var m := mainRes.m;
    var crossRes := CrossSpec(pp, m);
    if crossRes.CError? then ErrorOutSpec(crossRes.msg)
    else
      var deltaRes := DeltaSpec(pp, m);
      if deltaRes.DError? then ErrorOutSpec(deltaRes.msg)
      else
        var assetRes := if IsFalsy(pp.asset) then StrVal("BTC")
                        else StringOf(pp.asset);
        if assetRes.StrError? then ErrorOutSpec(assetRes.msg)
        else
          var c := crossRes.c;
          var d := deltaRes.d;
          Out(OSNull, m.venue, assetRes.s,
              RoundK(m.rate, 6), RoundK(m.cadence, 6), m.hourly, m.simple,
              RoundK(m.spot, 6), RoundK(m.perp, 6), m.basis_usd, m.basis_pct,
              m.annualized_basis,
              c.present, if c.present then m.venue else "",
              c.v1_hourly, if c.present then c.venue2 else "", c.v2_hourly,
              c.differential, c.gross_simple, c.round_trip_fee,
              c.days_present, c.days_to_break_even, c.arb_viable,
              if c.present then CrossNote() else "",
              d.present, d.perp_simple, d.defi_yield, d.total_simple,
              d.hedge_fee, if d.present then DeltaNote() else "",
              FUnits(4, 0),
              "Hyperliquid typical funding ~0.01%/hr (cap 4%/hr). Simple annualized at typical rate: 0.01 * 8760 = 87.6%. Compound: (1.0001)^8760 - 1 = ~143%.",
              "PERP-FUNDING-CARRY-2024",
              "Hyperliquid documentation 2024 (hourly funding cap 4%/hr, taker 3.5 bps); Binance perpetuals fee schedule 2024 (8h funding, taker 5 bps); Ethena sUSDe documentation for delta-neutral carry strategy. Compound APR: (1 + hourly_rate/100)^8760 - 1 using deterministic fdlibm pow.",
              "Perpetual futures funding is market-determined and changes continuously. Delta-neutral carry strategies combine DeFi and perpetual futures exposure; they are unregulated in most jurisdictions. Verify all rates with venue APIs before trading.",
              "ZERO PII: rate inputs and venue parameters only. No account, API key, wallet address, or personal data enters this kernel.",
              "Not financial or investment advice. Perpetual funding rates are volatile; liquidation risk, basis risk, and smart contract risk all apply. For informational purposes only.",
              FlagsSpec(m, c))
}

lemma MainEq(pp: PpIn)
  ensures MainBody(pp) == MainSpec(pp)
{ reveal MainBody, MainSpec; }
lemma CrossEq(pp: PpIn, m: Main)
  ensures CrossBody(pp, m) == CrossSpec(pp, m)
{ reveal CrossBody, CrossSpec; }
lemma DeltaEq(pp: PpIn, m: Main)
  ensures DeltaBody(pp, m) == DeltaSpec(pp, m)
{ reveal DeltaBody, DeltaSpec; }
lemma FlagsEq(m: Main, c: Cross)
  ensures FlagsBody(m, c) == FlagsSpec(m, c)
{ reveal FlagsBody, FlagsSpec; }
lemma ErrorOutEq(msg: string)
  ensures ErrorOutBody(msg) == ErrorOutSpec(msg)
{ reveal ErrorOutBody, ErrorOutSpec; }
lemma OutEq(pp: PpIn)
  ensures OutBody(pp) == OutSpec(pp)
{
  reveal OutBody, OutSpec, MainBody, MainSpec, CrossBody, CrossSpec,
    DeltaBody, DeltaSpec, FlagsBody, FlagsSpec, ErrorOutBody, ErrorOutSpec;
}

// One ensures per line, each fixing one output field to the separately
// stated specification value, on the covered (plain ASCII) domain. The
// compliance_flags sequence is fixed as a whole sequence by that equality.
// The four compound fields named first above are not in Out at all.
method TwinCompute(pp: PpIn) returns (o: Out)
  ensures o.error == OutSpec(pp).error
  ensures o.venue == OutSpec(pp).venue
  ensures o.asset == OutSpec(pp).asset
  ensures o.funding_rate_pct_per_period == OutSpec(pp).funding_rate_pct_per_period
  ensures o.cadence_hours == OutSpec(pp).cadence_hours
  ensures o.hourly_rate_pct == OutSpec(pp).hourly_rate_pct
  ensures o.simple_annualized_rate_pct == OutSpec(pp).simple_annualized_rate_pct
  ensures o.basis_spot_price == OutSpec(pp).basis_spot_price
  ensures o.basis_perp_price == OutSpec(pp).basis_perp_price
  ensures o.basis_usd == OutSpec(pp).basis_usd
  ensures o.basis_pct == OutSpec(pp).basis_pct
  ensures o.annualized_basis_pct == OutSpec(pp).annualized_basis_pct
  ensures o.cross_present == OutSpec(pp).cross_present
  ensures o.cross_venue1 == OutSpec(pp).cross_venue1
  ensures o.cross_venue1_hourly_rate_pct == OutSpec(pp).cross_venue1_hourly_rate_pct
  ensures o.cross_venue2 == OutSpec(pp).cross_venue2
  ensures o.cross_venue2_hourly_rate_pct == OutSpec(pp).cross_venue2_hourly_rate_pct
  ensures o.cross_differential_hourly_pct == OutSpec(pp).cross_differential_hourly_pct
  ensures o.cross_gross_simple_arb_apr_pct == OutSpec(pp).cross_gross_simple_arb_apr_pct
  ensures o.cross_round_trip_fee_pct == OutSpec(pp).cross_round_trip_fee_pct
  ensures o.cross_days_present == OutSpec(pp).cross_days_present
  ensures o.cross_days_to_break_even == OutSpec(pp).cross_days_to_break_even
  ensures o.cross_arb_viable == OutSpec(pp).cross_arb_viable
  ensures o.cross_note == OutSpec(pp).cross_note
  ensures o.delta_present == OutSpec(pp).delta_present
  ensures o.delta_perp_funding_simple_apr_pct == OutSpec(pp).delta_perp_funding_simple_apr_pct
  ensures o.delta_defi_yield_apy_pct == OutSpec(pp).delta_defi_yield_apy_pct
  ensures o.delta_total_carry_simple_pct == OutSpec(pp).delta_total_carry_simple_pct
  ensures o.delta_hedge_open_close_fee_pct == OutSpec(pp).delta_hedge_open_close_fee_pct
  ensures o.delta_strategy_note == OutSpec(pp).delta_strategy_note
  ensures o.hl_funding_cap_pct_per_hour == OutSpec(pp).hl_funding_cap_pct_per_hour
  ensures o.hl_typical_rate_note == OutSpec(pp).hl_typical_rate_note
  ensures o.table_version == OutSpec(pp).table_version
  ensures o.table_source == OutSpec(pp).table_source
  ensures o.regulatory_basis == OutSpec(pp).regulatory_basis
  ensures o.pii_note == OutSpec(pp).pii_note
  ensures o.not_financial_advice == OutSpec(pp).not_financial_advice
  ensures o.compliance_flags == OutSpec(pp).compliance_flags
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
  assert o.venue == OutSpec(pp).venue;
  assert o.asset == OutSpec(pp).asset;
  assert o.funding_rate_pct_per_period == OutSpec(pp).funding_rate_pct_per_period;
  assert o.cadence_hours == OutSpec(pp).cadence_hours;
  assert o.hourly_rate_pct == OutSpec(pp).hourly_rate_pct;
  assert o.simple_annualized_rate_pct == OutSpec(pp).simple_annualized_rate_pct;
  assert o.basis_spot_price == OutSpec(pp).basis_spot_price;
  assert o.basis_perp_price == OutSpec(pp).basis_perp_price;
  assert o.basis_usd == OutSpec(pp).basis_usd;
  assert o.basis_pct == OutSpec(pp).basis_pct;
  assert o.annualized_basis_pct == OutSpec(pp).annualized_basis_pct;
  assert o.cross_present == OutSpec(pp).cross_present;
  assert o.cross_venue1 == OutSpec(pp).cross_venue1;
  assert o.cross_venue1_hourly_rate_pct == OutSpec(pp).cross_venue1_hourly_rate_pct;
  assert o.cross_venue2 == OutSpec(pp).cross_venue2;
  assert o.cross_venue2_hourly_rate_pct == OutSpec(pp).cross_venue2_hourly_rate_pct;
  assert o.cross_differential_hourly_pct == OutSpec(pp).cross_differential_hourly_pct;
  assert o.cross_gross_simple_arb_apr_pct == OutSpec(pp).cross_gross_simple_arb_apr_pct;
  assert o.cross_round_trip_fee_pct == OutSpec(pp).cross_round_trip_fee_pct;
  assert o.cross_days_present == OutSpec(pp).cross_days_present;
  assert o.cross_days_to_break_even == OutSpec(pp).cross_days_to_break_even;
  assert o.cross_arb_viable == OutSpec(pp).cross_arb_viable;
  assert o.cross_note == OutSpec(pp).cross_note;
  assert o.delta_present == OutSpec(pp).delta_present;
  assert o.delta_perp_funding_simple_apr_pct == OutSpec(pp).delta_perp_funding_simple_apr_pct;
  assert o.delta_defi_yield_apy_pct == OutSpec(pp).delta_defi_yield_apy_pct;
  assert o.delta_total_carry_simple_pct == OutSpec(pp).delta_total_carry_simple_pct;
  assert o.delta_hedge_open_close_fee_pct == OutSpec(pp).delta_hedge_open_close_fee_pct;
  assert o.delta_strategy_note == OutSpec(pp).delta_strategy_note;
  assert o.hl_funding_cap_pct_per_hour == OutSpec(pp).hl_funding_cap_pct_per_hour;
  assert o.hl_typical_rate_note == OutSpec(pp).hl_typical_rate_note;
  assert o.table_version == OutSpec(pp).table_version;
  assert o.table_source == OutSpec(pp).table_source;
  assert o.regulatory_basis == OutSpec(pp).regulatory_basis;
  assert o.pii_note == OutSpec(pp).pii_note;
  assert o.not_financial_advice == OutSpec(pp).not_financial_advice;
  assert o.compliance_flags == OutSpec(pp).compliance_flags;
}

lemma Pow10Step(n: nat)
  ensures Pow10Int(n + 1) == 10 * Pow10Int(n)
{ reveal Pow10Int; }
lemma Pow10Small()
  ensures Pow10Int(2) == 100
  ensures Pow10Int(4) == 10000
  ensures Pow10Int(6) == 1000000
{
  reveal Pow10Int;
  assert Pow10Int(0) == 1;
  assert Pow10Int(1) == 10;
  assert Pow10Int(2) == 100;
  assert Pow10Int(3) == 1000;
  assert Pow10Int(4) == 10000;
  assert Pow10Int(5) == 100000;
  assert Pow10Int(6) == 1000000;
}
lemma MaxFloatIntBig()
  ensures MaxFloatInt() > 1000000000000000000
{
  reveal MaxFloatInt;
}

// Concrete pins for the elementary helpers shared by body and specification,
// so a change to one of them is caught by the verifier on its own.
lemma LowerNoUpper(s: string)
  requires forall i :: 0 <= i < |s| ==> !('A' <= s[i] && s[i] <= 'Z')
  ensures LowerStr(s) == s
  decreases |s|
{
  reveal LowerStr, LowerChar;
  if |s| > 0 { LowerNoUpper(s[1..]); }
}
lemma PinsRoundAndArith()
{
  reveal RoundRat, AbsInt, MinInt, MaxInt, RoundK, XAdd, XSub, XMul, XDiv,
    XNeg, XMaxRat, XOfF, XInt, XAbsGtInt, XLeInt, XGtZero, FPositive,
    FGtInt, FGt, FNeg, MaxFloatInt;
  Pow10Small();
  MaxFloatIntBig();
  assert RoundRat(1, 2) == 1;
  assert RoundRat(-1, 2) == 0;
  assert RoundRat(-3, 2) == -1;
  assert RoundK(XRat(Rat(1005, 1000)), 2) == FUnits(101, 2);
  assert RoundK(XRat(Rat(-1005, 1000)), 2) == FUnits(-100, 2);
  assert RoundK(XNaN, 6) == FUnits(0, 6);
  assert RoundK(XInf(false), 6) == FUnits(0, 6);
  assert XAdd(XRat(Rat(1, 2)), XRat(Rat(1, 3))) == XRat(Rat(5, 6));
  assert XSub(XRat(Rat(1, 2)), XRat(Rat(1, 3))) == XRat(Rat(1, 6));
  assert XMul(XRat(Rat(2, 3)), XRat(Rat(3, 4))) == XRat(Rat(6, 12));
  assert XDiv(XRat(Rat(1, 2)), XRat(Rat(1, 4))) == XRat(Rat(4, 2));
  assert XAdd(XInf(false), XInf(true)) == XNaN;
  assert XMul(XInf(false), XRat(Rat(0, 1))) == XNaN;
  assert XDiv(XInf(false), XInf(false)) == XNaN;
  assert XMaxRat(XNaN, Rat(1, 10000)) == XNaN;
  assert XMaxRat(XRat(Rat(-5, 1)), Rat(0, 1)) == XRat(Rat(0, 1));
  assert XAbsGtInt(XRat(Rat(-5, 1)), 4);
  assert !XAbsGtInt(XRat(Rat(4, 1)), 4);
  assert XLeInt(XRat(Rat(1, 1)), 1);
  assert !XLeInt(XNaN, 1);
  assert XGtZero(XInf(false));
  assert !XGtZero(XNaN);
  assert FPositive(FUnits(1, 6));
  assert !FPositive(FUnits(0, 6));
  assert FGtInt(FUnits(5000001, 4), 500);
  assert !FGtInt(FUnits(5000000, 4), 500);
  assert FGt(FUnits(170001, 6), FUnits(17, 2));
  assert FNeg(FUnits(5, 2)) == FUnits(-5, 2);
  assert AbsInt(-3) == 3;
  assert MinInt(5, 9) == 5;
  assert MaxInt(0, -7) == 0;
}
lemma PinsNumberAndString()
{
  reveal NumberOf, ArrElemNumber, AnySymbol, ValHasSymbol, NumberOfString,
    SafeNumDef, ParseDecimalText, ParseUnsigned, ScanDigits, IsDigit,
    DigitVal, Pow10Int, RatOfParsed, TrimJs, TrimLeft, TrimRight, IsJsWs,
    ScanBase, BaseDigitVal, BasePow, AbsInt, MaxFloatInt, StringOf,
    JoinVals, ArrElemString, IsFalsy, LowerChar, LowerStr, VenueName;
  MaxFloatIntBig();
  assert NumberOf(Missing) == NNonFinite;
  assert NumberOf(Null) == NFinite(Rat(0, 1));
  assert NumberOf(Bool(true)) == NFinite(Rat(1, 1));
  assert NumberOf(Bool(false)) == NFinite(Rat(0, 1));
  assert Pow10Int(0) == 1;
  assert Pow10Int(1) == 10;
  assert Pow10Int(2) == 100;
  assert ScanDigits("12.5") == Scan(12, ".5", 2);
  assert ParseDecimalText("12.5") == PVal(125, -1);
  assert RatOfParsed(PVal(125, -1)) == Rat(125, 10);
  assert NumberOf(Num("12.5")) == NFinite(Rat(125, 10));
  assert NumberOf(Num("NaN")) == NNonFinite;
  assert TrimJs(" 12.5 ") == "12.5";
  assert NumberOfString(" 12.5 ") == NFinite(Rat(125, 10));
  assert NumberOf(Str(" 12.5 ")) == NFinite(Rat(125, 10));
  assert NumberOf(Str("")) == NFinite(Rat(0, 1));
  assert ScanBase("10", 16) == PVal(16, 0);
  assert NumberOf(Str("0x10")) == NFinite(Rat(16, 1));
  assert ScanBase("101", 2) == PVal(5, 0);
  assert NumberOf(Str("0b101")) == NFinite(Rat(5, 1));
  assert ScanBase("17", 8) == PVal(15, 0);
  assert NumberOf(Str("0o17")) == NFinite(Rat(15, 1));
  assert NumberOf(Str("-0x10")) == NNonFinite;
  assert NumberOf(Str("garbage")) == NNonFinite;
  assert NumberOf(Big("42")) == NFinite(Rat(42, 1));
  assert NumberOf(Arr([])) == NFinite(Rat(0, 1));
  assert NumberOf(Arr([Num("5")])) == NFinite(Rat(5, 1));
  assert NumberOf(Arr([Bool(true)])) == NNonFinite;
  assert NumberOf(Arr([Null])) == NFinite(Rat(0, 1));
  assert NumberOf(Arr([Missing])) == NFinite(Rat(0, 1));
  assert NumberOf(Arr([Arr([Num("5")])])) == NFinite(Rat(5, 1));
  assert NumberOf(Arr([Num("1"), Num("2")])) == NNonFinite;
  assert NumberOf(Obj([])) == NNonFinite;
  assert NumberOf(Func("function foo(){}")) == NNonFinite;
  assert NumberOf(Sym("x")) ==
    NError("Cannot convert a Symbol value to a number");
  assert NumberOf(Arr([Sym("x")])) ==
    NError("Cannot convert a Symbol value to a string");
  assert SafeNumDef(Str("garbage"), XRat(Rat(1, 100))) == SNum(XRat(Rat(1, 100)));
  assert SafeNumDef(Null, XRat(Rat(1, 100))) == SNum(XRat(Rat(0, 1)));
  assert SafeNumDef(Missing, XNaN) == SNum(XNaN);
  assert StringOf(Sym("eth")) == StrVal("Symbol(eth)");
  assert StringOf(Arr([Str("E"), Null, Num("2")])) == StrVal("E,,2");
  assert StringOf(Obj([])) == StrVal("[object Object]");
  assert StringOf(Arr([Sym("x")])) ==
    StrError("Cannot convert a Symbol value to a string");
  assert IsFalsy(Num("0"));
  assert IsFalsy(Str(""));
  assert !IsFalsy(Arr([]));
  assert LowerStr("BiNaNcE") == "binance";
  assert LowerStr(" Kraken ") == " kraken ";
  assert VenueName(Num("123"), "hyperliquid", "msg") == StrError("msg");
  assert VenueName(Missing, "hyperliquid", "msg") == StrVal("hyperliquid");
}
lemma PinsVenueTable()
{
  reveal VenueTable, IsKnownVenue, VenueDefOf, CrossNote, DeltaNote;
  assert VenueDefOf("hyperliquid", "binance") ==
    VDef(XRat(Rat(35, 1000)), XRat(Rat(1, 1)));
  assert VenueDefOf("binance", "hyperliquid") ==
    VDef(XRat(Rat(5, 100)), XRat(Rat(8, 1)));
  assert VenueDefOf("bybit", "hyperliquid") ==
    VDef(XRat(Rat(55, 1000)), XRat(Rat(8, 1)));
  assert VenueDefOf("dydx_v4", "hyperliquid") ==
    VDef(XRat(Rat(5, 100)), XRat(Rat(8, 1)));
  assert VenueDefOf("okx", "hyperliquid") ==
    VDef(XRat(Rat(5, 100)), XRat(Rat(8, 1)));
  assert VenueDefOf("kraken", "hyperliquid") ==
    VDef(XRat(Rat(35, 1000)), XRat(Rat(1, 1)));
  assert VenueDefOf("kraken", "binance") ==
    VDef(XRat(Rat(5, 100)), XRat(Rat(8, 1)));
  assert VenueDefOf("constructor", "hyperliquid") == VDef(XNaN, XNaN);
  assert VenueDefOf("__proto__", "binance") == VDef(XNaN, XNaN);
  assert CrossNote() ==
    "Long venue1 (receive funding) + short venue2 (pay funding). Delta-neutral when position sizes match. Profitable when venue1_hourly > venue2_hourly and differential APR > round-trip fees.";
  assert DeltaNote() ==
    "Hold collateral asset (e.g. Ethena sUSDe) for DeFi yield. Short perp hedges spot price exposure. Net APR = funding received + collateral yield. Fee drag = 2x taker fee for open+close of the hedge.";
}

// Example lemmas. Numeric outputs are FUnits(units, digits): the value
// units * 10^-digits, or a signed Infinity tag.
lemma ExampleDefault()
{
  var pp := PpIn(Missing, Missing, Missing, Missing, Missing, Missing,
                 Missing, Missing, Missing, Missing, Missing, Missing);
  var m := Main("hyperliquid", XRat(Rat(1, 1)), XRat(Rat(1, 100)),
                XRat(Rat(35, 1000)), XRat(Rat(60000, 1)), XRat(Rat(60000, 1)),
                FUnits(10000, 6), FUnits(876000, 4), FUnits(0, 6),
                FUnits(0, 6), FUnits(0, 4));
  reveal MainSpec, CrossSpec, DeltaSpec, FlagsSpec, VenueName, VenueDefOf,
    VenueTable, IsKnownVenue, SafeNumDef, NumberOf, AbsInt, MaxFloatInt,
    RoundK, RoundRat, Pow10Int, XOfF, XInt, XAdd, XSub, XMul, XDiv, XNeg,
    XMaxRat, XAbsGtInt, XLeInt, XGtZero, FPositive, FGtInt, FGt, FNeg,
    IsFalsy, Covered, AsciiVal;
  Pow10Small();
  MaxFloatIntBig();
  assert Covered(pp);
  assert MainSpec(pp) == MVal(m);
  assert CrossSpec(pp, m) == CVal(Cross(false, "", FUnits(0, 6), FUnits(0, 6),
    FUnits(0, 6), FUnits(0, 4), FUnits(0, 6), false, FUnits(0, 2), false));
  assert DeltaSpec(pp, m) == DVal(Delta(false, FUnits(0, 4), FUnits(0, 4),
    FUnits(0, 4), FUnits(0, 6)));
  assert FlagsSpec(m, Cross(false, "", FUnits(0, 6), FUnits(0, 6),
    FUnits(0, 6), FUnits(0, 4), FUnits(0, 6), false, FUnits(0, 2),
    false)) == [];
}
lemma ExampleBasisAndHourly()
{
  var pp := PpIn(Str("hyperliquid"), Num("1"), Num("0.01"), Num("0.035"),
                 Num("65000"), Num("65130"), Str("binance"), Num("8"),
                 Num("0.03"), Num("0.05"), Num("13.5"), Str("ETH"));
  var m := Main("hyperliquid", XRat(Rat(1, 1)), XRat(Rat(1, 100)),
                XRat(Rat(35, 1000)), XRat(Rat(65000, 1)), XRat(Rat(65130, 1)),
                FUnits(10000, 6), FUnits(876000, 4), FUnits(130000000, 6),
                FUnits(200000, 6), FUnits(17520000, 4));
  reveal MainSpec, VenueName, VenueDefOf, VenueTable, IsKnownVenue,
    SafeNumDef, NumberOf, ParseDecimalText, ParseUnsigned, ScanDigits,
    IsDigit, DigitVal, Pow10Int, RatOfParsed, AbsInt, MaxFloatInt, RoundK,
    RoundRat, XOfF, XInt, XAdd, XSub, XMul, XDiv, XNeg, XMaxRat, IsFalsy,
    LowerChar, LowerStr;
  Pow10Small();
  MaxFloatIntBig();
  LowerNoUpper("hyperliquid");
  assert SafeNumDef(pp.cadence_hours, XRat(Rat(1, 1))) == SNum(XRat(Rat(1, 1)));
  assert SafeNumDef(pp.funding_rate_pct_per_period, XRat(Rat(1, 100))) ==
    SNum(XRat(Rat(1, 100)));
  assert ScanDigits("035") == Scan(35, "", 3);
  assert ParseDecimalText("0.035") == PVal(35, -3);
  assert SafeNumDef(pp.taker_fee_pct, XRat(Rat(35, 1000))) ==
    SNum(XRat(Rat(35, 1000)));
  assert SafeNumDef(pp.basis_spot_price, XRat(Rat(60000, 1))) ==
    SNum(XRat(Rat(65000, 1)));
  assert SafeNumDef(pp.basis_perp_price, XRat(Rat(65000, 1))) ==
    SNum(XRat(Rat(65130, 1)));
  assert RoundK(XDiv(XRat(Rat(1, 100)), XRat(Rat(1, 1))), 6) ==
    FUnits(10000, 6);
  assert RoundK(XSub(XRat(Rat(65130, 1)), XRat(Rat(65000, 1))), 6) ==
    FUnits(130000000, 6);
  assert MainSpec(pp) == MVal(m);
}
lemma ExampleCrossArb()
{
  var pp := PpIn(Str("hyperliquid"), Num("1"), Num("0.01"), Num("0.035"),
                 Num("65000"), Num("65130"), Str("binance"), Num("8"),
                 Num("0.03"), Num("0.05"), Num("13.5"), Str("ETH"));
  var m := Main("hyperliquid", XRat(Rat(1, 1)), XRat(Rat(1, 100)),
                XRat(Rat(35, 1000)), XRat(Rat(65000, 1)), XRat(Rat(65130, 1)),
                FUnits(10000, 6), FUnits(876000, 4), FUnits(130000000, 6),
                FUnits(200000, 6), FUnits(17520000, 4));
  reveal CrossSpec, FlagsSpec, VenueName, VenueDefOf, VenueTable,
    IsKnownVenue, SafeNumDef, NumberOf, ParseDecimalText, ParseUnsigned,
    ScanDigits, IsDigit, DigitVal, Pow10Int, RatOfParsed, AbsInt,
    MaxFloatInt, RoundK, RoundRat, XOfF, XInt, XAdd, XSub, XMul, XDiv,
    XNeg, XMaxRat, XAbsGtInt, XLeInt, XGtZero, FPositive, FGtInt, FGt,
    FNeg, IsFalsy, LowerChar, LowerStr;
  Pow10Small();
  MaxFloatIntBig();
  LowerNoUpper("binance");
  assert CrossSpec(pp, m) ==
    CVal(Cross(true, "binance", FUnits(10000, 6), FUnits(3750, 6),
               FUnits(6250, 6), FUnits(547500, 4), FUnits(170000, 6),
               true, FUnits(11333, 2), true));
  assert FlagsSpec(m, Cross(true, "binance", FUnits(10000, 6),
    FUnits(3750, 6), FUnits(6250, 6), FUnits(547500, 4), FUnits(170000, 6),
    true, FUnits(11333, 2), true)) == [];
}
lemma ExampleDeltaCarry()
{
  var pp := PpIn(Str("hyperliquid"), Num("1"), Num("0.01"), Num("0.035"),
                 Num("65000"), Num("65130"), Str("binance"), Num("8"),
                 Num("0.03"), Num("0.05"), Num("13.5"), Str("ETH"));
  var m := Main("hyperliquid", XRat(Rat(1, 1)), XRat(Rat(1, 100)),
                XRat(Rat(35, 1000)), XRat(Rat(65000, 1)), XRat(Rat(65130, 1)),
                FUnits(10000, 6), FUnits(876000, 4), FUnits(130000000, 6),
                FUnits(200000, 6), FUnits(17520000, 4));
  reveal DeltaSpec, SafeNumDef, NumberOf, ParseDecimalText, ParseUnsigned,
    ScanDigits, IsDigit, DigitVal, Pow10Int, RatOfParsed, AbsInt,
    MaxFloatInt, RoundK, RoundRat, XOfF, XInt, XAdd, XMul, XNeg;
  Pow10Small();
  MaxFloatIntBig();
  assert ScanDigits("5") == Scan(5, "", 1);
  assert ParseDecimalText("13.5") == PVal(135, -1);
  assert SafeNumDef(pp.defi_yield_pct_annual, XNaN) ==
    SNum(XRat(Rat(135, 10)));
  assert RoundK(XRat(Rat(135, 10)), 4) == FUnits(135000, 4);
  assert RoundK(XAdd(XOfF(FUnits(876000, 4)), XRat(Rat(135, 10))), 4) ==
    FUnits(1011000, 4);
  assert DeltaSpec(pp, m) ==
    DVal(Delta(true, FUnits(876000, 4), FUnits(135000, 4),
               FUnits(1011000, 4), FUnits(70000, 6)));
}
lemma ExamplePrototypeAndNullDefi()
{
  var pp := PpIn(Str("constructor"), Missing, Missing, Missing, Missing,
                 Missing, Missing, Missing, Missing, Missing, Null,
                 Sym("eth"));
  var m := Main("constructor", XNaN, XRat(Rat(1, 100)), XNaN,
                XRat(Rat(60000, 1)), XRat(Rat(60000, 1)), FUnits(0, 6),
                FUnits(0, 4), FUnits(0, 6), FUnits(0, 6), FUnits(0, 4));
  reveal MainSpec, DeltaSpec, VenueName, VenueDefOf, VenueTable,
    IsKnownVenue, SafeNumDef, NumberOf, AbsInt, MaxFloatInt, RoundK,
    RoundRat, Pow10Int, XOfF, XInt, XAdd, XSub, XMul, XDiv, XNeg, XMaxRat,
    StringOf, IsFalsy, LowerChar, LowerStr;
  Pow10Small();
  MaxFloatIntBig();
  LowerNoUpper("constructor");
  assert MainSpec(pp) == MVal(m);
  assert DeltaSpec(pp, m) ==
    DVal(Delta(true, FUnits(0, 4), FUnits(0, 4), FUnits(0, 4),
               FUnits(0, 6)));
  assert StringOf(pp.asset) == StrVal("Symbol(eth)");
}
lemma ExampleCapUsesPerPeriodRate()
{
  var pp := PpIn(Missing, Num("8"), Num("100"), Missing, Missing, Missing,
                 Missing, Missing, Missing, Missing, Missing, Missing);
  var m := Main("hyperliquid", XRat(Rat(8, 1)), XRat(Rat(100, 1)),
                XRat(Rat(35, 1000)), XRat(Rat(60000, 1)), XRat(Rat(60000, 1)),
                FUnits(12500000, 6), FUnits(1095000000, 4), FUnits(0, 6),
                FUnits(0, 6), FUnits(0, 4));
  var pp2 := PpIn(Missing, Num("1"), Num("-5"), Missing, Missing, Missing,
                  Missing, Missing, Missing, Missing, Missing, Missing);
  var m2 := Main("hyperliquid", XRat(Rat(1, 1)), XRat(Rat(-5, 1)),
                 XRat(Rat(35, 1000)), XRat(Rat(60000, 1)),
                 XRat(Rat(60000, 1)), FUnits(-5000000, 6),
                 FUnits(-438000000, 4), FUnits(0, 6), FUnits(0, 6),
                 FUnits(0, 4));
  var absent := Cross(false, "", FUnits(0, 6), FUnits(0, 6), FUnits(0, 6),
                      FUnits(0, 4), FUnits(0, 6), false, FUnits(0, 2),
                      false);
  reveal MainSpec, FlagsSpec, VenueName, VenueDefOf, VenueTable,
    IsKnownVenue, SafeNumDef, NumberOf, ParseDecimalText, ParseUnsigned,
    ScanDigits, IsDigit, DigitVal, Pow10Int, RatOfParsed, AbsInt,
    MaxFloatInt, RoundK, RoundRat, XOfF, XInt, XAdd, XSub, XMul, XDiv,
    XNeg, XMaxRat, XAbsGtInt, XLeInt, FGtInt, FNeg, IsFalsy;
  Pow10Small();
  MaxFloatIntBig();
  assert MainSpec(pp) == MVal(m);
  assert FlagsSpec(m, absent) == ["EXTREME_ANNUALIZED_RATE"];
  assert MainSpec(pp2) == MVal(m2);
  assert FlagsSpec(m2, absent) ==
    ["ABOVE_HL_FUNDING_CAP", "EXTREME_ANNUALIZED_RATE"];
}
lemma ExampleVenueThrowAndSymbolRate()
{
  var pp := PpIn(Num("123"), Missing, Missing, Missing, Missing, Missing,
                 Missing, Missing, Missing, Missing, Missing, Missing);
  var o := OutSpec(pp);
  var pp2 := PpIn(Missing, Missing, Sym("x"), Missing, Missing, Missing,
                  Missing, Missing, Missing, Missing, Missing, Missing);
  var o2 := OutSpec(pp2);
  reveal OutSpec, MainSpec, CrossSpec, DeltaSpec, FlagsSpec, ErrorOutSpec,
    VenueName, VenueDefOf, VenueTable, IsKnownVenue, SafeNumDef, NumberOf,
    AbsInt, MaxFloatInt, RoundK, RoundRat, Pow10Int, XOfF, XInt, XAdd,
    XSub, XMul, XDiv, XNeg, XMaxRat, XAbsGtInt, XLeInt, XGtZero,
    FPositive, FGtInt, FGt, FNeg, StringOf, IsFalsy, LowerChar, LowerStr,
    CrossNote, DeltaNote, Covered, AsciiVal;
  Pow10Small();
  MaxFloatIntBig();
  assert Covered(pp);
  assert o.error ==
    OSStr("(pp.venue || \"hyperliquid\").toLowerCase is not a function");
  assert o2.error == OSStr("Cannot convert a Symbol value to a number");
}
