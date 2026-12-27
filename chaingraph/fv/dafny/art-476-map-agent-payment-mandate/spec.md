# Proven properties

Partial proof.

The tool can lose data from the current AP2 Payment Mandate shape without recording every loss. The hash (or signature check) itself is not proved. The proof takes it as given and covers the logic around it. It does not check that any mandate is genuine, signed or authorised, or that any payment happened; it is not a payment control. The test harness supplies the SHA-256 function.

Most of its properties state that an output equals a rule written in the same model.

1. The refusals, the common field record, the translated mandate, the missing and lost field lists and the receipt follow the stated rules, given the hash function.
