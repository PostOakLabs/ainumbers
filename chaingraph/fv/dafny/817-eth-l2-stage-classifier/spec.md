# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.refused == false`.
2. The model guarantees `|o.statuses| == 11`.
3. The model guarantees `o.statuses == mkStatuses(r1, r2, r3, r4, r5, r6, c1, c2, c3, pt, actors, share, nDays, uDays)`.
4. The model guarantees `o.statuses[0] == boolStatus(r1)`.
5. The model guarantees `o.statuses[1] == boolStatus(r2)`.
6. The model guarantees `o.statuses[2] == boolStatus(r3)`.
7. The model guarantees `o.statuses[3] == boolStatus(r4)`.
8. The model guarantees `o.statuses[4] == boolStatus(r5)`.
9. The model guarantees `o.statuses[5] == proofDepend(pt, minIntStatus(actors, 5))`.
10. The model guarantees `o.statuses[6] == (if c1 == 0 then NA else minRealStatus(share, 75.0))`.
11. The model guarantees `o.statuses[7] == (if c2 == 2 then Indet else (if c2 == 0 then Met else minRealStatus(nDays, 7.0)))`.
12. The model guarantees `o.statuses[8] == proofDepend(pt, boolStatus(r6))`.
13. The model guarantees `o.statuses[9] == minRealStatus(uDays, 30.0)`.
14. The model guarantees `o.statuses[10] == (if c1 == 2 then Indet else (if c1 == 0 then NA else boolStatus(c3)))`.
15. The model guarantees `o.declared_level == levelOf(mkStatuses(r1, r2, r3, r4, r5, r6, c1, c2, c3, pt, actors, share, nDays, uDays))`.
16. The model guarantees `o.highest_confirmed_stage == highFor(mkStatuses(r1, r2, r3, r4, r5, r6, c1, c2, c3, pt, actors, share, nDays, uDays))`.
17. The model guarantees `o.first_unresolved_stage == firstUnresolvedOf(mkStatuses(r1, r2, r3, r4, r5, r6, c1, c2, c3, pt, actors, share, nDays, uDays))`.
18. The model guarantees `o.live_stage_asserted == false`.
19. The model guarantees `o.failed_criteria == filterStatus(mkStatuses(r1, r2, r3, r4, r5, r6, c1, c2, c3, pt, actors, share, nDays, uDays), IDS, Failed)`.
20. The model guarantees `o.indeterminate_criteria == filterStatus(mkStatuses(r1, r2, r3, r4, r5, r6, c1, c2, c3, pt, actors, share, nDays, uDays), IDS, Indet)`.
21. The model guarantees `o.issues == issuesFor(mkStatuses(r1, r2, r3, r4, r5, r6, c1, c2, c3, pt, actors, share, nDays, uDays), IDS)`.
22. The model guarantees `o.edge_cases_not_evaluated == EDGE_CASES`.

## Notes

Scope note: the claim covers declared-valid inputs only. The kernel's input refusals are not modelled, and a refused input is outside the claim. The twin driver encodes an absent value as a sentinel (tri-state value 2, fraud proof actors -1, shares and exit windows -1, empty proof system type); the kernel treats an absent value as null and returns indeterminate for it, and the sentinels map to that. The driver makes no stage or criterion decision. The twin driver carries reviewed conversion fixes (tri-state values as integers, decimal-string conversion of numbers); numbers in exponent notation are not converted. Mutation note: 19 of 21 scored mutants killed (0.905); 2 mutants in the second property group survive and were not investigated. A supplementary deep comparison that ignores key order was run over every compared path, against both the recorded output and the kernel on the current main bytes, and found 0 mismatches over 4 vectors.
