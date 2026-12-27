# Proven properties

Partial proof.

It does not determine that a loan is or is not a high-cost mortgage under the law, does not check that the built-in thresholds are correct or current, does not work out APR, APOR or points and fees (they are inputs), and is not legal advice. The test harness types each input, converts text to a number the way the tool does, and turns the model's whole units back into ordinary numbers. A separate test by the author of the model found 11 differences in 5,547 inputs, all in points_fees_limit at an exact half cent: for a loan amount of 50746.1 the tool gives 2537.3 and the proof 2537.31.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. A year other than 2025 or 2026 gives a refusal; a missing year is read as 2026.
2. For accepted inputs the rate spread, its 6.5 or 8.5 point threshold, the points-and-fees limit and test, the prepayment penalty test and the list of triggers follow the stated rules, and a loan is marked high cost when at least one trigger fires.
