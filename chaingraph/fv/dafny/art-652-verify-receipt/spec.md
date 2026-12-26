# Proven properties

Partial proof.

This proof does not show that the issuer is who they claim to be, that the key is still trusted, or that anything the receipt says is true. A passing result is not a statement that the receipt is genuine. The hash (or signature check) itself is not proved. The proof takes it as given and covers the logic around it. The test harness supplies SHA-256, SHA-512 and the signature check, builds the text that is signed and the text of the previous receipt that is chain-hashed, turns receipt fields into text, and passes a non-object receipt as missing.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. The checks list is built from the schema, hash-field format, signature and previous-link rules in their stated order.
2. The receipt is valid exactly when no check failed, and the failed codes and errors list the failed checks.
