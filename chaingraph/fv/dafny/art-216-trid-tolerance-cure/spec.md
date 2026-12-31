# Proven properties

Partial proof.

With fee amounts of three decimal places the tool can report that no cure is required when the proved rule requires one. Example: a zero tolerance fee that rises from 1 to 1.005 gives no cure in the tool.

It does not cover these output fields: fee_analysis, note, regulatory_basis, violations.

It covers only inputs where every le_amount and cd_amount is a number from 0 to 1000000000 with at most two decimal places, or absent.

Within the limit below, the tool can require a cure of 0.01 that the proved result does not require, because ordinary computer arithmetic can round the 10 percent limit down. Example: an estimate of 0.35 and a charge of 0.39 in the ten percent bucket. In testing no required cure was missed.

Known limit: the 10 percent limit is rounded to the cent before the comparison, so a total that exceeds 10 percent by half a cent can pass. Example: an estimate of 0.05 and a charge of 0.06.

What is not checked: whether each fee is in the right bucket, whether a changed circumstance really applies, whether the amounts are true, or any cure deadline. This is not legal advice.

The properties state that an output equals a rule written in the same model.

1. A zero tolerance fee without a changed circumstance is a violation when its charged amount minus its estimate, rounded to cents, is above 0.005.
2. ten_pct_bucket_le_sum totals the estimates of the ten percent bucket fees without a changed circumstance, and ten_pct_bucket_increase totals their rises, each rounded to cents.
3. ten_pct_threshold is 10 percent of that estimate total, rounded to cents.
4. ten_pct_excess is the charged total less the estimate total, less the threshold, or 0 if negative, rounded to cents at each step, and ten_pct_violation is true exactly when it is above 0.005.
5. total_violations is the number of zero tolerance violations, plus one when the ten percent bucket is violated, and cure_required is true exactly when it is above 0.
6. cure_amount is the total rise of the violating zero tolerance fees plus ten_pct_excess, rounded to cents.
7. With no fees there is no cure and no violation, and the amounts are 0.
8. zero_tolerance_violations is never above the number of fees, and cure_amount, ten_pct_excess and ten_pct_bucket_increase are never negative.
