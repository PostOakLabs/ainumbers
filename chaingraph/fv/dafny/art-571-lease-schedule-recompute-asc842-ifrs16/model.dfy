// Lease schedule recompute twin (art-571). Rate limit first: the periodic
// rate itself is NOT proved. The kernel's one power,
// periodicRate = Math.pow(1 + annualRate, days / 365) - 1, is not modelled:
// the driver works out that periodic rate for each day count that can
// arise and passes it in as a given number (pp.rates, a table from day
// count to the decimal text of Math.pow(1 + annualRate, days / 365) - 1).
// Everything else is in the model: which day counts arise (present-value
// days from commencement and period days between payments, both computed
// here from the dates), looking the given rate up by day count, dividing
// each payment by 1 + rate, summing and rounding the present value,
// interest as opening liability times the given periodic rate, principal,
// closing liability, both ROU amortization modes, classification and both
// bright lines, the preparer diff, findings, elections, evidence figures,
// every rejected input, verdict, decision and compliance flags. If a
// needed day count were missing from the table the model would use NaN;
// the driver supplies every pair difference of the date strings present,
// which covers every day count the model can ask for, and the comparison
// would show any gap as a mismatch. The main result is kept in full: PV,
// initial liability and ROU asset, classification and criteria, both full
// schedules, evidence-handover figures, diff, findings and flags. No
// output field is left out. The buildArtifact execution hash is not part
// of compute() output and is not modelled.
//
// Covered domain (the comparison keeps to Covered(pp)): every string in the
// tagged input, including Symbol descriptions and function text, is plain
// ASCII, and every date field that has YYYY-MM-DD shape (lease term,
// payment rows, preparer rows) is a real calendar date, so day counts are
// the calendar ones modelled here. The kernel accepts shape-only dates
// such as 2026-02-30 and Date.parse rolls them over; those are outside
// the covered domain, not proved and not compared. Plain JSON-like values
// plus BigInt, Symbol (by description) and function values (by their
// String() text) are modelled, including Number()/String() coercion of
// strings (decimal, hex, binary, octal, whitespace, Infinity spellings),
// booleans, null, missing fields, arrays and plain objects. Values whose
// behaviour depends on valueOf, toString, getters, class instances,
// proxies, or extra properties hung on arrays, functions or primitives
// are outside the modelled domain. The sign of a zero result is not
// modelled. Decimal exponent magnitude in parsing is capped at 1001, as
// in earlier proofs. Unknown extra input fields are ignored by the kernel
// and by the model (the driver tags only the ten known fields,
// recursively; the eleventh PpIn field is the given-rate table).
//
// Within the covered domain the kernel is modelled as it is, faults
// included: a string discount rate of "0" is refused while numeric 0 (and
// -0) runs, because the zero escape is pp.discount_rate_annual === 0 and
// positiveNumber rejects zero; a non-positive fair value still runs when
// the 90% bright line is elected (fair value 0 makes PV/0 = Infinity,
// which meets 90%; a negative fair value does not), carrying a rejected
// input and the LEASE_INPUTS_REJECTED flag on a ran result; invalid
// payment and preparer rows are dropped and recorded but do not stop the
// run, and schedules over 240 rows are silently truncated to the first
// 240 and still run (the more-than-240 rejection is dead code: the
// kernel slices to 240 before checking the length); payments are sorted by date string, duplicate preparer
// dates diff against the last computed row of that date, and a preparer
// schedule of false, 0, a non-blank string or an object counts as a diff
// request with no rows, so it can return MATCHES over zero compared rows;
// initial direct costs and incentives may be negative; the operating
// ROU plug and the finance straight-line share are rounded per period
// (finance last period takes the remainder, operating has no remainder
// correction, so its ROU need not close to zero); interest is rounded
// per period with no final correction, so the liability need not close
// to zero, and only a residual larger than the payment count is flagged;
// supplied values in rejected inputs echo the raw value for some fields
// and the trimmed String() for others, with null becoming "" in the
// trimmed ones. Missing required inputs give did_not_run /
// INDETERMINATE, never a positive verdict. All arithmetic is exact
// rational arithmetic on the decimal text of the inputs and of the given
// periodic rates; Math.round(x) is floor(x + 1/2); float overflow uses
// the exact threshold MaxFloatInt below.

datatype Pair = Pair(k: string, v: Val)
datatype Val = Missing | Null | Bool(b: bool) | Num(t: string) | Str(s: string)
             | Big(t: string) | Arr(items: seq<Val>) | Obj(pairs: seq<Pair>)
             | Sym(desc: string) | Func(t: string)
datatype RatePair = RatePair(days: int, rate: string)
// Field order is the kernel's evaluation order; rates is the given
// periodic-rate table supplied by the driver (see the rate limit above).
datatype PpIn = PpIn(discount_rate_annual: Val, lease_term: Val, timing: Val,
                     payment_schedule: Val, initial_direct_costs_minor: Val,
                     lease_incentives_minor: Val, classification_inputs: Val,
                     preparer_schedule: Val, compare_regime: Val,
                     diff_tolerance_minor: Val, rates: seq<RatePair>)
datatype OptStr = OSNull | OSStr(s: string)
datatype OptBool = OBNull | OBVal(b: bool)
datatype OptInt = OINull | OIVal(v: int)
datatype Rat = Rat(num: int, den: int)
datatype OptRat = ORNull | ORVal(r: Rat)
datatype XVal = XNaN | XInf(neg: bool) | XRat(r: Rat)
datatype FVal = FInf(neg: bool) | FUnits(units: int, digits: nat)
// An integer minor-unit figure that may be NaN or a signed Infinity in the
// kernel (interest on an infinite periodic rate, and figures from it).
datatype NVal = NNaN | NInf(neg: bool) | NInt(v: int)
datatype OptN = ONNull | ONVal(v: NVal)
datatype NRes = NError(msg: string) | NFinite(r: Rat) | NNonFinite
datatype SRes = SError(msg: string) | SNum(x: XVal)
datatype StrRes = StrError(msg: string) | StrVal(s: string)
datatype Rejected = Rejected(where: string, reason: string, supplied: Val)
datatype Pay = Pay(date: string, amount: int)
datatype Prep = Prep(date: string, balance: int)
datatype Row = Row(date: string, period_days: int, opening: NVal,
                   payment: int, interest: NVal, principal: NVal,
                   closing: NVal, rou_opening: NVal, rou_amort: NVal,
                   rou_closing: NVal)
datatype Mismatch = Mismatch(date: string, reason: string, preparer: int,
                             computed: OptN, delta: OptN)
datatype Finding = Finding(code: string, severity: string, message: string)
datatype PayRes = PayError(msg: string) | PayOk(pays: seq<Pay>, rej: seq<Rejected>)
datatype PrepRes = PrepError(msg: string) | PrepOk(rows: seq<Prep>, rej: seq<Rejected>)
datatype DiffRes = DiffRes(mismatches: seq<Mismatch>, unmatched: int)
// Stage 1 (validation) result handed to stage 2 (present value,
// classification, schedules, diff): every validated input and the
// rejected-input list in kernel order.
datatype Ctx = Ctx(rej: seq<Rejected>, discount: OptRat,
                   commencement: OptStr, end: OptStr, timing: OptStr,
                   termValid: bool, termDays: int, payments: seq<Pay>,
                   idc: OptInt, inc: OptInt, ownership: OptBool,
                   purchase: OptBool, specialized: OptBool,
                   majorElected: OptBool, econLife: OptRat,
                   termYears: OptRat, majorMet: OptBool,
                   majorSource: OptStr, substElected: OptBool,
                   fairValue: OptInt, substDeclared: OptBool,
                   diffRequested: bool, compareRegime: OptStr,
                   tolerance: OptInt, prepRows: seq<Prep>)
datatype StageRes = StageError(msg: string) | StageOk(ctx: Ctx)
datatype Out = Out(error: OptStr, decision_gate: string,
                   decision_state: string, decision_reason: OptStr,
                   verdict: string, timing: OptStr,
                   asc_present: bool, pv: NVal, initial_liability: NVal,
                   initial_rou: NVal, classification: string,
                   crit_ownership_met: bool, crit_ownership_source: string,
                   crit_purchase_met: bool, crit_purchase_source: string,
                   crit_major_met: bool, crit_major_source: OptStr,
                   crit_major_economic_life: OptRat,
                   crit_major_term_years: OptRat,
                   crit_subst_met: bool, crit_subst_source: OptStr,
                   crit_subst_fair_value: OptInt, crit_subst_pv: NVal,
                   crit_specialized_met: bool,
                   crit_specialized_source: string,
                   asc_schedule: seq<Row>,
                   ifrs_present: bool, ifrs_pv: NVal,
                   ifrs_initial_liability: NVal, ifrs_initial_rou: NVal,
                   ifrs_note: string, ifrs_schedule: seq<Row>,
                   evidence_present: bool, evidence_stage: string,
                   handover_tool_id: string, handover_interface: string,
                   handover_entry: string, handover_binder_format: string,
                   disclosure_timing: OptStr,
                   disclosure_discount_rate: OptRat,
                   disclosure_commencement: OptStr, disclosure_end: OptStr,
                   ev_asc_classification: string,
                   ev_asc_initial_liability: NVal, ev_asc_initial_rou: NVal,
                   ev_asc_total_payments: NVal, ev_asc_total_interest: NVal,
                   ev_asc_final_closing: OptN,
                   ev_ifrs_initial_liability: NVal,
                   ev_ifrs_initial_rou: NVal, ev_ifrs_total_payments: NVal,
                   ev_ifrs_total_interest: NVal, ev_ifrs_final_closing: OptN,
                   offline_verify: bool, network_access: string,
                   verification_caveat: string,
                   elections: seq<string>, diff_present: bool,
                   diff_requested: bool, diff_compare_regime: OptStr,
                   diff_tolerance: OptInt, diff_mismatches: seq<Mismatch>,
                   diff_compared_count: int, findings: seq<Finding>,
                   rejected_inputs: seq<Rejected>, scope_note: string,
                   clause_note: string, compliance_flags: seq<string>)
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
  case Num(t) => StrVal(if t == "-0" then "0" else t)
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

// ---- Lease elementary helpers shared by body and specification ----

function {:opaque} LookupPair(pairs: seq<Pair>, key: string): Val
  decreases pairs
{
  if |pairs| == 0 then Missing
  else if pairs[0].k == key then pairs[0].v
  else LookupPair(pairs[1..], key)
}
// Field access on a plain value: only a plain object carries fields in the
// modelled domain (an array, string, Symbol or function field read is
// undefined here; extra properties on those are outside the domain).
function {:opaque} Field(v: Val, key: string): Val
{
  if v.Obj? then LookupPair(v.pairs, key) else Missing
}
// paymentsIn[i] || {} then .date / .amount_minor: a falsy row has no fields.
function {:opaque} RowField(v: Val, key: string): Val
{
  if IsFalsy(v) then Missing else Field(v, key)
}
// s(v) = String(v == null ? '' : v).trim(); an array holding a Symbol throws.
function {:opaque} SVal(v: Val): StrRes
{
  if v.Missing? || v.Null? then StrVal("")
  else
    var r := StringOf(v);
    if r.StrError? then r else StrVal(TrimJs(r.s))
}
function {:opaque} BlankString(v: Val): bool
{ v.Str? && TrimJs(v.s) == "" }
function {:opaque} IsDateFormat(s: string): bool
{
  |s| == 10 && IsDigit(s[0]) && IsDigit(s[1]) && IsDigit(s[2]) &&
  IsDigit(s[3]) && s[4] == '-' && IsDigit(s[5]) && IsDigit(s[6]) &&
  s[7] == '-' && IsDigit(s[8]) && IsDigit(s[9])
}
function {:opaque} DateOpt(v: Val): OptStr
{ if v.Str? && IsDateFormat(v.s) then OSStr(v.s) else OSNull }
function {:opaque} TwoDigits(s: string, i: nat): int
{ if i + 1 < |s| then DigitVal(s[i]) * 10 + DigitVal(s[i + 1]) else 0 }
function {:opaque} YearOf(s: string): int
{ if |s| == 10 then
    DigitVal(s[0]) * 1000 + DigitVal(s[1]) * 100 + DigitVal(s[2]) * 10 +
    DigitVal(s[3])
  else 0 }
