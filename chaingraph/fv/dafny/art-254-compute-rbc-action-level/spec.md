# Proven properties

Known limit: the trend test is a simple check for a falling ratio. It is not the official trend test and does not change the action level shown, so a no-action result does not show that the trend test for your type of insurer has been run. Use the current risk-based capital instructions for your type of insurer, state and filing year before relying on a no-action result. A missing or zero control level gives a ratio of 0, shown as Mandatory Control.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields that can differ are rbc_ratio_pct, headroom_to_next_level_pct, the action level fields, threshold_breached_pct and trend_test_triggered. In the comparison run 158 of 6000 distinct inputs differed through rounding. Example: capital of 699950 against a control level of 1000000 is a ratio of exactly 69.995 percent, which the tool shows as Mandatory Control where exact arithmetic gives Authorized Control.

The properties state that an output equals a rule written in the same model.

1. The capital, control level, prior ratios and insurer type are read from the input as the tool does.
2. The ratio is capital over control level as a percentage, rounded to 2 places, or 0 when the control level is not positive.
3. The action level, its label and description follow from the ratio with limits 70, 100, 150 and 200.
4. The breached threshold and the headroom follow from the ratio.
5. The trend test applies when both prior ratios are given and triggers on two falls of at least 10 points with a current ratio under 250.
6. The reference table, version, source, basis and notices are as stated.
