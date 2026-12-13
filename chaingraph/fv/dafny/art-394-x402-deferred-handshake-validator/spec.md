# Proven properties

1. The model guarantees `o.scheme_ok == (offer_is_object && scheme == "deferred")`. Pins the offer.scheme finding.
2. The model guarantees `o.id_valid == (offer_is_object && id_valid)`. Pins the offer.id finding and settlement_reference_id.
3. The model guarantees `o.url_ok == (offer_is_object && isHttpsUrl(terms_url))`. Pins the offer.termsUrl finding via the ASCII https and authority check.
4. The model guarantees `o.offer_findings == (if offer_is_object then 3 else 1)`. Pins offer findings count.
5. The model guarantees `o.offer_errors == (if offer_is_object then (if o.scheme_ok then 0 else 1) + (if o.id_valid then 0 else 1) + (if o.url_ok then 0 else 1) else 1)`. Pins offer errors.
6. The model guarantees `o.offer_passes == (if offer_is_object then (if o.scheme_ok then 1 else 0) + (if o.id_valid then 1 else 0) + (if o.url_ok then 1 else 0) else 0)`. Pins offer passes.
7. The model guarantees `o.coverage_errors == (if has_method then 0 else 1) + (if has_target_uri then 0 else 1) + (if has_digest then 0 else 1)`. Pins RFC 9421 covered-component coverage.
8. The model guarantees `o.continuity_findings == (if o.id_valid then 1 + (if prior_dupes then 1 else 0) else 0)`. Pins continuity findings count.
9. The model guarantees `o.continuity_errors == (if o.id_valid then (if id_dup then 1 else 0) + (if prior_dupes then 1 else 0) else 0)`. Pins ID_CONTINUITY_BROKEN.
10. The model guarantees `o.continuity_passes == (if o.id_valid && !id_dup then 1 else 0)`. Pins the uniqueness pass.
11. The model guarantees `o.errors == o.offer_errors + o.coverage_errors + o.continuity_errors`. Pins errors.
12. The model guarantees `o.passes == o.offer_passes + (3 - o.coverage_errors) + o.continuity_passes`. Pins passes.
13. The model guarantees `o.warnings == 0`. Pins warnings, this kernel emits no warn findings.
14. The model guarantees `o.component_findings == 3`. Pins the three required covered components.
15. The model guarantees `o.total_findings == o.offer_findings + o.component_findings + o.continuity_findings`. Pins findings length.
16. The model guarantees `o.score == clampScore(100 - 15 * o.errors - 4 * o.warnings)`. Pins score.
17. The model guarantees `o.verdict == (if o.errors == 0 then "ACCEPT" else "REFUSE")`. Pins verdict.
18. The model guarantees `o.has_ref == o.id_valid`. Pins settlement_reference_id nullability.
19. The model guarantees `o.offer_findings >= 1`.
20. The model guarantees `o.continuity_findings >= 0`.
