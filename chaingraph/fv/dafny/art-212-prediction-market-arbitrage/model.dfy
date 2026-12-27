// Prediction Market Arbitrage exact-arithmetic model.

const DISCLAIMER: seq<char> := "Not financial advice. Arb opportunities are transient and may disappear before execution. Verify current prices and fees with each venue. For informational purposes only."
const DEFAULT_FEE_REGIME: seq<char> := "polymarket_global"
const DEFAULT_MARKET_CATEGORY: seq<char> := "other"
const DEFAULT_AS_OF: seq<char> := "2026-10-30"
const PRICE_SCALE: int := 1000000
const CONTRACT_SCALE: int := 1000000

datatype Rat = Rat(num: int, den: int)

datatype ParsedNum =
  | PNaN
  | PPosInf
  | PNegInf
  | PVal(num: int, den: int)

datatype RawNum =
  | NumMissing
  | NumNull
  | NumBool(b: bool)
  | NumWrongType
  | NumNaN
  | NumPosInf
  | NumNegInf
  | NumVal(num: int, den: int)
  | NumStr(raw: seq<char>, parsed: ParsedNum)

datatype RawStr =
  | StrMissing
  | StrNull
  | StrFalsy
  | StrVal(s: seq<char>)

datatype MaybeStr = NoStr | SomeStr(s: seq<char>)

datatype FeeLeg = FeeLeg(micro: int, regime: seq<char>, theta: MaybeStr)

datatype Out = Out(
  venue_a: seq<char>,
  venue_b: seq<char>,
  yes_price_a_e6: int,
  no_price_b_e6: int,
  payout_e6: int,
  gross_spread_e6: int,
  gross_spread_pct_e4: int,
  arb_exists: bool,
  stake_total_e2: int,
  k_contracts_e4: int,
  capital_deployed_e2: int,
  gross_profit_e2: int,
  fee_a_e6: int,
  fee_b_e6: int,
  total_fees_e6: int,
  fee_regime_a: seq<char>,
  fee_regime_b: seq<char>,
  fee_theta_a: MaybeStr,
  fee_theta_b: MaybeStr,
  fee_market_category: MaybeStr,
  fee_as_of: MaybeStr,
  net_profit_e2: int,
  net_edge_pct_e4: int,
  min_spread_to_break_even_e4: int,
  implied_prob_yes_a_e4: int,
  implied_prob_yes_b_e4: int,
  consensus_gap_e4: int,
  disclaimer: seq<char>
)

function AbsI(x: int): int { if x < 0 then -x else x }

function IsJsSpace(c: char): bool
{
  var cp := c as int;
  (0x0009 <= cp <= 0x000D) || cp == 0x0020 || cp == 0x00A0 || cp == 0x1680 ||
  (0x2000 <= cp <= 0x200A) || cp == 0x2028 || cp == 0x2029 || cp == 0x202F ||
  cp == 0x205F || cp == 0x3000 || cp == 0xFEFF
}

function TrimLeft(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s else if IsJsSpace(s[0]) then TrimLeft(s[1..]) else s
}

function TrimRight(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s else if IsJsSpace(s[|s| - 1]) then TrimRight(s[..|s| - 1]) else s
}

function JsTrim(s: seq<char>): seq<char>
{
  TrimRight(TrimLeft(s))
}

function LowerChar(c: char): char
{
  if 'A' <= c <= 'Z' then ((c as int) + 32) as char else c
}

function ToLowerAscii(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then "" else [LowerChar(s[0])] + ToLowerAscii(s[1..])
}

function IsDigit(c: char): bool { '0' <= c <= '9' }

function IsDateStr(s: seq<char>): bool
{
  |s| == 10 &&
  IsDigit(s[0]) && IsDigit(s[1]) && IsDigit(s[2]) && IsDigit(s[3]) &&
  s[4] == '-' &&
  IsDigit(s[5]) && IsDigit(s[6]) &&
  s[7] == '-' &&
  IsDigit(s[8]) && IsDigit(s[9])
}

function StrGe(a: seq<char>, b: seq<char>): bool
  decreases |a|
{
  if |b| == 0 then true
  else if |a| == 0 then false
  else if a[0] > b[0] then true
  else if a[0] < b[0] then false
  else StrGe(a[1..], b[1..])
}

