# Proven properties

Partial proof.

Rounding note: the tool rounds binary numbers, so a penalty exactly on a half cent can be one cent different. This affects penalty_amount and batch_total_exposure, and the same figures inside the batch lists. Example: a penalty of 0.47 in the tool is 0.48 in the model.

It is not a regulatory penalty notice or legal advice, checks no trade or price and makes no payment.

It covers only inputs where open_fails, when given, is a list of records and no number prints in scientific notation.

Most of its properties state that an output equals a rule written in the same model.

This tool estimates a settlement fail penalty from figures the caller supplies.

The properties state that an output equals a rule written in the same model.

1. Without daily prices, penalty_amount is the daily rate in basis points times price, unsettled fraction and fail days, rounded to two decimals.
2. Halves round up, except for the SME growth bond class, where an exact half is rounded down.
3. With daily prices, penalty_amount is the daily rate applied to the sum of those prices, rounded to two decimals with halves up.
4. The daily rate in basis points is 1.0 for equity, 0.1 SSA, 0.2 non-SSA, 0.5 ETF, illiquid and other, 0.25 SME growth equity and 0.15 SME growth bond.
5. For cash it is the overnight rate, floored at 0, times 100 divided by a day count of 360 or 365.
6. The asset class, fail days, settled fraction, notional and price are reported as supplied to the calculation.
7. penalty_type is the supplied SEFP or LMFP type, and SEFP when it is neither.
8. Without daily prices, partial_credit is price times the settled fraction, limited to 0 to 1, rounded to two decimals; with daily prices it is empty.
9. batch_total_exposure is the main penalty without open fails, and otherwise the sum of their penalties, rounded to two decimals.
10. batch_detail is empty without open fails, and otherwise has one row per open fail with its own penalty, days and price.
11. rate_table_version is always "CSDR-DR-2017-389-ANNEX".
12. Warnings flag a rate table version mismatch, the illiquid tier, a negative cash rate floored at zero, fails longer than 5 days, and LMFP review.
13. The result is refused when the main record or any open fail has an unknown asset class.
14. The reference fields cite the Delegated Regulation 2017/389 Annex rates, and reference_note describes the 15 January 2020 corrigendum.
15. The note calls the figure a decision-support estimate, not a regulatory penalty notice.
16. Cash without an overnight rate gives "CSDR_CASH_RATE_REQUIRED", and without a 360 or 365 day count "CSDR_CASH_DAY_COUNT_REQUIRED".
17. Otherwise error_code reports fail days not a whole number of at least 1, or a negative price that was supplied or is used in place of daily prices.
18. With daily prices it also reports a count differing from fail days, a negative price, or a non-zero settled fraction.
19. If the main record has no error, error_code is the first error among the open fails.
