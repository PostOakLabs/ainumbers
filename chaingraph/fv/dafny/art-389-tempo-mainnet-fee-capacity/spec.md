# Proven properties

Partial proof.

It does not check that the gas figures, limits or fee are those of the live network, or that any transaction happened. The throughput figure tps_headroom can differ from the proof in its last digits: with a block time of 0.3 and 50000 gas the tool gives 31333.333333333336 and the proof 31333.333333333332. For very large block times the test harness keeps fewer digits when it turns the proof's fraction into a number, so the two can differ by up to about one part in a hundred million. The compliance_flags list is not covered. The test harness, not the proof, turns the proof's whole numbers and fractions into the tool's text and number forms.

Most of its properties state that an output equals a rule written in the same model.

1. The parameters used, each line's gas, count, fee, total, the number of transactions that fit in a block, the throughput figure and the totals follow the stated rules.
