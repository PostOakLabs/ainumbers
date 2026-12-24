// Target: art-439-y14-capital-worksheet-rollforward. Model of compute(pp).output_payload.
// compliance_flags, buildArtifact and the hash are not modelled.
// JSON values as the driver tags them. Every test on a value is made in this model.
// A number is carried as its JavaScript String() form: exact, and only compared or echoed.
datatype KV = KV(k: string, v: J)
datatype J = JU | JN | JB(b: bool) | JNum(s: string) | JS(s: string) | JA(xs: seq<J>) | JO(kvs: seq<KV>)

function Lookup(kvs: seq<KV>, k: string): J
  decreases |kvs|
{
  if |kvs| == 0 then JU else if kvs[0].k == k then kvs[0].v else Lookup(kvs[1..], k)
}
function Get(v: J, k: string): J { if v.JO? then Lookup(v.kvs, k) else JU }
predicate Nullish(v: J) { v.JU? || v.JN? }
predicate Truthy(v: J)
{
  match v
  case JU => false
  case JN => false
  case JB(b) => b
  case JNum(s) => s != "0"
  case JS(s) => s != ""
  case JA(_) => true
  case JO(_) => true
}
// JavaScript ===: two objects or arrays parsed from JSON are never the same reference.
predicate SEq(a: J, b: J) { !a.JA? && !a.JO? && a == b }
// destructuring default: applies to undefined only
function Def(v: J, d: J): J { if v.JU? then d else v }
// the ?? null operator
function OrNull(v: J): J { if Nullish(v) then JN else v }

// String(v): arrays join their elements (null becomes empty), objects give [object Object],
// and an object with its own toString key (not callable after JSON.parse) throws.
predicate BadString(v: J)
  decreases v
{
  match v
  case JO(kvs) => exists i :: 0 <= i < |kvs| && kvs[i].k == "toString"
  case JA(xs) => exists i :: 0 <= i < |xs| && BadString(xs[i])
  case _ => false
}
function Str(v: J): string
  decreases v, 0
{
  match v
  case JU => "undefined"
  case JN => "null"
  case JB(b) => if b then "true" else "false"
  case JNum(s) => s
  case JS(s) => s
  case JA(xs) => Join(xs)
  case JO(_) => "[object Object]"
}
function Join(xs: seq<J>): string
  decreases xs, 1
{
  if |xs| == 0 then "" else
  var head := if Nullish(xs[0]) then "" else Str(xs[0]);
  if |xs| == 1 then head else head + "," + Join(xs[1..])
}

predicate Ws(c: char)
{
  c == '\t' || c == '\n' || c == '\U{000B}' || c == '\U{000C}' || c == '\r' || c == ' ' || c == '\U{00A0}' || c == '\U{1680}' || ('\U{2000}' <= c <= '\U{200A}') || c == '\U{2028}' || c == '\U{2029}' || c == '\U{202F}' || c == '\U{205F}' || c == '\U{3000}' || c == '\U{FEFF}'
}
function TrimStart(s: string): string
  decreases |s|
{
  if |s| > 0 && Ws(s[0]) then TrimStart(s[1..]) else s
}
function TrimEnd(s: string): string
  decreases |s|
{
  if |s| > 0 && Ws(s[|s| - 1]) then TrimEnd(s[..|s| - 1]) else s
}
function Trim(s: string): string { TrimEnd(TrimStart(s)) }

function Digit(d: int): char requires 0 <= d < 10 { "0123456789"[d] }
function NatStr(n: nat): string
  decreases n
{
  if n < 10 then [Digit(n)] else NatStr(n / 10) + [Digit(n % 10)]
}

function F(k: string, v: J): KV { KV(k, v) }
function IntStr(i: int): string { if i < 0 then "-" + NatStr(0 - i) else NatStr(i) }
function N(i: int): J { JNum(IntStr(i)) }
function T(s: string): J { JS(s) }
function B(b: bool): J { JB(b) }
function Texts(l: seq<string>): J { JA(seq(|l|, i requires 0 <= i < |l| => JS(l[i]))) }

