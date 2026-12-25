# Proven properties

Partial proof.

Most of its properties state that an output equals a rule written in the same model.

The driver reads each number field the way the tool does and counts a value that is not a number as zero; this is done outside the model.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds, so the fee, exposure, adjusted cost and break-even figures can differ in the last digits, for example 0.020000000000000004 in the tool against 0.02 in the model. If negative inputs make the protest fee plus 40 percent of the invoice cancel to exactly zero, the tool can report a very large break-even figure where the model reports zero, and the recommendation can then differ.

This is technical documentation, not financial or legal advice. The protection score is the tool's own additive rubric and the 60 percent recovery rate is its assumption.

The properties state that an output equals a rule written in the same model.

1. lcTotalFeesUSD is the issuance and confirmation percentages of the invoice for each started 90-day period (at least one), plus the advising fee, the negotiation percentage of the invoice and the amendment fee times the expected amendments.
2. dcTotalFeesUSD is the collecting percentage of the invoice, plus the remitting fee, plus the non-payment percentage of the protest fee.
3. dcRiskExposureUSD is 40 percent of the invoice times the non-payment percentage.
4. lcRiskAdjCostUSD equals the LC total, and dcRiskAdjCostUSD is the DC total plus the exposure.
5. lcProtectionScore starts at 50, adds 20 for a high or 10 for a medium buyer risk, 10 for a high seller risk, 10 for a new or 5 for an lt2 relationship, 10 for a confirmed letter of credit and 5 for goods in manufacture, capped at 100.
6. breakEvenProbabilityPct is the LC total minus the collecting and remitting fees, divided by the protest fee plus 40 percent of the invoice, as a percentage and not below zero; it is zero when that divisor is not above zero.
7. The recommendation is LC for a medium or high buyer risk, a new or lt2 relationship, goods in manufacture, or a non-payment percentage at or above break-even, and otherwise DC.
8. Empty choices default to medium buyer and seller risk, an lt2 relationship, shipped goods and a sight letter of credit.
9. lc_protection_score_heuristic is true and heuristic_note is a fixed text.
