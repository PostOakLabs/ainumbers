# Proven properties

Partial proof.

It does not cover these output fields: domain_errors, trace.

Rounding difference of one cent: for sub_equity_fc 9047651770.53, rate_current 0.9849, rate_historical 1 and parent_ownership_pct 80 the tool gives equity_at_current 8911032228.80 where exact arithmetic gives 8911032228.79, and cta and parent_share also differ by one cent.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here.

The properties state that an output equals a rule written in the same model.

1. The calculation is refused when any of the equity, current rate, historical rate or ownership inputs fails its validity check.
2. domain_error_count is the number of those four inputs that fail.
3. When refused, both equity amounts, the CTA, the parent share and the minority interest are all 0.
4. Otherwise equity at current rate is equity times the current rate, and equity at historical rate is equity times the historical rate, each rounded to two places.
5. The CTA is equity at the current rate less equity at the historical rate, using the rounded amounts, rounded to two places.
6. The parent share is equity at the current rate times the ownership percentage divided by 100, rounded to two places.
7. The minority interest is equity at the current rate less the parent share, rounded to two places.
8. Halves are rounded away from zero.
9. The overall result is marked refused when the calculation is refused, and computed otherwise.