function {:opaque} LeapYear(y: int): bool
{ y % 4 == 0 && (y % 100 != 0 || y % 400 == 0) }
function {:opaque} DaysInMonth(y: int, m: int): int
{
  if m == 2 then (if LeapYear(y) then 29 else 28)
  else if m == 4 || m == 6 || m == 9 || m == 11 then 30
  else if 1 <= m && m <= 12 then 31
  else 0
}
function {:opaque} RealDate(s: string): bool
{
  IsDateFormat(s) &&
  1 <= TwoDigits(s, 5) && TwoDigits(s, 5) <= 12 &&
  1 <= TwoDigits(s, 8) &&
  TwoDigits(s, 8) <= DaysInMonth(YearOf(s), TwoDigits(s, 5))
}
// Days from civil date (Howard Hinnant's algorithm), exact for years
// 0..9999; only differences are used.
function {:opaque} DayNumber(s: string): int
{
  if !IsDateFormat(s) then 0
  else
    var y0 := YearOf(s);
    var m := TwoDigits(s, 5);
    var d := TwoDigits(s, 8);
    var y := if m <= 2 then y0 - 1 else y0;
    var era := if y >= 0 then y / 400 else -((-y + 399) / 400);
    var yoe := y - era * 400;
    var mp := if m > 2 then m - 3 else m + 9;
    var doy := (153 * mp + 2) / 5 + d - 1;
    var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy;
    era * 146097 + doe
}
function {:opaque} DayDiff(a: string, b: string): int
{ DayNumber(b) - DayNumber(a) }
// minorInt: a safe-integer number, or a non-blank string whose Number() is
// a safe integer; everything else null. Safe means |v| <= 2^53 - 1.
function {:opaque} SafeIntRat(r: Rat): OptInt
{
  if r.den <= 0 then OINull
  else if r.num % r.den != 0 then OINull
  else
    var q := r.num / r.den;
    if -9007199254740991 <= q && q <= 9007199254740991 then OIVal(q)
    else OINull
}
function {:opaque} MinorInt(v: Val): OptInt
{
  if v.Num? then
    var p := ParseDecimalText(v.t);
    if p.PVal? then SafeIntRat(RatOfParsed(p)) else OINull
  else if v.Str? && TrimJs(v.s) != "" then
    var n := NumberOfString(v.s);
    if n.NFinite? then SafeIntRat(n.r) else OINull
  else OINull
}
// positiveNumber: a finite positive number, or a non-blank string whose
// Number() is finite and positive; everything else null. A value past the
// float overflow threshold is Infinity in the kernel, hence null here.
function {:opaque} PositiveRat(r: Rat): OptRat
{
  if r.num > 0 && AbsInt(r.num) <= MaxFloatInt() * r.den then ORVal(r)
  else ORNull
}
function {:opaque} PositiveNumber(v: Val): OptRat
{
  if v.Num? then
    var p := ParseDecimalText(v.t);
    if p.PVal? then PositiveRat(RatOfParsed(p)) else ORNull
  else if v.Str? && TrimJs(v.s) != "" then
    var n := NumberOfString(v.s);
    if n.NFinite? then PositiveRat(n.r) else ORNull
  else ORNull
}
function {:opaque} BoolOrNull(v: Val): OptBool
{ if v.Bool? then OBVal(v.b) else OBNull }
function {:opaque} NatToString(n: nat): string
  decreases n
{
  if n < 10 then [((n + 48) as char)]
  else NatToString(n / 10) + [(((n % 10) + 48) as char)]
}
function {:opaque} IntToString(n: int): string
{ if n < 0 then "-" + NatToString((-n) as nat) else NatToString(n as nat) }
function {:opaque} TakeVals(items: seq<Val>, n: nat): seq<Val>
  decreases items
{
  if |items| == 0 || n == 0 then []
  else [items[0]] + TakeVals(items[1..], n - 1)
}
// The given periodic rate for a day count, parsed from its decimal text.
// A day count missing from the table gives NaN (see the rate limit).
function {:opaque} RateTextX(t: string): XVal
{
  if t == "NaN" then XNaN
  else if t == "Infinity" then XInf(false)
  else if t == "-Infinity" then XInf(true)
  else
    var p := ParseDecimalText(t);
    if p.PVal? then XRat(RatOfParsed(p)) else XNaN
}
function {:opaque} RateFor(rates: seq<RatePair>, days: int): XVal
  decreases rates
{
  if |rates| == 0 then XNaN
  else if rates[0].days == days then RateTextX(rates[0].rate)
  else RateFor(rates[1..], days)
}
function {:opaque} NToX(n: NVal): XVal
{
  match n
  case NNaN => XNaN
  case NInf(neg) => XInf(neg)
  case NInt(v) => XRat(Rat(v, 1))
}
// Math.round(x) as an NVal: NaN and Infinity pass through.
function {:opaque} XRoundN(x: XVal): NVal
{
  match x
  case XNaN => NNaN
  case XInf(neg) => NInf(neg)
  case XRat(r) => NInt(RoundRat(r.num, r.den))
}
function {:opaque} XToN(x: XVal): NVal
{
  match x
  case XNaN => NNaN
  case XInf(neg) => NInf(neg)
  case XRat(r) => if r.den != 0 && r.num % r.den == 0 then NInt(r.num / r.den)
                   else NNaN
}
function {:opaque} NAdd(a: NVal, b: NVal): NVal { XToN(XAdd(NToX(a), NToX(b))) }
function {:opaque} NSub(a: NVal, b: NVal): NVal { XToN(XSub(NToX(a), NToX(b))) }
function {:opaque} NAbsGtInt(a: NVal, t: int): bool
{
  match a
  case NNaN => false
  case NInf(neg) => true
  case NInt(v) => AbsInt(v) > t
}
// x >= num/den for den > 0, with NaN false and Infinity by sign.
function {:opaque} XGeRat(x: XVal, num: int, den: int): bool
{
  match x
  case XNaN => false
  case XInf(neg) => !neg
  case XRat(r) => r.num * den >= num * r.den
}
function {:opaque} InsertPay(p: Pay, sorted: seq<Pay>): seq<Pay>
  decreases sorted
{
  if |sorted| == 0 then [p]
  else if DayNumber(p.date) <= DayNumber(sorted[0].date) then [p] + sorted
  else [sorted[0]] + InsertPay(p, sorted[1..])
}
// Stable sort by date string, as the kernel's payments.sort.
function {:opaque} SortPays(pays: seq<Pay>): seq<Pay>
  decreases pays
{
  if |pays| == 0 then []
  else InsertPay(pays[0], SortPays(pays[1..]))
}
function {:opaque} SumAmounts(pays: seq<Pay>): int
  decreases pays
{
  if |pays| == 0 then 0 else pays[0].amount + SumAmounts(pays[1..])
}
function {:opaque} SumInterest(rows: seq<Row>): NVal
  decreases rows
{
  if |rows| == 0 then NInt(0)
  else NAdd(rows[0].interest, SumInterest(rows[1..]))
}
function {:opaque} LastClosing(rows: seq<Row>): OptN
{
  if |rows| == 0 then ONNull else ONVal(rows[|rows| - 1].closing)
}
// Map by date over the computed schedule: the last row of a date wins.
function {:opaque} ClosingFor(rows: seq<Row>, date: string, acc: OptN): OptN
  decreases rows
{
  if |rows| == 0 then acc
  else ClosingFor(rows[1..], date,
                  if rows[0].date == date then ONVal(rows[0].closing)
                  else acc)
}
function {:opaque} ScopeNote(): string
{ "Performs arithmetic and a documented classification test over caller-declared lease terms, payment schedule, and discount rate only. Does not source a discount rate, does not determine what qualifies as a specialized asset, and does not reproduce ASC 842 or IFRS 16 standard text." }
function {:opaque} ClauseNote(): string
{ "ASC 842 (Leases), FASB ASC Topic 842 -- classification criteria at ASC 842-10-25-2 through 25-3. IFRS 16 (Leases), effective 2019-01-01, applies a single on-balance-sheet lessee model and does not classify leases as finance or operating. Confirm the current standard text for the applicable reporting framework." }
function {:opaque} DatesRealInRows(v: Val): bool
{
  if v.Arr? then DatesRealInRowSeq(v.items) else true
}
function {:opaque} DatesRealInRowSeq(items: seq<Val>): bool
  decreases items
{
  |items| == 0 ||
  ((RowField(items[0], "date").Str? ==>
      !IsDateFormat(RowField(items[0], "date").s) ||
      RealDate(RowField(items[0], "date").s)) &&
   DatesRealInRowSeq(items[1..]))
}
function {:opaque} AsciiRates(rates: seq<RatePair>): bool
  decreases rates
{
  |rates| == 0 || (AllAscii(rates[0].rate) && AsciiRates(rates[1..]))
}
// The covered domain: plain ASCII text everywhere in the tagged input,
// and every YYYY-MM-DD-shaped date field a real calendar date.
function {:opaque} Covered(pp: PpIn): bool
{
  AsciiVal(pp.discount_rate_annual) && AsciiVal(pp.lease_term) &&
  AsciiVal(pp.timing) && AsciiVal(pp.payment_schedule) &&
  AsciiVal(pp.initial_direct_costs_minor) &&
  AsciiVal(pp.lease_incentives_minor) &&
  AsciiVal(pp.classification_inputs) && AsciiVal(pp.preparer_schedule) &&
  AsciiVal(pp.compare_regime) && AsciiVal(pp.diff_tolerance_minor) &&
  AsciiRates(pp.rates) &&
  (Field(pp.lease_term, "commencement_date").Str? ==>
     !IsDateFormat(Field(pp.lease_term, "commencement_date").s) ||
     RealDate(Field(pp.lease_term, "commencement_date").s)) &&
  (Field(pp.lease_term, "end_date").Str? ==>
     !IsDateFormat(Field(pp.lease_term, "end_date").s) ||
     RealDate(Field(pp.lease_term, "end_date").s)) &&
  DatesRealInRows(pp.payment_schedule) &&
  DatesRealInRows(pp.preparer_schedule)
}

// ---- Body ----

