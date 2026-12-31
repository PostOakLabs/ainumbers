# Proven properties

Partial proof.

Known difference in the tool itself: when the tool is called through its API or agent interface and the odd days are a full payment period or more, it drops whole periods of delay and overstates the APR. The proof follows the tool as written, so it does not show that the APR is right. This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. Near a zero remainder this changes the verdict: a loan of 23474 repaid in 13 payments of 1805.6923076923076 is reported as 0 percent by the tool and as having no starting range by the proof. It can also change the step count or the last digit of the APR. The test harness turns number fields given as text into numbers and drops values that are not finite numbers before the proved steps.

It does not cover these output fields: note, regulatory_basis.

It covers only inputs whose payments per year are at least 1; the model itself raises any smaller value to 1 before the proved step, so no input is left out.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. The search starts only when the stated gates find a starting range, and otherwise the rate and annual rate are zero.
2. The midpoint search follows the stated steps, limit and stopping width, and the reported convergence flag and rate follow from its result.
