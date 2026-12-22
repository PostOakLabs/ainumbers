// Target: art-432-call-report-rc-balance-sheet. Model of compute(pp).output_payload.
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

datatype Item = Item(key: string, mdrm: string, label_: string, cents: int)
datatype Out = Out(refused: bool, unmodelled: bool, entity_id: string, period: string, assets: seq<Item>, total_assets: int, liabilities: seq<Item>, total_liabilities: int, equity: seq<Item>, total_equity: int, total_le: int, delta: int, balanced: bool, tolerance: int, boundary_note: string, xbrl_note: string)
const BOUNDARY: string := "Line-item values are caller-declared from the institution's own books; this kernel performs only the arithmetic aggregation into Schedule RC totals and the Total assets == Total liabilities + Total equity capital identity check. It does not derive, estimate, or audit any individual line item."
const XBRL: string := "MDRM concept codes above (RCON2170/RCON2948/RCON3210) align with the §13.13 xBRL-JSON export profile's Annex 1 FFIEC Call Report mapping; rendering to that profile is a separate exporter work unit, not performed by this kernel."
const AssetList: seq<(string, string, string)> := [("cash_and_due_from_usd", "RCON0071", "Cash and balances due from depository institutions"), ("securities_htm_usd", "RCON1754", "Held-to-maturity securities"), ("securities_afs_usd", "RCON1773", "Available-for-sale securities"), ("loans_and_leases_net_usd", "RCON2122", "Total loans and leases, net of unearned income and allowance"), ("bank_premises_usd", "RCON2145", "Bank premises and fixed assets"), ("other_assets_usd", "RCON2160", "Other assets")]
const LiabilityList: seq<(string, string, string)> := [("total_deposits_usd", "RCON2200", "Total deposits"), ("borrowings_usd", "RCON2800", "Total borrowings"), ("other_liabilities_usd", "RCON2930", "Other liabilities")]
const EquityList: seq<(string, string, string)> := [("common_stock_usd", "RCON3230", "Common stock"), ("surplus_usd", "RCON3839", "Surplus"), ("retained_earnings_usd", "RCON3632", "Retained earnings"), ("aoci_usd", "RCON3216", "Accumulated other comprehensive income")]
// amounts are read from the String() form of a number with at most two decimals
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
// Number(v) is finite and modelled: a plain number, null or a boolean; an absent value is not a number
predicate Outside(v: J) { v.JS? || v.JA? || v.JO? || (v.JNum? && v.s != "Infinity" && v.s != "-Infinity" && !Plain(Unsigned(v.s))) }
function Cents(v: J, d: int): int
{
  match v
  case JN => 0
  case JB(b) => if b then 100 else 0
  case JNum(s) => if Plain(Unsigned(s)) then Signed(s) else d
  case _ => d
}
function Rows(pp: J, l: seq<(string, string, string)>): seq<Item> { seq(|l|, i requires 0 <= i < |l| => Item(l[i].0, l[i].1, l[i].2, Cents(Get(pp, l[i].0), 0))) }
function Total(rs: seq<Item>): int
  decreases |rs|
{
  if |rs| == 0 then 0 else rs[0].cents + Total(rs[1..])
}
function Name(v: J): string { if !Truthy(v) || BadString(v) then "" else Trim(Str(v)) }
predicate Throws(pp: J) { (Truthy(Get(pp, "entity_id")) && BadString(Get(pp, "entity_id"))) || (Truthy(Get(pp, "reporting_period")) && BadString(Get(pp, "reporting_period"))) }
predicate AnyOutside(pp: J, l: seq<(string, string, string)>) { exists i :: 0 <= i < |l| && Outside(Get(pp, l[i].0)) }
predicate Unmodelled(pp: J) { AnyOutside(pp, AssetList) || AnyOutside(pp, LiabilityList) || AnyOutside(pp, EquityList) || Outside(Get(pp, "rounding_tolerance_usd")) }
function Tolerance(pp: J): int { var t := Cents(Get(pp, "rounding_tolerance_usd"), 100); if t < 0 then 0 else t }
function Abs(x: int): int { if x < 0 then 0 - x else x }
predicate RefusalRule(pp: J, o: Out) { o.refused <==> Throws(pp) }
predicate OutsideRule(pp: J, o: Out) { o.unmodelled <==> Unmodelled(pp) }
predicate EntityRule(pp: J, o: Out) { o.entity_id == Name(Get(pp, "entity_id")) }
predicate PeriodRule(pp: J, o: Out) { o.period == Name(Get(pp, "reporting_period")) }
predicate AssetRule(pp: J, o: Out) { o.assets == Rows(pp, AssetList) }
predicate LiabilityRule(pp: J, o: Out) { o.liabilities == Rows(pp, LiabilityList) }
predicate EquityRule(pp: J, o: Out) { o.equity == Rows(pp, EquityList) }
predicate ToleranceRule(pp: J, o: Out) { o.tolerance == Tolerance(pp) }
predicate AssetSum(o: Out) { o.total_assets == Total(o.assets) }
predicate LiabilitySum(o: Out) { o.total_liabilities == Total(o.liabilities) }
predicate EquitySum(o: Out) { o.total_equity == Total(o.equity) }
predicate BothSides(o: Out) { o.total_le == o.total_liabilities + o.total_equity }
predicate Difference(o: Out) { o.delta == o.total_assets - o.total_le }
predicate BalancedIffWithin(o: Out) { o.balanced <==> Abs(o.delta) <= o.tolerance }
predicate ToleranceNotNegative(o: Out) { o.tolerance >= 0 }