function {:opaque} EmptyOutBody(rej: seq<Rejected>): Out
{
  Out(OSNull, "review_required", "did_not_run",
      OSStr("required_inputs_incomplete"), "INDETERMINATE", OSNull,
      false, NInt(0), NInt(0), NInt(0), "",
      false, "", false, "", false, OSNull, ORNull, ORNull,
      false, OSNull, OINull, NInt(0), false, "", [],
      false, NInt(0), NInt(0), NInt(0), "", [],
      false, "", "", "", "", "", OSNull, ORNull, OSNull, OSNull,
      "", NInt(0), NInt(0), NInt(0), NInt(0), ONNull,
      NInt(0), NInt(0), NInt(0), NInt(0), ONNull,
      false, "", "", [], false, false, OSNull, OINull, [], 0,
      [], rej, ScopeNote(), ClauseNote(),
      ["LEASE_REQUIRED_INPUTS_INCOMPLETE"])
}
function {:opaque} ErrorOutBody(msg: string): Out
{
  Out(OSStr(msg), "", "", OSNull, "", OSNull,
      false, NInt(0), NInt(0), NInt(0), "",
      false, "", false, "", false, OSNull, ORNull, ORNull,
      false, OSNull, OINull, NInt(0), false, "", [],
      false, NInt(0), NInt(0), NInt(0), "", [],
      false, "", "", "", "", "", OSNull, ORNull, OSNull, OSNull,
      "", NInt(0), NInt(0), NInt(0), NInt(0), ONNull,
      NInt(0), NInt(0), NInt(0), NInt(0), ONNull,
      false, "", "", [], false, false, OSNull, OINull, [], 0,
      [], [], ScopeNote(), ClauseNote(), [])
}
// Payment rows in supplied order: a row is kept only with a YYYY-MM-DD
// date and a positive minorInt amount, not before commencement, after
// commencement in arrears, before end in advance. A dropped row records
// s(row.date), which throws for an array holding a Symbol.
function {:opaque} ProcessPaymentsBody(rows: seq<Val>, i: int,
                                      commencement: OptStr, end: OptStr,
                                      timing: OptStr): PayRes
  decreases rows
{
  if |rows| == 0 then PayOk([], [])
  else
    var row := rows[0];
    var dateV := RowField(row, "date");
    var date := DateOpt(dateV);
    var amount := MinorInt(RowField(row, "amount_minor"));
    var rest := ProcessPaymentsBody(rows[1..], i + 1, commencement, end,
                                   timing);
    if rest.PayError? then rest
    else if !date.OSStr? || !amount.OIVal? || amount.v <= 0 then
      var sup := if dateV.Missing? then StrVal("") else SVal(dateV);
      if sup.StrError? then PayError(sup.msg)
      else PayOk(rest.pays,
                 [Rejected("payment_schedule[" + IntToString(i) + "]",
                           "date must be YYYY-MM-DD and amount_minor a positive integer number of minor units",
                           if dateV.Missing? then Null else Str(sup.s))] +
                 rest.rej)
    else if commencement.OSStr? && DayNumber(date.s) < DayNumber(commencement.s) then
      PayOk(rest.pays,
            [Rejected("payment_schedule[" + IntToString(i) + "]",
                      "payment date must not be before lease_term.commencement_date",
                      Str(date.s))] + rest.rej)
    else if timing.OSStr? && timing.s == "arrears" &&
            commencement.OSStr? && DayNumber(date.s) <= DayNumber(commencement.s) then
      PayOk(rest.pays,
            [Rejected("payment_schedule[" + IntToString(i) + "]",
                      "arrears payment date must be after lease_term.commencement_date (payments occur at period end)",
                      Str(date.s))] + rest.rej)
    else if timing.OSStr? && timing.s == "advance" && end.OSStr? &&
            DayNumber(date.s) >= DayNumber(end.s) then
      PayOk(rest.pays,
            [Rejected("payment_schedule[" + IntToString(i) + "]",
                      "advance payment date must be before lease_term.end_date (payments occur at period start)",
                      Str(date.s))] + rest.rej)
    else PayOk([Pay(date.s, amount.v)] + rest.pays, rest.rej)
}
// Preparer rows: kept only with a YYYY-MM-DD date and a minorInt balance
// (any sign); a dropped row records s(row.date).
function {:opaque} ProcessPreparerBody(rows: seq<Val>, i: int): PrepRes
  decreases rows
{
  if |rows| == 0 then PrepOk([], [])
  else
    var row := rows[0];
    var dateV := RowField(row, "date");
    var date := DateOpt(dateV);
    var balance := MinorInt(RowField(row, "liability_balance_minor"));
    var rest := ProcessPreparerBody(rows[1..], i + 1);
    if rest.PrepError? then rest
    else if !date.OSStr? || !balance.OIVal? then
      var sup := if dateV.Missing? then StrVal("") else SVal(dateV);
      if sup.StrError? then PrepError(sup.msg)
      else PrepOk(rest.rows,
                  [Rejected("preparer_schedule[" + IntToString(i) + "]",
                            "date must be YYYY-MM-DD and liability_balance_minor an integer",
                            if dateV.Missing? then Null else Str(sup.s))] +
                  rest.rej)
    else PrepOk([Prep(date.s, balance.v)] + rest.rows, rest.rej)
}
// Present value sum: each payment divided by 1 + the given periodic rate
// for its day count from commencement. The rate itself is given, not
// proved (see the rate limit at the top).
function {:opaque} PvSumBody(pays: seq<Pay>, commencement: string,
                            rates: seq<RatePair>): XVal
  decreases pays
{
  if |pays| == 0 then XRat(Rat(0, 1))
  else
    var days := DayDiff(commencement, pays[0].date);
    var term := XDiv(XInt(pays[0].amount),
                     XAdd(XInt(1), RateFor(rates, days)));
    XAdd(term, PvSumBody(pays[1..], commencement, rates))
}
// One amortization schedule. Interest is opening liability times the
// given periodic rate for the period day count, rounded; principal is
// payment minus interest; closing is opening minus principal. Finance
// ROU is straight-line by elapsed days with the last period taking the
// remainder; operating ROU is the plug: rounded straight-line total
// lease cost for the period minus interest, with no remainder fix.
function {:opaque} BuildScheduleBody(pays: seq<Pay>, prevDate: string,
                                    rates: seq<RatePair>, opening: NVal,
                                    initialRou: NVal, termDays: int,
                                    finance: bool, totalPayments: int,
                                    rouAllocated: NVal,
                                    rouOpening: NVal): seq<Row>
  decreases pays
{
  if |pays| == 0 then []
  else
    var p := pays[0];
    var periodDays := DayDiff(prevDate, p.date);
    var interest := XRoundN(XMul(NToX(opening),
                                 RateFor(rates, periodDays)));
    var principal := NSub(NInt(p.amount), interest);
    var closing := NSub(opening, principal);
    var rouAmort :=
      if finance then
        if |pays| == 1 then NSub(initialRou, rouAllocated)
        else if termDays > 0 then
          XRoundN(XDiv(XMul(NToX(initialRou), XInt(periodDays)),
                       XInt(termDays)))
        else NInt(0)
      else
        var periodCost :=
          if termDays > 0 then
            NInt(RoundRat(totalPayments * periodDays, termDays))
          else NInt(0);
        NSub(periodCost, interest);
    var rouClosing := NSub(rouOpening, rouAmort);
    [Row(p.date, periodDays, opening, p.amount, interest, principal,
         closing, rouOpening, rouAmort, rouClosing)] +
    BuildScheduleBody(pays[1..], p.date, rates, closing, initialRou,
                     termDays, finance, totalPayments,
                     NAdd(rouAllocated, rouAmort), rouClosing)
}
// Preparer diff in preparer-row order against the last computed row of
// each date; delta is preparer minus computed closing.
function {:opaque} DiffRowsBody(rows: seq<Prep>, schedule: seq<Row>,
                               tolerance: int): DiffRes
  decreases rows
{
  if |rows| == 0 then DiffRes([], 0)
  else
    var rest := DiffRowsBody(rows[1..], schedule, tolerance);
    var computed := ClosingFor(schedule, rows[0].date, ONNull);
    if !computed.ONVal? then
      DiffRes([Mismatch(rows[0].date, "date_not_in_computed_schedule",
                        rows[0].balance, ONNull, ONNull)] +
              rest.mismatches, rest.unmatched + 1)
    else
      var delta := NSub(NInt(rows[0].balance), computed.v);
      if NAbsGtInt(delta, tolerance) then
        DiffRes([Mismatch(rows[0].date,
                          "liability_balance_out_of_tolerance",
                          rows[0].balance, computed, ONVal(delta))] +
                rest.mismatches, rest.unmatched)
      else rest
}
function {:opaque} Stage1Body(pp: PpIn): StageRes
{
  // Discount rate: declared, never derived. Numeric 0 runs; "0" does not.
  var discPos := PositiveNumber(pp.discount_rate_annual);
  var discount: OptRat :=
    if discPos.ORVal? then discPos
    else if pp.discount_rate_annual.Num? &&
            (pp.discount_rate_annual.t == "0" ||
             pp.discount_rate_annual.t == "-0") then ORVal(Rat(0, 1))
    else ORNull;
  var rateDeclared := !pp.discount_rate_annual.Missing? &&
                      !pp.discount_rate_annual.Null? &&
                      !BlankString(pp.discount_rate_annual);
  var rej0: seq<Rejected> :=
    if !rateDeclared || !discount.ORVal? then
      [Rejected("discount_rate_annual",
                "absent or not a non-negative number -- the discount rate must be declared, never derived",
                if rateDeclared then pp.discount_rate_annual else Null)]
    else [];
  // Lease term.
  var commV := Field(pp.lease_term, "commencement_date");
  var endV := Field(pp.lease_term, "end_date");
  var commencement := DateOpt(commV);
  var end := DateOpt(endV);
  var commSup := if commV.Missing? then StrVal("") else SVal(commV);
  var endSup := if endV.Missing? then StrVal("") else SVal(endV);
  if !commencement.OSStr? && commSup.StrError? then StageError(commSup.msg)
  else if !end.OSStr? && endSup.StrError? then StageError(endSup.msg)
  else
    var rej1 := rej0 +
      (if commencement.OSStr? then []
       else [Rejected("lease_term.commencement_date",
                      "absent or not YYYY-MM-DD",
                      if commV.Missing? then Null else Str(commSup.s))]) +
      (if end.OSStr? then []
       else [Rejected("lease_term.end_date", "absent or not YYYY-MM-DD",
                      if endV.Missing? then Null else Str(endSup.s))]) +
      (if commencement.OSStr? && end.OSStr? &&
          DayNumber(commencement.s) >= DayNumber(end.s) then
         [Rejected("lease_term",
                   "commencement_date must be before end_date",
                   Str(commencement.s + ".." + end.s))]
       else []);
    var termValid := commencement.OSStr? && end.OSStr? &&
                     DayNumber(commencement.s) < DayNumber(end.s);
    var termDays := if termValid then DayDiff(commencement.s, end.s)
                    else 0;
    // Payment timing: declared, never defaulted.
    var timing: OptStr :=
      if pp.timing.Str? &&
         (pp.timing.s == "arrears" || pp.timing.s == "advance") then
        OSStr(pp.timing.s)
      else OSNull;
    var timingSup :=
      if pp.timing.Missing? || pp.timing.Null? then StrVal("")
      else SVal(pp.timing);
    if !timing.OSStr? && timingSup.StrError? then
      StageError(timingSup.msg)
    else
      var rej2 := rej1 +
        (if timing.OSStr? then []
         else [Rejected("timing",
                        "must be \"arrears\" (payments at period end) or \"advance\" (payments at period start) -- declared, never defaulted",
                        if pp.timing.Missing? || pp.timing.Null? then Null
                        else Str(timingSup.s))]);
      // Payment schedule: first 240 rows, invalid rows dropped, sorted.
      var paymentsIn: seq<Val> :=
        if pp.payment_schedule.Arr? then pp.payment_schedule.items
        else [];
      var payRes := ProcessPaymentsBody(TakeVals(paymentsIn, 240), 0,
                                       commencement, end, timing);
      if payRes.PayError? then StageError(payRes.msg)
      else
        var payments := SortPays(payRes.pays);
        // The kernel slices to 240 before its more-than-240 check, so
        // that rejection can never fire: truncation is silent.
        var rej3 := rej2 + payRes.rej +
          (if |payments| == 0 then
             [Rejected("payment_schedule",
                       "absent or empty -- at least one payment is required",
                       Null)]
           else []);
        // Initial direct costs / incentives: required, never zero-defaulted,
        // but either may be negative.
        var idcMissing := pp.initial_direct_costs_minor.Missing? ||
                          pp.initial_direct_costs_minor.Null? ||
                          BlankString(pp.initial_direct_costs_minor);
        var idc := if idcMissing then OINull
                   else MinorInt(pp.initial_direct_costs_minor);
        var incMissing := pp.lease_incentives_minor.Missing? ||
                          pp.lease_incentives_minor.Null? ||
                          BlankString(pp.lease_incentives_minor);
        var inc := if incMissing then OINull
                   else MinorInt(pp.lease_incentives_minor);
        var rej4 := rej3 +
          (if idc.OIVal? then []
           else [Rejected("initial_direct_costs_minor",
                          if idcMissing then
                            "absent -- required, never defaulted to zero"
                          else "not an integer number of minor units",
                          if pp.initial_direct_costs_minor.Missing? then
                            Null
                          else pp.initial_direct_costs_minor)]) +
          (if inc.OIVal? then []
           else [Rejected("lease_incentives_minor",
                          if incMissing then
                            "absent -- required, never defaulted to zero"
                          else "not an integer number of minor units",
                          if pp.lease_incentives_minor.Missing? then Null
                          else pp.lease_incentives_minor)]);
        // Classification inputs: declared, never defaulted.
        var ci := pp.classification_inputs;
        var ownership := BoolOrNull(Field(ci, "ownership_transfers"));
        var purchase :=
          BoolOrNull(Field(ci, "purchase_option_reasonably_certain"));
        var specialized := BoolOrNull(Field(ci, "specialized_asset"));
        var majorElected :=
          BoolOrNull(Field(ci, "major_part_bright_line_elected"));
        var econLife: OptRat :=
          if majorElected.OBVal? && majorElected.b then
            PositiveNumber(Field(ci, "economic_life_years"))
          else ORNull;
        var termYears: OptRat :=
          if majorElected.OBVal? && majorElected.b && termValid then
            ORVal(Rat(termDays, 365))
          else ORNull;
        var majorMet: OptBool :=
          if majorElected.OBVal? && majorElected.b then
            if econLife.ORVal? && termYears.ORVal? then
              OBVal(4 * termDays * econLife.r.den >=
                    1095 * econLife.r.num)
            else OBNull
          else if majorElected.OBVal? && !majorElected.b then
            BoolOrNull(Field(ci, "major_part_declared"))
          else OBNull;
        var majorSource: OptStr :=
          if majorElected.OBVal? && majorElected.b then
            if econLife.ORVal? && termYears.ORVal? then
              OSStr("computed_75pct_bright_line")
            else OSNull
          else if majorElected.OBVal? && !majorElected.b then
            OSStr("declared_judgment")
          else OSNull;
        var substElected :=
          BoolOrNull(Field(ci, "substantially_all_bright_line_elected"));
        var fairValue: OptInt :=
          if substElected.OBVal? && substElected.b then
            MinorInt(Field(ci, "fair_value_minor"))
          else OINull;
        var substDeclared: OptBool :=
          if substElected.OBVal? && !substElected.b then
            BoolOrNull(Field(ci, "substantially_all_declared"))
          else OBNull;
        var rej5 := rej4 +
          (if ownership.OBVal? then []
           else [Rejected("classification_inputs.ownership_transfers",
                          "absent -- must be declared true/false, never defaulted",
                          Null)]) +
          (if purchase.OBVal? then []
           else [Rejected("classification_inputs.purchase_option_reasonably_certain",
                          "absent -- must be declared true/false, never defaulted",
                          Null)]) +
          (if specialized.OBVal? then []
           else [Rejected("classification_inputs.specialized_asset",
                          "absent -- must be declared true/false, never defaulted",
                          Null)]) +
          (if majorElected.OBVal? then []
           else [Rejected("classification_inputs.major_part_bright_line_elected",
                          "absent -- must be declared true/false", Null)]) +
          (if majorElected.OBVal? && majorElected.b && !econLife.ORVal? then
             [Rejected("classification_inputs.economic_life_years",
                       "absent or not a positive number -- required when the 75% bright line is elected",
                       Null)]
           else []) +
          (if majorElected.OBVal? && !majorElected.b &&
              !majorMet.OBVal? then
             [Rejected("classification_inputs.major_part_declared",
                       "absent -- required judgment declaration when the 75% bright line is not elected",
                       Null)]
           else []) +
          (if substElected.OBVal? then []
           else [Rejected("classification_inputs.substantially_all_bright_line_elected",
                          "absent -- must be declared true/false", Null)]) +
          (if substElected.OBVal? && substElected.b &&
              (!fairValue.OIVal? || fairValue.v <= 0) then
             [Rejected("classification_inputs.fair_value_minor",
                       "absent or not a positive integer -- required when the 90% bright line is elected",
                       Null)]
           else []) +
          (if substElected.OBVal? && !substElected.b &&
              !substDeclared.OBVal? then
             [Rejected("classification_inputs.substantially_all_declared",
                       "absent -- required judgment declaration when the 90% bright line is not elected",
                       Null)]
           else []);
        // Optional preparer diff. A non-blank preparer_schedule of any
        // other shape still requests the diff, with no rows.
        var diffRequested := !pp.preparer_schedule.Missing? &&
                             !pp.preparer_schedule.Null? &&
                             !BlankString(pp.preparer_schedule);
        var compareRegime: OptStr :=
          if diffRequested && pp.compare_regime.Str? &&
             (pp.compare_regime.s == "asc842" ||
              pp.compare_regime.s == "ifrs16") then
            OSStr(pp.compare_regime.s)
          else OSNull;
        var compareSup :=
          if pp.compare_regime.Missing? then StrVal("")
          else SVal(pp.compare_regime);
        if diffRequested && !compareRegime.OSStr? &&
           compareSup.StrError? then StageError(compareSup.msg)
        else
          var tolDeclared := !pp.diff_tolerance_minor.Missing? &&
                             !pp.diff_tolerance_minor.Null? &&
                             !(pp.diff_tolerance_minor.Str? &&
                               pp.diff_tolerance_minor.s == "");
          var tolerance: OptInt :=
            if diffRequested && tolDeclared then
              MinorInt(pp.diff_tolerance_minor)
            else OINull;
          var prepIn: seq<Val> :=
            if diffRequested && pp.preparer_schedule.Arr? then
              pp.preparer_schedule.items
            else [];
          var prepRes :=
            if diffRequested then
              ProcessPreparerBody(TakeVals(prepIn, 240), 0)
            else PrepOk([], []);
          if prepRes.PrepError? then StageError(prepRes.msg)
          else
            var rej6 := rej5 +
              (if diffRequested && !compareRegime.OSStr? then
                 [Rejected("compare_regime",
                           "must be \"asc842\" or \"ifrs16\" when preparer_schedule is supplied",
                           if pp.compare_regime.Missing? then Null
                           else Str(compareSup.s))]
               else []) +
              (if diffRequested &&
                  (!tolDeclared || !tolerance.OIVal? ||
                   tolerance.v < 0) then
                 [Rejected("diff_tolerance_minor",
                           "absent or not a non-negative integer -- required when preparer_schedule is supplied, never defaulted",
                           if tolDeclared then pp.diff_tolerance_minor
                           else Null)]
               else []) +
              prepRes.rej;
            StageOk(Ctx(rej6, discount, commencement, end, timing, termValid, termDays, payments, idc, inc, ownership, purchase, specialized, majorElected, econLife, termYears, majorMet, majorSource, substElected, fairValue, substDeclared, diffRequested, compareRegime, tolerance, prepRes.rows))
}
function {:opaque} Stage2Body(pp: PpIn, ctx: Ctx): Out
{
  var rej6 := ctx.rej;
  var discount := ctx.discount;
  var commencement := ctx.commencement;
  var end := ctx.end;
  var timing := ctx.timing;
  var termValid := ctx.termValid;
  var termDays := ctx.termDays;
  var payments := ctx.payments;
  var idc := ctx.idc;
  var inc := ctx.inc;
  var ownership := ctx.ownership;
  var purchase := ctx.purchase;
  var specialized := ctx.specialized;
  var majorElected := ctx.majorElected;
  var econLife := ctx.econLife;
  var termYears := ctx.termYears;
  var majorMet := ctx.majorMet;
  var majorSource := ctx.majorSource;
  var substElected := ctx.substElected;
  var fairValue := ctx.fairValue;
  var substDeclared := ctx.substDeclared;
  var diffRequested := ctx.diffRequested;
  var compareRegime := ctx.compareRegime;
  var tolerance := ctx.tolerance;
  var prepRows := ctx.prepRows;
            var requiredMissing :=
              !discount.ORVal? || !termValid || !commencement.OSStr? ||
              !end.OSStr? || !timing.OSStr? ||
              |payments| == 0 || !idc.OIVal? || !inc.OIVal? ||
              !ownership.OBVal? || !purchase.OBVal? ||
              !specialized.OBVal? || !majorElected.OBVal? ||
              !majorMet.OBVal? || !substElected.OBVal? ||
              (!substDeclared.OBVal? && substElected.OBVal? &&
               !substElected.b) ||
              (diffRequested &&
               (!compareRegime.OSStr? || !tolerance.OIVal?));
            if requiredMissing &&
               !(substElected.OBVal? && substElected.b) then
              EmptyOutBody(rej6)
            else
              // Present value, then the 90% bright line if elected. A
              // non-positive fair value still computes here and can run.
              var pv: NVal :=
                if commencement.OSStr? then
                  XRoundN(PvSumBody(payments, commencement.s, pp.rates))
                else NNaN;
              var substMet: OptBool :=
                if substElected.OBVal? && substElected.b then
                  if fairValue.OIVal? then
                    OBVal(XGeRat(XDiv(NToX(pv), XInt(fairValue.v)),
                                 9, 10))
                  else OBNull
                else substDeclared;
              var substSource: OptStr :=
                if substElected.OBVal? && substElected.b then
                  if fairValue.OIVal? then
                    OSStr("computed_90pct_bright_line")
                  else OSNull
                else if substElected.OBVal? && !substElected.b then
                  OSStr("declared_judgment")
                else OSNull;
              if substElected.OBVal? && substElected.b &&
                 (requiredMissing || !substMet.OBVal?) then
                EmptyOutBody(rej6)
              else
                var initialLiability := pv;
                var initialRou :=
                  NSub(NAdd(initialLiability, NInt(idc.v)), NInt(inc.v));
                var anyMet := ownership.b || purchase.b || majorMet.b ||
                              substMet.b || specialized.b;
                var classification :=
                  if anyMet then "FINANCE" else "OPERATING";
                var totalPayments := SumAmounts(payments);
                var ascSchedule :=
                  BuildScheduleBody(payments, commencement.s, pp.rates,
                                   initialLiability, initialRou, termDays,
                                   classification == "FINANCE",
                                   totalPayments, NInt(0), initialRou);
                var ifrsSchedule :=
                  BuildScheduleBody(payments, commencement.s, pp.rates,
                                   initialLiability, initialRou, termDays,
                                   true, totalPayments, NInt(0),
                                   initialRou);
                var elections: seq<string> :=
                  (if majorElected.b then
                     ["major_part_75pct_bright_line"] else []) +
                  (if substElected.b then
                     ["substantially_all_90pct_bright_line"] else []);
                var findings0: seq<Finding> :=
                  if |ascSchedule| > 0 &&
                     NAbsGtInt(ascSchedule[|ascSchedule| - 1].closing,
                               |payments|) then
                    [Finding("ASC842_LIABILITY_RESIDUAL_LARGE", "warning",
                             "ASC 842 liability does not fully amortize to zero within a residual proportional to the number of payments -- check the payment schedule against the discount rate.")]
                  else [];
                var diffRes :=
                  if diffRequested then
                    DiffRowsBody(prepRows,
                                if compareRegime.s == "ifrs16" then
                                  ifrsSchedule
                                else ascSchedule,
                                tolerance.v)
                  else DiffRes([], 0);
                var verdict :=
                  if !diffRequested then "INDETERMINATE"
                  else if diffRes.unmatched > 0 then "INDETERMINATE"
                  else if |diffRes.mismatches| == 0 then "MATCHES"
                  else "DIVERGES";
                var findings := findings0 +
                  (if verdict == "DIVERGES" then
                     [Finding("PREPARER_SCHEDULE_DIVERGES", "high",
                              IntToString(|diffRes.mismatches|) +
                              " preparer balance(s) fall outside the declared tolerance.")]
                   else []) +
                  (if verdict == "INDETERMINATE" && diffRequested then
                     [Finding("PREPARER_SCHEDULE_DATES_UNMATCHED",
                              "warning",
                              IntToString(diffRes.unmatched) +
                              " preparer date(s) do not appear in the computed payment schedule.")]
                   else []);
                var flags: seq<string> :=
                  ["LEASE_SCHEDULE_RECOMPUTED",
                   "LEASE_CLASSIFICATION_" + classification] +
                  (if timing.s == "advance" then
                     ["LEASE_TIMING_ADVANCE"] else []) +
                  (if |elections| > 0 then
                     ["LEASE_BRIGHT_LINE_ELECTED"] else []) +
                  (if diffRequested then
                     ["LEASE_PREPARER_DIFF_" + verdict] else []) +
                  (if |rej6| > 0 then ["LEASE_INPUTS_REJECTED"] else []);
                Out(OSNull,
                    if verdict == "DIVERGES" then "review_required"
                    else "auto_pass",
                    "ran", OSNull, verdict, timing,
                    true, pv, initialLiability, initialRou, classification,
                    ownership.b, "declared_judgment",
                    purchase.b, "declared_judgment",
                    majorMet.b, majorSource, econLife, termYears,
                    substMet.b, substSource, fairValue, pv,
                    specialized.b, "declared_judgment", ascSchedule,
                    true, pv, initialLiability, initialRou,
                    "IFRS 16 applies a single on-balance-sheet lessee model; no operating/finance classification is made.",
                    ifrsSchedule,
                    true, "evidence_handover", "evidence-handover-bundle",
                    "browser-javascript",
                    "tools/576-evidence-handover-bundle.html",
                    "ainumbers-casefile-binder-v1",
                    timing, discount, commencement, end,
                    classification, initialLiability, initialRou,
                    NInt(totalPayments), SumInterest(ascSchedule),
                    LastClosing(ascSchedule),
                    initialLiability, initialRou, NInt(totalPayments),
                    SumInterest(ifrsSchedule), LastClosing(ifrsSchedule),
                    true, "none",
                    "A receipt verified over this artifact establishes that these outputs existed at a point in time and recompute deterministically from the declared inputs; it is not an opinion that the lease classification or measurement is correct.",
                    elections, true, diffRequested,
                    if diffRequested then compareRegime else OSNull,
                    if diffRequested then tolerance else OINull,
                    diffRes.mismatches,
                    if diffRequested then |prepRows| else 0,
                    findings, rej6, ScopeNote(), ClauseNote(), flags)
}
function {:opaque} OutBody(pp: PpIn): Out
{
  var st := Stage1Body(pp);
  if st.StageError? then ErrorOutBody(st.msg)
  else Stage2Body(pp, st.ctx)
}

