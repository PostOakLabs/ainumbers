// Target: art-433-call-report-rcr-capital
// Dafny model. Model of compute(pp) over exact rationals.
// Dafny `real` IS the rationals. Money and rates are real, compared as exact
// values after the kernel's round-half-up steps, never as floats. NO float
// types anywhere. round2 is Math.round(v*100)/100 expressed as
// floor(v*100+1/2)/100; round6 is the same at 1e6.

function round2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

function round6(v: real): real
{
  ((v * 1000000.0 + 0.5).Floor as real) / 1000000.0
}

function pct(n: real, d: real): real
{
  if d > 0.0 then round6(n / d) else 0.0
}

lemma Round2Nonneg(x: real)
  requires x >= 0.0
  ensures round2(x) >= 0.0
{
  assert (x * 100.0 + 0.5).Floor >= 0;
}

lemma Round6Nonneg(x: real)
  requires x >= 0.0
  ensures round6(x) >= 0.0
{
  assert (x * 1000000.0 + 0.5).Floor >= 0;
}

lemma PctNonneg(n: real, d: real)
  requires n >= 0.0
  ensures pct(n, d) >= 0.0
{
  if d > 0.0 {
    Round6Nonneg(n / d);
  }
}

lemma Round2OfCents(k: int)
  ensures round2((k as real) / 100.0) == (k as real) / 100.0
{
  assert (((k as real) / 100.0) * 100.0 + 0.5).Floor == k;
}

lemma Round6OfMillionths(k: int)
  ensures round6((k as real) / 1000000.0) == (k as real) / 1000000.0
{
  assert (((k as real) / 1000000.0) * 1000000.0 + 0.5).Floor == k;
}

lemma PctZeroWhenDenominatorNonpositive(n: real, d: real)
  requires d <= 0.0
  ensures pct(n, d) == 0.0
{
}

datatype Out = Out(
  cet1_r: real,
  additional_r: real,
  tier1_r: real,
  tier2_r: real,
  total_capital_r: real,
  rwa_r: real,
  leverage_r: real,
  cet1_ratio: real,
  tier1_ratio: real,
  total_ratio: real,
  slr: real,
  required_slr: real,
  eslr_applicable: bool,
  eslr_pass: bool,
  cet1_pass: bool,
  tier1_pass: bool,
  total_pass: bool,
  slr_pass: bool,
  flag_rwa_nonpositive: bool,
  flag_tier1_lt_cet1: bool,
  flag_total_lt_tier1: bool
)

