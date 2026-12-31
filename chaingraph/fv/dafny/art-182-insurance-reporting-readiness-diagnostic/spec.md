# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.dimensions_met == (if ifrs then 1 else 0) + (if csm then 1 else 0) + (if ra then 1 else 0) + (if qrt then 1 else 0) + (if recon then 1 else 0) + (if ics then 1 else 0)`.
2. The model guarantees `o.dimensions_total == 6`.
3. The model guarantees `o.readiness_score == ScoreTwin(o.dimensions_met)`.
4. The model guarantees `o.readiness_grade == GradeTwin(o.dimensions_met)`.
5. The model guarantees `o.gaps == (if ifrs then [] else ["ifrs17_measurement_model_elected"]) + (if csm then [] else ["csm_system_implemented"]) + (if ra then [] else ["risk_adjustment_disclosed"]) + (if qrt then [] else ["sii_qrt_reporting_complete"]) + (if recon then [] else ["sii_ifrs17_reconciliation_done"]) + (if ics then [] else ["ics_assessed"])`.
6. The model guarantees `o.fully_ready == (o.dimensions_met == 6)`.
7. The model guarantees `o.flags == ["INSURANCE_REPORTING_READINESS_ASSESSED"] + (if o.dimensions_met == 6 then ["INSURANCE_REPORTING_FULLY_READY"] else if o.readiness_score >= 67.0 then ["INSURANCE_REPORTING_SUBSTANTIALLY_READY"] else if o.readiness_score >= 33.0 then ["INSURANCE_REPORTING_PARTIALLY_READY"] else ["INSURANCE_REPORTING_NOT_READY"])`.
8. The model guarantees `o.readiness_score == 0.0 || o.readiness_score == 17.0 || o.readiness_score == 33.0 || o.readiness_score == 50.0 || o.readiness_score == 67.0 || o.readiness_score == 83.0 || o.readiness_score == 100.0`.

## Notes

Scope note: the twin driver calls TwinCompute directly with six strict-true booleans, converted the same way the kernel converts them. The readiness grade, score, met-dimension count and gap list are all decided inside the model. Twin note: only 3 vectors. A supplementary deep comparison that ignores key order was run over every compared path, against both the recorded output and the kernel on the current main bytes, and found 0 mismatches over 3 vectors. A further 3000 generated inputs were also run through the twin driver and the kernel on the current main bytes (varied booleans and non-boolean values) with 0 mismatches on every compared path. Mutation note: 21 of 22 scored mutants killed; the survivor weakens a clause that lists the allowed readiness scores.
