# Proven properties

The tool only scores the clauses you list. A clause left out of the list, or listed without an id, is not counted at all, so coverage can show as full even when clauses are missing. Naming a taxonomy does not add any expected clauses.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields that can differ are coverage_pct and modification_pct, by 0.01. In the comparison run 84 inputs differed, all explained by rounding (42 count pairs up to 2,000 clauses, for each of the two fields). Example: 57 present of 800 declared clauses shows 7.12 where exact arithmetic gives 7.13. The maturity tier did not differ on any tested input.

The tool rounds coverage to two decimal places, so for a clause list of 20,000 or more a single missing or modified clause still shows 100% coverage and the full tier. Check the missing and modified counts and the list of missing clauses rather than the tier. Very large clause lists cannot make a shown number Infinity: the percentages stay between 0 and 100 and the other numbers are list lengths.

The properties state that an output equals a rule written in the same model.

1. The declared, present, modified, extra and missing counts, which partition the clauses.
2. The coverage and modification percentages (between 0 and 100) and the maturity tier.
3. The missing, modified and extra clause id lists: each equals the ids of the clauses with that status, in the order supplied. Also their lengths, the taxonomy label and the disclosure.
