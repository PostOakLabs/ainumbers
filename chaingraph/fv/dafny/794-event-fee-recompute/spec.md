# Proven properties

Partial proof.

It does not check that the built-in fee schedules are correct or current, or that any trade or charge happened. The compliance_flags list is not covered. The test harness, not the proof, fills in these: the verdict, role, kind, rounding mode and fee check words; the evidence record; the manual review mark on a refusal; fills_in (the number of fills); the empty rebate_share_bp outside rebate-share venues; which venues show category and effective_date_pinned; and the copy of the reported fee. For dates before 7 July 2026 the wording of source_pin is supplied by the test harness.

Most of its properties state that an output equals a rule written in the same model.

1. The refusals, the venue settings chosen, each fill's and order's fees, rebates and carried amounts, the totals, the fee check and the agreement of the sums follow the stated rules.
