# Proven properties

Partial proof.

Rounding note: the tool rounds binary numbers, so a figure exactly halfway can differ by one in its last digit. This affects expected_value, break_even_probability and pnl. Example: a pnl of 4.77 in the tool is 4.78 in the model.

It is not financial or trading advice, places no order and makes no payment.

Most of its properties state that an output equals a rule written in the same model.

This tool computes figures for a prediction market position that the caller supplies.

Numbers are converted to millionths by the test driver. When venue is given as a list, the tool and the model treat it differently.

The properties state that an output equals a rule written in the same model.

1. mode is "scalar" or "binary", and venue is the supplied venue or "polymarket" when blank.
2. A scalar side is "long" only when entered as such and "short" otherwise; a binary side is "no" only when entered as such and "yes" otherwise.
3. nContracts is the supplied count rounded to a whole number with halves up, at least 1, and 1 when none is given.
4. Scalar pnl is clamped settlement minus strike times unit value times contracts, sign reversed for short, rounded to cents.
5. Binary pnl is the payout when the side wins, less the entry price, for every contract, minus the venue fee, rounded to cents.
6. The disclaimer says it is not financial advice; the binary one also says to verify venue fee schedules before trading.
7. Binary entry price defaults to 0.50 and is held just inside 0 and the payout; scalar results show 0.
8. Binary payout defaults to 1 and is never below 10000 millionths; scalar results show 0.
9. Binary results show whether the event won and the venue fee; scalar results show 0 for both.
10. The kalshi fee is 0.07 times contracts times price times one minus price, rounded up to the cent, price being entry over payout.
11. Polymarket fees use the same shape, rounded to millionths with halves up for US and cut to five decimals for global.
12. cme_event charges 500000 millionths per contract, robinhood 100000 millionths, and other venues nothing.
13. The US Polymarket rate is 0.0695 from 2026-09-17, 0.06 from 2026-07-01 and 0.05 earlier; the date defaults to 2026-10-30.
14. The global rate is 0.07 for crypto, 0.04 for finance, politics, mentions or tech, 0 for geopolitics and 0.05 otherwise.
15. Binary results label the fee regime, rate and rounding, plus the category for global or the date for US Polymarket; scalar ones leave these empty.
16. Implied probability is entry over payout and break-even also counts the fee, both rounded to four decimals.
17. The no-vig value is the yes price over yes plus no prices, or the implied probability without a no price; scalar results show 0.
18. With your own probability, expected value weighs the winning and losing results, after fees, by that probability, held just inside 0 and 1.
19. The Kelly fraction is that edge over the net odds, never below 0, and the half-Kelly stake is half of it times bankroll.
20. Without your own probability, or in scalar mode, expected value, Kelly and stake are 0.
21. Binary odds give decimal odds as payout over entry, American odds, and the closest fraction with a denominator up to 99; scalar results are blank.
22. Forecast scores appear for binary results with both a forecast and an outcome: the squared error and the natural log of the probability given.
23. Scalar results give strike and settlement, defaulting to 3500000 and 4000000 millionths, and binary results show 0.
24. Scalar settlement is clamped to the contract limits, 0 and 100 by default, and settlement_delta is the clamped value minus strike.
25. Scalar unit value defaults to 200 and is at least 1, and settlementInRange says whether settlement was within the limits.
26. Binary results show 0 and false for the scalar clamp, delta, unit value and range fields.
