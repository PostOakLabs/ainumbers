# Proven properties

Partial proof.

It covers only inputs where fee_mix is an object or absent; amm_slippage is an object or absent (or null with an empty fee mix); no share or slippage value is a non-empty text or other value that cannot be read as a number; no fee token is named like a built-in object member without its own slippage entry; baseline_rail is absent or plain ASCII text that is not a built-in object member name; the monthly volume is not a non-zero figure within one millionth of zero; and all figures are finite and within the range the model can express.

Most of its properties state that an output equals a rule written in the same model.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands on a half unit of its rounded place, the tool can give a different result from the one proved here: blended_gas_cost, effective_cost, per_tx_saving, annual_saving, sponsorship_breakeven_tx and cfo_memo can differ. For example, a card payment of 133.75 dollars shows a saving of 2.1059 dollars per transaction in the tool's memo and 2.1060 in the model.

This is technical documentation, not financial advice. The fee figures are the tool's fixed assumptions.

The properties state that an output equals a rule written in the same model.

1. amm_slippage_bps is the sum over the fee mix tokens of share times slippage, rounded to 4 decimals.
2. blended_gas_cost is 0.0003 times one plus that slippage over 10000, rounded to 8 decimals.
3. server_paid_pct is the supplied figure, or 0 when it is absent or cannot be read.
4. effective_cost is one minus server_paid_pct, times blended_gas_cost, rounded to 8 decimals.
5. baseline_fee is the fixed fee of the rail plus the transaction amount times its percentage, rounded to 6 decimals: swift 18 and 0.1 percent, card 0.10 and 1.5 percent, ach 0.26 and nothing; an unknown rail uses the swift figures, and the amount is 1000 when absent.
6. per_tx_saving is baseline_fee minus effective_cost, rounded to 6 decimals.
7. annual_saving is per_tx_saving times the monthly volume (100000 when absent) times 12, rounded to 2 decimals.
8. sponsorship_breakeven_tx is the implementation months (3 when absent or zero) times 15000, divided by the rounded sponsored amount per transaction and rounded to a whole number; it is null when nothing is sponsored.
9. cfo_memo is the fixed wording filled with these figures.
