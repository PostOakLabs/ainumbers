# Proven properties

Partial proof.

The tool does not check that any fee or posting order is lawful or agreed: every entry and fee is taken as given.

It covers only inputs the driver can pass to the model; it refuses currency text outside plain ASCII.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. The ledger rows are ordered by the stated posting policy, and each row gets its balances and any fee under the fee amounts, daily cap and representment window.
2. Extended overdrawn fee dates follow from the run of overdrawn days when that tier is set.
3. The recomputed fees are grouped and totalled, and compared with the charged fees when those are supplied.
4. The verdict is indeterminate when there are no rows, a main fee is not given or no charged fees are supplied, and the rejected inputs and rationale follow the model.
