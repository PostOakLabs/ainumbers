# Proven properties

Partial proof.

Known difference in the tool: the shorthand drops whole extra unit periods before the first payment. In a no-additional-charge example with $1,000 advanced and $1,031 due two monthly periods later, it reports 37.20 percent rather than 18.46 percent. Use a verified full schedule with each advance and payment's whole periods and fraction and all applicable MAPR charges. The browser form does not accept that schedule; do not use its shorthand to decide whether the 36 percent cap is exceeded. The tool gives no rate on extremely long schedules, for example a 1,000 loan paid 38 a month for 12,000 months, where the model gives a number (25 of 2509 compared inputs); do not rely on this proof there. The present-value sum is supplied by the test harness from the tool's own code and is not proved, and so is the computer's rounding. charge_breakdown is not covered. Totals can differ by a cent and iteration counts by one. The compliance_flags list is not covered.

It does not cover these output fields: charge_breakdown.

Most of its properties state that an output equals a rule written in the same model.

1. Given the computer's rounding and the present-value sum supplied by the harness, the input checks, the schedule, the amount and charge totals, the search steps, the rate, the cap test and the fixed fields follow the stated rules.
