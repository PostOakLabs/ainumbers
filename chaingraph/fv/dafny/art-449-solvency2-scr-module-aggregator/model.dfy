// Solvency II SCR module aggregator twin (art-449). Limit first: the
// square root itself is NOT proved. It is a function parameter of the
// model, sqrt: real -> SqrtVal, taken as given; the driver passes in
// Math.sqrt, the square root the tool itself calls, wrapped only in
// number conversion. Every check, refusal (thrown error), the
// correlation aggregation, the rounding and the final flags are proved
// in the model for every input in the covered domain and for every
// sqrt function, as rules around sqrt(Q), where Q is the exact
// quadratic form below. Nothing about sqrt itself -- no value, sign or
// monotonicity property -- is assumed or proved, so the raw BSCR is
// exactly the SqrtVal sqrt returns: a NaN tag gives a NaN BSCR and a
// NaN total, a signed Infinity tag gives that Infinity rounded, and a
// rational tag is rounded to cents with the tool's own rounding step.
// The driver converts the exact Q to a JS number (overflow gives
// Infinity, whose square root is Infinity) and converts the JS result
// back through its decimal text.
//
// Covered domain: plain tagged data only. The top level is null,
// undefined, or a value whose modules and operational fields are plain
// data (missing, null, boolean, number, string, bigint, array, plain
// object, or a Symbol, which throws as the kernel does). Functions and
// non-plain objects (Date and the like) anywhere in those two fields
// return the separate result Outside, by the one exact property
// o.Outside? == !Covered(pp); TwinCompute has no requires. Within the
// covered domain every output field is in the proof, including
// compliance_flags as a whole sequence; no field is left out.
//
// The kernel is modelled as it is, faults included: missing data gives
// a good result (empty input aggregates to BSCR 0, total 0, with the
// aggregated and computed flags set); every charge is coerced through
// Number() and silently floored at 0, so negative, missing, garbage and
// non-finite charges all become 0 and strings, booleans, bigints and
// one-element arrays are accepted as numbers; the operational charge
// is not capped against the BSCR; a negative loss-absorbing adjustment
// is floored to 0 instead of raising the total; the total is floored
// at 0 when the adjustment exceeds BSCR plus operational, with the
// excess flag set; and the total is rounded from the unrounded BSCR,
// while the echoed charges are not rounded at all.
//
// Arithmetic is exact rational arithmetic, including the tool's own
// rounding steps (Math.round(x * 100) / 100, halves toward +infinity).
// The kernel's binary floating point can differ in the last digit of
// bscr and scr_total (and, at an exact boundary, in
// adjustment_exceeds_bscr_plus_op and its flag): for example a lone
// market charge of 1.005 gives kernel bscr 1.00, because 1.005 * 100
// is 100.49999999999999 in binary, where the exact value 201/200
// rounds half up to 1.01. Inputs are never refused to hide this.

datatype Pair = Pair(k: string, v: Val)
datatype Val = Missing | Null | Bool(b: bool) | Num(t: string) | Str(s: string)
             | Big(t: string) | Arr(items: seq<Val>) | Obj(pairs: seq<Pair>)
             | Other(t: string)
// ppState: 0 = a value was supplied, 1 = null, 2 = undefined. The last
// two throw on destructuring in the kernel.
datatype PpIn = PpIn(ppState: int, modules: Val, operational: Val)
datatype OptStr = OSNull | OSStr(s: string)
datatype Rat = Rat(num: int, den: int)
datatype Safe = SError(msg: string) | SVal(r: Rat)
// A square-root argument result: NaN, a signed Infinity, or an exact
// rational (the driver always supplies a denominator above zero;
// NormRat makes every other returned rational total anyway).
datatype SqrtVal = SNaN | SInf(neg: bool) | SRat(r: Rat)
// A rounded money field: NaN, a signed Infinity, or integer cents.
datatype XVal = XNaN | XInf(neg: bool) | XCents(cents: int)
datatype TwinOut = Outside
                 | Done(error: OptStr, bscr: XVal, scr_operational: Rat,
                        loss_absorbing_adjustment: Rat, scr_total: XVal,
                        market_scr: Rat, default_scr: Rat, life_scr: Rat,
                        health_scr: Rat, nonlife_scr: Rat,
                        adjustment_exceeds_bscr_plus_op: bool,
                        compliance_flags: seq<string>)
