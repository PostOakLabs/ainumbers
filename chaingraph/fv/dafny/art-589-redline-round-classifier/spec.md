# Proven properties

Partial proof.

The tool does not check that the prior round digest matches any earlier round: it checks only its form.

It covers only inputs the driver can pass to the model; it refuses non-finite numbers, negative zero and values that are not plain data.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. The classifications are exactly the input entries that have a segment id and a prior or current text, in input order, with the id trimmed and the three texts echoed.
2. Each entry is NEW, DELETED, ACCEPTED, REVERTED or MODIFIED according to how its current text compares with its prior and baseline texts.
3. changed is true for every kind except ACCEPTED, and each changed entry has a diff whose parts rebuild the prior and current texts.
4. The counts match the classifications, and the transcript is exactly the changed entries in order.
5. The round chain status is ROOT, LINKED or REJECTED according to the round number and the form of the prior round digest, and the verdict and reason follow from it and the number of entries.