// ---- Spec ----

function {:opaque} EmptyOutSpec(rej: seq<Rejected>): Out
{
  Out(OSNull, "review_required", "did_not_run",
      OSStr("required_inputs_incomplete"), "INDETERMINATE", OSNull,
      false, NInt(0), NInt(0), NInt(0), "",
      false, "", false, "", false, OSNull, ORNull, ORNull,
      false, OSNull, OINull, NInt(0), false, "", [],
      false, NInt(0), NInt(0), NInt(0), "", [],
      false, "", "", "", "", "", OSNull, ORNull, OSNull, OSNull,
      "", NInt(0), NInt(0), NInt(0), NInt(0), ONNull,
      NInt(0), NInt(0), NInt(0), NInt(0), ONNull,
      false, "", "", [], false, false, OSNull, OINull, [], 0,
      [], rej, ScopeNote(), ClauseNote(),
      ["LEASE_REQUIRED_INPUTS_INCOMPLETE"])
}
function {:opaque} ErrorOutSpec(msg: string): Out
{
  Out(OSStr(msg), "", "", OSNull, "", OSNull,
      false, NInt(0), NInt(0), NInt(0), "",
      false, "", false, "", false, OSNull, ORNull, ORNull,
      false, OSNull, OINull, NInt(0), false, "", [],
      false, NInt(0), NInt(0), NInt(0), "", [],
      false, "", "", "", "", "", OSNull, ORNull, OSNull, OSNull,
      "", NInt(0), NInt(0), NInt(0), NInt(0), ONNull,
      NInt(0), NInt(0), NInt(0), NInt(0), ONNull,
      false, "", "", [], false, false, OSNull, OINull, [], 0,
      [], [], ScopeNote(), ClauseNote(), [])
}
// Payment rows in supplied order: a row is kept only with a YYYY-MM-DD
// date and a positive minorInt amount, not before commencement, after
// commencement in arrears, before end in advance. A dropped row records
// s(row.date), which throws for an array holding a Symbol.
function {:opaque} ProcessPaymentsSpec(rows: seq<Val>, i: int,
                                      commencement: OptStr, end: OptStr,
                                      timing: OptStr): PayRes
  decreases rows
{
  if |rows| == 0 then PayOk([], [])
  else
    var row := rows[0];
    var dateV := RowField(row, "date");
    var date := DateOpt(dateV);
    var amount := MinorInt(RowField(row, "amount_minor"));
    var rest := ProcessPaymentsSpec(rows[1..], i + 1, commencement, end,
                                   timing);
    if rest.PayError? then rest
    else if !date.OSStr? || !amount.OIVal? || amount.v <= 0 then
      var sup := if dateV.Missing? then StrVal("") else SVal(dateV);
      if sup.StrError? then PayError(sup.msg)
      else PayOk(rest.pays,
                 [Rejected("payment_schedule[" + IntToString(i) + "]",
                           "date must be YYYY-MM-DD and amount_minor a positive integer number of minor units",
                           if dateV.Missing? then Null else Str(sup.s))] +
                 rest.rej)
    else if commencement.OSStr? && DayNumber(date.s) < DayNumber(commencement.s) then
      PayOk(rest.pays,
            [Rejected("payment_schedule[" + IntToString(i) + "]",
                      "payment date must not be before lease_term.commencement_date",
                      Str(date.s))] + rest.rej)
    else if timing.OSStr? && timing.s == "arrears" &&
            commencement.OSStr? && DayNumber(date.s) <= DayNumber(commencement.s) then
      PayOk(rest.pays,
            [Rejected("payment_schedule[" + IntToString(i) + "]",
                      "arrears payment date must be after lease_term.commencement_date (payments occur at period end)",
                      Str(date.s))] + rest.rej)
    else if timing.OSStr? && timing.s == "advance" && end.OSStr? &&
            DayNumber(date.s) >= DayNumber(end.s) then
      PayOk(rest.pays,
            [Rejected("payment_schedule[" + IntToString(i) + "]",
                      "advance payment date must be before lease_term.end_date (payments occur at period start)",
                      Str(date.s))] + rest.rej)
    else PayOk([Pay(date.s, amount.v)] + rest.pays, rest.rej)
}
// Preparer rows: kept only with a YYYY-MM-DD date and a minorInt balance
// (any sign); a dropped row records s(row.date).
function {:opaque} ProcessPreparerSpec(rows: seq<Val>, i: int): PrepRes
  decreases rows
{
  if |rows| == 0 then PrepOk([], [])
  else
    var row := rows[0];
    var dateV := RowField(row, "date");
    var date := DateOpt(dateV);
    var balance := MinorInt(RowField(row, "liability_balance_minor"));
    var rest := ProcessPreparerSpec(rows[1..], i + 1);
    if rest.PrepError? then rest
    else if !date.OSStr? || !balance.OIVal? then
      var sup := if dateV.Missing? then StrVal("") else SVal(dateV);
      if sup.StrError? then PrepError(sup.msg)
      else PrepOk(rest.rows,
                  [Rejected("preparer_schedule[" + IntToString(i) + "]",
                            "date must be YYYY-MM-DD and liability_balance_minor an integer",
                            if dateV.Missing? then Null else Str(sup.s))] +
                  rest.rej)
    else PrepOk([Prep(date.s, balance.v)] + rest.rows, rest.rej)
}
// Present value sum: each payment divided by 1 + the given periodic rate
// for its day count from commencement. The rate itself is given, not
// proved (see the rate limit at the top).
function {:opaque} PvSumSpec(pays: seq<Pay>, commencement: string,
                            rates: seq<RatePair>): XVal
  decreases pays
{
  if |pays| == 0 then XRat(Rat(0, 1))
  else
    var days := DayDiff(commencement, pays[0].date);
    var term := XDiv(XInt(pays[0].amount),
                     XAdd(XInt(1), RateFor(rates, days)));
    XAdd(term, PvSumSpec(pays[1..], commencement, rates))
}
// One amortization schedule. Interest is opening liability times the
// given periodic rate for the period day count, rounded; principal is
// payment minus interest; closing is opening minus principal. Finance
// ROU is straight-line by elapsed days with the last period taking the
// remainder; operating ROU is the plug: rounded straight-line total
// lease cost for the period minus interest, with no remainder fix.
function {:opaque} BuildScheduleSpec(pays: seq<Pay>, prevDate: string,
                                    rates: seq<RatePair>, opening: NVal,
                                    initialRou: NVal, termDays: int,
                                    finance: bool, totalPayments: int,
                                    rouAllocated: NVal,
                                    rouOpening: NVal): seq<Row>
  decreases pays
{
  if |pays| == 0 then []
  else
    var p := pays[0];
    var periodDays := DayDiff(prevDate, p.date);
    var interest := XRoundN(XMul(NToX(opening),
                                 RateFor(rates, periodDays)));
    var principal := NSub(NInt(p.amount), interest);
    var closing := NSub(opening, principal);
    var rouAmort :=
      if finance then
        if |pays| == 1 then NSub(initialRou, rouAllocated)
        else if termDays > 0 then
          XRoundN(XDiv(XMul(NToX(initialRou), XInt(periodDays)),
                       XInt(termDays)))
        else NInt(0)
      else
        var periodCost :=
          if termDays > 0 then
            NInt(RoundRat(totalPayments * periodDays, termDays))
          else NInt(0);
        NSub(periodCost, interest);
    var rouClosing := NSub(rouOpening, rouAmort);
    [Row(p.date, periodDays, opening, p.amount, interest, principal,
         closing, rouOpening, rouAmort, rouClosing)] +
    BuildScheduleSpec(pays[1..], p.date, rates, closing, initialRou,
                     termDays, finance, totalPayments,
                     NAdd(rouAllocated, rouAmort), rouClosing)
}
// Preparer diff in preparer-row order against the last computed row of
// each date; delta is preparer minus computed closing.
function {:opaque} DiffRowsSpec(rows: seq<Prep>, schedule: seq<Row>,
                               tolerance: int): DiffRes
  decreases rows
{
  if |rows| == 0 then DiffRes([], 0)
  else
    var rest := DiffRowsSpec(rows[1..], schedule, tolerance);
    var computed := ClosingFor(schedule, rows[0].date, ONNull);
    if !computed.ONVal? then
      DiffRes([Mismatch(rows[0].date, "date_not_in_computed_schedule",
                        rows[0].balance, ONNull, ONNull)] +
              rest.mismatches, rest.unmatched + 1)
    else
      var delta := NSub(NInt(rows[0].balance), computed.v);
      if NAbsGtInt(delta, tolerance) then
        DiffRes([Mismatch(rows[0].date,
                          "liability_balance_out_of_tolerance",
                          rows[0].balance, computed, ONVal(delta))] +
                rest.mismatches, rest.unmatched)
      else rest
}
function {:opaque} Stage1Spec(pp: PpIn): StageRes
{
  // Discount rate: declared, never derived. Numeric 0 runs; "0" does not.
  var discPos := PositiveNumber(pp.discount_rate_annual);
  var discount: OptRat :=
    if discPos.ORVal? then discPos
    else if pp.discount_rate_annual.Num? &&
            (pp.discount_rate_annual.t == "0" ||
             pp.discount_rate_annual.t == "-0") then ORVal(Rat(0, 1))
    else ORNull;
  var rateDeclared := !pp.discount_rate_annual.Missing? &&
                      !pp.discount_rate_annual.Null? &&
                      !BlankString(pp.discount_rate_annual);
  var rej0: seq<Rejected> :=
    if !rateDeclared || !discount.ORVal? then
      [Rejected("discount_rate_annual",
                "absent or not a non-negative number -- the discount rate must be declared, never derived",
                if rateDeclared then pp.discount_rate_annual else Null)]
    else [];
  // Lease term.
  var commV := Field(pp.lease_term, "commencement_date");
  var endV := Field(pp.lease_term, "end_date");
  var commencement := DateOpt(commV);
  var end := DateOpt(endV);
  var commSup := if commV.Missing? then StrVal("") else SVal(commV);
  var endSup := if endV.Missing? then StrVal("") else SVal(endV);
  if !commencement.OSStr? && commSup.StrError? then StageError(commSup.msg)
  else if !end.OSStr? && endSup.StrError? then StageError(endSup.msg)
  else
    var rej1 := rej0 +
      (if commencement.OSStr? then []
       else [Rejected("lease_term.commencement_date",
                      "absent or not YYYY-MM-DD",
                      if commV.Missing? then Null else Str(commSup.s))]) +
      (if end.OSStr? then []
       else [Rejected("lease_term.end_date", "absent or not YYYY-MM-DD",
                      if endV.Missing? then Null else Str(endSup.s))]) +
      (if commencement.OSStr? && end.OSStr? &&
          DayNumber(commencement.s) >= DayNumber(end.s) then
         [Rejected("lease_term",
                   "commencement_date must be before end_date",
                   Str(commencement.s + ".." + end.s))]
       else []);
    var termValid := commencement.OSStr? && end.OSStr? &&
                     DayNumber(commencement.s) < DayNumber(end.s);
    var termDays := if termValid then DayDiff(commencement.s, end.s)
                    else 0;
    // Payment timing: declared, never defaulted.
    var timing: OptStr :=
      if pp.timing.Str? &&
         (pp.timing.s == "arrears" || pp.timing.s == "advance") then
        OSStr(pp.timing.s)
      else OSNull;
    var timingSup :=
      if pp.timing.Missing? || pp.timing.Null? then StrVal("")
      else SVal(pp.timing);
    if !timing.OSStr? && timingSup.StrError? then
      StageError(timingSup.msg)
    else
      var rej2 := rej1 +
        (if timing.OSStr? then []
         else [Rejected("timing",
                        "must be \"arrears\" (payments at period end) or \"advance\" (payments at period start) -- declared, never defaulted",
                        if pp.timing.Missing? || pp.timing.Null? then Null
                        else Str(timingSup.s))]);
      // Payment schedule: first 240 rows, invalid rows dropped, sorted.
      var paymentsIn: seq<Val> :=
        if pp.payment_schedule.Arr? then pp.payment_schedule.items
        else [];
      var payRes := ProcessPaymentsSpec(TakeVals(paymentsIn, 240), 0,
                                       commencement, end, timing);
      if payRes.PayError? then StageError(payRes.msg)
      else
        var payments := SortPays(payRes.pays);
        // The kernel slices to 240 before its more-than-240 check, so
        // that rejection can never fire: truncation is silent.
        var rej3 := rej2 + payRes.rej +
          (if |payments| == 0 then
             [Rejected("payment_schedule",
                       "absent or empty -- at least one payment is required",
                       Null)]
           else []);
        // Initial direct costs / incentives: required, never zero-defaulted,
        // but either may be negative.
        var idcMissing := pp.initial_direct_costs_minor.Missing? ||
                          pp.initial_direct_costs_minor.Null? ||
                          BlankString(pp.initial_direct_costs_minor);
        var idc := if idcMissing then OINull
                   else MinorInt(pp.initial_direct_costs_minor);
        var incMissing := pp.lease_incentives_minor.Missing? ||
                          pp.lease_incentives_minor.Null? ||
                          BlankString(pp.lease_incentives_minor);
        var inc := if incMissing then OINull
                   else MinorInt(pp.lease_incentives_minor);
        var rej4 := rej3 +
          (if idc.OIVal? then []
           else [Rejected("initial_direct_costs_minor",
                          if idcMissing then
                            "absent -- required, never defaulted to zero"
                          else "not an integer number of minor units",
                          if pp.initial_direct_costs_minor.Missing? then
                            Null
                          else pp.initial_direct_costs_minor)]) +
          (if inc.OIVal? then []
           else [Rejected("lease_incentives_minor",
                          if incMissing then
                            "absent -- required, never defaulted to zero"
                          else "not an integer number of minor units",
                          if pp.lease_incentives_minor.Missing? then Null
                          else pp.lease_incentives_minor)]);
        // Classification inputs: declared, never defaulted.
        var ci := pp.classification_inputs;
        var ownership := BoolOrNull(Field(ci, "ownership_transfers"));
        var purchase :=
          BoolOrNull(Field(ci, "purchase_option_reasonably_certain"));
        var specialized := BoolOrNull(Field(ci, "specialized_asset"));
        var majorElected :=
          BoolOrNull(Field(ci, "major_part_bright_line_elected"));
        var econLife: OptRat :=
          if majorElected.OBVal? && majorElected.b then
            PositiveNumber(Field(ci, "economic_life_years"))
          else ORNull;
        var termYears: OptRat :=
          if majorElected.OBVal? && majorElected.b && termValid then
            ORVal(Rat(termDays, 365))
          else ORNull;
        var majorMet: OptBool :=
          if majorElected.OBVal? && majorElected.b then
            if econLife.ORVal? && termYears.ORVal? then
              OBVal(4 * termDays * econLife.r.den >=
                    1095 * econLife.r.num)
            else OBNull
          else if majorElected.OBVal? && !majorElected.b then
            BoolOrNull(Field(ci, "major_part_declared"))
          else OBNull;
        var majorSource: OptStr :=
          if majorElected.OBVal? && majorElected.b then
            if econLife.ORVal? && termYears.ORVal? then
              OSStr("computed_75pct_bright_line")
            else OSNull
          else if majorElected.OBVal? && !majorElected.b then
            OSStr("declared_judgment")
          else OSNull;
        var substElected :=
          BoolOrNull(Field(ci, "substantially_all_bright_line_elected"));
        var fairValue: OptInt :=
          if substElected.OBVal? && substElected.b then
            MinorInt(Field(ci, "fair_value_minor"))
          else OINull;
        var substDeclared: OptBool :=
          if substElected.OBVal? && !substElected.b then
            BoolOrNull(Field(ci, "substantially_all_declared"))
          else OBNull;
        var rej5 := rej4 +
          (if ownership.OBVal? then []
           else [Rejected("classification_inputs.ownership_transfers",
                          "absent -- must be declared true/false, never defaulted",
                          Null)]) +
          (if purchase.OBVal? then []
           else [Rejected("classification_inputs.purchase_option_reasonably_certain",
                          "absent -- must be declared true/false, never defaulted",
                          Null)]) +
          (if specialized.OBVal? then []
           else [Rejected("classification_inputs.specialized_asset",
                          "absent -- must be declared true/false, never defaulted",
                          Null)]) +
          (if majorElected.OBVal? then []
           else [Rejected("classification_inputs.major_part_bright_line_elected",
                          "absent -- must be declared true/false", Null)]) +
          (if majorElected.OBVal? && majorElected.b && !econLife.ORVal? then
             [Rejected("classification_inputs.economic_life_years",
                       "absent or not a positive number -- required when the 75% bright line is elected",
                       Null)]
           else []) +
          (if majorElected.OBVal? && !majorElected.b &&
              !majorMet.OBVal? then
             [Rejected("classification_inputs.major_part_declared",
                       "absent -- required judgment declaration when the 75% bright line is not elected",
                       Null)]
           else []) +
          (if substElected.OBVal? then []
           else [Rejected("classification_inputs.substantially_all_bright_line_elected",
                          "absent -- must be declared true/false", Null)]) +
          (if substElected.OBVal? && substElected.b &&
              (!fairValue.OIVal? || fairValue.v <= 0) then
             [Rejected("classification_inputs.fair_value_minor",
                       "absent or not a positive integer -- required when the 90% bright line is elected",
                       Null)]
           else []) +
          (if substElected.OBVal? && !substElected.b &&
              !substDeclared.OBVal? then
             [Rejected("classification_inputs.substantially_all_declared",
                       "absent -- required judgment declaration when the 90% bright line is not elected",
                       Null)]
           else []);
        // Optional preparer diff. A non-blank preparer_schedule of any
        // other shape still requests the diff, with no rows.
        var diffRequested := !pp.preparer_schedule.Missing? &&
                             !pp.preparer_schedule.Null? &&
                             !BlankString(pp.preparer_schedule);
        var compareRegime: OptStr :=
          if diffRequested && pp.compare_regime.Str? &&
             (pp.compare_regime.s == "asc842" ||
              pp.compare_regime.s == "ifrs16") then
            OSStr(pp.compare_regime.s)
          else OSNull;
        var compareSup :=
          if pp.compare_regime.Missing? then StrVal("")
          else SVal(pp.compare_regime);
        if diffRequested && !compareRegime.OSStr? &&
           compareSup.StrError? then StageError(compareSup.msg)
        else
          var tolDeclared := !pp.diff_tolerance_minor.Missing? &&
                             !pp.diff_tolerance_minor.Null? &&
                             !(pp.diff_tolerance_minor.Str? &&
                               pp.diff_tolerance_minor.s == "");
          var tolerance: OptInt :=
            if diffRequested && tolDeclared then
              MinorInt(pp.diff_tolerance_minor)
            else OINull;
          var prepIn: seq<Val> :=
            if diffRequested && pp.preparer_schedule.Arr? then
              pp.preparer_schedule.items
            else [];
          var prepRes :=
            if diffRequested then
              ProcessPreparerSpec(TakeVals(prepIn, 240), 0)
            else PrepOk([], []);
          if prepRes.PrepError? then StageError(prepRes.msg)
          else
            var rej6 := rej5 +
              (if diffRequested && !compareRegime.OSStr? then
                 [Rejected("compare_regime",
                           "must be \"asc842\" or \"ifrs16\" when preparer_schedule is supplied",
                           if pp.compare_regime.Missing? then Null
                           else Str(compareSup.s))]
               else []) +
              (if diffRequested &&
                  (!tolDeclared || !tolerance.OIVal? ||
                   tolerance.v < 0) then
                 [Rejected("diff_tolerance_minor",
                           "absent or not a non-negative integer -- required when preparer_schedule is supplied, never defaulted",
                           if tolDeclared then pp.diff_tolerance_minor
                           else Null)]
               else []) +
              prepRes.rej;
            StageOk(Ctx(rej6, discount, commencement, end, timing, termValid, termDays, payments, idc, inc, ownership, purchase, specialized, majorElected, econLife, termYears, majorMet, majorSource, substElected, fairValue, substDeclared, diffRequested, compareRegime, tolerance, prepRes.rows))
}
function {:opaque} Stage2Spec(pp: PpIn, ctx: Ctx): Out
{
  var rej6 := ctx.rej;
  var discount := ctx.discount;
  var commencement := ctx.commencement;
  var end := ctx.end;
  var timing := ctx.timing;
  var termValid := ctx.termValid;
  var termDays := ctx.termDays;
  var payments := ctx.payments;
  var idc := ctx.idc;
  var inc := ctx.inc;
  var ownership := ctx.ownership;
  var purchase := ctx.purchase;
  var specialized := ctx.specialized;
  var majorElected := ctx.majorElected;
  var econLife := ctx.econLife;
  var termYears := ctx.termYears;
  var majorMet := ctx.majorMet;
  var majorSource := ctx.majorSource;
  var substElected := ctx.substElected;
  var fairValue := ctx.fairValue;
  var substDeclared := ctx.substDeclared;
  var diffRequested := ctx.diffRequested;
  var compareRegime := ctx.compareRegime;
  var tolerance := ctx.tolerance;
  var prepRows := ctx.prepRows;
            var requiredMissing :=
              !discount.ORVal? || !termValid || !commencement.OSStr? ||
              !end.OSStr? || !timing.OSStr? ||
              |payments| == 0 || !idc.OIVal? || !inc.OIVal? ||
              !ownership.OBVal? || !purchase.OBVal? ||
              !specialized.OBVal? || !majorElected.OBVal? ||
              !majorMet.OBVal? || !substElected.OBVal? ||
              (!substDeclared.OBVal? && substElected.OBVal? &&
               !substElected.b) ||
              (diffRequested &&
               (!compareRegime.OSStr? || !tolerance.OIVal?));
            if requiredMissing &&
               !(substElected.OBVal? && substElected.b) then
              EmptyOutSpec(rej6)
            else
              // Present value, then the 90% bright line if elected. A
              // non-positive fair value still computes here and can run.
              var pv: NVal :=
                if commencement.OSStr? then
                  XRoundN(PvSumSpec(payments, commencement.s, pp.rates))
                else NNaN;
              var substMet: OptBool :=
                if substElected.OBVal? && substElected.b then
                  if fairValue.OIVal? then
                    OBVal(XGeRat(XDiv(NToX(pv), XInt(fairValue.v)),
                                 9, 10))
                  else OBNull
                else substDeclared;
              var substSource: OptStr :=
                if substElected.OBVal? && substElected.b then
                  if fairValue.OIVal? then
                    OSStr("computed_90pct_bright_line")
                  else OSNull
                else if substElected.OBVal? && !substElected.b then
                  OSStr("declared_judgment")
                else OSNull;
              if substElected.OBVal? && substElected.b &&
                 (requiredMissing || !substMet.OBVal?) then
                EmptyOutSpec(rej6)
              else
                var initialLiability := pv;
                var initialRou :=
                  NSub(NAdd(initialLiability, NInt(idc.v)), NInt(inc.v));
                var anyMet := ownership.b || purchase.b || majorMet.b ||
                              substMet.b || specialized.b;
                var classification :=
                  if anyMet then "FINANCE" else "OPERATING";
                var totalPayments := SumAmounts(payments);
                var ascSchedule :=
                  BuildScheduleSpec(payments, commencement.s, pp.rates,
                                   initialLiability, initialRou, termDays,
                                   classification == "FINANCE",
                                   totalPayments, NInt(0), initialRou);
                var ifrsSchedule :=
                  BuildScheduleSpec(payments, commencement.s, pp.rates,
                                   initialLiability, initialRou, termDays,
                                   true, totalPayments, NInt(0),
                                   initialRou);
                var elections: seq<string> :=
                  (if majorElected.b then
                     ["major_part_75pct_bright_line"] else []) +
                  (if substElected.b then
                     ["substantially_all_90pct_bright_line"] else []);
                var findings0: seq<Finding> :=
                  if |ascSchedule| > 0 &&
                     NAbsGtInt(ascSchedule[|ascSchedule| - 1].closing,
                               |payments|) then
                    [Finding("ASC842_LIABILITY_RESIDUAL_LARGE", "warning",
                             "ASC 842 liability does not fully amortize to zero within a residual proportional to the number of payments -- check the payment schedule against the discount rate.")]
                  else [];
                var diffRes :=
                  if diffRequested then
                    DiffRowsSpec(prepRows,
                                if compareRegime.s == "ifrs16" then
                                  ifrsSchedule
                                else ascSchedule,
                                tolerance.v)
                  else DiffRes([], 0);
                var verdict :=
                  if !diffRequested then "INDETERMINATE"
                  else if diffRes.unmatched > 0 then "INDETERMINATE"
                  else if |diffRes.mismatches| == 0 then "MATCHES"
                  else "DIVERGES";
                var findings := findings0 +
                  (if verdict == "DIVERGES" then
                     [Finding("PREPARER_SCHEDULE_DIVERGES", "high",
                              IntToString(|diffRes.mismatches|) +
                              " preparer balance(s) fall outside the declared tolerance.")]
                   else []) +
                  (if verdict == "INDETERMINATE" && diffRequested then
                     [Finding("PREPARER_SCHEDULE_DATES_UNMATCHED",
                              "warning",
                              IntToString(diffRes.unmatched) +
                              " preparer date(s) do not appear in the computed payment schedule.")]
                   else []);
                var flags: seq<string> :=
                  ["LEASE_SCHEDULE_RECOMPUTED",
                   "LEASE_CLASSIFICATION_" + classification] +
                  (if timing.s == "advance" then
                     ["LEASE_TIMING_ADVANCE"] else []) +
                  (if |elections| > 0 then
                     ["LEASE_BRIGHT_LINE_ELECTED"] else []) +
                  (if diffRequested then
                     ["LEASE_PREPARER_DIFF_" + verdict] else []) +
                  (if |rej6| > 0 then ["LEASE_INPUTS_REJECTED"] else []);
                Out(OSNull,
                    if verdict == "DIVERGES" then "review_required"
                    else "auto_pass",
                    "ran", OSNull, verdict, timing,
                    true, pv, initialLiability, initialRou, classification,
                    ownership.b, "declared_judgment",
                    purchase.b, "declared_judgment",
                    majorMet.b, majorSource, econLife, termYears,
                    substMet.b, substSource, fairValue, pv,
                    specialized.b, "declared_judgment", ascSchedule,
                    true, pv, initialLiability, initialRou,
                    "IFRS 16 applies a single on-balance-sheet lessee model; no operating/finance classification is made.",
                    ifrsSchedule,
                    true, "evidence_handover", "evidence-handover-bundle",
                    "browser-javascript",
                    "tools/576-evidence-handover-bundle.html",
                    "ainumbers-casefile-binder-v1",
                    timing, discount, commencement, end,
                    classification, initialLiability, initialRou,
                    NInt(totalPayments), SumInterest(ascSchedule),
                    LastClosing(ascSchedule),
                    initialLiability, initialRou, NInt(totalPayments),
                    SumInterest(ifrsSchedule), LastClosing(ifrsSchedule),
                    true, "none",
                    "A receipt verified over this artifact establishes that these outputs existed at a point in time and recompute deterministically from the declared inputs; it is not an opinion that the lease classification or measurement is correct.",
                    elections, true, diffRequested,
                    if diffRequested then compareRegime else OSNull,
                    if diffRequested then tolerance else OINull,
                    diffRes.mismatches,
                    if diffRequested then |prepRows| else 0,
                    findings, rej6, ScopeNote(), ClauseNote(), flags)
}
function {:opaque} OutSpec(pp: PpIn): Out
{
  var st := Stage1Spec(pp);
  if st.StageError? then ErrorOutSpec(st.msg)
  else Stage2Spec(pp, st.ctx)
}