datatype Parsed = PBad | PVal(mantissa: int, scale: int)
datatype Scan = Scan(val: int, rest: string, count: nat)

// ---- Covered domain ----

function {:opaque} ValCovered(v: Val): bool
  decreases v, 0
{
  match v
  case Arr(items) => AllCovered(items)
  case Obj(pairs) => PairsCovered(pairs)
  case Other(t) => t == "symbol"
  case _ => true
}
function {:opaque} AllCovered(items: seq<Val>): bool
  decreases items, 1
{ |items| == 0 || (ValCovered(items[0]) && AllCovered(items[1..])) }
function {:opaque} PairsCovered(pairs: seq<Pair>): bool
  decreases pairs, 1
{ |pairs| == 0 || (ValCovered(pairs[0].v) && PairsCovered(pairs[1..])) }
function {:opaque} Covered(pp: PpIn): bool
{
  (pp.ppState == 0 || pp.ppState == 1 || pp.ppState == 2) &&
  ValCovered(pp.modules) && ValCovered(pp.operational)
}

// ---- Elementary helpers shared by body and specification ----

// The overflow threshold: 1.7976931348623157e308 as an exact integer.
function {:opaque} MaxFloatInt(): int
{ 179769313486231570000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000 }

function {:opaque} Pow10Int(n: nat): int
  decreases n
{ if n == 0 then 1 else 10 * Pow10Int(n - 1) }
function {:opaque} IsDigit(c: char): bool { '0' <= c && c <= '9' }
function {:opaque} DigitVal(c: char): int { (c as int) - ('0' as int) }
function {:opaque} AbsInt(z: int): int { if z < 0 then -z else z }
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
// The finite gate on an exact value: |r| <= MaxFloatInt, else 0, which
// is what Number.isFinite(Number(v)) ? ... : 0 does at overflow.
function {:opaque} FiniteOrZero(r: Rat): Rat
{ if AbsInt(r.num) <= MaxFloatInt() * r.den then r else Rat(0, 1) }
function {:opaque} SafeOfParsed(p: Parsed): Safe
{
  if !p.PVal? || p.mantissa == 0 then SVal(Rat(0, 1))
  else if p.scale > 308 then SVal(Rat(0, 1))
  else SVal(FiniteOrZero(RatOfParsed(p)))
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
  decreases n
{ if n == 0 then 1 else base * BasePow(base, n - 1) }

// Number(string) then the finite gate, for plain strings.
function {:opaque} SafeOfString(s: string): Safe
{
  var t := TrimJs(s);
  if t == "" then SVal(Rat(0, 1))
  else if t == "Infinity" || t == "+Infinity" || t == "-Infinity" then SVal(Rat(0, 1))
  else if |t| > 2 && t[0] == '0' && (t[1] == 'x' || t[1] == 'X') then SafeOfParsed(ScanBase(t[2..], 16))
  else if |t| > 2 && t[0] == '0' && (t[1] == 'b' || t[1] == 'B') then SafeOfParsed(ScanBase(t[2..], 2))
  else if |t| > 2 && t[0] == '0' && (t[1] == 'o' || t[1] == 'O') then SafeOfParsed(ScanBase(t[2..], 8))
  else SafeOfParsed(ParseDecimalText(t))
}

// Whether joining this array to a string would meet a Symbol (which
// throws "Cannot convert a Symbol value to a string"). Object
// properties are not read by a plain object's toString.
function {:opaque} ValHasSymbol(v: Val): bool
  decreases v, 0
{
  match v
  case Arr(items) => AnySymbol(items)
  case Other(t) => t == "symbol"
  case _ => false
}
function {:opaque} AnySymbol(items: seq<Val>): bool
  decreases items, 1
{ |items| > 0 && (ValHasSymbol(items[0]) || AnySymbol(items[1..])) }

// Number(v) then the finite gate, for plain values and BigInt. A
// Symbol is the one covered value that throws here.
function {:opaque} SafeNum(v: Val): Safe
  decreases v, 0
{
  match v
  case Missing => SVal(Rat(0, 1))
  case Null => SVal(Rat(0, 1))
  case Bool(b) => SVal(Rat(if b then 1 else 0, 1))
  case Num(t) => if t == "NaN" || t == "Infinity" || t == "-Infinity"
                 then SVal(Rat(0, 1)) else SafeOfParsed(ParseDecimalText(t))
  case Str(s) => SafeOfString(s)
  case Big(t) => SafeOfParsed(ParseDecimalText(t))
  case Arr(items) =>
    if |items| == 0 then SVal(Rat(0, 1))
    else if |items| == 1 then ArrElemSafe(items[0])
    else if AnySymbol(items) then SError("Cannot convert a Symbol value to a string")
    else SVal(Rat(0, 1))
  case Obj(pairs) => SVal(Rat(0, 1))
  case Other(t) => if t == "symbol"
                   then SError("Cannot convert a Symbol value to a number")
                   else SVal(Rat(0, 1))
}
// Number([x]) is Number(String(x)): booleans and plain objects become
// NaN (so 0), a nested array recurses, a Symbol throws the string
// message.
function {:opaque} ArrElemSafe(v: Val): Safe
  decreases v, 1
{
  match v
  case Bool(b) => SVal(Rat(0, 1))
  case Obj(pairs) => SVal(Rat(0, 1))
  case Other(t) => if t == "symbol"
                   then SError("Cannot convert a Symbol value to a string")
                   else SVal(Rat(0, 1))
  case _ => SafeNum(v)
}
// One charge: the kernel's g and g2-then-max are the same function,
// finite Number(v) floored at 0, else 0. A Symbol throws.
function {:opaque} ChargeSafe(v: Val): Safe
{
  var s := SafeNum(v);
  if s.SError? then s
  else if s.r.num < 0 then SVal(Rat(0, 1))
  else s
}
function {:opaque} ChargeRat(v: Val): Rat
{
  var s := ChargeSafe(v);
  if s.SVal? then s.r else Rat(0, 1)
}
function {:opaque} ChargeError(v: Val): string
{
  var s := ChargeSafe(v);
  if s.SError? then s.msg else ""
}
// Reading a field off a container: a plain object gives its value, a
// missing container is the destructuring default {}, and every other
// covered container (array, string, number, boolean, bigint, Symbol)
// reads as undefined for these field names. Null throws, handled by
// ErrorOf before any lookup.
function {:opaque} Lookup(container: Val, key: string): Val
{
  if container.Obj? then LookupPairs(container.pairs, key) else Missing
}
function {:opaque} LookupPairs(pairs: seq<Pair>, key: string): Val
  decreases |pairs|
{
  if |pairs| == 0 then Missing
  else if pairs[0].k == key then pairs[0].v
  else LookupPairs(pairs[1..], key)
}

// ---- Charges, error order, aggregation ----

function {:opaque} MarketVal(pp: PpIn): Val { Lookup(pp.modules, "market") }
function {:opaque} DefaultVal(pp: PpIn): Val { Lookup(pp.modules, "default") }
function {:opaque} LifeVal(pp: PpIn): Val { Lookup(pp.modules, "life") }
function {:opaque} HealthVal(pp: PpIn): Val { Lookup(pp.modules, "health") }
function {:opaque} NonlifeVal(pp: PpIn): Val { Lookup(pp.modules, "nonlife") }
function {:opaque} OpVal(pp: PpIn): Val { Lookup(pp.operational, "scr_operational") }
function {:opaque} LacVal(pp: PpIn): Val { Lookup(pp.operational, "loss_absorbing_adjustment") }

// The first thrown error, in the kernel's evaluation order: destructure
// the top level, read the five module charges in order, then read the
// operational charge and the adjustment. The empty string means no
// error. A null modules container throws reading 'market'; a null
// operational container throws reading 'scr_operational', after the
// module charges have been read.
function {:opaque} ErrorOf(pp: PpIn): string
{
  if pp.ppState == 1 then "Cannot read properties of null (reading 'modules')"
  else if pp.ppState == 2 then "Cannot read properties of undefined (reading 'modules')"
  else if pp.modules.Null? then "Cannot read properties of null (reading 'market')"
  else if ChargeError(MarketVal(pp)) != "" then ChargeError(MarketVal(pp))
  else if ChargeError(DefaultVal(pp)) != "" then ChargeError(DefaultVal(pp))
  else if ChargeError(LifeVal(pp)) != "" then ChargeError(LifeVal(pp))
  else if ChargeError(HealthVal(pp)) != "" then ChargeError(HealthVal(pp))
  else if ChargeError(NonlifeVal(pp)) != "" then ChargeError(NonlifeVal(pp))
  else if pp.operational.Null? then "Cannot read properties of null (reading 'scr_operational')"
  else if ChargeError(OpVal(pp)) != "" then ChargeError(OpVal(pp))
  else ChargeError(LacVal(pp))
}

function {:opaque} RatReal(r: Rat): real
{ if r.den == 0 then 0.0 else (r.num as real) / (r.den as real) }
function {:opaque} NormRat(r: Rat): Rat
{
  if r.den > 0 then r
  else if r.den < 0 then Rat(-r.num, -r.den)
  else Rat(0, 1)
}

// The quadratic form under the square root, body form: sum of squares
// plus the cross terms with their combined coefficients (2 * 0.25 =
// 1/2 for most pairs, 2 * 0.5 = 1 for default-nonlife, 0 for
// life-nonlife and health-nonlife).
function {:opaque} QBody(m: real, d: real, l: real, h: real, n: real): real
{
  m * m + d * d + l * l + h * h + n * n
  + (m * d + m * l + m * h + m * n + d * l + d * h + l * h) / 2.0
  + d * n
}
// The same form, specification form: sum of squares plus twice the
// correlation-matrix cross terms exactly as the kernel's table states
// them, zero correlations included.
function {:opaque} QSpec(m: real, d: real, l: real, h: real, n: real): real
{
  m * m + d * d + l * l + h * h + n * n
  + 2.0 * (0.25 * m * d + 0.25 * m * l + 0.25 * m * h + 0.25 * m * n
           + 0.25 * d * l + 0.25 * d * h + 0.5 * d * n
           + 0.25 * l * h + 0.0 * l * n + 0.0 * h * n)
}
lemma QEq(m: real, d: real, l: real, h: real, n: real)
  ensures QBody(m, d, l, h, n) == QSpec(m, d, l, h, n)
{
  reveal QBody, QSpec;
}

// Math.round(raw * 100) / 100 as integer cents, for every raw tag.
function {:opaque} BscrField(raw: SqrtVal): XVal
{
  match raw
  case SNaN => XNaN
  case SInf(neg) => XInf(neg)
  case SRat(r) => XCents(RoundRat(NormRat(r).num * 100, NormRat(r).den))
}
// Math.round(Math.max(raw + op - lac, 0) * 100) / 100 as integer
// cents. A NaN raw makes the max NaN; a -Infinity raw is floored to 0.
function {:opaque} TotalField(raw: SqrtVal, op: Rat, lac: Rat): XVal
{
  match raw
  case SNaN => XNaN
  case SInf(neg) => if neg then XCents(0) else XInf(false)
  case SRat(r) =>
    var rr := NormRat(r);
    var diffNum := rr.num * op.den * lac.den + op.num * rr.den * lac.den
                   - lac.num * rr.den * op.den;
    var diffDen := rr.den * op.den * lac.den;
    if diffNum < 0 then XCents(0) else XCents(RoundRat(diffNum * 100, diffDen))
}
// lac > raw + op, for every raw tag. A NaN raw compares false.
function {:opaque} Exceeds(raw: SqrtVal, op: Rat, lac: Rat): bool
{
  match raw
  case SNaN => false
  case SInf(neg) => neg
  case SRat(r) =>
    var rr := NormRat(r);
    lac.num * (rr.den * op.den) > (rr.num * op.den + op.num * rr.den) * lac.den
}
function {:opaque} FlagsOf(exceeds: bool): seq<string>
{
  ["SII_BSCR_AGGREGATED", "SII_SCR_TOTAL_COMPUTED"]
  + (if exceeds then ["SII_LAC_ADJUSTMENT_EXCESS"] else [])
}
function {:opaque} DummyDone(msg: string): TwinOut
  ensures DummyDone(msg).Done?
{
  Done(OSStr(msg), XCents(0), Rat(0, 1), Rat(0, 1), XCents(0),
       Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), Rat(0, 1), false, [])
}

