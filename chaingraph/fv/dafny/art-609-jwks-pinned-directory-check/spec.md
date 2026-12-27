# Proven properties

Partial proof.

It checks a digest, not that the keys belong to anyone. SHA-256 is supplied by the test harness and is not proved; the proof takes it as given and covers the logic around it. The compliance_flags list is not covered.

Most of its properties state that an output equals a rule written in the same model.

1. Given the SHA-256 hash supplied by the harness, the covered checks and fields follow the stated rules.
