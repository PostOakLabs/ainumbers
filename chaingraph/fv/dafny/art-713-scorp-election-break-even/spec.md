# Proven properties

Partial proof.

5 of the 31 published examples differ from the proof by one cent, in fields such as sole_prop_se_tax, se_tax_savings, net_annual_savings, five_year_savings, net_annual_savings_qbi_adjusted and scorp_employer_tax; for example, with net income 150,000, salary share 50% and admin cost 3,000, sole_prop_se_tax is 21194.32 in the tool and 21194.33 in the proof. This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. It does not check that the tax rates or wage base are current or that a salary is reasonable, and it is not tax or legal advice. The test harness, not the proof, reads each input as a number or text and turns exact cent results back into ordinary numbers.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. An unsupported tax year is refused, and each input is read as a number or takes the stated default, rounded to cents.
2. The self-employment tax, S corporation payroll taxes, distribution, savings, break-even figures, verdict and caveats follow the stated rules.
