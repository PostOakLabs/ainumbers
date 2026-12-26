# Proven properties

Partial proof.

Known difference in the tool itself: it rounds the approval-rate ratio before applying its four-fifths screen. Compare the unrounded rates using the original counts, and treat the screen as a diagnostic, not a fair-lending legal standard or a finding of discrimination or compliance. This proof does not show that the metrics or thresholds are the right test for any law, that the counts are correct, or that a passing result means there is no discrimination. This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. In an earlier test run of 5,454 inputs, 4 differed in the last digit, in the approval rate, standardized mean difference or z statistic. Example: group A 7 of 100000 and group B 15 of 100000 gives a group B approval rate of 0.0001 in the tool and 0.0002 in exact arithmetic. An input that is not an object at all makes the tool raise an error, which this proof does not cover. The test harness passes the raw values to the model and turns its whole-number results back into decimals.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. The two approval rates, the adverse impact ratio, the four-fifths result and flag, the pooled proportion, two-proportion z statistic and its two critical flags, the odds ratio and the standardized mean difference follow the rules stated in the model, from the two approval counts and totals.
2. Missing or unusable counts give the INSUFFICIENT_DATA result.
