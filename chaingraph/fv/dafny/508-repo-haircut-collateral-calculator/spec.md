# Proven properties

1. The base haircut percentage equals the base haircut defined for the collateral code.
2. The regulatory floor percentage is one half for sovereign collateral and two otherwise.
3. The legacy haircut equals the larger of the adjusted base haircut and the regulatory floor.
4. The Canton haircut equals the larger of the Canton-adjusted base haircut and the regulatory floor.
5. The weekend saving equals the cent-rounded difference between the legacy and Canton haircuts.
6. The active haircut is the Canton haircut when the Canton service is active and the legacy haircut otherwise.
7. The initial margin equals the cent-rounded notional times the active haircut divided by one hundred.
8. The variation margin threshold equals the cent-rounded notional divided by five hundred.
9. The haircut tier equals the tier defined for the active haircut.
10. The weekend saving is exactly one and one half percentage points.
11. The teal tier holds exactly when the active haircut is at most four.
12. The warn tier holds exactly when the active haircut is above four and at most six.
13. The red tier holds exactly when the active haircut is above six.
14. The legacy haircut is never below the Canton haircut.
15. The variation margin threshold is non-negative.
16. The active haircut is non-negative.
17. The initial margin is non-negative.
