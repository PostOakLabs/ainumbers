# Proven properties

Model provenance: model-written, text-only.

1. Pins constant metadata fields for valid inputs (see the claim for date handling limits).
2. Pins extras activation in the model; the tool needs a usable date before activating those fields (see the claim).
3. Pins decision routing for valid calendar dates; invalid date handling is not established (see the claim).
4. Pins modeled routing detail fields for valid calendar dates (see the claim).

## Notes

Scope note: The twin driver converts policy_parameters (supporting both nested inputs and top-level fields, applying the kernel undefined default for existing_registration) and calls TwinComputeFull once. Mutation scores TwinCompute and function bodies only. Twin note: 23 vectors; measured max divergence 0.
