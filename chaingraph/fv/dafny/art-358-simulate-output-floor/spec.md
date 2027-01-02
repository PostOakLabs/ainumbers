# Proven properties

Known limits: the tool names the 2026 US capital proposal as a source for the output floor, but that proposal has no output floor. It also rounds the floor to the cent before comparing, so when the two amounts are less than a cent apart it can say the floor does not bind when it does, or the reverse.

Missing data can produce a good result. A missing or unreadable standardised figure or floor share counts as zero, so the floor does not bind, and a missing or empty schedule also shows no binding floor. A schedule entry that is false or 0 gives a year that is not a number, and a null entry makes the tool stop with an error.

A figure above about 1e306 is shown as Infinity, which the proof does not cover. This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields that can differ are capital_impact_path.applied_rwa, internal_model_rwa, capital_impact_path.incremental_rwa, max_incremental_rwa, standardized_rwa, capital_impact_path.floor_rwa, capital_impact_path.binding, binding_floor_year, floor_ever_binds. In the comparison run 1015 of 6000 distinct inputs differed, all explained by rounding. Example: an internal-model figure of 10239.175 is shown as 10239.17 where exact arithmetic gives 10239.18.

The properties state that an output equals a rule written in the same model.

1. One row per schedule entry, with its year and its floor share held between 0 and 1.
2. Each row: floor amount, applied amount, binding flag and increment.
3. Whether the floor ever binds, the first binding year and the largest increment.
4. The two shown input figures and the rule status.
