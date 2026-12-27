# Proven properties

Partial proof.

Known difference in the tool: the estimate can show -1 as the largest number of shares you can exercise without AMT, when AMT is already due before any shares are exercised; read it as none. Numbers can differ in the last digits, for example amt_owed 223087.00000000003 in the tool against 223087 in the proof. It does not check that the tax tables are current or that the facts are true, and it is not tax advice. The test harness, not the proof, reads the inputs and turns exact results back into ordinary numbers.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. Inputs that fail the stated checks are refused, and the spread, AMT income, exemption, tentative minimum tax, AMT owed and each scenario follow the stated rules.
2. The maximum shares without AMT follows the stated search, including the -1 the tool returns when AMT is already due.
