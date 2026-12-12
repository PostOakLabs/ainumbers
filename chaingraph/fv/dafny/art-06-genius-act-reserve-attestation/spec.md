# Proven properties

1. The model guarantees `o.determination == (if ((assets_provided && tokens_provided && tokens_positive && reserve < liab) || prohibited > 0.0 || high_weight_fail) then "FAIL" else if !(assets_provided && tokens_provided && tokens_positive) then "INDETERMINATE" else if (conditional > 0.0 || (earned * 100 + 9) / 19 < 80) then "WARN" else "PASS")`.
2. The model guarantees `o.coverage_pct == (if assets_provided && tokens_provided && tokens_positive then RealVal(roundTo(reserve / (if liab > 0.0 then liab else 1.0) * 100.0, 10000)) else NoReal)`.
3. The model guarantees `o.shortfall == (if assets_provided && tokens_provided && tokens_positive then RealVal(roundTo(maxReal(0.0, liab - reserve), 100)) else NoReal)`.
4. The model guarantees `o.aicpa_pct == (earned * 100 + 9) / 19`. Pins AICPA 2025 weighted score percentage over 19 points.
5. The model guarantees `o.total_reserves == reserve && o.total_liabilities == liab && o.prohibited == prohibited && o.conditional == conditional`. Pins the echoed money aggregates.
6. The model guarantees `(o.coverage_pct == NoReal) == !(assets_provided && tokens_provided && tokens_positive)`. Pins the explicit-absence rule.
