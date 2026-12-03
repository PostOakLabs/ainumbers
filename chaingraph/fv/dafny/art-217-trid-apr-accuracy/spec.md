# Proven properties

1. A transaction is irregular exactly when it has more than one advance, irregular payment periods, irregular payment amounts, or a demand feature.
2. The tolerance is one quarter of a percentage point for an irregular transaction and one eighth otherwise.
3. The difference equals the disclosed rate minus the actual rate, rounded to four decimal places.
4. The absolute difference is the absolute value of the difference.
5. The rounded disclosed rate equals the disclosed rate rounded to four decimal places.
6. The rounded actual rate equals the actual rate rounded to four decimal places.
7. The disclosed rate is within tolerance exactly when the absolute difference is at most the tolerance.
8. A nonnegative difference within tolerance gives the accurate overstated ok verdict.
9. A negative difference within tolerance gives the accurate verdict.
10. A positive difference beyond tolerance gives the overstated violation verdict.
11. A nonpositive difference beyond tolerance gives the understated violation verdict.
12. The headroom equals the tolerance minus the absolute difference.
13. A rate within tolerance has nonnegative headroom.
14. A rate beyond tolerance has negative headroom.
15. The understated violation verdict implies a negative difference above the tolerance in absolute value.
16. The overstated violation verdict implies a positive difference above the tolerance in absolute value.
17. A zero difference gives the accurate overstated ok verdict.
18. Equal disclosed and actual rates are within tolerance and have headroom equal to the tolerance.
19. An irregular transaction is never judged more strictly than the same transaction classified as regular.
