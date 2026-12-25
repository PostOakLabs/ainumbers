# Proven properties

Partial proof.

It does not cover these output fields: head_hash.

Most of its properties state that an output equals a rule written in the same model.

This tool records an index head and the signature and chain verification results the caller supplies. It verifies no signature or chain itself and does not show that the publisher or the published data is genuine.

The head hash is computed by the tool outside the model. It is not covered by the proof and was not compared, and neither is the error the tool reports if computing that hash fails.

The properties state that an output equals a rule written in the same model.

1. The head check runs first: if the head fails any head validation, structural_error is the first failing head error message.
2. The head must be an object with a non-empty string stream, a signer starting with "did:key:", and a seq that is a non-negative integer.
3. Its prev_head_hash must be null or a "sha256:" digest of 64 lowercase hex digits, its root must be such a digest, and its timestamp must start with YYYY-MM-DDTHH:MM:SS.
4. Its rotates_to, when present, must start with "did:key:", and its proof must be an object with type "DataIntegrityProof", cryptosuite "eddsa-jcs-2022", proofPurpose "assertionMethod", a proofValue starting with "z", and verificationMethod equal to signer.
5. After the head passes, signature_verification is checked next; if it fails, structural_error is the first failing signature_verification error message.
6. That check requires signature_verification to be an object with a boolean verified field and a non-empty string verified_by field.
7. After that, when seq is above 0 and prior_head is present, prior_head is validated by the same head rules and its first error becomes structural_error.
8. Then, if seq is above 0 and prior_head is present and valid, chain_verification is checked by the same claim rules and its first error becomes structural_error.
9. When the head and signature_verification are valid, seq is 0 and prev_head_hash is not null, structural_error is "head.seq is 0 (genesis) but head.prev_head_hash is not null.".
10. When the head and signature_verification are valid, no prior_head or chain_verification error applies, seq is above 0, and prev_head_hash is present but null, structural_error is the text "head.seq is greater than 0 but head.prev_head_hash is null (only a genesis head may omit prev_head_hash).".
11. When the head and verification claims pass and no genesis or prior_head error applies, structural_error is null.
12. When structural_error is not null, stream, signer and seq_no are null.
13. When structural_error is not null, prev_head_hash, root and timestamp are null.
14. When structural_error is null, stream, signer and seq_no are copied from the head's stream, signer and seq fields.
15. When structural_error is null, prev_head_hash, root and timestamp are copied from the head's prev_head_hash, root and timestamp fields.
16. is_genesis is true exactly when structural_error is null and seq_no is 0.
17. When structural_error is not null, signature_valid and signature_verified_by are null.
18. When structural_error is null, signature_valid is signature_verification's verified value and signature_verified_by is its verified_by value.
19. When structural_error is null, is_genesis is false and prior_head is present, chain_valid and chain_verified_by are copied from chain_verification's verified and verified_by fields.
20. When structural_error is not null, or is_genesis is true, or prior_head is absent, chain_valid and chain_verified_by are null and chain_errors is an empty array.
21. When structural_error is null, is_genesis is false, prior_head is present and chain_verification.errors is an array, chain_errors is that errors array.
22. When structural_error is null, is_genesis is false and prior_head is present, but chain_verification.errors is not an array, chain_errors is an empty array.
23. When the head field is absent, rotates_to is null.
24. When head is present and is null, false, 0 or the empty string, rotates_to equals the head value itself.
25. When head is present and not null, false, 0 or the empty string, rotates_to is the head's rotates_to field, or null when that field is absent or head is not an object.
26. not_proven is a fixed array of five objects in order, each with an item and a detail text; the items are "Signature / chain verification", "Equivocation detection", "Rebalance / correction-cycle enforcement", "Root-artifact authenticity" and "BMR / SEBI compliance".
27. Each detail in not_proven is a fixed explanatory text stating a limit of what this node shows.
28. fence is a fixed text stating that the node never accepts or handles private key material and never runs Ed25519 verification itself.
29. regulatory_framework is a fixed text citing SPEC.md HEAD-1 and INDEX-LINEAGE-BUILD-SPEC.md, saying the head-commit primitive is applied to an index or benchmark administrator's publication stream and is not a BMR or SEBI scope determination or an RDARR-style compliance requirement.
30. When structural_error is null, errors is an empty array.
31. When structural_error is not null, errors is an array holding only structural_error.
