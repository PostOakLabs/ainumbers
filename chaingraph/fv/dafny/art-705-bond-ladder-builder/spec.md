# Proven properties

1. The model guarantees `o.num_rungs == |rs|`. Pins num_rungs from the validated rung array.
2. The model guarantees `o.weight_sum == weightSum(rs)`. Pins the exact sum of target_weight values.
3. The model guarantees `o.weights_ok == (|rs| > 0 && absReal(o.weight_sum - 1.0) <= 0.000000001)`. Pins the 1e-9 weight-sum refusal gate.
4. The model guarantees `o.weighted_duration == wDuration(rs)`. Pins weighted_duration as the target_weight-weighted Macaulay duration.
5. The model guarantees `o.weighted_modified == wModified(rs)`. Pins weighted_modified_duration over exact reals.
6. The model guarantees `o.weighted_dv01 == wDv01(rs)`. Pins weighted_dv01 over exact reals.
7. The model guarantees `o.weighted_convexity == wConvexity(rs)`. Pins weighted_convexity over exact reals.
8. The model guarantees `o.notional == notional`. Pins notional after the driver's two-decimal rounding.
9. The model guarantees `o.periods == periods`. Pins periods_per_year after clamping.
10. The model guarantees `o.reinvest == reinvest`. Pins reinvestment_assumption echo.
11. The model guarantees `|rs| == 0 ==> !o.weights_ok`. An empty ladder can never pass the weight gate.

## Notes

Model note: refusal shaping happens in the driver. Eleven real divisions are guarded by a helper returning 0.0 when the divisor is 0 (unreachable for valid inputs), plus one clamped index. The measured float-twin divergence is 0.0048.
