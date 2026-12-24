# Proven properties

A missing or unreadable figure counts as 0 and an unknown market as individual. A pool with fewer than 1000 member life years, or with no positive premium, is reported as owing no rebate. The credibility table is a representative linear taper, not the official schedule.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields that can differ are adjusted_earned_premium, adjusted_incurred_claims, raw_mlr_pct, current_year_adjusted_mlr_pct, three_yr_average_mlr_pct, rebate_pct_points and rebate_amount. In the comparison run 51 of 6000 distinct inputs differed through rounding. Example: an earned premium of -0.005 is shown as 0 where exact arithmetic gives -0.01.

The properties state that an output equals a rule written in the same model.

1. The market, reporting year and member life years are read from the input as the tool does.
2. Claims, premium, the raw and adjusted loss ratios are the stated sums and quotients rounded to 2 places.
3. The credibility tier and its adjustment (0 to 8 points) follow from premium and member life years.
4. The threshold is 85 for large group and 80 otherwise; the average covers the current year and each prior year that has a ratio and positive premium.
5. The rebate points, amount, whether a rebate is owed and the de minimis flag follow from the average, threshold, premium and life years.
6. An owed rebate implies a current ratio and positive points; the fixed basis and note texts are as stated.
