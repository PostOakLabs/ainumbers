# Proven properties

Model provenance: model-written, text-only.

1. Pins asset HQLA tier classification (hqla_tier_a, hqla_tier_b) and collateral valuation (value_a, value_b, net_economic_value) over exact rationals.
2. Pins swap eligibility verdict (eligibility) and HQLA impact classification (hqla_impact) from asset tiers, governing agreement, reuse/SFTR consent flags, and counterparty jurisdiction.
3. Pins pacs008.instructed_amount as the half-up cent-rounded maximum of the two haircut-adjusted collateral values in exact rationals.

## Notes

Scope note: The twin driver converts inputs into exact Dafny rationals, calls TwinComputeRaw once, and formats pacs008.instructed_amount with toFixed(2) for display shaping. Mutation scores TwinCompute and function bodies only. Twin note: 1 vector (thin); measured max divergence 0.
