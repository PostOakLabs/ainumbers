// Target: art-429-var-backtest-traffic-light
// Model of compute(pp).output_payload. The input is pp.observations tagged as J;
// every test, default and JavaScript Number() coercion is made here.
// Known difference: a backtest shorter than 250 days still uses the 250-day zone
// limits, so it can show green where the Basel method gives amber (4 exceptions
// in 50 days) and yellow where it gives red. The code is modelled as it is.

// Long text, exported by name only so that no proof carries the literals.
module Text {
  export provides RULE_STATUS, CONSTANTS_VERSION, SOURCE, DISAMBIGUATION
  const RULE_STATUS: seq<char> := "final"
  const CONSTANTS_VERSION: seq<char> := "BASEL-VAR-BACKTEST-TRAFFIC-LIGHT-2026-07-23-V1"
  const SOURCE: seq<char> := "Basel Committee on Banking Supervision, Amendment to the Capital Accord to Incorporate Market Risks (Jan 1996), Part V, \"The Basel Committee's backtesting framework\" -- 250 trading-day rolling window comparing actual daily P&L against the 99% 1-day VaR estimate; green (0-4 exceptions, multiplier 3.00), yellow (5-9 exceptions, stepped multiplier 3.40-3.85), red (10+ exceptions, multiplier 4.00 floor). Retained under BCBS d457 \"Minimum capital requirements for market risk\" (Jan 2019) internal-models-approach backtesting provisions."
  const DISAMBIGUATION: seq<char> := "compute_var_backtest_traffic_light performs ONLY the Basel traffic-light exception count + zone + multiplier lookup over a supplied <=250-trading-day P&L/VaR series. It does NOT compute VaR itself, does NOT apply the multiplier to a capital charge (RWA/capital math is left to the bank's market-risk capital engine), and is not a hypothetical-vs-actual P&L attribution tool."
}
import opened Text

const WINDOW: int := 250
// 2^52 and 2^53, the bounds of a double's significand.
const TWO52: int := 4503599627370496
const TWO53: int := 9007199254740992

datatype Zone = Green | Yellow | Red

// JNum carries the exact value of a finite number. JHost is a value JSON cannot
// express (function, class instance): out of domain.
datatype J =
  | JUndef
  | JNull
  | JBool(b: bool)
  | JNum(x: real)
  | JNonFinite
  | JStr(s: string)
  | JArr(items: seq<J>)
  | JObj(pnl: J, var_estimate: J)
  | JHost

datatype Dec = Dec(neg: bool, n: int, d: int)

datatype Out = Out(
  window_days: int,
  full_window: bool,
  truncated: bool,
  exception_count: int,
  exception_indices: seq<int>,
  zone: Zone,
  multiplier: real,
  rule_status: seq<char>,
  constants_version: seq<char>,
  source: seq<char>,
  disambiguation: seq<char>,
  out_of_domain: bool
)

// ---- String.prototype.trim set and StringToNumber ----

predicate isSpace(c: char)
{
  var k := c as int;
  (9 <= k <= 13) || k == 32 || k == 160 || k == 5760 || (8192 <= k <= 8202) ||
  k == 8232 || k == 8233 || k == 8239 || k == 8287 || k == 12288 || k == 65279
}

function trimL(s: string): string
{
  if |s| > 0 && isSpace(s[0]) then trimL(s[1..]) else s
}

function trimR(s: string): string
{
  if |s| > 0 && isSpace(s[|s| - 1]) then trimR(s[..|s| - 1]) else s
}

function digit(c: char): int
{
  if '0' <= c <= '9' then c as int - '0' as int
  else if 'a' <= c <= 'f' then c as int - 'a' as int + 10
  else if 'A' <= c <= 'F' then c as int - 'A' as int + 10
  else 99
}

predicate digits(s: string, r: int)
{
  forall i :: 0 <= i < |s| ==> 0 <= digit(s[i]) < r
}

function val(s: string, r: int): int
  requires 0 <= r && digits(s, r)
  ensures val(s, r) >= 0
{
  if s == [] then 0 else val(s[..|s| - 1], r) * r + digit(s[|s| - 1])
}

function find(s: string, a: char, b: char): int
  ensures 0 <= find(s, a, b) <= |s|
{
  if s == [] || s[0] == a || s[0] == b then 0 else 1 + find(s[1..], a, b)
}

function pow(b: int, e: nat): int
  requires b >= 1
  ensures pow(b, e) >= 1
{
  if e == 0 then 1 else b * pow(b, e - 1)
}

