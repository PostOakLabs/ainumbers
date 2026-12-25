# Proven properties

Partial proof.

Most of its properties state that an output equals a rule written in the same model.

This tool builds a log record of an AI decision from what the caller supplies. It does not check that the decision happened or that any person or approval is genuine.

The properties state that an output equals a rule written in the same model.

1. Unless it stops with an error, when the model id is missing, blank, not text or "unknown-model" the tool returns a fixed EMPTY_INPUT record: the other supplied text fields are blank and no completeness result is worked out.
2. Otherwise the text fields are the supplied values cut to their length limits, with fixed defaults.
3. Otherwise the missing list names exactly the required fields that are absent, without repeats, and the record is complete exactly when the list is empty.
4. Otherwise the completeness score is within half a point of the share of the six required fields present.
5. Otherwise the confidence is rounded to three decimals after limiting it to its range, and the chain field says whether a previous hash was supplied.
6. The tool stops with an error exactly when the confidence or retention value is, or is a list containing, an object with its own toString entry.
