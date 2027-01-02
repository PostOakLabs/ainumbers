# Proven properties

Known limit: an unbalanced transaction can be reported as balanced. The tool treats a line with no amount it can read, such as an indented comment, as an entry that makes up the difference. Check the accounts list for entries that are not real accounts.

Amounts too large for the tool to hold (about 1 followed by 308 zeros) are outside the model. The tool can give a wrong result for them. The tool counts in cents, so as written in a journal the limit is about 1.8 followed by 306 zeros; it applies to single amounts and to running totals.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. From about 90 trillion (2^53 cents) upward this can change accounts, the imbalanced list, the assertion failures, the counts, result_status, merkle_root and output_hash. Of 7243 compared inputs, many built around such amounts, 1892 differed, 24 of them in result_status. For example, with "A  90071992547409.93" and "B  -90071992547409.92" the proved result is a one-cent imbalance and the tool reports success. A running total within rounding of the size limit can also overflow in the tool.

The hash (or signature check) itself is not proved. The proof takes it as given and covers the logic around it.

The properties state that an output equals or satisfies a rule written in the same model.

1. The parsed count is the number of transactions the parsing rules of the model read from the journal text, and the unsupported lines are the ones those rules set aside.
2. The balanced count and the imbalanced list follow from each transaction: at most one entry without an amount, and known amounts adding to zero when none is missing.
3. The assertions checked, the assertion failures and the account balances follow from applying the entries in journal order.
4. The result is success exactly when the imbalanced list and the assertion failures are empty. The six envelope counts follow their lists.
5. The Merkle root is taken over one leaf per transaction, in journal order, each the model's leaf text of the transaction after the missing amount is filled in.
6. The input hash is over the journal text, and the output hash is over the findings written as the model writes them.
7. The schema, event type and source adapter texts are fixed.
8. Every transaction is either counted as balanced or listed. A listed one has a non-zero amount, or several missing amounts and the amount 0. Every assertion failure has an actual balance that differs from the expected one.
9. The model marks a journal as outside it exactly when a parsed amount, a running total inside a transaction or a running account balance reaches the size limit.
