# Proven properties

Partial proof.

27 of 9,000 compared inputs differ by rounding. min_spread_to_break_even, gross_profit, net_profit and gross_spread differ by one unit in the last place shown; net_edge_pct is worked out from net_profit, so it can differ by more when the capital is small. Money example: net_profit 0.59 in the tool and 0.6 in the proof. On that same input, where the capital is 1, net_edge_pct is 59 in the tool and 60 in the proof. The sign of net_profit and arb_exists never differed. This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. It does not check that any price is real or can be traded, or that the fee schedules are current, and it is not investment or trading advice. Venue names, fee regime, market category and date that are not text are outside the proof (17,277 generated inputs skipped). The test harness types each input and turns the result back into the tool's output.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. The prices, spread, stake, contract count, deployed capital, gross profit, each venue's fee under the stated schedule, total fees, net profit, net edge, break-even spread, implied probabilities and their gap follow the stated rules, with defaults for missing values.
2. Total fees are the two fees added together, net profit is gross profit less fees, and the arbitrage mark follows the stated rule.
