# Proven properties

Partial proof. Known limit, on the public list of known differences: at a rounding boundary the tool can change the reported spread by 0.001 percentage point. The proof follows the tool's own rounding steps, so it does not show that a reported spread is right to that last digit.

It does not work out the APR or the APOR (both are inputs), does not check that an APOR is correct or current, does not decide whether a loan must be reported under HMDA, and is not legal advice. The test harness types each input and turns the result back into the tool's output.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. Missing or invalid inputs give a refusal that lists them.
2. For accepted inputs the rate spread is the APR minus the APOR rounded to the stated places (with the stated handling of a tiny negative spread), the reportable flag follows the action taken and coverage flags, and the report code is NA when the loan is not reportable.
