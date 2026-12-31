# Proven properties

Partial proof.

Rounding note: the tool subtracts binary numbers, so surplus_shortfall can differ in its last digits. Example: -0.00999999999476131 in the tool is -0.01 in the model.

Most of its properties state that an output equals a rule written in the same model.

This tool compares own funds with a minimum worked out from the figures the caller supplies. It is not a regulatory capital determination or legal advice.

Where a money field is given as a nested empty list, the tool reads it as zero but the model returns no amount and no shortfall warning, so required_own_funds, fixed_overheads_quarter, surplus_shortfall and warnings differ.

The properties state that an output equals a rule written in the same model.

1. Inputs are read from the inputs property or else the top level, and the service class defaults to advisory.
2. The class is known when it reads as advisory, custody-exchange or trading-platform, with minimums of 50000, 125000 and 150000.
3. The quarter figure is the annual fixed overheads divided by 4.
4. For a known class the required own funds are the larger of the minimum and the quarter figure, and the surplus or shortfall is the funds held less that amount.
5. For a known class the warnings report a shortfall when the funds held are below the requirement, and that fixed overheads are binding when the quarter figure is above the minimum.
6. For an unknown class the status is INDETERMINATE with its fixed reason and warning, and no amounts are given.
7. The form is eligible when no form is given or it is cet1.
8. The note and reference version texts are fixed.
