# Proven properties

Partial proof.

It does not check that any position exists or that any price is real, current or fair; it uses only the values supplied. The compliance_flags list is not covered. The test harness, not the proof, turns numbers into exact values with JavaScript's writing of each number as text, rejects numbers that are not finite, fills the empty fields on a refusal, and lays out the refusal, position and bucket entries.

Most of its properties state that an output equals a rule written in the same model.

1. The refusals, each position's market value, unrealised gain or loss, mark age, stale mark and level, the totals, the level buckets, the stale list and the warnings follow the stated rules.
