# Proven properties

Partial proof.

The value is what the search returns; it is not proved to be the true internal rate of return. A reversed bracket is not reordered and can be reported as converged. Covered dates are YYYY-MM-DD, years 1900 to 2100, within 5,475 days of the first kept date; flows with no date or a very short date string are dropped, as in the tool. Outside the proof: more than 16 cash flows, absolute amounts above 1e12, bracket ends outside -1 to 20, or an iteration limit above 512. The computer's rounding and the power function (the tool's own code) are supplied by the test harness and are not proved. The regulatory_basis, note and compliance_flags fields are not covered.

It does not cover these output fields: note, regulatory_basis.

Most of its properties state that an output equals a rule written in the same model.

1. Given the computer's rounding and the power operation supplied by the harness, the dated flows that are kept, the value the search returns, its iteration count, the converged flag and the other covered fields follow the stated search rules.
