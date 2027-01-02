# Proven properties

Partial proof.

It covers only inputs with one of the four maturity buckets, z and sq zero or more, and a long-maturity position count of zero or more.

Most of its properties state that an output equals a rule written in the same model.

This tool estimates a cross-margining benefit from the positions and factors the caller supplies. It is an illustration, not a margin figure from any clearing house.

The properties state that an output equals a rule written in the same model.

1. Standalone margin is the absolute UST DV01 plus the absolute CME DV01, times z, sq and the bucket volatility, rounded to a whole number.
2. Cross-margined margin uses the absolute value of the two DV01s added together, times the same factors, rounded.
3. The reduction is standalone minus cross-margined margin before rounding, or zero if not larger, then rounded to a whole number.
4. The reduction percentage is the unrounded reduction over unrounded standalone margin, times 100, to one decimal place, and zero when standalone is zero.
5. An eligible offset row is listed only when the two DV01s are non-zero with opposite signs, showing the bucket and both to one decimal.
6. Ineligible offsets list each unknown CME contract, then a same-direction row when both DV01s are non-zero with the same sign.
7. The account note is the customer text for a customer account and the house text otherwise.
8. The combined portfolio block is fixed text and figures, with the supplied count of long-maturity positions.
9. The assumptions show the supplied confidence level and margin period, an approximate DV01 table and correlation 0.8, with a fixed note.
10. Flags, in order, mark a customer account, any ineligible offset, a reduction of 30 percent or more, and a reduction above 80 percent.
11. Standalone, cross-margined, reduction and percentage figures are never negative, and the reduction never exceeds standalone margin.
