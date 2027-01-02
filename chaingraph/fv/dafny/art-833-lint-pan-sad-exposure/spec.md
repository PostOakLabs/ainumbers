# Proven properties

Partial proof.

It sees no card data or system, checks no declaration and makes no payment. It is not a PCI DSS assessment.

Most of its properties state that an output equals a rule written in the same model.

This tool checks declared card data display, storage and digest settings.

The properties state that an output equals a rule written in the same model.

1. The display ceilings are always the first 6 and last 4 digits.
2. Input is refused exactly when validation finds a reason; the verdict is then "input_refused", with no findings or review items and zero counts.
3. Refusal issues are one joined line starting "input refused: " without a record or stored elements, and one prefixed line per reason otherwise.
4. An accepted record has no refusal reasons, and each named card number field shows its revealed prefix, suffix and verdict.
5. A field is "full_display" when shown fully or with no display directive, "exceeds_ceiling" above 6 or 4 digits, and "within_ceiling" otherwise.
6. A non-empty alias_template and every non-empty search index expression are analysed for the digits they reveal.
7. Fully described stored elements get a retention verdict: "no_sad_element" for class "none", otherwise "sad_stored_after_authorization" for persistent storage after authorization.
8. Otherwise after-authorization storage is "manual_review_required", and anything else is "not_after_authorization".
9. Deterministic digests are judged "digest_target_not_entire_pan", "digest_unkeyed" or "entire_pan_keyed" from their target and keying.
10. Findings cover card fields, aliases and search expressions that exceed the ceiling, and full display declared by any of them.
11. Findings also cover sensitive data persistently stored after authorization, and digests that are not over the whole card number or are unkeyed.
12. Manual review covers sensitive data kept after authorization in non-persistent storage.
13. It also covers a keyed digest of the whole card number beside a field within the display ceiling.
14. It also covers an alias or search expression whose revealed digits cannot be worked out.
15. issues lists each finding and then each review item as code and message.
16. Both counts match their lists, and manual_review_required is true exactly when there is a review item.
17. The verdict is "findings_present" with any finding, otherwise "manual_review_required" with any review item, and otherwise "no_findings".
18. container_path and record_type are echoed as supplied.
