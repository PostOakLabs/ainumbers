# Proven properties

Model provenance: model-written, text-only.

1. Pins input validation: horizon_years must be an integer in range and monetary inputs must be valid non-negative numbers in range, failing closed otherwise.
2. Pins 2dp half-up rounding in exact rationals for self_fund_total, hybrid_total, and traditional_total.
3. Pins cheapest option selection, tie-breaking, trace string, and overall verdict across valid and invalid inputs.

## Notes

Scope note: The twin driver tags each numeric input as number-or-other, passes exact rationals to TwinComputeFull once, and shapes the six output fields. Mutation scores TwinCompute and function bodies only. Twin note: 4 vectors; measured max divergence 0.