lemma WitnessCents()
  ensures Cents(JN, 7) == 0 && Cents(JB(true), 0) == 100 && Cents(JU, 100) == 100
{ }
lemma WitnessLists()
  ensures |AssetList| == 6 && |LiabilityList| == 3 && |EquityList| == 4 && Abs(0 - 1) == 1
{ }

method TwinCompute(pp: J) returns (o: Out)
  ensures o.refused <==> Throws(pp)
  ensures o.unmodelled <==> Unmodelled(pp)
  ensures o.entity_id == Name(Get(pp, "entity_id"))
  ensures o.period == Name(Get(pp, "reporting_period"))
  ensures o.assets == Rows(pp, AssetList)
  ensures o.liabilities == Rows(pp, LiabilityList)
  ensures o.equity == Rows(pp, EquityList)
  ensures o.tolerance == Tolerance(pp)
  ensures o.total_assets == Total(o.assets)
  ensures o.total_liabilities == Total(o.liabilities)
  ensures o.total_equity == Total(o.equity)
  ensures o.total_le == o.total_liabilities + o.total_equity
  ensures o.delta == o.total_assets - o.total_le
  ensures o.balanced <==> Abs(o.delta) <= o.tolerance
  ensures o.tolerance >= 0
  ensures o.boundary_note == BOUNDARY
  ensures o.xbrl_note == XBRL
{
  var a := Rows(pp, AssetList);
  var l := Rows(pp, LiabilityList);
  var e := Rows(pp, EquityList);
  var ta := Total(a);
  var tl := Total(l);
  var te := Total(e);
  var tol := Tolerance(pp);
  var d := ta - (tl + te);
  o := Out(Throws(pp), Unmodelled(pp), Name(Get(pp, "entity_id")), Name(Get(pp, "reporting_period")), a, ta, l, tl, e, te, tl + te, d, Abs(d) <= tol, tol, BOUNDARY, XBRL);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert RefusalRule(pp, o);
  assert OutsideRule(pp, o);
  assert EntityRule(pp, o);
  assert PeriodRule(pp, o);
  assert AssetRule(pp, o);
  assert LiabilityRule(pp, o);
  assert EquityRule(pp, o);
  assert ToleranceRule(pp, o);
  assert AssetSum(o);
  assert LiabilitySum(o);
  assert EquitySum(o);
  assert BothSides(o);
  assert Difference(o);
  assert BalancedIffWithin(o);
  assert ToleranceNotNegative(o);
  assert o.boundary_note == BOUNDARY;
  assert o.xbrl_note == XBRL;
}
