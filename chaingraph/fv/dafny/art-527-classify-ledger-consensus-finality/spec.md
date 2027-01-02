# Proven properties

Partial proof.

It does not cover these output fields: rationale.

It covers only inputs where ledger numbers, epoch, slot, as_of_ts and time_bounds_max, when given, are whole numbers, 0 or above and within the safe integer range, a claimed tier is either one that the settlement model in use recognises or one that no settlement model recognises, and a defaulted settlement_model is deadline_bounded_inclusion.

For missing or wrong-type values the model can give a different answer from the tool. In an earlier run without these limits 131 such inputs differed.

Most of its properties state that an output equals a rule written in the same model.

Outside these limits, for a claimed tier that belongs to a different settlement model (for example notarized_pending under deadline_bounded_inclusion), the model says claim_overstated where the tool says no_claim. The proved claim rule treats any model's tier as recognised.

The rationale text is not covered: the model does not produce it. The compliance_flags list is not compared.

The properties state that an output equals a rule written in the same model.

1. settlement_model is always "deadline_bounded_inclusion", "federated_bft" or "alpenglow".
2. Under deadline_bounded_inclusion, an included transaction in a validated ledger is "final_success" for result "tes" and "final_failure_tec" for "tec".
3. With no inclusion and the highest validated ledger above the last ledger sequence, it is "final_never_included" if history is continuous, else "expired_unprovable".
4. Every other deadline_bounded_inclusion case is "pending".
5. Under federated_bft the outcome is "final" when externalized and "pending" otherwise.
6. Under alpenglow, an epoch and slot on different sides of activation, epoch 1064 and slot 459648000, give "pending".
7. Otherwise an epoch below 1064, or with no epoch a slot below 459648000, gives "pre_activation".
8. Stake percentages count only when between 0 and 100; with none usable, a post-activation alpenglow case is "pending".
9. It is "final" when notarize stake is 80 or more, or notarize and finalize stake are both 60 or more.
10. Failing that, skip stake of 60 or more gives "skipped".
11. Failing both, notarize stake of 60 or more gives "notarized_pending", and anything less gives "pending".
12. finality_tier always equals the outcome, and reorg_exposure is always "none".
13. required_tier is the supplied tier if valid for the model; otherwise "final_success" for deadline_bounded_inclusion and "final" for the others.
14. meets_required_tier is true exactly when the outcome equals required_tier.
15. A recognised claimed tier is "claim_supported" when it equals the outcome and "claim_overstated" when it does not; anything else is "no_claim".
16. draft_pinned is true when the model was defaulted, or for alpenglow when neither epoch nor slot was supplied, and false otherwise.
17. The as-of time, claimed tier and chain label are returned unchanged.
18. Under deadline_bounded_inclusion, submitted and included ledgers are returned as given, and a missing highest validated ledger shows as 0.
19. There result_class is "tes", "tec" or "other".
20. time_bounds_max is returned only under federated_bft and is empty for the other models.
