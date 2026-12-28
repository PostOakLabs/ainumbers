# Proven properties

Partial proof.

With no raw balances and an event with no date, a matching ratio still reconciles. Declared amounts are compared as exact text, so "5.0" is not "5". It covers event logs with at most 1,000 entries and plain ASCII text of at most 512 characters; anything else is outside this proof. The computer's rounding is supplied by the test harness and is not proved. The compliance_flags list is not covered. The balances and events are taken as declared and are not checked on any chain.

Most of its properties state that an output equals a rule written in the same model.

1. Given the computer's rounding supplied by the harness, the balance ratios, event checks, reconciled result and the covered fields follow the stated rules.
