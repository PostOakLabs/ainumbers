# Proven properties

Partial proof.

The hash (or signature check) itself is not proved. The proof takes it as given and covers the logic around it. The proof's test harness supplies the SHA-256 and Ed25519 functions, puts the version time, parameters, scid, state and expected document into sorted-key JSON text, turns values to text or numbers, and passes a did that is not text straight back. The tool never fetches a DID document and uses a simplified entry hash, so it is not a full did:webvh conformance check. When an entry's list of proofs contains a null, the tool can stop with an error where the proof gives a result. The compliance_flags list was not compared.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. The output echoes the did text; entries checked, current version id, deactivation and the failure list are what the stated walk over the first entries of the log gives, with the hash and signature checks taken as given; the log is valid exactly when the failure list is empty.