lemma ProcessPaymentsEqRows(rows: seq<Val>, i: int, commencement: OptStr,
                            end: OptStr, timing: OptStr)
  ensures ProcessPaymentsBody(rows, i, commencement, end, timing) ==
          ProcessPaymentsSpec(rows, i, commencement, end, timing)
  decreases rows
{
  reveal ProcessPaymentsBody, ProcessPaymentsSpec;
  if |rows| > 0 {
    ProcessPaymentsEqRows(rows[1..], i + 1, commencement, end, timing);
  }
}
lemma ProcessPreparerEqRows(rows: seq<Val>, i: int)
  ensures ProcessPreparerBody(rows, i) == ProcessPreparerSpec(rows, i)
  decreases rows
{
  reveal ProcessPreparerBody, ProcessPreparerSpec;
  if |rows| > 0 { ProcessPreparerEqRows(rows[1..], i + 1); }
}
lemma PvSumEqPays(pays: seq<Pay>, commencement: string,
                  rates: seq<RatePair>)
  ensures PvSumBody(pays, commencement, rates) ==
          PvSumSpec(pays, commencement, rates)
  decreases pays
{
  reveal PvSumBody, PvSumSpec;
  if |pays| > 0 { PvSumEqPays(pays[1..], commencement, rates); }
}
lemma BuildScheduleEqPays(pays: seq<Pay>, prevDate: string,
                          rates: seq<RatePair>, opening: NVal,
                          initialRou: NVal, termDays: int, finance: bool,
                          totalPayments: int, rouAllocated: NVal,
                          rouOpening: NVal)
  ensures BuildScheduleBody(pays, prevDate, rates, opening, initialRou,
                            termDays, finance, totalPayments,
                            rouAllocated, rouOpening) ==
          BuildScheduleSpec(pays, prevDate, rates, opening, initialRou,
                            termDays, finance, totalPayments,
                            rouAllocated, rouOpening)
  decreases pays
{
  reveal BuildScheduleBody, BuildScheduleSpec;
  if |pays| > 0 {
    var p := pays[0];
    var periodDays := DayDiff(prevDate, p.date);
    var interest := XRoundN(XMul(NToX(opening),
                                 RateFor(rates, periodDays)));
    var principal := NSub(NInt(p.amount), interest);
    var closing := NSub(opening, principal);
    var rouAmort :=
      if finance then
        if |pays| == 1 then NSub(initialRou, rouAllocated)
        else if termDays > 0 then
          XRoundN(XDiv(XMul(NToX(initialRou), XInt(periodDays)),
                       XInt(termDays)))
        else NInt(0)
      else
        var periodCost :=
          if termDays > 0 then
            NInt(RoundRat(totalPayments * periodDays, termDays))
          else NInt(0);
        NSub(periodCost, interest);
    var rouClosing := NSub(rouOpening, rouAmort);
    BuildScheduleEqPays(pays[1..], p.date, rates, closing, initialRou,
                        termDays, finance, totalPayments,
                        NAdd(rouAllocated, rouAmort), rouClosing);
  }
}
lemma DiffRowsEqRows(rows: seq<Prep>, schedule: seq<Row>, tolerance: int)
  ensures DiffRowsBody(rows, schedule, tolerance) ==
          DiffRowsSpec(rows, schedule, tolerance)
  decreases rows
{
  reveal DiffRowsBody, DiffRowsSpec;
  if |rows| > 0 { DiffRowsEqRows(rows[1..], schedule, tolerance); }
}
lemma SubEqAll()
  ensures forall rows: seq<Val>, i: int, c: OptStr, e: OptStr, t: OptStr ::
            ProcessPaymentsBody(rows, i, c, e, t) ==
            ProcessPaymentsSpec(rows, i, c, e, t)
  ensures forall rows: seq<Val>, i: int ::
            ProcessPreparerBody(rows, i) == ProcessPreparerSpec(rows, i)
  ensures forall pays: seq<Pay>, c: string, r: seq<RatePair> ::
            PvSumBody(pays, c, r) == PvSumSpec(pays, c, r)
  ensures forall pays: seq<Pay>, d: string, r: seq<RatePair>, o: NVal,
                 rou: NVal, td: int, f: bool, tp: int, ra: NVal,
                 ro: NVal ::
            BuildScheduleBody(pays, d, r, o, rou, td, f, tp, ra, ro) ==
            BuildScheduleSpec(pays, d, r, o, rou, td, f, tp, ra, ro)
  ensures forall rows: seq<Prep>, s: seq<Row>, t: int ::
            DiffRowsBody(rows, s, t) == DiffRowsSpec(rows, s, t)
{
  forall rows: seq<Val>, i: int, c: OptStr, e: OptStr, t: OptStr {
    ProcessPaymentsEqRows(rows, i, c, e, t);
  }
  forall rows: seq<Val>, i: int { ProcessPreparerEqRows(rows, i); }
  forall pays: seq<Pay>, c: string, r: seq<RatePair> {
    PvSumEqPays(pays, c, r);
  }
  forall pays: seq<Pay>, d: string, r: seq<RatePair>, o: NVal, rou: NVal,
         td: int, f: bool, tp: int, ra: NVal, ro: NVal {
    BuildScheduleEqPays(pays, d, r, o, rou, td, f, tp, ra, ro);
  }
  forall rows: seq<Prep>, s: seq<Row>, t: int {
    DiffRowsEqRows(rows, s, t);
  }
}
lemma Stage1Eq(pp: PpIn)
  ensures Stage1Body(pp) == Stage1Spec(pp)
{
  SubEqAll();
  reveal Stage1Body, Stage1Spec;
}
lemma Stage2Eq(pp: PpIn, ctx: Ctx)
  ensures Stage2Body(pp, ctx) == Stage2Spec(pp, ctx)
{
  SubEqAll();
  reveal Stage2Body, Stage2Spec, EmptyOutBody, EmptyOutSpec;
}
lemma OutEq(pp: PpIn)
  ensures OutBody(pp) == OutSpec(pp)
{
  Stage1Eq(pp);
  if Stage1Body(pp).StageOk? { Stage2Eq(pp, Stage1Body(pp).ctx); }
  reveal OutBody, OutSpec, ErrorOutBody, ErrorOutSpec;
}