function Digit2(d: int): char { if 0 <= d < 10 then "0123456789"[d] else '?' }
predicate Digits(s: string) { |s| > 0 && forall i :: 0 <= i < |s| ==> '0' <= s[i] <= '9' }
function Nat(s: string): int
  decreases |s|
{
  if |s| == 0 then 0 else Nat(s[..|s| - 1]) * 10 + (if '0' <= s[|s| - 1] <= '9' then s[|s| - 1] as int - '0' as int else 0)
}
function Dot(s: string): int
  decreases |s|
  ensures 0 <= Dot(s) <= |s|
{
  if |s| == 0 || s[0] == '.' then 0 else 1 + Dot(s[1..])
}
function Whole(s: string): string { s[..Dot(s)] }
function Frac(s: string): string { if Dot(s) < |s| then s[Dot(s) + 1..] else "" }
predicate Plain(s: string) { Digits(Whole(s)) && |Whole(s)| <= 12 && (Dot(s) == |s| || (Digits(Frac(s)) && |Frac(s)| <= 2)) }
function Unsigned(s: string): string { if |s| > 0 && s[0] == '-' then s[1..] else s }
function Magnitude(s: string): int { Nat(Whole(s)) * 100 + (if |Frac(s)| == 1 then Nat(Frac(s)) * 10 else Nat(Frac(s))) }
function Signed(s: string): int { if |s| > 0 && s[0] == '-' then 0 - Magnitude(Unsigned(s)) else Magnitude(Unsigned(s)) }
// shapes of Number(v) the model does not follow
predicate Odd(v: J)
{
  v.JA? || v.JO? || (v.JS? && v.s != "" && !Plain(Unsigned(v.s))) || (v.JNum? && v.s != "Infinity" && v.s != "-Infinity" && !Plain(Unsigned(v.s)))
}
// Number(v) in cents when it is finite, otherwise the default d
function Cents(v: J, d: int): int
{
  match v
  case JU => d
  case JN => 0
  case JB(b) => if b then 100 else 0
  case JNum(s) => if Plain(Unsigned(s)) then Signed(s) else d
  case JS(s) => if s == "" then 0 else if Plain(Unsigned(s)) then Signed(s) else d
  case _ => d
}
function Abs(x: int): int { if x < 0 then 0 - x else x }
// c / 10^places written as JavaScript writes it: trailing zeros dropped
function FracText(r: nat, places: nat): string
  decreases places
{
  if places == 0 || r == 0 then "" else
  var p := Pow10(places - 1);
  if p == 0 then "" else [Digit2(r / p)] + FracText(r % p, places - 1)
}
function Pow10(n: nat): nat
  decreases n
{
  if n == 0 then 1 else 10 * Pow10(n - 1)
}
function DecText(c: int, places: nat): string
{
  var a: nat := Abs(c);
  var p := Pow10(places);
  if p == 0 || a / p < 0 then "" else
  (if c < 0 then "-" else "") + NatStr(a / p) + (if a % p == 0 then "" else "." + FracText(a % p, places))
}
function M(c: int): J { JNum(DecText(c, 2)) }

