# Proven properties

Known limits of the tool: a missing or unreadable number is read as 0, which can report a trigger as met, so check that every input was supplied. An unknown trigger type is treated as a threshold trigger. In tiered mode an index that no tier covers, including an empty table, gives the full coverage amount (up to the limit). The index value is the caller's own figure and is not checked against any source.

An input holding a whole number beyond 9007199254740991 in either direction, or leading to a computed figure beyond it, is outside this proof.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields that can differ are payout_amount and the copy of it in trigger_receipt. In the comparison run 16 of 6000 distinct inputs, chosen to sit on the limits, differed through rounding. Example: a coverage amount of 1.005 is paid as 1 where exact arithmetic gives 1.01.

The properties state that an output equals a rule written in the same model.

1. The tool stops with an error exactly when a number field or a tier cannot be read.
2. The trigger type is one of the three known types, else threshold; the coverage, parametric limit (default the coverage), index and threshold are the supplied values.
3. The trigger fraction is 1 or 0 for a threshold trigger, the matched tier's percentage or 1 when no tier matches for a tiered trigger, and the position of the index between threshold and maximum, kept between 0 and 1, for a linear index.
4. The payout is coverage times that fraction, not above the parametric limit, rounded to two decimals, and the trigger is reported hit according to the type's rule.
5. The matched tier index and the trigger receipt carry those same values, and the version, source and note texts are fixed.
