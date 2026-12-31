# Proven properties

Model provenance: model-written, text-only.

1. document_sha256 is the as-transmitted digest string when the supplied document field is a string, otherwise null. Dafny: ensures o.document_sha256 == docOut
2. embedded_xml_sha256 is the embedded XML digest string when the supplied document field is a string, otherwise null. Dafny: ensures o.embedded_xml_sha256 == xmlOut
3. format passes through the supplied format string when it is a string, otherwise null. Dafny: ensures o.format == fmtOut
4. parsed_ok is true only when both the document digest and the format are non-empty strings. Dafny: ensures o.parsed_ok == parsed
5. format_gate_passed is true only when format_validation is an object whose structural_completeness field is exactly true. Dafny: ensures o.format_gate_passed == fmtGate
6. vat_gate_passed is true only when vat_verification is an object whose consistent field is exactly true. Dafny: ensures o.vat_gate_passed == vatGate
7. validated is the conjunction of parsed_ok, format_gate_passed and vat_gate_passed. Dafny: ensures o.validated == (parsed && fmtGate && vatGate)
8. claim_strength is the fixed verified string when validated, otherwise the fixed unverified string. Dafny: ensures o.claim_strength == (if o.validated then CLAIM_VERIFIED else CLAIM_UNVERIFIED)
9. the first step entry reports the format-validation gate result. Dafny: ensures o.step0_passed == fmtGate
10. the second step entry reports the VAT-calculation gate result. Dafny: ensures o.step1_passed == vatGate
11. the third step entry is always passed, since the mandate router is recorded unconditionally. Dafny: ensures o.step2_passed == true
12. routed_mandate is the supplied mandate object or null, with no transformation of its fields. Dafny: ensures o.routed_mandate == mandate
13. a verified claim implies validated. Dafny: ensures o.validated ==> o.claim_strength == CLAIM_VERIFIED
14. an unverified claim implies not validated. Dafny: ensures !o.validated ==> o.claim_strength == CLAIM_UNVERIFIED
15. validated implies all three underlying decisions passed. Dafny: ensures o.validated ==> (o.format_gate_passed && o.vat_gate_passed && o.parsed_ok)
16. a failed format gate forces the verdict unverified. Dafny: ensures !o.format_gate_passed ==> !o.validated
17. a failed VAT gate forces the verdict unverified. Dafny: ensures !o.vat_gate_passed ==> !o.validated
18. a missing digest or format forces the verdict unverified. Dafny: ensures !o.parsed_ok ==> !o.validated
19. release_gate_policy is the constant review_required. Dafny: ensures o.ha_release_policy == RELEASE_POLICY
20. release_gate_role is the constant reviewer. Dafny: ensures o.ha_release_role == RELEASE_ROLE
21. override_gate_policy is the constant emergency_override. Dafny: ensures o.ha_override_policy == OVERRIDE_POLICY
22. enforcement is the constant schema_only_pending_HA-RETRO-1. Dafny: ensures o.ha_enforcement == ENFORCEMENT
23. the honesty disclaimer is a fixed string, never a claim of legal validity or tax compliance. Dafny: ensures o.not_legal_advice == NOT_LEGAL_ADVICE

## Notes

Scope note: the twin driver calls TwinComputeFull; routed_mandate members are read as string slots (non-string members become null, so only string members are twinned). The compare config omits parsed_ok because the kernel computes it internally and does not emit it (the model proves it; validated is compared). Driver steps tool_id and mcp_name strings are static output shaping. The mutation scorer scores TwinCompute and function bodies only. Twin note: 3 vectors (thin); max divergence 0 on the current main kernel.
