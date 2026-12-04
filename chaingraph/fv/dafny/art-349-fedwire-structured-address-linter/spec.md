# Proven properties

1. The model guarantees `o.structure_type == structureType(has_adr, structured_count, has_country, has_town, adr_count)`. Pins output_payload.structure_type; five-way branch, twnNm excluded from structured_count.
2. The model guarantees `o.error_count == errorCount(o.structure_type, adr_count, long_lines, duplication_count, country_invalid, enforcement_in_force)`. Pins output_payload.error_count; UNSTRUCTURED is WARN (0 errors) while enforcement_in_force is false.
3. The model guarantees `o.compliant == compliantOf(o.structure_type, o.error_count, enforcement_in_force)`.
4. The model guarantees `o.readiness_pct == readinessOf(o.error_count, o.compliant)`.
5. The model guarantees `0 <= o.error_count`. Pins output_payload.error_count.
6. The model guarantees `0 <= o.readiness_pct && o.readiness_pct <= 100`. Pins output_payload.readiness_pct.
7. The model guarantees `o.compliant ==> o.error_count == 0`. From pass A only; monotone verdict direction; survives only if gates keep it.
