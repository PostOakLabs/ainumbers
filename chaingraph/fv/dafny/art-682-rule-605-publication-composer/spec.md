# Proven properties

Known limits of the tool: it builds rows from the caller's own totals and spreads and reads no market or order data. Every declared category row repeats the same overall ratio, order count and share count; nothing is computed per category. Categories are free text. Counts and spreads must be numbers, not text.

An input holding a whole number beyond 9007199254740991 in either direction, or a ratio beyond it, is outside this proof.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The model reads each number as the decimal value written. The fields that can differ are trace, eq_ratio and publication_rows. In the comparison run 3 of 6000 distinct inputs, many chosen to sit on the limits, differed through rounding. Example: an effective spread of 74.82 and a quoted spread of 4 have an exact ratio of 18.705; the tool gives 18.7 and the proof 18.71.

The properties state that an output equals a rule written in the same model.

1. The result is accepted exactly when every input check passes; otherwise the failed checks are listed in order, with the matching trace text and flags.
2. The effective-to-quoted ratio is the effective spread over the quoted spread, rounded to two decimals.
3. There is one publication row for each declared category, carrying that ratio and the supplied order and share counts, and there is no row list without declared categories.
4. The trace states the two spreads to one decimal and the ratio, and the overall status of an accepted result is the fixed text PUBLICATION_ROWS_BUILT.
