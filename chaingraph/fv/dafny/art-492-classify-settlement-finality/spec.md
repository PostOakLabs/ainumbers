# Proven properties

Partial proof.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here.

The properties state that an output equals a rule written in the same model.

1. String inputs are trimmed of JavaScript whitespace when they are strings, else count as empty; numeric inputs count as finite values only, else NoReal.
2. settlement_model is the trimmed value when it is "optimistic_challenge", "validity_proof" or "single_slot_bft", else "optimistic_challenge".
3. tier_ladder is ["soft", "posted", "challengeable", "final"] for "optimistic_challenge", ["soft", "committed", "proven_unfinalized", "final"] for "validity_proof", else ["soft", "final"].
4. as_of_ts is IJSafeInt of as_of_ts_in when it is finite, or IJSafeInt(0) when it is not finite.
5. chain_label and claimed_tier are SomeStr of the trimmed input when non-empty, else NoStr.
6. required_tier is the trimmed required_tier_in when it is a valid tier of the model ladder, else "final".
7. earliest_final_at for "optimistic_challenge" is assertion_created_at plus challenge_window_seconds (604800.0 when missing) when batch_posted is true and assertion_created_at is finite, else NoReal.
8. earliest_final_at for "validity_proof" is proof_submitted_at plus l1_finality_seconds (768.0 when missing) when proof_accepted is true and proof_submitted_at is finite, else NoReal; for "single_slot_bft" it is NoReal.
9. ToIJson turns NoReal into IJNull, a real that is an integer within 9007199254740991 in absolute value into IJSafeInt of its floor, and any other finite real into IJNonSafe of its value.
10. finality_tier for "optimistic_challenge" is "soft" when batch_posted is false, "posted" when assertion_created_at is missing, "final" when as_of_ts reaches assertion_created_at plus the window, else "challengeable".
11. finality_tier for "validity_proof" is "soft" when batch_committed_at is missing, "committed" when proof_accepted is false, "proven_unfinalized" when l1_finalized is false, else "final".
12. finality_tier for "single_slot_bft" is "final" when included_in_block and quorum_committed are true, else "soft".
13. draft_pinned is true when the model is "optimistic_challenge" and challenge_window_seconds is missing, or the model is "validity_proof" and l1_finality_seconds is missing.
14. tier_rank is 0, 1, 2, 3 for the four ladder tiers in order, and 1 for "final" in "single_slot_bft"; any other tier gives -1.
15. reorg_exposure is "none" for "single_slot_bft", "high" for "soft", "posted" or "committed", "none" for "final", else "low".
16. meets_required_tier is true when tier_rank is at least the rank of required_tier.
17. claim_verdict is "no_claim" when claimed_tier is not a valid tier, "claim_overstated" when its rank is above tier_rank, else "claim_supported".
18. rationale is a list of text and number items: first an assumption text when settlement_model was not recognised.
19. It then adds branch texts for the model: challenge window, posting, assertion and challenge timing for "optimistic_challenge"; finality delay, commitment, proof, finality and proof cadence for "validity_proof"; inclusion, quorum, stake share and consensus text for "single_slot_bft".
20. It then adds a tail text when required_tier was not valid for the model, and one when claim_verdict is "claim_overstated".
