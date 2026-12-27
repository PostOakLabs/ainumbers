# Proven properties

Partial proof.

A loan amount that falls between two tiers by less than a cent, such as 137957.995, matches no tier. The computer's rounding of the displayed two-decimal figures and the limit is supplied by the test harness and taken as given, so this is not exact decimal arithmetic; the conversion of inputs to numbers is also supplied by the harness. A loan or fee larger than 1e60 in size is not covered. It does not check that the figures, the year's limits or any loan are real. The compliance_flags list is not covered.

Most of its properties state that an output equals a rule written in the same model.

1. Given the computer's rounding, the tier, the limit, the headroom and the pass result follow the stated rules.
