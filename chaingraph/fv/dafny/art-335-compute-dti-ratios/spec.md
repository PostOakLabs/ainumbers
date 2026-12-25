# Proven properties

Partial proof.

Rounding note: the tool rounds binary numbers, so a ratio exactly halfway can round the other way, and very large amounts lose their last digits. This can affect front_end_dti_pct, back_end_dti_pct, gross_monthly_income, housing_payment_pitia, other_monthly_debts, total_monthly_debt and dti_tier. Example: with income 1200, housing 259.23 and other debts 172.83, the tool gives 36 and standard_manual and the model gives 36.01 and extended_manual_compensating_factors. Another example: a ratio of 0.57 in the tool is 0.58 in the model.

It does not cover these output fields: note, regulatory_basis.

It covers only inputs where the underwriting type is du, lpa or manual.

Most of its properties state that an output equals a rule written in the same model.

This tool computes debt-to-income ratios from the amounts the caller supplies. It is not a lending decision or an eligibility determination.

The properties state that an output equals a rule written in the same model.

1. gross_monthly_income, housing_payment_pitia and other_monthly_debts are the inputs rounded to two decimal places, with halves rounded up.
2. total_monthly_debt is the housing payment plus other monthly debts, added before rounding the sum to two decimal places.
3. When gross monthly income is zero or less, front_end_dti_pct and back_end_dti_pct are both 0.
4. Otherwise front_end_dti_pct is the housing payment divided by gross monthly income, times 100, rounded to two places.
5. Otherwise back_end_dti_pct is total_monthly_debt divided by gross monthly income, times 100, rounded to two places.
6. dti_tier is "invalid_income" for income of zero or less; otherwise "standard_manual" when back_end_dti_pct is 36 or less.
7. Above 36 and up to 45 it is "extended_manual_compensating_factors", above 45 and up to 50 it is "du_lpa_only", and above 50 it is "exceeds_max_dti".
8. max_dti_pct is 45 for "manual" underwriting and 50 for "du" or "lpa".
9. within_max is true only when gross monthly income is above zero and back_end_dti_pct is at or below max_dti_pct plus a 0.000000001 tolerance.
10. underwriting_type is returned as used in the calculation.
