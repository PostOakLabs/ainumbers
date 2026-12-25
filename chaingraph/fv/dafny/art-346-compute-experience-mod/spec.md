# Proven properties

Missing data can produce a good result. Missing or unreadable claims and loss amounts count as zero, which lowers the factor and can show a credit rating.

A figure above about 1e306 is shown as Infinity, which the proof does not cover. This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields that can differ are mod, rating_class, actual_primary_losses, actual_total_losses, split_point, expected_losses, expected_excess_losses, actual_excess_losses, ballast_value, expected_primary_losses. In the comparison run 1311 of 6000 distinct inputs differed, all explained by rounding. Example: a split point of 1.005 is shown as 1 where exact arithmetic gives 1.01.

The properties state that an output equals a rule written in the same model.

1. The rounded primary, excess and total losses over all claims.
2. The shown expected figures, split point, ballast value, weighting value (held between 0 and 1) and claim count.
3. The factor from the published formula when the denominator is positive, zero otherwise.
4. The rating class: debit above 1, credit below 1, unity at 1, undetermined without a positive denominator.
