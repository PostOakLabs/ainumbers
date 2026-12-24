# Proven properties

The proof uses exact arithmetic and the tool uses ordinary computer arithmetic, so on the tested inputs usd_traffic_cost differed by at most 0.01 and cc_burned by at most 0.000001. No tested input changed free_period_applies or any text field.

The properties state that an output equals a rule written in the same model.

1. The echoed and defaulted inputs, whether the free period applies, and the effective rate.
2. The traffic cost rounded to cents, the coin amount burned (zero when the price is not positive), and the fixed source texts.
