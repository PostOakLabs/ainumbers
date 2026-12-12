# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.report_type == rtOut`.
2. The model guarantees `o.covers_fiscal_year_end == cov`.
3. The model guarantees `o.bridge_gap_days == gap`.
4. The model guarantees `o.days_since_period_end == since`.
5. The model guarantees `o.cuec_total == tot`.
6. The model guarantees `o.cuec_mapped_count == mapped`.
7. The model guarantees `o.cuec_uncovered_count == uncCnt`.
8. The model guarantees `o.uncovered_cuec_ids == uncIds`.
9. The model guarantees `o.carved_out_subservice_ids == carIds`.
10. The model guarantees `o.carved_out_count == carCnt`.
11. The model guarantees `o.opinion_or_exception_flag == flag`.
12. The model guarantees `o.indeterminate == indet`.
13. The model guarantees `o.refusal_code == code`.
14. The model guarantees `o.missing_facts == mis`.
15. The model guarantees `o.warnings == ws`.

## Notes

Model note: the earlier pass-through method was renamed TwinPassThrough and a new TwinCompute carrying the specification clauses was added. The mutation score is computed on the new TwinCompute. All 71 clauses of the first model are present in this model.
