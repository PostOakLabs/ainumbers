# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.findings == Findings(invalid, agentTruthy, merPresent, merAny, ptl, tot, exp, vel)`.
2. The model guarantees `o.errors == CountLevel(o.findings, LError)`.
3. The model guarantees `o.warnings == CountLevel(o.findings, LWarn)`.
4. The model guarantees `o.passes == CountLevel(o.findings, LPass)`.
5. The model guarantees `o.score == ScoreOf(o.errors, o.warnings)`.
6. The model guarantees `o.verdict == VerdictOf(o.errors, o.warnings)`.
7. The model guarantees `o.compliance_flags == FlagsOf(o.findings, o.verdict)`.

## Notes

Scope note: the twin driver calls TwinComputeRaw, which reads the whole JSON input tree through a Dafny JSON datatype, so field presence, alias and truthiness decisions are made in the model, then calls TwinCompute. The mutation scorer scores TwinCompute and function bodies only, so the raw layer is covered by verification and the twin replay, not by mutation. Twin note: only 1 vector, so the float-twin evidence is thin. A supplementary run of 3000 perturbed inputs against the kernel on the current main bytes found 0 mismatches on the compared fields; that run is not part of the claim. History note: one example assertion added by the model-writing step, in a consumer example method, was removed because it could not be proved; no original line changed. Mutation note: 15 of 16 scored mutants killed.
