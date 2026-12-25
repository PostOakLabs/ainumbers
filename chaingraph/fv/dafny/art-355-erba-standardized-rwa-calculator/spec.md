# Proven properties

Partial proof.

Most of its properties state that an output equals a rule written in the same model.

This tool estimates standardized risk weighted assets from the exposures the caller supplies, under a proposed rule it transcribes. It is not a capital calculation for any filing.

A conversion step reads each supplied value before the model runs. That step is tested, not proved.

Rounding note: the tool works with binary numbers where the model works exactly, so average_risk_weight, a row's rwa and a row's credit_equivalent_amount can differ in the last digit. Example: an average risk weight of 94.11764705882352 in the tool is 94.11764705882354 in the model.

The properties state that an output equals a rule written in the same model.

1. The model declines a rule set named like a built-in object member. Under an accepted rule set, the model reports an error exactly when an exposure row is null, and the tool stops with an error on such a row.
2. There is one result row for each exposure and the count is the number of exposures.
3. Each row keeps its id and category, the amount is the exposure amount and not below zero, the support factor is 1, and the row result is the credit equivalent times the effective weight divided by 100.
4. The credit equivalent is the amount, except for off balance items, where it is 0.4, 0.5 or 0.1 times the amount by commitment type.
5. Residential real estate weights follow the loan to value bands, retail weights follow the retail category, and other rows are 65 when investment grade, under 2023 also publicly traded, and 100 otherwise.
6. The totals are the sums over the rows, and the average risk weight is the risk weighted total over the amount total times 100, or zero when there is no amount.
7. The rule status is proposed, and the rule set label, version, source and note are fixed texts chosen by the rule set.
8. A missing or unusable category is read as corporate, amount as zero, loan to value as 100 and commitment type as direct credit substitute.
