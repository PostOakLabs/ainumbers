// Model of compute() in chaingraph/kernels/858-fill-quality-summary.kernel.mjs.
// The whole of policy_parameters goes in as one JSON value; every text is a sequence of
// UTF-16 code units. All arithmetic is on exact integers, as the kernel's BigInt is.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype Maybe = Nothing | Just(n: int)
type Str = seq<int>
type Err = (Str, Str)

datatype Out =
  | Refused(errs: seq<Err>, warnings: seq<Str>)
  | Ok(side: Str, currency: Str, exponent: int, priceDecimals: int, window: Str, fillsCount: int,
       filled: int, unfilled: int, complete: bool, pqSum: int, vwap: int, residual: int,
       fillRate: Str, participation: Str, auctionShare: Str, cancelRatio: Str, orderToTrade: Str,
       warnings: seq<Str>)

function U(t: string): Str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

const TOOL_ID: Str := U("858-fill-quality-summary")
const MAX_FILLS: int := 5000
const MAX_DIGITS: int := 30

const F_PP: Str := U("policy_parameters")
const F_SIDE: Str := U("order_side")
const F_TARGET: Str := U("order_target_qty")
const F_CURRENCY: Str := U("currency")
const F_PD: Str := U("price_decimals")
const F_MARKET: Str := U("market_volume_shares")
const F_WINDOW: Str := U("market_volume_window")
const F_FILLS: Str := U("fills")
const F_ORDERS: Str := U("orders_placed")
const F_CANCELS: Str := U("cancels")
const F_FILLED: Str := U("filled_qty")
const K_FILL_ID: Str := U("fill_id")
const K_SIDE: Str := U("side")
const K_PRICE: Str := U("price")
const K_QTY: Str := U("quantity_shares")
const K_VENUE: Str := U("venue_type")

const C_NOT_AN_OBJECT: Str := U("NOT_AN_OBJECT")
const C_MISSING: Str := U("MISSING")
const C_NOT_ALLOWED: Str := U("NOT_ALLOWED")
const C_NAIS: Str := U("NOT_AN_INTEGER_STRING")
const C_NOT_POSITIVE: Str := U("NOT_POSITIVE")
const C_UNKNOWN_CURRENCY: Str := U("UNKNOWN_CURRENCY")
const C_PD_RANGE: Str := U("OUT_OF_RANGE_0_TO_8")
const C_NOT_NE_STRING: Str := U("NOT_A_NON_EMPTY_STRING")
const C_NOT_AN_ARRAY: Str := U("NOT_AN_ARRAY")
const C_EMPTY: Str := U("EMPTY")
const C_TOO_MANY: Str := U("TOO_MANY")
const C_DUPLICATE: Str := U("DUPLICATE")
const C_SIDE_MISMATCH: Str := U("SIDE_MISMATCH")
const C_CURRENCY_MISMATCH: Str := U("CURRENCY_MISMATCH")
const C_NOT_A_STRING: Str := U("NOT_A_STRING")
const C_BELOW_FILLS_COUNT: Str := U("BELOW_FILLS_COUNT")
const C_ABOVE_ORDERS: Str := U("ABOVE_ORDERS_PLACED")
const C_ABOVE_TARGET: Str := U("ABOVE_ORDER_TARGET")
const C_BELOW_FILLED: Str := U("BELOW_FILLED_QTY")
const C_ABOVE_MARKET: Str := U("ABOVE_MARKET_VOLUME")

const W_REFUSED: Str := U("INPUT_REFUSED")
const W_INCOMPLETE: Str := U("ORDER_INCOMPLETE")

const V_BUY: Str := U("buy")
const V_SELL: Str := U("sell")
const V_AUCTION: Str := U("auction")
const V_CONTINUOUS: Str := U("continuous")
const S_FILLS_LB: Str := U("fills[")
const S_RB: Str := U("]")
const S_DOT_FILL_ID: Str := U(".fill_id")
const S_DOT_SIDE: Str := U(".side")
const S_DOT_CURRENCY: Str := U(".currency")
const S_DOT_PRICE: Str := U(".price")
const S_DOT_QTY: Str := U(".quantity_shares")
const S_DOT_VENUE: Str := U(".venue_type")

// ISO 4217 minor-unit exponents, the kernel's closed table.
function CurrencyExp(c: Str): Maybe
{
  if c == U("USD") then Just(2) else if c == U("EUR") then Just(2) else if c == U("GBP") then Just(2) else if c == U("CHF") then Just(2)
  else if c == U("JPY") then Just(0) else if c == U("BHD") then Just(3) else if c == U("KWD") then Just(3) else if c == U("OMR") then Just(3)
  else if c == U("TND") then Just(3) else if c == U("JOD") then Just(3) else if c == U("IQD") then Just(3) else if c == U("LYD") then Just(3)
  else Nothing
}

function Lookup(o: seq<(Str, J)>, k: Str): Opt
{
  if |o| == 0 then None else if o[0].0 == k then Some(o[0].1) else Lookup(o[1..], k)
}
function Field(j: J, k: Str): Opt { if j.JObj? then Lookup(j.o, k) else None }
predicate IsNull(x: Opt) { x == None || x == Some(JNull) }

predicate AllDigits(s: Str) { |s| == 0 || (48 <= s[0] <= 57 && AllDigits(s[1..])) }
function DigitsValue(s: Str): int
{
  if |s| == 0 then 0 else DigitsValue(s[..|s| - 1]) * 10 + (s[|s| - 1] - 48)
}
// parseUint: a text of 1 to 30 units matching ^(0|[1-9][0-9]*)$, else no value.
function ParseUint(x: Opt): Maybe
{
  if x.Some? && x.v.JStr? && 0 < |x.v.s| <= MAX_DIGITS && ((x.v.s[0] == 48 && |x.v.s| == 1) || (49 <= x.v.s[0] <= 57 && AllDigits(x.v.s[1..])))
  then Just(DigitsValue(x.v.s)) else Nothing
}

function NatText(n: nat): Str { if n < 10 then [48 + n] else NatText(n / 10) + [48 + n % 10] }
function Fmt2(x: nat): Str { NatText(x / 100) + [46] + (if x % 100 < 10 then [48] else []) + NatText(x % 100) }
// Integer division rounded half away from zero, for n >= 0 and d > 0.
function RDiv(n: int, d: int): nat { if d <= 0 || n < 0 then 0 else (2 * n + d) / (2 * d) }

predicate IsSide(x: Opt) { x == Some(JStr(V_BUY)) || x == Some(JStr(V_SELL)) }
predicate IsVenue(x: Opt) { x == Some(JStr(V_AUCTION)) || x == Some(JStr(V_CONTINUOUS)) }

function UintErrs(name: Str, x: Opt): seq<Err>
{
  if IsNull(x) then [(name, C_MISSING)]
  else if ParseUint(x).Nothing? then [(name, C_NAIS)]
  else if ParseUint(x).n <= 0 then [(name, C_NOT_POSITIVE)]
  else []
}
function PosValue(x: Opt): Maybe
{
  if !IsNull(x) && ParseUint(x).Just? && ParseUint(x).n > 0 then ParseUint(x) else Nothing
}

function SideErrs(o: J): seq<Err>
{
  var s := Field(o, F_SIDE);
  if IsNull(s) then [(F_SIDE, C_MISSING)] else if !IsSide(s) then [(F_SIDE, C_NOT_ALLOWED)] else []
}
predicate CurrencyOk(c: Opt) { c.Some? && c.v.JStr? && CurrencyExp(c.v.s).Just? }
function CurrencyErrs(o: J): seq<Err>
{
  var c := Field(o, F_CURRENCY);
  if IsNull(c) then [(F_CURRENCY, C_MISSING)] else if !CurrencyOk(c) then [(F_CURRENCY, C_UNKNOWN_CURRENCY)] else []
}
predicate PdOk(p: Opt) { p.Some? && p.v.JStr? && |p.v.s| == 1 && 48 <= p.v.s[0] <= 56 }
function PdErrs(o: J): seq<Err>
{
  var p := Field(o, F_PD);
  if !IsNull(p) && !PdOk(p) then [(F_PD, C_PD_RANGE)] else []
}
function WindowErrs(o: J): seq<Err>
{
  var w := Field(o, F_WINDOW);
  if IsNull(w) then [(F_WINDOW, C_MISSING)] else if !(w.v.JStr? && |w.v.s| > 0) then [(F_WINDOW, C_NOT_NE_STRING)] else []
}

predicate ValidId(f: J) { var id := Field(f, K_FILL_ID); id.Some? && id.v.JStr? && |id.v.s| > 0 }
function FillAt(i: nat): Str { S_FILLS_LB + NatText(i) + S_RB }

// The errors of one fill that is an object, in the kernel's order: id, side, currency, price,
// quantity, venue.
function IdErrs(f: J, at: Str, seen: seq<Str>): seq<Err>
{
  if !ValidId(f) then [(at + S_DOT_FILL_ID, C_NOT_NE_STRING)] else if Field(f, K_FILL_ID).v.s in seen then [(at + S_DOT_FILL_ID, C_DUPLICATE)] else []
}
function FillSideErrs(f: J, at: Str, side: Opt): seq<Err>
{
  var fs := Field(f, K_SIDE);
  if IsSide(side) then (if fs != side then [(at + S_DOT_SIDE, C_SIDE_MISMATCH)] else []) else if !IsSide(fs) then [(at + S_DOT_SIDE, C_NOT_ALLOWED)] else []
}
function FillCurErrs(f: J, at: Str, cur: Opt): seq<Err>
{
  var fc := Field(f, F_CURRENCY);
  if CurrencyOk(cur) then (if fc != cur then [(at + S_DOT_CURRENCY, C_CURRENCY_MISMATCH)] else []) else if !(fc.Some? && fc.v.JStr?) then [(at + S_DOT_CURRENCY, C_NOT_A_STRING)] else []
}
function PosErrs(name: Str, x: Opt): seq<Err>
{
  if ParseUint(x).Nothing? then [(name, C_NAIS)] else if ParseUint(x).n <= 0 then [(name, C_NOT_POSITIVE)] else []
}
function VenueErrs(f: J, at: Str): seq<Err>
{
  var vt := Field(f, K_VENUE);
  if IsNull(vt) then [(at + S_DOT_VENUE, C_MISSING)] else if !IsVenue(vt) then [(at + S_DOT_VENUE, C_NOT_ALLOWED)] else []
}
function ObjFillErrs(f: J, i: nat, seen: seq<Str>, side: Opt, cur: Opt): seq<Err>
{
  var at := FillAt(i);
  IdErrs(f, at, seen) + FillSideErrs(f, at, side) + FillCurErrs(f, at, cur) + PosErrs(at + S_DOT_PRICE, Field(f, K_PRICE))
  + PosErrs(at + S_DOT_QTY, Field(f, K_QTY)) + VenueErrs(f, at)
}
function NextSeen(f: J, seen: seq<Str>): seq<Str>
{
  if f.JObj? && ValidId(f) && Field(f, K_FILL_ID).v.s !in seen then seen + [Field(f, K_FILL_ID).v.s] else seen
}
function FillErrs(a: seq<J>, i: nat, seen: seq<Str>, side: Opt, cur: Opt): seq<Err>
  decreases |a| - i
{
  if i >= |a| then [] else
  (if a[i].JObj? then ObjFillErrs(a[i], i, seen, side, cur) else [(FillAt(i), C_NOT_AN_OBJECT)]) + FillErrs(a, i + 1, NextSeen(a[i], seen), side, cur)
}

predicate Processed(o: J)
{
  var fl := Field(o, F_FILLS);
  fl.Some? && fl.v.JArr? && 0 < |fl.v.a| <= MAX_FILLS
}
function FillsOf(o: J): seq<J> { if Processed(o) then Field(o, F_FILLS).v.a else [] }
function FillsErrs(o: J): seq<Err>
{
  var fl := Field(o, F_FILLS);
  if IsNull(fl) then [(F_FILLS, C_MISSING)]
  else if !fl.v.JArr? then [(F_FILLS, C_NOT_AN_ARRAY)]
  else if |fl.v.a| == 0 then [(F_FILLS, C_EMPTY)]
  else if |fl.v.a| > MAX_FILLS then [(F_FILLS, C_TOO_MANY)]
  else FillErrs(fl.v.a, 0, [], Field(o, F_SIDE), Field(o, F_CURRENCY))
}
predicate FillsClean(o: J) { Processed(o) && FillErrs(FillsOf(o), 0, [], Field(o, F_SIDE), Field(o, F_CURRENCY)) == [] }

// What a fill adds to the running sums: only a fill with a positive price and quantity and a
// known venue adds, as in the kernel.
predicate Adds(f: J)
{
  f.JObj? && ParseUint(Field(f, K_PRICE)).Just? && ParseUint(Field(f, K_PRICE)).n > 0
  && ParseUint(Field(f, K_QTY)).Just? && ParseUint(Field(f, K_QTY)).n > 0 && IsVenue(Field(f, K_VENUE))
}
function SumQty(a: seq<J>): int { if |a| == 0 then 0 else (if Adds(a[0]) then ParseUint(Field(a[0], K_QTY)).n else 0) + SumQty(a[1..]) }
function SumPQ(a: seq<J>): int
{
  if |a| == 0 then 0 else (if Adds(a[0]) then ParseUint(Field(a[0], K_PRICE)).n * ParseUint(Field(a[0], K_QTY)).n else 0) + SumPQ(a[1..])
}
function SumAuction(a: seq<J>): int
{
  if |a| == 0 then 0 else (if Adds(a[0]) && Field(a[0], K_VENUE) == Some(JStr(V_AUCTION)) then ParseUint(Field(a[0], K_QTY)).n else 0) + SumAuction(a[1..])
}
function Filled(o: J): int { if FillsClean(o) then SumQty(FillsOf(o)) else 0 }

