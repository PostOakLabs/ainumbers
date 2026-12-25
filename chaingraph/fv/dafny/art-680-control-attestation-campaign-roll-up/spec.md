# Proven properties

This tool totals the figures the caller declares for a control attestation campaign. It does not verify any attestation or control.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. Fields that can differ: completion_pct, exception_rate_pct, below_threshold, overall and the trace text. A test found 58 of 6029 compared inputs that differ. Example: 2901 attested of 4000 against a threshold of 72.521: exact completion is 72.53 and not below it, the tool shows 72.52 and flags it.

It covers only inputs where every whole number lies within 9007199254740991 in size; the model sets larger ones aside, and they were not compared.

The properties state that an output equals a rule written in the same model.

1. The input is rejected exactly when the model rules find an error, and a rejected result carries those errors and the matching failure trace.
2. The completion and exception rates are the attested and exception percentages rounded to two places.
3. The below-threshold flag says whether completion is under the declared escalation threshold.
4. The overall result is flagged exactly when completion is under the threshold, or there are exceptions or unanswered items.
5. The trace text is the one the model rule gives.
