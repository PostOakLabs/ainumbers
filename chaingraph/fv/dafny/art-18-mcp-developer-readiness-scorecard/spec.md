# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.overall == Overall(ans)`.
2. The model guarantees `o.verdict == Verdict(o.overall)`.
3. The model guarantees `o.sections == [SectionAt(ans, 0), SectionAt(ans, 1), SectionAt(ans, 2), SectionAt(ans, 3), SectionAt(ans, 4), SectionAt(ans, 5)]`.
4. The model guarantees `o.gaps_count == |Gaps(ans)|`.
5. The model guarantees `o.gaps == Gaps(ans)`.
6. The model guarantees `o.answers_used == AnswerNames(ans)`.
7. The model guarantees `o.note == "Self-reported rollup across six MCP ship-readiness sections. Validate each weak section with its own deep-dive tool before treating this as a launch gate."`.
8. The model guarantees `o.compliance_flags == Flags(o.overall, ans)`.

## Notes

Scope note: the twin driver calls TwinComputeRaw, which passes raw JSON type tags and string values into Dafny so missing/non-object inputs and unknown answer tokens are decided in Dafny, then calls TwinCompute. The mutation scorer scores TwinCompute and function bodies only, so the raw layer is covered by verification and the twin replay, not by mutation. Twin note: 2 vectors (thin); they match the kernel on the current main bytes. Mutation note: 19 of 19 scored mutants killed (rate 1).
