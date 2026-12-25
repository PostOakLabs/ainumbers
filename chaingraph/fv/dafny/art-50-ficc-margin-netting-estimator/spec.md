# Proven properties

Partial proof.

It covers only inputs with one of the four maturity buckets and gross notional, gross bilateral margin, z and sq all zero or more.

Most of its properties state that an output equals a rule written in the same model.

This tool estimates a netting benefit for cleared Treasury and repo positions from the figures the caller supplies. It is an educational estimate, not the official FICC margin figure.

The properties state that an output equals a rule written in the same model.

1. Net cleared margin is the absolute amount times z, sq and the bucket volatility, which is 3, 5, 6 or 7 from shortest to longest bucket.
2. With done-away selected that figure is multiplied by 0.9, and it is never below 0.001 times gross notional.
3. estimated_vbm and net_cleared_im are that margin rounded to a whole number, and gross_bilateral_im is the gross bilateral figure rounded.
4. The netting benefit is gross bilateral margin minus the cleared margin, or zero if not larger, rounded to a whole number.
5. The benefit percentage is the unrounded benefit over gross bilateral margin, times 100, to one decimal place, and zero when gross bilateral margin is zero.
6. done_away_uplift_pct is 10 when done-away is selected and 0 otherwise.
7. margin_by_bucket has four rows, 0-2y, 2-5y, 5-10y and 10-30y; only the chosen bucket carries the amount.
8. Each bucket row shows its DV01 to two decimals and its absolute value times z, its volatility and sq, rounded, without done-away or minimum charge.
9. minimum_charge_applied is true exactly when the unfloored cleared margin is below 0.001 times gross notional; the estimate then equals that charge, rounded.
10. The assumptions show the supplied confidence level and margin period, volatilities 3, 5, 6 and 7, and bucket correlation 0.8, with a fixed educational note.
11. Flags are always an estimate flag, then a minimum charge flag when applied, then a large benefit flag when the benefit percentage is 40 or more.
12. The margin figures, netting benefit and benefit percentage are never negative.
