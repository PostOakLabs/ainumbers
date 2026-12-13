# Proven properties

1. The initial margin call equals the initial margin requirement rounded to two decimal places.
2. The variation margin call equals the variation margin requirement rounded to two decimal places.
3. The total required margin equals the combined margin requirement rounded to two decimal places.
4. The total mobilizable collateral equals the sum of eligible collateral values rounded to two decimal places.
5. The gap equals the difference between the total required margin and the total mobilizable collateral, rounded to two decimal places.
6. The shortfall flag is true if and only if that difference is greater than zero.
7. The detail count equals the number of collateral rows.
8. For every row, the ineligible flag matches whether that row's asset is ineligible for its class.
9. For every row, the eligible value equals the haircut adjusted notional rounded to two decimal places.
10. For every row, the mobilizable flag is true if and only if the row is not already posted and its raw eligible value is positive.
11. For every row, the haircut equals the haircut for that row's class and asset.
12. If the position is cleared through a central counterparty then the initial margin call, variation margin call and total required margin are all zero.
13. The initial margin call and the variation margin call are never negative.
14. For every row with nonnegative notional, the eligible value is nonnegative.
15. If every row notional is nonnegative then the total mobilizable collateral is nonnegative.
16. For a fixed class and clearing state, the initial margin call never decreases as the absolute portfolio value increases.
17. For every row with nonnegative notional, the eligible value lies between zero and the notional plus half a cent.
18. When every row notional is nonnegative, the total mobilizable collateral lies between zero and the sum of all notionals plus half a cent per row.
