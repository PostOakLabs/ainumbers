# Proven properties

1. The model guarantees `o.structure_type == structureType(has_adr, structured_count, has_country, has_town, adr_count)`. Pins output_payload.structure_type; five-way branch with twnNm excluded from structured_count.
2. The model guarantees `o.error_count == errorCount(o.structure_type, adr_count, long_lines, duplication_count, country_invalid)`. Pins output_payload.error_count.
3. The model guarantees `o.compliant == (o.error_count == 0 && (o.structure_type == "FULLY_STRUCTURED" || o.structure_type == "HYBRID"))`. This is the model's Boolean rule; the tool can return indeterminate (see the claim).
4. The model guarantees `o.readiness_pct == (if o.compliant then 100 else maxInt(0, 100 - o.error_count * 20))`. Uses the model's Boolean result and can differ from the tool (see the claim).
5. The model guarantees `o.compliant ==> o.error_count == 0`. Monotone verdict direction; survives if gates keep it.
