# Proven properties

Partial proof.

It does not check who holds the supplied public key, that a receipt is genuine, or that any transfer happened or is final. The hash (or signature check) itself is not proved. The proof takes it as given and covers the logic around it. The test harness supplies the UTF-8 encoding of the field text, the chosen hash applied twice to it (computed_hash), and the signature check, using the hash and signature code copied from the tool's own file. The compliance_flags list is not covered.

Most of its properties state that an output equals a rule written in the same model.

1. The field order check, the signature result given the check function, the input errors, the hash choice and the fixed fields follow the stated rules, given the hash functions.
