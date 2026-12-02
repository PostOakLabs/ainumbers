// Target: art-213-perp-liquidation-calculator
// Dafny model. Model of compute(pp) over exact reals, bools and seq<char>.
// NO float types anywhere. All inputs are POST-CLAMP by the driver.
// The JS kernel rounds money/rates at output boundaries with round2/round4/round6;
// this model keeps the exact rational result and the driver rounds for replay.

function minReal(a: real, b: real): real
{
  if a <= b then a else b
}

function maxReal(a: real, b: real): real
{
  if a >= b then a else b
}

function absReal(x: real): real
{
  if x < 0.0 then -x else x
}

function venueMMR(venue: seq<char>, leverage: real): real
  requires 1.0 <= leverage
{
  if venue == "hyperliquid" then 1.0 / (2.0 * minReal(40.0, leverage))
  else if venue == "dydx_v4" then 0.03
  else if venue == "binance" then 0.005
  else if venue == "gmx" then 0.01
  else if venue == "aster" then 0.025
  else 0.025
}

function venueIMR(venue: seq<char>, leverage: real): real
  requires 1.0 <= leverage
{
  if venue == "dydx_v4" then maxReal(0.05, 1.0 / leverage)
  else 1.0 / leverage
}

function pnlFor(side: seq<char>, mark: real, entry: real, size: real): real
{
  if side == "long" then (mark - entry) * size else (entry - mark) * size
}

function liqFor(side: seq<char>, entry: real, leverage: real, mmr: real): real
  requires 1.0 <= leverage
{
  if side == "long" then entry * (1.0 - 1.0 / leverage + mmr)
  else entry * (1.0 + 1.0 / leverage - mmr)
}

function distanceFor(side: seq<char>, liq: real, mark: real): real
  requires 0.0 < mark
{
  if side == "long" then (mark - liq) / mark * 100.0
  else (liq - mark) / mark * 100.0
}

function bufferPctOf(buf: real, maintenance: real): real
{
  if maintenance > 0.0 then buf / maintenance * 100.0 else 0.0
}

function healthFor(bp: real): seq<char>
{
  if bp > 100.0 then "GREEN" else (if bp > 0.0 then "AMBER" else "RED")
}

lemma HealthThresholds()
  ensures healthFor(101.0) == "GREEN"
  ensures healthFor(100.0) == "AMBER"
  ensures healthFor(1.0) == "AMBER"
  ensures healthFor(0.0) == "RED"
{
}

lemma TierMMRs()
  ensures venueMMR("dydx_v4", 10.0) == 0.03
  ensures venueMMR("binance", 10.0) == 0.005
  ensures venueMMR("hyperliquid", 5.0) == 0.1
  ensures venueIMR("dydx_v4", 10.0) == 0.1
  ensures venueIMR("dydx_v4", 30.0) == 0.05
{
}

lemma AbsIsNonNegative(x: real)
  ensures absReal(x) >= 0.0
{
}

datatype Out = Out(
  notional: real,
  imr_pct: real,
  mmr_pct: real,
  initial_margin: real,
  maintenance_threshold: real,
  unrealized_pnl: real,
  margin_balance: real,
  buffer: real,
  buffer_pct: real,
  liq_price: real,
  distance_to_liq_pct: real,
  health: seq<char>,
  cross_applicable: bool,
  hedge_offset: real,
  effective_margin: real,
  effective_buffer: real
)

