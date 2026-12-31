# Proven properties

Partial proof.

Nothing is hashed or signature-checked: the tool compares the text the caller supplies, and so does the proof. It does not check that any timestamp authority issued anything, that any document matches any hash, or that any time is true. The compliance_flags list is not covered.

Most of its properties state that an output equals a rule written in the same model.

1. The hash match, timestamp consistency, algorithm match and verified fields follow the stated rules from the supplied inputs.
