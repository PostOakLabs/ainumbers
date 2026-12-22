# Proven properties

Model provenance: model-written, text-only.

1. Pins the refusal path of `TwinCompute`: `reasons` equals the model's ordered `Reasons(r)` list (holder check, per-snapshot field checks, duplicate snapshot ids, wrap and unwrap array and per-operation checks); when any reason is present the payload carries no network label and empty `snapshots`, `fee_accrual_between_snapshots`, `wraps` and `unwraps`.
2. Pins the accepted path shape: with no reasons, the output has one snapshot row per input snapshot, one accrual row per adjacent pair, one wrap row per wrap operation and one unwrap row per unwrap operation, with the fixed scope note and `issues` equal to the computed reasons list.
3. Pins each snapshot row over exact integers: `balance = floor(holder_shares * internal_ether / internal_shares)`, `balance_remainder` is the matching remainder, `cost_to_deposit_round_up = balance + 1` when the remainder is non-zero, `total_shares = internal_shares + external_shares`, `external_ether = floor(external_shares * internal_ether / internal_shares)`, and `total_pooled_ether = internal_ether + external_ether`.
4. Pins the cross-check residuals (declared totals minus computed totals, absent when no total is declared) and the optional fee block (`nofee_balance = floor(holder_shares * internal_ether / (internal_shares - shares_minted_as_fees))`, `net_balance = balance`, `fee_dilution = nofee_balance - net_balance`).
5. Pins accrual rows: `balance_delta` is the next balance minus the previous balance, `rebase_direction` follows the sign of the delta, and `fee_dilution_at_to` is the fee dilution of the later snapshot when present.
6. Pins wrap and unwrap rows: shares out and ether out use floor division against the referenced snapshot, remainders and the round-trip loss and its bound are computed in the model, and `floors_to_zero` holds exactly when the converted amount is zero.
7. Pins raw-slot handling in `TwinComputeFull`, which is the single call the twin driver makes: validation, ordered reasons, refusal and both rounding directions live in the model, and the driver only tags JSON values.

## Notes

Scope note: the model covers the `output_payload` of `compute` over exact integers. `compliance_flags`, the artifact build, `execution_hash` and the hashability walk are outside the model. A `report_timestamp` given as a JSON array or object is out of contract. Numbers that are not non-negative safe integers or digit-only strings of at most 80 digits are rejected, as the kernel rejects them. Mutation scores `TwinCompute` only. Twin note: 15 vectors; measured max divergence 0.
