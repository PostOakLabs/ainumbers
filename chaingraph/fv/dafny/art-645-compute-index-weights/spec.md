# Proven properties

Partial proof.

With a negative market cap the weight-sum check can fail through rounding (rows 100000000, 1 and -99999999.99). It covers indexes with at most 128 rows; a larger index is outside this proof. The computer's rounding is supplied by the test harness and is not proved. The methodology_notes, not_proven, fence and regulatory_framework texts and the compliance_flags list are not covered. The input values are taken as declared and are not checked against any market source.

It does not cover these output fields: fence, methodology_notes, not_proven, regulatory_framework.

Most of its properties state that an output equals a rule written in the same model.

1. Given the computer's rounding supplied by the harness, the errors, the row values, the weights, the weight sum, the tolerance mark and the covered fields follow the stated rules.