method TwinCompute(
  cet1: real, additional: real, tier1: real, tier2: real,
  rwa: real, leverage: real,
  cet1Min: real, tier1Min: real, totalMin: real, slrMin: real,
  eslrBuffer: real, isGsib: bool
) returns (o: Out)
  // SPEC S1
  ensures o.cet1_r == round2(cet1)
  // SPEC S2
  ensures o.additional_r == round2(additional)
  // SPEC S3
  ensures o.tier1_r == round2(tier1)
  // SPEC S4
  ensures o.tier2_r == round2(tier2)
  // SPEC S5
  ensures o.total_capital_r == round2(tier1 + tier2)
  // SPEC S6
  ensures o.rwa_r == round2(rwa)
  // SPEC S7
  ensures o.leverage_r == round2(leverage)
  // SPEC S8
  ensures o.cet1_ratio == pct(cet1, rwa)
  // SPEC S9
  ensures o.tier1_ratio == pct(tier1, rwa)
  // SPEC S10
  ensures o.total_ratio == pct(o.total_capital_r, rwa)
  // SPEC S11
  ensures o.slr == pct(tier1, leverage)
  // SPEC S12
  ensures o.eslr_applicable == isGsib
  // SPEC S13
  ensures o.required_slr == round6(slrMin + eslrBuffer)
  // SPEC S14
  ensures o.cet1_pass == (o.cet1_ratio >= cet1Min)
  // SPEC S15
  ensures o.tier1_pass == (o.tier1_ratio >= tier1Min)
  // SPEC S16
  ensures o.total_pass == (o.total_ratio >= totalMin)
  // SPEC S17
  ensures o.slr_pass == (o.slr >= slrMin)
  // SPEC S18
  ensures o.eslr_pass == (!isGsib || o.slr >= o.required_slr)
  // SPEC S19
  ensures o.flag_rwa_nonpositive == (rwa <= 0.0)
  // SPEC S20
  ensures o.flag_tier1_lt_cet1 == (tier1 < cet1)
  // SPEC S21
  ensures o.flag_total_lt_tier1 == (o.total_capital_r < tier1)
  // SPEC S22
  ensures !isGsib ==> o.eslr_pass
  // SPEC S23
  ensures o.flag_rwa_nonpositive ==> (o.cet1_ratio == 0.0 && o.tier1_ratio == 0.0)
  // SPEC S24
  ensures o.flag_rwa_nonpositive ==> o.total_ratio <= 0.0
{
  if rwa <= 0.0 {
    PctZeroWhenDenominatorNonpositive(cet1, rwa);
    PctZeroWhenDenominatorNonpositive(tier1, rwa);
  }
  var cap: real := round2(tier1 + tier2);
  var c1: real := pct(cet1, rwa);
  var t1: real := pct(tier1, rwa);
  var tc: real := pct(cap, rwa);
  var sl: real := pct(tier1, leverage);
  var req: real := round6(slrMin + eslrBuffer);
  var eg: bool := !isGsib || sl >= req;
  o := Out(round2(cet1), round2(additional), round2(tier1), round2(tier2), cap,
           round2(rwa), round2(leverage), c1, t1, tc, sl, req, isGsib, eg,
           c1 >= cet1Min, t1 >= tier1Min, tc >= totalMin, sl >= slrMin,
           rwa <= 0.0, tier1 < cet1, cap < tier1);
}

method AssertSpec()
{
  var o := TwinCompute(60.0, 5.0, 65.0, 10.0, 500.0, 1600.0,
                       0.045, 0.06, 0.08, 0.03, 0.02, true);
  assert o.cet1_r == round2(60.0);
  assert o.additional_r == round2(5.0);
  assert o.tier2_r == round2(10.0);
  assert o.rwa_r == round2(500.0);
  assert o.leverage_r == round2(1600.0);
  assert o.flag_tier1_lt_cet1 == (65.0 < 60.0);
  assert o.flag_total_lt_tier1 == (o.total_capital_r < 65.0);
  Round2OfCents(6500);
  Round2OfCents(7500);
  assert o.tier1_r == 65.0;
  assert o.total_capital_r == 75.0;
  assert 60.0 / 500.0 == (120000 as real) / 1000000.0;
  assert 65.0 / 500.0 == (130000 as real) / 1000000.0;
  assert 75.0 / 500.0 == (150000 as real) / 1000000.0;
  assert 65.0 / 1600.0 == (40625 as real) / 1000000.0;
  assert 0.03 + 0.02 == (50000 as real) / 1000000.0;
  Round6OfMillionths(120000);
  Round6OfMillionths(130000);
  Round6OfMillionths(150000);
  Round6OfMillionths(40625);
  Round6OfMillionths(50000);
  assert o.cet1_ratio == 0.12;
  assert o.tier1_ratio == 0.13;
  assert o.total_ratio == 0.15;
  assert o.slr == 0.040625;
  assert o.required_slr == 0.05;
  assert o.cet1_pass == true;
  assert o.tier1_pass == true;
  assert o.total_pass == true;
  assert o.slr_pass == true;
  assert o.eslr_pass == false;
  var nonGsib := TwinCompute(60.0, 5.0, 65.0, 10.0, 500.0, 1600.0,
                             0.045, 0.06, 0.08, 0.03, 0.02, false);
  assert nonGsib.eslr_applicable == false;
  assert nonGsib.eslr_pass == true;
  var zeroRwa := TwinCompute(60.0, 5.0, 65.0, 10.0, 0.0, 1600.0,
                             0.045, 0.06, 0.08, 0.03, 0.0, false);
  assert zeroRwa.flag_rwa_nonpositive == true;
  assert zeroRwa.cet1_ratio == 0.0;
  assert zeroRwa.tier1_ratio == 0.0;
}