datatype Comp = Comp(beginning: int, additions: int, deductions: int, adjustment: int, ending: int)
datatype Out = Out(refused: bool, unmodelled: bool, entity: string, period: string, version: string, scenario: string, citation: string, cet1: Comp, at1: Comp, t2: Comp, tier1: int, total: int, reported: J, tolerance: int, delta: J, pass: J, form: string, worksheet: string, boundary: string)
const FORM: string := "FR Y-14A/Q"
const SHEET: string := "Regulatory Capital Instruments and Components Roll-Forward"
const BOUNDARY: string := "Every roll-forward line item, the scenario adjustment amount, and the cross-check reference figure are caller-declared; this kernel performs only roll-forward arithmetic and a tolerance comparison. It does not model capital plans, forecast PPNR/losses, or translate a scenario into balance-sheet impact -- firm capital-planning models stay strictly outside this boundary."
function Name(v: J): string { if !Truthy(v) || BadString(v) then "" else Trim(Str(v)) }
predicate BadName(v: J) { Truthy(v) && BadString(v) }
// pp.group && pp.group[key]
function Part(g: J, k: string): J { if Truthy(g) then Get(g, k) else g }
function Scenario(pp: J): J { Get(pp, "published_scenario") }
function Field(pp: J, group: string, k: string): J { Part(Get(pp, group), k) }
function Amount(pp: J, group: string, k: string): int { Cents(Field(pp, group, k), 0) }
function CompOf(pp: J, key: string): Comp
{
  var b := Amount(pp, "beginning_balances", key);
  var a := Amount(pp, "additions", key);
  var d := Amount(pp, "deductions", key);
  var s := Amount(pp, "published_scenario", key + "_adjustment_usd");
  Comp(b, a, d, s, b + a - d + s)
}
function Check(pp: J): J { Def(Get(pp, "cross_check"), JO([])) }
function CrossCheck(pp: J): J { var c := Get(pp, "cross_check"); if Truthy(c) then c else JO([]) }
function Reported(pp: J): J { Get(CrossCheck(pp), "reported_total_capital_usd") }
predicate HasReference(pp: J) { !Reported(pp).JU? && !(Reported(pp).JNum? && (Reported(pp).s == "Infinity" || Reported(pp).s == "-Infinity")) }
function Tolerance(pp: J): int { Cents(Get(CrossCheck(pp), "tolerance_usd"), 0) }
predicate KeyOutside(pp: J, key: string) { Odd(Field(pp, "beginning_balances", key)) || Odd(Field(pp, "additions", key)) || Odd(Field(pp, "deductions", key)) || Odd(Field(pp, "published_scenario", key + "_adjustment_usd")) }
predicate Outside(pp: J) { KeyOutside(pp, "cet1") || KeyOutside(pp, "at1") || KeyOutside(pp, "t2") || Odd(Reported(pp)) || Odd(Get(CrossCheck(pp), "tolerance_usd")) }
predicate Throws(pp: J) { BadName(Get(pp, "entity_id")) || BadName(Get(pp, "reporting_period")) || BadName(Get(pp, "constants_version")) || BadName(Part(Scenario(pp), "name")) || BadName(Part(Scenario(pp), "citation")) }
function CompJson(c: Comp): J { JO([F("beginning_usd", M(c.beginning)), F("additions_usd", M(c.additions)), F("deductions_usd", M(c.deductions)), F("scenario_adjustment_usd", M(c.adjustment)), F("ending_usd", M(c.ending))]) }
function Payload(o: Out): J
{
  JO([F("entity_id", T(o.entity)), F("reporting_period", T(o.period)), F("report_form", T(o.form)), F("worksheet", T(o.worksheet)), F("constants_version", T(o.version)), F("published_scenario", JO([F("name", T(o.scenario)), F("citation", T(o.citation))])), F("rollforward", JO([F("cet1", CompJson(o.cet1)), F("at1", CompJson(o.at1)), F("t2", CompJson(o.t2))])), F("ending_tier1_capital_usd", M(o.tier1)), F("ending_total_capital_usd", M(o.total)), F("cross_check", JO([F("reported_total_capital_usd", o.reported), F("tolerance_usd", M(o.tolerance)), F("delta_usd", o.delta), F("pass", o.pass)])), F("boundary_note", T(o.boundary))])
}
predicate Clause01(pp: J, o: Out) { Throws(pp) ==> o.refused }
predicate Clause02(pp: J, o: Out) { o.refused ==> Throws(pp) }
predicate Clause03(pp: J, o: Out) { o.unmodelled <==> Outside(pp) }
predicate Clause04(pp: J, o: Out) { o.entity == Name(Get(pp, "entity_id")) }
predicate Clause05(pp: J, o: Out) { o.period == Name(Get(pp, "reporting_period")) }
predicate Clause06(pp: J, o: Out) { o.version == Name(Get(pp, "constants_version")) }
predicate Clause07(pp: J, o: Out) { o.scenario == Name(Part(Scenario(pp), "name")) }
predicate Clause08(pp: J, o: Out) { o.citation == Name(Part(Scenario(pp), "citation")) }
predicate Clause09(pp: J, o: Out) { o.cet1 == CompOf(pp, "cet1") }
predicate Clause10(pp: J, o: Out) { o.at1 == CompOf(pp, "at1") }
predicate Clause11(pp: J, o: Out) { o.t2 == CompOf(pp, "t2") }
predicate Clause12(o: Out) { o.tier1 == o.cet1.ending + o.at1.ending }
predicate Clause13(o: Out) { o.total == o.cet1.ending + o.at1.ending + o.t2.ending }
predicate Clause14(pp: J, o: Out) { o.reported == (if HasReference(pp) then M(Cents(Reported(pp), 0)) else JN) }
predicate Clause15(pp: J, o: Out) { o.tolerance == Tolerance(pp) }
predicate Clause16(pp: J, o: Out) { o.delta == (if HasReference(pp) then M(o.total - Cents(Reported(pp), 0)) else JN) }
predicate Clause17(pp: J, o: Out) { o.pass == (if HasReference(pp) then B(Abs(o.total - Cents(Reported(pp), 0)) <= o.tolerance) else JN) }
predicate Clause18(o: Out) { o.form == FORM }
predicate Clause19(o: Out) { o.worksheet == SHEET }
predicate Clause20(o: Out) { o.boundary == BOUNDARY }
predicate Clause21(o: Out) { o.pass == JN <==> o.reported == JN }
predicate Clause22(o: Out) { o.cet1.ending - o.cet1.beginning == o.cet1.additions - o.cet1.deductions + o.cet1.adjustment }