method TwinCompute(
  venue: seq<char>, side: seq<char>, mode: seq<char>,
  leverage: real, entry: real, mark: real, size: real,
  has_mmr_override: bool, mmr_override: real,
  spot_offset: real, correlation: real
) returns (o: Out)
  requires 1.0 <= leverage && 0.0 < mark
  // SPEC S1
  ensures o.notional == entry * size
  // SPEC S2
  ensures o.imr_pct == venueIMR(venue, leverage) * 100.0
  // SPEC S3
  ensures o.mmr_pct == (if has_mmr_override then mmr_override else venueMMR(venue, leverage)) * 100.0
  // SPEC S4
  ensures o.initial_margin == o.notional * venueIMR(venue, leverage)
  // SPEC S5
  ensures o.maintenance_threshold == o.notional * (if has_mmr_override then mmr_override else venueMMR(venue, leverage))
  // SPEC S6
  ensures o.unrealized_pnl == pnlFor(side, mark, entry, size)
  // SPEC S7
  ensures o.margin_balance == o.initial_margin + o.unrealized_pnl
  // SPEC S8
  ensures o.liq_price == liqFor(side, entry, leverage, if has_mmr_override then mmr_override else venueMMR(venue, leverage))
  // SPEC S9
  ensures o.distance_to_liq_pct == distanceFor(side, o.liq_price, mark)
  // SPEC S10
  ensures o.buffer == o.margin_balance - o.maintenance_threshold
  // SPEC S11
  ensures o.buffer_pct == bufferPctOf(o.buffer, o.maintenance_threshold)
  // SPEC S12
  ensures o.health == healthFor(o.buffer_pct)
  // SPEC S13
  ensures o.cross_applicable == (mode == "cross" && side == "short" && spot_offset > 0.0)
  // SPEC S14
  ensures o.hedge_offset == (if o.cross_applicable then spot_offset * absReal(correlation) else 0.0)
  // SPEC S15
  ensures o.effective_margin == (if o.cross_applicable then o.initial_margin + o.hedge_offset else 0.0)
  // SPEC S16
  ensures o.effective_buffer == (if o.cross_applicable then o.effective_margin + o.unrealized_pnl - o.maintenance_threshold else 0.0)
  // SPEC S17
  ensures o.health == "RED" ==> o.buffer_pct <= 100.0
{
  var mmr := if has_mmr_override then mmr_override else venueMMR(venue, leverage);
  var imr := venueIMR(venue, leverage);
  var notional := entry * size;
  var initMargin := notional * imr;
  var maint := notional * mmr;
  var pnl := pnlFor(side, mark, entry, size);
  var marginBal := initMargin + pnl;
  var liq := liqFor(side, entry, leverage, mmr);
  var dist := distanceFor(side, liq, mark);
  var buf := marginBal - maint;
  var bp := bufferPctOf(buf, maint);
  var hp := healthFor(bp);
  var crossApp := mode == "cross" && spot_offset > 0.0 && side == "short";
  var hedge := if crossApp then spot_offset * absReal(correlation) else 0.0;
  var effMargin := if crossApp then initMargin + hedge else 0.0;
  var effBuf := if crossApp then effMargin + pnl - maint else 0.0;
  o := Out(notional, imr * 100.0, mmr * 100.0, initMargin, maint, pnl, marginBal,
           buf, bp, liq, dist, hp, crossApp, hedge, effMargin, effBuf);
}

method AssertSpec(
  venue: seq<char>, side: seq<char>, mode: seq<char>,
  leverage: real, entry: real, mark: real, size: real,
  has_mmr_override: bool, mmr_override: real,
  spot_offset: real, correlation: real
)
  requires 1.0 <= leverage && 0.0 < mark
{
  var o := TwinCompute(venue, side, mode, leverage, entry, mark, size,
                       has_mmr_override, mmr_override, spot_offset, correlation);
  assert o.notional == entry * size;
  assert o.imr_pct == venueIMR(venue, leverage) * 100.0;
  assert o.mmr_pct == (if has_mmr_override then mmr_override else venueMMR(venue, leverage)) * 100.0;
  assert o.initial_margin == o.notional * venueIMR(venue, leverage);
  assert o.maintenance_threshold == o.notional * (if has_mmr_override then mmr_override else venueMMR(venue, leverage));
  assert o.unrealized_pnl == pnlFor(side, mark, entry, size);
  assert o.margin_balance == o.initial_margin + o.unrealized_pnl;
  assert o.liq_price == liqFor(side, entry, leverage, if has_mmr_override then mmr_override else venueMMR(venue, leverage));
  assert o.distance_to_liq_pct == distanceFor(side, o.liq_price, mark);
  assert o.buffer == o.margin_balance - o.maintenance_threshold;
  assert o.buffer_pct == bufferPctOf(o.buffer, o.maintenance_threshold);
  assert o.health == healthFor(o.buffer_pct);
  assert o.cross_applicable == (mode == "cross" && side == "short" && spot_offset > 0.0);
  assert o.hedge_offset == (if o.cross_applicable then spot_offset * absReal(correlation) else 0.0);
  assert o.effective_margin == (if o.cross_applicable then o.initial_margin + o.hedge_offset else 0.0);
  assert o.effective_buffer == (if o.cross_applicable then o.effective_margin + o.unrealized_pnl - o.maintenance_threshold else 0.0);
  assert o.health == "RED" ==> o.buffer_pct <= 100.0;
  HealthThresholds();
  assert healthFor(101.0) == "GREEN";
  assert healthFor(100.0) == "AMBER";
  assert healthFor(1.0) == "AMBER";
  assert healthFor(0.0) == "RED";
  TierMMRs();
  assert venueMMR("dydx_v4", 10.0) == 0.03;
  assert venueMMR("binance", 10.0) == 0.005;
  assert venueMMR("hyperliquid", 5.0) == 0.1;
  assert venueIMR("dydx_v4", 10.0) == 0.1;
  assert venueIMR("dydx_v4", 30.0) == 0.05;
  AbsIsNonNegative(correlation);
  assert absReal(correlation) >= 0.0;
  var d := TwinCompute("hyperliquid", "long", "isolated", 5.0, 50000.0, 48000.0, 1.0, false, 0.0, 0.0, 0.9);
  assert d.notional == 50000.0;
  assert d.imr_pct == 20.0;
  assert d.mmr_pct == 10.0;
  assert d.health == "AMBER";
  assert d.cross_applicable == false;
}
