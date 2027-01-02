# Proven properties

Warning: missing data can give a good result. A missing or unusable amount is counted as zero, and a row that cannot be used (no product code, or no mapping for it) is left out; the verdict can still be MATCHES, with these only listed in rejected_inputs. Rows are summed whatever their date: the period label does not filter them, and repeated rows are not detected. Every ledger row, mapping and reported figure is what the caller declares. Do not treat MATCHES as proof that the books agree, and read rejected_inputs.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. Here the limit is a sum or difference past 9007199254740991 minor units. The amount totals, differences and their display texts, the agrees flags, the verdict and the rationale text can then differ. In 20001 test inputs built around that size, 1741 differed, 2 of them in the verdict. Example: ledger amounts 9007199254740991, 2 and -9007199254740991 on one account against a reported 1 give MATCHES in the tool, while the exact sum is 2 and the proved result is DIVERGES.

The properties state that an output equals or satisfies a rule written in the same model.

1. The mode is single or diff exactly when the supplied mode text trims to that word, and is null otherwise.
2. The period label is the trimmed supplied text or UNSTATED, the currency is the trimmed supplied text in upper case or USD, and the minor unit exponent is 2.
3. The verdict is INDETERMINATE exactly when there is no mode; or in single mode there are no ledger rows, no usable mapping, no mapped row or no reported figures; or in diff mode either side has no ledger rows, no usable mapping or no mapped row. Otherwise it is MATCHES exactly when no account code disagrees and DIVERGES when at least one does.
4. The indeterminate reason is the fixed message for the first of those conditions that applies, and there is none for MATCHES or DIVERGES.
5. In single mode, and only then, the single-source block is present, and its mapping, row counts, computed totals, reported totals and per-account differences equal the model's own rules applied to the input.
6. In diff mode, and only then, the two-source block is present, and each source's label, mapping, row counts and totals, and the per-account differences, equal the model's own rules applied to the input.
7. The rejected inputs and rationale equal the lists the model's own rules give for the input; the comparison basis, not_proven, fence and note texts are fixed and citations is empty.
