# Proven properties

Warning: this tool fills missing gas figures, prices, volume and month count with default figures, and can recommend migration on those assumed values even when no input is given at all. Check that every input was given.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. This affects break_even_months, the monthly and yearly savings and the per-operation costs and saving: 1225 of 20156 compared inputs differ. For example, with 834941 gas per operation and 50 percent sponsorship, the user's share of the cost is exactly 0.4174705, which rounds to 0.417471, but the tool gives 0.41747. When the saving is close to zero, the break-even figure can differ by more than the usual rounding. In exact arithmetic, every such case matched the proof. This was 1 input, with a relative gap of 8.8e-9.

The properties state that an output equals or satisfies a rule written in the same model.

1. The cost per operation on each chain, the user and merchant shares and the saving per operation follow from the inputs by the rules written in the model, each rounded to six decimals.
2. The saving in basis points is rounded to two decimals, and is 0 when the gas-paid cost is not above zero.
3. The monthly saving, the yearly saving and the implementation cost follow from the inputs by the rules written in the model, each rounded to two decimals.
4. There is a break-even figure only when the yearly saving is above zero, and it is the implementation cost divided by the monthly saving, to one decimal.
5. The verdict is MIGRATE for a yearly saving of at least 50000 with break-even within 12 months, EVALUATE for at least 10000 within 24 months, and HOLD otherwise.
6. The list of flags follows from the verdict, the sponsorship percentage and the user's share of the cost.
7. An input that is text, a list or an object is marked as outside the model.
