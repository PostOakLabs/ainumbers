# Proven properties

Warning: this tool fills missing rates, fees and day counts with default figures, and can recommend migration on those assumed values when only the daily volume is given. Check that every input was given.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. This affects the money amounts, herstatt_share_pct and break_even_months: 1194 of 20330 compared inputs differ. For example, where the two sides are equal (daily volume 8282784.6, Herstatt spread 12, bilateral spread 2, venue fee 3) the exact saving is 0, so the exact share is 0 and there is no break-even, but the tool gives a share of 177871444884062180 percent and a break-even of 4638564679680000 months.

The properties state that an output equals or satisfies a rule written in the same model.

1. The daily volume, the three yearly costs, the two yearly savings, the eliminated settlement risk amount and the implementation cost follow from the inputs by the rules written in the model, each rounded to two decimals.
2. The settlement risk share is a whole percentage of the saving, and is 0 when there is no saving.
3. There is a break-even figure only when the saving is above zero, and it is the implementation cost divided by the monthly saving, to one decimal.
4. The verdict is MIGRATE for a saving of at least 100000 with break-even within 18 months, EVALUATE for at least 20000 within 36 months, and HOLD otherwise.
5. The list of flags follows from the verdict, the eliminated amount and the two fee rates.
6. An input that is text, a list or an object is marked as outside the model.
