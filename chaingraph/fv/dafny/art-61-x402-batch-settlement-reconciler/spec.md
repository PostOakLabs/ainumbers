# Proven properties

Partial proof.

Most of its properties state that an output equals a rule written in the same model.

When the difference between redeemed vouchers and the on-chain total exactly equals the tolerance, the tool can report it as outside tolerance, because it adds with ordinary computer arithmetic: one voucher of 3.26 against a total of 3.28 with tolerance 0.02 is within tolerance exactly, and the tool says it is not.

For a batch identifier, asset, escrow address, voucher identifier or currency that is not text, the model can give a different answer from the tool.

The driver turns amounts into numbers and the signed and redeemed fields into true or false the way the tool does; this is done outside the model.

This is technical documentation, not settlement or legal advice. The reconciler reads the declared vouchers and batch; it checks nothing on any chain.

The properties state that an output equals a rule written in the same model.

1. voucher_count is the number of vouchers and redeemed_count the number marked redeemed.
2. redeemed_total and unredeemed_value add the amounts of the redeemed and the other vouchers, counting an unreadable amount as zero; settlement_risk_window equals unredeemed_value.
3. batch_delta_minor_units is redeemed_total minus the on-chain total, and within_tolerance is true when its size is at most the tolerance.
4. recon_verdict is empty when there are no vouchers and the on-chain total is missing or zero; otherwise matched within tolerance, short below it, over above it, and at-risk in any other case.
5. merkle_root_preimage is the voucher identifiers sorted and joined with a bar, or empty when there are no vouchers.
6. batch_id and settlement_asset are returned as supplied, with an empty text and USDC when absent; escrow_address is null when nothing is supplied.
7. voucher_findings lists, in voucher order, an unredeemed finding for each voucher not redeemed and a missing-signature finding for each without signed_at.
8. note and status_asof are fixed texts.
