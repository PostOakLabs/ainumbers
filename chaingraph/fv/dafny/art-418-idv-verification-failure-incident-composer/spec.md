# Proven properties

1. The model guarantees `o.receipt_missing == (sessionId == NoStr || receiptHash == NoStr)`. Pins the link-missing condition behind IS2_SESSION_RECEIPT_LINK_MISSING; session_id must be a nonempty string, receipt_hash any string.
2. The model guarantees `o.receipt_wf == wf(receiptHash)`. Pins session_receipt.receipt_hash_well_formed; regex /^(sha256:)?[0-9a-f]{16,}$/i.
3. The model guarantees `o.failure_coerced == !knownType(declType)`. Pins failure_classification.failure_type_coerced_from_unknown_type.
4. The model guarantees `o.failure_type == resolvedType(declType)`. Pins failure_classification.failure_type, coerced to "other".
5. The model guarantees `o.severity_coerced == !knownSeverity(declSeverity)`. Pins failure_classification.severity_coerced_from_forbidden_class.
6. The model guarantees `o.severity == resolvedSeverity(declSeverity)`. Pins failure_classification.severity_class, coerced to "warning".
7. The model guarantees `o.evidence_count == countValid(evTypes, evDigest)`. Pins output_payload.evidence_count; only otel_span/in_toto_link with a nonempty digest count.
8. The model guarantees `o.invalid_count == countInvalid(evTypes, evDigest)`. Pins output_payload.invalid_evidence_count.
9. The model guarantees `o.status_coerced == !knownStatus(declStatus)`. Pins remediation.status_coerced_from_forbidden_class; a missing status coerces.
10. The model guarantees `o.status == resolvedStatus(declStatus)`. Pins remediation.status, coerced to "open".
11. The model guarantees `o.esc_wf == wf(escHash)`. Pins escalation_cross_link.escalation_record_hash_well_formed.
12. The model guarantees `o.fail_wf == wf(failHash)`. Pins escalation_cross_link.failure_receipt_hash_well_formed.
13. The model guarantees `o.cross_linked == (escHash != NoStr || failHash != NoStr)`. Pins output_payload.cross_linked.
14. The model guarantees `o.cross_malformed == ((escHash != NoStr && !o.esc_wf) || (failHash != NoStr && !o.fail_wf))`. Pins IS2_ESCALATION_CROSS_LINK_MALFORMED; a null hash is not malformed.
15. The model guarantees `o.claim == claimStrength(o.receipt_missing, o.evidence_count)`. Pins output_payload.record_claim_strength: insufficient / declared-only / evidence-backed.
16. The model guarantees `o.evidence_count + o.invalid_count == |evTypes|`. From the CountBounds lemma; partitions the evidence rows.
