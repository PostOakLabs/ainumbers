# Proven properties

Model provenance: model-written, text-only.

1. pins output_payload.verdict, one of "valid", "binding_mismatch", "incomplete_fields", "malformed". Dafny: ensures o.verdict == verdict_in
2. pins output_payload.binding_ok. Dafny: ensures o.binding_ok == binding_ok_in
3. pins checks.0.pass (certificate_structure_and_version). Dafny: ensures o.struct_ok == struct_ok_in
4. pins checks.2.pass (asset_ref_present) on the non-malformed branch. Dafny: ensures o.asset_ok == asset_ok_in
5. pins checks.3.pass (licensor_did_present) on the non-malformed branch. Dafny: ensures o.did_ok == did_ok_in
6. pins checks.4.pass (license_election_has_family_and_id). Dafny: ensures o.elec_ok == elec_ok_in
7. pins the early return: 1 check when malformed, 5 checks otherwise. Dafny: ensures o.check_count == check_count_in
8. recomputed_terms_hash is present only on the non-malformed branch; the driver emits null for NoStr. Dafny: ensures o.recomputed_hash == (if struct_ok_in then Str(recomputed_in) else NoStr)
9. pins the lowercased stored hash echoed in the terms_hash_matches detail. Dafny: ensures o.stored_lower == stored_lower_in
10. pins verdict precedence: malformed first, then binding mismatch, then incomplete fields, else valid. Dafny: ensures o.verdict == verdictFor(struct_ok_in, binding_ok_in, asset_ok_in, did_ok_in, elec_ok_in)
11. pins check-list length to the structure decision. Dafny: ensures o.check_count == checkCount(struct_ok_in)
12. binding is never reported true on the malformed early return. Dafny: ensures o.binding_ok ==> o.struct_ok
13. asset check is only emitted when the certificate is structured. Dafny: ensures o.asset_ok ==> o.struct_ok
14. did check is only emitted when the certificate is structured. Dafny: ensures o.did_ok ==> o.struct_ok
15. election check is only emitted when the certificate is structured. Dafny: ensures o.elec_ok ==> o.struct_ok
16. pins the asset_ref echo used by checks.2.detail. Dafny: ensures o.asset_ref == asset_ref_in
17. pins the licensor_did echo used by checks.3.detail. Dafny: ensures o.licensor_did == licensor_did_in
18. pins the family echo used by checks.4.detail. Dafny: ensures o.family == family_in
19. pins the id echo used by checks.4.detail. Dafny: ensures o.id == id_in
20. pins the full structure-and-version check from raw observations. Dafny: ensures o.struct_ok == structOk(cert_kind, version, version_is_string, asset_is_string, did_is_string, election_is_object, hash_is_string)
21. pins the case-insensitive SHA-256 digest comparison. Dafny: ensures o.binding_ok == (o.struct_ok && lowerAscii(stored_hash) == recomputed_hash)
22. pins asset_ref_present. Dafny: ensures o.asset_ok == (o.struct_ok && asset_ref != "")
23. pins licensor_did_present. Dafny: ensures o.did_ok == (o.struct_ok && licensor_did != "")
24. pins family/id type check; empty strings still pass because the kernel tests typeof, not emptiness. Dafny: ensures o.elec_ok == (o.struct_ok && family_is_string && id_is_string)
25. pins the verdict computed from the raw-input decisions. Dafny: ensures o.verdict == verdictFor(o.struct_ok, o.binding_ok, o.asset_ok, o.did_ok, o.elec_ok)
26. pins the check-list length computed from raw inputs. Dafny: ensures o.check_count == checkCount(o.struct_ok)
27. pins the model's ASCII case fold of the stored digest. Dafny: ensures o.stored_lower == lowerAscii(stored_hash)
28. pins the recomputed digest echo computed from raw inputs. Dafny: ensures o.recomputed_hash == (if o.struct_ok then Str(recomputed_hash) else NoStr)

## Notes

Scope note: the kernel computes SHA-256 over the JCS-canonical election_core; the twin driver reproduces that digest in JS as an observed input while TwinComputeFull in Dafny decides every structure check, digest comparison, case fold, presence check, and verdict. Mutation scores TwinCompute and function bodies only (0.80 at the gate floor). Twin note: 4 vectors (thin); measured max divergence 0.