lemma WitnessCents()
  ensures Cents(JN, 7) == 0 && Cents(JB(true), 0) == 100 && Cents(JU, 100) == 100
{ }
lemma WitnessName()
  ensures Name(JN) == "" && Part(JN, "x") == JN
{ }

method TwinCompute(pp: J) returns (o: Out)
  ensures Throws(pp) ==> o.refused
  ensures o.refused ==> Throws(pp)
  ensures o.unmodelled <==> Outside(pp)
  ensures o.entity == Name(Get(pp, "entity_id"))
  ensures o.period == Name(Get(pp, "reporting_period"))
  ensures o.version == Name(Get(pp, "constants_version"))
  ensures o.scenario == Name(Part(Scenario(pp), "name"))
  ensures o.citation == Name(Part(Scenario(pp), "citation"))
  ensures o.cet1 == CompOf(pp, "cet1")
  ensures o.at1 == CompOf(pp, "at1")
  ensures o.t2 == CompOf(pp, "t2")
  ensures o.tier1 == o.cet1.ending + o.at1.ending
  ensures o.total == o.cet1.ending + o.at1.ending + o.t2.ending
  ensures o.reported == (if HasReference(pp) then M(Cents(Reported(pp), 0)) else JN)
  ensures o.tolerance == Tolerance(pp)
  ensures o.delta == (if HasReference(pp) then M(o.total - Cents(Reported(pp), 0)) else JN)
  ensures o.pass == (if HasReference(pp) then B(Abs(o.total - Cents(Reported(pp), 0)) <= o.tolerance) else JN)
  ensures o.form == FORM
  ensures o.worksheet == SHEET
  ensures o.boundary == BOUNDARY
  ensures o.pass == JN <==> o.reported == JN
  ensures o.cet1.ending - o.cet1.beginning == o.cet1.additions - o.cet1.deductions + o.cet1.adjustment
{
  var c := CompOf(pp, "cet1");
  var a := CompOf(pp, "at1");
  var t := CompOf(pp, "t2");
  var total := c.ending + a.ending + t.ending;
  var has := HasReference(pp);
  var rep := Cents(Reported(pp), 0);
  var tol := Tolerance(pp);
  o := Out(Throws(pp), Outside(pp), Name(Get(pp, "entity_id")), Name(Get(pp, "reporting_period")), Name(Get(pp, "constants_version")), Name(Part(Scenario(pp), "name")), Name(Part(Scenario(pp), "citation")), c, a, t, c.ending + a.ending, total, if has then M(rep) else JN, tol, if has then M(total - rep) else JN, if has then B(Abs(total - rep) <= tol) else JN, FORM, SHEET, BOUNDARY);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert Clause01(pp, o);
  assert Clause02(pp, o);
  assert Clause03(pp, o);
  assert Clause04(pp, o);
  assert Clause05(pp, o);
  assert Clause06(pp, o);
  assert Clause07(pp, o);
  assert Clause08(pp, o);
  assert Clause09(pp, o);
  assert Clause10(pp, o);
  assert Clause11(pp, o);
  assert Clause12(o);
  assert Clause13(o);
  assert Clause14(pp, o);
  assert Clause15(pp, o);
  assert Clause16(pp, o);
  assert Clause17(pp, o);
  assert Clause18(o);
  assert Clause19(o);
  assert Clause20(o);
  assert Clause21(o);
  assert Clause22(o);
}