function radixOf(c: char): int
{
  if c == 'x' || c == 'X' then 16
  else if c == 'o' || c == 'O' then 8
  else if c == 'b' || c == 'B' then 2
  else 0
}

// The exact value of a numeric string as n / d; anything else is 0 (NaN and
// Infinity both end as 0 in the kernel). len bounds the underflow test.
function parseDecimal(u: string, neg: bool, len: nat): Dec
  ensures parseDecimal(u, neg, len).n >= 0 && parseDecimal(u, neg, len).d >= 1
{
  var ei := find(u, 'e', 'E');
  var mant := u[..ei];
  var pi := find(mant, '.', '.');
  var ip := mant[..pi];
  var fp := if pi < |mant| then mant[pi + 1..] else [];
  var tail := if ei < |u| then u[ei + 1..] else "0";
  var eneg := |tail| > 0 && tail[0] == '-';
  var ed := if |tail| > 0 && (tail[0] == '-' || tail[0] == '+') then tail[1..] else tail;
  if |ip + fp| == 0 || |ed| == 0 || !digits(ip + fp, 10) || !digits(ed, 10) then Dec(false, 0, 1)
  else
    var m := val(ip + fp, 10);
    var e := (if eneg then -val(ed, 10) else val(ed, 10)) - |fp|;
    if m == 0 || e > 400 || e < -400 - len then Dec(false, 0, 1)
    else if e >= 0 then Dec(neg, m * pow(10, e), 1)
    else Dec(neg, m, pow(10, -e))
}

function parse(s: string): Dec
  ensures parse(s).n >= 0 && parse(s).d >= 1
{
  var t := trimR(trimL(s));
  if |t| > 2 && t[0] == '0' && radixOf(t[1]) > 0 then
    if digits(t[2..], radixOf(t[1])) then Dec(false, val(t[2..], radixOf(t[1])), 1) else Dec(false, 0, 1)
  else if |t| > 0 && (t[0] == '-' || t[0] == '+') then parseDecimal(t[1..], t[0] == '-', |s|)
  else parseDecimal(t, false, |s|)
}

// ---- Round n / d to the nearest double, ties to even; overflow gives 0 ----

function scaleDown(n: int, d: int, k: nat): (int, nat)
  decreases 1074 - k
{
  if k < 1074 && n < TWO52 * d then scaleDown(2 * n, d, k + 1) else (n, k)
}

function scaleUp(n: int, d: int, k: nat): (int, nat)
  requires d >= 1
  ensures scaleUp(n, d, k).0 >= 1
  decreases n - d
{
  if n >= TWO53 * d then scaleUp(n, 2 * d, k + 1) else (d, k)
}

function halfEven(n: int, d: int): int
  requires d >= 1
{
  var q := n / d;
  var r := n % d;
  if 2 * r > d || (2 * r == d && q % 2 == 1) then q + 1 else q
}

function toDouble(n: int, d: int): real
  requires n >= 0 && d >= 1
{
  if n == 0 then 0.0
  else if d == 1 && n <= TWO53 then n as real
  else if n >= TWO53 * d then
    var up := scaleUp(n, d, 0);
    var q := halfEven(n, up.0);
    if up.1 > 971 || (up.1 == 971 && q >= TWO53) then 0.0 else (q * pow(2, up.1)) as real
  else
    var dn := scaleDown(n, d, 0);
    halfEven(dn.0, d) as real / pow(2, dn.1) as real
}

function strNum(s: string): real
{
  var p := parse(s);
  if p.neg then -toDouble(p.n, p.d) else toDouble(p.n, p.d)
}

// g(v): Number(v) when finite, else 0. A one-item array stringifies to its item.
function numberOf(v: J): real
{
  match v
  case JBool(b) => if b then 1.0 else 0.0
  case JNum(x) => x
  case JStr(s) => strNum(s)
  case JArr(a) => if |a| == 1 && !a[0].JBool? then numberOf(a[0]) else 0.0
  case _ => 0.0
}

predicate hasHost(v: J)
{
  match v
  case JHost => true
  case JArr(a) => exists i | 0 <= i < |a| :: hasHost(a[i])
  case JObj(p, q) => hasHost(p) || hasHost(q)
  case _ => false
}

// ---- The kernel ----

function itemsOf(input: J): seq<J>
{
  if input.JArr? then input.items else []
}

function pnlOf(e: J): J
{
  if e.JObj? then e.pnl else JUndef
}

