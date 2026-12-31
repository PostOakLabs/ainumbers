# Proven properties

Partial proof.

Warning: with amounts in cents, the tool can fail a sum that adds up exactly, because its arithmetic rounds: 0.1 plus 0.2 against 0.3 at a tolerance of 0 is reported as a fail, and the overall pass mark is false. The proof follows the tool here, because the rounding is supplied to it, so it does not show that such a fail is right. The test harness supplies the computer's rounding, the writing of numbers as text and the writing of JSON text; all are taken as given, not proved. It only runs the edit rules supplied: it does not check that the rules are complete or current or that the report figures are true, and passing it is not acceptance by any regulator.

It does not cover these output fields: compliance_flags.

Most of its properties state that an output equals a rule written in the same model.

1. The findings, suppression lists, counts and overall pass mark follow the stated rules, given the supplied rounding and text writing.