predicate OrdersOk(o: J)
{
  var op := Field(o, F_ORDERS);
  !IsNull(op) && ParseUint(op).Just? && !(|FillsOf(o)| > 0 && ParseUint(op).n < |FillsOf(o)|)
}
function OrdersErrs(o: J): seq<Err>
{
  var op := Field(o, F_ORDERS);
  if IsNull(op) then [(F_ORDERS, C_MISSING)]
  else if ParseUint(op).Nothing? then [(F_ORDERS, C_NAIS)]
  else if |FillsOf(o)| > 0 && ParseUint(op).n < |FillsOf(o)| then [(F_ORDERS, C_BELOW_FILLS_COUNT)]
  else []
}
function CancelsErrs(o: J): seq<Err>
{
  var cn := Field(o, F_CANCELS);
  if IsNull(cn) then [(F_CANCELS, C_MISSING)]
  else if ParseUint(cn).Nothing? then [(F_CANCELS, C_NAIS)]
  else if OrdersOk(o) && ParseUint(cn).n > ParseUint(Field(o, F_ORDERS)).n then [(F_CANCELS, C_ABOVE_ORDERS)]
  else []
}
function CrossErrs(o: J): seq<Err>
{
  var t := PosValue(Field(o, F_TARGET));
  var m := PosValue(Field(o, F_MARKET));
  (if FillsClean(o) && t.Just? && Filled(o) > t.n then [(F_FILLED, C_ABOVE_TARGET), (F_TARGET, C_BELOW_FILLED)] else [])
  + (if FillsClean(o) && m.Just? && Filled(o) > m.n then [(F_FILLED, C_ABOVE_MARKET), (F_MARKET, C_BELOW_FILLED)] else [])
}
function Errs(o: J): seq<Err>
{
  SideErrs(o) + UintErrs(F_TARGET, Field(o, F_TARGET)) + CurrencyErrs(o) + PdErrs(o) + UintErrs(F_MARKET, Field(o, F_MARKET))
  + WindowErrs(o) + FillsErrs(o) + OrdersErrs(o) + CancelsErrs(o) + CrossErrs(o)
}