function varOf(e: J): J
{
  if e.JObj? then e.var_estimate else JUndef
}

function absR(x: real): real
{
  if x < 0.0 then -x else x
}

function isException(o: J): bool
{
  numberOf(pnlOf(o)) < -absR(numberOf(varOf(o)))
}

// The loss test stated without absR: below the estimate and below its negation.
predicate breach(e: J)
{
  var p := numberOf(pnlOf(e));
  var v := numberOf(varOf(e));
  p < v && p < -v
}

function zoneFor(c: int): Zone
{
  if c >= 10 then Red else (if c >= 5 then Yellow else Green)
}

function multiplierFor(c: int): real
{
  if c >= 10 then 4.0
  else if c == 5 then 3.4
  else if c == 6 then 3.5
  else if c == 7 then 3.65
  else if c == 8 then 3.75
  else if c == 9 then 3.85
  else 3.0
}

function indicesFrom(obs: seq<J>, i: int): seq<int>
  requires 0 <= i <= |obs|
  decreases |obs| - i
{
  if i == |obs| then []
  else if isException(obs[i]) then [i] + indicesFrom(obs, i + 1)
  else indicesFrom(obs, i + 1)
}

function allIndices(obs: seq<J>): seq<int>
{
  indicesFrom(obs, 0)
}

function windowOf(all: seq<J>): seq<J>
{
  if |all| > WINDOW then all[|all| - WINDOW..] else all
}

function truncatedOf(all: seq<J>): bool
{
  |all| > WINDOW
}

function exceptionIndicesFor(all: seq<J>): seq<int>
{
  allIndices(windowOf(all))
}

function zoneForAll(all: seq<J>): Zone
{
  zoneFor(|exceptionIndicesFor(all)|)
}

function multiplierForAll(all: seq<J>): real
{
  multiplierFor(|exceptionIndicesFor(all)|)
}

lemma IndicesFacts(obs: seq<J>, i: int)
  requires 0 <= i <= |obs|
  ensures forall a :: 0 <= a < |indicesFrom(obs, i)| ==> i <= indicesFrom(obs, i)[a] < |obs|
  ensures forall a, b :: 0 <= a < b < |indicesFrom(obs, i)| ==> indicesFrom(obs, i)[a] < indicesFrom(obs, i)[b]
  ensures forall k :: i <= k < |obs| ==> (k in indicesFrom(obs, i) <==> isException(obs[k]))
  decreases |obs| - i
{
  if i < |obs| {
    IndicesFacts(obs, i + 1);
  }
}

lemma ZoneRedFacts(c: int)
  ensures (zoneFor(c) == Red) == (c >= 10)
{
  if c >= 10 {
  } else if c >= 5 {
  } else {
  }
}

lemma ZoneGreenFacts(c: int)
  ensures (zoneFor(c) == Green) == (c < 5)
{
  if c >= 10 {
  } else if c >= 5 {
  } else {
  }
}

lemma MultiplierRed(c: int)
  requires zoneFor(c) == Red
  ensures multiplierFor(c) == 4.0
{
  ZoneRedFacts(c);
  if c >= 10 {
  } else {
  }
}

lemma MultiplierGreen(c: int)
  requires zoneFor(c) == Green
  ensures multiplierFor(c) == 3.0
{
  ZoneGreenFacts(c);
  if c < 5 {
  } else {
  }
}

lemma MultiplierYellow(c: int)
  requires zoneFor(c) == Yellow
  ensures 3.4 <= multiplierFor(c) && multiplierFor(c) <= 3.85
{
  ZoneRedFacts(c);
  ZoneGreenFacts(c);
  if c == 5 {
  } else if c == 6 {
  } else if c == 7 {
  } else if c == 8 {
  } else if c == 9 {
  } else {
  }
}

lemma LookupFacts()
  ensures zoneFor(0) == Green
  ensures multiplierFor(0) == 3.0
  ensures zoneFor(7) == Yellow
  ensures multiplierFor(7) == 3.65
  ensures zoneFor(10) == Red
  ensures multiplierFor(10) == 4.0
{
}