function SafeNum(x: RawNum, def: Rat): Rat
{
  match x
  case NumNull => Rat(0, 1)
  case NumBool(b) => Rat(if b then 1 else 0, 1)
  case NumVal(n, d) => if d > 0 then Rat(n, d) else def
  case NumStr(raw, p) =>
    if JsTrim(raw) == "" then Rat(0, 1)
    else if p.PVal? && p.den > 0 then Rat(p.num, p.den)
    else def
  case _ => def
}

function RatLe(a: Rat, b: Rat): bool
{
  if a.den <= 0 || b.den <= 0 then false
  else a.num * b.den <= b.num * a.den
}

function RatMax(a: Rat, b: Rat): Rat
{
  if RatLe(a, b) then b else a
}

function RatMin(a: Rat, b: Rat): Rat
{
  if RatLe(a, b) then a else b
}

function RatAdd(a: Rat, b: Rat): Rat
{
  if a.den <= 0 || b.den <= 0 then Rat(0, 1)
  else Rat(a.num * b.den + b.num * a.den, a.den * b.den)
}

function RatSub(a: Rat, b: Rat): Rat
{
  if a.den <= 0 || b.den <= 0 then Rat(0, 1)
  else Rat(a.num * b.den - b.num * a.den, a.den * b.den)
}

function {:opaque} RatMul(a: Rat, b: Rat): Rat
{
  if a.den <= 0 || b.den <= 0 then Rat(0, 1)
  else Rat(a.num * b.num, a.den * b.den)
}

function {:opaque} RatDiv(a: Rat, b: Rat): Rat
{
  if a.den <= 0 || b.den <= 0 || b.num == 0 then Rat(0, 1)
  else if b.num > 0 then Rat(a.num * b.den, a.den * b.num)
  else Rat(-a.num * b.den, a.den * (-b.num))
}

function {:opaque} RoundHalfUp(num: int, den: int): int
{
  if den <= 0 then 0 else (2 * num + den) / (2 * den)
}

function {:opaque} CeilDiv(a: int, b: int): int
{
  if b <= 0 then 0 else (a + b - 1) / b
}

function {:opaque} RoundScale(r: Rat, scale: int): int
{
  if r.den <= 0 then 0 else RoundHalfUp(r.num * scale, r.den)
}

function VenueOr(x: RawStr, def: seq<char>): seq<char>
{
  match x
  case StrVal(s) => if s == "" then def else s
  case _ => def
}

function ResolveFeeRegime(x: RawStr): seq<char>
{
  if x == StrVal("polymarket_us") then "polymarket_us" else DEFAULT_FEE_REGIME
}

function IsKnownCategory(c: seq<char>): bool
{
  c == "crypto" || c == "sports" || c == "finance" || c == "politics" ||
  c == "economics" || c == "culture" || c == "weather" || c == "other" ||
  c == "mentions" || c == "tech" || c == "geopolitics" || c == "combos"
}

function ResolveCategory(x: RawStr): seq<char>
{
  var raw := match x
    case StrVal(s) => if s == "" then DEFAULT_MARKET_CATEGORY else s
    case _ => DEFAULT_MARKET_CATEGORY;
  var lc := ToLowerAscii(raw);
  if IsKnownCategory(lc) then lc else DEFAULT_MARKET_CATEGORY
}

function ResolveAsOf(x: RawStr): seq<char>
{
  match x
  case StrVal(s) => if IsDateStr(s) then s else DEFAULT_AS_OF
  case _ => DEFAULT_AS_OF
}

function ClampInt(lo: int, hi: int, x: int): int
{
  if x < lo then lo else if x > hi then hi else x
}

function PolyGlobalThetaNum(cat: seq<char>): int
{
  if cat == "crypto" then 7
  else if cat == "finance" || cat == "politics" || cat == "mentions" || cat == "tech" then 4
  else if cat == "geopolitics" then 0
  else 5
}

function PolyGlobalThetaDen(cat: seq<char>): int
{
  if cat == "geopolitics" then 1 else 100
}

function PolyGlobalThetaLabel(cat: seq<char>): seq<char>
{
  if cat == "crypto" then "0.07"
  else if cat == "finance" || cat == "politics" || cat == "mentions" || cat == "tech" then "0.04"
  else if cat == "geopolitics" then "0"
  else "0.05"
}

