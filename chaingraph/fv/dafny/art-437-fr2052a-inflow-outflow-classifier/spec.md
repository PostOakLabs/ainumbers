# Proven properties

Model provenance: model-written, text-only.

1. the payload echoes the caller's boundary table version, and a version that is not a non-empty string becomes null; ensures o.boundary_table_version == version
2. one classified row per input row, in input order, each carrying row id, flow type, floored amount, floored maturity, table bucket, final bucket and override state; ensures o.rows == rows
3. row_count is the number of classified rows; ensures o.row_count == |rows|
4. override_count is the number of rows carrying a truthy bucket_override; ensures o.override_count == ovc
5. override_missing_reason_count is the number of overridden rows whose reason code is not a non-empty string; ensures o.override_missing_reason_count == ovm
6. the form export is the per-bucket aggregate list in canonical bucket order; ensures o.form == form
7. total_inflow is the sum of the bucket inflows; ensures o.total_inflow == sumInflows(form)
8. total_outflow is the sum of the bucket outflows; ensures o.total_outflow == sumOutflows(form)
9. total_net is total inflow minus total outflow; ensures o.total_net == sumInflows(form) - sumOutflows(form)
10. elimination_total is the sum of the intercompany amounts, which never enter a bucket; ensures o.elimination_total == elim
11. a missing reason code can never outnumber the overrides; ensures o.override_missing_reason_count <= o.override_count
12. the note is the fixed evidence-artifact text, not a computed value; ensures o.note == NOTE
13. the full model classifies every raw row itself, applying the str/safeNum/truthy defaults, the zero floor, the boundary table, the override and its reason-code check; ensures o.rows == classifyRowsFrom(rows, normAll(bnds), 0).rows
14. the full model's row count is the raw row count; ensures o.row_count == |rows|
15. the full model aggregates the classified rows into the canonical bucket order and recomputes the form from them; ensures o.form == formOf(o.rows, normAll(bnds))
16. the full model sums the intercompany amounts of the classified rows; ensures o.elimination_total == eliminationOf(o.rows)
17. the full model counts the overrides while it classifies; ensures o.override_count == classifyRowsFrom(rows, normAll(bnds), 0).ovc
18. the full model's missing-reason count never exceeds its override count; ensures o.override_missing_reason_count <= o.override_count

## Notes

Scope note: the twin driver calls TwinComputeFull, which passes raw JSON values into Dafny so normalisation, boundary ordering and classification live in Dafny, then calls TwinCompute. The mutation scorer scores TwinCompute and function bodies only. Coercions: non-object rows or boundaries map to {}, non-array lists map to [], and non-finite numbers map to RMissing. Escape-hatch grep with comments stripped is 0 (the header comment text mentions the no-axiom rule). Twin note: 3 vectors (thin); max divergence 0 on the current main kernel.