// One ensures per line, each fixing one output field to the separately
// stated specification value, on the covered domain above. Sequences
// (schedules, mismatches, findings, rejected inputs, elections and
// compliance_flags) are each fixed as a whole sequence by that equality.
// The periodic rate is a given input (pp.rates), not a proved output.
method TwinCompute(pp: PpIn) returns (o: Out)
  ensures o.error == OutSpec(pp).error
  ensures o.decision_gate == OutSpec(pp).decision_gate
  ensures o.decision_state == OutSpec(pp).decision_state
  ensures o.decision_reason == OutSpec(pp).decision_reason
  ensures o.verdict == OutSpec(pp).verdict
  ensures o.timing == OutSpec(pp).timing
  ensures o.asc_present == OutSpec(pp).asc_present
  ensures o.pv == OutSpec(pp).pv
  ensures o.initial_liability == OutSpec(pp).initial_liability
  ensures o.initial_rou == OutSpec(pp).initial_rou
  ensures o.classification == OutSpec(pp).classification
  ensures o.crit_ownership_met == OutSpec(pp).crit_ownership_met
  ensures o.crit_ownership_source == OutSpec(pp).crit_ownership_source
  ensures o.crit_purchase_met == OutSpec(pp).crit_purchase_met
  ensures o.crit_purchase_source == OutSpec(pp).crit_purchase_source
  ensures o.crit_major_met == OutSpec(pp).crit_major_met
  ensures o.crit_major_source == OutSpec(pp).crit_major_source
  ensures o.crit_major_economic_life == OutSpec(pp).crit_major_economic_life
  ensures o.crit_major_term_years == OutSpec(pp).crit_major_term_years
  ensures o.crit_subst_met == OutSpec(pp).crit_subst_met
  ensures o.crit_subst_source == OutSpec(pp).crit_subst_source
  ensures o.crit_subst_fair_value == OutSpec(pp).crit_subst_fair_value
  ensures o.crit_subst_pv == OutSpec(pp).crit_subst_pv
  ensures o.crit_specialized_met == OutSpec(pp).crit_specialized_met
  ensures o.crit_specialized_source == OutSpec(pp).crit_specialized_source
  ensures o.asc_schedule == OutSpec(pp).asc_schedule
  ensures o.ifrs_present == OutSpec(pp).ifrs_present
  ensures o.ifrs_pv == OutSpec(pp).ifrs_pv
  ensures o.ifrs_initial_liability == OutSpec(pp).ifrs_initial_liability
  ensures o.ifrs_initial_rou == OutSpec(pp).ifrs_initial_rou
  ensures o.ifrs_note == OutSpec(pp).ifrs_note
  ensures o.ifrs_schedule == OutSpec(pp).ifrs_schedule
  ensures o.evidence_present == OutSpec(pp).evidence_present
  ensures o.evidence_stage == OutSpec(pp).evidence_stage
  ensures o.handover_tool_id == OutSpec(pp).handover_tool_id
  ensures o.handover_interface == OutSpec(pp).handover_interface
  ensures o.handover_entry == OutSpec(pp).handover_entry
  ensures o.handover_binder_format == OutSpec(pp).handover_binder_format
  ensures o.disclosure_timing == OutSpec(pp).disclosure_timing
  ensures o.disclosure_discount_rate == OutSpec(pp).disclosure_discount_rate
  ensures o.disclosure_commencement == OutSpec(pp).disclosure_commencement
  ensures o.disclosure_end == OutSpec(pp).disclosure_end
  ensures o.ev_asc_classification == OutSpec(pp).ev_asc_classification
  ensures o.ev_asc_initial_liability == OutSpec(pp).ev_asc_initial_liability
  ensures o.ev_asc_initial_rou == OutSpec(pp).ev_asc_initial_rou
  ensures o.ev_asc_total_payments == OutSpec(pp).ev_asc_total_payments
  ensures o.ev_asc_total_interest == OutSpec(pp).ev_asc_total_interest
  ensures o.ev_asc_final_closing == OutSpec(pp).ev_asc_final_closing
  ensures o.ev_ifrs_initial_liability == OutSpec(pp).ev_ifrs_initial_liability
  ensures o.ev_ifrs_initial_rou == OutSpec(pp).ev_ifrs_initial_rou
  ensures o.ev_ifrs_total_payments == OutSpec(pp).ev_ifrs_total_payments
  ensures o.ev_ifrs_total_interest == OutSpec(pp).ev_ifrs_total_interest
  ensures o.ev_ifrs_final_closing == OutSpec(pp).ev_ifrs_final_closing
  ensures o.offline_verify == OutSpec(pp).offline_verify
  ensures o.network_access == OutSpec(pp).network_access
  ensures o.verification_caveat == OutSpec(pp).verification_caveat
  ensures o.elections == OutSpec(pp).elections
  ensures o.diff_present == OutSpec(pp).diff_present
  ensures o.diff_requested == OutSpec(pp).diff_requested
  ensures o.diff_compare_regime == OutSpec(pp).diff_compare_regime
  ensures o.diff_tolerance == OutSpec(pp).diff_tolerance
  ensures o.diff_mismatches == OutSpec(pp).diff_mismatches
  ensures o.diff_compared_count == OutSpec(pp).diff_compared_count
  ensures o.findings == OutSpec(pp).findings
  ensures o.rejected_inputs == OutSpec(pp).rejected_inputs
  ensures o.scope_note == OutSpec(pp).scope_note
  ensures o.clause_note == OutSpec(pp).clause_note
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
  assert o.decision_gate == OutSpec(pp).decision_gate;
  assert o.decision_state == OutSpec(pp).decision_state;
  assert o.decision_reason == OutSpec(pp).decision_reason;
  assert o.verdict == OutSpec(pp).verdict;
  assert o.timing == OutSpec(pp).timing;
  assert o.asc_present == OutSpec(pp).asc_present;
  assert o.pv == OutSpec(pp).pv;
  assert o.initial_liability == OutSpec(pp).initial_liability;
  assert o.initial_rou == OutSpec(pp).initial_rou;
  assert o.classification == OutSpec(pp).classification;
  assert o.crit_ownership_met == OutSpec(pp).crit_ownership_met;
  assert o.crit_ownership_source == OutSpec(pp).crit_ownership_source;
  assert o.crit_purchase_met == OutSpec(pp).crit_purchase_met;
  assert o.crit_purchase_source == OutSpec(pp).crit_purchase_source;
  assert o.crit_major_met == OutSpec(pp).crit_major_met;
  assert o.crit_major_source == OutSpec(pp).crit_major_source;
  assert o.crit_major_economic_life == OutSpec(pp).crit_major_economic_life;
  assert o.crit_major_term_years == OutSpec(pp).crit_major_term_years;
  assert o.crit_subst_met == OutSpec(pp).crit_subst_met;
  assert o.crit_subst_source == OutSpec(pp).crit_subst_source;
  assert o.crit_subst_fair_value == OutSpec(pp).crit_subst_fair_value;
  assert o.crit_subst_pv == OutSpec(pp).crit_subst_pv;
  assert o.crit_specialized_met == OutSpec(pp).crit_specialized_met;
  assert o.crit_specialized_source == OutSpec(pp).crit_specialized_source;
  assert o.asc_schedule == OutSpec(pp).asc_schedule;
  assert o.ifrs_present == OutSpec(pp).ifrs_present;
  assert o.ifrs_pv == OutSpec(pp).ifrs_pv;
  assert o.ifrs_initial_liability == OutSpec(pp).ifrs_initial_liability;
  assert o.ifrs_initial_rou == OutSpec(pp).ifrs_initial_rou;
  assert o.ifrs_note == OutSpec(pp).ifrs_note;
  assert o.ifrs_schedule == OutSpec(pp).ifrs_schedule;
  assert o.evidence_present == OutSpec(pp).evidence_present;
  assert o.evidence_stage == OutSpec(pp).evidence_stage;
  assert o.handover_tool_id == OutSpec(pp).handover_tool_id;
  assert o.handover_interface == OutSpec(pp).handover_interface;
  assert o.handover_entry == OutSpec(pp).handover_entry;
  assert o.handover_binder_format == OutSpec(pp).handover_binder_format;
  assert o.disclosure_timing == OutSpec(pp).disclosure_timing;
  assert o.disclosure_discount_rate == OutSpec(pp).disclosure_discount_rate;
  assert o.disclosure_commencement == OutSpec(pp).disclosure_commencement;
  assert o.disclosure_end == OutSpec(pp).disclosure_end;
  assert o.ev_asc_classification == OutSpec(pp).ev_asc_classification;
  assert o.ev_asc_initial_liability == OutSpec(pp).ev_asc_initial_liability;
  assert o.ev_asc_initial_rou == OutSpec(pp).ev_asc_initial_rou;
  assert o.ev_asc_total_payments == OutSpec(pp).ev_asc_total_payments;
  assert o.ev_asc_total_interest == OutSpec(pp).ev_asc_total_interest;
  assert o.ev_asc_final_closing == OutSpec(pp).ev_asc_final_closing;
  assert o.ev_ifrs_initial_liability == OutSpec(pp).ev_ifrs_initial_liability;
  assert o.ev_ifrs_initial_rou == OutSpec(pp).ev_ifrs_initial_rou;
  assert o.ev_ifrs_total_payments == OutSpec(pp).ev_ifrs_total_payments;
  assert o.ev_ifrs_total_interest == OutSpec(pp).ev_ifrs_total_interest;
  assert o.ev_ifrs_final_closing == OutSpec(pp).ev_ifrs_final_closing;
  assert o.offline_verify == OutSpec(pp).offline_verify;
  assert o.network_access == OutSpec(pp).network_access;
  assert o.verification_caveat == OutSpec(pp).verification_caveat;
  assert o.elections == OutSpec(pp).elections;
  assert o.diff_present == OutSpec(pp).diff_present;
  assert o.diff_requested == OutSpec(pp).diff_requested;
  assert o.diff_compare_regime == OutSpec(pp).diff_compare_regime;
  assert o.diff_tolerance == OutSpec(pp).diff_tolerance;
  assert o.diff_mismatches == OutSpec(pp).diff_mismatches;
  assert o.diff_compared_count == OutSpec(pp).diff_compared_count;
  assert o.findings == OutSpec(pp).findings;
  assert o.rejected_inputs == OutSpec(pp).rejected_inputs;
  assert o.scope_note == OutSpec(pp).scope_note;
  assert o.clause_note == OutSpec(pp).clause_note;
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

