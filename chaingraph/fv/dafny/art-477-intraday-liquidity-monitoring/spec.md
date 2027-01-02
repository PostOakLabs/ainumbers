# Proven properties

Partial proof.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. coverage_ratio can differ by 0.01 when the exact ratio ends in half a hundredth: sources 41 against usage 40 gives 1.02 in the tool and 1.03 in exact arithmetic. In a run of sources 1 to 200 against usage 1 to 82, 14 of 16,400 pairs differed.

It does not check that the transactions, balances or sources are true or complete, and it is not a regulatory report or liquidity advice. The test harness, not the proof, converts inputs as JavaScript would, formats times as HH:MM, turns cent counts back into amounts and counts the number of obligations.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. Transactions are sorted by time and the running position, daily maximum usage, total payments and total receipts follow the stated rules.
2. Each time-specific obligation's settled and met marks, the available sources total, whether usage is covered and the coverage ratio follow the stated rules.
