# Proven properties

Only the first 500 rows are checked, and later rows are dropped without a message, so a match covers those 500 rows only. Known difference: the tool's par-based formula does not apply the TMPG floor, product-specific reference constant, trade-proceeds basis or relevant monthly thresholds. For July 27, 2018 trading practices, use the applicable Treasury or agency text and compute daily with a 1% annual floor and the correct constant (2% for Agency MBS; 3% for Agency Debt and Treasury), then check clearing and $500 monthly aggregation exceptions. Do not use the recompute to authorize or contest payment. A row with a missing or unusable value is listed in rejected_inputs but left out, so the verdict can still be MATCHES.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields that can differ are determinations.recomputed_charge_minor, total_recomputed_charge_minor, determinations.delta_minor, total_claimed_charge_minor. In the comparison run 204 of 6000 distinct inputs differed, all explained by rounding. Example: a par amount of 88788933469 cents at 232 basis points for 9007199254740991 days, against a claimed charge of 1200000 cents, shows a difference of 15106192734789788762112 cents where exact arithmetic gives 15106192734789789862605.

The properties state that an output equals a rule written in the same model.

1. A missing or unusable tolerance stops the run, with that one rejection.
2. The determinations are exactly the accepted rows of the first 500, in order: a row needs a text identifier, whole positive par and days, a whole non-negative rate, and no earlier accepted row with the same identifier; each charge is par times days times the rate shortfall below 300 basis points over 3600000, rounded half up, compared with the claim inside the tolerance.
3. The rejected inputs are exactly the rows that were skipped or had an unusable claim, in order, with the stated reason.
4. The run state, reason, fail count and verdict follow from the determinations.
5. The recomputed and claimed totals are the sums over the determinations.
6. The scope and clause texts are fixed.
