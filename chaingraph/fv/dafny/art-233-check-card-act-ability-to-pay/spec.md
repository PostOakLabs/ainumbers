# Proven properties

Limit: an input with an income, asset, housing, debt or limit amount above 9007199254740991 in size, or whose income-plus-assets total, yearly minimum payments or monthly obligations total exceeds it, is outside this proof. Negative or unreadable amounts count as 0, a missing age as 30 and a missing credit limit as 500; any method other than dti uses the income and assets test.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields that can differ are the rounded money figures, monthly_income, dti_ratio, method_a_sufficient and ability_to_pay_result. With a very small income the debt-to-income ratio can differ by more than one shown unit. In the comparison run 826 of 6000 distinct inputs differed through rounding. Example: an annual income of 1.005 is shown as 1 where exact arithmetic gives 1.01.

The properties state that an output equals a rule written in the same model.

1. Exactly when an input is outside the proof because an amount, total or product exceeds 9007199254740991.
2. When income, assets and the requested limit are all zero the result is INSUFFICIENT_DATA with zero figures.
3. The method used is income_assets when none is given, otherwise the trimmed text.
4. The under-21 restriction and the cosigner requirement follow from age, cosigner, income, assets and limit.
5. The shown amounts, minimum payment, obligations and debt-to-income ratio are the stated rules, rounded.
6. Each sufficiency test and the final result follow from those figures.
