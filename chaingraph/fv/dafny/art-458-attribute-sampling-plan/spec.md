# Proven properties

Partial proof.

The sample size can differ from the proof by one when the calculation lands exactly on a whole number, because of rounding, and the interval, start offset and selected items change with it: with a population of 60, confidence 95, tolerable rate 95 and expected rate 76 the tool gives 6 and the proof 5. In our tests at whole-number results this happened only with a tolerable rate of 90 or more. It does not check that the population, hash or rates are real, or that the plan meets any audit standard. The test harness, not the proof, works out the logarithm quotient ln(alpha)/ln(1-rate) with ordinary computer arithmetic, the same way the tool does, and picks the confidence and rate that go into it; the sample size depends on that quotient. The expansion_factor can differ from the proof in its last digit: with a population of 20, confidence 99 and expected rate 2 the tool gives 1.6666666666666665 and the proof 1.6666666666666667. The compliance_flags list is not covered. The start offset comes from adding up the characters of the supplied population_hash text; nothing checks that this text is a hash of the population.

Most of its properties state that an output equals a rule written in the same model.

1. Given the logarithm quotient, the input defaults, the expansion factor, the sample size, the interval, the start offset and the selected items follow the stated rules.
