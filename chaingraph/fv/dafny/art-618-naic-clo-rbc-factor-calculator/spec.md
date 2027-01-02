# Proven properties

Partial proof.

It does not cover these output fields: scope_note, tranches.naic_designation (for an unrecognised designation the driver repeats the input), verify_note.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here.

The properties state that an output equals a rule written in the same model.

1. There is one output tranche for each input tranche, in the same order.
2. count is the number of input tranches.
3. total_bacv is the sum of bacv over all output tranches.
4. total_rbc is the sum of rbc_requirement over all output tranches.
5. Each output tranche has bacv equal to the input bacv_raw when bacv_raw is 0.0 or above, otherwise 0.0.
6. override_eligible is true when the designation in upper case is one of 2.C, 3.A, 3.B, 3.C, 4.A, 4.B, 4.C, 5.A, 5.B, 5.C or 6; otherwise false.
7. override_applied is true when override_eligible is true, claimed_bsl is true, thickness_present is true and thickness_pct is at or below 4.0; otherwise false.
8. A designation is valid when, in upper case, it is 1.A to 1.G, 2.A to 2.C, 3.A to 3.C, 4.A to 4.C, 5.A to 5.C or 6.
9. applied_factor is 0.0 when factor_valid is false, 0.11770 when override_applied is true, otherwise the table factor for the upper-case designation.
10. rbc_requirement is 0 when factor_valid is false; otherwise it is bacv multiplied by applied_factor, rounded to the nearest whole dollar, with halves rounded up.
11. rbc_requirement is never below 0.
12. error_invalid is true exactly when factor_valid is false.
13. naic_designation is the designation in upper case when factor_valid is true, otherwise the designation exactly as given.
14. thickness_present is copied unchanged from the input tranche.
15. vintage is always the fixed text that starts with "2026-12-IRE-MOD".