function {:opaque} VenueFee(
  venue: seq<char>,
  cu: int,
  priceRatio: Rat,
  feeRegime: seq<char>,
  marketCat: seq<char>,
  asOf: seq<char>
): FeeLeg
{
  var pu := ClampInt(1000, 999000, RoundScale(priceRatio, PRICE_SCALE));
  var baseDen := CONTRACT_SCALE * PRICE_SCALE * PRICE_SCALE;
  if venue == "kalshi" then
    var fNum := 7 * cu * pu * (PRICE_SCALE - pu);
    var fDen := 100 * baseDen;
    FeeLeg(CeilDiv(fNum * 100, fDen) * 10000, "kalshi", SomeStr("0.07"))
  else if venue == "polymarket" then
    if feeRegime == "polymarket_us" then
      var tNum := if StrGe(asOf, "2026-09-17") then 695 else if StrGe(asOf, "2026-07-01") then 6 else 5;
      var tDen := if StrGe(asOf, "2026-09-17") then 10000 else 100;
      var tLbl := if StrGe(asOf, "2026-09-17") then "0.0695" else if StrGe(asOf, "2026-07-01") then "0.06" else "0.05";
      var fNum := tNum * cu * pu * (PRICE_SCALE - pu);
      var fDen := tDen * baseDen;
      FeeLeg(RoundHalfUp(fNum * PRICE_SCALE, fDen), "polymarket_us", SomeStr(tLbl))
    else
      var tNum := PolyGlobalThetaNum(marketCat);
      var tDen := PolyGlobalThetaDen(marketCat);
      var tLbl := PolyGlobalThetaLabel(marketCat);
      var fNum := tNum * cu * pu * (PRICE_SCALE - pu);
      var fDen := tDen * baseDen;
      FeeLeg(((fNum * 100000) / fDen) * 10, "polymarket_global", SomeStr(tLbl))
  else if venue == "cme_event" then
    FeeLeg(RoundHalfUp(cu * 50, CONTRACT_SCALE) * 10000, "cme_event_legacy", NoStr)
  else if venue == "robinhood" then
    FeeLeg(RoundHalfUp(cu * 10, CONTRACT_SCALE) * 10000, "robinhood_legacy", NoStr)
  else if venue == "sx_bet" then
    var pClamped := RatMax(Rat(1, 1000), RatMin(Rat(999, 1000), priceRatio));
    var cents := RoundHalfUp(2 * cu * pClamped.num, CONTRACT_SCALE * pClamped.den);
    FeeLeg(cents * 10000, "sx_bet_legacy", NoStr)
  else
    FeeLeg(0, "not_modelled", NoStr)
}

