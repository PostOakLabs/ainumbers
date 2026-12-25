# Proven properties

Partial proof.

It covers only inputs where the amounts and the tolerance are in whole cents. With fractions of a cent, the balance check can pass where exact arithmetic fails.

Inside that limit the tool can still fail a fatal check that exact arithmetic passes. For example, cet1_capital_usd 2667.34 with tier1_capital_usd 2666.35 and rounding_tolerance_usd 0.99 fails EDIT-RCR-01 in the tool and passes exactly. The check of Tier 1 capital against Total capital (EDIT-RCR-02) behaves the same way. This can change gate_status, all_fatal_passed and fatal_failure_count.

The two ratio warning checks (EDIT-RCR-04 and EDIT-RCR-05) can differ from exact arithmetic in either direction when a reported ratio is almost exactly 0.0005 away from the computed one. This changes warning_failure_count but not gate_status.

It does not cover these output fields: checks.description, coverage_note.

It covers only inputs where both schedules are present, the rounding tolerance and both reported ratios are not negative, and the amounts and the tolerance are in whole cents with no amount larger than 10 trillion USD.

The properties state that an output equals a rule written in the same model.

1. check_count is 10 and report_form is "FFIEC 031".
2. EDIT-RC-01 passes when total assets minus the sum of total liabilities and total equity capital, rounded to cents, is within the rounding tolerance in size.
3. EDIT-RC-02 passes when total assets is zero or more, and EDIT-RC-03 when total equity capital is zero or more.
4. EDIT-RCR-01 passes when CET1 capital is at most Tier 1 capital plus the tolerance, and EDIT-RCR-02 when Tier 1 capital is at most Total capital plus the tolerance.
5. EDIT-RCR-03 passes when total risk-weighted assets is above zero.
6. EDIT-RCR-04 and EDIT-RCR-05 pass when total risk-weighted assets is not above zero, or when the reported ratio is less than 0.0005 away from the capital amount divided by it.
7. EDIT-META-01 passes when the two entity_id values are equal and not empty, and EDIT-META-02 does the same for reporting_period.
8. fatal_failure_count counts the failed fatal checks and warning_failure_count the failed warning checks; together they are at most 10.
9. all_fatal_passed is true exactly when there are no fatal failures; gate_status is "review_required" when there is at least one and "auto_pass" otherwise.
10. A failed EDIT-RC-01 means all_fatal_passed is false.
11. entity_id and reporting_period are taken from Schedule RC, or from Schedule RC-R when the RC value is empty.
12. rounding_tolerance_usd is returned as used and is not negative.
