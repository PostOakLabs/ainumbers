# Proven properties

1. The model guarantees `o.assessment_state == (if !inputs_valid then INVALID_INPUTS else (if pretax_scaled * rate_scaled == 0 then ZERO_BASE else DECIDE))`.
2. The model guarantees `o.crosses == (if o.assessment_state == DECIDE then JustBool(absInt(amount_scaled) * 2000 * SCALE >= absInt(pretax_scaled * rate_scaled)) else NoBool)`.
3. The model guarantees `o.must_disclose == (if entity_is_public_business_entity_in then o.crosses else JustBool(false))`.
4. The model guarantees `o.management_judgment_required == (o.assessment_state != DECIDE)`.
5. The model guarantees `o.denominator_caveat == (o.assessment_state == ZERO_BASE)`.
6. The model guarantees `o.reconciling_item_category == category_in && o.category_recognized == category_recognized_in`.
7. The model guarantees `o.entity_is_public_business_entity == entity_is_public_business_entity_in`.
8. The model guarantees `o.required_disaggregation == disaggregationFor(category_in)`.
9. The model guarantees `o.disaggregation_citation == citationFor(category_in)`.
10. The model guarantees `entity_is_public_business_entity_in && o.crosses == JustBool(true) ==> o.must_disclose == JustBool(true)`.
