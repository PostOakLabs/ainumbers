# Proven properties

Known limits of the tool: any jurisdiction other than exactly us is treated as eu. The yes/no inputs are not checked for type, so any non-empty text counts as yes, including the text false; on the qualified-mortgage answer that removes the 5 percent requirement. A missing or unreadable amount counts as 0, and so does a negative one. All inputs are the caller's own statements and none is verified.

An input holding a whole number beyond 9007199254740991 in either direction, or leading to a rounded amount or percentage beyond it, is outside this proof.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields that can differ are total_securitized_exposure_musd, retained_amount_musd and actual_retention_pct. In the comparison run 84 of 6000 distinct inputs, many chosen to sit on the limits, differed through rounding; no compliance decision differed in that run. Example: a retained amount of 1.005 is shown as 1 where exact arithmetic gives 1.01.

The properties state that an output equals a rule written in the same model.

1. The tool stops with its conversion error exactly when a number field cannot be converted to a number.
2. The jurisdiction is us exactly when the input is us, else eu; the retention method is the supplied text, and it is valid exactly when it is one of the five listed methods.
3. The exposure and retained amounts are the supplied numbers, not below 0, rounded to two decimals, and the actual retention percentage is retained over exposure times 100, rounded to two decimals, empty when the exposure is 0.
4. The required percentage is 0 for a us transaction marked as all qualified mortgages and 5 otherwise; the exemption, sole-purpose-entity and hedged-or-sold fields follow their stated conditions.
5. The breach reasons are exactly the listed conditions, and the result is compliant exactly when there is none; the flag says the same.
6. The regulatory basis and the note are fixed texts.
