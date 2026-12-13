# Proven properties

1. The model guarantees `o.structure_valid == (o.error_count == 0)`.
2. The model guarantees `o.error_count == errorCount(mf, et, c, p, rd, pd, eo, ed, ad, qp, qf, q)`.
3. The model guarantees `o.readiness_pct == readiness(o.error_count)`.
4. The model guarantees `o.message_function == (if validFunction(mf) then mf else "UNKNOWN")`.
5. The model guarantees `o.event_type == (if |et| == 0 then NoStr else Str(et))`.
6. The model guarantees `o.reference_id == (if |rid| == 0 then NoStr else Str(rid))`.
7. The model guarantees `o.table_version == TABLE_VERSION`.
8. The model guarantees `o.table_source == TABLE_SOURCE`.
9. The model guarantees `o.dtcc_operator_mandate_basis == MANDATE_BASIS`.
10. The model guarantees `o.disambiguation == DISAMBIGUATION`.
11. The model guarantees `o.pii_note == PII_NOTE`.
12. The model guarantees `o.not_legal_advice == NOT_LEGAL_ADVICE`.
13. The model guarantees `0 <= o.error_count <= 13`.
14. The model guarantees `(o.message_function == "UNKNOWN") == !validFunction(mf)`.
