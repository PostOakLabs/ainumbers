# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.required_lists == Required(us, eu, uk)`.
2. The model guarantees `o.missing_lists == Missing(Required(us, eu, uk), screened)`.
3. The model guarantees `o.nexus_gaps == NexusGaps(us, eu, uk, screened)`.
4. The model guarantees `o.refresh_adequate == Adequate(refresh)`.
5. The model guarantees `o.refresh_frequency_assessed == refresh`.
6. The model guarantees `o.coverage_pct == Effective(CoveragePct(Required(us, eu, uk), Missing(Required(us, eu, uk), screened)), NexusGaps(us, eu, uk, screened), Adequate(refresh))`.
7. The model guarantees `o.coverage_grade == GradeFrom(o.coverage_pct)`.
8. The model guarantees `o.compliance_flags == Flags(o.missing_lists, o.nexus_gaps, o.refresh_adequate)`.
9. The model guarantees `o.sectoral_lists_screened == sectoral`.
10. The model guarantees `o.ofsi_migration_note == "UK Sanctions List is the sole UK authority since 2026-01-28. Remove OFSI Consolidated List from screening configs."`.
11. The model guarantees `o.reference_version == "2026-06"`.
12. The model guarantees `o.note == "DECISION-SUPPORT DRAFT. Verify OFAC/EU/UN/UK list identifiers and refresh requirements against current official guidance. OFSI Consolidated List closed 28 Jan 2026."`.

## Notes

Scope note: the twin driver calls TwinComputeRaw, which passes raw JSON type tags and string values into Dafny so missing-field handling and token mapping live in Dafny, then calls TwinCompute. The mutation scorer scores TwinCompute and function bodies only, so the raw layer is covered by verification and the twin replay, not by mutation. Twin note: only 1 vector (thin); it matches the kernel on the current main bytes. Mutation note: 28 of 28 scored mutants killed (rate 1).
