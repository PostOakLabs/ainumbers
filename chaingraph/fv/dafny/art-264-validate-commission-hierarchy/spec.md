# Proven properties

Known limit: a hierarchy made only of a loop, with no top agent, is treated as valid with 0 levels. Agents that sit only in a loop, with no path from a top agent, are not reported and not given a level. The maximum levels input has no effect: a hierarchy deeper than the maximum still shows as valid. Missing data can produce a good result. A missing hierarchy shows as valid. A split that is missing or written as text counts as zero.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields that can differ are by_level.total_split_pct, violations.message. In the comparison run 204 of 6000 distinct inputs differed through rounding. Example: a level total of 1.00185 is shown as 1.0018 where exact arithmetic gives 1.0019.

The properties state that an output equals a rule written in the same model.

1. The agent count, the number of levels and each level's agents, count and rounded total, as found by walking down from the top agents.
2. The violation list and its order: orphans, repeated agents, negative splits and parents whose children exceed 100 percent.
3. The orphan count and the valid flag.
4. Override stacking: at least three children whose splits sum to more than 80 percent.
