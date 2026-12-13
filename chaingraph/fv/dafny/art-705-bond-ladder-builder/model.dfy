// Target: art-705-bond-ladder-builder
// Mechanical proof model; no human wrote the spec.
// types anywhere. TwinCompute is kept byte for byte. TwinComputeFull takes
// the raw policy numbers, builds the bullet-bond cash-flow schedule, and
// computes price, Macaulay and modified duration, DV01 and convexity over
// exact reals with a recursive integer power before calling TwinCompute.

datatype RungIn = RungIn(
  weight: real,
  duration: real,
  modified: real,
  dv01: real,
  convexity: real
)

datatype Out = Out(
  notional: real,
  periods: int,
  reinvest: seq<char>,
  num_rungs: int,
  weight_sum: real,
  weights_ok: bool,
  weighted_duration: real,
  weighted_modified: real,
  weighted_dv01: real,
  weighted_convexity: real
)

function absReal(x: real): real
{
  if x < 0.0 then -x else x
}

function weightSum(rs: seq<RungIn>): real
  decreases |rs|
{
  if |rs| == 0 then 0.0 else rs[0].weight + weightSum(rs[1..])
}

function weightsValid(rs: seq<RungIn>): bool
{
  |rs| > 0 && absReal(weightSum(rs) - 1.0) <= 0.000000001
}

function wDuration(rs: seq<RungIn>): real
  decreases |rs|
{
  if |rs| == 0 then 0.0 else rs[0].weight * rs[0].duration + wDuration(rs[1..])
}

function wModified(rs: seq<RungIn>): real
  decreases |rs|
{
  if |rs| == 0 then 0.0 else rs[0].weight * rs[0].modified + wModified(rs[1..])
}

function wDv01(rs: seq<RungIn>): real
  decreases |rs|
{
  if |rs| == 0 then 0.0 else rs[0].weight * rs[0].dv01 + wDv01(rs[1..])
}

function wConvexity(rs: seq<RungIn>): real
  decreases |rs|
{
  if |rs| == 0 then 0.0 else rs[0].weight * rs[0].convexity + wConvexity(rs[1..])
}

lemma AggregateFacts()
  ensures absReal(0.0) == 0.0
  ensures absReal(-2.0) == 2.0
  ensures weightSum([]) == 0.0
  ensures !weightsValid([])
  ensures weightsValid([RungIn(1.0, 0.0, 0.0, 0.0, 0.0)])
  ensures !weightsValid([RungIn(0.5, 0.0, 0.0, 0.0, 0.0)])
  ensures wDuration([RungIn(0.25, 8.0, 0.0, 0.0, 0.0), RungIn(0.75, 4.0, 0.0, 0.0, 0.0)]) == 5.0
  ensures wDv01([RungIn(0.5, 0.0, 0.0, 10.0, 0.0), RungIn(0.5, 0.0, 0.0, 20.0, 0.0)]) == 15.0
{
}

method TwinCompute(
  notional: real,
  periods: int,
  reinvest: seq<char>,
  rs: seq<RungIn>
) returns (o: Out)
  requires notional >= 0.0
  requires periods >= 1
  // SPEC S1
  ensures o.num_rungs == |rs|
  // SPEC S2
  ensures o.weight_sum == weightSum(rs)
  // SPEC S3
  ensures o.weights_ok == (|rs| > 0 && absReal(o.weight_sum - 1.0) <= 0.000000001)
  // SPEC S4
  ensures o.weighted_duration == wDuration(rs)
  // SPEC S5
  ensures o.weighted_modified == wModified(rs)
  // SPEC S6
  ensures o.weighted_dv01 == wDv01(rs)
  // SPEC S7
  ensures o.weighted_convexity == wConvexity(rs)
  // SPEC S8
  ensures o.notional == notional
  // SPEC S9
  ensures o.periods == periods
  // SPEC S10
  ensures o.reinvest == reinvest
  // CANDIDATE S11
  ensures |rs| == 0 ==> !o.weights_ok
{
  o := Out(notional, periods, reinvest, |rs|, weightSum(rs), weightsValid(rs),
           wDuration(rs), wModified(rs), wDv01(rs), wConvexity(rs));
}

