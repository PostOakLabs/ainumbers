# Proven properties

Partial proof.

The hash (or signature check) itself is not proved. The proof takes it as given and covers the logic around it. The proof's test harness supplies its own SHA-256, SHA-512 and Ed25519 functions and puts values into JSON text. An attestation that passes these checks is not shown to be true, issued by a trusted party, or about the right subject. The compliance_flags list was not compared.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. There is one result per supplied attestation and the count equals that number; the zero-attestation caveat flag is always true.
2. For each attestation, the pointer, type, structural check, verifiability and freshness fields follow the stated rules, with SHA-256 and Ed25519 verification taken as given.
