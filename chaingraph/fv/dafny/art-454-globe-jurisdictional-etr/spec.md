# Proven properties

This tool computes a jurisdictional effective tax rate and top-up amount from the figures the caller declares. It is not tax advice and not a filing.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. Fields that can differ: entity and total amounts, etr, top_up_tax_percentage, top_up_tax_amount and no_etr_computed. A test found 371 of 6000 compared inputs that differ; a script traces every one to a value within 1e-9 of a half unit. Example: one entity with income 1.005: the tool gives 1, exact arithmetic gives 1.01. A rate computed from such totals can then differ by much more than a cent when the income is close to zero.

The properties state that an output equals a rule written in the same model.

1. The jurisdiction name and minimum rate are the declared values, or the stated defaults.
2. The listed entities are those the model rule keeps, and the entity count is their number.
3. Net income and covered taxes are the sums over the listed entities rounded to two places, and the jurisdictional income is the net income when positive and zero otherwise.
4. The effective tax rate is covered taxes divided by jurisdictional income, rounded to six places, and is absent exactly when net income is not positive.
5. The top-up percentage is the amount by which the minimum rate exceeds the effective rate, never below zero, and the top-up amount is the jurisdictional income times that percentage.
6. The declared elections are returned as supplied.
