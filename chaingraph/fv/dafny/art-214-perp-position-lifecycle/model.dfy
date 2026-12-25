// Target: art-214-perp-position-lifecycle
// Exact-rational twin. Selector strings are enums; timestamps are echoed
// verbatim as seq<char> and never parsed. All helpers are transparent and
// take INPUTS only, so every postcondition is a direct input-to-output pin.

datatype Venue = VHyperliquid | VDydx | VBinance | VOther
datatype Side = SLong | SShort
datatype FeeType = FMaker | FTaker
datatype Flag = LiquidationRisk | NegativePnl | HighLeverage | LongHolding | FundingDominates
datatype Out = Out(
  venue: Venue, side: Side, entry_price: real, exit_price: real,
  position_size: real, leverage: real, notional: real, initial_margin: real,
  maintenance_threshold: real, liq_price: real, open_ts: seq<char>, close_ts: seq<char>,
  open_fee_type: FeeType, close_fee_type: FeeType, open_fee: real, close_fee: real,
  total_fees: real, price_delta: real, realized_pnl_gross: real, realized_pnl_net: real,
  funding_rate_per_interval: real, n_intervals: int, total_funding_impact: real,
  total_net_pnl: real, margin_returned: real, margin_return_pct: real,
  mmr_pct: real, flags: seq<Flag>)

opaque function Round6(v: real): real { ((v * 1000000.0 + 0.5).Floor as real) / 1000000.0 }
opaque function Round4(v: real): real { ((v * 10000.0 + 0.5).Floor as real) / 10000.0 }
opaque function Round2(v: real): real { ((v * 100.0 + 0.5).Floor as real) / 100.0 }
function AbsR(v: real): real { if v < 0.0 then -v else v }
function Max0(v: real): real { if v > 0.0 then v else 0.0 }
function SideSign(side: Side): real { if side == SLong then 1.0 else -1.0 }

function FeeRate(ft: FeeType, makerPct: real, takerPct: real): real
{
  if ft == FMaker then makerPct / 100.0 else takerPct / 100.0
}
opaque function NotionalOf(entry: real, size: real): real { Round6(entry * size) }
opaque function MarginOf(entry: real, size: real, leverage: real): real
  requires leverage > 0.0
{ Round6(NotionalOf(entry, size) / leverage) }
opaque function MaintOf(entry: real, size: real, mmr: real): real { Round6(NotionalOf(entry, size) * mmr) }
opaque function LiqPrice(side: Side, entry: real, leverage: real, mmr: real): real
  requires leverage > 0.0
{
  if side == SLong then Round6(entry * (1.0 - 1.0 / leverage + mmr))
  else Round6(entry * (1.0 + 1.0 / leverage - mmr))
}
opaque function OpenFeeOf(entry: real, size: real, oft: FeeType, makerPct: real, takerPct: real): real
{ Round2(NotionalOf(entry, size) * FeeRate(oft, makerPct, takerPct)) }
opaque function CloseFeeOf(exit: real, size: real, cft: FeeType, makerPct: real, takerPct: real): real
{ Round2(Round6(exit * size) * FeeRate(cft, makerPct, takerPct)) }
opaque function FeesOf(entry: real, exit: real, size: real, oft: FeeType, cft: FeeType, makerPct: real, takerPct: real): real
{ Round2(OpenFeeOf(entry, size, oft, makerPct, takerPct) + CloseFeeOf(exit, size, cft, makerPct, takerPct)) }
opaque function DeltaOf(exit: real, entry: real): real { Round6(exit - entry) }
opaque function GrossOf(side: Side, exit: real, entry: real, size: real): real
{ Round6(SideSign(side) * DeltaOf(exit, entry) * size) }
function FundingSign(side: Side, rate: real): real
{ if (side == SLong && rate >= 0.0) || (side == SShort && rate < 0.0) then 1.0 else -1.0 }
opaque function ImpactOf(side: Side, fr: real, entry: real, size: real, ni: int): real
{ Round2(FundingSign(side, fr) * Round6(NotionalOf(entry, size) * AbsR(fr)) * (ni as real)) }
opaque function NetPreOf(side: Side, exit: real, entry: real, size: real,
                  oft: FeeType, cft: FeeType, makerPct: real, takerPct: real): real
{ Round2(GrossOf(side, exit, entry, size) - FeesOf(entry, exit, size, oft, cft, makerPct, takerPct)) }
opaque function NetOf(side: Side, exit: real, entry: real, size: real,
               oft: FeeType, cft: FeeType, makerPct: real, takerPct: real,
               fr: real, ni: int): real
{ Round2(NetPreOf(side, exit, entry, size, oft, cft, makerPct, takerPct) - ImpactOf(side, fr, entry, size, ni)) }
opaque function ReturnedOf(entry: real, size: real, leverage: real, side: Side, exit: real,
                    oft: FeeType, cft: FeeType, makerPct: real, takerPct: real,
                    fr: real, ni: int): real
  requires leverage > 0.0
{ Round2(Max0(MarginOf(entry, size, leverage) + NetOf(side, exit, entry, size, oft, cft, makerPct, takerPct, fr, ni))) }
opaque function RetPctOf(entry: real, size: real, leverage: real, side: Side, exit: real,
                  oft: FeeType, cft: FeeType, makerPct: real, takerPct: real,
                  fr: real, ni: int): real
  requires leverage > 0.0
{
  var m := MarginOf(entry, size, leverage);
  if m > 0.0 then Round4(NetOf(side, exit, entry, size, oft, cft, makerPct, takerPct, fr, ni) / m * 100.0) else 0.0
}
function WouldLiquidate(side: Side, mid: real, liq: real): bool
{ if side == SLong then mid <= liq else mid >= liq }
opaque function FlagsOf(side: Side, entry: real, exit: real, liq: real, gross: real,
                 net: real, leverage: real, ni: int, impact: real): seq<Flag>
{
  (if WouldLiquidate(side, (entry + exit) / 2.0, liq) then [LiquidationRisk] else []) +
  (if net < 0.0 then [NegativePnl] else []) +
  (if leverage > 10.0 then [HighLeverage] else []) +
  (if ni > 720 then [LongHolding] else []) +
  (if impact > AbsR(gross) * 0.5 && AbsR(gross) > 0.0 then [FundingDominates] else [])
}