method AssertSpec(
  notional: real,
  periods: int,
  reinvest: seq<char>,
  rs: seq<RungIn>
)
  requires notional >= 0.0
  requires periods >= 1
{
  var o := TwinCompute(notional, periods, reinvest, rs);
  assert o.num_rungs == |rs|;
  assert o.weight_sum == weightSum(rs);
  assert o.weights_ok == (|rs| > 0 && absReal(o.weight_sum - 1.0) <= 0.000000001);
  assert o.weighted_duration == wDuration(rs);
  assert o.weighted_modified == wModified(rs);
  assert o.weighted_dv01 == wDv01(rs);
  assert o.weighted_convexity == wConvexity(rs);
  assert o.notional == notional;
  assert o.periods == periods;
  assert o.reinvest == reinvest;
  assert |rs| == 0 ==> !o.weights_ok;
  AggregateFacts();
}

// Raw inputs and outputs for the full model.

datatype RawRung = RawRung(
  maturity: int,
  maturityText: seq<char>,
  coupon: real,
  yld: real,
  yldText: seq<char>,
  weight: real
)

datatype LadderRow = LadderRow(
  rung: int,
  maturity: real,
  weight: real,
  notional: real,
  price: real,
  duration: real,
  modified: real,
  dv01: real,
  convexity: real
)

datatype OutFull = OutFull(
  error: seq<char>,
  detail: seq<char>,
  notional: real,
  periods: int,
  reinvest: seq<char>,
  num_rungs: int,
  weight_sum: real,
  weights_ok: bool,
  weighted_duration: real,
  weighted_modified: real,
  weighted_dv01: real,
  weighted_convexity: real,
  ladder: seq<LadderRow>,
  assumptions: seq<seq<char>>,
  regulatory_basis: seq<char>,
  note: seq<char>
)

const DASH: seq<char> := [8212 as char]
const APOST: seq<char> := [8217 as char]

const REG_BASIS: seq<char> := "Standard fixed-income risk analytics (Macaulay/modified duration, DV01 by central-difference reprice, closed-form convexity) applied rung-by-rung over a target-weight bond ladder (Fabozzi, Bond Markets)"
const NOTE: seq<char> := "Per-rung maths are the same formulas as compute_bond_duration (art-329), compute_dv01 (art-330) and compute_convexity (art-331) applied at each rung" + APOST + "s notional = notional * target_weight; parity is asserted by the art-705 parity gate. Exclusions: no credit spread, no call features, flat yield per rung, no live data."
const ASSUMPTION1: seq<char> := "Yield assumption: each rung's yield_pct is a flat yield to maturity applied to all of that rung's cash flows; there is no credit spread, no forward curve, and no term-structure interpolation across rungs."
const ASSUMPTION2: seq<char> := "Instrument assumption: all rungs are non-callable bullet bonds held to maturity " + DASH + " no call or put features, no default, no early sale, and no live market data are used."
const ASSUMPTION3H: seq<char> := "Reinvestment assumption (hold_to_maturity): every coupon payment and every maturing rung's principal are held as cash earning 0% after receipt " + DASH + " nothing is reinvested and nothing is rolled into other rungs. The duration, DV01 and convexity reported per rung and for the portfolio are computed on each rung's contractual bond cash flows only and do not depend on this assumption."
const ASSUMPTION4: seq<char> := "Portfolio aggregation assumption: portfolio weighted_duration, weighted_modified_duration, weighted_dv01 and weighted_convexity are target_weight-weighted averages of the per-rung figures; no diversification or cross-rung offset effects are modeled."

function assumption0(periodsText: seq<char>): seq<char>
{
  "Schedule assumption: each rung is priced as an even-period bullet bond with " + periodsText +
  " coupon period(s) per year " + DASH +
  " a fixed coupon of coupon_rate_pct/100 of face paid every period and face repaid with the final coupon; no odd first coupon, no stub periods, and no day-count accrual nuances are modeled."
}

function assumption3Roll(yldText: seq<char>, maturityText: seq<char>): seq<char>
{
  "Reinvestment assumption (roll_to_longest_rung): every coupon payment and every maturing rung" + APOST +
  "s principal are assumed reinvested at the longest rung" + APOST +
  "s yield (" + yldText + "% nominal, " + maturityText +
  " years) as its cash flows are received, keeping the ladder fully invested. The duration, DV01 and convexity reported per rung and for the portfolio are computed on each rung" + APOST +
  "s contractual bond cash flows only and do not depend on this assumption."
}

function effPeriods(periods: int): int
{
  if periods < 1 then 1 else periods
}

function validReinvest(s: seq<char>): bool
{
  s == "hold_to_maturity" || s == "roll_to_longest_rung"
}

