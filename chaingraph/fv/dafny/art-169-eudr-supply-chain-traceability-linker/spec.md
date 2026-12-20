# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.operator_is_first == operator_is_first`.
2. The model guarantees `o.linked_dds_count == n`.
3. The model guarantees `o.refs_valid_present == (n > 0)`.
4. The model guarantees `o.refs_valid == refsValid`.
5. The model guarantees `o.plot_geolocation_present == plot_geo`.
6. The model guarantees `o.custody_chain_complete == custody`.
7. The model guarantees `o.traceability_gaps == (if !operator_is_first && n == 0 then ["downstream_operator_must_reference_upstream_dds"] else []) + (if operator_is_first && n > 0 then ["first_operator_should_not_reference_upstream_dds"] else []) + (if !operator_is_first && !refsValid && n > 0 then ["upstream_dds_ref_format_invalid"] else []) + (if !plot_geo then ["plot_geolocation_missing"] else []) + (if !custody then ["custody_chain_incomplete"] else [])`.
8. The model guarantees `o.chain_integrity == (o.traceability_gaps == [])`.
9. The model guarantees `o.single_dds_rule_met == ((operator_is_first && n == 0) || (!operator_is_first && n > 0 && refsValid))`.
10. The model guarantees `o.flags == ["EUDR_TRACEABILITY_ASSESSED"] + (if o.chain_integrity then ["EUDR_CHAIN_INTEGRITY_VERIFIED"] else ["EUDR_TRACEABILITY_GAPS_FOUND"]) + (if !o.single_dds_rule_met then ["EUDR_SINGLE_DDS_RULE_VIOLATION"] else [])`.

## Notes

Scope note: the twin driver calls TwinComputeRaw, which applies the reference-format check to each upstream reference inside the model and then calls TwinCompute. The mutation scorer scores TwinCompute and function bodies only, so the raw reference check is covered by verification and the twin replay, not by mutation. The driver converts the three strict-true booleans and passes the references as text (a non-text entry becomes empty text). Twin note: only 4 vectors. A supplementary deep comparison that ignores key order was run over every compared path, against both the recorded output and the kernel on the current main bytes, and found 0 mismatches over 4 vectors. A further 3000 generated inputs were also run through the twin driver and the kernel on the current main bytes (varied reference lists, non-list values and non-boolean flags) with 0 mismatches on every compared path.
