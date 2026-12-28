# Proven properties

Partial proof.

Only fully filled-in actions and tokens are covered. Dates are read by the test harness, not by the proof. The detail text of each failing check and the compliance_flags list are not covered. The tool does not verify any token, signature or identity and does not enforce anything; it only compares the values declared to it.

It does not cover these output fields: failing_checks.detail.

Most of its properties state that an output equals a rule written in the same model.

1. For fully filled-in actions and tokens, the scope checks, failing checks, verdict and the covered fields follow the stated rules, given the dates read by the harness.
