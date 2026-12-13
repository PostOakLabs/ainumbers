# Proven properties

1. The model guarantees `o.drawn == ead * (utilization_pct / 100.0)`. Pins output_payload.drawn_musd before r2.
2. The model guarantees `o.undrawn == ead * (1.0 - utilization_pct / 100.0)`. Pins output_payload.undrawn_musd before r2.
3. The model guarantees `o.revenue == o.drawn * (margin_bps / 10000.0 + benchmark_rate_pct / 100.0) + (arrangement_fee_bps / 10000.0) * ead / maxReal(tenor, 0.25) + (commitment_fee_bps / 10000.0) * o.undrawn`.
4. The model guarantees `o.expected_loss == (pd_pct / 100.0) * (lgd_pct / 100.0) * o.drawn`. Pins output_payload.expected_loss_musd before r2.
5. The model guarantees `o.funding_cost == o.drawn * (cost_of_funds_pct / 100.0)`. Pins output_payload.funding_cost_musd before r2.
6. The model guarantees `o.op_cost == operating_cost_kusd / 1000.0`. Pins output_payload.operating_cost_musd before r2.
7. The model guarantees `o.net_before_tax == o.revenue - o.expected_loss - o.funding_cost - o.op_cost`. Pins output_payload.net_income_before_tax_musd before r2.
8. The model guarantees `o.net_after_tax == o.net_before_tax * (1.0 - tax_rate_pct / 100.0)`. Pins output_payload.net_income_after_tax_musd before r2.
9. The model guarantees `o.ecap == (if capital_approach == "sa" then saEcap(o.drawn, pd_pct / 100.0, capital_buffer_bps) else ecap_airb)`. Pins output_payload.economic_capital_musd before r2; SA buckets are decided here, AIRB/FIRB EC is driver-supplied.
10. The model guarantees `o.raroc_raw == (if o.ecap > 0.0 then o.net_after_tax / o.ecap * 100.0 else (if o.net_after_tax > 0.0 then 999.0 else 0.0))`. Pins the unconstrained RAROC.
11. The model guarantees `o.raroc_pct == minReal(o.raroc_raw, 999.0)`. Pins output_payload.raroc_pct before r2.
12. The model guarantees `o.value_creating == (o.raroc_raw >= hurdle_rate_pct)`. Pins output_payload.value_creating.
13. The model guarantees `o.value_spread == o.raroc_pct - hurdle_rate_pct`. Pins output_payload.value_spread_pct before r2.
14. The model guarantees `o.break_even_gap == break_even_bps_in - margin_bps`. Pins output_payload.break_even_gap_bps before r2.
15. The model guarantees `o.value_creating ==> o.raroc_pct >= hurdle_rate_pct`. Monotone value verdict; survives if gates keep it.
