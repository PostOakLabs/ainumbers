# Proven properties

Partial proof.

This is not financial advice and the proof does not show that any trade is profitable, safe or available, or that the funding rates and prices are correct. The compound figures are NOT proved: compound_annualized_rate_pct, gross_compound_arb_apr_pct, perp_funding_compound_apr_pct and total_carry_compound_pct are worked out by the test harness, from rates the model returns. This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. In a test of 9,000 inputs, 26 differed in the last digits of basis_pct, annualized_basis_pct or gross_simple_arb_apr_pct at very large values. Example: spot price 0.035, perpetual price 65130, hourly funding 0.01 gives annualized_basis_pct 1630109981142.8547 in the tool and 1630109981142.8545 in the model. The test harness also turns each input into a typed value. Text comparisons are limited to plain ASCII.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. The hourly and simple annualized funding rates, the basis figures, the cross-venue comparison and fees, the delta-neutral simple carry and the fixed notes follow the rules written in the model.
2. Inputs the tool refuses are reported as errors by the model.
