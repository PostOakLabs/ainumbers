# Proven properties

Partial proof.

A difference of exactly the 0.01 tolerance can pass or warn either way: for 100 against 99.99 the tool warns and the proof passes, which changes XP-A03, pass_count, warn_count and overall_status. The tool only checks that fields are present and have the expected shape and that values match across the protocol blocks. It does not verify any signature, mandate, identity or payment, and a pass does not mean that a payment is authorised. The results of all other single checks are part of the model and were tested by comparison, but no property states them. Outside the proof: protocol blocks given as JSON text; a check note that shows a number which is not a whole number below 10^21; compared currencies that are not ASCII text; amounts checked against the intent limit that are text or lists holding digits; TTL times beyond whole numbers of 15 digits; an x402 maxAmountRequired of unusual size; and non-finite numbers. The compliance_flags list, the result envelope and its hash are not covered.

Most of its properties state that an output equals a rule written in the same model.

1. The counts, the overall status, the list of protocols, when each group of checks appears, and the results of checks AP2-I00, AP2-C03, AP2-C04 and ACP-R00 follow the stated rules, except the tolerance difference named above.
