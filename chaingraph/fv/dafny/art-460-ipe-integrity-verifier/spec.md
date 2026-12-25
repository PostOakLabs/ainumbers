# Proven properties

Known limits of the tool: missing or unreadable row counts and control totals are treated as 0 and a negative tolerance counts as 0, so a confirmed result does not show that counts or totals were supplied. Check separately. Row counts are cut to whole numbers before they are compared. The two hashes are caller-supplied texts that are trimmed and compared; the tool computes neither and reads no report or extract.

An input holding a whole number beyond 9007199254740991 in either direction, or a total difference beyond it, is outside this proof.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields that can differ are control_total_delta, total_within_tolerance, discrepancies and integrity_status. In the comparison run 121 of 6000 distinct inputs, many chosen to sit on the limits, differed through rounding. Example: totals of 0.1 and 0.4 with a tolerance of 0.3 are reported as an exception (difference 0.30000000000000004) although exact arithmetic puts them within tolerance.

The properties state that an output equals a rule written in the same model.

1. The tool stops with its conversion error exactly when a hash or number field cannot be converted.
2. Each hash is the trimmed supplied text, or empty, and the hashes match exactly when both are present and equal.
3. The row counts are the supplied numbers cut to whole numbers, and they match exactly when equal.
4. The control totals are the supplied numbers, the difference is report less source, the tolerance is not below 0, and the total is within tolerance exactly when the size of the difference does not exceed it.
5. The discrepancies list each failed check in order, the status is confirmed exactly when there is none, and the flags say the same.
