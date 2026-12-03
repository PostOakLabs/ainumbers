# Proven properties

1. The finality tier is l1_final exactly when the L1 finalization flag is true.
2. The finality tier is batched exactly when L1 finalization is false and the batch was submitted.
3. The finality tier is soft exactly when neither L1 finalization nor batch submission is true.
4. The tier rank equals the rank derived from the L1 finalization and batch submission flags.
5. The reorg window risk is none exactly when the tier rank is 2.
6. The reorg window risk is low exactly when the tier rank is 1.
7. The reorg window risk is high exactly when the tier rank is 0.
8. Safe to release is true exactly when the tier rank is at least the corridor cutoff rank.
9. The tier rank is 0, 1, or 2.
10. The corridor cutoff equals the cutoff string derived from the cutoff rank.
11. The draft is pinned in every result.
12. The corridor cutoff rank is restricted to 0, 1, or 2.
