# Proven properties

Known limit: the tool checks UPI shape and whether a classification was supplied. It does not check that the UPI exists or matches the instrument. Use the DSB reference record and ESMA's reporting validation rules before filing.

The properties state that an output equals a rule written in the same model.

1. The format passes exactly when the UPI is text of 12 ASCII letters or digits, in either case.
2. The asset class passes exactly when it is IR, CR, EQ, CO or FX.
3. The classification is consistent exactly when the asset class passes and the instrument type is non-empty text.
4. The UPI is valid exactly when the format passes and the classification is consistent.
5. The reported asset class is the input value, or empty when none was given.
