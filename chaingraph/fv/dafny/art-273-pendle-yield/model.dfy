// Text is a sequence of UTF-16 code units. A JSON number carries its exact value and the text JavaScript prints for it.
type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
// Output values, converted to JavaScript by the driver.
datatype O = ONull | OBool(b: bool) | OInt(i: int) | OReal(r: real) | OStr(s: str) | OArr(a: seq<O>) | OObj(o: seq<(str, O)>)

function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
function Prop(v: Opt, k: str): Opt { if v.Some? && v.v.JObj? then Find(v.v.o, k) else None }
predicate Truthy(v: Opt) {
  v.Some? && match v.v {
    case JNull => false
    case JBool(b) => b
    case JNum(r, _) => r != 0.0
    case JStr(s) => |s| != 0
    case JArr(_) => true
    case JObj(_) => true
  }
}
// String(x) throws a TypeError for an object with its own "toString" member, also inside an array.
predicate Throws(v: J) {
  match v
  case JObj(o) => Find(o, U("toString")).Some?
  case JArr(a) => exists i | 0 <= i < |a| :: Throws(a[i])
  case _ => false
}
function Join(parts: seq<str>, sep: str): str {
  if |parts| == 0 then [] else if |parts| == 1 then parts[0] else parts[0] + sep + Join(parts[1..], sep)
}
function ToStr(v: J): str {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JStr(s) => s
  case JArr(a) => Join(seq(|a|, i requires 0 <= i < |a| => if a[i].JNull? then [] else ToStr(a[i])), U(","))
  case JObj(_) => U("[object Object]")
}
// String.prototype.trim: white space and line terminators.
predicate Space(c: int) {
  9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}
