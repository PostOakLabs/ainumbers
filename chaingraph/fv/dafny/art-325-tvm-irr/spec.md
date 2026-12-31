# Proven properties

Partial proof.

The value is what the search returns; it is not proved to be the true internal rate of return. A reversed bracket is not reordered: for cash flows -1000 and 1200 with lo 0.3 and hi 0, the tool reports 15 percent and converged, which is not evidence that 15 percent is the rate. Outside the proof: more than 16 cash flows, absolute amounts above 1e12, bracket ends outside -1 to 20, or an iteration limit above 512. The computer's rounding and the power function (the tool's own code) are supplied by the test harness and are not proved. The regulatory_basis, note and compliance_flags fields are not covered.

It does not cover these output fields: note, regulatory_basis.

Most of its properties state that an output equals a rule written in the same model.

1. Given the computer's rounding and the power operation supplied by the harness, the value the search returns, its iteration count, the converged flag and the other covered fields follow the stated search rules.
