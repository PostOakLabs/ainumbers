# Proven properties

Partial proof.

The computer's rounding is supplied by the test harness and taken as given, so this is not exact decimal arithmetic, and a result at a tolerance limit can flip: with a ledger balance of 100, a confirmed balance of 107 and both tolerances 7, the difference is exactly 7 percent, but the tool computes 7.000000000000001 and reports MISMATCH. The proof follows the tool. The conversion of inputs to text and numbers is also supplied by the harness. Non-zero balances larger than 1e40 or smaller than 1e-40 in size are not covered. It does not check that any balance or confirmation is real. The compliance_flags list is not covered.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. Given the computer's rounding, the tolerances, totals, counts and the matched and unmatched lists follow the stated rules.
