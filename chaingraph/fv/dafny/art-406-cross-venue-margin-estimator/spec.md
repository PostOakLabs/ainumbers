# Proven properties

Partial proof.

Most of its properties state that an output equals a rule written in the same model.

The driver turns each number field into an exact number and each text field into text the way the tool does; this is done outside the model.

The proof covers the tool's formulas in exact arithmetic. The tool itself uses ordinary computer arithmetic, so money and ratio figures can differ in the last digits shown, or more for very large amounts.

For a custody_model of constructor, toString or __proto__ the tool returns a stray internal value as the risk framing, while the model returns the unrecognised-model text.

This is technical documentation, not investment advice. The estimator uses the positions and terms supplied and verifies none of them.

The properties state that an output equals a rule written in the same model.

1. leverage_program_name, custody_model and constants_version are the supplied text with surrounding spaces removed, or empty when not supplied.
2. The multiples, percentages and days are the supplied numbers; a null counts as zero, and a missing or unreadable one is 0, except leverage_multiple, which is then 1.
3. venue_count and venue_positions list the supplied venues in order, each with its trimmed name and two amounts.
4. sum_isolated_margin_usd and financing_notional_usd are the sums of the venues' isolated margins and gross notionals, rounded to 2 decimals.
5. cross_venue_margin_requirement_usd and capital_freed_usd apply the offset, limited to the range 0 to 1, to the summed isolated margin, rounded to 2 decimals.
6. capital_efficiency_pct is the freed share of the summed margin, rounded to 6 decimals, or 0 when that sum is not above 0.
7. financed_amount_usd is the gross notional times one minus one over the leverage multiple, taken as 1 when not above 0; financing_cost_usd applies the annual rate over the horizon days out of 365.
8. counterparty_risk_framing is a fixed text for each of the two recognised custody models and another for any other, and disambiguation is a fixed text.
