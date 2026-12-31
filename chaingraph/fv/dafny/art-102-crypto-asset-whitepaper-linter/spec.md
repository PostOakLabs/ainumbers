# Proven properties

Model provenance: model-written, text-only.

1. Pins sections_checked and annex_i_gaps against the MiCA Annex I required sections.
2. Pins ixbrl_valid and taxonomy_conformant checks, taxonomy_note, reference_version, and note.
3. Pins conformance_grade in {A, B, C, D, F} as an exact function of section count, gap count, iXBRL validity, and taxonomy conformance.

## Notes

Scope note: The twin driver converts inputs.annex_i_sections, format, and taxonomy_version into tagged RawIn and calls TwinComputeFull once. Mutation scores TwinCompute and function bodies only. Twin note: 1 vector (thin); measured max divergence 0.
