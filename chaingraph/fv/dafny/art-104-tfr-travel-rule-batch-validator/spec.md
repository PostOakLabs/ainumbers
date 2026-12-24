# Proven properties

Warning: this tool can leave out beneficiary checks for some transfers. Check the beneficiary details yourself.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. This affects batch_conformance_pct: of 520 batches of up to 400 transfers in which the exact percentage ends in one half, 16 gave a value 1 lower. For example, with 23 of 40 transfers complete the exact 57.5 rounds to 58 and the tool gives 57.

The properties state that an output equals or satisfies a rule written in the same model.

1. The batch size is the number of transfers.
2. The flagged list, the count of transfers needing extra checks, the conformance percentage and the merkle value follow from the transfers and the threshold by the rules written in the model.
3. The note texts and the reference version are fixed.
4. The flagged list holds as many entries as there are transfers with a missing field or needing extra checks, and at least as many as there are transfers with a missing field. The extra-check count is from 0 to the length of that list.
5. The percentage is from 0 to 100, and is 100 when the batch is empty or no transfer has a missing field.
6. Each flagged entry lists at most four missing fields.
7. A missing transfer list is treated as empty and a missing threshold as 1000, and every transfer with a missing field or needing extra checks appears in the flagged list.
