# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.service_disruption_hours == disruption`.
2. The model guarantees `o.estimated_affected_users == users`.
3. The model guarantees `o.estimated_financial_loss_eur == loss`.
4. The model guarantees `o.triggering_factors == (if disruption >= 1.0 then [F_DISRUPTION] else []) + (if users >= 1000 then [F_USERS] else []) + (if loss >= 100000.0 then [F_LOSS] else []) + (if cascade then [F_CASCADE] else []) + (if malicious then [F_MALICIOUS] else []) + (if cross then [F_CROSS] else [])`.
5. The model guarantees `o.reporting_required == (|o.triggering_factors| > 0)`.
6. The model guarantees `o.early_warning_deadline_hours == (if o.reporting_required then MSOME(24) else MNONE)`.
7. The model guarantees `o.notification_deadline_hours == (if o.reporting_required then MSOME(72) else MNONE)`.
8. The model guarantees `o.final_report_deadline_days == (if o.reporting_required then MSOME(30) else MNONE)`.
9. The model guarantees `o.recipients == (if o.reporting_required then (if essential then [CSIRT, SUPERVISOR, SECTOR_REG] else [CSIRT, SUPERVISOR]) else [])`.
10. The model guarantees `o.significance_verdict == (if !o.reporting_required then NOT_SIGNIFICANT else if |o.triggering_factors| >= 3 || (cascade && malicious) || loss >= 1000000.0 then CRITICAL else SIGNIFICANT)`.
11. The model guarantees `o.compliance_flags == [ASSESSED] + (if o.reporting_required then [F_SIGNIFICANT] else []) + (if o.significance_verdict == CRITICAL then [F_CRITICAL] else []) + (if cross then [CROSS_BORDER] else []) + (if !o.reporting_required then [BELOW] else [])`.

## Notes

Scope note: the twin driver calls TwinComputeRaw, which parses the tagged raw text of each field and decides the strict essential-entity test, then calls TwinCompute. The mutation scorer scores TwinCompute and function bodies only, so the raw layer is covered by verification and the twin replay, not by mutation. Twin note: only 2 vectors. A supplementary run of 3000 perturbed inputs against the kernel on the current main bytes found 0 mismatches on the compared fields; that run is not part of the claim. History note: the model-writing step added one example ensures line that could not be proved and one example method that timed out; both were removed and no original line changed. Mutation note: 34 of 35 scored mutants killed.
