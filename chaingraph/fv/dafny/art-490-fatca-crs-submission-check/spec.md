# Proven properties

1. The model guarantees `o.record_count == record_count`. Pins record_count.
2. The model guarantees `o.finding_count == |finding_flags|`. Pins finding_count after suppression.
3. The model guarantees `o.fail_count == |finding_flags|`. Pins fail_count (every finding this kernel emits has pass false).
4. The model guarantees `o.suppressed_finding_count == suppressed_count`. Pins the suppression audit trail count.
5. The model guarantees `o.clean == (o.finding_count == 0)`. Pins the clean-submission condition.
