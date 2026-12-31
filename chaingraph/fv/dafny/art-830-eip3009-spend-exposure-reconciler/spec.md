# Proven properties

Partial proof.

The tool does not check signatures or read any chain: every ledger entry and event row is taken as pasted.

It covers only inputs the driver can pass to the model; it refuses non-finite numbers, negative zero and values that are not plain data.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. A call is refused exactly when a refusal reason is found, and a refused call returns no entries, discrepancies or aspects.
2. Each ledger entry is settled, canceled, expired_unspent, outstanding, not_yet_valid or not_evaluated by the rules in the model, using the pasted event rows, the ledger status and the given clock.
3. The class counts add up to the number of entries.
4. The outstanding total is left empty when the clock blocks an entry, and otherwise is the sum of the outstanding values; the other exposure figures are sums or counts over the entries.
5. The counts of applied event rows, the warnings and the not-evaluated list follow the rules stated in the model.
