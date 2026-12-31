# Proven properties

This tool recomputes an interest accrual from declared balances and terms and compares it with the accruals a core system reports. It does not confirm that either is correct under any contract.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. Fields that can differ: daily_accrual_cents, cumulative and total accrual, first_divergence and verdict. A test found 95 of 7665 compared inputs that differ. Example: balance 600000 cents at 0.0003 on actual/360: exact accrual is half a cent and rounds to 1, the tool gets 0.

A later core posting can be left without a stamp on the schedule; the model describes this as the tool does it.

It covers only inputs where whole inputs and derived amounts lie within 9007199254740991 in size and every derived amount is finite; the model sets other inputs aside.

The properties state that an output equals a rule written in the same model.

1. A valid input is reported valid with no domain errors, and a refused input carries the refusal formed from the listed errors.
2. The schedule is the simulated daily rows stamped with the core postings, and the recomputed total is the simulated total.
3. The core total is the sum of the reported accruals.
4. The verdict and the first divergence are those found by comparing the simulated rows with the core postings.
5. The day count convention, compounding, rate type and note are returned as stated.