method TwinCompute(
  venue: Venue, side: Side, entry: real, exit: real, size: real, leverage: real,
  mmr: real, takerPct: real, makerPct: real, openFeeType: FeeType, closeFeeType: FeeType,
  fundingRate: real, nIntervals: int, openTs: seq<char>, closeTs: seq<char>
) returns (o: Out)
  requires leverage > 0.0
  ensures o.venue == venue && o.side == side && o.open_fee_type == openFeeType && o.close_fee_type == closeFeeType && o.open_ts == openTs && o.close_ts == closeTs // R1
  ensures o.entry_price == Round6(entry) && o.exit_price == Round6(exit) && o.position_size == Round6(size) // R1
  ensures o.leverage == Round4(leverage) // R1
  ensures o.funding_rate_per_interval == Round6(fundingRate) && o.n_intervals == nIntervals // R1
  ensures o.notional == NotionalOf(entry, size) // R2
  ensures o.initial_margin == MarginOf(entry, size, leverage) // R2
  ensures o.maintenance_threshold == MaintOf(entry, size, mmr) // R2
  ensures o.mmr_pct == Round4(mmr * 100.0) // R2
  ensures o.liq_price == LiqPrice(side, entry, leverage, mmr) // R3
  ensures o.open_fee == OpenFeeOf(entry, size, openFeeType, makerPct, takerPct) // R4
  ensures o.close_fee == CloseFeeOf(exit, size, closeFeeType, makerPct, takerPct) // R4
  ensures o.total_fees == FeesOf(entry, exit, size, openFeeType, closeFeeType, makerPct, takerPct) // R4
  ensures o.price_delta == DeltaOf(exit, entry) // R5
  ensures o.realized_pnl_gross == GrossOf(side, exit, entry, size) // R5
  ensures o.realized_pnl_net == NetPreOf(side, exit, entry, size, openFeeType, closeFeeType, makerPct, takerPct) // R5
  ensures o.total_funding_impact == ImpactOf(side, fundingRate, entry, size, nIntervals) // R6
  ensures o.total_net_pnl == NetOf(side, exit, entry, size, openFeeType, closeFeeType, makerPct, takerPct, fundingRate, nIntervals) // R7
  ensures o.margin_returned == ReturnedOf(entry, size, leverage, side, exit, openFeeType, closeFeeType, makerPct, takerPct, fundingRate, nIntervals) // R7
  ensures o.margin_return_pct == RetPctOf(entry, size, leverage, side, exit, openFeeType, closeFeeType, makerPct, takerPct, fundingRate, nIntervals) // R7
  ensures o.flags == FlagsOf(side, entry, exit, LiqPrice(side, entry, leverage, mmr), GrossOf(side, exit, entry, size), NetOf(side, exit, entry, size, openFeeType, closeFeeType, makerPct, takerPct, fundingRate, nIntervals), leverage, nIntervals, ImpactOf(side, fundingRate, entry, size, nIntervals)) // R8
{
  var nt := NotionalOf(entry, size);
  var im := MarginOf(entry, size, leverage);
  var mt := MaintOf(entry, size, mmr);
  var lp := LiqPrice(side, entry, leverage, mmr);
  var of := OpenFeeOf(entry, size, openFeeType, makerPct, takerPct);
  var cf := CloseFeeOf(exit, size, closeFeeType, makerPct, takerPct);
  var tf := FeesOf(entry, exit, size, openFeeType, closeFeeType, makerPct, takerPct);
  var dl := DeltaOf(exit, entry);
  var gp := GrossOf(side, exit, entry, size);
  var np := NetPreOf(side, exit, entry, size, openFeeType, closeFeeType, makerPct, takerPct);
  var fi := ImpactOf(side, fundingRate, entry, size, nIntervals);
  var tn := NetOf(side, exit, entry, size, openFeeType, closeFeeType, makerPct, takerPct, fundingRate, nIntervals);
  var mr := ReturnedOf(entry, size, leverage, side, exit, openFeeType, closeFeeType, makerPct, takerPct, fundingRate, nIntervals);
  var rp := RetPctOf(entry, size, leverage, side, exit, openFeeType, closeFeeType, makerPct, takerPct, fundingRate, nIntervals);
  var mp := Round4(mmr * 100.0);
  var fl := FlagsOf(side, entry, exit, lp, gp, tn, leverage, nIntervals, fi);
  o := Out(venue, side, Round6(entry), Round6(exit), Round6(size), Round4(leverage), nt, im, mt, lp, openTs, closeTs, openFeeType, closeFeeType, of, cf, tf, dl, gp, np, Round6(fundingRate), nIntervals, fi, tn, mr, rp, mp, fl);
}

