// Target: art-706-yield-curve-gspread
// Mechanical proof model; no human wrote the spec.
// The driver validates the curve, selects the section containing the bond
// Mechanical proof model; no human wrote the spec.
// rounds the benchmark yield and G-spread half-up to six decimals.

function linearYield(x0: real, y0: real, x1: real, y1: real, x: real): real
  requires x1 > x0
{
  y0 + (y1 - y0) * (x - x0) / (x1 - x0)
}

function roundMicro(x: real): int
  requires x >= 0.0
{
  (x * 1000000.0 + 0.5).Floor
}

function round6(x: real): real
{
  if x >= 0.0 then (roundMicro(x) as real) / 1000000.0
  else -((roundMicro(-x) as real) / 1000000.0)
}

datatype Out = Out(
  benchmark_yield: real,
  g_spread_bp: real
)

lemma LinearAndRoundingBasics()
  ensures linearYield(2.0, 4.0, 5.0, 4.5, 5.0) == 4.5
  ensures linearYield(2.0, 4.0, 5.0, 4.5, 3.5) == 4.25
  ensures round6(4.25) == 4.25
  ensures round6(-0.0000005) == -0.000001
{
}

method TwinCompute(x0: real, y0: real, x1: real, y1: real, x: real, bond_yield: real) returns (o: Out)
  requires x1 > x0
  requires x0 <= x <= x1
  // SPEC S1
  ensures o.benchmark_yield == linearYield(x0, y0, x1, y1, x)
  // SPEC S2
  ensures o.g_spread_bp == round6((bond_yield - o.benchmark_yield) * 100.0)
{
  var y := linearYield(x0, y0, x1, y1, x);
  o := Out(y, round6((bond_yield - y) * 100.0));
}

method AssertSpec(x0: real, y0: real, x1: real, y1: real, x: real, bond_yield: real)
  requires x1 > x0
  requires x0 <= x <= x1
{
  var o := TwinCompute(x0, y0, x1, y1, x, bond_yield);
  assert o.benchmark_yield == linearYield(x0, y0, x1, y1, x);
  assert o.g_spread_bp == round6((bond_yield - o.benchmark_yield) * 100.0);
  LinearAndRoundingBasics();
}
