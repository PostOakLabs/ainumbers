# Proven properties

1. The model guarantees `o.error_amount == erroneous_fixed - corrected_fixed`.
2. The model guarantees `o.abs_error == absFixed(o.error_amount)`.
3. The model guarantees `o.error_direction == directionOf(o.error_amount)`.
4. The model guarantees `o.structural_error == (corrected_fixed == 0)`.
5. The model guarantees `o.error_pct == errorPct(o.abs_error, corrected_fixed)`.
6. The model guarantees `o.industry_abs_breach == (o.abs_error >= 500000)`.
7. The model guarantees `o.industry_pct_breach == (o.error_pct >= 100000000)`.
8. The model guarantees `o.industry_material == (o.industry_abs_breach || o.industry_pct_breach)`.
9. The model guarantees `o.policy_abs_breach == (o.abs_error >= absolute_threshold_fixed)`.
10. The model guarantees `o.policy_pct_breach == (o.error_pct >= percent_threshold_fixed)`.
11. The model guarantees `o.policy_material == (!o.structural_error && (o.policy_abs_breach || o.policy_pct_breach))`.
12. The model guarantees `o.verdict == verdictOf(o.structural_error, o.policy_material)`.
13. The model guarantees `o.reprocessing_need == o.policy_material`.
14. The model guarantees `o.estimated_impact == (if !o.structural_error && o.policy_material && shares_fixed != NoInt then SomeInt(mulFixed(o.abs_error, shares_fixed.v)) else NoInt)`.