// Concrete-argument consumer: ground terms decide quickly, so a weakened
// TwinCompute clause is reported as a failed assertion instead of a timeout.
method TwinPostconditionConsumer()
{
  var o := TwinCompute(VBinance, SLong, 100.0, 105.0, 1.0, 10.0, 0.005, 0.04, 0.02, FTaker, FMaker, 0.0001, 720, [], []);
  assert o.venue == VBinance && o.side == SLong && o.open_fee_type == FTaker && o.close_fee_type == FMaker && o.open_ts == [] && o.close_ts == [];
  assert o.entry_price == Round6(100.0) && o.exit_price == Round6(105.0) && o.position_size == Round6(1.0) && o.leverage == Round4(10.0);
  assert o.funding_rate_per_interval == Round6(0.0001) && o.n_intervals == 720;
  assert o.notional == NotionalOf(100.0, 1.0) && o.initial_margin == MarginOf(100.0, 1.0, 10.0);
  assert o.maintenance_threshold == MaintOf(100.0, 1.0, 0.005) && o.mmr_pct == Round4(0.005 * 100.0);
  assert o.liq_price == LiqPrice(SLong, 100.0, 10.0, 0.005);
  assert o.open_fee == OpenFeeOf(100.0, 1.0, FTaker, 0.02, 0.04) && o.close_fee == CloseFeeOf(105.0, 1.0, FMaker, 0.02, 0.04) && o.total_fees == FeesOf(100.0, 105.0, 1.0, FTaker, FMaker, 0.02, 0.04);
  assert o.price_delta == DeltaOf(105.0, 100.0) && o.realized_pnl_gross == GrossOf(SLong, 105.0, 100.0, 1.0) && o.realized_pnl_net == NetPreOf(SLong, 105.0, 100.0, 1.0, FTaker, FMaker, 0.02, 0.04);
  assert o.total_funding_impact == ImpactOf(SLong, 0.0001, 100.0, 1.0, 720);
  assert o.total_net_pnl == NetOf(SLong, 105.0, 100.0, 1.0, FTaker, FMaker, 0.02, 0.04, 0.0001, 720) && o.margin_returned == ReturnedOf(100.0, 1.0, 10.0, SLong, 105.0, FTaker, FMaker, 0.02, 0.04, 0.0001, 720) && o.margin_return_pct == RetPctOf(100.0, 1.0, 10.0, SLong, 105.0, FTaker, FMaker, 0.02, 0.04, 0.0001, 720);
  assert o.flags == FlagsOf(SLong, 100.0, 105.0, LiqPrice(SLong, 100.0, 10.0, 0.005), GrossOf(SLong, 105.0, 100.0, 1.0), NetOf(SLong, 105.0, 100.0, 1.0, FTaker, FMaker, 0.02, 0.04, 0.0001, 720), 10.0, 720, ImpactOf(SLong, 0.0001, 100.0, 1.0, 720));
}

// Additive raw-input repair for art-214, part 462. Everything below is new.
// The driver converts JSON values to Dafny values only. The venue lookup,
// the mmr override test, the numeric clamps, the interval rounding and the
// timestamp fallbacks all happen in these transparent Dafny declarations.

