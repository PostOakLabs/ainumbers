# Proven properties

Partial proof.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. average_score, total_score and avg_score can differ in the last decimal place (for example a total_score of 0.21000000000000002 in the tool and 0.21 in the proof). The tool accepts velocity_window_hours and round_trip_window_hours but never uses them.

It does not cover these output fields: compliance_flags.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. Each transaction's typology hits and score, the counts, the account totals and averages, the account ranking and the overall risk follow the stated rules.
