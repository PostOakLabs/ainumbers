// Target: art-366-price-embedded-insurance
//
// Exact-real model of compute(pp). Money, rates and amounts are `real`; counters
// are `int` (none occur here); no float types anywhere. round2(v) is the exact
// rational floor(v*100 + 1/2)/100, matching JS Math.round(v*100)/100 at output.
// Inputs are post-safeNum finite reals; the twin driver performs the JS
// Number() defaulting. No timestamps occur in this kernel.
// Clause ids S1-S14 are AGREED in spec-reconciled.md.

function {:opaque} round2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma MulLeMonoLeft(c: real, a: real, b: real)
  requires c >= 0.0
  requires a <= b
  ensures c * a <= c * b
{
  assert c * b - c * a == c * (b - a);
  assert c * (b - a) >= 0.0;
}

lemma MulNonneg(a: real, b: real)
  requires a >= 0.0
  requires b >= 0.0
  ensures a * b >= 0.0
{
  assert a * b == b * a;
  MulLeMonoLeft(b, 0.0, a);
}

lemma Div100Nonneg(x: real)
  requires x >= 0.0
  ensures x / 100.0 >= 0.0
{
  assert x / 100.0 == x * (1.0 / 100.0);
  assert 1.0 / 100.0 > 0.0;
  MulNonneg(x, 1.0 / 100.0);
}

lemma Round2Nonneg(x: real)
  requires x >= 0.0
  ensures round2(x) >= 0.0
{
  reveal round2();
  assert x * 100.0 >= 0.0;
  assert x * 100.0 + 0.5 >= 0.5;
  assert (x * 100.0 + 0.5).Floor >= 0;
}

lemma Round2Upper(x: real)
  ensures round2(x) <= x + 0.005
{
  reveal round2();
  var m := (x * 100.0 + 0.5).Floor;
  assert (m as real) <= x * 100.0 + 0.5;
}

lemma Round2Mono(a: real, b: real)
  requires a <= b
  ensures round2(a) <= round2(b)
{
  reveal round2();
  assert a * 100.0 + 0.5 <= b * 100.0 + 0.5;
  FloorMono(a * 100.0 + 0.5, b * 100.0 + 0.5);
}