function MaxR(a: real, b: real): real { if a > b then a else b }
function MinR(a: real, b: real): real { if a < b then a else b }

lemma MaxRGe(a: real, b: real)
  ensures MaxR(a, b) >= a && MaxR(a, b) >= b
{
}

lemma MinRGe(a: real, b: real, c: real)
  requires a >= c && b >= c
  ensures MinR(a, b) >= c
{
}

function IsWs(c: char): bool
{
  c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == (12 as char) || c == (11 as char)
}
opaque function TrimWs(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else if IsWs(s[0]) then TrimWs(s[1..])
  else if IsWs(s[|s| - 1]) then TrimWs(s[..|s| - 1])
  else s
}
function IsDigit(c: char): bool { '0' <= c <= '9' }
function IsHexDigit(c: char): bool { '0' <= c <= '9' || 'a' <= c <= 'f' || 'A' <= c <= 'F' }

function DigitsOnly(t: seq<char>, i: int): bool
  requires 0 <= i <= |t|
  decreases |t| - i
{
  if i == |t| then true else if IsDigit(t[i]) then DigitsOnly(t, i + 1) else false
}
function HexOnly(t: seq<char>, i: int): bool
  requires 0 <= i <= |t|
  decreases |t| - i
{
  if i == |t| then true else if IsHexDigit(t[i]) then HexOnly(t, i + 1) else false
}
function FindChar(t: seq<char>, ch: char, i: int): int
  requires 0 <= i <= |t|
  decreases |t| - i
  ensures 0 <= FindChar(t, ch, i) < |t| || FindChar(t, ch, i) == -1
{
  if i == |t| then -1 else if t[i] == ch then i else FindChar(t, ch, i + 1)
}
function ExpFinite(ex: seq<char>): bool
{
  var body := if |ex| > 0 && (ex[0] == '+' || ex[0] == '-') then ex[1..] else ex;
  |body| > 0 && DigitsOnly(body, 0)
}
function DecimalFinite(t: seq<char>): bool
{
  var body := if |t| > 0 && (t[0] == '+' || t[0] == '-') then t[1..] else t;
  var e := FindChar(body, 'e', 0);
  var eUp := FindChar(body, 'E', 0);
  var mark := if e < 0 then eUp else if eUp < 0 then e else if e < eUp then e else eUp;
  var mant := if mark < 0 then body else body[..mark];
  var dot := FindChar(mant, '.', 0);
  var ip := if dot < 0 then mant else mant[..dot];
  var fp: seq<char> := if dot < 0 then [] else mant[dot + 1..];
  var expOk := if mark < 0 then true else mark + 1 < |body| && ExpFinite(body[mark + 1..]);
  |ip| > 0 && DigitsOnly(ip, 0) &&
  (dot < 0 || (|fp| > 0 && DigitsOnly(fp, 0))) && expOk
}
function HexFinite(t: seq<char>): bool
{
  |t| >= 2 && t[0] == '0' && (t[1] == 'x' || t[1] == 'X') && |t| > 2 && HexOnly(t, 2)
}
opaque function FiniteNumText(s: seq<char>): bool
{
  var t := TrimWs(s);
  |t| > 0 && (DecimalFinite(t) || HexFinite(t))
}

function VenueOf(t: seq<char>): Venue
{
  if |t| == 0 then VHyperliquid
  else if t == "hyperliquid" then VHyperliquid
  else if t == "dydx_v4" then VDydx
  else if t == "binance" then VBinance
  else VOther
}
function SideOf(t: seq<char>): Side { if t == "short" then SShort else SLong }
function FeeOf(t: seq<char>): FeeType { if t == "maker" then FMaker else FTaker }
function TsOf(t: seq<char>, def: seq<char>): seq<char> { if |t| == 0 then def else t }

function VenueLev(l: real): real { MaxR(1.0, l) }
function VenueMMR(v: Venue, l: real): real
{
  if v == VHyperliquid then 1.0 / (2.0 * MinR(40.0, VenueLev(l)))
  else if v == VDydx then 0.03
  else if v == VBinance then 0.005
  else 0.025
}
function MmrOverride(pct: real): real { MaxR(0.0001, pct / 100.0) }
opaque function MmrOf(v: Venue, l: real, pct: real, pctText: seq<char>): real
{
  if FiniteNumText(pctText) then MmrOverride(pct) else VenueMMR(v, l)
}

