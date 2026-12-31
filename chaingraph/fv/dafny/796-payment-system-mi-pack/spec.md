# Proven properties

Partial proof.

Known limit of the tool: the share of payments credited within one hour is compared with the 75 percent target after rounding to two decimal places, so 74995 of 100000 payments (74.995 percent) is reported as meeting it.

These output fields are modelled but were not compared with the tool: allowed_profiles, by_channel_not_an_array, failures_not_an_array, identifier_or_free_text_value_in_declared_field, malformed_channel_entry, malformed_failure_entry, period, period_date_not_a_real_calendar_date, period_wrong_type, prior_period_wrong_type, profile, profile_not_in_closed_set, refused_because, refused_field, transactions_count_missing_or_not_nonnegative_integer. The driver counts the indicators, the data quality entries and the deltas.

It covers only inputs the driver can pass to the model; it refuses non-finite numbers, negative zero and values that are not plain data.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. A call is refused exactly when a refusal reason applies, checked in the fixed order of the model, and the refusal names the reason, the field and the allowed profiles.
2. A completed call reports eleven indicators in a fixed order, each either a value rounded half up or empty with the first reason that applies, and the targets the profile sets.
3. The data quality entries, the deltas against a prior period, the profile notes and the period follow the rules stated in the model.
4. Manual review is required exactly when there is a data quality entry.
