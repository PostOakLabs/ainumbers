# Proven properties

1. The asset code lies between 0 and 5 inclusive.
2. The designation code lies between 0 and 5 inclusive.
3. The singleness code lies between 0 and 3 inclusive.
4. The mechanism code is 0 or 1.
5. The jurisdiction code lies between 0 and 3 inclusive.
6. The finality tier equals the clamped sum of the asset base tier and the designation modifier.
7. The finality tier lies between 1 and 4 inclusive.
8. The finality tier is 1 exactly when that sum is at most 1.
9. The finality tier is 2 exactly when that sum is 2.
10. The finality tier is 3 exactly when that sum is 3.
11. The finality tier is 4 exactly when that sum is at least 4.
12. A finality tier of 1 excludes tiers 2, 3, and 4.
13. A singleness verdict of 0 occurs exactly when the singleness code is 0.
14. A singleness verdict of 1 occurs exactly when the singleness code is 1.
15. A singleness verdict of 2 occurs exactly when the singleness code is 2 or 3.
16. The wrapped gap flag is true exactly when the mechanism code is 0.
17. The no designation gap flag is true exactly when the designation code is 3 or 4.
18. The EMT gap flag is true exactly when the asset code is 3 and the designation code is not 0.
19. The singleness gap flag is true exactly when the singleness verdict is 2.
20. The applicable regime equals the regime code for the jurisdiction.
21. The recommendation equals the finality tier.
22. The settlement asset class equals the asset code.
23. A finality tier of 2 excludes tiers 1, 3, and 4.
24. A finality tier of 3 excludes tiers 1, 2, and 4.
25. A finality tier of 4 excludes tiers 1, 2, and 3.
26. The singleness verdict is 0, 1, or 2.
