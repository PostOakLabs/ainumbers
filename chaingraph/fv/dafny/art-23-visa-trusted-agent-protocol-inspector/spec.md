# Proven properties

A TAP_READY result doesn't show that a signature is present or valid; read the errors and flags too. The tool doesn't verify signatures cryptographically.

The properties state that an output equals a rule written in the same model.

1. The checked outputs follow from the input by the rules written in the model.
2. The score is between 0 and 100 and follows from the error and warning counts.
3. A score of 100 means no errors and no warnings.
4. The findings count matches whether signature parameters were parsed.
