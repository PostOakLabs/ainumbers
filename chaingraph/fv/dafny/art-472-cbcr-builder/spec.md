# Proven properties

Partial proof.

At exactly the tolerance, rounding can flip a check: 0.1 plus 0.2 against 0.2 with a tolerance of 0.1 gives review_required. It covers reports with at most 32 rows in each input table; a larger report is outside this proof. The computer's rounding is supplied by the test harness and is not proved. The check id and description texts, the not_submittable text and the compliance_flags list are not covered. The figures are taken as declared. This is not tax advice and the output is not a filing.

It does not cover these output fields: checks.description, checks.id, not_submittable.

Most of its properties state that an output equals a rule written in the same model.

1. Given the computer's rounding supplied by the harness, the totals, the checks, the status and the covered fields follow the stated rules.
