# Proven properties

Partial proof.

It does not cover these output fields: cutoff_applied (the driver repeats the input), cutoff_timezone, dual_date_note, events_flagged (only the number of entries is compared), input_issues (only the number of entries is compared), issues, note, reference, timezone_note.

It covers only inputs after the driver has read the events and the cutoff time into numbers within one day.

Rounding difference of one last-digit unit: with 23 of 80 events on time, on_time_rate is 28.7 in the tool and 28.8 in exact arithmetic.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here.

The properties state that an output equals a rule written in the same model.

1. When cutoffValid is false, total, onTime, fmtNonconf, flagged, badTs and badType are all 0.
2. Event status 0 means accepted, 1 means refused timestamp_ct and 2 means refused event_type.
3. When cutoffValid is true, total is the number of events with status 0 if eventsArgValid is true, otherwise 0.
4. When cutoffValid is true, badTs is the number of events with status 1 and badType is the number with status 2, counted over the same events as total.
5. When cutoffValid is true, onTime is the number of events with status 0 where sameDay is true and mins is below cutoffMins, or mins equals cutoffMins and sec is 0.
6. When cutoffValid is true, fmtNonconf is the number of events with status 0 whose mach flag is false.
7. When cutoffValid is true, flagged is the number of events with status 0 that are not on time or whose mach flag is false.
8. inputValid is true when cutoffValid is true, eventsArgValid is true, badTs is 0 and badType is 0.
9. onTimeRate is onTime divided by total multiplied by 100, rounded to one decimal place with halves rounded up, when total is above 0; otherwise it is 100.0.
10. When eventsArgValid is false, total is 0.
11. When cutoffValid is true, lateAlloc is the number of events with status 0 that are not on time and whose isAlloc flag is true.
12. When cutoffValid is true, lateConf is the number of events with status 0 that are not on time and whose isAlloc flag is false.