function {:opaque} OutBody(pp: PpIn, sqrt: real -> SqrtVal): TwinOut
{
  if !Covered(pp) then Outside
  else if ErrorOf(pp) != "" then DummyDone(ErrorOf(pp))
  else
    var market := ChargeRat(MarketVal(pp));
    var dflt := ChargeRat(DefaultVal(pp));
    var life := ChargeRat(LifeVal(pp));
    var health := ChargeRat(HealthVal(pp));
    var nonlife := ChargeRat(NonlifeVal(pp));
    var op := ChargeRat(OpVal(pp));
    var lac := ChargeRat(LacVal(pp));
    var raw := sqrt(QBody(RatReal(market), RatReal(dflt), RatReal(life),
                          RatReal(health), RatReal(nonlife)));
    var exceeds := Exceeds(raw, op, lac);
    Done(OSNull, BscrField(raw), op, lac, TotalField(raw, op, lac),
         market, dflt, life, health, nonlife, exceeds, FlagsOf(exceeds))
}
function {:opaque} OutSpec(pp: PpIn, sqrt: real -> SqrtVal): TwinOut
  ensures OutSpec(pp, sqrt).Outside? == !Covered(pp)
{
  if !Covered(pp) then Outside
  else if ErrorOf(pp) != "" then DummyDone(ErrorOf(pp))
  else
    var op := ChargeRat(OpVal(pp));
    var lac := ChargeRat(LacVal(pp));
    var raw := sqrt(QSpec(RatReal(ChargeRat(MarketVal(pp))),
                          RatReal(ChargeRat(DefaultVal(pp))),
                          RatReal(ChargeRat(LifeVal(pp))),
                          RatReal(ChargeRat(HealthVal(pp))),
                          RatReal(ChargeRat(NonlifeVal(pp)))));
    Done(OSNull, BscrField(raw), op, lac, TotalField(raw, op, lac),
         ChargeRat(MarketVal(pp)), ChargeRat(DefaultVal(pp)),
         ChargeRat(LifeVal(pp)), ChargeRat(HealthVal(pp)),
         ChargeRat(NonlifeVal(pp)), Exceeds(raw, op, lac),
         FlagsOf(Exceeds(raw, op, lac)))
}
lemma OutEq(pp: PpIn, sqrt: real -> SqrtVal)
  ensures OutBody(pp, sqrt) == OutSpec(pp, sqrt)
{
  reveal OutBody, OutSpec;
  QEq(RatReal(ChargeRat(MarketVal(pp))), RatReal(ChargeRat(DefaultVal(pp))),
      RatReal(ChargeRat(LifeVal(pp))), RatReal(ChargeRat(HealthVal(pp))),
      RatReal(ChargeRat(NonlifeVal(pp))));
}

