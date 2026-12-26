# Proven properties

Partial proof.

pt_implied_fixed_yield_pct and the NEGATIVE_IMPLIED_YIELD flag are not covered. A pt_price given as null or empty text becomes 0.000001, not the 0.94 default, so yt_price becomes 0.999999 and the implied fixed yield is very large. This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. yt_levered_apy_pct and the YT unit, payout and net figures can differ (for example 32.5097 against 32.5098); where pt_price is very close to 1 the unit figure can differ by more (9999999999.7124 units against 10000000000).

It does not cover these output fields: not_financial_advice, pii_note, pt_implied_fixed_yield_pct, regulatory_basis, table_source, table_version.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. The inputs are limited to their ranges, and each derived price, yield, leverage, unit and profit figure and the invariant check follow the stated rules.
