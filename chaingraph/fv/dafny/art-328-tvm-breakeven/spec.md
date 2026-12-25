# Proven properties

Known limits of the tool: a fixed cost, price or variable cost that is missing or cannot be read as a number (such as one typed with a thousands comma) counts as 0, so a missing fixed cost is reported as a break-even of zero units, and with a positive sales volume as a 100 percent margin of safety. When the price does not exceed the variable cost, break-even units and revenue are also shown as 0 and only a flag says the product cannot break even. A sales volume of null counts as 0. Negative inputs are accepted.

An input holding a whole number beyond 9007199254740991 in either direction, or leading to a computed figure beyond it, is outside this proof.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields that can differ are the rounded money, unit and percentage figures (breakeven_units, breakeven_revenue, unit_contribution, fixed_costs, price_per_unit, margin_of_safety_units and margin_of_safety_pct in the comparison run; contribution_margin_ratio and variable_cost_per_unit can too) and the CURRENT_VOLUME_BELOW_BREAKEVEN flag. In the comparison run 656 of 6000 distinct inputs, many chosen to sit on the limits, differed through rounding. Examples: a price of 1.005 is shown as 1 where exact arithmetic gives 1.01; with fixed costs 2.1, price 1, variable cost 0.3 and 3 units sold, the tool raises the below-break-even flag although exact arithmetic puts the volume exactly at break-even.

The properties state that an output equals a rule written in the same model.

1. The tool stops with its conversion error exactly when a number field cannot be converted to a number.
2. Unit contribution is price less variable cost, rounded to four decimals; fixed costs, price and variable cost are returned rounded to two decimals, a missing or unreadable one counting as 0.
3. Break-even units are fixed costs divided by unit contribution, and break-even revenue is those units times price, each rounded to two decimals; both are 0 when unit contribution is not positive.
4. The contribution margin ratio is unit contribution divided by price, rounded to four decimals, and 0 when unit contribution is not positive or price is 0.
5. The margin of safety in units is units sold less break-even units, and in percent that difference over units sold times 100; both are empty without a readable sales volume or a positive unit contribution, and the percentage is also empty when the volume is 0.
6. The flags are, in order: non-positive unit contribution, zero price, and volume below break-even, each exactly when its condition holds.
7. The regulatory basis and the note are fixed texts.
