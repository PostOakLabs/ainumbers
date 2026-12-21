# Proven properties

Model provenance: model-written, text-only.

1. Pins register_type validation, register_label mapping, entity_identifier, retrieval_date ISO validation, register_source_ref, and observed register_snapshot_digest echo.
2. Pins snapshot parsing metrics (extract_length_chars, extract_present, extract_too_large, max_extract_chars, parsed_line_count, data_row_count, header_row_declared, header_cells, row_cap_exceeded, max_rows).
3. Pins search configuration and match_column resolution (by index or header name), match_found tri-state, matched_row, matched_rows, and match_count.
4. Pins verdict, verdict_unavailable_reason, judgment_required, rationale, not_proven, and fence outputs.

## Notes

Scope note: The twin driver computes the sha256 digest of the raw register_extract string in JS as an observed input and passes it with RawIn fields to TwinComputeFull once. Mutation scores TwinCompute and function bodies only. Observed-input note: any sha256 digest passed by the driver is an observed input; cryptographic hash equivalence is not proved in Dafny. Twin note: 8 vectors; measured max divergence 0.
