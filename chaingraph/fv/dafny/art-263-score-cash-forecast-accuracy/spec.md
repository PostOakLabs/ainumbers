# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.total_observations == |obs|`.
2. The model guarantees `o.skipped_zero_actual == rawCount - |obs|`.
3. The model guarantees `o.overall_mape_pct == MRFromScore(ScoreGroup(obs))`.
4. The model guarantees `o.overall_bias_pct == BiasFromScore(ScoreGroup(obs))`.
5. The model guarantees `o.overall_accuracy_tier == TierFromScore(ScoreGroup(obs))`.
6. The model guarantees `o.by_horizon == ByHorizon(obs)`.
7. The model guarantees `o.timing_bias_detected == Timing(obs).detected`.
8. The model guarantees `o.persistent_sign_periods == Timing(obs).periods`.
9. The model guarantees `o.afp_benchmark_tiers == AfpTiers()`, `o.table_version == TableVersion()`, `o.table_source == TableSource()`, `o.regulatory_basis == Basis()`, `o.pii_note == PiiNote()`, and `o.not_legal_advice == AdviceNote()`.

## Notes

Scope note: the twin driver calls TwinComputeRaw, which passes JSON type tags and String(v) into Dafny so array checks, finite-number coercions, zero-actual filtering, and horizon defaults live in Dafny, then calls TwinCompute. The mutation scorer scores TwinCompute and function bodies only, so the raw layer is covered by verification and the twin replay, not by mutation. Twin note: 3 vectors match the kernel on the current main bytes. Mutation note: 29 of 30 scored mutants killed (rate 0.967).
