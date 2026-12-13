# Proven properties

1. The atomicity flag equals the atomicity classification derived from the settlement method and platform codes.
2. The atomicity status is compliant, failed, or conditional according to the atomicity flag.
3. The finality flag equals the finality classification derived from the finality type code.
4. Herstatt risk elimination holds exactly when the atomicity flag is PFMI compliant.
5. The verdict is pass for compliant atomicity, irrevocable finality, and unwind protection, fail for free delivery, undefined finality, or provisional finality without unwind protection, and conditional otherwise.
6. The settlement amount is passed through unchanged.
7. The currency is passed through unchanged.
8. The atomicity flag takes exactly one of its three declared codes, with compliance and failure matching their defining conditions.
9. The atomicity status takes exactly one of its three declared codes and corresponds to the atomicity flag.
10. The finality flag takes exactly one of its four declared codes and corresponds to the finality type.
11. The verdict takes exactly one of its three declared codes, and the pass and fail outcomes are mutually exclusive.
12. Herstatt elimination is equivalent to PFMI-compliant atomicity.