function rungsValid(rr: seq<RawRung>): bool
  decreases |rr|
{
  if |rr| == 0 then true
  else (rr[0].maturity > 0 && rr[0].coupon >= 0.0 && rr[0].weight >= 0.0) && rungsValid(rr[1..])
}

function rawWeightSum(rr: seq<RawRung>): real
  decreases |rr|
{
  if |rr| == 0 then 0.0 else rr[0].weight + rawWeightSum(rr[1..])
}

function rawWeightsOk(rr: seq<RawRung>): bool
{
  |rr| > 0 && absReal(rawWeightSum(rr) - 1.0) <= 0.000000001
}

function inputOk(notional: real, periods: int, reinvest: seq<char>, rr: seq<RawRung>): bool
{
  notional > 0.0 && |rr| > 0 && validReinvest(reinvest) && rungsValid(rr) && rawWeightsOk(rr)
}

function longestIndex(rr: seq<RawRung>, i: nat, best: nat): nat
  requires |rr| > 0
  requires best < |rr|
  requires i <= |rr|
  decreases |rr| - i
{
  if i >= |rr| then best
  else if rr[i].maturity > rr[best].maturity then longestIndex(rr, i + 1, i)
  else longestIndex(rr, i + 1, best)
}

function assumptionsFor(periodsText: seq<char>, reinvest: seq<char>, rr: seq<RawRung>): seq<seq<char>>
  requires |rr| > 0
{
  if reinvest == "hold_to_maturity" then
    [assumption0(periodsText), ASSUMPTION1, ASSUMPTION2, ASSUMPTION3H, ASSUMPTION4]
  else
    var k := longestIndex(rr, 1, 0);
    var kk := if k < |rr| then k else 0;
    [assumption0(periodsText), ASSUMPTION1, ASSUMPTION2,
     assumption3Roll(rr[kk].yldText, rr[kk].maturityText), ASSUMPTION4]
}

function powNat(base: real, n: nat): real
  decreases n
{
  if n == 0 then 1.0 else base * powNat(base, n - 1)
}

function divR(x: real, d: real): real
{
  if d == 0.0 then 0.0 else x / d
}

function periodicYield(r: RawRung, periods: int): real
{
  divR(divR(r.yld, 100.0), periods as real)
}

function shock(periods: int): real
{
  divR(divR(1.0, 10000.0), periods as real)
}

function periodsFor(r: RawRung, periods: int): nat
{
  var m := r.maturity * periods;
  if m < 1 then 1 else m as nat
}

function couponPerPeriod(face: real, r: RawRung, periods: int): real
{
  divR(face * (r.coupon / 100.0), periods as real)
}

function priceSum(face: real, r: RawRung, periods: int, n: nat, t: nat): real
  decreases t
{
  if t == 0 then 0.0
  else
    var c := couponPerPeriod(face, r, periods);
    var amt := if t == n then c + face else c;
    divR(amt, powNat(1.0 + periodicYield(r, periods), t)) + priceSum(face, r, periods, n, t - 1)
}

function weightedTSum(face: real, r: RawRung, periods: int, n: nat, t: nat): real
  decreases t
{
  if t == 0 then 0.0
  else
    var c := couponPerPeriod(face, r, periods);
    var amt := if t == n then c + face else c;
    divR((t as real) * amt, powNat(1.0 + periodicYield(r, periods), t)) +
      weightedTSum(face, r, periods, n, t - 1)
}

function dvUpSum(face: real, r: RawRung, periods: int, n: nat, t: nat): real
  decreases t
{
  if t == 0 then 0.0
  else
    var c := couponPerPeriod(face, r, periods);
    var amt := if t == n then c + face else c;
    divR(amt, powNat(1.0 + periodicYield(r, periods) + shock(periods), t)) +
      dvUpSum(face, r, periods, n, t - 1)
}

function dvDownSum(face: real, r: RawRung, periods: int, n: nat, t: nat): real
  decreases t
{
  if t == 0 then 0.0
  else
    var c := couponPerPeriod(face, r, periods);
    var amt := if t == n then c + face else c;
    divR(amt, powNat(1.0 + periodicYield(r, periods) - shock(periods), t)) +
      dvDownSum(face, r, periods, n, t - 1)
}

function secondMomentSum(face: real, r: RawRung, periods: int, n: nat, t: nat): real
  decreases t
{
  if t == 0 then 0.0
  else
    var c := couponPerPeriod(face, r, periods);
    var amt := if t == n then c + face else c;
    divR(amt * (t as real) * ((t as real) + 1.0),
         powNat(1.0 + periodicYield(r, periods), t + 2)) +
      secondMomentSum(face, r, periods, n, t - 1)
}

