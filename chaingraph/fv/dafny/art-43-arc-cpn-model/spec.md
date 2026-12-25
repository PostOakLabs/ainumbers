# Proven properties

Warning: this tool fills a missing rail, spread, fee and month count with default figures (and a missing payment size or volume with zero), and can recommend migration on those assumed values when only the monthly volume is given. Check that every input was given.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. This affects verdict, compliance_flags, break_even_months, the money amounts and saving_bps: 2080 of 20754 compared inputs differ. For example, with rail swift, monthly volume 5000, spread 0 and network fee 17.000001 the exact monthly saving is 4999.995, which rounds to 5000.00, but the tool gives 4999.99. When the saving is close to zero, the break-even figure can differ by more than the usual rounding. In exact arithmetic, every such case matched the proof. This was 20 inputs, with a largest relative gap of 3.5e-7.

The properties state that an output equals or satisfies a rule written in the same model.

1. A missing rail is taken as swift, and a missing spread as the default for the rail.
2. The cost per payment on the incumbent rail, the network fee and the saving per payment follow from the inputs by the rules written in the model, each rounded to six decimals.
3. The saving in basis points is rounded to two decimals, and is 0 when the payment size is not above zero.
4. The monthly and yearly savings, the three-year net value and the implementation cost follow from the inputs by the rules written in the model, each rounded to two decimals.
5. There is a break-even figure only when the yearly saving is above zero, and it is the implementation cost divided by the monthly saving, to one decimal.
6. The verdict is MIGRATE for a yearly saving of at least 60000 with break-even within 12 months, EVALUATE for at least 10000 within 24 months, and HOLD otherwise.
7. The list of flags follows from the verdict and the spread applied.
8. A rail or other input of a kind the model does not cover is marked as outside the model.
