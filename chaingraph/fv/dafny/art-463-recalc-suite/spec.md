# Proven properties

1. The model guarantees `o.tol_abs_cents == tol_abs_cents && o.tol_pct_scaled == tol_pct_scaled && o.tolerance_declared == tolerance_declared`. Pins the explicit tolerance echo, including the recorded zero default.
2. The model guarantees `o.dep.recalculated_cents == depRecalc(meth, cost_cents, salvage_cents, useful_life, units_total, units_period, period_number)`.
3. The model guarantees `o.dep.variance_cents == varianceOf(o.dep.recalculated_cents, o.dep.client_cents) && o.dep.flagged == flaggedOf(o.dep.variance_cents, o.dep.client_cents, tol_abs_cents, tol_pct_scaled)`. Pins depreciation variance and the declared tolerance gate.
4. The model guarantees `o.others == mapOtherItems(others, tol_abs_cents, tol_pct_scaled)`. Tolerance percentage is truncated to hundredths in the model (see the claim).
5. The model guarantees `o.eps_present == eps_present && o.eps_flagged == (flaggedOf(o.eps_basic_variance, o.eps_client_basic_cents, tol_abs_cents, tol_pct_scaled) || flaggedOf(o.eps_diluted_variance, o.eps_client_diluted_cents, tol_abs_cents, tol_pct_scaled))`. Pins the simplified EPS basic and diluted gate.
6. The model guarantees `o.total_items == (if dep_present then 1 else 0) + presentCount(others) + (if eps_present then 1 else 0)`. Pins the count of supplied items.
7. The model guarantees `o.flagged_count == (if dep_present && o.dep.flagged then 1 else 0) + flaggedCount(o.others) + (if eps_present && o.eps_flagged then 1 else 0)`. Pins the aggregate flagged count.

## Notes

Model note: the identifier `method` was renamed to `meth` in two lines of the model because `method` is a Dafny keyword. No clause was weakened.
