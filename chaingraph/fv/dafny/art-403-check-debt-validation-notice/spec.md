# Proven properties

Partial proof.

It does not cover these output fields: asserted_note, disambiguation, element_status, regulatory_basis, response_period.note, response_period.notice_mailed_date (the driver repeats the input), table_source, table_version.

It covers only inputs with exactly ten element statuses, which the driver builds from notice_elements.

The tool checks that the declared notice elements are present and well formed; it does not check that any amount or statement in the notice is true, and it does not establish when the consumer received it.

The properties state that an output equals a rule written in the same model.

1. gaps names, in checklist order, each of the ten required elements whose status is not exactly "complete".
2. gap_count is the number of names in gaps, always from 0 to 10, and elements_checked is always 10.
3. The compliance flag is true exactly when gap_count is 0.
4. The completeness grade is "A" for no gaps, "B" for 1, "C" for 2 or 3, "D" for 4 to 6 and "F" for 7 or more.
5. mailing_assumption_days is the supplied number of days, or 0 if that number is negative.
6. With a valid mailing date, the assumed receipt time is the mailing time plus mailing_assumption_days days, counted in minutes.
7. With a valid mailing date, the dispute deadline is 30 days after the assumed receipt time and validation_period_days is 30.
8. Without a valid mailing date, validation_period_days is 0 and both the assumed receipt time and the dispute deadline are -1.
9. When both dates are valid, itemization_date_valid is 1 if the itemization time is at or before the mailing time and 0 if later; otherwise it is -1.