function rungPrice(face: real, r: RawRung, periods: int): real
{
  var n := periodsFor(r, periods);
  priceSum(face, r, periods, n, n)
}

function rungMacaulay(face: real, r: RawRung, periods: int): real
{
  var n := periodsFor(r, periods);
  var p := priceSum(face, r, periods, n, n);
  if p == 0.0 then 0.0 else divR(weightedTSum(face, r, periods, n, n) / p, periods as real)
}

function rungModified(face: real, r: RawRung, periods: int): real
{
  divR(rungMacaulay(face, r, periods), 1.0 + periodicYield(r, periods))
}

function rungDv01(face: real, r: RawRung, periods: int): real
{
  var n := periodsFor(r, periods);
  (dvDownSum(face, r, periods, n, n) - dvUpSum(face, r, periods, n, n)) / 2.0
}

function rungConvexity(face: real, r: RawRung, periods: int): real
{
  var n := periodsFor(r, periods);
  var p := priceSum(face, r, periods, n, n);
  if p == 0.0 then 0.0
  else divR(secondMomentSum(face, r, periods, n, n) / p,
            (periods as real) * (periods as real))
}

function rungIns(notional: real, periods: int, rr: seq<RawRung>): seq<RungIn>
  decreases |rr|
{
  if |rr| == 0 then []
  else
    var r := rr[0];
    var face := notional * r.weight;
    [RungIn(r.weight, rungMacaulay(face, r, periods), rungModified(face, r, periods),
             rungDv01(face, r, periods), rungConvexity(face, r, periods))] +
      rungIns(notional, periods, rr[1..])
}

function ladderRows(notional: real, periods: int, rr: seq<RawRung>, i: nat): seq<LadderRow>
  requires i <= |rr|
  decreases |rr| - i
{
  if i >= |rr| then []
  else
    var r := rr[i];
    var face := notional * r.weight;
    [LadderRow(i as int + 1, r.maturity as real, r.weight, face,
               rungPrice(face, r, periods), rungMacaulay(face, r, periods),
               rungModified(face, r, periods), rungDv01(face, r, periods),
               rungConvexity(face, r, periods))] +
      ladderRows(notional, periods, rr, i + 1)
}

lemma RungInsLength(notional: real, periods: int, rr: seq<RawRung>)
  decreases |rr|
  ensures |rungIns(notional, periods, rr)| == |rr|
{
  if |rr| > 0 {
    RungInsLength(notional, periods, rr[1..]);
  }
}

lemma LadderRowsLength(notional: real, periods: int, rr: seq<RawRung>, i: nat)
  requires i <= |rr|
  decreases |rr| - i
  ensures |ladderRows(notional, periods, rr, i)| == |rr| - i
{
  if i < |rr| {
    LadderRowsLength(notional, periods, rr, i + 1);
  }
}

lemma WeightSumRungIns(notional: real, periods: int, rr: seq<RawRung>)
  decreases |rr|
  ensures weightSum(rungIns(notional, periods, rr)) == rawWeightSum(rr)
{
  if |rr| > 0 {
    WeightSumRungIns(notional, periods, rr[1..]);
  }
}

