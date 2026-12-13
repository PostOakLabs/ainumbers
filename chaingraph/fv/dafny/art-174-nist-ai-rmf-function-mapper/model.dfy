// Target: art-174-nist-ai-rmf-function-mapper
// Machine-checked model over exact rationals.
//
//
// Model of compute(pp) over exact rationals: Dafny `real` IS the rationals.
// Scores and overall are `real`; control counts, gap indices and totals are
// `int`. NO float types. The twin driver classifies each evidence[field] to a
// strict boolean present[i] = (evidence[field] === true) and passes a seq<bool>
// of length 17; all string/default handling stays in the driver.
// Math.round over exact reals is floor(v + 1/2): scoreOf/roundOverall are
// opaque so the exactness lemmas are load-bearing. bandOf is opaque so the
// four-way decision table lemma is load-bearing.
// Proven properties over exact rationals.

const TOTAL_CONTROLS: int := 17

function countTrue(b: seq<bool>, lo: int, n: int): int
  requires 0 <= lo && 0 <= n && lo + n <= |b|
  decreases n
{
  if n == 0 then 0
  else (if b[lo] then 1 else 0) + countTrue(b, lo + 1, n - 1)
}

function gapIdx(b: seq<bool>, lo: int, n: int): seq<int>
  requires 0 <= lo && 0 <= n && lo + n <= |b|
  decreases n
{
  if n == 0 then []
  else (if b[lo] then [] else [lo]) + gapIdx(b, lo + 1, n - 1)
}

function {:opaque} scoreOf(p: int, n: int): real
  requires n > 0
{
  (((p as real) * 100.0 / (n as real)) + 0.5).Floor as real
}

function scoreSum(b: seq<bool>): real
  requires |b| == 17
{
  scoreOf(countTrue(b, 0, 5), 5) + scoreOf(countTrue(b, 5, 4), 4)
  + scoreOf(countTrue(b, 9, 4), 4) + scoreOf(countTrue(b, 13, 4), 4)
}

function {:opaque} roundOverall(s: real): real
{
  ((s / 4.0 + 0.5).Floor as real)
}

function overallOf(b: seq<bool>): real
  requires |b| == 17
{
  roundOverall(scoreSum(b))
}

function {:opaque} bandOf(o: real): seq<char>
{
  if o < 25.0 then "Minimal"
  else if o < 50.0 then "Partial"
  else if o < 75.0 then "Substantial"
  else "Comprehensive"
}

datatype Out = Out(
  overall: real,
  band: seq<char>,
  scoreG: real, scoreM: real, scoreMeas: real, scoreMan: real,
  presentG: int, presentM: int, presentMeas: int, presentMan: int,
  totalG: int, totalM: int, totalMeas: int, totalMan: int,
  gapsG: seq<int>, gapsM: seq<int>, gapsMeas: seq<int>, gapsMan: seq<int>,
  allGaps: seq<int>,
  totalControls: int,
  controlsPresent: int
)

function outOf(b: seq<bool>): Out
  requires |b| == 17
{
  var pg := countTrue(b, 0, 5);
  var pm := countTrue(b, 5, 4);
  var pme := countTrue(b, 9, 4);
  var pan := countTrue(b, 13, 4);
  var gg := gapIdx(b, 0, 5);
  var gm := gapIdx(b, 5, 4);
  var gme := gapIdx(b, 9, 4);
  var gan := gapIdx(b, 13, 4);
  var ov := overallOf(b);
  Out(ov, bandOf(ov), scoreOf(pg, 5), scoreOf(pm, 4), scoreOf(pme, 4), scoreOf(pan, 4),
      pg, pm, pme, pan, 5, 4, 4, 4, gg, gm, gme, gan,
      gg + gm + gme + gan, 17, 17 - |gg + gm + gme + gan|)
}

lemma CountTrueBounds(b: seq<bool>, lo: int, n: int)
  requires 0 <= lo && 0 <= n && lo + n <= |b|
  ensures 0 <= countTrue(b, lo, n) <= n
  decreases n
{
  if n > 0 {
    CountTrueBounds(b, lo + 1, n - 1);
  }
}

lemma Score5Exact(p: int)
  requires 0 <= p <= 5
  ensures scoreOf(p, 5) == (p * 20) as real
{
  reveal scoreOf();
  var k := p * 20;
  assert (p as real) * 100.0 / 5.0 == k as real;
  assert ((k as real) + 0.5) < (k + 1) as real;
  assert ((k as real) + 0.5).Floor == k;
}

lemma Score4Exact(p: int)
  requires 0 <= p <= 4
  ensures scoreOf(p, 4) == (p * 25) as real
{
  reveal scoreOf();
  var k := p * 25;
  assert (p as real) * 100.0 / 4.0 == k as real;
  assert ((k as real) + 0.5) < (k + 1) as real;
  assert ((k as real) + 0.5).Floor == k;
}

lemma OverallBounds(b: seq<bool>)
  requires |b| == 17
  ensures 0.0 <= overallOf(b) <= 100.0
{
  var pg := countTrue(b, 0, 5);
  var pm := countTrue(b, 5, 4);
  var pme := countTrue(b, 9, 4);
  var pan := countTrue(b, 13, 4);
  CountTrueBounds(b, 0, 5);
  CountTrueBounds(b, 5, 4);
  CountTrueBounds(b, 9, 4);
  CountTrueBounds(b, 13, 4);
  Score5Exact(pg);
  Score4Exact(pm);
  Score4Exact(pme);
  Score4Exact(pan);
  assert scoreSum(b) == (pg * 20) as real + (pm * 25) as real + (pme * 25) as real + (pan * 25) as real;
  assert 0.0 <= scoreSum(b) <= 400.0;
  reveal roundOverall();
  var v := scoreSum(b) / 4.0;
  assert 0.0 <= v <= 100.0;
  var f := (v + 0.5).Floor;
  assert (f as real) <= v + 0.5;
  assert (f as real) > v - 0.5;
  assert f >= 0 && f <= 100;
  assert overallOf(b) == f as real;
}

