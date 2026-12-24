# Proven properties

Model provenance: model-written, text-only.

1. Pins register metadata checks in the model; does not prove a pasted record is current or authoritative (see the claim).
2. Pins modeled extract limits and length checks; character vs JS string length can differ on non-ASCII text (see the claim).
3. Pins search configuration and match count agreement in the model, not full CSV parsing or match contents (see the claim).
4. Pins modeled verdict and fence fields; see the claim for scope limits.

## Notes

Scope note: The twin driver computes the sha256 digest of the raw register_extract string in JS as an observed input and passes it with RawIn fields to TwinComputeFull once. Mutation scores TwinCompute and function bodies only. Observed-input note: any sha256 digest passed by the driver is an observed input; cryptographic hash equivalence is not proved in Dafny. Twin note: 8 vectors; measured max divergence 0.
