# Proven properties

It covers only inputs where goal, annual_return_pct, current_balance and rollover_cap are numbers with at most four decimal places, and years is a whole number.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields affected are fv_current_balance, funding_gap and trace. Example: a value ending in exactly half a cent can be rounded down by the tool and up by the proved result, so the two differ by 0.01.

The properties state that an output equals a rule written in the same model.

1. The calculation stops with no result exactly when an input is outside its range, and domain_errors names each failed check in the order goal, years, return, balance, rollover cap.
2. The goal must be from 0.01 to 1000000000, years from 1 to 100, the annual return from -10 to 30 percent, and the balance and any rollover cap from 0 to 1000000000.
3. fv_current_balance is the balance times one plus the return, raised to the number of years, rounded to two places.
4. funding_gap is the goal minus that future value, rounded to two places.
5. overall is GAP_COMPUTED when the gap is above 0 and GOAL_MET otherwise.
6. When the calculation stops, trace names the failed checks.
7. Otherwise trace shows the balance, the growth factor, the years, the future value and the gap; when the goal is met it adds the surplus and repeats any declared rollover cap.
