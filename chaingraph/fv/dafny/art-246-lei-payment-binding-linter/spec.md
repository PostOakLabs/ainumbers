# Proven properties

Properties marked [independent] relate output fields to each other or to the size of the input, without using the model's own rule functions. The others state that an output equals a rule written in the same model.

1. The tool does not refuse.
2. Each LEI is checked for length, characters and the mod 97 check digits, with the matching error text.
3. There is one issue for each invalid LEI.
4. The six transparency fields report whether each is present, and the score is their weighted share.
5. The tier follows the score.
6. The notes, table version, source and basis are fixed.
7. [independent] The error count equals the number of issues.
8. [independent] The LEIs are valid exactly when there is no issue.
9. [independent] The LEIs are valid exactly when neither LEI result is false.
10. [independent] The score is between 0 and 100.