function RawEntry(v: real): real { MaxR(0.01, v) }
function RawExit(v: real): real { MaxR(0.01, v) }
function RawSize(v: real): real { MaxR(0.000001, v) }
function RawLeverage(v: real): real { MinR(500.0, MaxR(1.0, v)) }
function RawTaker(v: real): real { MaxR(0.0, v) }
function Round0I(v: real): int { (v + 0.5).Floor }
function RawIntervals(v: real): int
{
  var r := Round0I(v);
  if r < 0 then 0 else r
}
opaque function RawMmr(vt: seq<char>, lr: real, pct: real, pt: seq<char>): real
{ MmrOf(VenueOf(vt), RawLeverage(lr), pct, pt) }

lemma RawLeveragePositive(v: real)
  ensures RawLeverage(v) > 0.0
{
  MaxRGe(1.0, v);
  MinRGe(500.0, MaxR(1.0, v), 1.0);
}

method TwinComputeRaw(
  venueText: seq<char>, sideText: seq<char>,
  entryRaw: real, exitRaw: real, sizeRaw: real, leverageRaw: real,
  mmrPct: real, mmrPctText: seq<char>,
  takerRaw: real, makerRaw: real,
  openFeeText: seq<char>, closeFeeText: seq<char>,
  fundingRaw: real, intervalsRaw: real,
  openTs: seq<char>, closeTs: seq<char>
) returns (o: Out)
  // SPEC R1
  ensures o.venue == VenueOf(venueText) && o.side == SideOf(sideText) && o.open_fee_type == FeeOf(openFeeText) && o.close_fee_type == FeeOf(closeFeeText) && o.open_ts == TsOf(openTs, "2026-07-01T00:00:00Z") && o.close_ts == TsOf(closeTs, "2026-07-02T00:00:00Z")
  // SPEC R1
  ensures o.entry_price == Round6(RawEntry(entryRaw)) && o.exit_price == Round6(RawExit(exitRaw)) && o.position_size == Round6(RawSize(sizeRaw))
  // SPEC R1
  ensures o.leverage == Round4(RawLeverage(leverageRaw))
  // SPEC R1
  ensures o.funding_rate_per_interval == Round6(fundingRaw) && o.n_intervals == RawIntervals(intervalsRaw)
  // SPEC R2
  ensures o.notional == NotionalOf(RawEntry(entryRaw), RawSize(sizeRaw))
  // SPEC R2
  ensures o.initial_margin == MarginOf(RawEntry(entryRaw), RawSize(sizeRaw), RawLeverage(leverageRaw))
  // SPEC R2
  ensures o.maintenance_threshold == MaintOf(RawEntry(entryRaw), RawSize(sizeRaw), RawMmr(venueText, leverageRaw, mmrPct, mmrPctText))
  // SPEC R2
  ensures o.mmr_pct == Round4(RawMmr(venueText, leverageRaw, mmrPct, mmrPctText) * 100.0)
  // SPEC R3
  ensures o.liq_price == LiqPrice(SideOf(sideText), RawEntry(entryRaw), RawLeverage(leverageRaw), RawMmr(venueText, leverageRaw, mmrPct, mmrPctText))
  // SPEC R4
  ensures o.open_fee == OpenFeeOf(RawEntry(entryRaw), RawSize(sizeRaw), FeeOf(openFeeText), makerRaw, RawTaker(takerRaw))
  // SPEC R4
  ensures o.close_fee == CloseFeeOf(RawExit(exitRaw), RawSize(sizeRaw), FeeOf(closeFeeText), makerRaw, RawTaker(takerRaw))
  // SPEC R4
  ensures o.total_fees == FeesOf(RawEntry(entryRaw), RawExit(exitRaw), RawSize(sizeRaw), FeeOf(openFeeText), FeeOf(closeFeeText), makerRaw, RawTaker(takerRaw))
  // SPEC R5
  ensures o.price_delta == DeltaOf(RawExit(exitRaw), RawEntry(entryRaw))
  // SPEC R5
  ensures o.realized_pnl_gross == GrossOf(SideOf(sideText), RawExit(exitRaw), RawEntry(entryRaw), RawSize(sizeRaw))
  // SPEC R5
  ensures o.realized_pnl_net == NetPreOf(SideOf(sideText), RawExit(exitRaw), RawEntry(entryRaw), RawSize(sizeRaw), FeeOf(openFeeText), FeeOf(closeFeeText), makerRaw, RawTaker(takerRaw))
  // SPEC R6
  ensures o.total_funding_impact == ImpactOf(SideOf(sideText), fundingRaw, RawEntry(entryRaw), RawSize(sizeRaw), RawIntervals(intervalsRaw))
  // SPEC R7
  ensures o.total_net_pnl == NetOf(SideOf(sideText), RawExit(exitRaw), RawEntry(entryRaw), RawSize(sizeRaw), FeeOf(openFeeText), FeeOf(closeFeeText), makerRaw, RawTaker(takerRaw), fundingRaw, RawIntervals(intervalsRaw))
  // SPEC R7
  ensures o.margin_returned == ReturnedOf(RawEntry(entryRaw), RawSize(sizeRaw), RawLeverage(leverageRaw), SideOf(sideText), RawExit(exitRaw), FeeOf(openFeeText), FeeOf(closeFeeText), makerRaw, RawTaker(takerRaw), fundingRaw, RawIntervals(intervalsRaw))
  // SPEC R7
  ensures o.margin_return_pct == RetPctOf(RawEntry(entryRaw), RawSize(sizeRaw), RawLeverage(leverageRaw), SideOf(sideText), RawExit(exitRaw), FeeOf(openFeeText), FeeOf(closeFeeText), makerRaw, RawTaker(takerRaw), fundingRaw, RawIntervals(intervalsRaw))
  // SPEC R8
  ensures o.flags == FlagsOf(SideOf(sideText), RawEntry(entryRaw), RawExit(exitRaw), LiqPrice(SideOf(sideText), RawEntry(entryRaw), RawLeverage(leverageRaw), RawMmr(venueText, leverageRaw, mmrPct, mmrPctText)), GrossOf(SideOf(sideText), RawExit(exitRaw), RawEntry(entryRaw), RawSize(sizeRaw)), NetOf(SideOf(sideText), RawExit(exitRaw), RawEntry(entryRaw), RawSize(sizeRaw), FeeOf(openFeeText), FeeOf(closeFeeText), makerRaw, RawTaker(takerRaw), fundingRaw, RawIntervals(intervalsRaw)), RawLeverage(leverageRaw), RawIntervals(intervalsRaw), ImpactOf(SideOf(sideText), fundingRaw, RawEntry(entryRaw), RawSize(sizeRaw), RawIntervals(intervalsRaw)))
{
  RawLeveragePositive(leverageRaw);
  var v := VenueOf(venueText);
  var s := SideOf(sideText);
  var e := RawEntry(entryRaw);
  var x := RawExit(exitRaw);
  var z := RawSize(sizeRaw);
  var l := RawLeverage(leverageRaw);
  var m := RawMmr(venueText, leverageRaw, mmrPct, mmrPctText);
  var tp := RawTaker(takerRaw);
  var oft := FeeOf(openFeeText);
  var cft := FeeOf(closeFeeText);
  var ni := RawIntervals(intervalsRaw);
  var ot := TsOf(openTs, "2026-07-01T00:00:00Z");
  var ct := TsOf(closeTs, "2026-07-02T00:00:00Z");
  o := TwinCompute(v, s, e, x, z, l, m, tp, makerRaw, oft, cft, fundingRaw, ni, ot, ct);
}

