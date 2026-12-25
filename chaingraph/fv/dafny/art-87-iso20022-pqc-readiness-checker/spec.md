# Proven properties

Known limits of the tool: missing data takes defaults, and an unrecognised signature scheme or algorithm is given a default size, so a score can look better than the facts support. An unrecognised current scheme also gets no score reduction. The sizes and the bloat factor are indicative figures; check the current publications.

Where the tool stops with an error on a messaging block or a field inside it, the model reports the input as outside this proof. It also reports as outside: a message_types value that is non-empty text, and a signature_scheme or pqc_algorithm that is a built-in JavaScript property name. When policy_parameters itself is null or missing the tool stops with an error; the model driver reads it as empty.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields that can differ are new_message_size_bytes and, at an exact tie or with a very large size, size_breach and readiness_score. In the comparison run 84 of 6000 distinct inputs differed through rounding. Example: with a maximum size of 32768.3 bytes the new size is shown as 31962.300000000003 where exact arithmetic gives 31962.3.

The properties state that an output equals a rule written in the same model.

1. An input is reported as outside the proof exactly when it meets the stated outside condition.
2. The current signature size follows from the signature scheme and the new signature size from the post-quantum algorithm, with RSA2048 and ML-DSA-65 as the defaults.
3. The new message size is the maximum size less the current signature size, not below zero, plus the new signature size, plus 512 bytes when a business application header is present; it is empty when the maximum size is not a number.
4. The size breach is true exactly when the new message size and the maximum size are both numbers and the new size is larger.
5. The bloat factor is the new signature size divided by the current one, rounded to one decimal.
6. The readiness score starts at 100, less 30 for a size breach, less 20 when there is no header and the algorithm name contains 87, and less 10 for an RSA2048 or ECDSA256 current scheme, not below zero.
7. The message types, the reference, the chosen algorithm, the signature sizes and the fixed texts are as stated.
