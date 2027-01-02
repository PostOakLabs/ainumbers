# Proven properties

Known limits of the tool: when no sharing time is entered, the UTI can be shown as complete although its timing is unknown. The sharing time is tested against a flat 34 hours from the trade, not the rule's deadline of 10:00 UTC on the next working day, so a late UTI can be reported as on time. Check the sharing time against 10:00 UTC on the next working day before relying on the result.

This is technical documentation, not legal advice. The tool checks the shape of the UTI and that a generating party is named. It does not check that the UTI is unique or that the counterparty received it.

trade_unix and uti_shared_unix are proved for whole numbers of seconds only; other numbers are outside this proof.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The field that can differ is lag_h, by 0.01 hour when the exact lag falls halfway between two shown values. In the comparison run 4 of 6000 distinct inputs differed through rounding. Example: a lag of 3618 seconds (1.005 hours) is shown as 1 where exact arithmetic gives 1.01.

The properties state that an output equals a rule written in the same model.

1. The format check passes exactly when uti is text of 1 to 52 characters, all letters A to Z (either case) or digits.
2. The generating party is known exactly when generating_party is non-empty text.
3. The lag in hours is the sharing time minus the trade time, rounded half up to two decimals, and empty when either time is not a finite number.
4. The on-time result is empty when the lag is empty, and otherwise true exactly when the lag is between 0 and 34 hours.
5. The UTI is reported complete exactly when the format check passes, the generating party is known and the on-time result is not false.
