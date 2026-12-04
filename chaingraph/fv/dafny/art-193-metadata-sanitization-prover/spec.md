# Proven properties

1. The model guarantees `o.total == |findings|`. Pins sanitization_record.counts.total.
2. The model guarantees `o.removed == CountAction(findings, "removed", 0)`. From pass A only; survives only if gates keep it.
3. The model guarantees `o.redacted == CountAction(findings, "redacted", 0)`. From pass A only; survives only if gates keep it.
4. The model guarantees `o.retained == CountAction(findings, "retained", 0)`. From pass A only; survives only if gates keep it.
5. The model guarantees `o.removed + o.redacted + o.retained == o.total`. Pins sanitization_record.counts.*.
6. The model guarantees `(file_type == "pdf" || file_type == "docx") ==> o.verdict == "not_verifiable"`. Pins verdict.
7. The model guarantees `!(file_type == "pdf" || file_type == "docx") && o.retained == 0 ==> o.verdict == "sanitized"`. Pins verdict.
8. The model guarantees `!(file_type == "pdf" || file_type == "docx") && o.retained > 0 ==> o.verdict == "partially_sanitized"`. Pins verdict.
9. The model guarantees `o.residual_count >= o.retained`. Pins residual_risks.length.
10. The model guarantees `file_type == "png" ==> o.residual_count >= o.retained + 1`. Pins residual_risks.length.
11. The model guarantees `file_type == "jpeg" && CountCategory(findings, "comment", 0) == 0 ==> o.residual_count >= o.retained + 1`. Pins residual_risks.length.
12. The model guarantees `has_bytes_before ==> o.bytes_before == bytes_before && has_bytes_after ==> o.bytes_after == bytes_after`. Pins sanitization_record.bytes_before, sanitization_record.bytes_after.
13. The model guarantees `o.file_type == file_type`. Pins sanitization_record.file_type.
14. The model guarantees `(file_type == "pdf" || file_type == "docx") ==> o.residual_count >= o.retained + 1`.
15. The model guarantees `digests_valid && digests_equal && |findings| > 0 ==> o.residual_count >= o.retained + 1`. From pass B only; survives only if gates keep it.
