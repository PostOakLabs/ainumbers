# Proven properties

1. The model guarantees `o.n == |probs|`. Counts the modeled input; the tool caps batches at 500 forecasts (see the claim).
2. The model guarantees `o.brier_score == round6(SumBrier(probs, outcomes, 0) / (|probs| as real))`.
3. The model guarantees `0.0 <= o.brier_score && o.brier_score <= 1.0`.
4. The model guarantees `o.base_rate == round6((SumOutcome(outcomes, 0) as real) / (|probs| as real))`.
5. The model guarantees `0.0 <= o.base_rate && o.base_rate <= 1.0`.
6. The model guarantees `o.reference_probability == round6(refProb)`.
7. The model guarantees `o.brier_reference == round6(SumRef(refProb, outcomes, 0) / (|probs| as real))`.
8. The model guarantees `0.0 <= o.brier_reference && o.brier_reference <= 1.0`.
9. The model guarantees `o.has_skill == (SumRef(refProb, outcomes, 0) > 0.0)`.
10. The model guarantees `!o.has_skill || o.brier_skill_score == round6(1.0 - (SumBrier(probs, outcomes, 0) / (|probs| as real)) / (SumRef(refProb, outcomes, 0) / (|probs| as real)))`.
11. The model guarantees `o.log_score == round6(SumLog(logTerms, 0) / (|probs| as real))`. Uses supplied log terms and does not prove the tool's logarithm calculation (see the claim).
12. The model guarantees `0.0 <= o.log_score`.
13. The model guarantees `|o.cat_stats| == 6`.
14. The model guarantees `o.cat_stats[0].n + o.cat_stats[1].n + o.cat_stats[2].n + o.cat_stats[3].n + o.cat_stats[4].n + o.cat_stats[5].n == o.n`.
15. The model guarantees `o.brier_score <= 0.05 ==> o.accuracy_class == "EXCELLENT"`.
16. The model guarantees `o.brier_score > 0.05 && o.brier_score <= 0.15 ==> o.accuracy_class == "GOOD"`.
17. The model guarantees `o.brier_score > 0.15 && o.brier_score <= 0.25 ==> o.accuracy_class == "FAIR"`.
18. The model guarantees `o.brier_score > 0.25 ==> o.accuracy_class == "POOR"`.
