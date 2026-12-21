# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.apply_expedient == (contract_term_months <= 12)`.
2. The model guarantees `o.amortization_period_months == (if has_override && override_months > 0 then override_months else contract_term_months)`.
3. The model guarantees `o.renewal_treatment` selects OVERRIDE, EXPEDIENT, SEPARATE, or COMBINED from the override, 12-month expedient, renewal commensurability, and renewal cost rules.
4. The model guarantees `o.monthly_amortization == (if o.amortization_period_months > 0 then Round2(incremental_cost / (o.amortization_period_months as real)) else 0.0)`.
5. The model guarantees `o.annual_amortization == Round2(o.monthly_amortization * 12.0)`.
6. The model guarantees `o.total_amortization_periods == o.amortization_period_months`.
7. The model guarantees `o.incremental_cost_test_passed == (incremental_cost >= 0.0)`.
8. The model guarantees `o.impairment_flag == impairment_indicators` and `o.carrying_amount == incremental_cost`.
9. The model guarantees `o.asc340_40_compliant == (incremental_cost >= 0.0 && !impairment_indicators)` and constant metadata fields.

## Notes

Scope note: the twin driver calls TwinComputeRaw, which passes JSON type tags (carrying absent/null decisions into Dafny even when a zero placeholder is passed) and delegates to TwinCompute. The mutation scorer scores TwinCompute and function bodies only, so the raw layer is covered by verification and the twin replay, not by mutation. Twin note: only 2 vectors; both match the kernel on the current main bytes. Mutation note: 28 of 29 scored mutants killed (rate 0.966).
