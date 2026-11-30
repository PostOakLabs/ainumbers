# Proven properties

1. The finality flag equals the finality classification derived from the finality model code.
2. The finality pass flag is true exactly when the finality model code is not the traditional wire code.
3. The quality sum equals the one-decimal rounding of the sum of cash, treasury bill, and repo percentages.
4. The wide depeg flag is true exactly when the depeg spread in basis points exceeds one hundred.
5. The MiCA gap flag equals the T-plus-two settlement window indicator.
6. The critical flag is true exactly when the finality model is traditional wire, or the settlement is domestic with no reserve attestation and the liquid asset share is below ninety-five.
7. The gaps flag is true exactly when either the wide depeg flag or the MiCA gap flag is true.
8. The verdict is critical when the critical flag is true, elevated when only the gaps flag is true, and clear otherwise.
9. A critical verdict holds exactly when the critical flag is true.
10. An elevated verdict holds exactly when the critical flag is false and the gaps flag is true.
11. A clear verdict holds exactly when both the critical flag and the gaps flag are false.
12. A failed finality pass implies a critical verdict.
13. A wide depeg implies the verdict is not clear.
14. A MiCA gap implies the verdict is not clear.
