# Proven properties

Partial proof.

It does not check that the built-in wage bases and rates are correct or current, does not work out income tax withholding (that is an input), and is not tax or payroll advice. The test harness types each input, converts text to a number the way the tool does, and turns the model's cents back into ordinary numbers. A separate test by the author of the model found 1 difference in 5,368 inputs, at an exact half cent: additional_medicare_tax, fica_tax_total and net_pay can differ by one cent there (the tool and the proof round 35.865 differently).

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. A missing or unsupported tax year (only 2025, 2026 and 2027 are accepted) gives a refusal.
2. For accepted inputs the FICA wages, Social Security up to the year's wage base, Medicare, additional Medicare above 200,000, the FICA total, net pay and year-to-date wages follow the stated rates and rounding.
