# Proven properties

Partial proof.

Most of its properties state that an output equals a rule written in the same model.

This tool scores the security measures the caller declares. It is not a NIS2 compliance determination and does not check that any measure exists or was tested.

A conversion step reads each measure's id, its two true or false fields and whether a test date is present before the model runs. That step is tested, not proved.

The properties state that an output equals a rule written in the same model.

1. A measure has maturity 3 when implemented and tested, 2 when implemented, 1 when documented and 0 otherwise.
2. There are ten measure results, and the score is their maturities summed, scaled to 100 and rounded.
3. The grade is A from 90, B from 75, C from 60, D from 40 and F below that.
4. The critical gaps are the measures at maturity 0, and the remediation list is those followed by the measures at maturity 1.
