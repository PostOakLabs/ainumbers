# Proven properties

1. The model guarantees `o.decoded_type == decoded_type_in`.
2. The model guarantees `o.mode == (if decoded_type_in == PAYMENT_PAYLOAD then MODE_LINT else MODE_DECODE)`.
3. The model guarantees `o.is_json == is_json_in`.
4. The model guarantees `o.findings == (if obj_present then (if decoded_type_in == PAYMENT_PAYLOAD then lintFindings(lint) else []) else [Finding(0, DECODE_ERROR_CODE)])`.
5. The model guarantees `o.errors == countLevel(o.findings, 0)`.
6. The model guarantees `o.warnings == countLevel(o.findings, 1)`.
7. The model guarantees `o.passes == countLevel(o.findings, 2)`.
8. The model guarantees `o.score == scoreOf(o.errors, o.warnings)`.
9. The model guarantees `o.scheme == scheme_in`.
10. The model guarantees `o.network == network_in`.
11. The model guarantees `o.has_accepts == has_accepts_in`.
