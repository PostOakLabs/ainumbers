# Proven properties

Partial proof.

Warning: the tool's rounding can wrongly flag documents that sit exactly on a limit. A total exactly one cent off is allowed, but the tool often calls it inconsistent (22 at 180.91 with a total of 3980.03). Two prices for the same goods exactly 10% apart are allowed, but the tool often raises a red flag (97.60 and 107.36). The invoicing deviation is rounded to one decimal before the 20% test, so a deviation of about 20.05% can come out as 20 or 20.1, which changes the red-flag list. merkle_root is the one field of the published example not compared.

merkle_root is added by a later step of the tool and is not covered. The text of the amount mismatch message is put together outside the proof, and capital letters outside A to Z are outside it. This screen does not check that any document is genuine, and no result here clears a transaction. This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here, including a different red-flag list or verdict. 270 of 4,000 inputs built to sit on the limits differed, in the amount mismatches, the invoicing deviation, the red-flag list or the verdict. It is not a sanctions, fraud or anti-money-laundering determination.

It does not cover these output fields: merkle_root.

Most of its properties state that an output equals a rule written in the same model.

1. The mismatch list, the consistency verdict, the invoicing deviation, the red-flag list and the document count follow the stated rules in exact arithmetic.
