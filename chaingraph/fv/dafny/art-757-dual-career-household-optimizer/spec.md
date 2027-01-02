# Proven properties

Partial proof.

Warning: at exact break-even the tool can give the wrong yes/no because of rounding. It can say below break-even, or not net positive, when the figures break even exactly (example: salary 1000, tax 7 percent, childcare 930). Check any result close to break-even by hand. A city name typed in is treated as index 100. It is not financial or tax advice and does not check the figures. The computer's rounding and the reading of values as numbers are supplied by the test harness and are not proved. The compliance_flags list is not covered.

It does not cover these output fields: compliance_flags.

Most of its properties state that an output equals a rule written in the same model.

1. Given the number conversion and rounding supplied by the harness, the refusal checks, the household figures, the break-even test, the yes/no flags, the verdict and the fixed fields follow the stated rules.
