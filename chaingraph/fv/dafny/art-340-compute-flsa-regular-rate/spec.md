# Proven properties

Partial proof.

Rounding note: the tool rounds binary numbers, so a half cent can go the other way, and very large figures lose their last digits. This can affect straight_time_pay, total_remuneration, regular_rate, overtime_hours, overtime_premium_pay and total_pay_due. Example: a total pay due of 41.17 in the tool is 41.18 in the model.

It does not cover these output fields: discretionary_bonus_excluded, hourly_rate, hours_worked_week, nondiscretionary_bonus_amount, note, other_includable_pay, regulatory_basis.

It covers only inputs where hours, rate, bonus, other pay and discretionary bonus are all zero or more.

Most of its properties state that an output equals a rule written in the same model.

This tool works out a regular rate and overtime premium from the hours and pay the caller supplies. It is not a wage and hour compliance determination or legal advice.

The properties state that an output equals a rule written in the same model.

1. straight_time_pay is the hourly rate times hours, rounded to two decimal places with halves rounded up.
2. total_remuneration is straight_time_pay plus the nondiscretionary bonus and other includable pay, rounded to two places.
3. regular_rate is 0 when hours are zero, and otherwise total_remuneration divided by hours, rounded to two places.
4. overtime_hours is hours minus 40, rounded to two places, when that is above zero, and 0 otherwise.
5. overtime_premium_pay is overtime_hours times regular_rate times 0.5, rounded to two places.
6. total_pay_due is total_remuneration plus overtime_premium_pay, rounded to two places.
