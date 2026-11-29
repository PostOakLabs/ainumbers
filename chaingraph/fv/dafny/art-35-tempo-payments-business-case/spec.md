# Proven properties

1. The rail is one of card, swift, ach, or sepa.
2. The stablecoin is one of usdc, usdt, or pathusd.
3. The verdict is migrate, evaluate, or hold.
4. The break even months equals the sentinel exactly when the exact annual saving is not positive.
5. A migrate verdict implies an exact annual saving above 50000 and a break even of at most 12 months.
6. An evaluate verdict implies an exact annual saving above 5000 and a break even of at most 24 months.
7. A hold verdict implies an exact annual saving of at most 5000 or a break even above 24 months.
8. The annual saving in dollars equals the exact annual saving rounded to two decimals.
9. The monthly saving in dollars equals the exact annual saving divided by twelve, rounded to two decimals.
10. The incumbent cost per transaction equals the rail fixed fee plus the transaction amount times the rail percentage, rounded to six decimals.
11. The tempo cost per transaction equals 0.0003 plus the transaction amount times the AMM percentage, rounded to six decimals.
12. The per transaction saving equals the exact per transaction saving rounded to six decimals.
13. The saving in basis points equals the exact per transaction saving divided by the transaction amount times 10000, rounded to two decimals, or zero when the transaction amount is zero.
14. The implementation cost equals the implementation months times 15000, rounded to two decimals.
15. The break even months equals the exact break even rounded to one decimal when the exact annual saving is positive, and the sentinel otherwise.
16. The output rail and stablecoin equal the input rail and stablecoin.
17. A sentinel break even implies a hold verdict.
