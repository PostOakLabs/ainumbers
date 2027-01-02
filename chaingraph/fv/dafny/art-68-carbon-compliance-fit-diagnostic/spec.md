# Proven properties

1. The model guarantees `o.cbam_required == cbam_required`. Echoes a supplied boolean and does not decide the legal threshold (see the claim).
2. The model guarantees `o.taxonomy_scope == taxonomy_scope_in && o.climate_applicable == climate_on`. Pins the two echoed classification inputs used by later branches.
3. The model guarantees `o.taxonomy_scope == taxonomy_scope_in ==> (o.taxonomy_now == (o.taxonomy_scope != "out") && o.climate_now == o.climate_applicable)`.
4. The model guarantees `o.eugb_readiness == readinessFor(eugb_intent)`. Pins ACTIVE, PREPARING or N/A.
5. The model guarantees `o.eugb_readiness == "ACTIVE" <==> eugb_intent == "issuing"`.
6. The model guarantees `o.eugb_readiness == "PREPARING" <==> eugb_intent == "considering"`.
7. The model guarantees `o.cbam_score == cbam_points * 25 && o.taxonomy_score == taxonomy_points * 50`. This is the model's own rule; the tool's scoring tables can differ (see the claim).
8. The model guarantees `o.eugb_score == eugb_points * 25 && o.climate_score == climate_points * 25`. This is the model's own rule; the tool's scoring tables can differ (see the claim).
9. The model guarantees `o.overall_tenths == roundTenths(o.cbam_score, o.taxonomy_score, o.eugb_score, o.climate_score)`. Computed from supplied points in the model (see the claim).
10. The model guarantees `o.overall_score == asReal(o.overall_tenths) && o.overall_grade == gradeFromTenths(o.overall_tenths)`. Computed from supplied points in the model (see the claim).
11. The model guarantees `o.overall_score * 10.0 == o.overall_tenths as real`.
12. The model guarantees `(o.overall_grade == "A") == (o.overall_tenths >= 850)`.
13. The model guarantees `o.cbam_now == cbam_required && o.taxonomy_now == (taxonomy_scope_in != "out") && o.eugb_now == (eugb_intent == "issuing") && o.climate_now == climate_on`. Pins the do_now checklist membership.
14. The model guarantees `o.prepare_declaration == cbam_required && o.prepare_embedded == (cbam_required && has_categories)`. Pins the prepare-ahead checklist membership.
15. The model guarantees `o.primary_recommendation == primaryFor(cbam_required, declarant_status, taxonomy_scope_in, eugb_intent, climate_on)`. Pins the chain route priority.
16. The model guarantees `(o.primary_recommendation == "cbm-liability") <==> (cbam_required && declarant_status != "authorised")`.
