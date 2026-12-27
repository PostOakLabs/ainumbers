# Proven properties

Partial proof.

No signature is checked, and revocation status is only reported as supplied: no registry is consulted. The hash string for each credential is computed in the test harness with the tool's own code and is not proved. It does not check that any identifier, issuer or credential is real or trusted. Lower-casing is modelled for plain ASCII letters only. The compliance_flags list is not covered.

Most of its properties state that an output equals a rule written in the same model.

1. Given each credential's computed hash string, the result, the chain depth, the root match and the lists of hash failures, edge failures and reported revocation status follow the stated rules.