// Concrete pins for the elementary helpers shared by body and
// specification, so a change to one of them is caught by the verifier
// on its own.
lemma PinsRoundAndArith()
{
  reveal RoundRat, AbsInt, MinInt, MaxInt, RoundK, XAdd, XSub, XMul, XDiv,
    XNeg, XMaxRat, XOfF, XInt, XAbsGtInt, XLeInt, XGtZero, FPositive,
    FGtInt, FGt, MaxFloatInt, NToX, XRoundN, XToN, NAdd, NSub,
    NAbsGtInt, XGeRat, RateTextX, RateFor, ParseDecimalText,
    ParseUnsigned, ScanDigits, IsDigit, DigitVal, RatOfParsed, Pow10Int;
  Pow10Small();
  MaxFloatIntBig();
  assert RoundRat(1, 2) == 1;
  assert RoundRat(-1, 2) == 0;
  assert RoundRat(-3, 2) == -1;
  assert RoundK(XRat(Rat(1005, 1000)), 2) == FUnits(101, 2);
  assert XAdd(XRat(Rat(1, 2)), XRat(Rat(1, 3))) == XRat(Rat(5, 6));
  assert XMul(XRat(Rat(2, 3)), XRat(Rat(3, 4))) == XRat(Rat(6, 12));
  assert XDiv(XRat(Rat(1, 2)), XRat(Rat(1, 4))) == XRat(Rat(4, 2));
  assert XAdd(XInf(false), XInf(true)) == XNaN;
  assert XMul(XInf(false), XRat(Rat(0, 1))) == XNaN;
  assert XRoundN(XRat(Rat(5, 2))) == NInt(3);
  assert XRoundN(XRat(Rat(-5, 2))) == NInt(-2);
  assert XRoundN(XInf(false)) == NInf(false);
  assert XRoundN(XNaN) == NNaN;
  assert NAdd(NInt(2), NInt(3)) == NInt(5);
  assert NSub(NInt(2), NInf(false)) == NInf(true);
  assert NAbsGtInt(NInf(true), 240);
  assert !NAbsGtInt(NNaN, 0);
  assert XGeRat(XRat(Rat(9, 10)), 9, 10);
  assert !XGeRat(XRat(Rat(89, 100)), 9, 10);
  assert XGeRat(XInf(false), 9, 10);
  assert !XGeRat(XNaN, 9, 10);
  assert Pow10Int(0) == 1;
  assert Pow10Int(1) == 10;
  assert DigitVal('6') == 6;
  assert ScanDigits("") == Scan(0, "", 0);
  assert ScanDigits("6") == Scan(6, "", 1);
  assert ScanDigits("06") == Scan(6, "", 2);
  assert ScanDigits("0.06") == Scan(0, ".06", 1);
  assert ParseDecimalText("0.06") == PVal(6, -2);
  assert RateFor([RatePair(365, "0.06")], 365) == XRat(Rat(6, 100));
  assert RateFor([RatePair(365, "0.06")], 30) == XNaN;
  assert AbsInt(-3) == 3;
  assert MinInt(5, 9) == 5;
  assert MaxInt(0, -7) == 0;
}
lemma PinsDatesAndParsing()
{
  reveal IsDigit, DigitVal, IsDateFormat, TwoDigits, YearOf, LeapYear,
    DaysInMonth, RealDate, DayNumber, DayDiff, ParseDecimalText,
    ParseUnsigned, ScanDigits, Pow10Int, RatOfParsed, SafeIntRat,
    MinorInt, PositiveRat, PositiveNumber, NumberOfString, TrimJs,
    TrimLeft, TrimRight, IsJsWs, BlankString, BoolOrNull, NatToString,
    IntToString, MaxFloatInt, AbsInt, ScanBase, BasePow, BaseDigitVal;
  Pow10Small();
  MaxFloatIntBig();
  assert RealDate("2028-02-29");
  assert !RealDate("2026-02-29");
  assert !RealDate("2026-13-01");
  assert DayDiff("2026-01-01", "2027-01-01") == 365;
  assert DayDiff("2028-01-01", "2029-01-01") == 366;
  assert DayDiff("2026-01-01", "2026-01-01") == 0;
  assert DayDiff("2027-01-01", "2026-01-01") == -365;
  assert MinorInt(Num("1000")) == OIVal(1000);
  assert TrimJs(" 0x10 ") == "0x10";
  assert ScanBase("10", 16) == PVal(16, 0);
  assert NumberOfString(" 0x10 ") == NFinite(Rat(16, 1));
  assert MinorInt(Str(" 0x10 ")) == OIVal(16);
  assert MinorInt(Str("1.5")) == OINull;
  assert MinorInt(Bool(true)) == OINull;
  assert SafeIntRat(Rat(9007199254740991, 1)) == OIVal(9007199254740991);
  assert SafeIntRat(Rat(9007199254740992, 1)) == OINull;
  assert PositiveNumber(Str("0.06")).ORVal?;
  assert PositiveNumber(Str("0")) == ORNull;
  assert PositiveNumber(Num("0")) == ORNull;
  assert BlankString(Str("  "));
  assert !BlankString(Str(" x "));
  assert BoolOrNull(Bool(true)) == OBVal(true);
  assert BoolOrNull(Num("1")) == OBNull;
  assert IntToString(240) == "240";
  assert IntToString(0) == "0";
}
lemma PinsNotesAndStrings()
{
  reveal ScopeNote, ClauseNote, StringOf, SVal, JoinVals, ArrElemString,
    TrimJs, TrimLeft,
    TrimRight, IsJsWs, Field, LookupPair, RowField, IsFalsy;
  assert ScopeNote() ==
    "Performs arithmetic and a documented classification test over caller-declared lease terms, payment schedule, and discount rate only. Does not source a discount rate, does not determine what qualifies as a specialized asset, and does not reproduce ASC 842 or IFRS 16 standard text.";
  assert SVal(Null) == StrVal("");
  assert SVal(Missing) == StrVal("");
  assert SVal(Str("  arrears ")) == StrVal("arrears");
  assert SVal(Num("-0")) == StrVal("0");
  assert SVal(Sym("x")) == StrVal("Symbol(x)");
  assert SVal(Arr([Sym("x")])).StrError?;
  assert Field(Obj([Pair("date", Str("2027-01-01"))]), "date") ==
    Str("2027-01-01");
  assert RowField(Null, "date") == Missing;
  assert RowField(Str("x"), "date") == Missing;
}
lemma ExampleEmptyAndStringZeroRate()
{
  var pp := PpIn(Missing, Missing, Missing, Missing, Missing, Missing,
                 Missing, Missing, Missing, Missing, []);
  var o := OutSpec(pp);
  reveal OutSpec, Stage1Spec, Stage2Spec, EmptyOutSpec, ProcessPaymentsSpec, ProcessPreparerSpec,
    PositiveNumber, BlankString, Field, LookupPair, DateOpt,
    IsDateFormat, IsDigit, SVal, StringOf, TrimJs, TrimLeft, TrimRight,
    IsJsWs, MinorInt, BoolOrNull, TakeVals, Covered, AsciiVal, AllAscii,
    AsciiRates, DatesRealInRows, ScopeNote, ClauseNote;
  assert Covered(pp);
  assert o.verdict == "INDETERMINATE";
  assert o.decision_state == "did_not_run";
  assert o.decision_reason == OSStr("required_inputs_incomplete");
  assert o.compliance_flags == ["LEASE_REQUIRED_INPUTS_INCOMPLETE"];
  assert !o.asc_present && !o.ifrs_present && !o.evidence_present;
  assert |o.rejected_inputs| > 0;
}
lemma ExamplePvAndScheduleGivenRate()
{
  // Given periodic rate 0.06 for 365 days (the rate itself is not
  // proved): PV of 1060000 in 365 days is exactly 1000000, interest on
  // 1000000 for 365 days is exactly 60000.
  var pays := [Pay("2027-01-01", 1060000)];
  var rates := [RatePair(365, "0.06")];
  reveal PvSumSpec, BuildScheduleSpec, DayDiff, DayNumber, IsDateFormat,
    IsDigit, DigitVal, TwoDigits, YearOf, RateFor, RateTextX,
    ParseDecimalText, ParseUnsigned, ScanDigits, Pow10Int, RatOfParsed,
    XAdd, XSub, XNeg, XDiv, XMul, XInt, NToX, XRoundN, XToN, NAdd, NSub, RoundRat,
    MaxFloatInt, AbsInt;
  Pow10Small();
  MaxFloatIntBig();
  assert PvSumSpec(pays, "2026-01-01", rates) == XRat(Rat(106000000, 106));
  assert XRoundN(PvSumSpec(pays, "2026-01-01", rates)) == NInt(1000000);
  assert XRoundN(XMul(NToX(NInt(1000000)), XRat(Rat(6, 100)))) ==
    NInt(60000);
  var rows := BuildScheduleSpec(pays, "2026-01-01", rates, NInt(1000000),
                                NInt(1000000), 365, true, 1060000,
                                NInt(0), NInt(1000000));
  assert |rows| == 1;
  assert NSub(NInt(1060000), NInt(60000)) == NInt(1000000);
  assert NSub(NInt(1000000), NInt(1000000)) == NInt(0);
  assert rows[0].interest == NInt(60000);
  assert rows[0].principal == NInt(1000000);
  assert rows[0].closing == NInt(0);
  assert rows == [Row("2027-01-01", 365, NInt(1000000), 1060000,
                      NInt(60000), NInt(1000000), NInt(0), NInt(1000000),
                      NInt(1000000), NInt(0))];
}
lemma ExampleOperatingPlugAndDiff()
{
  var pays := [Pay("2027-01-01", 1060000)];
  var rates := [RatePair(365, "0.06")];
  reveal BuildScheduleSpec, DiffRowsSpec, ClosingFor, DayDiff, DayNumber,
    IsDateFormat, IsDigit, DigitVal, TwoDigits, YearOf, RateFor,
    RateTextX, ParseDecimalText, ParseUnsigned, ScanDigits, Pow10Int,
    RatOfParsed, XAdd, XSub, XNeg, XMul, XInt, NToX, XRoundN, XToN, NAdd, NSub, RoundRat,
    NAbsGtInt, AbsInt, MaxFloatInt;
  Pow10Small();
  MaxFloatIntBig();
  assert RoundRat(1060000 * 365, 365) == 1060000;
  assert NSub(NInt(1060000), NInt(60000)) == NInt(1000000);
  assert NSub(NInt(1000000), NInt(1000000)) == NInt(0);
  var rows := BuildScheduleSpec(pays, "2026-01-01", rates, NInt(1000000),
                                NInt(1000000), 365, false, 1060000,
                                NInt(0), NInt(1000000));
  assert rows == [Row("2027-01-01", 365, NInt(1000000), 1060000,
                      NInt(60000), NInt(1000000), NInt(0), NInt(1000000),
                      NInt(1000000), NInt(0))];
  // Operating plug: period cost 1060000 minus interest 60000.
  assert rows[0].rou_amort == NInt(1000000);
  assert rows[0].rou_closing == NInt(0);
  assert ClosingFor(rows, "2027-01-01", ONNull) == ONVal(NInt(0));
  assert NSub(NInt(500), NInt(0)) == NInt(500);
  assert NAbsGtInt(NInt(500), 100);
  var d := DiffRowsSpec([Prep("2027-01-01", 500)], rows, 100);
  assert d.unmatched == 0;
  assert d.mismatches ==
    [Mismatch("2027-01-01", "liability_balance_out_of_tolerance", 500,
              ONVal(NInt(0)), ONVal(NInt(500)))];
  assert ClosingFor(rows, "2028-01-01", ONNull) == ONNull;
  var d2 := DiffRowsSpec([Prep("2028-01-01", 0)], rows, 0);
  assert d2.unmatched == 1;
}
