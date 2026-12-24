# Proven properties

Model provenance: model-written, text-only.

1. Pins provenance_valid, type_ok, pred_ok, subject_digest_match, and builder_id_present against the SLSA provenance statement structure and observed artifact sha256 digest.
2. Pins slsa_build_level coercion from the caller's declared build level separately from predicate checks; it does not authenticate provenance (see the claim).
3. Pins fail-closed behavior when required statement fields, subject digests, or builder identifiers are missing or malformed.

## Notes

Scope note: The twin driver converts JSON into tagged Val/LVal/SubjectRaw/RawStatement values, passes the observed sha256 digest strings without computing hashes in JS, and calls TwinComputeFull once. Mutation scores TwinCompute and function bodies only. Observed-input note: any sha256 digest passed by the driver is an observed input; cryptographic hash equivalence is not proved in Dafny. Twin note: 2 vectors (thin); measured max divergence 0.
