# Proven properties

Model provenance: model-written, text-only.

1. Pins input validation: horizon_years must be an integer in range and monetary inputs must be valid non-negative numbers in range, failing closed otherwise.
2. Pins 2dp half-up rounding in the model; the tool can round differently at a tie (see the claim).
3. Pins cheapest option selection and trace text in the model; the tool can format amounts differently (see the claim).

## Notes

Scope note: The twin driver tags each numeric input as number-or-other, passes exact rationals to TwinComputeFull once, and shapes the six output fields. Mutation scores TwinCompute and function bodies only. Twin note: 4 vectors; measured max divergence 0.
