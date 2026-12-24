# Proven properties

1. The model guarantees `o.total == |findings|`. Pins sanitization_record.counts.total.
2. The model guarantees `o.removed == CountAction(findings, "removed", 0)`. From pass A only; survives only if gates keep it.
3. The model guarantees `o.redacted == CountAction(findings, "redacted", 0)`. From pass A only; survives only if gates keep it.
4. The model guarantees `o.retained == CountAction(findings, "retained", 0)`. From pass A only; survives only if gates keep it.
5. The model guarantees `o.removed + o.redacted + o.retained == o.total`. Pins sanitization_record.counts.*.
6. The model guarantees `(file_type == "pdf" || file_type == "docx") ==> o.verdict == "not_verifiable"`. Pins verdict.
7. The model guarantees `!(file_type == "pdf" || file_type == "docx") && o.retained == 0 ==> o.verdict == "sanitized"`. Pins verdict.
8. The model guarantees `!(file_type == "pdf" || file_type == "docx") && o.retained > 0 ==> o.verdict == "partially_sanitized"`. Pins verdict.
9. The model guarantees `o.residual_count >= o.retained`. This is a lower bound, not an exact count (see the claim).
10. The model guarantees `file_type == "png" ==> o.residual_count >= o.retained + 1`. This is a lower bound, not an exact count (see the claim).
11. The model guarantees `file_type == "jpeg" && CountCategory(findings, "comment", 0) == 0 ==> o.residual_count >= o.retained + 1`. This is a lower bound, not an exact count (see the claim).
12. The model guarantees `has_bytes_before ==> o.bytes_before == bytes_before && has_bytes_after ==> o.bytes_after == bytes_after`. Guarantees after-byte equality only under the grouped antecedent; see the claim.
13. The model guarantees `o.file_type == file_type`. Pins sanitization_record.file_type.
14. The model guarantees `(file_type == "pdf" || file_type == "docx") ==> o.residual_count >= o.retained + 1`.
15. The model guarantees `digests_valid && digests_equal && |findings| > 0 ==> o.residual_count >= o.retained + 1`. From pass B only; survives only if gates keep it.
