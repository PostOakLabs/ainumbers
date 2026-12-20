# Proven properties

1. The model guarantees `o.transaction_type == (if refinance then "refinance" else "purchase")`. Pins transaction_type normalization.
2. The model guarantees `o.value_used == valueFor(appraised, sales, refinance)`.
3. The model guarantees `o.zero_value == (o.value_used <= 0.0)`. Pins the zero-value gate.
4. The model guarantees `o.ltv_pct == ratioPct(first, o.value_used, o.zero_value)`. Pins LTV in percent, half-up to two decimals.
5. The model guarantees `o.cltv_pct == ratioPct(first + sub, o.value_used, o.zero_value)`. Pins CLTV with closed-end subordinate financing.
6. The model guarantees `o.hcltv_pct == ratioPct(first + sub + heloc, o.value_used, o.zero_value)`. Pins HCLTV with the full HELOC credit limit.
7. The model guarantees `o.appraised == roundTo2(appraised) && o.sales == roundTo2(sales) && o.first == roundTo2(first) && o.sub == roundTo2(sub) && o.heloc == roundTo2(heloc)`. Pins the echoed two-decimal inputs.
