# Proven properties

Partial proof.

The test harness supplies the computer's rounding, the conversion of inputs to numbers, the trimming of text and the logarithm, the last copied from the tool; none of these is proved. Metrics are rounded to 10 decimals before the limit test. A calibration bin that is just the number 0 counts as a bin and can pass. The as_of_date, threshold_version, tests, back_test and results lists and compliance_flags are not covered. It does not check that any data or threshold is real.

It does not cover these output fields: as_of_date, back_test, tests, threshold_version.

Most of its properties state that an output equals a rule written in the same model.

1. Given the computer's rounding, the logarithm and the conversion of inputs, the thresholds applied and the counts of tests run, passed, breached and skipped follow the stated rules.
