# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.fills == FillResults(fills, 0)`.
2. The model guarantees `o.fill_count == |fills|`.
3. The model guarantees `o.scored_count == |Scored(FillResults(fills, 0), 0)|`.
4. The model guarantees `o.rejected_count == |fills| - |Scored(FillResults(fills, 0), 0)|`.
5. The model guarantees `o.pct_at_or_better == (if |Scored(FillResults(fills, 0), 0)| > 0 then SomeR(Round2((AtCount(FillResults(fills, 0), 0) as real) / (|Scored(FillResults(fills, 0), 0)| as real) * 100.0)) else NoneR)`.
6. The model guarantees `o.avg_price_improvement_bps == (if |Scored(FillResults(fills, 0), 0)| > 0 then SomeR(Round2(ImpSum(FillResults(fills, 0), 0) / (|Scored(FillResults(fills, 0), 0)| as real))) else NoneR)`.
7. The model guarantees `o.fill_set_ceiling == 5000 && o.fill_set_truncated == truncated && o.rules_version == "best-execution-nbbo-recompute-2026.1"`.
8. The model guarantees `o.flags == FlagsOf(|fills|, |Scored(FillResults(fills, 0), 0)|, |fills| - |Scored(FillResults(fills, 0), 0)|, o.pct_at_or_better, truncated)`.

## Notes

Scope note: the twin driver calls TwinComputeRaw, which decides the number coercion, the side membership test, the 5,000-fill ceiling and the quantity clamp from JSON type tags and text, then calls TwinCompute. The mutation scorer scores TwinCompute and function bodies only, so the raw layer is covered by verification and the twin replay, not by mutation. Known divergence outside the vectors: the model works over exact numbers while the kernel uses floating point, so a value that lands on a half-unit rounding boundary can round differently. In a supplementary run of 3000 perturbed inputs the compared outputs differed on 9, each by one unit in the last rounded digit. The claim below covers only the replayed vectors. History note: the model-writing step added example lemma lines and an example method that timed out; the published model is the earlier text with those lines removed and nothing added. Mutation note: 26 of 27 scored mutants killed.
