// Target: art-362-compute-raroc-loan-price
// Dafny model. Model of compute(pp) over exact reals, bools and seq<char>.
// NO float types anywhere. All inputs are POST-CLAMP by the driver.
// ecap_airb and break_even_bps_in are driver-resolved float64 approximations of
// the Vasicek/normal-quantile block and the break-even bisection; the SA EC
// bucket table and every algebraic output are decided here over exact reals.

function minReal(a: real, b: real): real
{
  if a <= b then a else b
}

function maxReal(a: real, b: real): real
{
  if a >= b then a else b
}

function riskWeight(pdD: real): real
{
  if pdD < 0.0007 then 0.2
  else if pdD < 0.002 then 0.5
  else if pdD < 0.005 then 0.75
  else if pdD < 0.02 then 1.0
  else 1.5
}

function saEcap(drawn: real, pdD: real, bufferBps: real): real
{
  drawn * riskWeight(pdD) * (0.08 + bufferBps / 10000.0)
}

lemma RiskWeightBuckets()
  ensures riskWeight(0.0006) == 0.2
  ensures riskWeight(0.0019) == 0.5
  ensures riskWeight(0.0049) == 0.75
  ensures riskWeight(0.015) == 1.0
  ensures riskWeight(0.03) == 1.5
{
}

lemma SaEcapSeededVector()
  ensures saEcap(18.0, 0.015, 200.0) == 1.8
{
}

lemma MinCapsAt999()
  ensures minReal(1200.0, 999.0) == 999.0
  ensures minReal(28.0, 999.0) == 28.0
{
}

datatype Out = Out(
  drawn: real,
  undrawn: real,
  revenue: real,
  expected_loss: real,
  funding_cost: real,
  op_cost: real,
  net_before_tax: real,
  net_after_tax: real,
  ecap: real,
  raroc_raw: real,
  raroc_pct: real,
  value_creating: bool,
  value_spread: real,
  break_even_gap: real
)

method TwinCompute(
  ead: real, tenor: real, margin_bps: real, benchmark_rate_pct: real,
  arrangement_fee_bps: real, commitment_fee_bps: real, utilization_pct: real,
  pd_pct: real, lgd_pct: real, capital_approach: seq<char>,
  capital_buffer_bps: real, hurdle_rate_pct: real, cost_of_funds_pct: real,
  operating_cost_kusd: real, tax_rate_pct: real,
  ecap_airb: real, break_even_bps_in: real
) returns (o: Out)
  requires 0.0 < tenor && hurdle_rate_pct <= 999.0
  // SPEC S1
  ensures o.drawn == ead * (utilization_pct / 100.0)
  // SPEC S2
  ensures o.undrawn == ead * (1.0 - utilization_pct / 100.0)
  // SPEC S3
  ensures o.revenue == o.drawn * (margin_bps / 10000.0 + benchmark_rate_pct / 100.0)
                       + (arrangement_fee_bps / 10000.0) * ead / maxReal(tenor, 0.25)
                       + (commitment_fee_bps / 10000.0) * o.undrawn
  // SPEC S4
  ensures o.expected_loss == (pd_pct / 100.0) * (lgd_pct / 100.0) * o.drawn
  // SPEC S5
  ensures o.funding_cost == o.drawn * (cost_of_funds_pct / 100.0)
  // SPEC S6
  ensures o.op_cost == operating_cost_kusd / 1000.0
  // SPEC S7
  ensures o.net_before_tax == o.revenue - o.expected_loss - o.funding_cost - o.op_cost
  // SPEC S8
  ensures o.net_after_tax == o.net_before_tax * (1.0 - tax_rate_pct / 100.0)
  // SPEC S9
  ensures o.ecap == (if capital_approach == "sa" then saEcap(o.drawn, pd_pct / 100.0, capital_buffer_bps) else ecap_airb)
  // SPEC S10
  ensures o.raroc_raw == (if o.ecap > 0.0 then o.net_after_tax / o.ecap * 100.0 else (if o.net_after_tax > 0.0 then 999.0 else 0.0))
  // SPEC S11
  ensures o.raroc_pct == minReal(o.raroc_raw, 999.0)
  // SPEC S12
  ensures o.value_creating == (o.raroc_raw >= hurdle_rate_pct)
  // SPEC S13
  ensures o.value_spread == o.raroc_pct - hurdle_rate_pct
  // SPEC S14
  ensures o.break_even_gap == break_even_bps_in - margin_bps
  // SPEC S15
  ensures o.value_creating ==> o.raroc_pct >= hurdle_rate_pct
{
  var pdD := pd_pct / 100.0;
  var lgdD := lgd_pct / 100.0;
  var drawn := ead * (utilization_pct / 100.0);
  var undrawn := ead * (1.0 - utilization_pct / 100.0);
  var arrFee := (arrangement_fee_bps / 10000.0) * ead / maxReal(tenor, 0.25);
  var commitFee := (commitment_fee_bps / 10000.0) * undrawn;
  var revenue := drawn * (margin_bps / 10000.0 + benchmark_rate_pct / 100.0) + arrFee + commitFee;
  var el := pdD * lgdD * drawn;
  var fc := drawn * (cost_of_funds_pct / 100.0);
  var op := operating_cost_kusd / 1000.0;
  var nbt := revenue - el - fc - op;
  var netAfter := nbt * (1.0 - tax_rate_pct / 100.0);
  var ec := if capital_approach == "sa" then saEcap(drawn, pdD, capital_buffer_bps) else ecap_airb;
  var rr := if ec > 0.0 then netAfter / ec * 100.0 else (if netAfter > 0.0 then 999.0 else 0.0);
  var clipped := minReal(rr, 999.0);
  o := Out(drawn, undrawn, revenue, el, fc, op, nbt, netAfter, ec, rr, clipped,
           rr >= hurdle_rate_pct, clipped - hurdle_rate_pct, break_even_bps_in - margin_bps);
}

