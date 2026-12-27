// Text is a sequence of UTF-16 code units. A JSON number carries its exact value and the text JavaScript prints for it.
type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
// Property read on a plain object. Anything else has no such property.
function Get(v: J, k: string): Opt { if v.JObj? then Find(v.o, U(k)) else None }

// MODEL
function NatStr(n: int): str requires 0 <= n decreases n { if n < 10 then [48 + n] else NatStr(n / 10) + [48 + n % 10] }
function Dec(n: int): str { if n < 0 then [45] + NatStr(-n) else NatStr(n) }
datatype T = Bad | Txt(s: str)
function Prim(v: J): T decreases v, 0 {
  match v
  case JNull => Txt(U("null"))
  case JBool(b) => Txt(if b then U("true") else U("false"))
  case JNum(_, t) => Txt(t)
  case JStr(s) => Txt(s)
  case JArr(a) => Joined(a)
  case JObj(o) => if Find(o, U("toString")).Some? then Bad else Txt(U("[object Object]"))
}
function Item(v: J): T decreases v, 1 { if v.JNull? then Txt([]) else Prim(v) }
function Joined(a: seq<J>): T decreases a {
  if |a| == 0 then Txt([])
  else
    var h := Item(a[0]);
    if h.Bad? then Bad
    else if |a| == 1 then h
    else
      var rest := Joined(a[1..]);
      if rest.Bad? then Bad else Txt(h.s + U(",") + rest.s)
}
predicate Space(c: int) {
  9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}
// Binary64 rounding of a whole number (ties to even), as Number(bigint), + and * do.
const P53: int := 9007199254740992
function Ulp(n: int, u: int): int requires u > 0 ensures Ulp(n, u) > 0 decreases n - u * P53 + 1 { if n < u * P53 then u else Ulp(n, 2 * u) }
function Near(n: int): int {
  if n <= P53 then n
  else
    var u := Ulp(n, 1);
    var q := n / u;
    var r := n % u;
    if 2 * r > u || (2 * r == u && q % 2 == 1) then (q + 1) * u else q * u
}
function Number(n: int): int { if n < 0 then -Near(-n) else Near(n) }


const MaxSafe: int := 9007199254740991
const Micro: int := 1000000
predicate IsInt(v: Opt) { v.Some? && v.v.JNum? && v.v.r == v.v.r.Floor as real }
function IntOf(v: Opt): int { if v.Some? && v.v.JNum? then v.v.r.Floor else 0 }
predicate SafeMin(v: Opt, min: int) { IsInt(v) && -MaxSafe <= IntOf(v) <= MaxSafe && IntOf(v) >= min }
predicate IsStr(v: Opt) { v.Some? && v.v.JStr? }
function Str(v: Opt): str { if v.Some? && v.v.JStr? then v.v.s else [] }
predicate Is(v: Opt, t: string) { v.Some? && v.v.JStr? && v.v.s == U(t) }
predicate Truthy(v: Opt) {
  v.Some? && match v.v
  case JNull => false
  case JBool(b) => b
  case JNum(r, _) => r != 0.0
  case JStr(s) => |s| > 0
  case JArr(_) => true
  case JObj(_) => true
}
function Prop(v: J, k: string): Opt { Get(v, k) }

