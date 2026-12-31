# Proven properties

Model provenance: model-written, text-only.

1. compute records whether the declared inputs were refused. Dafny: ensures o.refused == refused.
2. A refusal names the first guard that failed. Dafny: ensures o.refusal_code == refusal_code.
3. Base reward per increment is floor(INC * BASE_REWARD_FACTOR / isqrt(T)). Dafny: ensures o.bpi == bpi.
4. Base reward is (eb / INC) times base reward per increment. Dafny: ensures o.base_reward == base_reward.
5. The three flag rewards are source, target and head. A hit outside an inactivity leak pays the flag weight times the participating balance share, and a miss pays nothing. Dafny: ensures o.fr0 == fr0 && o.fr1 == fr1 && o.fr2 == fr2.
6. Missed source and target pay weight / 64 and a missed head pays nothing. Dafny: ensures o.fp0 == fp0 && o.fp1 == fp1 && o.fp2 == fp2.
7. Proposer inclusion reward is the sum over included attestations of newly set flag weights times that attestation base reward, divided by 448. Dafny: ensures o.proposer_inclusion == proposer_inclusion.
8. Sync participant reward per slot is the per-epoch sync allotment divided by the committee size, zero off committee. Dafny: ensures o.part_reward == part_reward.
9. Sync delta is slots_set times per-slot reward minus (slots_counted - slots_set) times per-slot reward. Dafny: ensures o.sync_delta == sync_delta.
10. Sync proposer share is 8 / 56 of per-slot reward times slots_set. Dafny: ensures o.sync_proposer == sync_proposer.
11. Inactivity score rises by 4 on missed target or falls by 1 with a zero floor, then falls by 16 with a zero floor outside a leak. Dafny: ensures o.score_after == score_after.
12. Inactivity penalty is null when owed and the string 0 otherwise, because its quotient is unpinned. Dafny: ensures o.inactivity_penalty == inactivity_penalty.
13. Initial slashing penalty is eb / 4096, zero when not slashed. Dafny: ensures o.initial_penalty == initial_penalty.
14. Whistleblower reward is eb / 4096, zero when not slashed. Dafny: ensures o.whistleblower == whistleblower.
15. Proposer slashing reward is whistleblower * 8 / 64. Dafny: ensures o.proposer_cut == proposer_cut.
16. Correlated penalty is the whole stake value when slashings_sum >= T, null below that when the multiplier is unpinned, and the string 0 when not slashed. Dafny: ensures o.correlated_penalty == correlated_penalty.
17. Correlated penalty epoch is max(exit_epoch + 256, slash_epoch + 8192) - 4096 as a decimal string, null when not slashed. Dafny: ensures o.correlated_epoch == correlated_epoch.
18. Net epoch delta is flag rewards plus proposer inclusion plus positive sync delta, minus flag penalties minus negative sync delta. Dafny: ensures o.net_delta == net_delta.
19. pending_pin lists the figures withheld for an unpinned constant, in the order inactivity then correlated penalty. Dafny: ensures o.pending_pin == pending_pin.
20. issues is empty on success and holds the single refusal code on refusal. Dafny: ensures o.issues == issues.
21. A refused result reports zero base reward per increment and zero net delta. Dafny: ensures refused ==> (o.bpi == 0 && o.net_delta == 0).

## Notes

Scope note: the twin driver calls TwinComputeFull, converting JSON observations into raw (kind, text, tag) values with inclusion_attestations passed as a bounded prefix of 2 entries (fixtures supply at most 1). The mutation scorer scores TwinCompute and function bodies only. Coercions: non-number/non-string maps to absent tag 2, non-boolean to tag 2, non-object/array to tag 0. Twin note: 11 vectors; max divergence 0 on the current main kernel.