// One ensures per line: the exact Outside property, then each output
// field fixed to the separately stated specification value, for every
// input and every sqrt function. No requires at all. The
// compliance_flags sequence is fixed as a whole sequence.
method TwinCompute(pp: PpIn, sqrt: real -> SqrtVal) returns (o: TwinOut)
  ensures o.Outside? == !Covered(pp)
  ensures o.Done? ==> OutSpec(pp, sqrt).Done? && o.error == OutSpec(pp, sqrt).error
  ensures o.Done? ==> OutSpec(pp, sqrt).Done? && o.bscr == OutSpec(pp, sqrt).bscr
  ensures o.Done? ==> OutSpec(pp, sqrt).Done? && o.scr_operational == OutSpec(pp, sqrt).scr_operational
  ensures o.Done? ==> OutSpec(pp, sqrt).Done? && o.loss_absorbing_adjustment == OutSpec(pp, sqrt).loss_absorbing_adjustment
  ensures o.Done? ==> OutSpec(pp, sqrt).Done? && o.scr_total == OutSpec(pp, sqrt).scr_total
  ensures o.Done? ==> OutSpec(pp, sqrt).Done? && o.market_scr == OutSpec(pp, sqrt).market_scr
  ensures o.Done? ==> OutSpec(pp, sqrt).Done? && o.default_scr == OutSpec(pp, sqrt).default_scr
  ensures o.Done? ==> OutSpec(pp, sqrt).Done? && o.life_scr == OutSpec(pp, sqrt).life_scr
  ensures o.Done? ==> OutSpec(pp, sqrt).Done? && o.health_scr == OutSpec(pp, sqrt).health_scr
  ensures o.Done? ==> OutSpec(pp, sqrt).Done? && o.nonlife_scr == OutSpec(pp, sqrt).nonlife_scr
  ensures o.Done? ==> OutSpec(pp, sqrt).Done? && o.adjustment_exceeds_bscr_plus_op == OutSpec(pp, sqrt).adjustment_exceeds_bscr_plus_op
  ensures o.Done? ==> OutSpec(pp, sqrt).Done? && o.compliance_flags == OutSpec(pp, sqrt).compliance_flags
{
  if !Covered(pp) {
    reveal OutSpec;
    o := Outside;
  } else {
    OutEq(pp, sqrt);
    o := OutBody(pp, sqrt);
    assert o == OutSpec(pp, sqrt);
  }
}

