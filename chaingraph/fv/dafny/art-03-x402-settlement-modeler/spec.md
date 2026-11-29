# Proven properties

1. The recommended rail is the rail selected from the five rails by the winner rule.
2. If any rail is eligible then the selected rail is eligible.
3. If no rail is eligible then the selected rail has a score no higher than every rail.
4. The selected rail has a score no higher than every other eligible rail.
5. The per transaction fee equals the selected rail fee rounded to four decimal places.
6. The monthly cost equals the selected rail fee multiplied by the transaction volume, rounded to two decimal places.
7. The finality seconds equal the selected rail finality for the requested settlement speed.
8. The eligible rails equal the ordered list of eligible rail identifiers.
9. For every rail, eligibility equals the amount, payment type and finality condition.
10. For every rail, the score equals the per transaction fee times ten plus finality in hours, plus an ineligibility penalty and a low risk credit for the high counterparty profile.
11. The per transaction fee is nonnegative.
12. The monthly cost is nonnegative.
13. The per transaction fee is within 1/20000 of the unrounded selected rail fee.
14. The unrounded selected rail fee is within 1/20000 of the per transaction fee.
15. The monthly cost is within one half cent of the unrounded monthly fee.
16. The unrounded monthly fee is within one half cent of the monthly cost.
