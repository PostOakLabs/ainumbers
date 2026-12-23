# Proven properties

Properties marked [independent] relate output fields to each other or to the size of the input, without using the model's own rule functions. The others state that an output equals a rule written in the same model.

1. Every output field follows from the inputs by the stated rules: the verdict and gate decision, the three-way comparison, the client ledger rows, negative balance and outstanding item findings, period checks, rejected inputs and fixed notes.
2. [independent] The verdict is RECONCILED exactly when the gate passes automatically.
3. [independent] A discrepant result requires review, and a review is required only for a discrepant or incomplete result.
4. [independent] The check is reported as not run exactly when the verdict is INCOMPLETE, with one of two named reasons.
5. [independent] A check that ran gives RECONCILED or DISCREPANT and carries no reason.
