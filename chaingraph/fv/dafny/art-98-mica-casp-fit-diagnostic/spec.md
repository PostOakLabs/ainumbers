# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.authorization_score == (if (if auth == AUTHORISED then 100 else if auth == TRANSITIONAL then 70 else if auth == APPLYING then 50 else 0) + (if gov == STRONG_GOV then 20 else if gov == ADEQUATE_GOV then 10 else 0) > 100 then 100 else (if auth == AUTHORISED then 100 else if auth == TRANSITIONAL then 70 else if auth == APPLYING then 50 else 0) + (if gov == STRONG_GOV then 20 else if gov == ADEQUATE_GOV then 10 else 0))`.
2. The model guarantees `o.own_funds_score == (if own == COMPLIANT then 100 else if own == UNKNOWN_OWN then 50 else 0)`.
3. The model guarantees `o.whitepaper_score == (if whitepaper_not_required then 100 else 50)`.
4. The model guarantees `o.mar_score == (if mar == IN_PLACE then 100 else if mar == PARTIAL then 50 else 0)`.
5. The model guarantees `o.travel_rule_score == (if travel == COMPLIANT_TRAVEL then 100 else if travel == PARTIAL_TRAVEL then 50 else 0)`.
6. The model guarantees `o.readiness_grade == (var s := o.authorization_score + o.own_funds_score + o.whitepaper_score + o.mar_score + o.travel_rule_score; if s >= 440 then GA else if s >= 360 then GB else if s >= 280 then GC else if s >= 200 then GD else GF)`.
7. The model guarantees `o.gaps == (if o.authorization_score < 75 then [GAP_AUTH] else []) + (if o.own_funds_score < 75 then [GAP_OWN] else []) + (if o.whitepaper_score < 75 then [GAP_WP] else []) + (if o.mar_score < 75 then [GAP_MAR] else []) + (if o.travel_rule_score < 75 then [GAP_TRAVEL] else [])`.
8. The model guarantees `o.primary_recommendation == (if o.readiness_grade == GA then REC_A else if o.readiness_grade == GB then REC_B else if o.readiness_grade == GC then REC_C else if o.readiness_grade == GD then REC_D else REC_F)`.
9. The model guarantees `o.services_count == services_count`.
10. The model guarantees `o.compliance_flags == (if auth == TRANSITIONAL then [TRANSITIONAL_FLAG] else []) + (if mar == NO_MAR then [NO_MAR_FLAG] else []) + (if own == SHORTFALL then [SHORTFALL_FLAG] else [])`.
11. The model guarantees `o.secondary_recommendations == []`.
12. The model guarantees `o.reference_version == REFERENCE_VERSION`.
13. The model guarantees `o.note == NOTE`.

## Notes

Scope note: the twin driver calls TwinComputeRaw, which decides the defaults, the string classifications, the strict false test on the whitepaper flag and the services count from a supplied flag and the raw value, then calls TwinCompute. The mutation scorer scores TwinCompute and function bodies only, so the raw layer is covered by verification and the twin replay, not by mutation. Twin note: only 1 vector, so the float-twin evidence is thin. A supplementary run of 3000 perturbed inputs against the kernel on the current main bytes found 0 mismatches on the compared fields; that run is not part of the claim. Output note: the driver maps each model gap and recommendation code to its fixed message text; it decides nothing. Mutation note: 39 of 42 scored mutants killed.
