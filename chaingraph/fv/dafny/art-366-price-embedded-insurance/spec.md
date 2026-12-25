# Proven properties

Partial proof.

It does not cover these output fields: note.

Rounding differences of one cent occur: for item_value 350, premium_pct 57.39, attach_rate_pct 12, loss_ratio_pct 55, commission_pct 25, opex_pct 12 and reins_pct 30, per_tx_premium is 200.86 in the tool and 200.87 in exact arithmetic.

At exact break-even the tool can raise the underwriting loss flag although exact profit is zero (item_value 273, premium_pct 3.5, attach_rate_pct 30, monthly_tx 1000, loss_ratio_pct 40, commission_pct 10, opex_pct 50, reins_pct 0: flag EMBI_UNDERWRITING_LOSS). compliance_flags are not compared.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here.

The properties state that an output equals a rule written in the same model.

1. per_tx_premium is item value times premium_pct percent, rounded to two decimal places with halves rounded up.
2. monthly_gwp is the unrounded per-transaction premium times attach_rate_pct percent times monthly transactions, rounded to two places.
3. annual_gwp is 12 times the unrounded monthly premium, rounded to two places.
4. net_written_premium is the unrounded annual premium less the reins_pct percent share, rounded to two places.
5. expected_losses is loss_ratio_pct percent of the unrounded net written premium, rounded to two places.
6. commission_cost and opex_cost are their percentages of the unrounded annual gross premium, each rounded to two places.
7. underwriting_profit is net written premium less expected losses, commission and opex, computed unrounded and then rounded to two places.
8. combined_ratio_pct is the loss, commission and opex percentages added, and expense_ratio_pct the commission and opex percentages added, each rounded to two places.
9. When net written premium is above zero, breakeven_loss_ratio_pct is that premium less commission and opex, as a percentage of it, rounded to two places.
10. Otherwise breakeven_loss_ratio_pct is 0.
11. per_tx_premium is not negative when item value and premium_pct are not negative.
12. The expense and combined ratios are not negative when the percentages they add are not negative.
