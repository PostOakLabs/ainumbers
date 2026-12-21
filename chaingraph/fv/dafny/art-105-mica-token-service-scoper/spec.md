# Proven properties

Model provenance: model-written, text-only.

1. Pins classification, route_target, delegated_to_existing, existing_chains_delegated, wave20_chains_applicable, and rationale to the six-way MiCA token_type and activity routing ladder.
2. Pins default destructuring for missing inputs.token_type ("other") and inputs.activity ("service"), and routes non-string slots to the CASP Dual Route fallback.
3. Pins complementary chain bundles (delegated_to_existing iff existing_chains_delegated has 3 chains and wave20_chains_applicable is empty; otherwise wave20_chains_applicable has 5 chains and existing_chains_delegated is empty), plus constant mica_note and reference_version.

## Notes

Scope note: The twin driver observes typeof and missingness only, converts inputs.token_type and inputs.activity into tagged RawIn, and calls TwinComputeFull once. Mutation scores TwinCompute and function bodies only. Twin note: 1 vector (thin); measured max divergence 0.