opaque function Compute(pp: Opt): Out
{
  if !(pp.Some? && pp.v.JObj?) then Refused([(F_PP, C_NOT_AN_OBJECT)], [W_REFUSED])
  else
    var o := pp.v;
    var errs := Errs(o);
    if |errs| > 0 then Refused(errs, [W_REFUSED])
    else
      var a := FillsOf(o);
      var target := ParseUint(Field(o, F_TARGET)).n;
      var market := ParseUint(Field(o, F_MARKET)).n;
      var orders := ParseUint(Field(o, F_ORDERS)).n;
      var cancels := ParseUint(Field(o, F_CANCELS)).n;
      var cur := Field(o, F_CURRENCY).v.s;
      var exp := CurrencyExp(cur).n;
      var pd := Field(o, F_PD);
      var filled := SumQty(a);
      var pq := SumPQ(a);
      var vwap := RDiv(pq, filled);
      var complete := filled == target;
      Ok(Field(o, F_SIDE).v.s, cur, exp, if IsNull(pd) then exp else pd.v.s[0] - 48, Field(o, F_WINDOW).v.s, |a|,
         filled, target - filled, complete, pq, vwap, pq - vwap * filled,
         Fmt2(RDiv(filled * 10000, target)), Fmt2(RDiv(filled * 10000, market)), Fmt2(RDiv(SumAuction(a) * 10000, filled)),
         Fmt2(RDiv(cancels * 100, orders)), Fmt2(RDiv(orders * 100, |a|)),
         if complete then [] else [W_INCOMPLETE])
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures !IsObj(pp) ==> o == Refused([(F_PP, C_NOT_AN_OBJECT)], [W_REFUSED])
  ensures o.Refused? ==> |o.errs| > 0 && o.warnings == [W_REFUSED]
  ensures forall c :: (F_SIDE, c) in ErrsOf(o) <==> IsObj(pp) && ((c == C_MISSING && SNull(Fld(pp, F_SIDE))) || (c == C_NOT_ALLOWED && !SNull(Fld(pp, F_SIDE)) && !SSideOk(Fld(pp, F_SIDE))))
  ensures forall c :: (F_TARGET, c) in ErrsOf(o) <==> IsObj(pp) && ((c == C_MISSING && SNull(Fld(pp, F_TARGET))) || (c == C_NAIS && !SNull(Fld(pp, F_TARGET)) && SU(Fld(pp, F_TARGET)) < 0) || (c == C_NOT_POSITIVE && SU(Fld(pp, F_TARGET)) == 0) || (c == C_BELOW_FILLED && Clean(pp, ErrsOf(o)) && 0 < SU(Fld(pp, F_TARGET)) < SSumQ(FA(pp))))
  ensures forall c :: (F_CURRENCY, c) in ErrsOf(o) <==> IsObj(pp) && ((c == C_MISSING && SNull(Fld(pp, F_CURRENCY))) || (c == C_UNKNOWN_CURRENCY && !SNull(Fld(pp, F_CURRENCY)) && !SCurOk(pp)))
  ensures forall c :: (F_PD, c) in ErrsOf(o) <==> IsObj(pp) && c == C_PD_RANGE && !SNull(Fld(pp, F_PD)) && SDigitOf(Fld(pp, F_PD)) < 0
  ensures forall c :: (F_MARKET, c) in ErrsOf(o) <==> IsObj(pp) && ((c == C_MISSING && SNull(Fld(pp, F_MARKET))) || (c == C_NAIS && !SNull(Fld(pp, F_MARKET)) && SU(Fld(pp, F_MARKET)) < 0) || (c == C_NOT_POSITIVE && SU(Fld(pp, F_MARKET)) == 0) || (c == C_BELOW_FILLED && Clean(pp, ErrsOf(o)) && 0 < SU(Fld(pp, F_MARKET)) < SSumQ(FA(pp))))
  ensures forall c :: (F_WINDOW, c) in ErrsOf(o) <==> IsObj(pp) && ((c == C_MISSING && SNull(Fld(pp, F_WINDOW))) || (c == C_NOT_NE_STRING && !SNull(Fld(pp, F_WINDOW)) && !(Fld(pp, F_WINDOW).v.JStr? && |Fld(pp, F_WINDOW).v.s| > 0)))
  ensures forall c :: (F_FILLS, c) in ErrsOf(o) <==> IsObj(pp) && ((c == C_MISSING && SNull(Fld(pp, F_FILLS))) || (c == C_NOT_AN_ARRAY && !SNull(Fld(pp, F_FILLS)) && !Fld(pp, F_FILLS).v.JArr?) || (c == C_EMPTY && Fld(pp, F_FILLS) == Some(JArr([]))) || (c == C_TOO_MANY && Fld(pp, F_FILLS).Some? && Fld(pp, F_FILLS).v.JArr? && |Fld(pp, F_FILLS).v.a| > 5000))
  ensures forall c :: (F_ORDERS, c) in ErrsOf(o) <==> IsObj(pp) && ((c == C_MISSING && SNull(Fld(pp, F_ORDERS))) || (c == C_NAIS && !SNull(Fld(pp, F_ORDERS)) && SU(Fld(pp, F_ORDERS)) < 0) || (c == C_BELOW_FILLS_COUNT && 0 <= SU(Fld(pp, F_ORDERS)) < |FA(pp)|))
  ensures forall c :: (F_CANCELS, c) in ErrsOf(o) <==> IsObj(pp) && ((c == C_MISSING && SNull(Fld(pp, F_CANCELS))) || (c == C_NAIS && !SNull(Fld(pp, F_CANCELS)) && SU(Fld(pp, F_CANCELS)) < 0) || (c == C_ABOVE_ORDERS && SU(Fld(pp, F_CANCELS)) > SU(Fld(pp, F_ORDERS)) >= |FA(pp)|))
  ensures forall c :: (F_FILLED, c) in ErrsOf(o) <==> Clean(pp, ErrsOf(o)) && ((c == C_ABOVE_TARGET && 0 < SU(Fld(pp, F_TARGET)) < SSumQ(FA(pp))) || (c == C_ABOVE_MARKET && 0 < SU(Fld(pp, F_MARKET)) < SSumQ(FA(pp))))
  ensures forall i: nat, c :: (FF(i, []), c) in ErrsOf(o) <==> i < |FA(pp)| && !FA(pp)[i].JObj? && c == C_NOT_AN_OBJECT
  ensures forall i: nat, c :: (FF(i, S_DOT_FILL_ID), c) in ErrsOf(o) <==> i < |FA(pp)| && FA(pp)[i].JObj? && ((c == C_NOT_NE_STRING && !SNonEmpty(FG(pp, i, K_FILL_ID))) || (c == C_DUPLICATE && SNonEmpty(FG(pp, i, K_FILL_ID)) && exists j :: 0 <= j < i && FA(pp)[j].JObj? && FG(pp, j, K_FILL_ID) == FG(pp, i, K_FILL_ID)))
  ensures forall i: nat, c :: (FF(i, S_DOT_SIDE), c) in ErrsOf(o) <==> i < |FA(pp)| && FA(pp)[i].JObj? && ((c == C_SIDE_MISMATCH && SSideOk(Fld(pp, F_SIDE)) && FG(pp, i, K_SIDE) != Fld(pp, F_SIDE)) || (c == C_NOT_ALLOWED && !SSideOk(Fld(pp, F_SIDE)) && !SSideOk(FG(pp, i, K_SIDE))))
  ensures forall i: nat, c :: (FF(i, S_DOT_CURRENCY), c) in ErrsOf(o) <==> i < |FA(pp)| && FA(pp)[i].JObj? && ((c == C_CURRENCY_MISMATCH && SCurOk(pp) && FG(pp, i, F_CURRENCY) != Fld(pp, F_CURRENCY)) || (c == C_NOT_A_STRING && !SCurOk(pp) && !(FG(pp, i, F_CURRENCY).Some? && FG(pp, i, F_CURRENCY).v.JStr?)))
  ensures forall i: nat, c :: (FF(i, S_DOT_PRICE), c) in ErrsOf(o) <==> i < |FA(pp)| && FA(pp)[i].JObj? && ((c == C_NAIS && SU(FG(pp, i, K_PRICE)) < 0) || (c == C_NOT_POSITIVE && SU(FG(pp, i, K_PRICE)) == 0))
  ensures forall i: nat, c :: (FF(i, S_DOT_QTY), c) in ErrsOf(o) <==> i < |FA(pp)| && FA(pp)[i].JObj? && ((c == C_NAIS && SU(FG(pp, i, K_QTY)) < 0) || (c == C_NOT_POSITIVE && SU(FG(pp, i, K_QTY)) == 0))
  ensures forall i: nat, c :: (FF(i, S_DOT_VENUE), c) in ErrsOf(o) <==> i < |FA(pp)| && FA(pp)[i].JObj? && ((c == C_MISSING && SNull(FG(pp, i, K_VENUE))) || (c == C_NOT_ALLOWED && !SNull(FG(pp, i, K_VENUE)) && FG(pp, i, K_VENUE).v != JStr(U("auction")) && FG(pp, i, K_VENUE).v != JStr(U("continuous"))))
  ensures IsObj(pp) ==> forall k :: 0 <= k < |ErrsOf(o)| ==> 0 <= Rank(ErrsOf(o)[k]) && (k + 1 < |ErrsOf(o)| ==> Rank(ErrsOf(o)[k]) < Rank(ErrsOf(o)[k + 1]))
  ensures o.Ok? ==> Fld(pp, F_SIDE) == Some(JStr(o.side)) && Fld(pp, F_CURRENCY) == Some(JStr(o.currency)) && o.exponent == SExp(o.currency) && Fld(pp, F_WINDOW) == Some(JStr(o.window))
  ensures o.Ok? ==> o.priceDecimals == if SNull(Fld(pp, F_PD)) then o.exponent else SDigitOf(Fld(pp, F_PD))
  ensures o.Ok? ==> o.fillsCount == |FA(pp)| && o.filled == SSumQ(FA(pp)) && o.filled + o.unfilled == SU(Fld(pp, F_TARGET))
  ensures o.Ok? ==> (o.complete <==> o.unfilled == 0) && o.warnings == (if o.complete then [] else [W_INCOMPLETE])
  ensures o.Ok? ==> o.pqSum == SSumPQ(FA(pp)) && o.residual == o.pqSum - o.vwap * o.filled
  ensures o.Ok? ==> o.filled * (2 * o.vwap - 1) <= 2 * o.pqSum < o.filled * (2 * o.vwap + 1)
  ensures o.Ok? ==> SFix2(o.fillRate) && SU(Fld(pp, F_TARGET)) * (2 * SVal2(o.fillRate) - 1) <= 20000 * o.filled < SU(Fld(pp, F_TARGET)) * (2 * SVal2(o.fillRate) + 1)
  ensures o.Ok? ==> SFix2(o.participation) && SU(Fld(pp, F_MARKET)) * (2 * SVal2(o.participation) - 1) <= 20000 * o.filled < SU(Fld(pp, F_MARKET)) * (2 * SVal2(o.participation) + 1)
  ensures o.Ok? ==> SFix2(o.auctionShare) && o.filled * (2 * SVal2(o.auctionShare) - 1) <= 20000 * SSumAuc(FA(pp)) < o.filled * (2 * SVal2(o.auctionShare) + 1)
  ensures o.Ok? ==> SFix2(o.cancelRatio) && SU(Fld(pp, F_ORDERS)) * (2 * SVal2(o.cancelRatio) - 1) <= 200 * SU(Fld(pp, F_CANCELS)) < SU(Fld(pp, F_ORDERS)) * (2 * SVal2(o.cancelRatio) + 1)
  ensures o.Ok? ==> SFix2(o.orderToTrade) && o.fillsCount * (2 * SVal2(o.orderToTrade) - 1) <= 200 * SU(Fld(pp, F_ORDERS)) < o.fillsCount * (2 * SVal2(o.orderToTrade) + 1)
{
  hide *;
  o := Compute(pp);
  LemBasic(pp);
  LemSide(pp);
  LemTarget(pp);
  LemCurrency(pp);
  LemPd(pp);
  LemMarket(pp);
  LemWindow(pp);
  LemFills(pp);
  LemOrders(pp);
  LemCancels(pp);
  LemFilled(pp);
  LemFill(pp);
  LemRank(pp);
  LemOk(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method {:isolate_assertions} AssertSpec(pp: Opt)
{
  hide *;
  reveal SNull, SFix2;
  var o := TwinCompute(pp);
  assert !IsObj(pp) ==> o == Refused([(F_PP, C_NOT_AN_OBJECT)], [W_REFUSED]);
  assert o.Refused? ==> |o.errs| > 0 && o.warnings == [W_REFUSED];
  assert forall c :: (F_SIDE, c) in ErrsOf(o) <==> IsObj(pp) && ((c == C_MISSING && SNull(Fld(pp, F_SIDE))) || (c == C_NOT_ALLOWED && !SNull(Fld(pp, F_SIDE)) && !SSideOk(Fld(pp, F_SIDE))));
  assert forall c :: (F_TARGET, c) in ErrsOf(o) <==> IsObj(pp) && ((c == C_MISSING && SNull(Fld(pp, F_TARGET))) || (c == C_NAIS && !SNull(Fld(pp, F_TARGET)) && SU(Fld(pp, F_TARGET)) < 0) || (c == C_NOT_POSITIVE && SU(Fld(pp, F_TARGET)) == 0) || (c == C_BELOW_FILLED && Clean(pp, ErrsOf(o)) && 0 < SU(Fld(pp, F_TARGET)) < SSumQ(FA(pp))));
  assert forall c :: (F_CURRENCY, c) in ErrsOf(o) <==> IsObj(pp) && ((c == C_MISSING && SNull(Fld(pp, F_CURRENCY))) || (c == C_UNKNOWN_CURRENCY && !SNull(Fld(pp, F_CURRENCY)) && !SCurOk(pp)));
  assert forall c :: (F_PD, c) in ErrsOf(o) <==> IsObj(pp) && c == C_PD_RANGE && !SNull(Fld(pp, F_PD)) && SDigitOf(Fld(pp, F_PD)) < 0;
  assert forall c :: (F_MARKET, c) in ErrsOf(o) <==> IsObj(pp) && ((c == C_MISSING && SNull(Fld(pp, F_MARKET))) || (c == C_NAIS && !SNull(Fld(pp, F_MARKET)) && SU(Fld(pp, F_MARKET)) < 0) || (c == C_NOT_POSITIVE && SU(Fld(pp, F_MARKET)) == 0) || (c == C_BELOW_FILLED && Clean(pp, ErrsOf(o)) && 0 < SU(Fld(pp, F_MARKET)) < SSumQ(FA(pp))));
  assert forall c :: (F_WINDOW, c) in ErrsOf(o) <==> IsObj(pp) && ((c == C_MISSING && SNull(Fld(pp, F_WINDOW))) || (c == C_NOT_NE_STRING && !SNull(Fld(pp, F_WINDOW)) && !(Fld(pp, F_WINDOW).v.JStr? && |Fld(pp, F_WINDOW).v.s| > 0)));
  assert forall c :: (F_FILLS, c) in ErrsOf(o) <==> IsObj(pp) && ((c == C_MISSING && SNull(Fld(pp, F_FILLS))) || (c == C_NOT_AN_ARRAY && !SNull(Fld(pp, F_FILLS)) && !Fld(pp, F_FILLS).v.JArr?) || (c == C_EMPTY && Fld(pp, F_FILLS) == Some(JArr([]))) || (c == C_TOO_MANY && Fld(pp, F_FILLS).Some? && Fld(pp, F_FILLS).v.JArr? && |Fld(pp, F_FILLS).v.a| > 5000));
  assert forall c :: (F_ORDERS, c) in ErrsOf(o) <==> IsObj(pp) && ((c == C_MISSING && SNull(Fld(pp, F_ORDERS))) || (c == C_NAIS && !SNull(Fld(pp, F_ORDERS)) && SU(Fld(pp, F_ORDERS)) < 0) || (c == C_BELOW_FILLS_COUNT && 0 <= SU(Fld(pp, F_ORDERS)) < |FA(pp)|));
  assert forall c :: (F_CANCELS, c) in ErrsOf(o) <==> IsObj(pp) && ((c == C_MISSING && SNull(Fld(pp, F_CANCELS))) || (c == C_NAIS && !SNull(Fld(pp, F_CANCELS)) && SU(Fld(pp, F_CANCELS)) < 0) || (c == C_ABOVE_ORDERS && SU(Fld(pp, F_CANCELS)) > SU(Fld(pp, F_ORDERS)) >= |FA(pp)|));
  assert forall c :: (F_FILLED, c) in ErrsOf(o) <==> Clean(pp, ErrsOf(o)) && ((c == C_ABOVE_TARGET && 0 < SU(Fld(pp, F_TARGET)) < SSumQ(FA(pp))) || (c == C_ABOVE_MARKET && 0 < SU(Fld(pp, F_MARKET)) < SSumQ(FA(pp))));
  assert forall i: nat, c :: (FF(i, []), c) in ErrsOf(o) <==> i < |FA(pp)| && !FA(pp)[i].JObj? && c == C_NOT_AN_OBJECT;
  assert forall i: nat, c :: (FF(i, S_DOT_FILL_ID), c) in ErrsOf(o) <==> i < |FA(pp)| && FA(pp)[i].JObj? && ((c == C_NOT_NE_STRING && !SNonEmpty(FG(pp, i, K_FILL_ID))) || (c == C_DUPLICATE && SNonEmpty(FG(pp, i, K_FILL_ID)) && exists j :: 0 <= j < i && FA(pp)[j].JObj? && FG(pp, j, K_FILL_ID) == FG(pp, i, K_FILL_ID)));
  assert forall i: nat, c :: (FF(i, S_DOT_SIDE), c) in ErrsOf(o) <==> i < |FA(pp)| && FA(pp)[i].JObj? && ((c == C_SIDE_MISMATCH && SSideOk(Fld(pp, F_SIDE)) && FG(pp, i, K_SIDE) != Fld(pp, F_SIDE)) || (c == C_NOT_ALLOWED && !SSideOk(Fld(pp, F_SIDE)) && !SSideOk(FG(pp, i, K_SIDE))));
  assert forall i: nat, c :: (FF(i, S_DOT_CURRENCY), c) in ErrsOf(o) <==> i < |FA(pp)| && FA(pp)[i].JObj? && ((c == C_CURRENCY_MISMATCH && SCurOk(pp) && FG(pp, i, F_CURRENCY) != Fld(pp, F_CURRENCY)) || (c == C_NOT_A_STRING && !SCurOk(pp) && !(FG(pp, i, F_CURRENCY).Some? && FG(pp, i, F_CURRENCY).v.JStr?)));
  assert forall i: nat, c :: (FF(i, S_DOT_PRICE), c) in ErrsOf(o) <==> i < |FA(pp)| && FA(pp)[i].JObj? && ((c == C_NAIS && SU(FG(pp, i, K_PRICE)) < 0) || (c == C_NOT_POSITIVE && SU(FG(pp, i, K_PRICE)) == 0));
  assert forall i: nat, c :: (FF(i, S_DOT_QTY), c) in ErrsOf(o) <==> i < |FA(pp)| && FA(pp)[i].JObj? && ((c == C_NAIS && SU(FG(pp, i, K_QTY)) < 0) || (c == C_NOT_POSITIVE && SU(FG(pp, i, K_QTY)) == 0));
  assert forall i: nat, c :: (FF(i, S_DOT_VENUE), c) in ErrsOf(o) <==> i < |FA(pp)| && FA(pp)[i].JObj? && ((c == C_MISSING && SNull(FG(pp, i, K_VENUE))) || (c == C_NOT_ALLOWED && !SNull(FG(pp, i, K_VENUE)) && FG(pp, i, K_VENUE).v != JStr(U("auction")) && FG(pp, i, K_VENUE).v != JStr(U("continuous"))));
  assert IsObj(pp) ==> forall k :: 0 <= k < |ErrsOf(o)| ==> 0 <= Rank(ErrsOf(o)[k]) && (k + 1 < |ErrsOf(o)| ==> Rank(ErrsOf(o)[k]) < Rank(ErrsOf(o)[k + 1]));
  assert o.Ok? ==> Fld(pp, F_SIDE) == Some(JStr(o.side)) && Fld(pp, F_CURRENCY) == Some(JStr(o.currency)) && o.exponent == SExp(o.currency) && Fld(pp, F_WINDOW) == Some(JStr(o.window));
  assert o.Ok? ==> o.priceDecimals == if SNull(Fld(pp, F_PD)) then o.exponent else SDigitOf(Fld(pp, F_PD));
  assert o.Ok? ==> o.fillsCount == |FA(pp)| && o.filled == SSumQ(FA(pp)) && o.filled + o.unfilled == SU(Fld(pp, F_TARGET));
  assert o.Ok? ==> (o.complete <==> o.unfilled == 0) && o.warnings == (if o.complete then [] else [W_INCOMPLETE]);
  assert o.Ok? ==> o.pqSum == SSumPQ(FA(pp)) && o.residual == o.pqSum - o.vwap * o.filled;
  assert o.Ok? ==> o.filled * (2 * o.vwap - 1) <= 2 * o.pqSum < o.filled * (2 * o.vwap + 1);
  assert o.Ok? ==> SFix2(o.fillRate) && SU(Fld(pp, F_TARGET)) * (2 * SVal2(o.fillRate) - 1) <= 20000 * o.filled < SU(Fld(pp, F_TARGET)) * (2 * SVal2(o.fillRate) + 1);
  assert o.Ok? ==> SFix2(o.participation) && SU(Fld(pp, F_MARKET)) * (2 * SVal2(o.participation) - 1) <= 20000 * o.filled < SU(Fld(pp, F_MARKET)) * (2 * SVal2(o.participation) + 1);
  assert o.Ok? ==> SFix2(o.auctionShare) && o.filled * (2 * SVal2(o.auctionShare) - 1) <= 20000 * SSumAuc(FA(pp)) < o.filled * (2 * SVal2(o.auctionShare) + 1);
  assert o.Ok? ==> SFix2(o.cancelRatio) && SU(Fld(pp, F_ORDERS)) * (2 * SVal2(o.cancelRatio) - 1) <= 200 * SU(Fld(pp, F_CANCELS)) < SU(Fld(pp, F_ORDERS)) * (2 * SVal2(o.cancelRatio) + 1);
  assert o.Ok? ==> SFix2(o.orderToTrade) && o.fillsCount * (2 * SVal2(o.orderToTrade) - 1) <= 200 * SU(Fld(pp, F_ORDERS)) < o.fillsCount * (2 * SVal2(o.orderToTrade) + 1);
}

// ---------------------------------------------------------------------------------------
// Specification helpers. They are written apart from the model's functions above.

ghost predicate IsObj(pp: Opt) { pp.Some? && pp.v.JObj? }
ghost function SGet(o: seq<(Str, J)>, k: Str): Opt
{
  if o == [] then None else if o[0].0 == k then Some(o[0].1) else SGet(o[1..], k)
}
ghost function Fld(pp: Opt, k: Str): Opt { if IsObj(pp) then SGet(pp.v.o, k) else None }
ghost predicate SNull(x: Opt) { x.None? || x.v == JNull }
ghost predicate SNonEmpty(x: Opt) { x.Some? && x.v.JStr? && x.v.s != [] }
ghost predicate SDigits(s: Str) { forall k :: 0 <= k < |s| ==> 48 <= s[k] <= 57 }
ghost function SDec(s: Str): int { if s == [] then 0 else 10 * SDec(s[..|s| - 1]) + s[|s| - 1] - 48 }
// The value of a non-negative integer text of 1 to 30 digits with no leading zero, else -1.
ghost function SU(x: Opt): int
{
  if x.Some? && x.v.JStr? && 1 <= |x.v.s| <= 30 && SDigits(x.v.s) && (x.v.s[0] != 48 || |x.v.s| == 1) then SDec(x.v.s) else -1
}
// The value of a one-digit text 0 to 8, else -1.
ghost function SDigitOf(x: Opt): int { if x.Some? && x.v.JStr? && |x.v.s| == 1 && 48 <= x.v.s[0] <= 56 then x.v.s[0] - 48 else -1 }
ghost function SExp(c: Str): int
{
  if c == U("USD") || c == U("EUR") || c == U("GBP") || c == U("CHF") then 2
  else if c == U("JPY") then 0
  else if c == U("BHD") || c == U("KWD") || c == U("OMR") || c == U("TND") || c == U("JOD") || c == U("IQD") || c == U("LYD") then 3
  else -1
}
ghost predicate SCurOk(pp: Opt) { Fld(pp, F_CURRENCY).Some? && Fld(pp, F_CURRENCY).v.JStr? && SExp(Fld(pp, F_CURRENCY).v.s) >= 0 }
ghost predicate SSideOk(x: Opt) { x == Some(JStr(U("buy"))) || x == Some(JStr(U("sell"))) }
ghost predicate Proc(pp: Opt) { Fld(pp, F_FILLS).Some? && Fld(pp, F_FILLS).v.JArr? && 1 <= |Fld(pp, F_FILLS).v.a| <= 5000 }
ghost function FA(pp: Opt): seq<J> { if Proc(pp) then Fld(pp, F_FILLS).v.a else [] }
ghost function FG(pp: Opt, i: nat, k: Str): Opt { if i < |FA(pp)| && FA(pp)[i].JObj? then SGet(FA(pp)[i].o, k) else None }
ghost function SNat(n: nat): Str { if n < 10 then [48 + n] else SNat(n / 10) + [48 + n % 10] }
ghost function FF(i: nat, sub: Str): Str { U("fills[") + SNat(i) + U("]") + sub }
ghost predicate FillPrefixed(t: Str) { |t| >= 6 && t[..6] == U("fills[") }
ghost function ErrsOf(o: Out): seq<Err> { if o.Refused? then o.errs else [] }
ghost predicate Clean(pp: Opt, E: seq<Err>) { Proc(pp) && forall e :: e in E ==> !FillPrefixed(e.0) }
ghost function SQ(f: J): int { if f.JObj? && SU(SGet(f.o, K_QTY)) > 0 then SU(SGet(f.o, K_QTY)) else 0 }
ghost function SP(f: J): int { if f.JObj? && SU(SGet(f.o, K_PRICE)) > 0 then SU(SGet(f.o, K_PRICE)) else 0 }
ghost function SSumQ(a: seq<J>): int { if a == [] then 0 else SQ(a[0]) + SSumQ(a[1..]) }
ghost function SSumPQ(a: seq<J>): int { if a == [] then 0 else SP(a[0]) * SQ(a[0]) + SSumPQ(a[1..]) }
ghost function SSumAuc(a: seq<J>): int { if a == [] then 0 else (if a[0].JObj? && SGet(a[0].o, K_VENUE) == Some(JStr(U("auction"))) then SQ(a[0]) else 0) + SSumAuc(a[1..]) }
// A text "<digits>.<two digits>" with no leading zero before the point, and its value in hundredths.
ghost predicate SFix2(t: Str) { |t| >= 4 && t[|t| - 3] == 46 && SDigits(t[..|t| - 3]) && SDigits(t[|t| - 2..]) && (t[0] != 48 || |t| == 4) }
ghost function SVal2(t: Str): int requires |t| >= 3 { 100 * SDec(t[..|t| - 3]) + SDec(t[|t| - 2..]) }
ghost function SubRank(s: Str): int
{
  if s == [] then 0 else if s == U(".fill_id") then 1 else if s == U(".side") then 2 else if s == U(".currency") then 3
  else if s == U(".price") then 4 else if s == U(".quantity_shares") then 5 else if s == U(".venue_type") then 6 else -1
}
ghost predicate IsFF(t: Str) { exists i: nat, s: Str :: t == FF(i, s) && SubRank(s) >= 0 }
// The place of an error in the kernel's order: the top fields, then each fill in turn, then the
// counts, then the cross-field pairs. -1 for an error the kernel never makes.
ghost function Rank(e: Err): int
{
  if IsFF(e.0) then (var i: nat, s: Str :| e.0 == FF(i, s) && SubRank(s) >= 0; 10 + 10 * i + SubRank(s))
  else if e.0 == U("order_side") then 0
  else if e.0 == U("order_target_qty") then (if e.1 == U("BELOW_FILLED_QTY") then 100003 else 1)
  else if e.0 == U("currency") then 2
  else if e.0 == U("price_decimals") then 3
  else if e.0 == U("market_volume_shares") then (if e.1 == U("BELOW_FILLED_QTY") then 100005 else 4)
  else if e.0 == U("market_volume_window") then 5
  else if e.0 == U("fills") then 6
  else if e.0 == U("orders_placed") then 100000
  else if e.0 == U("cancels") then 100001
  else if e.0 == U("filled_qty") then (if e.1 == U("ABOVE_ORDER_TARGET") then 100002 else if e.1 == U("ABOVE_MARKET_VOLUME") then 100004 else -1)
  else -1
}
ghost predicate Asc(E: seq<Err>, lo: int, hi: int)
{
  (forall k :: 0 <= k < |E| ==> lo <= Rank(E[k]) < hi) && (forall k :: 0 <= k < |E| - 1 ==> Rank(E[k]) < Rank(E[k + 1]))
}

// ---------------------------------------------------------------------------------------
// Lemmas.

lemma GetSame(o: seq<(Str, J)>, k: Str)
  ensures SGet(o, k) == Lookup(o, k)
{
  if o != [] { GetSame(o[1..], k); }
}
lemma FldSame(pp: Opt, k: Str)
  requires IsObj(pp)
  ensures Fld(pp, k) == Field(pp.v, k)
{
  GetSame(pp.v.o, k);
}
lemma DigitsSame(s: Str)
  ensures AllDigits(s) <==> SDigits(s)
  ensures DigitsValue(s) == SDec(s)
  ensures SDigits(s) ==> SDec(s) >= 0
{
  if s != [] {
    DigitsSame(s[1..]);
    DigitsSame(s[..|s| - 1]);
    if SDigits(s) { assert SDigits(s[..|s| - 1]); }
    if SDigits(s[1..]) && 48 <= s[0] <= 57 { forall k | 0 <= k < |s| ensures 48 <= s[k] <= 57 { if k > 0 { assert s[k] == s[1..][k - 1]; } } }
  }
}
lemma ParseSame(x: Opt)
  ensures ParseUint(x) == (if SU(x) >= 0 then Just(SU(x)) else Nothing)
{
  if x.Some? && x.v.JStr? && |x.v.s| > 0 {
    var s := x.v.s;
    DigitsSame(s); DigitsSame(s[1..]);
    if SDigits(s) { assert SDigits(s[1..]); }
  }
}
lemma NatSame(n: nat)
  ensures NatText(n) == SNat(n)
  ensures |SNat(n)| >= 1 && SDigits(SNat(n)) && SDec(SNat(n)) == n
  ensures SNat(n)[0] == 48 ==> n == 0 && |SNat(n)| == 1
{
  if n >= 10 {
    NatSame(n / 10);
    var t := SNat(n);
    assert t[..|t| - 1] == SNat(n / 10);
    assert t[0] == SNat(n / 10)[0];
  }
}
lemma DigitsStop(d1: Str, d2: Str, s: Str, t: Str)
  requires SDigits(d1) && SDigits(d2) && d1 + [93] + s == d2 + [93] + t
  ensures d1 == d2 && s == t
{
  var x := d1 + [93] + s;
  if |d1| < |d2| { assert x[|d1|] == 93; assert x[|d1|] == d2[|d1|]; }
  if |d2| < |d1| { assert x[|d2|] == 93; assert x[|d2|] == d1[|d2|]; }
  assert d1 == x[..|d1|];
  assert d2 == x[..|d2|];
  assert s == x[|d1| + 1..];
  assert t == x[|d2| + 1..];
}
lemma FFInj(i: nat, s: Str, j: nat, t: Str)
  requires FF(i, s) == FF(j, t)
  ensures i == j && s == t
{
  NatSame(i); NatSame(j);
  var x := FF(i, s);
  assert x[6..] == SNat(i) + [93] + s;
  assert x[6..] == SNat(j) + [93] + t;
  DigitsStop(SNat(i), SNat(j), s, t);
}
lemma FFPrefixed(i: nat, s: Str)
  ensures FillPrefixed(FF(i, s)) && FF(i, s) == FillAt(i) + s
{
  NatSame(i);
  assert FF(i, s)[..6] == U("fills[");
}
lemma RankFF(i: nat, s: Str, c: Str)
  requires SubRank(s) >= 0
  ensures IsFF(FF(i, s)) && Rank((FF(i, s), c)) == 10 + 10 * i + SubRank(s)
{
  assert FF(i, s) == FF(i, s) && SubRank(s) >= 0;
  forall i': nat, s': Str | FF(i, s) == FF(i', s') && SubRank(s') >= 0 ensures i' == i && s' == s { FFInj(i, s, i', s'); }
}
lemma NotFF(t: Str)
  requires !FillPrefixed(t)
  ensures !IsFF(t)
{
  if IsFF(t) { var i: nat, s: Str :| t == FF(i, s) && SubRank(s) >= 0; FFPrefixed(i, s); }
}
lemma TopNames()
  ensures !FillPrefixed(F_SIDE) && !FillPrefixed(F_TARGET) && !FillPrefixed(F_CURRENCY) && !FillPrefixed(F_PD) && !FillPrefixed(F_MARKET) && !FillPrefixed(F_WINDOW)
  ensures !FillPrefixed(F_FILLS) && !FillPrefixed(F_ORDERS) && !FillPrefixed(F_CANCELS) && !FillPrefixed(F_FILLED) && !FillPrefixed(F_PP)
  ensures !IsFF(F_SIDE) && !IsFF(F_TARGET) && !IsFF(F_CURRENCY) && !IsFF(F_PD) && !IsFF(F_MARKET) && !IsFF(F_WINDOW)
  ensures !IsFF(F_FILLS) && !IsFF(F_ORDERS) && !IsFF(F_CANCELS) && !IsFF(F_FILLED)
  ensures F_SIDE != F_FILLED && F_MARKET != F_WINDOW
{
  assert F_SIDE[0] == 111 && F_TARGET[0] == 111 && F_CURRENCY[0] == 99 && F_PD[0] == 112 && F_MARKET[0] == 109 && F_WINDOW[0] == 109;
  assert F_ORDERS[0] == 111 && F_CANCELS[0] == 99 && F_FILLED[4] == 101 && F_PP[0] == 112 && |F_FILLS| == 5;
  assert U("fills[")[0] == 102 && U("fills[")[4] == 115;
  assert F_FILLED[0] == 102 && F_MARKET[14] == 115 && F_WINDOW[14] == 119;
  NotFF(F_SIDE); NotFF(F_TARGET); NotFF(F_CURRENCY); NotFF(F_PD); NotFF(F_MARKET); NotFF(F_WINDOW);
  NotFF(F_FILLS); NotFF(F_ORDERS); NotFF(F_CANCELS); NotFF(F_FILLED);
}
// The rank of each error the kernel makes outside the fills.
lemma RankTop(c: Str)
  ensures Rank((F_SIDE, c)) == 0 && Rank((F_CURRENCY, c)) == 2 && Rank((F_PD, c)) == 3 && Rank((F_WINDOW, c)) == 5 && Rank((F_FILLS, c)) == 6
  ensures Rank((F_TARGET, c)) == (if c == C_BELOW_FILLED then 100003 else 1) && Rank((F_MARKET, c)) == (if c == C_BELOW_FILLED then 100005 else 4)
  ensures Rank((F_ORDERS, c)) == 100000 && Rank((F_CANCELS, c)) == 100001
  ensures Rank((F_FILLED, C_ABOVE_TARGET)) == 100002 && Rank((F_FILLED, C_ABOVE_MARKET)) == 100004
{
  TopNames();
  assert C_ABOVE_TARGET != C_ABOVE_MARKET by { assert |C_ABOVE_TARGET| == 18; }
}

lemma AscCat(A: seq<Err>, B: seq<Err>, lo: int, mid: int, hi: int)
  requires Asc(A, lo, mid) && Asc(B, mid, hi) && lo <= mid <= hi
  ensures Asc(A + B, lo, hi)
{
  var C := A + B;
  forall k | 0 <= k < |C| - 1 ensures Rank(C[k]) < Rank(C[k + 1]) {
    if k + 1 < |A| { assert C[k] == A[k] && C[k + 1] == A[k + 1]; }
    else if k + 1 == |A| { assert C[k] == A[k] && C[k + 1] == B[0]; }
    else { assert C[k] == B[k - |A|] && C[k + 1] == B[k + 1 - |A|]; }
  }
  forall k | 0 <= k < |C| ensures lo <= Rank(C[k]) < hi {
    if k < |A| { assert C[k] == A[k]; } else { assert C[k] == B[k - |A|]; }
  }
}
lemma AscWiden(A: seq<Err>, lo: int, hi: int, lo': int, hi': int)
  requires Asc(A, lo, hi) && lo' <= lo && hi <= hi'
  ensures Asc(A, lo', hi')
{
}

ghost function SeenAt(a: seq<J>, i: nat): seq<Str>
  requires i <= |a|
  decreases i
{
  if i == 0 then [] else NextSeen(a[i - 1], SeenAt(a, i - 1))
}
lemma {:induction false} SeenMem(a: seq<J>, i: nat, id: Str)
  requires i <= |a|
  ensures id in SeenAt(a, i) <==> exists j :: 0 <= j < i && a[j].JObj? && ValidId(a[j]) && Field(a[j], K_FILL_ID).v.s == id
  decreases i
{
  if i > 0 {
    SeenMem(a, i - 1, id);
    if id in SeenAt(a, i) && id !in SeenAt(a, i - 1) {
      assert a[i - 1].JObj? && ValidId(a[i - 1]) && Field(a[i - 1], K_FILL_ID).v.s == id;
    }
  }
}

ghost function PartAt(a: seq<J>, i: nat, side: Opt, cur: Opt): seq<Err>
  requires i < |a|
{
  if a[i].JObj? then ObjFillErrs(a[i], i, SeenAt(a, i), side, cur) else [(FillAt(i), C_NOT_AN_OBJECT)]
}
lemma SubNames()
  ensures |S_DOT_FILL_ID| == 8 && |S_DOT_SIDE| == 5 && |S_DOT_CURRENCY| == 9 && |S_DOT_PRICE| == 6 && |S_DOT_QTY| == 16 && |S_DOT_VENUE| == 11
  ensures SubRank([]) == 0 && SubRank(S_DOT_FILL_ID) == 1 && SubRank(S_DOT_SIDE) == 2 && SubRank(S_DOT_CURRENCY) == 3
  ensures SubRank(S_DOT_PRICE) == 4 && SubRank(S_DOT_QTY) == 5 && SubRank(S_DOT_VENUE) == 6
{
}
lemma RankSub(i: nat, c: Str)
  ensures Rank((FillAt(i), c)) == 10 + 10 * i && Rank((FillAt(i) + S_DOT_FILL_ID, c)) == 11 + 10 * i
  ensures Rank((FillAt(i) + S_DOT_SIDE, c)) == 12 + 10 * i && Rank((FillAt(i) + S_DOT_CURRENCY, c)) == 13 + 10 * i
  ensures Rank((FillAt(i) + S_DOT_PRICE, c)) == 14 + 10 * i && Rank((FillAt(i) + S_DOT_QTY, c)) == 15 + 10 * i && Rank((FillAt(i) + S_DOT_VENUE, c)) == 16 + 10 * i
  ensures FillPrefixed(FillAt(i)) && FillPrefixed(FillAt(i) + S_DOT_FILL_ID) && FillPrefixed(FillAt(i) + S_DOT_SIDE) && FillPrefixed(FillAt(i) + S_DOT_CURRENCY)
  ensures FillPrefixed(FillAt(i) + S_DOT_PRICE) && FillPrefixed(FillAt(i) + S_DOT_QTY) && FillPrefixed(FillAt(i) + S_DOT_VENUE)
{
  SubNames();
  FFPrefixed(i, []); FFPrefixed(i, S_DOT_FILL_ID); FFPrefixed(i, S_DOT_SIDE); FFPrefixed(i, S_DOT_CURRENCY);
  FFPrefixed(i, S_DOT_PRICE); FFPrefixed(i, S_DOT_QTY); FFPrefixed(i, S_DOT_VENUE);
  assert FillAt(i) + [] == FillAt(i);
  RankFF(i, [], c); RankFF(i, S_DOT_FILL_ID, c); RankFF(i, S_DOT_SIDE, c); RankFF(i, S_DOT_CURRENCY, c);
  RankFF(i, S_DOT_PRICE, c); RankFF(i, S_DOT_QTY, c); RankFF(i, S_DOT_VENUE, c);
}
// Rank of each possible error spelling of fill i.
lemma PartRank(i: nat)
  ensures forall c: Str :: Rank((FillAt(i), c)) == 10 + 10 * i && Rank((FillAt(i) + S_DOT_FILL_ID, c)) == 11 + 10 * i && Rank((FillAt(i) + S_DOT_SIDE, c)) == 12 + 10 * i && Rank((FillAt(i) + S_DOT_CURRENCY, c)) == 13 + 10 * i && Rank((FillAt(i) + S_DOT_PRICE, c)) == 14 + 10 * i && Rank((FillAt(i) + S_DOT_QTY, c)) == 15 + 10 * i && Rank((FillAt(i) + S_DOT_VENUE, c)) == 16 + 10 * i
{
  forall c: Str ensures Rank((FillAt(i), c)) == 10 + 10 * i && Rank((FillAt(i) + S_DOT_FILL_ID, c)) == 11 + 10 * i && Rank((FillAt(i) + S_DOT_SIDE, c)) == 12 + 10 * i && Rank((FillAt(i) + S_DOT_CURRENCY, c)) == 13 + 10 * i && Rank((FillAt(i) + S_DOT_PRICE, c)) == 14 + 10 * i && Rank((FillAt(i) + S_DOT_QTY, c)) == 15 + 10 * i && Rank((FillAt(i) + S_DOT_VENUE, c)) == 16 + 10 * i {
    RankSub(i, c);
  }
}
// The errors of fill i are in order.
lemma PartAsc(a: seq<J>, i: nat, side: Opt, cur: Opt)
  requires i < |a|
  ensures Asc(PartAt(a, i, side, cur), 10 + 10 * i, 20 + 10 * i)
{
  PartRank(i);
  RankSub(i, []);
  if a[i].JObj? {
    var f := a[i];
    var at := FillAt(i);
    var p1 := IdErrs(f, at, SeenAt(a, i));
    var p2 := FillSideErrs(f, at, side);
    var p3 := FillCurErrs(f, at, cur);
    var p4 := PosErrs(at + S_DOT_PRICE, Field(f, K_PRICE));
    var p5 := PosErrs(at + S_DOT_QTY, Field(f, K_QTY));
    var p6 := VenueErrs(f, at);
    assert Asc(p1, 11 + 10 * i, 12 + 10 * i);
    assert Asc(p2, 12 + 10 * i, 13 + 10 * i);
    assert Asc(p3, 13 + 10 * i, 14 + 10 * i);
    assert Asc(p4, 14 + 10 * i, 15 + 10 * i);
    assert Asc(p5, 15 + 10 * i, 16 + 10 * i);
    assert Asc(p6, 16 + 10 * i, 17 + 10 * i);
    AscCat(p1, p2, 11 + 10 * i, 12 + 10 * i, 13 + 10 * i);
    AscCat(p1 + p2, p3, 11 + 10 * i, 13 + 10 * i, 14 + 10 * i);
    AscCat(p1 + p2 + p3, p4, 11 + 10 * i, 14 + 10 * i, 15 + 10 * i);
    AscCat(p1 + p2 + p3 + p4, p5, 11 + 10 * i, 15 + 10 * i, 16 + 10 * i);
    AscCat(p1 + p2 + p3 + p4 + p5, p6, 11 + 10 * i, 16 + 10 * i, 17 + 10 * i);
    assert PartAt(a, i, side, cur) == p1 + p2 + p3 + p4 + p5 + p6;
    AscWiden(PartAt(a, i, side, cur), 11 + 10 * i, 17 + 10 * i, 10 + 10 * i, 20 + 10 * i);
  } else {
    assert Asc(PartAt(a, i, side, cur), 10 + 10 * i, 11 + 10 * i);
  }
}
// The errors of fill i all name fill i.
lemma PartPre(a: seq<J>, i: nat, side: Opt, cur: Opt)
  requires i < |a|
  ensures forall e :: e in PartAt(a, i, side, cur) ==> FillPrefixed(e.0)
{
  SubNames();
  FFPrefixed(i, []); FFPrefixed(i, S_DOT_FILL_ID); FFPrefixed(i, S_DOT_SIDE); FFPrefixed(i, S_DOT_CURRENCY);
  FFPrefixed(i, S_DOT_PRICE); FFPrefixed(i, S_DOT_QTY); FFPrefixed(i, S_DOT_VENUE);
  assert FillAt(i) + [] == FillAt(i);
}
// The errors of fill i are in order and all name fill i.
lemma PartFacts(a: seq<J>, i: nat, side: Opt, cur: Opt)
  requires i < |a|
  ensures Asc(PartAt(a, i, side, cur), 10 + 10 * i, 20 + 10 * i)
  ensures forall e :: e in PartAt(a, i, side, cur) ==> FillPrefixed(e.0)
{
  PartAsc(a, i, side, cur);
  PartPre(a, i, side, cur);
}

lemma PartMem(a: seq<J>, i: nat, side: Opt, cur: Opt)
  requires i < |a|
  ensures forall c :: (FF(i, []), c) in PartAt(a, i, side, cur) <==> !a[i].JObj? && c == C_NOT_AN_OBJECT
  ensures forall c :: (FF(i, S_DOT_FILL_ID), c) in PartAt(a, i, side, cur) <==> a[i].JObj? && ((c == C_NOT_NE_STRING && !ValidId(a[i])) || (c == C_DUPLICATE && ValidId(a[i]) && Field(a[i], K_FILL_ID).v.s in SeenAt(a, i)))
  ensures forall c :: (FF(i, S_DOT_SIDE), c) in PartAt(a, i, side, cur) <==> a[i].JObj? && ((c == C_SIDE_MISMATCH && IsSide(side) && Field(a[i], K_SIDE) != side) || (c == C_NOT_ALLOWED && !IsSide(side) && !IsSide(Field(a[i], K_SIDE))))
  ensures forall c :: (FF(i, S_DOT_CURRENCY), c) in PartAt(a, i, side, cur) <==> a[i].JObj? && ((c == C_CURRENCY_MISMATCH && CurrencyOk(cur) && Field(a[i], F_CURRENCY) != cur) || (c == C_NOT_A_STRING && !CurrencyOk(cur) && !(Field(a[i], F_CURRENCY).Some? && Field(a[i], F_CURRENCY).v.JStr?)))
  ensures forall c :: (FF(i, S_DOT_PRICE), c) in PartAt(a, i, side, cur) <==> a[i].JObj? && ((c == C_NAIS && ParseUint(Field(a[i], K_PRICE)).Nothing?) || (c == C_NOT_POSITIVE && ParseUint(Field(a[i], K_PRICE)).Just? && ParseUint(Field(a[i], K_PRICE)).n <= 0))
  ensures forall c :: (FF(i, S_DOT_QTY), c) in PartAt(a, i, side, cur) <==> a[i].JObj? && ((c == C_NAIS && ParseUint(Field(a[i], K_QTY)).Nothing?) || (c == C_NOT_POSITIVE && ParseUint(Field(a[i], K_QTY)).Just? && ParseUint(Field(a[i], K_QTY)).n <= 0))
  ensures forall c :: (FF(i, S_DOT_VENUE), c) in PartAt(a, i, side, cur) <==> a[i].JObj? && ((c == C_MISSING && IsNull(Field(a[i], K_VENUE))) || (c == C_NOT_ALLOWED && !IsNull(Field(a[i], K_VENUE)) && !IsVenue(Field(a[i], K_VENUE))))
  ensures PartAt(a, i, side, cur) == [] ==> Adds(a[i])
{
  PartMemNone(a, i, side, cur); PartMemId(a, i, side, cur); PartMemSide(a, i, side, cur); PartMemCur(a, i, side, cur);
  PartMemPrice(a, i, side, cur); PartMemQty(a, i, side, cur); PartMemVenue(a, i, side, cur); PartMemAdds(a, i, side, cur);
}
lemma PartMemNone(a: seq<J>, i: nat, side: Opt, cur: Opt)
  requires i < |a|
  ensures forall c :: (FF(i, []), c) in PartAt(a, i, side, cur) <==> !a[i].JObj? && c == C_NOT_AN_OBJECT
{
  SubNames();
  FFPrefixed(i, []); FFPrefixed(i, S_DOT_FILL_ID); FFPrefixed(i, S_DOT_SIDE); FFPrefixed(i, S_DOT_CURRENCY);
  FFPrefixed(i, S_DOT_PRICE); FFPrefixed(i, S_DOT_QTY); FFPrefixed(i, S_DOT_VENUE);
  assert FillAt(i) + [] == FillAt(i);
}

lemma PartMemId(a: seq<J>, i: nat, side: Opt, cur: Opt)
  requires i < |a|
  ensures forall c :: (FF(i, S_DOT_FILL_ID), c) in PartAt(a, i, side, cur) <==> a[i].JObj? && ((c == C_NOT_NE_STRING && !ValidId(a[i])) || (c == C_DUPLICATE && ValidId(a[i]) && Field(a[i], K_FILL_ID).v.s in SeenAt(a, i)))
{
  SubNames();
  FFPrefixed(i, []); FFPrefixed(i, S_DOT_FILL_ID); FFPrefixed(i, S_DOT_SIDE); FFPrefixed(i, S_DOT_CURRENCY);
  FFPrefixed(i, S_DOT_PRICE); FFPrefixed(i, S_DOT_QTY); FFPrefixed(i, S_DOT_VENUE);
  assert FillAt(i) + [] == FillAt(i);
}

lemma PartMemSide(a: seq<J>, i: nat, side: Opt, cur: Opt)
  requires i < |a|
  ensures forall c :: (FF(i, S_DOT_SIDE), c) in PartAt(a, i, side, cur) <==> a[i].JObj? && ((c == C_SIDE_MISMATCH && IsSide(side) && Field(a[i], K_SIDE) != side) || (c == C_NOT_ALLOWED && !IsSide(side) && !IsSide(Field(a[i], K_SIDE))))
{
  SubNames();
  FFPrefixed(i, []); FFPrefixed(i, S_DOT_FILL_ID); FFPrefixed(i, S_DOT_SIDE); FFPrefixed(i, S_DOT_CURRENCY);
  FFPrefixed(i, S_DOT_PRICE); FFPrefixed(i, S_DOT_QTY); FFPrefixed(i, S_DOT_VENUE);
  assert FillAt(i) + [] == FillAt(i);
}

lemma PartMemCur(a: seq<J>, i: nat, side: Opt, cur: Opt)
  requires i < |a|
  ensures forall c :: (FF(i, S_DOT_CURRENCY), c) in PartAt(a, i, side, cur) <==> a[i].JObj? && ((c == C_CURRENCY_MISMATCH && CurrencyOk(cur) && Field(a[i], F_CURRENCY) != cur) || (c == C_NOT_A_STRING && !CurrencyOk(cur) && !(Field(a[i], F_CURRENCY).Some? && Field(a[i], F_CURRENCY).v.JStr?)))
{
  SubNames();
  FFPrefixed(i, []); FFPrefixed(i, S_DOT_FILL_ID); FFPrefixed(i, S_DOT_SIDE); FFPrefixed(i, S_DOT_CURRENCY);
  FFPrefixed(i, S_DOT_PRICE); FFPrefixed(i, S_DOT_QTY); FFPrefixed(i, S_DOT_VENUE);
  assert FillAt(i) + [] == FillAt(i);
}

lemma PartMemPrice(a: seq<J>, i: nat, side: Opt, cur: Opt)
  requires i < |a|
  ensures forall c :: (FF(i, S_DOT_PRICE), c) in PartAt(a, i, side, cur) <==> a[i].JObj? && ((c == C_NAIS && ParseUint(Field(a[i], K_PRICE)).Nothing?) || (c == C_NOT_POSITIVE && ParseUint(Field(a[i], K_PRICE)).Just? && ParseUint(Field(a[i], K_PRICE)).n <= 0))
{
  SubNames();
  FFPrefixed(i, []); FFPrefixed(i, S_DOT_FILL_ID); FFPrefixed(i, S_DOT_SIDE); FFPrefixed(i, S_DOT_CURRENCY);
  FFPrefixed(i, S_DOT_PRICE); FFPrefixed(i, S_DOT_QTY); FFPrefixed(i, S_DOT_VENUE);
  assert FillAt(i) + [] == FillAt(i);
}

lemma PartMemQty(a: seq<J>, i: nat, side: Opt, cur: Opt)
  requires i < |a|
  ensures forall c :: (FF(i, S_DOT_QTY), c) in PartAt(a, i, side, cur) <==> a[i].JObj? && ((c == C_NAIS && ParseUint(Field(a[i], K_QTY)).Nothing?) || (c == C_NOT_POSITIVE && ParseUint(Field(a[i], K_QTY)).Just? && ParseUint(Field(a[i], K_QTY)).n <= 0))
{
  SubNames();
  FFPrefixed(i, []); FFPrefixed(i, S_DOT_FILL_ID); FFPrefixed(i, S_DOT_SIDE); FFPrefixed(i, S_DOT_CURRENCY);
  FFPrefixed(i, S_DOT_PRICE); FFPrefixed(i, S_DOT_QTY); FFPrefixed(i, S_DOT_VENUE);
  assert FillAt(i) + [] == FillAt(i);
}

lemma PartMemVenue(a: seq<J>, i: nat, side: Opt, cur: Opt)
  requires i < |a|
  ensures forall c :: (FF(i, S_DOT_VENUE), c) in PartAt(a, i, side, cur) <==> a[i].JObj? && ((c == C_MISSING && IsNull(Field(a[i], K_VENUE))) || (c == C_NOT_ALLOWED && !IsNull(Field(a[i], K_VENUE)) && !IsVenue(Field(a[i], K_VENUE))))
{
  SubNames();
  FFPrefixed(i, []); FFPrefixed(i, S_DOT_FILL_ID); FFPrefixed(i, S_DOT_SIDE); FFPrefixed(i, S_DOT_CURRENCY);
  FFPrefixed(i, S_DOT_PRICE); FFPrefixed(i, S_DOT_QTY); FFPrefixed(i, S_DOT_VENUE);
  assert FillAt(i) + [] == FillAt(i);
}

lemma PartMemAdds(a: seq<J>, i: nat, side: Opt, cur: Opt)
  requires i < |a|
  ensures PartAt(a, i, side, cur) == [] ==> Adds(a[i])
{
  SubNames();
  FFPrefixed(i, []); FFPrefixed(i, S_DOT_FILL_ID); FFPrefixed(i, S_DOT_SIDE); FFPrefixed(i, S_DOT_CURRENCY);
  FFPrefixed(i, S_DOT_PRICE); FFPrefixed(i, S_DOT_QTY); FFPrefixed(i, S_DOT_VENUE);
  assert FillAt(i) + [] == FillAt(i);
}

lemma FillSplit(a: seq<J>, k: nat, side: Opt, cur: Opt)
  requires k < |a|
  ensures FillErrs(a, k, SeenAt(a, k), side, cur) == PartAt(a, k, side, cur) + FillErrs(a, k + 1, SeenAt(a, k + 1), side, cur)
{
}
lemma {:induction false} FillAsc(a: seq<J>, k: nat, side: Opt, cur: Opt)
  requires k <= |a|
  ensures Asc(FillErrs(a, k, SeenAt(a, k), side, cur), 10 + 10 * k, 10 + 10 * |a|)
  decreases |a| - k
{
  if k < |a| {
    FillAsc(a, k + 1, side, cur);
    PartFacts(a, k, side, cur);
    FillSplit(a, k, side, cur);
    AscCat(PartAt(a, k, side, cur), FillErrs(a, k + 1, SeenAt(a, k + 1), side, cur), 10 + 10 * k, 20 + 10 * k, 10 + 10 * |a|);
  }
}
lemma {:induction false} FillPre(a: seq<J>, k: nat, side: Opt, cur: Opt)
  requires k <= |a|
  ensures forall e :: e in FillErrs(a, k, SeenAt(a, k), side, cur) ==> FillPrefixed(e.0)
  decreases |a| - k
{
  if k < |a| {
    FillPre(a, k + 1, side, cur);
    PartFacts(a, k, side, cur);
    FillSplit(a, k, side, cur);
  }
}
lemma {:induction false} FillEmpty(a: seq<J>, k: nat, side: Opt, cur: Opt)
  requires k <= |a|
  ensures FillErrs(a, k, SeenAt(a, k), side, cur) == [] <==> forall i :: k <= i < |a| ==> PartAt(a, i, side, cur) == []
  decreases |a| - k
{
  if k < |a| {
    FillEmpty(a, k + 1, side, cur);
    FillSplit(a, k, side, cur);
    var P := PartAt(a, k, side, cur);
    var R := FillErrs(a, k + 1, SeenAt(a, k + 1), side, cur);
    assert |P + R| == |P| + |R|;
  }
}
lemma FillFacts(a: seq<J>, k: nat, side: Opt, cur: Opt)
  requires k <= |a|
  ensures Asc(FillErrs(a, k, SeenAt(a, k), side, cur), 10 + 10 * k, 10 + 10 * |a|)
  ensures forall e :: e in FillErrs(a, k, SeenAt(a, k), side, cur) ==> FillPrefixed(e.0)
  ensures FillErrs(a, k, SeenAt(a, k), side, cur) == [] <==> forall i :: k <= i < |a| ==> PartAt(a, i, side, cur) == []
{
  FillAsc(a, k, side, cur);
  FillPre(a, k, side, cur);
  FillEmpty(a, k, side, cur);
}
lemma {:induction false} FillMem(a: seq<J>, k: nat, side: Opt, cur: Opt, i: nat, s: Str, c: Str)
  requires k <= |a| && SubRank(s) >= 0
  ensures (FF(i, s), c) in FillErrs(a, k, SeenAt(a, k), side, cur) <==> k <= i < |a| && (FF(i, s), c) in PartAt(a, i, side, cur)
  decreases |a| - k
{
  RankFF(i, s, c);
  SubNames();
  assert SubRank(s) <= 6;
  FillFacts(a, k, side, cur);
  var E := FillErrs(a, k, SeenAt(a, k), side, cur);
  if (FF(i, s), c) in E { var m :| 0 <= m < |E| && E[m] == (FF(i, s), c); }
  if k < |a| {
    FillMem(a, k + 1, side, cur, i, s, c);
    FillFacts(a, k + 1, side, cur);
    PartFacts(a, k, side, cur);
    assert E == PartAt(a, k, side, cur) + FillErrs(a, k + 1, SeenAt(a, k + 1), side, cur);
    var R := FillErrs(a, k + 1, SeenAt(a, k + 1), side, cur);
    if (FF(i, s), c) in R { var m :| 0 <= m < |R| && R[m] == (FF(i, s), c); }
    var P := PartAt(a, k, side, cur);
    if (FF(i, s), c) in P { var m :| 0 <= m < |P| && P[m] == (FF(i, s), c); }
    if k < i < |a| && (FF(i, s), c) in PartAt(a, i, side, cur) { PartFacts(a, i, side, cur); }
  }
}

lemma CurSame(c: Str)
  ensures CurrencyExp(c).Just? <==> SExp(c) >= 0
  ensures CurrencyExp(c).Just? ==> CurrencyExp(c).n == SExp(c)
{
}

lemma ElemSame(f: J)
  requires Adds(f)
  ensures SQ(f) == ParseUint(Field(f, K_QTY)).n && SP(f) == ParseUint(Field(f, K_PRICE)).n && SQ(f) >= 1 && SP(f) >= 1
  ensures SGet(f.o, K_VENUE) == Field(f, K_VENUE)
{
  GetSame(f.o, K_QTY); GetSame(f.o, K_PRICE); GetSame(f.o, K_VENUE);
  ParseSame(Field(f, K_QTY)); ParseSame(Field(f, K_PRICE));
}
lemma {:induction false} SumLemma(a: seq<J>)
  requires forall i :: 0 <= i < |a| ==> Adds(a[i])
  ensures SumQty(a) == SSumQ(a) && SumPQ(a) == SSumPQ(a) && SumAuction(a) == SSumAuc(a)
  ensures SumQty(a) >= |a| && SumPQ(a) >= 0 && SumAuction(a) >= 0
{
  if a != [] {
    forall i | 0 <= i < |a[1..]| ensures Adds(a[1..][i]) { assert a[1..][i] == a[i + 1]; }
    SumLemma(a[1..]);
    assert Adds(a[0]);
    ElemSame(a[0]);
    var p := SP(a[0]);
    var q := SQ(a[0]);
    assert p * q >= 1 by { assert p >= 1 && q >= 1; }
    assert SumPQ(a) == p * q + SumPQ(a[1..]);
    assert SSumPQ(a) == p * q + SSumPQ(a[1..]);
  }
}

lemma Fmt2Spec(x: nat)
  ensures SFix2(Fmt2(x)) && SVal2(Fmt2(x)) == x
{
  var w := x / 100;
  var r := x % 100;
  NatSame(w); NatSame(r);
  var A := NatText(w);
  var B := (if r < 10 then [48] else []) + NatText(r);
  if r >= 10 { NatSame(r / 10); assert NatText(r) == [48 + r / 10, 48 + r % 10]; }
  assert |B| == 2 && 48 <= B[0] <= 57 && 48 <= B[1] <= 57;
  assert SDec(B) == 10 * (B[0] - 48) + B[1] - 48 by { assert B[..1] == [B[0]]; assert [B[0]][..0] == []; }
  assert SDec(B) == r;
  var t := Fmt2(x);
  assert t == A + [46] + B;
  assert t[..|t| - 3] == A;
  assert t[|t| - 2..] == B;
  assert t[0] == A[0];
}

lemma RDivBand(n: int, d: int)
  requires n >= 0 && d > 0
  ensures d * (2 * RDiv(n, d) - 1) <= 2 * n < d * (2 * RDiv(n, d) + 1)
{
  var q := (2 * n + d) / (2 * d);
  var r := (2 * n + d) % (2 * d);
  assert 2 * n + d == 2 * d * q + r && 0 <= r < 2 * d;
  assert d * (2 * q - 1) == 2 * d * q - d;
  assert d * (2 * q + 1) == 2 * d * q + d;
}

// Facts that tie the specification's reading of the input to the model's.
lemma TiesA(pp: Opt)
  requires IsObj(pp)
  ensures ErrsOf(Compute(pp)) == Errs(pp.v)
  ensures forall k :: Fld(pp, k) == Field(pp.v, k)
  ensures Proc(pp) <==> Processed(pp.v)
  ensures FA(pp) == FillsOf(pp.v)
  ensures forall k :: SU(Fld(pp, k)) >= 0 <==> ParseUint(Field(pp.v, k)).Just?
  ensures forall k :: ParseUint(Field(pp.v, k)).Just? ==> ParseUint(Field(pp.v, k)).n == SU(Fld(pp, k))
  ensures SCurOk(pp) <==> CurrencyOk(Field(pp.v, F_CURRENCY))
{
  reveal Compute();
  var o := pp.v;
  forall k ensures Fld(pp, k) == Field(o, k) { FldSame(pp, k); }
  forall k ensures SU(Fld(pp, k)) >= 0 <==> ParseUint(Field(o, k)).Just? { FldSame(pp, k); ParseSame(Field(o, k)); }
  forall k ensures ParseUint(Field(o, k)).Just? ==> ParseUint(Field(o, k)).n == SU(Fld(pp, k)) { FldSame(pp, k); ParseSame(Field(o, k)); }
  FldSame(pp, F_CURRENCY);
  FldSame(pp, F_FILLS);
  if Field(o, F_CURRENCY).Some? && Field(o, F_CURRENCY).v.JStr? { CurSame(Field(o, F_CURRENCY).v.s); }
}
lemma TiesB2(pp: Opt)
  requires IsObj(pp)
  ensures Processed(pp.v) ==> FillsErrs(pp.v) == FillErrs(FillsOf(pp.v), 0, SeenAt(FillsOf(pp.v), 0), Field(pp.v, F_SIDE), Field(pp.v, F_CURRENCY))
{
  if Processed(pp.v) {
    assert FillsErrs(pp.v) == FillErrs(FillsOf(pp.v), 0, [], Field(pp.v, F_SIDE), Field(pp.v, F_CURRENCY));
  }
}
lemma TiesB1(pp: Opt)
  requires IsObj(pp)
  ensures forall e :: e in FillsErrs(pp.v) ==> (if Processed(pp.v) then FillPrefixed(e.0) else e.0 == F_FILLS)
{
  var o := pp.v;
  TiesB2(pp);
  TopNames();
  if Processed(o) {
    FillFacts(FillsOf(o), 0, Field(o, F_SIDE), Field(o, F_CURRENCY));
  }
}
lemma TiesB3(pp: Opt)
  requires IsObj(pp)
  ensures Clean(pp, Errs(pp.v)) <==> FillsClean(pp.v)
{
  var o := pp.v;
  TiesA(pp);
  TiesB2(pp);
  TopNames();
  var a := FillsOf(o);
  if Processed(o) {
    FillFacts(a, 0, Field(o, F_SIDE), Field(o, F_CURRENCY));
    var fe := FillErrs(a, 0, SeenAt(a, 0), Field(o, F_SIDE), Field(o, F_CURRENCY));
    if fe != [] { assert fe[0] in Errs(o); }
  }
}
lemma TiesB(pp: Opt)
  requires IsObj(pp)
  ensures forall e :: e in FillsErrs(pp.v) ==> (if Processed(pp.v) then FillPrefixed(e.0) else e.0 == F_FILLS)
  ensures Processed(pp.v) ==> FillsErrs(pp.v) == FillErrs(FillsOf(pp.v), 0, SeenAt(FillsOf(pp.v), 0), Field(pp.v, F_SIDE), Field(pp.v, F_CURRENCY))
  ensures Clean(pp, Errs(pp.v)) <==> FillsClean(pp.v)
{
  TiesB1(pp);
  TiesB2(pp);
  TiesB3(pp);
}
lemma TiesC(pp: Opt)
  requires IsObj(pp) && FillsClean(pp.v)
  ensures Filled(pp.v) == SSumQ(FA(pp)) && SumQty(FillsOf(pp.v)) >= 1 && SumPQ(FillsOf(pp.v)) == SSumPQ(FA(pp)) && SumPQ(FillsOf(pp.v)) >= 0 && SumAuction(FillsOf(pp.v)) == SSumAuc(FA(pp)) && SumAuction(FillsOf(pp.v)) >= 0
{
  var o := pp.v;
  TiesA(pp);
  var a := FillsOf(o);
  FillFacts(a, 0, Field(o, F_SIDE), Field(o, F_CURRENCY));
  forall i | 0 <= i < |a| ensures Adds(a[i]) { PartMem(a, i, Field(o, F_SIDE), Field(o, F_CURRENCY)); }
  SumLemma(a);
}
lemma Ties(pp: Opt)
  requires IsObj(pp)
  ensures ErrsOf(Compute(pp)) == Errs(pp.v)
  ensures forall k :: Fld(pp, k) == Field(pp.v, k)
  ensures Proc(pp) <==> Processed(pp.v)
  ensures FA(pp) == FillsOf(pp.v)
  ensures forall k :: SU(Fld(pp, k)) >= 0 <==> ParseUint(Field(pp.v, k)).Just?
  ensures forall k :: ParseUint(Field(pp.v, k)).Just? ==> ParseUint(Field(pp.v, k)).n == SU(Fld(pp, k))
  ensures SCurOk(pp) <==> CurrencyOk(Field(pp.v, F_CURRENCY))
  ensures forall e :: e in FillsErrs(pp.v) ==> (if Processed(pp.v) then FillPrefixed(e.0) else e.0 == F_FILLS)
  ensures Processed(pp.v) ==> FillsErrs(pp.v) == FillErrs(FillsOf(pp.v), 0, SeenAt(FillsOf(pp.v), 0), Field(pp.v, F_SIDE), Field(pp.v, F_CURRENCY))
  ensures Clean(pp, Errs(pp.v)) <==> FillsClean(pp.v)
  ensures FillsClean(pp.v) ==> Filled(pp.v) == SSumQ(FA(pp)) && SumQty(FillsOf(pp.v)) >= 1 && SumPQ(FillsOf(pp.v)) == SSumPQ(FA(pp)) && SumPQ(FillsOf(pp.v)) >= 0 && SumAuction(FillsOf(pp.v)) == SSumAuc(FA(pp)) && SumAuction(FillsOf(pp.v)) >= 0
{
  TiesA(pp);
  TiesB(pp);
  if FillsClean(pp.v) { TiesC(pp); }
}

lemma LemBasic(pp: Opt)
  ensures !IsObj(pp) ==> Compute(pp) == Refused([(F_PP, C_NOT_AN_OBJECT)], [W_REFUSED])
  ensures Compute(pp).Refused? ==> |Compute(pp).errs| > 0 && Compute(pp).warnings == [W_REFUSED]
{
  reveal Compute();
  if IsObj(pp) { Ties(pp); }
}

lemma LemSide(pp: Opt)
  ensures forall c :: (F_SIDE, c) in ErrsOf(Compute(pp)) <==> IsObj(pp) && ((c == C_MISSING && SNull(Fld(pp, F_SIDE))) || (c == C_NOT_ALLOWED && !SNull(Fld(pp, F_SIDE)) && !SSideOk(Fld(pp, F_SIDE))))
{
  reveal Compute();
  TopNames();
  if IsObj(pp) { Ties(pp); }
}

lemma LemTarget(pp: Opt)
  ensures forall c :: (F_TARGET, c) in ErrsOf(Compute(pp)) <==> IsObj(pp) && ((c == C_MISSING && SNull(Fld(pp, F_TARGET))) || (c == C_NAIS && !SNull(Fld(pp, F_TARGET)) && SU(Fld(pp, F_TARGET)) < 0) || (c == C_NOT_POSITIVE && SU(Fld(pp, F_TARGET)) == 0) || (c == C_BELOW_FILLED && Clean(pp, ErrsOf(Compute(pp))) && 0 < SU(Fld(pp, F_TARGET)) < SSumQ(FA(pp))))
{
  reveal Compute();
  TopNames();
  if IsObj(pp) { Ties(pp); }
}

lemma LemCurrency(pp: Opt)
  ensures forall c :: (F_CURRENCY, c) in ErrsOf(Compute(pp)) <==> IsObj(pp) && ((c == C_MISSING && SNull(Fld(pp, F_CURRENCY))) || (c == C_UNKNOWN_CURRENCY && !SNull(Fld(pp, F_CURRENCY)) && !SCurOk(pp)))
{
  reveal Compute();
  TopNames();
  if IsObj(pp) { Ties(pp); }
}

lemma LemPd(pp: Opt)
  ensures forall c :: (F_PD, c) in ErrsOf(Compute(pp)) <==> IsObj(pp) && c == C_PD_RANGE && !SNull(Fld(pp, F_PD)) && SDigitOf(Fld(pp, F_PD)) < 0
{
  reveal Compute();
  TopNames();
  if IsObj(pp) { Ties(pp); }
}

lemma LemMarket(pp: Opt)
  ensures forall c :: (F_MARKET, c) in ErrsOf(Compute(pp)) <==> IsObj(pp) && ((c == C_MISSING && SNull(Fld(pp, F_MARKET))) || (c == C_NAIS && !SNull(Fld(pp, F_MARKET)) && SU(Fld(pp, F_MARKET)) < 0) || (c == C_NOT_POSITIVE && SU(Fld(pp, F_MARKET)) == 0) || (c == C_BELOW_FILLED && Clean(pp, ErrsOf(Compute(pp))) && 0 < SU(Fld(pp, F_MARKET)) < SSumQ(FA(pp))))
{
  reveal Compute();
  TopNames();
  if IsObj(pp) { Ties(pp); }
}

lemma LemWindow(pp: Opt)
  ensures forall c :: (F_WINDOW, c) in ErrsOf(Compute(pp)) <==> IsObj(pp) && ((c == C_MISSING && SNull(Fld(pp, F_WINDOW))) || (c == C_NOT_NE_STRING && !SNull(Fld(pp, F_WINDOW)) && !(Fld(pp, F_WINDOW).v.JStr? && |Fld(pp, F_WINDOW).v.s| > 0)))
{
  reveal Compute();
  TopNames();
  if IsObj(pp) { Ties(pp); }
}

lemma LemFills(pp: Opt)
  ensures forall c :: (F_FILLS, c) in ErrsOf(Compute(pp)) <==> IsObj(pp) && ((c == C_MISSING && SNull(Fld(pp, F_FILLS))) || (c == C_NOT_AN_ARRAY && !SNull(Fld(pp, F_FILLS)) && !Fld(pp, F_FILLS).v.JArr?) || (c == C_EMPTY && Fld(pp, F_FILLS) == Some(JArr([]))) || (c == C_TOO_MANY && Fld(pp, F_FILLS).Some? && Fld(pp, F_FILLS).v.JArr? && |Fld(pp, F_FILLS).v.a| > 5000))
{
  reveal Compute();
  TopNames();
  if IsObj(pp) { Ties(pp); }
}

lemma LemOrders(pp: Opt)
  ensures forall c :: (F_ORDERS, c) in ErrsOf(Compute(pp)) <==> IsObj(pp) && ((c == C_MISSING && SNull(Fld(pp, F_ORDERS))) || (c == C_NAIS && !SNull(Fld(pp, F_ORDERS)) && SU(Fld(pp, F_ORDERS)) < 0) || (c == C_BELOW_FILLS_COUNT && 0 <= SU(Fld(pp, F_ORDERS)) < |FA(pp)|))
{
  reveal Compute();
  TopNames();
  if IsObj(pp) { Ties(pp); }
}

lemma LemCancels(pp: Opt)
  ensures forall c :: (F_CANCELS, c) in ErrsOf(Compute(pp)) <==> IsObj(pp) && ((c == C_MISSING && SNull(Fld(pp, F_CANCELS))) || (c == C_NAIS && !SNull(Fld(pp, F_CANCELS)) && SU(Fld(pp, F_CANCELS)) < 0) || (c == C_ABOVE_ORDERS && SU(Fld(pp, F_CANCELS)) > SU(Fld(pp, F_ORDERS)) >= |FA(pp)|))
{
  reveal Compute();
  TopNames();
  if IsObj(pp) { Ties(pp); }
}

lemma LemFilled(pp: Opt)
  ensures forall c :: (F_FILLED, c) in ErrsOf(Compute(pp)) <==> Clean(pp, ErrsOf(Compute(pp))) && ((c == C_ABOVE_TARGET && 0 < SU(Fld(pp, F_TARGET)) < SSumQ(FA(pp))) || (c == C_ABOVE_MARKET && 0 < SU(Fld(pp, F_MARKET)) < SSumQ(FA(pp))))
{
  reveal Compute();
  TopNames();
  if IsObj(pp) { Ties(pp); }
}

// Fill i's errors in the output are its part.
lemma FillIn(pp: Opt, i: nat, s: Str, c: Str)
  requires IsObj(pp) && SubRank(s) >= 0
  ensures (FF(i, s), c) in ErrsOf(Compute(pp)) <==> i < |FA(pp)| && (FF(i, s), c) in PartAt(FA(pp), i, Field(pp.v, F_SIDE), Field(pp.v, F_CURRENCY))
{
  Ties(pp);
  TopNames();
  FFPrefixed(i, s);
  var o := pp.v;
  if Processed(o) { FillMem(FillsOf(o), 0, Field(o, F_SIDE), Field(o, F_CURRENCY), i, s, c); }
}
// Fill i's part, read through the specification's helpers.
lemma PartSpec(pp: Opt, i: nat)
  requires IsObj(pp) && i < |FA(pp)|
  ensures forall c :: (FF(i, []), c) in PartAt(FA(pp), i, Field(pp.v, F_SIDE), Field(pp.v, F_CURRENCY)) <==> !FA(pp)[i].JObj? && c == C_NOT_AN_OBJECT
  ensures forall c :: (FF(i, S_DOT_FILL_ID), c) in PartAt(FA(pp), i, Field(pp.v, F_SIDE), Field(pp.v, F_CURRENCY)) <==> FA(pp)[i].JObj? && ((c == C_NOT_NE_STRING && !SNonEmpty(FG(pp, i, K_FILL_ID))) || (c == C_DUPLICATE && SNonEmpty(FG(pp, i, K_FILL_ID)) && exists j :: 0 <= j < i && FA(pp)[j].JObj? && FG(pp, j, K_FILL_ID) == FG(pp, i, K_FILL_ID)))
  ensures forall c :: (FF(i, S_DOT_SIDE), c) in PartAt(FA(pp), i, Field(pp.v, F_SIDE), Field(pp.v, F_CURRENCY)) <==> FA(pp)[i].JObj? && ((c == C_SIDE_MISMATCH && SSideOk(Fld(pp, F_SIDE)) && FG(pp, i, K_SIDE) != Fld(pp, F_SIDE)) || (c == C_NOT_ALLOWED && !SSideOk(Fld(pp, F_SIDE)) && !SSideOk(FG(pp, i, K_SIDE))))
  ensures forall c :: (FF(i, S_DOT_CURRENCY), c) in PartAt(FA(pp), i, Field(pp.v, F_SIDE), Field(pp.v, F_CURRENCY)) <==> FA(pp)[i].JObj? && ((c == C_CURRENCY_MISMATCH && SCurOk(pp) && FG(pp, i, F_CURRENCY) != Fld(pp, F_CURRENCY)) || (c == C_NOT_A_STRING && !SCurOk(pp) && !(FG(pp, i, F_CURRENCY).Some? && FG(pp, i, F_CURRENCY).v.JStr?)))
  ensures forall c :: (FF(i, S_DOT_PRICE), c) in PartAt(FA(pp), i, Field(pp.v, F_SIDE), Field(pp.v, F_CURRENCY)) <==> FA(pp)[i].JObj? && ((c == C_NAIS && SU(FG(pp, i, K_PRICE)) < 0) || (c == C_NOT_POSITIVE && SU(FG(pp, i, K_PRICE)) == 0))
  ensures forall c :: (FF(i, S_DOT_QTY), c) in PartAt(FA(pp), i, Field(pp.v, F_SIDE), Field(pp.v, F_CURRENCY)) <==> FA(pp)[i].JObj? && ((c == C_NAIS && SU(FG(pp, i, K_QTY)) < 0) || (c == C_NOT_POSITIVE && SU(FG(pp, i, K_QTY)) == 0))
  ensures forall c :: (FF(i, S_DOT_VENUE), c) in PartAt(FA(pp), i, Field(pp.v, F_SIDE), Field(pp.v, F_CURRENCY)) <==> FA(pp)[i].JObj? && ((c == C_MISSING && SNull(FG(pp, i, K_VENUE))) || (c == C_NOT_ALLOWED && !SNull(FG(pp, i, K_VENUE)) && FG(pp, i, K_VENUE).v != JStr(U("auction")) && FG(pp, i, K_VENUE).v != JStr(U("continuous"))))
{
  TiesA(pp);
  var o := pp.v;
  var a := FA(pp);
  PartMem(a, i, Field(o, F_SIDE), Field(o, F_CURRENCY));
  if a[i].JObj? {
    GetSame(a[i].o, K_FILL_ID); GetSame(a[i].o, K_SIDE); GetSame(a[i].o, F_CURRENCY); GetSame(a[i].o, K_PRICE); GetSame(a[i].o, K_QTY); GetSame(a[i].o, K_VENUE);
    ParseSame(Field(a[i], K_PRICE)); ParseSame(Field(a[i], K_QTY));
    forall j | 0 <= j < i && a[j].JObj? ensures FG(pp, j, K_FILL_ID) == Field(a[j], K_FILL_ID) { GetSame(a[j].o, K_FILL_ID); }
    if ValidId(a[i]) { SeenMem(a, i, Field(a[i], K_FILL_ID).v.s); }
  }
}

lemma LemFill(pp: Opt)
  ensures forall i: nat, c :: (FF(i, []), c) in ErrsOf(Compute(pp)) <==> i < |FA(pp)| && !FA(pp)[i].JObj? && c == C_NOT_AN_OBJECT
  ensures forall i: nat, c :: (FF(i, S_DOT_FILL_ID), c) in ErrsOf(Compute(pp)) <==> i < |FA(pp)| && FA(pp)[i].JObj? && ((c == C_NOT_NE_STRING && !SNonEmpty(FG(pp, i, K_FILL_ID))) || (c == C_DUPLICATE && SNonEmpty(FG(pp, i, K_FILL_ID)) && exists j :: 0 <= j < i && FA(pp)[j].JObj? && FG(pp, j, K_FILL_ID) == FG(pp, i, K_FILL_ID)))
  ensures forall i: nat, c :: (FF(i, S_DOT_SIDE), c) in ErrsOf(Compute(pp)) <==> i < |FA(pp)| && FA(pp)[i].JObj? && ((c == C_SIDE_MISMATCH && SSideOk(Fld(pp, F_SIDE)) && FG(pp, i, K_SIDE) != Fld(pp, F_SIDE)) || (c == C_NOT_ALLOWED && !SSideOk(Fld(pp, F_SIDE)) && !SSideOk(FG(pp, i, K_SIDE))))
  ensures forall i: nat, c :: (FF(i, S_DOT_CURRENCY), c) in ErrsOf(Compute(pp)) <==> i < |FA(pp)| && FA(pp)[i].JObj? && ((c == C_CURRENCY_MISMATCH && SCurOk(pp) && FG(pp, i, F_CURRENCY) != Fld(pp, F_CURRENCY)) || (c == C_NOT_A_STRING && !SCurOk(pp) && !(FG(pp, i, F_CURRENCY).Some? && FG(pp, i, F_CURRENCY).v.JStr?)))
  ensures forall i: nat, c :: (FF(i, S_DOT_PRICE), c) in ErrsOf(Compute(pp)) <==> i < |FA(pp)| && FA(pp)[i].JObj? && ((c == C_NAIS && SU(FG(pp, i, K_PRICE)) < 0) || (c == C_NOT_POSITIVE && SU(FG(pp, i, K_PRICE)) == 0))
  ensures forall i: nat, c :: (FF(i, S_DOT_QTY), c) in ErrsOf(Compute(pp)) <==> i < |FA(pp)| && FA(pp)[i].JObj? && ((c == C_NAIS && SU(FG(pp, i, K_QTY)) < 0) || (c == C_NOT_POSITIVE && SU(FG(pp, i, K_QTY)) == 0))
  ensures forall i: nat, c :: (FF(i, S_DOT_VENUE), c) in ErrsOf(Compute(pp)) <==> i < |FA(pp)| && FA(pp)[i].JObj? && ((c == C_MISSING && SNull(FG(pp, i, K_VENUE))) || (c == C_NOT_ALLOWED && !SNull(FG(pp, i, K_VENUE)) && FG(pp, i, K_VENUE).v != JStr(U("auction")) && FG(pp, i, K_VENUE).v != JStr(U("continuous"))))
{
  reveal Compute();
  TopNames();
  SubNames();
  if !IsObj(pp) {
    forall i: nat, s: Str ensures FF(i, s) != F_PP { FFPrefixed(i, s); }
  } else {
    TiesA(pp);
    forall i: nat, c: Str ensures (FF(i, []), c) in ErrsOf(Compute(pp)) <==> i < |FA(pp)| && !FA(pp)[i].JObj? && c == C_NOT_AN_OBJECT { FillIn(pp, i, [], c); if i < |FA(pp)| { PartSpec(pp, i); } }
    forall i: nat, c: Str ensures (FF(i, S_DOT_FILL_ID), c) in ErrsOf(Compute(pp)) <==> i < |FA(pp)| && FA(pp)[i].JObj? && ((c == C_NOT_NE_STRING && !SNonEmpty(FG(pp, i, K_FILL_ID))) || (c == C_DUPLICATE && SNonEmpty(FG(pp, i, K_FILL_ID)) && exists j :: 0 <= j < i && FA(pp)[j].JObj? && FG(pp, j, K_FILL_ID) == FG(pp, i, K_FILL_ID))) { FillIn(pp, i, S_DOT_FILL_ID, c); if i < |FA(pp)| { PartSpec(pp, i); } }
    forall i: nat, c: Str ensures (FF(i, S_DOT_SIDE), c) in ErrsOf(Compute(pp)) <==> i < |FA(pp)| && FA(pp)[i].JObj? && ((c == C_SIDE_MISMATCH && SSideOk(Fld(pp, F_SIDE)) && FG(pp, i, K_SIDE) != Fld(pp, F_SIDE)) || (c == C_NOT_ALLOWED && !SSideOk(Fld(pp, F_SIDE)) && !SSideOk(FG(pp, i, K_SIDE)))) { FillIn(pp, i, S_DOT_SIDE, c); if i < |FA(pp)| { PartSpec(pp, i); } }
    forall i: nat, c: Str ensures (FF(i, S_DOT_CURRENCY), c) in ErrsOf(Compute(pp)) <==> i < |FA(pp)| && FA(pp)[i].JObj? && ((c == C_CURRENCY_MISMATCH && SCurOk(pp) && FG(pp, i, F_CURRENCY) != Fld(pp, F_CURRENCY)) || (c == C_NOT_A_STRING && !SCurOk(pp) && !(FG(pp, i, F_CURRENCY).Some? && FG(pp, i, F_CURRENCY).v.JStr?))) { FillIn(pp, i, S_DOT_CURRENCY, c); if i < |FA(pp)| { PartSpec(pp, i); } }
    forall i: nat, c: Str ensures (FF(i, S_DOT_PRICE), c) in ErrsOf(Compute(pp)) <==> i < |FA(pp)| && FA(pp)[i].JObj? && ((c == C_NAIS && SU(FG(pp, i, K_PRICE)) < 0) || (c == C_NOT_POSITIVE && SU(FG(pp, i, K_PRICE)) == 0)) { FillIn(pp, i, S_DOT_PRICE, c); if i < |FA(pp)| { PartSpec(pp, i); } }
    forall i: nat, c: Str ensures (FF(i, S_DOT_QTY), c) in ErrsOf(Compute(pp)) <==> i < |FA(pp)| && FA(pp)[i].JObj? && ((c == C_NAIS && SU(FG(pp, i, K_QTY)) < 0) || (c == C_NOT_POSITIVE && SU(FG(pp, i, K_QTY)) == 0)) { FillIn(pp, i, S_DOT_QTY, c); if i < |FA(pp)| { PartSpec(pp, i); } }
    forall i: nat, c: Str ensures (FF(i, S_DOT_VENUE), c) in ErrsOf(Compute(pp)) <==> i < |FA(pp)| && FA(pp)[i].JObj? && ((c == C_MISSING && SNull(FG(pp, i, K_VENUE))) || (c == C_NOT_ALLOWED && !SNull(FG(pp, i, K_VENUE)) && FG(pp, i, K_VENUE).v != JStr(U("auction")) && FG(pp, i, K_VENUE).v != JStr(U("continuous")))) { FillIn(pp, i, S_DOT_VENUE, c); if i < |FA(pp)| { PartSpec(pp, i); } }
  }
}

lemma AscPoint(E: seq<Err>, lo: int, hi: int)
  requires Asc(E, lo, hi)
  ensures forall k :: 0 <= k < |E| ==> lo <= Rank(E[k]) < hi && (k + 1 < |E| ==> Rank(E[k]) < Rank(E[k + 1]))
{
}

// The top-field and count errors are in the kernel's order on their own.
lemma RankTopAsc(o: J)
  ensures Asc(SideErrs(o) + UintErrs(F_TARGET, Field(o, F_TARGET)) + CurrencyErrs(o) + PdErrs(o) + UintErrs(F_MARKET, Field(o, F_MARKET)) + WindowErrs(o), 0, 6)
{
  forall c: Str ensures Rank((F_SIDE, c)) == 0 && Rank((F_CURRENCY, c)) == 2 && Rank((F_PD, c)) == 3 && Rank((F_WINDOW, c)) == 5 && Rank((F_FILLS, c)) == 6
    && Rank((F_TARGET, c)) == (if c == C_BELOW_FILLED then 100003 else 1) && Rank((F_MARKET, c)) == (if c == C_BELOW_FILLED then 100005 else 4)
    && Rank((F_ORDERS, c)) == 100000 && Rank((F_CANCELS, c)) == 100001 { RankTop(c); }
  RankTop([]);
  assert |C_BELOW_FILLED| == 16 && |C_MISSING| == 7 && |C_NAIS| == 21 && |C_NOT_POSITIVE| == 12;
  var p1 := SideErrs(o);
  var p2 := UintErrs(F_TARGET, Field(o, F_TARGET));
  var p3 := CurrencyErrs(o);
  var p4 := PdErrs(o);
  var p5 := UintErrs(F_MARKET, Field(o, F_MARKET));
  var p6 := WindowErrs(o);
  assert Asc(p1, 0, 1);
  assert Asc(p2, 1, 2);
  assert Asc(p3, 2, 3);
  assert Asc(p4, 3, 4);
  assert Asc(p5, 4, 5);
  assert Asc(p6, 5, 6);
  AscCat(p1, p2, 0, 1, 2);
  AscCat(p1 + p2, p3, 0, 2, 3);
  AscCat(p1 + p2 + p3, p4, 0, 3, 4);
  AscCat(p1 + p2 + p3 + p4, p5, 0, 4, 5);
  AscCat(p1 + p2 + p3 + p4 + p5, p6, 0, 5, 6);
}
// The fill errors are in the kernel's order on their own.
lemma RankFillsAsc(o: J)
  ensures Asc(FillsErrs(o), 6, 100000)
{
  var a := FillsOf(o);
  if Processed(o) { FillFacts(a, 0, Field(o, F_SIDE), Field(o, F_CURRENCY)); AscWiden(FillsErrs(o), 10, 10 + 10 * |a|, 6, 100000); }
  else { assert Asc(FillsErrs(o), 6, 100000); }
}
// The order and cross-field errors are in the kernel's order on their own.
lemma RankTailAsc(o: J)
  ensures Asc(OrdersErrs(o), 100000, 100001) && Asc(CancelsErrs(o), 100001, 100002) && Asc(CrossErrs(o), 100002, 100006)
  ensures Asc(OrdersErrs(o) + CancelsErrs(o) + CrossErrs(o), 100000, 100006)
{
  forall c: Str ensures Rank((F_ORDERS, c)) == 100000 && Rank((F_CANCELS, c)) == 100001
    && Rank((F_TARGET, c)) == (if c == C_BELOW_FILLED then 100003 else 1) && Rank((F_MARKET, c)) == (if c == C_BELOW_FILLED then 100005 else 4)
    && Rank((F_FILLED, c)) == (if c == C_ABOVE_TARGET then 100002 else if c == C_ABOVE_MARKET then 100004 else -1) { RankTop(c); }
  assert |C_BELOW_FILLED| == 16 && |C_ABOVE_TARGET| == 18 && |C_ABOVE_MARKET| == 19;
  var p8 := OrdersErrs(o);
  var p9 := CancelsErrs(o);
  var p10 := CrossErrs(o);
  assert Asc(p8, 100000, 100001);
  assert Asc(p9, 100001, 100002);
  assert Asc(p10, 100002, 100006);
  AscCat(p8, p9, 100000, 100001, 100002);
  AscCat(p8 + p9, p10, 100000, 100002, 100006);
}
lemma LemRank(pp: Opt)
  ensures IsObj(pp) ==> forall k :: 0 <= k < |ErrsOf(Compute(pp))| ==> 0 <= Rank(ErrsOf(Compute(pp))[k]) && (k + 1 < |ErrsOf(Compute(pp))| ==> Rank(ErrsOf(Compute(pp))[k]) < Rank(ErrsOf(Compute(pp))[k + 1]))
{
  if IsObj(pp) {
    TiesA(pp);
    TiesB(pp);
    var o := pp.v;
    RankTopAsc(o);
    RankFillsAsc(o);
    RankTailAsc(o);
    var p1 := SideErrs(o);
    var p2 := UintErrs(F_TARGET, Field(o, F_TARGET));
    var p3 := CurrencyErrs(o);
    var p4 := PdErrs(o);
    var p5 := UintErrs(F_MARKET, Field(o, F_MARKET));
    var p6 := WindowErrs(o);
    var p7 := FillsErrs(o);
    var p8 := OrdersErrs(o);
    var p9 := CancelsErrs(o);
    var p10 := CrossErrs(o);
    AscCat(p1 + p2 + p3 + p4 + p5 + p6, p7, 0, 6, 100000);
    AscCat(p1 + p2 + p3 + p4 + p5 + p6 + p7, p8, 0, 100000, 100001);
    AscCat(p1 + p2 + p3 + p4 + p5 + p6 + p7 + p8, p9, 0, 100001, 100002);
    AscCat(p1 + p2 + p3 + p4 + p5 + p6 + p7 + p8 + p9, p10, 0, 100002, 100006);
    assert Errs(o) == p1 + p2 + p3 + p4 + p5 + p6 + p7 + p8 + p9 + p10;
    assert ErrsOf(Compute(pp)) == Errs(o);
    AscPoint(Errs(o), 0, 100006);
  }
}

lemma LemOk(pp: Opt)
  ensures Compute(pp).Ok? ==> Fld(pp, F_SIDE) == Some(JStr(Compute(pp).side)) && Fld(pp, F_CURRENCY) == Some(JStr(Compute(pp).currency)) && Compute(pp).exponent == SExp(Compute(pp).currency) && Fld(pp, F_WINDOW) == Some(JStr(Compute(pp).window))
  ensures Compute(pp).Ok? ==> Compute(pp).priceDecimals == if SNull(Fld(pp, F_PD)) then Compute(pp).exponent else SDigitOf(Fld(pp, F_PD))
  ensures Compute(pp).Ok? ==> Compute(pp).fillsCount == |FA(pp)| && Compute(pp).filled == SSumQ(FA(pp)) && Compute(pp).filled + Compute(pp).unfilled == SU(Fld(pp, F_TARGET))
  ensures Compute(pp).Ok? ==> (Compute(pp).complete <==> Compute(pp).unfilled == 0) && Compute(pp).warnings == (if Compute(pp).complete then [] else [W_INCOMPLETE])
  ensures Compute(pp).Ok? ==> Compute(pp).pqSum == SSumPQ(FA(pp)) && Compute(pp).residual == Compute(pp).pqSum - Compute(pp).vwap * Compute(pp).filled
  ensures Compute(pp).Ok? ==> Compute(pp).filled * (2 * Compute(pp).vwap - 1) <= 2 * Compute(pp).pqSum < Compute(pp).filled * (2 * Compute(pp).vwap + 1)
  ensures Compute(pp).Ok? ==> SFix2(Compute(pp).fillRate) && SU(Fld(pp, F_TARGET)) * (2 * SVal2(Compute(pp).fillRate) - 1) <= 20000 * Compute(pp).filled < SU(Fld(pp, F_TARGET)) * (2 * SVal2(Compute(pp).fillRate) + 1)
  ensures Compute(pp).Ok? ==> SFix2(Compute(pp).participation) && SU(Fld(pp, F_MARKET)) * (2 * SVal2(Compute(pp).participation) - 1) <= 20000 * Compute(pp).filled < SU(Fld(pp, F_MARKET)) * (2 * SVal2(Compute(pp).participation) + 1)
  ensures Compute(pp).Ok? ==> SFix2(Compute(pp).auctionShare) && Compute(pp).filled * (2 * SVal2(Compute(pp).auctionShare) - 1) <= 20000 * SSumAuc(FA(pp)) < Compute(pp).filled * (2 * SVal2(Compute(pp).auctionShare) + 1)
  ensures Compute(pp).Ok? ==> SFix2(Compute(pp).cancelRatio) && SU(Fld(pp, F_ORDERS)) * (2 * SVal2(Compute(pp).cancelRatio) - 1) <= 200 * SU(Fld(pp, F_CANCELS)) < SU(Fld(pp, F_ORDERS)) * (2 * SVal2(Compute(pp).cancelRatio) + 1)
  ensures Compute(pp).Ok? ==> SFix2(Compute(pp).orderToTrade) && Compute(pp).fillsCount * (2 * SVal2(Compute(pp).orderToTrade) - 1) <= 200 * SU(Fld(pp, F_ORDERS)) < Compute(pp).fillsCount * (2 * SVal2(Compute(pp).orderToTrade) + 1)
{
  reveal Compute();
  if IsObj(pp) && |Errs(pp.v)| == 0 {
    Ties(pp);
    var o := pp.v;
    var a := FillsOf(o);
    var filled := SumQty(a);
    var pq := SumPQ(a);
    var target := ParseUint(Field(o, F_TARGET)).n;
    var market := ParseUint(Field(o, F_MARKET)).n;
    var orders := ParseUint(Field(o, F_ORDERS)).n;
    var cancels := ParseUint(Field(o, F_CANCELS)).n;
    CurSame(Field(o, F_CURRENCY).v.s);
    RDivBand(pq, filled);
    RDivBand(filled * 10000, target);
    RDivBand(filled * 10000, market);
    RDivBand(SumAuction(a) * 10000, filled);
    RDivBand(cancels * 100, orders);
    RDivBand(orders * 100, |a|);
    Fmt2Spec(RDiv(filled * 10000, target));
    Fmt2Spec(RDiv(filled * 10000, market));
    Fmt2Spec(RDiv(SumAuction(a) * 10000, filled));
    Fmt2Spec(RDiv(cancels * 100, orders));
    Fmt2Spec(RDiv(orders * 100, |a|));
  }
}

// Witness: an empty object is refused with every required field missing, in the kernel's order.
lemma WitnessEmptyObject()
  ensures Compute(Some(JObj([]))) == Refused([(F_SIDE, C_MISSING), (F_TARGET, C_MISSING), (F_CURRENCY, C_MISSING), (F_MARKET, C_MISSING), (F_WINDOW, C_MISSING), (F_FILLS, C_MISSING), (F_ORDERS, C_MISSING), (F_CANCELS, C_MISSING)], [W_REFUSED])
{
  reveal Compute();
}

// Witness: a vwap of 7 / 2 rounds half away to 4, 2/3 of a target shows as 66.67, a ratio of
// 1/8 shows as 0.13, and a padded integer text has no value.
lemma WitnessRounding()
  ensures RDiv(7, 2) == 4 && Fmt2(RDiv(20000, 3)) == U("66.67") && Fmt2(RDiv(100, 8)) == U("0.13")
  ensures ParseUint(Some(JStr(U("007")))) == Nothing && ParseUint(Some(JStr(U("1000")))) == Just(1000)
{
  assert RDiv(20000, 3) == 6667;
  assert NatText(66) == U("66") by { assert NatText(6) == [54]; }
  assert NatText(67) == U("67") by { assert NatText(6) == [54]; }
  assert RDiv(100, 8) == 13;
  assert NatText(13) == U("13") by { assert NatText(1) == [49]; }
  assert DigitsValue(U("1000")) == 1000 by {
    assert U("1000")[..3] == U("100"); assert U("100")[..2] == U("10"); assert U("10")[..1] == U("1"); assert U("1")[..0] == [];
  }
}
