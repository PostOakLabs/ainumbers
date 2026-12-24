# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.period_label == period_label`.
2. The model guarantees `(|instructions| == 0) ==> (o.total_instructions == 0 && o.settlement_rate == 100.0 && o.fail_rate == 0.0 && o.settlement_grade == GA && o.on_time_allocation_rate == 100.0 && o.ssi_golden_coverage_pct == 100.0 && o.total_penalty_cost == 0.0 && o.buyin_triggered_count == 0 && o.fail_duration_distribution == Dist(0, 0, 0, 0) && o.vs_benchmark_bps == 0.0 && o.flags == [])`. Tool omits benchmark gap on empty batches and returns flags separately (see the claim).
3. The model guarantees `(|instructions| > 0) ==> (o.total_instructions == |instructions|)`.
4. The model guarantees `(|instructions| > 0) ==> (o.settlement_rate == ((((SettledCount(instructions, 0) as real) / (|instructions| as real) * 100.0) * 100.0 + 0.5).Floor as real) / 100.0)`.
5. The model guarantees `(|instructions| > 0) ==> (o.fail_rate == ((((100.0 - o.settlement_rate) * 100.0 + 0.5).Floor as real) / 100.0))`.
6. The model guarantees `(|instructions| > 0) ==> (o.on_time_allocation_rate == ((((OnTimeCount(instructions, 0) as real) / (|instructions| as real) * 100.0) * 10.0 + 0.5).Floor as real) / 10.0)`.
7. The model guarantees `(|instructions| > 0) ==> (o.ssi_golden_coverage_pct == ((((GoldenCount(instructions, 0) as real) / (|instructions| as real) * 100.0) * 10.0 + 0.5).Floor as real) / 10.0)`.
8. The model guarantees `(|instructions| > 0) ==> (o.settlement_grade == GradeOf(o.settlement_rate))`.
9. The model guarantees `(|instructions| > 0) ==> (o.vs_benchmark_bps == ((((((((o.settlement_rate - 97.5) * 100.0 + 0.5).Floor as real) / 100.0) * 100.0) * 10.0 + 0.5).Floor as real) / 10.0))`.
10. The model guarantees `(|instructions| > 0) ==> (o.total_penalty_cost == (((PenaltySum(instructions, 0) * 100.0 + 0.5).Floor as real) / 100.0))`. The tool can round differently at a half-cent tie (see the claim).
11. The model guarantees `(|instructions| > 0) ==> (o.buyin_triggered_count == BuyinCount(instructions, 0))`.
12. The model guarantees `(|instructions| > 0) ==> (o.fail_duration_distribution == DistOf(instructions, 0))`.
13. The model guarantees `(|instructions| > 0) ==> (o.flags == FlagsOf(o.settlement_rate, o.on_time_allocation_rate, o.ssi_golden_coverage_pct, o.buyin_triggered_count))`.

## Notes

Scope note: the twin driver calls TwinCompute directly. It converts instruction fields to model values and echoes the period label, using the text "batch" when the label is not a string; the kernel applies that default only when the label is undefined. Twin note: only 1 vector, so the float-twin evidence is thin. A supplementary run of 3000 perturbed inputs against the kernel on the current main bytes found 0 mismatches on the compared fields; that run is not part of the claim. History note: the driver had a one-character field-name typo (fail_rate read as the wrong accessor) corrected before the replay. Mutation note: 14 of 15 scored mutants killed.