method TwinCompute(item_value: real, premium_pct: real, attach_rate_pct: real, monthly_tx: real, loss_ratio_pct: real, commission_pct: real, opex_pct: real, reins_pct: real) returns (per_tx_premium: real, monthly_gwp: real, annual_gwp: real, net_written_premium: real, expected_losses: real, commission_cost: real, opex_cost: real, underwriting_profit: real, combined_ratio_pct: real, expense_ratio_pct: real, breakeven_loss_ratio_pct: real)
  // SPEC S1
  ensures per_tx_premium == round2(item_value * (premium_pct / 100.0))
  // SPEC S2
  ensures monthly_gwp == round2((item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx)
  // SPEC S3
  ensures annual_gwp == round2((item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0)
  // SPEC S4
  ensures net_written_premium == round2((item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (1.0 - reins_pct / 100.0))
  // SPEC S5
  ensures expected_losses == round2(((item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (1.0 - reins_pct / 100.0)) * (loss_ratio_pct / 100.0))
  // SPEC S6
  ensures commission_cost == round2((item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (commission_pct / 100.0))
  // SPEC S7
  ensures opex_cost == round2((item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (opex_pct / 100.0))
  // SPEC S8
  ensures underwriting_profit == round2(((item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (1.0 - reins_pct / 100.0)) - ((item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (1.0 - reins_pct / 100.0)) * (loss_ratio_pct / 100.0) - (item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (commission_pct / 100.0) - (item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (opex_pct / 100.0))
  // SPEC S9
  ensures combined_ratio_pct == round2(loss_ratio_pct + commission_pct + opex_pct)
  // SPEC S10
  ensures expense_ratio_pct == round2(commission_pct + opex_pct)
  // SPEC S11
  ensures breakeven_loss_ratio_pct == round2(if (item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (1.0 - reins_pct / 100.0) > 0.0 then (((item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (1.0 - reins_pct / 100.0)) - (item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (commission_pct / 100.0) - (item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (opex_pct / 100.0)) / ((item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (1.0 - reins_pct / 100.0)) * 100.0 else 0.0)
  // SPEC S12
  ensures (item_value >= 0.0 && premium_pct >= 0.0) ==> per_tx_premium >= 0.0
  // SPEC S13
  ensures (commission_pct >= 0.0 && opex_pct >= 0.0) ==> expense_ratio_pct >= 0.0
  // SPEC S14
  ensures (loss_ratio_pct >= 0.0 && commission_pct >= 0.0 && opex_pct >= 0.0) ==> combined_ratio_pct >= 0.0
{
  var ePerTx := item_value * (premium_pct / 100.0);
  var eMonthly := (item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx;
  var eAnnual := (item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0;
  var eNwp := (item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (1.0 - reins_pct / 100.0);
  var eEl := ((item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (1.0 - reins_pct / 100.0)) * (loss_ratio_pct / 100.0);
  var eCc := (item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (commission_pct / 100.0);
  var eOc := (item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (opex_pct / 100.0);
  var eUw := ((item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (1.0 - reins_pct / 100.0)) - ((item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (1.0 - reins_pct / 100.0)) * (loss_ratio_pct / 100.0) - (item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (commission_pct / 100.0) - (item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (opex_pct / 100.0);
  var eBe := if eNwp > 0.0 then (eNwp - eCc - eOc) / eNwp * 100.0 else 0.0;

  per_tx_premium := round2(ePerTx);
  monthly_gwp := round2(eMonthly);
  annual_gwp := round2(eAnnual);
  net_written_premium := round2(eNwp);
  expected_losses := round2(eEl);
  commission_cost := round2(eCc);
  opex_cost := round2(eOc);
  underwriting_profit := round2(eUw);
  combined_ratio_pct := round2(loss_ratio_pct + commission_pct + opex_pct);
  expense_ratio_pct := round2(commission_pct + opex_pct);
  breakeven_loss_ratio_pct := round2(eBe);

  if item_value >= 0.0 && premium_pct >= 0.0 {
    Div100Nonneg(premium_pct);
    MulNonneg(item_value, premium_pct / 100.0);
    Round2Nonneg(ePerTx);
  }
  if commission_pct >= 0.0 && opex_pct >= 0.0 {
    Round2Nonneg(commission_pct + opex_pct);
  }
  if loss_ratio_pct >= 0.0 && commission_pct >= 0.0 && opex_pct >= 0.0 {
    Round2Nonneg(loss_ratio_pct + commission_pct + opex_pct);
  }
}

method SpecAssertions(item_value: real, premium_pct: real, attach_rate_pct: real, monthly_tx: real, loss_ratio_pct: real, commission_pct: real, opex_pct: real, reins_pct: real)
{
  var per_tx_premium, monthly_gwp, annual_gwp, net_written_premium, expected_losses, commission_cost, opex_cost, underwriting_profit, combined_ratio_pct, expense_ratio_pct, breakeven_loss_ratio_pct := TwinCompute(item_value, premium_pct, attach_rate_pct, monthly_tx, loss_ratio_pct, commission_pct, opex_pct, reins_pct);
  assert per_tx_premium == round2(item_value * (premium_pct / 100.0)); // SPEC S1
  assert monthly_gwp == round2((item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx); // SPEC S2
  assert annual_gwp == round2((item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0); // SPEC S3
  assert net_written_premium == round2((item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (1.0 - reins_pct / 100.0)); // SPEC S4
  assert expected_losses == round2(((item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (1.0 - reins_pct / 100.0)) * (loss_ratio_pct / 100.0)); // SPEC S5
  assert commission_cost == round2((item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (commission_pct / 100.0)); // SPEC S6
  assert opex_cost == round2((item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (opex_pct / 100.0)); // SPEC S7
  assert underwriting_profit == round2(((item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (1.0 - reins_pct / 100.0)) - ((item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (1.0 - reins_pct / 100.0)) * (loss_ratio_pct / 100.0) - (item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (commission_pct / 100.0) - (item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (opex_pct / 100.0)); // SPEC S8
  assert combined_ratio_pct == round2(loss_ratio_pct + commission_pct + opex_pct); // SPEC S9
  assert expense_ratio_pct == round2(commission_pct + opex_pct); // SPEC S10
  assert breakeven_loss_ratio_pct == round2(if (item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (1.0 - reins_pct / 100.0) > 0.0 then (((item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (1.0 - reins_pct / 100.0)) - (item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (commission_pct / 100.0) - (item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (opex_pct / 100.0)) / ((item_value * (premium_pct / 100.0)) * (attach_rate_pct / 100.0) * monthly_tx * 12.0 * (1.0 - reins_pct / 100.0)) * 100.0 else 0.0); // SPEC S11
  assert (item_value >= 0.0 && premium_pct >= 0.0) ==> per_tx_premium >= 0.0; // SPEC S12
  assert (commission_pct >= 0.0 && opex_pct >= 0.0) ==> expense_ratio_pct >= 0.0; // SPEC S13
  assert (loss_ratio_pct >= 0.0 && commission_pct >= 0.0 && opex_pct >= 0.0) ==> combined_ratio_pct >= 0.0; // SPEC S14
}
