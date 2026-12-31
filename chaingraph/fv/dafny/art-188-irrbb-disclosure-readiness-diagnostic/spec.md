# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.dimensions_met == (if eve then 1 else 0) + (if sot then 1 else 0) + (if std then 1 else 0) + (if csrbb then 1 else 0) + (if p3 then 1 else 0)`.
2. The model guarantees `o.dimensions_total == 5`.
3. The model guarantees `o.readiness_score == (o.dimensions_met as real) * 20.0`.
4. The model guarantees `o.readiness_grade == grade(o.dimensions_met)`.
5. The model guarantees `o.gaps == (if eve then [] else ["eve_shock_calculated"]) + (if sot then [] else ["sot_eve_nii_evaluated"]) + (if std then [] else ["standardised_approach_mapped"]) + (if csrbb then [] else ["csrbb_scope_assessed"]) + (if p3 then [] else ["pillar3_irrbb1_ready"])`.
6. The model guarantees `o.fully_ready == (o.dimensions_met == 5)`.
7. The model guarantees `o.flags == ["IRRBB_DISCLOSURE_READINESS_ASSESSED"] + (if o.dimensions_met == 5 then ["IRRBB_DISCLOSURE_FULLY_READY"] else if o.readiness_score >= 60.0 then ["IRRBB_DISCLOSURE_SUBSTANTIALLY_READY"] else if o.readiness_score >= 40.0 then ["IRRBB_DISCLOSURE_PARTIALLY_READY"] else ["IRRBB_DISCLOSURE_NOT_READY"])`.
8. The model guarantees `o.readiness_score == 0.0 || o.readiness_score == 20.0 || o.readiness_score == 40.0 || o.readiness_score == 60.0 || o.readiness_score == 80.0 || o.readiness_score == 100.0`.

## Notes

Scope note: the twin driver calls TwinCompute directly with five strict-true booleans, converted the same way the kernel converts them. The grade, score, counts and gap list are decided inside the model. Twin note: only 3 vectors. A supplementary deep comparison that ignores key order was run over every compared path, against both the recorded output and the kernel on the current main bytes, and found 0 mismatches over 3 vectors. A further 3000 generated inputs were also run through the twin driver and the kernel on the current main bytes with 0 mismatches on every compared path. Mutation note: 19 of 20 scored mutants killed; the survivor weakens a clause that lists the allowed readiness scores.
