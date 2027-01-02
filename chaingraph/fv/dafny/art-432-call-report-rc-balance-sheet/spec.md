# Proven properties

Properties marked [independent] relate output fields to each other or to the size of the input, without using the model's own rule functions. The others state that an output equals a rule written in the same model.

1. The tool refuses exactly when the entity id or reporting period cannot be turned into text.
2. Each balance sheet row carries its amount in cents, zero when absent.
3. [independent] Each total is the sum of its rows.
4. [independent] Liabilities and equity together equal total liabilities plus total equity.
5. [independent] The difference equals total assets less liabilities and equity.
6. [independent] The sheet balances exactly when the size of the difference is within the tolerance.
7. [independent] The tolerance is never negative.
