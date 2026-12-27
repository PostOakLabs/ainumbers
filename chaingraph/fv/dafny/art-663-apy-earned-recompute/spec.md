# Proven properties

Partial proof. When the disclosed yield is exactly at the accuracy limit, rounding in the tool can wrongly report a mismatch. Example: interest of 11 on a balance of 10,000 over 365 days is a yield of 0.11%, and a disclosed 0.06% is exactly 0.05 points away, which is allowed, but the tool works out a difference of 0.05000000000001009 and answers DIVERGES. The proof follows the tool here.

It does not check any interest, balance or disclosed figure, or that the accuracy band is the one a regulation requires. The test harness supplies four functions the proof takes as given: rounding a value to a computer number, the exponential and logarithm copied from the tool's own maths code, and JavaScript's writing of a number as text. The harness also turns the band test's no-result mark into an empty value. Inputs whose sums or results are too large for a computer number are outside the proof. The compliance_flags list is not covered.

Most of its properties state that an output equals a rule written in the same model.

1. The refusals and warnings, the average daily balance, the annual percentage yield earned and its rounded form, the difference from the disclosed figure, the band test, the verdict and the manual review mark follow the stated rules, with rounding, the exponential and the logarithm taken as given.