method TwinRawPostconditionConsumer(
  venueText: seq<char>, sideText: seq<char>,
  entryRaw: real, exitRaw: real, sizeRaw: real, leverageRaw: real,
  mmrPct: real, mmrPctText: seq<char>,
  takerRaw: real, makerRaw: real,
  openFeeText: seq<char>, closeFeeText: seq<char>,
  fundingRaw: real, intervalsRaw: real,
  openTs: seq<char>, closeTs: seq<char>
)
{
  RawLeveragePositive(leverageRaw);
  var o := TwinComputeRaw(venueText, sideText, entryRaw, exitRaw, sizeRaw, leverageRaw, mmrPct, mmrPctText, takerRaw, makerRaw, openFeeText, closeFeeText, fundingRaw, intervalsRaw, openTs, closeTs);
  assert o.venue == VenueOf(venueText) && o.side == SideOf(sideText) && o.open_fee_type == FeeOf(openFeeText) && o.close_fee_type == FeeOf(closeFeeText) && o.open_ts == TsOf(openTs, "2026-07-01T00:00:00Z") && o.close_ts == TsOf(closeTs, "2026-07-02T00:00:00Z");
  assert o.entry_price == Round6(RawEntry(entryRaw)) && o.exit_price == Round6(RawExit(exitRaw)) && o.position_size == Round6(RawSize(sizeRaw));
  assert o.leverage == Round4(RawLeverage(leverageRaw));
  assert o.funding_rate_per_interval == Round6(fundingRaw) && o.n_intervals == RawIntervals(intervalsRaw);
  assert o.notional == NotionalOf(RawEntry(entryRaw), RawSize(sizeRaw));
  assert o.initial_margin == MarginOf(RawEntry(entryRaw), RawSize(sizeRaw), RawLeverage(leverageRaw));
  assert o.maintenance_threshold == MaintOf(RawEntry(entryRaw), RawSize(sizeRaw), RawMmr(venueText, leverageRaw, mmrPct, mmrPctText));
  assert o.mmr_pct == Round4(RawMmr(venueText, leverageRaw, mmrPct, mmrPctText) * 100.0);
  assert o.liq_price == LiqPrice(SideOf(sideText), RawEntry(entryRaw), RawLeverage(leverageRaw), RawMmr(venueText, leverageRaw, mmrPct, mmrPctText));
  assert o.open_fee == OpenFeeOf(RawEntry(entryRaw), RawSize(sizeRaw), FeeOf(openFeeText), makerRaw, RawTaker(takerRaw));
  assert o.close_fee == CloseFeeOf(RawExit(exitRaw), RawSize(sizeRaw), FeeOf(closeFeeText), makerRaw, RawTaker(takerRaw));
  assert o.total_fees == FeesOf(RawEntry(entryRaw), RawExit(exitRaw), RawSize(sizeRaw), FeeOf(openFeeText), FeeOf(closeFeeText), makerRaw, RawTaker(takerRaw));
  assert o.price_delta == DeltaOf(RawExit(exitRaw), RawEntry(entryRaw));
  assert o.realized_pnl_gross == GrossOf(SideOf(sideText), RawExit(exitRaw), RawEntry(entryRaw), RawSize(sizeRaw));
  assert o.realized_pnl_net == NetPreOf(SideOf(sideText), RawExit(exitRaw), RawEntry(entryRaw), RawSize(sizeRaw), FeeOf(openFeeText), FeeOf(closeFeeText), makerRaw, RawTaker(takerRaw));
  assert o.total_funding_impact == ImpactOf(SideOf(sideText), fundingRaw, RawEntry(entryRaw), RawSize(sizeRaw), RawIntervals(intervalsRaw));
  assert o.total_net_pnl == NetOf(SideOf(sideText), RawExit(exitRaw), RawEntry(entryRaw), RawSize(sizeRaw), FeeOf(openFeeText), FeeOf(closeFeeText), makerRaw, RawTaker(takerRaw), fundingRaw, RawIntervals(intervalsRaw));
  assert o.margin_returned == ReturnedOf(RawEntry(entryRaw), RawSize(sizeRaw), RawLeverage(leverageRaw), SideOf(sideText), RawExit(exitRaw), FeeOf(openFeeText), FeeOf(closeFeeText), makerRaw, RawTaker(takerRaw), fundingRaw, RawIntervals(intervalsRaw));
  assert o.margin_return_pct == RetPctOf(RawEntry(entryRaw), RawSize(sizeRaw), RawLeverage(leverageRaw), SideOf(sideText), RawExit(exitRaw), FeeOf(openFeeText), FeeOf(closeFeeText), makerRaw, RawTaker(takerRaw), fundingRaw, RawIntervals(intervalsRaw));
  assert o.flags == FlagsOf(SideOf(sideText), RawEntry(entryRaw), RawExit(exitRaw), LiqPrice(SideOf(sideText), RawEntry(entryRaw), RawLeverage(leverageRaw), RawMmr(venueText, leverageRaw, mmrPct, mmrPctText)), GrossOf(SideOf(sideText), RawExit(exitRaw), RawEntry(entryRaw), RawSize(sizeRaw)), NetOf(SideOf(sideText), RawExit(exitRaw), RawEntry(entryRaw), RawSize(sizeRaw), FeeOf(openFeeText), FeeOf(closeFeeText), makerRaw, RawTaker(takerRaw), fundingRaw, RawIntervals(intervalsRaw)), RawLeverage(leverageRaw), RawIntervals(intervalsRaw), ImpactOf(SideOf(sideText), fundingRaw, RawEntry(entryRaw), RawSize(sizeRaw), RawIntervals(intervalsRaw)));
}