method TwinCompute(
  rVenueA: RawStr,
  rVenueB: RawStr,
  rPayout: RawNum,
  rStake: RawNum,
  rYesPriceA: RawNum,
  rNoPriceB: RawNum,
  rFeeRegime: RawStr,
  rMarketCat: RawStr,
  rAsOf: RawStr
) returns (o: Out)
  ensures o.venue_a == VenueOr(rVenueA, "polymarket")
  ensures o.venue_b == VenueOr(rVenueB, "kalshi")
  ensures var po := RatMax(Rat(1, 100), SafeNum(rPayout, Rat(1, 1))); o.payout_e6 == RoundScale(po, 1000000)
  ensures var st := RatMax(Rat(1, 1), SafeNum(rStake, Rat(1000, 1))); o.stake_total_e2 == RoundScale(st, 100)
  ensures var po := RatMax(Rat(1, 100), SafeNum(rPayout, Rat(1, 1))); var yp := RatMin(RatMul(po, Rat(9999, 10000)), RatMax(RatMul(po, Rat(1, 10000)), SafeNum(rYesPriceA, Rat(45, 100)))); o.yes_price_a_e6 == RoundScale(yp, 1000000)
  ensures var po := RatMax(Rat(1, 100), SafeNum(rPayout, Rat(1, 1))); var np := RatMin(RatMul(po, Rat(9999, 10000)), RatMax(RatMul(po, Rat(1, 10000)), SafeNum(rNoPriceB, Rat(50, 100)))); o.no_price_b_e6 == RoundScale(np, 1000000)
  ensures var po := RatMax(Rat(1, 100), SafeNum(rPayout, Rat(1, 1))); var yp := RatMin(RatMul(po, Rat(9999, 10000)), RatMax(RatMul(po, Rat(1, 10000)), SafeNum(rYesPriceA, Rat(45, 100)))); var np := RatMin(RatMul(po, Rat(9999, 10000)), RatMax(RatMul(po, Rat(1, 10000)), SafeNum(rNoPriceB, Rat(50, 100)))); var gs := RatSub(po, RatAdd(yp, np)); o.gross_spread_e6 == RoundScale(gs, 1000000)
  ensures var po := RatMax(Rat(1, 100), SafeNum(rPayout, Rat(1, 1))); var yp := RatMin(RatMul(po, Rat(9999, 10000)), RatMax(RatMul(po, Rat(1, 10000)), SafeNum(rYesPriceA, Rat(45, 100)))); var np := RatMin(RatMul(po, Rat(9999, 10000)), RatMax(RatMul(po, Rat(1, 10000)), SafeNum(rNoPriceB, Rat(50, 100)))); var gs := RatSub(po, RatAdd(yp, np)); o.arb_exists == (gs.num > 0)
  ensures var po := RatMax(Rat(1, 100), SafeNum(rPayout, Rat(1, 1))); var yp := RatMin(RatMul(po, Rat(9999, 10000)), RatMax(RatMul(po, Rat(1, 10000)), SafeNum(rYesPriceA, Rat(45, 100)))); var np := RatMin(RatMul(po, Rat(9999, 10000)), RatMax(RatMul(po, Rat(1, 10000)), SafeNum(rNoPriceB, Rat(50, 100)))); var gs := RatSub(po, RatAdd(yp, np)); o.gross_spread_pct_e4 == RoundScale(RatDiv(gs, po), 1000000)
  ensures var po := RatMax(Rat(1, 100), SafeNum(rPayout, Rat(1, 1))); var st := RatMax(Rat(1, 1), SafeNum(rStake, Rat(1000, 1))); var yp := RatMin(RatMul(po, Rat(9999, 10000)), RatMax(RatMul(po, Rat(1, 10000)), SafeNum(rYesPriceA, Rat(45, 100)))); var np := RatMin(RatMul(po, Rat(9999, 10000)), RatMax(RatMul(po, Rat(1, 10000)), SafeNum(rNoPriceB, Rat(50, 100)))); var k := RatDiv(st, RatAdd(yp, np)); o.k_contracts_e4 == RoundScale(k, 10000)
  ensures var po := RatMax(Rat(1, 100), SafeNum(rPayout, Rat(1, 1))); var st := RatMax(Rat(1, 1), SafeNum(rStake, Rat(1000, 1))); var yp := RatMin(RatMul(po, Rat(9999, 10000)), RatMax(RatMul(po, Rat(1, 10000)), SafeNum(rYesPriceA, Rat(45, 100)))); var np := RatMin(RatMul(po, Rat(9999, 10000)), RatMax(RatMul(po, Rat(1, 10000)), SafeNum(rNoPriceB, Rat(50, 100)))); var cost := RatAdd(yp, np); o.capital_deployed_e2 == RoundScale(RatMul(RatDiv(st, cost), cost), 100)
  ensures var po := RatMax(Rat(1, 100), SafeNum(rPayout, Rat(1, 1))); var st := RatMax(Rat(1, 1), SafeNum(rStake, Rat(1000, 1))); var yp := RatMin(RatMul(po, Rat(9999, 10000)), RatMax(RatMul(po, Rat(1, 10000)), SafeNum(rYesPriceA, Rat(45, 100)))); var np := RatMin(RatMul(po, Rat(9999, 10000)), RatMax(RatMul(po, Rat(1, 10000)), SafeNum(rNoPriceB, Rat(50, 100)))); var cost := RatAdd(yp, np); o.gross_profit_e2 == RoundScale(RatMul(RatDiv(st, cost), RatSub(po, cost)), 100)
  ensures var po := RatMax(Rat(1, 100), SafeNum(rPayout, Rat(1, 1))); var st := RatMax(Rat(1, 1), SafeNum(rStake, Rat(1000, 1))); var yp := RatMin(RatMul(po, Rat(9999, 10000)), RatMax(RatMul(po, Rat(1, 10000)), SafeNum(rYesPriceA, Rat(45, 100)))); var np := RatMin(RatMul(po, Rat(9999, 10000)), RatMax(RatMul(po, Rat(1, 10000)), SafeNum(rNoPriceB, Rat(50, 100)))); var cu0 := RoundScale(RatDiv(st, RatAdd(yp, np)), CONTRACT_SCALE); var cu := if cu0 < 0 then 0 else cu0; var la := VenueFee(o.venue_a, cu, RatDiv(yp, po), ResolveFeeRegime(rFeeRegime), ResolveCategory(rMarketCat), ResolveAsOf(rAsOf)); o.fee_a_e6 == la.micro && o.fee_regime_a == la.regime && o.fee_theta_a == la.theta
  ensures var po := RatMax(Rat(1, 100), SafeNum(rPayout, Rat(1, 1))); var st := RatMax(Rat(1, 1), SafeNum(rStake, Rat(1000, 1))); var yp := RatMin(RatMul(po, Rat(9999, 10000)), RatMax(RatMul(po, Rat(1, 10000)), SafeNum(rYesPriceA, Rat(45, 100)))); var np := RatMin(RatMul(po, Rat(9999, 10000)), RatMax(RatMul(po, Rat(1, 10000)), SafeNum(rNoPriceB, Rat(50, 100)))); var cu0 := RoundScale(RatDiv(st, RatAdd(yp, np)), CONTRACT_SCALE); var cu := if cu0 < 0 then 0 else cu0; var lb := VenueFee(o.venue_b, cu, RatDiv(np, po), ResolveFeeRegime(rFeeRegime), ResolveCategory(rMarketCat), ResolveAsOf(rAsOf)); o.fee_b_e6 == lb.micro && o.fee_regime_b == lb.regime && o.fee_theta_b == lb.theta
  ensures o.total_fees_e6 == o.fee_a_e6 + o.fee_b_e6
  ensures o.net_profit_e2 == RoundHalfUp(o.gross_profit_e2 * 10000 - o.total_fees_e6, 10000)
  ensures o.net_edge_pct_e4 == (if o.capital_deployed_e2 > 0 then RoundHalfUp(o.net_profit_e2 * 1000000, o.capital_deployed_e2) else 0)
  ensures var po := RatMax(Rat(1, 100), SafeNum(rPayout, Rat(1, 1))); var st := RatMax(Rat(1, 1), SafeNum(rStake, Rat(1000, 1))); var yp := RatMin(RatMul(po, Rat(9999, 10000)), RatMax(RatMul(po, Rat(1, 10000)), SafeNum(rYesPriceA, Rat(45, 100)))); var np := RatMin(RatMul(po, Rat(9999, 10000)), RatMax(RatMul(po, Rat(1, 10000)), SafeNum(rNoPriceB, Rat(50, 100)))); var k := RatDiv(st, RatAdd(yp, np)); o.min_spread_to_break_even_e4 == (if k.num > 0 then RoundScale(RatDiv(Rat(o.total_fees_e6, 1000000), k), 10000) else 0)
  ensures var po := RatMax(Rat(1, 100), SafeNum(rPayout, Rat(1, 1))); var yp := RatMin(RatMul(po, Rat(9999, 10000)), RatMax(RatMul(po, Rat(1, 10000)), SafeNum(rYesPriceA, Rat(45, 100)))); o.implied_prob_yes_a_e4 == RoundScale(RatDiv(yp, po), 10000)
  ensures var po := RatMax(Rat(1, 100), SafeNum(rPayout, Rat(1, 1))); var np := RatMin(RatMul(po, Rat(9999, 10000)), RatMax(RatMul(po, Rat(1, 10000)), SafeNum(rNoPriceB, Rat(50, 100)))); o.implied_prob_yes_b_e4 == 10000 - RoundScale(RatDiv(np, po), 10000)
  ensures o.consensus_gap_e4 == AbsI(o.implied_prob_yes_a_e4 - o.implied_prob_yes_b_e4)
  ensures o.fee_market_category == (if (o.venue_a == "polymarket" || o.venue_b == "polymarket") && ResolveFeeRegime(rFeeRegime) == "polymarket_global" then SomeStr(ResolveCategory(rMarketCat)) else NoStr)
  ensures o.fee_as_of == (if (o.venue_a == "polymarket" || o.venue_b == "polymarket") && ResolveFeeRegime(rFeeRegime) == "polymarket_us" then SomeStr(ResolveAsOf(rAsOf)) else NoStr)
  ensures o.disclaimer == DISCLAIMER
{
  var venueA := VenueOr(rVenueA, "polymarket");
  var venueB := VenueOr(rVenueB, "kalshi");
  var payout := RatMax(Rat(1, 100), SafeNum(rPayout, Rat(1, 1)));
  var stake := RatMax(Rat(1, 1), SafeNum(rStake, Rat(1000, 1)));
  var yesPriceA := RatMin(RatMul(payout, Rat(9999, 10000)), RatMax(RatMul(payout, Rat(1, 10000)), SafeNum(rYesPriceA, Rat(45, 100))));
  var noPriceB := RatMin(RatMul(payout, Rat(9999, 10000)), RatMax(RatMul(payout, Rat(1, 10000)), SafeNum(rNoPriceB, Rat(50, 100))));

  var cost := RatAdd(yesPriceA, noPriceB);
  var grossSpread := RatSub(payout, cost);
  var arbExists := grossSpread.num > 0;
  var kContracts := RatDiv(stake, cost);
  var capDeployedE2 := RoundScale(RatMul(kContracts, cost), 100);
  var grossProfitE2 := RoundScale(RatMul(kContracts, grossSpread), 100);

  var feeRegime := ResolveFeeRegime(rFeeRegime);
  var marketCat := ResolveCategory(rMarketCat);
  var asOf := ResolveAsOf(rAsOf);

  var cuRaw := RoundScale(kContracts, CONTRACT_SCALE);
  var cu := if cuRaw < 0 then 0 else cuRaw;
  var ratioA := RatDiv(yesPriceA, payout);
  var ratioB := RatDiv(noPriceB, payout);
  var legA := VenueFee(venueA, cu, ratioA, feeRegime, marketCat, asOf);
  var legB := VenueFee(venueB, cu, ratioB, feeRegime, marketCat, asOf);
  var totalFeesE6 := legA.micro + legB.micro;

  var netProfitE2 := RoundHalfUp(grossProfitE2 * 10000 - totalFeesE6, 10000);
  var netEdgePctE4 := if capDeployedE2 > 0 then RoundHalfUp(netProfitE2 * 1000000, capDeployedE2) else 0;
  var minSpreadE4 := if kContracts.num > 0 then RoundScale(RatDiv(Rat(totalFeesE6, 1000000), kContracts), 10000) else 0;

  var probA := RoundScale(ratioA, 10000);
  var probBNo := RoundScale(ratioB, 10000);
  var probBYes := 10000 - probBNo;
  var gap := AbsI(probA - probBYes);

  var usesPoly := venueA == "polymarket" || venueB == "polymarket";
  var feeCat := if usesPoly && feeRegime == "polymarket_global" then SomeStr(marketCat) else NoStr;
  var feeAsOf := if usesPoly && feeRegime == "polymarket_us" then SomeStr(asOf) else NoStr;

  o := Out(
    venueA, venueB,
    RoundScale(yesPriceA, 1000000),
    RoundScale(noPriceB, 1000000),
    RoundScale(payout, 1000000),
    RoundScale(grossSpread, 1000000),
    RoundScale(RatDiv(grossSpread, payout), 1000000),
    arbExists,
    RoundScale(stake, 100),
    RoundScale(kContracts, 10000),
    capDeployedE2,
    grossProfitE2,
    legA.micro,
    legB.micro,
    totalFeesE6,
    legA.regime,
    legB.regime,
    legA.theta,
    legB.theta,
    feeCat,
    feeAsOf,
    netProfitE2,
    netEdgePctE4,
    minSpreadE4,
    probA,
    probBYes,
    gap,
    DISCLAIMER
  );
}

