# Proven properties

Partial proof.

Warning: the tool can give the opposite effectiveness mark from the proof when the dollar offset ratio is exactly halfway in its fourth decimal, because the tool rounds before the 80-125% test. Hedged 200.00 against hedging -159.99 (-0.79995): the tool says effective, the proof says not effective. Hedged 2,600.00 against 2,079.87: the tool says not effective, the proof says effective. Hedged 200.00 against 250.01 (1.25005): the tool says effective, the proof says not. In 2,000 cases each at -0.79995, 0.79995, -1.25005 and 1.25005, the mark differed in 1,096, 904, 1,036 and 964. The proof rounds a half upward, so it gives -0.7999 for -0.79995 and calls it not effective. The regression intercept ols_alpha can differ in the last decimal shown: 0.529574 in the tool against 0.529575 in the proof. This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. It does not check that the price series are true or that a hedge qualifies for hedge accounting under ASC 815 or IFRS 9, and it is not accounting advice. The test harness, not the proof, turns the input into the model's values and exact results back into ordinary numbers.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. The dollar offset ratio, the regression slope, intercept and fit, the hedge ratio, the effectiveness marks and the stated reason follow the stated rules in exact arithmetic.