method ConcreteRawConsumer()
{
  reveal RawMmr(); reveal MmrOf(); reveal TrimWs(); reveal FiniteNumText();
  var a := TwinComputeRaw("hyperliquid", "long", 50000.0, 52000.0, 1.0, 5.0, 0.0, "", 0.055, -0.002, "taker", "taker", 0.0001, 24.0, "", "");
  assert a.venue == VHyperliquid && a.side == SLong;
  assert a.mmr_pct == Round4(0.1 * 100.0);
  var b := TwinComputeRaw("binance", "long", 50000.0, 52000.0, 1.0, 5.0, 0.0, "", 0.055, -0.002, "taker", "taker", 0.0001, 24.0, "", "");
  assert b.mmr_pct == Round4(0.005 * 100.0);
  var c := TwinComputeRaw("dydx_v4", "long", 50000.0, 52000.0, 1.0, 5.0, 0.0, "", 0.055, -0.002, "taker", "taker", 0.0001, 24.0, "", "");
  assert c.mmr_pct == Round4(0.03 * 100.0);
  var d := TwinComputeRaw("kraken", "long", 50000.0, 52000.0, 1.0, 5.0, 0.0, "", 0.055, -0.002, "taker", "taker", 0.0001, 24.0, "", "");
  assert d.mmr_pct == Round4(0.025 * 100.0);
  var e := TwinComputeRaw("hyperliquid", "long", 50000.0, 52000.0, 1.0, 600.0, 0.5, "0.5", 0.055, -0.002, "taker", "taker", 0.0001, 24.0, "", "");
  assert e.leverage == Round4(500.0);
  assert TrimWs("0.5") == "0.5";
  assert FindChar("0.5", 'e', 0) == -1 && FindChar("0.5", 'E', 0) == -1;
  assert FindChar("0.5", '.', 0) == 1;
  assert "0.5"[..1] == "0" && "0.5"[2..] == "5";
  assert DigitsOnly("0", 0) && DigitsOnly("5", 0);
  assert DecimalFinite("0.5");
  assert FiniteNumText("0.5");
  assert MmrOverride(0.5) == 0.005;
  assert RawMmr("hyperliquid", 600.0, 0.5, "0.5") == 0.005;
  assert e.mmr_pct == Round4(0.005 * 100.0);
  var f := TwinComputeRaw("hyperliquid", "long", 0.0, 0.0, 0.0, 0.0, 0.0, "", 0.055, -0.002, "taker", "taker", 0.0001, 24.0, "", "");
  assert f.entry_price == Round6(0.01) && f.exit_price == Round6(0.01);
  assert f.position_size == Round6(0.000001);
  assert f.leverage == Round4(1.0);
  assert f.open_ts == "2026-07-01T00:00:00Z" && f.close_ts == "2026-07-02T00:00:00Z";
}

