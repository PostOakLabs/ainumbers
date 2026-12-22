# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.coverage_period_months == coverage_months`.
2. The model guarantees `o.direct_participating == direct_par`.
3. The model guarantees `o.is_reinsurance == is_reinsurance`.
4. The model guarantees `o.paa_eligible == (coverage_months > 0.0 && coverage_months <= 12.0)`.
5. The model guarantees `o.vfa_eligible == (direct_par && !is_reinsurance)`.
6. The model guarantees `o.eligible_models == (if o.paa_eligible || paa_elected then ["PAA"] else []) + (if o.vfa_eligible || (vfa_elected && !is_reinsurance) then ["VFA"] else []) + ["GMM"]`.
7. The model guarantees `o.measurement_model == (if paa_elected && o.paa_eligible then "PAA" else if vfa_elected && o.vfa_eligible then "VFA" else if o.vfa_eligible && !paa_elected then "VFA" else if o.paa_eligible then "PAA" else "GMM")`.
8. The model guarantees `o.flags == ["IFRS17_MEASUREMENT_MODEL_CLASSIFIED", "IFRS17_MODEL_" + o.measurement_model] + (if o.vfa_eligible then ["IFRS17_VFA_ELIGIBLE"] else []) + (if o.paa_eligible then ["IFRS17_PAA_ELIGIBLE"] else []) + (if is_reinsurance then ["IFRS17_REINSURANCE_HELD"] else [])`.

## Notes

Scope note: the twin driver calls TwinCompute directly. It converts the coverage period with the same finite-number-or-zero rule as the kernel and builds exact decimals from the number text, so a number in exponent notation is not converted and the driver refuses it; the four election flags use the kernel's strict-true test. Model note: the five lemma bodies were laid out on two lines so the vacuity tool reads each lemma's preconditions correctly; the model differs from the copy before that change by whitespace only. Twin note: only 3 vectors. A supplementary deep comparison that ignores key order was run over every compared path, against both the recorded output and the kernel on the current main bytes, and found 0 mismatches over 3 vectors. A further 3000 generated inputs were also run through the twin driver and the kernel on the current main bytes with 0 mismatches on every compared path.
