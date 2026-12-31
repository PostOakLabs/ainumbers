# Proven properties

Partial proof.

It does not cover these output fields: note, reference, status_note.

It covers only inputs where fails is a list and fail_date_t and current_date_t are whole numbers. With fractions of a day, the tool's computer arithmetic can miss a buy-in that falls exactly on the threshold.

For missing or wrong-type values the model can give a different answer from the tool. In testing 314 such inputs differed.

Most of its properties state that an output equals a rule written in the same model.

The output fields status_note, reference and note are not covered: the model does not produce them. The compliance_flags list is not compared.

For an asset_class of "__proto__", "toString" or "constructor", the model uses a 7 day threshold and can report a buy-in where the tool reports none.

The properties state that an output equals a rule written in the same model.

1. Each fail entry has asset_class, quantity, reference_price, fail_date_t, current_date_t and currency.
2. extensionDays gives 7 for "liquid_equity", 12 for "government_bond" or "other_bond", 22 for "sme_equity" or "illiquid", and 7 for any other asset class.
3. modeled_fails has one FailOut per fail in input order, keeping asset_class, quantity, reference_price and currency, with buyin_markup_pct set to markup and cash_comp_premium_pct set to cashPrem.
4. total_fails is the number of fails and modeled_fails has the same length.
5. For each modeled fail, days_elapsed is the larger of 0 and current_date_t minus fail_date_t, so it is never negative.
6. extension_days_threshold equals extensionDays of asset_class, so it is 7, 12 or 22, always between 7 and 22.
7. buyin_eligible is true exactly when days_elapsed is at least extension_days_threshold.
8. notional is roundCents of quantity times reference_price, where roundCents(v) is floor(v * 100.0 + 0.5) / 100.0 over exact rationals.
9. When buyin_eligible is true, buyin_cost is roundCents of quantity times reference_price times 1.0 plus buyin_markup_pct.
10. When buyin_eligible is true, cash_comp_alt is roundCents of quantity times reference_price times 1.0 plus cash_comp_premium_pct.
11. When buyin_eligible is false, buyin_cost and cash_comp_alt are both 0.0.
12. buyin_triggered_count is the number of modeled fails with buyin_eligible true, and lies between 0 and total_fails.
13. total_buyin_exposure is roundCents of the sum of buyin_cost over modeled_fails; total_cash_comp_exposure is roundCents of the sum of cash_comp_alt.
14. When buyin_triggered_count is 0, total_buyin_exposure and total_cash_comp_exposure are both 0.0.
