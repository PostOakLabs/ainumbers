# Proven properties

Partial proof.

Most of its properties state that an output equals a rule written in the same model.

This tool works out a substance based income exclusion and a top-up tax from the figures and rate table the caller supplies. It is not tax advice and does not check the rates.

A conversion step reads the supplied values before the model runs. That step is tested, not proved.

Rounding note: the conversion step turns the model's fractions back into numbers by dividing binary numbers, so the last decimal place can differ. Example: the tool returns 0.41000000000000003 for a tax paid and the model 0.41.

The properties state that an output equals a rule written in the same model.

1. When the rate table has no row for the target year, the result is refused with SBIE_RATE_ROW_MISSING and no exclusion or top-up figure.
2. Otherwise the payroll and asset components are the amounts, not below zero, times the rates in that row, and the exclusion is their sum.
3. Otherwise the excess profit is the income less the exclusion, not below zero, and the top-up tax is the excess profit times the percentage.
4. Otherwise the jurisdictional top-up is the top-up tax less the domestic tax paid, not below zero, and over-collection is reported when the tax paid is above the top-up tax.