lemma BandDecisionTable(o: real)
  ensures (bandOf(o) == "Minimal" <==> o < 25.0) &&
          (bandOf(o) == "Partial" <==> (25.0 <= o && o < 50.0)) &&
          (bandOf(o) == "Substantial" <==> (50.0 <= o && o < 75.0)) &&
          (bandOf(o) == "Comprehensive" <==> o >= 75.0)
  ensures (o < 25.0) || (25.0 <= o && o < 50.0) || (50.0 <= o && o < 75.0) || (75.0 <= o)
  ensures !((o < 25.0) && (25.0 <= o))
  ensures !((o < 50.0) && (50.0 <= o))
  ensures !((o < 75.0) && (75.0 <= o))
{
  reveal bandOf();
}

method TwinCompute(present: seq<bool>) returns (o: Out)
  requires |present| == 17
  // SPEC S1
  ensures o.overall == overallOf(present)
  // SPEC S2
  ensures o.band == bandOf(overallOf(present))
  // SPEC S3
  ensures o.scoreG == scoreOf(countTrue(present, 0, 5), 5)
  // SPEC S4
  ensures o.scoreM == scoreOf(countTrue(present, 5, 4), 4)
  // SPEC S5
  ensures o.scoreMeas == scoreOf(countTrue(present, 9, 4), 4)
  // SPEC S6
  ensures o.scoreMan == scoreOf(countTrue(present, 13, 4), 4)
  // SPEC S7
  ensures o.presentG == countTrue(present, 0, 5)
  // SPEC S8
  ensures o.presentM == countTrue(present, 5, 4)
  // SPEC S9
  ensures o.presentMeas == countTrue(present, 9, 4)
  // SPEC S10
  ensures o.presentMan == countTrue(present, 13, 4)
  // SPEC S11
  ensures o.totalG == 5
  // SPEC S12
  ensures o.totalM == 4
  // SPEC S13
  ensures o.totalMeas == 4
  // SPEC S14
  ensures o.totalMan == 4
  // SPEC S15
  ensures o.gapsG == gapIdx(present, 0, 5)
  // SPEC S16
  ensures o.gapsM == gapIdx(present, 5, 4)
  // SPEC S17
  ensures o.gapsMeas == gapIdx(present, 9, 4)
  // SPEC S18
  ensures o.gapsMan == gapIdx(present, 13, 4)
  // SPEC S19
  ensures o.allGaps == o.gapsG + o.gapsM + o.gapsMeas + o.gapsMan
  // SPEC S20
  ensures o.totalControls == 17
  // SPEC S21
  ensures o.controlsPresent == 17 - |o.allGaps|
  // SPEC S22
  ensures (o.band == "Minimal") <==> o.overall < 25.0
  // SPEC S23
  ensures (o.band == "Partial") <==> (25.0 <= o.overall && o.overall < 50.0)
  // SPEC S24
  ensures (o.band == "Substantial") <==> (50.0 <= o.overall && o.overall < 75.0)
  // SPEC S25
  ensures (o.band == "Comprehensive") <==> o.overall >= 75.0
  // Additional proven property.
  ensures 0.0 <= o.overall && o.overall <= 100.0
{
  var ov := overallOf(present);
  OverallBounds(present);
  BandDecisionTable(ov);
  o := outOf(present);
}

// Postcondition consumer: re-asserts every reconciled property from TwinCompute.
//
method TwinPostconditionConsumer(present: seq<bool>)
  requires |present| == 17
{
  var o := TwinCompute(present);
  BandDecisionTable(o.overall);
  assert o.overall == overallOf(present);
  assert o.band == bandOf(overallOf(present));
  assert o.scoreG == scoreOf(countTrue(present, 0, 5), 5);
  assert o.scoreM == scoreOf(countTrue(present, 5, 4), 4);
  assert o.scoreMeas == scoreOf(countTrue(present, 9, 4), 4);
  assert o.scoreMan == scoreOf(countTrue(present, 13, 4), 4);
  assert o.presentG == countTrue(present, 0, 5);
  assert o.presentM == countTrue(present, 5, 4);
  assert o.presentMeas == countTrue(present, 9, 4);
  assert o.presentMan == countTrue(present, 13, 4);
  assert o.totalG == 5;
  assert o.totalM == 4;
  assert o.totalMeas == 4;
  assert o.totalMan == 4;
  assert o.gapsG == gapIdx(present, 0, 5);
  assert o.gapsM == gapIdx(present, 5, 4);
  assert o.gapsMeas == gapIdx(present, 9, 4);
  assert o.gapsMan == gapIdx(present, 13, 4);
  assert o.allGaps == o.gapsG + o.gapsM + o.gapsMeas + o.gapsMan;
  assert o.totalControls == 17;
  assert o.controlsPresent == 17 - |o.allGaps|;
  assert (o.band == "Minimal") <==> o.overall < 25.0;
  assert (o.band == "Partial") <==> (25.0 <= o.overall && o.overall < 50.0);
  assert (o.band == "Substantial") <==> (50.0 <= o.overall && o.overall < 75.0);
  assert (o.band == "Comprehensive") <==> o.overall >= 75.0;
  assert 0.0 <= o.overall && o.overall <= 100.0;
}
