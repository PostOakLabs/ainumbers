# Proven properties

Known limits of the tool: a missing or unreadable movement is read as 0, and a negative or missing input can yield an apparently valid zero closing balance. Reconcile the opening balance and every movement to the records, apply the allocation rules of IFRS 17 separately, and do not treat a zero closing amount as valid on this tool's word alone.

An input holding a whole number beyond 9007199254740991 in either direction, or leading to a computed figure beyond it, is outside this proof.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields that can differ are closing_lc, pre_release, fully_reversed and lc_valid. In the comparison run 325 of 6000 distinct inputs, many chosen to sit on the limits, differed through rounding, and this happens with ordinary one-decimal amounts. Example: with an opening balance of 0.1, an addition of 0.7 and a release of 0.8 the tool reports the release as too large (lc_valid false) although exact arithmetic says it is exactly the balance.

The properties state that an output equals a rule written in the same model.

1. The tool stops with an error exactly when the input or the loss component is missing where the tool reads it, or a movement cannot be read as a number.
2. Each movement is the supplied number, else 0.
3. The balance before release is opening plus additions, less the reversal limited to what is available, plus other adjustments.
4. The closing balance is that amount less the release limited to it, not below 0.
5. Fully reversed means a zero closing balance with a positive opening balance, and the result is valid exactly when neither the reversal nor the release is too large; the flags follow the same conditions.
