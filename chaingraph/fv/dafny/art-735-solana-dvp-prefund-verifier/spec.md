# Proven properties

Partial proof.

It does not check anything on a blockchain, that a record exists or that any party agreed to it; it compares pasted values only. The compliance_flags list is not covered. When an input is refused, the test harness, not the proof, fills in the fixed fields: the refused marks, the manual review mark, the empty values and lists, and the pairing of the refusal code with its text. It also fills in the fixed error_direction text.

Most of its properties state that an output equals a rule written in the same model.

1. The refusals, the owner, length, terms, date and extension checks, the failed check list, the trust flags, the record and the pass or fail result follow the stated rules.
