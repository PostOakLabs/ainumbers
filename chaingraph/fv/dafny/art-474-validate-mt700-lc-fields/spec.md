# Proven properties

Partial proof.

It covers only inputs where fields 20, 32B, 45A and 46A hold only ASCII characters and the day count in field 48 is below 9007199254740992.

Most of its properties state that an output equals a rule written in the same model.

It does not prove the result for any individual field: field_results, errors and warnings are only compared by testing. The score, verdict and counts are computed from field_results, so the proof does not fix them from your input.

Do not rely on this result as a check that a letter of credit or payment message is correct or acceptable.

The properties state that an output equals a rule written in the same model.

1. There are 20 field results, and the error, warning and skip counts agree with them.
2. The score follows from the field results, and the verdict and pass marker follow from the score.
3. The errors and warnings lists have the lengths given by the counts.
