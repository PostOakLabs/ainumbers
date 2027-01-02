# Proven properties

Known limits of the tool: the screen is fee and tax-benefit arithmetic on the caller's own figures; the expected tax alpha is not computed or checked, and the portfolio value only has to be positive and does not enter any result. A concentrated position is noted but its cost is not priced.

An input holding a whole number beyond 9007199254740991 in either direction, or a fee difference or net figure beyond it, is outside this proof.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The model reads each number as the decimal value written. The fields that can differ are fee_delta_bps, net_benefit_bps, overall, trace and exhaustion_warning. In the comparison run 112 of 6000 distinct inputs, many chosen to sit on the limits, differed through rounding. Example: with a fee of 1.005, a fund expense of 1 and a tax alpha of 0 the tool gives a fee difference of 0 and FIT_NEUTRAL, where exact arithmetic gives 0.01 and FIT_NEGATIVE.

The properties state that an output equals a rule written in the same model.

1. The tool stops with an error exactly when an input check fails, with that check's message.
2. The fee difference is the direct-indexing fee less the fund expense, and the net benefit is the tax alpha less the rounded fee difference, each rounded half away from zero to two decimals.
3. The overall result is positive, negative or neutral according to the sign of the rounded net benefit.
4. The trace states these figures.
5. The exhaustion warning appears when both years fields are given and says whether the holding period has reached the horizon; the concentration note and the warnings list follow their stated conditions.
