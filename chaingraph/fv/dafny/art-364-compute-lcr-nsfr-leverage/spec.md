# Proven properties

Negative or unreadable amounts count as 0. A liquidity or stable funding section that is supplied but yields no net outflows or no required funding is reported as compliant. Positions with an unrecognised level are left out, and the result is marked for review.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields that can differ are the money totals and ratios of all three sections and nsfr_compliant (and lcr_compliant and leverage_ratio_compliant at an exact tie). In the comparison run 65 of 6000 distinct inputs differed through rounding. Example: available funding of 2.6999999999999997 against required funding of 0.9 and 1.8 is reported as compliant where exact arithmetic says not compliant.

The properties state that an output equals a rule written in the same model.

1. The liquidity totals (eligible assets with the Level 2 caps, outflows, inflows with the 75 percent cap, net outflows, ratio and surplus) follow the stated rules, rounded to 2 places.
2. The liquidity coverage verdict is eligible assets at least net outflows, and is empty when the section is not supplied.
3. Available and required stable funding, their ratio and verdict follow from the items.
4. Tier 1 capital, total exposure, the leverage ratio, the buffer for each bank bucket, the minimum (3 plus the buffer) and the verdict follow from the inputs; an invalid bucket or zero exposure gives no verdict.
5. The missing-field list, the INDETERMINATE verdict, the review flag and its reasons follow from the input.
6. The regulatory basis and note texts are as stated.