// Restates every proved property of TwinCompute.
method AssertEveryProperty(venue: Venue, side: Side, entry: real, exit: real, size: real, leverage: real, mmr: real, takerPct: real, makerPct: real, openFeeType: FeeType, closeFeeType: FeeType, fundingRate: real, nIntervals: int, openTs: seq<char>, closeTs: seq<char>)
  requires leverage > 0.0
{
  var o := TwinCompute(venue, side, entry, exit, size, leverage, mmr, takerPct, makerPct, openFeeType, closeFeeType, fundingRate, nIntervals, openTs, closeTs);
  assert o.venue == venue && o.side == side && o.open_fee_type == openFeeType && o.close_fee_type == closeFeeType && o.open_ts == openTs && o.close_ts == closeTs;
  assert o.entry_price == Round6(entry) && o.exit_price == Round6(exit) && o.position_size == Round6(size);
  assert o.leverage == Round4(leverage);
  assert o.funding_rate_per_interval == Round6(fundingRate) && o.n_intervals == nIntervals;
  assert o.notional == NotionalOf(entry, size);
  assert o.initial_margin == MarginOf(entry, size, leverage);
  assert o.maintenance_threshold == MaintOf(entry, size, mmr);
  assert o.mmr_pct == Round4(mmr * 100.0);
  assert o.liq_price == LiqPrice(side, entry, leverage, mmr);
  assert o.open_fee == OpenFeeOf(entry, size, openFeeType, makerPct, takerPct);
  assert o.close_fee == CloseFeeOf(exit, size, closeFeeType, makerPct, takerPct);
  assert o.total_fees == FeesOf(entry, exit, size, openFeeType, closeFeeType, makerPct, takerPct);
  assert o.price_delta == DeltaOf(exit, entry);
  assert o.realized_pnl_gross == GrossOf(side, exit, entry, size);
  assert o.realized_pnl_net == NetPreOf(side, exit, entry, size, openFeeType, closeFeeType, makerPct, takerPct);
  assert o.total_funding_impact == ImpactOf(side, fundingRate, entry, size, nIntervals);
  assert o.total_net_pnl == NetOf(side, exit, entry, size, openFeeType, closeFeeType, makerPct, takerPct, fundingRate, nIntervals);
  assert o.margin_returned == ReturnedOf(entry, size, leverage, side, exit, openFeeType, closeFeeType, makerPct, takerPct, fundingRate, nIntervals);
  assert o.margin_return_pct == RetPctOf(entry, size, leverage, side, exit, openFeeType, closeFeeType, makerPct, takerPct, fundingRate, nIntervals);
  assert o.flags == FlagsOf(side, entry, exit, LiqPrice(side, entry, leverage, mmr), GrossOf(side, exit, entry, size), NetOf(side, exit, entry, size, openFeeType, closeFeeType, makerPct, takerPct, fundingRate, nIntervals), leverage, nIntervals, ImpactOf(side, fundingRate, entry, size, nIntervals));
}
