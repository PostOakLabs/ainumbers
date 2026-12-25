# Proven properties

Partial proof.

It covers only inputs that are plain data with no number that is infinite, not a number or negative zero.

Most of its properties state that an output equals a rule written in the same model.

This is technical documentation, not financial advice. The queue rules and constants are the tool's own reading of the Ethereum specification.

The properties state that an output equals a rule written in the same model.

1. A refused request lists only its refusal code in issues, taken from the fixed list; a valid one has no issues.
2. Refusal codes are tested in order, the first being "NON_NEGATIVE_INTEGER_INPUTS" exactly when a required number is missing or not a non-negative whole number.
3. Next, "UINT64_RANGE" applies above 18446744073709551615, then "TOTAL_ACTIVE_BALANCE_ZERO", then "UNKNOWN_WITHDRAWAL_PREFIX" for a prefix other than 0, 1 or 2.
4. Then an exit or consolidation balance above 2048 (prefix 2) or otherwise 32 times 1000000000 is refused, as is one not divisible by 1000000000.
5. A sweep is next refused for 16 or more prior withdrawals, a zero validator count, or an index at or above the count.
6. Then pending deposit balance with a zero deposit count is refused, as is a consolidation when total balance divided by 65536 is below 257000000000.
7. Last, a sweep is refused when withdrawable validators ahead exceed the index distance to the target.
8. balance_churn_limit_gwei is total balance divided by 65536, at least 128000000000, rounded down to a multiple of 1000000000.
9. activation_exit_churn_limit_gwei is that figure capped at 256000000000, consolidation_churn_limit_gwei is the rest, and activation_exit_churn_at_cap is true exactly when the cap is reached.
10. Exit, consolidation, activation and sweep results appear exactly when those sections are supplied.
11. The exit epoch is at or after the later of its state epoch and current_epoch plus 5, leaving a non-negative remaining balance, and below the activation and exit limit when the epoch is later.
12. withdrawable_epoch is the exit epoch plus 256 when there is an exit, and empty otherwise.
13. The consolidation epoch follows the same rule using the consolidation limit, its own state epoch and its balance.
14. The deposit is applied after the fewest epochs that cover the needed deposit balance at the activation limit per epoch and the queued deposits plus this one at 16 per epoch.
15. activation_epoch is 7 plus the finality lag after the applied epoch, the wait counts from current_epoch, and the wait is marked a lower bound when the average pending deposit is below one sixteenth of the activation limit.
16. Sweep slots is the fewest that pass the index distance at 16384 per slot and fit the withdrawals in the free places per slot.
17. The sweep figure is marked a lower bound when any withdrawal is ahead or already used, and the execution credential flag is true when the prefix is not 0.
18. Waits in seconds are epochs from current_epoch times 32 times seconds_per_slot, and sweep slots times seconds_per_slot; empty without seconds or a result.
