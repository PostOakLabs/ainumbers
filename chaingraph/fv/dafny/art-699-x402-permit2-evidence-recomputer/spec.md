# Proven properties

Partial proof.

The hash (or signature check) itself is not proved. The proof takes it as given and covers the logic around it. It does not check who signed anything or read any chain: it recomputes the typed-data digest from the values supplied and reports facts about them. The hash function is supplied by the proof's test harness, which also turns each number into its JavaScript text. Inputs where a chain id, time, amount, nonce or expiry is given as a number (not text) larger in size than 9007199254740991 are outside the proof; none of the 9,000 compared inputs were. The compliance_flags list was not compared.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. Each output field (verdict, errors, warnings, reasons, domain, type string, the hash values, message, payment binding, time window, nonce facts, allowance expiry, signature form, hand-off records and scope note) is the stated rule over the inputs, with the hash function taken as given; very large chain ids, times and similar numbers fall outside the model.
