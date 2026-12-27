# Proven properties

Partial proof.

Warning: the tool can mark a valid allocation as wrong when it adds up to exactly 1.001 or 0.999, the edge of the 0.001 tolerance: 0.167 five times plus 0.166 is reported as not adding to one, while the proof accepts it. Of 850 six-part splits adding to exactly 0.999, 548 were marked wrong; of 850 at 1.001, 305. A half cent can round down in the tool: balance 0.29 at beta 0.5 is exactly 0.145, which the tool gives as 0.14 and the proof as 0.15. In one-segment runs with balances 0.01 to 39.99 in odd cents, 135 of 2,000 half-cent cases came out below the half-up cent. The proof uses exact arithmetic; the tool uses ordinary computer arithmetic, which rounds. It does not check that balances, betas or allocations are true or suitable, and it is not treasury or risk advice. The test harness, not the proof, converts inputs as JavaScript would.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. Each segment's allocation check, rate-sensitive balance and bucket amounts, the totals, the weighted beta and the repricing gap follow the stated rules.
