// Target: art-633-asc280-reportable-segment-tester
//
// Model of compute(pp) over exact rationals: Dafny `real` is exact.
// Money, revenues, assets, rates and percentages are real; counts, the
// denominator-side tag and the two fixed threshold percentages are int;
// booleans are bool. NO float types. Dafny 4.11 has no real min/max/abs and
// no option<T>, so absR/maxR and presence flags are declared locally.
// Thresholds are exact cross multiplication on unrounded inputs; a denominator
// that is not positive yields not_assessable, never a failing threshold.
// Display percentages use round6(v) = floor(v*S + 1/2)/S with S = 1000000,
// applied strictly after every decision.
// Clause ids S1-S18 match spec-reconciled.md; all are AGREED.

function absR(x: real): real
{
  if x >= 0.0 then x else -x
}

function maxR(a: real, b: real): real
{
  if a >= b then a else b
}

function bcount(b: bool): int
{
  if b then 1 else 0
}

function {:opaque} round6(v: real): real
{
  ((v * 1000000.0 + 0.5).Floor as real) / 1000000.0
}

function {:opaque} ratioOf(num: real, den: real): real
{
  if den > 0.0 then num / den else 0.0
}

function {:opaque} pctOf(num: real, den: real): real
{
  round6(ratioOf(num, den) * 100.0)
}

function met10(num: real, den: real): bool
{
  den > 0.0 && 10.0 * num >= den
}

function met75(num: real, den: real): bool
{
  den > 0.0 && 4.0 * num >= 3.0 * den
}

datatype TestOut = TestOut(
  numerator: real,
  denominator: real,
  hasRatio: bool,
  ratio: real,
  hasPct: bool,
  pct: real,
  met: bool,
  na: bool
)

datatype Out = Out(
  rev: TestOut,
  pl: TestOut,
  assets: TestOut,
  plSigned: real,
  absProfitSide: real,
  absLossSide: real,
  denomSide: int,
  covExt: real,
  covTotal: real,
  covHasRatio: bool,
  covRatio: real,
  covHasPct: bool,
  covPct: real,
  covSat: bool,
  covNA: bool,
  covAdditional: bool,
  isReportable: bool,
  metCount: int,
  naCount: int,
  aggAnswered: int,
  aggMet: int,
  mgmtRequired: bool,
  majorityMet: bool,
  segCountHas: bool,
  segCount: real,
  practicalAdvised: bool,
  thresholdPct: int,
  coverageThresholdPct: int
)

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma Round6Mono(a: real, b: real)
  requires a <= b
  ensures round6(a) <= round6(b)
{
  reveal round6();
  assert a * 1000000.0 + 0.5 <= b * 1000000.0 + 0.5;
  FloorMono(a * 1000000.0 + 0.5, b * 1000000.0 + 0.5);
}

// The whole computation is hidden behind one opaque function. TwinCompute
// reveals it; consumer methods do not, so every SPEC clause is load-bearing.
function {:opaque} Core(
  segRev: real, cr: real,
  pls: real, absPL: real, absProfit: real, absLoss: real, plDen: real,
  sa: real, ca: real,
  ce: real, tc: real,
  h1: bool, v1: bool,
  h2: bool, v2: bool,
  h3: bool, v3: bool,
  h4: bool, v4: bool,
  h5: bool, v5: bool,
  sch: bool, sc: real
): Out
{
  var revNA := !(cr > 0.0);
  var rev := TestOut(segRev, cr, !revNA,
    ratioOf(segRev, cr), !revNA, pctOf(segRev, cr),
    met10(segRev, cr), revNA);

  var plNA := !(plDen > 0.0);
  var pl := TestOut(absPL, plDen, !plNA,
    ratioOf(absPL, plDen), !plNA, pctOf(absPL, plDen),
    met10(absPL, plDen), plNA);

  var assNA := !(ca > 0.0);
  var ass := TestOut(sa, ca, !assNA,
    ratioOf(sa, ca), !assNA, pctOf(sa, ca),
    met10(sa, ca), assNA);

  var covNA := !(tc > 0.0);
  var covSat := met75(ce, tc);
  var ans := bcount(h1) + bcount(h2) + bcount(h3) + bcount(h4) + bcount(h5);
  var mc := bcount(h1 && v1) + bcount(h2 && v2) + bcount(h3 && v3) + bcount(h4 && v4) + bcount(h5 && v5);
  var metN := bcount(rev.met) + bcount(pl.met) + bcount(ass.met);
  var naN := bcount(rev.na) + bcount(pl.na) + bcount(ass.na);
  var side := if plDen == 0.0 then 0 else (if absProfit >= absLoss then 1 else 2);

  Out(rev, pl, ass, pls, absProfit, absLoss, side,
    ce, tc, !covNA, ratioOf(ce, tc), !covNA, pctOf(ce, tc),
    covSat, covNA, !covSat,
    rev.met || pl.met || ass.met,
    metN, naN,
    ans, mc,
    5 - ans > 0,
    2 * mc > 5,
    sch, sc,
    sch && sc > 10.0,
    10, 75)
}

