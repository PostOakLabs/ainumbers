# Proven properties

Partial proof.

When the adjustment exactly equals BSCR plus operational, the tool can flag it as an excess (example: 194095.58 and 25313.31 against 219408.89). Rounding to cents uses the computer's arithmetic too, so 1.005 gives 1.00. The proof uses exact arithmetic; the tool uses ordinary computer arithmetic, which rounds. bscr and scr_total were compared within 0.011 and the other figures within 0.000001, so last digits can differ. The square root is supplied by the test harness and is not proved. The compliance_flags list is not covered. The module figures are taken as declared.

Most of its properties state that an output equals a rule written in the same model.

1. Given the square root supplied by the harness, the module figures, the aggregation, the totals, the flag and the covered fields follow the stated rules in exact arithmetic.
