# Proven properties

Properties marked [independent] relate output fields to each other or to the size of the input, without using the model's own rule functions. The others state that an output equals a rule written in the same model.

1. The tool does not refuse.
2. Each identifier and name is reported present, and valid where it has a format, after trimming and upper casing.
3. The issues are those of each field check, in order.
4. The error and warning counts count the issues of each severity.
5. The score is 20 for each of the five core fields present.
6. The missing required fields are those not filled.
7. The texts, table version, source and basis are fixed.
8. [independent] Errors plus warnings equal the number of issues.
9. [independent] The result is indeterminate exactly when a required field is missing and there is no error.
10. [independent] Compliance is null when indeterminate, otherwise true exactly when there is no error.
11. [independent] A compliant result has no error and no missing required field.
