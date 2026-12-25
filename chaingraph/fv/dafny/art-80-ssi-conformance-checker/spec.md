# Proven properties

Known limits of the tool: it checks only the values it is given, and missing values and caller-supplied yes answers are not verified against any source, so a record with no flag does not show that the instruction is correct or current. Check each instruction separately.

An input holding a whole-number age or threshold beyond 9007199254740991 is outside this proof.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields that can differ are match_rate and golden_source_coverage_pct, in the last shown decimal. In the comparison run 1 of 6000 distinct inputs, chosen to sit on a limit, differed through rounding.

The properties state that an output equals a rule written in the same model.

1. The tool stops with an error exactly when the input or a record cannot be read, with the matching message.
2. The record list is flagged record by record according to the four stated checks, and clean records are the total less the flagged ones.
3. The counts of stale, incomplete, badly formatted and non-golden records are the numbers of records failing each check.
4. The match rate is clean records over total, and the golden source coverage is golden records over total, each as a percentage to one decimal, with the stated values for an empty list.
5. The threshold echoes the supplied value, the reference texts and note are fixed, and the flags follow the checks.
