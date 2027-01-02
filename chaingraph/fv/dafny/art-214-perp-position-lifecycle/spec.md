# Proven properties

Partial proof.

It does not cover these output fields: disclaimer.

It covers only inputs where venue is hyperliquid, dydx_v4, binance, empty or absent, and no number is so small or so large that it prints with an exponent.

The tool can differ from the proved result by 0.01 because ordinary computer arithmetic rounds. Example: realized_pnl_net can be 9009334.58 in the tool and 9009334.59 in the proved result; total_net_pnl and margin_returned can differ the same way. In testing with extreme values, margin_return_pct differed by 1.16 on about -4471809 percent, when initial_margin was only a few thousandths of a dollar.

What is not checked: whether prices, fees or funding rates are real, whether a venue's maintenance rate is current, and whether the position would have been liquidated. Profit is reported as if the position stayed open until the exit price, and liq_price is an approximation. This is not financial advice.

Known limit: a missing or unreadable number is replaced without a warning, for example the entry price by 50000 and the exit price by 52000. Any side other than short counts as long.

The properties state that an output equals a rule written in the same model.

1. venue, side, the two fee types and the two timestamps are read from the given texts: an empty venue is hyperliquid, any side but short is long, any fee type but maker is taker, and empty timestamps take fixed default dates.
2. Entry and exit price are raised to at least 0.01, position size to at least 0.000001, and leverage is held between 1 and 500.
3. entry_price, exit_price, position_size and funding_rate_per_interval are rounded to six decimal places and leverage to four; n_intervals is rounded to a whole number not below 0.
4. notional is entry times size, initial_margin is notional divided by leverage, and maintenance_threshold is notional times the maintenance rate, each rounded to six places.
5. The maintenance rate is the given mmr_pct divided by 100 (at least 0.0001) when it is a number, else the venue's built-in rate; mmr_pct shows it as a percentage rounded to four places.
6. liq_price is entry times (1 minus 1 over leverage plus the maintenance rate) for a long, and entry times (1 plus 1 over leverage minus that rate) for a short.
7. open_fee and close_fee are each trade value times the maker or taker percentage for that leg, rounded to cents, with a negative taker percentage counted as 0; total_fees is their sum.
8. price_delta is exit minus entry, and realized_pnl_gross is that difference times size, sign reversed for shorts, rounded to six places.
9. realized_pnl_net is realized_pnl_gross less total_fees, rounded to cents.
10. total_funding_impact is notional times the absolute funding rate times the number of intervals, rounded to cents; it is a cost for a long with a rate at or above 0 or a short with a negative rate, and a gain otherwise.
11. total_net_pnl is realized_pnl_net less the funding impact, rounded to cents.
12. margin_returned is initial_margin plus total_net_pnl, never below 0, rounded to cents.
13. margin_return_pct is total_net_pnl as a percentage of initial_margin, rounded to four places, or 0 when initial_margin is not above 0.
