# Proven properties

Known limits: the modelled risk weights are illustrative blends, and the equity weight differs between the browser page and the programmatic calculation (the one covered here). Use applicable local weights by exposure, rating or other qualifying treatment and phase-in year. Do not read the tool's 10.5 percent CET1 flag as the Basel minimum; assess the CET1 minimum, conservation buffer and other requirements separately. Missing inputs take defaults (100 bn exposure, standardised approach, CET1 15.5 percent, all residential mortgages).

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields that can differ are the amounts in billions, the per-class figures, cet1_ratio_basel31_pct and, at a limit, compliance_flags. At exposures of many millions of billions the delta and shortfall can differ by more than one shown unit. In the comparison run 551 of 6000 distinct inputs differed through rounding. Example: an exposure of 1.5 bn with default settings is shown with a CET1 ratio of 27.12 where exact arithmetic gives 27.13.

The properties state that an output equals a rule written in the same model.

1. The request is refused in the cases where the tool fails on it.
2. One row appears for each asset class with a weight, in the fixed order, with its exposure, current and Basel 3.1 risk-weighted amounts, change and percentage change as the stated rules.
3. The current, unfloored and standardised totals are the stated sums, rounded.
4. The output floor factor is the declared one or the schedule entry for the jurisdiction and year; the floor amount and whether it binds follow from it.
5. The total change, percentage change, verdict, capital shortfall and both CET1 ratios follow from the totals.
6. The compliance flags follow from the floor state, the size of the increase and the 10.5 percent CET1 comparison.