method TwinCompute(
  re: real, ri: real, cr: real,
  pls: real, cp: real, cl: real,
  sa: real, ca: real,
  ce: real, tc: real,
  h1: bool, v1: bool,
  h2: bool, v2: bool,
  h3: bool, v3: bool,
  h4: bool, v4: bool,
  h5: bool, v5: bool,
  sch: bool, sc: real
) returns (o: Out)
  // SPEC S1
  ensures o.rev.na == !(cr > 0.0)
  // SPEC S1
  ensures o.rev.met == met10(re + ri, cr)
  // SPEC S2
  ensures o.pl.na == !(maxR(absR(cp), absR(cl)) > 0.0)
  // SPEC S2
  ensures o.pl.met == met10(absR(pls), maxR(absR(cp), absR(cl)))
  // SPEC S3
  ensures o.assets.na == !(ca > 0.0)
  // SPEC S3
  ensures o.assets.met == met10(sa, ca)
  // SPEC S4
  ensures o.isReportable == (o.rev.met || o.pl.met || o.assets.met)
  // SPEC S5
  ensures o.pl.denominator <= maxR(absR(cp), absR(cl))
  // SPEC S5
  ensures maxR(absR(cp), absR(cl)) <= o.pl.denominator
  // SPEC S5
  ensures o.absProfitSide <= absR(cp)
  // SPEC S5
  ensures absR(cp) <= o.absProfitSide
  // SPEC S5
  ensures o.absLossSide <= absR(cl)
  // SPEC S5
  ensures absR(cl) <= o.absLossSide
  // SPEC S6
  ensures o.denomSide == (if o.pl.denominator == 0.0 then 0 else (if o.absProfitSide >= o.absLossSide then 1 else 2))
  // SPEC S7
  ensures o.covNA == !(tc > 0.0)
  // SPEC S7
  ensures o.covSat == met75(ce, tc)
  // SPEC S8
  ensures o.covAdditional == !o.covSat
  // SPEC S9
  ensures re + ri <= o.rev.numerator
  // SPEC S9
  ensures o.rev.numerator <= re + ri
  // SPEC S9
  ensures absR(pls) <= o.pl.numerator
  // SPEC S9
  ensures o.pl.numerator <= absR(pls)
  // SPEC S9
  ensures sa <= o.assets.numerator
  // SPEC S9
  ensures o.assets.numerator <= sa
  // SPEC S9
  ensures ce <= o.covExt
  // SPEC S9
  ensures o.covExt <= ce
  // SPEC S10
  ensures cr <= o.rev.denominator
  // SPEC S10
  ensures o.rev.denominator <= cr
  // SPEC S10
  ensures ca <= o.assets.denominator
  // SPEC S10
  ensures o.assets.denominator <= ca
  // SPEC S10
  ensures tc <= o.covTotal
  // SPEC S10
  ensures o.covTotal <= tc
  // SPEC S11
  ensures o.rev.hasRatio == !o.rev.na
  // SPEC S11
  ensures o.pl.hasRatio == !o.pl.na
  // SPEC S11
  ensures o.assets.hasRatio == !o.assets.na
  // SPEC S11
  ensures o.covHasRatio == !o.covNA
  // SPEC S12
  ensures !o.rev.hasRatio || o.rev.ratio <= ratioOf(re + ri, cr)
  // SPEC S12
  ensures !o.rev.hasRatio || ratioOf(re + ri, cr) <= o.rev.ratio
  // SPEC S12
  ensures !o.pl.hasRatio || o.pl.ratio <= ratioOf(absR(pls), maxR(absR(cp), absR(cl)))
  // SPEC S12
  ensures !o.pl.hasRatio || ratioOf(absR(pls), maxR(absR(cp), absR(cl))) <= o.pl.ratio
  // SPEC S12
  ensures !o.assets.hasRatio || o.assets.ratio <= ratioOf(sa, ca)
  // SPEC S12
  ensures !o.assets.hasRatio || ratioOf(sa, ca) <= o.assets.ratio
  // SPEC S12
  ensures !o.covHasRatio || o.covRatio <= ratioOf(ce, tc)
  // SPEC S12
  ensures !o.covHasRatio || ratioOf(ce, tc) <= o.covRatio
  // SPEC S13
  ensures !o.rev.hasPct || o.rev.pct <= pctOf(re + ri, cr)
  // SPEC S13
  ensures !o.rev.hasPct || pctOf(re + ri, cr) <= o.rev.pct
  // SPEC S13
  ensures !o.pl.hasPct || o.pl.pct <= pctOf(absR(pls), maxR(absR(cp), absR(cl)))
  // SPEC S13
  ensures !o.pl.hasPct || pctOf(absR(pls), maxR(absR(cp), absR(cl))) <= o.pl.pct
  // SPEC S13
  ensures !o.assets.hasPct || o.assets.pct <= pctOf(sa, ca)
  // SPEC S13
  ensures !o.assets.hasPct || pctOf(sa, ca) <= o.assets.pct
  // SPEC S13
  ensures !o.covHasPct || o.covPct <= pctOf(ce, tc)
  // SPEC S13
  ensures !o.covHasPct || pctOf(ce, tc) <= o.covPct
  // SPEC S14
  ensures bcount(o.rev.met) + bcount(o.pl.met) + bcount(o.assets.met) <= o.metCount
  // SPEC S14
  ensures o.metCount <= bcount(o.rev.met) + bcount(o.pl.met) + bcount(o.assets.met)
  // SPEC S14
  ensures bcount(o.rev.na) + bcount(o.pl.na) + bcount(o.assets.na) <= o.naCount
  // SPEC S14
  ensures o.naCount <= bcount(o.rev.na) + bcount(o.pl.na) + bcount(o.assets.na)
  // SPEC S14
  ensures o.metCount <= 3
  // SPEC S15
  ensures bcount(h1) + bcount(h2) + bcount(h3) + bcount(h4) + bcount(h5) <= o.aggAnswered
  // SPEC S15
  ensures o.aggAnswered <= bcount(h1) + bcount(h2) + bcount(h3) + bcount(h4) + bcount(h5)
  // SPEC S15
  ensures o.mgmtRequired == (bcount(h1) + bcount(h2) + bcount(h3) + bcount(h4) + bcount(h5) < 5)
  // SPEC S16
  ensures bcount(h1 && v1) + bcount(h2 && v2) + bcount(h3 && v3) + bcount(h4 && v4) + bcount(h5 && v5) <= o.aggMet
  // SPEC S16
  ensures o.aggMet <= bcount(h1 && v1) + bcount(h2 && v2) + bcount(h3 && v3) + bcount(h4 && v4) + bcount(h5 && v5)
  // SPEC S16
  ensures o.aggMet <= o.aggAnswered
  // SPEC S16
  ensures o.majorityMet == (2 * o.aggMet > 5)
  // SPEC S17
  ensures o.segCountHas == sch
  // SPEC S17
  ensures !o.segCountHas || o.segCount <= sc
  // SPEC S17
  ensures !o.segCountHas || sc <= o.segCount
  // SPEC S17
  ensures o.practicalAdvised == (sch && sc > 10.0)
  // SPEC S18
  ensures o.thresholdPct == 10
  // SPEC S18
  ensures o.coverageThresholdPct == 75
{
  var segRev := re + ri;
  var absPL := absR(pls);
  var absProfit := absR(cp);
  var absLoss := absR(cl);
  var plDen := maxR(absProfit, absLoss);
  reveal Core();
  o := Core(segRev, cr, pls, absPL, absProfit, absLoss, plDen,
    sa, ca, ce, tc,
    h1, v1, h2, v2, h3, v3, h4, v4, h5, v5,
    sch, sc);
}

