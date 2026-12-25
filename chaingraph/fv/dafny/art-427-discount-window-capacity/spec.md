# Proven properties

Known limits of the tool: with no runnable liabilities, including a missing or unreadable list, capacity is reported as compliant. A missing or unreadable amount or margin counts as 0, a margin is kept between 0 and 100, and a missing coverage target counts as 100. Margins are caller inputs and are not checked against a published table.

An input with a total, a coverage target or a coverage percentage above 9007199254740991 is outside this proof.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields that can differ are collateral_par_value_musd, lendable_value_musd, capacity_surplus_shortfall_musd, coverage_pct and, when coverage lands exactly on the target, capacity_compliant and its flag. In the comparison run 137 of 6000 distinct inputs differed through rounding. Example: a par value of 0.3 at a 95 percent margin is shown as a lendable value of 0.28 where exact arithmetic gives 0.29.

The properties state that an output equals a rule written in the same model.

1. The tool stops with its conversion error exactly when a number field cannot be converted to a number.
2. The margin table version is the supplied non-empty text, else empty.
3. The par value, lendable value and runnable liabilities are the sums over the positions and liabilities, rounded to two decimals, and the coverage target is the supplied value (default 100, not below 0), rounded likewise.
4. The coverage percentage is lendable value divided by runnable liabilities times 100, rounded to two decimals, and empty when there are no runnable liabilities.
5. The surplus or shortfall is lendable value less runnable liabilities, rounded to two decimals.
6. Capacity is compliant exactly when there are no runnable liabilities or the unrounded coverage percentage is at least the target, and the flag follows the same rule.
7. The note is the fixed text.
