# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.dimensions_met == (if einvoice then 1 else 0) + (if drr then 1 else 0) + (if platform then 1 else 0) + (if oss then 1 else 0)`.
2. The model guarantees `o.dimensions_total == 4`.
3. The model guarantees `o.readiness_score == (o.dimensions_met as real) * 25.0`.
4. The model guarantees `o.gaps == (if einvoice then [] else ["einvoice"]) + (if drr then [] else ["drr"]) + (if platform then [] else ["platform"]) + (if oss then [] else ["oss"])`.
5. The model guarantees `o.fully_ready == (o.dimensions_met == 4)`.
6. The model guarantees `o.timeline_obligations == TimelineTwin()`.
7. The model guarantees `o.flags == ["VIDA_READINESS_ASSESSED"] + (if o.fully_ready then ["VIDA_FULLY_READY"] else if o.readiness_score >= 50.0 then ["VIDA_PARTIALLY_READY"] else ["VIDA_NOT_READY"])`.
8. The model guarantees `o.readiness_score == 0.0 || o.readiness_score == 25.0 || o.readiness_score == 50.0 || o.readiness_score == 75.0 || o.readiness_score == 100.0`.

## Notes

Scope note: the twin driver calls TwinComputeRaw, which combines the platform and OSS flags (assessed or not applicable) inside the model and then calls TwinCompute. The mutation scorer scores TwinCompute and function bodies only, so the flag combination is covered by verification and the twin replay, not by mutation. The driver wraps each of six fields as present-boolean or absent; an absent or non-boolean value counts as false, which equals the kernel's strict-true test. Mutation note: 21 of 22 scored mutants killed; the survivor weakens a clause that lists the allowed readiness scores. Twin note: only 2 vectors. A supplementary deep comparison that ignores key order was run over every compared path, against both the recorded output and the kernel on the current main bytes, and found 0 mismatches over 2 vectors. A further 3000 generated inputs were also run through the twin driver and the kernel on the current main bytes (varied boolean and non-boolean values) with 0 mismatches on every compared path.
