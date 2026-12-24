# Proven properties

Model provenance: model-written, text-only.

1. Pins governance_grade, controls_met, and total_controls from the six boolean governance controls and board_review_age_days staleness check.
2. Pins gaps and board_action_items lists in deterministic order for every unmet or stale control.
3. Pins personal_liability_risk and echoed board_review_age_days across valid, null, and non-finite inputs.

## Notes

Scope note: The twin driver converts raw policy parameters (including decimal-spelled exact rationals for board_review_age_days) into RawPP and calls TwinComputeFull once. Mutation scores TwinCompute and function bodies only. Twin note: 2 vectors (thin); measured max divergence 0.
