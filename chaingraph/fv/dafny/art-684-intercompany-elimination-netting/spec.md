# Proven properties

Model provenance: model-written, text-only.

1. TwinCompute postcondition. Dafny: ensures o.matched_pairs == matched_count && matched_count >= 0
2. TwinCompute postcondition. Dafny: ensures o.mismatched_pairs == mismatch_count && mismatch_count >= 0
3. TwinCompute postcondition. Dafny: ensures o.elimination_total == CentsToReal(total_cents) && 0 <= pair_count
4. TwinCompute postcondition. Dafny: ensures o.unmatched_residual == CentsToReal(residual_cents) && 0 <= pair_count
5. TwinCompute postcondition. Dafny: ensures o.mismatches == mm && 0 <= pair_count
6. TwinCompute postcondition. Dafny: ensures o.trace == trc && 0 <= pair_count
7. TwinCompute postcondition. Dafny: ensures o.overall == overall && 0 <= pair_count
8. TwinCompute postcondition. Dafny: ensures o.ok == true && 0 <= pair_count
9. TwinCompute postcondition. Dafny: ensures o.domain_errors == errs && 0 <= pair_count

## Notes

Scope note: the twin driver calls TwinComputeFull and converts exact rationals to JS numbers for output shaping only. Mutation scores TwinCompute and function bodies only. Twin note: 4 vectors (thin); measured max divergence 0.
