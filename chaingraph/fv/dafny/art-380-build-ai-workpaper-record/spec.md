# Proven properties

1. The model guarantees `o.c0 == (|tool_id_in| > 0)`. Pins checks.0.pass (receipt_tool_id_present).
2. The model guarantees `o.c1 == (|tool_version_in| > 0)`. Pins checks.1.pass (receipt_tool_version_present).
3. The model guarantees `o.c2 == isHex64(exec_hash_in)`. Pins checks.2.pass (receipt_execution_hash_valid, 64 lowercase hex after trim/lowercase).
4. The model guarantees `o.c3 == isSha256Digest(kernel_digest_in)`. Pins checks.3.pass (sha256: plus 64 lowercase hex).
5. The model guarantees `o.c4 == validClass(det_class_in)`. Pins checks.4.pass (one of the five declared determinism classes).
6. The model guarantees `o.c5 == (|conventions_in| > 0)`. Pins checks.5.pass (declared_conventions_present).
7. The model guarantees `o.c6 == (|standard_ref_in| > 0)`. Pins checks.6.pass (documentation_standard_ref_present).
8. The model guarantees `o.c7 == (|engagement_id_in| > 0)`. Pins checks.7.pass (engagement_id_present).
9. The model guarantees `o.c8 == (|reviewer_role_in| > 0)`. Pins checks.8.pass (reviewer_role_present).
10. The model guarantees `o.c9 == (|previous_hash_in| == 0 || isHex64(previous_hash_in))`. Pins checks.9.pass (empty or 64 lowercase hex).
11. The model guarantees `o.allvalid == (o.c0 && o.c1 && o.c2 && o.c3 && o.c4 && o.c5 && o.c6 && o.c7 && o.c8 && o.c9)`. Pins the allValid conjunction.
12. The model guarantees `o.tid == (if o.allvalid then Str(tool_id_in) else NoStr)`. Pins tool_identity.tool_id.
13. The model guarantees `o.tver == (if o.allvalid then Str(tool_version_in) else NoStr)`. Pins tool_identity.tool_version.
14. The model guarantees `o.kdig == (if o.allvalid then Str(kernel_digest_in) else NoStr)`. Pins tool_identity.kernel_digest.
15. The model guarantees `o.ehash == (if o.allvalid then Str(exec_hash_in) else NoStr)`. Pins evidence_binding.execution_hash.
16. The model guarantees `o.genat == (if o.allvalid && |generated_at_in| > 0 then Str(generated_at_in) else NoStr)`. Pins evidence_binding.generated_at.
17. The model guarantees `o.detclass == (if o.allvalid then Str(det_class_in) else NoStr)`. Pins limitations.determinism_class.
18. The model guarantees `o.conventions == (if o.allvalid then Str(conventions_in) else NoStr)`. Pins limitations.declared_conventions.
19. The model guarantees `o.revrole == (if o.allvalid then Str(reviewer_role_in) else NoStr)`. Pins sign_off.reviewer_role.
20. The model guarantees `o.revstmt == (if o.allvalid then Str(reviewer_statement_in) else NoStr)`. Pins sign_off.reviewer_statement (driver applies the default sentence).
21. The model guarantees `o.engid == (if o.allvalid then Str(engagement_id_in) else NoStr)`. Pins engagement.engagement_id.
22. The model guarantees `o.repperiod == (if o.allvalid && |reporting_period_in| > 0 then Str(reporting_period_in) else NoStr)`. Pins engagement.reporting_period.
23. The model guarantees `o.stdref == (if o.allvalid then Str(standard_ref_in) else NoStr)`. Pins documentation_standard_ref.
24. The model guarantees `o.prevhash == (if o.allvalid && |previous_hash_in| > 0 then Str(previous_hash_in) else NoStr)`. Pins previous_workpaper_hash.
25. The model guarantees `o.harec == (if o.allvalid && |reviewer_identity_in| > 0 then Ha(haRoleFor(reviewer_ha_role_in), exec_hash_in, reviewer_identity_in, reviewer_statement_in, |generated_at_in| > 0, generated_at_in) else NoHa)`. Pins ha_record and the section-27.1 role coercion.
26. The model guarantees `o.notice == NOTICE`. Pins zero_pii_notice (constant).
27. The model guarantees `o.disclaimer == DISCLAIMER`. Pins disclaimer (constant).
28. The model guarantees `(o.harec != NoHa) ==> o.allvalid`. An approval record is never emitted on invalid inputs.
