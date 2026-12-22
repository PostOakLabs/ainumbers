# Proven properties

Properties marked [independent] relate output fields to each other or to the size of the input, without using the model's own rule functions. The others state that an output equals a rule written in the same model.

1. The tool refuses exactly when a needed value cannot be turned into text, the capabilities are null or there is no input.
2. The findings are those of applying each card check in order.
3. The error, warning and pass counts count the findings at each level.
4. The score is 100 less 15 per error and 4 per warning, kept within 0 to 100.
5. The payments extension and signed card answers follow the card.
6. [independent] The verdict is invalid exactly when there is an error.
7. [independent] The verdict is valid exactly when there is no error and no warning.
8. [independent] The score is between 0 and 100.
9. [independent] Errors, warnings and passes together never exceed the number of findings.
