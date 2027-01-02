# Proven properties

Partial proof.

It is not legal advice, files nothing and does not decide whether an incident is major.

It does not cover these output fields: entity_class, note, reporting_clock.awareness_at, reporting_clock.bank_holiday_calendar_ref, reporting_clock.classification_at, reporting_clock.entity_class, reporting_clock.logical_date, reporting_clock.stages.final_report.computed_from, reporting_clock.stages.final_report.extension.basis, reporting_clock.stages.final_report.extension.original_deadline, reporting_clock.stages.final_report.extension_rule, reporting_clock.stages.final_report.origin_rule, reporting_clock.stages.initial_notification.computed_from, reporting_clock.stages.initial_notification.extension.basis, reporting_clock.stages.initial_notification.extension.original_deadline, reporting_clock.stages.initial_notification.origin_rule, reporting_clock.stages.intermediate_report.computed_from, reporting_clock.stages.intermediate_report.extension.basis, reporting_clock.stages.intermediate_report.extension.original_deadline, reporting_clock.stages.intermediate_report.origin_rule, reporting_path_note, table_source, table_version, tpp_aggregated_submission.

Most of its properties state that an output equals a rule written in the same model.

This tool works out a reporting timetable from the timestamps and settings the caller supplies.

Reading timestamps, offsets and holiday dates and working out month lengths is done by the test driver and is not proved.

The properties state that an output equals a rule written in the same model.

1. schedule_state is "malformed" when malformed is true, "not_evaluable" when an awareness timestamp, a classification timestamp or the entity class is missing or the entity class is not known, otherwise "evaluable".
2. Known entity classes are credit_institution, ccp, trading_venue, nis2_essential_important, nca_notified and other.
3. contra is true when classMs is below awareMs with both present, or initMs is below classMs with both present, or interMs is below initMs with both present, or latestMs is below interMs with both present.
4. init_given is true when schedule_state is "evaluable" and contra is false.
5. The initial reason is "INITIAL_DEADLINE_LATE_CLASSIFICATION_ART5_2" when classMs is more than 24 hours after awareMs, "INITIAL_DEADLINE_CLASSIFICATION_4H" when classMs plus 4 hours is before awareMs plus 24 hours, "INITIAL_DEADLINE_AWARENESS_24H" when awareMs plus 24 hours is before classMs plus 4 hours, otherwise "INITIAL_DEADLINE_LIMBS_EQUAL".
6. init_reason is that initial reason when init_given is true; otherwise it is "TIMESTAMP_UNPARSEABLE_OR_NO_OFFSET" when malformed is true, "TIMESTAMP_ORDER_CONTRADICTION" when contra is true, and "STAGE_TIMESTAMP_MISSING" otherwise.
7. init_from_aware is true when awareMs plus 24 hours is before classMs plus 4 hours and classMs is at most 24 hours after awareMs; otherwise false.
8. init_ext_rule and inter_ext_rule are "EXTENSION_DENIED_NCA_WITHDRAWN" when withdrawn is true, "EXTENSION_DENIED_ENTITY_CLASS" when the entity class is credit_institution, ccp, trading_venue, nis2_essential_important or nca_notified, "EXTENSION_ALLOWED_WEEKEND_BANK_HOLIDAY" when holidays is not empty, otherwise "EXTENSION_ALLOWED_WEEKEND".
9. init_ext_applied is true when init_given is true, the raw initial deadline falls on a weekend or in holidays in local time, and the extension rule is "EXTENSION_ALLOWED_WEEKEND" or "EXTENSION_ALLOWED_WEEKEND_BANK_HOLIDAY".
10. The raw initial deadline is classMs plus 4 hours when classMs minus awareMs is above 24 hours or classMs plus 4 hours is before awareMs plus 24 hours, otherwise awareMs plus 24 hours.
11. init_deadline is the raw initial deadline when init_ext_applied is false; when it is true, it is the earliest working day after the local date of the raw initial deadline at local noon, skipping weekends and holidays.
12. init_state is "not_evaluable" when init_given is false or logicalPresent is false, "not_yet_due" when logicalMs is before init_deadline, "due" when logicalMs equals init_deadline, otherwise "overdue".
13. inter_given is true when schedule_state is "evaluable", initPresent is true and contra is false.
14. inter_reason is "TIMESTAMP_UNPARSEABLE_OR_NO_OFFSET" when schedule_state is not "evaluable" and malformed is true, otherwise "STAGE_TIMESTAMP_MISSING" when schedule_state is not "evaluable".
15. When schedule_state is "evaluable", inter_reason is "TIMESTAMP_ORDER_CONTRADICTION" when contra is true, "INTERMEDIATE_INITIAL_NOT_SUBMITTED" when contra is false and initPresent is false, otherwise "INTERMEDIATE_FROM_INITIAL_SUBMISSION_72H".
16. inter_ext_applied is true when inter_given is true, initMs plus 72 hours falls on a weekend or in holidays in local time, and the extension rule is "EXTENSION_ALLOWED_WEEKEND" or "EXTENSION_ALLOWED_WEEKEND_BANK_HOLIDAY".
17. inter_deadline is initMs plus 72 hours when inter_ext_applied is false; when it is true, it is the earliest working day after the local date of initMs plus 72 hours at local noon, skipping weekends and holidays.
18. inter_state is "not_evaluable" when inter_given is false or logicalPresent is false, "not_yet_due" when logicalMs is before inter_deadline, "due" when logicalMs equals inter_deadline, otherwise "overdue".
19. final_given is true when schedule_state is "evaluable" and interPresent is true.
20. final_from_update is true when interPresent is true, latestPresent is true and latestMs is above interMs.
21. final_reason is "TIMESTAMP_UNPARSEABLE_OR_NO_OFFSET" when final_given is false and malformed is true, "FINAL_NO_INTERMEDIATE_SUBMITTED" when final_given is false and malformed is false, "FINAL_FROM_LATEST_UPDATE_1M" when final_given is true and final_from_update is true, otherwise "FINAL_FROM_INTERMEDIATE_SUBMISSION_1M".
22. final_ext_applied is true when final_given is true and the raw final deadline falls on a weekend or in holidays in local time.
23. The raw final deadline is latestMs when final_from_update is true and interMs otherwise, plus monthLen days plus the lesser of baseDay and targetLastDay minus baseDay days.
24. final_deadline is the raw final deadline when final_ext_applied is false, otherwise the earliest working day after its local date at local noon, skipping weekends and holidays.
25. final_state is "not_evaluable" when final_given is false and malformed is true, and "no_final_report_yet" when final_given is false and malformed is false.
26. When final_given is true, final_state is "not_evaluable" when logicalPresent is false, "not_yet_due" when logicalMs is before final_deadline, "due" when logicalMs equals final_deadline, and "overdue" otherwise.
27. tpp is tpp unchanged.
