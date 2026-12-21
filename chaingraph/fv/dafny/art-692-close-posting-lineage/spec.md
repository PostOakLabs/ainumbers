# Proven properties

Model provenance: model-written, text-only.

1. Pins invalid intake handling: when IsValidIntake(pp) is false, overall is INDETERMINATE, errors has length 1, and all six lineage/gap lists are empty.
2. Pins empty accrual register handling: when intake is valid and AccrualKeys(pp.accruals) is empty, overall is INDETERMINATE, errors equals [EMPTY_REGISTER_REASON], and all six lineage/gap lists are empty.
3. Pins non-empty valid intake classification: overall is not INDETERMINATE, errors is empty, orphan equals OrphanCoding(pp.coding, pp.accruals), and missing equals MissingDigest(pp.coding).
4. Pins overall CLOSE_READY iff unlinked, dangling, and duplicates are all empty, and GAPS_FOUND iff at least one of them is non-empty.

## Notes

Scope note: The twin driver converts raw JSON fields into tagged Field/RawEntry/RawPP values and calls TwinComputeFull once. Mutation scores TwinCompute and function bodies only. Twin note: 20 vectors; measured max divergence 0.
