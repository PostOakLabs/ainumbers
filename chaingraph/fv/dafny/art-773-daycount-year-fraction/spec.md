# Proven properties

Partial proof.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. In UNIT_PERIOD mode, fraction, fraction_value, refusal, caveats, note and rolls can differ where unit_fraction lies next to 0 or 1 or half a unit at the ninth decimal (for example at unit_fraction 1.5e-9 the tool gives 1/500000000 and the proof 1/1000000000).

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. The mode and date checks, the day-count fraction and its value and parts, the business-day count, the date rolls, the refusal and the caveats follow the stated rules.