method TwinComputeFull(pp: PpIn, sqrt: real -> SqrtVal) returns (o: TwinOut)
{
  o := TwinCompute(pp, sqrt);
}

// Every property above, asserted again word for word.
method AssertSpec(pp: PpIn, sqrt: real -> SqrtVal)
{
  hide *;
  var o := TwinCompute(pp, sqrt);
  assert o.Outside? == !Covered(pp);
  assert o.Done? ==> OutSpec(pp, sqrt).Done? && o.error == OutSpec(pp, sqrt).error;
  assert o.Done? ==> OutSpec(pp, sqrt).Done? && o.bscr == OutSpec(pp, sqrt).bscr;
  assert o.Done? ==> OutSpec(pp, sqrt).Done? && o.scr_operational == OutSpec(pp, sqrt).scr_operational;
  assert o.Done? ==> OutSpec(pp, sqrt).Done? && o.loss_absorbing_adjustment == OutSpec(pp, sqrt).loss_absorbing_adjustment;
  assert o.Done? ==> OutSpec(pp, sqrt).Done? && o.scr_total == OutSpec(pp, sqrt).scr_total;
  assert o.Done? ==> OutSpec(pp, sqrt).Done? && o.market_scr == OutSpec(pp, sqrt).market_scr;
  assert o.Done? ==> OutSpec(pp, sqrt).Done? && o.default_scr == OutSpec(pp, sqrt).default_scr;
  assert o.Done? ==> OutSpec(pp, sqrt).Done? && o.life_scr == OutSpec(pp, sqrt).life_scr;
  assert o.Done? ==> OutSpec(pp, sqrt).Done? && o.health_scr == OutSpec(pp, sqrt).health_scr;
  assert o.Done? ==> OutSpec(pp, sqrt).Done? && o.nonlife_scr == OutSpec(pp, sqrt).nonlife_scr;
  assert o.Done? ==> OutSpec(pp, sqrt).Done? && o.adjustment_exceeds_bscr_plus_op == OutSpec(pp, sqrt).adjustment_exceeds_bscr_plus_op;
  assert o.Done? ==> OutSpec(pp, sqrt).Done? && o.compliance_flags == OutSpec(pp, sqrt).compliance_flags;
}

