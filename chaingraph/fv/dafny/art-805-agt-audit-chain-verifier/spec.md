# Proven properties

Partial proof.

No signature is checked: signature_status is a fixed text. An intact chain only shows the entries match each other, not that they are genuine or complete. The hash (or signature check) itself is not proved. The proof takes it as given and covers the logic around it. The harness supplies SHA-256 from Node's built-in library in place of the tool's own code. Outside the proof: texts longer than 2,000 code units, objects with more than 500 keys, non-finite numbers and negative zero. The compliance_flags list is not covered.

Most of its properties state that an output equals a rule written in the same model.

1. Given the SHA-256 hash supplied by the harness, the chain checks, break list, root match, rejections and the covered fields follow the stated rules.
