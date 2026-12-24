# Proven properties

Properties marked [independent] relate output fields to each other or to the size of the input, without using the model's own rule functions. The others state that an output equals a rule written in the same model.

1. The tool refuses exactly when there is no input object or the regime is null.
2. The harmonisation deadline is 2035-01-01 for a regime marked as a pre-2024 domestic one, otherwise 2030-07-01.
3. Four reporting fields are assessed.
4. A field is listed as a gap exactly when it is not given as non-blank text.
5. The migration is ready exactly when all four fields are given.
6. The transaction value is the given number, 1 or 0 for true or false, and 0 otherwise; the pre-2024 flag is true only when given as the boolean true.
7. [independent] The gap count equals the number of listed gaps.
8. [independent] The migration is ready exactly when the gap count is zero.
