# Proven properties

Partial proof.

The APR solver and current provider terms are not proved. The input_echo, warnings, note, apr_method, terms_note and late_fee_note fields, the plan labels, cadence, schedule rows, reg_z_apr and preset data are not covered. The computer's rounding is supplied by the test harness and is not proved. The compliance_flags list is not covered.

It does not cover these output fields: apr_method, input_echo, late_fee_note, note, plans.cadence, plans.flags, plans.label, plans.preset, plans.reg_z_apr, plans.schedule, terms_note, warnings.

Most of its properties state that an output equals a rule written in the same model.

1. Given the computer's rounding supplied by the harness, the refusals and each plan's number of instalments, payment totals, fee total, finance charge, stated APR and the covered comparison follow the stated rules.
