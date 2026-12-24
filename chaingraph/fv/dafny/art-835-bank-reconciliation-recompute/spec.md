# Proven properties

Warning: the tool can report reconciled when no proof of cash was supplied: leaving that block out, or setting it to null, skips those checks and raises no warning. Every balance, date and reconciling item is only what the caller declares, an empty item list is accepted, and a declared adjustment can offset any difference. Stale items are listed and do not change the verdict. Do not treat a reconciled result as proof that a bank statement agrees with the books or that any item is real.

The properties state that an output equals or satisfies a rule written in the same model.

1. The verdict is input_refused or indeterminate exactly when the model's own input reading rules say so; it is reconciled exactly when the input is accepted, the adjusted bank and book balances are equal and, if a proof of cash is supplied, both columns foot and close to the declared balances; it is unreconciled exactly when the input is accepted and one of those fails.
2. The refusal code is the one those input reading rules give, and there is none otherwise.
3. For an accepted input, the as-of date, stale threshold and both declared balances are returned as read; otherwise they are null.
4. For an accepted input, the deposit and payment totals are the sums of the listed amounts and the bank and book adjustments are the sums of the declared effects for each side; the adjusted bank balance is statement plus deposits less payments plus bank adjustments, the adjusted book balance is ledger plus book adjustments, and the difference is the first less the second. Otherwise all are null.
5. The item counts are the lengths of the three accepted lists, and null otherwise.
6. The stale list is the one the model's rule gives: items older than the threshold, in item id order; it is empty when the input is not accepted.
7. The proof of cash carries each column's four figures, its footing difference and its difference from the declared balance, the movement difference and the two pass flags; it is null when none was supplied or the input is not accepted.
8. The warnings are INPUT_REFUSED for a refused input, the missing-field flags followed by INDETERMINATE for an indeterminate one, and otherwise the list the model's rule gives.
