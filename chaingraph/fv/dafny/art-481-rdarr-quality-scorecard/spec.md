# Proven properties

Partial proof.

It covers only inputs where guide_version, cutoff_date, the prerequisite area values and the record node ids are text, numbers, true or false, null or absent.

The properties state that an output equals a rule written in the same model.

1. guide_version is the supplied one, or the ECB guide text when none is given; cutoff_date is the supplied one, or empty.
2. total_records is the number of extract records, and there are five metrics, each using that total.
3. completeness counts the records that have every mandatory attribute present and not empty.
4. referential integrity counts the records whose node id is in the supplied hierarchy list.
5. timeliness counts the records whose as_of_date is text that is not after the cutoff date.
6. reconciliation coverage counts the records marked reconciled with the boolean true, and the manual adjustment ratio counts those marked manually adjusted with the boolean true.
7. Each percentage is the count divided by the total, times 100, cut off after two decimal places, or 0 when there are no records.
8. Each metric keeps its name, its prerequisite area (supplied or default), its comparison direction and its supplied threshold.
9. A metric without a threshold is threshold_missing; the first four pass at or above the threshold, and the manual adjustment ratio passes at or below it.
10. The pass, breach and missing counts add to five.
11. The overall status is incomplete_policy when any threshold is missing, otherwise breach when any metric breaches, otherwise pass.
12. The four not-proven entries and the closing statement are fixed texts.