predicate Digit(c: int) { 48 <= c <= 57 }
predicate Hex(c: int) { Digit(c) || 65 <= c <= 70 || 97 <= c <= 102 }
predicate AllHex(s: str) { forall i | 0 <= i < |s| :: Hex(s[i]) }
predicate DigitRun(s: str, n: nat) decreases |s| { n >= 12 || (|s| > 0 && DigitRun(s[1..], if Digit(s[0]) then n + 1 else 0)) }
predicate IdentifierLike(s: str) {
  |s| > 0 && ((|s| >= 3 && s[0] == 48 && s[1] == 120 && AllHex(s[2..])) || (|s| >= 16 && AllHex(s)) || DigitRun(s, 0) || (|s| >= 32 && forall i | 0 <= i < |s| :: !Space(s[i])))
}
// Code-unit order, as JavaScript compares strings.
predicate Below(a: str, b: str) decreases |a| { if |b| == 0 then false else if |a| == 0 then true else if a[0] != b[0] then a[0] < b[0] else Below(a[1..], b[1..]) }
predicate AtMost(a: str, b: str) { a == b || Below(a, b) }
function Num2(a: int, b: int): int { a * 10 + b }
predicate Leap(y: int) { (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 }
function DaysIn(y: int, m: int): int { if m == 2 then (if Leap(y) then 29 else 28) else if m == 4 || m == 6 || m == 9 || m == 11 then 30 else 31 }
predicate CalendarDate(s: str) {
  |s| == 10 && Digit(s[0]) && Digit(s[1]) && Digit(s[2]) && Digit(s[3]) && s[4] == 45 && Digit(s[5]) && Digit(s[6]) && s[7] == 45 && Digit(s[8]) && Digit(s[9]) &&
  var y := (s[0] - 48) * 1000 + (s[1] - 48) * 100 + (s[2] - 48) * 10 + (s[3] - 48);
  var m := Num2(s[5] - 48, s[6] - 48);
  var d := Num2(s[8] - 48, s[9] - 48);
  1 <= m <= 12 && 1 <= d <= DaysIn(y, m)
}

predicate Family(v: Opt) { Is(v, "parabolic") || Is(v, "multiplier") || Is(v, "linear") || Is(v, "flat") || Is(v, "rebate_share") || Is(v, "combo") }
predicate GoodRow(r: J) { Truthy(Some(r)) && IsStr(Prop(r, "effective_from")) && Family(Prop(r, "fee_family")) }
datatype Sel = Hit(row: J) | NoHit | Fault
// The last caller row in force on the date wins.
function Select(rows: seq<J>, asOf: str, hit: Sel): Sel decreases |rows| {
  if |rows| == 0 then hit
  else
    var r := rows[0];
    if !AtMost(Str(Prop(r, "effective_from")), asOf) then Select(rows[1..], asOf, hit)
    else
      var to := Prop(r, "effective_to");
      if !Truthy(to) then Select(rows[1..], asOf, Hit(r))
      else if to.v.JNum? || to.v.JBool? then Select(rows[1..], asOf, hit)
      else
        var t := Prim(to.v);
        if t.Bad? then Fault else Select(rows[1..], asOf, if AtMost(asOf, t.s) then Hit(r) else hit)
}

datatype Ratio = Ratio(num: int, den: int)
datatype Cfg = Cfg(profile: str, asOf: str, shipped: bool, family: string, taker: Ratio, makerStd: Ratio, makerCombo: Ratio, mult: Ratio, ceil: bool,
                   fillUnit: int, orderUnit: int, floorMin: int, acc: bool, usCombo: bool, rebateBp: int, flatFee: int, venue: string, pin: str, category: str)
datatype Ref = Ref(because: string, field: str, extraKey: string, extra: str)
function Plain(because: string, field: string): Ref { Ref(because, U(field), "", []) }
datatype CR = No(r: Ref) | Threw | Ready(c: Cfg)

const KalshiPin: string := "docs.kalshi.com/getting_started/fee_rounding + kalshi.com/fee-schedule (pinned 2026-10-31; snapshots sha256 706043bc / fb7b72c8)"
const GlobalPin: string := "docs.polymarket.com/trading/fees (pinned 2026-10-31; snapshot sha256 2b2b8dcc)"
const UsPin: string := "CFTC 40.6(d) weekly notifications 2026-07-07 and 2026-09-29 (pinned 2026-10-31; snapshots sha256 2fef3084 / 9860f229)"

function CategoryTheta(c: str): Ratio {
  if c == U("crypto") then Ratio(7, 100)
  else if c == U("finance") || c == U("politics") || c == U("mentions") || c == U("tech") then Ratio(1, 25)
  else if c == U("sports") || c == U("economics") || c == U("culture") || c == U("weather") || c == U("other") || c == U("combos") then Ratio(1, 20)
  else Ratio(0, 0)
}
// Theta of a generic row for one role; den 0 marks a bad pair.
function GenericTheta(g: J, maker: bool): Ratio {
  if Is(Prop(g, "fee_family"), "flat") then Ratio(0, 1)
  else
    var num := if maker && Prop(g, "theta_maker_num").Some? then Prop(g, "theta_maker_num") else Prop(g, "theta_taker_num");
    var den := if maker && Prop(g, "theta_maker_den").Some? then Prop(g, "theta_maker_den") else Prop(g, "theta_taker_den");
    if IsInt(num) && IsInt(den) && IntOf(den) > 0 && IntOf(num) >= 0 then Ratio(IntOf(num), IntOf(den)) else Ratio(0, 0)
}
function FamilyName(v: Opt): string {
  if Is(v, "parabolic") then "parabolic" else if Is(v, "multiplier") then "multiplier" else if Is(v, "linear") then "linear" else if Is(v, "flat") then "flat"
  else if Is(v, "rebate_share") then "rebate_share" else "combo"
}

function Shipped(pp: J, profile: str, asOf: str): CR {
  if profile == U("kalshi") then
    if !AtMost(U("1970-01-01"), asOf) then No(Plain("no_profile_row_effective_at_as_of", "as_of"))
    else
      var unit := if Prop(pp, "balance_precision_micro").Some? && Prop(pp, "balance_precision_micro").v.JNum? && Prop(pp, "balance_precision_micro").v.r == 100.0 then 100 else 10000;
      Ready(Cfg(profile, asOf, true, "multiplier", Ratio(7, 100), Ratio(0, 1), Ratio(7, 200), Ratio(1, 1), true, 1, unit, 0, true, false, 0, 0, "Kalshi", U(KalshiPin), []))
  else if profile == U("polymarket_global") then
    if !AtMost(U("1970-01-01"), asOf) then No(Plain("no_profile_row_effective_at_as_of", "as_of"))
    else
      var given := Prop(pp, "category");
      var cat := if IsStr(given) && |Str(given)| > 0 then Str(given) else U("other");
      var theta := CategoryTheta(cat);
      if theta.den == 0 then No(Ref("unknown_category", U("category"), "requested_category", cat))
      else Ready(Cfg(profile, asOf, true, "parabolic", theta, Ratio(0, 1), Ratio(0, 1), Ratio(1, 1), false, 10, 0, 10, false, false, 0, 0, "Polymarket (global)", U(GlobalPin), cat))
  else
    if !AtMost(U("1970-01-01"), asOf) then No(Plain("no_profile_row_effective_at_as_of", "as_of"))
    else
      var theta := if AtMost(asOf, U("2026-07-06")) then Ratio(5, 100) else if AtMost(U("2026-07-07"), asOf) && AtMost(asOf, U("2026-09-16")) then Ratio(6, 100)
        else if AtMost(U("2026-09-17"), asOf) then Ratio(695, 10000) else Ratio(0, 0);
      if theta.den == 0 then No(Plain("no_profile_row_effective_at_as_of", "as_of"))
      else Ready(Cfg(profile, asOf, true, "parabolic", theta, Ratio(0, 1), Ratio(0, 1), Ratio(1, 1), true, 10, 0, 0, false, AtMost(U("2026-09-25"), asOf), 0, 0, "Polymarket US",
        if AtMost(asOf, U("2026-07-06")) then U("research/kalshi-event-contract-rows-2026-10-30 section 2 (theta 0.05 before the 2026-07-07 filing; research-sourced, caller-overridable)") else U(UsPin), []))
}
function FromRow(pp: J, profile: str, asOf: str, g: J): CR {
  var mn := Prop(g, "series_multiplier_num");
  var md := Prop(g, "series_multiplier_den");
  var mode := Prop(g, "rounding_mode");
  var fill := Prop(g, "fill_rounding_unit_micro");
  var order := if Prop(g, "order_rounding_unit_micro").Some? then Prop(g, "order_rounding_unit_micro") else Some(JNum(0.0, [48]));
  var floor := Prop(g, "floor_min_fee_micro");
  var family := FamilyName(Prop(g, "fee_family"));
  var bp := Prop(g, "rebate_share_bp");
  var flat := Prop(g, "flat_fee_micro");
  if !Is(mode, "ceil") && !Is(mode, "round_half_up") then No(Plain("rounding_mode_must_be_ceil_or_round_half_up", "rounding_mode"))
  else if !(IsInt(fill) && IntOf(fill) >= 1) then No(Plain("fill_rounding_unit_micro_must_be_positive_int", "fill_rounding_unit_micro"))
  else if !(IsInt(order) && IntOf(order) >= 0) then No(Plain("order_rounding_unit_micro_must_be_nonnegative_int", "order_rounding_unit_micro"))
  else if mn.Some? && !SafeMin(mn, 0) then No(Plain("series_multiplier_num_must_be_nonnegative_safe_int", "series_multiplier_num"))
  else if md.Some? && !SafeMin(md, 1) then No(Plain("series_multiplier_den_must_be_positive_safe_int", "series_multiplier_den"))
  else if floor.Some? && !SafeMin(floor, 0) then No(Plain("floor_min_fee_micro_must_be_nonnegative_safe_int", "floor_min_fee_micro"))
  else
    var taker := GenericTheta(g, false);
    var maker := GenericTheta(g, true);
    if taker.den == 0 || maker.den == 0 then No(Plain("theta_num_den_must_be_nonnegative_integers", "theta"))
    else if family == "rebate_share" && !(IsInt(bp) && 0 <= IntOf(bp) <= 10000) then No(Plain("rebate_share_bp_must_be_0_to_10000", "rebate_share_bp"))
    else if family == "flat" && !IsInt(flat) then No(Plain("flat_family_requires_flat_fee_micro", "flat_fee_micro"))
    else
      var mult := if mn.Some? then Ratio(IntOf(mn), if md.Some? then IntOf(md) else 1) else Ratio(1, 1);
      Ready(Cfg(profile, asOf, false, family, taker, maker, maker, mult, Is(mode, "ceil"), IntOf(fill), IntOf(order), IntOf(floor),
        IntOf(order) > 0 && Prop(g, "accumulator") == Some(JBool(true)), false, IntOf(bp), IntOf(flat), "caller-declared", U("caller-declared parameters"), []))
}
function Config(pp: J): CR {
  var id := Prop(pp, "profile");
  var date := Prop(pp, "as_of");
  var orders := Prop(pp, "orders");
  if !IsStr(id) then No(Plain("profile_must_be_a_string", "profile"))
  else if Str(id) != U("kalshi") && Str(id) != U("polymarket_global") && Str(id) != U("polymarket_us") && Str(id) != U("generic") then No(Ref("unknown_profile", U("profile"), "requested_profile", Str(id)))
  else if !(IsStr(date) && CalendarDate(Str(date))) then No(Plain("as_of_must_be_iso_date", "as_of"))
  else if !(orders.Some? && orders.v.JArr? && |orders.v.a| >= 1) then No(Plain("orders_must_be_nonempty_array", "orders"))
  else if |orders.v.a| > 100 then No(Plain("orders_exceed_bounded_domain_100", "orders"))
  else if Str(id) != U("generic") then Shipped(pp, Str(id), Str(date))
  else
    var params := Prop(pp, "params");
    if !(params.Some? && (params.v.JObj? || params.v.JArr?)) then No(Plain("generic_profile_requires_params", "params"))
    else
      var rows := Prop(params.v, "rows");
      if rows.Some? && rows.v.JArr? then
        if !(forall r | r in rows.v.a :: GoodRow(r)) then No(Plain("generic_row_missing_effective_from_or_family", "params.rows"))
        else
          var s := Select(rows.v.a, Str(date), NoHit);
          if s.Fault? then Threw
          else if s.NoHit? then No(Plain("no_generic_row_effective_at_as_of", "params.rows"))
          else FromRow(pp, Str(id), Str(date), s.row)
      else if !Family(Prop(params.v, "fee_family")) then No(Plain("generic_fee_family_unknown", "params.fee_family"))
      else FromRow(pp, Str(id), Str(date), params.v)
}

function CeilDiv(a: int, b: int): int requires b > 0 { (a + b - 1) / b }
function HalfUpDiv(a: int, b: int): int requires b > 0 { (2 * a + b) / (2 * b) }
// BigInt division and remainder round toward zero.
function Quot(a: int, b: int): int requires b > 0 { if a >= 0 then a / b else -((-a) / b) }
function Rem(a: int, b: int): int requires b > 0 { if a >= 0 then a % b else -((-a) % b) }
function RoundFee(num: int, den: int, c: Cfg): int requires den > 0 && c.fillUnit >= 1 {
  var q := if c.ceil then CeilDiv(num, den) else HalfUpDiv(num, den);
  var x := if c.fillUnit == 1 then q else HalfUpDiv(q, c.fillUnit) * c.fillUnit;
  if c.floorMin > 0 && x < c.floorMin then 0 else x
}
predicate Usable(c: Cfg) { c.taker.den > 0 && c.makerStd.den > 0 && c.makerCombo.den > 0 && c.mult.den > 0 && c.fillUnit >= 1 && c.orderUnit >= 0 && (c.acc ==> c.orderUnit > 0) }
function ThetaFor(c: Cfg, maker: bool, combo: bool): Ratio { if !maker then c.taker else if combo then c.makerCombo else c.makerStd }
// The fee of one fill before rounding, as a fraction of a micro-dollar.
function Raw(c: Cfg, theta: Ratio, q: int, p: int): Ratio {
  if c.family == "flat" then Ratio(c.flatFee * q * c.mult.num, c.mult.den)
  else if c.family == "linear" then Ratio(theta.num * q * Micro * c.mult.num, theta.den * c.mult.den)
  else Ratio(theta.num * q * p * (Micro - p) * c.mult.num, theta.den * Micro * c.mult.den)
}
// Polymarket US combo taker fee: C p [0.0695 (1-p) + 0.04 (1-p)^4].
function UsComboRaw(q: int, p: int): Ratio {
  var m := Micro - p;
  Ratio(q * p * (695 * m * 10000000000000000 + 4 * m * m * m * m), 100000000000000000000000000)
}
function TradeFee(c: Cfg, maker: bool, combo: bool, q: int, p: int): int requires c.fillUnit >= 1 {
  var raw := if c.usCombo && c.profile == U("polymarket_us") && combo then UsComboRaw(q, p) else Raw(c, ThetaFor(c, maker, combo), q, p);
  if raw.den <= 0 then 0
  else if c.family == "flat" && !(c.usCombo && combo) then Quot(raw.num, raw.den)
  else RoundFee(raw.num, raw.den, c)
}
datatype Fill = Fill(q: int, p: int, trade: int, rounding: int, rebate: int, net: int)
datatype Step = Step(fill: Fill, carry: int)
// One fill: the order accumulator (Kalshi) or the maker rebate share.
function Price(c: Cfg, maker: bool, combo: bool, q: int, p: int, carry: int): Step requires Usable(c) {
  var trade := TradeFee(c, maker, combo, q, p);
  if c.acc then
    var rem := Rem(q * p + trade, c.orderUnit);
    var up := if rem == 0 then 0 else c.orderUnit - rem;
    var held := carry + up;
    var gross := trade + up;
    var steps := Quot(held, c.orderUnit) * c.orderUnit;
    var rebate := if steps > gross then gross else steps;
    Step(Fill(q, p, trade, up, rebate, gross - rebate), held - rebate)
  else if c.family == "rebate_share" && maker then
    var raw := Raw(c, c.taker, q, p);
    var equiv := if raw.den <= 0 then 0 else RoundFee(raw.num, raw.den, c);
    var share := Quot(equiv * c.rebateBp, 10000);
    var rebate := if share > trade then trade else share;
    Step(Fill(q, p, trade, 0, rebate, trade - rebate), carry)
  else Step(Fill(q, p, trade, 0, 0, trade), carry)
}
predicate GoodContracts(f: J) { IsInt(Prop(f, "contracts")) && 1 <= IntOf(Prop(f, "contracts")) <= 1000000000 }
predicate GoodPrice(f: J) { IsInt(Prop(f, "price_micro")) && 1 <= IntOf(Prop(f, "price_micro")) <= 999999 }
datatype Acc = Acc(fills: seq<Fill>, carry: int, total: int)
datatype AR = Stop(r: Ref) | Go(a: Acc)
function Fills(c: Cfg, maker: bool, combo: bool, fs: seq<J>, i: nat, at: str, acc: Acc): AR requires Usable(c) && i <= |fs| decreases |fs| - i {
  if i == |fs| then Go(acc)
  else
    var f := if Truthy(Some(fs[i])) then fs[i] else JObj([]);
    if !GoodContracts(f) then Stop(Ref("contracts_must_be_integer_1_to_1e9", at + U("[") + NatStr(i) + U("].contracts"), "", []))
    else if !GoodPrice(f) then Stop(Ref("price_micro_must_be_integer_1_to_999999", at + U("[") + NatStr(i) + U("].price_micro"), "", []))
    else if acc.total + 1 > 500 then Stop(Ref("fills_exceed_bounded_domain_500", at, "", []))
    else
      var step := Price(c, maker, combo, IntOf(Prop(f, "contracts")), IntOf(Prop(f, "price_micro")), acc.carry);
      Fills(c, maker, combo, fs, i + 1, at, Acc(acc.fills + [step.fill], step.carry, acc.total + 1))
}
datatype Group = Group(fills: Opt, at: str)
function Groups(c: Cfg, maker: bool, combo: bool, gs: seq<Group>, acc: Acc): AR requires Usable(c) decreases |gs| {
  if |gs| == 0 then Go(acc)
  else
    var g := gs[0];
    if !(g.fills.Some? && g.fills.v.JArr? && |g.fills.v.a| >= 1) then Stop(Ref("fills_must_be_nonempty_array", g.at, "", []))
    else
      var r := Fills(c, maker, combo, g.fills.v.a, 0, g.at, acc);
      if r.Stop? then r else Groups(c, maker, combo, gs[1..], r.a)
}
function SumTrade(f: seq<Fill>): int decreases |f| { if |f| == 0 then 0 else f[0].trade + SumTrade(f[1..]) }
function SumRebate(f: seq<Fill>): int decreases |f| { if |f| == 0 then 0 else f[0].rebate + SumRebate(f[1..]) }
function SumNet(f: seq<Fill>): int decreases |f| { if |f| == 0 then 0 else f[0].net + SumNet(f[1..]) }

datatype Check = Unchecked | Match | Over | Under
datatype Order = Order(name: str, maker: bool, combo: bool, fills: seq<Fill>, trades: int, rebates: int, fee: int, carry: int, conserved: bool, reported: Opt, check: Check)
datatype OR = Rej(r: Ref) | Good(o: Order, total: int)
function At(oi: nat, rest: string): str { U("orders[") + NatStr(oi) + U("]") + U(rest) }
function LabelRef(os: seq<J>, k: nat, oi: nat): seq<Ref> requires k <= |os| decreases |os| - k {
  if k == |os| then []
  else
    var v := Some(os[k]);
    if !(IsStr(v) && 1 <= |Str(v)| <= 64) then [Ref("outcome_label_must_be_short_opaque_string", At(oi, ".outcomes[") + NatStr(k) + U("]"), "", [])]
    else if IdentifierLike(Str(v)) then [Ref("identifier_like_outcome_label_refused", At(oi, ".outcomes[") + NatStr(k) + U("]"), "", [])]
    else LabelRef(os, k + 1, oi)
}
function LegGroups(legs: seq<J>, oi: nat): seq<Group> {
  seq(|legs|, i requires 0 <= i < |legs| => Group(if Truthy(Some(legs[i])) then Prop(legs[i], "fills") else None, At(oi, ".legs[") + NatStr(i) + U("].fills")))
}
function OneOrder(c: Cfg, raw: J, oi: nat, total: int): OR requires Usable(c) {
  var o := if Truthy(Some(raw)) then raw else JObj([]);
  var name := Prop(o, "order_label");
  var role := Prop(o, "role");
  var kind := Prop(o, "kind");
  var outcomes := Prop(o, "outcomes");
  if !(IsStr(name) && 1 <= |Str(name)| <= 64) then Rej(Ref("order_label_must_be_short_opaque_string", At(oi, ".order_label"), "", []))
  else if IdentifierLike(Str(name)) then Rej(Ref("identifier_like_order_label_refused", At(oi, ".order_label"), "requested_profile", c.profile))
  else if !Is(role, "taker") && !Is(role, "maker") then Rej(Ref("role_must_be_taker_or_maker", At(oi, ".role"), "", []))
  else if kind.Some? && !Is(kind, "standard") && !Is(kind, "combo") then Rej(Ref("kind_must_be_standard_or_combo", At(oi, ".kind"), "", []))
  else if outcomes.Some? && !(outcomes.v.JArr? && |outcomes.v.a| >= 2) then Rej(Ref("outcomes_must_have_at_least_two_entries", At(oi, ".outcomes"), "", []))
  else
    var labels := if outcomes.Some? then LabelRef(outcomes.v.a, 0, oi) else [];
    if |labels| > 0 then Rej(labels[0])
    else
      var maker := Is(role, "maker");
      var combo := Is(kind, "combo");
      var legs := Prop(o, "legs");
      if combo && !(legs.Some? && legs.v.JArr? && |legs.v.a| >= 1) then Rej(Ref("combo_order_requires_legs", At(oi, ".legs"), "", []))
      else
        var gs := if combo then LegGroups(legs.v.a, oi) else [Group(Prop(o, "fills"), At(oi, ".fills"))];
        var r := Groups(c, maker, combo, gs, Acc([], 0, total));
        if r.Stop? then Rej(r.r)
        else
          var rep := Prop(o, "reported_fee_minor");
          if rep.Some? && !(IsInt(rep) && IntOf(rep) >= 0) then Rej(Ref("reported_fee_minor_must_be_nonnegative_integer", At(oi, ".reported_fee_minor"), "", []))
          else
            var f := r.a.fills;
            var fee := SumNet(f);
            var trades := SumTrade(f);
            var rebates := SumRebate(f);
            var carry := r.a.carry;
            var check := if rep.None? then Unchecked else if fee == IntOf(rep) then Match else if fee < IntOf(rep) then Over else Under;
            var conserved := if !c.acc && c.family == "rebate_share" then fee == trades - rebates + carry else fee == trades + carry;
            Good(Order(Str(name), maker, combo, f, trades, rebates, fee, carry, conserved, rep, check), r.a.total)
}
datatype All = Halt(r: Ref) | Run(orders: seq<Order>)
function Orders(c: Cfg, os: seq<J>, i: nat, total: int, done: seq<Order>): All requires Usable(c) && i <= |os| decreases |os| - i {
  if i == |os| then Run(done)
  else
    var r := OneOrder(c, os[i], i, total);
    if r.Rej? then Halt(r.r) else Orders(c, os, i + 1, r.total, done + [r.o])
}
function TotalFee(o: seq<Order>): int decreases |o| { if |o| == 0 then 0 else o[0].fee + TotalFee(o[1..]) }
datatype Out = Fault_ | Refused(r: Ref) | Done(c: Cfg, orders: seq<Order>, total: int, netSum: int, conserved: bool)
function Model(pp: J): Out {
  var cfg := Config(pp);
  if cfg.Threw? then Fault_
  else if cfg.No? then Refused(cfg.r)
  else
    var list := Prop(pp, "orders");
    if !Usable(cfg.c) || !(list.Some? && list.v.JArr?) then Fault_
    else
      var run := Orders(cfg.c, list.v.a, 0, 0, []);
      if run.Halt? then Refused(run.r)
      else Done(cfg.c, run.orders, TotalFee(run.orders), TotalFee(run.orders), forall o | o in run.orders :: o.conserved)
}
// SPEC
function Min(a: int, b: int): int { if a < b then a else b }
// Fee rounding: up (or half up) to a whole micro-dollar, then to the fill unit, then dropped if below the floor.
function Rounded(c: Cfg, num: int, den: int): int requires den > 0 && c.fillUnit >= 1 {
  var q := if c.ceil then (num + den - 1) / den else (2 * num + den) / (2 * den);
  var x := if c.fillUnit == 1 then q else ((2 * q + c.fillUnit) / (2 * c.fillUnit)) * c.fillUnit;
  if c.floorMin > 0 && x < c.floorMin then 0 else x
}
function ThetaOf(c: Cfg, maker: bool, combo: bool): Ratio { if !maker then c.taker else if combo then c.makerCombo else c.makerStd }
predicate ComboSurcharge(c: Cfg, combo: bool) { c.usCombo && c.profile == U("polymarket_us") && combo }
function Carried(c: Cfg, f: seq<Fill>): int { if c.acc then Held(f, |f|) else 0 }
function CurveFee(c: Cfg, theta: Ratio, q: int, p: int): int requires Usable(c) {
  if theta.den > 0 && theta.den * 1000000 * c.mult.den > 0 then Rounded(c, theta.num * q * p * (1000000 - p) * c.mult.num, theta.den * 1000000 * c.mult.den) else 0
}
function TradeOf(c: Cfg, maker: bool, combo: bool, q: int, p: int): int requires Usable(c) {
  var theta := ThetaOf(c, maker, combo);
  if ComboSurcharge(c, combo) then
    var m := 1000000 - p;
    Rounded(c, q * p * (695 * m * 10000000000000000 + 4 * m * m * m * m), 100000000000000000000000000)
  else if c.family == "flat" && !(c.usCombo && combo) then Quot(c.flatFee * q * c.mult.num, c.mult.den)
  else if c.family == "flat" then Rounded(c, c.flatFee * q * c.mult.num, c.mult.den)
  else if c.family == "linear" then (if theta.den * c.mult.den > 0 then Rounded(c, theta.num * q * 1000000 * c.mult.num, theta.den * c.mult.den) else 0)
  else CurveFee(c, theta, q, p)
}
// Rounding paid in, less rebates paid back, over the first n fills.
function Held(f: seq<Fill>, n: nat): int requires n <= |f| { if n == 0 then 0 else Held(f, n - 1) + f[n - 1].rounding - f[n - 1].rebate }
function NetTo(f: seq<Fill>, n: nat): int requires n <= |f| { if n == 0 then 0 else NetTo(f, n - 1) + f[n - 1].net }
function TradeTo(f: seq<Fill>, n: nat): int requires n <= |f| { if n == 0 then 0 else TradeTo(f, n - 1) + f[n - 1].trade }
function RebateTo(f: seq<Fill>, n: nat): int requires n <= |f| { if n == 0 then 0 else RebateTo(f, n - 1) + f[n - 1].rebate }
predicate FillOk(c: Cfg, maker: bool, combo: bool, f: seq<Fill>, i: nat) requires i < |f| && Usable(c) {
  var x := f[i];
  1 <= x.q <= 1000000000 && 1 <= x.p <= 999999 && x.trade == TradeOf(c, maker, combo, x.q, x.p) && x.net == x.trade + x.rounding - x.rebate &&
  (c.acc ==>
    x.rounding == (if Rem(x.q * x.p + x.trade, c.orderUnit) == 0 then 0 else c.orderUnit - Rem(x.q * x.p + x.trade, c.orderUnit)) &&
    x.rebate == Min(x.trade + x.rounding, Quot(Held(f, i) + x.rounding, c.orderUnit) * c.orderUnit)) &&
  (!c.acc ==> x.rounding == 0 && x.rebate == (if c.family == "rebate_share" && maker then Min(x.trade, Quot(CurveFee(c, c.taker, x.q, x.p) * c.rebateBp, 10000)) else 0))
}
predicate FillsOk(c: Cfg, maker: bool, combo: bool, f: seq<Fill>) requires Usable(c) { forall i | 0 <= i < |f| :: FillOk(c, maker, combo, f, i) }
function CheckOf(reported: Opt, fee: int): Check { if reported.None? then Unchecked else if fee == IntOf(reported) then Match else if fee < IntOf(reported) then Over else Under }
predicate GoodLabel(v: J) { v.JStr? && 1 <= |v.s| <= 64 && !IdentifierLike(v.s) }
// What the input of an accepted order must look like.
predicate ShapeOk(raw: J) {
  (Get(raw, "kind").None? || Is(Get(raw, "kind"), "standard") || Is(Get(raw, "kind"), "combo")) &&
  (Get(raw, "outcomes").Some? ==> var v := Get(raw, "outcomes").v; v.JArr? && |v.a| >= 2 && forall i | 0 <= i < |v.a| :: GoodLabel(v.a[i])) &&
  (Is(Get(raw, "kind"), "combo") ==> var v := Get(raw, "legs"); v.Some? && v.v.JArr? && |v.v.a| >= 1)
}
predicate OrderOk(c: Cfg, raw: J, o: Order) requires Usable(c) {
  ShapeOk(raw) &&
  o.name == Str(Get(raw, "order_label")) && 1 <= |o.name| <= 64 && !IdentifierLike(o.name) &&
  Is(Get(raw, "role"), if o.maker then "maker" else "taker") && (o.combo <==> Is(Get(raw, "kind"), "combo")) &&
  |o.fills| >= 1 && FillsOk(c, o.maker, o.combo, o.fills) &&
  o.fee == NetTo(o.fills, |o.fills|) && o.trades == TradeTo(o.fills, |o.fills|) && o.rebates == RebateTo(o.fills, |o.fills|) &&
  o.carry == Carried(c, o.fills) && o.conserved && o.reported == Get(raw, "reported_fee_minor") &&
  (o.reported.Some? ==> IsInt(o.reported) && IntOf(o.reported) >= 0) && o.check == CheckOf(o.reported, o.fee)
}
function FeeTo(o: seq<Order>, n: nat): int requires n <= |o| { if n == 0 then 0 else FeeTo(o, n - 1) + o[n - 1].fee }
function CountTo(o: seq<Order>, n: nat): int requires n <= |o| { if n == 0 then 0 else CountTo(o, n - 1) + |o[n - 1].fills| }
function InputOrders(pp: J): seq<J> { var v := Get(pp, "orders"); if v.Some? && v.v.JArr? then v.v.a else [] }

lemma Stable(a: seq<Fill>, b: seq<Fill>, n: nat)
  requires n <= |a|
  ensures Held(a + b, n) == Held(a, n) && NetTo(a + b, n) == NetTo(a, n) && TradeTo(a + b, n) == TradeTo(a, n) && RebateTo(a + b, n) == RebateTo(a, n)
{ if n > 0 { Stable(a, b, n - 1); assert (a + b)[n - 1] == a[n - 1]; } }
lemma Extend(c: Cfg, maker: bool, combo: bool, a: seq<Fill>, x: Fill)
  requires Usable(c) && FillsOk(c, maker, combo, a) && FillOk(c, maker, combo, a + [x], |a|)
  ensures FillsOk(c, maker, combo, a + [x])
{
  forall i | 0 <= i < |a + [x]| ensures FillOk(c, maker, combo, a + [x], i) {
    if i < |a| {
      assert FillOk(c, maker, combo, a, i);
      Stable(a, [x], i);
      assert (a + [x])[i] == a[i];
      hide TradeOf, CurveFee, Quot, Rem, Held;
    }
  }
}
lemma RoundIs(c: Cfg, num: int, den: int)
  requires den > 0 && c.fillUnit >= 1
  ensures RoundFee(num, den, c) == Rounded(c, num, den)
{
}
lemma TradeIs(c: Cfg, maker: bool, combo: bool, q: int, p: int)
  requires Usable(c)
  ensures TradeFee(c, maker, combo, q, p) == TradeOf(c, maker, combo, q, p)
{
  hide U, RoundFee, Rounded, Quot;
  forall n: int, d: int | d > 0 ensures RoundFee(n, d, c) == Rounded(c, n, d) { RoundIs(c, n, d); }
}
lemma CurveIs(c: Cfg, q: int, p: int)
  requires Usable(c) && c.family == "rebate_share"
  ensures var raw := Raw(c, c.taker, q, p); (if raw.den <= 0 then 0 else RoundFee(raw.num, raw.den, c)) == CurveFee(c, c.taker, q, p)
{
}
lemma PriceIs(c: Cfg, maker: bool, combo: bool, q: int, p: int, a: seq<Fill>, carry: int)
  requires Usable(c) && 1 <= q <= 1000000000 && 1 <= p <= 999999 && carry == Carried(c, a)
  ensures var s := Price(c, maker, combo, q, p, carry); FillOk(c, maker, combo, a + [s.fill], |a|) && s.carry == Carried(c, a + [s.fill]) && s.fill.q == q && s.fill.p == p
{
  hide TradeFee, TradeOf, CurveFee, RoundFee, U, Raw, Quot, Rem;
  var s := Price(c, maker, combo, q, p, carry);
  Stable(a, [s.fill], |a|);
  assert (a + [s.fill])[|a|] == s.fill;
  TradeIs(c, maker, combo, q, p);
  if c.family == "rebate_share" { CurveIs(c, q, p); }
}
predicate AccOk(c: Cfg, maker: bool, combo: bool, a: Acc) requires Usable(c) { FillsOk(c, maker, combo, a.fills) && a.carry == Carried(c, a.fills) }
lemma FillsKeep(c: Cfg, maker: bool, combo: bool, fs: seq<J>, i: nat, at: str, acc: Acc)
  requires Usable(c) && i <= |fs| && AccOk(c, maker, combo, acc) && acc.total <= 500
  ensures var r := Fills(c, maker, combo, fs, i, at, acc); r.Go? ==> AccOk(c, maker, combo, r.a) && r.a.total == acc.total + |fs| - i && r.a.total <= 500 && |r.a.fills| == |acc.fills| + |fs| - i
  decreases |fs| - i
{
  if i < |fs| {
    var f := if Truthy(Some(fs[i])) then fs[i] else JObj([]);
    if GoodContracts(f) && GoodPrice(f) && acc.total + 1 <= 500 {
      var q := IntOf(Prop(f, "contracts")); var p := IntOf(Prop(f, "price_micro"));
      var step := Price(c, maker, combo, q, p, acc.carry);
      PriceIs(c, maker, combo, q, p, acc.fills, acc.carry);
      Extend(c, maker, combo, acc.fills, step.fill);
      FillsKeep(c, maker, combo, fs, i + 1, at, Acc(acc.fills + [step.fill], step.carry, acc.total + 1));
    }
  }
  hide Price, FillOk, U, NatStr, Truthy, GoodContracts, GoodPrice, Held;
  reveal Truthy, GoodContracts, GoodPrice;
}
lemma GroupsKeep(c: Cfg, maker: bool, combo: bool, gs: seq<Group>, acc: Acc)
  requires Usable(c) && AccOk(c, maker, combo, acc) && acc.total <= 500
  ensures var r := Groups(c, maker, combo, gs, acc); r.Go? ==> AccOk(c, maker, combo, r.a) && r.a.total - acc.total == |r.a.fills| - |acc.fills| && r.a.total <= 500 && |r.a.fills| >= |acc.fills| + |gs|
  decreases |gs|
{
  if |gs| > 0 {
    var g := gs[0];
    if g.fills.Some? && g.fills.v.JArr? && |g.fills.v.a| >= 1 {
      FillsKeep(c, maker, combo, g.fills.v.a, 0, g.at, acc);
      var r := Fills(c, maker, combo, g.fills.v.a, 0, g.at, acc);
      if r.Go? { GroupsKeep(c, maker, combo, gs[1..], r.a); }
    }
  }
  hide Fills, AccOk, U;
}
// The model adds front to back, the statements back to front.
lemma Front(f: seq<Fill>)
  ensures SumNet(f) == NetTo(f, |f|) && SumTrade(f) == TradeTo(f, |f|) && SumRebate(f) == RebateTo(f, |f|)
  decreases |f|
{
  if |f| > 0 {
    Front(f[1..]);
    Shift(f, |f| - 1);
  }
}
lemma Shift(f: seq<Fill>, n: nat)
  requires |f| > 0 && n <= |f| - 1
  ensures NetTo(f, n + 1) == f[0].net + NetTo(f[1..], n) && TradeTo(f, n + 1) == f[0].trade + TradeTo(f[1..], n) && RebateTo(f, n + 1) == f[0].rebate + RebateTo(f[1..], n)
{ if n > 0 { Shift(f, n - 1); assert f[1..][n - 1] == f[n]; } }
lemma Conserve(c: Cfg, maker: bool, combo: bool, f: seq<Fill>, n: nat)
  requires Usable(c) && FillsOk(c, maker, combo, f) && n <= |f|
  ensures NetTo(f, n) == TradeTo(f, n) + Held(f, n)
  ensures !c.acc ==> Held(f, n) == -RebateTo(f, n) && (!(c.family == "rebate_share" && maker) ==> RebateTo(f, n) == 0)
{
  if n > 0 { Conserve(c, maker, combo, f, n - 1); assert FillOk(c, maker, combo, f, n - 1); }
  hide TradeOf, CurveFee, Quot, Rem, FillsOk;
  reveal FillsOk;
}
lemma Labels(os: seq<J>, k: nat, oi: nat)
  requires k <= |os| && |LabelRef(os, k, oi)| == 0
  ensures forall i | k <= i < |os| :: GoodLabel(os[i])
  decreases |os| - k
{ if k < |os| { Labels(os, k + 1, oi); } }
lemma OneIs(c: Cfg, raw: J, oi: nat, total: int)
  requires Usable(c) && total <= 500
  ensures var r := OneOrder(c, raw, oi, total); r.Good? ==> OrderOk(c, raw, r.o) && r.total == total + |r.o.fills| && r.total <= 500
{
  var r := OneOrder(c, raw, oi, total);
  if r.Good? {
    var o := if Truthy(Some(raw)) then raw else JObj([]);
    assert forall k :: Get(raw, k) == Get(o, k);
    var maker := Is(Get(o, "role"), "maker");
    var combo := Is(Get(o, "kind"), "combo");
    var legs := Get(o, "legs");
    var gs := if combo then LegGroups(legs.v.a, oi) else [Group(Get(o, "fills"), At(oi, ".fills"))];
    var start := Acc([], 0, total);
    GroupsKeep(c, maker, combo, gs, start);
    var g := Groups(c, maker, combo, gs, start);
    Front(g.a.fills);
    Conserve(c, maker, combo, g.a.fills, |g.a.fills|);
    assert r.o.fills == g.a.fills;
    var out := Get(o, "outcomes");
    if out.Some? { Labels(out.v.a, 0, oi); }
    assert ShapeOk(raw);
  }
  hide Groups, FillOk, U, IdentifierLike, NatStr, SumNet, SumTrade, SumRebate, Held, NetTo, TradeTo, RebateTo, LabelRef;
}
lemma RunIs(c: Cfg, os: seq<J>, i: nat, total: int, done: seq<Order>)
  requires Usable(c) && i <= |os| && |done| == i && total == CountTo(done, i) && total <= 500
  requires forall k | 0 <= k < i :: OrderOk(c, os[k], done[k])
  ensures var r := Orders(c, os, i, total, done); r.Run? ==> |r.orders| == |os| && (forall k | 0 <= k < |os| :: OrderOk(c, os[k], r.orders[k])) && CountTo(r.orders, |os|) <= 500
  decreases |os| - i
{
  if i < |os| {
    var r := OneOrder(c, os[i], i, total);
    if r.Good? {
      OneIs(c, os[i], i, total);
      var next := done + [r.o];
      CountStable(done, [r.o], i);
      assert next[i] == r.o;
      forall k | 0 <= k < i + 1 ensures OrderOk(c, os[k], next[k]) { if k < i { assert next[k] == done[k]; } }
      RunIs(c, os, i + 1, r.total, next);
    }
  }
  hide OneOrder, OrderOk;
}
lemma CountStable(a: seq<Order>, b: seq<Order>, n: nat)
  requires n <= |a|
  ensures CountTo(a + b, n) == CountTo(a, n)
{ if n > 0 { CountStable(a, b, n - 1); assert (a + b)[n - 1] == a[n - 1]; } }
lemma FrontFee(o: seq<Order>)
  ensures TotalFee(o) == FeeTo(o, |o|)
  decreases |o|
{ if |o| > 0 { FrontFee(o[1..]); ShiftFee(o, |o| - 1); } }
lemma ShiftFee(o: seq<Order>, n: nat)
  requires |o| > 0 && n <= |o| - 1
  ensures FeeTo(o, n + 1) == o[0].fee + FeeTo(o[1..], n)
{ if n > 0 { ShiftFee(o, n - 1); assert o[1..][n - 1] == o[n]; } }
lemma Ready_(pp: J)
  ensures var k := Config(pp); k.Ready? ==> Usable(k.c) && k.c.asOf == Str(Get(pp, "as_of")) && k.c.profile == Str(Get(pp, "profile"))
{ hide U, CalendarDate, Select, GoodRow, AtMost; }
lemma DoneIs(pp: J)
  ensures Model(pp).Done? ==> (Config(pp).Ready? && Config(pp).c == Model(pp).c && Usable(Model(pp).c) && 1 <= |InputOrders(pp)| <= 100)
  ensures Model(pp).Done? ==> (var o := Model(pp); |o.orders| == |InputOrders(pp)| && (forall k | 0 <= k < |o.orders| :: OrderOk(o.c, InputOrders(pp)[k], o.orders[k])) && CountTo(o.orders, |o.orders|) <= 500)
  ensures Model(pp).Done? ==> (var o := Model(pp); o.total == FeeTo(o.orders, |o.orders|) && o.netSum == o.total && o.conserved)
{
  if !Model(pp).Done? { return; }
  Ready_(pp);
  var k := Config(pp);
  assert 1 <= |InputOrders(pp)| <= 100 by { hide U, CalendarDate, Select, GoodRow, AtMost, Shipped, FromRow; }
  RunIs(k.c, InputOrders(pp), 0, 0, []);
  var run := Orders(k.c, InputOrders(pp), 0, 0, []);
  FrontFee(run.orders);
  hide Config, Orders, OrderOk, TotalFee, FeeTo, CountTo, U;
}
lemma Venues(pp: J)
  requires Config(pp).Ready?
  ensures var c := Config(pp).c; var d := Str(Get(pp, "as_of")); CalendarDate(d) && c.shipped == (Str(Get(pp, "profile")) != U("generic"))
  ensures var c := Config(pp).c; Str(Get(pp, "profile")) == U("kalshi") ==> c.taker == Ratio(7, 100) && c.makerStd == Ratio(0, 1) && c.makerCombo == Ratio(7, 200) && c.mult == Ratio(1, 1) && c.ceil && c.fillUnit == 1 && c.floorMin == 0 && c.acc && !c.usCombo && c.family == "multiplier"
  ensures var c := Config(pp).c; var b := Get(pp, "balance_precision_micro"); Str(Get(pp, "profile")) == U("kalshi") ==> c.orderUnit == (if b.Some? && b.v.JNum? && b.v.r == 100.0 then 100 else 10000)
  ensures var c := Config(pp).c; Str(Get(pp, "profile")) == U("polymarket_global") ==> c.taker == CategoryTheta(c.category) && c.makerStd == Ratio(0, 1) && c.makerCombo == Ratio(0, 1) && !c.ceil && c.fillUnit == 10 && c.floorMin == 10 && c.orderUnit == 0 && !c.acc && c.family == "parabolic"
  ensures var c := Config(pp).c; var d := Str(Get(pp, "as_of")); Str(Get(pp, "profile")) == U("polymarket_us") ==> c.taker == (if AtMost(d, U("2026-07-06")) then Ratio(5, 100) else if AtMost(U("2026-07-07"), d) && AtMost(d, U("2026-09-16")) then Ratio(6, 100) else Ratio(695, 10000))
  ensures var c := Config(pp).c; var d := Str(Get(pp, "as_of")); Str(Get(pp, "profile")) == U("polymarket_us") ==> (c.usCombo <==> AtMost(U("2026-09-25"), d)) && c.makerStd == Ratio(0, 1) && c.makerCombo == Ratio(0, 1) && c.ceil && c.fillUnit == 10 && c.floorMin == 0 && c.orderUnit == 0 && !c.acc
{
  assert U("kalshi") != U("generic") && U("polymarket_us") != U("generic") && U("polymarket_global") != U("generic") by { assert U("kalshi")[0] != U("generic")[0] && U("polymarket_us")[0] != U("generic")[0] && U("polymarket_global")[0] != U("generic")[0]; }
  assert U("kalshi")[0] != U("polymarket_us")[0] && |U("polymarket_global")| != |U("polymarket_us")|;
  hide CalendarDate, Select, GoodRow, AtMost;
}
method TwinCompute(pp: J) returns (o: Out)
  ensures o.Fault_? <==> Config(pp).Threw?
  ensures o.Done? ==> Config(pp).Ready? && Config(pp).c == o.c && Usable(o.c)
  ensures o.Done? ==> 1 <= |InputOrders(pp)| <= 100 && |o.orders| == |InputOrders(pp)|
  ensures o.Done? ==> Usable(o.c) && |o.orders| == |InputOrders(pp)| && forall k | 0 <= k < |o.orders| :: OrderOk(o.c, InputOrders(pp)[k], o.orders[k])
  ensures o.Done? ==> CountTo(o.orders, |o.orders|) <= 500
  ensures o.Done? ==> o.total == FeeTo(o.orders, |o.orders|)
  ensures o.Done? ==> o.netSum == o.total
  ensures o.Done? ==> o.conserved
  ensures o.Done? ==> var p := Str(Get(pp, "profile")); p == U("kalshi") || p == U("polymarket_global") || p == U("polymarket_us") || p == U("generic")
  ensures o.Done? ==> o.c.floorMin >= 0 && o.c.fillUnit >= 1 && o.c.orderUnit >= 0
  ensures o.Done? && Str(Get(pp, "profile")) == U("kalshi") ==> o.c.taker == Ratio(7, 100) && o.c.makerStd == Ratio(0, 1) && o.c.makerCombo == Ratio(7, 200) && o.c.mult == Ratio(1, 1) && o.c.ceil && o.c.fillUnit == 1 && o.c.floorMin == 0 && o.c.acc && !o.c.usCombo && o.c.family == "multiplier"
  ensures o.Done? && Str(Get(pp, "profile")) == U("kalshi") ==> o.c.orderUnit == (if Get(pp, "balance_precision_micro").Some? && Get(pp, "balance_precision_micro").v.JNum? && Get(pp, "balance_precision_micro").v.r == 100.0 then 100 else 10000)
  ensures o.Done? && Str(Get(pp, "profile")) == U("polymarket_global") ==> o.c.taker == CategoryTheta(o.c.category) && o.c.makerStd == Ratio(0, 1) && o.c.makerCombo == Ratio(0, 1) && !o.c.ceil && o.c.fillUnit == 10 && o.c.floorMin == 10 && o.c.orderUnit == 0 && !o.c.acc && o.c.family == "parabolic"
  ensures o.Done? && Str(Get(pp, "profile")) == U("polymarket_us") ==> o.c.taker == (if AtMost(Str(Get(pp, "as_of")), U("2026-07-06")) then Ratio(5, 100) else if AtMost(U("2026-07-07"), Str(Get(pp, "as_of"))) && AtMost(Str(Get(pp, "as_of")), U("2026-09-16")) then Ratio(6, 100) else Ratio(695, 10000))
  ensures o.Done? && Str(Get(pp, "profile")) == U("polymarket_us") ==> (o.c.usCombo <==> AtMost(U("2026-09-25"), Str(Get(pp, "as_of")))) && o.c.makerStd == Ratio(0, 1) && o.c.makerCombo == Ratio(0, 1) && o.c.ceil && o.c.fillUnit == 10 && o.c.floorMin == 0 && o.c.orderUnit == 0 && !o.c.acc
{
  o := Model(pp);
  Ready_(pp);
  if o.Done? { DoneIs(pp); Venues(pp); }
  else { assert Config(pp).Ready? ==> Usable(Config(pp).c); }
  hide *;
}
method AssertSpec(pp: J) {
  hide *;
  var o := TwinCompute(pp);
  assert o.Fault_? <==> Config(pp).Threw?;
  assert o.Done? ==> Config(pp).Ready? && Config(pp).c == o.c && Usable(o.c);
  assert o.Done? ==> 1 <= |InputOrders(pp)| <= 100 && |o.orders| == |InputOrders(pp)|;
  assert o.Done? ==> Usable(o.c) && |o.orders| == |InputOrders(pp)| && forall k | 0 <= k < |o.orders| :: OrderOk(o.c, InputOrders(pp)[k], o.orders[k]);
  assert o.Done? ==> CountTo(o.orders, |o.orders|) <= 500;
  assert o.Done? ==> o.total == FeeTo(o.orders, |o.orders|);
  assert o.Done? ==> o.netSum == o.total;
  assert o.Done? ==> o.conserved;
  assert o.Done? ==> var p := Str(Get(pp, "profile")); p == U("kalshi") || p == U("polymarket_global") || p == U("polymarket_us") || p == U("generic");
  assert o.Done? ==> o.c.floorMin >= 0 && o.c.fillUnit >= 1 && o.c.orderUnit >= 0;
  assert o.Done? && Str(Get(pp, "profile")) == U("kalshi") ==> o.c.taker == Ratio(7, 100) && o.c.makerStd == Ratio(0, 1) && o.c.makerCombo == Ratio(7, 200) && o.c.mult == Ratio(1, 1) && o.c.ceil && o.c.fillUnit == 1 && o.c.floorMin == 0 && o.c.acc && !o.c.usCombo && o.c.family == "multiplier";
  assert o.Done? && Str(Get(pp, "profile")) == U("kalshi") ==> o.c.orderUnit == (if Get(pp, "balance_precision_micro").Some? && Get(pp, "balance_precision_micro").v.JNum? && Get(pp, "balance_precision_micro").v.r == 100.0 then 100 else 10000);
  assert o.Done? && Str(Get(pp, "profile")) == U("polymarket_global") ==> o.c.taker == CategoryTheta(o.c.category) && o.c.makerStd == Ratio(0, 1) && o.c.makerCombo == Ratio(0, 1) && !o.c.ceil && o.c.fillUnit == 10 && o.c.floorMin == 10 && o.c.orderUnit == 0 && !o.c.acc && o.c.family == "parabolic";
  assert o.Done? && Str(Get(pp, "profile")) == U("polymarket_us") ==> o.c.taker == (if AtMost(Str(Get(pp, "as_of")), U("2026-07-06")) then Ratio(5, 100) else if AtMost(U("2026-07-07"), Str(Get(pp, "as_of"))) && AtMost(Str(Get(pp, "as_of")), U("2026-09-16")) then Ratio(6, 100) else Ratio(695, 10000));
  assert o.Done? && Str(Get(pp, "profile")) == U("polymarket_us") ==> (o.c.usCombo <==> AtMost(U("2026-09-25"), Str(Get(pp, "as_of")))) && o.c.makerStd == Ratio(0, 1) && o.c.makerCombo == Ratio(0, 1) && o.c.ceil && o.c.fillUnit == 10 && o.c.floorMin == 0 && o.c.orderUnit == 0 && !o.c.acc;
}
lemma ExampleRead()
{
  assert Below([49], [50]) && !Below([50], [49]) && Below([49], [49, 48]) && AtMost([49], [49]) && !Below([49], []);
  assert Leap(2024) && Leap(2000) && !Leap(1900) && !Leap(2025) && DaysIn(2024, 2) == 29 && DaysIn(2025, 2) == 28 && DaysIn(2025, 4) == 30 && DaysIn(2025, 6) == 30 && DaysIn(2025, 9) == 30 && DaysIn(2025, 11) == 30 && DaysIn(2025, 12) == 31;
  assert Hex(65) && Hex(70) && !Hex(71) && Hex(97) && Hex(102) && !Hex(103) && Digit(48) && Digit(57) && !Digit(47) && !Digit(58);
  assert Quot(-7, 2) == -3 && Quot(7, 2) == 3 && Rem(-7, 2) == -1 && Rem(7, 2) == 1;
  assert CeilDiv(7, 2) == 4 && CeilDiv(6, 2) == 3 && HalfUpDiv(5, 2) == 3 && HalfUpDiv(4, 3) == 1;
}
lemma ExampleTable()
{
  assert Num2(2, 9) == 29;
  assert DigitRun([], 12) && !DigitRun([], 11) && DigitRun([49], 11) && !DigitRun([97], 11);
}
lemma ExampleBounds()
{
  assert Near(9007199254740992) == 9007199254740992 && Near(9007199254740993) == 9007199254740992 && Near(9007199254740995) == 9007199254740996 && Near(9007199254740994) == 9007199254740994;
  assert CalendarDate([50, 48, 50, 54, 45, 49, 50, 45, 51, 49]) && !CalendarDate([50, 48, 50, 54, 45, 49, 51, 45, 48, 49]);
  assert CalendarDate([50, 48, 50, 52, 45, 48, 50, 45, 50, 57]) && !CalendarDate([50, 48, 50, 53, 45, 48, 50, 45, 50, 57]);
  assert Space(9) && Space(13) && !Space(8) && !Space(14) && Space(32) && Space(160) && Space(5760) && Space(8192) && Space(8202) && !Space(8203) && Space(8232) && Space(8233) && Space(8239) && Space(8287) && Space(12288) && Space(65279) && !Space(65);
}
lemma ExampleFields()
{
  var k := U("price_micro");
  assert GoodPrice(JObj([(k, JNum(1.0, []))])) && GoodPrice(JObj([(k, JNum(999999.0, []))])) && !GoodPrice(JObj([(k, JNum(0.0, []))])) && !GoodPrice(JObj([(k, JNum(1000000.0, []))]));
  assert LabelRef([JStr([97])], 0, 0) == [];
}