method AssertSpecs(
  re: real, ri: real, cr: real,
  pls: real, cp: real, cl: real,
  sa: real, ca: real,
  ce: real, tc: real,
  h1: bool, v1: bool,
  h2: bool, v2: bool,
  h3: bool, v3: bool,
  h4: bool, v4: bool,
  h5: bool, v5: bool,
  sch: bool, sc: real
)
{
  var o := TwinCompute(re, ri, cr, pls, cp, cl, sa, ca, ce, tc, h1, v1, h2, v2, h3, v3, h4, v4, h5, v5, sch, sc);
  assert o.rev.na == !(cr > 0.0);
  assert o.rev.met == met10(re + ri, cr);
  assert o.pl.na == !(maxR(absR(cp), absR(cl)) > 0.0);
  assert o.pl.met == met10(absR(pls), maxR(absR(cp), absR(cl)));
  assert o.assets.na == !(ca > 0.0);
  assert o.assets.met == met10(sa, ca);
  assert o.isReportable == (o.rev.met || o.pl.met || o.assets.met);
  assert o.pl.denominator <= maxR(absR(cp), absR(cl));
  assert maxR(absR(cp), absR(cl)) <= o.pl.denominator;
  assert o.absProfitSide <= absR(cp);
  assert absR(cp) <= o.absProfitSide;
  assert o.absLossSide <= absR(cl);
  assert absR(cl) <= o.absLossSide;
  assert o.denomSide == (if o.pl.denominator == 0.0 then 0 else (if o.absProfitSide >= o.absLossSide then 1 else 2));
  assert o.covNA == !(tc > 0.0);
  assert o.covSat == met75(ce, tc);
  assert o.covAdditional == !o.covSat;
  assert re + ri <= o.rev.numerator;
  assert o.rev.numerator <= re + ri;
  assert absR(pls) <= o.pl.numerator;
  assert o.pl.numerator <= absR(pls);
  assert sa <= o.assets.numerator;
  assert o.assets.numerator <= sa;
  assert ce <= o.covExt;
  assert o.covExt <= ce;
  assert cr <= o.rev.denominator;
  assert o.rev.denominator <= cr;
  assert ca <= o.assets.denominator;
  assert o.assets.denominator <= ca;
  assert tc <= o.covTotal;
  assert o.covTotal <= tc;
  assert o.rev.hasRatio == !o.rev.na;
  assert o.pl.hasRatio == !o.pl.na;
  assert o.assets.hasRatio == !o.assets.na;
  assert o.covHasRatio == !o.covNA;
  assert !o.rev.hasRatio || o.rev.ratio <= ratioOf(re + ri, cr);
  assert !o.rev.hasRatio || ratioOf(re + ri, cr) <= o.rev.ratio;
  assert !o.pl.hasRatio || o.pl.ratio <= ratioOf(absR(pls), maxR(absR(cp), absR(cl)));
  assert !o.pl.hasRatio || ratioOf(absR(pls), maxR(absR(cp), absR(cl))) <= o.pl.ratio;
  assert !o.assets.hasRatio || o.assets.ratio <= ratioOf(sa, ca);
  assert !o.assets.hasRatio || ratioOf(sa, ca) <= o.assets.ratio;
  assert !o.covHasRatio || o.covRatio <= ratioOf(ce, tc);
  assert !o.covHasRatio || ratioOf(ce, tc) <= o.covRatio;
  assert !o.rev.hasPct || o.rev.pct <= pctOf(re + ri, cr);
  assert !o.rev.hasPct || pctOf(re + ri, cr) <= o.rev.pct;
  assert !o.pl.hasPct || o.pl.pct <= pctOf(absR(pls), maxR(absR(cp), absR(cl)));
  assert !o.pl.hasPct || pctOf(absR(pls), maxR(absR(cp), absR(cl))) <= o.pl.pct;
  assert !o.assets.hasPct || o.assets.pct <= pctOf(sa, ca);
  assert !o.assets.hasPct || pctOf(sa, ca) <= o.assets.pct;
  assert !o.covHasPct || o.covPct <= pctOf(ce, tc);
  assert !o.covHasPct || pctOf(ce, tc) <= o.covPct;
  assert bcount(o.rev.met) + bcount(o.pl.met) + bcount(o.assets.met) <= o.metCount;
  assert o.metCount <= bcount(o.rev.met) + bcount(o.pl.met) + bcount(o.assets.met);
  assert bcount(o.rev.na) + bcount(o.pl.na) + bcount(o.assets.na) <= o.naCount;
  assert o.naCount <= bcount(o.rev.na) + bcount(o.pl.na) + bcount(o.assets.na);
  assert o.metCount <= 3;
  assert bcount(h1) + bcount(h2) + bcount(h3) + bcount(h4) + bcount(h5) <= o.aggAnswered;
  assert o.aggAnswered <= bcount(h1) + bcount(h2) + bcount(h3) + bcount(h4) + bcount(h5);
  assert o.mgmtRequired == (bcount(h1) + bcount(h2) + bcount(h3) + bcount(h4) + bcount(h5) < 5);
  assert bcount(h1 && v1) + bcount(h2 && v2) + bcount(h3 && v3) + bcount(h4 && v4) + bcount(h5 && v5) <= o.aggMet;
  assert o.aggMet <= bcount(h1 && v1) + bcount(h2 && v2) + bcount(h3 && v3) + bcount(h4 && v4) + bcount(h5 && v5);
  assert o.aggMet <= o.aggAnswered;
  assert o.majorityMet == (2 * o.aggMet > 5);
  assert o.segCountHas == sch;
  assert !o.segCountHas || o.segCount <= sc;
  assert !o.segCountHas || sc <= o.segCount;
  assert o.practicalAdvised == (sch && sc > 10.0);
  assert o.thresholdPct == 10;
  assert o.coverageThresholdPct == 75;
}