function TrimL(s: str): str { if |s| > 0 && Space(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: str): str { if |s| > 0 && Space(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: str): str { TrimR(TrimL(s)) }
function NatStr(n: nat): str decreases n { if n < 10 then [48 + n] else NatStr(n / 10) + [48 + n % 10] }
function IntStr(n: int): str { if n < 0 then [45] + NatStr(-n) else NatStr(n) }
function MapO<T>(f: T -> O, s: seq<T>): seq<O> { seq(|s|, i requires 0 <= i < |s| => f(s[i])) }

// ---- art-273 compute(), without pt_implied_fixed_yield_pct and the NEGATIVE_IMPLIED_YIELD flag ----

datatype NumR = NotFinite | Finite(r: real)
// Number(x) throws for an object with its own "toString" member, also inside an array.
// safeNum(v, def). num is Number() on a string, a parameter.
function SafeNum(v: Opt, def: real, num: str -> NumR): real {
  if v.None? then def
  else match v.v
    case JNull => 0.0
    case JBool(b) => if b then 1.0 else 0.0
    case JNum(r, _) => r
    case JStr(s) => if num(s).Finite? then num(s).r else def
    case JArr(_) => if num(ToStr(v.v)).Finite? then num(ToStr(v.v)).r else def
    case JObj(_) => def
}
function Max(a: real, b: real): real { if a > b then a else b }
function Min(a: real, b: real): real { if a < b then a else b }
function Round(x: real): real { (x + 0.5).Floor as real }
opaque function R6(v: real): real { Round(v * 1000000.0) / 1000000.0 }
opaque function R4(v: real): real { Round(v * 10000.0) / 10000.0 }
opaque function R2(v: real): real { Round(v * 100.0) / 100.0 }

// The two products the tool forms, named so the solver can treat them as single terms.
opaque function Prod(a: real, b: real): real { a * b }
opaque function Gross(units: real, apy: real, years: real): real { units * apy / 100.0 * years }
datatype In = In(pt: real, yt: real, days: real, apy: real, invest: real)
function Params(pp: Opt): Opt { if Truthy(pp) then pp else Some(JObj([])) }
predicate NumThrows(v: Opt) { v.Some? && Throws(v.v) }
predicate AnyThrows(pp: Opt) {
  var p := Params(pp);
  NumThrows(Prop(p, U("pt_price"))) || NumThrows(Prop(p, U("yt_price"))) || NumThrows(Prop(p, U("days_to_maturity")))
  || NumThrows(Prop(p, U("underlying_apy_pct"))) || NumThrows(Prop(p, U("investment_usd")))
}
function Read(pp: Opt, num: str -> NumR): In {
  var p := Params(pp);
  var pt := Max(0.000001, Min(0.999999, SafeNum(Prop(p, U("pt_price")), 0.94, num)));
  In(pt, Max(0.000001, SafeNum(Prop(p, U("yt_price")), 1.0 - pt, num)), Max(1.0, SafeNum(Prop(p, U("days_to_maturity")), 180.0, num)),
     Max(0.0, SafeNum(Prop(p, U("underlying_apy_pct")), 12.0, num)), Max(0.0, SafeNum(Prop(p, U("investment_usd")), 10000.0, num)))
}
predicate Valid(i: In) { 0.000001 <= i.pt <= 0.999999 && i.yt >= 0.000001 && i.days >= 1.0 && i.apy >= 0.0 && i.invest >= 0.0 }
datatype Core = Core(input: In, sum: real, holds: bool, years: real, discount: real, ret: real, apr: real, leverage: real, levered: real,
  breakEven: real, profitable: bool, margin: real, ptUnits: real, ptProfit: real, ytUnits: real, payout: real, net: real, flags: seq<str>)
function Flags(holds: bool, leverage: real, profitable: bool, days: real): seq<str> {
  (if !holds then [U("PT_YT_INVARIANT_VIOLATED")] else []) + (if leverage > 50.0 then [U("EXTREME_YT_LEVERAGE")] else [])
  + (if !profitable then [U("YT_BELOW_BREAK_EVEN")] else []) + (if days < 7.0 then [U("SHORT_MATURITY")] else [])
}
function Calc(i: In): Core requires Valid(i) {
  var sum := R6(i.pt + i.yt);
  var d := sum - 1.0;
  var holds := (if d < 0.0 then -d else d) < 0.005;
  var years := i.days / 365.0;
  assert years > 0.0;
  var leverage := R4(1.0 / i.yt);
  var breakEven := R4(i.yt / years * 100.0);
  var profitable := i.apy >= breakEven;
  var ret := R4((1.0 / i.pt - 1.0) * 100.0);
  var ptUnits := if i.invest > 0.0 then R4(i.invest / i.pt) else 0.0;
  var ytUnits := if i.invest > 0.0 then R4(i.invest / i.yt) else 0.0;
  var payout := R2(Gross(ytUnits, i.apy, years));
  Core(i, sum, holds, years, R4((1.0 - i.pt) * 100.0), ret, R4(ret / years), leverage, R4(Prod(i.apy, leverage)), breakEven, profitable, R4(i.apy - breakEven),
    ptUnits, R2(ptUnits - i.invest), ytUnits, payout, R2(payout - i.invest), Flags(holds, leverage, profitable, i.days))
}
datatype Out = Threw | Result(c: Core)

// ---- Specification ----

lemma ReadValid(pp: Opt, num: str -> NumR)
  ensures Valid(Read(pp, num))
{ }
// A rounded figure is within half a unit of the last place.
predicate Near(rounded: real, exact: real, unit: real) { exact - unit / 2.0 <= rounded <= exact + unit / 2.0 }
lemma RoundNear(x: real)
  ensures Near(R6(x), x, 0.000001) && Near(R4(x), x, 0.0001) && Near(R2(x), x, 0.01)
{
  reveal R6(), R4(), R2();
}
lemma PriceProps(i: In)
  requires Valid(i)
  ensures Near(Calc(i).sum, i.pt + i.yt, 0.000001)
  ensures Calc(i).holds <==> 0.995 < Calc(i).sum < 1.005
  ensures Calc(i).years * 365.0 == i.days && Calc(i).years > 0.0
  ensures Near(Calc(i).discount, (1.0 - i.pt) * 100.0, 0.0001) && Near(Calc(i).ret, (1.0 / i.pt - 1.0) * 100.0, 0.0001)
  ensures Near(Calc(i).leverage, 1.0 / i.yt, 0.0001)
{
  RoundNear(i.pt + i.yt); RoundNear((1.0 - i.pt) * 100.0); RoundNear((1.0 / i.pt - 1.0) * 100.0); RoundNear(1.0 / i.yt);
}
lemma YieldProps(i: In)
  requires Valid(i)
  ensures Near(Calc(i).breakEven, i.yt / Calc(i).years * 100.0, 0.0001)
  ensures Calc(i).profitable <==> i.apy >= Calc(i).breakEven
  ensures Near(Calc(i).levered, i.apy * Calc(i).leverage, 0.0001) && Near(Calc(i).margin, i.apy - Calc(i).breakEven, 0.0001)
  ensures Near(Calc(i).apr, Calc(i).ret / Calc(i).years, 0.0001)
{
  var c := Calc(i);
  var x := Prod(i.apy, c.leverage);
  var y := c.ret / c.years;
  var z := i.yt / c.years * 100.0;
  assert c.levered == R4(x);
  assert c.margin == R4(i.apy - c.breakEven);
  assert c.apr == R4(y);
  assert c.breakEven == R4(z);
  assert x == i.apy * c.leverage by { reveal Prod(); }
  RoundNear(z); RoundNear(x); RoundNear(i.apy - c.breakEven); RoundNear(y);
}
lemma NotionalProps(i: In)
  requires Valid(i)
  ensures i.invest == 0.0 ==> Calc(i).ptUnits == 0.0 && Calc(i).ytUnits == 0.0
  ensures i.invest > 0.0 ==> Near(Calc(i).ptUnits, i.invest / i.pt, 0.0001) && Near(Calc(i).ytUnits, i.invest / i.yt, 0.0001)
  ensures Near(Calc(i).ptProfit, Calc(i).ptUnits - i.invest, 0.01)
  ensures Near(Calc(i).payout, Calc(i).ytUnits * i.apy / 100.0 * Calc(i).years, 0.01)
  ensures Near(Calc(i).net, Calc(i).payout - i.invest, 0.01)
{
  var c := Calc(i);
  var units := if i.invest > 0.0 then R4(i.invest / i.pt) else 0.0;
  var yunits := if i.invest > 0.0 then R4(i.invest / i.yt) else 0.0;
  assert c.ptUnits == units && c.ytUnits == yunits;
  var profit := c.ptUnits - i.invest;
  var gross := Gross(c.ytUnits, i.apy, c.years);
  assert gross == c.ytUnits * i.apy / 100.0 * c.years by { reveal Gross(); }
  var after := c.payout - i.invest;
  assert c.ptProfit == R2(profit);
  assert c.payout == R2(gross);
  assert c.net == R2(after);
  RoundNear(i.invest / i.pt); RoundNear(i.invest / i.yt); RoundNear(profit); RoundNear(gross); RoundNear(after);
}
lemma FlagProps(i: In)
  requires Valid(i)
  ensures U("PT_YT_INVARIANT_VIOLATED") in Calc(i).flags <==> !Calc(i).holds
  ensures U("EXTREME_YT_LEVERAGE") in Calc(i).flags <==> Calc(i).leverage > 50.0
  ensures U("YT_BELOW_BREAK_EVEN") in Calc(i).flags <==> !Calc(i).profitable
  ensures U("SHORT_MATURITY") in Calc(i).flags <==> i.days < 7.0
{
  assert |U("PT_YT_INVARIANT_VIOLATED")| == 24 && |U("EXTREME_YT_LEVERAGE")| == 19 && |U("YT_BELOW_BREAK_EVEN")| == 19 && |U("SHORT_MATURITY")| == 14;
  assert U("EXTREME_YT_LEVERAGE")[0] == 69 && U("YT_BELOW_BREAK_EVEN")[0] == 89;
}

method TwinCompute(pp: Opt, num: str -> NumR) returns (o: Out)
  ensures o.Threw? <==> AnyThrows(pp)
  ensures o.Result? ==> o.c.input == Read(pp, num) && Valid(o.c.input)
  ensures o.Result? ==> Near(o.c.sum, o.c.input.pt + o.c.input.yt, 0.000001) && (o.c.holds <==> 0.995 < o.c.sum < 1.005)
  ensures o.Result? ==> o.c.years * 365.0 == o.c.input.days && o.c.years > 0.0
  ensures o.Result? ==> Near(o.c.discount, (1.0 - o.c.input.pt) * 100.0, 0.0001) && Near(o.c.ret, (1.0 / o.c.input.pt - 1.0) * 100.0, 0.0001)
  ensures o.Result? ==> Near(o.c.leverage, 1.0 / o.c.input.yt, 0.0001) && Near(o.c.levered, o.c.input.apy * o.c.leverage, 0.0001)
  ensures o.Result? ==> Near(o.c.breakEven, o.c.input.yt / o.c.years * 100.0, 0.0001) && (o.c.profitable <==> o.c.input.apy >= o.c.breakEven)
  ensures o.Result? ==> Near(o.c.margin, o.c.input.apy - o.c.breakEven, 0.0001) && Near(o.c.apr, o.c.ret / o.c.years, 0.0001)
  ensures o.Result? && o.c.input.invest == 0.0 ==> o.c.ptUnits == 0.0 && o.c.ytUnits == 0.0
  ensures o.Result? && o.c.input.invest > 0.0 ==> Near(o.c.ptUnits, o.c.input.invest / o.c.input.pt, 0.0001) && Near(o.c.ytUnits, o.c.input.invest / o.c.input.yt, 0.0001)
  ensures o.Result? ==> Near(o.c.ptProfit, o.c.ptUnits - o.c.input.invest, 0.01) && Near(o.c.payout, o.c.ytUnits * o.c.input.apy / 100.0 * o.c.years, 0.01) && Near(o.c.net, o.c.payout - o.c.input.invest, 0.01)
  ensures o.Result? ==> (U("PT_YT_INVARIANT_VIOLATED") in o.c.flags <==> !o.c.holds) && (U("EXTREME_YT_LEVERAGE") in o.c.flags <==> o.c.leverage > 50.0)
  ensures o.Result? ==> (U("YT_BELOW_BREAK_EVEN") in o.c.flags <==> !o.c.profitable) && (U("SHORT_MATURITY") in o.c.flags <==> o.c.input.days < 7.0)
{
  if AnyThrows(pp) { return Threw; }
  var i := Read(pp, num);
  ReadValid(pp, num);
  PriceProps(i); YieldProps(i); NotionalProps(i); FlagProps(i);
  o := Result(Calc(i));
}

// ---- Rendering to the tool's output shape ----

function F(k: string, v: O): (str, O) { (U(k), v) }
function Render(c: Core): O {
  OObj([F("pt_price", OReal(R6(c.input.pt))), F("yt_price", OReal(R6(c.input.yt))), F("pt_yt_sum", OReal(c.sum)), F("invariant_holds", OBool(c.holds)),
    F("days_to_maturity", OReal(R2(c.input.days))), F("years_to_maturity", OReal(R4(c.years))), F("underlying_apy_pct", OReal(R4(c.input.apy))),
    F("pt_discount_pct", OReal(c.discount)), F("pt_return_to_maturity_pct", OReal(c.ret)), F("pt_simple_apr_pct", OReal(c.apr)),
    F("yt_leverage", OReal(c.leverage)), F("yt_levered_apy_pct", OReal(c.levered)), F("yt_break_even_apy_pct", OReal(c.breakEven)),
    F("yt_profitable_at_current", OBool(c.profitable)), F("yt_margin_of_safety_pct", OReal(c.margin)), F("investment_usd", OReal(R2(c.input.invest))),
    F("pt_units_bought", OReal(c.ptUnits)), F("pt_profit_at_maturity_usd", OReal(c.ptProfit)), F("yt_units_bought", OReal(c.ytUnits)),
    F("yt_payout_if_underlying_stable_usd", OReal(c.payout)), F("yt_net_pnl_if_underlying_stable_usd", OReal(c.net)),
    F("compliance_flags", OArr(seq(|c.flags|, i requires 0 <= i < |c.flags| => OStr(c.flags[i]))))])
}
method TwinComputeFull(pp: Opt, num: str -> NumR) returns (threw: bool, o: O) {
  var r := TwinCompute(pp, num);
  threw, o := r.Threw?, ONull;
  if r.Result? { o := Render(r.c); }
}

method AssertSpec(pp: Opt, num: str -> NumR) {
  hide *;
  var o := TwinCompute(pp, num);
  assert o.Threw? <==> AnyThrows(pp);
  assert o.Result? ==> o.c.input == Read(pp, num) && Valid(o.c.input);
  assert o.Result? ==> Near(o.c.sum, o.c.input.pt + o.c.input.yt, 0.000001) && (o.c.holds <==> 0.995 < o.c.sum < 1.005);
  assert o.Result? ==> o.c.years * 365.0 == o.c.input.days && o.c.years > 0.0;
  assert o.Result? ==> Near(o.c.discount, (1.0 - o.c.input.pt) * 100.0, 0.0001) && Near(o.c.ret, (1.0 / o.c.input.pt - 1.0) * 100.0, 0.0001);
  assert o.Result? ==> Near(o.c.leverage, 1.0 / o.c.input.yt, 0.0001) && Near(o.c.levered, o.c.input.apy * o.c.leverage, 0.0001);
  assert o.Result? ==> Near(o.c.breakEven, o.c.input.yt / o.c.years * 100.0, 0.0001) && (o.c.profitable <==> o.c.input.apy >= o.c.breakEven);
  assert o.Result? ==> Near(o.c.margin, o.c.input.apy - o.c.breakEven, 0.0001) && Near(o.c.apr, o.c.ret / o.c.years, 0.0001);
  assert o.Result? && o.c.input.invest == 0.0 ==> o.c.ptUnits == 0.0 && o.c.ytUnits == 0.0;
  assert o.Result? && o.c.input.invest > 0.0 ==> Near(o.c.ptUnits, o.c.input.invest / o.c.input.pt, 0.0001) && Near(o.c.ytUnits, o.c.input.invest / o.c.input.yt, 0.0001);
  assert o.Result? ==> Near(o.c.ptProfit, o.c.ptUnits - o.c.input.invest, 0.01) && Near(o.c.payout, o.c.ytUnits * o.c.input.apy / 100.0 * o.c.years, 0.01) && Near(o.c.net, o.c.payout - o.c.input.invest, 0.01);
  assert o.Result? ==> (U("PT_YT_INVARIANT_VIOLATED") in o.c.flags <==> !o.c.holds) && (U("EXTREME_YT_LEVERAGE") in o.c.flags <==> o.c.leverage > 50.0);
  assert o.Result? ==> (U("YT_BELOW_BREAK_EVEN") in o.c.flags <==> !o.c.profitable) && (U("SHORT_MATURITY") in o.c.flags <==> o.c.input.days < 7.0);
}

// ---- Witnesses ----

lemma WitnessRounding()
  ensures Round(2.5) == 3.0 && Round(-2.5) == -2.0 && R2(1.234) == 1.23 && R4(0.00005) == 0.0001 && R6(1.5) == 1.5
  ensures Flags(true, 50.0, true, 7.0) == []
  ensures forall num: str -> NumR :: SafeNum(None, 180.0, num) == 180.0 && SafeNum(Some(JNull), 180.0, num) == 0.0 && SafeNum(Some(JObj([])), 180.0, num) == 180.0
{
  reveal R6(), R4(), R2();
}
