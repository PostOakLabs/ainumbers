Warning: this tool can accept data that it is meant to reject, and it records what a verifier declares without checking it. Do not rely on it as proof of identity or as proof that no personal data was passed in. The hash (or signature check) itself is not proved. The proof takes it as given and covers the logic around it. The session receipt is left out of the proof.

# Proven properties

The properties state what each output is, in terms of rules written in the same model.

1. The list of rejected fields: each of five raw-data fields that is supplied, and each of the two digest fields that is supplied and does not have the shape of a digest; the input is rejected exactly when that list is not empty.
2. The session record: the trimmed text fields, the true or false verdicts, the finite numbers, and the manifest digest and whether one is present.
3. The document digest, which is left out when a commitment scheme is declared and the scheme or the digest does not meet it, together with the recorded rejections and whether the digest is marked as a commitment.
4. The list of missing identifying fields, and that the session is complete exactly when that list is empty.
