# Proven properties

This tool nets declared foreign currency payments and receipts and estimates settlement cost and value at risk from caller-supplied rates. It moves no money.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. Fields that can differ: gross_volume_usd, net_volume_usd and each position net_fcy, net_usd and var_approx_usd. A test found 375 of 8000 compared inputs that differ, usually by a cent and by up to 1 at very large amounts. Example: the tool gives a net volume of 540581.19 where exact arithmetic gives 540581.20.

It covers only inputs where amounts and percentages lie within 9007199254740991 in size; the model sets larger ones aside.

The properties state that an output equals a rule written in the same model.

1. The gross and net volumes and the netting efficiency are the sums and percentage over the supplied positions, rounded to two places.
2. The estimated saving and the currency count follow from the supplied positions.
3. Each listed position is formed from its input by the model rule.
4. The regulatory basis text is fixed.
5. The model stops with an error exactly when a value cannot be turned into text or a number, as the tool does.
