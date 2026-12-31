# Proven properties

Partial proof. The tool uses ordinary computer arithmetic, which rounds; the model is exact. In testing, 34 of 6000 inputs in whole cents differed, each by one cent in shortage_threshold_base. With amounts that include half cents, 1783 of 6000 differed: balances and amounts by up to 3 cents, the list of discrepancy lines on 61, low_point_month on 23 and manual_review_required on 12.

Most of its properties state that an output equals a rule written in the same model.

It does not prove these output fields, which are only compared by testing: verdict; refused_because; max_periods; shortage_repay_min_months_if_elected; the reason text of each discrepancy line; the whole evidence block (its record type, tool id, version, method and source labels and its two yes/no markers for personal data and refusal are fixed text, and its other entries are copies assembled outside the model); and, on a refusal, periods_analyzed, discrepancies and manual_review_required.



This is not legal or servicing advice.

The properties state that an output equals a rule written in the same model.

1. The refusals for text in a number field and for too many periods.
2. The recomputed balances, the low point and its month, and the lines that differ by more than the tolerance.
3. The cushion cap, the cushion check, the account status, shortage and surplus.
