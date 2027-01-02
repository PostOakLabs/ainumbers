# Proven properties

Properties marked [independent] relate output fields to each other or to the size of the input, without using the model's own rule functions. The others state that an output equals a rule written in the same model.

1. The tool does not refuse.
2. The issue list is the envelope issues followed by the claim or remittance issues, in order.
3. The error count is the number of issues, there are no warnings, and the file is compliant exactly when there are no errors.
4. For claims, the claim count and total charge come from the claims given.
5. For remittances, the paid total, payment sum, payment count and balance result come from the remittance given.
6. The six notes are fixed.
7. [independent] No charge or payment total is negative.
8. [independent] A remittance that does not balance is not compliant.
