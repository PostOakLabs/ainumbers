# Proven properties

Warning: text is trimmed and cut to a fixed length, a source list keeps only its first 32 entries, and a value that is not text is read as empty. A missing or unreadable retention period is reported as 6 months. The tool records what it is given; it does not check the dataset.

The properties state that an output equals a rule written in the same model.

1. An invalid request is reported as INCOMPLETE with every record field empty.
2. For a valid request the dataset id, version, source ids, collection method, governance notes and operator id are the input values, trimmed and cut as the tool does.
3. The referenced receipt is included exactly when all four of its parts are given; the previous lineage hash and chain position follow from the input.
4. retention_months is 6 when omitted, null, true, false or empty text, and for a number below 10^308 in size it is the number rounded to the nearest whole month, at least 6.
5. There are five checks; each check's pass flag and detail follow from the input, and the record is COMPLETE exactly when all five pass.
6. The fixed notices, the regulatory basis and the table version are as stated in the model.
