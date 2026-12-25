# Proven properties

Partial proof.

It covers only inputs where loan_purpose, va_use_type and state are plain ASCII text or absent, and no number is so small or so large that it prints with an exponent.

The tool can show a funding fee one cent lower than the proved result, because ordinary computer arithmetic rounds. Example: funding_fee.amount can be 4262.56 in the tool and 4262.57 in the proved result, and financed_loan_amount differs with it. dti.actual_pct can differ by 0.01 the same way. In testing, the residual income and debt ratio verdicts never differed.

What is not checked: veteran eligibility or exemption, whether the built-in VA rates and tables are correct or current, or any income or expense figure. This is not a loan decision or tax or legal advice.

Known limit: a monthly income of 0 or missing is reported as meeting the residual income requirement, and a debt ratio of 0 or missing as passing.

Known limit: any funding_fee_exempt value that is not empty, 0 or false counts as exempt, including the text false. The residual table for loans of 80000 or more is used for every loan amount.

The properties state that an output equals a rule written in the same model.

1. The funding fee rate is 0 when exempt and 0.5 percent for an IRRRL; a cash-out refinance is 3.3 percent for subsequent use and 2.15 percent otherwise.
2. A purchase with down payment below 5 pays 3.3 percent for subsequent use and 2.15 percent otherwise; from 5 to below 10 it pays 1.5 percent, and 1.25 percent at 10 or more.
3. funding_fee.amount is the base loan times that rate, rounded to cents, and financed_loan_amount is the base loan plus the fee, rounded to cents.
4. funding_fee.basis records exemption, IRRRL, or cash-out or purchase with the use type and, for purchases, the down payment tier; exempt is returned as read.
5. family_size is the given size rounded to a whole number, and at least 1.
6. region comes from the state, and is South when the state is not listed; state_code is the state in capitals without surrounding spaces.
7. required_monthly is the table amount for the family size and region; above five members it is the five-member amount plus 80 for each further member.
8. actual_monthly is income minus expenses, rounded to cents, or 0 when income is not above 0, and margin is actual_monthly minus required_monthly.
9. meets_requirement is true exactly when income is 0 or actual_monthly is at least required_monthly.
10. dti.actual_pct is the debt ratio rounded to two places against a benchmark of 41; ok is true when the ratio is 0 or at most 41.
11. residual_review_triggered is true exactly when the debt ratio is above 41.
12. The table versions, table sources, regulatory basis and privacy note are fixed texts.