method AssertSpec(
  ead: real, tenor: real, margin_bps: real, benchmark_rate_pct: real,
  arrangement_fee_bps: real, commitment_fee_bps: real, utilization_pct: real,
  pd_pct: real, lgd_pct: real, capital_approach: seq<char>,
  capital_buffer_bps: real, hurdle_rate_pct: real, cost_of_funds_pct: real,
  operating_cost_kusd: real, tax_rate_pct: real,
  ecap_airb: real, break_even_bps_in: real
)
  requires 0.0 < tenor && hurdle_rate_pct <= 999.0
{
  var o := TwinCompute(ead, tenor, margin_bps, benchmark_rate_pct,
                       arrangement_fee_bps, commitment_fee_bps, utilization_pct,
                       pd_pct, lgd_pct, capital_approach, capital_buffer_bps,
                       hurdle_rate_pct, cost_of_funds_pct, operating_cost_kusd,
                       tax_rate_pct, ecap_airb, break_even_bps_in);
  assert o.drawn == ead * (utilization_pct / 100.0);
  assert o.undrawn == ead * (1.0 - utilization_pct / 100.0);
  assert o.revenue == o.drawn * (margin_bps / 10000.0 + benchmark_rate_pct / 100.0)
                     + (arrangement_fee_bps / 10000.0) * ead / maxReal(tenor, 0.25)
                     + (commitment_fee_bps / 10000.0) * o.undrawn;
  assert o.expected_loss == (pd_pct / 100.0) * (lgd_pct / 100.0) * o.drawn;
  assert o.funding_cost == o.drawn * (cost_of_funds_pct / 100.0);
  assert o.op_cost == operating_cost_kusd / 1000.0;
  assert o.net_before_tax == o.revenue - o.expected_loss - o.funding_cost - o.op_cost;
  assert o.net_after_tax == o.net_before_tax * (1.0 - tax_rate_pct / 100.0);
  assert o.ecap == (if capital_approach == "sa" then saEcap(o.drawn, pd_pct / 100.0, capital_buffer_bps) else ecap_airb);
  assert o.raroc_raw == (if o.ecap > 0.0 then o.net_after_tax / o.ecap * 100.0 else (if o.net_after_tax > 0.0 then 999.0 else 0.0));
  assert o.raroc_pct == minReal(o.raroc_raw, 999.0);
  assert o.value_creating == (o.raroc_raw >= hurdle_rate_pct);
  assert o.value_spread == o.raroc_pct - hurdle_rate_pct;
  assert o.break_even_gap == break_even_bps_in - margin_bps;
  assert o.value_creating ==> o.raroc_pct >= hurdle_rate_pct;
  RiskWeightBuckets();
  assert riskWeight(0.0006) == 0.2;
  assert riskWeight(0.0019) == 0.5;
  assert riskWeight(0.0049) == 0.75;
  assert riskWeight(0.015) == 1.0;
  assert riskWeight(0.03) == 1.5;
  SaEcapSeededVector();
  assert saEcap(18.0, 0.015, 200.0) == 1.8;
  MinCapsAt999();
  assert minReal(1200.0, 999.0) == 999.0;
  assert minReal(28.0, 999.0) == 28.0;
  var d := TwinCompute(20.0, 3.0, 400.0, 5.25, 75.0, 25.0, 90.0, 1.5, 45.0,
                       "sa", 200.0, 12.0, 5.0, 80.0, 25.0, 0.0, 300.0);
  assert d.drawn == 18.0;
  assert d.ecap == 1.8;
  assert d.value_creating == true;
  assert d.break_even_gap == -100.0;
}
