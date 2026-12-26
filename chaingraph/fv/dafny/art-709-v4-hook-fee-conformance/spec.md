# Proven properties

Partial proof.

The tool does not read any chain or contract: every fee, swap and declaration is taken as given.

These output fields are modelled but were not compared with the tool: declared_hook_charge, declared_lp_fee_bounds, declared_total_fee_cap_pips, domain_errors, pool_fee, protocol_fee, totals.per_recipient. The comparison of 3,282 inputs included per_swap.

It covers only inputs the driver can pass to the model.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. A call is refused exactly when the input is not valid, and each refusal check gives its own error code and detail text, in order.
2. The protocol fee splits into two 12-bit directions and is valid only when both are at most 1,000.
3. Each swap has one row, with its fee figures, charges, cap check and status, and the status counts and totals are the counts and sums over those rows.
4. The fee story is explained only when the protocol fee is valid, no swap has a fee mismatch or is indeterminate, the splits sum to 10,000 and any total cap holds.
