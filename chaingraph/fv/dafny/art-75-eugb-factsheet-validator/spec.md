# Proven properties

It covers only inputs where factsheet and use_of_proceeds are lists of objects, each status, allocation_report and external_reviewer is text or absent, and each amount is a finite number or absent.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The field affected is total_proceeds: for example the tool can report 55.970000000000006 where the exact sum is 55.97.

The properties state that an output equals a rule written in the same model.

1. The listed gaps are those of the eight Annex I sections, in order, whose status is not "complete"; a section that is not supplied has status "missing", and the last entry for a section is the one used.
2. annex_i_complete is true exactly when there are no gaps.
3. annex_ii_status is the supplied allocation_report, or "missing"; external_reviewer_status is the supplied external_reviewer, or "none".
4. total_proceeds is the sum of all amounts, with an absent amount counting as 0.
5. aligned_proceeds is the sum of the amounts whose alignment_verdict starts with "ALIGNED", rounded to two places.
6. proceeds_aligned_pct is the unrounded aligned sum divided by the total, times 100, rounded to two places, or 0 when the total is not above 0.
7. proceeds_threshold_pct is 100 and proceeds_threshold_met is true exactly when the rounded percentage is at least 100.
8. label_ready is true exactly when Annex I is complete, the threshold is met, annex_ii_status is "complete" and external_reviewer_status is "appointed".
9. conformance_score adds 30 for a complete Annex I (or 15 for at most two gaps), 40 for a met threshold (or 20 at 85 percent or above), 20 or 10 for a complete or partial allocation report, and 10 or 5 for an appointed or pending reviewer.
10. conformance_grade is A at 85 or above, B at 70, C at 55, D at 40, and F otherwise.
11. The reference texts and the note are fixed.
