# Proven properties

Partial proof.

It covers only inputs where class names do not mix characters above U+FFFF with characters from U+E000 to U+FFFF; for those the listed order of classes can differ.

Most of its properties state that an output equals a rule written in the same model.

This tool compares declared asset and liability totals. It does not audit their source and is not a determination of regulatory compliance.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. Fields that can differ: breakdown amounts, totals, surplus_shortfall_musd, coverage_ratio and status. A test found 771 of 6000 compared inputs that differ; a script traces every one to a value within 1e-9 of a half unit. Example: one asset of 1.005: the tool gives 1, exact arithmetic gives 1.01. A ratio or status computed from such totals can then differ by more than a cent.

The properties state that an output equals a rule written in the same model.

1. Each breakdown is formed from the supplied items by the model rule, and each total is the sum of those items rounded to two places.
2. The coverage ratio is assets divided by liabilities rounded to four places, and is absent when the liability total is not positive.
3. The surplus or shortfall is total assets minus total liabilities rounded to two places.
4. The status says whether there are no liabilities outstanding, the assets cover them, or there is a shortfall.
5. The formula text and the note are fixed texts.
