# Proven properties

Model provenance: model-written, text-only.

1. ensures record_valid == (|errors| == 0)
2. ensures error_count == |errors|
3. ensures warning_count == |warnings| (inner model only; the raw contract does not guarantee this field from a raw record, see the claim).
4. ensures sections_present == count of the four required sections whose section_results[s].present is true
5. ensures sections_required == 4
6. ensures errors == concat over [policy, insured_location, coverage, premium] of (if section absent then ["Missing required section: " + s] else [s + "." + f + " is required" for each required field f that is absent or null or ""]) ++ [policy_type error if any] ++ [date order error if effective_date >= expiration_date and both parse] ++ [payment_plan error if any] ++ ["coverage." + f + " must be a non-negative number" for each limit field present and null/undefined-free that is not finite or is negative]
7. ensures warnings == [construction_type warning if any] ++ [other_structures ratio warning if dwelling_limit > 0 and other_structures_limit > 0 and ratio > 0.5] ++ [PII warning if pii_fields_found is non-empty] (inner model only; see the claim).
8. ensures pii_fields_found == flatten(record) filtered to keys whose ASCII-lowercased form contains one of ssn, social_security, tax_id, date_of_birth, dob, drivers_license, credit_score, income (inner model only; see the claim).
9. ensures section_results == {policy, insured_location, coverage, premium} each {present: section key exists and is a non-null object, field_errors: required fields absent or null or ""} (inner model only; see the claim).
10. ensures standard_version == "openIDS-Homeowners-v1.0"
11. ensures table_source == "openIDS Homeowners Data Standard v1.0, AAIS / Linux Foundation, November 2025. Available at openids.org. Apache-2.0 licensed."
12. ensures regulatory_basis == "openIDS Homeowners Data Standard v1.0 (AAIS / Linux Foundation, November 2025). First open (Apache-2.0) homeowners insurance data standard. NOT an ACORD validator -- ACORD XML/AL3 is membership-licensed and not reproduced here."
13. ensures pii_note == "ZERO PII: structural/field validation only. Record content is inspected for field presence and type; personal data is flagged as a warning, not stored or logged."
14. ensures not_legal_advice == "Not legal or insurance regulatory advice. Insurance record format compliance must be verified by licensed insurance professionals and applicable state DOI requirements."

## Notes

Scope note: the twin driver calls TwinComputeFull with a RawVal tree and a constant recursion bound of 64 (fixture max nesting depth is 7), substituting {} when record is not a non-null object. The mutation scorer scores TwinCompute and function bodies only. Twin note: 2 vectors (thin); max divergence 0 on the current main kernel.
