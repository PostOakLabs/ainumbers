# Proven properties

This tool checks the format of payment identifiers and the structure of an address before sending. It does not check that any account, bank or legal entity exists. IBAN, BIC and LEI are optional and only those supplied are checked. LEI check digits are not checked, and IBAN length is checked only for countries in the tool's table.

The properties state that an output equals a rule written in the same model.

1. The IBAN, BIC, LEI and UETR results are those of the model's format rules for each (IBAN with its mod-97 check), after trimming and, for BIC and LEI, upper casing.
2. The address type, validity and message follow the model's address rule.
3. The passed count is the number of the five checks that passed, where an identifier that was not supplied does not fail; the total is 5 and the percentage is 20 times the passed count.
4. The result is indeterminate exactly when all five checks pass and a required address field is missing, and ready exactly when all five pass and it is not indeterminate.
5. The missing field list names the required address fields that were not supplied.
6. The remediation list is the list the model builds from the check results, and the deadline status, notes, table and basis texts are fixed.
