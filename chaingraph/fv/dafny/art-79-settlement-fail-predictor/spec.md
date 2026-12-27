# Proven properties

Partial proof.

The score is the tool's own rule of thumb, not a tested prediction of settlement failure. The methodology, note, top_drivers, dominant_driver and recommended_action fields are not covered. The bands and scores are proved but were not compared in the alteration test. The computer's rounding is supplied by the test harness and is not proved. The compliance_flags list is not covered.

It does not cover these output fields: methodology, note, scored_trades, top_drivers.

Most of its properties state that an output equals a rule written in the same model.

1. Given the computer's rounding supplied by the harness, each scored trade's row order, score and band and the covered summary fields follow the stated rules.