// ---- Concrete pins for the shared helpers, and examples ----

lemma PinsCharge()
  ensures ChargeSafe(Missing) == SVal(Rat(0, 1))
  ensures ChargeSafe(Null) == SVal(Rat(0, 1))
  ensures ChargeSafe(Bool(true)) == SVal(Rat(1, 1))
  ensures ChargeSafe(Num("-5")) == SVal(Rat(0, 1))
  ensures ChargeSafe(Num("2.5")) == SVal(Rat(25, 10))
  ensures ChargeSafe(Str("0x10")) == SVal(Rat(16, 1))
  ensures ChargeSafe(Str("garbage")) == SVal(Rat(0, 1))
  ensures ChargeSafe(Str("Infinity")) == SVal(Rat(0, 1))
{

  reveal ChargeSafe, SafeNum, ArrElemSafe, SafeOfString, SafeOfParsed,
         ParseDecimalText, ParseUnsigned, ScanDigits, ScanBase, BasePow,
         RatOfParsed, FiniteOrZero, TrimJs, TrimLeft, TrimRight, Pow10Int,
         IsDigit, DigitVal, AbsInt, MaxFloatInt, IsJsWs, BaseDigitVal;
}
lemma PinsCharge2()
  ensures ChargeSafe(Big("7")) == SVal(Rat(7, 1))
  ensures ChargeSafe(Arr([Num("5")])) == SVal(Rat(5, 1))
  ensures ChargeSafe(Arr([Bool(true)])) == SVal(Rat(0, 1))
  ensures ChargeSafe(Obj([])) == SVal(Rat(0, 1))
  ensures ChargeSafe(Other("symbol"))
          == SError("Cannot convert a Symbol value to a number")
{
  reveal ChargeSafe, SafeNum, ArrElemSafe, SafeOfString, SafeOfParsed,
         ParseDecimalText, ParseUnsigned, ScanDigits, ScanBase, BasePow,
         RatOfParsed, FiniteOrZero, TrimJs, TrimLeft, TrimRight, Pow10Int,
         IsDigit, DigitVal, AbsInt, MaxFloatInt, IsJsWs, BaseDigitVal;
}
lemma PinsChargeOverflow()
  ensures ChargeSafe(Str("1e999")) == SVal(Rat(0, 1))
{
  reveal ChargeSafe, SafeNum, SafeOfString, SafeOfParsed, ParseDecimalText,
         ParseUnsigned, ScanDigits, TrimJs, TrimLeft, TrimRight, Pow10Int,
         IsDigit, DigitVal, IsJsWs, RatOfParsed, FiniteOrZero, AbsInt,
         MaxFloatInt, ValHasSymbol, AnySymbol;
}
lemma PinsFiniteGate()
  ensures FiniteOrZero(Rat(MaxFloatInt() + 1, 1)) == Rat(0, 1)
  ensures FiniteOrZero(Rat(5, 1)) == Rat(5, 1)
{
  reveal FiniteOrZero, AbsInt, MaxFloatInt;
}
lemma PinsTrim()
  ensures TrimJs(" 2.5 ") == "2.5"
{
  reveal TrimJs, TrimLeft, TrimRight, IsJsWs;
}
lemma PinsChargeSymbolArray()
  ensures ChargeSafe(Arr([Num("1"), Other("symbol")]))
          == SError("Cannot convert a Symbol value to a string")
{
  reveal ChargeSafe, SafeNum, SafeOfString, SafeOfParsed, ParseDecimalText,
         ParseUnsigned, ScanDigits, TrimJs, TrimLeft, TrimRight, Pow10Int,
         IsDigit, DigitVal, IsJsWs, RatOfParsed, FiniteOrZero, AbsInt,
         MaxFloatInt, ValHasSymbol, AnySymbol;
}
lemma PinsQ()
  ensures QBody(500.0, 200.0, 300.0, 100.0, 400.0) == 935000.0
  ensures QSpec(500.0, 200.0, 300.0, 100.0, 400.0) == 935000.0
  ensures QBody(1.0, 1.0, 0.0, 0.0, 0.0) == 2.5
  ensures QBody(1.0, 0.0, 1.0, 0.0, 0.0) == 2.5
  ensures QBody(1.0, 0.0, 0.0, 1.0, 0.0) == 2.5
  ensures QBody(1.0, 0.0, 0.0, 0.0, 1.0) == 2.5
  ensures QBody(0.0, 1.0, 1.0, 0.0, 0.0) == 2.5
  ensures QBody(0.0, 1.0, 0.0, 1.0, 0.0) == 2.5
  ensures QBody(0.0, 1.0, 0.0, 0.0, 1.0) == 3.0
  ensures QBody(0.0, 0.0, 1.0, 1.0, 0.0) == 2.5
  ensures QBody(0.0, 0.0, 1.0, 0.0, 1.0) == 2.0
  ensures QBody(0.0, 0.0, 0.0, 1.0, 1.0) == 2.0
  ensures QSpec(0.0, 1.0, 0.0, 0.0, 1.0) == 3.0
  ensures QSpec(0.0, 0.0, 1.0, 0.0, 1.0) == 2.0
  ensures QSpec(0.0, 0.0, 0.0, 1.0, 1.0) == 2.0
{
  reveal QBody, QSpec;
}
lemma PinsRound()
  ensures BscrField(SRat(Rat(201, 200))) == XCents(101)
  ensures BscrField(SRat(Rat(-201, 200))) == XCents(-100)
  ensures BscrField(SNaN) == XNaN
  ensures BscrField(SInf(false)) == XInf(false)
  ensures TotalField(SRat(Rat(100, 1)), Rat(10, 1), Rat(200, 1)) == XCents(0)
  ensures TotalField(SRat(Rat(100, 1)), Rat(10, 1), Rat(30, 1)) == XCents(8000)
  ensures TotalField(SNaN, Rat(10, 1), Rat(0, 1)) == XNaN
  ensures TotalField(SInf(true), Rat(10, 1), Rat(0, 1)) == XCents(0)
  ensures TotalField(SInf(false), Rat(10, 1), Rat(200, 1)) == XInf(false)
  ensures Exceeds(SRat(Rat(100, 1)), Rat(10, 1), Rat(200, 1)) == true
  ensures Exceeds(SRat(Rat(100, 1)), Rat(10, 1), Rat(110, 1)) == false
  ensures Exceeds(SNaN, Rat(10, 1), Rat(200, 1)) == false
  ensures FlagsOf(true) == ["SII_BSCR_AGGREGATED", "SII_SCR_TOTAL_COMPUTED",
                             "SII_LAC_ADJUSTMENT_EXCESS"]
  ensures FlagsOf(false) == ["SII_BSCR_AGGREGATED", "SII_SCR_TOTAL_COMPUTED"]
{
  reveal BscrField, TotalField, Exceeds, FlagsOf, NormRat, RoundRat;
}
lemma PinsError()
  ensures ErrorOf(PpIn(1, Missing, Missing))
          == "Cannot read properties of null (reading 'modules')"
  ensures ErrorOf(PpIn(2, Missing, Missing))
          == "Cannot read properties of undefined (reading 'modules')"
  ensures ErrorOf(PpIn(0, Null, Missing))
          == "Cannot read properties of null (reading 'market')"
  ensures ErrorOf(PpIn(0, Missing, Null))
          == "Cannot read properties of null (reading 'scr_operational')"
  ensures ErrorOf(PpIn(0, Obj([Pair("market", Other("symbol"))]), Missing))
          == "Cannot convert a Symbol value to a number"
  ensures ErrorOf(PpIn(0, Missing, Missing)) == ""
  ensures Covered(PpIn(0, Other("function"), Missing)) == false
  ensures Covered(PpIn(0, Obj([Pair("market", Other("symbol"))]), Missing)) == true
  ensures Covered(PpIn(0, Missing, Missing)) == true
{
  reveal ErrorOf, Covered, ValCovered, AllCovered, PairsCovered,
         MarketVal, DefaultVal, LifeVal, HealthVal, NonlifeVal, OpVal,
         LacVal, Lookup, LookupPairs, ChargeError, ChargeSafe, SafeNum;
}
lemma ExampleDiversifiedQ()
  ensures QBody(500.0, 200.0, 300.0, 100.0, 400.0) == 935000.0
  ensures QSpec(500.0, 200.0, 300.0, 100.0, 400.0) == 935000.0
{
  reveal QBody, QSpec;
}
lemma ExampleLacExceeds()
  ensures TotalField(SRat(Rat(100, 1)), Rat(10, 1), Rat(200, 1)) == XCents(0)
  ensures Exceeds(SRat(Rat(100, 1)), Rat(10, 1), Rat(200, 1)) == true
  ensures |FlagsOf(true)| == 3 && FlagsOf(true)[2] == "SII_LAC_ADJUSTMENT_EXCESS"
{
  reveal TotalField, Exceeds, FlagsOf, NormRat, RoundRat;
}
lemma ExampleMissingChargeIsZero()
  ensures ChargeSafe(Missing) == SVal(Rat(0, 1))
  ensures ChargeSafe(Num("-500")) == SVal(Rat(0, 1))
{
  reveal ChargeSafe, SafeNum, SafeOfParsed, ParseDecimalText, ParseUnsigned,
         ScanDigits, RatOfParsed, FiniteOrZero, Pow10Int, IsDigit, DigitVal,
         AbsInt, MaxFloatInt;
}
