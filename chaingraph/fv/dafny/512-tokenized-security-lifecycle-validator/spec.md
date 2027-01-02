# Proven properties

Known limits: a missing or unknown security type can be reported as compliant with no gaps. When a critical gap exists, the full gap list can be empty even if other events are missing too.

Odd covered_events shapes behave unexpectedly: a nested array can mark a required event as not applicable while the gap list still reports it missing, and a text value is matched by substring.

The properties state that an output equals a rule written in the same model.

1. The verdict, badge, gap lists and event matrix follow from the inputs by the rules written in the model.
2. Whether an input is rejected or outside the model follows from its shape.
3. If there is a critical gap the verdict is critical.
4. The verdict is always critical, gaps or compliant.
5. The badge says lifecycle compliant exactly when the verdict is compliant.
6. Every short matrix entry name appears in the full matrix, though its state can differ there.
7. Every full matrix entry has a known state, and an event that is not required is marked not applicable.
