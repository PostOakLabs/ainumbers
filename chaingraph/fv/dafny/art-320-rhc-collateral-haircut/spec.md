# Proven properties

Missing data can produce a good result. A missing sequencer report counts as the sequencer being up, and a missing market report counts as not halted. A price feed time later than the current time counts as fresh.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields that can differ are final_haircut, extra_haircut, verdict, feed_stale, sequencer_down_within_grace, sequencer_down_grace_expired, adjusted_collateral_value, liquidation_risk. In the comparison run 2615 of 6000 distinct inputs differed through rounding. Example: a base haircut of 0.02 with a stale feed is shown as 0.12000000000000001 where exact arithmetic gives 0.12.

The properties state that an output equals a rule written in the same model.

1. Invalid input when the position value, base haircut or current time is missing or not a finite number.
2. The feed-stale, sequencer-outage (within or after the grace period) and halted flags.
3. The extra haircut: 0.10 stale feed, 0.05 outage within grace, 0.15 blocked.
4. The final haircut, held between 0 and 1, and the adjusted collateral value.
5. The liquidation risk and verdict.
