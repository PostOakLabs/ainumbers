# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.authorization_grade == GradeOf(o.composite_pct)`.
2. The model guarantees `o.composite_pct == CompositePct(ScoresOf(g, f, ic, cu, ch, cf, ir))`.
3. The model guarantees `o.dimension_scores == ScoresOf(g, f, ic, cu, ch, cf, ir)`.
4. The model guarantees `o.gaps == GapsOf(g, f, ic, cu, ch, cf, ir)`.
5. The model guarantees `o.compliance_flags == FlagsOf(g, f, cu)`.
6. The model guarantees `o.application_pack_checklist == ChecklistTwin()`, `o.notified_body == "Submit to home-member-state NCA per Art 59"`, `o.reference_version == "2026-06"`, and `o.note == "DECISION-SUPPORT DRAFT. MiCA Arts 59-63 authorization. Verify current NCA requirements."`.

## Notes

Scope note: the twin driver calls TwinComputeRaw, which passes raw JSON type tags and String(v) into Dafny so inputs fallback and level token mapping live in Dafny, then calls TwinCompute. The mutation scorer scores TwinCompute and function bodies only, so the raw layer is covered by verification and the twin replay, not by mutation. Twin note: only 1 vector (thin); it matches the kernel on the current main bytes. Mutation note: 20 of 20 scored mutants killed (rate 1).