method TwinComputeFull(
  rVenueA: RawStr,
  rVenueB: RawStr,
  rPayout: RawNum,
  rStake: RawNum,
  rYesPriceA: RawNum,
  rNoPriceB: RawNum,
  rFeeRegime: RawStr,
  rMarketCat: RawStr,
  rAsOf: RawStr
) returns (o: Out)
{
  o := TwinCompute(rVenueA, rVenueB, rPayout, rStake, rYesPriceA, rNoPriceB, rFeeRegime, rMarketCat, rAsOf);
}

method AssertSpec(
  rVenueA: RawStr,
  rVenueB: RawStr,
  rPayout: RawNum,
  rStake: RawNum,
  rYesPriceA: RawNum,
  rNoPriceB: RawNum,
  rFeeRegime: RawStr,
  rMarketCat: RawStr,
  rAsOf: RawStr
)
{
  var o := TwinCompute(rVenueA, rVenueB, rPayout, rStake, rYesPriceA, rNoPriceB, rFeeRegime, rMarketCat, rAsOf);
  var po := RatMax(Rat(1, 100), SafeNum(rPayout, Rat(1, 1)));
  var st := RatMax(Rat(1, 1), SafeNum(rStake, Rat(1000, 1)));
  var yp := RatMin(RatMul(po, Rat(9999, 10000)), RatMax(RatMul(po, Rat(1, 10000)), SafeNum(rYesPriceA, Rat(45, 100))));
  var np := RatMin(RatMul(po, Rat(9999, 10000)), RatMax(RatMul(po, Rat(1, 10000)), SafeNum(rNoPriceB, Rat(50, 100))));
  var cost := RatAdd(yp, np);
  var gs := RatSub(po, cost);
  var k := RatDiv(st, cost);
  assert o.venue_a == VenueOr(rVenueA, "polymarket");
  assert o.venue_b == VenueOr(rVenueB, "kalshi");
  assert o.payout_e6 == RoundScale(po, 1000000);
  assert o.stake_total_e2 == RoundScale(st, 100);
  assert o.yes_price_a_e6 == RoundScale(yp, 1000000);
  assert o.no_price_b_e6 == RoundScale(np, 1000000);
  assert o.gross_spread_e6 == RoundScale(gs, 1000000);
  assert o.arb_exists == (gs.num > 0);
  assert o.gross_spread_pct_e4 == RoundScale(RatDiv(gs, po), 1000000);
  assert o.k_contracts_e4 == RoundScale(k, 10000);
  assert o.capital_deployed_e2 == RoundScale(RatMul(k, cost), 100);
  assert o.gross_profit_e2 == RoundScale(RatMul(k, gs), 100);
  assert o.total_fees_e6 == o.fee_a_e6 + o.fee_b_e6;
  assert o.net_profit_e2 == RoundHalfUp(o.gross_profit_e2 * 10000 - o.total_fees_e6, 10000);
  assert o.net_edge_pct_e4 == (if o.capital_deployed_e2 > 0 then RoundHalfUp(o.net_profit_e2 * 1000000, o.capital_deployed_e2) else 0);
  assert o.min_spread_to_break_even_e4 == (if k.num > 0 then RoundScale(RatDiv(Rat(o.total_fees_e6, 1000000), k), 10000) else 0);
  assert o.implied_prob_yes_a_e4 == RoundScale(RatDiv(yp, po), 10000);
  assert o.implied_prob_yes_b_e4 == 10000 - RoundScale(RatDiv(np, po), 10000);
  assert o.consensus_gap_e4 == AbsI(o.implied_prob_yes_a_e4 - o.implied_prob_yes_b_e4);
  assert o.disclaimer == DISCLAIMER;
}

lemma WitnessKalshiWholeK()
  ensures VenueFee("kalshi", 4000000, Rat(1, 2), "polymarket_global", "other", "2026-10-30") == FeeLeg(70000, "kalshi", SomeStr("0.07"))
  ensures VenueFee("kalshi", 4000000, Rat(1, 4), "polymarket_global", "other", "2026-10-30") == FeeLeg(60000, "kalshi", SomeStr("0.07"))
{
  reveal VenueFee(), RoundScale(), RoundHalfUp(), CeilDiv();
}

lemma WitnessPolymarketUsDateCut()
  ensures StrGe("2026-09-17", "2026-09-17")
  ensures !StrGe("2026-09-16", "2026-09-17")
  ensures StrGe("2026-07-01", "2026-07-01")
  ensures VenueFee("polymarket", 1052631579, Rat(45, 100), "polymarket_us", "other", "2026-09-17") == FeeLeg(18106579, "polymarket_us", SomeStr("0.0695"))
{
  reveal VenueFee(), RoundScale(), RoundHalfUp();
}