method TwinCompute(input: J) returns (o: Out)
  // SPEC S1
  ensures o.window_days == |windowOf(itemsOf(input))|
  // SPEC S2
  ensures o.full_window == (|windowOf(itemsOf(input))| == WINDOW)
  // SPEC S3
  ensures o.truncated == truncatedOf(itemsOf(input))
  // SPEC S4
  ensures o.exception_count == |exceptionIndicesFor(itemsOf(input))|
  // SPEC S5
  ensures o.exception_indices == exceptionIndicesFor(itemsOf(input))
  // SPEC S6
  ensures o.exception_count == |o.exception_indices|
  // SPEC S7
  ensures o.zone == zoneForAll(itemsOf(input))
  // SPEC S8
  ensures o.multiplier == multiplierForAll(itemsOf(input))
  // SPEC S9
  ensures (o.zone == Red) ==> o.multiplier == 4.0
  // SPEC S10
  ensures (o.zone == Green) ==> o.multiplier == 3.0
  // SPEC S11
  ensures (o.zone == Yellow) ==> (3.4 <= o.multiplier && o.multiplier <= 3.85)
  // SPEC S12
  ensures (o.zone == Red) == (o.exception_count >= 10)
  // SPEC S13
  ensures (o.zone == Green) == (o.exception_count < 5)
  // SPEC S14
  ensures o.rule_status == RULE_STATUS
  // SPEC S15
  ensures o.constants_version == CONSTANTS_VERSION
  // SPEC S16
  ensures o.source == SOURCE
  // SPEC S17
  ensures o.disambiguation == DISAMBIGUATION
  // SPEC I1: indices point into the window, in increasing order
  ensures forall a :: 0 <= a < |o.exception_indices| ==> 0 <= o.exception_indices[a] < o.window_days
  ensures forall a, b :: 0 <= a < b < |o.exception_indices| ==> o.exception_indices[a] < o.exception_indices[b]
  // SPEC I2: the window is the tail of the input, and index k is listed exactly when that day breaches
  ensures 0 <= o.window_days <= |itemsOf(input)| && o.window_days <= 250
  ensures forall k {:trigger k in o.exception_indices} :: 0 <= k < o.window_days ==> (k in o.exception_indices <==> breach(itemsOf(input)[|itemsOf(input)| - o.window_days + k]))
  // SPEC I3
  ensures o.out_of_domain == hasHost(input)
{
  var all := itemsOf(input);
  var w := windowOf(all);
  var idx := allIndices(w);
  IndicesFacts(w, 0);
  var c: int := |idx|;
  ZoneRedFacts(c);
  ZoneGreenFacts(c);
  var z := zoneFor(c);
  if z == Red {
    MultiplierRed(c);
  } else if z == Green {
    MultiplierGreen(c);
  } else {
    MultiplierYellow(c);
  }
  o := Out(|w|, |w| == WINDOW, truncatedOf(all), c, idx, z, multiplierFor(c),
    RULE_STATUS, CONSTANTS_VERSION, SOURCE, DISAMBIGUATION, hasHost(input));
}

method TwinComputeFull(input: J) returns (o: Out)
{
  o := TwinCompute(input);
}

method AssertSpec(input: J)
{
  var o := TwinCompute(input);
  var all := itemsOf(input);
  assert o.window_days == |windowOf(all)|;
  assert o.full_window == (|windowOf(all)| == WINDOW);
  assert o.truncated == truncatedOf(all);
  assert o.exception_count == |exceptionIndicesFor(all)|;
  assert o.exception_indices == exceptionIndicesFor(all);
  assert o.exception_count == |o.exception_indices|;
  assert o.zone == zoneForAll(all);
  assert o.multiplier == multiplierForAll(all);
  assert (o.zone == Red) ==> o.multiplier == 4.0;
  assert (o.zone == Green) ==> o.multiplier == 3.0;
  assert (o.zone == Yellow) ==> (3.4 <= o.multiplier && o.multiplier <= 3.85);
  assert (o.zone == Red) == (o.exception_count >= 10);
  assert (o.zone == Green) == (o.exception_count < 5);
  assert o.rule_status == RULE_STATUS;
  assert o.constants_version == CONSTANTS_VERSION;
  assert o.source == SOURCE;
  assert o.disambiguation == DISAMBIGUATION;
  assert forall a :: 0 <= a < |o.exception_indices| ==> 0 <= o.exception_indices[a] < o.window_days;
  assert forall a, b :: 0 <= a < b < |o.exception_indices| ==> o.exception_indices[a] < o.exception_indices[b];
  assert 0 <= o.window_days <= |all| && o.window_days <= 250;
  assert forall k {:trigger k in o.exception_indices} :: 0 <= k < o.window_days ==> (k in o.exception_indices <==> breach(all[|all| - o.window_days + k]));
  assert o.out_of_domain == hasHost(input);
}

