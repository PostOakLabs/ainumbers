# Proven properties

Partial proof.

The test harness supplies the computer's rounding at each arithmetic step and reads text as numbers; both are taken as given, not proved. It covers only discounted cash flow schedules of up to 2,048 periods. The segment count and each scenario count are filled in by the test harness itself. It does not check that any balance, loss rate or forecast is true or reasonable, and it is not accounting or regulatory advice.

Most of its properties state that an output equals a rule written in the same model.

1. The segment, scenario and weight rows, totals, allowance roll-forward and balance mark follow the stated rules, given the supplied rounding.
