// Target: art-336-compute-ltv-ratios
// Mechanical proof model; no human wrote the spec.
// Money inputs are post-normalisation decimals resolved by the driver.
// Rounding is half-up to two decimal places, applied once per ratio.

function minReal(a: real, b: real): real
{
  if a <= b then a else b
}

function roundHundredths(x: real): int
  requires x >= 0.0
{
  (x * 100.0 + 0.5).Floor
}

function roundTo2(x: real): real
  requires x >= 0.0
{
  (roundHundredths(x) as real) / 100.0
}

function valueFor(appraised: real, sales: real, refinance: bool): real
{
  if refinance then appraised
  else if sales > 0.0 then minReal(appraised, sales)
  else appraised
}

function ratioPct(numerator: real, valueUsed: real, zeroValue: bool): real
  requires numerator >= 0.0
  requires valueUsed >= 0.0
  requires !zeroValue ==> valueUsed > 0.0
{
  if zeroValue then 0.0 else roundTo2(numerator / valueUsed * 100.0)
}

datatype Out = Out(
  transaction_type: seq<char>,
  value_used: real,
  zero_value: bool,
  ltv_pct: real,
  cltv_pct: real,
  hcltv_pct: real,
  appraised: real,
  sales: real,
  first: real,
  sub: real,
  heloc: real
)

lemma RoundingAndValueBasics()
  ensures valueFor(500000.0, 490000.0, false) == 490000.0
  ensures valueFor(400000.0, 0.0, true) == 400000.0
  ensures roundTo2(80.005) == 80.01
  ensures roundTo2(82.5) == 82.5
{
}

method TwinCompute(
  appraised: real, sales: real, first: real, sub: real, heloc: real,
  refinance: bool
) returns (o: Out)
  requires appraised >= 0.0 && sales >= 0.0 && first >= 0.0
  requires sub >= 0.0 && heloc >= 0.0
  // SPEC S1
  ensures o.transaction_type == (if refinance then "refinance" else "purchase")
  // SPEC S2
  ensures o.value_used == valueFor(appraised, sales, refinance)
  // SPEC S3
  ensures o.zero_value == (o.value_used <= 0.0)
  // SPEC S4
  ensures o.ltv_pct == ratioPct(first, o.value_used, o.zero_value)
  // SPEC S5
  ensures o.cltv_pct == ratioPct(first + sub, o.value_used, o.zero_value)
  // SPEC S6
  ensures o.hcltv_pct == ratioPct(first + sub + heloc, o.value_used, o.zero_value)
  // SPEC S7
  ensures o.appraised == roundTo2(appraised) && o.sales == roundTo2(sales) && o.first == roundTo2(first) && o.sub == roundTo2(sub) && o.heloc == roundTo2(heloc)
{
  var used := valueFor(appraised, sales, refinance);
  var zero := used <= 0.0;
  o := Out(if refinance then "refinance" else "purchase", used, zero,
    ratioPct(first, used, zero), ratioPct(first + sub, used, zero),
    ratioPct(first + sub + heloc, used, zero),
    roundTo2(appraised), roundTo2(sales), roundTo2(first), roundTo2(sub), roundTo2(heloc));
}

method AssertSpec(
  appraised: real, sales: real, first: real, sub: real, heloc: real,
  refinance: bool
)
  requires appraised >= 0.0 && sales >= 0.0 && first >= 0.0
  requires sub >= 0.0 && heloc >= 0.0
{
  var o := TwinCompute(appraised, sales, first, sub, heloc, refinance);
  assert o.transaction_type == (if refinance then "refinance" else "purchase");
  assert o.value_used == valueFor(appraised, sales, refinance);
  assert o.zero_value == (o.value_used <= 0.0);
  assert o.ltv_pct == ratioPct(first, o.value_used, o.zero_value);
  assert o.cltv_pct == ratioPct(first + sub, o.value_used, o.zero_value);
  assert o.hcltv_pct == ratioPct(first + sub + heloc, o.value_used, o.zero_value);
  assert o.appraised == roundTo2(appraised) && o.sales == roundTo2(sales) && o.first == roundTo2(first) && o.sub == roundTo2(sub) && o.heloc == roundTo2(heloc);
  RoundingAndValueBasics();
}
