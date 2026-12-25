# Proven properties

Partial proof.

The tool reads no chain: every vault figure is taken as given.

It covers only inputs the driver can pass to the model.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. The call is refused exactly when a reason is found, and a refused call returns no vault state, conversions, fee, round trip or drift.
2. Each conversion divides the amount by the stated share and asset figures, rounding down or up by operation; no output is given when the divisor is 0.
3. The round trip deposits and then redeems, reporting the shares, the assets returned, the loss in basis points and whether no shares were minted.
4. The fee is worked out from the stated basis amount and fee rate, and the rate drift compares the two snapshots.
5. virtual amounts are used unless virtual_amounts is exactly false, and the rounding table and notes are fixed.
