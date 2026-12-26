# Proven properties

Partial proof.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. Above 9007199254740991 the conventional fee and logical actions can differ from the tool: for n_spends_sapling 9007199254740991 with tx_in_total_size 151 the tool gives 9007199254740992 logical actions and the model 9007199254740993. The proof's test harness turns each number into an exact fraction from its printed decimal. The compliance_flags list was not compared.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. A text value in a numeric field is refused first; otherwise the fee is worked out exactly when all nine fields are absent or a valid count or size, and refused on the first field with a problem.
2. The logical actions are the stated sum of the transparent, Sprout, Sapling and Orchard parts, and the fee is 5000 times the larger of 2 and that sum.