method TwinComputeFull(
  notional: real,
  periods: int,
  periodsText: seq<char>,
  reinvest: seq<char>,
  rr: seq<RawRung>
) returns (o: OutFull)
  // SPEC S12
  ensures !inputOk(notional, periods, reinvest, rr) ==> o.error != ""
  // SPEC S13
  ensures inputOk(notional, periods, reinvest, rr) ==> o.error == ""
  // SPEC S14
  ensures o.num_rungs == |rr|
  // SPEC S15
  ensures inputOk(notional, periods, reinvest, rr) ==> o.notional == notional
  // SPEC S16
  ensures inputOk(notional, periods, reinvest, rr) ==> o.periods == effPeriods(periods)
  // SPEC S17
  ensures inputOk(notional, periods, reinvest, rr) ==> o.reinvest == reinvest
  // SPEC S18
  ensures inputOk(notional, periods, reinvest, rr) ==> o.weight_sum == weightSum(rungIns(notional, effPeriods(periods), rr))
  // SPEC S19
  ensures inputOk(notional, periods, reinvest, rr) ==> o.weights_ok == (|rr| > 0 && absReal(o.weight_sum - 1.0) <= 0.000000001)
  // SPEC S20
  ensures inputOk(notional, periods, reinvest, rr) ==> o.weighted_duration == wDuration(rungIns(notional, effPeriods(periods), rr))
  // SPEC S21
  ensures inputOk(notional, periods, reinvest, rr) ==> o.weighted_modified == wModified(rungIns(notional, effPeriods(periods), rr))
  // SPEC S22
  ensures inputOk(notional, periods, reinvest, rr) ==> o.weighted_dv01 == wDv01(rungIns(notional, effPeriods(periods), rr))
  // SPEC S23
  ensures inputOk(notional, periods, reinvest, rr) ==> o.weighted_convexity == wConvexity(rungIns(notional, effPeriods(periods), rr))
  // SPEC S24
  ensures inputOk(notional, periods, reinvest, rr) ==> o.ladder == ladderRows(notional, effPeriods(periods), rr, 0)
  // SPEC S25
  ensures inputOk(notional, periods, reinvest, rr) ==> |o.ladder| == |rr|
  // SPEC S26
  ensures inputOk(notional, periods, reinvest, rr) ==> o.assumptions == assumptionsFor(periodsText, reinvest, rr)
  // SPEC S27
  ensures inputOk(notional, periods, reinvest, rr) ==> o.regulatory_basis == REG_BASIS
  // SPEC S28
  ensures inputOk(notional, periods, reinvest, rr) ==> o.note == NOTE
  // SPEC S29
  ensures |rr| == 0 ==> !o.weights_ok
  // SPEC S30
  ensures inputOk(notional, periods, reinvest, rr) ==> absReal(rawWeightSum(rr) - 1.0) <= 0.000000001
{
  if !inputOk(notional, periods, reinvest, rr) {
    o := OutFull("refused", "", notional, effPeriods(periods), reinvest, |rr|,
                 rawWeightSum(rr), false, 0.0, 0.0, 0.0, 0.0, [], [], "", "");
  } else {
    var p := effPeriods(periods);
    assert p >= 1;
    assert notional >= 0.0;
    var ris := rungIns(notional, p, rr);
    var tw := TwinCompute(notional, p, reinvest, ris);
    RungInsLength(notional, p, rr);
    LadderRowsLength(notional, p, rr, 0);
    o := OutFull("", "", notional, p, reinvest, |rr|, tw.weight_sum, tw.weights_ok,
                 tw.weighted_duration, tw.weighted_modified, tw.weighted_dv01,
                 tw.weighted_convexity, ladderRows(notional, p, rr, 0),
                 assumptionsFor(periodsText, reinvest, rr), REG_BASIS, NOTE);
  }
}

method TwinWitness()
{
  var rr := [RawRung(3, "3", 5.0, 4.0, "4.0", 0.5),
             RawRung(7, "7", 6.0, 5.0, "5.0", 0.5)];
  var o := TwinComputeFull(1000000.0, 2, "2", "hold_to_maturity", rr);
  assert o.error == "";
  assert o.num_rungs == 2;
  assert o.notional == 1000000.0;
  assert o.periods == 2;
  assert o.reinvest == "hold_to_maturity";
  WeightSumRungIns(1000000.0, 2, rr);
  assert rawWeightSum(rr) == 1.0;
  assert o.weight_sum == 1.0;
  assert o.weights_ok;
  assert |o.ladder| == 2;
  assert o.regulatory_basis == REG_BASIS;
  assert o.note == NOTE;
  var t := TwinCompute(1000000.0, 2, "hold_to_maturity", rungIns(1000000.0, 2, rr));
  assert t.num_rungs == |rungIns(1000000.0, 2, rr)|;
  assert t.weight_sum == weightSum(rungIns(1000000.0, 2, rr));
  assert t.weights_ok == (|rungIns(1000000.0, 2, rr)| > 0 && absReal(t.weight_sum - 1.0) <= 0.000000001);
  assert t.weighted_duration == wDuration(rungIns(1000000.0, 2, rr));
  assert t.weighted_modified == wModified(rungIns(1000000.0, 2, rr));
  assert t.weighted_dv01 == wDv01(rungIns(1000000.0, 2, rr));
  assert t.weighted_convexity == wConvexity(rungIns(1000000.0, 2, rr));
  assert t.notional == 1000000.0;
  assert t.periods == 2;
  assert t.reinvest == "hold_to_maturity";
}
