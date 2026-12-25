# Proven properties

Partial proof.

It covers only inputs made of plain JSON values with no negative zero; the conversion step sets other inputs aside.

Most of its properties state that an output equals a rule written in the same model.

This tool estimates federal income tax withholding from declared pay and form entries. It is not tax or payroll advice.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. Fields that can differ, by one cent: adjusted_annual_wage_amount, federal_withholding_per_period, tentative_annual_withholding and tentative_withholding_this_period. A test found 45 of 8000 compared inputs that differ. Example: the tool gives an adjusted annual wage of 123400 where exact arithmetic gives 123400.01.

In the result for an unsupported tax year, the empty fields are written by the conversion step and not by the model.

The properties state that an output equals a rule written in the same model.

1. The result is an estimate only for the tax years 2025 and 2026; another year gives the unsupported-year error, the list of supported years and its note.
2. The pay frequency, periods per year and filing status are the supplied values when recognised, and the stated defaults otherwise.
3. The adjusted annual wage is formed from the declared amounts by the model rule.
4. The bracket and rate reported are those of the table row containing the adjusted wage, and the tentative annual amount comes from that row.
5. The amount for the period is the annual amount divided by the number of periods, less the dependent credit, never below zero, plus the extra withholding.
