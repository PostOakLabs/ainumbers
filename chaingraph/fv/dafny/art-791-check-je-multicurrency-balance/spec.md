# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.execution_state == exec_state`.
2. The model guarantees `o.policy_version == policy_version`. Pins the provenance echo, null when absent.
3. The model guarantees `o.basis == basis`. Pins the declared balance_basis echo.
4. The model guarantees `o.fn_currency == fn_currency`.
5. The model guarantees `o.tolerance_used == tolerance`. Pins the declared tolerance echo, never inferred.
6. The model guarantees `o.entry_cap == entry_cap`.
7. The model guarantees `o.entries == rs`.
8. The model guarantees `o.n_balanced == nb`.
9. The model guarantees `o.n_within == nw`.
10. The model guarantees `o.n_imbalanced == ni`.
11. The model guarantees `o.n_refused == nr`.
12. The model guarantees `o.domain_errors == domain_errors`.

## Notes

Model note: one witness assertion listing the residuals of a two-currency entry was reordered, because the model builds the currency list tail first, and a derivation lemma was added. Residuals are compared as an object, so key order carries no meaning. All 16 clauses of the earlier models are present. Twin note: the twin runner compares object-valued fields only by their string form. A supplementary deep comparison that ignores key order was run over every compared path, against both the recorded output and the kernel on the current main bytes, and found 0 mismatches over 4 vectors.