function LitObs(): seq<J>
{
  [
    JObj(JNum(20000.0), JNum(100000.0)),
    JObj(JNum(-150000.0), JNum(100000.0)),
    JObj(JNum(20000.0), JNum(100000.0))
  ]
}

lemma LitWindow()
  ensures windowOf(LitObs()) == LitObs()
{
}

lemma LitIndices()
  ensures allIndices(LitObs()) == [1]
{
}

// Witnesses for the Number() coercion.
lemma LitKinds()
  ensures numberOf(JBool(true)) == 1.0
  ensures numberOf(JArr([JBool(true)])) == 0.0
  ensures numberOf(JArr([JNum(7.0)])) == 7.0
  ensures numberOf(JArr([JNum(7.0), JNum(7.0)])) == 0.0
{
}

lemma LitTrim()
  ensures trimL(" 7") == "7" && trimR("7 ") == "7"
{
}

lemma LitHex()
  ensures parse("0x1F") == Dec(false, 31, 1)
  ensures parse("0b2") == Dec(false, 0, 1)
{
  assert trimR(trimL("0x1F")) == "0x1F" && trimR(trimL("0b2")) == "0b2";
  assert "0x1F"[2..] == "1F" && "1F"[..1] == "1" && "1"[..0] == "";
  assert val("1", 16) == 1;
  assert "0b2"[2..] == "2" && digit("2"[0]) == 2;
}

lemma LitDecimal()
  ensures parseDecimal("1.5e2", true, 6) == Dec(true, 150, 1)
  ensures parseDecimal("25e-1", false, 6) == Dec(false, 25, 10)
{
  assert find("1.5e2", 'e', 'E') == 3 && "1.5e2"[..3] == "1.5" && "1.5e2"[4..] == "2";
  assert find("1.5", '.', '.') == 1 && "1.5"[..1] == "1" && "1.5"[2..] == "5" && "1" + "5" == "15";
  assert "15"[..1] == "1" && "1"[..0] == "" && val("1", 10) == 1 && val("15", 10) == 15;
  assert "2"[..0] == "" && val("2", 10) == 2 && pow(10, 1) == 10;
  assert find("25e-1", 'e', 'E') == 2 && "25e-1"[..2] == "25" && "25e-1"[3..] == "-1" && "-1"[1..] == "1";
  assert find("25", '.', '.') == 2 && "25"[..2] == "25" && "25" + [] == "25";
  assert "25"[..1] == "2" && val("2", 10) == 2 && val("25", 10) == 25;
}

lemma LitSign()
  ensures parse(" -7") == Dec(true, 7, 1)
{
  assert trimL(" -7") == "-7" && trimR("-7") == "-7" && "-7"[1..] == "7";
  assert find("7", 'e', 'E') == 1 && "7"[..1] == "7" && find("7", '.', '.') == 1 && "7" + [] == "7";
  assert "7"[..0] == "" && val("7", 10) == 7;
}

lemma LitTie()
  ensures toDouble(9007199254740993, 1) == 9007199254740992.0
{
}

lemma LitChars()
  ensures isSpace('\t') && isSpace('\r') && isSpace(' ') && !isSpace('0')
  ensures digit('9') == 9 && digit('a') == 10 && digit('F') == 15 && digit('g') == 99
  ensures radixOf('x') == 16 && radixOf('O') == 8 && radixOf('b') == 2 && radixOf('.') == 0
{
}

lemma LitHalfEven()
  ensures halfEven(5, 2) == 2 && halfEven(7, 2) == 4 && halfEven(9, 4) == 2 && halfEven(11, 4) == 3
{
}

lemma LitString()
  ensures numberOf(JStr(" -7")) == -7.0
  ensures numberOf(JArr([JStr(" -7")])) == -7.0
{
  LitSign();
}

lemma LitHost()
  ensures hasHost(JArr([JObj(JUndef, JHost)]))
  ensures !hasHost(JObj(JUndef, JNull))
{
  var a := [JObj(JUndef, JHost)];
  assert hasHost(a[0]);
}

method WitnessGreen()
{
  var a := TwinCompute(JArr(LitObs()));
  LitWindow();
  LitIndices();
  assert a.window_days == 3;
  assert !a.truncated;
  assert a.exception_count == 1;
  assert a.exception_indices == [1];
  assert a.zone == Green;
  assert a.multiplier == 3.0;
}
